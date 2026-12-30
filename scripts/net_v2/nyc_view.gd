extends RefCounted
## 观光与联机只使用同一个纽约脚本，避免继承时重新解析地图依赖。预读失败由场景门释放唯一引用。

static func create_view(content: Node, level_path: String) -> Node3D:
	var prepared := preload("res://scripts/content/level_pack.gd").prepare(content, "map_nyc")
	if prepared == null:
		return null
	var script := load(level_path) as GDScript
	if script == null or not script.can_instantiate():
		return null
	var view: Node3D = script.new()
	view.set("data", prepared)
	view.set("room_candidate", true)
	# 视觉只借用当前联机地形的环境，取消候选或退场时随图释放。
	preload("res://scripts/net_v2/room_edge.gd").install(view, "nyc")
	return view
