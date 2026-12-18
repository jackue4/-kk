extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「飞花遁影」的技能脚本（2026-12-02，凡阶 · 护；设计 _tasks/inherit/feihua_dunying/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 FeihuaDunyingKit），air_melee._layer_moves = def_feihua_dunying.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里算判定、放画面、发联机画面；之后的冲刺 / 花雨落下 / 漫天飞花后两阵 / 花葬在 _tick 里排。
##
## 核心「花影」（fd_clone.gd）：一碰就散（野怪打它、敌人贴到 TOUCH_R 米内）；闲着站 CLONE_LIFE 秒；同时最多一个（觉醒 Z 三个）。
##   · 照招：你放 E / R 时，每个花影在它的位置朝它最近的敌人照放一遍（×MIRROR_K）
##   · 野怪：离花影比离你近的怪改追花影（raid_mob.decoy）
## 3C「花影出窍」（Q）：身子 drive_move 钉住（结花茧：受到的伤害 ×COCOON_K）；摇杆改推花影（15 米/秒、穿人不穿地形）；cam_req.follow = 花影（取景中心平滑滑过去，不切）；
##   E / R 从花影放（全额）；再按 Q = 遁影（身子瞬移到花影处）；按闪 = 回神（blink_press，不扣闪现次数；花影留下当诱饵 DECOY_T 秒）；身子挨打 = 强制回神；
##   到时回神。冷却从结束时起算。触屏「闪」写「回」、Q 写「遁」；屏幕边上一个小箭头指着身子。
## 联机：花影走 FX_CLONE（出现 / 位置每 NET_GAP 秒一包 / 散 / 照招），身子的花茧走第 17 位（look.set_form）。延时的东西认 _gen。号段 2110~2139。故意不写 class_name。

