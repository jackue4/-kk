extends SceneTree
## 用作者脚本建整座手机档桥，保留断口随机边、孔洞和条的原值，避免在服务端重做一次多边形裁剪。
## 默认文件和 H-17 的 sf_obstacles.json 同目录；已有输出只校验，不改动任何关卡与发布包。

const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")
const Deck := preload("res://scripts/sf_boss/se_deck.gd")
const DIR := "res://../artifacts/merge-66e291062-2245/"


func _initialize() -> void:
	_run.call_deferred()


func _fail(reason: String) -> void:
	printerr("PF59D3 DECK FAIL ", reason)
	quit(1)


func _v(p: Vector3) -> Array:
	return [p.x, p.y, p.z]


func _boxes(data: Object, begin: int, end: int) -> Array:
	var fields := []
	for key: String in ["bx", "bz", "bhx", "bhz", "bc", "bs", "by0", "by1a", "by1b"]:
		fields.append(data.get(key))
	var rows := []
	for i in range(begin, end):
		var row := []
		for field: PackedFloat32Array in fields:
			row.append(field[i])
		rows.append(row)
	return rows


func _probe(level: Node3D, centers: Array) -> Array:
	# 分别测脚面、顶板、板内，不能只比较上方的最高点而漏掉桥下净空。
	var result := []
	for a: Array in centers:
		var x := float(a[0])
		var y := float(a[1])
		var z := float(a[2])
		var top := float(level.call("_sc", x, z, y - 10.0))
		result.append([level.call("floor_at", x, z, y + 0.1), top if is_finite(top) else null,
				level.call("solid_at", Vector3(x, y - 0.5, z))])
	return result


