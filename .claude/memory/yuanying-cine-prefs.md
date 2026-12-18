---
name: yuanying-cine-prefs
description: 结婴（进阶元婴）演出用户点名要的几样：元婴消散、青金蓝紫的七彩光芒、围观的假修士、全屏播报放在演出结束之后
metadata:
  node_type: memory
  type: feedback
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-11-20T07:21:42.923Z
---

2026-11-20 用户两条原话（中间给了一张《凡人修仙传》结婴的截图：巨大的半透明青色元婴，身后往外流的青 / 金 / 蓝 / 紫光带）：
- 「继续优化一下进阶元婴时的表现，元婴我希望有个消散的过程，参考图一，然后周围会散发这种七彩光芒，一定要考虑到手机端的性能表现，进阶元婴时，在关卡里面要有个全屏播报」
- 「渡劫成功的时候，周围来点修士围观，做点假的ai在旁边，空战看着，结束后消失，然后这个全局播报，要在结束后再显示，不要再渡劫期间做」

**Why:** 演出是这个游戏的重头戏，用户按原作的画面在一条条提要求；同时他玩的是手机网页版，每加一样都要算性能。

**How to apply（都在 `scripts/yuanying_cine.gd`，现状）：**
- 元婴收尾是「自下而上化成光屑散掉」（`spirit_body.gdshader` 的 `dissolve` + `_motes` 一把往上飘的小方块），不是缩小飞回主角体内。
- 七彩光芒 = `spirit_rays.gdshader`，颜色只在青 / 金 / 蓝 / 紫之间转。整圈彩虹我试过：大红、草绿、品红一起上很艳俗（这是我的判断，用户没看到那一版）。
  白天的天色下加色混合会糊成一片白，所以用普通半透明混合；全景时天幕压深四成多给它垫底。
- 围观的修士：演出开头陆续闪出来、悬在半空看、收尾时闪走；是摆好姿势并成一张网格的假人（`_watcher_mesh`，一人一次绘制调用，不带 AI），手机档 4 个。
- 全屏播报（`scripts/realm_broadcast.gd`，宣纸横幅，见 [[paper-xianxia-ui]]）：**演出整段放完、界面回来之后才亮**（`raid_manager._watch_cine` 接演出的 `done`），
  不在雷劫 / 演出期间出。联机时发给全房间（`net.send_announce`，没实测过）。以后做别的「全场通告」也照这个时机：事情结束后再报。
- 性能：新加的东西要便宜——着色器只查烘好的噪声贴图，粒子用 CPU 粒子、手机档减半，围观的人不逐帧摆关节；
  单项成本和量法见 [[mobile-fullscreen-shader-cost]]。自检还是 `-- --raid-shot --raid-yuanying [--yy-trib] --yy-perf`。

相关：[[concurrent-writers-check]]（这段演出归我）、[[no-skill-camera-cuts]]
