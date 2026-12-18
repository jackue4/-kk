# 涩谷高楼材质与屏幕盘点（只读，2026-12-17）

工程根 = `H:/游戏资源/xiuxian-RPG/游戏源码/`，下文路径都相对它。没有运行 Godot。所有显存数字都是按代码推算的，没有实测，标「估」。

## 0. 贴图清单：`content/map_shibuya/textures/`

| 文件 | 尺寸 | 磁盘大小 | 导入方式 | 运行时怎么用 |
|---|---|---|---|---|
| boards_atlas.png | 2048² RGB | 3.72 MB（ctex 3.47 MB） | mode 4 Basis，带 mip | 广告和大屏图集（city_board） |
| ce_signs.webp | 2048² | 337 KB（ctex 1.43 MB） | Basis，带 mip | 外圈分区招牌 |
| ce_surf.webp | 2560×2048 | 329 KB | mode 1 有损，无 mip | 运行时切成 5×4=20 层 512²，手机档切成 256²，转 RGB8，在 CPU 上生成 mip（ce_kit.gd:67-95） |
| cl_front.webp / cl_front_s.webp | 4096×2048 / 2048×1024 RGBA | 616 / 293 KB | 有损 | 切成 16 层（每层 1024×512，手机档 512×256），转 **RGBA8**，在 CPU 上生成 mip（cl_life.gd:100-143）。估显存：电脑 44.7 MB，手机 11.2 MB |
| mc_surf.webp | 3584×2048 | 1.46 MB | 有损 | 切成 7×4=28 层 512²，手机档 256²，转 RGB8（mc_kit.gd:46-62）。估显存：电脑 29 MB，手机 7.3 MB |
| mc_sign.webp / mc_goods.webp | 各 2048² | 950 KB / 1.06 MB | 有损 | `_mip` 在 CPU 上生成 mip，**手机档不缩小**（mc_kit.gd:85-90）。估显存：两张合计约 33 MB |
| cl_ground / cl_folk / cl_tags / cl_rides / cl_say / cl_minis | 见 ls | 0.02–0.44 MB | 有损 | 生活层用 |
| co_*（land / map / rock / shore / signs / leaf / clouds） | 1024² 级 | 0.05–1.2 MB | mode 0 无损 | 海岸用 |
| minimap.png | 1024² | 862 KB | 无损 | 小地图 |

风险：上表里「运行时解码、CPU 生成 mip、不做 VRAM 压缩」的几张，违反地图制作性能要求 MS-32 / MS-33 和性能开发规范 §3.11 第 12 条（手机 3D 贴图 ≤ 1024²，不在 CPU 上生成 mip），樱丘那批也在内。新做的高楼贴图不要照这种方式加载。

## 1. 高楼立面现在怎么画

**几何**（`_tasks/tokyo/tools/city_bake.py`）
- 每栋楼是把 1 米像素的占地掩码直接拉高成柱体（`building_geo` :854-921），**整栋只有一个高度**。没有退台、裙楼、楼冠、女儿墙，屋顶就是一张平面（贪心合成矩形）。
- 斜向的立面是 1 米一级的锯齿台阶（city_props.gd:624 的注释也写了「斜立面是 1 米一级的台阶」）。
- 外圈的楼由 `ring_geo` :924 合成一张 2–4 米格的高度场。每格取格里最高的楼顶，只在有高差的地方出墙，楼和楼之间的隔墙被吃掉了。
- 窗户、窗台、竖肋都没有几何，全是平面四边形。

**UV**
- 网格本身**没有 UV0 和顶点色**，只有 `UV2 = (楼号, 面的种类)`：0 外墙，1 屋顶，2 室内，3 断面（city_bldg.gdshader:9）。
- 立面坐标由着色器按物体坐标现算：`u = p.z 或 -p.x`（按面的朝向二选一），`v = p.y - (base+1)`，层号 `fi = floor(v/fh)`（:215-218）。这样完整楼的网格和 DK 体素四边形能严丝合缝。

**楼表 bdata**（RGBAF 纹理，每栋 3 格，city_world_scene.gd:465-473）
- 第 1 格：底、顶、层高、样式。
- 第 2 格：rgb 颜色 + 种子。
- 第 3 格：(空, 能拆, -, -)。其中 **x、z、w 三个通道空着**，以后可以放墙面材质层号、楼冠样式，不用改布局。

