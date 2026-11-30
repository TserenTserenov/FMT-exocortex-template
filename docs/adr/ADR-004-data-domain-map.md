# ADR-004: IWE Data Domain Map

**Status:** Accepted (methodology, recommended structure)
**Date:** 2026-08-16 (amendment 2026-08-18: domains 2.5/2.6 → `machine-dialogue`; roles→family table and `MC-slug` rules added 2026-08-28; amendment 2026-11-27: codes 2.5/2.6 removed, starter storage set; amendment 2026-11-30: `personal-development` role)
**Context:** WP-526 (New IWE Structure), Ph2/Ph4/Ph5/Stage 6, peer sessions Claude+Kimi `2026-08-16-21-wp526-f4-template-transfer` and Claude+Kimi+Codex `2026-08-28-12-wp526-migration-continue`

---

## Context

The repository structure within a single IWE instance (template + user repos) grows organically unless designed upfront. User data types — profile, events, knowledge, session dialogues, etc. — become mixed with code, plans, and machine artifacts in one place. Over time this degrades tool performance, compromises security (personal data quarantine depends on convention rather than structure), and makes template updates require manual conflict resolution.

This map is the output of a dedicated review (WP-526) that passed internal architectural assessment (EMOGSSB profile; critical characteristics — Security and Evolvability — with no veto). It defines the **recommended** structure for a new IWE user. It does not require existing users to migrate: each user may follow their own path and pace when aligning their structure to this map, or may consciously deviate from it.

**Related document:** [DATA-RESIDENCY.md](../DATA-RESIDENCY.md) — an earlier, simpler predecessor (WP-475, 2026-07-10). Its §3 contains a plain-text table of four data types (2.1–2.4) without change pace, sensitivity, or flow rules. This ADR does not replace or edit that document — it holds its own, already-closed phase boundary. This ADR introduces a more complete, machine-readable map alongside it, with an explicit one-way cross-reference (from here → to there).

## Decision

### Domain Map (type × pace)

Pace axis: **hot** (edited daily / every session) · **warm** (by work phases, over weeks) · **cold** (archive, rarely or never).

| Domain | Pace | Storage role | Rationale |
|---|---|---|---|
| 2.1 facts about the carrier (profile, characteristics) | warm | `personal-declarative` (git) + platform runtime Projection | declaration and computed value are separated by role, not mixed |
| 2.2 events / telemetry | hot | `personal-data` (git, append-only) + platform DB | active write stream — the main source of history growth and conflicts when mixed with planning |
| 2.3 knowledge / captures | warm | `governance-personal`: monthly records `inbox/captures/YYYY-MM.md` — authoritative home for raw material; off-git Memory — recoverable Projection; skill development materials (course notes, lesson plans) — `personal-development`; formalised knowledge — `promoted-knowledge` (Pack) | raw notes, skill materials, and formalised knowledge are different stages with different readers and different homes; see amendments 2026-11-27 and 2026-11-30 below |
| 2.4 non-formalisable | — | explicit quarantine "do not place" | not a structure but a marker — the decision is made separately; this map only references it |
| agent dialogues (former code 2.5; session transcripts) | warm→cold | `machine-dialogue` (git, `MC-*`, e.g. `MC-sessions`; see amendment 2026-08-18 below) | not a fact, not telemetry, and not ready knowledge — raw material for subsequent knowledge extraction; archived over time, not deleted |
| quarantined dialogues (former code 2.6; subset of agent dialogues) | — | same home as agent dialogues, with separate access control | third-party personal data inside dialogues (boundary — P6 DP.M.643) requires a stricter access regime than other dialogues |
| runtime / state | hot | outside git (e.g. `.iwe-runtime/`) | declared explicitly as a storage class; not committed to git history |
| code / scripts — working copy | hot | user's working repository | edited during any session that requires a tool fix |
| code / scripts — promoted copy | warm | `IWE/scripts/` | updated on a promotion decision, not daily — same logic, different stage |
| plans / working contexts | hot | `governance-personal`, with no telemetry stream and no single growing knowledge file inside | mixing planning with an active write stream causes conflicts at session close |

### Storage Roles

The `homes` field in [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml) uses portable role labels instead of specific repository names (repository names are a personal choice of each user, not part of the template). The "Family" column is the prefix under which the role is physically created (IWE repository map, WP-526 Ph5, pilot decision 2026-08-18 — see amendment below):

