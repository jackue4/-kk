extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「玄铁奔雷拳」的技能脚本（2026-12-02，灵阶 · 武；设计 _tasks/inherit/xuantie_benleiquan/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 XuantieBenleiquanKit），air_melee._layer_moves = def_xuantie_benleiquan.DEF.moves。
## 核心：雷劲 charge 0~100 —— 跑得越快攒得越多（> 8 米/秒每米 +1，冲锋中每米 +1.5）、英雄 M1 打中 +10、挨打 −10、站着每秒 −4；
##   满 100 = 满雷（第 17 位，远端看得见）：下一个技能换「雷爆」版、放完清零；英雄 M1 的最后一段在满雷时多炸一圈雷（耗 50）。
##   E 奔雷拳（收拳 0.2 秒 → 突进 6 米）· Z 雷鸣踏（落地跺 5 米圈，只打贴地的）· Q 奔雷冲锋（3C：按住蓄、松手冲，drive_move 坦克式慢转向、
##   撞人顶着走、撞墙 / 冲完重砸）· R 天雷贯顶（蹬起 8 米、砸向起跳时锁死的落点）
##   觉醒：雷神三连（E 三下）· 万雷踏（三道雷环）· 雷霆战车（3 秒、撞完自动拐向下一个）· 九霄雷殛（终结，放完 finish_all）
## 招式表里全是 "show"（root）：判定在 _layer_fx 的 hit 那一下 / _tick 里按时间表走；E / R / 终结的位移在 _tick 里写 air.drive_vel。
## 延时的东西一律认 _gen；画面节点只拿 weakref。号段 1090~1119。故意不写 class_name。

const Def := preload("res://scripts/inherit/xuantie_benleiquan/def_xuantie_benleiquan.gd")
const Look := preload("res://scripts/inherit/xuantie_benleiquan/look_xuantie_benleiquan.gd")
const XbFx := preload("res://scripts/inherit/xuantie_benleiquan/xb_fx.gd")
const XbBody := preload("res://scripts/inherit/xuantie_benleiquan/xb_body.gd")
const XbBolt := preload("res://scripts/inherit/xuantie_benleiquan/xb_bolt.gd")
const XbRush := preload("res://scripts/inherit/xuantie_benleiquan/xb_rush.gd")
const QiFx := preload("res://scripts/qi_fx.gd")

# ---------- 联机画面号段（inherit_defs.fx_range：1000 + 30 × 3）----------
const FX0 := 1090
const FX_EAT := FX0 + 0        # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1        # 传承结束：pos 人
const FX_PUNCH := FX0 + 2      # 拳打中 / 打到头：pos 命中点，dir 方向，roll 1 = 雷崩拳 + 1000 × 觉醒
const FX_BOLT_LINE := FX0 + 3  # 雷柱：pos 起点，dir = 方向 × 长度，roll 1000 × 觉醒
const FX_STOMP := FX0 + 4      # 跺地：pos 地面，roll = 半径 + 500 × 雷域 + 1000 × 觉醒
const FX_BRACE := FX0 + 5      # 蹲身蓄力开始：pos 人，dir 冲锋方向，roll 1000 × 觉醒（远端照画蓄力电，收到 FX_RUSH 就停）
const FX_RUSH := FX0 + 6       # 冲出去：pos 人，dir 去向，roll = 秒 × 10 + 500 × 满雷 + 1000 × 觉醒（远端跟着木偶开拖尾）
const FX_RUSH_END := FX0 + 7   # 冲锋停：pos 人，dir 去向，roll 1 = 撞墙
const FX_SLAM := FX0 + 8       # 重砸：pos 砸点，dir 方向，roll = 半径 × 10 + 500 × 雷爆 + 1000 × 觉醒
const FX_R_WARN := FX0 + 9     # R 落点预警：pos 地面，roll = 半径 × 10 + 500 × 满雷 + 1000 × 觉醒（秒数固定 R_LAND）
const FX_SKYBOLT := FX0 + 10   # 天雷：pos 落点，roll 1000 × 觉醒
const FX_AWK := FX0 + 11       # 觉醒开场：pos 人，roll 半径
const FX_FIN_UP := FX0 + 12    # 终结冲天：pos 人（起点），roll 高度
const FX_FIN_DOWN := FX0 + 13  # 终结砸落：pos 落点，roll 半径
const FX_DASH := FX0 + 14      # E 突进的路：pos 起点，dir = 终点 − 起点，roll 1000 × 觉醒
const FX_JUMP := FX0 + 15      # 跳雷：pos 起点，dir = 终点 − 起点，roll 1000 × 觉醒
const FX_ZWARN := FX0 + 16     # Z 抬脚预警：pos 地面，roll = 半径 + 1000 × 觉醒（秒数固定 Z_HIT）
const FX_FIELD := FX0 + 17     # 雷域：pos 地面，roll = 半径 + 1000 × 觉醒（秒数固定 ZF_DUR）
const FX_SCAR := FX0 + 18      # 雷霆冲锋的雷痕：pos 起点，dir = 终点 − 起点，roll 1000 × 觉醒
const FX_RLAND := FX0 + 19     # R 砸落：pos 地面，roll = 半径 × 10 + 500 × 满雷 + 1000 × 觉醒
const FX_ARING := FX0 + 20     # 觉醒 Z 的一道雷环：pos 地面，roll 半径
const FX_FIN_WARN := FX0 + 21  # 终结锁定：pos 落点（地面），roll 半径（雷云 + 预警圈 FIN_WARN 秒）

# ---------- 雷劲 ----------
const CH_MAX := 100.0
const CH_SPD := 8.0            # 跑得比这快才攒
const CH_PER_M := 1.0
const CH_RUSH_PER_M := 1.5     # 冲锋中每米（满程约 +75）
const CH_HIT := 10.0           # 英雄 M1 打中一下
const CH_HURT := 10.0          # 挨打泄掉
const CH_IDLE := 4.0           # 站着每秒散掉
const M1_BOOM_R := 3.0
const M1_BOOM_U := 0.3
const M1_BOOM_COST := 50.0
# ---------- E 奔雷拳 ----------
const E_WIND := 0.2
const E_HIT := 0.34
const E_DASH := 6.0
const E_U := 0.8
const E_W := 1.3
const E_KB := 12.0
const E_BOLT_LEN := 14.0
const E_BOLT_W := 1.6
const E_BOLT_U := 0.25
const E_JUMP_R := 6.0
const E_JUMP_U := 0.25
const AE_WIND := 0.1
const AE_HIT := 0.24
const AE_U := 0.45
const AE_WIN := 0.4            # 每一下收招后这么久里再按 E = 下一下
# ---------- Z 雷鸣踏 ----------
const Z_HIT := 0.32
const Z_R := 5.0
const Z_U := 0.6
const Z_H := 3.2               # 目标的中心离地这么高以内才挨（踏的是地：飞高 2 米以上的躲开）
const ZF_R := 7.0
const ZF_DUR := 2.0
const ZF_GAP := 0.5
const ZF_U := 0.1
const AZ_RINGS := [5.0, 8.0, 11.0]
const AZ_GAP := 0.15
const AZ_BAND := 3.6
const AZ_U := 0.5
# ---------- Q 奔雷冲锋 ----------
const Q_MIN := 0.4
const Q_MAX := 1.2
const Q_SPD0 := 24.0
const Q_SPD1 := 32.0
const Q_DUR0 := 1.0
const Q_DUR1 := 1.6
const Q_TURN := 70.0           # 度 / 秒
const Q_PITCH := 0.35          # 空中冲锋最多带 ±20° 俯仰
const Q_FEET := 0.35           # 贴地冲时脚离地多高
const Q_LO := 2.6              # 离地这么高以内算贴地冲
const Q_PLOW := 1.8            # 冲出去时脚离地这么高以内：沿路犁沟
const Q_HIT_U := 0.35
const Q_SLAM_U := 0.35
const Q_SLAM_FULL_U := 0.5
const Q_SLAM_R := 3.2
const Q_PIN_T := 1.2
const Q_PUSH_GAP := 0.15
const Q_REACH := 2.2           # 拳前这么远以内算撞上
const Q_SIDE := 1.5
const Q_TRENCH_GAP := 4.0
const Q_SCAR_U := 0.15
const AQ_DUR := 3.0
const AQ_TURN := 110.0
const AQ_SPD := 32.0
const AQ_SLAM_U := 0.5
const AQ_SEEK := 15.0
const AQ_RETARGET := 2
const AQ_CAP := 2              # 一个人最多被雷霆战车砸两次
const AQ_REHIT := 0.45         # 同一个人两次重砸至少隔这么久（1v1 时车头回追）
const AQ_STALL := 0.3          # 撞完一顿：这段时间车速一成、不撞人
const Q_SLIP := 2.5            # 顶着的人（远端木偶）落到身后超过这么远 = 甩脱了 → 就地重砸；之内照样往前顶（容联机延迟）
const SLAM_KB := 11.0          # Q 收尾重砸的击退：被砸飞约 4 米（14 m/s² 衰减），E 突进 6 米接得上（双开：18 会飞出 11 米，Q→E→R 串不起来）
# ---------- R 天雷贯顶 ----------
const R_UP := 8.0
const R_RISE := 0.35
const R_LAND := 0.82
const R_SEEK := 16.0
const R_R := 4.5
const R_U := 0.9
const R_SKY_T := 0.68
const R_SKY_U := 0.3
const R_SKY_R := 2.6
const R_H := 4.5               # 落点上方这么高以内才挨
# ---------- 觉醒开场 / 终结 ----------
const AWK_R := 8.0
const AWK_U := 0.3
const FIN_H := 30.0
const FIN_RISE := 0.8
const FIN_LOCK := 0.85
const FIN_WARN := 1.0
const FIN_DIVE := 0.32
const FIN_SEEK := 40.0
const FIN_R := 6.0
const FIN_U := 2.1
const FIN_DONE := 0.5          # 砸落后多久 finish_all

