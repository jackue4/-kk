extends RefCounted
## CL-02 · 拍跑车 / 飙车 / 飞机 / 网点半透明（co_boot.gd 的 `--cl-ride` 分派到这里）
##   GAME="--city-hour=13 --cl-ride" bash _tasks/city_coast/run.sh <tag> [名字前缀,…]      → _shots/preview/co<tag>_<名>.jpg
## 故意不写 class_name。

const Skies := preload("res://scripts/city_life/cl_sky.gd")
const Clock := preload("res://scripts/world/world_clock.gd")


static func _wait(m: Node, t: float) -> void:
	var a := 0.0
	while a < t:
		await m.get_tree().process_frame
		a += m.get_process_delta_time()


static func _stand(lv: Node, m: Node, x: float, z: float, yaw: float, pitch: float, zoom: float) -> void:
	var pl: Node3D = m.get("player")
	pl.visible = true
	pl.global_position = Vector3(x, float(lv.call("ground", x, z)) + 0.1, z)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))
	(m.get("cam") as Object).call("snap", yaw, pitch, zoom)


static func run(lv: Node, m: Node, place: Callable) -> void:
	var tag := ""
	var only := PackedStringArray()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
		if a.begins_with("--only="):
			only = a.get_slice("=", 1).split(",")
	var life: Object = lv.get("life")
	var cars: Object = life.get("cars")
	var folk: Object = life.get("folk")
	var pl: Node3D = m.get("player")
	var rig: Object = m.get("cam")
	for nm: String in ["show1", "show2", "race1", "race2", "race3", "race4", "gh_man", "gh_mid", "gh_car", "gh_in", "gh_prop", "gh_tree", "sky1", "sky2", "sky3", "sky4", "sky5", "sky6", "jet", "prop", "heli", "touge", "wl_core", "wl_thin", "wl_roof", "wl_block", "wl_shop", "wl_shrine", "wl_town", "wl_stn", "wl_machi", "wl_dk", "wl_train"]:
		if not only.is_empty() and only[0] != "" and not Array(only).any(func(q: String) -> bool: return nm.begins_with(q)):
			continue
		var keep: Array = []
		if nm.begins_with("show"):
			# 跑车排一排（临时摆，直接塞进车流的画法里）
			_stand(lv, m, 360.0, 426.0, 0.0, -0.16, 5.5)
			pl.visible = false
			await _wait(m, 0.8)
			cars.call("set_process", false)
			var c3 := m.get_viewport().get_camera_3d()
			var f := -c3.global_basis.z
			f.y = 0.0
			f = f.normalized()
			var r := c3.global_basis.x
			var ks: Array = ["c_gt", "c_race", "c_tune"] if nm == "show1" else ["r_super", "r_super", "r_jeep", "r_cat"]
			for i in ks.size():
				var c: Object = cars.call("new_car")
				c.set("k", (cars.get("KINDS") as Array).find(ks[i]))
				c.set("uv", cars.call("_skin", ks[i]))
				c.set("paint", [Vector2(30 * 32 + 8, 10), Vector2(5 * 32 + 19, 30), Vector2(31 * 32 + 25, 6), Vector2(30 * 32 + 30, 32)][i])
				var p := c3.global_position + f * 8.5 + r * (float(i) - float(ks.size() - 1) * 0.5) * 3.4
				p.y = float(lv.call("ground", p.x, p.z)) + 0.03
				c.set("xf", Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z) + (0.6 if nm == "show1" else 0.5)), p))
				keep.append(c)
			(cars.get("_n") as PackedInt32Array).fill(0)
			var n := PackedInt32Array()
			n.resize((cars.get("KINDS") as Array).size())
			for q in n.size():
				((cars.get("_mi") as Array)[q] as Node3D).visible = false
			for c: Object in keep:
				var k: int = c.get("k")
				var mm: MultiMesh = (cars.get("_mm") as Array)[k]
				mm.set_instance_transform(n[k], c.get("xf"))
				mm.set_instance_custom_data(n[k], Color((c.get("uv") as Vector2).x, (c.get("uv") as Vector2).y, (c.get("paint") as Vector2).x, (c.get("paint") as Vector2).y))
				n[k] += 1
				mm.visible_instance_count = n[k]
				((cars.get("_mi") as Array)[k] as Node3D).visible = true
			await _wait(m, 0.3)
		elif nm.begins_with("race"):
			var at: Array = [[352.0, 380.0], [470.0, 472.0], [248.0, 60.0], [-230.0, 360.0]][int(nm.right(1)) - 1]
			_stand(lv, m, float(at[0]), float(at[1]), 0.0, -0.1, 6.0)
			await _wait(m, 0.6)
			var race: Object = cars.get("race")
			for q in 30:
				if bool(race.call("launch", pl.global_position)):
					break
			# 等它们开近，镜头转过去跟
			var best := 1.0e9
			for q in 1200:
				await m.get_tree().process_frame
				var ls: Array = race.get("list")
				if ls.is_empty():
					race.call("launch", pl.global_position)
					continue
				var o: Transform3D = ls[0].get("xf")
				var d := o.origin.distance_to(pl.global_position)
				var go := pl.global_position - o.origin
				rig.call("snap", atan2(go.x, go.z), -0.12, 6.0)
				if d < 19.0 or (d > best + 6.0 and best < 45.0):
					break
				best = minf(best, d)
			print("[cl-ride] %s 最近 %.0f 米，车速 %.0f" % [nm, best, float(race.get("top_v"))])
		elif nm == "gh_man" or nm == "gh_mid":
			_stand(lv, m, 360.0, 392.0, PI * 0.5, -0.12, 5.0)
			await _wait(m, 1.2)
			var ws: Array = (folk.get("folk") as Array).filter(func(w: Object) -> bool: return bool(w.get("live")) and not bool((w.get("k") as Object).get("pet")))
			for i in 100:
				var c3 := m.get_viewport().get_camera_3d()
				var d := pl.global_position - c3.global_position
				d.y = 0.0
				if i == 50:
					ws[0].set("act", null)
				i %= 2
				var w: Object = ws[i]
				var p := pl.global_position - d.normalized() * ((0.15 if i == 0 else 1.9) if nm == "gh_man" else (1.6 if i == 0 else 2.6)) + d.normalized().cross(Vector3.UP) * (0.1 if i == 0 else -0.35)
				p.y = float(lv.call("ground", p.x, p.z)) + 0.03
				w.set("act", null)
				w.set("st", 1)
				w.set("t", 99.0)
				w.set("pos", p)
				w.set("yaw", atan2(-d.x, -d.z) + 0.4)
				await m.get_tree().process_frame
		elif nm == "gh_car" or nm == "gh_in":
			_stand(lv, m, 352.0, 420.0, PI * 0.5, -0.14, 6.0)
			await _wait(m, 1.0)
			var c3 := m.get_viewport().get_camera_3d()
			var d := pl.global_position - c3.global_position
			d.y = 0.0
			d = d.normalized()
			for q in 40:
				var c: Object = (cars.get("cars") as Array)[0]
				c.set("k", 6)
				c.set("uv", Vector2.ZERO)
				c.set("lane", 0)
				c.set("fly", 5.0)
				c.set("vel", Vector3.ZERO)
				c.set("spin", Vector3.ZERO)
				var p := pl.global_position - d * (2.6 if nm == "gh_car" else 0.0)
				p.y = float(lv.call("ground", p.x, p.z)) + 0.03
				c.set("xf", Transform3D(Basis(Vector3.UP, atan2(d.x, d.z) + 1.3), p))
				await m.get_tree().process_frame
		elif nm == "gh_prop" or nm == "gh_tree":
			# 站到最近一台自动售货机 / 一棵树后面
			_stand(lv, m, 360.0, 392.0, 0.0, -0.1, 5.5)
			await _wait(m, 0.8)
			var bp := Vector3.ZERO
			var bd := 1.0e9
			if nm == "gh_prop":
				for k: Object in (life.get("props") as Object).get("kinds"):
					if str(k.get("nm")) == "vending":
						var buf: PackedFloat32Array = k.get("buf")
						for i in buf.size() / 20:
							var p := Vector3(buf[i * 20 + 3] + buf[i * 20 + 2] * 1.6, buf[i * 20 + 7], buf[i * 20 + 11] + buf[i * 20 + 10] * 1.6)
							if p.distance_to(pl.global_position) < bd:
								bd = p.distance_to(pl.global_position)
								bp = Vector3(buf[i * 20 + 3], buf[i * 20 + 7], buf[i * 20 + 11])
			else:
				var kd: Dictionary = ((lv.get("world") as Object).get("props") as Object).get("_kinds")
				for p: Vector3 in (kd["tree"] as Dictionary)["pts"]:
					if p.distance_to(pl.global_position) < bd:
						bd = p.distance_to(pl.global_position)
						bp = p
			_stand(lv, m, bp.x, bp.z + 1.9, PI, -0.05 if nm == "gh_prop" else -0.35, 5.5)
			await _wait(m, 1.0)
		elif nm.begins_with("sky"):
			# [站位, 哪一架]：把天上的时钟拨到它离得最近、又在前方 35 度仰角以内的时候
			var v: Array = [[2.0, 18.0, 6], [60.0, 1130.0, 3], [2.0, 18.0, 8], [60.0, 1130.0, 7], [60.0, 1130.0, 1], [60.0, 1130.0, -1]][int(nm.right(1)) - 1]
			_stand(lv, m, float(v[0]), float(v[1]), 0.0, 0.2, 8.0)
			await _wait(m, 1.0)
			var sk: Object = life.get("sky")
			var p0 := pl.global_position
			var bt := 0.0
			var bd := 1.0e9
			if int(v[2]) >= 0:
				for q in 2400:
					var o := Skies.pose(int(v[2]), Clock.now() + q * 0.1).origin - p0
					if o.y < Vector2(o.x, o.z).length() * 0.62 and o.length() < bd:
						bd = o.length()
						bt = q * 0.1
			sk.set("t_off", bt)
			for q in 90:
				var o := Vector3(290, 92, 1225) if int(v[2]) < 0 else Skies.pose(int(v[2]), Clock.now() + bt).origin
				o -= p0
				rig.call("snap", atan2(-o.x, -o.z), clampf(atan2(o.y, Vector2(o.x, o.z).length()) - 0.14, -0.2, 0.36), 8.0)
				await m.get_tree().process_frame
			print("[cl-ride] %s 离 %.0f 米" % [nm, bd])
		elif nm == "jet" or nm == "prop" or nm == "heli":
			pl.visible = false
			var id := 3 if nm == "jet" else (6 if nm == "prop" else 8)
			for q in 60:      # 贴着飞，从斜后方看
				var x := Skies.pose(id, Clock.now())
				var f := x.basis.z.normalized()
				var l := Vector3.UP.cross(f)
				pl.global_position = x.origin - f * 9.0 + l * (24.0 if nm == "prop" else 11.0) - Vector3(0, 2.0 if nm != "heli" else -1.0, 0)
				var o := x.origin - pl.global_position - (f * 18.0 if nm == "prop" else Vector3.ZERO)
				rig.call("snap", atan2(-o.x, -o.z), 0.08, 8.0)
				await m.get_tree().process_frame
		elif nm.begins_with("wl_"):
			await _wall_view(nm, lv, m, life)
		elif nm == "touge":
			var tr: Object = (lv.get("coast_view") as Object).get("traffic")
			for q in 30:
				await m.get_tree().process_frame
			var x: Transform3D = tr.call("fast_pose", 1)
			var p := x * Vector3(3.2, 0, -7.0)
			pl.global_position = p + Vector3(0, 1.5, 0)
			rig.call("snap", atan2(-x.basis.z.x, -x.basis.z.z), -0.1, 7.0)
			pl.visible = false
			await _wait(m, 0.12)
		await m.call("_shot", "co%s_%s" % [tag, nm])
		print("[co-shot] %s 网点 %d" % [nm, int((life.get("see") as Object).get("hits"))])
		cars.call("set_process", true)
		pl.visible = true


