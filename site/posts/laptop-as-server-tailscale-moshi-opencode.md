Title: My Laptop Is My Server Now: opencode on Android Over Tailscale
Date: 2026-09-10
Tags: cachyos, tailscale, mosh, tmux, opencode, android, homelab, incident
Description: How I turned a CachyOS laptop into a zero-cost remote server for opencode on Android — and the one privileged command that killed my KDE session.

---


```mermaid
flowchart TD
  moshi["Moshi<br/><small>primary client</small>"]
  termux["Termux<br/><small>fallback SSH</small>"]
  tailnet["Tailnet<br/><small>100.x.y.z, no open ports</small>"]
  sshd["sshd<br/><small>key-only, no root</small>"]
  mosh["mosh<br/><small>roams across networks</small>"]
  tmux["tmux work<br/><small>persistent session</small>"]
  opencode["opencode<br/><small>agent, inside tmux</small>"]
  hook["moshi-hook<br/><small>approvals and diffs</small>"]
  gitlab["GitLab<br/><small>backup truth</small>"]
  moshi --> tailnet
  termux -->|fallback attach| tailnet
  tailnet --> sshd
  sshd --> mosh
  mosh --> tmux
  tmux --> opencode
  opencode -->|events| hook
  opencode -->|commit and push| gitlab
```

I wanted my coding agent in my pocket. Not a VPS bill, not a laggy remote desktop — just my laptop, my phone, and the same terminal session on both ends. So I turned my CachyOS laptop into a server I can reach from anywhere.

## The shape of it

The whole stack is off-the-shelf parts: **Tailscale** for the private network, **OpenSSH** hardened to keys only, **mosh** so typing survives network switches, **tmux** so the agent outlives my phone screen, and **moshi-hook** for phone-native approvals and diffs. Moshi is the primary client on Android; Termux is the emergency fallback. **GitLab** is the backup truth — the live truth is the tmux session.

| Layer | Choice | Why |
|---|---|---|
| Network | Tailscale free tier, P2P mesh | No public IP, no port-forward, nothing to scan |
| Shell | OpenSSH, key-only, no root login | No passwords to brute-force |
| Roam | mosh over the tailnet | Survives sleep, IP change, app kills |
| Persist | tmux `work` session | Agent keeps running when the phone sleeps |
| Phone UX | Moshi plus moshi-hook | Approvals, diffs, notifications |
| Backup | GitLab per-project repos | Live in tmux, durable in git |

## What we rejected, and why


```mermaid
flowchart TD
  need["Reach opencode from phone"]
  rdp["RDP sharing<br/><small>heavy, bad TUI</small>"]
  pubssh["Public SSH<br/><small>exposed, zero gain</small>"]
  vps["Rent a VPS<br/><small>rent, data leaves</small>"]
  mesh["Mesh plus tmux<br/><small>free and persistent</small>"]
  need --> rdp
  need --> pubssh
  need --> vps
  need -->|chosen| mesh
```

**RDP** gives pixels where a terminal is needed. A **public SSH port** paints a target on the internet for no benefit. A **VPS** only makes sense when the laptop cannot stay on. The mesh won on every axis that mattered: cost, attack surface, and session continuity.

