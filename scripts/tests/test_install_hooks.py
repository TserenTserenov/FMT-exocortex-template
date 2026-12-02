"""
Регрессионный тест install-hooks.sh (issue #342).

Скрипт раньше только бэкапил и делал исполняемым то, что уже лежало в
.githooks/ целевого репо, но нигде не копировал сам файл pre-push — на
установке, где .githooks/ существует, но содержит только pre-commit
(типичный случай для репо, заведённых до появления force-push guard'а,
WP-436), скрипт отчитывался "✅ Hooks wired", а pre-push так и оставался
отсутствующим. Фикс копирует недостающие хуки из канонического
seed/strategy/.githooks/ и падает с ⚠️/exit 1, если источник не найден —
вместо ложноположительного "готово".

Тест гоняет РЕАЛЬНЫЙ install-hooks.sh end-to-end на временном git-репо.
"""

import hashlib
import shlex
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).parent.parent.parent
SEED_STRATEGY = ROOT / "seed" / "strategy"
INSTALL_HOOKS = SEED_STRATEGY / "scripts" / "install-hooks.sh"
ROOT_INSTALL_HOOKS = ROOT / "scripts" / "install-hooks.sh"
CANONICAL_PRE_PUSH = SEED_STRATEGY / ".githooks" / "pre-push"
UPDATE_SH = ROOT / "update.sh"


def _init_repo(path: Path) -> None:
    path.mkdir(parents=True)
    subprocess.run(["git", "init", "-q"], cwd=path, check=True)


def _run_install_hooks(repo: Path, **env_overrides):
    env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(repo.parent)}
    env.update(env_overrides)
    return subprocess.run(
        ["bash", str(INSTALL_HOOKS), str(repo)],
        capture_output=True,
        text=True,
        env=env,
    )


def _extract_shell_function(name: str) -> str:
    source = UPDATE_SH.read_text(encoding="utf-8")
    start = source.index(f"{name}() {{")
    end = source.index("\n}\n", start) + 2
    return source[start:end]


def _update_backfill_script(
    workspace: Path,
    *,
    effective_governance: str | None = "custom-governance",
) -> str:
    parts = [
        "set -euo pipefail",
        f"SCRIPT_DIR={shlex.quote(str(ROOT))}",
        f"WORKSPACE_DIR={shlex.quote(str(workspace))}",
        "ENV_GOVERNANCE_REPO=",
        "SECRET_SCAN_GAPS=()",
        _extract_shell_function("effective_governance_repo"),
        _extract_shell_function("atomic_copy_executable"),
        _extract_shell_function("backfill_platform_hooks"),
        _extract_shell_function("report_secret_scan_gap_summary"),
    ]
    if effective_governance is not None:
        parts.append(f"EFFECTIVE_GOVERNANCE_REPO={shlex.quote(effective_governance)}")
    else:
        parts.extend(["unset EFFECTIVE_GOVERNANCE_REPO", "unset IWE_GOVERNANCE_REPO"])
    parts.extend(["backfill_platform_hooks", "report_secret_scan_gap_summary"])
    return "\n".join(parts)


def test_root_and_seed_installers_are_byte_identical():
    assert ROOT_INSTALL_HOOKS.read_bytes() == INSTALL_HOOKS.read_bytes()


def test_pre_existing_githooks_missing_pre_push_gets_it_copied(tmp_path):
    """Старая установка: .githooks/ есть, только pre-commit — pre-push должен появиться."""
    repo = tmp_path / "repo"
    _init_repo(repo)
    hooks_dir = repo / ".githooks"
    hooks_dir.mkdir()
    (hooks_dir / "pre-commit").write_text("#!/bin/bash\necho stub\n", encoding="utf-8")
    (hooks_dir / "pre-commit").chmod(0o755)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(Path(__file__).parent.parent.parent))

    assert result.returncode == 0, result.stdout + result.stderr
    pre_push = hooks_dir / "pre-push"
    assert pre_push.is_file(), "pre-push должен быть скопирован из канонического источника"
    assert pre_push.read_text(encoding="utf-8") == CANONICAL_PRE_PUSH.read_text(encoding="utf-8")
    assert pre_push.stat().st_mode & 0o111, "pre-push должен быть исполняемым"


def test_fresh_repo_gets_both_hooks(tmp_path):
    """Совсем свежий репо без .githooks/ вообще — оба хука должны появиться."""
    repo = tmp_path / "repo"
    _init_repo(repo)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(Path(__file__).parent.parent.parent))

    assert result.returncode == 0, result.stdout + result.stderr
    assert (repo / ".githooks" / "pre-commit").is_file()
    assert (repo / ".githooks" / "pre-push").is_file()


