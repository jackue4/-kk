extends RefCounted
## 东京 DK-03 第二版自检：寺社式矮房子（歇山顶，样式 11）/ 森 JP 塔（收分，样式 10）原来没进破坏（用户 12-14「周围的矮房子我测试破坏不了」）。
##   每栋：墙半腰炸一下 → blast 返回 true、炸点那格空了；挑一栋矮房子拍 打之前 / 打洞 / 打塌；打印 [low-check] ok / FAIL。
##   tokyo_tower_test.tscn -- --dk-low [--tag=名]，截图 _shots/preview/dklow_<名>_*.jpg
## 故意不写 class_name：load() 引用。


static func _secs(tree: SceneTree, t: float) -> void:
	var a := 0.0
	while a < t:
		await tree.process_frame
		a += tree.root.get_process_delta_time()


static func _ok(nm: String, pass_: bool, info := "") -> bool:
	print("[low-check] %s %s %s" % ["ok  " if pass_ else "FAIL", nm, info])
	return pass_


## 这栋楼（DK 楼号 b）的一格：外接框里从中心往外找部件归这栋的；edge = 找贴着外墙的那格（往外一格就不是这栋）
static func _cell(g: Object, e: Dictionary, b: int, edge: bool) -> Vector2:
	var x0 := int(e["x0"])
	var z0 := int(e["z0"])
	var x1 := int(e["x1"])
	var z1 := int(e["z1"])
	var cx := (x0 + x1) / 2
	var cz := (z0 + z1) / 2
	var best := Vector2(INF, INF)
	var bd := 1.0e9
	var bp: PackedInt32Array = g.get("p_bld")
	for z in range(z0, z1):
		for x in range(x0, x1):
			var p := int(g.call("part_at", float(x) + 0.5, float(z) + 0.5))
			if p <= 0 or bp[p] != b:
				continue
			if edge and int(g.call("part_at", float(x) + 0.5, float(z) - 0.5)) == p:
				continue
			var d := float((x - cx) * (x - cx) + (z - cz) * (z - cz))
			if d < bd:
				bd = d
				best = Vector2(float(x) + 0.5, float(z) + 0.5)
	return best


