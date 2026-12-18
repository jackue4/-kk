#!/bin/bash
# 跑一招并拼联系表：mv.sh <招[:阶段]> <张数> <列数> [其它 -- 后的参数...]
cd "$(dirname "$0")/../.."
mv="$1"; n="$2"; cols="$3"; shift 3
nm="${mv%%:*}"
python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/ttb_mv_$nm res://scripts/tt_boss/tt_boss_test.tscn -- --ttb=move:$mv --n=$n "$@" 2>&1 | tail -1
grep -n "\[ttb\]" _shots/ttb_mv_${nm}_out.txt | tail -6
grep -v "^$" _shots/ttb_mv_${nm}_err.txt | grep -iv "leaked\|RID\|ObjectDB\|resources still in use\|Orphan" | head -30
tag=""
for a in "$@"; do case "$a" in --tag=*) tag="${a#--tag=}_";; esac; done
python -I -X utf8 _tasks/tt_boss/sheet.py ttb_${tag}${nm}_ $n $cols
