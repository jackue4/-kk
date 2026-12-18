extends Node3D
## 大招「万剑归葬」：全城的剑升空，合成一柄贯穿云层的巨剑，斜着钉进大道；主角踩着剑身（或贴着剑身飞）冲到护手，和它对斩。
##   GATHER  剑升空、汇成巨剑（镜头抬头看）
##   PLUNGE  钉下来：落点一圈红的先亮，躲开
##   CLIMB   倒计时 CLIMB 秒：它站在护手上一道道往下劈；离剑身太远会被天上的剑雨追着打
##   READY   冲到护手前：它举剑等着 —— 打中它一下 = 对斩
##   CLASH   对斩的演出 → 巨剑从柄裂到尖，碎掉，它掉下来，长破绽
## 时间到没冲到 → 巨剑炸开：重伤（不会直接打死）。挂在 sg_boss 下，boss 的 _tick_ult 每帧调 tick。故意不写 class_name。

const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const SgFx := preload("res://scripts/sword_god/sg_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")
const ComicSfx := preload("res://scripts/comic_sfx.gd")
const SH_GIANT := preload("res://shaders/sword_god/sg_giant.gdshader")

enum U { OFF, GATHER, PLUNGE, CLIMB, READY, CLASH }

const L := 190.0                   # 巨剑总长
const SLOPE := 24.0                # 度
const WIDE := 1.25                 # 剑身宽的额外倍数
const HILT := 0.655                # 护手前沿在全长的哪
const T_PLUNGE := 4.5
const T_HIT := 4.95
const CLIMB := 22.0
const SAFE := 13.0                 # 离剑身这么近不挨剑雨

var b: Node3D = null               # sg_boss
var st := U.OFF
var t := 0.0
var tip := Vector3.ZERO
var up_dir := Vector3.UP           # 从剑尖往剑柄
var nrm := Vector3.UP              # 剑面朝上的法线
var side := Vector3.RIGHT
var giant: MeshInstance3D = null
var gmat: ShaderMaterial = null
var body: StaticBody3D = null
var waves := 0
var won := false
var hang := Vector3.ZERO            # 成形时悬在哪（剑尖；整柄竖着，剑柄在云里）
var _k := 0.0                      # 0 = 悬着，1 = 钉下来了
var _wave_t := 0.0
var _rain_t := 0.0
var _crack := 0.0
var _ready_t := 0.0
var _puff := 0.0


func _boss(m: String, a: Array = []) -> Variant:
	return b.callv(m, a)


func begin() -> void:
	var dirv: Vector3 = b.get("dirv")
	var home: Vector3 = b.get("home")
	st = U.GATHER
	t = 0.0
	won = false
	waves = 0
	_k = 0.0
	hang = home + dirv * 150.0
	hang.y = float(_boss("_gy", [hang.x, hang.z])) + 92.0
	_crack = 0.0
	tip = home + dirv * 15.0
	tip.y = float(_boss("_gy", [tip.x, tip.z])) - 5.0
	up_dir = (dirv * cos(deg_to_rad(SLOPE)) + Vector3.UP * sin(deg_to_rad(SLOPE))).normalized()
	side = up_dir.cross(Vector3.UP).normalized()
	nrm = side.cross(up_dir).normalized()
	if giant == null:
		giant = MeshInstance3D.new()
		giant.mesh = Rig.mesh_of("giant")
		gmat = ShaderMaterial.new()
		gmat.shader = SH_GIANT
		gmat.set_shader_parameter("nz_b", Nv.NZ_B)
		gmat.set_shader_parameter("len", L)
		gmat.set_shader_parameter("shade_dir", b.get("sun"))
		giant.material_override = gmat
		giant.top_level = true
		giant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(giant)
	giant.visible = true
	gmat.set_shader_parameter("form", 0.0)
	gmat.set_shader_parameter("crackk", 0.0)
	gmat.set_shader_parameter("heat", 1.0)
	_pose()
	# 它升到将来护手的位置去
	if str(b.get("sword")) != "burial":
		var id: String = b.get("sword")
		if id != "none":
			b.call("drop_hand")
			b.call("_send", id, b.call("aim_point"), home, 0.7, 4.0)
		var bl: Node3D = (b.get("blades") as Dictionary)["burial"]
		(b.get("slot_of") as Dictionary).erase("burial")
		bl.call("chase", bl.global_position if bl.visible else (b.call("aim_point") as Vector3) + Vector3.UP * 30.0, func() -> Vector3: return (b.get("rig") as Node3D).call("hand_pos"), 80.0, func() -> void: b.call("take", "burial"))
	(b.get("rig") as Node3D).call("play", "raise", 1.0, 0.3)
	var top := home + dirv * 30.0 + Vector3.UP * 34.0
	b.call("_go", func() -> Vector3: return top, 1.6, 1.6, 2.0)
	var f: Node3D = b.get("field")
	if f != null:
		f.call("lift", hang, Vector3.UP, L)
	Sfx.play("sword_sea_call", 4.0, 0.7)
	Sfx.play("slam", 0.0, 0.7)
	var d: Node = b.get("director")
	if d != null and d.has_method("ult_shot"):
		d.call("ult_shot", self)


