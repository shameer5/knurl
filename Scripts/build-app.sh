#!/bin/bash
# Turns the SwiftPM build into a signed app bundle. The Command Line Tools are enough; no Xcode needed.
#
#   ./Scripts/build-app.sh               release build -> dist/Knurl.app
#   ./Scripts/build-app.sh --dev         debug build with the developer tools -> dist/Knurl Dev.app
#   ./Scripts/build-app.sh --universal   arm64 + x86_64 in one binary (default: this Mac's architecture)
#
#   BUNDLE_ID   bundle identifier, default com.shameer.knurl. --dev appends ".dev", so the dev app
#               keeps its own settings and permissions.
#   SIGN_ID     code-signing identity. Default: the identity named "Knurl Signing" if your keychain has one,
#               otherwise "-" (ad-hoc). With a signature that stays the same from build to build, macOS keeps
#               the Accessibility permission across rebuilds. docs/development.md, "Keeping permissions across rebuilds".
#
# The app is not sandboxed: it loads private frameworks with dlopen and uses an event tap, and the sandbox
# forbids both. Every build is signed with the hardened runtime, and with one entitlement, the one in
# Resources/Knurl.entitlements. Under the hardened runtime an app needs it before macOS will even ask the user
# whether it may control a player. Nothing else Knurl does needs one: the frameworks it loads are Apple's own,
# and it runs no code but its own.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DEV=0
UNIVERSAL=0
for arg in "$@"; do
    case "$arg" in
        --dev) DEV=1 ;;
        --universal) UNIVERSAL=1 ;;
        *) echo "usage: ./Scripts/build-app.sh [--dev] [--universal]" >&2; exit 2 ;;
    esac
done

BUNDLE_ID="${BUNDLE_ID:-com.shameer.knurl}"
# A certificate you made yourself is only good for telling macOS that two builds are the same app.
LOCAL_ID="Knurl Signing"
if [[ -z "${SIGN_ID:-}" ]]; then
    # Not `find-identity -v`: that lists trusted identities only, and a certificate you made yourself is not
    # trusted until you say so in Keychain Access. codesign signs with it either way.
    if security find-identity -p codesigning 2>/dev/null | grep -q "\"$LOCAL_ID\""; then SIGN_ID="$LOCAL_ID"; else SIGN_ID="-"; fi
fi
if [[ $DEV == 1 ]]; then
    CONFIG=debug
    NAME="Knurl Dev"
    BUNDLE_ID="$BUNDLE_ID.dev"
else
    CONFIG=release
    NAME="Knurl"
fi
VERSION=0.2.0
if [[ -f VERSION ]]; then VERSION="$(tr -d '[:space:]' < VERSION)"; fi
BUILD="$(date -u +%Y%m%d.%H%M%S)"
APP="$ROOT/dist/$NAME.app"

# 1. Build.
if [[ $UNIVERSAL == 1 ]]; then
    # `swift build --arch arm64 --arch x86_64` needs Xcode. Without it: one build per triple, joined with lipo.
    SLICES=()
    for arch in arm64 x86_64; do
        triple="$arch-apple-macosx14.0"
        scratch="$ROOT/.build/universal/$arch"
        echo "==> swift build -c $CONFIG ($arch)"
        if ! swift build -c "$CONFIG" --product Knurl --triple "$triple" --scratch-path "$scratch"; then
            echo "build-app: this toolchain could not build $triple, so there is no universal binary." >&2
            echo "build-app: run without --universal for a build that runs on this Mac's architecture." >&2
            exit 1
        fi
        SLICES+=("$(swift build -c "$CONFIG" --triple "$triple" --scratch-path "$scratch" --show-bin-path)/Knurl")
    done
    BUILT="$ROOT/.build/universal/Knurl"
    lipo -create "${SLICES[@]}" -output "$BUILT"
else
    echo "==> swift build -c $CONFIG"
    swift build -c "$CONFIG" --product Knurl
    BUILT="$(swift build -c "$CONFIG" --show-bin-path)/Knurl"
fi

# 2. Guard. The developer tools sit behind `#if DEBUG`: a release binary must contain none of these
#    strings, and a dev binary all of them. Keep at least one marker longer than 15 bytes: the optimizer
#    stores shorter literals inline, where `strings` cannot see them. In an optimized build "--snapshot"
#    is only found through Snapshot's usage line, and "--selftest" and "--glossary" not at all.
MARKERS=(--selftest --snapshot --glossary --glass-pad --pretend-update "Knurl Debug Console" "raw samples saved to" "palm-taps-journal.txt" "overlay-journal.txt" "a slide would find nothing to scrub" "nothing to scrub: play something" "the app in front takes no seek keys" "waiting for a browser in front whose page shows a seek bar")
STRINGS="$(strings -a "$BUILT")"
BAD=0
for marker in "${MARKERS[@]}"; do
    if grep -q -F -- "$marker" <<<"$STRINGS"; then present=1; else present=0; fi
    if [[ $present != "$DEV" ]]; then
        BAD=1
        if [[ $DEV == 1 ]]; then
            echo "build-app: the dev binary has no \"$marker\"; the developer tools were not compiled in." >&2
        else
            echo "build-app: the release binary contains \"$marker\"; developer tools must stay behind #if DEBUG." >&2
        fi
    fi
