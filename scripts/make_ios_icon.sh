#!/usr/bin/env bash
# make_ios_icon.sh — build ios/Radio/Assets.xcassets/AppIcon.appiconset from
# the macOS master icons in Sources/Assets.xcassets/AppIcon.appiconset.
#
# iOS 17+ wants ONE 1024 px universal image per appearance (the Xcode 15+
# single-size form); iOS derives every device size itself. The macOS set's
# icon_512x512@2x.png is exactly that 1024 px art, so the iOS set is copied
# from it — never hand-dropped, this script is the only sanctioned way.
#
# Traps (both from the hscc iOS release work, actool from Xcode 27):
#   * an appearance value of "light" is NOT accepted for an app icon set — the
#     default entry carries NO appearances key (it *is* the light one).
#     Only dark/tinted take an explicit `appearances` entry.
#   * every PNG must sit at the TOP LEVEL of AppIcon.appiconset.
#
# Usage:  scripts/make_ios_icon.sh        (from anywhere; paths are absolute)
# Exit:   0 wrote the set, 1 a master is missing or the PNGs are wrong size.
set -euo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SRC="Sources/Assets.xcassets/AppIcon.appiconset"
SET="ios/Radio/Assets.xcassets/AppIcon.appiconset"
command -v sips >/dev/null || { echo "error: sips ships with macOS — Xcode command line tools missing?" >&2; exit 1; }

copy_check() {  # copy_check <src-png> <dst-png>
  [ -f "$1" ] || { echo "error: missing master $1" >&2; exit 1; }
  cp "$1" "$2"
  local dim; dim=$(sips -g pixelWidth -g pixelHeight "$2" | awk '/pixelWidth/{w=$2}/pixelHeight/{h=$2}END{print w"x"h}')
  [ "$dim" = "1024x1024" ] || { echo "error: $2 is $dim, expected 1024x1024" >&2; exit 1; }
  echo "wrote $2"
}

rm -rf "$SET"
mkdir -p "$SET"
copy_check "$SRC/icon_512x512@2x.png"      "$SET/AppIcon.png"       # default entry = light
copy_check "$SRC/icon_512x512@2x-dark.png" "$SET/AppIcon-dark.png"  # luminosity=dark

cat > "$SET/Contents.json" <<'JSON'
{
  "images" : [
    {
      "filename" : "AppIcon.png",
      "idiom" : "universal",
      "size" : "1024x1024"
    },
    {
      "appearances" : [
        {
          "appearance" : "luminosity",
          "value" : "dark"
        }
      ],
      "filename" : "AppIcon-dark.png",
      "idiom" : "universal",
      "size" : "1024x1024"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
JSON
echo "wrote $SET/Contents.json"
