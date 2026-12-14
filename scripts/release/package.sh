#!/bin/bash
# Builds a copy of Consigliere for other people to download, and packs it two ways:
#   dist/Consigliere-<version>.dmg   the file people download by hand (drag the app to Applications)
#   dist/Consigliere-<version>.zip   the file Sparkle downloads when it updates an installed copy
#
# Used by .github/workflows/release.yml. It also runs on a Mac by hand, to try a release without publishing:
#   scripts/release/package.sh 1.2.0
# The build number defaults to the number of commits, the same as install.sh uses.
# Everything it makes goes in $OUT (default: a folder in /tmp), never in the repo: dist/ holds the files to publish.
#
# Signing is "ad hoc" (a signature with no name behind it), because there is no paid Apple developer account.
# That is why people need Open Anyway (System Settings → Privacy & Security) the first time: see docs/RELEASING.md.
set -euo pipefail

VERSION="${1:?Give the version, for example: scripts/release/package.sh 1.2.0}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO"
BUILD_NUMBER="${2:-$(git rev-list --count HEAD)}"
COMMIT="$(git rev-parse --short HEAD)"
OUT="${OUT:-${TMPDIR:-/tmp}/consigliere-release}"
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }

say "Making the Xcode project"
(cd App && xcodegen generate --quiet)

say "Building Consigliere $VERSION (build $BUILD_NUMBER, commit $COMMIT)"
BUILD="$OUT/build"
LOG="$OUT/build.log"
mkdir -p "$OUT"
# MARKETING_VERSION and CURRENT_PROJECT_VERSION fill CFBundleShortVersionString and CFBundleVersion (project.yml).
xcodebuild -project App/Consigliere.xcodeproj -scheme Consigliere -configuration Release \
  -derivedDataPath "$BUILD" -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  build > "$LOG" 2>&1 || {
    grep -E "error:" "$LOG" | head -20
    echo "The release build failed. The full log is in $LOG."
    exit 1
  }
APP="$BUILD/Build/Products/Release/Consigliere.app"

# The same stamp install.sh adds, so ~/.consigliere/notch.log says exactly which code is running.
/usr/libexec/PlistBuddy -c "Delete :ConsigliereCommit" "$APP/Contents/Info.plist" >/dev/null 2>&1 || true
/usr/libexec/PlistBuddy -c "Add :ConsigliereCommit string $COMMIT" "$APP/Contents/Info.plist"

say "Signing (ad hoc)"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

say "Packing"
DIST="$OUT/dist"
rm -rf "$DIST"
mkdir -p "$DIST"
ZIP="$DIST/Consigliere-$VERSION.zip"
DMG="$DIST/Consigliere-$VERSION.dmg"
# ditto, not zip: it keeps the app's symlinks, permissions and signature intact, which plain zip can break.
# --keepParent puts Consigliere.app itself in the zip, not just its insides; this is the form Sparkle expects.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

# The disk image: the app beside a shortcut to Applications, so installing is one drag.
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Consigliere $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

ls -l "$DIST"
