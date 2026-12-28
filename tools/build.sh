#!/bin/sh
# Builds both versions at once. Usage: tools/build.sh
cd "$(dirname "$0")/.." || exit 1
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
xcodegen -q
b() { xcodebuild -project Guard.xcodeproj -scheme "$1" -destination "$2" -derivedDataPath "build/$1" build CODE_SIGNING_ALLOWED="$3" 2>&1 | grep -E "^/.*(error|warning):|^error|BUILD (SUCC|FAIL)" | sort -u | sed "s|$PWD/||; s/^/[$1] /"; }
b GuardDemo 'generic/platform=iOS Simulator' YES & b Guard 'generic/platform=iOS' NO & wait
