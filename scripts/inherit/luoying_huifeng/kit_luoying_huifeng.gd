extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「落英回风」的技能脚本（2026-12-02，凡阶 · 护；设计 _tasks/inherit/luoying_huifeng/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 LuoyingHuifengKit），air_melee._layer_moves = def_luoying_huifeng.DEF.moves。
## 核心「回」字诀：传承中每 0.05 秒记一次自己的位置 + 气血（落英轨迹，留 5.4 秒）。
##   E 落英镖：一扇五片花瓣刃（lh_dart.gd）飞出去再拐弯飞回手上（去 / 回各判一次）· Z 回风斩：冲斩 9 米，0.8 秒后被风拽回起点（回程再斩一下）·
##   Q 落英障：start_parry 拨开飞来的东西 + 一圈花瓣风暴推人 · R 回风：沿轨迹倒流回 3 秒前（无敌）、找回这 3 秒掉的血的四成（真人对打 25%）。
## 独有 3C「时光倒流」（framework.md 第十一节）：倒流 / Z 的回程由 drive_move 接管移动（招式在驱动时改写 air.drive_vel 兜底），
##   cam_req 让取景中心慢半拍（lag）、视野先收后放、略拉远 —— 看得见人在倒退；屏幕四角一圈淡粉花瓣暗角（不读屏幕）。
## 联机：第 17 位 = 落英轨迹开着（远端 look 在木偶身后按它自己的位置历史画轨迹 + 终点旋花）；一次性画面走 HeroFx.send（号段 1300~1306）。
## 延时的东西一律认 _gen（吃 / 结束 +1）。故意不写 class_name。

