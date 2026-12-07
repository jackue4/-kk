# 雷神宙斯 · 地图：招式系统 / 普攻（M1）/ 蓄力

- 只读摸底，2026-12-07，工作区 = `raid-block-world`（含未提交改动；行号以工作区文件为准，标「约」的是前半程读的、没再对一遍）。
- 没运行 Godot、没改任何已有文件。凡是「推断 / 没验证」的都明写了。
- 主要来源：`scripts/air_melee.gd`（5411 行，空战状态机）、`scripts/air_moves.gd`、`scripts/hero_defs.gd`、`scripts/kit_base.gd`、`scripts/inherit/kit_inherit.gd`、`scripts/combat.gd`、`scripts/player.gd`、`scripts/remote_player.gd`、`scripts/net.gd`、`scripts/air_foe.gd`、`scripts/raid_mob.gd`、`.claude/skills/inherit-forge/references/framework.md`，以及三枚现成传承（天羽剑诀 / 紫电双斩 / 玄铁奔雷拳）和苍鸿的蓄力光刀。

---

## 0. 一页结论

1. **招式只在空战状态（`Player.St.AIR`）里跑**。地面按「攻」会先自动升空再出招；一招进行中（`A.ATTACK`）位移归招式、人不会落地；两招之间落地 = `_leave()`，连段 / 目标全清。
2. **一招 = 一张字典**，查表顺序 `_layer_moves`（传承 def.moves）→ 英雄表 → `air_moves.MOVES`，**查不到的 id 悄悄变成 `l1`（冲拳）**。
3. 判定那一下有三条路：拳脚判定（缺省）、`proj`（交给 kit 的 `_layer_proj` 放飞行道具）、`show`（什么都不判，只发 fx 回调）。**雷神的五段全部建议走 `proj` / `show` + `root`，判定和位移都由 kit 自己做。**
4. 换 M1 有三个现成钩子：`m1_chain()`（换连段表）、`m1_press()`（按下那一下归不归 kit）、`m1_release()`；蓄力松手有 `on_charge_release(k, kind)`。**五段是「有条件分支」的（命中 / 没命中 / 矛插在哪），静态的 `next` 链表达不了 —— 建议 kit 自己管段数（`m1_press()` 返回 true + 自己调 `player.air.kit_move(...)`），`m1_chain()` 只当兜底。**
5. 招式里 kit 自己驱动位移有三种现成写法：字段 `dash_at` + `lunge`（内建「先蓄势再冲到目标身前、判定时刻刚好到位」）；kit 的 `_tick` 里写 `player.air.drive_vel`（当帧生效）；直接挪 `player.global_position`（按位置记账，推荐）。
6. **时间只有两样：全局顿帧 `Combat.hitstop` 和全局慢动作 `Combat.slowmo`（改 `Engine.time_scale`）。没有「自己正常、世界变慢」的单体时间倍率。** 慢动作是各机各的，PvP 里只慢自己这台。
7. **麻痹用 `pstun`（真人，上限 1.4 秒、连段里递减、只在非重击生效）+ `stun`（AI / 野怪）+ 很小的 `kb` + 自己画雷电特效**；别用 `freeze`（会给对面套冰壳）和 `sup`（佛掌的神识压制）。
8. **「准星」没有系统级概念**，自动索敌不看准星；天羽剑诀自己写了一套屏幕中心射线（`aim_point()`），可以照抄。
9. 内建蓄力的画面（`Vfx.cast_charge` + 每 0.11 秒往上的 `Vfx.ribbon_burst`，境界色）**不改公共文件关不掉**；想要「身前慢慢凝一把雷矛」只能 kit 自己做蓄力（不进 `A.CHARGE`）。
10. PvP 里本机 `_hit_one` 打真人**当场只会得到 0 或 -1**（挡没挡、闪没闪是对面那台机器判的）——「矛插在敌人身上」这个状态不能只凭返回值。

---

## 1. 一招从按键到判定（问题 1）

### 1.1 每帧谁先谁后

`scripts/player.gd` `_process`（约 1477-1517）：

```
melee.tick → caster.tick → air.tick → ult.tick → kit.tick → fruit.tick → _air(dt)（真正 move_and_slide）
```

- `air.tick`（`air_melee.gd` 约 3040）开头每帧 `_drives = false; drive_vel = Vector3.ZERO`，然后按状态分派。
- **kit 的 `_tick` 排在 `air.tick` 之后、`_air(dt)` 之前** —— kit 这时写 `player.air.drive_vel` 当帧就用上（framework.md 第十一节原话：「kit 的 _tick 在 air.tick 之后，写了当帧生效」）。
- 战斗时钟：`cdt = Combat.cdt(dt)` = `min(dt, 1/30) × 顿帧倍率`（`scripts/combat.gd`）。招式计时 `_t += cdt / (被神识压制且判定前 ? Combat.SUP_WIND : 1.0)`（`air_melee.gd:3145`）。

### 1.2 流程

```
按「攻」
 ├─ 地面：player_melee.gd 约 348-359 → fajue_attack()? → _to_air_combat() → air.press_from_ground(true)（air_melee.gd:916）
 └─ 空战：air_melee._unhandled_input（约 924-950，只在 player.st == AIR）→ press_attack()；松开 → _m1_kit_release()

press_attack()（967 起）依次：
  驭龙 rider → 不在空战 / 大招中 / 死了 / _fruit_lock() 直接返回
  → 对波连点 / 对拼连点 / 被擒连点 → 对波预警接波 → _try_swat() 弹气弹 → player.fajue_attack()
  → _m1_kit_press()            ← kit 的 m1_press() 返回 true 就到此为止
  → _buf_at = _now(); _hold_used = false; if _consume(): _buf_at = -10.0   （按键进 0.25 秒缓冲）

_consume()（1058-1112）
  IDLE / GUARD：瞬身反击 → 坠星踏（对手砸进地里）→ 英雄空中连击（kit 换了 M1 时不接）→ 瞬身追击（kit 换了 M1 也照接！）→ _begin_combo()
  DASH：_dash_atk = true      RUSH：吃掉
  ATTACK：这一招带 launch 且已判定 → 追击或拒绝；_whiff_lock → 拒绝；
          _t >= hit - 0.04 且 _next_id() != "" → _queued = true（到 chain 时刻自动接）

_begin_combo()（1355-1385）→ _pick_target()、_link_id() → 没目标朝镜头出手 / 近身直接出 / 远了 _start_rush()
_start_move(id, chained := false)（1600-1668）→ state = A.ATTACK，付 mp，摆姿势，_kit_fx("start", {})
_tick_attack(cdt)（3404-3485）→ 位移（吸附）→ 到 hit：_resolve → 到 chain：接下一招 → 到 end：_to_idle()
_resolve(a, kd, mul)（3700-3775）→ proj / show / aoe / 拳脚判定 → _kit_fx("hit", {...})
_kit_fx(phase, data)（约 3835-3840）→ 只有招式带 "fx" 才调 player.kit.on_move_fx(tag, phase, move_id, data)
kit_inherit.on_move_fx（kit_inherit.gd:281-286）→ 是本传承的招 → _layer_fx(tag, phase, id, data)；不是 → 转给英雄 kit
```

### 1.3 关键函数原文

查表（`air_melee.gd` 约 386-391，`_mv`）：`_layer_moves` → `_hero_moves` → `Moves.MOVES.get(id, Moves.MOVES["l1"])`。

`_begin_combo`（`air_melee.gd:1355-1385`）：

```gdscript
func _begin_combo() -> void:
	target = _pick_target()
	_engage = ENGAGE_KEEP
	var id := _link_id()
	if target == null:
		face_yaw = player.cam.yaw
		has_face = true
		_start_move(id)
		return
	var dist := Proj.aim_of(target).distance_to(player.center()) - _gap(target)
	# 摇杆后拉 + 攻（空手起手、目标就在跟前）：投技「擒拿抡摔」，护体挡不住
	if dist <= Moves.THROW_R and _stick_dir() == "down" and target.has_method("grab_by") and not _is_launched(target):
		_start_throw()
		return
	if _m1_kit and _m1_rooted(id):
		_start_move(id)      # 2026-12-02 kit 换的远程 M1（第一招 proj / root）：远处的目标也原地出手，不冲、不蓄
		return
	if dist > MAGNET:
		if _pvp(target) and _is_launched(target):
			_start_move(id)
			_rooted = true
			return
		if Input.is_action_pressed("attack") and not _hold_used and Unl.has("charge"):
			_pend_far = true
			_face_target()
			return
		_start_rush()
	else:
		_start_move(id)
```

`_link_id`（1392-1398）：

```gdscript
func _link_id() -> String:
	var id: String = ATK[0]
	if _clock - _last_end <= Moves.LINK and _last_id != "":
		var nx := str(_mv(_last_id).get("next", ""))
		if nx != "" and not JUG.has(nx) and ATK.has(nx):
			id = nx
	return id
```

`_start_move`（1600-1668）要点（原文太长，摘关键行）：

```gdscript
func _start_move(id: String, chained := false) -> void:
	state = A.ATTACK
	move_id = id
	_atk = _mv(id)
	var ci := ATK.find(id)
	if ci >= 0:
		step = ci
	...
	_rooted = _atk.has("proj") or bool(_atk.get("root", false))
	_open_hold = 0.0 if chained else _open_take(float(_atk["hit"]))
	...
	var fl := flair()
	if fl >= 1:
		Vfx.body_ghost(player.visual, Color.WHITE.lerp(_col(), 0.6), 0.35, 0.2)   # 每一招起手都拖一个境界色残影
	if bool(_atk.get("rear", false)) and _alive(target) and not _is_launched(target):
		_flash_step(PI * 0.9 * _flank)
	...
		rig.play(_atk["seq"])
		var sw: bool = _atk["limb"] == "sw"
	...
	_kit_fx("start", {})
```

