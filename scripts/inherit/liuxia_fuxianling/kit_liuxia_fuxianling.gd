extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「流霞缚仙绫」的技能脚本（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/liuxia_fuxianling/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 LiuxiaFuxianlingKit），air_melee._layer_moves = def_liuxia_fuxianling.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里甩绫 / 射索 / 起旋 / 起舞 / 张开九绫；之后的判定（绫索飞行、旋身三下、
## 绫舞一路扫 + 拖人、捆仙索吊起砸下、天女散花三段）都在 _tick 里按时间 / 位置算。绫带画面在 lf_ribbon.gd，缚的绫圈 lf_mark.gd，外形 lf_body.gd。
##
## 核心规则「缚」：绫带打中（_ribbon_hit，被护体挡住不算）叠一层（BIND_LIFE 秒没新层就散），叠到两层 = 定身（这一下的硬直拉长到
## ROOT_T / 真人 ROOT_PT，之后 ROOT_IMM 秒不再定）。Z 打到身上有缚的人 = 一把拽到身前 Z_TO 米。被缚的真人闪现（木偶一帧跳 ≥ 2.5 米）= 挣掉一层。
## 独有 3C「御绫飞天」：空战里长按疾行 + 有方向 = 惯性滑翔（drive_move）：只能往前飞、转向角速度 G_TURN、俯冲加速 / 爬升减速 / 平飞回到巡航、
## 夹在 G_MIN ~ G_MAX；贴地自动拉平；cam_req 按速度拉远放宽视野、按转向侧倾、取景中心慢半拍；net_bits 第 17 位 = 滑翔中（远端绫带展成翼）。
## 延时的东西认 _gen；号段 1210~1239。故意不写 class_name。

const Def := preload("res://scripts/inherit/liuxia_fuxianling/def_liuxia_fuxianling.gd")
const Look := preload("res://scripts/inherit/liuxia_fuxianling/look_liuxia_fuxianling.gd")
const LfRibbon := preload("res://scripts/inherit/liuxia_fuxianling/lf_ribbon.gd")
const LfMark := preload("res://scripts/inherit/liuxia_fuxianling/lf_mark.gd")
const LfBody := preload("res://scripts/inherit/liuxia_fuxianling/lf_body.gd")
const LfFx := preload("res://scripts/inherit/liuxia_fuxianling/lf_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1210
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒
const FX_END := FX0 + 1       # 散去：pos 人
const FX_LASH := FX0 + 2      # 绫鞭：pos 出手点，dir = 方向 × 长度，roll = 侧摆 + 1（0 / 1 / 2）+ 1000 × 觉醒
const FX_ROPE := FX0 + 3      # 缚仙索：pos 出手点，dir = 终点 − 出手点，roll = 0 射中 · 1 拽 · 2 吊 · 3 射空 · 4 出手（往前伸的绫，射中时收掉）+ 1000 × 觉醒
const FX_WHIRL := FX0 + 4     # 流霞旋：pos 人，roll = 秒数 × 10 + 100 × 半径 + 1000 × 觉醒
const FX_DANCE := FX0 + 5     # 飞天绫舞：pos 起点，dir = 终点 − 起点，roll = 秒数 + 1000 × 觉醒
const FX_BIND := FX0 + 6      # 缚层数：pos 目标，roll = 层数（9 = 挣掉一层）+ 1000 × 觉醒
const FX_SKY := FX0 + 7       # 天女散花：pos 圈心（地面），roll = 蓄力秒
const FX_RWIND := FX0 + 8     # 飞天绫舞的蓄势（0.35 秒前摇，读招）：pos 人，dir = 朝向，roll = 秒数

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const BIND_LIFE := 4.0
const ROOT_T := 1.0
const ROOT_PT := 0.6
const ROOT_IMM := 2.0
const SLIP_V := 28.0          # 被缚的真人木偶连续几帧都快过这个速度（米/秒），一口气挪了 SLIP_D 米 = 闪现了：挣掉一层
const SLIP_D := 5.0           # （木偶是插值滑过去的，不会一帧跳。疾行 19.8 米/秒、重击击飞 ≤ 22 不会误判；闪现 8 米的木偶 40 米/秒以上。
                              #  12-02 PvP 实测：按时间窗量，隐藏窗口低帧时一帧就超过窗口，判不出来 —— 改成按速度）
const SLIP_QUIET := 0.6       # 我自己拽 / 拖他（击退最快 ~33 米/秒）之后这么久不判
const E_U := 0.5
const E_LEN := 11.0
const E_W := 1.2
const AE_U := 0.4
const AE_CAP := 1.0
const AE_STEP := 0.17
const AE_ANG := 16.0
const Z_U := 0.4
const Z_PULL_U := 0.3
const Z_RANGE := 16.0
const Z_SPD := 40.0          # 12-02 PvP 实测 60 → 40：12 米时出手到缠中 0.14 + 0.29 ≈ 0.43 秒，闪现才躲得开（飞行中两边都画一条往前伸的绫）
const Z_W := 0.5
const Z_TO := 3.0
const Z_MISS := 0.4
const AZ_U := 0.55
const AZ_SLAM_U := 0.55
const AZ_LIFT := 5.0
const AZ_SPIN := 0.6
const Q_TU := 0.15
const Q_R := 4.5
const Q_T := 1.2
const AQ_TU := 0.18
const AQ_R := 6.5
const AQ_T := 1.8
const AQ_END_U := 0.3
const R_U := 0.75
const R_DRAG_U := 0.2
const R_LEN := 18.0
const R_T := 0.55
const R_W := 2.2
const R_GLIDE := 1.5
const R_WIND := 0.35          # 前摇（= def 的 lf7_r hit；12-02 PvP 实测 0.25 → 0.35）
const AR_U := 1.8
const AR_H := 6.0
const AR_R := 9.0
const AR_CHARGE := 1.0
const AR_PULL := 0.3
const AR_PULL_U := 0.05       # 拉进圈那一下的伤害（只为了命中包发得出去）
# 御绫飞天（DESIGN 第六节）
const G_MIN := 12.0
const G_MAX := 26.0
const G_CRUISE := 18.0
const G_START := 16.0
const G_TURN := 1.6
const G_DIVE := 12.0
const G_CLIMB := 9.0

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位上限）
const U := [[E_U, AE_CAP], [Z_U + Z_PULL_U, AZ_U + AZ_SLAM_U], [Q_TU * 3.0, AQ_TU * 4.0 + AQ_END_U], [R_U + R_DRAG_U, AR_U]]

var _bind := {}               # id → {"wr", "n", "t", "last"}
var _root := {}               # id → {"wr", "t", "pos"}
var _rimm := {}               # id → 定身免疫剩几秒
var _caps := {}
var _cast_n := 0
var _evs: Array = []          # 延时：[剩几秒, _gen, Callable]
var _rope := {}               # 缚仙索飞行中
var _miss_t := 0.0
var _r_aim := Vector3.ZERO    # 飞天绫舞的方向：蓄势开始那一刻定（12-02 PvP 实测：出招那一刻重新瞄会追着闪开的人）
var _spin := {}               # 流霞旋 / 霞光万丈
var _hangs: Array = []        # 捆仙索：吊着的
var _drags: Array = []        # 拽人：[wr, from, to, t, dur]
var _dance := {}              # 飞天绫舞
var _sky := {}                # 天女散花
# 御绫飞天
var _gl_on := false
var _gv := 0.0
var _gd := Vector3.FORWARD
var _gturn := 0.0
var _auto_glide := 0.0
var _pose_t := 0.0


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


func _stat_n(key: String) -> int:
	return int(stat.get(key, 0))


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _dance.is_empty() or not _sky.is_empty():
		return false
	if _miss_t > 0.0:
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("lf7_ae" if aw else "lf7_e", _tgt(E_LEN + 3.0), false, false)
		1:
			return air.kit_move("lf7_az" if aw else "lf7_z", _tgt(Z_RANGE + 2.0), false, false)
		2:
			return air.kit_move("lf7_aq" if aw else "lf7_q", _tgt(8.0), false, false)
		3:
			return air.kit_move("lf7_ar" if aw else "lf7_r", _tgt(R_LEN + 2.0), false, false)
	return false


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase == "start" and tag == "r":
		# 压迫六步的「蓄势」：绫带往两边张开成翼（也是给对面看的读招）
		var f := aim_dir(_tgt(R_LEN + 2.0))
		_r_aim = f
		LfFx.dance_windup(player.center(), f, R_WIND, false)
		HeroFx.send(player, FX_RWIND, player.center(), f, R_WIND)
		Sfx.play("elem_thread_cast", -7.0, 0.91)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_lash(0.0, 0.0, false, _new_cast("e"))
		"ae":
			var key := _new_cast("ae")
			_lash(-AE_ANG, -1.0, true, key)
			_after(AE_STEP, func() -> void: _lash(0.0, 0.0, true, key))
			_after(AE_STEP * 2.0, func() -> void: _lash(AE_ANG, 1.0, true, key))
		"z":
			_rope_cast(false)
		"az":
			_rope_cast(true)
		"q":
			_spin_begin(false)
		"aq":
			_spin_begin(true)
		"r":
			_dance_begin()
		"ar":
			_sky_begin()


# ---------- 小工具 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _hand() -> Vector3:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("hand_pos"):
		return (rig as Object).call("hand_pos")
	return player.center() + aim_dir() * 0.5 + Vector3.UP * 0.3


func _tgt(r: float) -> Node3D:
	var t: Variant = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t as Node3D) and Proj.aim_of(t as Node3D).distance_to(player.center()) - Proj.body_r(t as Node3D) <= r:
		return t as Node3D
	return near_target(r)


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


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