## 房子变网点：在 (x, z) 附近找一处「身后 2.5~9 米有墙、自己站的地方空」的位置和朝向
static func _wall_view(nm: String, lv: Node, m: Node, life: Object) -> void:
	var w: Object = lv.get("world")
	var pl: Node3D = m.get("player")
	var at: Vector2 = {"wl_core": Vector2(-38, -38), "wl_thin": Vector2(-60, 20), "wl_roof": Vector2(-90, -60), "wl_block": Vector2(360, 400), "wl_shop": Vector2(-330, -330),
		"wl_shrine": Vector2(-500, 0), "wl_town": Vector2(0, 1000), "wl_stn": Vector2(700, 900), "wl_machi": Vector2(-400, 500), "wl_dk": Vector2(-38, -38), "wl_train": Vector2(0, 0)}[nm]
	var ext: Object = lv.get("ext")
	if nm == "wl_shop" or nm == "wl_shrine":
		ext.call("teleport", "takeshita" if nm == "wl_shop" else "shrine")
		at = Vector2(pl.global_position.x, pl.global_position.z)
	if nm == "wl_machi" and lv.get("machi") != null:
		var o: Object = lv.get("machi")
		for q in 4000:
			var t := Vector2(randf_range(-900, 900), randf_range(-900, 900))
			if bool(o.call("owns", t.x, t.y)) and bool(o.call("solid_any", t.x, t.y)):
				at = t
				break
	var zoom := 8.0
	var best := Vector4(at.x, at.y, 0.0, -1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for q in 6000:
		var x := at.x + rng.randf_range(-70, 70)
		var z := at.y + rng.randf_range(-70, 70)
		var y := float(lv.call("ground", x, z)) + 1.0
		if bool(w.call("solid_any", x, z, 0.8)) or bool(w.call("solid_box_at", Vector3(x, y, z))):
			continue
		var yaw := rng.randf() * TAU
		var back := Vector3(sin(yaw), 0.25, cos(yaw))
		var n := 0
		var front := 0
		var near := 99.0
		for i in 16:
			if bool(w.call("solid_box_at", Vector3(x, y, z) + back * (0.8 + 0.5 * i))):
				n += 1
				near = minf(near, 0.8 + 0.5 * i)
			if bool(w.call("solid_box_at", Vector3(x, y, z) - back * Vector3(1, 0, 1) * (1.0 + i))):
				front += 1
		var sc := (float(n) if nm != "wl_thin" else (12.0 - absf(float(n) - 5.0) if n > 2 and not bool(w.call("solid_box_at", Vector3(x, y, z) + back * 8.3)) else 0.0)) - float(front) * 0.5 - (near if nm != "wl_thin" else 0.0)
		if n > 1 and sc > best.w or best.w < 0.0 and n > 1:
			best = Vector4(x, z, yaw, maxf(sc, 0.01))
	if nm == "wl_dk":      # 先把身后那面墙打坏，再看
		var b := Vector3(sin(best.z), 0, cos(best.z))
		var y0 := float(lv.call("ground", best.x, best.y))
		pl.global_position = Vector3(best.x, y0 + 0.1, best.y)
		(load("res://scripts/destruct.gd") as GDScript).call("blast", Vector3(best.x, y0 + 5.5, best.y) + b * 3.0 + b.cross(Vector3.UP) * 3.0, 3.0, 0.9, b)
		await _wait(m, 2.0)
	if nm == "wl_roof":
		var top := float(w.call("solid_h", best.x + sin(best.z) * 5.0, best.y + cos(best.z) * 5.0))
		_stand(lv, m, best.x + sin(best.z) * 5.0, best.y + cos(best.z) * 5.0, best.z, 0.5, zoom)
		pl.global_position.y = top + 0.1
	else:
		_stand(lv, m, best.x, best.y, best.z, -0.16, zoom)
	if nm == "wl_train":
		var car: Node3D = null
		for q in 900:
			for t: Dictionary in (lv.get("coast_view") as Node).find_child("Trains", true, false).get("trains"):
				car = (t["cars"] as Array)[1]
			var side := car.global_basis.x.normalized()
			var fr := car.global_basis.z.normalized()
			if car.get_child_count() > 0 and (car.get_child(0) as GeometryInstance3D).get_aabb().size.x > (car.get_child(0) as GeometryInstance3D).get_aabb().size.z:
				var t2 := side
				side = fr
				fr = t2
			pl.global_position = car.global_position + side * 3.4 + Vector3(0, 0.5, 0)
			(m.get("cam") as Object).call("snap", atan2(-side.x, -side.z), -0.1, zoom)
			if q == 0:
				(lv.get("coast_view") as Node).find_child("Trains", true, false).set("freeze_t", Clock.now())
			if q > 60:
				break
			await m.get_tree().process_frame
	else:
		await _wait(m, 1.6)
	var wall: Object = (life.get("see") as Object).get("wall")
	if OS.get_cmdline_user_args().has("--cl-ms"):      # 正挡着的时候这一帧多贵：GPU、算挡没挡的 CPU
		var vp := m.get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		for w2: bool in [true, false]:
			var g: Array[float] = []
			var u := 0
			wall.set("on", w2)
			if not w2:
				wall.call("_drop", (wall.get("active") as Dictionary).keys())
			for q in 50:
				await m.get_tree().process_frame
				if q > 9:
					g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			g.sort()
			if w2:
				var c := m.get_viewport().get_camera_3d().global_position
				var t0 := Time.get_ticks_usec()
				for q in 40:
					wall.call("tick", true, c, pl.global_position + Vector3(0, 0.95, 0), 0.016)
				u = (Time.get_ticks_usec() - t0) / 40
			print("[cl-ms] %s 网点%s GPU 中位 %.2f ms CPU %.2f ms" % [nm, "开" if w2 else "关（同机位，墙是实的）", g[g.size() / 2], float(u) / 1000.0])
		wall.set("on", true)
		await _wait(m, 0.6)
	print("[cl-ride] %s (%.0f, %.0f) 楼 %s 别的 %.2f 换上 %d 块 坏 %s 登记 %d 共 %.0f ms" % [nm, pl.global_position.x, pl.global_position.z, str(wall.get("ids")), float(wall.get("zone")), (wall.get("active") as Dictionary).size(), str(wall.get("bad")), int(wall.get("kinds")), float(wall.get("index_ms"))])
