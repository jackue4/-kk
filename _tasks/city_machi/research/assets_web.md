# assets_web：可合法商用的网上素材调研（2026-12-16）

只看了授权页、公开 API 和缩略图；没有下载任何模型 / 贴图包（例外：为看图取了 Poly Haven 三张 1k 颜色图，只在内存里缩成预览）。
预览拼图在 scratchpad/web_assets/th/：ph_tex.jpg、ph_mod.jpg、acg.jpg、sf1.jpg、sf2.jpg、big.jpg（樱花树与藤的大图）、three.jpg、ours.jpg（现有三张图集）。

## 0. 总判断
- 参考视频（f_008.jpg 等）的材质几乎是「干净底色 + 清楚的缝线 + 很弱的颗粒」，品质来自造型、倒角、树冠层次和光影，不是照片贴图。所以网上素材主要当「底料」，不能原样贴。
- 仓库已有现成处理流程：`_tasks/city_coast/tex_cc0.py`（`load()` 从 Poly Haven 下 1k 颜色图，`paint()` 去大范围明暗、保边平滑、压档、调浅），`_tasks/city_life/ground.py` 也用它。新贴图沿用这条路即可。
- 没找到 CC0 的整套日式街道道具包，也没找到 CC0 的、可直接用的樱花树模型。日式街道件建议自己建模。

## 1. 授权核实结果
| 来源 | 授权 | 核实 | 登录 | 备注 |
|---|---|---|---|---|
| Poly Haven https://polyhaven.com/license | CC0，可商用，不用署名 | 已读授权页 | 不用 | API（https://polyhaven.com/our-api）可商用，要带自己的 User-Agent；页面上的 logo / 示例渲染不在 CC0 内 |
| ambientCG https://docs.ambientcg.com/license/ | CC0，可商用、可放进游戏 | 已读授权页 | 不用 | 下载地址形如 https://ambientcg.com/get?file=<编号>_1K-JPG.zip |
| Kenney https://kenney.nl/support | CC0 | 已读；Car Kit 页也标 CC0、45 件 | 页面没提要登录 | 玩具低模风（按我对 Kenney 的了解，本次没看预览图） |
| Quaternius https://quaternius.com | 两处说法不同：素材包页写 CC0；https://quaternius.com/license.html 是自家 QAL v1.0（2026-08-28 更新） | 两页都读了 | 免费档直接下（未实际点下载） | 两种说法都允许商用进游戏、不用署名；QAL 禁止把素材单独转卖 / 转发。要用就按更严的 QAL，并存下载当天的授权文本 |
| Sketchfab | 逐个模型看；下面列的都由公开 API 返回 CC Attribution 或 CC0 | 授权字段逐个查过 | **要登录**（官方下载指南写明） | CC BY 必须署名作者 + 链接 + 注明改动；这要用户本人登录下载 |
| OpenGameArt | 搜索结果称 node/130355、node/114108、node/4604 是 CC0 | **未核实**，页面 403 | - | 先不用 |
| itch Mini Japan | - | 页面 404 | - | 排除 |
| itch eclair-assets | 标 CC0 | 是 Poly Haven / Kenney / Quaternius 的非官方转载 | - | 直接用原站，不用转载 |
| Wikimedia 日本路牌 SVG | - | **未核实**（本机访问报证书过期，没有绕过） | - | 路牌自己画 |
| Google Fonts 日文字体 | OFL，`ofl/<名>/OFL.txt` 存在 | 只查了文件存在，没读全文 | 不用 | delagothicone、rocknrollone、yuseimagic、kaiseidecol、reggaeone、pottaone、zenkakugothicnew、hachimarupop；适合招牌，只烘进贴图、不进包。mplusrounded1c 在该路径 404 |

## 2. 建议用的贴图（全部 CC0、不用登录）
大小：Poly Haven 是单张颜色图 JPG；ambientCG 是整包 zip（颜色 + 法线 + 粗糙等）。进包前都要重绘 + 并图集，最终每层只剩几十 KB。
链接：Poly Haven = https://polyhaven.com/a/<名>，ambientCG = https://ambientcg.com/a/<编号>。

