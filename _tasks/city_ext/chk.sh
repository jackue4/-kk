#!/bin/bash
# 语法检查 city_ext 全部脚本（在 游戏源码 目录跑）
G="D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
for f in ${@:-scripts/city_ext/*.gd}; do echo "== $f"; "$G" --headless --path . --check-only -s res://$f 2>&1 | grep -v "^Godot Engine\|^$" | head -12; done
