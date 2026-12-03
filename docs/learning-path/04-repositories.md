# 4. Repositories and Projects

> IWE Learning Path, chapter 4 of 11. [Table of Contents](../LEARNING-PATH.md)

## 4.1. Three Repository Types

Every repository belongs to one of three types. The type determines who creates it and what it stores:

| Type | Subtype | What it stores | Source of truth? | Examples |
|------|---------|---------------|-----------------|---------|
| **Base** | Principles | ZP, FPF, SPF — principles and frameworks | Yes | ZP, FPF, SPF |
| **Base** | Formats | FMT-* — structure protocols | Yes (for the format) | IWE, FMT-s2r |
| **Pack** | — | Domain passport | Yes | PACK-{domain} |
| **DS** | instrument / governance / surface | Derived from Pack | No | DS-strategy, DS-ai-systems |

**Key point:** **Base = the platform provides** (principles, frameworks, templates). **Pack and DS = the Creator builds.** Pack is the **only** source of truth for domain knowledge. DS consumes; it does not create.

**Where to learn more:**
- [CLAUDE.md](../../CLAUDE.md) § 1 — full table, fallback chain
- [memory/repo-type-rules.md](../../memory/repo-type-rules.md) — rules for each type

## 4.2. DS: Three Subtypes

DS is the most common repository type you will create:

| Subtype | What it stores | Examples | When to create |
|---------|---------------|---------|---------------|
| **governance** | Plans, strategy, coordination | DS-strategy, DS-ecosystem-development (local) | During setup (DS-strategy — automatically) |
| **instrument** | Code, bots, agents, MCP | DS-ai-systems, DS-aist-bot | When building a system based on a Pack |
| **surface** | Courses, guides, posts, content | DS-Knowledge-Index, DS-blog | When creating educational content |

## 4.3. Base/Formats — Standard Templates

The platform provides standard formats (Base/Formats) — repository structure protocols:

| Format | Purpose | For whom |
|--------|---------|---------|
| **IWE** | Personal workspace (IWE) | Every T4+ user |
| **FMT-s2r** | Project repositories: 3×3 matrix (systems × roles) | Advanced users with multi-component projects |

**FMT-s2r (System-to-Role)** organises a project around kernels. Each kernel is described through nine documents (3 systems × 3 roles). It is useful when a project has several systems: a mobile app + backend + infrastructure.

> **Custom formats:** A Creator can build their own format — this will be a DS repository with `template: true` set in REPO-TYPE.md.

**Where to learn more:**
- [FMT-s2r/README.md](https://github.com/TserenTserenov/FMT-s2r) — overview and structure

## 4.4. Creating and Managing DS Projects

**When to create:**

| Situation | What to create | How |
|-----------|--------------|-----|
| You have identified a knowledge domain | `PACK-{domain}` | `/pack-new` — guided flow through SPF (checks/clones SPF+FPF, sets the domain, creates the scaffold) |
| You are building a system (bot, tool) | `DS-{project}` (instrument) | `gh repo create DS-my-tool --private` |
| You are creating a course or content | `DS-{project}` (surface) | `gh repo create DS-my-course --private` |
| You are coordinating several systems | `DS-{hub}` (governance) | `gh repo create DS-my-hub --private` |

**What every DS-* repository must contain:**
- `CLAUDE.md` — rules for Claude Code (specific to this repository)
- `inbox/WP-*.md` — contexts of active Work Products (single source — aggregated by `scripts/active-wp-sweep.sh`)
- `MAPSTRATEGIC.md` — where THIS system is heading

**MAPSTRATEGIC.md vs Strategy.md:**

| | MAPSTRATEGIC.md | Strategy.md |
|---|----------------|-------------|
| **Location** | In each system repository | `DS-strategy/docs/` |
| **Author** | System owner | Strategist (aggregation) |
| **Content** | "Where THIS system is heading" | "Where I am heading" |

**Flow:** MAPSTRATEGIC (each repository) → Strategist (session-prep) → Strategy.md → WeekPlan

## 4.5. Naming and Coding

**Repository prefixes:**

| Prefix | Type | Example |
|--------|------|---------|
| `ZP`, `FPF`, `SPF` | Base/Principles | ZP, FPF, SPF |
| `FMT-` | Base/Formats | IWE |
| `PACK-` | Pack | PACK-digital-platform |
| `DS-` | DS | DS-ai-systems, DS-strategy |

**Pack entity coding:** `CONTEXT.TYPE.NNN`

| Part | Meaning | Example |
|------|---------|---------|
| Context | Pack abbreviation | DP (digital-platform), MIM, PD |
| Type | Entity kind | M (method), WP (Work Product), D (Distinction), FM (failure mode) |
| Number | Unique sequential number | 001, 002, … |

**Examples:** `DP.M.001` (method), `MIM.FM.003` (failure mode), `DP.ROLE.001` (agent)

**Where to learn more:**
- [SPF/spec/SPF.SPEC.001-entity-coding.md](https://github.com/TserenTserenov/SPF/blob/main/spec/SPF.SPEC.001-entity-coding.md) — full specification

---

← [3. Thinking Foundation](03-thinking-foundation.md) · [Table of Contents](../LEARNING-PATH.md) · [5. Daily Work](05-daily-work.md) →
