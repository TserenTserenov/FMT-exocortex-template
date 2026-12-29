# IWE for Beginners: An Operating System for Intellectual Work

> **Where to start:** Ready to get going? See [QUICK-START.md](../QUICK-START.md) (15 minutes). Using a browser (claude.ai) without VS Code? See [BROWSER-CI-TEMPLATE.md](../BROWSER-CI-TEMPLATE.md). This document explains what IWE is and why you need it.

> **Who this is for:** Anyone who is new to IWE and does not know what GitHub, VS Code, or the command line is. That is fine. You are in the right place.
>
> **What you get:** You learn what IWE is, how it fits together, why it helps, and how to get started without knowing how to program.

---

## 1. The problem is real

Does this sound familiar?

**Knowledge gets lost.** You read a book, listen to a lecture, and take notes. A month later, you cannot find the idea you are looking for. Or you find it but cannot remember the context. Your notes are in Notion, in a notebook, on your phone, and on a napkin. They are everywhere except where you need them.

**Plans do not hold up.** You make a plan for the week, and by Wednesday it is out of date. New tasks crowd out old ones. You have no way to set priorities or review progress. You just feel like you are always behind.

**AI is not much help.** You tried ChatGPT or Claude and got polished but generic answers. Every conversation starts from scratch. The AI knows nothing about your projects, your goals, or what you have already tried.

---

## 2. How IWE helps

IWE stands for **Intellectual Work Environment**. It is an operating system for intellectual work. Ubuntu is not just a set of programs. It is a distribution with a kernel, packages, configuration, and a community. In the same way, IWE combines a methodology, a ready-to-use environment, and ongoing support.

### Four components of IWE

```
IWE — an operating system for intellectual work

  Thinking core   — what you think with (theories, principles, distinctions)
  Work culture    — how you work (protocols, skills, formats)
  Mastery model   — how you develop (from Learner to Educator)
  Community       — where you connect (a community of creators)
```

**Important:** IWE is a tool. Theories such as systems thinking, management, and engineering underpin it. So does a work culture with 14 elements: protocols, skills, and formats. Without the theories, the tool is just an AI-powered notebook. With them, it becomes an exobody for thinking.

### How the components address the problems

| Problem | IWE component | How it works |
|----------|--------------|-------------|
| Knowledge gets lost | **Thinking core** (exocortex + Pack) | Each piece of knowledge has a place. AI helps extract and structure it. GitHub stores the change history. |
| Plans do not hold up | **Work culture** (ORZ rituals + Claude Code) | In the morning, IWE prepares your DayPlan automatically. In the evening, you record your results. Each week, you review progress. AI reminds you about unfinished work. |
| AI is not much help | **Thinking core + work culture** | The AI reads YOUR files, knows YOUR goals, and remembers YOUR history. It is a personal AI assistant, not a generic chatbot. |
| I do not know what to learn next | **Mastery model** | You have a clear path from beginner to expert. Each mastery level has specific skills and results. |
| I face problems on my own | **Community** | Creators share experience, review one another's work, and offer support. |

> More on each scenario: [Day Planning](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.001-daily-planning.md) | [Week Planning and Review](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.002-weekly-planning.md) | [Learning and Development](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.003-learning-and-development.md) | [Knowledge Capture](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.004-knowledge-capture.md)

---

## 3. Your path from first steps to a working IWE

```mermaid
graph LR
    S1["Step 1\nSee why it matters\n(you are here)"]
    S2["Step 2\nInstall the\ntools"]
    S3["Step 3\nFirst\nsession"]
    S4["Step 4\nDaily\npractice"]
    S5["Step 5\nSystems\nthinking"]

    S1 -->|"15 min"| S2
    S2 -->|"20 min\n(AI helps)"| S3
    S3 -->|"30 min"| S4
    S4 -->|"1–2 weeks"| S5

    style S1 fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
    style S2 fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style S3 fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style S4 fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
    style S5 fill:#fce4ec,stroke:#e53935,stroke-width:2px
```

