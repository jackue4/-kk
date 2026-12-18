---
name: clash-swords-not-beams
description: 修仙游戏的飞剑对波：主体必须是大量飞剑对轰，不要粗能量光束
metadata:
  node_type: memory
  type: feedback
  originSessionId: e1740f90-d5f8-49d2-afb6-a09483e8bece
  modified: 2026-11-20T06:23:39.326Z
---

2026-11-20 用户要求优化对波画面（「飞剑大一点、特效强一点，两束能量在空间中碰撞形成能量交汇点」），我做成了两根粗能量光柱 +
交汇光核，用户看了当场否定：「我不要这么粗的光束，我还是要大量的飞剑对轰」。

**Why:** 这个招叫飞剑对波，用户要看的是成片的飞剑一柄柄撞向对面；粗光柱把剑盖住了，变成另一种招。

**How to apply:** 对波的主体是两边密集的大飞剑流（放大、飞慢一点让半空里同时在飞的剑多、落点散在交汇点周围），
交汇点可以有光核 / 火花 / 冲击环，串起剑流的气劲只能是很细的一缕（`scripts/clash_fx.gd` 的 BEAM_R）。
「能量束」这类词按「剑流」理解（我的理解）。亮度也要压着，见 [[no-flashing-screen-filters]]；自检和文件见 [[xiuxian-godot-workflow]]。