const Def := preload("res://scripts/inherit/feihua_dunying/def_feihua_dunying.gd")
const Look := preload("res://scripts/inherit/feihua_dunying/look_feihua_dunying.gd")
const FdFx := preload("res://scripts/inherit/feihua_dunying/fd_fx.gd")
const FdClone := preload("res://scripts/inherit/feihua_dunying/fd_clone.gd")
const FdBody := preload("res://scripts/inherit/feihua_dunying/fd_body.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2110
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_CLONE := FX0 + 2     # 花影：pos 脚底，dir 朝向，roll = 动作（0 出现 · 1 位置 · 2 散 · 3 照招）+ 10 × 编号 + 1000 × 觉醒
const FX_BLADE := FX0 + 3     # 飞花刃：pos 出手点，dir = 方向 × 射程，roll = 0 本体 / 1 花影 + 1000 × 觉醒
const FX_SWAP := FX0 + 4      # 换位：pos 起点，dir = 终点 − 起点，roll 1000 = 觉醒
const FX_RAIN := FX0 + 5      # 花雨：pos 落点，roll = 半径 × 10 + 100 × 预警秒 × 10 + 1000 × 觉醒（远端自己按预警秒排落下）
const FX_TOMB := FX0 + 6      # 花冢：pos，roll = 合拢秒 + 1000 × 觉醒
const FX_DASH := FX0 + 7      # 遁影冲出去：pos 起点，dir = 终点 − 起点，roll 1000 = 觉醒
const FX_LINE := FX0 + 8      # 花瀑：pos a，dir = b − a，roll = 预警秒 + 1000 × 觉醒
const FX_BURST := FX0 + 9     # 一团花炸开（换位两头 / 千幻另两个）：pos，roll = 半径 + 1000 × 觉醒
const FX_CUT := FX0 + 10      # 花葬一斩：pos，dir 方向

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.5
const E_RANGE := 9.0
const E_HALF := 0.5236        # 60° 扇面的半角
const MIRROR_K := 0.6
const AE_U := 0.3
const AE_N := 3
const AE_GAP := 0.2
const AE_CAP := 0.9
const Z_U := 0.2
const Z_R := 2.5
const Z_DASH := 10.0
const Z_DASH_T := 0.2
const AZ_U := 0.35
const AZ_RING := 2.5
const CLONE_LIFE := 6.0
const CTRL_T := 4.0
const AQ_CTRL_T := 5.0
const DECOY_T := 4.0
const CLONE_MAX := 30.0
const TOUCH_R := 1.1
const POSS_SPD := 15.0
const POSS_ACC := 60.0
const COCOON_K := 1.5
const Q_CD := 12.0
const AQ_CD := 11.0
const MOB_R := 25.0
const R_U := 0.65
const R_R := 4.5
const R_WARN := 0.6
const R_LINE_U := 0.25
const R_LINE_W := 1.5
const R_CAP := 0.9
const AR_RING := 3.0
const AR_SET := 0.6
const AR_U := 0.3
const AR_N := 4
const AR_GAP := 0.12
const AR_TOMB_U := 0.6
const AR_TOMB_R := 3.0
const AR_GATHER := 0.35
const NET_GAP := 0.15

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位）
const U := [[E_U, AE_U * AE_N], [Z_U, AZ_U], [0.0, 0.0], [R_CAP, AR_U * AR_N + AR_TOMB_U]]

var _clones: Array = []
var _cl_info := {}            # 实例 id → [编号, 最后位置, 最后发出去的位置]
var _cid := 0
var _poss := {}               # 出窍：{c, t, twin, aw}
var _dash := {}               # 遁影冲刺：{dir, left, t, gen}
var _rains: Array = []        # [剩几秒, 落点们, 花瀑 [a, b] 或 [], 觉醒, gen, 半径]
var _fans: Array = []         # 漫天飞花后两阵：[剩几秒, 第几阵, gen, caps]
var _fin := {}
var _net_t := 0.0
var _lure_t := 0.0
var _hud: CanvasLayer = null
var _arrow: Label = null
var mirror_n := 0             # 自检：照招放了几次


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 花影 ----------

func clones() -> Array:
	return _clones.filter(func(c: Variant) -> bool: return is_instance_valid(c) and bool((c as Node).call("is_alive")))


func _clone() -> Node3D:
	var cs := clones()
	return cs[0] as Node3D if not cs.is_empty() else null


func possessing() -> bool:
	return not _poss.is_empty()


func _c_off() -> Vector3:
	return player.center() - player.global_position


func _spawn_clone(at_feet: Vector3, face: Vector3, life: float, aw: bool) -> Node3D:
	if player.hero == null:
		return null
	at_feet.y = maxf(at_feet.y, floor_y(at_feet))
	var c := FdClone.make(player.hero, aw, life, at_feet, face, _c_off(), false, _cid)
	if c == null:
		return null
	_cl_info[c.get_instance_id()] = [_cid, at_feet, at_feet]
	HeroFx.send(player, FX_CLONE, at_feet, face, 0.0 + 10.0 * float(_cid) + (1000.0 if aw else 0.0))
	_cid = (_cid + 1) % 10
	_clones.append(c)
	_lure(c)
	_st("clone")
	return c


## 离花影比离你近的野怪改追花影
func _lure(c: Node3D) -> void:
	var me := player.global_position
	for e in player.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or not ("decoy" in e) or ("puppet" in e and bool(e.get("puppet"))):
			continue
		var ep := (e as Node3D).global_position
		if not Proj.alive(e as Node3D) or ep.distance_to(me) > MOB_R:
			continue
		if ep.distance_to(c.global_position) < ep.distance_to(me):
			e.set("decoy", c)
			_st("lured")


func _send_clone(c: Node3D, op: int) -> void:
	var inf: Array = _cl_info.get(c.get_instance_id(), [0, c.global_position, c.global_position])
	HeroFx.send(player, FX_CLONE, c.global_position, c.call("face_dir"), float(op) + 10.0 * float(inf[0]) + (1000.0 if bool(c.get("aw")) else 0.0))


## 每帧：花影的「一碰就散」、散了的发散包、位置流
func _tick_clones(dt: float) -> void:
	var tg := Proj.targets(player.get_tree())
	for c: Variant in _clones.duplicate():
		var id := 0
		if is_instance_valid(c):
			id = (c as Object).get_instance_id()
		var alive := is_instance_valid(c) and bool((c as Node).call("is_alive"))
		var fin_cl := not _fin.is_empty() and (_fin.get("cls", []) as Array).has(c)
		if alive and not fin_cl:      # 花葬围人的三个花影是在出招，不算「被碰」
			var cc := (c as Node3D).call("center") as Vector3
			for e in tg:
				if Proj.alive(e) and Proj.aim_of(e).distance_to(cc) <= TOUCH_R + Proj.body_r(e):
					(c as Node).call("scatter")
					_st("touch_pop")
					alive = false
					break
			if alive and (c as Node3D).global_position.distance_to(player.global_position) > CLONE_MAX + 6.0 and not possessing():
				(c as Node).call("scatter")
				alive = false
		if not alive:
			var inf: Array = _cl_info.get(id, [])
			if not inf.is_empty():
				HeroFx.send(player, FX_CLONE, inf[1], Vector3.FORWARD, 2.0 + 10.0 * float(inf[0]))
				_cl_info.erase(id)
			_clones.erase(c)
			_st("clone_gone")
			if possessing() and _poss.get("c") == c:
				_poss_end("lost")
			continue
		var inf2: Array = _cl_info[id]
		inf2[1] = (c as Node3D).global_position
	_lure_t -= dt
	if _lure_t <= 0.0:
		_lure_t = 0.5
		for c3: Variant in clones():
			_lure(c3)      # 离花影比离我近的野怪改追它（我冲开 / 换位之后也要重新比）
	_net_t -= dt
	if _net_t <= 0.0:
		_net_t = NET_GAP
		for c2: Variant in clones():
			var inf3: Array = _cl_info.get((c2 as Object).get_instance_id(), [])
			if inf3.is_empty():
				continue
			if (c2 as Node3D).global_position.distance_to(inf3[2]) > 0.2:
				inf3[2] = (c2 as Node3D).global_position
				_send_clone(c2, 1)
				_st("net_pos")


func _clear_clones(fx: bool) -> void:
	for c: Variant in _clones:
		if is_instance_valid(c):
			if fx:
				(c as Node).call("scatter")
			else:
				(c as Node).call("clear")
			var inf: Array = _cl_info.get((c as Object).get_instance_id(), [])
			if not inf.is_empty():
				HeroFx.send(player, FX_CLONE, (c as Node3D).global_position, Vector3.FORWARD, 2.0 + 10.0 * float(inf[0]))
	_clones.clear()
	_cl_info.clear()


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _fin.is_empty():
		return false
	var air := player.air
	if possessing():
		# 出窍中：E / R 从花影放（身子不动、不出招式）
		match i:
			0:
				_e_cast(aw)
				return true
			3:
				if aw:
					return false      # 终结技要本人放：先回神
				_r_cast(false)
				return true
		return false
	match i:
		0:
			return air.kit_move("fd37_ae" if aw else "fd37_e", near_target(E_RANGE + 2.0), false, false)
		1:
			return air.kit_move("fd37_az" if aw else "fd37_z", near_target(14.0), false, false)
		2:
			return air.kit_move("fd37_aq" if aw else "fd37_q", null, false, false)
		3:
			if aw:
				return air.kit_move("fd37_ar", near_target(12.0), false, false)
			return air.kit_move("fd37_r", near_target(14.0), false, false)
	return false


## 出窍中：再按 Q = 遁影（身子到花影那里）；Z 不用
func press(i: int) -> void:
	if possessing() and _fruit_on():
		if i == 2:
			_poss_end("swap")
			return
		if i == 1:
			_deny()
			return
	super.press(i)


func skill_ready(i: int) -> bool:
	if possessing() and i == 1:
		return false
	if possessing() and i == 2:
		return true
	return super.skill_ready(i)


func touch_text(i: int) -> String:
	if possessing() and i == 2:
		return "遁"
	return super.touch_text(i)


## 触屏「闪」出窍中写「回」
func btn_text(id: String) -> String:
	if id == "dash" and possessing():
		return "回"
	return ""


## 闪现：出窍中 = 回神（不扣闪现次数）
func blink_press() -> bool:
	if possessing():
		_poss_end("blink")
		return true
	return false


## 出窍中身子钉住（空中也悬着）
func drive_move(_dt: float, _want: Vector3) -> Variant:
	if possessing():
		return Vector3.ZERO
	return null


## 镜头：出窍中取景中心交给花影（平滑滑过去 / 滑回来，不切）
func cam_req() -> Dictionary:
	if possessing():
		var c: Variant = _poss.get("c")
		if c != null and is_instance_valid(c):
			return {"follow": c, "dist": 0.9, "lag": 0.15, "rate": 7.0}
	return {}


## 出窍中（不是双生花）：身上的花茧（第 17 位 → 远端 look.set_form）
func net_bits() -> int:
	return FORM_FLAG if possessing() and not bool(_poss.get("twin", false)) else 0


## 受击：结茧的身子伤害 ×1.5、强制回神
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if not possessing():
		return {}
	var twin := bool(_poss.get("twin", false))
	_poss_end("hurt")
	if twin:
		return {}
	var one := info.duplicate()
	one["dmg"] = float(one.get("dmg", 0.0)) * COCOON_K
	_st("cocoon_hit")
	return {"info": one}


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_e_cast(false)
		"ae":
			_e_cast(true)
		"z":
			_z_cast()
		"az":
			_az_cast()
		"q":
			_q_cast(false)
		"aq":
			_q_cast(true)
		"r":
			_r_cast(false)
		"ar":
			_fin_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return FdBody.of(player.hero)


func _warp(to_feet: Vector3, face: Vector3) -> void:
	var old := player.global_position
	to_feet.y = maxf(to_feet.y, floor_y(to_feet))
	player.global_position = to_feet
	player.velocity = Vector3.ZERO
	player.cam.warp_follow(old - to_feet)
	var f := Vector3(face.x, 0.0, face.z)
	if f.length_squared() > 1e-4:
		player.air.face_yaw = atan2(-f.x, -f.z)
		player.air.has_face = true


## 离 p 最近的敌人（照招用：花影朝它最近的敌人放）
func _near_to(p: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e) or Proj.hidden(e):
			continue
		var d := Proj.aim_of(e).distance_to(p) - Proj.body_r(e)
		if d < bd:
			bd = d
			best = e
	return best


## 一扇：from 朝 dir，range / 半角；caps = 这一招每人已经吃了多少（同一人封顶 cap）。返回打中几个
func _fan(from: Vector3, dir: Vector3, u: float, aw: bool, dark: bool, caps: Dictionary, cap := 0.0) -> int:
	var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var ff := Vector2(f.x, f.z).normalized()
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var d := Proj.aim_of(e) - from
		if d.length() > E_RANGE + Proj.body_r(e):
			continue
		var dd := Vector2(d.x, d.z)
		if dd.length() > 1.2 and absf(ff.angle_to(dd.normalized())) > E_HALF + 0.08:
			continue
		var uu := u
		var key := e.get_instance_id()
		if cap > 0.0:
			uu = minf(u, cap - float(caps.get(key, 0.0)))
			if uu <= 0.001:
				continue
		if _hit_one(e, {"dmg": units(uu), "kb": 4.0, "stun": 0.35, "pstun": 0.25, "heavy": false, "dir": (d.normalized() + Vector3.UP * 0.1).normalized(),
				"contact": Proj.aim_of(e)}) >= 0:
			caps[key] = float(caps.get(key, 0.0)) + uu
			n += 1
	FdFx.blade(from, f, E_RANGE, E_HALF, aw, dark)
	HeroFx.send(player, FX_BLADE, from, f * E_RANGE, (1.0 if dark else 0.0) + (1000.0 if aw else 0.0))
	return n


## 花影照招的方向：朝它最近的敌人，没有就朝它面前
func _clone_dir(c: Node3D) -> Vector3:
	var cc := c.call("center") as Vector3
	var t := _near_to(cc, 14.0)
	if t != null:
		return Proj.aim_of(t) - cc
	return c.call("face_dir") as Vector3


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	FdFx.burst(player.center(), 30, aw, 6.0, 0.6)
	Vfx.space_ring(player.center(), 2.0, FdFx.pal(aw)["acc"], 0.45, 0.04)
	if player.hero != null:
		FdFx.ink_ghost(player.hero, aw, 0.6, 0.5)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	FdFx.burst(player.center(), 30, _look_aw(), 6.0, 0.6)


# ---------- E 飞花刃 / 觉醒 E 漫天飞花 ----------

func _e_cast(aw: bool) -> void:
	var caps := {}
	_e_wave(aw, caps, 0)
	if aw:
		for k in range(1, AE_N):
			_fans.append([AE_GAP * float(k), k, _gen, caps])


## 一阵：本体（出窍中 = 花影全额）+ 每个花影照放
func _e_wave(aw: bool, caps: Dictionary, k: int) -> void:
	var u := AE_U if aw else E_U
	var cap := AE_CAP if aw else 0.0
	var hit := 0
	if possessing():
		var pc: Node3D = _poss["c"]
		if is_instance_valid(pc):
			hit += _fan(pc.call("center"), _clone_dir(pc), u, aw, false, caps, cap)
			pc.call("cast_flash")
			_send_clone(pc, 3)
		if bool(_poss.get("twin", false)):
			hit += _fan(player.center(), aim_dir(near_target(E_RANGE + 2.0)), u * MIRROR_K, aw, true, caps, cap)
			mirror_n += 1
	else:
		var fwd := aim_dir(near_target(E_RANGE + 2.0))
		hit += _fan(player.center(), fwd, u, aw, false, caps, cap)
		for c: Variant in clones():
			hit += _fan((c as Node3D).call("center"), _clone_dir(c), u * MIRROR_K, aw, true, caps, cap)
			(c as Node).call("cast_flash")
			_send_clone(c, 3)
			mirror_n += 1
			_st("mirror")
	if hit > 0:
		player.cam.add_trauma(0.1)
	_st("fan")
	if k == 0:
		player.cam.fov_punch(3.0)


func _tick_fans(dt: float) -> void:
	for e: Array in _fans.duplicate():
		e[0] = float(e[0]) - dt
		if float(e[0]) > 0.0:
			continue
		_fans.erase(e)
		if int(e[2]) != _gen:
			continue
		_e_wave(true, e[3], int(e[1]))


# ---------- Z 遁影 / 觉醒 Z 花影千幻 ----------

func _z_cast() -> void:
	var c := _clone()
	var aw := false
	if c != null:
		# 换位
		var me := player.global_position
		var cp := c.global_position
		var my_face := FdFx.facing_of(player)
		var a := player.center()
		var b := (c.call("center") as Vector3)
		_warp(cp, c.call("face_dir"))
		c.global_position = me
		c.call("set_face", my_face, true)
		c.call("cast_flash")
		_send_clone(c, 1)
		var n := hit_area(a, Z_R, {"dmg": units(Z_U), "kb": 4.0, "stun": 0.3, "pstun": 0.22, "heavy": false})
		n += hit_area(b, Z_R, {"dmg": units(Z_U), "kb": 4.0, "stun": 0.3, "pstun": 0.22, "heavy": false})
		FdFx.swap(a, b, aw)
		HeroFx.send(player, FX_SWAP, a, b - a, 0.0)
		player.cam.fov_punch(4.0)
		player.cam.add_trauma(0.12)
		_st("swap")
		if n > 0:
			_st("swap_hit")
		return
	# 没花影：原地留一个，往前（有目标朝目标）冲出去
	var t := near_target(14.0)
	var face := FdFx.facing_of(player)
	_spawn_clone(player.global_position, face, CLONE_LIFE, aw)
	var dir := aim_dir(t)
	var dist := Z_DASH
	if t != null:
		dist = clampf(Proj.aim_of(t).distance_to(player.center()) - 2.0, 2.0, Z_DASH)
	_dash = {"dir": dir, "left": dist, "t": 0.0, "gen": _gen, "from": player.center(), "feet": player.global_position, "dist": dist}
	FdFx.dash(player.center(), player.center() + dir * dist, aw)
	HeroFx.send(player, FX_DASH, player.center(), dir * dist, 0.0)
	Sfx.play("elem_petal_cast", -6.0, 1.00)
	_st("dash")


func _tick_dash(dt: float) -> void:
	if _dash.is_empty():
		return
	var air := player.air
	if int(_dash["gen"]) != _gen:
		_dash = {}
		return
	var feet: Vector3 = _dash["feet"]
	var dir: Vector3 = _dash["dir"]
	var dist := float(_dash["dist"])
	if air.state != air.A.ATTACK or air.move_id != "fd37_z":
		# 招式先收了（帧率低时一帧 0.1 秒多，0.2 秒的冲刺来不及走完）：正常收招就把剩下的路一次补齐，挨打 / 被打断才作废
		if air.state == air.A.IDLE and (player.global_position - feet).dot(dir) < dist - 0.05:
			_snap_to(feet + dir * dist)
			_lure_t = 0.0
			_st("dash_snap")
		_dash = {}
		return
	# 按真实走了多远算（PvP 实测：负载高时 7~10 帧/秒，第一版按「这一帧该走多少」记账，最后一帧算出来的那一大步
	# 当帧就把速度清零了、根本没走 —— 换位那一步本体只冲了 1 米，两团花都没够着他）
	var moved := (player.global_position - feet).dot(dir)
	if moved >= dist - 0.05:
		if moved > dist + 0.05:
			player.global_position -= dir * (moved - dist)
		air.drive_vel = Vector3.ZERO
		_dash = {}
		_lure_t = 0.0
		return
	_dash["left"] = dist - moved
	# 招式还剩多久：快收招了还没冲完（帧率低）就提速；最后一帧（剩 < 0.06 秒）直接补齐 —— 收招那一刻人已经在终点（走查在收招瞬间量位移）
	var rem := float((air.get("_atk") as Dictionary).get("end", 0.32)) - 0.02 - float(air.get("_t"))
	if rem < 0.06:
		_snap_to(feet + dir * dist)
		air.drive_vel = Vector3.ZERO
		_dash = {}
		_lure_t = 0.0
		_st("dash_snap")
		return
	air.drive_vel = dir * maxf(Z_DASH / Z_DASH_T, (dist - moved) / rem)


## 冲刺补齐用：人直接放到 feet（不低于地面）
func _snap_to(feet: Vector3) -> void:
	feet.y = maxf(feet.y, floor_y(feet) + 0.1)
	player.global_position = feet


func _az_cast() -> void:
	var t := near_target(14.0)
	var c := Proj.aim_of(t) if t != null else player.center() + aim_dir() * 6.0
	var me_feet := player.global_position
	var to_me := player.center() - c
	to_me.y = 0.0
	to_me = to_me.normalized() if to_me.length_squared() > 1e-4 else -aim_dir()
	# 三个花影：他背后一个（从我看过去的另一边 / 有朝向按朝向）+ 两侧各一个
	var back := -to_me
	if t != null and t.get("visual") is Node3D:
		back = -FdFx.facing_of(t)
	var made: Array = []
	for k in 3:
		var d := back.rotated(Vector3.UP, TAU * float(k) / 3.0)
		var p := c + d * AZ_RING - _c_off()
		var cl := _spawn_clone(p, c - p, CLONE_LIFE, true)
		if cl != null:
			made.append(cl)
	if made.is_empty():
		return
	# 换到他背后那个：我去那儿，它来我这儿
	var bk: Node3D = made[0]
	var a := player.center()
	var bp := bk.global_position
	_warp(bp, c - (bp + _c_off()))
	bk.global_position = me_feet
	bk.call("set_face", c - me_feet, true)
	_send_clone(bk, 1)
	FdFx.swap(a, player.center(), true)
	HeroFx.send(player, FX_SWAP, a, player.center() - a, 1000.0)
	# 另外两个：各炸一团花
	for k in range(1, made.size()):
		var o: Node3D = made[k]
		var oc := o.call("center") as Vector3
		hit_area(oc, AZ_RING + 0.7, {"dmg": units(AZ_U), "kb": 5.0, "stun": 0.4, "pstun": 0.3, "heavy": false})      # 半径 = 圈半径 + 0.7：围着的那个人一定在两团花里（PvP 实测：等于圈半径时只吃到一团）
		FdFx.burst(oc, 30, true, 7.0, 0.5)
		Vfx.space_ring(oc, 1.8, FdFx.pal(true)["acc"], 0.4, 0.05)
		HeroFx.send(player, FX_BURST, oc, Vector3.UP, AZ_RING + 0.7 + 1000.0)
		o.call("scatter")
	player.cam.fov_punch(5.0)
	player.cam.add_trauma(0.18)
	_st("az")


# ---------- Q 花影出窍 / 觉醒 Q 双生花 ----------

func _q_cast(aw: bool) -> void:
	var c := _clone()
	if c == null:
		var f := FdFx.facing_of(player)
		c = _spawn_clone(player.global_position + f * 1.6, f, CTRL_T + 1.0, aw)
	if c == null:
		return
	c.set("ctrl", true)
	c.set("vel", Vector3.ZERO)
	_poss = {"c": c, "t": AQ_CTRL_T if aw else CTRL_T, "twin": aw, "aw": aw, "gen": _gen}
	if not aw:
		Look.set_form(player.hero, true, _look_aw())
	FdFx.burst(player.center(), 24, aw, 4.0, 0.6)
	FdFx.stream(player.center(), c.call("center"), aw, 2.0, 2.0)
	Sfx.play("elem_petal_cast", -6.0, 0.94)
	_st("poss")


## 出窍结束：why = time / blink（回神）· hurt（身子挨打）· swap（再按 Q 遁到花影处）· lost（花影散了）· end（传承结束）
func _poss_end(why: String) -> void:
	if _poss.is_empty():
		return
	var c: Variant = _poss.get("c")
	var twin := bool(_poss.get("twin", false))
	_poss = {}
	if not twin and player.hero != null:
		Look.set_form(player.hero, false, false)
	if c != null and is_instance_valid(c):
		(c as Node).set("ctrl", false)
		(c as Node).set("vel", Vector3.ZERO)
		if why == "swap":
			var a := player.center()
			var b := (c as Node3D).call("center") as Vector3
			_warp((c as Node3D).global_position, (c as Node3D).call("face_dir"))
			FdFx.swap(a, b, twin)
			HeroFx.send(player, FX_SWAP, a, b - a, 1000.0 if twin else 0.0)
			(c as Node).call("scatter")
		elif why != "end":
			(c as Node).set("age", 0.0)
			(c as Node).set("life", DECOY_T)      # 回神：花影留下当诱饵
	if why != "end":
		if twin:
			cds_aw[2] = AQ_CD
		else:
			cds[2] = Q_CD
	if _arrow != null and is_instance_valid(_arrow):
		_arrow.visible = false
	_st("poss_" + why)


func _tick_poss(dt: float) -> void:
	if _poss.is_empty():
		return
	var c: Variant = _poss.get("c")
	if c == null or not is_instance_valid(c) or int(_poss["gen"]) != _gen:
		_poss_end("lost")
		return
	_poss["t"] = float(_poss["t"]) - dt
	if float(_poss["t"]) <= 0.0:
		_poss_end("time")
		return
	var cl := c as Node3D
	var want := stick_dir(false) * POSS_SPD
	var v: Vector3 = (cl.get("vel") as Vector3).move_toward(want, POSS_ACC * dt)
	var from := cl.global_position + Vector3.UP * 0.8
	var to := from + v * dt
	# 地形照挡（射线），人穿得过
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to + v.normalized() * 0.35 if v.length_squared() > 0.01 else to, player.collision_mask)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		v -= n * v.dot(n)
		to = from + v * dt
	var feet := to - Vector3.UP * 0.8
	feet.y = maxf(feet.y, floor_y(feet))
	# 离身子最远 CLONE_MAX 米
	var off := feet - player.global_position
	if off.length() > CLONE_MAX:
		feet = player.global_position + off.normalized() * CLONE_MAX
	cl.global_position = feet
	cl.set("vel", v)
	if Vector2(v.x, v.z).length() > 1.0:
		cl.call("set_face", v)
	else:
		cl.call("set_face", player.cam.flat_forward())
	_tick_arrow()


