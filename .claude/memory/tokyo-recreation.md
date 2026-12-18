---
name: tokyo-recreation
description: 东京还原：12-09 起做的是**涩谷全向十字路口**关卡；**同晚接成主城第 5 颗星球「涩谷」、元婴可进、往高空飞回主城**（scripts/city/，网格体素、楼可拆可塌）；画面完全对照用户的 MIGHTREYA 录像；广告图先占位、用户后出；数据工具在 _tasks/tokyo/；**同晚外圈改版：只留核心 244 米真实数据、外圈 120 米方格路网 + 环路 + 公园带 + 8 栋地标塔（city_layout.py）、楼顶镂空修了、碎块 / 瓦砾 1 秒消失**
metadata:
  node_type: memory
  type: project
  originSessionId: 08d4a49b-b19d-49bd-a48f-3684320a8809
  modified: 2026-12-09T04:51:14.746Z
---

**12-09 用户新要求（本会话我是第一责任人）**：新开一个关卡，**不用方块搭**，用「mesh 类体素」还原**涩谷全向十字路口**周围 1 公里；楼都能拆、有物理坍塌感，但物理可控、开销可控；重点是场景表现 / 美术 / 破坏 / 按高度图还原。
- 「广告美术图先占位，后续我来输出」→ 占位图在 `assets/city/shibuya/ads/`（wide_00..23 2:1、tall_00..15 1:4，右下角标编号，同名替换），生成脚本 `_tasks/tokyo/tools/make_ads.py`
- 同日晚（他去睡觉前）：「游戏内现在有一套三渲二的日漫风格，美术风格这块需要你重点还原，**完全对照我发给你的视频**去还原里面的美术细节，光照渲染」。视频 = `C:\Users\chenyahan\Videos\Captures\《超能蕾雅的異次元之旅》MIGHTREYA DEMO ... 2026-12-09 12-47-32.mp4`（他早先给的参考图就是这游戏的涩谷）。看帧用 imageio_ffmpeg 自带的 ffmpeg 抽到 scratchpad。

关卡：`scripts/city/`（city_level / city_world / city_voxel / city_collapse / city_debris / city_props / city_data / city_boot），`shaders/city/`，烘焙 `_tasks/tokyo/tools/city_bake.py`（`AREA=shibuya`，出 `assets/city/shibuya/`）。启动 `res://scripts/city/city_test.tscn`（不改 main.gd），自检 `-- --city-shot` / `--city-perf`。Destruct 加了第 4 种模式（关卡有 dx_city_blast）。

**对照录像定下的画面规矩（12-09 夜，我定的，用户还没看）**：天 = 饱和蓝 + 大团积云；玻璃幕墙按菲涅耳（正看透出暗室内 + 每层顶一排日光灯、斜看反天光），白色竖梃 + 每几格一根粗竖条，反光色往灰拉；人行道砖红色错缝砖 + 贴路沿一条黄色盲道，路面里一条黄色禁停线；沥青中深灰；一楼店面 = 柱子分间、深色玻璃透暖光 / 货架 / 海报、雨棚阴影、上面招牌取图集 `assets/city/shibuya/shop_signs.png`（4×32 块 8:1，`tools/make_shop_signs.py` 生成，通用品类词 + 虚构店名，可同名替换）；圆团行道树 + 绿篱；路口 70 米内不放车（疏散了）。

