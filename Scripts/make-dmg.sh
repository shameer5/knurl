#!/bin/bash
# Packs the release app into dist/Knurl-<version>.dmg: the app beside a link to /Applications, in a window
# with a picture behind the two.
#
#   ./Scripts/make-dmg.sh               builds the release app and packs it
#   ./Scripts/make-dmg.sh --universal   the same, with arm64 + x86_64 in one binary
#
# Only an app that this run built is packed. If dist/Knurl.app is already there the script stops: an app it
# did not build could be an older version, a dev build under the release's name, or one signed as no release
# is, and no set of checks on it would be complete. The image is not notarized (that needs a paid Apple
# Developer ID), so Gatekeeper blocks the first open of a downloaded copy; the README says what to do.
#
# The window's look is written by Scripts/dmg-window.swift, with no help from Finder, so no window opens
# while this runs. The picture is Resources/dmg-background.png, drawn by Scripts/make-dmg-background.swift.
# The finished image is mounted once more, out of Finder's sight, and read back: what it holds, that the app
# in it is the one this run built, and that the system finds the picture from the look. An image that fails
# is removed.
#
#   SIGN_ID     code-signing identity for the app inside. Default "-" (ad-hoc), whatever the keychain holds:
#               the certificate build-app.sh picks up for your own builds names its maker in every copy.
set -euo pipefail
# Whoever drags the app out of the image gets its files as they are in it, so every account has to be able
# to read them, whatever the shell that packs is set to.
umask 022

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--universal" ) ]]; then
    echo "usage: ./Scripts/make-dmg.sh [--universal]" >&2
    exit 2
fi

stop() {
    echo "make-dmg: $1" >&2
    echo "make-dmg: Nothing was packed." >&2
    exit 1
}

APP="$ROOT/dist/Knurl.app"
if [[ -e "$APP" || -L "$APP" ]]; then
    stop "$APP is already there, and only an app that this run built is packed. Remove it and run this again."
fi
# The update check reads the version out of the tag, so a release has to carry one that it can read: one to
# three numbers, and at most a hyphen and a word after them, as in 1.0.0-beta.2.
VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION" 2>/dev/null || true)"
if [[ ! "$VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}(-[0-9A-Za-z.-]+)?$ ]]; then
    stop "the VERSION file has to hold a version such as 1.2.3. It holds \"$VERSION\"."
fi
# BUNDLE_ID in the shell is for builds of your own. A release carries the one identifier, or macOS takes it
# for another app: its permissions, its settings and its saved password are all kept under that name.
RELEASE_ID=com.shameer.knurl
DMG="$ROOT/dist/Knurl-$VERSION.dmg"
# An image from an earlier run would read as this run's if this one stops.
rm -f "$DMG"

BUNDLE_ID="$RELEASE_ID" SIGN_ID="${SIGN_ID:--}" "$ROOT/Scripts/build-app.sh" ${1:+"$1"}
SIGNATURE="$(codesign --display --verbose=4 "$APP" 2>&1)"
SIGNER="$(sed -n 's/^Authority=//p' <<<"$SIGNATURE" | sed -n 1p)"
BUILT="$(sed -n 's/^CDHash=//p' <<<"$SIGNATURE")"
[[ -n "$BUILT" ]] || stop "the app that was just built has no code hash to know it by."

STAGING="$ROOT/dist/dmg-staging"
WRITABLE="$ROOT/dist/dmg-staging.dmg"
MOUNT="$ROOT/dist/dmg-mount"
tidy() {
    hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
    rmdir "$MOUNT" 2>/dev/null || true
    rm -rf "$STAGING" "$WRITABLE"
}
trap tidy EXIT
tidy

mkdir "$STAGING" "$MOUNT"
cp -R "$APP" "$STAGING/"
# The umask above covers what this run makes. A program left in .build by a shell with a tighter one keeps
# its modes through the build and the copy, so the copy that is packed is opened up here.
chmod -R a+rX "$STAGING/Knurl.app"
ln -s /Applications "$STAGING/Applications"
# One file holding the picture at one and at two pixels a point, which is how Finder takes it.
tiffutil -cathidpicheck "$ROOT/Resources/dmg-background.png" "$ROOT/Resources/dmg-background@2x.png" \
    -out "$STAGING/.background.tiff"
# Room for the window's look. It names the picture by what the volume says of itself, so it can only be
# written once there is a volume, and by then nothing may grow.
dd if=/dev/zero of="$STAGING/.DS_Store" bs=16388 count=1 2>/dev/null

hdiutil create -volname Knurl -srcfolder "$STAGING" -fs HFS+ -format UDRW -ov "$WRITABLE"
hdiutil attach -nobrowse -noautoopen -mountpoint "$MOUNT" "$WRITABLE" >/dev/null
swift -suppress-warnings "$ROOT/Scripts/dmg-window.swift" write "$MOUNT"
# What macOS leaves on a volume it may write to.
rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes"
hdiutil detach "$MOUNT"
hdiutil convert "$WRITABLE" -format UDZO -imagekey zlib-level=9 -o "$DMG"
hdiutil verify "$DMG"

# Read the finished image back.
refuse() {
    hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
    rm -f "$DMG"
    stop "the image $1 It was removed."
}
hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MOUNT" "$DMG" >/dev/null
PACKED="$MOUNT/Knurl.app"
HOLDS="$(cd "$MOUNT" && LC_ALL=C ls -A | tr '\n' ' ')"
[[ "$HOLDS" == ".DS_Store .background.tiff Applications Knurl.app " ]] || refuse "holds $HOLDS, not the app, the link, the picture and the look."
[[ "$(readlink "$MOUNT/Applications")" == /Applications ]] || refuse "has a link that does not lead to /Applications."
codesign --verify --deep --strict "$PACKED" || refuse "holds an app whose signature does not hold."
SIGNATURE="$(codesign --display --verbose=4 "$PACKED" 2>&1)"
[[ "$(sed -n 's/^CDHash=//p' <<<"$SIGNATURE")" == "$BUILT" ]] || refuse "holds an app that is not the one this run built."
[[ "$(sed -n 's/^Identifier=//p' <<<"$SIGNATURE")" == "$RELEASE_ID" ]] || refuse "holds an app that is not named $RELEASE_ID."
[[ "$(plutil -extract CFBundleShortVersionString raw "$PACKED/Contents/Info.plist")" == "$VERSION" ]] || refuse "holds an app that is not version $VERSION."
SHUT="$(find "$PACKED" ! -type l \( ! -perm -044 -o \( -type d ! -perm -055 \) \) -print | sed -n 1p)"
[[ -z "$SHUT" && -n "$(find "$PACKED/Contents/MacOS/Knurl" -perm -055)" ]] \
    || refuse "holds an app that other accounts on a Mac could not open${SHUT:+ ($SHUT)}."
swift -suppress-warnings "$ROOT/Scripts/dmg-window.swift" check "$MOUNT" || refuse "has a window whose look does not read back."
hdiutil detach "$MOUNT" >/dev/null

echo
echo "Disk image:  $DMG"
echo "Size:        $(du -h "$DMG" | cut -f1 | tr -d ' ')"
echo "Contains:    Knurl.app $VERSION ($(lipo -archs "$APP/Contents/MacOS/Knurl")), not notarized"
echo "Bundle id:   $RELEASE_ID"
echo "Signed:      ${SIGNER:-ad-hoc}"
# The update check reads the version out of the tag, so the release has to carry exactly this one.
echo "Tag:         v$VERSION"
