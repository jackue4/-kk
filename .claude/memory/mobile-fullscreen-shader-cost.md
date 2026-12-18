---
name: mobile-fullscreen-shader-cost
description: 手机档铺满屏幕的着色器别在每个像素上现算分形噪声：烘成贴图查表；结婴演出就是这么卡的。附怎么量、怎么预热
metadata:
  node_type: memory
  type: feedback
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-11-20T07:46:49.905Z
---

2026-11-20 用户反馈「元婴出窍的动画在手机端有点卡顿，播放不流畅」。量出来两类原因：
1. 天幕着色器 `cine_sky` 每个像素现算二十层值噪声（八十次整数哈希），又几乎铺满整屏：光它一个就占整帧约四成（桌面显卡上），手机上更重。
2. 兼容渲染器「第一次画到才现编着色器」：演出的五个着色器进图预热里没有，剑气拔起（2.4 秒）、元婴现形（6.8 秒）各卡一拍。

**Why:** 手机 GPU 的算术比贴图采样贵得多；我之前拿桌面截图调演出，帧率看着没事。

**How to apply:**
- 手机档（`#if CURRENT_RENDERER == RENDERER_COMPATIBILITY`）里铺大面积的着色器：噪声查 `fx/cine/cine_noise.png`（R / B = 四层分形噪声、8 个噪声单位一个周期；G = 单层值噪声、64 格一个周期；
  `_tasks/cine_noise/bake.py` 生成，可无缝平铺，导入要开 mipmap）。桌面分支保持现算、画面不变。天幕单项实测快 2.5–3.5 倍。
- 整片天一个值的开关（还没破云 / 不在特写）用 uniform 的 `if` 跳过整段；整数次幂用连乘，别 `pow`；`cos(atan(...))` 直接用归一化向量。
- 演出里才用到的着色器：进图预热（`warmup.gd` 的 `CINE`，只在还可能结婴时编）+ 演出开场摆一小片看不见的面片兜底（`yuanying_cine.gd` 的 `_primer`）。
- 量：`-- --raid-shot --raid-yuanying --yy-perf [--yy-hide=sky,strips,halo,body]` 打印每个分镜的帧耗时和长帧时间点（截图那几帧是探针自己造成的，别算）。
- 这台机器的显卡经常被别的窗口占着（用户自己开着游戏、另一个会话在跑），跨进程比帧率不可信：对比新旧要在**同一个进程里交替测**
  （草稿目录的 `sky_bench.gd` 是这么做的：新旧着色器各叠画几层、轮流量中位数）。
- 单项成本（GTX 1050 Ti、1280×720、铺满一屏画一遍，草稿目录的 `quad_bench.gd` 同进程交替量）：纯色 0.04 ms、七彩光芒 0.13、光轮 0.17、天幕（查表版）0.30。
  新加大面片着色器先拿这个比一下，别超过天幕。
- 读屏幕（hint_screen_texture）的效果在手机档只能开零点几秒（冲击帧 / 对波 / 互殴那种）；要连开十几秒的（2026-11-20 的觉醒空间波动）
  手机档不读屏幕：`aura_warp.gdshader` 用 `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY` 另画一圈明暗成对的波纹线代替折射（用户当时特意叮嘱「注意手机端性能开销」）。
  一路连着出的东西（贴地遁光的碎石）别一块石头一个节点：`ground_scar.gd` 是一个 MultiMesh 环形缓冲 + 几张轮流用的地裂网格，材质沿用已有的、不新编着色器。
- 新着色器要进 `warmup.gd`（觉醒那三个在 `AWAKE`，结丹起才编；这一局里才突破的由 `awaken_fx.gd` 的 `prime()` 在觉醒槽过半时垫）。
- 没做的：突破题字（`realm_banner.gd`）每帧重画、第一次要光栅化大号描边字形，演出最后一个分镜和每次突破都有一下小卡；手机上的实际帧率没在真机上量过。

相关：[[web-renderer-color-space]] [[web-mobile-deploy]] [[xiuxian-godot-workflow]]
