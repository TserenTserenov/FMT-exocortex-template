# IWE Diagrams for Beginners

> These Mermaid diagrams render in GitHub, VS Code (with a Mermaid extension), and most Markdown editors.

---

## Diagram 1. The Four Components of IWE

> IWE is an operating system for intellectual work. It has four components, with you at the center. Tools deliver those components to you.

```mermaid
graph TB
    subgraph core["<b>THINKING CORE</b>"]
        direction LR
        THEORIES["<b>Theories</b><br/>Systems Thinking<br/>Methodology, management"]
        EXO["<b>Exocortex</b><br/>Second memory:<br/>plans, context, conclusions"]
        PACK["<b>Pack</b><br/>Second principles:<br/>your domain knowledge"]
    end

    subgraph culture["<b>WORK CULTURE</b>"]
        direction LR
        PROTOCOLS["<b>Protocols</b><br/>ORZ, Architecture Gate<br/>Day Open/Close"]
        SKILLS["<b>Skills</b><br/>Capture, Self-correction<br/>Distinctions"]
        FORMATS["<b>Formats</b><br/>Pack structure<br/>WP-context"]
    end

    subgraph mastery["<b>MASTERY MODEL</b>"]
        M1["Learner"] --> M2["Intellectual"] --> M3["Professional"] --> M4["Researcher"] --> M5["Educator"]
    end

    subgraph community["<b>COMMUNITY</b>"]
        COMM["<b>Environment for creators</b><br/>Sharing, review, support"]
    end

    subgraph pair["<b>PAIR: YOU + AI</b>"]
        direction LR
        USER["<b>You</b><br/>Make decisions<br/>Think and guide the work"]
        AI["<b>Claude Code</b><br/>Extends and structures your work<br/>Handles routine tasks"]
        USER <-->|"collaboration"| AI
    end

    core -->|"what you think with"| pair
    culture -->|"how you work"| pair
    mastery -->|"how you grow"| pair
    community -->|"where you belong"| pair

    style core fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style culture fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style mastery fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style community fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
    style pair fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
```

---

## Diagram 2. The User Journey: From Scratch to a Working IWE

> Five steps. Each has a concrete outcome.

```mermaid
graph LR
    S1["<b>Step 1</b><br/>Understand why<br/><i>~15 min</i><br/>────────<br/>Read this<br/>document"]
    S2["<b>Step 2</b><br/>Set up your tools<br/><i>~20 min</i><br/>────────<br/>VS Code + Claude Code<br/>+ GitHub account"]
    S3["<b>Step 3</b><br/>First session<br/><i>~30 min</i><br/>────────<br/>Strategy document<br/>+ WeekPlan"]
    S4["<b>Step 4</b><br/>Practice<br/><i>1–2 weeks</i><br/>────────<br/>Use the ORZ rituals<br/>every day"]
    S5["<b>Step 5</b><br/>Theories<br/><i>At your own pace</i><br/>────────<br/>Systems Thinking and courses from the<br/>School of Systems Management (ShSM)"]

    S1 -->|"AI helps"| S2
    S2 -->|"Claude guides you"| S3
    S3 -->|"build a habit"| S4
    S4 -->|"ready to go deeper"| S5

    style S1 fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
    style S2 fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style S3 fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style S4 fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
    style S5 fill:#fce4ec,stroke:#e53935,stroke-width:2px
```

---

## Diagram 3. The Work Rhythm (ORZ) Ritual: Daily Cycle

> Use the same pattern for the day and for each work session.

```mermaid
graph TD
    O["<b>OPENING</b><br/>“Open the day”<br/>────────<br/>Today's plan<br/>Priorities<br/>Yesterday's context"]
    R["<b>WORK</b><br/>Do your tasks<br/>────────<br/>At each work milestone:<br/>capture conclusions<br/>and knowledge"]
    Z["<b>CLOSING</b><br/>“Close the day”<br/>────────<br/>Today's results<br/>Plan updates<br/>What comes next"]

    O -->|"morning"| R
    R -->|"evening"| Z
    Z -->|"tomorrow"| O

    style O fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
    style R fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style Z fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
```

---

## Diagram 3.5. Work Culture: Three Types of Elements

> IWE work culture has 14 elements in three categories. The work culture is what you pay for.

```mermaid
graph TD
    subgraph culture["<b>WORK CULTURE (14 elements)</b>"]
        direction TB

        subgraph protocols["<b>Protocols</b> (follow the steps)"]
            P1["ORZ"]
            P2["Architecture Gate"]
            P3["Day Open/Close"]
            P4["Week Close"]
        end

        subgraph skills["<b>Skills</b> (develop through practice)"]
            S1["Capture"]
            S2["Self-correction"]
            S3["Distinctions"]
            S4["WP Gate"]
        end

        subgraph formats["<b>Formats</b> (follow the standard)"]
            F1["Pack structure"]
            F2["WP-context"]
            F3["Collapsible sections"]
        end
    end

    protocols -->|"follow defined procedures"| RESULT["<b>Outcome:</b><br/>an established work culture<br/>= a creator's way of life"]
    skills -->|"apply as needed"| RESULT
    formats -->|"use standard formats"| RESULT

    style protocols fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style skills fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style formats fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style RESULT fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
```

