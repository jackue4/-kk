#!/usr/bin/env bash
# 帝阶界面回归的后半截（都经 gpu_run.py 排队）：古卷自检（桌面 / 手机档）、立体卡对照图、老五阶逐像素对照、闪烁帧。
# 用法：bash _tasks/inherit/leishen_zeus/tier_ui/run_tail.sh [book] [c3d] [cmp] [flick]   （不带参数 = 全跑）
cd "$(dirname "$0")/../../../.."
S="C:/Users/chenyahan/AppData/Local/Temp/claude/s/234917225840/scratchpad"
BASE="$S/base_head"
L=_tasks/inherit/leishen_zeus/tier_ui/logs
GR="python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py"
what="$*"; [ -z "$what" ] && what="book c3d cmp flick"
for w in $what; do
  case $w in
    book)
      bash _tasks/inherit/leishen_zeus/tier_ui/run_book.sh new desk all some
      bash _tasks/inherit/leishen_zeus/tier_ui/run_book.sh new mob all some
      bash _tasks/inherit/leishen_zeus/tier_ui/run_book.sh new desk apex some
      bash _tasks/inherit/leishen_zeus/tier_ui/run_book.sh new mob apex some
      ;;
    c3d)
      $GR $L/new_c3d_pair --raw --res=1600x900 -- -s res://_tasks/card3d/lab.gd -- --ids=hualong,leishen_zeus,leishen_zeus --tag=t6pair > $L/new_c3d_pair_run.txt 2>&1
      $GR $L/new_c3d_pair_gl --raw --res=1600x900 --gl -- -s res://_tasks/card3d/lab.gd -- --ids=hualong,leishen_zeus,leishen_zeus --tag=t6pairgl --lite > $L/new_c3d_pair_gl_run.txt 2>&1
      echo "== c3d: $(grep -c saved $L/new_c3d_pair_out.txt) / $(grep -c saved $L/new_c3d_pair_gl_out.txt) shots; errors $(grep -c ERROR $L/new_c3d_pair_err.txt) / $(grep -c ERROR $L/new_c3d_pair_gl_err.txt)"
      ;;
    cmp)
      for t in new base; do
        pp=""; [ "$t" = "base" ] && pp="--path $BASE"
        rm -rf "$S/cmp2_${t}" "$S/cmp2_${t}_gl"
        $GR $L/cmp2_${t} --raw --res=1600x900 -- $pp -s res://_tasks/inherit/leishen_zeus/tier_ui/card_cmp.gd -- --dir=$S/cmp2_${t} > $L/cmp2_${t}_run.txt 2>&1
        $GR $L/cmp2_${t}_gl --raw --res=1600x900 --gl -- $pp -s res://_tasks/inherit/leishen_zeus/tier_ui/card_cmp.gd -- --dir=$S/cmp2_${t}_gl > $L/cmp2_${t}_gl_run.txt 2>&1
      done
      a=""; b=""
      for n in c2d_0 c2d_1 c2d_2 c3d_0 c3d_1 c3d_2 c3d_3; do a="$a $S/cmp2_base/$n.png $S/cmp2_new/$n.png"; b="$b $S/cmp2_base_gl/$n.png $S/cmp2_new_gl/$n.png"; done
      echo "== cmp desk"; python -I _tasks/inherit/leishen_zeus/tier_ui/imgdiff.py $a
      echo "== cmp gl"; python -I _tasks/inherit/leishen_zeus/tier_ui/imgdiff.py $b
      ;;
    flick)
      for id in leishen_zeus hualong; do
        for px in 300 120; do
          rm -rf "$S/flick2_${id}_${px}"
          $GR $L/flick2_${id}_${px} --raw --res=1600x900 -- -s res://_tasks/card3d/lab.gd -- --flick=$id --px=$px --dir=$S/flick2_${id}_${px} > $L/flick2_${id}_${px}_run.txt 2>&1
          echo "== flick $id $px: $(python -I _tasks/card3d/flick_check.py $S/flick2_${id}_${px} | tail -1)"
        done
      done
      ;;
  esac
done
echo TAILDONE
