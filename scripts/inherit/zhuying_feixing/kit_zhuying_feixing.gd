extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「逐影飞星」的技能脚本（2026-12-02，凡阶 · 武；设计 _tasks/inherit/zhuying_feixing/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 ZhuyingFeixingKit），air_melee._layer_moves = def_zhuying_feixing.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里放星 / 瞬移 / 起跳；飞星扫人、落地、千影步一跳一跳、流星雨都在 _tick 里按时间走。
## 画面在 zf_fx.gd（本机和联机共用），飞星节点 zf_star.gd（本机 / 联机木偶同一个）。
##
## 核心「影位 / 影闪」（独有 3C，framework.md 第十一节 blink_press / cam_req / btn_text）：
##   扎住的飞星（扎在人身上跟着他走、扎在地上、飞满射程悬在空中）= 影位，活 3 秒（悬空 1.5 秒）。传承中按闪现：
##   32 米内有影位 → 这次闪现归我（blink_press 返回 true）：扣一次闪现、那颗星先亮 0.12 秒（对面看得到），然后瞬移 ——
##   星在人身上 → 落在他背后 1.8 米、面朝他、1 秒内下一击（M1 或技能）背刺 +0.2；星在地上 / 空中 → 落在星那儿、星收回。
##   镜头 cam.warp_follow 从原处平滑滑过去（不切），视野 +5 一下，落在背后时双人取景 0.6 秒把他框进来。没有影位 = 普通闪现。
## E 的弹药 = 腰间四枚飞星里亮着的那几枚（两发，3.5 秒回一发）：_ammo / _regen / _gap 自己记，cds[0] 按它们改写。
## 延时的东西一律认 _gen（吃 / 结束 +1）；传承结束时场上的星全部收掉。号段 2410~2439。故意不写 class_name。

const Def := preload("res://scripts/inherit/zhuying_feixing/def_zhuying_feixing.gd")
const Look := preload("res://scripts/inherit/zhuying_feixing/look_zhuying_feixing.gd")
const ZfFx := preload("res://scripts/inherit/zhuying_feixing/zf_fx.gd")
const ZfStar := preload("res://scripts/inherit/zhuying_feixing/zf_star.gd")
const ZfBody := preload("res://scripts/inherit/zhuying_feixing/zf_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2410
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场（北斗）：pos 人，dir = 面朝，roll 1000 = 觉醒
const FX_END := FX0 + 1       # 散去：pos 人
const FX_THROW := FX0 + 2     # 掷星：pos 出手点，dir = 方向 × 射程，roll = 飞行秒 + 1000 × 觉醒
const FX_STICK := FX0 + 3     # 星扎住 / 掉了：pos，roll 0 扎地 · 1 扎人 · 2 悬空 · 3 先亮一下（影闪 / 星斩的读招）· 9 掉了 / 收回（+1000 觉醒配色）
const FX_FLICK := FX0 + 4     # 影闪：pos 起点，dir = 终点 − 起点，roll 0 普通 · 1 落背后（+1000 觉醒）
const FX_XCUT := FX0 + 5      # X 斩：pos 斩心，dir 方向，roll 1000 = 觉醒
const FX_RAIN := FX0 + 6      # 星落 / 星陨 / 自动抛：pos 圈心（地面），dir = 出手点 − 圈心，roll = 颗数 + 100 × 圈半径 + 1000 × 觉醒
const FX_CHAIN := FX0 + 7     # 千影步一跳：pos 起点，dir = 终点 − 起点，roll = 第几跳 + 1000 × 觉醒
const FX_SHOWER := FX0 + 8    # 流星雨：pos 圈心（地面），dir = 星芒圈 − 圈心，roll = 秒数

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.4
const E_SPD := 45.0
const E_RANGE := 28.0
const E_N := 2
const E_REGEN := 3.5
const E_GAP := 0.22
const STAR_LIFE := 3.0
const HOVER_LIFE := 1.5
const MAX_STARS := 12
const STAB_U := 0.2           # 背刺：影闪落背后 1 秒内的第一下
const STAB_T := 1.0
const FLICK_R := 32.0
const FLICK_DELAY := 0.12
const BEHIND := 1.8
const FLICK_LAG := 0.6        # 影闪后取景中心慢跟（cam_req.lag）多少、多久
const FLICK_GLIDE := 0.32
const Z_U := 0.7
const Z_DASH_U := 0.55
const Z_DASH := 9.0
const Z_RANGE := 24.0
const Q_U := 0.15
const Q_CAP := 0.45
const Q_N := 5
const Q_R := 4.0
const Q_T := 0.7
const Q_HIT_R := 1.7          # 2026-12-02 PvP 实测：1.5 + 近圈 0.4r 时站着不动也只吃得到正中一颗（设计是同一人最多三颗）
const R_U := 0.22
const R_CAP := 0.66
const R_FIN_U := 0.3
const R_FIN_R := 3.0
const R_HIT_R := 2.5
const R_N := 5
const R_HOP := 0.12
const R_AUTO := 3
const AUTO_T := 0.45
const AE_U := 0.18
const AE_N := 7
const AE_CAP := 0.9
const AE_T := 0.6
const AZ_U := 0.55
const AZ_RANGE := 16.0
const AQ_U := 0.2
const AQ_CAP := 0.6
const AQ_N := 7
const AQ_R := 6.0
const AQ_ROOT := 0.4
const AQ_PROOT := 0.25
const AR_U := 0.1
const AR_CAP := 0.6
const AR_N := 8
const AR_HOP := 0.1
const AR_AUTO := 6
const AR_UP := 15.0
const AR_UP_T := 0.3
const AR_RAIN_U := 1.2
const AR_RAIN_R := 8.0
const AR_RAIN_T := 1.0
const AR_TICKS := 6

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位上限）
const U := [[E_U, AE_CAP], [Z_U, AZ_U * 2.0], [Q_CAP, AQ_CAP], [R_CAP + R_FIN_U, AR_CAP + AR_RAIN_U]]

var _stars: Array = []        # 场上本机的飞星（zf_star.gd 节点）
var _ammo := E_N
var _regen := 0.0
var _gap := 0.0
var _cast_n := 0
var _caps := {}               # "批号_目标 id" → 这一批已经吃了多少单位
var _flick := {}              # 影闪读招中（0.12 秒）
var _stab_t := 0.0
var _stab_wr: WeakRef = null
var _fov_t := 0.0
var _lag_t := 0.0
var _focus_wr: WeakRef = null
var _focus_t := 0.0
var _dash := {}               # Z 冲斩的位移
var _seq := {}                # 千影步 / 流星雨 / 七星连珠的分步
var _later: Array = []        # [剩几秒, Callable, gen]
var _lit := -1
var _cev_on := false
var hop_log: Array = []       # 走查：千影步每一跳落在哪（世界）
var flick_log: Array = []     # 走查：每次影闪 [起点, 终点, 落背后?, 宿主]


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _seq.is_empty() or not _flick.is_empty():
		return false
	var air := player.air
	match i:
		0:
			if aw:
				return air.kit_move("zf47_ae", near_target(E_RANGE), false, false)
			if _ammo <= 0 or _gap > 0.0:
				return false
			return air.kit_move("zf47_e", near_target(E_RANGE), false, false)
		1:
			return air.kit_move("zf47_az" if aw else "zf47_z", near_target(Z_RANGE), false, false)
		2:
			return air.kit_move("zf47_aq" if aw else "zf47_q", near_target(24.0), false, false)
		3:
			return air.kit_move("zf47_ar" if aw else "zf47_r", near_target(24.0), false, false)
	return false


## E 的弹药记账（kit_inherit.press 在 _cast 成功后调）
func _commit(i: int, aw: bool) -> void:
	super._commit(i, aw)
	if i != 0 or aw:
		return
	_ammo = maxi(_ammo - 1, 0)
	if _regen <= 0.0:
		_regen = E_REGEN
	_gap = E_GAP
	_sync_e_cd()
	_st("thrown_e")


func _sync_e_cd() -> void:
	cds[0] = maxf(_gap, 0.0 if _ammo > 0 else _regen)


func skill_charges(i: int) -> Vector2i:
	if i != 0 or slot_locked(0) or _aw(0):
		return Vector2i(-1, -1)
	return Vector2i(_ammo, E_N)


func ammo() -> int:
	return _ammo


## 走查：弹药回满、场上的星收掉、分步清掉
func zf_refill() -> void:
	_clear_all(false)
	_ammo = E_N
	_regen = 0.0
	_gap = 0.0
	cds[0] = 0.0
	_seq = {}
	_dash = {}
	_flick = {}
	_later.clear()
	_stab_t = 0.0
	hop_log.clear()
	flick_log.clear()


func stars() -> Array:
	return _stars.filter(func(s: Variant) -> bool: return is_instance_valid(s) and int(s.get("state")) != ZfStar.S.DEAD)


## 现在的影位（32 米内），最新的排前面
func anchors(r := FLICK_R) -> Array:
	var out: Array = []
	var c := player.center()
	for s in _stars:
		if is_instance_valid(s) and bool(s.call("is_anchor")) and (s as Node3D).global_position.distance_to(c) <= r:
			out.append(s)
	out.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a.get("anchored_us")) > int(b.get("anchored_us")))
	return out


