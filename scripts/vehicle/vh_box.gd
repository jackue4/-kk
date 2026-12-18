extends CanvasLayer
## VH-01 载具 · 调校（F10 GM 面板「载具」页里，_tasks/gm/gm_car.gd 挂）：into = 页面，这辆车档案里每个数一根滑杆，拖了当场生效；
## 「复制改动」把改过的数放进剪贴板，贴回 vh_tune.gd。「实时数据」勾上 = 画面左边一直显示车速 / 漂移 / 轮胎这些（收起面板也在）。故意不写 class_name。

const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const PH := ["平常", "进入", "维持", "收尾"]
## 分组 → 键
const GROUPS := [["动力", ["top", "acc", "curve", "launch", "brake", "nos", "nos_top", "tank", "fill"]], ["抓地", ["mu_f", "mu_r", "pk_f", "pk_r", "fall_f", "fall_r", "aero", "cg", "shift", "pow_f", "pow_r", "off_grip", "off_top"]],
	["转向", ["lock", "bite", "up", "back", "expo", "L", "inertia"]], ["辅助", ["resp", "counter", "stab", "tc"]], ["漂移", ["d_kick", "d_ang", "d_min", "d_k", "d_c", "d_gas", "d_turn", "d_drive", "d_loss", "d_rec", "natural"]], ["车身", ["roll", "dive", "sus", "damp", "mass"]]]

var ctl: Node
var into: Control
var _txt: Label
var _list: VBoxContainer
var _id := ""
var _t := 0.0


func _ready() -> void:
	layer = 60
	_txt = Label.new()
	_txt.position = Vector2(16, 190)
	_txt.add_theme_font_size_override("font_size", 17)
	_txt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_txt.add_theme_constant_override("outline_size", 6)
	add_child(_txt)
	_txt.visible = false
	var v := VBoxContainer.new()
	into.add_child(v)
	var live := CheckButton.new()
	live.text = "实时数据（画面左边，收起面板也显示）"
	live.focus_mode = Control.FOCUS_NONE
	live.toggled.connect(func(on: bool) -> void: _txt.visible = on)
	v.add_child(live)
	var tl := Label.new()
	tl.text = "调校这辆车（只改这一局，复制出来贴回 vh_tune.gd 才算数）"
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tl)
	var h := HBoxContainer.new()
	v.add_child(h)
	for b: Array in [["还原", _reset], ["复制改动", _copy]]:
		var bt := Button.new()
		bt.text = str(b[0])
		bt.focus_mode = Control.FOCUS_NONE
		bt.pressed.connect(b[1] as Callable)
		h.add_child(bt)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_list)
	_fill()


func _fill() -> void:
	_id = str(ctl.get("car_id"))
	for c in _list.get_children():
		c.queue_free()
	var d: Dictionary = Tune.of(_id)
	var org: Dictionary = Tune.CARS[_id]
	for g: Array in GROUPS:
		var t := Label.new()
		t.text = "—— %s ——" % g[0]
		_list.add_child(t)
		for k: String in g[1]:
			var row := HBoxContainer.new()
			_list.add_child(row)
			var nm := Label.new()
			nm.custom_minimum_size.x = 78.0
			nm.text = k
			row.add_child(nm)
			var o := float(org[k])
			var s := HSlider.new()
			s.min_value = 0.0
			s.max_value = maxf(o * 2.2, 1.0)
			s.step = s.max_value / 400.0
			s.value = float(d[k])
			s.focus_mode = Control.FOCUS_NONE
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(s)
			var val := Label.new()
			val.custom_minimum_size.x = 66.0
			val.text = str(snappedf(float(d[k]), 0.0001))
			row.add_child(val)
			s.value_changed.connect(func(x: float) -> void:
				d[k] = x
				val.text = str(snappedf(x, 0.0001))
				val.modulate = Color(1.0, 0.8, 0.3) if absf(x - o) > s.step else Color.WHITE)


func _reset() -> void:
	var d: Dictionary = Tune.of(_id)
	for k: String in Tune.CARS[_id]:
		d[k] = Tune.CARS[_id][k]
	_fill()


func _copy() -> void:
	var d: Dictionary = Tune.of(_id)
	var out := PackedStringArray()
	for g: Array in GROUPS:
		for k: String in g[1]:
			if absf(float(d[k]) - float(Tune.CARS[_id][k])) > 1e-5:
				out.append('"%s": %s' % [k, str(snappedf(float(d[k]), 0.0001))])
	DisplayServer.clipboard_set("%s：%s" % [_id, ", ".join(out)])
	print("[vh] ", _id, " 改动：", ", ".join(out))


func _process(dt: float) -> void:
	if str(ctl.get("car_id")) != _id:
		_fill()
	_t -= dt
	if _t > 0.0 or not _txt.visible:
		return
	_t = 0.08
	var s: RefCounted = ctl.get("sim")
	if s == null:
		return
	var v: Vector3 = s.get("vel")
	var g: Dictionary = s.get("dbg")
	_txt.text = "%s\n车速 %.0f 公里/时  %d 挡  转速 %.0f%%\n油门 %.2f  刹车 %.2f  手刹 %s\n方向 %.2f → %.2f\n侧向速度 %.1f 米/秒\n横摆 %.0f 度/秒\n漂移 %s  角 %.0f 度  后轴剩 %.0f%%\n前轮滑 %.1f 度 用 %.0f%%\n后轮滑 %.1f 度 用 %.0f%%\n辅助 %.1f\n草地 %.0f%%  着地 %s\n蓝氮 %.0f%%  黄氮 %.1f" % [
		Tune.of(_id)["name"], float(s.call("speed")) * 3.6, int(s.get("gear")), float(s.get("rpm")) * 100.0, float(s.get("in_gas")), float(s.get("in_brake")), "拉" if bool(s.get("in_hand")) else "-",
		float(s.get("in_steer")), float(s.get("steer")), v.dot(s.call("left")), rad_to_deg(float(s.get("yaw_rate"))), PH[int(s.get("phase"))], rad_to_deg(float(s.get("ang"))), float(s.get("rear_k")) * 100.0,
		rad_to_deg(float(g.get("af", 0.0))), float(g.get("uf", 0.0)) * 100.0, rad_to_deg(float(g.get("ar", 0.0))), float(g.get("ur", 0.0)) * 100.0, float(g.get("help", 0.0)), float(s.get("off")) * 100.0, "是" if bool(s.get("grounded")) else "否", float(s.get("nitro")) * 100.0, float(s.get("burst"))]
