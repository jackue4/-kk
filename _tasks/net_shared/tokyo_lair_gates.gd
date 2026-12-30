extends SceneTree
## 镇守阵在运行时独立摇点，不在轮换阵表中。必须由同版实图复现两档，再把原坐标交给房间。

const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")
const PACK := "res://content/map_tokyo_tower/"


func _initialize() -> void:
	_run.call_deferred()


func _read(mobile: bool, points: Dictionary) -> Array:
	var env := await Lib.offline_geo(self, "tokyo_tower", mobile)
	if env.is_empty():
		return []
	var geo: RefCounted = env.geo
	var result := []
	for lair: Dictionary in geo.call("lairs"):
		var row: Dictionary = points.lairs[int(lair.lid)]
		var p: Vector3 = lair.pos
		if row.id != lair.id or Vector3(row.pos[0], row.pos[1], row.pos[2]) != p:
			result.clear()
			break
		var gate: Vector3 = geo.call("boss_gate_at", lair)
		if not gate.is_finite():
			result.clear()
			break
		result.append({"id": str(lair.id), "lid": int(lair.lid), "position": [gate.x, gate.y, gate.z]})
	env.level.free()
	return result


func _run() -> void:
	# 旧脚本覆盖过历史合并夹具，复验时必须指定本轮的新文件，避免误把上轮结果当成本轮证据。
	var output := Lib.arg("out")
	if not output.is_absolute_path() or FileAccess.file_exists(output):
		printerr("用 --out=<未占用的绝对路径> 指定本次导出的 JSON")
		quit(1)
		return
	var content := root.get_node("Content")
	content.call("ensure", "map_tokyo_tower")
	if not await content.call("wait_ready", "map_tokyo_tower"):
		quit(1)
		return
	var points: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PACK + "data/points.json"))
	var desc: Dictionary = content.call("get_desc", "map_tokyo_tower")
	var mobile := await _read(true, points)
	var desktop := await _read(false, points)
	content.call("release", "map_tokyo_tower")
	if mobile.is_empty() or mobile.size() != points.lairs.size() or mobile != desktop or points.mapId != "tokyo_tower":
		printerr("东京双档镇守阵不一致")
		quit(1)
		return
	var sources := {}
	for file in ["raid_kit/rk_geo.gd", "tokyo_raid/tokyo_geo.gd", "tokyo_tower/tt_level.gd", "tokyo_tower/tt_data.gd"]:
		# 检出换行因主机不同而变化，摘要只比较脚本正文。
		var text := FileAccess.get_file_as_string("res://scripts/" + file)
		if text.is_empty():
			quit(1)
			return
		sources[file] = text.replace("\r\n", "\n").sha256_text()
	var data := {"mapVersion": desc.map_version, "pointsHash": points.pointsHash,
			"geometryVersion": points.geometryVersion, "sources": sources, "gates": mobile}
	var text := JSON.stringify(data, "", true, true)
	var out := FileAccess.open(output, FileAccess.WRITE)
	if out == null:
		quit(1)
		return
	out.store_string(text + "\r\n")
	out.flush()
	var failed := out.get_error() != OK
	out.close()
	if failed or FileAccess.get_file_as_string(output) != text + "\r\n":
		printerr("写入后复读东京阵门失败")
		quit(1)
		return
	print("PF59C2 TOKYO GATES ", text)
	quit()