func _run() -> void:
	var path := ProjectSettings.globalize_path(DIR + "sf_deck.json").simplify_path()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			path = arg.trim_prefix("--out=").simplify_path()
	if not path.is_absolute_path() or not path.ends_with(".json"):
		_fail("输出必须为绝对路径的 JSON 文件")
		return
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		_fail("地图包未就绪")
		return
	# 查实使用的点表、战损表和当前建桥参数，防止给新桥误绑定旧障碍摘要。
	var points: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/map_sfgate/data/points.json"))
	# 换版复验必须读取本轮同目录的战损表，避免新点表配到历史验收目录里的旧障碍。
	var obs_path := path.get_base_dir().path_join("sf_obstacles.json")
	var text := FileAccess.get_file_as_string(obs_path)
	var obs: Variant = JSON.parse_string(text)
	# 缺验收原件时明确退出，避免无窗口进程因访问空字典而一直等待。
	if not points is Dictionary or not obs is Dictionary or not obs.get("data") is Dictionary or not obs.has("sha256"):
		_fail("缺少旧金山点表或 H-17 验收数据")
		return
	var rows: Dictionary = obs["data"]
	for key: String in ["mapId", "tier", "geometryVersion", "pointsHash"]:
		if not points.has(key) or not rows.has(key) or points[key] != rows[key]:
			_fail("战损与点表版本不一致 " + key)
			return
	var digest := text.get_slice(',"data":', 1).get_slice(',"checks":', 0).sha256_text()
	if digest != obs["sha256"] or points["tier"] != "mobile" or points["mapId"] != "sfgate" or not rows.get("parts") is Array or not rows.has("first"):
		_fail("H-17 战损表、点表或移动档不匹配")
		return
	var env: Dictionary = await Lib.offline_geo(self, "sfgate", true)
	if env.is_empty():
		_fail("手机档建桥失败")
		return
	var level: Node3D = env["level"]
	var data: Object = level.get("data")
	var bridge: Node3D = level.get("bridge")
	var brk: Node3D = level.get("brk")
	var first := int(rows["first"])
	var before := int(data.call("box_count"))
	if brk == null or not bool(brk.get("mobile")) or first <= 0 or before <= first or int(brk.call("count")) != (rows["parts"] as Array).size() or not text.contains('"boxes":' + JSON.stringify(_boxes(data, first, before), "", true, true)):
		_fail("手机档战损盒或道具号不符")
		return
	var deck := Deck.new()
	level.add_child(deck)
	deck.setup(level, true)
	if not deck.ready_ok:
		_fail("作者脚本拒绝该段塌桥")
		return
	deck.finish_build()
	var centers := []
	var cells := []
	var line := []
	var ds: PackedFloat32Array = bridge.get("deck_s")
	for i in ds.size():
		var p: Vector3 = bridge.call("_p", i)
		line.append([ds[i], p.x, p.y, p.z])
	for c: Dictionary in deck.cells:
		var mid: Vector2 = c["mid"]
		var poly := []
		var strips := []
		for v: Vector2 in (c["poly"] as PackedVector2Array):
			poly.append([v.x, v.y])
		if not bool(c["void"]):
			strips = deck.call("_strips", c)
		cells.append([c["i"], c["j"], c["void"], mid.x, mid.y, poly, strips, Array(c["props"])])
		centers.append(_v(deck.cell_pos(cells.size() - 1)))
	var checks := {"before": _probe(level, centers), "centers": centers}
	deck.arm()
	# 用实际作废的全局静态盒号及追加的全部斜顶盒作金样，正式读取再与整图原表相互校验。
	var removed := []
	var half: PackedFloat32Array = data.get("bhx")
	for i in before:
		if half[i] <= 0.0:
			removed.append(i)
	var added := _boxes(data, before, int(data.call("box_count")))
	var ids := []
	for c: Dictionary in deck.cells:
		var boxes: PackedInt32Array = c["boxes"]
		for index: int in boxes:
			ids.append(index)
	if added.size() != ids.size() or added.is_empty() or removed.is_empty():
		_fail("未取到真实斜顶条或桥面旧盒")
		return
	for i in ids.size():
		if ids[i] != before + i:
			_fail("桥面条顺序与关卡不符")
			return
	checks["armed"] = _probe(level, centers)
	deck.restore()
	checks["restored"] = _probe(level, centers)
	var sources := {}
	for rel: String in ["sf_boss/se_deck.gd", "sfgate/sf_bridge.gd", "sfgate/sf_data.gd", "sfgate/sf_level.gd",
			"sfgate/sf_wreck.gd", "sfgate/sf_props.gd", "destruct_kit/dk_break.gd", "destruct_kit/dk_props.gd"]:
		sources[rel] = FileAccess.get_file_as_string("res://scripts/" + rel).replace("\r\n", "\n").sha256_text()
	var body := {"schema": 1, "mapId": points["mapId"], "tier": points["tier"], "geometryVersion": points["geometryVersion"],
			"pointsHash": points["pointsHash"], "obstacleSha256": digest, "sources": sources, "first": first, "before": before,
			"s0": deck.s0, "s1": deck.s1, "origin": _v(deck.org), "dir": _v(deck.dir), "halfWidth": deck.hw,
			"roadHalfWidth": deck.rw, "trussDepth": deck.td, "rows": deck.ns, "columns": Deck.NU,
			"line": line, "holes": bridge.get("holes"), "cells": cells, "removed": removed, "boxes": added}
	var raw := JSON.stringify(body, "", true, true)
	level.free()
	var output := "{\"sha256\":\"" + raw.sha256_text() + "\",\"data\":" + raw + ",\"checks\":" + JSON.stringify(checks, "", true, true) + "}\r\n"
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_bytes(path) != output.to_utf8_buffer():
			_fail("与已有文件不一致，未覆盖 " + path)
			return
	else:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			_fail("无法写入 " + path)
			return
		file.store_buffer(output.to_utf8_buffer())
		file.close()
	print("PF59D3 DECK OK cells=%d removed=%d strips=%d sha=%s path=%s" % [cells.size(), removed.size(), added.size(), raw.sha256_text(), path])
	quit(0)
