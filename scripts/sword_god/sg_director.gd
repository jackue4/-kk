extends "res://scripts/boss_kit/bk_director.gd"
## 葬神剑主的导演：登场（天裂 → 剑雨 → 它站在最高的剑柄上 → 拔剑 → 一剑劈开整条街）、三套天色、演出镜头、击败。
## 通用的（开打 / 脱战 / 倒下重来 / 血条 / 联机）在 boss_kit/bk_director.gd。
## 镜头：平时只锁定，不切特写、不慢放；只有登场、转阶段、大招、对斩、击败用 shot() 接管几秒。故意不写 class_name。

const SgBoss := preload("res://scripts/sword_god/sg_boss.gd")
const Field := preload("res://scripts/sword_god/sg_field.gd")
const SgFx := preload("res://scripts/sword_god/sg_fx.gd")
const VoidW := preload("res://scripts/sword_god/sg_void.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Rig := preload("res://scripts/sword_god/sg_rig.gd")

const RED := Color(1.0, 0.20, 0.24)

## 天色：一阶 天裂开以后的紫暮（剑影、刀光都跳得出来）→ 二阶 绯红的暮 → 三阶 夜，地平线一线血红
const SKY: Array = [
	{"zenith": Color(0.055, 0.045, 0.30), "horizon": Color(0.50, 0.40, 0.86), "haze": Color(0.60, 0.50, 0.92), "ground_c": Color(0.28, 0.24, 0.52),
		"cloud_lit": Color(0.80, 0.70, 1.0), "cloud_mid": Color(0.40, 0.30, 0.74), "cloud_dark": Color(0.17, 0.11, 0.42)},
	{"zenith": Color(0.20, 0.09, 0.36), "horizon": Color(1.0, 0.46, 0.34), "haze": Color(1.0, 0.56, 0.42), "ground_c": Color(0.50, 0.26, 0.38),
		"cloud_lit": Color(1.0, 0.68, 0.52), "cloud_mid": Color(0.80, 0.34, 0.42), "cloud_dark": Color(0.38, 0.15, 0.38)},
	{"zenith": Color(0.045, 0.03, 0.13), "horizon": Color(0.50, 0.10, 0.20), "haze": Color(0.44, 0.11, 0.24), "ground_c": Color(0.16, 0.06, 0.16),
		"cloud_lit": Color(0.72, 0.20, 0.28), "cloud_mid": Color(0.30, 0.09, 0.22), "cloud_dark": Color(0.11, 0.045, 0.15)},
]
const CEL: Array = [
	{"shadow": Color(0.36, 0.34, 0.70), "lit": Color(0.86, 0.80, 0.98), "haze": Color(0.56, 0.48, 0.88)},
	{"shadow": Color(0.36, 0.27, 0.70), "lit": Color(0.98, 0.80, 1.0), "haze": Color(0.46, 0.27, 0.70)},
	{"shadow": Color(0.30, 0.24, 0.50), "lit": Color(0.90, 0.68, 0.78), "haze": Color(0.46, 0.14, 0.26)},
]


## 取景点：块头大、快。水平方向平滑地跟（它瞬步的时候镜头不甩），俯仰有上限
class SgFocus extends Focus:
	var _p := Vector3.INF

	func tick(dt: float) -> void:
		if boss == null or not is_instance_valid(boss):
			_p = Vector3.INF
			return
		var q: Vector3 = boss.call("aim_point")
		if not _p.is_finite() or _p.distance_to(q) > 90.0:
			_p = q
		_p = _p.lerp(q, 1.0 - exp(-7.0 * dt))

	func _cap(p: Vector3) -> Vector3:
		if player == null or not is_instance_valid(player):
			return p
		var pc: Vector3 = player.call("center")
		var h := maxf(Vector2(p.x - pc.x, p.z - pc.z).length(), 5.0)
		var air := int(player.get("st")) != Player.St.GROUND
		var low := 2.6 if boss != null and is_instance_valid(boss) and int(boss.get("state")) == int(BkBoss.S.DOWN) else 0.6      # 它倒在楼下的街上时要能往下看到它
		p.y = clampf(p.y, pc.y - h * low, pc.y + h * (0.65 if air else 0.36))
		return p

	## 镜头不正对它，往一侧偏一点：主角在画面正中，它在右边露出来，不被主角的后背挡住
	func aim_point() -> Vector3:
		if not _p.is_finite():
			return global_position
		var p := _cap(_p)
		if player == null or not is_instance_valid(player):
			return p
		var v: Vector3 = p - (player.call("center") as Vector3)
		v.y = 0.0
		return p - v.cross(Vector3.UP) * 0.36

	func frame_span() -> Array:
		if not _p.is_finite():
			return [global_position, global_position]
		return [_cap(_p + Vector3.DOWN * 2.4), _cap(_p + Vector3.UP * 2.4)]


## 出手方。主角踩着点格挡会「瞬身」绕到对手背后（air_melee._vanish_counter），要 center() 才知道绕到谁背后；boss_kit 的 Hitter 没有这个方法
class SgHitter extends Hitter:
	var boss: Node3D = null

	func center() -> Vector3:
		return boss.call("aim_point") if boss != null and is_instance_valid(boss) else global_position


var field: Node3D = null
var field_city: Node3D = null           # 城里那一场剑；field 是眼下用的那一场
var field_void: Node3D = null
var vd: Node3D = null                   # 虚空（sg_void.gd）
var dirv := Vector3(0.0, 0.0, 1.0)
# 演出镜头
var _shot := Callable()
var _shot_t := 0.0
var _shot_len := 0.0
var _shot_in := 0.2
var _shot_out := 0.5
# 天色
var _stage := -1
var _sky0n := {}
var _sky_cur := {}
var _cel0n := {}
var _cel_cur := {}
var _sky_t := 0.0
var _god := false
var _hidden: Array[CanvasLayer] = []     # 演出时收起来的界面
var _opt := {}


func _init() -> void:
	boss_script = SgBoss
	wake_delay = 2.5
	wake_r = 160.0
	flee_r = 360.0
	retry = 6.0
	lock_zoom = 9.8
	lock_zoom_high = 11.5
	intro_len = T_END
	selftest_flag = "--sg="
	selftest_path = "res://_tasks/sword_god/sg_selftest.gd"


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sg-"):
			_opt[a.get_slice("=", 0).trim_prefix("--sg-")] = a.get_slice("=", 1) if a.contains("=") else "1"
	_god = _opt.has("god")
	super()
	var yaw := float(level.call("spawn_yaw"))
	dirv = Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	center = (level.call("spawn_point") as Vector3) + dirv * 16.0
	center.y = _gy(center.x, center.z)
	var f := SgFocus.new()
	f.player = player
	f.name = "SgFocus"
	add_child(f)
	_focus.queue_free()
	_focus = f
	var ht := SgHitter.new()
	ht.name = "SgHitter"
	ht.top_level = true
	add_child(ht)
	_hitter.queue_free()
	_hitter = ht
	# 一万柄剑进图时就摆好（藏着），开打那一下不卡
	field = Field.new()
	field.name = "Field"
	field.set_meta("sg_keep", true)
	level.add_child.call_deferred(field)
	field_city = field
	field_void = Field.new()
	field_void.name = "FieldVoid"
	field_void.set_meta("sg_keep", true)
	level.add_child.call_deferred(field_void)
	vd = VoidW.new()
	vd.name = "Void"
	vd.set_meta("sg_keep", true)
	add_child(vd)
	_setup_field.call_deferred()


func _setup_field() -> void:
	var t0 := Time.get_ticks_usec()
	field.call("setup", level, center, mobile, dirv)
	field_void.call("setup", level, center, mobile, dirv, true)
	vd.call("setup", level, player, cam, center, dirv, mobile)
	print("[sg] 万剑 %d 柄，摆好用了 %.0f ms" % [int(field.get("count")), float(Time.get_ticks_usec() - t0) / 1000.0])
	_warm()


## 进图时把这一场用到的着色器在镜头前各画两帧（缩到看不见），开打后第一次放招不用现编译
func _warm() -> void:
	var paths := PackedStringArray()
	for d: String in ["res://shaders/sword_god", "res://shaders/nova_fx"]:
		for f in ResourceLoader.list_directory(d):
			if f.ends_with(".gdshader"):
				paths.append(d + "/" + f)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.002
	var t0 := Time.get_ticks_msec()
	var i := 0
	while i < paths.size():
		var made: Array[Node] = []
		for j in 4:
			if i >= paths.size():
				break
			var sh := load(paths[i]) as Shader
			i += 1
			if sh == null or sh.get_mode() != Shader.MODE_SPATIAL:
				continue
			var mt := ShaderMaterial.new()
			mt.shader = sh
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.material_override = mt
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = q
			mm.instance_count = 1
			var mu := MultiMeshInstance3D.new()
			mu.multimesh = mm
			mu.material_override = mt
			for g: GeometryInstance3D in [mi, mu]:
				g.extra_cull_margin = 4.0
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cam.cam.add_child(g)
				g.position = Vector3(0.0, 0.0, -2.0)
				made.append(g)
		await get_tree().process_frame
		await get_tree().process_frame
		for n in made:
			if is_instance_valid(n):
				n.queue_free()
		if not is_inside_tree():
			return
	# PF-182：弱机上爆炸的四层是运行时拼的合批着色器，目录里没有，上面画不到。缩到看不见放一次
	if Nv.ok() and Nv.Batch.on():
		var eye := cam.cam.global_transform
		Nv.explosion(eye.origin - eye.basis.z * 2.0, 0.002, true)
	print("[sg] 预热 %d 个着色器，%d ms" % [paths.size(), Time.get_ticks_msec() - t0])


func _exit_tree() -> void:
	_ui_show(true)
	super()
	_sky_snap(-1)
	for f: Node3D in [field_city, field_void]:
		if is_instance_valid(f):
			f.queue_free()
	if is_instance_valid(_king):
		_king.queue_free()
	if is_instance_valid(_gash):
		_gash.queue_free()


func _process(delta: float) -> void:
	super(delta)
	var dt: float = minf(Combat.cdt(delta), 0.05)
	(_focus as SgFocus).tick(minf(delta, 0.05))
	for f: Node3D in [field_city, field_void]:
		if f != null and f.is_inside_tree():
			f.call("tick", dt)
	if vd != null:
		vd.set("boss", boss)
		vd.call("tick", dt)
	if _god and player != null and not player.dead:
		player.melee.hp = player.melee.HP_MAX


# ====================================================================
# 登场
# ====================================================================

func _pick_spot() -> Vector3:
	return center


func _intro_begin() -> void:
	(_hitter as SgHitter).boss = boss
	field = field_city
	field_city.visible = true
	_stage = -1
	field.call("set_hue", Field.COOL, true)
	field.set("wreck", boss.get("wreck"))
	_ui_show(false)
	hud.visible = false
	boss.set("field", field)
	boss.set("dirv", dirv)
	boss.call("find_slots", center)
	boss.call("rise", center)
	_body_show(false)                       # 只藏身子：特效都挂在它下面
	_king_make()
	if _opt.has("skip") or _opt.has("phase") or _opt.has("ult") or _opt.has("move"):
		_skip_intro()
		return
	shot(_cam_intro, T_END - 0.4, 0.01, 0.9)
	Sfx.play("boss_td_hole_loop", -30.0)
	print("[sg] 登场")


## 跳过登场（试玩参数 / 自检 / 联机半路进来）
func _skip_intro() -> void:
	_ui_show(true)
	hud.visible = true
	_shot = Callable()
	field.call("settled")
	if _stage < 0:
		stage(0)
	_body_show(true)
	boss.global_position = center + dirv * 8.0
	boss.call("finish_rise")
	_st = intro_len
	for k: String in ["hum", "crack", "tear", "tip", "go", "hit", "still", "her", "perch", "title", "raise", "rain", "back", "draw", "pull", "wind2", "cut", "land"]:
		_fired[k] = true
	if is_instance_valid(_gash):
		_gash.queue_free()
	_king_put(1.0)
	_king_m.set_shader_parameter("zk", 1.0)


func net_start(spot: Vector3, max_hp_v: float, late: bool, hp_v: float, phase_v: int) -> void:
	super(spot, max_hp_v, late, hp_v, phase_v)
	if late and boss != null and is_instance_valid(boss):
		_skip_intro()
		stage(clampi(phase_v, 0, 2))


func _begin_fight() -> void:
	_ui_show(true)
	hud.visible = true
	hud.set("_intro_done", true)                # 跳过登场时没人叫它展开，血条会一直是空的
	if cam != null and engaged and cam.pitch > -0.22 and cam.pitch < 0.1:
		cam.pitch = -0.22                       # 略俯一点：它在主角头顶上方，不重叠
	super()
	boss.set("_gap", 0.8)
	if _opt.has("move"):
		var mv := str(_opt["move"])
		if (boss.call("moves") as Array).has(mv):
			boss.set("only", mv)
		else:
			push_warning("--sg-move 没有这一招：%s，可用：%s" % [mv, boss.call("moves")])
	if _opt.has("phase") or _opt.has("ult"):
		var p := 2 if _opt.has("ult") else clampi(int(_opt["phase"]), 0, 2)
		var pa: Array = boss.get("phase_at")
		if p >= 1:
			boss.set("hp", float(boss.get("max_hp")) * float(pa[p - 1]))
			boss.call("_shift", p)


# 登场的时刻表（秒）。裂缝 → 一柄剑顶出来 → 钉进大道 → 静一下 → 它落到剑柄上 → 抬手，万剑落城 → 拔剑一斩
const T_TEAR := 0.75
const T_TIP := 1.75                     # 剑尖开始往外顶
const T_GO := 2.95                      # 射出来
const FLY := 0.34
const T_HIT := T_GO + FLY
const T_HER := 4.75                     # 它落到剑柄上
const T_RAISE := 7.0
const T_RAIN := 7.45
const T_DRAW := 11.3                    # draw 那段动作从这里放（放快 1.25 倍）：第 1.14 秒拔出来、2.78 秒一斩到底
const T_END := 15.6
const K := 3.0                          # 下面的机位按 2.1 米高摆的，现在 6.3 米（= sg_body.SC）
const HEAD := 3.7                       # 站直时脸离脚底多高（吕布：眼睛约 1.23 × SC）

var _king: MeshInstance3D = null        # 从裂缝里飞出来的那一柄
var _king_m: ShaderMaterial = null
var _kg := Vector3.ZERO                 # 它钉在哪（地面）
var _kd := Vector3.DOWN                 # 往哪个方向飞
var _kt := Vector3.ZERO                 # 裂缝正中
var _gash: Node3D = null


func _body_show(on: bool) -> void:
	(boss.get("_m") as Node3D).visible = on


func _king_make() -> void:
	if is_instance_valid(_king):
		return
	var th := float(field.get("throne_h"))
	_kg = center + dirv * 46.0
	_kg.y = _gy(_kg.x, _kg.z)
	_kt = _kg + dirv * 74.0 + Vector3.UP * 128.0
	_kd = (_kg - _kt).normalized()
	field.set("throne", _kg - _kd * th * 0.86)
	_king = MeshInstance3D.new()
	_king.mesh = Rig.mesh_of("god2")
	_king_m = Rig.blade_mat("burial")
	_king_m.set_shader_parameter("shade_dir", boss.get("sun"))
	_king_m.set_shader_parameter("edge_col", SgFx.PAL_RIFT["c_hot"])
	_king.material_override = _king_m
	_king.extra_cull_margin = 60.0
	level.add_child(_king)
	_king_m.set_shader_parameter("zk", 0.22)
	_king.visible = false


## 那柄剑的剑尖走到哪：0 = 裂缝正中，1 = 钉到位（剑尖入地）
func _king_put(u: float, shake := 0.0) -> void:
	if not is_instance_valid(_king):
		return
	var th := float(field.get("throne_h"))
	_king.visible = u > -0.5
	var tip := _kt.lerp(_kg + _kd * th * 0.14, u)
	var y := -_kd
	if shake > 0.0:
		y = y.rotated(dirv.cross(Vector3.UP).normalized(), sin(_st * 70.0) * shake)
	var x := y.cross(dirv.cross(Vector3.UP).normalized()).normalized()
	_king.global_transform = Transform3D(Basis(x, y, x.cross(y)).scaled_local(Vector3(th * 1.25, th, th * 1.25) * lerpf(2.4, 1.0, clampf(u * 1.4 - 0.2, 0.0, 1.0))), tip)


func _king_tip() -> Vector3:
	return _king.global_position if is_instance_valid(_king) else _kg


func _intro_tick(dt: float) -> void:
	var throne: Vector3 = field.get("throne")
	var pal: Dictionary = SgFx.PAL_RIFT
	var view := (player.center() - _kt).normalized()
	if _once("hum", 0.25):
		Sfx.play("boss_sf_charge", -4.0, 0.55)
		SgFx.ripple(_kt + view * 20.0, 46.0, 0.7, 0.05)
	if _once("crack", 0.45):
		stage(0)                                # 天从这一下开始暗
		# 先是几道闪电一样的细裂纹
		for i in 4:
			var d := view.cross(Vector3.UP).normalized().rotated(view, randf() * TAU)
			SgFx.bolt(_kt, _kt + d * randf_range(30.0, 60.0), 1.1, 0.4, pal["c_body"], 0.22, 12)
		Sfx.play("brk_glass", 0.0, 0.55)
		if cam != null:
			cam.add_trauma(0.22)
	if _once("tear", T_TEAR):
		_gash = SgFx.tear(_kt, view, 270.0, 150.0, 60.0, -1.0, 2.6, {"wide": 0.34, "zk": 0.22})
		_gash.set_meta("goal", 0.72)
		SgFx.tear_burst(_kt, view, 34.0)
		for i in 3:
			boss.call("_at", 0.12 * float(i), func() -> void: SgFx.ripple(_kt + view * 12.0, 60.0 + 35.0 * float(i), 0.9, 0.045))
		Sfx.play("sword_gate_cut", 4.0, 0.5)
		Sfx.play("thunder", 0.0, 0.55)
		Sfx.play("brk_glass", 4.0, 0.4)
		Combat.hitstop(0.08, 0.0)
		if cam != null:
			cam.add_trauma(0.7)
	# 剑尖一点一点顶出来：撑着裂口、抖，光越聚越亮
	if _once("tip", T_TIP):
		Sfx.play("blade_draw", 4.0, 0.42)
		Sfx.play("boss_sf_charge", 1.0, 0.7)
		_gash.set_meta("goal", 1.0)
		_gash.set_meta("surge", 1.0)
		Nv.gather(_kt + view * 4.0, 46.0, T_GO - T_TIP, pal["c_hot"], false)
	if _st > T_TIP and _st < T_GO:
		var u := (_st - T_TIP) / (T_GO - T_TIP)
		var out := 0.05 + 0.26 * (0.75 * smoothstep(0.0, 0.55, u) + 0.25 * u) - 0.035 * smoothstep(0.86, 0.98, u)      # 射出去前往回一缩
		_king_put(out, 0.012 * u)
		_king_m.set_shader_parameter("glow", 1.2 + 2.0 * u)
		if cam != null:
			cam.add_trauma(0.018 + 0.03 * u)
		if fmod(_st, 0.22) < dt:
			SgFx.hoop(_king_tip(), _kd, 3.0, 24.0 + 14.0 * u, 0.45)
	if _once("go", T_GO):
		SgFx.tear_burst(_kt, _kd, 44.0)
		for i in 3:
			SgFx.hoop(_kt.lerp(_kg, 0.10 + 0.24 * float(i)), _kd, 5.0, 46.0 - 7.0 * float(i), 0.7)
		SgFx.ripple(_kt, 110.0, 0.8, 0.05)
		Sfx.play("fly_sonic", 5.0, 0.7)
		Sfx.play("sword_gate_cut", 5.0, 0.8)
		if cam != null:
			cam.add_trauma(0.55)
	if _st > T_GO and _st < T_HIT:
		var u := (_st - T_GO) / FLY
		_king_m.set_shader_parameter("zk", lerpf(0.22, 1.0, u))
		var q := _king_tip()
		_king_put(lerpf(0.28, 1.0, u * u * 0.6 + u * 0.4))
		SgFx.streak(q, _king_tip(), pal)
		for i in Nv.cnt(10):
			Nv.emit(Nv.SPARK, q.lerp(_king_tip(), randf()) + Nv.rand_dir() * 3.0, -_kd * randf_range(10.0, 40.0) + Nv.rand_dir() * 6.0, 0.5, 1.1, 0.1, 1.0, 1.0, 0.0, 3.0, 0.0, pal["c_hot"])
	if _once("hit", T_HIT):
		_king_land()
	if _st > T_HIT and _st < T_HIT + 1.3:
		_king_put(1.0, 0.030 * exp(-(_st - T_HIT) * 4.0))
		_king_m.set_shader_parameter("glow", 1.0 + 2.4 * exp(-(_st - T_HIT) * 2.0))
	# 静：只有石头往下掉、剑在嗡嗡响。然后它从裂缝里踏出来，落到剑柄上
	if _once("still", T_HIT + 0.9):
		Sfx.play("sword_counter", -6.0, 0.4)
		SgFx.ripple(throne, 26.0, 0.9, 0.05)
	if _once("her", T_HER - 0.30):
		_body_show(true)
		boss.set("_yaw_goal", atan2(dirv.x, dirv.z))
		boss.set("_yaw", atan2(dirv.x, dirv.z))
		var rig: Node3D = boss.get("rig")
		rig.call("set_stance", "plunge", true)
		rig.set("wind", Vector3(5.0, 0.6, 2.0))
		Sfx.play("warp", 2.0, 0.6)
		SgFx.hoop(_kt, _kd, 3.0, 30.0, 0.5)
		_gash.set_meta("surge", 0.2)
	if _st > T_HER - 0.30 and _st < T_HER:
		var u := (_st - T_HER + 0.30) / 0.30
		var p0: Vector3 = boss.global_position
		boss.global_position = (_kt + view * 3.0).lerp(throne, u * u)
		if u > 0.05:
			SgFx.streak(p0, boss.global_position, Rig.PALS["thunder"])
	if _once("perch", T_HER):
		boss.global_position = throne
		(boss.get("rig") as Node3D).call("set_stance", "stand_hilt", false)
		SgFx.hoop(throne, Vector3.UP, 1.0, 17.0, 0.5, Rig.PALS["thunder"])
		SgFx.ripple(throne, 24.0, 0.7, 0.05)
		Nv.sparks(throne, 30, 22.0, 0.35, Vector3.UP, 1.3, 0.7, -18.0, pal["c_hot"])
		for i in 4:
			SgFx.bolt(throne, _kg + Nv.rand_dir() * 9.0 * Vector3(1, 0, 1), 0.5, 0.3, (Rig.PALS["thunder"] as Dictionary)["c_body"], 0.16, 12)
		Sfx.play("slam", 3.0, 0.7)
		Sfx.play("clash", 3.0, 0.5)
		_king_hum = 1.0
		_gash.set_meta("goal", 0.0)
		if cam != null:
			cam.add_trauma(0.6)
	if _king_hum > 0.01 and _st > T_HER:
		_king_hum *= exp(-4.0 * dt)
		_king_put(1.0, 0.010 * _king_hum)
	if _once("title", T_HER + 0.75):
		hud.visible = true
		if engaged:
			hud.call("intro")
	if _once("raise", T_RAISE - 0.35):
		(boss.get("rig") as Node3D).call("play", "raise", 1.0, 0.2)
		Sfx.play("sword_sea_call", 4.0, 0.8)
		field.set("wake", 1.0)
	if _once("rain", T_RAIN):
		field.call("rain")
		Sfx.play("slam", 0.0, 0.8)
		SgFx.ripple(boss.call("aim_point"), 60.0, 0.9, 0.04)
	if _st > T_RAIN + 0.3 and _st < T_RAIN + 4.2 and cam != null and engaged:
		cam.add_trauma(0.030)
	if _once("back", T_DRAW - 0.5):
		(boss.get("rig") as Node3D).call("set_stance", "stand_hilt", false)
		(boss.get("rig") as Node3D).call("stop", 0.3)
	if _once("draw", T_DRAW):
		(boss.get("rig") as Node3D).call("play", "draw", 1.25, 0.2)
	if _once("pull", T_DRAW + 1.14):
		boss.call("take", "thunder")
		Sfx.play("sword_counter", 3.0, 0.7)
		Nv.flare(boss.call("aim_point"), 5.0, 0.4, {"power": 0.5, "pal": Rig.PALS["thunder"]})
		Nv.sparks(throne, 24, 16.0, 0.3, Vector3.UP, 1.0, 0.7, -14.0, Color(0.85, 0.75, 1.0))
	if _once("wind2", T_DRAW + 1.95):
		Nv.gather(boss.call("aim_point"), 16.0, 0.8, Color(0.9, 0.82, 1.0), false)
		Sfx.play("boss_sf_charge", 0.0, 0.8)
	if _once("cut", T_DRAW + 2.78):
		_the_cut(throne)
	if _once("land", T_DRAW + 3.6):
		var p := center + dirv * 10.0
		p.y = _gy(p.x, p.z)
		field.set("wake", 0.0)
		boss.call("_go", func() -> Vector3: return p, 0.5, 0.6, 1.2)
		boss.call("plant_at", "mountain", boss.call("_free_slot", center))
		boss.call("plant_at", "moon", boss.call("_free_slot", center))


var _king_hum := 0.0


## 那一柄钉进大道：整条街炸开
func _king_land() -> void:
	_king_put(1.0)
	_king_m.set_shader_parameter("zk", 1.0)
	var pal: Dictionary = SgFx.PAL_RIFT
	var side := dirv.cross(Vector3.UP).normalized()
	var wk: Node = boss.get("wreck")
	Combat.hitstop(0.16, 0.0)
	Sfx.play("slam", 7.0, 0.42)
	Sfx.play("slam", 6.0, 0.55)
	Sfx.play("rock_break", 4.0, 0.5)
	Sfx.play("thunder", 2.0, 0.5)
	if cam != null:
		cam.add_trauma(1.0)
		cam.fov_punch(-9.0)
	var up := _kg + Vector3.UP * 1.0
	SgFx.ripple(up + Vector3.UP * 4.0, 60.0, 0.9, 0.055)
	Nv.explosion(up, 8.0, true, {"flash": 0.55, "pal": pal})
	Nv.ring(_kg + Vector3.UP * 0.2, 3.0, 62.0, 1.1)
	Nv.wave(_kg, 5.0, 52.0, 5.0, 1.1, {"pal": pal})
	SgFx.hoop(_kg + Vector3.UP * 2.0, Vector3.UP, 4.0, 40.0, 0.7)
	SgFx.burst_rocks(_kg, 34 if mobile else 64, 34.0, 0.5, 2.4, Vector3.UP * 1.2, 0.9)
	for i in 7:
		var a := TAU * float(i) / 7.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a))
		SgFx.rip(_kg + d * 2.0, d, randf_range(16.0, 34.0), randf_range(1.6, 3.2), 14.0, 0.35)
	for i in 6:
		SgFx.bolt(_kg + Vector3.UP * 18.0, _kg + Nv.rand_dir() * 26.0 * Vector3(1, 0.1, 1), 0.9, 0.4, pal["c_body"], 0.2, 12)
	# 两边的楼脸都被震塌一片
	for s: float in [-1.0, 1.0]:
		for i in 4:
			var q := _kg + side * s * 17.0 + dirv * (float(i) * 9.0 - 14.0) + Vector3.UP * (5.0 + float(i % 2) * 9.0)
			boss.call("_at", 0.04 + 0.05 * float(i), func() -> void: wk.call("hit", q, 7.0, 4.5, side * s + Vector3.UP * 0.3, i > 0, true, true))


