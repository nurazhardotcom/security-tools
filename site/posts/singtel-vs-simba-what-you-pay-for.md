Title: Singtel vs Simba — What You Actually Pay For in a Fibre Plan
Date: 2026-06-28
Tags: singtel, simba, broadband, comparison, networking, infrastructure, d-two
Description: Why one ISP costs $42 and another costs $30 for 10Gbps, and what the price difference actually buys you.

---

On paper, Simba's 10Gbps at $29.99 looks unbeatable. Same speed as Singtel's 2Gbps at $42.02? The math writes itself.

But I switched from Simba back to Singtel and noticed zero difference in everyday speed. That's because over Wi-Fi, both plans deliver the same ~270 Mbps. The difference isn't speed — it's **everything else**.

## What You're Paying For


```mermaid
flowchart TD
  n0["Your Monthly Fee"]
  n1["Physical Network<br/><small>Submarine cables, fibre, data centres</small>"]
  n2["Overhead<br/><small>Billing, compliance, profit margin</small>"]
  n3["Peering & Transit<br/><small>Agreements with other networks</small>"]
  n4["Support Staff<br/><small>24/7 technicians, NOC</small>"]
  n0 --> n1
  n0 --> n3
  n0 --> n4
  n0 --> n2
```

Singtel spends heavily on all four. Simba minimizes the bottom three.

## The Network Difference


```mermaid
flowchart TD
  n0["Your Home<br/><small>HG8240T5</small>"]
  n1["Singtel OLT<br/><small>Low contention</small>"]
  n2["Singtel Backbone<br/><small>Own submarine cables 100K prefixes</small>"]
  n3["Direct Peering<br/><small>Google, Netflix, Akamai</small>"]
  n0 --> n1
  n1 --> n2
  n2 --> n3
```


```mermaid
flowchart TD
  n0["Your Home<br/><small>Generic ONT</small>"]
  n1["GPON Splitter<br/><small>24:1 oversubscription</small>"]
  n2["Buys Transit from<br/><small>Tier 1 providers</small>"]
  n3["Carrier-Grade NAT<br/><small>Shared public IP</small>"]
  n0 --> n1
  n1 --> n2
  n2 --> n3
```

### Contention Ratio

This is the hidden variable. A GPON port has finite capacity. The ISP decides how many homes share it.

| ISP | Contention | Peak Throughput per User |
|---|---|---|
| Singtel | Conservative (~8-12:1) | ~500+ Mbps |
| Simba | Aggressive (24:1) | As low as ~400 Mbps |

Simba themselves admit this in their support docs: *"a single 10Gbps port is shared by up to 24 users... the theoretical lowest speed at any time could be as low as ~400 Mbps."*

### CGNAT vs Public IP

Simba uses Carrier-Grade NAT. You share a public IPv4 address with other customers. This means:
- No port forwarding
- Can't host anything
- Some online games have NAT issues
- No remote access to your home network

Singtel gives you a dedicated public IP. You can run a server, access your NAS remotely, and your PS5 will have Open NAT.

### Support

Simba has basically no support. No hotline. If your internet goes down at 2 AM, you're waiting until someone reads your forum post. Singtel has 24/7 phone support and can dispatch a technician.

## The Real Question

Are you paying for **speed** or **reliability**?

For my use case (laptop on Wi-Fi), both deliver the same speed. But I value the public IP, the peace of mind that it just works, and knowing that if something breaks, it gets fixed.

If you're on a tight budget and don't care about any of that, Simba works fine most of the time. Just know what you're trading away for that $12/month savings.

*Related: [Transit vs Peering — The Economics of Internet Connectivity](./transit-vs-peering)*
