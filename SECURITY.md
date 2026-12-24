# Security Policy

## Supported Versions

IWE follows a rolling release model (`update.sh` pulls the latest version of the Template). We do not maintain separate LTS branches. We fix vulnerabilities in `main` and deliver the fixes to everyone the next time they run `update.sh`.

## How to Report a Vulnerability

Use the private reporting channel: **Security → Report a vulnerability** in this Repository ([GitHub Private Vulnerability Reporting](https://github.com/iwesys/IWE/security/advisories/new)). Do not open a public issue for a vulnerability that does not yet have a Fix.

If the private form is unavailable, email **support@system-school.ru**.

Include your IWE version (`bash update.sh --check`), steps to reproduce the issue, expected and actual behavior, and potential impact. We respond within one week. If we confirm the vulnerability, we coordinate disclosure after we release a Fix.

## Threat Model: Security Trade-offs

IWE is not an isolated Service. It is a set of Scripts and agent instructions that run with your local user permissions. The following points describe design trade-offs, not guarantees.

- **Your machine is the trust boundary.** Claude Code and other agents run with your account permissions. Scripts and Hooks in `.claude/hooks/` and `.claude/scripts/` can run arbitrary shell commands. Treat changes in these directories as code that requires Review (see `CLAUDE.md` §2, item 6, Hooks/Scripts Bypass Gate).
- **Keep secrets local.** IWE does not store or transmit secrets for you. `.env` is in `.gitignore`. Keep keys in a password manager. Secret leaks from your local Environment are outside the scope of this Repository.
- **`update.sh` trusts upstream.** The Template update performs a three-way merge using this Repository. If your Environment has stricter security Requirements, review the commits before running `update.sh` rather than trusting them automatically.
- **The publishing pipeline previously rewrote commit history.** On 2026-07-09, we found and fixed a publishing pipeline bug that caused a force-push to bring unrelated commit history into the public distribution. The pipeline now publishes only the file tree, not the history. This incident shows why we monitor the publishing pipeline separately: it is a separate point of failure, not just a mirror.
- **External LLM calls send Prompt content.** Requests to the Anthropic API and, for the publishing pipeline, to OpenRouter include the Prompt content. See [docs/DATA-POLICY.md](docs/DATA-POLICY.md) §3 for details.

## Dependencies

Use the same channel to report vulnerabilities in dependencies, including Python packages used in CI and GitHub Actions. This Repository does not yet enable `dependabot` or `secret-scanning` (see the open item in the public showcase benchmark).