| 用处 | 素材 | 大小 1k / 2k | 覆盖 | 判断 |
|---|---|---|---|---|
| 樱花树皮（横向皮孔） | PH sakura_bark | 0.96 / 3.83 MB | - | **推荐**，真樱花树皮，正好对题；先转灰、压档 |
| 沥青细颗粒 | PH clean_asphalt | 0.70 / 3.31 | 2.1 m | **推荐**，`ground.py` 已在用 |
| 沥青裂纹 | PH asphalt_02 | 0.73 / 3.08 | 3.0 m | 可选，只取裂纹 |
| 日式瓦（黑 / 灰） | ACG RoofingTiles013A、015A | zip 4.3 / 11.9、4.2 / 11.5 | - | **推荐**，形状接近日式波形瓦，干净无苔 |
| 日式瓦（旧） | PH grey_roof_tiles | 0.60 / 2.04 | 3.0 m | 备选，黄苔多，要先去色 |
| 橙瓦 | ACG RoofingTiles006 | zip 6.7 / 24.3 | - | 可选（视频 47-52 秒的橙顶小屋） |
| 木外墙横板 | PH dark_planks / weathered_plank_siding | 0.38 / 1.68、0.57 / 2.36 | 2.0 / 1.57 m | **推荐**，叠板明暗现成 |
| 木竖板、室内木 | PH japanese_cedar_planks / hinoki_planks | 0.70 / 2.81、0.53 / 2.12 | 1.13 / 1.89 m | **推荐** |
| 石挡墙 | PH japanese_stone_wall | 1.03 / 4.62 | 1.9 m | 已是 `tex_cc0.py` 第 10 层。视频 13-16 秒是斜格石挡墙，这张是横砌，斜格要自己画 |
| 红砖墙 | PH red_brick_03 | 0.69 / 2.97 | 1.0 m | 可选，自己画也行 |
| 竖条外墙砖 | PH rectangular_facade_tiles / concrete_tile_facade | 0.53 / 2.29、0.63 / 2.72 | 2.0 / 2.09 m | 可选，公寓外墙 |
| 卷帘门 / 波形铁皮 | PH painted_metal_shutter / corrugated_iron | 0.63 / 2.47、0.72 / 2.61 | 2.0 / 1.12 m | 自己画更干净，`ce_surf.webp` 已有两层 |
| 人字砖 | PH herringbone_pavement | 0.89 / 3.80 | 2.0 m | 已用；红砖路自己画更好控制缝宽和色差 |
| 常春藤叶 | ACG LeafSet029、LeafSet017 | zip 4.0 / 10.2、3.9 / 11.6 | - | **推荐**，取单叶轮廓拼爬墙藤卡片 |
| 绿叶（锯齿、接近樱叶） | ACG LeafSet024、LeafSet023 | zip 4.7 / 15.2、5.7 / 17.5 | - | **推荐**，拼叶簇 |
| 白色小花 | ACG FlowerSet001 | zip 3.5 / 8.6 | - | 可选，花箱；自己画也够 |

不合适：PH flower_scattered_asphalt（深褐底、碎屑紫色，不是花瓣），樱花瓣地面自己撒；ambientCG 搜 petal 结果为 0，flower 只有雏菊 1 套。
反射要求：只取颜色和明暗，不用金属 / 粗糙贴图去做反光。

## 3. 可参考 / 可用的模型
### Poly Haven（CC0，不用登录，glTF 1k）
| 名称 | 面数 | 1k 包 | 判断 |
|---|---|---|---|
| exterior_aircon_unit（两台） | 18,986 | 7.67 MB | 比例参考；自己做约 200 面加格栅贴图更合适 |
| fire_hydrant（两只） | 86,316 | 5.52 MB | 欧美式，不用；日式多为地下栓加红色圆牌 |
| utility_box_01 / 02 | 4,404 / 6,268 | 1.98 / 2.03 MB | 自己做 |
| potted_plant_01 / 02 | 96,030 / 69,806 | 6.33 / 2.63 MB | 太重 |
| fern_02 | 6,232 | 1.15 MB | 可减面做蕨类盆栽参考 |
| modular_electricity_poles | 200,610 | 12.42 MB | 木杆美式，不用；日式是水泥杆加变压器 |
| street_lamp_01 | 30,610 | 2.17 MB | 欧式灯，自己做 |
| jacaranda_tree / island_tree_01 / tree_small_02 | 31 万 / 373 万 / 465 万 | 215 / 66 / 101 MB | 网页端不能用 |
| wooden_display_shelves_01 | 3,174 | 0.47 MB | 尺寸参考 |
结论：全都是写实旧化风，面数也不适合手机网页。只当尺寸和结构参考。

