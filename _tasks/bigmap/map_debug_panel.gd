extends CanvasLayer
## GM 面板（F10，手机点左侧「调试」）：所有 GM 都收在这一个面板里（2026-12-17 负责人定），不再各占一个快捷键。
## 自带 技能 / 画面 / 性能 三页；载具 / 场景 / 角色 / 时段 / 画风 在 _tasks/gm/gm_pages.gd 登记。在面板外面按住鼠标拖 = 转镜头，滚轮 = 拉远近。

signal open_changed(open: bool)

const SkillDebug := preload("res://_tasks/bigmap/map_skill_debug.gd")
# 调试面板依赖正式开关，反向预载会让正式包引用开发目录。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const PerfPage := preload("res://_tasks/bigmap/map_perf_page.gd")
const Tier := preload("res://_tasks/bigmap/map_tier.gd")
const MemTier := preload("res://scripts/mem_tier.gd")
const Layout := preload("res://_tasks/bigmap/map_debug_layout.gd")
const Quality := preload("res://_tasks/bigmap/map_quality.gd")
const GmPages := "res://_tasks/gm/gm_pages.gd"
const CITY_TEST_SKILL := "res://_tasks/test_skill/yqd_city_skill.gd"

## 重进需要跨过旧关卡销毁这一帧，临时节点挂在主场景下，等回城完再调用各自入口。
class MapReload extends Node:
	func run(host: Node, reenter: Callable) -> void:
		await host.call("_return_to_hall")
		if host.is_inside_tree() and reenter.is_valid():
			reenter.call()
		queue_free()


var _level: Node
var _host: Node
var _external_entry := false
var _touch_layout := false
var _close_button: Button
var _close_space: Control
var _refresh_quality: Callable
var _screen: Control
var _dock: PanelContainer
var _tabs: TabContainer
var _skill_page: VBoxContainer
var _skill_debug: SkillDebug
var _perf_page: PerfPage
var _flags_page: VBoxContainer
var _flags_command: LineEdit
var _flags_checks := {}
var _touch_entry: Button
var _safe: Rect2
var _layout_theme: Theme
var _ui_scale := 1.0
var _margin: MarginContainer
var _header_title: Label
var _entry_finger := -1
var _modal_touch: Node
var _modal_touch_input := false
var _far_m: HSlider
var _fog_on: CheckButton
var _shadows: CheckButton
var _initial_shadows := true
var _initial_far := 0.0
var _initial_fog_enabled := true
var _mouse := Input.MOUSE_MODE_VISIBLE
var _player_mode := Node.PROCESS_MODE_INHERIT
var _input_held := false
var _map_name := "涩谷"
var _test_skill := CITY_TEST_SKILL
var _reenter := Callable()
var _lazy := {}                # 页 → 页脚本：点到那一页才搭
var _gm := {}                  # 页签名 → 搭好的页
var _was_driving := false

# 保留涩谷的原调用方式，其他地图可传入自己的显示名、测试技能和回入入口。
func setup(level_node: Node, map_name := "涩谷", test_skill := CITY_TEST_SKILL, reenter := Callable(), main: Node = null) -> void:
	_level = level_node
	_host = main if main != null else level_node.get_parent()
	_external_entry = main != null
	_map_name = map_name
	_test_skill = test_skill
	_reenter = reenter


func _ready() -> void:
	layer = 40
	# 以触屏控件是否存在为准，避免把桌面 Web 的手机画质档误当成触屏。
	_touch_layout = _host.get("touch") != null
	if _touch_layout and not _external_entry:
		_build_touch_entry()
	# 只在首次挂载和窗口变化时换算，面板隐藏时无需逐帧读浏览器样式。
	get_viewport().size_changed.connect(_layout_screen)
	_layout_screen()
	if _level.has_method("dx_city_blast") and not _network_active():
		# 试招预热仅在本机单人关卡创建，避免在联机会话加载试招特效。
		var warm := load("res://_tasks/test_skill/yqd_city_warm.gd") as GDScript
		if warm != null:
			warm.call("warm", _level)


