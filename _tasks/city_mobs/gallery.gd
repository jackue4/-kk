extends SceneTree
## 涩谷搜打撤怪物候选定妆：直接从 miniw_assets 读 GLB（不拷进工程），每排 5 只、每页两排，拍 _shots/preview/cmob_<页>.jpg。
## 模型统一缩到 2 米高、稍侧身；标签写编号 / 名字 / 原始尺寸 / 有哪些常用动作。
## 用法：python _tasks/trailer/run_hidden.py . _shots/cmob -s res://_tasks/city_mobs/gallery.gd [-- @attack]

const LIB := "H:/游戏资源/miniw_assets/05_生物动画/"
const PER_ROW := 4
const CANDS: Array = [
	# 机械军团（铁穹）
	["A1", "铁穹钳击兵", "铁穹钳击兵_100134/铁穹钳击兵_第三人称主体_PREFAB_body.glb"],
	["A2", "铁穹炮击兵", "铁穹炮击兵_100135/铁穹炮击兵_第三人称主体_PREFAB_body.glb"],
	["A3", "铁穹猎杀卫", "铁穹猎杀卫_100131/铁穹猎杀卫_第三人称主体_PREFAB_body.glb"],
	["A4", "铁穹焊愈卫", "铁穹焊愈卫_100132/铁穹焊愈卫_第三人称主体_PREFAB_body.glb"],
	["A5", "铁穹裂地战车", "铁穹裂地战车_100208/铁穹裂地战车_第三人称主体_PREFAB_body.glb"],
	["A6", "铁穹霸天战车", "铁穹霸天战车_100207/铁穹霸天战车_第三人称主体_PREFAB_body.glb"],
	["A7", "铁穹巨像", "铁穹巨像_100133/铁穹巨像_第三人称主体_PREFAB_body.glb"],
	["A8", "机械狗", "机械狗_110135/机械狗_第三人称主体_OMOD_body.glb"],
	["A9", "机械蝙蝠", "机械蝙蝠_110133/机械蝙蝠_第三人称主体_OMOD_body.glb"],
	["A10", "激光鸟", "激光鸟_110134/激光鸟_第三人称主体_OMOD_body.glb"],
	["A11", "武装迅猛龙", "武装迅猛龙boss_310096/武装迅猛龙boss_第三人称主体_OMOD_body.glb"],
	["A12", "机械霸王龙", "机械霸王龙boss_310099/机械霸王龙boss_第三人称主体_OMOD_body.glb"],
	["A13", "X-破城者", "X-破城者_110204/X-破城者_第三人称主体_PREFAB_body.glb"],
	# 虚空 / 异次元
	["B1", "虚空佣兵", "虚空佣兵_310100/虚空佣兵_第三人称主体_OMOD_body.glb"],
	["B2", "虚空博士", "虚空博士_310101/虚空博士_第三人称主体_OMOD_body.glb"],
	["B3", "虚空幻影-猛", "虚空幻影-猛_100069/虚空幻影-猛_第三人称主体_OMOD_body.glb"],
	["B4", "虚空幻影-迅", "虚空幻影-迅_100068/虚空幻影-迅_第三人称主体_OMOD_body.glb"],
	["B5", "星尘境虚空使徒", "星尘境虚空使徒_110035/星尘境虚空使徒_第三人称主体_OMOD_body.glb"],
	["B6", "虚空魔眼", "虚空魔眼_100232/虚空魔眼_第三人称主体_PREFAB_body.glb"],
	["B7", "小虚空魔眼", "小虚空魔眼_100244/小虚空魔眼_第三人称主体_PREFAB_body.glb"],
	["B8", "虚空豹子", "虚空豹子_100121/虚空豹子_第三人称主体_OMOD_body.glb"],
	["B9", "虚空沙漠狼", "虚空沙漠狼_100123/虚空沙漠狼_第三人称主体_OMOD_body.glb"],
	["B10", "虚空蝙蝠", "虚空蝙蝠_100122/虚空蝙蝠_第三人称主体_OMOD_body.glb"],
	# 晶化 / 异变（和 Boss 晶渊巨像同源）
	["C1", "晶石小怪", "晶石小怪_100247/晶石小怪_第三人称主体_PREFAB_body.glb"],
	["C2", "凝胶怪", "凝胶怪_100243/凝胶怪_第三人称主体_PREFAB_body.glb"],
	["C3", "符文怪", "符文怪_100066/符文怪_第三人称主体_OMOD_body.glb"],
	["C4", "出气外星人", "出气外星人_100095/出气外星人_第三人称主体_OMOD_body.glb"],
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
		out.save_jpg("res://_shots/preview/cmob_%s_%d.jpg" % [tag, page], 0.9)
		print("[shot] cmob_%s_%d" % [tag, page])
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
