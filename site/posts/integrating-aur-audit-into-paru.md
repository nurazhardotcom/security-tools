Title: Hardening the Arch/CachyOS Build Pipeline: Native AUR Auditing with Paru & Babashka
Date: 2026-06-14
Tags: security, linux, archlinux, devops, systems
Description: A visual reference guide to native PreBuild hooks. We configure paru to automatically run our Clojure-based aur-audit scanner before compiling community packages.

---

When updating an Arch-based system (like CachyOS) via AUR helpers, we are executing arbitrary build scripts (`PKGBUILD` and `.install` scripts) written by community members. During supply chain incidents, relying on manual human checks is a massive liability.

This post serves as a high-signal reference to automate static analysis on these scripts natively before compilation.

---

### The Architecture: Before vs. After


```mermaid
flowchart LR
  subgraph before["Before aur-audit"]
  a2["Fetch repo"]
  a3["Human review<br/><small>pager</small>"]
  a4["makepkg runs"]
  a5["Compromised"]
  end
  subgraph after["After aur-audit"]
  b2["Fetch repo"]
  b3["PreBuild hook"]
  b4["aur-audit scan<br/><small>static checks</small>"]
  b5["Abort build"]
  b6["makepkg runs"]
  b7["Secure install"]
  end
  a2 --> a3
  a3 -->|confirms| a4
  a4 -.->|malicious| a5
  b2 ==> b3
  b3 --> b4
  b4 -.->|threat| b5
  b4 ==>|clean| b6
  b6 ==> b7
```

---

### Security Execution Matrix

| Metric | Before Integration | After Integration |
| :--- | :--- | :--- |
| **Verification Gate** | Manual scrolling (Human eye) | Automated regex parser + human backup |
| **Halt Condition** | User notices anomaly and presses Ctrl+C | Exit Code `1` from `PreBuildCommand` kills loop |
| **Verification Speed** | Slow, prone to fatigue | Instant (Milliseconds via Babashka) |
| **Audit Scope** | Only files shown in the pager | Deep scan of both `PKGBUILD` and `.install` scripts |
| **Vulnerability Signatures** | None | Scans for curl/wget payloads, systemd persistence, profile injections |

---

### System Integration Commands

To configure this setup, we link our scanner to our local userspace path and hook it directly into `paru`'s execution engine.

#### 1. Symlink and Make Executable
We place the compiler/script within our local userspace bin directory:

```fish
ln -sf ~/ Documents/Bugs/aur-audit/aur-audit.clj $HOME/.local/bin/aur-audit
chmod +x $HOME/.local/bin/aur-audit
```

#### 2. Native Paru Hook configuration
Append the pre-build trigger configuration to your local `paru.conf` file:

```ini
# ~/.config/paru/paru.conf
[options]
PreBuildCommand = ~/ .local/bin/aur-audit
```

---

### Threat Scanner Flow

Whenever a build begins, the pre-build phase executes the following logic inside the package source directory:


```mermaid
flowchart LR
  subgraph scan["aur-audit Scan"]
  initial["initial"]
  read["ReadTargets"]
  scanpkg["Scan PKGBUILD"]
  scaninst["Scan install"]
  network["CheckNetwork<br/><small>base64, eval</small>"]
  eval["Evaluate"]
  end
  subgraph outcome["Outcome"]
  exit0["Exit 0<br/><small>compiles</small>"]
  exit1["Exit 1<br/><small>paru halts</small>"]
  end
  initial ==> read
  read --> scanpkg
  read --> scaninst
  scanpkg --> eval
  scaninst --> eval
  network --> eval
  eval --> exit1
  eval ==>|clean| exit0
```

With this integration, you establish a system-enforced defense gate that eliminates cognitive fatigue during package upgrades.
