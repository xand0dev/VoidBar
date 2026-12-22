# r/MacApps

**Title**

[OS] VoidBar — an open-source notch panel: Claude Code and Codex agents, music, shelf, clipboard, timer

**Body**

I'm the developer of VoidBar, a free and open-source macOS app that turns the area around the MacBook notch into a panel that opens with a click.

**Problem**

I kept switching windows for tiny tasks: skip a track, park a file for a minute, grab something I copied ten minutes ago, translate one sentence, start a focus timer. Each is a two-second job that costs a context switch. The notch area is dead space on every modern MacBook, so VoidBar puts those small tools there. It also shows my Claude Code and Codex sessions, raises a hand when one waits, and lets me allow or deny a Claude Code permission without finding its terminal.

What's inside: agent sessions with their plan limits, media controls (system Now Playing, Apple Music, Spotify, browsers), a temporary file shelf, in-memory clipboard history, notes, snippets, English ↔ Ukrainian translation via Apple's on-device framework, calendar with join links, Pomodoro, weather, TickTick tasks, a teleprompter, and a system monitor. Tabs can be hidden and reordered.

**Comparison**

Boring Notch is a free notch app for music, a calendar and a file shelf. Open Island and Vibe Notch show coding agents and answer their permissions. VoidBar puts both kinds in one panel. It's native SwiftUI + AppKit (no Electron), has no account and no VoidBar server, and the full network/storage/permission map is in PRIVACY.md.

**Pricing**

Free and open source (MIT).

**Changelog (0.8.0)**

- Allow or deny a Claude Code permission from the notch
- One button sets up the hooks for Claude Code and Codex, another removes them
- Since 0.7.0: agent sessions, plan limits, sound mixer, and an Overview with a clock made of cubes

Honest caveats: it's Apple Silicon only, needs macOS 15+, and it is **not notarized** (no Developer ID yet), so the first launch needs System Settings → Privacy & Security → Open Anyway. The README has the exact steps.

**AI disclosure**

Parts of the code, documentation, and release tooling were written with AI coding assistants. I review, test, and maintain everything that ships.

Download: <RELEASE_URL>
Source: <REPO_URL>

Bug reports and "this doesn't fit my workflow because…" feedback are both very welcome.