func newest_anchor() -> Node3D:
	var a := anchors()
	return a[0] if not a.is_empty() else null


## 扎在人身上的最新那颗（r 米内）
func host_star(r := Z_RANGE) -> Node3D:
	for s in anchors(r):
		if s.call("host") != null:
			return s
	return null


func busy_seq() -> bool:
	return not _seq.is_empty()


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase == "start":
		if tag == "z" or tag == "az":
			var s := host_star()
			if s != null:
				s.call("flash")
				HeroFx.send(player, FX_STICK, (s as Node3D).global_position, Vector3.UP, 3.0 + (1000.0 if tag == "az" else 0.0))
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_awk()
		"e":
			_throw(false, E_U, "e", 0)
			Sfx.play("inh_zhuying_feixing_sig", -2.0)
		"ae":
			_cast_n += 1
			_seq = {"kind": "ae", "t": 0.0, "n": 0, "cid": _cast_n, "gen": _gen}
		"z":
			_z(false)
		"az":
			_az()
		"q":
			_rain(false)
		"aq":
			_rain(true)
		"r":
			_hops_begin(false)
		"ar":
			_hops_begin(true)


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return ZfBody.of(player.hero)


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


## 人中心离脚多高
func _coff() -> Vector3:
	return player.center() - player.global_position


func _later_add(sec: float, fn: Callable) -> void:
	_later.append([sec, fn, _gen])


## 同一批每人吃的上限：返回这一下还能吃多少单位（已记账）
func _cap(cid: int, e: Node3D, u: float, cap: float) -> float:
	var key := "%d_%d" % [cid, e.get_instance_id()]
	var used := float(_caps.get(key, 0.0))
	var ok := clampf(cap - used, 0.0, u)
	_caps[key] = used + ok
	return ok


## 背刺：影闪落在他背后 1 秒内，打他的第一下 +STAB_U（技能走这里；M1 走 _on_cev）
func _hit_one(e: Node3D, info: Dictionary) -> int:
	if _stab_t > 0.0 and _stab_wr != null and e == _stab_wr.get_ref():
		var one := info.duplicate()
		one["dmg"] = float(one.get("dmg", 0.0)) + units(STAB_U)
		_stab_fx(e)
		return super._hit_one(e, one)
	return super._hit_one(e, info)


func _stab_fx(e: Node3D) -> void:
	_stab_t = 0.0
	_st("stab")
	if is_instance_valid(e):
		var c := Proj.aim_of(e)
		ZfFx.twinkle(c, _look_aw(), 1.4, 0.25)
		Vfx.damage_text(c + Vector3.UP * 1.2, "背刺", ZfFx.pal(_look_aw())["silver"], 1)


func _on_cev(nm: String, data: Dictionary) -> void:
	if nm != "air_hit" or _stab_t <= 0.0 or bool(data.get("layer", false)):
		return
	var h: Variant = _stab_wr.get_ref() if _stab_wr != null else null
	if h == null or not is_instance_valid(h) or not Proj.alive(h as Node3D):
		return
	var at: Vector3 = data.get("pos", Vector3.INF)
	if at == Vector3.INF or Proj.aim_of(h as Node3D).distance_to(at) > Proj.body_r(h as Node3D) + 2.5:
		return
	var e := h as Node3D
	_stab_fx(e)
	var d := Proj.aim_of(e) - player.center()
	super._hit_one(e, {"dmg": units(STAB_U), "kb": 2.0, "stun": 0.25, "pstun": 0.15, "heavy": false, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})


# ---------- 飞星 ----------

func _new_star(aw: bool, sz: float, tag: String, u: float, cid: int) -> Node3D:
	var s: Node3D = ZfStar.make(aw, sz, false)
	if s == null:
		return null
	s.set("tag", tag)
	s.set("dmg", u)
	s.set("cast_id", cid)
	_stars.append(s)
	# 场上太多：最老的影位先掉
	var live := stars()
	if live.size() > MAX_STARS:
		var oldest: Node3D = null
		for o in live:
			if bool(o.call("is_anchor")) and (oldest == null or int(o.get("anchored_us")) < int(oldest.get("anchored_us"))):
				oldest = o
		if oldest != null:
			_drop(oldest)
	return s


