extends RefCounted
## PF-97b：调试面板保留原入口，档位、单项、存档和切关应用由运行时脚本承担。

const Quality := preload("res://scripts/quality.gd")

const ORDER: Array[String] = Quality.ORDER
const NAMES: Dictionary = Quality.NAMES
const PRESETS: Dictionary = Quality.PRESETS
const SHADOWS: Array[String] = Quality.SHADOWS
const CELS: Array[String] = Quality.CELS


static func ultra_visible(host: Node) -> bool:
	return Quality.ultra_visible(host)


static func cel_node(host: Node) -> Node:
	return Quality.cel_node(host)


static func current(host: Node) -> String:
	if Quality.baseline:
		return str(host.get_meta("debug_quality_preset", "")) if host != null else ""
	return Quality.current()


## 四档按钮放进 row；按下后切档并调用 refresh
static func build_buttons(panel: Node, row: Control, host: Node, level: Node, refresh: Callable) -> void:
	# 独立地图没有主场景切关钩子，首次画面页刷新前恢复已存的视口设置。
	if host != null and not host.has_meta("debug_quality_preset"):
		Quality.apply(level, host)
	for id: String in [Quality.AUTO] + ORDER:
		if id == "ultra" and not ultra_visible(host):
			continue
		var preset := id
		panel.call("_button", row, str(NAMES[id]), func() -> void:
			apply_preset(host, level, preset)
			refresh.call())


static func apply_preset(host: Node, level: Node, id: String) -> void:
	if host == null or not (PRESETS.has(id) or id == Quality.AUTO) or (id == "ultra" and not ultra_visible(host)):
		return
	if not Quality.baseline:
		if Quality.select_preset(host, id):
			Quality.apply_selection(host, level)
		return
	# 对照时只保留 Q1 的即时预览，建场和配置继续走旧读法。
	Quality.preview_q1(host, level, Quality.auto_target() if id == Quality.AUTO else id)


## 调试入口已在切关后回调，复用与正式入口相同的应用逻辑。
static func reapply(host: Node) -> void:
	if not is_instance_valid(host):
		return
	var level: Node = _level_of(host)
	if Quality.baseline:
		Quality.reapply_q1(host, level)
	else:
		Quality.apply(level, host)


static func _level_of(host: Node) -> Node:
	var level := host.get("level") as Node
	if is_instance_valid(level):
		return level
	var hub := host.get("hub") as Node
	if is_instance_valid(hub) and host.has_method("_in_hub") and bool(host.call("_in_hub")):
		return hub
	return host.get("hall") as Node


static func sun_of(level: Node) -> DirectionalLight3D:
	return Quality.sun_of(level)


static func glow_on(host: Node) -> bool:
	return Quality.glow_on(host)


static func debris_lite(level: Node) -> int:
	return Quality.debris_lite(level)


## 「画质单项」一节：阴影级别、碎块精简、三渲二、场景描线。返回刷新函数（切档后调用）
static func build_items(panel: Node, page: VBoxContainer, host: Node, level: Node) -> Callable:
	panel.call("_note", page, "画质单项（PF-97）：档位和各项都会记住，下次打开还在；标「重进」的进下一张图才生效，其余即时")
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(status)
	var shadow := panel.call("_choice", page, "日光阴影级别（即时）", SHADOWS) as OptionButton
	shadow.item_selected.connect(func(i: int) -> void: Quality.set_item(host, level, "shadow", i))
	var debris_btn: CheckButton = null
	if debris_lite(level) >= 0:
		debris_btn = panel.call("_toggle_button", page, "碎块精简（即时：150 m 外不出碎块、倒楼喷射减半；碎块池上限重进生效）",
				debris_lite(level) == 1, func(on: bool) -> void: Quality.set_item(host, level, "debris_lite", on)) as CheckButton
	var cel := cel_node(host)
	var cel_pick: OptionButton = null
	var lines_btn: CheckButton = null
	if cel != null:
		cel_pick = panel.call("_choice", page, "三渲二 / 漫画描边（即时）", CELS) as OptionButton
		lines_btn = panel.call("_toggle_button", page, "场景也描线（3 档时有效）",
				float(cel.get("lines_user")) != 0.0, func(on: bool) -> void: Quality.set_item(host, level, "scene_lines", on)) as CheckButton
	else:
		panel.call("_note", page, "三渲二 / 漫画描边：当前不可用（只有电脑 Forward+ 正常启动才有；网页和手机档用的兼容渲染器做不了）")
	var refresh := func() -> void:
		var id := current(host)
		status.text = "当前档位：%s%s" % [Quality.label() if not Quality.baseline else str(NAMES.get(id, "未选（进图默认）")),
				"" if ultra_visible(host) else "　· 本设备不显示极高档"]
		shadow.select(Quality.shadow_index(host, level))
		if debris_btn != null:
			debris_btn.set_pressed_no_signal(debris_lite(level) == 1)
		if cel_pick != null:
			cel_pick.select(int(cel.call("cur_level")))
			lines_btn.set_pressed_no_signal(float(cel.get("lines_user")) != 0.0)
		# 同页「场景画面」一节的阴影 / 辉光开关跟着同步
		for node: Node in page.get_children():
			var b := node as CheckButton
			if b == null:
				continue
			if b.text == "日光阴影" and sun_of(level) != null:
				b.set_pressed_no_signal(sun_of(level).shadow_enabled)
			elif b.text.begins_with("辉光"):
				b.set_pressed_no_signal(glow_on(host))
	if cel_pick != null:
		cel_pick.item_selected.connect(func(i: int) -> void:
			Quality.set_item(host, level, "cel", i)
			refresh.call())
	refresh.call()
	return refresh
