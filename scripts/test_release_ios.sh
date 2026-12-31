#!/usr/bin/env bash
# test_release_ios.sh — drive scripts/release_ios.sh and scripts/publish_ios.sh
# end-to-end against FAKE xcodegen/xcodebuild/xcrun/security/gh, in a throwaway
# git fixture repo. Real git/plutil/sips/python3 do the stateful work, so the
# plist and page outputs are genuinely checked; every GitHub and Apple-facing
# call is a fake that only records what was asked.
#
# Usage: scripts/test_release_ios.sh      (exit 0 = all gates pass)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAL_REPO="$(cd "$SCRIPT_DIR/.." && pwd)"

ROOT="$(mktemp -d "${TMPDIR:-/tmp}/radio-release-test.XXXXXX")"
trap 'rm -rf "$ROOT"' EXIT
FIX="$ROOT/fixture"
BIN="$ROOT/bin"
export FAKE_LOG="$ROOT/fake.log"
: > "$FAKE_LOG"

mkdir -p "$BIN" "$FIX/scripts" "$FIX/ios/Radio/Assets.xcassets/AppIcon.appiconset"

# --- fixture repo: the scripts + a real 1024px icon, committed clean ---------
cp "$SCRIPT_DIR/release_ios.sh" "$SCRIPT_DIR/publish_ios.sh" \
   "$SCRIPT_DIR/make_manifest.py" "$SCRIPT_DIR/install_page.template.html" "$FIX/scripts/"
cp "$REAL_REPO/ios/Radio/Assets.xcassets/AppIcon.appiconset/AppIcon.png" \
   "$FIX/ios/Radio/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
printf 'name: Radio\n' > "$FIX/ios/project.yml"
git -C "$FIX" init -q -b main
git -C "$FIX" config user.email t@.invalid
git -C "$FIX" config user.name t
git -C "$FIX" add -A
git -C "$FIX" commit -q -m fixture

# --- fakes -------------------------------------------------------------------
fake() {  # fake <name> <body>  (body runs with $@ = args)
  {
    printf '#!/usr/bin/env bash\n'
    printf 'printf "%%s\\n" "%s $*" >> "$FAKE_LOG"\n' "$1"
    printf '%s\n' "$2"
  } > "$BIN/$1"
  chmod +x "$BIN/$1"
}

fake xcodegen 'exit 0'

# xcodebuild: honour -archivePath/-exportPath; build a REAL zip IPA whose
# payload plist carries the numbers the test asks for.
cat > "$BIN/xcodebuild" <<'XCB'
#!/usr/bin/env bash
printf 'xcodebuild %s\n' "$*" >> "$FAKE_LOG"
archive=""; exportpath=""; mode=""
while [ $# -gt 0 ]; do
  case "$1" in
    -archivePath) archive="$2"; shift 2 ;;
    -exportPath) exportpath="$2"; shift 2 ;;
    archive) mode=archive; shift ;;
    -exportArchive) mode=export; shift ;;
    *) shift ;;
  esac
done
[ -n "$archive" ] && mkdir -p "$archive"
if [ "$mode" = export ]; then
  stage="$exportpath/Payload/Radio.app"
  mkdir -p "$stage"
  cat > "$stage/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>${FAKE_IPA_BUNDLE:-ro.pom.radio.ios}</string>
    <key>CFBundleShortVersionString</key><string>${FAKE_IPA_VERSION:-${EXPECT_VERSION:-1.0.0}}</string>
    <key>CFBundleVersion</key><string>${FAKE_IPA_BUILD:-${EXPECT_BUILD:-1}}</string>
</dict>
</plist>
PL
  plutil -convert binary1 "$stage/Info.plist"   # a real export is binary
  if [ "${FAKE_ZERO_DEVICES:-0}" = 1 ]; then devices=""
  else devices="    <string>00008130-DEADBEEFCAFEBABE</string>"; fi
  cat > "$stage/embedded.mobileprovision" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>ProvisionedDevices</key>
    <array>
