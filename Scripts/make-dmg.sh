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
# Developer ID), so expect Gatekeeper to block the first open of a downloaded copy; the README says what to do.
#
# The window's look is written by Scripts/dmg-window.swift, with no help from Finder, so no window opens
# while this runs. The picture is Resources/dmg-background.png, drawn by Scripts/make-dmg-background.swift.
# The finished image is mounted once more, out of Finder's sight, and read back: what it holds, that the app
# and the picture in it are the ones this run made, and that the look is the one written for it. However a
# run ends, by a check that fails, a step that fails or an interrupt, no image stays that was not read back
# to the end.
#
#   SIGN_ID     code-signing identity for the app inside. Without it the app is signed as a release is, with
#               the certificate that RELEASE_LEAF names below, and the script stops if the keychain does not
#               hold that one or the app comes out signed with anything else. With it the app is signed with
#               what it names, and only "-" gets an ad-hoc signature: SIGN_ID=- ./Scripts/make-dmg.sh is for
#               a fork, or for trying this script. An image is a release only if its app carries the release
#               certificate, and the script's last lines say whether it does.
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

APP="$ROOT/dist/Knurl.app"
STAGING="$ROOT/dist/dmg-staging"
WRITABLE="$ROOT/dist/dmg-staging.dmg"
MOUNT="$ROOT/dist/dmg-mount"
DMG=""      # the image, from the moment this run takes its name and removes an earlier one under it
PASSED=""   # set once the finished image has been read back to the end

# A volume sits on the mount point when that is on another device than the folder it is in.
mounted() { [[ -d "$MOUNT" && "$(stat -f %d "$MOUNT")" != "$(stat -f %d "$ROOT/dist")" ]]; }
# Spotlight and the like can hold a fresh volume for a moment, so a detach that fails is tried again.
detach() {
    local try
    for try in 1 2 3 4 5; do
        hdiutil detach "$MOUNT" -quiet 2>/dev/null && return 0
        sleep 1
    done
    return 1
}
# Nothing of a run stays attached or staged, this one's or an earlier one's. Forcing is for a volume that is
# given up anyway: the one being written is detached without it, further down, or the run stops.
sweep() {
    if mounted; then detach || hdiutil detach "$MOUNT" -force -quiet 2>/dev/null || true; fi
    if mounted; then
        echo "make-dmg: $MOUNT would not detach. Eject it by hand." >&2
    else
        rmdir "$MOUNT" 2>/dev/null || true
    fi
    rm -rf "$STAGING" "$WRITABLE"
}
# However the run ends. An image that was not read back to the end goes, whatever stopped the run.
tidy() {
    sweep
    if [[ -z "$PASSED" ]]; then
        [[ -z "$DMG" ]] || rm -f "$DMG"
        echo "make-dmg: Nothing was packed." >&2
    fi
}
trap tidy EXIT
stop() {
    echo "make-dmg: $1" >&2
    exit 1
}

if [[ -e "$APP" || -L "$APP" ]]; then
    stop "$APP is already there, and only an app that this run built is packed. Remove it and run this again. An image in dist is an earlier run's."
