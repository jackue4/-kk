---
name: web-mobile-deploy
description: 修仙游戏网页版的导出 / 部署到 GitHub Pages 的做法，以及手机网页端踩过的坑（触摸、首次卡顿预热）
metadata:
  node_type: memory
  type: reference
  originSessionId: cf1b92ce-8f20-4822-ab3f-d62e3409a2fb
  modified: 2026-12-03T07:21:44.805Z
---

用户在手机浏览器里玩的是 GitHub Pages 上的网页版：https://jackue4.github.io/-kk/ （仓库 jackue4/-kk 的 `gh-pages` 分支，根目录就是导出的 index.*，带 `.nojekyll`）。
**2026-11-21 起的规矩（用户原话）：「以后每次任务完成后都要部署到这个网页」（https://jackue4.github.io/-kk/ ）。**
所以每轮改完、自检和网页包浏览器验证都过了，就直接导出并部署 gh-pages，不用再问；验证没过就别推，先报告。
这条只管部署网页；源码提交 / 推送仍按用户每次说的来（他没提就不提交源码）。
（历史：2026-11-20 那时的规矩是「每次都要他开口才部署」，我推了 `f595291`。）
同日稍后的一轮性能优化（色块远景、手机画质档、着色器保活等）也是用户点头后才部署的，推的是 `4d9b5cf`（pck 12,562,228 字节）。
部署只动 `gh-pages`，不提交游戏源码（2026-11-20 用户原话）；源码要不要提交另问。
第三次（火焰缩小 / 遁光变焦 / 三段冲刺）同样是用户开口后才推：`a7a4c0d`（pck 12,569,268 字节）。
第四次（天南五图的地形重构）：`ea96378`（pck 12,591,256 字节），2026-11-20 10:47 推。用户特别交代部署时「不要杀游戏或服务器」。
第五次（界面改成宣纸面修仙风，见 [[paper-xianxia-ui]]）：`3af327e`（pck 13,654,568 字节），2026-11-20 约 14:30 推；是我问了「要不要导出并部署」、用户点「导出并部署」后才做的。
这次导出时另有两个会话在改战斗 / 结婴 / 对波，包里带着它们当时落盘的改动（提交说明里写了）。
第六次（新主城大厅，见 [[hub-hall]]）：`18b639a`（pck 16,350,164 字节），2026-11-20 约 18:15 推；用户点了「部署到网页」才做。
推之前把导出包拷到 `C:/Users/chenyahan/xian_web_hitch/hub`、加探针页（`--hub-shot --touch`）用 web_probe.py 在无界面 Edge 里跑通了主城自检（0 个 SCRIPT ERROR）。
用户要求部署「已有的最新导出」时：先核对导出包比所有源码都新（`find … -newer index.pck`），不要顺手重新导出或改功能；
推完把线上六个文件（pck / wasm / js / html / 两个 worklet）下载回来和本地逐字节比对，再在浏览器里开到大厅。
第八次（2026-11-20 23:35，用户点名部署「手机加密 / 节奏加快 / 心得光点」）：`483a2f4`（pck 16,435,772 字节）。工作区里同时有别的会话没做完的 AI 队友 / 音频 / 移动 / 镜头改动，
所以**没从工作区导出**：`git worktree add --detach <草稿>/deploy_src <已提交的 HEAD>`，拷进 `.godot`（228 MB 导入缓存，省得全量导入），只放我自己的文件
（共用的 raid_manager.gd 从提交版重做我的改动、和工作区版比对只差别人的块），`--import`、自检、`--export-release` 到 `C:/Users/chenyahan/xian_web_export_insight`，
本地 web_probe 跑开机 + 探针页自检，再 `git worktree add --detach … origin/gh-pages` 提交推送。部署了什么存在 `_tasks/deploy_records/gh-pages_483a2f4_from_ee389ac.patch`。
删 worktree 时 `.godot` 路径太长删不掉：PowerShell `Remove-Item -LiteralPath "\?\<路径>" -Recurse -Force` 再 `git worktree prune`。
线上手机横屏（740×360）开大厅控制台有两三条「Lambda capture at index 0 was freed」——上一版 e15cbd1 一样有，不是这次带进去的，还没人查。

2026-11-23 灵田 4×4 改版：`77ec55b`（pck 22,496,824 字节，以 76436be 为底叠包，记录 `_tasks/deploy_records/gh-pages_77ec55b_from_76436be.patch`），见 [[farm-planting]]。同日仓库灵草叠格：`6a3bc5f`（pck 22,498,680 字节，以 77ec55b 为底只换四个 .gdc）。
2026-11-23 大厅一键服丹常显：`ec90b8a`（pck 22,516,900 字节，以 49062d1 为底只换 scripts/hall_pills.gdc；先把「改之前的工作区版」放进只含 project.godot + export_presets.cfg + 这一个脚本的小工程 `--export-pack "Web"`，编出的 .gdc md5 和线上一致才叠；无界面 Edge 跑 `--hub-shot --touch` 探针 0 SCRIPT ERROR；记录 `_tasks/deploy_records/gh-pages_ec90b8a_from_49062d1.patch`）。

**导出 + 部署：**
- 导出：`Godot…console.exe --headless --path . --export-release "Web" C:/Users/chenyahan/xian_web_export/index.html`（预设在 export_presets.cfg，单线程模板，pck 约 12.5 MB）。
- 部署：`git fetch origin gh-pages` → `git worktree add -B gh-pages <草稿目录>/ghp origin/gh-pages` → 把导出目录里的 index.* 拷进去 → commit → `git push origin gh-pages` → `git worktree remove`。
  约半分钟后线上生效；用 `curl -sI …/index.pck` 的 content-length 对一下大小确认。
- 本地验证：`.claude/launch.json` 的 `xian-web`（python http.server 8765）+ 内置浏览器；视口宽 < 768 才会模拟触屏（`'ontouchstart' in window`），用 740×360 横屏。
  给网页版传命令行参数：拷一份 index.html，把 `"args":[]` 改成 `["--","--raid-shot","--raid-hitch","--touch","--warm"]` 之类。

**导出前必做（2026-11-20 那次差点把坏包推上去）：**
- 字体：网页 / 手机只有 `assets/fonts/` 里两款按用字裁剪的字体，脚本里新写的字不在里面就是方块。导出前跑
  `python -I _tasks/ui_kit/font_check.py --patch`（缺的字从本机思源黑体裁进补字字体，结果看 `_shots/font_check.txt`），再 `--import`。
  后备链在 `ui_style.gd` 的 `bundled()`：题字 → 正文 → 补字。这条链只在非 Windows 上走，Windows 原生自检测不到 ——
  我第一次写成了互为后备，网页一启动就栈溢出，是 `_tasks/ui_kit/font_test.gd` 小样页测出来的。
