extends CanvasLayer
## 只选择接入方式与显示房间状态，官方站点不从地址栏接收独立服地址。

signal retry_requested
signal exit_requested
signal return_requested
signal enter_requested
signal cancel_requested

const Web := preload("res://scripts/net_v2/transport.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const Cap := preload("res://scripts/vivid/cap.gd")

var _status: Label
var _retry: Button
var _back: Button
var _enter: Button
var _cancel: Button
# 短提示到期时，不能误关后来出现的断线或重试提示。
var _revision := 0

enum Recovery { OFF, CONNECTING, SYNCING, FAILED, LEAVING }
var _recovery := Recovery.OFF
var _played := false
var _shade: ColorRect
var _message: Label
var _progress: ProgressBar
var _choices: HBoxContainer
var _rejoin: Button
var _quit: Button
var _focus: WeakRef
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _placement: PanelContainer
var _down_on := {}      # 哪根手指（真鼠标写 "mouse"）按在哪颗按钮上


func blocking() -> bool:
	return _recovery != Recovery.OFF


func _build_recovery() -> void:
	# 首次掉线才创建，长期保持一个实例，避免反复断网叠起多个可点击的挡板。
	_shade = ColorRect.new()
	_shade.color = Color(0.025, 0.045, 0.09, 0.72)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.theme = _look()
	add_child(_shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(center)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 26)
	center.add_child(stack)
	_message = Label.new()
	_message.add_theme_font_size_override("font_size", 32)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(_message)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(320, 8)
	_progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("70e2e0")
	fill.set_corner_radius_all(4)
	_progress.add_theme_stylebox_override("fill", fill)
	stack.add_child(_progress)
	_choices = HBoxContainer.new()
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	_choices.add_theme_constant_override("separation", 24)
	stack.add_child(_choices)
	_rejoin = _choice("重新连接", true)
	_quit = _choice("退出游戏", false)


func _look() -> Theme:
	# 网页版的默认字体没有中文，提示和按钮会显示成方框，要用随包字体。
	var look := Theme.new()
	look.default_font = Cap.font()
	look.default_font_size = 26
	return look


func _choice(title: String, retry: bool) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(192, 72)
	button.add_theme_font_size_override("font_size", 26)
	button.pressed.connect(_choose.bind(retry))
	_choices.add_child(button)
	return button


func _choose(retry: bool) -> void:
	if _recovery != Recovery.FAILED:
		return
	# 先切状态再发信号，触摸模拟鼠标或手柄长按都不能重复建立会话。
	_present(Recovery.CONNECTING if retry else Recovery.LEAVING)
	if retry:
		retry_requested.emit()
	else:
		exit_requested.emit()


func _present(next: Recovery) -> void:
	if next == _recovery:
		return
	_revision += 1
	if not blocking():
		if _shade == null:
			_build_recovery()
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			_focus = weakref(owner)
			owner.release_focus()
		_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		set_process(true)
		# 场景门可能比提示层更晚创建。先拦事件，避免之前的界面收到点击或快捷键。
		get_parent().move_child(self, -1)
		set_process_input(true)
		_clear_pressed()
		# 从这儿起松手也传不到底下：整屏页上按着的、拖着的先放掉，不然按住的加号会一直加（metro/mt_finger.gd）
		get_tree().call_group(&"drop_press", &"drop")
		_down_on.clear()
		_placement.hide()
		_shade.show()
		show()
	_recovery = next
	var failed := next == Recovery.FAILED
	_choices.visible = failed
	_progress.visible = not failed
	_progress.indeterminate = not failed
	match next:
		Recovery.CONNECTING: _message.text = "网络连接中断，正在重新连接…"
		Recovery.SYNCING: _message.text = "正在恢复游戏…"
		Recovery.FAILED:
			_message.text = "连接失败，请检查网络"
			_rejoin.grab_focus()
		Recovery.LEAVING: _message.text = "正在退出游戏…"


func connection_state(state: String) -> void:
	# 切图和第一次入房也会同步，只有已进过房间并遇到断开才进入恢复流程。
	if not _played or _recovery == Recovery.LEAVING:
		return
	if state == "closed":
		_present(Recovery.FAILED)
	elif _recovery != Recovery.FAILED:
		if state == "reconnecting":
			_present(Recovery.CONNECTING)
		elif blocking() and state == "synchronizing":
			_present(Recovery.SYNCING)


func connection_error(reason: String) -> void:
	# SDK 先发 closed 再送具体原因。只识别正式房约定的退场通知，既不公开底层报错也不猜测断网原因。
	# 同一个原因会来两遍，第二遍是 String(error)，前面多一截 "Error: "，不去掉就会被改写成网络问题。
	var note := "连接失败，请检查网络"
	match reason.trim_prefix("Error: "):
		"room ended (4409)", "LEASE_LOST", "LEASE_BUSY":
			# 上一局的座位还占着，最多几分钟才放出来，这时候连点重试没有用。
			note = "上一局还没退干净，过几分钟再试"
		"room ended (4408)":
			note = "房间同步超时，请重新连接"
	if _recovery == Recovery.FAILED:
		_message.text = note
	elif _recovery == Recovery.OFF:
		update_status(note, true)


func finish_recovery(in_lobby: bool) -> void:
	if _recovery not in [Recovery.SYNCING, Recovery.CONNECTING]:
		return
	_recovery = Recovery.OFF
	set_process_input(false)
	set_process(false)
	_clear_pressed()
	_progress.indeterminate = false
	_shade.hide()
	_placement.show()
	room_ready(in_lobby)
	# 断线时的背包等界面可能已经退树，不能覆盖后开的结算弹窗或强行抢回鼠标。
	var owner := _focus.get_ref() as Control if _focus != null else null
	_focus = null
	if get_viewport().gui_get_focus_owner() == null:
		if is_instance_valid(owner) and owner.is_visible_in_tree() and owner.focus_mode != Control.FOCUS_NONE:
			owner.grab_focus()
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = _mouse_mode


func _clear_pressed() -> void:
	# 键盘与手柄的动作缓存独立于触屏控制器，恢复时不能把断线中的按键当成新一轮移动。
	for action in InputMap.get_actions():
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _input(event: InputEvent) -> void:
	if not blocking():
		return
	if _recovery == Recovery.FAILED:
		# 两个按钮的点击在这里直接认，不放给界面处理：底下的整屏页会先把指针收走，按钮就点不动了。
		# 手指认真手指：引擎只照第一根补假鼠标，左手拇指搭着屏幕时右手就点不动。
		if event is InputEventScreenTouch and event.device != InputEvent.DEVICE_ID_EMULATION:
			var t := event as InputEventScreenTouch
			_point(t.index, t.position, t.pressed, t.canceled)
		elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var c := event as InputEventMouseButton
			_point("mouse", c.position, c.pressed, c.canceled)
		elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_focus_next"):
			(_quit if _rejoin.has_focus() else _rejoin).grab_focus()
		elif event.is_action_pressed("ui_accept"):
			_choose(not _quit.has_focus())
	get_viewport().set_input_as_handled()


func _point(who: Variant, at: Vector2, down: bool, broken: bool) -> void:
	var on: Button = null
	for b: Button in [_rejoin, _quit]:
		if b.get_global_rect().has_point(at):
			on = b
	if down:
		_down_on[who] = on
		if on != null:
			on.grab_focus()
		return
	var was: Button = _down_on.get(who)
	_down_on.erase(who)
	if on != null and on == was and not broken:
		_down_on.clear()
		_choose(on == _rejoin)


func _process(_dt: float) -> void:
	# 断线时底下的页收尾会把鼠标抓回去，先替它记着，接上了再还
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


static func server_room() -> bool:
	return OS.has_feature("web") or OS.get_cmdline_user_args().has("--xiuxian-desktop")


static func desktop_tower() -> bool:
	return OS.has_feature("editor") and not OS.has_feature("web") and OS.get_cmdline_user_args().has("--pf37-tokyo")


static func legacy_development() -> bool:
	return not server_room() and (OS.has_feature("editor") or OS.is_debug_build())


func transport_for_room() -> RefCounted:
	return Web.new() if OS.has_feature("web") else Desktop.new()


func _ready() -> void:
	# 保持状态和失败重试可点，即使当前本地导航因重连或切图被冻结。
	# 就绪时由大厅传送门和地图自身负责进退，不让空容器遮挡游戏输入。
	hide()
	set_process_input(false)
	set_process(false)
	# 高于加载和结算层，断线时才能阻止操作穿透。
	layer = 127
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 大厅右上那排入口最低到 130（hud.gd 的 _layout_dock_apply），排在它下面，往左长。
	_placement = PanelContainer.new()
	_placement.theme = _look()
	_placement.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_placement.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_placement.offset_left = -18
	_placement.offset_right = -18
	_placement.offset_top = 144
	var plate := _capsule(Color(Cap.PLATE, 0.92), 38, 8)
	plate.content_margin_left = 28
	_placement.add_theme_stylebox_override("panel", plate)
	add_child(_placement)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 20)
	_placement.add_child(line)
	_status = Label.new()
	line.add_child(_status)
	_retry = _line_button("重试")
	_retry.pressed.connect(func(): retry_requested.emit())
	line.add_child(_retry)
	# 仅桌面手动回归需要快速反复进退图，普通启动和网页都不创建该菜单。
	if OS.has_feature("editor") and not OS.has_feature("web") and OS.get_cmdline_user_args().has("--room-shortcuts"):
		_back = _line_button("返回大厅")
		_back.pressed.connect(func(): return_requested.emit())
		line.add_child(_back)
		_enter = _line_button("进入东京铁塔" if desktop_tower() else "进入涩谷")
		_enter.pressed.connect(func(): enter_requested.emit())
		line.add_child(_enter)
	_cancel = _line_button("取消加载")
	_cancel.pressed.connect(func(): cancel_requested.emit())
	line.add_child(_cancel)