func _build_touch_entry() -> void:
	_touch_entry = Button.new()
	_touch_entry.name = "MapDebugTouchEntry"
	_touch_entry.text = "调试"
	_touch_entry.focus_mode = Control.FOCUS_NONE
	add_child(_touch_entry)
	_touch_entry.pressed.connect(_open_from_touch_entry)


func _layout_screen() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var touch := _touch_layout
	var metrics := Layout.metrics(get_window()) if touch else {"safe": Rect2(Vector2.ZERO, viewport_size), "scale": 1.0}
	_safe = metrics["safe"]
	var factor := float(metrics["scale"])
	if _layout_theme == null or not is_equal_approx(factor, _ui_scale):
		_ui_scale = factor
		_layout_theme = Layout.skin(_host.get("font") as Font, factor, touch)
	if _touch_entry != null:
		# 独立关卡也要与全局入口留出相同的摇杆空间。
		Layout.layout_touch_entry(_touch_entry, _host.get("font") as Font, metrics)
	if _dock == null:
		return
	_dock.theme = _layout_theme
	if touch:
		# 手机横竖屏都以安全区为框，顶部标题和标签固定，长内容交给页内滚动。
		var edge := 8.0 * factor
		_dock.position = _safe.position + Vector2.ONE * edge
		_dock.size = (_safe.size - Vector2.ONE * 2.0 * edge).max(Vector2.ONE)
	else:
		_dock.offset_left = -minf(600.0, viewport_size.x - 24.0)
	for side: String in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, roundi(10.0 * factor))
	_header_title.add_theme_font_size_override("font_size", roundi(22.0 * factor))
	# 关闭键脱离页签和滚动区，直接按安全区定位，避免被内容最小尺寸推到屏幕外。
	_close_button.theme = _layout_theme
	var close_size := Vector2(80.0, 48.0) * factor
	_close_space.custom_minimum_size = close_size
	var right := _safe.end.x - (18.0 if touch else 22.0) * factor
	var top := _safe.position.y + (18.0 * factor if touch else 94.0)
	_close_button.position = Vector2(right - close_size.x, top)
	_close_button.size = close_size
	if _skill_debug != null and touch:
		_skill_debug.layout_touch(_safe, factor, _layout_theme)
	if _perf_page != null:
		_perf_page.layout_display(_safe, factor, _layout_theme, touch)
	if _screen.visible and _refresh_quality.is_valid():
		# 主场景也在处理尺寸变化，等它写入自适应分辨率后再更新读数。
		_refresh_quality.call_deferred()


func _open_from_touch_entry() -> void:
	if _controls_ready():
		_set_open(true)


## 联机时保留全局画质，避免面板借试招改动局内状态。
func _network_active() -> bool:
	var net := _host.get("net") as Node
	return is_instance_valid(net) and bool(net.get("active"))


func _controls_ready() -> bool:
	if _external_entry:
		# 复用已有的大地图和背包判断，避免把其他关卡同名的常驻界面节点误认为弹窗。
		if bool(_host.get("_switching")) or get_tree().paused or not is_instance_valid(_host.get("player")):
			return false
		# 常驻面板统一让出位置给当前关卡的大地图和背包，避免叠加接管输入。
		return not _host.has_method("_level_bag_open") or not bool(_host.call("_level_bag_open"))
	if _level.has_method("debug_controls_ready"):
		return bool(_level.call("debug_controls_ready"))
	return _host != null and not bool(_host.get("_switching")) and not get_tree().paused \
			and is_instance_valid(_level.get("player")) and not _network_active()


func toggle_panel() -> void:
	if _perf_page != null and _perf_page.view_open():
		_perf_page.close_view()
	elif (_screen != null and _screen.visible) or _controls_ready():
		_set_open(_screen == null or not _screen.visible)


func close_panel() -> void:
	if _perf_page != null and _perf_page.view_open():
		_perf_page.close_view()
	if _screen != null and _screen.visible:
		_set_open(false)


