---
name: xiuxian-godot-workflow
description: "How to run/verify the 修仙 Godot project — Godot binary path, demo flags, screenshot rules"
metadata: 
  node_type: memory
  type: reference
  originSessionId: c2fb2172-6a08-4c4e-9878-bda19f8c86b3
  modified: 2026-11-20T09:03:46.902Z
---

- Godot 4.7.2 binary: `D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe` (Git Bash: `/d/ugc-ai/tools/godot/...`).
  `C:\Users\chenyahan\Downloads\Godot_v4.7.2-stable_win64.exe` is a *folder*, not the exe — don't use it.
- Quick compile check: `--headless --path . --quit-after 30`, grep stderr for errors.
- Boss 空战（剑冢，boss_arena/boss_demon/boss_bullets/boss_hud.gd）自检：`-- --boss-test`，--headless 只打印逻辑（~1 分钟），
  run_hidden 下另存 `_shots/preview/boss_*.jpg`。
- Demos: `--path . -- --shot | --combat-shot | --fx-shot | --hitfx-shot | --air-shot | --realm-shot`; logs go to `_shots/out.txt` / `_shots/err.txt`. A full run takes ~2–4 min; run in background.
- `--headless` only has the dummy renderer (no frames, `frame_post_draw` never fires). For invisible screenshots/video use
  `python _tasks/trailer/run_hidden.py . <log_prefix> --resolution 1280x720 --fixed-fps 30 --disable-vsync -- --trailer`
  (real Vulkan window started with SW_HIDE + off-screen, 20-min kill timeout). Trailer → `_tasks/trailer/make_video.py` (cv2, mp4v; no OpenH264).
- Project treats GDScript warnings as errors (e.g. `var x := weakref(...)` Variant inference fails compile) — grep "SCRIPT ERROR" after headless check.
- 空战斗法（air_melee.gd / air_foe.gd，R15 骨架 voxel_hero.gd）自检：`-- --duel-shot`，需渲染（run_hidden，约 2 分钟），
  打印 `[duel]` 各步结算并存 `_shots/preview/duel_*.jpg`。改了骨架 / 姿势后顺带跑 `--combat-shot` 回归地面近战。
- 搜打撤（raid_manager.gd + 方块世界 block_world.gd，关卡是 meadow_level.gd 的 raid_enabled 分支）自检：`-- --raid-shot`
  （加 `--touch` 走手机画质档和精简触屏布局），run_hidden 约 4~5 分钟，要放后台跑；打印 `[raid]` 各步结算 / 帧率，
  存 `_shots/preview/raid_*.jpg`。脚本编译失败或演示脚本中途报错时隐藏进程不会自己退出，先 headless 编译检查，
  跑的时候盯 `_shots/raid_err.txt` 里有没有 SCRIPT ERROR。
- `-- --duel-shot --spark [--touch]`（2026-11-20 新增，约 3 分钟）：高速格斗层的自检 —— 招式表 `scripts/air_moves.gd`（主角 / 对手共用）的
  方向派生、瞬身追击 + 空中连击 + 终结重击、破防、绕身击、御风突进 / 冲刺攻击、瞬身 / 反击 / 落点合法性、挣脱 / 受身，
  最后「假玩家」和陪练、魔修各对打一段，打印 `[spark]`（含双方掉血、最长被控时间、对手挨打时所处状态），截图 `duel_sp_*`。
  加 `--spark-ai` 只跑对打（调 AI 用，约 1.5 分钟）。空战对手的水平 `skill` 是第一帧才定的（pro / roam 在 add_child 之后才填）。
- 2026-11-20 起**正常游玩的大厅不再放旧对手**（木人桩、刀客、魔修、陪练木人、青禾）：对手只在「斗法台」`scripts/spar_zone.gd`
  （位置在 test_hall.gd 的 SPAR_POS，一位三档可选的 AI 陪练）。旧对手只在各种自检 / 演示模式（`--duel-shot` 等）里照旧生成，
  所以 main.gd 里的 `foe / rival / sandbag / duelist` 在正常游玩时是 null。`-- --hall-count`（不带演示参数，可 headless）打印正常游玩时大厅里剩哪些对手。
  `-- --duel-shot --zone [--touch]`：斗法台自检（约 1.5 分钟，`[zone]`，截图 `duel_zone_*`）。
