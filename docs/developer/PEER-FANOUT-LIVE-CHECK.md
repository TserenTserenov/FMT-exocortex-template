# Live Verification of Subtask Fan-Out to Multiple Agents

Distributing independent subtasks to multiple agents (the `/peer-fanout` skill) is included in release 0.43 only after a person who is **not** the template author verifies it on their own installation. If that verification does not happen before the release, the scheme moves to 0.44.

The verification takes about five minutes and uses three standard Claude calls against your subscription.

## Prerequisites

- A clean IWE installation at version 0.43 (release candidate) on macOS or Linux.
- Claude Code installed and authenticated: the `claude` command in the terminal opens Claude without prompting you to sign in.
- Kimi, Codex, and other agents are **not** required.

## Step 1. Open a terminal

On macOS: press Cmd+Space, type `Terminal`, press Enter. A window with a blinking cursor opens.

On Linux: open the Terminal application from the application menu.

You can also use VS Code: menu **Terminal** → **New Terminal**; the terminal panel opens at the bottom of the window.

## Step 2. Create a folder for the verification

Paste this command into the terminal and press Enter:

```bash
export FANOUT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/fanout-check.XXXXXX"); echo "$FANOUT_DIR"
```

The terminal prints the path to a new empty folder (for example, `/tmp/fanout-check.Ab12Cd`). Do not close the terminal window for the rest of the verification: the following commands use this folder.

## Step 3. Write three subtasks

Paste this command into the same terminal and press Enter:

```bash
printf '%s\t%s\t%s\n' a claude "Name one capital city in Europe and one of its landmarks." b claude "Name one river in Asia and the country it flows through." c claude "Name one animal from Australia and what it eats." > "$FANOUT_DIR/t.tsv"; cat "$FANOUT_DIR/t.tsv"
```

The terminal shows three lines: each line starts with the letter `a`, `b`, or `c`, followed by the word `claude` and the question text.

## Step 4. Locate the fan-out script

Paste this command into the same terminal and press Enter:

```bash
FANOUT="${IWE_SCRIPTS:-${IWE_WORKSPACE:-$HOME/IWE}/scripts}/peer-fanout.sh"; [ -f "$FANOUT" ] || FANOUT="${IWE_TEMPLATE:-${IWE_WORKSPACE:-$HOME/IWE}/IWE}/scripts/peer-fanout.sh"; ls -l "$FANOUT"
```

The terminal shows one line with a path ending in `peer-fanout.sh`. If you see `No such file or directory` instead, the installation is not 0.43: stop and report this in the merge request.

## Step 5. Run the fan-out

Paste this command into the same terminal and press Enter:

```bash
bash "$FANOUT" --tasks "$FANOUT_DIR/t.tsv" --out-dir "$FANOUT_DIR/out"; echo "exit=$?"
```

Wait from a few seconds to a couple of minutes: three agents respond simultaneously and the script asks no questions. When finished, the terminal prints a table of three rows (columns `id`, `vendor`, `status`, `bytes`, `elapsed_s`), a summary line in the form `ok=3 total=3 out_dir=... wall_s=...`, and a final line `exit=0`.

If you see the line `PREFLIGHT FAIL: CLI 'claude' not found in PATH`, the terminal cannot find Claude Code: return to the Prerequisites section.

## Step 6. View the answers

Paste this command into the same terminal and press Enter:

```bash
for f in a b c; do echo "== $f"; cat "$FANOUT_DIR/out/$f.md"; done
```

Below each line `== a`, `== b`, `== c` the answer to its question appears: a capital city, a river, an animal.

## The verification passes if all of the following hold

1. The last line of Step 5 is `exit=0`.
2. The summary line starts with `ok=3 total=3`.
3. All three answers from Step 6 are non-empty and address their respective questions.
4. The number after `wall_s=` is less than the sum of the three numbers in the `elapsed_s` column: the subtasks ran concurrently, not sequentially.

## Where to report the result

Copy the table and the summary line from Step 5 out of the terminal and add them as a comment in the merge request for this scheme (or in the release 0.43 discussion thread). Include the IWE version, the operating system (macOS or Linux), and whether the verification passed on all four points.

