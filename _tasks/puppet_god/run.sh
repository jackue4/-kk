#!/bin/bash
# bash _tasks/puppet_god/run.sh <日志名> <分辨率> "<引擎参数>" <游戏参数...>   要先 lock.sh take
cd /h/游戏资源/xiuxian-RPG/游戏源码
n=$1; r=$2; e=$3; shift 3
python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/pg_$n --resolution $r $e res://scripts/puppet_god/puppet_god_test.tscn -- "$@" --max-lv
grep -h "\[pgt\]\|\[boss\]\|\[puppet_god\]" _shots/pg_${n}_out.txt | grep -v "\[shot\]" | tail -${TAIL:-60}
echo "--- errors"; grep -h "SCRIPT ERROR\|SHADER ERROR\|^ERROR\|Parse Error" -A2 _shots/pg_${n}_err.txt _shots/pg_${n}_out.txt | sort | uniq -c | sort -rn | head -${EN:-24}
