# IWE Documentation

This index lists the IWE template documentation for users. If you are new to IWE, start with the first section.

## Get started

| Document | What it covers |
|---|---|
| [Beginner's guide](onboarding/onboarding-guide.md) | What IWE is, why you might use it, and what it includes, without technical jargon |
| [Quick start](QUICK-START.md) | Get to your first session in 15 minutes if Git and Claude Code are already installed |
| [Full setup](SETUP-GUIDE.md) | Step-by-step setup on a fresh computer, installation checks, and fixes for common problems |
| [Connect the AI Assistant in your browser](onboarding/web-connect-guide.md) | Use an Assistant that knows the Community of Engineer-Managers methodology, without installing anything on your computer |
| [Instructions for a browser project](BROWSER-CI-TEMPLATE.md) | Ready-to-paste project instructions for claude.ai or ChatGPT if you work without VS Code |

## Understand how IWE works

| Document | What it covers |
|---|---|
| [Learning path](LEARNING-PATH.md) | Architecture, principles, protocols, the Pack, and roles, with a quick reference at the end |
| [Why principles matter more than skills](principles-vs-skills.md) | The generative hierarchy: from principles to skills |
| [IWE layers](onboarding/iwe-layers.md) | How IWE is organized and what you can change in each layer |
| [What happens to your settings during an update](onboarding/architecture-layers.md) | The platform layer, your customizations, and what updates preserve |
| [Diagrams](onboarding/onboarding-diagrams.md) and [slides](onboarding/onboarding-slides.md) | Visual introductions to IWE |
| [Create a Pack](PACK-CREATION.md) | Build a working knowledge base for your domain from scratch |
| [Help](IWE-HELP.md) | A quick IWE reference that the bot also uses to answer questions |

## Connect agents

| Document | What it covers |
|---|---|
| [Portability](PORTABILITY.md) | What works outside macOS or Claude Code and how to set it up |
| [Add a new agent to IWE](AGENT-VENDOR-SETUP.md) | The general setup process and a table showing what works with each agent |
| [ChatGPT and Codex](CHATGPT-CODEX-SETUP.md) | Connect Codex and ChatGPT in the browser |
| [Kimi Code](KIMI-SETUP.md) | Connect Kimi Code in VS Code |
| [Kimi in the browser](KIMI-BROWSER-SETUP.md) | Access IWE in your browser through a dedicated web page |
| [Hand off work between agents](inter-agent-handoff.md) | How Kimi and Claude Code pass context to each other |
| [Agent coordination](agent-coordination-manifest.md) | Rules that keep agents from interfering with one another when they work in parallel |
| [Platform compatibility](PLATFORM-COMPAT.md) | Windows support status (WSL2, Git Bash) and a compatibility checklist for template changes |

## Automation and security

| Document | What it covers |
|---|---|
| [Cloud scheduler](CLOUD-SCHEDULER.md) | Backups and checks through GitHub Actions, even when your computer is off |
| [Protection against irreversible commands](DESTRUCTIVE-GUARD.md) | Which agent commands the guard blocks and why |
| [Agent error tracking](AGENT-FAULT-PROCESS.md) | How to record and review recurring agent errors |
| [Verify the knowledge server](VERIFY-KNOWLEDGE-MCP.md) | How to check that the connected knowledge server responds correctly |
| [Local Hindsight memory store](hindsight-setup.md) | Run an optional memory store on your own computer |

## Data

| Document | What it covers |
|---|---|
| [IWE Data Policy](DATA-POLICY.md) | What the platform collects about you, where it stores the data, and how to delete it |
| [Data residency](DATA-RESIDENCY.md) | Where you can and cannot send data you bring into IWE |
| [Consent to access personal data](RESIDENCY-GATE-USAGE.md) | How the function asks for consent before working with personal data |
| [Data Domain Registry](DATA-DOMAINS-REGISTRY.yaml) | A machine-readable list of data domains |
| [Data Domain Map](adr/ADR-004-data-domain-map.md) | Why repositories are grouped into families |

## Catalogs

| Document | What it covers |
|---|---|
| [Skills](skills-catalog.md) | All agent skills in the template |
| [Roles](roles-catalog.md) | Background roles such as the Strategist and the Extractor |
| [Scripts](scripts-catalog.md) | Platform utility scripts |
| [Use cases](use-cases/USE-CASES.md) | 15 scenarios, from Day Planning to Knowledge Formalization (Pack) |
| [Clear agent responses](response-clarity-catalog.md) | How the agent writes for people rather than for an automated checker |

## Decisions and migrations

| Document | What it covers |
|---|---|
| [ADR-001](adr/ADR-001-setup-in-template.md), [ADR-002](adr/ADR-002-modular-roles.md), [ADR-003](adr/ADR-003-hosting-platform.md), [ADR-004](adr/ADR-004-data-domain-map.md) | Architecture decisions for the template |
| [Migrate your strategy to v0.27.0](migrations/strategy-v0.27.0.md) | For users who installed the template before v0.27.0 |
| [Release notes](releases/) | Details of individual releases |

## For template developers

[Get started as a developer](https://github.com/iwesys/IWE/blob/main/docs/developer/README.md): the development pipeline, the task card template, and the code style. The same guide links to documentation for template maintainers on the release process, the release audit log, emergency removal of branch protection, live checks, and skill maintenance. Installed copies do not include these documents, so the link takes you to GitHub.

