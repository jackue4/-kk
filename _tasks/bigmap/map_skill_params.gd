extends RefCounted
## 技能可调参数的通用控件。技能条目配一张参数表（entry["param_defs"]）和一份当前值（entry["params"]），
## 技能页就按表画控件；控件改的就是同一份字典，技能下一次施放时读到新值，不需要技能再接任何界面代码。
##
## 参数项（字典）：
##   id      字典里的键          label  控件上的名字        tip  悬停说明（可选）
##   type    "slider"（默认）/ "toggle" / "choice"
##   value   默认值
##   slider  min / max / step / unit（单位，可选）
##   choice  options：[[显示名, 值], ...]
## 带了 param_defs 的条目，选中时技能页会显示这些控件和「恢复默认参数」。

const Layout := preload("res://_tasks/bigmap/map_debug_layout.gd")

## 由参数表得到默认值字典
static func defaults(defs: Array) -> Dictionary:
	var values := {}
	for item: Dictionary in defs:
		values[item["id"]] = item["value"]
	return values


## 在 parent 里画出全部控件（先清掉里面原有的），改动写回 values，再调 on_changed(id, value)
static func build(parent: Control, defs: Array, values: Dictionary, on_changed := Callable()) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
	if defs.is_empty():
		return
	for item: Dictionary in defs:
		match str(item.get("type", "slider")):
			"toggle":
				_toggle(parent, item, values, on_changed)
			"choice":
				_choice(parent, item, values, on_changed)
			_:
				_slider(parent, item, values, on_changed)
	var reset := Button.new()
	reset.name = "ResetParams"
	reset.text = "恢复默认参数"
	reset.pressed.connect(func() -> void:
		var fresh := defaults(defs)
		for key: String in fresh:
			values[key] = fresh[key]
			if on_changed.is_valid():
				on_changed.call(key, fresh[key])
		build(parent, defs, values, on_changed))
	parent.add_child(reset)


static func _slider(parent: Control, item: Dictionary, values: Dictionary, on_changed: Callable) -> void:
	var label := Label.new()
	# 手机参数名和值可以分行，避免长名称撑宽整个滚动区。
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.tooltip_text = str(item.get("tip", ""))
	parent.add_child(label)
	var slider := HSlider.new()
	slider.name = str(item["id"])
	slider.min_value = item["min"]
	slider.max_value = item["max"]
	slider.step = item["step"]
	slider.value = values.get(item["id"], item["value"])
	slider.tooltip_text = str(item.get("tip", ""))
	var decimals := 0 if float(item["step"]) >= 1.0 else 1
	var show := func(value: float) -> void:
		label.text = "%s  %s %s" % [item["label"], String.num(value, decimals), item.get("unit", "")]
	show.call(slider.value)
	slider.value_changed.connect(show)
	slider.value_changed.connect(func(value: float) -> void:
		values[item["id"]] = value
		if on_changed.is_valid():
			on_changed.call(item["id"], value))
	parent.add_child(slider)
	Layout.slider_hit_area(slider)


static func _toggle(parent: Control, item: Dictionary, values: Dictionary, on_changed: Callable) -> void:
	var box := CheckButton.new()
	box.name = str(item["id"])
	box.text = str(item["label"])
	box.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.tooltip_text = str(item.get("tip", ""))
	box.button_pressed = bool(values.get(item["id"], item["value"]))
	box.toggled.connect(func(on: bool) -> void:
		values[item["id"]] = on
		if on_changed.is_valid():
			on_changed.call(item["id"], on))
	parent.add_child(box)


static func _choice(parent: Control, item: Dictionary, values: Dictionary, on_changed: Callable) -> void:
	var label := Label.new()
	label.text = str(item["label"])
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.tooltip_text = str(item.get("tip", ""))
	parent.add_child(label)
	var pick := OptionButton.new()
	pick.name = str(item["id"])
	# 选项名称再长也只占本行宽度，完整选项仍在下拉菜单里显示。
	pick.fit_to_longest_item = false
	pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var options: Array = item["options"]
	var current: Variant = values.get(item["id"], item["value"])
	for i in options.size():
		pick.add_item(str(options[i][0]))
		if options[i][1] == current:
			pick.select(i)
	pick.item_selected.connect(func(index: int) -> void:
		values[item["id"]] = options[index][1]
		if on_changed.is_valid():
			on_changed.call(item["id"], options[index][1]))
	parent.add_child(pick)