func _pushable(e: Node3D) -> bool:
	return e != null and is_instance_valid(e) and (e.has_method("pvp_peer") or e.has_method("time_to_hit"))


## 拉人的击退速度（同引魂铃：真人 / AI 斗法者按 air_melee 的受击 _push 每秒减 30 → 位移 = kb² / 60）
## 真人 / 联机木偶正摆着招架架势：联机里打真人 _hit_one 总是返回 0（挡没挡是他那台机器判的），只能看他木偶的姿势（ck_parry / cg_parry）。
## 用在「挡住不给缚 / 不拽」上（伤害、硬直、击退照样由他那边的招架规则处理）
func _guard_pose(e: Node3D) -> bool:
	if not _pushable(e):
		return false
	var rg: Variant = e.get("rig")
	if rg == null or not is_instance_valid(rg):
		return false
	var pn := str((rg as Object).get("last_name"))
	return pn.ends_with("_parry") or pn.begins_with("f_swat")      # 招架 / 招架一拨（f_swat / _m / _w）


func _pull_kb(e: Node3D, dist: float) -> float:
	if dist <= 0.05:
		return 0.0
	if _pushable(e):
		return clampf(sqrt(60.0 * dist), 5.0, 26.0)
	return 2.0


## 拖位置（地上的木桩、本机的野怪）
func _drag(e: Node3D, to: Vector3, dur: float) -> void:
	if not _draggable(e):
		return
	_drags.append([weakref(e), e.global_position, to, 0.0, maxf(dur, 0.05), _gen])


func _new_cast(tag: String) -> String:
	_cast_n += 1
	if _caps.size() > 256:
		_caps.clear()
	return "%s%d" % [tag, _cast_n]


# ---------- 缚 / 定身 ----------

func binds_of(e: Node3D) -> int:
	if e == null or not is_instance_valid(e):
		return 0
	var b: Variant = _bind.get(e.get_instance_id())
	return int((b as Dictionary)["n"]) if b is Dictionary else 0


func rooted_left(e: Node3D) -> float:
	if e == null or not is_instance_valid(e):
		return 0.0
	var r: Variant = _root.get(e.get_instance_id())
	return float((r as Dictionary)["t"]) if r is Dictionary else 0.0


## 走查用：直接摆层数
func set_binds(e: Node3D, n: int) -> void:
	if n <= 0:
		_bind.erase(e.get_instance_id())
	else:
		_bind[e.get_instance_id()] = {"wr": weakref(e), "n": mini(n, 2), "t": BIND_LIFE, "last": e.global_position}
	LfMark.show_on(e, n, _look_aw())


func _can_root(e: Node3D) -> bool:
	var id := e.get_instance_id()
	return not _root.has(id) and float(_rimm.get(id, 0.0)) <= 0.0