## 屏幕边上一个小箭头指着身子（身子在画面里就标在身子上，出画就贴边）
func _tick_arrow() -> void:
	if _hud == null or not is_instance_valid(_hud):
		_hud = CanvasLayer.new()
		_hud.layer = 4
		_hud.name = "FdHud"
		add_child(_hud)
		_arrow = Label.new()
		if Vfx.font != null:
			_arrow.add_theme_font_override("font", Vfx.font)
		_arrow.add_theme_font_size_override("font_size", 24)
		_arrow.add_theme_color_override("font_color", Color(1.0, 0.86, 0.9))
		_arrow.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.05, 0.9))
		_arrow.add_theme_constant_override("outline_size", 6)
		_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud.add_child(_arrow)
	var cam := player.get_viewport().get_camera_3d()
	if cam == null:
		return
	var vs := player.get_viewport().get_visible_rect().size
	var bc := player.center() + Vector3.UP * 1.2
	var far := player.center().distance_to((_poss["c"] as Node3D).global_position) > 6.0
	_arrow.visible = far
	if not far:
		return
	var sp := cam.unproject_position(bc)
	var behind := cam.is_position_behind(bc)
	# 安全区：顶上一排图标下面、底下修为条 / 左下摇杆 / 右边技能键都让开
	var lo := Vector2(vs.x * 0.22, vs.y * 0.16)
	var hi := Vector2(vs.x * 0.68, vs.y * 0.72)
	var inside := not behind and sp.x > lo.x and sp.x < hi.x and sp.y > lo.y and sp.y < hi.y
	if inside:
		_arrow.text = "▼ 本体"
		_arrow.position = sp - Vector2(36.0, 30.0)
	else:
		var c := (lo + hi) * 0.5
		var d := (sp - c) * (-1.0 if behind else 1.0)
		if d.length_squared() < 1.0:
			d = Vector2(0.0, 1.0)
		var half := (hi - lo) * 0.5
		var k := minf(half.x / maxf(absf(d.x), 1e-3), half.y / maxf(absf(d.y), 1e-3))
		var p := c + d * k
		_arrow.text = ("◀" if d.x < -absf(d.y) else ("▶" if d.x > absf(d.y) else ("▲" if d.y < 0.0 else "▼"))) + " 本体"
		_arrow.position = p - Vector2(36.0, 14.0)


