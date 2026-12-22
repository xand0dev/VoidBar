# Show HN

**Title**

Show HN: VoidBar – Answer Claude Code permissions from the MacBook notch

**URL**

<REPO_URL>

**First comment**

Hi HN, I built VoidBar because I run several Claude Code and Codex sessions and kept finding one that had been waiting for a permission behind other windows.

It lives in the MacBook notch. Closed, it shows how many agents work and raises a hand when one waits. Open, it shows the whole command with Deny and Allow. The same panel has the plan limits of each account, music, a file shelf, clipboard history, a timer, notes and a calendar.

Other free apps answer permissions from the notch too (Open Island, Vibe Notch). I wanted the agents and the everyday tools in one panel.

Some technical notes:

- Claude Code runs a `PermissionRequest` hook, a short Python script that passes the request to the app over a Unix socket and prints the decision. If VoidBar is closed, the hook prints nothing and Claude Code asks as usual. Codex holds back its own prompt until the hook ends, so I left Codex alone: its requests are shown in the notch and answered in Codex.
- It's SwiftUI inside a borderless, non-activating `NSPanel`. It never becomes the active app; it only takes key status when a text tab needs the keyboard, and gives it back when you click elsewhere.
- It opens on a click, or on hover if you choose that. Hover samples the pointer rather than using tracking areas, with a dwell threshold so a pointer flung across the menu bar doesn't open anything. Outside the visible panel, `ignoresMouseEvents` is flipped so clicks reach the app underneath.
- Since macOS 15.4, MediaRemote answers only trusted clients. VoidBar loads a small helper into `/usr/bin/perl` (a platform binary without library validation) to read system Now Playing, and falls back to scripting Apple Music and Spotify if that's unavailable.
- The progress bar projects the player's elapsed time from its timestamp and playback rate, and ignores small backward corrections so it never visibly jumps back.

Download (Apple Silicon, macOS 15+): <RELEASE_URL>

It's MIT-licensed, has no account or server, and PRIVACY.md lists every network request. It is not notarized yet (no Developer ID), so first launch needs "Open Anyway"; the DMG ships with a SHA-256 checksum and a GitHub build provenance attestation, and it builds from source with one command.

I'd especially like feedback on how you would want to answer an agent and on anything that feels un-Mac-like.
