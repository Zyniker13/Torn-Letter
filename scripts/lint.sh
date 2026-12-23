#!/usr/bin/env bash
# Formatting and the shared package's checksums. Runs on Linux and the Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
swift format lint --strict --recursive Sources Tests App
sh Packages/ColorBook/Tools/checksums.sh
for script in scripts/*.sh; do bash -n "$script"; done
if grep -rnE '^import (SwiftUI|UIKit|AppKit|CoreGraphics|Combine)' Sources; then
    echo "Sources/ must build without Apple's UI frameworks" >&2
    exit 1
fi
echo "lint: OK"
