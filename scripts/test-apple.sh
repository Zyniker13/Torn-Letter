#!/usr/bin/env bash
# The Mac checks: the app's unit and UI tests on an iPhone simulator, UI tests on an iPad
# simulator, package and unit tests on the Mac, and unsigned Release archives.
#   scripts/test-apple.sh [iphone|ipad|mac|archive]   one part, or all of them
set -euo pipefail
cd "$(dirname "$0")/.."
part="${1:-all}"
derived="$PWD/.build/DerivedData"
# Each run gets its own folder, because Xcode refuses to write over an earlier result.
results="$PWD/.build/results/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$results"
(cd App && xcodegen generate --quiet)

simulator() {
    xcrun simctl list devices available | grep -E "^    $1" | tail -1 | grep -Eo '[A-F0-9-]{36}' ||
        { echo "no $1 simulator" >&2; exit 1; }
}

run() {  # run <name> <scheme> <xcodebuild arguments...>
    local name="$1" scheme="$2"
    shift 2
    (cd App && xcodebuild -project TornLetter.xcodeproj -scheme "$scheme" -derivedDataPath "$derived" \
        -resultBundlePath "$results/$name.xcresult" "$@") >"$results/$name.log" 2>&1 || {
        grep -E "error:|Test Case.*failed|✘|\*\* .* FAILED" "$results/$name.log" | sort -u | head -60 >&2
        tail -25 "$results/$name.log" >&2
        echo "test-apple: $name FAILED" >&2
        exit 1
    }
    # A warning in this repository's own code fails the build.
    if grep -E "/(App|Sources)/.*warning:" "$results/$name.log" | sort -u; then
        echo "test-apple: warnings in $name" >&2
        exit 1
    fi
    echo "test-apple: $name OK"
}

if [ "$part" = iphone ] || [ "$part" = all ]; then
    phone=$(simulator "iPhone [0-9]+")
    xcrun simctl bootstatus "$phone" -b >/dev/null
    run iphone TornLetter -destination "id=$phone" test
fi
if [ "$part" = ipad ] || [ "$part" = all ]; then
    pad=$(simulator "iPad")
    xcrun simctl bootstatus "$pad" -b >/dev/null
    run ipad TornLetter -destination "id=$pad" -only-testing:TornLetterUITests test
fi
if [ "$part" = mac ] || [ "$part" = all ]; then
    swift test
    run mac TornLetterMac -destination "platform=macOS" CODE_SIGN_IDENTITY=- test
fi
if [ "$part" = archive ] || [ "$part" = all ]; then
    for system in iOS macOS; do
        run "archive-$system" TornLetter -configuration Release -destination "generic/platform=$system" \
            -archivePath "$results/$system.xcarchive" CODE_SIGNING_ALLOWED=NO archive
    done
fi
