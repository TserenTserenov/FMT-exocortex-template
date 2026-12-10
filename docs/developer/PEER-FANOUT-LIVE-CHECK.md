# Live check: Distributing subtasks to multiple agents

Use this guide to check how your IWE installation distributes independent subtasks to multiple agents with the `/peer-fanout` Skill. It shows what to run and how to tell whether the distribution works.

The check takes about five minutes and uses three standard Claude calls on your subscription.

## Prerequisites

- IWE version 0.43 or later on macOS or Linux.
- Claude Code installed and signed in. Run `claude` in the terminal to confirm that Claude opens without prompting you to sign in.
- You do **not** need Kimi, Codex, or any other agents.

## Step 1. Open a terminal

On macOS, press Cmd+Space, type `Terminal`, and press Enter. A window opens with a blinking cursor.

On Linux, open the Terminal app from the applications menu.

You can also use VS Code: select Terminal → New Terminal. The terminal panel opens at the bottom of the window.

## Step 2. Create a folder for the check

Paste this command into the terminal and press Enter:

```bash
export FANOUT_DIR=$(mktemp -d "${TMPDIR:-/tmp}/fanout-check.XXXXXX"); echo "$FANOUT_DIR"
```

The terminal prints the path to a new empty folder, such as `/tmp/fanout-check.Ab12Cd`. Keep the terminal open until you finish the check. The remaining commands use this folder.

## Step 3. Write three subtasks

Paste this command into the same terminal and press Enter:

```bash
printf '%s\t%s\t%s\n' a claude "Name one European capital and one of its landmarks." b claude "Name one river in Asia and a country it flows through." c claude "Name one Australian animal and say what it eats." > "$FANOUT_DIR/t.tsv"; cat "$FANOUT_DIR/t.tsv"
```

The terminal shows three lines. Each starts with `a`, `b`, or `c`, followed by `claude` and the question.

## Step 4. Locate the fan-out script

Paste this command into the same terminal and press Enter:

```bash
FANOUT="${IWE_SCRIPTS:-${IWE_WORKSPACE:-$HOME/IWE}/scripts}/peer-fanout.sh"; [ -f "$FANOUT" ] || FANOUT="${IWE_TEMPLATE:-${IWE_WORKSPACE:-$HOME/IWE}/IWE}/scripts/peer-fanout.sh"; ls -l "$FANOUT"
```

The terminal shows one line with a path that ends in `peer-fanout.sh`. If you see `No such file or directory` instead, your installation is older than 0.43. Update IWE and repeat this step.

## Step 5. Run the fan-out script

Paste this command into the same terminal and press Enter:

```bash
bash "$FANOUT" --tasks "$FANOUT_DIR/t.tsv" --out-dir "$FANOUT_DIR/out"; echo "exit=$?"
```

Wait a few seconds to a couple of minutes. The three agents answer concurrently, and the script does not prompt you for input. When it finishes, the terminal prints a three-row table with columns `id`, `vendor`, `status`, `bytes`, and `elapsed_s`. It then prints a summary like `ok=3 total=3 out_dir=... wall_s=...` and a final line, `exit=0`.

If you see `PREFLIGHT FAIL: CLI 'claude' not found in PATH`, the terminal cannot find Claude Code. Return to the Prerequisites section.

## Step 6. Read the answers

Paste this command into the same terminal and press Enter:

```bash
for f in a b c; do echo "== $f"; cat "$FANOUT_DIR/out/$f.md"; done
```

The answer to each question appears under its corresponding line: `== a` for the capital, `== b` for the river, and `== c` for the animal.

## The check passes if all four conditions are met

1. The last line of Step 5 is `exit=0`.
2. The summary line starts with `ok=3 total=3`.
3. All three responses in Step 6 are nonempty and answer their respective questions.
4. The number after `wall_s=` is less than the sum of the three values in the `elapsed_s` column. This confirms that the subtasks ran concurrently rather than one at a time.

## Where to report the result

If the check fails, copy the table and summary line from Step 5 and include them in an issue in the template Repository. Include your IWE version, your operating system (macOS or Linux), and which of the four conditions failed. For each failed subtask, also include the `reason:` line below its table row.

