# 金刚佛掌 · 第二版画面（2026-11-30 晚，工作者 v2）

依据：DESIGN.md「第二版」（用户打回第一版：看不出开了传承、特效看不清、飞掌没压迫、招式没创意）。机制 / 数值 / PvP 规则一律不动，只换画面；
手法先沉淀进 `_tasks/vfx/传承特效手册.md`（第一阶段交付物），再照着做。

## 新文件
- `scripts/inherit/fozhang/fz_fx.gd` 公共画面（静态）：配色 PAL / PAL_AW（深青铜 + 暖金 / 赤金）、方块件网格（巨掌 / 金刚拳 / 念珠 / 臂铠一节）、
  `half_mat`（**直接用化龙的 dragon_half + dragon_half_outline**，只换 uniform 配色，不新写着色器）、`fx_mat`（新着色器 fozhang_fx 的五种 mode）、
  `palm_node / palm_place / palm_fade / palm_pulse`、`push_basis / down_basis`、`tear`（air_tear 换墨青铜 + 金）、`air_wall`、`dust_wave`、`ground_print`、`crater_fx`、`facing_of`、`warm_nodes`。
- `scripts/inherit/fozhang/fz_body.gd` 常驻外形（挂在 VoxelHero 下，名 FzBody；本机 kit 和联机 fozhang_look 共用）：
  双前臂青铜护臂（两道发光金箍 + 肘后护鳍）、双手金刚拳套（四颗发光金指节 + 腕箍 + 手背金甲）、PART_K 1.5；
  16 颗（手机 12）念珠斜着绕胸口转（MultiMesh 一次画），模式 orbit / to(掌心) / shield / hide / burst；
  步步生莲（MultiMesh 10 朵、1.1 秒淡、走 / 跑 / 贴地飞每步一朵）+ 站定时脚下莲台光；拳头上一圈小火光（公告板）；额间朱砂卍；
  青铜描边（VoxelHero.set_outline 0.55，觉醒描边在时让开）。觉醒 set_aw：臂铠赤金、念珠火色、莲花赤金。
- `scripts/inherit/fozhang/fz_palm.gd` E 大手印：蓄力时人右侧撑开一只 3 → 4.8 米的金刚巨掌（掌后一圈圈立着的波动），推出时长到 5 / 7 米竖着平推 22 米：
  前锋每 3.2 米一道空气墙（ring_warp + 墨青铜气浪弧 + 两侧风压针）、四角四道风压线、每 4.5 米一圈 space_ring、两侧尘浪、本机沿路 trench、屏幕扭曲跟着前锋；
  第一个被打中的人贴在掌上推 0.22 秒再炸开（掌印 + 立着的大波动 + 冲击 + 针 + 碎块 + 地上掌印 + 掌形坑；蓄满再裂空间），剩下的路程只剩余波（判定照旧扫到底）。
- `scripts/inherit/fozhang/fz_arm.gd` Z 金刚擒拿手：人右上方 3 米开外撕开一道空间裂口（跟着人走），一条臂铠一节节连成、节间念珠当关节的巨臂伸向目标
  （手比人先到：reach = 判定时刻的一半），抓中换金刚拳从头顶揪住人、砸地时跟着往下掼、再缩回裂口；抓空捏拳后整条碎成念珠掉下去。
- `scripts/inherit/fozhang/fz_mandorla.gd` Q 明王火光：身后半步一圈上头收尖的火焰光背（比人高一倍，人正好站在火环里）+ 脚下梵文曼荼罗；
  反震 = 光背一涨 + 往来犯者一记短推掌 + 立着的空间波动；到时间 = 收成一道火环贴地往外扫 5 米。
- `scripts/inherit/fozhang/fz_faxiang.gd` R 金刚法相：rulai.glb（红火金刚）青铜近乎实心 + 墨边 + 假方向光（有体积）+ 淡经文，10.5 米，
  站在人左前方（AHEAD 2 / SIDE 6.2）；以人为心 30 米曼荼罗 1.2 秒铺开、法相从地里升起 0.9 秒（地裂 / 两圈石环 / 尘浪 / 平躺 + 立着的波动）；
  念珠化作脖子上的 12 颗大珠项链；strike() 抡臂（130040 压到 0.34~0.55 秒）；`m1_palm`（3 米掌从法相的手拍到目标）/ `sky_palm`（5~9 米掌斜着拍下 + 大掌印 + 坑）；dismiss 从脚往头烧成金光。
