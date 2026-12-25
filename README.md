<p align="center">
  <img src="docs/assets/banner.png" width="860" alt="VoidBar: Claude Code and Codex in your MacBook notch. An eye made of black cubes with a white cube for a pupil, on red">
</p>

<h1 align="center">VoidBar</h1>

<p align="center">
  <strong>A Dynamic Island for your Mac's notch, with a live monitor for your Claude Code and Codex agents.</strong><br>
  Free, open-source, native macOS app. Click the notch, it opens; move away, it's gone.
</p>

<p align="center">
  <a href="https://github.com/xand0dev/VoidBar/releases/latest"><img alt="Download for macOS" src="https://img.shields.io/badge/Download_for_macOS-C60D17?style=for-the-badge&logo=apple&logoColor=white"></a>
  <a href="https://xand0dev.github.io/VoidBar/"><img alt="Website" src="https://img.shields.io/badge/Website-0E0204?style=for-the-badge&logo=safari&logoColor=white"></a>
</p>

<p align="center">
  <a href="https://github.com/xand0dev/VoidBar/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/xand0dev/VoidBar?color=0E0204&label=release"></a>
  <a href="https://github.com/xand0dev/VoidBar/actions/workflows/build.yml"><img alt="Build" src="https://github.com/xand0dev/VoidBar/actions/workflows/build.yml/badge.svg"></a>
  <a href="https://github.com/xand0dev/VoidBar/stargazers"><img alt="GitHub stars" src="https://img.shields.io/github/stars/xand0dev/VoidBar?color=C60D17&logo=github"></a>
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/xand0dev/VoidBar?color=0E0204"></a>
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-000?logo=apple">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
</p>

<p align="center">
  <a href="#agent-monitor">Agent monitor</a> ·
  <a href="#everything-inside">Features</a> ·
  <a href="#install">Install</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="#contributing">Contribute</a> ·
  <a href="README.uk.md">Українська</a>
</p>

<p align="center">
  <img src="docs/assets/panel-tour.gif" width="860" alt="VoidBar tour: the Overview with a clock made of cubes, the Agents tab with four Claude Code and Codex sessions, one session in detail, translation, and clipboard history">
</p>

**VoidBar** turns the dead space around the MacBook notch into a panel that opens with a click, or on hover if you prefer: an Overview with a clock built from cubes, music and a per-app sound mixer, a file shelf, clipboard history, a focus timer, notes, translation, calendar and weather. It also shows a **live view of every Claude Code and Codex session** you have running, and raises a hand when one of them needs you.

No Electron, no account, no analytics, no VoidBar server. Just SwiftUI, AppKit and macOS.

