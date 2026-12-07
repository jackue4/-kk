extends SceneTree
## 雷神宙斯 · 画面节点小样 第二版（电影感白炽雷光：雷矛 / 雷影 / 裂隙 / 雷桩 / 常驻外形），独立场景，不进游戏、不读写存档。
## 跑法（要真渲染，走显卡排队）：
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz2_node --v2 --raw [--gl] -- --disable-vsync --max-fps 60 -s res://_tasks/inherit/leishen_zeus/lab/v2_nodes.gd -- [开关]
## 开关：--only=spear,sizes,hover,fly,ground,stick,recall,gclose,shade,tear,rod,look  · --floor=white|dark（缺省 white：试剑台那种白格子地 + 亮天）· --lite（手机档：Vfx.lite）· --tag=x（文件名后缀）
## 图：_shots/preview/lz2_node_sheet_<场景>[_dark][_gl][_tag].jpg（连拍拼成一张总览）。每个场景打印一行 [lab]。
## 噪声贴图：python -I _tasks/inherit/leishen_zeus/lab/v2_nodes.noise.py

const VoxelHeroS := preload("res://scripts/voxel_hero.gd")
const HeroSkinS := preload("res://scripts/hero_skin.gd")
const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const SPEAR := "res://scripts/inherit/leishen_zeus/lz_spear.gd"
const SHADE := "res://scripts/inherit/leishen_zeus/lz_shade.gd"
const TEAR := "res://scripts/inherit/leishen_zeus/lz_tear.gd"
const ROD := "res://scripts/inherit/leishen_zeus/lz_rod.gd"
const LOOK := "res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd"

var _cam: Camera3D
var _world: Node3D
var _stage: Node3D
var _only: Array = []
var _floor := "white"
var _suffix := ""
var _heroes: Array = []
var _errs := 0


func _initialize() -> void:
	_run.call_deferred()


func _gs(path: String) -> GDScript:
	return load(path) as GDScript if ResourceLoader.exists(path) else null


func _want(k: String) -> bool:
	return _only.is_empty() or _only.has(k)


func _run() -> void:
	var tag := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = Array(a.substr(7).split(","))
		elif a.begins_with("--floor="):
			_floor = a.substr(8)
		elif a == "--lite":
			Vfx.lite = true
			Vfx.lights = false
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	_suffix = "" if _floor == "white" else "_" + _floor
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_suffix += "_gl"
	if tag != "":
		_suffix += "_" + tag
	_world = Node3D.new()
	root.add_child(_world)
	Vfx.root = _world
	_build_env()
	process_frame.connect(_tick_heroes)
	var scenes := {"dbg": _sc_dbg, "spear": _sc_spear, "sizes": _sc_sizes, "hover": _sc_hover, "fly": _sc_fly, "ground": _sc_ground, "stick": _sc_stick,
		"recall": _sc_recall, "gclose": _sc_gclose, "shade": _sc_shade, "tear": _sc_tear, "rod": _sc_rod, "look": _sc_look}
	for k: String in scenes:
		if _want(k):
			await _new_stage()
			await (scenes[k] as Callable).call()
	await _new_stage()
	await _wait(0.6)
	var leak := 0
	for n: Node in root.get_tree().get_nodes_in_group("lz48_fx"):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			leak += 1
	if leak > 0:
		print("[lab] FAIL 收场后还有 %d 个 lz48_fx 节点没删" % leak)
		_errs += 1
	print("[lab] RESULT done errs=%d leak=%d" % [_errs, leak])
	quit()


# ---------------------------------------------------------------- 场地

func _build_env() -> void:
	var dark := _floor == "dark"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.7, 0.86) if not dark else Color(0.05, 0.055, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.86, 0.95)
	env.ambient_light_energy = 0.6 if not dark else 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 2.5, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.8 if not dark else 0.35
	_world.add_child(sun)
	# 天：翻面大球（不受光）
	var sky := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 480.0
	sm.height = 960.0
	sm.flip_faces = true
	sky.mesh = sm
	var skm := StandardMaterial3D.new()
	skm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skm.albedo_color = env.background_color
	sky.material_override = skm
	_world.add_child(sky)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	match _floor:
		"dark":
			fm.albedo_color = Color(0.2, 0.21, 0.23)
			fm.albedo_texture = _grid_tex()
			fm.uv1_scale = Vector3(100, 100, 1)
		_:
			fm.albedo_color = Color(1, 1, 1)
			fm.albedo_texture = _grid_tex()
			fm.uv1_scale = Vector3(100, 100, 1)
			fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	floor_mi.material_override = fm
	_world.add_child(floor_mi)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 900.0
	_world.add_child(_cam)
	_cam.current = true