`_tick_attack` 位移和连招段（3440-3485）：

```gdscript
	if not _alive(target) and not _hit_done and float(a.get("lunge_v", 0.0)) > 0.0 and _t >= float(a.get("dash_at", 0.0)) and not _rooted:
		drive_vel = _fwd() * float(a["lunge_v"])
	if _alive(target) and not _rooted:
		var dir := _dir_to(target)
		face_yaw = atan2(-dir.x, -dir.z)
		var flying := _is_launched(target)
		var to := (_intercept_point(target, hit_t - _t) if flying and not _hit_done else _stick_point(target, dir)) - player.global_position
		if not _hit_done and _t < float(a.get("dash_at", 0.0)):
			drive_vel = Vector3.ZERO      # 先原地蓄势，到 dash_at 才冲出去
		elif not _hit_done:
			drive_vel = (to / maxf(hit_t - _t, 0.02)).limit_length(150.0 if flying or move_id == _dash_id or bool(a.get("lunge", false)) else 80.0)
			drive_vel = drive_vel.limit_length(to.length() / maxf(player.get_process_delta_time(), 0.001))
		elif not flying or _juggled(target):
			drive_vel = (to * 8.0).limit_length(22.0)
	elif _alive(target) and a.has("proj"):
		var pd := _dir_to(target)
		face_yaw = atan2(-pd.x, -pd.z)
		has_face = true
	if not _hit_done and _t >= hit_t:
		_hit_done = true
		_resolve(a, _knock_dir(str(a.get("launch", "")), _fwd()) if a.has("launch") else _fwd(), 1.0)
		if state != A.ATTACK:
			return
	...
	if bool(a.get("auto", false)) and _hit_done and not _queued and str(a.get("next", "")) != "":
		_queued = true
		_queued_id = ""
	if _queued and _t >= float(a["chain"]) and not _whiff_lock:
		var nid := _queued_id if _queued_id != "" else str(a.get("next", ""))
		if nid == "fin":
			_start_finisher()
			return
		if nid != "":
			_start_move(nid, true)
			return
	var end_t: float = float(a["end"]) * (0.8 if _whiff else 1.0) + _whiff_pen
	if _t >= end_t:
		_last_id = move_id
		_last_step = step
		_last_end = _clock
		_to_idle()
```

`_resolve` 开头（3700-3712）：

```gdscript
func _resolve(a: Dictionary, kd: Vector3, mul: float) -> void:
	_prot_end()         # 真人对打：这一下打出去了，起身保护到此为止
	var t := target
	var hit := false
	if a.has("proj"):
		if player.kit != null and player.kit.has_method("on_proj"):
			player.kit.call("on_proj", str(a["proj"]), move_id, t if _alive(t) else null)
		_kit_fx("hit", {"hit": false, "dir": kd})
		return
	if bool(a.get("show", false)):
		_kit_fx("hit", {"hit": false, "dir": kd})      # 只摆姿势的招：没有判定
		return
```

拳脚判定命中时发出去的命中包（3742-3744）：

```gdscript
var info := {"dmg": dmg, "dir": kd, "kb": float(a["kb"]) * _kbm(heavy or launch != ""), "stun": a["stun"], "launch": launch, "heavy": heavy,
		"contact": contact, "stop": a["stop"], "pst": dmg * 0.6, "step": step, "air": true, "swing": kd,
		"gd": a.get("gd", 1.0), "brk": a.get("brk", false), "pstun": a.get("pstun", 0.0), "freeze": a.get("freeze", 0.0)}
```

> 这张表里**没有 `"inh"`**。全文件只有范围判定那条（`_resolve_area`，3890 行）带 `"inh": _layer_moves.has(move_id)`，以及 kit 这边 `kit_inherit._hit_one`（258 行）会加。framework.md 第五节说「传承的招砸地只算 `CRASH_INH`」—— 走拳脚单体判定的传承招实际上不带这个键（我只对了代码、没跑）。雷神全部用 kit 的 `_hit_one` 判定就没这个问题。

收尾回调（3775）：

```gdscript
_kit_fx("hit", {"hit": hit, "target": t if hit else null, "dir": kd, "pos": _last_contact if hit else player.center() + _fwd() * 1.6})
```

### 1.4 招式字段全表

出处：`scripts/air_moves.gd:6-16`（基础字段注释）、`scripts/hero_defs.gd:22-24`（英雄追加）、其余是在 `air_melee.gd` 里实际读到的。

| 字段 | 含义 | 在哪读 |
|---|---|---|
| `seq` | 姿势时间轴名（`combat_poses.gd` / 英雄、传承自己的姿势包）。**必填** | `_start_move` `rig.play(_atk["seq"])` |
| `limb` | `rh` / `lh` 拳、`rf` / `lf` 脚、`sw` 剑（= 亮剑刃）。**必填** | `_start_move`、`_tick_attack` |
| `tier` | 0 轻 1 重。**必填**；缺省 `heavy = tier >= 1`；tier 0 会触发「拳劲对拼」 | `_start_move`、`_resolve`、`receive_attack:4156` |
| `hit` | 判定时刻。**必填** | `_tick_attack` |
| `chain` | 连招窗口起点（`99.0` = 接不了）。**必填** | `_tick_attack:3472` |
| `end` | 收招（打空 ×0.8，再加 `_whiff_pen`）。**必填** | `_tick_attack:3480` |
| `cancel` | 这之后能用 护体 / 闪 取消后摇；缺省 99，另外判定前 `CANCEL_HEAD 0.04` 秒内也能收手 | 约 1179-1181 |
| `next` | 点按接哪一招；`""` = 收尾；`"fin"` = 终结重击 | `_next_id`、`_link_id`、长按分支 |
| `dmg` | 单位数 × `_base()`（`realm.dmg`，觉醒 ×1.3）× 连段衰减 × 熟练倍率 `_layer_dk` | `_resolve:3741` |
| `kb` / `stun` / `gd` | 击退速度 / AI 硬直 / 削护体值 | `_resolve` |
| `stop` / `trauma` / `push` | 顿帧 / 镜头震动 / 镜头前推 | `_fx_hit`（约 3932-3980） |
| `swords` | 命中后跟上几柄飞剑 | `_resolve:3764` |
| `launch` | `""` / `fwd` / `up` / `down` 击飞方向 | `_resolve`、`_on_launch`、`_consume:1087` |
| `brk` | 破防（护体挡不住） | 命中包 |
| `pstun` | 真人硬直秒数（0.2~1.4，只在非重击生效） | `_hurt:4397-4399` |
| `freeze` | 冻结秒数（0.2~2.5，原地不被推走，**套冰壳**） | `_hurt:4400-4407` |
| `heavy` | 覆盖缺省的轻重 | `_resolve:3738` |
| `mp` | 出招耗灵力 | `_start_move:1622` |
| `rear` | 起手先闪到对手侧后方 | `_start_move:1629` |
| `pass` | 判定后整个人穿到对手身后 | `_resolve:3767` |
| `reach` | 多够几米 | `_resolve:3725` |
| `lunge` | 远距离吸附上限 80 → 150 米 / 秒 | `_tick_attack:3451` |
| `lunge_v` | 没目标时朝前冲多快 | `_tick_attack:3440` |
| `dash_at` | 这之前原地蓄势，之后才冲 | `_tick_attack:3447` |
| `auto` | 判定后不用按键自动接 `next` | `_tick_attack:3468` |
| `proj` | 判定那一下改成 `kit.on_proj(kind, move_id, target)`；自动 `_rooted` | `_resolve:3704`、`_start_move:1617` |
| `show` | 没有判定，只发 fx 回调（不算打空、不锁连招） | `_resolve:3710` |
| `root` | 原地出手，不吸附 | `_start_move:1617`、`_m1_rooted` |
| `aoe` / `aoe_fwd` / `line` / `radial` | 范围判定（圈 / 前移 / 线 / 朝外击退） | `_resolve_area`（约 3853-3911） |
| `qi` | 挥出去带一道新月弧光（境界色） | `_resolve:3721` |
| `armor` | 霸体：判定前（`auto` 的整招）挨打只掉一半血、不硬直；能打死就不扛 | `receive_attack:4190-4194` |
| `fx` | 标签。**带了才有** `on_move_fx(tag, phase, id, data)`；phase = `"start"` / `"hit"` | `_kit_fx` |
| 自定义键 | 表里多写的键没人管，kit 可以自己读（紫电的 `beat`） | — |

常量（`air_melee.gd` 约 54-99、`air_moves.gd`）：`HOLD_T 0.24`、`CHARGE_FULL 0.7`、`CHARGE_MAX 1.2`、`BUFFER 0.25`、`RUSH_R 36`、`RUSH_SPD 62`、`MAGNET 4.5`、`STICK 1.4`、`ENGAGE_KEEP 5.0`、`AWAKE_DMG 1.3`、`Moves.LINK 0.45`、`Moves.CANCEL_HEAD 0.04`、`Moves.THROW_R 4.5`、英雄 `rush_r 11.0`（拳、剑两张表都是）。

### 1.5 对雷神传承意味着什么

