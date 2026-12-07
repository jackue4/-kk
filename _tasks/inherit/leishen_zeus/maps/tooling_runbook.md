# 雷神宙斯（leishen_zeus）· 走查 / 拍片 / 双开 PvP / 脚手架 / 运行命令手册

> 只读梳理，2026-12-07。结论都带出处（文件:行号）。没运行 Godot、没改任何已有文件；只跑过 `new_inherit.py --list` 和 `<id> --dry`（只打印、不写盘）。
> 读的人照这份写代码 / 跑命令，不用再回头翻 `tsb_show.gd`（3436 行）和 `inh_pvp.gd`（809 行）。

目录：0 速查 · 1 命令手册 · 2 tsb_show 工具函数 · 3 walk 模板与断言格式 · 4 双开 PvP · 5 脚手架 · 6 机器限制 · 7 部署现状 · 8 对雷神传承意味着什么 · 9 没查清的

---

## 0. 速查（先看这一屏）

```bash
GODOT="D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe"   # 控制台版：有 stdout / stderr
GODOT_GUI="D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64.exe"       # 窗口版：给用户试玩
P="D:/GodotProjects/修仙游戏"
RUN="$P/_tasks/inherit/leishen_zeus/tools/gpu_run.py"                 # 显卡排队（本传承专用，已存在）
```

| 事实 | 值 | 出处 |
|---|---|---|
| 名录现状 | 48 枚，下标 0..47；**没有 leishen_zeus** | `scripts/inherit/inherit_defs.gd:25-74`；`new_inherit.py --list` 实跑 48 行 |
| 追加到名录末尾后的下标 | 48 | 同上 |
| 招式 / 姿势 / 走查前缀 | `lz48_`（拼音首字母 l+z + 下标） | `new_inherit.py:50-52` `px_of` |
| kit 节点名 | `LeishenZeusKit` | `new_inherit.py:55-56` `node_of` |
| 联机画面号段 | 2440 ~ 2469（1000 + 30 × 48，共 30 个号） | `inherit_defs.gd:380-386` `fx_range` |
| 状态位里的下标 | 第 8~13 位存「下标 + 1」= 49（6 位，最大 63，装得下） | `inh_pvp.gd:729, 798` |
| 品阶表 | `TIERS` 只有 5 档（0 凡 … 4 神）；脚手架的 `TIER_NAMES / TIER_COL / TIER_UI` 也只有 5 项 | `inherit_defs.gd:13-19`；`new_inherit.py:25-27` |
| 走查入口 | `-- --tsb-show=yujian --tsb-only=<标签,…> --touch` | `main.gd:338`；`tsb_show.gd:96-218` |
| 走查日志 / 截图 | `<前缀>_out.txt`、`<前缀>_err.txt`；`_shots/preview/tsb_<英雄id>_<snap 名>.jpg`（960 宽） | `run_hidden.py:31`；`tsb_show.gd:83-89` |
| 判 PASS | out 里 `[tsb]` 行没有 `FAIL`、有 `[tsb] 结束`；err 里 0 个 `SCRIPT ERROR`（干净的基线 err 是 0 行） | 见 1.3 |
| 测试存档 | 带任何非游玩参数（`--` 开头、不在 `--touch / --warm / --sliced / --keep-profile` 里）就用 `user://xiuxian_profile_selftest.json`，每次开机清空 | `raid_profile.gd:41, 50-60, 105-111` |

---

## 1. 命令手册（Windows / Git Bash；工作目录不保留，一律写绝对路径或先 `cd "$P" &&`）

### 1.0 两条跑法：优先 `gpu_run.py`

`_tasks/inherit/leishen_zeus/tools/gpu_run.py`（2026-12-07 09:57 已在，163 行）= 给 `run_hidden.py` / `run_inh_pvp.py` 套一把全局文件锁（`_shots/.gpu_queue/gpu.lock`，msvcrt，进程退出自动放），一次只起一个出画面的 Godot，跑完自己汇总。

```
走查 / 自检：python -I "$RUN" <日志前缀> [--res=1280x720] [--gl] [--fps=24] [--timeout=420] -- <游戏参数…>
小样脚本：   python -I "$RUN" <日志前缀> --raw [--res=…] [--gl] [--timeout=…] -- <godot 自己的参数…>
双开 PvP：   python -I "$RUN" --pvp <run_inh_pvp 的参数…>
```
- `--gl` = `--rendering-method gl_compatibility`（游戏参数里自己再带 `--touch`）；`--fps=N` = `--max-fps N`；`--timeout` 秒，到点连进程树杀（默认 420，整套走查给 900；`--pvp` 固定 1500）。
- `--` 前面只认上面这几个选项，别的会报「不认识的选项」退出 3。要传别的引擎参数（`--disable-vsync`、`--audio-driver Dummy`）用 `--raw`：`python -I "$RUN" _shots/x --raw -- --disable-vsync --max-fps 60 -- --tsb-show=yujian …`（第一个 `--` 之后原样交给 Godot）。
- 日志前缀可以写相对路径（脚本自己拼成工程下的绝对路径）。
- 跑完打印：用时、out 里含 `[tsb] [lz] [inhpvp] [m1] [fan3c] [lab] RESULT` 的行（最后 120 行）、err 里 `SCRIPT ERROR / Parse Error / Lambda capture` 条数和前 6 条。
- 退出码：0 = 没有 SCRIPT ERROR 且没有 FAIL 行；1 = 有；2 = 超时被杀；3 = 用法不对。
- 不经它的等价原始命令（**会绕过排队，别用，除非确定没人在跑**）：`cd "$P" && python -I _tasks/trailer/run_hidden.py . _shots/<标签> --resolution 1280x720 [引擎参数] -- <游戏参数>`。

`run_hidden.py`（`_tasks/trailer/run_hidden.py`，49 行）做的事：真窗口（headless 只有 dummy 渲染器拿不到画面）+ `SW_HIDE` + `--position -30000,-30000`，每 50 毫秒把这个进程的顶层窗口再藏一遍；stdout → `<前缀>_out.txt`，stderr → `<前缀>_err.txt`；**1200 秒兜底杀进程**（脚本报错卡住不会自己 quit）；末尾打印 `exit <码> window was visible at some point: <bool>`。Godot 路径写死在第 8 行。

### 1.1 编译检查（headless，不出画面、不占显卡、不用排队）

```bash
# a) 单文件语法 / 类型，一个几秒。PASS = 没有输出
for f in def kit poses look walk; do
  "$GODOT" --headless --path "$P" --check-only --script res://scripts/inherit/leishen_zeus/${f}_leishen_zeus.gd 2>&1 | grep -E "SCRIPT ERROR|Parse Error|^ERROR"
done; echo checked

# b) 载入检查（约 10~20 秒）。PASS = 最后一行 [check] bad=0、没有 FAILED
"$GODOT" --headless --path "$P" -s res://_tasks/tsb/check_load.gd -- \
  inherit/leishen_zeus/def_leishen_zeus inherit/leishen_zeus/kit_leishen_zeus inherit/leishen_zeus/poses_leishen_zeus \
  inherit/leishen_zeus/look_leishen_zeus inherit/leishen_zeus/walk_leishen_zeus 2>&1 | grep -E "FAILED|不存在|bad=|SCRIPT ERROR|Parse Error"

# c) 开机冒烟（约 10~30 秒）。PASS = 没有输出
"$GODOT" --headless --path "$P" --quit-after 30 2>&1 | grep -E "SCRIPT ERROR|Parse Error|SHADER ERROR"
```
- 工程把 GDScript 警告当错误（memory xiuxian-godot-workflow）：`var x := weakref(...)` 这类推断不出类型的也算编译失败。
- check_load 的额外参数 = `res://scripts/<参数>.gd`（`_tasks/tsb/check_load.gd:14-18`）。**它的传承核对循环跳过名录里 def 为空的条目**（`check_load.gd:79-80`）—— 按约定路径放的传承（雷神就是）只验「脚本载得进来」，招式的 seq / next、awake_move 在不在表里它不查。
- **`const DEF` 里调了方法（`Color.darkened()` 之类）`--check-only` 和 check_load 都查不出**，吃下去那一刻才报 "isn't a constant expression"、kit 换不上（`framework.md` 第十节）。**走查是唯一可靠的检查。**
- 脚本编译失败时隐藏窗口进程不会自己退出（等 1200 秒 / gpu_run 的 timeout）：出画面的测试前先过 a)。

### 1.2 导入（新加了 .gd / .gdshader / 贴图 / 模型 / 音效之后）

```bash
"$GODOT" --headless --path "$P" --import        # 约 20 秒 ~ 2 分钟；给新脚本登记 .uid、给资源生成 .import
```
- 偶尔退出时段错误（退出码 139），重跑一遍就好（`SKILL.md:70`；memory web-mobile-deploy）。
- 判成功：`git -C "$P" status --short scripts/inherit/leishen_zeus assets/inherit/leishen_zeus` 里每个 .gd 旁边有 `.gd.uid`、每个资源旁边有 `.import`。
- 切过分支后贴图导入缓存不跟着换（memory branch-switch-import-cache）：整包导出前查 source_md5。本任务一直在 `raid-block-world`，一般碰不到。

### 1.3 走查（试剑台白格子地，默认）

```bash
# 单标签（约 40~70 秒，其中 --touch 的载入预热 9~15 秒）
python -I "$RUN" _shots/lz_e -- --tsb-show=yujian --tsb-only=lz48_e --touch

# 整套（十来个标签约 2~2.5 分钟；给 900 秒超时）
python -I "$RUN" _shots/lz_all --timeout=900 -- --tsb-show=yujian \
  --tsb-only=lz48_look,lz48_3c,lz48_m1,lz48_cs,lz48_e,lz48_z,lz48_q,lz48_r,lz48_chain,lz48_aw,lz48_end,lz48_net --touch

# 兼容渲染器（手机 / 网页那套）再跑一遍
python -I "$RUN" _shots/lz_all_gl --gl --timeout=900 -- --tsb-show=yujian --tsb-only=<同上> --touch

# 低帧率（手机网页常年 ≤ 30 帧；quality-bar.md:48 要求 24 帧也全过）
python -I "$RUN" _shots/lz_all_24 --fps=24 --timeout=900 -- --tsb-show=yujian --tsb-only=<同上> --touch

# 沙地 / 草地（白格子地 = 不加 --tsb-level）
python -I "$RUN" _shots/lz_sand  --timeout=600 -- --tsb-show=yujian --tsb-level=desert --tsb-only=lz48_look,lz48_film --touch
python -I "$RUN" _shots/lz_grass --timeout=600 -- --tsb-show=yujian --tsb-level=mulan  --tsb-only=lz48_look,lz48_film --touch
```
- 实测耗时（看老日志的建 / 改时间）：紫电 11 个标签 122 秒（`_shots/zs22_w10_out.txt`）；踏云 look + film 在草地 / 沙地各 52 / 53 秒；化龙 + 佛掌回归 47~93 秒。
- **日志**：`_shots/<标签>_out.txt`（`[warm]`、`[tsb]`、`[shot]` 行）、`_shots/<标签>_err.txt`。**截图**：`_shots/preview/tsb_yujian_<snap 名>.jpg`（只看这里的 jpg，别读 `_shots` 下的 PNG）。
- **判 PASS**：① out 里每条 `[tsb] … PASS/FAIL` 都是 PASS、汇总行 `[tsb] lz48 总 PASS`；② 有 `[tsb] 结束`（没有 = 中途崩了 / 卡住被杀）；③ err 里 0 个 `SCRIPT ERROR`（干净基线的 err 是 **0 行**：`tb44_grass / fzreg2 / zs22_w10 / m1_probe` 都是）；④ gpu_run 退出码 0。tsb_show 自己总是 `quit()` 退出码 0（进不了图才是 1，`tsb_show.gd:138, 218`），所以别看进程退出码判走查。
- 计时类断言在机器忙时会抖：「抖的那条复跑一遍再判」（`SKILL.md:125`）。

走查的全部开关（`tsb_show.gd:103-115, 155-158`；都是 `--` 后面的游戏参数）：

| 开关 | 作用 | 出处 / 注意 |
|---|---|---|
| `--tsb-show[=id]` | 挂走查探针；id = 招式表 id：`yujian`（= 拳 / 镇岳，缺省）、`canghong`（= 剑 / 苍鸿） | `main.gd:338, 349-367`；`hero_defs.gd:47-56` |
| `--tsb-only=a,b,c` | 只跑这些标签。含任何传承标签（`FRUIT_TAGS` 或各 walk 的 `TAGS`）时先把化龙摆成满级满觉醒、再依次跑化龙条目 → 佛掌 walk → 各约定路径的 walk | `:104-105, 152-153, 207-213, 637-641` |
| `--tsb-level=desert\|mulan\|lab` | 进关卡里走查：沙海古墟（沙地）/ 木兰草原（草地）/ 天工秘所。会 `level_ui.mode = "solo"`、**强制 `set_realm(3)` 元婴**、进图后往前走 `_walk` 米再摆桩 | `:127-146`；`main.gd:82-85, 938` |
| `--tsb-walk=N` | 进图后离出生点往前多远摆木桩（默认 24） | `:114-115` |
| `--tsb-air` | 三个木桩换成浮空桩（`kind = 1`，离地 2.2 米，**能被打飞**） | `:106-107, 167-173` |
| `--tsb-side` | 侧面机位：每帧 `cam.yaw = _yaw0 + 1.2; cam.pitch = -0.1` | `:108-109, 49-52` |
| `--tsb-realm=N` | 第 N 个境界下走查（0 炼气 … 7 大乘）；试剑台默认是测试档的炼气（日志里「基数 8」），进关卡是元婴（「基数 26」） | `:155-158` |
| `--tsb-input` | tsb_show 自带的 `_skill / _awaken / _chain_press` 走真实按键动作（对 walk 文件没影响） | `:110-111, 357-361` |
| `--tsb-dump` | 打印「人和镜头之间」的可见几何（查谁没收掉） | `:2063-2099` |
| `--touch` | 手机档画质 + 触屏层 + **开机走载入预热**（tsb_show 会等 `Warm.done`，原生 9~15 秒） | `main.gd:122-128`；`tsb_show.gd:120-125` |