### Sketchfab（都要登录；CC BY 要署名）。链接 = https://sketchfab.com/3d-models/<uid>
| 模型 / 作者 | 授权 | 面数 / glb / 贴图 | 判断 |
|---|---|---|---|
| Sakura Tree 01 / thejogoss9 `147ae7d0d332456a99ec6195e9b0cd4f` | CC BY（网页也核实） | 7,007 / 5.1 MB / 2048 | 最接近动漫感，作骨架参考或备用；花团层次比视频薄 |
| Japanese Cherry Tree medium / Sereib `e0306a4402b44fa08f55aa58518dcb9c` | CC BY | 11,654 / 9.7 MB / 2048 | 写实、偏暗，不选 |
| Cherry Blossom Trees / Jagobo `f69be55d2e4f4f73b568ebb185bd8496` | CC BY | 156,838 / 18.1 MB | 弯枝造型好，只作造型参考 |
| CC0 ソメイヨシノ / ffishAsia-and-floraZia `f5e6f5a985ea4fc2a14ee0b4b37572b5`、`e3317fd3fd514017abd3819f4fdf4bbd` | **CC0** | 107 万 / 77.5 MB；218 万 / 132.3 MB | 是一簇花的扫描，不是整棵树；可离线渲成花簇贴图或照着画。**唯一找到的 CC0 樱花来源** |
| Ivy / dangry `d8991bd2a8c84e96b15a721a833bd4c3` | CC BY | 1,044 / 23.3 MB / 2048 | 品质好，备选；先用自己拼的 |
| Yellow bicycle / volkovatatyana `4cc719f387cb4cb4aea6e12a27e06e2e` | CC BY | 16,174 / 0.9 MB / 无贴图 | 妈妈车造型合适，减面后可作停放自行车 |
| 3December Scooter / LiberiArcano `db9f2f8c6c4f418c9a2ca170ee60a737` | CC BY，作者加 noai 标签 | 4,640 / 0.2 MB / 512 | 红色小踏板车最合适的现成件；改色、去标志 |
| Simple Kei Truck / spookyghostboo `fb477a6082c5442ca060dfcdf8eae928` | CC BY | 17,232 / 7.1 MB | 可减面备选 |
| Isuzu Erga Mio bus / own.guest `050e8acd0bbc4da0902a8a874ef10fca` | CC BY | 3,434 / 1.3 MB / 2048 | 面数合适，但涂装像真实公交公司、车名是真实品牌，必须重画涂装 |
| Stylized Bush / danielpetrov `9d9ce79d3ae040619e96d5b22c7de1a6` | CC BY | 988 / 0.6 MB | 可参考做法，自己能做 |
| Japanese Street Props / alienkatgames `fc52f80909ba466c8b786bb2dada5dab` | CC BY | 3,260 / 0.4 MB / 256 | 太糙，只参考 |
| Japanese Traffic Assets / erikkinc `1a4833770ace4df6aecfdabb76e36d60` | CC BY | 29,480 / 64 MB | 自贩机和海报图案来源不明，只参考 |

不要用：
- afx_cgmotion 的 Japanese Traffic Light：API 标 CC BY，但描述另外指向一份自家授权 PDF，条款可能冲突（PDF 没读）。
- 带真实饮料 / 乐天 / 动画角色的自贩机和招牌（Red Japanese Vending Machine、Lotte gum、Komi San 等）：模型授权不含商标和角色。
- noobozkurt、PVE-visp、qanitaarif0207 等批量上传件：来源说不清（疑似 AI 生成，未核实）。
- 丰田 / 铃木 / 大发等真实车型，及标题带游戏、赛车 IP 的车。
- 各种「Japanese street / shop」整块场景：面数 5 万到 70 万、夜景霓虹风，含不明海报。

### Kenney / Quaternius
- Kenney Car Kit、City 系列：玩具比例，和「真实比例 + 二次元材质」冲突，不用。
- Quaternius Stylized Nature MegaKit https://quaternius.com/packs/stylizednaturemegakit.html ：116 件（40 树、35 花草、27 石），FBX/OBJ/glTF，免费档只有一部分；页面没提樱花。只适合灌木、草的备选。
- Quaternius Sushi Restaurant Kit：108 件，glTF；风格偏卡通，只参考。
以上两家的风格判断没有看本次预览图，**未核实**。

