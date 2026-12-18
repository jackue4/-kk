extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「朱砂霹雳弹」的技能脚本（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/zhusha_pilidan/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 ZhushaPilidanKit），air_melee._layer_moves = def_zhusha_pilidan.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里放弹 / 布雷 / 起跳 / 蓄力；之后的判定（粘上谁、引信、地雷触发、闪现甩掉、
## 连爆队列、冲天的弧线、自爆）都在 _tick 里按每颗弹（zp_pellet.gd）的状态算。画面在 zp_fx.gd（本机和联机共用）。
##
## 核心规则「引信 / 连爆」：朱砂弹粘在人身上（或飞到头悬停）就开始烧引信，到点自己炸；任何一次爆炸炸到还没炸的弹 / 雷，都把它当场点着
## （排进连爆队列，每跳隔 CHAIN_STEP 秒、一道电弧连过去）。被掌 / 雷 / 冲天 / 劫点爆的朱砂弹 +CHAIN_U；朱砂弹之间互相点着不加（只是提前炸）。
## 被粘的人高速位移（闪现 / 被打飞，速度 ≥ SHAKE_V）→ 身上的弹被甩掉、悬在原地照炸（炸不到他）。
## E 的弹药 = 腰间三颗雷珠（zp_body.gd）：_ammo / _regen / _gap 自己记，cds[0] 每帧按它们改写（界面照常读冷却 + skill_charges）。
## 延时的东西一律认 _gen（吃 / 结束 +1）；传承结束时还在场的弹 / 雷全部散掉（kit 不再 tick）。号段 2080~2109。故意不写 class_name。