渲染三档怎么组合：不带 `--touch` = 桌面档（不预热，头一回用的着色器现编会卡）；`--touch` = 手机画质档 + Forward+；`--gl` + `--touch` = 手机 / 网页那套。**画面类改动桌面档和兼容渲染器都要跑**（memory web-renderer-color-space）。

关卡里走查的坑：`_park` 在关卡模式给主角 3 秒无敌（`tsb_show.gd:260-261`）→「主角挨打」类断言在沙地 / 草地会挂（佛掌 worker_v2.md:47 踩过）；地形有台阶时位移类断言也会变（玄铁 DESIGN:234）。**沙地 / 草地主要用来看画面（look + film），机制断言以试剑台为准。**

显示器关着 / 锁屏时，开着垂直同步的隐藏窗口会被压到 1 帧 / 秒（`_tasks/inherit/fix2_run.sh:9-10`）：无人值守跑用 `--raw -- --disable-vsync --max-fps 60 -- <游戏参数>`。

### 1.4 逐帧总览拼图（每招一条连拍 + 下面一条同类招的标杆）

```bash
cd "$P" && python -I _tasks/inherit/tayun_bu/film_sheet.py lz48 _tasks/inherit/leishen_zeus/preview [src 目录]
```
- 读 `<src>/tsb_yujian_lz48_film_<招>_<nn>.jpg`（src 缺省 `_shots/preview`），每个 `<招>` 出一张 `sheet_lz48_<招>.jpg`（4 列 × 480×270，最多均匀抽 8 帧），打印生成的路径；秒级。
- **文件名里的 `tsb_yujian_` 是写死的**（`film_sheet.py:58-62`）：拍片必须用 `--tsb-show=yujian`；用 canghong 拍的它找不到。
- 标杆行（`REF`，`film_sheet.py:39-50`）：`<招>` 叫 `e / z / q / r / ar / end / aq / swing / swing_rel / step0` 时自动在下面贴化龙 / 佛掌 / 熔岩 / 飞瀑的同类连拍（要 `_shots/preview` 里还留着那些帧，找不到就跳过）。
- **各档的图互相覆盖**（试剑台 / 沙地 / 草地 / gl 都写同一批 `tsb_yujian_lz48_*` 文件名）：每跑完一档先把 `_shots/preview/tsb_yujian_lz48_film_*.jpg` 拷到自己的目录（如 `_tasks/inherit/leishen_zeus/preview/sand/`），再用第三个参数 src 指过去拼。
- `_tasks/trailer/sheet.py`（15 行）是另一回事：只拼 `_shots/trailer/f_*.jpg`（`--trailer` 录的 30 帧序列），`python sheet.py <起始秒> <结束秒> <步长帧> <输出名>` → `_shots/preview/<输出名>.jpg`（2 列 640×360，左上角标秒数）；走查连拍用不上。
- 通用的还有 `_tasks/inherit/sheet.py`（只认 `inh_ui_<case>_<n>.jpg`，界面演出用）。
- 依赖：Python 3.14.2 + PIL 12.2.0 + cv2 5.0.0（本机已装，实测 import 通过）。

### 1.5 双开真联机 PvP（细节见第 4 节）

```bash
python -I "$RUN" --pvp leishen_zeus                      # 全剧本，约 3~5 分钟（紫电 20 步实测 123 秒）
python -I "$RUN" --pvp leishen_zeus --only=m1,e --shots  # 只跑两步 + b 每步拍一张
python -I "$RUN" --pvp leishen_zeus --gl --tag=lz_gl     # 手机渲染那套
```
- 日志 `_shots/inhpvp_<标签>_a_out.txt / _a_err.txt / _b_out.txt / _b_err.txt`，报告 `_shots/inhpvp_<标签>.md`，b 的截图 `_shots/preview/inhpvp_<标签>_<两位步号>_<步名>.jpg`。
- 判 PASS：`[inhpvp] a RESULT PASS` 和 `[inhpvp] b RESULT PASS` 都在、两边 0 个 `SCRIPT ERROR`，末行 `总结：PASS`，退出码 0。

### 1.6 化龙 + 佛掌回归（动过任何共用文件就跑）

```bash
python -I "$RUN" _shots/lz_reg -- --tsb-show=yujian --tsb-only=fruit,fe,fz,fq,fr,fawk,far,fz_e,fz_z,fz_r --touch
```
- 约 50~95 秒。PASS = 0 条 FAIL、`[tsb] fz 总 PASS`、0 SCRIPT ERROR（`SKILL.md:97`）。
- 基线：最近一次看得到的是 12-03 00:55 `_shots/fzreg2_out.txt` 全 PASS；前一分钟的 `fzreg_out.txt` 里 `fz_e ① 三段` 抖过一次 FAIL。12-03 换三把武器、12-04 剑改刀之后有没有人再跑过，没查到 → **开工前先跑一遍留基线**（见第 9 节）。

### 1.7 M1 自检 / 3C 自检（共用接口的回归；动了 air_melee / player / camera_rig / touch_controls 就跑）

```bash
python -I "$RUN" _shots/lz_m1probe  -- --m1-test --touch       # 约 30 秒；11 条 [m1] PASS/FAIL，末行「[m1] 结果 N PASS / 0 FAIL」
python -I "$RUN" _shots/lz_3cprobe  -- --fan3c-test --touch    # 约 40 秒；每条 [fan3c] PASS/FAIL，末行「[fan3c] 结果 N PASS / 0 FAIL」
```
- 这两个探针自己 `quit(1 if fails > 0 else 0)`（`m1_selftest.gd:215`、`fan3c_selftest.gd:82`），run_hidden 末行的 `exit <码>` 可以当判据。
- 登记在 `main.gd:344-345` 的探针表里；脚本在 `_tasks/` 下（不进网页包）。
- `--m1-test` 验的：不写钩子 = 英雄 M1 原样 · `m1_chain` 近战表顶替 · 远程表（`proj / root`）远处原地出手 · `m1_press` 接管 / 按住不转蓄力 / `m1_release` · 觉醒换表 / 撤表 · 换回英雄 kit 复原（`m1_selftest.gd:114-211`）。
- `--fan3c-test` 验的：`drive_move`（空战 / 地面 / 不自动落地 / `land_now`）· `jump_press` · `blink_press`（接走 = 不位移不扣次数；不接 = 照常闪）· `cam_req` 各量平滑到位 / 回位 / focus / follow · 触屏 `btn_text / btn_act` · 第 18 位隐身（`fan3c_selftest.gd:87-272`）。

### 1.8 传承数据层 / 界面回归（只有改了名录 / 品阶才需要）

```bash
"$GODOT" --headless --path "$P" -s res://_tasks/inherit/sim.gd 2>&1 | grep -E "FAIL|\[inh-sim\]"   # 末行 [inh-sim] bad=0（上次记录 179 项）
cd "$P" && bash _tasks/inherit/fix2_run.sh desk hub codex grow cards     # 界面自检：一次只开一个隐藏窗口；每个 case 一行 "== desk <case>: 0 fails; 0 script errors"
```
sim.gd 的存档改到 `user://xiuxian_profile_inhsim.json`，不碰玩家的档。fix2_run.sh 不走 gpu_run 的锁，跑之前确认没别的测试在跑。

### 1.9 开游戏窗口给用户试（PowerShell）

```powershell
Start-Process "D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe" -ArgumentList '--path','"D:\GodotProjects\修仙游戏"','--','--inherit-grant=leishen_zeus:30:4:99'
```
- `--inherit-grant=<id>[:lv[:aw[:cnt]]]`（`inherit_store.gd:1100-1114`）：熟练 Lv30、觉醒 4/4、99 份，能用就设成本命。可以写几个。同族：`--inherit-max`（化龙满级满觉醒）、`--inherit-mats=<n>`、`--inherit-draws=<n>`。
- 判成功：stdout 里 `[inherit] 自检开关：grant leishen_zeus Lv30 aw4 ×99 ok`（`main.gd:131-133`）。**末尾是 `unknown` = 名录里没有这个 id**（`grant` 第一行 `if not Defs.has(id): return false`，`inherit_store.gd:1074-1076`）。
- 带了这个参数 = 测试模式：用测试存档、每次开机清空（境界回炼气）；不碰正式档。
- 进游戏后：桌面 X = 吃传承（`main.gd:687`），触屏「果」。
- 项目规矩：每轮改完都要把游戏窗口开起来给用户试（memory launch-game-after-work）。用户在玩的时候别跑隐藏窗口自检（见第 6 节）。

---

## 2. tsb_show 给 walk 用的工具（`scripts/tsb_show.gd`）

walk 拿到的 `show` 就是 tsb_show 节点（下面记作 `s`）。walk 里一律 `s.call("名字", …)` / `s.get("字段")`。

### 2.1 字段（`:20-32`）

```gdscript
var m: Node                  # main（m.get("touch") 触屏层、m.get("_hall_root") 试剑台根、m.get("level") 关卡、m.get("cam")）
var arg := ""                # --tsb-show= 后面的英雄 id
var player: Player
var dummies: Array = []      # 3 个 EnemyDummy：[0] 左、[1] 正中、[2] 右
var hid := "yujian"          # 截图文件名里的英雄 id
var _only: Array = []        # --tsb-only 的标签表（walk 用它决定跑哪几条）
var _air := false            # --tsb-air
var _side_cam := false       # --tsb-side
var _yaw0 := 0.0             # 最近一次 _park 时「朝木桩」的偏航
var _use_input := false      # --tsb-input
var _level := ""             # --tsb-level
var _walk := 24.0            # --tsb-walk
```

### 2.2 函数签名（原样）和行为

```gdscript
func say(s: String) -> void                 # :67   print("[tsb] " + s)
func wait(sec: float) -> void               # :71   await get_tree().create_timer(sec, true, false, true).timeout
                                            #        第 4 个参数 ignore_time_scale = true → 按真实时间等，子弹时间 / 顿帧不会把它拖慢
func snap(tag: String) -> void              # :76   await RenderingServer.frame_post_draw；这一帧画面留在内存（不存盘）；headless 下直接返回
func flush() -> void                        # :83   把攒着的图缩到 960 宽存 res://_shots/preview/tsb_<hid>_<tag>.jpg（质量 0.86），每张打印 "[shot] tsb_<hid>_<tag>"，清空
func _fire(action: String, pressed: bool) -> void   # :59   InputEventAction + Input.parse_input_event（真实按键那条路）
func _want(k: String) -> bool               # :92   _only 为空或含 k
func _reset() -> void                       # :221
func _park(dist := 4.0) -> void             # :253
func _dealt() -> String                     # :274  三个木桩各掉了多少单位 "左 / 中 / 右"（(max_hp - hp) / player.hero_base()）
func _keep_awake() -> void                  # :281  没觉醒就 awaken = 100 + press_awaken()；awake_t 补到 ≥ 8
func _hurt_secs(limit: float) -> float      # :598  主角 HURT 状态持续多久（战斗时钟口径：每帧最多 1/30 秒）
func _keep_fruit() -> void                  # :658
func _keep_fruit_awake() -> void            # :679
func _keep_fruit_t() -> void                # :2855 传承中就把 fruit_t 补到 ≥ 6（长等待中间调，别让传承到点）
func _inh_clean() -> void                   # :1295 收掉传承（fr.call("end", "reset")）/ 觉醒，cd_t、weak_t 清零
func _inh_eat() -> bool                     # :1307 _reset + _park(5) + 进空战 + fr.call("eat")，等 0.75 秒，fruit_t ≥ 12
func _inh_set(lv_to: int, aw_to: int, xp_to := 0.0, cnt_to := 99) -> void   # :615  只管化龙（INH_ID 写死 "hualong"）；别的传承用 walk 自己的 _equip
func _touch_ev(tc: Node, idx: int, pos: Vector2, pressed: bool) -> void     # :1089 造一个触点直接喂 touch_controls._input（按住期间停掉网页的手指对账）
func _drag_ev(tc: Node, idx: int, pos: Vector2) -> void                     # :1114 触点拖动
func _ensure_e(kit: Node, pressed: bool) -> void                            # :1102 兜底：两帧后 kit 还没收到就 get_viewport().push_input(ev)
func _rider_hold(actions: Array, sec: float, tag := "", every := 0.0, fn := Callable()) -> void   # :2119 按住一组动作 sec 秒，每 every 秒拍一张 <tag>_<nn>，每帧调 fn
func _rider_snaps(tag: String, sec: float, every: float) -> void            # :2136 sec 秒里每 every 秒拍一张 <tag>_<nn>
func _gulp_dummy(pos: Vector3, as_player := true) -> EnemyDummy             # :2574 另造一个木桩（kind 0、血 100 万；as_player = 挂 meta "as_player"）
func _dump_near(tag: String) -> void        # :2063 只在 --tsb-dump 时干活
```