**12-09 晚用户试玩后：「场景天空过曝了，有点太亮了」「场景整体三渲二的感觉有点弱，强化一下日漫赛璐璐风」**→ 整关改成游戏的两段式三渲二（我定的做法，用户还没看）：
- 楼 / 地面 / 街景 / 碎块全部 `#include shaders/cel/cel_light.gdshaderinc`（亮 / 不亮两档、暗部 = 环境光的蓝灰、硬阴影一刀切）；粗糙度 1 = 「场景」记号。StandardMaterial3D 的几处换成 `scripts/city/city_cel.gd` 的 flat()（车带硬高光 + 边缘光）
- 环境在 city_level 的 `_cel_env()`：线性色调映射、环境光 = 暗部色 (0.58,0.62,0.82)、主光 = 受光色 (1.05,1,0.91) − 暗部色，**在线性空间减**（屏幕色直接减受光面会偏粉灰）；深度淡雾；关 SSAO / SSR / 环境反射；F9 调参面板的光照几项照样生效
- 第一版暗部 (0.52,0.58,0.89) 太蓝紫、玻璃反光太饱和 → 收成灰蓝
- 玻璃不靠引擎反射：按反射方向画「天渐变 + 对面楼剪影」+ 动画背景式的斜高光带
- 天：地平线亮雾收薄、太阳晕收小；云边硬切 + 三档平涂（白 / 淡蓝 / 云底蓝紫）
- 场景也描线：city_level 每帧设 cel_mode 的 `scene_lines`（0.7）/ `scene_far`（300 米），离场归 0（cel_mode 只加了这两个变量）
- 调画面：`-- --city-look --tag=X --cel [--cenv=shr:0.58,ltr:1.05,glow:0.35,haze:0.36,lines:0.7,...]` 出 `_shots/preview/look_X_*.jpg`（含自动找楼拍的店面近景）；镜头位置每次跑会有出入
- 性能（GTX 1050 Ti，1600×900，三渲二开）：静止 GPU 16.5 ms（关 SSAO / SSR 前 22.6）；坍塌开始约 10 ms（坍塌体借现成的块网格、着色器按截断高先藏、块按预算慢慢重排）；一炸 5~37 ms；`--city-perf [--static-only]` 打 GPU / CPU 分解和各类三角形数

**12-09 晚：「然后将这个地图作为一个单独的关卡上传到游戏内，元婴可进」→ 已接进正式流程**：
- 主城头顶**第 5 颗星球「涩谷」**（hub_planets.PLANETS 末尾，realm 3，西北 (-430,640,-520)、r 130，夜城配色）；飞近空间跳跃进图，和其它星球一样。接在最后是因为教学片 / 自检按 0~3 号认前四颗
- main.gd：`LEVEL_MIN_REALM` 加 city:3、`hard_level_lock` 改成看 LEVEL_MIN_REALM（以前只认 EX_LEVEL_IDS）、`_enter_level` 加 is_city 分支建 city_level（单人 solo、无搜打撤管理器、精简 HUD、Warm "ex"）
- 回主城 = 往高空飞过 `EXIT_Y` 360 米（发 exit_requested，落主城南口）；快到时顶上提示还差几米，进图后 6 秒提示一次（载入期间不计时）；sky_arrive_h 70 米、scene_bounds 640/420
- 调试键 G/H/J/K 只在 city_test.tscn 里开（city_boot 设 `debug_keys`）
- back_blur 的 keep 从 4 个扩到 6 个（不然第 5 颗星被当场景外虚化）
- 网页导出：`export_presets.cfg` 的 include_filter 加 `assets/city/*.bin,*.gz,*.json`（不加就不进包，进图直接没楼）；包 +11 MB
- 自检 `-- --city-entry [--max-lv] [--touch]`（正常主场景，main.gd 自检表接 city_boot；**网页版命令行不能指定场景**，探针页也用这组参数）：不带 max-lv 查锁、带了飞近星球→跳跃进图→拍到达→飞出回主城；兼容渲染器 + 触屏 59~60 FPS
- 进图下方左角（手机左上角）常驻一行地图数据出处（ODbL 要求）
- 解压后的数据：grid 32 MB、mesh 39 MB（手机网页内存要盯，见 [[web-memory-budget]]）

老的浅草数据（3.5 公里、PLATEAU 实测楼高）还在 `_tasks/tokyo/out/`；工具已按 `AREA` 环境变量切区（asakusa / shibuya）。
- PLATEAU 的 measuredHeight 是最高点（裙楼插塔会被记成塔高），改用 lod1 楼体高
- Godot 读 16 位 PNG 会降成 8 位，游戏里读裸数据
- 网页版公开发布时要标出处：国土地理院、国土交通省 Project PLATEAU、© OpenStreetMap contributors (ODbL)
- 这台机器 Python 的根证书过期，访问 Overpass 走 curl（有镜像轮换）

