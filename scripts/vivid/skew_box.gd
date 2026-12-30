extends StyleBox
## 圆角样式盒（文件名是旧的：12-22 以前是斜切 / 切角）。vk.gd 的 sbox() 配好再发出去（Panel / Button 都能用）。
## 老参数都还收，画法换了：skew > 0 = 胶囊（高的时候是圆角卡）；cut / cut_bl = 圆角卡，数越大越圆；两样都 0 = 小圆角。
## shadow 不再是错位的硬投影，是外面一圈半透深边；stripe = 左侧一根小圆柱（高的面板不画）；stripe2 / top 不画了，字段只为老调用保留。
## 故意不写 class_name：用 preload 引用。

const EDGE := Color(0.05, 0.05, 0.06)
const RING := 3.5              # 深边的宽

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


func rad_of(h: float) -> float:
	if skew > 0.0:
		return h * 0.5 if h <= 78.0 else 20.0
	var c := maxf(cut, cut_bl)
	return clampf(c, 12.0, 28.0) if c > 0.0 else 12.0


static func _rr(r: Rect2, rad: float) -> PackedVector2Array:
	r = r.abs()
	var q := clampf(rad, 0.0, minf(r.size.x, r.size.y) * 0.5)
	if q < 0.5:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var p := PackedVector2Array()
	var n := clampi(int(sqrt(q) * 1.6), 3, 12)
	for i in 4:
		var c := Vector2(r.position.x + q if i == 0 or i == 3 else r.end.x - q, r.position.y + q if i < 2 else r.end.y - q)
		for j in n + 1:
			var v := c + Vector2.from_angle(PI + PI * 0.5 * (float(i) + float(j) / float(n))) * q
			if p.is_empty() or (p[p.size() - 1].distance_squared_to(v) > 0.01 and p[0].distance_squared_to(v) > 0.01):
				p.append(v)
	return p


func shape(r: Rect2) -> PackedVector2Array:
	r = r.grow(grow)
	return _rr(r, rad_of(r.size.y))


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
	var r := rect.grow(grow)
	if r.size.x < 1.0 or r.size.y < 1.0:
		return
	var rad := rad_of(r.size.y)
	var pts := _rr(r, rad)
	if shadow.a > 0.0:
		_poly(ci, _rr(r.grow(RING), rad + RING), Color(EDGE, 0.12 + 0.2 * shadow.a))
	if fill_b.a > 0.0:
		var cols := PackedColorArray()
		for p in pts:
			cols.append(fill.lerp(fill_b, clampf((p.y - r.position.y) / maxf(r.size.y, 0.001), 0.0, 1.0)))
		RenderingServer.canvas_item_add_polygon(ci, pts, cols)
	else:
		_poly(ci, pts, fill)
	if stripe.a > 0.0 and r.size.y <= 120.0 and r.size.y >= 18.0:
		var w := clampf(stripe_w, 4.0, 5.0)
		var h := r.size.y * 0.42
		var x := r.position.x + maxf(7.0, minf(rad, r.size.y * 0.5) * 0.36)
		_poly(ci, _rr(Rect2(Vector2(x, r.get_center().y - h * 0.5), Vector2(w, h)), w * 0.5), stripe)
	if line.a > 0.0 and line_w > 0.0:
		var lp := pts.duplicate()
		lp.append(pts[0])
		RenderingServer.canvas_item_add_polyline(ci, lp, PackedColorArray([line]), line_w, true)
