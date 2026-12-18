extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「沧海明珠」的技能脚本（2026-12-02，灵阶 · 元素；设计 _tasks/inherit/canghai_mingzhu/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 CanghaiMingzhuKit），air_melee._layer_moves = def_canghai_mingzhu.DEF.moves。
## 核心：潮汐 —— 吃下去起 3 秒涨潮 / 3 秒落潮轮换（世界时钟，觉醒中照走；每次潮转发 FX_TIDE 给远端校正）。
##   E 沧浪（涨推 0.6 / 落拉 0.8；潮转 ±0.3 秒 = 双浪 +0.2）· Z 明珠弹（涨大珠 0.6 / 落一分三 3 × 0.3，弹 3 次）·
##   Q 珠中游（3C：水珠 5 秒，浮力 / 惯性 / 撞墙弹，挡轻击、重击破泡；珠里 M1 = 珠弹三连 —— m1_chain 只在珠中返回）·
##   R 潮汐（涨 = 浪墙 0.8 推飞；落 = 漩涡三拍各 0.2 往里拉 + 水柱 0.5）
##   觉醒：怒涛（先拉 0.6 后推 0.7）· 九珠连环 · 沧海遗珠（7 秒、碰到的人挨水、珠弹追人）· 潮汐吞天（终结，放完 finish_all）
## 判定都在这里（浪前锋 / 珠子 / 漩涡按时间表在 _tick 里走）；拉人一律走命中包的击退（木桩直接挪）。延时的东西认 _gen。号段 1120~1149。故意不写 class_name。

const Def := preload("res://scripts/inherit/canghai_mingzhu/def_canghai_mingzhu.gd")
const Look := preload("res://scripts/inherit/canghai_mingzhu/look_canghai_mingzhu.gd")
const CmFx := preload("res://scripts/inherit/canghai_mingzhu/cm_fx.gd")
const CmBody := preload("res://scripts/inherit/canghai_mingzhu/cm_body.gd")
const CmBubble := preload("res://scripts/inherit/canghai_mingzhu/cm_bubble.gd")
const CmShot := preload("res://scripts/inherit/canghai_mingzhu/cm_shot.gd")
const QiFx := preload("res://scripts/qi_fx.gd")

# ---------- 联机画面号段（inherit_defs.fx_range：1000 + 30 × 4）----------
const FX0 := 1120
const FX_EAT := FX0 + 0          # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1          # 传承结束：pos 人
const FX_TIDE := FX0 + 2         # 潮转：pos 人，roll = 潮相（0 涨 / 1 落）+ 2 × 这一相已过多少个 0.1 秒（远端潮环跟着翻）
const FX_WAVE := FX0 + 3         # 浪：pos 起点，dir 方向，roll = 射程 + 100 × (0 推 / 1 拉) + 1000 × 觉醒
const FX_PEARL := FX0 + 4        # 明珠飞出：pos 出手点，dir = 速度，roll = 大小 × 10 + 1000 × 觉醒（远端自己飞、弹地）
const FX_PEARL_BOUNCE := FX0 + 5 # 明珠弹墙：pos 弹点，dir = 新速度（远端找最近那颗校正）
const FX_BUBBLE_ON := FX0 + 6    # 钻进水珠：pos 人，roll 秒 + 1000 × 觉醒
const FX_BUBBLE_POP := FX0 + 7   # 破泡：pos 人
const FX_PEARL_SHOT := FX0 + 8   # 珠中 M1：pos 出手点，dir = 速度，roll = 段 + 1000 × 觉醒
const FX_WALL := FX0 + 9         # 涨潮 R 浪墙：pos 起点，dir 方向，roll 宽
const FX_VORTEX := FX0 + 10      # 漩涡：pos 中心（地面），roll = 半径 + 100 × 拍（0 = 刚成形）+ 1000 × 觉醒
const FX_SPOUT := FX0 + 11       # 水柱：pos 中心，roll 高
const FX_AWK := FX0 + 12         # 觉醒开场：pos 人，roll 半径
const FX_FIN_MOON := FX0 + 13    # 终结月珠：pos 月珠点，roll 秒
const FX_FIN_TSUNAMI := FX0 + 14 # 终结海啸：pos 落点，roll 半径
const FX_SURGE := FX0 + 15       # 起浪前摇：pos 人，dir 身后，roll 1 = 大（R）+ 1000 × 觉醒
const FX_SPLASH := FX0 + 16      # 一圈水花（珠中游起手 / 珠子炸）：pos，roll 半径

# ---------- 潮汐 ----------
const TIDE_T := 3.0
const TURN_WIN := 0.3
# ---------- E 沧浪 ----------
const E_REACH := 14.0
const E_SPD := 25.0
const E_HALF := 25.0            # 锥的半角（12 米外宽 ±5.6 米：一次横闪出得去）
const E_PUSH_U := 0.6
const E_PULL_U := 0.8
const E_TURN_U := 0.2
const E_PUSH_KB := 14.0
const E_PULL_TO := 4.0
const PULL_K := 2.2              # 真人被拉：击退 = 离落点的水平距离 × 这个（轻硬直 30 m/s² 衰减、0.42 秒：8 米外拉近约 4.7 米）
const AE_PULL_U := 0.6
const AE_PUSH_U := 0.7
# ---------- Z 明珠弹 ----------
const Z_SPD := 36.0
const Z_LIFE := 1.4
const Z_BIG_U := 0.6
const Z_BIG_R := 1.2
const Z_SMALL_U := 0.3
const Z_SMALL_R := 0.7
const Z_FAN := 8.0               # 落潮三珠的扇角：4 米内三颗都擦得到人（真人没有体型半径，12° 外侧两颗从身边 0.8 米过去）
const Z_ORB_HIDE := 1.0
const AZ_N := 9
const AZ_GAP := 0.07
const AZ_U := 0.15
const AZ_CAP := 8
const GRAV := 12.0
# ---------- Q 珠中游 ----------
const Q_DUR := 5.0
const Q_SPLASH_R := 4.0
const Q_SPLASH_U := 0.3
const Q_SPLASH_KB := 6.0
const BUB_TAKE := 0.6
const BUB_SPD := 0.55            # 水平最快 = 原来空战速度 × 0.55（约 6 米 / 秒）
const BUB_UP := 7.0
const BUB_SINK := -2.5
const BUB_HOVER := 1.2           # 贴地时停在地面上方
const BUB_KICK := 5.0
const POP_STUN := 0.4
const AQ_DUR := 7.0
const AQ_TOUCH_R := 1.9
const AQ_TOUCH_U := 0.2
const AQ_TOUCH_GAP := 0.5
const AQ_TOUCH_CAP := 5
# ---------- 珠中 M1 ----------
const P_SPD := 30.0
const P_RANGE := 20.0
const P_U := [0.3, 0.3, 0.5]
# ---------- R 潮汐 ----------
const R_WALL_W := 12.0
const R_WALL_REACH := 10.0
const R_WALL_U := 0.8
const R_WALL_H := 5.0
const R_VORTEX_R := 8.0          # 8 米（10 米 + 每拍猛拉的话拍子之间闪不出去）
const R_BEAT_GAP := 0.45
const R_BEAT_U := 0.2
const R_SPOUT_T := 1.3
const R_SPOUT_R := 3.0
const R_SPOUT_U := 0.5
# ---------- 觉醒开场 / 终结 ----------
const AWK_R := 8.0
const AWK_U := 0.3
const FIN_MOON_UP := 6.0
const FIN_MOON_T := 0.6
const FIN_R := 14.0
const FIN_BEATS := [0.7, 1.15, 1.6]
const FIN_BEAT_U := 0.15
const FIN_HIT_T := 2.1
const FIN_HIT_R := 9.0
const FIN_U := 2.1
const FIN_DONE := 0.5
const FIN_SEEK := 40.0

