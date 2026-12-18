extends RefCounted
## 「圆润质感」层（2026-12-08 晚，传承养成第二版之后加的）。
## 用户原话：「质感不够，不要用这种直角，做点倒角，圆润一点，卡片底下的投影也很假，你不觉得吗？将整体质感提升一下」。
## 做法（和 vk.gd 的硬边漫画版并存，新做 / 重做的界面优先用这一层）：
##   · 形状 = 圆角（可带一点点斜 K，留动势、不再是尖角平行四边形）；
##   · 面 = 上亮下暗的竖直渐变 + 上半一层很淡的高光（像压过一层釉）；
##   · 投影 = 羽化的软影（StyleBoxFlat 的 shadow，偏蓝的墨色、往下偏），不再用错位硬投影 / 墨色粗描边；白卡只描一圈很淡的边；
##   · 地上的影子 = 径向渐变贴图（blob），中心深、边缘化开，跟着物体浮起变淡变大（别画一块边缘清楚的灰椭圆）。
## 只放画法；按钮在 vk_soft_button.gd。故意不写 class_name：const VKSoft := preload("res://scripts/vivid/vk_soft.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

const K := 0.1                                     # 软版斜度（硬版 SKEW 0.21 的一半）
const RAD := 14.0                                  # 默认圆角
const SHADOW := Color(0.08, 0.11, 0.24, 0.16)      # 软影：偏蓝的墨（比纯黑通透）
const EDGE := Color(0.08, 0.11, 0.24, 0.1)         # 白卡的一圈淡边
const TILE := Color("f1f4f9")                      # 白卡里的浅格子
const TILE2 := Color("e8ecf4")

static var _sb := {}
static var _blob: GradientTexture2D


# ---------------------------------------------------------------- 几何

static func _rads(rad: Variant, w: float, h: float) -> Vector4:
	var v := rad as Vector4 if rad is Vector4 else Vector4(float(rad), float(rad), float(rad), float(rad))
	var m := minf(w, h) * 0.5
	return Vector4(minf(v.x, m), minf(v.y, m), minf(v.z, m), minf(v.w, m))


static var _arcs := {}


## 四个象限的单位圆角点（查表，省得每帧每块都现算 cos / sin）
static func _arc_tab(n: int) -> PackedVector2Array:
	var t: PackedVector2Array = _arcs.get(n, PackedVector2Array())
	if t.is_empty():
		for q in 4:
			var a0 := PI * 0.5 * float(q)
			for i in n + 1:
				var a := a0 + PI * 0.5 * float(i) / float(n)
				t.append(Vector2(cos(a), sin(a)))
		_arcs[n] = t
	return t


## 在「没斜的底框」base 上生成圆角多边形，再按 ref_y 斜切（每往上 1 像素往右错 k）
static func rr_base(base: Rect2, rad: Variant, k: float, ref_y: float, seg := 6) -> PackedVector2Array:
	var rs := _rads(rad, base.size.x, base.size.y)
	var pts := PackedVector2Array()
	var cs := [
		[base.position + Vector2(rs.x, rs.x), rs.x, PI],
		[Vector2(base.end.x - rs.y, base.position.y + rs.y), rs.y, PI * 1.5],
		[base.end - Vector2(rs.z, rs.z), rs.z, 0.0],
		[Vector2(base.position.x + rs.w, base.end.y - rs.w), rs.w, PI * 0.5],
	]
	for corner in 4:
		var c: Array = cs[corner]
		var ctr: Vector2 = c[0]
		var r: float = c[1]
		var a0: float = c[2]
		if r < 0.5:
			pts.append(ctr)
			continue
		var n := seg if r > 6.0 else 3
		var tab := _arc_tab(n)
		var q := int(roundf(a0 / (PI * 0.5))) % 4
		# 相邻圆角相切时共用下一段的起点。两端各算一次会因小数布局舍入产生倒刺，导致整块无法三角化。
		var side := base.size.x if corner % 2 == 0 else base.size.y
		var tangent := side - r - rs[(corner + 1) % 4] <= 0.001
		for i in (n if tangent else n + 1):
			pts.append(ctr + (tab[q * (n + 1) + i] as Vector2) * r)
	if k != 0.0:
		for i in pts.size():
			pts[i].x += (ref_y - pts[i].y) * k
	return pts


