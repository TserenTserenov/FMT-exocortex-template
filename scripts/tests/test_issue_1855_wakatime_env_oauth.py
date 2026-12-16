"""
Issue #1855: WAKATIME_OAUTH_TOKEN written as `export WAKATIME_OAUTH_TOKEN=...`
in ~/.wakatime.env was ignored when the variable was not in the environment
(non-interactive shell), so past days failed with HTTP 403 on the plugin key.

wakatime-day-total.py must:
  1. Take the token from ~/.wakatime.env (`export` prefix, quoted value) and
     call summaries with a Bearer header.
  2. Prefer the token from os.environ over the file.
No network: urllib.request.urlopen is replaced by a fake. HOME is a temp dir.
"""

import importlib.util
import io
import json
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).parent.parent / "wakatime-day-total.py"
# Obviously fake values; never real credentials.
FILE_TOKEN = "fake-file-oauth"
ENV_TOKEN = "fake-env-oauth"
TARGET = "2026-01-02"


def load_module():
    spec = importlib.util.spec_from_file_location("wakatime_day_total_1855", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class FakeResponse(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()
        return False


class FakeSummaries:
    """Answers summaries only; records the Authorization header."""

    def __init__(self):
        self.auth = []

    def __call__(self, req, timeout=None):
        assert "/summaries?" in req.full_url, req.full_url
        self.auth.append(req.get_header("Authorization"))
        body = {
            "data": [{"range": {"date": TARGET}, "grand_total": {"total_seconds": 90}}]
        }
        return FakeResponse(json.dumps(body).encode())


def run(monkeypatch, capsys, tmp_path, env_token=None):
    (tmp_path / ".wakatime.env").write_text(
        f'# comment\nexport WAKATIME_OAUTH_TOKEN="{FILE_TOKEN}"\n', encoding="utf-8"
    )
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.delenv("WAKATIME_API_KEY", raising=False)
    if env_token is None:
        monkeypatch.delenv("WAKATIME_OAUTH_TOKEN", raising=False)
    else:
        monkeypatch.setenv("WAKATIME_OAUTH_TOKEN", env_token)
    module = load_module()
    fake = FakeSummaries()
    monkeypatch.setattr(module.urllib.request, "urlopen", fake)
    monkeypatch.setattr(sys, "argv", ["wakatime-day-total.py", TARGET])
    code = 0
    try:
        module.main()
    except SystemExit as exc:
        code = exc.code
    out = capsys.readouterr()
    return code, out.out, out.err, fake.auth


def test_token_from_env_file_with_export(monkeypatch, capsys, tmp_path):
    code, out, err, auth = run(monkeypatch, capsys, tmp_path)
    assert code == 0, out
    assert out.strip() == "90"
    assert auth == [f"Bearer {FILE_TOKEN}"]
    assert FILE_TOKEN not in out + err


def test_environment_wins_over_file(monkeypatch, capsys, tmp_path):
    code, out, _err, auth = run(monkeypatch, capsys, tmp_path, env_token=ENV_TOKEN)
    assert code == 0, out
    assert auth == [f"Bearer {ENV_TOKEN}"]
