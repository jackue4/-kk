extends CanvasLayer
## NQ-01 新手任务 · 对话条：接头人说的话。底部一条黑胶囊：名字 + 一两行字，当面说的右边多一颗「接受」。
## 不切镜头、不锁视角、不停世界；电脑上按 T（和拾取、传送门同一个「互动」键），手机点那颗键。放着不管也会自己收（当面的算接受）。
## 样子照 docs/10_界面设计规范.md（圆润胶囊，scripts/vivid/cap.gd）。
## 故意不写 class_name：const Say := preload("res://scripts/quest/qs_say.gd")。

signal finished(accepted: bool)

const Cap := preload("res://scripts/vivid/cap.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const QsCard := preload("res://scripts/quest/qs_card.gd")

const W := 620.0
const H := 96.0
const BOTTOM := 172.0          # 离屏幕底多高（让开血条、武器经验条和架势条）
const CX := 0.385              # 中心在屏宽的几成：手机右边是一片按键，电脑右下是技能框，都往左让
const BTN := Vector2(132.0, 58.0)
const NAME_BG := Color("ff4f93")

var touch := false
var lines: Array = []
var hint := ""
var speaker := ""
var face := false              # 当面说：有「接受」
var _i := 0
var _t := 0.0
var _hold := 4.5
var _open := false
var _box: Control
var _btn: Button


func _init() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _ready() -> void:
	_box = Control.new()
	_box.name = "Say"
	_box.size = Vector2(W, H)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.draw.connect(_draw_box)
	_box.visible = false
	add_child(_box)
	_btn = QsCard.flat_button("接受", BTN, 24)
	_btn.name = "Accept"
	_btn.add_to_group("touch_ui")
	_btn.position = Vector2(W - BTN.x - 20.0, (H - BTN.y) * 0.5)
	_btn.pressed.connect(next)
	_box.add_child(_btn)


## who 名字；what 一句句说的话；opt：face 当面（最后一句等点「接受」）、hint 底下一行小字、secs 每句停多久
func open(who: String, what: Array, opt := {}) -> void:
	speaker = who
	lines = what
	face = bool(opt.get("face", false))
	hint = str(opt.get("hint", ""))
	_hold = float(opt.get("secs", 8.0 if face else 4.5))
	_i = 0
	_t = 0.0
	_open = true
	_btn.visible = face
	_label()
	_place()
	_box.visible = true
	_box.queue_redraw()
	VKFx.slide_in(_box, Vector2(0.0, 40.0), 0.0, 0.3)


func is_open() -> bool:
	return _open


func waiting() -> bool:
	return _open and face


## 下一句；最后一句 = 接受
func next() -> void:
	if not _open:
		return
	if _i + 1 < lines.size():
		_i += 1
		_t = 0.0
		_label()
		_box.queue_redraw()
		return
	close(true)


func close(accepted := false) -> void:
	if not _open:
		return
	_open = false
	var tw := VKFx.tween(_box)
	tw.tween_property(_box, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func() -> void:
		if not _open:
			_box.visible = false)
	finished.emit(accepted)


func box() -> Rect2:
	return Rect2(_box.global_position, _box.size) if _box.visible else Rect2()


func _label() -> void:
	var s := "接受" if _i + 1 >= lines.size() else "继续"
	_btn.text = s if touch else "%s  T" % s


func _place() -> void:
	var vs := get_viewport().get_visible_rect().size
	_box.position = Vector2(vs.x * CX - W * 0.5, vs.y - BOTTOM - H).round()


func _process(dt: float) -> void:
	if not _open:
		return
	_t += dt
	if _t >= _hold:
		next()


func _input(ev: InputEvent) -> void:
	if not waiting() or touch or not (ev is InputEventKey):
		return
	var k := ev as InputEventKey
	if k.pressed and not k.echo and k.physical_keycode == KEY_T:
		get_viewport().set_input_as_handled()
		next()


func _draw_box() -> void:
	if lines.is_empty():
		return
	var pen := HudPen.Pen.new()
	Cap.pill(pen, Rect2(Vector2.ZERO, _box.size), 1.0, 0.82, 30.0)
	var f: Font = Cap.font()
	var nw := VK.text_w(f, speaker, 20) + 28.0
	Cap.tag(pen, Rect2(26.0, -15.0, nw, 32.0), speaker, 20, NAME_BG)
	var room := W - 30.0 - (BTN.x + 40.0 if face else 28.0)
	var s := str(lines[_i])
	var y := H * 0.5 + 4.0 if hint == "" else 42.0
	Cap.text(pen, s, 30.0, y, VK.fit_fs(f, s, 25, room, 18), Color.WHITE)
	if hint != "":
		Cap.text(pen, hint, 30.0, 72.0, VK.fit_fs(f, hint, 18, room, 14), Color("c9c9ce"))
	pen.flush(_box)
