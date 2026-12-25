# Privacy

VoidBar is local-first and has no analytics, advertising, user accounts, or project-operated backend. This document describes every intentional network connection, stored data category, and system permission in the current codebase.

## Network connections

| Feature | Destination | Data sent | When |
| --- | --- | --- | --- |
| Weather location | `https://ipapi.co/json/` | The requester's public IP is visible to the service as part of a normal HTTPS request. | After the Weather tab is first opened, at most once in six hours, while VoidBar runs. |
| Weather forecast | `https://api.open-meteo.com/` | Approximate latitude and longitude returned by the location service. | After the Weather tab is first opened, and every 30 minutes afterward. |
| TickTick | The calendar link entered in Preferences, always over HTTPS | A normal HTTPS request to that URL; the URL itself may contain a private subscription token. | After configuration and every 15 minutes while VoidBar runs. |
| Spotify artwork | `i.scdn.co`, `mosaic.scdn.co`, or `lineup-images.scdn.co` | A normal HTTPS image request. Cookies and URL caching are disabled. | When compatible Spotify artwork is available. |
| Claude plan limits | `https://api.anthropic.com/api/oauth/usage` | Claude Code's own sign-in token, read from the login Keychain after macOS asks you, as a normal HTTPS request with no cookies or cache. The answer holds only usage percentages and reset times. | Only when you press ↻ on a Claude card in the Usage tab. Never in the background. VoidBar never refreshes or changes Claude Code's sign-in. |
| T3 Code | `127.0.0.1`, the T3 Code server on this Mac | VoidBar's own key, and the answers and messages you send to a thread. The server returns your threads: titles, state, requests, and recent steps. T3 Code passes answers and messages on to the provider that runs the thread. | Only after you press **Connect**, while T3 Code runs. |
| Translation assets | Apple-managed services | Managed by macOS, not by VoidBar. | macOS may download a language pack when needed. |

VoidBar does not send notes, snippets, clipboard contents, file-shelf paths, calendar events, translations, system statistics, or telemetry to a VoidBar server. There is no VoidBar server.

## Local data

| Data | Storage | Lifetime |
| --- | --- | --- |
| Clipboard history | Process memory only | Cleared when VoidBar quits; entries that password managers mark as private are ignored. |
| Copied images | `~/Pictures/VoidBar/` | Kept until the user disables saving or moves the folder contents to Trash from the menu bar. |
| File shelf | File paths in macOS preferences | Kept across launches; source files are never copied or uploaded by the shelf. |
| Notes | `~/Library/Application Support/VoidBar/notes.json` | Kept until deleted in the app. The file is set to owner-only permissions where supported. |
| Snippets | `~/Library/Application Support/VoidBar/snippets.json` | Kept until deleted in the app or file. The file is set to owner-only permissions where supported. |
| Unreadable notes or snippets | `notes-unreadable-*.json` and `snippets-unreadable-*.json` in the same folder | Written only when VoidBar cannot read your file, so nothing in it is lost. Kept until you delete it. Owner-only permissions. |
| Teleprompter text | macOS preferences | Kept across launches. |
| Pomodoro totals, tab layout, and settings | macOS preferences | Kept across launches. |
| TickTick subscription URL | macOS preferences | Kept until removed from settings. Treat this URL as a secret because it may contain an access token. |
| Claude plan limits from the account | `~/Library/Application Support/VoidBar/claude-account-usage.json` | Written only after you refresh from the account. The same two windows and times, and the plan name. Owner-only permissions. |
| Claude Code plan limits | `~/Library/Application Support/VoidBar/claude-code-usage.json` | Written only if you set VoidBar as the Claude Code status line command. Holds the five-hour and seven-day usage percentages, their reset times, and when they were recorded — no prompts, paths, or session details. Owner-only permissions. Replaced on each update. |
| Agent activity | `~/Library/Application Support/VoidBar/agents/events.jsonl` | Written only if you set up the agent hook (`Scripts/hooks/agent-events.py`). Holds short, redacted summaries: project folder, the first line of a prompt, tool names, file names and commands, and times. No file contents, tool output, or assistant messages. Trimmed to the newest 512 KB once it passes 2 MB. Owner-only permissions. |
| Agent hook | `~/Library/Application Support/VoidBar/hooks/agent-events.py`, plus entries in the `settings.json` of each Claude Code folder and in `~/.codex/hooks.json` | Written only when you press **Set up**. The previous version of each settings file is kept next to it as `*.voidbar-backup`. **Remove** takes the entries out again; the script stays, because sessions that are still running call it. |
| Permission requests | Memory only | While a Claude Code session waits for a permission, the hook passes the full command or edit to VoidBar over a local socket in the same owner-only folder, so you can read what you approve. It is not written to disk and is gone once answered. |
| T3 Code key | `~/Library/Application Support/VoidBar/t3/connection.json` | Written when you press **Connect**. Lets VoidBar read and operate threads, and nothing else in T3 Code; expires after 90 days. **Disconnect** revokes and deletes it, and you can revoke it in T3 Code too. Owner-only permissions. Threads themselves are kept in memory only. |
| Per-app volume | macOS preferences | The level and mute you set for each app. Kept until you change it. |

The Usage tab also **reads** Codex session logs in `~/.codex/sessions` (only the last eight days of folders, and only the rate-limit events near the end of the newest logs). The Agents tab reads the same logs to show recent Codex sessions. To list the Claude accounts on this Mac, VoidBar reads the account name from Claude Code's `.claude.json` files and checks that a sign-in exists in the Keychain, without reading it. VoidBar never modifies, copies, or uploads any of these logs and sign-ins. None of this involves a network request.

Local files and macOS preferences are not encrypted by VoidBar. Protection depends on the user's macOS account, disk encryption, backups, and device security.

## Permissions

- **Calendar:** requested only after the user chooses to grant calendar access from the Calendar pane.
- **Automation / Apple Events:** macOS may request access when AppleScript fallback controls Apple Music or Spotify.
- **Accessibility:** only needed by the system-wide media-key fallback when direct player control is unavailable.
- **System Audio Recording:** macOS asks the first time you change the volume of a single app in the Sound tab. VoidBar plays that app's sound back at the level you chose; nothing is recorded or stored.
- **Notifications:** requested when the user starts a Pomodoro timer so VoidBar can announce completion.
- **Launch at Login:** enabled or disabled explicitly from the menu bar.

VoidBar does not request Screen Recording permission.

## Third-party policies

Remote requests are governed by the privacy policies of the service receiving them: ipapi, Open-Meteo, TickTick, Spotify, or Apple. Avoid opening the Weather tab or configuring TickTick if you do not want those connections. Once Weather has been opened, it continues refreshing every 30 minutes until VoidBar quits.

## Questions and changes

Privacy issues can be reported through [GitHub Issues](https://github.com/xand0dev/VoidBar/issues). Security-sensitive reports should use the private process in [SECURITY.md](SECURITY.md). Material behavior changes should update this file in the same pull request.
