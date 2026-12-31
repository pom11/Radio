#!/usr/bin/env bash
# release_ios.sh — build a signed Ad Hoc IPA of Radio for iPhone and stage the
# OTA install page. Publishes NOTHING unless --publish is passed explicitly.
#
# Modeled on the hscc iPhone release path (same shape, one target, no App
# Group, no widgets). One command produces, under ios/build/adhoc/<version>/:
#   Radio-<version>.ipa        verified bundle id + both version numbers
#   site/manifest.plist        Apple OTA manifest (checked with plutil)
#   site/index.html            install page (itms-services button)
#   site/icons/icon-{57,512,1024}.png
#
# Usage:
#   RADIO_DEVELOPMENT_TEAM=TEAMID scripts/release_ios.sh 1.0.0
#   scripts/release_ios.sh --dry-run 1.0.0        (prints every step, runs no
#                                                  tool calls — nothing leaves
#                                                  the Mac and nothing is built)
#   RADIO_DEVELOPMENT_TEAM=TEAMID scripts/release_ios.sh --publish 1.0.0
#                                                  (adds the explicit publish
#                                                  step: scripts/publish_ios.sh)
#
# Environment:
#   RADIO_DEVELOPMENT_TEAM   team id shown next to the team in
#                            Xcode → Settings → Accounts. Required for any
#                            signing step.
#   RADIO_BUILD_NUMBER       CFBundleVersion, one integer (default 1). Bump it
#                            for every published build — OTA installs compare
#                            it, never the marketing version.
#   RADIO_REPO               release repo (default pom11/Radio)
#   RADIO_BUNDLE_ID          (default ro.pom.radio.ios)
#   RADIO_RELEASE_TAG        (default ios-v<version>; never marked latest, so
#                            the macOS v* releases stay the "latest" release)
#   RADIO_ALLOW_HEADLESS=1   run with no iPhone connected, for a team whose
#                            devices are already registered in the portal.
#                            The exported profile is still checked afterwards:
#                            an Ad Hoc profile with zero devices always fails.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
IOS_DIR="$REPO_ROOT/ios"

DRY_RUN=0
PUBLISH=0
VERSION=""
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --publish) PUBLISH=1 ;;
    -h|--help) sed -n '1,46p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*) echo "error: unknown option: $arg" >&2; exit 2 ;;
    *) VERSION="$arg" ;;
  esac
done

if [ -z "$VERSION" ]; then
  echo "usage: $0 [--dry-run] [--publish] <version>   (for example: 1.0.0)" >&2
  exit 2
fi
if ! printf '%s' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "error: version must look like 1.0.0 (three numbers, no leading 'v'): $VERSION" >&2
  exit 2
fi

BUNDLE_ID="${RADIO_BUNDLE_ID:-ro.pom.radio.ios}"
TEAM="${RADIO_DEVELOPMENT_TEAM:-}"
BUILD="${RADIO_BUILD_NUMBER:-1}"
REPO="${RADIO_REPO:-pom11/Radio}"
TAG="${RADIO_RELEASE_TAG:-ios-v${VERSION}}"
if ! printf '%s' "$BUILD" | grep -Eq '^[0-9]+$'; then
  echo "error: RADIO_BUILD_NUMBER must be one integer (CFBundleVersion): $BUILD" >&2
  exit 2
fi

BUILD_DIR="$IOS_DIR/build/adhoc/$VERSION"
ARCHIVE="$BUILD_DIR/Radio.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
EXPORT_OPTIONS="$BUILD_DIR/ExportOptions.plist"
IPA="$BUILD_DIR/Radio-$VERSION.ipa"
SITE_DIR="$BUILD_DIR/site"

step() { echo ""; echo "==> $*"; }
note() { echo "    $*"; }
execute() {
  printf '    $'
  printf ' %q' "$@"
  printf '\n'
  [ "$DRY_RUN" = "1" ] && return 0
  "$@"
}

