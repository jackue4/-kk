---
name: hero-skin-model
description: 主角换成资源库的蒙皮模型「阿拉灯」、AI 四种样式随机分配（魔炎 / 霸哥 / 方块小人 / 冰雪战士）（2026-11-23）：方块骨架驱动骨骼、原生跑步、精简 GLB 的脚本和源文件的坑、自检和对照开关
metadata:
  node_type: memory
  type: project
  originSessionId: d69df6a7-9f69-4167-963a-ea0b462351a7
  modified: 2026-11-23T08:34:28.688Z
---

2026-11-23 用户原话：「把玩家的模型换成 H:\游戏资源\miniw_assets\01_主角动画皮肤\阿拉灯_140161……里面用不到的动画你可以删掉，减少包体，
只替换角色模型，原来的格斗，战斗系统不要影响到」。

**Why:** 用户要的是换「画面上那个人」，招式、判定、手感一概不许动。

**How to apply（做法，别推翻）：**
- 招式全是程序摆的（`voxel_hero.gd` 十五个关节 + `fighter_rig.gd` / 空战姿势），所以**招式不播模型自带动画**：关节节点照旧建、照旧被驱动，只是不出方块；
  `scripts/hero_skin.gd` 每帧（`process_priority = 5`，在所有摆姿势的脚本之后）把模型骨骼摆到关节上（位置 = 关节位置，朝向 = 关节朝向 × 对齐）。
  模型静止是 A 字张臂，四肢每段先沿最短弧转到竖直再跟关节；成对骨骼按 +X 一侧认右（转换出来的 L / R 名字是反的）。
- **地面移动例外（同日第二轮，用户看了第一版后的原话：「玩家奔跑移动的动画有点问题，胳膊没打开，有点穿模的感觉，你用的是glb原生带的跑步动画吗」）：**
  方块人那套「手臂贴身前后摆」的程序步态套在圆身子上会穿模。现在地面上没出招时用模型自带的动画：跑动 = 全身原生跑步（100111，双臂张开，播放速度随 `_move` 0.62~1 倍）；
  站着 = 腿和髋仍是程序站姿（脚踩地），只有上半身用原生待机（100100）。**原生待机 / 走路（100101）本身是离地漂浮的**（走路是斜着身子飘），所以腿不用待机、走路那段没留。
  谁说了算是逐帧按关节认的：`VoxelHero.animate()` 末尾调 `skin.mark()` 记下各关节转角，之后这一帧有脚本再动过某一组（上半身 / 下半身）关节，或人在腾空 / 御空，
  或这一帧没人调 animate（打坐、遁光、头像假人），那一组就交回关节、原生淡出（淡出 20/s、淡入 9/s）。动画片段是自己用 `Animation.*_track_interpolate` 采样的（播放器删了），
  整副骨骼从根往下走一遍再按份额往片段上靠。`--no-native-run` / `HeroSkin.native_on = false` 关掉。
  以后用户要是想要「漂浮待机」那种原生味道，是把待机的腿也放开（`_tick_native` 里 tl 的算法）——没做，因为站着离地像没踩实。
- 关节位置 / 四肢长度换成模型自己的比例（`HeroSkin.profile()` 从静止姿势量），`fighter_rig.gd` 的 LEG / THIGH / SHANK / SHOULDER / REACH / PALM 改成从 hero 上读的实例量
  （方块人默认值不变）——这样剑握在手里、命中点特效落在拳脚上。模型整体缩放 1.12（头顶约 1.75 米）。
- 入口：`VoxelHero.new(palette, own, hat, look, skin_key)` 第五个参数；谁用皮肤由 `HeroSkin.player_key()` 定（本机主角 player.gd、别人的主角 remote_player.gd、左上角头像 player_plate.gd）。
  **`--block-hero` = 还用方块人**（对照 / 回归）。AI 道友（ally_puppet）、陪练 / 敌人（air_foe、swordsman）、主城 NPC、结婴演出里的元婴法相和围观修士**没换**（用户没要求）。
