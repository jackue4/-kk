# 外部资料调研：异环 / 无限大 / GTA 城市做法、道路尺寸、高度数据、动漫玻璃材质

日期 2026-12-17。只读调研，没下载文件，没碰工程。只要不是官方原文，就注明「二手」或「未核实」。

---

## 1. 《异环 NTE》《无限大 Ananta》的城市做法

### 异环（Hotta / 完美，UE5）
- **城市是按功能分区搭的，不是按风景搭的**：分商业、住宅、医院、学校、警局、娱乐等区，玩家看外观就知道能做什么（银行存钱、4S 店买车、电玩店玩）。原则是「玩家可以不做，但内容必须有」。路灯几点开、广告牌什么时候闪、NPC 怎么动，都要合常识，否则城市就显假。出处 腾讯新闻 https://news.qq.com/rain/a/20260423A02YQC00
- **高楼挡视线**：同一篇提到，高楼会挡住远处目标，于是「远处有东西吸引玩家过去」的设计做法要跟着改。对我们的意义：地标必须高出整体天际线，或者放在开阔的视线走廊尽头。（结论是从原文推出来的）
- **执行制作人访谈**：要「似曾相识的建筑」和日常场景；海报、广播这类零散元素让城市「活着」；不用视觉引导点牵着玩家走，而是让玩家从一个街区逛到另一个街区。高速移动会放大加载、渲染和稳定性的压力。出处 TapTap https://www.taptap.cn/moment/796031989042906018
- **城市层级**：有主干道、小巷、商圈、地铁、游乐场、居民区，有完整的昼夜和天气。雨夜做法：霓虹打在湿路面上、溅起水花。差评点是很多楼只是「壳子」，镜面是低成本的伪反射。出处 B 站测评，二手 https://www.bilibili.com/read/cv48095176 、https://www.bilibili.com/read/cv49208809
- **扩城节奏**：2025-07 封测加了两个区，可玩面积约为原来的 1.5 倍（粉丝 wiki，二手 https://thegameswiki.com/nte/wiki/hethereau ）。2.0 版一次开 4 个新区（Halfport、Wavecho、Deepbay Harbor、Harborfront Industrial Park，名字看是港口和工业园类），官方说「规模和密度都超过以往」。游乐园（过山车、烟花）是固定的玩法点。出处 PocketGamer 访谈 https://www.pocketgamer.com/neverness-to-everness/tga-2026-interview/
- **全城导航地标**：Hethereau Skytower 在 Miguel 区，是全城最高的地标，「从城市各处可见、用作导航参照」（粉丝 wiki，二手，同上链接）。
- **技术**：UE5 世界分区（World Partition）做无缝大世界，PCG 程序化生成路网、建筑和植被，Mass 管 NPC 和车辆，Lumen 做全局光照。城市风格来自《幻塔》的镜都。出处 UE 官方开发者访谈，WebFetch 返回 403，以下内容取自搜索摘要 https://www.unrealengine.com/developer-interviews/crafting-the-urban-open-world-of-nte-neverness-to-everness-with-ue5-across-pc-playstation-5-and-mobile?lang=zh-CN
- **没找到**：官方的面积（km²）、街宽、街区尺寸、广告屏做法。（未核实）

### 无限大 Ananta（网易 Naked Rain）
- **两座城**：新启市（Nova City，偏娱乐，参考东亚城市）和重霄（Chongxiao，偏科技和旅游，面积明显大于新启市，参考上海、杭州；湖边地形取自西湖，有类似东方明珠的塔）。做法是「参考可识别的地标，不 1:1 复刻」。出处 TechRadar https://www.techradar.com/gaming/ananta-developer-interview 、Digital Citizen https://www.digitalcitizen.life/ananta-will-launch-with-two-huge-open-world-cities-and-dozens-of-hours-of-story-content/ 、Automaton 日文访谈 https://automaton-media.com/devlog/interview/20260914-467215/
- **新启市规模**：「约等于曼哈顿」，日式街区参考秋叶原（粉丝 wiki，二手，未核实）https://thegameswiki.com/ananta/wiki/nova-city/history/cd68ea72-73a8-45d6-bc8f-b55d4fff2d58
- **垂直层次**：建筑分「地面层、中间层、屋顶」三层可去；从繁华商业区到暗巷都有覆盖；有地铁和公交。出处 Player.One https://www.player.one/ananta-wants-make-its-anime-city-feel-actually-alive-can-it-deliver-gta-level-freedom-163918
- **画风**：明确走赛璐璐，比 GTA 更风格化；目标是「现代亚洲都市生活的精髓」。出处 TechRadar，同上
- **没找到**：广告屏、街宽相关的官方说法。