- 主角陨落：气血归零即 `Player.dead`（空战 air_melee 的 DEAD 态 / 地面 player_melee 的 DOWN），不再受击、不能操作；大厅里 main.gd 的
  `_on_player_dead` 约 2 秒后送回出生点并 `player.revive()`，搜打撤走 raid_manager 的结算。自检 `-- --duel-shot --spark --spark-dead`（约 40 秒）。
- 飞剑对波（2026-11-20 重做）：输出 = 底劲 × 技能强度 × 灵力余量 × (1 + 连点发力)，规则在 air_moves.gd「飞剑对波」，主角侧 air_melee.gd 的
  `_tick_clash / _clash_cam`（五个机位），对手侧 air_foe.gd 的 `clash_output`，画面在 `scripts/clash_fx.gd` + `shaders/clash_*.gdshader`。
  自检 `-- --duel-shot --spark --spark-clash [--touch]`（约 1 分钟，三种连点速度各对一次，截图 `duel_sp_2x_clash_*`），画面类改动桌面档和
  `--rendering-method gl_compatibility` 都要跑。亮度是特意压低的：叠加混合的几层贴近了看会糊成一片白（见 [[no-flashing-screen-filters]]）；
  机位要离剑流几米远，贴着会被放大的飞剑和拖尾糊住镜头。主体是飞剑不是光束，见 [[clash-swords-not-beams]]。
  对波开场 `_clash_place`：两人不到 CLASH_SAFE（16 米）或贴地（脚底离地不到 CLASH_ALT）时先滑开 / 抬高再相持，自检最后一项就是贴身贴地触发。
- 2026-11-20 又加的两个高速格斗自检：`-- --duel-shot --spark --spark-moves [--touch]`（约 1.5 分钟：投技「擒拿抡摔」、对手擒拿 + 连点挣脱、
  拳劲对拼 / 高速互殴、瞬身剑诀；截图 `duel_sp_3x_*`）；`-- --duel-shot --spark --spark-aura [--touch]`（约 1.5 分钟：结丹 / 元婴 / 化神 / 大乘觉醒的
  描边和空间波动、贴地遁光的碎石轨迹；截图 `duel_sp_4x_*`）。自检不走载入预热，头一次播音效会卡两百多毫秒（音效库现合成），别算到被测的东西头上。
- `-- --duel-shot --spark --spark-otg [--touch]`（约 1 分钟）：坠地追击（「攻」坠星踏 /「剑」剑雨灌顶）和弹开气弹（护体中单手拨开、快到时按「攻」抽回）；截图 `duel_sp_5x_*`。
  `-- --duel-shot --spark --spark-perf --touch [--warm] [--perf-quick]`（约 3.5 分钟，打印 `[perf]`）：各表现各跑两遍的帧耗时分布 + 觉醒各部分的开 / 关对比。
  原生跑配 `--rendering-method gl_compatibility --disable-vsync`；要看真实的「头一次用」开销得在浏览器里跑，办法见 [[web-mobile-deploy]]（`_tasks/web_probe/web_probe.py`）。
  自检模式默认不走载入预热，`--warm` 只对 `--spark-perf` 生效（它自己调 `_boot_warm`）；先原地环视一圈再量，否则把「镜头头一回转到某个方向」的现编算到招式头上。
- 觉醒表现在 `scripts/awaken_fx.gd`（描边 = `VoxelHero.set_outline` 挂 next_pass；元婴以上的空间波动 = `shaders/aura_warp.gdshader` 一张面片）；
  一次性的「空间波动圈」用 `Vfx.space_ring(pos, 半径, 颜色)`（同一个着色器）；贴地遁光的地裂 / 碎石在 `scripts/ground_scar.gd`（player.gd 的 `_dun_scrape` 喂点）。
  手机档的做法见 [[mobile-fullscreen-shader-cost]]。
- 打斗里的「边缘径向拖影 + 暗角 + 速度线」（speed_blur / speed_lines 后处理）强度：近身对打时按 `CameraRig.DUEL_RUSH`（0.5）打折
  （用户 2026-11-20 嫌打斗时模糊 / 边缘虚化太强）；赶路飞行的速度感不走这个折扣。
