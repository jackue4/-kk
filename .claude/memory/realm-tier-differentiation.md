---
name: realm-tier-differentiation
description: 各境界的战斗表现要一档一档拉开（特效大小、打击力度、对波出剑数），别整体乘一个数；档位表在 Realm.COMBAT，自检 --spark-tiers
metadata:
  node_type: memory
  type: feedback
  originSessionId: e1740f90-d5f8-49d2-afb6-a09483e8bece
  modified: 2026-11-20T13:41:09.013Z
---

2026-11-20 用户要求：「等级和境界越高，特效效果越强，打斗力度越猛，飞剑对波的数量和表现也应匹配该阶段。请逐阶段检查和验证，不要只是所有阶段统一放大。」

**Why:** 当时量出来各境界只有伤害在涨：击退 / 击飞距离、顿帧、镜头震动、命中特效大小完全一样，对波出剑数结丹 ≈ 元婴、炼虚 = 合体 = 大乘，看不出修为高低。

**How to apply:**
- 档位表是 `scripts/realm.gd` 的 `COMBAT`（下标 = 境界，结丹是基准 1.0）：`fx / burst / kb / stop / shake` 管命中特效和打击力度，`clash_n / clash_lite / clash_sz / clash_wide / clash_core` 管对波的出剑数（桌面 / 手机档各一列）、剑的大小、剑阵铺多宽、交汇点大小。只改表现，不改伤害。
- 新加招式的击飞速度、顿帧、震动、命中特效要乘这张表（air_melee.gd 的 `_prof()` / `_kbm()`，地面在 player_melee.gd 的 `_fx_hit`）；轻击的击退只吃三分之一，免得高境界连段接不上。
- 对手的档位看 `AirFoe.tier_realm()`：有境界装束的按装束，没有的（斗法台陪练）跟主角的境界。
- 调完必须逐档验证：`-- --duel-shot --spark --spark-tiers [--touch]`（约 4 分钟，打印 `[tier]` 各境界的数字），再 `python _tasks/web_probe/tier_sheet.py _shots <输出前缀>` 把各境界截图拼成两张总览对着看；两档渲染都要跑。
- 结丹那一档是用户之前认可过的观感（对波飞剑放大 1.9 倍、每秒 26 柄），是下限：拉档位是往上加，不是把低境界削下去。
- 没按「同一境界内的三级」再细分（每 3 级一个境界，见 raid_data.gd 的 LV_PER_REALM）；这是我的取舍，用户没明确要求过。

相关：[[clash-swords-not-beams]] [[no-flashing-screen-filters]] [[mobile-fullscreen-shader-cost]] [[xiuxian-godot-workflow]]
