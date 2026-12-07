#!/usr/bin/env bash
# 帝阶界面回归：把 _tasks/inherit/ui_test.gd 的各档经 gpu_run.py（显卡排队）挨个跑。
# 用法：bash _tasks/inherit/leishen_zeus/tier_ui/run_ui.sh <base|new> <desk|mob> <case...>
#   base = 跑 HEAD 快照（scratchpad/base_head，改动前的对照；靠第二个 --path 指过去），new = 跑工作区
# 日志 _tasks/inherit/leishen_zeus/tier_ui/logs/<tree>_<mode>_<case>_out.txt；截图 <树>/_shots/preview/inh_ui_<case>_t6[m]_<n>.jpg
cd "$(dirname "$0")/../../../.."
tree="$1"; mode="$2"; shift; shift
BASE="C:/Users/chenyahan/AppData/Local/Temp/claude/s/234917225840/scratchpad/base_head"
L=_tasks/inherit/leishen_zeus/tier_ui/logs
mkdir -p "$L" "$BASE/_shots/preview"
pp=""
[ "$tree" = "base" ] && pp="--path $BASE"
for c in "$@"; do
  ex=""
  { [ "$c" = "codex" ] || [ "$c" = "apexcodex" ]; } && ex="--codex2d"
  if [ "$mode" = "mob" ]; then
    python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py $L/${tree}_${mode}_${c} --raw --res=1600x720 --gl --timeout=600 -- $pp --disable-vsync --max-fps 60 -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=$c --touch --web-fonts --tag=_t6m $ex > $L/${tree}_${mode}_${c}_run.txt 2>&1
  else
    python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py $L/${tree}_${mode}_${c} --raw --res=1600x900 --timeout=600 -- $pp --disable-vsync --max-fps 60 -s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=$c --tag=_t6 $ex > $L/${tree}_${mode}_${c}_run.txt 2>&1
  fi
  echo "== $tree $mode $c: $(grep -c '] 不通过' $L/${tree}_${mode}_${c}_out.txt) fails / $(grep -c '] 通过' $L/${tree}_${mode}_${c}_out.txt) pass; $(grep -c 'SCRIPT ERROR' $L/${tree}_${mode}_${c}_err.txt) script errors; $(grep '结论' $L/${tree}_${mode}_${c}_out.txt | tail -1); $(grep '用时' $L/${tree}_${mode}_${c}_run.txt)"
done
echo ALLDONE
