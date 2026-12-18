---
name: vfx-anime-style-reuse
description: 2026-12-02 用户：游戏特效统一成动漫渲染风（色阶硬边 + 墨线），多复用以前的效果（空间波动等）；已写进 inherit-forge skill
metadata:
  node_type: memory
  type: feedback
  originSessionId: 63ceacef-5f49-4a48-9400-2db2f6b9439b
  modified: 2026-12-02T10:23:25.705Z
---

用户 2026-12-02 原话：「游戏特效尽量统一风格，用动漫渲染风去做，多复用以前的效果，例如场景波动等效果」（说这句时夸了凡阶批量流程「跑的很好」）。

**Why:** 多个会话并行做传承，各自新写着色器会风格打架；化龙 / 苍鸿刀光那套动漫风 + 空间波动是用户认可的招牌。

**How to apply:**
- 新特效：每样 2~3 个色阶硬边 + 墨线勾边 + 高饱和本色 / 白芯 / 墨色暗部；造型用新月弧、针芒、速度线、断续气浪、残影、冲击帧；不用写实烟火粒子、柔光团、PBR 反光、灰半透明。
- 先拼现成的（`_tasks/vfx/传承特效手册.md` 第四节）：`CgFx.ring_warp` / `QiFx.wave` / `Vfx.space_ring` / `space_crack` / `warp_pos`、`CgFx.slash` / `cg_wave` / `tear` / `needles`、`blast` / `trench` / `block_ring`、`dragon_half` 外形；实在不够才新写，新的也守这套风格并进预热。
- 派工 brief 和交付报告里要有「复用了哪些 / 新写了哪些、为什么」。
- 已写进 `.claude/skills/inherit-forge/SKILL.md`「特效统一风格」一节和 quality-bar 清单；12-02 已通知批 A / B / D（批 C 当时已做完，部署前复查）。

相关：[[inherit-visual-polish]] [[inherit-vfx-playbook]] [[inherit-forge-skill]] [[no-flashing-screen-filters]]
