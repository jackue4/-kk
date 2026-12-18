extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「天罗银丝」的技能脚本（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/tianluo_yinsi/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 TianluoYinsiKit），air_melee._layer_moves = def_tianluo_yinsi.DEF.moves。号段 1990~2019。
##
## 核心「缠」：_tg[目标 id] = 层数 / 4 秒续命 / 定身 / 定身后 2 秒免疫；两层 = 定身（0 伤害命中包：野怪 stun 0.9、真人 pstun 0.55）。
##   目标一帧挪了 ≥ 4 米或速度 ≥ 30（闪现 / 被打飞）= 挣掉一层。缠圈画在 ty_wrap.gd（本机 / 远端同一个）。
## 场上的丝（ty_trap.gd）：绊丝（E 射空 → 钉在地上往回拉 8 米）· 天罗网（Q）· 天罗地网（觉醒 Q，网边是墙）—— 判定都在这台机器上算（按目标 / 木偶的位置）。
## 独有 3C「荡丝」（DESIGN 第六节）：jump_press 射丝定挂点（沿镜头朝向仰 35° 打射线，22 米；没打到 = 凌空结网 16 米处）→
##   drive_move 做钟摆（重力 26，绳硬、长度 = 当时距离且至少 6 米，摇杆沿切线「打秋千」+8）→ 再按跳 / 摇杆往后拉 / 1.6 秒 / 离地 < 0.8 = 松手：
##   带切线速度甩出去（至少 14 米/秒，0.5 秒的甩出段）→ 回到普通空战。三次，落地回满、空中每 2.5 秒回一次。
##   cam_req：side 往钟摆外侧偏 0.8、dist 1.2、lag 0.35、fov + 速度 × 0.3（最多 8）；触屏「飞」空战中写「丝N」发 jump；第 17 位 = 荡丝中。
## 延时的东西一律认 _gen；传承结束时场上自己的丝 / 网全部收掉。故意不写 class_name。

