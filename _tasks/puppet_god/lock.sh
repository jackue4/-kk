#!/bin/bash
# bash _tasks/puppet_god/lock.sh take|free —— 和 sword_god 错开用显卡
L=/h/游戏资源/xiuxian-RPG/artifacts/boss_gpu.lock
case "$1" in
take) mkdir -p "$(dirname $L)"; for i in $(seq 1 ${2:-1}); do if mkdir $L 2>/dev/null; then echo "puppet_god $(date '+%F %T')" > $L/owner.txt; echo got; exit 0; fi; [ "${2:-1}" -gt 1 ] && sleep 10; done; echo "busy: $(cat $L/* 2>/dev/null)"; exit 1;;
free) grep -q puppet_god $L/owner.txt 2>/dev/null && rm -rf $L && echo freed;;
esac
