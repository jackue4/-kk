extends StyleBox
## 「晴空漫画」的样式盒：斜切 / 切角的色块，带硬投影、左侧色条、描边。vk.gd 的 sbox() 配好再发出去（Panel / Button 都能用）。
## 形状：skew > 0 = 平行四边形（往右倾）；cut / cut_bl = 右上 / 左下切角；两样都 0 = 直角矩形。
## 故意不写 class_name：用 preload 引用。

const K := 0.21

# 2026-12-08：下面的属性都要 @export —— Resource.duplicate() 只复制「存档」属性，不导出的脚本变量复制后会回到默认值
# （vk.sbox 有缓存，改之前要 duplicate；不导出的话 fill 会变回白色、墨底白字的提示条就成了白板）

@export var fill := Color.WHITE
@export var fill_b := Color(0, 0, 0, 0)       # 非透明 = 竖直渐变的下端
@export var line := Color(0, 0, 0, 0)
@export var line_w := 2.0
@export var skew := 0.0
@export var skew_left := true                 # 左边斜（false = 左边直、只有右边斜）
@export var skew_right := true
@export var cut := 0.0
@export var cut_bl := 0.0
@export var shadow := Color(0, 0, 0, 0)       # 硬投影（不糊）
@export var shadow_off := Vector2(5, 6)
@export var stripe := Color(0, 0, 0, 0)       # 左侧色条
@export var stripe_w := 7.0
@export var stripe2 := Color(0, 0, 0, 0)      # 色条右边再一道细的
@export var top := Color(0, 0, 0, 0)          # 顶边一道粗线
@export var top_w := 4.0
@export var grow := 0.0


func shape(r: Rect2) -> PackedVector2Array:
	r = r.grow(grow)
	if skew > 0.0:
		var d := r.size.y * skew
		var tl := r.position + Vector2(d if skew_left else 0.0, 0.0)
		var tr := Vector2(r.end.x, r.position.y)
		var br := Vector2(r.end.x - (d if skew_right else 0.0), r.end.y)
		var bl := Vector2(r.position.x, r.end.y)
		return PackedVector2Array([tl, tr, br, bl])
	var p := PackedVector2Array()
	p.append(r.position)
	if cut > 0.0:
		p.append(Vector2(r.end.x - cut, r.position.y))
		p.append(Vector2(r.end.x, r.position.y + cut))
	else:
		p.append(Vector2(r.end.x, r.position.y))
	p.append(r.end)
	if cut_bl > 0.0:
		p.append(Vector2(r.position.x + cut_bl, r.end.y))
		p.append(Vector2(r.position.x, r.end.y - cut_bl))
	else:
		p.append(Vector2(r.position.x, r.end.y))
	return p


func _poly(ci: RID, pts: PackedVector2Array, col: Color) -> void:
	if pts.size() < 3 or col.a <= 0.0:
		return
	var cols := PackedColorArray()
	cols.resize(pts.size())
	cols.fill(col)
	RenderingServer.canvas_item_add_polygon(ci, pts, cols)
	var lp := pts.duplicate()
	lp.append(pts[0])
	RenderingServer.canvas_item_add_polyline(ci, lp, PackedColorArray([col]), 1.0, true)


func _draw(ci: RID, rect: Rect2) -> void:
	var pts := shape(rect)
	if shadow.a > 0.0:
		var sp := PackedVector2Array()
		for p in pts:
			sp.append(p + shadow_off)
		_poly(ci, sp, shadow)
	if fill_b.a > 0.0:
		var y0 := rect.position.y
		var y1 := rect.end.y
		var cols := PackedColorArray()
		for p in pts:
			cols.append(fill.lerp(fill_b, (p.y - y0) / maxf(y1 - y0, 0.001)))
		if pts.size() == 4:
			RenderingServer.canvas_item_add_polygon(ci, pts, cols)
		else:
			var tri := Geometry2D.triangulate_polygon(pts)
			RenderingServer.canvas_item_add_triangle_array(ci, tri, pts, cols)
	else:
		_poly(ci, pts, fill)
	var r := rect.grow(grow)
	if stripe.a > 0.0:
		_poly(ci, _left_band(r, 0.0, stripe_w), stripe)
		if stripe2.a > 0.0:
			_poly(ci, _left_band(r, stripe_w + 3.0, 3.0), stripe2)
	if top.a > 0.0:
		var d := r.size.y * skew if skew_left else 0.0
		var tp := PackedVector2Array([r.position + Vector2(d, 0.0), Vector2(r.end.x - (cut if skew <= 0.0 else 0.0), r.position.y),
				Vector2(r.end.x - (cut if skew <= 0.0 else 0.0) - top_w * skew, r.position.y + top_w), r.position + Vector2(d - top_w * skew, top_w)])
		_poly(ci, tp, top)
	if line.a > 0.0 and line_w > 0.0:
		var lp := pts.duplicate()
		lp.append(pts[0])
		RenderingServer.canvas_item_add_polyline(ci, lp, PackedColorArray([line]), line_w, true)


## 贴着左边（斜边）的一条带子：从左缘往里 off 开始、宽 w
func _left_band(r: Rect2, off: float, w: float) -> PackedVector2Array:
	var d := r.size.y * skew if (skew > 0.0 and skew_left) else 0.0
	var top_y := r.position.y
	var bot_y := r.end.y - (cut_bl if skew <= 0.0 else 0.0)
	return PackedVector2Array([Vector2(r.position.x + d + off, top_y), Vector2(r.position.x + d + off + w, top_y),
			Vector2(r.position.x + off + w + (d * (r.end.y - bot_y) / maxf(r.size.y, 1.0)), bot_y), Vector2(r.position.x + off, bot_y)])
