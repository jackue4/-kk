extends SceneTree
## 雷神宙斯特效库第二版（scripts/inherit/leishen_zeus/lz_vfx.gd）的小样：不起主场景，搭一块地 + 试剑台的环境 + 一个方块人和几块石头做参照，
## 在深色地 / 白格子地 / 沙色地三种地面上、按 6 米和 14 米两个镜头距离，把每个函数逐帧连拍、拼总览。
## 跑法（固定步长：每帧 1/60 秒，和存盘快慢无关）：
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz2_vfx --v2 --raw --timeout=900 -- --fixed-fps 60 --disable-vsync -s res://_tasks/inherit/leishen_zeus/lab/v2_vfx.gd -- [开关]
##   兼容渲染器：gpu_run.py 那边加 --gl
## 开关：--only=bolt,strike1,…（缺省全部）· --floors=dark,white,sand · --dists=6,14 · --aw 觉醒配色 · --lite 手机档数量 · --tag=x 文件名多带一段
##       · --nopost 不碰全屏后处理（lz_post 在也不调，看本库自己立不立得住）· --keep 每帧单张（960 宽）也存 · --big=帧序号 只存这一帧的大图（1280 宽，和参考图并排看用）
## 名字：bolt boltz strike0 strike1 strike2 impact_s impact_m impact_l impact_w ring_v ring_h ring_l flare warn para trail trailz afterglow streaks streaks_x
##       sparks smoke smoke_g gather mats warm
## 图：总览 _shots/preview/lz2_vfx_sheet_<名><距离>[gl][aw][lite][_tag].jpg（自上而下 深 / 白 / 沙，每种地两行）；
##     单张 _shots/preview/lz2_vfx_<名>_<地><距离>[gl]…_<nn>.jpg
## 每样拍完再空跑 2.6 秒数一下还剩几个节点（自己到点释放了没有），打 [lab] <名> left=N。测试脚本：故意不写 class_name。

const LzVfx := preload("res://scripts/inherit/leishen_zeus/lz_vfx.gd")

const ALL := ["bolt", "boltz", "strike0", "strike1", "strike2", "impact_s", "impact_m", "impact_l", "impact_w", "ring_v", "ring_h", "ring_l", "flare", "warn",
		"para", "trail", "trailz", "afterglow", "streaks", "streaks_x", "sparks", "smoke", "smoke_g", "gather", "mats", "warm"]
const FLOORS := {
	"dark": [Color(0.1, 0.11, 0.15), Color(0.19, 0.2, 0.27), Color(0.05, 0.06, 0.11)],
	"white": [Color(0.93, 0.93, 0.95), Color(0.74, 0.76, 0.82), Color(0.5, 0.52, 0.55)],
	"sand": [Color(0.8, 0.66, 0.43), Color(0.62, 0.5, 0.32), Color(0.86, 0.8, 0.68)],
}
const CW := 392
const CH := 220
const COLS := 4

var fx: Node3D
var cam: Camera3D
var hero: Node3D
var mover: Node3D
var floor_mat: ShaderMaterial
var dome_mat: StandardMaterial3D
var env: Environment
var sun: DirectionalLight3D
var suffix := ""
var aw := false
var keep := false
var big_at := -1
var fails := 0
var nopost := false


func _initialize() -> void:
	_run.call_deferred()


