Title: Applying Agile and Scrum to a Solo Open-Source MAS Project — A Mentor's Guide
Date: 2026-06-24
Tags: agile, scrum, project-management, mas, clojure, ai-agents, architecture, lean, kanban
Description: A mentor's walkthrough on how to apply the Agile and Scrum principles from the PDWD-APM-0226 bootcamp to the headhunter-agent multi-agent system project, with D-two architecture diagrams.
Published: false

---

*This post is written as a mentor guiding a mentee through the practical application of Agile Project Management concepts learned in the PDWD-APM-0226 course to a real-world project: the headhunter-agent.*

---

Hey — you just completed the Agile Project Management module, and you're looking at the **headhunter-agent** project going "how does this stuff actually apply?" Let's walk through it together.

The course covered Scrum roles, events, artifacts, Kanban, estimation, continuous improvement, and Lean principles. The headhunter-agent is a Local-First Multi-Agent System (MAS) written in Clojure — a desktop GUI + CLI toolchain for job hunting automation. Let me show you how every Agile concept maps to something real in this codebase.

## 1. Scrum Roles — Who Does What on a Solo Project?

The course asks: *What does a Scrum Master do to support teamwork and responsibility?* On a solo project, you wear all three hats. But they're still distinct responsibilities:


```mermaid
flowchart TD
  n0["Scrum Roles<br/><small>(Solo Collapsed)</small>"]
  n1["Product Owner<br/><small>Nur Azhar</small>"]
  n2["Defines product vision"]
  n3["Prioritises backlog"]
  n4["Maximises value delivered"]
  n5["Accepts or rejects work"]
  n6["Scrum Master<br/><small>Nur Azhar</small>"]
  n7["Removes blockers"]
  n8["Coaches Agile practices"]
  n9["Facilitates events"]
  n10["Protects from distraction"]
  n11["Development Team<br/><small>Nur Azhar</small>"]
```

On headhunter-agent, here's how that breaks down:

| Role | Your Responsibility | Headhunter-Agent Example |
|------|-------------------|--------------------------|
| **Product Owner** | Decide what to build next | Prioritising M2M protocol P4 vs. adding a test suite |
| **Scrum Master** | Remove blockers, keep process healthy | Unblocking yourself when Gemini API rate-limits you |
| **Developer** | Write code, test, deliver | Implementing the 3-stage evaluator or the Daemon MCP server |

The **Scrum Master** differs from a traditional Project Manager because you don't *command and control* — you *serve the team* (which is yourself) by removing impediments. When you spend 3 hours debugging a DNS discovery issue, the SM in you asks: "What systemic fix prevents this from blocking next Sprint?"

## 2. Scrum Events — The Rhythm of Delivery

The course covers five Scrum events. Here's how they map when you're building the headhunter-agent:


```mermaid
flowchart TD
  n0["Sprint (1 week)<br/><small>Mon → Sun</small>"]
  n1["Sprint Planning<br/><small>Mon 30min</small>"]
  n2["What can we deliver?"]
  n3["How will we do it?"]
  n4["Sprint Goal defined"]
  n5["Daily Scrum<br/><small>Every morning 15min</small>"]
  n6["What did I do yesterday?"]
  n7["What will I do today?"]
  n8["Any blockers?"]
  n9["Development Work"]
  n10["Code, test, commit"]
  n11["Update tracker"]
```

### Sprint Length
A one-week Sprint works well for a solo project. The headhunter-agent has clear module boundaries — you can ship something meaningful each week:

| Sprint | Goal | Deliverable |
|--------|------|-------------|

| 1 | Data Vault extraction | `profiler.clj` + `data/master-profile.edn` |
| 2 | Job evaluation pipeline | `evaluator.clj` — 3 sequential Gemini agents |
| 3 | Interview prep | `interview.clj` — STAR story mapping |
| 4 | PDF generation | `pdf.clj` + Typst template integration |
| 5 | Application tracker | `tracker.clj` — markdown pipeline |


**6**


| Sprint | Goal | Deliverable |
|--------|------|-------------|

| 6 | M2M key generation | `m2m/crypto.clj` — Ed25519 identity |
| 7 | M2M discovery + fetch | `m2m/registry.clj` + `m2m/fetch.clj` |
| 8 | M2M submit + verify | `m2m/submit.clj` + `m2m/verify.clj` |
| 9 | Daemon MCP server | `daemon/core.clj` + `daemon/data.clj` |
| 10 | Testing + hardening | Test suite + CI pipeline |