- 跟着方块网格走的几样表现各补了一份：受击闪白 / 化光（`shaders/hero_skin.gdshader`，参数同名）、觉醒描边 / PvP 锁定描边（法线磨平的影子网格 + `hero_skin_outline.gdshader`，开着才建、关了就删；
  `_mat.next_pass` 那套照旧设，自检读它不受影响）、身法残影（`Vfx._ghost_node` 对带 skin 的网格 `bake_mesh_from_current_skeleton_pose`）、陨落碎裂（SKINS 里 `cubes` 给每个关节估几块，写进 `vox_cells`）、
  神识描边（`shen_shi.gd` 见到带 skin 的网格就不用方块角方向）、眨眼（换脸贴图）、头发 / 腰饰随 `_stream` 往后飘。没有披风（`cloth == null`，`--cape` 自检要加 `--block-hero`）。
- 精简：`python _tasks/hero_skin/strip_glb.py <源 GLB> assets/hero/aladeng.glb --name aladeng --image face_100100.png=assets/hero/aladeng_face_blink.png --anims 100100,100111`
  （162 段动画只留待机 / 跑步两段且只带留用骨骼的位移 / 旋转轨道、飞毯 / 茶壶 / 书 / 手套等零缩放骨骼藏着的道具连贴图删掉、骨骼 78 → 37、去切线）：11.9 MB → 0.56 MB。资源库原件没动。
  换别的皮肤：在 `hero_skin.gd` 的 SKINS 里加一项（骨骼名、cubes、chips），先 `_tasks/hero_skin/skin_probe.gd` 看骨骼。
- 自检：`python _tasks/trailer/run_hidden.py . <日志> --resolution 1600x900 -s res://_tasks/hero_skin/skin_gallery.gd -- --out=res://_tasks/hero_skin/shots --tag=x [--fx] [--ghost]`
  （十个姿势前排皮肤、后排方块人对照；--fx 闪白 / 化光 / 两种描边，--ghost 残影 / 碎裂；`--run` 只拍地面移动：跑 / 站 / 持剑戒备着跑，正侧背三面；两档渲染都跑）。
  `anim_preview.gd` 是模型自带动画本身的连拍（不经过游戏骨架，挑动画时先看它）。游戏里的 `--duel-shot`、`--duel-shot --spark --spark-aura` 等照旧能跑。
- **用户正在玩的时候，隐藏窗口的游戏内自检不可信**（他的鼠标 / 按键会漏进来：这轮 `--duel-shot` 开头朝向就偏了、崩拳打空，`--spark-dead`、遁光那几项结果也乱了）。
  这类「只动画面不动逻辑」的改动改用无窗口对照：`Godot --headless --path . -s res://_tasks/hero_skin/native_ab.gd`（原生动画开 / 关各跑 300 帧，
  十五个关节的全局变换和 fighter_rig 的手 / 剑尖 / 脚位置必须逐帧一致、模型骨骼应不同；几秒钟，结果确定）。
- 坑：GDScript 里 `Skin` 是引擎自带类名，preload 常量不能叫这个（叫 HeroSkin）；带骨骼的网格在 0.01 缩放的节点下，描边线宽要在视空间里加；
  `warmup.gd` 的 `_spawn_hidden` 会把主角身上藏着的 MeshInstance3D 原样摆出来，别给皮肤留隐藏的带骨骼网格（所以眨眼是换贴图、描边影子用完就删）。