### Step 1. See why it matters (you are here)

By reading this document, you take the first step. You see that your current way of managing information does not scale. That is an important realization.

### Step 2. Install the tools (~20 minutes)

You **do not need** to know how to program. Installing IWE takes three actions:

1. Install Claude Code (free to install).
2. Create a GitHub account (free).
3. Run one command to set up everything else.

> **AI can help.** If you already have Claude Code installed, ask it: “Help me install IWE.” It guides you through each step.
>
> Detailed instructions: [SETUP-GUIDE.md](../SETUP-GUIDE.md)

**What you need at minimum:**
- A computer (Mac, Linux, or Windows with WSL)
- A paid Claude plan (Pro or higher), which Anthropic requires for Claude Code
- A GitHub account (free)

### Step 3. Run your first strategy session (~30 minutes)

After installation, start Claude Code and run your first session:
- If you already have projects and notes, the AI labels them first and checks its understanding with you.
- Fill in a strategy document: who you are, what matters to you, and where you are headed.
- Define 3–5 work products for the coming week.
- The AI organizes them into a plan.

This is not an abstract exercise. You get a plan you can use right away.

> More details: [SETUP-GUIDE.md, phase 2](../SETUP-GUIDE.md)

### Step 4. Build a daily practice (1–2 weeks)

Follow the same rhythm each day:
- **Morning:** “Open the day” → Claude shows your DayPlan, upcoming events, and where you left off.
- **Work:** Do your work and record what you learn at work milestones.
- **Evening:** “Close the day” → Claude records your results and updates your plans.

After a week, you can see the difference: nothing gets lost, and everything has a place.

> More details: [Learning path, chapter 5 — Daily Work](../learning-path/05-daily-work.md)

### Step 5. Learn systems thinking (when you are ready)