def test_repeated_install_never_overwrites_differing_local_hook(tmp_path):
    """WP-484 (31.08.2026): a hook that exists but differs from canonical is a
    local customization (e.g. a repo-specific composite pre-commit), not
    drift to repair — self-heal must warn and leave it alone, not back it up
    and replace it."""
    repo = tmp_path / "repo"
    _init_repo(repo)
    hooks_dir = repo / ".githooks"
    hooks_dir.mkdir()
    custom_pre_commit = "#!/bin/bash\necho custom\n"
    (hooks_dir / "pre-commit").write_text(custom_pre_commit, encoding="utf-8")

    first = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))
    assert first.returncode == 0, first.stdout + first.stderr
    assert (hooks_dir / "pre-commit").read_text(encoding="utf-8") == custom_pre_commit
    assert "отличается от канонического" in first.stdout + first.stderr
    assert not (repo / ".git" / "hook-backups").exists()

    second = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))
    assert second.returncode == 0, second.stdout + second.stderr
    assert (hooks_dir / "pre-commit").read_text(encoding="utf-8") == custom_pre_commit


def test_missing_canonical_source_fails_loud_not_silent_success(tmp_path):
    """Источник не найден — скрипт обязан упасть, а не рапортовать ложный успех."""
    repo = tmp_path / "repo"
    _init_repo(repo)
    fake_home = tmp_path / "fakehome"
    fake_home.mkdir()

    result = _run_install_hooks(
        repo, IWE_TEMPLATE="", IWE_ROOT=str(tmp_path / "nonexistent"), HOME=str(fake_home)
    )

    assert result.returncode != 0
    assert "не найден" in result.stdout or "не найден" in result.stderr
    assert "✅" not in result.stdout, "не должен утверждать успех, если хуков всё ещё нет"
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"],
        cwd=repo,
        capture_output=True,
        text=True,
    ).returncode != 0
    assert not (repo / ".githooks").exists()


def test_symlink_hook_file_is_refused_without_external_write_or_config(tmp_path):
    repo = tmp_path / "repo"
    _init_repo(repo)
    hooks_dir = repo / ".githooks"
    hooks_dir.mkdir()
    sentinel = tmp_path / "outside-hook"
    sentinel.write_text("outside sentinel\n", encoding="utf-8")
    (hooks_dir / "pre-commit").symlink_to(sentinel)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode != 0
    assert "symlink" in (result.stdout + result.stderr).lower()
    assert sentinel.read_text(encoding="utf-8") == "outside sentinel\n"
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"], cwd=repo
    ).returncode != 0


def test_second_symlink_hook_is_preflighted_before_first_hook_changes(tmp_path):
    repo = tmp_path / "repo"
    _init_repo(repo)
    hooks_dir = repo / ".githooks"
    hooks_dir.mkdir()
    pre_commit = hooks_dir / "pre-commit"
    pre_commit.write_text("#!/bin/bash\necho custom first hook\n", encoding="utf-8")
    pre_commit.chmod(0o755)
    sentinel = tmp_path / "outside-pre-push"
    sentinel.write_text("outside second-hook sentinel\n", encoding="utf-8")
    (hooks_dir / "pre-push").symlink_to(sentinel)
    pre_commit_before = pre_commit.read_bytes()
    git_config_before = (repo / ".git" / "config").read_bytes()

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode != 0
    assert "symlink" in (result.stdout + result.stderr).lower()
    assert pre_commit.read_bytes() == pre_commit_before
    assert sentinel.read_text(encoding="utf-8") == "outside second-hook sentinel\n"
    assert (repo / ".git" / "config").read_bytes() == git_config_before
    assert not (repo / ".git" / "hook-backups").exists()


def test_symlink_hook_directory_is_refused_without_external_write_or_config(tmp_path):
    repo = tmp_path / "repo"
    _init_repo(repo)
    outside = tmp_path / "outside-hooks"
    outside.mkdir()
    sentinel = outside / "sentinel"
    sentinel.write_text("outside directory sentinel\n", encoding="utf-8")
    (repo / ".githooks").symlink_to(outside, target_is_directory=True)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode != 0
    assert "symlink" in (result.stdout + result.stderr).lower()
    assert sentinel.read_text(encoding="utf-8") == "outside directory sentinel\n"
    assert not (outside / "pre-commit").exists()
    assert not (outside / "pre-push").exists()
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"], cwd=repo
    ).returncode != 0


