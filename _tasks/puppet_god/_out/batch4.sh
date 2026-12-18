cd /h/游戏资源/xiuxian-RPG/游戏源码
bash _tasks/puppet_god/lock.sh take 170 || exit 1
tasklist | grep -ic godot
bash _tasks/puppet_god/run.sh pf 1280x720 "--disable-vsync" --pgt=perf
bash _tasks/puppet_god/run.sh pg 1280x720 "--disable-vsync --rendering-method gl_compatibility" --pgt=perf --mobile --touch
bash _tasks/puppet_god/run.sh mob 844x390 "--rendering-method gl_compatibility" --pgt=moves:slam,duet,clap,flick --tag=mb_ --mobile --touch
bash _tasks/puppet_god/run.sh mobf 844x390 "--rendering-method gl_compatibility" --pgt=flow --tag=mb_ --mobile --touch
bash _tasks/puppet_god/lock.sh free
tasklist | grep -ic godot
python _tasks/puppet_god/sheet.py mb 4 560 "pg_mb_*"
