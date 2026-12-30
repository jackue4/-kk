extends RefCounted
## 局内操作类控件的画法（规范见 docs/10_界面设计规范.md）：触屏圆钮 / 摇杆准星环 / 冷却扇形 / 量条 / 锁。
## 局内 = 暗底：深色半透圆片 + 白圈 + 白字墨描边；点色：主题蓝 = 主操作 / 按下，亮蓝 = 可用 / 强调。
##
## 为什么画进一支「笔」（Pen）而不是直接 draw_*：兼容渲染器（网页 / 手机）里每个 draw_colored_polygon / draw_arc / 抗锯齿描边
##   都是单独一次绘制调用。触屏层直接画，主城一帧 ~138 次（老的墨韵版 ~35 次）。现在一个画布的全部图形攒成一个三角形数组
##   （逐点颜色），flush 时一次 canvas_item_add_triangle_array 画完（= 1 次绘制调用，按调用顺序叠，半透明照旧）；
##   字按「描边 → 填字」、同描边同字号挨着画在最上面（同一张字形贴图连成一批）。
## 抗锯齿：图形边上补一圈约 1 像素的渐隐（顶点色 alpha → 0），不靠 antialiased 线。
## 省 GDScript 的逐点活：整圈的圆片 / 圆环按（段数, 内外半径）缓存一份以原点为心的顶点模板，用的时候 Transform2D 平移（引擎里一次做完），
##   颜色数组用「整段 fill + 花样倍增」拼，不逐点 push。
## 故意不写 class_name：const HK := preload("res://scripts/vivid/hud_pen.gd")；笔 = HK.Pen.new()，画完 pen.flush(画布)。

const VK := preload("res://scripts/vivid/vk.gd")

const FACE := Color(0.075, 0.085, 0.13)      # 圆片的深色（= VK.GLASS 不带透明）
const INK_EDGE := Color(0.02, 0.025, 0.05, 0.85)


