extends SceneTree
## 涩谷房间视图在电脑上截图：建好城、接上天空和氛围，按机位逐张存。看手机档画面、对照开关用，不接玩家和网络。
## python -I -X utf8 _tasks/trailer/run_hidden.py . <前缀> --rendering-method gl_compatibility --resolution 1276x589
##   -s res://_tasks/perf/bs4s_shot.gd -- --web-tier --touch --pf182-mid --out=<目录绝对路径> [--hour=12] [--tag=a] [--spots=0,1]

const View := preload("res://scripts/net_v2/city_view.gd")
const SPOTS := [
	[Vector3(24, 14, 26), Vector3(-10, 0, -8)], [Vector3(3, 5, 8), Vector3(0, 0, -1)], [Vector3(40, 6, 30), Vector3(10, 4, 0)],
	[Vector3(-45, 60, 60), Vector3(0, 0, -20)], [Vector3(98, 7, -4), Vector3(98, 0, -40)], [Vector3(-401, 12, -505), Vector3(-370, 0, -470)],
	[Vector3(300, 30, -300), Vector3(240, 0, -240)], [Vector3(0, 160, 160), Vector3(0, 0, -160)], [Vector3(41, 8, 297), Vector3(60, 0, 330)],
	# 9 起：樱丘、参道、竹下通、道玄坂、浜町、花园、山道、东岸、乐园岛
	[Vector3(41, 9, 297), Vector3(80, 0, 340)], [Vector3(-760, 9, -690), Vector3(-790, 2, -725)], [Vector3(700, 7, -560), Vector3(720, 6, -640)],
	[Vector3(-690, 8, 620), Vector3(-800, 8, 600)], [Vector3(-300, 9, 1000), Vector3(-250, 0, 1060)], [Vector3(-800, 12, 1000), Vector3(-840, 0, 1030)],
	[Vector3(-522, 10, 1500), Vector3(-522, 0, 1560)], [Vector3(1100, 8, 0), Vector3(1060, 0, 40)], [Vector3(1480, 9, -400), Vector3(1540, 2, -440)],
	[Vector3(1560, 14, -330), Vector3(1540, 0, -365)],
]


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return or_else


func _run() -> void:
	var depot := root.get_node_or_null("Content")
	if depot != null and _arg("pack", "") != "":
		depot.call("ensure", _arg("pack", ""))
		print("SHOT 内容包 ", _arg("pack", ""), " ", await depot.call("wait_ready", _arg("pack", "")))
	var city: View = View.new()
	city.mobile = OS.get_cmdline_user_args().has("--touch")      # 不给就是电脑那套网格
	root.add_child(city)
	if not await city.prepare_view():
		printerr("SHOT 涩谷没建好")
		quit(1)
		return
	var cam := Camera3D.new()
	cam.far = 700.0
	cam.fov = 70.0
	root.add_child(cam)
	cam.make_current()
	city.visible = true
	city.call("_load_sky")
	var mood: Node = (load("res://scripts/city/city_mood.gd") as GDScript).new()
	mood.name = "CityMood"
	city.add_child(mood)
	mood.call("setup", city, true)
	if city.coast_view != null:
		mood.call("coast_ready", city.coast_view)
	mood.call("lamps_ready")
	var hour := float(_arg("hour", "12"))
	for m: String in ["set_hour", "debug_hour"]:
		if mood.has_method(m):
			mood.call(m, hour)
	(load("res://scripts/city/city_lite.gd") as GDScript).call("air", city.env)
	# 内容包没挂载时地面贴图取不到，按源文件补上，不然一片白
	for key: String in ["hb_grain", "hb_center", "hb_roadbed:hr_gnd"]:
		var tex := load("res://content/map_shibuya/textures/%s.png" % key.get_slice(":", 0)) as Texture2D
		var uni := key.get_slice(":", 1) if key.contains(":") else key
		city.world.mat_ground.set_shader_parameter(uni, tex)
		city.world.mat_ground.set_shader_parameter(uni + "_on", 1.0)
	city.world.mat_ground.set_shader_parameter("hb_book", load("res://content/map_shibuya/textures/hb_swatches.png"))
	city.world.mat_ground.set_shader_parameter("hb_stock", true)
	# --code=<源文件名>@<整份着色器文本的路径>：把用这个着色器的材质换成给的那份，新旧对照用
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--code="):
			_swap(a.trim_prefix("--code=").get_slice("@", 0), a.get_slice("@", 1))
	if _arg("blasts", "") != "":
		if not await _wreck(city, cam, int(_arg("blasts", "0"))):
			quit(1)
			return
	var want := _arg("spots", "")
	for i in SPOTS.size():
		if want != "" and not str(i) in want.split(","):
			continue
		var from: Vector3 = SPOTS[i][0]
		var to: Vector3 = SPOTS[i][1]
		from.y += city.floor_at(from.x, from.z)
		to.y += city.floor_at(to.x, to.z)
		cam.look_at_from_position(from, to)
		for k in 40:
			await process_frame
		(load("res://scripts/city/city_lite.gd") as GDScript).call("air", city.env)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s%02d.png" % [_arg("out", "user://"), _arg("tag", "s"), i])
	print("SHOT 完成")
	quit()


