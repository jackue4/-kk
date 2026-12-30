extends Node
## HR 运行时自检（_tasks/city_hero/）：`Godot --path . res://scripts/city/city_test.tscn -- --max-lv --city-no-raid --hr-test [--city-hero-file=hero_test.bin] [--tag=名]`
## hr_build.gd 见到 --hr-test 就把本节点挂在自己下面。查：
##   1. 核心格子网格里不再有 kill_bids 的顶点；2. 旧楼的大屏行删掉、新的大屏行在；3. 精品楼网格建了、挂在 world 下、登记进 DK；
##   4. 拆第一栋精品楼的底层 → 塌：精品楼网格换成 DK 材质、断口以上丢掉（截图 _shots/preview/hr_<名>_*.jpg）；
##   5. 首领打完复原（city_dk.reset）：材质换回平时版、新的 DK 世界里重新登记了精品楼网格。
## 打 [hr-test] ok / FAIL，跑完退出。故意不写 class_name。

# 破坏压测随自检移出了运行目录，精品楼测试也要引用同一份脚本。
const DkBench := preload("res://_tasks/perf/dk_bench.gd")
const Destruct := preload("res://scripts/destruct.gd")

var hero: Node3D
var _fail := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[hr-test] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fail += 1


func _max_frame(tree: SceneTree, n: int) -> float:
	var mx := 0.0
	var t := Time.get_ticks_usec()
	for _i in n:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		mx = maxf(mx, float(now - t) / 1000.0)
		t = now
	return mx


