extends SceneTree
## PF-58 体验入口（桌面开发用，不进导出包）：照 city_test.tscn 的流程开机进涩谷，进图后确认 F10 调试面板已挂上；
## city_level.gd 的开发挂接（_mount_debug_panel）不在时由这里补挂同一个面板，保证能体验元气弹和性能曲线。
## 用法（在 xiuxian-RPG 目录）：
##   Godot --rendering-method gl_compatibility --path 游戏源码 --script res://_tasks/perf/pf58_city_panel.gd -- --sliced
##   手机档机制回归再加 --touch：…… -- --sliced --touch
## 进图后从技能页选「元气弹 · 涩谷」和建筑碰撞方式，关面板后用试招键（或 T）蓄力、出手。

const CITY := "res://scripts/city/city_test.tscn"
const PANEL := "res://_tasks/bigmap/map_debug_panel.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(CITY) != OK:
		push_error("[pf58] 涩谷测试场景载入失败")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	var city: Node = null
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			city = current_scene.get("level") as Node
			if is_instance_valid(city) and city.get("world") != null:
				break
			city = null
	if city == null:
		push_error("[pf58] 等不到涩谷关卡就绪")
		return
	# 关卡自己的挂接是 call_deferred，多等几帧再判断
	for _i in 10:
		await process_frame
	if not is_instance_valid(city):
		return
	if current_scene.has_node("GameDebugEntry"):
		print("[pf58] 使用主场景的常驻调试入口")
	elif city.get_node_or_null("MapDebugPanel") == null:
		var script := load(PANEL) as GDScript
		var panel: CanvasLayer = script.new()
		panel.name = "MapDebugPanel"
		panel.call("setup", city)
		city.add_child(panel)
		print("[pf58] 关卡未自带调试面板挂接，已由 pf58_city_panel.gd 补挂")
	else:
		print("[pf58] 调试面板已由关卡挂上")
	# 测试场景默认把鼠标交给镜头，按 F10 时面板会自己放开鼠标
	print("[pf58] 涩谷就绪：F10 开面板 → 技能 → 元气弹 · 涩谷 → 建筑碰撞；性能页打开「收集性能数据」后看全屏曲线")