func _handle_touch_entry(event: InputEvent) -> bool:
	if _touch_entry == null or not _touch_entry.visible:
		return false
	var rect := _touch_entry.get_global_rect()
	if event is InputEventScreenTouch:
		if event.pressed and rect.has_point(event.position):
			# 游戏触屏层在界面之前接收原始触摸，入口区域的点按不能带动移动摇杆。
			if _entry_finger == -1:
				_entry_finger = event.index
			return true
		if not event.pressed and event.index == _entry_finger:
			_entry_finger = -1
			if not event.canceled and rect.has_point(event.position):
				_open_from_touch_entry()
			return true
	elif event is InputEventScreenDrag:
		return event.index == _entry_finger
	elif event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return rect.has_point(event.position)
	return false


func _input(event: InputEvent) -> void:
	var showing := _screen != null and _screen.visible
	if _handle_touch_entry(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F10 and not _external_entry:
			toggle_panel()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_ESCAPE and showing:
			toggle_panel()
			get_viewport().set_input_as_handled()
			return
	# 切场中或联机时拦住已选中的试招，避免输入落到正在退出的关卡。
	if not showing and is_instance_valid(_skill_debug) and not _network_active() and _controls_ready() and _skill_debug.handle(event):
		# 独立试招键先消费事件，避免同一次触摸或左键同时发动正式普攻。
		get_viewport().set_input_as_handled()


func _unhandled_input(_event: InputEvent) -> void:
	# 先让界面接事件，再拦下未消费的涩谷调试键、镜头滚轮和玩法快捷键。
	if _screen != null and _screen.visible:
		get_viewport().set_input_as_handled()


func _set_open(open: bool) -> void:
	if open:
		if is_instance_valid(_skill_debug):
			_skill_debug.set_playing(false)
		if _screen == null:
			_build_ui()
		_hold_player_input()
		_screen.show()
		# 首次打开时就要把停着的那一页搭出来；搭过的页跟一下现在的状态。
		_open_skill_page(_tabs.current_tab)
		_open_gm_page(_tabs.current_tab)
		if _refresh_quality.is_valid():
			_refresh_quality.call()
	else:
		_screen.hide()
		_release_player_input()
	if _touch_entry != null:
		# F10 也能切换触屏面板，丢弃切换前尚未抬起的入口触点。
		_entry_finger = -1
		_touch_entry.visible = not open
	_sync_skill_button()
	open_changed.emit(open)


func _hold_player_input() -> void:
	if _input_held:
		return
	# 首次打开时保存控制状态，便于关面板或切图时正确恢复。
	_input_held = true
	_mouse = Input.mouse_mode
	var player := _host.get("player") as Node
	_player_mode = player.process_mode
	_was_driving = _driving()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_modal_touch = _host.get("touch") as Node
	if is_instance_valid(_modal_touch):
		# 触屏层在普通控件之前收事件，面板打开时让下拉框和滚动区接收手势。
		_modal_touch_input = _modal_touch.is_processing_input()
		_modal_touch.call("_release_all")
		_modal_touch.set_process_input(false)


func _release_player_input() -> void:
	if not _input_held:
		return
	_input_held = false
	var player := _host.get("player") as Node
	if is_instance_valid(player):
		# 面板开着时上了车 / 被打下车：主角停不停以现在开没开车为准，别把旧状态写回去
		if not _driving():
			player.process_mode = Node.PROCESS_MODE_INHERIT if _was_driving else _player_mode
	Input.mouse_mode = _mouse
	_restore_modal_touch()


func _restore_modal_touch() -> void:
	if is_instance_valid(_modal_touch):
		_modal_touch.set_process_input(_modal_touch_input)
	_modal_touch = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		# 切出窗口可能丢失触摸释放，回来时从新的按下重新开始。
		_entry_finger = -1


func _exit_tree() -> void:
	# 切图也要恢复共用触屏层，避免进下一关后没有输入。
	_restore_modal_touch()
	if _input_held and is_instance_valid(_host) and not bool(_host.get("_switching")):
		_release_player_input()


func _build_ui() -> void:
	_screen = Control.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.gui_input.connect(_look)
	_dock = PanelContainer.new()
	_screen.add_child(_dock)
	if not _touch_layout:
		_dock.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		_dock.offset_right = -12
		_dock.offset_top = 84
		_dock.offset_bottom = -20
	_margin = MarginContainer.new()
	_dock.add_child(_margin)
	var column := VBoxContainer.new()
	_margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_header_title = Label.new()
	_header_title.text = "GM 面板" if _touch_layout else "GM 面板　F10 收起"
	_header_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_header_title)
	_close_space = Control.new()
	header.add_child(_close_space)
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = Control.FOCUS_NONE
	column.add_child(_tabs)
	(load(GmPages) as GDScript).call("build", self, _host, _level)
	_tabs.tab_changed.connect(_open_gm_page)
	# 技能页只在有专属试招的单机地图显示，主城直接留给画质和性能。
	if not _test_skill.is_empty() and not _network_active():
		_skill_page = _page("技能")
		_tabs.tab_changed.connect(_open_skill_page)
	var picture := _page("画面")
	_build_picture(picture)
	_build_perf(_page("性能"))
	# 保持已有页签编号不变，避免调试入口选错默认页。
	_flags_page = _page("优化开关")
	_tabs.tab_changed.connect(_open_flags)
	if _external_entry:
		# 常驻入口仍先显示画面页，技能名录等玩家切到对应页签再构建。
		_tabs.current_tab = _tabs.get_tab_idx_from_control(picture.get_parent() as Control)
	# 首次从常驻按钮进来默认看画面。切图回来时先恢复原页，再记录后续切换，避免默认页覆盖用户选择。
	show_page(str(_host.get_meta("gm_tab", "")))
	_tabs.tab_changed.connect(func(i: int) -> void: _host.set_meta("gm_tab", _tabs.get_tab_title(i)))
	_close_button = Button.new()
	_close_button.name = "CloseDebugPanel"
	_close_button.text = "关闭"
	_close_button.tooltip_text = "关闭调试面板（Esc）"
	_close_button.pressed.connect(close_panel)
	_screen.add_child(_close_button)
	_layout_screen()