- 排版：随包字体的行高比桌面楷体大（21 号字一行约 30 像素对 26），写死高度的纸条 / 卡片在网页上会把字挤出去。
  小样页加 `--web-fonts`（`UiStyle.force_bundled`）可以在 Windows 上按网页字体预览。
- 导出完先在内置浏览器里跑本地包（探针页：拷 index.html 改 `"args"`），控制台搜 `SCRIPT ERROR`，没问题再推；探针页别拷进 gh-pages（只拷 `index.*`）。
  浏览器面板在后台时页面被节流，`--net=ui` 这种流程要等一分钟左右才走到入境页。

**不用开浏览器面板也能跑网页版自检（2026-11-20）：** `python _tasks/web_probe/web_probe.py <本地探针页地址> <日志文件> <结束标记> [超时秒]`
—— 起一个无界面 Edge（独立临时配置目录 = 着色器缓存是冷的，真显卡走 ANGLE D3D11），用调试协议收控制台输出，并把每次 `linkProgram`
连同那个着色器的开头宏定义、材质参数名打成 `[gl] link` 行（能看出打起来还在现编哪种着色器）。内置浏览器面板隐藏时页面的渲染循环完全不跑（每秒 0 帧），
会话没在任何窗口打开时面板也调不出来，这时就用它。导出到单独目录再测（`xian_web_export_perf`，launch.json 的 `xian-web-perf` 起 8766 端口），
别覆盖共用的 `xian_web_export`（别的会话可能正拿它去部署）。这台机器的显卡常被用户自己开着的游戏占着：同一套测试前后两次的中位帧耗时能差一倍，
只有同一次运行里开 / 关交替的对比、和「有没有现编着色器 / 上百毫秒的尖峰」可信。

那次量出来的事实：① 连着喷好几秒的气丝别用 `Vfx.ribbon_burst` 定时放（每次新建一套 GPU 粒子，觉醒期间网页上每帧多 8~15 毫秒），手机档用 `Vfx.aura_stream` 常驻一个 CPU 发射器；
② 场景里的东西也是第一次进画面才现编：自检大厅里镜头头一回环视一圈卡了约 5 秒（19 个着色器）—— 同日已修，见下面「场景着色器现编」一段；
③ 载入预热在桌面浏览器里约 27~31 秒，其中点名的着色器文件每个约 1.1 秒。

**场景着色器现编（2026-11-20 查清并修掉，正式游玩流程、冷缓存、GTX 1050 Ti 的无界面 Edge）：**
- 量法：`-- --hitch-probe --touch`（`scripts/hitch_probe.gd`：走正式开机流程，大厅 → 进大世界，各做环视两遍 + 四个方向碎块落地两遍；
  加 `--no-scene-warm` = 修之前的对照，`--hp-hall` 只测大厅），探针页放进导出目录后用 web_probe.py 跑，
  `python _tasks/web_probe/hitch_report.py [-v] <日志>` 按段数现编了几个着色器程序、最长帧。我用的导出目录是 `C:/Users/chenyahan/xian_web_hitch/after`
  （launch.json 的 `xian-web-hitch`，8767 端口）。
- 修之前：大厅头一回环视现编 45 个程序、最长一帧 4.5~5.1 秒；碎块朝剑冢方向落地卡 0.27 秒；大世界环视 2 个 / 0.2 秒。修之后全是 0 个，最长帧 18 / 47 ms。
- 两个原因：① 剑冢 Boss 身上有盏常亮的点光（`boss_demon.gd`），手机档没跟着关。没有阴影的点光只有「它自己这一帧在画面里」才算数，
  所以镜头一转向剑冢，整块大厅地面和它照到的每种材质都要现编「带点光」的变体（宏里没有 `DISABLE_LIGHT_OMNI`）；碎块的包围盒是特意放大的，也中招。
  现在 `_light.visible = Vfx.lights`。**手机档只要有一盏看得见的点光 / 聚光，这类卡顿就会回来**，新加灯一律照这个写。
  ② 择境门、剑冢这些载入时不在镜头里的东西：`warmup.gd` 末尾加了 `_sweep`（临时广角相机原地朝六个方向 + 上下各画两帧）。
- 代价：载入多一步「环顾四方」，桌面浏览器里大厅 +7.5 秒、大世界 +1.0 秒（只编得到站在出生点看得见的东西）。
- 引擎层面的大头（脚本改不了）：Compatibility 给每个新着色器先按默认特化把四个变体（着色 / 实例化 / 深度 / 深度实例化）各编一个，
  这个项目实际画的时候用的全是别的特化 —— 开机到大厅能玩共编约 185 个程序，其中约 120 个是这种白编的，逐个计时它们共等了约 58 秒
  （其余 64 个只等 4.5 秒；那一轮从游戏启动到能玩 62 秒）。要省得改引擎 / 自己编网页导出模板，没做。
- 原始日志、带计时的包装脚本在 `_tasks/web_probe/logs_20261120_hitch/`；web_probe.py 的调试端口写死 9377，两个会话同时跑会撞，我用包装脚本换成 9391。

**踩过的坑（改触屏 / 特效时别再犯）：**
- 网页版多指同时动时，引擎给的 `InputEventScreenDrag.relative` 会串到另一根手指上（实测偏差上千像素）：转镜头要自己拿前后位置相减。
- 触屏上第一根手指会被系统同时当成鼠标左键：触屏模式下别把鼠标键绑到 attack / guard 这些动作上，否则推摇杆 = 按住攻击。
- 游戏暂停（择境门菜单 `get_tree().paused`）时普通节点收不到 `_input`：触控层要 `PROCESS_MODE_ALWAYS`，不然暂停期间抬手，摇杆就卡住。
- Compatibility 渲染器每个材质第一次画到才现编着色器，浏览器里一个要一秒上下；`scripts/warmup.gd` 在载入幕布后面按「实际会用到的特效调用」预热。
  别把 shaders/ 整个扫一遍（28 个花了 41 秒）。新加战斗特效 / 法术弹 / 新着色器时，记得在 warmup.gd 里补一笔，再用探针量。
