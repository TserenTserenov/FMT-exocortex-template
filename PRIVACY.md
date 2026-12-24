# Privacy Policy

> A brief summary for GitHub visitors. For the full policy, including details on storage layers and your rights, see [docs/DATA-POLICY.md](docs/DATA-POLICY.md). For technical details, see [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md).

## What data we collect

The data we collect depends on your usage tier. We collect nothing if you do not have an account. At the highest tier, we collect a full digital twin: your profile, goals, self-assessments, and Git commits. For a breakdown by tier, see [docs/DATA-POLICY.md §1](docs/DATA-POLICY.md#1-what-data-we-collect).

## Where your data goes (opt-in / external services)

| Service | Data sent | When it is sent |
|---|---|---|
| **Anthropic API** (Claude) | Prompt + profile + question text | Required for the agent to work |
| **GitHub** | Contents of your repositories | When you `push`, under your control |
| **WakaTime** | Metadata (project, language, time), but no file contents | Optional; you can turn it off |
| **MCP iwe-knowledge (Gateway)** | Search query text, without PII | Only when you use search |

Anthropic does not use API data to train models ([API Terms](https://www.anthropic.com/api-terms)).

## What stays on your machine

`memory/`, `extensions/`, `params.yaml`, and all context from your DS repositories exist only on your computer and in your private GitHub repositories. This template repository (`IWE`) has no access to them. Your fork of the template on GitHub is public. Do not put personal files in the fork directory or push them to the fork. For details, see [docs/SETUP-GUIDE.md §1.2b](docs/SETUP-GUIDE.md).

## Your rights

- **View your data** — use the `/mydata` command in the bot.
- **Delete your data** — enter `Delete. {Your name}` in the bot. Deletion cascades across all server tables. Your local files and private repository remain under your control.
- **Export your data** — use `git clone` at any time. Your data is stored in open formats (Git, Markdown, YAML).
- **Withdraw consent** — turn off WakaTime, revoke GitHub OAuth access, and delete local files.

## Questions

For privacy questions, contact **support@system-school.ru**. For vulnerabilities, see [SECURITY.md](SECURITY.md).

