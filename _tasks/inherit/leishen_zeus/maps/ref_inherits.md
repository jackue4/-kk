# 地图：同类传承的写法（食谱）—— 给新传承 leishen_zeus 照着写

> 只读梳理，2026-12-07，分支 raid-block-world 的工作区。行号 = 读取当时的文件，动手前用函数名再定位一次。
> 精读四枚：紫电双斩（近战换 M1 + 雷 + 瞬移）· 天羽剑诀（远程 M1 + 覆盖蓄力 + 逐帧飞行物 + 钉身 + 插地桩 + 准星）·
> 逐影飞星（飞行物扎在人身上 + 闪现改成瞬移到标记）· 玄铁奔雷拳（蓄力后猛冲 + 雷 + 镜头）；另扫引魂铃的 walk / PvP 复审。
>
> 路径缩写（都在 `D:/GodotProjects/修仙游戏/` 下）：
> - `ZD/` = `scripts/inherit/zidian_shuangzhan/`（前缀 `zs22_`，号段 1660~1689，灵阶）
> - `TY/` = `scripts/inherit/tianyu_jianjue/`（前缀 `tj0_`，号段 1000~1029，灵阶）
> - `ZY/` = `scripts/inherit/zhuying_feixing/`（前缀 `zf47_`，号段 2410~2439，凡阶）
> - `XT/` = `scripts/inherit/xuantie_benleiquan/`（前缀 `xb3_`，号段 1090~1119，灵阶）
> - `YL/` = `scripts/inherit/yinhun_ling/`（前缀 `yl5_`，灵阶）
> - `FW` = `.claude/skills/inherit-forge/references/framework.md`（框架总参考，197 行，动手前必读）
> - `AM` = `scripts/air_melee.gd`，`KI` = `scripts/inherit/kit_inherit.gd`，`KB` = `scripts/kit_base.gd`

---

## 0. 先看这一页：对雷神传承意味着什么

| 用户要的 | 现成先例（照抄哪段） | 缺口 / 要自己写的 |
|---|---|---|
| 登记成一枚传承 | 约定路径自动登记：`scripts/inherit/inherit_registry.gd`（`ids()` = 名录里 `def` 留空且存在 `def_<id>.gd`） | **名录里没有 leishen_zeus**（`inherit_defs.gd` ROSTER 26-73 行，48 枚）。必须往 ROSTER 加一条（共用文件，只加不改）。加在末尾 = 下标 48 → 号段 `fx_range` = **2440~2469（只有 30 个号）**、状态位第 8~13 位写 49（6 位够）、脚手架前缀 = 拼音首字母 + 下标 = **`lz48_`**、kit 节点名 **`LeishenZeusKit`**（`new_inherit.py` 50-56 行）。脚手架只认名录里的 id（485-487 行直接退出） |
| 「神阶以上」 | 无 | `inherit_defs.TIERS`（13-19 行）只有凡 0 / 灵 1 / 玄 2 / 天 3 / 神 4。脚手架的 `TIER_NAMES / TIER_COL / TIER_UI` 也只有 5 项（tier 写 5 会越界）。要么 tier 4 + 另做特殊标记，要么加第 6 阶（牵动卡面 / 图鉴 / 抽卡，别的地图管） |
| 每次瞬移带雷电 + 原地留残影 2 秒、后续技能能用 | 闪现钩子 `blink_press()`（`scripts/player.gd` 1291 行调）；瞬移写法 `ZD/kit` `_thunder_flash` 472-505、`_tele` 991-1008；残影 `Vfx.body_ghost` / `Vfx._ghost_node`（`scripts/vfx.gd` 795 / 803）；一串残影 `ZY/zf_fx.gd` `afterimages` 345-361；「地上留一个可被后续利用的东西」的记账法 = 天羽羽桩 `TY/kit` `_stake_add` 1082 / `_tick_stakes` 1099 | **普通闪现放完没有回调**：`player.blink()` 只在扣次数之前问一次 `blink_press`（返回 true = kit 全包）。想「普通闪现照常 + 多留残影」只能 ① 在 `blink_press` 里先做副作用再 `return false`（天羽 1149-1152 就是这么干的），但 1294 行之后还可能因 `dash_n < 1.0` 闪不出 → 钩子里自己先判；或 ② `_tick` 里看 `player.is_dashing()`（`player.gd` 299）的上升沿。`body_ghost` 是「dur 秒内淡到 0」，停 2 秒要自己拿 `_ghost_node` 管寿命（调用方负责释放）。带骨骼的皮肤模型每个残影都要 `bake_mesh_from_current_skeleton_pose()`（`vfx.gd` 821），贵 |
| M1 ①：后空翻踢出雷电武器（远程） | 远程 M1 = 表里第一招带 `proj` / `root`（天羽 `tj0_m1a`）；飞行物逐帧推进 `TY/kit` `_shoot` 842 / `_tick_darts` 863；现成后空翻踢姿势 `f_up`（`scripts/combat_poses.gd` 241-250 + SEQ 477） | 姿势要自己摆「翻 + 踢」合一的；飞行物节点要新写（照 `TY/tj_dart.gd` 168 行） |
| 命中：短暂麻痹 + 武器插在敌人身上 | 两种先例：`TY/tj_fx.gd` `pin()` 457-491（网格 `add_child` 到目标下，目标释放自动清）；`ZY/zf_star.gd` `stick_to(host, at)` 103-109（挂 `Vfx.root`，每帧跟 weakref，宿主没了自己报 `ev = "drop"`）。麻痹 = 命中包的 `stun` / `pstun`（天羽钉身 `kb 0.3, stun PIN_T, pstun PIN_PSTUN`，`TY/kit` 989-999） | 「可被拔出来」的武器 = 逐影那种独立节点更合适（kit 手里一直有它的引用，能问 `host()`、能 `pop_out`） |
| 没命中：冲过去捡起武器、重复第一段 | 插地 `TY/tj_fx.gd` `stake()` 497-536 + 靠近拾回 `_tick_stakes`；逐影扎地 `zf_star.set_ground(at, life)` | **没有「M1 没中就自动冲过去捡」的先例**。底层 M1 表里 proj / show 招永远不算打空（`AM._resolve` 3704-3712 直接 return，不置 `_whiff_lock`），接不接下一段全靠 kit 自己门控（见 2.9） |
| M1 ②：越肩运镜 + 蓄力后猛冲 + 空间波动 + 镜头模糊 | 蓄 → 冲 = 玄铁 Q：`XT/kit` `_brace_begin` 936 / `_brace_tick` 962 / `_rush_begin` 991 / `drive_move` 1024；镜头 `cam_req` 1673-1691（蓄：`dist 0.93-0.05k, height -0.35, fov -4-2k`；冲：`dist 0.85, height -0.4, fov 12, lag 0.1, roll`）；越肩 = 天羽 `cam_req`（`side 1.1, height 0.4, dist 0.62, fov -6, lag 0.08, rate 6`，`TY/kit` 1164）；底层招式字段 `dash_at`（先原地蓄势到点才冲，`AM` 3440-3453）；空间波动 `QiFx.wave` / `CgFx.ring_warp` / `Vfx.space_ring` | **`cam_req` 没有模糊键**（`scripts/camera_rig.gd` 67 行 `REQ_ZERO` 只有 dist/height/side/fov/roll/pitch/lag + focus/follow/rate）。`cam.blur_strength`（26 行）每帧被 `_process` 重算（442 行），kit 写了会被盖；`cam.kick_rush(v)`（368）能把它顶到 `0.75 × rush_view`（603 行）并出速度线 —— 是不是用户要的「镜头模糊」要负责人定 |
| M1 ③：贴身拔出武器、一套炫酷连斩 | 近战 M1 表 = 紫电六斩（`ZD/def` 44-61，底层拳脚判定 + kit 只管画 `_m1_hit` 448）；挂在手上的兵器 `ZD/zs_blades.gd` 104-127；`"auto": true` = 不用再按、到点自己接下一招（`AM` 3468） | 拔出那一下的画面 / 把目标身上的武器节点收掉要自己接 |
| M1 ④：按摇杆朝向踢飞敌人、自己反向后撤 | 摇杆方向 `KI.stick_dir(flat := true) -> Vector3`；击飞 = 命中包 `launch` + `dir` + `kb`；位移按位置走（紫电 `_dash_tick` 654）或 `air.drive_vel`（逐影 `_tick_dash` 700） | 底层招式的 `launch` 只有 "fwd"/"up"/"down"（`AM._knock_dir` 1779）；要任意方向 → 做成 `show` 招、kit 自己 `_hit_one(e, {"dir": 摇杆方向, "launch": "fwd", …})` |
| M1 ⑤：一小段子弹时间 + 镜头快速拉远 + 弹射一把武器 | `Combat.slowmo(low := 0.15, hold_sec := 0.4, ramp := 0.45)`（`scripts/combat.gd` 44，直接改 `Engine.time_scale`，完美闪避在用）；拉远 = `cam_req {"dist": >1, "rate": 大}`；顿帧 `Combat.hitstop(sec, scale := 0.03)` | **规矩冲突**：项目定过「普通技能不切特写、不慢放」（`FW` 坑清单；紫电 DESIGN 94 行明写「不慢放、不切镜头」）。四枚先例里没有任何一枚在 M1 / 平时技能里用 `slowmo`。`Engine.time_scale` 是全局的，联机里对面不会跟着慢。用户这次点名要 → 负责人裁决 |
| 蓄力攻击：身前慢慢凝一把雷电 → 朝准星爆射 → 划过处空间撕裂再闭合 → 落地破坏地形并插着 | 覆盖蓄力 `on_charge_release(k, kind) -> bool`（`TY/kit` 223-227；`AM._release_charge` 1703-1714 调）；准星 `TY/tj_aim.gd`（98 行）+ `aim_point()`（`TY/kit` 1208-1239）；沿路破空 `TjFx.air_split`（`_tick_darts` 936-939 每 `ring` 米一处）、`Vfx.space_crack`、`shaders/air_tear.gdshader`；飞过的线留一拍再淡 `_scar_fx`（`TY/kit` 963-972）；地形破坏 `KB.blast(pos, radius, power, dir)` 272 / `KB.trench(from, to, width, power)` 281 / `Vfx.ground_break(pos, power, hold)`；插地 `TjFx.stake` | 钩子只在**松手那一下**给 kit。「慢慢凝结」的过程画面要 kit 在 `_tick` 里自己看蓄力状态画（`AM.charge_k()` 456 行、`A.CHARGE` 状态；没细读）。翎不够时天羽是 `return super.on_charge_release(k, kind)` 退回英雄重击 |
| 雷电画法 | `XT/xb_bolt.gd`（186 行）：`strike(from, to, w, dur, aw_on, opts) -> Node3D`、`arc(...)`、`jag(...)`；借 `shaders/fj_bolt.gdshader`（墨边 + 本色 + 白芯三层硬边带子），已在包里预热过。`ZD/zs_fx.gd` `bolt` 268 / `sky_bolt` 686 / `rline` 435（方截面锯齿雷棒）/ `step_trail` 371 / `aim_line` 421 / `cloud` 642 / `scorch` 665 / `manga` 697 | 都是各传承自己文件夹里的脚本 —— 能 `load` 来直接调（它们是 static），也可以照抄一份换配色。雷一律「锯齿硬边 + 白芯 + 墨边」，不做柔光 |
| 一个形态位 | 第 17 位 `FORM_FLAG`（`KI`）+ `look.set_form(hero, on, aw)`；第 18 位 `STEALTH_FLAG` | **只有这一个自定义持续位**。武器在不在手、蓄没蓄，只能挑一个用它；别的靠 FX 号 |

其他硬限制（`FW` + 实测结论，详见第九节）：
- 写了「闪现能躲」的招，出手到判定 ≥ 0.4 秒，且**方向 / 落点在按下那一刻锁死**（四枚全都被这个打回过）。
- 擂台点数封顶：一下 14 点、连续 26 点；乱打时对面最长连续动不了 ≤ 4.6 秒（`_tasks/inherit/pvp/inh_pvp.gd` `LOCK_MAX`）。麻痹 + 插身 + 冲刺 + 连斩 + 踢飞这一整套要过这条。
- 加新 `@rpc` 要升 `net.gd` 的 `DISC_TAG` / `arena_net.gd` 的 `A_TAG`（换包）；四枚都没加，全走 `HeroFx.send`。
- 手机档不许常亮点光（`visible = Vfx.lights`）；新着色器 / 材质必须进 `warm_nodes()`。

---

## 1. def 骨架

文件 `scripts/inherit/<id>/def_<id>.gd`，`extends RefCounted`，不写 `class_name`。最完整的范本 = `ZD/def_zidian_shuangzhan.gd`（126 行）。

### 1.1 头部 + DEF 每个字段（原文，`ZD/def` 行 1-34 附近）

```gdscript
extends RefCounted
const DUR := 15.0
const CD := 35.0
const WEAK := 1.5
const ELEC := Color(0.62, 0.3, 1.0)
const WHITE_BOLT := Color(0.66, 0.86, 1.0)
const DEF := {
	"name": "紫电双斩", "title": "上古传承",
	"glyph": "斩",
	"kit": "res://scripts/inherit/zidian_shuangzhan/kit_zidian_shuangzhan.gd", "node": "ZidianShuangzhanKit",
	"look": "res://scripts/inherit/zidian_shuangzhan/look_zidian_shuangzhan.gd",
	"palette": {"base": ELEC, "aw": WHITE_BOLT, "ui": Color(0.42, 0.18, 0.74), "ui_aw": Color(0.3, 0.42, 0.62),
		"btn": Color(0.6, 0.32, 0.96), "btn_aw": Color(0.62, 0.82, 1.0)},
	"desc": "…", "dur": DUR, "cd": CD, "weak": WEAK,
	"awake_move": "zs22_awk",
	"cine_dur": 1.5, "cine_fx": "intro_cine",
	"cine_cam": {"look_up": 0.6, "fov": 52.0},
	"touch": ["雷", "叉", "缠", "千"], "touch_awake": ["霆", "狱", "极", "万"],
	"moves": { … }, "skills": [ … ] }
```