class Pen extends RefCounted:
	const FEATHER := 0.9          # 边上渐隐带宽（像素）
	const INK := Color("161a26")
	static var _tpl := {}         # 整圈模板：Vector4i(种类, 段数, 内半径×4, 外半径×4) → [顶点, 实心的点数]
	var _pts := PackedVector2Array()
	var _cols := PackedColorArray()
	var _txt: Array = []          # [描边粗细（0 = 填字）, font, 基线左端, 字, 字号, 颜色, 描边色]
	var _tex: Array = []          # [贴图, 矩形, 调色]：2026-12-09 美术的按钮图标，画在图形之后、字之前（一张一次绘制调用）

	# ---------- 底层 ----------
	## 渐隐花样 [实, 实, 空, 实, 空, 空] 重复到 count 个（倍增拼接，几次调用就够）
	static func _pat(col: Color, count: int) -> PackedColorArray:
		var clr := Color(col, 0.0)
		var a := PackedColorArray([col, col, clr, col, clr, clr])
		while a.size() < count:
			a.append_array(a)
		a.resize(count)
		return a

	static func _solid(col: Color, count: int) -> PackedColorArray:
		var a := PackedColorArray()
		a.resize(count)
		a.fill(col)
		return a

	## 两条点数相同的边 a、b 之间的一条带（四边形 = 两个三角形）：返回三角形顶点；closed = 首尾相接
	static func _strip(a: PackedVector2Array, b: PackedVector2Array, closed: bool) -> PackedVector2Array:
		var n := a.size()
		var m := n if closed else n - 1
		var out := PackedVector2Array()
		out.resize(maxi(m, 0) * 6)
		var k := 0
		for i in m:
			var j := (i + 1) % n
			out[k] = a[i]
			out[k + 1] = a[j]
			out[k + 2] = b[j]
			out[k + 3] = a[i]
			out[k + 4] = b[j]
			out[k + 5] = b[i]
			k += 6
		return out

	## 多边形各点往外（d > 0）/ 往里（d < 0）推 d 像素（斜接，尖角限长）
	static func _offset(p: PackedVector2Array, d: float) -> PackedVector2Array:
		var n := p.size()
		var s := 0.0
		for i in n:
			s += p[i].cross(p[(i + 1) % n])
		var sg := 1.0 if s > 0.0 else -1.0
		var out := PackedVector2Array()
		out.resize(n)
		for i in n:
			var a := p[(i - 1 + n) % n]
			var b := p[i]
			var c := p[(i + 1) % n]
			var e1 := b - a
			var e2 := c - b
			var n1 := Vector2(e1.y, -e1.x).normalized() * sg
			var n2 := Vector2(e2.y, -e2.x).normalized() * sg
			var nv := n1 + n2
			if nv.length_squared() < 1e-6:
				nv = n1 if n1.length_squared() > 0.0 else n2
			nv = nv.normalized()
			var k := 1.0 / maxf(nv.dot(n1) if n1.length_squared() > 0.0 else 1.0, 0.35)
			out[i] = b + nv * d * k
		return out

	func _put(tri: PackedVector2Array, cols: PackedColorArray) -> void:
		_pts.append_array(tri)
		_cols.append_array(cols)

	## 一块实心 + 外沿渐隐（实心三角形 tri、外沿 rim → 渐隐沿 far）
	func _put_feathered(tri: PackedVector2Array, rim: PackedVector2Array, far: PackedVector2Array, col: Color, closed: bool) -> void:
		_put(tri, _solid(col, tri.size()))
		var f := _strip(rim, far, closed)
		_put(f, _pat(col, f.size()))

	# ---------- 图形 ----------
	func poly(p: PackedVector2Array, col: Color) -> void:
		if p.size() < 3 or col.a <= 0.0:
			return
		var idx := Geometry2D.triangulate_polygon(p)
		if idx.size() < 3:
			return
		var tri := PackedVector2Array()
		tri.resize(idx.size())
		for i in idx.size():
			tri[i] = p[idx[i]]
		_put_feathered(tri, p, _offset(p, FEATHER), col, true)

	## 一块四边形（不抗锯齿；ab 边用 c0、cd 边用 c1 → 竖直渐变）：条 / 刻度这类贴边的小块用，比 poly 便宜
	func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, c0: Color, c1: Color) -> void:
		_pts.append_array(PackedVector2Array([a, b, c, a, c, d]))
		_cols.append_array(PackedColorArray([c0, c0, c1, c0, c1, c1]))

	## 同 VK.fill（填一块多边形，边上抗锯齿）
	func fill(p: PackedVector2Array, col: Color) -> void:
		poly(p, col)

	func draw_colored_polygon(p: PackedVector2Array, col: Color) -> void:
		poly(p, col)

	## 整圈模板（以原点为心）：kind 0 = 实心圆（ri 不用），1 = 圆环 ri..ro；两种都带外沿（圆环还有内沿）渐隐
	static func _ring_tpl(kind: int, n: int, ri: float, ro: float) -> Array:
		var key := Vector4i(kind, n, roundi(ri * 4.0), roundi(ro * 4.0))
		if _tpl.has(key):
			return _tpl[key]
		if _tpl.size() > 192:
			_tpl.clear()          # 往外扩的圈每帧半径都在变：别无限攒
		var u := PackedVector2Array()
		u.resize(n)
		for i in n:
			u[i] = Vector2.from_angle(TAU * float(i) / float(n))
		var outer := PackedVector2Array()
		var outf := PackedVector2Array()
		outer.resize(n)
		outf.resize(n)
		for i in n:
			outer[i] = u[i] * ro
			outf[i] = u[i] * (ro + FEATHER)
		var solid := PackedVector2Array()
		var feather := _strip(outer, outf, true)
		if kind == 0:
			solid.resize(n * 3)
			for i in n:
				solid[i * 3] = Vector2.ZERO
				solid[i * 3 + 1] = outer[i]
				solid[i * 3 + 2] = outer[(i + 1) % n]
		else:
			var inner := PackedVector2Array()
			var inf := PackedVector2Array()
			inner.resize(n)
			inf.resize(n)
			for i in n:
				inner[i] = u[i] * ri
				inf[i] = u[i] * maxf(ri - FEATHER, 0.0)
			solid = _strip(inner, outer, true)
			if ri > 0.5:
				feather.append_array(_strip(inner, inf, true))
		var all := solid.duplicate()
		all.append_array(feather)
		var e := [all, solid.size()]
		_tpl[key] = e
		return e

	## 径向渐变的一圈（发光 / 圆片的暗芯）：ri 处 c0 → ro 处 c1
	func radial(c: Vector2, ri: float, ro: float, c0: Color, c1: Color) -> void:
		if ro <= ri:
			return
		var n := _segs(ro)
		var key := Vector4i(2, n, roundi(ri * 4.0), roundi(ro * 4.0))
		var tri: PackedVector2Array
		if _tpl.has(key):
			tri = _tpl[key]
		else:
			if _tpl.size() > 192:
				_tpl.clear()
			var a := PackedVector2Array()
			var b := PackedVector2Array()
			a.resize(n)
			b.resize(n)
			for i in n:
				var u := Vector2.from_angle(TAU * float(i) / float(n))
				a[i] = u * ri
				b[i] = u * ro
			tri = _strip(a, b, true)
			_tpl[key] = tri
		var cols := PackedColorArray([c0, c0, c1, c0, c1, c1])
		while cols.size() < tri.size():
			cols.append_array(cols)
		cols.resize(tri.size())
		_put(Transform2D(0.0, c) * tri, cols)

	func _put_tpl(e: Array, c: Vector2, col: Color) -> void:
		var all: PackedVector2Array = e[0]
		var ns: int = e[1]
		_pts.append_array(Transform2D(0.0, c) * all)
		_cols.append_array(_solid(col, ns))
		_cols.append_array(_pat(col, all.size() - ns))

	static func _segs(r: float) -> int:
		return clampi(ceili(6.4 * sqrt(r)), 16, 64)      # 弦高约 0.12 像素，小圆也看不出棱角

	func circle(c: Vector2, r: float, col: Color) -> void:
		if r <= 0.3 or col.a <= 0.0:
			return
		_put_tpl(_ring_tpl(0, _segs(r), 0.0, r), c, col)

	func draw_circle(c: Vector2, r: float, col: Color, _filled := true, _w := -1.0, _aa := false) -> void:
		circle(c, r, col)

	## 一段圆环 ri..ro（a0 → a1，弧度）：slant > 0 时两头斜切（外沿比内沿多转 slant 弧度）；内外沿各补渐隐
	func band(c: Vector2, ri: float, ro: float, a0: float, a1: float, col: Color, slant := 0.0, seg := 0) -> void:
		if col.a <= 0.0 or ro <= ri:
			return
		if absf(a1 - a0) >= TAU - 0.001 and slant == 0.0:
			_put_tpl(_ring_tpl(1, seg if seg > 0 else _segs(ro), ri, ro), c, col)
			return
		var n := seg if seg > 0 else maxi(int(absf(a1 - a0) / 0.11), 3)
		var inner := PackedVector2Array()
		var outer := PackedVector2Array()
		var inf := PackedVector2Array()
		var outf := PackedVector2Array()
		inner.resize(n + 1)
		outer.resize(n + 1)
		inf.resize(n + 1)
		outf.resize(n + 1)
		for i in n + 1:
			var ai := lerpf(a0, a1, float(i) / float(n))
			var di := Vector2.from_angle(ai)
			var dout := Vector2.from_angle(ai + slant)
			inner[i] = c + di * ri
			inf[i] = c + di * maxf(ri - FEATHER, 0.0)
			outer[i] = c + dout * ro
			outf[i] = c + dout * (ro + FEATHER)
		var solid := _strip(inner, outer, false)
		_put(solid, _solid(col, solid.size()))
		var f := _strip(outer, outf, false)
		if ri > 0.5:
			f.append_array(_strip(inner, inf, false))
		_put(f, _pat(col, f.size()))

	## 同 CanvasItem.draw_arc（线宽 w 跨在半径 r 两侧）
	func draw_arc(c: Vector2, r: float, a0: float, a1: float, n: int, col: Color, w := 1.0, _aa := false) -> void:
		var hw := maxf(w, 1.0) * 0.5
		var full := absf(a1 - a0) >= TAU - 0.001
		band(c, maxf(r - hw, 0.0), r + hw, a0, a1, col, 0.0, 0 if full else maxi(n - 1, 3))

	func draw_line(a: Vector2, b: Vector2, col: Color, w := 1.0, _aa := false) -> void:
		var d := b - a
		if d.length_squared() < 0.01 or col.a <= 0.0:
			return
		var t := d.normalized().orthogonal() * (maxf(w, 1.0) * 0.5)
		poly(PackedVector2Array([a + t, b + t, b - t, a - t]), col)

	# PF-182：下面几个和 CanvasItem 同名同参，VK / VKSoft / VKIcons / 手机样式的画法函数可以直接画到笔上，一次提交。
	func draw_polyline(p: PackedVector2Array, col: Color, w := 1.0, _aa := false) -> void:
		var n := p.size()
		if n > 2 and p[0].is_equal_approx(p[n - 1]):
			# 一像素的闭合线是给多边形补抗锯齿的，笔画的多边形自带渐隐边
			if w > 1.0:
				outline(p.slice(0, n - 1), col, maxf(w - FEATHER, 1.0))      # 渐隐边算在线宽里，和引擎画的一样粗
			return
		if n < 2 or col.a <= 0.0:
			return
		var hw := maxf(w - FEATHER, 0.5) * 0.5
		var rows: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
		for i in n:
			var a := (p[i] - p[maxi(i - 1, 0)]).normalized()
			var b := (p[mini(i + 1, n - 1)] - p[i]).normalized()
			var t := (a + b).normalized().orthogonal()
			var k := 1.0 / maxf(t.dot((a if i > 0 else b).orthogonal()), 0.35)
			rows[0].append(p[i] - t * (hw + FEATHER) * k)
			rows[1].append(p[i] - t * hw * k)
			rows[2].append(p[i] + t * hw * k)
			rows[3].append(p[i] + t * (hw + FEATHER) * k)
		var solid := _strip(rows[1], rows[2], false)
		_put(solid, _solid(col, solid.size()))
		var f := _strip(rows[1], rows[0], false)
		f.append_array(_strip(rows[2], rows[3], false))
		_put(f, _pat(col, f.size()))

	## 逐点颜色的多边形，外沿渐隐
	func draw_polygon(p: PackedVector2Array, cols: PackedColorArray) -> void:
		for i in Geometry2D.triangulate_polygon(p):
			_pts.append(p[i])
			_cols.append(cols[i])
		var far := _offset(p, FEATHER)
		for i in p.size():
			var j := (i + 1) % p.size()
			_pts.append_array([p[i], p[j], far[j], p[i], far[j], far[i]])
			_cols.append_array([cols[i], cols[j], Color(cols[j], 0.0), cols[i], Color(cols[j], 0.0), Color(cols[i], 0.0)])

	## 只有 VKSoft.fill_v 用它给渐变面补抗锯齿边，draw_polygon 已经带了
	func draw_polyline_colors(_p: PackedVector2Array, _c: PackedColorArray, _w := 1.0, _aa := false) -> void:
		pass

	func draw_texture_rect(t: Texture2D, r: Rect2, _tile := false, mod := Color.WHITE) -> void:
		_tex.append([t, r, mod])

	func draw_string(f: Font, at: Vector2, s: String, _align := 0, _w := -1.0, fs := 16, col := Color.WHITE) -> void:
		_txt.append([0, f, at, s, fs, col, INK])

	func draw_string_outline(f: Font, at: Vector2, s: String, _align := 0, _w := -1.0, fs := 16, ow := 1, col := Color.WHITE) -> void:
		_txt.append([ow, f, at, s, fs, col, col])

	## 同 VK.outline（闭合描边，线宽 w）
	func outline(p: PackedVector2Array, col: Color, w := 2.0) -> void:
		if p.size() < 2 or col.a <= 0.0:
			return
		var hw := maxf(w, 1.0) * 0.5
		var o := _offset(p, hw)
		var i := _offset(p, -hw)
		var solid := _strip(i, o, true)
		_put(solid, _solid(col, solid.size()))
		var f := _strip(o, _offset(p, hw + FEATHER), true)
		f.append_array(_strip(i, _offset(p, -hw - FEATHER), true))
		_put(f, _pat(col, f.size()))

	# ---------- 字 ----------
	## 同 VK.text：字竖直居中在 y_mid；align 0 左（x = 左缘）/ 1 中 / 2 右；ow > 0 先描一圈 oc。返回字宽
	func text(f: Font, s: String, x: float, y_mid: float, fs: int, col: Color, align := 0, ow := 0, oc := INK) -> float:
		if s == "" or f == null:
			return 0.0
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if col.a <= 0.0:
			return w
		var px := x
		if align == 1:
			px = x - w * 0.5
		elif align == 2:
			px = x - w
		var base := Vector2(px, y_mid + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5)
		if ow > 0:
			_txt.append([ow, f, base, s, fs, col, oc])
		_txt.append([0, f, base, s, fs, col, oc])
		return w

	## 一张贴图（触屏按钮的图标）：中心 c、边长 sz；mod 调色（冷却 / 不可用压淡）
	func icon(t: Texture2D, c: Vector2, sz: float, mod := Color.WHITE) -> void:
		if t == null or mod.a <= 0.0:
			return
		_tex.append([t, Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), mod])

	## 画到画布上（在那个画布的 _draw 里调）：图形一次画完，再画贴图，再画字（先全部描边、再全部填字；同描边同字号的挨着画）。
	## 斜体大字（VK.big 给的）要占用画布的变换，画完摆回原样：画布自己 draw_set_transform 过的，那几笔里别写斜体大字
	func flush(ci: CanvasItem) -> void:
		if not _pts.is_empty():
			RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), PackedInt32Array(), _pts, _cols)
		_pts = PackedVector2Array()
		_cols = PackedColorArray()
		for e: Array in _tex:
			ci.draw_texture_rect(e[0] as Texture2D, e[1] as Rect2, false, e[2] as Color)
		_tex.clear()
		if _txt.is_empty():
			return
		var groups := {}
		for t: Array in _txt:
			var key := Vector2i(int(t[0]), int(t[4]))
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(t)
		for fill_pass in 2:
			for key: Vector2i in groups:
				if (key.x == 0) != (fill_pass == 1):
					continue
				for t: Array in groups[key]:
					var f: Font = t[1]
					var at: Vector2 = t[2]
					var lean: float = f.get_meta(VK.LEAN, 0.0)
					if lean != 0.0:      # 绕基线左端推斜，和字库里的斜体一个样（见 VK.big）
						ci.draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(-lean, 1.0), at))
						at = Vector2.ZERO
					if key.x > 0:
						ci.draw_string_outline(f, at, t[3], HORIZONTAL_ALIGNMENT_LEFT, -1, t[4], key.x, t[6])
					else:
						ci.draw_string(f, at, t[3], HORIZONTAL_ALIGNMENT_LEFT, -1, t[4], t[5])
					if lean != 0.0:
						ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		_txt.clear()