func arrow_shown() -> bool:
	return _arrow != null and is_instance_valid(_arrow) and _arrow.visible


# ---------- R 落花如雨 ----------

func _r_cast(_aw: bool) -> void:
	var aw := false
	var centers: Array = []
	var line: Array = []
	if possessing():
		var pc: Node3D = _poss["c"]
		centers.append(pc.call("center"))
		if bool(_poss.get("twin", false)):
			centers.append(player.center())
		line = [player.center(), pc.call("center")]
		pc.call("cast_flash")
		_send_clone(pc, 3)
	else:
		centers.append(player.center())
		var cs := clones()
		if cs.is_empty():
			_spawn_clone(player.global_position, FdFx.facing_of(player), CLONE_LIFE, aw)      # 顺手留一个花影
		else:
			var c: Node3D = cs[0]
			centers.append(c.call("center"))
			line = [player.center(), c.call("center")]
			c.call("cast_flash")
			_send_clone(c, 3)
			mirror_n += 1
			_st("mirror")
	for p: Vector3 in centers:
		FdFx.rain_warn(p, R_R, R_WARN, aw)
		HeroFx.send(player, FX_RAIN, p, Vector3.UP, rain_roll(R_R, R_WARN, aw))
	if not line.is_empty():
		HeroFx.send(player, FX_LINE, line[0], (line[1] as Vector3) - (line[0] as Vector3), R_WARN)
	_rains.append([R_WARN, centers, line, aw, _gen])
	Sfx.play("elem_petal_cast", -10.0, 0.91)
	_st("rain")