**部署（2026-11-23 16:50）：** `gh-pages` 快进推到 `24d4bf3`（pck 22,937,976 字节，比上一版多约 0.4 MB，约 30 秒生效，pck / html 逐字节一致），源码没提交，
改动存 `_tasks/hero_skin/hero_skin_20261123.patch`（同一份在 `_tasks/deploy_records/gh-pages_24d4bf3_from_74206f6.patch`）。
做的过程中线上从 ec90b8a 变成别的会话推的 74206f6（局域网在场），按新底重叠了一遍。包 = 线上 pck + 12 个新文件（从工作区整包导出里取：`scripts/hero_skin.`、`shaders/hero_skin`、
`assets/hero/`、`.godot/imported/aladeng`、uid_cache 合并）+ 9 个改过的脚本（小工程 `--export-pack`；其中 **vfx.gd 工作区带着没上线的 QA BUG-07 那段，部署版 = 去掉那段 + 我的一处**）。
无界面 Edge：正常开机、`--hub-shot --touch`、`--duel-shot --spark --spark-aura --touch`、`--spark-perf --touch --warm --perf-quick` 都是 0 个 SCRIPT ERROR；
带预热的那一遍里预热之后没有再现编任何着色器（描边那个在预热里就编了），觉醒描边多 5 次绘制、约 +0.1 ms；载入预热约 39 秒，和换模型前一样。
- 网页端主城实景里受光正常；只有试剑台那种大白地面上头发会偏白（没为它压亮度）。
- 我这轮跑过一次 `--net=host/mate/foe` 三开自检（副本房间的固定端口）。后来才看到 [[lan-presence]] 里记着用户当时带同事在局域网里玩——那 45 秒房间里只有我的三个实例，
  但以后有人在局域网里玩的时候别跑这个；要看别人的主角长什么样，用 `skin_gallery.gd` 或 `--lan-test`（端口隔离过的）。

**第二次部署（2026-11-23 17:30，地面移动用原生跑步 / 待机）：** `gh-pages` 快进推到 `cfe26af`（pck 22,972,216 字节，比上一版多约 30 KB，约 30 秒生效，pck / html 逐字节一致），
底是别的会话刚推的 `774bcfe`；只换三项：`scripts/hero_skin.gdc`、`scripts/voxel_hero.gdc`（小工程导）、`.godot/imported/aladeng.glb-….scn`（整包导出里取）。
无界面 Edge：正常开机、`--hub-shot --touch` 全流程 0 个 SCRIPT ERROR（打坐的盘腿姿势没被原生动画顶掉）。记录 `_tasks/deploy_records/gh-pages_cfe26af_from_774bcfe.patch`。源码没提交。

## AI 样式（同日第三轮）

用户原话（回答我上一轮问的「AI 道友和陪练要不要也换」）：「ai样式你可以用魔炎-霸哥-还有现在的方块小人，冰雪战士 伊芙琳，你随机分配一下即可」。
「冰雪战士 伊芙琳」是一个皮肤（资源库里另有一个「冰雪公主 伊芙琳_140386」，没用），所以是**四种**：魔炎 / 霸哥 / 方块小人 / 冰雪战士 伊芙琳。主角还是阿拉灯。

**How to apply：**
- 哪些算 AI：`air_foe.gd` 建的都算（AI 道友、大世界其他修士、擂台 AI 陪练、斗法台 / 试剑台的陪练和魔修）+ 联机里别人的 AI 道友木偶 `ally_puppet.gd`。
  **没换**（用户没提）：陪练木人（style 1，还是草色木人）、刀客 swordsman、主城 NPC、结婴演出的围观修士、真人玩家（remote_player 还是阿拉灯）。
- 「随机」= `HeroSkin.ai_key(名字)`：`AI_SKINS = ["moyan", "bage", "", "evelyn"]` 里按 `md5(名字 + AI_SALT)[0] % 4` 定。**按名字定而不是掷随机数**，
  因为联机时主人机器上的 AI 道友和别人机器上的木偶只同步了名字——这样两边看到的是同一个样子，联机协议一个字节没动。
  `AI_SALT = "#180"` 是挑过的（16 个其他修士名字四种各 4 个，12 个擂台陪练名字 5 / 2 / 2 / 3，AI 道友名字各四分之一上下，「魔修·厉无咎」正好是魔炎）；
  看分布：`Godot --headless --path . -s res://_tasks/hero_skin/ai_key_stats.gd`。改名单或加样式后重看一眼。
