# IWE Data Policy

> **Version:** 1.1 | **Date:** 2026-03-27 | **Full version:** [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

This document explains what data IWE collects, where it stores the data, and how you can manage it.

---

## 1. What data IWE collects

The amount of data IWE collects depends on your tier:

| Tier | What IWE collects |
|-----|----------------|
| **T0 No Account** | Nothing (no account sign-in) |
| **T1 Start** | Telegram Profile, name, occupation, Marathon responses (~15 fields) |
| **T2 Learning** | + feed, Q&A, Session history, notes, subscription (~40 fields) |
| **T3 Personalization** | + digital twin: goals, self-assessment, Reflection (~60 fields) |
| **T4 Creation (IWE)** | + CLAUDE.md, memory/, extensions/, Git commits (100+ fields) |

---

## 2. Where IWE stores data

IWE comes in two forms: a **distribution** (Git + CLI for advanced users) and a **hosted Platform** (one-click setup for beginners). When you outgrow the hosted Platform, you can export your data and take ownership of it.

| What | Where | Who controls it |
|-----|-----|------------------|
| Profile, Sessions, tests, digital twin | Neon PostgreSQL (cloud) | IWE (backend) |
| Template (methodology, Scripts) | Git Repository `IWE` | IWE (updates it through `update.sh`) |
| `memory/`, `extensions/`, `params.yaml` (your context, in your working directory and in Claude Code Memory) | **Your machine + your private GitHub Repository** (Memory Backup goes to `DS-strategy`) | **You** |
| DS-strategy (your strategy) | **Your machine + your private GitHub Repository** | **You** |

> **IWE does not have access to your personal files.** Your `memory/`, `extensions/`, and DS-strategy exist only on your machine and in your private GitHub Repository.

> **A Template fork is not private.** `gh repo fork` creates a public fork: GitHub does not let you make a fork of a public Repository private. The `memory/` and `extensions/` directories inside the `IWE/` clone contain Platform samples, not your context. Do not put personal files in the Template directory or push personal files from it: anyone can see them in a public fork. For details on keeping a private copy of the Template, see [SETUP-GUIDE §1.2b](SETUP-GUIDE.md).

---

## 3. What IWE sends to external Services

| Service | What data IWE sends | When |
|--------|-------------|---------|
| **Anthropic API** (Claude) | Prompt + Profile + question text | On every request |
| **GitHub** | Repository contents | On every push |
| **WakaTime** (optional) | Metadata (project, language, time). **NOT** file contents | Continuously |
| **MCP iwe-knowledge** (Gateway) | Search queries (text). **No** PII | On every search |
| **Method Library** (`method-library`, open.aisystant.com) + OpenAI (semantic search) | IWE sends the method search query to the Method Library server and its semantic search provider (OpenAI). Do not include names or personal information. At the end of a conversation about a Method Library Card, IWE also sends an anonymous outcome to the Method Library server (`record_outcome`: selected answer options and message count, without conversation text or names). The server sees the network address and request time. The Service requires no sign-in and creates no Profile | On every method search. The connection is on by default. Your choice is stored in `.claude/state/method-library.json`. To opt out, run `scripts/method-library-connection.py decline` or set `method_library: false` in `params.yaml` |

Anthropic **does not use API data for training** ([API Terms](https://www.anthropic.com/api-terms)).

---

## 4. Template vs. your files

| | Template (IWE updates it) | Your files (personal) |
|--|---------------------|---------------------|
| What it includes | `setup.sh`, `update.sh`, `scripts/`, `roles/`, `CLAUDE.md §1-8` | `memory/`, `extensions/`, `params.yaml`, `CLAUDE.md §9-10` (in your working directory and Claude Code Memory, not in the Template clone), `seed/` (once at installation), DS-strategy |
| Who writes to it | IWE | You |
| Updates automatically | Yes (`update.sh`) | **Never** |
| Contains your data | No | Yes |
| IWE deletes it when you delete your account | No (it is methodology) | No (these are your files) |

**Personal Manifest exclusions.** `update-manifest.json` lists the files IWE updates. Each time `update.sh` runs an update, it replaces the entire Manifest and discards your edits. To exclude your own files from coverage checks (for example, Scripts you add to a fork), create `update-manifest.local.json` in the same directory:

```json
{ "excluded_paths": ["scripts/my-personal-script.sh", "my-folder/"] }
```

`update.sh` never changes this file. The coverage check (`check-manifest-coverage.py`) and the orphaned-file Detector read it alongside the main Manifest.

---

## 5. Your rights

### View your data
The `/mydata` command in the bot shows all the data IWE collects: your Profile, activity, Progress, and consultations.

### Delete your data
In the bot, enter: `Delete. {Your name}`. This triggers a cascading deletion across all tables.

After deletion:
- IWE removes your Profile, history, notes, and digital twin from the backend.
- You keep `memory/`, `extensions/`, and DS-strategy. You can delete them yourself.
- IWE keeps anonymized aggregates (DAU/MAU).

### Revoke consent
You can do any of the following at any time:
- Delete your data in the bot.
- Delete your local files.
- Disconnect WakaTime and revoke GitHub OAuth access.

---

## 6. Consent

By running `setup.sh`, you confirm that you:

1. Know what data IWE collects.
2. Understand where IWE stores your data and what it sends to third parties.
3. Know how to view (`/mydata`) and delete your data.
4. Understand the Distinction between the Template (which IWE updates) and your files (which are personal).

If you continue using IWE after a policy update, you agree to the new version.

---

## 6.1. Data portability and control

IWE stores all your data in open formats (Git, Markdown, YAML). You can do any of the following at any time:

- **Take everything with you** — use `git clone` to copy your Repositories.
- **Take your digital twin with you** — export it through the bot.
- **Erase your data** — delete it entirely from the backend.
- **Switch AI vendors** — your files do not depend on Anthropic.
- **Build independently** — fork the Template and add your own Scripts and Integrations.

---

## 7. Security

### Recommendations for your machine

- **FileVault** — enable disk Encryption.
- **Firewall** — keep it enabled.
- **Secrets** — store them only in `.env` (which Git ignores) or in a password manager.
- **SIP** — do not disable it.

### Self-hosted alternatives

| SaaS | Self-hosted |
|------|------------|
| WakaTime | [Wakapi](https://github.com/muety/wakapi) |
| GitHub | [Gitea](https://gitea.io/) or [GitLab Self-Managed](https://about.gitlab.com/install/) |

---

> Full policy with technical details: [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md)

