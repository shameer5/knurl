#!/bin/bash
# Runs the gesture engine tests.
# With only the Command Line Tools installed (no Xcode), SwiftPM cannot find Swift Testing on its own,
# so point it at the copy that ships inside the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")/.."

CLT=/Library/Developer/CommandLineTools
if [[ "$(xcode-select -p)" == "$CLT" ]]; then
    F="$CLT/Library/Developer/Frameworks"
    exec swift test \
        -Xswiftc "-F$F" -Xlinker "-F$F" \
        -Xlinker -rpath -Xlinker "$F" \
        -Xlinker -rpath -Xlinker "$CLT/Library/Developer/usr/lib" \
        -Xswiftc -plugin-path -Xswiftc "$CLT/usr/lib/swift/host/plugins/testing" "$@"
fi
exec swift test "$@"