## 钉好以后，剑轴上离剑尖 s 米的点
func _at(s: float) -> Vector3:
	return tip + up_dir * s


func _dir_now() -> Vector3:
	return Vector3.UP.slerp(up_dir, clampf(_k, 0.0, 1.0)) if _k < 1.0 else up_dir


## 现在这一刻（悬着 / 正往下钉），剑轴上离剑尖 s 米的点
func cur(s: float) -> Vector3:
	return hang.lerp(tip, _k) + _dir_now() * s


func _pose() -> void:
	var y := _dir_now()
	var bs := Basis(side, y, side.cross(y))
	giant.global_transform = Transform3D(bs.scaled_local(Vector3(L * WIDE, L, L)), cur(0.0))


func hilt_foot() -> Vector3:
	return _at(L * HILT) + nrm * L * 0.0185


func tick(dt: float) -> void:
	t += dt
	var rig: Node3D = b.get("rig")
	match st:
		U.GATHER:
			gmat.set_shader_parameter("form", clampf((t - 1.2) / 2.0, 0.0, 1.0))
			if t > 3.2 and _once("whole"):           # 成形那一下：剑柄到剑尖一道光，天上荡开一圈
				Nv.flare(cur(L * 0.80), 46.0, 0.55, {"power": 0.5, "pal": Nv.PAL_CRIMSON, "spike_n": 4.0, "streak": 1.0})
				Nv.ring(cur(L * 0.70), 6.0, 90.0, 0.9)
				Sfx.play("sword_gate_cut", 4.0, 0.5)
			if t > 1.0 and t < 3.4:
				(b as Node).call("_cam", b.global_position, 0.10)
			if t >= T_PLUNGE - 0.65 and _once("warn"):
				b.call("_live", b.call("_zone", _gnd(tip + (b.get("dirv") as Vector3) * 10.0), 15.0, 1.1))
				Sfx.play("fj_warn", 3.0, 0.6)
			if t >= T_PLUNGE:
				st = U.PLUNGE
				rig.call("play", "o_fin", 0.6, 0.15)
				Sfx.play("boss_td_dive", 3.0, 0.8)
		U.PLUNGE:
			var u := clampf((t - T_PLUNGE) / (T_HIT - T_PLUNGE), 0.0, 1.0)
			_k = u * u
			_pose()
			if u >= 1.0:
				_landed()
		U.CLIMB, U.READY:
			var left := float(b.get("ult_left")) - dt
			b.set("ult_left", maxf(left, 0.0))
			if left <= 0.0 and not bool(b.get("puppet")):
				b.call("_ult_end", false)
				return
			_climb(dt)
		U.CLASH:
			_crack = minf(_crack + dt / 1.5, 1.0)
			gmat.set_shader_parameter("crackk", _crack)
			# 演出里两个人隔开一剑站着：主角还按着前冲的话会钻进它身子里
			var pl: Player = b.get("player")
			if pl != null and not pl.dead:
				var want := hilt_foot() - up_dir * 6.4 + nrm * 1.2
				if (pl.global_position - hilt_foot()).dot(-up_dir) < 5.6:
					pl.global_position = want
					pl.velocity = Vector3.ZERO
	# 它站在护手上
	if st == U.CLIMB or st == U.READY:
		b.global_position = hilt_foot()
		b.call("_face_player", false)
		b.set("_turn", 6.0)


var _done := {}


func _once(k: String) -> bool:
	var kk := "%s_%d" % [k, int(b.get("_n"))]
	if _done.has(kk):
		return false
	_done[kk] = true
	return true