- 自检：`-- --raid-shot --raid-hitch --touch [--warm]`（各操作第一遍 / 第二遍的最长帧，配 `--rendering-method gl_compatibility`；
  桌面显卡驱动有磁盘缓存，原生跑量不到「冷」的开销，冷数据要看浏览器第一次跑）；`-- --duel-shot --touch-test --touch`（合成多点触摸，8 项）。
  网页版地址加 `?ttdbg=1` 会把触控状态写到 `window.__gds`，可在浏览器里用合成 TouchEvent 验证。

**手机画质档（2026-11-20 加的，`main.gd` 的 `_apply_mobile_tier`，触屏 / 网页版开机就定）：**
- 3D 按 720 线出再放大（`scaling_3d_scale`，Compatibility 里实测有效）、不开 MSAA、日影软边最低档、阴影图 2048。
- 不要动态点光（`Vfx.lights = false`）：Compatibility 里一盏点光会让它照到的整块地表每个像素多算一遍光照。
  预热（warmup.gd）在手机档只编「无光」那一种着色器变体 —— 改了灯光策略要同步改预热，否则技能第一次放会卡上百毫秒。
- 全屏后处理拆两层：`speed_lines.gdshader`（速度线 + 暗角，不读屏幕）常开，`impact_warp.gdshader`（冲击帧 / 扭曲，读屏幕）只在那零点几秒开；
  桌面档的 `speed_blur.gdshader` 每像素采 36 次屏幕，手机上别用。
- 命中特效减层 + 同帧限量（`Vfx.lite`）。
- 没有线程的平台上，凡是丢给 WorkerThreadPool 的活都会在主线程一口气跑完：小地图底图已改成分帧算（`map_cells`），以后新加后台计算要先想这条。

**网页版「打着打着顿一下」的两个真凶（2026-11-20 查到，原生环境里量不出来，只有浏览器里才现形）：**
- StandardMaterial3D / ParticleProcessMaterial 的着色器按「功能组合」生成、按引用计数共享：最后一个用它的材质一释放，着色器跟着释放，
  下次同样组合的材质再出现，Compatibility 会当场把这个着色器的四五个变体全编一遍（桌面浏览器约 130 ms 一次）。
  特效材质都是用完就扔的，所以会反复重编。`main.gd` 的 `_keep`：每种组合留住第一份见到的材质（留副本不行 —— 没上过场的材质不生成着色器、不占引用）。
  新加特效时不用管；但如果材质在挂上去之后才改会影响着色器的开关，要留意漏网。
- `combat_word.gd` 以前每蹦一次战斗字就新建一个 SubViewport 且每帧重画：现在每个词只画一次（`_sheets` 缓存，UPDATE_ONCE），常用词在预热里先画好。
- 排查手法：在内置浏览器里给 `WebGL2RenderingContext.prototype.shaderSource` / `getProgramParameter` 套一层计时，
  看开打以后还有没有着色器在编、编的是哪种（看源码里的 `#define` 和 MaterialUniforms 块）。这次就是这么定位的。
- 内置浏览器面板里量到的帧耗时每次跑波动很大（中位数 17~23 ms 都出现过），只适合看「有没有上百毫秒的尖峰」，不适合比小差别。

**地形流式加载（block_world.gd，2026-11-20）：**
- 远景色块：没有真地形的地块先铺 6×6（单线程）/ 8×8 格的纯色大方块，按主角速度往前预判；真地形落地时撤掉。
- 飞得快（> 50 m/s）只补缺的粗地块、不细化；单线程的时间片会按「干活那帧掉没掉帧」自动收放。
- 炸坑只重做受影响的几行网格（`_rebuild`，约 5–14 ms，整块重算要 60–85 ms）。
- 自检：`-- --raid-shot --raid-fight --raid-fly --touch --sliced --warm`（配 `--rendering-method gl_compatibility --disable-vsync`）：
  战斗各段的帧耗时分布 + 高速飞行时前方缺块率；`--raid-vfxcost` 量各种命中特效放一次的开销。

相关：[[xiuxian-godot-workflow]] [[mobile-first-block-style]]

网页端和桌面端颜色对不上的根因和写法约定见 [[web-renderer-color-space]]（2026-11-20 的光照那一轮本地导出了 pck 12,608,440 字节，当时没有部署）。

**2026-11-20 晚的部署（战斗表现分档那一轮）：** 用户原话是「部署到现有公网地址，并提交、推送到现有 Git 远端……不要覆盖或丢弃其他会话的修改」，
所以这次源码也提交并推了：`raid-block-world` 推到 `ee389ac`（两个提交 `d3967f6`、`ee389ac`，连同别的会话已落盘的数值 / 手机界面改动一起），
网页分支在别的会话刚推的 `9aeef2a` 上接了 `e15cbd1`（pck 16,409,544 字节）。以后仍然要用户逐次开口才提交 / 部署。
做法上的补充：先本地提交（把导出那一刻的工作区定住）→ 本地无界面浏览器验证 → 再推；`.claude/launch.json` 的 `xian-web` 写死了 8765 端口，
预览工具说「改用别的端口」时那个进程其实没起来，要验证就另配一个端口。
那次在浏览器里头一回量了**飞剑对波**的帧耗时：悬停约 24 毫秒时对波约 115~160 毫秒（原生同一套渲染只要 15 毫秒），而且出剑越多越慢；
手机档的对波出剑数因此压平在 15.5~22 柄/秒（`Realm.COMBAT` 的 `clash_lite`）。网页版对波为什么这么重还没查。

