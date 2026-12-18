---
name: web-renderer-color-space
description: 修仙游戏网页 / 手机（gl_compatibility）和桌面（forward_plus）对着色器颜色的解释不同；手写 gamma 会让网页端压两次暗——怎么写、怎么验
metadata:
  type: project
---

2026-11-20 查「两个暗区地面看不清、阴影死黑、看不到怪」时实测出来的（Godot 4.7.2，草稿脚本画不受光方片读回像素）：

- 桌面 forward_plus：着色器里 ALBEDO / EMISSION 是**线性**值；不带 `source_color` 的 vec3 参数、顶点色 COLOR 原样用。
- 网页 / 手机 gl_compatibility：引擎在用户代码之后把 ALBEDO / EMISSION 当 **sRGB** 再转线性（StandardMaterial3D 的 `vertex_color_use_as_albedo` 同理）。
  所以「顶点色存线性」或「着色器里 pow(…, 2.2)」在网页上都是转了两次：又暗又艳，暗色的东西近乎全黑。
- 网页 / 手机上**带影子的主光是另起一遍、在 sRGB 空间叠加的**（灰面，环境光 0.5 + 主光 0.5：桌面 0.50，兼容渲染器 0.72；不带影子的主光没这个问题）。
  大世界里 `raid_manager.gd` 在兼容渲染器下把主光能量乘 `COMPAT_SUN_K = 0.11`、影子浓度按 `1 - 1.46·(1-o)^2.18` 换算，受光面才和桌面对上。
  修掉「压两次暗」之后不做这一步，亮的区域（草原 / 云梦山）在网页上会曝成一片白。大厅 / 剑冢的主光没有动（没人反馈过，看着正常）。
- 带 `source_color` 的颜色参数两边看到的一样（设 0.5 屏幕上就是 0.5）；`CURRENT_RENDERER == RENDERER_COMPATIBILITY` 这个预处理宏可用。

**Why:** 这个偏差从方块世界建起来就在：我一直拿桌面档截图调色，用户在手机网页上看到的是另一张图（地表、主角、方块怪、碎块都比桌面暗得多）。

**How to apply:**
- 脚本里凡是「顶点色 / 实例色直接当 ALBEDO」的，颜色过 `MeshLib.vcol(col)`（按当前渲染器决定转不转线性），不要直接 `col.srgb_to_linear()`。
- 着色器里要手动转换的（`block_world` / `block_sea` / `spirit_body` / `cine_sky` 已改），用 `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY` 分两支；
  给着色器传「要参与线性运算」的颜色时不标 `source_color`，脚本里自己转好传 Vector3。
- 画面类改动验收时桌面档和手机档（`--rendering-method gl_compatibility --touch --sliced --warm`）都要截图对比，见 [[xiuxian-godot-workflow]] 的 `--raid-light`。
- 还没逐个核对过的：各种 VFX 着色器里直接写的常数色（不带 `source_color`）在网页上会偏暗一点。
- 浏览器面板隐藏时页面被节流到每秒几帧：网页端只能核对画面和数值，帧耗时不可信（要用户在看才量得准）。网页探针页的参数要带 `"--"`：`"args":["--","--raid-shot",…]`。
- 暗区（血色禁地 / 坠魔谷）的可读性参数在 `raid_data.gd` 的 `LOOK` 表（影子浓度、补光、曝光、小怪轮廓光、魔气漩涡），`raid_manager.gd` 的 `_blend_atmosphere` 按区域渐变。相关：[[meadow-ghibli-art]] [[web-mobile-deploy]]。
