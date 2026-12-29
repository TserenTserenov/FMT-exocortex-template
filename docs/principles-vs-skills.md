# Why skills are not enough: principles and the generative hierarchy

> **Source of truth:** [PD.FORM.047](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/02-domain-entities/formalizations/PD.FORM.047-generative-principles-hierarchy.md)
> **Hierarchy of principles:** [ZP/hierarchy.md](https://github.com/TserenTserenov/ZP/blob/main/hierarchy.md)

---

## Main idea

Skills are necessary for mastery, but they are **not enough**. They sit at the bottom of a four-level hierarchy of principles. Principles **generate** skills; skills do not replace principles.

## Four levels

| Level | What it contains | Why an agent needs it | Without it |
|-------|------------------|-----------------------|------------|
| **Level 0: ZP** | Zeroth principles (transdisciplines) | Ability to make sense of ANY new domain | Every change of domain means starting from scratch |
| **Level 1: FPF** | First principles (a framework for correctness) | Precise language: Role ≠ Method ≠ Work ≠ Capability | Everything gets called a "process", which causes confusion |
| **Level 2: Pack** | Second principles (domain knowledge) | A source of truth for distinctions, methods, and failure modes | Knowledge stays informal, and every project starts from scratch |
| **Level 3: DS** | Skills, programs, and tools | A way to carry out specific tasks | No way to act |

**Fallback chain:** DS → Pack → SPF → FPF → ZP. If the DS level does not tell you what to do, move up to the pack. If the pack does not help, keep moving up the chain until you reach ZP.

## Four arguments: why skills are not enough

### 1. A skill is procedural, not strategic

A skill is a sequence of operations you perform automatically. It answers **"How do I carry out THIS procedure?"** To answer **"WHICH procedure should I choose?"**, you need knowledge that comes from principles.

An analogy from machine learning (MIM.D.007): a principle is like the architecture's inductive bias, and a skill is like the trained weights. Without the right bias, no amount of data helps.

### 2. Skills do not transfer between domains

A programmer's skill is useless in surgery. An accountant's skill is useless in design. Skills specific to a discipline depend on context.

Zeroth principles (ZP) and transdisciplines transfer across domains by definition: ontology, logic, and systems thinking apply everywhere. Someone who masters transdisciplines can learn a new domain in weeks rather than years.

### 3. A "bucket of skills" ≠ an integrated capability

A team whose members can each do A, B, and C separately is not the same as a team that has mastered an integrated A+B+C workflow. If you look only at individual skills, you miss the value that comes from combining them.

Mastery = skills + coordination + judgment + method selection. The last three are forms of knowledge, not skills.

### 4. Skills do not generate new skills

Principles are generative: you can derive new methods from them for new situations. Skills let you carry out known procedures: they work only in situations you train for.

When technology changes and AI takes over functions or new professions emerge, an agent who understands principles creates new roles. An agent who has only skills looks for retraining courses.

## Generative chain

```
ZP (think)    →  FPF (describe)  →  Pack (know)      →  DS (do)
     ↓                 ↓                  ↓                  ↓
 Transfer         Correct            Domain language    Skills
 across           descriptions      and methods        and programs
 domains
```

Each level **generates** the next. Without the higher levels, the lower levels either do not emerge or develop slowly and remain fragile.

## What this means for IWE users

IWE follows this hierarchy:

| IWE component | Level of principles |
|---------------|---------------------|
| Methodology (FPF/SPF, protocols) | Levels 0–1 |
| Exocortex (CLAUDE.md, memory/) | Levels 1–2 |
| AI roles (Strategist, Extractor) | Levels 2–3 |
| Workspace (DS-strategy/) | Level 3 |
| Tools (Git, MCP, bot) | Level 3 |

As an IWE user, you get more than tools (Level 3). You also get **methodology** (Levels 0–1) and **domain knowledge** (Level 2). These help you develop new skills and adapt to change.

## How this maps to development formats (Community of Engineer-Managers)

| Level | What you learn | Format |
|-------|----------------|--------|
| ZP/FPF | Principles | Seminar (introduction) → practicum (make the practice automatic) |
| Pack | Domain knowledge | Seminar + practicum |
| DS | Skills | Practicum → residency (produce a result in real work) |

## Further reading

- [ZP/hierarchy.md](https://github.com/TserenTserenov/ZP/blob/main/hierarchy.md) — structure of the hierarchy of principles
- [PD.FORM.047](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/02-domain-entities/formalizations/PD.FORM.047-generative-principles-hierarchy.md) — full formalization (source of truth)
- [PD.D.014](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/01-domain-contract/01B-distinctions.md) — the distinction between knowledge and skill
- [PD.FORM.019](https://github.com/MimEcoSys/PACK-personal/blob/main/pack/personal-development/02-domain-entities/formalizations/PD.FORM.019-intelligence-stack.md) — Intelligence Stack (16 transdisciplines)
- [LEARNING-PATH.md](./LEARNING-PATH.md) — IWE learning path

---

*Last updated: 24 February 2026*

