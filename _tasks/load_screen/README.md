# 载入页重做（2026-12-17）

负责人的四条：
1. 引擎第一次启动的载入动画参考视频一（Logo 故障风开场），播完底部出进度条；
2. 关卡载入页参考图一：整屏关卡截图 + 右侧设定讲解 + 右下角进度，先做涩谷，其它关卡复用；
3. 删掉老的「星际穿越」动画（space_jump / transit_scene），自动化测试别再碰到；
4. 进涩谷载入时不要有卡顿的表现。

## 做了什么

| 条 | 做法 | 文件 |
|---|---|---|
| 1 | 网页自定义外壳：下载期间放 5.6 秒 Canvas2D 故障风开场（我们自己的 Logo / 中英文名），播完底部进度条；引擎下载 0–70%，启动 70–80%，游戏开机预热经 `window.__boot.set/done` 推 80–100%，预热做完外壳淡出 | `web/boot_shell.html`、`export_presets.cfg`（Web 预设 `html/custom_html_shell`）、`scripts/main.gd`（`_web_boot`）、预览 `_tasks/boot_intro/preview.py` |
| 2 | 关卡载入页：静态背景（8 张涩谷景点宣传图随机）+ 右栏 INFO / 「词条」/ 讲解（11 条随机）+ 图名 + 右下角 Logo 小标 / 百分比 / 细进度线。进度按真实进图步骤推（`level_ui.set_progress`），数字按时间追、不跳回。没登记的关卡用涩谷那套 | `scripts/vivid/load_screen.gd`、`scripts/vivid/load_screen_data.gd`、`assets/ui/loading/city_1..6.jpg`（底图另存 `美术资源/05_界面与图标/loading/`）、`scripts/level_select.gd`、`scripts/academy/ac_warp.gd`、`scripts/main.gd`；截图工具 `bg_shots.gd/.tscn` |
| 3 | 删 space_jump.gd、jump_selftest.gd、transit_scene.gd 及其着色器、画廊和宣传片镜头；星球入口改走「盖场 + 载入页」进图 | 见交付记录；`hub_planets.gd`、`ac_planets.gd`、`hub_hall.gd`、`ac_hall.gd`、`combat_word.gd` 等定点改 |
| 4 | ① 载入页本身是静的（卡一帧看起来只是数字慢一点）；② 揭开前 `level_ui.settle()` 等连续 6 帧 < 40 ms 才揭；③ `load_screen.prime()`：盖着黑场时（开机预热 / 回学院）先把下一次的背景图读好、整页字形用几乎透明的笔画两帧；④ 两张载入页实例共用一份挑选和正文字体 | `load_screen.gd`、`level_select.gd` |

## 第二版（同日负责人：「封面图截的不好看，没有很好的宣传整个游戏关卡漂亮的地方，简介文本还有跟修仙相关的内容，现在游戏是超能学院」）

- 背景换成全图景点：星空下的摩天轮与天际线、灯塔岛、峠顶望城、樱丘街区的樱花、神宫参道俯瞰、夕阳航拍、仰望星空的高楼、道玄坂霓虹街。
  `bg_shots.gd` 18 个机位 × 6 套氛围（dawn / sea / gold / dusk / blue / night）先拍一遍挑，再用 `--pick=机位:氛围:右转度数` 定稿——
  右转是让主体落到画面左边（载入页右边三分之一压着暗栏）。`make_bg.py` 转成 1280×720 JPG（导入后 80–195 KB 一张）。
- 讲解全部按超能学院的设定重写：不再出现灵气 / 修士 / 妖物 / 炼气筑基结丹 / 陨落；段位用觉醒者 / 掌控者 / 共鸣者，怪叫虚空生物。
  每条事实对过代码（三圈段位 `city_geo.gd`、传送阵 8 座 300 秒轮换、倒下掉储物袋、两只巢穴首领 `city_wild.gd`、共鸣者起撞穿建筑 `realm.gd`）。