**`_reset()`（`:221-250`）做的**：收掉场上非木偶的召唤物（有 `dismiss` 方法的 combatants）；三个木桩 `hp = max_hp; alive = true; position = home; _kv = _koff = ZERO`；`player.kit` 的 `cds[0..3]`、`cds_aw[0..3]` 清零；kit 有 `breath_refill` 就调；`player.mp` 回满；`fruit.weak_t = 0`；传承中 → `fruit_t` 补到 ≥ 10、英雄 kit（`fr.hero_kit`）的冷却也清零；没在传承中 → `fruit.cd_t = 0`。
**不清的**：kit 自己的状态（标记、段数、残影、插着的武器……）—— walk 自己写一个 `<前缀>_refill / _marks_clear` 式的方法（佛掌 `_charges_reset`，`fz_walk.gd:149-161`；踏云 `kit.call("tb_refill")`）。

**`_park(dist)`（`:253-271`）做的**：不在空战就 `enter_air_combat()`；主角放到 `dummies[1].home + (−镜头水平前方) × dist + (0, 0.6, 0)`、速度清零、`face_now` 对着木桩、`player.air.target = dummies[1]`；关卡模式 `set_invuln(3.0)`；传承走查且不是侧面机位时 `player.cam.snap(yaw, PITCH_DEFAULT, zoom)`（连镜头滞后一起清）。
**按镜头当前朝向摆人**：上一条把镜头带歪了，站位会跑到木桩另一边 → 每条开头先把镜头转回「木桩摆位的正前方」（踏云 `_home_yaw()`，`walk_tayun_bu.gd:130-139, 169`）：
```gdscript
func _home_yaw() -> float:
	var d0: Vector3 = _d(0).get("home"); var d1: Vector3 = _d(1).get("home"); var d2: Vector3 = _d(2).get("home")
	var f := (d0 + d2) * 0.5 - d1
	f.y = 0.0
	if f.length_squared() < 1e-4:
		return float(player.get("cam").get("yaw"))
	f = f.normalized()
	return atan2(-f.x, -f.z)
# 用：player.get("cam").set("yaw", _home_yaw()); s.call("_park", dist)
```

**`_keep_fruit()`（`:658-675`）**：没在传承中 → 清 `cd_t / weak_t`、进空战、出招中就 `_to_idle()`、`fr.call("eat")`（吃不了打印 `FAIL 吃不了果实：…`）、等 0.7 秒、再等登场演出 `InhCine.node_of(player)` 收掉（最多 150 帧）；最后 `fruit_t` 补到 ≥ 12。**吃的是当前本命** —— walk 先 `_equip()` 把本命换成自己（见第 3 节）。
**`_keep_fruit_awake()`（`:679-693`）**：`_keep_fruit()`；没觉醒 → `_reset(); _park(5.0); wait 0.3; air.awaken = 100; air.press_awaken(); wait 1.9`，再等 `AwakenCine` 节点收掉（最多 120 帧）；`awake_t` 补到 ≥ 8。头一回吃 / 觉醒（隐藏窗口现编着色器）演出会拖过这些帧数：踏云在自己的 `_begin` 里又等了一轮 `InhCine.node_of(player) != null`（最多 6 秒，`walk_tayun_bu.gd:161-165`）。

**每帧后台在做的（`_on_frame`，`:48-56`）**：侧面机位按住；鼠标模式强制 VISIBLE；**主角气血每帧托到 ≥ 60**（测不了主角陨落，量主角掉血要先 `player.get("melee").set("hp", 200.0)` 再读差值，佛掌 `fz_walk.gd:503-507`）。`_ready` 里 `get_viewport().gui_disable_input = true` 且 `_input` 吞掉鼠标 / 触摸事件（`:39, 43-45`）。

### 2.3 木桩（`scripts/enemy_dummy.gd`，`class_name EnemyDummy`）

摆位（`tsb_show.gd:160-175`）：正中那根在主角前方 7 米；两侧的横向 ±3.4 米、再往前 1.5 米；血 100 万；试剑台的传承走查主角先往前挪 9 米离开出生圆台。
字段：`kind`（0 = 地面桩，**挨打只晃不动**；≠ 0 = 浮空桩，吃击退）· `max_hp / hp / alive / home` · `_kv`（击退速度）/ `_koff`（被推开的偏移）。方法：`aim_point()` · `is_launched()`（`kind != 0 and _kv.length() > 9`）· `velocity()` · `air_hit(attacker, info) -> int` · `take_hit(dmg, dir, color)`（`enemy_dummy.gd:9-25, 96-134`）。
**木桩没有硬直 / 麻痹 / 被擒状态**，也不会还手。

怎么摆出各种靶子：
| 要什么 | 做法 | 例子 |
|---|---|---|
| 站远 / 站近 | `s.call("_park", 30.0)`（主角离中间木桩 30 米） | 佛掌 `fz_efly`：30 米外拍掌飞在空地上的样子（`fz_walk.gd:278-321`） |
| 木桩挪到侧前方（锁定镜头会把正前方的木桩挡在人身后） | `_d(i).position = _d(i).home + side * 7.0`；`player.get("air").set("target", null)`；`_reset()` 会挪回 home | `fz_look`（`fz_walk.gd:325-354`） |
| 木桩中途「躲开」 | 地面桩不吃 `_koff`，直接 `td.position += away * 6.5` | `fz_z ⑤`（`fz_walk.gd:449-451`） |
| 能被打飞的 | 命令行 `--tsb-air`（三个都换成浮空桩）；看 `is_launched()` / `_koff.length()` | `tsb_show.gd:167-173` |
| 扮玩家的木桩 | `s.call("_gulp_dummy", pos, true)`（meta `as_player`；kit 自己认这个 meta 才有用） | `tsb_show.gd:2574-2584` |
| 首领 / 自定义记号 | `d.set_meta("boss", true)` 之类，kit 自己读；走完 `remove_meta` | `fz_walk.gd:157-159, 578` |
| 会进受击 / 被擒状态的真对手 | `air_foe`（擂台陪练）：见下 | `tsb_show.gd:2780-2792` |
| 联机木偶（看远端外形） | `load("res://scripts/voxel_hero.gd").new({}, true, false, 2, "")`，挂到 `_d(1).get_parent()` 下，再 `Look.attach_half(vh, false)` / `set_form` | `fz_walk.gd:880-889`；`walk_tayun_bu.gd:678-685` |
| 真的远端玩家节点（状态位） | `Remote.new()`（`res://scripts/remote_player.gd`）+ `set("player", player)` + `set("peer_id", n)` + `call("set_info", {"name": "探针"}, false)` + 反复 `call("push_state", pos, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, <状态位>)` | `fan3c_selftest.gd:238-271` |

造一个不出手的擂台陪练（原样，`tsb_show.gd:2780-2792`）：
```gdscript
var foe: Node3D = (load("res://scripts/air_foe.gd") as GDScript).new()
foe.set("player", player)
foe.set_meta("inh_pvp_cap", true)      # 顶替真人：传承熟练加成按 PvP 封顶
foe.set("raid", true)
foe.set("hostile", true)
foe.set("ai_enabled", false)
foe.set("no_react", true)
foe.set("hp_max", 1.0e6)
foe.set("hp", 1.0e6)
foe.set("floor_fn", player.cam.floor_fn)
var fhost: Node = m.get("_hall_root") if _level == "" else m.get("level")
fhost.add_child(foe)
foe.global_position = …
# 之后 str(foe.call("state_name")) 能读到「被擒」等状态；用完 queue_free
```

### 2.4 按键 / 操作怎么模拟（walk 里）

| 要做的 | 写法 | 出处 |
|---|---|---|
| 放第 i 个技能（0..3 = E Z Q R） | `kit.call("press", i)`；松键 `kit.call("release", i)`（先 `kit = player.get("kit")`） | `fz_walk.gd:196-201` |
| 等判定那一帧 / 等招放完 | 轮询 `air.get("_hit_done")`、`int(air.get("state")) == 2`（`A.ATTACK`）；别按真实时间掐（战斗时钟在长帧 / 顿帧时比真实时间慢） | `fz_walk.gd:123-134`；`tsb_show.gd:367-374` |
| M1 点一下 | `player.get("air").call("press_attack")` | `walk_tianyu_jianjue.gd:301` |
| 按住「攻」再松 | 按：`Input.action_press("attack")` + `air.call("press_attack")`；松：`Input.action_release("attack")` + **直接** `kit.call("m1_release")` | `walk_lihuo_hulu.gd:193-221` |
| 蓄力重击（英雄那条路，hold 秒后自动松手） | `player.air.demo_heavy("fwd"\|"up"\|"down", 0.75)`；等 `air.state == air.A.CHARGE` 结束 | `air_melee.gd:1317-1320`；`tsb_show.gd:417-448` |
| 蓄力松手直接进 kit | `kit.call("on_charge_release", 0.8, "fwd")`（k = 蓄了几成，kind = fwd / up / down；返回 true = 换掉英雄的蓄力重击） | `walk_tianyu_jianjue.gd:329`；`kit_inherit.gd:297` |
| 闪现 | `player.set("_blink_cd", 0.0); player.set("dash_n", 3.0); var ok := bool(player.call("blink"))`；方向 = 当时按着的移动键 | `walk_zhuying_feixing.gd:401, 433-447` |
| 跳 | `s.call("_fire", "jump", true)`，等两帧，`s.call("_fire", "jump", false)`，再等一帧 | `walk_tayun_bu.gd:214-219` |
| 摇杆方向 | `Input.action_press("move_left" \| "move_right" \| "move_forward" \| "move_back")` … `Input.action_release(…)`；或 `s.call("_rider_hold", ["move_left"], 0.5)` | `walk_lihuo_hulu.gd:161-163, 199`；`tsb_show.gd:2119` |
| 觉醒 | `s.call("_keep_fruit_awake")`；或手动 `air.awaken = 100.0; air.press_awaken()` | `tsb_show.gd:679-693` |
| 护体 | `air.call("press_guard")` … `air.call("release_guard")`（要对 PvP 的瞬身窗口先等 0.4~0.6 秒） | `fz_walk.gd:465-471` |
| 主角挨一下 | `air.call("receive_attack", 木桩, {"dmg": 20.0, "dir": 方向, "heavy": false, "kb": 6.0, "contact": player.call("center")})`，返回 1 = 护体挡下；先等「打得进来」（`_prot`、`_iframe` 归零、不在 DOWN） | `fz_walk.gd:137-145, 506` |
| 联机附加（破防 / 硬直 / 冻结） | `Combat.net_ext = {"pstun": 0.9}` 再 `receive_attack`，之后 `Combat.net_ext = {}` | `tsb_show.gd:567-585` |
| 被神识压制 | `air.call("suppress", 2.5)` | `fz_walk.gd:654` |
| 飞（F） | `player.call("toggle_flight")` | `fz_walk.gd:659` |
| 触屏键的字 / 动作 | `tc = s.get("m").get("touch")`；`tc.call("_kit_btn", "btn_text", "dash")`、`tc.call("_kit_btn", "btn_act", "move")`；真按：`tc.call("_touch_down", 4242, tc.call("_btn_pos", btns[i]))` … `tc.call("_touch_up", 4242)` | `walk_tayun_bu.gd:454-460`；`fan3c_selftest.gd:211-222` |
| 远端画面 | `Kit.remote_fx(kind, pos, dir, roll, Color.WHITE)` 一个号放一遍，3 秒后数剩下的节点 | `fz_walk.gd:890-931`；`walk_tayun_bu.gd:689-724` |
| 镜头请求到位没 | `cam.get("req")`（Dictionary：dist / height / side / fov / roll / pitch / lag）、`cam.req_focus_k`、`cam.req_follow_k`、`cam.cine_k`、`cam.get("_rq_piv")`（取景中心） | `fan3c_selftest.gd:163-192`；`walk_tayun_bu.gd:413-429` |
| 帧耗时 | 佛掌 `_frame_stats(sec) -> [平均毫秒, 最慢毫秒, 帧数, >50 毫秒的帧数]`（照抄） | `fz_walk.gd:358-373` |

动作名（`main.gd:657-698`）：`move_forward/back/left/right`（WASD）· `jump`（空格）· `sprint`（Shift = 闪）· `fly`（F）· `attack`（J / 左键）· `guard`（K / 右键）· `air_shot`（E）· `skill_next`（Z）· `summon`（Q）· `ult`（R）· `gather`（V，觉醒）· `fruit`（X）· `weapon_next`（Tab）。四个技能键 = `Player.SKILL_ACTIONS := ["air_shot", "skill_next", "summon", "ult"]`（`player.gd:41`）。