func _throw(aw: bool, u: float, tag: String, cid: int, side_off := 0.0) -> void:
	var t := _tgt(E_RANGE)
	var from := _hand()
	var aim := Proj.aim_of(t) if t != null else player.center() + aim_dir() * E_RANGE
	if side_off != 0.0:
		var sd := (aim - from).cross(Vector3.UP)
		sd = sd.normalized() if sd.length_squared() > 1e-4 else Vector3.RIGHT
		from += sd * side_off
	var dir := aim - from
	if dir.length_squared() < 0.01:
		dir = aim_dir()
	var s := _new_star(aw, 1.1 if not aw else 0.9, tag, u, cid)
	if s == null:
		return
	s.call("launch", from, dir, E_SPD, E_RANGE)
	HeroFx.send(player, FX_THROW, from, dir.normalized() * E_RANGE, E_RANGE / E_SPD + (1000.0 if aw else 0.0))
	ZfFx.twinkle(from, aw, 0.8, 0.18)
	_st("thrown")


## 每帧：飞着的扫人 / 撞墙，到点的事件（悬停 / 扎地 / 落地 / 到期 / 宿主没了）
func _tick_stars(_dt: float) -> void:
	if _stars.is_empty():
		return
	var tg := Proj.targets(player.get_tree())
	for s in _stars.duplicate():
		if not is_instance_valid(s) or int(s.get("state")) == ZfStar.S.DEAD:
			_stars.erase(s)
			continue
		var st := int(s.get("state"))
		var aw := bool(s.get("aw"))
		if st == ZfStar.S.FLY:
			var a: Vector3 = s.get("prev")
			var b := (s as Node3D).global_position
			var hit_e: Node3D = null
			var best := INF
			for e in tg:
				if not Proj.alive(e) or (s.get("hit_ids") as Dictionary).has(e.get_instance_id()):
					continue
				var c := Proj.aim_of(e)
				var d := _seg_dist(c, a, b)
				if d <= 0.45 + Proj.body_r(e) and a.distance_to(c) < best:
					best = a.distance_to(c)
					hit_e = e
			if hit_e != null:
				_star_hit(s, hit_e, _seg_closest(Proj.aim_of(hit_e), a, b))
				continue
			var wall := player.solid_hit(a, b, 0.4)
			if wall != Vector3.INF:
				s.call("set_ground", wall - (b - a).normalized() * 0.3, STAR_LIFE)
				s.set("ev", "ground")
		var ev := str(s.get("ev"))
		if ev == "":
			continue
		s.set("ev", "")
		var p := (s as Node3D).global_position
		match ev:
			"ground":
				HeroFx.send(player, FX_STICK, p, Vector3.UP, 0.0 + (1000.0 if aw else 0.0))
				_st("anchor_ground")
				Sfx.play("chip", -10.0, 1.5)
			"hover":
				HeroFx.send(player, FX_STICK, p, Vector3.UP, 2.0 + (1000.0 if aw else 0.0))
				_st("anchor_hover")
			"land":
				_land_hit(s)
			"expire", "drop":
				_drop(s)


static func _seg_closest(c: Vector3, a: Vector3, b: Vector3) -> Vector3:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-8:
		return a
	return a + ab * clampf((c - a).dot(ab) / l2, 0.0, 1.0)


static func _seg_dist(c: Vector3, a: Vector3, b: Vector3) -> float:
	return c.distance_to(_seg_closest(c, a, b))


## 飞星打中 e：0.4（觉醒七连 0.18，同一人封顶 0.9）、扎在他身上；被挡 = 掉在他脚边（影位照样有）
func _star_hit(s: Node3D, e: Node3D, at: Vector3) -> void:
	(s.get("hit_ids") as Dictionary)[e.get_instance_id()] = true
	var aw := bool(s.get("aw"))
	var u := float(s.get("dmg"))
	if str(s.get("tag")) == "ae":
		u = _cap(int(s.get("cast_id")), e, u, AE_CAP)
	var v: Vector3 = s.get("vel")
	var dir := v.normalized() if v.length_squared() > 0.01 else aim_dir(e)
	var r := 0
	if u > 0.0:
		r = _hit_one(e, {"dmg": units(u), "kb": 2.5, "stun": 0.35, "pstun": 0.25, "heavy": false, "ranged": true, "dir": dir})
	if r >= 0:
		# 扎在他朝我这一面的身体表面（不是扎进身体中心：那样星被身体挡住看不见）
		var surf := Proj.aim_of(e) - dir * (Proj.body_r(e) + 0.12) + Vector3(randf_range(-0.15, 0.15), randf_range(-0.1, 0.3), randf_range(-0.15, 0.15))
		s.call("stick_to", e, surf)
		HeroFx.send(player, FX_STICK, s.global_position, Vector3.UP, 1.0 + (1000.0 if aw else 0.0))
		Vfx.space_ring(at, 0.9, ZfFx.pal(aw)["star"], 0.25, 0.035)
		Sfx.play("chip", -6.0, 1.3)
		_st("stuck")
		_st("hit_" + str(s.get("tag")))
	else:
		var g := _gpos(e.global_position)
		s.call("set_ground", g + dir * -0.6, STAR_LIFE)
		HeroFx.send(player, FX_STICK, s.global_position, Vector3.UP, 0.0 + (1000.0 if aw else 0.0))
		Sfx.play("block", -8.0, 1.6)
		_st("blocked")


## 星掉了 / 到期 / 收回：画一下删掉，远端一起删
func _drop(s: Node3D, dust := true) -> void:
	if not is_instance_valid(s):
		return
	HeroFx.send(player, FX_STICK, s.global_position, Vector3.UP, 9.0 + (1000.0 if bool(s.get("aw")) else 0.0))
	_stars.erase(s)
	s.call("pop_out", dust)


# ---------- 影闪（blink_press）----------

## 传承中闪现：有影位 → 归我（先亮 0.12 秒再瞬移）；没有 → 照常闪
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


func _rig_play(seq: String) -> void:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("play"):
		(rig as Object).call("play", seq)


## 宿主的「背后」：有 visual（真人 / 木偶）按他面朝的反面；木桩 / 野怪没有朝向 → 我这边的对面
func _behind_dir(host: Node3D) -> Vector3:
	var f := ZfFx.facing_of(host, false)
	if f != Vector3.ZERO and not (host is EnemyDummy):
		return -f
	var d := Proj.aim_of(host) - player.center()
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.01 else -player.air._fwd()


## 从 a 到 b 被实心挡住：退到挡住处前 0.6 米
func _free(a: Vector3, b: Vector3) -> Vector3:
	var hit := player.solid_hit(a, b, 0.4)
	if hit == Vector3.INF:
		return b
	var d := b - a
	return a + d.normalized() * maxf(a.distance_to(hit) - 0.6, 0.0)


func _tick_flick(dt: float) -> void:
	if _flick.is_empty():
		return
	if int(_flick["gen"]) != _gen or player.dead:
		_flick = {}
		return
	_flick["t"] = float(_flick["t"]) - dt
	if float(_flick["t"]) > 0.0:
		return
	var s: Variant = (_flick["star"] as WeakRef).get_ref()
	_flick = {}
	if s == null or not is_instance_valid(s) or not bool(s.call("is_anchor")):
		_st("flick_lost")
		return
	_do_flick(s as Node3D)