## 圆角（可斜）框：r 同 VK.para 的意思（整块占满 r，上沿往右错 h×k）
static func rr(r: Rect2, rad: Variant = RAD, k := 0.0) -> PackedVector2Array:
	var d := r.size.y * k
	return rr_base(Rect2(r.position, Vector2(r.size.x - d, r.size.y)), rad, k, r.end.y)


## 父框 r 里面的一条（和父框同一个斜面）：sub 用「没斜的」坐标（x 从父框左下角量起）
static func rr_in(r: Rect2, sub: Rect2, rad: Variant, k := 0.0) -> PackedVector2Array:
	return rr_base(sub, rad, k, r.end.y)


# ---------------------------------------------------------------- 填充

## 竖直渐变填充 + 抗锯齿边（同色细线压一圈，不然圆角是锯齿）
static func fill_v(ci: CanvasItem, pts: PackedVector2Array, top: Color, bot: Color) -> void:
	if pts.size() < 3:
		return
	if top == bot:
		VK.fill(ci, pts, top)
		return
	# 一次 draw_polygon（引擎里三角化）：别在脚本里三角化再一片片画——圆角形一块二十几片，网页单线程上整页每帧画会掉帧
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var n := pts.size()
	var cols := PackedColorArray()
	cols.resize(n)
	for i in n:
		cols[i] = top.lerp(bot, (pts[i].y - y0) / maxf(y1 - y0, 0.001))
	ci.draw_polygon(pts, cols)
	var lp := pts.duplicate()
	lp.append(pts[0])
	var lc := cols.duplicate()
	lc.append(cols[0])
	ci.draw_polyline_colors(lp, lc, 1.0, true)


## 软影：r / rad / k 同 rr()；size = 羽化半径，off = 往哪偏，col = 影子色（a 是最深处）
static func shadow(ci: CanvasItem, r: Rect2, rad: Variant = RAD, k := 0.0, size := 16.0, col := SHADOW, off := Vector2(0, 8)) -> void:
	if col.a <= 0.0 or size <= 0.0:
		return
	var rs := _rads(rad, r.size.x, r.size.y)
	col.a = snappedf(col.a, 0.02)        # 补间里的影子按 0.02 一档缓存（不然每一帧一个新样式盒）
	if col.a <= 0.0:
		return
	var key := "%s|%s|%d|%s|%s" % [rs.round(), snappedf(k, 0.001), int(size), col.to_html(), off.round()]
	var sb: StyleBoxFlat = _sb.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.draw_center = false
		sb.bg_color = Color(col, 0.0)
		sb.corner_radius_top_left = int(rs.x)
		sb.corner_radius_top_right = int(rs.y)
		sb.corner_radius_bottom_right = int(rs.z)
		sb.corner_radius_bottom_left = int(rs.w)
		sb.corner_detail = 8
		sb.shadow_color = col
		sb.shadow_size = int(size)
		sb.shadow_offset = off
		sb.anti_aliasing = true
		if k != 0.0:
			sb.skew = Vector2(k, 0.0)
		_sb[key] = sb
	var d := r.size.y * k
	ci.draw_style_box(sb, Rect2(r.position + Vector2(d * 0.5, 0.0), Vector2(r.size.x - d, r.size.y)))


