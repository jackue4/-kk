extends "res://scripts/heroes/sn_art.gd"
## 拳觉醒终结「陨日」的画面（2026-12-15，_tasks/fist_skills/DESIGN.md）。节奏和画法参考剑的「一剑开天门」旧版（12-28 已换掉）：
##   T_UP     蹬地冲天：脚下一圈激波、地裂，一道金红的光柱跟着人拔上去
##   T_APEX   悬在半空：天压成深靛，人背后一轮太阳亮起来
##   T_S1~S3  三段蓄力：日冕一次比一次长、光环绕着旋、四面八方的阳光收到拳头上
##   T_DIVE   点燃：太阳收进拳头里，人化成一颗流星俯冲
##   T_HIT    砸地：一拳到底，地裂开
##   T_GATHER 一静：光往落点收
##   T_BURST  日冕爆发：落点的火柱冲天、一圈圈日珥往外翻、贴地的冲击环
## 只画：判定 / 破坏 / 顿帧在 kit_zhenyue.gd，镜头 / 屏幕层在 sn_cine.gd，按同一组时刻做。故意不写 class_name。

const Ruin := preload("res://scripts/heroes/cg_ruin.gd")

const T_UP := 0.2
const T_APEX := 0.85
const T_S1 := 0.98
const T_S2 := 1.28
const T_S3 := 1.58
const T_DIVE := 1.96
const T_HIT := 2.2            # = 英雄表 zy_sun 的 hit
const T_GATHER := T_HIT + 0.2
const T_BURST := T_HIT + 0.52
const PILLAR_HOLD := 0.85
const T_CLEAR := T_BURST + 0.95
const T_END := T_BURST + 2.4
const APEX_H := 24.0          # 悬多高
const AOE_R := 15.0           # 日冕爆发管多大一圈
const HIT_R := 9.0            # 砸到地的那一拳管多大一圈
const AFTER_N := 5
const AFTER_GAP := 0.08

const NIGHT_TOP := Color(0.02, 0.016, 0.085)
const NIGHT_LOW := Color(0.2, 0.06, 0.05)
const BLAZE_TOP := Color(0.5, 0.11, 0.01)
const BLAZE_LOW := Color(0.98, 0.4, 0.06)

var c := Vector3.ZERO         # 起手的人在哪
var apex := Vector3.ZERO      # 悬在哪
var land := Vector3.ZERO      # 砸在哪
var local := false            # 自己放的：给世界蒙色
var floor_fn := Callable()
var body := Callable()        # 技能脚本给：func() -> Vector3，人这一刻在哪（别人机器上没有，就按路线算）

var _dim: MeshInstance3D
var _dmat: ShaderMaterial
var _ruin: Node3D
var _dusk := 0.0
var _trail: Array = []        # 俯冲时跟着人的那几片
var _rise: Array = []
var _sun: Array = []


static func make(at: Vector3, apex_at: Vector3, land_at: Vector3, dir: Vector3, mine := false) -> Node3D:
	var n: Node3D = (load("res://scripts/heroes/sn_fin.gd") as GDScript).new()
	n.set("c", at)
	n.set("apex", apex_at)
	n.set("land", land_at)
	n.set("local", mine)
	n.set("ground", land_at.y)
	n.set("life", T_END)
	n.call("_set_fwd", dir)
	return n


## 本人的终结跟着技能脚本的时钟走、会被打断；别人的放出去就不管了
func _free() -> bool:
	return not local


## 人这一刻该在哪（技能脚本的走位和别人机器上的画面用同一条路线）
static func path(at: float, from: Vector3, apex_at: Vector3, land_at: Vector3) -> Vector3:
	if at < T_UP:
		return from
	if at < T_APEX:
		var u := (at - T_UP) / (T_APEX - T_UP)
		return from.lerp(apex_at, 1.0 - pow(1.0 - u, 3.0))
	if at < T_DIVE:
		# 悬着：绷着的时候往后上方引一点
		var b := _smooth((at - T_S3) / (T_DIVE - T_S3))
		return apex_at + Vector3.UP * (0.18 * sin((at - T_APEX) * 4.0) + 1.1 * b)
	var v := clampf((at - T_DIVE) / (T_HIT - T_DIVE), 0.0, 1.0)
	return (apex_at + Vector3.UP * 1.1).lerp(land_at + Vector3.UP * 1.0, pow(v, 1.7))


