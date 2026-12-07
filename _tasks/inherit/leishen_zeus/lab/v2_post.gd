extends SceneTree
## 雷神宙斯 · 全屏镜头后处理（scripts/inherit/leishen_zeus/lz_post.gd）的小样：不起主场景，搭一块地 + 几块彩色方块 + 碎石 + 一个方块人（越肩镜头）
## + 一团白炽亮光（冒充落雷 / 命中点）+ 假的 HUD（第 10 层）和假的伤害飘字（第 3 层，验界面不被糊 / 去色）。
## 两套布景：dusk（暗石地 + 暗天，像参考图）· day（试剑台那种亮白格子地 —— 压暗去色在亮场景里更要紧）。
## 跑法（固定步长：每帧 1/60 秒，和存盘快慢无关）：
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz2_post --v2 --raw --timeout=600 -- --fixed-fps 60 --disable-vsync -s res://_tasks/inherit/leishen_zeus/lab/v2_post.gd -- [开关]
##   兼容渲染器：gpu_run.py 那边加 --gl
## 开关：--only=pulse,dim,…（缺省全部）· --sets=dusk,day · --q=0|1 强制画质档 · --tag=x 文件名多带一段 · --perf 只量帧耗
##       --game 起真的游戏（scenes/main.tscn，测试存档）进试剑台，在真场景 + 真 HUD / 触屏键上面放一遍（只认 strike strike_aw pulse dim rush prism；
##       要带 --touch：镜头不抓鼠标；图 lz2_post[gl]_game_<名>_<n>.jpg，总览序号 20 起）。再加 --perf = 在真场景里量帧耗
## 名字：pulse pulse_big pulse_far dim streak streak_aw prism prism_all rush neg strike strike_aw stack warm
## 图：_shots/preview/lz2_post[gl][_tag]_<名>_<布景>_<n>.jpg（960×540 单张）+ 总览 lz2_post[gl][_tag]_sheet_<序号>.jpg（自上而下 = 布景顺序，每套两行）
## 测试脚本：故意不写 class_name。

const LzPost := preload("res://scripts/inherit/leishen_zeus/lz_post.gd")
const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")

const ALL := ["pulse", "pulse_big", "pulse_far", "dim", "streak", "streak_aw", "prism", "prism_all", "rush", "neg", "strike", "strike_aw", "stack", "warm"]
const CW := 480
const CH := 270
const COLS := 4
const HIT := Vector3(1.2, 1.3, -7.0)

var fx: Node3D
var cam: Camera3D
var hero: Node3D
var blob: Node3D
var beam: Node3D
var floor_mat: ShaderMaterial
var dome_mat: StandardMaterial3D
var env: Environment
var sun: DirectionalLight3D
var prefix := "lz2_post"
var fails := 0
var sheet_n := 0


func _initialize() -> void:
	_run.call_deferred()


func _box(parent: Node3D, pos: Vector3, size: Vector3, col: Color, rot_y := 0.0) -> MeshInstance3D:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	b.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	b.material_override = m
	parent.add_child(b)
	b.position = pos
	b.rotation.y = rot_y
	return b


func _glow_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _glow_quad(parent: Node3D, size: Vector2, col: Color, tex: Texture2D) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = col
	m.albedo_texture = tex
	m.no_depth_test = false
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	return q