func _bind_add(e: Node3D, aw: bool, rooting: bool) -> void:
	var id := e.get_instance_id()
	var n := mini(binds_of(e) + 1, 2)
	_bind[id] = {"wr": weakref(e), "n": n, "t": BIND_LIFE, "last": e.global_position, "quiet": SLIP_QUIET}
	var rt := 0.0
	if rooting:
		rt = ROOT_PT if bool(player.air._pvp(e)) else ROOT_T
		_root[id] = {"wr": weakref(e), "t": rt, "pos": e.global_position}
		_rimm[id] = rt + ROOT_IMM
		Vfx.space_ring(Proj.aim_of(e), 1.6, LfFx.main(aw), 0.35, 0.05)
		Sfx.play("block", -6.0, 0.6)
		_st("root")
	LfMark.show_on(e, n, aw, rt)
	HeroFx.send(player, FX_BIND, Proj.aim_of(e), Vector3.UP, float(n) + (1000.0 if aw else 0.0))
	_st("bind")


## 一下绫带打中 e：u 单位；cap_key / cap 同一批同一人封顶；bind = 给不给缚（给到两层就在这一下里定身）。被护体挡住（返回 1）不给缚
func _ribbon_hit(e: Node3D, u: float, info: Dictionary, aw: bool, cap_key := "", cap := 0.0, bind := true) -> int:
	if e == null or not is_instance_valid(e) or not Proj.alive(e):
		return -1
	var uu := u
	var key := ""
	if cap_key != "" and cap > 0.0:
		key = "%s_%d" % [cap_key, e.get_instance_id()]
		var done := float(_caps.get(key, 0.0))
		if done >= cap - 0.001:
			return -1
		uu = minf(u, cap - done)
	var one := info.duplicate()
	var guarded := _guard_pose(e)
	var rooting := bind and not guarded and binds_of(e) + 1 >= 2 and _can_root(e)
	var keep_kb := bool(one.get("lf_pull", false))      # 拽 / 拖的那一下：定身不压它的击退（真人靠这个击退被拽过来）
	one.erase("lf_pull")
	if rooting:
		one["stun"] = maxf(float(one.get("stun", 0.3)), ROOT_T)
		one["pstun"] = maxf(float(one.get("pstun", 0.25)), ROOT_PT)
		if not keep_kb:
			one["kb"] = minf(float(one.get("kb", 0.0)), 1.0)
	one["dmg"] = units(uu)
	var ec := Proj.aim_of(e)
	if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
		var d := ec - player.center()
		one["dir"] = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
	one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
	var r := _hit_one(e, one)
	if r >= 0 and key != "":
		_caps[key] = float(_caps.get(key, 0.0)) + uu
	if keep_kb and _bind.has(e.get_instance_id()):
		(_bind[e.get_instance_id()] as Dictionary)["quiet"] = SLIP_QUIET      # 被我拽 / 拖着飞的那一下不算他闪现
	if r == 0 and guarded:
		r = 1      # 他木偶在护体：按挡住算（不给缚、不拽；伤害由他那边的护体规则算）
	if r == 0 and bind:
		_bind_add(e, aw, rooting)
	elif r == 1:
		_st("blocked")
	return r


func _tick_binds(dt: float) -> void:
	for key: Variant in _bind.keys():
		var b: Dictionary = _bind[key]
		var e: Variant = (b["wr"] as WeakRef).get_ref()
		b["t"] = float(b["t"]) - dt
		if e == null or not is_instance_valid(e) or not Proj.alive(e as Node3D) or float(b["t"]) <= 0.0:
			_bind.erase(key)
			continue
		# 被缚的真人闪现：木偶连续几帧都快过 SLIP_V、一口气挪了 ≥ SLIP_D 米 = 挣掉一层（不加协议：看他木偶的位置；按真实时钟）
		var p := (e as Node3D).global_position
		var now := Time.get_ticks_msec() * 0.001
		var lp: Vector3 = b.get("lp", p)
		var sdt := maxf(now - float(b.get("lt", now)), 1.0 / 240.0)
		var step := p.distance_to(lp)
		b["lp"] = p
		b["lt"] = now
		b["burst"] = float(b.get("burst", 0.0)) + step if step / sdt >= SLIP_V else 0.0
		b["quiet"] = maxf(float(b.get("quiet", 0.0)) - dt, 0.0)
		var slipped := _pushable(e as Node3D) and float(b["quiet"]) <= 0.0 and float(b["burst"]) >= SLIP_D
		if slipped:
			b["burst"] = 0.0
		if slipped:
			b["n"] = int(b["n"]) - 1
			HeroFx.send(player, FX_BIND, Proj.aim_of(e as Node3D), Vector3.UP, 9.0)
			LfMark.show_on(e as Node3D, int(b["n"]), _look_aw())
			_st("slip")
			if int(b["n"]) <= 0:
				_bind.erase(key)
	for key2: Variant in _root.keys():
		var r: Dictionary = _root[key2]
		r["t"] = float(r["t"]) - dt
		var e2: Variant = (r["wr"] as WeakRef).get_ref()
		if float(r["t"]) <= 0.0 or e2 == null or not is_instance_valid(e2):
			_root.erase(key2)
		elif _draggable(e2 as Node3D) and not _is_dragged(e2 as Node3D):
			(e2 as Node3D).global_position = r["pos"]
	for key3: Variant in _rimm.keys():
		_rimm[key3] = float(_rimm[key3]) - dt
		if float(_rimm[key3]) <= 0.0:
			_rimm.erase(key3)


## 被拖 / 吊完放下来：定身的锚点换到新位置（不然定身会把人按回被打中的地方）
func _reanchor(e: Node3D) -> void:
	var r: Variant = _root.get(e.get_instance_id())
	if r is Dictionary:
		(r as Dictionary)["pos"] = e.global_position


func _is_dragged(e: Node3D) -> bool:
	for d: Array in _drags:
		if (d[0] as WeakRef).get_ref() == e:
			return true
	for h: Dictionary in _hangs:
		if (h["wr"] as WeakRef).get_ref() == e:
			return true
	if not _dance.is_empty():
		for w: Variant in _dance["drag"]:
			if (w as WeakRef).get_ref() == e:
				return true
	return false


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	LfFx.eat_burst(player.center(), aw)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("elem_thread_cast", -7.0, 1.03)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	LfFx.eat_burst(player.center(), _look_aw())


# ---------- E 霞绫鞭 / 觉醒 E 七彩霞绫 ----------