| Role | Purpose | Family | Example |
|---|---|---|---|
| `governance-personal` | Planning, working contexts | `DS-*` | user's personal strategy repository |
| `personal-data` | Active event / telemetry stream (2.2), off-axis quarantine | `PD-*` | separate append-only repository or DB |
| `personal-declarative` | Stable facts about the user (2.1) | `PD-*` | repository with personal data |
| `promoted-knowledge` | Formalised, promoted knowledge (2.3) | `PACK-*` | domain Pack repositories |
| `platform-runtime` | Computed / aggregated representations | outside git | platform DB (optional for the distribution) |
| `machine-dialogue` | Session dialogues with agents (former codes 2.5/2.6 removed) — not read by a human day-to-day | `MC-*` | dialogue repository (see amendment below) |
| `personal-development` | Personal development materials (2.3): one folder per skill the person is developing (course notes, lesson plans and programmes, repertoire, exercises, progress description) | `DS-*` | one "Personal Development" repository, e.g. `DS-personal-development` (see amendment 2026-11-30) |

**Five fields per role (added 2026-11-30, WP-526 Ph16)** — when the repository is created, who creates it and by what path, who writes to it (confirmed writer or hypothesis), what the assistant does when it is absent, and the secrets mode — are recorded in the `storage_roles` section of [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml). When this table and the registry conflict, the registry is the source of truth.

**Semantics of `MC-*` (added 2026-08-18, WP-526).** At start-up the family contains exactly one repository — `MC-sessions`. Expanding the family (a second or subsequent `MC-*` repository) requires a separate ADR and cannot be introduced by analogy.

