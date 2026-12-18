#!/bin/bash
# VH-01 进图实测：bash _tasks/vehicle/run.sh <标签> <段,段…> [引擎参数…]；MAP=sfgate 换图、RES=1701x900、UA="--touch --city-hour=20" 加用户参数
T=$1; D=$2; shift 2
python -I _tasks/trailer/run_hidden.py . _shots/vh$T --resolution ${RES:-1600x900} "$@" res://_tasks/vehicle/vh_test.tscn -- ${RAID:---city-no-raid} ${MACHI:---city-machi=off} --map=${MAP:-city} --tag=$T --do=$D --city-hour=${HOUR:-13} $UA
grep -E "SCRIPT ERROR|ERROR|rror:" -A3 _shots/vh${T}_err.txt | grep -v "leaked\|bage" | sort | uniq -c | sort -rn | head -${EN:-14}
grep -E "^\[vh\]" _shots/vh${T}_out.txt