static func rain_roll(r: float, warn: float, aw: bool) -> float:
	return floorf(r * 10.0 + 0.5) + 100.0 * floorf(warn * 10.0 + 0.5) + (1000.0 if aw else 0.0)


func _tick_rains(dt: float) -> void:
	for e: Array in _rains.duplicate():
		e[0] = float(e[0]) - dt
		if float(e[0]) > 0.0:
			continue
		_rains.erase(e)
		if int(e[4]) != _gen:
			continue
		var caps := {}
		var aw := bool(e[3])
		var n := 0
		for p: Vector3 in e[1]:
			n += _area_cap(p, R_R + 0.5, R_U, caps, R_CAP, {"kb": 5.0, "stun": 0.5, "pstun": 0.35, "launch": "up"})
			FdFx.rain_fall(p, R_R, aw)
			blast(Vector3(p.x, floor_y(p), p.z), 1.6, 0.35)      # 花雨砸地：浅坑（平时的招半径减半，手册第六条）
		var line: Array = e[2]
		if not line.is_empty():
			var a: Vector3 = line[0]
			var b: Vector3 = line[1]
			n += _line_cap(a, b, R_LINE_W, R_LINE_U, caps, R_CAP)
			FdFx.stream(a, b, aw, 3.0, 1.5, 0.4, 0.8)
			_line_warps(a, b, aw)
		player.cam.add_trauma(0.25)
		if n > 0:
			Combat.hitstop(0.04, 0.03)
			_st("rain_hit", n)


