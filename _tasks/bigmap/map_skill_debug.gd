extends Node
## 技能页与试招键只随开发面板创建，避免正式 HUD 常驻一套额外技能控件。

const Trial := preload("res://_tasks/bigmap/map_skill_trial.gd")
const Params := preload("res://_tasks/bigmap/map_skill_params.gd")
const Layout := preload("res://_tasks/bigmap/map_debug_layout.gd")
const Heroes := preload("res://scripts/hero_defs.gd")
const Inherits := preload("res://scripts/inherit/inherit_defs.gd")
const Spells := preload("res://scripts/fajue/fj_defs.gd")
const Arts := preload("res://scripts/fajue/fj_arts.gd")
const ROW_HEIGHT := 44.0
# 蓄力飞刃的可调参数（原先写死在试招控制里的几个数）
const BLADE_PARAMS := [
	{"id": "charge_time", "label": "蓄满时间", "min": 0.1, "max": 3.0, "step": 0.05, "value": 0.65, "unit": "s"},
	{"id": "reach_min", "label": "最小射程", "min": 4.0, "max": 60.0, "step": 1.0, "value": 16.0, "unit": "m"},
	{"id": "reach_max", "label": "满蓄射程", "min": 4.0, "max": 100.0, "step": 1.0, "value": 30.0, "unit": "m"},
	{"id": "cooldown", "label": "冷却", "min": 0.0, "max": 10.0, "step": 0.1, "value": 2.0, "unit": "s"},
]

var trial: Trial
var picker: OptionButton
var button: Button
var catalog: Array[Dictionary] = []
var loaded := false
var _filter: LineEdit
var _detail: Label
var _params_box: VBoxContainer
var _key_held := false
const TEST_KEY := KEY_T      # 试招键的快捷键：测试技能点一下开始、再点一下释放；其他试招按住 / 松开，鼠标留给镜头
var _timer: Timer
var _allow_input := false
var _touch_layout := false
var _finger := -1
var _mouse_held := false
var _origin := Vector2.ZERO
var _frame_time := 0


# 测试技能沿用关卡自己的命中和破坏队列，公共技能仍从同一套名录读取。
func setup(page: VBoxContainer, hud_layer: CanvasLayer, player: Player, touch_layout: bool, test_skill_path: String) -> void:
	_touch_layout = touch_layout
	trial = Trial.new()
	trial.player = player
	add_child(trial)
	var title := Label.new()
	title.text = "快速测试技能"
	page.add_child(title)
	_filter = LineEdit.new()
	_filter.name = "SkillSearch"
	_filter.placeholder_text = "搜索技能或来源"
	_filter.text_changed.connect(_fill_picker)
	page.add_child(_filter)
	picker = OptionButton.new()
	picker.name = "QuickTestSkill"
	picker.fit_to_longest_item = false
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.item_selected.connect(_on_skill_selected)
	page.add_child(picker)
	_detail = Label.new()
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_detail)
	_params_box = VBoxContainer.new()
	_params_box.name = "TestSkillParams"
	page.add_child(_params_box)

	button = Button.new()
	button.name = "QuickTrialButton"
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud_layer.add_child(button)
	if not _touch_layout:
		# 桌面贴右下角，避开技能上方的兵器文字。触屏用左侧的小按钮布局。
		button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		button.offset_right = -18.0
		button.offset_left = -258.0
		button.offset_bottom = -293.0
		button.offset_top = button.offset_bottom - ROW_HEIGHT
	button.hide()
	_timer = Timer.new()
	_timer.wait_time = 0.1
	_timer.timeout.connect(_tick_button)
	add_child(_timer)

	# 原型和关闭项先可使用，正式条目分帧加载，不让选项表阻塞首次打开面板。
	_add("测试", "【测试】蓄力飞刃", "点按快速释放。按住积蓄威力，拖动调整方向，松开施放。",
		{"kind": "prototype", "param_defs": BLADE_PARAMS, "params": Params.defaults(BLADE_PARAMS)})
	# 按需加载当前地图的试招，避免进场时读取另一张地图的测试脚本。
	var test_skill := load(test_skill_path) as GDScript if not test_skill_path.is_empty() else null
	if test_skill != null:
		var def: Dictionary = test_skill.get_script_constant_map()["DEF"]
		_add("测试", "【测试】" + str(def["name"]), str(def.get("note", "")),
			{"kind": "test_skill", "script": test_skill, "param_defs": def["params"], "params": Params.defaults(def["params"])})
	_fill_picker("")
	_build_catalog.call_deferred()


## 触屏试招键靠在调试入口旁，右侧腾给飞遁和战斗键。
func layout_touch(safe: Rect2, factor: float, skin: Theme) -> void:
	Layout.layout_touch_entry(button, skin.default_font, {"safe": safe, "scale": factor}, true)


