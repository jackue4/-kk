#!/bin/bash
# 用法：_tasks/city_boss/lab.sh <效果,效果> [标签] [--gl]   → _shots/preview/cbfx_<标签>_<效果>.jpg
cd "$(dirname "$0")/../.."
FX=$1; TAG=${2:-a}; shift 2; X=(); Y=()
while [ $# -gt 0 ]; do case "$1" in --gl) X+=(--rendering-method gl_compatibility);; *) Y+=("$1");; esac; shift; done
timeout 110 python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/cbfx_$TAG "${X[@]}" -s res://_tasks/city_boss/fx_lab.gd -- --fx=$FX --tag=$TAG "${Y[@]}" >/dev/null
grep -a "\[cbfx\]" _shots/cbfx_${TAG}_out.txt
grep -a -A4 "SCRIPT ERROR\|SHADER ERROR\|^ERROR\|Parse Error" _shots/cbfx_${TAG}_err.txt | head -${ERRN:-20}