func _gnd(p: Vector3) -> Vector3:
	return Vector3(p.x, float(_boss("_gy", [p.x, p.z])) + 0.1, p.z)


func _landed() -> void:
	st = U.CLIMB
	_k = 1.0
	_pose()
	_wave_t = 1.1
	create_tween().tween_property(gmat, "shader_parameter/heat", 0.0, 1.6)
	_rain_t = 1.0
	b.set("ult_left", CLIMB)
	var dirv: Vector3 = b.get("dirv")
	var p := _gnd(tip + dirv * 9.0)
	Nv.explosion(p, 11.0, true, {"flash": 0.6})
	Nv.wave(p, 4.0, 34.0, 4.0, 1.2)
	b.call("_shock", p, 4.0, 34.0, b.call("_tag", "ultw"), 3.0, 12.0, 1.0)
	b.call("_ring_hit", b.call("_tag", "ultp"), p, 13.0, 14.0, b.call("_i", 20.0, true, 26.0, "fwd", true))
	SgFx.rip(p, -dirv, 60.0, 6.0, 8.0, 0.5)
	var wk: Node = b.get("wreck")
	for i in 5:
		wk.call("hit", p + Vector3(randf_range(-14, 14), 4.0, randf_range(-14, 14)), 7.0, 4.0, Vector3.UP, false, false, true)
	Sfx.play("boss_cg_ult_boom", 4.0, 0.9)
	Sfx.play("sword_sea_stick", 6.0, 0.5)
	Sfx.play("slam", 4.0, 0.6)
	var pl: Node = b.get("player")
	if pl != null:
		var cam: Variant = pl.get("cam")
		if cam is Node:
			(cam as Node).call("add_trauma", 1.0)
			(cam as Node).set("pitch", -0.28)          # 略俯：看得见脚下的剑面和尽头的它
	# 踩得住的剑面。从离地一米多的地方开始（再低会和街面的地板打架）
	body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	var s0 := _ramp_s0()
	var s1 := L * 0.70
	bx.size = Vector3(L * 0.092 * WIDE, s1 - s0, 1.0)
	cs.shape = bx
	body.add_child(cs)
	body.top_level = true
	add_child(body)
	body.global_transform = Transform3D(Basis(side, up_dir, side.cross(up_dir)), _at((s0 + s1) * 0.5) + nrm * (L * 0.017 - 0.5))
	var rig: Node3D = b.get("rig")
	rig.call("stop", 0.2)
	rig.call("set_stance", "idle_burial")
	b.global_position = hilt_foot()


## 能踩的剑面从这里开始（离街面 1.35 米处）
func _ramp_s0() -> float:
	return (5.0 + 1.35 - L * 0.017 * cos(deg_to_rad(SLOPE))) / sin(deg_to_rad(SLOPE))


## 踩着剑身 / 贴着剑身往上冲：走到剑尖自动蹬上去，上去以后一路被剑势推着走
func _carry(pl: Player, s: float, off: Vector3, dt: float) -> void:
	if pl.dead or pl.is_dashing():
		return
	var lat := off.dot(side)
	var h := off.dot(nrm) - L * 0.017            # 身子中心离剑面多高
	var go := pl.velocity.dot(up_dir)
	if absf(lat) > L * 0.046 * WIDE + 1.0 or go < 3.0:
		return
	var s0 := _ramp_s0()
	if pl.st == Player.St.GROUND and s > s0 - 6.0 and s < s0 + 3.0 and h < 0.7 and pl.velocity.y < 2.0:
		pl.velocity.y = 9.5
		Nv.ring(pl.global_position, 0.4, 3.5, 0.35)
		Sfx.play("whoosh_fist", -4.0, 1.2)
	elif s > s0 and s < L * HILT - 9.0 and h > 0.2 and h < 7.0:
		pl.global_position += up_dir * 6.5 * dt
		_puff += dt
		if _puff > 0.07:
			_puff = 0.0
			Nv.sparks(pl.global_position + Vector3.UP * 0.1, 3, 9.0, 0.2, -up_dir, 0.5, 0.35, -6.0, Color(1.0, 0.5, 0.45))