## 拔出来的那一剑：一道天高的剑光顺着大道劈过来，从主角身边擦过去，整条街一分为二
func _the_cut(throne: Vector3) -> void:
	var side := dirv.cross(Vector3.UP).normalized()
	var a := center + dirv * 32.0 + side * 4.2
	var z := center - dirv * 120.0 + side * 4.2
	a.y = _gy(a.x, a.z) + 0.1
	var pal: Dictionary = Rig.PALS["thunder"]
	SgFx.crescent(throne + Vector3.DOWN * 8.0 - dirv * 3.0 + side * 4.2, -dirv, -90.0, 27.0, 150.0, 1.15, pal, Callable())
	SgFx.rip(a, -dirv, 160.0, 5.0, 9.0, 0.9)
	for i in 3:
		SgFx.bolt(throne, a - dirv * 30.0 * float(i), 0.8, 0.35, pal["c_body"], 0.1, 14)
	var wk: Node = boss.get("wreck")
	for i in 15:
		var p := a.lerp(z, float(i) / 14.0)
		p.y = _gy(p.x, p.z)
		boss.call("_at", 0.05 + 0.06 * float(i), func() -> void:
			Nv.shards(p, 10, 18.0, 0.9, 1.4)
			Nv.puff(p + Vector3.UP * 1.5, Vector3.UP * 5.0, 1.1, 3.0, 9.0, 0.0)
			wk.call("hit", p + Vector3.UP * 2.0, 4.5, 4.0, Vector3.UP, i % 3 != 0, false, true)
			# 街尽头横着的楼也劈开
			wk.call("hit", p + Vector3.UP * 22.0, 6.0, 3.0, -dirv, true, true, true))
	Sfx.play("sword_gate_cut", 6.0, 0.6)
	Sfx.play("sword_cleave", 5.0, 0.6)
	Sfx.play("slam", 4.0, 0.6)
	Sfx.play("rock_break", 2.0, 0.5)
	Combat.hitstop(0.10, 0.0)
	if cam != null and engaged:
		cam.add_trauma(1.0)