def test_symlink_repository_is_refused_without_external_write_or_config(tmp_path):
    outside_repo = tmp_path / "outside-repo"
    _init_repo(outside_repo)
    sentinel = outside_repo / "sentinel"
    sentinel.write_text("outside repo sentinel\n", encoding="utf-8")
    repo_link = tmp_path / "repo-link"
    repo_link.symlink_to(outside_repo, target_is_directory=True)

    result = _run_install_hooks(repo_link, IWE_TEMPLATE=str(ROOT))

    assert result.returncode != 0
    assert sentinel.read_text(encoding="utf-8") == "outside repo sentinel\n"
    assert not (outside_repo / ".githooks").exists()
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"], cwd=outside_repo
    ).returncode != 0


def test_update_backfill_delivers_installer_and_hooks_idempotently(tmp_path):
    workspace = tmp_path / "IWE-custom"
    governance = workspace / "custom-governance"
    _init_repo(governance)
    target_installer = governance / "scripts" / "install-hooks.sh"
    target_installer.parent.mkdir()
    target_installer.write_text("#!/bin/bash\necho old installer\n", encoding="utf-8")

    script = _update_backfill_script(workspace)

    first = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
    assert first.returncode == 0, first.stdout + first.stderr
    assert target_installer.read_text(encoding="utf-8") == INSTALL_HOOKS.read_text(encoding="utf-8")
    for hook_name in ("pre-commit", "pre-push"):
        installed_hook = governance / ".githooks" / hook_name
        canonical_hook = SEED_STRATEGY / ".githooks" / hook_name
        assert installed_hook.read_bytes() == canonical_hook.read_bytes()
        assert installed_hook.stat().st_mode & 0o111
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"],
        cwd=governance,
        capture_output=True,
        text=True,
        check=True,
    ).stdout.strip() == ".githooks"

    # backup_dir here is update.sh's own -- it backs up the replaced
    # install-hooks.sh installer script (platform code, always kept in sync),
    # unrelated to install-hooks.sh's own hook-content handling below. A
    # stable installer means no new backup on the second, idempotent run.
    backups_after_first = sorted((governance / ".git" / "hook-backups").iterdir())
    second = subprocess.run(["bash", "-c", script], capture_output=True, text=True)
    assert second.returncode == 0, second.stdout + second.stderr
    assert sorted((governance / ".git" / "hook-backups").iterdir()) == backups_after_first
    for hook_name in ("pre-commit", "pre-push"):
        installed_hook = governance / ".githooks" / hook_name
        canonical_hook = SEED_STRATEGY / ".githooks" / hook_name
        assert installed_hook.read_bytes() == canonical_hook.read_bytes()
        assert installed_hook.stat().st_mode & 0o111


def test_update_backfill_reports_unsupported_git_worktree(tmp_path):
    main_repo = tmp_path / "main-governance"
    _init_repo(main_repo)
    subprocess.run(["git", "config", "user.name", "Hook test"], cwd=main_repo, check=True)
    subprocess.run(
        ["git", "config", "user.email", "hook-test@example.invalid"],
        cwd=main_repo,
        check=True,
    )
    (main_repo / "tracked.md").write_text("fixture\n", encoding="utf-8")
    subprocess.run(["git", "add", "--", "tracked.md"], cwd=main_repo, check=True)
    subprocess.run(["git", "commit", "-qm", "fixture"], cwd=main_repo, check=True)

    workspace = tmp_path / "IWE-worktree"
    workspace.mkdir()
    governance = workspace / "custom-governance"
    subprocess.run(
        ["git", "worktree", "add", "-q", "-b", "hook-worktree-fixture", str(governance)],
        cwd=main_repo,
        check=True,
    )
    assert (governance / ".git").is_file()

    script = _update_backfill_script(workspace)
    result = subprocess.run(["bash", "-c", script], capture_output=True, text=True)

    assert result.returncode == 0
    assert "обнаружен Git worktree" in result.stderr
    assert "platform hooks не установлены" in result.stderr
    assert not (governance / "scripts" / "install-hooks.sh").exists()