static func run(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var tb: Node = lv.get("_tb")
	if tb == null or lv.get("dk") == null:
		_ok("东京接上了 DK", false)
		return
	var tag := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
	var cam_rig: Node = m.get("cam")
	if cam_rig != null:
		cam_rig.set("capture_mouse", false)
	for c: Node in m.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var player: Node3D = m.get("player")
	if player != null:
		player.visible = false
	var city: Array = tb.get("city")
	# 每栋楼一条（切了档的楼取第一档那条）
	var blds: Array = []
	for e: Dictionary in city:
		if int(e["b"]) == int(e["i"]) + 1 and (int(e["style"]) == 11 or int(e["style"]) == 10):
			blds.append(e)
	_ok("寺社 / 收分楼进了 DK", blds.size() >= 15, "%d 栋（城里一共 %d 个部件）" % [blds.size(), city.size()])
	# ---- 1. 挑一栋矮房子拍：离铁塔近的、6～20 米高的
	var show: Dictionary = {}
	var sd := 1.0e9
	for e: Dictionary in blds:
		var hgt := 0.0
		for e2: Dictionary in city:
			if int(e2["b"]) == int(e["b"]):
				hgt = maxf(hgt, float(e2["top"]) - float(e["base"]))
		var w := float(e["x1"]) - float(e["x0"])
		if int(e["style"]) != 11 or hgt < 6.0 or hgt > 20.0 or w < 14.0 or w > 40.0:
			continue
		var d := Vector2((float(e["x0"]) + float(e["x1"])) * 0.5 - 81.0, (float(e["z0"]) + float(e["z1"])) * 0.5).length()
		if d < sd:
			sd = d
			show = e
	var g: Object = (lv.get("dk") as Object).get("g")
	if _ok("挑到一栋拍照的矮房子", not show.is_empty(), "烘焙楼号 %s" % str(show.get("bid", -1))):
		var b := int(show["b"])
		var c := _cell(g, show, b, true)
		var ctr := Vector3((float(show["x0"]) + float(show["x1"])) * 0.5, float(show["base"]), (float(show["z0"]) + float(show["z1"])) * 0.5)
		var hit := Vector3(c.x, float(show["base"]) + 2.5, c.y)
		var fc := Camera3D.new()
		fc.fov = 60.0
		fc.far = 3000.0
		lv.add_child(fc)
		var w := maxf(float(show["x1"]) - float(show["x0"]), float(show["z1"]) - float(show["z0"]))
		fc.global_position = Vector3(hit.x + w * 0.35, ctr.y + w * 0.55 + 6.0, hit.z - w * 1.05 - 8.0)
		fc.look_at(Vector3(ctr.x, ctr.y + 3.0, ctr.z), Vector3.UP)
		fc.make_current()
		await _secs(tree, 1.2)
		await m.call("_shot", "dklow_%s_0before" % tag)
		var was := bool(lv.call("solid_at", hit))
		var r1 := bool(lv.call("dx_city_blast", hit, 3.2, 1.2, Vector3(0, 0, 1), {}))
		await _secs(tree, 0.5)
		_ok("矮房子墙上打得出洞", r1 and was and not bool(lv.call("solid_at", hit)), "blast=%s 之前实心=%s 之后实心=%s @ %s" % [str(r1), str(was), str(lv.call("solid_at", hit)), str(hit.snapped(Vector3.ONE * 0.1))])
		await m.call("_shot", "dklow_%s_1hole" % tag)
		# 楼脚一圈炸断：塌
		var col0 := int((tb.get("stats") as Dictionary).get("collapses", 0))
		var x0 := float(show["x0"])
		var z0 := float(show["z0"])
		var x1 := float(show["x1"])
		var z1 := float(show["z1"])
		var k := 0
		while k < 40 and int((tb.get("stats") as Dictionary).get("collapses", 0)) == col0:
			var t := float(k) / 40.0
			var q := Vector3(lerpf(x0, x1, fmod(t * 3.0, 1.0)), float(show["base"]) + 1.0, lerpf(z0, z1, fmod(t * 7.0, 1.0)))
			lv.call("dx_city_blast", q, 5.0, 1.5, Vector3.ZERO, {"quiet": k > 2})
			k += 1
			await _secs(tree, 0.06)
		_ok("矮房子打得塌", int((tb.get("stats") as Dictionary).get("collapses", 0)) > col0, "炸了 %d 下" % k)
		await _secs(tree, 0.35)
		await m.call("_shot", "dklow_%s_2collapse" % tag)
		await _secs(tree, 2.5)
		await m.call("_shot", "dklow_%s_3after" % tag)
		fc.queue_free()
	# ---- 2. 每栋都炸一下：墙半腰那格
	var ok_n := 0
	var bad: Array = []
	for e: Dictionary in blds:
		if e == show:
			continue
		var b := int(e["b"])
		var c := _cell(g, e, b, true)
		if c.x == INF:
			bad.append(int(e["bid"]))
			continue
		var top := float(e["top"])
		for e2: Dictionary in city:
			if int(e2["b"]) == b:
				top = maxf(top, float(e2["top"]))
		var y := float(e["base"]) + clampf((top - float(e["base"])) * 0.3, 2.0, 12.0)
		var p := Vector3(c.x, y, c.y)
		var was := bool(lv.call("solid_at", p))
		var r := bool(lv.call("dx_city_blast", p, 3.0, 1.2, Vector3.ZERO, {"quiet": true}))
		await _secs(tree, 0.15)
		if r and was and not bool(lv.call("solid_at", p)):
			ok_n += 1
		else:
			bad.append("%d(%s/%s/%s)" % [int(e["bid"]), str(r), str(was), str(lv.call("solid_at", p))])
	_ok("其余每栋都打得出洞", bad.is_empty(), "%d / %d 栋，打不了：%s" % [ok_n, blds.size() - 1, str(bad)])
	await _secs(tree, 0.3)