static func _capsule(col: Color, radius: int, pad: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = col
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(pad)
	return box


## 提示条上的按钮，手机上也点得准
func _line_button(title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(150, 64)
	for state: String in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, _capsule(Cap.ACCENT_D if state == "pressed" else Cap.ACCENT, 32, 14))
	button.hide()
	return button


func update_status(text: String, retry := false, allow_cancel := false) -> void:
	# 恢复期的切图消息只能更新场景门，不能覆盖挡板或暴露传输层错误。
	if blocking():
		if retry and _recovery != Recovery.LEAVING:
			_present(Recovery.FAILED)
		return
	_revision += 1
	_status.text = text
	_status.visible = not text.is_empty()
	_retry.visible = retry
	_cancel.visible = allow_cancel
	# 什么都不说的时候别留一条空的
	_placement.visible = retry or allow_cancel or not text.is_empty()
	if _enter != null:
		_enter.hide()
		_back.hide()
	show()


func room_ready(in_lobby: bool) -> void:
	if blocking():
		return
	_played = true
	# 首次进厅、切图和断线恢复共用就绪通知，不在恢复后重新挂上调试状态栏。
	_revision += 1
	hide()
	if _enter != null:
		_status.hide()
		_retry.hide()
		_cancel.hide()
		_enter.visible = in_lobby
		_back.visible = not in_lobby
		_placement.show()
		show()


func transition_notice(text: String, in_lobby: bool) -> void:
	if blocking():
		return
	# 取消或失败回滚后可从原入口再进，短提示无需一直占据游戏画面。
	update_status(text)
	var revision := _revision
	await get_tree().create_timer(2.6, true, false, true).timeout
	if revision == _revision:
		room_ready(in_lobby)