**5 种样式**（city_bake.py:703-726 分配样式；配色表 PALETTES :688-700）
| 样式 | 画法 | 主要参数 |
|---|---|---|
| 0 玻璃幕墙 | ≥60 米的楼有 80% 用它 | 1.5 米一格竖梃，层间带 12%，60% 的楼每 3–6 格加一根粗白竖条（:253-281） |
| 2 横向带窗 | 窗带占层高 0.30–0.88 | 1.8 米一格 |
| 4 竖向格栅 | 铝板竖条 + 后面深色玻璃 | 0.75 米一格 |
| 1 实墙开窗 / 3 小店铺 | 窗宽 55% / 42% | 开间 2.6–3.6 米 / 2.4 米 |

**其他层**
- 一楼店面：每 7.8 米一间（:371-443），用 front_t 店面贴图和 `signs` 招牌图集（4×32 格）。
- 程序花纹上面再叠一层手绘窗格贴图 `front_t`（cl_front.webp）：第 12–13 层是实墙窗，各 4×2 格；第 14 层是带窗；第 15 层是幕墙（city_front.gdshaderinc）。
- 夜里亮窗由 `win_lamp` / `win_fall` 算。
- 玻璃：负责人 12-14 说「不要玻璃反射」，`m_glass_flat.a = 1`，所有预设都是同一块平涂的玻璃色（city_mood.gd:40,61,78,99…）。

**有没有裙楼、楼顶设备、竖肋**
- 裙楼：没有几何，只有一楼店面这一层贴图。
- 楼顶设备：`roof_units`（city_bake.py:1401）共 791 个，是**纯色 BoxMesh**，只有 3 种颜色（city_props.gd:1152-1174，Cel.flat），而且只给核心区的楼。外圈楼由海岸那边的 `co_build._roofs` 补（rf_ac / tank / solar / garden / stair 这几种原型，co_build.gd:307 起）。
- 竖肋：只有着色器画出来的白线，没有几何。
- 屋顶表面：1.2 米网格 + vnoise，三种灰绿（:459-468）。

## 2. 为什么看起来不如樱丘（按技术原因列）

1. **只有一档明暗，没有体积**。楼用的是 `cel_light.gdshaderinc`，受光面是常数 `lc*lit`（cel_light:56-59），两个朝向不同的受光面一样亮。樱丘的 `mc_surf` 自己写了 `light()`，受光面按 `mix(0.72,1.04,ndl)` 再分一档（mc_surf.gdshader:56-68），楼就有了体积。
2. **墙面没有材质细节**。墙只是 `col × (0.9+0.12·vnoise)`（:336）。樱丘每一层都是手绘贴图：深缝、朝光一侧亮倒角、背光一侧暗边、每块 ±3% 色差、云状脏迹（_tasks/city_machi/tex_surf.py 的 `blocks / emboss / paint`）。
3. **没有落地感（AO）**。樱丘把墙脚、檐下的暗烘进了顶点色（mc_surf 头注释）。高楼只有全局的竖直渐变 m_grad_lo/hi，墙脚、招牌下面、楼和楼的夹角都没有暗部。
4. **窗洞没有真实进深**。樱丘的窗是开洞的，带 0.18 米侧壁（kit.py:61 `wall(... dp=.18, reveal=True)`），倒角盒的上沿还有亮边（kit.py:52-58）。高楼只是在窗上沿和一侧画一条暗带假装进深（:365），大面积看还是贴纸。
5. **颜色**
   - PALETTES 基本是 0.55–0.90 的低饱和灰，靠 `pop_b 0.22 / pop_s 1.12` 硬提亮。
   - 一栋楼只有一个颜色，没有分段配色和点缀色。
   - 玻璃全城一块平涂色，≥60 米的楼 80% 是幕墙，结果是成片同一种浅蓝。
6. **窗格比例和重复**
   - 幕墙格是 1.5 米 × 4 米层高，窄而高，层间带只占 12%。实墙窗占开间 55% × 层高 56%。
   - 手绘窗格总共只有 16（实墙窗）+ 8（带窗）+ 8（幕墙）格，950 栋楼共用，每格靠哈希随机挑，满墙是花点，没有结构。
   - 没有「底 / 中 / 顶」三段式，没有转角处理，没有隔几层一道的设备层。