**事件型输入在隐藏窗口里可能不派发**（`tsb_show.gd:1101` 的注释：视口输入关着时 `Input.parse_input_event` 只改按住状态、不派发）：`air_melee._unhandled_input` 里处理的「攻按下 / 松开、御按下 / 松开、V 觉醒」（`air_melee.gd:924-946`）别指望 `_fire` 能触发 —— 直接调 `air.press_attack()` / `kit.call("m1_release")` / `air.press_guard()`，或者学 `_ensure_e` 用 `get_viewport().push_input(ev)`。轮询型的（跳、移动、`m1_held()`）用 `_fire` / `Input.action_press` 没问题。

状态枚举（`air_melee.gd:52`）：`enum A { IDLE, RUSH, ATTACK, CHARGE, SMASH, GUARD, HURT, BLOWN, CLASH, GATHER, DOWN, DASH, CRUSH, DEAD, THROW, GRABBED, BRAWL, STOMP }`（ATTACK = 2、CHARGE = 3、GUARD = 5）。`player.gd:26`：`enum St { GROUND, TAKEOFF, FLY, AIR, DIVE }`。

### 2.5 连拍（film）怎么触发

没有全局开关：**walk 自己加一个 `<前缀>_film` 标签**，在里面一招一招放、`snap`、`flush`。`--tsb-only=lz48_film` 时才跑。踏云的写法（`walk_tayun_bu.gd:728-764`，原样）：

```gdscript
# 存 _shots/preview/tsb_yujian_tb44_film_<招>_<nn>.jpg；断言只管「这一招真的放出来了」（画面靠看）
func _film_shots(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("wait", gap)
		await _snap("tb44_film_%s_%02d" % [tag, k])

func _film() -> void:
	var done: Array = []
	…
	# [名字, 第几个技能, 觉醒版, 站多远, 悬停高度, 拍几张, 间隔秒]
	var moves := [["e", 0, false, 9.0, 1.5, 8, 0.06], ["z", 1, false, 5.0, 7.0, 10, 0.07], ["q", 2, false, 7.0, 2.0, 8, 0.08],
			["r", 3, false, 11.0, 0.0, 14, 0.09], ["ae", 0, true, 6.0, 2.5, 12, 0.08], ["az", 1, true, 5.0, 6.0, 10, 0.07],
			["aq", 2, true, 6.0, 2.0, 8, 0.1], ["ar", 3, true, 9.0, 0.0, 16, 0.12]]
	for mv: Array in moves:
		if not await _begin(bool(mv[2]), float(mv[3])):
			continue
		…
		var n0 := (kit.get("log_lines") as Array).size()
		await _press(int(mv[1]))
		await _film_shots(str(mv[0]), int(mv[5]), float(mv[6]))
		done.append("%s:%s" % [mv[0], "出" if (kit.get("log_lines") as Array).size() > n0 else "没出"])
		await _wait_idle(1.5)
		s.call("flush")
	_say("tb44 逐帧 %s：%s" % [_pf(not done.any(func(x: String) -> bool: return x.ends_with("没出"))), ", ".join(done)])
```
要点：
- 文件名必须是 `<前缀>_film_<招>_<两位序号>`（film_sheet.py 按最后一个 `_` 切出 `<招>`）。
- `snap` 等的是 `frame_post_draw`：每张至少占一帧；图先留在内存（1280×720 一张约 3.7 MB），**一招放完就 `flush`**（存盘慢，放在中间会把特效的补间跳过去，`tsb_show.gd:5`）。
- 按真实时间的连拍在顿帧 / 子弹时间里照样拍（`wait` 不吃 time_scale）；要对齐判定帧就先等 `_hit_done` 再按 `marks` 表拍（`tsb_show.gd:372-388`）。
- 往远处飞的招在空地上单独拍一次飞行段（`_park(30.0)`，`fz_efly`）；斜着看的拍法见 `fz_look`；侧面机位用 `--tsb-side`。

---

## 3. walk 文件模板与断言格式

### 3.1 约定（`inherit_registry.gd:59-74`；`tsb_show.gd:207-213, 637-641`）

- 路径 `scripts/inherit/leishen_zeus/walk_leishen_zeus.gd`，`extends RefCounted`，**不写 class_name**。
- `const TAGS := [...]`（常量数组；登记表用 `get_script_constant_map().get("TAGS")` 读）+ `func run(show: Node) -> void`（tsb_show `await (w[0] as GDScript).new().run(self)`）。
- 只有名录里有这个 id、`def` 留空、`def_leishen_zeus.gd` 存在时才会被登记（`inherit_registry.gd:19-26`）。
- TAGS 命名：`<前缀>_<条>`，全局唯一（别和 `FRUIT_TAGS` 撞：`fruit fintro fbr fe fz fq fr fawk fae faz faq far fend flock faw2 faw0 fdmg fraid fcnt fdrop frider fawake2 fgulp fsum fcine fen fz_e fz_z fz_q fz_r fz_combo fz_aw fz_net fz_efly fz_look`，`tsb_show.gd:608-610`）。
- 现有的条名：脚手架 `_e _z _q _r _aw _end`；踏云 `tb44_look, _e, _z, _q, _r, _3c, _chain, _aw, _end, _net, _film`；紫电 `zs22_look, _m1, _3c, _e, _z, _q, _r, _chain, _aw, _end, _net`；佛掌 `fz_e … fz_combo, fz_aw, fz_net, fz_efly, fz_look`。
- 雷神建议：`lz48_look`（常驻外形）· `lz48_3c`（闪现雷电 + 2 秒残影 + 残影联动）· `lz48_m1`（五段普攻）· `lz48_cs`（蓄力凝雷矛：撕裂空间 / 射地破坏 / 插地）· `lz48_e/_z/_q/_r` · `lz48_chain` · `lz48_aw` · `lz48_end` · `lz48_net` · `lz48_film`。

### 3.2 脚手架生成的 walk（代入 leishen_zeus 后；`new_inherit.py:303-425` 的 `WALK_T`）

```gdscript
extends RefCounted
## 上古传承「<名字>」的走查（<日期>，inherit-forge 脚手架生成；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=lz48_e,lz48_z,lz48_q,lz48_r,lz48_aw,lz48_end
## 试剑台、面前三个木桩（tsb_show 摆的）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_<条>_<n>.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的 U × 熟练倍率。招式改了就跟着改断言，别删断言。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd")
const ID := "leishen_zeus"
const TAGS := ["lz48_e", "lz48_z", "lz48_q", "lz48_r", "lz48_aw", "lz48_end"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _u_all() -> float:
	var t := 0.0
	for i in (s.get("dummies") as Array).size():
		var d := _d(i)
		t += (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))
	return t


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	for i in 4:
		if only.has(TAGS[i]):
			await _skill(i, false)
	if only.has("lz48_aw"):
		for i in 3:
			await _skill(i, true)
	if only.has("lz48_end"):
		await _finisher()
	_say("lz48 总 %s" % ("PASS" if all_ok else "FAIL"))


## 测试存档里把这枚摆成 Lv lv、觉醒 aw，设成本命
func _equip(lv: int, aw: int) -> void:
	var fr: Node = player.get("fruit")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	InhStore.grant(ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[ID]
	e["lv"] = clampi(lv, 1, InhDefs.MAX_LV)
	e["aw"] = clampi(aw, 0, 4)
	e["cnt"] = 99
	InhStore.data()["bound"] = ID
	InhStore.data()["eq"] = ID
	fr.call("equipped_id", true)
	fr.call("refresh", ID)
	await s.call("wait", 0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "LeishenZeusKit"
	if not ok:
		_say("lz48 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
	return ok


## 第 i 招（aw = 觉醒版）：放一下，量三个木桩合计掉了多少单位
func _skill(i: int, aw: bool) -> void:
	s.call("_reset")
	if not await _keep(aw):
		return
	s.call("_park", 4.0)      # 站到中间那根木桩前 4 米、面朝它（招式射程改了就跟着改）
	await s.call("wait", 0.3)
	var before := _u_all()
	kit.call("press", i)
	for k in 4:
		await s.call("snap", "%s_%s%d" % ["lz48", "a" if aw else "", i * 10 + k])
		await s.call("wait", 0.12)
	await s.call("wait", 0.8)
	var got := _u_all() - before
	var dk := float(player.get("fruit").call("dmg_k", false))
	var want := float(Kit.U[i][1 if aw else 0]) * dk
	_say("lz48 %s%s %s：木桩合计 %.2f 单位（单体应 %.2f，dk %.2f）" % ["觉醒 " if aw else "", "EZQR"[i], _pf(got >= want * 0.85), got, want, dk])


## 觉醒 R = 终结：放完觉醒和传承一起收掉
func _finisher() -> void:
	s.call("_reset")
	if not await _keep(true):
		return
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	_say("lz48 终结 %s：%.1f 秒后传承收掉 %s" % [_pf(not bool(fr.get("active"))), t, str(not bool(fr.get("active")))])
```
注意：脚手架版没 `flush`（踏云版在 `run` 末尾 `s.call("flush")`，`walk_tayun_bu.gd:107`；tsb_show 结束时**不会**自动 flush）—— 加连拍后每条末尾自己 `s.call("flush")`，不然图不落盘。

### 3.3 写得全的 walk 常用的小件（照抄）

```gdscript
func _u(i: int) -> float:                 # 第 i 个木桩掉了多少单位（fz_walk.gd:41-43）
	var d := _d(i)
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))

func _dk() -> float:                      # 熟练倍率（走查摆的是 Lv30：1.58）（fz_walk.gd:46-47）
	return float(player.get("fruit").call("dmg_k", false))

func _near(v: float, want: float, tol := 0.15) -> bool:      # fz_walk.gd:50-51
	return absf(v - want) <= maxf(want * tol, 0.05)

func _stat(k: String) -> int:             # kit.stat 计数（kit_base.gd:24 的 var stat := {}）（walk_tayun_bu.gd:60-61）
	return int((kit.get("stat") as Dictionary).get(k, 0))

func _wait_stat(k: String, n: int, limit: float) -> float:   # 等某个计数到 n（walk_tayun_bu.gd:222-227）
	var t := 0.0
	while _stat(k) < n and t < limit:
		await s.call("wait", 0.03)
		t += 0.03
	return t

func _wait_move_done(limit := 4.0) -> void:                  # fz_walk.gd:123-127（ST_ATTACK := 2）
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while int(air.get("state")) == ST_ATTACK and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame

func _wait_hit(limit := 2.0) -> void:                        # fz_walk.gd:130-134
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while not bool(air.get("_hit_done")) and int(air.get("state")) == ST_ATTACK and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame

func _snaps(tag: String, n: int, gap: float) -> void:        # fz_walk.gd:177-180
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)

## 按第 i 个技能，等它真的出手（kit_base 的 log_lines 多了一条）；没出就隔 0.1 秒再按（walk_tayun_bu.gd:195-210）
func _press(i: int, limit := 0.6) -> bool:
	var lines: Array = kit.get("log_lines")
	var last0: Variant = lines.back() if not lines.is_empty() else null
	kit.call("press", i)
	var t := 0.0
	var tp := 0.0
	while t < limit:
		var l2: Array = kit.get("log_lines")
		if not l2.is_empty() and l2.back() != last0:
			return true
		if t - tp >= 0.1:
			kit.call("press", i)
			tp = t
		await s.call("wait", 0.02)
		t += 0.02
	return false

## 把人放到离地 h 米的空中（空战、静止）（walk_tayun_bu.gd:181-191）
func _hover(h: float) -> void:
	if int(player.get("st")) != int(Player.St.AIR):
		player.call("enter_air_combat")
	player.set("_air_t", 5.0)
	var p := (player as Node3D).global_position
	var fy := float(kit.call("floor_y", p))
	(player as Node3D).global_position = Vector3(p.x, fy + h, p.z)
	player.set("velocity", Vector3.ZERO)
	(player as CharacterBody3D).move_and_slide()      # 挪过去之后刷一遍碰撞
	player.set("velocity", Vector3.ZERO)
```
每条开头的标准顺序（踏云 `_begin`，`walk_tayun_bu.gd:157-177`）：`_reset` → `_keep(aw)` → 等登场演出收掉 → 再 `_reset` → kit 自己的 refill → `(kit.get("stat") as Dictionary).clear()` → 镜头转回 `_home_yaw()` → `_park(dist)` → 等 0.3 秒 → 等 `air.state == A.IDLE`（最多 1.2 秒）。

### 3.4 断言的打印格式

- 一条断言一行：`s.call("say", …)` → 实际输出 `[tsb] <前缀> <条名> PASS：<量到的数（应多少）> · …`。`PASS` / `FAIL` 由 `_pf(ok)` 给，顺手把 `all_ok` 置假。
- 末尾汇总一行：`[tsb] lz48 总 PASS` 或带计数的 `[tsb] tb44 总 PASS（PASS 15 · FAIL 0）`（`walk_tayun_bu.gd:108`）。
- 只拍图的条目也打一行（`fz_efly 拍完（只看图）`），让日志里看得出它跑了。
- 样例（真日志）：
  - `[tsb] fz_z ① 有佛印 22 米 PASS：招 fz_z · 拍的 @Node3D@3159（应 @Node3D@3159）中 true 拍下去 false · 打掉 2.37（应 2.37 = 1.2+0.3）· 佛印用掉 true · …`
  - `[tsb] tb44 外形 PASS：脚下云 2 朵（应 2，≥ 0.2 米）、腰后祥云纹 true、踏数珠 3 颗（应 3）、踏一下后云势道 1（应 1）`
  - `[tsb] tb44 逐帧 PASS：step×3, e:出, z:出, q:出, r:出, ae:出, az:出, aq:出, ar:出`
