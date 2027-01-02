<p align="center">
  <img src="assets/icon.png" width="128" height="128" alt="Radio icon">
</p>

<h1 align="center">Radio</h1>

<p align="center">
  <a href="https://github.com/pom11/Radio"><img src="https://img.shields.io/badge/macOS-14.0%2B-blue?logo=apple&logoColor=white" alt="macOS"></a>
  <a href="https://github.com/pom11/Radio"><img src="https://img.shields.io/badge/tested-macOS%20Tahoe-brightgreen?logo=apple&logoColor=white" alt="Tested on Tahoe"></a>
  <a href="https://github.com/pom11/Radio"><img src="https://img.shields.io/badge/Swift-5.9-orange?logo=swift&logoColor=white" alt="Swift"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/pom11/Radio" alt="License"></a>
  <a href="https://github.com/pom11/homebrew-tap"><img src="https://img.shields.io/badge/homebrew-pom11%2Ftap-yellow?logo=homebrew" alt="Homebrew"></a>
</p>

<p align="center">
A lightweight macOS menu bar app for internet radio and live streams.<br>
Plays audio streams, YouTube / Twitch / Kick channels, DASH/HLS video, and more — locally, via AirPlay, or on Chromecast.
</p>

<p align="center">
  <img src="assets/popover.png" width="720" alt="Menu bar popover">
</p>

Built with Swift and SwiftUI. No Electron. No frameworks. Just a native menu bar app that stays out of your way.

## Screenshots

<p align="center">
  <img src="assets/multistream.png" width="720" alt="Multi-stream playback with floating video windows">
</p>
<p align="center"><em>Multi-stream — 4 simultaneous video streams with independent floating windows</em></p>

<p align="center">
  <img src="assets/settings.png" width="540" alt="Settings app">
</p>
<p align="center"><em>Settings — stream library with audio, video, and channel categories</em></p>

## Why

I spend most of my day in the terminal or browser — coding, debugging, reading docs. There's always music or a news stream running somewhere: a browser tab playing a YouTube channel, an Icecast stream in another tab, sometimes casting to the TV in the background.

I wanted one lightweight app to manage all of that. No browser tabs eating RAM, no Electron wrappers, no subscriptions. Just a menu bar icon that plays my streams, casts to my Chromecast, and gets out of the way.

So I built Radio. You save streams from any webpage with the browser extension, then play them in the background, watch them in a floating window, or cast them to a nearby device. It supports multi-stream with separate controls — so you can watch a YouTube channel on your laptop while streaming the news to the TV next to you.

Contributions are welcome — whether it's new features, bug fixes, or stream format support. Built with Swift, SwiftUI, and [OpenClaw](https://github.com/openclaw/openclaw).

## Features

- **Multi-stream playback** — play multiple streams simultaneously with independent controls
- **Universal URL handling** — paste any stream URL, type and name are auto-detected
- **Audio streams** — Icecast, Shoutcast, MP3, AAC, OGG
- **Live platforms** — <img src="https://www.google.com/s2/favicons?domain=youtube.com&sz=16" width="14" height="14" alt="YouTube"> YouTube &nbsp; <img src="https://www.google.com/s2/favicons?domain=twitch.tv&sz=16" width="14" height="14" alt="Twitch"> Twitch &nbsp; <img src="https://www.google.com/s2/favicons?domain=kick.com&sz=16" width="14" height="14" alt="Kick"> Kick — channels, live streams, and VODs (auto-resolves via yt-dlp)
- **HLS / DASH** — live and VOD video streams, including Google DAI wrapped streams
- **Multiple outputs** — local speakers, AirPlay, Bluetooth, USB, or Chromecast — per stream
- **Chromecast casting** — play/pause, volume, HLS-to-MP4 proxy for basic Chromecasts
- **Native HTTP header injection** — streams requiring custom headers play without overhead; automatic proxy fallback
- **Unified player controls** — same control card everywhere: menu bar, video window, settings
- **Floating video window** — resizable picture-in-picture with hover controls, 16:9 aspect lock
- **Global hotkeys** — configurable shortcuts that work system-wide
- **Spotlight & Siri** — 14 intents: stream, stop, volume, mute, pause, solo, video controls
- **Browser extension** — detect streams on any webpage and add them with one click
- **URL scheme** — other apps can control Radio via `radio://` URLs
- **Launch at login** — optional, toggleable in settings

## Install

### Homebrew (recommended)