- run_hidden 的隐藏自检窗口**会收到用户的真实按键**（2026-11-20 实测：用户同时在另一个窗口里玩，隐藏实例的 `_unhandled_input` 收到了攻击 / 飞行键，
  旧的 `--duel-shot` 回归因此出现主角莫名出招、最后没落地）。自检结果里主角做了脚本没让做的事，先怀疑这个，别急着当逻辑 bug 查。
- `-- --duel-shot --flair`：只跑「地面按攻击直接升空」和结丹→大乘各境界的连段表现（约 1 分钟），截图 `duel_f*`，含一张漫画冲击帧 `duel_f_manga.jpg`。
- 雷劫（tribulation.gd）自检：`-- --duel-shot --trib`（大厅里各段位各渡一遍，约 2 分钟，截图 `duel_t*`）；`-- --raid-shot --raid-trib`（大世界里灌经验 → 瓶颈 → 雷劫 → 突破，约 1 分钟）。
- GDScript 坑：已释放的节点和 null 比较为真（`freed != null` 是 false），别拿节点变量判空当"进行中"的标志，另存一个 bool。
- 局域网联机（net.gd / remote_player.gd）自检：同时起三个实例 `-- --net=host`（run_hidden，带截图）、`-- --net=mate`、`-- --net=foe`（后两个可以 `--headless`），
  约 45 秒，各自把结果写到 `_shots/net_<角色>.txt`；`-- --net=ui` 只拍大厅择境门和入图界面。测试实例挂住时按命令行里的 `--net=` 找出来杀，别动用户自己的窗口。
- `-- --raid-shot --raid-step`：只跑进图 + 上台阶测试（约 1 分钟）就退出。
- 2026-11-19 新增的短自检（各约 1 分钟）：`-- --raid-shot --raid-quake [--touch]` 小地图 + 斗法炸坑的帧率 / 最长帧（`[quake]`）；
  `-- --raid-shot --raid-match` 一键匹配 + AI 队友（`[match]`；两个实例先后起可测互相匹配，房主先退时后进的那个要按 `--raid-match` 找出来杀）；
  `-- --duel-shot --launchcam` 重击打飞后的自动镜头（`[lcam]`）；`-- --duel-shot --cape` 披风布料（`[cape]`）。
- 结婴过场（yuanying_cine.gd）自检：`-- --raid-shot --raid-yuanying [--touch]`（大世界，直接设境界触发，按时间点拍 `raid_yy_*`，约 1 分钟）；
  加 `--yy-trib` 走真实流程（GM 起元婴雷劫 → 收尾接过场 → 解冻怪物 / 界面，截图 `raid_t_yy_*`）；`-- --duel-shot --yuanying` 是大厅版。
  对照参考图 `_refs/yuanying_advance/`（2868×1320 的大 PNG，别直接读，用 PIL 缩成拼图再看）。
- 着色器坑（这个项目踩过）：① 噪声别用 `fract(sin(dot(...))*43758)` 当格点哈希 —— 相邻两格算同一个格点会差出一点，放大后云碎成一块块多边形，
  用整数哈希（`uint` 乘加异或）；② 颜色空间两种渲染器不一样（2026-11-20 实测，见 [[web-renderer-color-space]]）：桌面（forward_plus）里着色器的 ALBEDO / EMISSION 是线性光，按屏幕颜色写的调色最后要 `pow(col, 2.2)`；网页 / 手机（gl_compatibility）里引擎把 ALBEDO / EMISSION 当 sRGB、自己再转线性，这时还 pow 就压了两次暗。手写转换的着色器要用 `#if CURRENT_RENDERER == RENDERER_COMPATIBILITY` 分支；脚本里存顶点色 / 实例色走 `MeshLib.vcol(col)`，别直接 `srgb_to_linear()`。
