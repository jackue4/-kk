extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「白枭驭风」的技能脚本（2026-12-02，灵阶 · 兽；设计 _tasks/inherit/baixiao_yufeng/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 BaixiaoYufengKit），air_melee._layer_moves = def_baixiao_yufeng.DEF.moves。
## 核心：势 = clamp((我的高度 − 目标高度 − 3) / 12, 0, 1)（中心算）—— Z / R / 觉醒 Z / 终结按出手那一刻的势加伤害；势 ≥ 0.6（R 0.8）的扑 = 砸地。
##   E 风翼（锥形风刃 + 自己蹿高 5 米）· Z 枭袭（比目标高 6 米以上按住 = 锁猎：镜头往下看、绕着猎物盘旋；松手 / 平扑：落点起扑定死、只修正 2 米、
##   0.45 秒到）· Q 升风柱（6 秒：自己进柱螺旋上升，敌人碰到被托上天）· R 枭神扑（落点起手定死、头顶枭眼印、巨枭虚影一起扑下；低势先自动蹿高）
##   觉醒：风暴翼（三扇）· 群枭（三只虚影各扑一个）· 天风柱（大、柱里刮风刃）· 九天枭落（终结，放完 finish_all）
## 3C：drive_move = 锁猎盘旋 / 风柱螺旋 / 扑空收爪；cam_req = 锁猎俯视（pitch）/ 俯冲（fov、roll）/ 螺旋慢跟（lag）。
## 延时的东西一律认 _gen；画面节点只拿 weakref。号段 1060~1089。故意不写 class_name。

