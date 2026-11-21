Title: Transit vs Peering — The Economics of Internet Connectivity
Date: 2026-06-28
Tags: networking, transit, peering, bgp, infrastructure, economics, d-two
Description: Why some networks pay each other and others exchange traffic for free.

---

Every network on the internet needs to reach every other network. There are two ways to do it: **transit** (paying for access) or **peering** (exchanging for free).

## Transit — Paying for the Internet

When an ISP buys transit, they pay a larger network (usually a Tier 1) to carry their traffic to destinations they can't reach directly.

It works like a utility: you pay a monthly fee based on port speed or bandwidth usage, and the upstream provider handles the rest.


```mermaid
flowchart TD
  n0["Small ISP<br/><small>(Simba, for example)</small>"]
  n1["Tier 1 Provider<br/><small>(Hurricane Electric, NTT)</small>"]
  n2["Server in Europe"]
  n3["Server in US"]
  n4["Server in Japan"]
  n0 --> n1
  n1 --> n2
  n1 --> n3
  n1 --> n4
```

Simba doesn't own submarine cables or have global backbone infrastructure. They pay Tier 1 providers (like Hurricane Electric, NTT, or Telia) to carry their traffic overseas. Every byte that leaves Simba's network costs them money.

## Peering — Trading Traffic for Free

Peering is when two networks agree to exchange traffic without money changing hands. Why would a large network peer for free? Because it benefits both sides.


```mermaid
flowchart TD
  n0["Singtel Network"]
  n1["Google Network"]
  n2["SGIX (Exchange Point)"]
```

Singtel peers with Google: Singtel customers get fast YouTube, Google offloads transit costs. Both win.

The general rule: if traffic between two networks is roughly balanced in volume, they peer for free. If one network sends much more than it receives, the other may demand payment.

## The Economic Difference


```mermaid
flowchart TD
  n0["Cost per bit"]
  n1["Transit<br/><small>Pay per Mbps ~\$1-5/Mbps</small>"]
  n2["Peering<br/><small>Free (one-time port cost)</small>"]
  n3["Network Size"]
```

A network that:
- **Peers a lot** has low marginal cost for traffic. Their only cost is the physical port at the exchange.
- **Buys transit** pays for every Mbps. More traffic = more money.

This is why Singtel (peers with everyone) can offer generous bandwidth while Simba (buys transit) has tighter margins.

## The Settlement-Free Peering Club

The Tier 1 networks (see my earlier post) are defined by this: they peer with every other Tier 1 for free and never buy transit from anyone. They're the top of the pyramid — everyone below them pays.


```mermaid
flowchart TD
  n0["Tier 1 Networks<br/><small>Peer with each other for free</small>"]
  n1["Large Tier 2<br/><small>Peer with Tier 1s, peer with content</small>"]
  n2["Small Tier 2<br/><small>Peer locally, pay for international</small>"]
  n3["Tier 3 Resellers<br/><small>Pure transit customers</small>"]
```

## Why This Matters for You

When you visit a website:

1. **If the content is cached locally** (Google, Netflix, Akamai) — the ISP peers directly or via SGIX. No transit cost. Fast.
2. **If the content is overseas on a peered network** — still fast, no transit cost.
3. **If the content is on a network the ISP has no peering with** — transit cost incurred. Traffic goes through a Tier 1.

For popular content, premium ISPs (Singtel, StarHub) peer directly. Budget ISPs (Simba) handle most traffic via transit.

The difference for you is negligible for everyday browsing. But during peak hours, transit-heavy ISPs can feel the pinch as their purchased bandwidth runs thin while peered ISPs hum along unaffected.

*Related: [Tier 1 and Tier 2 Networks Explained](./tier-1-2-networks-explained)*
