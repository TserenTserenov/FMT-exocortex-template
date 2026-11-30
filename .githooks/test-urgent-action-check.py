"""Acceptance of the staged-input gate; all sender transports are test stubs."""

import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
GATE = REPO / ".githooks/urgent-action-check"
FILES = shlex.split(re.search(r"^FILES=\((.*)\)$", GATE.read_text(), re.M).group(1))
SOURCE = FILES[0]
# A hook caller can export GIT_DIR/INDEX/WORK_TREE; fixtures own their repositories.
CLEAN_ENV = {
    key: value for key, value in os.environ.items() if not key.startswith("GIT_")
}


class StagedGateTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="urgent-gate-test-")
        self.addCleanup(self.temp.cleanup)
        self.repo = Path(self.temp.name)
        for name in FILES:
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(REPO / name, path)
        self.git("init", "-q")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        # Enable the real author hook branch in the template fixture.
        self.git(
            "remote",
            "add",
            "origin",
            "git@github.com:tserentserenov/fmt-exocortex-template.git",
        )
        self.git("add", "--", *FILES)
        self.original = (self.repo / SOURCE).read_text()
        self.assertIn("Что делать:", self.original)
        self.broken = self.original.replace("Что делать:", "Пояснение:")

    def git(self, *args, env=None):
        return subprocess.run(
            ["git", *args],
            cwd=self.repo,
            env=CLEAN_ENV if env is None else env,
            text=True,
            capture_output=True,
            check=True,
        ).stdout

    def gate(self, env=None):
        return subprocess.run(
            ["bash", ".githooks/urgent-action-check", "--all"],
            cwd=self.repo,
            env=CLEAN_ENV if env is None else env,
            text=True,
            capture_output=True,
            timeout=150,
            check=False,
        )

    def stage_broken(self, env=None):
        (self.repo / SOURCE).write_text(self.broken)
        self.git("add", "--", SOURCE, env=env)
        (self.repo / SOURCE).write_text(self.original)

    def test_bad_index_good_worktree_is_rejected_by_real_pre_commit(self):
        self.stage_broken()
        result = subprocess.run(
            ["git", "-c", "core.hooksPath=.githooks", "commit", "-m", "fixture"],
            cwd=self.repo,
            env=CLEAN_ENV,
            text=True,
            capture_output=True,
            timeout=150,
            check=False,
        )
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        # Ensure it is the action gate, not a later unrelated hook, that rejects.
        self.assertRegex(result.stdout + result.stderr, "AssertionError|FAIL|❌")
        self.assertNotIn("secret corpus", result.stdout + result.stderr)

    def test_good_index_bad_worktree_is_accepted(self):
        (self.repo / SOURCE).write_text(self.broken)
        result = self.gate()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_alternative_commit_index_is_respected(self):
        alternate = self.repo / "alternative-index"
        shutil.copy2(self.repo / ".git/index", alternate)
        env = {**CLEAN_ENV, "GIT_INDEX_FILE": str(alternate)}
        self.stage_broken(env)
        result = self.gate(env)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertRegex(result.stdout + result.stderr, "AssertionError|FAIL|❌")
        self.assertEqual(self.git("show", ":" + SOURCE), self.original)

    def test_missing_staged_test_is_rejected(self):
        test = next(name for name in FILES if "/tests/" in name)
        self.git("update-index", "--force-remove", "--", test)
        result = self.gate()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("missing/non-regular staged input: " + test, result.stderr)


if __name__ == "__main__":
    unittest.main()