7. **斜立面是锯齿**。1 米一级的台阶上，`u` 在 x 和 z 之间来回切换，1.5–3.6 米的窗格根本画不完整，斜向的楼面显得很碎。涩谷有不少斜街，具体占多少比例「未核实」。外圈 2–4 米的合并格更严重。
8. **缺的层**：退台、女儿墙和压顶线、楼冠、裙楼雨棚和挑檐、阳台、外挂空调和管线、上层招牌，屋顶设备只有纯色盒子，没有脏迹和雨痕。
9. **远景**：PF-52c 的 `far_wall` 在网页档把细节平均成横条，再加一层平涂，远看更单调。

## 3. 樱丘 `mc_surf` 的做法能搬什么、要改什么

**能直接搬**
- 贴图数组 + 米制 UV。高楼的 `u` / `v` 已经是米了，直接 `texture(surf, vec3(u/SPAN, v/SPAN, layer))` 就行，不需要 UV0。这样 **DK 体素四边形也照样对得上**（DK 用的是世界坐标）。
- mc_surf 的 `light()` 受光分档（:53-68）：搬进 city_bldg 作为自己的 `light()`，或者在 cel_light 里加一个开关宏（cel_light 是全项目共用的，改它要另外确认）。
- `tex_surf.py` 的画法流水线（块 → 离边距离 → 深缝 → 亮倒角 → 色差 → 脏迹），可以直接用来画高楼的新层：石材挂板、ALC 板、竖长条瓷砖、铝板、幕墙单元板、楼冠格栅。
- 现成的 28 层里有 CONCRETE / TILE_V / TILE_S / SIDING / PLASTER / BRICK / CORRUG / METALROOF / ROOFTAR 可以直接用。如果和 mc_kit 共用同一个 Texture2DArray 实例，**不增加显存**。前提是樱丘总会随关卡载入，这一点「未核实」；载入顺序也要调，mat_bldg 现在比 mc_kit 建得早。

**要改的**
- SPAN 要按楼的尺度来，每格 4–8 米，再叠一层大尺度变化（每几层一段、每个面一个哈希、每栋楼的点缀色），不然高楼大面积会看出平铺。
- AO 不能烘进顶点色：网格没有 COLOR，DK 四边形也没有。改成着色器里按 `v` 压墙脚，按 `top - p.y` 画压顶和女儿墙线（bdata 第 1 格的 `top` 现成），一楼雨棚下面已经有 `sof` 可以加深。
- 材质层号放进 bdata 第 3 格的 z、w（city_world_scene.gd:473），按样式和种子挑，或者在烘焙时指定。
- 窗还是程序画（要保证 DK 能对上），但要加亮倒角线：窗台上沿亮、下沿暗；层间带上沿亮。
- 手机档每层 256²。建议改成导入时就是 Texture2DArray，用 Basis 压缩，免得运行时在 CPU 上生成 mip。Basis 分层纹理在网页上能不能转码「未核实」。
- 着色器先合并：`city_bldg.gdshader` 是一份**完整的本地复制**（带 PF-52c 的 far_wall / far_win），`.gdshaderinc` 是 DK 版本，同一份画法有两份（city_bldg.gdshader:4-5 自己写了）。改材质前先把 far_win / far_wall 并进 inc，否则要改两处。
- 斜立面的锯齿光靠材质解决不了，要在烘焙时把斜边拉直或吸附成斜面。动几何会牵动 DK 栅格和服务端地图包，见第 5 节。

**开销**：每个墙面片元多采样一次贴图数组，ALU 反而可以比现在大量的哈希和 vnoise 少。新增层显存估算：
- 512² RGB8 + mip，每层约 1.05 MB；手机 256² 每层约 0.26 MB。
- 如果走 Basis，ASTC 下 512² 每层约 0.35 MB（估）。

## 4. 广告牌和屏幕系统，以及「轮播游戏画面」