func _run() -> void:
	var tree := get_tree()
	await DkBench._secs(tree, 8.0)
	var m: Node = tree.current_scene
	var lv: Node3D = hero.get("level")
	var world: Node3D = lv.get("world")
	var d: Object = lv.get("data")
	var tag := "hr_" + DkBench._arg("--tag", "t")
	var kill := {}
	for k: Variant in (hero.get("hr") as Object).get("head").get("kill_bids", []):
		kill[int(k)] = true
	# 1. 格子网格
	var left := 0
	for e: Dictionary in (world.get("_tiles_core") as Array):
		var mi: MeshInstance3D = e["mi"]
		var uv2: PackedVector2Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		for v: Vector2 in uv2:
			if kill.has(int(v.x + 0.5)):
				left += 1
	_check(left == 0 and not kill.is_empty(), "格子网格里没有被换掉的楼（剩 %d 个顶点，换 %d 栋）" % [left, kill.size()])
	# 1b. 碰撞跟墙（第三轮 trim）：挖掉的格子（原占地里、看得见的墙外）不再是实心，楼心照旧实心
	if d.has_meta("hero_trim"):
		var tr: Dictionary = d.get_meta("hero_trim")
		var bad := 0
		var core_bad := 0
		var smp: Array = tr.get("samples", [])
		for v: Vector3i in smp:
			var x := float(v.x) - float(d.get("half")) + 0.5
			var z := float(v.y) - float(d.get("half")) + 0.5
			var y := float(d.call("height", x, z)) + 1.5
			if int(d.call("bid_at", x, z)) != 0 or bool(lv.call("solid_at", Vector3(x, y, z))):
				bad += 1
			var hb: Dictionary = {}
			for e: Dictionary in ((hero.get("hr") as Object).get("head").get("blds", []) as Array):
				if int(e["bid"]) == v.z:
					hb = e
			if not hb.is_empty():
				var cx := float(hb["x"])
				var cz := float(hb["z"])
				if int(d.call("bid_at", cx, cz)) == v.z and not bool(lv.call("solid_at", Vector3(cx, float(d.call("height", cx, cz)) + 1.5, cz))):
					core_bad += 1
		_check(not smp.is_empty() and bad == 0 and core_bad == 0, "碰撞跟墙：挖 %d 格、抽 %d 栋各一格不实心（错 %d）、楼心照旧实心（错 %d）" % [int(tr.get("cut", 0)), smp.size(), bad, core_bad])
	# 2. 大屏行
	var props: Object = world.get("props")
	var new_n := 0
	var want := 0
	for row: Array in ((hero.get("hr") as Object).get("head").get("boards", []) as Array):
		want += 2 if int(row[8]) == 2 else 1      # 竖招牌两面
	for e: Array in (props.get("_board_info") as Array):
		if kill.has(int(e[0])):
			new_n += 1
	_check(new_n == want, "大屏：精品楼的牌子 %d 块（头里 %d 块；旧楼的都删了）" % [new_n, want])
	# 3. 网格 + DK 登记
	var ms: Array = hero.get("meshes")
	var dc: Node = lv.get("dk_city")
	var dk: Node = dc.get("dk")
	var reg := 0
	for e: Array in (dk.get("_intact") as Array):
		if ms.has(e[0]):
			reg += 1
	_check(not ms.is_empty() and hero.get_parent() == world and reg == ms.size(), "精品楼网格 %d 块挂在 world 下、DK 登记 %d 块" % [ms.size(), reg])
	print("[hr-test] 统计 ", hero.get("stats"))
	# 3b. 电脑档反射探针重拍一次的代价：重拍前 30 帧 / 后 8 帧里最长的一帧
	var pb: ReflectionProbe = hero.get("probe")
	if pb != null:
		var mx0 := await _max_frame(tree, 30)
		pb.position.y += 0.01
		var mx1 := await _max_frame(tree, 8)
		print("[hr-test] 反射重拍：平时最长一帧 %.1f ms、重拍那几帧最长 %.1f ms" % [mx0, mx1])
	# 4. 拆第一栋
	var b := int(((hero.get("hr") as Object).get("head").get("blds", []) as Array)[0]["bid"])
	var box: PackedInt32Array = d.get("b_box")
	var half: int = d.get("half")
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	var base := float((d.get("b_base") as PackedFloat32Array)[b])
	var top := float((d.get("b_top") as PackedFloat32Array)[b])
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var hh := top - base
	(m.get("cam") as Node).set("capture_mouse", false)
	var hidden: Array = (load("res://_tasks/perf/city_dk_test.gd") as GDScript).call("_hide_ui", m)
	var fc := DkBench._cam(lv, Vector3(cx + 40.0 + hh * 0.6, base + hh * 0.6 + 25.0, cz + 70.0 + hh * 0.6), Vector3(cx, base + hh * 0.4, cz))
	await DkBench._secs(tree, 0.8)
	await m.call("_shot", tag + "_0before")
	var mine: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in ms:
		var ab := mi.get_aabb()
		if ab.position.x <= cx and ab.end.x >= cx and ab.position.z <= cz and ab.end.z >= cz:
			mine.append(mi)
	var y := floorf((base + 4.0) / 8.0) * 8.0 + 4.0
	var x := x0 + 3.0
	while x < x1:
		var z := z0 + 3.0
		while z < z1:
			Destruct.blast(Vector3(x, y, z), 7.5, 1.0, Vector3.ZERO, {"remote": true})
			z += 9.0
		x += 9.0
	await DkBench._secs(tree, 0.9)
	await m.call("_shot", tag + "_1fall")
	var tw := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw < 15000 and (int(dk.call("collapses_pending")) > 0 or not (dk.get("_falls") as Array).is_empty()):
		await tree.process_frame
	await DkBench._secs(tree, 2.0)
	await m.call("_shot", tag + "_2after")
	var swapped := not mine.is_empty()
	for mi: MeshInstance3D in mine:
		swapped = swapped and mi.material_override == hero.get("mat_dk")
	var cut := float(dk.call("cut_of", b))
	_check(swapped and cut < top - 4.0, "拆楼 %d：精品楼网格 %d 块换成 DK 材质、断口 %.1f（楼顶 %.1f）" % [b, mine.size(), cut, top])
	# 5. 复原
	lv.call("dk_reset")      # 首领打完复原走的入口（bk_restore → level.dk_reset → city_dk.reset）
	var did: bool = dc.get("dk") != dk
	await DkBench._secs(tree, 0.6)
	await m.call("_shot", tag + "_3reset")
	var back := true
	for mi: MeshInstance3D in ms:
		back = back and mi.material_override == hero.get("mat")
	var dk2: Node = dc.get("dk")
	var reg2 := 0
	for e: Array in (dk2.get("_intact") as Array):
		if ms.has(e[0]):
			reg2 += 1
	_check(did and back and dk2 != dk and reg2 == ms.size(), "复原：材质换回 %s、新 DK 世界登记 %d / %d 块" % [back, reg2, ms.size()])
	fc.queue_free()
	for c: Node in hidden:
		(c as CanvasLayer).visible = true
	print("[hr-test] 结束：%s" % ("全过" if _fail == 0 else "%d 项 FAIL" % _fail))
	tree.quit()
