extends SceneTree
## NovaFx 特效小样：不进游戏，单独在一块照着东京铁塔关配的场子（线性色调映射 + 泛光 0.8 / 阈值 1 / 滤色、紫灰地面、夜空底色）上
## 把每个效果按时间拍一排，几秒出图。调特效先在这里调，别每次跑整场 Boss。
## 用法（在 游戏源码/ 下）：
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/nv_lab -s res://_tasks/nova_fx/lab.gd -- --fx=explosion,ring [--tag=a] [--day] [--close]
##   网页档再加 --rendering-method gl_compatibility（放在 -s 前面）、--tag=gl
## 输出 _shots/preview/nv_lab_<tag><效果>.jpg（一张联系表：从左到右、从上到下是时间）。
## --day = 亮底（白天的地面 + 亮天），看叠在亮背景上发不发灰；--close = 近机位。

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Nvc := preload("res://scripts/nova_fx/nvc.gd")

var world: Node3D
var cam: Camera3D
var tag := ""
var day := false
var close := false
var W := 1280
var H := 720


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return def


func _wait_until(t: float) -> void:
	while Nv.now < t:
		await process_frame


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


## 从现在起按 times（秒，相对现在）各拍一张，拼成 cols 列的联系表
func _film(name: String, times: Array, cols := 4, cell_w := 640) -> void:
	var t0 := Nv.now
	var cell_h := int(float(cell_w) * float(H) / float(W))
	var rows := int(ceil(float(times.size()) / float(cols)))
	var sheet := Image.create(cell_w * cols, cell_h * rows, false, Image.FORMAT_RGB8)
	for i in times.size():
		await _wait_until(t0 + float(times[i]))
		var img: Image = await _grab()
		img.resize(cell_w, cell_h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, cell_w, cell_h), Vector2i((i % cols) * cell_w, (i / cols) * cell_h))
	sheet.save_jpg("res://_shots/preview/nv_lab_%s%s.jpg" % [tag, name], 0.9)
	print("[nv_lab] ", name)


func _look(eye: Vector3, to: Vector3, fov := 60.0) -> void:
	cam.position = eye
	cam.look_at(to, Vector3.UP)
	cam.fov = fov


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	root.get_window().size = Vector2i(W, H)
	tag = _arg("tag")
	if tag != "":
		tag += "_"
	day = OS.get_cmdline_user_args().has("--day")
	close = OS.get_cmdline_user_args().has("--close")
	world = Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.72, 0.95) if day else Color(0.13, 0.07, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 1 and i <= 5 else 0.0)
	we.environment = env
	world.add_child(we)
	cam = Camera3D.new()
	cam.far = 4000.0
	world.add_child(cam)
	cam.make_current()
	# 地面：照关卡的紫灰（白天档更亮），画几道格线当尺子（每 10 米一道）
	var gm := ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = "shader_type spatial;\nrender_mode unshaded;\nuniform vec3 a : source_color;\nuniform vec3 b : source_color;\nvarying vec3 wp;\nvoid vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\nvoid fragment(){ vec2 g = abs(fract(wp.xz / 10.0) - 0.5); float l = step(0.49, max(g.x, g.y)); ALBEDO = mix(a, b, l * 0.5 + 0.12 * step(0.5, fract((floor(wp.x / 10.0) + floor(wp.z / 10.0)) * 0.5))); }"
	gm.shader = gs
	gm.set_shader_parameter("a", Color(0.78, 0.74, 0.86) if day else Color(0.42, 0.34, 0.62))
	gm.set_shader_parameter("b", Color(0.6, 0.56, 0.72) if day else Color(0.3, 0.24, 0.5))
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(600.0, 600.0)
	ground.mesh = pm
	ground.material_override = gm
	world.add_child(ground)
	# 几栋楼当背景（看火叠在亮楼 / 暗楼前面的样子）
	for i in 7:
		var bx := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(14.0, 16.0 + 9.0 * float(i % 3), 14.0)
		bx.mesh = bm
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.albedo_color = [Color(0.25, 0.2, 0.45), Color(0.85, 0.5, 0.4), Color(0.16, 0.14, 0.3)][i % 3]
		bx.material_override = sm
		world.add_child(bx)
		bx.position = Vector3(-66.0 + 22.0 * float(i), bm.size.y * 0.5, -58.0)
	Nv.setup(world, false)
	Nvc.ensure(world, false)
	for _i in 6:
		await process_frame
	var list := _arg("fx", "explosion").split(",")
	for fx: String in list:
		# 玩家机位：人在特效前 26 米、镜头在人身后 20 米高 7 米（= 离特效 46 米）；--close = 离 16 米
		if close:
			_look(Vector3(0.0, 4.0, 16.0), Vector3(0.0, 3.0, 0.0))
		else:
			_look(Vector3(0.0, 9.0, 40.0), Vector3(0.0, 5.0, 0.0))
		if has_method("_fx_" + fx):
			await call("_fx_" + fx)
		else:
			print("[nv_lab] 没有这个效果: ", fx)
		await _wait_until(Nv.now + 0.4)
	Nv.clear()
	quit()