$devices
    </array>
</dict>
</plist>
PL
  ( cd "$exportpath" && zip -qry Radio.ipa Payload )
fi
exit 0
XCB
chmod +x "$BIN/xcodebuild"

cat > "$BIN/xcrun" <<'XCR'
#!/usr/bin/env bash
printf 'xcrun %s\n' "$*" >> "$FAKE_LOG"
if [ "$1" = xcdevice ]; then
  if [ "${FAKE_NO_DEVICE:-0}" = 1 ]; then echo '[]'
  else echo '[{"name":"iPhone Test","simulator":false,"available":true,"ignored":false}]'
  fi
fi
exit 0
XCR
chmod +x "$BIN/xcrun"

cat > "$BIN/security" <<'SEC'
#!/usr/bin/env bash
printf 'security %s\n' "$*" >> "$FAKE_LOG"
case "$1" in
  find-identity)
    [ "${FAKE_NO_IDENTITY:-0}" = 1 ] && exit 0
    echo '  1) ABCDEF1234567890 "Apple Development: Tester (FAKE_TEAM)"' ;;
  cms)
    if [ "${FAKE_ZERO_DEVICES:-0}" = 1 ]; then devices=""
    else devices="    <string>00008130-DEADBEEFCAFEBABE</string>"; fi
    cat <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>ProvisionedDevices</key>
    <array>
$devices
    </array>
</dict>
</plist>
PL
    ;;
esac
exit 0
SEC
chmod +x "$BIN/security"

# gh: records every call; behaviour controlled by FAKE_GH_* env.
cat > "$BIN/gh" <<'GH'
#!/usr/bin/env bash
printf 'gh %s\n' "$*" >> "$FAKE_LOG"
case "$1 $2" in
  "auth status") exit 0 ;;
  "release view") [ "${FAKE_GH_RELEASE_EXISTS:-0}" = 1 ] && exit 0; exit 1 ;;
  "release create") exit 0 ;;
  "release upload") exit 0 ;;
  "api")
    if [ "$2" = "--method" ]; then exit 0   # POST/PUT pages enable succeeds
    else exit 1; fi ;;                       # GET pages -> 404 (not yet on)
esac
exit 0
GH
chmod +x "$BIN/gh"

export PATH="$BIN:$PATH"

# --- assert helpers -----------------------------------------------------------
FAILED=0
check() {  # check <name> <rc> <expected-rc> <haystack-file> <needle>
  local name=$1 rc=$2 want=$3 file=$4 needle=$5
  if [ "$rc" != "$want" ]; then
    echo "FAIL $name: exit $rc, expected $want"; FAILED=$((FAILED+1)); return
  fi
  if [ -n "$needle" ] && ! grep -qF "$needle" "$file"; then
    echo "FAIL $name: no '$needle' in output"; FAILED=$((FAILED+1)); return
  fi
  echo "ok   $name"
}
reset_log() { : > "$FAKE_LOG"; }

run() {  # run <outfile> <args...> — returns release script rc
  local out="$1"; shift
  set +e
  ( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM "$FIX/scripts/release_ios.sh" "$@" ) \
    > "$out" 2>&1
  local rc=$?
  set -e
  return $rc
}

V=1.0.0
TEAM_ENV="RADIO_DEVELOPMENT_TEAM=FAKE_TEAM"

echo "== T1 dry-run: prints, touches nothing =="
reset_log
out="$ROOT/t1.out"; rc=0; run "$out" --dry-run "$V" || rc=$?
check "T1 exit" "$rc" 0 "$out" "dry-run"
t1_calls=$(grep -c '^xcodebuild\|^gh \|^security \|^xcodegen' "$FAKE_LOG" || true)
check "T1 no tool calls" "$t1_calls" "0" /dev/null ""

