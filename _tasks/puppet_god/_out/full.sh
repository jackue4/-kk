cd /h/游戏资源/xiuxian-RPG/游戏源码
L=_tasks/puppet_god/_out/full.log
r(){ bash _tasks/puppet_god/lock.sh take 170 || { echo "NOLOCK $*"; return; }
echo "=== $*"; TAIL=100 timeout 560 bash _tasks/puppet_god/run.sh fl "$1" "$2" --pgt=$3 --tag=$4 $5 $6 2>&1 | grep -v "· 挨打" | cut -c1-260; bash _tasks/puppet_god/stopmine.sh; bash _tasks/puppet_god/lock.sh free; sleep 6; }
F="--fixed-fps 60"; G="--rendering-method gl_compatibility --fixed-fps 60"
r 1280x720 "$F" moves f_
r 1280x720 "$F" intro f_
r 1280x720 "$F" flow f_
r 1280x720 "$F" skill f_
r 1280x720 "$F" mash f_
r 844x390 "$G" flow g_ --mobile --touch
r 844x390 "$G" flow:final g_ --mobile --touch
r 844x390 "$G" flow:ult g_ --mobile --touch
r 1280x720 "$G" god g_
r 1280x720 "$F" flow:ult h_
r 1280x720 "$F" flow:ultfail h_
r 1280x720 "$F" moves:gaze,breath h_
echo ALLDONE