# ====================================================================
# 演出镜头
# ====================================================================

## fn(第几秒) → [机位, 看哪, 视野]；sec 秒后还给玩家
func shot(fn: Callable, sec: float, t_in := 0.2, t_out := 0.5, hide := false) -> void:
	if not engaged:
		return
	_shot = fn
	_shot_t = 0.0
	_shot_len = sec
	_shot_in = maxf(t_in, 0.01)
	_shot_out = maxf(t_out, 0.01)
	field.get("mat").set_shader_parameter("near_k", 0.0)
	if hide:
		_ui_show(false)
		hud.visible = false


func _tick_cine(dt: float) -> void:
	if cam == null:
		return
	if not _shot.is_valid():
		if _cine > 0.0:
			_cine = 0.0
			cam.cine_k = 0.0
		return
	_shot_t += dt
	if _shot_t >= _shot_len or (player != null and player.dead):
		_shot = Callable()
		_ui_show(true)
		hud.visible = true
		field.get("mat").set_shader_parameter("near_k", 1.8)
		_cine = 0.0
		cam.cine_k = 0.0
		return
	var r: Array = _shot.call(_shot_t)
	var eye: Vector3 = r[0]
	eye.y = maxf(eye.y, _gy(eye.x, eye.z) + 0.35)
	var d := ((r[1] as Vector3) - eye).normalized()
	cam.cine_xf = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else dirv), eye)
	cam.cine_fov = float(r[2])
	var k := minf(_shot_t / _shot_in, (_shot_len - _shot_t) / _shot_out)
	k = clampf(k, 0.0, 1.0)
	_cine = k * k * (3.0 - 2.0 * k)
	cam.cine_k = _cine


