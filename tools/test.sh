#!/bin/sh
# Builds once, then runs logic tests and the full app flow at the same time, on a big and a small iPhone.
cd "$(dirname "$0")/.." || exit 1
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
mk() { xcrun simctl list devices | grep -q "$1 (" || xcrun simctl create "$1" "$2" >/dev/null; }
mk "Guard iPhone" com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro; mk "Guard Small" com.apple.CoreSimulator.SimDeviceType.iPhone-17e
xcodegen -q
xcodebuild build-for-testing -project Guard.xcodeproj -scheme GuardDemo -destination 'generic/platform=iOS Simulator' -derivedDataPath build/GuardDemo 2>&1 | grep -E "error:|FAILED" | sed "s|$PWD/||" | sort -u
r() { rm -rf "build/$1-$3.xcresult"; xcodebuild test-without-building -project Guard.xcodeproj -scheme GuardDemo -destination "platform=iOS Simulator,name=$2" -derivedDataPath build/GuardDemo -only-testing:"$1" -resultBundlePath "build/$1-$3.xcresult" 2>&1 | grep -E "swift:[0-9]+: (error|Test)|Test Case.*(failed|skipped)|Executed|^AI |TEST.*(SUCC|FAIL)" | grep -v "^20[0-9][0-9]-" | cut -c1-260 | sort -u | sed "s/^/[$1 $3] /"; }
# Logic first on the big one, flow on the small one; then the flow on the big one.
r GuardUITests "Guard Small" small & (r GuardTests "Guard iPhone" big; r GuardUITests "Guard iPhone" big) & wait