fi
# The update check reads the version out of the tag, so a release has to carry one that it can read. The
# reader is ReleaseVersion in Sources/KnurlCore/UpdateCheck.swift, and this takes nothing that it does not:
# the file's one line, one to three numbers, then at most a hyphen and words of letters, digits and hyphens
# with dots between them, as in 1.0.0-beta.2, and no longer than the reader takes with the tag's v in front.
VERSION="$(cat "$ROOT/VERSION" 2>/dev/null || true)"
IS_VERSION='^[0-9]{1,18}(\.[0-9]{1,18}){0,2}(-[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$'
if [[ ! "$VERSION" =~ $IS_VERSION || ${#VERSION} -gt 63 ]]; then
    stop "the VERSION file has to hold a version such as 1.2.3, on one line. It holds \"$VERSION\"."
fi
# BUNDLE_ID in the shell is for builds of your own. A release carries the one identifier, or macOS takes it
# for another app: its permissions, its settings and its saved password are all kept under that name.
RELEASE_ID=com.shameer.knurl
# An image from an earlier run would read as this run's if this one stops, whatever stops it from here on.
DMG="$ROOT/dist/Knurl-$VERSION.dmg"
[[ ! -e "$DMG" ]] || echo "make-dmg: removing the image of an earlier run, $DMG" >&2
rm -f "$DMG"
sweep

# Every release carries one signature, so that macOS can take a new version for the same app as the one
# before it and leave its Accessibility permission as it is. docs/limitations.md says how much of that has
# been seen. The certificate is told by the SHA-1 of its public part: a copy meets RELEASE_IS below, or it
# was not signed with it. Its name does not tell it, because docs/development.md has everybody who builds
# make a certificate of that name. Nor does what `codesign -d -r-` prints, because whoever signs a copy
# writes that text. A fork that publishes releases of its own puts the name and the hash of its own
# certificate here, and the hash in SECURITY.md.
RELEASE_SIGNER="Knurl Signing"
RELEASE_LEAF=66dada001445af338bedf58571773058bf763791
RELEASE_IS="certificate leaf = H\"$RELEASE_LEAF\""
AS_RELEASE=""
if [[ -z "${SIGN_ID:-}" ]]; then
    AS_RELEASE=1
    SIGN_ID="$RELEASE_SIGNER"
    # Read whole first: under pipefail a grep that stops at its first match fails the command that feeds it.
    IDENTITIES="$(security find-identity -p codesigning 2>/dev/null || true)"
    if ! grep -q -i -- "$RELEASE_LEAF \"$RELEASE_SIGNER\"" <<<"$IDENTITIES"; then
        stop "the certificate that releases are signed with (\"$RELEASE_SIGNER\", $RELEASE_LEAF) was not found in this keychain. For an image that is no release, signed ad-hoc: SIGN_ID=- ./Scripts/make-dmg.sh"
    fi
fi

BUNDLE_ID="$RELEASE_ID" SIGN_ID="$SIGN_ID" "$ROOT/Scripts/build-app.sh" ${1:+"$1"}
# From here on the app in dist is this run's own. One that is refused is removed: it would stop the next
# run, and it carries the release's name.
reject() { rm -rf "$APP"; stop "the app was removed: it $1"; }
SIGNER="$(codesign --display --verbose=4 "$APP" 2>&1 | sed -n 's/^Authority=//p' | sed -n 1p)" \
    || reject "has no signature that can be read."
# What counts is the certificate the app came out with. build-app.sh signs ad-hoc when the keychain's
# question about the key goes unanswered, and by its manual codesign signs nothing when two certificates in
# the keychain have the name it was given.
RELEASE_SIGNED=""
if codesign --verify -R="$RELEASE_IS" "$APP" 2>/dev/null; then RELEASE_SIGNED=1; fi
if [[ -n "$AS_RELEASE" && -z "$RELEASE_SIGNED" ]]; then
    [[ -z "$SIGNER" ]] || reject "was signed with another certificate, \"$SIGNER\", and not with the release certificate ($RELEASE_LEAF)."
    reject "came out signed ad-hoc, and not with the release certificate ($RELEASE_LEAF). If the keychain asked whether codesign may use the key, answer Always Allow. If the keychain holds two certificates named \"$RELEASE_SIGNER\", codesign uses neither."
fi
# Only "-" asks for an ad-hoc signature.
[[ "$SIGN_ID" == "-" || -n "$SIGNER" ]] || reject "came out signed ad-hoc, and not with \"$SIGN_ID\"."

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
detach || stop "the volume would not detach once the look was written, so what it holds cannot be trusted to be whole."
hdiutil convert "$WRITABLE" -format UDZO -imagekey zlib-level=9 -o "$DMG"
hdiutil verify "$DMG"

# Read the finished image back.
refuse() { stop "the image $1 It was removed."; }
hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MOUNT" "$DMG" >/dev/null
PACKED="$MOUNT/Knurl.app"
HOLDS="$(cd "$MOUNT" && LC_ALL=C ls -A | tr '\n' ' ')"
[[ "$HOLDS" == ".DS_Store .background.tiff Applications Knurl.app " ]] || refuse "holds $HOLDS, not the app, the link, the picture and the look."
[[ "$(readlink "$MOUNT/Applications")" == /Applications ]] || refuse "has a link that does not lead to /Applications."
# File for file, which takes in both halves of a universal binary.
diff -rq "$APP" "$PACKED" >/dev/null || refuse "holds an app that is not, file for file, the one this run built."
cmp -s "$STAGING/.background.tiff" "$MOUNT/.background.tiff" || refuse "holds a picture that is not the one this run made."
codesign --verify --deep --strict "$PACKED" || refuse "holds an app whose signature does not hold."
# The app was asked who signed it before it was packed. What goes out is the copy in the image, so that one
# is asked again: it has to name the same signer, and for a release it has to meet RELEASE_IS itself. If it
# does not, the app in dist is not the one that was tested, and it goes with the image.
PACKED_SIGNER="$(codesign --display --verbose=4 "$PACKED" 2>&1 | sed -n 's/^Authority=//p' | sed -n 1p)" || PACKED_SIGNER="?"
if [[ "$PACKED_SIGNER" != "$SIGNER" ]] || { [[ -n "$RELEASE_SIGNED" ]] && ! codesign --verify -R="$RELEASE_IS" "$PACKED" 2>/dev/null; }; then
    rm -rf "$APP"
    stop "the image holds an app that is not signed as the one this run built. The image and the app in dist were removed."
fi
[[ "$(codesign --display --verbose=4 "$PACKED" 2>&1 | sed -n 's/^Identifier=//p')" == "$RELEASE_ID" ]] || refuse "holds an app that is not named $RELEASE_ID."
[[ "$(plutil -extract CFBundleShortVersionString raw "$PACKED/Contents/Info.plist")" == "$VERSION" ]] || refuse "holds an app that is not version $VERSION."
SHUT="$(find "$PACKED" ! -type l \( ! -perm -044 -o \( -type d ! -perm -055 \) \) -print | sed -n 1p)"
[[ -z "$SHUT" && -n "$(find "$PACKED/Contents/MacOS/Knurl" -perm -055)" ]] \
    || refuse "holds an app that other accounts on a Mac could not open${SHUT:+ ($SHUT)}."
swift -suppress-warnings "$ROOT/Scripts/dmg-window.swift" check "$MOUNT" || refuse "has a window whose look does not read back."
PASSED=1

echo
echo "Disk image:  $DMG"
echo "Size:        $(du -h "$DMG" | cut -f1 | tr -d ' ')"
echo "Contains:    Knurl.app $VERSION ($(lipo -archs "$APP/Contents/MacOS/Knurl")), not notarized"
echo "Bundle id:   $RELEASE_ID"
if [[ -n "$RELEASE_SIGNED" ]]; then
    echo "Signed:      $SIGNER, the release certificate ($RELEASE_LEAF)"
else
    echo "Signed:      ${SIGNER:-ad-hoc}. No release: those carry the certificate \"$RELEASE_SIGNER\" ($RELEASE_LEAF)"
fi
# The update check reads the version out of the tag, so the release has to carry exactly this one.
echo "Tag:         v$VERSION"