# ================================================================ 控件（都画进笔 p）

## 实心圆
static func disc(p: Pen, c: Vector2, r: float, col: Color) -> void:
	p.circle(c, r, col)


## 粗白圈：底下先垫一圈更宽的墨（亮天空 / 雪地上也看得清），再压白。w = 白圈宽
static func ring(p: Pen, c: Vector2, r: float, col: Color, w := 3.5, ink_w := 2.0, _seg := 64) -> void:
	if ink_w > 0.0:
		p.draw_arc(c, r, 0.0, TAU, 0, Color(INK_EDGE, INK_EDGE.a * col.a), w + ink_w * 2.0)
	p.draw_arc(c, r, 0.0, TAU, 0, col, w)


## 一段圆环（a0 → a1，弧度）：slant > 0 时两头斜切，漫画准星那种利落的断口
static func band(p: Pen, c: Vector2, ri: float, ro: float, a0: float, a1: float, col: Color, slant := 0.0, seg := 0) -> void:
	p.band(c, ri, ro, a0, a1, col, slant, seg)


## 冷却扇形遮罩：从 12 点钟方向起、顺时针，盖住还没转完的那一份（frac = 冷却比例，1 = 刚放完）；前沿一道亮蓝线
static func cd_sector(p: Pen, c: Vector2, r: float, frac: float, col := Color(0.02, 0.025, 0.05, 0.66), edge := VK.LIME) -> void:
	frac = clampf(frac, 0.0, 1.0)
	if frac <= 0.002:
		return
	if frac >= 0.999:
		p.circle(c, r, col)
		return
	var a0 := -PI * 0.5 + TAU * (1.0 - frac)
	var a1 := -PI * 0.5 + TAU
	var n := maxi(int(frac * 40.0), 2)
	var pts := PackedVector2Array([c])
	for i in n + 1:
		pts.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / float(n))) * r)
	p.poly(pts, col)
	if edge.a > 0.0:
		p.draw_line(c, c + Vector2.from_angle(a0) * r, edge, 3.0)