var _clock := 0.0
var _tide0 := 0.0
var _tide_last := -1
var _look: Node3D = null
var _waves: Array = []          # {o, f, push, u, kb, t0, spd, reach, half, hit: {}, aw, gen, wall, delay}
var _pearls: Array = []         # {node, pos, vel, r, u, bounces, t, life, aw, gen, kind, hit: {}, homing, grav}
var _az_hits := {}              # 觉醒九珠：id → 已挨几颗
var _az_q: Array = []           # 排着扔的九珠：{t, dir}
var _bub := {}                  # 珠中游：{t, dur, aw, vy, vel, gen, node, touch: {}, next: {}, kick}
var _drags: Array = []          # 木桩被拉：{wr, from, to, t, dur}
var _vortex := {}               # 落潮 R：{g, r, t0, beats, hit: {}, spout, aw, gen}
var _fin := {}


func _st_add(k: String, v := 1) -> void:
	stat[k] = int(stat.get(k, 0)) + v


# ---------- 潮汐 ----------

func tide() -> int:
	return int(floor((_clock - _tide0) / TIDE_T)) % 2


func tide_in() -> float:
	return fmod(_clock - _tide0, TIDE_T)


## 潮转窗口：这一相的头 0.3 秒或尾 0.3 秒
func tide_turn() -> bool:
	var t := tide_in()
	return t < TURN_WIN or t > TIDE_T - TURN_WIN


## 自检 / 剧本用：把潮相拨到 phase、这一相已过 t_in 秒
func set_tide(phase: int, t_in := 1.0) -> void:
	_tide0 = _clock - clampf(t_in, 0.0, TIDE_T - 0.01) - float(clampi(phase, 0, 1)) * TIDE_T
	_tide_last = -1


func _tide_tick() -> void:
	var ph := tide()
	var body := CmBody.of(player.hero)
	if body != null:
		body.call("set_tide", ph, tide_in())
	if ph != _tide_last:
		_tide_last = ph
		HeroFx.send(player, FX_TIDE, player.center(), Vector3.UP, float(ph) + 2.0 * roundf(tide_in() * 10.0))
		_st_add("tide_flips")


# ---------- 出招 ----------

func press(i: int) -> void:
	# 珠中再按 Q = 出来
	if i == 2 and not _bub.is_empty() and float(_bub["t"]) > 0.3:
		_bubble_end(false)
		return
	super.press(i)


func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _fin.is_empty():
		return false
	var air := player.air
	if not _bub.is_empty() and i != 2:
		return false      # 珠里只有 M1（珠弹）和 Q（出来）
	match i:
		0:
			return air.kit_move("cm4_ae" if aw else "cm4_e", air.pick_target(), false, true)
		1:
			return air.kit_move("cm4_az" if aw else "cm4_z", air.pick_target(), false, true)
		2:
			if not _bub.is_empty():
				return false
			return air.kit_move("cm4_aq" if aw else "cm4_q", air.pick_target(), false, true)
		3:
			if aw:
				return air.kit_move("cm4_ar", _fin_target(), false, false)
			return air.kit_move("cm4_r", air.pick_target(), false, true)
	return false


## 换 M1：只在珠中（珠弹三连；觉醒的珠子里是追人的珠弹），出了珠子还是英雄的
func m1_chain() -> Array:
	if _bub.is_empty() or not _fruit_on():
		return []
	return ["cm4_ap1", "cm4_ap2", "cm4_ap3"] if bool(_bub["aw"]) else ["cm4_p1", "cm4_p2", "cm4_p3"]


func net_bits() -> int:
	return FORM_FLAG if not _bub.is_empty() else 0


func attack_locked() -> bool:
	return not _fin.is_empty()


func blink_locked() -> bool:
	return not _fin.is_empty()


func touch_text(i: int) -> String:
	if i == 2 and not _bub.is_empty():
		return "出"
	if not _aw(i) and _fruit_on():
		if i == 0:
			return "推" if tide() == 0 else "拉"
		if i == 3:
			return "墙" if tide() == 0 else "涡"
	return super.touch_text(i)


func btn_text(id: String) -> String:
	if _bub.is_empty():
		return ""
	if id == "move":
		return "浮"
	if id == "attack":
		return "珠"
	return ""


func btn_act(id: String) -> String:
	if id == "move" and not _bub.is_empty():
		return "jump"
	return ""


## 触屏：E 键外圈画这一相过了多少（满一圈 = 要潮转了）
func skill_energy(i: int) -> float:
	if i == 0 and _fruit_on():
		return minf(tide_in() / TIDE_T, 0.99)
	return -1.0


# ---------- 吃下去 / 散去 / 觉醒 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_st_add("eat")
	_clear_all()
	_tide0 = _clock
	_tide_last = -1
	_look = Look.attach_half(player.hero, _look_aw())
	player.air.kit_move("cm4_eat", null, false, false)
	Vfx.cast_charge(player.center(), Color.WHITE.lerp(Def.BASE, 0.4), 0.28)
	Sfx.play("elem_water_cast", -8.0, 0.88)


func on_fruit_end() -> void:
	super.on_fruit_end()
	var c := player.center()
	var aw := _look_aw()
	_clear_all()
	Look.detach_half(player.hero, 0.3)
	_look = null
	CmFx.end_fx(c, aw)
	HeroFx.send(player, FX_END, c, Vector3.UP, 1000.0 if aw else 0.0)


func _layer_awaken() -> void:
	if _fruit_on():
		Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