- `name / title / glyph`（单字题字）· `kit`（脚本路径）+ `node`（kit 节点名，走查用它核对）· `look`（外形接口脚本）
- `palette`：`base / aw`（平时 / 觉醒主色）· `ui / ui_aw` · `btn / btn_aw`。**const 里不能调方法**（`Color.darkened()` 之类跑起来才炸）→ 颜色全写成字面量。
- `dur / cd / weak`：四枚全是 15 / 35 / 1.5。
- `awake_move`：传承中觉醒那一下放的招。
- 登场演出：`cine_dur` + `cine_fx`（kit 里的函数名，紫电 / 逐影用 `"intro_cine"`）+ 可选 `cine_cam`；玄铁是另一种写法 `"cine_title": "玄铁奔雷", "cine_sub": "雷劲在身 · 一往无前", "cine_col": BASE`（`XT/def` 24 行）。执行在 `scripts/inherit/inherit_cine.gd`（没读）。
- `touch / touch_awake`：四个触屏键上的单字。
- `skills`：四条，E / Z / Q / R。

### 1.2 招式字段（`FW` 第三节 + `AM` 里读到的）

`name seq hit chain cancel end next dmg kb stun gd stop limb tier trauma push swords` 是每招都写的一整套（见下面原文）；可选：
`launch`（"fwd"/"up"/"down"）· `pstun`（对真人的硬直）· `aw`（觉醒版）· `show`（只摆姿势，判定归 kit）· `root`（原地出手不吸附）· `armor`（霸体）· `fx`（交给 kit 的标签）· `proj`（放飞行物，交给 kit 的 `_layer_proj`）· `auto`（到点自己接 `next`，`AM` 3468）· `lunge` / `lunge_v` / `dash_at`（突进招：先原地蓄到 `dash_at` 再冲，没目标按 `lunge_v` 朝前冲，`AM` 3440-3453）· `reach`（判定多伸多远）· `aoe` · kit 私有字段随便加（紫电的 `beat`）。

时间轴含义：`hit` 判定时刻 · `chain` 下一招最早接上的时刻（99 = 不能接）· `cancel` · `end` 收招。底层在 `_t >= hit - 0.04` 之后的按键才记成「接下一招」（`AM._consume` 1095）。

### 1.3 三种招各一条原文

**近战 M1**（底层拳脚判定，kit 只管画；`ZD/def` 44-46）：
```gdscript
"zs22_a1": {"name": "紫电·反斩", "seq": "zs22_a1", "hit": 0.08, "chain": 0.17, "cancel": 0.14, "end": 0.42, "next": "zs22_a2", "dmg": 0.35, "kb": 2.5, "stun": 0.46, "gd": 1.0, "stop": 0.04, "limb": "lh", "tier": 0, "trauma": 0.12, "push": 0.02, "swords": 0, "pstun": 0.36, "beat": 0.13, "fx": "m1"}
```
M1 收尾打飞（`ZD/def` 59-61）：
```gdscript
"zs22_a6": {… "hit": 0.14, "chain": 99.0, "cancel": 0.3, "end": 0.62, "next": "", "dmg": 0.9, "kb": 28.0, "stun": 0.9, "gd": 2.0, "stop": 0.11, "limb": "rh", "tier": 1, "trauma": 0.4, "push": 0.08, "swords": 0, "launch": "fwd", "fx": "m1"}
```
觉醒 M1 是另一张表 `zs22_b1~b6`（63-80 行：`"aw": true`、复用同一个 `seq`、多 `"reach": 0.4`）。

**远程 proj M1**（`TY/def` 41-43）：
```gdscript
"tj0_m1a": {"name": "翎射", "seq": "tj0_m1a", "hit": 0.1, "chain": 0.24, "cancel": 0.2, "end": 0.42, "next": "tj0_m1b", "dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 1.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "proj": "feather", "root": true, "fx": "m1"}
```
蓄力松手放的那一招（不在 M1 表里，kit 用 `kit_move` 放；`TY/def` 60-62）：
```gdscript
"tj0_cshot": {"name": "剑翎贯日", "seq": "tj0_cshot", "hit": 0.12, "chain": 99.0, "cancel": 0.35, "end": 0.5, "next": "", … "tier": 1, … "proj": "lance", "root": true, "fx": "m1"}
```

**show 技能**（`ZD/def` 82-84）：
```gdscript
"zs22_e": {"name": "雷步", "seq": "zs22_step", "hit": 0.15, "chain": 99.0, "cancel": 0.62, "end": 0.66, "next": "", "dmg": 0.0, … "tier": 1, … "show": true, "root": true, "fx": "e"}
```
吃下去 / 觉醒开场 / 终结（`ZD/def` 35-41、107-109）：
```gdscript
"zs22_eat": {"name": "紫电双斩", "seq": "zs22_eat", "hit": 0.3, "chain": 99.0, "cancel": 0.8, "end": 0.85, "next": "", "dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "limb": "rh", "tier": 0, "trauma": 0.0, "push": 0.0, "swords": 0, "show": true, "root": true, "armor": true, "fx": "eat"}
"zs22_ar": {"aw": true, "name": "万雷归一", "seq": "zs22_fin", "hit": 0.2, "chain": 99.0, "cancel": 1.95, "end": 2.0, … "tier": 2, … "show": true, "root": true, "armor": true, "fx": "r"}
```
觉醒开场另加 `"aw": true, "cancel": 99.0, "fx": "awk"`。只有吃 / 开场 / R / 终结带 `armor`（天羽、玄铁同）。

不在招式表里的招：玄铁 Q 冲锋本身是 `drive_move` 接管，表里只有收尾的 `xb3_slam`（`XT/def` 40-43）。

### 1.4 skills 原文

```gdscript
{"key": "E", "name": "雷步", "desc": "…", "cd": 6.0, "mp": 0.0, "awake_name": "雷霆步", "awake": "…", "awake_cd": 6.0},
…
{"key": "R", …, "cd": 15.0, "mp": 0.0, "awake_name": "万雷归一", "awake": "…", "awake_cd": 3.0, "finisher": true},
```
`desc` / `awake` 里把数值、射程、怎么破都写给玩家看（逐影那几条最详细，`ZY/def` 70-77）。四枚的 R 觉醒都是 `"awake_cd": 3.0, "finisher": true`。

---

## 2. kit 结构

文件 `scripts/inherit/<id>/kit_<id>.gd`，第一行 `extends "res://scripts/inherit/kit_inherit.gd"`。最小骨架 = 脚手架模板 `new_inherit.py` 116-229 行（四招一圈判定，走查能过）。

### 2.1 基类给的东西（`KI` 415 行 + `KB` 356 行）

- 成员：`player`、`hero_kit`、`inh_id`、`def`、`cds` / `cds_aw`（冷却数组）、`stat`（计数字典，走查 / PvP 读）、`_fin_pending`、`_gen`（代数，延时回调认它）。
- 状态：`_fr()` `_fruit_on()` `_locked()` `_is_layer(id)` `_aw(i)` `_look_aw()` `move_aw(id)` `pal_col(aw)` `slot_locked(i)`。
- 出招流水：`press(i)`（`KI` 176-190：拒绝 → `_pay` → `_cast(i, aw)` 成功 `_commit` 否则进缓冲）· `_commit(i, aw)`（163-173：扣 mp、写冷却、发 `combat_event "air_skill"`）· `tick(dt)`（240-253：冷却、缓冲、`_tick(dt)`）· `release(i)`（`KB` 117，松开技能键）。
- 判定（`KB`）：
  - `func near_target(r: float) -> Node3D`（191）
  - `func aim_dir(t: Node3D = null) -> Vector3`（199）
  - `func hit_area(center: Vector3, radius: float, info: Dictionary, skip: Array = []) -> int`（209）
  - `func hit_line(from: Vector3, dir: Vector3, length: float, width: float, info: Dictionary, skip: Array = []) -> int`（228，width 是半径）
  - `func _hit_one(e: Node3D, info: Dictionary) -> int`（`KI` 257-268 覆盖：写 `info["inh"] = true`、乘熟练倍率；返回 < 0 = 没打上（被挡 / 保护），1 = 被护体挡）
  - `func blast(pos: Vector3, radius: float, power := 1.0, dir := Vector3.ZERO) -> void`（272，power 1 = 普通重手，1.5 以上 = 大招）
  - `func trench(from: Vector3, to: Vector3, width: float, power := 1.0) -> void`（281）
  - `func floor_y(p: Vector3) -> float`（291）· `func alt() -> float`（296）· `func units(u: float) -> float`（301，`player.air._base() * u`，**已含觉醒 ×1.3**）
- 小工具（`KI`）：`stick() -> Vector2`、`stick_dir(flat := true) -> Vector3`、`land_now(force := false) -> bool`、`static ghost_alpha(root, a)`、`m1_held() -> bool`、`finish_all()`（274-276：`player.air.end_awaken(); _fin_pending = true`）。
- 命中包 `info` 的键：`dmg kb stun pstun heavy brk launch dir contact ranged chip`。`kb` 手感：2.5 轻 / 8 中 / 18~24 推飞（`FW` 第五节）。缺省 `stun 0.6 / kb 6.0`（`KB` 250-258）。

### 2.2 头部（`ZD/kit` 18-55）

```gdscript
const Def := preload("res://scripts/inherit/zidian_shuangzhan/def_zidian_shuangzhan.gd")
const Look := preload(".../look_zidian_shuangzhan.gd")
const ZsFx := preload(".../zs_fx.gd")      # 自己文件夹里的可以 preload
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1660
const FX_EAT := FX0 + 0 … const FX_Z_AIM := FX0 + 21      # 每个号后面注释 pos / dir / roll 各是什么
const MV := [["zs22_e", "zs22_ae"], …]                      # 每槽 [平时, 觉醒]
const M1 := […]   const M1_AW := […]
```
所有可调数值写成 kit 顶上的常量（走查用 `Kit.E_U` 之类直接读）。

### 2.3 `on_fruit_begin` / `on_fruit_end`（`ZD/kit` 1307-1329，原文）

```gdscript
func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	_marks = 0
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())
	if _beat == null or not is_instance_valid(_beat):
		_beat = ZsBeat.new()
		_beat.set("kit", self)
		add_child(_beat)

func on_fruit_end() -> void:
	_hide(false)
	_reset_state()
	_marks = 0
	if _beat != null and is_instance_valid(_beat):
		_beat.queue_free()
	_beat = null
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()
```
- `super` 里 `_gen += 1`（开始 / 结束都加）。结束时要把场上自己的东西全收掉：天羽 `_clear_all`（`TY/kit` 1365-1382：飞行物 `finish`、桩 `queue_free`）、逐影 `_clear_all(dust)`（1201-1207：影位先发 roll 9 的 FX_STICK 让远端删，再 `pop_out`）。
- 要听战斗事件的在这里连 / 断：逐影 `player.melee.combat_event.connect(_on_cev)`（`ZY/kit` 1181-1183 连、1195-1197 断）；玄铁 `_on_event(kind, info)`（`XT/kit` 221-242，`"air_hit"` 的 `info.t / id / dmg / layer`，`layer == false` = 英雄招）。
- 吃下去那一招：框架会放 `def` 的 eat；玄铁是自己 `player.air.kit_move("xb3_eat", null, false, false)`（342-355）。
- 觉醒换色：`_layer_awaken()` → `Look.set_half_aw(player.hero, _look_aw())`；`_layer_awake_end()` → `Look.set_half_aw(player.hero, false)`。

### 2.4 `_cast`（`ZD/kit` 324-335，原文）

```gdscript
func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _flurry.is_empty() or not _fin.is_empty() or not _dash.is_empty():
		return false
	var air := player.air
	var id := str(MV[i][1 if aw else 0])
	if i == 3 and not aw:
		var t := air.pick_target()
		if t == null or Proj.aim_of(t).distance_to(player.center()) - Proj.body_r(t) > R_RANGE + 4.0:
			var nt := _nearest_foe(player.center(), R_RANGE + 4.0)
			t = nt if nt != null else t
		return air.kit_move(id, t, false, t == null)
	return air.kit_move(id, air.pick_target(), false, true)
```
- 底层签名：`func kit_move(id: String, t: Node3D = null, opener := false, pick := true) -> bool`（`AM` 5176-5198）。拒绝的情况：不在空战 / 死了 / 大招中 / 受击、被打飞、对波、被擒、蓄力（`A.CHARGE`）、重击（`A.SMASH`）等状态 / `state == A.ATTACK and not _hit_done`（上一招还没判定）。`target == null` 时朝镜头前方出手。
- **按下那一刻锁瞄准**放这里：天羽 `_z_dir = _aim_dir(_chest(), t1)`、`_r_center = _r_pick()`（`TY/kit` 324-338）。
- 不走招式表的招直接在这里开状态机：玄铁 Q `return _brace_begin(aw)`（`XT/kit` 272-290）。
- 多段弹药 / 再按一次的：逐影覆盖 `_commit`（146-155）+ `skill_charges(i) -> Vector2i`（162-165）；天羽覆盖 `press(i)`（308-321：悬停中再按 Q = 退出）；玄铁 `press(i)`（256-264：冲锋中再按 = 急停）+ `release(i)`（267-269：`_brace["rel"] = true`）。

### 2.5 `_layer_fx`（`ZD/kit` 377-405，原文）

```gdscript
func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void:
	var aw := move_aw(id)
	if tag == "m1":
		if phase == "start":
			_m1_start(id, aw)
		elif phase == "hit":
			_m1_hit(id, aw, data)
		return
	if phase == "start":
		_on_start(tag, id, aw)
		return
	if phase != "hit":
		return
	match tag:
		"eat": _eat_hit(aw)
		"awk": _awk_hit()
		"e": _e(id == "zs22_ae")
		"z": _z(id == "zs22_az")
		"q": _q(id == "zs22_aq")
		"r":
			if id == "zs22_ar": _fin_go()
			else: _r()
```
- `phase` = `"start"`（起手那一帧）/ `"hit"`（到 `hit` 时刻）。`data`（`AM._resolve` 3775）：`{"hit": bool, "target": 节点或 null, "dir": 击退方向, "pos": 接触点}`；show / proj 招只有 `{"hit": false, "dir": kd}`（3708-3711）。
- 逐影是一招一个 tag（"e"/"ae"/"z"/"az"…，`ZY/kit` 220-252）。
- 近战 M1 每刀的画面 `_m1_hit`（448-468）：`_cut_hit = bool(data.get("hit", false))`、`data.get("pos", c + fwd)`、`ZsFx.m1_slash(c, fwd, step, aw)`、`Sfx.play("blade_cut" if _cut_hit else "swing", …)`。
- 改这一刀的伤害（完美加成，`_m1_start` 420-426）：
  ```gdscript
  var a: Dictionary = (player.air._atk as Dictionary).duplicate()
  a["dmg"] = float(a["dmg"]) * PERFECT_K
  player.air._atk = a
  ```