## 外圈量条（火量 / 剩余时间 / 传承量条）：一圈暗轨 + 从 12 点钟顺时针亮到 frac
static func meter(p: Pen, c: Vector2, r: float, frac: float, col: Color, w := 7.0) -> void:
	p.draw_arc(c, r, 0.0, TAU, 0, Color(INK_EDGE, 0.7), w + 3.0)
	p.draw_arc(c, r, 0.0, TAU, 0, Color(col.darkened(0.55), 0.55), w)
	if frac > 0.0:
		var f := clampf(frac, 0.0, 1.0)
		p.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * f, maxi(int(40.0 * f), 3), Color(col.lightened(0.15), 0.98), w)


## 按钮上的字（得意黑，白字墨描边），竖直居中在 c
static func glyph(p: Pen, c: Vector2, s: String, fs: int, col: Color, ow := -1, oc := VK.INK) -> void:
	if s == "":
		return
	var w := ow if ow >= 0 else maxi(int(float(fs) * 0.13), 4)
	p.text(VK.title(), s, c.x, c.y, fs, col, 1, w, Color(oc, oc.a * col.a))


## 锁着的键：一把锁（锁身 + 锁梁 + 锁孔，照 vk_icons 的 lock 摆位）+ 下面一行「LvN」/ 境界名
static func lock(p: Pen, c: Vector2, r: float, label: String, col: Color) -> void:
	var s := r * 0.62
	var lc := Color(col, 0.7)
	p.band(Vector2(c.x, c.y - s * 0.36), s * 0.19, s * 0.3, PI, TAU, lc, 0.0, 12)
	p.poly(PackedVector2Array([Vector2(c.x - s * 0.3, c.y - s * 0.37), Vector2(c.x - s * 0.19, c.y - s * 0.37),
			Vector2(c.x - s * 0.19, c.y - s * 0.3), Vector2(c.x - s * 0.3, c.y - s * 0.3)]), lc)
	p.poly(PackedVector2Array([Vector2(c.x + s * 0.19, c.y - s * 0.37), Vector2(c.x + s * 0.3, c.y - s * 0.37),
			Vector2(c.x + s * 0.3, c.y - s * 0.3), Vector2(c.x + s * 0.19, c.y - s * 0.3)]), lc)
	p.poly(VK.cut(Rect2(c.x - s * 0.42, c.y - s * 0.32, s * 0.84, s * 0.56), 3.0, 3.0, 3.0, 3.0), lc)
	p.circle(Vector2(c.x, c.y - s * 0.08), s * 0.08, Color(FACE, 0.95))
	if label != "":
		var fs := maxi(int(r * 0.34), 14)
		p.text(VK.title(), label, c.x, c.y + r * 0.46, fs, Color(col, 0.85), 1, 3, VK.INK)


