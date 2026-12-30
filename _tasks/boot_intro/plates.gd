extends RefCounted
## 循环段底图：涩谷路口航拍，机位锁死，世界停住，早 / 中 / 晚各拍四块拼成一张高清的，外加一张远近图。大屏四角由 bake.py 从图里量。
## 由 city_shot.gd 的 run 命令现场跑（python city.py 总览.jpg res://_tasks/boot_intro/plates.gd morning,noon,evening），拍完跑 bake.py plates 拼图进原稿目录，再跑 bake.py city。
const EYE := [26.0, 40.5, 40.0]
const LOOK := [-25.0, 22.6, -2.0]
const FOV := 59.0
const HOURS := {"morning": 5.92, "noon": 12.15, "evening": 19.08}
# 涩谷站前大楼（195 号楼）朝路口的三块屏：[屏心, 宽, 高]，照 content/map_shibuya/data/hero.bin 的 boards 行
const LEDS := [[Vector3(-46.369, 29.3, 33.963), 18.0, 10.0], [Vector3(-45.528, 17.35, 26.348), 11.0, 6.2], [Vector3(-47.175, 12.68, 41.262), 11.0, 6.2]]
const N := Vector3(0.994, 0.0, 0.11)


static func run(tool: SceneTree) -> void:
	var lv: Node3D = tool.get("lv")
	var held: Array[Node] = []      # 车和人：三张里要站在同一个地方
	for n in lv.find_children("*", "", true, false):
		var s: Script = n.get_script()
		if s == null:
			continue
		if s.resource_path.ends_with("cl_sky.gd"):
			(n as Node3D).visible = false
		if "_petals" in n and n.get("_petals") is Node3D:      # 飘着的花瓣会糊在楼上，画面里另画
			(n.get("_petals") as Node3D).layers = 0
		if s.resource_path.get_file() in ["cl_cars.gd", "cl_folk.gd", "cl_race.gd"]:
			held.append(n)
	var nrm := N.normalized()
	var bs := Basis(Vector3.UP.cross(nrm).normalized(), Vector3.UP, nrm)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	var boards: Array[Node] = []
	for l: Array in LEDS:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(l[1], l[2])
		mi.mesh = q
		mi.material_override = black
		lv.add_child(mi)
		mi.global_transform = Transform3D(bs, (l[0] as Vector3) + nrm * 0.31)
		boards.append(mi)
	var one := {"eye": EYE, "look": LOOK, "fov": FOV}
	Engine.time_scale = 1.0
	await tool.call("_shoot", _with(one, {"name": "warm", "hour": 12.15, "wait": 4.0}))
	for n in held:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	for h: String in HOURS:
		# 楼、路灯、环境光是慢慢跟上时辰的：先让城市自己走几秒，再把时间停住拍四块（停了屏幕广告才不会在拼缝上错开）
		Engine.time_scale = 1.0
		tool.paused = false
		await tool.call("_shoot", _with(one, {"name": "warm", "hour": HOURS[h], "wait": 3.5, "thumb": 0}))
		Engine.time_scale = 0.0
		await tool.call("_shoot", _with(one, {"name": h, "hour": HOURS[h], "wait": 1.0, "still": 1, "depth": int(h == "noon")}))
		for i in 4:
			await tool.call("_shoot", _with(one, {"name": "%s_%d" % [h, i], "hour": HOURS[h], "wait": 0.6, "still": 1, "thumb": 0,
				"sub": [0.25 + 0.5 * (i % 2), 0.25 + 0.5 * (i / 2), 0.5]}))
	Engine.time_scale = 1.0
	tool.paused = false
	for n in held:
		n.process_mode = Node.PROCESS_MODE_INHERIT
	for b in boards:
		b.queue_free()


static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	var d := a.duplicate()
	d.merge(b, true)
	return d
