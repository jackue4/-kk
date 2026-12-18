---
name: comic-sfx-bump
description: 漫画拟声字 BUMP!（comic_sfx.gd）：照用户参考图画、做成场景里的 3D 公告板而不是屏幕层，屏宽 15%~28%；游戏定调改成「异次元学院战斗风」
metadata:
  type: project
---

2026-12-09 用户：「我的游戏现在改为了异次元学院战斗风的游戏」，蓄力雷矛砸地要「动漫的 bump 特效，参考图片，尽量一比一还原」（参考图：黄→橙渐变字 + 半调网点 + 粗黑描边 + 暗红内描边 + 立体厚边，周围黑墨团、橙网点区、橙黄弧光、红色锯齿电纹、黄火星）。

做法：`scripts/comic_sfx.gd`（`ComicSfx.pop(world_pos, "BUMP!", {size, life, tilt})`，preload 引用、无 class_name）+ `shaders/comic_sfx.gdshader`（品红记号 = 字的渐变填色 + 下半截网点，青记号 = 网点区）。接在 lz_charge.land_fx（本机 / 远端共用）。

**第一版画在屏幕层上被否**：「字体效果太强了，占据了一整个屏幕，做成场景 3D 的字体特效，控制一下大小，注意美观度」。
现在：每个字画进自己的小 SubViewport（桌面 640×400 / 手机 448×280），贴成 Sprite3D 公告板（会被场景挡、跟着场景远近变）；宽度按离镜头远近夹在屏宽 SCR_MIN 15% ~ SCR_MAX 28%（远处落点也看得清、近处不糊屏）；构图收小（墨团小一号、弧光细、电纹 / 速度线少几道）；挂在落点上方 3 米，别和伤害数字 / 血条叠。
小样：`_tasks/comic_sfx/shot.gd`（`--script`，按 0.04~0.7 秒截图）。坑：`draw_colored_polygon` 画刚长出来很小 / 退化的多边形会报 triangulation failed → 一律 draw_primitive 扇形。

**Why:** 用户要的是场景里的漫画特效，不是盖在界面上的大字。
**How to apply:** 以后别的拟声字（砰 / 轰 / SLASH 之类）都走 ComicSfx.pop，别再上屏幕层；新特效往「异次元学院战斗风」靠（明亮漫画、硬描边），和 [[vivid-comic-ui]]、[[vfx-anime-style-reuse]] 一致；雷神本体光效仍是电影感白炽雷光（[[inherit-leishen-zeus]]）。
