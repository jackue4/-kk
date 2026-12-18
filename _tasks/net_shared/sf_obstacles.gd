extends SceneTree
## H-17 必须用手机档搭完整座桥。复制随机种子或只读 collision.bin.gz 都会漏掉运行时追加的战损盒。
## 默认写入本地验收目录，已有文件只比对。可用 -- --out=绝对路径 另存一次独立导出。

const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")
const OUTPUT := "res://../artifacts/merge-66e291062-2245/sf_obstacles.json"


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	printerr("PF59D3 FAIL ", reason)
	quit(1)


func _sample(level: Node3D, rows: Array) -> Array:
	# 按盒中心核对脚下、顶板和实心。用单精度点，避免把脚本里的 Vector3 还原成另一处位置。
	var checks := []
	for row: Array in rows:
		var p := Vector3(float(row[0]), (float(row[6]) + 0.5 * (float(row[7]) + float(row[8]))) * 0.5, float(row[1]))
		var y := float(row[6]) - 0.05
		var ceiling := float(level.call("_sc", p.x, p.z, y))
		checks.append([level.call("floor_at", p.x, p.z, y), ceiling if is_finite(ceiling) else null, level.call("solid_at", p)])
	return checks


func _run() -> void:
	var path := ProjectSettings.globalize_path(OUTPUT).simplify_path()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			path = arg.trim_prefix("--out=").simplify_path()
	if not path.is_absolute_path() or not path.ends_with(".json"):
		_fail("输出必须是绝对路径的 JSON 文件")
		return
	# 关卡按内容包查询每个文件，冷进程也要先等包就绪，不能依赖其他自检的缓存。
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		_fail("旧金山内容包未就绪")
		return
	var fixed: RefCounted = (load("res://scripts/sfgate/sf_data.gd") as GDScript).new()
	if not bool(fixed.call("load_all")):
		_fail("静态地图读取失败")
		return
	var first := int(fixed.call("box_count"))
	var points: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/map_sfgate/data/points.json"))
	if not points is Dictionary or points.get("tier") != "mobile" or points.get("mapId") != "sfgate":
		_fail("点表未按手机档登记")
		return
	var env: Dictionary = await Lib.offline_geo(self, "sfgate", true)
	if env.is_empty():
		_fail("手机档建桥失败")
		return
	var level: Node3D = env["level"]
	var data: Object = level.get("data")
	var brk: Node3D = level.get("brk")
	if brk == null or not bool(brk.get("mobile")) or int(data.call("box_count")) <= first:
		_fail("缺少战损布景或可破组件")
		return
	var rows := []
	var fields := []
	for key: String in ["bx", "bz", "bhx", "bhz", "bc", "bs", "by0", "by1a", "by1b"]:
		fields.append(data.get(key))
	for i in range(first, int(data.call("box_count"))):
		var row := []
		for field: PackedFloat32Array in fields:
			row.append(field[i])
		rows.append(row)
	var lo: PackedVector3Array = brk.get("lo")
	var hi: PackedVector3Array = brk.get("hi")
	var kinds: PackedByteArray = brk.get("kind")
	var hp: PackedFloat32Array = brk.get("hp")
	var boxes: Array = brk.get("boxes")
	var parts := []
	var owners := {}
	# 道具号从一开始，盒号从零开始。没有实心盒的道具仍占号，否则后面所有材质都会错位。
	for i in range(1, int(brk.call("count")) + 1):
		var ids: PackedInt32Array = boxes[i]
		for box: int in ids:
			if box < first or box >= first + rows.size() or owners.has(box):
				_fail("盒号越界或重复归属 %d" % box)
				return
			owners[box] = i
		parts.append([kinds[i], hp[i], lo[i].x, lo[i].y, lo[i].z, hi[i].x, hi[i].y, hi[i].z, Array(ids)])
	var sources := {}
	for rel: String in ["sfgate/sf_level.gd", "sfgate/sf_bridge.gd", "sfgate/sf_data.gd", "sfgate/sf_wreck.gd",
			"sfgate/sf_props.gd", "destruct_kit/dk_break.gd", "destruct_kit/dk_props.gd"]:
		sources[rel] = FileAccess.get_file_as_string("res://scripts/" + rel).replace("\r\n", "\n").sha256_text()
	var body := {"schema": 1, "mapId": points["mapId"], "tier": points["tier"], "geometryVersion": points["geometryVersion"],
			"pointsHash": points["pointsHash"], "first": first, "boxes": rows, "parts": parts, "sources": sources}
	# 校验样本独立于联机摘要。实测全碎后仍在的障碍必须保留，不能把整张布景表一次清空。
	var raw := JSON.stringify(body, "", true, true)
	var before := _sample(level, rows)
	brk.set("debris", null)
	brk.set("chain_fn", Callable())
	for i in range(1, parts.size() + 1):
		if not (boxes[i] as PackedInt32Array).is_empty():
			brk.call("smash", i, lo[i])
	var after := _sample(level, rows)
	level.free()
	var text := "{\"sha256\":\"" + raw.sha256_text() + "\",\"data\":" + raw + ",\"checks\":" + JSON.stringify([before, after], "", true, true) + "}\r\n"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_bytes(path) != text.to_utf8_buffer():
			_fail("与原文件不一致，未覆盖 " + path)
			return
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_fail("无法写入 " + path)
			return
		file.store_buffer(text.to_utf8_buffer())
		file.close()
	print("PF59D3 OK first=%d boxes=%d owned=%d parts=%d sha=%s path=%s" % [first, rows.size(), owners.size(), parts.size(), raw.sha256_text(), path])
	quit(0)