const Def := preload("res://scripts/inherit/tianluo_yinsi/def_tianluo_yinsi.gd")
const Look := preload("res://scripts/inherit/tianluo_yinsi/look_tianluo_yinsi.gd")
const TyFx := preload("res://scripts/inherit/tianluo_yinsi/ty_fx.gd")
const TySilk := preload("res://scripts/inherit/tianluo_yinsi/ty_silk.gd")
const TyTrap := preload("res://scripts/inherit/tianluo_yinsi/ty_trap.gd")
const TyWrap := preload("res://scripts/inherit/tianluo_yinsi/ty_wrap.gd")
const TyBody := preload("res://scripts/inherit/tianluo_yinsi/ty_body.gd")
const TyTrail := preload("res://scripts/inherit/tianluo_yinsi/ty_trail.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1990
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_SILK := FX0 + 2      # 一根丝：pos 起点，dir = 终点 − 起点，roll = 种类（0 射 · 1 绊丝）+ 100 × 秒数 + 1000 × 觉醒
const FX_NET := FX0 + 3       # 网：pos 网心（地面），roll = 半径 + 100 × 秒数 + 1000 × 觉醒（觉醒 = 半球网）
const FX_TANGLE := FX0 + 4    # 缠层：pos 目标，roll = 层数 + 10 × 定身（−1 = 挣掉一层）
const FX_REEL := FX0 + 5      # 牵丝 / 收网：pos 起点，dir = 终点 − 起点，roll 0 拽自己 · 1 拽人 · 2 收网
const FX_SWING := FX0 + 6     # 荡丝挂点：pos 挂点，dir = 人 − 挂点，roll = 秒数（0 = 松手）
const FX_COCOON := FX0 + 7    # 茧：pos 目标，roll = 秒数

# ---------- 缠 ----------
const TG_KEEP := 4.0
const TG_MAX := 2
const ROOT_PVE := 0.9
const ROOT_PVP := 0.55
const ROOT_IMM := 2.0
const SHAKE_V := 30.0
const CTRL_U := 0.02           # 纯控制的命中包（定身 / 绊 / 网墙 / 裹茧）带的象征伤害：0 伤害的包联机那边整个丢掉（PvP 实测）

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.22
const E_N := 3
const E_SPREAD := 8.0
const E_V := 50.0
const E_RANGE := 24.0
const E_CAP := 2
const AE_U := 0.18
const AE_N := 7
const AE_SPREAD := 25.0
const AE_CAP := 3
const WIRE_LEN := 8.0
const WIRE_H := 1.0
const WIRE_LIFE := 5.0
const Z_U := 0.65
const Z_RANGE := 20.0
const Z_PULL_T := 0.35
const AZ_U := 0.55
const AZ_U2 := 0.55
const Q_U := 0.35
const Q_RANGE := 16.0
const Q_R := 3.5
const Q_FLY := 0.4
const Q_LIFE := 4.0
const AQ_U := 0.3
const AQ_R := 9.0
const AQ_LIFE := 5.0
const R_U := 0.45
const R_U_PER := 0.15
const R_CAP := 0.75
const AR_U := 1.8
const AR_EDGE_U := 0.6
const AR_EDGE_R := 4.0
const AR_RANGE := 20.0
const AR_COCOON := 1.3
const AR_ORBIT_R := 6.0
const AR_ORBIT_T := 1.0

# ---------- 3C：荡丝 ----------
const SW_N := 3
const SW_REGEN := 2.5
const SW_RANGE := 22.0
const SW_AIR := 16.0          # 没打到地形：挂在 16 米处的空中
const SW_PITCH := 35.0
const SW_MIN_L := 6.0
const SW_G := 26.0
const SW_PUMP := 8.0
const SW_MAX_T := 1.6
const SW_REL_V := 14.0
const SW_FLING_T := 0.5
const SW_HIT_U := 0.2

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位）
const U := [[E_U * E_CAP, AE_U * AE_CAP], [Z_U, AZ_U + AZ_U2], [Q_U, AQ_U], [R_CAP, AR_U]]

var _tg := {}                 # 目标 id → {"e": WeakRef, "n", "t", "imm", "root", "last"}
var _bolts: Array = []        # 飞着的丝
var _caps := {}               # "批号_目标 id" → 这一批打中他几根
var _cast_n := 0
var _traps: Array = []        # 场上本机的绊丝 / 网 / 半球网（ty_trap.gd）
var _nets: Array = []         # [{"n": 网, "landed", "tick", "aw", "inside": {}}]
var _act := {}                # 位移由这里驱动的招：zpull / zrec / az / ar
var _sw := {}                 # 荡丝中
var _fling := {}              # 松手后的甩出段
var _swings := SW_N
var _sw_regen := 0.0
var _form_on := false
var sw_dev := 0.0             # 走查：荡的时候（绳绷紧后）离挂点距离的最大偏差
var sw_vmax := 0.0            # 走查：荡的时候最快多少
var sw_rel_v := Vector3.ZERO  # 走查：松手那一刻的速度
var sw_rel_tan := Vector3.ZERO
var bolt_log: Array = []      # 走查：每根丝怎么结束的 [怎么, 在哪]


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 给走查 / 界面 ----------

func tangle_of(e: Node3D) -> int:
	if e == null or not is_instance_valid(e):
		return 0
	var en: Dictionary = _tg.get(e.get_instance_id(), {})
	return int(en.get("n", 0))


func rooted(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	var en: Dictionary = _tg.get(e.get_instance_id(), {})
	return float(en.get("root", 0.0)) > 0.0


func traps(kind := -1) -> Array:
	return _traps.filter(func(t: Variant) -> bool: return is_instance_valid(t) and not bool((t as Node).get("done")) and (kind < 0 or int((t as Node).get("kind")) == kind))


func swinging() -> bool:
	return not _sw.is_empty()


func flinging() -> bool:
	return not _fling.is_empty()


func swings() -> int:
	return _swings


func anchor() -> Vector3:
	return _sw.get("anchor", Vector3.INF)


func act_kind() -> String:
	return str(_act.get("kind", ""))


## 走查：直接缠几层（定身照规则走）
func ty_tangle(e: Node3D, k: int) -> void:
	_tangle(e, k, false)


## 走查：场上的丝 / 网收掉、缠清零、荡丝回满
func ty_refill() -> void:
	_clear_traps(false)
	_clear_tangles()
	_bolts_clear()
	_sw_end(false)
	_fling = {}
	_act_end()
	_swings = SW_N
	_sw_regen = 0.0
	_caps.clear()


# ---------- 缠 ----------

func _tangle(e: Node3D, k: int, _src_pvp := true) -> void:
	if e == null or not is_instance_valid(e) or not Proj.alive(e):
		return
	if _src_pvp and _guard_blocks(e, Proj.aim_of(e) - player.center()):
		_st("tg_blocked")      # PvP 实测：他那边把丝「打走」了（0 伤害）—— 这边也不记层，免得挡下的丝白给 R 收网攒层数
		return
	var id := e.get_instance_id()
	var en: Dictionary = _tg.get(id, {})
	if en.is_empty():
		en = {"e": weakref(e), "n": 0, "t": 0.0, "imm": 0.0, "root": 0.0, "last": Proj.aim_of(e)}
		_tg[id] = en
	en["n"] = mini(int(en["n"]) + k, TG_MAX)
	en["t"] = TG_KEEP
	_st("tangle", k)
	if int(en["n"]) >= TG_MAX and float(en["imm"]) <= 0.0 and float(en["root"]) <= 0.0:
		var pvp := bool(player.air._pvp(e))
		var dur := ROOT_PVP if pvp else ROOT_PVE
		_hit_one(e, {"dmg": units(CTRL_U), "kb": 0.0, "stun": ROOT_PVE, "pstun": ROOT_PVP, "heavy": false, "ranged": true, "dir": Vector3.UP,
				"contact": Proj.aim_of(e)})
		en["root"] = dur
		en["imm"] = dur + ROOT_IMM
		TyFx.pin_fx(Proj.aim_of(e), _look_aw(), 1.4)
		Sfx.play("block", -8.0, 1.6)
		_st("root")
	_wrap_sync(e, en)


## 对面真人正按着护体、脸朝着这一下：他那边会把丝 / 网当飞来的东西单手打走（air_melee 的 _swat，不掉血、不硬直）。
## 判定在我这一端，只能看他木偶最近播的姿势（护体 / 打走）和朝向（同 air_melee 的「正面」：朝向 · 来向 < 0.3）
func _guard_blocks(e: Node3D, dir: Vector3) -> bool:
	if e == null or not is_instance_valid(e) or not e.has_method("push_state"):
		return false      # 只管联机木偶（怪 / AI 陪练自己有受击结算）
	var rg: Variant = e.get("rig")
	if not (rg is Object):
		return false
	var nm := str((rg as Object).get("last_name"))
	if not (nm.contains("guard") or nm.contains("swat") or nm.contains("block")):
		return false
	var vis: Variant = e.get("visual")
	var d := Vector3(dir.x, 0.0, dir.z)
	if not (vis is Node3D) or d.length_squared() < 1e-4:
		return true
	var f := Basis(Vector3.UP, (vis as Node3D).rotation.y) * Vector3.FORWARD
	return f.dot(d.normalized()) < 0.3


func _wrap_sync(e: Node3D, en: Dictionary) -> void:
	var n := int(en.get("n", 0))
	var rt := float(en.get("root", 0.0)) > 0.0
	TyWrap.on(e, n, rt, _look_aw(), maxf(float(en.get("t", TG_KEEP)), 0.3))
	HeroFx.send(player, FX_TANGLE, Proj.aim_of(e) if Proj.alive(e) else e.global_position, Vector3.UP, float(n) + (10.0 if rt else 0.0))


func _untangle(id: int) -> void:
	var en: Dictionary = _tg.get(id, {})
	_tg.erase(id)
	var e: Variant = (en.get("e") as WeakRef).get_ref() if en.get("e") is WeakRef else null
	if e != null and is_instance_valid(e):
		TyWrap.on(e as Node3D, 0, false, _look_aw())
		HeroFx.send(player, FX_TANGLE, (e as Node3D).global_position + Vector3.UP, Vector3.UP, 0.0)


func _clear_tangles() -> void:
	for id in _tg.keys():
		_untangle(int(id))
	_tg.clear()


func _tick_tangles(dt: float) -> void:
	for id in _tg.keys():
		var en: Dictionary = _tg[id]
		var e: Variant = (en["e"] as WeakRef).get_ref()
		if e == null or not is_instance_valid(e) or not Proj.alive(e as Node3D):
			_tg.erase(id)
			continue
		var en2 := en
		en2["t"] = float(en2["t"]) - dt
		en2["imm"] = maxf(float(en2["imm"]) - dt, 0.0)
		var was_root := float(en2["root"]) > 0.0
		en2["root"] = maxf(float(en2["root"]) - dt, 0.0)
		var c := Proj.aim_of(e as Node3D)
		var last: Vector3 = en2["last"]
		en2["last"] = c
		if int(en2["n"]) > 0 and (c.distance_to(last) >= 4.0 or c.distance_to(last) / maxf(dt, 1e-3) >= SHAKE_V):
			# 闪现 / 被打飞：挣掉一层
			en2["n"] = int(en2["n"]) - 1
			HeroFx.send(player, FX_TANGLE, c, Vector3.UP, -1.0)
			TyFx.shards(c, _look_aw(), 0.8)
			_st("escape")
			_wrap_sync(e as Node3D, en2)
		if float(en2["t"]) <= 0.0 or int(en2["n"]) <= 0:
			_untangle(int(id))
			continue
		if was_root and float(en2["root"]) <= 0.0:
			_wrap_sync(e as Node3D, en2)


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _act.is_empty():
		return false
	if not _sw.is_empty():
		_release()
	var air := player.air
	match i:
		0:
			return air.kit_move("ty33_ae" if aw else "ty33_e", near_target(E_RANGE), false, false)
		1:
			var tz := near_target(Z_RANGE)
			var idz := "ty33_az" if aw else "ty33_z"
			if not air.kit_move(idz, tz, false, false):
				return false
			_act = {"kind": "zwait", "id": idz, "aw": aw, "tgt": tz, "t": 0.0, "gen": _gen}
			return true
		2:
			return air.kit_move("ty33_aq" if aw else "ty33_q", near_target(Q_RANGE + 4.0), false, false)
		3:
			if aw:
				var ta := near_target(AR_RANGE)
				if not air.kit_move("ty33_ar", ta, false, false):
					return false
				_act = {"kind": "ar", "id": "ty33_ar", "tgt": ta, "t": 0.0, "stage": "wait", "gen": _gen}
				return true
			if not air.kit_move("ty33_r", null, false, false):
				return false
			# 收网前 0.3 秒：所有丝 / 网 / 缠圈一起发亮，脚下一圈往里收的气（蓄势）
			for t in traps():
				(t as Node).call("set_glow", 1.0)
			QiFx.wave(player.global_position, 4.0, TyFx.PAL["core"], 0.3, true, 0.05)
			return true
	return false


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_awk()
		"e":
			_shoot(false)
		"ae":
			_shoot(true)
		"z", "az":
			if not _act.is_empty() and str(_act.get("id", "")) == id:
				_pin()
		"q":
			_throw_net(false)
		"aq":
			_throw_net(true)
		"r":
			_reel()
		"ar":
			if not _act.is_empty() and str(_act.get("id", "")) == "ty33_ar":
				_cocoon_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return TyBody.of(player.hero)


func _hand() -> Vector3:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("hand_pos"):
		return (rig as Object).call("hand_pos")
	return player.center() + aim_dir() * 0.4 + Vector3.UP * 0.3


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _move_live(id: String) -> bool:
	var air := player.air
	return air.state == air.A.ATTACK and air.move_id == id


func _act_end() -> void:
	var otr: Variant = _act.get("trail")
	if otr != null and is_instance_valid(otr):
		(otr as Node).call("stop")
	var s: Variant = _act.get("silk")
	if s != null and is_instance_valid(s):
		(s as Node).call("fade_out", 0.15)
	var cn: Variant = _act.get("cocoon")
	if cn != null and is_instance_valid(cn):
		(cn as Node).queue_free()
	_act = {}


func _release_move(v := Vector3.ZERO, pose := "") -> void:
	var air := player.air
	if air.state == air.A.ATTACK:
		air._to_idle()
	if pose != "":
		air.rig.play(pose)
	air.drive_vel = v
	player.velocity = v


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	var c := player.center()
	var b := _body()
	if b != null:
		b.call("burst")
	for i in 6:
		var a := TAU * float(i) / 6.0
		TyFx.silk_flash(c, c + Vector3(cos(a), -0.35, sin(a)) * 4.0, aw, 0.1)
	Vfx.space_ring(c, 2.0, TyFx.pal(aw)["core"], 0.4, 0.04)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("elem_thread_cast", -8.0, 1.12)


## 觉醒开场：网盘张开、四周射出一圈银丝钉在地上（六根绊丝）
func _fx_awk() -> void:
	_fx_eat(true)
	var p := player.global_position
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		var pa := _gpos(p + d * 7.0) + Vector3.UP * WIRE_H
		var pb := _gpos(p + d * 2.5) + Vector3.UP * WIRE_H
		_make_wire(pa, pb, true)
	player.cam.add_trauma(0.2)


func intro_cine(_cine: Node) -> void:
	var b := _body()
	if b != null:
		b.call("burst")


# ---------- E 银丝射 / 觉醒 E 千丝 ----------

func _shoot(aw: bool) -> void:
	var t := near_target(E_RANGE)
	var n := AE_N if aw else E_N
	var spread := deg_to_rad(AE_SPREAD if aw else E_SPREAD)
	var from := _hand()
	# 从手里瞄（手在身侧 0.3 米：从身体中心算方向，丝会擦着人过去）
	var fwd := (Proj.aim_of(t) - from).normalized() if t != null and Proj.aim_of(t).distance_to(from) > 0.5 else aim_dir(t)
	_cast_n += 1
	var dirs: Array = []
	for k in n:
		var off := (float(k) / float(n - 1) - 0.5) * 2.0 * spread if n > 1 else 0.0
		dirs.append(fwd.rotated(Vector3.UP, off).normalized())
	if aw:
		# 千丝：扇面（±25°）里的每个人先各分到一根直奔他的丝（换掉离他最近的那根），剩下的照旧铺满扇面
		var flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var used := {}
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var to := Proj.aim_of(e) - from
			var th := Vector3(to.x, 0.0, to.z)
			if to.length() > E_RANGE or th.length_squared() < 0.01 or rad_to_deg(flat.angle_to(th.normalized())) > AE_SPREAD + 2.0:
				continue
			var best := -1
			var bd := INF
			for k in dirs.size():
				if used.has(k):
					continue
				var dk := (dirs[k] as Vector3).angle_to(to.normalized())
				if dk < bd:
					bd = dk
					best = k
			if best >= 0:
				dirs[best] = to.normalized()
				used[best] = true
	for d: Vector3 in dirs:
		var s := TySilk.make(aw, 0.14)
		var hd := TySilk.make(aw, 0.3)      # 钉头：丝尖上一截粗的亮银（DESIGN 第七节「尖端一颗 0.3 米的银色钉头」）
		if hd != null:
			hd.call("set_glow", 1.0)
		_bolts.append({"from": from, "pos": from, "dir": d, "d": 0.0, "silk": s, "head": hd, "aw": aw, "cast": _cast_n, "u": AE_U if aw else E_U,
				"cap": AE_CAP if aw else E_CAP, "gen": _gen})
		HeroFx.send(player, FX_SILK, from, d * E_RANGE * 0.5, 0.0 + 100.0 * 0.0 + (1000.0 if aw else 0.0))
	Vfx.space_ring(from, 0.8, TyFx.pal(aw)["core"], 0.25, 0.03)
	Sfx.play("inh_tianluo_yinsi_sig", -3.0)
	_st("shot", n)


func _bolts_clear() -> void:
	for b: Dictionary in _bolts:
		var hd: Variant = b.get("head")
		if hd != null and is_instance_valid(hd):
			(hd as Node).queue_free()
		var s: Variant = b.get("silk")
		if s != null and is_instance_valid(s):
			(s as Node).call("fade_out", 0.1)
	_bolts.clear()


func _tick_bolts(dt: float) -> void:
	if _bolts.is_empty():
		return
	var tg := Proj.targets(player.get_tree())
	for b: Dictionary in _bolts.duplicate():
		if int(b["gen"]) != _gen:
			_bolts.erase(b)
			continue
		var p0: Vector3 = b["pos"]
		var d: Vector3 = b["dir"]
		var step := E_V * dt
		var p1 := p0 + d * step
		var aw := bool(b["aw"])
		var s: Variant = b["silk"]
		var done := false
		# 打到人（射线先撞上的是人的碰撞体也算打到人，别当成地形钉成绊丝）
		var ray := _ray(p0, p1)
		var ray_e := _target_of(ray.get("collider"), tg) if not ray.is_empty() else null
		for e in tg:
			if not Proj.alive(e):
				continue
			var key := "%d_%d" % [int(b["cast"]), e.get_instance_id()]
			if int(_caps.get(key, 0)) >= int(b["cap"]):
				continue
			var ec := Proj.aim_of(e)
			var seg := p1 - p0
			var tt := clampf((ec - p0).dot(seg) / maxf(seg.length_squared(), 1e-5), 0.0, 1.0)
			if e == ray_e or ec.distance_to(p0 + seg * tt) <= Proj.body_r(e) + 0.35:
				_caps[key] = int(_caps.get(key, 0)) + 1
				var hp := p0 + seg * tt
				if _hit_one(e, {"dmg": units(float(b["u"])), "kb": 2.5, "stun": 0.3, "pstun": 0.2, "heavy": false, "ranged": true, "dir": d,
						"contact": hp}) >= 0:
					_tangle(e, 1)
					_st("bolt_hit")
				TyFx.pin_fx(hp, aw, 1.0)
				TyFx.silk_flash(b["from"], hp, aw, 0.25, 0.1, 0.8)
				_blog(["hit", hp])
				done = true
				break
		if not done and ray_e != null:
			done = true      # 撞到的是这一批已经吃满两根的人：丝断，不钉
		if not done:
			var hit := ray
			if not hit.is_empty():
				# 钉在地形上 → 绊丝
				var hp2: Vector3 = hit["position"]
				_blog(["pin", hp2])
				TyFx.pin_fx(hp2, aw, 0.9, false)
				TyFx.silk_flash(b["from"], hp2, aw, 0.12, 0.1, 0.4)
				_wire_from(hp2, aw)
				done = true
			elif float(b["d"]) + step >= E_RANGE:
				# 射到头：掉下去钉在正下方的地上（离地 8 米以内）
				var g := _gpos(p1)
				_blog(["end", p1])
				if p1.y - g.y < 8.0:
					TyFx.pin_fx(g + Vector3.UP * 0.1, aw, 0.9, false)
					_wire_from(g, aw)
				done = true
		var hd: Variant = b.get("head")
		if done:
			if s != null and is_instance_valid(s):
				(s as Node).call("fade_out", 0.15)
			if hd != null and is_instance_valid(hd):
				(hd as Node).queue_free()
			_bolts.erase(b)
			continue
		b["pos"] = p1
		b["d"] = float(b["d"]) + step
		if s != null and is_instance_valid(s):
			(s as Node).call("set_ends", b["from"], p1)
		if hd != null and is_instance_valid(hd):
			(hd as Node).call("set_ends", p1 - d * 0.45, p1)


## 走查：记一根丝怎么结束的（只留最近 24 条，长局里别越攒越多）
func _blog(e: Array) -> void:
	bolt_log.append(e)
	if bolt_log.size() > 24:
		bolt_log.pop_front()


## 射线撞到的碰撞体属于哪个目标（往上找三层）
func _target_of(col: Variant, tg: Array) -> Node3D:
	if col == null or not is_instance_valid(col) or not (col is Node):
		return null
	var n: Node = col as Node
	for i in 4:
		if n == null:
			return null
		if n is Node3D and tg.has(n):
			return n as Node3D
		n = n.get_parent()
	return null


## 钉点 → 往我这边拉一根 8 米的绊丝（离地 1 米）
func _wire_from(pin: Vector3, aw: bool) -> void:
	var me := player.global_position
	var back := Vector3(me.x - pin.x, 0.0, me.z - pin.z)
	back = back.normalized() if back.length_squared() > 0.01 else -_flat_fwd()
	var pa := _gpos(pin) + Vector3.UP * WIRE_H
	var pb := _gpos(pin + back * WIRE_LEN) + Vector3.UP * WIRE_H
	_make_wire(pa, pb, aw)


func _make_wire(pa: Vector3, pb: Vector3, aw: bool) -> void:
	var w := TyTrap.wire(pa, pb, WIRE_LIFE, aw, true)
	if w != null:
		_traps.append(w)
		HeroFx.send(player, FX_SILK, pa, pb - pa, 1.0 + 100.0 * WIRE_LIFE + (1000.0 if aw else 0.0))
		_st("wire")


func _flat_fwd() -> Vector3:
	var f := player.air._fwd()
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


## 绊丝 / 网 / 半球网的判定
func _tick_traps(dt: float) -> void:
	var i := 0
	while i < _traps.size():
		if not is_instance_valid(_traps[i]):
			_traps.remove_at(i)
		else:
			i += 1
	var tg := Proj.targets(player.get_tree())
	for w in traps(TyTrap.K.WIRE):
		if not bool((w as Node).call("live")):
			continue
		for e in tg:
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if float((w as Node).call("seg_dist", ec)) <= Proj.body_r(e) + 0.25:
				_hit_one(e, {"dmg": units(CTRL_U), "kb": 0.0, "stun": 0.25, "pstun": 0.2, "heavy": false, "ranged": true, "dir": Vector3.UP, "contact": ec})
				_tangle(e, 1)
				(w as Node).call("snap")
				Sfx.play("block", -8.0, 2.0)
				_st("trip")
				break
	for nd: Dictionary in _nets.duplicate():
		var n: Variant = nd["n"]
		if n == null or not is_instance_valid(n) or bool((n as Node).get("done")):
			_nets.erase(nd)
			continue
		if not bool((n as Node).call("live")):
			continue
		var c: Vector3 = (n as Node).get("c")
		var r := float((n as Node).get("r"))
		var aw := bool(nd["aw"])
		var dome := int((n as Node).get("kind")) == TyTrap.K.DOME
		if not bool(nd["landed"]):
			nd["landed"] = true
			_net_land(c, r, aw, dome)
			continue
		if dome:
			_tick_dome(nd, c, r, tg)
		else:
			nd["tick"] = float(nd["tick"]) - dt
			if float(nd["tick"]) <= 0.0:
				nd["tick"] = 1.0
				for e in tg:
					if Proj.alive(e) and Vector2(e.global_position.x - c.x, e.global_position.z - c.z).length() <= r + Proj.body_r(e) * 0.5 \
							and absf(e.global_position.y - c.y) < 2.5:
						_tangle(e, 1)
						_st("net_tick")


## 网落地：罩住的人 0.35 + 两层（觉醒半球：落下 0.3）
func _net_land(c: Vector3, r: float, aw: bool, dome: bool) -> void:
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ep := e.global_position
		if Vector2(ep.x - c.x, ep.z - c.z).length() > r + Proj.body_r(e) * 0.5 or ep.y - c.y > (r if dome else 2.5) or ep.y - c.y < -2.5:
			continue
		if _hit_one(e, {"dmg": units(AQ_U if dome else Q_U), "kb": 2.0, "stun": 0.4, "pstun": 0.3, "heavy": false, "ranged": true,
				"dir": Vector3.DOWN, "contact": Proj.aim_of(e)}) >= 0:
			n += 1
			if not dome:
				_tangle(e, 2)
	TyFx.net_land(c, r, aw)
	# 网四角钉进地里：从网边往地上一扎的四根丝 + 钉头银屑（网罩住了、跑不掉）
	for i in (8 if dome else 4):
		var a := TAU * float(i) / (8.0 if dome else 4.0) + 0.4
		var rim := c + Vector3(cos(a), 0.0, sin(a)) * r * 0.96
		TyFx.silk_flash(rim + Vector3.UP * (1.8 if dome else 1.0), rim, aw, 0.35, 0.14, 0.8)
		TyFx.pin_fx(rim + Vector3.UP * 0.1, aw, 0.7, false)
	Vfx.space_ring(c + Vector3.UP * 0.6, r * 0.6, TyFx.pal(aw)["core"], 0.35, 0.04)
	player.cam.add_trauma(0.12)
	Sfx.play("block", -6.0, 1.2)
	_st("net_land")
	_st("net_hit", n)


## 半球网：网边是墙 —— 里面的人往外撞 = +2 缠、弹回去。同一个人 1 秒最多弹一次（PvP 实测：他按着往外走、弹回的击退又是他那边算的，
## 原来每帧都判一次「在网边」，一次撞墙吃了 32 下）；被顶出网边 1.5 米以外的算出去了（不再拦）
func _tick_dome(nd: Dictionary, c: Vector3, r: float, tg: Array) -> void:
	var inside: Dictionary = nd["inside"]
	var cool: Dictionary = nd.get("cool", {})
	nd["cool"] = cool
	var now := Time.get_ticks_msec() * 0.001
	for e: Node3D in tg:
		if not Proj.alive(e):
			continue
		var id := e.get_instance_id()
		var ep := e.global_position
		var fd := Vector2(ep.x - c.x, ep.z - c.z).length()
		var edge := r - Proj.body_r(e) - 0.2
		if fd < edge - 0.3:
			inside[id] = true
		elif fd > edge + 1.5:
			inside[id] = false
		elif bool(inside.get(id, false)) and fd >= edge and now >= float(cool.get(id, 0.0)):
			cool[id] = now + 1.0
			var to_c := Vector3(c.x - ep.x, 0.0, c.z - ep.z).normalized()
			_hit_one(e, {"dmg": units(CTRL_U), "kb": 8.0, "stun": 0.3, "pstun": 0.25, "heavy": false, "ranged": true, "dir": (to_c + Vector3.UP * 0.2).normalized(),
					"contact": Proj.aim_of(e)})
			_tangle(e, 2)
			TyFx.pin_fx(Proj.aim_of(e), true, 1.2)
			CgFx.ring_warp(Proj.aim_of(e), -to_c, 1.6, TyFx.PAL_AW["core"], 0.35, 0.05)
			_st("wall")


# ---------- Z 牵丝 / 觉醒 Z 傀儡丝 ----------

func _pin() -> void:
	var t: Variant = _act.get("tgt")
	var aw := bool(_act["aw"])
	var from := _hand()
	if t == null or not is_instance_valid(t) or not Proj.alive(t as Node3D):
		# 没目标：往前射一根，什么也没钉住
		TyFx.silk_flash(from, from + _flat_fwd() * Z_RANGE * 0.6, aw, 0.1)
		_st("pin_miss")
		_act = {"kind": "zrec", "t": 0.0, "id": str(_act["id"]), "gen": _gen}
		return
	var tn := t as Node3D
	var tc := Proj.aim_of(tn)
	var s := TySilk.make(aw, 0.12)
	if s != null:
		s.call("set_ends", from, tc)
		s.call("set_glow", 0.8)
	TyFx.pin_fx(tc, aw, 1.2)
	Sfx.play("elem_thread_cast", -5.0, 1.03)
	_st("pin")
	if aw:
		# 傀儡丝：钉住 → 往上一挑（0.55）→ 0.3 秒后从头顶抡过去砸到身后（0.55）
		_hit_one(tn, {"dmg": units(AZ_U), "kb": 12.0, "stun": 0.8, "pstun": 0.5, "heavy": true, "launch": "up", "dir": Vector3.UP, "contact": tc})
		HeroFx.send(player, FX_REEL, from, tc - from, 1.0)
		_act = {"kind": "az", "id": "ty33_az", "t": 0.0, "tgt": tn, "silk": s, "gen": _gen, "aw": true}
		_st("az1")
		return
	if rooted(tn) or tangle_of(tn) >= TG_MAX:
		# 定身的人：反过来拽到身前
		var me := player.center()
		var to_me := me - tc
		var dist := to_me.length()
		_hit_one(tn, {"dmg": units(Z_U), "kb": clampf(dist * 1.6, 8.0, 22.0), "stun": 0.6, "pstun": 0.45, "heavy": true,
				"dir": (to_me.normalized() + Vector3.UP * 0.12).normalized(), "contact": tc})
		HeroFx.send(player, FX_REEL, tc, me - tc, 1.0)
		TyFx.silk_flash(tc, me, aw, 0.25, 0.12, 1.0)
		player.cam.add_trauma(0.18)
		Sfx.play("punch_heavy", -6.0, 0.9)
		_st("pull_them")
		_act = {"kind": "zrec", "t": 0.0, "id": "ty33_z", "silk": s, "gen": _gen}
		return
	# 拽自己过去（霸体，0.35 秒），落地一脚
	HeroFx.send(player, FX_REEL, from, tc - from, 0.0)
	# 拽向「钉住那一刻他在哪」（不追人）：0.35 秒里他闪出去 / 横移开 2.4 米，到了就踹空（PvP 实测：原来一路追着他、到时间不管多远都踹中）
	_act = {"kind": "zpull", "id": "ty33_z", "t": 0.0, "tgt": tn, "pin": tc, "from": player.global_position, "silk": s, "gen": _gen, "last": player.global_position}
	player.cam.fov_punch(5.0)
	_st("pull_self")


func _tick_z(dt: float) -> void:
	var k := str(_act["kind"])
	var id := str(_act["id"])
	if int(_act["gen"]) != _gen or not _move_live(id):
		_act_end()
		return
	_act["t"] = float(_act["t"]) + dt
	var air := player.air
	match k:
		"zwait":
			air.drive_vel = Vector3.ZERO
		"zrec":
			air.drive_vel = Vector3.ZERO
			if float(_act["t"]) >= 0.3:
				_act_end()
				_release_move()
		"zpull":
			var t: Variant = _act["tgt"]
			if t == null or not is_instance_valid(t) or not Proj.alive(t as Node3D):
				_act_end()
				_release_move()
				return
			var tn := t as Node3D
			var tc: Vector3 = _act["pin"]
			var me := player.center()
			var to := tc - me
			var stop := Proj.body_r(tn) + 0.9
			var s: Variant = _act["silk"]
			if s != null and is_instance_valid(s):
				(s as Node).call("set_ends", _hand(), tc)
			var last: Vector3 = _act["last"]
			if player.global_position.distance_to(last) >= (6.0 if Vfx.lite else 3.5):
				CgFx.ring_warp(me, to.normalized(), 1.3, TyFx.PAL["core"], 0.3, 0.04)
				_act["last"] = player.global_position
			var left := maxf(Z_PULL_T - float(_act["t"]), dt)
			if to.length() <= stop + 0.15 or float(_act["t"]) >= Z_PULL_T + 0.15:
				_z_kick(tn)
				return
			air.drive_vel = (to - to.normalized() * stop) / left
			air.face_yaw = atan2(-to.x, -to.z)
			air.has_face = true
		"az":
			air.drive_vel = Vector3.ZERO
			var t2: Variant = _act["tgt"]
			var s2: Variant = _act["silk"]
			if t2 != null and is_instance_valid(t2) and s2 != null and is_instance_valid(s2):
				(s2 as Node).call("set_ends", _hand(), Proj.aim_of(t2 as Node3D))
			if float(_act["t"]) >= 0.3:
				if t2 != null and is_instance_valid(t2) and Proj.alive(t2 as Node3D):
					var tn2 := t2 as Node3D
					var behind := player.center() - _flat_fwd() * 4.0
					var dd := (behind - Proj.aim_of(tn2))
					_hit_one(tn2, {"dmg": units(AZ_U2), "kb": 14.0, "stun": 0.9, "pstun": 0.55, "heavy": true,
							"dir": (Vector3(dd.x, 0.0, dd.z).normalized() + Vector3.DOWN * 0.6).normalized(), "contact": Proj.aim_of(tn2)})
					# 抡过头顶的那道弧：手 → 头顶 → 身后
					var top := player.center() + Vector3.UP * 3.5
					TyFx.silk_flash(_hand(), top, true, 0.12, 0.12, 1.0)
					TyFx.silk_flash(top, behind, true, 0.12, 0.12, 1.0)
					CgFx.ring_warp(behind, Vector3.UP, 2.2, TyFx.PAL_AW["core"], 0.4, 0.06)
					blast(_gpos(behind), 1.4, 0.6)
					player.cam.add_trauma(0.3)
					Combat.hitstop(0.06, 0.03)
					Sfx.play("slam", -4.0, 1.0)
					_st("az2")
				_act_end()
				_release_move()


func _z_kick(tn: Node3D) -> void:
	var tc := Proj.aim_of(tn)
	var fwd := (tc - player.center()).normalized()
	# 到了才看他还在不在脚边：闪开 / 横移出去的 = 踹空（收招照样 0.4 秒）
	if tc.distance_to(player.center()) > Proj.body_r(tn) + 2.4:
		TyFx.shards(player.center() + fwd * 1.2, false, 0.8)
		_st("zkick_miss")
		_act_end()
		_release_move(Vector3.ZERO, "ty33_zkick")
		return
	_hit_one(tn, {"dmg": units(Z_U), "kb": 6.0, "stun": 0.55, "pstun": 0.4, "heavy": true, "dir": (fwd + Vector3.UP * 0.2).normalized(), "contact": tc})
	TyFx.reel_fx(tc - Vector3.UP * 0.5, false, 1.8)
	Vfx.space_ring(tc, 1.4, TyFx.PAL["core"], 0.35, 0.05)
	player.cam.add_trauma(0.2)
	Combat.hitstop(0.05, 0.03)
	Sfx.play("punch_heavy", -4.0, 1.0)
	_st("zkick")
	_act_end()
	_release_move(Vector3.ZERO, "ty33_zkick")


# ---------- Q 天罗网 / 觉醒 Q 天罗地网 ----------

func _throw_net(aw: bool) -> void:
	var t := near_target(Q_RANGE + 4.0)
	var c := player.global_position + _flat_fwd() * (6.0 if aw else 10.0)
	if t != null:
		var tp := t.global_position
		var me := player.global_position
		var d := Vector3(tp.x - me.x, 0.0, tp.z - me.z)
		c = me + d.limit_length(Q_RANGE)
	# PvP 实测：空战里对手浮在离地 3 米 —— 他在空中，网就罩在他那个高度（觉醒的半球网照旧扣在地上，9 米高罩得住）
	if t != null and not aw and t.global_position.y - floor_y(t.global_position) > 1.2:
		c.y = t.global_position.y
	else:
		c = _gpos(c)
	var trap: Node3D = null
	if aw:
		trap = TyTrap.dome(c, AQ_R, AQ_LIFE, true, true)
		HeroFx.send(player, FX_NET, c, Vector3.UP, AQ_R + 100.0 * AQ_LIFE + 1000.0)
	else:
		trap = TyTrap.net(c, Q_R, Q_LIFE, false, true, Q_FLY)
		TyFx.warn_ring(c, Q_R, Q_FLY, false)
		HeroFx.send(player, FX_NET, c, Vector3.UP, Q_R + 100.0 * Q_LIFE)
	if trap != null:
		_traps.append(trap)
		_nets.append({"n": trap, "landed": false, "tick": 1.0, "aw": aw, "inside": {}})
	TyFx.silk_flash(_hand(), c + Vector3.UP * 3.0, aw, 0.15, 0.1, 0.5)
	Sfx.play("elem_thread_cast", -6.0, 0.97)
	_st("net")


# ---------- R 收网 ----------

func _reel() -> void:
	var aw := false
	var me := player.center()
	var c := me
	var best := INF
	for nd: Dictionary in _nets:
		var n: Variant = nd["n"]
		if n != null and is_instance_valid(n) and not bool((n as Node).get("done")):
			var nc: Vector3 = (n as Node).get("c")
			var dd := nc.distance_to(me)
			if dd < best:
				best = dd
				c = nc + Vector3.UP * 1.0
	var hits := 0
	for id in _tg.keys():
		var en: Dictionary = _tg[id]
		var e: Variant = (en["e"] as WeakRef).get_ref()
		if e == null or not is_instance_valid(e) or not Proj.alive(e as Node3D):
			continue
		var en_n := int(en["n"])
		if en_n <= 0:
			continue
		var en3 := e as Node3D
		var ec := Proj.aim_of(en3)
		var to_c := c - ec
		var u := minf(R_U + R_U_PER * float(en_n), R_CAP)
		if _hit_one(en3, {"dmg": units(u), "kb": clampf(to_c.length() * 1.8, 6.0, 20.0), "stun": 0.5, "pstun": 0.5, "heavy": true,
				"dir": (to_c.normalized() + Vector3.UP * 0.1).normalized() if to_c.length_squared() > 0.04 else Vector3.UP, "contact": ec}) >= 0:
			hits += 1
			_st("reel_layers", en_n)
		TyFx.silk_flash(ec, c, aw, 0.18, 0.12, 1.0)
	_clear_tangles()
	for t in _traps:
		if is_instance_valid(t):
			(t as Node).call("reel_to", c, 0.28)
	_traps.clear()
	_nets.clear()
	TyFx.reel_fx(c - Vector3.UP * 0.8, aw, 3.0)
	HeroFx.send(player, FX_REEL, me, c - me, 2.0)
	player.cam.add_trauma(0.25)
	if hits > 0:
		Combat.hitstop(0.05, 0.03)
		player.cam.impact(0.18)
	Sfx.play("elem_thread_cast", -4.0, 0.91)
	Sfx.play("punch_heavy", -6.0, 0.8)
	_st("reel")
	_st("reel_hit", hits)


# ---------- 觉醒 R 万丝归茧（终结）----------

func _cocoon_begin() -> void:
	var t: Variant = _act.get("tgt")
	if t == null or not is_instance_valid(t) or not Proj.alive(t as Node3D):
		t = near_target(AR_RANGE)
	if t == null:
		# 没人：原地一踏，照样收尾
		TyFx.reel_fx(player.global_position, true, 3.0)
		_st("cocoon_miss")
		_act_end()
		_release_move()
		finish_all()
		return
	var tn := t as Node3D
	var tc := Proj.aim_of(tn)
	# 四面八方的丝射过来
	for i in 8:
		var a := TAU * float(i) / 8.0
		var src := tc + Vector3(cos(a) * 8.0, -1.0 + 3.0 * float(i % 3) * 0.5, sin(a) * 8.0)
		TyFx.silk_flash(src, tc, true, 0.3, 0.1, 1.0)
	_hit_one(tn, {"dmg": units(CTRL_U), "kb": 0.0, "stun": AR_COCOON, "pstun": 0.8, "heavy": false, "ranged": true, "dir": Vector3.UP, "contact": tc})
	CgFx.needles(tc, Vector3.UP, 1, TyFx.PAL_AW["core"], false, 3.0, 0.3, 0.07, 18)
	CgFx.ring_warp(tc, Vector3.UP, 3.2, TyFx.PAL_AW["core"], 0.4, 0.06)
	Vfx.space_ring(tc, 2.4, TyFx.PAL_AW["edge"], 0.4, 0.05)
	var m := TyFx.silk_mat(true)
	m.set_shader_parameter("glow", 0.6)
	var cn := TyFx.mesh_node(TyFx.cocoon_mesh(), m)
	cn.global_position = tc
	cn.scale = Vector3.ONE * 0.3
	cn.create_tween().tween_property(cn, "scale", Vector3(2.2, 2.4, 2.2), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	HeroFx.send(player, FX_COCOON, tc, Vector3.UP, AR_COCOON)
	var me := player.global_position
	var a0 := atan2(me.z - tc.z, me.x - tc.x)
	var s := TySilk.make(true, 0.12)
	_act["tgt"] = tn
	_act["stage"] = "orbit"
	_act["t"] = 0.0
	_act["c"] = tc
	_act["a0"] = a0
	_act["cocoon"] = cn
	_act["silk"] = s
	Sfx.fin("tianluo_yinsi", AR_COCOON)
	_st("cocoon")


func _tick_ar(dt: float) -> void:
	if int(_act["gen"]) != _gen or not _move_live("ty33_ar"):
		_act_end()
		return
	var air := player.air
	_act["t"] = float(_act["t"]) + dt
	var st := str(_act["stage"])
	if st == "wait":
		air.drive_vel = Vector3.ZERO
		return
	var c: Vector3 = _act["c"]
	var t: Variant = _act["tgt"]
	if t != null and is_instance_valid(t) and Proj.alive(t as Node3D):
		c = Proj.aim_of(t as Node3D)
		_act["c"] = c
	var cn: Variant = _act.get("cocoon")
	if cn != null and is_instance_valid(cn):
		(cn as Node3D).global_position = c
	var s: Variant = _act.get("silk")
	if st == "orbit":
		var u := clampf(float(_act["t"]) / AR_ORBIT_T, 0.0, 1.0)
		var a := float(_act["a0"]) + u * TAU * 2.0
		var want := c + Vector3(cos(a) * AR_ORBIT_R, 2.5 + 1.0 * sin(u * PI), sin(a) * AR_ORBIT_R)
		air.drive_vel = (want - player.center()) / maxf(dt, 1e-3) * 0.5
		var to := c - player.center()
		air.face_yaw = atan2(-to.x, -to.z)
		air.has_face = true
		if s != null and is_instance_valid(s):
			(s as Node).call("set_ends", _hand(), c)
		# 绕茧荡的那两圈：身后拖一道冷紫的弧（连续刷痕）
		var otr: Variant = _act.get("trail")
		if otr == null:
			otr = TyTrail.make(true, 1.6, 0.5)
			_act["trail"] = otr
		if otr != null and is_instance_valid(otr):
			(otr as Node).call("push", player.center())
		if u >= 1.0:
			_act["stage"] = "crush"
			_act["t"] = 0.0
			air.rig.play("ty33_crush")
			if s != null and is_instance_valid(s):
				(s as Node).call("fade_out", 0.1)
			_act["silk"] = null
	elif st == "crush":
		var top := c + Vector3.UP * 1.2
		var to2 := top - player.center()
		if to2.length() <= 45.0 * dt * 1.3 or float(_act["t"]) > 0.5:
			_crush(t as Node3D if is_instance_valid(t) else null, c)
			return
		air.drive_vel = to2.normalized() * 45.0


func _crush(tn: Node3D, c: Vector3) -> void:
	var hit := false
	if tn != null and Proj.alive(tn):
		hit = _hit_one(tn, {"dmg": units(AR_U), "kb": 20.0, "stun": 1.0, "pstun": 0.8, "heavy": true, "brk": true, "launch": "up",
				"dir": Vector3.UP, "contact": c}) >= 0
	for e in Proj.targets(player.get_tree()):
		if e == tn or not Proj.alive(e):
			continue
		if Proj.aim_of(e).distance_to(c) <= AR_EDGE_R + Proj.body_r(e):
			_hit_one(e, {"dmg": units(AR_EDGE_U), "kb": 12.0, "stun": 0.6, "pstun": 0.45, "heavy": true, "dir": ((Proj.aim_of(e) - c).normalized() + Vector3.UP * 0.3).normalized(),
					"contact": Proj.aim_of(e)})
	var g := _gpos(c)
	TyFx.reel_fx(g, true, 5.0)
	CgFx.ring_warp(c, Vector3.UP, 6.0, TyFx.PAL_AW["core"], 0.5, 0.07)
	QiFx.wave(g, 8.0, TyFx.PAL_AW["edge"], 0.5, false, 0.06)
	if not Vfx.lite:
		Vfx.space_crack(c, TyFx.PAL_AW["core"], 2.5, 3, 0.45)
	TyFx.shards(c, true, 2.0)
	blast(g, 3.0, 1.2)
	Vfx.ground_break(g, 1.3, 2.8)
	HeroFx.block_ring(g, 3.6, [Color(0.5, 0.48, 0.52), Color(0.3, 0.28, 0.34), TyFx.PAL_AW["lo"]], 10 if Vfx.lite else 16, 0.7, 1.4, 0.7)
	CgFx.tear(c, Vector3.RIGHT, 2.0, 4.5, 0.35)
	CgFx.tear(c, Vector3.FORWARD, 2.0, 4.5, 0.35)
	TyFx.manga(c)
	player.cam.slam(0.8)
	player.cam.impact(0.35)
	player.cam.add_trauma(0.6)
	Combat.hitstop(0.12, 0.05)
	Sfx.play("fist_boom", -2.0, 0.9)
	Sfx.play("quake", -5.0, 1.0)
	HeroFx.send(player, FX_REEL, c + Vector3.UP * 2.0, Vector3.DOWN * 2.0, 2.0)
	_st("crush_hit" if hit else "crush_miss")
	_act_end()
	_release_move(Vector3(0.0, 6.0, 0.0), "ty33_fling")
	finish_all()


# ---------- 3C：荡丝 ----------

func jump_press() -> bool:
	if not _fruit_on() or player.st != Player.St.AIR or player.dead or _locked():
		return false
	if not _sw.is_empty():
		_release()
		return true
	if not _act.is_empty():
		return false
	var air := player.air
	if air.busy():
		if air.state == air.A.ATTACK and bool(air.get("_hit_done")) and _is_layer(air.move_id):
			if _swings <= 0:
				_st("swing_denied")
				return false
			air._to_idle()
		else:
			return false
	if _swings <= 0:
		_st("swing_denied")
		return false
	_swing_begin()
	return true


func _swing_begin() -> void:
	var aw := _look_aw()
	var c := player.center()
	var f := Basis(Vector3.UP, player.cam.yaw) * Vector3.FORWARD
	var p := deg_to_rad(SW_PITCH)
	var dir := (f * cos(p) + Vector3.UP * sin(p)).normalized()
	var hit := _ray(c, c + dir * SW_RANGE)
	var anc: Vector3 = hit["position"] if not hit.is_empty() else c + dir * SW_AIR
	var L := maxf(c.distance_to(anc), SW_MIN_L)
	_swings -= 1
	if _sw_regen <= 0.0:
		_sw_regen = SW_REGEN
	var s := TySilk.make(aw, 0.12)
	if s != null:
		s.call("set_ends", _hand(), anc)
		s.call("set_glow", 0.7)
	# 挂点：一小团银网（凌空的大一点）
	var wm := TyFx.silk_mat(aw)
	wm.set_shader_parameter("glow", 0.8)
	var web := TyFx.mesh_node(TyFx.web_mesh(), wm)
	var wr := 0.75 if not hit.is_empty() else 1.35
	var nrm: Vector3 = hit["normal"] if not hit.is_empty() else -dir
	var bx := Basis.looking_at(-nrm, Vector3.UP if absf(nrm.y) < 0.95 else Vector3.FORWARD) * Basis(Vector3.RIGHT, PI * 0.5)
	web.global_transform = Transform3D(bx.scaled(Vector3(wr, 1.0, wr)), anc)
	TyFx.pin_fx(anc, aw, 1.0)
	TyFx.anchor_fx(anc, aw, hit.is_empty())
	# 起荡：沿切线给一点初速（不然挂在正前上方的点上只是往下掉）
	var rd := (c - anc).normalized()
	var tan := f - rd * f.dot(rd)
	if tan.length_squared() > 1e-4:
		player.velocity += tan.normalized() * 5.0
	var tr := TyTrail.make(aw, 1.4, 0.45)
	_sw = {"anchor": anc, "L": L, "t": 0.0, "silk": s, "web": web, "hit": false, "air": hit.is_empty(), "taut": false, "gen": _gen, "trail": tr}
	sw_dev = 0.0
	sw_vmax = 0.0
	player.air.rig.play("ty33_swing")
	HeroFx.send(player, FX_SWING, anc, c - anc, SW_MAX_T)
	Sfx.play("elem_thread_cast", -6.0, 1.07)
	_st("swing")
	_st("swing_air" if hit.is_empty() else "swing_pin")


func _sw_end(fade := true) -> void:
	if _sw.is_empty():
		return
	var s: Variant = _sw.get("silk")
	if s != null and is_instance_valid(s):
		if fade:
			(s as Node).call("fade_out", 0.2)
		else:
			(s as Node).queue_free()
	var w: Variant = _sw.get("web")
	if w != null and is_instance_valid(w):
		(w as Node).queue_free()
	var tr: Variant = _sw.get("trail")
	if tr != null and is_instance_valid(tr):
		(tr as Node).call("stop")
	_sw = {}


func _release() -> void:
	if _sw.is_empty():
		return
	var anc: Vector3 = _sw["anchor"]
	var v := player.velocity
	var rd := (player.center() - anc).normalized()
	var tan := v - rd * v.dot(rd)
	if tan.length() < 0.5:
		tan = _flat_fwd()
	if v.length() < SW_REL_V:
		v = (v.normalized() if v.length() > 0.5 else tan.normalized()) * SW_REL_V
	sw_rel_v = v
	sw_rel_tan = tan.normalized()
	_fling = {"t": 0.0, "v": v, "trail": _sw.get("trail")}
	_sw["trail"] = null
	player.velocity = v
	_sw_end(true)
	TyFx.shards(anc, _look_aw(), 0.7)
	TyFx.release_fx(player.center(), v, _look_aw())
	player.cam.fov_punch(4.0)
	player.air.rig.play("ty33_fling")
	HeroFx.send(player, FX_SWING, anc, Vector3.UP, 0.0)
	Sfx.play("elem_thread_cast", -6.0, 1.09)
	_st("release")


func drive_move(dt: float, _want: Vector3) -> Variant:
	if not _fruit_on() or player.st != Player.St.AIR or player.dead:
		if not _sw.is_empty():
			_sw_end(true)
		_fling = {}
		return null
	if not _sw.is_empty():
		return _swing_step(dt)
	if not _fling.is_empty():
		return _fling_step(dt)
	return null


func _swing_step(dt: float) -> Variant:
	var anc: Vector3 = _sw["anchor"]
	var L := float(_sw["L"])
	_sw["t"] = float(_sw["t"]) + dt
	var c := player.center()
	# 撞墙（滑动碰撞里有非地面的法线）/ 离地太近 / 到时间 / 摇杆往后拉：松手
	var wall := false
	for i in player.get_slide_collision_count():
		if player.get_slide_collision(i).get_normal().y < 0.7:
			wall = true
	if float(_sw["t"]) > 0.08 and (wall or float(_sw["t"]) >= SW_MAX_T or (alt() < 0.8 and player.velocity.y < 0.0) or stick().y > 0.7):
		if wall:
			_st("swing_wall")
		_release()
		return _fling_step(dt)
	var v := player.velocity
	v.y -= SW_G * dt
	var rd := (c - anc).normalized()
	var sd := stick_dir(true)
	var tan := sd - rd * sd.dot(rd)
	v += tan * SW_PUMP * dt
	var c2 := c + v * dt
	var d2 := c2 - anc
	if d2.length() > L:
		c2 = anc + d2.normalized() * L
		_sw["taut"] = true
	var nv := ((c2 - c) / maxf(dt, 1e-3)).limit_length(40.0)
	if bool(_sw["taut"]) and float(_sw["t"]) > 0.1:
		sw_dev = maxf(sw_dev, absf(c.distance_to(anc) - L))
	sw_vmax = maxf(sw_vmax, nv.length())
	# 荡的路上撞到敌人：0.2 + 一层缠（每荡一次只一下）
	if not bool(_sw["hit"]):
		for e in Proj.targets(player.get_tree()):
			if Proj.alive(e) and Proj.aim_of(e).distance_to(c) <= 1.2 + Proj.body_r(e):
				_sw["hit"] = true
				if _hit_one(e, {"dmg": units(SW_HIT_U), "kb": 7.0, "stun": 0.4, "pstun": 0.3, "heavy": false, "dir": (nv.normalized() + Vector3.UP * 0.2).normalized(),
						"contact": Proj.aim_of(e)}) >= 0:
					_tangle(e, 1)
					Vfx.space_ring(Proj.aim_of(e), 1.3, TyFx.pal(_look_aw())["core"], 0.3, 0.04)
					_st("swing_hit")
				break
	var s: Variant = _sw.get("silk")
	if s != null and is_instance_valid(s):
		(s as Node).call("set_ends", _hand(), anc)
	# 身后一道弧（连续的刷痕，ty_trail.gd）
	var tr: Variant = _sw.get("trail")
	if tr != null and is_instance_valid(tr):
		(tr as Node).call("push", c + nv * dt)
	return nv


func _fling_step(dt: float) -> Variant:
	_fling["t"] = float(_fling["t"]) + dt
	var v: Vector3 = _fling["v"]
	var ftr: Variant = _fling.get("trail")
	if ftr != null and is_instance_valid(ftr):
		if float(_fling["t"]) < 0.35:
			(ftr as Node).call("push", player.center())
		else:
			(ftr as Node).call("stop")
	v.y -= 9.0 * dt
	if float(_fling["t"]) > 0.35:
		v *= exp(-2.0 * dt)
	_fling["v"] = v
	if v.y <= 0.5 and bool(player.call("_touching_floor")):
		if ftr != null and is_instance_valid(ftr):
			(ftr as Node).call("stop")
		_fling = {}
		land_now(true)
		return Vector3(v.x, -2.0, v.z)
	if float(_fling["t"]) >= SW_FLING_T:
		if ftr != null and is_instance_valid(ftr):
			(ftr as Node).call("stop")
		_fling = {}
		return null
	return v


func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if str(_act.get("kind", "")) == "ar" and str(_act.get("stage", "")) != "wait":
		# 终结技（过场级）：双人取景框住茧、拉远一点
		var t: Variant = _act.get("tgt")
		var r := {"dist": 1.5, "height": 1.2, "lag": 0.2, "rate": 3.0}
		if t != null and is_instance_valid(t):
			r["focus"] = t
		return r
	if not _sw.is_empty():
		var anc: Vector3 = _sw["anchor"]
		var right: Vector3 = (player.cam.call("view_basis") as Basis).x if player.cam.has_method("view_basis") else Vector3.RIGHT
		var out := player.center() - anc
		var sgn := signf(out.dot(right))
		if sgn == 0.0:
			sgn = 1.0
		return {"side": 0.8 * sgn, "dist": 1.2, "lag": 0.35, "fov": minf(player.velocity.length() * 0.3, 8.0)}
	if not _fling.is_empty():
		return {"dist": 1.2, "lag": 0.35, "fov": minf(player.velocity.length() * 0.3, 8.0)}
	return {}


func btn_text(id: String) -> String:
	if id != "move" or not _fruit_on() or player.st != Player.St.AIR:
		return ""
	return "丝%d" % _swings


func btn_act(id: String) -> String:
	if id != "move" or not _fruit_on() or player.st != Player.St.AIR:
		return ""
	return "jump"


## 第 17 位 = 荡丝中：挂着荡 + 松手甩出去那一段（PvP 实测：离地低时荡 0.2 秒就落地收了，只挂着那几帧对面常常一个状态包都没赶上）
func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and (not _sw.is_empty() or not _fling.is_empty()) else 0


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	if player.st != Player.St.AIR:
		_swings = SW_N
		_sw_regen = 0.0
	elif _swings < SW_N:
		_sw_regen -= dt
		if _sw_regen <= 0.0:
			_swings += 1
			_sw_regen = SW_REGEN if _swings < SW_N else 0.0
	if not _act.is_empty():
		match str(_act["kind"]):
			"zwait", "zrec", "zpull", "az":
				_tick_z(dt)
			"ar":
				_tick_ar(dt)
	_tick_bolts(dt)
	_tick_traps(dt)
	_tick_tangles(dt)
	var b := _body()
	if b != null:
		b.call("set_swings", _swings)
	var fo := not _sw.is_empty()
	if fo != _form_on:
		_form_on = fo
		Look.set_form(player.hero, fo, _look_aw())


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_traps(false)
	_tg.clear()
	_bolts.clear()
	_caps.clear()
	_act = {}
	_sw = {}
	_fling = {}
	_swings = SW_N
	_sw_regen = 0.0
	_form_on = false
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_sw_end(true)
	_fling = {}
	_act_end()
	_bolts_clear()
	_clear_traps(true)
	_clear_tangles()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _clear_traps(anim: bool) -> void:
	for t in _traps:
		if is_instance_valid(t):
			if anim:
				(t as Node).call("reel_to", (t as Node).call("center_pos"), 0.15)
			else:
				(t as Node).queue_free()
	_traps.clear()
	_nets.clear()


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 TyFx / TyTrap / TyWrap / TySilk）----------

static func _near_body(pos: Vector3, r: float) -> Node3D:
	if not TyFx.ok():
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
	if not TyFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			for i in 6:
				var a := TAU * float(i) / 6.0
				TyFx.silk_flash(pos, pos + Vector3(cos(a), -0.35, sin(a)) * 4.0, aw, 0.1)
			Vfx.space_ring(pos, 2.0, TyFx.pal(aw)["core"], 0.4, 0.04)
		FX_END:
			TyFx.shards(pos, false, 1.2)
		FX_SILK:
			var k := int(fmod(v, 100.0))
			var secs := floorf(v / 100.0)
			if k == 1:
				TyTrap.wire(pos, pos + dir, maxf(secs, 0.5), aw, false)
			else:
				TyFx.silk_flash(pos, pos + dir, aw, 0.18, 0.1, 0.5)
		FX_NET:
			var r := maxf(fmod(v, 100.0), 0.5)
			var secs2 := maxf(floorf(v / 100.0), 0.5)
			if aw:
				TyTrap.dome(pos, r, secs2, true, false)
			else:
				TyTrap.net(pos, r, secs2, false, false, Q_FLY)
				TyFx.warn_ring(pos, r, Q_FLY, false)
		FX_TANGLE:
			var host := _near_body(pos, 2.0)
			if host != null:
				if v < 0.0:
					TyFx.shards(pos, aw, 0.8)
				else:
					var n := int(fmod(v, 10.0))
					TyWrap.on(host, n, v >= 10.0, aw, TG_KEEP)
		FX_REEL:
			if v >= 1.5:
				TyFx.reel_fx(pos + dir - Vector3.UP * 0.8, aw, 3.0)
				for c in Vfx.root.get_children():
					var sc: Variant = c.get_script()
					if sc != null and (sc as Script).resource_path.ends_with("ty_trap.gd") and not bool(c.get("solid")) \
							and (c.call("center_pos") as Vector3).distance_to(pos + dir) < 30.0:
						c.call("reel_to", pos + dir, 0.28)
			else:
				TyFx.silk_flash(pos, pos + dir, aw, 0.3, 0.12, 1.0)
		FX_SWING:
			if v <= 0.0:
				for c in Vfx.root.get_children():
					var sc2: Variant = c.get_script()
					if sc2 != null and (sc2 as Script).resource_path.ends_with("ty_silk.gd") and (c.get("b") as Vector3).distance_to(pos) < 0.5:
						c.call("fade_out", 0.2)
				TyFx.shards(pos, aw, 0.7)
			else:
				var who := _near_body(pos + dir, 2.5)
				var s := TySilk.make(aw, 0.12)
				if s != null:
					s.set("life", v)
					s.call("set_ends", (TySilk.hand_of(who) if who != null else pos + dir), pos)
					if who != null:
						s.set("src", weakref(who))
				TyFx.pin_fx(pos, aw, 1.0)
		FX_COCOON:
			var m := TyFx.silk_mat(true)
			var cn := TyFx.mesh_node(TyFx.cocoon_mesh(), m)
			cn.global_position = pos
			cn.scale = Vector3(2.2, 2.4, 2.2)
			var tw := cn.create_tween()
			tw.tween_interval(maxf(v, 0.2))
			tw.tween_method(func(x: float) -> void: TyFx.set_fade(m, x), 1.0, 0.0, 0.25)
			tw.tween_callback(cn.queue_free)


## 预热：丝材质（两套配色、单根 / 烘好的两种）+ 各个网格
static func warm_nodes() -> Array:
	return TyFx.warm_nodes()