**2026-11-21 凌晨的部署（AI 道友 / 音频 / 移动 + 其他会话的数值、心得、镜头、护体）：** 用户原话「所有会话已完成……完成整合验证后部署到现有公网地址，并提交、推送到现有Git远端」。
源码 `raid-block-world` 快进推到 `492a1fc`（一个提交，134 个文件，含 4.4 MB 生成音频）；网页 `gh-pages` 在 `483a2f4` 上接 `7205e4c`（pck 20,990,776 字节，约 45 秒生效，六个文件逐字节一致）。
提交前删掉了音频下载记录里带签名和访问密钥编号的临时链接（只留提示词和 request_id）。
网页包在无界面 Edge 里：主城自检、音频自检（换曲 / 事件触发）、正常开机到主城都是 0 个 SCRIPT ERROR；但**无界面浏览器里音乐总线峰值一直是 -200 dB**
（多半是没有用户手势，浏览器不让 AudioContext 出声），所以「网页端真的出声」没验证，要真机点一下屏幕后听。
2026-11-21 下午（手机没声音修复 + 镜头 8 米 + 炼气飞行不掉坑 / 不放音爆）：`gh-pages` 推到 `8a36ba6`（pck 20,994,848 字节，约 30 秒生效，六个文件逐字节一致），源码没提交。
2026-11-21 17:05（远处长按蓄力飞过去 / 对拳空间裂缝 / 飞剑打走 / 对波被打断的镜头）：`gh-pages` 推到 `f12bf91`（pck 21,012,180 字节，约 24 秒生效，六个文件逐字节一致），源码没提交。
从工作区导出到 `C:/Users/chenyahan/xian_web_export_feat`（launch.json 加了 `xian-web-feat`，8768 端口），探针页 `probe_feat.html`（`--duel-shot --spark --spark-feat --touch`）
在无界面 Edge 里跑完 0 个 SCRIPT ERROR；用 `git worktree add --detach … origin/gh-pages` + `git push origin HEAD:gh-pages`，不碰本地分支。
2026-11-21 19:40（场景美术专项：全景天空盒 + 灵田农场 + 透视门）：`gh-pages` 推到 `40619a7`（pck 21,200,480 字节，约 1 分钟生效，六个文件逐字节一致）。当时测试专项会话正在工作区改 bug，所以从隔离副本（上一版线上包对应源码 + 本次改动）导出；无界面探针用自己的调试端口 9395（tools/web_probe_farm.py，加了 SHOT_DIR 环境变量每 3 秒截一张），launch.json 加了 `xian-web-farm`（8772）。源码没提交。
2026-11-21 20:33（手机滑屏转镜头插值，见 [[touch-look-smoothing]]）：`gh-pages` 快进推到 `a14284e`（pck 21,203,120 字节，21 秒生效，九个文件逐字节一致），源码没提交。
包 = 线上 `40619a7` 的源码 + 只这一项：测试专项的修复在工作区里还没测完（场景美术那次也没带），所以在隔离副本里把 `_tasks/qa_20261121/qa_fixes_20261121.patch` 涉及的 12 个脚本 `git apply -R` 还原、
`camera_rig.gd` 用 `_tasks/backup_20261121_qafix/` 的备份（补丁之后又改过，反向打不上），再加我的改动。
**核对「包里到底和线上差什么」**：`_tasks/touch_cam/pck_diff.py <线上.pck> <新.pck>` —— pck 目录里每个文件自带 md5，不用解包就能列出不同的文件（脚本是 .gdc 二进制，也照样比）；
`--extract <包内路径> <输出>` 能取出单个文件。还原后先导一版和线上比，13 个脚本 md5 全对上了才往上加改动；推之前确认只差我那两个脚本。
**导出陷阱（2026-11-21 查到）：工作区 `_tasks/` 里有带 `class_name` 的 .gd 备份（如 `_tasks/backup_20261121_qafix/` 里的 camera_rig / player / hud / vfx）时，
编辑器会把全局类登记到备份文件上，导出时备份不在包里，包里的 `.godot/global_script_class_cache.cfg` 就少了这几个类，网页版脚本全编不过。**
导出完一定要 `pck_diff.py … --extract .godot/global_script_class_cache.cfg` 看类是不是齐的（应有 CameraRig / EnemyDummy / FlyingSword / Hud / MeshLib / Player / Realm / SwordManager / TestHall / Vfx 十个）。
在副本里的修法：删掉那个备份目录，`--headless --editor --path . --quit-after 900` 让编辑器重新登记一遍，再导出。另外 git apply 在这台机器上会把文件写成 CRLF（autocrlf），Python 改文件要用二进制读写。
2026-11-21 21:08（PvP 锁定红色描边，见 [[pvp-lock-outline]]）：`gh-pages` 快进推到 `690f4bc`（pck 21,216,760 字节，29 秒生效，九个文件逐字节一致），源码没提交。
包 = 线上 `a14284e` 的源码（`D:\GodotProjects\修仙游戏_iso_touchcam_live` 就是它，md5 核对过）+ 只这一项；导出前在副本里 `--editor --quit-after` 重扫、导出后核对包里类名缓存和线上逐字节相同。

