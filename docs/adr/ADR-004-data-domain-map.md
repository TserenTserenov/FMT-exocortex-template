# ADR-004: IWE Data Domain Map

**Status:** Accepted (methodology, recommended structure)
**Date:** 2026-08-16 (amendment 2026-08-18: domains 2.5/2.6 → `machine-dialogue`; roles→family table and `MC-slug` rules added 2026-08-28; amendment 2026-11-27: codes 2.5/2.6 retired, starter storage set; amendment 2026-11-30: `personal-development` role)
**Context:** WP-526 (New IWE Structure), Ph2/Ph4/Ph5/Stage 6, peer sessions Claude+Kimi `2026-08-16-21-wp526-f4-template-transfer` and Claude+Kimi+Codex `2026-08-28-12-wp526-migration-continue`

---

## Context

The repository structure inside a single IWE instance (template + user repos) grows organically unless designed upfront. User data types — profile, events, knowledge, session dialogues, and so on — mix with code, plans, and machine artifacts in one place. Over time this hurts tool performance, security (personal data quarantine depends on convention, not structure), and the ability to update the template without manual conflict resolution.

This map is the output of a dedicated review (WP-526) that passed internal architecture assessment (EMOGSSB profile; critical characteristics — Security and Evolvability — no veto). It records the **recommended** structure for a new IWE user. It does not require existing users to migrate: each user may follow their own path and pace toward this map, or deviate from it by their own decision.

**Related document:** [DATA-RESIDENCY.md](../DATA-RESIDENCY.md) — an earlier, simpler predecessor (WP-475, 2026-07-10). Its §3 contains a plain-text table of four data types (2.1–2.4) without change rate, sensitivity, or flow rules. This ADR does not replace or edit that document — it retains its own, already-closed phase boundary. This ADR introduces a more complete, machine-readable map alongside it, with an explicit one-way cross-reference (here → there).

## Decision

### Domain Map (type × rate)

Rate axis: **hot** (edited daily / every session) · **warm** (by work phase, over weeks) · **cold** (archive, rarely or never).

| Domain | Rate | Storage role | Rationale |
|---|---|---|---|
| 2.1 facts about the carrier (profile, characteristics) | warm | `personal-declarative` (git) + platform runtime Projection | declaration and computed value are separated by role, not mixed |
| 2.2 events / telemetry | hot | `personal-data` (git, append-only) + platform DB | active write stream — the main source of history growth and conflicts when mixed with planning |
| 2.3 knowledge / captures | warm | `governance-personal`: monthly records `inbox/captures/YYYY-MM.md` — authoritative home for raw material; off-git Memory — recoverable Projection; skill development materials (course notes, lesson plans) — `personal-development`; formalised knowledge — `promoted-knowledge` (Pack) | raw notes, skill materials, and formalised knowledge are different stages and serve different readers — they belong in different homes; see amendments 2026-11-27 and 2026-11-30 below |
| 2.4 non-formalisable | — | explicit quarantine "do not place" | not a structure, but a marker — the decision is made separately; this map only references it |
| agent dialogues (former code 2.5; session transcripts) | warm→cold | `machine-dialogue` (git, `MC-*`, e.g. `MC-sessions`; amendment 2026-08-18 below) | not a fact, not telemetry, and not ready knowledge — raw material for subsequent knowledge extraction; archived over time, not deleted |
| quarantined dialogues (former code 2.6; a subset of agent dialogues) | — | same home as agent dialogues, with separate access control | third-party data inside dialogues requires a stricter access regime than other dialogues |
| runtime / state | hot | outside git (e.g. `.iwe-runtime/`) | declared explicitly as a storage class; not carried into git history |
| code / scripts — working copy | hot | user's working repository | edited in any session that requires a tool fix |
| code / scripts — promoted copy | warm | `IWE/scripts/` | updated on a promotion decision, not daily — same logic, different stage |
| plans / working contexts | hot | `governance-personal`, with no telemetry stream and no single growing knowledge file inside | mixing planning with an active write stream causes conflicts at session close |

### Storage Roles