## 摇杆的准星环：深色半透底 + 四段两头斜切的白环（断口在上下左右，断口里一枚朝里指的小三角）。a = 整体不透明度（没在推时淡一点）
static func reticle(p: Pen, c: Vector2, R: float, a := 1.0) -> void:
	p.circle(c, R * 0.97, Color(FACE, 0.32 * a))
	var gap := deg_to_rad(15.0)
	for k in 4:
		var mid := PI * 0.25 + PI * 0.5 * float(k)
		var a0 := mid - PI * 0.25 + gap
		var a1 := mid + PI * 0.25 - gap
		p.band(c, R - 5.5, R + 3.5, a0 - 0.02, a1 + 0.02, Color(INK_EDGE, 0.7 * a), 0.07)
		p.band(c, R - 3.5, R + 1.5, a0, a1, Color(1, 1, 1, 0.82 * a), 0.07)
	for k in 4:
		var d := Vector2.from_angle(PI * 0.5 * float(k))
		var t := Vector2(-d.y, d.x)
		var tip := c + d * (R - 13.0)
		p.poly(PackedVector2Array([tip, c + d * (R + 1.0) + t * 6.5, c + d * (R + 1.0) - t * 6.5]), Color(1, 1, 1, 0.72 * a))
	# 内圈一道细虚环（八段短弧）：准星的层次
	for k in 8:
		var m := TAU * float(k) / 8.0
		p.band(c, R * 0.62 - 1.0, R * 0.62 + 1.0, m - 0.16, m + 0.16, Color(1, 1, 1, 0.18 * a), 0.0, 4)


