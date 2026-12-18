extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「枯木回春印」的技能脚本（2026-12-02，凡阶 · 护；设计 _tasks/inherit/kumu_huichunyin/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 KumuHuichunyinKit），air_melee._layer_moves = def_kumu_huichunyin.DEF.moves。
## 核心「扎根 + 春意」：Q 扎根后 —— 不能动、不能闪（按闪 = 拔根）、减伤 35%（真人 25%）、不吃击退、每秒回 1.5%（真人 0.75%）；
##   挨一下 +1 春意、站满 1.5 秒 +1（最多 5，头顶五片叶）；拔根后春意留 4 秒。R 吃掉春意开花。
## 独有 3C「扎根炮台」（framework.md 第十一节）：drive_move 返回 0（人钉在原地），摇杆改推地上的准星圈（kh_reticle.gd，14 米 / 秒，离人 3~22 米），
##   E / R 从准星圈放；cam_req 升高 + 拉远 + 往下歪（俯视炮台视角）；blink_press = 拔根；attack_locked（M1 不出）；触屏「攻」写「根」、「闪」写「拔」。
## 联机：第 17 位 = 扎根中（远端 look 画树根、长高的枝冠）；准星每 0.25 秒一包 FX_RETICLE（对手看得到他瞄哪）；春意层数 FX_SPRING。
## 回血在真人对打里打对折，一次传承在真人对打里回血总量封顶 30%（kit 自己记账）。延时的东西一律认 _gen。号段 1900~1908。故意不写 class_name。