var charge := 0.0
var _full := false
var _clock := 0.0
var _last_pos := Vector3.INF
var _look: Node3D = null
var _hooked := false
# E
var _e := {}                   # {dir, from, aw, full, gen, hit: bool, n}
var _ae_left := 0
var _ae_win := 0.0
var _ae_n := 0                 # 这一拳是觉醒三连的第几下（1..3；平时 E = 0）
var _ae_q := false             # 按了下一下、等上一拳打出去
# Z
var _z := {}                   # {g, aw, full, gen}
var _fields: Array = []        # {g, r, t0, next, n, hit: {id: n}, aw, gen}
var _arings: Array = []        # {g, k, t, hit: {id: n}, gen}
# Q
var _brace := {}               # {t, aw, full, gen}
var _rush := {}                # {t, dur, spd, dir, aw, full, gen, pins: {id: {...}}, done: [], went, tr_at, scar_at, last, node, retarget, slams: {id: n}, turn_v}
var _slam_q := {}              # 等 xb3_slam 那一下判定的重砸：{pos, dir, r, u, full, aw, gen}
# R
var _r := {}                   # {g, from, top, aw, full, gen, bolted, tgt}
var _fin := {}                 # {t, c, g, gen, locked, hit, done, tgt}


func _st_add(k: String, v := 1) -> void:
	stat[k] = int(stat.get(k, 0)) + v


# ---------- 雷劲 ----------

func full() -> bool:
	return _full


func charge_k() -> float:
	return clampf(charge / CH_MAX, 0.0, 1.0)


func set_charge(v: float) -> void:
	charge = clampf(v, 0.0, CH_MAX)
	_sync_full()


func _sync_full() -> void:
	var f := charge >= CH_MAX - 0.01
	if f != _full:
		_full = f
		var b := XbBody.of(player.hero)
		if b != null:
			b.call("set_full", f)
		if f:
			_st_add("full_on")
			Sfx.play("thunder", -12.0, 1.4)
	var b2 := XbBody.of(player.hero)
	if b2 != null:
		b2.call("set_level", charge_k())


## 放了满雷版：雷劲清零
func _spend_full() -> void:
	_st_add("full_used")
	set_charge(0.0)


func _tick_charge(dt: float) -> void:
	var p := player.global_position
	if _last_pos != Vector3.INF and dt > 0.0:
		var d := p.distance_to(_last_pos)
		var spd := d / dt
		if spd > CH_SPD and spd < 90.0:
			charge += d * (CH_RUSH_PER_M if not _rush.is_empty() else CH_PER_M)
		elif spd < 1.5 and not _full and _brace.is_empty() and _rush.is_empty() and player.air.state == player.air.A.IDLE:
			charge -= CH_IDLE * dt      # 满雷不散（拳上缠着雷，用掉或挨打才泄）
	_last_pos = p
	charge = clampf(charge, 0.0, CH_MAX)
	_sync_full()


func _on_event(kind: String, info: Dictionary) -> void:
	if kind != "air_hit" or not _fruit_on():
		return
	if bool(info.get("layer", false)):
		return
	var t: Variant = info.get("t")
	var was_full := _full
	charge = minf(charge + CH_HIT, CH_MAX)
	_st_add("m1_hits")
	# 满雷时英雄连段的最后一段（打飞那一下）多炸一圈雷
	var atk: Array = player.air.ATK
	if was_full and not atk.is_empty() and str(info.get("id", "")) == str(atk[atk.size() - 1]) and t is Node3D and is_instance_valid(t):
		var tc := Proj.aim_of(t as Node3D)
		var aw := _look_aw()
		hit_area(tc, M1_BOOM_R, {"dmg": units(M1_BOOM_U), "kb": 6.0, "stun": 0.4, "pstun": 0.3, "heavy": false, "launch": ""}, [])
		XbFx.spark_burst(tc, M1_BOOM_R, 8, aw, 0.2)
		XbFx.sky_bolt(Vector3(tc.x, floor_y(tc), tc.z) if tc.y - floor_y(tc) < 3.0 else tc, aw, 0.6)
		HeroFx.send(player, FX_SKYBOLT, tc, Vector3.UP, 1000.0 if aw else 0.0)
		charge -= M1_BOOM_COST
		_st_add("m1_boom")
		Sfx.play("thunder", -6.0, 1.1)
	_sync_full()


## 挨打泄劲（照常结算，只扣雷劲）
func hurt_hook(_src: Node3D, _info: Dictionary) -> Dictionary:
	if _fruit_on():
		charge = maxf(charge - CH_HURT, 0.0)
		_st_add("hurt")
		_sync_full()
	return {}


# ---------- 出招 ----------

func press(i: int) -> void:
	# Q 冲锋中再按 Q = 急停重砸；觉醒 E 窗口里再按 E = 下一下（不走冷却）
	if i == 2 and not _rush.is_empty():
		_rush_end(true, false)
		return
	if i == 0 and _ae_left > 0 and _fruit_on() and (_ae_win > 0.0 or player.air.move_id == "xb3_ae"):
		if _ae_next():
			return
	super.press(i)


func release(i: int) -> void:
	if i == 2 and not _brace.is_empty():
		_brace["rel"] = true


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _rush.is_empty() or not _brace.is_empty() or not _fin.is_empty():
		return false
	var air := player.air
	match i:
		0:
			if aw:
				_ae_left = 3
				return _ae_next(true)
			return air.kit_move("xb3_e", air.pick_target(), false, true)
		1:
			return air.kit_move("xb3_az" if aw else "xb3_z", air.pick_target(), false, true)
		2:
			return _brace_begin(aw)
		3:
			if aw:
				return air.kit_move("xb3_ar", _fin_target(), false, false)
			return air.kit_move("xb3_r", air.pick_target(), false, true)
	return false


func attack_locked() -> bool:
	return not _brace.is_empty() or not _rush.is_empty() or not _fin.is_empty()


func blink_locked() -> bool:
	return not _rush.is_empty() or not _fin.is_empty()


func net_bits() -> int:
	return FORM_FLAG if _full else 0


func skill_name(i: int) -> String:
	if _full and not _aw(i):
		match i:
			0:
				return "雷崩拳"
			1:
				return "雷鸣踏·雷域"
			2:
				return "雷霆冲锋"
			3:
				return "九天雷殛"
	return super.skill_name(i)


func touch_text(i: int) -> String:
	if i == 2 and not _rush.is_empty():
		return "停"
	if _full and not _aw(i):
		return ["崩", "域", "霆", "殛"][i]
	return super.touch_text(i)


func btn_text(id: String) -> String:
	if id == "attack" and not _rush.is_empty():
		return "停"
	return ""


## 触屏：E 键外圈画雷劲（touch_controls 的能量弧，纯显示）；满了不画 —— 满雷时四个键的字换成雷爆版（崩 / 域 / 霆 / 殛）
func skill_energy(i: int) -> float:
	if i == 0 and _fruit_on() and not _full:
		return minf(charge_k(), 0.99)
	return -1.0


# ---------- 吃下去 / 散去 / 觉醒 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_st_add("eat")
	_clear_all()
	charge = 0.0
	_full = false
	_last_pos = Vector3.INF
	if not _hooked and player.melee != null:
		player.melee.combat_event.connect(_on_event)
		_hooked = true
	_look = Look.attach_half(player.hero, _look_aw())
	player.air.kit_move("xb3_eat", null, false, false)
	Vfx.cast_charge(player.center(), Color.WHITE.lerp(Def.BASE, 0.5), 0.28)
	Sfx.play("fist_charge", -5.0, 0.8)


