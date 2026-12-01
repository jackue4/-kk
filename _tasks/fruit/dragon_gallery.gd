extends SceneTree
## 化龙果实外形定妆（模型工作者自检）：整条神龙的几种走法 + 灵体 / 觉醒配色 + 主角身上的半龙挂件。
## 用法（要真渲染）：
##   python -I _tasks/trailer/run_hidden.py . _tasks/fruit/gal --resolution 1280x720 -s res://_tasks/fruit/dragon_gallery.gd
##   python -I _tasks/trailer/run_hidden.py . _tasks/fruit/galgl --resolution 1280x720 --rendering-method gl_compatibility -s res://_tasks/fruit/dragon_gallery.gd
##   [-- --only=straight,scurve,coil,dive,ghost,aw,half  --dark（暗地面）]
## 截图：_shots/preview/dragon_<场景>[_gl].jpg（_gl = 兼容渲染器 / 网页手机那条路）
## 末尾打印一次渲染统计（绘制次数），算神龙的开销用。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const VoxelHeroS := preload("res://scripts/voxel_hero.gd")
const HeroSkinS := preload("res://scripts/hero_skin.gd")
const Rig := preload("res://scripts/fighter_rig.gd")
const Poses := preload("res://scripts/combat_poses.gd")

var _cam: Camera3D
var _world: Node3D
var _stage: Node3D
var _suffix := ""
var _only: Array = []
var _dark := false
var _t := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.substr(7).split(",")
		elif a == "--dark":
			_dark = true
	_suffix = "_gl" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else ""
	if _dark:
		_suffix += "_dark"
	_world = Node3D.new()
	root.add_child(_world)
	Vfx.root = _world
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.68, 0.82) if not _dark else Color(0.1, 0.11, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.86, 0.95)
	env.ambient_light_energy = 0.75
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
	sun.light_energy = 1.1
	_world.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.9, 0.89, 0.85) if not _dark else Color(0.2, 0.22, 0.2)    # 试剑台那种大白地面
	floor_mi.material_override = fm
	_world.add_child(floor_mi)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_cam.far = 500.0
	_world.add_child(_cam)
	_cam.current = true

	if _want("straight"):
		await _scene_straight()
	if _want("scurve"):
		await _scene_scurve()
	if _want("coil"):
		await _scene_coil()
	if _want("dive"):
		await _scene_dive()
	if _want("ghost"):
		await _scene_ghost()
	if _want("aw"):
		await _scene_aw()
	if _want("half"):
		await _scene_half()
	quit()


func _want(k: String) -> bool:
	return _only.is_empty() or _only.has(k)


func _new_stage() -> void:
	if _stage != null:
		_stage.queue_free()
	_stage = Node3D.new()
	_world.add_child(_stage)
	await process_frame


func _serpent(len_m: float, head: Vector3, fwd: Vector3, aw := false, ghost := 0.0) -> Node3D:
	var d := DragonBody.make_serpent(len_m)
	_stage.add_child(d)
	d.call("reset", head, fwd)
	d.call("set_look", aw, ghost)
	return d


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String, eye: Vector3, target: Vector3, fov := 50.0) -> void:
	_cam.fov = fov
	_cam.position = eye
	_cam.look_at(target)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "res://_shots/preview/dragon_%s%s.jpg" % [name, _suffix]
	img.save_jpg(path, 0.88)
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var objs := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	print("[shot] ", path, "  draw_calls=", calls, " objects=", objs)


# ---------------------------------------------------------------- 场景

func _scene_straight() -> void:
	await _new_stage()
	await _shot("empty", Vector3(-1, 4.5, 15), Vector3(-1, 2.5, 0))
	var d := _serpent(12.0, Vector3(5, 3.2, 0), Vector3.RIGHT)
	d.set("swim", 0.0)
	await _frames(20)
	await _shot("straight", Vector3(-1, 4.5, 15), Vector3(-1, 2.5, 0))
	var hx: Transform3D = d.call("head_xf")
	print("[dragon] head_xf origin=", hx.origin, " fwd=", -hx.basis.z, " up=", hx.basis.y)
	# 嘴的位置打个小球看准不准
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	ball.mesh = sm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1, 0.2, 0.2)
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material_override = bm
	_stage.add_child(ball)
	ball.global_position = hx.origin
	await _shot("head", Vector3(7.5, 4.2, 4.5), Vector3(4.2, 3.0, 0), 40.0)
	d.call("set_saddle", true)
	await _frames(3)
	await _shot("saddle", Vector3(-1, 6.5, 12), Vector3(-1, 2.5, 0))