- 招式 id 全局查表、查不到变冲拳：**id 必须和 def.moves 里的键一字不差**，前缀按脚手架给的号段走。
- `show` / `proj` 的招不走 `_fx_hit`，所以**没有内建的境界色命中特效、顿帧、镜头** —— 好处是颜色全归自己，代价是顿帧 / 震动 / 前推要 kit 自己调（`Combat.hitstop`、`player.cam.add_trauma / push_in / fov_punch / kick_rush`）。
- 关不掉的内建画面只剩一样：`_start_move` 里每招起手的 `Vfx.body_ghost`（白 + 境界色，0.35 透明度 0.2 秒）。
- `fx` 标签一定要写，否则 `_layer_fx` 收不到 `start` / `hit`。
- `show` / `proj` 的招 tier 写 0、又没有 `armor` / `auto` 的话，判定前被对面**近身轻击**打到会进「拳劲对拼」（`receive_attack:4156-4158`）。投矛、凝矛这种动作进对拼很怪，建议 `tier: 1` 或 `armor: true`。
- 传承持续时间来自 def 的 `dur`（`fruit_layer.gd:155`：`float(d.get("dur", 15.0)) + Store.dur_bonus(i)`）；M1 换表只在 `_fruit_on()` 期间有效。五段打一轮要几秒，持续时间得配得上（这条归框架那份地图细查）。

---

## 2. 换 M1 的三个钩子、远程 M1、next / 缓冲 / 窗口（问题 2）

### 2.1 钩子原文（`air_melee.gd:997-1055`）

```gdscript
#   m1_chain() -> Array    招式 id（kit 的 def.moves 里的，即 _layer_moves）；非空 = 这张表顶替英雄的 M1 连段（觉醒版就返回另一张）。
#                          表里的招照常走拳脚判定（dmg / aoe / launch……，熟练倍率 _layer_dk 照乘）、或 show / proj 交给 kit；
#                          第一招是 proj / root 的（远程 M1）= 远处的目标也原地出手、不冲过去。用 kit 表时英雄的空中连击 j1~j3、摇杆派生不接。
#   m1_press() -> bool     每按一下「攻」（对波 / 对拼 / 被擒连点、接波、弹气弹这些场合之后）先问 kit：true = kit 自己做了（不出连段、不进缓冲、
#                          按住也不转蓄力）；false = 照常（kit 可以只记一下按键时刻，比如节拍判定）
#   m1_release()           松开「攻」（kit 有这个方法就每次都调）
#   on_charge_release(k, kind) -> bool（老接口）：长按蓄力松手那一下归 kit

func _m1_sync() -> void:
	var kc := _m1_chain()
	if not kc.is_empty():
		if not _m1_kit or ATK != kc:
			ATK = kc
		_m1_kit = true
	elif _m1_kit:
		_m1_kit = false
		ATK = _chain_awake if awake_t > 0.0 and not _chain_awake.is_empty() else _chain_base

func _m1_kit_press() -> bool:
	var kl := _m1_kit_node()
	if kl == null or not kl.has_method("m1_press") or not bool(kl.call("m1_press")):
		return false
	_buf_at = -10.0
	_hold_used = true       # 这一下归 kit：按住也不转蓄力（松手 _held 归零时自己复位）
	_pend_far = false
	return true

func _m1_rooted(id: String) -> bool:
	var mv := _mv(id)
	return mv.has("proj") or bool(mv.get("root", false))
```

- `_m1_sync()` 每帧调一次（约 3074 行）+ `_consume()` 开头再调一次（1059）。所以 **`m1_chain()` 每帧都会被问**，返回的表可以随状态变（沧海的表就是看状态换的）。
- `m1_override()`（1032）给界面 / 自检看 M1 是不是被换了。
- 这几个方法基类 `kit_inherit.gd` 里**没有定义**（只在 394-404 行注释里列了，另有 `m1_held()`），子类写了才生效（`has_method` 判断）。

### 2.2 「远程 M1」怎么判

就一行：`_begin_combo` 的 `if _m1_kit and _m1_rooted(id): _start_move(id); return`（1369-1371）。**只看这次要出的那一招**有没有 `proj` 或 `root: true`。成立 = 不管多远都原地出手，不走 `_start_rush()`、不进 `_pend_far`（按住等蓄力那条）。

不成立且距离 > `MAGNET 4.5`：走内建冲刺 `_start_rush()`（约 1459-1499）—— 境界色 `Vfx.dash_start`、`f_rush` 姿势、62 米 / 秒；超过英雄 `rush_r 11.0` 就原地挥空；PvP 还要扣 `PVP_RUSH_MP 5`、走起手前摇。**雷神不想要这套通用冲刺，第一招（以及任何可能从空手起的那一招）都要带 `root` / `proj`。**

### 2.3 next / 缓冲 / 窗口

- **按键缓冲**：`press_attack` 记 `_buf_at`，之后 `BUFFER 0.25` 秒内每帧重试 `_consume()`（`tick` 3179-3183）。
- **招内接下一招**：`_consume` 的 ATTACK 分支 —— `_t >= hit - 0.04` 之后按才算，`_next_id()` 非空就 `_queued`，到 `chain` 时刻 `_start_move(nid, true)`。kit 换的 M1 `_next_id()` 直接返回这一招的 `next`（1131-1132），**不接摇杆派生**。
- **收招后续接**：`_link_id()` —— 上一招 `end` 之后 `Moves.LINK 0.45` 秒内再按，接它的 `next`，但要求 **`next` 在当前 `ATK` 表里**（`ATK.has(nx)`），否则从 `ATK[0]` 起。
- **自动接**：`auto: true` + `next != ""` → 判定后自动排队，到 `chain` 接。
- **打空锁**：拳脚判定有目标却没打着 → `_whiff_lock`，这一招不能接下一段（`show` / `proj` 不会进这条）。
- **取消**：`cancel` 之后或判定前 0.04 秒内可以 护体 / 闪 取消；闪现取消走 `on_blink()`（约 3664-3681：`_iframe = max(_iframe, 0.25)`、`Combat.clear_hitstop()`）。

### 2.4 现成三种用法

| 传承 | 做法 | 文件 |
|---|---|---|
| 天羽剑诀 | `m1_chain()` 返回远程表（`"proj": "feather", "root": true, "fx": "m1"`，hit 0.1 / chain 0.24 / cancel 0.2 / end 0.42），`_layer_proj` 放羽刃；蓄力 `on_charge_release` 换成重矛 | `scripts/inherit/tianyu_jianjue/` |
| 紫电双斩 | `m1_chain()` 返回六刀近战表（每刀 `pstun 0.36~0.46`、自定义 `beat`），`m1_press()` 返回 false 只记节拍 | `scripts/inherit/zidian_shuangzhan/` |
| 离火（lihuo） | `m1_press()` 返回 true + `m1_release()`，kit 自己分点按 / 按住（`TAP_T`），自己调 `player.air.kit_move(...)` | `scripts/inherit/` 下 lihuo 那枚 |

天羽的原文（kit 里）：

```gdscript
func m1_chain() -> Array:
	if not _fruit_on() or _locked() or ammo < 1.0:
		return []
	return M1_AW if _look_aw() else M1_BASE
```

自检样板：`_tasks/inherit/batch_ling/m1_selftest.gd`（11 项，配 `m1_probe_kit.gd`）—— 里面有 `air.press_attack()`、`air.m1_override()`、`air.ATK`、按住 0.9 秒 kit 接了就一直 IDLE 这些断言，雷神的 M1 自检可以照它写。

### 2.5 `kit_move`：kit 自己出一招（`air_melee.gd` 约 5176-5198，原文）

```gdscript
func kit_move(id: String, t: Node3D = null, opener := false, pick := true) -> bool:
	if player.st != Player.St.AIR or player.dead or player.ult.active or _fruit_lock():
		return false
	if state == A.HURT or state == A.BLOWN or state == A.CRUSH or state == A.DOWN or state == A.CLASH or state == A.BRAWL \
			or state == A.GRABBED or state == A.THROW or state == A.DEAD or state == A.STOMP or state == A.CHARGE or state == A.SMASH:
		return false
	if state == A.ATTACK and not _hit_done:
		return false
	parry_t = 0.0
	_parry_dom = false
	_pend_far = false
	_end_blade()
	target = t if _alive(t) else (_pick_target() if pick else null)
	if target == null:
		face_yaw = player.cam.yaw      # 没有目标：朝镜头前方出手
		has_face = true
	_engage = ENGAGE_KEEP
	_queued = false
	_buf_at = -10.0
	if opener and _pvp(target) and Proj.aim_of(target).distance_to(player.center()) - _gap(target) > MAGNET:
		_open_begin()
	_start_move(id)
	return true
```

- 直接 `_start_move`，**跳过 `_begin_combo` 的距离判断 / 投技 / 内建冲刺**。
- 正在出招且还没判定时返回 false（要强行换招得先 `air._to_idle()`，紫电的 `_end_move(id)` 就是这么收的：`if air.state == air.A.ATTACK and air.move_id == id: air._to_idle()`）。
- `opener = true` 且打真人且远：走起手规则（从动身到判定不足 `PVP_OPEN_T 0.3` 秒的自动补一段蓄势，并通知对面「lead 秒后判定」，`_open_take` 761-771）。

### 2.6 对雷神传承意味着什么

五段 M1 的走向依赖「矛在哪」：手里 → 踢出去 ①；插在人身上 → ②③④⑤；插在地上 → 冲过去捡再 ①。静态 `next` 链表达不了这种分支。两条路：