const Def := preload("res://scripts/inherit/zhusha_pilidan/def_zhusha_pilidan.gd")
const Look := preload("res://scripts/inherit/zhusha_pilidan/look_zhusha_pilidan.gd")
const ZpFx := preload("res://scripts/inherit/zhusha_pilidan/zp_fx.gd")
const ZpPellet := preload("res://scripts/inherit/zhusha_pilidan/zp_pellet.gd")
const ZpBody := preload("res://scripts/inherit/zhusha_pilidan/zp_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2080
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_TOSS := FX0 + 2      # 抛弹：pos 出手点，dir = 落点 − 出手点，roll = 飞行秒 + 1000 × 觉醒
const FX_BOOM := FX0 + 3      # 爆炸：pos 爆心，roll = 半径 + 100 × 档 + 1000 × 觉醒
const FX_STICK := FX0 + 4     # 粘上 / 悬停：pos，roll = 引信秒 + 100 × 大雷 + 1000 × 觉醒
const FX_MINE := FX0 + 5      # 布雷：pos 圈心，dir = (半径, 颗数, 起始角)，roll = 存在秒 + 1000 × 觉醒
const FX_LEAP := FX0 + 6      # 霹雳冲天起跳：pos 起跳点，dir = 落点 − 起跳点，roll = 飞行秒
const FX_CHARGE := FX0 + 7    # 自爆蓄力：pos 人，roll = 蓄力秒
const FX_ZAP := FX0 + 8       # 电弧：pos a，dir = b − a，roll 1000 = 觉醒配色

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const E_U := 0.35
const E_R := 2.4
const E_FUSE := 1.6
const E_RANGE := 22.0
const E_FWD := 14.0
const E_N := 3
const E_REGEN := 2.6
const E_GAP := 0.3
const CHAIN_U := 0.15         # 被掌 / 雷 / 冲天 / 劫点爆的朱砂弹多炸这么多
const CHAIN_STEP := 0.06
const SHAKE_V := 30.0         # 宿主速度（米 / 秒，平滑过）超过这个 = 闪现 / 被打飞：弹被甩掉
const AE_U := 0.4
const AE_FUSE := 1.0
const AE_N := 3
const AE_ZAP_R := 6.0
const Z_U := 0.75
const Z_R := 2.4
const Z_RANGE := 10.0
const AZ_U := 0.55
const AZ_PULL_U := 0.55
const AZ_RANGE := 12.0
const AZ_FUSE := 1.0
const Q_U := 0.3
const Q_R := 2.2
const Q_N := 6
const Q_RING := 3.5
const Q_ARM := 0.5
const Q_LIFE := 8.0
const Q_TRIG := 1.4
const Q_CLICK := 0.2
const AQ_N := 8
const AQ_RING := 4.5
const AQ_SEEK := 8.0
const AQ_SPD := 3.0
const AQ_CAP := 3
const AQ_STEP := 0.07
const R_UP_U := 0.15
const R_UP_R := 2.4
const R_U := 0.85
const R_R := 4.0
const R_RANGE := 18.0
const R_FWD := 14.0
const R_FLY := 0.6
const AR_U := 1.8
const AR_R := 9.0
const AR_CHARGE := 1.0

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位）
const U := [[E_U, AE_U * AE_N], [Z_U, AZ_U + AZ_PULL_U], [Q_U, Q_U], [R_U, AR_U]]

var _bombs: Array = []        # 场上本机的弹 / 雷（zp_pellet.gd 节点）
var _q: Array = []            # 连爆队列：[剩几秒, 弹, 加不加 CHAIN_U, 从哪儿连过来]
var _ammo := E_N
var _regen := 0.0
var _gap := 0.0
var _cast_n := 0
var _caps := {}               # "批号_目标 id" → 这一批打中他几次（千雷阵每人最多吃三颗）
var _leap := {}               # 霹雳冲天飞行中
var _jie := {}                # 霹雳朱砂劫蓄力中
var _tether_t := 0.0


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _leap.is_empty() or not _jie.is_empty():
		return false
	var air := player.air
	match i:
		0:
			if not aw and _ammo <= 0:
				return false
			return air.kit_move("zp36_ae" if aw else "zp36_e", near_target(E_RANGE), false, false)
		1:
			var t := near_target(AZ_RANGE if aw else Z_RANGE)
			return air.kit_move("zp36_az" if aw else "zp36_z", t, t != null, false)
		2:
			return air.kit_move("zp36_aq" if aw else "zp36_q", near_target(20.0), false, false)
		3:
			if aw:
				return air.kit_move("zp36_ar", near_target(20.0), false, false)
			return air.kit_move("zp36_r", near_target(R_RANGE), false, false)
	return false


## E 的弹药记账（kit_inherit.press 在 _cast 成功后调）：扔一颗少一颗，回弹从第一颗用掉时开始计
func _commit(i: int, aw: bool) -> void:
	super._commit(i, aw)
	if i != 0 or aw:
		return
	_ammo = maxi(_ammo - 1, 0)
	if _regen <= 0.0:
		_regen = E_REGEN
	_gap = E_GAP
	_sync_e_cd()
	var b := _body()
	if b != null:
		b.call("set_ammo", _ammo)
	_st("thrown")


func _sync_e_cd() -> void:
	cds[0] = maxf(_gap, 0.0 if _ammo > 0 else _regen)


## 界面：E 一格剩几发（触屏键外一圈小点 / 桌面格子里「2/3」）；觉醒 E 不按发数
func skill_charges(i: int) -> Vector2i:
	if i != 0 or slot_locked(0) or _aw(0):
		return Vector2i(-1, -1)
	return Vector2i(_ammo, E_N)


func ammo() -> int:
	return _ammo


## 走查：弹药回满、场上的弹 / 雷收掉
func zp_refill() -> void:
	_clear_all(false)
	_ammo = E_N
	_regen = 0.0
	_gap = 0.0
	cds[0] = 0.0
	var b := _body()
	if b != null:
		b.call("set_ammo", _ammo, false)


func bombs() -> Array:
	return _bombs.filter(func(b: Variant) -> bool: return is_instance_valid(b))


func leaping() -> bool:
	return not _leap.is_empty()


func charging() -> bool:
	return not _jie.is_empty()


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_toss()
		"ae":
			_toss_ae()
		"z":
			_palm(false)
		"az":
			_palm(true)
		"q":
			_mines(false)
		"aq":
			_mines(true)
		"r":
			_leap_begin()
		"ar":
			_jie_begin()


# ---------- 小工具 ----------

func _body() -> Node3D:
	if player == null or not is_instance_valid(player) or player.hero == null:
		return null
	return ZpBody.of(player.hero)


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


func _near_floor(p: Vector3, h := 3.0) -> bool:
	return p.y - floor_y(p) < h


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _new_bomb(kind: int, aw: bool, size: float, tag: String) -> Variant:
	var b: Variant = ZpPellet.make(kind, aw, size, false)
	if b == null:
		return null
	b.set("tag", tag)
	_bombs.append(b)
	return b


## 爆炸的判定：c 周围 r 米内的敌方各挨一下，返回打中的人。cap_id / cap：同一批（千雷阵）每人最多吃 cap 下
func _boom_hit(c: Vector3, r: float, info: Dictionary, cap_id := 0, cap := 0) -> Array:
	var out: Array = []
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - c
		if d.length() > r + Proj.body_r(e):
			continue
		var key := "%d_%d" % [cap_id, e.get_instance_id()]
		if cap_id != 0 and cap > 0 and int(_caps.get(key, 0)) >= cap:
			continue
		var one := info.duplicate()
		if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
			one["dir"] = (d.normalized() + Vector3.UP * 0.25).normalized() if d.length_squared() > 0.01 else Vector3.UP
		one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
		if _hit_one(e, one) >= 0:
			out.append(e)
			if cap_id != 0 and cap > 0:
				_caps[key] = int(_caps.get(key, 0)) + 1
	return out


## 场景破坏：离地不高才炸（空中的爆点在正下方补一个浅的）
func _wreck(c: Vector3, r: float, power: float) -> void:
	var fy := floor_y(c)
	if c.y - fy < r + 1.0:
		blast(Vector3(c.x, fy, c.z), r, power)


func _send_boom(c: Vector3, r: float, tier: int, aw: bool) -> void:
	HeroFx.send(player, FX_BOOM, c, Vector3.UP, r + 100.0 * float(tier) + (1000.0 if aw else 0.0))


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	ZpFx.eat_burst(player.center(), aw)
	var b := _body()
	if b != null:
		b.call("burst")
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)


