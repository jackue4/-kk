extends RefCounted
## 法诀页（scripts/fajue/fj_page.gd）的「晴空漫画 · 暗版 · 圆润」画法小工具（2026-12-08 法诀页重排，版式见 _tasks/vivid/ROSTER_PAGES.md 第三节）。
## 12-08 晚改圆润版：用户看传承页时说「质感不够，不要用这种直角，做点倒角，圆润一点，卡片底下的投影也很假……将整体质感提升一下」，
## 整个界面都照这句改 —— 形状一律圆角（斜度降到 VKSoft.K = 0.1）、错位硬投影换成羽化软影（暗页上用黑 0.35–0.45）、
## 粗描边换成一圈很淡的细白边（选中才给 2 像素黄绿边）、深色玻璃面上亮下暗再压一层很淡的釉光；小三角 / 尖角一律换成圆点 / 胶囊。
## 底层画法在 vk_soft.gd（rr / face / shadow / soft），这里只放法诀页暗底上反复用到的组合。
## 只放和页面状态无关的静态画法；页面自己的布局 / 动效在 fj_page.gd。
## 故意不写 class_name：const FjSkin := preload("res://scripts/vivid/fj_skin.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")

## 暗版卡片的斜度（= VKSoft.K：只留一点动势，不再是尖角平行四边形）
const K := 0.1
## 默认圆角
const RAD := 14.0
## 底栏 / 诀位框的深色（比 VK.GLASS 再沉一点：上面要压一排彩色图标）
const DEEP := Color(0.035, 0.042, 0.078, 0.94)
const FRAME := Color(0.07, 0.08, 0.13, 0.94)
## 暗页上的软影（星空本来就暗，偏蓝的 VKSoft.SHADOW 压不出层次，用黑）
const SH := Color(0.0, 0.0, 0.0, 0.4)
## 细白边的默认浓度
const EDGE_A := 0.16


## 深色玻璃圆角片：软影 + 上亮下暗的面 + 一层很淡的釉光 + 细白边；accent.a > 0 时左边一颗圆头竖签（贴着左斜边走）。返回这块的多边形
static func glass(ci: CanvasItem, r: Rect2, a := 1.0, accent := Color(0, 0, 0, 0), k := K, fill := VK.GLASS, line_a := EDGE_A, sh := true, rad := RAD) -> PackedVector2Array:
	if sh and a > 0.0:
		VKSoft.shadow(ci, r, rad, k, 12.0, Color(SH, SH.a * a), Vector2(0.0, 6.0))
	var top := Color(fill.lightened(0.08), fill.a * a)
	var bot := Color(fill.darkened(0.25), fill.a * a)
	var pts := VKSoft.face(ci, r, rad, k, top, bot, 0.07 * a, Color(1.0, 1.0, 1.0, line_a * a), 1.2)
	if accent.a > 0.0:
		VKSoft.fill_v(ci, accent_bar(r, k), Color(accent.lightened(0.18), accent.a * a), Color(accent, accent.a * a))
	return pts


## 左边那颗圆头竖签（玻璃片 / 题签的点色）：离左边 off、宽 w，上下各让出一截
static func accent_bar(r: Rect2, k := K, off := 7.0, w := 5.0) -> PackedVector2Array:
	var m := maxf(r.size.y * 0.16, 7.0)
	return VKSoft.rr_in(r, Rect2(r.position.x + off, r.position.y + m, w, r.size.y - m * 2.0), w * 0.5, k)


## 贴着底边的一条类别色（格子底下那道）：先画一条和格子同斜的横带，再裁进格子的圆角里（两头跟着圆角收）
static func base_band(ci: CanvasItem, r: Rect2, k: float, h: float, col: Color, rad := RAD) -> void:
	var body := VKSoft.rr(r, rad, k)
	var d := r.size.y * k
	var strip := VKSoft.rr_in(r, Rect2(r.position.x - 4.0, r.end.y - h, r.size.x - d + 8.0, h + 4.0), 0.0, k)
	VK.fill_clip(ci, strip, body, col)


