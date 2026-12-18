extends RefCounted
## 调试界面从显示尺寸换算到 Godot 逻辑坐标，避免小屏把文字和点击区域一起缩小。

const BODY_FONT := 19.0


static func metrics(window: Window) -> Dictionary:
	var viewport_size := window.get_visible_rect().size
	var display_size := Vector2(window.size)
	var insets := Vector4.ZERO
	if OS.has_feature("web"):
		# Canvas 绘图缓冲可能按 DPR 放大，点击和文字仍应按页面实际 CSS 尺寸计算。
		var result := str(JavaScriptBridge.eval("""
			(() => {
				const canvas = document.querySelector("canvas");
				if (!canvas) return "";
				const rect = canvas.getBoundingClientRect();
				if (!rect.width || !rect.height) return "";
				const probe = document.createElement("div");
				probe.style.cssText = "position:fixed;visibility:hidden;"
					+ "padding:env(safe-area-inset-top,0px) env(safe-area-inset-right,0px)"
					+ " env(safe-area-inset-bottom,0px) env(safe-area-inset-left,0px)";
				document.body.appendChild(probe);
				const css = getComputedStyle(probe);
				const left = Math.max(0, parseFloat(css.paddingLeft) - rect.left);
				const top = Math.max(0, parseFloat(css.paddingTop) - rect.top);
				const right = Math.max(0, rect.right - innerWidth + parseFloat(css.paddingRight));
				const bottom = Math.max(0, rect.bottom - innerHeight + parseFloat(css.paddingBottom));
				probe.remove();
				return [rect.width, rect.height, left, top, right, bottom].join(",");
			})()
""", true)).split_floats(",")
		if result.size() == 6:
			display_size = Vector2(result[0], result[1])
			insets = Vector4(result[2], result[3], result[4], result[5])
	elif OS.has_feature("android") or OS.has_feature("ios"):
		var bound := Rect2i(window.position, window.size)
		var safe := bound.intersection(DisplayServer.get_display_safe_area())
		var density := maxf(float(DisplayServer.screen_get_dpi(window.current_screen)) / 160.0, 1.0)
		display_size /= density
		if safe.has_area():
			insets = Vector4(safe.position.x - bound.position.x, safe.position.y - bound.position.y,
					bound.end.x - safe.end.x, bound.end.y - safe.end.y) / density
	display_size = display_size.max(Vector2.ONE)
	var ratio := viewport_size / display_size
	var low := Vector2(insets.x, insets.y) * ratio
	var high := Vector2(insets.z, insets.w) * ratio
	var safe_size := (viewport_size - low - high).max(Vector2.ONE)
	# 极窄的嵌入窗口仍要留出至少一组标题和关闭键的空间。
	var fit := maxf(minf(safe_size.x / 240.0, safe_size.y / 180.0), 1.0)
	return {"safe": Rect2(low, safe_size), "scale": clampf(minf(ratio.x, ratio.y), 1.0, minf(6.0, fit))}


## 调试和试招并排放在左侧中段，避开角色信息、摇杆和右侧的飞遁键。
static func layout_touch_entry(button: Button, font: Font, info: Dictionary, beside_entry := false) -> void:
	var safe: Rect2 = info["safe"]
	var factor := float(info["scale"])
	var button_size := Vector2(48.0, 44.0) * factor
	button.theme = skin(font, factor, false)
	button.add_theme_font_size_override("font_size", roundi(16.0 * factor))
	# 两颗小键之间留出 8 个显示像素，避免点试招时碰到面板入口。
	var left := 66.0 if beside_entry else 10.0
	button.position = safe.position + Vector2(left * factor, safe.size.y * 0.45 - button_size.y * 0.5)
	button.size = button_size


static func skin(font: Font, factor: float, touch: bool) -> Theme:
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = roundi(BODY_FONT * factor)
	if not touch:
		return theme

	# 放大控件的边距和行距，保持实际点击区域随字号一起增长。
	var base := ThemeDB.get_default_theme()
	var states := {
		"Button": ["normal", "hover", "pressed", "disabled"],
		"CheckButton": ["normal", "hover", "pressed", "disabled"],
		"OptionButton": ["normal", "hover", "pressed", "disabled"],
		"LineEdit": ["normal", "read_only"],
		"TabContainer": ["tab_selected", "tab_hovered", "tab_unselected", "tab_disabled"],
	}
	for type: String in states:
		for style: String in states[type]:
			var box := base.get_stylebox(style, type).duplicate() as StyleBox
			box.set_content_margin(SIDE_LEFT, 10.0 * factor)
			box.set_content_margin(SIDE_RIGHT, 10.0 * factor)
			box.set_content_margin(SIDE_TOP, 12.0 * factor)
			box.set_content_margin(SIDE_BOTTOM, 12.0 * factor)
			theme.set_stylebox(style, type, box)
	theme.set_constant("separation", "VBoxContainer", roundi(8.0 * factor))
	theme.set_constant("separation", "HBoxContainer", roundi(8.0 * factor))
	theme.set_constant("h_separation", "HFlowContainer", roundi(8.0 * factor))
	theme.set_constant("v_separation", "HFlowContainer", roundi(8.0 * factor))
	theme.set_constant("v_separation", "PopupMenu", roundi(14.0 * factor))

	# 滑杆整行保持可点，放大轨道和拖柄以便手指看清当前值。
	for style: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		var track := base.get_stylebox(style, "HSlider").duplicate() as StyleBox
		track.set_content_margin(SIDE_TOP, 5.0 * factor)
		track.set_content_margin(SIDE_BOTTOM, 5.0 * factor)
		theme.set_stylebox(style, "HSlider", track)
	# 原生拖柄、开关和下拉符号也缩放，避免文字变大后状态图标仍只有几个显示像素。
	var icon_groups := [
		["HSlider", ["grabber", "grabber_highlight", "grabber_disabled"], 26.0],
		["CheckButton", ["checked", "unchecked", "checked_disabled", "unchecked_disabled"], 20.0],
		["OptionButton", ["arrow"], 14.0],
	]
	for group: Array in icon_groups:
		var type: String = group[0]
		var height := roundi(float(group[2]) * factor)
		for icon: String in group[1]:
			var texture := base.get_icon(icon, type)
			if texture == null:
				continue
			var pixels := texture.get_image()
			if pixels == null or pixels.is_empty():
				continue
			var width := maxi(1, roundi(float(pixels.get_width()) * height / pixels.get_height()))
			pixels.resize(width, height, Image.INTERPOLATE_BILINEAR)
			theme.set_icon(icon, type, ImageTexture.create_from_image(pixels))
	return theme


static func slider_hit_area(slider: HSlider) -> void:
	# 轨道保持细线，整行仍有约 44 个显示像素的点击高度。
	var resize_hit_area := func() -> void:
		slider.custom_minimum_size.y = ceilf(slider.get_theme_default_font_size() * 44.0 / BODY_FONT)
	slider.theme_changed.connect(resize_hit_area)
	resize_hit_area.call()