> [!TIP]
> If VoidBar earns a place on your Mac, **[star the repository](https://github.com/xand0dev/VoidBar/stargazers)**. It is the main way other Mac users find it.

## Why VoidBar

- **The notch becomes a Dynamic Island.** Music, timers and agents show as a live activity around the notch; click to open the full panel.
- **Built for people who run AI agents.** See which Claude Code or Codex session is working, thinking, done, or waiting for your answer, without alt-tabbing through terminals.
- **Quiet until it matters.** AMOLED black and graphite; the panel calls for attention only when an agent waits or a limit runs low.
- **Native and private.** Swift 6, SwiftUI and AppKit, no third-party runtime dependencies. Every network request is listed in [PRIVACY.md](PRIVACY.md).

## Agent monitor

<p align="center">
  <img src="docs/assets/agents.jpg" width="860" alt="Agents tab: four Claude Code and Codex sessions: working, needs you, thinking, done">
</p>

Every Claude Code session (terminal or desktop app) and every Codex session gets a small figure with its project name, current step and time at work:

| State | What it means |
| --- | --- |
| **Working** | Running a tool, e.g. `Edit · AgentFigure.swift` |
| **Needs you** ✋ | Waiting on a permission prompt or a question. Its figure raises a hand in the tab, its block turns red on the Overview, and the closed notch shows the hand too |
| **Thinking** | Working on your prompt |
| **Done** | Finished, with how long ago |

Open a session to see its journey: prompts, tool calls, files edited, subagents and a log of the latest steps.

<p align="center">
  <img src="docs/assets/agent-journey.jpg" width="860" alt="One agent session in detail: prompts, tool calls, files edited and recent steps">
</p>

The [setup guide](https://xand0dev.github.io/VoidBar/claude-code-notch/) has the full configuration, and there is an [honest comparison](https://xand0dev.github.io/VoidBar/notch-apps-for-claude-code/) with other notch apps for coding agents.

Closed, the notch keeps a thin live activity: how many agents are at work, and a hand when one waits for you.

<p align="center">
  <img src="docs/assets/island.jpg" width="560" alt="The collapsed notch showing one agent waiting and two working">
</p>

### T3 Code

Press **Connect** next to T3 Code in Preferences and its threads join the stage, whichever provider runs them. From the notch you can:

- allow or deny what a thread asks, for once or for the session;
- answer its questions, by choice or in your own words;
- send the next message, stop a turn, or open the thread in T3 Code.

A thread and the Claude Code or Codex session under it show as one agent. VoidBar gets its own key from the `t3` command, limited to reading and operating threads, and talks only to the server on this Mac. **Disconnect** revokes the key. VoidBar is not affiliated with T3 Code.

<details>
<summary><strong>Set up the agent hooks</strong></summary>

VoidBar reads a local feed that a small hook script writes. The script keeps only short, redacted summaries (no file contents, no tool output, secrets masked), never blocks the agent, and sends nothing over the network.

Press **Set up** in the Agents tab or in Preferences. It registers the hook in Claude Code and Codex, keeps your other hooks, and saves a backup next to each file; **Remove** undoes it. In Codex, type `/hooks` once and trust the hook.

To do it by hand:

1. Copy [`Scripts/hooks/agent-events.py`](Scripts/hooks/agent-events.py) to `~/.claude/hooks/agent-events.py`.
2. **Claude Code:** in `~/.claude/settings.json`, register it as a command hook for `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Notification`, `SubagentStart`, `SubagentStop`, `Stop`, `StopFailure` and `SessionEnd`:

   ```json
   { "hooks": { "PreToolUse": [ { "hooks": [ { "type": "command",
     "command": "/usr/bin/python3 ~/.claude/hooks/agent-events.py claude-cli" } ] } ] } }
   ```

   Use `claude-app` instead of `claude-cli` in the Claude desktop app's settings.
3. **Codex:** add the same events to `~/.codex/hooks.json` with the argument `codex`, then trust the hook once with `/hooks` in Codex. Until then VoidBar still shows Codex sessions from its logs.

4. Turn on **Agents** in **Preferences → Tabs** if it is not in the tab bar yet.

The feed lives at `~/Library/Application Support/VoidBar/agents/events.jsonl` and trims itself past 2 MB.

</details>

## Plan limits for Claude Code and Codex

<p align="center">
  <img src="docs/assets/limits-tour.gif" width="860" alt="Usage tab: Claude and Codex five-hour and weekly limits updating after a response (demo numbers)">
</p>

Five-hour and weekly windows for every Claude account signed in on this Mac and for Codex, with the time to reset. Turn the tab on in **Preferences → Tabs**. No network request or sign-in by default:

- **Codex** writes its limits to its own session logs after each response; VoidBar reads the newest from `~/.codex/sessions`.
- **Claude Code** reports Pro and Max limits to its [status line](https://code.claude.com/docs/en/statusline) command. In the Usage tab choose **Copy setup** and paste the `statusLine` entry into `~/.claude/settings.json`; VoidBar then prints a short line such as `Opus · 5h 24% · 7d 41%` and keeps only the two limit windows.
- Press **↻** on a Claude card to read the exact numbers `/usage` shows. macOS asks once whether VoidBar may read Claude Code's sign-in from the Keychain; VoidBar asks only when you press the button and never refreshes or changes that sign-in. This uses the endpoint Claude Code itself calls, which is not a documented public API.

## Everything inside

<p align="center">
  <img src="docs/assets/overview.jpg" width="860" alt="Overview: a red cube clock, agent chips, and Claude and Codex limits">
</p>

**Overview** is the first thing the panel shows, built from the tabs you use: a clock made of cubes that rebuilds itself every minute, the player, agent chips and limits. Choose and order its widgets in **Preferences → Overview**.

| | |
| --- | --- |
| <img src="docs/assets/media.jpg" alt="Music tab"> **Music** — system Now Playing, Apple Music, Spotify and browsers, with artwork and seeking. | <img src="docs/assets/sound.jpg" alt="Sound tab"> **Sound** — output, microphone and a volume slider per app. |
| <img src="docs/assets/shelf.jpg" alt="Shelf tab"> **Shelf** — park files in the notch, switch apps, drag them out. | <img src="docs/assets/clipboard.jpg" alt="Clipboard tab"> **Clipboard** — the latest 40 texts, links and files, in memory only. |
| <img src="docs/assets/timer.jpg" alt="Timer tab"> **Focus timer** — 5, 10, 25 and 50-minute sessions with a daily count. | <img src="docs/assets/translate.jpg" alt="Translate tab"> **Translate** — Apple's Translation framework, no custom cloud. |
| <img src="docs/assets/calendar.jpg" alt="Calendar tab"> **Calendar** — next meetings with safe one-click links for Meet, Zoom, Teams and more. | <img src="docs/assets/weather.jpg" alt="Weather tab"> **Weather** — now, the day's range and the next hours via Open-Meteo. |
| <img src="docs/assets/notes.jpg" alt="Notes tab"> **Notes** — a persistent scratchpad. | <img src="docs/assets/snippets.jpg" alt="Snippets tab"> **Snippets** — searchable reusable text in a human-editable JSON file. |
| <img src="docs/assets/tasks.jpg" alt="Tasks tab"> **Tasks** — TickTick tasks. Paste its private calendar link in **Preferences → TickTick**. | <img src="docs/assets/monitor.jpg" alt="Monitor tab"> **Monitor** — CPU, memory and network at a glance. |

Also: a **teleprompter**, a **keep-awake** switch in the header, English and Ukrainian localization, launch at login, customizable tab order, and a menu bar entry for Macs without a notch.

## Install

1. Download `VoidBar-<version>-arm64.dmg` from the [latest release](https://github.com/xand0dev/VoidBar/releases/latest).
2. Open the disk image and drag **VoidBar** to **Applications**.
3. Open VoidBar. Its icon appears in the menu bar, and the panel opens when you click the notch. To open it on hover instead, turn on **Open on hover** in Preferences.

**Requirements:** macOS 15 Sequoia or later on Apple Silicon. Intel Macs can [build from source](#build-from-source) (untested). On a Mac without a notch, the panel opens from the top center of the screen or from the menu bar icon.

<details>
<summary><strong>First launch: the build is not notarized</strong></summary>

Releases are ad-hoc signed but not signed with an Apple Developer ID or notarized, so macOS warns that it cannot verify the app:

1. Open VoidBar once and choose **Done** in the warning (not **Move to Trash**).
2. Open **System Settings → Privacy & Security**, scroll to **Security**, and choose **Open Anyway** next to the VoidBar message.
3. Confirm with your password. Later launches open normally.

The same warning can appear once for the Now Playing helper. Choose **Done**; if macOS keeps it blocked, VoidBar falls back to controlling Apple Music and Spotify directly.

Check that your download matches the published build:

```bash
shasum -a 256 -c VoidBar-<version>-arm64.dmg.sha256
```

Release images are built from the tagged source by [GitHub Actions](.github/workflows/release.yml), which also publishes a build provenance attestation.

</details>

## Build from source

You need macOS 15 or later and Xcode 16+ with a Swift 6 toolchain.

```bash
git clone https://github.com/xand0dev/VoidBar.git
cd VoidBar
./Scripts/bundle.sh
open build/VoidBar.app
```

Run the checks, or build the same verified disk image a release ships:

```bash
swift test
./Scripts/dmg.sh
```

README and website media are recorded from the real panel with invented demo content: `./Scripts/capture-demo.sh` and `./Scripts/capture-site-media.sh`.

<details>
<summary><strong>Repository map</strong></summary>

```text
Sources/VoidBar/App       app lifecycle, status item, preferences, demo capture
Sources/VoidBar/Notch     panel geometry, hover tracking, window lifecycle
Sources/VoidBar/Model     shared state and tab configuration
Sources/VoidBar/Services  media, storage, agents, limits, network-backed features
Sources/VoidBar/UI        SwiftUI panes and visual components
Sources/VoidBarMediaHelper
                         system Now Playing bridge
Resources                icon and en/uk localizations
Tests/VoidBarTests        unit and regression tests
site                      the website (GitHub Pages)
```

</details>

## Privacy

VoidBar has no analytics, advertising, accounts or project-operated server. Some features do talk to the network: Weather (`ipapi.co`, then Open-Meteo), TickTick (your private iCal URL), Spotify artwork from allow-listed CDN hosts, Claude limits (only when you press ↻), and Apple's Translation language assets. Clipboard history stays in memory; notes, snippets and settings stay on disk. The full map of network requests, storage and permissions is in [PRIVACY.md](PRIVACY.md).

## Contributing

VoidBar is small, native and readable — a good first Swift/macOS project to contribute to.

- 🐛 **Found a bug?** [Open an issue](https://github.com/xand0dev/VoidBar/issues/new/choose) with your macOS version and Mac model.
- 💡 **Have an idea?** Start in [Discussions](https://github.com/xand0dev/VoidBar/discussions) before a large change.
- 🌍 **Speak another language?** Localizations live in `Resources/<lang>.lproj/Localizable.strings`; English and Ukrainian are the templates.
- 🧪 **Like tests?** `swift test` runs in seconds; regression tests for hover, geometry and parsing are always welcome.

Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Also: [Changelog](CHANGELOG.md) · [Support](SUPPORT.md) · [Security policy](SECURITY.md) · [Code of Conduct](CODE_OF_CONDUCT.md). Security reports go to [GitHub Security Advisories](https://github.com/xand0dev/VoidBar/security/advisories/new), not public issues.

If VoidBar is useful to you, a ⭐ helps more than you'd think.

## License

[MIT](LICENSE) © xand0dev
