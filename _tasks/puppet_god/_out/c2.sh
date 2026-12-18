cd /h/游戏资源/xiuxian-RPG/游戏源码
rm -f _shots/preview/pg_d_*
bash _tasks/puppet_god/lock.sh take 170 || exit 1
r(){ echo "=== $*"; TAIL=40 timeout 400 bash _tasks/puppet_god/run.sh c2 "$1" "$2" --pgt=$3 --tag=$4 $5 $6 2>&1 | cut -c1-230; bash _tasks/puppet_god/stopmine.sh; }
r 1280x720 "--fixed-fps 60" flow:pull d_
r 1280x720 "--fixed-fps 60" flow:final d_
r 1280x720 "--fixed-fps 60" skill d_
bash _tasks/puppet_god/lock.sh free; echo ALLDONE
