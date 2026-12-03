# 10. Growth and Development

> Path to studying IWE, chapter 10 of 11. [Table of Contents](../LEARNING-PATH.md)

## 10.1. Creating Your Own Pack

**When to create one:**
- You work regularly in one domain
- Retaining knowledge between sessions matters
- You want Claude to know the terms and patterns of your domain

**How to create one:** type `/pack-new` in Claude Code (or "I want to create a pack", "new pack").

The Skill walks you through 5 steps:
1. Verifies / clones FPF and SPF (if not present)
2. Defines the domain through 3 questions (SPF §01)
3. Proposes 2–3 name options → you choose
4. Creates the `PACK-{slug}/` scaffold structure and starter files
5. Shows the Phase F1–F6 content roadmap

**Roadmap after creation:**

| Phase | What to do | Time |
|-------|-----------|------|
| F1. Distinctions | 7–10 domain distinctions (SPF §03) | 1–2 h |
| F2. Entities | Roles, Work Products, methods — enumeration (SPF §04) | 1–2 h |
| F3. Methods | Describe key methods (SPF §07) | 2–4 h |
| F4. Work Products | Artifacts + Definition of Done (SPF §07) | 1–2 h |
| F5. Failure modes | 5–10 typical errors (SPF §08) | 1 h |
| F6. SoTA | Sources, knowledge version (SPF §09) | 1–2 h |

Tool for adding content: `/ke` — captures knowledge into the Pack during work.

## 10.2. New Agents and Tools

Before adding anything, run the IntegrationGate (§ 8.4). After the decision:

| Component | Type | Description location | Implementation location |
|-----------|------|---------------------|------------------------|
| Extractor | Agent (Grade 2) | DP.ROLE.001 R2 | DS-ai-systems/extractor/ |
| Synchronizer | Agent + Tool | DP.ROLE.001 R8 | DS-ai-systems/synchronizer/ |

**Principle:** Minimal complexity at the start. One Strategist is sufficient for the first months. Add the Extractor when the Pack reaches 10+ entities. Add the Synchronizer when you have 3+ repositories.

## 10.3. MAPSTRATEGIC.md: Strategy for Each System

When you create a new repository, add `MAPSTRATEGIC.md`:

```markdown
# MAPSTRATEGIC: {System Name}

## Current Phase
{Description: what tasks are being solved now}

## Next Phase
{Where the system is heading}

## Horizon
{Long-term vision}
```

The Strategist reads all MAPSTRATEGIC files during Session-Prep and aggregates them into `Strategy.md`.

## 10.4. How to Develop Your IWE Independently

**Principle:** Start with the minimum; add complexity as you grow.

```
Day 1:        setup.sh → FMT (fork) + DS-strategy          ← start
Week 1:       Daily work with Claude Code + Strategist      ← habit
Weeks 2–4:    First PACK-{domain}                          ← knowledge formalization
Months 2–3:   DS-{projects} (code, content)                ← creation
As you grow:  Extractor, Synchronizer, own Formats         ← scaling
```

**Recommendations:**
- **Do not clone** all repositories at once — start with FMT + DS-strategy
- **Do not create a Pack** until you have defined your domain and accumulated captures
- **Do not add agents** until you manage without them (IntegrationGate, § 8.4)
- **Clone SPF** only when you are ready to create a Pack (read-only reference)

---

← [9. Platform: bot and tiers](09-platform.md) · [Table of Contents](../LEARNING-PATH.md) · [11. Quick Reference](11-quick-reference.md) →