const Def := preload("res://scripts/inherit/baixiao_yufeng/def_baixiao_yufeng.gd")
const Look := preload("res://scripts/inherit/baixiao_yufeng/look_baixiao_yufeng.gd")
const ByFx := preload("res://scripts/inherit/baixiao_yufeng/by_fx.gd")
const ByBody := preload("res://scripts/inherit/baixiao_yufeng/by_body.gd")
const ByTrail := preload("res://scripts/inherit/baixiao_yufeng/by_trail.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

# ---------- 联机画面号段（inherit_defs.fx_range：1000 + 30 × 2）----------
const FX0 := 1060
const FX_EAT := FX0 + 0        # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1        # 传承结束：pos 人
const FX_GUST := FX0 + 2       # E 风刃：pos 人，dir 方向，roll 1000 × 觉醒
const FX_DIVE := FX0 + 3       # 俯冲开始：pos 起点，dir = 落点 − 起点，roll = 秒 × 100 + 巨枭翼展 × 1000（0 = 没有）+ 50000 × 觉醒（远端跟木偶拖风痕 / 巨枭）
const FX_SHADOW := FX0 + 4     # 地上的枭影：pos 落点（地面），dir 朝向，roll = 半径 × 10 + 秒 × 1000 + 50000 × 觉醒
const FX_SLAM := FX0 + 5       # 扑到：pos 落点（地面），dir 方向，roll = 半径 × 10 + 500 × 砸地 + 1000 × 觉醒
const FX_COLUMN := FX0 + 6     # 风柱：pos 柱心（地面），dir = (半径, 高, 秒)，roll 1000 × 觉醒
const FX_LIFT := FX0 + 7       # 被托起：pos 那个人，roll 1000 × 觉醒
const FX_EYE := FX0 + 8        # 枭眼印：pos 被盯的人头顶，roll = 秒 × 100 + 1000 × 觉醒（被盯的真人自己看得见）
const FX_AWK := FX0 + 9        # 觉醒开场：pos 人，roll 半径
const FX_FIN_RISE := FX0 + 10  # 终结升空：pos 起点（地面），roll 高度
const FX_FIN_SLAM := FX0 + 11  # 终结砸落：pos 落点，roll 半径
const FX_OWL := FX0 + 12       # 觉醒 Z 一只白枭虚影：pos 起点，dir = 落点 − 起点，roll 秒
const FX_DIVE_END := FX0 + 13  # 俯冲收：pos 人

# ---------- 势 ----------
const SHI_H0 := 3.0
const SHI_H1 := 15.0
const SHI_SEEK := 30.0
# ---------- E 风翼 ----------
const E_HIT := 0.22
const E_RANGE := 10.0
const E_HALF := 35.0           # 锥的半角（度）
const E_U := 0.55
const E_KB := 9.0
const E_RISE := 5.0
const E_RISE_T := 0.3
const AE_TIMES := [0.18, 0.38, 0.58]
const AE_U := 0.45
const AE_RISE := 4.0
# ---------- Z 枭袭 ----------
const Z_SEEK := 22.0
const Z_WIND := 0.1
const Z_HIT := 0.45
const Z_R := 2.2
const Z_FIX := 2.0
const Z_U0 := 0.5
const Z_U1 := 0.35
const Z_SMASH := 0.6
const Z_FREE := 12.0
const HUNT_MIN := 6.0          # 比目标高这么多才进锁猎
const HUNT_MAX := 2.0
const HUNT_ORBIT := 2.0        # 绕猎物盘旋的切向速度（米 / 秒）
const WHIFF_T := 0.5
## 往下砸的击退速度封在 11.5：被打飞（重击）的人往下的速度超过 12 米/秒、又砸到地面，会多吃一下空战底层的「砸地」（air_melee._crash_ground：8 点 ≈ 3.3 单位）——
## 双开实测满势 R 变成 4.8 单位（设计 1.1）。砸地的坑 / 石环 / 裂纹照样画，只是不让底层再算那一下
const SMASH_KB := 11.5
# ---------- Q 升风柱 ----------
const Q_R := 4.0
const Q_H := 16.0
const Q_DUR := 6.0
const Q_FORM := 0.35
const Q_U := 0.15
const Q_AT := 12.0             # 按住 Q 时摇杆往前推 = 放到这么远以内的目标脚下
const SPIRAL_V := 17.5         # 0.8 秒升 14 米
const SPIRAL_R := 1.5
const SPIRAL_W := TAU
const AQ_R := 7.0
const AQ_H := 24.0
const AQ_DUR := 8.0
const AQ_TICK := 0.5
const AQ_U := 0.15
const AQ_CAP := 6
# ---------- R 枭神扑 ----------
const R_SEEK := 26.0
const R_EYE := 0.45
const R_EYE_LOW := 0.95
const R_DIVE := 0.35
const R_LOW := 0.3
const R_RISE := 8.0
const R_R := 4.0
const R_U0 := 0.55
const R_U1 := 0.55
const R_SMASH := 0.8
const R_OWL := 5.0
# ---------- 觉醒 Z 群枭 ----------
const AZ_N := 3
const AZ_FLY := 0.42
const AZ_GAP := 0.12
const AZ_R := 2.2
const AZ_SOLO_U := 0.3
const AZ_OWL := 2.6
# ---------- 觉醒开场 / 终结 ----------
const AWK_R := 8.0
const AWK_U := 0.3
const FIN_H := 30.0
const FIN_RISE := 0.8
const FIN_LOCK := 1.0
const FIN_DIVE := 0.3
const FIN_R := 6.0
const FIN_U := 2.1
const FIN_DONE := 0.5
const FIN_SEEK := 40.0
const FIN_OWL := 12.0

var _clock := 0.0
var _shi := 0.0
var _look: Node3D = null
var _e := {}                   # 风翼：{t0, aw, gusts: n 已放, hit: {id: n}, rise_until, gen}
var _hunt := {}                # 锁猎：{t, tgt: WeakRef, gen, ang}
var _dive := {}                # Z 俯冲：{from, land, tgt, shi, aw, gen, ctrl, trail, fixed}
var _whiff_t := 0.0
var _cols: Array = []          # 风柱：{g, r, h, t0, dur, aw, hit: {}, ticks: {}, node}
var _spiral := {}              # 风柱里螺旋上升：{col: Dictionary, ang, gen}
var _r := {}                   # R：{land(g), from, top, t_eye, rise, shi, aw, gen, tgt, trail, dove}
var _owls: Array = []          # 觉醒 Z 的白枭虚影：{from, land, t0, tgt, u, aw, gen, node, done}
var _fin := {}


func _st_add(k: String, v := 1) -> void:
	stat[k] = int(stat.get(k, 0)) + v


# ---------- 势 ----------

## 势的参照：锁着的 / 交战中的目标，没有就 30 米内最近的；都没有返回 null（按离地算）
func shi_target() -> Node3D:
	var air := player.air
	if air._alive(air.target) and Proj.aim_of(air.target).distance_to(player.center()) <= SHI_SEEK:
		return air.target
	var best: Node3D = null
	var bd := SHI_SEEK
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var d := Proj.aim_of(e).distance_to(player.center())
		if d < bd:
			bd = d
			best = e
	return best


func shi_vs(t: Node3D) -> float:
	var dh := alt() if t == null or not Proj.alive(t) else player.center().y - Proj.aim_of(t).y
	return clampf((dh - SHI_H0) / (SHI_H1 - SHI_H0), 0.0, 1.0)


func shi() -> float:
	return _shi


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _fin.is_empty() or not _hunt.is_empty() or not _dive.is_empty() or _whiff_t > 0.0:
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("by2_ae" if aw else "by2_e", air.pick_target(), false, true)
		1:
			if aw:
				return air.kit_move("by2_az", air.pick_target(), false, true)
			return _z_cast()
		2:
			return _q_cast(aw)
		3:
			if aw:
				return air.kit_move("by2_ar", _fin_target(), false, false)
			return _r_cast()
	return false


func release(i: int) -> void:
	if i == 1 and not _hunt.is_empty():
		_hunt_go()


func attack_locked() -> bool:
	return not _hunt.is_empty() or _whiff_t > 0.0 or not _fin.is_empty()


func blink_locked() -> bool:
	return not _fin.is_empty() or not _dive.is_empty()


func net_bits() -> int:
	var diving := not _dive.is_empty() or bool(_r.get("dove", false)) or bool(_fin.get("dove", false))
	return FORM_FLAG if (not _hunt.is_empty() or diving) else 0


func btn_text(id: String) -> String:
	if id == "attack" and not _hunt.is_empty():
		return "扑"
	return ""


## 触屏：Z 键外圈画势（touch_controls 的能量弧，纯显示）
func skill_energy(i: int) -> float:
	if i == 1 and _fruit_on():
		return minf(_shi, 0.99)
	return -1.0


# ---------- 吃下去 / 散去 / 觉醒 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_st_add("eat")
	_clear_all()
	_look = Look.attach_half(player.hero, _look_aw())
	player.air.kit_move("by2_eat", null, false, false)
	Vfx.cast_charge(player.center(), Color.WHITE.lerp(ByFx.PAL["accent"], 0.4), 0.28)
	Sfx.play("elem_wind_cast", -6.0, 0.88)


func on_fruit_end() -> void:
	super.on_fruit_end()
	var c := player.center()
	var aw := _look_aw()
	_clear_all()
	Look.detach_half(player.hero, 0.3)
	_look = null
	ByFx.end_fx(c, aw)
	HeroFx.send(player, FX_END, c, Vector3.UP, 1000.0 if aw else 0.0)


func _layer_awaken() -> void:
	if _fruit_on():
		Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


func _clear_all() -> void:
	_e = {}
	_hunt = {}
	_stop_trail(_dive)
	_dive = {}
	_whiff_t = 0.0
	for c: Dictionary in _cols:
		var n := _wr(c.get("node"))
		if n != null and n.has_method("fade"):
			n.call("fade", 0.3)
	_cols.clear()
	_spiral = {}
	_stop_trail(_r)
	_r = {}
	for o: Dictionary in _owls:
		ByFx.owl_fade(_wr(o.get("node")), 0.2)
	_owls.clear()
	_stop_trail(_fin)
	_fin = {}
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", false)


func _stop_trail(d: Dictionary) -> void:
	var n := _wr(d.get("trail"))
	if n != null:
		n.call("stop")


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


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _tgt_alive(t: Variant) -> bool:
	return t is Node3D and is_instance_valid(t) and Proj.alive(t as Node3D)


func _wr_tgt(v: Variant) -> Node3D:
	var n := _wr(v)
	return n if n != null and Proj.alive(n) else null


func _flare(v := 1.0) -> void:
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("flare", v)


## 飞行高度上限（新图的洞顶）：往上蹿 / 升空别钻进去
func _cap_y(want: float) -> float:
	var lv := player.ex_level()
	if lv != null and lv.has_method("y_cap"):
		var cap := float(lv.call("y_cap", player.global_position))
		if cap > 0.0:
			return minf(want, cap - 2.5)
	return want


# ---------- 画面标签（招式的 start / hit）----------

func _layer_fx(tag: String, phase: String, _id: String, _data: Dictionary) -> void:
	if phase == "start":
		match tag:
			"e", "ae":
				_e = {"t0": _clock, "aw": tag == "ae", "gusts": 0, "hit": {}, "rise_until": -1.0, "rise_v": 0.0, "gen": _gen}
				QiFx.wave(player.center(), 3.0, ByFx.pal(_look_aw())["main"], 0.22, true, 0.035)
				_flare(0.8)
				Sfx.play("elem_wind_cast", -6.0, 0.91)
			"z":
				_dive_start()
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
			_gust_hit()
		"z":
			_dive_hit()
		"r":
			_r_hit()
		"az":
			_az_hit()


func _eat_hit() -> void:
	var c := player.center()
	var aw := _look_aw()
	ByFx.eat_burst(c, aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)
	player.cam.add_trauma(0.18)
	Sfx.play("elem_wind_cast", -6.0, 0.94)


func _awk_hit() -> void:
	var c := player.center()
	var n := hit_area(c, AWK_R, {"dmg": units(AWK_U), "kb": 14.0, "stun": 0.5, "pstun": 0.35, "heavy": false, "launch": ""})
	stat["awk_hits"] = n
	ByFx.awk_ring(c, AWK_R)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	player.cam.add_trauma(0.35)
	player.cam.fov_punch(8.0)
	Combat.hitstop(0.05)
	Sfx.play("awaken", -5.0, 0.9)
	Sfx.play("elem_wind_cast", -4.0, 0.85)


# ---------- E 风翼 / 觉醒 风暴翼 ----------

func _gust_hit() -> void:
	if _e.is_empty() or int(_e["gen"]) != _gen:
		return
	_gust_once()


## 扇一下：10 米锥（半角 35°）里的人 0.55（觉醒 0.45，三扇各一次）、往外推；自己往上蹿
func _gust_once() -> void:
	var aw_m := bool(_e["aw"])
	var aw := _look_aw()
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var f := aim_dir(t)
	var c := player.center()
	var n := 0
	var cos_h := cos(deg_to_rad(E_HALF))
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - c
		var L := d.length()
		if L > E_RANGE + Proj.body_r(e) or L < 0.01:
			continue
		if d.normalized().dot(f) < cos_h and L > 1.6 + Proj.body_r(e):
			continue
		var info := {"dmg": units(AE_U if aw_m else E_U), "kb": E_KB, "stun": 0.4, "pstun": 0.3, "heavy": false, "launch": "", "ranged": true,
			"dir": (d.normalized() + Vector3.UP * 0.1).normalized(), "contact": ec - d.normalized() * minf(Proj.body_r(e), 0.8)}
		if _hit_one(e, info) >= 0:
			n += 1
	_e["gusts"] = int(_e["gusts"]) + 1
	stat["gust_hits"] = int(stat.get("gust_hits", 0)) + n
	# 自己往上蹿（反推）
	var rise := AE_RISE if aw_m else E_RISE
	var base_y := maxf(player.global_position.y, float(_e.get("rise_top", -INF)))
	var top := _cap_y(base_y + rise)
	_e["rise_until"] = _clock + E_RISE_T
	_e["rise_top"] = top
	stat["gust_y0"] = player.global_position.y if int(_e["gusts"]) == 1 else float(stat.get("gust_y0", player.global_position.y))
	ByFx.gust(c, f, aw, E_RANGE)
	HeroFx.send(player, FX_GUST, c, f, 1000.0 if aw else 0.0)
	var cam := player.cam
	cam.fov_punch(5.0)
	cam.add_trauma(0.15)
	if n > 0:
		Combat.hitstop(0.04)
	_flare(1.0)
	Sfx.play("swing_heavy", -3.0, 0.75 + 0.1 * float(_e["gusts"]))


func _e_tick() -> void:
	if _e.is_empty():
		return
	if int(_e["gen"]) != _gen:
		_e = {}
		return
	var air := player.air
	var mine := air.state == air.A.ATTACK and (air.move_id == "by2_e" or air.move_id == "by2_ae")
	# 觉醒：后两扇按时间表出
	if bool(_e["aw"]) and mine:
		var k := int(_e["gusts"])
		if k >= 1 and k < AE_TIMES.size() and float(air._t) >= float(AE_TIMES[k]):
			_gust_once()
	# 往上蹿：每帧按「到目标高度还差多少 / 还剩多少时间」给速度（招式放完了就交给 drive_move 接着蹿完）
	if mine and float(_e["rise_until"]) > 0.0:
		air.drive_vel = Vector3(0.0, _rise_vy(), 0.0)
	elif not mine and float(_e["rise_until"]) > 0.0 and _clock >= float(_e["rise_until"]) + 0.05:
		stat["gust_rise"] = player.global_position.y - float(stat.get("gust_y0", player.global_position.y))
		_e = {}


func _rise_vy() -> float:
	if _e.is_empty() or float(_e.get("rise_until", -1.0)) <= 0.0:
		return 0.0
	var rem := maxf(float(_e["rise_until"]) - _clock, 0.0)
	var dy := float(_e["rise_top"]) - player.global_position.y
	if dy <= 0.02:
		return 0.0
	return clampf(dy / maxf(rem, maxf(player.get_process_delta_time(), 0.016)), 0.0, 40.0)


# ---------- Z 枭袭（锁猎 / 俯冲）----------

func hunting() -> bool:
	return not _hunt.is_empty()


func diving() -> bool:
	return not _dive.is_empty()


func _z_target() -> Node3D:
	var t: Node3D = player.air.pick_target()
	if t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) <= Z_SEEK + Proj.body_r(t):
		return t
	return null