func _clear_all() -> void:
	_waves.clear()
	for p: Dictionary in _pearls:
		var n := _wr(p.get("node"))
		if n != null:
			n.call("pop")
	_pearls.clear()
	_az_hits.clear()
	_az_q.clear()
	if not _bub.is_empty():
		_bubble_end(false)
	_bub = {}
	_drags.clear()
	_vortex = {}
	var mn := _wr(_fin.get("moon"))
	if mn != null:
		mn.queue_free()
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


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _tgt_alive(t: Variant) -> bool:
	return t is Node3D and is_instance_valid(t) and Proj.alive(t as Node3D)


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


func _flare(v := 1.0) -> void:
	var b := CmBody.of(player.hero)
	if b != null:
		b.call("flare", v)


## 拉人：真人走命中包（往 to 的方向的击退，速度按距离）；木桩直接挪过去（0.3 秒）
func _pull(e: Node3D, to: Vector3, info: Dictionary) -> int:
	var ec := Proj.aim_of(e)
	var d := to - ec
	var one := info.duplicate()
	if _draggable(e):
		one["kb"] = 0.0
		var got := _hit_one(e, one)
		if got >= 0:
			_drag_to(e, Vector3(to.x, e.global_position.y, to.z), 0.3)
		return got
	one["dir"] = (_flat(d) + Vector3.UP * 0.12).normalized()
	var pk := float(info.get("pull_k", PULL_K))      # 漩涡每拍拉得轻（拍子之间要闪得出去），沧浪一下拉到身前
	var pmax := float(info.get("pull_max", 20.0))
	one.erase("pull_k")
	one.erase("pull_max")
	# 按水平距离定击退（_flat 是归一化的方向，不能拿它的长度 —— 双开实测那样一律 4、人只挪 0.3 米）
	var fd := Vector2(d.x, d.z).length()
	one["kb"] = clampf(fd * pk, 4.0, pmax) if fd > 0.5 else 2.0
	return _hit_one(e, one)


## 挪一个木桩：同一个人身上还没挪完的那一段作废（后来的盖掉先来的，不然两段一起挪、最后停在先来的那段终点）
func _drag_to(e: Node3D, to: Vector3, dur: float) -> void:
	for i in range(_drags.size() - 1, -1, -1):
		if (_drags[i]["wr"] as WeakRef).get_ref() == e:
			_drags.remove_at(i)
	_drags.append({"wr": weakref(e), "from": e.global_position, "to": to, "t": 0.0, "dur": dur})


func _drags_tick(dt: float) -> void:
	for i in range(_drags.size() - 1, -1, -1):
		var d: Dictionary = _drags[i]
		var o: Variant = (d["wr"] as WeakRef).get_ref()
		if o == null or not is_instance_valid(o):
			_drags.remove_at(i)
			continue
		d["t"] = float(d["t"]) + dt
		var u := clampf(float(d["t"]) / float(d["dur"]), 0.0, 1.0)
		var e := o as Node3D
		var p := (d["from"] as Vector3).lerp(d["to"] as Vector3, 1.0 - (1.0 - u) * (1.0 - u))
		p.y = maxf(floor_y(p), (d["from"] as Vector3).y)
		e.global_position = p
		stat["drag_moved"] = maxf(float(stat.get("drag_moved", 0.0)), _flat_d(d["from"], p))
		if u >= 1.0:
			_drags.remove_at(i)


# ---------- 画面标签（招式的 start / hit）----------

func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	var aw := _look_aw()
	if phase == "start":
		match tag:
			"e", "ae", "r":
				var back := -_fwd_flat()
				CmFx.surge(player.center(), back, aw, tag == "r")
				HeroFx.send(player, FX_SURGE, player.center(), back, (1.0 if tag == "r" else 0.0) + (1000.0 if aw else 0.0))
				_flare(1.0)
				Sfx.play("elem_water_cast", -6.0, 0.85)
			"ar":
				_fin_start()
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			var c := player.center()
			CmFx.eat_burst(c, aw)
			HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)
			player.cam.add_trauma(0.15)
			Sfx.play("elem_water_cast", -6.0, 0.91)
		"awk":
			_awk_hit()
		"e":
			_e_hit()
		"ae":
			_ae_hit()
		"z":
			_z_hit()
		"az":
			_az_hit()
		"q", "aq":
			_bubble_begin(tag == "aq")
		"r":
			_r_hit()
		"shot":
			pass
	if id == "":
		pass


func _awk_hit() -> void:
	var c := player.center()
	var n := hit_area(c, AWK_R, {"dmg": units(AWK_U), "kb": 14.0, "stun": 0.5, "pstun": 0.35, "heavy": false, "launch": ""})
	stat["awk_hits"] = n
	CmFx.awk_ring(c, AWK_R)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	player.cam.add_trauma(0.35)
	player.cam.fov_punch(8.0)
	Combat.hitstop(0.05)
	Sfx.play("awaken", -5.0, 0.9)


# ---------- E 沧浪 / 觉醒 怒涛 ----------

func _e_dir() -> Vector3:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	return _flat(aim_dir(t), _fwd_flat())


func _e_hit() -> void:
	var f := _e_dir()
	var ph := tide()
	var turn := tide_turn()
	stat["e_tide"] = ph
	stat["e_turn"] = 1 if turn else 0
	_wave_go(f, ph == 0, E_PUSH_U if ph == 0 else E_PULL_U, false, 0.0)
	if turn:
		_wave_go(f, ph != 0, E_TURN_U, false, 0.22)
		_st_add("e_double")
	_st_add("e")


func _ae_hit() -> void:
	var f := _e_dir()
	_wave_go(f, false, AE_PULL_U, true, 0.0)
	_wave_go(f, true, AE_PUSH_U, true, 0.32)
	_st_add("ae")


## 放一道浪（delay 秒后从人这里出发）：push = 推 / 否则拉
func _wave_go(f: Vector3, push: bool, u: float, aw_m: bool, delay: float) -> void:
	_waves.append({"o": player.center(), "f": f, "push": push, "u": u, "t0": _clock + delay, "spd": E_SPD, "reach": E_REACH, "half": E_HALF,
		"hit": {}, "aw": _look_aw(), "gen": _gen, "wall": false, "shown": false, "aw_m": aw_m})


