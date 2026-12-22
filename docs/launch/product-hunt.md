# Product Hunt

**Name:** VoidBar

**Tagline (60 characters max):** Answer Claude Code from your MacBook notch

**Topics:** Mac, Productivity, Open Source, Developer Tools

**Description (260 characters max)**

See every Claude Code and Codex session in the MacBook notch, allow or deny Claude Code permissions there, and watch your plan limits. The same panel has music, a file shelf, clipboard history and a timer. Free, open source, no account.

**Links:** <RELEASE_URL> · <REPO_URL>

**Pricing:** Free

## First maker comment

Hi Product Hunt, I'm the developer of VoidBar.

I kept finding a Claude Code session that had been waiting for a permission behind other windows. VoidBar raises a hand in the notch, shows the whole command, and lets you allow or deny it there. The same panel does the two-second jobs: skip a track, drop a file on the shelf, grab something from clipboard history, translate a sentence, start a focus timer, and move on.

It's built natively with SwiftUI and AppKit, has no account and no VoidBar server, and is MIT-licensed on GitHub. Two honest caveats: it needs an Apple Silicon Mac on macOS 15+, and it isn't notarized yet, so the first launch needs one trip to Privacy & Security → Open Anyway.

I'd love to hear which tabs you'd actually keep and what feels missing.

## Feature bullets

- Claude Code and Codex sessions, with Allow and Deny for Claude Code permissions
- Five-hour and weekly limits of Claude and Codex
- Media controls for system Now Playing, Apple Music, Spotify, and browsers
- Temporary file shelf you can drag files into and out of
- Clipboard history kept in memory only
- Notes and searchable snippets
- English ↔ Ukrainian translation with Apple's on-device framework
- Calendar with one-click meeting links, Pomodoro timer, weather, TickTick tasks
- Hide and reorder tabs; English and Ukrainian interface

## Image checklist

- [ ] Thumbnail 240×240: the VoidBar app icon (`Resources/AppIcon.icns`, exported to PNG)
- [ ] Gallery 1270×760, recorded with `Scripts/capture-demo.sh`: media, timer, translation, clipboard
- [ ] Walkthrough GIF: `docs/assets/panel-tour.gif`; Usage tab: `docs/assets/limits-tour.gif` or the still `docs/assets/usage.jpg`; link preview: `docs/assets/social-preview.png`
- [ ] Full-resolution MP4s for the gallery and social posts: run `./Scripts/capture-demo.sh`, then use `build/media/panel-tour.mp4` and `build/media/limits-tour.mp4`
- [ ] Video: run `./Scripts/capture-promo.sh`, then use `build/promo/voidbar-full-wide-1920x1080.mp4`
- [ ] No third-party album artwork, player logos, or personal data in any image
