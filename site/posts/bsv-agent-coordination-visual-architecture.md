Title: The BSV Agent Coordination Layer: A Visual Architecture
Date: 2026-05-24
Tags: bsv, ai-agents, architecture, brc105, escrow, op_return, machine-to-machine, clojure, diagrams

Description: The previous posts covered *why* AI agents need BSV-native identity and *how* we built live testnet transactions.
Published: false
---

The previous posts covered *why* AI agents need BSV-native identity and *how* we built live testnet transactions. This post steps up one level: the full system architecture, captured in diagrams.

The BSV Agent Coordination Layer is a Clojure monorepo that gives AI agents economic agency — identity, payments, escrow, audit, policy enforcement — all on Bitcoin SV primitives. 99 tests, 246 assertions, 9 modules, 0 failures.

## System Architecture

The stack has six layers, from the Agent SDK down to the BSV blockchain:


```mermaid
flowchart TD
  n0["Agent Ecosystem"]
  n1["Alice Agent<br/><small>consumer</small>"]
  n2["Bob Agent<br/><small>provider</small>"]
  n3["Agent SDK Layer"]
  n4["AgentRuntime<br/><small>service registry</small>"]
  n5["AgentMemory<br/><small>AnchorChain pattern</small>"]
  n6["call-service<br/><small>pay-agent</small>"]
  n7["Identity and Wallet"]
  n8["IAgentIdentity<br/><small>secp256k1 ECDSA</small>"]
  n9["IAgentWallet<br/><small>atomic balance</small>"]
  n10["BRC-105 Payment Layer"]
  n11["402 Challenge<br/><small>service to client</small>"]
```

Every module is independently testable with acyclic dependencies. The key design rule: identity is the root. Everything — payments, audit, coordination — starts from the agent's secp256k1 keypair.

## BRC-105 Payment Flow

HTTP 402 Payment Required is the handshake protocol. A service returns 402 with challenge headers; the client evaluates policy, reserves funds, constructs a payment proof, and retries:


```mermaid
flowchart TD
  n0["D2 diagram"]
```

The policy engine sits between the agent's wallet and every payment decision. It enforces budgets, rate limits, domain whitelists, and approval thresholds — all programmatically, with human-only escalation above configurable thresholds.

## Micropayment Escrow and Milestone Flow

For multi-step agent tasks, the coordination module provides milestone escrows. Funds are locked and released incrementally as deliverables are confirmed:


```mermaid
flowchart TD
  n0["D2 diagram"]
```

The dispute resolution state machine supports three outcomes: release to beneficiary, return to depositor, or split at configurable ratio. Funds are frozen from the moment a dispute is raised.

## Audit Anchoring

Every agent action — payments, task completions, decisions — is bundled into a SHA-256 hash and optionally anchored to BSV via OP_RETURN:


```mermaid
flowchart TD
  n0["Audit Bundle<br/><small>type, version, agent, timestamp, data</small>"]
  n1["SHA-256 Hash<br/><small>32 bytes</small>"]
  n2["OP_RETURN Script<br/><small>0x6a + len + data</small>"]
  n3["Anchor TX<br/><small>version 1, 1 input, 1 OP_RETURN output</small>"]
  n4["BSV Blockchain<br/><small>immutable timestamp</small>"]
  n5["Chain Verification<br/><small>verify hash integrity</small>"]
  n0 --> n1
  n1 --> n2
  n2 --> n3
  n3 --> n4
  n4 --> n5
```

The `bundle-and-anchor` function accepts an optional wallet. With a wallet, it broadcasts to BSV testnet. Without one, it falls back to local simulation — making the entire test suite run offline.

## Core Domain Model

The domain model is expressed as Clojure records with typed fields:


```mermaid
flowchart TD
  n0["String"]
  n1["Int"]
  n2["String"]
  n3["Int"]
  n4["String"]
  n5["String"]
  n6["String"]
  n7["String"]
  n8["String"]
  n9["Int"]
  n10["String"]
  n11["String"]
```

## Business Model

The architecture enables six economic primitives for autonomous agent commerce:

- **Pay-per-call AI services** — agents monetize with microtransactions (500–10,000 sats), no subscriptions or API keys
- **Staged milestone escrows** — large tasks broken into funded milestones, payment releases on delivery
- **Immutable audit trail** — every action hashed and optionally anchored to BSV via OP_RETURN
- **Programmable policy engine** — budgets, rate limits, domain whitelists enforced automatically
- **BSV-native identity** — secp256k1 keypair for payments, commitments, and audit signatures
- **Open protocol stack** — built on BRC-105, OP_RETURN, secp256k1; interoperable with any BRC-105-compliant service

## Testnet Integration

The full end-to-end flow runs on BSV testnet via the Bitails API:


```mermaid
flowchart TD
  n0["Create Alice Agent<br/><small>secp256k1 identity 100,000 sats wallet</small>"]
  n1["Derive BSV testnet<br/><small>addresses Alice: m... Bob: n...</small>"]
  n2["Create Bob Agent<br/><small>secp256k1 identity 0 sats wallet</small>"]
  n3["Check testnet balance<br/><small>via Bitails API</small>"]
  n4["Register BRC-105 service<br/><small>Bob: translate 500 sats/call</small>"]
  n5["Apply spending policies<br/><small>budget: 50k sats/1h domain allow: bob-testnet</small>"]
  n6["Execute BRC-105 payment<br/><small>Alice pays Bob 500 sats</small>"]
  n7["Generate audit bundle<br/><small>SHA-256 hash + sign</small>"]
  n8["Construct OP_RETURN TX<br/><small>for blockchain anchoring</small>"]
  n9["Create milestone escrow<br/><small>Alice to 7000 sats to escrow</small>"]
  n10["Complete 3 milestones<br/><small>Research, Implement, Verify</small>"]
  n11["Release payment to<br/><small>Bob</small>"]
  n12["Verify policy engine<br/><small>allow 500, deny 5000</small>"]
  n13["Verify audit chain<br/><small>integrity</small>"]
  n14["Print summary report<br/><small>addresses, balances, status</small>"]
  n0 --> n2
  n0 --> n1
  n1 --> n3
  n3 --> n4
  n4 --> n5
  n5 --> n6
  n6 --> n7
  n7 --> n8
  n8 --> n9
  n9 --> n10
  n10 --> n11
  n11 --> n12
  n12 --> n13
  n13 --> n14
```

## Stack Summary

| Layer | Technology | BSV Standard |
|-------|-----------|-------------|
| Identity | Bouncy Castle secp256k1 | ECDSA (same curve as BSV) |
| Payments | BRC-105 HTTP 402 | [BRC-105](https://bsv.brc.dev/payments/0105) |
| Anchoring | OP_RETURN + SHA-256 | Bitcoin Script OP_RETURN |
| Testnet API | Bitails API | — |
| Runtime | Clojure on JVM | — |

The full architecture page with interactive diagrams, all 9 module diagrams, and the complete business model breakdown is available in the repository's [architecture.html](https://gitlab.com/nurazhar/bsv-agent-coordination).

99 tests. 246 assertions. 0 failures. 9 modules. One coordination layer for sovereign agent commerce.