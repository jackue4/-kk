extends Control
## UI-01 公用套件：横着一直滚的大字。一行字只画一次，铺满再多一个周期，之后只挪画布变换，到头接回去，所以滚着也不重画。
## 停掉（run = false）就一点不花。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const HK := K.HK
const VK := K.VK
const Cap := K.Cap

var run := true
var speed := 60.0                # 每秒往左几像素，负的往右
var rush := 0.0                  # 临时加速，自己慢慢落回 0
var mark := ""                   # 每遍字后头跟一枚底纹（print.webp 里的名字），setup 之前给
var core := Color(1, 1, 1, 0.004)      # 描边那种字肚子里填什么：大字是距离场，没有空心的，给底色看着就是空的。setup 之前给
var _row: K.Cell
var _wide := Vector2.ZERO        # 上次照多大摆的
var _text := ""
var _fs := 120
var _col := Color.WHITE
var _hollow := false
var _period := 1.0
var _gap := 0.0                  # 那枚底纹占多宽
var _x := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


## text 会一遍遍接着写。hollow = 只描一圈边。每行大小按 size.y 居中
func setup(text: String, fs: int, col: Color, v: float, hollow := false) -> void:
	speed = v
	if _row == null:
		_row = K.Cell.new()
		_row.paint = _paint
		add_child(_row)
	var gap := fs * 1.05 if mark != "" else 0.0
	if text == _text and fs == _fs and col == _col and hollow == _hollow and _wide == size and gap == _gap:
		return
	_gap = gap
	_text = text
	_fs = fs
	_col = col
	_hollow = hollow
	_measure()
	_wide = size
	# 引擎拿 Control 的大小判断要不要画：只给一屏宽的话，字往左挪过一屏整行就不见了
	_row.size = Vector2(size.x + _period, size.y)
	_x = fposmod(_x, _period)
	_row.slip = Vector2(-_x, 0.0)
	_row.queue_redraw()


## 这行用哪套字、一个周期多宽。量和画得是同一套：拿位图斜体量，几百号的字形会整页整页留在内存里
func _measure() -> Font:
	var f := VK.big(Cap.slant(), _text)
	_period = maxf(VK.text_w(f, _text, _fs), 40.0) + _gap
	return f


func _paint(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	if _text == "":
		return
	var x := 0.0
	var sl := _measure()             # 内容包后到，字会换一套，宽跟着重量
	while x < sz.x:
		if _hollow:
			pen.text(sl, _text, x, sz.y * 0.5, _fs, core, 0, maxi(roundi(_fs * 0.03), 2), _col)
		else:
			pen.text(sl, _text, x, sz.y * 0.5, _fs, _col)
		if _gap > 0.0:
			var q := Rect2(x + _period - _gap * 0.98, sz.y * 0.5 - _fs * 0.42, _fs * 0.84, _fs * 0.84)
			K.stamp(pen, mark, q, q, _col)
		x += _period


## 冲一下：点了、到手了
func kick(v := 900.0) -> void:
	rush = v if speed >= 0.0 else -v


func _process(dt: float) -> void:
	if not run or _row == null or not is_visible_in_tree():
		return
	dt = minf(dt, 0.05)
	_x = fposmod(_x + (speed + rush) * dt, _period)
	rush = lerpf(rush, 0.0, 1.0 - exp(-dt * 4.5))
	_row.slip = Vector2(-_x, 0.0)
