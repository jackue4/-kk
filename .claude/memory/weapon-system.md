---
name: weapon-system
description: 12-03 起不再选英雄：一个主角 + 三把武器（拳 / 剑 / 法诀），一个「换」按钮切换；霜华删了；传承仍是吃了短暂爆发
metadata:
  node_type: memory
  type: project
  originSessionId: 7816324d-27b5-4645-aa4b-1361ffc1d99e
  modified: 2026-12-03T09:16:31.597Z
---

**2026-12-03 用户定的（参考 Blox Fruits 讨论后）**：「把三个角色合并成一个，冰属性那个角色去掉，武器改为一个按钮，玩家切换，分别是拳头、剑、法诀，传承还是作为食物的物品吃掉，短暂爆发」；
「法诀就一个攻击按钮就够了」「点一下切下一把，长按出现小轮盘，电脑 1 2 3」「选英雄不用了，这个入口直接干掉」「武器按照等级解锁」「使用法诀的时候不触发觉醒」；
冰特效用法诀那套（fj_fx 的 ice_block / freeze_fx / fragments）替掉霜华的。**飞剑 T 的对波别动**（老飞剑以后可能做成传承）。

**Why:** 技能太多要整合；BF 式「一个人 + 换武器 + 吃果实变身」。

**How to apply:**
- 武器 = 底下换英雄 kit：拳 → yujian（镇岳）、剑 → canghong（苍鸿，皮肤也改成 aladeng 同一个人）、法诀 → yujian 但「攻」走 fj_caster.press、四技能 / 觉醒藏掉。表在 `hero_defs.gd` 的 `WEAPONS`。
- player.gd：`weapon` / `set_weapon` / `next_weapon` / `swap_block`（传承爆发中、觉醒中、大招、驭龙、倒地都换不了）/ `fajue_mode` / `fajue_attack`；存档 `raid_profile.weapon()`。
- 开放：拳 Lv1、剑 Lv5（unlocks `w_sword`）、法诀 Lv6（`fajue`，kind weapon）。
- 触屏右下「换」（touch_controls `_wpn` / `_draw_wheel`）；桌面 1 2 3 / Tab（GM 改境界数字键改成 Alt+数字）；hud 技能框上一行「兵器」。
- 主城右上的英雄入口删了，`_dock` = [坊市, 境界]；hero_select_ui.gd、霜华三件套已 git rm（线上包里也删了）。
- 自检 `-- --weapon-test [--touch]`（`_tasks/weapon/weapon_selftest.gd`，不进包）；`--fj-show` 开头会自己切到法诀。
- 没做：按锁着的数字键没有提示；法诀「攻」上的字是诀链下一道的字（可能是「剑」，和剑这把武器同字）。

相关：[[tsb-pvp-rework]] [[fajue-spell-build]] [[fruit-dragon]] [[level-unlocks]] [[hero-select-ui]]
