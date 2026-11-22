# Is the frozen TUI the issue #530 class? {#tui-freeze-orphan}

Yes, same mechanism with one worse consequence. The session is finished and its work landed; what is stuck is one client process that no longer has a screen to draw on.

- The stuck client is pid `552551`, binary `0.1.16+beee92a7e`, run under `TERM=xterm-256color` on Wayland.
- Its parent shell is gone. Every terminal fd points at a pty that was destroyed: fds 10–12 → `/dev/pts/1 (deleted)`, fds 3/4/5/15 → `/dev/tty` of the same dead console.
- It burned 28 minutes of CPU in 45 minutes of wall (utime 118383, stime 63052) on 552 MB of RSS. That is the loop from #530, now with no reader at the far end of the pty.
- The gateway socket to `127.0.0.1:34059` has 1,113,724 bytes queued and unread, and grows by 2 bytes every 4 seconds; 6 more sockets sit in `CLOSE-WAIT`.

@answer scope="nodecode 0.1.16+beee92a7e · session s-D442HL7 · 22 Nov 2026"
@meta locale=en

## What did the session itself do? {#session}

Nothing is lost. The freeze is cosmetic, not corrupting.

| Check | Result |
| --- | --- |
| Working tree | `3072adb`, clean |
| Live `/version.json` | `d6d0351`, `dirty: false` |
| Open turns in store | `0` |
| Last event | `05:50:05Z`, "checkpoint saved" |
| Task | "Check folder sync with security-tools repo" — answered |

## How does a finished session keep a core busy? {#chain}

@workflow id=freeze-chain title="Where the time goes"
| done | turn completes · 0 open turns | backend |
| feed | rebuild the full feed | backend |
| print | print 330 results whole · 54.5 MB | database |
| paint | emit frames · 1.1 MB unread | frontend |
| done > feed | | |
| feed > print | 6 over 2 MB | emphasis |
| print > paint | every frame | emphasis |

## Same issue, or a new one? {#verdict}

| | #530 as filed | This process |
| --- | --- | --- |
| Trigger | huge `eval` results re-projected every turn | identical (54.5 MB, max 10.4 MB) |
| Symptom | TUI unresponsive, input ignored | identical |
| Store state | turns completed | identical (0 open) |
| Terminal | still alive, operator watching | **pty deleted, no reader** |
| Recoverable | by resuming the session | **only by killing the pid** |

The verdict: the ingredient is #530's, the tail is new. Once the pty dies the client cannot flush its backlog, so it spins instead of catching up. No reconnect path exists — a resumed session starts a fresh process and leaves this one running.

## What to add to #530 {#addendum}

The comment posted is short and asks for two things, in order of size:

1. Cap what one tool result can be (or truncate at projection time), so the feed stays bounded.
2. Make the client notice a dead pty — `EPOLLHUP`/`EIO` on write, or a `SIGHUP` with no handler — and exit (or hand off) instead of spinning.

Until both land, the workaround is to kill the orphan.

## What state is the approved batch in? {#state}

Approved in bulk on 22 Nov 2026 ("approve all"), all three shipped in one pass.

| # | Item | Where it lands | Proof |
| --- | --- | --- | --- |
| 1 | Stop the orphan client | pid 552551 | `ps -p 552551` → `GONE` |
| 2 | Keep the dead-pty tail on #530 | issuecomment-7075105673 | `gh api repos/nodecode-ai/nodecode/issues/comments/7075105673 --jq .user.login` → `nurazhardotcom` |
| 3 | Commit this page's source | `explainers/tui-freeze-orphan.archify.md` | `git status --porcelain` → empty |

The session's work stands as it did: `git log -1` → `3072adb`, live `/version.json` `d6d0351` with `dirty:false`, and 0 open turns in the store. Nothing was deferred.

