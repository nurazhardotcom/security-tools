---
name: aur-audit
description: >-
  Static-analysis scanner for Arch AUR PKGBUILD and .install scripts that
  detects supply-chain compromise, backdoors, and obfuscation (9 IoC rules)
  plus host-state checks for eBPF rootkits and ephemeral-filesystem systemd
  units. Use when asked to audit an AUR package, review a PKGBUILD before
  building, check a build script for malware, or verify host-state artefacts
  after the June 2026 AUR malware campaign.
---

# aur-audit — AUR / PKGBUILD Supply-Chain Auditor

Lightweight Clojure (Babashka) static-analysis tool for Arch User Repository
`PKGBUILD` and `.install` scripts. Detects indicators of compromise (IoC) and
backdoors, plus targeted host-state checks for filesystem- and
systemd-resident artefacts. Developed in response to the active AUR malicious
package incident (June 2026).

## Detection rules (9 static + 2 host-state)

| Rule | Severity | What it catches |
|------|----------|-----------------|
| NET-01 | critical | Outbound connections (`curl`, `wget`, `nc`, `socket`, `/dev/tcp`) in install hooks |
| NPM-01 | critical | June 2026 campaign payloads: `atomic-lockfile`, `js-digest`, `lockfile-js` npm installs |
| SVC-01 | critical | `ExecStart=/tmp/…` or `/dev/shm/…` systemd units (rootkit launcher) |
| OBF-01 | high | Obfuscation: `base64 -d`, `openssl enc`, `xxd -r`, `eval` |
| OBF-02 | high | Remote payload piped to shell: `curl/wget … \| base64 -d? \| sh/bash` |
| EXEC-01 | high | Direct piped execution via process substitution |
| PERS-01 | high | Service persistence: `/etc/systemd`, `/etc/cron`, `systemctl enable\|start` |
| ENV-01 | high | Environment hijacking: `.bashrc`, `.zshrc`, `.profile` |
| WRITE-01 | medium | Arbitrary host modification: redirects into `/etc`, `/usr`, `/var`, `/boot`, `/home`, `/opt` |
| HOST-BPF-01 | critical | Pinned BPF maps matching `hidden_*` under `/sys/fs/bpf/` (eBPF-rootkit IOC) |
| HOST-SVC-01 | high | Live systemd units with `ExecStart=/tmp/` or `ExecStart=/dev/shm/` |

## Installation

```bash
npx skills add https://nurazhar.com/skills/aur-audit/SKILL.md
```

Or run directly (requires Babashka):

```bash
git clone https://github.com/nurazhardotcom/aur-audit.git
cd aur-audit
chmod +x aur-audit.clj
```

## Real CLI usage

```bash
# Audit a package directory (e.g. an AUR helper cache)
./aur-audit.clj ~/.cache/paru/clone/google-chrome

# Audit a single PKGBUILD
./aur-audit.clj /path/to/PKGBUILD

# Machine-friendly single-line JSON, no colour
./aur-audit.clj ~/.cache/paru/clone/foo --json

# Skip BPF/systemd host-state checks (e.g. CI without /sys/fs/bpf perms)
./aur-audit.clj ~/.cache/paru/clone/foo --no-host

# Threat-feed monitor: audit recently-updated AUR RSS packages with blacklist
./aur-monitor.clj
./aur-monitor.clj --json
```

## Integrations

- **paru alias:** `alias paru-audit='paru -G && for dir in ~/.cache/paru/clone/*/; do /path/to/aur-audit.clj "$dir" || break; done'`
- **pacman hook:** `aur-audit-git` package drops `/etc/pacman.d/hooks/aur-scan.hook` (pre-transaction scan; configure via `AUR_AUDIT_DIRS` env; skip with `--ignore-hook aur-scan`)
- **systemd timer:** `systemctl --user enable aur-audit.timer` for daily blacklist scans

## Verification checklist

- [ ] Use real invocation (`./aur-audit.clj <dir|file>`) and real flags (`--json`, `--no-host`, `--no-color`)
- [ ] Test suite: `bb aur_audit_test.clj` (17 tests / 42 assertions)
- [ ] No network calls during static audit — fully offline
- [ ] Rule IDs (NET-01, OBF-01, …) stable for CI gating

## Reference

- Repo: https://github.com/nurazhardotcom/aur-audit
- AUR packaging deep-dive: https://nurazhar.com/demystifying-arch-packaging-pkgbuilds-aur-cachyos.html
- PGP keys & AUR audit writeup: https://nurazhar.com/aur-audit-pgp-keys-wkhtmltopdf.html