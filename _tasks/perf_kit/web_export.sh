#!/bin/bash
# PK-01：导出网页版到自己的目录（不碰 xian_web_export），index.html 换成占位页、真页面叫 game.html（预览服务器开的标签页不会把整个游戏也跑起来抢 CPU）
set -e
cd "$(dirname "$0")/../.."
OUT=${1:-C:/Users/chenyahan/xian_web_pk}
mkdir -p "$OUT"
"D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --export-release "Web" "$OUT/index.html" > "$OUT/export.log" 2>&1
mv -f "$OUT/index.html" "$OUT/game.html"
echo '<meta charset="utf-8"><title>PK-01</title>探针目录：真页面是 game.html（别在这里开，会抢压测的 CPU）' > "$OUT/index.html"
ls -la "$OUT/index.pck"; grep -c "ERROR" "$OUT/export.log" || true