## 瞬移到这颗星：落背后 / 落在星那儿；镜头从原处滑过去
func _do_flick(s: Node3D) -> void:
	var aw := _look_aw()
	var host: Node3D = s.call("host")
	var c0 := player.center()
	var from := player.global_position
	var co := _coff()
	var dest_c: Vector3
	if host != null:
		var hc := Proj.aim_of(host)
		dest_c = _free(hc, hc + _behind_dir(host) * BEHIND)
		if player.st != Player.St.AIR:
			player.enter_air_combat()
	else:
		var sp := s.global_position
		dest_c = sp + Vector3.UP * (co.y * 0.6 if int(s.get("state")) == ZfStar.S.GROUND else 0.0)
	var feet := dest_c - co
	feet.y = maxf(feet.y, floor_y(feet) + 0.02)
	# 残影一串：从原处到落点一个接一个冒夜靛剪影（瞬移前照当前姿势）
	if player.visual != null:
		ZfFx.afterimages(player.visual, from, feet, aw, 5)
	player.global_position = feet
	# 镜头：取景中心慢跟（cam_req.lag，读招那 0.12 秒里已经升起来）从原处滑过去。warp_follow 在近身斗法里最多落后 4 米（WARP_MAX），
	# 10 米的影闪 0.1 秒就追上了、看不出「从哪闪到哪」；这里只用它挡住镜头架自己的「换位」判断（偏移 0），超过 24 米（lag 不管）才交给它
	if from.distance_to(feet) < 24.0:
		player.cam.warp_follow(Vector3.ZERO)
	else:
		player.cam.warp_follow(from - feet)
	player.velocity *= 0.5
	var c1 := player.center()
	if host != null:
		var d := Proj.aim_of(host) - c1
		var yaw := atan2(-d.x, -d.z)
		player.face_now(yaw)
		player.air.face_yaw = yaw
		player.air.has_face = true
		player.air.target = host
		_stab_t = STAB_T
		_stab_wr = weakref(host)
		_focus_wr = weakref(host)
		_focus_t = 0.6
	else:
		_drop(s, false)
	_fov_t = 0.3
	ZfFx.flick(c0, c1, aw)
	var b := _body()
	if b != null:
		b.call("dust")
	HeroFx.send(player, FX_FLICK, c0, c1 - c0, (1.0 if host != null else 0.0) + (1000.0 if aw else 0.0))
	Sfx.play("dodge", -4.0, 0.7)
	_st("flick")
	_st("flick_behind" if host != null else "flick_star")
	flick_log.append([from, feet, host != null, host])


## 镜头：瞬移后视野一下、落背后时双人取景；流星雨时退远往下看；千影步时略拉远
func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	var r := {}
	if _fov_t > 0.0:
		r["fov"] = 5.0
		r["rate"] = 10.0
	if _lag_t > 0.0:
		r["lag"] = FLICK_LAG
		r["rate"] = 30.0
	var f: Variant = _focus_wr.get_ref() if _focus_wr != null and _focus_t > 0.0 else null
	if f != null and is_instance_valid(f):
		r["focus"] = f
	if not _seq.is_empty():
		var k := str(_seq.get("kind", ""))
		if k == "r" or k == "ar":
			r["dist"] = 1.2
			if str(_seq.get("ph", "")) in ["up", "rain"]:
				r["dist"] = 1.7
				r["pitch"] = -0.45
				r["rate"] = 3.0
	return r


## 触屏「闪」：有影位时写「影」（会闪到星）
func btn_text(id: String) -> String:
	if id == "dash" and _fruit_on() and newest_anchor() != null:
		return "影"
	return ""


# ---------- Z 星斩 / 觉醒 Z 影分身斩 ----------

func _z(aw: bool) -> void:
	var s := host_star()
	var host: Node3D = s.call("host") if s != null else null
	var c0 := player.center()
	var co := _coff()
	if host != null:
		# 瞬到他身前 1.6 米、一记 X 斩（2026-12-02 PvP 实测：原来斩穿落到他身后，对面那一端判定时人已经在背后，护体一会儿挡得住一会儿挡不住；
		# 「闪到背后」是影闪的事，星斩从正面来 = 设计写的「星先亮 0.12 秒：护体」才靠得住）
		var hc := Proj.aim_of(host)
		var dir := hc - c0
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.01 else aim_dir(host)
		var dest_c := _free(hc, hc - dir * 1.6)
		var feet := dest_c - co
		feet.y = maxf(feet.y, floor_y(feet) + 0.02)
		if player.visual != null:
			ZfFx.afterimages(player.visual, player.global_position, feet, aw, 3)
		player.global_position = feet
		player.cam.warp_follow((c0 - co) - feet)
		_face(dir)
		var r := _hit_one(host, {"dmg": units(Z_U), "kb": 6.0, "stun": 0.5, "pstun": 0.35, "heavy": true, "dir": dir})
		_drop(s, true)
		ZfFx.band(c0, player.center(), aw)
		ZfFx.xcut(hc, dir, aw)
		HeroFx.send(player, FX_FLICK, c0, player.center() - c0, 0.0 + (1000.0 if aw else 0.0))
		HeroFx.send(player, FX_XCUT, hc, dir, 1000.0 if aw else 0.0)
		if r >= 0:
			Combat.hitstop(0.05, 0.03)
			player.cam.add_trauma(0.22)
		_st("z_warp")
		_st("z_hit" if r >= 0 else "z_miss")
		return
	# 没有星在人身上：往前冲斩 9 米（位移由 _tick_dash 每帧给）
	var t := near_target(Z_DASH)
	var dir2 := aim_dir(t)
	var to_c := c0 + dir2 * Z_DASH
	if t != null:
		var tc := Proj.aim_of(t)
		to_c = tc + dir2 * 1.5
		if c0.distance_to(to_c) > Z_DASH:
			to_c = c0 + dir2 * Z_DASH
	to_c = _free(c0, to_c)
	var n := hit_line(c0, dir2, c0.distance_to(to_c) + 0.5, 1.1, {"dmg": units(Z_DASH_U), "kb": 6.0, "stun": 0.5, "pstun": 0.35, "heavy": true, "dir": dir2})
	_dash = {"from": player.global_position, "to": to_c - co, "t": 0.0, "T": 0.12, "gen": _gen}
	_face(dir2)
	ZfFx.xcut(to_c if t == null else Proj.aim_of(t), dir2, aw)
	ZfFx.band(c0, to_c, aw, 1.3)
	HeroFx.send(player, FX_FLICK, c0, to_c - c0, 0.0 + (1000.0 if aw else 0.0))
	HeroFx.send(player, FX_XCUT, to_c if t == null else Proj.aim_of(t), dir2, 1000.0 if aw else 0.0)
	if n > 0:
		Combat.hitstop(0.05, 0.03)
		player.cam.add_trauma(0.2)
	player.cam.fov_punch(5.0)
	_st("z_dash")
	_st("z_hit" if n > 0 else "z_miss")


