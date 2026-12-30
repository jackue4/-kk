extends Control
## 神识一扫的按钮（2026-12-28 从小地图上拆出来，小地图现在点开世界地图）。样子跟旁边的背包、法诀圆钮一样；
## 冷却时盖一块扇形、写秒数。规则、冷却、键盘 C 都还在 shen_shi.gd。
## 故意不写 class_name：const ScanButton := preload("res://scripts/worldmap/scan_button.gd")

const HK := preload("res://scripts/vivid/hud_pen.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const MapPen := preload("res://scripts/worldmap/map_pen.gd")

var mgr: Node
var taps := 0                 # 自检看
var _src := 0                 # 谁按下的：1 鼠标 / 2 触点；谁按下只认谁抬起
var _drawn := -1              # 上次画的秒数，变了才重画


func _init(d: float) -> void:
	custom_minimum_size = Vector2(d, d)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("touch_ui")
	add_to_group(&"drop_press")


func _scan() -> Node:
	var ss: Variant = mgr.get("shenshi") if is_instance_valid(mgr) else null
	return ss as Node if is_instance_valid(ss) else null


func _gui_input(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b != null and b.button_index == MOUSE_BUTTON_LEFT:
		_tap(1, b.pressed)
		accept_event()


## 触屏层转来的触点：第二根手指点的时候只有这一路
func ui_touch(_idx: int, pressed: bool) -> void:
	_tap(2, pressed)


## 松开传不到了（断线层盖上来、面板打开）：放掉，下一下才点得动
func drop() -> void:
	_src = 0
	queue_redraw()


func _tap(src: int, pressed: bool) -> void:
	if pressed and _src == 0:
		_src = src
		var ss := _scan()
		if ss != null:
			taps += 1
			ss.call("scan")
		queue_redraw()
	elif not pressed and _src == src:
		_src = 0
		queue_redraw()


func _process(_dt: float) -> void:
	var ss := _scan()
	visible = ss != null
	if ss == null:
		return
	var left := float(ss.get("cd_left"))
	# 冷却时一秒动 5 次就够看；好了以后不重画
	var now := ceili(left * 5.0)
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _draw() -> void:
	var ss := _scan()
	if ss == null:
		return
	var c := size * 0.5
	var r := size.x * 0.5 - 5.0
	var k := clampf(float(ss.call("ready_k")), 0.0, 1.0)
	var pen := HK.Pen.new()
	pen.circle(c + Vector2(0.0, 4.0), r, Color(0, 0, 0, 0.35))
	pen.circle(c, r, VK.ACCENT if _src != 0 else Color(0.08, 0.09, 0.14, 0.88))
	pen.band(c, r - 3.0, r, 0.0, TAU, Color(1, 1, 1, 0.95 if k >= 1.0 else 0.45))
	if k < 1.0:
		pen.band(c, r - 5.0, r, -PI * 0.5, -PI * 0.5 + TAU * k, VK.LIME)
	pen.flush(self)
	var ip := MapPen.new()
	ip.icon("sense", c, r * 1.06, Color(1, 1, 1, 1.0 if k >= 1.0 else 0.28))
	ip.flush(self)
	if k < 1.0:
		var tp := HK.Pen.new()
		tp.text(VK.title(), str(ceili(float(ss.get("cd_left")))), c.x, c.y, int(r * 0.72), VK.WHITE, 1, 4)
		tp.flush(self)