**A. 表驱动（`m1_press()` 返回 false，`m1_chain()` 按状态换表）**
- 好处：缓冲 / 连招窗口 / 续接都是现成的。
- 坑（都对过代码）：
  1. 按住「攻」：第一招是 root 的话一按就先出 ①（`_begin_combo:1369`），蓄力要等这招收完才开始；②~⑤ 里判定后还按着且 `next != ""` → 内建 `_start_charge(true)`（3196-3197），带内建蓄力画面。
  2. 收招后从 IDLE 续接走 `_begin_combo`，**摇杆后拉 + 贴身 = 英雄的投技「擒拿抡摔」**（1366，排在 kit 判断之前）。第 ④ 段偏偏要读摇杆方向，玩家很可能正拉着摇杆。
  3. 目标被打飞后 IDLE 里再按：`_can_chase()` 成立就走英雄的瞬身追击 `_start_chase()`（1073-1074，kit 换了 M1 也不跳过），之后接的是英雄的 j1。
  4. 表里的招带 `launch` 且已判定：再按 = 追击或直接拒绝（1087-1092）。

**B. kit 全管（推荐）：`m1_press()` 返回 true，kit 自己记段数、自己调 `kit_move`**
- `press_attack` 到 `_m1_kit_press()` 就结束：不进缓冲、`_hold_used = true`（内建蓄力不会起）、投技 / 追击 / 空中连击都不会插进来。
- kit 要自己补的：按键缓冲（记按下时刻，`_tick` 里 0.25 秒内重试 `kit_move`，因为判定前 `kit_move` 会拒绝）、点按 / 按住的区分（`m1_release()` + `m1_held()`）、段数超时复位。
- 想保留的内建反应要自己放行：比如 `air.counter_ready()`（瞬身反击）、`air.otg_ready()`（坠星踏）成立时返回 false 让框架接 —— 但那时框架会用 `m1_chain()` 的表 `_begin_combo`，所以 **`m1_chain()` 仍然要返回一张兜底表**（当前该出的那一段打头），顺带让 `_m1_kit = true`（界面换字、不接英雄空中连击、御风突进途中按攻也出我们的招而不是破空蹬之后接英雄拳）。

---

## 3. 蓄力（问题 3）

### 3.1 内建流程

- 计时（`tick` 3146-3149）：`holding = Input.is_action_pressed("attack") and not player.is_dashing() and not caster.demo_hold_attack and not player.fajue_mode()`；`_held` 按**真实 dt** 累加；松开时 `_hold_used = false`。
- 进蓄力（3185-3197 原文）：

```gdscript
if _held >= HOLD_T and not _hold_used and not player.caster.busy() and Unl.has("charge"):
	if state == A.ATTACK and JUG.has(move_id) and _is_launched(target):
		if _hit_done:
			_hold_used = true
			_start_finisher()
	elif state == A.IDLE and _is_launched(_launched) and _reach(_launched):
		_hold_used = true
		target = _launched
		_start_finisher()
	elif state == A.IDLE or state == A.RUSH or state == A.DASH:
		_start_charge()
	elif state == A.ATTACK and _hit_done and str(_atk.get("next", "")) != "":
		_start_charge(true)
```

- **`Unl.has("charge")`：蓄力 5 级才开放**（`scripts/unlocks.gd:42`：`{"id": "charge", "lv": 5, ..., "desc": "按住「攻」蓄力，松手打出破防重击"}`）。测试模式默认全开（见项目记忆 level-unlocks）。
- `_start_charge(from_chain := false)`（1672-1688）：`state = A.CHARGE`、`rig.play("f_chg")`、`Vfx.cast_charge(player.center(), _col(), CHARGE_FULL)`、`Sfx.play("ascend", -12.0, 1.6)`、`player.cam.fov_punch(-4.0)`；从连段里转来的直接从 `CHARGE_FULL × 0.35` 起蓄。
- `_tick_charge(dt)`（约 3488-3516）：原地（`_drives = true`）、面向目标、0.5 处金光提示（`Moves.BRK_AT`）、**非精简档每 0.11 秒一道往上的 `Vfx.ribbon_burst`**、震动、`hero.set_glow`；松手或蓄到 `CHARGE_FULL + CHARGE_MAX = 1.9` 秒自动放。
- 松手（1703-1714 原文）：

```gdscript
func _release_charge() -> void:
	var k := clampf(_charge / CHARGE_FULL, 0.0, 1.0)
	var kind := _smash_kind if _auto_release >= 0.0 else _read_kind("fwd")
	_hold_used = true
	_chase = false
	if player.kit != null and is_instance_valid(player.kit) and player.kit.has_method("on_charge_release"):
		state = A.IDLE
		_t = 0.0
		if bool(player.kit.call("on_charge_release", k, kind)):
			return
	_start_smash(kind, k, true)
```

  `k` = 蓄了几成（0~1，0.7 秒满）；`kind` = `"fwd"` / `"up"`（按着跳或摇杆前）/ `"down"`（摇杆后）。
- 缺省重击 `_start_smash` / `_tick_smash`（约 1717-1755、3519-3578）：飞到目标身前（≤ 150 米 / 秒、≤ 0.32 秒），伤害 `1.5 + 1.3k`，`k >= 0.5` 破防；PvP 扣 `PVP_FLY_MP 6`。
- `charge_k()`（约 456）：只在 `A.CHARGE` 时返回 `clampf(_charge / CHARGE_FULL, 0, 1)`，kit 可以读它画进度。

### 3.2 现成的两个覆盖

天羽（原文）：

```gdscript
func on_charge_release(k: float, kind: String) -> bool:
	if not _fruit_on() or _locked() or ammo < float(CS_COST):
		return super.on_charge_release(k, kind)
	_cs_k = clampf(k, 0.0, 1.0)
	return player.air.kit_move("tj0_cshot", player.air.target, false, true)
```

`"tj0_cshot"` = `"proj": "lance", "root": true`，`_layer_proj` 里放重矛；钉进地里的桩子留 5 秒。

苍鸿（`scripts/heroes/kit_canghong2.gd` 约 357-489）：`on_charge_release` → `kit_move(CS_MOVE[kind], ...)`；`cs_wave(...)` 建一个 `Wave` 节点（`cg_wave.gd`），带 `wreck` / `wreck_path` / `floor_fn` / `on_hit` —— **一路飞一路毁地形的飞行物**，沿路 `trench(...)`，`CgFx.air_split` 撕空气。基类 `kit_inherit.on_charge_release`（297-300）缺省就是转给英雄 kit。

### 3.3 对雷神传承意味着什么

需求：「在角色前方缓慢凝结雷电武器，沿准星爆射；所过之处空间撕裂后闭合；打到地面破坏地形并留在地上」。

- **判定 / 飞行 / 毁地形**都有现成零件：`kit_base.blast(pos, radius, power := 1.0, dir := Vector3.ZERO)`（272）、`trench(from, to, width, power := 1.0)`（281）、`floor_y(p)`（291）；天羽的桩子（落地留 5 秒）、苍鸿的 `cs_wave`（沿路毁地形 + 撕空气）是最接近的两个先例。
- **「缓慢凝结」的画面**是问题：进了内建 `A.CHARGE` 就一定有境界色的 `cast_charge` + 往上的彩带（项目记忆里用户两次否过彩带类聚气）。不改 `air_melee.gd` 关不掉。三个办法：
  1. **kit 自己做蓄力（推荐）**：`m1_press()` 返回 true（`_hold_used = true`，内建蓄力不起），用一招「蓄力招」承载 —— `proj` + `root`，`hit` 写成最长蓄力时间（比如 1.6 秒 = 蓄满自动放），松手时 kit 把 `air._t` 直接拨到 `hit`（佛掌有先例：`air._t = float(air._atk["hit"])`），`_layer_proj` 里按蓄了多久定威力。蓄力期间人原地、可以给 `armor`、能被 护体 / 闪 取消，凝矛特效在 `_layer_fx("...", "start", ...)` 起、`_tick` 里按 `air._t` 推进。
  2. 接受内建画面，只覆盖 `on_charge_release`（天羽做法）：省事，但有彩带、颜色不对。
  3. 给 `air_melee.gd` 加一个可选钩子（例如 kit 有 `charge_fx()` 就不出内建特效）：最干净，但要动公共文件，得负责人拍板。
- **点按 / 按住怎么分**（走 B 路线时）：两个做法 ——（a）离火式：按下不动，`TAP_T` 内松手 = 点按出段，按过了 = 蓄力（点按晚 0.1 秒左右出手）；（b）按下立刻出 ①，判定前（① 的 `hit` 要 ≥ 0.24 秒）还按着就 `air._to_idle()` 再 `kit_move` 蓄力招（点按零延迟，按住是「起手动作化成蓄力」）。只有矛在手里时才需要这个区分。
- 内建蓄力还受 5 级解锁限制；kit 自己做就不受（要不要也跟 5 级走，得定）。

---

## 4. 位移谁在驱动、kit 怎么自己驱动（问题 4）

### 4.1 规则

`scripts/player.gd:1750-1761`（`_air`）：

```gdscript
if air.drives():
	# 拳脚出招 / 突进 / 受击：位移交给招式；顿帧时原地定格
	if not Combat.frozen():
		velocity = air.drive_vel
		move_and_slide()
		if global_position.y < 0.0:
			global_position.y = 0.0
	return
```