## 传承登场演出里的自己的特效（def.cine_fx）
func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("burst")
	ZpFx.eat_burst(player.center(), _look_aw())


# ---------- E 朱砂弹 / 觉醒 E 连珠紫霄 ----------

func _toss() -> void:
	var t := _tgt(E_RANGE)
	var from := _hand()
	var to := Proj.aim_of(t) if t != null else player.center() + aim_dir() * E_FWD + Vector3.DOWN * 1.2
	var d := from.distance_to(to)
	var tt := clampf(0.2 + d / 30.0, 0.28, 0.85)
	var h := 0.6 + d * 0.1
	var b: Variant = _new_bomb(0, false, 0.46, "e")
	if b == null:
		return
	b.call("launch", from, to, tt, h)
	b.set("dmg", E_U)
	b.set("rad", E_R)
	b.set("fuse", E_FUSE)
	ZpFx.trail(weakref(b), false)
	ZpFx.pop(from, false, 0.7)
	HeroFx.send(player, FX_TOSS, from, to - from, tt)
	Sfx.play("inh_zhusha_pilidan_sig", -4.0)


func _toss_ae() -> void:
	var t := _tgt(E_RANGE)
	var from := _hand()
	var fwd := aim_dir(t)
	var side := fwd.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var base := Proj.aim_of(t) if t != null else player.center() + fwd * E_FWD
	_cast_n += 1
	for k in AE_N:
		var off := float(k - 1)
		var to := base + side * off * 2.6
		var d := from.distance_to(to)
		var tt := clampf(0.26 + d / 28.0, 0.3, 0.9) + 0.05 * absf(off)
		var b: Variant = _new_bomb(0, true, 0.44, "ae")
		if b == null:
			continue
		b.call("launch", from + side * off * 0.3, to, tt, 0.8 + d * 0.08 + 0.4 * absf(off), t, 4.5)
		b.set("dmg", AE_U)
		b.set("rad", E_R)
		b.set("fuse", AE_FUSE)
		b.set("cast_id", _cast_n)
		ZpFx.trail(weakref(b), true)
		HeroFx.send(player, FX_TOSS, from, to - from, tt + 1000.0)
	ZpFx.pop(from, true, 1.0)
	Sfx.play("whoosh_fist", -8.0, 1.3)
	Sfx.play("thunder", -18.0, 1.6)


## 觉醒 E 三颗飞着的时候拉着电弧（只本机画，不发）
func _tick_tether(dt: float) -> void:
	_tether_t -= dt
	if _tether_t > 0.0:
		return
	_tether_t = 0.1
	var fl: Array = []
	for b in _bombs:
		if is_instance_valid(b) and str(b.get("tag")) == "ae" and bool(b.call("flying")):
			fl.append(b)
	for k in range(1, fl.size()):
		Vfx.lightning((fl[k - 1] as Node3D).global_position, (fl[k] as Node3D).global_position, ZpFx.PAL_AW["zap"], 0.05, 0.12, 4)


# ---------- Z 霹雳掌 / 觉醒 Z 霹雳擒拿 ----------

func _palm(aw: bool) -> void:
	var t := _tgt(Z_R + 3.0)
	var fwd := aim_dir(t)
	var c := player.center() + fwd * 1.3
	if t != null:
		var tc := Proj.aim_of(t)
		c = player.center().lerp(tc, clampf(1.6 / maxf(player.center().distance_to(tc), 0.1), 0.0, 0.85))
	# 先点爆身边 / 他身上的弹（掌的爆炸算「别的招点爆」：每颗 +CHAIN_U）
	_ignite(c, Z_R + 0.6, true)
	var info := {"dmg": units(AZ_U if aw else Z_U), "kb": 16.0 if aw else 9.0, "stun": 0.7, "pstun": 0.5, "heavy": true,
		"launch": "" if aw else "up", "dir": (fwd + Vector3.UP * (0.25 if aw else 0.6)).normalized()}
	var hits := _boom_hit(c, Z_R, info)
	ZpFx.boom(c, Z_R, ZpFx.T_BIG, aw)
	_send_boom(c, Z_R, ZpFx.T_BIG, aw)
	_wreck(c, 1.6, 0.55)
	player.cam.add_trauma(0.3)
	player.cam.fov_punch(5.0)
	if not hits.is_empty():
		Combat.hitstop(0.05, 0.03)
		player.cam.impact(0.18)
	_st("palm_hit" if not hits.is_empty() else "palm_miss")
	if aw and not hits.is_empty():
		# 霹雳擒拿：在他身上种一颗大雷，AZ_FUSE 秒后炸响、雷链把人拽回来
		var host: Node3D = t if t != null and hits.has(t) else hits[0]
		var b: Variant = _new_bomb(2, true, 0.8, "big")
		if b != null:
			b.set("dmg", AZ_PULL_U)
			b.set("rad", 2.6)
			b.set("pull", true)
			b.call("stick_to", host, Proj.aim_of(host) - fwd * Proj.body_r(host))
			b.call("start_fuse", AZ_FUSE)
			HeroFx.send(player, FX_STICK, (b as Node3D).global_position, Vector3.UP, AZ_FUSE + 100.0 + 1000.0)
			_st("planted")