# ---------- 各个效果 ----------

func _fx_explosion() -> void:
	Nv.explosion(Vector3(0.0, 0.0, 0.0), 6.0, true)
	await _film("explosion", [0.03, 0.1, 0.2, 0.32, 0.46, 0.62, 0.85, 1.2])


func _fx_airburst() -> void:
	Nv.explosion(Vector3(0.0, 10.0, 0.0), 5.0, false)
	await _film("airburst", [0.03, 0.1, 0.2, 0.32, 0.46, 0.62, 0.85, 1.2])


func _fx_parts() -> void:
	# 每种粒子摆一排，看单颗长什么样（寿命拉长、不动）
	var names := [Nv.GLOW, Nv.SPARK, Nv.FLAME, Nv.SMOKE, Nv.SHARD, Nv.STAR, Nv.EMBER, Nv.TONGUE]
	_look(Vector3(0.0, 5.0, 26.0), Vector3(0.0, 5.0, 0.0))
	for i in names.size():
		var x := -17.5 + 5.0 * float(i)
		for j in 3:
			var tp: int = names[i]
			var v := Vector3.ZERO
			var st := 0.0
			if tp == Nv.SPARK or tp == Nv.TONGUE:
				v = Vector3(0.0, 3.0, 0.0)
				st = 3.0
			Nv.emit(tp, Vector3(x, 2.0 + 3.2 * float(j), 0.0), v, 1.6, 3.0, 3.0, 0.3 + 0.35 * float(j), 0.0, 0.0, st)
	await _film("parts", [0.1, 0.5, 0.9, 1.3], 2, 1280)


func _fx_ring() -> void:
	Nv.ring(Vector3.ZERO, 3.0, 26.0, 0.9, 7.0)
	await _film("ring", [0.05, 0.15, 0.3, 0.45, 0.6, 0.75, 0.85, 0.95])


func _fx_wave() -> void:
	Nv.wave(Vector3.ZERO, 6.0, 38.0, 3.6, 1.15)
	await _film("wave", [0.05, 0.2, 0.4, 0.6, 0.8, 0.95, 1.05, 1.12])


func _fx_airwave() -> void:
	Nv.wave(Vector3(0.0, 9.0, 0.0), 8.0, 30.0, 3.0, 0.8, {"air": true, "vis": 2.0})
	await _film("airwave", [0.05, 0.2, 0.4, 0.6])


func _fx_line() -> void:
	Nv.line(Vector3(-24.0, 12.0, 0.0), Vector3(20.0, 0.5, 6.0), 1.0, 0.4, 0.3)
	Nv.line(Vector3(-24.0, 12.0, 0.0), Vector3(24.0, 0.5, -8.0), 1.0, 0.22, 0.3)
	await _film("line", [0.15, 0.4, 0.7, 0.95])


