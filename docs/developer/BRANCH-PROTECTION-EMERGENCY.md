# Removing and Restoring `main` Branch Protection (Emergency Procedure)

> WP-529 F21. Write this down in advance, with a clear head — not during the emergency itself.
> Toggling the normal mode (`required_approving_review_count`/
> `require_code_owner_reviews`) is handled by a separate script:
> `setup/wp529-f21-toggle-required-review.sh` — see its `--help` comment at the
> top of the file. This document covers only the case where protection itself
> blocks the required action (for example, an emergency rollback that
> `enforce_admins` prevents) and the normal toggle is not sufficient.

## Why This Is a Separate Procedure, Not Part of the Script

The GitHub API cannot selectively "temporarily disable one protection rule and
re-enable it." `DELETE .../protection` removes the entire protection profile:
along with the review requirement, it also removes mandatory status checks
(`release-receipt`, `changelog-entry`), the force-push ban, the branch-deletion
ban, and everything else. Protection can be restored via `PUT`, but only if you
know in advance *exactly what* to restore — after `DELETE`, those settings are
stored nowhere, and there is no way to read them back from GitHub.

## Current Baseline Profile (recorded 22.10.2026)

```json
{
  "required_status_checks": {
    "strict": false,
    "contexts": ["release-receipt", "changelog-entry"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "dismiss_stale_reviews": true,
    "require_code_owner_reviews": false,
    "require_last_push_approval": false,
    "required_approving_review_count": 0
  },
  "restrictions": null,
  "required_linear_history": false,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "block_creations": false,
  "required_conversation_resolution": false,
  "lock_branch": false,
  "allow_fork_syncing": false
}
```

**This is the live current configuration, not a sample.** If the protection
profile changes through normal operations (for example,
`setup/wp529-f21-toggle-required-review.sh on --apply` enables mandatory
review) — update this block in the same commit that changes the protection.
Otherwise, the procedure below will restore an outdated profile.
Before any planned protection change, verify that the block above matches
`gh api repos/iwesys/IWE/branches/main/protection`.
A discrepancy means someone changed the protection directly via the UI or API,
bypassing this document.

## Procedure

**1. Remove protection:**
```bash
gh api -X DELETE repos/iwesys/IWE/branches/main/protection
```

**2. Perform the single action for which protection was removed.**
Do not use the open window for anything else — proceed to step 3 immediately after.

**3. Restore protection** — copy the JSON block from "Current Baseline Profile"
above into a file and apply it:
```bash
cat > /tmp/branch-protection-restore.json <<'EOF'
{
  "required_status_checks": {
    "strict": false,
    "contexts": ["release-receipt", "changelog-entry"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "dismiss_stale_reviews": true,
    "require_code_owner_reviews": false,
    "require_last_push_approval": false,
    "required_approving_review_count": 0
  },
  "restrictions": null,
  "required_linear_history": false,
  "allow_force_pushes": false,
  "allow_deletions": false,
  "block_creations": false,
  "required_conversation_resolution": false,
  "lock_branch": false,
  "allow_fork_syncing": false
}
EOF
gh api -X PUT repos/iwesys/IWE/branches/main/protection \
  --input /tmp/branch-protection-restore.json
rm -f /tmp/branch-protection-restore.json
```

**4. Verify that exactly this profile was restored:**
```bash
gh api repos/iwesys/IWE/branches/main/protection | python3 -m json.tool
```
Compare with the "Current Baseline Profile" block line by line — do not skim.

## What This Deliberately Does Not Solve

**Identity deadlock of parallel peer sessions (F21, open).** If
`required_approving_review_count` is ever enabled (`on --apply`) and two
peer sessions are simultaneously waiting for each other's approval on their
PRs — neither can proceed. Either both wait, or neither has the right to
approve its own PR under the same GitHub account, if both sessions push
from the same `gh auth` identity. This document addresses only "remove/restore
the full protection profile" and not this specific deadlock — it remains an
open item in F21 pending a separate review.

**`enforce_admins: true` in the current profile.** This means that even the
repository owner cannot bypass protection through the UI without explicitly
removing it via this procedure. This is intentional (otherwise the protection
does not protect against anything), but it also means that step 1 above is
the only path even for the owner when normal protection has itself blocked the
required action.

