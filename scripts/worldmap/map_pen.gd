extends RefCounted
## 画标记的笔：所有图案都从一张图集取，攒成一份三角形，一次绘制画完。先放的在下面。
## 故意不写 class_name：const MapPen := preload("res://scripts/worldmap/map_pen.gd")

const MapTypes := preload("res://scripts/worldmap/map_types.gd")
const EDGE := Color(0.03, 0.04, 0.07)

static var _uv := {}
static var _quads := PackedInt32Array()      # 四边形的下标都一个样，攒一份共用

var spans := PackedInt32Array()              # 一组从第几个顶点开始（group 记的）
var _pts := PackedVector2Array()
var _uvs := PackedVector2Array()
var _cols := PackedColorArray()


static func _cell(icon: String) -> Rect2:
	if not _uv.has(icon):
		_uv[icon] = MapTypes.uv(icon)
	return _uv[icon]


## 一格图案，d = 图案本身的直径（格子四边有留白，这里补回来）。
## 一个个 append：用数组字面量 append_array 要先装箱再拆，慢好几倍
func icon(name: String, c: Vector2, d: float, col: Color) -> void:
	var u := _cell(name)
	var a := u.position
	var b := u.end
	var h := d * 0.5 * 64.0 / 54.0
	_pts.append(Vector2(c.x - h, c.y - h))
	_pts.append(Vector2(c.x + h, c.y - h))
	_pts.append(Vector2(c.x + h, c.y + h))
	_pts.append(Vector2(c.x - h, c.y + h))
	_uvs.append(a)
	_uvs.append(Vector2(b.x, a.y))
	_uvs.append(b)
	_uvs.append(Vector2(a.x, b.y))
	_cols.append(col)
	_cols.append(col)
	_cols.append(col)
	_cols.append(col)


## 从这里起是下一组。各组先画在原点，之后用 flush_at 一起挪到位：镜头转动时只挪，不重画图案
func group() -> void:
	spans.append(_pts.size())


## 一个标记：深色外沿 + 底形 + 白图案。k = 整体放大多少
func mark(m: RefCounted, c: Vector2, k := 1.0, t := 0.0) -> void:
	var d := float(m.size) * k
	var a := float(m.alpha) * (0.55 if m.dim else 1.0)
	var col := Color(m.col as Color, a)
	if m.pulse:
		var ph := fmod(t * 1.3, 1.0)
		icon("ring", c, d + 20.0 * ph * k, Color(col, a * (1.0 - ph)))
	var rim := 2.0 if d < 12.0 else 3.0
	if str(m.shape) == "pin":      # 图钉的尖对着那一点
		var up := c - Vector2(0.0, d * 0.5)
		icon("pin", up, d + rim * 2.0, Color(EDGE, 0.9 * a))
		icon("pin", up, d, col)
		icon(str(m.icon), up - Vector2(0.0, d * 0.12), d * 0.42, Color(1, 1, 1, a))
		return
	icon(str(m.shape), c, d + rim * 2.0, Color(EDGE, 0.88 * a))
	icon(str(m.shape), c, d, col)
	if str(m.icon) != "":
		icon(str(m.icon), c, d * 0.64, Color(1, 1, 1, a))


func flush(ci: CanvasItem) -> void:
	_emit(ci, _pts)
	_pts = PackedVector2Array()
	_uvs = PackedVector2Array()
	_cols = PackedColorArray()
	spans = PackedInt32Array()


## 第 i 组挪到 at[i] 画出来；自己留着，下次还能用
func flush_at(ci: CanvasItem, at: PackedVector2Array) -> void:
	var p := _pts.duplicate()
	var n := spans.size()
	for i in n:
		var c := at[i]
		for k in range(spans[i], spans[i + 1] if i + 1 < n else p.size()):
			p[k] += c
	_emit(ci, p)


func _emit(ci: CanvasItem, p: PackedVector2Array) -> void:
	if p.is_empty():
		return
	var n := p.size() / 4 * 6
	while _quads.size() < n:
		var v := _quads.size() / 6 * 4
		_quads.append_array(PackedInt32Array([v, v + 1, v + 2, v, v + 2, v + 3]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _quads.slice(0, n), p, _cols, _uvs,
			PackedInt32Array(), PackedFloat32Array(), MapTypes.ATLAS.get_rid())
