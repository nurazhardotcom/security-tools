Title: Why I Stayed on X11 for AMD Laptop Dev in 2026
Date: 2026-07-16
Tags: x11, wayland, amd, linux, kde, display-server
Description: My AMD Barcelo laptop runs X11. Not because I'm stubborn — because the display server choice is a practical trade-off, not a matter of loyalty. Here's the real constraint matrix.

---

Not because I don't know Wayland exists. Not because I'm "afraid of change." Because the constraint matrix for **my hardware + my workflow** resolves to X11.


```mermaid
flowchart TD
  n0["AMD Barcelo APU<br/><small>(Ryzen 7 7730U, Vega 7)</small>"]
  n1["Dev: terminal, browser, ed…<br/><small>No gaming, no touch, no HDR</small>"]
  n2["AMDGPU driver + Wayland =<br/><small>GPU process crash (error 1002)</small>"]
  n3["AppImage/Electron apps =<br/><small>no window on Wayland (extracted)</small>"]
  n4["Fractional scaling 125% =<br/><small>blurry on X11, native on Wayland</small>"]
  n5["Stay on X11<br/><small>for now</small>"]
```

---

## The Hardware Reality

**AMD Barcelo (Ryzen 5000 series, Vega 7 iGPU)** sits in an awkward spot:

- Old enough that the mainline kernel's DMCUB firmware interface regressed (kernel 7.0.12 blank screen, fixed with `amdgpu.dc=0`)
- New enough that `xf86-video-amdgpu` on X11 works flawlessly
- Wayland support exists but the **AMDGPU + Mesa + KWin Wayland** stack has a persistent GPU process crash on this generation (error code 1002, "GPU process isn't usable")


```mermaid
flowchart TD
  n0["Ryzen 5000 / Vega 7<br/><small>(Barcelo APU)</small>"]
```

I documented the DMCUB regression [here](/cachyos-kernel-7-blank-screen-amdgpu-dmcub). The same hardware that needs `amdgpu.dc=0` on kernel 7.x for X11 to boot *also* crashes the Wayland compositor's GPU process. Two different code paths, same root cause: **AMD's display firmware interface changed, and the open-source stack hasn't fully caught up for this generation**.

---

## The Workflow Reality

I develop. That's it.


```mermaid
flowchart TD
  n0["Daily driver<br/><small>(16\</small>"]
```

**No gaming. No touchscreen. No HDR. No multi-monitor hotplug dance.** Just a laptop display at 100% scaling (or 125% if my eyes are tired).

---

## What I Lose on X11

| Feature | X11 | Wayland | My Impact |
|---------|-----|---------|-----------|
| **Fractional scaling (125%, 150%)** | Blurry (bilinear upscale) | Native per-monitor | Low — I'm fine at 100% or 200% |
| **Touchpad gestures** | libinput only (basic) | KWin native (smooth 3-4 finger) | Low — I use keyboard shortcuts |
| **Per-monitor DPI** | Global only | Per-output | Zero — single monitor |

| Feature | X11 | Wayland | My Impact |


| Feature | X11 | Wayland | My Impact |


| Feature | X11 | Wayland | My Impact |

| Feature | X11 | Wayland | My Impact |
|---------|-----|---------|-----------|
|---------|-----|---------|-----------|
| Feature | X11 | Wayland | My Impact |
|---------|-----|---------|-----------|
|---------|-----|---------|-----------|
| Feature | X11 | Wayland | My Impact |

| Feature | X11 | Wayland | My Impact |
|---------|-----|---------|-----------|
|---------|-----|---------|-----------|
|---------|-----|---------|-----------|
| **Tear-free compositing** | Compositor-dependent | Mandatory, frame-perfect | Low — KWin X11 compositor is solid |
| **App isolation** | None (any app sees all input) | Native (wayland-protocols) | Low — trusted apps only |
| **HDR** | No | Yes (KWin 6+) | Zero — SDR content only |
| **VRR / adaptive sync** | Limited | Full support | Zero — 60Hz panel |

---

## What I Gain on X11

| Feature | Reality |
|---------|---------|
| **AppImage/Electron apps work** | Freebuff Desktop, Slack, Discord, VS Code — no `--ozone-platform` hacks |
| **No GPU process crashes** | The compositor doesn't own GPU; apps do |
| **Remote X forwarding** | `ssh -X` still works for headless boxes |
| **Mature tooling** | `xrandr`, `xinput`, `xdotool`, `wmctrl` — 30 years of scripts |
| **Stable ABI** | NVIDIA/AMD proprietary drivers target X11 first |
| **No "which protocol?" confusion** | One display server, one protocol |

---

## The Coordination Layer

This isn't just tech. The **X11 vs Wayland** divide maps to real human incentives:


```mermaid
flowchart TD
  n0["Employer of Wayland authors<br/><small>(Simon, Jonas, Pekka) Controls: GNOME, Fedora…</small>"]
  n1["Invested in Mir (failed)<br/><small>Pivoted to Wayland Controls: Ubuntu, Snap</small>"]
  n2["Steam Deck runs Wayland<br/><small>(Gamescope/KWin) Funds: Gamescope, vkBasalt</small>"]
  n3["Mesa/amdgpu devs<br/><small>Prioritize: where users are (Steam Deck = Way…</small>"]
  n4["Proprietary driver<br/><small>Supports both Drags feet on GBM/Wayland</small>"]
  n5["Arch/Fedora/Ubuntu<br/><small>Default to Wayland now X11 = 'legacy'</small>"]
```

**Red Hat employs the Wayland core authors.** They control GNOME, Fedora, RHEL. Wayland isn't "community consensus" — it's **Red Hat's platform strategy**. Canonical followed after Mir failed. Valve adopted Wayland for Steam Deck because Gamescope (their compositor) needs direct GPU access without X11 overhead.

AMD's Mesa developers prioritize where the volume is: **Steam Deck = Wayland**. NVIDIA protects their proprietary driver moat — they implemented EGLStreams first, dragged feet on GBM, now support Wayland reluctantly.

Distros default to Wayland because **supporting two display servers doubles the bug surface**. "Legacy" is a business decision, not a technical verdict.

---

## My Decision Matrix


```mermaid
flowchart TD
  n0["X11 vs Wayland for ME<br/><small>(July 2026)</small>"]
  n1["8.3 / 10"]
  n2["5.5 / 10"]
```

---

## When I'll Switch

I'll move to Wayland when **one** of these flips:

1. **AMDGPU + Mesa + KWin Wayland** stops crashing on Barcelo (error 1002 fixed upstream)
2. **AppImage/Electron** apps create windows natively on Wayland without `--ozone-platform=wayland` hacks
3. I get a **HiDPI external monitor** (150% scaling needed)
4. **Touchpad gestures** become essential to my workflow

Until then, X11 on KDE Plasma is the **boring, stable choice**. The display server should be invisible. On my hardware, Wayland makes itself visible — crashes, missing windows, broken AppImages. X11 stays invisible.

---

*Hardware: AMD Ryzen 7 7730U (Barcelo, 1002:15e7), 16GB DDR5, 1TB NVMe. CachyOS April 2026. linux-cachyos 7.1.3-2. KDE Plasma 6.7.2. Mesa 24.1.4. X11 session (KWin_X11).*