func _swap(file: String, path: String) -> void:
	var lite := load("res://scripts/city/city_lite.gd") as GDScript
	var sh := Shader.new()
	sh.code = FileAccess.get_file_as_string(path)
	var done := {}
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var list: Array = [g.material_override]
		if g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
			list.append((g as MeshInstance3D).get_active_material(0))
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null and (g as MultiMeshInstance3D).multimesh.mesh != null:
			list.append((g as MultiMeshInstance3D).multimesh.mesh.surface_get_material(0))
		for mat: Variant in list:
			if mat is ShaderMaterial and not done.has(mat) and str(lite.call("file_of", (mat as ShaderMaterial).shader)) == file:
				done[mat] = true
				(mat as ShaderMaterial).shader = sh
				if lite.get("_air") != null:
					(mat as ShaderMaterial).set_shader_parameter("air", lite.get("_air"))
	print("SHOT 换着色器 ", file, " ", done.size(), " 份")


# --blasts=N：先用固定的顺序炸 N 下、塌两栋，等碎块散完再截。顺带核对分身：每块网格里挨过打的楼都要有人画，而且只画一次
func _wreck(city: View, cam: Camera3D, n: int) -> bool:
	if city.get("dk_city") == null:
		city.call("_room_prepare_dk")
	city.call("_room_bind_dk")
	var dk: Node = city.get("dk")
	if dk == null:
		printerr("SHOT 破坏系统没接上")
		return false
	(city.get("dk_city") as Node).process_mode = Node.PROCESS_MODE_ALWAYS      # 视图没进房时整座城是停着的
	cam.look_at_from_position(Vector3(24, 60, 90), Vector3(0, 0, 0))
	var g: Object = dk.get("g")
	var rc: PackedInt32Array = g.get("b_rect")
	var near: Array = []
	for b in range(1, rc.size() / 4):
		var c := Vector2((rc[b * 4] + rc[b * 4 + 2]) * 0.5, (rc[b * 4 + 1] + rc[b * 4 + 3]) * 0.5)
		if rc[b * 4 + 2] > rc[b * 4] and c.length() < 220.0:
			near.append([c.length(), b])
	near.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var hits := 0
	for i in n:
		var b: int = near[(i * 7) % near.size()][1]
		for k in 20:
			var x := rng.randf_range(rc[b * 4], rc[b * 4 + 2])
			var z := rng.randf_range(rc[b * 4 + 1], rc[b * 4 + 3])
			var part := int(g.call("part_at", x, z))
			if part <= 0:
				continue
			var low := float(g.get("p_base")[part])
			hits += int(bool(dk.call("blast", Vector3(x, minf(low + rng.randf_range(2.0, 20.0), float(g.get("p_top")[part])), z), 7.0, 1.0, Vector3.ZERO, true, 1000 + i, 1000 + i)))
			if i % 20 == 5:
				dk.call("room_cut", int(g.get("p_bld")[part]), (low + float(g.get("p_top")[part])) * 0.5, [])
			break
		await process_frame
	for i in 6000:
		await process_frame
		if i > 1500 and int(dk.call("backlog")) == 0:
			break
	for i in 600:
		await process_frame
	print("SHOT 炸中 %d / %d，%s" % [hits, n, dk.call("stats_text")])
	print("SHOT 换过材质的网格 %d" % (dk.get("_intact") as Array).filter(func(e: Array) -> bool: return bool(e[4])).size())
	var hit := PackedByteArray(dk.get("_touched")) if dk.get("_touched") != null else PackedByteArray()
	var dkm: Array = (dk.get("_intact") as Array).map(func(e: Array) -> Material: return e[2])
	var twins := dk.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and dkm.has((c as MeshInstance3D).material_override))
	var meshes := {}
	for t: MeshInstance3D in twins:
		meshes[t.mesh] = int(meshes.get(t.mesh, 0)) + 1
	var lost := 0
	var twice := 0
	var far := 0
	var pairs := 0
	for e: Array in dk.get("_intact"):
		var mesh: Mesh = (e[0] as MeshInstance3D).mesh
		var ab: AABB = e[3]
		var ids := {}
		for s in mesh.get_surface_count():
			for uv: Vector2 in (mesh.surface_get_arrays(s)[Mesh.ARRAY_TEX_UV2] as PackedVector2Array):
				ids[int(uv.x + 0.5)] = true
		twice += int(int(meshes.get(mesh, 0)) > 1)
		for b: int in ids:
			if b <= 0 or b * 4 + 3 >= rc.size() or rc[b * 4 + 2] <= rc[b * 4]:
				continue
			pairs += 1
			# 网格里有这栋楼，它的占地框放宽 8 米却碰不到网格：挨打时就不会有分身
			if ab.position.x > rc[b * 4 + 2] + 9.0 or ab.end.x < rc[b * 4] - 8.0 or ab.position.z > rc[b * 4 + 3] + 9.0 or ab.end.z < rc[b * 4 + 1] - 8.0:
				far += 1
			if b < hit.size() and hit[b] != 0 and not meshes.has(mesh):
				lost += 1
	print("SHOT 分身 开=%s 网格 %d、分身 %d、挨过打的楼 %d、网格里的楼 %d；没人画 %d、画两次 %d、框外 %d" % [dk.get("split"), (dk.get("_intact") as Array).size(), twins.size(),
			hit.count(1), pairs, lost, twice, far])
	return lost == 0 and twice == 0 and far == 0