func _add(group: String, label: String, description: String, entry: Dictionary) -> void:
	entry["group"] = group
	entry["label"] = label
	entry["description"] = description
	entry["index"] = catalog.size()
	catalog.append(entry)


func _build_catalog() -> void:
	for id: String in Heroes.ids():
		var source := "拳" if id == Heroes.DEFAULT else "剑"
		_add_moves("兵器", source, "weapon", id, Heroes.def_of(id).get("skills", []))
	for id: String in Spells.SPELL_ORDER:
		var spell: Dictionary = Spells.SPELLS[id]
		_add("法诀", "法诀 · %s" % spell["name"], str(spell["tip"]), {"kind": "spell", "chain": [id]})
	for id: String in Arts.ORDER:
		var art: Dictionary = Arts.ARTS[id]
		_add("法诀", "法诀 · %s" % art["name"], str(art["tip"]), {"kind": "spell", "chain": Arts.pieces(id)})
	# 预设和单招共用正式编链规则，便于在战斗中对照上下文差异。
	for preset: Array in Spells.PRESETS:
		_add("法诀", "法诀 · 预设 · %s" % preset[0], "按试招键依次释放预设诀链。",
			{"kind": "spell", "chain": preset[1]})
	var deadline := Time.get_ticks_usec() + 2400
	for id: String in Inherits.ids():
		var def := Inherits.get_def(id)
		if not def.is_empty():
			_add_moves("上古传承", Inherits.name_of(id), "inherit", id, def.get("skills", []))
		if Time.get_ticks_usec() >= deadline:
			await get_tree().process_frame
			if not is_inside_tree():
				return
			deadline = Time.get_ticks_usec() + 2400
	loaded = true
	_fill_picker(_filter.text)


func _add_moves(group: String, source_name: String, kind: String, source: String, skills: Array) -> void:
	for slot in skills.size():
		var info: Dictionary = skills[slot]
		_add(group, "%s · %s" % [source_name, info["name"]], str(info.get("desc", "")),
			{"kind": kind, "source": source, "slot": slot, "awake": false})
		if not str(info.get("awake_name", "")).is_empty():
			_add(group, "%s · %s（觉醒）" % [source_name, info["awake_name"]], str(info.get("awake", "")),
				{"kind": kind, "source": source, "slot": slot, "awake": true})


func _fill_picker(value: String) -> void:
	var query := value.strip_edges().to_lower()
	var selected_index := int(trial.entry.get("index", -1))
	var selected_row := 0
	picker.clear()
	picker.add_item("无", -1)
	picker.set_item_metadata(0, -1)
	var group := ""
	for entry in catalog:
		var index := int(entry["index"])
		var label := str(entry["label"])
		var section := str(entry["group"])
		if index != selected_index and not query.is_empty() and not (label + section).to_lower().contains(query):
			continue
		if group != section:
			group = section
			picker.add_separator(group)
		picker.add_item(label)
		var row := picker.item_count - 1
		picker.set_item_metadata(row, index)
		picker.set_item_tooltip(row, str(entry["description"]))
		if index == selected_index:
			selected_row = row
	picker.select(selected_row)
	_describe()


func _on_skill_selected(row: int) -> void:
	if picker.is_item_separator(row):
		return
	_cancel_pointer()
	var i := int(picker.get_item_metadata(row))
	trial.choose(catalog[i] if i >= 0 else {})
	_describe()
	_build_params()
	if i < 0:
		_timer.stop()
	else:
		_frame_time = Time.get_ticks_msec()
		_timer.start()
	_refresh_button()


## 试招配置由技能页统一编辑，移除机位后不再从外部覆盖条目参数。
func _build_params() -> void:
	var defs: Array = trial.entry.get("param_defs", [])
	Params.build(_params_box, defs, trial.entry.get("params", {}))


func _describe() -> void:
	if not trial.entry.is_empty():
		_detail.text = str(trial.entry["description"])
	elif loaded:
		_detail.text = ""
	else:
		_detail.text = "正在载入正式技能…"


func set_playing(enabled: bool) -> void:
	_allow_input = enabled
	if not enabled:
		_cancel_pointer()
	_refresh_button()


func _tick_button() -> void:
	var now := Time.get_ticks_msec()
	trial.advance(clampf(float(now - _frame_time) * 0.001, 0.0, 0.25) if _allow_input else 0.0)
	_frame_time = now
	_refresh_button()