- 中途换姿势 `player.air.rig.play("zs22_flx")`；提前收招 `_end_move(id)`（1011-1014：`if air.state == air.A.ATTACK and air.move_id == id: air._to_idle()`）。

### 2.6 `_layer_proj`（`TY/kit` 230-240，原文）

```gdscript
func _layer_proj(kind: String, move_id: String, t: Node3D) -> void:
	var aw := move_aw(move_id)
	match kind:
		"feather":
			var seg := 0
			for i in 3:
				if str(M1_BASE[i]) == move_id or str(M1_AW[i]) == move_id:
					seg = i
			_m1_volley(seg, aw, t)
		"lance":
			_lance(aw, t)
```
`kind` = 招式表的 `proj` 字符串；`t` = 底层这会儿的目标（可能 null）。底层先调 `on_proj` 再发一次 `_layer_fx(tag, "hit", …)`（`AM` 3704-3709）。

### 2.7 `_tick` + 延时队列（`ZD/kit` 1234-1286）

```gdscript
func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])

func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)                # 战斗时钟：顿帧时不走、每帧封顶 1/30 秒
	…各分步状态机 tick（_dash_tick / _xw_tick / _field_tick / _flurry_tick / _fin_tick）…
	if not _evs.is_empty():
		var due: Array = []
		for k in range(_evs.size() - 1, -1, -1):
			var ev: Array = _evs[k]
			ev[0] = float(ev[0]) - cdt
			if float(ev[0]) <= 0.0:
				_evs.remove_at(k)
				due.append(ev)
		due.reverse()
		for ev: Array in due:
			if int(ev[1]) == _gen and _fruit_on():
				(ev[2] as Callable).call()
```
延时判定一律走这个队列（认 `_gen`、走战斗时钟），不要 `create_timer`。纯画面的延时放节点自己的 tween 上（第九节 Lambda capture）。

### 2.8 伤害小工具 `_strike`（`ZD/kit` 1219-1229，原文）

```gdscript
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": bool(opt.get("brk", false)), "launch": str(opt.get("launch", "")), "dir": d}
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	return _hit_one(e, info) >= 0
```
- `Proj` = `preload("res://scripts/spell_projectile.gd")`（不是 proj.gd）：`Proj.targets(tree)`、`Proj.alive(e)`、`Proj.aim_of(e)`、`Proj.body_r(e)`。
- 找人：`_foes()` / `_foes_in(c, r)` / `_nearest_foe(c, r)`（`ZD/kit` 1180-1206）；`static _seg_dist(p, a, b)`（1209）。
- chip（只扣血不打断，`ZD/kit` 898-901）：`{"dmg": units(u), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "heavy": false, "launch": "", "dir": …}`。
- 一条线的冲斩：`hit_line(c0, dir2, c0.distance_to(to_c) + 0.5, 1.1, {"dmg": units(Z_DASH_U), "kb": 6.0, "stun": 0.5, "pstun": 0.35, "heavy": true, "dir": dir2})`（`ZY/kit` `_z` 633-687）。
- 打击感三件套：`Combat.hitstop(0.035~0.12)` + `player.cam.add_trauma / fov_punch / impact / kick_rush / slam / push_in`（`camera_rig.gd` 334-383）+ 音效。

### 2.9 换 M1：`m1_chain` / `m1_press` / `m1_release`

底层说明原文在 `AM` 997-1005。

```gdscript
# ZD/kit 163-166：近战表
func m1_chain() -> Array:
	if not _fruit_on():
		return []
	return M1_AW if _look_aw() else M1

# TY/kit 216-219：远程表，弹药没了退回英雄拳脚
func m1_chain() -> Array:
	if not _fruit_on() or _locked() or ammo < 1.0:
		return []
	return M1_AW if _look_aw() else M1_BASE
```
- 返回的是招式 id 数组（都在 `def.moves` 里）。`AM._m1_sync()`（1020-1028）在每次吃按键（`_consume` 1059）和每帧（3074）都问一次：表和上次不一样就直接换 `ATK` —— **kit 可以按自己的状态随时换一张表**。
- 起手哪一招：`AM._link_id()`（1392-1398）= `ATK[0]`；如果上一招刚收（`Moves.LINK` 窗口内）且它的 `next` 在表里，就从 `next` 接。
- 连下去：`AM._next_id()`（1131-1132）kit 表**只认每招的 `next`**，不接英雄的摇杆派生、不接空中连击。
- 第一招是 `proj` / `root` = 远程 M1：远处目标也原地出手，不冲、不转蓄力（`AM._begin_combo` 1369-1371、`_m1_rooted` 1053）。
- 打空：只有底层拳脚判定的招会置 `_whiff_lock`（有目标却没打着 → 这一招接不了下一段，`AM` 3769-3774）；`proj` / `show` 招不会。
- 带 `launch` 的招判定后再按 = 瞬身追击或没反应（`AM._consume` 1087-1092）→ 表里放了 `launch` 就等于这一套到头。

```gdscript
# ZD/kit 253-272：m1_press 只记按键时刻，返回 false（连段照常出）
func m1_press() -> bool:
	var air := player.air
	if not _fruit_on() or air.state != air.A.ATTACK or not _is_m1(air.move_id) or _press_id == air.move_id:
		return false
	_press_id = air.move_id
	…
	return false
```
- `m1_press()` 返回 **true** = 这一下归 kit：不出连段、不进缓冲、按住也不转蓄力（`AM._m1_kit_press` 1036-1043）。玄铁没用它（冲锋中直接在 `_tick` 里读 `Input.is_action_just_pressed("attack")`，`XT/kit` `_rush_tick`）。
- `m1_release()`：kit 有这个方法就每次松开都调（`AM` 940、1046-1049）。
- 攻击键上的字：`btn_text("attack")` → 紫电 "斩"（351）、天羽 "射"（1173）。锁住攻击 `attack_locked() -> bool`（`AM._consume` 1063；`XT/kit` 293）。

**对雷神的 M1 五段**，两条路都有先例支撑：
- 表驱动：`m1_chain()` 按「武器在手 / 插在人身上 / 掉在地上」返回不同的表，段与段用 `next` 串，连着出的小段用 `"auto": true`，蓄后猛冲用 `dash_at`（或 `show + root` 招 + kit 自己按位置走）。
- kit 接管：`m1_press()` 返回 true，自己 `player.air.kit_move(下一段 id, 目标, false, false)`（注意上一招没判定完会被拒）。
- 无论哪条，「第一段中没中」只能 kit 自己知道（飞行物在 kit 手里），底层不会替你断连。

### 2.10 覆盖蓄力 `on_charge_release`（`TY/kit` 223-227，原文）

```gdscript
func on_charge_release(k: float, kind: String) -> bool:
	if not _fruit_on() or _locked() or ammo < float(CS_COST):
		return super.on_charge_release(k, kind)
	_cs_k = clampf(k, 0.0, 1.0)
	return player.air.kit_move("tj0_cshot", player.air.target, false, true)
```
底层（`AM._release_charge` 1703-1714）：`k` = 蓄了几成（0~1），`kind` = 松手时摇杆方向（"up"/"down"/"fwd"）；调 kit 之前已经把 `state = A.IDLE`。返回 true = kit 接了；false = 照常重击 `_start_smash`。基类缺省转给英雄 kit（`KI` 297-300）。真正出手在 `_layer_proj("lance", …)` → `_lance(aw, t)`（`TY/kit` 287-303）。

### 2.11 `blink_press`（两种写法）

接管（`ZY/kit` 478-499，原文）：
```gdscript
func blink_press() -> bool:
	if not _fruit_on() or _locked() or player.dead:
		return false
	if not _flick.is_empty():
		return true
	var s := newest_anchor()
	if s == null:
		return false
	if player.dash_n < 1.0:
		return false
	player.dash_n -= 1.0
	player._blink_cd = FLICK_DELAY + Player.BLINK_CD_AIR
	if player.st == Player.St.AIR:
		player.air.on_blink()
	s.call("flash")
	HeroFx.send(player, FX_STICK, s.global_position, Vector3.UP, 3.0 + (1000.0 if _look_aw() else 0.0))
	_flick = {"t": FLICK_DELAY, "star": weakref(s), "gen": _gen}
	_lag_t = FLICK_DELAY + FLICK_GLIDE
	_rig_play("zf47_flick")
	ZfFx.shadow_in(player.center(), _look_aw(), 0.7)
	_st("flick_req")
	return true
```
只做副作用、闪现照常（`TY/kit` 1149-1152）：
```gdscript
func blink_press() -> bool:
	if _hover > 0.0:
		_hover_end("blink")      # 闪现 = 提前退出悬停，闪现照常
	return false
```
调用点 `scripts/player.gd` 1280-1336 `blink()`：前面的禁闪检查（冷却 `_blink_cd`、`_dash_left`、神识压制、`air.can_blink()`）过了才问 kit；返回 true 之后底层什么都不做（次数 / 冷却 / `air.on_blink()` 全归 kit）；返回 false 之后才扣 `dash_n`（不够就 `return false` 闪不出，1294-1296）。`Player.DASH_MAX := 2.0`、`DASH_REGEN := 2.2`、`BLINK_CD_AIR := 0.18`（`player.gd` 45-49）。

### 2.12 瞬移本体（`ZD/kit` `_thunder_flash` 472-505，原文节选）

```gdscript
var to: Vector3 = player.air.safe_spot(tc, want)      # 落点合法性：不进墙 / 不进地形；不行返回 Vector3.INF
if to == Vector3.INF:
	return
var old := player.global_position
Vfx.body_ghost(player.visual, ZsFx.main(aw), 0.25, 0.2)
player.global_position = to
player.velocity = Vector3.ZERO
if player.cam != null and player.cam.has_method("warp_follow"):
	player.cam.call("warp_follow", old - to)
var back := -d
player.face_now(atan2(-back.x, -back.z))
player.air.face_yaw = atan2(-back.x, -back.z)
player.air.has_face = true
…
ZsFx.step_trail(c0, c1, aw)
HeroFx.send(player, FX_FLASH, c0, c1 - c0, 1000.0 if aw else 0.0)
```
- `func safe_spot(pivot: Vector3, want: Vector3) -> Vector3`（`AM` 1584-1592，want 是脚底坐标）。
- 逐影 `_do_flick(s)`（`ZY/kit` 545-596）：落点 `_free(hc, hc + _behind_dir(host) * BEHIND)`、`player.enter_air_combat()`、`feet.y = maxf(feet.y, floor_y(feet) + 0.02)`、残影 `ZfFx.afterimages(player.visual, from, feet, aw, 5)`、`player.air.target = host`、`_focus_wr / _focus_t = 0.6`（双人取景把他框进来）。镜头见 2.13。
- 按位置走的冲刺（不是瞬移）：紫电 `_dash_begin` 636-650（射线量撞墙前的长度）/ `_dash_tick(cdt)` 654-690（每帧 `player.global_position = p; player.velocity = Vector3.ZERO; air.drive_vel = Vector3.ZERO; air.face_yaw = …; air.has_face = true`，线段判定 `_seg_dist(Proj.aim_of(e), a, b) <= E_W + Proj.body_r(e)`，招被打断 `air.state != air.A.ATTACK` 就 `_dash_end(true)`）。

### 2.13 `cam_req`（软镜头）

接口说明原文在 `scripts/camera_rig.gd` 61-67：每帧问一次，返回字典只写要变的键，各量按 `rate` 指数平滑（缺省 4），不硬切；kit 返回 `{}` 就平滑回原样。键：`dist`（距离倍数）· `height`（取景中心抬高，米）· `side`（横移，米，+ 右）· `fov`（视野加，度）· `roll`（弧度）· `pitch`（只歪视角）· `lag`（0~1 取景中心慢跟）· `focus`（Node3D 双人取景）· `follow`（Node3D 取景中心换成它）· `rate`。

```gdscript
# ZD/kit 356-374
if not _flurry.is_empty(): … return {"follow": ft, "dist": 1.2, "rate": 7.0}            # 绕着目标瞬移时镜头钉在目标上
if not _fin.is_empty(): …  return {"follow": nt, "dist": 1.5, "height": 2.2, "pitch": 0.14, "rate": 3.0}
if air.state == air.A.ATTACK and _is_m1(air.move_id): d["dist"] = 0.88; d["rate"] = 5.0   # M1 中贴近
if _flash_t > 0.0: d["fov"] = 8.0; d["rate"] = 12.0                                       # 瞬移后 0.3 秒视野一冲

# TY/kit 1155-1165：越肩
return {"side": 1.1, "height": 0.4, "dist": 0.7 if _hover_aw else 0.62, "fov": -6.0, "lag": 0.08, "rate": 6.0}

# XT/kit 1673-1691：蓄 → 冲
if not _brace.is_empty():
	var k := clampf(float(_brace["t"]) / Q_MAX, 0.0, 1.0)
	return {"dist": 0.93 - 0.05 * k, "height": -0.35, "fov": -4.0 - 2.0 * k, "rate": 7.0}
if not _rush.is_empty():
	var roll := clampf(-float(_rush["turn_v"]) * 0.05, -0.06, 0.06)
	return {"dist": 0.85, "height": -0.4, "fov": 12.0, "lag": 0.1, "roll": roll, "rate": 6.0}

# ZY/kit 600-621：瞬移
r["fov"] = 5.0; r["rate"] = 10.0 … r["lag"] = FLICK_LAG(0.6); r["rate"] = 30.0 … r["focus"] = f … r["dist"] = 1.7; r["pitch"] = -0.45
```
- 天羽实测：空战本来就有 1.25 米的右肩偏移，`side 1.1` 合起来在右肩后 2.35 米（`TY` DESIGN 213 行）。
- 瞬移时的镜头（逐影实测，DESIGN 139-141）：`cam.warp_follow(旧 − 新)` 在近身斗法里最多只留 4 米滞后（`WARP_MAX`），10 米的瞬移 0.1 秒就追上、看不出从哪闪到哪 → 24 米以内改成 `cam_req` 的 `lag 0.6`（读招时 `rate 30` 升起来、瞬移后再留 0.32 秒）+ 瞬移那一帧 `warp_follow(Vector3.ZERO)`（只为挡住镜头架自己的换位判断）；超过 24 米才 `warp_follow(from - feet)`。
- 一次性的镜头冲击不走 cam_req：`cam.fov_punch(deg)`、`add_trauma(v)`、`kick_rush(v)`（速度线）、`impact(v)`（冲击帧）、`push_in(v)`、`slam(power)`。玄铁起冲：`cam.fov_punch(8.0); cam.add_trauma(0.25); cam.kick_rush(0.8); Combat.hitstop(0.04)`（`XT/kit` 1012-1016）。