# ---------- Q 地雷阵 / 觉醒 Q 千雷阵 ----------

func _mines(aw: bool) -> void:
	var n := AQ_N if aw else Q_N
	var ring := AQ_RING if aw else Q_RING
	var fwd := aim_dir(_tgt(20.0))
	var a0 := atan2(fwd.z, fwd.x)
	var ff := Vector3(fwd.x, 0.0, fwd.z)
	# 圈心往前挪 1 米：身后那几颗离跟随镜头远一点（贴着镜头的大刺雷会糊半屏）
	var c := player.center() + (ff.normalized() if ff.length_squared() > 1e-4 else Vector3.ZERO) * 1.0
	_cast_n += 1
	for k in n:
		var a := a0 + TAU * float(k) / float(n)
		var to := c + Vector3(cos(a), randf_range(-0.15, 0.25), sin(a)) * ring
		var b: Variant = _new_bomb(1, aw, 0.5, "mine")
		if b == null:
			continue
		b.call("set_mine", c, to, Q_ARM, Q_LIFE, aw)
		b.set("dmg", Q_U)
		b.set("rad", Q_R)
		b.set("cast_id", _cast_n)
	HeroFx.send(player, FX_MINE, c, Vector3(ring, float(n), a0), Q_LIFE + (1000.0 if aw else 0.0))
	QiFx.wave(_gpos(c) if _near_floor(c, 4.0) else c, ring * 1.2, pal_col(aw), 0.4, false, 0.035)
	Sfx.play("block", -8.0, 1.7)
	Sfx.play("chip", -6.0, 1.4)
	_st("mines", n)


# ---------- R 霹雳冲天 ----------

func _leap_begin() -> void:
	var t := _tgt(R_RANGE)
	var from := player.global_position
	var to := from + aim_dir(t) * R_FWD
	to.y = from.y
	if t != null:
		to = t.global_position
	to.y = maxf(to.y, floor_y(to))
	var d := from.distance_to(to)
	# 起跳：脚下一炸（把贴身的人震开）
	var up := player.center()
	_ignite(up, R_UP_R + 0.4, true)
	_boom_hit(up, R_UP_R, {"dmg": units(R_UP_U), "kb": 10.0, "stun": 0.4, "pstun": 0.3, "heavy": false, "ranged": true, "launch": ""})
	ZpFx.boom(from + Vector3.UP * 0.3, 2.0, ZpFx.T_SMALL, false)
	_wreck(from, 1.2, 0.35)
	var ring := ZpFx.warn_ring(_gpos(to), R_R, R_FLY, false)
	_leap = {"from": from, "to": to, "t": 0.0, "T": R_FLY, "h": 3.0 + d * 0.18, "ring": ring, "last": from, "gen": _gen}
	HeroFx.send(player, FX_LEAP, from, to - from, R_FLY)
	player.cam.fov_punch(7.0)
	player.cam.add_trauma(0.25)
	Sfx.play("fist_boom", -6.0, 1.1)
	Sfx.play("whoosh_fist", -6.0, 0.8)
	_st("leap")
	_leap_trail()


## 飞的时候脚下一路火团 + 墨烟（龙焰节点跟着人）
func _leap_trail() -> void:
	var pw: WeakRef = weakref(player)
	var kw: WeakRef = weakref(self)
	var g := _gen
	var acc := [0.0]
	ZpFx.driver(false, func(nd: Node3D, dt: float, _t: float) -> bool:
		var k: Variant = kw.get_ref()
		var p: Variant = pw.get_ref()
		if k == null or p == null or not is_instance_valid(k) or not is_instance_valid(p) or int((k as Object).get("_gen")) != g \
				or not bool((k as Object).call("leaping")):
			return false
		acc[0] += dt
		var gap := 0.05 if Vfx.lite else 0.03
		while acc[0] >= gap:
			acc[0] -= gap
			var at := (p as Node3D).global_position + Vector3.UP * 0.4
			nd.call("puff", at, Vector3(randf_range(-1.0, 1.0), randf_range(-1.5, 0.5), randf_range(-1.0, 1.0)), randf_range(0.35, 0.5),
					0.35, 1.1, randf_range(0.6, 0.95), 1.2, 2.5, 1.0)
			if randf() < 0.35:
				nd.call("puff", at, Vector3(0.0, 1.0, 0.0), 0.8, 0.5, 1.4, 0.06, 1.0, 2.0, 1.8, 0.85)
		return true)