func _face(dir: Vector3) -> void:
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 1e-4:
		return
	var yaw := atan2(-d.x, -d.z)
	player.face_now(yaw)
	player.air.face_yaw = yaw
	player.air.has_face = true


func _tick_dash(dt: float) -> void:
	if _dash.is_empty():
		return
	var air := player.air
	if int(_dash["gen"]) != _gen or air.state != air.A.ATTACK or not str(air.move_id).begins_with("zf47_"):
		_dash = {}
		return
	_dash["t"] = float(_dash["t"]) + dt
	var u := clampf(float(_dash["t"]) / float(_dash["T"]), 0.0, 1.0)
	var to: Vector3 = _dash["to"]
	var p2: Vector3 = (_dash["from"] as Vector3).lerp(to, u)
	air.drive_vel = (p2 - player.global_position) / maxf(dt, 1e-3)
	if u >= 1.0:
		_dash = {}
		player.velocity = Vector3.ZERO


## 影分身斩：瞬到他背后，原地的影分身同时冲过来，两面夹击（0.55 + 0.55）
func _az() -> void:
	var s := host_star(AZ_RANGE)
	var host: Node3D = s.call("host") if s != null else null
	if host == null:
		host = _tgt(AZ_RANGE)
	if host == null:
		_z(true)
		return
	var c0 := player.center()
	var co := _coff()
	var hc := Proj.aim_of(host)
	var bd := _behind_dir(host)
	# 原地留影分身（身体的残影），然后人瞬到背后
	if player.visual != null:
		Vfx.body_ghost(player.visual, ZfFx.pal(true)["mid"], 0.6, 0.35)
	var dest_c := _free(hc, hc + bd * 1.6)
	var feet := dest_c - co
	feet.y = maxf(feet.y, floor_y(feet) + 0.02)
	if player.visual != null:
		ZfFx.afterimages(player.visual, player.global_position, feet, true, 4)
	player.global_position = feet
	player.cam.warp_follow((c0 - co) - feet)
	_face(hc - player.center())
	player.air.target = host
	if s != null:
		_drop(s, true)
	var back := -bd
	var r1 := _hit_one(host, {"dmg": units(AZ_U), "kb": 3.0, "stun": 0.55, "pstun": 0.35, "heavy": true, "dir": back})
	ZfFx.flick(c0, player.center(), true)
	ZfFx.xcut(hc, back, true)
	HeroFx.send(player, FX_FLICK, c0, player.center() - c0, 1001.0)
	HeroFx.send(player, FX_XCUT, hc, back, 1000.0)
	_st("az_back" if r1 >= 0 else "az_miss")
	# 影分身从原处冲过来（0.1 秒后从正面再斩一下）
	var hw: WeakRef = weakref(host)
	_later_add(0.1, func() -> void:
		var h: Variant = hw.get_ref()
		if h == null or not is_instance_valid(h) or not Proj.alive(h as Node3D):
			return
		var hc2 := Proj.aim_of(h as Node3D)
		var fd := hc2 - c0
		fd = fd.normalized() if fd.length_squared() > 0.01 else -back
		ZfFx.band(c0, hc2, true, 1.6)
		ZfFx.shadow_out(hc2 - fd * 0.8, true, 0.9)
		ZfFx.xcut(hc2, fd, true, 1.15)
		HeroFx.send(player, FX_XCUT, hc2, fd, 1000.0)
		var r2 := _hit_one(h as Node3D, {"dmg": units(AZ_U), "kb": 7.0, "stun": 0.6, "pstun": 0.4, "heavy": true, "dir": fd})
		if r2 >= 0:
			Combat.hitstop(0.06, 0.03)
			player.cam.add_trauma(0.3)
			_st("az_front"))
	_fov_t = 0.3


# ---------- Q 星落 / 觉醒 Q 星陨（落点按 _rain_pts 定死，远端算的一样）----------

## 圈心 c、n 颗、圈半径 r 的落点：圆心一颗，其余分两圈（近圈 0.25r、远圈 0.8r；近圈要在落点判定半径里，站着不动的人吃满封顶）
static func _rain_pts(c: Vector3, n: int, r: float) -> Array:
	var out: Array = [c]
	var rest := n - 1
	var inner := rest / 2
	for k in rest:
		var ring := 0.25 if k < inner else 0.8
		var m := inner if k < inner else rest - inner
		var idx := k if k < inner else k - inner
		var a := TAU * float(idx) / float(maxi(m, 1)) + (0.0 if k < inner else PI / float(maxi(m, 1)))
		out.append(c + Vector3(cos(a), 0.0, sin(a)) * r * ring)
	return out


func _rain(aw: bool, n := -1, r := -1.0, T := -1.0, tag := "") -> void:
	var nn := (AQ_N if aw else Q_N) if n < 0 else n
	var rr := (AQ_R if aw else Q_R) if r < 0.0 else r
	var tt := Q_T if T < 0.0 else T
	var tg := ("aq" if aw else "q") if tag == "" else tag
	var t := _tgt(24.0)
	var c := Proj.aim_of(t) if t != null else player.center() + aim_dir() * 10.0
	c = _gpos(c)
	var from := _hand()
	_cast_n += 1
	var pts := _rain_pts(c, nn, rr)
	for k in pts.size():
		var p: Vector3 = pts[k]
		p.y = floor_y(p)
		var s := _new_star(aw, 1.0, tg, AQ_U if aw else Q_U, _cast_n)
		if s == null:
			continue
		s.call("toss", from, p, 7.0 + 1.5 * float(k % 3), tt + 0.025 * float(k))
	ZfFx.warn_ring(c, rr, tt, aw)
	HeroFx.send(player, FX_RAIN, c, from - c, float(nn) + 100.0 * roundf(rr) + (1000.0 if aw else 0.0))
	QiFx.wave(_gpos(player.center()) if alt() < 4.0 else player.center(), 2.5, ZfFx.pal(aw)["mid"], 0.3, true, 0.03)
	Sfx.play("elem_light_cast", -6.0, 1.06)
	_st("rain_cast")


