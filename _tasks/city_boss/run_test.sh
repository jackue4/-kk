#!/bin/bash
# 隐藏窗口跑一次 Boss 战自检：bash _tasks/city_boss/run_test.sh <all|moves|intro|die|ground|cam> <标签> [--gl] [--phone] [其它传给游戏的参数…]
# 日志 = $TEMP/cbt_<标签>_out.txt / _err.txt，截图 = _shots/preview/cb_<标签>_*.jpg
mode=$1; tag=$2; shift 2
eng=(); usr=(); res=1600x900
for a in "$@"; do
  case $a in --gl) eng+=(--rendering-method gl_compatibility);; --phone) res=1701x900; usr+=(--touch);; *) usr+=("$a");; esac
done
log="$TEMP/cbt_$tag"
timeout 580 python -I -X utf8 _tasks/trailer/run_hidden.py . "$log" --resolution $res "${eng[@]}" res://scripts/city_boss/boss_test.tscn -- --max-lv --cb-test=$mode --tag=$tag --profile-tag=cbfx "${usr[@]}"
grep -E "cb-test\].*(OK|FAIL|结果|最慢|超过|拆城)|city-boss\]" "${log}_out.txt"
grep -iE "error|at:" "${log}_err.txt" | sort | uniq -c | sort -rn | head -12
