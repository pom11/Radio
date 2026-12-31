# Radio-iOS

The iOS companion to the macOS Radio app (same repo, `ios/` directory). A
lightweight native app that plays your saved radio / live streams and lets you
cast to AirPlay. (CarPlay: UI code is present but cannot launch today — see
Known limits.)

## What plays in-app

| Stream type | In-app playback |
|-------------|-----------------|
| Audio (Icecast/Shoutcast/MP3/AAC/direct) | ✅ AVPlayer |
| Video / live direct URLs (`.mp4`, `.m3u8`) | ✅ AVPlayer |
| **Channel** whose page embeds a literal **HLS** manifest | ✅ AVPlayer (via `ChannelResolver` scrape) |
| DASH (`.mpd`), any form | ❌ not supported — AVPlayer has no DASH playback (macOS gets it via streamlink) |
| **Channel** — YouTube / Twitch / Kick live | ⚠️ **Open in Browser instead** |

## Channel streams: the honest story

A `.channel` stream's stored `url` is a **source page** (e.g.
`https://www.youtube.com/@channel`) — AVPlayer cannot play a page. On macOS the
app resolves these with yt-dlp/streamlink subprocesses. iOS forbids spawning
subprocesses, so the iOS app uses a two-layer approach:

### Layer 1 — best-effort in-app resolution (`Radio/ChannelResolver.swift`)
Pure native (URLSession + regex, no dependency, App-Store-safe): fetch the
channel page and search its HTML for a literal `.m3u8` / `.mpd` manifest URL,
then hand that to AVPlayer. This makes channels whose page literally embeds a
manifest (many TV / independent streamers) play in-app.

### Layer 2 — graceful "Open in Browser" fallback
When a channel can't resolve in-app (returns no literal manifest), tapping it no
longer ends in a dead "Failed": the app shows a clear **"Open in Browser"**
alert, and long-pressing a channel row always offers **Open in Browser** too.
That loads the channel's page in an `SFSafariViewController` so the user watches
the live stream in Safari.

### Known limits (documented honestly)
- **CarPlay never launches in any build.** `CarPlaySceneDelegate` /
  `CarPlayAppDelegate` are wired for the CarPlay template app, but
  `com.apple.developer.carplay-audio` is a restricted entitlement Apple has not
  granted, so it is deliberately absent from the target (`project.yml` decision
  comment). Until it is granted, the CarPlay list — and the Refresh affordance
  added for it — are unreachable in the car.
- **DASH (`.mpd`) does not play.** The resolver still *extracts* `.mpd`
  candidates from pages (it types them as playable), but AVPlayer cannot decode
  DASH and the URL is accepted without a probe — so a `.mpd` can be saved as
  "verified" and fail at playback. Use an HLS (`.m3u8`) URL.
- **Fixed timings, not configurable anywhere:** failure-retry backoff base 10 s
  and refetch request timeouts of 5 s (URL verify) / 10 s (native page scrape)
  — see `StreamRefetch.swift` (`defaultBackoffBase`, verify `timeoutInterval: 5`)
  and `ChannelResolver.swift` (`timeoutInterval: 10`).
- **YouTube / Twitch / Kick live streams do NOT play in-app.** Their streams
  are served from signed, DRM-protected URLs that change per request; they
  cannot be extracted reliably in pure Swift, and the pages do not embed literal
  manifests. These open in the browser instead. (The macOS app CAN play them
  because it shells out to yt-dlp.)
- **Playback in Safari is not app playback**: it does not appear in the app's
  player bar, does not AirPlay/CarPlay from the app, and stops when Safari
  stops. This is the honest iOS constraint, not a workaround we hide.
- Resolution is best-effort and web content changes; a channel that used to
  embed a manifest may stop. On failure it always falls back to Open in Browser.

## When a stream dies: Refresh and the source page

A stream URL goes stale (proxy servers rotate, tokens expire). **Refresh**
(the ↻ button in the player bar) re-scrapes a fresh playable URL from the
stream's **source page** and, if the result verifies, saves it and replays.

- Refresh is offered only when a source page exists, so the button never
  appears on a stream that could only answer "No source page to refetch from".
  For a `.channel` the source page *is* its `url`; for audio/video it is the
  `pageUrl` recorded at import.
- **A broken link always shows the bar**, so Refresh stays reachable: a stream
  that played and died, and one whose URL never resolved at all, both keep the
  bar with its honest status line, a retry, Stop — and Refresh where possible.
  (A *paused* audio stream still hides the bar; that is by design.)
- Automatic retries after a failure are capped (3 per playback) so a dead
  stream cannot hammer its source page. Tapping Refresh yourself is never capped.

**Recording the source page at import.** The add-sheet has an optional
"Source page (for Refresh)" field. A manually-added audio or video stream with
that field empty is refresh-less — the app will not invent a page out of a
playable URL. Leave the field empty for a channel: its URL is the page, and it
is recorded as such. QR/deep-link imports carry `pageUrl` when the macOS side
had one.

## The streams file: never silently lost

Saved streams live in the app's Documents directory as `streams.json` (same
JSON schema as macOS). If that file ever stops parsing, the app does NOT
pretend to be a fresh install: the list shows a red caption saying what is
wrong, the unreadable bytes stay on disk (and are moved aside as
`streams.json.broken`, numbered `.2`, `.3`…, before any later save), and a
failed save is reported too — nothing on disk changes silently.

Fix the file by hand and tap the **Reload** toolbar button (the circular
arrow, next to `+`): it re-reads `streams.json` in place — no relaunch. A
fixed file makes the red caption disappear and the corrected list appear.

## Building

