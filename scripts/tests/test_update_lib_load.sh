#!/usr/bin/env bash
# WP-5 F81.6 part D, risk 1 of the decision record: a library in setup/lib/ that update.sh
# loads must be there in the transition run, the first run of an update.sh that needs it.
# Step 0 replaces only update.sh; every other file arrives in Step 2. For every setup/lib/*.sh
# that update.sh names outside comments:
#   1. it is listed in SETUP_EXPLICIT_INCLUDE of generate-manifest.sh and in update-manifest.json;
#   2. update.sh loads it after the Step 2 download;
#   3. no top-level line of update.sh before the loader calls a function of the library,
#      directly or through functions of update.sh that call one (transitively);
#   4. update.sh does not define a function of the library itself (no second copy).
# Static: reads the files, runs nothing of update.sh.
set -uo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
UPDATE_SH="$ROOT/update.sh"
fail=0
ok() { echo "  ok: $*"; }
bad() { echo "  FAIL: $*" >&2; fail=1; }

# analyze LIBPATH "FN..." — prints LOADER n, DOWNLOAD n, SHADOW name, CALL n: line.
analyze() {
    awk -v libpath="$1" -v libfns="$2" '
    function isword(c) { return c ~ /[A-Za-z0-9_]/ }
    function refs(s, name,    p, off, b, a) {
        off = 0
        while ((p = index(substr(s, off + 1), name)) > 0) {
            b = (off + p > 1) ? substr(s, off + p - 1, 1) : ""
            a = substr(s, off + p + length(name), 1)
            if (!isword(b) && !isword(a)) return 1
            off = off + p
        }
        return 0
    }
    # A trailing comment names functions without calling them; a "#" inside quotes is not one.
    function code_part(s,    i, c, q) {
        q = ""
        for (i = 1; i <= length(s); i++) {
            c = substr(s, i, 1)
            if (c == "\\" && q != SQ) { i++; continue }
            if (q != "") { if (c == q) q = ""; continue }
            if (c == "\"" || c == SQ) { q = c; continue }
            if (c == "#" && i > 1 && substr(s, i - 1, 1) ~ /[ \t]/) return substr(s, 1, i - 1)
        }
        return s
    }
    # tainted: variables that hold the library path, directly or copied from one that does
    function note_taint(s,    v, t, found) {
        if (match(s, /(^|[ \t;])for [A-Za-z_][A-Za-z0-9_]* in /) && index(s, libpath)) {
            v = substr(s, RSTART, RLENGTH); sub(/ in $/, "", v); sub(/.*for /, "", v); tainted[v] = 1
        }
        if (match(s, /(^|[ \t;])[A-Za-z_][A-Za-z0-9_]*="?[^ ;]*/)) {
            v = substr(s, RSTART, RLENGTH); sub(/^[ \t;]/, "", v); t = v
            sub(/=.*/, "", v); sub(/^[^=]*=/, "", t)
            found = index(t, libpath) > 0
            for (f in tainted) if (index(t, "$" f) || index(t, "${" f "}")) found = 1
            if (found) tainted[v] = 1
        }
    }
    # sources: the line itself loads the library; a mere mention of the path does not
    function sources(s,    f) {
        if (s !~ /^[ \t]*(if[ \t]+(![ \t]+)?)?(\.|source)[ \t]/) return 0
        if (index(s, libpath)) return 1
        for (f in tainted) if (index(s, "$" f) || index(s, "${" f "}")) return 1
        return 0
    }
    BEGIN { SQ = sprintf("%c", 39); n = split(libfns, L, " "); for (i = 1; i <= n; i++) S[L[i]] = 1 }
    {
        line[NR] = code_part($0)
        comment[NR] = ($0 ~ /^[ \t]*#/)
        if (!comment[NR]) note_taint(line[NR])
        if (!inbody && $0 ~ /^[A-Za-z_][A-Za-z0-9_]*\(\)[ \t]*\{/) {
            cur = $0; sub(/\(\).*/, "", cur)
            owner[NR] = cur; defined[cur] = NR
            # a one-line function closes on its own line
            rest = $0; sub(/^[^{]*\{/, "", rest)
            inbody = (rest ~ /\}[ \t]*$/) ? 0 : 1
            next
        }
        owner[NR] = inbody ? cur : ""
        if (inbody && $0 ~ /^\}/) inbody = 0
    }
    END {
        for (f in S) if (f in defined) print "SHADOW " f
        changed = 1
        while (changed) {
            changed = 0
            for (i = 1; i <= NR; i++) {
                o = owner[i]
                if (o == "" || (o in S) || comment[i]) continue
                for (f in S) if (refs(line[i], f)) { S[o] = 1; changed = 1; break }
            }
        }
        for (i = 1; i <= NR; i++)
            if (owner[i] != "" && !comment[i] && sources(line[i])) loaderfn[owner[i]] = 1
        loader = 0; download = 0
        for (i = 1; i <= NR; i++) {
            if (owner[i] != "" || comment[i]) continue
            if (refs(line[i], "download_batch")) download = i
            if (loader) continue
            hit = sources(line[i])
            for (f in loaderfn) if (refs(line[i], f)) hit = 1
            if (hit) loader = i
        }
        print "LOADER " loader
        print "DOWNLOAD " download
        for (i = 1; i < loader; i++) {
            if (owner[i] != "" || comment[i]) continue
            for (f in S) if (refs(line[i], f)) { print "CALL " i ": " f " in: " line[i]; break }
        }
    }' "$UPDATE_SH"
}

LIBS=$(grep -v '^[[:space:]]*#' "$UPDATE_SH" | grep -o 'setup/lib/[A-Za-z0-9_.-]*\.sh' | sort -u)
# WP-5 F81.6 part D: the libraries update.sh must load; one missing from update.sh is a failure,
# a new one is checked below without being listed here.
for want in setup/lib/apply-op.sh setup/lib/codex-hooks-report.sh; do
    case $'\n'"$LIBS"$'\n' in
        *$'\n'"$want"$'\n'*) ok "update.sh loads $want" ;;
        *) bad "update.sh does not name $want" ;;
    esac
done

INCLUDE_BLOCK=$(awk '/^SETUP_EXPLICIT_INCLUDE=\(/ { on = 1; next } on && /^\)/ { on = 0 } on' "$ROOT/generate-manifest.sh")

for lib in $LIBS; do
    echo "== $lib"
    if [ ! -f "$ROOT/$lib" ]; then
        bad "$lib is named in update.sh but does not exist"
        continue
    fi
    if printf '%s\n' "$INCLUDE_BLOCK" | grep -qF "\"$lib\""; then
        ok "listed in SETUP_EXPLICIT_INCLUDE"
    else
        bad "$lib is not in SETUP_EXPLICIT_INCLUDE of generate-manifest.sh: the manifest will not deliver it"
    fi
    if grep -qF "\"path\": \"$lib\"" "$ROOT/update-manifest.json"; then
        ok "listed in update-manifest.json"
    else
        bad "$lib is not in update-manifest.json (regenerate it with generate-manifest.sh)"
    fi

    fns=$(sed -n 's/^[[:space:]]*\([A-Za-z_][A-Za-z0-9_]*\)()[[:space:]]*{.*/\1/p' "$ROOT/$lib" | sort -u | tr '\n' ' ')
    if [ -z "$fns" ]; then
        bad "$lib defines no function"
        continue
    fi
    out=$(analyze "$lib" "$fns")
    loader=$(printf '%s\n' "$out" | sed -n 's/^LOADER //p')
    download=$(printf '%s\n' "$out" | sed -n 's/^DOWNLOAD //p')
    shadows=$(printf '%s\n' "$out" | sed -n 's/^SHADOW //p')
    calls=$(printf '%s\n' "$out" | sed -n 's/^CALL //p')

    if [ -n "$shadows" ]; then
        bad "update.sh still defines library functions itself: $(printf '%s' "$shadows" | tr '\n' ' ')"
    else
        ok "update.sh defines none of its functions"
    fi
    if [ "${loader:-0}" -eq 0 ]; then
        bad "no top-level loader line for $lib found"
        continue
    fi
    if [ "${download:-0}" -eq 0 ]; then
        bad "the top-level Step 2 download (download_batch) is not found in update.sh"
    elif [ "$loader" -gt "$download" ]; then
        ok "loaded at line $loader, after the Step 2 download at line $download"
    else
        bad "loaded at line $loader, before the Step 2 download at line $download: the transition run does not have it yet"
    fi
    if [ -n "$calls" ]; then
        bad "called before its loader (line $loader):"
        printf '%s\n' "$calls" | sed 's/^/      line /' >&2
    else
        ok "no function of it is called before line $loader"
    fi
done

echo "Result: $([ "$fail" -eq 0 ] && echo PASS || echo FAIL)"
exit "$fail"
