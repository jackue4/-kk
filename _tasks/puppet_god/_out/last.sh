cd /h/游戏资源/xiuxian-RPG/游戏源码
r(){ bash _tasks/puppet_god/lock.sh take 170 || { echo "NOLOCK $*"; return; }
echo "=== $*"; TAIL=100 timeout 400 bash _tasks/puppet_god/run.sh fl "$1" "$2" --pgt=$3 --tag=$4 $5 $6 2>&1 | grep -v "· 挨打" | cut -c1-260; bash _tasks/puppet_god/stopmine.sh; bash _tasks/puppet_god/lock.sh free; sleep 4; }
F="--fixed-fps 60"; G="--rendering-method gl_compatibility --fixed-fps 60"
r 844x390 "$G" flow n_ --mobile --touch
bash _tasks/puppet_god/_out/pgargs.sh
echo LASTDONE