## 一颗落下的星：落点 Q_HIT_R 米内的人挨一下（同一批每人封顶）；星陨定身
func _land_hit(s: Node3D) -> void:
	var g := s.global_position
	var aw := bool(s.get("aw"))
	var tag := str(s.get("tag"))
	ZfFx.land(_gpos(g), aw, tag == "aq")
	if tag == "aq" or tag == "q":
		blast(_gpos(g), 0.8, 0.25)
	_st("landed")
	var cap := AQ_CAP if tag == "aq" else (Q_CAP if tag == "q" else 0.0)
	if cap <= 0.0:
		return
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var hd := Vector2(ec.x - g.x, ec.z - g.z).length()
		# 星是从天上落下来的：落点那一竖条里的人都挨（空战里人浮在离地 3 米上下；2026-12-02 PvP 实测，原来只认 4 米以下）
		if hd > Q_HIT_R + Proj.body_r(e) or ec.y - g.y > 8.0 or ec.y - g.y < -1.5:
			continue
		var u := _cap(int(s.get("cast_id")), e, float(s.get("dmg")), cap)
		if u <= 0.0:
			continue
		var info := {"dmg": units(u), "kb": 2.0, "stun": 0.3, "pstun": 0.2, "heavy": false, "ranged": true, "dir": Vector3.DOWN}
		if tag == "aq":
			info["kb"] = 0.0
			info["stun"] = AQ_ROOT
			info["pstun"] = AQ_PROOT
		if _hit_one(e, info) >= 0:
			_st("hit_" + tag)


# ---------- R 千影步 / 觉醒 R 逐影·流星雨 ----------

func _hops_begin(aw: bool) -> void:
	_cast_n += 1
	hop_log.clear()
	var need := 4 if aw else 1
	var wait := 0.0
	if anchors(FLICK_R).size() < need:
		_rain(aw, AR_AUTO if aw else R_AUTO, 2.6 if aw else 2.4, AUTO_T, "r")
		wait = AUTO_T + 0.12
		_st("auto_toss")
	_seq = {"kind": "ar" if aw else "r", "ph": "wait", "t": wait, "n": 0, "cid": _cast_n, "gen": _gen, "last": player.center(), "aw": aw}
	ZfFx.shadow_in(player.center(), aw, 1.2)
	QiFx.wave(_gpos(player.center()) if alt() < 4.0 else player.center(), 4.0, ZfFx.pal(aw)["mid"], 0.3, true, 0.04)
	Sfx.play("ult" if aw else "dodge", -8.0 if aw else -5.0, 1.0 if aw else 0.8)


## 下一跳去哪：离现在最近的影位
func _next_hop() -> Node3D:
	var best: Node3D = null
	var bd := INF
	var c := player.center()
	for s in anchors(FLICK_R + 8.0):
		var d := (s as Node3D).global_position.distance_to(c)
		if d < bd:
			bd = d
			best = s
	return best


func _tick_seq(dt: float) -> void:
	if _seq.is_empty():
		return
	if int(_seq["gen"]) != _gen or player.dead:
		_seq = {}
		return
	var kind := str(_seq["kind"])
	var air := player.air
	if kind == "ae":
		_tick_ae(dt)
		return
	if kind == "r" and (air.state != air.A.ATTACK or air.move_id != "zf47_r"):
		_seq = {}
		_st("r_cut")
		return
	_seq["t"] = float(_seq["t"]) - dt
	var aw := bool(_seq["aw"])
	if aw:
		air.drive_vel = Vector3.ZERO
	match str(_seq["ph"]):
		"wait":
			if float(_seq["t"]) <= 0.0:
				_seq["ph"] = "hop"
				_seq["t"] = 0.0
		"hop":
			if float(_seq["t"]) > 0.0:
				return
			var s := _next_hop()
			if s == null or int(_seq["n"]) >= (AR_N if aw else R_N):
				_hops_end(aw)
				return
			_hop_to(s, aw)
			_seq["t"] = AR_HOP if aw else R_HOP
		"up":
			var u := clampf(1.0 - float(_seq["t"]) / AR_UP_T, 0.0, 1.0)
			var top: Vector3 = _seq["top"]
			var base: Vector3 = _seq["base"]
			var p2 := base.lerp(top, u * u * (3.0 - 2.0 * u))
			air.drive_vel = (p2 - player.global_position) / maxf(dt, 1e-3)
			if float(_seq["t"]) <= 0.0:
				_rain_begin()
		"rain":
			air.drive_vel = Vector3.ZERO
			player.velocity = Vector3.ZERO
			_tick_shower(dt)


func _hop_to(s: Node3D, aw: bool) -> void:
	var host: Node3D = s.call("host")
	var a := player.center()
	var co := _coff()
	var dest_c := s.global_position
	if host != null:
		var hc := Proj.aim_of(host)
		dest_c = _free(hc, hc + _behind_dir(host) * 1.4)
	var feet := dest_c - co
	feet.y = maxf(feet.y, floor_y(feet) + 0.02)
	var a_feet := player.global_position
	if player.visual != null:
		ZfFx.afterimages(player.visual, a_feet, feet, aw, 2)
	player.global_position = feet
	player.cam.warp_follow((a - co) - feet)
	var b := player.center()
	# 沿路破坏：贴地的那几跳犁一道浅沟、落点一个浅坑（手册：平时的招浅坑、半径减半）
	if a_feet.y - floor_y(a_feet) < 2.0 and feet.y - floor_y(feet) < 2.0:
		trench(_gpos(a_feet), _gpos(feet), 1.0, 0.3)
	if feet.y - floor_y(feet) < 2.0:
		blast(_gpos(feet), 0.9 if not aw else 1.2, 0.28)
	var d := b - a
	if d.length_squared() > 0.01:
		_face(d)
	hop_log.append(s.global_position)
	_drop(s, false)
	_seq["n"] = int(_seq["n"]) + 1
	# 2.5 米内的人：0.22（觉醒 0.1），同一批每人封顶
	var cid := int(_seq["cid"])
	for e in Proj.targets(player.get_tree()):
		# 每一跳按「一竖条」判：水平 2.5 米内、上下 5 米内（星多半扎在浮空的人脚下的地上：2026-12-02 PvP 实测，按球判够不着）
		var ec2 := Proj.aim_of(e)
		if not Proj.alive(e) or Vector2(ec2.x - b.x, ec2.z - b.z).length() > R_HIT_R + Proj.body_r(e) or absf(ec2.y - b.y) > 5.0:
			continue
		var u := _cap(cid, e, AR_U if aw else R_U, AR_CAP if aw else R_CAP)
		if u <= 0.0:
			continue
		var hd := Proj.aim_of(e) - a
		var info := {"dmg": units(u), "kb": 2.5, "stun": 0.35, "pstun": 0.2, "heavy": false, "dir": hd.normalized() if hd.length_squared() > 0.01 else Vector3.UP}
		if _hit_one(e, info) >= 0:
			var ec := Proj.aim_of(e)
			var cut := (ec - a).cross(Vector3.UP)
			Vfx._stroke(ec - cut.normalized() * 1.4, ec + cut.normalized() * 1.4, ZfFx.pal(aw)["silver"], 0.12, 0.05, 0.14)
			_st("hop_hit")
	ZfFx.hop(a, b, aw)
	HeroFx.send(player, FX_CHAIN, a, b - a, float(_seq["n"]) + (1000.0 if aw else 0.0))
	player.cam.add_trauma(0.08)
	Sfx.play("dodge", -9.0, 0.9 + 0.06 * float(_seq["n"]))
	_st("hop")


