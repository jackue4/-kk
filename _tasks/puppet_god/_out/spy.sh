cd /h/游戏资源/xiuxian-RPG/游戏源码
bash _tasks/puppet_god/lock.sh take 100 || exit 1
TAIL=400 timeout 240 bash _tasks/puppet_god/run.sh spy 1280x720 "--disable-vsync --rendering-method gl_compatibility" --pgt=${1:-perf} --mobile --touch --pgspy > _tasks/puppet_god/_out/spy_${1:-perf}.log 2>&1
bash _tasks/puppet_god/stopmine.sh; bash _tasks/puppet_god/lock.sh free