## 花瀑那一道：沿线每 4 米一圈立着的波动
func _line_warps(a: Vector3, b: Vector3, aw: bool) -> void:
	var d := b - a
	var n := int(clampf(d.length() / (8.0 if Vfx.lite else 4.0), 1.0, 6.0))
	for i in n:
		var p := a.lerp(b, (float(i) + 0.5) / float(n))
		CgFx.ring_warp(p, d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD, 1.4, FdFx.pal(aw)["mid"], 0.35, 0.04)


func _area_cap(c: Vector3, r: float, u: float, caps: Dictionary, cap: float, extra: Dictionary) -> int:
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - c
		if Vector2(d.x, d.z).length() > r + Proj.body_r(e) or absf(d.y) > r + 2.0:
			continue
		var key := e.get_instance_id()
		var uu := minf(u, cap - float(caps.get(key, 0.0)))
		if uu <= 0.001:
			continue
		var info := {"dmg": units(uu), "heavy": false, "dir": (d.normalized() if d.length_squared() > 0.01 else Vector3.UP), "contact": ec}
		info.merge(extra, true)
		if _hit_one(e, info) >= 0:
			caps[key] = float(caps.get(key, 0.0)) + uu
			n += 1
	return n


func _line_cap(a: Vector3, b: Vector3, w: float, u: float, caps: Dictionary, cap: float) -> int:
	var n := 0
	var d := b - a
	var l := d.length()
	if l < 0.5:
		return 0
	var dn := d / l
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var along := (ec - a).dot(dn)
		if along < 0.0 or along > l:
			continue
		if ((ec - a) - dn * along).length() > w + Proj.body_r(e):
			continue
		var key := e.get_instance_id()
		var uu := minf(u, cap - float(caps.get(key, 0.0)))
		if uu <= 0.001:
			continue
		if _hit_one(e, {"dmg": units(uu), "kb": 2.0, "stun": 0.3, "pstun": 0.2, "heavy": false, "dir": Vector3.UP, "contact": ec}) >= 0:
			caps[key] = float(caps.get(key, 0.0)) + uu
			n += 1
	return n