func _stage() -> void:
	var world := Node3D.new()
	root.add_child(world)
	# 试剑台的环境（FILMIC + 泛光），关掉雾和遮蔽（小样里没用）
	env = (load("res://scripts/test_hall.gd") as GDScript).call("make_env")
	env.fog_enabled = false
	env.ssao_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.96, 0.9)
	world.add_child(sun)
	sun.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240.0, 240.0)
	fl.mesh = pm
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode shadows_disabled;\nuniform vec3 base : source_color = vec3(0.9);\nuniform vec3 line : source_color = vec3(0.7);\nvarying vec3 wp;\nvoid vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }\nvoid fragment(){ vec2 f = abs(fract(wp.xz * 0.5) - 0.5); float l = step(0.485, max(f.x, f.y)); ALBEDO = mix(base, line, l); ROUGHNESS = 0.95; SPECULAR = 0.0; }"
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
	# 远处一排柱子 + 近处几块石头（看折射 / 压暗用）
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 7:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4, 3.0 + float(i % 3) * 1.5, 1.4)
		b.mesh = bm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.5, 0.5, 0.54) if i % 2 == 0 else Color(0.36, 0.37, 0.42)
		b.material_override = mm
		world.add_child(b)
		b.position = Vector3(-21.0 + 7.0 * float(i), bm.size.y * 0.5, -24.0 - float(i % 2) * 5.0)
	for i in 9:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := rng.randf_range(0.5, 1.5)
		bm.size = Vector3(s, s * rng.randf_range(0.5, 1.2), s * rng.randf_range(0.7, 1.3))
		b.mesh = bm
		var mm := StandardMaterial3D.new()
		var g := rng.randf_range(0.22, 0.5)
		mm.albedo_color = Color(g, g * 0.97, g * 0.92)
		b.material_override = mm
		world.add_child(b)
		b.position = Vector3(rng.randf_range(-9.0, 9.0), bm.size.y * 0.4, rng.randf_range(-9.0, -3.5))
		b.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
	hero = _block_man(Color(0.25, 0.4, 0.75))
	world.add_child(hero)
	mover = Node3D.new()
	world.add_child(mover)
	fx = Node3D.new()
	root.add_child(fx)
	Vfx.root = fx
	cam = Camera3D.new()
	world.add_child(cam)
	cam.fov = 62.0
	cam.far = 400.0
	cam.make_current()


func _set_floor(nm: String) -> void:
	var f: Array = FLOORS[nm]
	floor_mat.set_shader_parameter("base", f[0])
	floor_mat.set_shader_parameter("line", f[1])
	dome_mat.albedo_color = f[2]
	env.background_color = f[2]
	var dark := nm == "dark"
	env.ambient_light_energy = 0.3 if dark else 0.55
	sun.light_energy = 0.3 if dark else 1.0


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


## 镜头：在看点的侧后上方 dist 米处（照游戏里跟随镜头的俯角）
func _look(at: Vector3, dist: float, lift := 0.3, side := 0.14) -> void:
	var dir := Vector3(side, lift, 1.0).normalized()
	cam.look_at_from_position(at + dir * dist, at)


