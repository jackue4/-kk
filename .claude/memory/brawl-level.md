---
name: brawl-level
description: 万仙斗法场（2026-12-03）：大乱斗关卡，36 个 AI 回放真实出招 + 野兽对象池；**第三轮（晚）起主城里后台建好、门下站定一帧换场，入口在北墙前石台的宇宙之门，出口是天上能看见主城的透视天窗**；文件、性能账、自检 --brawl-test
metadata:
  node_type: memory
  type: project
  originSessionId: ae79281a-2012-4f77-9d2b-a9c568ce756b
  modified: 2026-12-03T08:05:47.070Z
---

**2026-12-03 用户要**：基于启灵抽卡的星空背景、纯平地面不要水，做「大世界乱斗」关卡：入口放斗法台、用黑洞示意（穿越黑洞过去）；
30-40 个真人级 AI、各有不同传承和段位，空战 / 地面、单挑 / 群战都有，快速移动飞遁，要让玩家一进来就被场面震住；
演出流畅、扛得住百人同屏；另有随机成群刷出的大批野兽（模拟大世界杀怪升级），用对象池保性能。

**我定的（用户没说，交代过）**：入口 = 东侧青龙擂牌坊外悬着的黑洞 (166, 7.5, -28)；斗法场里的心得只在本局、不写存档；主角倒下原地再起。

**文件**：`scripts/brawl/`
- brawl_gate.gd（主城黑洞 hub_gate / hub_return，走到底下 → main.enter_brawl → space_jump.open_at 接着那个洞走隧道）
- brawl_level.gd（星空球 + 平地 brawl_ground.gdshader + 出口黑洞「归途」；prewarm 分帧建场；sky_arrive_h / player_died 两个可选钩子 main.gd 会调）
- brawl_director.gd（布阵 LAYOUT：群战 / 单挑 / 猎妖 / 游走；pick_foe；远近分档 lod_every；fx_ok 限特效）
- brawl_fighter.gd（继承联机木偶 remote_player：AI 回放 brawl_clips.res 里 28 枚传承 × 336 段真实出招，push_state 喂画面；远处隔帧摆姿势、皮肤 manual tick、远处传承外形接管 _tick_kits）
- brawl_mobs.gd（四种野兽对象池，成群游荡；被打的整群七成五扑回去咬，修士一两招收一只）
- 片段由 `--brawl-rec`（_tasks/brawl/brawl_rec.gd）录；_tasks/brawl/ 下还有 clip_stats / clip_nan / hero_build_time 量具
- 共用文件里我的改动：main.gd（enter_brawl、关卡钩子、探针入口）、hub_hall.gd（两处 brawl_gate 调用）、space_jump.gd（open_at）、hero_skin.gd（manual + tick）、voxel_hero.gd（set_flash 去重）、飞瀑 fn_body.gd（NaN 兜底）

**12-03 15:20 上线 gh-pages `d9257ed`**（以渡劫会话的 3277c44 为底叠包，记录 `_tasks/deploy_records/gh-pages_brawl_from_17fd789.txt`；源码没提交）。
线上 main.gd 的源码 = `C:/Users/chenyahan/xian_web_ling12/src/main_ship_crlf.gd` + 斗法场 9 块（比工作区少法诀 --fj-chip / --fj-wpage 两行）—— 下次叠 main 拿这个当底。
网页（无界面 Edge、冷缓存）：建场 21 秒 + 着色器预热 ~40 秒 = 黑场起约 64 秒；场内 24 ms（42 fps）；浏览器里 30 个皮肤的骨骼上传占 ~10 ms（只停皮肤 28.6 → 18.7），所以手机档远近分档压到 [12, 30, 65] 米、隔 [1, 2, 4, 8] 帧。
**性能账（GTX 1050 Ti，1280×720，Forward+）**：主城 ~9 ms；斗法场 36 修士 + 60 野兽 ~16-19 ms（55-60 fps），同屏单位 ~90。
修士脚本每帧 ~5-6 ms（大脑 1.2 / 木偶姿势 1.8 / 皮肤 0.8 / 传承外形 1.5），野兽 ~1.2 ms；渲染 CPU 1-2 ms、GPU 4-5 ms（渲染不是瓶颈）。
已做：远近分档隔帧摆姿势、皮肤只在摆姿势那帧跟、披风发带隔帧、远处传承外形接管隔帧推、野兽动画手动推进（远处 8 帧一次）、特效远处 / 背后不放。
坑：带类型的 for 变量接到已释放的节点会每帧报错（_tick_kits 那次 3597 条、帧时回到 27 ms）→ 用 Variant + is_instance_valid；飞瀑 fn_body 会算出 NaN 刷警告（每次跑一两千条，本身就很费时）。
这台机器经常同时开着别的 Godot（别的会话 / 用户），同一套测试前后能差 5-10 ms：只信同一次运行里的开关对照。