const Def := preload("res://scripts/inherit/kumu_huichunyin/def_kumu_huichunyin.gd")
const Look := preload("res://scripts/inherit/kumu_huichunyin/look_kumu_huichunyin.gd")
const KhFx := preload("res://scripts/inherit/kumu_huichunyin/kh_fx.gd")
const KhBody := preload("res://scripts/inherit/kumu_huichunyin/kh_body.gd")
const KhReticle := preload("res://scripts/inherit/kumu_huichunyin/kh_reticle.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1900
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒
const FX_END := FX0 + 1       # 散去：pos 人
const FX_VINE := FX0 + 2      # 枯藤（预警 + 钻出）：pos 落点（地面），roll = 半径 × 10 + 100 × 预警秒 ×10… 见 _vine_roll
const FX_BLOOM := FX0 + 3     # 回春气浪 / 开花：pos 中心，roll = 半径 + 100 × 种类（0 回春 · 1 开花带花苞 · 2 花雨一阵）+ 1000 × 觉醒
const FX_ROOT := FX0 + 4      # 扎根 / 拔根：pos 人（脚下），dir 朝向，roll 1 扎 · 0 拔
const FX_SPRING := FX0 + 5    # 春意层数：pos 人，roll = 层数
const FX_RETICLE := FX0 + 6   # 准星位置（扎根中每 0.25 秒一包）：pos 准星
const FX_TREE := FX0 + 7      # 神木 / 一树春风：pos 人（脚下），dir 朝向，roll = 秒数 + 100 × 开花 + 1000 × 觉醒
const FX_WHIP := FX0 + 8      # 灵木抽人：pos 树上，dir = 目标 − 树上

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.5
const E_R := 2.4
const E_WARN := 0.45
const E_RANGE := 14.0
const VINE_REACH := 9.0       # 藤蔓最高长到离地这么高（够得着浮空的人）
const RET_MAX := 22.0
const RET_MIN := 3.0
const RET_SPD := 14.0
const Z_U := 0.25
const Z_R := 4.0
const Z_R_ROOT := 5.5
const Z_HEAL := 0.10
const Z_HEAL_PVP := 0.05
const Z_HEAL_ROOT := 0.15
const Z_HEAL_ROOT_PVP := 0.07
const Z_HEAL_T := 1.5
const Q_U := 0.2
const Q_R := 3.0
const ROOT_MAX := 6.0
const ROOT_DR := 0.35
const ROOT_DR_PVP := 0.25
const ROOT_REGEN := 0.015
const ROOT_REGEN_PVP := 0.0075
const SPRING_MAX := 5
const SPRING_T := 1.5
const SPRING_KEEP := 4.0
const UPROOT_T := 0.3
const R_U := 0.5
const R_SPRING_U := 0.08
const R_CAP := 0.9
const R_R := 6.0
const R_R_ROOT := 4.5
const R_BUD := 0.4
const R_HEAL := 0.02
const R_HEAL_PVP := 0.01
const R_ROOT := 0.8
const R_ROOT_PVP := 0.5
const AE_N := 5
const AE_U := 0.3
const AE_CAP := 0.9
const AE_R := 1.9
const AZ_U := 0.35
const AZ_R := 5.0
const AZ_HEAL := 0.15
const AZ_HEAL_PVP := 0.07
const AQ_T := 4.0
const AQ_DR := 0.5
const AQ_DR_PVP := 0.35
const AQ_WHIP_R := 7.0
const AQ_WHIP_U := 0.15
const AQ_WHIP_CAP := 0.75
const AQ_WHIP_EVERY := 0.8
const AR_R := 9.0
const AR_CHARGE := 1.0
const AR_WAVE_U := 0.6
const AR_WAVES := 3
const AR_GAP := 0.33
const AR_ROOT := 1.0
const AR_ROOT_PVP := 0.6
const AR_HEAL := 0.25
const AR_HEAL_PVP := 0.12
const PVP_HEAL_CAP := 0.30

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位上限）
const U := [[E_U, AE_CAP], [Z_U, AZ_U], [Q_U, AQ_WHIP_CAP], [R_CAP, AR_WAVE_U * AR_WAVES]]

var _root := {}               # 扎根中：{t, max, aw, yaw, spring_t, tree, whip_t, gen}
var _uproot_t := 0.0          # 拔根收招
var _spring := 0
var _spring_keep := 0.0
var _ret: Node3D = null
var _ret_pos := Vector3.INF
var _ret_send := 0.0
var _heal_left := 0.0
var _heal_rate := 0.0
var _pvp_t := -99.0
var _pvp_healed := 0.0        # 真人对打里这一次传承回了多少（HP_MAX = 100 的点数）
var _now := 0.0
var _cast_n := 0
var _caps := {}
var _later: Array = []
var _ar := {}
var _was_busy := false
var last_heal := 0.0          # 走查：最近一次回血（点数）
var healed_total := 0.0


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or _uproot_t > 0.0 or not _ar.is_empty():
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("kh30_ae" if aw else "kh30_e", near_target(RET_MAX), false, false)
		1:
			return air.kit_move("kh30_az" if aw else "kh30_z", near_target(10.0), false, false)
		2:
			if rooted():
				_unroot("q")
				return true
			return air.kit_move("kh30_aq" if aw else "kh30_q", near_target(10.0), false, false)
		3:
			return air.kit_move("kh30_ar" if aw else "kh30_r", near_target(RET_MAX), false, false)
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
			_vine_cast(false)
		"ae":
			_vines_line()
		"z":
			_spring_heal(false)
		"az":
			_spring_heal(true)
		"q":
			_plant(false)
		"aq":
			_plant(true)
		"r":
			_bloom_cast()
		"ar":
			_ar_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return KhBody.of(player.hero)


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _cap(cid: int, e: Node3D, u: float, cap: float) -> float:
	var key := "%d_%d" % [cid, e.get_instance_id()]
	var used := float(_caps.get(key, 0.0))
	var ok := clampf(cap - used, 0.0, u)
	_caps[key] = used + ok
	return ok


func _later_add(sec: float, fn: Callable) -> void:
	_later.append([sec, fn, _gen])


func _pvp() -> bool:
	return _now - _pvp_t < 4.0


func _hp_max() -> float:
	return float(player.melee.HP_MAX) if player.melee != null else 100.0


## 回血（点数）：真人对打里一次传承封顶 30%
func _heal(amount: float) -> float:
	if player.melee == null or amount <= 0.0:
		return 0.0
	var a := amount
	if _pvp():
		a = minf(a, maxf(_hp_max() * PVP_HEAL_CAP - _pvp_healed, 0.0))
		_pvp_healed += a
	var before := float(player.melee.hp)
	player.melee.hp = minf(before + a, _hp_max())
	var got := float(player.melee.hp) - before
	healed_total += got
	return got


func _rig_play(seq: String) -> void:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("play"):
		(rig as Object).call("play", seq)


func rooted() -> bool:
	return not _root.is_empty()


func spring() -> int:
	return _spring


func reticle_pos() -> Vector3:
	return _ret_pos


func _set_spring(n: int) -> void:
	var v := clampi(n, 0, SPRING_MAX)
	if v == _spring:
		return
	_spring = v
	var b := _body()
	if b != null:
		b.call("set_spring", v)
	HeroFx.send(player, FX_SPRING, player.center(), Vector3.UP, float(v))


## 目标点：扎根 = 准星；平时 = r 米内最近的人脚下，没人就前方 8 米
func _target_point(r: float) -> Vector3:
	if rooted() and _ret_pos != Vector3.INF:
		return _ret_pos
	var t := near_target(r)
	if t != null:
		return _gpos(Proj.aim_of(t))
	var f := player.air._fwd()
	f.y = 0.0
	return _gpos(player.global_position + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * 8.0)


# ---------- Q 扎根 / 觉醒 Q 神木 ----------

func _plant(aw: bool) -> void:
	var g := _gpos(player.global_position) if alt() < 1.5 else player.global_position
	var yaw := float(player.air.face_yaw)
	var f := KhFx.facing_of(player)
	yaw = atan2(-f.x, -f.z)
	var tree: Node3D = null
	if aw:
		tree = KhFx.tree(g, f, true, AQ_T + 0.3)
		HeroFx.send(player, FX_TREE, g, f, AQ_T + 0.3 + 1000.0)
	_root = {"t": 0.0, "max": AQ_T if aw else ROOT_MAX, "aw": aw, "yaw": yaw, "spring_t": 0.0, "tree": weakref(tree) if tree != null else null,
		"whip_t": AQ_WHIP_EVERY, "gen": _gen, "cid": _next_cid()}
	# 树根一圈炸开（3 米：0.2、轻挑）+ 很浅的坑
	var n := hit_area(player.center(), Q_R, {"dmg": units(Q_U), "kb": 4.0, "stun": 0.35, "pstun": 0.25, "heavy": false, "launch": "up", "dir": Vector3.UP})
	KhFx.plant(g, aw)
	if alt() < 1.5:
		blast(g, 1.6, 0.2)
		# 脚下裂纹一直留到拔根（树根抓着裂开的地）
		Vfx.ground_break(g, 0.55, (AQ_T if aw else ROOT_MAX) + 0.3)
	HeroFx.send(player, FX_ROOT, g, f, 1.0 + (1000.0 if aw else 0.0))
	var b := _body()
	if b != null:
		b.call("set_rooted", true)
	# 准星：默认放在最近的敌人脚下，没人就前方 8 米
	if _ret == null or not is_instance_valid(_ret):
		_ret = KhReticle.make(_look_aw(), false)
	var t := near_target(RET_MAX)
	_ret_pos = _gpos(Proj.aim_of(t)) if t != null else _gpos(player.global_position + f * 8.0)
	if _ret != null:
		_ret.call("place", _ret_pos)
	_ret_send = 0.0
	# 扎根那一下的冷却只放一小截（好让再按 Q 拔根），真正的冷却从拔根算（_unroot / 按 Q 拔根时 _commit 记满）
	if aw:
		cds_aw[2] = 0.4
	else:
		cds[2] = 0.4
	player.velocity = Vector3.ZERO
	player.cam.add_trauma(0.2)
	_st("plant")
	_st("plant_hit" if n > 0 else "plant_miss")
	_later_add(0.4, func() -> void:
		if rooted() and player.air.state == player.air.A.IDLE:
			_rig_play("kh30_root"))


func _next_cid() -> int:
	_cast_n += 1
	return _cast_n


## 拔根：0.3 秒收招，冷却从这里算；why = q / blink / time / end
func _unroot(why: String) -> void:
	if _root.is_empty():
		return
	var aw := bool(_root["aw"])
	var tr: Variant = _root.get("tree")
	if tr is WeakRef:
		var tn: Variant = (tr as WeakRef).get_ref()
		if tn != null and is_instance_valid(tn):
			(tn as Node).queue_free()
	_root = {}
	_uproot_t = UPROOT_T if why != "end" else 0.0
	_spring_keep = SPRING_KEEP
	if why != "q":
		cds[2] = maxf(cds[2], _cd_full(2, false))
		if aw:
			cds_aw[2] = maxf(cds_aw[2], _cd_full(2, true))
	var b := _body()
	if b != null:
		b.call("set_rooted", false)
	if _ret != null and is_instance_valid(_ret):
		_ret.queue_free()
	_ret = null
	_ret_pos = Vector3.INF
	var g := _gpos(player.global_position)
	KhFx.leaves(player.center(), _look_aw(), 6, 3.0)
	Vfx.dust(g + Vector3.UP * 0.1, 6, 3.0, 0.8)
	HeroFx.send(player, FX_ROOT, g, KhFx.facing_of(player), 0.0)
	Sfx.play("elem_wood_grow", -10.0, 1.09)
	_st("unroot")
	_st("unroot_" + why)


func _tick_root(dt: float) -> void:
	if _uproot_t > 0.0:
		_uproot_t = maxf(_uproot_t - dt, 0.0)
	if _root.is_empty():
		if _spring > 0:
			_spring_keep -= dt
			if _spring_keep <= 0.0:
				_set_spring(0)
		return
	if int(_root["gen"]) != _gen or player.dead or player.is_downed():
		_unroot("end")
		return
	_root["t"] = float(_root["t"]) + dt
	var aw := bool(_root["aw"])
	# 春意：站满 1.5 秒 +1
	_root["spring_t"] = float(_root["spring_t"]) + dt
	if float(_root["spring_t"]) >= SPRING_T:
		_root["spring_t"] = 0.0
		_set_spring(_spring + 1)
		_st("spring_stand")
	# 回血（每秒 1.5%，真人 0.75%）
	_heal(_hp_max() * (ROOT_REGEN_PVP if _pvp() else ROOT_REGEN) * dt)
	# 朝向锁在扎根那一刻（身体不随镜头转）
	var air := player.air
	if air.state == air.A.IDLE:
		air.face_yaw = float(_root["yaw"])
		air.has_face = true
	var busy := air.state != air.A.IDLE
	if _was_busy and not busy:
		_rig_play("kh30_root")
	_was_busy = busy
	# 准星：每 0.25 秒发一包给远端
	_ret_send -= dt
	if _ret_send <= 0.0 and _ret_pos != Vector3.INF:
		_ret_send = 0.25
		HeroFx.send(player, FX_RETICLE, _ret_pos, Vector3.UP, 0.0)
	# 神木：树枝自己抽 7 米内的人
	if aw:
		_root["whip_t"] = float(_root["whip_t"]) - dt
		if float(_root["whip_t"]) <= 0.0:
			_root["whip_t"] = AQ_WHIP_EVERY
			_whip()
	if float(_root["t"]) >= float(_root["max"]) and _ar.is_empty():
		_unroot("time")


func _whip() -> void:
	var tr: Variant = _root.get("tree")
	var tn: Variant = (tr as WeakRef).get_ref() if tr is WeakRef else null
	var from := (tn as Node3D).global_position + Vector3.UP * 5.0 if tn != null and is_instance_valid(tn) else player.center() + Vector3.UP * 3.0
	var cid := int(_root["cid"])
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		if ec.distance_to(player.center()) > AQ_WHIP_R + Proj.body_r(e):
			continue
		var u := _cap(cid, e, AQ_WHIP_U, AQ_WHIP_CAP)
		if u <= 0.0:
			continue
		var d := ec - from
		KhFx.whip(from, ec, true)
		HeroFx.send(player, FX_WHIP, from, d, 0.0)
		if _hit_one(e, {"dmg": units(u), "kb": 5.0, "stun": 0.35, "pstun": 0.25, "heavy": false, "dir": (d.normalized() + Vector3.UP * 0.2).normalized()}) >= 0:
			_st("whip_hit")


## 扎根中：人钉在原地（空战悬着不动 / 地上贴地），摇杆推准星
func drive_move(dt: float, _want: Vector3) -> Variant:
	if not _fruit_on() or _root.is_empty():
		if _uproot_t > 0.0 and _fruit_on():
			return Vector3.ZERO if player.st == Player.St.AIR else Vector3(0.0, -2.0, 0.0)
		return null
	var sv := stick_dir(true)
	if sv.length_squared() > 0.0001 and _ret_pos != Vector3.INF:
		var p := _ret_pos + sv * RET_SPD * dt
		var me := player.global_position
		var off := Vector2(p.x - me.x, p.z - me.z)
		var l := off.length()
		if l > RET_MAX:
			off = off * (RET_MAX / l)
		elif l < RET_MIN:
			off = off * (RET_MIN / maxf(l, 0.01)) if l > 0.01 else Vector2(sv.x, sv.z).normalized() * RET_MIN
		p = Vector3(me.x + off.x, 0.0, me.z + off.y)
		_ret_pos = _gpos(p)
		if _ret != null and is_instance_valid(_ret):
			_ret.call("place", _ret_pos)
	return Vector3.ZERO if player.st == Player.St.AIR else Vector3(0.0, -2.0, 0.0)


## 扎根中按闪 = 拔根（不位移、不扣闪现）；拔根收招那 0.3 秒闪不了
func blink_press() -> bool:
	if not _fruit_on():
		return false
	if rooted():
		_unroot("blink")
		return true
	return _uproot_t > 0.0


func attack_locked() -> bool:
	return rooted() or _uproot_t > 0.0


## 扎根中：减伤、不吃击退、挨一下 +1 春意；记下真人打我的时刻（回血按真人对打折算）
func hurt_hook(src: Node3D, info: Dictionary) -> Dictionary:
	if is_instance_valid(src) and (src.has_method("pvp_peer") or src.has_meta("inh_pvp_cap")):
		_pvp_t = _now
	if _root.is_empty():
		return {}
	var pvp := is_instance_valid(src) and (src.has_method("pvp_peer") or src.has_meta("inh_pvp_cap"))
	var aw := bool(_root["aw"])
	var dr := (AQ_DR_PVP if pvp else AQ_DR) if aw else (ROOT_DR_PVP if pvp else ROOT_DR)
	var one := info.duplicate()
	one["dmg"] = float(one.get("dmg", 0.0)) * (1.0 - dr)
	one["kb"] = 0.0
	one["launch"] = ""
	one["stun"] = minf(float(one.get("stun", 0.0)), 0.15)
	_set_spring(_spring + 1)
	_st("spring_hit")
	Vfx.debris(player.center(), Vector3.UP, [KhFx.pal(aw)["hi"], KhFx.pal(aw)["leaf"]], 4, 3.0, 0.6)
	return {"info": one}


func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and rooted() else 0


## 镜头：扎根 = 升高、拉远、往下歪（俯视的炮台视角），慢慢升上去；拔根平滑回位
func cam_req() -> Dictionary:
	if not _fruit_on() or _root.is_empty():
		return {}
	return {"height": 2.6, "dist": 1.45, "pitch": -0.35, "fov": 4.0, "rate": 3.0}


## 触屏：扎根中「攻」写「根」（M1 不出）、「闪」写「拔」
func btn_text(id: String) -> String:
	if not _fruit_on() or _root.is_empty():
		return ""
	if id == "attack":
		return "根"
	if id == "dash":
		return "拔"
	return ""


# ---------- E 枯藤缚 / 觉醒 E 千藤林 ----------

func _vine_cast(aw: bool) -> void:
	var g := _target_point(RET_MAX if rooted() else E_RANGE)
	_vine_at(g, E_R, E_WARN, E_U, 0.0, _next_cid(), aw, "e")
	Sfx.play("elem_wood_grow", -12.0, 1.18)


## 一丛藤：warn 秒的裂纹预警 → 钻出来，r 米内的人挨 u（cap > 0 = 同一批每人封顶）
func _vine_at(g: Vector3, r: float, warn: float, u: float, cap: float, cid: int, aw: bool, tag: String) -> void:
	KhFx.warn(g, r, warn, aw)
	# dir.y = 藤蔓长多高（远端照着画；见 _vine_top）
	HeroFx.send(player, FX_VINE, g, Vector3(0.0, _vine_top(g, r), 0.0), r * 10.0 + 100.0 * roundf(warn * 10.0) + (1000.0 if aw else 0.0))
	_later_add(warn, func() -> void:
		var top := _vine_top(g, r)
		KhFx.vine(g, aw, r / 2.4, top / 3.5)
		if tag == "e":
			blast(g, 0.9, 0.2)
		var hits := 0
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if Vector2(ec.x - g.x, ec.z - g.z).length() > r + Proj.body_r(e) or ec.y - g.y > top + 0.4 or ec.y - g.y < -1.5:
				continue
			var uu := u if cap <= 0.0 else _cap(cid, e, u, cap)
			if uu <= 0.0:
				continue
			# 「绊住」：没有通用减速接口（DESIGN 待补接口），用一下较长的硬直 + 轻挑代替减速 40%
			if _hit_one(e, {"dmg": units(uu), "kb": 3.5, "stun": 0.45, "pstun": 0.3, "heavy": false, "ranged": true, "dir": Vector3.UP}) >= 0:
				hits += 1
				_st("vine_hit")
		player.cam.add_trauma(0.08 if hits > 0 else 0.03)
		_st("vine"))


## 空战里人都浮在离地 3 米上下：圈里谁浮得高，藤蔓就长到够得着他（最高 VINE_REACH 米；2026-12-02 PvP 实测，原来 3.5 米够不着浮空的人）
func _vine_top(g: Vector3, r: float) -> float:
	var top := 3.5
	for e0 in Proj.targets(player.get_tree()):
		if Proj.alive(e0):
			var c0 := Proj.aim_of(e0)
			if Vector2(c0.x - g.x, c0.z - g.z).length() <= r + Proj.body_r(e0) and c0.y - g.y > top - 0.6 and c0.y - g.y <= VINE_REACH:
				top = maxf(top, c0.y - g.y + 0.6)
	return top


func _vines_line() -> void:
	var me := _gpos(player.global_position)
	var to := _target_point(RET_MAX if rooted() else 16.0)
	var cid := _next_cid()
	for k in AE_N:
		var u := 0.25 + 0.75 * float(k) / float(AE_N - 1)
		var g := me.lerp(to, u)
		g = _gpos(g)
		var kk := k
		_later_add(0.07 * float(kk), func() -> void: _vine_at(g, AE_R, 0.3, AE_U, AE_CAP, cid, true, "ae"))
	Sfx.play("elem_wood_grow", -8.0, 1.06)


# ---------- Z 回春 / 觉醒 Z 万木回春 ----------

func _spring_heal(aw: bool) -> void:
	var c := player.center()
	var r := AZ_R if aw else (Z_R_ROOT if rooted() else Z_R)
	var n := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var d := Proj.aim_of(e) - c
		if d.length() > r + Proj.body_r(e):
			continue
		var out := Vector3(d.x, 0.0, d.z)
		out = out.normalized() if out.length_squared() > 0.01 else -player.air._fwd()
		if _hit_one(e, {"dmg": units(AZ_U if aw else Z_U), "kb": 7.0, "stun": 0.4, "pstun": 0.25, "heavy": false, "dir": (out + Vector3.UP * 0.2).normalized()}) >= 0:
			n += 1
	var pvp := _pvp()
	var k := (AZ_HEAL_PVP if pvp else AZ_HEAL) if aw else ((Z_HEAL_ROOT_PVP if pvp else Z_HEAL_ROOT) if rooted() else (Z_HEAL_PVP if pvp else Z_HEAL))
	_heal_left = _hp_max() * k
	_heal_rate = _heal_left / Z_HEAL_T
	last_heal = _heal_left
	KhFx.heal_ring(c, r, aw)
	HeroFx.send(player, FX_BLOOM, c, Vector3.UP, r + (1000.0 if aw else 0.0))
	_st("heal")
	_st("heal_hit" if n > 0 else "heal_miss")


func _tick_heal(dt: float) -> void:
	if _heal_left <= 0.0:
		return
	var a := minf(_heal_rate * dt, _heal_left)
	_heal_left -= a
	_heal(a)


# ---------- R 枯木逢春 ----------

func _bloom_cast() -> void:
	var rt := rooted() and _ret_pos != Vector3.INF
	var g := _ret_pos if rt else (_gpos(player.center()) if alt() < 3.0 else player.center() - Vector3.UP)
	var r := R_R_ROOT if rt else R_R
	var sp := _spring
	_set_spring(0)
	KhFx.buds(g, r, _look_aw(), R_BUD)
	HeroFx.send(player, FX_BLOOM, g, Vector3.UP, r + 100.0 + (1000.0 if _look_aw() else 0.0))
	var aw := _look_aw()
	_st("bloom_cast")
	_later_add(R_BUD, func() -> void:
		var u := minf(R_U + R_SPRING_U * float(sp), R_CAP)
		var hits := 0
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			# 准星在地上、人浮在空中：按一竖条判（上 8 米 / 下 2 米；2026-12-02 PvP 实测）
			if Vector2(ec.x - g.x, ec.z - g.z).length() > r + Proj.body_r(e) or ec.y - g.y > 8.0 or ec.y - g.y < -2.0:
				continue
			var info := {"dmg": units(u), "kb": 5.0, "stun": 0.5, "pstun": 0.35, "heavy": true, "ranged": true, "dir": Vector3.UP}
			if rt:
				info["kb"] = 0.0
				info["stun"] = R_ROOT
				info["pstun"] = R_ROOT_PVP
			if _hit_one(e, info) >= 0:
				hits += 1
				_st("bloom_hit")
				if rt:
					_st("bloom_root")
		KhFx.bloom(g, r, aw)
		if absf(g.y - floor_y(g)) < 1.0:
			blast(g, 1.4, 0.3)
		var heal := _heal(_hp_max() * (R_HEAL_PVP if _pvp() else R_HEAL) * float(sp))
		last_heal = heal
		if heal > 0.05:
			Vfx.damage_text(player.center() + Vector3.UP * 1.3, "+%d%%" % int(roundf(heal / _hp_max() * 100.0)), KhFx.pal(aw)["glow"], 1)
		player.cam.add_trauma(0.2)
		if hits > 0:
			Combat.hitstop(0.05, 0.03)
		_st("bloom"))


# ---------- 觉醒 R 一树春风（终结）----------

func _ar_begin() -> void:
	if not rooted():
		_plant(true)
	else:
		var f := KhFx.facing_of(player)
		var g := _gpos(player.global_position)
		var tree := KhFx.tree(g, f, true, AR_CHARGE + AR_GAP * float(AR_WAVES) + 0.6, true)
		HeroFx.send(player, FX_TREE, g, f, AR_CHARGE + AR_GAP * float(AR_WAVES) + 0.6 + 100.0 + 1000.0)
		if tree != null:
			_root["tree"] = weakref(tree)
	var c := _gpos(player.center()) if alt() < 3.0 else player.center() - Vector3.UP
	KhFx.warn(c, AR_R, AR_CHARGE, true, false)
	KhFx.buds(c, AR_R * 0.7, true, AR_CHARGE)
	QiFx.wave(c, AR_R, KhFx.pal(true)["flower"], AR_CHARGE * 0.9, true, 0.05)
	HeroFx.send(player, FX_BLOOM, c, Vector3.UP, AR_R + 100.0 + 1000.0)
	_ar = {"t": 0.0, "k": 0, "c": c, "gen": _gen, "cid": _next_cid()}
	if not _root.is_empty():
		_root["max"] = maxf(float(_root["max"]), AR_CHARGE + AR_GAP * float(AR_WAVES) + 0.5)
	Sfx.fin("kumu_huichunyin", AR_CHARGE)
	_st("ar")


func _tick_ar(dt: float) -> void:
	if _ar.is_empty():
		return
	if int(_ar["gen"]) != _gen or player.dead:
		_ar = {}
		return
	_ar["t"] = float(_ar["t"]) + dt
	var k := int(_ar["k"])
	if k < AR_WAVES and float(_ar["t"]) >= AR_CHARGE + AR_GAP * float(k):
		_ar["k"] = k + 1
		var c: Vector3 = _ar["c"]
		var pvp := _pvp()
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if Vector2(ec.x - c.x, ec.z - c.z).length() > AR_R + Proj.body_r(e) or absf(ec.y - c.y) > 6.0:
				continue
			if _hit_one(e, {"dmg": units(AR_WAVE_U), "kb": 0.0, "stun": AR_ROOT, "pstun": AR_ROOT_PVP, "heavy": true, "ranged": true, "dir": Vector3.UP}) >= 0:
				_st("ar_hit")
		# 花雨一阵：圈里各处炸开几朵 + 平躺的花浪
		for j in (3 if Vfx.lite else 5):
			var a := randf() * TAU
			KhFx.bloom(c + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.0, AR_R * 0.8), AR_R * 0.3, true)
		QiFx.wave(c, AR_R * 1.1, KhFx.pal(true)["flower"], 0.45, false, 0.05)
		CgFx.ring_warp(c + Vector3.UP * 0.6, Vector3.UP, AR_R * (0.6 + 0.15 * float(k)), KhFx.pal(true)["glow"], 0.4, 0.055)
		for j2 in 2:
			var a2 := randf() * TAU
			var bp := c + Vector3(cos(a2), 0.0, sin(a2)) * randf_range(2.0, AR_R * 0.75)
			blast(_gpos(bp), 1.2, 0.3)
		HeroFx.send(player, FX_BLOOM, c, Vector3.UP, AR_R + 200.0 + 1000.0)
		player.cam.add_trauma(0.25)
		if k == 0:
			var heal := _heal(_hp_max() * (AR_HEAL_PVP if pvp else AR_HEAL))
			last_heal = heal
			Vfx.damage_text(player.center() + Vector3.UP * 1.3, "+%d%%" % int(roundf(heal / _hp_max() * 100.0)), KhFx.pal(true)["glow"], 1)
		if k + 1 >= AR_WAVES:
			KhFx.manga(c + Vector3.UP * 1.0)
			player.cam.slam(0.5)
			blast(c, 3.0, 0.6)
			Combat.hitstop(0.08, 0.04)
			_ar = {}
			_st("ar_done")
			finish_all()


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	KhFx.eat_burst(player.center(), aw)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	KhFx.eat_burst(player.center(), _look_aw())


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_now += dt
	_tick_root(dt)
	_tick_heal(dt)
	_tick_ar(dt)
	_tick_later(dt)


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
	_root = {}
	_ar = {}
	_later.clear()
	_spring = 0
	_spring_keep = 0.0
	_uproot_t = 0.0
	_heal_left = 0.0
	_pvp_healed = 0.0
	_caps.clear()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_unroot("end")
	_ar = {}
	_later.clear()
	_heal_left = 0.0
	_uproot_t = 0.0
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