- 判定方（人 / gpu_run）只认字面的 `FAIL`：FAIL 的行要把量到的数全打出来，方便不重跑就定位。
- 规矩：断言量的是这枚的真实机制（射程 / 串联 / 冷却 / 终结收尾 / 镜头量 / 残影寿命），不只是「掉了血」；招式改了就改断言，**加，别删**（`SKILL.md:95`；`quality-bar.md:49`）。
- 伤害期望：单位 × `_dk()`；觉醒招再 × 1.3（`air_melee.AWAKE_DMG`，`air_melee.gd:94`；佛掌用 `float(air.call("_base")) / float(player.call("hero_base"))` 现量，`fz_walk.gd:745`）。

---

## 4. 双开 PvP：`run_inh_pvp.py` + `inh_pvp.gd` + `pvp_spec.gd`

### 4.1 `run_inh_pvp.py` 的全部参数（`_tasks/inherit/pvp/run_inh_pvp.py`，123 行）

```
python -I _tasks/inherit/pvp/run_inh_pvp.py <传承 id> [--tag=标签] [--only=e,z,...] [--port=N] [--realm=5] [--gl] [--shots]
```
| 参数 | 缺省 | 作用 |
|---|---|---|
| `<传承 id>`（第一个，必须） | — | 传给游戏 `--pvp-inh=`；必须 `InhDefs.has(id) and InhDefs.playable(id)`，否则两边打印「不是能装配的传承，中止」（`inh_pvp.gd:153-156`） |
| `--tag=` | 传承 id | 日志 / 报告 / 截图 / 对拍目录的名字；端口也按它算 |
| `--only=a,b` | 全跑 | 只跑剧本里 `name` 在表里的步（→ `--pvp-only=`） |
| `--port=N` | `crc32(tag) % 39 + 1` | 端口组（→ `--pvp-port=`；自检模式整体 +100，再每组错开 10 × N，几组同时跑不会配错人） |
| `--realm=N` | 5 | 两边的境界（→ `--pvp-realm=`） |
| `--gl` | 关 | 两边都 `--rendering-method gl_compatibility` + `--touch` |
| `--shots` | 关 | b 每一步拍一张（b 的窗口 960×540，否则两边都 640×360） |
| 环境变量 `INH_PVP_SLOTS` | 2 | 同时最多几组双开（文件锁 `_shots/.pvp_slots/slot<i>.lock`）；gpu_run 的 `--pvp` 会设成 1 |

它实际起的两条命令（`run_inh_pvp.py:76-83`）：
```
python -I _tasks/trailer/run_hidden.py <工程> _shots/inhpvp_<tag>_<a|b> --resolution 640x360 [--rendering-method gl_compatibility]
  -- --hub-shot --arena-duel --arena-net=<a|b> --pvp-rules=inh --pvp-inh=<id> --pvp-tag=<tag> --pvp-run=<时间戳+随机> --pvp-port=<N> --pvp-realm=<N> [--pvp-only=…] [--pvp-shots] [--touch]
```
入口：`scripts/pvp_rules_selftest.gd:122-123` 按路径懒加载 `res://_tasks/inherit/pvp/inh_pvp.gd`（`_tasks/` 不进包）。
跑完：打印两边的 `[inhpvp]` / `[pvp]` 行、各自 `SCRIPT ERROR` / `Lambda capture` 条数（有错列前 6 条）、写 `_shots/inhpvp_<tag>.md`、`总结：PASS|FAIL`；退出码 0 = 两边 `[inhpvp] … RESULT` 都含 PASS 且 SCRIPT ERROR 合计 0。

### 4.2 怎么工作（`inh_pvp.gd`）

- a = 用传承的人：`_eat`（`:171-189`）把这枚摆成 `lv = MAX_LV, aw = 4`、本命、吃下去、等 1.9 秒登场演出；b = 真人号（受击方）。**量的东西都在 b 那一边。**
- 对节拍：`_shots/inhpvp/<tag>/a.json`、`b.json`（同一台机器的墙上时钟；`--pvp-run` 防读到旧文件）。
- a 每步（`_run_a`，`:316-437`）：等 b ready → 先站到 26 米外 → `pre_wait` → 传承没了就重吃（等 1.9 秒）→ 按 `aw` 开 / 关觉醒（开 = 等 2.1 秒演出）→ 冷却 / 灵力 / 闪现次数清零（`_a_reset_cds`）→ 剧本的 `a_prep(ctx, step)` → `_a_place` 两次（隔 0.45 秒，等木偶插值落定）→ 写 `go` → `_a_act` 出手 → 等 `wait` 秒（`fin` 的最多再等 6 秒到传承收掉）→ 记 a 这边的结果。
- a 的站位（`_a_place`，`:205-219`）：`to = b 的木偶位置 + Vector3(-dist, a_dy, 0)`（固定在世界 −X 方向），对着木偶、`air.target = pup`、`hub.cam.snap(yaw, -0.12, zoom)`。
- b 每步（`_run_b`，`:481-791`）：松开所有键、等出保护 / 硬直（最多 6 秒）→ 回家：`Arena.center(0) + (6, 0, 0)`、离地 `b_h`（`_b_home`，`:442-445`）→ 灵力 / 闪现回满、面朝 a 的木偶（`_b_face`）→ 清 `HeroFx.recv_log` → 写 `ready` → 等 a 的 `go` → 逐帧量 → 结算打印。
- b 气血低于 35 就补回 100（别把这一场打完）；a 低于 40 补回 100。
- 单位：b 掉的擂台点数 ÷ `CS.ARENA_UNIT`（2.4，`combat_stats.gd:266`）；期望 `exp_u = u × a 报的 PvP 熟练倍率 dk × (觉醒 ? 1.3 : 1)`。
- 无限控上限 `LOCK_MAX := 4.6` 秒（`:54`）。b 算「动不了」的状态：`HURT, BLOWN, DOWN, CRUSH, GRABBED`（`:487`）。
- 状态位解读（`_bits_s`，`:794-809`）：64 传承中 · `(bits >> 8) & 63` = 名录下标 + 1 · 第 14 位觉醒色 · 第 17 位形态 · 第 18 位隐身 · 128 终结形态。

打印格式：
```
[inhpvp] a：开始 传承=<id> 标签=<tag> 剧本 N 步（pvp_spec.gd|默认剧本）
[inhpvp] a：吃 <id> true · PvP 熟练倍率 1.30 · 基数 … · 号段 2440~2469
[inhpvp] a PASS 03 z：放了 1 招 · M1 判定 0 · 传承中 true（…）· 打空锁 false · a 自己掉 0.0 · 这一端看 b 挪了 0.0 米（没 秒挪出 3 米）· kit 计数 {…}
[inhpvp] b PASS 03 z：掉 0.98 单位（期望 1.04）· 第一下在 0.48 秒 · 硬直 0.42 秒（最长连续 0.42）· 位移 5.1 米 · 拉近 4.6 米 · 画面 [3, 4, 15] · 状态位 传承中/下标5 · 连段 {…} · 事件 {…}
[inhpvp] b RESULT PASS：18 步，0 条不过 · 乱打时最长连续动不了 3.10 秒（上限 4.6）
[inhpvp] a RESULT PASS：18 步，a 这边 0 条不过
```
b 的判词：`PASS / FAIL / INFO`（这一步什么都没要求判 = INFO，`:775-776`）。

### 4.3 剧本字段 —— `inh_pvp.gd` 文件头说明全文（`:19-37`，原样）

```gdscript
## 剧本每一步的字段（都可省）：
##   name     步名（打印用）
##   do       "skill"（slot 0..3 = E Z Q R；hold 秒 = 按住多久再松）· "m1"（n 下，gap 秒一下）· "m1_hold"（按住 hold 秒）
##            · "seq"（seq = [["skill", i, hold?], ["m1", n], ["wait", 秒], ["fn", "a_xxx"]] 按顺序）· "fn"（fn = 剧本脚本里的 static 函数名，参数 ctx）
##            · "spam"（secs 秒里 M1 连按 + 四招冷却一好就放：无限控检查）· "none"（不出手，只看外形 / 状态位）
##   aw       true = 觉醒中放（已觉醒的槽换觉醒版）· fin = true：这一步是终结（放完 a 那边传承应以 finisher 收掉，下一步自动重吃）
##   dist     a 站在 b 的木偶前多少米（水平；默认 8）· a_dy a 比 b 高多少（默认 0）· b_h b 离地多高（默认 3：浮空；0.6 = 贴地；8 = 高飞）
##   b        "stand"（默认）· "guard"（b_at 时按下护体、按住不松）· "blink"（b_at 秒时横向闪现）· "move"（b_at 起一直横移）· "approach"（b_at 起朝 a 走）
##            · "attack"（b_at 起朝 a 连按「攻」b_secs 秒，默认 1.5）· "smash"（b_at 起按住「攻」0.75 秒蓄力、松手一记重击：破防的那种）
##            · "skill"（b_at 时放自己英雄的第 b_slot 个技能：远程打 a 用）· "fn"（b_at 时调剧本的 static b_fn 名字的函数，参数 ctx）
##   b_at     b 的动作在 a 出手后几秒（默认 0.1）· b_dir "left" / "right"（横向往哪边，默认 left）
##   wait     a 出手后量多久（默认 2.2 秒）
##   expect   "hit"（掉血）· "miss"（没掉）· "block"（护体挡下 / 瞬身；guard 在出手那一刻按下、按住不松）· "lock"（无限控检查）· "look"（外形 / 状态位）· "any"（只记数）
##   u        期望单位（未乘熟练 / 觉醒；b 那边按 a 报的 PvP 熟练倍率 × 觉醒倍率折算，落在 [lo, hi] 倍内算对，默认 0.55 ~ 1.6）
##   stun     b 至少硬直多久（秒）· disp b 至少被推 / 拉多远（米）· pull = true：b 和 a 的木偶之间的距离缩短了至少 pull_m 米（默认 2；谁动的都算 —— 验拉人时 b 站着、a 不冲）
##   fx       必须收到的画面号（相对本传承号段起点的偏移，如 [2, 4]）· form / stealth = true：a 的木偶出现过第 17 / 18 位 · pose 前缀（a 的木偶放过这个前缀的姿势）
##   pre_wait a 准备前先等几秒（等上一步的标记 / 场地散掉）
## 剧本脚本里可选的 static 函数：a_prep(ctx, step)（a 每步开拍前）· a_check(ctx, step, a_res) -> String（a 这边多判一条，非空 = 不过）
##   · b_check(ctx, step, b_res) -> String（b 这边多判一条）· 以及 do = "fn" / seq 里 ["fn", 名] / b = "fn" 指的函数（参数 ctx：hub / p / pup / duel / step / kit……）
```

### 4.4 字段全表（文件头 + 代码里实际读的）

| 字段 | 缺省 | 谁读 | 说明（代码行） |
|---|---|---|---|
| `name` | 步号 | 两边 | `--only` 按它筛（`:141-147`） |
| `do` | `"skill"` | a | `skill / m1 / m1_hold / seq / fn / spam / none`（`_a_act`，`:249-313`）。`do == "skill"` 时 a 没放出来（kit `log_lines` 没多）直接 FAIL「技能没放出来」（`:411-413`） |
| `slot` | 0 | a | `p.kit.call("press", slot)` |
| `hold` | 0 / 1.0 | a | skill：按住多久再 `release(slot)`；m1_hold：按住「攻」多久（发 `attack` 动作事件，`:258-270`） |
| `n` / `gap` | 4 / 0.27 | a | m1：`p.air.press_attack()` n 下，每下间隔 gap 秒 |
| `seq` | `[]` | a | `[["skill", i, hold?], ["m1", n, gap?], ["wait", 秒], ["fn", "名"]]` |
| `fn` | `""` | a | 剧本里的 static 函数名，`await spec.call(名, ctx)` |
| `secs` / `no_skill` | 8.0 / false | a | spam：每 0.12 秒按一下 M1，每 0.55 秒清冷却放一个技能（`no_skill` = 只 M1）；离木偶 > 9 米就贴回 4 米（`:291-311`） |
| `aw` | false | 两边 | 觉醒中放；b 的期望单位 ×1.3 |
| `fin` | false | a | 终结：`fr.last_end` 必须是 `"finisher"`，否则 FAIL（`:414-416`） |
| `dist` / `a_dy` | 8.0 / 0 | a | 站位 |
| `pre_wait` | 0 | a | 准备前先等 |
| `wait` | 2.2 | 两边 | a 出手后量多久；b 实际量 `wait + (spam 的 secs) + 0.5` |
| `a_whiff` | — | a | 写了就要求「打空锁」（`kit.attack_locked()` 出现过）等于它（`:417-419`） |
| `b` | `"stand"` | b | `stand / guard / blink / move / approach / attack / smash / skill / fn` |
| `b_at` | 0.1（guard 是 0） | b | a 出手后几秒做 |
| `b_dir` | `"left"` | b | `move_left` / `move_right` |
| `b_h` | 3.0 | b | 离地多高 |
| `b_secs` | 1.5 | b | attack 连按多久（每 0.15 秒一下） |
| `b_slot` | 0 | b | skill：放自己英雄第几个技能 |
| `b_fn` | `""` | b | fn：剧本里的 static 函数 |
| `shot_at` | 0.45 | b | `--shots` 时这一步出手后几秒拍那一张（`:669-672`） |
| `expect` | `"any"` | b | `hit`（单位 ≥ 0.05）· `miss`（< 0.05）· `block`（护体挡下 + 瞬身 ≥ 1 次；写了 `u` 还要掉的 ≤ max(期望 × 0.35, 0.3)）· `lock`（最长连续动不了 ≤ 4.6 秒）· `look`（状态位有 64、下标对、木偶节点数比没吃时多）· `any` |
| `u` / `lo` / `hi` | — / 0.55 / 1.6 | b | 只在 `expect == "hit"` 时判范围 |
| `stun` | — | b | 动不了的总时长 ≥ 它 |
| `disp` | — | b | b 离出手时位置的最大距离 ≥ 它 |
| `pull` / `pull_m` | false / 2.0 | b | b 和 a 的木偶的距离缩短 ≥ pull_m |
| `fx` | `[]` | b | 必须收到的画面号（相对号段起点的偏移；`HeroFx.recv_log`） |
| `form` / `stealth` | false | b | 木偶出现过第 17 / 18 位 |
| `pose` | — | b | 木偶放过以它开头的姿势名（`pup.rig.last_name`） |

