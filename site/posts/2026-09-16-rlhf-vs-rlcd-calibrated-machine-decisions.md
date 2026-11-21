Title: Stop Parsing Chat Output When You Need Machine Decisions
Date: 2026-09-16
Tags: rlcd, rlhf, llm, typesafe, agents, architecture
Description: RLHF pipelines parse uncalibrated chat text and fail softly to humans, while RLCD machines return typed enums with calibrated confidence that a deterministic gate can execute or escalate.

---

My night job failed at 2am on an extra comma. The model output looked right in staging, my parser accepted it, then production sent one more field and the whole chain paged a human.

That was the third time text prediction pretended to be a decision. I stopped trusting parsed chat that week and started demanding **calibrated decisions** with scores I could gate on.

## 1. The Two Paths Side By Side

Path A predicts the next token and hopes the text parses. Path B decides among typed options and tells you how sure it is.

| Stage | Path A: Legacy RLHF Flow | Path B: RLCD TypeSafe Machine Flow |
|---|---|---|
| Input | Input Prompt, free text | Structured Data Payload, typed input |
| Model | Dense LLM Decoder, next-token | RLCD Machine Model (Jev, a closed-action-set decider), typesafe |
| Output | Uncalibrated Text Stream, no scores | Confidence Vector and Typed Enum, 0.00 to 1.00 |
| Boundary | Regex / JSON Parse Hazard, brittle extract | Deterministic Gate / Threshold Evaluator |
| Exit | Human In The Loop / Soft Fail, manual | Automated Pipeline Action or Fallback Trigger |

The mechanical trade-off is simple: **next-token text prediction** optimizes for plausible language, while **calibrated machine decisions** optimize for executable outcomes with measured uncertainty.


```mermaid
flowchart LR
  subgraph legacy["Path A - Legacy RLHF"]
  a_prompt["Input Prompt<br/><small>free text</small>"]
  a_decoder["Dense LLM Decoder<br/><small>next-token</small>"]
  a_stream["Text Stream<br/><small>uncalibrated</small>"]
  a_parse["Parse Hazard<br/><small>regex / JSON</small>"]
  a_human["Human In Loop<br/><small>soft fail</small>"]
  end
  subgraph rlcd["Path B - RLCD Machine"]
  b_payload["Data Payload<br/><small>structured</small>"]
  b_jev["RLCD Machine Model<br/><small>Jev</small>"]
  b_vector["Confidence & Enum<br/><small>0.00-1.00</small>"]
  b_gate["Deterministic Gate<br/><small>threshold evaluator</small>"]
  b_action["Pipeline Action<br/><small>auto execute</small>"]
  end
  subgraph fallback["Fallback + Human"]
  b_fallback["Fallback Trigger<br/><small>escalate to human</small>"]
  end
  a_prompt -->|prompt| a_decoder
  a_decoder -->|tokens| a_stream
  a_stream -->|raw text| a_parse
  a_parse -.->|parse fails| a_human
  b_payload ==>|typed in| b_jev
  b_jev ==>|calibrated| b_vector
  b_vector ==>|scores + enum| b_gate
  b_gate ==>|high confidence| b_action
  b_gate -.->|low confidence| b_fallback
```

The viewer above is self-contained HTML with dark-mode toggle, pan and zoom, search, and guided views. Path A renders in warn security rose dashed tones, Path B renders in accent green emphasis tones. Three inline panels carry the argument: amber for text prediction, emerald for calibrated decisions, cyan for the guardrail.

## 2. The Typed Contract Machines Can Execute

Free text cannot be gated. Typed output with a score can. This is the entire RLCD boundary:

```typescript
interface RLCDDecision<T> {
  decision: T;
  confidenceScore: number; // Calibrated probability [0.00 to 1.00]
  executionBoundary: 'AUTONOMOUS_EXECUTE' | 'ESCALATE_TO_HUMAN';
  latencyMs: number;
}
```

Jev is the RLCD machine model: it emits only **typed enums** from a closed action set, each with a **calibrated score**, never free text.

Four fields do all the work. The **typed enum** `decision` restricts output to actions the pipeline implements. The **confidence vector** behind `confidenceScore` is calibrated, not a vibe. The **execution boundary** is derived, never guessed. The **latency budget** in `latencyMs` keeps slow judgments out of the fast path.

The gate itself is one pure function, so same scores plus same threshold equal same route on every run:

```typescript
const EXECUTE_THRESHOLD = 0.85;

function route<T>(out: RLCDDecision<T>): RLCDDecision<T>['executionBoundary'] {
  return out.confidenceScore >= EXECUTE_THRESHOLD
    ? 'AUTONOMOUS_EXECUTE'
    : 'ESCALATE_TO_HUMAN';
}
```

| Gate check | Verdict | Route |
|---|---|---|
| Typed enum valid and score above threshold | High confidence | `AUTONOMOUS_EXECUTE` to pipeline action |
| Enum unknown or score below threshold | Low confidence | `ESCALATE_TO_HUMAN` via fallback trigger |
| Parse would have been needed at all | Reject shape | Never reaches the gate |

## 3. Zero-Hallucination Guardrails That Hold At 2am

The software boundary acts strictly on high-confidence typed outputs and routes everything else to escalation. No regex, no JSON repair, no retry-the-prompt loop.

**Deterministic gate** means same scores plus same threshold equals same route, every run. **Threshold evaluator** means the policy lives in one function with tests, not scattered across prompts. **Fallback trigger** means low confidence is a first-class exit with an owner, not a silent default.

That night-comma failure disappears by construction. There is no comma to parse because there is no text to parse. Either Jev returns a known enum with a score I trust, or my pager gets a structured escalation with the vector attached:

```typescript
interface Escalation<T> {
  reason: 'LOW_CONFIDENCE' | 'UNKNOWN_ENUM';
  rejected: RLCDDecision<T>;
  scores: Record<string, number>;
  owner: string;
}
```

## 4. Key Takeaway

Parse text and you inherit its ambiguity, gate typed confidence and you inherit its certainty.