func _climb(dt: float) -> void:
	var pl: Player = b.get("player")
	if pl == null:
		return
	var rig: Node3D = b.get("rig")
	var pc := pl.center()
	var rel := pc - tip
	var s := rel.dot(up_dir)
	var off := rel - up_dir * s
	_carry(pl, s, off, dt)
	# 剑雨：离剑身远了就追着扎
	_rain_t -= dt
	if _rain_t <= 0.0 and s > 8.0 and off.length() > SAFE and not pl.dead:
		_rain_t = 0.55
		_drop(pl.global_position + pl.velocity * 0.35)
	var dist: float = pc.distance_to(b.call("aim_point"))
	if st == U.CLIMB:
		_wave_t -= dt
		if _wave_t <= 0.0 and dist > 14.0:
			_wave_t = 1.75
			_send_wave()
		if dist < 9.5:
			st = U.READY
			_ready_t = 0.9
			rig.call("play", "o_hold", 1.0, 0.18)
			b.call("_tele", true, 1.6)
			Nv.gather(b.call("aim_point"), 8.0, 1.0, Color(1.0, 0.5, 0.5), true)
	else:
		_ready_t -= dt
		if dist > 18.0:
			st = U.CLIMB
			_wave_t = 0.6
			rig.call("stop", 0.2)
		elif _ready_t <= 0.0:
			# 磨蹭：劈一刀再举起来
			_ready_t = 2.1
			rig.call("play", "o_fin", 1.0, 0.05)
			b.call("_at", 0.10, func() -> void:
				b.call("_swing", b.call("_tag", "rd"), 6.5, 120.0, 3.4, b.call("_i", 14.0, true, 26.0, "fwd", true))
				b.call("_arc", -90.0, 6.0, 190.0)
				b.call("_snd", "sword_gate_cut", 1.0, 1.0))
			b.call("_at", 0.75, func() -> void:
				if st == U.READY:
					rig.call("play", "o_hold", 1.0, 0.25)
					b.call("_tele", true, 1.4))


## 它从护手上往下劈一道：平的（跳过去 / 抬一下）、竖的（让开）轮着来；后面的成对
func _send_wave() -> void:
	waves += 1
	var rig: Node3D = b.get("rig")
	var kind := waves % 3
	var lead := 0.5
	rig.call("play", "mn_r" if kind == 1 else "mn_o", (0.42 if kind == 1 else 0.36) / lead, 0.1)
	b.call("_tele", false, 1.4)
	b.call("_at", lead, func() -> void:
		if st != U.CLIMB:
			return
		var a := hilt_foot() - up_dir * 3.0
		var d := -up_dir
		b.call("_snd", "sword_gate_cut", -1.0, 1.1)
		var info: Dictionary = b.call("_i", 10.0, true, 20.0, "fwd")
		if kind == 1:
			b.call("_crescent", a + nrm * 1.0, d, 0.0, 8.0, 44.0, 3.0, info)
		elif kind == 2:
			for x: float in [-4.6, 4.6]:
				b.call("_crescent", a + nrm * 3.2 + side * x, d, -90.0, 3.6, 44.0, 3.0, info)
		else:
			b.call("_crescent", a + nrm * 3.2, d, -90.0, 4.4, 48.0, 2.8, info)
			b.call("_crescent", a + nrm * 1.0 + up_dir * 9.0, d, 0.0, 8.0, 48.0, 3.0, info))


## 剑雨里的一柄：先一线光，再落
func _drop(p: Vector3) -> void:
	var a := p + Vector3(randf_range(-6, 6), 46.0, randf_range(-6, 6))
	var e := p + Vector3.UP * 0.9
	var d := (e - a).normalized()
	b.call("_live", Nv.line(a, e + d * 14.0, 0.45, 0.16, 0.08, Nv.PAL_CRIMSON))
	b.call("_at", 0.45, func() -> void:
		SgFx.bolt(a, e + d * 14.0, 0.3, 0.22, Color(1.0, 0.2, 0.25), 0.0, 3)
		b.call("_line_hit", b.call("_tag", "rain"), a, e + d * 14.0, 1.1, b.call("_i", 7.0, false, 8.0), 0.08)
		b.call("_snd", "sword_sea_fire", -4.0, 1.2))


## 大招里打到它：只有冲到护手前那一下算数
func boss_hit(_info: Dictionary, from: Node) -> int:
	if st != U.READY and not (st == U.CLIMB and b.global_position.distance_to((b.get("player") as Node3D).global_position) < 11.0):
		b.call("_guard_fx", from)
		return 1
	if not bool(b.get("puppet")):
		b.get("net_event").emit("ue", [])
		_clash()
	return 0