func _lash(ang: float, sway: float, aw: bool, key: String) -> void:
	var t := _tgt(E_LEN + 3.0)
	var d := aim_dir(t).rotated(Vector3.UP, deg_to_rad(ang)).normalized()
	var from := _hand()
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var q := Geometry3D.get_closest_point_to_segment(ec, from, from + d * E_LEN)
		if q.distance_to(ec) > E_W + Proj.body_r(e):
			continue
		var info := {"kb": 4.0, "stun": 0.35, "pstun": 0.25, "ranged": true, "dir": (d + Vector3.UP * 0.15).normalized()}
		if _ribbon_hit(e, AE_U if aw else E_U, info, aw, key, AE_CAP if aw else E_U) >= 0:
			n += 1
			Vfx.space_ring(ec, 1.3, LfFx.main(aw), 0.3, 0.04)
	LfRibbon.lash(from, d, E_LEN, sway, aw, player)
	CgFx.ring_warp(from + d * E_LEN, d, 1.6, LfFx.main(aw), 0.32, 0.05)
	HeroFx.send(player, FX_LASH, from, d * E_LEN, sway + 1.0 + (1000.0 if aw else 0.0))
	player.cam.add_trauma(0.08 if n == 0 else 0.14)
	Sfx.play("inh_liuxia_fuxianling_sig", -2.0)
	_st("lash_hit" if n > 0 else "lash_miss")


# ---------- Z 缚仙索 / 觉醒 Z 捆仙索 ----------

func _rope_cast(aw: bool) -> void:
	var t := _tgt(Z_RANGE + 2.0)
	var d := aim_dir(t)
	var from := _hand()
	# 出手就画一条往前伸的绫（Z_SPD 米/秒；射中时收掉换成缠上的那条），对面也画 —— 看得见才躲得开
	var vis := LfRibbon.rope(player, from, from + d * Z_RANGE, Z_SPD, aw, false)
	HeroFx.send(player, FX_ROPE, from, d * Z_RANGE, 4.0 + (1000.0 if aw else 0.0))
	_rope = {"from": from, "d": d, "s": 0.0, "aw": aw, "key": _new_cast("az" if aw else "z"), "gen": _gen, "ring": 0.0, "vis": vis}
	Sfx.play("elem_thread_cast", -5.0, 0.97)
	_st("z")


func _tick_rope(dt: float) -> void:
	if _rope.is_empty():
		return
	if int(_rope["gen"]) != _gen:
		_rope = {}
		return
	var from: Vector3 = _rope["from"]
	var d: Vector3 = _rope["d"]
	var s0 := float(_rope["s"])
	var s1 := minf(s0 + Z_SPD * dt, Z_RANGE)
	_rope["s"] = s1
	var aw := bool(_rope["aw"])
	var a := from + d * s0
	var b := from + d * s1
	# 一路每 4 米一圈立着的空间波动
	if s1 - float(_rope["ring"]) >= (7.0 if Vfx.lite else 4.0):
		_rope["ring"] = s1
		CgFx.ring_warp(b, d, 1.1, LfFx.main(aw), 0.28, 0.04)
	var hit_e: Node3D = null
	var best := INF
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var q := Geometry3D.get_closest_point_to_segment(ec, a, b)
		if q.distance_to(ec) <= Z_W + Proj.body_r(e):
			var along := (q - from).length()
			if along < best:
				best = along
				hit_e = e
	if hit_e != null:
		var to := Proj.aim_of(hit_e)
		var vis: Variant = _rope.get("vis")
		if vis != null and is_instance_valid(vis):
			(vis as Node).queue_free()
		_rope = {}
		_rope_hit(hit_e, from, to, aw)
		return
	if s1 >= Z_RANGE - 0.01:
		_rope = {}      # （往前伸的那条已经伸到头了，自己收回去）
		HeroFx.send(player, FX_ROPE, from, d * Z_RANGE, 3.0 + (1000.0 if aw else 0.0))
		_miss_t = Z_MISS
		_st("z_miss")


func _rope_hit(e: Node3D, from: Vector3, to: Vector3, aw: bool) -> void:
	var had := binds_of(e)
	LfRibbon.rope(player, from, to, Z_SPD * 3.0, aw, true)
	var key := _new_cast("zh")
	if aw:
		# 捆仙索：缠住 → 吊起来转一圈 → 砸回地面
		# 真人 / 联机木偶：往上掀 7 + 硬直 0.8（12-02 PvP 实测同旋风破罡：「击飞」会让他进起身保护，转完那一下砸地就打空了）
		var info := {"kb": 0.0 if _draggable(e) else 7.0, "stun": AZ_SPIN + 0.5, "pstun": 0.8, "ranged": true, "dir": Vector3.UP, "launch": ""}
		if _ribbon_hit(e, AZ_U, info, true, key, AZ_U) == 0:
			_hangs.append({"wr": weakref(e), "t": 0.0, "base": e.global_position, "key": key, "gen": _gen, "slammed": false})
			HeroFx.send(player, FX_ROPE, from, to - from, 2.0 + 1000.0)
			_st("az_hang")
		return
	if had >= 1 and not _guard_pose(e):
		# 拽：一把拽到身前 Z_TO 米（他在护体 = 挡住不拽，走下面的普通缠中）
		var me := player.center()
		var pd := me - Proj.aim_of(e)
		var dist := maxf(_flat(pd).length() - Z_TO, 0.0)
		var info2 := {"kb": _pull_kb(e, dist), "stun": 0.5, "pstun": 0.5, "ranged": true, "dir": (pd.normalized() + Vector3.UP * 0.12).normalized(), "lf_pull": true}
		if _ribbon_hit(e, Z_U + Z_PULL_U, info2, false, key, Z_U + Z_PULL_U) >= 0:
			var dst := player.global_position + _flat(Proj.aim_of(e) - me).normalized() * Z_TO
			dst.y = floor_y(dst) if e.global_position.y - floor_y(e.global_position) < 0.3 else e.global_position.y
			_drag(e, dst, 0.22)
			LfRibbon.pull(player, e, Proj.aim_of(e), me, 0.3, false)
			HeroFx.send(player, FX_ROPE, from, to - from, 1.0)
			stat["pull_d"] = dist
			_st("z_pull")
			Combat.hitstop(0.04, 0.03)
			player.cam.add_trauma(0.18)
			Sfx.play("punch_heavy", -6.0, 1.1)
	else:
		if _ribbon_hit(e, Z_U, {"kb": 1.5, "stun": 0.45, "pstun": 0.35, "ranged": true}, false, key, Z_U) >= 0:
			HeroFx.send(player, FX_ROPE, from, to - from, 0.0)
			_st("z_hit")
			Sfx.play("punch", -6.0, 1.3)


