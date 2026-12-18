"""Calendar setup and the actual reader, against a synthetic Google account."""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    "calendar_setup", ROOT / "setup/optional/setup-calendar.py"
)
calendar_setup = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(calendar_setup)


class FakeGoogle:
    def __init__(self):
        self.calendars = []
        self.created = []
        self.fail_after_creation = None
        self.hide_until_visible = None

    def request(self, method, url, *, headers, timeout, allow_redirects, **options):
        from requests import Timeout

        assert headers == {"Authorization": "Bearer synthetic-access"}
        assert timeout and not allow_redirects
        if method == "GET" and url.endswith("/users/me/calendarList"):
            assert options["params"]["showHidden"] == "true"
            if "pageToken" not in options["params"]:
                return SimpleNamespace(
                    status_code=200,
                    json=lambda: {"items": [], "nextPageToken": "last"},
                )
            assert options["params"]["pageToken"] == "last"
            data = {
                "items": [
                    row
                    for row in self.calendars
                    if row["summary"] != self.hide_until_visible
                ]
            }
        else:
            assert method == "POST" and url.endswith("/calendars")
            name = options["json"]["summary"]
            self.created.append(name)
            data = {
                "id": f"calendar-{len(self.created)}",
                "summary": name,
                "accessRole": "owner",
            }
            self.calendars.append(data)
            if name == self.fail_after_creation:
                raise Timeout()
        return SimpleNamespace(status_code=200, json=lambda: data)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        return None

    def close(self):
        pass


class CalendarSetupTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        try:
            import google_auth_oauthlib  # noqa: F401
            import ruamel.yaml  # noqa: F401
        except ImportError as exc:
            raise unittest.SkipTest(
                "optional calendar setup dependencies are unavailable"
            ) from exc

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.workspace = Path(temporary.name)
        self.client_file = self.workspace / "desktop.json"
        self.client_file.write_text(
            json.dumps(
                {
                    "installed": {
                        "client_id": "synthetic-client",
                        "client_secret": "fixture",
                    }
                }
            ),
            encoding="utf-8",
        )
        self.config = self.workspace / "settings'copy.yaml"
        self.credentials = self.workspace / "secrets/google-calendar"
        self.google = FakeGoogle()
        self.args = SimpleNamespace(
            client_secrets=self.client_file,
            config=self.config,
            credentials_file=self.credentials,
            calendar=["Мои встречи", "Мои сроки"],
            retry_unconfirmed=False,
        )

    def configure(self):
        access = SimpleNamespace(
            token="synthetic-access",
            refresh_token="fixture-refresh",
            granted_scopes=calendar_setup.SCOPES,
        )

        def refresh(credentials, _request):
            credentials.token = access.token

        with (
            patch("requests.Session", return_value=self.google),
            patch(
                "google.oauth2.credentials.Credentials.refresh",
                autospec=True,
                side_effect=refresh,
            ),
            patch(
                "google_auth_oauthlib.flow.InstalledAppFlow.from_client_config"
            ) as make_flow,
        ):
            run_flow = make_flow.return_value.run_local_server
            run_flow.return_value = access
            already_connected = self.credentials.exists()
            calendar_setup.setup(self.args)
            if already_connected:
                make_flow.assert_not_called()
            else:
                make_flow.assert_called_once()
                run_flow.assert_called_once()
                self.assertEqual(run_flow.call_args.kwargs["host"], "127.0.0.1")
                self.assertTrue(
                    make_flow.call_args.kwargs["autogenerate_code_verifier"]
                )
                self.assertEqual(
                    make_flow.call_args.kwargs["scopes"], calendar_setup.SCOPES
                )

    def test_setup_repeat_and_read_meeting(self):
        import yaml

        self.configure()
        self.configure()
        self.assertEqual(self.google.created, self.args.calendar)
        self.assertEqual(self.credentials.stat().st_mode & 0o777, 0o600)
        self.assertEqual(
            yaml.safe_load(self.config.read_text())["day_open"]["calendar_ids"],
            ["calendar-1", "calendar-2"],
        )

        stub = self.workspace / "curl"
        stub.write_text(
            f"#!{sys.executable}\n"
            "import json, sys\n"
            "args = sys.argv[1:]\n"
            "if 'https://oauth2.googleapis.com/token' in args:\n"
            "    assert 'refresh_token=fixture-refresh' in args\n"
            "    data = {'access_token': 'synthetic-access'}\n"
            "else:\n"
            "    assert 'Authorization: Bearer synthetic-access' in args\n"
            "    assert '/calendars/calendar-1/events' in args[-1] or '/calendars/calendar-2/events' in args[-1]\n"
            "    data = {'items': []}\n"
            "    if '/calendars/calendar-1/events' in args[-1]:\n"
            "        data['items'] = [{'id': 'meeting-one', 'summary': 'Встреча редакторов', "
            "'start': {'dateTime': '2026-12-19T06:00:00Z'}, 'end': {'dateTime': '2026-12-19T07:00:00Z'}}]\n"
            "print(json.dumps(data))\n",
            encoding="utf-8",
        )
        stub.chmod(0o700)
        env = os.environ | {
            "PATH": os.pathsep.join(
                [
                    str(self.workspace),
                    str(Path(sys.executable).parent),
                    os.environ["PATH"],
                ]
            ),
            "IWE_GOOGLE_CALENDAR_CREDENTIALS_FILE": str(self.credentials),
            "IWE_ROOT": str(self.workspace),
        }
        result = subprocess.run(
            [
                "bash",
                os.environ.get(
                    "IWE_CALENDAR_READER_UNDER_TEST",
                    str(ROOT / "scripts/server-calendar.sh"),
                ),
                "--json",
                "--tz",
                "Asia/Nicosia",
                "2026-12-19",
                str(self.config),
            ],
            env=env,
            capture_output=True,
            text=True,
            timeout=15,
            check=True,
        )
        envelope = json.loads(result.stdout)
        self.assertEqual(envelope["status"], "ok", (result.stdout, result.stderr))
        self.assertEqual(envelope["errors"], [])
        self.assertEqual(
            [(event["stable_id"], event["summary"]) for event in envelope["events"]],
            [("meeting-one", "Встреча редакторов")],
        )

    def test_uncertain_create_preserves_config_until_retry(self):
        initial = "# keep this comment\nday_open:\n  calendar_ids: [legacy]\n  interactive: false\n"
        self.config.write_text(initial, encoding="utf-8")
        self.google.fail_after_creation = "Мои сроки"
        with self.assertRaisesRegex(
            calendar_setup.SetupError, "Создание не подтверждено"
        ):
            self.configure()
        self.assertEqual(self.config.read_text(), initial)
        self.google.fail_after_creation = None
        self.google.hide_until_visible = "Мои сроки"
        with self.assertRaisesRegex(calendar_setup.SetupError, "пока не показал"):
            self.configure()
        self.assertEqual(self.google.created, self.args.calendar)
        self.assertEqual(self.config.read_text(), initial)
        self.google.hide_until_visible = None
        self.configure()
        self.assertEqual(self.google.created, self.args.calendar)
        config = self.config.read_text()
        self.assertIn("# keep this comment", config)
        self.assertIn("interactive: false", config)
        self.assertIn("legacy", config)
        self.assertIn("calendar-2", config)

    def test_duplicate_name_is_rejected_before_public_changes(self):
        self.google.calendars = [
            {"id": "owned", "summary": self.args.calendar[-1], "accessRole": "owner"},
            {"id": "shared", "summary": self.args.calendar[-1], "accessRole": "reader"},
        ]
        with self.assertRaisesRegex(calendar_setup.SetupError, "несколько календарей"):
            self.configure()
        self.assertEqual(self.google.created, [])
        self.assertFalse(self.config.exists())

    def test_existing_all_calendars_setting_is_preserved(self):
        initial = "day_open:\n  calendar_ids: [] # all calendars\n"
        self.config.write_text(initial, encoding="utf-8")
        self.configure()
        self.assertEqual(self.config.read_text(), initial)
        self.assertEqual(self.google.created, self.args.calendar)


if __name__ == "__main__":
    unittest.main()
