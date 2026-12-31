#!/usr/bin/env bash
# test-en-upgrade.sh TO_SHA [FROM_SHA...] — install the published English distribution and update
# older installations of it to TO_SHA (WP-529 F288).
#
# Everything comes from GitHub as it does for a person: the clone, the commit, the archive. Before
# the release only one answer is replaced, releases/latest, because there is no release yet. After
# the release set LIVE_TAG=vX.Y.Z: nothing is replaced and the release must be the one found.
# SWITCH_FROM=vX.Y.Z adds a person who moves from that release of the Russian template (iwesys/IWE#5).
set -euo pipefail

TO_SHA="${1:?usage: test-en-upgrade.sh TO_SHA [FROM_SHA...]}"
shift
LIVE_TAG="${LIVE_TAG:-}"
SWITCH_FROM="${SWITCH_FROM:-}"
REPO_URL="https://github.com/iwesys/IWE"
RU_NAME="FMT-exocortex-template"
RU_URL="https://github.com/TserenTserenov/$RU_NAME"
LATEST_URL="https://api.github.com/repos/iwesys/IWE/releases/latest"
WORK=$(mktemp -d)
trap 'rm -rf -- "$WORK"' EXIT
fail=0
pass() { echo "PASS: $*"; }
bad() { echo "FAIL: $*" >&2; fail=1; }

export GIT_AUTHOR_NAME=probe GIT_AUTHOR_EMAIL=probe@test.local
export GIT_COMMITTER_NAME=probe GIT_COMMITTER_EMAIL=probe@test.local

if [ -z "$LIVE_TAG" ]; then
    # update.sh prefers gh when it is signed in; an empty config sends it to curl, which is replaced.
    # The shim signs API requests itself: the anonymous limit is shared by all runners of an address.
    export PROBE_API_TOKEN="${GH_TOKEN:-}"
    unset GH_TOKEN GITHUB_TOKEN
    export GH_CONFIG_DIR="$WORK/no-gh"
    REAL_CURL=$(command -v curl)
    mkdir -p "$WORK/bin"
    cat > "$WORK/bin/curl" <<SHIM
#!/usr/bin/env bash
sign=()
for arg in "\$@"; do
    [ "\$arg" = "$LATEST_URL" ] && { printf '{\n  "tag_name": "%s"\n}\n' "$TO_SHA"; exit 0; }
    case "\$arg" in https://api.github.com/*) [ -z "\$PROBE_API_TOKEN" ] || sign=(-H "Authorization: Bearer \$PROBE_API_TOKEN") ;; esac
done
exec "$REAL_CURL" \${sign[@]+"\${sign[@]}"} "\$@"
SHIM
    chmod +x "$WORK/bin/curl"
    export PATH="$WORK/bin:$PATH"
fi

# install REVISION NAME [REPO_URL FOLDER] — the documented minimal setup in its own home folder.
install() {
    local sha="$1" ws="$WORK/$2/ws" url="${3:-$REPO_URL}" folder="${4:-IWE}"
    mkdir -p "$ws" "$WORK/$2/home"
    # Callers use this in a condition, where set -e is off.
    if ! git clone -q "$url" "$ws/$folder" || ! git -C "$ws/$folder" checkout -q -B main "$sha"; then
        bad "download of ${sha:0:12}"; return 1
    fi
    if HOME="$WORK/$2/home" SETUP_CI=1 GITHUB_USER=probe WORKSPACE_DIR="$ws" \
        bash "$ws/$folder/setup.sh" --core > "$WORK/$2/setup.log" 2>&1; then
        pass "setup of ${sha:0:12}"
    else
        bad "setup of ${sha:0:12}"; tail -20 "$WORK/$2/setup.log" >&2; return 1
    fi
}

update() { (cd "$WORK/$1/ws/IWE" && HOME="$WORK/$1/home" bash update.sh --yes) > "$WORK/$1/$2.log" 2>&1; }

