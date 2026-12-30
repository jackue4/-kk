extends RefCounted
## PF-185 单次事件各要多少毫秒，由 map_route.gd 的 `--mr-pf185ev=<次数>` 在涩谷里调用：站着不动，把一件事重复几遍，
## 看那一帧和后面几帧比平常多花多少，停在脚本、延迟队列还是等渲染线程。专查一次性的停顿，不算成绩。

class Clock extends Node:
	var rows: Array = []          # [帧起点, 脚本完, 出图前, 出图后]（微秒）
	var cur := PackedInt64Array([0, 0, 0, 0])

	func _init() -> void:
		process_priority = 1 << 30
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _ready() -> void:
		get_tree().process_frame.connect(func() -> void:
			if cur[0] > 0:
				rows.append(cur)
			cur = PackedInt64Array([Time.get_ticks_usec(), 0, 0, 0]))
		RenderingServer.frame_pre_draw.connect(func() -> void: cur[2] = Time.get_ticks_usec())
		RenderingServer.frame_post_draw.connect(func() -> void: cur[3] = Time.get_ticks_usec())

	func _process(_dt: float) -> void:
		cur[1] = Time.get_ticks_usec()


static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var times := maxi(int(str(route.call("_arg_of", "--mr-pf185ev=")).get_slice("=", 1)), 1)
	var raid: Object = (lv.get("_raid_glue") as Object).get("raid")
	var pl: Node3D = m.get("player")
	if OS.get_cmdline_user_args().has("--pf185-loot"):
		await _loot(route, raid, pl, tree)
		return
	var clk := Clock.new()
	tree.root.add_child(clk)
	for i in 240:
		await tree.process_frame
	var evs := {
		"rival": func() -> Array: return [raid.call("spawn_rival", pl.global_position + Vector3(20, 1.4, 20), false)],
		"hero": func() -> Array:
			var h: Node3D = (load("res://scripts/voxel_hero.gd") as GDScript).new({}, true, false, 3, "")
			pl.get_parent().add_child(h)
			h.global_position = pl.global_position + Vector3(6, 0, 6)
			return [h],
		"mob": func() -> Array:
			var had: Array = (raid.get("_mobs") as Array).duplicate()
			raid.call("spawn_guards", pl.global_position, int((raid.get("geo") as Object).call("region_of", pl.global_position)), 1, false, false)
			return (raid.get("_mobs") as Array).filter(func(x: Variant) -> bool: return not had.has(x)),
	}
	for nm: String in evs:
		for k in times:
			for i in 40:
				await tree.process_frame
			clk.rows.clear()
			for i in 30:
				await tree.process_frame
			var base := _split(clk.rows.slice(5))
			var n := clk.rows.size()
			var t := Time.get_ticks_usec()
			var made: Array = (evs[nm] as Callable).call()
			var call_ms := float(Time.get_ticks_usec() - t) / 1000.0
			for i in 9:
				await tree.process_frame
			var after: Array = []
			for i in range(n, mini(n + 7, clk.rows.size() - 1)):
				after.append(_one(clk.rows, i))
			route.call("_emit", "ev185." + nm, {"k": k, "call": snappedf(call_ms, 0.1), "base": base, "after": after})
			for o: Variant in made:
				if is_instance_valid(o):
					(raid.get("_mobs") as Array).erase(o)
					(raid.get("_rivals") as Array).erase(o)
					(o as Node).queue_free()
	clk.queue_free()


## 一帧：[整帧, 脚本, 延迟队列到出图前, 出图]
static func _one(rows: Array, i: int) -> Array:
	var a: PackedInt64Array = rows[i]
	var b: PackedInt64Array = rows[i + 1]
	return [snappedf((b[0] - a[0]) / 1000.0, 0.1), snappedf((a[1] - a[0]) / 1000.0, 0.1), snappedf((a[2] - a[1]) / 1000.0, 0.1), snappedf((b[0] - a[2]) / 1000.0, 0.1)]


static func _split(rows: Array) -> Array:
	var sum := [0.0, 0.0, 0.0, 0.0]
	for i in rows.size() - 1:
		var o := _one(rows, i)
		for j in 4:
			sum[j] += o[j]
	return sum.map(func(x: float) -> float: return snappedf(x / maxf(rows.size() - 1, 1.0), 0.1))


## `--pf185-loot`：街上摆 150 件掉落（一半 40 米内、一半 130～250 米），「流畅」档那几处收法开和关交替三遍，量显卡毫秒和绘制次数
static func _loot(route: Node, raid: Object, pl: Node3D, tree: SceneTree) -> void:
	var data: GDScript = load("res://scripts/raid_data.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var eye := tree.root.get_viewport().get_camera_3d()
	var fw := -eye.global_basis.z
	fw = Vector3(fw.x, 0.0, fw.z).normalized()
	var side := fw.cross(Vector3.UP)
	for i in 150:
		var d := 6.0 + 34.0 * float(i) / 75.0 if i < 75 else 130.0 + 120.0 * float(i - 75) / 75.0
		var at := pl.global_position + fw * d + side * rng.randf_range(-0.35, 0.35) * d
		at.y = float(raid.call("_floor", at.x, at.z, pl.global_position.y + 1.0))
		var it: Dictionary = data.call(["make_mat", "make_herb"][i % 2], i % 5) if i % 3 > 0 else data.call("make_gear", i % 5, rng)
		raid.call("_drop_item", at, it, 999.0)
	await tree.create_timer(3.0).timeout
	var parts: Array = []      # [几何, 现在的投影, 现在的远限]
	for pk: Node in (raid.get("_pickups") as Array):
		for g: GeometryInstance3D in pk.find_children("*", "GeometryInstance3D", true, false):
			parts.append([g, g.cast_shadow, g.visibility_range_end, g.get_parent() != pk])
	var vp := tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for k in 6:
		var lean := k % 2 == 0
		for e: Array in parts:
			var g: GeometryInstance3D = e[0]
			g.cast_shadow = e[1] if lean or not e[3] else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			g.visibility_range_end = e[2] if lean else 0.0
		for i in 60:
			await tree.process_frame
		var gpu := PackedFloat64Array()
		var draws := 0
		for i in 120:
			await tree.process_frame
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			draws = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		gpu.sort()
		route.call("_emit", "ev185.loot", {"lean": lean, "gpu": snappedf(gpu[60], 0.01), "draws": draws, "parts": parts.size()})
	if tree.root.get_viewport().get_texture() != null:
		tree.root.get_viewport().get_texture().get_image().save_png(str(route.call("_arg_of", "--pf185-dir=")).get_slice("=", 1).path_join("loot.png"))