- `shaders/fozhang_fx.gdshader` 一个着色器五种 mode：0 莲花 · 1 曼荼罗（铺开 reveal）· 2 火光（火光背 / 拳头佛光 / 火环）· 3 纯色压暗 · 4 空间裂口。不读屏幕、噪声查 cine_noise.png、MultiMesh 用实例色。
- `_tasks/vfx/传承特效手册.md` 第一阶段交付物（化龙 / 苍鸿的手法 + 接口 + 手机代价 + 第二版的教训）。

## 改了的
- `scripts/inherit/fozhang/kit_fozhang.gd`：接上面这些（on_fruit_begin 挂 FzBody、_e_begin 蓄力巨掌、_fire_palm/_palm_launch 推出、_palms_tick 第一个命中 pin、
  Z 的 _arm_begin/_tear_pos、Q 建火光背 + 念珠护身圈、R 建金刚法相、M1 / 天降掌 / 镇地改用法相的掌、千手（赤金火光背 + 一圈金刚手）、remote_fx 全换、warm_nodes 交出新材质）；
  法相中的镜头：往后上拉 + 视线往左偏 + 拉的路上有墙就停（cine_k 仍 ≤ 0.6）；镇地后法相等掌落地 0.24 秒再碎（机制当场收）。
  新号 `FX_ARM = 146`（号段内，不加 @rpc）；FX_STANCE 的 dir 改传朝向（远端火光背按它摆）。
- `scripts/inherit/fozhang/fozhang_look.gd`：attach_half 挂 FzBody、set_form 用 FzFaxiang（不再复制对面的皮肤）、念珠跟着收 / 回。
- `scripts/inherit/fozhang/rulai_palm.gd`（如来神掌）：落掌前 1 秒加压迫 —— 以落点为心 46 米的压暗罩子（只压天空 / 远景，近处的人和法相不暗）、掌影越压越大越深、
  往里收的空间波动越来越密（0.3 → 0.1 秒一拍）、屏幕扭曲 0.006 → 0.03；落掌那一下全场一圈空间波动（平躺 45 米 + 立着 26 米 + 再一拍 32 米 + 桌面档空间裂缝）。
- `shaders/rulai_faxiang.gdshader`：加 `ink / ink_col`（墨边，实心）、`sutra`（往上流的经文）、`shade_k`（假方向光）三个参数，缺省 0 = 如来神掌原样。
- `scripts/inherit/fozhang/fz_walk.gd`：fz_r 的「姿势差」（第一版法相抄主角骨骼）改量「升起后脖子离地 5~9 米、离人 < 7.5 米」；fz_z 加一张 `fz_z_reach`；新走查 `fz_net`（远端 19 种画面 + 木偶外形 / 法相，3 秒后节点清零）。
- `scripts/tsb_show.gd`：FRUIT_TAGS 加 `fz_net`（一处）。
- 老的 `faxiang.gd` 不再用（kit 里还 preload 着、没调）；kit 里第一版的 `_palm_fly / _m1_fx / _sky_fx / _arm_fx` 只剩预热和如来神掌的兜底在用。

## 自检（全部隐藏窗口，同一时间一个）
- check_load：bad=0。
- 手机档（844×390、gl_compatibility、--touch）：`fz_e,fz_z,fz_q,fz_r,fz_combo,fz_aw,fz_net` **23 行全 PASS、stderr 0 个 SCRIPT ERROR**（只有兼容渲染器原有的几条 WARNING）。
- 桌面档（1280×720、--touch）：同一套（不含 fz_net）全 PASS、0 报错。
- 化龙回归（手机档）`fruit,fe,fz,fq,fawk,fend`：fruit / fawk / fend PASS，fe 2.37 / fz 2.05 / fq 1.58×3 单位，0 报错。
- 工作者 B 的 `rulai_check.gd`（试剑台）：RESULT PASS（13 项）。
- 沙海（--tsb-level=desert）：fz_e / fz_z ①②④⑥ / fz_q ②③ / fz_r 全套 PASS；fz_z ③⑤、fz_q ① FAIL —— 是走查在新图里 `_park` 给主角 3 秒无敌（tsb_show 的老规矩），
  那几条是直接调 receive_attack 量受击的，被无敌挡掉了（-1）；试剑台里同样的断言 PASS。不是这次改坏的。

