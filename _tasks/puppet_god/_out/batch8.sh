cd /h/游戏资源/xiuxian-RPG/游戏源码
T=_tasks/puppet_god
bash $T/lock.sh take 200 || exit 1
bash $T/run.sh gi 1280x720 "--rendering-method gl_compatibility" --pgt=intro --tag=gl_ --mobile --touch
bash $T/run.sh ff 1280x720 "" --pgt=flow:final
bash $T/run.sh lod 1280x720 "--rendering-method gl_compatibility" --pgt=moves:palm,harp,duet --tag=gl_ --mobile --touch
python $T/sheet.py f4 4 560 "pg_finf*" "pg_gl_in*" "pg_gl_palm*" "pg_gl_harp*"
bash $T/perf.sh pg "--rendering-method gl_compatibility" --mobile --touch
bash $T/perf.sh pf ""
bash $T/lock.sh free
