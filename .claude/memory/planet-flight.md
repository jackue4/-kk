---
name: planet-flight
description: 2026-11-26 四张图改成主城头顶的星球：御遁光往上飞、境界定遁程、飞近星球扎进 3D 云海、在云里载入、到了云散；用户否了全屏界面过渡；文件、数值、自检 --planet-test
metadata:
  type: project
---

2026-11-26 用户定：大厅传送门「这个形式不好」，四个区域做成天上的星球，主城在宇宙里、星球都在主城上方、距离依次递增；
第四颗先用试剑台（测试关）省工作量；「光盾」= 遁光；门槛按我提的：木兰草原炼气 / 沙海古墟结丹（原来元婴）/ 天工秘所元婴 / 试剑台化神。

- `scripts/hub_planets.gd`（挂在 hub_hall 的 _root 下）：PLANETS 表（id / 境界 / 位置 / 半径 / 配色）；`cap()` 遁程 = 最低一颗去不了的星底下 CAP_GAP 60 米
  （炼气 / 筑基 540、结丹 1055、元婴 1760、化神起不限）；炼气 / 筑基靠抬 player.ground_ref 借主角自己的 ceiling，其它境界在 physics 里夹。
  离表面 120 → 28 米起云，盖满调 `main.enter_from_sky(id)`（一键匹配、人数沿用入境页上次选的；"test" 走 _goto_test_hall），返回 false 就撤云把人推出去。
- 云 `scripts/sky_veil.gd`（CanvasLayer 59，挂在 main 下叫 SkyVeil，开机预画两帧编着色器）+ `shaders/sky_veil.gdshader`（对数半径隧道坐标、查 cine_noise）。
  main 的 `_sky_entry` 让 _enter_level / _goto_test_hall 跳过黑场、结束时 `_sky_part` 散云；`_gate_from = -1` → 回主城落南口朝北。
- 星球 `shaders/planet.gdshader`（不受光 / 雾、等距柱状查噪声、自转、昼夜、夜面光点、边缘大气）+ `planet_halo.gdshader`（球心朝镜头面片的辉光圈）。
- 天空 `assets/sky/space_pano.jpg`（gpt-image-2 出图，`_tasks/space_planets/make_space_sky.py` 复用 make_sky 的接缝 / 两极处理、不虚化）；天顶有一点抹极点留下的旋涡。
- 拱门（GATES）留着当景，走进去只提示往天上飞；沙海门槛改结丹：main.LEVEL_MIN_REALM、level_select、map_def._xiu 的 min_realm = 地面档。
- 自检 `-- --hub-shot --planet-test [--touch]`（scripts/planet_selftest.gd，16 项，截图 `_shots/preview/planet_*.jpg`）；网页版冷缓存进木兰草原约 80 秒（正常载入 + 预热，不是云的问题）。
- 部署 gh-pages `87f9ed1`。没做：星球表面极点附近噪声有拉丝；落地是站在出生点（没做从天上落下来）；局域网里别人看不见你在天上飞向哪颗星。

相关：[[hub-hall]] [[level-portal-cosmic]] [[farm-and-skybox]] [[web-mobile-deploy]] [[extraction-pvp-pivot]]

**2026-11-26 第二版（当前，gh-pages `ae23c07`）——用户的话：「不要全屏 ui」「贴近星球表面有一层云团遮挡实际场景，玩家飞入云团时一直在加载，加载完云团渐渐消失展示真实场景」（参考无人深空进大气层）。**
- 我试过七彩速度线全屏跃迁，用户看了明确否掉 —— **进星球的过渡只用场景里的东西（3D 云团 + 环境雾），别再做全屏遮罩 / 速度线**。第一版的云遮罩 sky_veil、速度线 warp_fx 都已删除。
- 主城低处用回原来的粉紫天空 hub_pano，镜头 150 → 320 米淡成 space_pano（pano_sky.gdshader 的 pano_b / mix_b，按 1/40 档写省得反复重画天空光照）；高处远裁面 9000；宇宙里遁速 ×(1+1.6k)。
- 星球：木兰 r190 @700 米、沙海 r240 @1500、天工 r270 @2450、试剑台 r170 @3500；遁程 = 上一条规则（炼气 1200 / 结丹 2120 / 元婴 3270 / 化神起不限）。
- `scripts/sky_haze.gd`（main 下 SkyHaze，process_priority 1000 每帧覆盖写雾——raid_manager 会把雾往自己目标拉）+ `shaders/cloud_puff.gdshader`（MultiMesh 方面片转向镜头、噪声咬边，包围盒要放大，不然星球附近的云被裁掉）。
  主城里 hub_planets 按离表面 420 → 70 米推 k 并把云海铺在星球表面外 40~170 米的切面上（deck）；k = 1 → main.enter_from_sky；玩家一直能操作（匹配期间不让钻进星球）；
  main 的 `_sky_cover` 等 k 满、`_sky_arrive` 把人抬到出生点上空 110 米、`arrive(关卡环境)` 云团改成围着镜头、4.5 秒散开。`_sky_entry` 时 _enter_level 不 force_ground。