## 只有切到本页才建整张清单，避免给普通调试入口增加几十个控件。
func _open_flags(index: int) -> void:
	if index < 0 or _tabs.get_tab_control(index) != _flags_page.get_parent():
		return
	if _flags_command == null:
		_note(_flags_page, "勾选走优化前路径。重启项请复制下方参数，在下次启动的 -- 后使用。")
		var e01 := "已传入" if OS.get_cmdline_args().has("--e01-on") else "未传入"
		_note(_flags_page, "引擎 --e01-on %s · 只读 · 需重启补丁版引擎" % e01)
		var row := HBoxContainer.new()
		_flags_page.add_child(row)
		_button(row, "全部勾选", _choose_all.bind(true))
		_button(row, "全部清除", _choose_all.bind(false))
		_flags_command = LineEdit.new()
		_flags_command.editable = false
		_flags_page.add_child(_flags_command)
		for id: String in PerfFlags.ITEMS:
			var check := CheckBox.new()
			check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			check.toggled.connect(_choose_flag.bind(id))
			_flags_page.add_child(check)
			_flags_checks[id] = check
	_sync_flags()


func _choose_all(on: bool) -> void:
	for id: String in PerfFlags.ITEMS:
		PerfFlags.choose(id, on)
	_stage_flags()


func _choose_flag(on: bool, id: String) -> void:
	PerfFlags.choose(id, on)
	_stage_flags()


func _stage_flags() -> void:
	# 大厅可能整局不销毁，允许直接准备下一关。图内等待旧关卡退出，面板先被释放也不会丢失设置。
	if _external_entry and _host.get("level") == null:
		PerfFlags.apply_level()
	elif not _level.tree_exited.is_connected(PerfFlags.apply_level):
		_level.tree_exited.connect(PerfFlags.apply_level, CONNECT_ONE_SHOT)
	_sync_flags()