### 2.14 `drive_move`（接管移动）

```gdscript
# TY/kit 1120-1127：悬停慢移
func drive_move(dt: float, want: Vector3) -> Variant:
	if _hover <= 0.0 or not _fruit_on() or player.st != Player.St.AIR or player.dead:
		return null
	var v := Vector3(want.x * Q_MOVE_K, want.y * Q_VERT_K, want.z * Q_MOVE_K)
	…
	return v

# XT/kit 1024-1081：蓄力原地、冲锋接管
func drive_move(dt: float, _want: Vector3) -> Variant:
	if not _fruit_on():
		return null
	if not _brace.is_empty():
		return Vector3.ZERO
	if _rush.is_empty():
		return null
	…
	var spd := float(_rush["spd"]) * clampf(float(_rush["t"]) / 0.1, 0.35, 1.0)     # 起步 0.1 秒内渐加
	…限转向角速度、贴地跟地形：v.y = clampf((fy + float(_rush["alt0"]) - player.global_position.y) * 12.0, -30.0, 30.0)…
	player.air.face_yaw = atan2(-d.x, -d.z)
	player.air.has_face = true
	return v
```
返回 `Vector3` = 这一帧的速度（接管），`null` = 照常（`player.gd` 1457-1470）。玄铁蓄力段要求 `air.state == air.A.IDLE`（或已判定的 ATTACK → `air._to_idle()`），`air.rig.play("xb3_brace")` 自己摆姿势；被打（`air.state != IDLE`）即断（`_brace_tick` 965）。另有 `jump_press() -> bool`（`TY/kit` 1130-1146）、`btn_act(id)`（1179-1182）、`touch_text(i)`（1185-1188）。

### 2.15 `hurt_hook`

```gdscript
# TY/kit 1196-1204
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if _hover <= 0.0:
		return {}
	if bool(info.get("heavy", false)) or bool(info.get("brk", false)):
		_hover_end("break")
		return {}
	var one := info.duplicate()
	one["kb"] = float(one.get("kb", 6.0)) * Q_KB_K
	return {"info": one}
```
返回值（`AM` 4135-4144）：`{}` 照常 · `{"res": n}` kit 已结算完 · `{"info": {...}}` 换掉这一下的参数。玄铁返回 `{}` 只顺手扣雷劲（`XT/kit` 246-251）。

### 2.16 `net_bits`

```gdscript
# ZD/kit 342-348
func net_bits() -> int:
	var b := 0
	if _aura_t > 0.0:
		b |= FORM_FLAG
	if _hidden:
		b |= STEALTH_FLAG
	return b
# TY/kit 1191：return FORM_FLAG if _fruit_on() and _hover > 0.0 else 0
# XT/kit 301：FORM_FLAG if _full else 0
```

### 2.17 `remote_fx` + `warm_nodes`

见第四节。签名固定：`static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void`；`static func warm_nodes() -> Array`（紫电 `return ZsFx.warm_nodes()`；逐影 `ZfFx.warm_nodes() + Look.warm_nodes()`）。

### 2.18 常用画面 / 音效调用（四枚里出现过的写法）

`QiFx.wave(c, r, col, dur, 往里收?, strength[, delay])` · `CgFx.ring_warp(pos, normal, r, col, dur, strength)` · `CgFx.needles(g, Vector3.UP, kind, col, false, reach, dur, width, n)` · `Vfx.space_ring(pos, radius, color, dur := 0.5, strength := 0.05)` · `Vfx.space_crack(pos, color, size, branches, dur := 0.45, fork := 0.0)` · `Vfx.glint(pos, color, size)` · `Vfx.shockwave(pos, dir, color, power)` · `Vfx.dust(pos, amount, speed, size)` · `Vfx.debris(pos, dir, colors, amount, speed, size)` · `Vfx.line_sparks(pos, dir, color, amount, speed, spread, life)` · `Vfx.ground_break(pos, power, hold)` · `Vfx._stroke(a, b, color, width, hold, fade, flicker)` · `Vfx.place_streak(mi, pos, dir, length, width)` + `Vfx.persistent_sprite(color, mode)`（`scripts/vfx.gd` 150-1473 各处）。
音效名：`thunder blade_draw blade_cut swing swing_heavy cut_burst dodge block perfect quake punch_heavy rock_break fist_charge fist_boom whoosh_fist chip pickup awaken ascend`（`Sfx.play(name, db, pitch)`）。

---

## 3. 飞行物做法

**结论：四枚没有一枚用 `Proj.launch`，全是自己逐帧推进**；画面节点和判定分开，远端另起一个只画的节点自己飞。

### 3.1 天羽式：kit 手里一张字典表 + 只管画的节点

- 发射 `TY/kit` `_shoot(o, d, opt)`（842-860）：把 `opt` 复制成 dart 字典，加 `p / d / o / left / hits / gen / ring_at / trav / at / home / node`；画面节点 `TjDart.make(vis, aw, len, false)` + `node.call("place", o, dn)`，只存 `weakref(node)`。
  调用示例（M1 一根翎，271-273）：
  ```gdscript
  _shoot(o, dk, {"u": float(M1_U[seg]), "speed": spd, "range": M1_RANGE, "w": M1_W, "kb": float(M1_KB[seg]),
  		"stun": 0.35, "pstun": 0.26, "heavy": heavy, "back": Z_BACK, "bonus": true, "key": key, "cap": n, "aw": aw,
  		"vis": 0, "len": 1.15 if not heavy else 1.35, "tag": "m1"})
  ```
  蓄射（294-296）多 `"pierce": true, "ring": 6.0, "tag": "cs"`。
- 推进 `_tick_darts(cdt)`（863-943），每帧：
  1. `int(dt_["gen"]) != _gen` → 直接收（传承结束 / 重吃）。
  2. 可选追踪：朝 `home` 转，每帧最多 `turn × cdt`。
  3. `step := minf(speed * cdt, left)`，`p1 := p0 + d * step`。
  4. 碰人：这一帧的线段上离 `Proj.aim_of(e)` 最近的点 `q`，`q.distance_to(ec) <= w + BODY_R + Proj.body_r(e)`；穿透的逐个打，不穿透取最近的一个、把节点摆到命中点后收。
  5. 碰墙 `_solid(p0, p1)`（1034-1053：先 `player.solid_hit(a, b, 0.4)` 新图格子，再物理射线，只认 `StaticBody3D / GridMap / CSGShape3D`）→ 插桩。
  6. 碰地 `p1.y <= floor_y(p1) + 0.05` → 插桩。
  7. 沿路每 `ring` 米一处 `TjFx.air_split(p1, d, …)`（手机档间隔 ×1.8）。
  8. 飞满射程：落到正下方的地上插桩（离地 ≥ 22 米就只收掉）。
- 收尾 `_dart_end(k, dt_, node, stake, at)`（947-959）：`node.call("finish", false)`；`stake` 且同一代 → `_stake_add(at, d, aw)` + `TjFx.thunk(at, d, aw)`。
- 命中 `_dart_hit(dt_, e)`（975-1014）：`info := {"ranged": true, "dir": d}`；能钉 → `kb 0.3 / stun PIN_T / pstun PIN_PSTUN`，否则用 dart 自己的 kb / stun；打上了 → `TjFx.hit(...)`，钉了再 `_pin_set(...)` + `Combat.hitstop(0.06)`。一次出手一人最多吃几下 `_volley_take(key, e, cap)`。
- 节点 `TY/tj_dart.gd`（168 行）：`static func make(k: int, a: bool, len_m: float, is_remote := false) -> Node3D`（`(load(path) as GDScript).new()`、进 `TjFx.GROUP`、挂 `Vfx.root`）；`_ready` 里 `top_level = true`；三层拖尾 `Vfx.persistent_sprite(c, 2)` + `Vfx.place_streak(sm, pos, dir, L, w)`；`place(p, dir)`（本机 kit 驱动）· `fly(p, dir, speed, rng, home = null, turn := 0.0)`（远端自己飞，撞地自己 `thunk` + `finish`）· `finish(keep_mesh := false)`（拖尾 0.12 秒收短再 `queue_free`）；`_exit_tree` 清拖尾。

### 3.2 逐影式：节点自己走位，kit 扫它走过的线段

- 发射 `ZY/kit` `_throw`（355-372）：`ZfStar.make(aw, sz, false)` + `s.call("launch", from, dir, E_SPD, E_RANGE)`。
- kit `_tick_stars`（376-422）每帧拿节点的 `prev → global_position` 线段判 `_seg_dist(c, a, b) <= 0.45 + Proj.body_r(e)`、撞墙 `player.solid_hit(a, b, 0.4)`；读节点报的 `ev`（"ground" / "hover" / "land" / "expire" / "drop"）。
- 节点 `ZY/zf_star.gd`（275 行）：`enum S { FLY, FALL, STUCK, GROUND, HOVER, DEAD }`；`static make(aw_on, sz := 0.9, as_puppet := false)`；`launch(from, dir, speed, max_reach)` · `toss(from, to, h, T)`（二次贝塞尔抛物）· `stick_to(host, at)` · `set_ground(at, life_s)` · `hover(at, life_s)` · `is_anchor()` · `host()` · `flash()` · `pop_out(dust)`。本机和联机木偶是同一个脚本（`puppet` 标志）。
- 紫电的 X 刀光同理：`_xw_tick`（`ZD/kit` 768-806）按 `t × Z_SPEED` 自己推进判定。

### 3.3 「钉在目标身上跟着走」的两种先例

**A. 挂成目标的子节点**（`TY/tj_fx.gd` `pin` 457-491）：
`static func pin(target: Node3D, at: Vector3, dir: Vector3, back: Vector3, dur: float, aw: bool)` —— `Vfx.ground_break(back, 0.55, maxf(dur, 1.0))`；`target.add_child(mi)`（`mi.name = PIN_NAME` 即 "TjPin"，已有的先改名 `_old` 再 `queue_free`），`mi.global_transform = Transform3D(dir_basis(d).scaled(Vector3(1.4, 1.4, 1.7)), root)`，tween `dur - 0.2` 后淡出 `queue_free`。目标被释放时子节点跟着没，不用管。kit 这边只记账：
```gdscript
# TY/kit 1070-1077
func _pin_set(e: Node3D, at: Vector3, d: Vector3, back: Vector3, dur: float, aw: bool) -> void:
	_pins[e.get_instance_id()] = {"t": dur, "wr": weakref(e), "at": Time.get_ticks_msec()}
	TjFx.pin(e, at, d, back, dur, aw)
	HeroFx.send(player, FX_PIN, at, d, dur * 100.0 + (1000.0 if aw else 0.0))
```
`_tick` 里到时 / 目标没了就 `_pins.erase(key)`（1283-1288）。查询 `pinned(e)` / `pin_left(e)`（1056-1067）。

**B. 独立节点每帧跟 weakref**（`ZY/zf_star.gd` 103-109 + `_process`）：
```gdscript
func stick_to(host: Node3D, at: Vector3) -> void:
	_host = weakref(host)
	_host_off = at - Proj.aim_of(host)
	_host_off = _host_off.limit_length(Proj.body_r(host) + 0.35)
```
STUCK 状态每帧 `global_position = Proj.aim_of(h) + _host_off`；宿主没了 / 死了 → `ev = "drop"`（木偶自己 `pop_out()`）；到期 → `ev = "expire"`。kit 命中那一下（`ZY/kit` `_star_hit` 438-463）：
```gdscript
r = _hit_one(e, {"dmg": units(u), "kb": 2.5, "stun": 0.35, "pstun": 0.25, "heavy": false, "ranged": true, "dir": dir})
if r >= 0:
	var surf := Proj.aim_of(e) - dir * (Proj.body_r(e) + 0.12) + 随机偏移
	s.call("stick_to", e, surf)
	HeroFx.send(player, FX_STICK, s.global_position, Vector3.UP, 1.0 + (1000.0 if aw else 0.0))
else:  # 被护体挡下：掉在他脚边
	s.call("set_ground", …)
```
掉了 `_drop(s, dust)`（467-472）：先发 `FX_STICK` roll 9（远端删），再 `s.call("pop_out", dust)`。

**对雷神**：要「拔出来」→ 用 B（kit 始终拿着节点引用、能问 `host()`、能把它交回手上）；木桩 / 野怪没有朝向（没有 visual），「背后」只能按我这边的对面算（逐影 DESIGN 143 行）。

### 3.4 插在地上

`TY/tj_fx.gd` `static func stake(pos, dir, aw, life := 5.0, remote := false) -> Node3D`（497-536）：holder 进 `STAKE_GROUP`，斜插（`d.y = minf(d.y, -0.55)`），脚下一圈拾取环自转，`life` 到了缩没。`stake_pick(node, weakref(player), aw)`（540-564，贝塞尔飞回人）· `stake_near(pos, within)`（568-581，远端按位置找）。kit 记账 `_stakes.append([weakref(n), at, STAKE_LIFE])`，超过 8 根弹掉最老的并发 `FX_PICK`；`_tick_stakes`（1099-1115）人走到 `PICK_R` 1.5 米内拾回。

### 3.5 目标死亡 / 传承结束时怎么清

- 飞着的：`gen != _gen` 那一帧收（天羽）；`_clear_all` 里逐个 `finish` / `queue_free`。
- 钉在人身上的：A 法跟着目标释放；B 法 weakref 失效 → `ev = "drop"`。
- 远端的木偶节点：靠本机发「掉了」的号（逐影 roll 9）；木偶节点自己也有寿命兜底。
- 走查最后一条都断言「3 秒后 `get_nodes_in_group(<传承>Fx.GROUP)` 剩 0」→ 所有画面节点 `add_to_group(GROUP)`。

