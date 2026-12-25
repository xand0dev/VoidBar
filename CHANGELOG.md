# Changelog

All notable changes to VoidBar are documented in this file. Versions before 0.6.0 were built locally and never published as tagged releases. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- T3 Code: connect it in Preferences and its threads join the Agents tab. Allow or deny requests, answer questions, send the next message, stop a turn, or open the thread in T3 Code, all from the notch. A thread and the Claude Code or Codex session under it show as one agent.
- A New Year look, from 15 December to 14 January: cubes of snow behind the panel, a string of lights along its edge, and, when there is room beside the agents, the days left until the new year in the Overview. In the last hour of the year the clock counts down, and at midnight it shows the new year with fireworks. Switch it off in Preferences, under Appearance.

## [0.8.1] - 2026-12-22

### Fixed

- The badges above the agents (needs you, thinking, done) are no longer cut off at the top of the Agents tab.

## [0.8.0] - 2026-12-22

Answer Claude Code from the notch, and set the agents up with one button.

### Added

- Agents set themselves up: a button in the Agents tab and in Preferences registers the hook in Claude Code and Codex, and another removes it. Your other hooks and the order of the file stay as they were, a backup is kept next to each file, and a file that is not valid JSON is left alone.
- Allow or deny a Claude Code permission from the notch. The panel opens on the request and shows the whole command before you decide. The prompt in Claude Code stays usable, and the first answer counts. Codex requests are still shown but answered in Codex.

### Changed

- The Agents tab is on from the start on a new install when Claude Code or Codex is on the Mac.
- New app icon and menu bar icon: an eye built from cubes under the notch, black on red. The website and the README follow it.

## [0.7.0] - 2026-12-22

A redesign built around an Overview with a clock made of cubes, a live monitor for Claude Code and Codex agents, their plan limits, and a sound mixer.

### Added

- Agents tab: every Claude Code and Codex session as an animated figure with its project, current step, and time at work. Click one to see its journey: prompts, tool calls, edited files, subagents, and the latest steps. The folded notch raises a hand when an agent waits for you. Claude Code sessions need the hook in `Scripts/hooks/agent-events.py`; Codex sessions also show from its own logs.
- Limits for every Claude account signed in on this Mac, not only the default one.
- Sound tab: output and microphone devices and levels, and a volume from 0 to 150% with mute for each app that is playing.
- Keep-awake switch and volume in the panel's header.
- Open on hover, as a choice in Preferences.
- Overview tab, where the panel now opens: the player in a large card while something plays and a grid of widgets built from the tabs you use — agent limits, clipboard and snippets that copy with a click, focus timer, latest note, shelf, tasks, meetings, weather, and system load. Widgets can be switched off and reordered in Preferences.
- Live island: while music plays or a timer runs, the folded notch grows a wing on each side with the cover or a timer ring and a live equalizer or countdown.
- Appearance preferences: accent colour (six presets or any colour), aurora by content, in the accent, or off, its strength, and opening animations.
- Usage tab with the five-hour and weekly plan limits of Claude Code and Codex, read from Codex session logs, from a Claude Code status line bridge (`VoidBar --claude-statusline`), or — only on the refresh button — from the Claude account using Claude Code's sign-in. Off by default.
- A project website on GitHub Pages with a direct download of the latest release.

### Changed

- The notch opens with a click by default. Dragging a file onto it still opens it.
- The Overview is now a clock built from red cubes with agents and five-hour limits beside it; red marks only what needs you.
- One tab bar at the bottom replaces the side rails, with tabs grouped by purpose.
- A full visual redesign: black panel, one accent colour, shared components across every tab, a slightly larger panel, and a choreographed opening.
- New README and website.

## [0.6.0] - 2026-09-29

The first public release: a downloadable, checksummed disk image built from source by GitHub Actions.

### Added

- Downloadable `VoidBar-<version>-arm64.dmg` with a SHA-256 file, built, verified, attested, and published by a release workflow on version tags.
- English ↔ Ukrainian translation: Ukrainian text is translated to English and everything else to Ukrainian, with both languages always named explicitly.
- Customizable tab visibility and ordering in Preferences.
- English and Ukrainian open-source documentation, community templates, and a README walkthrough recorded from the real panel with invented demo content.

### Changed

- CI runs the unit tests, the full application bundle build, and disk-image verification on every pull request.
- A failed ad-hoc signature now stops the build instead of producing an unsigned app.
- Privacy documentation describes every intentional remote request, persisted data category, and system permission.

### Fixed

- Opening the notch no longer resets the displayed media position to the last stale Now Playing update.

## 0.5.1 - 2026-08-05

### Fixed

- A newly created or selected note now receives keyboard focus immediately.

## 0.5.0 - 2026-08-05

### Added

- Persistent scratch notes with automatic focus and cleanup of empty notes.

### Fixed

- File-shelf removal controls now remain visible as cards move under the pointer.

## 0.4.0 - 2026-08-05

### Added

- Menu bar controls for viewing and moving saved screenshots to Trash.

### Changed

- Background work is reduced while the panel is collapsed.

### Fixed

- The panel now closes reliably after leaving text-entry tabs, switching spaces, or sleeping the display.

## 0.3.0 - 2026-08-05

### Added

- First installable disk image.
- Snippets, Calendar, and Translation tabs.
- Hover-based tab switching with a dwell threshold.
- Copied-image handoff to the shelf through the macOS pasteboard.
- English and Russian localization (Ukrainian replaced Russian in a later development version).

[Unreleased]: https://github.com/xand0dev/VoidBar/compare/v0.8.1...HEAD
[0.8.1]: https://github.com/xand0dev/VoidBar/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/xand0dev/VoidBar/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/xand0dev/VoidBar/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/xand0dev/VoidBar/releases/tag/v0.6.0