- 开机外壳和开机预热的提示字「灵气汇聚中」→「正在接入超能学院」。
- 看构图：`ls_gallery.tscn`（不进图，用真的载入页把每张背景配一条讲解画出来，`_shots/preview/lsg_<tag>_<n>.jpg`）。

## 自检

`_tasks/load_screen/ls_test.tscn`（`-- --warm` 走开机预热；`--ls-probe` 分别量门的爆光 / 音效 / 载入页 setup / 首次画各自第一次那一帧）：

```
python -I _tasks/trailer/run_hidden.py . _shots/lst  --resolution 1600x900 res://_tasks/load_screen/ls_test.tscn -- --warm
python -I _tasks/trailer/run_hidden.py . _shots/lstw --resolution 1280x720 --rendering-method gl_compatibility res://_tasks/load_screen/ls_test.tscn -- --touch
```

输出 `LS RESULT pass=... cover_worst reveal_worst reveal_over50`，截图 `_shots/preview/ls_<pc|web>_{gate_cover,gate_full,city_in,sky_cover}.jpg`。

## 性能自检（2026-12-17，本机实测）

**测试条件说明**：测试时本机 CPU 占用 82–85%（一个从 12-10 一直在跑的 `find_heightmap_sessions.py` 进程占满一个核），隐藏窗口下学院里平常一帧就要 250–320 ms，帧时读数噪声很大。下面只写实测到的数，结论按「和同一次运行里学院平常帧相比」下。

| 项 | 数 |
|---|---|
| 载入页第一次 setup（读背景图） | 改前 579 ms（落在进门那一帧）→ 预热后 2.1–2.8 ms |
| 载入页第一次画（字形 / 贴图） | 改前到下一帧 112 ms（基线 17 ms 的那次运行）→ 预热后不再多出一帧 |
| 进门同步部分（门爆光 + 音效 + 盖场开始） | 0.6–8.4 ms |
| 网页档（gl_compatibility，--touch，1280×720）盖上 | 2 帧，最长 454 ms；同次学院平常中位 253 ms、最长 605 ms |
| 桌面档（Forward+，--warm，1600×900）盖上 | 2 帧，最长 656 ms；同次学院平常中位 324 ms、最长 858 ms |
| 揭开（settle 之后） | 网页档 20 帧最长 76 ms（>50 ms 5 帧）；桌面档 20 帧最长 31 ms（0 帧）；之前一次网页档 31 帧最长 17 ms |
| 盖着期间 | 最长 2.8–6.7 s 的单帧（脚本首次编译 raid_manager / city_level / 关卡 _ready / 预热），都在盖场底下；画面静止，只有百分比和 Logo 呼吸会停 |
| 内存 | 学院里常驻一张预读好的载入背景（1280×720，显存约 3.7 MB）；进图揭开后放掉，回学院盖场时再读下一张 |
| 网页外壳 | 用官方 4.7.2 网页模板导出一个最小工程（同一份 boot_shell.html）在浏览器实跑：占位符全部替换、`export_web.py` 的 `ARGS_RE` 能匹配、开场 → 进度 → 引擎启动 → 游戏推 80–99% → `done()` 外壳撤掉露出游戏，全通 |

**未测**：
- 完整游戏的网页包（export_web.py + patch_e06_blit.py）没出：本机没有 `artifacts/web-pf58` 快照，全量同步 + 导入在本机负载下要几十分钟；外壳只用最小工程验证过。
- 手机真机 / 模拟测试包（build_sim.py）没跑，手机内存和加载读数未测。
- 桌面非预热档（编辑器直接跑、自检默认）开机没有黑场，第一次进图前载入页没预热（第一次进门仍会有一次读图）；网页 / 手机档开机都走预热，不受影响。
- 盖着期间的长帧是已登记的脚本编译 / 关卡构造问题（性能问题总表 S-12 等），这次没动。