func _z_cast() -> bool:
	var air := player.air
	if air.state != air.A.IDLE and not (air.state == air.A.ATTACK and bool(air._hit_done)):
		return false
	var t := _z_target()
	if t != null and player.center().y - Proj.aim_of(t).y >= HUNT_MIN:
		# 锁猎：按住 Z 盘旋、镜头往下看；松手 / 2 秒 / 按攻 = 扑
		if air.state == air.A.ATTACK:
			air._to_idle()
		_hunt = {"t": 0.0, "tgt": weakref(t), "gen": _gen}
		air.target = t
		air.rig.play("by2_hover")
		var b := ByBody.of(player.hero)
		if b != null:
			b.call("set_form", true)
		_st_add("hunt")
		Sfx.play("elem_wind_cast", -8.0, 0.85)
		return true
	return air.kit_move("by2_z", t, false, false)


func _hunt_go() -> void:
	if _hunt.is_empty():
		return
	var t := _wr_tgt(_hunt.get("tgt"))
	stat["hunt_t"] = float(_hunt["t"])
	_hunt = {}
	player.air.kit_move("by2_z", t, false, false)


func _hunt_tick(dt: float) -> void:
	if _hunt.is_empty():
		return
	if int(_hunt["gen"]) != _gen or player.dead or player.air.state != player.air.A.IDLE:
		_hunt = {}
		return
	_hunt["t"] = float(_hunt["t"]) + dt
	var t := _wr_tgt(_hunt.get("tgt"))
	if t == null:
		_hunt_go()
		return
	var d := Proj.aim_of(t) - player.center()
	player.air.face_yaw = atan2(-d.x, -d.z)
	player.air.has_face = true
	stat["hunt_pitch"] = float((player.cam.get("req") as Dictionary).get("pitch", 0.0))
	if Input.is_action_just_pressed("attack") or float(_hunt["t"]) >= HUNT_MAX:
		_hunt_go()


func _dive_start() -> void:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var from := player.center()
	var land: Vector3
	if t != null and Proj.aim_of(t).distance_to(from) <= Z_SEEK + 2.0:
		land = Proj.aim_of(t)
	else:
		t = null
		var f := _fwd_flat()
		land = _gpos(from + f * Z_FREE) + Vector3.UP * 1.0
	var aw := _look_aw()
	var s := shi_vs(t)
	var g := _gpos(land)
	_dive = {"from": from, "land": land, "tgt": weakref(t) if t != null else null, "shi": s, "aw": aw, "gen": _gen, "fixed": land,
		"ctrl": from + (land - from) * 0.35 + Vector3.UP * clampf(from.distance_to(land) * 0.15, 1.0, 4.0), "trail": null, "t0": _clock}
	stat["dive_shi"] = s
	stat["dive_t0"] = _clock
	ByFx.shadow(g, Z_R, Z_HIT, (land - from), aw)
	HeroFx.send(player, FX_SHADOW, g, land - from, Z_R * 10.0 + roundf(Z_HIT * 10.0) * 100.0 + (50000.0 if aw else 0.0))
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", true)
	_flare(1.0)
	Sfx.play("inh_baixiao_yufeng_sig", 0.0)       # 枭鸣代替：一声尖锐的风切