- AI 一直是御空姿势（`animate(.., false, true)`），**原生待机 / 跑步对 AI 用不上**，所以三个 AI 模型没带动画（SKINS 里也没写 anim_idle / anim_run）。
  要给主角用哪一个：strip_glb.py 加 `--anims 100100,100111` 重新精简再写上这两项。
- 开关：`--block-ai`（AI 全用方块小人，对照）、`--ai-skin=moyan|bage|evelyn|block`（全用一种，拍图 / 网页探针用）；`--block-hero` 连 AI 一起回方块。
- 省算（AI 一多就要紧）：`hero_skin.gd` 里离镜头 45 米外隔一帧、100 米外每四帧摆一次骨骼；不跟关节也不飘动的骨骼（锁骨、脖子、牛角……）没播原生动画时不每帧摆；
  描边用的磨平网格只给主角的皮肤预先算（AI 没有描边，冰雪战士一万五千个顶点别白算）；模型场景留在静态表里不重复读盘；`warmup.gd` 在「温养法器」那一步把三个模型摆一下（`HeroSkin.warm_nodes()`）。
- 着色器 `hero_skin.gdshader` 加了两样，主角的画面不变：贴图透明度不到 1 的地方按 4×4 格点抖动丢像素（冰雪战士的纱，还在不透明队列里）；`rim` 边缘光（默认 0，霸哥 0.9）。

**源文件的坑（下次再接这个资源库的皮肤先看这里，工具 `python _tasks/hero_skin/glb_info.py <GLB> [--bones] [--anim 100100]`）：**
- 一个源文件里常有**两个形态**（魔炎的 body + dui002 是变身后的大个子，冰雪战士带「2」前缀的 14 件是另一个形态），还有云、兵器；它们靠待机动画里
  把某根骨骼缩放成 0 藏着（glb_info 的「全程缩到零」会列出来）。精简脚本不带缩放轨道，所以要靠 `--keep` 只留默认形态那几件网格。
- 网格不是直接绑在骨骼上，而是绑在骨骼下面的辅助节点上（`仿射TUR_ / 仿射S_ / 仿射V_骨骼名`、`镜像补偿_骨骼名`），冰雪战士还给每件网格配了一份骨架副本（`独立蒙皮骨架_N`）。
  strip_glb.py 现在会把每个绑定点改绑回主骨架那根骨骼（新绑定矩阵 = 主骨骼静止世界矩阵的逆 × 绑定点静止世界矩阵 × 原绑定矩阵），辅助节点和副本都丢掉：
  魔炎 212 → 56 根、冰雪战士 76 → 48 根、霸哥 37 → 20 根。`--merge` 把留下的网格并成一件（冰雪战士 10 件 → 1 件 1 个表面，少 9 次绘制 + 9 次蒙皮）。
- **霸哥的贴图是一张 32×32 的纯黑图**（模型的贴图坐标是正经铺开的 = 原贴图没随资源库带来），所以他是通体黑的小人，靠 rim 勾出体积。用户要是拿到原贴图：
  放到 `assets/hero/bage_male.png` 重新导入即可，把 SKINS 里的 `rim` 去掉。
- 命令（资源库 `H:/游戏资源/miniw_assets/01_主角动画皮肤`，源文件都是 `<名字>_第三人称主体_PREFAB_body.glb`）：
  魔炎 `… assets/hero/moyan.glb --name moyan --keep face,body0,pifeng --image face_100100.png=assets/hero/moyan_face_blink.png --merge`（30.8 MB → 0.52 MB）；
  霸哥 `… assets/hero/bage.glb --name bage --keep body0`（15.3 MB → 62 KB）；
  冰雪战士 `… assets/hero/evelyn.glb --name evelyn --keep touming,toufa,cibang,pifu,buliao,shuijing,jinshu,mao,face1,face2 --merge`（33.3 MB → 1.5 MB；
  贴图 1024 在 `evelyn_bingxuegongzhu_2_D.png.import` 里 `process/size_limit=512`）。三个加起来进包约 0.95 MB。
