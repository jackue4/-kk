extends CanvasLayer
## 三渲二调参面板（2026-12-08 晚用户：「做一个工具，把一些能调的参数给我，我自己来调」）。在 F10 GM 面板的「画风」页里（into = 嵌进哪个容器；不给就自己弹一块，只有 cel_shot 自检这么用）。
## 参数表 / 默认值 / 存档都在 cel_tune.gd：拖动立刻生效，停手 0.6 秒自动存 user://cel_tune.json（只存改过的项），下次开游戏接着用。
## 右键滑条 = 这一项恢复默认；改过的项名字变粉；「复制参数」把全部数值（带改过的标记）放进剪贴板，粘贴给 Claude 就能定成默认。
## 面板吃掉自己身上的鼠标事件（camera_rig 用 _unhandled_input，点面板不会抓鼠标 / 转镜头）；点面板外的画面就回到游戏操作。
## 故意不写 class_name。

const Tune := preload("res://scripts/cel/cel_tune.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const LEVELS := ["关", "光照", "+角色", "全套"]

var cm: Node                      # cel_mode.gd
var font: Font
var into: Control = null

var _rows := {}                   # 键 → {"s": HSlider, "v": Label, "n": Label}
var _lv_btns: Array[Button] = []
var _status: Label
var _status_t := 0.0
var _reset_btn: Button
var _reset_arm := 0.0
var _save_t := -1.0
var _syncing := false


func _ready() -> void:
	layer = 118
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sync_all()


func close() -> void:
	visible = false
	if _save_t >= 0.0:
		_save_now()


func _process(dt: float) -> void:
	if not visible or (into != null and not into.is_visible_in_tree()):
		if _save_t >= 0.0:
			_save_now()
		return
	if _save_t >= 0.0:
		_save_t -= dt
		if _save_t < 0.0:
			_save_now()
	if _status_t > 0.0:
		_status_t -= dt
		if _status_t <= 0.0:
			_status.text = ""
	if _reset_arm > 0.0:
		_reset_arm -= dt
		if _reset_arm <= 0.0:
			_reset_btn.text = "全部恢复默认"
	var lv := int(cm.call("cur_level")) if cm != null else 0
	for i in _lv_btns.size():
		_lv_btns[i].set_pressed_no_signal(i == lv)


# ---------- 搭界面 ----------

func _build() -> void:
	if into != null:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		into.add_child(box)
		_fill(box)
		return
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var th := Theme.new()
	if font != null:
		th.default_font = font
	th.default_font_size = 17
	var panel := PanelContainer.new()
	panel.theme = th
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -480.0
	panel.offset_right = -14.0
	panel.offset_top = 14.0
	panel.offset_bottom = -14.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.085, 0.13, 0.9)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 14
	sb.set_content_margin_all(16.0)
	sb.border_color = VK.alpha(VK.SKY, 0.35)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(_label("三渲二调参", 24, Color(1, 1, 1)))
	_fill(col)


func _fill(col: VBoxContainer) -> void:
	var tip := _label("拖动立刻生效，停手自动保存。右键滑条 = 这一项恢复默认，鼠标停在名字上看说明。改过的项名字是粉色。", 14, Color(0.72, 0.76, 0.86))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tip)

	var lvr := HBoxContainer.new()
	lvr.add_theme_constant_override("separation", 6)
	col.add_child(lvr)
	lvr.add_child(_label("档位", 16, Color(0.85, 0.88, 0.95)))
	for i in LEVELS.size():
		var b := _button(LEVELS[i])
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			if cm != null:
				cm.call("set_level", i))
		lvr.add_child(b)
		_lv_btns.append(b)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	col.add_child(foot)
	_reset_btn = _button("全部恢复默认")
	_reset_btn.pressed.connect(_on_reset)
	foot.add_child(_reset_btn)
	var cp := _button("复制参数")
	cp.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(Tune.dump())
		_say("已复制，粘贴给 Claude 就能定成默认"))
	foot.add_child(cp)
	_status = _label("", 14, VK.TEAL)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	if into != null:
		scroll.free()
		col.add_child(list)
	else:
		col.add_child(scroll)
		scroll.add_child(list)
	var group := ""
	for p: Array in Tune.PARAMS:
		if str(p[2]) != group:
			group = str(p[2])
			var gl := _label(group, 18, VK.LIME)
			gl.custom_minimum_size.y = 34.0
			gl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			list.add_child(gl)
			var line := ColorRect.new()
			line.color = VK.alpha(VK.LIME, 0.35)
			line.custom_minimum_size = Vector2(0.0, 1.0)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			list.add_child(line)
		list.add_child(_row(p))
	var path := _label("存档：" + ProjectSettings.globalize_path(Tune.path()), 12, VK.MUTE)
	path.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	col.add_child(path)


