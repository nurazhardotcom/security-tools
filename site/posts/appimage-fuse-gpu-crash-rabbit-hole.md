Title: Debugging the AppImage/FUSE/GPU Launch Failure on AMD
Date: 2026-07-16
Tags: appimage, fuse, electron, amd, gpu, debugging, linux
Description: Freebuff Desktop (an Electron AppImage) wouldn't launch on my AMD laptop. Three hours later: FUSE missing, extracted AppImage bug, Wayland GPU crash, X11 fallback. Here's the full autopsy.

---

I wanted the Freebuff Desktop GUI. It's an Electron app distributed as an AppImage. Should be simple: download, `chmod +x`, run.

Three hours later I understood **AppImage internals, FUSE, Electron's ozone platforms, AMDGPU driver bugs, and why extracted AppImages have a latent window-creation bug**.


```mermaid
flowchart TD
  n0["Freebuff Desktop<br/><small>AppImage download ~153 MB</small>"]
```

---

## Step 1: The FUSE Requirement

AppImages are **read-only squashfs filesystems** that mount via FUSE (Filesystem in Userspace) at runtime.


```mermaid
flowchart TD
  n0["AppImage = squashfs + ELF …"]
```

**My system had no `fuse2` package.** Arch/CachyOS doesn't install it by default.

```bash
$ ./freebuff.AppImage --no-sandbox
dlopen(): error loading libfuse.so.2
AppImages require FUSE to run.
```

Fix: `sudo pacman -S fuse2`

---

## Step 2: The Mounted AppImage Runs But No Window

With FUSE installed, the AppImage mounts and runs:

```bash
$ ./freebuff.AppImage --no-sandbox
[orchestrator] Freebuff Desktop orchestrator on http://localhost:36967
[orchestrator] Open projects: 0 thread(s) across 1 project(s)
```

**The backend (orchestrator) starts. The Electron frontend (window) never appears.**

No error. No crash. Just... no window.

---

## Step 3: Extraction — The Standard Debug Path

AppImages support `--appimage-extract` to unpack the squashfs:

```bash
$ ./freebuff.AppImage --appimage-extract
$ cd squashfs-root
$ ./@codebufffreebuff-desktop --no-sandbox
```

Now I see the **real crash**:


```mermaid
flowchart TD
  n0["GPU process launch failed:<br/><small>error_code=1002</small>"]
```

**This is a known AMDGPU + Wayland + Electron issue.** The GPU process sandbox initialization fails on Vega 7 (Barcelo) with the current Mesa/amdgpu stack on Wayland.

---

## Step 4: Switch to X11 — Same Crash

I logged out, selected "Plasma (X11)" at SDDM, logged in. Same crash:

```bash
$ ./@codebufffreebuff-desktop --no-sandbox --ozone-platform=x11
[ERROR:gpu_process_host.cc(976)] GPU process launch failed: error_code=1002
```

**X11 doesn't fix the GPU process crash** because Electron's GPU process is separate from the display server. The crash happens in `gpu-process` sandbox initialization, before any Wayland/X11 connection.

---

## Step 5: Force Software Rendering

```bash
$ ./@codebufffreebuff-desktop \
  --no-sandbox \
  --disable-gpu \
  --disable-software-rasterizer \
  --no-zygote \
  --ozone-platform=x11
```

Output:
```bash
[orchestrator] Freebuff Desktop orchestrator on http://localhost:41849
[orchestrator] Open projects: 0 thread(s) across 1 project(s)
[updater] APPIMAGE env is not defined, current application is not an AppImage
[94269:0716/084735.787300:ERROR:network_service_instance_impl.cc(613)] Network service crashed, restarting service.
[94269:0716/084735.796301:ERROR:zygote_communication_linux.cc(297)] Failed to send GetTerminationStatus message to zygote
[94269:0716/084735.797492:ERROR:zygote_communication_linux.cc(297)] Failed to send GetTerminationStatus message to zygote
[94269:0716/084735.800769:ERROR:gpu_process_host.cc(976)] GPU process launch failed: error_code=1002
[94269:0716/084735.801265:ERROR:gpu_process_host.cc(976)] GPU process launch failed: error_code=1002
[FATAL:gpu_data_manager_impl_private.cc(423)] GPU process isn't usable. Goodbye.
```

**Still crashes** — `--disable-gpu` disables *renderer* GPU, but the **GPU process** (separate process for WebGL, video decode, etc.) still tries to launch.

---

## Step 6: The Extracted AppImage Bug — Missing `APPIMAGE` Env

The orchestrator starts, but **no Electron window**. I notice this line:

```bash
[updater] APPIMAGE env is not defined, current application is not an AppImage
```

The **AppImage runtime sets `APPIMAGE=/path/to/appimage`** when mounting. The extracted binary checks this env var to know "I'm running from an AppImage."