**现状**
- 摆点来自烘焙：`meta_props_compact.json` 的 props.boards 共 348 块。大屏（kind 0）**26 块**，宽中位 12.2 米、高 6.8 米，最大 36×20 米；静态广告牌（kind 1）152 块；竖招牌（kind 2）170 块。
- 大屏的比例按 16:9 烘（city_bake.py tower_screens，`h = w*0.5625`），图集格子却是 2:1，所以画面被**纵向拉伸约 12%**。
- 渲染：一个 MultiMesh 实例对应一块牌（city_props.gd:592-646），`INSTANCE_CUSTOM = (广告号, 种类, 相位, 亮度)`。
- 着色器 `city_board.gdshader`：kind 0 每 7 秒换下一张，用横向擦除过渡，叠 160×90 的 LED 像素点，近处才显示（:45-62）；kind 1 / 2 吃光照，带一点自发光。夜里由 city_mood 改 `screen_glow / board_glow / night_k`（:65,103…）。
- 图集 `boards_atlas.png` 2048²，用 Basis 离线烘好（PF-55m，`_tasks/perf/pf55m_bake_atlas.py`）。上面 4×6 共 24 张横图（512×256），最下面一条 16 张竖图（128×512）。现在的 24 张横图是 Q 版角色风的广告（我看过缩略图）。
- 别的屏幕：ce_dogen.gd:80 有一座圆筒屏幕塔（四张海报轮着贴，走 ce_signs）。mc_sign 和 co_signs 都是静态图。

**几种做法比较**

| 做法 | 结论 | 理由 |
|---|---|---|
| 视频纹理（VideoStreamPlayer + Theora） | 不推荐 | 网页是单线程，解码在主线程，每帧还要做 YUV 转 RGB 并上传一次纹理（性能没有实测，「未核实」）。还要常驻一个播放节点，和帧预算、规范 §3.11（不新增常驻 SubViewport 那一类）冲突。 |
| SubViewport 实时拍游戏画面 | 否决 | 相当于再渲染一遍场景，规范 §3.11 第 5 条明令不新增常驻 SubViewport。 |
| **截图帧序列 + 图集翻页**（推荐） | 推荐 | 见下 |

**推荐做法**
- 用 `_tasks/trailer/run_hidden.py` 隐藏截图，拍战斗、飞剑、Boss、传承变身的画面，裁成 16:9，调色，加台标和片头字条，离线拼成图集并按 Basis 导入，进 map_shibuya 包。
- 着色器上（只改 city_board.gdshader 的 kind 0 分支，不新增变体）：
  - 每张图停留时缓慢推拉平移（Ken Burns：uv 缩放 1.0→1.08 加平移），看起来像镜头在动。
  - 换图用横向擦除或扫描线故障过渡。
  - 可选做 2–4 帧的短循环，6–8 fps，表现技能爆闪。
  - 加滚动字幕条（程序画，不占贴图）。
- 修正 16:9 拉伸：新图集的格子直接用 16:9。

**内存估算**（Basis 转码后带 mip；PF-55m 的实测口径是 2048² 在 BC7 / ASTC 下约 5.3 MB，BC1 / ETC 下约 2.7 MB）

| 方案 | 内容 | 显存 | 包体 |
|---|---|---|---|
| A 最省 | 把 boards_atlas 里一部分横图换成游戏截图，重烘。kind 1 的静态牌按下标只用广告格 | **+0 MB** | ≈ +0 |
| B 独立屏幕图集 2048² | 5 列 × 9 行 = 45 帧，每帧约 409×227（16:9） | +5.3 MB（ASTC / BC7）或 +2.7 MB（ETC / BC1） | 约 +3.5 MB（参照 boards_atlas 的 ctex 3.47 MB） |
| C 手机用 1024² | 45 帧，每帧约 204×113。一块 12 米宽的屏在 30 米外、720p 手机上约占 360 像素，会偏软 | +1.3 / +0.7 MB | — |

建议：电脑和手机先都走 A 或 B，A 零成本先上。MS-33 规定手机贴图超过 1024² 要在任务卡里写理由，PF-112 计划给广告图集降分辨率，所以 B 要在任务卡里单独说明。圆筒屏幕塔和樱丘的屏幕可以共用这张图集：在 ce_surf / mc_surf / co_surf 里加一个「屏幕层」（例如层号 102，按 TIME 翻页），一共 3 个着色器各加一小段分支。

## 5. 改高楼材质会牵动哪些系统

1. **两份上色代码**：`shaders/city/city_bldg.gdshader`（完好版和远景版，带 far_wall / far_win / CITY_FAR）和 `city_bldg.gdshaderinc`（DK 用）。要么两处一起改，要么先把它们合成一份。
2. **DK 破坏的两个变体**
   - `city_bldg_dk.gdshader`（DK_HIDE）和 `city_dk.gdshader`（DK_QUAD，体素四边形，用世界坐标 dk_wp，楼号靠 `dk_bid` 栅格查，镜像副本靠 `dk_shift` 平移）。
   - 新画法只能依赖位置、法线、楼号，不能依赖顶点 UV 或顶点色，否则体素块和完整楼的花纹会接不上。
   - `scripts/city/city_dk.gd:62-73` 会把 bdata / signs / srgb_in 抄进 mat_dk 和 qp，**新增的贴图 uniform 要在这里补**。