## 走查：清掉扎根 / 春意 / 分步
func kh_refill() -> void:
	_unroot("end")
	_uproot_t = 0.0
	# _unroot 在非「按 Q」拔根时会把 Q 的冷却记满：走查 / 实测的复位要把它清掉（2026-12-02 PvP 实测抓到：下一步的 Q 被这一下冷却挡住）
	cds[2] = 0.0
	cds_aw[2] = 0.0
	_ar = {}
	_later.clear()
	_heal_left = 0.0
	_set_spring(0)
	_spring_keep = 0.0
	_caps.clear()
	last_heal = 0.0
	healed_total = 0.0
	_pvp_healed = 0.0


func kh_set_spring(n: int) -> void:
	_set_spring(n)
	_spring_keep = SPRING_KEEP


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 KhFx 函数）----------

static func _body_near(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := r
	for g in ["player", "remote_players"]:
		for n in tree.get_nodes_in_group(g):
			if not is_instance_valid(n):
				continue
			var h: Variant = n.get("hero")
			if not (h is Node3D) or not is_instance_valid(h):
				continue
			var b := KhBody.of(h as Node3D)
			if b == null:
				continue
			var d := (h as Node3D).global_position.distance_to(pos)
			if d < bd:
				bd = d
				best = b
	return best


## 远端的准星：离 pos 6 米内已有的那个挪过去，没有就新建一个（0.6 秒没新包自己淡掉）
static func _remote_reticle(pos: Vector3) -> void:
	for c in Vfx.root.get_children():
		if c.name.begins_with("KhReticle") and is_instance_valid(c) and bool(c.get("puppet")) and (c as Node3D).global_position.distance_to(pos) < 6.0:
			c.call("place", pos)
			return
	var r: Node3D = KhReticle.make(false, true)
	if r != null:
		r.call("place", pos)


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not KhFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			KhFx.eat_burst(pos, aw)
		FX_END:
			KhFx.leaves(pos, false, 8, 3.0)
		FX_VINE:
			var r := fmod(v, 100.0) / 10.0
			var warn := floorf(v / 100.0) / 10.0
			KhFx.warn(pos, maxf(r, 0.5), maxf(warn, 0.05), aw)
			var tw := Vfx.root.create_tween()
			tw.tween_interval(maxf(warn, 0.05))
			var vh := maxf(dir.y, 3.5) / 3.5
			tw.tween_callback(func() -> void: KhFx.vine(pos, aw, maxf(r, 0.5) / 2.4, vh))
		FX_BLOOM:
			var r2 := fmod(v, 100.0)
			var kd := int(floorf(v / 100.0))
			match kd:
				0:
					KhFx.heal_ring(pos, r2, aw)
				1:
					KhFx.buds(pos, r2 * (0.7 if r2 > 8.0 else 1.0), aw, R_BUD)
					var tw2 := Vfx.root.create_tween()
					tw2.tween_interval(R_BUD)
					tw2.tween_callback(func() -> void: KhFx.bloom(pos, r2, aw))
				_:
					for j in 4:
						var a := randf() * TAU
						KhFx.bloom(pos + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.0, r2 * 0.8), r2 * 0.3, true)
		FX_ROOT:
			if v >= 0.5:
				KhFx.plant(pos, aw)
			else:
				KhFx.leaves(pos + Vector3.UP, aw, 6, 3.0)
		FX_SPRING:
			var b := _body_near(pos - Vector3.UP * 1.0, 3.0)
			if b != null:
				b.call("set_spring", int(roundf(v)))
		FX_RETICLE:
			_remote_reticle(pos)
		FX_TREE:
			var secs := fmod(v, 100.0)
			KhFx.tree(pos, dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD, aw, maxf(secs, 0.5), v >= 100.0)
		FX_WHIP:
			KhFx.whip(pos, pos + dir, true)


static func warm_nodes() -> Array:
	return KhFx.warm_nodes()