func _tick_hangs(dt: float) -> void:
	for h: Dictionary in _hangs.duplicate():
		var e: Variant = (h["wr"] as WeakRef).get_ref()
		if e == null or not is_instance_valid(e) or int(h["gen"]) != _gen:
			_hangs.erase(h)
			continue
		h["t"] = float(h["t"]) + dt
		var t := float(h["t"])
		var en := e as Node3D
		var base: Vector3 = h["base"]
		var c := player.global_position
		if _draggable(en):
			var top := floor_y(base) + AZ_LIFT
			if t < 0.25:
				en.global_position = base.lerp(Vector3(base.x, top, base.z), t / 0.25)
			elif t < 0.25 + AZ_SPIN:
				var u := (t - 0.25) / AZ_SPIN
				var r0 := _flat(base - c)
				var rr := maxf(r0.length(), 3.0)
				var a0 := atan2(r0.z, r0.x)
				var a := a0 + TAU * u
				en.global_position = Vector3(c.x + cos(a) * rr, top + sin(u * PI) * 0.8, c.z + sin(a) * rr)
			elif t < 0.25 + AZ_SPIN + 0.15:
				var p := en.global_position
				en.global_position = p.lerp(Vector3(p.x, floor_y(p), p.z), clampf((t - 0.25 - AZ_SPIN) / 0.15, 0.0, 1.0))
		if not bool(h["slammed"]) and t >= 0.25 + AZ_SPIN + 0.15:
			h["slammed"] = true
			var g := _gpos(en.global_position)
			if _draggable(en):
				en.global_position = g
				_reanchor(en)
			_ribbon_hit(en, AZ_SLAM_U, {"kb": 6.0, "stun": 0.6, "pstun": 0.45, "heavy": true, "ranged": true, "dir": Vector3.DOWN}, true, str(h["key"]) + "s", AZ_SLAM_U, false)
			blast(g, 1.4, 0.45)
			LfFx.smash(g, 2.5, true)
			player.cam.add_trauma(0.25)
			Sfx.play("fist_boom", -5.0, 1.1)
			_st("az_slam")
			_hangs.erase(h)


# ---------- Q 流霞旋 / 觉醒 Q 霞光万丈 ----------

func spinning() -> bool:
	return not _spin.is_empty()


func _spin_begin(aw: bool) -> void:
	var r := AQ_R if aw else Q_R
	var dur := AQ_T if aw else Q_T
	_spin = {"t": 0.0, "dur": dur, "aw": aw, "r": r, "ticks": [0.2, 0.6, 1.0, 1.4] if aw else [0.2, 0.6, 1.0], "i": 0, "key": _new_cast("aq" if aw else "q"),
			"first": {}, "gen": _gen, "end": false}
	LfRibbon.whirl(player, player.center(), r, dur, aw)
	HeroFx.send(player, FX_WHIRL, player.center(), Vector3.UP, roundf(dur * 10.0) + 100.0 * roundf(r) + (1000.0 if aw else 0.0))
	QiFx.wave(_gpos(player.global_position) + Vector3.UP * 0.1, r, LfFx.main(aw), 0.4, aw, 0.05)
	Sfx.play("elem_thread_cast", -5.0, 0.97)
	_st("q")


func _tick_spin(dt: float) -> void:
	if _spin.is_empty():
		return
	if int(_spin["gen"]) != _gen or player.dead:
		_spin = {}
		return
	_spin["t"] = float(_spin["t"]) + dt
	var t := float(_spin["t"])
	var aw := bool(_spin["aw"])
	var r := float(_spin["r"])
	var ticks: Array = _spin["ticks"]
	var c := player.center()
	if int(_spin["i"]) < ticks.size() and t >= float(ticks[int(_spin["i"])]):
		_spin["i"] = int(_spin["i"]) + 1
		var first: Dictionary = _spin["first"]
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var d := ec - c
			if d.length() > r + Proj.body_r(e):
				continue
			var id := e.get_instance_id()
			var give := not first.has(id)
			var out := (_flat(d).normalized() if _flat(d).length() > 0.1 else -player.air._fwd()) + Vector3.UP * 0.15
			var info := {"kb": 6.0, "stun": 0.3, "pstun": 0.25, "ranged": true, "dir": out.normalized()}
			if aw:
				info["kb"] = _pull_kb(e, minf(_flat(d).length() * 0.5, 2.0))
				info["dir"] = (-out).normalized()
			if _ribbon_hit(e, AQ_TU if aw else Q_TU, info, aw, str(_spin["key"]), (AQ_TU * 4.0) if aw else (Q_TU * 3.0), give) >= 0:
				first[id] = true
				_st("q_tick")
				if aw and _draggable(e):
					var to := e.global_position - _flat(d).normalized() * minf(_flat(d).length() * 0.5, 2.0)
					_drag(e, Vector3(to.x, e.global_position.y, to.z), 0.25)
		Sfx.play("elem_thread_cast", -9.0, 1.06)
	if aw and not bool(_spin["end"]) and t >= float(_spin["dur"]):
		_spin["end"] = true
		for e2 in Proj.targets(player.get_tree()):
			if Proj.alive(e2) and Proj.aim_of(e2).distance_to(c) <= r + Proj.body_r(e2):
				_ribbon_hit(e2, AQ_END_U, {"kb": 8.0, "stun": 0.45, "pstun": 0.35, "heavy": true, "ranged": true}, true, str(_spin["key"]) + "e", AQ_END_U, false)
		LfFx.smash(_gpos(player.global_position), r * 0.7, true)
		player.cam.add_trauma(0.2)
		_st("aq_end")
	if t >= float(_spin["dur"]) + 0.05:
		_spin = {}


## 旋身中：飞来的东西（ranged）拨开 = 这一下算挡住；一圈最多拨 PARRY_MAX 下（DESIGN「剑域那套」的次数），再多就照样挨
const PARRY_MAX := 3