---

## Diagram 4. IWE Setup: Build Your Local Environment

> Start with Phase 1. Add components when you are ready. These phases describe how to build your own environment. They are not access tiers (T0→T4, DP.ARCH.002) or mastery stages (FORM.089).

```mermaid
graph BT
    E1["<b>Phase 1 — Getting started</b><br/>Claude Code + exocortex<br/>────────<br/>An AI assistant that<br/>remembers you"]
    E2["<b>Phase 2 — Rituals</b><br/>+ ORZ + DayPlan<br/>────────<br/>Structured work<br/>without losing context"]
    E3["<b>Phase 3 — Knowledge base</b><br/>+ Pack + Telegram bot<br/>────────<br/>Knowledge base +<br/>mobile access"]
    E4["<b>Phase 4 — Automation</b><br/>+ roles + agents<br/>────────<br/>AI agents work<br/>independently"]

    E1 --> E2
    E2 --> E3
    E3 --> E4

    style E1 fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
    style E2 fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style E3 fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style E4 fill:#fce4ec,stroke:#e53935,stroke-width:2px
```

---

## Diagram 5. Theories → Principles → Practice

> IWE draws on theories from ShSM. Theories give rise to principles. You study these principles, and the AI uses them as rules.

```mermaid
graph TD
    THEORIES["<b>THEORIES</b><br/>Systems Thinking, methodology,<br/>management, engineering<br/><i>ShSM courses</i>"]

    ZP["<b>Zeroth principles (ZP)</b><br/>Basic rules for thinking<br/><i>IWE provides these</i>"]
    FPF["<b>First principles (FPF)</b><br/>Framework for correctness<br/><i>IWE provides these</i>"]
    PACK["<b>Second principles (Pack)</b><br/>Domain knowledge<br/><i>You create these</i>"]
    DS["<b>Third principles (DS)</b><br/>Implementation<br/><i>You create this with AI</i>"]

    THEORIES -->|"give rise to"| ZP
    ZP -->|"shape"| FPF
    FPF -->|"guide"| PACK
    PACK -->|"define"| DS

    USER["<b>You</b><br/>Study theories →<br/>Systems Thinking"]
    AI["<b>AI</b><br/>Rules incorporate the theories"]

    THEORIES -.->|"you study them"| USER
    ZP -.->|"built into the rules"| AI
    FPF -.->|"built into the rules"| AI
    USER -->|"create"| PACK
    PACK -->|"adds domain knowledge"| AI
    AI -->|"helps structure"| PACK

    style THEORIES fill:#e8eaf6,stroke:#3f51b5,stroke-width:2px
    style ZP fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style FPF fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style PACK fill:#fff3e0,stroke:#fb8c00,stroke-width:2px
    style DS fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style USER fill:#f3e5f5,stroke:#8e24aa,stroke-width:2px
    style AI fill:#e3f2fd,stroke:#1e88e5,stroke-width:2px
```

---

## Diagram 6. Exobody vs. Prosthesis

> The key IWE distinction: AI **extends** your thinking rather than **replacing** it. IWE is an exobody for thinking.

```mermaid
graph LR
    subgraph bad["<b>PROSTHESIS</b>"]
        direction TB
        B1["AI thinks for you"]
        B2["You stop<br/>developing"]
        B3["You depend<br/>on the tool"]
        B1 --> B2 --> B3
    end

    subgraph good["<b>EXOBODY (IWE)</b>"]
        direction TB
        G1["AI handles routine tasks"]
        G2["You think<br/>better and faster"]
        G3["Your skills grow<br/>as you use the tool"]
        G1 --> G2 --> G3
    end

    style bad fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style good fill:#e8f5e9,stroke:#43a047,stroke-width:2px
```

---

## Diagram 7. Problem → Solution

> How IWE components address common problems.

```mermaid
graph LR
    P1["Knowledge<br/>gets lost"]
    P2["Plans<br/>do not work"]
    P3["AI does not<br/>really help"]

    S1["<b>Thinking core</b><br/>Exocortex + Pack<br/>+ GitHub"]
    S2["<b>Work culture</b><br/>ORZ rituals<br/>+ Claude Code"]
    S3["<b>Core + culture</b><br/>Claude Code<br/>+ exocortex"]

    P1 -->|"solution"| S1
    P2 -->|"solution"| S2
    P3 -->|"solution"| S3

    style P1 fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style P2 fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style P3 fill:#fce4ec,stroke:#e53935,stroke-width:2px
    style S1 fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style S2 fill:#e8f5e9,stroke:#43a047,stroke-width:2px
    style S3 fill:#e8f5e9,stroke:#43a047,stroke-width:2px
```

---

*Created: 17 March 2026 | Updated: 27 March 2026 | IWE*