## 演出时把主角的血条 / 技能栏这些收起来，完了原样放回去（只动自己收起来的那几层；Boss 血条那层不算）
func _ui_show(on: bool) -> void:
	if on:
		for c in _hidden:
			if is_instance_valid(c):
				c.visible = true
		_hidden.clear()
	elif _hidden.is_empty() and engaged and main != null:
		for n: Node in main.find_children("*", "CanvasLayer", true, false):
			var c := n as CanvasLayer
			if c.visible and c != hud and c.layer < 90:
				c.visible = false
				_hidden.append(c)


static func _sm(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


func _cam_intro(t: float) -> Array:
	var throne: Vector3 = field.get("throne")
	var side := dirv.cross(Vector3.UP).normalized()
	var pc := player.center()
	var head := throne + Vector3.UP * HEAD
	if t < T_GO - 0.02:
		# 站在主角身后：天突然裂开，有东西正从里面顶出来
		var u := _sm(0.3, 0.8, t)
		var v := _sm(T_TIP - 0.1, T_GO, t)
		var eye := pc - dirv * lerpf(8.5, 5.0, v) + side * lerpf(3.4, 2.2, v) + Vector3.DOWN * 0.5
		return [eye, (_kg + Vector3.UP * 16.0).lerp(_kt, u).lerp(_king_tip(), v * 0.7), lerpf(lerpf(66.0, 76.0, u), 50.0, v)]
	if t < T_HER - 0.42:
		# 落点跟前：它迎面砸下来
		var u := (t - T_GO) / (T_HER - T_GO)
		var b := _sm(T_HIT, T_HIT + 0.35, t)
		var eye := _kg - dirv * (30.0 + 7.0 * b + 3.0 * u) + side * 7.5 + Vector3.UP * (2.4 + 1.4 * b)
		return [eye, (_king_tip() - _kd * 18.0).lerp(_kg + Vector3.UP * 15.0, _sm(T_GO + 0.1, T_HIT + 0.1, t)), lerpf(84.0, 70.0, b)]
	if t < T_HER + 0.5:
		# 它从裂缝里落下来，踩在剑柄上
		var eye := _kg - dirv * 25.0 - side * 9.0 + Vector3.UP * 7.0
		var bp: Vector3 = (boss.call("aim_point") as Vector3) if (boss.get("_m") as Node3D).visible else _kt
		return [eye, bp.lerp(throne + Vector3.UP * 2.0, _sm(T_HER - 0.3, T_HER, t)), 62.0]
	if t < T_RAIN - 0.05:
		# 从剑柄底下摇上来，停在脸上
		var u := (t - T_HER - 0.5) / (T_RAIN - T_HER - 0.5)
		var a := lerpf(0.95, 0.42, _sm(0.0, 1.0, u))
		var r := lerpf(6.4, 2.3, _sm(0.1, 0.72, u)) * K
		var dn := lerpf(3.4, 0.5, _sm(0.0, 0.7, u)) * K
		var eye2 := head - dirv * cos(a) * r + side * sin(a) * r + Vector3.DOWN * dn
		return [eye2, head + Vector3.DOWN * lerpf(1.9, 0.0, _sm(0.0, 0.7, u)) + side * 0.5 * u, 44.0]
	if t < T_RAIN + 2.6:
		# 楼顶上空：万剑的影子砸进整座城，楼一栋一栋塌
		var u := (t - T_RAIN) / 2.6
		var eye0 := center - dirv * lerpf(120.0, 84.0, u) + side * lerpf(34.0, 6.0, u) + Vector3.UP * lerpf(176.0, 150.0, u)
		return [eye0, center + dirv * lerpf(330.0, 210.0, u) + Vector3.UP * lerpf(60.0, 0.0, _sm(0.1, 0.9, u)), 66.0]
	if t < T_DRAW - 0.1:
		# 回到街上：剑落到眼前
		var u := (t - T_RAIN - 2.6) / (T_DRAW - T_RAIN - 2.7)
		var eye := pc - dirv * lerpf(5.0, 7.5, u) + side * 2.4 + Vector3.DOWN * 0.5
		return [eye, throne + Vector3.DOWN * lerpf(4.0, 12.0, u), 72.0]
	if t < T_DRAW + 2.52:
		# 拔剑：低机位、剑柄下面往上看，举剑时拉开
		var u := (t - T_DRAW) / 2.52
		var r := lerpf(4.0, 6.4, _sm(0.3, 1.0, u)) * K
		var eye3 := head - dirv * r * 0.92 - side * r * 0.50 + Vector3.DOWN * lerpf(3.0, 4.6, u)
		return [eye3, head + Vector3.UP * lerpf(-1.4, 1.0, _sm(0.3, 0.9, u)), 52.0]
	# 一斩：切回主角身后，剑光顺着街劈过来
	var eye4 := pc - dirv * 8.5 - side * 3.6 + Vector3.UP * 0.9
	var at4 := center + dirv * 46.0 + side * 2.0 + Vector3.UP * lerpf(22.0, 5.0, _sm(T_DRAW + 3.0, T_DRAW + 4.0, t))
	return [eye4, at4, 70.0]


## 大招：它举剑、满街的剑拔地而起 → 上到楼顶看它们在天上汇成一柄 → 回到街上，看它朝自己钉下来
## 一、二阶段大招的开场一镜：1.5 秒，从主角肩后仰看它；过后镜头还给玩家
func grand_shot(k: int) -> void:
	var sd := dirv.cross(Vector3.UP).normalized()
	var c0 := player.center()
	shot(func(t: float) -> Array:
		var pc := player.center()
		var p: Vector3 = boss.call("aim_point")
		var d := BkBoss._flat(p - c0)
		if k == 0:
			var eye := pc - d * lerpf(9.0, 12.5, _sm(0.0, 1.6, t)) + sd * 3.2 + Vector3.UP * 0.2
			return [eye, p + Vector3.UP * lerpf(2.0, 17.0, _sm(0.3, 1.4, t)), lerpf(62.0, 80.0, _sm(0.2, 1.4, t))]
		if k == 2:
			# 天坠：从主角背后抬头，看大裂缝里那柄剑一点点出来；脚下的红圈也在画面里
			var e3 := Vector3(pc.x, center.y, pc.z) - dirv * 17.0 + sd * 5.0 + Vector3.UP * lerpf(5.0, 7.0, _sm(0.0, 1.6, t))
			return [e3, pc + dirv * 34.0 + Vector3.UP * lerpf(52.0, 22.0, _sm(0.9, 1.9, t)), 86.0]
		var eye2 := pc - d * lerpf(10.0, 13.0, _sm(0.0, 1.9, t)) + sd * 3.0 + Vector3.UP * 0.4
		return [eye2, p + Vector3.UP * lerpf(1.0, 20.0, _sm(0.9, 1.5, t)), lerpf(60.0, 82.0, _sm(0.9, 1.5, t))], [1.65, 2.0, 2.3][k], 0.2 if k < 2 else 0.3, 0.45, false)
	if cam != null:
		var d0 := BkBoss._flat((boss.call("aim_point") as Vector3) - c0) if k < 2 else dirv
		cam.snap(atan2(-d0.x, -d0.z), 0.08, cam.zoom)


func ult_shot(u: Node3D) -> void:
	var side := dirv.cross(Vector3.UP).normalized()
	var c0: Vector3 = boss.global_position
	shot(func(_t0: float) -> Array:
		var t := float(u.get("t"))                      # 跟着大招自己的进度走：卡一下也不会和画面错开
		var pc := player.center()
		if t < 1.25:
			var p: Vector3 = boss.call("aim_point")
			var b0 := BkBoss._flat(pc - c0)
			var eye0 := p + b0 * 9.5 + b0.cross(Vector3.UP) * 4.0 + Vector3.DOWN * 2.6
			return [eye0, p + Vector3.UP * lerpf(0.6, 3.5, _sm(0.3, 1.2, t)), 64.0]
		if t < 4.2:
			var k := (t - 1.25) / 2.95
			var eye1 := center - dirv * lerpf(120.0, 78.0, k) + side * lerpf(30.0, 12.0, k) + Vector3.UP * lerpf(168.0, 132.0, k)
			return [eye1, (u.get("hang") as Vector3) + Vector3.UP * lerpf(45.0, 88.0, _sm(0.1, 0.7, k)), 64.0]
		var eye := pc - dirv * 11.0 + side * 4.0 + Vector3.UP * 0.2
		return [eye, u.call("cur", lerpf(90.0, 36.0, _sm(4.45, 5.0, t))), 78.0], 6.1, 0.25, 0.7, true)
	if cam != null:
		cam.snap(atan2(-dirv.x, -dirv.z), 0.04, cam.zoom)


## 对斩：侧面看两个人和整柄剑
func clash_shot(c: Vector3, side: Vector3) -> void:
	var up := Vector3.UP
	var u: Node3D = boss.get("ult")
	shot(func(t0: float) -> Array:
		var t := float(u.get("_crack")) * 1.5         # 跟着巨剑裂开的进度走
		# 先贴在两个人侧面，再顺着剑身往后上方退，看它从柄一路碎到尖（街两边是楼，不能往侧面拉）
		var k := _sm(0.5, 2.0, t)
		return [c + side * lerpf(9.0, 10.0, k) - dirv * lerpf(3.0, 46.0, k) + up * lerpf(0.5, 13.0, k), c.lerp(c - dirv * 14.0 - up * 5.0, k), lerpf(54.0, 66.0, k)] if not _clash_over(t0) else _cam_fall(), 8.0, 0.06, 0.6, true)
	if cam != null:
		cam.snap(atan2(-dirv.x, -dirv.z), -0.8, cam.zoom)


## 巨剑碎完了没有；碎完再看 1.5 秒它摔下去就交还镜头
func _clash_over(t: float) -> bool:
	if int(boss.get("state")) == int(BkBoss.S.ULT):
		return false
	_shot_len = minf(_shot_len, t + 1.5)
	return true


## 剑碎了：站在主角肩后往下看，它正摔回街上 —— 追下去打
func _cam_fall() -> Array:
	var pc := player.center()
	var p: Vector3 = boss.call("aim_point")
	var d := BkBoss._flat(p - pc)
	return [pc - d * 5.0 + d.cross(Vector3.UP) * 1.6 + Vector3.UP * 3.6, pc.lerp(p, 0.6), 66.0]


## 击败：慢慢推到它脸上，看它化光
func die_shot() -> void:
	var a0 := randf_range(-0.4, 0.4)
	shot(func(t: float) -> Array:
		var p: Vector3 = boss.global_position
		var f: Vector3 = boss.call("_fwd")
		var s := f.cross(Vector3.UP)
		var r := lerpf(12.0, 6.2, _sm(0.6, 4.0, t))
		r = lerpf(r, 13.0, _sm(5.0, 7.0, t))
		var a := a0 + 0.55 + t * 0.05
		var eye := p + (f * cos(a) + s * sin(a)) * r + Vector3.UP * lerpf(2.8, 1.5, _sm(0.6, 4.0, t))
		return [eye, p + Vector3.UP * lerpf(2.2, 4.4, _sm(5.0, 7.0, t)), 44.0], 7.0, 0.5, 0.6, true)


# ====================================================================
# 天色
# ====================================================================

func _sky_mat() -> ShaderMaterial:
	var env: Environment = level.get("env") if level != null and is_instance_valid(level) else null
	return env.sky.sky_material as ShaderMaterial if env != null and env.sky != null else null


func stage(p: int) -> void:
	_stage = p
	if p == 1:
		shot(_cam_shift1, T_OPEN, 0.3, 0.6, true)
	if vd != null:
		vd.set("mood_to", 1.0 if p == 2 else 0.0)


# ====================================================================
# 空间消融：城 → 虚空
# ====================================================================

const T_MELT := 2.5                     # 转阶段第几秒开始化
const MELT := 3.1                       # 化多久
const T_OPEN := 9.0                     # 第几秒还给玩家


## 葬剑落进它手里的那一下：脚下的空间撑不住了
func melt() -> void:
	var p: Vector3 = boss.call("aim_point")
	Sfx.play("boss_td_hole_boom", 4.0, 0.6)
	Sfx.play("extract_dissolve", 3.0, 0.6)
	Sfx.play("brk_glass", 2.0, 0.4)
	SgFx.ripple(p, 60.0, 1.1, 0.06)
	vd.set("done", _melted)
	vd.call("begin", p, MELT)
	field_city.call("fade", 2.4)
	if cam != null:
		cam.add_trauma(0.6)


## 换过来了：门点亮，石柱从水里升起来，又一场剑雨落进水里
func _melted() -> void:
	if not bool(vd.get("inside")):
		return
	if is_instance_valid(_king):
		_king.visible = false
	field_city.visible = false          # 城里那一套（剑丛、登场砸下来的楼块）跟着城一起不见
	field = field_void
	boss.set("field", field)
	boss.set("in_void", true)
	field.call("set_hue", Color(0.80, 0.36, 1.0), true)
	field.call("rain")
	boss.call("find_slots", center)
	Sfx.play("sword_gate_gather", 4.0, 0.6)
	Sfx.play("slam", 2.0, 0.5)
	SgFx.ripple(boss.call("aim_point"), 50.0, 1.0, 0.05)
	if cam != null:
		cam.add_trauma(0.8)


## 直接到虚空里（试玩参数 / 自检）
func void_snap() -> void:
	if vd == null or bool(vd.get("inside")):
		return
	field_city.call("fade", 0.05)
	vd.call("swap")
	vd.set("rise", 1.0)
	vd.set("gate_k", 1.0)
	_melted()
	field.call("settled")


## 一 → 二：它升上去张开双臂，葬剑落进手里 → 从它脚下开始，城一圈一圈化没 → 光环门前的定场
func _cam_shift1(t: float) -> Array:
	var p: Vector3 = boss.call("aim_point")
	var pc := player.center()
	var side := dirv.cross(Vector3.UP).normalized()
	if t < T_MELT + 0.1:
		var back := BkBoss._flat(pc - p)
		var s := back.cross(Vector3.UP)
		var eye := p + back * lerpf(13.0, 8.6, _sm(0.4, 2.4, t)) + s * 2.8 + Vector3.DOWN * lerpf(4.2, 2.6, _sm(0.4, 2.4, t))
		return [eye, p + Vector3.UP * lerpf(0.5, 1.3, _sm(1.2, 2.4, t)), 58.0]
	if t < T_MELT + MELT:
		# 往后上方退，看整座城被吃掉
		var u := (t - T_MELT) / MELT
		var eye1 := p - dirv * lerpf(20.0, 34.0, _sm(0.0, 1.0, u)) + side * lerpf(9.0, 5.0, u) + Vector3.UP * lerpf(6.0, 13.0, _sm(0.0, 0.8, u))
		return [eye1, p + dirv * 30.0 + Vector3.UP * lerpf(-6.0, 5.0, u), lerpf(66.0, 74.0, u)]
	# 贴着水面、站在主角背后：一个小小的人影，对面是它和那道门（参考图一）
	var u2 := (t - T_MELT - MELT) / (T_OPEN - T_MELT - MELT)
	var eye2 := Vector3(pc.x, center.y, pc.z) - dirv * lerpf(11.0, 8.5, _sm(0.0, 1.0, u2)) + side * lerpf(3.6, 2.6, u2) + Vector3.UP * 0.8
	return [eye2, eye2 + dirv * 30.0 + Vector3.UP * lerpf(10.0, 7.5, u2) - side * 1.5, 70.0]


func _goal(k: String, sky: bool) -> Color:
	if _stage < 0:
		return (_sky0n if sky else _cel0n)[k]
	return ((SKY if sky else CEL)[_stage] as Dictionary)[k]


func _tick_tint(dt: float) -> void:
	var sm := _sky_mat()
	if sm == null:
		return
	var cel: Dictionary = level.get("cel")
	if _sky0n.is_empty():
		if _stage < 0:
			return
		for k: String in SKY[0]:
			var v: Variant = sm.get_shader_parameter(k)
			if v == null:
				v = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), k)
			var c := Color.WHITE
			if v is Vector3:
				c = Color((v as Vector3).x, (v as Vector3).y, (v as Vector3).z)
			elif v is Color:
				c = v
			_sky0n[k] = c
			_sky_cur[k] = c
		for k: String in CEL[0]:
			_cel0n[k] = cel[k]
			_cel_cur[k] = cel[k]
	# 天空一改参数就要重算一遍环境光，一秒只改十来次
	_sky_t += dt
	if _sky_t < 0.08:
		return
	var e := 1.0 - exp(-(4.5 if _st < 4.0 else 1.7) * _sky_t)
	_sky_t = 0.0
	var moved := 0.0
	for k: String in _sky_cur:
		var c: Color = _sky_cur[k]
		var g := _goal(k, true)
		moved = maxf(moved, absf(c.r - g.r) + absf(c.g - g.g) + absf(c.b - g.b))
	if moved < 0.004:
		return
	for k: String in _sky_cur:
		_sky_cur[k] = (_sky_cur[k] as Color).lerp(_goal(k, true), e)
	for k: String in _cel_cur:
		_cel_cur[k] = (_cel_cur[k] as Color).lerp(_goal(k, false), e)
	_sky_put(sm, cel)