func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if _spin.is_empty() or not bool(info.get("ranged", false)):
		return {}
	if int(_spin.get("parry", 0)) >= PARRY_MAX:
		return {}
	_spin["parry"] = int(_spin.get("parry", 0)) + 1
	_st("parry")
	var at: Vector3 = info.get("contact", player.center())
	Vfx.glint(at, LfFx.pal(bool(_spin["aw"]))["hi"], 1.2)
	Vfx.space_ring(at, 1.2, LfFx.main(bool(_spin["aw"])), 0.3, 0.04)
	Sfx.play("block", -6.0, 1.4)
	return {"res": 1}


# ---------- R 飞天绫舞 ----------

func dancing() -> bool:
	return not _dance.is_empty()


func _dance_begin() -> void:
	var t := _tgt(R_LEN + 2.0)
	var d: Vector3
	if _r_aim != Vector3.ZERO:
		d = _r_aim      # 方向在蓄势开始那一刻就定了（张绫指着哪就冲哪：前摇里侧移 / 闪现才躲得开）
	elif t != null:
		d = aim_dir(t)
	else:
		d = (player.call("_fly_basis") as Basis) * Vector3.FORWARD
	_r_aim = Vector3.ZERO
	if d.y < -0.6:
		d = (d + Vector3.UP * 0.5).normalized()
	var from := player.global_position
	var to := from + d * R_LEN
	to.y = maxf(to.y, floor_y(to) + 0.3)
	_dance = {"from": from, "to": to, "t": 0.0, "hit": [], "drag": [], "last": player.center(), "gen": _gen, "aw": false}
	LfRibbon.trail(player, from + Vector3.UP * 0.9, 4.0, R_T + 0.7, false)
	LfFx.dash_wake(from + Vector3.UP * 0.2, to + Vector3.UP * 0.2, R_T, false)
	# 沿路：贴地飞的就犁一道浅沟（场景破坏跟着前锋走）
	if from.y - floor_y(from) < 2.5 and to.y - floor_y(to) < 2.5:
		trench(_gpos(from), _gpos(to), 1.5, 0.4)
	HeroFx.send(player, FX_DANCE, from, to - from, R_T)
	player.cam.fov_punch(6.0)
	player.cam.kick_rush(0.5)
	Sfx.play("elem_thread_cast", -4.0, 1.00)
	_st("r")


func _tick_dance(dt: float) -> void:
	if _dance.is_empty():
		return
	if int(_dance["gen"]) != _gen or player.dead:
		_dance = {}
		return
	var air := player.air
	if air.state != air.A.ATTACK or air.move_id != "lf7_r":
		_dance_end()
		return
	_dance["t"] = float(_dance["t"]) + dt
	var u2 := clampf((float(_dance["t"]) + dt) / R_T, 0.0, 1.0)
	var from: Vector3 = _dance["from"]
	var to: Vector3 = _dance["to"]
	var p2 := from.lerp(to, 1.0 - (1.0 - u2) * (1.0 - u2))
	air.drive_vel = (p2 - player.global_position) / maxf(dt, 1e-3)
	var d := (to - from).normalized()
	var a: Vector3 = _dance["last"]
	var b := player.center()
	for e in Proj.targets(player.get_tree()):
		if (_dance["hit"] as Array).has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var q := Geometry3D.get_closest_point_to_segment(ec, a, b + d * 1.0)
		if q.distance_to(ec) > R_W + Proj.body_r(e):
			continue
		(_dance["hit"] as Array).append(e)
		var two := binds_of(e) >= 2 and not _guard_pose(e)      # 护体挡住 = 拖不走
		var info := {"kb": 3.0, "stun": 0.45, "pstun": 0.35, "ranged": true, "dir": (d + Vector3.UP * 0.2).normalized()}
		if two and _pushable(e):
			info["kb"] = _pull_kb(e, from.distance_to(to) * (1.0 - u2))
			info["dir"] = d
			info["lf_pull"] = true
		var rr := _ribbon_hit(e, R_U, info, false)
		if rr == 1:
			two = false
		if rr >= 0:
			_st("r_hit")
			Vfx.space_ring(ec, 1.8, LfFx.main(false), 0.35, 0.06)
			if _stat_n("r_hit") == 1:
				Combat.hitstop(0.05, 0.03)
				player.cam.add_trauma(0.25)
				player.cam.impact(0.15)
				Sfx.play("punch_heavy", -6.0, 1.2)
			if two:
				(_dance["drag"] as Array).append(weakref(e))
				_st("r_drag")
	# 被拖着走的（两层缚）：跟在人身后一点
	for w: Variant in _dance["drag"]:
		var e2: Variant = (w as WeakRef).get_ref()
		if e2 != null and is_instance_valid(e2) and _draggable(e2 as Node3D):
			var want := player.global_position - d * 1.6
			(e2 as Node3D).global_position = (e2 as Node3D).global_position.lerp(Vector3(want.x, maxf(want.y, floor_y(want)), want.z), minf(1.0, dt * 28.0))
	_dance["last"] = b
	if float(_dance["t"]) >= R_T:
		_dance_end()


func _dance_end() -> void:
	if _dance.is_empty():
		return
	var dd: Vector3 = ((_dance["to"] as Vector3) - (_dance["from"] as Vector3)).normalized()
	for w: Variant in _dance["drag"]:
		var e: Variant = (w as WeakRef).get_ref()
		if e != null and is_instance_valid(e) and Proj.alive(e as Node3D):
			if _draggable(e as Node3D):
				# 放在终点：人身后 1.6 米（跟随有一点滞后，收尾一把放到位）
				var p := player.global_position - dd * 1.6
				(e as Node3D).global_position = Vector3(p.x, floor_y(p), p.z)
				_reanchor(e as Node3D)
			_ribbon_hit(e as Node3D, R_DRAG_U, {"kb": 5.0, "stun": 0.4, "pstun": 0.3, "ranged": true, "dir": Vector3.DOWN}, false, "", 0.0, false)
			LfFx.smash(_gpos((e as Node3D).global_position), 1.6, false)
	_st("r_done")
	_dance = {}
	if player != null and is_instance_valid(player):
		player.velocity = player.velocity.limit_length(10.0)
		if alt() > 1.5:
			_auto_glide = R_GLIDE      # 放完还在空中：直接进飞天滑翔


# ---------- 觉醒 R 天女散花（终结）----------

