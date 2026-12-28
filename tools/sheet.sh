#!/bin/sh
# tools/sheet.sh out.png name name ... : puts screenshots side by side (needs the cached Chromium)
cd "$(dirname "$0")/../build/shots-${S:-big}" || exit 1
o=$1; shift; h='<body style="margin:0;display:flex;gap:6px;background:#444">'; for i in "$@"; do h="$h<img src=$i.png height=860>"; done; echo "$h" > s.html
B=$(ls -d ~/Library/Caches/ms-playwright/chromium-1260/*/*.app/Contents/MacOS/*|head -1)
"$B" --headless=new --hide-scrollbars --allow-file-access-from-files --user-data-dir="$PWD/../prof-${S:-big}" --window-size=$(($# * 402)),860 --screenshot="$PWD/$o" "file://$PWD/s.html" >/dev/null 2>&1
