# Developer Proposal Process

> For T4+ IWE developers (in-house Platform developers) who have an idea for improving the Platform. The link from [developer-guide.md](developer-guide.md) leads to a separate route, not a station in the standard six-station pipeline.

## Scope — how this differs from connecting to Services

This document covers how to propose and accept **ideas** for improving IWE. It applies to the Template and Platform Repositories and does not cover production secrets.

Connecting to **Platform Services** with live access (production tokens, databases, or production Environments) follows a separate route. The Service owner grants the minimum access and accepts the result under their own procedure. If an idea extends beyond the IWE Repositories and involves secrets or production access, follow the Service owner's procedure instead.

## Step 1 — Propose an idea

The developer opens a new issue in the Repository and selects the [`Developer Proposal`](../../.github/ISSUE_TEMPLATE/developer_proposal.md) Template from the list. The Template contains the following fields:

1. **Artifact** — what you propose, in one sentence.
2. **Why** — what Problem or Dissatisfaction the proposal addresses.
3. **Materials** — which Packs, Repositories, or permissions you expect to need. You can say "I do not know." The pilot clarifies this during approval.
4. **Assessment** — a rough estimate of the amount of work.
5. **Completion criterion** — how to tell whether the work is done: a test, an example of the result, or a manual check.

The fifth field is mandatory, even if the wording is preliminary. Without it, the pilot cannot quickly judge whether to accept the result.

## Step 2 — Approval and materials

The pilot always makes the final decision personally. An idea competes with the pilot's other priorities and uses their working materials, so the process does not fully automate this decision. The pilot approves, rejects, or asks for clarification.

If the pilot approves the idea, they grant read-only access to the required materials:

- **Packs** — use the same mechanism that `/pack-subscribe` uses for external subscribers (clone with read-only access, note the Pack in CLAUDE.md, and include it in the search scope), but **not the same access channel**. External subscribers do not receive access to internal Platform Packs (`PACK-digital-platform`, `PACK-verification`, `PACK-autonomous-agents`, `PACK-agent-rules`). IWE developers need these Packs to work on the code. The pilot can grant T4+ developers access at no charge when approving an idea. The paid subscription model (see the Work Product on Pack subscriptions) is for external content consumers, not the internal team.
- **Repositories** — grant read access to the target Repository if the developer does not already have it.

## Step 3 — Work

The developer works to meet the completion criterion in the issue. If the work reveals a discrepancy between the original plan and what is actually happening, tell the pilot rather than fixing it silently. The same Drift Reporting rule applies to agents.

## Step 4 — Acceptance

The developer submits the completed work as a Pull Request. The pilot reviews it against the completion criterion in the original issue, then merges it or returns it with feedback.

## External developer or candidate

Steps 1–4 above apply to in-house T4+ developers. The same route also works for someone outside the team: an external developer or a candidate. This person is not an external subscriber under the paid model in WP-532. As Step 2 explains, those subscribers do not receive access to internal Platform Packs. This is a separate channel: a one-time access grant for one specific approved idea, not a content subscription.

**How this differs from Step 2 for T4+:** The pilot grants access only to the Packs and Repositories listed in the issue, not to all materials that might be useful. The list covers only what the idea requires.

**Requirements before granting access** (the pilot records these during approval in Step 2):

- The pilot personally approves disclosure of each Pack and remains responsible for revoking Repository access afterward.
- The pilot verifies the external participant's identity using their real name and a communication channel they have used before. Anonymous participants do not qualify.
- The participant agrees not to share materials with third parties or use them outside the work on the approved idea.
- Access lasts only for the duration of the work on the idea in the issue. It is not open-ended.
- For each Pack, the pilot decides whether to grant access to the full Pack or provide only a sanitized excerpt. There is no default.

**Important note on revocation:** Revoking Repository permissions cuts off access to future changes. It does not remove a read-only copy already on the participant's disk. This is a limitation of read-only access itself, not a gap in this process. Beyond revocation itself, the only safeguard is the participant's agreement not to share the materials or use them outside the approved work.

**Open question:** Does this access require a separate legal document, such as an NDA? No policy exists yet. The pilot decides when the first real case arises. This process neither replaces that decision nor assumes a document is required.

**Letter to the participant:** Use the access message Template in [`external-developer-letter.md`](external-developer-letter.md).

## When this becomes a separate Work Product

This route is a lightweight process for individual proposals, not a permanent queue management System. Move it into a separate Work Product when any of these conditions applies:

- Delegation becomes recurring rather than limited to one-off proposals.
- The proposal queue or access grants need a dedicated owner.
- The WP Gate itself needs to change.

Until then, the route remains part of the developer guide rather than a separate System.

## What to clarify as the process is tested

The process has yet to run through its first real case. These details remain open:

- How to check whether a proposed idea overlaps with one of the pilot's open Work Products.
- How long the pilot has to respond to a proposal.

## Source

This route comes from a peer Session with Codex (DP.SC.154): consensus in three turns with no escalation.