### 能借给涩谷关卡的几条
1. 分区按功能和氛围来分，每个区给一种可辨识的「主题」：商圈、居民区、港口工业、游乐园、工地、海滩。
2. 设一座全城可见的最高地标（类似 Skytower），每个区再各配一个次级地标。
3. 地面、中层、屋顶三层都要能去；我们能飞，屋顶和中层更要有内容。
4. 楼可以是壳子（异环也是），但临街一层的店面和招牌必须能看出「这是什么店」。

---

## 2. GTA V 洛圣都的布局原则

- **压缩比例**：整个世界约 49 平方英里（约 127 km²），约等于洛杉矶县的 1/80（The New Yorker，转引自维基）。有媒体给的是「约为 LA 市 1305 km² 的 1/10」（Beebom，二手）。Houser 的说法是：把城市的精髓装进小得多、能舒服穿行的范围里。出处 https://en.wikipedia.org/wiki/Development_of_Grand_Theft_Auto_V （引 The Guardian、Edge）
- **不受现实约束**：Garbut 说 LA 只是起点，「not dictated by reality」。另一句原话：做的是大众印象里的城市感觉，不是真实的城市。出处 DualShockers https://www.dualshockers.com/grand-theft-auto-vs-art-director-on-creating-los-santos-id-never-want-to-rebuild-a-city/ 、Gamingbolt https://gamingbolt.com/grand-theft-auto-vs-art-director-i-want-to-create-new-cities-not-recreate-existing-ones
- **不留空地**：不要大片空旷区；乡村也压缩成细节密的可玩区；2014 年重制版加了植被，用来「打碎生硬的边缘」（Garbut / IGN，转引自维基）。
- **调研量**：约 25 万张照片，用 Street View 做路网（BuzzFeed、Develop，转引自维基）。
- **地标位置照搬，相对距离压缩**：New Yorker 的说法是地标准确、位置挪过（「landmarks are exact but placement is screwy」）。出处 https://www.allnightmenu.la/stories/idling-in-los-santos
- **主题点怎么嵌进城市**：
  - Del Perro Pier 基本照搬圣莫尼卡码头：栈桥上有餐馆、商店、停车场，中段是游乐园 Pleasure Pier（摩天轮、过山车）。Vespucci Beach 参考威尼斯海滩，有健身区、自行车道、滑板公园。出处 https://gta.fandom.com/wiki/File:DelPerroPier-GTAV-EntranceSign.png 、https://www.highsnobiety.com/p/grand-theft-auto-5-locations （二手）
  - 布局套路：海滩和码头放在城市西缘，正好是高速的端点；Del Perro Freeway（I-2）西端就接在 Del Perro 的海岸公路上。玩家开高速一路冲到海边的地标。出处 https://www.grandtheftwiki.com/Del_Perro_Freeway
- **高速和立交层次**：I-1、2、4、5 加 Route 20 组成环加放射的网。I-4 起点是和 I-5 上层的半定向 T 型立交，终点是双层（two-stack）半定向 T 型立交；I-5 经 Miriam Turner 高架通到港口。也就是说，港口、工业区和市中心之间靠高架串起来，立交有两到三层。出处 https://gta.wiki/w/Numbered_Highways_in_GTA_V 、https://www.grandtheftwiki.com/Elysian_Fields_Freeway （粉丝 wiki）
- **通用框架**：Kevin Lynch《城市意象》的五要素是路径、边界、区域、节点、地标。地标放在节点旁边，彼此加强辨识度；有时为了好认，可以牺牲一些写实。出处 https://gamedeveloper.com/design/realism-and-legibility-in-open-world-level-design 。有一项玩家研究发现，开放世界里最有效的是地标和边界，路名基本没用。出处 https://cs.wellesley.edu/~pmwh/mvmap/papers/open_world_elements/open_world_elements.html
- **街宽趋势**：有报道称 GTA VI 的路比 V 更窄、更接近真实比例，配合更密的车流（俄语游戏站，二手，未核实）https://en.gamegpu.com/news/igry/v-grand-theft-auto-6-poyavyatsya-znachitelno-bolee-uzkie-dorogi-po-sravneniyu-s-proshloj-chastyu 。可以反推 GTA V 的路比现实宽，但没有官方数字。

