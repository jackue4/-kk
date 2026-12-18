#!/bin/bash
cd "$(dirname "$0")/../.."
for f in scripts/sf_boss/*.gd; do "D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --check-only -s res://$f 2>&1 | grep -v "^$\|^Godot" | head -5; done; echo chk done