func _sky_put(sm: ShaderMaterial, cel: Dictionary) -> void:
	for k: String in _sky_cur:
		var c: Color = _sky_cur[k]
		sm.set_shader_parameter(k, Vector3(c.r, c.g, c.b))
	for k: String in _cel_cur:
		cel[k] = _cel_cur[k]


func _sky_snap(p: int) -> void:
	_stage = p
	var sm := _sky_mat()
	if sm == null or _sky0n.is_empty():
		return
	for k: String in _sky_cur:
		_sky_cur[k] = _goal(k, true)
	for k: String in _cel_cur:
		_cel_cur[k] = _goal(k, false)
	_sky_put(sm, level.get("cel"))


# ====================================================================
# 收场
# ====================================================================

func _on_won() -> void:
	stage(-1)
	if vd != null and bool(vd.get("inside")):
		# 它散了，城一圈一圈长回来
		field.call("fade", 1.6)
		field = field_city
		field_city.visible = true
		vd.set("done", Callable())
		vd.call("leave", player.global_position, 3.6)
		Sfx.play("portal", 3.0, 0.7)


func _on_retreat(_why: String) -> void:
	stage(-1)
	if vd != null:
		vd.call("drop")
	if field_void != null and float(field_void.get("clk")) >= 0.0:
		field_void.call("fade", 0.6)
	field = field_city
	field_city.visible = true
	if is_instance_valid(_king):
		_king.visible = false
	_shot = Callable()
	_ui_show(true)
	hud.visible = true
	field.call("fade", 2.5)