### Sprint Planning
Ask: *Given the current Product Backlog, what is the most valuable thing I can deliver this Sprint?* For Sprint 9, the answer was the Daemon MCP server — because it unlocks MCP protocol integration.

### Daily Scrum
Every morning answer three questions:
- **Yesterday:** "Implemented `tools/list` and `tools/call` handlers for the Daemon"
- **Today:** "Write the data content for all 9 tools, then wire up the HTTP server"
- **Blockers:** "Need to figure out babashka http-server handler syntax" → unblocked by reading `directory.clj`

### Sprint Review
At Sprint end, run the GUI and demo what you built. Record a screenshot or a short video. The review answers: *Does this actually solve the problem?*

### Sprint Retrospective
The most important event for a solo developer. The course asks *Why is continuous improvement important in Agile?* Here's why:


```mermaid
flowchart TD
  n0["Sprint Retrospective"]
  n1["What went well?"]
  n2["Daemon server compiled fir…"]
  n3["D2 diagrams rendered corre…"]
  n4["What could be better?"]
  n5["Spent 2 hours on CSS inste…"]
  n6["No tests written again"]
  n7["One change next Sprint"]
  n8["Write at least one test pe…"]
  n9["Use timebox (Pomodoro) for…"]
```

## 3. Scrum Artifacts — Tracking Value Delivered

The course identifies three artifacts: Product Backlog, Sprint Backlog, Increment. The headhunter-agent already has a markdown-based tracker — let's repurpose it as an Agile tool:


```mermaid
flowchart TD
  n0["Product Backlog<br/><small>jds/* + tracker vision</small>"]
  n1["M2M employer verify librar…"]
  n2["Test suite (critical gap)"]
  n3["CI pipeline in GitLab"]
  n4["Gemini model selector in G…"]
  n5["Multi-language CV support"]
  n6["LinkedIn auto-import"]
  n7["Sprint Backlog<br/><small>Tracked in data/applications.md</small>"]
  n8["Daemon MCP server tools/li…"]
  n9["Daemon MCP server tools/ca…"]
  n10["Data content for 9 tools"]
  n11["Blog post with D2 diagrams"]
```

### Product Backlog
A living document of everything the headhunter-agent could become. Prioritised by value:


```mermaid
flowchart TD
  n0["Product Backlog (priority …"]
  n1["🔴 HIGH: Test suite (block…"]
  n2["🔴 HIGH: CI pipeline (bloc…"]
  n3["🟡 MED: Employer verify lib"]
  n4["🟡 MED: Multi-model support"]
  n5["🟢 LOW: LinkedIn auto-impo…"]
  n6["🟢 LOW: i18n CV templates"]
```

The **Definition of Done** for a backlog item on headhunter-agent:
- Code compiles without warnings
- `bb <command>` runs without errors
- D-two diagrams render correctly in the blog post
- Commit message follows conventional commits format
- README updated if behaviour changed

### Sprint Backlog
During Sprint Planning, pull items from the Product Backlog into the Sprint Backlog. Track progress in `data/applications.md`:

```
# | Date | Sprint | Item | Status | Notes
1 | 24-Jun | Sprint 9 | Daemon core.clj | ✅ Done | 159 lines, MCP compliant
2 | 24-Jun | Sprint 9 | Daemon data.clj | ✅ Done | 283 lines, 9 tools
3 | 24-Jun | Sprint 9 | deps.edn alias | ✅ Done | :daemon alias added
4 | 24-Jun | Sprint 9 | Blog post | ✅ Done | D-two diagrams included
```

### Increment
Every Sprint produces a **potentially shippable Increment**. For headhunter-agent, this means:
- CLI commands work (`bb daemon serve --port 8081`)
- GUI launches without JavaFX errors
- D-two diagrams compile in the blog post build

## 4. Kanban vs Scrum — When to Use Which

The course asks: *Compare Kanban and Scrum-based ceremonies. What is the purpose of each approach?*

For headhunter-agent, you can use **both**:


```mermaid
flowchart TD
  n0["Scrum (Development)"]
  n1["Timeboxed Sprints"]
  n2["Fixed scope per Sprint"]
  n3["Role-based ceremonies"]
  n4["Good for: new features"]
  n5["Kanban (Maintenance)"]
  n6["Continuous flow"]
  n7["WIP limits"]
  n8["No fixed iterations"]
  n9["Good for: bug fixes, triage"]
  n10["Kanban Board<br/><small>(for tracker)</small>"]
  n11["Backlog"]
```

### Scrum for Feature Development
Use Scrum when building a new module (like the Daemon). You need the structure of Sprints to stay focused.

### Kanban for the Application Pipeline
The tracker (`data/applications.md`) is essentially a Kanban board for your job applications. Each application flows through states:


```mermaid
flowchart TD
  n0["Job Application Kanban"]
  n1["Discovered"]
  n2["Found on MyCareersFuture"]
  n3["LinkedIn recommendation"]
  n4["Evaluated"]
  n5["Score #gt;= 4.0 → GO"]
  n6["Score #lt; 4.0 → NO-GO"]
  n7["Resume Tailored"]
  n8["Gemini ATS optimization"]
  n9["Typst PDF compiled"]
  n10["M2M Submitted"]
  n11["Ed25519 signed"]
```

## 5. Agile Estimation — Story Points and Velocity

The course asks: *What are Agile estimation techniques, and how do they help in project planning?*

For headhunter-agent, use **Story Points** with a modified Fibonacci sequence (1, 2, 3, 5, 8, 13):


```mermaid
flowchart TD
  n0["Story Point Estimation"]
  n1["1 pt — Trivial"]
  n2["Fix typo in README"]
  n3["Update CSS colour"]
  n4["2 pt — Simple"]
  n5["Add new tool to Daemon"]
  n6["Update tracker format"]
  n7["3 pt — Moderate"]
  n8["Add new Gemini model option"]
  n9["Implement new agent stage"]
  n10["5 pt — Complex"]
  n11["Full M2M submit flow"]
```

### Velocity Tracking

Track your velocity over Sprints:


```mermaid
flowchart TD
  n0["Velocity Chart"]
  n1["Sprint 1<br/><small>12 pts</small>"]
  n2["Sprint 2<br/><small>15 pts</small>"]
  n3["Sprint 3<br/><small>10 pts</small>"]
  n4["Sprint 4<br/><small>18 pts</small>"]
  n5["Sprint 5<br/><small>13 pts</small>"]
  n6["Average: 13.6 pts"]
```

If your average velocity is ~14 pts per Sprint, you know you can plan ~14 pts in Sprint Planning. No more overcommitting.

## 6. Sprint Burndown — Are You on Track?

A Sprint Burndown chart shows remaining work vs. time. For headhunter-agent, track it in the markdown tracker:


```mermaid
flowchart TD
  n0["Sprint Burndown (Sprint 9)"]
  n1["Mon<br/><small>14 pts</small>"]
  n2["Tue<br/><small>11 pts</small>"]
  n3["Wed<br/><small>7 pts</small>"]
  n4["Thu<br/><small>3 pts</small>"]
  n5["Fri<br/><small>0 pts</small>"]
  n6["Ideal line: -2.8 pts/day"]
```

If by Thursday you still have 8 pts remaining, you know you overcommitted. Next Sprint, plan fewer points.

## 7. Agile Ceremonies — Best Practices

The course asks: *What are Agile ceremonies, and why are they important for team collaboration? List TWO best practices.*

On a solo project, ceremonies are mental resets, not meetings. Here are the four ceremonies mapped:


```mermaid
flowchart TD
  n0["Agile Ceremonies"]
  n1["Sprint Planning<br/><small>Mon 30min</small>"]
  n2["Review Product Backlog"]
  n3["Set Sprint Goal"]
  n4["Select + estimate items"]
  n5["Best practice: visualise w…"]
  n6["Daily Standup<br/><small>15min</small>"]
  n7["3 questions"]
  n8["Update tracker"]
  n9["Best practice: timebox to …"]
  n10["Sprint Review<br/><small>30min</small>"]
  n11["Demo the Increment"]
```

## 8. Lean Principles — Eliminating Waste

The course asks: *How does the Lean principle of waste elimination support Agile continuous improvement?*

In headhunter-agent development, waste takes many forms:


```mermaid
flowchart TD
  n0["Seven Wastes of Software"]
  n1["Partially Done Work<br/><small>Stale branches, half-finished features</small>"]
  n2["Extra Features<br/><small>Gold-plating the GUI instead of shipping</small>"]
  n3["Relearning<br/><small>Not documenting architecture decisions</small>"]
  n4["Handoffs<br/><small>Waiting for Gemini API reviews</small>"]
  n5["Task Switching<br/><small>Context-switching between GUI and CLI</small>"]
  n6["Delays<br/><small>Gemini API rate limit backoffs</small>"]
  n7["Defects<br/><small>Bugs found in Sprint Review</small>"]
  n8["Lean Eliminations"]
  n9["Continuous Integration → n…"]
  n10["MVP thinking → no gold-pla…"]
  n11["Architecture Decision Reco…"]
```

Concrete example: The headhunter-agent already eliminates waste #6 (Delays) by being **local-first** — Gemini API calls are the only external dependency. The Daemon MCP server eliminates waste #3 (Relearning) by exposing system documentation through a standard protocol — any AI agent can query the architecture instead of you re-explaining it.

## 9. Continuous Improvement in Practice

The course asks: *Why is continuous improvement important in Agile? Explain THREE key benefits.*

Let me show you how three benefits play out in headhunter-agent:

### Benefit 1: Enhanced Product Quality

Each retrospective identifies quality gaps. Sprint 8's retro identified "no tests" as a critical gap. Sprint 9's action item: "Write at least one test per day." This directly improves the quality of the M2M crypto module.

### Benefit 2: Increased Team Efficiency

The `tracker.clj` module went through three iterations:
- **Iteration 1:** Manual markdown editing (wasteful)
- **Iteration 2:** `bb tracker add --company X` CLI command (better)
- **Iteration 3:** GUI tab with visual cards (efficient)

Each improvement came from a retrospective insight.

### Benefit 3: Fostering Innovation

The Daemon MCP server was not in the original Product Backlog. It emerged from a Sprint Review where you realised: "I keep re-explaining the architecture to AI agents. What if the project could answer for itself?" That's continuous improvement driving innovation.


```mermaid
flowchart TD
  n0["Continuous Improvement Cyc…"]
  n1["Build<br/><small>Write code, ship feature</small>"]
  n2["Inspect<br/><small>Sprint Review + Retro</small>"]
  n3["Learn<br/><small>Identify patterns, document</small>"]
  n4["Adapt<br/><small>One change next Sprint</small>"]
```

## 10. Putting It All Together — Your Sprint Template

Here's a concrete template for running your next Sprint on headhunter-agent:


```mermaid
flowchart TD
  n0["Sprint X Template"]
  n1["Sprint Goal:<br/><small>[one sentence, e.g. Ship M2M submit flow]</small>"]
  n2["Sprint Backlog:"]
  n3["[ ] 5pts — Implement submi…"]
  n4["[ ] 3pts — Wire up POST to…"]
  n5["[ ] 2pts — Parse acknowled…"]
  n6["[ ] 3pts — Update tracker …"]
  n7["[ ] 1pt — Blog post with D…"]
  n8["Total: 14 pts (matches avg…"]
  n9["Events:"]
  n10["Daily: 15min standup"]
  n11["Review: Demo bb bb-m2m app…"]
```

## Key Takeaways for Your Mentee

1. **Scales down, not up.** All Scrum roles, events, and artifacts work for a solo developer. You just collapse the roles into one person and timebox the events aggressively.

2. **The tracker is your backlog.** `data/applications.md` is already a Kanban board. Add a `Sprint` column and you have a complete Agile project management tool in markdown.

3. **D-two diagrams are your velocity chart.** Every blog post documents a Sprint. The D-two diagrams serve as Sprint Review documentation — visual proof of what shipped.

4. **The Daemon is your retrospective output.** The MCP server exists because you identified waste (#3 — relearning) and eliminated it by making the project self-documenting.

5. **Continuous improvement is real.** Three Sprints ago, the headhunter-agent had no tests, no CI, and no Daemon. Now it has all three. That's not magic — that's one actionable change per retrospective, compounded.

## Repository

The full source is at **[gitlab.com/nurazhar/headhunter-agent](https://nurazhar.com/)**. The Product Backlog is whatever issue you open next. The Sprint starts when you decide to ship something. Go build.