Without it, Electron's internal logic for "where are my resources?" breaks silently.


```mermaid
flowchart TD
  n0["AppImage mounts via FUSE<br/><small>→ sets APPIMAGE=/tmp/.mount_xxx/freebuff.AppI…</small>"]
  n1["Runs from ~/squashfs-root/<br/><small>→ NO APPIMAGE env var</small>"]
```

```bash
$ export APPIMAGE=~/Applications/freebuff.AppImage
$ ./@codebufffreebuff-desktop --no-sandbox --disable-gpu --no-zygote
[orchestrator] Freebuff Desktop orchestrator on http://localhost:33777
[orchestrator] Open projects: 0 thread(s) across 1 project(s)
[updater] Checking for update
[updater] Generated new staging user ID: f3755d65-4b5b-5ca7-ac04-35d5e4a9e27a
# WINDOW APPEARS ✅
```

---

## The Complete Failure Chain


```mermaid
flowchart TD
  n0["Freebuff Desktop<br/><small>on AMD Barcelo (CachyOS, KDE)</small>"]
```

---

## The Root Causes (All Three)

| Layer | Root Cause | Fix |
|-------|------------|-----|
| **Distribution** | `fuse2` not installed by default on Arch/CachyOS | `sudo pacman -S fuse2` |
| **Hardware + Driver** | AMDGPU + Vega 7 + Electron GPU process sandbox fails on Wayland (error 1002) | `--disable-gpu --no-zygote` + X11 session |
| **AppImage Design** | Extracted binary requires `APPIMAGE` env var for resource resolution | `export APPIMAGE=/path/to.AppImage` |

---

## The Coordination Layer: Why This Is So Fragile


```mermaid
flowchart TD
  n0["Chromium + Node.js<br/><small>Single binary = 150-200 MB Relies on GPU proc…</small>"]
  n1["Arch/CachyOS: minimal base<br/><small>fuse2 = opt-in User must know</small>"]
  n2["Electron bug #XXXXX<br/><small>AMDGPU GPU process crash Open since 2023 No f…</small>"]
  n3["KWin Wayland default<br/><small>But Electron apps crash on Wayland → Users bl…</small>"]
```

**Electron's GPU process sandbox** is a security feature that crashes on AMD Vega 7. Known upstream bug, unfixed for years.

**AppImage's FUSE dependency** isn't in base Arch. Users hit `dlopen(): libfuse.so.2` and think the app is broken.

**Extracted AppImage** silently fails window creation if `APPIMAGE` env var missing. No error, no warning — just no window.

---

## The Working Launch Script

```bash
#!/bin/bash
# ~/Applications/freebuff/launch.sh

APPIMAGE_PATH="~/Applications/freebuff.AppImage"
export APPIMAGE="$APPIMAGE_PATH"
export LD_LIBRARY_PATH="~/Applications/freebuff/squashfs-root/usr/lib:${LD_LIBRARY_PATH}"

# Force software rendering + X11 backend for AMD Vega 7
exec "~/Applications/freebuff/squashfs-root/@codebufffreebuff-desktop" \
  --no-sandbox \
  --disable-gpu \
  --disable-software-rasterizer \
  --no-zygote \
  --ozone-platform=x11 \
  "$@"
```

**Or just run the AppImage directly with FUSE installed:**

```bash
sudo pacman -S fuse2
~/Applications/freebuff.AppImage --no-sandbox
```

---

## The Meta-Lesson


```mermaid
flowchart TD
  n0["Linux desktop apps<br/><small>in 2026</small>"]
```

**No single project owns the intersection.** Electron team doesn't fix Mesa bugs. AMD driver team doesn't fix Electron's GPU process sandbox. KDE doesn't fix AppImage's FUSE dependency. Distros don't install FUSE by default.

The user (me) debugs the intersection.

---

## If You Hit This

| Symptom | Likely Cause | Fix |
|---------|--------------|-----|
| `dlopen(): error loading libfuse.so.2` | `fuse2` not installed | `sudo pacman -S fuse2` |
| AppImage runs, no window, GPU crash (error 1002) | AMDGPU + Electron GPU process | `--disable-gpu --no-zygote --ozone-platform=x11` |
| Extracted AppImage runs, orchestrator starts, no window | Missing `APPIMAGE` env var | `export APPIMAGE=/path/to.AppImage` |
| Window appears but blurry on Wayland | Fractional scaling + XWayland | Use native Wayland or integer scaling |

---

*Hardware: AMD Ryzen 7 7730U (Barcelo, 1002:15e7), Vega 7 iGPU. CachyOS July 2026. linux-cachyos 7.1.3-2. Mesa 24.1.4. Electron 28.x (Freebuff Desktop 0.0.21). Tested on KDE Plasma 6.7.2 (Wayland + X11 sessions).*