cd /h/游戏资源/xiuxian-RPG/游戏源码
T=_tasks/puppet_god
bash $T/lock.sh take 250 || exit 1
bash $T/perf.sh pg "--rendering-method gl_compatibility" --mobile --touch
grep -h "慢帧" _shots/pg_pg_out.txt | head
bash $T/perf.sh pf ""
grep -h "慢帧" _shots/pg_pf_out.txt | head
rm -f _shots/preview/pg_skill_*.jpg
bash $T/run.sh skill 1280x720 "--fixed-fps 60" --pgt=skill --sec=330
TAIL=110 bash $T/run.sh m6 960x540 "--fixed-fps 60" --pgt=moves
bash $T/run.sh mash 960x540 "--fixed-fps 60" --pgt=mash --sec=180
bash $T/lock.sh free
bash $T/_out/pgargs.sh