- 2026-11-20 新增的性能探针（都挂在 `--raid-shot` 下，配 `--rendering-method gl_compatibility --disable-vsync --touch --sliced --warm` 就是手机网页那套）：
  `--raid-fight`（各段战斗的帧耗时分布 + 长帧当时场上变了什么；`--fp-ground` 只跑地面段，`--fp-still` 主角不出手，`--fp-mute=1|2` 屏蔽命中特效，
  `--fp-nodes` 打印长帧里新建的节点，`--fp-nosfx` / `--fp-nohud`）、`--raid-fly`（三档速度直飞，前方缺块率）、`--raid-vfxcost`（各命中特效放一次的开销）。
  `--raid-surge [--surge-stats]`：起飞三段冲刺 + 遁光变焦 + 火爆尺寸对比（截图 `raid_sg*`；加 --surge-stats 改量帧耗时）。
  `--scale3d=1.0` 关掉手机档的 3D 降分辨率。纯计算的地形基准见草稿目录的 bench_world*.gd（`-s` 直接跑）。
- `-- --raid-shot --raid-light [--touch] [区域序号…] [--light-diag]`：光照 / 可读性定妆（默认拍 2 血色禁地、4 坠魔谷的地面实战机位，带小怪；截图 `raid_lt<区><机位>[e]`），打印画面亮度、近乎全黑 / 很暗的像素占比、小怪和背景的色差；`--light-diag` 逐项关光照因素量亮度。**画面类改动两档都要跑**（桌面档 + `--rendering-method gl_compatibility --touch`），只看桌面档会漏掉网页端的问题。
- `_shot()` 存 PNG 的那一帧很长：量「最长帧」前先等 0.3 秒再清零，否则量到的是截图本身。
- 用户常同时开着自己的 Godot（这个项目的游戏窗口、别的项目、headless 服务）：自检测到的帧率会被拖低、忽高忽低，
  报帧率前先用 `Get-CimInstance Win32_Process -Filter "Name like 'Godot%'"` 看有没有别的进程；两次自检也不要叠着跑。
- 要杀挂住的 Godot：按 PID 杀（`tasklist` 找 run_hidden 起的那个），不要 `taskkill /IM Godot*.exe` 一锅端 —— 会把用户自己开着的编辑器 / 游戏也杀掉。
- 数值参考：用户电脑 Downloads 目录下的「雨中冒险2数值体系完整合订本.html」（36MB，正文在前 ~300 行文本里，核心公式已抄进 raid_data.gd）。
- 界面样式小样页（2026-11-20，不进游戏、约 10 秒出一张 1600×900 的图）：
  `python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 -s res://_tasks/ui_kit/gallery.gd -- <输出 jpg 绝对路径>`（面板 / 按钮 / 格子 / 条框 / 触屏按钮），
  `-s res://_tasks/ui_kit/select_test.gd -- <输出目录>`（择境卡片页 + 入境页）。游戏里的界面：`--raid-shot` 全程会拍背包（raid_40）/ 读条（raid_52）/ 结算（raid_53）；
  `--net=ui --touch` 拍大厅触屏按钮和入境页。界面定调见 [[paper-xianxia-ui]]。
- 新加的贴图要 `--headless --path . --import` 导入一遍（网页导出只带导入过的）；`assets/ui` 的图在 `ui_style.gd` 的 `tex()` 里另有读文件兜底。
- 项目脚本是 **LF 行尾**。Git Bash 里 `grep -c $'\r$'` 数出来的不可信（2026-11-20 把 LF 文件报成全是 CRLF，害我用 Python 把六个脚本写成了 CRLF 又改回来）——
  看行尾用 `file <路径>`；用 Python 批量改脚本时 `read_text` 之后拿 `write_bytes(s.encode("utf-8"))` 写回，别传 `newline="\r\n"`。
- Never read `_shots/*.png`; look at the 800px JPGs in `_shots/preview/` instead.
- New scripts: no `class_name` (the global class cache is only regenerated by the editor / `--import`, so command-line runs
  can't resolve new names) — reference via `const X := preload(...)`. Newly copied `.obj` files aren't imported either;
  `scripts/obj_mesh.gd` uses the imported Mesh if present, else parses the OBJ text.
- 木兰草原 / 择境门 self-test: `-- --meadow-shot` (needs rendering via run_hidden for `_shots/preview/meadow_*.jpg`; don't
  pass --fixed-fps, it skews the frame-time stats it prints).
- Don't retry a Bash call the user blocked; always report changed files at the end.
- When the user says the game window is already open, don't launch any Godot (not even headless compile checks) — just edit scripts.
  The running game's log is `%APPDATA%/Godot/app_userdata/修仙3C测试/logs/godot.log`; it only reflects scripts as of the game's start time.
