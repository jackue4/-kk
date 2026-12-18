#!/bin/bash
# 抢显卡锁 → 隐藏窗口跑一次 Godot → 放锁。用法：
#   _tasks/sword_god/run.sh <日志名> [--gl] [--res WxH] [--scene res://…] -- <参数…>
#   --headless = 不要画面（只验逻辑 / 读数），不抢锁
#   _tasks/sword_god/run.sh import        导入新资源
cd "$(dirname "$0")/../.."
LK=../artifacts/boss_gpu.lock; mkdir -p ../artifacts _shots/preview
lock() { for i in $(seq 1 ${WAIT:-100}); do if mkdir "$LK" 2>/dev/null; then echo "sword_god $(date '+%F %T')" > "$LK/owner.txt"; return 0; fi; [ "$i" = 1 ] && echo "锁被占：$(cat $LK/* 2>/dev/null)"; sleep 5; done; echo "没抢到锁"; exit 3; }
unlock() { if grep -q sword_god "$LK/owner.txt" 2>/dev/null; then rm -f "$LK/owner.txt"; rmdir "$LK"; fi; }
trap unlock EXIT
GD="D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
if [ "$1" = import ]; then lock; "$GD" --headless --path . --import 2>&1 | grep -a "sword_god\|ERROR" | head -30; exit; fi
L=$1; shift; R=1600x900; X=(); SC=res://scripts/sword_god/sword_god_test.tscn
while [ "$1" != "--" ]; do case "$1" in --headless) HL=1;; --gl) X+=(--rendering-method gl_compatibility);; --res) shift; R=$1;; --scene) shift; SC=$1;; esac; shift; done; shift
GDC=$("$GD" --headless --path . -s res://_tasks/sword_god/check.gd 2>&1 | grep -a "SCRIPT ERROR\|Parse Error\|Compile Error\|at: .*sword_god\|\[chk\]"); if echo "$GDC" | grep -q "ERROR\|FAIL"; then echo "$GDC" | head -20; exit 4; fi
if [ -n "$HL" ]; then
"$GD" --headless --path . $SC -- "$@" --max-lv > _shots/sg_${L}_out.txt 2> _shots/sg_${L}_err.txt
else
lock
python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/sg_$L --resolution $R "${X[@]}" $SC -- "$@" --max-lv --profile-tag=sg_$L >/dev/null
unlock
fi
grep -a "\[sg\]" _shots/sg_${L}_out.txt | cut -c1-${COLS:-420}
grep -a "SCRIPT ERROR\|SHADER ERROR\|^ERROR\|^ *at:\|res://" _shots/sg_${L}_err.txt | grep -v "OUT_OF_HOST\|command_queue_execute" | sort | uniq -c | sort -rn | head -${ERRN:-12}