done
if [[ $BAD == 1 ]]; then
    echo "build-app: stopping; nothing was packaged." >&2
    exit 1
fi

# 3. Assemble the bundle.
if [[ ! -f Resources/AppIcon.icns ]]; then
    echo "==> Drawing the icon"
    swift "$ROOT/Scripts/make-icon.swift"
fi
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILT" "$APP/Contents/MacOS/Knurl"
if [[ $DEV == 0 ]]; then
    # Debug symbols name the folder the app was built in. Drop them; function names stay for crash logs.
    strip -S -no_code_signature_warning "$APP/Contents/MacOS/Knurl"
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$NAME</string>
    <key>CFBundleExecutable</key>
    <string>Knurl</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Then a slide along an edge of the trackpad can move the playback position. Knurl asks where the player is, how long the track is and whether it plays, and nothing else.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

# 4. Sign. The hardened runtime goes on whatever the identity: it is what keeps another program from starting
#    Knurl with code of its own inside. A secure timestamp only means something with a real identity.
ENTITLEMENT="com.apple.security.automation.apple-events"
SIGN_ARGS=(--force --identifier "$BUNDLE_ID" --options runtime --entitlements Resources/Knurl.entitlements)
if [[ "$SIGN_ID" != "-" && "$SIGN_ID" != "$LOCAL_ID" ]]; then SIGN_ARGS+=(--timestamp); fi
echo "==> codesign"
if [[ "$SIGN_ID" == "$LOCAL_ID" ]]; then
    # The first time, macOS asks whether codesign may use the key. Nobody may be there to answer, so the wait
    # is bounded, and without an answer the build is signed ad-hoc as before.
    codesign "${SIGN_ARGS[@]}" --sign "$SIGN_ID" "$APP" &
    SIGNING=$!
    # The timer writes nowhere. Otherwise its sleep outlives the build and holds a pipe open for 45 seconds.
    ( sleep 45; kill "$SIGNING" 2>/dev/null ) >/dev/null 2>&1 &
    WATCH=$!
    SIGNED=0
    wait "$SIGNING" 2>/dev/null || SIGNED=$?
    # Stopped quietly: the shell would otherwise report the timer as "Terminated" in a build that went well.
    { kill "$WATCH" && wait "$WATCH"; } 2>/dev/null || true
    if [[ $SIGNED != 0 ]]; then
        echo "build-app: could not sign with \"$LOCAL_ID\" (was the keychain's question answered with Always Allow?). Signing ad-hoc." >&2
        SIGN_ID="-"
        # A codesign that was stopped leaves its half-written copy of the binary behind. Signed in, it is a
        # sealed file that is gone a moment later, and the check below fails.
        find "$APP" -name '*.cstemp' -delete
        codesign "${SIGN_ARGS[@]}" --sign - "$APP"
    fi
else
    codesign "${SIGN_ARGS[@]}" --sign "$SIGN_ID" "$APP"
fi

# 5. Check, then report.
plutil -lint "$APP/Contents/Info.plist"
codesign --verify --deep --strict --verbose=2 "$APP"
# Without the hardened runtime another program can start Knurl with code of its own inside it, and that code
# reads the saved unlock password as Knurl would, with no question from the keychain.
# Read whole first: under pipefail a grep that stops at its first match fails the codesign that feeds it.
SIGNATURE="$(codesign --display --verbose=2 "$APP" 2>&1)"
if ! grep -q -E '^CodeDirectory .*flags=0x[0-9a-f]+\([a-z,-]*runtime' <<<"$SIGNATURE"; then
    rm -rf "$APP"
    echo "build-app: the app was signed without the hardened runtime. It was removed; nothing was packaged." >&2
    exit 1
fi
# The one entitlement, and no other: without it no player can be connected, and the pages say that there is one.
# Of an app with none codesign prints nothing, and plutil fails on that.
ENTITLED="$(codesign --display --entitlements - --xml "$APP" 2>/dev/null | plutil -convert json -o - - 2>/dev/null || true)"
if [[ "$ENTITLED" != "{\"$ENTITLEMENT\":true}" ]]; then
    rm -rf "$APP"
    echo "build-app: the app was signed with these entitlements and should have $ENTITLEMENT alone: ${ENTITLED:-none}. It was removed; nothing was packaged." >&2
    exit 1
fi

echo
echo "Bundle:        $APP"
echo "Version:       $VERSION ($BUILD)"
echo "Bundle id:     $BUNDLE_ID"
echo "Architecture:  $(lipo -archs "$APP/Contents/MacOS/Knurl")"
echo "Size:          $(du -sh "$APP" | cut -f1 | tr -d ' ')"
if [[ "$SIGN_ID" == "-" ]]; then
    echo "Signed:        ad-hoc"
    echo
    echo "Note: macOS ties the Accessibility permission to the code signature, and an ad-hoc signature changes"
    echo "with every build. After a rebuild, click Grant access in the app's settings: it clears the old entry and"
    echo "asks again. A certificate named \"$LOCAL_ID\" in your keychain ends that; docs/development.md says how to make one."
    echo "Players are expected to need connecting again after a rebuild too, which nobody has tried."
else
    echo "Signed:        $SIGN_ID"
fi
