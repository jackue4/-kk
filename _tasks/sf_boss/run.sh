#!/bin/bash
# 用法：_tasks/sf_boss/run.sh <日志名> [--gl] [--res WxH] -- <自检参数…>
cd "$(dirname "$0")/../.."
L=$1; shift; R=1600x900; X=()
while [ "$1" != "--" ]; do case "$1" in --gl) X+=(--rendering-method gl_compatibility);; --res) shift; R=$1;; esac; shift; done; shift
python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/sfb_$L --resolution $R "${X[@]}" res://scripts/sf_boss/sf_boss_test.tscn -- "$@" --max-lv --profile-tag=sfb_$L --sf-no-raid >/dev/null
grep -a "\[sfb\]\|se-deck\|sf-boss\|bk-" _shots/sfb_${L}_out.txt | cut -c1-400
grep -a "SCRIPT ERROR\|SHADER ERROR\|^ERROR\|WARNING\|^ *at:\|res://" _shots/sfb_${L}_err.txt | grep -v "OUT_OF_HOST\|command_queue_execute" | sort | uniq -c | sort -rn | head -${ERRN:-14}