func _sky_begin() -> void:
	var c := _gpos(player.global_position)
	_sky = {"t": 0.0, "c": c, "y0": player.global_position.y, "ph": 0, "gen": _gen}
	LfRibbon.hang(c, AR_H + 4.0, AR_R, 9, AR_CHARGE + AR_PULL, true)
	LfFx.warn_ring(c, AR_R, AR_CHARGE + AR_PULL, true)
	HeroFx.send(player, FX_SKY, c, Vector3.UP, AR_CHARGE)
	Sfx.fin("liuxia_fuxianling", AR_CHARGE + AR_PULL)
	player.cam.add_trauma(0.2)
	_st("ar")


func _tick_sky(dt: float) -> void:
	if _sky.is_empty():
		return
	if int(_sky["gen"]) != _gen or player.dead:
		_sky = {}
		return
	var air := player.air
	var c: Vector3 = _sky["c"]
	_sky["t"] = float(_sky["t"]) + dt
	var t := float(_sky["t"])
	var moving := air.state == air.A.ATTACK and air.move_id == "lf7_ar"
	if moving:
		if t < AR_CHARGE + AR_PULL:
			var y := lerpf(float(_sky["y0"]), c.y + AR_H, clampf(t / 0.4, 0.0, 1.0))
			air.drive_vel = (Vector3(c.x, y, c.z) - player.global_position) / maxf(dt, 1e-3) * 0.5
		else:
			air.drive_vel = (Vector3(c.x, c.y + 0.4, c.z) - player.global_position) / 0.12
	if int(_sky["ph"]) == 0 and t >= AR_CHARGE:
		_sky["ph"] = 1
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e) or _flat(Proj.aim_of(e) - c).length() > AR_R + Proj.body_r(e):
				continue
			set_binds(e, 2)
			var to := c + _flat(e.global_position - c).limit_length(1.5)
			to.y = e.global_position.y
			if _draggable(e):
				_drag(e, to, AR_PULL)
			elif _pushable(e):
				# 带一点伤害（12-02 PvP 实测：擂台 / 联机把 0 伤害的命中包丢掉，真人根本没被拉进圈）；蓄力 1 秒的预警圈就是破法：先跑出 9 米
				_hit_one(e, {"dmg": units(AR_PULL_U), "kb": _pull_kb(e, _flat(e.global_position - c).length() - 1.5), "stun": 0.4, "pstun": 0.4, "ranged": true,
						"dir": (_flat(c - e.global_position).normalized() + Vector3.UP * 0.1).normalized()})
		Sfx.play("elem_thread_cast", -3.0, 0.91)
	elif int(_sky["ph"]) == 1 and t >= AR_CHARGE + AR_PULL:
		_sky = {}
		var hits := 0
		for e2 in Proj.targets(player.get_tree()):
			if not Proj.alive(e2):
				continue
			var ec := Proj.aim_of(e2)
			if _flat(ec - c).length() > AR_R + Proj.body_r(e2) or ec.y - c.y > AR_H + 3.0:
				continue
			var info := {"dmg": units(AR_U), "kb": 16.0, "stun": 0.9, "pstun": 0.7, "heavy": true, "brk": true, "launch": "up", "ranged": true,
					"dir": (_flat(ec - c).normalized() + Vector3.UP * 0.9).normalized(), "contact": ec}
			if _hit_one(e2, info) >= 0:
				hits += 1
		blast(c, 3.2, 1.2)
		LfFx.smash(c, AR_R * 0.7, true)
		LfFx.manga(c + Vector3.UP * 1.0)
		player.cam.slam(0.8)
		player.cam.impact(0.35)
		player.cam.add_trauma(0.6)
		Combat.hitstop(0.1, 0.05)
		Sfx.play("fist_boom", -2.0, 0.8)
		_st("ar_hit" if hits > 0 else "ar_miss")
		finish_all()


# ---------- 3C：御绫飞天 ----------

func gliding() -> bool:
	return _gl_on


func glide_info() -> Dictionary:
	return {"on": _gl_on, "v": _gv, "d": _gd, "turn": _gturn}


func drive_move(dt: float, want: Vector3) -> Variant:
	if not _fruit_on() or player.st != Player.St.AIR or player.dead:
		if _gl_on:
			_glide_off()
		return null
	var hold := bool(player.call("sprinting"))
	var auto := _auto_glide > 0.0
	if not _gl_on:
		if not ((hold and want.length() > 1.0) or auto):
			return null
		_glide_on(want)
	elif not hold and not auto:
		_glide_off()
		return null
	var desired := want.normalized() if want.length() > 1.0 else _gd
	var yaw0 := atan2(-_gd.x, -_gd.z)
	var ang := _gd.angle_to(desired)
	if ang > 1e-4:
		_gd = _gd.slerp(desired, minf(1.0, G_TURN * dt / ang)).normalized()
	# 贴地（离地 < 1 米）自动拉平
	if alt() < 1.0 and _gd.y < 0.0:
		_gd = Vector3(_gd.x, 0.0, _gd.z).normalized()
	if _gd.y < -0.05:
		_gv += G_DIVE * (-_gd.y) * dt
	elif _gd.y > 0.05:
		_gv -= G_CLIMB * _gd.y * dt
	else:
		_gv = move_toward(_gv, G_CRUISE, 2.0 * dt)
	_gv = clampf(_gv, G_MIN, G_MAX)
	var yaw1 := atan2(-_gd.x, -_gd.z)
	_gturn = wrapf(yaw1 - yaw0, -PI, PI) / maxf(dt, 1e-4)
	player.air.face_yaw = yaw1
	player.air.has_face = true
	_pose_t -= dt
	if _pose_t <= 0.0:
		_pose_t = 0.3
		var rig: Variant = player.air.get("rig")
		if rig != null and is_instance_valid(rig) and str((rig as Object).get("last_name")) != "lf7_glide" and int(player.air.state) == int(player.air.A.IDLE):
			(rig as Object).call("play", "lf7_glide")
	return _gd * _gv


func _glide_on(want: Vector3) -> void:
	_gl_on = true
	var v := player.velocity
	_gv = maxf(v.length(), G_START)
	if v.length() > 2.0:
		_gd = v.normalized()
	elif want.length() > 0.5:
		_gd = want.normalized()
	else:
		_gd = (player.call("_fly_basis") as Basis) * Vector3.FORWARD
	var b := LfBody.of(player.hero)
	if b != null:
		b.call("set_glide", true)
	_pose_t = 0.0
	Sfx.play("elem_thread_cast", -8.0, 0.91)
	_st("glide_on")