func _waves_tick() -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		if int(w["gen"]) != _gen:
			_waves.remove_at(i)
			continue
		var el := _clock - float(w["t0"])
		if el < 0.0:
			continue
		var o: Vector3 = w["o"]
		var f: Vector3 = w["f"]
		var push := bool(w["push"])
		var aw := bool(w["aw"])
		var wall := bool(w["wall"])
		var reach := float(w["reach"])
		if not bool(w["shown"]):
			w["shown"] = true
			if wall:
				CmFx.wall(o, f, R_WALL_W, reach, aw)
				HeroFx.send(player, FX_WALL, o, f, R_WALL_W)
			else:
				CmFx.wave(o, f, reach, float(w["spd"]), push, aw)
				HeroFx.send(player, FX_WAVE, o, f, reach + (0.0 if push else 100.0) + (1000.0 if aw else 0.0))
			player.cam.fov_punch(4.0)
			player.cam.add_trauma(0.12)
			Sfx.play("inh_canghai_mingzhu_sig", -1.0)
		var front := el * float(w["spd"])
		var hm: Dictionary = w["hit"]
		var cos_h := cos(deg_to_rad(float(w["half"])))
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e) or hm.has(e.get_instance_id()):
				continue
			var ec := Proj.aim_of(e)
			var rel := Vector3(ec.x - o.x, 0.0, ec.z - o.z)
			var along := rel.dot(f)
			var br := Proj.body_r(e)
			if along > front + br or along < -1.0 or along > reach + br:
				continue
			if absf(ec.y - o.y) > (R_WALL_H if wall else 4.0):
				continue
			if wall:
				if absf(rel.dot(f.cross(Vector3.UP))) > R_WALL_W * 0.5 + br:
					continue
			elif rel.length() > 1.2 and rel.normalized().dot(f) < cos_h:
				continue
			hm[e.get_instance_id()] = true
			var u := float(w["u"])
			if push:
				var info := {"dmg": units(u), "kb": 12.0 if wall else E_PUSH_KB, "stun": 0.5, "pstun": 0.38, "heavy": wall, "launch": "fwd" if wall else "", "ranged": true,
					"dir": (_flat(rel, f) + Vector3.UP * (0.35 if wall else 0.15)).normalized(), "contact": ec}
				if _hit_one(e, info) >= 0:
					_st_add("wall_hits" if wall else "push_hits")
					if _draggable(e):
						_drag_to(e, e.global_position + _flat(rel, f) * (5.0 if wall else 6.0), 0.3)
			else:
				var to := player.center() + f * E_PULL_TO
				if _pull(e, to, {"dmg": units(u), "stun": 0.55, "pstun": 0.42, "heavy": false, "launch": "", "ranged": true, "contact": ec}) >= 0:
					_st_add("pull_hits")
			CmFx.splash(_gpos(ec) if ec.y - floor_y(ec) < 2.5 else ec, 1.4, aw, 0.6)
			Combat.hitstop(0.04)
		if front > reach + 2.0:
			_waves.remove_at(i)


# ---------- Z 明珠弹 / 觉醒 九珠连环 ----------

func _z_hit() -> void:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var d := aim_dir(t)
	if t == null:
		d = (_fwd_flat() + Vector3.DOWN * 0.28).normalized()      # 没目标：往前下方甩，落地弹起来（明珠弹的样子就是一路弹着走）
	var ph := tide()
	var aw := _look_aw()
	var from := player.center() + _flat(d) * 0.8 + Vector3.UP * 0.4
	if t != null:
		d = (Proj.aim_of(t) - from).normalized()      # 从出手点瞄（出手点比胸口高 0.4，平行着飞会从真人头顶擦过去：真人没有体型半径）
	stat["z_tide"] = ph
	if ph == 0:
		_pearl_go(from, d * Z_SPD, Z_BIG_R, Z_BIG_U, aw, "z", 3, Z_LIFE, 1.2)
	else:
		for k: int in [-1, 0, 1]:
			var dk := d.rotated(Vector3.UP, deg_to_rad(Z_FAN * float(k)))
			_pearl_go(from, dk * Z_SPD, Z_SMALL_R, Z_SMALL_U, aw, "z", 3, Z_LIFE, 0.6)
	var b := CmBody.of(player.hero)
	if b != null:
		b.call("hide_orb", Z_ORB_HIDE)
	player.cam.add_trauma(0.12)
	Sfx.play("elem_water_cast", -6.0, 1.06)
	_st_add("z")


func _az_hit() -> void:
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var d := aim_dir(t)
	_az_hits.clear()
	for k in AZ_N:
		var ang := deg_to_rad(lerpf(-18.0, 18.0, float(k) / float(AZ_N - 1))) * (1.0 if k % 2 == 0 else -1.0) * 0.6
		_az_q.append({"t": _clock + AZ_GAP * float(k), "dir": d, "ang": ang, "tgt": weakref(t) if t != null else null})
	_st_add("az")


func _az_tick() -> void:
	for i in range(_az_q.size() - 1, -1, -1):
		var q: Dictionary = _az_q[i]
		if _clock < float(q["t"]):
			continue
		_az_q.remove_at(i)
		var d: Vector3 = q["dir"]
		var from := player.center() + _flat(d) * 0.8 + Vector3.UP * 0.4
		var tg := _wr(q.get("tgt"))
		if tg != null and Proj.alive(tg):
			d = (Proj.aim_of(tg) - from).normalized()      # 每颗出手时从出手点重新瞄（人在动 / 出手点高 0.4）
		d = d.rotated(Vector3.UP, float(q.get("ang", 0.0)))
		_pearl_go(from, d * Z_SPD * 0.9, 0.6, AZ_U, true, "az", 3, Z_LIFE, 0.45)
		Sfx.play("elem_water_cast", -10.0, 1.12)


func _pearl_go(from: Vector3, vel: Vector3, r: float, u: float, aw: bool, kind: String, bounces: int, life: float, size: float, homing: Node3D = null, grav := GRAV) -> void:
	var node := CmShot.make(from, size, aw)
	_pearls.append({"node": weakref(node) if node != null else null, "pos": from, "vel": vel, "r": r, "u": u, "bounces": bounces, "t": 0.0, "life": life,
		"aw": aw, "gen": _gen, "kind": kind, "hit": {}, "homing": weakref(homing) if homing != null else null, "grav": grav, "size": size})
	if kind == "m1":
		HeroFx.send(player, FX_PEARL_SHOT, from, vel, float(stat.get("_shot_k", 0)) + (1000.0 if aw else 0.0))
	else:
		HeroFx.send(player, FX_PEARL, from, vel, roundf(size * 10.0) + (1000.0 if aw else 0.0))


