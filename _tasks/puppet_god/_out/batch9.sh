cd /h/游戏资源/xiuxian-RPG/游戏源码
T=_tasks/puppet_god
bash $T/lock.sh take 250 || exit 1
bash $T/run.sh lod 1280x720 "--rendering-method gl_compatibility" --pgt=lod --mobile --touch
bash $T/run.sh lod3 1280x720 "--rendering-method gl_compatibility" --pgt=moves:palm,harp,clap,duet --tag=gl_ --mobile --touch
bash $T/run.sh in 1280x720 "" --pgt=intro
bash $T/run.sh fp 1280x720 "" --pgt=flow
python $T/sheet.py f5 4 560 "pg_gl_palm*" "pg_gl_harp*" "pg_gl_clap*" "pg_gl_duet*" "pg_in_*" "pg_qte*" "pg_p3*"
bash $T/perf.sh pg "--rendering-method gl_compatibility" --mobile --touch
bash $T/perf.sh pf ""
bash $T/lock.sh free
