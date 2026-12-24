# Privacy Policy

> This summary is for GitHub visitors. See [docs/DATA-POLICY.md](docs/DATA-POLICY.md) for the full policy, including storage layers and your rights, and [DP.D.035](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/01-domain-contract/DP.D.035-data-policy.md) for technical details.

## What data is collected

The data collected depends on your tier. The platform collects nothing if you do not have an account. At the highest tier, it collects data for a full Digital Twin: your Profile, goals, self-assessment, and Git commits. See [docs/DATA-POLICY.md §1](docs/DATA-POLICY.md#1-what-data-is-collected) for a breakdown by tier.

## Where your data goes (opt-in / external services)

| Service | What is sent | When it is sent |
|---|---|---|
| **Anthropic API** (Claude) | Prompt + Profile + question text | Required for the agent to work |
| **GitHub** | Contents of your Repositories | Only when you run `push`; you control what you push |
| **WakaTime** | Metadata (project, language, time), without file contents | Optional; you can turn it off |
| **MCP iwe-knowledge (Gateway)** | Search query text, without personally identifiable information (PII) | Only when you use search |
| **Method Library** (`method-library`, open.aisystant.com) and its semantic search provider (OpenAI) | The Method search query describes what you are having trouble with. At the end of a conversation about a Method Library Card, the service receives an anonymous summary (`record_outcome`): selected answers and message count, without conversation text or names. The server sees your network address and the request time. Do not send names or personal details. | Enabled by default; used only when you search for a Method. To opt out, run `scripts/method-library-connection.py decline` or set `method_library: false` in `params.yaml`. |

Anthropic does not use API data to train its models ([API Terms](https://www.anthropic.com/api-terms)).

## What stays on your machine or in your private GitHub Repository

`memory/`, `extensions/`, `params.yaml`, and all context from your DS Repositories stay on your computer and in your private GitHub Repository. The Template Repository (`IWE`) has no access to them. Your GitHub fork of the Template is public. Do not put personal files in the fork directory or push them to the fork. See [docs/SETUP-GUIDE.md §1.2b](docs/SETUP-GUIDE.md) for details.

## Your rights

- **View** — Run `/mydata` in the bot.
- **Delete** — Send `Delete. {Your name}` to the bot. Deletion cascades across all server tables. Local files and your private Repository remain under your control.
- **Export** — Run `git clone` at any time. The data uses open formats (Git, Markdown, YAML).
- **Withdraw consent** — Turn off WakaTime, revoke GitHub OAuth access, and delete local files.

## Questions

For privacy questions, contact **support@system-school.ru**. For vulnerabilities, see [SECURITY.md](SECURITY.md).