func _scene_scurve() -> void:
	await _new_stage()
	var d := _serpent(12.0, Vector3(-20, 3, 0), Vector3.RIGHT)
	var t := 0.0
	for f in 150:
		t += 1.0 / 60.0
		var x := -20.0 + t * 9.0
		d.call("drive", Vector3(x, 3.0 + sin(t * 2.0) * 0.6, sin(t * 2.6) * 3.2))
		await process_frame
	var hp: Vector3 = d.call("body_point", 0.4)
	await _shot("scurve", hp + Vector3(-2, 11, 12), hp + Vector3(0, 0, 0))
	await _shot("scurve_low", hp + Vector3(8, 2, 9), hp + Vector3(-2, 0.5, 0))


func _scene_coil() -> void:
	await _new_stage()
	var c := Vector3(0, 1.0, 0)
	var d := _serpent(13.0, DragonBody.coil_point(c, 5.0, 7.0, 2.0, 0.0), Vector3.BACK)
	var n := 200
	for f in n + 1:
		var u := float(f) / float(n)
		var p := DragonBody.coil_point(c, 5.0, 7.0, 2.0, u)
		d.call("drive", p)
		await process_frame
	await _shot("coil", c + Vector3(0, 9, 19), c + Vector3(0, 4, 0))
	await _shot("coil_top", c + Vector3(0.1, 24, 6), c + Vector3(0, 3, 0))
	# 贴身盘绕：半径 2.2 米，身子差不多绕一整圈（看截面会不会折穿）
	await _new_stage()
	var d2 := _serpent(13.0, DragonBody.coil_point(c, 2.2, 3.0, 2.0, 0.0), Vector3.BACK)
	for f in n + 1:
		var u2 := float(f) / float(n)
		d2.call("drive", DragonBody.coil_point(c, 2.2, 3.0, 2.0, u2))
		await process_frame
	await _shot("coil_tight", c + Vector3(0, 7, 12), c + Vector3(0, 2.5, 0))


func _scene_dive() -> void:
	await _new_stage()
	var d := _serpent(13.0, Vector3(0, 16, -14), Vector3(0, 0, 1))
	var a := Vector3(0, 16, -14)
	var b := Vector3(0, 16, -4)
	var g := Vector3(0, 0.6, 6)
	var t := 0.0
	var shot_mid := false
	for f in 100:
		t = float(f) / 100.0
		var p: Vector3
		if t < 0.35:
			p = a.lerp(b, t / 0.35)
		else:
			# 拐下来俯冲
			var k := (t - 0.35) / 0.65
			var q0 := b.lerp(b + Vector3(0, 2, 5), k)
			var q1 := (b + Vector3(0, 2, 5)).lerp(g, k)
			p = q0.lerp(q1, k * k)
		d.call("drive", p)
		if t > 0.4 and f % 6 == 0:
			d.call("afterimage", Color(0, 0, 0, 0), 0.5, 0.35)
		await process_frame
		if not shot_mid and t > 0.72:
			shot_mid = true
			var mp: Vector3 = d.call("body_point", 0.3)
			await _shot("dive_mid", mp + Vector3(14, -1, 2), mp)
	await _shot("dive", Vector3(14, 5, 6), Vector3(0, 4, 0))
	var hx: Transform3D = d.call("head_xf")
	print("[dragon] dive head_xf origin=", hx.origin, " fwd=", -hx.basis.z)


func _scene_ghost() -> void:
	await _new_stage()
	var s := _serpent(10.0, Vector3(5, 2.6, -3.5), Vector3.RIGHT)
	var g := _serpent(10.0, Vector3(5, 2.6, 3.5), Vector3.RIGHT, false, 0.35)
	var g2 := _serpent(10.0, Vector3(5, 2.6, 10.5), Vector3.RIGHT, false, 1.0)
	await _frames(70)
	await _shot("ghost", Vector3(-2, 8, 22), Vector3(0, 2, 3))
	await _shot("ghost_close", Vector3(4, 4, 8.5), Vector3(1, 2.6, 3.5), 45.0)
	g.call("fade", 0.0, 0.4)
	s.call("fade", 0.3, 0.3)
	await _frames(12)
	await _shot("ghost_fade", Vector3(-2, 8, 22), Vector3(0, 2, 3))
	if g2 != null:
		pass