回调拿到的东西：
- a 的 `ctx`：`{"hub", "p"（Player）, "pup"（b 的木偶）, "duel", "spec", "id", "kit"}`（`:332, 361`）。
- b 的 `ctx`：`{"hub", "p", "pup"（a 的木偶）, "duel", "spec", "id", "role": "b", "step"}`（`:485, 638, 768`）。
- `a_res`：`casts, m1_hits, fruit, last_end, a_lost, whiff_lock, view_disp, view_t3, kit_stat（这一步 kit.stat 里数值键的变化量，不含 *_ms）, ok`（`:406-408, 425`）。
- `b_res`：`units, stun, run_max, disp, pull, fx, bits, poses, ev（air_guard / air_vanish / air_hurt / air_protect / air_tech / air_frozen / air_armor 次数）, pvp（combos / max_hits / escapes / protects / prot_whiffs）, d_a_min, lost`（`:766-767`）。

### 4.5 范例剧本（引魂铃，`_tasks/inherit/yinhun_ling/pvp_spec.gd`，42 行，节选）

```gdscript
extends RefCounted
const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 0.7, "stun": 0.15, "fx": [2, 10]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 9.0, "b": "guard", "expect": "block", "u": 0.7},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.03, "expect": "miss"},
	# 记数不判：看到出手 0.13 秒才闪（真人反应）
	{"name": "e_blink_late", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.13, "expect": "any", "pre_wait": 6.5},
	{"name": "z", "do": "skill", "slot": 1, "dist": 13.0, "expect": "hit", "u": 0.8, "pull": true, "pull_m": 4.0, "fx": [3, 4, 15], "shot_at": 0.15},
	{"name": "q_r", "do": "seq", "seq": [["skill", 2], ["wait", 2.4], ["skill", 3]], "dist": 8.0, "expect": "hit", "u": 2.0, "lo": 0.45, "hi": 1.35, "wait": 2.4, "fx": [5, 7, 9]},
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.2, "lo": 0.3, "hi": 1.4},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [12, 13]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]
```
别的范例：换了 M1 的看姿势 —— 天羽 `{"name": "m1", "do": "m1", "n": 3, "gap": 0.27, "dist": 12.0, "expect": "hit", "u": 1.8, "lo": 0.55, "hi": 1.3, "fx": [2], "pose": "tj0_m1"}`；紫电用 `"do": "fn", "fn": "a_m1_early"` 自己掐节拍；a 这边闪现 —— 逐影 `static func a_flick(ctx)` 里 `p.set("_blink_cd", 0.0); p.blink()`（`_tasks/inherit/zhuying_feixing/pvp_spec.gd:59-63`）；每步补资源 —— `static func a_prep(ctx: Dictionary, s: Dictionary) -> void`（飞花 `pvp_spec.gd:46-50`）。
没有 `pvp_spec.gd` 时用 `DEFAULT_STEPS`（13 步：look / e / e_guard / e_blink / z / q / r / m1 / aw_e / aw_z / aw_q / fin / lock，`inh_pvp.gd:38-52`）。

最少要有的步（`framework.md` 第十三节）：每一招站着挨（`hit` + `u` + 该有的 `stun / disp / pull / fx`）· DESIGN 里每条「怎么破」各一步 · 一条串联（`seq`）· 觉醒各招 · 终结（`fin`）· 外形（`look`）· 状态位 · 换了 M1 的看 `pose` · 最后一条乱打（`spam` + `lock`）。

### 4.6 实测得出的规矩（`framework.md:192-197`）

- **判定在 a 那一端、按 a 看到的 b 的木偶算，木偶比 b 本人落后约 0.1~0.2 秒**。DESIGN 里写「闪现躲」的招，从出手到判定至少 0.4 秒；更快的招写护体 / 走位。
- b 的镜头要对着 a（剧本已处理；自己写 b 侧函数时记得 `target` 设成 a 的木偶）。
- 真人放技能不发 `time_to_hit` 预告：按住护体 0.7 秒没人起手会松成聚气 —— 剧本里 b 的 `guard` 在出手那一刻按、按住时把按下时刻钉在 0.4 秒前（`inh_pvp.gd:662-668`）。
- 擂台的点数封顶（一下 14 点、连续 26 点、之后每秒 13 点）会压大招：单步打超过约 10 单位的只看锁不锁、别看伤害。
- 双开时攻方帧率会掉（所以窗口才开 640×360）。

---

## 5. 脚手架 `.claude/skills/inherit-forge/scripts/new_inherit.py`（531 行）

### 5.1 用法

```bash
cd "$P" && python -I -X utf8 .claude/skills/inherit-forge/scripts/new_inherit.py --list            # 列名录
cd "$P" && python -I -X utf8 .claude/skills/inherit-forge/scripts/new_inherit.py <id> --dry        # 只打印会写什么
cd "$P" && python -I -X utf8 .claude/skills/inherit-forge/scripts/new_inherit.py <id> [--force]    # 真写
```
- **加 `-X utf8`**：`-I` 隔离模式不认 `PYTHONIOENCODING`，Git Bash 里中文输出是乱码（实测）；`-X utf8` 正常。
- 工程根 = 脚本所在目录往上四级（`new_inherit.py:23`）。

### 5.2 对名录里还没有的 id：**跑不了**

`roster()`（`:32-39`）用正则逐行抠 `inherit_defs.gd` 的 `ROSTER`，`main()` 找不到 id 就 `sys.exit("名录里没有 %s（--list 看全部）")`（`:485-487`），`--dry` 也一样。实跑：
```
$ python -I -X utf8 …/new_inherit.py leishen_zeus --dry
名录里没有 leishen_zeus（--list 看全部）
```
所以先得往 `scripts/inherit/inherit_defs.gd` 的 `ROSTER` 末尾加一行（**共用文件**；格式必须和正则一字不差 —— 键的顺序、`"tier"` 一位数字）：
```gdscript
	{"id": "leishen_zeus", "name": "<名字>", "sub": "", "tier": <0..4>, "type": "<beast|elem|arms|soul|relic|guard>", "icon": "res://assets/inherit/icons/leishen_zeus.png", "def": ""},
```
正则（`:37`）：`\{"id": "([^"]+)", "name": "([^"]+)", "sub": "([^"]*)", "tier": (\d), "type": "([^"]+)", "icon": "([^"]+)", "def": "([^"]*)"\}` —— 条目里多一个键（比如给「神阶以上」加个标记字段）这一行就匹配不上 = 又成了「名录里没有」。

**「神阶以上」= tier 5 会让脚手架崩**：`TIER_NAMES / TIER_COL / TIER_UI` 都只有 5 项（`:25-27`），`TIER_NAMES[e["tier"]]` 在 `--list`（`:479`）和生成（`:493-494`）两处直接 `IndexError` —— 名录里只要有一条 tier 5，连 `--list` 都跑不了。绕法（任选，都不用改 skill 里那份）：
1. 把 `new_inherit.py` 拷一份到 `_tasks/inherit/leishen_zeus/tools/`（深度一样，`ROOT` 照样算对），三张表各加第 6 项再跑；
2. 不跑脚手架，照 5.4 的清单手写五个文件（walk 模板全文在 3.2）。

另外两条保护：名录里写了 `def` 的、或 id 是 `hualong / jingang_fozhang` 的，直接拒绝（`:489-490`）；目标文件已存在就「跳过（已有，--force 覆盖）」（`:513-515`）。**`--force` 会把已经写好的 `_tasks/inherit/leishen_zeus/DESIGN.md` 也覆盖成空模板** —— 设计写完以后别带 `--force`。

### 5.3 `--list` / `--dry` 的输出（实跑）

```
46  chaohuang_fenhai       潮皇分海   神阶 兽  号段 2380~2409  空
47  zhuying_feixing        逐影飞星   凡阶 武  号段 2410~2439  可玩（约定路径）
```
（共 48 行，其中 26 枚可玩；神阶 4 枚：化龙 9、赤牙龙噬 20、丹凤还阳 40、潮皇分海 46，后三枚空着。）

对一个已在名录里的空 id（拿 `chiya_longshi` 试的，没写盘）：
```
会写： scripts\inherit\chiya_longshi\def_chiya_longshi.gd 4804 字
会写： scripts\inherit\chiya_longshi\kit_chiya_longshi.gd 3482 字
会写： scripts\inherit\chiya_longshi\poses_chiya_longshi.gd 2620 字
会写： scripts\inherit\chiya_longshi\look_chiya_longshi.gd 899 字
会写： scripts\inherit\chiya_longshi\walk_chiya_longshi.gd 3482 字
会写： _tasks\inherit\chiya_longshi\DESIGN.md 1151 字
前缀 cl20_ · 号段 1600~1629 · kit 节点 ChiyaLongshiKit
下一步：Godot --headless --path . --import（登记 .uid）→ check_load → 走查 --tsb-show=yujian --tsb-only=cl20_e,cl20_z,cl20_q,cl20_r,cl20_aw,cl20_end
```
leishen_zeus 进名录（下标 48）后同理：前缀 `lz48_` · 号段 2440~2469 · kit 节点 `LeishenZeusKit`。真写时每个文件打印「写了： <路径>」，并建空目录 `assets/inherit/leishen_zeus/`（`--dry` 不建）。

### 5.4 生成文件清单和模板内容

| 文件 | 模板 | 内容 |
|---|---|---|
| `scripts/inherit/<id>/def_<id>.gd` | `DEF_T`（`:61-106`） | `extends RefCounted`；`const DUR := 15.0 / CD := 35.0 / WEAK := 1.5`；`const BASE := <品阶色>`、`const AWC := Color(1.0, 0.62, 0.2)`；`const DEF := {…}` |
| `scripts/inherit/<id>/kit_<id>.gd` | `KIT_T`（`:116-229`） | `extends "res://scripts/inherit/kit_inherit.gd"`；四招 = 前方 / 身周一圈 `hit_area` + `Vfx.shockwave`，觉醒 R 放完 `finish_all()` |
| `scripts/inherit/<id>/poses_<id>.gd` | `POSES_T`（`:231-271`） | `const DEF`（6 个姿势）+ `const SEQ`（5 条时间轴） |
| `scripts/inherit/<id>/look_<id>.gd` | `LOOK_T`（`:273-301`） | 外形接口的空实现 |
| `scripts/inherit/<id>/walk_<id>.gd` | `WALK_T`（`:303-425`） | 见 3.2 |
| `_tasks/inherit/<id>/DESIGN.md` | `DESIGN_T`（`:427-470`） | 八节的空模板 |
| `assets/inherit/<id>/` | — | 空目录 |

**def 的 DEF**（代入后；所有值必须是常量表达式）：
```gdscript
const DEF := {
	"name": "<名字>", "title": "上古传承",
	"glyph": "<名字第一个字>",
	"kit": "res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd", "node": "LeishenZeusKit", "look": "res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd",
	"palette": {"base": BASE, "aw": AWC, "ui": <品阶色压暗 3 成>, "ui_aw": Color(0.86, 0.42, 0.08), "btn": BASE, "btn_aw": AWC},
	"desc": "…", "dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "lz48_awk",
	"touch": ["一", "二", "三", "四"], "touch_awake": ["壹", "贰", "叁", "肆"],
	"moves": { "lz48_eat": …, "lz48_awk": …, "lz48_e": …, "lz48_z": …, "lz48_q": …, "lz48_r": …, "lz48_ae": …, "lz48_az": …, "lz48_aq": …, "lz48_ar": … },
	"skills": [
		{"key": "E", "name": "一式", "desc": "…", "cd": 8.0, "mp": 0.0, "awake_name": "壹式", "awake": "…", "awake_cd": 7.0},
		{"key": "Z", …, "cd": 10.0, …, "awake_cd": 9.0},
		{"key": "Q", …, "cd": 12.0, …, "awake_cd": 10.0},
		{"key": "R", …, "cd": 18.0, …, "awake_cd": 3.0, "finisher": true},
	],
}
```
每条招式由 `mv()` 生成（`:109-113`）：
```gdscript
{["aw": true, ]"name": "<名>", "seq": "<时间轴>", "hit": 0.32, "chain": 99.0, "cancel": <end>, "end": <end>, "next": "",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 1, "trauma": 0.2, "push": 0.05, "swords": 0,
	"show": true, "root": true, "armor": true, "fx": "<标签>"}
```
对应关系（`:496-501`）：`eat`（seq `lz48_eat`，fx `eat`，end 0.9，hit 0.3）· `awk`（seq `lz48_awk`，fx `awk`，aw，end 0.8，hit 0.3）· `e / ae`（seq `lz48_push`，fx `e`）· `z / az`（seq `lz48_slam`，fx `z`）· `q / aq`（seq `lz48_burst`，fx `q`）· `r`（seq `lz48_slam`，fx `r`，end 0.9）· `ar`（seq `lz48_slam`，fx `r`，aw，end 1.2，hit 0.4）；其余 end 0.8。

