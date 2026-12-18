---
name: sword-dao-float
description: 12-04 剑武器换成 Dao08 时空裂隙刀 + 流光五档 + 悬浮跟随 / 飞出砍 + 娜露梅刀光；文件、取舍、自检
metadata:
  node_type: memory
  type: project
  originSessionId: fcaac365-c172-4316-8359-f1f952f1b6a1
  modified: 2026-12-04T07:28:03.222Z
---

**2026-12-04 用户原话**：「娜露梅_斩击重建核对版……刀刃的攻击拖尾特效……应用在我们的剑武器上」「剑的模型改为 Dao08_ShiKongLieXiDao……我不需要原来剑的贴图，你改为流光的效果，根据玩家当前的等级，分几个不同的光效品质」；
做到一半追加：「刀不要拿到手里，悬浮在玩家旁边，攻击的时候飞出去进攻，然后刀会跟随玩家移动，跟随移动的时候要有一定的滞后感」。

- 刀：`scripts/blade_flow.gd`（make / set_tier / set_awake / set_float / strike / float_point）+ `shaders/blade_flow.gdshader`；模型 `assets/weapons/dao08.glb`（去贴图，`_tasks/sword_dao/make_assets.py` 生成）。
  品质按境界（我定的，等级 3 层一境界）：炼气筑基 寒铁 / 结丹 青锋 / 元婴 紫电 / 化神炼虚 赤金 / 合体大乘 星辉。meta blade_mat 是不挂网格的代理材质，老代码照写，亮度每帧读它。
- 悬浮：节点仍挂手上（Rig/老代码不动），网格 top_level 在世界里飞；REST 右后肩、FOLLOW_POS 3.2 拖感；player._apply_blade 只对剑武器（blade_always）开；remote / brawl 木偶也开。
- 刀光：`scripts/narmaya_slash.gd`（原包 source_effect.gd 移植、数据精简 fx/narmaya/slashes.json、去掉 0.25 秒起手空白）；kit_canghong2.arc_preset 用它，觉醒 413x 套染赤红；FX_ARC roll +100×品质档。
- 素材是碧蓝幻想 Relink 的解包（Cygames），已提醒用户版权；网页是公开部署。
- 没做：E 飞光 / 蓄力 / 惊鸿刀不飞出去；角色还在做空手挥剑的姿势；hero_doll / draw_stage 展示里刀仍在手上。
- 自检：小样 `_tasks/sword_dao/gallery.gd`（slash / blade / float）；实战 `--tsb-show=canghong --tsb-only=m1,am1 --tsb-air --tsb-realm=N`。
- 12-04 部署 gh-pages 8679053（当时仓库被用户临时改私有、网页 404，用户说他改回去、不用我管）。
- **12-04 第二轮打击感**（用户：「最后一段连招打完，玩家会转过身来，过了1秒左右才回去」「动作也不丝滑」）：归剑改用 gjf_1 / gjf_2（不转身，老 gj_* 转身背剑只留给一线天 cg_yx）；
  cg4 / ca4 end 0.9→0.58、cg_gj / cg_ly6 end 0.8→0.5、GJ_M1 0.42→0.26；带 arc 的招式**起手**就 blade_strike(lead = hit)，扫到一半 = 判定帧，扫刀吃 Combat.time_scale（顿帧时刀卡在对手身上）；归剑 recall() 飞回。
  自检 `--tsb-only=m1burst`（每 0.05 秒一张 + 状态，按战斗时钟接招）。上线 9ac3f9b（顺带了别的会话未提交的 back_blur 修复）。

相关：[[weapon-system]] [[tsb-pvp-rework]] [[web-mobile-deploy]] [[anime-style-inherit-vfx]]