func _sync_flags() -> void:
	_flags_command.text = PerfFlags.command()
	for id: String in _flags_checks:
		var check: CheckBox = _flags_checks[id]
		var item: Array = PerfFlags.ITEMS[id]
		var wanted := PerfFlags.wanted(id)
		var pending := " · 待切换" if wanted != PerfFlags.baseline(id) else ""
		# 批量勾选只刷新展示，逐个触发切换会反复重排整页。
		check.set_pressed_no_signal(wanted)
		check.text = "%s  %s  [%s%s]" % [id, item[1], item[0], pending]


## 画面开关按关卡现有节点显示，允许还原首次打开面板时的设置。
func _build_picture(page: VBoxContainer) -> void:
	_build_tier(page)
	set_meta("q_refresh", Quality.build_items(self, page, _host, _level))
	_note(page, "场景画面")
	var sun := _level.get("sun") as DirectionalLight3D
	if sun == null:
		sun = _level.get("_sun") as DirectionalLight3D
	if sun != null:
		_initial_shadows = sun.shadow_enabled
		_shadows = _toggle_button(page, "日光阴影", _initial_shadows, func(on: bool) -> void: sun.shadow_enabled = on)
	# 当前相机可覆盖关卡环境，使用其实际渲染的对象作为场景开关。
	var world := get_viewport().find_world_3d()
	var live_camera := get_viewport().get_camera_3d()
	var env := live_camera.environment if live_camera != null and live_camera.environment != null else world.environment
	var initial_glow := env != null and env.glow_enabled
	var glow: CheckButton
	if env != null:
		_initial_fog_enabled = env.fog_enabled
		_fog_on = _toggle_button(page, "启用雾", _initial_fog_enabled, func(on: bool) -> void: env.fog_enabled = on)
		var locked := MemTier.glow_off()
		glow = _toggle_button(page, "辉光（低内存档锁定关闭）" if locked else "辉光", initial_glow,
				func(on: bool) -> void: env.glow_enabled = on and not MemTier.glow_off())
		glow.disabled = locked
	if live_camera != null:
		# 有些关卡会替换主镜头，以当前实际出画的相机为准。
		_initial_far = live_camera.far
		_far_m = _slider(page, "远景视距", minf(200.0, _initial_far), maxf(_initial_far, 200.0), _initial_far, "m")
		_far_m.value_changed.connect(func(value: float) -> void: live_camera.far = value)
	_button(page, "恢复进图画面设置", func() -> void:
		if _shadows != null:
			_shadows.button_pressed = _initial_shadows
		if _fog_on != null:
			_fog_on.button_pressed = _initial_fog_enabled
		if glow != null and not glow.disabled:
			glow.button_pressed = initial_glow
		if _far_m != null:
			_far_m.value = _initial_far)


