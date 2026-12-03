# 6. Knowledge: Pack and Extraction

> IWE learning path, chapter 6 of 11. [Table of Contents](../LEARNING-PATH.md)

## 6.1. What is a Pack

A Pack is a formalized passport for a Domain. **The single source of truth** for domain knowledge.

**Contains:**
- Bounded Context (domain boundaries)
- Distinctions (what must not be confused)
- Ontology (entities and relationships)
- Roles (who acts)
- Methods (how to act)
- Work Products (outputs of methods)
- Failure Modes (common errors)
- SOTA annotations (knowledge currency)

**Live example:** [PACK-digital-platform](https://github.com/TserenTserenov/PACK-digital-platform) (40+ entities)

## 6.2. Creating a Pack (11 SPF stages)

SPF defines the Pack creation process:

| # | Stage | Description |
|---|-------|-------------|
| 01 | Domain selection | Define and bound the domain |
| 02 | Bounded Context | Establish semantic boundaries |
| 03 | Working with Distinctions | Which pairs must not be confused |
| 04 | Entity identification | Roles, objects, constraints |
| 05 | Information intake | Input materials for analysis |
| 06 | Analysis and formalization | Formalize through distinctions |
| 07 | Method and Work Product extraction | Methods → Work Products |
| 08 | Failure mode extraction | Common interpretation errors |
| 09 | SOTA annotations | current / hypothesis / deprecated |
| 10 | Map maintenance | Relationship graph between entities |
| 11 | Review and evolution cycle | Continuous update protocol |

**Quick start:** `/pack-new` — the Skill will walk you through domain selection and Pack naming, create the scaffold, and display the Phase 1–6 Roadmap.

**Where to learn:**
- [SPF/process/](https://github.com/TserenTserenov/SPF/tree/main/process) — all 11 stages
- [SPF/pack-template/](https://github.com/TserenTserenov/SPF/tree/main/pack-template) — structure Template
- [docs/PACK-CREATION.md](../PACK-CREATION.md) — practical guide for beginners

## 6.3. Pack Structure

```
PACK-{domain}/
├── 00-pack-manifest.md           # Header: name, version, BC
├── 01-domain-contract/
│   ├── 01A-bounded-context.md    # Semantic frame
│   ├── 01B-distinctions.md       # Key distinctions
│   └── 01C-ontology.md           # Entities and relationships
├── 02-domain-entities/
│   ├── 02A-roles.md              # Roles in the domain
│   ├── 02B-objects-of-attention.md
│   ├── 02C-methods-index.md      # Methods index
│   └── 02D-tools-index.md        # Tools index
├── 03-methods/                    # Method cards
├── 04-work-products/              # Work Product cards
├── 05-failure-modes/              # Common errors
├── 06-sota/                       # SOTA annotations
└── 07-map/                        # Navigation map
```

## 6.4. Knowledge Extractor (R2)

**Role:** Transforms information into formalized Pack entities.

**Pipeline:** `classify → route → formalize → validate`

| Scenario | Trigger | When you see the result |
|----------|---------|------------------------|
| Session-Close | Close protocol | On session close, Claude proposes new Pack entities |
| On-Demand | Your command | Immediately in Claude Code |
| Bulk-Extraction | Document processing | After analysis — Extraction Report |
| Inbox-Check | Schedule | In DayPlan (if something new is present) |

**Key rule:** The Extractor always **proposes** — it never writes without approval.

**How this works for you:**
1. You work in Claude Code → captures appear during the Session
2. On Close → Claude activates the Extractor role (R2) and displays the Extraction Report
3. You approve → entities are written to the Pack

**Inbox-Check runs without you** — a headless scheduled run (every 3 hours) cannot use your interactive Claude Code login; it requires a separate long-lived subscription token. Connect once: `cd ~/IWE/IWE && bash roles/extractor/scripts/connect.sh` (after `roles/extractor/install.sh`, see [roles/extractor/README.md](../../roles/extractor/README.md)). Session-Close, On-Demand, and Bulk-Extraction run inside your already-open Session and do not require a separate connection.

**Where to learn:**
- Close protocol (§ 5.1) — when the Extractor activates
- [DP.ROLE.001](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.ROLE.001-platform-roles.md) R2 — full role description

## 6.5. Knowledge MCP Servers

Claude Code connects to the Platform Gateway MCP server (via https://claude.ai/settings/connectors). The `iwe-knowledge` Gateway (`mcp.aisystant.com/mcp`) aggregates all backends — a single connection point for all knowledge tools.

### knowledge — knowledge base search

Hybrid search (vector + keyword) across all Pack repositories and documentation. ~5400 documents.

| Tool | What it does | Example |
|------|-------------|---------|
| `knowledge_search` | Semantic + keyword search | `knowledge_search("platform tiers", source_type="pack")` → DP.ARCH.002 |
| `knowledge_get_document` | Retrieve a specific document by name | `knowledge_get_document("DP.ROLE.001-platform-roles.md")` |
| `knowledge_list_sources` | List all sources | Shows document counts by category |

**Source types:** `pack` (domain knowledge), `guides` (guides), `ds` (processes).

> Search in guides: `knowledge_search("query", source_type="guides")`. A separate guides server is not needed — the Gateway combines all sources.

### digital-twin — participant digital twin

Participant data metamodel: goals, self-assessment, context, progress.

| Tool | What it does | Example |
|------|-------------|---------|
| `dt_describe_by_path` | Metamodel structure | `dt_describe_by_path("/")` → 4 categories IND.1-4 |
| `dt_read_digital_twin` | Read data | `dt_read_digital_twin("1_declarative/1_2_goals")` → participant goals |
| `dt_write_digital_twin` | Write to IND.1 | `dt_write_digital_twin("1_declarative/...", data)` |

> **IND.1 (Declarative)** is the only writable category. IND.2 (Collected), IND.3 (Derived), IND.4 (Generated) are read-only.

### Which tool to use and when

| Situation | Gateway tool |
|-----------|-------------|
| Domain question, pattern, Architecture | `knowledge_search(query, source_type="pack")` |
| Specific document by code (DP.ROLE.001) | `knowledge_get_document("filename")` |
| Learning, methodology, guides | `knowledge_search(query, source_type="guides")` |
| Participant goals, self-assessment | `dt_read_digital_twin("path")` |
| Before writing to Pack — duplicate check | `knowledge_search` + `knowledge_get_document` |

## 6.6. Ontology: Knowledge Graph

An Ontology is a graph of concepts and relationships. Each level has its own:

| Level | Location | Contents |
|-------|----------|----------|
| SPF-level | `SPF/ontology.md` | Universal framework concepts |
| Pack-level | `PACK-{}/01-domain-contract/01C-ontology.md` | Entities of a specific Pack |
| Ecosystem | `DS-ecosystem-development/ontology.md` (local repo) | 31 concepts: Platform + ecosystem |
| Personal | `DS-strategy/ontology.md` | Personal development + cross-links |

**Principle:** SPF inherits FPF → Pack extends SPF → Downstream references Pack.

**Where to learn:**
- [SPF/ontology.md](https://github.com/TserenTserenov/SPF/blob/main/ontology.md) — SPF-level
- [SPF/docs/conceptual-model.md](https://github.com/TserenTserenov/SPF/blob/main/docs/conceptual-model.md) — conceptual map

---

← [5. Daily Work](05-daily-work.md) · [Table of Contents](../LEARNING-PATH.md) · [7. Roles and AI Agents](07-roles-and-agents.md) →