# ---------- 觉醒 R 花葬（终结）----------

func _fin_begin() -> void:
	var t := near_target(12.0)
	var c := Proj.aim_of(t) if t != null else player.center() + aim_dir() * 4.0
	var to_me := player.center() - c
	to_me.y = 0.0
	to_me = to_me.normalized() if to_me.length_squared() > 1e-4 else -aim_dir()
	var pts: Array = []
	for k in AR_N:
		pts.append(c + to_me.rotated(Vector3.UP, TAU * float(k) / float(AR_N)) * AR_RING)
	var cls: Array = []
	for k in range(1, AR_N):
		var p: Vector3 = pts[k]
		var cl := _spawn_clone(p - _c_off(), c - p, 3.0, true)
		cls.append(cl)
	for p2: Vector3 in pts:
		FdFx.rain_warn(p2, 0.9, AR_SET, true)
		HeroFx.send(player, FX_RAIN, p2, Vector3.UP, rain_roll(0.9, AR_SET, true))
	_fin = {"t": 0.0, "c": c, "pts": pts, "cls": cls, "k": 0, "tomb": false, "done": false, "gen": _gen, "tgt": weakref(t) if t != null else null}
	Sfx.fin("feihua_dunying", AR_SET + AR_GAP * float(AR_N) + AR_GATHER)
	_st("fin")


func _tick_fin(dt: float) -> void:
	if _fin.is_empty():
		return
	if int(_fin["gen"]) != _gen or player.dead:
		_fin = {}
		return
	_fin["t"] = float(_fin["t"]) + dt
	var t := float(_fin["t"])
	var c: Vector3 = _fin["c"]
	var w: Variant = _fin.get("tgt")
	if w is WeakRef:
		var tg: Variant = (w as WeakRef).get_ref()
		if tg != null and is_instance_valid(tg) and Proj.alive(tg as Node3D):
			c = Proj.aim_of(tg as Node3D)
			_fin["c"] = c
	var pts: Array = _fin["pts"]
	if t >= AR_SET * 0.5 and not bool(_fin.get("placed", false)):
		_fin["placed"] = true
		var p0: Vector3 = pts[0]
		var a := player.center()
		_warp(p0 - _c_off(), c - p0)
		FdFx.swap(a, player.center(), true)
	var k := int(_fin["k"])
	if k < AR_N and t >= AR_SET + AR_GAP * float(k):
		var p: Vector3 = pts[k]
		var dir := c - p
		hit_area(c, 2.2, {"dmg": units(AR_U), "kb": 1.5, "stun": 0.6, "pstun": 0.4, "heavy": false, "dir": dir.normalized() if dir.length_squared() > 0.01 else Vector3.UP})
		FdFx.ink_cut(c - dir.normalized() * 0.4, dir, true)
		HeroFx.send(player, FX_CUT, c - dir.normalized() * 0.4, dir, 1000.0)
		var g0 := Vector3(p.x, floor_y(p), p.z)
		trench(g0, g0.lerp(Vector3(c.x, floor_y(c), c.z), 0.85), 0.9, 0.35)      # 四面斩进去：地上四道犁痕
		if k > 0:
			var cl: Variant = (_fin["cls"] as Array)[k - 1]
			if cl != null and is_instance_valid(cl):
				(cl as Node).call("cast_flash")
		player.cam.add_trauma(0.15)
		Sfx.play("elem_petal_cast", -6.0, 1.09)
		_fin["k"] = k + 1
		_st("fin_cut")
	if k >= AR_N and not bool(_fin["tomb"]) and t >= AR_SET + AR_GAP * float(AR_N) + 0.05:
		_fin["tomb"] = true
		FdFx.tomb(c, true, AR_GATHER)
		HeroFx.send(player, FX_TOMB, c, Vector3.UP, AR_GATHER + 1000.0)
	if bool(_fin["tomb"]) and not bool(_fin["done"]) and t >= AR_SET + AR_GAP * float(AR_N) + 0.05 + AR_GATHER:
		_fin["done"] = true
		var n := hit_area(c, AR_TOMB_R, {"dmg": units(AR_TOMB_U), "kb": 14.0, "stun": 1.0, "pstun": 0.8, "heavy": true, "brk": true, "launch": "up"})
		for cl2: Variant in _fin["cls"]:
			if cl2 != null and is_instance_valid(cl2):
				(cl2 as Node).call("scatter")
		FdFx.manga(c, 0.32, "花葬")
		blast(Vector3(c.x, floor_y(c), c.z), 2.6, 0.9)
		Combat.hitstop(0.1, 0.05)
		player.cam.slam(0.6)
		player.cam.impact(0.35)
		player.cam.add_trauma(0.6)
		Sfx.play("fist_boom", -3.0, 0.9)
		_st("fin_hit" if n > 0 else "fin_miss")
		finish_all()


