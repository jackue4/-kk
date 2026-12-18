---
name: pve-hit-feedback
description: 2026-11-30 打野怪表现 + 开箱爆出 / 拾取光圈 / 顶部国风获得提示（--loot-test）：受击先白后红 + 形变、伤害飘字改屏幕层富文本四档（dmg_pop.gd）、死亡约 0.7 秒压暗塌掉、空战拳脚 PvE 横扫；自检 --pve-hit
metadata:
  node_type: memory
  type: project
  originSessionId: bb503234-a62f-43e2-bbd1-05760b43bea1
  modified: 2026-11-30T04:10:37.922Z
---

2026-11-30 用户要：打野怪受击要明显（颜色 / 特效）、死亡别拖长「让人以为还没死」、伤害数字用富文本 + 动效、高伤字大、大招更浮夸、消失时上飘、注意艺术表现；
同轮追加：「怪物要一起的时候，玩家攻击要有 aoe 的效果，而不是一个一个受击」。

- 飘字 `scripts/dmg_pop.gd`（CanvasLayer 3，挂 tree.root，RichTextLabel + 自定义 RichTextEffect「pop」逐字砸下）：Vfx.damage_number / damage_text 都转到这里（老 Label3D 版删了）。
  档位 -1 别人打的 / 0 普通 / 1 重击（金）/ 2 高伤（朱橙渐变，≥ 平均 2.3 倍或一下 25% 血）/ 3 大招（金→朱渐变 + 朱砂笔触 + 高光）。
  大招 = kit_base._commit 觉醒招（mark_ult）、air_melee._awaken_burst、大罡剑阵；技能出手 1.4 秒内至少重击档。击杀加朱砂「斩」印。
  一帧打中一群时降档（第 2 个起没有笔触、第 4 个起最多重击、斩印只给前两个）；同目标的新字把老字往上顶。字体随包粗宋 TITLE_FILE，固定几档字号（预热在 warmup.gd 各档画一遍）。
- 受击 `raid_mob.gd`：hit_kick（creature_overlay 的 flash 先白后红 hit_col、_punch 一扁一晃走战斗时间、碎块）；_take_raw 带 src（me / ally）。
- 死亡：_leave_corpse 1.8 倍速、普通 0.45 秒 / 首领 0.8 秒后塌掉；尸身 `creature_dead.gdshader`（乘法压暗，兼容渲染器要 pow 1/4.84，1/2.2 是纯黑）；击杀顿帧 0.05。
- 横扫 `air_melee._cleave`：拳脚打中有 body_reach 的怪，接触点 2.8 米（重击 ×1.35）内人前方的野怪一起挨 0.7（重 0.85）倍、不打飞；真人 / 空战对手不受影响。地面近战本来就是扇面多目标。
- 自检 `-- --duel-shot --spark --pve-hit [--touch]`（scripts/pve_hit_selftest.gd，约 1.5 分钟，截图 pvehit_*）。击杀时游戏自带一段慢动作，尸身时长按游戏时间量。
- 部署 gh-pages 22f52c8（叠包，记录 _tasks/deploy_records/gh-pages_22f52c8_from_12ab791.txt）。别的会话 11:34 的整体入库 9a94d43 把我改到一半的文件带进去了，改前版本要看 106897b。
- **同日第二轮（掉落 / 拾取）**：搜点 / 本机箱子不给储物袋，raid_manager.spill 一件件炸出来，raid_pickup.launch_to 走预先算好的曲线（主弧 + 两下小跳，落点出手就贴地）——
  用户否了真物理版（「掉下来后又瞬移调整了一下位置」），要「模拟一下掉下来的效果即可」。本机储物袋走到 PICK_R 内自己炸开；联机共享的箱子照旧卡片。
  拾取仍是手动（卡片 / T），拾到后 loot_orb.gd 光圈（凡品用灵气青，凡品灰白在草地上看不见）近处先让开 1.7 米再飞进胸口，到了才弹顶部提示。
  顶部提示 = loot_feed_row.gd（用户给的参考图：国风节庆界面，朱橙绶带 + 米白圆章 + 细金线，往右淡出），替掉右边的「拾取 X」toast；raid_hud.feed。
  自检 `-- --loot-test [--touch]`（loot_fx_selftest.gd，进木兰草原，5 项，截图 loot_*）。xiu_map_selftest 的搜点步骤已改成找散落的件。部署 gh-pages caa8f51。
- **第三轮（同日傍晚，gh-pages a528841）**：用户说只有开箱的是新方式 → 所有掉落统一：_drop_item 默认弹出 + 弧线落地（grace ≥ 100 的预热件不动，联机 nid 件落在给定点）；
  本机 _drop_chest 当场 spill（burst=false 只摆箱子，warmup 用）；net_granted 也走光圈。xiu_map_selftest 的首领遗藏检查改成找散落件。
- 没做：剑冢魔像 / 木人桩（enemy_dummy / boss_demon）只换了飘字，没有新受击 / 死亡表现；真机没测。

相关：[[no-flashing-screen-filters]] [[mob-body-no-clip]] [[web-mobile-deploy]] [[paper-xianxia-ui]]

**12-09 用户：飘字出现时逐字从左往右由小变大，消失也一样**：dmg_pop.gd PopFx.grow / out（整串不再砸 / 淡），线上 253cfe5；自检 --dmg-pop-test（胶片 dmgpop_film.jpg）。坑：CharFXTransform.transform 带字的位置，要乘不要赋值。
