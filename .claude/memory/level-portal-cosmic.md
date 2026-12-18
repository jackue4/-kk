---
name: level-portal-cosmic
description: 大厅的择境传送门是悬空的巨型「宇宙之门」（直径 24 米、星空门心，不渲染真实关卡）；用户要大、要气派
metadata:
  node_type: memory
  type: feedback
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-11-20T08:19:43.091Z
---

2026-11-20 用户原话（附了一张《凡人修仙传》里悬在荒原上空的紫色星门截图）：
「把关卡中的传送入口弄大一点，漂浮在空中，外表做成宇宙空间，不用看到实际关卡」。
我理解成大厅里通往关卡的择境门（`scripts/level_portal.gd`）——只有它的门心里原来能看到真实关卡；大世界里撤离用的「传送阵」没动。
用户还没确认这个理解。

**Why:** 原来的门小（半径约 1.9 米）、立在石台上，门心是一个 SubViewport 实时渲染的预览世界（镜头 110 米内多画半屏的整个世界 + 一层读屏幕的扭曲），
用户不要这个「看到实际关卡」的效果；对手机来说它也很贵。

**How to apply:**
- 尺寸：第一版我做成半径 5 米，用户看了说「再扩大一点，不够气派，太小了」→ 现在半径 12 米（直径 24 米）、门心离地 17.5 米。**这扇门要往大、往气派做，别保守。**
- 现状：始终绕竖轴朝向镜头的一张面片（`shaders/space_portal.gdshader`：星点按视线方向取样、星云长在门上再按视线错位、
  紫白门沿 + 旋涡辉光，预乘混合，噪声查 `fx/cine/cine_noise.png`），外加一圈绕着转的碎石（并成一张网格）、地面阵台和一根光柱。
- 进门 = 走到门正下方（或飞进门里）：从地面通到门顶的圆柱触发区；重新上膛按水平距离算。
- `preview_builder / preview_eye / preview_floor / preview_on` 这几个属性只是留着不让调用方报错，已经不起作用；别再往门里接真实画面。
- 这扇门不是 R 大罡剑阵的旋涡门，和 [[portal-gates-r-only]] 互不相干（那条说的是出剑的门只许用 tornado_portal 原版）。
- 小样：草稿目录的 `portal_test.gd`（`-s` 直接跑，几秒出四张图）；进游戏验证用 `-- --meadow-shot`，看到「走进择境门弹出选关=true」即可结束进程。

相关：[[mobile-fullscreen-shader-cost]] [[mobile-first-block-style]]