## 试剑台那种白格子地：4 米一格，浅灰线
func _grid_tex() -> ImageTexture:
	var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
	img.fill(Color(0.8, 0.8, 0.78))
	for i in 128:
		for w in 3:
			img.set_pixel(i, w, Color(0.6, 0.61, 0.64))
			img.set_pixel(w, i, Color(0.6, 0.61, 0.64))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _new_stage() -> void:
	if _stage != null:
		_stage.queue_free()
	for n: Node in _world.get_children():
		if n.is_in_group("lz48_fx"):
			n.queue_free()
	_heroes.clear()
	_stage = Node3D.new()
	_world.add_child(_stage)
	await process_frame


func _hero(pos: Vector3, yaw := 0.0) -> Node3D:
	var slot := Node3D.new()
	_stage.add_child(slot)
	slot.position = pos
	slot.rotation.y = yaw
	var h: Node3D = VoxelHeroS.new({}, true, false, 1, HeroSkinS.player_key())
	slot.add_child(h)
	_heroes.append(h)
	return h


func _tick_heroes() -> void:
	for h: Variant in _heroes:
		if is_instance_valid(h):
			(h as Node3D).call("animate", 1.0 / 60.0, 0.0, 0.0, false, false)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) / 1000.0 < sec:
		await process_frame


func _look(eye: Vector3, target: Vector3, fov := 60.0) -> void:
	_cam.fov = fov
	_cam.position = eye
	_cam.look_at(target)


func _grab() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _save(name: String, img: Image, w := 1280) -> void:
	if img.get_width() != w:
		img.resize(w, int(float(img.get_height()) * float(w) / float(img.get_width())), Image.INTERPOLATE_LANCZOS)
	var path := "res://_shots/preview/lz2_node_%s%s.jpg" % [name, _suffix]
	img.save_jpg(path, 0.9)
	print("[lab] shot ", path)