**kit 的骨架**（代入后的要点）：
```gdscript
extends "res://scripts/inherit/kit_inherit.gd"
const Def := preload("res://scripts/inherit/leishen_zeus/def_leishen_zeus.gd")
const Look := preload("res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd")
const FX0 := 2440
const FX_EAT := FX0 + 0       # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 传承结束：pos 人
const FX_HIT := FX0 + 2       # 一圈判定：pos 圈心，roll = 半径 + 1000 × 觉醒
const MV := [["lz48_e", "lz48_ae"], ["lz48_z", "lz48_az"], ["lz48_q", "lz48_aq"], ["lz48_r", "lz48_ar"]]
const U := [[0.6, 0.9], [0.8, 1.2], [0.5, 0.8], [1.2, 2.4]]          # 走查模板读 Kit.U[i][aw]
const RAD := [[3.0, 4.0], [4.0, 5.0], [5.0, 6.5], [6.0, 9.0]]
const AHEAD := [[3.0, 4.0], [4.5, 5.5], [0.0, 0.0], [6.0, 9.0]]

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3:
		return false
	var air := player.air
	return air.kit_move(str(MV[i][1 if aw else 0]), air.pick_target(), false, true)

func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	var aw := move_aw(id)
	if tag == "eat" or tag == "awk":
		_ring_fx(player.global_position, 3.0, aw)
		HeroFx.send(player, FX_EAT, player.global_position, Vector3.UP, 1000.0 if aw else 0.0)
		return
	…
	hit_area(c, r, {"dmg": units(float(U[i][a])), "kb": 18.0 if fin else 8.0, "stun": 0.6, "pstun": 0.5, "heavy": fin, "brk": fin})
	_ring_fx(c, r, aw)
	HeroFx.send(player, FX_HIT, c, Vector3.UP, r + (1000.0 if aw else 0.0))
	if fin:
		finish_all()

func on_fruit_begin() -> void:      _look = Look.attach_half(player, _look_aw())
func on_fruit_end() -> void:        Look.detach_half(player, 0.25); _look = null; HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
func _layer_awaken() -> void:       Look.set_half_aw(player, true)
func _layer_awake_end() -> void:    Look.set_half_aw(player, false)
static func _pal(aw: bool) -> Color
static func _ring_fx(pos: Vector3, r: float, aw: bool) -> void      # if not HeroFx.ok(): return；Vfx.shockwave(pos, Vector3.UP, _pal(aw), clampf(r / 4.0, 0.5, 3.0))
static func remote_fx(kind: int, pos: Vector3, _dir: Vector3, roll: float, _col: Color) -> void   # match kind: FX_EAT / FX_END / FX_HIT
static func warm_nodes() -> Array      # 新着色器 / 新材质各摆一份；骨架返回 []
```
**poses**：姿势 `lz48_hz`（合手）/ `lz48_w`（起手）/ `lz48_m`（出手）/ `lz48_up`（举手）/ `lz48_dn`（下按）/ `lz48_open`（展臂）；时间轴：
```gdscript
const SEQ := {
	"lz48_eat": [[0.12, "lz48_hz", 2], [0.24, "lz48_hz", 0], [0.32, "lz48_m", 1], [0.85, "lz48_m", 0]],
	"lz48_awk": [[0.12, "lz48_hz", 2], [0.24, "lz48_hz", 0], [0.32, "lz48_open", 1], [0.8, "lz48_open", 0]],
	"lz48_push": [[0.14, "lz48_w", 2], [0.24, "lz48_w", 0], [0.32, "lz48_m", 1], [0.7, "lz48_m", 0]],
	"lz48_slam": [[0.14, "lz48_up", 2], [0.24, "lz48_up", 0], [0.32, "lz48_dn", 1], [0.7, "lz48_dn", 0]],
	"lz48_burst": [[0.14, "lz48_hz", 2], [0.24, "lz48_hz", 0], [0.32, "lz48_open", 1], [0.7, "lz48_open", 0]],
}
```
姿势字段（`ar / bl / er / al / alt / el / tw / ln / bp / tl / ll / kl / lr / kr / lz / ft / ak`）的数值见 `new_inherit.py:237-262`；角色本地系 −Z 前、+X 右、+Y 上。
**look**：
```gdscript
const META := "lz48_look"
static func attach_half(hero: Node3D, _aw: bool) -> Node3D      # 骨架只 set_meta、返回 null
static func set_half_aw(_hero: Node3D, _aw: bool) -> void
static func detach_half(hero: Node3D, _fade := 0.25) -> void
static func set_form(_hero: Node3D, _on: bool, _aw: bool) -> void
```
**DESIGN.md 模板八节**：一 定位（一句话 + 对标）· 二 颜色与常驻外形 · 三 四招表（做什么 / 单位 / 冷却 / 怎么破 / 串联）· 四 觉醒四招 · 五 画面 · 六 联机（kind 表、状态位）· 七 走查 · 八 改动记录。

### 5.5 生成之后

1. `--import`（1.2）登记 `.uid`。
2. 1.1 的 a) b)。
3. 骨架走查：`--tsb-only=lz48_e,lz48_z,lz48_q,lz48_r,lz48_aw,lz48_end`，按 SKILL.md:73 应该 6 个标签全 PASS。
4. 自动登记（`inherit_registry.gd`）：能装配（`inherit_defs.get_def` 按约定路径，`:356-371`）、姿势包、号段内的联机画面转发 / 预热（`kits()`）、走查标签。**不用为了新传承去改 combat_poses / hero_fx / tsb_show / air_melee / remote_player**（`SKILL.md:47-50`）；真缺通用接口时只加不改、跑 1.6 / 1.7 回归。
5. 题字补字（`_tasks/ui_kit/font_title_patch.py`）会自动扫 `scripts/inherit/*/def_*.gd` 和 `kit_*.gd`（`SKILL.md:49`）—— 只在导出网页包前需要。

---

## 6. 机器限制和规矩

- **显卡 GTX 1050 Ti，同一时间只跑一个出画面的 Godot 测试**（好几个会话同时双开跑挂过显卡：`DXGI_ERROR_DEVICE_HUNG`，`run_inh_pvp.py:15-17`；memory inherit-pvp-test-tier-bar）。出画面的一律走 `gpu_run.py`；headless 的编译检查不用排。
- gpu_run 的锁只在都用它的人之间有效：别的会话 / 老脚本（`run_hidden.py` 直跑、`fix2_run.sh`、`run_regress.sh`）不认这把锁。**2026-12-07 09:57~09:59 `_shots/` 里有别的会话刚跑出来的日志**（`fjw_out.txt`、`bt_fix_out.txt`、`bt_nofix_out.txt`）—— 这台机器上当时还有别人在跑。
- 用户常同时开着自己的 Godot（游戏窗口 / 别的项目）：帧率和计时会被拖得忽高忽低。报数字前先看 `Get-CimInstance Win32_Process -Filter "Name like 'Godot%'"`；两次自检不叠着跑。
- **隐藏窗口会收到用户的真实按键**（memory xiuxian-godot-workflow:55；farm-planting:38；hero-skin-model:40）：用户同时在玩时，隐藏实例的 `_unhandled_input` 收得到攻击 / 飞行键。tsb_show 只吞鼠标和触摸，键盘不吞。结果里主角做了脚本没让做的事（莫名出招、朝向偏了）先怀疑这个、复跑，别急着当逻辑 bug 查。用户正在玩的时候，隐藏窗口的自检不可信。
- **截图只看 `_shots/preview/*.jpg`**，不读 `_shots` 下的 PNG（memory xiuxian-godot-workflow）。参考大图用 PIL 缩成拼图再看。
- 要杀挂住的 Godot：按 PID 杀（找 run_hidden 起的那个，或用 gpu_run 的 timeout），**不要 `taskkill /IM Godot*.exe`**（会把用户自己开着的编辑器 / 游戏一起杀掉）。
- 隐藏窗口超时：run_hidden 1200 秒、gpu_run 默认 420 秒、`--pvp` 1500 秒。
- 头一回用的着色器在隐藏窗口里现编：第一次吃 / 第一次觉醒的演出会拖长，按时间掐的断言容易挂 → 用 `--touch`（走载入预热）并且新材质都进 `warm_nodes()`。
- 自动化联机测试别打扰正在玩的人：端口隔离（自检 +100）、不抓鼠标（memory lan-presence）；run_inh_pvp 已处理。
- 被拦下的 Bash 命令不要重试（memory xiuxian-godot-workflow）；Git Bash 起不来时走 PowerShell（memory codex-book-3d）。
- 新建 / 覆盖文件前先查有没有别的代理在写（memory concurrent-writers-check）。工作区现在带着别的会话没提交的改动（`git status`：`scripts/player.gd`、`player_melee.gd`、`remote_player.gd`、`warmup.gd`、`back_blur.gd`、`tsb_show.gd` 等 18 个已改文件 + 一批未跟踪文件）。

---

## 7. 部署现状（只描述，没执行）

- **线上地址**：https://jackue4.github.io/-kk/ = 仓库 `jackue4/-kk` 的 `gh-pages` 分支，根目录就是导出的 `index.*`。
- **本地记着的线上最新提交**：`origin/gh-pages` = **`a57ea18`**（2026-12-04 16:11:20 +0800，「修为飘字身后的光晕…」）。这是上次 fetch 时的样子，这次没联网核对 —— **部署前先 `git ls-remote origin gh-pages`**，看线上是谁的提交、以它为底。
- **最近三次部署**（`_tasks/deploy_records/`）：
  | 提交 | 时间 | 方式 | 内容 |
  |---|---|---|---|
  | `a57ea18`（底 `9ac3f9b`） | 12-04 16:11 | **叠包** | 只换 `xp_pop.gdc`、`raid_result_fx.gdc`；pck 55,174,812 → 55,197,836；原生 `--xp-pop-test` 10/10，网页包 `--xp-pop-test --touch`、`--result-test --touch` 各 10/10，0 SCRIPT ERROR |
  | `9ac3f9b`（底 `b7771e3`） | 12-04 15:56 | **整包导出** | 剑的打击感；导出自 `66db758` + 工作区，**顺带把别的会话没提交的 `back_blur.gd` + 着色器带上线了**；网页探针 `--tsb-show=canghong --tsb-only=m1burst,am1 --tsb-air --touch` 0 SCRIPT ERROR |
  | `8679053`（底 `fc3741d`） | 12-04 15:26 | **整包导出** | 剑换 Dao08 刀；导出自 `4a56fac` + 工作区；pck 55,163,748；网页探针 `--tsb-show=canghong --tsb-only=m1,am1 --tsb-air --touch` 0 SCRIPT ERROR |
- **12-04 网页 404**：memory sword-dao-float.md:21 —— 推 `8679053` 时仓库被用户临时改成私有、网页 404，用户说他改回去、不用管。MEMORY 索引那行写「仓库疑似变私有」。之后同一天又推了两次（`9ac3f9b`、`a57ea18`）；现在网页通不通没核对。
- **规矩**（memory web-mobile-deploy）：每次任务完成、自检和网页包浏览器验证都过了就部署，验证没过别推；只动 `gh-pages`，源码提交 / 推送要用户开口。**上次自己部署之后 gh-pages 有别人的提交 → 一律叠包（底 = 线上最新），不整包**；整包导出前先看 `git log origin/gh-pages`、导出后先 pck_diff。批量 / 多会话时只能有一个人推（`SKILL.md:116-117`）。
- **导出预设**（`export_presets.cfg`）：只有一个 `Web` 预设；`export_path = C:/Users/chenyahan/xian_web_export/index.html`；`export_filter = all_resources`；`exclude_filter = _shots/*,*.md,_ref/*,_refs/*,_tasks/*,*.bak*,addons/*,修仙秘技图标/*,reports/*,research_notes/*,diagrams/*,修仙段位徽章/*`；`script_export_mode = 2`（脚本编成 .gdc）；`thread_support = false`（单线程模板）。
  - `_tasks/*` 不进包：`inh_pvp.gd`、`pvp_spec.gd`、`--m1-test`、`--fan3c-test` 在网页包里没有；`scripts/inherit/leishen_zeus/walk_leishen_zeus.gd` 在包里，网页探针页可以跑 `--tsb-show … --tsb-only=lz48_…`。