func _refresh_button() -> void:
	if not is_instance_valid(button):
		return
	button.visible = _allow_input and not trial.entry.is_empty() and not get_tree().paused
	if not button.visible:
		return
	var kind := str(trial.entry["kind"])
	var holding := trial.held()
	var cd := trial.cooldown()
	button.disabled = not trial.can_press() or (kind == "test_skill" and not holding and cd > 0.0)
	# 手机上的文案只显示操作或状态，技能名和蓄力提示不会把点击区域撑宽。
	var text := "试招" if _touch_layout else "试招 · " + str(trial.entry["label"])
	if holding and kind == "prototype":
		text = "松手" if _touch_layout else "松手释放 · 蓄力飞刃"
	elif holding and kind == "test_skill":
		text = "释放" if _touch_layout else "再点一次释放 · %s" % trial.test_status()
	elif cd > 0.0:
		text = "%d秒" % ceili(cd) if _touch_layout else text + "  %.1fs" % cd
	elif not trial.notice.is_empty():
		text = "受限" if _touch_layout else trial.notice
	if not _touch_layout:
		text += "  [%s]" % OS.get_keycode_string(TEST_KEY)      # 桌面：键上标出快捷键
	button.text = text
	button.tooltip_text = str(trial.entry["description"])


func handle(event: InputEvent) -> bool:
	if not is_instance_valid(button) or not button.visible or get_tree().paused:
		return false
	var test_skill := str(trial.entry.get("kind", "")) == "test_skill"
	if event is InputEventKey and (event as InputEventKey).physical_keycode == TEST_KEY and not (event as InputEventKey).echo:
		var key := event as InputEventKey
		if test_skill:
			# 测试技能：点一下 T 开始蓄力，再点一下释放（鼠标被镜头占着时用）
			if key.pressed:
				_press_at(Vector2.ZERO)
		elif key.pressed and not _key_held and not _mouse_held and _finger < 0:
			# 其他试招：键盘和按钮同一套操作，按下 / 抬起对应按住 / 松开
			_key_held = true
			_press_at(Vector2.ZERO)
		elif not key.pressed and _key_held:
			_key_held = false
			trial.release()
			_refresh_button()
		return true
	if test_skill and trial.held() and event is InputEventMouseButton and not _touch_layout 			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# 蓄力中鼠标已交给镜头：任意位置左键再点一下就是释放
		if (event as InputEventMouseButton).pressed:
			Input.action_release("attack")
			_press_at(Vector2.ZERO)
		else:
			_mouse_held = false      # 点开始蓄力的那次左键抬起，别让它一直当按住
		return true
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if _finger == touch.index and not touch.pressed:
			_finger = -1
			if touch.canceled:
				trial.cancel_input()
			else:
				trial.release()
			_refresh_button()
			return true
		if touch.pressed and _finger < 0 and not _mouse_held and _contains(touch.position):
			_finger = touch.index
			_press_at(touch.position)
			return true
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _finger == drag.index:
			trial.steer(drag.position - _origin)
			return true
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.device != InputEvent.DEVICE_ID_EMULATION and _finger < 0:
			if _mouse_held and not mouse.pressed:
				_mouse_held = false
				trial.release()
				_refresh_button()
				return true
			if mouse.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and _contains(mouse.position):
				# 左键的普攻按态在视口处理之前已经更新，清掉鼠标产生的长按，保留 J 键。
				if mouse.is_action_pressed("attack") and not Input.is_physical_key_pressed(KEY_J):
					Input.action_release("attack")
				_mouse_held = true
				_press_at(mouse.position)
				return true
	elif event is InputEventMouseMotion and _mouse_held:
		trial.steer((event as InputEventMouseMotion).position - _origin)
		return true

	if trial.has_melee_context() and _is_regular_combat(event):
		# 正式按键只交还给原来的技能脚本，试招前摇期间按正常动作规则等待收招。
		return not trial.yield_to_combat()
	return false


func _contains(pos: Vector2) -> bool:
	return button.get_global_rect().has_point(pos)


func _press_at(pos: Vector2) -> void:
	_origin = pos
	if not button.disabled:
		var starting := not trial.held()
		trial.press()
		if starting and trial.held() and str(trial.entry.get("kind", "")) == "test_skill" and not _touch_layout:
			# 点下开始蓄力后鼠标交给镜头，才能一边蓄力一边转视角
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_refresh_button()


func _is_regular_combat(event: InputEvent) -> bool:
	for action: String in Player.SKILL_ACTIONS:
		if event.is_action_pressed(action):
			return true
	for action: StringName in [&"attack", &"fruit", &"awaken", &"weapon_next", &"weapon_1", &"weapon_2", &"weapon_3"]:
		if event.is_action_pressed(action):
			return true
	return false


func _cancel_pointer() -> void:
	_finger = -1
	_mouse_held = false
	_key_held = false
	trial.cancel_input()


func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT) and is_instance_valid(trial):
		_cancel_pointer()