## 4. 自己做还是用现成
| 对象 | 决定 | 原因 |
|---|---|---|
| 樱花树 | 自己生成 | 网上没有 CC0 成品；树要共用几张花簇卡片、可控面数和枝干露出，还要统一风吹与 LOD |
| 花瓣（地面 / 飘落） | 自己画 | 形状简单，网上没有合适的 |
| 爬藤、灌木、盆栽 | 自己拼，叶形取 ambientCG | 叶形真实，卡片仍按手绘感重调 |
| 路面、标线、红色自行车道、砖、砌块墙 | 自己画，颗粒取 Poly Haven | 视频本身就是干净平涂 |
| 瓦、木板、树皮、石墙 | 网上贴图更好 | 手画难有自然差异 |
| 日式街道件（水泥电线杆、绿护栏、门架、警示柱、空调、邮筒、自贩机、货架） | 自己建模 | 多是方块 + 圆柱 + 倒角；现成件授权、品牌、面数都麻烦 |
| 房屋、店铺 | 自己建模 | 必须合用图集、碰撞、破坏数据 |
| 踏板车、自行车 | 可用现成，待用户登录下载 | 曲面多，手写代码难做好；`_tasks/city_life/rides.py` / miniw_assets 如有合适的则优先（本课题没查） |
| 远景、天空 | 自己做 | 视频是手绘感积云；Poly Haven 有 puresky 系列 CC0 可对比光色 |

## 5. 本机工具
- **没有 Blender**：PATH、卸载注册表、应用商店包、C:\Program Files\Blender Foundation、%APPDATA%、D: / E: / H: 五层以内都没有。Steam 库里也没有。
- 要装可用免安装版 https://download.blender.org/release/ ：5.2.6 windows-x64.zip 405.7 MB（2026-12-15），4.5.9 为 399.1 MB，5.3.1 为 425.3 MB。**下载要先得到用户同意**。C: 只剩 12 GB，放 H:（剩 1357 GB）。哪个是 LTS 没核实（官网下载页 403）。
- Python：C:\Users\chenyahan\AppData\Local\Python\pythoncore-3.14-64\python.exe（3.14.2），有 numpy 2.5.2、Pillow 12.2.0、opencv-headless 5.0.0、fonttools 4.67、imageio-ffmpeg（自带 ffmpeg）。没有 scipy、trimesh、pygltflib、shapely、moderngl、bpy。另有 uv 的 CPython 3.11.15。
- 需要时 PyPI 上有 3.14 的轮子：scipy 1.18.1（37.4 MB）、shapely 2.2.0（1.8）、moderngl 5.13.0（0.1）、mapbox-earcut 2.1.0（0.3），纯 Python 的 trimesh 5.2.5（0.8）。bpy 5.3.1 只支持 Python 3.13，现有两个 Python 都装不了。
- gltfpack、toktx、basisu、cwebp 都没有；Pillow / OpenCV 可写 webp。Node 在 E:\node.exe，有 npx。
- Maya / 3ds Max / Houdini / Substance 没在卸载列表里看到。E:\UE_4.26 有目录，没确认能否打开；引擎自带素材的授权不要拿来用在 Godot。
- 图像生成服务 image-gen 本次连接超时，没用上。

## 6. 署名
- 用了 CC BY 就要在游戏里能看到作者、作品名、链接、授权和「有改动」。涩谷已有出处文字的地方：`scripts/city/city_level_env.gd`（搜 OpenStreetMap / CC BY）。
- PLATEAU：搜索结果显示可用 CC BY 4.0 等开放授权、可商用、要署名；涩谷区数据集页没有单独核实。
- CC0 素材也建议记一份来源清单（名称、链接、下载日期）。

## 7. 和现有代码的衔接
- 涩谷出处文字在 `scripts/city/city_level_env.gd:356`（`cr.text = "地图数据：…"`），CC BY 署名加在这里即可。
- `_tasks/city_ext/bake_tex.py` 已有程序画的 `herring()`:72、`asphalt()`:81、`wood()`:111、`kawara()`:121、`stonewall()`:145、`shutter()`:196、`metal()`:201。其中瓦、木板两层还是纯程序画的（`tex_cc0.py` 的 LAYERS 只替换 0/1/5/10/11 层），是换成网上底料最值得的两层；但改动会影响全城，建议新街区另开图集，不直接改 `ce_surf.webp`。
- 现有叶片图集 `co_leaf.webp` 是单通道花簇 / 叶簇 / 草（预览 ours.jpg 左），已有五瓣花簇两格；樱花可先看它够不够，近景大概率要更细的花簇。
- Sketchfab 的 `https://sketchfab.com/3d-models/<uid>` 写法没有逐条点开；带作品名的完整链接只核实了 Sakura Tree 01。