def test_update_backfill_reads_workspace_config_without_export(tmp_path):
    workspace = tmp_path / "IWE-config-only"
    governance = workspace / "configured-governance"
    _init_repo(governance)
    (workspace / ".exocortex.env").write_text(
        "GOVERNANCE_REPO=configured-governance\n", encoding="utf-8"
    )

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace, effective_governance=None)],
        capture_output=True,
        text=True,
    )

    assert result.returncode == 0, result.stdout + result.stderr
    assert (governance / "scripts" / "install-hooks.sh").is_file()
    assert (governance / ".githooks" / "pre-commit").is_file()


def test_update_backfill_refuses_symlink_scripts_parent(tmp_path):
    workspace = tmp_path / "IWE-symlink-parent"
    governance = workspace / "custom-governance"
    _init_repo(governance)
    outside = tmp_path / "outside-scripts"
    outside.mkdir()
    sentinel = outside / "sentinel"
    sentinel.write_text("outside scripts sentinel\n", encoding="utf-8")
    (governance / "scripts").symlink_to(outside, target_is_directory=True)

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace)],
        capture_output=True,
        text=True,
    )

    assert result.returncode != 0
    assert "symlink" in (result.stdout + result.stderr).lower()
    assert sentinel.read_text(encoding="utf-8") == "outside scripts sentinel\n"
    assert not (outside / "install-hooks.sh").exists()
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"], cwd=governance
    ).returncode != 0


def test_update_backfill_refuses_symlink_governance_repo(tmp_path):
    workspace = tmp_path / "IWE-symlink-governance"
    workspace.mkdir()
    outside_repo = tmp_path / "outside-governance"
    _init_repo(outside_repo)
    sentinel = outside_repo / "sentinel"
    sentinel.write_text("outside governance sentinel\n", encoding="utf-8")
    (workspace / "custom-governance").symlink_to(
        outside_repo, target_is_directory=True
    )

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace)],
        capture_output=True,
        text=True,
    )

    assert result.returncode != 0
    assert "symlink" in (result.stdout + result.stderr).lower()
    assert sentinel.read_text(encoding="utf-8") == "outside governance sentinel\n"
    assert not (outside_repo / "scripts").exists()
    assert subprocess.run(
        ["git", "config", "--get", "core.hooksPath"], cwd=outside_repo
    ).returncode != 0


@pytest.mark.parametrize("governance_name", [".git", "template"])
def test_effective_governance_rejects_reserved_or_template_target(
    tmp_path, governance_name
):
    workspace = tmp_path / "IWE-misconfigured"
    template = workspace / "template"
    template.mkdir(parents=True)
    sentinel = template / "sentinel"
    sentinel.write_text("template sentinel\n", encoding="utf-8")
    (workspace / ".exocortex.env").write_text(
        f"GOVERNANCE_REPO={governance_name}\n", encoding="utf-8"
    )
    script = "\n".join(
        [
            "set -euo pipefail",
            f"SCRIPT_DIR={shlex.quote(str(template))}",
            f"WORKSPACE_DIR={shlex.quote(str(workspace))}",
            "ENV_GOVERNANCE_REPO=",
            "unset IWE_GOVERNANCE_REPO",
            _extract_shell_function("effective_governance_repo"),
            "effective_governance_repo",
        ]
    )

    result = subprocess.run(["bash", "-c", script], capture_output=True, text=True)

    assert result.returncode != 0
    assert sentinel.read_text(encoding="utf-8") == "template sentinel\n"


def _hooks_path(repo: Path, *scope: str) -> str:
    result = subprocess.run(
        ["git", "config", *scope, "--get", "core.hooksPath"],
        cwd=repo,
        capture_output=True,
        text=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(repo.parent)},
    )
    return result.stdout.strip()


def _repo_with_own_husky_hook(tmp_path: Path) -> Path:
    repo = tmp_path / "repo"
    _init_repo(repo)
    husky = repo / ".husky"
    husky.mkdir()
    (husky / "pre-commit").write_text("#!/bin/bash\necho user lint\n", encoding="utf-8")
    (husky / "pre-commit").chmod(0o755)
    subprocess.run(["git", "config", "--local", "core.hooksPath", ".husky"], cwd=repo, check=True)
    return repo


def test_user_hooks_path_is_kept_with_warning(tmp_path):
    """issue #1688: an update replaced the user's own core.hooksPath (.husky)
    with .githooks silently, so the user's own hooks stopped running."""
    repo = _repo_with_own_husky_hook(tmp_path)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert _hooks_path(repo, "--local") == ".husky"
    assert "core.hooksPath уже задан: «.husky» (local)" in result.stdout
    assert "НЕ активны" in result.stdout
    assert "git -C" in result.stdout and "config --local core.hooksPath .githooks" in result.stdout
    assert "Hooks wired" not in result.stdout
    # Missing platform hooks are still delivered, ready for a manual switch.
    assert (repo / ".githooks" / "pre-push").is_file()