```sh
brew install --cask pom11/tap/radio
```

Signed and notarized — no Gatekeeper warnings, no `xattr` workarounds. Installs directly to `/Applications`. Automatically installs required dependencies: `ffmpeg`, `yt-dlp`, and `streamlink`.

### From source

```sh
git clone https://github.com/pom11/Radio.git && cd Radio && make setup && make install
```

Requires Xcode Command Line Tools, ffmpeg, yt-dlp, and streamlink (`make setup` installs these via Homebrew).

### Requirements

- macOS 14.0+ (Sonoma or later)
- [ffmpeg](https://formulae.brew.sh/formula/ffmpeg) — Chromecast HLS-to-MP4 proxy
- [yt-dlp](https://formulae.brew.sh/formula/yt-dlp) — YouTube, Twitch, Kick, and 1000+ site support
- [streamlink](https://formulae.brew.sh/formula/streamlink) — DASH-to-HLS conversion, live TV streams

> Installed automatically via `brew install --cask pom11/tap/radio`. If any are missing, Radio shows a setup guide on launch.
> Radio looks for them in the Homebrew prefixes, `~/.local/bin`, `~/bin`, the mise and asdf shim directories, and everywhere else on your `PATH` — a tool installed through a version manager counts as installed.

## Usage

### Getting started

1. Launch Radio — it appears as an icon in the menu bar
2. Click the icon to open the popover
3. Open **Settings** (gear icon) to add your first stream

### Adding streams

**From settings:** click Add Stream, paste a URL — the type and name are auto-detected.

**From the browser extension:** visit any page with audio/video, click the Radio extension icon, and click a detected stream to add it.

**Quick Play** lets you play any URL without saving it to your streams list.

### Playback

Click any stream in the popover to start playing. Click again to stop.

Each stream gets its own control card with play/pause, mute, volume, device picker, and stop. When playing multiple streams, tap a card to make it the active target for hotkeys. The active card is expanded; inactive cards collapse to save space. Each stream's volume is remembered by the stream itself, not by its current URL — Refreshing a stream to a new address keeps its volume, and deleting a stream forgets it.

For video streams, click the rectangle icon to open a floating video window. Controls appear on hover and hide again 3 seconds after your pointer leaves the window. Keyboard shortcuts work when the window is focused:

| Key | Action |
|-----|--------|
| Space | Play / pause |
| M | Mute / unmute |
| F | Toggle always-on-top |
| Tab | Cycle active player |
| Up / Down | Volume up / down |

### Output devices

Each stream has its own device picker — switch between MacBook speakers, AirPlay, Bluetooth, USB, or Chromecast independently. The scan button next to the picker discovers new Chromecast devices on your network.

When casting to Chromecast, an HLS toggle appears for basic Chromecasts that don't support HLS natively. The proxy runs ffmpeg locally to remux the stream to MP4. Proxy ports are reserved and reclaimed: one that fails to start is released and handed out again later, so repeated failed casts don't quietly exhaust the range.

### Hotkeys

All hotkeys are configurable in Settings > Hotkeys:

| Hotkey | Description |
|--------|-------------|
| Toggle Radio | Show/hide the popover |
| Play / Pause | Toggle stream playback |
| Volume Up / Down | Adjust volume by 5% (global hotkeys); ±10% via Siri |
| Mute / Unmute | Toggle mute |
| Solo Toggle | Mute all other streams |
| Cycle Player | Switch active player |
| Toggle Video | Show/hide the video window |
| Video Float | Toggle always-on-top |
| Toggle All Windows | Show/hide all video windows |

Hotkeys automatically route through Chromecast when the active player is casting.

### Siri & Spotlight

Radio registers 14 App Intents — 10 with Siri phrases, all available in the Shortcuts app.

| Command | Siri phrase |
|---------|-------------|
| **Stream** | "Stream \[stream name\] on Radio" |
| **Stop stream** | "Stop \[stream name\] on Radio" |
| **Stop all** | "Stop Radio" |
| **Now playing** | "What's playing on Radio" |
| **Volume up** | "Volume up on Radio" / "Radio louder" |
| **Volume down** | "Volume down on Radio" / "Radio quieter" |
| **Mute** | "Mute Radio" |
| **Unmute** | "Unmute Radio" |
| **Pause** | "Pause Radio" |
| **Resume** | "Resume Radio" |

Additional intents available in the Shortcuts app: **Solo**, **Show**, **Hide**, **Fullscreen** — each targeting a specific stream by name.

### URL scheme

```
radio://add?url=https://stream.example.com/live&name=My%20Station
radio://play?url=https://stream.example.com/live
radio://update?pageUrl=https://example.com/live&url=https://cdn.example.com/new.m3u8
radio://meta?pageUrl=https://example.com/live&referer=https://example.com&header=User-Agent:%20Radio
radio://remove?pageUrl=https://example.com/live
```

- `add` requires `url`; `name` is optional (defaults to the URL); `type`, `pageUrl`, `referer` optional. Re-adding with a known `pageUrl` updates that entry instead of duplicating.
- `add` refuses a tainted candidate outright — a proposed playable URL that is not genuine http(s), or equals the entry's own `pageUrl`, is never persisted (neither as a new entry nor over an existing one). The refusal is one line in the unified log (subsystem `ro.pom.radio`).
- `update`/`meta`/`remove` locate the stream by its `pageUrl`; `remove` also accepts `url` instead.
- A malformed link (missing required parameter, non-`radio` scheme) is currently dropped silently — no alert, no log line to check.

## Browser Extension

Detects audio/video streams on most webpages. Pages whose player builds audio in JavaScript (Web Audio / MSE blob players) are not detected yet — tracked in TODO.md. Works with Chrome, Edge, Brave, Arc, Vivaldi, Firefox, and Safari.

**Chrome / Edge / Brave / Arc / Vivaldi:** In Radio settings, find Extensions and click Install next to your browser. Or manually load the `extension/` folder as an unpacked extension.

**Firefox:** Open `about:debugging#/runtime/this-firefox`, click Load Temporary Add-on, select `extension/manifest.json`.

**Safari:** Run the converter and build the Xcode project:

```sh
xcrun safari-web-extension-converter extension/ \
  --app-name "Radio Extension" \
  --bundle-identifier ro.pom.radio.extension
```

## Supported URL types

| URL type | Local | AirPlay | Chromecast |
|----------|:-----:|:-------:|:----------:|
| Icecast / Shoutcast | yes | yes | not known to work — audio-only cast never proven on a device (TODO.md) |
| <img src="https://www.google.com/s2/favicons?domain=youtube.com&sz=16" width="14" height="14"> YouTube video / live / channel | yes | yes | yes |
| <img src="https://www.google.com/s2/favicons?domain=twitch.tv&sz=16" width="14" height="14"> Twitch channel / live | yes | yes | yes |
| <img src="https://www.google.com/s2/favicons?domain=kick.com&sz=16" width="14" height="14"> Kick channel / live | yes | yes | yes |
| HLS (.m3u8) | yes | yes | yes (via proxy) |
| DASH (.mpd) | via streamlink | via streamlink | yes |
| Direct media (.mp3, .mp4) | yes | yes | .mp4 yes; .mp3 never proven — audio-only (TODO.md) |
| Google DAI streams | yes | yes | yes (via proxy) |

## Config

Streams are stored in `~/.config/radio/streams.json`. You can edit this file directly — Radio picks up changes when you click Reload in settings. If the file ever stops parsing, the app starts empty with a red warning in the menu window instead of silently losing data — see Known limits below.

## Known limits

Stated plainly, as of this HEAD (verified against the code, 2026-12-29):

- **Failure has a visible end.** Resolution claims success only when a probe
  actually saw the address answer, so a dead link reports
  `Failed — press play to retry` instead of pretending to play. Reconnects are
  capped: 5 attempts, waits growing 8 → 16 → 32 → 64 → 120 s (base 20 s when
  stalled, 30 s for proxied streams), then the player stops for good —
  `Stopped after 5 reconnects — press play to retry` — until you press play,
  which starts a full fresh attempt (re-resolution included).
- **Status lines, not just a green light.** `Connecting…`,
  `Reconnecting (2/5)…`, `Failed`, `Stream offline`, refresh messages —
  whatever the player reports renders on the Now Playing card in the menu
  window (orange while not playing). The green waveform still flips on a play
  *request*; the status line is the part that reflects what actually happened.
- **A broken streams.json cannot be lost.** If the file stops parsing, the app
  starts with an empty list AND a red problem line in the menu window; the
  unreadable file is left exactly where it is — fix it and press Reload. Only
  when a save would otherwise overwrite it is it first kept aside as
  `streams.json.broken` (numbered `.2`, `.3`… — an older one is never
  overwritten), and every write is atomic.
- **Dropped deep links are silent** — see URL scheme above.
- **Hotkey slots ship empty** — each slot you want must be assigned in Settings
  before it works (slots are independent). A key combo that macOS refuses is
  not kept: the binding is cleared, the settings row falls back to unbound,
  and the refusal goes to the app log (unified log, subsystem `ro.pom.radio`,
  category `hotkeys`) — a bound-looking row means a live hotkey.
- **Separate Volume Control with nothing playing** still takes effect: the
  choice is stored and applies to the next stream you start (before, it
  silently changed nothing until a player existed).

> **Note on iCloud sync (removed in v4.5.4):** v4.5.3 shipped an experimental
> iCloud Key-Value sync of the saved stream list. It was removed because the
> `com.apple.developer.ubiquity-kvstore-identifier` entitlement is a **restricted
> entitlement** that AMFI rejects on ad-hoc-signed development binaries at exec
> (SIGKILL, app won't launch). A properly-provisioned path exists only for
> Developer-ID/Mac-App-Store signed builds with the capability in a provisioning
> profile, and iCloud Key-Value is not reliably available to a non-sandboxed
> Developer-ID app. Removing the feature restores a launchable app; stream
> storage remains purely local in `streams.json`.

## Testing

The pure logic (deep-link guards, reconnect policy, port allocation, volume
keys, tool lookup…) lives in the `RadioCore` module and is covered by unit
tests in `Tests/RadioTests`. Run them from the repo root:

```sh
make test
# or explicitly, when xcode-select points at Command Line Tools:
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

The AppKit-facing sources stay outside the test target; see TODO.md for
widening the test surface.

## Release

How a macOS version ships (this is how 4.5.6 was made). Run from the repo root on a
Mac with Xcode installed. Prerequisites: a **Developer ID Application** certificate in
your keychain, and a notarytool keychain profile storing your App Store Connect API
credentials (created once via `xcrun notarytool store-credentials <profile-name>` with
`--key`, `--key-id`, `--issuer` — do not pass `--team-id` for API keys).

1. Bump **both** version keys in `Info.plist` (`CFBundleShortVersionString`,
   `CFBundleVersion`) to the new version and commit.
2. Build the app bundle (this compiles in release mode, assembles
   `build/Radio.app` and ad-hoc signs it):
   ```sh
   make clean && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer make build
   defaults read "$PWD/build/Radio.app/Contents/Info" CFBundleShortVersionString   # must print the new version
   ```
3. Re-sign with your Developer ID identity and the hardened runtime
   (`<identity>` = the full `Developer ID Application: <your name> (<TEAMID>)`
   string from `security find-identity -v -p codesigning`):
   ```sh
   codesign --force --options runtime --sign "<identity>" build/Radio.app
   codesign -dv build/Radio.app   # shows flags=0x10000(runtime) + your TeamIdentifier
   ```
4. Notarize (zip keeps metadata that a plain archive drops; `<profile>` = your
   keychain profile name):
   ```sh
   ditto -c -k --keepParent build/Radio.app build/Radio.zip
   xcrun notarytool submit build/Radio.zip --keychain-profile <profile> --wait   # must end: status: Accepted
   ```
5. Staple the ticket onto the app and verify:
   ```sh
   xcrun stapler staple build/Radio.app
   spctl -a -vv build/Radio.app   # must say: source=Notarized Developer ID
   ```
6. Build the DMG and publish **two copies** of the identical file — the cask URL
   points at the version-free name, so both must exist in the release:
   ```sh
   hdiutil create -volname Radio -srcfolder build/Radio.app -ov -format UDZO build/Radio-<version>.dmg
   cp build/Radio-<version>.dmg build/Radio.dmg
   shasum -a 256 build/Radio-<version>.dmg   # the two files are byte-identical; one sha256 covers both
   ```
7. Tag, release, and point the cask at the new version:
   ```sh
   git tag v<version> && git push origin main v<version>
   gh release create v<version> build/Radio-<version>.dmg build/Radio.dmg --title "Radio v<version>" --notes "..."
   ```
   Then in `pom11/homebrew-tap`, update `Casks/radio.rb` — only the `version` and
   `sha256` lines change (the URL is built from `v#{version}`), check with `ruby -c`,
   commit `Radio <version>` and push.
8. Verify the chain end-to-end (read-only): download the released `Radio.dmg`,
   `shasum -a 256` must equal the cask sha256; mount it
   (`hdiutil attach -readonly -nobrowse Radio.dmg`) and on the mounted app run
   `codesign --verify --deep --strict` (exit 0), `spctl -a -vvv -t install`
   (`accepted / source=Notarized Developer ID`), `xcrun stapler validate` on the app.
   Detach afterwards.

Notes: the DMG wrapper itself is unsigned — that is normal; only the app inside is
signed and notarized. Never run `codesign -dvv` / `stapler validate` against the
`.dmg` itself; a UDZO image is never signed or stapled. Release artifacts stay out
of git; they ship only via the GitHub release.

### iPhone (Ad Hoc IPA + install page)

The iOS app in `ios/` ships as an **Ad Hoc** build — never through the App Store.
One command produces the signed IPA plus a ready-to-publish OTA install page:

```sh
export RADIO_DEVELOPMENT_TEAM=<TEAMID>   # Xcode → Settings → Accounts
scripts/release_ios.sh 1.0.0             # builds + verifies, publishes nothing
scripts/release_ios.sh --dry-run 1.0.0   # prints every step, runs no tool
scripts/release_ios.sh --publish 1.0.0   # the extra step ONLY when asked for
```

`--publish` creates the `ios-v<version>` GitHub release with `--latest=false`
(the macOS `v*` releases stay the repository's "Latest") and adds the `ios/`
subtree to the `gh-pages` install page, keeping every file already there.
Once published, install from <https://pom11.github.io/Radio/ios/> in **Safari**
on the iPhone, then trust the certificate under Settings → General → VPN &
Device Management.

Only iPhones **registered in the team's provisioning profile** can install —
the script refuses early when the Mac sees no registered iPhone, and re-checks
the exported profile for a non-empty device list afterwards. What does not
work on iPhone at all: CarPlay (Apple has not granted the
`com.apple.developer.carplay-audio` entitlement) and DASH `.mpd` streams
(AVPlayer has no DASH playback — macOS gets them via streamlink). Prereqs,
per-script environment variables and troubleshooting: `ios/README.md`.
Script behaviour is gated by `scripts/test_release_ios.sh` (fake
`xcodebuild`/`gh`; the plist itself is checked with `plutil`).

## Uninstall

Turn **Launch at Login** off in Radio's settings first (it unregisters the login
item; a leftover entry otherwise lingers in System Settings → Login Items).
Then delete the app — `brew uninstall --cask radio` or move
`/Applications/Radio.app` to the Trash — and, to remove all remaining state:

```
rm -rf ~/.config/radio          # your stream list
rm -rf ~/Library/Application\ Support/Radio   # installed browser-extension copies
defaults delete ro.pom.radio    # preferences incl. hotkey bindings, volume
```

If you converted the extension for Safari, the separate
`ro.pom.radio.extension` app it created is yours to delete the same way.

## Project structure

```
Sources/
  RadioApp.swift            App entry point, menu bar, status item
  StreamPlayer.swift        AVPlayer playback, reconnect, header injection
  PlayerManager.swift       Multi-stream coordinator, active player
  PlayerControlCard.swift   Unified player controls (popover/overlay/settings)
  OutputManager.swift       Device discovery, AirPlay, Chromecast routing
  CastController.swift      Chromecast DIAL/CAST protocol
  CastProxy.swift           Local HLS-to-MP4 proxy for Chromecast
  YouTubeLoungeAPI.swift    YouTube Lounge API for cast control
  StreamProbe.swift         URL resolution, stream type detection
  URLResolver.swift         yt-dlp / streamlink integration
  HeaderProxy.swift         HTTP header injection proxy
  MenuBarPopover.swift      Menu bar popover UI
  RadioView.swift           Settings window UI
  StreamStore.swift         Stream model, JSON persistence
  HotKeyManager.swift       Global hotkey registration (Carbon)
  RadioIntents.swift        Siri & Spotlight intents (14 intents)
  VideoWindow.swift         Floating video window (NSPanel + SwiftUI)
extension/                  Browser extension (Chrome/Firefox/Safari)
```

## Support the project

If Radio saves you from browser tab hell, consider buying me some electricity:

| Currency | Address |
|----------|---------|
| **ETH** | `0x77B5C61EBd7933DC20F37fDf6D4A7725C4872703` |
| **BTC** | `bc1qxl2p5u3kmyyftrtysd2lgcs2hfth0epfdsu7ug` |
| **BNB** | `0x77B5C61EBd7933DC20F37fDf6D4A7725C4872703` |

## License

MIT
