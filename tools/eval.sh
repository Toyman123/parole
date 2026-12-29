#!/bin/sh
# Scores the guard on this Mac. Usage: tools/eval.sh dev|test   (only use test for final numbers)
cd "$(dirname "$0")/.." || exit 1
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
O=build/eval; mkdir -p $O eval/results
printf 'import Foundation\nenum Shared { static let defaults = UserDefaults.standard }\nenum Day { static let startHour = 4 }\n' > $O/stub.swift
xcrun swiftc -swift-version 5 App/Judge.swift App/AIJudges.swift App/CueJudge.swift App/DayPlan.swift App/TaskSize.swift App/Memory.swift $O/stub.swift eval/main.swift -o $O/run 2>&1 | grep error:
[ -n "$1" ] && $O/run eval/cases.json "eval/results/$1.json" "$1" $2 && python3 eval/score.py "eval/results/$1.json"