**12-09 晚：「只保留最核心的十字路口中心区域，周围的场景不要用高精度数据了，街道布局太拥挤了…结合实际的游戏玩法，调整一下外围区域的场景布局；很多房子没有顶，天上看是镂空的；破碎的方块 1 秒后消失，节省内存开销，不要存留」**→ 我定的做法（用户还没看）：
- 外圈 `_tasks/tokyo/tools/city_layout.py`（常数 + 设计都在文件头）：核心 R_KEEP 244（一开始 200 把 Scramble Square 切了半栋，挪到 244 整栋留）→ 环形大道 258 / 宽 24 → 公园带（街区最近处 < 300）→ 120 米方格（大道 26 / 小街 16 交替）、每块一种花样；8 栋地标塔（近 4 栋按真实天际线方位、高 150~184）；地形外圈抹平
- **核心照认可版**：外圈一改，随机数流整体错位，核心楼的样式 / 颜色 / 种子 / 招牌 / 屋顶设备 / 树全变了 → city_bake 读 `_tasks/tokyo/shibuya/approved_1209/`（认可版的 bldg / grid / meta，别删），按楼号映射照搬
- 楼顶镂空 = 烘焙里屋顶面绕序反了（Godot 顺时针是正面）→ `write_mesh` 里 kind 1 单独换绕序
- 碎块 `city_debris.LIFE` 1 秒（最后 0.3 秒缩没）；瓦砾堆 `city_world.collapse_done` 1 秒后沉下去删 + 清 _rubble；断口补封顶 `_cap_stump`（uv2 kind 3 断面）
- 树 / 街景：见下面循环世界（改成通用的 240 米切格子）
- 量级：楼 9120 → 950（能拆 1845 → 380），楼体顶点 128 万 → 10 万，mesh.bin.gz 2.7 MB → 0.2 MB，载入 400 → 150 ms
- 自检：`--city-top --tag=X`（9 机位俯视 / 外圈）、`--city-debris`（碎块 / 塔塌 / 封顶，塔大要一圈圈往里打）、`--city-perf --static-only [--perf-high]`、`--city-dir=<绝对路径>` 读别的数据做新旧对照（**别再往 assets 里换文件对照：被打断会把旧数据留在工程里**）
- 性能数字很飘：用户自己开着游戏窗口时 GPU 被分走，新旧要交替测

**12-09 晚（`8f6e2ee` 入库推送之后）用户：「场景可以做成一个循环吗，从一头飞到另一头，不要空气墙阻挡的感觉」**→ 循环世界（docs/02 §14 写全了）：
- 周期 1920 米（16 × 120），接缝 ±960 在 k = ±8 的主干道中线上；`city_layout.periodic_edge` 把接缝 180 米内地形抹成一个高度；街景铺满整格再按 `in_box` 裁；meta `period`
- 游戏里：CityData 查询折回；8 个邻格根节点 `Mirror_dx_dz`。**楼 / 地面在邻格里要合成四象限大网格**（逐格复制 +930 个绘制调用、合了只 +14）；封顶 / 街景格子逐个复制；**体素块别复制**（Boss 战打烂一片上千块，复制 +1500 绘制调用）→ 邻格楼用 mat_vox 不挖洞
- 街景一种一整张 MultiMesh 铺满 1920 米剔不掉（图元 2000 万）→ `_cellize_all` 240 米切格子 + 可见距离，藏实例走 `_hide()`
- `city_level._wrap_player`：挪人 + 镜头私有缓存（`_rq_piv` 等）+ 拖尾 `_pts` / 披风 `_pos/_prev` / top_level 节点 + Vfx.root 下 400 米内特效；`wrapped(offset)` 信号、`period()/wrap()/near()`——**boss 那边（scripts/city_boss/，别的代理）要接这个信号**
- 自检 `--city-loop`（接缝高差 0、四趟过缝无跳变）、`--perf-at=`、对照 `--city-nomirror` / `--city-nocell`
- 12-09 晚 Boss 会话（scripts/city_boss/，别的代理）反馈：坍塌清体素 40~85 ms → 改成 `_clear_q` 分帧（每帧 3 ms，塔 69 → 0.4 ms）；`_request_collapse` 的 `for bd: Node in bodies` 遇到刚 free 的坍塌体报错（老 bug）已修；`--perf-hits=N` 量打烂一片以后的帧；剩下的大头是上千个体素块各自一个网格（打烂一片约 1900 绘制调用），以后要做就是体素块合批；**线上 fb63b67**（80caa4f 那版邻格的楼是空的：`(arr[i] as PackedVector3Array).append_array()` 拼的是拷贝；Variant `as` Packed 数组也是拷贝，要原地改用类型赋值）