- 星球着色器有 `haze` 淡进雾色；兼容渲染器下光照在线性空间算（不然暗面发黑）。
- 网页冷缓存载入木兰草原约 100 秒，这段画面大多卡在云里（单线程，建关卡 / 编着色器时不出帧）——这是已知限制，跟用户说过。

**2026-11-26 第四版（当前，gh-pages `e0bc9b3`）——用户看第二版说「效果很差」（满屏一个灰圆盘 = 不吃场景雾的星球本体；大云团也不像雾）。用户要的原话：**
「快到星球加载区域时做过渡，场景中有雾气围绕在玩家身边，玩家只能看到自己光盾的效果还有周围的雾气，直到关卡加载好了，雾气再彻底散去，然后玩家出现在关卡很高的位置」。
- 做法 = 雾茧：sky_haze 只剩环境雾（k=1 浓度 0.075）+ 身边 6~18 米的小雾丝；云海 deck / 大云团删了。星球、辉光 k≥0.8 隐藏（星球着色器 fog_disabled，不藏会剩灰盘）。
- 关卡 add_child 后立刻 `_sky_hold()` 写满雾（以前到载完才上雾，载入期间露出关卡）；主角载入时就放在出生点上空 SKY_ARRIVE_H 170 米（贴地会透出近处地面）。
- 用户同时给了备选：「不好做就做闪屏星际穿梭（星际穿越式加载画面，玩家光盾一直往前飞），加载完闪白 + 波动到达正式场景」——我先交了雾茧版，等他试了再定要不要换。
  注意网页版单线程，载入时不出帧：隧道动画会卡住不动，雾茧卡住也看不出来。

**2026-11-26 空间跳跃实验（只在 `-- --jump-lab` 下，正常游玩仍是雾茧；没部署网页）**——用户要「单独做一个实验，不要改之前的效果」：
到加载区（离表面 260 米）前方撕开黑洞 → 主角自动飞入 → 空间隧道（封口长圆筒挡住外面，镜头在斜前方，主角前倾 + 光尾，关卡在这期间载入，至少 2.6 秒）
→ 载完镜头转到身后加速 → 闪白 → 出生点上空 170 米，折射球壳空间波动 + 震屏表示急停。
文件：`scripts/space_jump.gd`、`shaders/jump_wormhole / jump_tunnel / jump_ripple.gdshader`；main 的 `_jump_lab` 让 _sky_cover / _sky_hold / _sky_arrive 走 SpaceJump；
hub_planets 的 `_jump_tick`；raid_profile PLAY_ARGS 加了 --jump-lab（用真存档）。自检 `-- --hub-shot --jump-test --jump-lab`（scripts/jump_selftest.gd，9 项，截图 `_shots/preview/jump_*.jpg`）。
等用户看完定：保留雾茧 / 换成跳跃 / 两个合并。

**2026-11-26 晚 定稿：空间跳跃成了默认（gh-pages `216d466`）**——用户：「这个版本做的好，替换成这个」，并要求黑洞阶段看得见角色、进洞要有「进去了」的感觉（星际穿梭式空间波动）。
- main `_jump_lab = not --fog-entry`（变量名没改，意思是「用跳跃」）；雾茧只在 `--fog-entry` 下（planet_selftest 要带它）。
- 黑洞阶段镜头贴肩后 3 米（Q 版小人，远了就是一个点）、镜头直接设不平滑（高速会被甩开）；角色前倾角按冲刺方向的仰角算；镜头穿过洞口才换隧道。
- 空间波动用朝向镜头的加色光环面片（jump_ripple）——球壳在兼容渲染器里是实心白盘，读屏幕版在隧道里发粉，都别再用。
- 自检 `-- --hub-shot --jump-test`（9 项，截图 jump_*）。网页冷缓存在隧道里等约 87 秒，画面会卡住不动（单线程）。

- 坑（11-26 用户实测发现）：结丹以上遁光会「化剑」——人形隐掉、body_root 收细（player._morph=1）；跳跃期间主角停着处理，不手动现形整段隧道看不到角色。
  space_jump._show_body() 收遁光 + _update_morph 推到底 + body_root.scale 还原。自检要用高境界 + 开遁光测（炼气测不出来）。
- 黑洞吞画面时 solid=1 整片不透明 + 藏整组星球；预热必须把东西真放进镜头里画（摆在镜头外不会编着色器）。gh-pages 62deb28。
- 11-26 用户要「抬头就能看到分散的星球」：四颗按方位 / 仰角散开（从主城中心看 木兰西北 40°、沙海东 57°、天工西南 64°、试剑台南偏东 75°，高度仍 700/1500/2450/3500）。
  x / z 要在 Player.BOUND 1150 以内（沙海按 52° 算出 x=1154 越界，改了 57°）。看天自检 `-- --hub-shot --planet-test --planet-sky`（截图 planet_sky_n/e/s/w/up）。

