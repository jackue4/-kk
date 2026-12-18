extends CanvasLayer
## 主场景只常驻调试入口，首次打开才加载面板。切图时撤掉地图专属的试招与采样。

const Layout := preload("res://_tasks/bigmap/map_debug_layout.gd")
const PANEL := "res://_tasks/bigmap/map_debug_panel.gd"

var _host: Node
var _button: Button
var _panel: CanvasLayer
var _finger := -1
var _load_epoch := 0
var _loading := false


func _ready() -> void:
	layer = 39
	_host = get_parent()
	if _host.get("touch") == null:
		return
	_button = Button.new()
	_button.name = "GameDebugButton"
	_button.text = "调试"
	_button.focus_mode = Control.FOCUS_NONE
	add_child(_button)
	_button.pressed.connect(_toggle_panel)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	# 与独立关卡的入口使用同一布局，避免返回旧关卡时重新压住摇杆。
	Layout.layout_touch_entry(_button, _host.get("font") as Font, Layout.metrics(get_window()))


func scene_switching(switching: bool) -> void:
	if switching:
		_load_epoch += 1
	if switching and is_instance_valid(_panel):
		_panel.call("close_panel")
		_panel.queue_free()
		_panel = null
	if _button != null:
		_button.visible = not switching
	_finger = -1
	# 部分地图进场会重设 MSAA，等关卡分配结束后恢复玩家显式设置。
	# PF-97：面板选过档位时，进场半秒后补回阴影级别 / 辉光 / 碎块精简（关卡进场会按底层档重设它们）
	if not switching and _host.has_meta("debug_quality_preset"):
		var host := _host
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			(load("res://_tasks/bigmap/map_quality.gd") as GDScript).call("reapply", host))
	if not switching and _host.has_meta("debug_quality_msaa"):
		get_viewport().msaa_3d = int(_host.get_meta("debug_quality_msaa")) as Viewport.MSAA


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10:
		_toggle_panel()
		get_viewport().set_input_as_handled()
		return
	if _button == null or not _button.visible:
		return
	var hit := false
	var rect := _button.get_global_rect()
	if event is InputEventScreenTouch:
		if event.pressed and rect.has_point(event.position):
			if _finger < 0:
				_finger = event.index
			hit = true
		elif not event.pressed and _finger == event.index:
			_finger = -1
			if not event.canceled and rect.has_point(event.position):
				_toggle_panel()
			hit = true
	elif event is InputEventScreenDrag:
		hit = event.index == _finger
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		hit = rect.has_point(event.position)
	if hit:
		get_viewport().set_input_as_handled()


## 面板现在开着没有（载具按键会问：开着时单次按键让给面板）
func panel_open() -> bool:
	return is_instance_valid(_panel) and _panel.get("_screen") != null and bool((_panel.get("_screen") as Control).visible)


## 打开面板并翻到某一页（启动参数 --tod-gm 和自检用）；切图中就等它切完
func open_page(label: String) -> void:
	while bool(_host.get("_switching")):
		await get_tree().process_frame
	if not panel_open():
		await _toggle_panel()
	if panel_open():
		_panel.call("show_page", label)


## 主角的控制权被别处拿走了（过场、预热）。开车时主角本来就停着，不算
func _held(player: Node) -> bool:
	var v: Variant = _host.get("_veh")
	return player.process_mode == Node.PROCESS_MODE_DISABLED and not (is_instance_valid(v) and bool((v as Node).get("driving")))


func _toggle_panel() -> void:
	if bool(_host.get("_switching")) or get_tree().paused:
		return
	var player := _host.get("player") as Node
	var menu := _host.get("level_ui") as Node
	if not is_instance_valid(player) or (menu != null and bool(menu.call("is_open"))):
		return
	if not is_instance_valid(_panel):
		# 开机预热也会暂时交出玩家输入，等它结束才创建面板。
		if _loading or _held(player) or not ResourceLoader.exists(PANEL):
			return
		_loading = true
		if _button != null:
			# 载入文字与默认文字同宽，避免第一次开面板时把小按钮撑宽。
			_button.text = "载入"
		var script := await _load_panel(_load_epoch)
		_loading = false
		if _button != null:
			_button.text = "调试"
		if script == null or not script.can_instantiate():
			return
		# 加载跨帧，玩家可能已在等候期间打开选关菜单或交出控制权。
		if not is_instance_valid(player) or _held(player) or get_tree().paused:
			return
		if is_instance_valid(menu) and bool(menu.call("is_open")):
			return
		var subject := _host.get("level") as Node
		var title := "全局"
		var skill := ""
		# 保留全局面板，只有提供涩谷破坏接口的关卡才挂接该地图的试招。
		if not is_instance_valid(subject):
			subject = (_host.get("hub") if bool(_host.call("_in_hub")) else _host.get("hall")) as Node
			if not is_instance_valid(subject):
				subject = _host
		elif subject.has_method("dx_city_blast"):
			title = "涩谷"
			skill = "res://_tasks/test_skill/yqd_city_skill.gd"
		_panel = script.new()
		_panel.name = "GlobalDebugPanel"
		_panel.call("setup", subject, title, skill, Callable(), _host)
		_panel.connect("open_changed", _on_panel_open)
		add_child(_panel)
	_panel.call("toggle_panel")


## 按叶子在前分帧加载面板脚本，避免网页首次点按时在同一帧编整条依赖链。
func _load_panel(epoch: int) -> GDScript:
	if ResourceLoader.has_cached(PANEL):
		return load(PANEL) as GDScript
	var scan: Array = [[PANEL, false]]
	var seen := {PANEL: true}
	var order: Array[String] = []
	while not scan.is_empty():
		if epoch != _load_epoch or not is_inside_tree():
			return null
		var item: Array = scan.back()
		var path: String = item[0]
		if bool(item[1]) or ResourceLoader.has_cached(path):
			scan.pop_back()
			order.append(path)
		else:
			item[1] = true
			for dependency: String in ResourceLoader.get_dependencies(path):
				var dep := dependency.get_slice("::", dependency.get_slice_count("::") - 1)
				if dep.begins_with("res://") and not seen.has(dep) and ResourceLoader.exists(dep):
					seen[dep] = true
					scan.append([dep, false])
		await get_tree().process_frame
	# 持有叶子脚本直到面板完成加载，否则临时引用清空后还会重复编译。
	var keep: Array[Resource] = []
	for path: String in order:
		if epoch != _load_epoch or not is_inside_tree():
			return null
		if not ResourceLoader.has_cached(path):
			keep.append(load(path))
			await get_tree().process_frame
	if epoch != _load_epoch:
		return null
	return load(PANEL) as GDScript


func _on_panel_open(open: bool) -> void:
	_finger = -1
	if _button != null:
		_button.visible = not open and not bool(_host.get("_switching"))