need() {
  command -v "$1" >/dev/null 2>&1 && return 0
  if [ "$DRY_RUN" = "1" ]; then
    note "missing on this host: $1 ($2)"
    return 0
  fi
  echo "error: $1 not found. $2" >&2
  exit 1
}

fail_hint() {
  local rc=$?
  cat >&2 <<MSG

release_ios.sh stopped (exit $rc). Nothing was published unless the
"--publish" step completed. Usual causes, in order:
  * Xcode → Settings → Accounts: the team's Apple ID is signed in.
  * The iPhone is connected and trusted, or its UDID is registered at
    developer.apple.com → Devices for this team.
  * RADIO_DEVELOPMENT_TEAM is right: "$TEAM".
MSG
}
trap fail_hint ERR

step "Preflight"
note "version:  $VERSION (build $BUILD)"
note "bundle:   $BUNDLE_ID"
note "release:  $TAG (never 'latest' — the macOS v* releases stay latest)"

# --- dirty tree: a release must trace to one committed revision -------------
dirty="$(git -C "$REPO_ROOT" status --porcelain)"
if [ -n "$dirty" ]; then
  cat >&2 <<MSG
error: refusing to release from a dirty tree — the IPA must trace to one
committed revision. Commit or discard first (first offenders):
$(printf '%s\n' "$dirty" | head -5)
MSG
  exit 1
fi
note "tree is clean at $(git -C "$REPO_ROOT" rev-parse --short HEAD)"

for tool in xcodegen xcodebuild xcrun python3 sips unzip plutil security git; do
  need "$tool" "Install Xcode / its command line tools (xcode-select --install)."
done

# --- team + signing identity -------------------------------------------------
if [ -z "$TEAM" ]; then
  cat >&2 <<'MSG'
error: RADIO_DEVELOPMENT_TEAM is not set.

Find the Team ID in Xcode → Settings → Accounts (shown next to the team), then:

    export RADIO_DEVELOPMENT_TEAM=YOURTEAMID
    scripts/release_ios.sh <version>

MSG
  [ "$DRY_RUN" = "1" ] || exit 1
  note "[dry-run] continuing without a team so the steps can be inspected"
elif [ "$DRY_RUN" = "0" ]; then
  if ! security find-identity -v -p codesigning 2>/dev/null | grep -q "($TEAM)"; then
    cat >&2 <<MSG
error: no signing identity for team $TEAM on this Mac.

Open Xcode → Settings → Accounts and sign in with the Apple ID of this team —
automatic signing creates the Apple Development/Distribution certificate on the
first archive. $TEAM has no identity listed by 'security find-identity'.
MSG
    exit 1
  fi
  note "signing identity for $TEAM: present"
fi

# --- one iPhone, registered --------------------------------------------------
if [ "$DRY_RUN" = "0" ]; then
  connected="$(xcrun xcdevice list --timeout 5 2>/dev/null | python3 -c '
import json, sys
try:
    devices = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for d in devices:
    if not d.get("simulator") and d.get("available") and not d.get("ignored"):
        print(d.get("name", "iPhone"))
' || true)"
  if [ -n "$connected" ]; then
    note "connected device(s): $(printf '%s' "$connected" | tr '\n' ',' | sed 's/,$//')"
  elif [ "${RADIO_ALLOW_HEADLESS:-0}" = "1" ]; then
    note "no iPhone connected; RADIO_ALLOW_HEADLESS=1 — relying on devices already"
    note "registered in the portal (the exported profile is re-checked later)"
  else
    cat >&2 <<'MSG'
error: no registered iPhone is visible to this Mac.

Connect the iPhone with a cable and trust this computer, or register its UDID
at developer.apple.com → Devices first (Finder shows the UDID when you click
the model/capacity line). Ad Hoc installs only work on registered devices.
If this team's devices are registered in the portal already, re-run with
RADIO_ALLOW_HEADLESS=1.
MSG
    exit 1
  fi