func _pearls_tick(dt: float) -> void:
	if _pearls.is_empty():
		return
	var w3 := player.get_world_3d()
	for i in range(_pearls.size() - 1, -1, -1):
		var p: Dictionary = _pearls[i]
		var node := _wr(p.get("node"))
		if int(p["gen"]) != _gen:
			if node != null:
				node.call("pop")
			_pearls.remove_at(i)
			continue
		p["t"] = float(p["t"]) + dt
		var pos: Vector3 = p["pos"]
		var vel: Vector3 = p["vel"]
		var hom := _wr(p.get("homing"))
		if hom != null and Proj.alive(hom):
			var to := Proj.aim_of(hom) - pos
			vel = vel.lerp(to.normalized() * vel.length(), 1.0 - exp(-5.0 * dt))
		vel.y -= float(p["grav"]) * dt
		var np := pos + vel * dt
		var r := float(p["r"])
		var size := float(p["size"])
		var bounced := false
		# 撞墙（物理 + 新图实心）：反弹
		if w3 != null:
			var q := PhysicsRayQueryParameters3D.create(pos, np + vel.normalized() * size * 0.5, player.collision_mask)
			q.exclude = [player.get_rid()]
			var hit := w3.direct_space_state.intersect_ray(q)
			# 人身上的碰撞体不算墙（双开实测：落潮三珠擦着对面的木偶身子弹开了，三颗只中一颗）
			var hc: Variant = hit.get("collider")
			if hc is Node and ((hc as Node).is_in_group("combatants") or (hc as Node).is_in_group("remote_players")):
				hit = {}
			if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.7:
				var nrm: Vector3 = hit["normal"]
				vel = vel.bounce(nrm) * 0.85
				np = (hit["position"] as Vector3) + nrm * size * 0.6
				bounced = true
				HeroFx.send(player, FX_PEARL_BOUNCE, np, vel, 0.0)
		var lv_hit: Vector3 = player.solid_hit(pos, np, 0.4)
		if not bounced and lv_hit != Vector3.INF:
			vel = Vector3(-vel.x, absf(vel.y), -vel.z) * 0.8
			np = pos
			bounced = true
			HeroFx.send(player, FX_PEARL_BOUNCE, np, vel, 0.0)
		var gy := floor_y(np)
		if np.y < gy + size * 0.5:
			np.y = gy + size * 0.5
			vel.y = absf(vel.y) * 0.75 + 2.0
			bounced = true
		if bounced:
			p["bounces"] = int(p["bounces"]) - 1
			_st_add("pearl_bounces")
			if node != null:
				node.call("bounce", np)
		# 打中：一路扫过的线段
		var hm: Dictionary = p["hit"]
		var popped := false
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e) or hm.has(e.get_instance_id()):
				continue
			var ec := Proj.aim_of(e)
			var cp := Geometry3D.get_closest_point_to_segment(ec, pos, np)
			if cp.distance_to(ec) > r + Proj.body_r(e):
				continue
			var kind := str(p["kind"])
			if kind == "az":
				var key := e.get_instance_id()
				if int(_az_hits.get(key, 0)) >= AZ_CAP:
					continue
				_az_hits[key] = int(_az_hits.get(key, 0)) + 1
			hm[e.get_instance_id()] = true
			var big := float(p["u"]) >= 0.5
			var info := {"dmg": units(float(p["u"])), "kb": 6.0 if big else 2.5, "stun": 0.4 if big else 0.25, "pstun": 0.3 if big else 0.18, "heavy": false,
				"launch": "", "ranged": true, "dir": vel.normalized(), "contact": cp}
			if _hit_one(e, info) >= 0:
				_st_add("pearl_hits")
				_st_add(kind + "_hits")
			popped = true
			break
		p["pos"] = np
		p["vel"] = vel
		if node != null:
			node.call("move_to", np)
		if popped or int(p["bounces"]) < 0 or float(p["t"]) >= float(p["life"]):
			if node != null:
				node.call("pop")
			HeroFx.send(player, FX_SPLASH, np, Vector3.UP, maxf(size * 2.0, 1.2))
			_pearls.remove_at(i)


# ---------- 珠中 M1：珠弹 ----------

func _layer_proj(_kind: String, move_id: String, _t: Node3D) -> void:
	var k := 0 if move_id.ends_with("1") else (1 if move_id.ends_with("2") else 2)
	var aw_m := move_id.begins_with("cm4_ap")
	var t: Node3D = player.air.target if _tgt_alive(player.air.target) else null
	var d := aim_dir(t)
	var size := 0.5 if k < 2 else 0.85
	stat["_shot_k"] = k
	var hand := player.center() + _flat(d) * 1.4 + Vector3.UP * 0.2
	_pearl_go(hand, d * P_SPD, 0.5 if k < 2 else 0.8, float(P_U[k]), _look_aw(), "m1", 0, P_RANGE / P_SPD, size, t if aw_m else null, 0.0)
	_st_add("m1_shots")
	player.cam.add_trauma(0.05)
	Sfx.play("whoosh_fist", -10.0, 1.6 - 0.1 * float(k))


# ---------- Q 珠中游（3C）----------

func bubbled() -> bool:
	return not _bub.is_empty()


func bubble_info() -> Dictionary:
	return _bub


func _bubble_begin(aw_m: bool) -> void:
	var c := player.center()
	var aw := _look_aw()
	# 起手：身周 4 米一圈水花、推开
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var dd := ec - c
		if dd.length() > Q_SPLASH_R + Proj.body_r(e):
			continue
		if _hit_one(e, {"dmg": units(Q_SPLASH_U), "kb": Q_SPLASH_KB, "stun": 0.35, "pstun": 0.25, "heavy": false, "launch": "",
				"dir": (_flat(dd, _fwd_flat()) + Vector3.UP * 0.2).normalized(), "contact": ec}) >= 0:
			n += 1
	stat["q_splash_hits"] = n
	var node := CmBubble.make(player, aw)
	_bub = {"t": 0.0, "dur": AQ_DUR if aw_m else Q_DUR, "aw": aw_m, "vy": 0.0, "vel": _flat(player.velocity) * 0.5, "gen": _gen,
		"node": weakref(node) if node != null else null, "touch": {}, "next": {}, "kick": 0.0, "y0": player.global_position.y}
	HeroFx.send(player, FX_BUBBLE_ON, c, Vector3.UP, float(_bub["dur"]) + (1000.0 if aw else 0.0))
	HeroFx.send(player, FX_SPLASH, c, Vector3.UP, Q_SPLASH_R)
	stat["bub_t0"] = _clock
	_st_add("bubble")
	player.air.rig.play("cm4_float")
	player.cam.add_trauma(0.12)
	Sfx.play("elem_water_cast", -6.0, 0.88)


func _bubble_end(popped: bool) -> void:
	if _bub.is_empty():
		return
	var n := _wr(_bub.get("node"))
	if n != null:
		n.call("pop" if popped else "fade")
	_bub = {}
	if popped:
		_st_add("pops")
		HeroFx.send(player, FX_BUBBLE_POP, player.center(), Vector3.UP, 0.0)
	else:
		HeroFx.send(player, FX_SPLASH, player.center(), Vector3.UP, 2.0)
	if player.air.state == player.air.A.IDLE:
		player.air.rig.play("f_idle")


