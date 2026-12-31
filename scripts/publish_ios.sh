#!/usr/bin/env bash
# publish_ios.sh — publish a staged Radio iOS release: GitHub release asset +
# gh-pages install site. This is the ONLY step in the iOS release path that
# touches the network for writes; release_ios.sh reaches it only when you
# passed --publish explicitly.
#
# Inputs:  <version> <path-to-ipa>     (from scripts/release_ios.sh staging)
# Env:     RADIO_REPO          default pom11/Radio
#          RADIO_BUNDLE_ID     default ro.pom.radio.ios
#          RADIO_RELEASE_TAG   default ios-v<version>
#          RADIO_BUILD_NUMBER  default 1 (must match the release_ios.sh run)
#          RADIO_PAGES_REMOTE  default origin — where gh-pages is pushed;
#                              a path works (that is how tests do it).
#
# What lands where:
#   * GitHub release `ios-v<version>`, asset Radio-<version>.ipa, created with
#     --latest=false so the macOS v* releases stay the repository's latest.
#     REFUSES if the tag already exists — a published release is never edited
#     or amended here.
#   * branch gh-pages, only under ios/ (plus a root .nojekyll):
#       ios/index.html            the install button page
#       ios/manifest.plist        OTA manifest for the current build
#       ios/manifests/<ver>.plist versioned archive of every manifest
#       ios/icons/icon-{57,512,1024}.png
#     An existing gh-pages branch is fetched and PRESERVED — only these paths
#     are ever added/committed. A missing branch is created as an orphan with
#     only the site.
#   * GitHub Pages enabled from gh-pages via `gh api`, idempotently.
#
# The IPA is never committed to gh-pages; the manifest points at the release
# asset over HTTPS, which is what iOS downloads.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
IOS_DIR="$REPO_ROOT/ios"

VERSION="${1:-}"
IPA="${2:-}"
if [ -z "$VERSION" ] || [ -z "$IPA" ]; then
  echo "usage: $0 <version> <path-to-ipa>   (run scripts/release_ios.sh first)" >&2
  exit 2
fi
if ! printf '%s' "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "error: version must look like 1.0.0: $VERSION" >&2
  exit 2
fi
[ -f "$IPA" ] || { echo "error: IPA not found: $IPA — run scripts/release_ios.sh $VERSION" >&2; exit 1; }

REPO="${RADIO_REPO:-pom11/Radio}"
OWNER="${REPO%%/*}"
NAME="${REPO##*/}"
PAGES_BASE="https://${OWNER}.github.io/${NAME}"
BUNDLE_ID="${RADIO_BUNDLE_ID:-ro.pom.radio.ios}"
TAG="${RADIO_RELEASE_TAG:-ios-v${VERSION}}"
BUILD="${RADIO_BUILD_NUMBER:-1}"
REMOTE="${RADIO_PAGES_REMOTE:-origin}"
ASSET="Radio-${VERSION}.ipa"
STAGE_DIR="$IOS_DIR/build/adhoc/$VERSION/site"
[ -f "$STAGE_DIR/manifest.plist" ] || { echo "error: $STAGE_DIR/manifest.plist missing — run scripts/release_ios.sh $VERSION first" >&2; exit 1; }

for tool in gh git python3 sips unzip plutil; do
  command -v "$tool" >/dev/null 2>&1 || { echo "error: $tool not found" >&2; exit 1; }
done
gh auth status >/dev/null 2>&1 || { echo "error: gh is not authenticated. Run: gh auth login" >&2; exit 1; }

# One published release per version: refuse before uploading anything.
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  echo "error: GitHub release $TAG already exists on $REPO — refusing to touch a published release. Bump the version/build." >&2
  exit 1
fi
if git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
  echo "error: git tag $TAG already exists — refusing (delete it deliberately first)." >&2
  exit 1
fi

step() { echo ""; echo "==> $*"; }

step "Create GitHub release $TAG (never 'latest')"
# --latest=false is what keeps the macOS v<version> releases the repo's
# "Latest" — an Ad Hoc iOS build must never shadow them.
gh release create "$TAG" "$IPA#$ASSET" \
  --repo "$REPO" \
  --target "$(git -C "$REPO_ROOT" rev-parse HEAD)" \
  --title "Radio for iPhone $VERSION" \
  --notes "Ad Hoc iOS build $VERSION (build $BUILD). Install from ${PAGES_BASE}/ios/ in Safari on a registered iPhone." \
  --latest=false
echo "    asset: https://github.com/${REPO}/releases/download/${TAG}/${ASSET}"