func finishing() -> bool:
	return not _fin.is_empty()


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_tick_poss(dt)
	_tick_clones(dt)
	_tick_dash(dt)
	_tick_fans(dt)
	_tick_rains(dt)
	_tick_fin(dt)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_poss_end("end")
	_reset_state()
	_clear_clones(true)
	if _hud != null and is_instance_valid(_hud):
		_hud.queue_free()
		_hud = null
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _reset_state() -> void:
	_poss = {}
	_dash = {}
	_rains.clear()
	_fans.clear()
	_fin = {}


## 走查：状态清干净（花影收掉、冷却清）
func fd_reset() -> void:
	_poss_end("end")
	_reset_state()
	_clear_clones(false)
	mirror_n = 0
	for i in 4:
		cds[i] = 0.0
		cds_aw[i] = 0.0


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 FdFx 函数）----------

static func _puppet_at(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var best: Node3D = null
	var bd := r
	for n in Vfx.root.get_tree().get_nodes_in_group("remote_players"):
		var e := n as Node3D
		if e == null or not is_instance_valid(e):
			continue
		var d := e.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = e
	return best


static func _rclones() -> Dictionary:
	if not Vfx.root.has_meta("fd_rcl"):
		Vfx.root.set_meta("fd_rcl", {})
	return Vfx.root.get_meta("fd_rcl") as Dictionary


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not FdFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			FdFx.burst(pos, 30, aw, 6.0, 0.6)
		FX_END:
			FdFx.burst(pos, 16, false, 4.0, 0.5)
		FX_CLONE:
			var op := int(fmod(v, 10.0))
			var id := int(v / 10.0)
			var reg := _rclones()
			var cur: Variant = reg.get(id)
			var have := cur != null and is_instance_valid(cur) and bool((cur as Node).call("is_alive"))
			match op:
				0:
					if have:
						(cur as Node).call("scatter")
					var pp := _puppet_at(pos, 16.0)
					var src: Node3D = (pp.get("hero") as Node3D) if pp != null and pp.get("hero") is Node3D else null
					if src == null:
						FdFx.burst(pos + Vector3.UP, 20, aw, 5.0, 0.5)
						reg.erase(id)
						return
					var cl := FdClone.make(src, aw, 12.0, pos, dir, (pp.call("center") as Vector3) - pp.global_position, true, id)
					if cl != null:
						reg[id] = cl
				1:
					if have:
						(cur as Node).call("net_move", pos, dir)
				2:
					if have:
						(cur as Node).call("scatter")
					reg.erase(id)
				3:
					if have:
						(cur as Node).call("cast_flash")
		FX_BLADE:
			FdFx.blade(pos, dir, dir.length(), E_HALF, aw, v >= 0.5)
		FX_SWAP:
			FdFx.swap(pos, pos + dir, aw)
		FX_RAIN:
			# roll = 半径 × 10 + 100 × (预警秒 × 10) + 1000 × 觉醒
			var wsec := floorf(v / 100.0) * 0.1
			var r := fmod(v, 100.0) * 0.1
			FdFx.rain_warn(pos, r, wsec, aw)
			if r >= 2.0:
				var tw := Vfx.root.create_tween()
				tw.tween_interval(maxf(wsec, 0.05))
				tw.tween_callback(func() -> void:
					if FdFx.ok():
						FdFx.rain_fall(pos, r, aw))
		FX_LINE:
			var tw2 := Vfx.root.create_tween()
			tw2.tween_interval(maxf(v, 0.05))
			tw2.tween_callback(func() -> void:
				if FdFx.ok():
					FdFx.stream(pos, pos + dir, aw, 3.0, 1.5, 0.4, 0.8))
		FX_TOMB:
			FdFx.tomb(pos, aw, maxf(v, 0.1))
		FX_DASH:
			FdFx.dash(pos, pos + dir, aw)
		FX_BURST:
			FdFx.burst(pos, 30, aw, 7.0, 0.5)
			Vfx.space_ring(pos, 1.8, FdFx.pal(aw)["acc"], 0.4, 0.05)
		FX_CUT:
			FdFx.ink_cut(pos, dir, aw)


## 预热：花瓣两种形状 × 两套配色、花影 / 花茧 / 残影、MultiMesh 变体
static func warm_nodes() -> Array:
	return FdFx.warm_nodes()