func _ready() -> void:
	super._ready()
	if local:
		_dmat = ShaderMaterial.new()
		_dmat.shader = DIM_SH
		_dmat.render_priority = -30
		_dmat.set_shader_parameter("k", 0.0)
		_dmat.set_shader_parameter("lit_k", 0.0)
		_dmat.set_shader_parameter("glow_dir", fwd)
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 20
		sm.rings = 10
		_dim = _mi(sm, _dmat, 4000.0)
	_cue(T_UP, _up_fx)
	_cue(T_APEX - 0.15, _sun_fx)
	_cue(T_S1, _stage_fx.bind(0))
	_cue(T_S2, _stage_fx.bind(1))
	_cue(T_S3, _stage_fx.bind(2))
	_cue(T_DIVE, _dive_fx)
	_cue(T_HIT, _hit_fx)
	_cue(T_GATHER, _gather_fx)
	_cue(T_BURST, _burst_fx)
	for i in AFTER_N:
		_cue(T_BURST + 0.1 + AFTER_GAP * float(i), _after_fx.bind(i))


func _idle() -> bool:
	return t > T_CLEAR + 0.8 or _ab_t >= 0.0 and t - _ab_t > 0.4


func _at() -> Vector3:
	if body.is_valid():
		return body.call()
	return path(t, c, apex, land)


func _step(_dt: float) -> void:
	var ab := 1.0 if _ab_t < 0.0 else clampf(1.0 - (t - _ab_t) / 0.3, 0.0, 1.0)
	_dusk = _smooth((t - T_APEX + 0.3) / 0.4) * (1.0 - _smooth((t - T_CLEAR) / 0.7)) * ab
	if _dim != null:
		var cam := get_viewport().get_camera_3d()
		var e := maxf(_smooth((t - T_HIT) / 0.05) * (1.0 - _smooth((t - T_HIT - 0.1) / 0.16)), 0.85 * _smooth((t - T_BURST) / 0.05) * (1.0 - _smooth((t - T_BURST - 0.14) / 0.45)))
		_dim.visible = _dusk > 0.002 and cam != null
		_dmat.set_shader_parameter("k", _dusk)
		_dmat.set_shader_parameter("col_top", NIGHT_TOP.lerp(BLAZE_TOP, e))
		_dmat.set_shader_parameter("col_low", NIGHT_LOW.lerp(BLAZE_LOW, e))
		_dmat.set_shader_parameter("a_top", 0.93)
		_dmat.set_shader_parameter("a_low", lerpf(0.8, 0.88, e))
		if cam != null:
			# 人身上少蒙一些：太阳照着他
			var lk := 0.0
			var p := _at()
			if not cam.is_position_behind(p):
				var vs := get_viewport().get_visible_rect().size
				var sp := cam.unproject_position(p)
				var lr := 3.4 / (maxf(cam.global_position.distance_to(p), 1.0) * tan(deg_to_rad(cam.fov) * 0.5))
				_dmat.set_shader_parameter("lit_uv", Vector2(sp.x / maxf(vs.x, 1.0), sp.y / maxf(vs.y, 1.0)))
				_dmat.set_shader_parameter("lit_r", clampf(lr, 0.04, 0.5))
				_dmat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
				lk = 0.85 * (1.0 - _smooth((t - T_HIT) / 0.1))
			_dmat.set_shader_parameter("lit_k", lk)
			_dim.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 60.0), cam.global_position)
	if is_instance_valid(_ruin):
		_ruin.call("set_dusk", _dusk)
	var me := _at()
	for g: Dictionary in _sun:
		g["pos"] = me + Vector3.UP * 0.3
	# 冲天的光柱从地上拉到脚下；俯冲的流星尾巴从人身上往来路甩
	for s: Dictionary in _rise:
		s["l"] = maxf(me.distance_to(s["b"]), 1.0)
		s["d"] = (me - (s["b"] as Vector3)).normalized() if me.distance_to(s["b"]) > 0.5 else Vector3.UP
	if not _trail.is_empty():
		var back := (apex + Vector3.UP * 1.1 - land).normalized()
		for s2: Array in _trail:
			(s2[0] as Dictionary)["b"] = me - back * float(s2[1])


