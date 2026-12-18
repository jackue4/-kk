cd /h/游戏资源/xiuxian-RPG/游戏源码
rm -f _shots/preview/pg_c_*
bash _tasks/puppet_god/lock.sh take 170 || exit 1
for m in intro flow:pull moves:palm,clap,flick,needle,harp flow:final; do
echo "=== $m"; TAIL=40 timeout 300 bash _tasks/puppet_god/run.sh c1 1280x720 "--fixed-fps 60" --pgt=$m --tag=c_ 2>&1 | cut -c1-230
bash _tasks/puppet_god/stopmine.sh
done
bash _tasks/puppet_god/lock.sh free; echo ALLDONE