- 比例差别大（霸哥大腿只有 9 厘米）：缩放按「头顶和方块人差不多高」定的（魔炎 0.97 / 霸哥 1.22 / 冰雪战士 1.06）。冰雪战士的辫子静止时垂到脚底以下，sway 第四项给了往后抬的量。

**验证（原生，隐藏窗口，都是单机、不进局域网房间）：** `--raid-shot --raid-ally`（两位 AI 道友，前四段共击杀 13 只，和换样式前一个量级）、`--duel-shot --spark`（陪练·青禾 = 霸哥、魔修·厉无咎 = 魔炎，全套空战项目跑完）、
`--hub-shot --arena-duel`（五场 AI 陪练）、`--raid-shot --raid-ai`：stderr 全是 0 字节。定妆 `skin_gallery.gd -- --skin=moyan|bage|evelyn [--fx] [--ghost]`、四种排一排 `ai_lineup.gd`（图在 `_tasks/hero_skin/shots/ai_*`）。
AI 的判定不读关节（air_foe 只有三处 `rig.hand_pos()` 给闪光特效定位），所以没另做逐帧对照。
改了 hero_skin.gd 摆骨骼的写法后，主角有没有受影响用 `Godot --headless --path . -s res://_tasks/hero_skin/sync_regress.gd -- --old=<旧版脚本的文本文件>` 验：
新旧两版同时跑 330 帧 × 37 根骨骼，姿势逐帧一致（比旋转要按四元数分量比，`angle_to` 在两个相同旋转上会给出约 0.001 弧度的假差值）。
`--duel-shot --spark` 这套自检本身每次结果都有出入（同一天用 `--block-ai` 再跑一遍，「蓄力重击破防」「三轮追击」几条和换样式那遍各有不同），别拿单条结果当回归依据。
`_tasks/hero_skin/spawn_cost.gd`：建一个角色的脚本开销，方块小人 12~14 ms、皮肤 2~4 ms；每帧摆一次骨骼 魔炎 70 / 霸哥 35 / 冰雪战士 85 / 阿拉灯 43 微秒（桌面原生，飘动的骨骼最贵）。

**部署（2026-11-23 20:25，AI 样式）：** `gh-pages` 快进推到 `7257561`（pck 23,947,836 字节，比上一版多 0.96 MB，几秒内生效，pck / html 逐字节一致），底是 `03f2aa8`，源码没提交。
包 = 线上 pck + 16 个新项（三个模型的 .scn / .ctex 和 .import，从工作区整包导出里按前缀取）+ 4 个脚本（air_foe / ally_puppet / hero_skin / warmup，改之前的版本先核对过和线上 md5 一致）+ 着色器 + uid 表合并。
无界面 Edge（调试端口 9411，launch.json 的 `xian-web-aiskin` 8851，目录 `C:/Users/chenyahan/xian_web_ai_skin_final`，用完已停）：正常开机、`--hub-shot --touch`、`--raid-shot --raid-ally --touch`、
`--qa-arena --touch --ai-skin=evelyn`（两遍）都是 0 个 SCRIPT ERROR；冰雪战士在 WebGL 里显示正常（纱的抖动、冰冠）。
擂台 AI 入场那一下的长帧是原来就有的：同一个包 `--block-ai` 那遍匹配段 505 ms、入场段有一帧 6990 ms、开机后现编 18 个着色器程序；冰雪战士两遍是 590 / 362 ms、539 / 378 ms、12 个；对决段三遍都没有超过 100 ms 的帧。
记录 `_tasks/deploy_records/gh-pages_7257561_from_03f2aa8.patch`（= `_tasks/hero_skin/ai_skins_20261123.patch`）。**局域网 PC 包（第 3 版）没换**：联机协议没变，新旧混着连只是 AI 道友在旧版机器上还是方块小人。

相关：[[miniw-creature-assets]]、[[xiuxian-godot-workflow]]、[[web-mobile-deploy]]、[[pvp-lock-outline]]、[[shenshi-scan]]