## 暗底题签（「法诀 //」）：墨色圆角片 + 软影 + 细白边 + 左边一颗蓝色圆头竖签，后面跟粉 / 黄绿两颗小胶囊。
## reveal < 1 = 进场中：一颗黄绿胶囊从左往右扫过去，扫过的那截才露出题签（字在扫过一大半后淡进来）。返回总宽（含后面两颗小胶囊）
static func ink_tab(ci: CanvasItem, pos: Vector2, s: String, fs: int, h: float, a := 1.0, reveal := 1.0) -> float:
	var f := VK.title()
	var r := Rect2(pos, Vector2(VK.text_w(f, s, fs) + 46.0 + h * K, h))
	var rad := minf(h * 0.3, 14.0)
	var total := ink_tab_w(s, fs, h)
	var u := clampf(reveal, 0.0, 1.0)
	var edge := pos.x + (total + 40.0) * u - 20.0          # 扫到哪儿了（设计稿 x）
	var full := u >= 1.0
	if full:
		VKSoft.shadow(ci, r, rad, K, 12.0, Color(SH, SH.a * a), Vector2(0.0, 6.0))
		VKSoft.face(ci, r, rad, K, Color(VK.INK2.lightened(0.05), a), Color(VK.INK, a), 0.08 * a, Color(1.0, 1.0, 1.0, EDGE_A * a), 1.2)
	elif edge > pos.x:
		var clip := PackedVector2Array([pos - Vector2(8.0, 8.0), Vector2(edge, pos.y - 8.0), Vector2(edge, pos.y + h + 8.0), pos + Vector2(-8.0, h + 8.0)])
		VK.fill_clip(ci, VKSoft.rr(r, rad, K), clip, Color(VK.INK, a))
	if edge > pos.x + 14.0:
		VKSoft.fill_v(ci, accent_bar(r, K, 9.0, 5.0), Color(VK.SKY, a), Color(VK.BLUE, a))
	var ta := a * clampf((u - 0.45) / 0.4, 0.0, 1.0)
	VK.text(ci, f, s, pos.x + 24.0, pos.y + h * 0.5, fs, Color(VK.WHITE, ta))
	var sx := r.end.x + 7.0
	var cols := [VK.PINK, VK.LIME]
	for i in 2:
		var px := sx + float(i) * 11.0
		if edge > px:
			var ph := h * (0.62 - 0.14 * float(i))
			VK.fill(ci, VKSoft.rr(Rect2(Vector2(px, pos.y + (h - ph) * 0.5), Vector2(6.0 + ph * K, ph)), 3.0, K), Color(cols[i] as Color, a))
	if not full:
		# 扫过去的那颗黄绿：前头一颗实心胶囊，后面拖一颗淡的
		var bw := h * 0.36
		VK.fill(ci, VKSoft.rr(Rect2(Vector2(edge - bw, pos.y - 3.0), Vector2(bw, h + 6.0)), bw * 0.5, K), Color(VK.LIME, a))
		VK.fill(ci, VKSoft.rr(Rect2(Vector2(edge - bw * 2.4, pos.y + 2.0), Vector2(bw * 0.8, h - 4.0)), bw * 0.4, K), Color(VK.LIME, 0.35 * a))
	return total


static func ink_tab_w(s: String, fs: int, h: float) -> float:
	return VK.text_w(VK.title(), s, fs) + 46.0 + h * K + 7.0 + 17.0 + h * 0.62 * K


## 胶囊签（境界 / 编号 / 耗费 / 提示）：bg 亮（黄 / 黄绿 / 淡色）配墨字，其余白字；fg.a = 0 时按底色自动挑。
## 实心底压一层釉光；半透明底（白 0.1 那种）不压釉、描一圈细白边。sh = 底下要不要一层小软影
static func chip(ci: CanvasItem, r: Rect2, bg: Color, s: String, fs: int, a := 1.0, f: Font = null, fg := Color(0, 0, 0, 0), k := 0.0, sh := false) -> void:
	var font := f if f != null else VK.title()
	var rad := r.size.y * 0.5
	var solid := bg.a > 0.5
	if sh:
		VKSoft.shadow(ci, r, rad, k, 8.0, Color(SH, 0.32 * a), Vector2(0.0, 3.0))
	VKSoft.face(ci, r, rad, k, Color(bg.lightened(0.1 if solid else 0.0), bg.a * a), Color(bg.darkened(0.08 if solid else 0.0), bg.a * a),
			0.16 * a if solid else 0.0, Color(0, 0, 0, 0) if solid else Color(1.0, 1.0, 1.0, 0.14 * a), 1.2)
	var col := fg
	if col.a <= 0.0:
		col = VK.INK if bg.get_luminance() > 0.6 and solid else VK.WHITE
	VK.text(ci, font, s, r.get_center().x, r.get_center().y, fs, Color(col, col.a * a), 1)