**2026-11-26 收尾：老过渡代码已全部删除**（用户：「把之前老的过度代码删掉，用最新的星际穿越」）——sky_haze.gd / cloud_puff.gdshader / --fog-entry / --jump-lab / main._jump_lab / _sky_hold / hub_planets 的雾逻辑都没了。
上面写的雾茧、云海、速度线、sky_veil 只是历史，代码里已经不存在。现在：hub_planets._jump_tick → space_jump.open → main.enter_from_sky → _sky_cover（等进隧道）→ _sky_arrive（space_jump.arrive）。
自检：`--hub-shot --planet-test [--planet-sky]`（天空 / 遁程 / 境界锁 9 项）、`--hub-shot --jump-test`（进星球 9 项）。

**2026-11-27 星球拉近**（用户：结丹飞第一颗太远）：木兰 (-259,480,-309) r150 / 沙海 (512,900,-90) r190 / 天工 (-386,1350,460) r210 / 试剑台 (209,1850,449) r140；
从主城中心到各星跃迁圈约 220 / 590 / 1000 / 1500 米；遁程 650 / 1080 / 1650；宇宙天空 90→220 米。主城岛最近点离木兰表面 350 米（> JUMP_D 260，站岛上不会误触）。
自检改成从 PLANETS 表读半径（别再写死）。部署教训：工作区常有别的会话没部署的东西 → 用 pck_overlay 以**推送前一刻**的线上包为底只换自己的 .gdc；
推之前再 fetch 一次确认 gh-pages 没动（11-27 差点用旧底 697cae7 覆盖掉别人刚推的 0d27f3b，推送没落地就停住了）。

**2026-11-30 星球改到主城正前方**（用户：「很容易看不到，改到主城前面，第一个要一眼看到，其它散落周围」）：出生在南口朝北；默认镜头只露石墙上 7~16° 一条天，
所以进主城时 hub_planets._frame_sky 把镜头俯仰抬到 HUB_PITCH -0.06。木兰 (0,153,-614) r126 悬在拱门上方，沙海 (559,235,-743) r101 右前、天工 (-587,305,-784) r107 左前、
试剑台 (200,469,-1047) r87 高处。星球压低后**境界门槛从「高度上限」改成「去不了的星外一圈屏障」**（lock_radius = r + 140），主城统一高度上限 HUB_CEIL 1200。农场里整组星球隐藏。
**同日跳跃修复**（用户：穿越时看到关卡布局、关卡名提前播、虫洞不好看、莫名特效 + 一堆杀怪数值，首次进主城也有）：
- 根因：网页 / 手机版载入预热（warmup.gd）在主画面放全部特效、伤害飘字、广角相机扫一圈——以前有黑幕。现在隧道阶段用 _sub（SubViewport 共享世界、相机只拍 TUN_BIT 第 20 层：隧道 / 尾迹 / 主角临时加层）整屏盖住主画面（CanvasLayer 57）。
- 关卡名：raid_manager 建好就播 → 到达后 _replay_title 重播 RealmBanner。进出空中用 _silent_air（enter_air_combat 会放起飞特效）。黑洞改亮边 + 暗环 + 透明洞口 + 后面一节喉管（隧道着色器）。
- 首次进主城：预热里晚几帧冒出来的碎块 / 环 / 粒子躲过 _batch 清理 + dmg_pop 飘字不在 roots 里 → warmup.run 末尾等 1.4 秒真实时间并回收 DmgPop._live（改在 warmup.gd，因为别的会话的 main.gd 有未上线改动）。
- 自检 `--hub-shot --jump-test --warm --touch` 会先跑开机预热查残留（11 项）。触屏 + 兼容渲染器跑时别的会话的「图鉴」会被打开挡住跳跃（测试干扰，不是跳跃的问题）。
- 部署：叠包时 main.gdc 线上和工作区不同（别人未上线），别碰 main.gd；先用小工程编 .gdc 对 md5 判断能不能叠。
- **11-30 晚定稿布局**（用户：「第一个星球低一点，其它依次变高、向周围分散，只要第一个做视觉引导」）：木兰 (0,127,-614) r119 正前方偏低（出生点镜头仰角 10°）；
  沙海 (611,480,-222) r140 东北偏东、天工 (-658,850,239) r160 西南偏西、试剑台 (178,1300,489) r120 背后南面。出生点到跃迁圈 324 / 432 / 665 / 993 米。
  别再把四颗都堆在正前方。部署前给「传承技-金刚佛掌」会话（local_4e2f6c8b）打招呼，它也在叠包推 gh-pages。
