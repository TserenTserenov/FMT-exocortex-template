# IWE Documentation

Table of contents for template documents. If this is your first time here, start with the first section.

## Get Started

| Document | What is inside |
|---|---|
| [Beginner's Guide](onboarding/onboarding-guide.md) | What IWE is, why it exists, and what it consists of — no technical jargon |
| [Quick Start](QUICK-START.md) | 15 minutes to your first session, assuming Git and Claude Code are already installed |
| [Full Setup](SETUP-GUIDE.md) | Step-by-step from a clean machine, installation verification, and common problem solutions |
| [Connect an AI assistant via browser](onboarding/web-connect-guide.md) | An assistant that knows the MIM methodology, with no installation required |
| [Instructions for a browser-based project](BROWSER-CI-TEMPLATE.md) | Ready-made text for project settings in claude.ai or ChatGPT when working without VS Code |

## Understand How It Works

| Document | What is inside |
|---|---|
| [Learning Path](LEARNING-PATH.md) | Architecture, principles, protocols, Pack, roles; quick reference at the end |
| [Why principles matter more than skills](principles-vs-skills.md) | The generative hierarchy: from principles to skills |
| [IWE Layers](onboarding/iwe-layers.md) | How IWE is structured internally and what you can change where |
| [What happens to settings on update](onboarding/architecture-layers.md) | The platform layer, your additions, and what survives an update |
| [Diagrams](onboarding/onboarding-diagrams.md) and [slides](onboarding/onboarding-slides.md) | Visual materials for getting acquainted with IWE |
| [Pack Creation](PACK-CREATION.md) | From zero to a working knowledge base for your own domain |
| [Help](IWE-HELP.md) | A quick IWE reference — also read by the bot when answering |

## Connect Agents

| Document | What is inside |
|---|---|
| [Portability](PORTABILITY.md) | IWE outside macOS and outside Claude Code: what works and how to connect |
| [New agent in IWE](AGENT-VENDOR-SETUP.md) | General connection procedure and a table of what works in which agent |
| [ChatGPT and Codex](CHATGPT-CODEX-SETUP.md) | Connecting Codex and browser-based ChatGPT |
| [Kimi Code](KIMI-SETUP.md) | Connecting Kimi Code in VS Code |
| [Kimi via browser](KIMI-BROWSER-SETUP.md) | Browser access to IWE through the MIM stand |
| [Handing off work between agents](inter-agent-handoff.md) | How Kimi and Claude Code pass context to each other |
| [Agent coordination](agent-coordination-manifest.md) | Rules to prevent parallel agents from interfering with each other |
| [Platform compatibility](PLATFORM-COMPAT.md) | Windows status (WSL2, Git Bash) and a compatibility checklist for template edits |

## Automation and Security

| Document | What is inside |
|---|---|
| [Cloud Scheduler](CLOUD-SCHEDULER.md) | Backup and checks via GitHub Actions, even when your computer is off |
| [Destructive command guard](DESTRUCTIVE-GUARD.md) | Which agent commands are blocked and why |
| [Agent fault tracking](AGENT-FAULT-PROCESS.md) | How recurring agent errors are recorded and reviewed |
| [Knowledge server verification](VERIFY-KNOWLEDGE-MCP.md) | How to confirm that the connected knowledge server responds correctly |
| [Hindsight local memory store](hindsight-setup.md) | Running the optional memory store on your own machine |

## Data

| Document | What is inside |
|---|---|
| [IWE Data Policy](DATA-POLICY.md) | What the platform collects about you, where it stores it, and how to delete it |
| [Data Residency](DATA-RESIDENCY.md) | Where data you bring into IWE yourself may and may not be sent |
| [Consent for personal data access](RESIDENCY-GATE-USAGE.md) | How the feature requests consent before working with personal data |
| [Data domains registry](DATA-DOMAINS-REGISTRY.yaml) | Machine-readable list of data domains |
| [Data domain map](adr/ADR-004-data-domain-map.md) | Rationale for the repository family split |

## Catalogs

| Document | What is inside |
|---|---|
| [Skills](skills-catalog.md) | All agent skills in the template |
| [Roles](roles-catalog.md) | Background roles: Strategist, Extractor, and others |
| [Scripts](scripts-catalog.md) | Platform service scripts |
| [Use cases](use-cases/USE-CASES.md) | 15 scenarios: from day planning to knowledge formalization |
| [Agent response clarity](response-clarity-catalog.md) | How the agent writes for a person, not for a checking program |

## Decisions and Migrations

| Document | What is inside |
|---|---|
| [ADR-001](adr/ADR-001-setup-in-template.md), [ADR-002](adr/ADR-002-modular-roles.md), [ADR-003](adr/ADR-003-hosting-platform.md), [ADR-004](adr/ADR-004-data-domain-map.md) | Architectural decisions for the template |
| [Strategy migration to v0.27.0](migrations/strategy-v0.27.0.md) | For those who installed the template before v0.27.0 |
| [Release notes](releases/) | Details for individual releases |

## For Template Developers

[Where to start as a developer](https://github.com/iwesys/IWE/blob/main/docs/developer/README.md): the development pipeline, task card template, and code style. Also there: documents for those who release template versions — the release process, release audit log, emergency branch protection removal, live checks, and skill maintenance. These documents are not delivered to installed copies, so the link points to GitHub.

