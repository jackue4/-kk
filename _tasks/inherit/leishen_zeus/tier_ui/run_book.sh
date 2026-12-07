#!/usr/bin/env bash
# 帝阶界面回归：图鉴古卷自检 _tasks/codex3d/book_test.gd 经 gpu_run.py 跑。
# 用法：bash _tasks/inherit/leishen_zeus/tier_ui/run_book.sh <base|new> <desk|mob> <case> [own] [额外的游戏参数…]
cd "$(dirname "$0")/../../../.."
tree="$1"; mode="$2"; c="$3"; own="${4:-some}"; shift; shift; shift; shift
BASE="C:/Users/chenyahan/AppData/Local/Temp/claude/s/234917225840/scratchpad/base_head"
L=_tasks/inherit/leishen_zeus/tier_ui/logs
mkdir -p "$L" "$BASE/_shots/preview"
pp=""
[ "$tree" = "base" ] && pp="--path $BASE"
n=${tree}_${mode}_book_${c}_${own}
if [ "$mode" = "mob" ]; then
  python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py $L/$n --raw --res=1600x720 --gl --timeout=600 -- $pp --disable-vsync --max-fps 60 -s res://_tasks/codex3d/book_test.gd -- --codex-test=$c --own=$own --touch --web-fonts --lite --tag=_t6m "$@" > $L/${n}_run.txt 2>&1
else
  python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py $L/$n --raw --res=1600x900 --timeout=600 -- $pp --disable-vsync --max-fps 60 -s res://_tasks/codex3d/book_test.gd -- --codex-test=$c --own=$own --tag=_t6 "$@" > $L/${n}_run.txt 2>&1
fi
echo "== $n: $(grep -c '\] 不通过' $L/${n}_out.txt) fails / $(grep -c '\] 通过' $L/${n}_out.txt) pass; $(grep -c 'SCRIPT ERROR' $L/${n}_err.txt) script errors; $(grep '结论' $L/${n}_out.txt | tail -1); $(grep '用时' $L/${n}_run.txt)"