def test_global_user_hooks_path_is_not_shadowed_by_a_local_value(tmp_path):
    """A shared hooks folder set globally must not be overridden by a local
    .githooks value either: that switches the user's hooks off just as well."""
    repo = tmp_path / "repo"
    _init_repo(repo)
    shared = tmp_path / "shared-hooks"
    shared.mkdir()
    subprocess.run(
        ["git", "config", "--file", str(tmp_path / ".gitconfig"), "core.hooksPath", str(shared)],
        check=True,
    )

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert _hooks_path(repo, "--local") == ""
    assert f"«{shared}» (global)" in result.stdout


def test_unset_hooks_path_is_wired_to_githooks(tmp_path):
    repo = tmp_path / "repo"
    _init_repo(repo)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert _hooks_path(repo, "--local") == ".githooks"
    assert "Hooks wired" in result.stdout
    assert "уже задан" not in result.stdout


@pytest.mark.parametrize("value", [".githooks", "./.githooks/", "ABSOLUTE"])
def test_platform_hooks_path_spellings_are_not_treated_as_user_value(tmp_path, value):
    repo = tmp_path / "repo"
    _init_repo(repo)
    (repo / ".githooks").mkdir()
    if value == "ABSOLUTE":
        value = str(repo / ".githooks")
    subprocess.run(["git", "config", "--local", "core.hooksPath", value], cwd=repo, check=True)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert _hooks_path(repo, "--local") == ".githooks"
    assert "уже задан" not in result.stdout
    assert "Hooks wired" in result.stdout


def test_update_backfill_keeps_user_hooks_path_and_succeeds(tmp_path):
    """The update step must not fail the update for a kept user value, and must
    not change it (the original #1688 reproduction went through update.sh)."""
    workspace = tmp_path / "IWE-custom"
    governance = workspace / "custom-governance"
    _init_repo(governance)
    subprocess.run(["git", "config", "--local", "core.hooksPath", ".husky"], cwd=governance, check=True)

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace)],
        capture_output=True,
        text=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(tmp_path)},
    )

    assert result.returncode == 0, result.stdout + result.stderr
    assert _hooks_path(governance, "--local") == ".husky"
    assert "оставляю как есть" in result.stdout


def test_root_and_seed_installers_have_one_implementation():
    root_lines = (ROOT / "scripts" / "install-hooks.sh").read_text(encoding="utf-8").splitlines()
    seed_lines = INSTALL_HOOKS.read_text(encoding="utf-8").splitlines()
    assert seed_lines == root_lines


# --- issue #1670, point 4: a pre-commit of the user's own that never calls the secret scan -----

SECRET_SCAN_WARNING = "СЕКРЕТЫ НЕ ПРОВЕРЯЮТСЯ"
OLD_HOOK_WITHOUT_SCAN = "#!/bin/bash\necho old platform-development hook\n"
HOOK_WITH_SCAN = '#!/bin/bash\nbash "$HOME/IWE/FMT-exocortex-template/scripts/pre-commit-secret-scan.sh" || exit 1\n'