---

## 3. 日本道路构造令的尺寸，以及游戏里该放大多少

### 法定值
出处：札幌市道路构造条例，条文照抄国家的道路构造令，但**条号比国家版前移一条**。https://www5.city.sapporo.jp/ncms/reiki/d1w_reiki_nonframe/H424901010070/H424901010070_j.html 。国家原文在 e-Gov https://laws.e-gov.go.jp/law/345CO0000000320 ，本次没抓到正文。

| 项 | 数值 | 说明 |
|---|---|---|
| 车道宽，第 4 种 1 级（都市大干道） | 3.25 m（需要时可 +0.25） | 小型道路 2.75 |
| 车道宽，第 4 种 2、3 级 | 3.0 m | |
| 中央分隔带，第 4 种 | 1.0 m | 第 3 种 2～4 级为 1.75 m；侧带 0.25 m |
| 路肩，第 4 种 | 左 0.5 m，右 ≥0.5 m | |
| 人行道 | 行人多 ≥3.5 m，其他 ≥2.0 m | 宽度不足 10 m 的第 4 种 4 级道路可降到 1.5 m |
| 自行车和行人共用道 | 行人多 ≥4 m，其他 ≥3 m | |
| 人行道上有设施时加宽 | 行道树 +1.5，长椅 +1.0，带棚长椅 +2.0，天桥 +3.0 | |
| 都市高速（首都高、阪神高速） | 车道多为 3.25 m | 车讯网 https://kuruma-news.jp/post/369484/2 ；名古屋高速为第 2 种 2 级，3.25 m https://www.nagoya-expressway.or.jp/kosya/pdf/50th_09.pdf |
| 首都高 1 号羽田线桥梁实例 | 全宽 17.0 m 和 16.5 m（3.25 × 4 车道） | 国交省 https://www.mlit.go.jp/common/001044539.pdf |
| 净空（建筑限界）4.5 m | 常识值 | 本次未核实 |

### 游戏里该放大多少（业界没有统一说法，全部标未核实）
- Test Drive Unlimited 有玩家称路宽是现实的 1.25～1.5 倍（论坛个例，未核实）https://steamcommunity.com/app/1249970/discussions/0/4343239039734790490
- Roblox 开发者论坛的经验值是「每条车道约为车宽的 1.5 倍」（未核实）https://devforum.roblox.com/t/question-about-road-sizes/490325
- Forza Horizon 6 的东京被评「接近真实比例，但宽到能多车并行高速通过」。出处 https://www.thedrive.com/news/forza-horizon-6s-take-on-tokyo-looks-beautiful-but-barren.md
- Insomniac 蜘蛛侠（GDC 2019「It's Still Just Level Design」）讲过尺度怎么换算，但抓不到正文。https://gdcvault.com/play/1025886/Level-Design-Workshop-Building-New

### 推荐给项目的街道规范草案
按法定值乘 1.3～1.5（我的推算，需要人工确认）。我们有高速飞行和第三人称镜头，取上限更稳。

| 等级 | 现实组成 | 现实全宽 | 游戏建议 |
|---|---|---|---|
| A 主干道（双向 6 车道，带行道树） | 6×3.25 + 中央带 1 + 路肩 2×0.5 + 人行道 2×(3.5+1.5) | 约 31.5 m | 40～45 m |
| B 次干道（双向 4 车道） | 4×3.0 + 1 + 1 + 2×3.5 | 约 21 m | 28～30 m |
| C 商业街 / 支路（2 车道） | 2×3.0 + 1 + 2×2.0 | 约 11 m | 15～16 m |
| D 步行街 / 巷 | | 4～6 m | 至少 8 m，防镜头穿墙 |
| E 高架（4 车道） | 实例 16.5～17 m | | 22～24 m；桥下净空 ≥6 m，按 4.5 × 1.3 推算 |