**12-03 晚第二轮（上线 gh-pages `1ad52a3`，记录 `_tasks/deploy_records/gh-pages_brawl2_from_d9257ed.txt`）**：用户嫌「都在丢传承技能，没有真实的对战感」→
每人一位英雄（director.equip_hero；皮肤一半用英雄本来的），平时打英雄本身：片段 id = "hero:<id>"（`run_rec.py --heroes=yujian,canghong,shuanghua`，HERO_ACTS：m1a/b/c/m1r、hv_fwd/up/down、shot、e~r、ae~aq、am1、ahv、ashot、fin），
录制器另录 Proj.net_sink 的飞剑（"proj"）和 combat_event（"ev"），回放时飞剑打向眼前对手、事件画在对手身上；传承改成吃下才有 15 秒（fruit_t / fruit_cd，状态位只在吃着时带 64|下标）；
真实格斗：拳脚打断 + 顿帧（hitstop）、护体后反击、横闪 / 瞬身绕背、打飞后瞬身追击（_pursue）、受身、拼招 M.CLASH（kind 0 近身拳剑 / 1 飞剑对波，director.start_clash，ClashFx 光核）。
远景：用户说「我让你虚化的是场景最外面的远景」→ 景深 150 米外起（只桌面，兼容渲染器没景深）、雾 120~150 米外起；**别再往近处收**。**12-04 起景深全局去掉，改成 back_blur：活动圈 330 米外才糊（见 [[back-blur-no-dof]]）**。
brawl_test 新增「招式分类」行和 fight_* 近景截图、air_a_nodof 景深对照。网页冷载 102 秒（上次 64，没细查）。

**12-03 晚第三轮（上线 gh-pages `bf32953`，记录 `_tasks/deploy_records/gh-pages_bf32953_from_8a593e6.txt`；源码没提交）**。用户原话：
「进入斗法场的时候好卡，避免卡顿，可以不要用传送加载那套机制，然后我希望入口放在大厅的正前面，黑洞的效果复用训练场的黑洞，斗法场的出口放在天上，出口不要展示黑洞，我希望能通过出口看到大厅的场景」；
「这个黑洞放在原来大厅的位置，把之前大厅四个没用的门删掉，位置留给这个黑洞」；另要「pc端不要做限制，性能全开，lod拉远点……离远点的ai 技能都看不到」、修对波特效残留和佛掌地面方块贴图。
- **不再走空间跳跃 / 黑场**：主角在主城闲 3 秒 → `main.brawl_prebuild()` 建一份藏着的斗法场（visible=false、PROCESS_MODE_DISABLED、WorldEnvironment 不挂、修士 / 野兽的组藏在 meta "bgrp"），
  `brawl_level.build()` 先在后台线程载 193 个技能脚本（_preload_scripts，攥在 _keep），再分帧建修士 / 野兽（离开主城 hold、进门 rush）。进门 = `brawl_swap_in`（activate，一帧换场），回城 = `brawl_swap_out`（deactivate，修士原样停住，下次接着打）。