def _check_secret_scan(repo: Path) -> subprocess.CompletedProcess:
    env = {"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(repo.parent)}
    return subprocess.run(
        ["bash", str(INSTALL_HOOKS), "--check-secret-scan", str(repo)],
        capture_output=True,
        text=True,
        env={**env, "IWE_TEMPLATE": str(ROOT)},
    )


def _repo_with_githooks_pre_commit(tmp_path: Path, content: str) -> Path:
    repo = tmp_path / "repo"
    _init_repo(repo)
    (repo / ".githooks").mkdir()
    (repo / ".githooks" / "pre-commit").write_text(content, encoding="utf-8")
    (repo / ".githooks" / "pre-commit").chmod(0o755)
    return repo


def test_local_pre_commit_without_secret_scan_is_warned_loudly_and_kept(tmp_path):
    """The reporter's old copy of the platform-development hook sat in a plans repository since
    July: the only trace was one line 'pre-commit отличается от канонического шаблона'."""
    repo = _repo_with_githooks_pre_commit(tmp_path, OLD_HOOK_WITHOUT_SCAN)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING in result.stdout
    assert "pre-commit-secret-scan.sh" in result.stdout
    # the line to add names the real scanner of this template
    assert f'bash "{ROOT}/scripts/pre-commit-secret-scan.sh" || exit 1' in result.stdout
    assert (repo / ".githooks" / "pre-commit").read_text(encoding="utf-8") == OLD_HOOK_WITHOUT_SCAN

    probe = _check_secret_scan(repo)
    assert probe.returncode == 3
    assert probe.stdout == "" and probe.stderr == ""


def test_local_pre_commit_that_calls_the_secret_scan_gets_no_warning(tmp_path):
    repo = _repo_with_githooks_pre_commit(tmp_path, HOOK_WITH_SCAN)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING not in result.stdout
    assert _check_secret_scan(repo).returncode == 0


@pytest.mark.parametrize(
    "content",
    [
        "#!/bin/sh\n# TODO pre-commit-secret-scan.sh\necho lint\n",
        "#!/bin/sh\necho pre-commit-secret-scan.sh\n",
        "#!/bin/sh\necho 'example\nbash pre-commit-secret-scan.sh\n'\n",
        "#!/bin/sh\ncat <<EOF\nbash pre-commit-secret-scan.sh\nEOF\n",
        "#!/bin/sh\nunused () {\n  bash pre-commit-secret-scan.sh\n}\necho lint\n",
        "#!/bin/sh\nSCANNER=pre-commit-secret-scan.sh\necho lint\n",
        "#!/bin/sh\nexit 0\nbash pre-commit-secret-scan.sh\n",
        "#!/bin/sh\nset -n;\nbash pre-commit-secret-scan.sh\n",
        "#!/bin/sh\ntrue ||\nbash pre-commit-secret-scan.sh\nexit 0\n",
        "#!/bin/sh\nfalse &&\nbash pre-commit-secret-scan.sh\nexit 0\n",
        "#!/bin/sh\nbash pre-commit-secret-scan.sh &\nexit 0\n",
        "#!/bin/sh\nbash pre-commit-secret-scan.sh || true\n",
        "#!/bin/bash -n\nbash pre-commit-secret-scan.sh || exit 1\n",
        "#!/bin/bash\nprintf -v PATH /tmp/fakebin\nbash pre-commit-secret-scan.sh || exit 1\n",
        '#!/bin/sh\nbash pre-commit-secret-scan.sh "||" exit 1\nexit 0\n',
        "#!/bin/sh\nbash pre-commit-secret-scan.sh \\|\\| exit 1\nexit 0\n",
        '#!/bin/sh\nbash pre-commit-secret-scan.sh "||" exit 1 # || exit 1\nexit 0\n',
    ],
)
def test_mentions_of_scanner_are_not_a_call(tmp_path, content):
    repo = _repo_with_githooks_pre_commit(tmp_path, content)
    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))
    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING in result.stdout
    assert _check_secret_scan(repo).returncode == 3
    assert (repo / ".githooks" / "pre-commit").read_text() == content


def test_canonical_hooks_get_no_secret_scan_warning(tmp_path):
    repo = tmp_path / "repo"
    _init_repo(repo)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING not in result.stdout
    assert _check_secret_scan(repo).returncode == 0


def test_user_hooks_folder_pre_commit_without_secret_scan_is_warned_and_kept(tmp_path):
    repo = _repo_with_own_husky_hook(tmp_path)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert _hooks_path(repo, "--local") == ".husky"
    assert SECRET_SCAN_WARNING in result.stdout
    assert str(repo / ".husky" / "pre-commit") in result.stdout
    assert (repo / ".husky" / "pre-commit").read_text(encoding="utf-8") == "#!/bin/bash\necho user lint\n"
    assert _check_secret_scan(repo).returncode == 3


def test_user_hooks_folder_pre_commit_that_delegates_to_platform_hook_gets_no_warning(tmp_path):
    repo = _repo_with_own_husky_hook(tmp_path)
    (repo / ".husky" / "pre-commit").write_text(
        '#!/bin/bash\necho user lint\nbash "$(git rev-parse --show-toplevel)/.githooks/pre-commit" || exit 1\n',
        encoding="utf-8",
    )

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING not in result.stdout
    assert _check_secret_scan(repo).returncode == 0


