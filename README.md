# Ledge

A notch companion for the MacBook, in the Dynamic Island style: now-playing
with controls, volume and brightness in place of the stock overlay, battery
and audio-output blips. Free to download: see Install.

Built and measured against a MacBook Air 13" (M5) on macOS 27.0 with a
179 × 32 pt notch. Nothing about the notch is hardcoded. A Mac without one (a
Mac mini, or a MacBook with its lid shut) gets a floating pill instead, like the
iPhone's Dynamic Island: 4 pt below the top edge at the centre of the main
display, nothing there at rest, growing out of a point when something happens.
See `docs/superpowers/specs/2026-10-21-pill-island-design.md`.

## Install

Needs macOS 27 on an Apple silicon Mac.

1. Download `Ledge-<version>.dmg` from the
   [latest release](https://github.com/dededemahendra/ledge/releases/latest).
2. Open it and drag Ledge onto Applications.
3. Open Ledge from Applications. It is signed with its own certificate, not
   notarised by Apple, so macOS blocks the first launch and says it cannot
   verify the app. Click Done, then within the hour open System Settings ›
   Privacy & Security, scroll down to Security, click Open Anyway beside the
   line about Ledge, and confirm with your password or Touch ID. macOS
   remembers the choice, and permissions you grant later stay granted when you
   update.

   If Open Anyway does not appear, run this in Terminal and open Ledge again:
   `xattr -dr com.apple.quarantine /Applications/Ledge.app`
4. Ledge has no Dock icon: it lives in the notch and in the menu bar. It asks
   for Accessibility at launch and for the other permissions below when a
   feature first needs them.

Once a day Ledge asks GitHub whether a newer version is out, and says so once, on the island; Settings › About shows it too. Settings › General › Check for updates turns it off. It never downloads or installs anything itself.

Connecting GitHub in Settings › GitHub adds one more kind of request: while connected, Ledge asks api.github.com about your own PRs and runs every minute, or every 20 seconds while something runs, and fetches the pictures of the people in them from GitHub's image server. Until you connect, it asks GitHub nothing about your work. It changes something there only with Re-run and merge from the card switched on, and only on your click.

Switching on Settings › Media › Lyrics sends each song's title, artist, album and length to lrclib.net, a public lyrics database, once it has played two seconds. Off, which it is until you switch it on, Ledge never contacts it.

Switching on Settings › Island › Progress from scripts puts a `ledge` command in `~/.local/bin`, a link to Ledge's helper, and never over a file that is already there; switching it off takes it away.

Switching on Settings › Agents adds Ledge's hooks to `~/.claude/settings.json` (a copy of the original is kept as `settings.json.ledge-backup`); switching it off takes them out. Removing Ledge without switching Agents off leaves its hooks in `~/.claude/settings.json`, where they do nothing: each checks that the helper exists before running it. Show Codex sessions does the same with `~/.codex/hooks.json`; Codex runs new hooks only after you trust them with `/hooks`.

There is no licence: you may download and use Ledge and read its code, but not
reuse or redistribute the code.

## What it shows

| Trigger | Island |
| --- | --- |
| Music playing (Apple Music, Spotify, TIDAL, Deezer, YouTube Music) | spinning cover left, current output's glyph right; resting the cursor on it opens the card. With Settings › Media › Audio visualizer on, five thin bars that move with the sound, tallest in the middle, replace the glyph while it plays; paused, the glyph comes back. With Settings › Media › Lyrics on, the line being sung sits under the notch, a light running along it; see Lyrics below |
| Video playing in a browser (Safari, Chrome, Arc, Firefox, Edge, Brave) or a player (IINA, VLC, QuickTime Player, Infuse) | the same as music, while the video plays; it stays two minutes once paused, never comes up for a live stream or a tab that is only paused, and steps aside for a call. Each has its own switch in Settings › Media |
| Song changes | the island drops one line for 3 s: "Title · Artist" |
| Nothing playing, cursor resting on the island | the calendar card (below): today and the next day with something on; click an item to join, or to open it in Calendar or Reminders |
| A Clock app timer or stopwatch — including "Hey Siri, set a timer" | live in the island while it runs: a draining ring and the clock, the pause glyph when paused, "Done" once it has rung, the stopwatch glyph and a rising clock for a stopwatch; click to open the Clock on that tab |
| On a call in any app (the mic in use) | the app's icon left, the time right in green, the red crossed-out mic when muted; rest the cursor for a card with a mute button (Zoom's and Meet's own mute on those calls) and "Not a call"; a red hang-up and the length for 3 s when it ends; a calendar meeting shows its service, its title and the time left, with the next meeting and the camera on the card |
| GitHub, once connected in Settings › GitHub | checks running on your PRs: a ring with a segment per check, and a clock; checks passed or failed, a review, a comment, a merge or close, a review request, or a run of yours finishing: a blip with who did it (their picture) or what happened, the PR's title under the hole; click to open it on GitHub. Hover for a card of what is running, with a bar of its checks, then your PRs and review requests. With Re-run and merge from the card on, a failed PR has a Re-run button and a green one GitHub calls ready has Merge, which asks twice. Never on the lock screen |
| A zsh command still going after 10 s, once Settings › Island › Long commands is on | a terminal glyph left, its clock right, its name under the hole as it appears; gone while that terminal is in front; click to bring it forward |
| `ledge progress 40 "Deploy"` from a script, once Settings › Island › Progress from scripts is on | a ring that fills and "40%"; `ledge progress done "Deploy"` or `fail` ends it with "Done" or "Failed", and 15 minutes of silence ends it quietly; click to put it away |
| A browser's download into ~/Downloads lasting over 2 s | a ring that fills and its percentage; "Done" and the file's name for 5 s, click to open the file |
| A zsh command that ran 10 s or more, once Settings › Island › Long commands is on | a green check or red cross left, its time right, "make test · 1m 20s" under the hole for 5 s; click to bring its terminal back. Quiet while that terminal is in front. Adds a marked block to ~/.zshrc |
| Claude Code or Codex sessions, once switched on in Settings › Agents | Claude's mark in orange: "Allow?", "Question" or "Plan" in amber when a session waits for you, with what it wants under the hole; "Done" and how long in green, "Failed" and why in red; while any wait or work, the count and the oldest turn's clock (working sits under music); hover for a card of every session, with Allow and Deny for a Claude permission ask the card can show whole (Claude's own dialog stays open too, and the first answer counts); a Codex session has a plain </> for a mark and is only shown; click to bring its window forward (VS Code, Ghostty). Never on the lock screen |
| An iPhone Live Activity (paired iPhone, macOS 26+) | a match shows its crest and score in each ear, around the notch, keeping up by the second; hover and the pair drops into a card with names, period and a clock that counts; click for the system's own. Needs Screen Recording |
| A Focus turns on or off | with Full Disk Access granted: the Focus's own symbol in its own colour left and its name right (the island stretches to fit), "Off" with the symbol uncoloured, 3 s; without it: the moon and On/Off |
| An event or timed reminder 5 min away, and again as it starts | its glyph left, "5m" then "Now" right, "Title · 10:00" under the hole for 8 s; click the blip to join the call (Zoom, Meet, Teams, Webex, FaceTime…) or, with no link, to open that item in Calendar or Reminders |
| Volume or brightness key | glyph left, percentage right, 1.5 s |
| Caps Lock | caps lock glyph, "On"/"Off", 1.5 s |
| Charger in/out, low or full battery | a battery filled to its charge, green on the charger with a white bolt across it and red when low, percentage right in white, 3 s |
| A mouse, keyboard or headset at 20 %, and again at 10 % | its glyph left in red, the charge right, 5 s; once each until it is charged |
| Audio output changes | the device's glyph left (AirPods, AirPods Pro, Max, Beats, other buds, headphones…); for buds the left, right and case charge side by side with their own glyphs, otherwise one figure when the device reports one, 3 s |

Anything else that MediaRemote reports is ignored on purpose
(`MediaSourcePolicy`). The creature, when it is the ear's glyph, hops when checks or a long command pass, takes fright when they fail, and sleeps through a Focus. One blip owns the island at a time; the rest queue.

Two live things show at once: the most important in the island, the next in a
tab beside it (a round bubble: as tall as the notch on a MacBook, as the
pill elsewhere). Hover the tab for its item's card, click it for its action. The
island's "+N" appears only from three.

**The card** (rest the cursor on the island for a beat with music playing — passing through to the menu bar does nothing): artwork and titles — click them to
bring the app forward — with a favourite star and the output button beside
them — a scrubber with times, then Apple Music's transport row: shuffle ·
previous · play/pause · next · repeat. The star works for Apple Music only
(Spotify has no local way to like a track); the first tap makes macOS ask once
to let Ledge control Music, and until that tap Ledge never talks to Music. The output button opens a list of every audio
output below the controls (the card grows to fit); pick one to switch. A two-finger swipe on the open card slides
to its other mode, **Calendar**: the weekday and a big date with today's remaining items under it (or "No events
today", "Your day is clear"), and beside them the next day with something on in the coming week, under its name
("TOMORROW", "WEDNESDAY, 28 OCT"). All-day events are chips in their calendars' colours, a star for a holiday and a
gift for a birthday; a column that runs out of room ends on "2 more events". With the week ahead clear, this month
shows as a grid instead — weekends dimmed, busy days in red, today on a disc. Each item opens on click. Two dots at the foot say which mode you are in. With nothing playing, resting the cursor on the island opens the calendar directly. Click the island to pin the card open; click
elsewhere, or Escape, to unpin. A click on a blip with nothing playing does nothing. Two-finger swipe left or right over the island
to skip tracks.

**Lyrics** (off until you switch on Settings › Media › Lyrics) follow the song in three places, each with its own
switch: one line under the closed island, a list on the open card, and, off until you pick it, **floating lyrics** on
the screen itself. On the card the line being sung is bright and the list moves with it; scroll to read ahead, click a
line to jump there. The floating words have no box behind them and let clicks through; hold ⌘ over them and drag to
move them, and Settings has their size, whether the next line shows, and a button that puts them back. Three dots
light up through a stretch without singing. The light goes letter by letter at a guessed pace, since the database times
whole lines only; Light follows the singing turns it off. A song the database doesn't have shows no lyrics.

**Icons** on the island and in Settings are drawn by hand, and so are the rings, the song's progress line and the
visualizer's bars. Settings › General › Icon style swaps them for Apple's own symbols and plain shapes.

## Build and run

Swift 6.4 toolchain (Xcode 27 or the matching Command Line Tools), SwiftPM
only — no Xcode project.

```sh
make cert          # once: a self-signed "Ledge Dev" identity, so TCC grants survive rebuilds
make cert-allow    # once, if codesign keeps prompting: lets it use the key silently
make dev           # debug build, sign, relaunch
make test          # headless (some render the real SwiftUI tree)
make install       # release build into /Applications
```

The app is a menu-bar-less agent; its only chrome is a status item whose menu
is just Settings… and Quit. Anything broken (a missing grant, a service with
nothing to read) is listed under Needs attention in Settings › Permissions,
with a count on that pane in the sidebar. It registers itself as a
login item on first launch — macOS says so once, and the switch lives in
System Settings › General › Login Items.

`make dmg` builds `dist/Ledge-<version>.dmg` for a release (the version comes
from `Info.plist.in`) and checks it before printing its SHA-256.

## Permissions

**Accessibility**, asked for at launch, for one thing: intercepting the five
volume/brightness keys so the system never draws its own overlay. On macOS 27
that overlay belongs to `MenuBarAgent` — the process that draws the whole menu
bar — and consuming the key is the only way to keep it off screen
(`docs/private-api-notes.md` has the measurements). Without the grant the keys
work through the system as before, overlay included, and the menu shows a row
that opens the right Settings pane. Nothing else asks for anything: volume,
brightness, battery, output routes and media are all observed by value. Two
other prompts: **System Audio Recording** appears only when you switch on Settings › Media › Audio visualizer, so the bars can follow the sound (Ledge turns it on only while music plays, uses nothing but a dozen band levels from it, and never stores or sends audio), **Automation for Music** appears only when you first tap the
card's favourite star, and **Calendars** and **Reminders** are asked once at
launch for the meeting blip — declining either just leaves those items out, and
the menu says so when both are refused.

## Settings

The menu bar icon's "Settings…" (or `open ledge://settings`) opens a window in
System Settings' idiom: a sidebar of sections, grouped forms. Every option has an icon and a line on what it does, and the General, Island, Media and Calendar panes open with a live preview of the island that shows the option the pointer rests on, with your own song, meeting and battery where there are any. General (launch at
login, hand-drawn or standard icons, how long the cursor rests before the island opens, the song-change
caption, and global shortcuts for the card, the waiting agent and the call's mute, none set until you pick them), Island (which blips show: keys, battery, devices, low peripherals, downloads, Focus, Clock timers, calls, Live Activities,
calendar events, reminders; and whether the island shows on the lock screen, look
only), Media (which music apps and browsers the island follows, the audio visualizer, and where and how lyrics show),
Calendar (how many minutes before an event, and which calendars and reminder
lists to follow — every one the Mac has, grouped by account with its colour; a
calendar added later is on until switched off), GitHub (connect with your gh login or a token, and which moments the island tells you about), Agents (the switch, its status, and which of the four moments the island tells you about), Permissions (each grant, what it
unlocks, a button to the right pane), About. Everything is on by default, as
the app behaved before it had settings, except what edits a file of yours, asks a server or changes something there, and the floating lyrics; changes apply at once.

## What it deliberately doesn't do

- **Notifications, file shelf, timers, weather** and the rest of the notch-app
  feature zoo. See the spec's non-goals.

## Where things are

- `docs/superpowers/specs/…-design.md` — the design, with dated amendments
  for every decision that changed since (most of them did).
- `docs/manual-checks.md` — what was verified on the real machine, and what
  wasn't, per task.
- `docs/private-api-notes.md` — the private-framework findings: brightness,
  the overlay's owner, the AirPods renders.
- `Sources/` — `NotchKit` (window, shape, controller, views), `ActivityKit`
  (queue), and one service module per source: `HUDService`, `PowerService`,
  `MediaService`, `DeviceService`. `Ledge/` is the app shell that wires them.

## Third-party and system assets

`Resources/mediaremote-adapter` is vendored from
[ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)
(BSD-3-Clause, licence alongside). The AirPods renders in the device blip are
Apple's own, read at runtime from the running system — nothing is copied into
the bundle, and a macOS update that moves them falls back to a glyph.
