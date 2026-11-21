Title: How Submarine Cables Made Tiny Singapore a Global Internet Hub
Date: 2026-06-28
Tags: submarine-cables, singapore, networking, infrastructure, d-two
Description: Why a city-state of 5.6 million became one of the most connected places on earth.

---

There are 28 submarine cables landing in Singapore, with another 13 on the way. That's more than most entire continents. How did a city-state smaller than most metropolitan areas become a global internet node?

## **It Started** in 1870

Singapore's role as a communications hub predates the internet by over a century. The first submarine telegraph cable landed here in 1870, connecting London to Australia via India and Singapore. The British Empire needed a relay point between the **Indian Ocean** and the South China Sea, and Singapore sat right at the chokepoint.


```mermaid
flowchart TD
  n0["Indian Ocean"]
  n1["Singapore"]
  n2["South China Sea"]
  n3["East Asia (China, Japan, K…"]
  n4["Middle East, Europe, Africa"]
  n5["Australia, New Zealand"]
```

This hasn't changed in 150 years. The technology evolved from telegraph to fibre optic, but the geography stayed the same.

## Why Singapore and **Not Jakarta** or Kuala Lumpur?

Three reasons:

### 1. Regulatory Stability

Submarine cables are critical infrastructure. A single cut can disrupt a country's entire internet. Cable owners want to land them in jurisdictions that are:
- Stable jurisdiction (no coups, no wars)
- Legally predictable (clear property rights)
- Geologically safe (no earthquakes, no tsunamis)

Singapore scores highly on all three. Regional alternatives vary on seismic exposure and regulatory predictability, which is why landing decisions weigh those dimensions explicitly.


```mermaid
flowchart TD
  n0["Cable Owners<br/><small>(Google, Meta, Telcos)</small>"]
   n1["Regulatory Stability"]
  n4["Business Environment"]
  n2["Legal Framework"]
  n3["Geological Safety"]
  n0 --> n1
  n1 --> n2
  n2 --> n3
  n3 --> n4
  n4 --> n0
```

### 2. Neutral Territory

Singapore offers carrier-neutral peering and a predictable rule of law. For cable owners, landing where interconnection policy is stable and non-discriminatory lowers long-term route risk — openness and neutrality make it a safe choice.

### 3. Government Strategy

Starting in the 1990s and accelerating with the Digital Connectivity Blueprint, Singapore actively courted cable landings. The Infocomm Media Development Authority (IMDA):
- Streamlined landing permits
- Invested in data centre infrastructure
- Created the Singapore Internet Exchange (SGIX)
- Offered tax incentives for content providers to host locally

This strategy worked. Google, Netflix, Amazon, and Microsoft all have data centres in Singapore, which means content is served locally instead of traversing undersea cables.


```mermaid
flowchart TD
  n0["You in Singapore"]
  n1["AWS Region<br/><small>Singapore</small>"]
  n2["Google Data Centre<br/><small>Singapore</small>"]
  n3["Netflix Open Connect<br/><small>Singapore</small>"]
  n0 --> n2
  n0 --> n3
  n0 --> n1
```

Without local caches, your Netflix request would travel to Hong Kong or Japan and back. With local servers, it stays entirely within Singapore.

## The Result


```mermaid
flowchart TD
  n0["Singapore<br/><small>28 cables (13 more planned)</small>"]
  n1["Australia<br/><small>Sydney, Perth</small>"]
  n2["Asia<br/><small>Japan, China, India</small>"]
  n3["Europe<br/><small>via Middle East</small>"]
  n4["Middle East<br/><small>via India Ocean</small>"]
  n5["United States<br/><small>via Guam & Hawaii</small>"]
  n0 --> n2
  n0 --> n1
  n0 --> n4
  n0 --> n5
  n0 --> n3
```

Singtel is the biggest beneficiary of this. They own or co-own many of these cables, sell transit to half of Southeast Asia, and have amassed 100,000 IP prefixes — 10x more than any neighbour. The tiny island is the region's internet landlord.

## Why This Matters for Your Connection

When you load a website as a Singtel customer:
1. Your request travels over fibre to the exchange (~1ms)
2. If the content is cached in Singapore (Google, Netflix), it's served locally
3. If not, it goes via one of 28 submarine cables to the destination
4. The path is short, well-provisioned, and has multiple redundancies

That's why your ping to Google DNS is 4ms. You're living on top of one of the best-connected pieces of land on earth.

*Related: [SGIX and Internet Exchanges — Where Networks Meet](./sgix-and-internet-exchanges)*