- `air.drives()`（约 414）= 本帧 `_drives`。`A.ATTACK` / `CHARGE` / `SMASH` / `RUSH` / 受击等都置 true。
- **出招中：不读摇杆、不落地、顿帧时不动。** `drive_move(dt, want)` 这个 3C 钩子只在 `air.drives()` 为 false 时才问（`_air` 1772 行），出招中不问。
- 不在出招：摇杆自由飞（`_fly_basis()` × `AIR_SPEED` × `air.move_mul()`），kit 写了 `drive_move` 就接管；kit 还能写 `move_k()` 给移动倍率（`air_melee.gd:436-444`，佛掌架势中 0）。

### 4.2 一招内部的位移，四种现成写法

| 写法 | 怎么做 | 先例 |
|---|---|---|
| ① 字段 | 不 root；`dash_at` 之前原地蓄势，之后 `drive_vel = to / (hit - t)`，`lunge: true` 上限 150 米 / 秒，**保证判定时刻到目标身前**（`_stick_point`）；没目标 `lunge_v` 朝前冲 | 镇岳崩山 `zy_bs`：`"launch": "fwd", "lunge": true, "lunge_v": 46.0, "reach": 0.7, "armor": true, "dash_at": 0.19`，hit 0.26；苍鸿一闪 `cg_jh`：`"lunge": true, "lunge_v": 110.0, "pass": true, "dash_at": 0.13` |
| ② 写速度 | 招式 `root`；kit 的 `_tick` 里 `player.air.drive_vel = ...`（在 `air.tick` 之后，当帧生效；顿帧时不走） | `air.drive_vel = (want - player.global_position) / maxf(dt, 1e-3)`（白霄）、`((goal - me) / left_t).limit_length(70.0)`（红线）、玄铁奔雷拳 `_e_drive()`（`kit_xuantie_benleiquan.gd:571-606`） |
| ③ 挪位置 | `player.global_position = p; player.velocity = Vector3.ZERO; air.drive_vel = Vector3.ZERO; air.face_yaw = ...; air.has_face = true`，自己先射线查墙 | 紫电 `_dash_tick(cdt)`（kit 约 654-690），招式变了 / 状态不是 ATTACK 就中止 |
| ④ 瞬移 | `player.air.safe_spot(pivot, want)` → `player.global_position = to` → `player.cam.call("warp_follow", old - to)` → `player.face_now(yaw)` | 紫电 `_tele(pivot, want, ghost)`（约 991-1008）、`_thunder_flash`（约 472-505）；内建 `_flash_step(ang, lift := 0.0)`（约 1511-1536） |

落点安全：`safe_spot(pivot: Vector3, want: Vector3) -> Vector3`（约 1584-1592，脚底坐标，找不到返回 `Vector3.INF`）；实心查询 `player.solid_hit(c, to, 0.4)`（玄铁 627 行在用）。

### 4.3 帧率坑（玄铁奔雷拳的注释，原文，`kit_xuantie_benleiquan.gd:609-611`）

```
## 出拳那一刻把突进补齐 / 拉回到该到的位置（按位置记账，不按帧）：
## 突进窗口只有 0.14 秒，按帧给速度的话 —— 10 帧时窗口里只落一帧（只冲 4 米、拳够不着 8 米外的人，网页探针上 E 不过）；
## 卡一帧后物理补步又会冲过头（紫电实测一次冲 14 米）。该到的位置 = 起冲点 + 方向 × min(6 米, 停在目标前 1.3 米)，路上有墙就停墙前。
```

`_e_catch_up()`（612-645）就是判定那一刻按「该到的位置」补齐 / 拉回，路上用 `player.solid_hit` + 射线查墙（排除 `combatants` / `remote_players` 组）。

### 4.4 对雷神传承意味着什么

- **② 蓄力暴冲**：两条都行 —— 字段版（`kit_move` 起手 + `dash_at` + `lunge`，内建保证判定时到位，上限 150 米 / 秒，所以冲 30 米至少要留 0.2 秒冲刺窗口）；或 `root` + kit 按位置驱动（紫电 / 玄铁写法，短窗口一定要在判定那一刻按位置补齐）。越肩镜头、模糊、空间扭曲和位移无关，另做。**不要让它从 `_begin_combo` 起手**（会先走内建通用冲刺）。
- **没命中去捡矛**：目标是地上一个点不是敌人，字段版用不了（它只认 `target`），必须 kit 驱动（③ 或 ④）。
- **④ 踢飞后自己后撤**：招式 `root`，判定后 kit 在 `_tick` 里写 `air.drive_vel = -dir * v` 持续零点几秒（离火的后坐就是这么写的，约 324 行）。
- 所有位移都要查墙 / 查落点；顿帧期间 `_air` 不走速度，但直接挪位置的写法不受顿帧拦，自己要判 `Combat.frozen()`。
- 出招中不会落地，所以贴地追人 / 捡矛时注意别钻地（`global_position.y < 0` 只兜最底），落点用 `floor_y(p)` 抬一下。

---

## 5. 时间控制 / 子弹时间 / PvP（问题 5）

### 5.1 现成的只有这些（`scripts/combat.gd`，129 行，读全了）

| 接口 | 作用 |
|---|---|
| `hitstop(sec, scale := 0.03)` | 全局顿帧：`Combat.cdt` 乘这个倍率；`scale 0.0` = 完全定格（`Combat.frozen()` 为真） |
| `clear_hitstop()` | 立刻解除 |
| `slowmo(low := 0.15, hold_sec := 0.4, ramp := 0.45)` | **改 `Engine.time_scale`**，按真实时间保持 `hold_sec` 后二次曲线回到 1 |
| `slowmo_release(ramp := 0.14)` / `slowmo_k()` | 提前收 / 现在慢到几成 |
| `cdt(dt)` / `now()` / `time_scale()` / `frozen()` | 战斗时钟 |
| `sup_set(n, sec)` / `sup_left(n)`、`SUP_MOVE 0.55`、`SUP_WIND 1.25` | 神识压制（佛掌 R）：被压的人移动 ×0.55、前摇慢 1.25 倍 —— **唯一的「单体变慢」，而且绑着佛掌的画面** |

- 镜头不受慢动作影响：`camera_rig.gd` 约 426 行 `real_dt = dt / maxf(Engine.time_scale, 0.05)`。
- 现有用法：瞬身反击 `Combat.slowmo(0.14, 0.3, 0.4)`（配 `_iframe = 0.5`，PvP 发 "air_protect"，`_vanish_counter` 约 4284-4333）；挣脱 `slowmo(0.3, 0.1, 0.25)`；击飞 `slowmo(0.3, 0.07, 0.25)` / `slowmo(0.25, 0.05, 0.3)`（`_on_launch` 约 4068-4089）；对波预警 `slowmo(0.05, WARN_MS * 0.00065, 0.2)`；觉醒演出 `Combat.slowmo(0.5, 0.55, 0.1)` + `Combat.hitstop(sum(FRAMES), 0.0)`（`awaken_cine.gd`，全程 `_iframe` 无敌、只有本机镜头）；对拼开场 `Combat.hitstop(BRAWL_FREEZE 0.3, 0.0)`。
- 过场镜头：`_start_cine(eye: Vector3, follow: Node3D, dur: float, fov: float, out := 0.25, fade_in := 0.0)`（约 4534-4547）；软镜头：kit 的 `cam_req()`（键见 `camera_rig.REQ_ZERO := {"dist": 1.0, "height": 0.0, "side": 0.0, "fov": 0.0, "roll": 0.0, "pitch": 0.0, "lag": 0.0}` + `focus` / `follow` / `rate`）。

### 5.2 PvP

- 慢动作和顿帧都是**本机的**：对面那台照常跑（房间时钟按真实时间走，`net.gd` 约 557-558）。本机慢 = 自己的操作在真实时间里更晚到，对面白赚这段时间。现有的几处都很短（保持 0.05~0.3 秒），而且瞬身那次配了无敌帧。
- 项目规矩（framework.md 第十三节 + 项目记忆）：**普通技能出手不切特写、不加慢动作**；觉醒才是过场级演出。
- 真人对打的硬规则（`air_moves.gd`）：`PVP_OPEN_T 0.3`（远处起手到判定至少 0.3 秒）、`PVP_COMBO_HITS 12` / `PVP_COMBO_T 3.2` / `PVP_COMBO_LAUNCH 3`（一套里挨够这么多自动脱身，之后 `PVP_PROTECT 1.0` 秒保护）、`PVP_WHIFF_T 0.35`（打在保护上的额外收招）。framework 第十三节的验收：写了「闪现能躲」的招起手到判定 ≥ 0.4 秒；连点测试里对手最长连续受控 ≤ 4.6 秒。实测脚本 `python -I _tasks/inherit/pvp/run_inh_pvp.py <id>`（我没跑）。

### 5.3 对雷神传承意味着什么

- 第 ⑤ 段「子弹时间 + 镜头拉远 + 角色快速蓄一把矛射出」：
  - 用 `Combat.slowmo(...)` 的话**角色自己也慢**。想要「人快、世界慢」只能假做：慢动作期间 kit 把这一招的时间轴额外推进（比如每帧给 `air._t` 补差），**但姿势时间轴是不是跟着 `air._t` 走我没查**（见第 12 节），所以更稳的是按慢动作里的实际时长去编排这一招。
  - 镜头拉远用 `cam_req()` 的 `dist`（倍率，1.0 = 原样）+ `fov`，不是硬切镜头，算软镜头，和「不切特写」的规矩不冲突；慢动作则和规矩正面冲突 —— 但这是用户这次点名要的，建议按「用户新指令优先」做，同时把它压得很短。
  - PvP 建议：保持时间压到 0.12~0.18 秒真实时间（对面此时正被 ④ 踢飞，`BLOWN` 0.75 秒 × 递减），并给自己这段补无敌帧（`player.air._iframe = maxf(...)`，有先例）；或者 PvP 干脆只留镜头拉远不慢。这要负责人定。