For development this stays a **build-it-yourself app**: a clone plus
`xcodegen generate` with your own `DEVELOPMENT_TEAM` in `project.yml`.
Release distribution is a separate path — a signed **Ad Hoc** IPA with an
over-the-air install page, never the App Store (see "Releasing for an
iPhone" below). The app's version is declared: `project.yml` sets
`MARKETING_VERSION` (1.0.0) and `CURRENT_PROJECT_VERSION` (1), the generated
`Info.plist` references them via `$(...)`, and the installed build shows
"Radio 1.0.0 (1)" as the caption row at the bottom of the stream list.

Prerequisites the commands below do not install for you:

- Homebrew + `brew install xcodegen` (XcodeGen generates `Radio.xcodeproj` from
  `project.yml`; it is not declared anywhere else).
- Edit `DEVELOPMENT_TEAM` in `project.yml` (it ships as the author's team ID) to
  your own Apple Developer team ID — code signing and device registration are
  yours. A `scripts/release_ios.sh` run passes its own
  `RADIO_DEVELOPMENT_TEAM` as an override and never relies on this default.

```
cd ios
xcodegen generate --spec project.yml   # after first clone / after adding files
xcodebuild -project Radio.xcodeproj -scheme Radio -destination 'generic/platform=iOS' build
```

Tests:

- Unit tests: `xcodebuild test -project Radio.xcodeproj -scheme Radio -destination 'generic/platform=iOS'` — the `Radio` scheme's test action runs `RadioTests` only.
- The UI suite (`RadioUITests`) is wired to a separate scheme, `RadioUI`, on purpose (`project.yml` decision comment: those tests drive real network playback, so they must not fold into the unit run). Run it explicitly with `-scheme RadioUI` when you want it.

## Releasing for an iPhone (Ad Hoc + install page)

One command from the repo root, on a Mac signed in to Xcode with the team's
Apple ID:

```sh
export RADIO_DEVELOPMENT_TEAM=<TEAMID>       # Xcode → Settings → Accounts
scripts/release_ios.sh 1.0.0                 # IPA + install page, publishes nothing
scripts/release_ios.sh --dry-run 1.0.0       # prints every step, runs no tool
scripts/release_ios.sh --publish 1.0.0       # additionally runs publish_ios.sh
```

What it does: `xcodegen`, `xcodebuild archive` (automatic signing,
`-allowProvisioningUpdates` + device registration, team from
`RADIO_DEVELOPMENT_TEAM`), export with `method=release-testing` (Ad Hoc),
then **verifies the exported IPA** — bundle id, `CFBundleShortVersionString`,
`CFBundleVersion`, and that the embedded profile lists at least one device —
and stages `site/index.html` (the install button page), `site/manifest.plist`
(Apple's OTA manifest, checked with `plutil`) and `site/icons/` under
`ios/build/adhoc/<version>/`.

`--publish` is the only step that leaves the Mac: `scripts/publish_ios.sh`
creates the `ios-v<version>` GitHub release with **`--latest=false`** (the
macOS `v*` releases stay the repository's "Latest") and commits only the
`ios/` subtree to the `gh-pages` branch — every file already on the public
page is preserved — then enables GitHub Pages idempotently. Re-running it
refuses: one published release per version, never amended.

Environment knobs: `RADIO_BUILD_NUMBER` (CFBundleVersion, one integer,
default 1 — bump it for every published build; OTA installs compare it, not
the marketing version), `RADIO_REPO` (default `pom11/Radio`),
`RADIO_BUNDLE_ID`, `RADIO_RELEASE_TAG` (default `ios-v<version>`),
`RADIO_PAGES_REMOTE` (default `origin`; a path works — that is how
`scripts/test_release_ios.sh` publishes into a throwaway bare repo),
`RADIO_ALLOW_HEADLESS=1`.

### Installing on an iPhone

1. Open <https://pom11.github.io/Radio/ios/> in **Safari** on the iPhone —
   other browsers and in-app web views ignore `itms-services` links.
2. Tap **Install Radio** and confirm.
3. First launch: **Settings → General → VPN & Device Management** → trust the
   developer certificate.

**Only registered iPhones can install.** Ad Hoc profiles carry an explicit
device list; a phone that is not on it rejects the build ("could not be
verified", "not signed properly"). To add one: connect it to the release Mac,
read its UDID from Finder (click the model/capacity line), add it at
developer.apple.com → Devices, and re-run the release so automatic signing
refreshes the profile.

The installed version is visible in-app: the grey caption at the bottom of
the stream list shows "Radio <version> (<build>)".

### What does NOT work on iPhone

- **CarPlay** — the UI code is wired, but
  `com.apple.developer.carplay-audio` is an entitlement Apple grants only on
  request and has not granted; it is deliberately absent from the target
  (`project.yml` decision comment), so no CarPlay surface can ever launch.
- **DASH (`.mpd`) streams** — AVPlayer has no DASH playback. The macOS app
  plays them via streamlink subprocesses, which iOS forbids. Use HLS
  (`.m3u8`) URLs.
- YouTube/Twitch/Kick live pages open in Safari instead of playing in-app
  (same CarPlay/DASH page in "Known limits" above covers why).

### Script-level tests

`scripts/test_release_ios.sh` drives `release_ios.sh` and `publish_ios.sh`
end-to-end against fake `xcodegen`/`xcodebuild`/`xcrun`/`security`/`gh` in a
throwaway git fixture — 18 gates covering every refusal (dirty tree, missing
team, no signing identity, no registered iPhone, bad version, IPA version
mismatch, zero-device profile, existing tag/release) plus the dry-run
promise and a publish into a local bare remote that asserts files already on
the page survive. Run it before any release.
