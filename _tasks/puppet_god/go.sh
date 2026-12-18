#!/bin/bash
# bash _tasks/puppet_god/go.sh <日志名> <分辨率> "<引擎参数>" <游戏参数...>   抢锁 → 跑（最多 LIM 秒）→ 放锁
cd /h/游戏资源/xiuxian-RPG/游戏源码
bash _tasks/puppet_god/lock.sh take 170 || exit 1
timeout ${LIM:-420} bash _tasks/puppet_god/run.sh "$@" 2>&1 | tail -${TL:-45} | cut -c1-260
bash _tasks/puppet_god/stopmine.sh
bash _tasks/puppet_god/lock.sh free