func _up_fx() -> void:
	var g := Vector3(c.x, ground if absf(c.y - ground) < 6.0 else c.y - 0.95, c.z)
	if floor_fn.is_valid():
		var fy := float(floor_fn.call(c))
		g.y = fy if c.y - fy < 5.0 else c.y - 0.95
	var flat := Basis(fwd, _side, Vector3.UP)
	for i in 2:
		_puff({"sh": "arc", "pos": g + Vector3.UP * (0.4 + 1.4 * float(i)), "s0": 2.0, "s1": 22.0 - 8.0 * float(i), "t0": t + 0.05 * float(i), "grow": 0.32, "fade": 0.2, "basis": flat, "pal": AIR, "prio": 2,
				"p": {"arc": 1.0, "radius": 0.9, "thick": 0.06}})
	# 穿上去的一圈圈音障
	for i in 5:
		var f := 0.2 + 0.18 * float(i)
		_puff({"sh": "arc", "pos": c.lerp(apex, f), "s0": 1.5, "s1": 9.0 + 2.0 * float(i), "t0": t + 0.02 + 0.05 * float(i), "grow": 0.26, "fade": 0.24, "basis": flat, "pal": AIR, "a": 0.85, "prio": 2,
				"p": {"arc": 1.0, "radius": 0.88, "thick": 0.06}})
	_rise = [_wavefx({"base": g, "dir": Vector3.UP, "len": 2.0, "wid": 7.0, "open": 0.05, "over": 0.5, "rise": 0.0, "hold": 0.4, "fade": 0.35, "prio": 0, "p": {"w0": 0.6, "w1": 0.1, "curve": 0.6, "flow": 9.0, "jag": 0.5, "tip": 0.95}}),
			_wavefx({"base": g, "dir": Vector3.UP, "len": 2.0, "wid": 2.4, "open": 0.05, "rise": 0.0, "hold": 0.34, "fade": 0.28, "prio": 1, "p": {"w0": 0.5, "w1": 0.16, "curve": 0.6, "flow": 14.0, "jag": 0.2, "white": 0.7, "tip": 0.95}})]
	_embers(g, {"rock": true, "n": 24, "life": 1.1, "shot": true, "dir": Vector3.UP, "spread": 40.0, "v0": 10.0, "v1": 30.0, "g": -20.0, "r": 2.6, "size": 0.45})
	_embers(g, {"n": 60, "life": 0.8, "shot": true, "dir": Vector3.UP, "spread": 34.0, "v0": 12.0, "v1": 40.0, "g": -4.0, "size": 1.2})
	_scar(g + Vector3.UP * 0.1, 8.0, {"grow": 0.3, "hold": 0.6, "fade": 0.6, "glow": 0.7})
	Vfx.space_ring(g + Vector3.UP, 9.0, SUN["out"], 0.5, 0.12)
	Vfx.dust(g, 10 if Vfx.lite else 18, 9.0, 1.8)
	Sfx.play("fist_boom", -3.0, 0.9)
	Sfx.play("fist_sun_rise", 2.0)


## 背后那轮太阳：芯小、边是橙的，外面一圈日冕的细芒（不做成一大块白）
func _sun_fx() -> void:
	var p := apex
	var hold := T_DIVE - t - 0.35
	_sun.append(_glow({"pos": p, "s0": 5.0, "s1": 30.0, "grow": 0.35, "hold": hold, "fade": 0.16, "c_in": Color(1.0, 0.72, 0.32), "c_out": Color(1.0, 0.26, 0.04), "soft": 1.5, "rays": 1.0, "wave": 0.7,
			"a": 0.9, "back": 9.0, "prio": -7}))
	_sun.append(_glow({"pos": p, "s0": 3.0, "s1": 13.0, "grow": 0.35, "hold": hold, "fade": 0.14, "c_in": Color(1.0, 0.95, 0.78), "c_out": Color(1.0, 0.6, 0.16), "soft": 0.75, "rays": 0.35, "wave": 0.5,
			"a": 0.95, "back": 8.0, "prio": -6}))
	_sun.append(_glow({"sh": "arc", "pos": p, "s0": 6.0, "s1": 19.0, "grow": 0.4, "hold": hold - 0.05, "fade": 0.14, "a": 0.9, "back": 7.5, "prio": -5, "spin": [0.0, 0.8], "c_in": Color(1.0, 0.94, 0.75),
			"p": {"arc": 0.9, "radius": 0.92, "thick": 0.035}}))


