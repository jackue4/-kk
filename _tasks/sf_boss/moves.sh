#!/bin/bash
# 逐招拍：moves.sh "<招:阶段:n:dt:skip 其他参数>" …
cd "$(dirname "$0")/../.."
for x in "$@"; do set -- $x; IFS=: read m p n d s <<< "$1"; shift
 echo "== $m:$p"; _tasks/sf_boss/run.sh mv_$m$p -- --sfb=move:$m:$p --n=$n --dt=$d --skip=${s:-0} --no-aid "$@" | grep -v "OK  \|se-deck\|sf-boss\|模式\|开打准备"
 python -I -X utf8 _tasks/sf_boss/sheet.py sh_$m$p 4 480 "sfb_${m}${p}_*"; done
