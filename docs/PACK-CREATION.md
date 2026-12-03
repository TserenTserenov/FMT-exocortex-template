# Creating a Pack: From Zero to a Working Knowledge Base

> A Pack is a repository containing formalized knowledge for a domain.
> It is the single source of truth for domain knowledge in IWE.
> Source of truth for the creation process: [SPF](https://github.com/TserenTserenov/SPF)

---

## Why You Need a Pack

Without a Pack, Claude has no knowledge of your domain's specifics each time — terms, methods, failure modes. With a Pack, that knowledge loads into context automatically.

The generative chain (details: [principles-vs-skills.md](principles-vs-skills.md)):

```
FPF (meta-ontology)  →  SPF (Pack framework)  →  Pack (domain)  →  DS (implementation)
```

A Pack lives between SPF and DS: SPF defines the structure; a Pack fills it with domain knowledge.

---

## Step 0: Distinguish a Domain from a Topic

A Pack is created for a **domain**, not a topic.

| Domain | Topic (not for a Pack) |
|--------|------------------------|
| ML systems development | Machine learning |
| System analysis | Systems Thinking |
| Product management | Product thinking |
| Technical API design | REST API |

**Test:** are there people who DO this professionally? What do they produce (artifacts)?
If yes — it is a domain. If "I find it interesting" — it is a topic.

---

## Quick Start: `/pack-new`

Type in Claude Code:

```
/pack-new
```

or simply: **"I want to create a pack"**, **"new pack on topic X"**, **"create a Pack for Y"**.

The Skill will walk you through the steps:

| Step | What happens |
|------|--------------|
| 0 | Checks for FPF and SPF — clones them if necessary |
| 1 | 3 questions: who practices? what do they produce? how do they fail? |
| 1.5 | One external domain source (SoTA-Sheet-lite): a book, standard, or school + 2–4 theses — BEFORE choosing a name, so the name and domain stay grounded in real practice |
| 2 | Proposes 2–3 name options + a short code → you choose; the name is provisional and is finalized after the first distinctions |
| 3 | Fills in the Bounded Context; terms go into `ontology.md`; the decision on Kind (entity kind of the main concept) goes into `.pfad-decision.md` |
| 4 | Creates the `PACK-{slug}/` structure with starter files (including a decision record and SoTA sheet) |
| 5 | Shows the Ph1–Ph6 content Roadmap + recommends `/verify pack` (baseline Assessment across 11 adequacy coordinates) |

---

## Pack Structure

```
PACK-{slug}/
├── README.md                      # Name + one line about the domain
├── REPO-TYPE.md                   # Type: Pack, upstream: FPF + SPF
├── CLAUDE.md                      # Agent instructions
├── .pfad-decision.md              # Decision record: rejected domain/name/boundary/Kind options
├── 00-pack-manifest.md            # Metadata + entity index
├── ontology.md                    # Domain terms (Ubiquitous Language) — filled in from Step 3
├── 01-domain-contract/
│   ├── 01A-bounded-context.md     # What is in scope / out of scope / terms
│   └── 01B-distinctions.md        # Key distinctions (FPF A.7), maturity marker seed/mature
├── 02-domain-entities/            # Roles, methods, Work Products — list only
├── 03-methods/                    # Method practice cards
├── 04-work-products/              # Work Product cards
├── 05-failure-modes/              # Typical errors and signals
├── 06-sota/                       # Domain sources (starter SoTA sheet — from Step 1.5)
└── 07-map/                        # Entity relationship map
```

Template: [SPF/pack-template](https://github.com/TserenTserenov/SPF/tree/main/pack-template)

---

## Pack Naming

**Formula:** `PACK-{slug}` where slug is a domain noun in Latin characters, kebab-case.

**Name criteria (all required):**
1. Specific: excludes neighboring domains (`product-management`, not `management`)
2. Broad: covers the core methods, not a single tool (not `jira`)
3. Recognizable: a practitioner immediately understands what it covers

**Examples:** `PACK-product-management`, `PACK-system-analysis`, `PACK-technical-writing`

**Anti-examples:** `PACK-everything`, `PACK-jira`, `PACK-notes`, `PACK-ideas`

---

## What to Do After Creating a Pack: the Ph1–Ph6 Roadmap

A Pack is not filled in one sitting. Content is added iteratively.

**Phase order by value:**

| Phase | File | Purpose | Time | Priority |
|-------|------|---------|------|----------|
| **Ph1. Distinctions** | `01B-distinctions.md` | 7–10 "X ≠ Y" pairs for the domain (FPF A.7) | 1–2 h | First — everything else is unreliable without it |
| **Ph2. Entities** | `02-domain-entities/` | Roles, Work Products, methods — list only | 1–2 h | Second — provides the map |
| **Ph3. Methods** | `03-methods/` | Inputs, outputs, quality criteria | 2–4 h | Third — the core of the Pack |
| **Ph4. Work Products** | `04-work-products/` | Artifacts + Definition of Done | 1–2 h | Fourth |
| **Ph5. Failure modes** | `05-failure-modes/` | 5–10 FMs: cause + signal | 1 h | High value, often skipped |
| **Ph6. SoTA — expansion** | `06-sota/` | Deepen sources beyond the starter SoTA sheet (the first source is collected at Step 1.5 of pack-new) | 1–2 h | Last; the starter source is already in place |

**Principle:** start with Ph1 (distinctions). The first 5 distinctions already provide value — Claude stops confusing domain terms.

---

## How to Add Content to a Pack During Work

You do not need to fill a Pack "from scratch" in one session. The right approach is to capture knowledge as you work:

```
Found a pattern or distinction → /ke → Capture: [what] → PACK-{slug}/01B-distinctions.md
```

**The `/ke` command (Knowledge Extraction):**
- Call it at a Work milestone or when you find an important distinction
- Claude announces: "Capture: [what] → [where]"
- When 5+ captures accumulate — run `/apply-captures`

---

## Pack and DS Relationship

A Pack contains **"what this is"** (domain knowledge).
A DS contains **"how we do it"** (implementations, code, plans).

```
Pack-{slug}/03-methods/           ← the method as such (domain)
DS-{project}/docs/how-we-do-X.md ← how this method is implemented for us
```

Do not store in a Pack: code, configs, plans, registries. These belong in DS.
Do not store in DS: definitions, distinctions, methods, failure modes. These belong in a Pack.

---

## Further Reading

| Resource | What |
|----------|------|
| [SPF/process/](https://github.com/TserenTserenov/SPF/tree/main/process) | Detailed instructions for all 11 stages |
| [SPF/pack-template/](https://github.com/TserenTserenov/SPF/tree/main/pack-template) | Templates for each Pack file |
| [Learning path, chapter 6](learning-path/06-knowledge-pack.md) | Principles and frameworks: FPF, SPF, Pack |
| [principles-vs-skills.md](principles-vs-skills.md) | Why a Pack matters more than skills |
| `/fpf` in Claude Code | Verify entity correctness against FPF |

