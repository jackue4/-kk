cd /h/游戏资源/xiuxian-RPG/游戏源码
T=_tasks/puppet_god
bash $T/lock.sh take 250 || exit 1
bash $T/others.sh
bash $T/run.sh cost 1280x720 "--disable-vsync --rendering-method gl_compatibility" --pgt=cost --mobile --touch
bash $T/others.sh
bash $T/lock.sh free