2026-11-22 00:4x（大世界固定刷怪点，见 [[monster-camps]]）：`gh-pages` 快进推到 `dbdffe4`（pck 21,251,360 字节，29 秒生效，九个文件逐字节一致），源码没提交，改动在 `_tasks/spawn_density_20261121/camps_20261121.patch`。
**做的过程中线上从 a14284e 变成了别的会话推的 690f4bc（PvP 锁定描边）**：所以别拿开工时下载的线上包当底，推之前 `git ls-remote origin gh-pages` 再看一眼、按最新线上重做。
这次的做法：隔离副本导出后，用草稿里的 `pck_overlay.py <我的导出> <线上.pck> <输出> 路径...` 以线上包为底、只换 / 追加自己那几项（.gdc + 新脚本的 .remap），
其余各项（含别的会话的改动、uid_cache、全局类表）全是线上字节；index.html 只改 fileSizes 里的 pck 大小。无界面 Edge 探针用了 9397 调试端口、8793 静态服务。
导出不会编译脚本（二进制词元）：副本里 `touch_controls.gd` 引用了 QA 才有的 `_pinch_on`，导出照样成功、原生一跑就编不过——原生先跑一遍再导出。
2026-11-23（神识，见 [[shenshi-scan]]）：`gh-pages` 快进推到 `ef40189`（pck 21,308,816 字节），同样的叠包做法；`xian_web_export_density_final` 就是 dbdffe4 线上包（md5 核对过）。
PowerShell 里拼地址别写 `"…/$f?x=1"`：`$f?` 会被当成变量名，下下来的全是 404 页（那次逐字节比对一度全「不同」）。web_probe.py 要改端口时用 Python 读写，别用 Get-Content/Set-Content（会按 GBK 读坏中文）。
2026-11-23 11:22（灵田种植系统，见 [[farm-planting]]）：`gh-pages` 推到 `c51d182`（pck 22,040,976 字节，约 1 分钟生效，六个文件逐字节一致），源码没提交。做的过程中线上从 dbdffe4 变成神识的 ef40189，按新底重做了覆盖包再推。包 = 线上 pck 为底 + `tools/pck_overlay.py` 只换我的几项（规则文件 `C:/Users/chenyahan/xian_scene_art/deploy3_rules.txt`）。从这台机器下载线上整包（约 61 MB）有时很慢，无界面 Edge 开线上地址 150 秒还在下载进度条。
2026-11-23 11:35（手机端界面适配：拾取卡片放大、洞府 / 储物袋改大图标方格，见 [[mobile-first-block-style]]）：`gh-pages` 快进推到 `41a7e3d`（pck 22,045,360 字节，20 秒内生效，六个文件逐字节一致），
底是别的会话刚推的 `c51d182`（灵田种植）；源码没提交，改动存在 `_tasks/deploy_records/gh-pages_41a7e3d_from_c51d182.patch`。
**只改了几个脚本时的省事做法（这次用的）：** 不用导出整个工程 —— 草稿目录里建一个迷你工程（一行 `config_version=5` 的 project.godot + 拷来的 export_presets.cfg + `scripts/` 下那几个脚本），
`--headless --path <迷你工程> --export-pack "Web" x.pck` 几秒钟出一个只含这几个 .gdc 的包（.gdc 只跟脚本自己的源码有关，md5 和整包导出的一样）。两个用处：
① 拿**改之前**的脚本这样导一遍，和线上 pck 里同名项比 md5（`pck_diff.read_dir`），确认线上就是我动手时的那一版，换上去不会顶掉别人已上线的改动；
② 拿改之后的导一遍，`pck_overlay.py <线上.pck> <迷你包> <输出> <规则文件：每行一个 scripts/xxx.gdc>` 叠到线上包上。新增脚本（还要 .remap、uid）或带资源的改动不适用，仍按上面整包导出再叠。
线上包取法：`git fetch origin gh-pages` 后 `git show origin/gh-pages:index.pck > 文件`（Git Bash 里 `origin/gh-pages:.nojekyll` 这种以点开头的会被路径转换弄坏，别管它）。
验证：本地 `python -m http.server 8813` + 改了调试端口（9401）的 web_probe 副本，探针页 `--raid-shot --raid-econ --touch`（洞府三页 / 拾取卡片 / 背包都走到，浏览器里约 155 秒）和正常开机各一遍，都是 0 个 SCRIPT ERROR。
2026-11-23 12:10（近战不穿模，见 [[mob-body-no-clip]]）：`gh-pages` 快进推到 `5a80f63`（pck 22,049,956 字节，27 秒生效，九个文件逐字节一致），源码没提交，改动存 `_tasks/deploy_records/gh-pages_5a80f63_from_41a7e3d.patch`。
做的过程中线上从 ef40189（神识）又被推了两次（c51d182 灵田种植、41a7e3d 手机界面）：隔离副本 `D:\GodotProjects\修仙游戏_iso_clip`（= iso_shenshi + 我的改动）导出后，
先用 pck_diff 确认「我要换的四个脚本在最新线上包里和我的起点逐字节相同」，再以最新线上包为底 overlay。`pck_overlay.py` 这次拷了一份在草稿目录，各会话草稿里都有（搜 `pck_overlay.py`）。
无界面 Edge 探针 9399 调试端口、launch.json 的 `xian-web-clip`（8797，目录 `C:/Users/chenyahan/xian_web_clip_final`，探针页 `probe_clip.html`）。
2026-11-23 下午（擂台对决，见 [[arena-duel]]）：`gh-pages` 推到 `76436be`（pck 22,126,740 字节）；随后别的会话又推了 `77ec55b`、`6a3bc5f`（灵田改版 / 仓库叠放），我再以最新线上为底推了 `49062d1`（关卡方块碰撞，见 [[level-solid-collision]]，pck 22,516,708 字节，线上两个文件逐字节一致）。源码都没提交。这两次的坑：main.gd 工作区是 CRLF、线上词元是按 LF 导的（转成 LF 再导才对得上 md5）；`rm -rf "$变量"/*` 会被安全检查拦下，覆盖着写就行；launch.json 加了 `xian-web-arena`（8817）/ `xian-web-solid`（8819）。
2026-11-23 16:50（主角换成皮肤模型「阿拉灯」，见 [[hero-skin-model]]）：`gh-pages` 快进推到 `24d4bf3`（pck 22,937,976 字节，约 30 秒生效，pck / html 逐字节一致），底是别的会话刚推的 `74206f6`（局域网在场）。带新资源的叠包分两遍：整包导出里只取新增的那几项（规则写前缀），改过的脚本另用小工程导；无界面 Edge 探针 9411 调试端口、8831 / 8833 静态服务（用完已停）。
2026-11-23 17:30（主角地面移动改用模型自带的跑步 / 待机，见 [[hero-skin-model]]）：`gh-pages` 快进推到 `cfe26af`（pck 22,972,216 字节，约 30 秒生效，pck / html 逐字节一致），底是别的会话刚推的 `774bcfe`（一小时内线上被别的会话推了三次，每次推之前都要 `git ls-remote` 再看）。
2026-11-23 18:50（真人对打规则 + 对波修复 + 空间破碎收小，见 [[pvp-fight-rules]]）：`gh-pages` 快进推到 `03f2aa8`（pck 22,984,568 字节，约 20 秒生效，pck / html 逐字节一致），底是 `cfe26af`。
只换了 7 个 .gdc + 2 个着色器（795 项里 9 项），自检脚本没带上线。net / raid_manager / touch_controls 线上和工作区对不上：线上源码 = `修仙游戏_iso_clip` 那份
（touch_controls 再叠 `gh-pages_77ec55b` 记录里那几段），`git merge-file` 把我的改动三方合并上去；camera_rig 线上那份还原不出来（哪个候选都对不上 md5），所以那处改动挪进了着色器。
小工程在草稿目录 `pvp/dep/`，探针调试端口 9421，launch.json 的 `xian-web-pvp`（8841，目录 `C:/Users/chenyahan/xian_web_pvp`，用完已停）。

2026-11-23 20:25（AI 四种样式：魔炎 / 霸哥 / 方块小人 / 冰雪战士，见 [[hero-skin-model]]）：`gh-pages` 快进推到 `7257561`（pck 23,947,836 字节，几秒内生效，pck / html 逐字节一致），底是 `03f2aa8`；本地静态服务按规矩走 launch.json + 预览工具起（`xian-web-aiskin` 8851），起来后把面板里那个标签页导到一张小图上，免得它也跑一份游戏抢显卡。
2026-11-23 21:0x（数值 / 战力对标 Hammer 重构，见 [[numbers-rework-hammer]]）：`gh-pages` 快进推到 `44c96e2`（pck 23,977,992 字节，32 秒生效，九个文件逐字节一致），底是 7257561；29 个脚本在各自的线上源码上三方合并（不含测试专项未上线修复）+ 新增 num_fmt。已整合进正式工作区，源码没提交。
2026-11-23 21:56（境界光环，见 [[realm-halo]]）：`gh-pages` 快进推到 `68aceea`（pck 25,037,056 字节，约 25 秒生效，pck / html 逐字节一致），底是 `44c96e2`（别的会话 21:05 推的数值重构）。无界面 Edge 的帧耗时这天晚上不可信：机器上同时开着两个游戏窗口，同一个包大世界中位从 33 毫秒变成 133 毫秒，开关光环对照没差别才敢推。

