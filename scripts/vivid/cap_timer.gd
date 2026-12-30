extends Control
## 全游戏统一的倒计时（2026-12-22 用户给的参考图：「改成这种倒计时」）：黑胶囊里一行圆润白粗字 00'33"18，百分秒小一号。
## 最后 warn 秒：字变红，每过一秒弹一下。别处要显示「还剩多少」一律用它，不要再各画各的。
## 用法：var t := CapTimer.new(); add_child(t); t.fit(38.0); 每帧 t.set_left(剩余秒数)。
##   fit(h, bare)：h = 胶囊高；bare = 只要字、不要胶囊（已经摆在别的黑牌子上时）。size 由它算好，位置自己摆。
## 只显示，不计时：剩余秒数由玩法 / 服务端给。
## 性能：胶囊只在尺寸变了才重画；数字画在子节点上，最快 30 次 / 秒，时间没走就不画；弹那一下只改缩放。
## 故意不写 class_name：const CapTimer := preload("res://scripts/vivid/cap_timer.gd")

const Cap := preload("res://scripts/vivid/cap.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")

const CS_K := 0.64            # 百分秒的字号是主字号的几成
const REDRAW_MS := 33

var warn := 10.0              # 剩多少秒开始变红；0 = 不变
var draws := 0                # 自检读：数字重画了几次

var _num: Control
var _bare := false
var _fs := 26
var _cs := -1                 # 现在显示的百分秒数
var _hot := false
var _last := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_num = Control.new()
	_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_num.draw.connect(_draw_num)
	add_child(_num)


func fit(h: float, bare := false) -> void:
	var fs := maxi(roundi(h * (1.0 if bare else 0.78)), 14)
	var sz := Vector2(ceilf(_text_w(fs) + (0.0 if bare else h * 1.05)), roundf(h))
	if fs == _fs and bare == _bare and sz == size:
		return
	_fs = fs
	_bare = bare
	size = sz
	_num.size = sz
	_num.pivot_offset = sz * 0.5
	queue_redraw()
	_num.queue_redraw()


func set_left(sec: float) -> void:
	var cs := maxi(int(sec * 100.0), 0)
	var hot := warn > 0.0 and sec <= warn
	var beat := fposmod(sec, 1.0) if hot and sec > 0.0 else 0.0
	_num.scale = Vector2.ONE * (1.0 + 0.16 * pow(beat, 5.0))
	if cs == _cs and hot == _hot:
		return
	var now := Time.get_ticks_msec()
	# 秒跳了、到 0 了、变色了立刻画；只是百分秒在走就等 33 毫秒
	if hot == _hot and cs > 0 and floori(cs / 100.0) == floori(_cs / 100.0) and now - _last < REDRAW_MS:
		return
	_last = now
	var longer := (cs >= 600000) != (_cs >= 600000)
	_cs = cs
	_hot = hot
	if longer:      # 满 100 分钟多一位：胶囊跟着变宽
		fit(size.y, _bare)
	_num.queue_redraw()


## [主字串, 百分秒]
func _parts() -> PackedStringArray:
	var s := floori(maxi(_cs, 0) / 100.0)
	return PackedStringArray(["%02d'%02d\"" % [floori(s / 60.0), s % 60], "%02d" % (maxi(_cs, 0) % 100)])


## 每个数字占一样宽，走起来不左右抖
static func _digit_w(f: Font, fs: int) -> float:
	return f.get_char_size(56, fs).x      # 「8」


static func _char_w(f: Font, ch: int, fs: int) -> float:
	return _digit_w(f, fs) if ch >= 48 and ch <= 57 else f.get_char_size(ch, fs).x


func _text_w(fs: int) -> float:
	var f := Cap.font()
	var p := _parts()
	var w := 0.0
	for i in p[0].length():
		w += _char_w(f, p[0].unicode_at(i), fs)
	return w + _digit_w(f, roundi(float(fs) * CS_K)) * 2.0


func _draw() -> void:
	if _bare:
		return
	var pen := HudPen.Pen.new()
	Cap.pill(pen, Rect2(Vector2.ZERO, size))
	pen.flush(self)


func _draw_num() -> void:
	draws += 1
	var f := Cap.font()
	if _fs >= VK.BIG_FS:
		f = VK.msdf(f)
	var col := Cap.HOT if _hot else Cap.TXT
	var p := _parts()
	var small := roundi(float(_fs) * CS_K)
	# 数字没有下伸：按数字的高度居中（约 0.73 字号），不按整行行高
	var y := size.y * 0.5 + float(_fs) * 0.365
	var ci := _num.get_canvas_item()
	for fill_pass in 2:      # 先全部描边、再全部填字，相邻的描边不会盖住字
		var x := (size.x - _text_w(_fs)) * 0.5
		for k in 2:
			var fs := _fs if k == 0 else small
			for i in p[k].length():
				var ch := p[k].unicode_at(i)
				var w := _char_w(f, ch, fs)
				var at := Vector2(x + (w - f.get_char_size(ch, fs).x) * 0.5, y)
				if fill_pass == 0:
					f.draw_char_outline(ci, at, ch, fs, Cap.ow(_fs), Cap.EDGE)
				else:
					f.draw_char(ci, at, ch, fs, col)
				x += w