## 显示实际视口状态。档位决定下次建场，独立控件修改当前视口和表现参数。
func _build_tier(page: VBoxContainer) -> void:
	var host := _host
	var vp := get_viewport()
	var is_city := _level.has_method("dx_city_blast")
	var reenter := _reenter
	if not reenter.is_valid() and is_city and host.has_method("_enter_level"):
		reenter = Callable(host, "_enter_level").bind("city")
	_note(page, "画质档位")
	var row := HBoxContainer.new()
	page.add_child(row)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(info)
	var scales := [0.0, 0.50, 0.67, 0.75, 1.0]
	var aa := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
	var rates := [0, 30, 60, 120]
	var scaling := _choice(page, "3D 分辨率（即时）", ["随档位", "50%", "67%", "75%", "100%"])
	var sampling := _choice(page, "3D 抗锯齿（即时）", ["关闭", "MSAA 2×", "MSAA 4×"])
	var cap := _choice(page, "帧率上限（即时，单独一项，换档不变）", ["不限", "30 FPS", "60 FPS", "120 FPS"])
	var lite := _toggle_button(page, "精简特效（即时）", Vfx.lite, func(on: bool) -> void:
		Vfx.lite = on
		Quality.Quality.set_item(host, _level, "lite", on)
		_refresh_quality.call())
	var lights := _toggle_button(page, "动态特效灯光（即时）", Vfx.lights, func(on: bool) -> void:
		Vfx.lights = on
		Quality.Quality.set_item(host, _level, "lights", on)
		_refresh_quality.call())
	_refresh_quality = func() -> void:
		var fps := "不限" if Engine.max_fps == 0 else str(Engine.max_fps)
		var samples := [0, 2, 4, 8]
		info.text = "%s\n当前 3D %d%% · MSAA %s · 上限 %s\n图集、树木和固定网格按进场时设置创建。" % [
			Tier.label(get_tree()), roundi(vp.scaling_3d_scale * 100.0),
			str(samples[clampi(int(vp.msaa_3d), 0, 3)]), fps]
		scaling.select(scales.find(float(host.get_meta("debug_quality_scale", 0.0))))
		sampling.select(aa.find(vp.msaa_3d))
		cap.select(rates.find(Engine.max_fps))
		lite.set_pressed_no_signal(Vfx.lite)
		lights.set_pressed_no_signal(Vfx.lights)
	scaling.item_selected.connect(func(i: int) -> void:
		Tier.set_render_scale(host, float(scales[i]))
		Quality.Quality.set_item(host, _level, "scale", float(scales[i]))
		_refresh_quality.call())
	sampling.item_selected.connect(func(i: int) -> void:
		Tier.set_msaa(host, aa[i])
		Quality.Quality.set_item(host, _level, "msaa", int(aa[i]))
		_refresh_quality.call())
	cap.item_selected.connect(func(i: int) -> void:
		Tier.set_fps_cap(int(rates[i]))
		# 2026-12-11：帧率是单独一项，存进 quality.cfg，换画质档不再改它
		Quality.Quality.set_item(host, _level, "fps", int(rates[i]))
		_refresh_quality.call())
	# PF-97：四档（低 / 中 / 高 / 极高 PC，极高只在原生 PC 显示），见 map_quality.gd
	Quality.build_buttons(self, row, host, _level, func() -> void:
		_refresh_quality.call()
		if has_meta("q_refresh"):
			(get_meta("q_refresh") as Callable).call())
	if reenter.is_valid() and not _network_active():
		_button(page, "重进%s（保留当前档位）" % _map_name, func() -> void:
			if not _controls_ready() or bool(host.get("_switching")):
				return
			close_panel()
			var reload := MapReload.new()
			host.add_child(reload)
			reload.run.call_deferred(host, reenter))
	_refresh_quality.call()


func _choice(page: VBoxContainer, label: String, options: Array[String]) -> OptionButton:
	_note(page, label)
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for option: String in options:
		choice.add_item(option)
	page.add_child(choice)
	return choice


## 「性能」页：独立采样开关 + 全屏分析入口（PF-58）。采样器挂在面板下，面板收起后照常采集，离关随面板释放。
func _build_perf(page: VBoxContainer) -> void:
	# 将已有 HUD 读数和地图统计放在采样页，方便对照帧时与关卡负载。
	var hud := _host.get("hud") as Node
	var reading := hud.get_node_or_null("PerformanceReadout") as CanvasItem if hud != null else null
	if reading != null:
		_toggle_button(page, "FPS / 绘制调用", reading.visible, func(on: bool) -> void: reading.visible = on)
	var stats := _level.get("_stats") as CanvasItem
	if stats != null:
		_toggle_button(page, "关卡统计", stats.visible, func(on: bool) -> void: stats.visible = on)
	_perf_page = PerfPage.new()
	_perf_page.name = "PerfPage"
	add_child(_perf_page)
	_perf_page.setup(page, _level, _host.get("font") as Font)
	# 2026-12-12 删涩谷老体素破坏：原来这里的涩谷破坏与渲染诊断（元气弹体积破坏的边界块上限、体素显示读数、受损盒开关）随老系统删掉


func _build_boss_tools(page: VBoxContainer) -> void:
	var director := _level.get_node_or_null("CityBoss")
	if director == null or not director.has_method("_retreat") or _network_active():
		return
	var clear := Button.new()
	clear.name = "ClearTestBoss"
	clear.text = "击杀 Boss"
	clear.tooltip_text = "结束本次进图的 Boss 战，方便继续试招。"
	clear.pressed.connect(func() -> void:
		if _network_active() or not _controls_ready() or not is_instance_valid(director):
			return
		# 复用退场清理血条、镜头和攻击，避免触发正式击杀结算。尚未登场也停止自动开打。
		director.set("auto", false)
		if is_instance_valid(director.get("boss")):
			director.call("_retreat", "debug")
		clear.text = "本局 Boss 已清除"
		clear.disabled = true)
	page.add_child(clear)


