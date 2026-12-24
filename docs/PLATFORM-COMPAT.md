# Platform Compatibility Checklist

> The Template must work on macOS and Linux. Run through this checklist before committing.

## Windows

| Environment | Status | Notes |
|---|---|---|
| WSL2 | Fully supported | WSL2 runs Linux. Follow the standard Linux checklist below. |
| Git Bash | Best effort, no guarantees | Git Bash is a hybrid Environment. `bash` and the GNU utilities come from MSYS, but `python3` usually resolves to a native Windows interpreter that does not understand MSYS paths such as `/c/Users/.../IWE`. This is a known limitation (issue #799). There are no plans for a targeted Fix. |
| Native Windows (cmd/PowerShell without Git Bash) | Not supported | The Scripts require Bash. There is no alternative. |

**Role scheduling in Git Bash (issue #1917).** Role installers support only launchd and systemd/cron, so they do not set up scheduling in Git Bash. Morning planning, strategy session preparation, and weekly review do not start automatically. The installer prints a warning and two Task Scheduler commands. To display them again, run `bash "<template folder>/scripts/windows-role-schedule.sh" --workspace "<IWE folder>"`. In WSL2, scheduling works as it does on Linux.

**Commits in Git Bash (issue #1281).** The `session-open-gate.sh` Hook requires an open Session with a Work Product number. Git Bash cannot open such a Session, so the Hook blocks `git commit` and `git push`. A person can temporarily skip the check by setting `session_open_gate_skip_until: YYYY-MM-DD` in `params.yaml`. The date cannot be more than 30 days in the future. See `params.yaml.example` for the format and rules. The setting does not apply on Linux, macOS, or WSL2. Each commit that skips the check prints a warning and appends a line to `.iwe-runtime/session-open-gate-skip.log`. The design explicitly accepts two residual risks: (1) an agent with write access to `params.yaml` can set or extend the setting on its own; (2) an `OSTYPE` entry in the `env` block of `.claude/settings.local.json` can set `msys` or `cygwin` for agent Sessions in that directory, making the setting take effect even on Linux or macOS. Nothing prevents deliberate misuse by an agent with write access. The main control for this risk is visibility: a warning and a log entry for each skip. The code validates the format, the calendar date, and the 30-day limit. Requiring a person to set the value is a policy, not a technical Constraint. Logging is best effort. A missing log does not prove that no checks were skipped. Each log line includes `uname_s=` alongside `ostype=`. Its value comes from `uname -s`, run through the default system PATH (`command -p`), so it does not depend on `OSTYPE` or the user's `PATH`. In Git for Windows, the value starts with `MINGW64_NT`, `MINGW32_NT`, or `MSYS_NT`. In Cygwin, it starts with `CYGWIN_NT`. The check compares platform families, not exact strings. An `ostype=msys` or `ostype=cygwin` value alongside `uname_s=Linux` or `uname_s=Darwin` indicates spoofing.

While the setting is in use, check once a week for a setting in `params.yaml` that you did not add, log entries from days when you did not use Git Bash, mismatches between `ostype=` and `uname_s=`, and an `OSTYPE` entry in the `env` block of `.claude/settings.local.json`. If you find an anomaly, remove the setting from `params.yaml`, remove `OSTYPE` from `env`, and notify the installation owner.

There is no permanent gate that works in Git Bash yet. The recommended trigger for implementing one is two or more distinct agents or five or more skips within seven days. These thresholds are adjustable.

**Sessions without a Work Product are read-only (WP-7 F274, pilot decision dated 2026-10-29).** An agent Session without an open Work Product can read, investigate, and run reversible local checks. The `session-open-gate.sh` Hook allows `git commit` and `git push` only when a Session is open for a Work Product (`session-guard.sh open --wp WP-N`), when a Protocol from the closed list applies (`day-open`, `day-close`, `week-close`, `month-close`, `update-delivery`), or when a scheduled run applies to a non-Claude agent. There is no separate read-only mode: a Session without a Work Product serves that purpose. Use the umbrella Work Product for technical debt only for work that actually addresses technical debt. The Hook does not enforce this agreement. The rule applies to Claude and to other agents alike. For Kimi and other non-Claude agents, the Hook looks for any open semaphore belonging to the agent. These agents no longer get a pass when no Session is open. A semaphore belongs to an agent only if it contains exactly one `agent:` line and its value matches the agent name exactly. A name that is a prefix of another name, such as `kimi` in `kimi-peer`, does not match the other agent's semaphore. An agent name (`IWE_AGENT`) containing any character outside `A-Z a-z 0-9 . _ -` blocks the commit. Otherwise, pattern characters could match other agents' semaphores. As in the session guard, `claude` and `claude-code` identify the same agent: `IWE_AGENT=claude` counts as `claude-code`, and a `claude-<id>.open` semaphore with an `agent: claude` line counts for the Claude conversation (WP-7 F275). Claude cannot commit without a usable Session identifier. This happens if `session_id` in the Hook request contains characters outside `A-Za-z0-9._-`, or if it is empty and `CLAUDE_CODE_SESSION_ID` is also missing. This is an Environment failure. The Hook previously allowed such commits, and the Git Bash skip setting still applies in this case. Without that setting, use WSL2 or another Environment to commit, because Git Bash cannot open a Session for a Work Product. The Hook allows scheduled runs by non-Claude agents without a Work Product (`housekeeping: sched-<id>` in the Kimi queue; this reason does not establish a link for Claude) only if the full reason matches `sched-[A-Za-z0-9._-]+`. The match is case-sensitive and does not trim whitespace. Each such skip appends a line to `.iwe-runtime/session-open-gate-sched.log`. This is a deliberate exception that an agent can self-attest to: the Hook cannot distinguish a real queue identifier from an invented one (`sched-research`). Using `sched-` outside a scheduled run violates policy. The controls are logging and a weekly review. Investigate any logged reason that does not appear in the scheduler queue. A second residual risk is that, for non-Claude agents, the Hook cannot distinguish a live Session from an abandoned one. A stale Work Product or scheduled-run semaphore left after a failure therefore continues to allow commits until the session guard removes it.

Known issue: `update.sh` fails in Git Bash when `python3` receives an MSYS path (issue #799). Workaround: use WSL2 to run `update.sh` and other Template Scripts, even if you edit the files in Git Bash or VS Code on Windows.

## Constructs prohibited without a wrapper

| Construct | Problem | Replacement |
|-------------|----------|--------|
| `sed -i '' ...` | GNU sed does not accept `''` | `sed_inplace` (defined in setup.sh and update.sh) |
| `date -v-Nd` | BSD only (macOS) | `portable_date_offset N` (defined in Role Scripts) |
| `osascript` | macOS only | `osascript \|\| notify-send \|\| true` |
| `launchctl` | macOS only | Use a `command -v launchctl` guard |
| `readlink -f` | BSD readlink does not support `-f` | `cd "$(dirname "$0")" && pwd` |
| `grep -P` | GNU only (Perl regex) | `grep -E` (extended regex) |
| `stat -c` / `stat -f` | GNU versus BSD | Avoid both. Use `wc`, `ls -l`, or `find`. |
| `mktemp -d -t` | Behavior differs by platform | `mktemp -d` (without a template) |
| `timeout N cmd` | Requires GNU coreutils or Homebrew. Stock macOS without Homebrew returns `command not found` (issue #1108). | `iwe_timeout` (`lib/common.sh`) uses `timeout` if available and a Perl polyfill otherwise. |
| `md5sum` | GNU only. macOS does not provide this command (issue #1108). | `iwe_md5` (`lib/common.sh`) uses `md5sum` if available and BSD `md5` otherwise. |
| `sha256sum` | GNU command. macOS provides it in `/sbin` starting with macOS 26. Earlier versions do not include it (issue #1108). | `iwe_sha256` (`lib/common.sh`) uses `sha256sum` if available and `shasum -a 256` otherwise. |
| `flock -n/-x/-s ...` | Requires util-linux or Homebrew. Stock macOS returns `command not found` for a bare call, which the code previously mistook for an already-held lock (issue #1108). | Use a `command -v flock` guard with an mkdir fallback lock (see `scripts/ledger-append.sh` and `scripts/wp-pool-cascade.sh`). |
| `${var,,}` / `${var^^}` | Lowercase and uppercase expansion requires Bash 4 or later. Bash 3.2, the default `/bin/bash` on stock macOS, returns `bad substitution` (issue #1108). | `$(printf '%s' "$var" \| tr '[:upper:]' '[:lower:]')` |

## Wrappers (copy and paste at the top of the Script)

### sed_inplace

```bash
if sed --version >/dev/null 2>&1; then
    sed_inplace() { sed -i "$@"; }
else
    sed_inplace() { sed -i '' "$@"; }
fi
```

### portable_date_offset

```bash
# portable_date_offset <days_back> [format]
portable_date_offset() {
    local days="$1"
    local fmt="${2:-%Y-%m-%d}"
    date -v-${days}d +"$fmt" 2>/dev/null || date -d "$days days ago" +"$fmt" 2>/dev/null
}
```

### notify (desktop)

```bash
notify() {
    local title="$1" message="$2"
    printf 'display notification "%s" with title "%s"' "$message" "$title" | osascript 2>/dev/null \
        || notify-send "$title" "$message" 2>/dev/null \
        || true
}
```

### portable_lowercase (replacement for `${var,,}`)

```bash
# This is not a copy-paste function. Use this one-line replacement at the call site.
lower=$(printf '%s' "$var" | tr '[:upper:]' '[:lower:]')
```

### timeout / md5 / sha256 — use lib/common.sh instead of copying and pasting

The wrappers above are local and have no external dependencies. These three
need more logic: a Perl polyfill for `timeout` and GNU/BSD branching. They
already live in `scripts/lib/common.sh`. Do not duplicate them inline:

```bash
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
iwe_timeout 30 some_cmd   # instead of bare `timeout 30 some_cmd`
iwe_sha256 < "$FILE"      # instead of bare `sha256sum`
echo -n "$x" | iwe_md5    # instead of bare `md5sum`
```

Resolve `lib/common.sh` relative to the calling Script (`scripts/*.sh` →
`lib/common.sh`). For a Script outside `scripts/`, see
`.claude/lib/capture_writer.sh` for an example of a relative path from another directory.

### flock — use a guard and an mkdir fallback, not a copy-paste wrapper

Stock macOS does not include `flock(1)`. A bare call returns `command not found`,
which is easy to mistake for an already-held lock (issue #1108). There is no
shared `iwe_*` helper in `lib/common.sh`. The lock depends on the calling
Script's `$LOCK_FILE` and on whether that Script waits for the lock. Copy and
adapt a reference implementation rather than writing one from scratch:
`scripts/ledger-append.sh` uses a blocking `-w 10` and reclaims stale locks
using the PID and hostname. `scripts/wp-pool-cascade.sh` uses a nonblocking
`-n` and the same reclaim logic, without a retry loop.

## Architectural constraints

- **launchd / .plist** — macOS only. Linux requires cron or a systemd timer. Setup.sh skips Step 5 on Linux.
- **~/Library/LaunchAgents** — macOS path. Role installation Scripts are currently macOS only.
- **/opt/homebrew/bin** — Apple Silicon macOS path. The Template inserts it into the plist PATH, but it does not apply to every installation.
- **Sleep prevention** — Scripts detect the OS automatically: `caffeinate -diu` on macOS and `systemd-inhibit` on Linux. On macOS, do **not** use `-s`. macOS ignores it when Optimized Battery Charging switches the power profile to battery.
- **Waking a laptop** — macOS: `pmset repeat wakeorpoweron`; Linux: `rtcwake` or a systemd timer with `WakeSystem=true`; Windows: Task Scheduler. On macOS laptops, the recommended setting is `pmset -b sleep 0`, which disables idle sleep on battery power.
- **`scripts/kimi-whisper-safe.sh`** — `ffmpeg` and `openai-whisper` (a Python package) are optional dependencies. The base Template installation does not include them. The Script checks for `ffprobe` and `whisper` in PATH and exits with a clear error if either is missing. Install them as needed.

## How to check

```bash
# Find all potential issues:
grep -rn "sed -i ''" --include="*.sh" .
grep -rn "date -v" --include="*.sh" .
grep -rn "osascript" --include="*.sh" .
grep -rn "launchctl" --include="*.sh" .
grep -rn "readlink -f" --include="*.sh" .
grep -rn "grep -P" --include="*.sh" .
grep -rn "\btimeout [\"\$0-9]" --include="*.sh" .
grep -rn "\bsha256sum\b\|\bmd5sum\b" --include="*.sh" .
grep -rnE '\bflock -[a-zA-Z]' --include="*.sh" .
grep -rnE '\$\{[A-Za-z_][A-Za-z0-9_]*(,,?|\^\^?)\}' --include="*.sh" .
```

Alternatively, run `bash scripts/check-platform-compat.sh` directly. It enforces the same checklist as a CI gate, using `check_guarded` or `check_forbidden` for each row in the table above.

---

*Last updated: 2026-10-05 (issue #1108: timeout/md5sum/sha256sum/flock/bash4-isms)*