2026-11-23 23:5x（境界光环第二版：纯特效、只在觉醒时出现，见 [[realm-halo]]）：`gh-pages` 快进推到 `5fca6c1`（pck 24,034,756 字节，比上一版小 1.0 MB，28 秒生效，pck / html 逐字节一致），底是我自己两小时前推的 `68aceea`。这次要从线上包里**删**东西（第一版的八张贴图 + 旧着色器）：`_tasks/realm_halo/pck_overlay_del.py`（规则里 `-完整包内路径` = 删，uid 表跟着去掉）。新着色器也放进小工程 `--export-pack`（和脚本一起出，不用整包导出）。无界面 Edge 里先发现「第一次觉醒多卡 0.9 秒」，用探针的 `[gl] link` 行按着色器源码长度认出是光环那三个没被预编，查到 `AwakenFx.prime()` 摆的面片会被镜头甩出画面，改成挂在镜头上再测才推。

2026-11-24 10:4x（修为丹品质掉率改 Hammer 式 + 药力补回，见 [[numbers-rework-hammer]]）：`gh-pages` 快进推到 `0a086d0`（pck 24,026,900 字节，约 1 分钟内生效，pck 逐字节一致），底是 `5fca6c1`。只换 scripts/progression.gdc：小工程（草稿目录 mini_grade，复制自 mini_deploy、scripts 里只放这一个脚本）先编改前那份，md5 和线上一致才编新版叠包。本地服务 launch.json 的 `xian-web-grade`（8857，目录 `C:/Users/chenyahan/xian_web_grade_probe`）。gh-pages 克隆在 `C:/Users/chenyahan/xian_web_grade`（core.autocrlf=true，工作区 html 是 CRLF，比对线上要用 `git show HEAD:index.html`）。
2026-11-24 10:53（擂台对决时收掉右上角目标面板和一键服丹条，见 [[arena-duel]]）：`gh-pages` 快进推到 `96a278a`（pck 24,035,492 字节，约 20 秒生效），底是 `0a086d0`，只换 scripts/hud.gdc、scripts/hall_pills.gdc；源码没提交，记录 `_tasks/deploy_records/gh-pages_96a278a_from_0a086d0.patch`。**hud.gd 线上 ≠ 工作区**：工作区多了测试专项没上线的 BUG-01 那四行（`_open_abode` 里 `_switching` / `level` 的判断）——去掉这四行编出来才和线上 md5 一致，上线的那份 = 线上源码 + 我的改动（没把 BUG-01 带上去）；hall_pills.gd 线上 = 工作区。`0a086d0` 的 index.html 里 fileSizes 写的 pck 大小是旧的（24034756，实际 24026900，只影响进度条），我这版改成了实际大小。验证：探针页 `--qa-arena --touch`（网页里自己打一场 AI 陪练，约 140 秒，结束标记「[arena] qa 完」）0 个 SCRIPT ERROR；探针副本加了定时截图（环境变量 SHOT_DIR / SHOT_MARK，`Page.captureScreenshot`），调试端口 9431；launch.json 的 `xian-web-duelhud`（8861，目录 `C:/Users/chenyahan/xian_web_duelhud`，用完已停）。

2026-11-24 11:15（坠魔谷谷底魔雾站在顶面上，见 [[level-solid-collision]]）：`gh-pages` 快进推到 `f10ee8a`（pck 24,049,540 字节，html 约 1 分钟、pck 约 5 分钟后线上才换过来——大文件各节点缓存不同步，`curl -sI` 多试几次），底是 `96a278a`，只换 scripts/block_world.gdc、scripts/solid_selftest.gdc（两个改前版本编出来都和线上 md5 一致）；记录 `_tasks/deploy_records/gh-pages_f10ee8a_from_96a278a.patch`。小工程在草稿 `arena_dep/before5|after5`，探针页 `probe_cloud.html`（`--qa-solid --cloud --quick --touch`，约 190 秒），launch.json 的 `xian-web-solid`（8819，用完已停）。
2026-11-24 11:45（手机内存，见 [[web-memory-budget]]）：`gh-pages` 快进推到 `8d3a622`（pck 24,049,828 字节，约 40 秒生效，html / js / pck 逐字节一致），底是别的会话 11:15 推的 `f10ee8a`（我验证到一半线上动了两次：96a278a → f10ee8a，每次都重新叠）。换 audio_director / hub_hall / hub_arena / meadow_level 四个 .gdc，**project.binary 加了一项设置、index.js 改了一处**（这两样以前的部署都没动过）。新工具 `_tasks/web_mem/pck_patch.py`：以线上包为底，`--from <小工程的 pck> <包内路径…>` 换脚本、`--raw 路径=文件` 换任意一项、`--setting 名=整数` 直接改 project.binary 里的项目设置（ECFG 格式），其余字节不动。hub_hall 的线上源码仍然 = 工作区版去掉 occl_fn 三段（这次的 PLAQUE_FS 改动两边都有）。记录 `_tasks/deploy_records/gh-pages_8d3a622_from_f10ee8a.patch`；本地服务 launch.json 的 `xian-web-hitch`（8767，目录 `C:/Users/chenyahan/xian_web_hitch`，里面 live_* / fix* / final 是各版对照包），用完已停。源码没提交。

2026-11-24 17:50（云梦山云海站在顶面上，见 [[level-solid-collision]]）：`gh-pages` 快进推到 `28be5d1`（pck 24,049,828 字节、和上一版同大小，html 不用动；推完第一次下载就已经是新包），底是 `8d3a622`，只换 scripts/block_world.gdc；源码没提交，记录 `_tasks/deploy_records/gh-pages_28be5d1_from_8d3a622.patch`。
**block_world.gd 线上 ≠ 工作区**：工作区 13:53 被搜打撤重构的会话加了 `_setup_content` / `_want_sea` / `_key_ok` 钩子（没上线），所以进包的是「线上那份源码只改一行」，存了一份在 `_tasks/backup_20261124_cloud/block_world_deployed_28be5d1.gd.bak`——下次叠 block_world 拿它当改前版本（改注释行数会让 .gdc 行号变，别动行数）。
同一天下午工作区（重构进行中）跑 `--raid-shot --raid-move` 数字是坏的（上台阶升 0 米、不跳顶三米墙升 3 米），线上包同一个自检正常：要验证线上改动就用发布模板 + 叠好的 pck 跑新旧对照，别拿工作区当基准。`git archive` 出来的文本文件会被换成 CRLF，要线上原字节用 `git show FETCH_HEAD:文件`。