## 总览图（_shots/preview/）
- 每招：`fz2_<招>_phone.jpg`（手机档）/ `fz2_<招>_desk.jpg`（桌面档）/ `fz2_<招>_desert.jpg`（沙海，e / z / q / r），招 = look / e / z / q / r / aw / fin，另有 `fz2_net_phone.jpg`。
- 对照：`fz2_cmp_look_phone.jpg`（化龙 vs 佛掌 常驻外形）、`fz2_cmp_e_phone.jpg`（苍鸿光刀 / 血刃 / 佛掌 E 点按 / 蓄满 / 化龙龙息）、`fz2_cmp_zq_phone.jpg`（化龙龙爪 / 摆尾 vs 佛掌 Z / Q）。

## 迭代里改掉的（截图看出来的）
1. 巨掌 / 拳的 `pulse` 一直停在 1 → 整只发柠檬黄：pulse 改成自己退掉（palm_pulse 带时长），出手 0.45、蓄满 0.9；暖金往橙偏、glow_k 3.6 → 3.0。
2. 蓄力时 7 米的巨掌撑在人身后 → 挡住整个画面：改成撑在人右侧（3 → 4.8 米），推出那 0.12 秒里才长到 5 / 7 米。
3. 金刚臂的裂口留在原地 → 人一扑，裂口跑到镜头后面、胳膊从镜头上横穿；挪到人身后上方 → 正好在镜头和人之间，一块黑糊满屏；挪到人右肩 → 胳膊顺着镜头往前伸只剩断面。
   最后：裂口跟着人走、放在人右上方 3 米开外，胳膊斜着横穿画面。
4. 金刚臂一长串念珠当骨 → 镜头里像金色钻头：改成臂铠一节节连成、念珠只做关节，臂铠一节只留一道金箍（两头都亮时像一串金条）。
5. 法相站在人身后 → 离镜头四五米、半个屏幕一片琥珀色；拿 `-hero.global_basis.z` 当朝向时前后还反了（VoxelHero 外面那层 visual 才只管偏航）：
   改成站在人左前方 6 米、朝向一律走 `FzFx.facing_of`（往上找 visual）；材质改近乎实心 + 墨边 + 假方向光；镜头拉的路上加了避墙。
6. 如来神掌的压暗罩子 70 米 / 0.34 → 实测天空只暗了 14%：改 46 米 / 0.62（量：天空亮度 161 → 明显变暗再回来）。
7. 曼荼罗的梵文一圈太密太黄：字块减半、法相那张 30 米的透明度 0.55 → 0.18。

## 还不够的（老实说）
- **Z 的胳膊**还是有点「金色蜈蚣 / 钻头」味，握拳那一下拳头不够显眼（揪在人头顶、被人和伤害数字挡）；伸出去的那一刻只有约 0.1 秒（机制是瞬身扑过去，没改），手机上就是一闪。
- **法相**从身后看主要是背和肩甲，头常被画面上沿切掉；试剑台这个走查点左边有一大块白色斜板，镜头一往左看就被它挡一半（场地问题，换开阔地好很多，沙海那组干净得多）。
- **E 在沙海**：巨掌的金铜色和沙地同一个色相，主要靠墨边和墨色气浪弧分开，比白地上弱。
- 千手佛光的火光背很大、正好在镜头和人之间（人站在火环里），连拍里有点糊。
- 金钟罩（觉醒 Q）没重做，还是第一版的半透青铜钟（加了念珠护身圈）。
- 法相时间到自己收的时候只碎成金光，没有镇地那一掌（时间到在第一版里不判伤害：只画一掌会让对面以为挨了打，所以没加）。
- 帧耗时没量（机器上同时开着用户的两个游戏窗口）；网页发布版没跑探针（按要求不部署、不开网页）。新东西的节点数：常驻外形 = 4 件臂铠 + 朱砂 + 念珠 MultiMesh + 莲花 MultiMesh + 莲台 + 两张拳光；
  E 一只掌（3 次绘制）+ 4 条风压线 + 一路上的波动片（同时在场 ≤ 4~5 张）；Z 一个 MultiMesh 的臂铠 + 一个念珠 + 掌 / 拳 + 裂口。
- PvP 数值：完全没动（fz_* 断言同第一版）。E 的射程仍是 22 米（设计第二版写了 24，按「机制不改」没动）。