func _stage() -> void:
	var world := Node3D.new()
	root.add_child(world)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.93, 1.0)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true                      # 游戏里开着泛光（look.gd：SCREEN、0.62、阈值 0.9）
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_intensity = 0.62
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_luminance_cap = 2.6
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	world.add_child(sun)
	sun.rotation_degrees = Vector3(-50.0, 40.0, 0.0)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240.0, 240.0)
	fl.mesh = pm
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform vec3 base : source_color = vec3(0.9);\nuniform vec3 line : source_color = vec3(0.7);\nvarying vec3 wp;\nvoid vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\nvoid fragment(){ vec2 f = abs(fract(wp.xz * 0.5) - 0.5); float l = step(0.485, max(f.x, f.y)); ALBEDO = mix(base, line, l); ROUGHNESS = 0.95; SPECULAR = 0.0; }"
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = sh
	fl.material_override = floor_mat
	world.add_child(fl)
	# 背景用翻面的大球垫着：兼容渲染器开泛光时纯色背景会被读成白的
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 180.0
	sm.height = 360.0
	sm.flip_faces = true
	dome.mesh = sm
	dome_mat = StandardMaterial3D.new()
	dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dome.material_override = dome_mat
	world.add_child(dome)
	# 彩色方块（看去色 / 色散）+ 远处的柱子 + 一堆碎石（ref2 / ref3 的背景）
	var cols := [Color(0.85, 0.2, 0.18), Color(0.2, 0.7, 0.3), Color(0.2, 0.4, 0.9), Color(0.95, 0.8, 0.2), Color(0.92, 0.92, 0.95), Color(0.75, 0.3, 0.8)]
	for i in cols.size():
		_box(world, Vector3(-6.5 + 2.6 * float(i), 0.6 + 0.25 * float(i % 3), -11.0 - float(i % 2) * 2.0), Vector3(1.2, 1.2 + 0.5 * float(i % 3), 1.2), cols[i], 0.3 * float(i))
	for i in 6:
		_box(world, Vector3(-20.0 + 8.0 * float(i), 2.5 + float(i % 3), -30.0), Vector3(1.6, 5.0 + 2.0 * float(i % 3), 1.6), Color(0.55, 0.55, 0.58))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 22:
		var s := rng.randf_range(0.3, 1.3)
		var rb := _box(world, Vector3(rng.randf_range(2.5, 9.0), s * 0.4, rng.randf_range(-12.0, -4.0)), Vector3(s, s * rng.randf_range(0.5, 1.1), s * rng.randf_range(0.7, 1.2)),
				Color(0.42, 0.4, 0.38).lerp(Color(0.3, 0.29, 0.28), rng.randf()), rng.randf() * 3.0)
		rb.rotation.x = rng.randf_range(-0.3, 0.3)
	# 木桩（冒充被打的目标）
	_box(world, HIT + Vector3(0.0, -0.4, -0.5), Vector3(0.7, 1.8, 0.7), Color(0.6, 0.45, 0.3))
	hero = _block_man(Color(0.25, 0.4, 0.75))
	world.add_child(hero)
	hero.position = Vector3(-0.3, 0.0, 0.0)
	fx = Node3D.new()
	root.add_child(fx)
	Vfx.root = fx
	# 白炽亮光：白芯小球 + 两层加色柔光 + 一根细竖光柱（落雷）
	var tex := _glow_tex()
	blob = Node3D.new()
	world.add_child(blob)
	blob.position = HIT
	var core := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 0.32
	cs.height = 0.64
	core.mesh = cs
	var cmm := StandardMaterial3D.new()
	cmm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmm.albedo_color = Color(1, 1, 1)
	cmm.emission_enabled = true
	cmm.emission = Color(1, 1, 1)
	cmm.emission_energy_multiplier = 3.0
	core.material_override = cmm
	blob.add_child(core)
	_glow_quad(blob, Vector2(3.4, 3.4), Color(1.0, 1.0, 1.0, 0.95), tex)
	# 一圈硬边的白环（冒充光液环）：色散要在亮的硬边上才看得出来
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.02
	tm.outer_radius = 1.2
	tm.rings = 48
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = cmm
	ring.rotation_degrees = Vector3(78.0, 0.0, 22.0)
	blob.add_child(ring)
	_glow_quad(blob, Vector2(9.0, 5.0), Color(0.78, 0.88, 1.0, 0.4), tex)
	beam = Node3D.new()
	world.add_child(beam)
	beam.position = HIT
	var bb := MeshInstance3D.new()
	var bbm := BoxMesh.new()
	bbm.size = Vector3(0.07, 40.0, 0.07)
	bb.mesh = bbm
	bb.material_override = cmm
	bb.position.y = 19.0
	beam.add_child(bb)
	var bg := _glow_quad(beam, Vector2(0.9, 40.0), Color(0.8, 0.9, 1.0, 0.5), tex)
	bg.position.y = 19.0
	(bg.material_override as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	blob.visible = false
	beam.visible = false
	cam = Camera3D.new()
	world.add_child(cam)
	cam.fov = 62.0
	cam.far = 400.0
	# 越肩：右肩后上方，看向人和木桩之间偏木桩
	cam.look_at_from_position(Vector3(1.25, 2.55, 5.6), Vector3(0.6, 1.25, -5.0))
	cam.make_current()
	LzPost.keep_node(hero)
	_hud()


func _block_man(c: Color) -> Node3D:
	var n := Node3D.new()
	var parts := [[Vector3(0.0, 1.05, 0.0), Vector3(0.62, 0.8, 0.36), c], [Vector3(0.0, 1.72, 0.0), Vector3(0.5, 0.5, 0.5), Color(0.95, 0.82, 0.7)],
			[Vector3(-0.16, 0.33, 0.0), Vector3(0.26, 0.66, 0.3), c.darkened(0.3)], [Vector3(0.16, 0.33, 0.0), Vector3(0.26, 0.66, 0.3), c.darkened(0.3)],
			[Vector3(-0.44, 1.1, 0.0), Vector3(0.22, 0.7, 0.24), c.lightened(0.1)], [Vector3(0.44, 1.1, 0.0), Vector3(0.22, 0.7, 0.24), c.lightened(0.1)]]
	for p: Array in parts:
		_box(n, p[0], p[1], p[2])
	return n


## 假界面：第 10 层一条血条 + 一行字 + 右下三颗圆键；第 3 层一个伤害数字。后处理不该碰到它们
func _hud() -> void:
	var hud := CanvasLayer.new()
	hud.layer = 10
	root.add_child(hud)
	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.08, 0.08, 0.1, 0.8)
	bar_bg.position = Vector2(30.0, 26.0)
	bar_bg.size = Vector2(330.0, 22.0)
	hud.add_child(bar_bg)
	var bar := ColorRect.new()
	bar.color = Color(0.86, 0.22, 0.2)
	bar.position = Vector2(33.0, 29.0)
	bar.size = Vector2(250.0, 16.0)
	hud.add_child(bar)
	var mp := ColorRect.new()
	mp.color = Color(0.25, 0.6, 0.95)
	mp.position = Vector2(33.0, 54.0)
	mp.size = Vector2(190.0, 9.0)
	hud.add_child(mp)
	var lb := Label.new()
	lb.text = "HP 7600 / 9999    HUD layer 10"
	lb.position = Vector2(34.0, 68.0)
	lb.add_theme_font_size_override("font_size", 22)
	lb.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
	hud.add_child(lb)
	var vs := root.get_visible_rect().size
	var names := ["E", "Z", "Q"]
	var bcols := [Color(0.95, 0.75, 0.25, 0.85), Color(0.3, 0.8, 0.5, 0.85), Color(0.5, 0.55, 0.95, 0.85)]
	for i in 3:
		var b := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = bcols[i]
		sb.set_corner_radius_all(40)
		b.add_theme_stylebox_override("panel", sb)
		b.size = Vector2(80.0, 80.0)
		b.position = vs - Vector2(120.0 + 100.0 * float(i), 130.0 + 50.0 * float(i % 2))
		hud.add_child(b)
		var t := Label.new()
		t.text = names[i]
		t.add_theme_font_size_override("font_size", 34)
		t.position = Vector2(28.0, 14.0)
		b.add_child(t)
	var pop := CanvasLayer.new()
	pop.layer = 3
	root.add_child(pop)
	var dl := Label.new()
	dl.text = "-1280"
	dl.add_theme_font_size_override("font_size", 44)
	dl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	dl.add_theme_color_override("font_outline_color", Color(0.25, 0.08, 0.0))
	dl.add_theme_constant_override("outline_size", 8)
	dl.position = Vector2(vs.x * 0.66, vs.y * 0.3)
	pop.add_child(dl)


