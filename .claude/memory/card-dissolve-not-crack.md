---
name: card-dissolve-not-crack
description: 卡片被消耗 / 分解的表现要用「卡片消融」着色器，不要闪电裂开的效果；用户要求每处细节认真打磨
metadata:
  node_type: memory
  type: feedback
  originSessionId: 63ceacef-5f49-4a48-9400-2db2f6b9439b
  modified: 2026-11-27T06:45:07.841Z
---

2026-11-27 用户看了上古传承炼化页的「分解」：「分解的效果好丑，你不要用这个闪电裂开的效果，你写一个卡片消融的 shader，认真对待每一处细节」。

**Why:** 卡压扁 → 闪电状裂纹 → 转着缩没 这套看着廉价；用户要的是小丑牌那种卡片燃烧消融的质感。
**How to apply:** 卡片被吃掉 / 分解 / 消耗时，用噪声驱动的消融（烧边有热芯 → 品阶色 → 焦黑边，沿边飘灰烬和火星，所有卡面层——边框、图标、全息 / 箔光、神阶浮出的灵丹——一起按同一张遮罩消融），碎片从灰烬里凝出来再飞向数量牌；
别再用 `reveal_fx.crack` 那种闪电裂纹做卡片的破坏。新做的这类效果截图逐帧看，细节（边宽、颜色过渡、节奏、粒子密度、声音）都要过一遍。相关：[[inherit-system]] [[no-flashing-screen-filters]]

**11-27 定稿：** 用户看过实验版后说「现在消融的效果挺好的，我觉得没问题了，可以直接通过审核」—— 现成的 `shaders/inherit_dissolve.gdshaderinc` + `scripts/inherit/dissolve_fx.gd`（`Dissolve.play / decompose_all / restore / prime`，实验场 `_tasks/inherit/dissolve_lab.gd`）就是认可的样子，别再改观感；以后别的卡片消耗场景直接复用它。
同日用户追加：「合成的时候也有闪电的效果，记得都替换了」—— **碎片合成 / 五合一融合里的闪电裂纹也一律换掉**（融合的五张卡被消耗 = 消融；光核「裂开」那一下也别用闪电纹），全项目卡片相关的演出都别留 `reveal_fx.crack`。