step "Prepare the gh-pages worktree"
PAGES_DIR="$(mktemp -d "${TMPDIR:-/tmp}/radio-pages.XXXXXX")/gh-pages"
TMP_BRANCH=""
cleanup() {
  git -C "$REPO_ROOT" worktree remove --force "$PAGES_DIR" >/dev/null 2>&1 \
    || rm -rf "$(dirname "${PAGES_DIR:-}")"
  if [ -n "$TMP_BRANCH" ]; then
    git -C "$REPO_ROOT" branch -D "$TMP_BRANCH" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

# Both git calls name $REMOTE and are pinned to $REPO_ROOT with -C, and they
# must stay that way: a bare `git ls-remote origin`/`git fetch origin` reads
# whichever remote belongs to the CURRENT working directory's repo, which is
# only this one when the release happens to run from inside it. Naming
# $REMOTE is the other half — which remote gets read stays the operator's
# choice, and tests point it at a throwaway bare repo.
if git -C "$REPO_ROOT" ls-remote --exit-code --heads "$REMOTE" gh-pages >/dev/null 2>&1; then
  git -C "$REPO_ROOT" fetch --quiet "$REMOTE" gh-pages
  # Detached on purpose: the push below is HEAD:gh-pages, so no local
  # gh-pages branch is needed (and a checkout -B would reset or fail on one
  # another worktree has checked out).
  git -C "$REPO_ROOT" worktree add --quiet --detach "$PAGES_DIR" FETCH_HEAD
  echo "    reusing existing gh-pages (every existing file preserved)"
else
  git -C "$REPO_ROOT" worktree add --quiet --detach "$PAGES_DIR" HEAD
  # A unique orphan name, because a local gh-pages branch unrelated to this
  # remote may already exist and `--orphan gh-pages` would die on it.
  TMP_BRANCH="radio-ios-publish-$$-${RANDOM}"
  git -C "$PAGES_DIR" checkout --quiet --orphan "$TMP_BRANCH"
  git -C "$PAGES_DIR" rm -rf . >/dev/null
  echo "    creating orphan gh-pages (site files only)"
fi
# Pages ignores underscore-prefixed files; .nojekyll opts the site out of the
# Jekyll build entirely.
mkdir -p "$PAGES_DIR/ios/icons" "$PAGES_DIR/ios/manifests"
: > "$PAGES_DIR/.nojekyll"

step "Copy the staged site into ios/"
cp "$STAGE_DIR/index.html"      "$PAGES_DIR/ios/index.html"
cp "$STAGE_DIR/manifest.plist"  "$PAGES_DIR/ios/manifest.plist"
cp "$STAGE_DIR/manifest.plist"  "$PAGES_DIR/ios/manifests/${VERSION}.plist"
cp "$STAGE_DIR/icons/"icon-*.png "$PAGES_DIR/ios/icons/"
plutil -lint "$PAGES_DIR/ios/manifest.plist" >/dev/null
plutil -extract items.0.metadata.bundle-identifier raw "$PAGES_DIR/ios/manifest.plist" \
  | grep -qx "$BUNDLE_ID" || { echo "error: staged manifest bundle id is wrong" >&2; exit 1; }

step "Commit and push gh-pages (ios/ + .nojekyll only)"
git -C "$PAGES_DIR" add .nojekyll ios
if git -C "$PAGES_DIR" diff --cached --quiet; then
  echo "    no change to publish"
else
  git -C "$PAGES_DIR" -c user.name="Radio release" \
    -c user.email="release@users.noreply.github.com" \
    commit --quiet -m "ios: publish Radio ${VERSION}"
  git -C "$PAGES_DIR" push --quiet "$REMOTE" HEAD:gh-pages
  echo "    pushed $(git -C "$PAGES_DIR" rev-parse --short HEAD) to $REMOTE/gh-pages"
fi

step "Enable GitHub Pages from gh-pages (idempotent)"
PAGES_API="repos/${REPO}/pages"
PAGES_BODY='{"build_type":"legacy","source":{"branch":"gh-pages","path":"/"}}'
if gh api "$PAGES_API" >/dev/null 2>&1; then
  printf '%s' "$PAGES_BODY" | gh api --method PUT "$PAGES_API" --input - >/dev/null
  echo "    Pages already enabled; source set to gh-pages"
else
  # A first push to gh-pages can enable Pages a moment later, so the POST may
  # answer 409 "already enabled"; re-read before calling it fatal.
  if printf '%s' '{"source":{"branch":"gh-pages","path":"/"}}' \
      | gh api --method POST "$PAGES_API" --input - >/dev/null 2>&1; then
    echo "    Pages enabled from gh-pages"
  elif gh api "$PAGES_API" >/dev/null 2>&1; then
    echo "    Pages was enabled meanwhile (push-triggered); source is gh-pages"
  else
    echo "error: could not enable GitHub Pages on $REPO" >&2
    exit 1
  fi
fi

step "Published"
echo "    install page: $PAGES_BASE/ios/"
echo "    manifest:     $PAGES_BASE/ios/manifest.plist"
echo "    release:      https://github.com/${REPO}/releases/tag/${TAG}"
echo "    GitHub may take a minute to build the Pages site."