func _tick_leap(dt: float) -> void:
	if _leap.is_empty():
		return
	if int(_leap["gen"]) != _gen or player.dead:
		_leap_end(false)
		return
	var air := player.air
	if air.state != air.A.ATTACK or air.move_id != "zp36_r":
		_leap_land()
		return
	_leap["t"] = float(_leap["t"]) + dt
	var tt := float(_leap["T"])
	var u := clampf(float(_leap["t"]) / tt, 0.0, 1.0)
	var u2 := clampf((float(_leap["t"]) + dt) / tt, 0.0, 1.0)
	var from: Vector3 = _leap["from"]
	var to: Vector3 = _leap["to"]
	var h := float(_leap["h"])
	var p2 := from.lerp(to, u2) + Vector3.UP * h * 4.0 * u2 * (1.0 - u2)
	air.drive_vel = (p2 - player.global_position) / maxf(dt, 1e-3)
	# 前锋：每飞 5 米（手机 9 米）一圈立着的空间波动
	var gap := 9.0 if Vfx.lite else 5.0
	var last: Vector3 = _leap["last"]
	if player.global_position.distance_to(last) >= gap:
		var dv := player.global_position - last
		CgFx.ring_warp(player.center(), dv.normalized(), 1.6, pal_col(false), 0.35, 0.05)
		_leap["last"] = player.global_position
	if u >= 1.0:
		_leap_land()


func _leap_land() -> void:
	var c := player.global_position + Vector3.UP * 0.5
	_ignite(c, R_R + 0.5, true)
	var hits := _boom_hit(c, R_R, {"dmg": units(R_U), "kb": 16.0, "stun": 0.8, "pstun": 0.6, "heavy": true, "ranged": true, "launch": "up"})
	ZpFx.boom(c, R_R, ZpFx.T_BIG, false)
	_send_boom(c, R_R, ZpFx.T_BIG, false)
	_wreck(c, 2.6, 0.9)
	player.cam.slam(0.5)
	player.cam.impact(0.25)
	if not hits.is_empty():
		Combat.hitstop(0.07, 0.03)
	_st("leap_hit" if not hits.is_empty() else "leap_miss")
	_leap_end(true)


func _leap_end(_landed: bool) -> void:
	if _leap.is_empty():
		return
	var ring: Variant = _leap.get("ring")
	if ring != null and is_instance_valid(ring):
		(ring as Node).queue_free()
	_leap = {}
	if player != null and is_instance_valid(player):
		player.velocity = Vector3.ZERO


# ---------- 觉醒 R 霹雳朱砂劫（终结）----------

