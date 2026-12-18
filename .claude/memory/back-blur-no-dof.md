---
name: back-blur-no-dof
description: 2026-12-04 起全局不用镜头景深（DoF）：main.gd 把 cam.attributes 置空，场景外的远景由 back_blur.gd 按世界坐标虚化；别再开景深
metadata:
  node_type: memory
  type: feedback
  originSessionId: ae79281a-2012-4f77-9d2b-a9c568ce756b
  modified: 2026-12-04T03:37:20.149Z
---

用户 12-04：「镜头上方老有一种模糊的感觉，看不清」→「镜头模糊的问题，不止是大厅，全局都是这样，你统一改造一下，我只需要场景外面的地方是背景虚化的即可」。

**Why:** 景深只按离镜头多远糊，天空算无限远；半透明的题字 / 门 / 技能特效不写深度，飘在天上时按身后天空的距离一起被糊，所以画面上半部分总是糊的。

**How to apply:**
- 别再给主镜头开 `dof_blur_far_*`（main.gd 里 `cam.cam.attributes = null`；各关卡老代码判 `attributes != null` 所以失效，不用删）。
- 场景外虚化 = `scripts/back_blur.gd` + `shaders/back_blur.gdshader`（只电脑 Forward+）：天空不碰、场景圆以内不碰、往外越远越糊，半透明里最先画（之后的特效永远清楚）。
  新关卡要定范围就加 `scene_bounds() -> [圆心, 水平半径, 过渡米数]`（斗法场原点 330 / 260）；主城另有 `scene_keep()`（头顶星球不糊）。没写的关卡以主角为圆心 300 米。
- 全景天空图本身的柔化放在天空着色器里（pano_sky 的 `soft`，主城 0.012）——天空不能靠后处理糊，否则又会连带前面的半透明东西。
- **范围要跟着子区域走**（12-04 用户：「农场进去后，场景全是模糊的」）：农场岛在 `Farm.ORIGIN (0,0,-760)`，原来 hub.scene_bounds() 固定原点 200 米，整座农场被当成场景外。现在 `area == "farm"` 时返回 `[Farm.ORIGIN, HN*CELL+30, 320]`；以后主城再加挪远的子区域同样要在 scene_bounds 里分支。验证 `--hub-shot --farm-shot`。这个修复只影响电脑版，网页不建 BackBlur，所以没单独部署（交给同时在改 hub_hall 的丹药改版会话一起上，已随 gh-pages `ffe1933` 上线）。
- **只给主镜头用**（12-04 用户：「法诀的界面也变糊了」）：法诀 / 启灵 / 图鉴这类页面自己的镜头和几千米外的台子，面片的全屏顶点对任何镜头都会画。现在 back_blur.gd 在当前镜头不是主镜头时隐藏，着色器再按「面片离镜头是不是 1 米」丢掉别的镜头（反射子视口）。验证 `--fj-wpage` 的 2b_loaded 截图。
- 对照：`--no-back-blur` 启动参数；brawl_test 的 air_a_nodof / back_noblur 两张。网页 / 手机本来没有景深，不受影响。
- 线上 `35180b1`，记录 `_tasks/deploy_records/gh-pages_35180b1_from_af6e5a1.txt`。

相关：[[brawl-level]] [[hub-hall]] [[web-mobile-deploy]]
