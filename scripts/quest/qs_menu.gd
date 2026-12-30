extends CanvasLayer
## NQ-01 新手任务 · 点追踪条（电脑按 N）弹出来的小牌子：接着做 / 跳过这一步 / 全部跳过（要再确认一次）。开着时世界停住。
## 样子照 docs/10_界面设计规范.md：黑面板 + 浅灰胶囊按钮。
## 故意不写 class_name：const Menu := preload("res://scripts/quest/qs_menu.gd")。

signal picked(what: String)      # "" 接着做 / "step" 跳过这一步 / "all" 全部跳过

const Cap := preload("res://scripts/vivid/cap.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const QsCard := preload("res://scripts/quest/qs_card.gd")

const SZ := Vector2(560.0, 400.0)
const BTN := Vector2(440.0, 62.0)

var goal := ""
var ask := false
var btns: Array[Button] = []
var _dim: ColorRect
var _box: Control
var _paused := false
var _mouse := Input.MOUSE_MODE_VISIBLE
var _touch_ctl: Node = null
var _touch_was := false
var _shut := false


func open(goal_text: String, touch_ctl: Node, pause_world: bool) -> void:
	goal = goal_text
	layer = 61
	process_mode = Node.PROCESS_MODE_ALWAYS
	_touch_ctl = touch_ctl
	if pause_world and not get_tree().paused:
		get_tree().paused = true
		_paused = true
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _touch_ctl != null:
		_touch_was = bool(_touch_ctl.get("blocked"))
		_touch_ctl.set("blocked", true)
	var vs := get_viewport().get_visible_rect().size
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.5)
	_dim.size = vs
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.add_to_group("touch_ui")
	add_child(_dim)
	_box = Control.new()
	_box.size = SZ
	_box.position = ((vs - SZ) * 0.5).round()
	_box.draw.connect(_draw_box)
	add_child(_box)
	for i in 3:
		var b := QsCard.flat_button("", BTN, 25)
		b.position = Vector2((SZ.x - BTN.x) * 0.5, 144.0 + 80.0 * float(i))
		b.pressed.connect(_press.bind(i))
		b.add_to_group("touch_ui")
		_box.add_child(b)
		btns.append(b)
	_fill()
	VKFx.fade_in(_dim, 0.0, 0.15)
	VKFx.pop(_box, 0.94, 0.2)


func _fill() -> void:
	var t: Array = ["再想想", "确定，全部跳过", ""] if ask else ["接着做", "跳过这一步", "全部跳过"]
	for i in 3:
		btns[i].text = str(t[i])
		btns[i].visible = str(t[i]) != ""
	_box.queue_redraw()


func _press(i: int) -> void:
	if _shut:
		return
	if ask:
		if i == 0:
			ask = false
			_fill()
		else:
			_close("all")
		return
	match i:
		0:
			_close("")
		1:
			_close("step")
		2:
			ask = true
			_fill()


func _close(what: String) -> void:
	_shut = true
	_restore()
	picked.emit(what)
	queue_free()


func _restore() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if _paused:
		tree.paused = false
		_paused = false
	if _mouse == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = _mouse
	if _touch_ctl != null and is_instance_valid(_touch_ctl):
		_touch_ctl.set("blocked", _touch_was)


func _exit_tree() -> void:
	if not _shut:
		_restore()


## 键盘全吃掉：Esc / N = 接着做
func _input(ev: InputEvent) -> void:
	if _shut or not (ev is InputEventKey):
		return
	get_viewport().set_input_as_handled()
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.physical_keycode in [KEY_ESCAPE, KEY_N]:
		_close("")


func _draw_box() -> void:
	var pen := HudPen.Pen.new()
	Cap.pill(pen, Rect2(Vector2.ZERO, SZ), 1.0, 0.95, 34.0)
	var f: Font = Cap.font()
	Cap.text(pen, "全部跳过？" if ask else "新手任务", SZ.x * 0.5, 50.0, 31, Color.WHITE, 1)
	var s := "功能照样按等级开放，任务不会再出现" if ask else goal
	Cap.text(pen, s, SZ.x * 0.5, 98.0, VK.fit_fs(f, s, 22, SZ.x - 60.0, 15), Color("c9c9ce"), 1)
	pen.flush(_box)