func on_fruit_end() -> void:
	super.on_fruit_end()
	var c := player.center()
	var aw := _look_aw()
	_clear_all()
	charge = 0.0
	_full = false
	if _hooked and player.melee != null and player.melee.combat_event.is_connected(_on_event):
		player.melee.combat_event.disconnect(_on_event)
	_hooked = false
	Look.detach_half(player.hero, 0.3)
	_look = null
	XbFx.end_fx(c, aw)
	HeroFx.send(player, FX_END, c, Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("rock_break", -10.0, 1.2)


func _layer_awaken() -> void:
	if not _fruit_on():
		return
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


func _clear_all() -> void:
	_e = {}
	_ae_left = 0
	_ae_win = 0.0
	_ae_n = 0
	_ae_q = false
	_z = {}
	_fields.clear()
	_arings.clear()
	_brace = {}
	if not _rush.is_empty():
		var n := _wr(_rush.get("node"))
		if n != null:
			n.call("stop")
	_rush = {}
	_slam_q = {}
	_r = {}
	_fin = {}


static func _wr(v: Variant) -> Node3D:
	if v is WeakRef:
		var o: Variant = (v as WeakRef).get_ref()
		if o != null and is_instance_valid(o) and o is Node3D:
			return o as Node3D
	return null


func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


func _fwd_flat() -> Vector3:
	return _flat(player.air._fwd(), Vector3.FORWARD)


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _flare(v := 1.0) -> void:
	var b := XbBody.of(player.hero)
	if b != null:
		b.call("flare", v)


func _hand() -> Vector3:
	var b := XbBody.of(player.hero)
	if b != null:
		return b.call("hand_pos", true)
	return player.center() + Vector3.UP * 0.3


func _tgt_alive(t: Variant) -> bool:
	return t is Node3D and is_instance_valid(t) and Proj.alive(t as Node3D)


## 能直接挪位置的目标（木桩 / 野怪）；真人（远端木偶 / AI 陪练）只能靠命中包的击退推
func _draggable(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if e is EnemyDummy:
		return int((e as EnemyDummy).kind) == 0
	if e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return false
	var pv: Variant = e.get("puppet")
	if pv is bool and bool(pv):
		return false
	return true


## 对面这会儿是不是摆着架子挡（空战对手的护体 / 真人的招架架势：远端木偶看它在放的姿势，本机的问它自己）
func _guarding(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	var rg: Variant = e.get("rig")
	if rg is Object and rg != null:
		var ln := str((rg as Object).get("last_name"))
		if ln == "f_guard" or ln.ends_with("_parry"):
			return true
	var air: Variant = e.get("air")
	if air is Node and (air as Node).has_method("parrying"):
		return bool((air as Node).call("parrying"))
	return false


# ---------- 画面标签（招式的 start / hit）----------

func _layer_fx(tag: String, phase: String, _id: String, _data: Dictionary) -> void:
	if phase == "start":
		match tag:
			"e":
				_ae_n = 0
				_e_start(false, false)
			"ae":
				_e_start(true, _ae_n >= 3)
			"z", "az":
				_z_start(tag == "az")
			"r":
				_r_start()
			"ar":
				_fin_start()
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit()
		"awk":
			_awk_hit()
		"e", "ae":
			_e_hit()
		"z":
			_z_hit()
		"az":
			_az_hit()
		"slam":
			_slam_hit()
		"r":
			_r_hit()
		"ar":
			pass


func _eat_hit() -> void:
	var c := player.center()
	var aw := _look_aw()
	XbFx.eat_burst(c, aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)
	player.cam.add_trauma(0.22)
	Sfx.play("thunder", -8.0, 1.3)
	Sfx.play("fist_boom", -8.0, 0.8)


func _awk_hit() -> void:
	var c := player.center()
	set_charge(CH_MAX)
	var n := hit_area(c, AWK_R, {"dmg": units(AWK_U), "kb": 12.0, "stun": 0.5, "pstun": 0.35, "heavy": false, "launch": ""})
	stat["awk_hits"] = n
	XbFx.awk_ring(c, AWK_R)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	player.cam.add_trauma(0.4)
	player.cam.fov_punch(8.0)
	Combat.hitstop(0.06)
	Sfx.play("awaken", -5.0, 0.8)
	Sfx.play("thunder", -4.0, 0.9)


# ---------- E 奔雷拳 / 觉醒 雷神三连 ----------

## 觉醒 E：再出一下（first = 按技能那一下，已过冷却检查）。上一拳还没打出去 = 记着，打出去就接（_tick）
func _ae_next(first := false) -> bool:
	if _ae_left <= 0:
		return false
	var air := player.air
	if not first and air.state == air.A.ATTACK and not bool(air._hit_done):
		_ae_q = true
		return true
	_ae_n = 4 - _ae_left
	var ok := air.kit_move("xb3_ae", air.pick_target(), false, true)
	if not ok:
		_ae_n = 0
		if not first:
			_ae_q = true
			return true
		return false
	_ae_q = false
	if _ae_n == 2:
		air.rig.play("xb3_punch3l")
	_ae_left -= 1
	_ae_win = 0.0
	_st_add("ae_punch")
	return true


func _e_start(aw: bool, third: bool) -> void:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var d := aim_dir(t)
	var full_v := (_full and not aw) or third
	_e = {"dir": d, "from": player.center(), "aw": aw, "full": full_v, "gen": _gen, "hit": false, "n": _ae_n if aw else 0, "t": t}
	XbFx.punch_charge(_hand(), player.center(), _look_aw())
	_flare(1.0)
	Sfx.play("fist_charge", -7.0, 0.9 if not aw else 1.1)


func _e_drive() -> void:
	if _e.is_empty() or int(_e["gen"]) != _gen:
		return
	var air := player.air
	if air.state != air.A.ATTACK or (air.move_id != "xb3_e" and air.move_id != "xb3_ae"):
		_e = {} if bool(_e.get("hit", false)) else _e
		return
	var aw := bool(_e["aw"])
	var wind := AE_WIND if aw else E_WIND
	var hit_t := AE_HIT if aw else E_HIT
	var t := float(air._t)
	var d: Vector3 = _e["dir"]
	if t < wind:
		air.drive_vel = Vector3.ZERO
		_e["from"] = player.center()
		# 收拳时还能对着目标转（目标在动）
		var tg: Variant = _e.get("t")
		if _tgt_alive(tg):
			d = aim_dir(tg as Node3D)
			_e["dir"] = d
		air.face_yaw = atan2(-d.x, -d.z)
		air.has_face = true
		return
	if t < hit_t:
		var spd := E_DASH / maxf(hit_t - wind, 0.01)
		# 一帧别冲过头：总共只冲 6 米
		var went := player.center().distance_to(_e["from"] as Vector3)
		spd = minf(spd, maxf(E_DASH - went, 0.0) / maxf(player.get_process_delta_time(), 1e-3))
		var tg2: Variant = _e.get("t")
		if _tgt_alive(tg2):
			var gap := Proj.aim_of(tg2 as Node3D).distance_to(player.center()) - Proj.body_r(tg2 as Node3D)
			if gap < 1.3:
				spd = 0.0
		air.drive_vel = d * spd
		return
	air.drive_vel = air.drive_vel.lerp(Vector3.ZERO, 0.35)


## 出拳那一刻把突进补齐 / 拉回到该到的位置（按位置记账，不按帧）：
## 突进窗口只有 0.14 秒，按帧给速度的话 —— 10 帧时窗口里只落一帧（只冲 4 米、拳够不着 8 米外的人，网页探针上 E 不过）；
## 卡一帧后物理补步又会冲过头（紫电实测一次冲 14 米）。该到的位置 = 起冲点 + 方向 × min(6 米, 停在目标前 1.3 米)，路上有墙就停墙前。
func _e_catch_up() -> void:
	var from: Vector3 = _e["from"]
	var d: Vector3 = _e["dir"]
	var plan := E_DASH
	var tg: Variant = _e.get("t")
	if _tgt_alive(tg):
		var tn := tg as Node3D
		plan = minf(plan, maxf(Proj.aim_of(tn).distance_to(from) - Proj.body_r(tn) - 1.3, 0.0))
	var c := player.center()
	var went := (c - from).dot(d)
	if absf(went - plan) < 0.2:
		return
	var to := from + d * plan
	if went < plan:
		# 往前补：路上有实心（新图的格子 / 物理墙）就停在墙前 0.5 米
		var lv: Vector3 = player.solid_hit(c, to, 0.4)
		if lv != Vector3.INF:
			to = lv - d * 0.5
		var w3 := player.get_world_3d()
		if w3 != null:
			var q := PhysicsRayQueryParameters3D.create(c, to + d * 0.4, player.collision_mask)
			q.exclude = [player.get_rid()]
			var hit := w3.direct_space_state.intersect_ray(q)
			var hc: Variant = hit.get("collider")
			if not hit.is_empty() and not (hc is Node and ((hc as Node).is_in_group("combatants") or (hc as Node).is_in_group("remote_players"))):
				to = (hit["position"] as Vector3) - d * 0.5
		if (to - c).dot(d) <= 0.05:
			return
		_st_add("e_catch_up")
	else:
		_st_add("e_pull_back")
	player.global_position += to - c
	stat["e_dash"] = (player.center() - from).dot(d)


func _e_hit() -> void:
	if _e.is_empty() or int(_e["gen"]) != _gen:
		return
	_e["hit"] = true
	_e_catch_up()
	var aw_m := bool(_e["aw"])
	var aw := _look_aw()
	var d: Vector3 = _e["dir"]
	var from: Vector3 = _e["from"]
	var c := player.center()
	var tip := c + d * 1.4
	var full_v := bool(_e["full"])
	var u := AE_U if aw_m else E_U
	# 突进那一路 + 拳前 1.6 米：最近的那个吃拳（其余在线上的也挨，打飞往前）
	var hits: Array = []
	var best: Node3D = null
	var bd := INF
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var q := Geometry3D.get_closest_point_to_segment(ec, from, tip + d * 0.4)
		if q.distance_to(ec) > E_W + Proj.body_r(e):
			continue
		var along := (ec - from).dot(d)
		if along < bd:
			bd = along
			best = e
		hits.append(e)
	for e: Node3D in hits:
		var ec2 := Proj.aim_of(e)
		var info := {"dmg": units(u), "kb": E_KB, "stun": 0.55, "pstun": 0.42, "heavy": true, "launch": "", "dir": (d + Vector3.UP * 0.12).normalized(),
			"contact": ec2 - d * minf(Proj.body_r(e), 0.8)}
		if _hit_one(e, info) >= 0:
			_st_add("e_hits")
	var at := Proj.aim_of(best) - d * minf(Proj.body_r(best), 0.8) if best != null else tip
	XbFx.punch(at, d, full_v, aw)
	XbFx.dash_trail(from, c, aw)
	HeroFx.send(player, FX_PUNCH, at, d, (1.0 if full_v else 0.0) + (1000.0 if aw else 0.0))
	HeroFx.send(player, FX_DASH, from, c - from, 1000.0 if aw else 0.0)
	stat["e_dash"] = from.distance_to(c)
	var cam := player.cam
	cam.fov_punch(6.0 if not full_v else 9.0)
	cam.add_trauma(0.22 if not full_v else 0.35)
	cam.kick_rush(0.5)
	if not hits.is_empty():
		Combat.hitstop(0.06)
		cam.impact(0.18)
	player.air._warp(at, 1.0)
	_flare(1.0)
	Sfx.play("punch_heavy", -2.0, 0.75)
	Sfx.play("fist_boom", -6.0, 0.9)
	if full_v:
		_bolt_line(at, d, aw, hits)
		if not aw_m:
			_spend_full()
	if aw_m:
		_ae_win = AE_WIN + 0.3
		if int(_e.get("n", 0)) >= 3:
			_ae_left = 0
			_ae_q = false


## 雷崩拳的雷柱：拳前 14 米、粗 1.6，线上每人 0.25；打中的人再跳一道雷到 6 米内另一个人（0.25）
func _bolt_line(from: Vector3, d: Vector3, aw: bool, _punched: Array) -> void:
	var on := []
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var along := (ec - from).dot(d)
		if along < -1.0 or along > E_BOLT_LEN + Proj.body_r(e):
			continue
		if ((ec - from) - d * along).length() > E_BOLT_W + Proj.body_r(e):
			continue
		var info := {"dmg": units(E_BOLT_U), "kb": 5.0, "stun": 0.35, "pstun": 0.25, "heavy": false, "launch": "", "ranged": true, "dir": d,
			"contact": ec}
		if _hit_one(e, info) >= 0:
			on.append(e)
			_st_add("bolt_hits")
	XbFx.bolt_line(from, d, E_BOLT_LEN, aw)
	HeroFx.send(player, FX_BOLT_LINE, from, d * E_BOLT_LEN, 1000.0 if aw else 0.0)
	# 跳雷：从线上打中的人跳到 6 米内一个还没挨雷的
	var jumped := false
	for src: Node3D in on:
		if jumped:
			break
		var sc := Proj.aim_of(src)
		var best: Node3D = null
		var bd := E_JUMP_R
		for e2 in Proj.targets(player.get_tree()):
			if on.has(e2) or not Proj.alive(e2):
				continue
			var dd := Proj.aim_of(e2).distance_to(sc) - Proj.body_r(e2)
			if dd < bd:
				bd = dd
				best = e2
		if best != null:
			var bc := Proj.aim_of(best)
			if _hit_one(best, {"dmg": units(E_JUMP_U), "kb": 4.0, "stun": 0.35, "pstun": 0.25, "heavy": false, "launch": "", "ranged": true,
					"dir": (bc - sc).normalized(), "contact": bc}) >= 0:
				_st_add("jump_hits")
			XbBolt.strike(sc, bc, 0.5, 0.3, aw, {"lead": 0.04, "rough": 0.16, "levels": 4, "flick": 2})
			HeroFx.send(player, FX_JUMP, sc, bc - sc, 1000.0 if aw else 0.0)
			jumped = true
	player.cam.add_trauma(0.25)
	Sfx.play("thunder", -3.0, 1.0)


# ---------- Z 雷鸣踏 / 觉醒 万雷踏 ----------

func _z_start(aw_m: bool) -> void:
	var c := player.global_position
	var g := _gpos(c)
	var aw := _look_aw()
	var full_v := _full and not aw_m
	_z = {"g": g, "aw": aw_m, "full": full_v, "gen": _gen, "y0": c.y}
	var r := AZ_RINGS[0] if aw_m else Z_R
	XbFx.stomp_warn(g, r, Z_HIT, aw)
	HeroFx.send(player, FX_ZWARN, g, Vector3.UP, r + (1000.0 if aw else 0.0))
	_flare(0.6)
	Sfx.play("fist_charge", -8.0, 0.6)


## 抬脚那 0.32 秒：人往地面落（离地太高也最多落 13 米，跺的还是脚下的地）
func _z_drive() -> void:
	if _z.is_empty() or int(_z["gen"]) != _gen:
		return
	var air := player.air
	if air.state != air.A.ATTACK or (air.move_id != "xb3_z" and air.move_id != "xb3_az"):
		_z = {}
		return
	var t := float(air._t)
	if t >= Z_HIT:
		air.drive_vel = Vector3.ZERO
		return
	var g := _gpos(player.global_position)
	var want := g.y + Q_FEET
	var rem := maxf(Z_HIT - t, 0.03)
	var vy := clampf((want - player.global_position.y) / rem, -40.0, 4.0)
	air.drive_vel = Vector3(0.0, vy, 0.0)


func _ground_ok(e: Node3D) -> bool:
	var ec := Proj.aim_of(e)
	return ec.y - floor_y(ec) <= Z_H + Proj.body_r(e) * 0.3


func _z_hit() -> void:
	if _z.is_empty() or int(_z["gen"]) != _gen:
		return
	var g := _gpos(player.global_position)
	var aw := _look_aw()
	var full_v := bool(_z["full"])
	var n := 0
	var missed_high := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if _flat_d(ec, g) > Z_R + Proj.body_r(e):
			continue
		if not _ground_ok(e):
			missed_high += 1
			continue
		var o := _flat(ec - g, _fwd_flat())
		var info := {"dmg": units(Z_U), "kb": 5.0, "stun": 0.55, "pstun": 0.5, "heavy": false, "launch": "", "dir": (o + Vector3.UP * 0.5).normalized(), "contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["z_hits"] = n
	stat["z_high"] = missed_high
	XbFx.stomp(g, Z_R, aw)
	HeroFx.send(player, FX_STOMP, g, Vector3.UP, Z_R + (500.0 if full_v else 0.0) + (1000.0 if aw else 0.0))
	blast(g, 1.6, 0.45)
	if full_v:
		_fields.append({"g": g, "r": ZF_R, "t0": _clock, "next": _clock + ZF_GAP, "n": 0, "hit": {}, "gen": _gen})
		XbFx.field(g, ZF_R, ZF_DUR, aw)
		HeroFx.send(player, FX_FIELD, g, Vector3.UP, ZF_R + (1000.0 if aw else 0.0))
		_spend_full()
		_st_add("field")
	var cam := player.cam
	cam.add_trauma(0.35)
	cam.fov_punch(5.0)
	if n > 0:
		Combat.hitstop(0.05)
	_flare(1.0)
	Sfx.play("quake", -3.0, 0.95)
	Sfx.play("thunder", -8.0, 1.2)


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## 雷域：每 0.5 秒圈里贴地的人 0.1（chip：只扣血不打断），一人最多 3 下
func _fields_tick() -> void:
	for i in range(_fields.size() - 1, -1, -1):
		var f: Dictionary = _fields[i]
		if int(f["gen"]) != _gen or _clock - float(f["t0"]) > ZF_DUR + 0.05:
			_fields.remove_at(i)
			continue
		if _clock < float(f["next"]):
			continue
		f["next"] = float(f["next"]) + ZF_GAP
		var g: Vector3 = f["g"]
		var hm: Dictionary = f["hit"]
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if _flat_d(ec, g) > float(f["r"]) + Proj.body_r(e) or not _ground_ok(e):
				continue
			var key := e.get_instance_id()
			if int(hm.get(key, 0)) >= 3:
				continue
			if _hit_one(e, {"dmg": units(ZF_U), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "heavy": false, "launch": "", "chip": true, "ranged": true,
					"dir": Vector3.UP, "contact": ec}) >= 0:
				hm[key] = int(hm.get(key, 0)) + 1
				_st_add("field_ticks")


func _az_hit() -> void:
	if _z.is_empty() or int(_z["gen"]) != _gen:
		return
	var g := _gpos(player.global_position)
	_arings.append({"g": g, "k": 0, "t": _clock, "hit": {}, "gen": _gen})
	_st_add("az")
	XbFx.stomp(g, AZ_RINGS[0], true, true)
	HeroFx.send(player, FX_STOMP, g, Vector3.UP, AZ_RINGS[0] + 1000.0)
	blast(g, 2.0, 0.6)
	player.cam.add_trauma(0.42)
	player.cam.fov_punch(7.0)
	Sfx.play("quake", -2.0, 0.85)
	Sfx.play("thunder", -5.0, 1.0)


## 万雷踏：三道雷环（5 / 8 / 11 米，间隔 0.15 秒），每环打它那一圈（往里 3.6 米宽的带子），一人最多吃两环
func _arings_tick() -> void:
	for i in range(_arings.size() - 1, -1, -1):
		var a: Dictionary = _arings[i]
		if int(a["gen"]) != _gen:
			_arings.remove_at(i)
			continue
		var k := int(a["k"])
		if k >= AZ_RINGS.size():
			_arings.remove_at(i)
			continue
		if _clock < float(a["t"]) + AZ_GAP * float(k):
			continue
		a["k"] = k + 1
		var r := float(AZ_RINGS[k])
		var g: Vector3 = a["g"]
		var hm: Dictionary = a["hit"]
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var fd := _flat_d(ec, g)
			if fd > r + Proj.body_r(e) or fd < r - AZ_BAND - Proj.body_r(e) or not _ground_ok(e):
				continue
			var key := e.get_instance_id()
			if int(hm.get(key, 0)) >= 2:
				continue
			var o := _flat(ec - g, _fwd_flat())
			if _hit_one(e, {"dmg": units(AZ_U), "kb": 8.0, "stun": 0.45, "pstun": 0.4, "heavy": false, "launch": "", "dir": (o + Vector3.UP * 0.4).normalized(), "contact": ec}) >= 0:
				hm[key] = int(hm.get(key, 0)) + 1
				_st_add("az_hits")
				_st_add("az_ring%d" % k)
		if k > 0:
			XbFx.stomp(g, r, true, true)
			HeroFx.send(player, FX_ARING, g, Vector3.UP, r)
			player.cam.add_trauma(0.2)
			Sfx.play("thunder", -9.0, 1.1 + 0.1 * float(k))


# ---------- Q 奔雷冲锋（3C）----------

func bracing() -> bool:
	return not _brace.is_empty()


func rushing() -> bool:
	return not _rush.is_empty()


func rush_info() -> Dictionary:
	return _rush


func _brace_begin(aw: bool) -> bool:
	var air := player.air
	if air.state != air.A.IDLE and not (air.state == air.A.ATTACK and bool(air._hit_done)):
		return false
	if air.state == air.A.ATTACK:
		air._to_idle()
	# 冲锋方向在起蓄那一刻就定了（蓄力那几百毫秒是对手的读招时间：这会儿横闪就闪开了），蓄着的时候只能用摇杆慢慢拧
	var d := _brace_dir()
	_brace = {"t": 0.0, "aw": aw, "full": _full and not aw, "gen": _gen, "rel": false, "fx_t": 0.0, "dir": d}
	air.rig.play("xb3_brace")
	var c := player.center()
	XbFx.brace(c, d, 0.0, _look_aw(), true)
	HeroFx.send(player, FX_BRACE, c, d, 1000.0 if _look_aw() else 0.0)
	_st_add("brace")
	Sfx.play("fist_charge", -6.0, 0.55)
	return true


func _brace_dir() -> Vector3:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var d := aim_dir(t) if t != null else player.air._fwd()
	var fl := _flat(d, _fwd_flat())
	var p := clampf(asin(clampf(d.y, -1.0, 1.0)), -Q_PITCH, Q_PITCH)
	return (fl * cos(p) + Vector3.UP * sin(p)).normalized()


func _brace_tick(dt: float) -> void:
	if _brace.is_empty():
		return
	if int(_brace["gen"]) != _gen or player.dead or player.air.state != player.air.A.IDLE:
		_brace = {}
		return
	_brace["t"] = float(_brace["t"]) + dt
	var t := float(_brace["t"])
	var k := clampf((t - Q_MIN) / (Q_MAX - Q_MIN), 0.0, 1.0)
	var d: Vector3 = _brace["dir"]
	var sd := stick_dir(true)
	if sd.length() > 0.2:
		var fl := _flat(d, _fwd_flat())
		var ang := fl.signed_angle_to(_flat(sd, fl), Vector3.UP)
		var max_a := deg_to_rad(AQ_TURN if bool(_brace["aw"]) else Q_TURN) * dt
		fl = fl.rotated(Vector3.UP, clampf(ang, -max_a, max_a))
		d = (fl * sqrt(maxf(1.0 - d.y * d.y, 0.0)) + Vector3.UP * d.y).normalized()
		_brace["dir"] = d
	player.air.face_yaw = atan2(-d.x, -d.z)
	player.air.has_face = true
	_brace["fx_t"] = float(_brace["fx_t"]) - dt
	if float(_brace["fx_t"]) <= 0.0:
		_brace["fx_t"] = 0.12
		XbFx.brace(player.center(), d, minf(t / Q_MAX, 1.0), _look_aw())
		player.cam.add_trauma(0.03 + 0.04 * k)
	if (bool(_brace["rel"]) and t >= Q_MIN) or t >= Q_MAX:
		_rush_begin(k)


func _rush_begin(k: float) -> void:
	var aw_m := bool(_brace["aw"])
	var full_v := bool(_brace["full"])
	var d: Vector3 = _brace["dir"]
	_brace = {}
	var spd := AQ_SPD if aw_m else lerpf(Q_SPD0, Q_SPD1, k)
	var dur := AQ_DUR if aw_m else lerpf(Q_DUR0, Q_DUR1, k)
	var aw := _look_aw()
	var node := XbRush.make(player, aw, dur + 0.4)
	_rush = {"t": 0.0, "dur": dur, "spd": spd, "dir": d, "aw": aw_m, "full": full_v, "gen": _gen, "pins": {}, "went": 0.0,
		"tr_at": 2.0, "scar_at": 0.0, "last": player.global_position, "node": weakref(node) if node != null else null,
		"retarget": 0, "slams": {}, "turn_v": 0.0, "k": k, "scarred": {}, "scar_from": player.global_position, "tgt": null, "pin_any": false}
	stat["rush_spd"] = spd
	stat["rush_dur"] = dur
	stat["rush_from"] = player.global_position
	stat["rush_turn_max"] = 0.0
	stat["rush_wall"] = 0
	_st_add("rush")
	player.air.rig.play("xb3_rush")
	XbFx.rush_start(player.center(), d, aw)
	HeroFx.send(player, FX_RUSH, player.center(), d, roundf(dur * 10.0) + (500.0 if full_v else 0.0) + (1000.0 if aw else 0.0))
	var cam := player.cam
	cam.fov_punch(8.0)
	cam.add_trauma(0.25)
	cam.kick_rush(0.8)
	Combat.hitstop(0.04)
	_flare(1.0)
	Sfx.play("inh_xuantie_benleiquan_sig", 1.0)
	if full_v:
		_spend_full()


func drive_move(dt: float, _want: Vector3) -> Variant:
	if not _fruit_on():
		return null
	if not _brace.is_empty():
		return Vector3.ZERO
	if _rush.is_empty():
		return null
	var aw_m := bool(_rush["aw"])
	var d: Vector3 = _rush["dir"]
	var spd := float(_rush["spd"]) * clampf(float(_rush["t"]) / 0.1, 0.35, 1.0)
	# 觉醒战车撞完一顿：车速压到一成，让被砸飞的人先飞出去（不然 32 米/秒直接从他身上碾过去，回追不到）
	var stall := float(_rush.get("stall", 0.0))
	if stall > 0.0:
		_rush["stall"] = stall - dt
		spd *= 0.12
	# 转向：每秒最多 70°（觉醒 110°）。摇杆有输入就朝摇杆 × 镜头的方向慢慢拐；觉醒战车撞完人自动拐向下一个
	var want := Vector3.ZERO
	var sd := stick_dir(false)
	if sd.length() > 0.2:
		want = sd.normalized()
	var tw: Variant = _rush.get("tgt")
	if tw is WeakRef and want == Vector3.ZERO:
		var o: Variant = (tw as WeakRef).get_ref()
		if _tgt_alive(o):
			want = (Proj.aim_of(o as Node3D) - player.center()).normalized()
	var turned := 0.0
	if want != Vector3.ZERO:
		var fl := _flat(d, _fwd_flat())
		var fw := _flat(want, fl)
		var ang := fl.signed_angle_to(fw, Vector3.UP)
		var max_a := deg_to_rad(AQ_TURN if aw_m else Q_TURN) * dt
		turned = clampf(ang, -max_a, max_a)
		fl = fl.rotated(Vector3.UP, turned)
		var pitch := asin(clampf(d.y, -1.0, 1.0))
		var wp := clampf(asin(clampf(want.y, -1.0, 1.0)), -Q_PITCH, Q_PITCH)
		pitch = move_toward(pitch, wp, max_a)
		d = (fl * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	_rush["turn_v"] = lerpf(float(_rush["turn_v"]), turned / maxf(dt, 1e-3), 1.0 - exp(-8.0 * dt))
	stat["rush_turn_max"] = maxf(float(stat.get("rush_turn_max", 0.0)), absf(rad_to_deg(turned / maxf(dt, 1e-3))))
	_rush["dir"] = d
	var v := d * spd
	# 贴地冲：跟着地形起伏，保持冲出去那一刻离地的高度（最低 Q_FEET）—— 不往下压：浮在 2 米的人冲出去还在 2 米，撞得到同高的人
	var fy := floor_y(player.global_position)
	var alt := player.global_position.y - fy
	if not _rush.has("alt0"):
		_rush["alt0"] = clampf(alt, Q_FEET, Q_LO)
		stat["rush_alt0"] = float(_rush["alt0"])
	if alt < Q_LO + 0.3 and absf(d.y) < 0.2:
		v = _flat(d, _fwd_flat()) * spd
		v.y = clampf((fy + float(_rush["alt0"]) - player.global_position.y) * 12.0, -30.0, 30.0)
		_rush["lo"] = float(_rush["alt0"]) < 1.2         # 贴得很低：前方地面猛地高起 1.2 米算撞墙
		_rush["plow"] = float(_rush["alt0"]) < Q_PLOW    # 够低才犁沟 / 雷痕贴地（沙海的台阶地上起冲一般离地 1.3~1.7 米：按 1.2 的话一道沟都没有）
	else:
		_rush["lo"] = false
		_rush["plow"] = false
	player.air.face_yaw = atan2(-d.x, -d.z)
	player.air.has_face = true
	return v


## 前面有没有墙：物理射线（拳前 1.4 米 + 这一帧要走的）· 新图的实心格子 · 贴地冲时前方地面猛地高起 1.2 米以上
func _wall_ahead(d: Vector3, step: float) -> Vector3:
	var c := player.center()
	var reach := 1.4 + step
	var lv_hit: Vector3 = player.solid_hit(c, c + d * reach, 0.4)
	if lv_hit != Vector3.INF:
		return lv_hit
	var w3 := player.get_world_3d()
	if w3 != null:
		var q := PhysicsRayQueryParameters3D.create(c, c + d * reach, player.collision_mask)
		q.exclude = [player.get_rid()]
		q.collide_with_areas = false
		var hit := w3.direct_space_state.intersect_ray(q)
		# 人身上的碰撞体不算墙（双开实测：觉醒战车回追被砸飞到半空的人，射线先碰到他的身子 → 当成撞墙收车，只砸了一下）
		var hc: Variant = hit.get("collider")
		if hc is Node and ((hc as Node).is_in_group("combatants") or (hc as Node).is_in_group("remote_players")):
			hit = {}
		if not hit.is_empty():
			var nrm: Vector3 = hit["normal"]
			if absf(nrm.y) < 0.7:
				return hit["position"]
	if bool(_rush.get("lo", false)):
		var ahead := player.global_position + _flat(d) * (1.2 + step)
		if floor_y(ahead) - floor_y(player.global_position) > 1.2:
			return Vector3(ahead.x, player.center().y, ahead.z)
	for i in player.get_slide_collision_count():
		var col := player.get_slide_collision(i)
		var n := col.get_normal()
		if absf(n.y) < 0.6 and n.dot(d) < -0.55 and not (col.get_collider() is Node and (col.get_collider() as Node).is_in_group("combatants")):
			return col.get_position()
	return Vector3.INF


func _rush_tick(dt: float) -> void:
	if _rush.is_empty():
		return
	if int(_rush["gen"]) != _gen or player.dead:
		_rush_end(false, false)
		return
	var air := player.air
	if air.state != air.A.IDLE:
		_rush_end(false, false)      # 被打断（挨打 / 被擒 / 对波）：冲锋直接散，不砸
		return
	if Input.is_action_just_pressed("attack"):
		_rush_end(true, false)       # 攻 = 急停重砸
		return
	_rush["t"] = float(_rush["t"]) + dt
	var aw_m := bool(_rush["aw"])
	var aw := _look_aw()
	var d: Vector3 = _rush["dir"]
	var c := player.center()
	var spd := float(_rush["spd"])
	# 走过的路：沿路犁沟 + 每 4 米一记浅爆（能碎的撞碎）+ 满雷的雷痕
	var last: Vector3 = _rush["last"]
	var stepv := player.global_position - last
	_rush["went"] = float(_rush["went"]) + stepv.length()
	_rush["last"] = player.global_position
	var went := float(_rush["went"])
	if went >= float(_rush["tr_at"]):
		var a0: Vector3 = _rush.get("tr_from", stat.get("rush_from", player.global_position))
		_rush["tr_at"] = went + Q_TRENCH_GAP
		_rush["tr_from"] = player.global_position
		if bool(_rush.get("plow", false)):
			trench(_gpos(a0), _gpos(player.global_position), 1.2, 0.35)
			_st_add("rush_trench")
		blast(player.center() + d * 1.0, 1.0, 0.3, d)
	if bool(_rush["full"]) and went - float(_rush["scar_at"]) >= 4.0:
		var sf: Vector3 = _rush["scar_from"]
		var st := _gpos(player.global_position) if bool(_rush.get("plow", false)) else player.global_position
		XbFx.rush_scar(sf, st, aw)
		HeroFx.send(player, FX_SCAR, sf, st - sf, 1000.0 if aw else 0.0)
		_rush["scar_from"] = st
		_rush["scar_at"] = went
		_scar_hit(sf, st)
	# 镜头：脚步震 + 冲劲
	_rush["shake"] = float(_rush.get("shake", 0.0)) - dt
	if float(_rush["shake"]) <= 0.0:
		_rush["shake"] = 0.25
		player.cam.add_trauma(0.06)
		player.cam.kick_rush(0.3)
	# 撞人：拳前 2.2 米、横 1.5 米、上下 2.2 米（横 / 竖分开量：贴地冲撞浮在半空的人也算撞上）
	var pins: Dictionary = _rush["pins"]
	var dfl := _flat(d, _fwd_flat())
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var key := e.get_instance_id()
		var ec := Proj.aim_of(e)
		var rel := ec - c
		var along := Vector3(rel.x, 0.0, rel.z).dot(dfl)
		var br := Proj.body_r(e)
		if along < -0.6 or along > Q_REACH + br:
			continue
		if (Vector3(rel.x, 0.0, rel.z) - dfl * along).length() > Q_SIDE + br or absf(rel.y - d.y * along) > 2.2 + br:
			continue
		if aw_m:
			if float(_rush.get("stall", 0.0)) > 0.0 or int((_rush["slams"] as Dictionary).get(key, 0)) >= AQ_CAP:
				continue
			if _clock - float((_rush.get("slam_t", {}) as Dictionary).get(key, -9.0)) < AQ_REHIT:
				continue      # 刚砸飞的这个人：先让他飞出去，车头追上再砸第二下
			_aq_slam(e)
			return
		if not pins.has(key):
			_pin_begin(e, d, spd)
			if _rush.is_empty():
				return      # 撞上护体被弹停了
	# 顶着走
	for key2: Variant in pins.keys():
		var pd: Dictionary = pins[key2]
		var e2: Variant = (pd["wr"] as WeakRef).get_ref()
		if e2 == null or not is_instance_valid(e2) or not Proj.alive(e2 as Node3D):
			continue
		var en := e2 as Node3D
		pd["t"] = float(pd["t"]) + dt
		if bool(pd.get("blocked", false)):
			continue
		if float(pd["t"]) >= Q_PIN_T:
			_rush_end(true, false)
			return
		if _draggable(en):
			var to := player.global_position + d * 1.8
			to.y = maxf(to.y, floor_y(to))
			en.global_position = en.global_position.lerp(to, 1.0 - exp(-18.0 * dt))
			stat["pin_moved"] = maxf(float(stat.get("pin_moved", 0.0)), _flat_d(en.global_position, pd["p0"]))
		else:
			pd["next"] = float(pd["next"]) - dt
			var rel2 := Proj.aim_of(en) - c
			if rel2.dot(d) <= -Q_SLIP:
				# 顶着的人落到身后了（联机延迟 / 击退衰减，这一端看到的木偶慢一拍）：就地重砸，别冲过头把他甩在后面
				# 横着闪开了（离冲锋线远）的就松开，不追着砸
				var fl2 := Vector3(rel2.x, 0.0, rel2.z)
				if (fl2 - dfl * fl2.dot(dfl)).length() < Q_SIDE + Proj.body_r(en) + 1.5 and absf(rel2.y) < 3.2:
					_st_add("pin_slip")
					_rush_end(true, false)
					return
				pins.erase(key2)
				continue
			if float(pd["next"]) <= 0.0 and rel2.dot(d) < Q_REACH + 1.5 and rel2.dot(d) > -Q_SLIP:
				pd["next"] = Q_PUSH_GAP
				_hit_one(en, {"dmg": 0.0, "kb": spd, "stun": 0.25, "pstun": 0.2, "heavy": false, "launch": "", "dir": (d + Vector3.UP * 0.05).normalized(),
					"contact": Proj.aim_of(en) - d * 0.6})
				_st_add("pin_push")
	# 撞墙
	var wall := _wall_ahead(d, spd * dt)
	if wall != Vector3.INF:
		stat["rush_wall"] = 1
		_rush_end(true, true, wall)
		return
	if float(_rush["t"]) >= float(_rush["dur"]):
		_rush_end(true, false)


## 第一次撞上：0.35 + 往前顶；护着体的 = 挡下（冲锋被弹停，不砸）
func _pin_begin(e: Node3D, d: Vector3, spd: float) -> void:
	var pins: Dictionary = _rush["pins"]
	var key := e.get_instance_id()
	var guard := _guarding(e)
	pins[key] = {"wr": weakref(e), "t": 0.0, "next": Q_PUSH_GAP, "p0": e.global_position, "blocked": guard}
	_rush["pin_any"] = true
	var ec := Proj.aim_of(e)
	var info := {"dmg": units(Q_HIT_U), "kb": spd * 0.9, "stun": 0.5, "pstun": 0.35, "heavy": true, "launch": "", "dir": (d + Vector3.UP * 0.06).normalized(),
		"contact": ec - d * minf(Proj.body_r(e), 0.8)}
	if _hit_one(e, info) >= 0:
		_st_add("rush_hits")
	XbFx.punch(ec - d * 0.6, d, false, _look_aw())
	HeroFx.send(player, FX_PUNCH, ec - d * 0.6, d, 1000.0 if _look_aw() else 0.0)
	Combat.hitstop(0.05)
	player.cam.impact(0.15)
	player.cam.add_trauma(0.3)
	Sfx.play("punch_heavy", -1.0, 0.6)
	if guard:
		_st_add("rush_blocked")
		_rush_end(false, false, Vector3.INF, true)


## 雷霆冲锋（满雷）的雷痕：碰到的人 0.15（一人一次）
func _scar_hit(a: Vector3, b: Vector3) -> void:
	var done: Dictionary = _rush["scarred"]
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e) or done.has(e.get_instance_id()):
			continue
		var ec := Proj.aim_of(e)
		var q := Geometry3D.get_closest_point_to_segment(ec, a, b)
		if q.distance_to(ec) > 1.4 + Proj.body_r(e):
			continue
		done[e.get_instance_id()] = true
		if _hit_one(e, {"dmg": units(Q_SCAR_U), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "chip": true, "ranged": true, "dir": Vector3.UP, "contact": ec}) >= 0:
			_st_add("scar_hits")


## 觉醒雷霆战车：撞上就重砸 0.5，然后自动拐向 15 米内的下一个（最多两次）
func _aq_slam(e: Node3D) -> void:
	var d: Vector3 = _rush["dir"]
	var key := e.get_instance_id()
	var slams: Dictionary = _rush["slams"]
	slams[key] = int(slams.get(key, 0)) + 1
	if not _rush.has("slam_t"):
		_rush["slam_t"] = {}
	(_rush["slam_t"] as Dictionary)[key] = _clock
	var ec := Proj.aim_of(e)
	# 只有这个人的最后一砸才算「打飞」（launch）：底层给打飞落定的人起身保护，第一砸就写 launch 的话回追的第二砸正好打在保护上（双开 aw_q 只吃一下）
	var last := int(slams[key]) >= AQ_CAP
	var info := {"dmg": units(AQ_SLAM_U), "kb": 16.0, "stun": 0.7, "pstun": 0.55, "heavy": true, "brk": false, "launch": "fwd" if last else "", "dir": (d + Vector3.UP * 0.35).normalized(),
		"contact": ec - d * minf(Proj.body_r(e), 0.8)}
	if _hit_one(e, info) >= 0:
		_st_add("aq_slams")
	var aw := _look_aw()
	XbFx.slam(ec - d * 0.6, d, Q_SLAM_R, true, aw)
	HeroFx.send(player, FX_SLAM, ec - d * 0.6, d, Q_SLAM_R * 10.0 + 500.0 + (1000.0 if aw else 0.0))
	Combat.hitstop(0.07)
	player.cam.impact(0.25)
	player.cam.add_trauma(0.4)
	Sfx.play("fist_boom", -2.0, 0.65)
	Sfx.play("thunder", -6.0, 1.0)
	# 下一个：15 米内先找别人；没别人（1v1）就回头再追这一个（一个人最多两次）
	var nxt: Node3D = null
	var bd := AQ_SEEK
	for e2 in Proj.targets(player.get_tree()):
		if e2 == e or not Proj.alive(e2) or int(slams.get(e2.get_instance_id(), 0)) >= AQ_CAP:
			continue
		var dd := Proj.aim_of(e2).distance_to(player.center())
		if dd < bd:
			bd = dd
			nxt = e2
	if nxt == null and int(slams[key]) < AQ_CAP and Proj.alive(e):
		nxt = e
	if nxt != null and int(_rush["retarget"]) < AQ_RETARGET:
		_rush["retarget"] = int(_rush["retarget"]) + 1
		_rush["tgt"] = weakref(nxt)
		_rush["t"] = minf(float(_rush["t"]), float(_rush["dur"]) - 1.2)
		_rush["stall"] = AQ_STALL
		_st_add("aq_retarget")
		# 撞完一顿、车头直接对准下一个（战车「自动拐过去」：顿的这一下就是拐弯，不再按 110°/秒 慢慢绕）
		var to_n := Proj.aim_of(nxt) - player.center()
		var fl := _flat(to_n, _flat(d))
		var pt := clampf(asin(clampf(to_n.normalized().y, -1.0, 1.0)), -Q_PITCH, Q_PITCH)
		_rush["dir"] = (fl * cos(pt) + Vector3.UP * sin(pt)).normalized()
		_rush.erase("alt0")
	else:
		_rush_end(false, false)


## 冲锋收尾：slam = 出重砸（撞墙 / 冲完 / 顶满 1.2 秒 / 再按 Q / 攻）；bounce = 撞上护体被弹停
func _rush_end(slam: bool, wall: bool, at := Vector3.INF, bounce := false) -> void:
	if _rush.is_empty():
		return
	var d: Vector3 = _rush["dir"]
	var aw_m := bool(_rush["aw"])
	var full_v := bool(_rush["full"])
	var pins_last: Dictionary = _rush.get("pins", {})
	var n := _wr(_rush.get("node"))
	if n != null:
		n.call("stop")
	_rush = {}
	stat["rush_to"] = player.global_position
	stat["rush_dist"] = _flat_d(player.global_position, stat.get("rush_from", player.global_position))
	var c := player.center()
	HeroFx.send(player, FX_RUSH_END, c, d, 1.0 if wall else 0.0)
	player.velocity = d * 3.0 if not bounce else -d * 6.0
	if bounce:
		player.air.rig.play("f_idle")
		XbFx.spark_burst(c + d, 1.6, 5, _look_aw(), 0.14)
		player.cam.add_trauma(0.2)
		_st_add("rush_bounce")
		return
	if not slam or aw_m:
		player.air.rig.play("f_idle")
		_st_add("rush_fade")
		return
	var pos := c + d * 1.2
	if at != Vector3.INF:
		pos = at - d * 0.4
	# 顶着走的人（没挡下的）一定吃这一砸：联机里他被一记记击退推在拳前，这一端看到的木偶可能已经在 3 米外
	var pinned: Array = []
	for pv: Variant in (pins_last as Dictionary).values():
		var pd: Dictionary = pv
		if not bool(pd.get("blocked", false)):
			pinned.append(pd["wr"])
	_slam_q = {"pos": pos, "dir": d, "r": Q_SLAM_R, "u": Q_SLAM_FULL_U if full_v else Q_SLAM_U, "full": full_v, "wall": wall, "gen": _gen, "pinned": pinned}
	_st_add("rush_wall_slam" if wall else "rush_slam")
	if not player.air.kit_move("xb3_slam", null, false, false):
		_slam_hit()


func _slam_hit() -> void:
	if _slam_q.is_empty() or int(_slam_q["gen"]) != _gen:
		_slam_q = {}
		return
	var pos: Vector3 = _slam_q["pos"]
	var d: Vector3 = _slam_q["dir"]
	var r := float(_slam_q["r"])
	var full_v := bool(_slam_q["full"])
	var wall := bool(_slam_q["wall"])
	var u := float(_slam_q["u"])
	var pinned: Array = []
	for wv: Variant in (_slam_q.get("pinned", []) as Array):
		var o: Variant = (wv as WeakRef).get_ref() if wv is WeakRef else null
		if o != null and is_instance_valid(o):
			pinned.append(o)
	_slam_q = {}
	var aw := _look_aw()
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var dd := ec.distance_to(pos)
		if dd > r + Proj.body_r(e) and not (pinned.has(e) and dd < 9.0):
			continue
		# launch 不写 "fwd"：底层把「打飞（launch）落定」当一套连段的收尾、给起身保护 —— 那样 Q→E→R 的 E 永远打在保护上。
		# 重砸只是重击退（照样 BLOWN 翻滚 0.75 秒），落定不给保护；整套的收尾是 R（launch up）。
		var info := {"dmg": units(u), "kb": SLAM_KB, "stun": 0.8, "pstun": 0.55, "heavy": true, "brk": false, "launch": "",
			"dir": (d + Vector3.UP * 0.4).normalized(), "contact": ec - d * minf(Proj.body_r(e), 0.8)}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["slam_hits"] = n
	XbFx.slam(pos, d, r, full_v, aw)
	HeroFx.send(player, FX_SLAM, pos, d, r * 10.0 + (500.0 if full_v else 0.0) + (1000.0 if aw else 0.0))
	blast(pos, 1.5 if not wall else 2.0, 0.8, d)
	var cam := player.cam
	cam.impact(0.3 if wall else 0.22)
	cam.add_trauma(0.45 if wall else 0.32)
	cam.fov_punch(6.0)
	Combat.hitstop(0.09 if wall else 0.06)
	_flare(1.0)
	Sfx.play("fist_boom", -1.0, 0.6)
	Sfx.play("rock_break", -3.0, 0.8)
	if full_v:
		Sfx.play("thunder", -4.0, 0.9)


# ---------- R 天雷贯顶 ----------

func _r_start() -> void:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var c := player.center()
	var at := c + _fwd_flat() * 10.0
	if t != null and Proj.aim_of(t).distance_to(c) <= R_SEEK + Proj.body_r(t):
		at = Proj.aim_of(t)
	var g := _gpos(at)
	var full_v := _full
	var aw := _look_aw()
	_r = {"g": g, "from": player.global_position, "aw": aw, "full": full_v, "gen": _gen, "bolted": false, "top": player.global_position + Vector3.UP * R_UP}
	stat["r_g"] = g
	stat["r_t0"] = _clock
	XbFx.warn_ring(g, R_R, R_LAND, aw)
	HeroFx.send(player, FX_R_WARN, g, Vector3.UP, R_R * 10.0 + (500.0 if full_v else 0.0) + (1000.0 if aw else 0.0))
	QiFx.wave(_gpos(c) + Vector3.UP * 0.2, 3.5, XbFx.pal(aw)["main"], 0.3, false, 0.05)
	Vfx.dust(_gpos(c) + Vector3.UP * 0.2, 8, 6.0, 1.1)
	player.cam.add_trauma(0.2)
	_flare(1.0)
	Sfx.play("elem_bolt_cast", -4.0, 0.85)
	if full_v:
		_spend_full()


func _r_drive() -> void:
	if _r.is_empty() or int(_r["gen"]) != _gen:
		return
	var air := player.air
	if air.state != air.A.ATTACK or air.move_id != "xb3_r":
		_r = {}
		return
	var t := float(air._t)
	var dt := maxf(player.get_process_delta_time(), 1e-3)
	var g: Vector3 = _r["g"]
	var top: Vector3 = _r["top"]
	var want: Vector3
	if t < R_RISE:
		var u := clampf((t + dt) / R_RISE, 0.0, 1.0)
		var from: Vector3 = _r["from"]
		want = from.lerp(top, 1.0 - (1.0 - u) * (1.0 - u))
	elif t < R_LAND:
		var u2 := clampf((t + dt - R_RISE) / (R_LAND - R_RISE), 0.0, 1.0)
		var land := g + Vector3.UP * 0.6
		var mid := top.lerp(land, 0.5) + Vector3.UP * 2.0
		var a := top.lerp(mid, u2)
		var b := mid.lerp(land, u2)
		want = a.lerp(b, u2 * u2)
	else:
		air.drive_vel = Vector3.ZERO
		return
	air.drive_vel = (want - player.global_position) / dt
	var fd := _flat(g - player.global_position, _fwd_flat())
	air.face_yaw = atan2(-fd.x, -fd.z)
	air.has_face = true
	# 满雷：落地前先劈一道天雷到落点
	if bool(_r["full"]) and not bool(_r["bolted"]) and t >= R_SKY_T:
		_r["bolted"] = true
		var aw := bool(_r["aw"])
		XbFx.sky_bolt(g, aw, 1.1)
		HeroFx.send(player, FX_SKYBOLT, g, Vector3.UP, 1000.0 if aw else 0.0)
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if _flat_d(ec, g) > R_SKY_R + Proj.body_r(e) or ec.y - g.y > R_H + 2.0:
				continue
			if _hit_one(e, {"dmg": units(R_SKY_U), "kb": 2.0, "stun": 0.35, "pstun": 0.2, "heavy": false, "launch": "", "ranged": true, "dir": Vector3.UP, "contact": ec}) >= 0:
				_st_add("r_sky_hits")
		player.cam.add_trauma(0.25)
		Sfx.play("thunder", -2.0, 0.9)


func _r_hit() -> void:
	if _r.is_empty() or int(_r["gen"]) != _gen:
		return
	var g: Vector3 = _r["g"]
	var aw := bool(_r["aw"])
	var full_v := bool(_r["full"])
	_r = {}
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if _flat_d(ec, g) > R_R + Proj.body_r(e) or ec.y - g.y > R_H + Proj.body_r(e):
			continue
		var o := _flat(ec - g, _fwd_flat())
		var info := {"dmg": units(R_U), "kb": 14.0, "stun": 0.8, "pstun": 0.6, "heavy": true, "brk": false, "launch": "up", "dir": (o * 0.3 + Vector3.UP).normalized(),
			"contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["r_hits"] = n
	stat["r_hit_t"] = _clock
	XbFx.r_land(g, R_R, full_v, aw)
	HeroFx.send(player, FX_RLAND, g, Vector3.UP, R_R * 10.0 + (500.0 if full_v else 0.0) + (1000.0 if aw else 0.0))
	blast(g, 2.6 if full_v else 2.0, 1.0 if full_v else 0.7)
	var cam := player.cam
	cam.slam(0.6)
	cam.impact(0.28)
	cam.add_trauma(0.5)
	cam.fov_punch(8.0)
	Combat.hitstop(0.08)
	_flare(1.0)
	Sfx.play("fist_boom", 0.0, 0.6)
	Sfx.play("quake", -2.0, 0.8)


# ---------- 觉醒 R 九霄雷殛（终结）----------

func _fin_target() -> Node3D:
	var air := player.air
	var c := player.center()
	if air._alive(air.target) and Proj.aim_of(air.target).distance_to(c) <= FIN_SEEK:
		return air.target
	var best: Node3D = null
	var bd := FIN_SEEK
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var d := Proj.aim_of(e).distance_to(c)
		if d < bd:
			bd = d
			best = e
	return best


func fin_info() -> Dictionary:
	return _fin


func _fin_start() -> void:
	var c := player.global_position
	var top := c + Vector3.UP * FIN_H
	var lv := player.ex_level()
	if lv != null and lv.has_method("y_cap"):
		var cap := float(lv.call("y_cap", c))
		if cap > 0.0 and top.y > cap - 3.0:
			top.y = maxf(c.y + 6.0, cap - 3.0)
	var t := _fin_target()
	_fin = {"t": 0.0, "c": c, "top": top, "g": Vector3.INF, "gen": _gen, "locked": false, "hit": false, "done": false,
		"tgt": weakref(t) if t != null else null, "t_hit": -1.0}
	stat["fin_t0"] = _clock
	stat["fin_top"] = top.y - floor_y(c)
	player.air._iframe = maxf(float(player.air._iframe), FIN_RISE + FIN_LOCK + 0.1)
	XbFx.fin_up(player.center(), top.y - c.y)
	HeroFx.send(player, FX_FIN_UP, player.center(), Vector3.UP, top.y - c.y)
	player.cam.add_trauma(0.35)
	player.cam.fov_punch(10.0)
	Sfx.fin("xuantie_benleiquan", FIN_RISE + FIN_LOCK + FIN_DIVE)
	Sfx.play("thunder", -3.0, 0.8)


func _fin_tick(dt: float) -> void:
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen:
		_fin = {}
		return
	var air := player.air
	_fin["t"] = float(_fin["t"]) + dt
	var t := float(_fin["t"])
	var moving := air.state == air.A.ATTACK and air.move_id == "xb3_ar"
	var c: Vector3 = _fin["c"]
	var top: Vector3 = _fin["top"]
	var pdt := maxf(dt, 1e-3)
	if t < FIN_RISE:
		var u := clampf((t + dt) / FIN_RISE, 0.0, 1.0)
		if moving:
			air.drive_vel = (c.lerp(top, 1.0 - pow(1.0 - u, 3.0)) - player.global_position) / pdt
		return
	if not bool(_fin["locked"]) and t >= FIN_RISE:
		_fin["locked"] = true
		var tn: Node3D = null
		var tw: Variant = _fin.get("tgt")
		if tw is WeakRef:
			var o: Variant = (tw as WeakRef).get_ref()
			if _tgt_alive(o):
				tn = o as Node3D
		var at := c + _fwd_flat() * 14.0
		if tn != null:
			at = Proj.aim_of(tn)
		var g := _gpos(at)
		_fin["g"] = g
		stat["fin_g"] = g
		XbFx.warn_ring(g, FIN_R, FIN_LOCK + FIN_DIVE, true)
		XbFx.storm_cloud(g, minf(top.y - g.y, 24.0) * 0.7, FIN_R * 1.3, FIN_LOCK + FIN_DIVE)
		HeroFx.send(player, FX_FIN_WARN, g, Vector3.UP, FIN_R)
		player.cam.add_trauma(0.2)
		Sfx.play("thunder", -5.0, 0.7)
	var g2: Vector3 = _fin["g"]
	if t < FIN_RISE + FIN_LOCK:
		if moving:
			air.drive_vel = (top - player.global_position) / pdt * 0.5
			var fd := g2 - player.center()
			air.face_yaw = atan2(-fd.x, -fd.z)
			air.has_face = true
		return
	if t < FIN_RISE + FIN_LOCK + FIN_DIVE:
		if moving:
			var rem := maxf(FIN_RISE + FIN_LOCK + FIN_DIVE - t, pdt)
			air.drive_vel = (g2 + Vector3.UP * 0.8 - player.global_position) / rem
			if not bool(_fin.get("dove", false)):
				_fin["dove"] = true
				air.rig.play("xb3_dive")
				var nd := XbRush.make(player, true, FIN_DIVE + 0.2)
				if nd != null:
					_fin["trail"] = weakref(nd)
		return
	if not bool(_fin["hit"]):
		_fin["hit"] = true
		_fin["t_hit"] = t
		if moving:
			air.drive_vel = Vector3.ZERO
		_fin_land(g2)
		return
	if not bool(_fin["done"]) and t >= float(_fin["t_hit"]) + FIN_DONE:
		_fin["done"] = true
		_st_add("fin_done")
		finish_all()
	if t > float(_fin["t_hit"]) + FIN_DONE + 1.0:
		_fin = {}


func _fin_land(g: Vector3) -> void:
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if _flat_d(ec, g) > FIN_R + Proj.body_r(e) or ec.y - g.y > 8.0:
			continue
		var o := _flat(ec - g, _fwd_flat())
		var info := {"dmg": units(FIN_U), "kb": 22.0, "stun": 1.2, "pstun": 0.9, "heavy": true, "brk": true, "launch": "up", "dir": (o * 0.4 + Vector3.UP).normalized(),
			"contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["fin_hits"] = n
	stat["fin_hit_t"] = _clock
	player.global_position = g + Vector3.UP * 0.8
	player.velocity = Vector3.ZERO
	XbFx.fin_land(g, FIN_R)
	HeroFx.send(player, FX_FIN_DOWN, g, Vector3.UP, FIN_R)
	blast(g, FIN_R, 2.0)
	XbFx.manga(g + Vector3.UP * 1.5, 0.2)
	var cam := player.cam
	cam.slam(1.3)
	cam.fov_punch(14.0)
	cam.add_trauma(0.8)
	cam.impact(0.45)
	Combat.hitstop(0.13)
	Sfx.play("fist_boom", 3.0, 0.5)
	Sfx.play("thunder", 0.0, 0.7)
	Sfx.play("quake", 0.0, 0.6)


# ---------- 3C：镜头 ----------

func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _fin.is_empty():
		var t := float(_fin["t"])
		if t < FIN_RISE:
			return {"dist": 1.5, "height": 2.0, "fov": 8.0, "rate": 3.0}
		if t < FIN_RISE + FIN_LOCK:
			return {"dist": 1.45, "height": 2.5, "pitch": -0.5, "fov": 6.0, "lag": 0.15, "rate": 3.5}
		return {"dist": 1.25, "fov": 14.0, "pitch": -0.25, "rate": 7.0}
	if not _brace.is_empty():
		var k := clampf(float(_brace["t"]) / Q_MAX, 0.0, 1.0)
		return {"dist": 0.93 - 0.05 * k, "height": -0.35, "fov": -4.0 - 2.0 * k, "rate": 7.0}
	if not _rush.is_empty():
		var roll := clampf(-float(_rush["turn_v"]) * 0.05, -0.06, 0.06)
		return {"dist": 0.85, "height": -0.4, "fov": 12.0, "lag": 0.1, "roll": roll, "rate": 6.0}
	if not _r.is_empty():
		return {"dist": 1.15, "height": 1.0, "rate": 4.0}
	return {}


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	_clock += dt
	if not _fruit_on():
		return
	_tick_charge(dt)
	_e_drive()
	_z_drive()
	_r_drive()
	_brace_tick(dt)
	_rush_tick(dt)
	# 收尾重砸排着队、但重砸那一招没放到判定就被掐了（沙海台阶地上撞墙后一落到台面上就切了状态）：当场砸，别吞掉
	if not _slam_q.is_empty() and not (player.air.state == player.air.A.ATTACK and str(player.air.move_id) == "xb3_slam"):
		_st_add("slam_forced")
		_slam_hit()
	_fin_tick(dt)
	_fields_tick()
	_arings_tick()
	if _ae_left > 0:
		var air := player.air
		var busy := air.state == air.A.ATTACK and air.move_id == "xb3_ae"
		if _ae_q and (not busy or bool(air._hit_done)):
			_ae_next()
		elif not busy and not _ae_q:
			_ae_win -= dt
			if _ae_win <= 0.0:
				_ae_left = 0


# ---------- 联机画面（远端只画不判）----------

static func _puppet_at(pos: Vector3, r: float) -> Node3D:
	if Vfx.root == null:
		return null
	var best: Node3D = null
	var bd := r
	for n in Vfx.root.get_tree().get_nodes_in_group("remote_players"):
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var c: Vector3 = (n as Node3D).call("center") if n.has_method("center") else (n as Node3D).global_position
		var d := c.distance_to(pos)
		if d < bd:
			bd = d
			best = n as Node3D
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not XbFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			XbFx.eat_burst(pos, aw)
		FX_END:
			XbFx.end_fx(pos, aw)
		FX_AWK:
			XbFx.awk_ring(pos, clampf(roll, 1.0, 16.0))
		FX_PUNCH:
			XbFx.punch(pos, dir, v >= 0.5, aw)
		FX_DASH:
			XbFx.dash_trail(pos, pos + dir, aw)
		FX_BOLT_LINE:
			var L := dir.length()
			if L > 0.5:
				XbFx.bolt_line(pos, dir / L, L, aw)
		FX_JUMP:
			XbBolt.strike(pos, pos + dir, 0.5, 0.3, aw, {"lead": 0.04, "rough": 0.16, "levels": 4, "flick": 2})
		FX_ZWARN:
			XbFx.stomp_warn(pos, clampf(v, 1.0, 12.0), Z_HIT, aw)
		FX_STOMP:
			var big := v >= 500.0
			XbFx.stomp(pos, clampf(v - (500.0 if big else 0.0), 1.0, 14.0), aw, aw)
		FX_ARING:
			XbFx.stomp(pos, clampf(v, 1.0, 14.0), true, true)
		FX_FIELD:
			XbFx.field(pos, clampf(v, 1.0, 12.0), ZF_DUR, aw)
		FX_BRACE:
			var pp := _puppet_at(pos, 4.0)
			if pp != null:
				XbRush.remember(XbRush.make(pp, aw, Q_MAX + 0.15, true))
			XbFx.brace(pos, dir, 0.0, aw, true)
		FX_RUSH:
			var old := XbRush.nearest(pos, 4.0)
			if old != null and bool(old.get("brace")):
				old.call("stop")
			var secs := fmod(v, 500.0) / 10.0
			var pr := _puppet_at(pos, 4.0)
			XbFx.rush_start(pos, dir, aw)
			if pr != null:
				var rn := XbRush.make(pr, aw, clampf(secs, 0.3, 3.5) + 0.4)
				XbRush.remember(rn)
		FX_RUSH_END:
			var rn2 := XbRush.nearest(pos, 8.0)
			if rn2 != null:
				rn2.call("stop")
		FX_SLAM:
			var full_v := v >= 500.0
			XbFx.slam(pos, dir, clampf((v - (500.0 if full_v else 0.0)) / 10.0, 1.0, 8.0), full_v, aw)
		FX_SCAR:
			XbFx.rush_scar(pos, pos + dir, aw)
		FX_R_WARN:
			var fr := v >= 500.0
			XbFx.warn_ring(pos, clampf((v - (500.0 if fr else 0.0)) / 10.0, 1.0, 10.0), R_LAND, aw)
		FX_SKYBOLT:
			XbFx.sky_bolt(pos, aw, 1.0)
		FX_RLAND:
			var fl := v >= 500.0
			XbFx.r_land(pos, clampf((v - (500.0 if fl else 0.0)) / 10.0, 1.0, 10.0), fl, aw)
		FX_FIN_UP:
			XbFx.fin_up(pos, clampf(roll, 2.0, 40.0))
		FX_FIN_WARN:
			XbFx.warn_ring(pos, clampf(roll, 1.0, 12.0), FIN_LOCK + FIN_DIVE, true)
			XbFx.storm_cloud(pos, 16.0, clampf(roll, 1.0, 12.0) * 1.3, FIN_LOCK + FIN_DIVE)
		FX_FIN_DOWN:
			XbFx.fin_land(pos, clampf(roll, 1.0, 12.0))


## 预热（hero_fx.warm 按号段自动调）：铁拳虚影两套、预警圈、雷带子
static func warm_nodes() -> Array:
	return XbFx.warm_nodes()