- 第 ② 段的「模糊、空间扭曲」和时间无关：`player.cam.fov_punch(deg)` / `kick_rush(v)` / `vertigo_pulse(v)`、`Vfx.space_ring` / `air._warp(pos, k)`（内建瞬步就在用）是现成的；全屏运动模糊有没有现成的归镜头 / 特效那份地图。
- 整套五段打真人，从 ① 命中到 ⑤ 命中建议控制在 3 秒内、总下数别太多（③ 的连击 4~6 下），否则中途对面自动脱身；④ 算 1 次击飞。

---

## 6. 选目标 / 「准星」（问题 6）

- `_pick_target()`（约 1332-1337）：镜头锁定的（`cam.lock`，`RUSH_R 36` 米内）优先，否则 `Proj.pick_target(player, RUSH_R, target)`。
- `Proj.pick_target(p, rng, cur)`（`scripts/spell_projectile.gd` 约 241-265）：先看最近打过我的，再取最近的；**不看准星 / 屏幕中心**。候选来自 `Proj.targets(tree)`（`enemies` / `swordsmen` / `air_foes` / `combat_foes` 组），`Proj.hidden(e)` 的（隐身）跳过。
- `_aim()`（约 1326-1329）= `[target, aim]` 或 `player.caster._pick()`；`air_caster._pick()`（约 505-519）= 锁定 → `Proj.pick_target` → **镜头正前方 60 米射线**（返回 `[null, 落点]`）。
- kit 这边：`near_target(r)`（`kit_base.gd:191`）、`aim_dir(t)`（199，有目标朝目标、没目标朝镜头）、`player.air.aim_fwd()`（约 3844）、`player.air.pick_target()`（约 5171）。
- 没目标出招：`face_yaw = player.cam.yaw`（`_begin_combo:1360`、`kit_move`）。
- **真正的「准星」只有天羽自己写的**（`kit_tianyu_jianjue.gd`）：`aim_point()`（约 1208-1239）—— 从镜头过屏幕中心打一条 60 米射线，约 2° 锥里有敌人就取敌人，否则取地面 / 墙的落点；`_aim_at(from, t)`（约 1243-1249）没目标时用 `-player.cam.global_basis.z`。配套越肩镜头 `cam_req()`：`{"side": 1.1, "height": 0.4, "dist": 0.62, "fov": -6.0, "lag": 0.08, "rate": 6.0}`。

### 对雷神传承意味着什么

- 「沿准星爆射」照抄天羽的 `aim_point()` / `_aim_at()` 即可（复制到自己 kit 里，别 import 别的传承）。屏幕上有没有画准星图案、触屏上怎么瞄，归界面 / 3C 那份地图。
- ① 踢矛的目标建议：有锁定 / 自动目标就朝它（`kit_move(id, t, ...)` 会把 `air.target` 定下来，`on_proj` 的第三个参数就是它），没有就沿准星。蓄力矛按需求明确是「沿准星」，不要自动吸附到 `air.target`。
- 自动索敌半径 36 米；矛飞多远、② 冲多远要和它对上。

---

## 7. 地面 vs 空中（问题 7）

- `press_attack()` 开头 `player.st != Player.St.AIR` 直接返回；`_unhandled_input` 也只在 AIR 生效。
- 地面按攻：`player_melee.gd` 约 348-359 —— `if player.fajue_attack(): return` → `if _to_air_combat(): player.air.press_from_ground(true); return`。`enter_air_combat()`（`player.gd` 约 1203-1219）要求 `is_light_mode()`。
- `air.tick` 里（约 3129-3133）：`if player.st != Player.St.AIR: if state != A.IDLE or _engage > 0.0: _leave(); return` —— `_leave()`（约 3635-3660）清掉 `target`、`_last_id`、`_queued`、`_buf_at`、`_launched`……
- 落地条件（`player.gd:1792-1793`）：不在上升期、`vy <= 0.5`、`_touching_floor()` → `_land()`。**只有自由移动那条分支会落地**；出招中（`air.drives()`）和 kit 接管移动（`drive_move` 返回了速度）都不落地，后者要自己调 `land_now()`（`kit_inherit.gd:377`）。
- 传承（`fruit_layer.gd`）：`eat()`（326 起）会进空战、换 `player.kit`、`player.air._layer_moves = d.get("moves", {})`；落地不结束传承，只有转光遁 / 俯冲才 `end("left_air")`（484）；到时间了如果正在出本传承的招，最多等 1 秒让它判定完（约 494-500）；`end()` 时正在出传承招就 `a._to_idle()`。

### 对雷神传承意味着什么

- 五段和蓄力**不用做地面版**：地面按攻自动升空。但两段之间如果人贴着地停下来（比如 ④ 后撤到地面、捡矛落到地上），自由移动分支会落地 → `_leave()` → 目标 / 续接全清。kit 自己记段数的话（B 路线）不怕续接被清，只是下一下又是「从地面起」（多一个升空）。要彻底避免，就让收招落点离地一点。
- 矛插在地上、插在人身上这些状态都挂在 kit 里（不在 `air` 里），不会被 `_leave()` 清；但 `on_fruit_end` 要自己收（基类只 `_gen += 1`）。
- 延时回调一律带 `_gen` 和 `is_instance_valid` 判断（天羽的 `_after(sec, fn)` + `_evs`，用 `Combat.cdt` 走表）。

---

## 8. 摇杆方向怎么读（问题 8）

- `air_melee._stick_dir()`（1116-1122）：`""` / `"up"` / `"down"` / `"side"`，门槛 0.5，读 `Input.get_vector("move_left", "move_right", "move_forward", "move_back")`（键盘、触屏摇杆都走这四个动作）。
- kit 里（`kit_inherit.gd:365-373`，原文）：

```gdscript
func stick() -> Vector2:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")

## 摇杆换成世界方向（长度 0~1）：flat = 只按镜头偏航（地面 / 贴地载具）；false = 同空战（带镜头俯仰）
func stick_dir(flat := true) -> Vector3:
	var iv := stick()
	var b: Basis = Basis(Vector3.UP, player.cam.yaw) if flat else (player.call("_fly_basis") as Basis)
	return (b * Vector3(iv.x, 0.0, iv.y)).limit_length(1.0)
```

- 「按摇杆方向把人扔出去」的现成例子：`_throw_release(t)`（约 2030-2054）—— `dir = player.cam.flat_forward()`；摇杆 `"down"` → 往下砸；`"side"` → `dir.rotated(Vector3.UP, -PI * 0.5 * signf(Input.get_axis("move_left", "move_right")))`；`kd = _knock_dir(kind, dir)`；`t.call("grab_throw", kd * Moves.THROW_SPD * _kbm(true), dmg)`。
- 击飞方向换算 `_knock_dir(kind, flat)`（1779-1785）：`up` = `flat × 0.22 + 上`；`down` = `flat × 0.3 + 下`；其余 = `flat + 上 × 0.16`。
- 蓄力松手读方向 `_read_kind(fallback)`（1692-1700）：按着跳 / 摇杆前 = `"up"`，摇杆后 = `"down"`。
- 闪现方向也是摇杆 × `_fly_basis()`（`player.blink()` 约 1280-1336；kit 的 `blink_press` 在所有拒绝条件之后、扣次数之前被问，约 1291）。

### 对雷神传承意味着什么

- ④ 的方向：`var d := stick_dir(true)`，长度太小（没推）就用缺省 —— 建议「从自己指向敌人」（`aim_dir(t)`），这样不推摇杆 = 朝前踢飞、自己往后撤；再用 `Moves.knock_dir("fwd", d)` 抬一点仰角。要不要支持往上 / 往下踢（`stick_dir(false)` 带镜头俯仰），待定。
- 触屏上摇杆在左手、攻在右手，同时推摇杆 + 点攻没问题；但**不推摇杆的缺省方向必须好用**（手机玩家很多时候不推）。
- 走表驱动（A 路线）时摇杆后拉 + 贴身会变成英雄投技，见 2.6。

---

## 9. 麻痹 / 硬直：AI 和真人（问题 9）

### 9.1 命中包怎么走

kit 判定统一走 `_hit_one(e, info)`（`kit_inherit.gd:257-268`，原文）：

```gdscript
func _hit_one(e: Node3D, info: Dictionary) -> int:
	info["inh"] = true      # 传承打的：对方被打飞砸地 / 撞墙只算 air_melee.CRASH_INH（联机走命中包的 inh）
	var f := _fr()
	if f == null:
		return super._hit_one(e, info)
	var k := float(f.call("dmg_k", bool(player.air._pvp(e)) or (is_instance_valid(e) and e.has_meta("inh_pvp_cap"))))
	if absf(k - 1.0) < 1e-4:
		return super._hit_one(e, info)
	var one := info.duplicate()
	one["dmg"] = float(one.get("dmg", 0.0)) * k
	return super._hit_one(e, one)
```

