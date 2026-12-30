extends Control
## 电脑上的觉醒键（2026-12-23 用户：「觉醒值通过打斗获取，可以觉醒的时候，出来一个按钮即可」）。
## 和手机右下那颗「觉」一个样子：蓝色发光圆片 + 白火焰剪影，下沿挂一颗小键帽写着 V。平时没有，能觉醒了才弹出来。
## 用法：var k := AwkKey.new(); add_child(k); 每帧 k.show_key(能不能觉醒)。位置自己摆（position = 左上角，size 是定好的）。
## 按键本身走输入动作 awaken（air_melee.press_awaken / 联机走 main 的房间输入），这里只管画。
## 性能：整颗只画一次；呼吸只改光圈的透明度，收起后不跑 _process。
## 故意不写 class_name：const AwkKey := preload("res://scripts/vivid/awk_key.gd")

const VK := preload("res://scripts/vivid/vk.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")

const ICON := "res://assets/ui/touch/awaken.png"
const RAD := 36.0
const BOX := Vector2(104.0, 104.0)
const POP := 0.3              # 弹出来多久

var on := false               # 自检读：现在露着没有

var _halo: Control
var _tex: Texture2D
var _t := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = BOX
	pivot_offset = BOX * 0.5
	visible = false
	_halo = Control.new()
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo.size = BOX
	_halo.show_behind_parent = true
	_halo.draw.connect(_draw_halo)
	add_child(_halo)
	set_process(false)


func show_key(want: bool) -> void:
	if want == on:
		return
	on = want
	visible = want
	set_process(want)
	_t = 0.0
	if want:
		scale = Vector2.ONE * 0.4
		if _tex == null and ResourceLoader.exists(ICON):
			_tex = load(ICON)
			queue_redraw()


func _process(dt: float) -> void:
	_t += dt
	var k := clampf(_t / POP, 0.0, 1.0)
	# 先冲过头一点再收回来
	var u := k - 1.0
	scale = Vector2.ONE * (0.4 + 0.6 * (1.0 + u * u * (2.7 * u + 1.7)))
	_halo.modulate.a = 0.62 + 0.38 * sin(_t * 4.2)


func _draw_halo() -> void:
	var pen: HudPen.Pen = HudPen.Pen.new()
	var c := BOX * 0.5
	pen.radial(c, RAD * 0.94, RAD * 1.42, Color(VK.ACCENT, 0.8), Color(VK.ACCENT, 0.0))
	pen.draw_arc(c, RAD + 7.0, 0.0, TAU, 0, Color(VK.LIME, 0.9), 2.4)
	pen.flush(_halo)


func _draw() -> void:
	var pen: HudPen.Pen = HudPen.Pen.new()
	var c := BOX * 0.5
	pen.radial(c, 0.0, RAD, Color(0.086, 0.18, 0.5, 0.92), Color(VK.ACCENT, 0.92))
	pen.draw_arc(c, RAD, 0.0, TAU, 0, VK.LIME, 4.4)
	pen.draw_arc(c, RAD, 0.0, TAU, 0, VK.WHITE, 2.2)
	if _tex != null:
		pen.icon(_tex, c - Vector2(0.0, 3.0), RAD * 1.24)
	else:
		Cap.flat(pen, "觉", c.x, c.y - 2.0, 30, Cap.TXT, 1)
	# 键帽压在圆片下沿
	var kr := Rect2(c + Vector2(-17.0, RAD - 13.0), Vector2(34.0, 25.0))
	pen.fill(VK.rr(kr.grow(2.0), 14.5), Color(Cap.EDGE, 0.9))
	pen.fill(VK.rr(kr, 12.5), Cap.BTN)
	pen.flush(self)
	Cap.flat(pen, "V", kr.get_center().x, kr.get_center().y, 19, Cap.INK, 1)
	pen.flush(self)