func _run() -> void:
	var names: Array = []
	var floors: Array = ["dark", "white", "sand"]
	var dists: Array = [6.0, 14.0]
	var tag := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			for n: String in a.substr(7).split(","):
				if n == "all":
					names.append_array(ALL)
				elif n != "":
					names.append(n)
		elif a.begins_with("--floors="):
			floors = Array(a.substr(9).split(","))
		elif a.begins_with("--dists="):
			dists = []
			for d: String in a.substr(8).split(","):
				dists.append(float(d))
		elif a == "--aw":
			aw = true
		elif a == "--lite":
			Vfx.lite = true
		elif a == "--keep":
			keep = true
		elif a.begins_with("--big="):
			big_at = int(a.substr(6))
		elif a == "--nopost":
			nopost = true
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	if names.is_empty():
		names = ALL.duplicate()
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	suffix = ("gl" if gl else "") + ("aw" if aw else "") + ("lite" if Vfx.lite else "") + (("_" + tag) if tag != "" else "")
	_stage()
	if nopost:
		fx.set_meta("lzv_no_post", true)
	for i in 12:
		await process_frame
	print("[lab] 渲染器 %s  窗口 %s  名字 %s" % [RenderingServer.get_current_rendering_method(), str(root.size), str(names)])
	for nm: String in names:
		for dist: float in dists:
			var cells: Array = []
			for fl: String in floors:
				_set_floor(fl)
				var got: Array = await _one(nm, fl, dist)
				cells.append(got)
			_sheet(nm, dist, cells)
	print("[lab] RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0)


func _clear() -> void:
	for c in fx.get_children():
		c.queue_free()


func _grab() -> Image:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


## 放一样特效，按帧号（60 帧 / 秒，0 = 放出来的那一帧）连拍。返回缩好的小图
func _one(nm: String, fl: String, dist: float) -> Array:
	hero.visible = true
	hero.position = Vector3(-2.4, 0.0, 0.6)
	mover.position = Vector3(0.0, -50.0, 0.0)
	var frames: Array = [0, 1, 2, 4, 7, 11, 16, 24]
	var at := Vector3(0.0, 1.2, 0.0)
	var cam_k := 1.0
	var lift := 0.3
	var start := Callable()
	var per_frame := Callable()
	var expect_left := 0
	match nm:
		"bolt":
			frames = [0, 1, 3, 5, 7, 10, 14, 20]
			start = func() -> void:
				LzVfx.bolt(null, Vector3(-2.8, 2.9, 0.0), Vector3(2.6, 0.4, 0.0), aw, {"ends": 2})
		"boltz":      # 顺着镜头往前打的一道（从身后看）
			frames = [0, 1, 3, 5, 7, 10, 14, 20]
			start = func() -> void:
				LzVfx.bolt(null, Vector3(0.5, 1.4, 2.0), Vector3(-0.4, 1.0, -14.0), aw, {})
		"strike0", "strike1", "strike2":
			var r: float = {"strike0": 1.4, "strike1": 2.6, "strike2": 5.5}[nm]
			at = Vector3(0.0, 3.4, 0.0)
			cam_k = 1.7
			lift = 0.1
			frames = [3, 8, 9, 10, 13, 17, 26, 44]
			start = func() -> void:
				LzVfx.strike(null, Vector3.ZERO, r, aw, {})
		"impact_s", "impact_m", "impact_l":
			var sz: float = {"impact_s": 0.8, "impact_m": 2.5, "impact_l": 6.0}[nm]
			at = Vector3(0.0, 1.0, 0.0)
			cam_k = 1.0 if sz < 4.0 else 1.5
			frames = [0, 1, 2, 4, 7, 11, 18, 30]
			start = func() -> void:
				LzVfx.impact(null, Vector3.ZERO, Vector3.UP, sz, aw, {})
		"impact_w":   # 半空里的命中（法线朝镜头这边）
			frames = [0, 1, 2, 4, 7, 11, 18, 30]
			start = func() -> void:
				LzVfx.impact(null, Vector3(0.0, 1.5, 0.0), Vector3(0.3, 0.2, 1.0), 1.6, aw, {})
		"ring_v":
			at = Vector3(0.0, 1.5, 0.0)
			frames = [0, 1, 3, 5, 8, 12, 17, 23]
			start = func() -> void:
				LzVfx.ring(null, Vector3(0.0, 1.6, 0.0), Vector3(0.75, 0.1, 1.0), 1.5, aw, {})
		"ring_h":
			at = Vector3(0.0, 0.6, 0.0)
			frames = [0, 1, 3, 5, 8, 12, 17, 23]
			start = func() -> void:
				LzVfx.ring(null, Vector3(0.0, 0.25, 0.0), Vector3.UP, 2.4, aw, {})
		"ring_l":
			at = Vector3(0.0, 2.2, 0.0)
			cam_k = 1.4
			frames = [0, 1, 3, 5, 8, 12, 17, 23]
			start = func() -> void:
				LzVfx.ring(null, Vector3(0.0, 2.4, -1.0), Vector3(-0.5, 0.0, 1.0), 3.6, aw, {})
		"flare":
			frames = [0, 1, 2, 3, 5, 7, 9, 11]
			start = func() -> void:
				LzVfx.flare(Vector3(0.6, 1.4, 0.0), 1.0, aw, 0.1)
		"warn":
			at = Vector3(0.0, 0.3, 0.0)
			frames = [1, 5, 12, 24, 36, 46, 49, 54]
			start = func() -> void:
				LzVfx.warn(null, Vector3.ZERO, 2.6, 0.8, aw)
		"para":
			hero.position = Vector3.ZERO
			at = Vector3(0.0, 1.0, 0.0)
			frames = [0, 3, 6, 9, 13, 17, 22, 27]
			start = func() -> void:
				LzVfx.para(hero, 0.9, aw)
		"trail":      # 横着飞过画面
			frames = [2, 4, 6, 8, 10, 14, 20, 30]
			var st := {"t": 0.0}
			mover.position = Vector3(-7.0, 1.5, -1.0)
			per_frame = func(dt: float) -> void:
				st["t"] = float(st["t"]) + dt
				var tt: float = st["t"]
				if tt < 0.22:
					mover.position = Vector3(-7.0 + 60.0 * tt, 1.5 + 2.0 * tt, -1.0 - 6.0 * tt)
			start = func() -> void:
				LzVfx.trail(mover, aw, {})
			expect_left = 1       # 飞行物还在，拖尾节点就留着（等它没了才褪完释放）
		"trailz":     # 顺着镜头往前飞（掷矛的真实情形）
			frames = [1, 2, 3, 4, 6, 8, 12, 20]
			var st2 := {"t": 0.0}
			mover.position = Vector3(0.4, 1.3, 2.0)
			per_frame = func(dt: float) -> void:
				st2["t"] = float(st2["t"]) + dt
				var tt: float = st2["t"]
				if tt < 0.4:
					mover.position = Vector3(0.4, 1.3, 2.0 - 70.0 * tt)
			start = func() -> void:
				LzVfx.trail(mover, aw, {})
			expect_left = 1
		"afterglow":
			frames = [0, 2, 4, 7, 10, 14, 20, 30]
			start = func() -> void:
				LzVfx.afterglow(null, Vector3(-3.2, 1.2, 0.5), Vector3(3.0, 1.8, -1.5), aw, 0.3)
		"streaks":
			frames = [0, 1, 2, 4, 6, 8, 11, 14]
			start = func() -> void:
				LzVfx.streaks(null, Vector3(0.0, 1.2, -1.0), Vector3(0.0, 0.0, -1.0), 9.0, aw, 0.25)
		"streaks_x":
			frames = [0, 1, 2, 4, 6, 8, 11, 14]
			start = func() -> void:
				LzVfx.streaks(null, Vector3(0.0, 1.2, 0.0), Vector3(1.0, 0.0, 0.0), 9.0, aw, 0.25)
		"sparks":
			frames = [0, 2, 4, 7, 11, 16, 24, 36]
			start = func() -> void:
				LzVfx.sparks(null, Vector3(0.0, 0.3, 0.0), Vector3.UP, 48, aw, {})
		"smoke":
			at = Vector3(0.0, 1.6, 0.0)
			frames = [1, 4, 8, 14, 22, 32, 46, 64]
			start = func() -> void:
				LzVfx.smoke(null, Vector3(0.0, 1.4, 0.0), 1.2, aw, {})
		"smoke_g":
			at = Vector3(0.0, 0.8, 0.0)
			frames = [1, 4, 8, 14, 22, 32, 46, 64]
			start = func() -> void:
				LzVfx.smoke(null, Vector3.ZERO, 1.6, aw, {"ground": true, "lit": 1.0})
		"gather":
			at = Vector3(0.0, 1.5, 0.0)
			frames = [2, 8, 14, 20, 26, 32, 36, 40]
			start = func() -> void:
				LzVfx.gather(null, Vector3(0.0, 1.5, 0.0), 2.2, 0.6, aw, {"axis": Vector3(1.0, 0.25, 0.0), "len": 2.6})
		"mats":       # 公用材质 + 柔光片：一根「矛」（实心白 + 放大一圈的柔光壳）、一张柔光片、一团烟
			frames = [2]
			expect_left = 5
			start = func() -> void:
				var bm := BoxMesh.new()
				bm.size = Vector3(2.4, 0.06, 0.06)
				var a := MeshInstance3D.new()
				a.mesh = bm
				a.material_override = LzVfx.mat_core(aw)
				fx.add_child(a)
				a.position = Vector3(0.0, 1.6, 0.0)
				var b := MeshInstance3D.new()
				var bm2 := BoxMesh.new()
				bm2.size = Vector3(2.6, 0.22, 0.22)
				b.mesh = bm2
				b.material_override = LzVfx.mat_glow(aw)
				fx.add_child(b)
				b.position = Vector3(0.0, 1.6, 0.0)
				var g := LzVfx.glow_card(1.6, Color(0.78, 0.88, 1.0), 1.0)
				fx.add_child(g)
				g.position = Vector3(1.2, 1.6, 0.0)
				var q := MeshInstance3D.new()
				q.mesh = QuadMesh.new()
				q.material_override = LzVfx.mat_smoke(aw)
				q.scale = Vector3.ONE * 1.6
				fx.add_child(q)
				q.position = Vector3(-1.6, 0.9, 0.0)
				var g2 := LzVfx.glow_card(0.9, Color(1.0, 0.82, 0.45), 1.4)
				fx.add_child(g2)
				g2.position = Vector3(-1.2, 1.6, 0.0)
		"warm":
			frames = [2]
			var cnt := {"n": 0}
			start = func() -> void:
				var i := 0
				for n: Node3D in LzVfx.warm_nodes():
					fx.add_child(n)
					n.position = Vector3(-2.0 + 0.6 * float(i), 1.2, 0.0)
					i += 1
				cnt["n"] = i
				print("[lab] warm_nodes ", i)
			expect_left = -1
		_:
			print("[lab] 不认识 ", nm)
			return []
	_look(at, dist * cam_k, lift)
	for i in 3:
		await process_frame
	start.call()
	var out: Array = []
	var f := 0
	var ki := 0
	var last: int = frames[frames.size() - 1]
	while f <= last:
		if per_frame.is_valid():
			per_frame.call(1.0 / 60.0)
		await RenderingServer.frame_post_draw
		if ki < frames.size() and f == int(frames[ki]):
			var img := _grab()
			if keep:
				var one: Image = img.duplicate()
				one.resize(960, 540, Image.INTERPOLATE_BILINEAR)
				one.save_jpg("res://_shots/preview/lz2_vfx_%s_%s%d%s_%02d.jpg" % [nm, fl, int(dist), suffix, ki], 0.9)
			if ki == big_at:
				img.save_jpg("res://_shots/preview/lz2_vfx_%s_%s%d%s_big.jpg" % [nm, fl, int(dist), suffix], 0.92)
			img.resize(CW, CH, Image.INTERPOLATE_LANCZOS)
			out.append(img)
			ki += 1
		f += 1
		await process_frame
	# 收尾：空跑 2.6 秒看还剩几个节点
	for i in 156:
		if per_frame.is_valid():
			per_frame.call(1.0 / 60.0)
		await process_frame
	var left := 0
	for c in fx.get_children():       # 只数本库的节点（lz_post 的全屏层也挂在 Vfx.root 下，不算）
		if c.get_script() == LzVfx or c is GeometryInstance3D:
			left += 1
	var ok := expect_left < 0 or left == expect_left
	if not ok:
		fails += 1
	print("[lab] %s %s %dm left=%d %s" % [nm, fl, int(dist), left, "ok" if ok else "FAIL 没收干净"])
	_clear()
	for i in 4:
		await process_frame
	return out


## 拼总览：每种地两行（每行 COLS 张），自上而下 = 传进来的地面顺序
func _sheet(nm: String, dist: float, cells: Array) -> void:
	var rows := 0
	for g: Array in cells:
		rows += int(ceil(float(g.size()) / float(COLS)))
	if rows == 0:
		return
	var sheet := Image.create(CW * COLS, CH * rows + 2 * (cells.size() - 1), false, Image.FORMAT_RGB8)
	sheet.fill(Color(1.0, 0.0, 0.6))
	var y := 0
	for g: Array in cells:
		for i in g.size():
			var img: Image = g[i]
			sheet.blit_rect(img, Rect2i(0, 0, CW, CH), Vector2i((i % COLS) * CW, y + (i / COLS) * CH))
		y += int(ceil(float(g.size()) / float(COLS))) * CH + 2
	var path := "res://_shots/preview/lz2_vfx_sheet_%s%d%s.jpg" % [nm, int(dist), suffix]
	sheet.save_jpg(path, 0.9)
	print("[lab] sheet ", path)
