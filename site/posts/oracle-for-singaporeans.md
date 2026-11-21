Title: Design Constraints for a National-Scale Career AI
Date: 2026-06-24
Tags: singapore, ai, governance, policy, glm, singpass, architecture
Description: A centralized career-guidance AI over Singpass identity and labor-market data is technically feasible — here is the stack, and the auditability, compute, and output-governance constraints that shape the design.

---

The technology to give every Singaporean a personalized career
optimizer—trained on local labor data, tuned to local industries, accessible
via Singpass—is sitting on the table, **production-ready**, improving every
second.

Consider the design exercise: **fork an open-weight MoE model, fine-tune it
on Singapore's labor market, hook it into Singpass identity, and let every
citizen walk up to a centralized Oracle and ask "What should I do next?"**

The stack works on paper. The interesting part is the constraints.

## The Stack Is Ready

GLM 5.2 just dropped: 753B parameters, Mixture-of-Experts, IndexShare
optimization, and a 1-million-token context window. That's enough capacity
to ingest every SkillsFuture course catalog, every industry manpower report,
every JOBSTREET posting, and every MTI sector brief—and still have room for
a citizen's full conversation history.

AI Singapore already works in this sandbox with SEA-LION v4.5, adapting
global open bases into regionally aware systems. The institutional muscle
exists. The infrastructure patterns exist. The open-weight model exists.

The technical path is not speculative:

| Layer | What | How |
|---|---|---|
| Model | Fork GLM 5.2, MoE | Fine-tune on SG labor corpus |
| Identity | Singpass OAuth | Every citizen gets one session |
| Data | SkillsFuture, IRAS, MOM, MTI | Real-time feeds, not static PDFs |
| Inference | Self-hosted H100/H200 cluster | IMDA's National LLM Programme budget |
| Surface | Web + WhatsApp + Telegram | Zero-friction access for all ages |

## Three Design Constraints

### 1. The Stochastic Execution Problem

Public-sector decisions run on deterministic logic. A policy is defensible
because it follows an audited flowchart: *If X, apply subsidy Y.*

Routing an entire population's career transitions through a 753B MoE
architecture means introducing non-deterministic execution at national
scale. If the Oracle tells two identical engineers different things because
of an emergent token alignment quirk, that outcome needs a paper trail and
a clear node of accountability — which is why deterministic review layers
stay in the design. Auditability isn't optional at national scale; it's the
first constraint.

### 2. The Compute Sovereignty Tax

Self-hosting a model of this footprint is expensive. An FP8 checkpoint of
GLM 5.2 consumes roughly 860GB of VRAM, requiring dense H100 or H200
clusters just to sustain reasonable inference throughput for millions of
concurrent users.

At this footprint, compute is a budgeted national resource, not an open
utility. Any deployment plan has to answer the capacity question first —
dedicated clusters, shared national infrastructure, or a hybrid — before a
single citizen query is served.

### 3. The Truth Problem

An **unvarnished Oracle** optimized for pure efficiency would inevitably output
truths that break the national narrative.

If the model analyzes real-time production data and concludes that a
specific local industry is mathematically terminal, its advice to a
40-year-old worker logging in via Singpass might be:

> *"Stop spending your SkillsFuture credits on these courses. Your job
> category will be automated out of existence in 18 months. Maximize
> capital preservation immediately."*

An output-governance layer has to sit between raw model output and citizen
delivery — reviewing high-stakes guidance for accuracy, tone, and alignment
with published policy before it ships. Unreviewed generative output at
national scale is a design choice, and it is the wrong one.

## The Adoption Constraint

The remaining constraint is organizational, not technical. A centralized
Oracle changes how guidance work gets done — roles shift from producing
advice artifacts to supervising, auditing, and improving the system that
produces them.

That transition is a change-management program with its own budget,
timeline, and success metrics. Designs that ignore it stay on the
whiteboard; designs that plan for it ship.

The tech is here. It keeps improving every second. The stack is the easy
part — the constraints are the design.

---

*This post was distilled from a conversation with Gemini about the
architectural gap between what Singapore's labor machinery could be and
what it is. The GLM 5.2 reference is current as of June 2026.*