func _row(p: Array) -> Control:
	var k: String = p[0]
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	r.tooltip_text = str(p[8]) if str(p[8]) != "" else str(p[1])
	var n := _label(str(p[1]), 16, Color(1, 1, 1))
	n.custom_minimum_size.x = 150.0
	n.mouse_filter = Control.MOUSE_FILTER_PASS
	n.tooltip_text = r.tooltip_text
	r.add_child(n)
	var s := HSlider.new()
	s.min_value = float(p[4])
	s.max_value = float(p[5])
	s.step = float(p[6])
	s.value = Tune.val(k)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.y = 24.0
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false          # 滚轮留给列表滚动，别在滑条上改值
	s.tooltip_text = r.tooltip_text
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	s.add_theme_stylebox_override("slider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = VK.SKY
	fill.set_corner_radius_all(3)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	s.add_theme_stylebox_override("grabber_area", fill)
	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = VK.SKY.lightened(0.25)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	s.value_changed.connect(_on_slide.bind(k))
	s.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			s.value = Tune.default_of(k)
			s.accept_event())
	r.add_child(s)
	var vl := _label(Tune.fmt(k), 16, Color(0.9, 0.93, 1.0))
	vl.custom_minimum_size.x = 58.0
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(vl)
	_rows[k] = {"s": s, "v": vl, "n": n}
	_mark(k)
	return r


func _label(t: String, sz: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	var base := StyleBoxFlat.new()
	base.bg_color = Color(1, 1, 1, 0.08)
	base.set_corner_radius_all(10)
	base.content_margin_left = 12.0
	base.content_margin_right = 12.0
	base.content_margin_top = 5.0
	base.content_margin_bottom = 5.0
	var hov := base.duplicate() as StyleBoxFlat
	hov.bg_color = Color(1, 1, 1, 0.16)
	var on := base.duplicate() as StyleBoxFlat
	on.bg_color = VK.BLUE
	b.add_theme_stylebox_override("normal", base)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_color_override("font_color", Color(0.9, 0.93, 1.0))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_pressed_color", Color(1, 1, 1))
	return b


# ---------- 交互 ----------

func _on_slide(x: float, k: String) -> void:
	if _syncing:
		return
	Tune.set_val(k, x)
	(_rows[k]["v"] as Label).text = Tune.fmt(k)
	_mark(k)
	_save_t = 0.6


func _mark(k: String) -> void:
	var changed := absf(Tune.val(k) - Tune.default_of(k)) > 0.0001
	(_rows[k]["n"] as Label).add_theme_color_override("font_color", VK.PINK.lightened(0.25) if changed else Color(1, 1, 1))


## 全部恢复默认要点两次（3 秒内），免得手滑把调好的一套清掉
func _on_reset() -> void:
	if _reset_arm <= 0.0:
		_reset_arm = 3.0
		_reset_btn.text = "再点一次确认"
		return
	_reset_arm = 0.0
	_reset_btn.text = "全部恢复默认"
	Tune.reset_all()
	_sync_all()
	_save_now()
	_say("已恢复默认")


func _sync_all() -> void:
	_syncing = true
	for k: String in _rows:
		(_rows[k]["s"] as HSlider).value = Tune.val(k)
		(_rows[k]["v"] as Label).text = Tune.fmt(k)
		_mark(k)
	_syncing = false


func _save_now() -> void:
	_save_t = -1.0
	Tune.save()
	_say("已保存")


func _say(t: String) -> void:
	_status.text = t
	_status_t = 2.5
