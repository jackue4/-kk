---
name: look-and-zfight
description: 2026-11-23 画面专项：主城两侧擂台（hub_arena.gd）、调色表 / 柔辉光 / 花瓣（look.gd）、z-fighting 的查法（zfight.py）和搭方块的规矩、主城 / 草原重调的光照和配色
metadata:
  node_type: memory
  type: project
  originSessionId: 829bba8b-cc4a-40dc-9b07-c4c3d5dc7bd5
  modified: 2026-11-23T04:34:00.719Z
---

2026-11-23 用户原话：「将我的大厅布局增加几个擂台区域，左右右侧各一个，布局设计参考图一，擂台区域一定要足够大，可以用体素方块搭建，
避免zfighting的情况（现在大厅，木兰草原关卡，很多这种情况）」「整个游戏的渲染我感觉现在不够细腻，视觉应当明亮、柔和、通透，
具有温暖、梦幻的仙侠氛围。使用丰富的明暗与色彩变化，避免过度曝光、灰白和荧光感……做完这些后，要注意考虑手机端的性能表现」。
参考图（浮岛主城，左右各一座八角擂台）没存成文件，只在那次会话里。

**做成了什么：**
- 擂台 `scripts/hub_arena.gd`（归这个专项，静态函数，hub 参数不标类型、不 preload hub_hall.gd）：西「白虎擂」东「青龙擂」，中心 (±110, -28)，
  边心距 30（对边 60 米；同日下午放大到中心 (±122, -28)、边心距 40、高度表 180 格，见 [[arena-duel]]）、台面高 3；朝广场一道红毯石阶接石路到北面石阶前，朝南一道石阶；石栏 + 八根灯柱 + 背侧 1.5 倍牌坊和红幡。
  台面金纹是垫高 10 厘米上下的薄方块。当时只有样子和站位；同日下午接了 1v1 对决（arena_duel.gd）。
  hub_hall.gd 的接点：`N` 92 → 152（岛宽了）、`_layout` 末尾 `Arena.layout`、`_top_col / _side_col` 开头、`_build_structures` 末尾 `Arena.build`、云团 `Arena.over`。
  新地表类型 `T_ARENA = 7 / T_CARPET = 8`（≥ 7 的都转给 Arena 上色）。
- 画面 `scripts/look.gd`：一张 24³ 调色表挂在 `Environment.adjustment_color_correction`（两种渲染器都生效，开关交替实测不到 0.05 ms）、
  辉光改滤色叠加、主城花瓣（一张 MultiMesh，位置在顶点着色器里绕镜头循环）。`BlockWorld.make_environment()` 末尾调 `Look.apply`，主城 / 大世界共用；
  `-- --no-grade` 不挂调色表。调色表是近似保亮度的：只收 0.6 以上的高光、分色、按「越灰补得越多」补彩度，暗区（血色禁地 / 坠魔谷）基本不动。
- 光照 / 配色：主城 `_build_env`（环境光淡紫蓝 0.5、日光更暖、曝光 0.98）、铺地 / 石墙换暖色石、地面烘焙暗角 `_ao / _quad_ao`；
  大世界 `raid_data.gd` 的 REGIONS[0/1/3] 环境光降一档、LOOK 的曝光 1.0 / 饱和 1.08，草原石板和草色。
  量出来（手机档，改前 → 改后）：主城「又亮又灰」的像素 26~43% → 5~9%，草原 45~50% → 15~20%；平均饱和 0.15~0.18 → 0.20~0.27；过曝 1% 上下 → 0.1%。
- 近裁面 `camera_rig.gd` 0.1 → 0.2。

**z-fighting 的查法（以后加方块建筑都先跑一遍）：**
- `_tasks/look_20261123/look_probe.gd`（`-s` 跑，`--qa-look --tag=x [--hub] [--meadow] [--dump] [--touch] [--perf]`）：正常开机到主城 / 进草原，
  按固定机位存 `_shots/look/<tag>_*.jpg` 并打印亮度 / 饱和 / 过曝 / 灰白占比；`--dump` 把场景网格写成 `geo_<tag>_<场景>.bin`；`--perf` 同进程开关交替量调色表 / 辉光 / 花瓣。
- `python -I _tasks/look_20261123/zfight.py <geo.bin> [--box x0,z0,x1,z1] [--skip 网格名片段]`：找同朝向、共面（< 1 毫米）或贴得太近（< 4 厘米）
  而且面内有重叠的三角形对，剔掉埋在实心里的，按 8 米一格汇总。整张草原 46 万三角形要十几分钟，用 `--box` 圈中间。
  方块小人（路人那张网格）内部有一批互相贴着的面，要 `--skip` 掉；透视门里的场景副本脚本自己跳过。
- 根因：手机 / 网页（兼容渲染器）深度是 24 位、不是反向 Z，近裁面 0.1 时 100 米外只分得开 6 毫米；完全共面的在哪都闪。
- 这次修的类型（block_world.gd / hub_hall.gd）：桥墩顶和路面同高、拱洞深色块和拱石的顶 / 端面共面、护栏整 1 米高（旁边的地高一格时栏顶和地面同高）、
  城垣相邻两段同高、树冠 / 云团互相叠（现在按位置歪一两度 `BlockWorld._wob`）、门匾和拱顶石同面、牌匾背面只鼓出 1 厘米、花坛上的灯座、互相穿插的花。
  中心 520 米见方的草原：看得见的共面重叠 270 → 81 平方米（81 是护栏那项修之前量的，修完没再量），贴得太近 462 → 19；主城 17 → 7（剩的多是墙体里看不见的和小人内部）。
- **规矩**：不同颜色的两个面不共面，叠在别的面上的东西至少高出 / 鼓出 6 厘米；同色可以共面；盒子的高别取整米（地形高度是整数）；宁可垫薄方块也不叠面片。

**没做 / 留着的：** 别的区域（黄枫谷 / 血色禁地 / 云梦山 / 坠魔谷）的地标只吃到通用构件的修复，没逐个过（全图清单在 `_shots/look/zf_bd_meadow.txt`，
坠魔谷 (-536, 158) 有一块 85 平方米的）；农场门的门面片和门柱只隔 2 厘米（别的会话的 hub_portal）；手机档没开抗锯齿（3D 按 720 线放大）；真机没看过。

**部署：** 工作区的 hub_hall.gd / camera_rig.gd 带着没上线的 QA BUG-02 那几段。还原线上源码的办法：hub_hall = 工作区版去掉 `occl_fn` 三段，
camera_rig = `D:\GodotProjects\修仙游戏_iso_touchcam_live` 那份；用一个只有 project.godot + export_presets.cfg + 几个脚本的小工程 `--export-pack "Web"`
把 .gd 变成 .gdc，和线上包里同名项比 md5（一致才算还原对了），再用 `C:/Users/chenyahan/xian_scene_art/tools/pck_overlay.py` 叠到线上包上。
相关：[[hub-hall]] [[web-renderer-color-space]] [[web-mobile-deploy]] [[farm-and-skybox]] [[meadow-ghibli-art]] [[concurrent-writers-check]]
