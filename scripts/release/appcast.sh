#!/bin/bash
# Signs the update zip and writes appcast.xml, the little file Sparkle reads to learn "there is a newer version,
# here it is, and here is its signature". Used by .github/workflows/release.yml after package.sh.
#
#   SPARKLE_PRIVATE_KEY=... scripts/release/appcast.sh <Consigliere.app> <zip> <zip download URL> <release page URL> <appcast.xml to write>
#
# The private key comes from the environment (in CI: the SPARKLE_PRIVATE_KEY secret) and is never written to disk.
# The public key is read from the built app's Info.plist (SUPublicEDKey, set in App/project.yml).
#
# Exit codes: 0 = appcast written; 3 = updates not set up yet (no key anywhere), so no appcast, on purpose;
# anything else = something is wrong and the release must stop.
set -euo pipefail

APP="$1"; ZIP="$2"; ZIP_URL="$3"; NOTES_URL="$4"; XML="$5"
PLIST="$APP/Contents/Info.plist"
read_plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$PLIST"; }

PUBLIC_KEY="$(read_plist SUPublicEDKey 2>/dev/null || true)"
PRIVATE_KEY="${SPARKLE_PRIVATE_KEY:-}"
# A real Ed25519 public key is 32 bytes, written as base64. The placeholder in project.yml is not.
PUBLIC_BYTES="$(printf '%s' "$PUBLIC_KEY" | base64 -D 2>/dev/null | wc -c | tr -d ' ')"
HAS_PUBLIC=0; [ "$PUBLIC_BYTES" = "32" ] && HAS_PUBLIC=1
HAS_PRIVATE=0; [ -n "$PRIVATE_KEY" ] && HAS_PRIVATE=1

if [ "$HAS_PUBLIC" = 0 ] && [ "$HAS_PRIVATE" = 0 ]; then
  echo "Updates are not set up yet (no SUPublicEDKey in project.yml, no SPARKLE_PRIVATE_KEY secret)."
  echo "This release gets no appcast.xml, so no installed copy will be offered it. See docs/RELEASING.md."
  exit 3
fi
if [ "$HAS_PUBLIC" = 0 ]; then
  echo "error: the SPARKLE_PRIVATE_KEY secret exists, but SUPublicEDKey in App/project.yml is still the placeholder."
  echo "Paste the public key (from generate_keys) into App/project.yml, commit, and tag again."
  exit 1
fi
if [ "$HAS_PRIVATE" = 0 ]; then
  echo "error: App/project.yml has a real SUPublicEDKey, but the SPARKLE_PRIVATE_KEY secret is missing."
  echo "Without it the update cannot be signed, and installed copies would refuse it. See docs/RELEASING.md."
  exit 1
fi

# Sparkle's own signing tool. Swift Package Manager downloads it beside the framework during the build.
SIGN_UPDATE="$(find "${SPARKLE_BIN_SEARCH:-$(dirname "$APP")/../../..}" -path '*/artifacts/sparkle/Sparkle/bin/sign_update' -type f 2>/dev/null | head -1)"
if [ -z "$SIGN_UPDATE" ]; then
  echo "error: could not find Sparkle's sign_update tool next to the build."
  exit 1
fi

# The EdDSA signature of the zip, the thing every installed copy checks before it trusts the download.
SIGNATURE="$(printf '%s' "$PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - -p "$ZIP")"
LENGTH="$(stat -f %z "$ZIP")"

# Check the signature against the public key inside the app, exactly as Sparkle will. If the secret and the
# key in project.yml are not a pair, every update would be refused on people's Macs; better to fail here.
OPENSSL="$(brew --prefix openssl@3 2>/dev/null || true)/bin/openssl"
[ -x "$OPENSSL" ] || OPENSSL="$(command -v openssl)"
CHECK="$(mktemp -d)"
{ printf '302a300506032b6570032100' | xxd -r -p; printf '%s' "$PUBLIC_KEY" | base64 -D; } > "$CHECK/public.der"
printf '%s' "$SIGNATURE" | base64 -D > "$CHECK/signature.bin"
if ! "$OPENSSL" pkeyutl -verify -pubin -keyform DER -inkey "$CHECK/public.der" -rawin \
     -in "$ZIP" -sigfile "$CHECK/signature.bin" >/dev/null 2>&1; then
  rm -rf "$CHECK"
  echo "error: the zip's signature does not match SUPublicEDKey. The private key secret and the public key"
  echo "in App/project.yml are not from the same pair (or $OPENSSL cannot check Ed25519)."
  exit 1
fi
rm -rf "$CHECK"
echo "Signature checked against the app's public key."

VERSION="$(read_plist CFBundleShortVersionString)"
BUILD_NUMBER="$(read_plist CFBundleVersion)"
MIN_MACOS="$(read_plist LSMinimumSystemVersion)"
DATE="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"

# One item: the newest version. Sparkle only needs that, and the feed lives on the newest release anyway.
cat > "$XML" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Consigliere</title>
    <link>$NOTES_URL</link>
    <item>
      <title>Consigliere $VERSION</title>
      <pubDate>$DATE</pubDate>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_MACOS</sparkle:minimumSystemVersion>
      <description><![CDATA[<p>Consigliere $VERSION. What changed is on the <a href="$NOTES_URL">release page</a>.</p>]]></description>
      <enclosure url="$ZIP_URL" type="application/octet-stream" length="$LENGTH" sparkle:edSignature="$SIGNATURE"/>
    </item>
  </channel>
</rss>
EOF
echo "Wrote $XML"