I also evaluated NetBird (same mesh job, fully self-hostable — my second choice) and Pangolin (a hub-and-spoke proxy that needs its own public server, so every byte bottlenecks through a box I'd have to rent — wrong tool here).


```mermaid
flowchart TD
  phone["Phone"]
  p2p["Direct peer path<br/><small>WireGuard</small>"]
  hub["Rented hub<br/><small>public IP plus domain</small>"]
  laptop["Laptop<br/><small>no public IP needed</small>"]
  tunnel["Outbound tunnel<br/><small>proxy path back</small>"]
  phone --> p2p
  p2p --> laptop
  phone -->|via hub| hub
  hub --> tunnel
  tunnel --> laptop
```

## The two-privilege rule

This is the part I'd defend in front of any security reviewer. All setup scripts live reviewed in a repo. They split into two classes: **human-sudo-once** (package install, service enable, firewall — I type the password in my own terminal) and **agent-safe userspace** (tmux, git, checks — no privilege at all).


```mermaid
flowchart LR
  subgraph human["Human terminal"]
  human["Human<br/><small>types sudo password</small>"]
  install["Install packages<br/><small>tailnet plus shell</small>"]
  enable["Enable services<br/><small>ssh plus tunnel</small>"]
  phonekey["Phone key<br/><small>per-device ed25519</small>"]
  docker["Leave docker group<br/><small>one sudo command</small>"]
  end
  subgraph agent["Agent runtime"]
  agent["Agent<br/><small>same UID, no sudo</small>"]
  work["Daily work<br/><small>tmux plus git</small>"]
  audit["Audit<br/><small>keys plus services</small>"]
  end
  subgraph guard["Guardrails"]
  deny["Denylist<br/><small>draft, schema pending</small>"]
  end
  human ==> install
  install ==> enable
  enable --> phonekey
  agent --> work
  work --> audit
  deny -->|constrains| work
  audit -.->|flagged| docker
```

Proof the boundary holds: my agent shell literally cannot sudo — it fails with `a terminal is required to read the password`. The agent also gets an audited footprint: I review `authorized_keys`, user services, and tailnet devices on a schedule, and a permission denylist is drafted (its config schema is still unverified, so it stays out of the deployed path until confirmed).

Two findings from that audit are worth naming honestly. My account is still in the **docker group**, which is root-equivalent without sudo — leaving it is one sudo command and sits on my list, not done yet. And the phone key is not installed yet, so remote approvals wait on pairing: the hook daemon serves locally today and the phone step is last.

## The command that killed my desktop

Then I made my own incident. Buried in my one-paste setup block was `systemctl restart systemd-logind` — meant to apply a lid-switch config. The evidence is timestamped:


```mermaid
sequenceDiagram
  participant human
  participant logind
  participant kwin
  participant greeter
  human->>logind: 13:56:47 restart logind
  logind->>kwin: revoke devices, same second
  kwin->>greeter: DRM denied loop
  greeter->>human: re-login fails
  human->>logind: 14:00:31 reboot
  logind-->>kwin: fresh state
  kwin-->>human: session active
```

| Time | Event |
|---|---|
| 13:56:47 | `restart systemd-logind` executes |
| 13:56:47 | `kwin_wayland: not in control of this session` on every input device |
| 13:57–14:00 | DRM permission loop, desktop unresponsive, kicked to greeter, re-login fails |
| 14:00:31 | Reboot — fresh session, fully recovered |

Restarting the login manager while a Wayland session holds the GPU revokes its devices permanently — the compositor never recovers. The config itself was harmless; only the restart was destructive. The fix: drop-in files apply on **next reboot**, guardrail comments in every script forbid restarting session services, and the incident is documented with logs so I never re-learn it.

## How the phone connects


```mermaid
sequenceDiagram
  participant moshi
  participant tailnet
  participant sshd
  participant mosh
  participant tmux
  participant opencode
  moshi->>tailnet: open tailnet host
  tailnet->>sshd: WireGuard handshake
  moshi->>sshd: ed25519 key auth
  sshd->>mosh: bootstrap UDP session
  mosh->>tmux: attach work
  tmux-->>opencode: agent resumes
```

One tap attaches the same session the desk uses — no duplicate agent process per device. And when the phone switches networks mid-thought, the session roams instead of dying:


```mermaid
sequenceDiagram
  participant phone
  participant mosh
  participant tmux
  participant plain
  phone->>mosh: WiFi to mobile data
  mosh->>tmux: session roams
  tmux-->>phone: uninterrupted agent
  phone->>plain: same network switch
  plain->>tmux: connection reset
  tmux-->>phone: reattach required
```

## Threat model, stated plainly

The agent runs as my UID, so it already stands inside every door my user can open — sudo or no sudo. No diagram could survive the validator for this fan-out, so here it is as a table, which is the honest format for it:

| Surface | Status today | Control |
|---|---|---|
| SSH private key | Readable by agent | Phone gets its own per-device key, revoked independently |
| API keys in agent config | Readable by agent | Scoped keys, minimal permissions, rotation on suspicion |
| `authorized_keys` | Writable (backdoor risk) | Scheduled audit, currently empty — phone key goes here last |
| User systemd services | Writable (persistence risk) | Scheduled service review |
| Docker socket | Root-equivalent, still a member | **Open:** leave group via one sudo command |

## Backup loop


```mermaid
flowchart LR
  subgraph laptop["Laptop session"]
  work["tmux work<br/><small>live truth</small>"]
  edit["Edit with agent<br/><small>inside tmux</small>"]
  commit["Commit<br/><small>milestone</small>"]
  hook["moshi-hook<br/><small>serves diffs</small>"]
  end
  subgraph remote["GitLab remote"]
  push["Push<br/><small>session end</small>"]
  review["Review diff<br/><small>hook viewer</small>"]
  end
  work ==> edit
  edit ==> commit
  commit ==> push
  push --> review
  review -->|next session| work
  hook -->|diffs| review
```

Work live in tmux, commit at milestones, push at session end, review diffs through the hook viewer. Git is the backup, not the transport — nobody push-pulls per keystroke.

## Before and after

| Area | Before | After |
|---|---|---|
| Remote access | None — desk only | Recipe ready, key install is the last human step |
| Agent continuity | Dies with the terminal | tmux survives sleep and phone reboots |
| SSH | Disabled | Key-only drop-in on disk, per-device keys |
| Hook daemon | Missing | Serves locally, remote unlocks on pairing |
| Secrets | Standing access everywhere | Scoped keys, audit scheduled, two steps left |
| Power | Sleeps whenever | Lid locks (never suspends) on AC, services autostart |
| Backup | Live files only | tmux is live truth, GitLab is backup truth |

No VPS bill. No open ports. No custom daemons. Just packaged tools, a privilege boundary that holds, two human steps left, and one incident I will not repeat.