---

## 4. 联机

### 4.1 号段和收发

- `inherit_defs.gd` 380-386：`const FX_BASE := 1000; const FX_SPAN := 30; static func fx_range(id) -> Array` = `[1000 + 30 × 名录下标, 1029 + 30 × 名录下标]`。kit 里 `const FX0 := <号段头>` 写死（脚手架填好）。**一枚最多 30 个号**（紫电用了 22，逐影 9，玄铁 22，天羽 15+）。
- 发：`static func send(player: Node, kind: int, pos: Vector3, dir: Vector3, roll := 0.0) -> void`（`scripts/hero_fx.gd` 64-67，走 `net.send_hero_fx`；单机什么都不做）。只有这四个量能带过去。
- 收：`hero_fx.remote(kind, pos, dir, roll, col)`（49-60）按号段找到 kit 脚本，调它的 `static remote_fx`。`_all_kits()`（20-23）= 手写的 `KITS` + `inherit_registry.kits()`。
- 自检计数：`HeroFx.recv_on / recv_log`（44-45），PvP 工具用它核对 `fx` 字段。
- 本机画面和联机画面共用一个 static 函数：本机放完 `HeroFx.send(...)`，`remote_fx` 里 match 同一个号调同一个函数。

### 4.2 roll 的编码习惯

- 基本式：`数值 + 1000 × 觉醒`。解码（`ZD/kit` 1370-1371）：
  ```gdscript
  var aw := roll >= 1000.0
  var v := roll - (1000.0 if aw else 0.0)
  ```
- 叠更多：紫电 M1 `float(step) + 10.0 * float(M1_LR[step]) + (100.0 if _perf_cut else 0.0) + (1000.0 if aw else 0.0)`（455 行），解 `iv % 10`、`(iv / 100) % 10 == 1`（1382-1384）；天羽 `float(n + extra) + 10.0 * float(seg) + (1000.0 if aw else 0.0)`、钉身 `dur * 100.0 + 1000×aw`；玄铁 `roundf(dur * 10.0) + (500.0 if full_v else 0.0) + (1000.0 if aw else 0.0)`；紫电终结 `roll >= 5000.0` 当另一种画面（1419）。
- `dir` 常被拿来带第二个点：`dir = 终点 − 起点`（`FX_STEP`、`FX_FLASH`、`FX_ARC`、逐影 `FX_THROW` 的 `dir.normalized() * E_RANGE`）。
- 远端解出来的数要 `clampf` / `clampi`，防脏值（玄铁 `remote_fx` 1742-1811；紫电 `clampi(step, 0, 5)`）。

### 4.3 `remote_fx` 的 match（`ZD/kit` 1369-1436，原文节选）

```gdscript
static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			var hs: Array = [pos + Vector3(0.4, -0.2, 0.0), pos + Vector3(-0.4, -0.2, 0.0)]
			var bd := ZsBlades.near(pos, 2.5)
			if bd != null:
				hs = [bd.call("base_pos", 0), bd.call("base_pos", 1)]
			_eat_fx(pos, hs, aw)
		FX_END:
			_end_fx(pos)
		FX_SLASH:
			var iv := int(round(v))
			var step := iv % 10
			var perf := (iv / 100) % 10 == 1
			var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
			ZsFx.m1_slash(pos, f, clampi(step, 0, 5), aw)
			…
		FX_MARKS:
			var b2 := ZsBlades.near(pos, 3.0)
			if b2 != null:
				b2.call("set_marks", int(round(v)))
		FX_STEP:
			ZsFx.step_trail(pos, pos + dir, aw)
		…
```
玄铁开头多一句 `if not XbFx.ok(): return`。

### 4.4 持续状态怎么让远端看到

- 传承中 / 觉醒配色 / 名录下标：框架的状态位自己带（64 传承中 · 128 终结形态 · 第 8~13 位名录下标 + 1 · 第 14 位觉醒配色），远端 `remote_player` 按位调 `look.attach_half / set_half_aw / detach_half`。
- **自定义的只有第 17 位 `FORM_FLAG = 1 << 17`**（+ 第 18 位隐身）：`net_bits()` 返回 → 远端 `look.set_form(hero, on, aw)`。紫电 = 缠身中；天羽 = 悬停中；玄铁 = 满雷；逐影没用。
- 计数类（雷印 / 翎数）：专门一个号、**变了才发**（`FX_MARKS` / `FX_AMMO`），远端按位置找那个人身上的外形节点改数：`ZsBlades.near(pos, 3.0)` → `set_marks`（`ZD/zs_blades.gd` `static near(pos, within)` 按 GROUP 找）。
- 远端木偶的姿势：底层招式名自动同步，木偶照姿势名播（PvP 工具的 `pose` 前缀就是查这个）。

### 4.5 远端怎么看到「身上插着东西 / 地上插着东西」

- 天羽 `FX_PIN`（pos 被钉的人、dir、roll 钉多久）：`var who := _node_near(pos, 2.5); … TjFx.pin(who, pos, dir, back, dur, aw)`。`_node_near`（同 `ZD/kit` 1440-1462）：`tree.get_nodes_in_group("player")` + `Proj.targets(tree)`，位置取 `EnemyDummy.aim_point()` / `center()` / `global_position + UP`。
- 逐影 `FX_STICK`（`ZY/kit` `remote_fx` 1264-1346）：roll 的个位是状态码 —— `1` 扎人：`var host := _near_body(pos, 1.6); if host != null: s2.call("stick_to", host, pos) else: s2.call("hover", pos, STAR_LIFE)` · `2` 悬空 · `0` 扎地 `set_ground` · `3` 读招闪一下 · `9` 掉了：`_near_puppet(pos, r, flying)` 找最近的木偶星 `pop_out`。新建前先把同一位置还飞着的木偶星收掉。
  - `static _near_body(pos, r)`（1222-1240）：group "player"、"remote_players" + `Proj.targets`。
  - `static _near_puppet(pos, r, flying)`（1244-1261）：遍历 `Vfx.root.get_children()`，认脚本路径是 `zf_star.gd` 且 `puppet`。
- 远端的飞行物自己飞：天羽 `_remote_shot`（1535-1562）`TjDart.make(0, aw, len, true)` + `f.call("fly", o, dk, M1_SPEED, M1_RANGE)`；逐影 `ZfStar.make(aw, 0.9, true)` + `launch`。远端不判伤害。
- 跟人的持续画面（冲锋拖尾）：`XbRush.make(pp, aw, secs, true)` 挂到 `_puppet_at(pos, r)`（group "remote_players"，`XT/kit` 1726-1739）找到的木偶上 + `XbRush.remember(rn)`（登记在 `Vfx.root` 的 meta 里）；停的号来了 `XbRush.nearest(pos, 8.0).call("stop")`。
- 两个号之间传节点：天羽把节点 weakref 存 `Vfx.root.set_meta("tj0_fin_gs_r", weakref(gs))`，下一个号取。

**对雷神**：号数预算要先排（吃 / 结束 / M1 五段每段至少一个 / 武器状态（插人 · 插地 · 回手）/ 残影 / 蓄力凝结 + 爆射 + 撕裂 / 四招 × 平时觉醒 / 终结多段）—— 30 个很紧，多用 roll 编码复用同一个号（逐影一个 `FX_STICK` 管五种状态）。

---

## 5. poses

文件 `scripts/inherit/<id>/poses_<id>.gd`，`extends RefCounted`，两个常量 `DEF`（关键姿势）和 `SEQ`（时间轴），名字一律带前缀。`scripts/combat_poses.gd` 的 `_def_of / _seq_of` 先查本表再查 `_all_packs()`（`PACKS` + `inherit_registry.packs()`）→ **所有已登记传承和英雄的姿势名都能直接借用**。

### 5.1 键义（`scripts/combat_poses.gd` 1-11）

角色本地系：-Z 前、+X 右、+Y 上。
`ar` 右臂指向（肩 → 手）· `bl` 剑身指向（手 → 剑尖；手的 -Z 朝 `bl`）· `al` 左臂 · `alt` 左手腕朝向 · `tw` 上身扭转（+ 左转、右肩前送）· `ln` 前倾 · `tl` 侧倾 · `ll / lr` 左 / 右腿前后摆（+ 向前）· `lz` 两腿外张 · `hop` 离地 · `hd` 头 · `er / el` 肘屈 · `kl / kr` 膝屈 · `ak` 自动屈膝权重（0 = 悬空，用 kl / kr）· `ft` 绷脚尖 · **`bp / by / br` 整身俯仰 / 自转 / 侧滚**（翻身、回旋踢靠它；整圈角度在 play 时折回）。
`const FLOATS := ["tw", "ln", "tl", "ll", "lr", "lz", "hop", "hd", "er", "el", "kl", "kr", "ak", "ft", "bp", "by", "br"]`，`const DEFAULTS := {"er": 0.3, "el": 0.35, "ak": 1.0}`。

SEQ 一条 = `[[时刻, 姿势名, 缓动], …]`，缓动 0 线性 · 1 先快后慢 · 2 平滑 · 3 先慢后快。蓄 → 出手 → 定住的典型写法：`[[0.05, "x_w", 2], [0.09, "x_m", 1], [0.42, "x_m", 0]]`。长时间保持的姿势写一个很晚的时刻（`"xb3_brace": [[0.12, "xb3_brace", 2], [3.0, "xb3_brace", 0]]`）。

### 5.2 后空翻 / 踢（现成，`scripts/combat_poses.gd`）

**后空翻踢 `f_up`**（241-250，SEQ 477）：
```gdscript
"f_up_w": {"ar": Vector3(0.6, -0.6, -0.2), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.0, "al": Vector3(-0.6, -0.6, -0.2), "el": 1.0, "bp": 0.45, "ln": 0.2, "ll": 0.3, "kl": 1.0, "lr": -0.7, "kr": 1.3, "ak": 0.0},
"f_up_m": {"ar": Vector3(0.8, 0.1, 0.4), "bl": Vector3(0.6, 0.0, 0.8), "er": 0.4, "al": Vector3(-0.8, 0.1, 0.4), "el": 0.4, "bp": -1.5, "ln": -0.2, "ll": 0.2, "kl": 1.4, "lr": 1.75, "kr": 0.0, "ft": 0.6, "ak": 0.0},
"f_up_e": {… "bp": -TAU, "ln": 0.0, "ll": 0.8, "kl": 1.5, "lr": 0.5, "kr": 1.4, "ak": 0.0},
"f_up": [[0.05, "f_up_w", 2], [0.11, "f_up_m", 3], [0.28, "f_up_e", 1]]
```
后空翻 = `bp` 从正到 `-TAU`；踢 = `lr` 大（1.75）+ `kr` 0（腿蹬直）。
- 前蹬 `f3`（206-212）：`f3_m` `"lr": 1.6, "kr": 0.03, "bp": -0.22`；SEQ `[[0.05, "f3_w", 2], [0.1, "f3_m", 3]]`。
- 回旋踢 `f4`（213-222）：`by` 1.3 → 5.0 → TAU 配 `br`；SEQ `[[0.06, "f4_w", 2], [0.14, "f4_m", 0], [0.26, "f4_e", 1]]`。
- 腿法（`scripts/inherit/tayun_bu/poses_tayun_bu.gd` 10-79）：`tb44_kw`（提膝 `"lr": 1.3, "kr": 1.9`）→ `tb44_kk`（蹬直后仰 `"lr": 1.45, "kr": 0.05, "bp": -0.3, "ft": 1.0`）；`"tb44_kick2": [[0.06, "tb44_kw", 2], [0.12, "tb44_kk", 1], [0.4, "tb44_kk", 0]]`；另有 `tb44_flip`（团身）、`tb44_crouch`、`tb44_dive`。其他包里的踢：`fn29_kick`、`ht31_kick`、`ty33_kick`。
- 其他现成：`f_rush`（188-191，`bp 1.15` 前俯冲）· `f_chg`（233-236 蓄力）· `f_sm_m`（237-240 崩拳）· `f_dn`（251-257 前翻锤落）· `f_idle` `f_guard` `f_hurt` `f_blown` · 苍鸿 `ck_iai`（一闪拔剑）`ck_th` · 化龙包里 `by` 多圈写法（`TAU + 3.0`、`TAU * 2.0`）。

### 5.3 掷（`ZY/poses_zhuying_feixing.gd`）

```gdscript
"zf47_wind": {"ar": Vector3(-0.35, 0.45, -0.6), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.9, "al": Vector3(-0.3, -0.4, 0.3), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.1, "tw": -0.75, "ln": 0.05, "bp": 0.0, "ll": 0.35, "kl": 0.8, "lr": -0.2, "kr": 0.6, "lz": 0.12, "ft": 0.5, "ak": 0.0},
"zf47_fling": {"ar": Vector3(0.75, 0.15, -0.65), … "er": 0.06, … "tw": 0.6, "ln": 0.25, "bp": 0.15, "tl": 0.06, …},
"zf47_throw": [[0.06, "zf47_wind", 2], [0.11, "zf47_fling", 1], [0.3, "zf47_fling", 0]]
```
拉弓 / 前送式（`TY/poses_tianyu_jianjue.gd`）：`tj0_spike_w`（左手前指、右手拉到胸前 `"er": 2.3, "tw": -0.55`）→ `tj0_spike_m`（`"ar": Vector3(0.05, 0.1, -1.0), "er": 0.02, "tw": 0.55, "ln": 0.42, "bp": 0.22`）；蓄射 `"tj0_cshot": [[0.06, "tj0_spike_w", 2], [0.12, "tj0_cs_m", 1], [0.5, "tj0_cs_m", 0]]`；`tj0_point_w/m`（抽剑指天）、`tj0_fin_up/dn`。

### 5.4 蓄力 → 猛冲（`XT/poses_xuantie_benleiquan.gd`）

