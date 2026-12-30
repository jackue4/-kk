extends Node2D
## 底图的画布。本地坐标就是世界坐标（米），看哪里、放多大、转多少，全靠改这个节点的变换：
## 切片只在建的时候画一次，拖动和转镜头都不重画，也不往显卡传东西。小地图、世界地图各挂一个，贴图共用。
## 外面要套一个 clip_contents 的 Control：出界的部分由引擎裁掉，不跑着色器。
## 故意不写 class_name：const MapView := preload("res://scripts/worldmap/map_view.gd")

const SHADER := preload("res://shaders/world_map.gdshader")
const RING_IN := 26.0        # 分圈线朝里那侧的底色有多宽（米）
const RING_OUT := 9.0
const FAR := 60000.0         # 铺底多大（米），怎么拖都露不出边

var mat := ShaderMaterial.new()


## rings：[[世界折线, 里面有多险 0~1], …]，见 rk_geo.map_rings
func build(sheet: RefCounted, explore: RefCounted, rings: Array = []) -> void:
	mat.shader = SHADER
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.set_shader_parameter("mask", explore.get("tex"))
	mat.set_shader_parameter("field", explore.call("field"))
	var r: Rect2 = sheet.get("rect")
	mat.set_shader_parameter("bounds", Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
	mat.set_shader_parameter("fog", 1.0 if bool(explore.get("on")) or not bool(sheet.get("ready")) else 0.0)
	var base := _layer()
	base.draw.connect(func() -> void: base.draw_rect(Rect2(-FAR, -FAR, FAR * 2.0, FAR * 2.0), Color(0.5, 0.0, 0.0)))
	for t: Dictionary in sheet.get("tiles"):
		var n := _layer()
		n.draw.connect(func() -> void: n.draw_texture_rect_region(t["tex"], t["rect"], t["src"], Color(1.0, 0.0, 0.0)))
	var lines: Array[PackedVector2Array] = sheet.get("lines")
	if not lines.is_empty():
		var rail := _layer()
		rail.draw.connect(func() -> void:
			var band := Band.new()
			for p: PackedVector2Array in lines:
				band.add(p, 5.0, 5.0, Color(0.0, 0.0, 0.0))
			band.flush(rail))
	if not rings.is_empty():
		var g := _layer()
		g.draw.connect(func() -> void:
			var band := Band.new()
			for q: Array in rings:
				band.add(q[0], RING_IN, RING_OUT, Color(0.25, float(q[1]), 0.0))
			band.flush(g))


## 圆角裁切：画布坐标的矩形
func clip_to(r: Rect2, corner: float) -> void:
	var h := r.size * 0.5
	mat.set_shader_parameter("clip", Vector4(r.position.x + h.x, r.position.y + h.y, h.x, h.y))
	mat.set_shader_parameter("corner", corner)


## 让世界点 at 落在 px（父节点坐标），一米 zoom 像素，转 turn 弧度
func look(at: Vector2, px: Vector2, zoom: float, turn := 0.0) -> void:
	transform = Transform2D(turn, Vector2(zoom, zoom), 0.0, px) * Transform2D(0.0, -at)


func _layer() -> Node2D:
	var n := Node2D.new()
	n.material = mat
	add_child(n)
	return n


## 线铺成带子，一层攒成一份一次画完：涩谷有五十几段轨道，一段画一次，小地图每帧就多五十几次绘制
class Band extends RefCounted:
	var _pts := PackedVector2Array()
	var _uvs := PackedVector2Array()
	var _cols := PackedColorArray()
	var _idx := PackedInt32Array()

	## 一侧宽 inner 米、另一侧宽 outer 米。UV.x = 沿线走了几米，UV.y = 离线几米（inner 那侧为负）。
	## 圆圈按角度从小到大给点时，inner 就是朝圆心那侧。看上去多粗、虚线多长都由着色器按缩放定
	func add(p: PackedVector2Array, inner: float, outer: float, col: Color) -> void:
		var run := 0.0
		for i in p.size():
			var a := p[maxi(i - 1, 0)]
			var b := p[mini(i + 1, p.size() - 1)]
			if i > 0:
				run += p[i].distance_to(p[i - 1])
			var n := (b - a).normalized().orthogonal()
			var k := _pts.size()
			_pts.append(p[i] - n * inner)
			_pts.append(p[i] + n * outer)
			_uvs.append(Vector2(run, -inner))
			_uvs.append(Vector2(run, outer))
			_cols.append(col)
			_cols.append(col)
			if i > 0:
				_idx.append_array([k - 2, k - 1, k, k, k - 1, k + 1])

	func flush(ci: Node2D) -> void:
		if not _idx.is_empty():
			RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _idx, _pts, _cols, _uvs)
