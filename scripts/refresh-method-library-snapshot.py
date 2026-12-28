#!/usr/bin/env python3
"""Refresh or check the pinned snapshot of public method library card ids (WP-608 F38).

The snapshot (scripts/method-library-snapshot.json) feeds the duplicate guard
(scripts/check-skill-method-duplicates.py). It holds the library release id and, per public
card, the library ``method_id`` (``iwe:DP.METHOD.053``) and its ``source_id`` — the method
number without the source prefix (``DP.METHOD.053``).

Source: the open library server (https://open.aisystant.com/mcp), tool ``search``. The server
answers only with public cards. A few broad queries are paged to the end and united; the
server ranks every public card for a broad query, so the union is the full public list. If a
card is ever missed this way, add a query to BROAD_QUERIES.

Modes:
  (default)  write the snapshot from the live library.
  --check    compare the snapshot with the live library: a different set of card ids is an
             error (exit 1, a stale snapshot); only a different release id is reported and is
             not an error (the guard depends on ids). No network: print a message, exit 0.

Usage:
  python3 scripts/refresh-method-library-snapshot.py [--check] [--snapshot FILE] [--url URL]
"""

import argparse
import json
import os
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_SNAPSHOT = os.path.join(ROOT, "scripts", "method-library-snapshot.json")
DEFAULT_URL = "https://open.aisystant.com/mcp"
BROAD_QUERIES = ("method", "difficulty at work", "decision", "thinking")
PAGE_LIMIT = 50
TIMEOUT = 30


class Offline(Exception):
    """The library could not be reached."""


def call_search(url, query, offset, release_id):
    arguments = {"query": query, "limit": PAGE_LIMIT, "offset": offset}
    if release_id:
        arguments["release_id"] = release_id
    payload = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
               "params": {"name": "search", "arguments": arguments}}
    request = urllib.request.Request(
        url, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "Accept": "application/json, text/event-stream",
                 "User-Agent": "iwe-template-snapshot-check"})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            body = response.read().decode("utf-8")
    except (urllib.error.URLError, OSError) as exc:
        raise Offline(str(exc))
    if body.lstrip().startswith("event:") or body.lstrip().startswith("data:"):
        body = "\n".join(line[5:] for line in body.splitlines() if line.startswith("data:"))
    reply = json.loads(body)
    if "error" in reply:
        raise RuntimeError("library search error: {}".format(reply["error"]))
    result = reply["result"]
    content = result.get("structuredContent")
    if content is None:
        content = json.loads(result["content"][0]["text"])
    return content


def live_cards(url):
    release_id = None
    cards = {}
    for query in BROAD_QUERIES:
        offset = 0
        while True:
            page = call_search(url, query, offset, release_id)
            release_id = release_id or page["release_id"]
            for item in page.get("results", []):
                method_id = item["method_id"]
                cards[method_id] = {"method_id": method_id, "source_id": method_id.split(":", 1)[-1]}
            if page.get("next_offset") is None:
                break
            offset = page["next_offset"]
    return release_id, [cards[key] for key in sorted(cards)]


def read_snapshot(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_snapshot(path, url, release_id, cards):
    data = {
        "comment": "Public method library card ids for the duplicate guard. "
                   "Refresh: python3 scripts/refresh-method-library-snapshot.py",
        "library_url": url,
        "library_release": release_id,
        "cards": cards,
    }
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def main(argv=None):
    parser = argparse.ArgumentParser(description="Pinned snapshot of public method library card ids")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--snapshot", default=DEFAULT_SNAPSHOT)
    parser.add_argument("--url", default=DEFAULT_URL)
    args = parser.parse_args(argv)
    try:
        release_id, cards = live_cards(args.url)
    except Offline as exc:
        print("Библиотека методов недоступна ({}) — сверка снимка пропущена".format(exc))
        return 0
    if not args.check:
        write_snapshot(args.snapshot, args.url, release_id, cards)
        print("Снимок обновлён: выпуск {}, карточек {}".format(release_id, len(cards)))
        return 0
    pinned = read_snapshot(args.snapshot)
    pinned_ids = {card["method_id"] for card in pinned["cards"]}
    live_ids = {card["method_id"] for card in cards}
    if pinned_ids != live_ids:
        print("✗ Снимок карточек отстал от библиотеки (выпуск в снимке {}, в библиотеке {}).".format(
            pinned.get("library_release"), release_id))
        for method_id in sorted(live_ids - pinned_ids):
            print("  + в библиотеке есть, в снимке нет: " + method_id)
        for method_id in sorted(pinned_ids - live_ids):
            print("  - в снимке есть, в библиотеке нет: " + method_id)
        print("  Обновить: python3 scripts/refresh-method-library-snapshot.py, затем проверка дублей.")
        return 1
    if pinned.get("library_release") != release_id:
        print("○ Карточки те же, выпуск библиотеки новее ({} → {}); обновить снимок можно тем же скриптом".format(
            pinned.get("library_release"), release_id))
    else:
        print("✓ Снимок карточек совпадает с библиотекой (выпуск {})".format(release_id))
    return 0


if __name__ == "__main__":
    sys.exit(main())