func _fx_claw() -> void:
	Nv.claw(Vector3(0.0, 8.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(1.0, -0.6, 0.0), 11.0)
	Nv.claw(Vector3(-22.0, 6.0, 0.0), Vector3(0.3, 0.0, 1.0), Vector3(-1.0, -0.2, 0.0), 6.0)
	await _film("claw", [0.04, 0.09, 0.14, 0.2, 0.28, 0.36, 0.44, 0.5])


func _fx_bolt() -> void:
	var bs: Array = []
	for i in 5:
		var b := Nv.bolt(6.5, 0.32)
		b.scale = Vector3(1.6, 1.6, 1.8)
		bs.append(b)
	Nv.run(1.2, func(_nd: Node3D, t: float, _dt: float) -> void:
		for i in bs.size():
			var b := bs[i] as Node3D
			var d := Vector3(1.0, -0.25, 0.3 * float(i - 2)).normalized()
			b.global_basis = Basis.looking_at(d, Vector3.UP).scaled(Vector3(1.6, 1.6, 1.8))
			b.global_position = Vector3(-30.0, 14.0, 0.0) + d * minf(t * 60.0, 44.0))
	await _film("bolt", [0.1, 0.3, 0.5, 0.7, 0.9, 1.1, 1.15, 1.18])
	for b: Node in bs:
		b.queue_free()


func _fx_wall() -> void:
	var n := Nv.wall(Vector3.ZERO, 14.0, 9.0, 2.4, {"solid": 0.4})
	await _film("wall", [0.05, 0.15, 0.4, 0.9, 1.4, 1.8, 2.1, 2.3])
	if is_instance_valid(n):
		n.queue_free()


func _fx_flare() -> void:
	Nv.flare(Vector3(-12.0, 6.0, 0.0), 8.0, 0.5)
	Nv.flare(Vector3(12.0, 6.0, 0.0), 6.0, -1.0, {"hold": true, "ring": 0.0})
	await _film("flare", [0.03, 0.12, 0.25, 0.4])


func _fx_sigil() -> void:
	Nv.sigil(Vector3(-14.0, 0.0, 6.0), 12.0, 1.6)
	Nv.sigil(Vector3(15.0, 0.0, 0.0), 6.0, 1.6)
	Nv.sigil(Vector3(4.0, 0.0, 22.0), 4.0, 1.6, {"kind": 1})
	Nv.sigil(Vector3(-4.0, 0.0, -24.0), 22.0, 1.6, {"kind": 2})
	await _film("sigil", [0.08, 0.3, 0.7, 1.1, 1.45, 1.58, 1.62, 1.68])


func _fx_sigil_top() -> void:
	_look(Vector3(0.0, 30.0, 6.0), Vector3(0.0, 0.0, 0.0))
	Nv.sigil(Vector3(0.0, 0.0, 0.0), 12.0, 1.6)
	await _film("sigil_top", [0.1, 0.5, 1.0, 1.5], 2, 1280)


func _fx_warn() -> void:
	Nv.warn_cyl(Vector3.ZERO, 16.0, 0.0, 14.0, 1.4)
	await _film("warn", [0.1, 0.5, 0.9, 1.3])


func _fx_beam() -> void:
	var a := Vector3(-34.0, 14.0, -6.0)
	var st := {"t": 0.0}
	var n := Nv.beam(func() -> Vector3: return a, func() -> Vector3: return Vector3(30.0, 1.0, 4.0), 2.2, 1.8)
	await _film("beam", [0.04, 0.12, 0.4, 0.9, 1.4, 1.6, 1.7, 1.78])
	if is_instance_valid(n):
		n.queue_free()


func _fx_pillar() -> void:
	Nv.pillar(Vector3(0.0, 0.0, 0.0), 3.5, 160.0)
	await _film("pillar", [0.02, 0.08, 0.16, 0.26, 0.36, 0.46, 0.56, 0.8])


func _fx_crack() -> void:
	var c := Nv.crack(Vector3(-28.0, 0.0, 4.0), Vector3(1.0, 0.0, -0.1), 56.0, 6.0, 2.4)
	var cw: WeakRef = weakref(c)
	Nv.run(2.4, func(_nd: Node3D, t: float, _dt: float) -> void:
		var cc := cw.get_ref() as Node3D
		if cc != null:
			cc.set_meta("reach", clampf(t / 0.7, 0.0, 1.0))
			cc.set_meta("heat", 1.0 if t < 1.5 else maxf(1.0 - (t - 1.5) / 0.8, 0.03)))
	await _film("crack", [0.1, 0.3, 0.5, 0.8, 1.3, 1.8, 2.1, 2.3])


func _fx_burn() -> void:
	Nv.burn_disc(Vector3(-13.0, 0.0, 4.0), 7.0, 3.0)
	Nv.burn_strip(Vector3(4.0, 0.0, 10.0), Vector3(30.0, 0.0, -12.0), 8.0, 3.0)
	await _film("burn", [0.15, 0.5, 1.0, 1.6, 2.2, 2.6, 2.8, 2.95])


func _fx_slash() -> void:
	# 三道竖爪（从上往下抓）+ 一道横扫
	for i in 3:
		var b := Basis(Vector3.UP, -0.5) * Basis(Vector3.FORWARD, PI * 0.5 - 0.5) * Basis(Vector3.UP, 0.0)
		Nv.slash(Vector3(-16.0 + 3.4 * float(i), 1.0, float(i) * 1.5), b, 10.0, 2.0, 0.14, 0.35, 0.4)
	Nv.slash(Vector3(14.0, 3.0, 0.0), Basis.IDENTITY, 14.0, TAU * 0.8, 0.3, 0.4, 0.34)
	await _film("slash", [0.04, 0.1, 0.16, 0.24, 0.32, 0.42, 0.52, 0.62])


func _fx_fireball() -> void:
	var a := Vector3(-36.0, 26.0, -4.0)
	var b := Vector3(22.0, 0.5, 6.0)
	var n := Nv.fireball(1.8, a)
	var nw: WeakRef = weakref(n)
	Nv.run(1.0, func(_nd: Node3D, t: float, _dt: float) -> void:
		var f := nw.get_ref() as Node3D
		if f == null:
			return
		var u := clampf(t / 0.9, 0.0, 1.0)
		f.global_position = a.lerp(b, u) + Vector3.UP * sin(u * PI) * 8.0
		if u >= 1.0:
			Nv.explosion(b, 5.0, true)
			f.queue_free())
	await _film("fireball", [0.1, 0.3, 0.5, 0.7, 0.88, 0.96, 1.1, 1.4])


func _fx_gather() -> void:
	Nv.gather(Vector3(0.0, 8.0, 0.0), 14.0, 1.2)
	await _film("gather", [0.2, 0.5, 0.8, 1.1])


# ---------- 漫画风（NovaComic，nvc.gd）----------

func _c_pal() -> Dictionary:
	return Nvc.PAL_GOLD if OS.get_cmdline_user_args().has("--gold") else {}


## 飞矛：从左飞到右（侧面看），沿路留墨池 / 火丝 / 方块
func _fx_c_lance() -> void:
	_look(Vector3(0.0, 5.0, 24.0), Vector3(0.0, 3.0, 0.0))
	var pl := _c_pal()
	var ln := Nvc.lance(14.0, 1.5, {"pal": pl, "white": 0.7, "ground": func(_p: Vector3) -> float: return 0.0})
	var st := {"x": -34.0}
	var mover := Nvc.run(1.3, func(_nd: Node3D, _t: float, dt: float) -> void:
		st["x"] = float(st["x"]) + 60.0 * dt
		Nvc.aim(ln, Vector3(float(st["x"]), 3.0, 0.0), Vector3.RIGHT))
	mover.tree_exiting.connect(func() -> void: Nvc.lance_end(ln))
	await _film("c_lance", [0.12, 0.3, 0.5, 0.7, 0.9, 1.1, 1.36, 1.5], 4)


## 飞矛定格：停在画面正中，近看锥身里的层次
func _fx_c_lance_still() -> void:
	_look(Vector3(0.0, 4.0, 15.0), Vector3(0.0, 3.0, 0.0))
	var ln := Nvc.lance(16.0, 1.7, {"pal": _c_pal(), "white": 0.7})
	Nvc.aim(ln, Vector3(8.0, 3.0, 0.0), Vector3.RIGHT)
	await _film("c_lance_still", [0.2, 0.3, 0.45, 0.6], 2, 1280)
	Nvc.lance_end(ln)
	await _film("c_lance_dis", [0.05, 0.12, 0.2, 0.28], 4)


func _fx_c_burst() -> void:
	_look(Vector3(0.0, 4.0, 15.0), Vector3(0.0, 3.0, 0.0))
	_look(Vector3(0.0, 3.5, 9.0), Vector3(0.0, 3.0, 0.0))
	Nvc.hit(Vector3(0.0, 3.0, 0.0), Vector3.RIGHT, 2.4, _c_pal())
	Nvc.hit(Vector3(-6.0, 2.5, -2.0), Vector3.RIGHT, 1.8, _c_pal())
	await _film("c_burst", [0.02, 0.07, 0.13, 0.2, 0.27, 0.4, 0.7, 1.0], 4)


func _fx_c_stars() -> void:
	_look(Vector3(0.0, 4.0, 15.0), Vector3(0.0, 3.0, 0.0))
	var pl := _c_pal()
	Nvc.glint(Vector3(-9.0, 4.0, 0.0), 2.4, 0.8, {"pal": pl})
	Nvc.ink_star(Vector3(-3.0, 4.0, 0.0), 3.0, 0.8, {"pal": pl})
	Nvc.cross(Vector3(3.0, 4.0, 0.0), 4.0, 0.8, {"pal": pl})
	Nvc.halo(Vector3(9.0, 4.0, 0.0), 8.0, 0.8, 1.0, {"pal": pl})
	Nvc.cubes(Vector3(-6.0, 2.0, 2.0), 14, 6.0, 0.22)
	Nvc.stars(Vector3(0.0, 1.5, 2.0), 2.0, 8, 0.6, 0.9)
	Nvc.dots(Vector3(6.0, 2.0, 2.0), 12, 6.0)
	Nvc.dashes(Vector3(0.0, 6.5, 0.0), 20, 20.0)
	Nvc.bolt(Vector3(-11.0, 7.5, 0.0), Vector3(-4.0, 6.5, 0.0), 0.08, 0.8)
	Nvc.bolt(Vector3(4.0, 7.5, 0.0), Vector3(11.0, 6.5, 0.0), 0.08, 0.8, {"ink": true})
	await _film("c_stars", [0.05, 0.15, 0.3, 0.5], 2, 1280)


func _fx_c_ground() -> void:
	_look(Vector3(0.0, 9.0, 18.0), Vector3(0.0, 0.5, 0.0))
	var pl := _c_pal()
	Nvc.pool(Vector3(-7.0, 0.0, 0.0), 4.0, 2.0, Vector3.ZERO, 0.0, {"pal": pl})
	Nvc.pool(Vector3(6.0, 0.0, 3.0), 2.0, 2.0, Vector3.RIGHT, 12.0, {"pal": pl})
	for i in 5:
		Nvc.wisp(Vector3(-2.0 + float(i) * 2.0, 0.0, -2.0), Vector3(-3.0 + float(i) * 3.0, 0.0, -9.0), 2.4, 1.6, {"pal": pl})
		Nvc.flame(Vector3(-8.0 + float(i) * 4.0, 0.0, 7.0), 1.6, 2.8, 1.8, {"pal": pl, "hot": 0.3})
	await _film("c_ground", [0.1, 0.4, 0.9, 1.5], 2, 1280)


func _fx_c_gate() -> void:
	_look(Vector3(3.0, 5.0, 15.0), Vector3(0.0, 4.0, 0.0))
	Nvc.gate(Vector3(0.0, 4.2, 0.0), Vector3(0.3, 0.0, 1.0), 8.0, 0.7, 1.1, {"pal": _c_pal()})
	await _film("c_gate", [0.03, 0.1, 0.3, 0.75, 0.95, 1.2, 1.5, 1.75], 4)


## 蓄力：矛尖在画面中间偏右，朝右出手；0.4 秒一档
func _fx_c_charge() -> void:
	_look(Vector3(-2.0, 4.5, 17.0), Vector3(-1.0, 3.0, 0.0))
	var pl := _c_pal()
	var tip := Vector3(2.0, 3.2, 0.0)
	var ch := Nvc.charge(pl)
	ch.set_meta("tip", tip)
	ch.set_meta("dir", Vector3.RIGHT)
	ch.set_meta("feet", Vector3(-1.5, 0.0, 0.0))
	var t0 := Nv.now
	var shots: Array = []
	for i in 4:
		await _wait_until(t0 + 0.4 * float(i + 1))
		shots.append(await _grab())
		if i < 3:
			ch.set_meta("tier", i + 1)
			Nvc.tier_up(tip, Vector3.RIGHT, i + 1, pl)
	ch.queue_free()
	Nvc.launch(tip, Vector3.RIGHT, 3, pl, 0.0)
	var ln := Nvc.lance(16.0, 1.7, {"pal": pl, "white": 0.8, "ground": func(_p: Vector3) -> float: return 0.0})
	var st := {"x": tip.x}
	Nvc.run(0.5, func(_nd: Node3D, _t: float, dt: float) -> void:
		st["x"] = float(st["x"]) + 70.0 * dt
		Nvc.aim(ln, Vector3(float(st["x"]), 3.2, 0.0), Vector3.RIGHT))
	for tt: float in [0.03, 0.1, 0.2, 0.34]:
		await _wait_until(t0 + 1.6 + tt)
		shots.append(await _grab())
	Nvc.lance_end(ln)
	var cw := 640
	var chh := int(float(cw) * float(H) / float(W))
	var sheet := Image.create(cw * 4, chh * 2, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var img: Image = shots[i]
		img.resize(cw, chh, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, cw, chh), Vector2i((i % 4) * cw, (i / 4) * chh))
	sheet.save_jpg("res://_shots/preview/nv_lab_%sc_charge.jpg" % tag, 0.9)


func _fx_c_land() -> void:
	_look(Vector3(0.0, 8.0, 26.0), Vector3(0.0, 4.0, 0.0))
	Nvc.land(Vector3(0.0, 0.0, 0.0), Vector3(-0.3, -0.4, -1.0), 3, _c_pal())
	await _film("c_land", [0.02, 0.08, 0.16, 0.28, 0.45, 0.8, 1.3, 1.8], 4)


## 玩家视角：镜头在出手点背后偏 24°（游戏里蓄力机位就是这个角度），看矛飞远 —— 锥是沿轴的公告板，正背后看会塌，这条专门盯这个
func _fx_c_pov() -> void:
	var from := Vector3(0.0, 2.2, 0.0)
	var dir := Vector3(0.0, -0.02, -1.0).normalized()
	var back := Vector3(sin(deg_to_rad(24.0)), 0.0, cos(deg_to_rad(24.0)))
	_look(from + back * 9.0 + Vector3.UP * 2.6, from + dir * 14.0)
	var pl := _c_pal()
	Nvc.launch(from, dir, 3, pl, 0.0)
	var ln := Nvc.lance(16.0, 1.55, {"pal": pl, "white": 0.85, "ground": func(_p: Vector3) -> float: return 0.0})
	var st := {"s": 0.0}
	Nvc.run(0.6, func(_nd: Node3D, _t: float, dt: float) -> void:
		if st.has("done"):
			return
		st["s"] = float(st["s"]) + 140.0 * dt
		Nvc.aim(ln, from + dir * float(st["s"]), dir)
		if float(st["s"]) >= 60.0:      # 别在 tree_exiting 里放特效：那时根节点正忙，add_child 会失败
			st["done"] = true
			Nvc.lance_end(ln)
			Nvc.land(from + dir * 60.0 - Vector3.UP * 2.0, dir, 3, pl, 6.9))
	await _film("c_pov", [0.02, 0.06, 0.1, 0.16, 0.24, 0.34, 0.52, 0.7], 4)


## 羽状光流（nv_plume）对老的三角尖刺（cg_gate_wave，w1 = 0）：左老右新，同一组位置 / 方向 / 时间
## --plume-pal=sun|red|blue 换色
var _pl: Array = []
var _pl_t0 := 0.0


func _plume_ring(sh: Shader, ctr: Vector3, pal: Dictionary, sd: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = sd
	for i in 11:
		var a := TAU * (float(i) + rng.randf() * 0.6) / 11.0
		var rad := Vector3(cos(a), 0.0, sin(a))
		var el := rng.randf_range(0.3, 1.1)
		var ln := rng.randf_range(9.0, 17.0)
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("seed", rng.randf())
		for k: String in pal:
			m.set_shader_parameter(k, pal[k])
		for k2: String in {"w0": 0.8, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}:
			m.set_shader_parameter(k2, {"w0": 0.8, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}[k2])
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		mi.mesh = q
		mi.material_override = m
		world.add_child(mi)
		_pl.append({"mi": mi, "m": m, "b": ctr + rad * rng.randf_range(0.6, 2.0), "d": (rad * cos(el) + Vector3.UP * sin(el)).normalized(), "l": ln, "w": ln * 0.4,
				"t0": rng.randf() * 0.05})


func _plume_tick() -> void:
	var u0 := Nv.now - _pl_t0
	for s: Dictionary in _pl:
		var u := u0 - float(s["t0"])
		var mi: MeshInstance3D = s["mi"]
		mi.visible = u >= 0.0
		if u < 0.0:
			continue
		var op := 1.0 - pow(1.0 - clampf(u / 0.03, 0.0, 1.0), 2.6)
		op *= 1.0 + 0.6 * (1.0 - clampf(u / 0.15, 0.0, 1.0))
		var m: ShaderMaterial = s["m"]
		m.set_shader_parameter("open", op)
		m.set_shader_parameter("rise", clampf(u / 0.07, 0.0, 1.0))
		m.set_shader_parameter("fade", clampf((u - 0.07 - 0.08) / 0.3, 0.0, 1.0))
		var d: Vector3 = s["d"]
		var b: Vector3 = s["b"]
		var mid := b + d * float(s["l"]) * 0.5
		var x := d.cross(cam.global_position - mid).normalized()
		mi.global_transform = Transform3D(Basis(x * float(s["w"]), d * float(s["l"]), x.cross(d)), mid)


func _fx_plume() -> void:
	var pals := {
		"sun": {"c_core": Color(1.0, 0.99, 0.95), "c_hot": Color(1.0, 0.84, 0.46), "c_body": Color(1.0, 0.46, 0.06), "c_edge": Color(0.72, 0.1, 0.02), "c_rim": Color(1.0, 0.22, 0.12)},
		"red": {},
		"blue": {"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.8, 0.95, 1.0), "c_body": Color(0.34, 0.7, 1.0), "c_edge": Color(0.08, 0.24, 0.66), "c_rim": Color(0.62, 0.92, 1.0)},
	}
	var pn := _arg("plume-pal", "red")
	var pal: Dictionary = pals.get(pn, {})
	_look(Vector3(0.0, 6.0, 27.0), Vector3(0.0, 6.5, 0.0))
	_plume_ring(load("res://shaders/cg_gate_wave.gdshader"), Vector3(-13.0, 0.0, 0.0), pal, 7)
	_plume_ring(load("res://shaders/nova_fx/nv_plume.gdshader"), Vector3(13.0, 0.0, 0.0), pal, 7)
	_pl_t0 = Nv.now
	process_frame.connect(_plume_tick)
	await _film("plume_" + pn, [0.05, 0.12, 0.2, 0.28, 0.35, 0.42], 2, 1280)
	process_frame.disconnect(_plume_tick)
	for s: Dictionary in _pl:
		(s["mi"] as Node).queue_free()
	_pl.clear()
