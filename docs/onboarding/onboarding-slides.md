---
marp: true
paginate: true
theme: default
---

<style>
  section {
    font-family: 'Inter', 'Helvetica Neue', Arial, sans-serif;
    background-color: #f8f9fa;
    color: #1a1a2e;
    padding: 40px 60px;
  }
  h1 {
    color: #1a1a2e !important;
    font-weight: 800;
    font-size: 2em;
  }
  h2 {
    color: #0f3460 !important;
    font-weight: 700;
  }
  h3 {
    color: #e94560 !important;
    font-weight: 600;
  }
  strong { color: #e94560 !important; }
  em { color: #666 !important; font-style: normal; }
  blockquote {
    border-left: 4px solid #e94560;
    background: #fff;
    padding: 16px 24px;
    border-radius: 0 8px 8px 0;
  }
  blockquote p { color: #1a1a2e !important; }
  table { border-collapse: collapse; width: 100%; font-size: 0.82em; }
  th {
    background: #0f3460 !important;
    color: #fff !important;
    padding: 10px 14px;
    text-align: left;
    font-weight: 700;
  }
  td {
    padding: 8px 14px;
    color: #1a1a2e !important;
    border-bottom: 1px solid #ddd;
  }
  tr:nth-child(even) td {
    background: #f0f4ff !important;
  }
  li::marker { color: #e94560; }
  ul, ol { line-height: 1.8; }
  a { color: #e94560 !important; }
  section.title {
    display: flex;
    flex-direction: column;
    justify-content: center;
    align-items: center;
    text-align: center;
    background-color: #1a1a2e !important;
  }
  section.title h1 { color: #fff !important; font-size: 2.4em; }
  section.title h2 { color: #eaeaea !important; font-weight: 400; }
  section.title p { color: #a0a0b0 !important; }
  section.accent {
    background-color: #0f3460 !important;
  }
  section.accent h1,
  section.accent h2,
  section.accent h3,
  section.accent p,
  section.accent li,
  section.accent strong,
  section.accent em,
  section.accent blockquote p { color: #fff !important; }
  section.accent strong { color: #f5a623 !important; }
  section.accent li::marker { color: #f5a623; }
  .box {
    display: inline-block;
    background: #fff;
    border: 2px solid #0f3460;
    border-radius: 12px;
    padding: 16px 20px;
    margin: 8px;
    text-align: center;
    min-width: 140px;
    box-shadow: 0 2px 8px rgba(0,0,0,0.08);
  }
  .box-green { border-color: #43a047; background: #e8f5e9; }
  .box-orange { border-color: #fb8c00; background: #fff3e0; }
  .box-blue { border-color: #1e88e5; background: #e3f2fd; }
  .box-red { border-color: #e53935; background: #fce4ec; }
  .big-number {
    font-size: 3em;
    font-weight: 800;
    color: #e94560;
    line-height: 1;
  }
</style>

<!-- _class: title -->

# IWE for beginners

## An operating system for intellectual work

*Not a program. Not an app. A methodology + a tool + a community.*

---

# What to expect

1. **IWE map** — a visual guide to the components
2. **Your problem** — why your current approach does not work
3. **How IWE helps** — which components address which problems
4. **Start from scratch** — 5 steps to a working setup
5. **No need to worry** — why this is easier than it looks
6. **Theories and work culture** — the foundation that changes how you work

---

<!-- _class: accent -->

# IWE map

## Four components. Theories + culture + a tool.

---

# What makes up IWE

<div style="display: flex; gap: 24px; justify-content: center; flex-wrap: wrap; margin-top: 20px;">
  <div class="box box-red" style="width: 180px;">
    <b style="color: #e53935 !important;">Thinking core</b><br/>
    <span style="font-size: 0.85em;">Theories, principles<br/>Exocortex, Pack</span>
  </div>
  <div class="box box-orange" style="width: 180px;">
    <b style="color: #fb8c00 !important;">Work culture</b><br/>
    <span style="font-size: 0.85em;">Protocols, skills<br/>Formats (14 elements)</span>
  </div>
  <div class="box box-green" style="width: 180px;">
    <b style="color: #43a047 !important;">Mastery model</b><br/>
    <span style="font-size: 0.85em;">Learner→…→Educator<br/>Where you can grow</span>
  </div>
  <div class="box box-blue" style="width: 180px;">
    <b style="color: #1e88e5 !important;">Community</b><br/>
    <span style="font-size: 0.85em;">A community of creators<br/>Sharing and review</span>
  </div>
</div>

> IWE is a **tool** built on **theories** and a **work culture**. Without them, it is just a notebook with AI.

---

# Thinking core — what you think with

| What | What it does | Where it comes from |
|-----|-------|--------|
| **Theories** | Systems Thinking, methodology, management | Courses from the Community of Engineer-Managers |
| **Exocortex** | Your second memory. AI reads and updates it. | IWE distribution |
| **Pack** | A structured knowledge base for a domain | You create it. |

> The AI follows rules based on the theories (ZP principles → FPF). You study the same theories, so you and the AI work from the same principles.

---

# Work culture — how you work

| Type | What you do | Examples |
|-----|---------|---------|
| **Protocols** | Follow a sequence of steps. | Work Rhythm (ORZ), Architecture Gate, Day Open/Close |
| **Skills** | Build them through practice. | Capture, Self-correction, distinctions |
| **Formats** | Follow a standard. | Pack structure, WP-context |

> Work culture is what people pay for. You can copy the tool. You cannot copy the habits people build through practice.

---

# Tools (how you access IWE)

| What | What it does | Analogy |
|-----|-------|----------|
| **Claude Code** | An AI assistant that reads your files and remembers the context | A peer partner, not a search engine |
| **VS Code** | A free editor for writing plain text | A smarter notepad |
| **GitHub** | Cloud storage with a complete change history | Google Drive + a time machine |
| **Telegram bot** | An Assistant in Telegram that answers questions and sends reminders | A mentor in your pocket |

> The tools are not IWE itself. They give you access to its four components, much like hardware runs an operating system.

---

<!-- _class: accent -->

# Your problem

## (and it is real)

---

# Knowledge gets lost

- You read a book → take notes → cannot find them a month later
- Notion, a notebook, your phone, a napkin — notes are **everywhere and nowhere**
- There is no structure and no connection between ideas
- You start from scratch every time

---

# Plans do not work

- You plan your week → by Wednesday, the plan is out of date
- New tasks crowd out old ones
- You skip the review and feel like you never get anything done
- You have no system for setting priorities

---

# AI does not really help

- ChatGPT / Claude give polished but **generic** answers
- You start **from scratch** each time
- The AI does not know your projects, your goals, or what you have already tried
- It feels like talking to someone new every day

---

<!-- _class: accent -->

# How IWE helps

---

# Problem → Solution

| Problem | IWE component | How it helps |
|----------|--------------|-----|
| Knowledge gets lost | **Thinking core** (exocortex + Pack) | Every piece of knowledge has a place. GitHub keeps the change history. |
| Plans do not work | **Work culture** (ORZ rituals) | Plan in the morning, sum up in the evening, and review every week. |
| AI does not help | **Thinking core + work culture** (Claude Code + exocortex) | The AI reads YOUR files, knows YOUR goals, and remembers YOUR history. |

---

<!-- _class: accent -->

# Your path

## From scratch to a working IWE setup

---

# 5 steps

<div style="display: flex; align-items: center; gap: 12px; justify-content: center; margin-top: 30px;">
  <div class="box box-blue" style="width: 150px;">
    <span class="big-number">1</span><br/>
    <b>Understand why</b><br/>
    <em>15 min</em>
  </div>
  <div style="font-size: 2em; color: #1e88e5;">→</div>
  <div class="box box-green" style="width: 150px;">
    <span class="big-number">2</span><br/>
    <b>Install</b><br/>
    <em>20 min</em>
  </div>
  <div style="font-size: 2em; color: #43a047;">→</div>
  <div class="box box-orange" style="width: 150px;">
    <span class="big-number">3</span><br/>
    <b>First session</b><br/>
    <em>30 min</em>
  </div>
  <div style="font-size: 2em; color: #fb8c00;">→</div>
  <div class="box" style="width: 150px; border-color: #8e24aa; background: #f3e5f5;">
    <span class="big-number">4</span><br/>
    <b>Practice</b><br/>
    <em>1–2 weeks</em>
  </div>
  <div style="font-size: 2em; color: #8e24aa;">→</div>
  <div class="box box-red" style="width: 150px;">
    <span class="big-number">5</span><br/>
    <b>Thinking</b><br/>
    <em>At your own pace</em>
  </div>
</div>

---

# Step 2. Installation (~20 min)

**You do not need to know how to code.**

Three steps:
1. Install VS Code and Claude Code *(free)*
2. Create a GitHub account *(free)*
3. Run one command

> **AI can help.** Tell Claude Code, "Help me install IWE." It guides you through each step.

*Detailed instructions: SETUP-GUIDE.md*

---

# Step 3. First session (~30 min)

After installation:

- Fill in your strategy document *(who you are, what matters, and where you are headed)*
- Define 3–5 tasks for the coming week
- Let the AI organize them into a plan

> This is not an abstract exercise. You get a plan you can use right away.

---

# Step 4. Daily practice

Follow the same rhythm every day:

| Time | Action | What happens |
|-------|----------|---------------|
| **Morning** | "Open the day" | Claude shows the plan, events, and context. |
| **Work** | Do your work | Record what you learned at each work milestone. |
| **Evening** | "Close the day" | Claude records the results and updates your plans. |

> After a week, you can still find everything where it belongs.

---

<!-- _class: accent -->

# No need to worry

---

# "I am not a programmer"

You do not need to be.

- VS Code is a convenient **text** editor.
- GitHub is reliable **storage**.
- You **do not need to write code**.

> IWE is an operating system for intellectual work, not for programming.

---

# "GitHub, CLI, the terminal — it all sounds intimidating"

Only the first time.

| Term | What it means |
|--------|----------------------|
| **GitHub** | Google Drive with a change history |
| **Terminal** | A window where you type text. Claude tells you what to enter. |
| **CLI** | A way to interact with your computer by typing instead of clicking buttons |

> After installation, you can talk to Claude Code **in Russian**.

---

# Build it one component at a time

Add IWE components as you need them:

| Phase | What you add | What you get |
|------|----------------|---------------|
| **Phase 1** | Claude Code + exocortex | An AI assistant that remembers you |
| **Phase 2** | + ORZ rituals | Structured work |
| **Phase 3** | + Pack + bot | A knowledge base and mobile access |
| **Phase 4** | + roles + automation | AI agents that work independently |

> These phases describe how you build a local environment. They are not access tiers (T0→T4, DP.ARCH.002) or mastery stages (FORM.089).

---

# An exobody, not a prosthesis

<div style="display: flex; gap: 40px; justify-content: center; margin-top: 30px;">
  <div class="box box-red" style="width: 280px; text-align: left;">
    <b style="color: #e53935 !important;">Prosthesis</b><br/><br/>
    Replaces a capability.<br/>
    The AI thinks <b>for you</b>.<br/>
    You stop developing that capability.
  </div>
  <div class="box box-green" style="width: 280px; text-align: left;">
    <b style="color: #43a047 !important;">Exobody (IWE)</b><br/><br/>
    Extends a capability.<br/>
    A partner on your laptop, on your phone, or in a robot.<br/>
    The AI handles <b>routine work</b>, so you can think better.
  </div>
</div>

> Your ability to think is your most valuable resource. AI helps you save it for work that needs it.

---

<!-- _class: accent -->

# Theories and work culture

## A shared foundation for you and the AI

---

# The theories behind the tool

| Theory | What it helps you do | Where it appears in IWE |
|--------|---------|-----------|
| **Systems Thinking** | See the whole, not just the parts | Planning, distinctions |
| **Methodology** | Describe methods and define work products | ORZ, formats, Pack |
| **Management** | Work with roles, leadership, and strategizing | Roles, strategy sessions |
| **Enterprise engineering** | Understand how organizations work | Architecture, integrations |

> Courses from the Community of Engineer-Managers: "Systemic Self-Development", "Systems Thinking", and "Methodology".

---

# Four levels of principles

| Level | Who creates them | Who uses them | Example |
|---------|-------------|---------------|--------|
| **Zero (ZP)** | IWE | You + AI | Basic rules for thinking |
| **First (FPF)** | IWE | You + AI | A framework and distinctions |
| **Second (Pack)** | **You** | You + AI | Your domain knowledge |
| **Third (DS)** | You + AI | You + AI | Plans, code, processes |

> Principles flow **top down** (from the zero level to the third). Knowledge flows **bottom up** (from your experience back into the Pack).

---

# You and AI work from the same principles

<div style="display: flex; gap: 40px; justify-content: center; margin-top: 30px;">
  <div class="box" style="width: 280px; text-align: left; border-color: #8e24aa; background: #f3e5f5;">
    <b style="color: #8e24aa !important;">You</b><br/><br/>
    Study the principles →<br/>
    develop <b>Systems Thinking</b>.<br/>
    Make decisions.<br/>
    Create knowledge (Pack).
  </div>
  <div class="box box-blue" style="width: 280px; text-align: left;">
    <b style="color: #1e88e5 !important;">AI assistant</b><br/><br/>
    The principles are <b>built into</b> its rules.<br/>
    It supports your thinking and organizes information.<br/>
    It uses your knowledge (Pack).<br/>
    It becomes more useful as you learn.
  </div>
</div>

> The more you learn, the more useful your AI peer partner becomes, because you add what you learn to the Pack.

---

# Systems Thinking comes from theories and work culture

You learn to see the **whole**, not just the parts.

| Without theories and work culture | With theories and work culture |
|-----|-------------------------------|
| A week = a task list | A week = related tasks with priorities |
| A book = a collection of quotes | A book = principles you can apply in different contexts |
| AI = random questions | AI = precise requests based on structured information |

> Systems Thinking is not something you memorize. It is the **result** of studying the theories and putting the work culture into practice in IWE.

---

# How to start learning

<div style="display: flex; gap: 24px; justify-content: center; margin-top: 30px;">
  <div class="box box-blue" style="width: 240px;">
    <b>Week 1</b><br/>
    <span style="font-size: 0.85em;">Use IWE.<br/>Get used to the rituals.</span>
  </div>
  <div class="box box-green" style="width: 240px;">
    <b>Week 2</b><br/>
    <span style="font-size: 0.85em;">Read "Principles vs. Skills"<br/>(10 minutes).</span>
  </div>
  <div class="box box-orange" style="width: 240px;">
    <b>After that</b><br/>
    <span style="font-size: 0.85em;">Work through LEARNING-PATH §3 at your own pace.<br/>Ask the bot if you have questions.</span>
  </div>
</div>

---

<!-- _class: title -->

# Get started now

## Setup: SETUP-GUIDE.md
## Learning: LEARNING-PATH.md
## Questions: the platform bot in Telegram

*IWE is a tool. The theories and work culture behind it change how you think and work.*

---

# Resources

| What | Link |
|-----|--------|
| Step-by-step setup (7 phases) | SETUP-GUIDE.md |
| Learning path (11 sections) | LEARNING-PATH.md |
| What IWE is (definition) | DP.IWE.001 |
| Principles vs. Skills | principles-vs-skills.md |
| Use cases | DP.SC.001 — DP.SC.005 |
| Operating system compatibility | PLATFORM-COMPAT.md |

**Cost:** The IWE template and basic onboarding are free and do not require an account. The AI client provider sets its own terms, such as Claude plan pricing.
**Do you need to code?** No.