func _hops_end(aw: bool) -> void:
	var c := player.center()
	var g := _gpos(c) if alt() < 4.0 else c
	if not aw:
		# 千影步收尾：最后一处一圈 0.3
		var n := hit_area(c, R_FIN_R, {"dmg": units(R_FIN_U), "kb": 8.0, "stun": 0.5, "pstun": 0.35, "heavy": true})
		ZfFx.finale(g, R_FIN_R, false)
		CgFx.ring_warp(c, Vector3.UP, R_FIN_R * 1.1, ZfFx.pal(false)["star"], 0.4, 0.06)
		if alt() < 2.5:
			blast(g, 1.6, 0.4)
		HeroFx.send(player, FX_CHAIN, c, Vector3.ZERO, 99.0)
		player.cam.add_trauma(0.3)
		if n > 0:
			Combat.hitstop(0.05, 0.03)
		_clear_all(true)
		_st("r_done")
		_seq = {}
		_later_add(0.12, func() -> void:
			var air := player.air
			if air.state == air.A.ATTACK and air.move_id == "zf47_r":
				air._to_idle())
		return
	# 流星雨：冲上 15 米
	var rc := c
	var t := _tgt(30.0)
	if t != null:
		rc = Proj.aim_of(t)
	_seq["rc"] = _gpos(rc)
	_seq["ph"] = "up"
	_seq["t"] = AR_UP_T
	_seq["base"] = player.global_position
	_seq["top"] = player.global_position + Vector3.UP * AR_UP
	ZfFx.shadow_out(c, true, 1.2)
	CgFx.ring_warp(c, Vector3.UP, 2.4, ZfFx.pal(true)["star"], 0.35, 0.06)
	Sfx.play("whoosh_fist", -4.0, 0.7)


func _rain_begin() -> void:
	var rc: Vector3 = _seq["rc"]
	_seq["ph"] = "rain"
	_seq["t"] = AR_RAIN_T
	_seq["tick"] = 0.0
	_seq["k"] = 0
	_seq["mt"] = 0.0
	# 星芒圈在人脚下一点（镜头这时在上方往下看：放在头顶会糊满屏）
	var sky := player.center() - Vector3.UP * 1.2
	ZfFx.sky_ring(sky, 4.5, true, AR_RAIN_T + 0.3)
	ZfFx.warn_ring(rc, AR_RAIN_R, AR_RAIN_T, true)
	HeroFx.send(player, FX_SHOWER, rc, sky - rc, AR_RAIN_T)
	_clear_all(true)
	Sfx.fin("zhuying_feixing", AR_RAIN_T)
	_st("shower")


func _tick_shower(dt: float) -> void:
	var rc: Vector3 = _seq["rc"]
	_seq["mt"] = float(_seq["mt"]) - dt
	if float(_seq["mt"]) <= 0.0:
		_seq["mt"] = 0.05 if Vfx.lite else 0.03
		var a := randf() * TAU
		var rr := sqrt(randf()) * AR_RAIN_R
		var g := rc + Vector3(cos(a), 0.0, sin(a)) * rr
		g.y = floor_y(g)
		var src := player.center() + Vector3(randf_range(-3.0, 3.0), randf_range(0.0, 2.0), randf_range(-3.0, 3.0))
		ZfFx.meteor(src, g, true, randf_range(0.22, 0.3))
	_seq["tick"] = float(_seq["tick"]) - dt
	if float(_seq["tick"]) <= 0.0 and int(_seq["k"]) < AR_TICKS:
		_seq["tick"] = AR_RAIN_T / float(AR_TICKS)
		_seq["k"] = int(_seq["k"]) + 1
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			if Vector2(ec.x - rc.x, ec.z - rc.z).length() > AR_RAIN_R + Proj.body_r(e) or ec.y - rc.y > 8.0:
				continue
			if _hit_one(e, {"dmg": units(AR_RAIN_U / float(AR_TICKS)), "kb": 1.5, "stun": 0.3, "pstun": 0.2, "heavy": false, "ranged": true, "dir": Vector3.DOWN}) >= 0:
				_st("rain_hit")
		player.cam.add_trauma(0.08)
		for j in 2:
			var bp := rc + Vector3(randf_range(-5.5, 5.5), 0.0, randf_range(-5.5, 5.5))
			blast(_gpos(bp), 1.3, 0.35)
		QiFx.wave(rc, AR_RAIN_R * 0.9, ZfFx.pal(true)["mid"], 0.3, false, 0.03)
	if float(_seq["t"]) <= 0.0:
		_shower_end()


func _shower_end() -> void:
	var rc: Vector3 = _seq["rc"]
	_seq = {}
	ZfFx.finale(rc, AR_RAIN_R * 0.6, true)
	CgFx.ring_warp(rc + Vector3.UP * 0.5, Vector3.UP, AR_RAIN_R * 0.8, ZfFx.pal(true)["star"], 0.45, 0.06)
	blast(rc, 2.6, 0.7)
	ZfFx.manga(rc)
	player.cam.slam(0.6)
	player.cam.impact(0.3)
	Combat.hitstop(0.08, 0.04)
	_st("ar_done")
	finish_all()
	var air := player.air
	if air.state == air.A.ATTACK and air.move_id == "zf47_ar":
		air._to_idle()


## 觉醒 E 七星连珠：0.6 秒里一枚接一枚（左右手交替、往两侧偏一点 = 一条线）
func _tick_ae(dt: float) -> void:
	_seq["t"] = float(_seq["t"]) + dt
	var every := AE_T / float(AE_N)
	while int(_seq["n"]) < AE_N and float(_seq["t"]) >= every * float(_seq["n"]):
		var k := int(_seq["n"])
		_throw(true, AE_U, "ae", int(_seq["cid"]), (0.35 if k % 2 == 0 else -0.35))
		_seq["n"] = k + 1
		Sfx.play("blade_draw", -9.0, 1.5 + 0.05 * float(k))
	if int(_seq["n"]) >= AE_N:
		_seq = {}


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	ZfFx.eat_burst(player.center(), aw)
	var b := _body()
	if b != null:
		b.call("burst")
	HeroFx.send(player, FX_EAT, player.center(), ZfFx.facing_of(player), 1000.0 if aw else 0.0)


func _fx_awk() -> void:
	var b := _body()
	if b != null:
		b.call("burst")
	ZfFx.dipper(player.center(), ZfFx.facing_of(player), true)
	ZfFx.shadow_out(player.center(), true, 1.0)
	HeroFx.send(player, FX_EAT, player.center(), ZfFx.facing_of(player), 1000.0)