func jump_press() -> bool:
	if _bub.is_empty():
		return false
	_bub["kick"] = 0.18
	_bub["vy"] = float(_bub["vy"]) + BUB_KICK
	return true


func drive_move(dt: float, want: Vector3) -> Variant:
	if _bub.is_empty() or not _fruit_on():
		return null
	var hv: Vector3 = _bub["vel"]
	# 撞墙弹：上一帧滑动里碰到了竖着的面 → 水平速度反过来 × 0.7、珠子压扁回弹
	for i in player.get_slide_collision_count():
		var col := player.get_slide_collision(i)
		var nrm := col.get_normal()
		if absf(nrm.y) < 0.6 and hv.dot(nrm) < -0.5:
			hv = hv.bounce(Vector3(nrm.x, 0.0, nrm.z).normalized()) * 0.7
			_st_add("bub_walls")
			stat["bub_bounce_v"] = hv.dot(Vector3(nrm.x, 0.0, nrm.z).normalized())
			var bn := _wr(_bub.get("node"))
			if bn != null:
				bn.call("squash")
			break
	var wh := Vector3(want.x, 0.0, want.z) * BUB_SPD
	hv = hv.lerp(wh, 1.0 - exp(-1.8 * dt))
	_bub["vel"] = hv
	var up := Input.is_action_pressed("jump") or float(_bub["kick"]) > 0.0
	var vy := float(_bub["vy"])
	vy = lerpf(vy, BUB_UP if up else BUB_SINK, 1.0 - exp(-(2.5 if up else 3.2) * dt))      # 松手：水的阻力把上浮的劲收得快一点
	var p := player.global_position
	var fy := floor_y(p)
	if p.y < fy + BUB_HOVER and vy < 0.0:
		vy = maxf(vy, (fy + BUB_HOVER - p.y) * 4.0)
	var lv := player.ex_level()
	if lv != null and lv.has_method("y_cap"):
		var cap := float(lv.call("y_cap", p))
		if cap > 0.0 and p.y > cap - 3.0:
			vy = minf(vy, 0.0)
	_bub["vy"] = vy
	if hv.length() > 0.8 and not player.air.has_face:
		player.air.face_yaw = atan2(-hv.x, -hv.z)
		player.air.has_face = true
	return Vector3(hv.x, vy, hv.z)


func _bubble_tick(dt: float) -> void:
	if _bub.is_empty():
		return
	if int(_bub["gen"]) != _gen or player.dead:
		_bubble_end(false)
		return
	_bub["t"] = float(_bub["t"]) + dt
	_bub["kick"] = maxf(float(_bub["kick"]) - dt, 0.0)
	stat["bub_max_up"] = maxf(float(stat.get("bub_max_up", 0.0)), player.global_position.y - float(_bub["y0"]))
	if float(_bub["t"]) >= float(_bub["dur"]):
		_bubble_end(false)
		return
	# 珠里放珠弹时人照样带着惯性漂（招式驱动移动的那几帧用水珠的速度）
	var air := player.air
	if air.state == air.A.ATTACK and str(air.move_id).begins_with("cm4_"):
		var hv: Vector3 = _bub["vel"]
		_bub["vel"] = hv.lerp(Vector3.ZERO, 1.0 - exp(-1.2 * dt))
		air.drive_vel = Vector3(hv.x, float(_bub["vy"]) * 0.5, hv.z)
	# 觉醒：碰到珠子的人每 0.5 秒 0.2（最多 5 下）
	if bool(_bub["aw"]):
		var c := player.center()
		var tc: Dictionary = _bub["touch"]
		var nx: Dictionary = _bub["next"]
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if ec.distance_to(c) > AQ_TOUCH_R + Proj.body_r(e):
				continue
			var key := e.get_instance_id()
			if int(tc.get(key, 0)) >= AQ_TOUCH_CAP or _clock < float(nx.get(key, -1.0)):
				continue
			nx[key] = _clock + AQ_TOUCH_GAP
			if _hit_one(e, {"dmg": units(AQ_TOUCH_U), "kb": 4.0, "stun": 0.25, "pstun": 0.15, "heavy": false, "launch": "", "ranged": true,
					"dir": (ec - c).normalized(), "contact": ec}) >= 0:
				tc[key] = int(tc.get(key, 0)) + 1
				_st_add("bub_touch")
				var bn := _wr(_bub.get("node"))
				if bn != null:
					bn.call("wobble", 0.6)


## 珠中：轻击 → 伤害 ×0.6、不硬直不击退（珠子一晃）；重击 / 破防 → 破泡（照常挨 + 自己多 0.4 秒硬直）
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if _bub.is_empty() or not _fruit_on():
		return {}
	if bool(info.get("heavy", false)) or bool(info.get("brk", false)):
		var one := info.duplicate()
		one["stun"] = float(info.get("stun", 0.6)) + POP_STUN
		one["pstun"] = float(info.get("pstun", 0.0)) + POP_STUN
		_bubble_end(true)
		return {"info": one}
	var two := info.duplicate()
	two["dmg"] = float(info.get("dmg", 8.0)) * BUB_TAKE
	two["kb"] = 0.0
	two["stun"] = 0.0
	two["pstun"] = 0.0
	two["launch"] = ""
	_st_add("bub_soaked")
	var bn := _wr(_bub.get("node"))
	if bn != null:
		bn.call("wobble", 1.0)
	return {"info": two}


# ---------- R 潮汐 ----------

func _r_hit() -> void:
	var ph := tide()
	var aw := _look_aw()
	var c := player.center()
	stat["r_tide"] = ph
	if ph == 0:
		var f := _e_dir()
		_waves.append({"o": c, "f": f, "push": true, "u": R_WALL_U, "t0": _clock, "spd": 20.0, "reach": R_WALL_REACH, "half": 90.0,
			"hit": {}, "aw": aw, "gen": _gen, "wall": true, "shown": false, "aw_m": false})
		player.cam.add_trauma(0.35)
		player.cam.fov_punch(6.0)
		_st_add("r_wall")
	else:
		var g := _gpos(c)
		_vortex = {"g": g, "r": R_VORTEX_R, "t0": _clock, "beats": 0, "hit": {}, "spout": false, "aw": aw, "gen": _gen, "u": R_BEAT_U,
			"gap": R_BEAT_GAP, "spout_t": R_SPOUT_T, "spout_u": R_SPOUT_U, "fin": false}
		CmFx.vortex(g, R_VORTEX_R, R_SPOUT_T + 0.3, 3, aw)
		HeroFx.send(player, FX_VORTEX, g, Vector3.UP, R_VORTEX_R + (1000.0 if aw else 0.0))
		player.cam.add_trauma(0.3)
		_st_add("r_vortex")
	Sfx.play("elem_water_hit", -6.0, 1.06)