---

## 4. 不局限东京：适合「海滨 + 高楼群 + 立交 + 游乐园」组合的地段

- **横滨港未来**：Cosmo World 的时钟摩天轮 Cosmo Clock 21 高 112.5 m、直径 100 m、60 个吊舱，在海边，能望见东京湾和彩虹桥。出处 https://iko-yo.net/facilities/196/attractions/15100 。Landmark Tower 296 m（常识，本次未核实）。首都高高架就贴着港区走（未核实）。**一张图里就有海港、超高层、游乐园、高架，跟需求最贴。**
- **台场 / 东京湾岸**：彩虹桥是双层吊桥，上层首都高，下层是一般道路、百合海鸥线和步道，全长 798 m，1993 年通车。出处 https://www.gltjp.com/ja/directory/item/10573/ 、https://jafmate.jp/essay/road_trivia_20231003.html 。芝浦一侧的环形匝道本次未核实。Palette Town 大摩天轮已于 2022-08-31 停业，参考时别当成现状。出处 https://www.bcnretail.com/market/detail/20220831_293791.html 。台场有人工海滩。（未核实）
- **神户 Harborland / Meriken Park**：货运站旧址再开发，有 Mosaic 大摩天轮和 Port Tower（2021 年停业后已翻新）；神户市景观计划把「港 + 背后的六甲山 + 天际线」定为要保护的眺望景观。出处 https://www.city.kobe.lg.jp/documents/12104/gd_3syou.pdf 、https://tabi-mag.jp/hg0159/ 。阪神高速的高架就在港边。（未核实）
- **大阪湾岸**：天保山摩天轮、USJ、阪神高速湾岸线（本次未核实）。
- **建议**：走「虚构拼接」，正好对应 GTA 的「LA 只是起点」。保留涩谷十字路口和 109 作内陆核心；东侧（或南侧）拼一块横滨港未来 / 台场式的海湾，放摩天轮游乐园、沙滩排球、港口工地，用一条双层跨海大桥（参考彩虹桥）加环形匝道接首都高式的高架环线。Lynch 五要素里的「边界」由海岸线和高架来充当。

### 高度和城市数据源及许可

| 数据 | 精度 | 许可 / 署名 | 出处 |
|---|---|---|---|
| 国土地理院 基盘地图情报 数值标高模型（DEM） | 5 m（0.2 秒格网），另有 10 m | 公共数据利用规约 PDL1.0。必须写「出典：国土地理院」；加工过的要注明已加工，不得写成像是国土地理院自己做的。测绘成果复制是否要按测量法申请，未核实，商用前要确认 | https://www.gsi.go.jp/kikakuchousei/kikakuchousei40182.html 、https://www.gsi.go.jp/kiban/faq.html |
| PLATEAU 3D 都市模型（含建筑高度和轮廓，比 DEM 更有用） | LOD1～2 | 与 CC BY 4.0 兼容，也可按 ODC-BY / ODbL 使用；部分内容受测量法限制。CC BY 4.0 不允许给衍生作品加技术保护措施，打包进游戏前要核实 | https://www.mlit.go.jp/plateau/site-policy/ 、https://www.mlit.go.jp/plateau/start-guide/ 、https://wiki.openstreetmap.org/wiki/JA:MLIT_PLATEAU |
| Copernicus DEM GLO-30 | 30 m | 免费许可。原样分发时署名「© DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved」；加工过的前面加「produced using Copernicus WorldDEM-30」。是否可商用，需对照 ESA 许可附件，未核实 | https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM |
| SRTM 1″（约 30 m） | 30 m | USGS 版标为美国政府公有领域；NASA LP DAAC 版为「无限制共享」，补洞用的 ASTER / GMTED 另有条款 | https://doi.org/10.5066/F7PR7TFT 、https://www.usgs.gov/centers/eros/science/usgs-eros-archive-digital-elevation-shuttle-radar-topography-mission-srtm |
| OpenStreetMap（路网和建筑轮廓） | 矢量 | ODbL。必须写「© OpenStreetMap contributors」并说明数据按 ODbL 提供。游戏画面这类「Produced Work」可以用任意条款发布，但有人索取时要提供数据和衍生数据库；如果能从游戏里还原出大部分 OSM 数据，就算衍生数据库，要按 ODbL 共享。2019 年版指南说游戏可以在启动画面署名（未核实现行版） | https://www.openstreetmap.org/copyright 、https://osmfoundation.org/wiki/Community_Guidelines/Produced_Work_-_Guideline |