func _open_skill_page(index: int) -> void:
	if _skill_page == null or index < 0 or is_instance_valid(_skill_debug) or _tabs.get_tab_control(index) != _skill_page.get_parent():
		return
	# 测试操作和名录随首次打开创建，避免关卡进场时建立试招界面。
	_build_boss_tools(_skill_page)
	_skill_debug = SkillDebug.new()
	_skill_debug.name = "SkillDebug"
	add_child(_skill_debug)
	_skill_debug.setup(_skill_page, self, _host.get("player"), _touch_layout, _test_skill)
	if _touch_layout:
		_skill_debug.layout_touch(_safe, _ui_scale, _layout_theme)
	_sync_skill_button()


## gm_pages 登记的页：点到才搭，之后每次切过来 / 打开面板跟一下状态
func lazy_page(label: String, script: GDScript) -> void:
	_lazy[_page(label)] = script


func _open_gm_page(index: int) -> void:
	if index < 0:
		return
	var page := _tabs.get_tab_control(index).get_child(0) as VBoxContainer
	if _lazy.has(page):
		var body := (_lazy[page] as GDScript).new() as Control
		_lazy.erase(page)
		page.add_child(body)
		body.call("setup", self)
		_gm[_tabs.get_tab_title(index)] = body
		return
	var made: Variant = _gm.get(_tabs.get_tab_title(index))
	if made != null and (made as Object).has_method("sync"):
		(made as Object).call("sync")


## 翻到某一页；没有这一页返回 false
func show_page(label: String) -> bool:
	for i in _tabs.get_tab_count():
		if _tabs.get_tab_title(i) == label:
			_tabs.current_tab = i
			return true
	return false


func _driving() -> bool:
	var v: Variant = _host.get("_veh")
	return is_instance_valid(v) and bool((v as Node).get("driving"))


## 面板外面的画面：按住鼠标拖 = 转镜头，滚轮 = 拉远近（主角这时是停着的，点了也不会出招）
func _look(event: InputEvent) -> void:
	var rig := _host.get("cam") as CameraRig
	if rig == null or _touch_layout:
		return
	if event is InputEventMouseMotion and event.button_mask != 0:
		rig.yaw -= event.relative.x * CameraRig.SENS
		rig.pitch = clampf(rig.pitch - event.relative.y * CameraRig.SENS, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			rig.zoom = maxf(rig.zoom - 0.6, 3.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rig.zoom = minf(rig.zoom + 0.6, 16.0)


func _sync_skill_button() -> void:
	if is_instance_valid(_skill_debug):
		_skill_debug.set_playing(not _screen.visible)


func _page(label: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = label
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 预留滚动条的宽度，滑动或切换参数时正文不会左右跳。
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	scroll.follow_focus = true
	_tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	return page


func _note(parent: Control, value: String) -> void:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)


func _button(parent: Control, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	# 标题栏和档位行用短按钮，保留文字本身的最小宽度；长按钮在整行内换行。
	if _touch_layout and not (parent is HBoxContainer):
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle_button(parent: Control, words: String, checked: bool, action: Callable) -> CheckButton:
	var button := CheckButton.new()
	button.text = words
	if _touch_layout:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.button_pressed = checked
	parent.add_child(button)
	button.toggled.connect(action)
	return button


func _slider(parent: Control, words: String, low: float, high: float, initial: float, unit: String) -> HSlider:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 1.0
	slider.value = initial
	var show_value := func(value: float) -> void: label.text = "%s  %.0f %s" % [words, value, unit]
	show_value.call(initial)
	slider.value_changed.connect(show_value)
	parent.add_child(slider)
	Layout.slider_hit_area(slider)
	return slider