echo "== T2 refusal: dirty tree =="
touch "$FIX/untracked.swift"
out="$ROOT/t2.out"; rc=0; run "$out" "$V" || rc=$?
check "T2 exit" "$rc" 1 "$out" "dirty tree"
rm "$FIX/untracked.swift"

echo "== T3 refusal: no team env =="
out="$ROOT/t3.out"; rc=0
( cd "$FIX" && "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T3 exit" "$rc" 1 "$out" "RADIO_DEVELOPMENT_TEAM is not set"

echo "== T4 refusal: no signing identity =="
out="$ROOT/t4.out"; rc=0
( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM FAKE_NO_IDENTITY=1 "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T4 exit" "$rc" 1 "$out" "no signing identity"

echo "== T5 refusal: no registered iPhone =="
out="$ROOT/t5.out"; rc=0
( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM FAKE_NO_DEVICE=1 "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T5 exit" "$rc" 1 "$out" "no registered iPhone"

echo "== T6 refusal: bad version format =="
out="$ROOT/t6.out"; rc=0; run "$out" "1.0" || rc=$?
check "T6 exit" "$rc" 2 "$out" "1.0.0"

echo "== T7 full local run (headless allowed): stages IPA + site =="
rm -rf "$FIX/ios/build"
out="$ROOT/t7.out"; rc=0
( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM FAKE_NO_DEVICE=1 RADIO_ALLOW_HEADLESS=1 EXPECT_VERSION=1.0.0 EXPECT_BUILD=1 \
    "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T7 exit" "$rc" 0 "$out" "verified IPA: ro.pom.radio.ios 1.0.0 (1)"
ipa="$FIX/ios/build/adhoc/$V/Radio-$V.ipa"
if [ -f "$ipa" ]; then echo "ok   T7 ipa staged"; else echo "FAIL T7 ipa missing"; FAILED=$((FAILED+1)); fi
manifest="$FIX/ios/build/adhoc/$V/site/manifest.plist"
if plutil -lint "$manifest" >/dev/null 2>&1 \
   && [ "$(plutil -extract items.0.metadata.bundle-identifier raw "$manifest")" = "ro.pom.radio.ios" ] \
   && [ "$(plutil -extract items.0.metadata.bundle-version raw "$manifest")" = "1" ] \
   && plutil -extract items.0.assets.0.url raw "$manifest" | grep -q "releases/download/ios-v1.0.0/Radio-1.0.0.ipa"; then
  echo "ok   T7 manifest (plutil: bundle id, build, IPA URL)"
else
  echo "FAIL T7 manifest"; FAILED=$((FAILED+1))
fi
if grep -q "itms-services://?action=download-manifest&url=https%3A%2F%2F" "$FIX/ios/build/adhoc/$V/site/index.html"; then
  echo "ok   T7 install page (encoded itms link)"
else
  echo "FAIL T7 install page"; FAILED=$((FAILED+1))
fi
grep -q "gh release" "$FAKE_LOG" && { echo "FAIL T7 no --publish must not call gh"; FAILED=$((FAILED+1)); } || echo "ok   T7 no gh calls without --publish"

echo "== T8 wrong IPA marketing version =="
rm -rf "$FIX/ios/build"
out="$ROOT/t8.out"; rc=0
( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM FAKE_NO_DEVICE=1 RADIO_ALLOW_HEADLESS=1 FAKE_IPA_VERSION=9.9.9 \
    "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T8 exit" "$rc" 1 "$out" "CFBundleShortVersionString is '9.9.9'"

echo "== T9 Ad Hoc profile with zero devices =="
rm -rf "$FIX/ios/build"
out="$ROOT/t9.out"; rc=0
( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM FAKE_NO_DEVICE=1 RADIO_ALLOW_HEADLESS=1 FAKE_ZERO_DEVICES=1 EXPECT_VERSION=1.0.0 EXPECT_BUILD=1 \
    "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T9 exit" "$rc" 1 "$out" "lists no devices"

echo "== T10 publish refusal: release already exists =="
# A staged site + IPA from a prior local run is the legal input; the tag
# check must fire before any upload even with them present.
t10_stage="$FIX/ios/build/adhoc/$V/site"
mkdir -p "$t10_stage"
: > "$t10_stage/manifest.plist"
: > "$FIX/ios/build/adhoc/$V/Radio-$V.ipa"
out="$ROOT/t10.out"; rc=0
( cd "$FIX" && env RADIO_REPO=test/radio FAKE_GH_RELEASE_EXISTS=1 "$FIX/scripts/publish_ios.sh" "$V" "$FIX/ios/build/adhoc/$V/Radio-$V.ipa" ) > "$out" 2>&1 && rc=0 || rc=$?
check "T10 exit" "$rc" 1 "$out" "already exists"
rm -rf "$FIX/ios/build"   # T10's placeholder staging must not make the tree dirty

echo "== T11 publish happy path: preserves files already on the page =="
# Re-stage (T9/T10 left refusal-state leftovers), same legal run as T7.
rm -rf "$FIX/ios/build"
out="$ROOT/t11-stage.out"; rc=0
( cd "$FIX" && env RADIO_DEVELOPMENT_TEAM=FAKE_TEAM FAKE_NO_DEVICE=1 RADIO_ALLOW_HEADLESS=1 EXPECT_VERSION=1.0.0 EXPECT_BUILD=1 \
    "$FIX/scripts/release_ios.sh" "$V" ) > "$out" 2>&1 && rc=0 || rc=$?
if [ "$rc" != 0 ]; then echo "FAIL T11 re-stage rc=$rc: $(tail -3 "$out")"; FAILED=$((FAILED+1)); fi
# Bare remote pre-seeded with a gh-pages branch holding a pre-existing file.
git init -q --bare "$ROOT/remote.git"
seed="$ROOT/seed"; mkdir -p "$seed"
git -C "$seed" init -q -b gh-pages
git -C "$seed" config user.email t@invalid; git -C "$seed" config user.name t
echo "keep me" > "$seed/existing.txt"
git -C "$seed" add -A && git -C "$seed" commit -q -m seed
git -C "$FIX" remote add origin "$ROOT/remote.git"
git -C "$seed" push -q "$ROOT/remote.git" HEAD:gh-pages
rm -rf "$seed"

out="$ROOT/t11.out"; rc=0
( cd "$FIX" && env RADIO_REPO=test/radio RADIO_PAGES_REMOTE="$ROOT/remote.git" \
    "$FIX/scripts/publish_ios.sh" "$V" "$FIX/ios/build/adhoc/$V/Radio-$V.ipa" ) > "$out" 2>&1 && rc=0 || rc=$?
if [ "$rc" = 0 ]; then
  git -C "$FIX" fetch -q origin gh-pages
  if git -C "$FIX" ls-tree -r --name-only FETCH_HEAD | grep -q existing.txt \
     && git -C "$FIX" ls-tree -r --name-only FETCH_HEAD | grep -q ios/index.html \
     && git -C "$FIX" ls-tree -r --name-only FETCH_HEAD | grep -q ios/manifests/1.0.0.plist; then
    echo "ok   T11 gh-pages: existing file preserved + ios/ site added"
  else
    echo "FAIL T11 tree: $(git -C "$FIX" ls-tree -r --name-only FETCH_HEAD | tr '\n' ' ')"; FAILED=$((FAILED+1))
  fi
else
  echo "FAIL T11 publish rc=$rc: $(tail -3 "$out")"; FAILED=$((FAILED+1))
fi
grep -q -- "--latest=false" "$FAKE_LOG" && echo "ok   T11 release create used --latest=false" \
  || { echo "FAIL T11 no --latest=false in gh calls"; FAILED=$((FAILED+1)); }

echo ""
if [ "$FAILED" = 0 ]; then echo "ALL RELEASE-PATH TESTS PASSED"; else echo "$FAILED TEST(S) FAILED"; exit 1; fi