## 蓄力第 i 段：日冕往外蹿一截、光环绕着旋、阳光收到身上
func _stage_fx(i: int) -> void:
	var p := _at()
	var lite := Vfx.lite
	var k := 1.0 + 0.45 * float(i)
	for j in (5 if lite else 9 + 2 * i):
		var a := randf() * TAU
		var tilt := randf_range(-0.25, 0.25)
		var out := (_side * cos(a) + Vector3.UP * sin(a) + fwd * tilt).normalized()
		var ln := randf_range(8.0, 14.0) * k
		_gust({"base": p - fwd * 3.0 + out * 4.0, "dir": out, "len": ln, "wid": ln * 0.26, "t0": t + randf() * 0.06, "open": 0.05, "over": 0.4, "rise": 0.12, "hold": 0.05, "fade": 0.3, "prio": -4,
				"p": {"w0": 0.7, "w1": 0.0, "curve": 0.7, "flow": 6.0, "jag": 0.5, "alpha": 0.9}})
	var s0 := randf()
	_puff({"sh": "arc", "pos": p, "s0": 4.0, "s1": 12.0 * k, "grow": 0.3, "fade": 0.22, "spin": [s0, s0 + 1.1], "a": 0.95, "prio": 2, "p": {"arc": 0.45, "radius": 0.74, "thick": 0.28}})
	_puff({"pos": p + fwd * 0.4, "s0": 2.0, "s1": 9.0 * k, "grow": 0.07, "hold": 0.08, "fade": 0.24, "star": 1.0, "soft": 7.0, "prio": 3})
	_puff({"sh": "arc", "pos": p, "s0": 26.0 * k, "s1": 1.5, "grow": 0.28, "fade": 0.03, "ein": true, "a": 0.8, "prio": 2, "p": {"arc": 1.0, "radius": 0.9, "thick": 0.04}})
	for j in (3 if lite else 6):
		var a2 := randf() * TAU
		var o2 := (_side * cos(a2) + Vector3.UP * absf(sin(a2)) * 1.2 - fwd * 0.7).normalized()
		_puff({"beam_a": p, "beam_b": p + o2 * 60.0, "wid": 1.6 * k, "t0": t + randf() * 0.08, "grow": 0.1, "hold": 0.04, "fade": 0.2, "c_in": Color(1.0, 0.93, 0.72), "a": 0.7, "prio": -3})
	_embers(p, {"n": 50 + 20 * i, "life": 0.42, "shot": true, "ring": 9.0 * k, "pull": 100.0 * k, "size": 1.1})
	Vfx.space_ring(p, 5.0 + 2.0 * float(i), SUN["out"], 0.4, 0.08 + 0.02 * float(i))
	Sfx.play("fist_charge", -8.0 + float(i), 0.95 + 0.1 * float(i))
	if i == 2:
		Sfx.play("thunder", -3.0, 1.2)