## 漩涡：每拍圈里的人往里拉一下（0.2 / 终结 0.15），最后中心一道水柱（挑空）
func _vortex_tick() -> void:
	if _vortex.is_empty():
		return
	if int(_vortex["gen"]) != _gen:
		_vortex = {}
		return
	var el := _clock - float(_vortex["t0"])
	var g: Vector3 = _vortex["g"]
	var r := float(_vortex["r"])
	var aw := bool(_vortex["aw"])
	var beats := int(_vortex["beats"])
	var gap := float(_vortex["gap"])
	var hm: Dictionary = _vortex["hit"]
	if beats < 3 and el >= gap * float(beats):
		_vortex["beats"] = beats + 1
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if _flat_d(ec, g) > r + Proj.body_r(e) or ec.y - g.y > 7.0:
				continue
			var key := e.get_instance_id()
			hm[key] = int(hm.get(key, 0)) + 1
			var to := g + (ec - g).normalized() * 1.0
			to.y = ec.y
			if _pull(e, Vector3(g.x, ec.y, g.z).lerp(ec, 0.45), {"dmg": units(float(_vortex["u"])), "stun": 0.45, "pstun": 0.35, "heavy": false, "launch": "",
					"ranged": true, "contact": ec, "pull_k": 3.0, "pull_max": 10.0}) >= 0:      # 真人：6 米外三拍约拉到 3 米（水柱够得着），每拍最多挪 1.7 米
				_st_add("vortex_hits")
		CmFx.vortex_beat(g, r, aw)
		HeroFx.send(player, FX_VORTEX, g, Vector3.UP, r + 100.0 * float(beats + 1) + (1000.0 if aw else 0.0))
		player.cam.add_trauma(0.12)
		Sfx.play("elem_water_cast", -8.0, 0.85)
	if not bool(_vortex["fin"]) and not bool(_vortex["spout"]) and el >= float(_vortex["spout_t"]):
		_vortex["spout"] = true
		var n := 0
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if _flat_d(ec, g) > R_SPOUT_R + Proj.body_r(e) or ec.y - g.y > 8.0:
				continue
			if _hit_one(e, {"dmg": units(float(_vortex["spout_u"])), "kb": 14.0, "stun": 0.7, "pstun": 0.5, "heavy": true, "launch": "up", "ranged": true,
					"dir": Vector3.UP, "contact": ec}) >= 0:
				n += 1
		stat["spout_hits"] = n
		CmFx.spout(g, 9.0, 1.6, aw)
		HeroFx.send(player, FX_SPOUT, g, Vector3.UP, 9.0)
		blast(g, 1.6, 0.5)
		player.cam.add_trauma(0.3)
		Combat.hitstop(0.05)
		Sfx.play("elem_water_hit", -4.0, 0.97)
	if el > float(_vortex["spout_t"]) + 0.5:
		_vortex = {}


# ---------- 觉醒 R 潮汐吞天（终结）----------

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


func _fin_start() -> void:
	if not _bub.is_empty():
		_bubble_end(false)
	var t := _fin_target()
	var c := player.center()
	var at := c + _fwd_flat() * 10.0
	if t != null:
		at = Proj.aim_of(t)
	var g := _gpos(at)
	var moon := CmFx.moon(c + Vector3.UP * 1.2, true)
	if moon != null:
		moon.scale = Vector3.ONE * 0.5
	_fin = {"t": 0.0, "g": g, "gen": _gen, "moon": weakref(moon) if moon != null else null, "c": c, "hit": false, "done": false, "t_hit": -1.0, "vortex": false}
	stat["fin_g"] = g
	player.air._iframe = maxf(float(player.air._iframe), FIN_HIT_T + 0.2)
	HeroFx.send(player, FX_FIN_MOON, c + Vector3.UP * FIN_MOON_UP, Vector3.UP, FIN_HIT_T)
	var b := CmBody.of(player.hero)
	if b != null:
		b.call("hide_orb", FIN_HIT_T + 1.0)
	player.cam.add_trauma(0.25)
	Sfx.fin("canghai_mingzhu", FIN_HIT_T)


func _fin_tick(dt: float) -> void:
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen:
		var mn0 := _wr(_fin.get("moon"))
		if mn0 != null:
			mn0.queue_free()
		_fin = {}
		return
	_fin["t"] = float(_fin["t"]) + dt
	var t := float(_fin["t"])
	var g: Vector3 = _fin["g"]
	var c: Vector3 = _fin["c"]
	var mn := _wr(_fin.get("moon"))
	# 月珠：升到头顶 6 米、长到 6 米
	if mn != null:
		var u := clampf(t / FIN_MOON_T, 0.0, 1.0)
		var top := c + Vector3.UP * FIN_MOON_UP
		if t > FIN_HIT_T - 0.4:
			top = top.lerp(g + Vector3.UP * 4.0, clampf((t - (FIN_HIT_T - 0.4)) / 0.4, 0.0, 1.0))
		mn.global_position = (c + Vector3.UP * 1.2).lerp(top, 1.0 - (1.0 - u) * (1.0 - u))
		mn.scale = Vector3.ONE * lerpf(0.5, 6.0, 1.0 - (1.0 - u) * (1.0 - u))
		var mm: ShaderMaterial = mn.get_meta("mat")
		mm.set_shader_parameter("flash", 0.3 + 0.3 * sin(t * 12.0))
	if not bool(_fin["vortex"]) and t >= FIN_MOON_T:
		_fin["vortex"] = true
		_vortex = {"g": g, "r": FIN_R, "t0": _clock + (FIN_BEATS[0] - FIN_MOON_T), "beats": 0, "hit": {}, "spout": false, "aw": true, "gen": _gen,
			"u": FIN_BEAT_U, "gap": FIN_BEATS[1] - FIN_BEATS[0], "spout_t": 99.0, "spout_u": 0.0, "fin": true}
		CmFx.vortex(g, FIN_R, FIN_HIT_T - FIN_MOON_T + 0.2, 3, true)
		HeroFx.send(player, FX_VORTEX, g, Vector3.UP, FIN_R + 1000.0)
	if not bool(_fin["hit"]) and t >= FIN_HIT_T:
		_fin["hit"] = true
		_fin["t_hit"] = t
		_fin_land(g)
		if mn != null:
			var tw := mn.create_tween()
			tw.tween_property(mn, "scale", Vector3.ONE * 0.2, 0.25).set_ease(Tween.EASE_IN)
			tw.tween_callback(mn.queue_free)
	if bool(_fin["hit"]) and not bool(_fin["done"]) and t >= float(_fin["t_hit"]) + FIN_DONE:
		_fin["done"] = true
		_st_add("fin_done")
		finish_all()
	if bool(_fin["done"]) and t > float(_fin["t_hit"]) + FIN_DONE + 1.0:
		_fin = {}


