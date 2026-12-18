---
name: portal-gates-r-only
description: tornado_portal 旋涡门只给 R 大罡剑阵用，且必须用原版 portal_preview 的 shader/节点，不许自制简化门
metadata: 
  node_type: memory
  type: feedback
  originSessionId: f2ff9e44-aa7b-4200-a2a0-18bf5df4a492
---

旋涡门（scripts/space_gate.gd）只给 R「大罡剑阵」（gate_array.gd）用；暴雨梨花连发、点按法术（天剑/天门/万剑归宗）、Q 飞剑阵都不开门。
门必须真正使用 tornado_portal 原版（res://fx/tornado_portal/materials 的 portal_effect / portal_light / halo_light / trail / small particles + preview 的 default 动画关键帧），R 的门布局要稀疏。

**Why:** 用户（2026-11-11）明确不满之前自己改写的金色简化发光门（"压根没有用 tornado_portal"），并且门开得太密、到处都开。
**How to apply:** 改门外观时只调原版材质参数 / 节点摆位，不重写 shader；其它技能需要"出剑点"时用 Vfx.glint / sky_ring，不要调用 space_gate。相关流程见 [[xiuxian-godot-workflow]]。