**Expansion precedent: ADR-006** (pilot's personal decision context, not part of the template) — a second repository in the family, a daily-input routing log. It clarifies the semantics: user-input content is acceptable as a log field if the record is an artifact of the routing act rather than a fact about the person (the home for facts remains `PD-*`). This precedent does not change the template for new repositories.

**Amendment 2026-08-18 (pilot decision, WP-526 Ph5, third pass evening of 2026-08-18) — domains 2.5/2.6 moved from `governance-personal` to `machine-dialogue`.** The original decision on 2026-08-16 (this section, commit `f88a582`) placed session dialogues in `governance-personal` (`sessions/` inside the personal strategy repository). The pilot revised this two days later: dialogues are not governance content but machine agent-to-agent data, for which a separate fifth family `MC-` was created. The `homes` table for domains 2.5/2.6 in [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml) was updated accordingly. The previous value (`governance-personal (sessions/)`) is preserved here as decision history, not as an alternative.

**Amendment 2026-11-27 (pilot decisions, WP-526 Ph14; revision of the August decision using method DP.M.643 "IWE Structure Formation Method", PACK-digital-platform).**

1. **Codes 2.5/2.6 removed.** Agent dialogues and quarantined dialogues are not types on the personal axis 2.1–2.4 (structure concept, revision 2026-09-08); their home is `machine-dialogue` (`MC-*`), as stated in amendment 2026-08-18.
2. **Home for raw knowledge 2.3.** The authoritative home for raw material is monthly records `inbox/captures/YYYY-MM.md` in the repository with role `governance-personal`; off-git Memory is a recoverable Projection; formalised knowledge belongs in a Pack. The previous line ("off-git Memory + Pack") did not name the home for raw material.
3. **Starter storage set.** A repository is created when a path has an actual writer. Installation (`setup.sh`) creates only the repository with role `governance-personal`. Pilot decision 2026-11-27 for the browser path (`create_personal_data_space`): the events repository (`personal-data`) and personal facts repository (`personal-declarative`) are created on first write, not at onboarding. Rationale: a 2026-11-27 measurement against the platform index showed 41 people had both repositories; content beyond the starter file existed in 17 events repositories and 11 facts repositories. The numbers say "no records in most repositories", not "no writer" — by design a writer always exists: the browser assistant acting on the person's request. The repository is created using the person's own token issued in the browser, so the first write means: offer to create the repository, the person confirms, then the write is retried. Rule when a repository is absent: offer to create the required one; until it is created, one pointer line in `governance-personal` inbox is acceptable, with no events or facts content — there is no general "fallback home" in the strategy repository. Implementation is separate work (WP-526 Ph18); until then the browser path creates three repositories at once. Storage roles and registry fields are covered by WP-526 Ph16.
4. **Dialogue repository for a new user.** The `machine-dialogue` repository is created on first dialogue write, not at installation. The decision is made; implementation is separate work. Until then, the fallback path described below applies ("Behaviour of `session-guard.sh` without `MC-sessions`").

**Amendment 2026-11-30 (pilot decision, WP-526 Ph16; request FMT #1473 — home for course notes).**

1. **Role `personal-development`.** Materials a person maintains for developing their skills live in one "Personal Development" repository with one folder per skill, not in a separate repository per skill. Rationale: repositories do not multiply; Obsidian and other readers open one folder; course notes get a natural home — the folder for the skill the course serves. The name is taken from the MIM "Personal Development" programme: the repository holds materials the participant maintains under that programme and independently of it. Family — `DS-*` as a personal-space repository, outside the three ecosystem DS subtypes (instrument, governance, surface; DP.KR.001 §3.3); the subtype is recorded in the repository passport. Not `PD-*`: these are the person's working materials, not data about them.
2. **Boundary with adjacent roles.** `personal-development` holds materials: notes, lesson plans and programmes, repertoire, exercises, progress descriptions. Session minutes, results, and scale values are events in `personal-data` (project ≠ project data, DP.KR.001 §3.4). Life-level goals ("master by summer") belong in `governance-personal`. Formalised skill knowledge, if the person is building their own Pack, belongs in `promoted-knowledge`. Short raw notes captured during work still go into monthly records `inbox/captures/YYYY-MM.md` (amendment 2026-11-27, item 2); a course or lecture note is not such a note — it is a skill material.
3. **Exception — separate repository.** GitHub grants access to the entire repository at once, not to a folder. If a mentor or trainer needs to see only one skill, or if audio and video recordings accumulate in a folder, that skill is moved to a separate repository `DS-{slug}`. This is an exception, not the rule. The owner grants access to a mentor by an explicit personal decision; by default only the owner and their agents can read the materials (domain 2.3 `internal` level).
4. **When it is created.** Not at installation: the repository is created on the first write of material for the first skill, or on an explicit request from the person (the same principle as amendment 2026-11-27, item 3).
5. **Supersedes** the conclusion from the pilot's 2026-08-18 decision on the repository map (WP-526 Ph5; not recorded in this ADR — this is not amendment 2026-08-18 about dialogues) regarding a separate repository per skill development project (the template author had a piano repository). The previous decision is preserved in the WP-526 decision history, not as an alternative.

### Machine-Readable Source of Truth

The full schema (12 domains, pace, sensitivity level, permitted flows, control mechanism, maturity) is in [DATA-DOMAINS-REGISTRY.yaml](../DATA-DOMAINS-REGISTRY.yaml). This table is a concise human-readable summary; the YAML is the source of truth when the two conflict.

## What This Decision Does Not Cover

- Migration of an existing user's structure to this map — a personal decision for each user, not a template requirement. **This ADR does not plan automatic migration:** an existing Exocortex with `sessions/` inside the governance repository (structure before amendment 2026-08-18 above) requires a manual procedure to migrate to `machine-dialogue`/`MC-sessions`, described in the original decision context (WP-526 Ph5, Stage 3: `DS-my-strategy/inbox/WP-526/WP-526.md`), not in this template.
- Technical access-control mechanism for the quarantine (2.4/2.6) — declared as a requirement; implementation is outside the scope of this ADR.
- Edits to [DATA-RESIDENCY.md](../DATA-RESIDENCY.md) — that document belongs to a separate, already-closed decision (WP-475) and is not edited here.

## Behaviour of `session-guard.sh` Without `MC-sessions` (2026-08-29, found bug + fix, peer session with Kimi+Codex)

A fresh template installation does not receive `MC-sessions` automatically (see the item above — the repository is created "on demand", not by `setup.sh`). This meant that `scripts/session-guard.sh` (delivered by this same template; source of truth — the author's `~/IWE/scripts/session-guard.sh`; synced via `template-sync.sh`) failed on the very first session open for a new user with the error "MC-sessions not found" instead of operating normally.

**Bug found along the way (not a hypothetical risk — already in the code):** a line unconditionally creating the `MC-sessions` directory on every script run fired before any existence check. Because of this, the intended protection — "explicit error instead of silent write to the wrong place" — never triggered: the script silently used the empty, non-git, freshly created folder. Fixed by removing that early command and moving directory creation to the point of actual use.

**Resulting behaviour (`resolve_orz_sessions_dir()` in `session-guard.sh`):**
- `MC-sessions` exists and is a git repository → used normally.
- `MC-sessions` is physically absent → treated as a non-migrated or fresh installation; the path `$GOV_REPO/sessions` is used (behaviour before WP-526 Ph2), with an explicit `WARN` to stderr.
- `MC-sessions` exists but is NOT a git repository, OR `IWE_SESSIONS_ROOT` is explicitly set but the path is unavailable → treated as a broken, already-migrated installation; the script fails with an explicit error; no fallback to `$GOV_REPO/sessions` occurs (otherwise a user who already migrated would have a second, undetectable source of truth).

**Consciously accepted residual risk:** the script can only distinguish "never migrated" from "migrated but `MC-sessions` disappeared" by the presence of the directory — no migration marker was introduced (extra infrastructure for a rare case). In practice this means: if an already-migrated user's `MC-sessions` is deleted (manually or by an external process), the script will silently fall back to `$GOV_REPO/sessions` with only a `WARN` to stderr — in automated runs (cron/launchd) this warning may go unnoticed. This was judged low-probability (a local git repository with history and a remote does not disappear on its own) and accepted as a conscious decision, not an oversight.