func _jie_begin() -> void:
	var c := player.center()
	# 巨雷托在头顶偏前（正上方会糊住身后镜头的上半屏）：1.6 → 2.6 米
	var top0 := _jie_top(0.0)
	var big: Variant = ZpPellet.make(2, true, 1.6, false)
	if big != null:
		(big as Node3D).global_position = top0
		big.call("hover", top0)
		big.call("start_fuse", AR_CHARGE)
		var tw := (big as Node3D).create_tween()
		tw.tween_property(big, "size", 2.6, AR_CHARGE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var g := _gpos(c) if _near_floor(c, 6.0) else c - Vector3.UP * 1.0
	var ring := ZpFx.warn_ring(g, AR_R, AR_CHARGE, true)
	_jie = {"t": 0.0, "big": big, "ring": ring, "gen": _gen, "zap": 0.0}
	var b := _body()
	if b != null:
		b.call("gather", top0)
	QiFx.wave(g, AR_R, pal_col(true), AR_CHARGE * 0.9, true, 0.05)
	HeroFx.send(player, FX_CHARGE, c, Vector3.UP, AR_CHARGE)
	Sfx.play("elem_fire_cast", -3.0, 0.91)
	Sfx.fin("zhusha_pilidan", AR_CHARGE)
	player.cam.add_trauma(0.15)
	_st("jie")


func _tick_jie(dt: float) -> void:
	if _jie.is_empty():
		return
	if int(_jie["gen"]) != _gen or player.dead:
		_jie_end()
		return
	_jie["t"] = float(_jie["t"]) + dt
	var c := player.center()
	var big: Variant = _jie["big"]
	var top := _jie_top(clampf(float(_jie["t"]) / AR_CHARGE, 0.0, 1.0))
	if big != null and is_instance_valid(big):
		big.call("hover", top)
	var b := _body()
	if b != null:
		b.call("gather", top)
	# 电弧在巨雷上爬、往地上劈
	_jie["zap"] = float(_jie["zap"]) - dt
	if float(_jie["zap"]) <= 0.0:
		_jie["zap"] = 0.09
		var s := 1.5 + 0.6 * float(_jie["t"])
		var a := randf() * TAU
		Vfx.lightning(top + Vector3(cos(a), randf_range(-0.6, 0.6), sin(a)) * s, top + Vector3(cos(a + 1.4), randf_range(-0.6, 0.6), sin(a + 1.4)) * s,
				ZpFx.PAL_AW["zap"], 0.07, 0.14, 4)
		if randf() < 0.4:
			var a2 := randf() * TAU
			Vfx.lightning(top, c + Vector3(cos(a2), -1.4, sin(a2)) * randf_range(3.0, AR_R * 0.8), ZpFx.PAL_AW["zap"], 0.06, 0.16, 6)
		player.cam.add_trauma(0.05)
	if float(_jie["t"]) >= AR_CHARGE:
		_jie_blast()


## 巨雷在哪：头顶偏前（u = 蓄力进度，越蓄越高一点）
func _jie_top(u: float) -> Vector3:
	return player.center() + Vector3.UP * (2.2 + 0.5 * u) + ZpFx.facing_of(player) * 0.9


func _jie_blast() -> void:
	var c := player.center() + Vector3.UP * 0.5
	_ignite(c, AR_R + 0.5, true)
	var hits := _boom_hit(c, AR_R, {"dmg": units(AR_U), "kb": 24.0, "stun": 1.1, "pstun": 0.9, "heavy": true, "brk": true, "ranged": true, "launch": "up"})
	ZpFx.boom(c, AR_R, ZpFx.T_JIE, true)
	_send_boom(c, AR_R, ZpFx.T_JIE, true)
	_wreck(c, 5.0, 1.6)
	ZpFx.manga(c)
	player.cam.slam(0.9)
	player.cam.impact(0.4)
	player.cam.add_trauma(0.7)
	Combat.hitstop(0.12, 0.05)
	_st("jie_hit" if not hits.is_empty() else "jie_miss")
	_jie_end()
	finish_all()


func _jie_end() -> void:
	if _jie.is_empty():
		return
	var big: Variant = _jie.get("big")
	if big != null and is_instance_valid(big):
		big.call("pop_out")
	var ring: Variant = _jie.get("ring")
	if ring != null and is_instance_valid(ring):
		(ring as Node).queue_free()
	_jie = {}
	var b := _body()
	if b != null:
		b.call("gather", Vector3.INF)
		b.call("burst")


# ---------- 引信 / 连爆 ----------

static func _is_pellet(b: Variant) -> bool:
	var t := str(b.get("tag"))
	return t == "e" or t == "ae"


## c 周围 r 米内还没炸的弹 / 雷都点着（排进连爆队列，一颗接一颗）。bonus = 这一下是「别的招」点的（朱砂弹 +CHAIN_U）
func _ignite(c: Vector3, r: float, bonus: bool, src: Vector3 = Vector3.INF) -> void:
	var k := 0
	var from := c if src == Vector3.INF else src
	for b in _bombs:
		if not is_instance_valid(b) or bool(b.get("lit")) or int(b.get("state")) == ZpPellet.S.DEAD:
			continue
		if (b as Node3D).global_position.distance_to(c) > r:
			continue
		b.set("lit", true)
		k += 1
		_q.append([CHAIN_STEP * float(k), b, bonus and _is_pellet(b), from])


func _tick_queue(dt: float) -> void:
	if _q.is_empty():
		return
	var due: Array = []
	for e: Array in _q:
		e[0] = float(e[0]) - dt
		if float(e[0]) <= 0.0:
			due.append(e)
	for e: Array in due:
		_q.erase(e)
		var b: Variant = e[1]
		if not is_instance_valid(b):
			continue
		var at := (b as Node3D).global_position
		var src: Vector3 = e[3]
		if src.distance_to(at) > 0.6:
			ZpFx.zap(src, at, bool(b.get("aw")), 0.08)
			HeroFx.send(player, FX_ZAP, src, at - src, 1000.0 if bool(b.get("aw")) else 0.0)
		_st("chain")
		_explode(b, bool(e[2]))


## 一颗弹 / 雷炸了：判定 + 画面 + 浅坑，再把它半径里别的弹 / 雷连着点着
func _explode(b: Variant, bonus: bool) -> void:
	if not is_instance_valid(b) or int(b.get("state")) == ZpPellet.S.DEAD:
		return
	b.set("lit", true)
	var pos := (b as Node3D).global_position
	var aw := bool(b.get("aw"))
	var tag := str(b.get("tag"))
	var rad := float(b.get("rad"))
	var u := float(b.get("dmg")) + (CHAIN_U if bonus else 0.0)
	var info := {"dmg": units(u), "kb": 5.0, "stun": 0.35, "pstun": 0.3, "heavy": false, "ranged": true, "launch": ""}
	if tag == "mine":
		info["kb"] = 7.0
		info["stun"] = 0.5
		info["launch"] = "up"
	var cap_id := 0
	var cap := 0
	if tag == "mine" and aw:
		cap_id = int(b.get("cast_id"))
		cap = AQ_CAP
	if bool(b.get("pull")):
		# 霹雳擒拿的大雷：一道雷链把人拽回身前
		var h: Variant = b.call("host")
		var to_me := player.center() - pos
		info["dir"] = (to_me.normalized() + Vector3.UP * 0.15).normalized() if to_me.length_squared() > 0.01 else Vector3.UP
		info["kb"] = clampf(to_me.length() * 2.2, 8.0, 20.0)
		info["stun"] = 0.8
		info["heavy"] = true
		ZpFx.zap(pos, player.center(), true, 0.14)
		HeroFx.send(player, FX_ZAP, pos, player.center() - pos, 1000.0)
		if h != null:
			_st("pull")
	var hits := _boom_hit(pos, rad, info, cap_id, cap)
	var tier := ZpFx.T_BIG if int(b.get("kind")) == 2 else ZpFx.T_SMALL
	ZpFx.boom(pos, rad, tier, aw)
	_send_boom(pos, rad, tier, aw)
	_wreck(pos, rad * 0.5, 0.3 if tier == ZpFx.T_SMALL else 0.55)
	if not hits.is_empty():
		var near := player.center().distance_to(pos) < 14.0
		if near:
			player.cam.add_trauma(0.12 if tier == ZpFx.T_SMALL else 0.25)
	_st("boom")
	if bonus:
		_st("bonus")
	_st("boom_" + tag)
	if not hits.is_empty():
		_st("hit_" + tag)
	_bombs.erase(b)
	b.call("pop_out")
	# 连下去：觉醒 E 的雷珠电弧够得更远；同一批的千雷阵整圈连环
	var zr := AE_ZAP_R if tag == "ae" else rad
	_ignite(pos, zr + 0.3, not _is_pellet(b), pos)
	if tag == "mine" and aw:
		_chain_ring(b, pos)


## 千雷阵：一颗炸了，同一批的其余雷按离它的远近一颗接一颗炸（每跳 AQ_STEP 秒，电弧从上一颗连到下一颗）
func _chain_ring(b: Variant, pos: Vector3) -> void:
	var cid := int(b.get("cast_id"))
	var rest: Array = []
	for o in _bombs:
		if is_instance_valid(o) and o != b and not bool(o.get("lit")) and str(o.get("tag")) == "mine" and int(o.get("cast_id")) == cid:
			rest.append(o)
	rest.sort_custom(func(x: Variant, y: Variant) -> bool:
		return (x as Node3D).global_position.distance_to(pos) < (y as Node3D).global_position.distance_to(pos))
	var prev := pos
	for k in rest.size():
		var o: Variant = rest[k]
		o.set("lit", true)
		_q.append([AQ_STEP * float(k + 1), o, false, prev])
		prev = (o as Node3D).global_position


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	_tick_ammo(dt)
	_tick_bombs(dt)
	_tick_queue(dt)
	_tick_leap(dt)
	_tick_jie(dt)
	_tick_tether(dt)


func _tick_ammo(dt: float) -> void:
	_gap = maxf(_gap - dt, 0.0)
	if _ammo < E_N:
		_regen -= dt
		if _regen <= 0.0:
			_ammo += 1
			_regen = E_REGEN if _ammo < E_N else 0.0
			var b := _body()
			if b != null:
				b.call("set_ammo", _ammo)
	_sync_e_cd()


func _tick_bombs(dt: float) -> void:
	if _bombs.is_empty():
		return
	var tg := Proj.targets(player.get_tree())
	for b in _bombs.duplicate():
		if not is_instance_valid(b):
			_bombs.erase(b)
			continue
		if bool(b.get("lit")):
			continue
		var st := int(b.get("state"))
		var bp := (b as Node3D).global_position
		var aw := bool(b.get("aw"))
		match st:
			ZpPellet.S.FLY:
				var hit_e: Node3D = null
				for e in tg:
					if Proj.alive(e) and bp.distance_to(Proj.aim_of(e)) <= 0.55 + Proj.body_r(e):
						hit_e = e
						break
				if hit_e != null:
					b.call("stick_to", hit_e, bp)
					b.call("start_fuse", float(b.get("fuse")))
					b.set("_vh", 0.0)
					HeroFx.send(player, FX_STICK, (b as Node3D).global_position, Vector3.UP, float(b.get("fuse")) + (1000.0 if aw else 0.0))
					Sfx.play("punch", -12.0, 1.6)
					_st("stuck")
				elif bool(b.get("landed")):
					b.call("hover", bp)
					b.call("start_fuse", float(b.get("fuse")))
					HeroFx.send(player, FX_STICK, bp, Vector3.UP, float(b.get("fuse")) + (1000.0 if aw else 0.0))
					_st("landed")
			ZpPellet.S.STUCK:
				var h: Variant = b.call("host")
				if h != null:
					var c := Proj.aim_of(h as Node3D)
					var last: Vector3 = b.get("host_last")
					var v := c.distance_to(last) / maxf(dt, 1e-3)
					var vh := lerpf(float(b.get("_vh")), v, 1.0 - exp(-dt / 0.04))
					b.set("_vh", vh)
					if vh >= SHAKE_V or c.distance_to(last) >= 4.0:
						# 闪现 / 被打飞：弹被甩掉，悬在原地照炸
						b.call("hover", last + (b.get("host_off") as Vector3))
						ZpFx.pop((b as Node3D).global_position, aw, 1.0)
						_st("shaken")
					else:
						b.set("host_last", c)
			ZpPellet.S.MINE:
				var trig := float(b.get("trig"))
				if trig >= 0.0:
					if trig <= 0.0:
						_explode(b, false)
					continue
				if float(b.get("age")) > float(b.get("life")):
					_bombs.erase(b)
					b.call("fizzle")
					continue
				if bool(b.call("armed")):
					var near_e: Node3D = null
					var best := INF
					for e in tg:
						if not Proj.alive(e):
							continue
						var dd := bp.distance_to(Proj.aim_of(e)) - Proj.body_r(e)
						if dd < best:
							best = dd
							near_e = e
					if near_e != null and best <= Q_TRIG:
						b.call("trigger", Q_CLICK)
						Sfx.play("block", -10.0, 2.1)
						_st("mine_trig")
					elif near_e != null and bool(b.get("seek")) and best <= AQ_SEEK:
						var mt: Vector3 = b.get("mine_to")
						b.set("mine_to", mt.move_toward(Proj.aim_of(near_e), AQ_SPD * dt))
		if is_instance_valid(b) and not bool(b.get("lit")) and bool(b.get("fuse_on")) and float(b.call("fuse_left")) <= 0.0:
			_explode(b, false)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_all(false)
	_ammo = E_N
	_regen = 0.0
	_gap = 0.0
	_caps.clear()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_clear_all(true)
	_leap_end(false)
	_jie_end()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


## 场上本机的弹 / 雷全部收掉（fizzle = 冒一小团烟散掉；否则直接删）
func _clear_all(fizzle: bool) -> void:
	for b in _bombs:
		if is_instance_valid(b):
			if fizzle:
				b.call("fizzle")
			else:
				b.call("pop_out")
	_bombs.clear()
	_q.clear()


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 ZpFx 函数）----------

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
	if not ZpFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			ZpFx.eat_burst(pos, aw)
		FX_END:
			ZpFx.pop(pos, false, 1.2)
		FX_TOSS:
			var b: Variant = ZpPellet.make(0, aw, 0.46, true)
			if b != null:
				b.call("launch", pos, pos + dir, maxf(v, 0.1), 0.6 + dir.length() * 0.1)
				ZpFx.trail(weakref(b), aw)
		FX_BOOM:
			var tier := int(v / 100.0)
			var r := fmod(v, 100.0)
			ZpPellet.clear_remote(pos, r)
			ZpFx.boom(pos, r, tier, aw)
		FX_STICK:
			# roll = 引信秒 + 100 × 大雷（霹雳擒拿种的）+ 1000 × 觉醒
			var big2 := v >= 100.0
			v = fmod(v, 100.0)
			var b2: Variant = ZpPellet.make(2 if big2 else 0, aw, 0.8 if big2 else 0.4, true)
			if b2 != null:
				var host := _near_body(pos, 1.6)
				if host != null:
					b2.call("stick_to", host, pos)
				else:
					b2.call("hover", pos)
				b2.call("start_fuse", maxf(v, 0.1))
		FX_MINE:
			var n := clampi(int(dir.y), 1, 12)
			for k in n:
				var a := dir.z + TAU * float(k) / float(n)
				var b3: Variant = ZpPellet.make(1, aw, 0.5, true)
				if b3 != null:
					b3.call("set_mine", pos, pos + Vector3(cos(a), 0.0, sin(a)) * dir.x, Q_ARM, maxf(v, 0.5), false)
		FX_LEAP:
			ZpFx.warn_ring(Vector3(pos.x + dir.x, ZpFx.floor_at(pos.x + dir.x, pos.z + dir.z), pos.z + dir.z), R_R, maxf(v, 0.1), false)
			ZpFx.boom(pos + Vector3.UP * 0.3, 2.0, ZpFx.T_SMALL, false)
		FX_CHARGE:
			var big: Variant = ZpPellet.make(2, true, 2.4, true)
			if big != null:
				big.call("hover", pos + Vector3.UP * 2.6)
				big.call("start_fuse", maxf(v, 0.1))
				(big as Node3D).create_tween().tween_property(big, "size", 3.6, maxf(v, 0.1))
			var fy := ZpFx.floor_at(pos.x, pos.z)
			ZpFx.warn_ring(Vector3(pos.x, fy if pos.y - fy < 6.0 else pos.y - 1.0, pos.z), AR_R, maxf(v, 0.1), true)
		FX_ZAP:
			ZpFx.zap(pos, pos + dir, aw, 0.1)


## 预热：雷珠 / 地雷材质（两套配色）、圈 / 火星（zp_ring.gdshader 平躺 + 朝镜头）。火团 / 焦痕 / 波动着色器在化龙 / 苍鸿的预热里编过
static func warm_nodes() -> Array:
	return ZpFx.warm_nodes()