func _fin_land(g: Vector3) -> void:
	_vortex = {}
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if _flat_d(ec, g) > FIN_HIT_R + Proj.body_r(e) or ec.y - g.y > 9.0:
			continue
		var o := _flat(ec - g, _fwd_flat())
		var info := {"dmg": units(FIN_U), "kb": 22.0, "stun": 1.2, "pstun": 0.9, "heavy": true, "brk": true, "launch": "up", "dir": (o * 0.6 + Vector3.UP).normalized(),
			"contact": ec}
		if _hit_one(e, info) >= 0:
			n += 1
	stat["fin_hits"] = n
	stat["fin_hit_t"] = _clock
	CmFx.tsunami(g, FIN_R * 0.6)
	HeroFx.send(player, FX_FIN_TSUNAMI, g, Vector3.UP, FIN_R * 0.6)
	blast(g, 6.0, 1.8)
	CmFx.manga(g + Vector3.UP * 1.5, 0.2)
	var cam := player.cam
	cam.slam(1.2)
	cam.fov_punch(14.0)
	cam.add_trauma(0.8)
	cam.impact(0.42)
	Combat.hitstop(0.12)
	Sfx.play("elem_water_hit", 2.0, 0.86)
	Sfx.play("fist_boom", 0.0, 0.6)


# ---------- 3C：镜头 ----------

func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _fin.is_empty() and not bool(_fin["hit"]):
		return {"dist": 1.5, "height": 2.0, "pitch": -0.25, "fov": 8.0, "rate": 3.0}
	if not _bub.is_empty():
		return {"lag": 0.35, "dist": 1.15, "fov": 4.0, "roll": sin(float(_bub["t"]) * 1.6) * 0.03, "rate": 4.0}
	if not _vortex.is_empty():
		return {"dist": 1.15, "height": 0.8, "rate": 4.0}
	return {}


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	_clock += dt
	if not _fruit_on():
		return
	_tide_tick()
	_waves_tick()
	_pearls_tick(dt)
	_az_tick()
	_bubble_tick(dt)
	_vortex_tick()
	_fin_tick(dt)
	_drags_tick(dt)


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
	if not CmFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			CmFx.eat_burst(pos, aw)
		FX_END:
			CmFx.end_fx(pos, aw)
		FX_AWK:
			CmFx.awk_ring(pos, clampf(roll, 1.0, 14.0))
		FX_TIDE:
			var pp := _puppet_at(pos, 4.0)
			if pp != null:
				var hero: Variant = pp.get("hero")
				var b := CmBody.of(hero as Node3D) if hero is Node3D else null
				if b != null:
					b.call("set_tide", int(roundf(roll)) % 2, floorf(roundf(roll) / 2.0) / 10.0)
		FX_SURGE:
			CmFx.surge(pos, dir, aw, v >= 0.5)
		FX_WAVE:
			var push := fmod(v, 1000.0) < 100.0
			CmFx.wave(pos, dir, clampf(fmod(v, 100.0), 2.0, 30.0), E_SPD, push, aw)
		FX_WALL:
			CmFx.wall(pos, dir, clampf(roll, 2.0, 20.0), R_WALL_REACH, false)
		FX_PEARL, FX_PEARL_SHOT:
			var sz := clampf(fmod(v, 100.0) / 10.0, 0.3, 2.0) if kind == FX_PEARL else (0.85 if int(v) % 10 == 2 else 0.5)
			var n := CmShot.make(pos, sz, aw)
			if n != null:
				n.set("self_drive", true)
				n.set("vel", dir)
				n.set("max_t", Z_LIFE if kind == FX_PEARL else P_RANGE / P_SPD)
				n.set("bounces", 3 if kind == FX_PEARL else 0)
				CmShot.remember(n)
		FX_PEARL_BOUNCE:
			var sh := CmShot.nearest(pos, 6.0)
			if sh != null:
				sh.global_position = pos
				sh.set("vel", dir)
				sh.call("bounce", pos)
		FX_BUBBLE_ON:
			CmFx.splash(CmFx.ground(pos), 2.0, aw, 0.8)
		FX_BUBBLE_POP, FX_SPLASH:
			var g := CmFx.ground(pos)
			if pos.y - g.y < 2.0:
				CmFx.splash(g, clampf(roll if kind == FX_SPLASH else 2.4, 0.6, 6.0), false, 0.8)
			else:
				CmFx.burst_air(pos, clampf(roll if kind == FX_SPLASH else 2.4, 0.6, 6.0), false)
		FX_VORTEX:
			var beat := int(fmod(v, 1000.0) / 100.0)
			var r := fmod(v, 100.0)
			if beat == 0:
				CmFx.vortex(pos, clampf(r, 1.0, 20.0), R_SPOUT_T + 0.3 if r < 12.0 else 1.7, 3, aw)
			else:
				CmFx.vortex_beat(pos, clampf(r, 1.0, 20.0), aw)
		FX_SPOUT:
			CmFx.spout(pos, clampf(roll, 2.0, 20.0), 1.6, false)
		FX_FIN_MOON:
			var mn := CmFx.moon(pos - Vector3.UP * (FIN_MOON_UP - 1.2), true)
			if mn != null:
				mn.scale = Vector3.ONE * 0.5
				var tw := mn.create_tween()
				tw.tween_property(mn, "global_position", pos, FIN_MOON_T).set_ease(Tween.EASE_OUT)
				tw.parallel().tween_property(mn, "scale", Vector3.ONE * 6.0, FIN_MOON_T).set_ease(Tween.EASE_OUT)
				tw.tween_interval(maxf(clampf(roll, 0.5, 4.0) - FIN_MOON_T, 0.1))
				tw.tween_property(mn, "scale", Vector3.ONE * 0.2, 0.25).set_ease(Tween.EASE_IN)
				tw.tween_callback(mn.queue_free)
		FX_FIN_TSUNAMI:
			CmFx.tsunami(pos, clampf(roll, 2.0, 14.0))


## 预热（hero_fx.warm 按号段自动调）：明珠 / 水泡两套配色、动漫水（飞瀑的 fn_water，本传承配色）
static func warm_nodes() -> Array:
	return CmFx.warm_nodes()