const Def := preload("res://scripts/inherit/luoying_huifeng/def_luoying_huifeng.gd")
const Look := preload("res://scripts/inherit/luoying_huifeng/look_luoying_huifeng.gd")
const LhFx := preload("res://scripts/inherit/luoying_huifeng/lh_fx.gd")
const LhBody := preload("res://scripts/inherit/luoying_huifeng/lh_body.gd")
const LhDart := preload("res://scripts/inherit/luoying_huifeng/lh_dart.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1300
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒
const FX_END := FX0 + 1       # 散去：pos 人
const FX_DART := FX0 + 2      # 落英镖一扇：pos 出手点，dir = 朝向 × 射程，roll = 片数 + 1000 × 觉醒
const FX_SLASH := FX0 + 3     # 回风斩：pos 起点，dir = 终点 − 起点，roll 0 去 · 1 回（+1000 觉醒）
const FX_SCREEN := FX0 + 4    # 落英障 / 落英阵：pos 人，roll = 半径 + 100 × 秒数 + 1000 × 觉醒
const FX_REWIND := FX0 + 5    # 倒流开始：pos 起点（现在），dir = 终点 − 起点，roll = 秒数 + 1000 × 觉醒（远端按木偶自己的位置历史画花河）
const FX_WALL := FX0 + 6      # 风墙（觉醒 R）：pos 终点，roll = 秒数

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const SAMPLE := 0.05
const KEEP := 5.4
const E_N := 5
const E_FAN := 50.0           # 度
const E_RANGE := 12.0
const E_OUT_T := 0.4
const E_BACK_T := 0.5
const E_OUT_U := 0.2
const E_BACK_U := 0.18
const E_CAP := 0.55
const E_HIT_R := 0.5
const Z_U := 0.6
const Z_BACK_U := 0.25
const Z_DASH := 9.0
const Z_DASH_T := 0.15
const Z_WAIT := 0.8
const Z_PULL_T := 0.25
const Q_R := 3.5
const Q_T := 2.0
const Q_EVERY := 0.4
const Q_U := 0.12
const Q_MAX := 3
const Q_MOVE := 0.6
const R_SECS := 3.0
const R_T := 0.45
const R_PATH_R := 1.8
const R_PATH_U := 0.35
const R_ARR_R := 3.0
const R_ARR_U := 0.45
const R_HEAL := 0.4
const R_HEAL_PVP := 0.25
const HEAL_CAP := 0.2
const HEAL_CAP_PVP := 0.12
const AE_N := 6
const AE_ORBIT_T := 1.0
const AE_ORBIT_R := 2.6
const AE_ORBIT_HIT := 0.8     # 绕圈时花瓣刃扫过的半径（0.62 米的花 + 尾巴，比飞行时宽）
const AE_ORBIT_U := 0.1
const AE_OUT_U := 0.3
const AE_BACK_U := 0.3
const AE_CAP := 0.9
const AZ_U := 0.3
const AZ_BACK_U := 0.12
const AZ_CAP := 1.2
const AZ_CYCLE := 0.5
const AQ_R := 5.0
const AQ_T := 3.0
const AQ_EVERY := 0.5
const AQ_U := 0.15
const AQ_MAX := 4
const AR_SECS := 5.0
const AR_T := 0.8
const AR_WALL_R := 2.5
const AR_WALL_U := 1.0
const AR_ARR_R := 4.0
const AR_ARR_U := 0.8
const AR_HEAL := 0.6
const AR_HEAL_PVP := 0.35

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位上限）
const U := [[E_CAP, AE_CAP], [Z_U + Z_BACK_U, AZ_CAP], [Q_U * Q_MAX, AQ_U * AQ_MAX], [R_PATH_U + R_ARR_U, AR_WALL_U + AR_ARR_U]]

var _samples: Array = []      # [时刻, 脚下位置, 气血, 在空战]
var _st_t := 0.0
var _now := 0.0
var _darts: Array = []
var _cast_n := 0
var _caps := {}
var _dash := {}               # Z / 觉醒 Z 冲出去的那一下（air.drive_vel）
var _zb := {}                 # Z 的回程：等 0.8 秒 → 拽回起点
var _az := {}                 # 觉醒 Z 三回斩
var _scr := {}                # 落英障 / 落英阵
var _rw := {}                 # 倒流中
var _cam_t := 0.0             # 倒流到站后镜头回位的那一小段
var _pvp_t := -99.0
var _later: Array = []
var last_heal := 0.0          # 走查：上一次倒流回了多少血（HP_MAX = 100 的点数）
var last_lost := 0.0
var rw_log: Array = []        # 走查：上一次倒流的路（每帧人在哪）
var rw_target := Vector3.INF  # 走查：上一次倒流的终点（N 秒前的位置）


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _rw.is_empty() or not _az.is_empty():
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("lh10_ae" if aw else "lh10_e", near_target(E_RANGE + 4.0), false, false)
		1:
			if not _zb.is_empty():
				return false
			return air.kit_move("lh10_az" if aw else "lh10_z", near_target(Z_DASH + 2.0), false, false)
		2:
			return _screen_begin(aw)
		3:
			return _rewind_begin(aw)
	return false


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_darts_out(false)
		"ae":
			_darts_orbit()
		"z":
			_z_go(false)
		"az":
			_az_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return LhBody.of(player.hero)


func _hand() -> Vector3:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("hand_pos"):
		return (rig as Object).call("hand_pos")
	return player.center() + aim_dir() * 0.5 + Vector3.UP * 0.3


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _coff() -> Vector3:
	return player.center() - player.global_position


func _cap(cid: int, e: Node3D, u: float, cap: float) -> float:
	var key := "%d_%d" % [cid, e.get_instance_id()]
	var used := float(_caps.get(key, 0.0))
	var ok := clampf(cap - used, 0.0, u)
	_caps[key] = used + ok
	return ok


func _later_add(sec: float, fn: Callable) -> void:
	_later.append([sec, fn, _gen])


static func _seg_dist(c: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-8:
		return c.distance_to(a)
	return c.distance_to(a + ab * clampf((c - a).dot(ab) / l2, 0.0, 1.0))


func _face(dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 1e-4:
		return
	var yaw := atan2(-d.x, -d.z)
	player.face_now(yaw)
	player.air.face_yaw = yaw
	player.air.has_face = true


func _rig_play(seq: String) -> void:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("play"):
		(rig as Object).call("play", seq)


func _hp() -> float:
	return float(player.melee.hp) if player.melee != null else 0.0


func _hp_max() -> float:
	return float(player.melee.HP_MAX) if player.melee != null else 100.0


# ---------- 落英轨迹（位置 + 气血）----------

func _tick_samples(dt: float) -> void:
	_now += dt
	_st_t -= dt
	if _st_t > 0.0 or not _rw.is_empty():
		return
	_st_t = SAMPLE
	_samples.append([_now, player.global_position, _hp(), player.st == Player.St.AIR])
	while _samples.size() > 2 and _now - float(_samples[0][0]) > KEEP:
		_samples.pop_front()


## 近 secs 秒的样本（时间顺序：老的在前）
func _window(secs: float) -> Array:
	var out: Array = []
	for s: Array in _samples:
		if _now - float(s[0]) <= secs + 0.001:
			out.append(s)
	return out


func trail_start(secs := R_SECS) -> Vector3:
	var w := _window(secs)
	return (w[0][1] as Vector3) if not w.is_empty() else player.global_position


## 走查：清掉轨迹（站着不动重新记）
func lh_reset_trail() -> void:
	_samples.clear()
	_st_t = 0.0


# ---------- E 落英镖 / 觉醒 E 千英回旋 ----------

func _darts_out(aw: bool) -> void:
	var t := near_target(E_RANGE + 4.0)
	var from := _hand()
	# 正中那片从手上直奔他的瞄准点（从人中心算的方向会让手上那片偏开半米、擦着过去）
	var fwd := (Proj.aim_of(t) - from).normalized() if t != null and Proj.aim_of(t).distance_to(from) > 0.5 else aim_dir(t)
	var hf := Vector3(fwd.x, 0.0, fwd.z)
	hf = hf.normalized() if hf.length_squared() > 1e-4 else Vector3.FORWARD
	_cast_n += 1
	for k in E_N:
		var a := deg_to_rad(E_FAN) * (float(k) / float(E_N - 1) - 0.5)
		var d := hf.rotated(Vector3.UP, a) * Vector2(fwd.x, fwd.z).length()
		d.y = fwd.y
		var to := from + d.normalized() * E_RANGE
		var dt: Node3D = LhDart.make(aw, false)
		if dt == null:
			continue
		dt.set("cast_id", _cast_n)
		dt.set("home", from)
		dt.call("go_out", from, to, E_OUT_T + 0.02 * absf(float(k) - 2.0))
		_darts.append(dt)
	LhFx.dart_cast(from, fwd, aw)
	HeroFx.send(player, FX_DART, from, fwd * E_RANGE, float(E_N) + (1000.0 if aw else 0.0))
	_st("dart_cast")


func _darts_orbit() -> void:
	_cast_n += 1
	var c := player.center()
	for k in AE_N:
		var dt: Node3D = LhDart.make(true, false)
		if dt == null:
			continue
		dt.set("cast_id", _cast_n)
		dt.set("home", c)
		dt.global_position = c
		dt.call("go_orbit", TAU * float(k) / float(AE_N), AE_ORBIT_R, TAU * 3.0 / AE_ORBIT_T, AE_ORBIT_T)
		_darts.append(dt)
	LhFx.eat_swirl(c, true, false)
	HeroFx.send(player, FX_SCREEN, c, Vector3.UP, AE_ORBIT_R + 100.0 * AE_ORBIT_T + 1000.0)
	_st("ae_cast")


func _tick_darts(_dt: float) -> void:
	if _darts.is_empty():
		return
	var hand := _hand()
	var c := player.center()
	var tg := Proj.targets(player.get_tree())
	for d in _darts.duplicate():
		if not is_instance_valid(d) or int(d.get("mode")) == LhDart.M.DONE:
			_darts.erase(d)
			continue
		var mode := int(d.get("mode"))
		var aw := bool(d.get("aw"))
		d.set("home", c if mode == LhDart.M.ORBIT else hand)
		var a: Vector3 = d.get("prev")
		var b := (d as Node3D).global_position
		var key := "hit_out" if mode == LhDart.M.OUT or mode == LhDart.M.SEEK else ("hit_orbit" if mode == LhDart.M.ORBIT else "hit_back")
		var seen: Dictionary = d.get(key)
		for e in tg:
			if not Proj.alive(e) or seen.has(e.get_instance_id()):
				continue
			if _seg_dist(Proj.aim_of(e), a, b) > (AE_ORBIT_HIT if mode == LhDart.M.ORBIT else E_HIT_R) + Proj.body_r(e):
				continue
			seen[e.get_instance_id()] = true
			var u := 0.0
			var cap := AE_CAP if aw else E_CAP
			match mode:
				LhDart.M.OUT:
					u = E_OUT_U
				LhDart.M.BACK:
					u = AE_BACK_U if aw else E_BACK_U
				LhDart.M.ORBIT:
					u = AE_ORBIT_U
				LhDart.M.SEEK:
					u = AE_OUT_U
			u = _cap(int(d.get("cast_id")), e, u, cap)
			if u <= 0.0:
				continue
			var dir := (b - a).normalized() if a.distance_to(b) > 0.01 else aim_dir(e)
			if _hit_one(e, {"dmg": units(u), "kb": 2.5, "stun": 0.3, "pstun": 0.2, "heavy": false, "ranged": true, "dir": dir}) >= 0:
				LhFx.cut(Proj.aim_of(e), dir, aw, 0.7)
				_st("dart_" + key)
		var ev := str(d.get("ev"))
		if ev == "":
			continue
		d.set("ev", "")
		match ev:
			"turn":
				d.call("go_back", E_BACK_T)
				Sfx.play("elem_petal_cast", -12.0, 1.18)
			"orbit_done":
				# 千英回旋：飞向最近的三个人（两片一个人；没人就往前飞）
				var near: Array = []
				for e2 in tg:
					if Proj.alive(e2) and Proj.aim_of(e2).distance_to(c) < 18.0:
						near.append(e2)
				near.sort_custom(func(x: Node3D, y: Node3D) -> bool: return Proj.aim_of(x).distance_to(c) < Proj.aim_of(y).distance_to(c))
				var k := _darts.find(d)
				if near.is_empty():
					d.call("go_out", b, b + aim_dir() * E_RANGE, E_OUT_T)
				else:
					d.call("go_seek", near[k % mini(near.size(), 3)], 0.3)
			"seek_done":
				d.call("go_back", 0.3)
			"home":
				LhFx.burst(b, aw, 5, 2.5, 0.4, 0.22)
				_darts.erase(d)
				d.call("finish")
				_st("dart_home")


# ---------- Z 回风斩 / 觉醒 Z 三回斩 ----------

func _z_go(aw: bool) -> void:
	var t := near_target(Z_DASH + 2.0)
	var c0 := player.center()
	var co := _coff()
	var dir := aim_dir(t)
	var to_c := c0 + dir * Z_DASH
	if t != null:
		var tc := Proj.aim_of(t)
		to_c = tc + dir * 1.5
		if c0.distance_to(to_c) > Z_DASH:
			to_c = c0 + dir * Z_DASH
	var hit := player.solid_hit(c0, to_c, 0.4)
	if hit != Vector3.INF:
		to_c = c0 + dir * maxf(c0.distance_to(hit) - 0.6, 0.0)
	var n := hit_line(c0, dir, c0.distance_to(to_c) + 0.5, 1.2, {"dmg": units(Z_U), "kb": 5.0, "stun": 0.5, "pstun": 0.35, "heavy": true, "dir": dir})
	_dash = {"from": player.global_position, "to": to_c - co, "t": 0.0, "T": Z_DASH_T, "gen": _gen, "id": "lh10_z"}
	_face(dir)
	LhFx.slash_line(c0, to_c, aw)
	if t != null and n > 0:
		LhFx.cut(Proj.aim_of(t), dir, aw)
		Combat.hitstop(0.05, 0.03)
		player.cam.add_trauma(0.18)
	HeroFx.send(player, FX_SLASH, c0, to_c - c0, 0.0 + (1000.0 if aw else 0.0))
	player.cam.fov_punch(4.0)
	# 起点留一团旋风（0.8 秒后被拽回来）
	var start := player.global_position
	var wh := LhFx.whirl(start + co * 0.6, aw, Z_WAIT + Z_PULL_T, 0.7)
	_zb = {"t": Z_WAIT, "S": start, "ph": "wait", "gen": _gen, "aw": aw, "whirl": weakref(wh) if wh != null else null}
	_st("z_go")
	_st("z_hit" if n > 0 else "z_miss")


func _tick_dash(dt: float) -> void:
	if _dash.is_empty():
		return
	var air := player.air
	if int(_dash["gen"]) != _gen or air.state != air.A.ATTACK or air.move_id != str(_dash["id"]):
		_dash = {}
		return
	_dash["t"] = float(_dash["t"]) + dt
	var u := clampf(float(_dash["t"]) / float(_dash["T"]), 0.0, 1.0)
	var p2: Vector3 = (_dash["from"] as Vector3).lerp(_dash["to"] as Vector3, u)
	air.drive_vel = (p2 - player.global_position) / maxf(dt, 1e-3)
	if u >= 1.0:
		_dash = {}


## Z 的回程（drive_move 接管 / 招式在驱动时改写 drive_vel）
func _tick_zb(dt: float) -> void:
	if _zb.is_empty():
		return
	if int(_zb["gen"]) != _gen or player.dead:
		_zb = {}
		return
	_zb["t"] = float(_zb["t"]) - dt
	if str(_zb["ph"]) == "wait":
		if float(_zb["t"]) <= 0.0:
			var aw := bool(_zb["aw"])
			var p0 := player.global_position
			var S: Vector3 = _zb["S"]
			_zb["ph"] = "pull"
			_zb["t"] = Z_PULL_T
			_zb["P0"] = p0
			var co := _coff()
			var d := (S - p0)
			var n := hit_line(p0 + co, d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD, d.length() + 0.3, 1.2,
					{"dmg": units(Z_BACK_U), "kb": 3.0, "stun": 0.3, "pstun": 0.2, "heavy": false, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
			LhFx.slash_line(p0 + co, S + co, aw, true)
			HeroFx.send(player, FX_SLASH, p0 + co, S - p0, 1.0 + (1000.0 if aw else 0.0))
			_st("z_back_hit" if n > 0 else "z_back_miss")
		return
	var air := player.air
	if air.drives():
		air.drive_vel = _zb_vel(dt)
	if float(_zb["t"]) <= -0.05:
		_zb = {}
		_st("z_back")


func _zb_vel(dt: float) -> Vector3:
	var u := clampf(1.0 - float(_zb["t"]) / Z_PULL_T, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var p2: Vector3 = (_zb["P0"] as Vector3).lerp(_zb["S"] as Vector3, e)
	return (p2 - player.global_position) / maxf(dt, 1e-3)


func _az_begin() -> void:
	var t := near_target(Z_DASH + 4.0)
	var dir := aim_dir(t)
	var hf := Vector3(dir.x, 0.0, dir.z)
	hf = hf.normalized() if hf.length_squared() > 1e-4 else Vector3.FORWARD
	_cast_n += 1
	var tc := Proj.aim_of(t) if t != null else player.center() + dir * 7.0
	_az = {"k": 0, "t": 0.0, "S": player.global_position, "T": tc, "hf": hf, "cid": _cast_n, "gen": _gen, "ph": "go", "hit": false}
	_st("az_cast")


func _tick_az(dt: float) -> void:
	if _az.is_empty():
		return
	var air := player.air
	if int(_az["gen"]) != _gen or player.dead or air.state != air.A.ATTACK or air.move_id != "lh10_az":
		_az = {}
		return
	_az["t"] = float(_az["t"]) + dt
	var k := int(_az["k"])
	var t := float(_az["t"]) - float(k) * AZ_CYCLE
	var S: Vector3 = _az["S"]
	var co := _coff()
	var hf: Vector3 = _az["hf"]
	var ang := [-0.5, 0.0, 0.5][k] as float
	var tc: Vector3 = _az["T"]
	var E := tc + hf.rotated(Vector3.UP, ang) * 2.0 - co
	var want := player.global_position
	if t < 0.12:
		want = S.lerp(E, t / 0.12)
		if not bool(_az["hit"]):
			_az["hit"] = true
			var c0 := S + co
			var d := (E + co) - c0
			var cid := int(_az["cid"])
			var hits := 0
			for e in Proj.targets(player.get_tree()):
				if Proj.alive(e) and _seg_dist(Proj.aim_of(e), c0, E + co) <= 1.3 + Proj.body_r(e):
					var u := _cap(cid, e, AZ_U, AZ_CAP)
					if u > 0.0 and _hit_one(e, {"dmg": units(u), "kb": 4.0, "stun": 0.45, "pstun": 0.3, "heavy": true, "dir": d.normalized()}) >= 0:
						hits += 1
						LhFx.cut(Proj.aim_of(e), d, true)
			_face(d)
			LhFx.slash_line(c0, E + co, true)
			HeroFx.send(player, FX_SLASH, c0, d, 1000.0)
			_st("az_go")
			if hits > 0:
				_st("az_hit")
				player.cam.add_trauma(0.15)
	elif t < 0.22:
		want = E
	elif t < 0.37:
		var u2 := (t - 0.22) / 0.15
		want = E.lerp(S, u2 * u2 * (3.0 - 2.0 * u2))
		if bool(_az["hit"]):
			_az["hit"] = false
			var c1 := E + co
			var d2 := (S + co) - c1
			var cid2 := int(_az["cid"])
			for e in Proj.targets(player.get_tree()):
				if Proj.alive(e) and _seg_dist(Proj.aim_of(e), c1, S + co) <= 1.2 + Proj.body_r(e):
					var u3 := _cap(cid2, e, AZ_BACK_U, AZ_CAP)
					if u3 > 0.0 and _hit_one(e, {"dmg": units(u3), "kb": 2.0, "stun": 0.3, "pstun": 0.2, "heavy": false, "dir": d2.normalized()}) >= 0:
						_st("az_back_hit")
			LhFx.slash_line(c1, S + co, true, true)
			HeroFx.send(player, FX_SLASH, c1, d2, 1001.0)
	else:
		want = S
		if t >= AZ_CYCLE:
			_az["k"] = k + 1
			if k + 1 >= 3:
				_az = {}
				_st("az_done")
				_later_add(0.05, func() -> void:
					if air.state == air.A.ATTACK and air.move_id == "lh10_az":
						air._to_idle())
				return
	air.drive_vel = (want - player.global_position) / maxf(dt, 1e-3)


# ---------- Q 落英障 / 觉醒 Q 落英阵 ----------

func _screen_begin(aw: bool) -> bool:
	var air := player.air
	if player.st != Player.St.AIR:
		return false
	var r := AQ_R if aw else Q_R
	var T := AQ_T if aw else Q_T
	if not air.start_parry(T, r, 6 if aw else 4):
		return false
	var cl := LhFx.storm(player.center(), r, T, aw)
	_scr = {"t": T, "r": r, "aw": aw, "tick": 0.15, "n": {}, "gen": _gen, "cloud": weakref(cl) if cl != null else null}
	HeroFx.send(player, FX_SCREEN, player.center(), Vector3.UP, r + 100.0 * T + (1000.0 if aw else 0.0))
	_st("screen")
	return true


func _tick_screen(dt: float) -> void:
	if _scr.is_empty():
		return
	if int(_scr["gen"]) != _gen or player.dead:
		_scr = {}
		return
	_scr["t"] = float(_scr["t"]) - dt
	var c := player.center()
	var cr: Variant = (_scr["cloud"] as WeakRef).get_ref() if _scr["cloud"] != null else null
	if cr != null and is_instance_valid(cr):
		(cr as Node).call("orbit", c, 2.4, float(_scr["r"]) * 0.85)
	_scr["tick"] = float(_scr["tick"]) - dt
	if float(_scr["tick"]) <= 0.0:
		var aw := bool(_scr["aw"])
		_scr["tick"] = AQ_EVERY if aw else Q_EVERY
		var r := float(_scr["r"])
		var nmap: Dictionary = _scr["n"]
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var d := ec - c
			if d.length() > r + Proj.body_r(e):
				continue
			var id := e.get_instance_id()
			if int(nmap.get(id, 0)) >= (AQ_MAX if aw else Q_MAX):
				continue
			nmap[id] = int(nmap.get(id, 0)) + 1
			var out := Vector3(d.x, 0.0, d.z)
			out = out.normalized() if out.length_squared() > 0.01 else -player.air._fwd()
			var info := {"dmg": units(AQ_U if aw else Q_U), "kb": 1.5 if aw else 5.0, "stun": 0.25 if aw else 0.2, "pstun": 0.15, "heavy": false, "ranged": true,
				"dir": (out + Vector3.UP * 0.15).normalized()}
			if _hit_one(e, info) >= 0:
				LhFx.burst(ec, aw, 5, 3.0, 0.45, 0.24)
				_st("screen_hit")
	if float(_scr["t"]) <= 0.0:
		_scr = {}
		_st("screen_done")


## 落英障中自己移动 ×0.6（架势本身 ×0.35，这里补回到 0.6）
func move_k() -> float:
	if _scr.is_empty():
		return 1.0
	var air := player.air
	return Q_MOVE / 0.35 if air.state == air.A.PARRY else Q_MOVE


# ---------- R 回风（倒流）/ 觉醒 R 风回花落 ----------

func _rewind_begin(aw: bool) -> bool:
	var air := player.air
	if player.dead or player.is_downed():
		return false
	if player.st == Player.St.AIR and not (air.state == air.A.IDLE or air.state == air.A.PARRY or air.state == air.A.RUSH or air.state == air.A.DASH):
		return false
	if air.state == air.A.PARRY:
		air._to_idle()
	var secs := AR_SECS if aw else R_SECS
	var T := AR_T if aw else R_T
	var w := _window(secs)
	# 路：现在 → 一路往回 → secs 秒前（样本倒着排）
	var path: Array = [player.global_position]
	for i in range(w.size() - 1, -1, -1):
		var p: Vector3 = w[i][1]
		if p.distance_to(path.back() as Vector3) > 0.05:
			path.append(p)
	var lens: Array = [0.0]
	for i in range(1, path.size()):
		lens.append(float(lens.back()) + (path[i] as Vector3).distance_to(path[i - 1]))
	# 这 secs 秒掉了多少血（只算往下掉的，中间回的不抵）、有没有真人打过我
	var lost := 0.0
	for i in range(1, w.size()):
		lost += maxf(float(w[i - 1][2]) - float(w[i][2]), 0.0)
	if not w.is_empty():
		lost += maxf(float(w.back()[2]) - _hp(), 0.0)
	var pvp := _now - _pvp_t <= secs + 0.1
	var ratio := (AR_HEAL_PVP if pvp else AR_HEAL) if aw else (R_HEAL_PVP if pvp else R_HEAL)
	var heal := minf(lost * ratio, _hp_max() * (HEAL_CAP_PVP if pvp else HEAL_CAP))
	var end_air := bool(w[0][3]) if not w.is_empty() else player.st == Player.St.AIR
	_rw = {"path": path, "lens": lens, "L": float(lens.back()), "t": 0.0, "T": T, "aw": aw, "heal": heal, "lost": lost, "pvp": pvp,
		"end_air": end_air, "gen": _gen, "hit": {}, "last": player.center(), "ring": player.global_position}
	rw_log.clear()
	rw_target = path.back()
	player.set_invuln(T + 0.12)
	_cast_n += 1
	if player.st == Player.St.AIR:
		_rig_play("lh10_rewind")
	var b := _body()
	if b != null:
		b.call("rewind_fx", secs)
	LhFx.vignette(T + 0.1, aw)
	QiFx.wave(_gpos(player.center()) if alt() < 3.0 else player.center(), 3.0, LhFx.pal(aw)["body"], 0.3, true, 0.04)
	# 终点先往里收一圈（倒着的波纹：时间往回折），人到了再往外荡
	var dst: Vector3 = path.back()
	QiFx.wave(_gpos(dst) if dst.y - floor_y(dst) < 3.0 else dst, 3.2, LhFx.pal(aw)["wind"], T, true, 0.045)
	CgFx.ring_warp(dst + _coff(), (dst - player.global_position).normalized() if dst.distance_to(player.global_position) > 0.3 else Vector3.UP, 1.8, LhFx.pal(aw)["body"], T + 0.1, 0.05)
	HeroFx.send(player, FX_REWIND, player.center(), (path.back() as Vector3) - player.global_position, secs + (1000.0 if aw else 0.0))
	if aw:
		Sfx.fin("luoying_huifeng", 0.1)
	else:
		Sfx.play("elem_petal_cast", -2.0, 0.9)
	Sfx.play("elem_petal_cast", -6.0, 0.88)
	_st("rewind")
	return true


## 倒流中：按路长匀速倒放（先慢后快再慢），返回这一帧该有的速度
func _rw_vel(dt: float) -> Vector3:
	var u := clampf(float(_rw["t"]) / float(_rw["T"]), 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var s := float(_rw["L"]) * e
	var path: Array = _rw["path"]
	var lens: Array = _rw["lens"]
	var p2: Vector3 = path.back()
	for i in range(1, lens.size()):
		if float(lens[i]) >= s:
			var seg := float(lens[i]) - float(lens[i - 1])
			var k := (s - float(lens[i - 1])) / maxf(seg, 1e-4)
			p2 = (path[i - 1] as Vector3).lerp(path[i], k)
			break
	return (p2 - player.global_position) / maxf(dt, 1e-3)


func _tick_rw(dt: float) -> void:
	if _rw.is_empty():
		return
	if int(_rw["gen"]) != _gen or player.dead:
		_rw = {}
		return
	_rw["t"] = float(_rw["t"]) + dt
	var aw := bool(_rw["aw"])
	var air := player.air
	if air.drives():
		air.drive_vel = _rw_vel(dt)
	var c := player.center()
	rw_log.append(player.global_position)
	# 路上 1.8 米的人被花瓣割一下（觉醒 R 不在这里割：到站后整条轨迹炸成风墙）
	var a: Vector3 = _rw["last"]
	if not aw:
		var hm: Dictionary = _rw["hit"]
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e) or hm.has(e.get_instance_id()):
				continue
			if _seg_dist(Proj.aim_of(e), a, c) <= R_PATH_R + Proj.body_r(e):
				hm[e.get_instance_id()] = true
				var d := c - a
				if _hit_one(e, {"dmg": units(R_PATH_U), "kb": 2.5, "stun": 0.35, "pstun": 0.25, "heavy": false, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.UP}) >= 0:
					LhFx.cut(Proj.aim_of(e), d, aw, 0.8)
					_st("rw_path_hit")
	_rw["last"] = c
	# 每倒退 4 米（手机 7 米）一圈立着的波动，法线 = 倒流方向
	var ring: Vector3 = _rw["ring"]
	if player.global_position.distance_to(ring) >= (7.0 if Vfx.lite else 4.0):
		var dv := player.global_position - ring
		CgFx.ring_warp(c, dv.normalized(), 1.6, LhFx.pal(aw)["body"], 0.32, 0.05)
		_rw["ring"] = player.global_position
	if float(_rw["t"]) >= float(_rw["T"]):
		_rw_arrive()


func _rw_arrive() -> void:
	var aw := bool(_rw["aw"])
	var c := player.center()
	var g := _gpos(c) if alt() < 3.0 else c - Vector3.UP * 1.0
	var heal := float(_rw["heal"])
	if player.melee != null:
		player.melee.hp = minf(player.melee.hp + heal, _hp_max())
	last_heal = heal
	last_lost = float(_rw["lost"])
	if heal > 0.05:
		Vfx.damage_text(c + Vector3.UP * 1.3, "+%d" % int(roundf(heal / _hp_max() * 100.0)) + "%", LhFx.pal(aw)["wind"], 1)
	var path: Array = _rw["path"]
	var end_air := bool(_rw["end_air"])
	_rw = {}
	# 回到了 N 秒前：轨迹从这里重新记（不然紧接着再倒流会沿刚才那段又走一遍）
	_samples.clear()
	_st_t = 0.0
	player.velocity = Vector3.ZERO
	if aw:
		# 风回花落：整条轨迹炸成风墙（2.5 米内 1.0）+ 到站 4 米 0.8
		var hm := {}
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var best := INF
			for i in range(1, path.size()):
				best = minf(best, _seg_dist(ec, (path[i - 1] as Vector3) + Vector3.UP * 1.0, (path[i] as Vector3) + Vector3.UP * 1.0))
			if best <= AR_WALL_R + Proj.body_r(e):
				hm[e.get_instance_id()] = true
				if _hit_one(e, {"dmg": units(AR_WALL_U), "kb": 6.0, "stun": 0.6, "pstun": 0.4, "heavy": true, "dir": Vector3.UP}) >= 0:
					_st("wall_hit")
		var pts: Array = []
		for p: Vector3 in path:
			pts.append(_gpos(p) if p.y - floor_y(p) < 3.0 else p)
		LhFx.wall(pts, true, 1.0)
		# 沿路破坏：贴地那几段犁一道浅沟（风墙卷起来的土）
		for i in range(1, pts.size(), 4):
			var pa: Vector3 = pts[maxi(i - 4, 0)]
			var pb: Vector3 = pts[i]
			if pa.y - floor_y(pa) < 1.0 and pb.y - floor_y(pb) < 1.0 and pa.distance_to(pb) > 0.5:
				trench(pa, pb, 1.6, 0.45)
		HeroFx.send(player, FX_WALL, c, Vector3.UP, AR_SECS)
		var n := hit_area(c, AR_ARR_R, {"dmg": units(AR_ARR_U), "kb": 14.0, "stun": 0.8, "pstun": 0.5, "heavy": true, "brk": true})
		LhFx.arrive(g, AR_ARR_R, true)
		blast(g, 2.0, 0.6)
		LhFx.manga(c)
		player.cam.slam(0.5)
		Combat.hitstop(0.08, 0.04)
		_st("ar_hit" if n > 0 else "ar_miss")
		_st("ar_done")
		finish_all()
	else:
		var n2 := hit_area(c, R_ARR_R, {"dmg": units(R_ARR_U), "kb": 10.0, "stun": 0.5, "pstun": 0.35, "heavy": true})
		LhFx.arrive(g, R_ARR_R, false)
		player.cam.add_trauma(0.2)
		if n2 > 0:
			Combat.hitstop(0.05, 0.03)
		_st("rw_arr_hit" if n2 > 0 else "rw_arr_miss")
	_cam_t = 0.6
	if not end_air and player.st == Player.St.AIR:
		land_now(true)
	elif end_air and player.st == Player.St.GROUND:
		player.enter_air_combat()
	_st("rw_done")


## 倒流 / Z 回程：接管移动（招式没在驱动时）
func drive_move(dt: float, _want: Vector3) -> Variant:
	if not _fruit_on():
		return null
	if not _rw.is_empty():
		return _rw_vel(dt)
	if not _zb.is_empty() and str(_zb["ph"]) == "pull":
		return _zb_vel(dt)
	return null


func attack_locked() -> bool:
	return not _rw.is_empty()


func blink_locked() -> bool:
	return not _rw.is_empty()


## 镜头：倒流时取景中心慢半拍（看得见人在倒退）、视野先收后放、略拉远；到站 0.6 秒回位
func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _rw.is_empty():
		var u := float(_rw["t"]) / float(_rw["T"])
		return {"lag": 0.5, "fov": -6.0 if u < 0.5 else 4.0, "dist": 1.15, "rate": 12.0}
	if _cam_t > 0.0:
		return {"lag": 0.0, "fov": 0.0, "dist": 1.0, "rate": 8.0}
	return {}


## 回风斩的回程霸体（不吃击退 / 硬直，照样掉血）；记下真人打我的时刻（倒流回血按真人对打折算）
func hurt_hook(src: Node3D, info: Dictionary) -> Dictionary:
	if is_instance_valid(src) and (src.has_method("pvp_peer") or src.has_meta("inh_pvp_cap")):
		_pvp_t = _now
	if not _zb.is_empty() and str(_zb["ph"]) == "pull":
		var one := info.duplicate()
		one["kb"] = 0.0
		one["stun"] = 0.0
		one["launch"] = ""
		return {"info": one}
	return {}


func net_bits() -> int:
	return FORM_FLAG if _fruit_on() else 0


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	LhFx.eat_swirl(player.center(), aw, true)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	LhFx.eat_swirl(player.center(), _look_aw(), true)


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_tick_samples(dt)
	_tick_darts(dt)
	_tick_dash(dt)
	_tick_zb(dt)
	_tick_az(dt)
	_tick_screen(dt)
	_tick_rw(dt)
	_tick_later(dt)
	_cam_t = maxf(_cam_t - dt, 0.0)
	var b: Variant = _zb.get("whirl") if not _zb.is_empty() else null
	if b is WeakRef:
		var wh: Variant = (b as WeakRef).get_ref()
		if wh != null and is_instance_valid(wh) and str(_zb["ph"]) == "wait":
			(wh as Node3D).global_position = (_zb["S"] as Vector3) + _coff() * 0.6


func _tick_later(dt: float) -> void:
	if _later.is_empty():
		return
	var due: Array = []
	for e: Array in _later:
		e[0] = float(e[0]) - dt
		if float(e[0]) <= 0.0:
			due.append(e)
	for e: Array in due:
		_later.erase(e)
		if int(e[2]) == _gen and player != null and is_instance_valid(player) and not player.dead:
			(e[1] as Callable).call()


# ---------- 传承开始 / 结束 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear()
	_samples.clear()
	_now = 0.0
	_st_t = 0.0
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_clear()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _clear() -> void:
	for d in _darts:
		if is_instance_valid(d):
			d.call("finish")
	_darts.clear()
	_dash = {}
	_zb = {}
	_az = {}
	_scr = {}
	_rw = {}
	_later.clear()
	_caps.clear()


## 走查：场上的镖 / 分步清掉
func lh_refill() -> void:
	_clear()
	last_heal = 0.0
	last_lost = 0.0
	rw_log.clear()


func busy() -> bool:
	return not _rw.is_empty() or not _zb.is_empty() or not _az.is_empty()


func rewinding() -> bool:
	return not _rw.is_empty()


func darts() -> Array:
	return _darts.filter(func(d: Variant) -> bool: return is_instance_valid(d))


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 LhFx 函数）----------

## 离 pos 最近的、挂着落英外形的人（本机主角 / 联机木偶）
static func _body_near(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := r
	var cands: Array = []
	for g in ["player", "remote_players"]:
		cands.append_array(tree.get_nodes_in_group(g))
	for n in cands:
		if not is_instance_valid(n):
			continue
		var h: Variant = n.get("hero")
		if not (h is Node3D) or not is_instance_valid(h):
			continue
		var b := LhBody.of(h as Node3D)
		if b == null:
			continue
		var d := (h as Node3D).global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = b
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not LhFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			LhFx.eat_swirl(pos, aw, true)
		FX_END:
			LhFx.burst(pos, false, 12, 5.0, 0.8, 0.3)
		FX_DART:
			var n := clampi(int(v), 1, 8)
			var hf := Vector3(dir.x, 0.0, dir.z)
			hf = hf.normalized() if hf.length_squared() > 1e-4 else Vector3.FORWARD
			var rng := maxf(dir.length(), 2.0)
			for k in n:
				var a := deg_to_rad(E_FAN) * (float(k) / float(maxi(n - 1, 1)) - 0.5)
				var d := hf.rotated(Vector3.UP, a)
				var dt: Node3D = LhDart.make(aw, true)
				if dt != null:
					dt.set("home", pos)
					dt.call("go_out", pos, pos + d * rng, E_OUT_T)
			LhFx.dart_cast(pos, hf, aw)
		FX_SLASH:
			LhFx.slash_line(pos, pos + dir, aw, int(v) == 1)
		FX_SCREEN:
			var r := fmod(v, 100.0)
			var secs := floorf(v / 100.0)
			LhFx.storm(pos, r, maxf(secs, 0.5), aw)
		FX_REWIND:
			var b := _body_near(pos - Vector3.UP * 1.0, 3.0)
			if b != null:
				b.call("rewind_fx", maxf(v, 0.5))
			else:
				LhFx.slash_line(pos, pos + dir, aw, true)
		FX_WALL:
			var b2 := _body_near(pos - Vector3.UP * 1.0, 3.0)
			if b2 != null:
				b2.call("wall_fx", maxf(v, 0.5))
			LhFx.arrive(Vector3(pos.x, LhFx.floor_at(pos.x, pos.z), pos.z), AR_ARR_R, true)


static func warm_nodes() -> Array:
	return LhFx.warm_nodes()
