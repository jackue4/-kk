extends SceneTree
## 化龙果实特效小样（DragonFx / dragon_breath）：不起主场景，搭一块亮石地 + 天空 + 一个方块人做参照，挨个放每种特效、按时间连拍。
## 用法：python -I _tasks/trailer/run_hidden.py . <日志> --resolution 1280x720 -s res://_tasks/fruit/fx_gallery.gd -- --dfx=breath,abreath,...
##       兼容渲染器：在 -s 前面加 --rendering-method gl_compatibility；手机档数量：-- 后面加 --lite；暗天空：--dark
## 名字：breath abreath breath_side breath_sky claw aclaw tail atail roar aroar transform atransform charge acharge dive adive
##       （all = 全部）。图在 _shots/preview/dfx_<名字>_<n>[_gl][_lite][_dark].jpg
## 测试脚本：故意不写 class_name。

const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")

const ALL := ["breath", "abreath", "breath_side", "breath_sky", "claw", "aclaw", "tail", "atail", "roar", "aroar",
		"transform", "atransform", "charge", "acharge", "dive", "adive", "inhale", "shed", "warm"]

var fx: Node3D
var cam: Camera3D
var hero: Node3D
var suffix := ""
var dark := false
var t0 := 0
var serp: Node3D


func _init() -> void:
	var names: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dfx="):
			for n: String in a.substr(6).split(","):
				if n == "all":
					names.append_array(ALL)
				elif n != "":
					names.append(n)
		elif a == "--lite":
			Vfx.lite = true
		elif a == "--dark":
			dark = true
	if names.is_empty():
		names = ALL.duplicate()
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	suffix = ("_gl" if gl else "") + ("_lite" if Vfx.lite else "") + ("_dark" if dark else "")
	_stage()
	_run.call_deferred(names)


func _stage() -> void:
	var world := Node3D.new()
	get_root().add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	if dark:
		sm.sky_top_color = Color(0.03, 0.04, 0.1)
		sm.sky_horizon_color = Color(0.12, 0.1, 0.2)
		sm.ground_bottom_color = Color(0.05, 0.05, 0.08)
		sm.ground_horizon_color = Color(0.12, 0.1, 0.2)
	else:
		sm.sky_top_color = Color(0.36, 0.56, 0.86)
		sm.sky_horizon_color = Color(0.78, 0.84, 0.92)
		sm.ground_horizon_color = Color(0.78, 0.84, 0.92)
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.4 if dark else 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.25 if dark else 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	# 试剑台那种浅色石地：一格一格的方砖（亮地面上特效要读得出来）
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120.0, 120.0)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.3, 0.34) if dark else Color(0.86, 0.84, 0.79)
	fm.roughness = 0.9
	floor.material_override = fm
	world.add_child(floor)
	var tiles := MeshInstance3D.new()
	var tm := PlaneMesh.new()
	tm.size = Vector2(120.0, 120.0)
	tiles.mesh = tm
	var gm := ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = "shader_type spatial; render_mode unshaded, blend_mix, depth_draw_never;\nvoid fragment(){ vec2 w = UV * 60.0; vec2 f = abs(fract(w) - 0.5); float l = step(0.47, max(f.x, f.y)); ALBEDO = vec3(0.2); ALPHA = l * 0.25; }"
	gm.shader = gs
	tiles.material_override = gm
	world.add_child(tiles)
	tiles.position.y = 0.01
	# 几根方柱做远近参照
	for i in 6:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 3.0 + float(i % 3), 1.2)
		b.mesh = bm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.7, 0.68, 0.62)
		b.material_override = mm
		world.add_child(b)
		b.position = Vector3(-14.0 + 5.6 * float(i), bm.size.y * 0.5, -26.0)
	hero = _block_man(Color(0.25, 0.45, 0.8))
	world.add_child(hero)
	fx = Node3D.new()
	get_root().add_child(fx)
	Vfx.root = fx
	cam = Camera3D.new()
	world.add_child(cam)
	cam.fov = 62.0
	cam.make_current()


