extends RefCounted
## 预备阶段只传入已验证的数据，避免场景门取消时重置大厅的全局画质和相机。

static func create_view(content: Node) -> Node3D:
	var prepared := preload("res://scripts/content/level_pack.gd").prepare_tokyo(content)
	if prepared == null:
		return null
	# 原有三张 PNG 不再列入可定位的 data/ 文件。候选提交前检查已挂载的正式纹理，缺图由场景门退回。
	for entry: Array in preload("res://scripts/tokyo_tower/tt_data.gd").NEON:
		if preload("res://scripts/tokyo_tower/tt_data.gd").neon_texture(content, entry) == null:
			return null
	var script := load("res://scripts/tokyo_tower/tt_level.gd") as GDScript
	if script == null or not script.can_instantiate():
		return null
	var view: Node3D = script.new()
	view.set("data", prepared)
	view.set("room_candidate", true)
	# 视觉只借用当前联机地形的环境，取消候选或退场时随图释放。
	preload("res://scripts/net_v2/room_edge.gd").install(view, "tokyo_tower")
	# 只给联机候选装预测器。预备阶段没有本轮的有效移动，切图失败不会改旧场景坐标。
	preload("res://scripts/net_v2/motion.gd").Wall.install(view, prepared)
	# Boss 镜像挂成子节点，关卡脚本不改。载入不了只是看不见龙，不能拦住进图。
	var mirror := load("res://scripts/net_v2/zhuyin_view.gd") as GDScript
	if mirror != null and mirror.can_instantiate():
		var boss: Node3D = mirror.new()
		boss.name = "ZhuyinView"
		boss.set("level", view)
		boss.set("version", str((content.call("get_desc", "map_tokyo_tower") as Dictionary).get("map_version", "")))
		view.add_child(boss)
	else:
		push_error("[tokyo] 烛阴镜像载入失败")
	return view
