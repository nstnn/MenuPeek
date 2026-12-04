#!/bin/bash
# Unregister MenuPocket app copies in the Trash from LaunchServices.
# macOS re-registers a test host or fixture after it is moved to the Trash, which leaves
# runnable copies in Spotlight and "Open With". Run this after trashing temporary apps.
# It only unregisters; it never deletes files or touches /Applications/MenuPocket.app.
set -euo pipefail
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
trash="$HOME/.Trash/"
count=0
while IFS= read -r path; do
    [[ "$path" == "$trash"* ]] || continue
    "$lsregister" -u "$path" 2>/dev/null || true
    echo "unregistered: $path"
    count=$((count + 1))
done < <("$lsregister" -dump 2>/dev/null \
    | sed -nE 's/^path: +(.*\/\.Trash\/MenuPocket[^/]*\.app[^/]*) \(0x[0-9a-f]+\)$/\1/p' | sort -u)
left=$("$lsregister" -dump 2>/dev/null | grep -cE '^path: +.*/\.Trash/MenuPocket[^/]*\.app' || true)
echo "unregistered $count Trash copies; still registered: $left"
[[ "$left" == 0 ]]
