extends SceneTree
## 旧金山战损大桥（SF-02）道具候选定妆：直接从 miniw_assets 读 GLB（不拷进工程），每排 4 个、每页两排，拍 _shots/preview/wgal_idle_<页>.jpg。
## 用法：python _tasks/trailer/run_hidden.py . _shots/wgal -s res://_tasks/sfgate/wreck_gallery.gd

const LIB := "H:/游戏资源/miniw_assets/"
const PER_ROW := 4
const CANDS: Array = [
	["W1", "石柱", "07_方块模型/石柱_1755/石柱_方块模型.glb"],
	["W2", "柱顶", "07_方块模型/柱顶_1756/柱顶_方块模型.glb"],
	["W3", "沙石柱", "07_方块模型/沙石柱_599/沙石柱_方块模型.glb"],
	["W4", "岩石", "07_方块模型/岩石_104/岩石_方块模型.glb"],
	["W5", "礁石", "07_方块模型/礁石_25/礁石_方块模型.glb"],
	["W6", "青石", "07_方块模型/青石_105/青石_方块模型.glb"],
	["W7", "风蚀岩", "07_方块模型/风蚀岩_19/风蚀岩_方块模型.glb"],
	["W8", "深积岩", "07_方块模型/深积岩_23/深积岩_方块模型.glb"],
	["W9", "散落的石块", "07_方块模型/散落的石块_110/散落的石块_方块模型.glb"],
	["W10", "碎石堆", "07_方块模型/碎石堆_107/碎石堆_方块模型.glb"],
	["W11", "碎石块", "07_方块模型/碎石块_505/碎石块_方块模型.glb"],
	["W12", "神秘的岩石", "07_方块模型/神秘的岩石_200252/神秘的岩石_方块模型.glb"],
	["W13", "裂纹石砖", "07_方块模型/裂纹石砖_502/裂纹石砖_方块模型.glb"],
	["W14", "混凝土", "07_方块模型/混凝土_99/混凝土_方块模型.glb"],
	["W15", "水泥块", "07_方块模型/水泥块_666/水泥块_方块模型.glb"],
	["W16", "基石-混凝土", "07_方块模型/基石-混凝土_960/基石-混凝土_方块模型.glb"],
	["W17", "现代路灯", "07_方块模型/现代路灯_900/现代路灯_方块模型.glb"],
	["W18", "古典路灯", "07_方块模型/古典路灯_899/古典路灯_方块模型.glb"],
	["W19", "路障雪糕筒", "07_方块模型/路障雪糕筒_390111/路障雪糕筒_方块模型.glb"],
	["W20", "垃圾桶", "07_方块模型/垃圾桶_390114/垃圾桶_方块模型.glb"],
	["W21", "炸药桶", "07_方块模型/炸药桶_834/炸药桶_方块模型.glb"],
	["W22", "浮桶", "07_方块模型/浮桶_1190/浮桶_方块模型.glb"],
	["W23", "囤积桶", "07_方块模型/囤积桶_200222/囤积桶_方块模型.glb"],
	["W24", "压缩气罐（氧气）", "07_方块模型/压缩气罐（氧气）_1048/压缩气罐（氧气）_方块模型.glb"],
	["W25", "木箱", "07_方块模型/木箱_200370/木箱_方块模型.glb"],
	["W26", "储物箱", "07_方块模型/储物箱_801/储物箱_方块模型.glb"],
	["W27", "大型储物箱（横）", "07_方块模型/大型储物箱（横）_1180/大型储物箱（横）_方块模型.glb"],
	["W28", "星链货运舱", "07_方块模型/星链货运舱_1098/星链货运舱_方块模型.glb"],
	["W29", "保险箱", "07_方块模型/保险箱_845/保险箱_方块模型.glb"],
	["W30", "再次挑战补给箱", "07_方块模型/再次挑战补给箱_999/再次挑战补给箱_方块模型.glb"],
	["W31", "囤积箱", "07_方块模型/囤积箱_200221/囤积箱_方块模型.glb"],
	["W32", "物资罐", "07_方块模型/物资罐_747/物资罐_方块模型.glb"],
	["W33", "铁丝网", "07_方块模型/铁丝网_1112/铁丝网_方块模型.glb"],
	["W34", "铸铁栅栏", "07_方块模型/铸铁栅栏_526/铸铁栅栏_方块模型.glb"],
	["W35", "暗影铁栏", "07_方块模型/暗影铁栏_200250/暗影铁栏_方块模型.glb"],
	["W36", "钢桁架", "07_方块模型/钢桁架_181/钢桁架_方块模型.glb"],
	["W37", "修补铁板", "07_方块模型/修补铁板_390113/修补铁板_方块模型.glb"],
	["W38", "锈铁板", "07_方块模型/锈铁板_1114/锈铁板_方块模型.glb"],
	["W39", "镂空铁板", "07_方块模型/镂空铁板_1109/镂空铁板_方块模型.glb"],
	["W40", "警示铁块", "07_方块模型/警示铁块_150917/警示铁块_方块模型.glb"],
	["W41", "帐篷", "07_方块模型/帐篷_484/帐篷_方块模型.glb"],
	["W42", "简易睡袋", "07_方块模型/简易睡袋_828/简易睡袋_方块模型.glb"],
	["W43", "篝火", "07_方块模型/篝火_1200/篝火_方块模型.glb"],
	["W44", "掩埋的机械", "07_方块模型/掩埋的机械_598/掩埋的机械_方块模型.glb"],
	["W45", "机翼", "07_方块模型/机翼_1094/机翼_方块模型.glb"],
	["W46", "标准车轮", "07_方块模型/标准车轮_150923/标准车轮_方块模型.glb"],
	["W47", "大型车轮", "07_方块模型/大型车轮_150924/大型车轮_方块模型.glb"],
	["W48", "底盘框架", "07_方块模型/底盘框架_150920/底盘框架_方块模型.glb"],
	["W49", "破损的祭坛", "07_方块模型/破损的祭坛_200251/破损的祭坛_方块模型.glb"],
	["W50", "海神像（破）", "07_方块模型/海神像（破）_1193/海神像（破）_方块模型.glb"],
	["W51", "无名纪念碑", "07_方块模型/无名纪念碑_585/无名纪念碑_方块模型.glb"],
	["W52", "石碑", "07_方块模型/石碑_1201/石碑_方块模型.glb"],
	["W53", "警示散热铁块", "07_方块模型/警示散热铁块_150915/警示散热铁块_方块模型.glb"],
	["W54", "旧铁块", "07_方块模型/旧铁块_1120/旧铁块_方块模型.glb"],
	["W55", "条纹锈铁板", "07_方块模型/条纹锈铁板_1115/条纹锈铁板_方块模型.glb"],
	["W56", "铁门", "07_方块模型/铁门_814/铁门_方块模型.glb"],
	["W57", "机械车间", "07_方块模型/机械车间_1085/机械车间_方块模型.glb"],
	["W58", "车身方块（测试用）", "07_方块模型/车身方块（测试用）_1082/车身方块（测试用）_方块模型.glb"],
	["W59", "铁梯子", "07_方块模型/铁梯子_390112/铁梯子_方块模型.glb"],
	["W60", "厚铁板", "07_方块模型/厚铁板_1108/厚铁板_方块模型.glb"],
	["W61", "锈铁门", "07_方块模型/锈铁门_1111/锈铁门_方块模型.glb"],
	["W62", "镂空锈铁板", "07_方块模型/镂空锈铁板_1116/镂空锈铁板_方块模型.glb"],
	["W63", "荧光灯", "07_方块模型/荧光灯_1118/荧光灯_方块模型.glb"],
	["W64", "实验室灯", "07_方块模型/实验室灯_1110/实验室灯_方块模型.glb"],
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
				txt += "\n%.2f x %.2f x %.2f" % [bb.size.x, bb.size.y, bb.size.z]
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
		out.save_jpg("res://_shots/preview/wgal_%s_%d.jpg" % [tag, page], 0.9)
		print("[shot] wgal_%s_%d" % [tag, page])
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
