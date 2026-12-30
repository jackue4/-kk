extends SceneTree
## 独立涩谷入口自检。必须从冷包启动，否则其他地图持有的依赖会掩盖漏取和漏放。
## 由主控运行 --headless --path 游戏源码 -s res://_tasks/perf/pf117a_city.gd -- --max-lv

const Models := preload("res://scripts/creature_model.gd")
const MAP := "map_shibuya"
const MOB_KEYS := ["bat_void", "crystal_golem", "mech_gunner", "crystal_imp"]
var _errors := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content := root.get_node_or_null("Content")
	if content == null or change_scene_to_file("res://scripts/city/city_test.tscn") != OK:
		push_error("PF117A 缺少内容管理器或场景")
		quit(1)
		return
	var packs := PackedStringArray([MAP])
	for key: String in MOB_KEYS:
		packs.append(str(Models.MODEL_PACK[key]))
	_check_refs(content, packs, 0, "初始")
	var deadline := Time.get_ticks_msec() + 240_000
	var level: Node
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene == null or bool(current_scene.get("_switching")):
			continue
		level = current_scene.get("level") as Node
		if is_instance_valid(level) and bool(level.get("_load_ready")):
			break
	if not is_instance_valid(level) or not bool(level.get("_load_ready")):
		_errors.append("进图超时")
	else:
		_check_refs(content, packs, 1, "进图")
		# 桌面预览会自动回源，先验引用再逐包读取，避免文件碰巧存在就判通过。
		for key: String in MOB_KEYS:
			if Models.packed_model(key) == null:
				_errors.append(key)
		var world := level.get("world") as Node
		var props := world.get("props") as Node if world != null else null
		if props == null or not (props.get("atlas") is CompressedTexture2D):
			_errors.append("未使用烘焙图集")
		# 直接卸掉自检场景，验证关卡退树时能独立归还，无需真实回城流程代劳。
		current_scene.queue_free()
		await process_frame
		await process_frame
		_check_refs(content, packs, 0, "退场")
	print("PF117A RESULT pass=%s errors=%s" % [_errors.is_empty(), str(_errors)])
	quit(0 if _errors.is_empty() else 1)


func _check_refs(content: Node, packs: PackedStringArray, expected: int, phase: String) -> void:
	var refs := {}
	for key: String in packs:
		var count := int(content.call("refcount", key))
		refs[key] = count
		if count != expected or bool(content.call("is_ready", key)) != (expected > 0):
			_errors.append(phase + key)
	print("PF117A ", phase, " ", refs)