The `homes` field in [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml) uses portable role labels instead of concrete repository names (repository names are each user's personal choice, not part of the template). The "Family" column is the prefix under which the role is physically registered (IWE repository map, WP-526 Ph5, pilot decision 2026-08-18 — see amendment below):

| Role | Purpose | Family | Example |
|---|---|---|---|
| `governance-personal` | Planning, working contexts | `DS-*` | user's personal strategy repository |
| `personal-data` | Active event / telemetry stream (2.2), off-axis quarantine | `PD-*` | separate append-only repository or DB |
| `personal-declarative` | Stable facts about the user (2.1) | `PD-*` | repository with personal data |
| `promoted-knowledge` | Formalised, promoted knowledge (2.3) | `PACK-*` | domain Pack repositories |
| `platform-runtime` | Computed / aggregated views | outside git | platform DB (optional for the distribution) |
| `machine-dialogue` | Session dialogues with agents (former codes 2.5/2.6 retired) — not read by the person day-to-day | `MC-*` | dialogue repository (see amendment below) |
| `personal-development` | Personal development materials (2.3): one folder per Skill the person is developing (course notes, lesson and program plans, repertoire, exercises, progress description) | `DS-*` | one "Personal Development" repository, e.g. `DS-personal-development` (see amendment 2026-11-30) |

**Five fields per role (added 2026-11-30, WP-526 Ph16)** — when a repository is created, who creates it and by what path, who writes to it (confirmed writer or hypothesis), what the assistant does when it is absent, and the secrets mode — are recorded in the `storage_roles` section of [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml). When this table and the registry conflict, the registry is the source of truth.

**`MC-*` semantics (added 2026-08-18, WP-526).** At startup the family contains exactly one repository — `MC-sessions`. Extending the family (a second or subsequent `MC-*` repository) requires a separate ADR and cannot be introduced by analogy.

**Extension precedent: ADR-006** (personal decision context, not part of the template) — a second repository in the family, a daily-input routing log. It clarifies the semantics: user-input content is acceptable as a log field when the record is an artifact of the routing act, not a fact about the person (the home for facts remains `PD-*`). The template for new repositories is not changed by this precedent.

**Amendment 2026-08-18 (pilot decision, WP-526 Ph5, third pass evening of 2026-08-18) — domains 2.5/2.6 moved from `governance-personal` to `machine-dialogue`.** The original decision of 2026-08-16 (this section, commit `f88a582`) placed session dialogues in `governance-personal` (`sessions/` inside the personal strategy repository). The pilot reconsidered this two days later: dialogues are not governance content but machine data — agent-to-agent — for which a separate fifth family `MC-` was created. The `homes` field for domains 2.5/2.6 in [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml) was updated accordingly. The previous value (`governance-personal (sessions/)`) is preserved here as decision history, not as an alternative.

**Amendment 2026-11-27 (pilot decisions, WP-526 Ph14; revision of the August decision using method DP.M.643 "IWE Structure Formation Method", PACK-digital-platform).**

1. **Codes 2.5/2.6 retired.** Agent dialogues and quarantined dialogues are not types on the personal axis 2.1–2.4 (structure concept, revision 2026-09-08); their home is `machine-dialogue` (`MC-*`), as in amendment 2026-08-18.
2. **Home for raw knowledge 2.3.** The authoritative home for raw material is monthly records `inbox/captures/YYYY-MM.md` in the repository with the `governance-personal` role; off-git Memory is a recoverable Projection; formalised knowledge is a Pack. The previous row ("off-git memory + Pack") did not name the home for raw material.
3. **Starter storage set.** A repository is created when a path has an actual writer. The computer installation (`setup.sh`) creates only the repository with the `governance-personal` role. Pilot decision 2026-11-27 for the browser path (`create_personal_data_space`): the events repository (`personal-data`) and personal facts repository (`personal-declarative`) are created on first write, not at onboarding. Rationale: a 2026-11-27 measurement against the platform index showed that 41 people have both repositories; content beyond the starter file exists in 17 events repositories and 11 facts repositories. These numbers indicate "no writes in most repositories," not "no writer" — by design a writer exists: the browser assistant, acting on the person's request. The repository is created with the person's own token issued in the browser, so the first write means: offer to create the repository, person confirms, write retried. Rule when a repository is absent: offer to create the required one; until it is created, one pointer line in `governance-personal` inbox is acceptable, with no events or facts content — there is no general "fallback home" in the strategy repository. Implementation is separate work (WP-526 Ph18); until then the browser path creates all three repositories at once. Storage roles and registry fields — WP-526 Ph16.
4. **Dialogue repository for a new user.** The `machine-dialogue` repository is created on the first dialogue write, not at installation. Decision made; implementation is separate work. Until then the fallback path described below applies ("Behavior of `session-guard.sh` without `MC-sessions`").

**Amendment 2026-11-30 (pilot decision, WP-526 Ph16; request FMT #1473 — home for course notes).**

1. **`personal-development` role.** Materials a person maintains for the development of their Skills live in a single "Personal Development" repository with one folder per Skill, not in a separate repository per Skill. Rationale: repositories do not multiply for the person; Obsidian and other readers open one folder; course notes get a natural home — the folder for the Skill the course serves. The name is taken from the MIM "Personal Development" program: the repository holds materials the participant maintains through it and independently. Family — `DS-*` as a personal-space repository, outside the three ecosystem DS subtypes (instrument, governance, surface; DP.KR.001 §3.3); the subtype is recorded in the repository passport. Not `PD-*`: these are the person's working materials, not data about them.
2. **Boundary with adjacent roles.** `personal-development` holds materials: notes, lesson and program plans, repertoire, exercises, progress descriptions. Lesson minutes, results, and scale values are events in `personal-data` (project ≠ project data, DP.KR.001 §3.4). Life-level goals ("master by summer") go in `governance-personal`. Formalised Skill knowledge, if the person is building their own Pack, goes in `promoted-knowledge`. Short raw notes made during work still go into monthly records `inbox/captures/YYYY-MM.md` (amendment 2026-11-27, item 2); course or lecture notes are not such a note — they are Skill materials.
3. **Exception — separate repository.** GitHub grants access to an entire repository at once, not to a folder. If a mentor or coach needs to see only one Skill, or if audio and video recordings accumulate in the folder, that Skill is extracted into a separate repository `DS-{slug}`. This is an exception, not the rule. The owner grants the mentor access by their own explicit decision; by default materials are readable only by the owner and their agents (domain 2.3 `internal` level).
4. **When it is created.** Not at installation: the repository is created on the first write of material for the first Skill, or on explicit request by the person (the same principle as amendment 2026-11-27, item 3).
5. **Supersedes** the conclusion from the pilot decision of 2026-08-18 on the repository map (WP-526 Ph5; not recorded in this ADR — this is not amendment 2026-08-18 about dialogues) regarding a separate repository per Skill development project (the template author had a piano repository). The previous decision is preserved in the WP-526 decision history, not as an alternative.

### Machine-Readable Source of Truth

The full schema (12 domains, rate, sensitivity level, permitted flows, control mechanism, maturity) is in [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml). This table is a condensed human-readable summary; the YAML is the source of truth when they conflict.

## What Is Outside This Decision

- Migrating an existing user's structure to this map — a personal decision for each user, not a template requirement. **This ADR does not plan automatic migration**: an existing Exocortex with `sessions/` inside a governance repository (structure prior to amendment 2026-08-18 above) migrates to `machine-dialogue`/`MC-sessions` through a manual procedure described in the original decision context (WP-526 Ph5, Stage 3: `DS-my-strategy/inbox/WP-526/WP-526.md`), not in this template.
- The technical access-control mechanism for quarantine (2.4/2.6) — declared as a requirement; implementation is outside the scope of this ADR.
- Edits to [DATA-RESIDENCY.md](../DATA-RESIDENCY.md) — a document of a separate, already-closed decision (WP-475); not to be edited.

## Behavior of `session-guard.sh` Without `MC-sessions` (2026-08-29, bug found and fixed, peer session with Kimi+Codex)

A fresh template installation does not receive `MC-sessions` automatically (see the item above — the repository is created "on demand," not by `setup.sh`). This meant that `scripts/session-guard.sh` (delivered by this same template; source of truth — the author's `~/IWE/scripts/session-guard.sh`; synced by `template-sync.sh`) failed on the very first session open for a new user with the error "MC-sessions not found" instead of operating normally.

**Bug found in passing (not a hypothetical risk — already in the code):** a line unconditionally creating the `MC-sessions` directory on every script run fired before any existence check. Because of this, the intended protection — "explicit error instead of silent write to the wrong place" — never triggered: the script silently used an empty, non-git, freshly created folder. Fixed by removing that early command and moving the creation to the point of actual use.

**Resulting behavior (`resolve_orz_sessions_dir()` in `session-guard.sh`):**
- `MC-sessions` exists and is a git repository → used normally.
- `MC-sessions` is physically absent → treated as an unmigrated or fresh installation; path `$GOV_REPO/sessions` is used (behavior prior to WP-526 Ph2), with an explicit `WARN` to stderr.
- `MC-sessions` exists but is NOT a git repository, OR `IWE_SESSIONS_ROOT` is explicitly set but the path is unavailable → treated as a broken, already-migrated installation; the script fails with an explicit error; fallback to `$GOV_REPO/sessions` does not occur (otherwise a migrated user would end up with a second, undetectable source of truth).

**Accepted residual risk:** the script can distinguish "never migrated" from "migrated but the `MC-sessions` directory has gone missing" only by the directory's presence — no dedicated migration marker was introduced (unnecessary infrastructure for a rare case). In practice this means: if a previously migrated user's `MC-sessions` is deleted (manually or by an external process), the script will silently fall back to `$GOV_REPO/sessions`, emitting only a `WARN` to stderr. In automated runs (cron / launchd) that warning may go unnoticed. This was judged low-probability (a local git repository with history and a remote does not disappear on its own) and accepted as a conscious decision, not an oversight.