def test_delegation_to_an_old_platform_hook_does_not_prove_a_scan(tmp_path):
    repo = _repo_with_own_husky_hook(tmp_path)
    (repo / ".husky" / "pre-commit").write_text(
        '#!/bin/sh\nbash "$(git rev-parse --show-toplevel)/.githooks/pre-commit" || exit 1\n'
    )
    (repo / ".githooks").mkdir()
    (repo / ".githooks" / "pre-commit").write_text(OLD_HOOK_WITHOUT_SCAN)
    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))
    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING in result.stdout
    assert _check_secret_scan(repo).returncode == 3
    assert (repo / ".githooks" / "pre-commit").read_text() == OLD_HOOK_WITHOUT_SCAN


def test_user_hooks_folder_without_pre_commit_is_warned(tmp_path):
    repo = tmp_path / "repo"
    _init_repo(repo)
    (repo / ".husky").mkdir()
    (repo / ".husky" / "pre-push").write_text("#!/bin/bash\n", encoding="utf-8")
    subprocess.run(["git", "config", "--local", "core.hooksPath", ".husky"], cwd=repo, check=True)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(ROOT))

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING in result.stdout
    assert "нет pre-commit" in result.stdout
    assert _check_secret_scan(repo).returncode == 3


def test_update_backfill_names_the_secret_scan_gap_in_its_summary(tmp_path):
    """update.sh runs the installer, then says in its own summary which governance repository
    has a pre-commit that never calls the secret scan; the user's hook stays as it was."""
    workspace = tmp_path / "IWE-custom"
    governance = workspace / "custom-governance"
    _init_repo(governance)
    (governance / ".githooks").mkdir()
    (governance / ".githooks" / "pre-commit").write_text(OLD_HOOK_WITHOUT_SCAN, encoding="utf-8")

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace)],
        capture_output=True,
        text=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(tmp_path)},
    )

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING in result.stdout  # the installer's own warning, with the line to add
    assert "Сохранения в custom-governance НЕ проверяются на секреты" in result.stdout
    assert (governance / ".githooks" / "pre-commit").read_text(encoding="utf-8") == OLD_HOOK_WITHOUT_SCAN


def test_update_backfill_keeps_quiet_when_the_secret_scan_is_called(tmp_path):
    workspace = tmp_path / "IWE-custom"
    governance = workspace / "custom-governance"
    _init_repo(governance)

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace)],
        capture_output=True,
        text=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(tmp_path)},
    )

    assert result.returncode == 0, result.stdout + result.stderr
    assert SECRET_SCAN_WARNING not in result.stdout
    assert "НЕ проверяются на секреты" not in result.stdout


# WP-529, 0.43 early checks (01.12): a governance hook the user never touched, but of an earlier
# template version, was kept as "differs from the canonical one" -- the installation never got the
# newer hook and every update reported "НЕ проверяются на секреты". A hook equal to a version listed
# in scripts/governance-hooks-history.sha256 is now brought to the current one; any other stays.
HOOKS_HISTORY = ROOT / "scripts" / "governance-hooks-history.sha256"
SEED_HOOKS = SEED_STRATEGY / ".githooks"


def _history_lines() -> set:
    return {
        line for line in HOOKS_HISTORY.read_text(encoding="utf-8").splitlines()
        if line and not line.startswith("#")
    }


def _sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def test_governance_hooks_history_lists_the_current_hooks():
    """A change of a seed hook must add its line: the next release then knows it as an earlier version."""
    lines = _history_lines()
    for hook in ("pre-commit", "pre-push"):
        assert f"{_sha256((SEED_HOOKS / hook).read_bytes())}  {hook}" in lines, hook


def _shipped_versions(hook: str):
    """Every content of the seed hook in the history of HEAD and of the release tags; None without history."""
    path = f"seed/strategy/.githooks/{hook}"
    git = ["git", "-C", str(ROOT)]
    shallow = subprocess.run(git + ["rev-parse", "--is-shallow-repository"], capture_output=True, text=True)
    if shallow.returncode != 0 or shallow.stdout.strip() != "false":
        return None
    revs = subprocess.run(git + ["log", "--format=%H", "HEAD", "--", path], capture_output=True, text=True).stdout.split()
    revs += subprocess.run(git + ["tag", "-l", "v*"], capture_output=True, text=True).stdout.split()
    versions = set()
    for rev in revs:
        shown = subprocess.run(git + ["show", f"{rev}:{path}"], capture_output=True)
        if shown.returncode == 0:
            versions.add(shown.stdout)
    return versions


