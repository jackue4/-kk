cd /h/游戏资源/xiuxian-RPG/游戏源码
bash _tasks/puppet_god/lock.sh take 170 || exit 1
TAIL=30 bash _tasks/puppet_god/run.sh mash 960x540 "--fixed-fps 60" --pgt=mash --sec=180
TAIL=40 bash _tasks/puppet_god/run.sh skill 960x540 "--fixed-fps 60" --pgt=skill --sec=330
TAIL=110 bash _tasks/puppet_god/run.sh m5 960x540 "--fixed-fps 60" --pgt=moves
bash _tasks/puppet_god/lock.sh free
