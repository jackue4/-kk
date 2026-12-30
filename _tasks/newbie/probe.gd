extends Node
## 量新手任务要用的地点：参道 / 竹下通 / 滨水步道的刷怪点、搜点、传送阵、落脚高，和参道到竹下通能开车的路（写进 qs_anchor.gd 之前先跑它）。
## python _tasks/trailer/run_hidden.py . _shots/nqp --resolution 640x360 --rendering-method gl_compatibility res://_tasks/newbie/probe.tscn -- --qa-nq --profile-tag=nqp
## 故意不写 class_name。

const Zones := preload("res://scripts/city_ext/ce_zones.gd")
const Geo := preload("res://scripts/city_raid/city_geo.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(200.0, true, false, true).timeout.connect(func() -> void: get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	var m := get_parent()
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	(m.get("net") as Node).set("port_off", 2000 + OS.get_process_id() % 400 * 10)
	m.call("_enter_level", "city")
	while m.get("level") == null or bool(m.get("_switching")):
		await get_tree().process_frame
	var lv: Node = m.get("level")
	var mgr: Node = lv.get("raid")
	var geo: RefCounted = mgr.get("geo")
	print("[p] R_IN ", Geo.R_IN, " R_MID ", Geo.R_MID, " EDGE ", Geo.EDGE)
	for g: Dictionary in mgr.get("_extracts"):
		print("[p] 阵 ", g["name"], " ", g["pos"], " 亮 ", g["active"], " kind ", g.get("kind"), " id ", g.get("id"))
	var spots := {"参道": Vector2(-720.0, -700.0), "竹下通": Vector2(720.0, -600.0), "滨水": Vector2(1036.0, -290.0)}
	var camps: Array = geo.call("camp_points")
	for k: String in spots:
		var n := 0
		for c: Dictionary in camps:
			var q: Vector3 = c["pos"]
			var d := Vector2(q.x, q.z).distance_to(spots[k])
			if d < 170.0:
				n += 1
				if bool(c.get("elite", false)) or k == "参道":
					print("[p] ", k, " 点 ", c.get("id"), " ", q.round(), " n", c["n"], " ", c["kinds"], " 精英" if bool(c.get("elite", false)) else "", " Lv", int(geo.call("level_at", q.x, q.z)), " 离中心 ", int(d))
		print("[p] ", k, " 170 米内刷怪点 ", n)
		for s: Dictionary in (mgr.get("search") as Node).get("sites"):
			var q2: Vector3 = s["pos"]
			if Vector2(q2.x, q2.z).distance_to(spots[k]) < (120.0 if k == "参道" else 60.0):
				print("[p] ", k, " 搜点 ", s["kind"], " ", q2.round())
	for v: Array in [["落点", -720.0, -590.0], ["凛", -713.0, -625.0], ["广场", -720.0, -724.0], ["石台", -720.0, -784.0], ["小满", 712.0, -490.0], ["扭蛋塔", 720.0, -628.0], ["阿岬", 1030.0, -300.0]]:
		var x := float(v[1])
		var z := float(v[2])
		print("[p] ", v[0], " (", x, ", ", z, ") 高 ", lv.call("floor_at", x, z), " 空地 ", geo.call("open_at", x, z), " Lv ", geo.call("level_at", x, z))
	for z in range(-420, -200, 12):
		var row := ""
		for x in range(984, 1064, 10):
			row += "%d " % roundi(float(lv.call("floor_at", float(x), float(z))))
		print("[p] 海边 z", z, "  x984.. ", row)
	for c: Dictionary in camps:
		var q3: Vector3 = c["pos"]
		if Vector2(q3.x, q3.z).distance_to(Vector2(1030.0, -340.0)) < 110.0 or Vector2(q3.x, q3.z).distance_to(Vector2(712.0, -480.0)) < 60.0 or Vector2(q3.x, q3.z).distance_to(Vector2(-720.0, -600.0)) < 50.0:
			print("[p] 近 ", c.get("id"), " ", q3.round(), " n", c["n"], " ", str((c["kinds"] as Array)[0]))
	_road(lv, geo)
	get_tree().quit()


## 8 米一格找一条能开车的路：离楼 ≥ 4 米，绕开异象口袋 130 米，圈里（中城 / 内城）贵 6 倍
func _road(lv: Node, geo: RefCounted) -> void:
	var a := AStarGrid2D.new()
	a.region = Rect2i(-112, -112, 224, 130)
	a.cell_size = Vector2(8.0, 8.0)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	a.update()
	var data: Object = lv.get("data")
	for i in range(-112, 112):
		for j in range(-112, 18):
			var x := float(i) * 8.0
			var z := float(j) * 8.0
			var bad := false
			for o: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
				if int(data.call("bid_at", x + o.x, z + o.y)) != 0 or absf(float(lv.call("floor_at", x + o.x, z + o.y)) - float(data.call("height", x + o.x, z + o.y))) > 0.6:
					bad = true
					break
			if bad:
				a.set_point_solid(Vector2i(i, j), true)
				continue
			var w := 1.0
			if Vector2(x, z).length() < Geo.R_MID + 20.0:
				w = 6.0
			for pk: Dictionary in Zones.POCKETS:
				if Vector2(x, z).distance_to(pk["c"]) < 130.0:
					w = 40.0
			a.set_point_weight_scale(Vector2i(i, j), w)
	var path := a.get_id_path(Vector2i(-90, -74), Vector2i(90, -60))
	print("[p] 路 ", path.size(), " 格")
	var s := ""
	for i in path.size():
		if i % 6 == 0:
			var q := path[i]
			s += "(%d,%d Lv%d) " % [q.x * 8, q.y * 8, int(geo.call("level_at", float(q.x) * 8.0, float(q.y) * 8.0))]
	print("[p] ", s)
