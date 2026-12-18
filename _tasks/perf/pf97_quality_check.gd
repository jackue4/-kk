extends SceneTree
## PF-97 Q1 自检：开机进涩谷，打开调试面板画面页，依次切 低 / 中 / 高 / 极高，打印各档实际生效的值，然后退出。
## 用法（在 xiuxian-RPG 目录）：
##   Godot --path 游戏源码 --rendering-method forward_plus --script res://_tasks/perf/pf97_quality_check.gd -- --sliced
##   网页同档对照：把 forward_plus 换成 gl_compatibility，-- 后加 --web-tier

const CITY := "res://scripts/city/city_test.tscn"
const PANEL := "res://_tasks/bigmap/map_debug_panel.gd"
const Quality := preload("res://_tasks/bigmap/map_quality.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(CITY) != OK:
		push_error("[pf97] 涩谷测试场景载入失败")
		quit(1)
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
		push_error("[pf97] 等不到涩谷关卡就绪")
		quit(1)
		return
	for _i in 20:
		await process_frame
	var host := current_scene
	var panel := city.get_node_or_null("MapDebugPanel")
	if panel == null:
		panel = (load(PANEL) as GDScript).new()
		panel.name = "MapDebugPanel"
		panel.call("setup", city)
		city.add_child(panel)
		await process_frame
	panel.call("toggle_panel")
	await process_frame
	var labels: Array[String] = []
	_collect_buttons(panel, labels)
	print("[pf97] 渲染器 %s · 网页 %s · 触屏 %s · 极高可见 %s · 三渲二节点 %s" % [RenderingServer.get_current_rendering_method(),
			OS.has_feature("web"), host.get("touch") != null, Quality.ultra_visible(host), Quality.cel_node(host) != null])
	print("[pf97] 档位按钮：%s" % ", ".join(labels))
	for id: String in Quality.ORDER:
		if id == "ultra" and not Quality.ultra_visible(host):
			print("[pf97] %s：本设备不显示，跳过" % id)
			continue
		Quality.apply_preset(host, city, id)
		for _i in 5:
			await process_frame
		var sun := Quality.sun_of(city)
		var cel := Quality.cel_node(host)
		print("[pf97] %s：mobile=%s 阴影=%s 模式=%d 距离=%.0f 辉光=%s 碎块精简=%d 三渲二=%s 帧率上限=%d 3D=%.2f Vfx.lite=%s" % [
				id, host.get("_mobile"), sun.shadow_enabled if sun != null else "无", sun.directional_shadow_mode if sun != null else -1,
				sun.directional_shadow_max_distance if sun != null else 0.0, Quality.glow_on(host), Quality.debris_lite(city),
				str(cel.call("cur_level")) if cel != null else "无", Engine.max_fps, root.get_viewport().scaling_3d_scale, Vfx.lite])
	var refresh := panel.get_meta("q_refresh", Callable()) as Callable
	print("[pf97] 单项刷新挂接：%s" % refresh.is_valid())
	if refresh.is_valid():
		refresh.call()
	print("[pf97] 完成")
	quit(0)


func _collect_buttons(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		var b := child as Button
		if b != null and not (b is CheckButton) and not (b is OptionButton) and b.text in ["低", "中", "高", "极高（PC）"]:
			out.append(b.text)
		_collect_buttons(child, out)