```gdscript
"xb3_brace": {"ar": Vector3(0.3, -0.35, -0.85), "bl": Vector3(0.0, 1.0, 0.0), "er": 1.9, "al": Vector3(-0.3, -0.4, -0.8), "alt": Vector3(0.0, 1.0, 0.0), "el": 1.9, "tw": -0.35, "ln": 0.55, "bp": 0.55, "ll": 1.0, "kl": 1.8, "lr": 0.8, "kr": 1.6, "lz": 0.15, "ft": 0.5, "ak": 0.0},
"xb3_rush": {… "ln": 0.85, "bp": 0.95, …},
SEQ: "xb3_brace": [[0.12, "xb3_brace", 2], [3.0, "xb3_brace", 0]], "xb3_rush": [[0.06, "xb3_rush", 1], [4.0, "xb3_rush", 0]]
```
另有冲拳 `xb3_w → xb3_m`、`xb3_sky → xb3_dive`（`bp 1.25` 倒栽）、`xb3_lift → xb3_stomp`。

### 5.5 拔 / 连斩（`ZD/poses_zidian_shuangzhan.gd`，110 行）

双刀六斩 `zs22_a1~a6`，每刀 `_w`（蓄）/ `_m`（斩）两个关键姿势，SEQ 例：`"zs22_a1": [[0.05, "zs22_a1_w", 2], [0.09, "zs22_a1_m", 1], [0.42, "zs22_a1_m", 0]]`。另有 `zs22_step`（前扑冲）、`zs22_cross`（交叉）、`zs22_aura`（举过头）、`zs22_fl`、`zs22_fin`（w → up → dn）、`zs22_eat`、`zs22_awk`。「拔」没有专门的现成姿势，最接近的是苍鸿 `ck_iai`（一闪拔剑）和天羽 `tj0_point_w/m`（抽剑指天）。
瞬移出发 / 到达（逐影）：`zf47_flick_out`（前倾化影 `"ln": 0.75, "bp": 0.5`）/ `zf47_flick_in`（半蹲落地）；`"zf47_flick": [[0.05, "zf47_flick_out", 1], [0.12, "zf47_flick_in", 1], [0.45, "zf47_flick_in", 0]]`。

脚手架给的五个通用姿势（合手 / 起手 / 出手 / 举手 / 下按 / 展臂）见 `new_inherit.py` 237-270。

---

## 6. look（常驻外形）

文件 `scripts/inherit/<id>/look_<id>.gd`，四枚都是 34~51 行的薄接口，真正的外形在另一个节点脚本里。统一接口（脚手架模板 `new_inherit.py` 273-300）：

```gdscript
const META := "<前缀>_look"
static func attach_half(hero: Node3D, aw: bool) -> Node3D      # 挂外形；hero.set_meta(META, true)
static func set_half_aw(hero: Node3D, aw: bool) -> void         # 觉醒换色
static func detach_half(hero: Node3D, fade := 0.25) -> void     # 摘
static func set_form(hero: Node3D, on: bool, aw: bool) -> void  # 第 17 位（玄铁在外形没挂且 on 时补挂）
# 可选：body_of(hero)、warm_nodes()
```
- 谁调：本机 = kit 的 `on_fruit_begin / on_fruit_end / _layer_awaken / _layer_awake_end`（传 `player.hero`）；联机木偶 = `remote_player` 按状态位调（64 传承中 / 第 14 位觉醒配色 / 第 17 位 `set_form`）。
- 常驻外形范本 `ZD/zs_blades.gd`（328 行）：
  - `static attach(h, aw_on)`（已有就 `set_aw` 复用；`me.name = NODE_NAME; h.add_child(me)` 挂在 VoxelHero 下）· `static near(pos, within)`（按 GROUP 找，远端用）· `static of(h)`（`h.get_node_or_null(NODE_NAME)`，`_dying` 的不算）。
  - **兵器挂手**（104-127）：`var joint := hero.get(side) as Node3D`（side = `"hand_r"` / `"hand_l"`），`pivot.position = Vector3(0.0, -hl * 0.5, 0.0)`（`hl = float(DragonBody._metrics(hero)["hand"])`），`joint.add_child(pivot)`，刀沿手的 -Z 伸出；`tip_pos(i)` / `base_pos(i)` 给 kit 取刀尖 / 刀根位置。
  - `set_aw` 换色走 `ZsFx.apply_pal(m, aw)`；`detach(fade)`：改名 `_out`、散成电火花、tween 后 `queue_free`；`_exit_tree` 把描边还回去 + 摘手上的刀。
  - 描边：`hero.call("set_outline", k, color)`，觉醒描边在的时候让给它（`_awake_fx.strength()`）。
  - 握法 `grip(on)`（平时反握、出招转正握、停手 0.7 秒转回）；常驻电弧每 0.35 秒爬一道（缠身时密三倍；手机档稀一半）。
- 材质：`dragon_half.gdshader` + next_pass `dragon_half_outline.gdshader`（参数 `col_hi / col_lo / col_glow / col_accent / glow_k / fade / pulse`；描边 `line_color / width`），四枚都是换配色复用（`TY/tj_fx.gd` `mat(aw, line_w, glow_k)` 28-127；`ZD/zs_fx.gd` `mat` 62 / `apply_pal` 76 / `set_fade` 90 / `pulse` 100）。缓存放 `Vfx.root` 的 meta，不用 static var（`hero_fx.gd` 25-36 的原因：退出时报 RID 泄漏）。
- 手上取点：`ZY/kit` `_hand()`（263-267）= `player.air.get("rig")` 的 `hand_pos`。
- 实测教训：主角是大头皮肤模型，贴在背上的东西从身后看全被头发挡住 → 玄铁把雷纹挂到后脑勺上方（`XT` DESIGN 195 行）；兵器要放大才认得出（紫电刀 ×1.28，约 1.4 米长）；用户 12-02「不要用实体建模，都用虚影」（玄铁拳甲换成虚影）。

---

## 7. walk（走查）

文件 `scripts/inherit/<id>/walk_<id>.gd`，`extends RefCounted`，`const TAGS := [...]` + `func run(show: Node) -> void`。`scripts/tsb_show.gd` 按标签自动调（`inherit_registry.walks() / walk_tags()`）。

跑法（`SKILL.md` 92 行）：
```
python -I _tasks/trailer/run_hidden.py . _shots/<tag> --resolution 1280x720 -- --tsb-show=yujian --tsb-only=<前缀>_look,<前缀>_m1,… --touch
```
看 `_shots/<tag>_out.txt` 的 `[tsb]` 行和 `_shots/<tag>_err.txt`（0 个 `SCRIPT ERROR`、0 个 `Lambda capture`）。连拍在 `_shots/preview/tsb_yujian_<前缀>_*.jpg`。另加 `--rendering-method gl_compatibility`（网页 / 手机档）、`--tsb-level=desert`（沙地）、`--max-fps 24`（低帧率，写在 `--` 前面）。

### 7.1 骨架（脚手架模板 `new_inherit.py` 303-425，原文节选）

```gdscript
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/<id>/kit_<id>.gd")
const ID := "<id>"
const TAGS := ["<px>_e", "<px>_z", "<px>_q", "<px>_r", "<px>_aw", "<px>_end"]

func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	…if only.has("<px>_e"): await _e()…
	_say("<px> 总 %s" % ("PASS" if all_ok else "FAIL"))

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
	if aw: await s.call("_keep_fruit_awake")
	else:  await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "<NodeName>"
	…
```

### 7.2 tsb_show 给的工具（`scripts/tsb_show.gd`）

- `say(s)`（`print("[tsb] " + s)`）· `wait(sec)` · `snap(tag)`（等 `RenderingServer.frame_post_draw` 存进内存，headless 跳过）· **`flush()` 才真正写 `res://_shots/preview/tsb_%s_%s.jpg`**。
- `_reset()`（221-250：木桩回满回原位、kit 冷却清零、mp 回满、传承剩余时间补到 ≥ 10 秒）。
- `_park(dist := 4.0)`（253-271：`player.enter_air_combat()`，站到 `dummies[1].home` 后 dist 米，`player.air.target = d0`，`player.cam.snap(yaw, PITCH_DEFAULT, zoom)`）。木桩在出生台前约 9 米。
- `_keep_fruit()`（658-676：清冷却、`fr.call("eat")`、等登场演出）· `_keep_fruit_awake()`（679-694：`player.air.awaken = 100.0; player.air.press_awaken()`）· `_keep_fruit_t()`（2855）。
- 按键注入：`Input.parse_input_event(InputEventAction)`（文件头的工具函数）。成员：`dummies`、`player`、`_only`。

### 7.3 引魂铃 walk 里值得照抄的辅助（`YL/walk_yinhun_ling.gd`）

- `_cw(sec)`（33-38）：按战斗时钟等（`Combat.cdt(s.get_process_delta_time())` 累加），兜底墙上时间 —— 机器忙、帧率掉时墙上时钟会量早。
- `_prep(dist, aw := false)`（159-184）：收觉醒 `air.call("end_awaken")` → `s.call("_reset")` → `s.call("_keep_fruit_t")` → 清冷却 `kit.get("cds")[i] = 0.0` → `s.call("_park", dist)` → `_align(dist)` → `_base_hp()`。
- `_align`（190-206）：每条开拍前按三根木桩的原位把人和镜头摆正（`cam.call("snap", yaw, PITCH_DEFAULT, zoom)`）—— 上一条把锁定镜头带歪，下一条人就站偏。
- `_snaps(tag, n, gap)`：`await s.call("snap", "%s_%d" % [tag, k])` 连拍。
- 断言量：木桩掉血单位 `_got(i) = (h0 - hp) / hero_base` 对 `Kit.E_U * dk * ak`（`dk = fruit.dmg_k(false)`、`ak = air._base() / hero_base`）；`kit.stat` 计数；位置 / 距离；冷却 `kit.call("_cd_full", 0, false)`；延时到达（早量应为 0）；锁方向；`kit.call("attack_locked")`。出招 `kit.call("press", 0)`。

### 7.4 M1 / 3C / 联机 / film 的写法

- M1（`ZD/walk` 210-424）：`air.call("press_attack")`，轮询 `air.state == air.A.ATTACK`、`air.get("move_id")`、`air.get("_t")`、`air.call("_mv", id)`；断言 `air.call("m1_override")` 为真、`air.get("ATK")` = 自己那张表；`air.call("_m1_sync")`。
- 3C（`TY/walk` 380-459）：`cam.get("req")` 的 `side / fov / dist`、`cam.get("_punch")`；`(int(kit.call("net_bits")) & (1 << 17)) != 0`；`kit.call("btn_text", "attack")`；`kit.call("jump_press")`；木桩改浮空 `d1.set("kind", 1)` + 把 `home` 抬高。逐影量瞬移镜头：0.1 秒时取景中心走了几成、0.4 秒到位、`dash_n` 少 1。
- 联机 `_net()`（`ZD/walk` 648-717）：建假木偶 `var vh: Node3D = vhs.new({}, true, false, 2, "")`（`res://scripts/voxel_hero.gd`）→ `look.call("attach_half", vh, false)` → 每个号 `Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)` 放一遍 → 断言 0 报错、几秒后 `get_nodes_in_group(ZsFx.GROUP)` 剩 0、外形和手上的刀摘干净。
- 逐帧 `_film()`（`TY/walk` 686-714，TAGS 里的 `"tj0_film"`；film 不是 tsb_show 的功能，是各 walk 自己写的）：
  ```gdscript
  var plan: Array = [["e", 0, false, 9.0, 0.26, 8, 0.035], …]   # [名, 第几招, 觉醒, 站多远, 出手后先等多久, 拍几张, 间隔]
  → _prep → kit.call("press", i) → _snaps("tj0_film_" + name, n, gap) → s.call("flush")
  ```
  拼图工具 `_tasks/inherit/tianyu_jianjue/film_sheet.py`（批 A 三枚通用）。
- 玄铁低帧率之后加的（DESIGN 239-248）：`_busy()` / `_settle()`（量结果前等空战闲下来、kit 里各状态机清空，最多 6 秒）· `_repark`（按木桩的家摆位）· `_count_quiet`（量远端残留节点前把本机主角藏 0.25 秒，免得把自己外形的小电弧数进去）· 转向类断言按 kit 时钟上真等了多久算。

标签惯例：`<px>_look`（外形）· `_m1` · `_3c` · `_e _z _q _r` · `_chain`（串联）· `_aw` · `_end`（终结 + 传承收掉，`last_end = finisher`）· `_net` · `_film`。招式改了就改断言，**加断言别删**。

---

## 8. pvp_spec（双开真联机实测）

文件 `_tasks/inherit/<id>/pvp_spec.gd`，`extends RefCounted`，`const STEPS := [...]` + 可选 static 钩子。跑法：
```
python -I _tasks/inherit/pvp/run_inh_pvp.py <id> [--only=e,z] [--tag=…] [--shots] [--gl]
```
两个隐藏窗口真联机：a 用传承，b 是真人号；量在 b 那一端。报告 `_shots/inhpvp_<标签>.md`，日志 `_shots/inhpvp_<id>_a|b_out.txt`。要两边全 PASS、0 SCRIPT ERROR、0 Lambda capture。

### 8.1 STEPS 字段（`_tasks/inherit/pvp/inh_pvp.gd` 19-37）

- `name`
- `do`：`"skill"`（+ `slot`、`hold` 按住几秒）· `"m1"`（+ `n`、`gap`）· `"m1_hold"` · `"seq"`（`[["skill", i, hold?], ["m1", n, gap?], ["wait", 秒], ["fn", "a_xxx"]]`）· `"fn"`（+ `fn` 函数名）· `"spam"`（+ `secs`）· `"none"`
- `aw` / `fin`（觉醒 / 终结）
- 站位：`dist`（默认 8）· `a_dy` · `b_h`（b 离地，默认 3；0.6 贴地；8 高飞）
- b 的反应 `b`：`"stand" / "guard" / "blink" / "move" / "approach" / "attack" / "smash" / "skill" / "fn"`，`b_at`（a 出手后几秒，默认 0.1）、`b_dir`
- `wait`（默认 2.2）· `pre_wait`（开拍前等上一步的标记 / 起身保护散掉，`inh_pvp.gd` 343 行）· `shot_at`（b 那边几秒时拍一张）
- `expect`：`"hit" / "miss" / "block" / "lock" / "look" / "any"`
- `u`（设计单位，未乘熟练 / 觉醒）+ `lo` / `hi`（容差，默认 0.55~1.6）；b 端点数 ÷ 2.4 = 单位；b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算
- `stun`（最少硬直秒）· `disp`（最少位移米）· `pull` + `pull_m`
- `fx`（相对 FX0 的偏移数组：b 那边必须收到这些号）· `form`（第 17 位出现过）· `stealth` · `pose`（木偶放过这个前缀的姿势）
- 剧本自定义键随便加，在自己的钩子里读（玄铁 `charge`、天羽 `a_pins` / `a_stat` / `max_u`、逐影 `check`）