def test_governance_hooks_history_lists_every_shipped_version():
    lines = _history_lines()
    for hook in ("pre-commit", "pre-push"):
        versions = _shipped_versions(hook)
        if versions is None:
            pytest.skip("no full git history here")
        expected = {f"{_sha256(content)}  {hook}" for content in versions}
        print("\n".join(sorted(expected)))
        assert expected <= lines, sorted(expected - lines)


def _fake_template(tmp_path: Path, history: str) -> Path:
    template = tmp_path / "template"
    (template / "seed" / "strategy" / ".githooks").mkdir(parents=True)
    (template / "scripts").mkdir()
    for hook in ("pre-commit", "pre-push"):
        (template / "seed" / "strategy" / ".githooks" / hook).write_bytes((SEED_HOOKS / hook).read_bytes())
    (template / "scripts" / "governance-hooks-history.sha256").write_text(history, encoding="utf-8")
    return template


OLD_TEMPLATE_PRE_COMMIT = b"#!/bin/bash\n# an earlier template version\nexit 0\n"


def test_earlier_template_hook_is_updated_and_an_edited_one_stays(tmp_path):
    edited_pre_push = b"#!/bin/bash\n# the user's own pre-push\nexit 0\n"
    template = _fake_template(tmp_path, f"# history\n{_sha256(OLD_TEMPLATE_PRE_COMMIT)}  pre-commit\n")
    repo = tmp_path / "repo"
    _init_repo(repo)
    hooks_dir = repo / ".githooks"
    hooks_dir.mkdir()
    (hooks_dir / "pre-commit").write_bytes(OLD_TEMPLATE_PRE_COMMIT)
    (hooks_dir / "pre-push").write_bytes(edited_pre_push)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(template))
    output = result.stdout + result.stderr

    assert result.returncode == 0, output
    assert (hooks_dir / "pre-commit").read_bytes() == (SEED_HOOKS / "pre-commit").read_bytes()
    assert (hooks_dir / "pre-commit").stat().st_mode & 0o111
    assert "pre-commit: была прежняя версия шаблона без ваших правок — обновлён до текущей" in output
    assert "pre-commit отличается от канонического" not in output
    assert (hooks_dir / "pre-push").read_bytes() == edited_pre_push
    assert "pre-push отличается от канонического шаблона — оставляю локальную версию" in output


def test_a_hook_name_must_match_its_history_line(tmp_path):
    """An earlier pre-commit written as pre-push is the user's choice, not a template file."""
    template = _fake_template(tmp_path, f"{_sha256(OLD_TEMPLATE_PRE_COMMIT)}  pre-commit\n")
    repo = tmp_path / "repo"
    _init_repo(repo)
    (repo / ".githooks").mkdir()
    (repo / ".githooks" / "pre-push").write_bytes(OLD_TEMPLATE_PRE_COMMIT)

    result = _run_install_hooks(repo, IWE_TEMPLATE=str(template))

    assert result.returncode == 0, result.stdout + result.stderr
    assert (repo / ".githooks" / "pre-push").read_bytes() == OLD_TEMPLATE_PRE_COMMIT


def test_update_backfill_brings_the_0_42_2_hooks_to_the_current_ones(tmp_path):
    """The case of the 0.43 early checks: hooks of v0.42.2, untouched; no secret-scan gap afterwards."""
    old = {}
    for hook in ("pre-commit", "pre-push"):
        shown = subprocess.run(
            ["git", "-C", str(ROOT), "show", f"v0.42.2:seed/strategy/.githooks/{hook}"], capture_output=True
        )
        if shown.returncode != 0:
            pytest.skip("tag v0.42.2 is not in this clone")
        old[hook] = shown.stdout
    workspace = tmp_path / "IWE-custom"
    governance = workspace / "custom-governance"
    _init_repo(governance)
    (governance / ".githooks").mkdir()
    for hook, content in old.items():
        (governance / ".githooks" / hook).write_bytes(content)
        (governance / ".githooks" / hook).chmod(0o755)

    result = subprocess.run(
        ["bash", "-c", _update_backfill_script(workspace)],
        capture_output=True,
        text=True,
        env={"PATH": "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin", "HOME": str(tmp_path)},
    )

    assert result.returncode == 0, result.stdout + result.stderr
    for hook in ("pre-commit", "pre-push"):
        assert (governance / ".githooks" / hook).read_bytes() == (SEED_HOOKS / hook).read_bytes(), hook
    assert "отличается от канонического" not in result.stdout
    assert "НЕ проверяются на секреты" not in result.stdout
