---
name: inherit-rongyan
description: 12-02 玄阶传承「熔岩崩拳」rongyan_bengquan（批量做传承的玄阶会话）：熔池布场 → 熔遁 → 火山崩引爆；文件、自检、两条通用坑（units 含觉醒 ×1.3、兼容渲染器岩块发白）
metadata:
  node_type: memory
  type: project
  originSessionId: 46b5b986-e038-4044-b570-93e6b878fd0b
  modified: 2026-12-02T08:03:12.079Z
---

2026-12-02 批量做传承（[[inherit-forge-skill]]）时玄阶会话做的一枚：熔岩崩拳 `rongyan_bengquan`，前缀 rb38_、号段 2140~2169。用户没点名、设计全交给 AI，还没试玩。
做到一半用户插话定调：「不要用实体建模，都用虚影，地上掉下的贴图也不好看，注意整体美术表现」（和佛掌第三版那句同一个意思，见 [[inherit-fozhang]]）→
巨拳 / 火山改成熔岩虚影着色器（rb_ghost，深度底 + 暗边亮轮廓），身上只挂光环和火，熔池改成「地裂透光 + 虚影火苗」，不拱实心石块、不烧焦痕贴图。

- 核心：E / Z / 觉醒 E 在地上留熔池 / 熔脉（烫人 chip、站自己池里受伤 −20%），Q 熔遁钻地从离敌人最近的熔池冒出，R 火山崩把所有熔池引爆；终结「火山降世」。对标 Blox Magma（主）/ Quake / Portal。
- 文件只在 `scripts/inherit/rongyan_bengquan/`、`assets/inherit/rongyan_bengquan/rb_lava.gdshader`、设计 `_tasks/inherit/rongyan_bengquan/DESIGN.md`（改动记录里有每轮截图后改了什么）。
- 自检：`--tsb-show=yujian --tsb-only=rb38_e,rb38_z,rb38_q,rb38_r,rb38_aw,rb38_end,rb38_chain,rb38_pool,rb38_net,rb38_look,rb38_fly,rb38_strip`；网页颜色再加 `--rendering-method gl_compatibility` 跑一遍。

**Why:** 两条踩到的坑以后做传承都会再遇到：
1. `kit_base.units()` 已经乘了觉醒 ×1.3：化龙的觉醒 / 终结标杆要按底数比（神龙降世 SL_DMG 3.0，框架表里写的 3.9 是含 ×1.3 的），不然低品阶的觉醒招会做到和神阶一样疼。
2. dragon_half（化龙同款岩块 / 挂件着色器）在兼容渲染器（网页 / 手机）里受光更亮，深色岩体被照成米白；要按渲染器压暗（rb_fx.apply_rock 的做法）。

3. 用户的美术定调（12-02 第二次说）：传承特效**不要实心模型、要虚影**，**地上别铺贴图块**（焦痕 / 整块熔岩贴花都算）。半透明虚影叠在白格子地上，底色太淡会发粉，要压成饱和深色 + 亮轮廓。

**How to apply:** 用户回来评价这一枚时，先读它的 DESIGN.md 改动记录；做别的传承定数值、做大件 / 挂件 / 地面效果时照上面三条。