## 一把小锁（两色扁平：锁身圆角 + 锁孔）
static func lock(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_arc(c + Vector2(0.0, -s * 0.12), s * 0.26, PI, TAU, 16, col, s * 0.1, true)
	ci.draw_line(c + Vector2(-s * 0.26, -s * 0.12), c + Vector2(-s * 0.26, s * 0.02), col, s * 0.1, true)
	ci.draw_line(c + Vector2(s * 0.26, -s * 0.12), c + Vector2(s * 0.26, s * 0.02), col, s * 0.1, true)
	VK.fill(ci, VKSoft.rr(Rect2(c + Vector2(-s * 0.38, -s * 0.02), Vector2(s * 0.76, s * 0.5)), s * 0.12), col)
	ci.draw_circle(c + Vector2(0.0, s * 0.22), s * 0.07, Color(0.0, 0.0, 0.0, 0.55 * col.a), true, -1.0, true)


## 圆角六边形的点（心法 = 六角，和方的法术、圆的修饰分得开）：rnd = 圆角占边长的比例
static func hex(c: Vector2, r: float, rnd := 0.24) -> PackedVector2Array:
	var vs: Array[Vector2] = []
	for k in 6:
		var ang := TAU * float(k) / 6.0 + PI / 6.0
		vs.append(c + Vector2(cos(ang), sin(ang)) * r)
	var pts := PackedVector2Array()
	var d := r * rnd
	for i in 6:
		var v := vs[i]
		var a0 := v + (vs[(i + 5) % 6] - v).normalized() * d
		var a1 := v + (vs[(i + 1) % 6] - v).normalized() * d
		for j in 5:
			var t := float(j) / 4.0
			pts.append(a0.lerp(v, t).lerp(v.lerp(a1, t), t))      # 二次贝塞尔：角上一段圆弧
	return pts


## 一排圆头小竖签（装饰，替掉以前的漫画斜杠）：pos = 左上角，h = 高；返回占的宽
static func ticks(ci: CanvasItem, pos: Vector2, h: float, cols: Array, a := 1.0, w := 6.0, gap := 5.0) -> float:
	var x := pos.x
	for col: Color in cols:
		VK.fill(ci, VKSoft.rr(Rect2(Vector2(x, pos.y), Vector2(w + h * K, h)), w * 0.5, K), Color(col, col.a * a))
		x += w + gap
	return x - pos.x


## 一排小圆点（装饰，替掉以前的三色小方块）：pos = 第一颗的圆心
static func dots(ci: CanvasItem, pos: Vector2, r: float, cols: Array, gap := 6.0, a := 1.0) -> void:
	for i in cols.size():
		ci.draw_circle(pos + Vector2(float(i) * (r * 2.0 + gap), 0.0), r, Color(cols[i] as Color, (cols[i] as Color).a * a), true, -1.0, true)


## 圆头折线：线段 + 每个点上补一颗圆（Godot 的线没有圆头，补了才不出尖角）
static func round_line(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	if pts.size() < 2 or col.a <= 0.0:
		return
	ci.draw_polyline(pts, col, w, true)
	for p in pts:
		ci.draw_circle(p, w * 0.5, col, true, -1.0, true)


## 一枚 ▲ / ▼ 改成的圆头 V 形箭头
static func chevron(ci: CanvasItem, c: Vector2, s: float, up: bool, col: Color, w := 4.0) -> void:
	var dy := -1.0 if up else 1.0
	round_line(ci, PackedVector2Array([c + Vector2(-s, -dy * s * 0.5), c + Vector2(0.0, dy * s * 0.5), c + Vector2(s, -dy * s * 0.5)]), col, w)


## 圆角括线（诀位底下框一个出手单元）：两头往上翘 h，转角是半径 rad 的圆弧，两端圆头
static func bracket(ci: CanvasItem, x0: float, x1: float, y: float, h: float, col: Color, w: float, rad := 6.0) -> void:
	var pts := PackedVector2Array([Vector2(x0, y - h)])
	var cl := Vector2(x0 + rad, y - rad)          # 左下角圆弧的圆心：从左边（PI）转到下边（PI/2）
	for j in 5:
		var t := PI - float(j) / 4.0 * PI * 0.5
		pts.append(cl + Vector2(cos(t), sin(t)) * rad)
	var cr := Vector2(x1 - rad, y - rad)          # 右下角：从下边（PI/2）转到右边（0）
	for j in 5:
		var t := PI * 0.5 - float(j) / 4.0 * PI * 0.5
		pts.append(cr + Vector2(cos(t), sin(t)) * rad)
	pts.append(Vector2(x1, y - h))
	round_line(ci, pts, col, w)


## 截断：一句话太长就从尾巴上去字、补「…」，直到塞进 max_w
static func clip_text(f: Font, s: String, fs: int, max_w: float) -> String:
	if VK.text_w(f, s, fs) <= max_w:
		return s
	var t := s
	while t.length() > 1 and VK.text_w(f, t + "…", fs) > max_w:
		t = t.left(t.length() - 1)
	return t + "…"