### 8.2 原文范例

```gdscript
# 紫电：近战 M1 用自写函数按节拍打
{"name": "m1", "do": "fn", "fn": "a_m1_early", "dist": 3.0, "expect": "hit", "u": 2.9, "lo": 0.5, "hi": 1.3, "fx": [2], "pose": "zs22_a", "wait": 2.4}
{"name": "z_blink", …, "b": "blink", "b_at": 0.1, "expect": "miss", "pre_wait": 1.5}
{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"}

# 天羽：远程 M1 + 钉身要环境 + 串联
{"name": "m1", "do": "m1", "n": 3, "gap": 0.27, "dist": 12.0, "expect": "hit", "u": 1.8, "lo": 0.55, "hi": 1.3, "fx": [2], "pose": "tj0_m1"},
{"name": "m1_guard", "do": "m1", "n": 1, "dist": 12.0, "b": "guard", "expect": "miss"},      # 护体拨开远程走 swat，不报 air_guard，所以按 miss 判
{"name": "z_pin", "do": "skill", "slot": 1, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 0.75, "stun": 0.45, "fx": [4, 5], "a_pins": 1},
{"name": "z_m1", "do": "seq", "seq": [["skill", 1], ["wait", 0.62], ["m1", 3, 0.27]], "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 3.09, "lo": 0.45, "hi": 1.25, "wait": 2.0, "fx": [4, 5, 2]},

# 玄铁：按住蓄力 + 被顶走
{"name": "q", "do": "skill", "slot": 2, "hold": 0.6, "dist": 9.0, "expect": "hit", "u": 0.7, "disp": 4.0, "fx": [5, 6, 7, 8], "wait": 3.0},
{"name": "q_blink", "do": "skill", "slot": 2, "hold": 0.6, "dist": 9.0, "b": "blink", "b_at": 0.12, "expect": "miss", "wait": 3.0},
{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [12, 13, 21]},

# 逐影：瞬移到标记
{"name": "flick", "do": "seq", "seq": [["skill", 0], ["wait", 0.6], ["fn", "a_flick"], ["wait", 0.5]], "dist": 10.0, "expect": "hit", "u": 0.4, "fx": [3, 4], "check": "behind"}

# 引魂铃：记数不判的「真人反应那一档」
{"name": "z_blink_late", "do": "skill", "slot": 1, "dist": 13.0, "b": "blink", "b_at": 0.13, "expect": "any"},
```

### 8.3 钩子（都是 static，可选）

```gdscript
# 每步开拍前（XT/pvp_spec 47-52）
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("set_charge"):
		return
	k.call("_clear_all")
	k.call("set_charge", float(s.get("charge", 0.0)))

# a 这边多判（TY/pvp_spec 53-63）：读 kit 的 stat
static func a_check(_ctx: Dictionary, step: Dictionary, a_res: Dictionary) -> String:
	var kst: Dictionary = a_res.get("kit_stat", {})
	if step.has("a_pins"):
		var n := int(kst.get("pins", 0))
		if n != int(step["a_pins"]):
			return "a 那边钉了 %d 次（应 %d）" % [n, int(step["a_pins"])]
	…
	return ""          # 空串 = 过

# b 这边多判（XT/pvp_spec 65-73）
static func b_check(_ctx: Dictionary, s: Dictionary, r: Dictionary) -> String:
	match str(s.get("name", "")):
		"q":
			if float(r["run_max"]) > 2.2: return "被顶 + 重砸连续动不了 %.2f 秒（应 ≤ 2.2）" % float(r["run_max"])
		"q_guard":
			if float(r["disp"]) >= 4.0: return "…"
	return ""
```
- `ctx` 的键：`hub / p / pup / duel / step / kit`（`p` = 本端 Player，`pup` = 对面木偶）。
- `a_res.get("kit_stat", {})`；`b_res` 里读到过的：`units`（掉了几个单位）、`run_max`（最长连续动不了秒）、`disp`（位移）、`ev`（`air_guard / air_vanish / air_protect` 计数）。
- do / seq / b 里的 `"fn"`：`static func a_flick(ctx)`（`ZY/pvp_spec`）：`p.set("_blink_cd", 0.0); p.dash_n = Player.DASH_MAX; p.blink()`。紫电自写连段用 `ip.call("_a_keep", p, duel, aw)`（`const PVP_PATH := "res://_tasks/inherit/pvp/inh_pvp.gd"`）、`p.air.press_attack()`。
- kit 为了剧本暴露的口子：`_reset_state()`（紫电）· `_clear_all()` + `set_charge(v)`（玄铁）· `tj_set_ammo(n)` + `_hover_end("spec")`（天羽；之后要再清一次 `cds / cds_aw`）。

### 8.4 每枚都要证明的几条（四份 DESIGN 的 PvP 小节归纳）

1. M1 换了、远端看得到：`pose` 前缀 + 收到 M1 的 FX 号 + b 掉的单位对。
2. 每招写的「怎么破」真的破得了：护体 → `block`；闪现 → `miss`；高飞 / 贴地差异。
3. 远端形态：`form`（第 17 位）、`stealth`。
4. 串联 `seq`。
5. 觉醒 + 终结（`fin`，传承以 finisher 收掉）。
6. 无限控：`spam` 9 秒，最长连续动不了 ≤ 4.6 秒。

---

## 9. 四枚踩过的坑（DESIGN 的「实现 / 复审 / 实测」小节 + 代码注释）

### 9.1 联机判定（最常被打回的一类）

1. **判定在攻方那一端、按对面落后 0.1~0.2 秒的木偶算。** 出手那一下才瞄 = 闪现躲不开（先闪的人被木偶「带回来」）。改法：**按下那一刻锁方向 / 落点**，出手照锁好的来 —— 紫电 Z（DESIGN 192：b 0.11 秒闪开仍被打中）、天羽 Z / R（DESIGN 205-206）、玄铁 Q 方向起蓄就定 / R 落点起手锁死（DESIGN 183、193）、引魂铃 E / Z / Q（DESIGN 204-217）。
2. **写了「闪现躲」的招，出手到判定 ≥ 0.4 秒**（天羽 DESIGN 187）。紫电 R 前摇 0.3 → 0.4；引魂 Z 判定挪到 ≥ 0.42 秒。不到 0.4 秒的招，破法只能写「护体」（逐影 DESIGN 200：冲斩 0.14 秒到、14 米内的飞星）。
3. **锁了方向要给预告**：紫电 `FX_Z_AIM` + `ZsFx.aim_line`；引魂铃「线迎面看只是个点，环迎面看是个正圆在收」→ 预告线 + 身前一圈往里收的环（DESIGN 213-214）；天羽 R 的圈按键就亮。
4. b 那一端看到「出手」晚 0.3~0.4 秒（逐影 DESIGN 201）；剧本里 b 的护体要提前按住。
5. **从背后落点判定，护体时挡时不挡** → 逐影 Z 改成瞬到身前 1.6 米；「闪到背后」只留给影闪（DESIGN 199）。
6. 延时判定要给对面留得出反应的窗口：紫电残雷线 0.5 → 0.75 秒、穿身硬直 0.36 → 0.25（0.25 硬直 + 木偶落后 0.2 秒，0.55 秒时只剩 0.1 秒能挪，DESIGN 190）。

### 9.2 击退 / 打飞 / 起身保护

7. 真人受击位移 ≈ `kb² / 60`：kb 14 只推 3.3 米，19 才 6.5 米（天羽 DESIGN 204）；封顶 26 ≈ 11 米（引魂铃 DESIGN 199）。kb 18 飞 11.6 米（玄铁 DESIGN 192）。
8. **`launch: "fwd"` 落定后底层给起身保护**，后面接的招全打在保护上（玄铁 Q→E→R 只吃到 Q）。中间段别写 launch，只把整套的最后一下写成打飞；玄铁收尾改 `SLAM_KB 11`、launch 留空（`XT/kit` `_slam_hit` 1368-1412 的注释）。剧本里紧跟打飞的步骤加 `pre_wait`。
9. 真人只能靠命中包击退来「挪」，不能直接改位置：`_draggable(e)`（`XT/kit` 444-454：木桩 kind 0 / 野怪可以直接挪；有 `pvp_peer` / `time_to_hit` / `puppet` 的 = 真人）。玄铁顶人 = 每 0.15 秒一记 `_hit_one(en, {"dmg": 0.0, "kb": spd, …})`。
10. 对面被一记记击退推着走时，这一端看到的木偶已经在几米外 → 范围判定打空；玄铁改成「顶着的那个人一定吃」（DESIGN 186、189）。
11. 护体判断：`_guarding(e)`（`XT/kit` 458-469：`rig.last_name == "f_guard" / "ck_parry"` 或 `air.guarding()`）。

### 9.3 位移 / 帧率

12. **冲刺按位置走，别按帧给 `drive_vel`**：机器卡一帧物理补步会冲过头（紫电一次冲了 14 米）；10 帧左右时 0.14 秒的突进窗口只落一帧、只冲 4 米（玄铁 E 网页上 0 伤）。改法：起手射线量好能冲多长，每帧写 `global_position`（紫电 `_dash_tick`）；或判定那一刻把人补到位（玄铁 `_e_catch_up` 612-644，路上有实心停在墙前 0.5 米）。
13. `Combat.cdt` 每帧最多推进 1/30 秒（`scripts/combat.gd` 9、106）→ 低于 30 帧战斗时间变慢（24 帧 0.8 倍）。按键时机类判定用真实时钟：紫电 `m1_press` 记 `Time.get_ticks_usec()`、`_beat_off_real` / `_beat_clock`（`ZD/kit` 191-249，DESIGN 228-243）；逐帧量速度很抖，要 0.4 秒滑动平均。
14. 冲锋贴地会从浮空的人脚下钻过去 → 保持冲出去那一刻的离地高度，撞人判定横向 1.5 米 + 竖向 2.2 米分开量（玄铁 DESIGN 184-185）。空战里人常浮在离地 3 米上下，落地类判定按「一竖条」算（逐影 DESIGN 198）。
15. 撞墙射线会先碰到人的碰撞体 → group `"combatants"` / `"remote_players"` 的不算墙（`XT/kit` `_wall_ahead` 1085-1114）。
16. 蓄 → 冲的起蓄条件：`air.state == IDLE`（或已判定的 ATTACK 先 `_to_idle()`）；蓄着挨打就断。落地 / 状态切换会掐掉排着队的收尾招 → `_tick` 里兜底（玄铁 `slam_forced`，DESIGN 235）。

### 9.4 镜头

17. 瞬移后 `warp_follow` 在近身斗法里最多滞后 4 米，10 米瞬移看不出路线 → `cam_req lag` 方案（见 2.13）。
18. 绕着目标连续瞬移时镜头 `follow` 目标，不然晃（紫电千斩）。
19. 把竖着的大件拍进画面：别把人升太高（天羽终结 10 米 → 4.5 米，否则变俯拍、巨剑只剩一个黑点），用 `cam_req pitch` 往上歪；逐影流星雨的星芒圈放人脚下（镜头往下看时放头顶会糊满屏）。
20. `cam_req` 的 `focus / follow` 节点可能已释放：`camera_rig._req_tick` 402 行先 `is_instance_valid` 再 `is`（注释：否则网页版整页崩）；kit 里也先判（紫电 357-365 的写法）。

### 9.5 画面

21. **顺着镜头方向的长条只剩一个断面**（玄铁雷柱从身后看只剩一截）→ 沿线补几道横 / 竖向的件；天羽把巨剑的剑面转向镜头。**对雷神的爆射雷枪直接相关**：越肩视角下沿视线飞出去的东西，主体读不出来，要靠沿路的破空圈 / 撕裂 / 侧向分叉。
22. 平躺 / 朝前鼓的新月从身后看只剩一条线 → 弧面立在镜头前（紫电 DESIGN 204）。
23. 丝带拖尾太粗会从人一路拖到镜头前糊成光柱 → `Trail3D` 0.3 宽、0.16 秒（`XT/xb_rush.gd`）。
24. 贴着镜头的那截别画：逐影影带 4.5 米内不画；玄铁天雷 9 米内不劈；终结雷云离镜头近自己淡掉。
25. 白色在白格子地上整个消失（玄铁雷纹闪白）→ 换更亮的本色；预警圈底色别太满（压到 0.035）。
26. `Vfx._stroke` 的针形面片芯一律泛白，暗色也读成一道激光（逐影弃用它画影带）；`CgFx.cut` 觉醒时固定换苍鸿赤红 → 自己用 `Vfx._stroke` 三层叠。
27. 细件套粗墨线，放大后黑边盖过本体（天羽巨剑墨线 0.07 → 0.022）；暗部要往中间色提、留常亮自发光。
28. 高速飞行物只停留一两帧（天羽 E 55 米/秒）→ 读招靠起手动作 + 拖尾 + 出手闪光。
29. 写实烟团不合规矩（逐影第一版的「影子烟」被换成气浪弧 + 针芒）；不半透明淡出，用「弹出再收成一点 / 碎成方块」。
30. 带骨骼皮肤模型的残影每次现烘网格，贵：千斩隔三刀才留一个；`Vfx.lite` 时数量减半（`ZfFx.afterimages` 348）。

### 9.6 工程

