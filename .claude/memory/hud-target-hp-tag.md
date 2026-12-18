---
name: hud-target-hp-tag
description: 2026-12-08 用户对局内 HUD 的几条：血条挂在被打的怪 / 敌人身边（target_tag.gd）、顶部探索时间牌子删掉、小地图不要底框、拾取小卡白底黑字硬边、Boss 现身等播报贴屏幕顶部、杀怪「修为 +N」飘字保持 12-04 的 Q 弹原样；另：进图不再弹关卡选择页
metadata:
  node_type: memory
  type: feedback
  originSessionId: bcf76e49-508b-4f2b-9def-a0cb85cd7705
  modified: 2026-12-08T06:59:16.766Z
---

2026-12-08 用户原话：「资源小卡片的样式不好，做成白底黑字，现在渲染看起来有毛边抗锯齿的感觉，优化一下 / 然后关卡内的探索时间那行顶部的ui提示可以去掉了……
然后小地图不需要底框背景，简单一点 / 然后血条不要做在屏幕上了，做成3d的，显示在当前命中的这个怪物或敌对玩家身边，参考图三」；
之后又说「进入地图选择关卡的页面不需要的，这快可以去掉」。

**Why:** 屏幕上固定的条和牌子挡视线、和场景脱节；参考图三是敌人身边四个角框 + 一条紧凑血条。

**How to apply:**
- 目标血条 = `scripts/vivid/target_tag.gd`（hud.gd 里 add_child 一个）：vfx.gd 的 damage_number 每次命中 `note(pos, o)` 记目标（`o.key` 或 3.2 米内最近的
  swordsmen / air_foes / enemies / remote_players），hud 锁定时 `hold(t)`；画四个白色 L 角框 + 框右侧名字 / Lv / 百分比 / 粉色血条（白色滞后段）/ 架势条，
  最后一击后留 4 秒。目标自带的 Label3D 名字用 layers=0 藏起来、走开时还原。**屏幕上那块目标面板（hud `_tgt`）永远不显示了**；
  怪 / 敌人 / 别队玩家头顶的老血条四边形 layers=0 藏掉，队友的照留。
- 顶部探索时间牌子删了，所以撤离倒计时屏幕上不再常驻（raid_manager 只在剩 5 / 3 / 1 分钟时提示）——用户如果问倒计时，就是这个原因。
- 小地图去掉了底框；拾取小卡（item_view.gd 的 LootCard）白底黑字、硬边不抗锯齿。
- 关卡选择页：`main.gd` 的 `_open_level_select(id)` 带关卡 id 时直接 `_enter_direct(id)`（境界不够 / 局中锁就 hub.say 提示），不再弹那一页；载入时的黑幕 + 「正在匹配道友…」保留。
- 别再往局内屏幕上加常驻的条 / 牌子；要显示敌人信息就挂在敌人身边。
- 同日又两条：「boss出现的toast没有放在顶部的位置」→ raid_hud 的播报（hud.banner：Boss 现身 / 击败 / 禁制 / 裂隙…，HKN.BandTitle）改成贴屏幕顶部正中，
  夹在玩家牌和小地图之间（BandTitle 的 top_px / x_lo / x_hi，raid_hud._place_banner 每帧给；有首领血条排在血条下；放不下挪到玩家牌下面），顶部「获得」提示让到它下面。
  「获取经验合理，修为不要背景，只需要字体，字体保持之前的q弹风格，这块不用改」→ xp_pop.gd 退回 12-04 原版（RichTextLabel + HopFx 一个个蹦、粗体正文字体、没有黑底签），
  换皮版备份在 `_tasks/vivid/xp_pop_vivid_1208.gd.txt`。**以后换界面风格别碰杀怪修为飘字。**