func _block_man(c: Color) -> Node3D:
	var n := Node3D.new()
	var parts := [[Vector3(0.0, 1.05, 0.0), Vector3(0.62, 0.8, 0.36), c], [Vector3(0.0, 1.72, 0.0), Vector3(0.5, 0.5, 0.5), Color(0.95, 0.82, 0.7)],
			[Vector3(-0.16, 0.33, 0.0), Vector3(0.26, 0.66, 0.3), c.darkened(0.3)], [Vector3(0.16, 0.33, 0.0), Vector3(0.26, 0.66, 0.3), c.darkened(0.3)],
			[Vector3(-0.44, 1.1, 0.0), Vector3(0.22, 0.7, 0.24), c.lightened(0.1)], [Vector3(0.44, 1.1, 0.0), Vector3(0.22, 0.7, 0.24), c.lightened(0.1)]]
	for p: Array in parts:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		b.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = p[2]
		b.material_override = m
		n.add_child(b)
		b.position = p[0]
	return n


func _look(eye: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(eye, at)


func _now() -> float:
	return float(Time.get_ticks_msec() - t0) / 1000.0


func _clear() -> void:
	for c in fx.get_children():
		c.queue_free()
	Vfx.warp_k = 0.0


func _run(names: Array) -> void:
	for i in 10:
		await process_frame
	for nm: String in names:
		await _one(nm)
		_clear()
		for i in 8:
			await process_frame
	print("[dfx] done")
	quit()


func _shoot(nm: String, idx: int) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	var path := "res://_shots/preview/dfx_%s_%d%s.jpg" % [nm, idx, suffix]
	img.save_jpg(path, 0.88)
	print("[shot] ", path, " t=", snappedf(_now(), 0.01))


## 放一种特效，按 times（秒）连拍
func _one(nm: String) -> void:
	var aw := nm.begins_with("a") and nm != "abc"
	var base := nm.substr(1) if aw else nm
	hero.visible = true
	hero.position = Vector3.ZERO
	hero.rotation = Vector3.ZERO
	var times: Array = [0.05, 0.15, 0.3, 0.5, 0.75, 1.0, 1.4]
	var start := Callable()
	var per_frame := Callable()
	match base:
		"breath", "breath_side", "breath_sky":
			var dur := 1.5 if aw else 1.0
			var reach := 28.0 if aw else 18.0
			var width := 2.2 if aw else 1.6
			var sky_up := base == "breath_sky"
			if base == "breath_side":
				_look(Vector3(13.0, 3.0, -7.0), Vector3(0.0, 1.0, -8.0))
			elif sky_up:
				_look(Vector3(2.0, 1.6, 5.0), Vector3(0.0, 5.0, -8.0))
			else:
				_look(Vector3(2.2, 3.4, 6.0), Vector3(0.0, 1.0, -7.0))
			times = [0.08, 0.2, 0.4, 0.6, 0.85, 1.1, 1.45, 1.8, 2.3]
			start = func() -> void:
				var st := Time.get_ticks_msec()
				var mouth := func() -> Vector3: return Vector3(0.0, 1.7, -0.4)
				var dirf := func() -> Vector3:
					var tt := float(Time.get_ticks_msec() - st) / 1000.0
					var d := Vector3(sin(tt * 1.6) * 0.35, 0.3 if sky_up else -0.13, -1.0)
					return d.normalized()
				var nd: Node3D = DragonFx.breath(mouth, dirf, aw, dur, reach, width)
				nd.set("floor_fn", func(_x: float, _z: float) -> float: return 0.0)
		"claw":
			_look(Vector3(2.5, 2.4, 4.2), Vector3(0.0, 1.2, -2.5))
			times = [0.03, 0.08, 0.14, 0.22, 0.32, 0.5]
			start = func() -> void:
				DragonFx.claw(Vector3(0.0, 1.2, -1.0), Vector3(0.0, 0.0, -1.0), Vector3(1.0, -0.7, 0.0), aw, 1.0)
				var tw := fx.create_tween()
				tw.tween_interval(0.06)
				tw.tween_callback(DragonFx.claw_hit.bind(Vector3(0.0, 1.2, -3.6), Vector3(0.0, 0.0, -1.0), aw, aw))
		"tail":
			_look(Vector3(0.0, 8.0, 13.0), Vector3(0.0, 0.0, -1.0))
			times = [0.05, 0.12, 0.2, 0.3, 0.42, 0.6, 0.9]
			start = func() -> void:
				DragonFx.tail_sweep(Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 10.0 if aw else 7.0, aw, 360.0)
		"roar":
			_look(Vector3(5.0, 2.6, 5.0), Vector3(0.0, 1.6, -6.0))
			times = [0.03, 0.1, 0.18, 0.28, 0.4, 0.6]
			start = func() -> void:
				DragonFx.roar(Vector3(0.0, 1.7, -0.4), Vector3(0.0, 0.0, -1.0), aw, 1.3 if aw else 1.0)
		"transform":
			_look(Vector3(1.5, 2.2, 5.5), Vector3(0.0, 1.4, 0.0))
			times = [0.03, 0.1, 0.18, 0.28, 0.4, 0.6]
			start = func() -> void:
				DragonFx.transform_burst(Vector3(0.0, 1.0, 0.0), aw)
		"charge":
			_look(Vector3(-3.0, 3.2, 3.0), Vector3(2.0, 3.0, -9.0))
			times = [0.2, 0.4, 0.6, 0.8, 1.0, 1.3]
			var real := ResourceLoader.exists("res://scripts/heroes/dragon_body.gd")
			if real:
				serp = (load("res://scripts/heroes/dragon_body.gd") as GDScript).call("make_serpent", 10.0)
				fx.add_child(serp)
				serp.call("set_look", aw, 0.0 if aw else 0.35)
				serp.call("reset", Vector3(-22.0, 3.0, -9.0), Vector3.RIGHT)
			else:
				serp = _fake_serpent(Color(1.0, 0.75, 0.3) if aw else Color(0.4, 0.6, 1.0))
				fx.add_child(serp)
			var st := {"t": 0.0}
			per_frame = func(dt: float) -> void:
				if not is_instance_valid(serp):
					return
				st["t"] = float(st["t"]) + dt
				var tt: float = st["t"]
				var hp := Vector3(-22.0 + 30.0 * tt, 3.0 + sin(tt * 5.0) * 0.8, -9.0 + sin(tt * 3.0) * 2.0)
				if real:
					serp.call("drive", hp, Vector3.UP)
				else:
					serp.global_position = hp
					serp.look_at(hp + Vector3(1.0, cos(tt * 5.0) * 0.12, cos(tt * 3.0) * 0.18), Vector3.UP)
			per_frame.call(0.0)
			start = func() -> void:
				DragonFx.charge_trail(serp, aw)
		"inhale":
			_look(Vector3(1.5, 2.2, 5.5), Vector3(0.0, 1.4, -2.0))
			times = [0.05, 0.12, 0.2, 0.3]
			start = func() -> void:
				DragonFx.inhale(Vector3(0.0, 1.7, -0.4), Vector3(0.0, 0.0, -1.0), aw)
		"shed":
			_look(Vector3(1.5, 2.2, 5.5), Vector3(0.0, 1.4, 0.0))
			times = [0.05, 0.15, 0.3]
			start = func() -> void:
				DragonFx.shed(Vector3(0.0, 1.0, 0.0), aw)
		"warm":
			_look(Vector3(0.0, 1.2, 4.0), Vector3(0.0, 1.0, 0.0))
			times = [0.1]
			start = func() -> void:
				var i := 0
				for n: Variant in DragonFx.warm_nodes():
					fx.add_child(n)
					(n as Node3D).position = Vector3(-1.5 + 1.0 * float(i), 1.0, 0.0)
					i += 1
				print("[dfx] warm_nodes ", i)
		"dive":
			_look(Vector3(0.0, 7.0, 12.0), Vector3(0.0, 1.0, -6.0))
			hero.visible = false
			times = [0.03, 0.1, 0.2, 0.32, 0.5, 0.8, 1.2, 1.7]
			start = func() -> void:
				DragonFx.dive_impact(Vector3(0.0, 0.0, -6.0), aw, 1.0)
		_:
			print("[dfx] 不认识 ", nm)
			return
	await process_frame
	await process_frame
	t0 = Time.get_ticks_msec()
	start.call()
	var k := 0
	var last := Time.get_ticks_msec()
	while k < times.size():
		await process_frame
		var now := Time.get_ticks_msec()
		if per_frame.is_valid():
			per_frame.call(float(now - last) / 1000.0)
		last = now
		if _now() >= float(times[k]):
			await _shoot(nm, k)
			k += 1
	if is_instance_valid(serp):
		serp.queue_free()


## 没有神龙模型时的替身：一串方块（没有 body_point，charge_trail 走按位置 + body_ghost 那条路）
func _fake_serpent(c: Color) -> Node3D:
	var n := Node3D.new()
	for i in 8:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := 1.2 - 0.1 * float(i)
		bm.size = Vector3(s, s, 1.4)
		b.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = c.lerp(Color.WHITE, 0.1 * float(i % 2))
		b.material_override = m
		n.add_child(b)
		b.position = Vector3(0.0, 0.0, 1.3 * float(i))
	return n