31. **SceneTree 计时器 / 信号的 lambda 里别直接攥节点**（引魂铃 15 条 `Lambda capture at index 0 was freed`，DESIGN 165-170）→ 计时挂节点自己的 tween（`_expire(n, sec)`），或只攥数值 / WeakRef。验收要 grep `Lambda capture`。
32. 延时回调先 `is_instance_valid`、认 `_gen`；网页发布版碰已释放对象整页崩。
33. `const DEF` 里不能调方法；共用脚本只 `load` 不 `preload`（自己文件夹里的可以 preload）；不写 `class_name`；static 变量别攥网格 / 材质（放 `Vfx.root` meta）。
34. 网页（兼容渲染器）把 ALBEDO 当 sRGB：两档都要截图；深色件在兼容渲染器里可能发白。
35. 走查：几枚放一个进程连跑会互相改地形 / 木桩 → 单枚跑；真地形上炸过坑后 3C 断言会抖；`_park` 跟着上一条的镜头歪；等待按战斗时钟 / 按状态等，别按墙上秒数。
36. 机器忙（并行五六个 Godot）时 PvP 数据不算数（b 端卡帧、闪现晚发），空下来重跑。
37. 共用件「招名牌」12-03 已改成跟着出招的人走、离镜头 2.2~4.5 米内渐隐（`combat_word.gd`、`main.gd`）—— 长距离冲刺不会再把招名糊在镜头上。
38. 触屏：攻键外圈画东西要按 `touch_controls` 的按钮位置算（紫电节拍环）；屏幕中心没有按钮，准星不冲突（天羽）。空战锁定镜头在手指停 0.25 秒后会把镜头拉回锁着的人（`camera_rig._duel_turn`）= 自带吸附，偏开锁定目标瞄别处要一直拖着（天羽 DESIGN 253，真机未测）。

---

## 10. 各自数值和品阶

单位 = 英雄基数；熟练倍率框架另乘（满级 dk ≈ 1.58，PvP 封顶 1.30）；`units()` 已含觉醒 ×1.3。

### 10.1 标杆和折扣（`FW` 数值表 + 玄铁 DESIGN 76-83）

| | 化龙（神阶，底数） | 含觉醒 ×1.3 后 |
|---|---|---|
| E / Z / Q / R | 1.5 / 1.3 / 1.0 / 1.6 | — |
| 觉醒招 | 2.4（另一招 2.0） | 3.12 / 2.6 |
| 终结 | 3.0 | 3.9 |
| 冷却 | 8~18 秒 | |

品阶折扣（建议值）：神 100% · 天 90%（佛掌终结 3.0）· 玄 80% · 灵 70% · 凡 60%。「底数 × 1.3 = 含觉醒」这一列是我按 `units()` 的定义对出来的（3.0 × 1.3 = 3.9、2.4 × 1.3 = 3.12），和 `FW` 写的 3.12 / 2.6 / 3.9 吻合。

### 10.2 四枚

**紫电双斩**（灵阶 tier 1 · 类型 arms · 名录下标 22）
| 招 | 平时 | 冷却 | 觉醒 | 觉醒冷却 |
|---|---|---|---|---|
| M1 六斩 | 0.35 / 0.35 / 0.4 / 0.4 / 0.5 / 0.9 = 2.9（完美斩 ×1.25，实测整套 +22%） | — | 另一张表 b1~b6，`reach +0.4` | — |
| E 雷步 | 穿身 0.5 + 残雷线 0.3（花两印折返 +0.4） | 6 | 雷霆步 3 × 0.4 + 线 3 × 0.15 = 1.65 | 6 |
| Z 交叉斩 | 0.75（+0.08 × 印，最多花 2 印 = 0.91） | 8 | 十字雷狱：雷场 0.2 / 0.5 秒 × 1.5 秒 | — |
| Q 紫电缠身 | 增益（节拍窗口 ±0.06 → ±0.1、完美斩跳电） | 12 | 极：每刀自动完美 | 11 |
| R 紫电千斩 | （3 + 印）刀 × 0.1 + 交叉 0.3（0 印 0.6、5 印 1.1） | 15 | 终结 万雷归一：12 × 0.1（chip）+ 0.9 + 0.1 × 印 | 3 |
觉醒开场 8 米 0.3。实测 PvP：M1 3.77（= 2.9 × 1.3）、按节拍 4.60、终结 3.55、乱打最长连续动不了 1.30 秒。

**天羽剑诀**（灵阶 tier 1 · 名录下标 0）
| 招 | 平时 | 冷却 | 觉醒 | 觉醒冷却 |
|---|---|---|---|---|
| M1 翎射 | 0.45 / 0.3 × 2 / 0.25 × 3 = 1.8；耗翎 1 / 1 / 2；60 米/秒、射程 30 | — | 每发多两根侧翎 | — |
| 蓄射 剑翎贯日 | 0.4 + 0.3k，穿透、耗 3 翎 | — | | |
| E 剑羽风暴 | 8 根 × 0.16（一人最多 5 根 = 0.8） | 7 | 12 根 × 2 波 × 0.1，追踪 | 8 |
| Z | 0.75 + 钉身 1 秒（要贴地 / 身后有墙），kb 19 | 9 | 1.3 贯穿 | — |
| Q 凌空 | 悬停 4 秒（每秒耗 1.5 翎） | 10 | 6 秒、翎不减反增 | 11 |
| R 天羽穿云 | 16 × 0.1（一人最多 6）+ 巨翎 0.4 = 1.0 | 15 | 终结 2.1 | 3 |
钉着的人 +30%。远程 M1 的 DPS 定在英雄的六成。实测 PvP：M1 2.34、终结 3.55、乱打 2.00 秒。

**逐影飞星**（凡阶 tier 0 · 名录下标 47）
| 招 | 平时 | 冷却 | 觉醒 | 觉醒冷却 |
|---|---|---|---|---|
| E 飞星 | 0.4，两发，45 米/秒、28 米，星活 3 秒 | 3.5 / 发 | 七星连珠 7 × 0.18（一人最多 0.9） | 5 |
| Z 星斩 | 瞬斩 0.7 / 没星冲斩 0.55（9 米） | 8 | 影分身斩 0.55 + 0.55 | 8 |
| Q 星落 | 5 × 0.15（一人最多 0.45） | 12 | 星陨 7 × 0.2（最多 0.6）+ 定身 0.4（真人 0.25） | 11 |
| R 千影步 | 每处 0.22（最多 0.66）+ 收尾 0.3 | 15 | 终结：每处 0.1（最多 0.6）+ 流星雨 1.2 = 1.8 | 3 |
影闪后 1 秒内第一下背刺 +0.2；影闪 32 米内、读招 0.12 秒、落背后 1.8 米。不换 M1。

**玄铁奔雷拳**（灵阶 tier 1 · 名录下标 3）
| 招 | 平时 / 满雷 | 冷却 | 觉醒 | 觉醒冷却 |
|---|---|---|---|---|
| E 奔雷拳 | 0.8（突进 6 米，前摇 0.2、判定 0.34）/ 满雷 + 14 米雷柱 0.25 + 跳雷 0.25 | 6 | 雷神三连 3 × 0.45 | 7 |
| Z 雷鸣踏 | 0.6（5 米圈，只打贴地）/ 满雷留雷域 0.1 / 0.5 秒 × 2 秒 | 9 | 万雷踏 三环各 0.5，一人最多两环 | 8 |
| Q 奔雷冲锋 | 撞 0.35 + 重砸 0.35（满雷 0.5）；蓄 0.4~1.2 秒、24~32 米/秒、冲 1.0~1.6 秒、每秒拐 70° | 11 | 雷霆战车 3 秒、每砸 0.5、最多砸 2 次 | 10 |
| R 天雷贯顶 | 0.9 / 满雷 1.2（+ 天雷 0.3） | 15 | 终结 九霄雷殛 2.1 | 3 |
不换 M1（英雄 M1 每下攒雷劲 +10，满雷时最后一段多炸 0.3）。实测 PvP：E 1.04、Q 0.91 且被顶走 14 米、终结 3.55、乱打 1.59 秒。

### 10.3 对雷神定数值时的参照

- 同一套里「M1 整套」的量级：近战 2.9（灵阶）、远程 1.8（灵阶，六成 DPS）。神阶线按 70% → 100% 折回去约 4.1 / 2.6（这是我按折扣反推的，不是项目里写着的数）。
- 四枚的 R 平时都在 0.9~1.1、终结都是 2.1（灵阶）/ 1.8（凡阶）；神阶标杆终结底数 3.0。
- 擂台点数封顶：一下 14 点、连续 26 点（÷ 2.4 = 5.8 / 10.8 单位）。

---

## 附 A：文件清单和开工顺序（照 `SKILL.md`）

```
scripts/inherit/leishen_zeus/def_leishen_zeus.gd     DEF
scripts/inherit/leishen_zeus/kit_leishen_zeus.gd     extends kit_inherit.gd
scripts/inherit/leishen_zeus/poses_leishen_zeus.gd   DEF / SEQ
scripts/inherit/leishen_zeus/look_leishen_zeus.gd    attach_half / set_half_aw / detach_half / set_form
scripts/inherit/leishen_zeus/walk_leishen_zeus.gd    TAGS + run
scripts/inherit/leishen_zeus/*.gd                    画面件（照 zs_fx / zs_blades / tj_dart / tj_aim / zf_star / xb_bolt / xb_rush 分）
assets/inherit/leishen_zeus/                         资源
_tasks/inherit/leishen_zeus/DESIGN.md                设计（先写）
_tasks/inherit/leishen_zeus/pvp_spec.gd              双开剧本
```
1. ROSTER 加条目（字段顺序必须是 `{"id", "name", "sub", "tier", "type", "icon", "def"}`，脚手架用正则读，`new_inherit.py` 37 行）。
2. `python -I .claude/skills/inherit-forge/scripts/new_inherit.py leishen_zeus`（`--dry` 先看；已有文件不带 `--force` 会跳过，**带了会连 DESIGN.md 一起覆盖**）。
3. Godot `--headless --path . --import` 登记 .uid。
4. 走查命令见第七节；测试存档 `--inherit-grant=leishen_zeus:30:4:99`。

四枚各自拆出去的画面件，可当目录参考：
- 紫电：`zs_fx.gd`（755 行，全 static）· `zs_blades.gd`（常驻外形）· `zs_beat.gd`（节拍环 UI，CanvasLayer）
- 天羽：`tj_fx.gd`（963 行）· `tj_wings.gd` · `tj_dart.gd` · `tj_aim.gd`
- 逐影：`zf_fx.gd` · `zf_star.gd` · `zf_body.gd` · `zf_mark.gdshader`（唯一新着色器：影位标记 / 预警圈 / 星芒，硬色阶 + 墨边）
- 玄铁：`xb_fx.gd` · `xb_bolt.gd` · `xb_rush.gd` · `xb_body.gd`

`ZD/zs_fx.gd` 的函数表（行号）：`ok` 36 · `main(aw)` 40 · `mat` 62 · `apply_pal` 76 · `slash(center, fwd, swing, radius, span, aw, dur := 0.24, kind := 0)` 247 · `bolt(a, b, aw, w := 0.11, dur := 0.22, segs := -1, jit := 0.16)` 268 · `perfect_burst(pos, aw, big := false)` 301 · `m1_slash(contact, fwd, step, aw)` 317 · `cut_hit(pos, swing, fwd, aw, heavy := false)` 357 · `step_trail(a, b, aw)` 371 · `dash_ribbon(a, b, aw)` 395 · `aim_line(a, dir, reach, aw, hold)` 421 · `rline(a, b, aw, life := 0.5) -> MeshInstance3D` 435 · `rline_burst(a, b, aw)` 458 · `warn_ring(g, r, dur, aw)` 475 · `x_wave(pos, dir, reach, speed, aw, r := 2.2) -> Node3D` 498 · `x_hit` 579 · `cross_field` 598 · `cloud(pos, radius, dur) -> Node3D` 642 · `scorch(g, fwd, size, hold, aw)` 665 · `sky_bolt(top, hit, aw, w := 0.2)` 686 · `manga(center_world, dur := 0.18)` 697 · `warm_nodes()` 734。

`XT/xb_bolt.gd`：`static func strike(from: Vector3, to: Vector3, w: float, dur: float, aw_on: bool, opts := {}) -> Node3D`（41 行；opts：`lead` 先导从 a 往 b 长出来的秒数 · `rough` 折多狠 · `levels` · `branches` 分叉（手机档最多 1）· `halo` · `glow` · `flick` 抖几下）；调用例 `XbBolt.strike(sc, bc, 0.5, 0.3, aw, {"lead": 0.04, "rough": 0.16, "levels": 4, "flick": 2})`；`static func arc(from, to, w, dur, aw_on)`（61）；`static func jag(p0, p1, rgh, lv, rng) -> PackedVector3Array`（66）。配色 `PAL {"core": Color(0.92, 1.0, 1.0), "glow": Color(0.25, 0.92, 1.0), "dark": Color(0.02, 0.08, 0.16)}`、`PAL_AW` 赤雷；`render_priority = 4`；到点自己 `queue_free`。配色是写死在这个文件里的 → 雷神要自己的雷色就抄一份。

`XT/xb_rush.gd`（189 行）：`static make(who, aw_on, secs, brace_on := false)` · `static remember(n)` / `static nearest(p, r)` · `stop()`；`Trail3D`（`width 0.3, lifetime 0.16, min_px 2.0, smooth 1, taper 1.3`，`material_override = MeshLib.trail_material(p["accent"], p["glow"], 0, 1.25)`）；每 0.04 秒 `XbFx.rush_step(...)`、每 5 米（手机 9 米）`XbFx.rush_ring(...)`。

`TY/tj_aim.gd`（98 行）：`extends CanvasLayer`；`static func make() -> CanvasLayer`（headless 返回 null，挂 `Vfx.root`，`layer = 6`）；全屏 Control `mouse_filter IGNORE` + `draw.connect(_draw_aim)`；接口 `show_aim(on)` · `set_lock(on)` · `shot()` · `shown()`；尺寸按 `vs.y / 720.0` 缩放。

## 附 B：没查清 / 没读的

- `scripts/inherit/inherit_cine.gd`（登场演出怎么读 `cine_*` 字段）没读。
- `AM.charge_k()`（456 行）和 `A.CHARGE` 状态期间 kit 能读到什么没细读 —— 「蓄力时身前慢慢凝一把雷电」的过程画面要靠它。
- `Moves.LINK`（M1 断了多久还能接 `next`）的数值没查。
- 后处理里谁读 `cam.blur_strength`、有没有径向 / 运动模糊着色器，不在这份地图里。
- `Combat.slowmo` 在联机对打里的现行用法（完美闪避时对面什么表现）没查。
- 紫电 / 天羽 / 玄铁 kit 的部分中段（紫电 506-990 之间的各招实现、天羽 460-527 与 608-785、玄铁 770-920 与 1420-1668）只按函数表过了一遍，没逐行读。
- `_tasks/inherit/leishen_zeus/` 下另有 `tools/gpu_run.py` 和 `research/`（别的步骤产出的，没读没动）。