3. **远景 LOD（PF-52c / PF-55h）**
   - city_world_scene.gd:248-290 建 `_mat_intact / _mat_far`，复制 uniform 的名单在 :254、:277、:288 三处（`["bdata","signs","srgb_in"]`），**新贴图三处都要补**。
   - 远近切换在 :420-427。`far_wall()`（city_bldg.gdshader:114-192）要给出和近处新画法一致的平均色，不然在 far_win 处会跳。far_win 只有网页档开，`Quality.value("far_win")` 在 :264。
4. **镜像循环世界**：city_world_scene.gd:8-230，邻格象限的楼体用 `_render_mesh(..., mat_bldg)`（:65），会随 `_tick_mirrors` 惰性建。材质共用，一般不用改，但要截图看接缝。
5. **夜景窗灯和氛围**
   - city_mood.gd：`BLDG_SHADERS` 按 resource_path 匹配（:24）；`BLDG_KEYS`（:319）；各预设的 bldg 段（:40,61,78,99,123,143,163）；`m_fresh` 海边配色（:711）；front_t 也从这里灌（:714）；`_walk` 只遍历 `material_override`（:740-746）。
   - city_front.gdshaderinc 里的 `win_lamp / win_fall / front_put`，cl_life.gd:100-106 载入的 cl_front 贴图（重画窗的话要改 `_tasks/city_life/front.py`）。
   - 新加随时辰变化的 uniform，要进 BLDG_KEYS 和每一套预设。
6. **cl_see / cl_wall 网点看穿版**（scripts/city_life/cl_wall.gd）
   - `WANT` 名单在 :15-16，新的着色器文件要登记。
   - `weave()`（:80-109）对源码有几条要求：必须有 `shader_type spatial;`；`void fragment()` 的大括号要能配对；要有 `varying flat int v_id`（按楼号整栋变网点）；DK 版要能认出 `#define DK_QUAD`；fragment 里**不能提前 return**（网点染色是追加在函数末尾的）；render_mode 里的 cull_back 会被换成 cull_disabled。
   - `_copy`（:154-158）按 uniform 列表照抄参数，新增 uniform 会自动跟上，但每帧要多抄几项。
7. **着色器预编译和首编**：main.gd:969 和 :993 是预热名单，:1045 是首编耗时估值（city_bldg 15 ms）；city_world_scene.gd:313-318 有预画样本。DK 的两个变体，加上三个对应的看穿版，都要重新编译，网页首编耗时要重测（PF-112）。
8. **描边约定**：`ROUGHNESS=1` 是「场景」的标记，描边按场景线画（city_bldg.gdshader:496-497）。网页的 compat 档要关掉 srgb_in，同时 `alb` 要往下压一档（樱丘用的是 0.90）。
9. **和几何、烘焙挂钩的部分**（只有改几何才会牵动，只改材质不会）
   - city_bake.py：`building_geo`、`ring_geo`、`billboards`、`tower_screens`、`roof_units`，以及 `approved_1209` 锁定的样式和颜色（:1429-1436）。
   - city_props.gd：广告框插进墙里的深度（:624-626），屋顶设备的位置。
   - 地面挖掘和 DK 栅格（dk_src_city.gd）。
   - 服务端地图包和 mapVersion：碰撞变了，按「服务端改造专项」走，要人工确认。
10. **不受影响**：nyc 和 sfgate 用的是各自的 `ny_bldg_dk` / `sf_bldg_dk`（ny_level.gd:20-21，sf_level.gd:20-21）。外圈分区（ce_surf）、海岸（co_surf）、樱丘（mc_surf）是独立着色器，但要统一画风的话也该一起调。

## 未核实
- 斜立面楼栋占多少比例。
- 樱丘是否总会随关卡载入（能否共用 mc_surf 的贴图数组）。
- Theora 在网页单线程下的解码开销。
- Basis 分层纹理在网页上能否转码。
- GL 驱动对 RGB8 的实际显存占用（上面按 3 字节每像素估）。
- 主控需要实测显存时，跑 `_tasks/perf/pf_mem_tex.gd --memtex-city`。
