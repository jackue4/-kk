extends Control
## 「晴空漫画」的页签：一排斜体粗字，选中那个变粉、下面一条粉色粗线滑过去（参考图右上角「属性 | 关系 | 故事」）。
## 两种样子：style "line"（字 + 底下滑动的粉线，字之间一道竖线）/ "chip"（一排斜切小块，选中 = 墨底白字 + 黄绿角）。
## 用法：var t := VKTabs.new(); t.items = ["全部", "法宝", "丹药"]; t.changed.connect(...); add_child(t)；t.select(i, false) 不发信号。
## 故意不写 class_name。

signal changed(i: int)

const VK := preload("res://scripts/vivid/vk.gd")

var items: Array = []
var current := 0
var style := "line"
var fs := 30
var gap := 46.0
var item_h := 58.0
var dots: Array = []                 # 每项要不要红点
var _x := 0.0                        # 粉线现在的位置（动画）
var _w := 0.0
var _rects: Array[Rect2] = []
var _press := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("touch_ui")
	_relayout()
	if current < _rects.size():
		_x = _rects[current].position.x
		_w = _rects[current].size.x


func _relayout() -> void:
	_rects.clear()
	var f := VK.title()
	var x := 0.0
	for i in items.size():
		var w := VK.text_w(f, str(items[i]), fs) + (34.0 if style == "chip" else 8.0)
		if style == "chip":
			w = maxf(w + item_h * VK.SKEW, 110.0)
		_rects.append(Rect2(Vector2(x, 0.0), Vector2(w, item_h)))
		x += w + (gap if style == "line" else 10.0)
	custom_minimum_size = Vector2(maxf(x - (gap if style == "line" else 10.0), 0.0), item_h + (10.0 if style == "line" else 0.0))
	size = custom_minimum_size


func set_items(arr: Array, sel := 0) -> void:
	items = arr
	current = clampi(sel, 0, maxi(arr.size() - 1, 0))
	_relayout()
	if current < _rects.size():
		_x = _rects[current].position.x
		_w = _rects[current].size.x
	queue_redraw()


func select(i: int, emit := true) -> void:
	i = clampi(i, 0, items.size() - 1)
	if i == current and not emit:
		return
	current = i
	set_process(true)
	queue_redraw()
	if emit:
		changed.emit(i)


func _process(dt: float) -> void:
	if current >= _rects.size():
		return
	var tr := _rects[current]
	var a := 1.0 - exp(-dt * 16.0)
	_x = lerpf(_x, tr.position.x, a)
	_w = lerpf(_w, tr.size.x, a)
	queue_redraw()
	if absf(_x - tr.position.x) < 0.3 and absf(_w - tr.size.x) < 0.3:
		_x = tr.position.x
		_w = tr.size.x
		set_process(false)


func _gui_input(e: InputEvent) -> void:
	var press := false
	var pos := Vector2.ZERO
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		press = (e as InputEventMouseButton).pressed
		pos = (e as InputEventMouseButton).position
		if not press:
			for i in _rects.size():
				if _rects[i].grow(6.0).has_point(pos) and i == _press:
					select(i)
			_press = -1
			accept_event()
			return
	elif e is InputEventScreenTouch:
		press = (e as InputEventScreenTouch).pressed
		pos = (e as InputEventScreenTouch).position
		if not press:
			return
	if press:
		for i in _rects.size():
			if _rects[i].grow(6.0).has_point(pos):
				_press = i
				if e is InputEventScreenTouch:
					select(i)
		accept_event()


func _draw() -> void:
	var f := VK.title()
	for i in _rects.size():
		var r := _rects[i]
		var on := i == current
		if style == "chip":
			var pts := VK.para(r)
			if on:
				VK.fill(self, VK.shift(pts, Vector2(4, 4)), Color(VK.BLUE, 0.9))
				VK.fill(self, pts, VK.INK)
				var br := r.end - Vector2(r.size.y * VK.SKEW, 0.0)
				VK.fill(self, PackedVector2Array([br, br - Vector2(16, 0), br + Vector2(VK.SKEW * 16.0, -16.0)]), VK.LIME)
			else:
				VK.fill(self, pts, Color(1, 1, 1, 0.92))
				VK.outline(self, pts, Color(VK.INK, 0.16), 1.5)
			VK.text(self, f, str(items[i]), r.get_center().x, r.get_center().y, fs, VK.WHITE if on else VK.SOFT, 1)
		else:
			VK.text(self, f, str(items[i]), r.get_center().x, r.get_center().y, fs, VK.PINK if on else Color(VK.INK, 0.4), 1)
			if i < _rects.size() - 1:
				var lx := r.end.x + gap * 0.5
				draw_line(Vector2(lx + 6.0, r.position.y + 12.0), Vector2(lx - 6.0, r.end.y - 10.0), Color(VK.INK, 0.25), 2.0, true)
		if i < dots.size() and bool(dots[i]):
			draw_circle(Vector2(r.end.x - 2.0, r.position.y + 8.0), 7.0, VK.RED, true, -1.0, true)
	if style == "line" and not _rects.is_empty():
		var y := item_h + 2.0
		VK.fill(self, VK.para(Rect2(Vector2(_x - 6.0, y), Vector2(_w + 12.0, 7.0)), 0.6), VK.PINK)
