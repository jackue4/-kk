#!/bin/bash
cd "H:/游戏资源/xiuxian-RPG/游戏源码" || exit 1
for f in "$@"; do echo "== $f"; timeout 100 /d/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --check-only -s res://$f 2>&1 | grep -iE "error|parse|warn" | head -8; done