fi

# --- tag must not exist yet --------------------------------------------------
if git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  echo "error: tag $TAG already exists locally — bump the version or delete the tag deliberately first." >&2
  exit 1
fi

step "Generate Xcode project (xcodegen)"
execute bash -c "cd '$IOS_DIR' && xcodegen generate --spec project.yml"

step "Archive for a generic iOS device (Release)"
mkdir -p "$BUILD_DIR"
execute xcodebuild \
  -project "$IOS_DIR/Radio.xcodeproj" \
  -scheme Radio \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  DEVELOPMENT_TEAM="${TEAM:-RZ2G93W936}" \
  CODE_SIGN_STYLE=Automatic \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  archive

step "Export the Ad Hoc IPA"
write_export_options() {
  # Unquoted heredoc: $TEAM is the only expansion; `<none>` stays literal
  # because the XML entity is written pre-escaped.
  cat > "$EXPORT_OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>release-testing</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>teamID</key>
    <string>${TEAM:-RZ2G93W936}</string>
    <key>compileBitcode</key>
    <false/>
    <key>thinning</key>
    <string>&lt;none&gt;</string>
</dict>
</plist>
PLIST
}
if [ "$DRY_RUN" = "1" ]; then
  note "[dry-run] would write $EXPORT_OPTIONS:"
  note "  method=release-testing signingStyle=automatic teamID=${TEAM:-RZ2G93W936} compileBitcode=NO thinning=<none>"
else
  write_export_options
fi
execute xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates

step "Verify the exported IPA"
if [ "$DRY_RUN" = "1" ]; then
  note "[dry-run] would unpack Payload/Radio.app/Info.plist and check"
  note "  CFBundleIdentifier=$BUNDLE_ID, CFBundleShortVersionString=$VERSION, CFBundleVersion=$BUILD"
  note "  and that the embedded Ad Hoc profile lists at least one device"
else
  built_ipa="$(find "$EXPORT_DIR" -maxdepth 1 -type f -name '*.ipa' | head -1)"
  [ -n "$built_ipa" ] || { echo "error: export produced no .ipa under $EXPORT_DIR" >&2; exit 1; }
  cp "$built_ipa" "$IPA"
  # To a file, never into a shell variable: a real IPA carries a BINARY plist
  # and the shell drops its zero bytes.
  payload_plist="$BUILD_DIR/Info.plist"
  unzip -p "$IPA" 'Payload/*.app/Info.plist' > "$payload_plist"
  got_marketing="$(plutil -extract CFBundleShortVersionString raw -o - "$payload_plist" 2>/dev/null || true)"
  got_version="$(plutil -extract CFBundleVersion raw -o - "$payload_plist" 2>/dev/null || true)"
  got_bundle="$(plutil -extract CFBundleIdentifier raw -o - "$payload_plist" 2>/dev/null || true)"
  [ "$got_marketing" = "$VERSION" ] || { echo "error: IPA CFBundleShortVersionString is '$got_marketing', expected $VERSION" >&2; exit 1; }
  [ "$got_version" = "$BUILD" ] || { echo "error: IPA CFBundleVersion is '$got_version', expected $BUILD" >&2; exit 1; }
  [ "$got_bundle" = "$BUNDLE_ID" ] || { echo "error: IPA bundle id is '$got_bundle', expected $BUNDLE_ID" >&2; exit 1; }
  note "verified IPA: $got_bundle $got_marketing ($got_version)"

  # An Ad Hoc profile with zero devices installs on nothing — check the
  # artifact, not the intent.
  prov="$(unzip -Z1 "$IPA" | grep 'embedded.mobileprovision' | head -1)"
  [ -n "$prov" ] || { echo "error: IPA carries no embedded.mobileprovision — export did not sign Ad Hoc" >&2; exit 1; }
  unzip -p "$IPA" "$prov" > "$BUILD_DIR/embedded.mobileprovision"
  device_count="$(security cms -D -i "$BUILD_DIR/embedded.mobileprovision" 2>/dev/null \
    | plutil -extract ProvisionedDevices xml1 -o - - 2>/dev/null | grep -c '<string>' || true)"
  if [ "${device_count:-0}" -lt 1 ]; then
    cat >&2 <<MSG