func _set_stage(nm: String) -> void:
	var dusk := nm == "dusk"
	# day 照试剑台的亮度摆：浅灰格子地（屏幕上 0.75~0.85）+ 灰白的天，不是过曝的纯白
	floor_mat.set_shader_parameter("base", Color(0.2, 0.2, 0.22) if dusk else Color(0.8, 0.8, 0.82))
	floor_mat.set_shader_parameter("line", Color(0.27, 0.27, 0.3) if dusk else Color(0.6, 0.62, 0.66))
	var sky := Color(0.1, 0.11, 0.15) if dusk else Color(0.74, 0.77, 0.82)
	dome_mat.albedo_color = sky
	env.background_color = sky
	env.ambient_light_energy = 0.4 if dusk else 0.55
	sun.light_energy = 0.45 if dusk else 0.6
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# 兼容渲染器里带影子的主光是另起一遍在 sRGB 空间叠的（见记忆 web-renderer-color-space）：照游戏的做法把主光收下来，地面才和桌面差不多亮
		sun.light_energy *= 0.3


func _grab() -> Image:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _run() -> void:
	var names: Array = []
	var sets: Array = ["dusk", "day"]
	var tag := ""
	var perf := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			for n: String in a.substr(7).split(","):
				if n != "":
					names.append(n)
		elif a.begins_with("--sets="):
			sets = Array(a.substr(7).split(","))
		elif a.begins_with("--q="):
			LzPost.set_quality(int(a.substr(4)))
		elif a.begins_with("--tag="):
			tag = a.substr(6)
		elif a == "--perf":
			perf = true
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	prefix = "lz2_post" + ("gl" if gl else "") + (("_" + tag) if tag != "" else "")
	if OS.get_cmdline_user_args().has("--game"):
		await _game(names, perf)
		return
	if names.is_empty():
		names = ALL.duplicate()
	_stage()
	LzPost.fixed_dt = 1.0 / 60.0
	for i in 12:
		await process_frame
	print("[lab] 渲染器 %s  窗口 %s  画质档 %d  名字 %s" % [RenderingServer.get_current_rendering_method(), str(root.size), LzPost._quality(), str(names)])
	if perf:
		_set_stage("dusk")
		await _perf()
		print("[lab] RESULT PASS perf")
		quit(0)
		return
	for nm: String in names:
		var cells: Array = []
		for st: String in sets:
			_set_stage(st)
			cells.append(await _one(nm, st))
		_sheet(nm, cells)
	print("[lab] RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0)


## 亮光团：k = 1 全亮，往 0 缩掉
func _blob_k(k: float, with_beam := false) -> void:
	blob.visible = k > 0.01
	beam.visible = with_beam and k > 0.01
	blob.scale = Vector3.ONE * maxf(k, 0.01)
	beam.scale = Vector3(maxf(k, 0.01), 1.0, maxf(k, 0.01))


## 放一样效果，按帧号（60 帧 / 秒，0 = 调接口的那一帧）连拍。返回缩好的小图
func _one(nm: String, st: String) -> Array:
	var frames: Array = [0, 1, 2, 3, 5, 8, 11, 14]
	var start := Callable()
	var per_frame := Callable()      # (帧号) 每帧调
	_blob_k(0.0)
	LzPost.clear()
	match nm:
		"pulse":
			_blob_k(1.0)
			start = func() -> void:
				LzPost.pulse(HIT, 1.0)
		"pulse_big":
			_blob_k(1.0, true)
			start = func() -> void:
				LzPost.pulse(HIT, 1.6, {"chroma": 1.4})
		"pulse_far":      # 28 米外别人放的一下：应该只剩三成
			frames = [0, 1, 2, 3, 5, 8, 11, 14]
			start = func() -> void:
				LzPost.pulse(Vector3(-6.0, 3.0, -24.0), 1.0)
		"dim":
			_blob_k(1.0, true)
			frames = [0, 2, 5, 10, 22, 28, 36, 50]
			start = func() -> void:
				LzPost.dim(0.6, 0.4)
		"streak":
			_blob_k(1.0)
			frames = [0, 1, 2, 3, 5, 7, 9, 12]
			start = func() -> void:
				LzPost.streak(HIT, 1.0)
		"streak_aw":
			_blob_k(1.0)
			frames = [0, 1, 2, 3, 5, 7, 9, 12]
			start = func() -> void:
				LzPost.streak(HIT, 1.2, true, 0.14)
		"prism":
			_blob_k(1.0)
			frames = [1, 4, 8, 14, 22, 28, 36, 44]
			start = func() -> void:
				LzPost.prism(0.6, 0.4)
		"prism_all":      # 四个角都亮（看每个角的摆法）
			_blob_k(1.0)
			frames = [1, 4, 8, 14, 22, 28, 36, 44]
			start = func() -> void:
				LzPost.prism(1.0, 0.4, 15)
		"rush":
			frames = [2, 6, 12, 20, 30, 34, 40, 52]
			per_frame = func(fr: int) -> void:
				if fr < 30:
					LzPost.rush(1.0)
		"neg":
			_blob_k(1.0, true)
			frames = [0, 1, 2, 3, 4, 5, 6, 8]
			start = func() -> void:
				LzPost.negative(0.06)
		"strike":         # 一招的全套：先压暗，三帧后落雷（亮光 + 脉冲 + 横线 + 漏光）
			frames = [2, 5, 6, 7, 9, 13, 20, 34]
			start = func() -> void:
				LzPost.dim(0.6, 0.38)
			per_frame = func(fr: int) -> void:
				if fr == 5:
					LzPost.pulse(HIT, 1.2)
					LzPost.streak(HIT, 1.0)
					LzPost.prism(0.6, 0.35)
				if fr >= 5:
					_blob_k(clampf(1.0 - float(fr - 9) / 22.0, 0.0, 1.0), fr < 14)
		"strike_aw":      # 觉醒 / 终结：反相一帧 + 暖色
			frames = [2, 5, 6, 7, 9, 13, 20, 34]
			start = func() -> void:
				LzPost.dim(0.7, 0.45, {"aw": true})
			per_frame = func(fr: int) -> void:
				if fr == 5:
					LzPost.negative(0.05)
					LzPost.pulse(HIT, 1.5, {"aw": true})
					LzPost.streak(HIT, 1.3, true, 0.14)
					LzPost.prism(0.9, 0.45)
				if fr >= 5:
					_blob_k(clampf(1.0 - float(fr - 11) / 22.0, 0.0, 1.0), fr < 16)
		"stack":          # 半秒里连着 6 下：后面的应该越来越弱
			_blob_k(1.0)
			frames = [1, 6, 11, 16, 21, 26, 31, 40]
			per_frame = func(fr: int) -> void:
				if fr % 5 == 0 and fr < 30:
					LzPost.pulse(HIT, 1.0)
					LzPost.streak(HIT, 1.0)
				if fr % 5 == 1 and fr < 32:
					print("[lab] stack f=%d %s" % [fr, str(LzPost.levels())])
		"warm":
			frames = [2]
			start = func() -> void:
				var i := 0
				for n: Node3D in LzPost.warm_nodes():
					fx.add_child(n)
					i += 1
				print("[lab] warm_nodes ", i)
		_:
			print("[lab] 不认识 ", nm)
			return []
	for i in 3:
		await process_frame
	if start.is_valid():
		start.call()
	var out: Array = []
	var f := 0
	var ki := 0
	var peak := 0.0
	var last: int = frames[frames.size() - 1]
	while f <= last:
		if per_frame.is_valid():
			per_frame.call(f)
		await RenderingServer.frame_post_draw
		var lv: Dictionary = LzPost.levels()
		peak = maxf(peak, maxf(float(lv["pulse"]), maxf(float(lv["dim"]), maxf(float(lv["streak"]), maxf(float(lv["prism"]), maxf(float(lv["rush"]), float(lv["neg"])))))))
		if ki < frames.size() and f == int(frames[ki]):
			var img := _grab()
			var big: Image = img.duplicate()
			big.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			big.save_jpg("res://_shots/preview/%s_%s_%s_%d.jpg" % [prefix, nm, st, ki], 0.92)
			img.resize(CW, CH, Image.INTERPOLATE_LANCZOS)
			out.append(img)
			ki += 1
		f += 1
		await process_frame
	# 收尾：空跑 1.5 秒，各通道应该全退干净、节点自己隐藏
	for i in 90:
		await process_frame
	var lv2: Dictionary = LzPost.levels()
	var clean := not bool(lv2["on"])
	if nm == "warm":
		clean = true
		for c in fx.get_children():
			if c.name.begins_with("LzPostWarm"):
				c.queue_free()
	if not clean or (peak <= 0.0 and nm != "warm" and nm != "pulse_far"):
		fails += 1
	print("[lab] %s %s 峰值 %.2f 收干净 %s %s" % [nm, st, peak, str(clean), "ok" if clean else "FAIL"])
	_blob_k(0.0)
	return out


## 拼总览：每套布景两行（每行 COLS 张），自上而下 = 布景顺序
func _sheet(nm: String, cells: Array, force_idx := -1) -> void:
	var rows := 0
	for g: Array in cells:
		rows += int(ceil(float(g.size()) / float(COLS)))
	if rows == 0:
		return
	var sheet := Image.create(CW * COLS, CH * rows + 4 * (cells.size() - 1), false, Image.FORMAT_RGB8)
	sheet.fill(Color(1.0, 0.0, 0.6))
	var y := 0
	for g: Array in cells:
		for i in g.size():
			var img: Image = g[i]
			sheet.blit_rect(img, Rect2i(0, 0, CW, CH), Vector2i((i % COLS) * CW, y + (i / COLS) * CH))
		y += int(ceil(float(g.size()) / float(COLS))) * CH + 4
	sheet_n += 1
	var idx := ALL.find(nm) + 1 if ALL.has(nm) else 90 + sheet_n
	if force_idx >= 0:
		idx = force_idx
	var path := "res://_shots/preview/%s_sheet_%d.jpg" % [prefix, idx]
	sheet.save_jpg(path, 0.9)
	print("[lab] sheet %s = %s" % [path, nm])


## 帧耗：同一个进程里几种状态轮着量（显卡常被别的窗口占着，跨进程比不可信）。每组 50 帧，轮 4 轮取中位数
func _perf() -> void:
	_blob_k(1.0, true)
	var states := ["off", "dim", "smear", "flare", "all"]
	var got := {}
	for s: String in states:
		got[s] = []
	for round_i in 4:
		for s: String in states:
			LzPost.clear()
			for i in 6:
				_perf_feed(s)
				await process_frame
			var t0 := Time.get_ticks_usec()
			for i in 50:
				_perf_feed(s)
				await process_frame
			(got[s] as Array).append(float(Time.get_ticks_usec() - t0) / 50000.0)
	var base := 0.0
	for s: String in states:
		var a: Array = got[s]
		a.sort()
		var med: float = (float(a[1]) + float(a[2])) * 0.5
		if s == "off":
			base = med
		print("[lab] perf %s 中位 %.2f 毫秒 / 帧（比不开 %+.2f）  各轮 %s" % [s, med, med - base, str(a)])
	LzPost.clear()


func _perf_feed(s: String) -> void:
	match s:
		"dim":
			LzPost.dim(0.6, 0.2)
		"smear":
			LzPost.rush(1.0)
		"flare":
			LzPost.prism(0.6, 0.3, 15)
			LzPost.streak(HIT if g_hit == Vector3.ZERO else g_hit, 1.0, false, 0.3)
		"all":
			LzPost.dim(0.6, 0.2)
			LzPost.rush(1.0)
			LzPost.prism(0.6, 0.3, 15)
			LzPost.streak(HIT if g_hit == Vector3.ZERO else g_hit, 1.0, false, 0.3)


# ---------------------------------------------------------------- 真游戏里放一遍

var g_hit := Vector3.ZERO


## 起主场景（带了 --game 这种非游玩参数 = 测试存档，不碰正式档），等开机 / 预热做完，进试剑台，主角前方 9 米摆一团亮光
func _game(names: Array, perf: bool) -> void:
	var ps: PackedScene = load("res://scenes/main.tscn")
	var m: Node = ps.instantiate()
	root.add_child(m)
	current_scene = m
	var rig: Node = m.get("cam")
	if rig != null:
		rig.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	LzPost.fixed_dt = 1.0 / 60.0
	for i in 120:
		await process_frame
	var player: Node3D = m.get("player")
	var warm_gd: GDScript = load("res://scripts/warmup.gd")
	var t0 := Time.get_ticks_msec()
	if bool(m.get("_warm")):
		while (not bool(warm_gd.get("done")) or player.process_mode == Node.PROCESS_MODE_DISABLED) and Time.get_ticks_msec() - t0 < 180000:
			await process_frame
	print("[lab] game 开机 / 预热 %.1f 秒  画质档 %d  Vfx.lite=%s" % [float(Time.get_ticks_msec() - t0) * 0.001, LzPost._quality(), str(Vfx.lite)])
	await m.call("_goto_test_hall")
	for i in 90:
		await process_frame
	var c3 := root.get_camera_3d()
	var fwd := -c3.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	g_hit = player.global_position + fwd * 9.0 + Vector3.UP * 1.4
	_game_blob()
	if perf:
		_blob_k(1.0, true)
		await _perf()
		print("[lab] RESULT PASS game perf")
		quit(0)
		return
	if names.is_empty():
		names = ["strike", "strike_aw", "pulse", "dim", "rush", "prism"]
	var n := 20
	for nm: String in names:
		var cells: Array = [await _game_one(nm)]
		sheet_n = n
		_sheet("game_" + nm, cells, n)
		n += 1
	print("[lab] RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0)


func _game_blob() -> void:
	var tex := _glow_tex()
	var cmm := StandardMaterial3D.new()
	cmm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmm.albedo_color = Color(1, 1, 1)
	blob = Node3D.new()
	Vfx.root.add_child(blob)
	blob.global_position = g_hit
	var core := MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = 0.32
	cs.height = 0.64
	core.mesh = cs
	core.material_override = cmm
	blob.add_child(core)
	_glow_quad(blob, Vector2(3.4, 3.4), Color(1.0, 1.0, 1.0, 0.95), tex)
	_glow_quad(blob, Vector2(9.0, 5.0), Color(0.78, 0.88, 1.0, 0.4), tex)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.02
	tm.outer_radius = 1.2
	ring.mesh = tm
	ring.material_override = cmm
	ring.rotation_degrees = Vector3(78.0, 0.0, 22.0)
	blob.add_child(ring)
	beam = Node3D.new()
	Vfx.root.add_child(beam)
	beam.global_position = g_hit
	var bb := MeshInstance3D.new()
	var bbm := BoxMesh.new()
	bbm.size = Vector3(0.07, 40.0, 0.07)
	bb.mesh = bbm
	bb.material_override = cmm
	bb.position.y = 19.0
	beam.add_child(bb)
	_blob_k(0.0)


func _game_one(nm: String) -> Array:
	var frames: Array = [2, 5, 6, 7, 9, 13, 20, 34]
	var per_frame := Callable()
	LzPost.clear()
	_blob_k(0.0)
	match nm:
		"strike":
			per_frame = func(fr: int) -> void:
				if fr == 0:
					LzPost.dim(0.6, 0.38)
				if fr == 5:
					LzPost.pulse(g_hit, 1.2)
					LzPost.streak(g_hit, 1.0)
					LzPost.prism(0.6, 0.35)
				if fr >= 5:
					_blob_k(clampf(1.0 - float(fr - 9) / 22.0, 0.0, 1.0), fr < 14)
		"strike_aw":
			per_frame = func(fr: int) -> void:
				if fr == 0:
					LzPost.dim(0.7, 0.45, {"aw": true})
				if fr == 5:
					LzPost.negative(0.05)
					LzPost.pulse(g_hit, 1.5, {"aw": true})
					LzPost.streak(g_hit, 1.3, true, 0.14)
					LzPost.prism(0.9, 0.45)
				if fr >= 5:
					_blob_k(clampf(1.0 - float(fr - 11) / 22.0, 0.0, 1.0), fr < 16)
		"pulse":
			frames = [0, 1, 2, 3, 5, 8, 11, 14]
			per_frame = func(fr: int) -> void:
				_blob_k(1.0, true)
				if fr == 0:
					LzPost.pulse(g_hit, 1.0)
		"dim":
			frames = [0, 2, 5, 10, 22, 28, 36, 50]
			per_frame = func(fr: int) -> void:
				_blob_k(1.0, true)
				if fr == 0:
					LzPost.dim(0.6, 0.4)
		"rush":
			frames = [2, 6, 12, 20, 30, 34, 40, 52]
			per_frame = func(fr: int) -> void:
				if fr < 30:
					LzPost.rush(1.0)
		"prism":
			frames = [1, 4, 8, 14, 22, 28, 36, 44]
			per_frame = func(fr: int) -> void:
				_blob_k(1.0)
				if fr == 0:
					LzPost.prism(0.6, 0.4)
		_:
			print("[lab] game 不认识 ", nm)
			return []
	var out: Array = []
	var f := 0
	var ki := 0
	var last: int = frames[frames.size() - 1]
	while f <= last:
		per_frame.call(f)
		await RenderingServer.frame_post_draw
		if ki < frames.size() and f == int(frames[ki]):
			var img := _grab()
			var big: Image = img.duplicate()
			big.resize(960, 540, Image.INTERPOLATE_BILINEAR)
			big.save_jpg("res://_shots/preview/%s_game_%s_%d.jpg" % [prefix, nm, ki], 0.92)
			img.resize(CW, CH, Image.INTERPOLATE_LANCZOS)
			out.append(img)
			ki += 1
		f += 1
		await process_frame
	for i in 90:
		await process_frame
	var lv: Dictionary = LzPost.levels()
	if bool(lv["on"]):
		fails += 1
	print("[lab] game %s 收干净 %s" % [nm, "ok" if not bool(lv["on"]) else "FAIL"])
	_blob_k(0.0)
	return out