## 摇杆推的方向：环外一段亮蓝 + 一枚楔形（长度跟推的力度）
static func wedge(p: Pen, c: Vector2, R: float, dir: Vector2, k: float) -> void:
	if dir.length() < 0.01:
		return
	var a := dir.angle()
	var span := deg_to_rad(24.0)
	p.band(c, R + 4.0, R + 10.0, a - span, a + span, Color(INK_EDGE, 0.8))
	p.band(c, R + 5.0, R + 9.0, a - span, a + span, VK.LIME)
	var d := Vector2.from_angle(a)
	var t := Vector2(-d.y, d.x)
	var base := c + d * (R + 9.0)
	var tip := c + d * (R + 9.0 + lerpf(10.0, 24.0, clampf(k, 0.0, 1.0)))
	var tri := PackedVector2Array([base + t * 11.0, tip, base - t * 11.0])
	p.poly(Pen._offset(tri, 2.5), VK.INK)
	p.poly(tri, VK.LIME)


## 摇杆钮：深色圆片 + 白圈；推着的时候圆心一枚蓝点（自己），没推时一个淡十字
static func knob(p: Pen, c: Vector2, r: float, active: bool) -> void:
	p.circle(c, r, Color(FACE, 0.9 if active else 0.7))
	ring(p, c, r, Color(1, 1, 1, 0.95 if active else 0.62), 3.5, 1.5)
	if active:
		p.circle(c, r * 0.24, VK.BLUE)
		p.draw_arc(c, r * 0.24, 0.0, TAU, 0, Color(1, 1, 1, 0.9), 2.0)
	else:
		var s := r * 0.2
		p.draw_line(c - Vector2(s, 0.0), c + Vector2(s, 0.0), Color(1, 1, 1, 0.42), 2.0)
		p.draw_line(c - Vector2(0.0, s), c + Vector2(0.0, s), Color(1, 1, 1, 0.42), 2.0)
