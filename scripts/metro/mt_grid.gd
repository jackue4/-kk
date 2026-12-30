extends Control
## UI-01 公用套件：一片上下滚的格子。只建看得见的几行来回用，滚动只挪位置，换到新的一行才重画那几格。
## 怎么画由外面给：paint(pen, 尺寸, cell)，cell.e 是条目、cell.i 是第几个，cell.at 是 "" / "sel"。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const HK := K.HK
const VK := K.VK
const Cell := K.Cell
const M := K.M

const PAD := 10.0                # 上下左右留给选中框的边

var sel := -1:
	set(v):
		if v == sel:
			return
		var was := sel
		sel = v
		touch(was)
		touch(v)

var list: Array = []
var cols := 5
var cell := Vector2(140, 140)
var gap := Vector2(14, 14)
var id := "g"                    # 点中了报 "g:3"
var paint: Callable
var _in: Control                 # 滚的是它
var _pool: Array[Cell] = []
var _bar: Cell
var _y := 0.0
var _v := 0.0
var _held := false
var _top := -1                   # 现在从第几行开始摆
var _bar_a := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_in = Control.new()
	_in.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_in)
	_bar = Cell.new()
	_bar.paint = _paint_bar
	_bar.visible = false
	add_child(_bar)


func setup(n: int, c: Vector2, g: Vector2, f: Callable, name_ := "g") -> void:
	cols = maxi(n, 1)
	cell = c
	gap = g
	paint = f
	id = name_


## 换一批。stay = 滚到哪儿不动（卖了一件、数量变了）
func fill(items: Array, stay := false) -> void:
	list = items
	var rows := ceili(size.y / (cell.y + gap.y)) + 1
	while _pool.size() < mini(rows * cols, maxi(items.size(), 1)):
		var c := Cell.new()
		c.size = cell
		c.pivot_offset = cell * 0.5
		c.paint = paint
		_in.add_child(c)
		_pool.append(c)
	if not stay:
		_y = 0.0
	_v = 0.0
	_y = clampf(_y, 0.0, _max())
	_top = -1
	if sel >= items.size():
		sel = -1
	_place()
	redraw()
	_bar.position = Vector2(size.x - 7.0, 0.0)
	_bar.size = Vector2(5.0, size.y)
	_bar.queue_redraw()


func _max() -> float:
	var rows := ceili(list.size() / float(cols))
	return maxf(PAD * 2.0 + float(rows) * (cell.y + gap.y) - gap.y - size.y, 0.0)


func can_scroll() -> bool:
	return _max() > 0.5


func scroll_y() -> float:
	return _y


func scroll_to(y: float) -> void:
	_y = clampf(y, 0.0, _max())
	_place()


func rect_of(i: int) -> Rect2:
	return Rect2(Vector2(PAD, PAD - _y) + Vector2(i % cols, floori(i / float(cols))) * (cell + gap), cell)


## 看不见就滚过去
func show_index(i: int) -> void:
	if i < 0 or i >= list.size():
		return
	var r := rect_of(i)
	if r.position.y < PAD:
		scroll_to(_y + r.position.y - PAD)
	elif r.end.y > size.y - PAD:
		scroll_to(_y + r.end.y - size.y + PAD)


func _place() -> void:
	_in.position.y = -_y
	var top := maxi(floori((_y - PAD) / (cell.y + gap.y)), 0)
	if top == _top:
		return
	_top = top
	for c in _pool:
		c.visible = false
	for i in range(top * cols, mini(top * cols + _pool.size(), list.size())):
		var c := _pool[i % _pool.size()]
		c.visible = true
		c.position = Vector2(PAD, PAD) + Vector2(i % cols, floori(i / float(cols))) * (cell + gap)
		c.home = c.position
		if c.i != i or not is_same(c.e, list[i]):
			c.i = i
			c.e = list[i]
			c.queue_redraw()


func redraw() -> void:
	for c in _pool:
		if c.visible:
			if c.i >= 0 and c.i < list.size():
				c.e = list[c.i]
			c.queue_redraw()


func cell_at(i: int) -> Cell:
	for c in _pool:
		if c.visible and c.i == i:
			return c
	return null


func touch(i: int) -> void:
	var c := cell_at(i)
	if c != null:
		c.queue_redraw()


func hit(p: Vector2) -> Array:
	for c in _pool:
		if c.visible:
			var r := rect_of(c.i)
			if r.grow(minf(gap.x, gap.y) * 0.5).has_point(p):
				return ["%s:%d" % [id, c.i], r.get_center()]
	return ["", Vector2.ZERO]


## 一排排翻上来：每格晚一点点
func cascade(wait := 0.0) -> void:
	for c in _pool:
		if not c.visible:
			continue
		var r := floori((c.i - _top * cols) / float(cols))
		var t := minf(wait + 0.028 * float(c.i % cols) + 0.05 * float(r), 0.5)
		M.from(c, Vector2(0.0, 90.0), 0.26, t)
		M.pop(c, Vector2(0.9, 0.55), 0.26, t)
		M.show(c, 0.08, t)


func pull(dy: float) -> bool:
	if not can_scroll():
		return false
	_held = true
	var over := _y < 0.0 or _y > _max()
	_y -= dy * (0.35 if over else 1.0)
	_v = 0.0
	_place()
	_bar_a = 1.0
	return true


func let_go(v: float) -> void:
	if _held:
		_held = false
		_v = -v


func wheel(d: float) -> void:
	if can_scroll():
		_v += d * 1500.0
		_bar_a = 1.0


func tick(dt: float) -> bool:
	if _held:
		return true
	var moving := absf(_v) > 4.0 or _y < -0.4 or _y > _max() + 0.4
	if moving:
		_y += _v * dt
		_v *= exp(-dt * 5.5)
		var to := clampf(_y, 0.0, _max())
		if to != _y:
			_v = 0.0
			_y = lerpf(_y, to, 1.0 - exp(-dt * 16.0))
			if absf(_y - to) < 0.5:
				_y = to
		_place()
	if _bar_a > 0.0:
		_bar_a = maxf(_bar_a - dt * (0.0 if moving else 1.6), 0.0)
		_bar.visible = _bar_a > 0.0
		_bar.modulate.a = minf(_bar_a * 2.0, 1.0)
		_bar.slip = Vector2(0.0, clampf(_y / maxf(_max(), 1.0), 0.0, 1.0) * (size.y - _bar_h()))
		return true
	return moving


func _bar_h() -> float:
	return maxf(size.y * size.y / (size.y + _max()), 60.0)


func _paint_bar(pen: HK.Pen, _sz: Vector2, _c: Cell) -> void:
	pen.poly(K.Cap.rr(Rect2(0.0, 6.0, 5.0, _bar_h() - 12.0), 3.0), K.INK_SUB)
