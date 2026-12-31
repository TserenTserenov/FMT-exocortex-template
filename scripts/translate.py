#!/usr/bin/env python3
# see WP-415 (IWE translation pipeline: RU FMT-exocortex-template → EN iwesys)
"""IWE document translator: RU source → EN candidate via an LLM on OpenRouter.

Usage:
    # Translate files to output directory
    python3 scripts/translate.py --mode=translate --output-dir ../en-out docs/README.md

    # Discover untranslated terms (writes CSV to stdout)
    python3 scripts/translate.py --mode=discover docs/README.md

    # Translate only category-D files changed since last sync (WP-415 Ф-В2)
    python3 scripts/translate.py --mode=delta --output-dir ../en-out \\
        --state-file ../en-draft/.translation-state.yaml
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

import yaml

from glossary_source import GlossaryError, load_glossary

DEFAULT_MODEL = "openai/gpt-6.2-sol"
# gpt-6.2-sol supports up to 128K completion tokens on OpenRouter
# (verified via /api/v1/models). The output cap is ours: an earlier 16K cap
# silently truncated docs/LEARNING-PATH.md (~1700 lines at the time) until the
# TranslationTruncated check above was added; 64K leaves ample headroom.
MAX_OUTPUT_TOKENS = 65536
OPENROUTER_BASE_URL = "https://openrouter.ai/api/v1"
# OpenRouter grants the standard (non-strict) rate limit only when these
# attribution headers are present (see iwe-translation-engine lesson, 2026-06-22)
OPENROUTER_HEADERS = {
    "HTTP-Referer": "https://github.com/TserenTserenov/FMT-exocortex-template",
    "X-Title": "IWE Translate Sync",
}

_SCRIPT_ROOT = Path(__file__).parent.parent  # FMT-exocortex-template root
DEFAULT_STYLE = _SCRIPT_ROOT / "translation" / "en-doc-style.md"
DEFAULT_MANIFEST = _SCRIPT_ROOT / "translation-manifest.yaml"

# ~180K tokens at 4 chars/token — skip files above this
MAX_PROMPT_CHARS = 720_000
# Maximum lines to scan for closing --- in frontmatter (Critical fix #1)
MAX_FM_SCAN_LINES = 50

FENCED_BLOCK_RE = re.compile(r"```.*?```", re.DOTALL)
INLINE_CODE_RE = re.compile(r"`[^`\n]+`")
# Discover-mode patterns: ALL-CAPS 2+ chars (High fix #1) and mixed-case 4+
CYRILLIC_ALL_CAPS_RE = re.compile(r"[А-ЯЁ]{2,}")
CYRILLIC_MIXED_RE = re.compile(r"[а-яёА-ЯЁ]{4,}")
# WP-620 Ф4: the model lists system terms it translated without a glossary entry
# An unclosed block (forgotten tag, cut answer) ends at </body> or at the end of the
# answer, so it can never leak into the document; <unlisted_terms/> is an empty block.
UNLISTED_BLOCK_RE = re.compile(
    r"<unlisted_terms\s*/>|<unlisted_terms>(.*?)(?:</unlisted_terms>|(?=</body>)|\Z)", re.DOTALL
)
UNLISTED_LINE_RE = re.compile(r"^\s*[-*]?\s*(.+?)\s*(?:→|->)\s*(.+?)\s*$")
# Quotes a model may wrap around a term: backticks, guillemets, straight and curly quotes
TERM_QUOTES = "`«»\"'“”"
CYRILLIC_RE = re.compile(r"[а-яёА-ЯЁ]")
# Report sources (WP-620 Ф4): where an unapproved English name came from
REPORT_SOURCE_LOCAL = "local-glossary"
REPORT_SOURCE_MODEL = "model"
# A bold Russian name was translated, and neither the model nor the glossaries named the English.
REPORT_EN_UNNAMED = "не названо"
BOLD_SPAN_RE = re.compile(r"\*\*(.+?)\*\*", re.DOTALL)
# Case forms of a local-glossary candidate (WP-620 Ф4): a word is its stem plus one
# Russian noun or adjective ending from this closed list, or no ending at all.
RU_ENDINGS = (
    "ами|ями|ого|его|ому|ему|ыми|ими"
    "|иями|ием|иев|иям|иях|ия|ию|ии"
    "|ом|ем|ём|ой|ей|ою|ею|ам|ям|ах|ях|ов|ев|ий|ый|ая|яя|ое|ее|ым|им|ую|юю|ые|ие|ых|их|ью"
    "|а|я|о|е|ё|у|ю|ы|и|ь|й"
)
# The stem of a dictionary form: an adjective loses its two-letter ending
# («системное» → «системн», «ведущий» → «ведущ»), any other word loses one final
# vowel, «й» or «ь» («изменение» → «изменени», «мастерство» → «мастерств», «шаг»
# stays «шаг»). A noun in «-ий» («репозиторий» → «репозитор») takes the «и-» endings.
RU_ADJECTIVE_ENDING_RE = re.compile(r"(?:ый|ий|ой|ая|яя|ое|ее)$")
RU_FINAL_LETTER_RE = re.compile(r"[аяоеёуюыиьй]$")
# Shortest stem that still gets case forms («фаза» → «фаз», «шаг»); the English
# name check keeps a short stem from reporting unrelated words.
MIN_STEM = 3
PARAGRAPH_SPLIT_RE = re.compile(r"\n\s*\n")


# ---------------------------------------------------------------------------
# Frontmatter parsing
# ---------------------------------------------------------------------------


def parse_frontmatter(text: str) -> tuple[dict, str]:
    """Extract YAML frontmatter. Returns (meta, body).

    On any parse failure returns ({}, full_text) — never raises (Critical fix #2).
    Scans at most MAX_FM_SCAN_LINES lines for the closing --- (Critical fix #1).
    """
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return {}, text
    closing: int | None = None
    for i, line in enumerate(lines[1:MAX_FM_SCAN_LINES], start=1):
        if line.strip() == "---":
            closing = i
            break
    if closing is None:
        return {}, text
    fm_text = "\n".join(lines[1:closing])
    body = "\n".join(lines[closing + 1:])
    try:
        meta = yaml.safe_load(fm_text) or {}
    except yaml.YAMLError:
        return {}, text
    if not isinstance(meta, dict):
        return {}, text
    return meta, body


def serialize_frontmatter(meta: dict) -> str:
    """Serialize meta dict back to a YAML frontmatter block."""
    return "---\n" + yaml.dump(meta, allow_unicode=True, default_flow_style=False) + "---\n"


# ---------------------------------------------------------------------------
# Code stripping and ASCII guard
# ---------------------------------------------------------------------------


def strip_code_for_guard(text: str) -> str:
    """Remove fenced and inline code blocks before Cyrillic checks (Critical fix #3)."""
    text = FENCED_BLOCK_RE.sub("", text)
    text = INLINE_CODE_RE.sub("", text)
    return text


def ascii_guard(body: str, meta: dict, translate_keys: list[str]) -> list[str]:
    """Return list of Cyrillic violations after translation.

    Positive-list approach: only checks values for keys in translate_keys (High fix #2).
    """
    violations: list[str] = []
    clean_body = strip_code_for_guard(body)
    for i, line in enumerate(clean_body.split("\n"), start=1):
        if re.search(r"[а-яёА-ЯЁ]", line):
            violations.append(f"body:{i}: {line.rstrip()}")
    for key in translate_keys:
        value = meta.get(key)
        if isinstance(value, str) and re.search(r"[а-яёА-ЯЁ]", value):
            violations.append(f"frontmatter:{key}: {value}")
    return violations


# ---------------------------------------------------------------------------
# API call with retry
# ---------------------------------------------------------------------------


class RateLimitError(RuntimeError):
    """OpenRouter returned HTTP 429."""


class OpenRouterClient:
    """Minimal OpenRouter chat-completions client. OpenRouter's API is
    OpenAI-compatible, but this script only ever talks to OpenRouter — a raw
    HTTP call avoids depending on the `openai` package for that compatibility
    shim (and the CI dependency-install drift that came with it)."""

    def __init__(self, api_key: str, base_url: str) -> None:
        self._endpoint = f"{base_url.rstrip('/')}/chat/completions"
        self._headers = {
            "Content-Type": "application/json",
            "Authorization": f"Bearer {api_key}",
            **OPENROUTER_HEADERS,
        }

    def chat_completion(self, model: str, messages: list[dict], max_tokens: int) -> tuple[str, str]:
        """Returns (finish_reason, content)."""
        body = json.dumps({"model": model, "max_tokens": max_tokens, "messages": messages}).encode("utf-8")
        request = urllib.request.Request(self._endpoint, data=body, method="POST", headers=self._headers)
        try:
            with urllib.request.urlopen(request) as response:
                payload = json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            if e.code == 429:
                raise RateLimitError(str(e)) from e
            raise
        choice = payload["choices"][0]
        return choice["finish_reason"], choice["message"]["content"] or ""


def _make_client() -> OpenRouterClient:
    """Build the OpenRouter client (env: OPENROUTER_API_KEY)."""
    return OpenRouterClient(
        api_key=os.environ["OPENROUTER_API_KEY"],
        base_url=os.environ.get("OPENAI_BASE_URL", OPENROUTER_BASE_URL),
    )


class TranslationTruncated(RuntimeError):
    """The model hit MAX_OUTPUT_TOKENS before finishing — output is a partial
    document, not a translation. Must never be written to disk silently
    (caught 2026-07-06: docs/LEARNING-PATH.md shipped cut off at line 455
    of 1705, no error, no signal — the truncated finish_reason went
    unchecked)."""


class TranslationRejected(RuntimeError):
    """The model stopped for a reason other than a normal finish (content
    filter, provider error, missing reason) or returned no text. What it
    returned may be a partial document, so it is never written as a
    translation. Not retried: a repeat call spends budget without removing
    the cause (WP-620 Ф8)."""


# The only finish_reason of a completed answer in OpenRouter's chat-completions
# format. Anything else (including None) is rejected: a new stop reason a
# provider invents must fail loudly, not pass as a translation.
FINISH_REASON_COMPLETE = "stop"


def translate_with_retry(
    client: OpenRouterClient,
    system_prompt: str,
    user_content: str,
    model: str,
    max_retries: int = 5,
) -> str:
    """Call the model with exponential backoff on rate-limit errors (Critical fix #4)."""
    delay = 2.0
    for attempt in range(max_retries):
        try:
            finish_reason, content = client.chat_completion(
                model=model,
                max_tokens=MAX_OUTPUT_TOKENS,
                messages=[
                    {"role": "system", "content": system_prompt},
                    {"role": "user", "content": user_content},
                ],
            )
            if finish_reason == "length":
                raise TranslationTruncated(
                    f"model output hit the {MAX_OUTPUT_TOKENS}-token cap before "
                    "finishing — source is too long for a single translation call"
                )
            if finish_reason != FINISH_REASON_COMPLETE:
                raise TranslationRejected(f"finish_reason={finish_reason!r}, not a complete answer")
            if not content.strip():
                raise TranslationRejected("the model returned an empty translation")
            return content
        except RateLimitError:
            if attempt == max_retries - 1:
                raise
            time.sleep(delay)
            delay *= 2
    raise RuntimeError("unreachable")  # pragma: no cover


# ---------------------------------------------------------------------------
# Response parsing (XML-marker split)
# ---------------------------------------------------------------------------


def _parse_translation_response(
    response: str,
    fm_values: dict,
    translate_keys: list[str],
) -> tuple[dict, str]:
    """Split combined FM+body LLM response. Returns (translated_fm_dict, body_text).

    If LLM did not use XML markers (fallback), uses full response as body.
    `translate_file` always wraps the body in `<body>...</body>` regardless
    of whether there's frontmatter to translate, so the marker strip below
    must run unconditionally too — an earlier `if not fm_values: return`
    shortcut here skipped it, leaking the literal `<body>` tag into every
    frontmatter-less file's output (caught 2026-07-06, 13/38 files affected).
    """
    # The <unlisted_terms> block is a report, never part of the document.
    response = UNLISTED_BLOCK_RE.sub("", response)
    fm_translated: dict[str, str] = {}
    if fm_values:
        fm_match = re.search(
            r"<frontmatter_values>(.*?)</frontmatter_values>", response, re.DOTALL
        )
        if fm_match:
            for line in fm_match.group(1).strip().split("\n"):
                if ":" in line:
                    k, _, v = line.partition(":")
                    k, v = k.strip(), v.strip()
                    if k in translate_keys:
                        fm_translated[k] = v

    body_match = re.search(r"<body>(.*?)</body>", response, re.DOTALL)
    if body_match:
        body_text = body_match.group(1)
        # Strip exactly one leading newline produced by the XML marker format
        if body_text.startswith("\n"):
            body_text = body_text[1:]
    else:
        # LLM did not use markers — treat entire response as body
        body_text = response

    return fm_translated, body_text


# ---------------------------------------------------------------------------
# File translation
# ---------------------------------------------------------------------------


def parse_unlisted_terms(response: str) -> list[tuple[str, str]]:
    """Pairs (RU, EN) the model declared in <unlisted_terms>: terms it translated
    without a glossary entry. Lines that are not «Russian → English» are ignored."""
    pairs: list[tuple[str, str]] = []
    for block in UNLISTED_BLOCK_RE.findall(response):
        for line in block.splitlines():
            m = UNLISTED_LINE_RE.match(line)
            if not m:
                continue
            ru, en = m.group(1).strip(TERM_QUOTES + " "), m.group(2).strip(TERM_QUOTES + " ")
            if CYRILLIC_RE.search(ru) and en and not CYRILLIC_RE.search(en):
                pairs.append((ru, en))
    return pairs


def translate_file(
    file_path: Path,
    system_prompt: str,
    translate_keys: list[str],
    client: OpenRouterClient,
    model: str,
    unlisted: list[tuple[str, str]] | None = None,
) -> tuple[str, list[str]]:
    """Translate a single file. Returns (translated_text, violations).

    violations is empty on success, or contains 'file_too_large: ...' on overflow.
    If ``unlisted`` is given, the (RU, EN) pairs the model declared for terms
    outside the glossary are appended to it (WP-620 Ф4).
    """
    text = file_path.read_text(encoding="utf-8")
    meta, body = parse_frontmatter(text)

    fm_values: dict[str, str] = {}
    if meta and translate_keys:
        fm_values = {
            k: meta[k]
            for k in translate_keys
            if k in meta and isinstance(meta[k], str)
        }

    # Single LLM call for frontmatter + body (High fix #3)
    parts: list[str] = []
    if fm_values:
        fm_section = "\n".join(f"{k}: {v}" for k, v in fm_values.items())
        parts.append(
            "Translate the following frontmatter field values "
            "(keep key names unchanged, return in same key: value format):\n"
            f"<frontmatter_values>\n{fm_section}\n</frontmatter_values>"
        )
    parts.append(f"Translate the following document body:\n<body>\n{body}\n</body>")
    user_content = "\n\n".join(parts)

    # Guard against context overflow before making the API call (Critical fix #5)
    total_chars = len(system_prompt) + len(user_content)
    if total_chars > MAX_PROMPT_CHARS:
        approx_k = total_chars // 4 // 1000
        return "", [
            f"file_too_large: {total_chars} chars (~{approx_k}k tokens), "
            f"limit ~{MAX_PROMPT_CHARS // 4 // 1000}k tokens"
        ]

    try:
        raw = translate_with_retry(client, system_prompt, user_content, model)
    except TranslationTruncated as e:
        return "", [f"translation_truncated: {e}"]
    except TranslationRejected as e:
        return "", [f"translation_rejected: {e}"]
    if unlisted is not None:
        unlisted.extend(parse_unlisted_terms(raw))
    fm_translated, en_body = _parse_translation_response(raw, fm_values, translate_keys)

    en_meta = dict(meta)
    for k, v in fm_translated.items():
        en_meta[k] = v

    violations = ascii_guard(en_body, en_meta, translate_keys)

    result = (serialize_frontmatter(en_meta) if en_meta else "") + en_body
    return result, violations


# ---------------------------------------------------------------------------
# Git root detection
# ---------------------------------------------------------------------------


def _find_repo_root(start: Path) -> Path:
    """Walk up from start until a .git directory is found (High fix #4)."""
    current = start.resolve()
    for _ in range(10):
        if (current / ".git").exists():
            return current
        parent = current.parent
        if parent == current:
            break
        current = parent
    return start.resolve()


# ---------------------------------------------------------------------------
# Glossary and system prompt
# ---------------------------------------------------------------------------


def _glossary_line(ru: str, en: str, only_as: str) -> str:
    """One glossary line; a term that is also an ordinary word carries where it applies."""
    if not only_as:
        return f"  {ru} → {en}"
    return f"  {ru} → {en} (only as {only_as}; elsewhere translate the word as an ordinary word)"


def _build_system_prompt(
    style_path: Path, glossary: dict, manifest: dict, scopes: dict[str, str] | None = None
) -> str:
    """Assemble three-layer system prompt: style + glossary + exclusions."""
    style_text = style_path.read_text(encoding="utf-8") if style_path.exists() else ""

    exclusions = manifest.get("exclusions", {})
    id_patterns = exclusions.get("id_patterns", [])
    proper_names = exclusions.get("proper_names", [])

    scopes = scopes or {}
    glossary_lines = "\n".join(_glossary_line(ru, en, scopes.get(ru, "")) for ru, en in glossary.items())
    id_pattern_lines = "\n".join(f"  - {p}" for p in id_patterns)
    proper_name_lines = "\n".join(f"  - {n}" for n in proper_names)

    return (
        "You are a technical translator converting IWE documentation from Russian to English.\n\n"
        f"# Style Rules\n{style_text}\n\n"
        f"# Glossary (use these translations exactly)\n{glossary_lines}\n\n"
        "# Do Not Translate\n"
        "## Identifier patterns (never translate or alter; the Style Rules say which references to drop)\n"
        f"{id_pattern_lines}\n\n"
        f"## Proper nouns (keep verbatim)\n{proper_name_lines}\n\n"
        "# Output Constraint\n"
        "The published English output must contain no Cyrillic characters. "
        "Translate natural-language text even when it appears in an inline code example; "
        "only the identifier patterns and proper nouns above remain verbatim.\n\n"
        "# Terms outside the glossary\n"
        "If you translate a Russian system term (a named concept, method, role, artifact "
        "or step of the platform) that is not in the Glossary, list it after the body in an "
        "<unlisted_terms> block, one per line as `Russian term → English name you used`. "
        "Do not list ordinary words. Leave the block empty if there are none.\n\n"
        "# Output Format\n"
        "Return the translation in the same XML-tag structure you were given "
        "(<frontmatter_values> if present, then <body>), followed by the "
        "<unlisted_terms> block.\n"
        "Do not add explanations or commentary — return only the translated content."
    )


# ---------------------------------------------------------------------------
# Discover mode
# ---------------------------------------------------------------------------


def _record_term(
    term: str,
    line: str,
    glossary_keys: set,
    proper_names: set,
    id_patterns: list,
    term_freq: dict,
    term_context: dict,
) -> None:
    """Record a candidate term if not already known."""
    if term in glossary_keys or term in proper_names:
        return
    for pat in id_patterns:
        if pat.fullmatch(term):
            return
    if term not in term_freq:
        term_freq[term] = 0
        term_context[term] = line.strip()
    term_freq[term] += 1


def run_discover(args: argparse.Namespace, manifest: dict, glossary: dict) -> int:
    """Find Cyrillic terms not in glossary. Writes CSV to stdout."""
    exclusions = manifest.get("exclusions", {})
    id_patterns = [re.compile(p) for p in exclusions.get("id_patterns", [])]
    proper_names = set(exclusions.get("proper_names", []))
    glossary_keys = set(glossary.keys())

    term_freq: dict[str, int] = {}
    term_context: dict[str, str] = {}

    for file_arg in args.files:
        file_path = Path(file_arg)
        if not file_path.exists():
            print(f"# WARNING: file not found: {file_path}", file=sys.stderr)
            continue
        text = file_path.read_text(encoding="utf-8")
        clean = strip_code_for_guard(text)
        for line in clean.split("\n"):
            # ALL-CAPS Cyrillic 2+ chars (High fix #1: catches abbreviations like МИМ)
            for m in CYRILLIC_ALL_CAPS_RE.finditer(line):
                _record_term(
                    m.group(), line, glossary_keys, proper_names,
                    id_patterns, term_freq, term_context,
                )
            # Mixed-case 4+ chars; skip pure ALL-CAPS already matched above
            for m in CYRILLIC_MIXED_RE.finditer(line):
                if not CYRILLIC_ALL_CAPS_RE.fullmatch(m.group()):
                    _record_term(
                        m.group(), line, glossary_keys, proper_names,
                        id_patterns, term_freq, term_context,
                    )

    writer = csv.writer(sys.stdout)
    writer.writerow(["term_ru", "frequency", "example_context"])
    for term, freq in sorted(term_freq.items(), key=lambda x: -x[1]):
        if freq >= 2:
            writer.writerow([term, freq, term_context[term][:120]])
    return 0


# ---------------------------------------------------------------------------
# Translate mode
# ---------------------------------------------------------------------------


def _translatable(text: str, translate_keys: list[str]) -> str:
    """Body plus the translated frontmatter values: other keys (aliases, ids) are not translated."""
    meta, body = parse_frontmatter(text)
    values = [meta[k] for k in translate_keys if isinstance(meta.get(k), str)]
    return "\n".join([*values, body])


def _translatable_text(file_path: Path, translate_keys: list[str]) -> str:
    return _translatable(file_path.read_text(encoding="utf-8"), translate_keys)


def _emphasis_bounded(body: str) -> str:
    """Whole-term pattern: Markdown emphasis allowed at a word boundary, including in multiword spans."""
    return rf"(?<!\w)_{{0,3}}{body}_{{0,3}}(?!\w)"


def _inflected_word(word: str) -> str:
    """One word of a term in any case form: its stem plus an optional Russian ending.

    «мастерство» → «мастерств»; a word ending in a consonant is its own stem
    («шаг», «синк»). A stem shorter than MIN_STEM, or a word without Cyrillic,
    is matched exactly.
    """
    if not CYRILLIC_RE.search(word):
        return re.escape(word)
    stem = RU_ADJECTIVE_ENDING_RE.sub("", word)
    if stem == word:
        stem = RU_FINAL_LETTER_RE.sub("", word)
    if len(stem) < MIN_STEM:
        return re.escape(word)
    return rf"{re.escape(stem)}(?:{RU_ENDINGS})?"


def _paragraphs(text: str) -> list[str]:
    """Blank-line separated paragraphs, empty ones dropped."""
    return [p for p in PARAGRAPH_SPLIT_RE.split(text) if p.strip()]


def _english_in(english: str, text: str) -> bool:
    """The English name occurs in the text as whole words, ignoring case."""
    words = english.casefold().split()
    if not words:
        return False
    body = r"\s+".join(re.escape(w) for w in words)
    return re.search(rf"(?<!\w){body}(?!\w)", text.casefold()) is not None


def local_terms_used(text: str, unapproved: dict[str, str]) -> list[tuple[str, str]]:
    """Local-glossary candidates whose Russian form occurs in the source text.

    Match whole terms outside code, ignoring case and allowing Markdown emphasis.
    Case forms are found separately by local_case_forms_used.
    """
    haystack = strip_code_for_guard(text).casefold()
    return [
        (ru, en)
        for ru, en in unapproved.items()
        if re.search(_emphasis_bounded(re.escape(ru.casefold())), haystack)
    ]


def local_case_forms_used(
    text: str, unapproved: dict[str, str], translated: str
) -> list[tuple[str, str, str]]:
    """Candidates met only in a case form: (term, English name, the form in the text).

    «на мастерстве» counts for «Мастерство» only when the candidate's English
    name stands in the paired paragraph of the translation. Paragraphs pair in
    order when both texts have the same number of them; otherwise the whole
    translation is searched. A lookalike word with the English name nearby
    («среди» and Environment) still matches, so the report shows the form.
    Both texts must have the same layout (_translatable) for paragraphs to pair.
    """
    source = strip_code_for_guard(text).casefold()
    exact = {ru for ru, _ in local_terms_used(text, unapproved)}
    src_pars = _paragraphs(source)
    out = strip_code_for_guard(translated)
    out_pars = _paragraphs(out)
    paired = len(src_pars) == len(out_pars)
    found = []
    for ru, en in unapproved.items():
        if ru in exact:
            continue
        pattern = _emphasis_bounded(r"\s+".join(_inflected_word(w) for w in ru.casefold().split()))
        for i, par in enumerate(src_pars):
            m = re.search(pattern, par)
            if m and _english_in(en, out_pars[i] if paired else out):
                found.append((ru, en, m.group(0).strip("_")))
                break
    return found


def bold_spans(text: str) -> list[str]:
    """Text of **bold** spans outside code, in order."""
    return [m.group(1).strip() for m in BOLD_SPAN_RE.finditer(strip_code_for_guard(text))]


def _approved_rendering(
    phrase: str, english: str, glossary: dict[str, str], unapproved: dict[str, str]
) -> bool:
    """True when the English is the approved name of this term, or of a longer approved term that starts with it.

    A longer entry covers a shorter bold name only when the English in the
    document is that entry's approved English. «Исполнитель» → Work Executor is
    covered by «Исполнитель работы». «Верификатор» → Verifier is not covered by
    «Верификатор допуска» → Admission class verifier. A local-glossary candidate
    is not an approved name.
    """
    if not english:
        return False
    approved = {ru: en for ru, en in glossary.items() if ru not in unapproved}
    p = phrase.casefold()
    en = english.casefold()
    for ru, name in approved.items():
        key = ru.casefold()
        if key == p or key.startswith(p + " ") or key.startswith(p + "-"):
            if name.casefold() == en:
                return True
    return False


def omitted_bold_terms(
    source_text: str,
    translated: str,
    glossary: dict[str, str],
    unapproved: dict[str, str],
    already: set[str],
) -> list[tuple[str, str]]:
    """Bold Russian names translated without an approved name and without a model confession.

    Spans are paired in order. When the two texts have different numbers of bold
    spans, the English name is unknown and the row says «не названо».
    """
    src = bold_spans(source_text)
    out = bold_spans(translated)
    paired = len(src) == len(out)
    seen = set(already)
    rows: list[tuple[str, str]] = []
    local = {ru.casefold(): en for ru, en in unapproved.items()}
    for i, ru in enumerate(src):
        key = ru.casefold()
        if not CYRILLIC_RE.search(ru) or key in seen:
            continue
        en = out[i].strip() if paired and i < len(out) else ""
        if paired and _approved_rendering(ru, en, glossary, unapproved):
            continue
        if paired and key in local and en.casefold() == local[key].casefold():
            continue
        seen.add(key)
        rows.append((ru, en if en else REPORT_EN_UNNAMED))
    return rows


def unapproved_report_items(
    rel: str,
    source_text: str,
    glossary: dict[str, str],
    unapproved: dict[str, str],
    unlisted: list[tuple[str, str]],
    translated: str | None = None,
) -> list[dict[str, str]]:
    """Report rows for one file: every unapproved English name that may appear in its translation.

    Model-chosen names come from the model's own list and, when that list is
    short, from bold Russian names paired with the bold English in the document.
    """
    items = [
        {"file": rel, "term_ru": ru, "term_en": en, "source": REPORT_SOURCE_LOCAL}
        for ru, en in local_terms_used(source_text, unapproved)
    ]
    if translated is not None:
        items += [
            {"file": rel, "term_ru": ru, "term_en": en, "source": REPORT_SOURCE_LOCAL, "found_as": form}
            for ru, en, form in local_case_forms_used(source_text, unapproved, translated)
        ]
    known = {ru.casefold() for ru in glossary}
    seen: set[str] = set()
    for ru, en in unlisted:
        key = ru.casefold()
        if key in known or key in seen:
            continue  # the model listed a glossary term anyway, or repeated itself
        seen.add(key)
        items.append({"file": rel, "term_ru": ru, "term_en": en, "source": REPORT_SOURCE_MODEL})
    if translated is not None:
        already = {it["term_ru"].casefold() for it in items}
        for ru, en in omitted_bold_terms(source_text, translated, glossary, unapproved, already):
            items.append({"file": rel, "term_ru": ru, "term_en": en, "source": REPORT_SOURCE_MODEL})
    return items


def _source_note(item: dict[str, str]) -> str:
    """Source of a report row; a case-form match also names the word found in the text."""
    form = item.get("found_as")
    return f"{item['source']}, in the text: «{form}»" if form else item["source"]


def print_unapproved_report(items: list[dict[str, str]]) -> None:
    """Show the report in the run log and, on GitHub Actions, in the job summary."""
    if not items:
        print("Unapproved terms: none", file=sys.stderr)
        return
    print(f"Unapproved terms ({len(items)}): Russian term → name used [source] — file", file=sys.stderr)
    for it in items:
        print(f"  {it['term_ru']} → {it['term_en']} [{_source_note(it)}] — {it['file']}", file=sys.stderr)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        lines = [
            "### Unapproved terms (WP-620)",
            "",
            "| Russian term | Name used | Source | File |",
            "|---|---|---|---|",
        ]
        lines += [f"| {it['term_ru']} | {it['term_en']} | {_source_note(it)} | {it['file']} |" for it in items]
        with open(summary, "a", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")


SKIP_MARKER = "# TRANSLATION SKIPPED\n"


def _has_translation(out_path: Path) -> bool:
    return out_path.exists() and not out_path.read_text(encoding="utf-8").startswith(SKIP_MARKER)


def run_translate(
    args: argparse.Namespace,
    manifest: dict,
    glossary: dict,
    unapproved: dict[str, str] | None = None,
    report: list[dict[str, str]] | None = None,
    scopes: dict[str, str] | None = None,
    skipped: list[str] | None = None,
) -> int:
    """Translate files and write output to --output-dir.

    Every unapproved English name that may appear in the output (local-glossary
    candidate or a name the model chose for a term outside the glossary) is
    printed and, if ``report`` is given, appended to it (WP-620 Ф4). Files the
    model could not translate are appended to ``skipped``.
    """
    if not args.output_dir:
        print("ERROR: --output-dir is required for translate mode", file=sys.stderr)
        return 1

    style_path = Path(args.style)
    output_dir = Path(args.output_dir)
    translate_keys: list[str] = manifest.get("frontmatter_translate_keys", [])

    client = _make_client()
    system_prompt = _build_system_prompt(style_path, glossary, manifest, scopes)
    model: str = args.model

    repo_root = _find_repo_root(Path.cwd())
    exit_code = 0
    run_items: list[dict[str, str]] = []

    for file_arg in args.files:
        file_path = Path(file_arg).resolve()
        # Mirror repo directory structure in output (High fix #4)
        try:
            rel = file_path.relative_to(repo_root)
        except ValueError:
            rel = Path(file_path.name)

        out_path = output_dir / rel
        out_path.parent.mkdir(parents=True, exist_ok=True)

        print(f"Translating: {rel}", file=sys.stderr)
        unlisted: list[tuple[str, str]] = []
        translated, violations = translate_file(
            file_path, system_prompt, translate_keys, client, model, unlisted=unlisted
        )

        if violations and violations[0].startswith(
            ("file_too_large", "translation_truncated", "translation_rejected")
        ):
            print(f"  SKIP {violations[0]}", file=sys.stderr)
            if skipped is not None:
                skipped.append(str(rel))
            # An older translation beats a marker in the published distribution.
            if _has_translation(out_path):
                print(f"  KEPT the previous translation of {rel}", file=sys.stderr)
            else:
                out_path.write_text(f"{SKIP_MARKER}# {violations[0]}\n", encoding="utf-8")
            # A skipped file is a missing translation, not a cosmetic nit —
            # visible at the same rc=2 tier as ASCII-guard warnings rather
            # than a silent exit 0 (both prior skip paths did this).
            exit_code = 2
            continue

        out_path.write_text(translated, encoding="utf-8")
        file_items = unapproved_report_items(
            str(rel), _translatable_text(file_path, translate_keys), glossary, unapproved or {},
            # Same layout on both sides, so paragraphs pair (WP-620 Ф4).
            unlisted, _translatable(translated, translate_keys),
        )
        if any(it["term_en"] == REPORT_EN_UNNAMED for it in file_items):
            print(f"  WARN bold Russian name missing from the report in {rel}", file=sys.stderr)
            exit_code = 2
        run_items += file_items

        if violations:
            print(f"  WARN ASCII-guard violations in {rel}:", file=sys.stderr)
            for v in violations:
                print(f"    {v}", file=sys.stderr)
            exit_code = 2
        else:
            print(f"  OK", file=sys.stderr)

    print_unapproved_report(run_items)
    if report is not None:
        report.extend(run_items)
    return exit_code


# ---------------------------------------------------------------------------
# Delta mode (WP-415 Ф-В2: translate only category-D files changed since last sync)
# ---------------------------------------------------------------------------


def _category_d_files(repo_root: Path, manifest: dict) -> list[Path]:
    """Expand category-D manifest patterns to concrete tracked .md files.

    `exclude` entries are relative paths for files swept in by a directory
    pattern (e.g. `docs/`) that don't belong in auto-translate — typically
    blank templates whose frontmatter holds structural identifiers rather
    than prose (see translation-manifest.yaml comment).
    """
    category_d = manifest.get("categories", {}).get("D", {})
    patterns: list[str] = category_d.get("files", [])
    excluded = {repo_root / rel for rel in category_d.get("exclude", [])}
    found: list[Path] = []
    for pattern in patterns:
        candidate = repo_root / pattern
        if candidate.is_file():
            found.append(candidate)
        elif candidate.is_dir():
            found.extend(sorted(candidate.rglob("*.md")))
    return [f for f in found if f not in excluded]


def _git_changed_since(repo_root: Path, since_sha: str) -> set[Path]:
    """Absolute paths changed between since_sha and HEAD (raises on git failure)."""
    result = subprocess.run(
        ["git", "diff", "--name-only", f"{since_sha}..HEAD"],
        cwd=repo_root, capture_output=True, text=True, check=True,
    )
    return {repo_root / line for line in result.stdout.splitlines() if line.strip()}


def _drop_removed_documents(repo_root: Path, manifest: dict, since_sha: str, output_dir: Path) -> list[str]:
    """Delete translations of category-D documents removed or renamed since since_sha.

    Without this the English tree keeps every document the source once had. It also matters
    when a release tag is translated after newer commits of main: documents added since the
    tag count as removed here, and the next run on main brings them back (WP-529 F288).
    """
    result = subprocess.run(
        ["git", "diff", "--name-only", "-z", "--no-renames", "--diff-filter=D", f"{since_sha}..HEAD"],
        cwd=repo_root, capture_output=True, text=True, check=True,
    )
    category_d = manifest.get("categories", {}).get("D", {})
    excluded = set(category_d.get("exclude", []))
    patterns = [pattern.rstrip("/") for pattern in category_d.get("files", [])]
    dropped: list[str] = []
    for rel in filter(None, result.stdout.split("\0")):
        covered = any(rel == pattern or rel.startswith(f"{pattern}/") for pattern in patterns)
        translation = output_dir / rel
        if covered and rel.endswith(".md") and rel not in excluded and translation.is_file():
            translation.unlink()
            dropped.append(rel)
    return dropped


def _git_head_sha(repo_root: Path) -> str:
    result = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=repo_root, capture_output=True, text=True, check=True,
    )
    return result.stdout.strip()


def _write_state_file(
    state_path: Path,
    sha: str,
    files_translated: list[str],
    unapproved_terms: list[dict[str, str]] | None = None,
    files_skipped: list[str] | None = None,
) -> None:
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state = {
        "schema_version": 1,
        "last_synced_sha": sha,
        "last_run_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "files_translated": files_translated,
        # Not translated in this run; the next delta run takes them again.
        "files_skipped": files_skipped or [],
        # WP-620 Ф4: unapproved English names used in this run, for review
        "unapproved_terms": unapproved_terms or [],
    }
    state_path.write_text(
        yaml.dump(state, allow_unicode=True, default_flow_style=False), encoding="utf-8"
    )


def run_delta(
    args: argparse.Namespace,
    manifest: dict,
    glossary: dict,
    unapproved: dict[str, str] | None = None,
    scopes: dict[str, str] | None = None,
) -> int:
    """Translate category-D files changed since `.translation-state.yaml`
    and the ones the previous run skipped.

    First run (no state file / no last_synced_sha) translates the full
    category-D set — there is no baseline to diff against yet.
    """
    if not args.output_dir:
        print("ERROR: --output-dir is required for delta mode", file=sys.stderr)
        return 1

    repo_root = _find_repo_root(Path.cwd())
    output_dir = Path(args.output_dir)

    state: dict = {}
    if args.state_file:
        state_file = Path(args.state_file)
        if state_file.exists():
            with state_file.open(encoding="utf-8") as f:
                state = yaml.safe_load(f) or {}
    last_sha = state.get("last_synced_sha")

    d_files = _category_d_files(repo_root, manifest)
    if last_sha:
        changed = _git_changed_since(repo_root, last_sha)
        dropped = _drop_removed_documents(repo_root, manifest, last_sha, output_dir)
        if dropped:
            print(f"Removed with their source: {', '.join(dropped)}", file=sys.stderr)
        retry = set(state.get("files_skipped") or [])
        targets = [f for f in d_files if f in changed or str(f.relative_to(repo_root)) in retry]
    else:
        targets = d_files

    head_sha = _git_head_sha(repo_root)

    if not targets:
        print("No category-D files changed since last sync — nothing to translate.", file=sys.stderr)
        _write_state_file(output_dir / ".translation-state.yaml", head_sha, [])
        return 0

    args.files = [str(f) for f in targets]
    report: list[dict[str, str]] = []
    skipped: list[str] = []
    exit_code = run_translate(args, manifest, glossary, unapproved, report, scopes, skipped)

    # A kept older translation is not this run's output: checking it against
    # the new source would fail the delivery of every other file.
    rel_targets = [
        rel for rel in (str(f.relative_to(repo_root)) for f in targets)
        if rel not in skipped or not _has_translation(output_dir / rel)
    ]
    _write_state_file(output_dir / ".translation-state.yaml", head_sha, rel_targets, report, skipped)
    if skipped and os.environ.get("GITHUB_ACTIONS") == "true":
        # The run stays green on skipped files, so name them on the run page.
        print(f"::warning::Not translated, will be retried by the next run: {', '.join(skipped)}")
    return exit_code


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------


def main() -> int:
    parser = argparse.ArgumentParser(
        description="IWE document translator (RU → EN). WP-415 translation pipeline."
    )
    parser.add_argument(
        "--mode",
        choices=["translate", "discover", "delta"],
        default="translate",
        help="translate: call the model API and write output; "
             "discover: find untranslated terms (CSV to stdout); "
             "delta: translate only category-D files changed since last sync",
    )
    parser.add_argument(
        "--manifest",
        default=str(DEFAULT_MANIFEST),
        help="Path to translation-manifest.yaml",
    )
    parser.add_argument(
        "--style",
        default=str(DEFAULT_STYLE),
        help="Path to EN doc style rules markdown",
    )
    parser.add_argument(
        "--model",
        default=DEFAULT_MODEL,
        help=f"Model ID on OpenRouter (default: {DEFAULT_MODEL})",
    )
    parser.add_argument(
        "--output-dir",
        default=None,
        help="Output directory for translated files (translate/delta modes)",
    )
    parser.add_argument(
        "--state-file",
        default=None,
        help="Path to .translation-state.yaml (delta mode: last_synced_sha source)",
    )
    parser.add_argument(
        "files",
        nargs="*",
        help="Files to process (translate/discover modes; ignored in delta mode)",
    )
    args = parser.parse_args()

    if args.mode in ("translate", "discover") and not args.files:
        print(f"ERROR: --mode={args.mode} requires at least one file argument", file=sys.stderr)
        return 1

    manifest_path = Path(args.manifest)
    if not manifest_path.exists():
        print(f"ERROR: manifest not found: {manifest_path}", file=sys.stderr)
        return 1

    with manifest_path.open(encoding="utf-8") as f:
        manifest = yaml.safe_load(f) or {}

    # Glossary paths in the manifest are relative to the manifest's directory (template root).
    try:
        loaded = load_glossary(manifest, manifest_path.parent)
    except GlossaryError as exc:
        print(f"ERROR: glossary: {exc}", file=sys.stderr)
        return 1
    for note in loaded.notes:
        print(f"GLOSSARY NOTE: {note}", file=sys.stderr)
    glossary = loaded.as_mapping()
    unapproved = loaded.unapproved_mapping()
    scopes = loaded.scope_mapping()

    if args.mode == "discover":
        return run_discover(args, manifest, glossary)
    if args.mode == "delta":
        return run_delta(args, manifest, glossary, unapproved, scopes)
    return run_translate(args, manifest, glossary, unapproved, scopes=scopes)


if __name__ == "__main__":
    sys.exit(main())