2026-11-24 约 21:45（搜打撤 PvP 重构核心框架 + 评审修复 + UI 会话界面换皮，见 [[extraction-pvp-pivot]]）：`gh-pages` 在 `28be5d1` 上接 `e2b0be9`，整包导出（pck 24,049,828 → 30,291,168），导出后重打 index.js 的 getAudioBuffer 补丁（和线上逐字节一致）；记录 `_tasks/deploy_records/gh-pages_e2b0be9_from_28be5d1.txt`。源码没提交。
**新坑：网页发布版里碰「已释放的对象」会把整个页面弄崩**（`RuntimeError: table index is out of bounds` / `function signature mismatch`，wasm 里调到野函数指针），桌面编辑器版只报一行 previously freed。
排查法：`--export-debug "Web"`（调试模板 web_nothreads_debug.zip 已装）导一份，同样的探针在浏览器里会打出 `SCRIPT ERROR: Cannot call method 'x' on a previously freed instance`，就知道是哪段脚本。
这次是自检脚本在结算 4.5 秒自动回主城、管理器被收掉之后还在取值（浏览器跑得慢才撞上），游戏代码本身没有。web_probe 原版把异常截到 600 字、看不到 description —— 我的副本改成先打 `exception.description`、遇到 `<exception>` 就收尾。
整包导出前的补字三步（2026-11-24 起）：`python -I _tasks/ui_kit/font_title_patch.py --patch`、`font_check.py --patch`、（UI 会话加的网页毛笔字体）`font_brush_subset.py --write`，再 `--headless --import`；导出后 `patch_index_js.py`。

2026-11-24 21:5x（网页 / 手机毛笔字体，见 [[meta-ui-overhaul]]）：`gh-pages` 快进推到 `5ec8436`（pck 31,045,452 字节，约 46 秒生效，html / js / pck 逐字节一致），底是搜打撤重构会话 21:40 整包推的 `e2b0be9`
（重构版第一次上线：英雄 / 搜打撤 / 新主城界面都在里面；它的 index.js 带 `_tasks/web_mem/patch_index_js.py` 的补丁，整包重导后要重打）。
只换 scripts/ui_style.gdc、加字体两项、uid_cache 追加 1 项；记录 `_tasks/deploy_records/gh-pages_5ec8436_from_e2b0be9.patch`。
**网页发布版里「RuntimeError: table index is out of bounds / function signature mismatch」多半是脚本碰了已经释放的对象**（发布模板不查已释放实例，
桌面调试版同样情况只报 previously freed）：这天重构包在浏览器里「撤离后崩」查了一晚，最后是自检脚本在关卡自动退出（结算 4.5 秒后）之后还在用 mgr，
和渲染 / 界面换皮无关。查法：先比崩和没崩的几轮日志里步骤的先后顺序和时间差，再怀疑渲染；并行跑几个探针会让加载变慢、把这类先后顺序问题逼出来。
做对照实验时留意别的变量（那次「退回旧皮就不崩」其实只是那一轮加载快）。
同晚 22 点前搜打撤会话又在我的 `5ec8436` 上推了 `3e88abc`（hud.gd 新号引导文案 + 重新裁的毛笔字子集）：两个会话轮流推，叠包前一律先 `ls-remote` 看线上是谁的提交、以它为底。

2026-11-25 01:10（TSB 式英雄格斗，见 [[tsb-pvp-rework]]）：`gh-pages` 快进推到 `8bfd881`（底 `3e88abc`），工作区整包导出，pck 31,825,904 字节，约 45 秒生效；提交里只有 index.html + index.pck（index.js 打过补丁后和线上逐字节相同）。提交前 `git -c core.autocrlf=false add`，不然 js / worklet 会被当成改了行尾。无界面 Edge 探针用自己的调试端口副本（9431）、本地服务 launch.json 的 `xian-web-tsb`（8881）。

2026-11-25 凌晨第二次（觉醒演出：分镜 + 黑白漫画冲击帧，见 [[tsb-pvp-rework]]）：`gh-pages` 快进推到 `4bf89f9`（底 `8bfd881`），整包导出，pck 31,842,552 字节，约 50 秒生效。
网页探针里量「某个演出有没有演完」别只看按下后两秒：浏览器里头一回用到的东西那一帧可能就卡两三秒（主城里第一次觉醒就是），要看后面的步骤和有没有 SCRIPT ERROR。

2026-11-25 上午（剑修第三轮 + 对拳开场时停，见 [[tsb-pvp-rework]]）：`gh-pages` 快进推到 `7045d2c`（底 `4bf89f9`），整包导出，pck 31,883,660 字节，45 秒内生效。探针里 `--tsb-show` 不等主城预热跑完就开打，头一招的耗时会把预热算进去（看 `[warm] hall` 那行在哪）。
2026-11-25（攒气 / 觉醒的灵气波动 + 一线天飞远，见 [[tsb-pvp-rework]] 第四轮）：`gh-pages` 快进推到 `718a7a0`（底 `7045d2c`），整包导出，pck 31,897,360 字节，40 秒内生效。
2026-11-25（苍鸿蓄力光刀 / 血刃 + 刀光对冲 + 碎块停留缩短，见 [[tsb-pvp-rework]] 第五轮）：`gh-pages` 快进推到 `9264367`（底 `718a7a0`），整包导出，pck 31,925,712 字节，40 秒内生效。导出前的 `--import` 有一次退出时段错误（重跑正常，导出不受影响）。

2026-11-25 21:2x（主干和搜打撤解耦，见 [[extraction-pvp-pivot]]）：源码 `adac15f` 整包导出，`gh-pages` 在 `9264367` 上接 `ec3593b`（pck 31,925,712 → 31,373,296）；无界面 Edge 跑 `--hub-shot --touch` 和 `--level-test desert --touch`（21/21）都是 0 SCRIPT ERROR；html / js / pck 和线上逐字节一致。extraction-pvp 分支不部署。记录 `_tasks/deploy_records/gh-pages_ec3593b_from_9264367.txt`。