## 一块「有釉」的面：渐变 + 上半淡高光 + （可选）一圈淡边。gloss = 高光的不透明度
static func face(ci: CanvasItem, r: Rect2, rad: Variant, k: float, top: Color, bot: Color, gloss := 0.14, edge := Color(0, 0, 0, 0), edge_w := 1.5) -> PackedVector2Array:
	var pts := rr(r, rad, k)
	fill_v(ci, pts, top, bot)
	if gloss > 0.0:
		var d := r.size.y * k
		var rs := _rads(rad, r.size.x - d, r.size.y)
		var gh := r.size.y * 0.48
		var gp := rr_in(r, Rect2(r.position + Vector2(2.0, 2.0), Vector2(r.size.x - d - 4.0, gh)), Vector4(maxf(rs.x - 2.0, 0.0), maxf(rs.y - 2.0, 0.0), 0.0, 0.0), k)
		fill_v(ci, gp, Color(1, 1, 1, gloss), Color(1, 1, 1, gloss * 0.25))
	if edge.a > 0.0:
		VK.outline(ci, pts, edge, edge_w)
	return pts


## 白卡（面板 / 格子）：软影 + 白色微渐变 + 淡边
static func panel(ci: CanvasItem, r: Rect2, rad := 22.0, opt := {}) -> PackedVector2Array:
	var k := float(opt.get("k", 0.0))
	shadow(ci, r, rad, k, float(opt.get("ss", 22.0)), opt.get("sh", SHADOW), opt.get("so", Vector2(0, 10)))
	return face(ci, r, rad, k, opt.get("top", VK.WHITE), opt.get("bot", Color("f5f7fb")), float(opt.get("gloss", 0.0)), opt.get("edge", EDGE), 1.5)


## 凹进去的槽（进度条底 / 输入框）：深一点的底 + 上沿一道内阴影
static func well(ci: CanvasItem, r: Rect2, rad: Variant, k: float, col: Color) -> PackedVector2Array:
	var pts := rr(r, rad, k)
	fill_v(ci, pts, col.darkened(0.12), col)
	var d := r.size.y * k
	var rs := _rads(rad, r.size.x - d, r.size.y)
	var ip := rr_in(r, Rect2(r.position, Vector2(r.size.x - d, r.size.y * 0.4)), Vector4(rs.x, rs.y, 0.0, 0.0), k)
	fill_v(ci, ip, Color(0, 0, 0, 0.22), Color(0, 0, 0, 0.0))
	return pts


# ---------------------------------------------------------------- 软圆 / 地影

## 径向渐变（白心 → 透明），染色后当地影 / 光斑用
static func blob() -> Texture2D:
	if _blob == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.86), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		_blob = GradientTexture2D.new()
		_blob.gradient = g
		_blob.fill = GradientTexture2D.FILL_RADIAL
		_blob.fill_from = Vector2(0.5, 0.5)
		_blob.fill_to = Vector2(1.0, 0.5)
		_blob.width = 128
		_blob.height = 128
	return _blob


## 一团软的椭圆（c 中心，rad 半径）：地影 / 光斑 / 发光
static func soft(ci: CanvasItem, c: Vector2, rad: Vector2, col: Color) -> void:
	if col.a <= 0.0:
		return
	ci.draw_texture_rect(blob(), Rect2(c - rad, rad * 2.0), false, col)


## 一颗「有体积」的圆：软影 + 底色 + 左上高光 + 边。返回内圈半径（放图用）
static func orb(ci: CanvasItem, c: Vector2, r: float, col: Color, rim := Color(1, 1, 1), a := 1.0, lift := 6.0) -> float:
	soft(ci, c + Vector2(0, lift * 0.9), Vector2(r * 1.18, r * 1.1), Color(SHADOW.r, SHADOW.g, SHADOW.b, 0.55 * a))
	ci.draw_circle(c, r, Color(rim, a), true, -1.0, true)
	var ir := r - maxf(r * 0.09, 3.0)
	ci.draw_circle(c, ir, Color(col, a), true, -1.0, true)
	soft(ci, c + Vector2(-ir * 0.28, -ir * 0.38), Vector2(ir * 0.62, ir * 0.46), Color(1, 1, 1, 0.42 * a))
	var bw := maxf(ir * 0.12, 2.0)
	ci.draw_arc(c, ir - bw * 0.5, PI * 0.15, PI * 0.85, 24, Color(0, 0, 0, 0.12 * a), bw, true)
	return ir
