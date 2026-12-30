extends RefCounted
## PF-184：摆出来的几样画面，改前改后各拍一组并排看（会动，不逐像素比，用 artifacts/pcwin-1226/sheet.py 拼图）。
## 用法：pf184_fight.gd 的 `--mr-pf184fight=look --pf184-dir=<存图目录>`。
##   wall   主角贴着楼站、镜头落在楼里，看穿墙　　break 市中心精品楼挨炸和塌　　ring 环路上车的影子
##   dry    干夜　　awake 觉醒描边和拖尾　　boss 首领登场的大字

const Room := preload("res://_tasks/sim_test/pf182_room.gd")
const Ui := preload("res://_tasks/perf/pf184_ui.gd")

static var _dir := ""


static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf184-dir="):
			_dir = a.trim_prefix("--pf184-dir=")
	DirAccess.make_dir_recursive_absolute(_dir)
	seed(184)
	var mood: Node = lv.get("_mood")
	var p := m.get("player") as Node3D
	var cam: Node = m.get("cam")
	var home := p.global_position
	var hud := _huds(tree.root)
	var world: Object = lv.get("world")
	# 穿墙：几处街口往八个方向找最近的墙，主角站到墙外，镜头朝外看，自己就落在墙里
	var n := 0
	for at: Vector2 in [Vector2(0, 14), Vector2(20, -40), Vector2(100, -10), Vector2(-60, 60)]:
		var y: float = lv.call("ground", at.x, at.y)
		var best := INF
		var dir := Vector3.ZERO
		for k in 16:
			var d := Vector3(sin(TAU * k / 16.0), 0.0, cos(TAU * k / 16.0))
			for s in range(4, 90):
				if bool(world.call("solid_box_at", Vector3(at.x, y + 3.0, at.y) + d * float(s))):
					if float(s) < best:
						best = float(s)
						dir = d
					break
		if best == INF:
			continue
		var q := Vector3(at.x, 0.0, at.y) + dir * (best - 1.6)
		q.y = float(lv.call("ground", q.x, q.z)) + 0.1
		p.global_position = q
		cam.call("snap", atan2(dir.x, dir.z), -0.2, 8.0)      # 镜头在主角身后，朝着离墙的方向看
		_vis(hud, false)
		for i in 60:
			await tree.process_frame
		await _snap(tree, "wall_%d" % n)
		_vis(hud, true)
		n += 1
	p.global_position = home
	# 虚化那条「看得见的最远」在城里各处算出来多少（起点 3600 米，小于它才省得掉）
	if lv.has_method("_sight_end"):
		var far := []
		for at: Vector2 in [Vector2.ZERO, Vector2(600, 0), Vector2(-600, 0), Vector2(0, 600), Vector2(0, -600), Vector2(500, 420)]:
			p.global_position = Vector3(at.x, float(lv.call("ground", at.x, at.y)) + 0.1, at.y)
			cam.call("snap", 0.0, -0.2, 4.0)
			for i in 6:
				await tree.process_frame
			far.append([at, lv.call("_sight_end")])
		print("PF184SIGHT 海面 ", (lv.get("coast") as Object).get("sea"), " ", far)
		p.global_position = home
	# 干夜和环路：高处和路边各看一眼，车每次不在同一处
	var eye := Room._camera(m, lv)
	_vis(hud, false)
	for h: float in [14.0, 21.0]:
		mood.call("gm_hour", h)
		for one: Array in [["ring0", 500, 420, 6.0, 60, -14], ["ring1", 560, 200, 8.0, 0, -18], ["ring2", -420, 380, 8.0, 200, -18], ["cross", 0, 40, 6.0, 0, -14]]:
			var y: float = lv.call("ground", one[1], one[2])
			eye.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(one[5]), deg_to_rad(one[4]), 0.0)), Vector3(one[1], y + float(one[3]), one[2]))
			for i in 60:
				await tree.process_frame
			await _snap(tree, "%s_%02d" % [one[0], int(h)])
	mood.call("gm_hour", 14.0)
	# 精品楼：离十字路口最近的两栋，正面吃一发再拦腰切塌
	var dkc: Object = lv.get("dk_city")
	var dk: Object = lv.get("dk")
	var picks: Array = []
	var seen := {}
	var rects: PackedInt32Array = (dk.get("g") as Object).get("b_rect")
	for e: Array in dkc.get("extra_intact"):
		var mi := e[0] as MeshInstance3D
		if not is_instance_valid(mi) or mi.mesh == null or str(mi.name).contains("_cut"):      # 镂空那块盒子小，认楼会认错
			continue
		var mid: Vector3 = (mi.global_transform * mi.get_aabb()).get_center()
		var b := int((lv.get("data") as Object).call("bid_at", mid.x, mid.z))
		if b > 0 and not seen.has(b):
			seen[b] = true      # 位置按楼表取，不按网格盒子：改后一栋拆成两块，盒子不一样
			var c := Vector3((rects[b * 4] + rects[b * 4 + 2]) * 0.5, 0.0, (rects[b * 4 + 1] + rects[b * 4 + 3]) * 0.5)
			picks.append([c.length(), c, b])
	picks.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[2] < y[2]))
	picks = [picks[0], picks[3], picks[6]] if picks.size() > 6 else picks
	for k in mini(3, picks.size()):
		var c: Vector3 = picks[k][1]
		var gy: float = lv.call("ground", c.x, c.z)
		var out := Vector3.ZERO
		var room := -1.0
		for i in 16:      # 挑一个没东西挡着、离正面最远的方向架镜头
			var d := Vector3(sin(TAU * i / 16.0), 0.0, cos(TAU * i / 16.0))
			for st in range(60, 0, -1):
				var w := Vector3(c.x, lerpf(gy + 12.0, gy + 26.0, st / 60.0), c.z) + d * float(st)
				if bool(world.call("solid_box_at", w)):
					if int((lv.get("data") as Object).call("bid_at", w.x, w.z)) == int(picks[k][2]) and 60.0 - st > room:
						room = 60.0 - st
						out = d
					break
		if out == Vector3.ZERO:
			out = Vector3(-c.x, 0.0, -c.z).normalized()
		print("PF184BREAK ", k, " 楼 ", picks[k][2], " 位置 ", c, " 方向 ", out, " 空档 ", room)
		eye.global_position = Vector3(c.x, gy + 26.0, c.z) + out * 60.0
		eye.look_at(Vector3(c.x, gy + 12.0, c.z))
		for i in 50:
			await tree.process_frame
		await _snap(tree, "break%d_0" % k)
		for s in range(58, 0, -1):      # 从镜头往里找到正面那堵墙
			var w := Vector3(c.x, gy + 12.0, c.z) + out * float(s)
			if bool(world.call("solid_box_at", w)):
				lv.call("dx_city_blast", w, 9.0, 3.0, -out, {})
				break
		await Ui._wait(tree, 0.25)
		await _snap(tree, "break%d_1" % k)
		await Ui._wait(tree, 2.5)
		await _snap(tree, "break%d_2" % k)
		if is_instance_valid(dk):
			dk.call("queue_cut", int(picks[k][2]), gy + 6.0)
		await Ui._wait(tree, 1.0)
		await _snap(tree, "break%d_3" % k)
		await Ui._wait(tree, 5.0)
		await _snap(tree, "break%d_4" % k)
	_vis(hud, true)
	(cam.get("cam") as Camera3D).make_current()
	# 觉醒：描边、拖尾、第一招
	p.call("set_weapon", "fist", true, true)
	cam.call("snap", 0.6, -0.15, 5.0)
	await Ui._wait(tree, 1.0)
	(p.get("air") as Object).set("awaken", 100.0)
	(p.get("air") as Object).call("press_awaken")
	for i in 5:
		await Ui._wait(tree, 0.9)
		await _snap(tree, "awake_%d" % i)
	(p.get("air") as Object).call("end_awaken")
	await Ui._wait(tree, 1.0)
	# 首领登场
	var boss := lv.get_node_or_null("CityBoss")
	if boss != null:
		boss.call("start")
		for i in 14:
			await Ui._wait(tree, 0.45)
			await _snap(tree, "boss_%02d" % i)
		await Ui._wait(tree, 6.0)
		await _snap(tree, "boss_fight")
		boss.call("_retreat", "test")
	eye.queue_free()
	route.call("_emit", "fight.look", {"dir": _dir, "walls": n, "breaks": picks.size()})


static func _huds(root: Node) -> Array:
	var out: Array = []
	for c: Node in root.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			out.append(c)
	return out


static func _vis(a: Array, on: bool) -> void:
	for one: Variant in a:
		if is_instance_valid(one):
			(one as Node).set("visible", on)


static func _snap(tree: SceneTree, tag: String) -> void:
	tree.paused = true
	for i in 2:
		await RenderingServer.frame_post_draw
	tree.root.get_texture().get_image().save_png("%s/%s.png" % [_dir, tag])
	tree.paused = false
