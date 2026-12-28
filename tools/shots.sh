#!/bin/sh
# Pulls the screenshots out of the last UI test into build/shots-$S and makes one sheet per 7.
cd "$(dirname "$0")/.." || exit 1
export S=${1:-big}
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
rm -rf build/shots-$S; xcrun xcresulttool export attachments --path "build/GuardUITests-${1:-big}.xcresult" --output-path build/shots-$S >/dev/null
python3 - <<'P'
import json,os,re
d="build/shots-"+os.environ["S"]
for t in json.load(open(d+'/manifest.json')):
    for a in t['attachments']:
        n=re.sub(r'_\d+_[0-9A-F-]{36}','',a['suggestedHumanReadableName']);os.rename(f"{d}/{a['exportedFileName']}",f"{d}/{n}")
P
ls build/shots-$S