2026-11-30 07:05（启灵抽卡 3D 星界，见 [[draw-3d-stage]]）：`gh-pages` 快进推到 `75f16a2`（底 `9ce7421`，pck 43,617,460 → 43,761,504）。带新脚本 / 着色器 / 贴图的叠包不用整包导出也行：小工程里放脚本（连 .uid）、着色器、贴图和它的 .import，先 `--import` 再 `--export-pack`，`_tasks/realm_halo/pck_overlay_del.py` 按前缀规则新增 + `uid_cache` 合并。这台机器从 GitHub Pages 下 43 MB 的包那天只有几 KB/s：改成比远端分支里的文件（`git show FETCH_HEAD:index.pck | md5sum`）+ 线上的 content-length。

2026-11-30 11:02（传承碎片五品阶）：`gh-pages` 快进推到 `5d0171a`（底 `861c268`，pck 43,938,244 → 43,955,220）。工作区里启灵 3D 第二轮正在改（draw_stage / 两个着色器 / 卡背和新贴图），整包导出会带上没验证的东西，所以改成以线上包为底只叠 12 项（记录 `_tasks/deploy_records/gh-pages_5d0171a_from_861c268.txt`）。**整包导出后先 pck_diff，看到不在任务里的改动先查是谁在改。** 推送 HTTP 408 时加 `-c http.version=HTTP/1.1 -c http.postBuffer=524288000 -c http.lowSpeedLimit=0` 重推。网页探针页传参数要写 `"args":["--", ...]`，少了 `--` 游戏收不到。

2026-12-01 晚 法诀 + 功法大世界掉落：`aca9884`（整包，pck 45,838,928），记录 `_tasks/deploy_records/gh-pages_aca9884_full_from_7bef15f_plus_worktree.md`。
web_probe.py 现在把异常说明（`exception.description`）写在 `<exception>` 后面（原来只截 JSON 前 600 字，看不到是什么错）。
**网页版偶发 wasm 崩溃**：「Uncaught」+ index.js 第 420 列（说明是 table index is out of bounds / function signature mismatch），11-24 的探针日志里就有，12-01 四次里出一次（第二次进图后）；没查根因。

**12-02 教训：整包导出前先看 `git log origin/gh-pages`**——别的会话会在线上包上叠包（只换几个 .gdc），而它们的源码常常没提交。
我从主干干净工作树整包导出推了 `bb0bdd5`，把地形重构 / 按等级开放 / 传承立体卡（0dbaa57、1e47e2d、bbae67b、250ea4b）盖掉了约十分钟；
改成以线上最新包为底、`_tasks/realm_halo/pck_overlay_del.py` 只换我的 `scripts/fajue/fj_proj.gdc` 修好（`9b2456f`）。
**规矩：上次我部署之后 gh-pages 有别人的提交 → 一律叠包（底 = 线上最新），不整包。**
2026-12-03 15:20 万仙斗法场 `d9257ed`（底 3277c44，叠包；做到一半线上从 17fd789 变成 3277c44，hub_hall 按新底重做），见 [[brawl-level]]。叠包小工具（逐块套 git diff 到线上源码的 apply_hunks.py）做法写在 `_tasks/deploy_records/gh-pages_brawl_from_17fd789.txt`。 干净工作树里 `--import` 会在补字字体上崩（139），把工作区的 assets/fonts 拷过去就好。
2026-12-03 19:3x 万仙斗法场第三轮 `bf32953`（底 8a593e6，叠包 15 项；线上 main = 工作区去掉 --fj-chip / --fj-wpage 两行、**LF**（不是 9425145 记录里写的 CRLF，三种都编了比 md5 才对上）），见 [[brawl-level]]。PowerShell `Start-Process -ArgumentList` 里带空格的参数会被拆开（web_probe 的结束标记写成一个词）。
2026-12-07 20:3x（用户：「推送所有本地变更，然后部署网页端，网页端部署也要常驻雷神，满级，永久时间」）：源码 raid-block-world 推到 `cd9a43c`（工作区全部入库），`gh-pages` 整包推 `eec9c6b`（pck 56,724,476），记录 `_tasks/deploy_records/gh-pages_eec9c6b_full_from_a0ec78f.txt`。
**网页正式页面（没带启动参数）默认送雷神满级满觉醒 + 永久 + 传承各品阶开放**：`inherit_defs.web_default()` / `cmd_args()`；带参数的探针页不受影响。以后整包导出照样带着它，用户要撤再改。
线上 index.js 早就是没打 getAudioBuffer 补丁的版本（304c6a52，至少 25 个版本没变）：整包导出后直接沿用线上 js，别再跑 patch_index_js.py 改它。
2026-12-07 23:1x（镇岳花样档按境界走：炼虚起缩地 / 化神绕背瞬步 / 分身 / 乱舞恢复）：`gh-pages` 整包推 `c72e257`（底 eec9c6b，pck 56,728,752），记录 `_tasks/deploy_records/gh-pages_c72e257_from_eec9c6b.txt`；源码没提交。gh-pages 工作树检出后 js / worklet 会被换成 CRLF 显示成改动：只 `git -c core.autocrlf=false add index.pck index.html`。

2026-12-08 凌晨（雷神宙斯六项 + 手机网页肩后雷矛看不见，见 [[inherit-leishen-zeus]]）：`gh-pages` 整包推 `18bc92b`（底 c72e257，pck 56,746,640），记录 `_tasks/deploy_records/gh-pages_18bc92b_from_c72e257.txt`；源码没提交。网页探针能把走查截图转 base64 打进控制台（lz48_look 的 `[b64]` 行，scratchpad dec_b64.py 解），网页上的画面问题可以直接看图。**网页（兼容渲染器）instance uniform 会串位：常驻光效别靠它。**

2026-12-08 晚（传承 / 法诀圆润版）：`gh-pages` 叠包推 `6deb3d0` → `4caee1c`（底 = 别的会话的 9caea5a），记录 `_tasks/deploy_records/gh-pages_6deb3d0_from_9caea5a.txt`。**网页点界面截图**：`_tasks/web_probe/web_click_probe.py`（已改成截图 fromSurface + 等 6 秒：重场景回包要 ~10 秒，原来收不到）；主城在无界面 Edge 里约 140 秒才载完；`--touch --inherit-max` 下「传承」徽章在画布 vclick (374, 60, "R")。内置浏览器面板没显示时不出帧，截不了 WebGL 页。
