#!/bin/sh
# Tests the guard's on-device AI on this Mac (the simulator can't run it). Same code and cases as the app.
cd "$(dirname "$0")/.." || exit 1
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
O=build/mac-ai; mkdir -p $O
python3 - <<'P'
import re
t=open('Tests/DeviceAITests.swift').read()
b=re.sub(r'(?m)^\s*(try XCTSkipIf|XCTAssert).*\n','',t[t.index('        let lab ='):t.rindex('    }\n}')])
open('build/mac-ai/main.swift','w').write('import Foundation\nfunc run() async throws {\n'+b+'\nprint("AI WRONGLY OPENED", opened)\n}\ntry await run()\n')
open('build/mac-ai/stub.swift','w').write('import Foundation\nenum Shared { static let defaults = UserDefaults.standard }\nenum Day { static let startHour = 4 }\n')
P
xcrun swiftc -swift-version 5 App/Judge.swift App/AIJudges.swift App/CueJudge.swift App/DayPlan.swift App/TaskSize.swift App/Memory.swift $O/stub.swift $O/main.swift -o $O/run 2>&1 | grep error; $O/run
