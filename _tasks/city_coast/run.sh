#!/bin/bash
# 导入新贴图 + 隐藏窗口拍一轮：bash _tasks/city_coast/run.sh <tag> [机位前缀,逗号分开] [额外引擎参数…]；NOIMP=1 跳过导入
T=$1; O=$2; shift 2
G="D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
[ -z "$NOIMP" ] && "$G" --headless --path . --import > _shots/co_import.txt 2>&1
python -I _tasks/trailer/run_hidden.py . _shots/co$T --resolution ${RES:-1280x720} "$@" res://scripts/city/city_test.tscn -- --city-no-raid ${MODE:---co-shot} --tag=$T ${O:+--only=$O} $GAME
grep -E "ERROR|error|WARN" _shots/co${T}_err.txt | grep -v bage | sort | uniq -c | sort -rn | head -12
grep -E "city-coast|co-perf|co-test|co-ride|co-shot" _shots/co${T}_out.txt
echo done