## 点燃：太阳收进拳头，人拖着一条火尾砸下来
func _dive_fx() -> void:
	var p := _at()
	var back := (apex - land).normalized()
	var ax := _perp(back)
	var hold := T_HIT - T_DIVE
	for e: Array in [[26.0, 11.0, 0.95, 0.0, 0.5, 0], [30.0, 4.0, 0.7, 0.8, 0.2, 1]]:
		_trail.append([_wavefx({"base": p, "dir": back, "len": e[0], "wid": e[1], "open": 0.04, "over": 0.4, "rise": 0.08, "hold": hold, "fade": 0.16, "prio": int(e[5]),
				"p": {"w0": e[2], "w1": 0.08, "curve": 0.6, "flow": 12.0, "jag": e[4], "white": e[3], "tip": 0.7}}), 2.0])
	if not Vfx.lite:
		for i in 3:
			var o := (ax[0] as Vector3) * cos(TAU * float(i) / 3.0) + (ax[1] as Vector3) * sin(TAU * float(i) / 3.0)
			_trail.append([_silk({"base": p, "dir": back + o * 0.18, "len": 24.0, "wid": 12.0, "open": 0.06, "rise": 0.08, "hold": hold, "fade": 0.2, "prio": -1,
					"p": {"base_w": 0.05, "spread": 0.7, "curve": 0.6, "flow": 7.0, "tip": 0.4}}), 1.5])
	# 拳头前面顶着的一面弓形激波
	_puff({"sh": "arc", "pos": p, "s0": 2.0, "s1": 17.0, "grow": 0.2, "fade": 0.12, "basis": Basis(ax[0], ax[1], back), "pal": AIR, "prio": 2, "p": {"arc": 1.0, "radius": 0.9, "thick": 0.06}})
	for i in 4:
		_puff({"sh": "arc", "pos": apex.lerp(land, 0.2 + 0.2 * float(i)), "s0": 2.0, "s1": 12.0, "t0": t + 0.05 + 0.045 * float(i), "grow": 0.2, "fade": 0.2, "basis": Basis(ax[0], ax[1], back), "pal": AIR,
				"a": 0.85, "prio": 2, "p": {"arc": 1.0, "radius": 0.88, "thick": 0.07}})
	Vfx.space_ring(p, 14.0, SUN["out"], 0.4, 0.14)
	Sfx.play("fist_sun_fall", 4.0)
	Sfx.play("dodge", 2.0, 0.5)


## 一拳到底：地裂开，一圈尖芒贴地炸出去
func _hit_fx() -> void:
	var lite := Vfx.lite
	if get_parent() != null:
		_ruin = Ruin.make(land - fwd * 14.0, fwd, 28.0, floor_fn, land)
		get_parent().add_child(_ruin)
		_ruin.call("set_dusk", _dusk)
	var ns := 7 if lite else 13
	for i in ns:
		var a := TAU * (float(i) + randf() * 0.6) / float(ns)
		var out := fwd * cos(a) + _side * sin(a)
		var ln := randf_range(13.0, 22.0)
		_gust({"base": land + out * 1.5 - Vector3.UP * 0.3, "dir": out + Vector3.UP * randf_range(0.12, 0.7), "len": ln, "wid": ln * 0.34, "t0": t + randf() * 0.03, "open": 0.03, "over": 0.6, "rise": 0.06, "hold": 0.04,
				"fade": 0.22, "prio": 1, "p": {"w0": 0.8, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}})
	_puff({"sh": "arc", "pos": land + Vector3.UP * 0.5, "s0": 5.0, "s1": 64.0, "grow": 0.26, "fade": 0.18, "basis": Basis(fwd, _side, Vector3.UP), "prio": 2, "p": {"arc": 1.0, "radius": 0.92, "thick": 0.05}})
	_puff({"pos": land + Vector3.UP * 1.5, "s0": 6.0, "s1": 34.0, "grow": 0.07, "hold": 0.03, "fade": 0.18, "soft": 2.2, "rays": 1.0, "star": 1.0, "prio": 2})
	_scar(land + Vector3.UP * 0.14, AOE_R * 2.4, {"grow": 0.4, "hold": T_BURST - T_HIT + PILLAR_HOLD, "fade": 0.8})
	_embers(land + Vector3.UP * 0.5, {"n": 130, "life": 0.9, "shot": true, "dir": Vector3.UP, "spread": 78.0, "v0": 16.0, "v1": 50.0, "g": -10.0, "r": 3.0, "size": 1.7})
	_embers(land, {"rock": true, "n": 26, "life": 1.1, "shot": true, "dir": Vector3.UP, "spread": 52.0, "v0": 12.0, "v1": 34.0, "g": -20.0, "r": 5.0, "size": 0.6})
	Vfx.space_ring(land + Vector3.UP * 2.0, 20.0, SUN["out"], 0.6, 0.15)
	Vfx.flash_light(land + Vector3.UP * 4.0, SUN["body"], 5.0, 50.0, 0.3)
	Sfx.play("slam", 0.0, 0.8)
	Sfx.play("fist_boom", 4.0, 0.6)
	Sfx.play("rock_break", 0.0, 0.8)


