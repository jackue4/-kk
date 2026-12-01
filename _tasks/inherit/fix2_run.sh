#!/usr/bin/env bash
# fix2 复验：把传承界面的每个自检档挨个跑一遍（一次只开一个隐藏窗口）。
# 用法：bash _tasks/inherit/fix2_run.sh <desk|mob> [case ...]
# 截图 _shots/preview/inh_ui_<case>_f2[m]_<n>.jpg，日志 _shots/rv/f2_<mode>_<case>_out.txt
cd "$(dirname "$0")/../.."
mode="$1"; shift
cases="$*"
[ -z "$cases" ] && cases="hub codex grow cards drawidle drawlock drawsolo drawfrom draw1 draw1b draw1t0 draw1t1 draw1t2 draw1t3 draw1aw draw1sp draw1ff draw1g draw1miss draw1flip draw1mf drawesc drawagain draw10 draw10s draw10ff draw10t draw10g draw10miss draw forge synth synthaw fuse decomp decompall keep"
# 2026-11-27：显示器关着 / 锁屏时开着垂直同步的隐藏窗口会被压到 1 帧 / 秒（所有「等一下再查」的断言都会挂）——默认关垂直同步、限 60 帧
vs="${FIX2_VSYNC:---disable-vsync --max-fps 60}"
mkdir -p _shots/rv
for c in $cases; do
  if [ "$mode" = "mob" ]; then
    tag="_f2m"
    rm -f _shots/preview/inh_ui_${c}${tag}_*.jpg
    python -I _tasks/trailer/run_hidden.py . _shots/rv/f2_${mode}_${c} --resolution 1600x720 --rendering-method gl_compatibility $vs -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=$c --touch --web-fonts --tag=$tag
  else
    tag="_f2"
    rm -f _shots/preview/inh_ui_${c}${tag}_*.jpg
    python -I _tasks/trailer/run_hidden.py . _shots/rv/f2_${mode}_${c} --resolution 1600x900 $vs -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=$c --tag=$tag
  fi
  echo "== $mode $c: $(grep -c '] 不通过' _shots/rv/f2_${mode}_${c}_out.txt) fails; $(grep -c 'SCRIPT ERROR' _shots/rv/f2_${mode}_${c}_err.txt) script errors; $(grep '结论' _shots/rv/f2_${mode}_${c}_out.txt)"
done
echo ALLDONE
