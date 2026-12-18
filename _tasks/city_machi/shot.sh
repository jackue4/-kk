#!/bin/bash
# 用法：bash _tasks/city_machi/shot.sh <标记> <机位前缀,…> [额外参数…]；GL=1 走网页档，RES=宽x高，MODE=perf 量性能
cd "$(dirname "$0")/../.."; T=$1; O=$2; shift 2
G=""; [ -n "$GL" ] && G="--rendering-method gl_compatibility"; M=${MODE:-shot}
python _tasks/trailer/run_hidden.py . _shots/_mc_$T $G --resolution ${RES:-1600x900} res://scripts/city/city_test.tscn -- --max-lv --city-no-raid --city-hour=${HOUR:-10} --cel=3 --mc-$M --tag=$T --only=$O "$@"
grep -E "SCRIPT ERROR|SHADER ERROR|Parse Error|mc-perf|\[city-machi\]|:[0-9]+ - " _shots/_mc_${T}_out.txt _shots/_mc_${T}_err.txt | head -${LINES_MAX:-40}
