extends Node
## 搜点光效的实景截图（2026-12-16，配 scripts/raid_search.gd / city_raid/city_wild_marks.gd）：
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/sites --resolution 1280x720 res://_tasks/loot_beam/site_shots.tscn -- --max-lv [--tag=web]
## 进涩谷，五种搜点各站到跟前拍一张（site_<kind>），再拍：搜过的样子、宝库破禁、刷新还原、远处的宝地光柱、开关光效的绘制次数。
## 出图 _shots/preview/site[_<tag>]_*.jpg。故意不写 class_name。

var main: Node
var level: Node3D
var mgr: Node
var player: Node3D
var cam: Node
var tag := ""
var fails := 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = "_" + a.substr(6)
	main = get_parent()
	if OS.get_cmdline_user_args().has("--ab-off"):      # 对照：一进场就拿掉宝地光柱和所有搜点（看别的画面毛病是不是它们带来的）
		get_tree().node_added.connect(func(n: Node) -> void:
			if n.name == &"WildMarks" or (n.get_script() != null and str((n.get_script() as Script).resource_path).ends_with("raid_search.gd")):
				n.process_mode = Node.PROCESS_MODE_DISABLED
				if n.name == &"WildMarks":
					n.queue_free.call_deferred())
	_run.call_deferred()


