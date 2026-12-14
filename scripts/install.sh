#!/bin/bash
# Updates Consigliere on this Mac in one go:
#   1. gets the newest code from GitHub
#   2. builds the app (a Release build, so it runs fast)
#   3. signs it the same way every time, so macOS keeps its permissions
#   4. puts it in /Applications and starts it
#
# Run it from anywhere:   ~/Code/consigliere/scripts/install.sh
# It needs Xcode and XcodeGen. XcodeGen turns App/project.yml into the Xcode project; the project itself is
# not kept in git (it is generated fresh every time), so if XcodeGen is missing this script installs it with Homebrew.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
SELF="$REPO/scripts/install.sh"
cd "$REPO"
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }

if [ "${SKIP_PULL:-0}" != "1" ]; then
  say "1/4  Getting the newest code"
  BEFORE="$(git hash-object "$SELF")"
  git pull --ff-only
  # If the pull changed this very script, run the new copy instead of finishing the old one,
  # so an update to the install steps takes effect the same day it arrives.
  if [ "$(git hash-object "$SELF")" != "$BEFORE" ]; then
    echo "The install script itself was updated; running the new one."
    SKIP_PULL=1 exec bash "$SELF" "$@"
  fi
fi

say "2/4  Building (the first time takes a few minutes)"
# The Xcode project is made from App/project.yml by XcodeGen. Making it fresh every time means Xcode's own
# edits to the project can never block an update, and a new file in the code is always part of the build.
if ! command -v xcodegen >/dev/null 2>&1; then
  if ! command -v brew >/dev/null 2>&1; then
    echo "XcodeGen is needed to make the Xcode project, and Homebrew is needed to install it."
    echo "Install Homebrew from https://brew.sh, then run this script again."
    exit 1
  fi
  echo "XcodeGen is not installed. Installing it with Homebrew (once only)..."
  brew install xcodegen
fi
(cd App && xcodegen generate --quiet)

BUILD="$REPO/App/build"
# The build number is the number of commits, the same number release.yml gives a downloaded copy.
# Sparkle (the updater) compares it, so this copy never thinks a release of older code is an update.
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
xcodebuild -project App/Consigliere.xcodeproj -scheme Consigliere -configuration Release \
  -derivedDataPath "$BUILD" -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  build > "$BUILD.log" 2>&1 || {
    grep -E "error:" "$BUILD.log" | head -20
    echo "The build failed. The full log is in App/build.log. Paste the lines above to Claude."
    exit 1
  }
APP="$BUILD/Build/Products/Release/Consigliere.app"

# Stamp the exact version into the app, so the app can say which build is running (see ~/.consigliere/notch.log).
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
/usr/libexec/PlistBuddy -c "Delete :ConsigliereCommit" "$APP/Contents/Info.plist" >/dev/null 2>&1 || true
/usr/libexec/PlistBuddy -c "Add :ConsigliereCommit string $COMMIT" "$APP/Contents/Info.plist"
# This copy is updated by this script, not by Sparkle. Sparkle's daily check stays off here, so it never offers
# to swap this build for a downloaded one (which would be signed differently and lose the permissions).
# "Check for Updates…" in the menu still works when asked.
/usr/libexec/PlistBuddy -c "Set :SUEnableAutomaticChecks false" "$APP/Contents/Info.plist" >/dev/null 2>&1 || true

say "3/4  Signing"
# macOS remembers permissions (microphone, Reminders, controlling Brave) per signature. Signing with the
# same Apple Development certificate every time keeps them. That certificate appears once you add your
# Apple ID in Xcode > Settings > Accounts. Without one, the app is signed "ad hoc", which also works but
# macOS may ask for the permissions again after each update.
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ {print $2; exit}')"
if [ -n "$IDENTITY" ]; then
  codesign --force --deep --sign "$IDENTITY" "$APP"
  echo "Signed as: $IDENTITY"
else
  codesign --force --deep --sign - "$APP"
  echo "Signed ad hoc. To stop macOS asking for permissions after every update, add your Apple ID in Xcode > Settings > Accounts once."
fi

if [ "${SKIP_INSTALL:-0}" = "1" ]; then
  say "Built and signed at $APP (not installed, SKIP_INSTALL=1)"
  exit 0
fi

say "4/4  Installing"
pkill -x Consigliere 2>/dev/null || true
sleep 0.5
rm -rf /Applications/Consigliere.app
cp -R "$APP" /Applications/
open /Applications/Consigliere.app
say "Done. Consigliere $COMMIT is running from /Applications."