- 城市区域基本是平地，DEM 主要用来做港湾外缘的山（比如神户背后的六甲山）和海岸线。路网和楼高拿 OSM / PLATEAU 当参考就够，然后手工重画、风格化；不直接导入，可以少担许可责任。（建议，需人工确认）

---

## 5. 动漫风城市的材质做法（不用反射）

- **玻璃幕墙不用反射**：
  1. 天光渐变：按世界坐标 y 或视线方向的 y 采样一条预设的天空渐变（地平线偏暖，天顶偏蓝），再叠一条斜向的高光带。这是动漫背景的惯用画法：玻璃「映」的是画好的天空，不是真实环境。业界没有专文，这条是通用做法，未核实。
  2. 窗格划分：用 UV 或世界坐标的 fract 做窗框遮罩，每块窗格按哈希值随机明暗；夜里按哈希阈值随机点亮，作为自发光窗。itch 上有个城市短片的拆解，用亮自发光小块加疏密分布做「城市光点」。出处 https://itch.io/devlog/950650/breakdown-23.amp
  3. 假室内（interior mapping）：Joost van Dongen 2008 年论文提出，在 shader 里对虚拟的墙、地板、天花板做射线求交，不加几何体。2018 年 Insomniac 的蜘蛛侠让它流行起来。出处 https://www.gamedeveloper.com/programming/interior-mapping-rendering-real-rooms-without-geometry 、https://joostdevblog.blogspot.com/2018/09/interior-mapping-real-rooms-without.html 。Godot 4 现成实现有 Rytelier 的无 cubemap 版（MIT，用房间图集）https://godotengine.org/asset-library/asset/1564 ，godotshaders 上也有几版 https://godotshaders.com/shader/fake-3d-interior-projection-shader-fixed-tuned/ 。手机网页上建议只给近景低层店面用，或者只做「1 张图集 + 视差」的简化版，远景用纯自发光窗格。
  4. Blender 的「For Anime Simple Glass」（CC0）思路：玻璃第一层直接用自发光，不算真实镜面，第二层是漫反射响应。出处 https://www.blendswap.com/blend/29528
- **异环自己也用低成本伪反射**（玩家测评，二手）。和项目「不要反射」的规矩（见 memory：xiuxian-no-ground-reflection）不冲突：我们用渐变假天光，不做倒影。
- **广告屏轮播游戏画面（手机网页）**：Godot 4 的视频只支持 Ogg Theora，官方文档提示网页端解码开销比桌面大。有用户报告网页导出的 OGV 启动画面卡顿。出处 https://docs.godotengine.org/en/4.4/tutorials/animation/playing_videos.html 、https://forum.godotengine.org/t/splash-screen-ogv-video-stutters-when-played-in-web-export/130864 。建议不用视频，也不用实时 SubViewport；改用预先截好的游戏画面图集，每屏 4～8 张、低分辨率、ETC2/ASTC 压缩，shader 里按时间切帧，加扫描线、像素格和切换擦除效果，所有屏共用一张图集。这是我的建议，未实测。
- **异环的广告牌会按时间开始闪烁**，属于「合常识」那一类细节。出处 腾讯新闻，同上

---

## 抓取失败的来源
UE 官方 NTE 访谈（403）、gamedev.net 转载（403）、e-Gov 道路构造令正文、国交省 kouzourei PDF（二进制）、gcores、B 站专栏 cv48956333（超时）、GTA VI 窄路原报道（403）。相关结论只用了搜索摘要或换了替代来源，上文已逐条注明。
