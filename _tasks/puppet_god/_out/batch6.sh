cd /h/游戏资源/xiuxian-RPG/游戏源码
T=_tasks/puppet_god
bash $T/lock.sh take 170 || exit 1
bash $T/others.sh wait 80
TAIL=60 bash $T/run.sh pg 1280x720 "--disable-vsync --rendering-method gl_compatibility" --pgt=perf --mobile --touch
bash $T/others.sh wait 30
TAIL=60 bash $T/run.sh pf 1280x720 "--disable-vsync" --pgt=perf
bash $T/others.sh
bash $T/run.sh ff 1280x720 "" --pgt=flow:final
bash $T/run.sh gi 1280x720 "--rendering-method gl_compatibility" --pgt=intro --tag=gl_
bash $T/lock.sh free
python $T/sheet.py f4 3 640 "pg_finf*" "pg_gl_in*"