- **整包**：`"$GODOT" --headless --path . --export-release "Web" <目录>/index.html`。导出前补字三步 `python -I _tasks/ui_kit/font_title_patch.py --patch`、`font_check.py --patch`、`font_brush_subset.py --write` 再 `--import`；导出后 `python -I _tasks/web_mem/patch_index_js.py <index.js>`（音频补丁，整包重导会丢）。导出到单独目录，别覆盖共用的 `xian_web_export`。
- **叠包工具**：
  - `_tasks/realm_halo/pck_overlay_del.py <底.pck> <新导出.pck> <输出.pck> <规则文件>` —— 规则每行：包内路径前缀（换 / 追加）、`-完整路径`（删）、`uid_cache`（合并）。带新脚本 / 着色器 / 贴图也行：小工程里放脚本（连 .uid）、着色器、贴图和 .import，先 `--import` 再 `--export-pack`。
  - `_tasks/web_mem/pck_patch.py <底.pck> <输出.pck> [--from <小工程的 pck> <包内路径>…] [--raw <包内路径>=<本地文件>…] [--setting <项目设置>=<整数>…]`。
  - `_tasks/brawl/deploy/`：`mk_mini.py <工程> <输出>`（建 before / after 两个迷你工程）、`apply_hunks.py <工程> <仓库内路径> <目标源码> <输出> [--crlf]`（把 `git diff HEAD` 的各块套到线上那份源码上）、`rules.txt`（规则文件样例）。
  - 做法：先用「改之前的版本」编一份，.gdc 的 md5 和线上一致才叠（确认线上源码 = 手里这份）。
- **网页验证**：`python _tasks/web_probe/web_probe.py <本地探针页地址> <日志文件> <结束标记> [超时秒]`（无界面 Edge）；探针页 = 拷一份 `index.html` 把 `"args":[]` 改成 `["--", …]`（少了 `--` 游戏收不到参数）；探针页别拷进 gh-pages。本地静态服务走 `.claude/launch.json`。
- **网页发布版的坑**：碰已释放的对象整页崩（`RuntimeError: table index is out of bounds`）；网页版运行时 `add_bus` 会把声音弄哑；背景音乐必须流式；每个新着色器都要预热；兼容渲染器把 ALBEDO 当 sRGB。
- 部署记录的命名：`_tasks/deploy_records/gh-pages_<新提交>_from_<底>.txt`（写：改了什么、底是谁、换了哪几项、pck 大小、验证结果）。

---

## 8. 对雷神传承意味着什么（现成能力 / 限制 / 坑）

1. **脚手架现在跑不了**：名录里没有 `leishen_zeus`；加名录是改共用文件 `inherit_defs.gd`。**tier 5 会让脚手架 `IndexError`**（5.2）；`TIERS` 也只有 5 档，`tier_name(5)` 返回 `""`、`tier_col(5)` 被钳到神阶色（`inherit_defs.gd:268-273`），启灵概率 / 合成价 / 分解 / 融合这些表都是 5 项（`:84, 115-117`）。新品阶怎么落地要负责人定（见第 9 节）；走查 / PvP 工具本身不看品阶。
2. **号段只有 30 个**（2440~2469）：雷神的画面多（闪现雷电、残影、五段普攻、蓄力矛、空间撕裂、插地、四招 × 2、觉醒、终结……）。一个号带变体的办法是用 `roll` 编码（现成的惯例：`数值 + 1000 × 觉醒`，踏云还叠了 `+ 100 × 另一个量`）。
3. **木桩测不了「麻痹」和「按摇杆方向踢飞」**：地面桩挨打不动、没有硬直状态。踢飞看方向用 `--tsb-air`（浮空桩吃击退，读 `_kv` 方向 / `_koff`）；麻痹时长在走查里只能量 kit 自己的计数或用 `air_foe`（2.3 的代码），**真正的验证在 PvP 剧本的 `stun` / `disp` 字段**（量在挨打的真人那边）。
4. **武器插在敌人身上 / 没中就冲过去捡**：两条分支都要有走查 —— 命中分支用正常站位；打空分支用 `_park(30.0)` 或出手后把木桩挪开（`td.position += away * 6.5`）；PvP 里用 `b: "blink"` 让 b 躲掉第一段，再用 `a_check` 读 `a_res.kit_stat` 里的捡矛计数。
5. **闪现残影**：走查里 `player.set("_blink_cd", 0.0); player.set("dash_n", 3.0); player.call("blink")`，方向靠按着的移动键；2 秒寿命用 `wait(2.1)` 后数节点（`s.get_tree().get_nodes_in_group(…)`，佛掌 `fz_walk.gd:924-926` 的数法）。`blink_press` 接口已有自检（`--fan3c-test` 的 `blink_eat / blink_pass`）：返回 true = 闪现归 kit（次数 / 冷却自己扣），返回 false = 照常闪 —— 只是加特效 / 留残影的话多半该返回 false 后在别处挂钩，具体看另一份地图。
6. **蓄力攻击换掉**：现成入口是 `on_charge_release(k, kind) -> bool`（天羽在用）；走查里直接 `kit.call("on_charge_release", 0.8, "fwd")` 或 `air.demo_heavy("fwd", 0.75)`。「在身前缓慢凝结」是蓄力过程中的画面 —— tsb_show 自带的 `cs / csu / csd / acs` 条目只在吃传承之前跑英雄那条路，雷神要自己写 `lz48_cs`。
7. **五段普攻是个状态机**（踢矛 → 蓄力猛冲 → 拔矛连击 → 踢飞后撤 → 子弹时间弹射）：`m1_chain / m1_press / m1_release` 接口有现成自检（`--m1-test`，11 条）。走查里按 `air.call("press_attack")` 推进，每段用 kit 的 `stat` 计数 + `air.get("move_id")` 确认走到了；PvP 的 `do: "m1"` 是固定间隔连按（`gap` 默认 0.27 秒），节奏对不上就用 `do: "fn"` 自己掐（紫电 `a_m1_early`），并用 `pose: "lz48_"` 确认对面木偶放的是新姿势。
8. **子弹时间 / 顿帧**：`s.wait()` 按真实时间（忽略 time_scale），连拍不会被拖慢；但「等判定」要轮询 `_hit_done`，别按真实时间掐（战斗时钟每帧最多走 1/30 秒）。**低帧率（`--fps=24`）必须再跑一遍**：按键时机 / 节拍类逻辑在 24 帧下翻过车（紫电、玄铁）。子弹时间在联机里怎么处理（只慢本机？）走查测不出来，要靠 PvP。
9. **越肩运镜 / 镜头模糊 / 拉远**：软镜头走 `cam_req`（有自检 `--fan3c-test` 的 `cam_req / cam_roll / cam_back / cam_focus / cam_follow`），断言读 `cam.req`、`cam.cine_k`；项目规矩是普通技能不切特写不慢放、觉醒 / 终结才有分镜（memory no-skill-camera-cuts）—— 用户这次点名要 M1 里有越肩运镜和子弹时间，和老规矩有出入（第 9 节）。全局已不开镜头景深（memory back-blur-no-dof），「镜头模糊」得另找办法。
10. **看画面的机位**：默认锁定镜头下正前方的木桩会被主角挡住 → 拍雷矛飞行 / 插在敌人身上用 `fz_look` 的斜看法（木桩横移 7 米 + `air.target = null`）或 `--tsb-side`；远飞的招 `_park(30.0)` 拍飞行段；射地破坏地形在试剑台白格子地上能不能炸出坑要实测，沙地 / 草地用 `--tsb-level=desert / mulan`（那里 `_park` 给 3 秒无敌、境界被设成元婴）。
11. **图会互相覆盖**：试剑台 / 沙地 / 草地 / gl 各档都写同名的 `tsb_yujian_lz48_*.jpg`，每档跑完先拷走再拼（1.4）。拍片必须 `--tsb-show=yujian`。
12. **三把武器**（12-03 起）：`--tsb-show=yujian` = 拳、`canghong` = 剑；法诀武器底下借拳那套、「攻」改成放诀链。雷神换 M1 之后在剑 / 法诀底下是什么表现，至少用 `--tsb-show=canghong` 再跑一遍 `lz48_m1`。memory weapon-system：传承爆发 / 觉醒中锁换手。
13. **PvP 的时间规矩**：判定按 a 那一端落后 0.1~0.2 秒的木偶算 —— 第一段的雷矛、蓄力矛、任何写「闪现躲」的招，从出手到判定 ≥ 0.4 秒；瞬间命中的写护体 / 走位。擂台点数封顶会压大招，大伤害步只看控制别看数字。连段上限 / 起身保护（memory pvp-fight-rules）下五段普攻会不会被规则打断、乱打 9 秒最长连续控制 ≤ 4.6 秒，是必过项。
14. **踢飞方向 = 摇杆朝向**：PvP 里 a 这边在 `do: "fn"` 里 `Input.action_press("move_left")` 再出手；b 那边用 `disp` + `b_check` 里看位移方向。a 的站位固定在 b 的 −X 方向（`_a_place`）。
15. **隐藏窗口里事件型输入不可靠**（2.4）：松开「攻」触发的 `m1_release`、长按转蓄力，在走查里直接调方法，不要指望 `_fire("attack", false)`。
16. **全程托血**：tsb_show 每帧把主角气血托到 ≥ 60、PvP 两边低了就补 —— 「后撤 / 无敌帧 / 反制」类断言读状态和计数，别读「死没死」。
17. **网页版**：`_tasks/` 不进包，联机实测只有原生双开；网页包里能跑的是 walk。新着色器（闪电、空间撕裂、色散、镜头光斑）每个都要进 `warm_nodes()`，手机档铺满屏的别现算噪声（memory mobile-fullscreen-shader-cost），兼容渲染器颜色另看一遍。
18. **回归面**：只写 `scripts/inherit/leishen_zeus/` 和 `assets/inherit/leishen_zeus/` 时不用回归；但这枚注定要动共用文件（至少名录；3C / 蓄力 / 闪现多半还要动 player / air_melee / camera_rig）→ 每动一处跑 1.6（化龙 + 佛掌）+ 1.7（M1 + 3C 接口）；动了名录 / 品阶再跑 1.8。

---

## 9. 没查清 / 要负责人定的

1. **「神阶以上」怎么落到数据上**：新加 tier 5（要动 `TIERS`、启灵概率 / 保底、合成 / 分解 / 融合价、卡面着色器版本、脚手架三张表、可能还有界面按品阶分页的地方），还是名录里记 tier 4、另用一个字段 / def 里的标记表示「超神」？后者不能往 ROSTER 那一行加键（脚手架正则会匹配不上），得放在 def 里。本地图只确认了脚手架和工具链受什么影响，名录 / 界面 / 概率那边没查。
2. **线上现状没核对**：`gh-pages` 是否还是 `a57ea18`、网页 404 好了没有（这次只读、没联网）。部署前 `git ls-remote origin gh-pages` + 开一下网页。
3. **回归基线**：化龙 + 佛掌回归、`--m1-test`、`--fan3c-test` 在 12-03 三把武器 / 12-04 剑改刀之后的工作区上是否还全 PASS，没找到日志。建议开工前各跑一遍留基线（否则后面分不清是谁弄坏的）。
4. **法诀武器下的 M1**：法诀把「攻」改成放诀链 —— 传承的 `m1_chain / m1_press` 在法诀武器下生不生效，没查（属于 air_melee / 武器系统那份地图）。
5. **事件型输入在 tsb_show 里到底派不派发**：依据只有 `tsb_show.gd:1101` 的注释和 lihuo walk 直接调 `m1_release` 的写法，没实跑验证。稳妥做法就是直接调方法。
6. **check_load 的额外参数在 `-s` 模式下收不收得到**：用法写在脚本头注释里（`-- 额外脚本路径`），没实跑。收不到的话它只是少查那几个文件，不会报错 —— 以 1.1 a) 的单文件 `--check-only` 为准。
7. **试剑台白格子地能不能被炸坑 / 犁沟**（蓄力矛「射到地上破坏地形然后插在地上」的走查放哪）：没查 `kit.blast / trench` 在试剑台的表现；佛掌 / 化龙的场景破坏是在 `--tsb-level=mulan / desert` 里看的。
8. **录视频**：这套工具只出逐帧 jpg。项目另有宣传片录制工程（memory promo-trailer-pipeline：xiuxian_promo，离线录像 + 虚拟时钟）和 `_tasks/trailer/make_video.py`，能不能直接拿来录一段雷神连招给用户看，没查。
9. **gpu_run 和别的会话抢显卡**：gpu_run 的锁别人不认（第 6 节）。今天上午机器上有别的会话在跑测试；要不要先确认它们停了再开整套走查 / 双开，由负责人协调。
10. **用户这次的要求和老规矩的出入**：M1 里要越肩运镜 + 子弹时间 + 镜头模糊（老规矩：普通技能不切特写不慢放、全局不开景深）；参考是黑白高对比 + 色散 + 镜头光斑（老规矩：动漫渲染风、平时不用全屏黑白闪）。按「用户给参考时照参考做」（quality-bar.md:19）应以这次为准，但值得在 DESIGN 里写明是用户点名的例外。