func _dive_drive(dt: float) -> void:
	if _dive.is_empty():
		return
	if int(_dive["gen"]) != _gen:
		_stop_trail(_dive)
		_dive = {}
		return
	var air := player.air
	if air.state != air.A.ATTACK or air.move_id != "by2_z":
		_dive_end()
		return
	var t := float(air._t)
	var from: Vector3 = _dive["from"]
	var land: Vector3 = _dive["land"]
	# 落点只修正 2 米：目标这会儿在哪 → 往那儿挪，最多离起扑时定的点 2 米
	var tn := _wr_tgt(_dive.get("tgt"))
	if tn != null:
		var now := Proj.aim_of(tn)
		var fixed: Vector3 = _dive["fixed"]
		land = fixed + (now - fixed).limit_length(Z_FIX)
		_dive["land"] = land
	if t < Z_WIND:
		air.drive_vel = Vector3.ZERO
		var d0 := land - player.center()
		air.face_yaw = atan2(-d0.x, -d0.z)
		air.has_face = true
		return
	if _dive.get("trail") == null:
		var tr := ByTrail.make(player, bool(_dive["aw"]), Z_HIT - Z_WIND + 0.25)
		_dive["trail"] = weakref(tr) if tr != null else null
		HeroFx.send(player, FX_DIVE, player.center(), land - player.center(), roundf((Z_HIT - Z_WIND) * 100.0) + (50000.0 if bool(_dive["aw"]) else 0.0))
		player.cam.fov_punch(6.0)
		player.cam.kick_rush(0.6)
		Sfx.play("elem_wing", -4.0, 0.91)
	if t < Z_HIT:
		var u := clampf((t + dt - Z_WIND) / (Z_HIT - Z_WIND), 0.0, 1.0)
		var ctrl: Vector3 = _dive["ctrl"]
		var a := from.lerp(ctrl, u)
		var b := ctrl.lerp(land, u)
		var want := a.lerp(b, u) - (player.center() - player.global_position)
		air.drive_vel = (want - player.global_position) / maxf(dt, 1e-3)
		var fd := b - a
		if fd.length_squared() > 1e-4:
			air.face_yaw = atan2(-fd.x, -fd.z)
			air.has_face = true
		return
	air.drive_vel = Vector3.ZERO


