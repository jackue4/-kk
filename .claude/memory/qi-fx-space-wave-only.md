---
name: qi-fx-space-wave-only
description: 聚气 / 突破 / 觉醒这类「灵气」表现只用空间波动（折射涟漪），不要漫画风彩带、旋臂面片、彩丝粒子、细环射线——用户两次否过
metadata:
  node_type: memory
  type: feedback
  originSessionId: b9c9fd15-6388-4dc0-8f26-afea6297c1e5
  modified: 2026-12-03T09:34:02.058Z
---

灵气类表现（攒气、觉醒爆开、渡劫打坐、境界突破）一律只用空间波动：`qi_fx.gd` 的 `wave` / `gather_pulse` / `burst` / `swell`（shaders/space_wave.gdshader、qi_bubble）+ `Vfx.warp_k`。

**Why:** 2026-11-25 觉醒第一版加了气丝圆片 / 细线 / 细芒，用户：「你复用空间波动那套其实就够了，不需要这么多粒子特效」；2026-12-03 晚渡劫的三色阶旋臂旋涡，用户：「我不要那种漫画风的彩带特效，我只需要有空间波动的视觉效果即可」。
[[vfx-anime-style-reuse]] 的「动漫渲染硬色阶」管的是传承招式，不适用于灵气 / 突破。

**How to apply:** 新做或改聚气 / 突破 / 升阶演出时，别加 ribbon_burst、旋臂面片、细环 / 射线；手机档（兼容渲染器）的气罩是乳白膜，镜头在里面会整屏白一下，用 `QiFx.swell`（手机档只放波动）。见 [[break-anywhere-reel]]。

**12-08 又踩一次：** 界面换「晴空漫画」时，派出去的代理给 break_reel.gd（定阶转轮）和 realm_banner.gd（「××期」题字）加了漫画放射线 + 彩屑，我收工前删掉了，只留白圈。以后换皮 / 派工碰到突破、觉醒、聚气相关的界面，brief 里要写明「不许放射线 / 彩屑 / 彩带」。