基类 `kit_base._hit_one`（约 250）缺省 `stun 0.6` / `kb 6.0`；范围判定 `hit_area(center, radius, info, skip := [])`（209）、`hit_line(from, dir, length, width, info, skip := [])`（228）；伤害单位 `units(u)`（301）= `player.air._base() * u`（**已含觉醒 ×1.3**）。

### 9.2 各类对象怎么吃硬直

| 对象 | 入口 | 硬直规则 |
|---|---|---|
| 真人（对面那台机器） | `remote_player.air_hit → _send → net.send_hit`（附加键 `brk / pstun / freeze / sum / sup / fj / inh / chip`，`net.gd` 约 1034-1093，收包时 `pstun ≤ 1.4`、`freeze ≤ 2.5`）→ `_hit` rpc → `Combat.net_ext` → `air_melee.receive_attack`（4113-4196）→ `_hurt`（4336-4409） | 重击：`A.BLOWN`，`_dur = 0.75 × sk`，被 `dir × kb` 推走；轻击：`A.HURT`，`_dur = 0.34 × sk`；**`pstun` / `freeze` 只在轻击分支里生效**：`_dur = maxf(_dur, clampf(ps, 0.2, 1.4) * sk)`；`sk` = 这一套里挨得越多越短（`_pvp_took` 约 775-800），挨够数自动脱身 + 1 秒保护 |
| AI 修士 `air_foe.gd` | `air_hit`（约 678-757） | 可能瞬身 / 护体 / 弹反 / 罡气挣脱；硬直 = `info.stun × Moves.stun_scale(_combo_n)` → `S.STUN`，被 `dir × kb` 推；带 `launch` → `_launch(dir * kb)`；**不认 `pstun` / `freeze`**；被神识压制（`Combat.sup_left(self)`）时不能瞬身 |
| 野怪 `raid_mob.gd` | `air_hit`（约 920-943） | `launch != ""` → 被打飞 1.6 秒；否则 `S.STUN` 持续 `info.stun`（缺省 0.4）；**头目只在重击时硬直 0.35 秒** |

真人这边还有几道闸（`receive_attack`）：
- 对面在护体且正面：远程（`ranged`）+ 轻击 + 不破防 + 灵力够 → `_swat` **单手拨开，不掉血**（4166-4168）；近身的被挡下（4169-4189）；刚按护体的一瞬间 → 瞬身（4163-4165，返回 2）。
- 对面正在出带 `armor` 的招 → 只掉一半血、不硬直（4190-4194）。
- kit 的 `hurt_hook(src, info)` 可以改写 / 吞掉这一下（传承自己的减伤、反制）。
- `remote_player.receive_hit`（726-731）会强制 `ranged = true`、非重击 —— 飞行道具打真人走这条的话只给轻硬直。

**本机拿到的返回值**（`remote_player._send`，695-717，原文要点）：

```gdscript
func _send(info: Dictionary) -> int:
	if mate or not is_alive() or net == null or net.raid == null:
		return -1
	if protected():
		return -1       # 真人对打：他在起身 / 受身 / 脱身后的保护里，打不到
	...
	net.raid.net_deal_hit(self, peer_id, info)
	return 0
```

—— **打真人当场只有 0（发出去了）或 -1（队友 / 保护中）**，挡没挡、闪没闪是对面判的，本机不知道。

### 9.3 现成的「钉住 / 麻痹」先例

- 天羽的钉：`kb 0.3` + `stun PIN_T 1.0`（AI）+ `pstun 0.5`（真人）+ 自己的特效（`TjFx.pin`，联机用 `HeroFx.send(player, FX_PIN, ...)` 让对面也看到）。
- 紫电每刀 `pstun 0.36~0.46`；镇岳 M1 `zy1~zy4` 也带 `pstun`。
- `freeze`：对面会被 `hero_fx.frozen_self(player, sec)`（约 266-287）套一个**冰块**，并发 "air_frozen" —— 画面是冰，雷电不能用。
- `sup`（神识压制）：变慢而不是定住，而且是佛掌的专属表现。

### 9.4 对雷神传承意味着什么

- **麻痹 = `{"heavy": false, "ranged": true（矛是飞行物）, "kb": 0.3~1.0, "stun": 0.9~1.2, "pstun": 0.6~0.9, "dmg": ..., "dir": ...}` + 自己画的雷电缠身特效（联机要同步给对面）**。真人身上上限 1.4 秒且会被连段递减压短；AI 修士可能直接瞬身 / 挡掉；头目基本不吃。
- **「矛插在敌人身上」不能只看 `_hit_one` 的返回值**：
  - AI / 野怪：返回 0 = 中了、1 = 被挡、2 = 被瞬身躲了、-1 = 无效，可以直接用。
  - 真人：返回 0 只代表发出去了。对面护体拨开 / 瞬身的话本机不知道。可用的旁证：对面瞬身会广播保护 → 本机木偶 `protected()` 变真（`remote_player.net_protect`，758-762）；对面有没有在护体，木偶上有没有同步的状态位，我没查（归联机那份地图）。**保守做法：打真人时「插上」先当真，随后一小段时间内发现对面进了保护 / 没有进硬直就撤销；或者让对面那台的 kit 用专门的同步消息回一句「钉上了」。**
- ④ 的踢飞要 `heavy: true` + `launch: "fwd"`（真人 `BLOWN`、AI `_launch`、野怪打飞 1.6 秒），方向放 `dir`。**踢飞是重击，所以别指望在这一下上再带 `pstun`。**
- 真人被打飞后可以受身（按闪），一套里被打飞次数越多越早能受身；⑤ 的矛要么够快、要么接受被受身躲掉（这其实是给对面的出路，符合规则）。
- 打在对面保护上（-1）本机算打空；kit 自己判定的话不会触发内建的 `PVP_WHIFF_T` 惩罚，但矛的状态要按「没中」处理。

---

## 10. 推荐的招式表草稿（五段 M1 + 新蓄力）

> 全是草稿：数值待调、没运行过。前缀 `lz_` 是占位，真前缀 / 号段以脚手架（`new_inherit.py`）生成的为准，id 必须全局唯一。
> 总原则：**全部 `proj` / `show` + `root` + `fx`，判定走 kit 的 `_hit_one`（自带熟练倍率和 `inh`），位移 kit 驱动；kit 自己记「矛在哪 + 打到第几段」，`m1_press()` 返回 true 后自己 `kit_move`。**

### 10.1 kit 里的状态

```
spear：HAND（在手）/ FLYING（飞行中）/ IN_FOE（插在某个敌人身上，记敌人 + 到期时间）/ IN_GROUND（插在地上，记位置 + 到期时间）
stage：IN_FOE 时打到第几段（2 冲 → 3 连 → 4 踢 → 5 射）
```

`m1_chain()`（兜底 + 让 `_m1_kit` 为真）：`HAND → ["lz_m1a"]`；`IN_GROUND → ["lz_fetch"]`；`IN_FOE → 从当前段打头的剩余几段`；传承没开 / 锁着 → `[]`。

`m1_press()`：`counter_ready()` / `otg_ready()` 这类想留给框架的情况返回 false；其余记下按键时刻返回 true，`_tick` 里在 0.25 秒内按状态尝试 `kit_move`。

### 10.2 招式表（def.moves）

```gdscript
# 数值键（dmg / kb / stun / stop / trauma / push / swords）show / proj 的招用不上，但照现有传承的写法都填上，别缺键。
# ① 后空翻踢矛：矛在判定那一下离脚。hit 留到 0.24 以上，给「按住转蓄力」留判断时间。
"lz_m1a": {"name": "雷矛·翻踢", "seq": "lz_m1a", "limb": "rf", "tier": 1, "hit": 0.26, "chain": 99.0, "cancel": 0.36, "end": 0.58, "next": "",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"proj": "spear", "root": true, "fx": "m1a"},

# 没命中：冲到矛边拔起来，自动接回 ①（kit 驱动位移到 IN_GROUND 的位置）
"lz_fetch": {"name": "雷矛·回收", "seq": "lz_fetch", "limb": "rh", "tier": 1, "hit": 0.22, "chain": 0.26, "cancel": 99.0, "end": 0.40, "next": "lz_m1a",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"show": true, "root": true, "auto": true, "fx": "fetch"},

# ② 蓄力暴冲：0.16 秒蓄势，之后冲到敌人身前。二选一：
#    字段版 —— 不写 root，写 "dash_at": 0.16, "lunge": true（内建保证 hit 时刻到位，上限 150 米 / 秒）
#    kit 版  —— 写 root，kit 按位置驱动 + 判定时刻补齐（玄铁 _e_catch_up 的写法）
"lz_m1b": {"name": "雷矛·瞬袭", "seq": "lz_m1b", "limb": "rh", "tier": 1, "hit": 0.42, "chain": 0.46, "cancel": 99.0, "end": 0.62, "next": "lz_m1c1",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"show": true, "armor": true, "dash_at": 0.16, "lunge": true, "fx": "m1b"},

# ③ 拔矛连击：c1 拔矛，c2~cN 连斩，全自动；每下 kit 判定带 pstun 0.36~0.5、小顿帧
"lz_m1c1": {"name": "雷矛·拔", "seq": "lz_m1c1", "limb": "rh", "tier": 1, "hit": 0.10, "chain": 0.16, "cancel": 99.0, "end": 0.36, "next": "lz_m1c2",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"show": true, "root": true, "auto": true, "fx": "m1c"},
# "lz_m1c2" ~ "lz_m1c4"：同上，hit 0.07~0.09，chain 0.13~0.16，最后一下 next ""（等玩家按第 4 下）或 next "lz_m1d"（全自动）

# ④ 踢飞 + 后撤：方向 kit 读 stick_dir(true)，判定后 kit 写 air.drive_vel 后撤
"lz_m1d": {"name": "雷矛·蹬离", "seq": "lz_m1d", "limb": "rf", "tier": 1, "hit": 0.12, "chain": 0.30, "cancel": 99.0, "end": 0.50, "next": "lz_m1e",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"show": true, "root": true, "fx": "m1d"},
	# 注意：表里不写 "launch"（写了的话判定后再按 = 英雄的追击 / 被拒绝，见 _consume:1087）；击飞放在 kit 的命中包里

# ⑤ 子弹时间 + 拉远 + 速凝一矛射出
"lz_m1e": {"name": "雷矛·天罚", "seq": "lz_m1e", "limb": "rh", "tier": 1, "hit": 0.30, "chain": 99.0, "cancel": 0.40, "end": 0.62, "next": "",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"proj": "spear_fin", "root": true, "fx": "m1e"},

# 蓄力：按住凝矛，松手 kit 把 air._t 拨到 hit；蓄满（hit 时刻）自动放
"lz_chg": {"name": "雷霆之矛", "seq": "lz_chg", "limb": "rh", "tier": 1, "hit": 1.60, "chain": 99.0, "cancel": 0.10, "end": 2.00, "next": "",
	"dmg": 0.0, "kb": 0.0, "stun": 0.0, "gd": 0.0, "stop": 0.0, "trauma": 0.0, "push": 0.0, "swords": 0,
	"proj": "spear_chg", "root": true, "armor": true, "fx": "chg"},
```