func _dive_hit() -> void:
	if _dive.is_empty() or int(_dive["gen"]) != _gen:
		return
	var land: Vector3 = _dive["land"]
	var s := float(_dive["shi"])
	var aw := bool(_dive["aw"])
	var smash := s >= Z_SMASH
	var d := land - Vector3(_dive["from"])
	var n := 0
	var c := player.center()
	var prey := _wr_tgt(_dive.get("tgt"))
	var prey_hit := false
	var names: Array = []
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if ec.distance_to(land) > Z_R + Proj.body_r(e) and ec.distance_to(c) > Z_R + Proj.body_r(e):
			continue
		var info := {"dmg": units(Z_U0 + Z_U1 * s), "kb": SMASH_KB if smash else 8.0, "stun": 0.8 if smash else 0.5, "pstun": 0.65 if smash else 0.4,
			"heavy": smash, "launch": "down" if smash else "", "dir": (_flat(d) * 0.4 + Vector3.DOWN).normalized() if smash else (_flat(d) + Vector3.UP * 0.2).normalized(),
			"contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
			names.append(str(e.name))
			if e == prey:
				prey_hit = true
	stat["dive_hit_names"] = ",".join(names)
	stat["dive_hits"] = n
	stat["dive_hit_t"] = _clock
	var g := _gpos(land)
	var low := land.y - g.y < 3.5
	ByFx.pounce(g if low else land - Vector3.UP * 0.8, d, Z_R, smash and low, aw)
	HeroFx.send(player, FX_SLAM, g if low else land - Vector3.UP * 0.8, d, Z_R * 10.0 + (500.0 if smash and low else 0.0) + (1000.0 if aw else 0.0))
	if low:
		blast(g, 1.4 if not smash else 2.2, 0.4 if not smash else 0.8, Vector3.DOWN)
	var cam := player.cam
	cam.add_trauma(0.25 if not smash else 0.45)
	cam.fov_punch(5.0)
	if smash:
		cam.impact(0.22)
	if n > 0:
		Combat.hitstop(0.05 if not smash else 0.08)
		Sfx.play("punch_heavy", -2.0, 0.8)
	# 扑空（锁的那个猎物没扑到；没锁猎物就是谁都没扑到）：扑到地上收爪 0.5 秒
	if (prey != null and not prey_hit) or (prey == null and n == 0):
		_whiff_t = WHIFF_T
		_st_add("dive_whiff")
	Sfx.play("quake", -8.0, 1.2)
	_dive_end()


func _dive_end() -> void:
	if _dive.is_empty():
		return
	_stop_trail(_dive)
	HeroFx.send(player, FX_DIVE_END, player.center(), Vector3.UP, 0.0)
	_dive = {}
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", false)


# ---------- Q 升风柱 / 觉醒 天风柱 ----------

func _q_cast(aw: bool) -> bool:
	var g := _gpos(player.global_position)
	var air := player.air
	var t: Node3D = air.target if _tgt_alive(air.target) else null
	if t != null and stick().y < -0.5 and Proj.aim_of(t).distance_to(player.center()) <= Q_AT:
		g = _gpos(Proj.aim_of(t))
	var r := AQ_R if aw else Q_R
	var h := AQ_H if aw else Q_H
	var dur := AQ_DUR if aw else Q_DUR
	var node := ByFx.column(g, r, h, dur, _look_aw())
	_cols.append({"g": g, "r": r, "h": h, "t0": _clock, "dur": dur, "aw": aw, "hit": {}, "ticks": {}, "next": {}, "node": weakref(node) if node != null else null,
		"gen": _gen, "self_done": false})
	stat["col_g"] = g
	_st_add("column")
	HeroFx.send(player, FX_COLUMN, g, Vector3(r, h, dur), 1000.0 if _look_aw() else 0.0)
	player.cam.add_trauma(0.15)
	Sfx.play("elem_wind_cast", -4.0, 0.85)
	return true


func _cols_tick(dt: float) -> void:
	for i in range(_cols.size() - 1, -1, -1):
		var col: Dictionary = _cols[i]
		var age := _clock - float(col["t0"])
		if int(col["gen"]) != _gen or age > float(col["dur"]):
			_cols.remove_at(i)
			continue
		if age < Q_FORM:
			continue
		var g: Vector3 = col["g"]
		var r := float(col["r"])
		var h := float(col["h"])
		var aw := bool(col["aw"])
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if _flat_d(ec, g) > r + Proj.body_r(e) or ec.y < g.y - 1.0 or ec.y > g.y + h:
				continue
			var key := e.get_instance_id()
			if not aw:
				if (col["hit"] as Dictionary).has(key):
					continue
				(col["hit"] as Dictionary)[key] = true
				var info := {"dmg": units(Q_U), "kb": 14.0, "stun": 0.5, "pstun": 0.35, "heavy": false, "launch": "up", "ranged": true, "dir": Vector3.UP, "contact": ec}
				if _hit_one(e, info) >= 0:
					_st_add("col_lifts")
					ByFx.lift(ec, _look_aw())
					HeroFx.send(player, FX_LIFT, ec, Vector3.UP, 1000.0 if _look_aw() else 0.0)
			else:
				var tk: Dictionary = col["ticks"]
				var nx: Dictionary = col["next"]
				if int(tk.get(key, 0)) >= AQ_CAP or _clock < float(nx.get(key, -1.0)):
					continue
				nx[key] = _clock + AQ_TICK
				var info2 := {"dmg": units(AQ_U), "kb": 3.0, "stun": 0.25, "pstun": 0.15, "heavy": false, "launch": "", "ranged": true, "dir": Vector3.UP, "contact": ec}
				if _hit_one(e, info2) >= 0:
					tk[key] = int(tk.get(key, 0)) + 1
					_st_add("col_ticks")
					if int(tk[key]) % 2 == 1:
						ByFx.lift(ec, true)
		# 自己进柱：螺旋上升（在柱里、柱顶以下 1 米、闲着）
		if _spiral.is_empty() and player.air.state == player.air.A.IDLE and _hunt.is_empty():
			var p := player.global_position
			if _flat_d(p, g) <= r and p.y < g.y + h - 1.5 and p.y >= g.y - 1.0 and not bool(col.get("self_lock", false)):
				_spiral_begin(col)


func _spiral_begin(col: Dictionary) -> void:
	var g: Vector3 = col["g"]
	var p := player.global_position
	var o := Vector3(p.x - g.x, 0.0, p.z - g.z)
	_spiral = {"col": col, "ang": atan2(o.z, o.x) if o.length() > 0.2 else randf() * TAU, "gen": _gen, "t": 0.0, "y0": p.y, "fx": 0.0}
	col["self_lock"] = true
	player.air.rig.play("by2_rise")
	stat["spiral_y0"] = p.y
	stat["spiral_t0"] = _clock
	_st_add("spiral")
	Sfx.play("elem_wind_cast", -6.0, 0.85)


func _spiral_end(out := Vector3.ZERO) -> void:
	if _spiral.is_empty():
		return
	stat["spiral_rise"] = player.global_position.y - float(_spiral["y0"])
	stat["spiral_dt"] = _clock - float(stat.get("spiral_t0", _clock))
	_spiral = {}
	player.velocity = out
	player.air.rig.play("f_idle")


## 螺旋上升 / 锁猎盘旋 / 扑空收爪：接管空战移动
func drive_move(dt: float, want: Vector3) -> Variant:
	if not _fruit_on():
		return null
	if _whiff_t > 0.0:
		return Vector3.ZERO
	if not _e.is_empty() and float(_e.get("rise_until", -1.0)) > 0.0 and _rise_vy() > 0.0:
		return Vector3(want.x * 0.4, _rise_vy(), want.z * 0.4)
	if not _hunt.is_empty():
		var t := _wr_tgt(_hunt.get("tgt"))
		if t == null:
			return Vector3.ZERO
		var tc := Proj.aim_of(t)
		var o := _flat(player.global_position - tc, -_fwd_flat())
		var tan := Vector3(-o.z, 0.0, o.x)
		var v := Vector3(want.x, 0.0, want.z) * 0.5 + tan * HUNT_ORBIT
		return v
	if not _spiral.is_empty():
		var col: Dictionary = _spiral["col"]
		var g: Vector3 = col["g"]
		var top := _cap_y(g.y + float(col["h"]) - 0.5)
		var sd := stick_dir(true)
		var p := player.global_position
		if p.y >= top - 0.3 or float(_spiral["t"]) > 2.5 or player.air.state != player.air.A.IDLE:
			_spiral_end()
			return null
		if sd.length() > 0.6 and float(_spiral["t"]) > 0.2:
			var out := _flat(p - g, sd)
			if out.dot(sd) > 0.2:
				_spiral_end(sd * 10.0)
				return null
		_spiral["t"] = float(_spiral["t"]) + dt
		_spiral["ang"] = float(_spiral["ang"]) + SPIRAL_W * dt
		var a := float(_spiral["ang"])
		var want_p := Vector3(g.x + cos(a) * SPIRAL_R, 0.0, g.z + sin(a) * SPIRAL_R)
		var vh := (Vector3(want_p.x - p.x, 0.0, want_p.z - p.z) / maxf(dt, 1e-3)).limit_length(14.0)
		var tg := Vector3(-sin(a), 0.0, cos(a))
		player.air.face_yaw = atan2(-tg.x, -tg.z)
		player.air.has_face = true
		_spiral["fx"] = float(_spiral["fx"]) - dt
		if float(_spiral["fx"]) <= 0.0:
			_spiral["fx"] = 0.1
			ByFx.spiral_puff(player.center(), a + PI, _look_aw())
		return Vector3(vh.x, minf(SPIRAL_V, (top - p.y) / maxf(dt, 1e-3)), vh.z)
	return null


# ---------- R 枭神扑 ----------

func _r_target() -> Node3D:
	var t: Node3D = player.air.pick_target()
	if t != null and Proj.alive(t) and Proj.aim_of(t).distance_to(player.center()) <= R_SEEK + Proj.body_r(t):
		return t
	return null


func _r_cast() -> bool:
	var t := _r_target()
	var low := shi_vs(t) < R_LOW
	return player.air.kit_move("by2_r2" if low else "by2_r", t, false, false)


func _r_start() -> void:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var c := player.center()
	var land := _gpos(c + _fwd_flat() * 12.0) + Vector3.UP * 1.0
	if t != null and Proj.aim_of(t).distance_to(c) <= R_SEEK + 2.0:
		land = Proj.aim_of(t)
	else:
		t = null
	var low := player.air.move_id == "by2_r2"
	var eye := R_EYE_LOW if low else R_EYE
	var aw := _look_aw()
	var top := Vector3(c.x, _cap_y(player.global_position.y + R_RISE), c.z) if low else player.global_position
	_r = {"land": land, "from": player.global_position, "top": top, "eye": eye, "low": low, "aw": aw, "gen": _gen, "tgt": weakref(t) if t != null else null,
		"trail": null, "dove": false, "shi": shi_vs(t)}
	stat["r_low"] = 1 if low else 0
	stat["r_t0"] = _clock
	stat["r_land"] = land
	var g := _gpos(land)
	ByFx.shadow(g, R_R, eye + R_DIVE, land - c, aw)
	HeroFx.send(player, FX_SHADOW, g, land - c, R_R * 10.0 + roundf((eye + R_DIVE) * 10.0) * 100.0 + (50000.0 if aw else 0.0))
	if t != null:
		var head := Proj.aim_of(t) + Vector3.UP * 1.9
		ByFx.eye_mark(head, eye + R_DIVE, aw, t)
		HeroFx.send(player, FX_EYE, head, Vector3.UP, roundf((eye + R_DIVE) * 100.0) + (1000.0 if aw else 0.0))
	# 巨枭虚影：起手就从身后显出来，跟着人一起扑
	var tr := ByTrail.make(player, aw, eye + R_DIVE + 0.3, R_OWL)
	_r["trail"] = weakref(tr) if tr != null else null
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", true)
	_flare(1.0)
	player.cam.add_trauma(0.15)
	Sfx.play("elem_wind_cast", -5.0, 0.83)


func _r_drive(dt: float) -> void:
	if _r.is_empty() or int(_r["gen"]) != _gen:
		return
	var air := player.air
	if air.state != air.A.ATTACK or (air.move_id != "by2_r" and air.move_id != "by2_r2"):
		_r_end()
		return
	var t := float(air._t)
	var eye := float(_r["eye"])
	var land: Vector3 = _r["land"]
	if t < eye:
		if bool(_r["low"]) and t < 0.5:
			var from: Vector3 = _r["from"]
			var top: Vector3 = _r["top"]
			var u := clampf((t + dt) / 0.5, 0.0, 1.0)
			air.drive_vel = (from.lerp(top, 1.0 - (1.0 - u) * (1.0 - u)) - player.global_position) / maxf(dt, 1e-3)
		else:
			air.drive_vel = Vector3.ZERO
		var d0 := land - player.center()
		air.face_yaw = atan2(-d0.x, -d0.z)
		air.has_face = true
		return
	if not bool(_r["dove"]):
		_r["dove"] = true
		_r["dive_from"] = player.center()
		_r["shi"] = shi_vs(_wr_tgt(_r.get("tgt")))
		stat["r_shi"] = float(_r["shi"])
		HeroFx.send(player, FX_DIVE, player.center(), land - player.center(), roundf(R_DIVE * 100.0) + R_OWL * 1000.0 + (50000.0 if bool(_r["aw"]) else 0.0))
		player.cam.fov_punch(8.0)
		player.cam.kick_rush(0.8)
		Sfx.play("elem_wing", -3.0, 0.86)
	var hit_t := eye + R_DIVE
	if t < hit_t:
		var u2 := clampf((t + dt - eye) / R_DIVE, 0.0, 1.0)
		var df: Vector3 = _r["dive_from"]
		var want := df.lerp(land + Vector3.UP * 0.3, u2 * u2) - (player.center() - player.global_position)
		air.drive_vel = (want - player.global_position) / maxf(dt, 1e-3)
		return
	air.drive_vel = Vector3.ZERO


func _r_hit() -> void:
	if _r.is_empty() or int(_r["gen"]) != _gen:
		return
	var land: Vector3 = _r["land"]
	var aw := bool(_r["aw"])
	var s := float(_r["shi"])
	var smash := s >= R_SMASH
	var g := _gpos(land)
	var d := land - Vector3(_r["from"])
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if _flat_d(ec, land) > R_R + Proj.body_r(e) or absf(ec.y - land.y) > 4.5:
			continue
		var o := _flat(ec - land, _flat(d))
		var info := {"dmg": units(R_U0 + R_U1 * s), "kb": SMASH_KB if smash else 12.0, "stun": 0.9 if smash else 0.6, "pstun": 0.7 if smash else 0.45,
			"heavy": true, "launch": "down" if smash else "up", "dir": (o * 0.3 + (Vector3.DOWN if smash else Vector3.UP)).normalized(), "contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["r_hits"] = n
	stat["r_hit_t"] = _clock
	var low := land.y - g.y < 3.5
	ByFx.pounce(g if low else land - Vector3.UP * 0.8, d, R_R, smash and low, aw)
	HeroFx.send(player, FX_SLAM, g if low else land - Vector3.UP * 0.8, d, R_R * 10.0 + (500.0 if smash and low else 0.0) + (1000.0 if aw else 0.0))
	if low:
		blast(g, 2.6 if smash else 1.8, 0.9 if smash else 0.5, Vector3.DOWN)
	var cam := player.cam
	cam.slam(0.5 if smash else 0.3)
	cam.impact(0.25 if smash else 0.15)
	cam.add_trauma(0.45 if smash else 0.3)
	cam.fov_punch(7.0)
	Combat.hitstop(0.08 if smash else 0.05)
	_flare(1.0)
	Sfx.play("fist_boom", -2.0, 0.75)
	Sfx.play("quake", -4.0, 0.9)
	_r_end()


func _r_end() -> void:
	if _r.is_empty():
		return
	_stop_trail(_r)
	HeroFx.send(player, FX_DIVE_END, player.center(), Vector3.UP, 0.0)
	_r = {}
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", false)


# ---------- 觉醒 Z 群枭 ----------

func _az_hit() -> void:
	var c := player.center()
	var tgs: Array = []
	for e in Proj.targets(player.get_tree()):
		if Proj.alive(e) and Proj.aim_of(e).distance_to(c) <= Z_SEEK + Proj.body_r(e):
			tgs.append(e)
	tgs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Proj.aim_of(a).distance_to(c) < Proj.aim_of(b).distance_to(c))
	var aw := _look_aw()
	var plan: Array = []
	if tgs.size() == 1:
		for k in AZ_N:
			plan.append([tgs[0], k == 0])
	else:
		for k in mini(AZ_N, tgs.size()):
			plan.append([tgs[k], true])
	if plan.is_empty():
		var f := _fwd_flat()
		for k in AZ_N:
			plan.append([null, true])
	var side := _fwd_flat().cross(Vector3.UP).normalized()
	for k in plan.size():
		var t: Variant = plan[k][0]
		var land := _gpos(c + _fwd_flat() * 12.0 + side * float(k - 1) * 4.0) + Vector3.UP * 1.0
		if t != null:
			land = Proj.aim_of(t as Node3D)
		var from := c + side * float(k - 1) * 1.6 + Vector3.UP * 1.4
		var s := shi_vs(t as Node3D if t != null else null)
		var u := Z_U0 + Z_U1 * s if bool(plan[k][1]) else AZ_SOLO_U
		var t0 := _clock + AZ_GAP * float(k)
		_owls.append({"from": from, "land": land, "fixed": land, "t0": t0, "tgt": weakref(t) if t != null else null, "u": u, "s": s, "aw": aw, "gen": _gen,
			"node": null, "done": false, "shown": false})
	_st_add("az_cast")
	player.cam.add_trauma(0.2)
	Sfx.play("elem_wind_cast", -4.0, 1.03)


func _owls_tick() -> void:
	for i in range(_owls.size() - 1, -1, -1):
		var o: Dictionary = _owls[i]
		if int(o["gen"]) != _gen:
			ByFx.owl_fade(_wr(o.get("node")), 0.2)
			_owls.remove_at(i)
			continue
		if _clock < float(o["t0"]):
			continue
		var from: Vector3 = o["from"]
		var land: Vector3 = o["land"]
		var tn := _wr_tgt(o.get("tgt"))
		if tn != null:
			var fixed: Vector3 = o["fixed"]
			land = fixed + (Proj.aim_of(tn) - fixed).limit_length(Z_FIX)
			o["land"] = land
		if not bool(o["shown"]):
			o["shown"] = true
			var nd := ByFx.owl(from, land - from, AZ_OWL, true)
			o["node"] = weakref(nd) if nd != null else null
			var g := _gpos(land)
			ByFx.shadow(g, AZ_R, AZ_FLY, land - from, true)
			HeroFx.send(player, FX_OWL, from, land - from, AZ_FLY)
			HeroFx.send(player, FX_SHADOW, g, land - from, AZ_R * 10.0 + roundf(AZ_FLY * 10.0) * 100.0 + 50000.0)
		var u := clampf((_clock - float(o["t0"])) / AZ_FLY, 0.0, 1.0)
		var ctrl := from + (land - from) * 0.3 + Vector3.UP * 3.0
		var p := from.lerp(ctrl, u).lerp(ctrl.lerp(land, u), u)
		var nd2 := _wr(o.get("node"))
		if nd2 != null:
			var fd := (ctrl.lerp(land, u) - from.lerp(ctrl, u))
			if fd.length_squared() > 1e-4:
				var up := Vector3.UP if absf(fd.normalized().dot(Vector3.UP)) < 0.95 else Vector3.BACK
				nd2.global_transform = Transform3D(Basis.looking_at(fd.normalized(), up).scaled(nd2.global_basis.get_scale()), p)
		if u >= 1.0 and not bool(o["done"]):
			o["done"] = true
			var n := 0
			var s := float(o["s"])
			for e in Proj.targets(player.get_tree()):
				if not Proj.alive(e) or Proj.aim_of(e).distance_to(land) > AZ_R + Proj.body_r(e):
					continue
				var info := {"dmg": units(float(o["u"])), "kb": 8.0, "stun": 0.45, "pstun": 0.35, "heavy": false, "launch": "", "ranged": true,
					"dir": (land - from).normalized(), "contact": Proj.aim_of(e)}
				if _hit_one(e, info) >= 0:
					n += 1
			_st_add("az_hits", n)
			_st_add("az_owls")
			var g2 := _gpos(land)
			var lowp := land.y - g2.y < 3.5
			ByFx.pounce(g2 if lowp else land, land - from, AZ_R, false, true)
			HeroFx.send(player, FX_SLAM, g2 if lowp else land, land - from, AZ_R * 10.0 + 1000.0)
			ByFx.owl_fade(nd2, 0.25)
			player.cam.add_trauma(0.12)
			Sfx.play("punch_heavy", -5.0, 1.0 + 0.05 * float(i))
			_owls.remove_at(i)
			if s < 0.0:
				pass


# ---------- 觉醒 R 九天枭落（终结）----------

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
	var g := _gpos(c)
	var top := Vector3(c.x, _cap_y(g.y + FIN_H), c.z)
	var t := _fin_target()
	_fin = {"t": 0.0, "c": c, "top": top, "g": Vector3.INF, "gen": _gen, "locked": false, "hit": false, "done": false,
		"tgt": weakref(t) if t != null else null, "t_hit": -1.0, "trail": null, "dove": false}
	stat["fin_top"] = top.y - g.y
	player.air._iframe = maxf(float(player.air._iframe), FIN_RISE + FIN_LOCK + 0.1)
	var col := ByFx.column(g, 3.0, top.y - g.y, FIN_RISE + 0.6, true)
	if col != null:
		col.set("spin", 9.0)
	var tr := ByTrail.make(player, true, FIN_RISE + FIN_LOCK + FIN_DIVE + 0.4, FIN_OWL)
	_fin["trail"] = weakref(tr) if tr != null else null
	HeroFx.send(player, FX_FIN_RISE, g, Vector3.UP, top.y - g.y)
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", true)
	player.air.rig.play("by2_rise")
	player.cam.add_trauma(0.3)
	player.cam.fov_punch(10.0)
	Sfx.fin("baixiao_yufeng", FIN_RISE + FIN_LOCK + FIN_DIVE)
	Sfx.play("elem_wind_cast", -3.0, 0.83)


func _fin_tick(dt: float) -> void:
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen:
		_stop_trail(_fin)
		_fin = {}
		return
	var air := player.air
	_fin["t"] = float(_fin["t"]) + dt
	var t := float(_fin["t"])
	var moving := air.state == air.A.ATTACK and air.move_id == "by2_ar"
	var c: Vector3 = _fin["c"]
	var top: Vector3 = _fin["top"]
	var pdt := maxf(dt, 1e-3)
	if t < FIN_RISE:
		if moving:
			var u := clampf((t + dt) / FIN_RISE, 0.0, 1.0)
			air.drive_vel = (c.lerp(top, 1.0 - pow(1.0 - u, 3.0)) - player.global_position) / pdt
			if fmod(t, 0.1) < dt:
				ByFx.spiral_puff(player.center(), t * TAU * 1.5, true)
		return
	if not bool(_fin["locked"]):
		_fin["locked"] = true
		var tn := _wr_tgt(_fin.get("tgt"))
		var at := c + _fwd_flat() * 14.0
		if tn != null:
			at = Proj.aim_of(tn)
		var g := _gpos(at)
		_fin["g"] = g
		stat["fin_g"] = g
		ByFx.shadow(g, FIN_R, FIN_LOCK + FIN_DIVE, g - player.global_position, true)
		HeroFx.send(player, FX_SHADOW, g, g - player.global_position, FIN_R * 10.0 + roundf((FIN_LOCK + FIN_DIVE) * 10.0) * 100.0 + 50000.0)
		if tn != null:
			ByFx.eye_mark(Proj.aim_of(tn) + Vector3.UP * 1.9, FIN_LOCK + FIN_DIVE, true, tn)
			HeroFx.send(player, FX_EYE, Proj.aim_of(tn) + Vector3.UP * 1.9, Vector3.UP, roundf((FIN_LOCK + FIN_DIVE) * 100.0) + 1000.0)
		air.rig.play("by2_hover")
		Sfx.play("elem_wind_cast", -3.0, 0.82)
	var g2: Vector3 = _fin["g"]
	if t < FIN_RISE + FIN_LOCK:
		if moving:
			air.drive_vel = (top - player.global_position) / pdt * 0.5
			var fd := g2 - player.center()
			air.face_yaw = atan2(-fd.x, -fd.z)
			air.has_face = true
		return
	if t < FIN_RISE + FIN_LOCK + FIN_DIVE:
		if not bool(_fin["dove"]):
			_fin["dove"] = true
			air.rig.play("by2_dive")
			HeroFx.send(player, FX_DIVE, player.center(), g2 - player.center(), roundf(FIN_DIVE * 100.0) + FIN_OWL * 1000.0 + 50000.0)
			player.cam.kick_rush(1.0)
			Sfx.play("elem_wing", 0.0, 0.83)
		if moving:
			var rem := maxf(FIN_RISE + FIN_LOCK + FIN_DIVE - t, pdt)
			air.drive_vel = (g2 + Vector3.UP * 0.8 - player.global_position) / rem
		return
	if not bool(_fin["hit"]):
		_fin["hit"] = true
		_fin["t_hit"] = t
		if moving:
			air.drive_vel = Vector3.ZERO
		_fin_slam(g2)
		return
	if not bool(_fin["done"]) and t >= float(_fin["t_hit"]) + FIN_DONE:
		_fin["done"] = true
		_st_add("fin_done")
		finish_all()
	if t > float(_fin["t_hit"]) + FIN_DONE + 1.0:
		_fin = {}


func _fin_slam(g: Vector3) -> void:
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if _flat_d(ec, g) > FIN_R + Proj.body_r(e) or ec.y - g.y > 8.0:
			continue
		var o := _flat(ec - g, _fwd_flat())
		var info := {"dmg": units(FIN_U), "kb": SMASH_KB, "stun": 1.2, "pstun": 0.9, "heavy": true, "brk": true, "launch": "down", "dir": (o * 0.3 + Vector3.DOWN).normalized(),
			"contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["fin_hits"] = n
	stat["fin_hit_t"] = _clock
	_stop_trail(_fin)
	player.global_position = g + Vector3.UP * 0.8
	player.velocity = Vector3.ZERO
	ByFx.fin_slam(g, FIN_R)
	HeroFx.send(player, FX_FIN_SLAM, g, Vector3.UP, FIN_R)
	blast(g, FIN_R, 2.0)
	ByFx.manga(g + Vector3.UP * 1.5, 0.2)
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_form", false)
	var cam := player.cam
	cam.slam(1.3)
	cam.fov_punch(14.0)
	cam.add_trauma(0.8)
	cam.impact(0.45)
	Combat.hitstop(0.13)
	Sfx.play("fist_boom", 3.0, 0.55)
	Sfx.play("quake", 0.0, 0.6)


# ---------- 3C：镜头 ----------

func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _fin.is_empty():
		var t := float(_fin["t"])
		if t < FIN_RISE:
			return {"dist": 1.5, "height": 2.0, "fov": 8.0, "lag": 0.25, "rate": 3.0}
		if t < FIN_RISE + FIN_LOCK:
			return {"dist": 1.4, "height": 2.5, "pitch": -0.55, "fov": 6.0, "lag": 0.15, "rate": 3.5}
		return {"dist": 1.2, "fov": 14.0, "pitch": -0.3, "rate": 7.0}
	if not _hunt.is_empty():
		return {"pitch": -0.55, "height": 2.5, "dist": 1.35, "fov": 6.0, "lag": 0.15, "rate": 4.0}
	if not _dive.is_empty() or bool(_r.get("dove", false)):
		var roll := clampf(-(player.air.face_yaw - float(stat.get("_last_yaw", player.air.face_yaw))) * 2.0, -0.06, 0.06)
		return {"fov": 14.0, "roll": roll, "lag": 0.05, "pitch": -0.15, "rate": 7.0}
	if not _r.is_empty():
		return {"dist": 1.2, "height": 1.2, "pitch": -0.25, "rate": 4.0}
	if not _spiral.is_empty():
		return {"lag": 0.3, "dist": 1.2, "height": 0.6, "rate": 3.0}
	return {}


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	_clock += dt
	if not _fruit_on():
		return
	var st := shi_target()
	_shi = shi_vs(st)
	var b := ByBody.of(player.hero)
	if b != null:
		b.call("set_shi", _shi)
	_whiff_t = maxf(_whiff_t - dt, 0.0)
	_e_tick()
	_hunt_tick(dt)
	_dive_drive(dt)
	_r_drive(dt)
	_fin_tick(dt)
	_cols_tick(dt)
	_owls_tick()
	stat["_last_yaw"] = player.air.face_yaw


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


## 远端的「被盯的人」：本机主角离 pos 近就跟着他（他自己看得见头顶的枭眼）
static func _me_near(pos: Vector3, r: float) -> Node3D:
	if Vfx.root == null:
		return null
	var p := Vfx.root.get_tree().get_first_node_in_group("player") as Node3D
	if p != null and is_instance_valid(p) and p.has_method("center") and (p.call("center") as Vector3).distance_to(pos - Vector3.UP * 1.9) <= r:
		return p
	return null


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not ByFx.ok():
		return
	match kind:
		FX_EAT:
			ByFx.eat_burst(pos, roll >= 1000.0)
		FX_END:
			ByFx.end_fx(pos, roll >= 1000.0)
		FX_AWK:
			ByFx.awk_ring(pos, clampf(roll, 1.0, 14.0))
		FX_GUST:
			ByFx.gust(pos, dir, roll >= 1000.0, E_RANGE)
		FX_DIVE:
			var aw := roll >= 50000.0
			var v := roll - (50000.0 if aw else 0.0)
			var span := floorf(v / 1000.0)
			var secs := fmod(v, 1000.0) / 100.0
			var pp := _puppet_at(pos, 5.0)
			if pp != null:
				ByTrail.make(pp, aw, clampf(secs, 0.1, 1.5) + 0.3, span)
		FX_DIVE_END:
			pass
		FX_SHADOW:
			var aw2 := roll >= 50000.0
			var v2 := roll - (50000.0 if aw2 else 0.0)
			var secs2 := floorf(v2 / 100.0) / 10.0
			var r2 := fmod(v2, 100.0) / 10.0
			ByFx.shadow(pos, clampf(r2, 0.5, 10.0), clampf(secs2, 0.1, 3.0), dir, aw2)
		FX_SLAM:
			var aw3 := roll >= 1000.0
			var v3 := roll - (1000.0 if aw3 else 0.0)
			var sm := v3 >= 500.0
			ByFx.pounce(pos, dir, clampf((v3 - (500.0 if sm else 0.0)) / 10.0, 0.5, 10.0), sm, aw3)
		FX_COLUMN:
			ByFx.column(pos, clampf(dir.x, 1.0, 12.0), clampf(dir.y, 2.0, 40.0), clampf(dir.z, 0.3, 12.0), roll >= 1000.0)
		FX_LIFT:
			ByFx.lift(pos, roll >= 1000.0)
		FX_EYE:
			var aw4 := roll >= 1000.0
			var secs4 := (roll - (1000.0 if aw4 else 0.0)) / 100.0
			ByFx.eye_mark(pos, clampf(secs4, 0.1, 3.0), aw4, _me_near(pos, 4.0))
		FX_OWL:
			var nd := ByFx.owl(pos, dir, AZ_OWL, true)
			if nd != null:
				var to := pos + dir
				var tw := nd.create_tween()
				tw.tween_property(nd, "global_position", to, clampf(roll, 0.1, 1.0)).set_ease(Tween.EASE_IN)
				tw.tween_callback(func() -> void: ByFx.owl_fade(nd, 0.25))
		FX_FIN_RISE:
			ByFx.column(pos, 3.0, clampf(roll, 4.0, 40.0), FIN_RISE + 0.6, true)
		FX_FIN_SLAM:
			ByFx.fin_slam(pos, clampf(roll, 1.0, 12.0))


## 预热（hero_fx.warm 按号段自动调）：羽 / 巨枭虚影两套配色、预警圈、风柱（xp_wind）
static func warm_nodes() -> Array:
	return ByFx.warm_nodes()
