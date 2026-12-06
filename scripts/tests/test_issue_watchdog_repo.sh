#!/usr/bin/env bash
# test_issue_watchdog_repo.sh — .github/workflows/release-watchdog.yml (0.43.1 release backlog):
# the job has no checkout, so gh must get the repository from GH_REPO, and a failing gh call must
# fail the step. Before the fix every gh call printed «not a git repository» and the job was green.
# The two gh steps are taken from the workflow and run the way GitHub runs `shell: bash`
# (bash -eo pipefail) with a gh stand-in:
#   1. gh answers only when GH_REPO is set: both steps pass and gh saw the workflow's GH_REPO;
#   2. gh always fails: both steps fail.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WF="$ROOT/.github/workflows/release-watchdog.yml"
TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
fail=0
pass() { echo "PASS: $*"; }
bad() { echo "FAIL: $*" >&2; fail=1; }

python3 - "$WF" "$TMP" <<'PY' || { echo "FAIL: cannot read the workflow" >&2; exit 1; }
import sys
from pathlib import Path
import yaml

wf = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
job = wf["jobs"]["watch"]
out = Path(sys.argv[2])
shell = (job.get("defaults", {}).get("run", {}) or {}).get("shell", "")
(out / "shell").write_text(shell)
(out / "gh_repo").write_text(str(job.get("env", {}).get("GH_REPO", "")))
names = ["Close notices for PRs that are no longer open", "Notify about stale release PRs"]
steps = {s.get("name"): s for s in job["steps"]}
for i, name in enumerate(names):
    (out / f"step{i}.sh").write_text(steps[name]["run"])
PY

if [ "$(cat "$TMP/shell")" = bash ]; then
    pass "steps run with shell: bash (pipefail)"
else
    bad "job defaults.run.shell is '$(cat "$TMP/shell")', not bash"
fi
if [ "$(cat "$TMP/gh_repo")" = '${{ github.repository }}' ]; then
    pass "GH_REPO is the workflow's repository"
else
    bad "job env GH_REPO is '$(cat "$TMP/gh_repo")'"
fi

mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
# gh stand-in: like gh outside a checkout, it fails without GH_REPO; GH_FAIL=1 makes every call fail.
echo "gh $* | GH_REPO=${GH_REPO:-}" >> "$GH_LOG"
if [ "${GH_FAIL:-0}" = 1 ] || [ -z "${GH_REPO:-}" ]; then
    echo "failed to run git: fatal: not a git repository" >&2
    exit 1
fi
exit 0
SH
chmod +x "$TMP/bin/gh"

run_step() {  # $1 = step file, $2 = GH_FAIL; GitHub's `shell: bash` is bash -eo pipefail
    env -i PATH="$TMP/bin:/usr/bin:/bin" HOME="$TMP" GH_LOG="$TMP/gh.log" GH_FAIL="$2" \
        GH_REPO=owner/repo STALE_HOURS=12 GITHUB_OUTPUT="$TMP/out" \
        bash --noprofile --norc -eo pipefail "$1" >/dev/null 2>&1
}

for i in 0 1; do
    : > "$TMP/gh.log"
    if run_step "$TMP/step$i.sh" 0 && grep -q 'GH_REPO=owner/repo' "$TMP/gh.log"; then
        pass "step $i: passes and gh gets the repository"
    else
        bad "step $i with a working gh: rc=$?, log: $(tr '\n' '|' < "$TMP/gh.log")"
    fi
    if run_step "$TMP/step$i.sh" 1; then
        bad "step $i: a failing gh call left the step green"
    else
        pass "step $i: a failing gh call fails the step"
    fi
done

[ "$fail" -eq 0 ] && echo "ALL PASS"
exit "$fail"
