---
name: inherit-anime-vfx
description: 12-02 用户打回飞瀑凝霜第一版：水特效要「动漫渲染」照鬼灭水之呼吸做；冰块特效复用法诀现成的（fj_fx）
metadata:
  node_type: memory
  type: feedback
  originSessionId: 23e4c4db-1c78-47e6-9278-75722697e692
  modified: 2026-12-02T10:12:08.019Z
---

2026-12-02 用户看了飞瀑凝霜（凡阶传承）第一版：「美术效果太丑了，这个飞瀑的特效重点打磨，用动漫渲染的方式去还原这个特效」，给了三张鬼灭之刃「水之呼吸」截图；随后又说「冰块的特效你可以复用现有的，法诀里面有一个」。

**Why:** 半透明发光薄膜 + 方块碎块的水看着廉价；参考图的水是实心饱和蓝、硬色阶、白色速度线、锯齿白浪花、漫天白水珠。冰在法诀（玄冰锥）里已经有一套切面晶体 + 墨线做得好。

**How to apply:**
- 水 / 流体类特效：赛璐璐 —— alpha 只有 0/1（ALPHA_SCISSOR）、四档硬色阶（深蓝 / 正蓝 / 浅青 / 白）、顺水流的白色细平行线、带子边缘锯齿白泡沫、落地锯齿白浪花冠 + MultiMesh 白水珠、散的时候整块剥落不淡出。做法在 `assets/inherit/feipu_ningshuang/fn_water.gdshader` / `fn_drop.gdshader` + `scripts/inherit/feipu_ningshuang/fn_fx.gd`（waterfall / impact / foam_crown / fn_spray）。
- 同批的绫带（流霞缚仙绫 lf_ribbon.gdshader）也改成同样的硬色阶 + alpha 硬切，后续传承默认往这个方向走，别再做发光半透明薄膜。
- 冰（冰刺 / 冻住的冰壳 / 地上霜 / 冰片）先用 `scripts/fajue/fj_fx.gd`：spikes / spikes_break / ice_block / freeze_fx / frost / fragments，预热带上 FjFx.warm_nodes()。
- 关联：[[inherit-vfx-playbook]]、[[inherit-fan-batch-3c]]、[[fajue-spell-build]]

- **12-03 坑（飞瀑浪头糊满屏）**：特效节点的「现在多大」别从它自己的变换里读回（`node.scale.x`）—— 写进去时乘过别的系数（浪头 × 1.35）就成了每帧放大的回路，几秒到 10^18 米整屏平涂一种色；大小记在成员变量里。
  飞瀑同时加了空中冲浪（离地 > 2.5 米放踏浪就在那个高度冲）。查「巨大」用斗法场探针 `_tasks/inherit/feipu_ningshuang/brawl_probe.gd`（`-s` 挂在 --brawl-test 上，报世界包围盒 > 25 米的网格）。

