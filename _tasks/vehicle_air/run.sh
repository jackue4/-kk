#!/bin/bash
# VA-01 进图实测：bash _tasks/vehicle_air/run.sh <标签> <段,段…> [引擎参数…]；MAP=sfgate 换图、ID=jet 只飞一架、RES=1600x900、UA="--touch" 加用户参数
T=$1; D=$2; shift 2
python -I _tasks/trailer/run_hidden.py . _shots/va$T --resolution ${RES:-1600x900} "$@" res://_tasks/vehicle_air/va_test.tscn -- ${RAID:---city-no-raid} ${MACHI:---city-machi=off} --map=${MAP:-city} --tag=$T --do=$D --city-hour=${HOUR:-13} ${ID:+--id=$ID} --cars-all $UA
grep -E "SCRIPT ERROR|ERROR|rror:" -A3 _shots/va${T}_err.txt | grep -v "leaked\|bage" | sort | uniq -c | sort -rn | head -${EN:-14}
grep -E "^\[va\]" _shots/va${T}_out.txt