## 传承登场演出里的自己的特效（def.cine_fx）
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("burst")
	ZfFx.dipper(player.center(), ZfFx.facing_of(player), _look_aw(), 0.35)


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_tick_ammo(dt)
	_tick_stars(dt)
	_tick_flick(dt)
	_tick_dash(dt)
	_tick_seq(dt)
	_tick_later(dt)
	_stab_t = maxf(_stab_t - dt, 0.0)
	_fov_t = maxf(_fov_t - dt, 0.0)
	_lag_t = maxf(_lag_t - dt, 0.0)
	_focus_t = maxf(_focus_t - dt, 0.0)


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


func _tick_ammo(dt: float) -> void:
	_gap = maxf(_gap - dt, 0.0)
	if _ammo < E_N:
		_regen -= dt
		if _regen <= 0.0:
			_ammo += 1
			_regen = E_REGEN if _ammo < E_N else 0.0
	_sync_e_cd()
	var want := 4 if _aw(0) else _ammo
	if want != _lit:
		var b := _body()
		if b != null:
			b.call("set_ammo", want, _lit >= 0)
			_lit = want


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_all(false)
	_ammo = E_N
	_regen = 0.0
	_gap = 0.0
	_caps.clear()
	_seq = {}
	_dash = {}
	_flick = {}
	_later.clear()
	_stab_t = 0.0
	_lit = -1
	Look.attach_half(player.hero, _look_aw())
	if not _cev_on and player.melee != null:
		player.melee.combat_event.connect(_on_cev)
		_cev_on = true


func on_fruit_end() -> void:
	_clear_all(true)
	_seq = {}
	_dash = {}
	_flick = {}
	_later.clear()
	_stab_t = 0.0
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	if _cev_on and player.melee != null and player.melee.combat_event.is_connected(_on_cev):
		player.melee.combat_event.disconnect(_on_cev)
	_cev_on = false
	super.on_fruit_end()


func _clear_all(dust: bool) -> void:
	for s in _stars:
		if is_instance_valid(s):
			if bool(s.call("is_anchor")):
				HeroFx.send(player, FX_STICK, (s as Node3D).global_position, Vector3.UP, 9.0)
			s.call("pop_out", dust)
	_stars.clear()


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())
	_lit = -1


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)
	_lit = -1


# ---------- 联机画面（远端；本机画面是同一套 ZfFx 函数）----------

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


## 远端的木偶星：离 pos 最近的那颗（flying = 只找飞着的 / 否则只找影位）
static func _near_puppet(pos: Vector3, r: float, flying: bool) -> Node3D:
	if not HeroFx.ok():
		return null
	var best: Node3D = null
	var bd := r
	for c in Vfx.root.get_children():
		if not is_instance_valid(c):
			continue
		var sc: Variant = c.get_script()
		if sc == null or not (sc as Script).resource_path.ends_with("zf_star.gd") or not bool(c.get("puppet")):
			continue
		if bool(c.call("flying")) != flying or (not flying and not bool(c.call("is_anchor"))):
			continue
		var d := (c as Node3D).global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = c as Node3D
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not ZfFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			if aw:
				ZfFx.dipper(pos, dir, true)
				ZfFx.shadow_out(pos, true, 1.0)
			else:
				ZfFx.eat_burst(pos, false)
		FX_END:
			ZfFx.stardust(pos, false, 6)
		FX_THROW:
			var s: Node3D = ZfStar.make(aw, 0.9 if not aw else 0.75, true)
			if s != null:
				s.call("launch", pos, dir, E_SPD, maxf(dir.length(), 1.0))
		FX_STICK:
			var code := int(roundf(v))
			if code == 3:
				ZfFx.pre_flash(pos, aw)
				return
			if code == 9:
				var old := _near_puppet(pos, 2.5, false)
				if old != null:
					old.call("pop_out", true)
				return
			var fly := _near_puppet(pos, 4.0, true)
			if fly != null:
				fly.call("pop_out", false)
			var s2: Node3D = ZfStar.make(aw, 0.9, true)
			if s2 == null:
				return
			match code:
				1:
					var host := _near_body(pos, 1.6)
					if host != null:
						s2.call("stick_to", host, pos)
					else:
						s2.call("hover", pos, STAR_LIFE)
				2:
					s2.call("hover", pos, HOVER_LIFE)
				_:
					s2.call("set_ground", pos - Vector3.UP * 0.25, STAR_LIFE)
		FX_FLICK:
			if dir.length_squared() > 0.01:
				ZfFx.flick(pos, pos + dir, aw)
		FX_XCUT:
			ZfFx.xcut(pos, dir, aw)
		FX_RAIN:
			var n := clampi(int(fmod(v, 100.0)), 1, 12)
			var r := floorf(v / 100.0)
			var from := pos + dir
			ZfFx.warn_ring(pos, r, Q_T, aw)
			var pts := _rain_pts(pos, n, r)
			for k in pts.size():
				var p: Vector3 = pts[k]
				p.y = ZfFx.floor_at(p.x, p.z)
				var s3: Node3D = ZfStar.make(aw, 0.8, true)
				if s3 != null:
					s3.call("toss", from, p, 7.0 + 1.5 * float(k % 3), Q_T + 0.025 * float(k))
		FX_CHAIN:
			if int(v) == 99:
				ZfFx.finale(Vector3(pos.x, ZfFx.floor_at(pos.x, pos.z), pos.z) if pos.y - ZfFx.floor_at(pos.x, pos.z) < 4.0 else pos, R_FIN_R, aw)
				return
			ZfFx.hop(pos, pos + dir, aw)
			var used := _near_puppet(pos + dir, 2.5, false)
			if used != null:
				used.call("pop_out", false)
		FX_SHOWER:
			var sky := pos + dir
			ZfFx.sky_ring(sky, 4.5, true, maxf(v, 0.3) + 0.3)
			ZfFx.warn_ring(pos, AR_RAIN_R, maxf(v, 0.3), true)
			var m := 16 if Vfx.lite else 28
			for i in m:
				var a := randf() * TAU
				var g := pos + Vector3(cos(a), 0.0, sin(a)) * sqrt(randf()) * AR_RAIN_R
				g.y = ZfFx.floor_at(g.x, g.z)
				var src := sky + Vector3(randf_range(-3.0, 3.0), randf_range(0.0, 2.0), randf_range(-3.0, 3.0))
				var tw := Vfx.root.create_tween()
				tw.tween_interval(maxf(v, 0.3) * float(i) / float(m))
				tw.tween_callback(func() -> void: ZfFx.meteor(src, g, true, randf_range(0.22, 0.3)))


## 预热：飞星（两套配色 + 暗星）、标记三种、长巾材质。影子烟 / 波动 / 刀光在化龙 / 苍鸿的预热里编过
static func warm_nodes() -> Array:
	return ZfFx.warm_nodes() + Look.warm_nodes()