After 1–2 weeks of practice, you start to see that IWE is more than a set of tools. It rests on a set of principles. Learning those principles is the next step. See [section 6](#6-iwe-map-what-is-inside).

> Wondering what happens to your settings when IWE updates? [The Three Layers of IWE](architecture-layers.md) explains what updates automatically and what stays yours.

---

## 4. Do not let the tools put you off

### “I am not a programmer”

You do not need to be one. IWE is an operating system for intellectual work, not for programming. You write texts, plans, and notes. GitHub is just a reliable place to store them. You do not write code.

### “GitHub, CLI, and the terminal sound intimidating”

Only the first time. Here is what you need to know:
- **GitHub** stores your files and tracks changes, much like Google Drive.
- **The terminal** is a window where you type commands. Claude Code tells you what to type.
- **The command-line interface (CLI)** lets you use text instead of buttons to interact with your computer.

After setup, you mostly interact with Claude Code in plain language.

### “This system is too complicated”

You do not need to learn all of IWE at once. It is a modular operating system. The **IWE adoption path** lets you add components to your environment as you need them:

| Phase | What you add | What you get |
|------|----------------|---------------|
| **Phase 1 — Start** | Claude Code + exocortex | A personal AI assistant that remembers you |
| **Phase 2 — Rituals** | + ORZ + DayPlan | A structured way to work without losing context |
| **Phase 3 — Knowledge base** | + Pack + bot | A knowledge base with mobile access |
| **Phase 4 — Automation** | + roles + agents | AI agents that work independently |

> **Phases describe what you set up in your environment**, not your mastery level or access tier. Steps 1–4 above describe the order in which you first try IWE. For Platform Tiers (T0→T4), see [DP.ARCH.002] and [LEARNING-PATH.md, §9](../LEARNING-PATH.md). For your development stage (cp profile), see FORM.089.

### “Does AI do everything for me?”

No. That is by design. IWE is **an exobody, not a prosthesis**.

- **A prosthesis** replaces an ability. You stop thinking because AI thinks for you.
- **An exobody** extends an ability. It is a partner that runs on a laptop, a phone, or a robot. You think better because AI handles routine work: it reminds you, organizes information, and finds connections.

Your thinking is your most important resource. AI frees you from spending it on finding a file or reconstructing context.

> More details: [Principles vs. Skills](../principles-vs-skills.md)

---

## 5. A closer look at the four components

### Thinking core — what you think with

IWE draws on specific **theories**: systems thinking, management, enterprise engineering, and methodology. IWE organizes these theories into a hierarchy of principles (ZP → FPF → Pack → DS) and builds them into the AI assistant's rules. See [section 7](#7-theories-and-work-culture--the-foundation-of-iwe) for more.

**The exocortex** is your second memory. It is a set of files that the AI assistant (Claude Code) reads and updates. When you start working, it knows where you left off yesterday. When you finish, it records what you learned. You keep your context between sessions.

**A Pack** is a knowledge base for a domain. If you study marketing, for example, you put your summaries, rules, and distinctions in a Pack. It is not a folder of bookmarks. It is a structured library where each piece of knowledge has a place.

### Work culture — how you work

Work culture is not an abstract value. It has **14 concrete elements** in three groups:

| Type | What it is | Examples |
|-----|---------|---------|
| **Protocols** | Formal sequences you follow step by step | ORZ, Architecture Gate, Day Open/Close |
| **Skills** | Abilities you develop and apply as needed | Capture, Self-correction, distinctions |
| **Formats** | Standards for presenting results | Pack structure, WP-context, Collapsible sections |

**ORZ rituals** (Opening → Work → Closing) are the main protocol. The same simple pattern works at every scale. At the start of the day, use Opening (what am I doing today?). During Work, capture knowledge at work milestones. At Closing, review what you did and decide what comes next.

### Mastery model — how you develop

You follow a clear path from beginner to expert. Each mastery level has specific skills and results. You know where you are and what to learn next.

### Community — where you connect

Creators share experience, review one another's work, and offer support. It is more than a Q&A forum. It is where people develop a shared work culture and sense of purpose.

### You + Claude Code = a pair

**You** are at the center of IWE. You think, make decisions, and set the direction. Claude Code is your peer partner. It extends what you can do, organizes information, and handles routine work. You always make the decisions.

### Tools (how you access IWE)

The tools are not IWE itself. They **give you access** to its four components:

**Claude Code** is an AI assistant that runs in the terminal. It does more than answer questions. It reads your files, helps you plan, and reminds you about unfinished work. It is your peer partner, not a search engine.

**GitHub** provides cloud storage and keeps a complete change history. You can return to any version of any file.

**VS Code** is a free editor. You do not need it at first because Claude Code runs in the terminal. It becomes useful when you want to browse files yourself.

**The platform bot** is an assistant in Telegram. It answers questions based on your knowledge base and reminds you about tasks. You can stay connected to IWE without opening your computer.

Read more about the theories in the [next sections](#6-iwe-map-what-is-inside).

---

## 6. IWE map: what is inside

Now that you know what each component does, here is how they fit together:

```mermaid
graph TB
    subgraph core["Thinking core"]
        direction LR
        ZP["Theories\n(ZP → FPF)"]
        EXO["Exocortex\n(second memory)"]
        PACK["Pack\n(domain knowledge)"]
        ZP --> EXO
        ZP --> PACK
    end

    subgraph culture["Work culture"]
        direction LR
        PROTOCOLS["Protocols\n(ORZ, Architecture Gate)"]
        SKILLS["Skills\n(Capture, Self-correction)"]
        FORMATS["Formats\n(Pack, WP-context)"]
    end

    subgraph mastery["Mastery model"]
        M1["Learner"] --> M2["Intellectual"] --> M3["Professional"] --> M4["Researcher"] --> M5["Educator"]
    end

    subgraph community["Community"]
        COMM["Creator community:\nsharing, review, support"]
    end

    subgraph pair["Pair: Human + AI"]
        direction LR
        USER["YOU\n(make decisions)"]
        AI["Claude Code\n(extends your abilities, handles routine work)"]
        USER <-->|"collaboration"| AI
    end

    core -->|"what you think with"| pair
    culture -->|"how you work"| pair
    mastery -->|"how you develop"| pair
    community -->|"where you connect"| pair

    style core fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style culture fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style mastery fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style community fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
    style pair fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
```

**Four components, with you at the center:**

| Component | What it is | Simple analogy |
|-----------|---------|-----------------|
| **Thinking core** | Theories + exocortex + Pack. The foundation for everything else. | Operating system (Linux kernel) |
| **Work culture** | Protocols, skills, and formats: 14 elements | Standard utilities (ls, grep, git) |
| **Mastery model** | A path from beginner to expert | Package system (apt install) |
| **Community** | Creators who share experience, review work, and offer support | Forum + repositories (GitHub community) |

> **Tools** (Claude Code, VS Code, GitHub, and the bot) give you access to the components. They are like the hardware an operating system runs on.

---

## 7. Theories and work culture — the foundation of IWE

You can install every tool, set up the rituals, and start making plans without getting the most out of IWE. Why?

Because **IWE is a tool that depends on theories and a work culture**. Without them, it is just an AI-powered notebook.

### Theories: where the principles come from

IWE draws on theories that the Community of Engineer-Managers teaches in its courses:
- **Systems thinking** — see the whole, not just the parts.
- **Methodology** — make distinctions, describe methods, and define work products.
- **Enterprise engineering** — understand how organizations and projects are structured.
- **Management** — manage, lead, and use Strategizing.

IWE organizes these theories into a hierarchy of principles:

```mermaid
graph TD
    ZP["<b>Zero Principles (ZP)</b><br/>Basic rules for thinking<br/><i>IWE provides these</i>"]
    FPF["<b>First Principles (FPF)</b><br/>Framework for correctness<br/><i>IWE provides these</i>"]
    PACK["<b>Second Principles (Pack)</b><br/>Your domain knowledge<br/><i>You create these</i>"]
    DS["<b>Third Principles (DS)</b><br/>Implementations derived from the Pack<br/><i>You and AI create these</i>"]

    ZP -->|"shape"| FPF
    FPF -->|"guide"| PACK
    PACK -->|"define"| DS

    USER["<b>You</b><br/>Study the theories →<br/>develop systems thinking"]
    AI["<b>AI assistant</b><br/>Uses the theories<br/>in its rules"]

    ZP -.->|"you study these"| USER
    FPF -.->|"you study these"| USER
    ZP -.->|"built into the rules"| AI
    FPF -.->|"built into the rules"| AI
    USER -->|"create"| PACK
    PACK -->|"adds knowledge to"| AI
    AI -->|"helps structure"| PACK

    style ZP fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style FPF fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style PACK fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style DS fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style USER fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
    style AI fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
```

| Level | Who creates it | Who uses it | Example |
|---------|-------------|---------------|--------|
| **Zero Principles (ZP)** | IWE | You + AI | Basic rules for thinking |
| **First Principles (FPF)** | IWE | You + AI | Framework for correctness, distinctions |
| **Second Principles (Pack)** | You | You + AI | Your knowledge of marketing, management, and engineering |
| **Third Principles (DS)** | You + AI | You + AI | Specific plans, code, and processes |

### Work culture: 14 elements

Work culture is the second component of IWE. It is not about “motivation” or “habits.” It is **a set of methods you can design**, divided into three groups:

| Type | What it is | Examples | How you learn it |
|-----|---------|---------|-----------------|
| **Protocols** | Formal steps you follow | ORZ, Architecture Gate, Day Open/Close | Follow the instructions until the steps become automatic. |
| **Skills** | Abilities you develop and apply as needed | Capture, Self-correction, distinctions | Practice → feedback → mastery |
| **Formats** | Standards you follow to present results | Pack structure, WP-context | Use the template until the format feels familiar. |

Work culture is what you pay for. You can copy the tool and read the theories. But the only way to develop a work culture is to practice.

### What systems thinking means in plain language

Systems thinking is the **result** of studying the theories and applying the work culture. It means seeing the **whole**, not just its parts:

- You plan your week. Without systems thinking, you get a task list. With it, you see which tasks connect, which ones block others, and which matter most to your strategy.
- You read a book. Without systems thinking, you collect quotes. With it, you identify distinctions and principles that you can apply in other contexts.
- You use AI. Without systems thinking, you ask whatever comes to mind. With it, you make precise requests because you understand how your work fits together.

### Why these concepts help you get more out of IWE

IWE uses specific concepts from these theories:

| Concept | Theory | Where it appears in IWE | What it means |
|-----------|----------------|-----------|----------------|
| **Distinctions** | Methodology | Pack, exocortex | State exactly how one thing differs from another. |
| **Method descriptions** | Methodology | ORZ rituals | Understand how to do something, not just what to do. |
| **Work products** | Systems engineering | Planning, review | Focus on results, not activities. |
| **Roles** | Management | Strategist, Extractor | Clarify who does what, including the AI. |

You can start using IWE **without** a deep understanding of these concepts. To get the most out of it, take time to learn them. The more you learn and add to your Pack, the more your AI peer partner can help.

### How to start learning

1. **First week:** Just use IWE. Get comfortable with the ORZ rituals. Leave the theory for later.
2. **Second week:** Read [Principles vs. Skills](../principles-vs-skills.md), a 10-minute introduction to the philosophy of IWE.
3. **After that:** Read [Learning path, chapter 3 — Thinking Foundations](../learning-path/03-thinking-foundation.md) at your own pace. The platform's Telegram bot can answer questions.

> Recommended courses: The Community of Engineer-Managers teaches the theories behind IWE. Start with “Systemic Self-Development,” “Systems Thinking,” and “Methodology.”

---

## Links and resources

### Start now

| Resource | What it is | Link |
|--------|---------|--------|
| Step-by-step setup | 7 phases from scratch to a working IWE | [SETUP-GUIDE.md](../SETUP-GUIDE.md) |
| Learning path | Complete learning program (11 chapters) | [LEARNING-PATH.md](../LEARNING-PATH.md) |
| Quick reference | FAQ + 4-day plan | [Learning path, chapter 11](../learning-path/11-quick-reference.md) |

### Learn more

| Resource | What it is | Link |
|--------|---------|--------|
| What IWE is | Main definition, architecture, and perimeters | [DP.IWE.001](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.IWE.001-intelligent-working-environment.md) |
| IWE Template & Setup | Components, roles, and FAQ | [DP.IWE.002](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.IWE.002-iwe-template-and-setup.md) |
| Principles vs. Skills | Why principles matter more than tools | [principles-vs-skills.md](../principles-vs-skills.md) |

### Use cases

| Scenario | Promise | Link |
|----------|----------|--------|
| Day Planning | DayPlan by 8 a.m., with priorities and context | [DP.SC.001](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.001-daily-planning.md) |
| Week Planning and Review | WeekPlan (with a “W{N} Results” section) | [DP.SC.002](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.002-weekly-planning.md) |
| Learning and Development | Q&A, homework review, and learning challenges | [DP.SC.003](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.003-learning-and-development.md) |
| Knowledge Capture | Fleeting Notes → Pack | [DP.SC.004](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/08-service-clauses/DP.SC.004-knowledge-capture.md) |

### Compatibility and cost

| Item | Details |
|----------|----------|
| Operating system | macOS, Linux, Windows (through WSL) |
| AI client plan | Anthropic requires Claude Pro or higher for Claude Code |
| GitHub | Free |
| VS Code | Free (useful later, not needed at the start) |
| Programming required | No |

> More details: [PLATFORM-COMPAT.md](../PLATFORM-COMPAT.md) | [FAQ in DP.IWE.002, §11](https://github.com/TserenTserenov/PACK-digital-platform/blob/main/pack/digital-platform/02-domain-entities/DP.IWE.002-iwe-template-and-setup.md)

---

*Created: 17 March 2026 | Updated: 27 March 2026 | [IWE](https://github.com/iwesys/IWE)*

