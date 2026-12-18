extends SceneTree
## 涩谷搜点（城市风格）道具候选定妆：直接从 miniw_assets 读 GLB（不拷进工程），每排 4 个、每页两排，拍 _shots/preview/csite_idle_<页>.jpg。
## 用法：python _tasks/trailer/run_hidden.py . _shots/csite -s res://_tasks/city_sites/gallery.gd

const LIB := "H:/游戏资源/miniw_assets/"
const PER_ROW := 4
const CANDS: Array = [
	["P1", "保险箱", "07_方块模型/保险箱_845/保险箱_方块模型.glb"],
	["P2", "超级保险箱", "07_方块模型/超级保险箱_846/超级保险箱_方块模型.glb"],
	["P3", "垃圾桶", "07_方块模型/垃圾桶_390114/垃圾桶_方块模型.glb"],
	["P4", "储物箱", "07_方块模型/储物箱_801/储物箱_方块模型.glb"],
	["P5", "路障雪糕筒", "07_方块模型/路障雪糕筒_390111/路障雪糕筒_方块模型.glb"],
	["P6", "急救包", "03_道具/急救包_12594/急救包_场景道具_OMOD_body.glb"],
	["P7", "学院宝箱（真）", "07_方块模型/学院宝箱（真）_390117/学院宝箱（真）_方块模型.glb"],
	["P8", "电脑", "07_方块模型/电脑_200440/电脑_方块模型.glb"],
	["P9", "花小楼冰箱", "07_方块模型/花小楼冰箱_201665/花小楼冰箱_方块模型.glb"],
	["P10", "囤积桶", "07_方块模型/囤积桶_200222/囤积桶_方块模型.glb"],
	["P11", "木箱子", "03_道具/木箱子_12298/木箱子_场景道具_OMOD_body.glb"],
	["P12", "大型储物箱（横）", "03_道具/大型储物箱（横）_1180/大型储物箱（横）_场景道具_OMOD_body.glb"],
	["P13", "再次挑战补给箱", "07_方块模型/再次挑战补给箱_999/再次挑战补给箱_方块模型.glb"],
	["P14", "初始道具补给箱", "07_方块模型/初始道具补给箱_998/初始道具补给箱_方块模型.glb"],
	["P15", "星链货运舱", "07_方块模型/星链货运舱_1098/星链货运舱_方块模型.glb"],
	["P16", "学院宝箱（怪物）", "07_方块模型/学院宝箱（怪物）_390118/学院宝箱（怪物）_方块模型.glb"],
]
const ROLES := {"100100": "待机", "100101": "走", "100111": "跑", "100105": "攻", "100107": "受击", "100106": "死"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	var want := "100100"
	for a in OS.get_cmdline_user_args():
		if str(a) == "@attack":
			want = "100105"
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.78, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.95)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 2.6, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 40)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.37, 0.4)   # 柏油路
	floor_mi.material_override = fm
	world.add_child(floor_mi)
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.position = Vector3(0, 2.2, -10.0)
	cam.look_at(Vector3(0, 1.25, 0))
	var rows: Array = []
	var i := 0
	while i < CANDS.size():
		var holder := Node3D.new()
		world.add_child(holder)
		var n := mini(PER_ROW, CANDS.size() - i)
		for j in n:
			var c: Array = CANDS[i + j]
			var slot := Node3D.new()
			holder.add_child(slot)
			slot.position = Vector3((float(j) - float(n - 1) * 0.5) * -3.1, 0, 0)
			slot.rotation.y = -0.45
			var txt := "%s %s" % [c[0], c[1]]
			var model := _load(LIB + str(c[2]))
			if model == null:
				txt += "\n读取失败"
			else:
				slot.add_child(model)
				await process_frame
				var bb := _aabb(model)
				var ap := _find_player(model)
				var have: PackedStringArray = []
				var pick := ""
				if ap != null:
					for an in ap.get_animation_list():
						for code: String in ROLES:
							if str(an).ends_with(code):
								have.append(ROLES[code])
								if code == want or (pick == "" and code == "100100"):
									pick = an
					if pick == "" and ap.get_animation_list().size() > 0:
						pick = ap.get_animation_list()[0]
					if pick != "":
						ap.play(pick)
						var a := ap.get_animation(pick)
						if a != null:
							a.loop_mode = Animation.LOOP_LINEAR
							ap.seek(a.length * 0.45, true)
				var k := 2.0 / maxf(bb.size.y, 0.001)
				k = minf(k, 2.9 / maxf(maxf(bb.size.x, bb.size.z), 0.001))
				model.scale = Vector3.ONE * k
				model.position.y = -bb.position.y * k
				txt += "\n" + " ".join(_uniq(have))
			var l := Label3D.new()
			l.text = txt
			l.font_size = 34
			l.pixel_size = 0.0075
			l.outline_size = 10
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position = Vector3(0, 2.55, 0)
			slot.add_child(l)
		await create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		rows.append(root.get_texture().get_image())
		holder.queue_free()
		await process_frame
		i += n
	# 每两排拼一页
	var page := 0
	var r := 0
	while r < rows.size():
		var a: Image = rows[r]
		var h := a.get_height()
		var out := Image.create(a.get_width(), h * 2, false, a.get_format())
		out.fill(Color(0.1, 0.1, 0.12))
		out.blit_rect(a, Rect2i(0, 0, a.get_width(), h), Vector2i.ZERO)
		if r + 1 < rows.size():
			var b: Image = rows[r + 1]
			out.blit_rect(b, Rect2i(0, 0, b.get_width(), h), Vector2i(0, h))
		out.resize(1280, int(1280.0 * out.get_height() / out.get_width()), Image.INTERPOLATE_BILINEAR)
		var tag := "idle" if want == "100100" else "atk"
		out.save_jpg("res://_shots/preview/csite_%s_%d.jpg" % [tag, page], 0.9)
		print("[shot] csite_%s_%d" % [tag, page])
		page += 1
		r += 2
	quit()


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_warning("load fail " + path)
		return null
	return doc.generate_scene(st) as Node3D


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var p := _find_player(c)
		if p != null:
			return p
	return null


func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "VisualInstance3D", true, false):
		var v := mi as VisualInstance3D
		var b: AABB = n.global_transform.affine_inverse() * v.global_transform * v.get_aabb()
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


func _uniq(a: PackedStringArray) -> PackedStringArray:
	var o: PackedStringArray = []
	for s in a:
		if not o.has(s):
			o.append(s)
	return o