func _scene_aw() -> void:
	await _new_stage()
	_serpent(10.0, Vector3(5, 2.6, -3.5), Vector3.RIGHT, false)
	_serpent(10.0, Vector3(5, 2.6, 3.5), Vector3.RIGHT, true)
	_serpent(10.0, Vector3(5, 2.6, 10.5), Vector3.RIGHT, true, 0.35)
	await _frames(50)
	await _shot("aw", Vector3(-2, 8, 22), Vector3(0, 2, 3))
	await _shot("aw_close", Vector3(4.5, 4, 9), Vector3(1.5, 2.6, 3.5), 45.0)


func _scene_half() -> void:
	await _new_stage()
	var key: String = HeroSkinS.player_key()
	var heroes: Array = []
	# 0 站着（平时）  1 出拳架势（平时）  2 站着（觉醒）  3 方块人（平时）
	var setups := [[Vector3(-1.6, 0, 0), "", false, key], [Vector3(0, 0, 0), "air_idle", false, key], [Vector3(1.6, 0, 0), "", true, key], [Vector3(3.2, 0, 0), "", false, ""]]
	for su: Array in setups:
		var slot := Node3D.new()
		_stage.add_child(slot)
		slot.position = su[0]
		var h: Node3D = VoxelHeroS.new({}, true, false, 1, str(su[3]))
		slot.add_child(h)
		var rig: Rig = null
		if str(su[1]) != "":
			var sword := MeshLib.make_sword(Color(0.4, 0.7, 1.0))
			sword.visible = false
			rig = Rig.new(h, sword, 1.0, -0.375, 0.72)
			rig.snap(Poses.get_pose(str(su[1])))
			rig.w_up = 1.0
			rig.w_leg = 1.0
			rig.w_up_target = 1.0
			rig.w_leg_target = 1.0
		heroes.append([h, rig, bool(su[2])])
	for f in 30:
		for e: Array in heroes:
			(e[0] as Node3D).call("animate", 1.0 / 30.0, 0.0, 0.0, false, e[1] != null)
			if e[1] != null:
				(e[1] as Rig).apply(1.0 / 30.0)
		await process_frame
	for e: Array in heroes:
		DragonBody.attach_half(e[0], bool(e[2]))
	# 龙魂：第一个人身后游的一条小灵体龙
	var spirit := _serpent(3.6, Vector3(-1.6, 2.3, 1.2), Vector3.LEFT, false, 0.35)
	for f in 40:
		for e: Array in heroes:
			(e[0] as Node3D).call("animate", 1.0 / 30.0, 0.0, 0.0, false, e[1] != null)
			if e[1] != null:
				(e[1] as Rig).apply(1.0 / 30.0)
		var a := float(f) * 0.05
		spirit.call("drive", Vector3(-1.6 + cos(a) * 1.3, 2.2 + sin(a * 1.7) * 0.2, 0.9 + sin(a) * 0.6))
		await process_frame
	await _shot("half_front", Vector3(0.8, 1.7, -4.6), Vector3(0.8, 1.15, 0), 42.0)
	await _shot("half_close", Vector3(-0.6, 1.75, -2.1), Vector3(-0.8, 1.35, 0), 40.0)
	# 游戏镜头：身后 6 米、高 2.5 米
	await _shot("half_game", Vector3(0.2, 2.6, 6.2), Vector3(0.2, 1.2, 0), 62.0)
	await _shot("half_side", Vector3(-6.0, 1.8, 1.5), Vector3(0.6, 1.2, 0), 46.0)
	# 摘掉（看渐隐）
	DragonBody.detach_half(heroes[0][0], 0.3)
	await create_timer(0.15).timeout
	await _shot("half_detach", Vector3(0.8, 1.7, -4.6), Vector3(0.8, 1.15, 0), 42.0)
	await create_timer(0.3).timeout
	print("[dragon] detached: ", DragonBody.has_half(heroes[0][0]))
	# 预热节点能建出来
	var wn := DragonBody.warm_nodes()
	print("[dragon] warm_nodes=", wn.size())
	for n: Node in wn:
		n.free()
