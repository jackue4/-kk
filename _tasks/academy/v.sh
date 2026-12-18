#!/bin/bash
# 学院大厅看图：bash _tasks/academy/v.sh 名 钟点,钟点 机位,机位 [web]
cd "H:/游戏资源/xiuxian-RPG/游戏源码" || exit 1
EX=""
[ "$4" = "web" ] && EX="--rendering-method gl_compatibility"
rm -f _shots/acv_out.txt _shots/acv_err.txt
timeout 400 python -I _tasks/trailer/run_hidden.py . _shots/acv --resolution ${RES:-1280x720} $EX -s res://_tasks/academy/view.gd -- --tag=$1 --hours=$2 --views=$3
grep "view\]" _shots/acv_out.txt
grep -iE "error|at:|line" _shots/acv_err.txt | sort | uniq -c | sort -rn | head -${N:-14}