func _wait(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _check(ok: bool, what: String) -> void:
	print("[site] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails += 1


func _find_level() -> Node3D:
	for c: Node in main.get_children():
		if c is Node3D and c.has_method("floor_at") and c.get("raid") != null and is_instance_valid(c.get("raid")):
			return c as Node3D
	return null


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("res://_shots/preview/site%s_%s.jpg" % [tag, n], 0.9)
	print("[site] 出图 site%s_%s" % [tag, n])


func _clear() -> void:
	for mb: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()


## 站到离 at 有 back 米的空地上看着它
func _stand(at: Vector3, back: float) -> void:
	var best := at + Vector3(back, 0.0, 0.0)
	for i in 16:
		var q := at + Vector3(back, 0.0, 0.0).rotated(Vector3.UP, TAU * float(i) / 16.0)
		if absf(float(level.call("floor_at", q.x, q.z, at.y + 1.0)) - at.y) < 1.0 \
				and absf(float(level.call("floor_at", lerpf(q.x, at.x, 0.5), lerpf(q.z, at.z, 0.5), at.y + 1.0)) - at.y) < 1.0 \
				and absf(float(level.call("floor_at", lerpf(q.x, at.x, -0.5), lerpf(q.z, at.z, -0.5), at.y + 1.0)) - at.y) < 1.5:
			best = q
			break
	player.global_position = Vector3(best.x, float(level.call("floor_at", best.x, best.z, at.y + 1.0)) + 0.05, best.z)
	player.set("velocity", Vector3.ZERO)
	var d := at - best
	cam.set("yaw", atan2(-d.x, -d.z))
	cam.set("pitch", -0.12)


func _shader_of(n: Node, key: String) -> String:
	if not n.has_meta(key):
		return "没有"
	return ((n.get_meta(key) as MeshInstance3D).material_override as ShaderMaterial).shader.resource_path.get_file()


func _run() -> void:
	var t := 0.0
	while t < 150.0:
		level = _find_level()
		if level != null and not bool(main.get("_switching")):
			break
		await get_tree().process_frame
		t += get_process_delta_time()
	if level == null:
		_check(false, "没进到涩谷")
		get_tree().quit()
		return
	mgr = level.get("raid")
	player = level.get("player")
	cam = level.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(2.0)
	var search: Node = mgr.get("search")
	var sites: Array = search.get("sites")
	if OS.get_cmdline_user_args().has("--ab-off"):
		for s0: Dictionary in sites:
			if is_instance_valid(s0["node"]):
				(s0["node"] as Node3D).visible = false
		for k0: String in ["jar", "herb"]:
			for s1: Dictionary in sites:
				if str(s1["kind"]) == k0:
					_stand(s1["pos"], 10.0)
					break
			await _wait(1.5)
			for s4: Dictionary in sites:
				if is_instance_valid(s4["node"]):
					(s4["node"] as Node3D).visible = false
			await _shot("ab_" + k0)
		get_tree().quit()
		return
	var pick := {}
	for s: Dictionary in sites:
		var k := str(s["kind"])
		s["guard"] = true
		if not pick.has(k):
			pick[k] = s
	for k2: String in ["jar", "herb", "grave", "urn", "vault"]:
		if not pick.has(k2):
			_check(false, "图上没有 " + k2)
			continue
		var s2: Dictionary = pick[k2]
		_stand(s2["pos"], 10.0)
		await _wait(1.6)
		_clear()
		await _wait(0.3)
		var n: Variant = s2["node"]
		_check(is_instance_valid(n) and _shader_of(n, "beam") == "loot_beam.gdshader" and _shader_of(n, "ring") == "loot_ring.gdshader",
				"%s：光柱 %s、法阵 %s" % [k2, _shader_of(n, "beam"), _shader_of(n, "ring")])
		await _shot(k2)
		if k2 == "jar":
			search.call("_dress_done", s2)
			await _wait(0.2)
			_check(not ((n as Node).get_meta("beam") as Node3D).visible, "搜过：光柱灭")
			await _shot("jar_done")
			search.call("_dress_fresh", s2)
			_check(((n as Node).get_meta("beam") as Node3D).visible, "刷新：光柱重新亮")
		if k2 == "vault":
			search.call("_vault_alarm", s2)
			await _wait(0.3)
			_clear()
			await _wait(0.2)
			await _shot("vault_alarm")
			search.call("_dress_fresh", s2)
			var bm: MeshInstance3D = (n as Node).get_meta("beam")
			_check(bm.scale.is_equal_approx(Vector3.ONE) and is_equal_approx(bm.position.y, 35.0), "刷新：宝库光柱缩回原样")
			await _wait(1.0)
			# 光效开 / 关：绘制次数、帧时
			var rs: Array = []
			for on: bool in [true, false]:
				for s3: Dictionary in sites:
					if is_instance_valid(s3["node"]):
						((s3["node"] as Node).get_meta("beam") as Node3D).visible = on
						((s3["node"] as Node).get_meta("ring") as Node3D).visible = on
				await _wait(0.6)
				var f0 := Engine.get_process_frames()
				var u0 := Time.get_ticks_usec()
				await _wait(2.0)
				rs.append([RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
						float(Time.get_ticks_usec() - u0) / 1000.0 / float(Engine.get_process_frames() - f0)])
			print("[site] 搜点光效 开 %d 次绘制 / %.2f ms，关 %d 次 / %.2f ms" % [int(rs[0][0]), float(rs[0][1]), int(rs[1][0]), float(rs[1][1])])
	var wm: Node = null
	for c: Node in level.find_children("WildMarks", "", true, false):
		wm = c
	if wm == null:
		_check(false, "没有宝地光柱")
	else:
		var marks: Array = wm.get("marks")
		_check(marks.size() > 0, "宝地光柱 %d 道" % marks.size())
		for dist: float in [160.0, 600.0]:
			var mk: Dictionary = marks[0]
			var at: Vector3 = mk["pos"]
			var dir := Vector3(-at.x, 0.0, -at.z).normalized()
			var eye := at + dir * dist + Vector3.UP * 45.0
			var c3 := Camera3D.new()
			c3.fov = 60.0
			c3.far = 4000.0
			add_child(c3)
			c3.look_at_from_position(eye, at + Vector3.UP * 60.0)
			c3.make_current()
			await _wait(0.8)
			await _shot("wild_%d" % int(dist))
			if dist < 200.0:
				(mk["site"] as Dictionary)["done"] = true
				(mk["site"] as Dictionary)["done_t"] = float(search.get("clock"))
				await _wait(0.8)
				_check(not bool(mk["on"]), "宝地搜完：远处光柱灭")
				await _shot("wild_off")
				(mk["site"] as Dictionary)["done"] = false
				await _wait(0.8)
			c3.queue_free()
	print("[site] 结果 ", "全部通过" if fails == 0 else "失败 %d 项" % fails)
	await _wait(0.3)
	get_tree().quit()