### 10.3 kit 这边每段做什么

| 段 | 触发 | kit 做的事 | 用到的现成接口 |
|---|---|---|---|
| ① | `spear == HAND` 时按攻 → `kit_move("lz_m1a", air.target, false, true)` | `_layer_proj("spear", ...)`：放一柄 kit 自己逐帧推进的矛（天羽 `_shoot` / `_tick_darts` 的写法），目标 = 锁定的敌人，没有就沿准星；命中 → `_hit_one(e, {dmg, dir, kb 0.5, stun 1.0, pstun 0.8, heavy false, ranged true})`，结果算「中」则 `spear = IN_FOE`、挂雷电缠身特效；没中 → 落点 `floor_y` 后 `spear = IN_GROUND`，桩子留在地上 | `on_proj → _layer_proj`、`aim_point()`（抄天羽）、`_hit_one`、`HeroFx.send` |
| 捡矛 | `IN_GROUND` 时按攻（或 ① 落空后自动，待定）→ `kit_move("lz_fetch", null, false, false)` | 按位置冲到矛边（查墙），`hit` 时刻 `spear = HAND`，`auto` 接回 ① | `safe_spot`、`player.solid_hit`、`cam.warp_follow` |
| ② | `IN_FOE` 时按攻 → `kit_move("lz_m1b", 那个敌人, true, false)` | 起手：越肩镜头（`cam_req()` 返回 side / dist / fov / lag）、蓄势特效；`dash_at` 起：冲刺拖尾、`cam.fov_punch` / `kick_rush`、空间扭曲；`hit`：到位、小顿帧 | `opener = true`（真人远处起手规则）、`_layer_fx("m1b", "start" / "hit")` |
| ③ | ② 判定后自动（`next` + 后续 `auto`）或再按一下 | 每下 `_hit_one(e, {heavy false, pstun 0.4, stun 0.5, kb 小})` + 自己的顿帧 / 震动；c1 把矛拔出来（`spear = HAND`，撤掉缠身特效） | `Combat.hitstop`、`player.cam.add_trauma / push_in` |
| ④ | 按攻（或自动） | `hit`：`d = stick_dir(true)`，没推就 `aim_dir(e)`；`_hit_one(e, {heavy true, launch "fwd", kb 24~30, dir = Moves.knock_dir("fwd", d)})`；之后 0.2 秒 `air.drive_vel = -d * v` 后撤（查墙） | `stick_dir`、`knock_dir`、写 `drive_vel` |
| ⑤ | 按攻（或自动） | 起手：`Combat.slowmo(...)`（PvP 压短 / 换成只拉镜头，待定）、`cam_req()` 的 `dist` 拉远；`_layer_proj("spear_fin")`：朝被踢飞的敌人放一矛（带预判）；命中重击 + 毁地形 | `Combat.slowmo`、`cam_req`、`blast` / `trench` |
| 蓄力 | `HAND` 且按住超过门槛 → `kit_move("lz_chg", null, false, false)` | 身前凝矛（按 `air._t / 1.6` 推进），松手 `air._t = hit`；`_layer_proj("spear_chg")`：沿准星放，沿路撕裂空间特效（苍鸿 `CgFx.air_split` 是先例），落地 `blast` + `trench` + 桩子留在地上（`spear = IN_GROUND`？还是蓄力矛是另一把，待定） | `m1_held()`、`aim_point()`、`blast`、`trench` |

### 10.4 收尾 / 兜底

- 每段的延续逻辑都要先判 `air.state == air.A.ATTACK and air.move_id == <这一段>`，不成立（被打断、被闪现取消、传承结束）就收掉这一段的特效和镜头请求。
- `IN_FOE` 的敌人死了 / 离开 / 进保护 / 到期 → 矛回到手里（或掉在地上，待定）。
- `on_fruit_end()`：清矛、清桩子、清镜头请求、`_gen += 1`（基类已做）。
- 所有 kit 计时用 `Combat.cdt(dt)`，延时回调带 `_gen` + `is_instance_valid`。

---

## 11. 风险 / 坑清单

1. **未知 id 变冲拳**：`_mv` 查不到就用 `l1`，不报错。打错一个字 = 打出一记普通冲拳。
2. **表驱动时英雄招会插进来**：摇杆后拉 + 贴身 = 投技；目标被打飞 = 瞬身追击接英雄 j1；带 `launch` 的招判定后再按被拒绝。（走 B 路线可以绕开。）
3. **按住攻**：表驱动时 root 的第一招会先出一下；连段里按住且 `next != ""` 会转内建蓄力，打断 `auto` 链。
4. **内建蓄力画面关不掉**（境界色 `cast_charge` + 往上的彩带），且蓄力 5 级才解锁。
5. **`kit_move` 判定前会拒绝**：强行换招要先 `air._to_idle()`；被打 / 对拼 / 被擒 / 内建蓄力和重击期间一律拒绝。
6. **帧率**：短窗口突进按速度给会冲不够或冲过头，要按位置记账、判定时刻补齐（玄铁的教训）。
7. **`pstun` 只在轻击里生效**、上限 1.4 秒、连段里递减；`freeze` 会出冰块；`sup` 是佛掌的。
8. **打真人的返回值不可靠**（只有 0 / -1），「插上了」要另想办法确认。
9. **真人护体会把远程轻击单手拨开**（不掉血）；刚按护体的一瞬间会瞬身到你身后。① 的矛想破防要带 `brk`（那就没有反制了，平衡上要掂量）。
10. **AI 修士会瞬身 / 挣脱，头目几乎不吃硬直**：对头目「插矛 → 冲过去连打」的流程要能在对方不硬直的情况下照常进行（矛插上只看命中，不看硬直）。
11. **慢动作是全局 + 本机的**：自己也慢；PvP 里只慢自己。规矩上普通招不加慢动作。
12. **出招中不落地、两招之间会落地**：落地 `_leave()` 清目标和续接；段数状态别放在 `air` 里。
13. **拳劲对拼**：tier 0、无 `armor`、非 `auto` 的招判定前被近身轻击打到会进对拼。
14. **真人对打的自动脱身**：12 下 / 3.2 秒 / 3 次击飞；五段 + 技能串起来很容易撞线，后半段会打在保护上。
15. **`units()` 已含觉醒 ×1.3**（项目记忆里踩过），别再乘一遍。
16. **颜色**：内建特效全是境界色（`_col()` = `Realm.line_color(player.realm)`），和雷电配色无关；走 `show` / `proj` 才能把颜色全收回来。每招起手的境界色残影（`Vfx.body_ghost`）关不掉。
17. **拳脚单体判定的命中包不带 `inh`**（和 framework 第五节说的不一致，没跑过验证）；走 kit 判定不受影响。
18. **并发**：`_tasks/inherit/leishen_zeus/` 下已有别的代理建的 `tools/gpu_run.py`（2026-12-07 09:57），这份地图只写了 `maps/m1_moves.md`。

---

## 12. 没查 / 需要别的地图或负责人确认的

- 姿势时间轴（`rig.play(seq)`）是跟 `air._t` 走还是自己的时钟走 —— 决定「拨 `air._t`」「慢动作里补时间」时姿势会不会跟上。传承姿势包的格式也没看。
- 触屏「攻」按钮的按住是不是原样映射成 `attack` 动作（`m1_held()` 假定是）；`btn_text` / `btn_act` 怎么给五段换字。
- 木偶上对面「正在护体 / 正在硬直」有没有同步的状态可读（决定 PvP 里怎么确认「钉上了」）。
- `enemy_dummy` / `brawl_fighter` / 其他 `combatants` 的 `air_hit` 没逐个看。
- `cg_wave.gd` 的细节（毁地形飞行物的参数）、`Vfx` 各函数的签名、全屏运动模糊有没有现成的。
- 闪现的雷电特效和 2 秒残影联动（`blink_press`、`on_blink`）属于 3C 那份地图，这里只记了位置。
