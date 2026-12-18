cd /h/游戏资源/xiuxian-RPG/游戏源码
bash _tasks/puppet_god/lock.sh take 170 || exit 1
bash _tasks/puppet_god/run.sh intro 1280x720 "" --pgt=intro
bash _tasks/puppet_god/run.sh flow 1280x720 "" --pgt=flow
bash _tasks/puppet_god/lock.sh free
python _tasks/puppet_god/sheet.py in 3 640 "pg_in_*"
python _tasks/puppet_god/sheet.py f2 3 640 "pg_ult*" "pg_fin*"
python _tasks/puppet_god/sheet.py sk 3 700 "pg_skill_*"
bash _tasks/puppet_god/lock.sh take 170 || exit 1
bash _tasks/puppet_god/run.sh gl 1280x720 "--rendering-method gl_compatibility" --pgt=moves:slam,web,duet,breath,clap,flick,harp --tag=gl_
bash _tasks/puppet_god/run.sh glf 1280x720 "--rendering-method gl_compatibility" --pgt=flow --tag=gl_
bash _tasks/puppet_god/lock.sh free
python _tasks/puppet_god/sheet.py gl 4 560 "pg_gl_*"