func _glide_off() -> void:
	_gl_on = false
	_gturn = 0.0
	_auto_glide = 0.0
	var b := LfBody.of(player.hero)
	if b != null:
		b.call("set_glide", false)
	_st("glide_off")


func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _sky.is_empty():
		return {"dist": 1.5, "height": 1.5, "fov": 6.0, "rate": 3.0}
	if _gl_on:
		var k := clampf((_gv - G_MIN) / (G_MAX - G_MIN), 0.0, 1.0)
		return {"dist": 1.12 + 0.18 * k, "fov": 6.0 + 6.0 * k, "roll": clampf(-_gturn * 0.1, -0.07, 0.07), "lag": 0.25, "rate": 4.0}
	return {}


func attack_locked() -> bool:
	return _miss_t > 0.0


func move_k() -> float:
	return 0.4 if _miss_t > 0.0 else 1.0


func net_bits() -> int:
	return FORM_FLAG if _gl_on else 0


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	var cdt := Combat.cdt(dt)
	_miss_t = maxf(_miss_t - cdt, 0.0)
	_auto_glide = maxf(_auto_glide - dt, 0.0)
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
			if int(ev[1]) == _gen:
				(ev[2] as Callable).call()
	_tick_binds(cdt)
	_tick_rope(cdt)
	_tick_hangs(cdt)
	_tick_spin(cdt)
	_tick_dance(dt)
	_tick_sky(dt)
	for k2 in range(_drags.size() - 1, -1, -1):
		var dg: Array = _drags[k2]
		var n: Variant = (dg[0] as WeakRef).get_ref()
		if n == null or not is_instance_valid(n) or int(dg[5]) != _gen:
			_drags.remove_at(k2)
			continue
		dg[3] = float(dg[3]) + cdt
		var u := clampf(float(dg[3]) / float(dg[4]), 0.0, 1.0)
		(n as Node3D).global_position = (dg[1] as Vector3).lerp(dg[2] as Vector3, 1.0 - (1.0 - u) * (1.0 - u))
		if u >= 1.0:
			_drags.remove_at(k2)
			var r: Variant = _root.get((n as Node).get_instance_id())
			if r is Dictionary:
				(r as Dictionary)["pos"] = (n as Node3D).global_position


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	if _gl_on:
		_glide_off()
	_reset_state()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _reset_state() -> void:
	_r_aim = Vector3.ZERO
	for key: Variant in _bind.keys():
		var e: Variant = ((_bind[key] as Dictionary)["wr"] as WeakRef).get_ref()
		if e != null and is_instance_valid(e):
			LfMark.show_on(e as Node3D, 0, false)
	_bind.clear()
	_root.clear()
	_rimm.clear()
	_caps.clear()
	_evs.clear()
	_rope = {}
	_spin = {}
	_hangs.clear()
	_drags.clear()
	_dance = {}
	_sky = {}
	_miss_t = 0.0
	_auto_glide = 0.0


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套函数）----------

static func _near_body(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := r
	var cands: Array = []
	for g in ["player", "remote_players"]:
		cands.append_array(tree.get_nodes_in_group(g))
	cands.append_array(Proj.targets(tree))
	for n in cands:
		var e := n as Node3D
		if e == null or not is_instance_valid(e) or not Proj.alive(e):
			continue
		var d := Proj.aim_of(e).distance_to(pos) - Proj.body_r(e)
		if d < bd:
			bd = d
			best = e
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not LfFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			LfFx.eat_burst(pos, aw)
		FX_END:
			LfRibbon.whirl(null, pos, 1.6, 0.3, false)
		FX_LASH:
			LfRibbon.lash(pos, dir.normalized(), maxf(dir.length(), 2.0), roundf(v) - 1.0, aw, null)
		FX_ROPE:
			var mode := int(roundf(v))
			var caster := _near_body(pos, 2.0)
			var fw: Variant = caster.get_meta("lf7_fly") if caster != null and caster.has_meta("lf7_fly") else null
			var fly: Variant = (fw as WeakRef).get_ref() if fw is WeakRef else null
			if mode == 4:
				# 出手：往前伸的绫
				var nf := LfRibbon.rope(caster, pos, pos + dir, Z_SPD, aw, false)
				if caster != null and nf != null:
					caster.set_meta("lf7_fly", weakref(nf))
				return
			if mode == 3 and fly != null and is_instance_valid(fly):
				return      # 射空：伸出去的那条自己收
			if fly != null and is_instance_valid(fly):
				(fly as Node).queue_free()
			if mode == 1:
				var tgt := _near_body(pos + dir, 2.5)
				LfRibbon.pull(caster, tgt, pos + dir, pos, 0.3, aw)
			else:
				LfRibbon.rope(caster, pos, pos + dir, Z_SPD * (3.0 if mode != 3 else 1.0), aw, mode != 3)
		FX_WHIRL:
			var secs := fmod(v, 100.0) / 10.0
			var rr := floorf(v / 100.0)
			LfRibbon.whirl(_near_body(pos, 2.0), pos, maxf(rr, 1.0), maxf(secs, 0.2), aw)
		FX_DANCE:
			LfRibbon.trail(_near_body(pos, 2.5), pos + Vector3.UP * 0.9, 4.0, maxf(v, 0.1) + 0.7, aw)
			LfFx.dash_wake(pos + Vector3.UP * 0.2, pos + dir + Vector3.UP * 0.2, maxf(v, 0.1), aw)
		FX_BIND:
			var host := _near_body(pos, 2.0)
			if host != null:
				var n := int(roundf(v))
				if n >= 9:
					var m := LfMark.of(host)
					var cur := int(m.get("n")) if m != null else 0
					LfMark.show_on(host, cur - 1, aw)
				else:
					LfMark.show_on(host, n, aw)
		FX_RWIND:
			LfFx.dance_windup(pos, dir, maxf(v, 0.05), aw)
		FX_SKY:
			LfRibbon.hang(pos, AR_H + 4.0, AR_R, 9, maxf(v, 0.2) + AR_PULL, true)
			LfFx.warn_ring(pos, AR_R, maxf(v, 0.2) + AR_PULL, true)


## 预热：绫带材质两套配色
static func warm_nodes() -> Array:
	return LfFx.warm_nodes()