## 几帧拼一张总览（cols 列，每格 cw 宽）
func _sheet(name: String, imgs: Array, cols: int, cw := 640) -> void:
	if cw < 640:
		cw = 640
		cols = mini(cols, 3)
	if imgs.is_empty():
		return
	var first: Image = imgs[0]
	var ch := int(float(first.get_height()) * float(cw) / float(first.get_width()))
	var rows := int(ceil(float(imgs.size()) / float(cols)))
	var out := Image.create(cols * cw, rows * ch, false, Image.FORMAT_RGB8)
	out.fill(Color(0.1, 0.1, 0.1))
	for i in imgs.size():
		var im: Image = imgs[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(im, Rect2i(0, 0, cw, ch), Vector2i((i % cols) * cw, (i / cols) * ch))
	var path := "res://_shots/preview/lz2_node_sheet_%s%s.jpg" % [name, _suffix]
	out.save_jpg(path, 0.9)
	print("[lab] sheet ", path, "  frames=", imgs.size())


func _mk_spear(sz: float, aw: bool) -> Node3D:
	var gs := _gs(SPEAR)
	return gs.call("make", _world, sz, aw) as Node3D


## 把一根矛摆成静物（不让它的寿命把它收掉）
func _pose_spear(s: Node3D, tip: Vector3, dir: Vector3) -> void:
	s.set("_life", 999.0)
	s.set("_grip", 0.0)
	s.global_position = tip
	s.call("_point", dir.normalized(), Vector3.UP, 0.0)


# ---------------------------------------------------------------- 场景

## 调试：压暗垫 / 辉光各自单看（--only=dbg 才跑）
func _sc_dbg() -> void:
	if not _only.has("dbg"):
		return
	var Sp := _gs(SPEAR)
	var defs := [{"shape": 1, "kind": 1, "bright": 0.0, "shade": 1.0}, {"shape": 1, "kind": 1, "shade": 0.0}, {"shape": 1, "kind": 1, "shade": 0.9},
		{"shape": 1, "kind": 4, "pal": "smoke"}, {"shape": 1, "kind": 3, "shade": 0.5}]
	for i in defs.size():
		var mi := MeshInstance3D.new()
		mi.mesh = Sp.call("quad")
		mi.material_override = Sp.call("light_mat", false, defs[i])
		_stage.add_child(mi)
		mi.position = Vector3(-3.0 + 1.5 * float(i), 1.0, 0.0)
		mi.scale = Vector3.ONE * 1.3
	_look(Vector3(0.0, 1.6, 5.0), Vector3(0.0, 1.0, 0), 55.0)
	await _frames(4)
	_sheet("dbg", [await _grab()], 1, 1280)


## 主矛特写：平时 2.4 / 觉醒 3.0 / 亮一拍；正面、斜侧、8 米游戏距离、顺着矛看
func _sc_spear() -> void:
	var a := _mk_spear(2.4, false)
	_pose_spear(a, Vector3(-1.3, 1.5, 0), Vector3(-1, 0.25, 0))
	var b := _mk_spear(3.0, true)
	_pose_spear(b, Vector3(-1.5, 2.6, 0), Vector3(-1, 0.25, 0))
	var c := _mk_spear(2.4, false)
	_pose_spear(c, Vector3(-1.3, 0.6, 0), Vector3(-1, 0.25, 0))
	await _wait(0.5)
	var imgs: Array = []
	_look(Vector3(0.1, 1.7, 3.6), Vector3(0.1, 1.6, 0), 50.0)
	c.call("surge", 0.5)
	await _frames(2)
	imgs.append(await _grab())
	_look(Vector3(-0.7, 1.7, 1.5), Vector3(-0.9, 1.55, 0), 50.0)
	imgs.append(await _grab())
	_look(Vector3(2.6, 2.2, 2.8), Vector3(0.0, 1.6, 0), 50.0)
	imgs.append(await _grab())
	# 游戏距离：8 米外
	_look(Vector3(0.1, 2.4, 8.0), Vector3(0.1, 1.5, 0), 60.0)
	imgs.append(await _grab())
	_look(Vector3(-4.6, 1.9, 1.2), Vector3(0.0, 1.6, 0), 50.0)
	imgs.append(await _grab())
	_look(Vector3(0.1, 3.6, 14.0), Vector3(0.1, 1.5, 0), 60.0)
	imgs.append(await _grab())
	_sheet("spear", imgs, 3)
	print("[lab] spear ok")


## 五个尺寸排一排（2.4 / 3.0 觉醒 / 4.5 / 6 / 14）：大号的细节跟不跟得上
func _sc_sizes() -> void:
	var xs := 0.0
	var list := [[2.4, false], [3.0, true], [4.5, false], [6.0, false], [14.0, true]]
	for e: Array in list:
		var sz := float(e[0])
		var s := _mk_spear(sz, bool(e[1]))
		_pose_spear(s, Vector3(xs, sz + 0.3, 0), Vector3(0.12, 1, 0))
		xs += 1.2 + sz * 0.32
	var h := _hero(Vector3(-1.6, 0, 0), 0.0)
	await _wait(0.5)
	var imgs: Array = []
	_look(Vector3(4.0, 5.0, 19.0), Vector3(4.0, 5.6, 0), 50.0)
	imgs.append(await _grab())
	_look(Vector3(2.2, 3.2, 7.5), Vector3(2.2, 3.0, 0), 50.0)
	imgs.append(await _grab())
	_look(Vector3(8.6, 9.6, 6.0), Vector3(8.2, 11.4, 0), 50.0)
	imgs.append(await _grab())
	_look(Vector3(5.3, 2.4, 5.0), Vector3(4.6, 3.6, 0), 50.0)
	imgs.append(await _grab())
	_sheet("sizes", imgs, 2, 960)
	print("[lab] sizes ok hero=", h != null)


## 连拍：n 帧，每帧隔 gap 秒
func _burst(n: int, gap: float) -> Array:
	var imgs: Array = []
	for i in n:
		imgs.append(await _grab())
		if i < n - 1 and gap > 0.0:
			await _wait(gap)
	return imgs


func _slot_of(h: Node3D) -> Node3D:
	return h.get_parent() as Node3D


## 让一个人按速度走 sec 秒（每帧挪他的槽位）
func _walk(h: Node3D, vel: Vector3, sec: float, cam_follow := Vector3.ZERO) -> void:
	var t0 := Time.get_ticks_msec()
	var last := t0
	while float(Time.get_ticks_msec() - t0) / 1000.0 < sec:
		await process_frame
		var now := Time.get_ticks_msec()
		var dt := float(now - last) / 1000.0
		last = now
		_slot_of(h).position += vel * dt
		if cam_follow != Vector3.ZERO:
			_look(_slot_of(h).position + cam_follow, _slot_of(h).position + Vector3.UP * 1.3, _cam.fov)


## 肩后悬停：站着 / 跑起来（滞后）/ 急停（甩一下）/ 转身；身后 6 米 + 14 米
func _sc_hover() -> void:
	var imgs: Array = []
	for aw: bool in [false, true]:
		await _new_stage()
		var h := _hero(Vector3.ZERO, 0.0)
		var s := _mk_spear(3.0 if aw else 2.4, aw)
		s.call("hover", h, s.get("HOVER_OFF_AW") if aw else s.get("HOVER_OFF"))
		var follow := Vector3(0.0, 2.3, 6.0)
		_look(follow, Vector3.UP * 1.3, 60.0)
		await _wait(0.7)
		imgs.append(await _grab())
		if not aw:
			# 14 米外
			_look(Vector3(0.0, 4.2, 14.0), Vector3.UP * 1.3, 60.0)
			imgs.append(await _grab())
			_look(follow, Vector3.UP * 1.3, 60.0)
		await _walk(h, Vector3(0, 0, -7.0), 0.35, follow)
		imgs.append(await _grab())
		await _walk(h, Vector3(0, 0, -7.0), 0.35, follow)
		imgs.append(await _grab())
		await _wait(0.07)
		imgs.append(await _grab())
		await _wait(0.25)
		imgs.append(await _grab())
		# 侧面 + 正面
		var p := _slot_of(h).position
		_look(p + Vector3(5.0, 1.8, 1.0), p + Vector3.UP * 1.3, 55.0)
		imgs.append(await _grab())
		if aw:
			_look(p + Vector3(1.5, 1.8, -5.0), p + Vector3.UP * 1.3, 55.0)
			imgs.append(await _grab())
		print("[lab] hover aw=%s state=%s" % [aw, s.get("state")])
		s.queue_free()
	_sheet("hover", imgs, 4, 480)


## 飞：侧面看（弹道 / 拖尾 / 波动环）+ 顺着镜头飞出去（玩家自己看到的）；2.4 和 6 米各一根
func _sc_fly() -> void:
	var imgs: Array = []
	var arrived := [0]
	# 侧面
	_look(Vector3(0.0, 3.0, 15.0), Vector3(0.0, 1.6, 0.0), 60.0)
	var a := _mk_spear(2.4, false)
	a.call("fly", Vector3(-13, 1.6, 0), Vector3(13, 1.9, 0), 70.0, func() -> void: arrived[0] += 1, {"keep": 0.3})
	imgs.append_array(await _burst(4, 0.085))
	await _wait(0.6)
	var b := _mk_spear(6.0, false)
	b.call("fly", Vector3(-13, 2.2, 0), Vector3(13, 2.2, 0), 70.0, func() -> void: arrived[0] += 1, {"keep": 0.3})
	imgs.append_array(await _burst(4, 0.085))
	await _wait(0.6)
	# 顺着镜头：身后 8 米的机位，矛从肩后飞到 30 米外
	var h := _hero(Vector3.ZERO, 0.0)
	_look(Vector3(0.9, 2.5, 7.5), Vector3(0.0, 1.5, -6.0), 60.0)
	await _frames(3)
	var c := _mk_spear(2.4, false)
	c.call("fly", Vector3(1.0, 1.5, 0.3), Vector3(0.0, 1.2, -30.0), 70.0, func() -> void: arrived[0] += 1, {"keep": 0.3})
	imgs.append_array(await _burst(4, 0.07))
	await _wait(0.6)
	var d := _mk_spear(3.0, true)
	d.call("fly", Vector3(1.0, 1.5, 0.3), Vector3(0.0, 1.2, -30.0), 70.0, func() -> void: arrived[0] += 1, {"keep": 0.3})
	imgs.append_array(await _burst(4, 0.07))
	await _wait(0.8)
	_sheet("fly", imgs, 4, 480)
	var ok: bool = int(arrived[0]) == 4
	if not ok:
		_errs += 1
	print("[lab] fly arrived=%d/4 %s  hero=%s" % [arrived[0], "ok" if ok else "FAIL", h != null])


## 插地：飞来 → 入地震颤 → 立着爬电；6 米 / 14 米；再 pop
func _sc_ground() -> void:
	var imgs: Array = []
	var h := _hero(Vector3(-2.2, 0, 0.6), 0.0)
	for big: bool in [false, true]:
		var sz := 6.0 if big else 2.4
		var pos := Vector3(3.0 if big else 0.0, 0.0, -1.0 if big else 0.0)
		_look(Vector3(0.6, 2.3, 6.0) if not big else Vector3(1.0, 3.2, 10.0), Vector3(0.6, 1.0, 0.0) if not big else Vector3(1.6, 1.8, 0.0), 60.0)
		var s := _mk_spear(sz, big)
		var wr: WeakRef = weakref(s)
		s.call("fly", pos + Vector3(-9.0, 9.0, 3.0), pos, 80.0, func() -> void:
			var n: Variant = wr.get_ref()
			if n != null:
				(n as Node3D).call("stick_ground", pos, (n as Node3D).call("aim_dir"), 6.0), {})
		await _wait(0.1)
		imgs.append(await _grab())
		while is_instance_valid(s) and int(s.get("state")) == 2:
			await process_frame
		imgs.append_array(await _burst(3, 0.05))
		await _wait(0.5)
		imgs.append(await _grab())
		await _wait(0.6)
		imgs.append(await _grab())
		if not big:
			_look(Vector3(1.0, 4.2, 14.0), Vector3(0.0, 1.0, 0.0), 60.0)
			imgs.append(await _grab())
			_look(Vector3(0.6, 2.3, 6.0), Vector3(0.6, 1.0, 0.0), 60.0)
		print("[lab] ground size=%.1f state=%s" % [sz, s.get("state") if is_instance_valid(s) else "gone"])
		if is_instance_valid(s):
			s.call("pop")
			await _frames(2)
			imgs.append(await _grab())
			await _wait(0.07)
			imgs.append(await _grab())
			await _wait(0.4)
	_sheet("ground", imgs, 4, 480)
	print("[lab] ground ok hero=", h != null)


## 插在身上：飞到人身上 → 跟着人走（人被打飞时再晃）→ 人没了自己掉
func _sc_stick() -> void:
	var imgs: Array = []
	var h := _hero(Vector3(0, 0, 0), PI)
	_look(Vector3(0.8, 2.0, 5.5), Vector3(0.0, 1.0, 0.0), 60.0)
	var s := _mk_spear(2.4, false)
	var wr: WeakRef = weakref(s)
	var hw: WeakRef = weakref(h)
	s.call("fly", Vector3(-9.0, 3.2, 3.0), Vector3(0.0, 0.95, 0.0), 80.0, func() -> void:
		var n: Variant = wr.get_ref()
		var hh: Variant = hw.get_ref()
		if n != null and hh != null:
			(n as Node3D).call("stick_to", hh, (n as Node3D).global_position, 5.0), {})
	while is_instance_valid(s) and int(s.get("state")) == 2:
		await process_frame
	imgs.append_array(await _burst(3, 0.05))
	await _wait(0.4)
	imgs.append(await _grab())
	# 人被打飞
	await _walk(h, Vector3(9.0, 3.0, 0.0), 0.12, Vector3(0.8, 2.0, 5.5))
	imgs.append(await _grab())
	await _walk(h, Vector3(9.0, 0.0, 0.0), 0.12, Vector3(0.8, 2.0, 5.5))
	imgs.append(await _grab())
	await _wait(0.3)
	imgs.append(await _grab())
	var st1 := int(s.get("state")) if is_instance_valid(s) else -1
	# 人没了
	_heroes.erase(h)
	_slot_of(h).queue_free()
	await _wait(0.12)
	imgs.append(await _grab())
	await _wait(0.4)
	var gone := not is_instance_valid(s)
	if st1 != 3 or not gone:
		_errs += 1
	_sheet("stick", imgs, 4, 480)
	print("[lab] stick state=%d(要 3) 宿主没了以后矛收掉=%s %s" % [st1, gone, "ok" if st1 == 3 and gone else "FAIL"])


## 召回：插在地上的矛拔出来飞回肩后，接着悬停
func _sc_recall() -> void:
	var imgs: Array = []
	var h := _hero(Vector3(0, 0, 0), 0.0)
	_look(Vector3(2.0, 3.4, 9.0), Vector3(0.0, 1.2, -5.0), 60.0)
	var s := _mk_spear(2.4, false)
	s.call("stick_ground", Vector3(-1.0, 0.0, -13.0), Vector3(0.3, -1.0, -0.6), 9.0)
	await _wait(0.5)
	imgs.append(await _grab())
	var home := [0]
	s.call("recall", h, 60.0, func() -> void: home[0] += 1)
	imgs.append_array(await _burst(6, 0.05))
	await _wait(0.25)
	imgs.append(await _grab())
	var st := int(s.get("state")) if is_instance_valid(s) else -1
	if home[0] != 1 or st != 1:
		_errs += 1
	_sheet("recall", imgs, 4, 480)
	print("[lab] recall home=%d state=%d(要 1) %s" % [home[0], st, "ok" if home[0] == 1 and st == 1 else "FAIL"])
	if is_instance_valid(s):
		s.queue_free()


## 雷影：立起来 → 站着（爬电）→ 预闪 → 汇电射出 → 剥落；6 米 / 14 米；觉醒；雷柱
func _sc_shade() -> void:
	var gs := _gs(SHADE)
	if gs == null:
		print("[lab] shade 跳过：还没有 lz_shade.gd")
		return
	var imgs: Array = []
	var h := _hero(Vector3(0, 0, 0), 0.4)
	await _wait(0.3)
	var shots := [0]
	for aw: bool in [false, true]:
		var at := Transform3D(Basis(Vector3.UP, 0.4), Vector3(2.4 if aw else -0.0, 0.0, 0.0))
		_slot_of(h).position = at.origin
		await _frames(3)
		var sh: Node3D = gs.call("make", h, at, aw, 2.0)
		if sh == null:
			_errs += 1
			print("[lab] shade FAIL make 返回空")
			continue
		# 人闪走了
		_slot_of(h).position = at.origin + Vector3(-3.4, 0.0, 1.2)
		_look(at.origin + Vector3(0.4, 2.0, 6.0), at.origin + Vector3(-1.2, 1.0, 0.0), 60.0)
		imgs.append(await _grab())
		await _wait(0.12)
		imgs.append(await _grab())
		await _wait(0.5)
		imgs.append(await _grab())
		if not aw:
			_look(at.origin + Vector3(1.0, 4.2, 14.0), at.origin + Vector3(-1.2, 1.0, 0.0), 60.0)
			imgs.append(await _grab())
			_look(at.origin + Vector3(2.2, 1.6, 2.6), at.origin + Vector3(0.0, 0.95, 0.0), 50.0)
			imgs.append(await _grab())
			_look(at.origin + Vector3(0.4, 2.0, 6.0), at.origin + Vector3(-1.2, 1.0, 0.0), 60.0)
		sh.call("flash", 0.15)
		await _frames(2)
		imgs.append(await _grab())
		await _wait(0.2)
		var to := at.origin + Vector3(6.0, 1.2, -9.0)
		sh.call("cast", to, func() -> void: shots[0] += 1)
		_look(at.origin + Vector3(-1.0, 2.6, 7.0), at.origin + Vector3(1.6, 1.0, -2.0), 60.0)
		imgs.append_array(await _burst(6 if not aw else 4, 0.06))
		await _wait(0.5)
		imgs.append(await _grab())
		await _wait(0.2)
		imgs.append(await _grab())
		await _wait(0.5)
		print("[lab] shade aw=%s pillar=%s 剥完删了=%s" % [aw, sh.get("pillar") if is_instance_valid(sh) else "-", not is_instance_valid(sh)])
		if is_instance_valid(sh):
			_errs += 1
			print("[lab] shade FAIL cast 以后没收掉")
	# 雷柱（拍不了人形的时候）
	var pl: Node3D = gs.call("make", null, Transform3D(Basis.IDENTITY, Vector3(5.0, 0, 0)), false, 0.9)
	_look(Vector3(5.4, 2.0, 6.0), Vector3(4.0, 1.0, 0.0), 60.0)
	await _wait(0.2)
	imgs.append(await _grab())
	await _wait(0.5)
	imgs.append(await _grab())
	await _wait(0.6)
	var ok: bool = int(shots[0]) == 2 and not is_instance_valid(pl)
	if not ok:
		_errs += 1
	_sheet("shade", imgs, 4, 480)
	print("[lab] shade shots=%d/2 雷柱到点自己收=%s %s" % [shots[0], not is_instance_valid(pl), "ok" if ok else "FAIL"])


## 裂隙：侧面看一路撕开 → 开着 → 依次闭合；再顺着镜头看一遍（玩家自己扔矛时的角度）
func _sc_tear() -> void:
	var gs := _gs(TEAR)
	if gs == null:
		print("[lab] tear 跳过：还没有 lz_tear.gd")
		return
	var imgs: Array = []
	var h := _hero(Vector3(0, 0, 2.0), 0.0)
	var n_closed := [0]
	for view in 3:
		var aw := view == 2
		var from := Vector3(-15, 1.7, 0) if view == 0 else Vector3(0.6, 1.5, 1.0)
		var to := Vector3(15, 2.0, 0) if view == 0 else Vector3(0.0, 1.3, -30.0)
		if view == 0:
			_look(Vector3(0.0, 3.4, 15.0), Vector3(0.0, 1.7, 0.0), 60.0)
		else:
			_look(Vector3(1.0, 2.6, 9.5), Vector3(0.0, 1.4, -6.0), 60.0)
		var t: Node3D = gs.call("make", _world, from, to, aw, {"life": 30.0, "on_closed": func(_c: Vector3) -> void: n_closed[0] += 1})      # life 放长：排队的显卡偶尔卡几秒，别让 5 秒保险先把它合了
		if t == null:
			_errs += 1
			print("[lab] tear FAIL make 返回空")
			continue
		var nseg := int(t.call("seg_count"))
		t.call("open_seq", 70.0)
		imgs.append_array(await _burst(3, 0.1))
		await _wait(0.25)
		imgs.append(await _grab())
		if view == 0:
			_look(Vector3(-3.0, 2.2, 5.0), Vector3(-3.0, 1.8, 0.0), 55.0)
			imgs.append(await _grab())
			_look(Vector3(0.0, 3.4, 15.0), Vector3(0.0, 1.7, 0.0), 60.0)
		if not is_instance_valid(t):
			_errs += 1
			print("[lab] tear FAIL view=%d 还没叫它合就自己没了" % view)
			continue
		t.call("close_seq", 0.1)
		await _wait(0.1)
		imgs.append_array(await _burst(3 if view == 0 else 4, 0.06))
		await _wait(0.6)
		var gone := not is_instance_valid(t)
		if not gone:
			_errs += 1
		print("[lab] tear view=%d segs=%d 合完删了=%s" % [view, nseg, gone])
	_sheet("tear", imgs, 4, 480)
	print("[lab] tear closed 回调=%d  hero=%s" % [n_closed[0], h != null])


## 雷桩：三根（两根 2.4 + 一根觉醒 3.0）→ 响一下 → 拉雷网 → 6 米 / 14 米 → 撤网 → 炸
func _sc_rod() -> void:
	var gs := _gs(ROD)
	if gs == null:
		print("[lab] rod 跳过：还没有 lz_rod.gd")
		return
	var imgs: Array = []
	var h := _hero(Vector3(0, 0, 3.0), 0.0)
	_look(Vector3(0.5, 2.6, 9.0), Vector3(0.0, 1.0, -1.0), 60.0)
	var a: Node3D = gs.call("make", _world, Vector3(-3.5, 0, 0), 2.4, false, 8.0, {})
	await _wait(0.06)
	imgs.append(await _grab())
	var b: Node3D = gs.call("make", _world, Vector3(3.5, 0, -1.0), 2.4, false, 8.0, {})
	var c: Node3D = gs.call("make", _world, Vector3(0.5, 0, -6.5), 2.4, false, 8.0, {})
	await _wait(0.5)
	imgs.append(await _grab())
	a.call("pulse")
	await _wait(0.07)
	imgs.append(await _grab())
	await _wait(0.12)
	imgs.append(await _grab())
	a.call("link_to", b, true)
	b.call("link_to", c, true)
	c.call("link_to", a, true)
	b.call("link_to", a, true)      # 重复连：不该多出一道
	await _frames(2)
	imgs.append(await _grab())
	await _wait(0.3)
	imgs.append(await _grab())
	await _wait(0.1)
	imgs.append(await _grab())
	_look(Vector3(1.0, 5.0, 17.0), Vector3(0.0, 1.0, -2.0), 60.0)
	imgs.append(await _grab())
	_look(Vector3(-1.0, 1.7, 3.2), Vector3(-3.3, 0.9, 0.0), 55.0)
	imgs.append(await _grab())
	var n_links := (a.get("_links") as Dictionary).size() + (b.get("_links") as Dictionary).size() + (c.get("_links") as Dictionary).size()
	_look(Vector3(0.5, 2.6, 9.0), Vector3(0.0, 1.0, -1.0), 60.0)
	c.call("pop")
	await _wait(0.05)
	imgs.append(await _grab())
	await _wait(0.3)
	var after := (a.get("_links") as Dictionary).size() + (b.get("_links") as Dictionary).size()
	imgs.append(await _grab())
	a.call("link_to", b, false)
	await _wait(0.1)
	var after2 := (a.get("_links") as Dictionary).size() + (b.get("_links") as Dictionary).size()
	a.call("pop")
	b.call("pop")
	await _wait(0.08)
	imgs.append(await _grab())
	await _wait(0.5)
	var ok := n_links == 3 and after == 1 and after2 == 0 and not is_instance_valid(a) and not is_instance_valid(b) and not is_instance_valid(c)
	if not ok:
		_errs += 1
	_sheet("rod", imgs, 4, 480)
	print("[lab] rod 雷网 %d 道(要 3) → 炸一根剩 %d(要 1) → 撤掉剩 %d(要 0) 都收了=%s %s  hero=%s" % [n_links, after, after2,
		not is_instance_valid(a) and not is_instance_valid(b), "ok" if ok else "FAIL", h != null])


## 常驻外形：身后 6 米 / 14 米、绕一圈、亮一下（弧梢星芒）、觉醒整环、矛不在手、摘掉
func _sc_look() -> void:
	var gs := _gs(LOOK)
	if gs == null:
		return
	var imgs: Array = []
	var h := _hero(Vector3.ZERO, 0.0)
	await _wait(0.2)
	_look(Vector3(0.0, 2.3, 6.0), Vector3(0.0, 1.5, 0.0), 60.0)
	var rig: Node3D = gs.call("attach_half", h, false)
	if rig == null:
		_errs += 1
		print("[lab] look FAIL attach_half 返回空")
		return
	imgs.append_array(await _burst(3, 0.09))        # 凝出来
	await _wait(0.6)
	imgs.append(await _grab())                       # 身后 6 米
	_look(Vector3(0.0, 4.2, 14.0), Vector3(0.0, 1.5, 0.0), 60.0)
	imgs.append(await _grab())                       # 身后 14 米
	_look(Vector3(0.0, 2.0, 3.2), Vector3(0.0, 1.6, 0.0), 55.0)
	imgs.append(await _grab())                       # 近看
	_look(Vector3(4.3, 2.2, 4.3), Vector3(0.0, 1.5, 0.0), 60.0)
	imgs.append(await _grab())                       # 右后 45°
	_look(Vector3(6.0, 1.9, 0.0), Vector3(0.0, 1.5, 0.0), 60.0)
	imgs.append(await _grab())                       # 正侧
	_look(Vector3(-3.0, 1.9, -5.2), Vector3(0.0, 1.5, 0.0), 60.0)
	imgs.append(await _grab())                       # 左前
	# 负形帧：等它自己翻
	_look(Vector3(0.0, 2.3, 6.0), Vector3(0.0, 1.5, 0.0), 60.0)
	rig.set("_glint_at", 0.01)
	await _frames(3)
	imgs.append(await _grab())
	await _wait(0.06)
	imgs.append(await _grab())
	var saw_neg := float(rig.get("_glint_at")) > 1.0
	# 觉醒：整环
	gs.call("set_half_aw", h, true)
	imgs.append_array(await _burst(3, 0.1))
	await _wait(0.7)
	imgs.append(await _grab())
	_look(Vector3(0.0, 4.2, 14.0), Vector3(0.0, 1.5, 0.0), 60.0)
	imgs.append(await _grab())
	_look(Vector3(4.3, 2.2, 4.3), Vector3(0.0, 1.5, 0.0), 60.0)
	imgs.append(await _grab())
	_look(Vector3(0.0, 2.0, 3.2), Vector3(0.0, 1.6, 0.0), 55.0)
	imgs.append(await _grab())
	# 跑起来（冠 / 矛跟不跟得上）
	var follow := Vector3(0.0, 2.3, 6.0)
	_look(follow, Vector3(0.0, 1.5, 0.0), 60.0)
	await _walk(h, Vector3(0, 0, -7.0), 0.45, follow)
	imgs.append(await _grab())
	# 矛不在手 → 回来
	gs.call("set_form", h, true, true)
	await _wait(0.07)
	imgs.append(await _grab())
	await _wait(0.3)
	var sp: Node3D = gs.call("spear_of", h)
	var hidden := sp != null and not bool(sp.call("shown"))
	gs.call("set_form", h, false, true)
	await _wait(0.09)
	imgs.append(await _grab())
	await _wait(0.3)
	var back := sp != null and bool(sp.call("shown"))
	# 觉醒结束 → 摘掉
	gs.call("set_half_aw", h, false)
	await _wait(0.6)
	imgs.append(await _grab())
	gs.call("detach_half", h, 0.25)
	await _wait(0.1)
	imgs.append(await _grab())
	await _wait(0.5)
	var left := 0
	for n: Node in h.find_children("*", "MeshInstance3D", true, false):
		if n.has_meta("lz_part"):
			left += 1
	var ok := saw_neg and hidden and back and left == 0 and not is_instance_valid(sp) and not h.has_meta("lz48_look")
	if not ok:
		_errs += 1
	_sheet("look", imgs, 5, 448)
	print("[lab] look 亮一下=%s 矛藏=%s 矛回=%s 摘掉后身上剩 %d 件(要 0) 矛删了=%s %s" % [saw_neg, hidden, back, left, not is_instance_valid(sp), "ok" if ok else "FAIL"])


## 插地的矛近看（四个角度）：查颜色 / 墨线 / 错位边
func _sc_gclose() -> void:
	var imgs: Array = []
	var s := _mk_spear(2.4, false)
	s.call("stick_ground", Vector3.ZERO, Vector3(0.5, -1.0, -0.3), 9.0, true)
	await _wait(0.5)
	for eye: Vector3 in [Vector3(0.3, 1.6, 3.2), Vector3(3.0, 1.4, 0.4), Vector3(-0.4, 1.5, -3.2), Vector3(-2.6, 2.6, 1.6)]:
		_look(eye, Vector3(-0.3, 1.0, 0.1), 50.0)
		imgs.append(await _grab())
	_sheet("gclose", imgs, 2)
	s.queue_free()
