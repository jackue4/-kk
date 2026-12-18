cd /h/游戏资源/xiuxian-RPG/游戏源码
T=_tasks/puppet_god
bash $T/lock.sh take 250 || exit 1
bash $T/run.sh tr 1280x720 "--disable-vsync" --pgt=perf --pgspy
bash $T/lock.sh free