- **9 秒大卡的真凶是 HeroFx.warm 读全部技能脚本**（一帧 9 秒）。现在：电脑版（Forward+）不预热；兼容渲染器（网页 / 手机）第一次进场在光幕下按技能脚本分批预热（光幕显示「凝神入场 n / 31」，网页冷缓存约 24 秒，原生 2.5 秒）。
- 入口 `brawl_entry.gd`：试剑台同款宇宙之门（level_portal.gd），摆在北墙前石台正中 (0, 地面, -47)，门下站定 0.55 秒光柱接引 / 直接飞进门心；回城落点 `hub_return` = (9, 地面, -42)。
- 出口 `brawl_exit.gd`（hub_portal.gd 子类）+ `brawl_exit_portal.gdshader`：出生点身后天上 (0,42,104) 的圆窗，窗里是主城副本的实时画面；**dest 不转、frame 转 180°**——往南飞进窗，出来在主城南口上空 (0,27,100) 面朝北（第一版 dest 也转了，窗里 / 回来全是云海）。
- 斗法场特效挂自己的根（进场 Vfx.root 换成 BrawlVfx，回城换回；主城根上的网格 / 材质 meta 照抄过去）——原来共用 Vfx.root，回城后法诀轮 / 标记 / 木桩等 30 多个留在主城。对波光核另在 _set_mode / clash_with / deactivate 里收掉。
- 桌面 hq（director.hq，非手机）：LOD [70,160,320]、特效判距用 fx_d = 镜头距离 / 3.5、特效上限放宽；野兽 LOD [80,170,320]。
- 佛掌地面印：fozhang_fx.gdshader 加 `disc` 圆形遮罩（fz_field 设 1）。补字字体补了修士名字用的 20 个字（以前网页上击杀播报是方块）。
- 数字（桌面 Forward+）：后台建场 ~11 秒（大半是线程载脚本，主城帧不受影响，最长 35~70 ms 一两帧）；第一次进门换场 ~0.3 秒盖在光幕下；第二次进门最长帧 16.7 ms。
- 自检 brawl_test 已改成新流程（门 → 后台建 → 站定接引 → 天窗截图 exit_window / exit_near → 飞回 back → 回城后列 Vfx.root 残留 → 第二次进门）；网页上等后台建场放宽到 150 秒。
- 老的 brawl_gate.gd、main.enter_brawl 还在但没人用了。

**12-04 入口挪到广场正中（gh-pages `af6e5a1`，记录 `_tasks/deploy_records/gh-pages_af6e5a1_from_bf32953.txt`）**：用户「换一下黑洞的入口，放在大厅中间的位置，中间喷泉保留，上面旋转的装饰去掉，换成黑洞入口」。
brawl_entry：AT_Z 0、门缩 0.85、抬 0.95（门下沿约 5.6 米，灵泉台顶约 4.5 米），门脚阵台 / 地光藏掉只留光柱；**跳上灵泉台站定**才接引（离中心 < 8.8、脚高于地面 0.55），或飞进门心；回城落点 (0, 地面, 14)。
天窗写深度（depth_draw_always + 全透明处 discard）、天窗题字 ALPHA_CUT_OPAQUE_PREPASS：半透明东西不写深度时，景深按身后星空的距离把它们一起糊掉。

**自检**：`python -I _tasks/trailer/run_hidden.py . _shots/brawl_test_fp --resolution 1280x720 -- --brawl-test [--bt-quick] [--bt-secs=10] [--touch]`
（第三轮起：主城的门 → 后台建 → 站定接引 → 量帧 + 每帧拆开 + 开关对照 → 机位截图 → 斩妖 / 倒下再起 / 出口回主城）；截图看 _shots/preview/brawl_*.jpg。
**跑之前先 --check-only 编译**：脚本编不过时测试不退出，要手动结束自己那个进程（别动别人的 Godot）。

**出口天窗和升限**（12-08 用户：「大乱斗场景，练气期飞不出去」）：炼气升限 25 米（Realm.LIST ceiling，从 player.ground_ref 起算），天窗窗洞 33~51 米。brawl_level._lift_ceiling 每帧按离天窗水平距离抬 ground_ref（90 米内抬到窗洞顶 + 4，再 60 米落回 0）。以后挪天窗 / 加高处出口都要想到低境界升限；brawl_test 第 6 步有「炼气飞得到天窗」。线上 `bcc104f`。

相关：[[space-jump]] [[hub-hall]] [[draw-3d-stage]] [[inherit-system]] [[web-mobile-deploy]] [[monster-camps]]
