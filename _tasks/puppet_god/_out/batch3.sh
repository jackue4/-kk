cd /h/游戏资源/xiuxian-RPG/游戏源码
bash _tasks/puppet_god/lock.sh take 170 || exit 1
bash _tasks/puppet_god/run.sh fu 1280x720 "" --pgt=flow:ult
bash _tasks/puppet_god/run.sh ff 1280x720 "" --pgt=flow:final
rm -f _shots/preview/pg_skill_*.jpg
bash _tasks/puppet_god/run.sh skill 1280x720 "--fixed-fps 60" --pgt=skill --sec=330
TAIL=110 bash _tasks/puppet_god/run.sh m6 960x540 "--fixed-fps 60" --pgt=moves
bash _tasks/puppet_god/lock.sh free
python _tasks/puppet_god/sheet.py f3 3 640 "pg_ultend*" "pg_ult_down" "pg_finf*" "pg_fin_dawn"
python _tasks/puppet_god/sheet.py sk 3 700 "pg_skill_*"
