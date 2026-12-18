cd /h/游戏资源/xiuxian-RPG/游戏源码
while ! grep -q ALLDONE _tasks/puppet_god/_out/full.log; do sleep 5; done
r(){ bash _tasks/puppet_god/lock.sh take 170 || { echo "NOLOCK $*"; return; }
echo "=== $*"; TAIL=100 timeout 560 bash _tasks/puppet_god/run.sh fl "$1" "$2" --pgt=$3 --tag=$4 $5 $6 2>&1 | grep -v "· 挨打" | cut -c1-260; bash _tasks/puppet_god/stopmine.sh; bash _tasks/puppet_god/lock.sh free; sleep 6; }
F="--fixed-fps 60"; G="--rendering-method gl_compatibility --fixed-fps 60"
r 1280x720 "$F" flow h_
r 1280x720 "$F" flow:ultfail h_
r 1280x720 "$F" moves h_
r 844x390 "$G" moves:slam,duet,clap,flick,palm,harp k_ --mobile --touch
bash _tasks/puppet_god/lock.sh take 170 && {
echo "=== perf gl"; timeout 900 bash _tasks/puppet_god/perf.sh pfg "--rendering-method gl_compatibility" --mobile --touch; bash _tasks/puppet_god/stopmine.sh
echo "=== perf pc"; timeout 900 bash _tasks/puppet_god/perf.sh pfd ""; bash _tasks/puppet_god/stopmine.sh
bash _tasks/puppet_god/lock.sh free; }
echo ALL2