func _gather_fx() -> void:
	var p := land + Vector3.UP * 1.6
	var dur := T_BURST - t
	for i in 2:
		_puff({"sh": "arc", "pos": p, "s0": 80.0 - 28.0 * float(i), "s1": 4.0, "t0": t + 0.08 * float(i), "grow": dur - 0.08 * float(i), "fade": 0.04, "ein": true, "a": 0.9, "prio": 2,
				"p": {"arc": 1.0, "radius": 0.88, "thick": 0.045}})
	_puff({"pos": p, "s0": 3.0, "s1": 34.0, "grow": dur, "fade": 0.05, "ein": true, "star": 1.0, "soft": 6.0, "prio": 3})
	_puff({"beam_a": p - _side * 90.0, "beam_b": p + _side * 90.0, "wid": 2.4, "grow": dur, "fade": 0.08, "prio": 2})
	_embers(p, {"n": 80, "life": dur, "shot": true, "ring": 24.0, "pull": 480.0, "size": 1.4})


## 日冕爆发：一根上细下粗的火柱 + 一圈圈往外翻的日珥 + 贴地的冲击环 + 掀上天的石头
func _burst_fx() -> void:
	var lite := Vfx.lite
	var hold := PILLAR_HOLD
	var flat := Basis(fwd, _side, Vector3.UP)
	if is_instance_valid(_ruin):
		_ruin.call("erupt", land)
	_thread({"base": land - Vector3.UP * 0.6, "dir": Vector3.UP, "len": 56.0, "wid": 140.0, "open": 0.07, "hold": 0.04, "fade": 0.4, "narrow": 0.2, "prio": 0,
			"p": {"base_w": 0.01, "spread": 1.0, "curve": 0.45, "flow": 4.5, "tip": 0.5, "white": 0.1}})
	_gust({"base": land - Vector3.UP * 0.8, "dir": Vector3.UP, "len": 96.0, "wid": 36.0, "open": 0.05, "over": 0.6, "rise": 0.1, "hold": hold, "fade": 0.5, "prio": 1,
			"p": {"w0": 0.5, "w1": 0.06, "curve": 0.55, "flow": 7.0, "jag": 0.55, "tip": 0.92, "c_core": Color(1.0, 0.8, 0.36), "c_hot": Color(1.0, 0.62, 0.16)}})
	_gust({"base": land - Vector3.UP * 0.8, "dir": Vector3.UP, "len": 104.0, "wid": 15.0, "t0": t + 0.02, "open": 0.05, "over": 0.7, "rise": 0.08, "hold": hold - 0.08, "fade": 0.45, "prio": 2,
			"p": {"w0": 0.5, "w1": 0.06, "curve": 0.6, "flow": 10.0, "jag": 0.3, "white": 0.6}})
	# 日珥：一圈圈斜着往外翻出去的焰。朝镜头来的那几根不画：贴着镜头就是一大块白，把火柱和人全糊住了
	var cam := get_viewport().get_camera_3d()
	var to_cam := (cam.global_position - land) if cam != null else Vector3.ZERO
	to_cam.y = 0.0
	var near := to_cam.length() < 45.0
	to_cam = to_cam.normalized()
	for ring in 2:
		var n := (6 if lite else 11) + 3 * ring
		for i in n:
			var a := TAU * (float(i) + randf() * 0.6) / float(n)
			var rad := fwd * cos(a) + _side * sin(a)
			if near and rad.dot(to_cam) > 0.25:
				continue
			var el := randf_range(0.5, 1.1) if ring == 0 else randf_range(0.12, 0.45)
			var ln := randf_range(24.0, 40.0) * (1.0 if ring == 0 else 0.9)
			_gust({"base": land + rad * randf_range(2.0, 6.0) - Vector3.UP * 0.5, "dir": rad * cos(el) + Vector3.UP * sin(el), "len": ln, "wid": ln * 0.27, "t0": t + 0.07 * float(ring) + randf() * 0.05, "open": 0.03, "over": 0.6,
					"rise": 0.08, "hold": 0.08, "fade": 0.32, "prio": 1, "p": {"w0": 0.8, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5, "c_core": Color(1.0, 0.9, 0.6)}})
	for i in 2:
		_puff({"sh": "arc", "pos": land + Vector3.UP * (0.6 + 0.5 * float(i)), "s0": 10.0, "s1": 150.0 - 55.0 * float(i), "t0": t + 0.07 * float(i), "grow": 0.42, "fade": 0.25, "basis": flat, "prio": 2,
				"p": {"arc": 1.0, "radius": 0.9, "thick": 0.055}})
	_puff({"pos": land + Vector3.UP * 3.0, "s0": 12.0, "s1": 46.0, "grow": 0.12, "hold": 0.03, "fade": 0.28, "soft": 2.2, "rays": 1.0, "star": 1.0, "a": 0.8, "prio": 2, "c_in": Color(1.0, 0.86, 0.55)})
	_puff({"pos": land + Vector3.UP * 2.0, "s0": 10.0, "s1": 30.0, "t0": t + 0.2, "grow": 0.3, "hold": hold - 0.35, "fade": 0.5, "soft": 1.6, "rays": 0.8, "a": 0.8, "prio": 0, "c_in": Color(1.0, 0.86, 0.5)})
	for i in 2:
		var tilt := 0.24 if i == 0 else -0.2
		var bs := Basis(fwd, _side.rotated(fwd, tilt), Vector3.UP.rotated(fwd, tilt))
		var s0 := randf()
		_puff({"sh": "arc", "pos": land + Vector3.UP * (12.0 + 10.0 * float(i)), "s0": 12.0, "s1": 52.0 - 14.0 * float(i), "t0": t + 0.12 + 0.08 * float(i), "grow": 0.4, "hold": hold - 0.4, "fade": 0.4,
				"spin": [s0, s0 + 0.7], "basis": bs, "a": 0.95, "prio": 3, "p": {"arc": 0.84, "radius": 0.9, "thick": 0.04}})
	_embers(land + Vector3.UP * 0.5, {"n": 210, "life": 1.4, "shot": true, "dir": Vector3.UP, "spread": 62.0, "v0": 20.0, "v1": 66.0, "g": -9.0, "r": 5.0, "size": 2.0})
	_embers(land, {"rock": true, "n": 30, "life": 1.6, "shot": true, "dir": Vector3.UP, "spread": 48.0, "v0": 16.0, "v1": 46.0, "g": -16.0, "r": 7.0, "size": 0.75})
	# 余烬：慢慢往上飘的火星
	_embers(land + Vector3.UP * 8.0, {"n": 70, "life": 1.5, "box": Vector3(18.0, 8.0, 18.0), "dir": Vector3.UP, "spread": 30.0, "v0": 1.0, "v1": 5.0, "g": 2.0, "size": 1.2, "until": t + hold + 0.3})
	Vfx.space_ring(land + Vector3.UP * 4.0, 32.0, SUN["out"], 0.9, 0.2)
	Vfx.flash_light(land + Vector3.UP * 6.0, SUN["body"], 7.0, 80.0, 0.5)
	Sfx.play("slam", 1.0, 0.7)
	Sfx.play("quake", 3.0, 0.7)


func _after_fx(i: int) -> void:
	var a := 2.4 * float(i) + 0.7
	var p := land + (fwd * cos(a) + _side * sin(a)) * (AOE_R * (0.5 + 0.1 * float(i)))
	if floor_fn.is_valid():
		p.y = float(floor_fn.call(p + Vector3.UP * 2.0))
	var h := randf_range(22.0, 34.0)
	_gust({"base": p - Vector3.UP * 0.4, "dir": Vector3.UP + (p - land) * 0.02, "len": h, "wid": h * 0.3, "open": 0.03, "over": 0.5, "rise": 0.07, "hold": 0.08, "fade": 0.3, "prio": 1,
			"p": {"w0": 0.7, "w1": 0.0, "curve": 0.7, "flow": 8.0, "jag": 0.45}})
	_puff({"pos": p + Vector3.UP * 0.6, "s0": 2.0, "s1": 10.0, "grow": 0.1, "hold": 0.02, "fade": 0.22, "soft": 1.8, "rays": 1.0, "a": 0.9, "prio": 2})
	Sfx.play("fist_boom", -4.0, randf_range(0.8, 1.0))


static func warm_nodes() -> Array:
	return Ruin.warm_nodes()