# Every file of TO_SHA is installed. The user block of a skill may gain or lose blank lines.
compare_with_target() {
    python3 - "$1" "$TO_SHA" <<'PY'
import json, subprocess, sys
from pathlib import Path
root, target = Path(sys.argv[1]), sys.argv[2]
show = lambda rel: subprocess.run(["git", "-C", str(root), "show", f"{target}:{rel}"], capture_output=True, check=True).stdout
USER_FILES = {"params.yaml", "memory/MEMORY.md", ".claude/settings.local.json", "sessions/00-index.md"}
squeeze = lambda data: [line for line in data.splitlines() if line.strip()]
files = [f["path"] for f in json.loads(show("update-manifest.json"))["files"]]
missing = [rel for rel in files if not (root / rel).is_file()]
differs = [rel for rel in files if rel not in USER_FILES and rel not in missing
           and squeeze((root / rel).read_bytes()) != squeeze(show(rel))]
for name, rels in (("missing", missing), ("differs", differs)):
    for rel in rels:
        print(f"  {name}: {rel}")
print(f"  compared {len(files)} files")
sys.exit(bool(missing or differs))
PY
}

# check_upgrade SHA NAME — install SHA, leave a person's files in it, update to TO_SHA twice.
check_upgrade() {
    local from="$1" name="$2" tpl="$WORK/$2/ws/IWE"
    install "$from" "$name" || return 0
    mkdir -p "$tpl/extensions"
    echo marker > "$tpl/extensions/probe-marker.md"
    [ -f "$tpl/params.yaml" ] || cp "$tpl/params.yaml.example" "$tpl/params.yaml"
    echo 'probe_marker: true' >> "$tpl/params.yaml"

    if update "$name" first; then pass "$name: update"; else
        bad "$name: update"; tail -30 "$WORK/$name/first.log" >&2; return 0
    fi
    if grep -qF "Delivery channel: release ${LIVE_TAG:-$TO_SHA}" "$WORK/$name/first.log"; then
        pass "$name: the update came from the release"
    else
        bad "$name: the update did not come from the release ${LIVE_TAG:-$TO_SHA}"
    fi
    if compare_with_target "$tpl"; then pass "$name: all files are in place"; else bad "$name: files differ from the release"; fi
    if grep -qx marker "$tpl/extensions/probe-marker.md" && grep -qx 'probe_marker: true' "$tpl/params.yaml"; then
        pass "$name: the person's files are kept"
    else
        bad "$name: the person's files were changed"
    fi
    if update "$name" second && compare_with_target "$tpl"; then pass "$name: a repeated update"; else
        bad "$name: a repeated update"; tail -30 "$WORK/$name/second.log" >&2
    fi
}

# check_switch — a Russian installation with a rule in the user block; the English template is cloned
# beside it and updates the same workspace.
check_switch() {
    local name=switch ws="$WORK/switch/ws"
    install "$SWITCH_FROM" "$name" "$RU_URL" "$RU_NAME" || return 0
    sed -i.bak 's/^<!-- USER-SPACE -->$/&\
- probe rule/' "$ws/CLAUDE.md" && rm "$ws/CLAUDE.md.bak"
    if ! grep -qx -e '- probe rule' "$ws/CLAUDE.md"; then bad "$name: no user block in CLAUDE.md"; return 0; fi
    if ! git clone -q "$REPO_URL" "$ws/IWE" || ! git -C "$ws/IWE" checkout -q -B main "$TO_SHA"; then
        bad "$name: download of ${TO_SHA:0:12}"; return 0
    fi
    if update "$name" first; then pass "$name: update from the Russian $SWITCH_FROM"; else
        bad "$name: update from the Russian $SWITCH_FROM"; tail -30 "$WORK/$name/first.log" >&2; return 0
    fi
    if grep -qx -e '- probe rule' "$ws/CLAUDE.md" && grep -q '^# Instructions' "$ws/CLAUDE.md" && ! grep -q '^<<<<<<<' "$ws/CLAUDE.md"; then
        pass "$name: CLAUDE.md is English and keeps the person's rule"
    else
        bad "$name: CLAUDE.md after the switch"; head -3 "$ws/CLAUDE.md" >&2
    fi
}

# Each case has its own home and workspace, so they run side by side.
pids=()
names=(fresh)
(install "$TO_SHA" fresh || true; exit "$fail") > "$WORK/fresh.out" 2>&1 &
pids+=($!)
for from in "$@"; do
    name="from-${from:0:12}"
    names+=("$name")
    (check_upgrade "$from" "$name"; exit "$fail") > "$WORK/$name.out" 2>&1 &
    pids+=($!)
done
if [ -n "$SWITCH_FROM" ]; then
    names+=(switch)
    (check_switch; exit "$fail") > "$WORK/switch.out" 2>&1 &
    pids+=($!)
fi
for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || fail=1
    cat "$WORK/${names[$i]}.out"
done
exit "$fail"
