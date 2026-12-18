extends SceneTree
## 和 --pf98-prof 同跑，按原探针的匿名键识别已接管节点，确认 Boss 战里这组耗时来自哪种节点。
## 独立入口避免正式启动脚本多一个探针分支。

const BossFx = preload("res://scripts/boss_kit/bk_fx.gd")


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	if not OS.get_cmdline_user_args().has("--pf98-prof"):
		push_error("PF-98b 匿名组诊断需同时传入 --pf98-prof")
		quit(1)
		return
	var result: Error = change_scene_to_file("res://scenes/main.tscn")
	if result != OK:
		push_error("PF-98b 无法打开主场景，错误码 %d" % result)
		quit(1)
		return
	await scene_changed
	while current_scene != null:
		await create_timer(1.0).timeout
		if current_scene == null:
			return
		var profiler: Node = current_scene.get_node_or_null("PF98Prof")
		if profiler != null:
			_count_anonymous(profiler)


func _count_anonymous(profiler: Node) -> void:
	var fx_count: int = 0
	var fx_active: int = 0
	var other_count: int = 0
	# 沿用原探针的取样名单和键，避免把未计时节点算进去。池中停处理的空闲节点单独记。
	for entry: Variant in profiler.get("_taken_proc") as Array:
		# 扫描间隔内可能有特效刚回收，先验实例再转节点类型。
		if not is_instance_valid(entry):
			continue
		var n: Node = entry
		if not n.is_inside_tree() or not n.can_process():
			continue
		if str(profiler.call("_key", n)) != "?::<内部类 @Node3D>":
			continue
		var fx: BossFx.Fx = n as BossFx.Fx
		if fx == null:
			other_count += 1
		else:
			fx_count += 1
			if fx.on:
				fx_active += 1
	if fx_count > 0 or other_count > 0:
		print("PF98B ANON fx=%d fx_active=%d other=%d" % [fx_count, fx_active, other_count])