func _clash() -> void:
	if st == U.CLASH or st == U.OFF:
		return
	st = U.CLASH
	won = true
	_crack = 0.0
	b.set("ult_left", -1.0)
	b.call("_cancel")
	var rig: Node3D = b.get("rig")
	var pl: Player = b.get("player")
	# 切侧面镜头的同一帧把两个人拉开一剑的距离：它块头大，贴着打会把主角整个挡住
	if (pl.global_position - hilt_foot()).dot(-up_dir) < 6.4:
		pl.global_position = hilt_foot() - up_dir * 6.4 + nrm * 1.2
	var c: Vector3 = ((b.call("aim_point") as Vector3) + pl.center()) * 0.5
	rig.call("play", "o_fin", 1.6, 0.03)
	Combat.hitstop(0.30, 0.0)
	Combat.slowmo(0.16, 0.65, 0.5)
	var f := ((b.call("aim_point") as Vector3) - pl.center()).normalized()
	Nv.slash(c, SgFx.plane(f, -52.0), 9.0, 2.9, 0.05, 0.55, 0.18)
	Nv.slash(c, SgFx.plane(f, 52.0) * Basis(Vector3(0, 0, 1), PI), 9.0, 2.9, 0.05, 0.55, 0.18)
	Nv.flare(c, 5.5, 0.4, {"power": 0.34, "pal": b.call("pal"), "spike_n": 4.0, "streak": 1.0, "ring": 0.0})
	Nv.sparks(c, 40, 30.0, 0.4, Vector3.UP, 1.6, 0.9, -14.0, Color(1.0, 0.85, 0.7))
	ComicSfx.pop(c + Vector3.UP * 5.0, "CLASH!!", {"size": 1.6, "tilt": -0.1})
	Sfx.play("sword_gate_cut", 5.0, 0.75)
	Sfx.play("clash", 5.0, 0.6)
	Sfx.play("shatter", 2.0, 0.6)
	pl.velocity = -f * 8.0 + Vector3.UP * 4.0
	var d: Node = b.get("director")
	if d != null and d.has_method("clash_shot"):
		d.call("clash_shot", c, side)
	for i in 9:
		b.call("_at", 0.35 + 0.13 * float(i), func() -> void:
			var s := L * (0.92 - 0.10 * float(i))
			var p := _at(s) + nrm * 2.0
			SgFx.shatter(p - side * 6.0, side, 12.0, Rig.PALS["burial"])
			Sfx.play_at("shatter", p, 0.0, 0.7 + 0.05 * float(i), 40.0, 260.0)
			if i % 3 == 0:
				Nv.explosion(p, 6.0, false, {"smoke": false, "flash": 0.5}))
	b.call("_at", 1.55, func() -> void: b.call("_ult_end", true))


## 大招收掉（cleared = 对斩赢了）
func finish(cleared: bool) -> void:
	var rig: Node3D = b.get("rig")
	var f: Node3D = b.get("field")
	if body != null:
		body.queue_free()
		body = null
	var was := st
	st = U.OFF
	if was == U.OFF:
		return
	b.call("_halo_start")
	if cleared or won:
		giant.visible = false
		b.call("_drop_down", 8.0)
	else:
		# 时间到：巨剑自己炸开
		_burst()
		rig.call("stop", 0.2)
		b.call("_after_fail")
	if f != null:
		f.call("rain")
		f.call("set_hue", Color(1.0, 0.20, 0.24))


func _burst() -> void:
	giant.visible = false
	for i in 7:
		var p := _at(L * (0.08 + 0.12 * float(i)))
		Nv.explosion(p, 11.0, false, {"flash": 0.5})
		SgFx.shatter(p - side * 8.0, side, 16.0, Rig.PALS["burial"])
	Sfx.play("boss_cg_ult_boom", 5.0, 0.8)
	var pl: Player = b.get("player")
	if pl != null and not pl.dead:
		var dmg := minf(45.0, pl.melee.hp - 4.0)
		if dmg > 0.0:
			b.call("_hit", b.call("_tag", "fail"), b.call("_i", dmg, true, 30.0, "fwd", true), _at(L * 0.4))
		pl.cam.add_trauma(1.0)


## 半路退场：什么都收掉
func _exit_tree() -> void:
	if body != null and is_instance_valid(body):
		body.queue_free()