error: the Ad Hoc profile embedded in the IPA lists no devices — this build
could install on none. Register the iPhone (developer.apple.com → Devices),
re-run the release so automatic signing refreshes the profile.
MSG
    exit 1
  fi
  note "profile lists $device_count registered device(s)"
fi

step "Stage the OTA manifest and install page"
owner="${REPO%%/*}"
name="${REPO##*/}"
pages_base="https://${owner}.github.io/${name}"
ipa_url="https://github.com/${REPO}/releases/download/${TAG}/Radio-${VERSION}.ipa"
icon57_url="$pages_base/ios/icons/icon-57.png"
icon512_url="$pages_base/ios/icons/icon-512.png"
manifest_url="$pages_base/ios/manifest.plist"
SOURCE_ICON="$IOS_DIR/Radio/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

if [ ! -f "$SOURCE_ICON" ] && [ "$DRY_RUN" = "0" ]; then
  echo "error: missing $SOURCE_ICON — run scripts/make_ios_icon.sh" >&2
  exit 1
fi
if [ "$DRY_RUN" = "1" ]; then
  note "[dry-run] would write $SITE_DIR/{index.html,manifest.plist,icons/}"
  note "  manifest IPA URL: $ipa_url"
  note "  install link:     itms-services://?action=download-manifest&url=<encoded $manifest_url>"
else
  mkdir -p "$SITE_DIR/icons"
  cp "$SOURCE_ICON" "$SITE_DIR/icons/icon-1024.png"
  sips -z 57 57 "$SOURCE_ICON" --out "$SITE_DIR/icons/icon-57.png" >/dev/null
  sips -z 512 512 "$SOURCE_ICON" --out "$SITE_DIR/icons/icon-512.png" >/dev/null
  python3 "$SCRIPT_DIR/make_manifest.py" \
    --bundle-id "$BUNDLE_ID" \
    --version "$BUILD" \
    --ipa-url "$ipa_url" \
    --icon-57-url "$icon57_url" \
    --icon-512-url "$icon512_url" \
    --title "Radio" \
    --out "$SITE_DIR/manifest.plist"
  plutil -lint "$SITE_DIR/manifest.plist" >/dev/null && note "manifest.plist lints clean"

  # The manifest URL must be percent-encoded inside the itms-services link.
  encoded_manifest_url="$(python3 -c 'import sys,urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$manifest_url")"
  sed -e "s|@VERSION@|$VERSION|g" \
      -e "s|@BUILD@|$BUILD|g" \
      -e "s|@ITMS@|itms-services://?action=download-manifest\&url=$encoded_manifest_url|g" \
      "$SCRIPT_DIR/install_page.template.html" > "$SITE_DIR/index.html"
  note "staged: $(basename "$IPA") + site/ (index.html, manifest.plist, icons/)"
fi

step "Publish"
if [ "$PUBLISH" = "1" ]; then
  if [ "$DRY_RUN" = "1" ]; then
    note "[dry-run] would run: scripts/publish_ios.sh $VERSION $IPA"
    note "[dry-run] (that is the only step that touches GitHub)"
  else
    "$SCRIPT_DIR/publish_ios.sh" "$VERSION" "$IPA"
  fi
else
  note "no publish flag — nothing left this Mac."
  note "reviewer: run the same command with --publish to publish"
  note "  release $TAG (--latest=false) and the gh-pages install site."
fi

echo ""
echo "DONE: Radio $VERSION ($BUNDLE_ID) — $IPA"
echo "Install page once published: $pages_base/ios/"
