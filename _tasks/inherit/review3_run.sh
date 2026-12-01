#!/usr/bin/env bash
# fresh-eyes 复查：把传承界面的每个自检档挨个跑一遍（一次只开一个隐藏窗口）。
# 用法：bash _tasks/inherit/review3_run.sh <desk|mob> [case ...]
# 截图 _shots/preview/inh_ui_<case>_r3[m]_<n>.jpg，日志 _shots/rv/r3_<mode>_<case>_out.txt
cd "$(dirname "$0")/../.."
mode="$1"; shift
cases="$*"
[ -z "$cases" ] && cases="hub codex grow cards drawidle drawlock draw1 draw1t0 draw1t1 draw1t2 draw1t3 draw1aw draw1sp draw1ff drawesc draw10 draw10s draw10ff draw forge synth synthaw fuse decomp"
mkdir -p _shots/rv
for c in $cases; do
  if [ "$mode" = "mob" ]; then
    tag="_r3m"
    rm -f _shots/preview/inh_ui_${c}${tag}_*.jpg
    python -I _tasks/trailer/run_hidden.py . _shots/rv/r3_${mode}_${c} --resolution 1600x720 --rendering-method gl_compatibility -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=$c --touch --web-fonts --tag=$tag
  else
    tag="_r3"
    rm -f _shots/preview/inh_ui_${c}${tag}_*.jpg
    python -I _tasks/trailer/run_hidden.py . _shots/rv/r3_${mode}_${c} --resolution 1600x900 -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=$c --tag=$tag
  fi
  echo "== $mode $c: $(grep -c '不通过' _shots/rv/r3_${mode}_${c}_out.txt) fails; $(grep -c 'SCRIPT ERROR' _shots/rv/r3_${mode}_${c}_err.txt) script errors; $(grep '结论' _shots/rv/r3_${mode}_${c}_out.txt)"
done
echo ALLDONE
