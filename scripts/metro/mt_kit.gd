extends RefCounted
## UI-01 公用套件的画法：会画的小块（Cell）、一页里的一栏（Section）、平铺的格子、按钮、数量牌、底纹。
## 样子是都市计划（SEASON-01）定下来的，那边的 sp_kit.gd 现在是这份的薄壳。规范见 docs/10_界面设计规范.md。
## 强调色各管一件事，不混着用：
##   蓝 ACC = 我和进度。一屏里最多
##   橙 HOT = 花钱、最值钱的
##   黄 GO  = 轮到你动手：选中的页签、能领的、按了有好处的。面积最小，最跳
## 红只做角标；做完的、没轮到的一律灰。黄和橙上写黑字。
## 套色：强调的块底下露一点别的颜色，像印歪了一版（plate）。
## 底纹：一色印花，只比底色深一两级、大、被边裁掉，用 stamp() / cut() 画，深浅取 PRINT_*；字和图标底下能看清是第一位。
## 故意不写 class_name。

const Cap := preload("res://scripts/vivid/cap.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Glyph := preload("res://scripts/dailyquest/dq_glyph.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const M := preload("res://scripts/metro/mt_motion.gd")

const BLACK := Color("0a0e1c")       # 上下两条、按钮：偏蓝的黑
const PANEL := Color("141b36")       # 深色条：任务页头、票上的小屏、车厢底下的轨道
const STAGE := Color("17204a")       # 赠礼页的底
const WIRE := Color("4b4f5b")        # 黑底上胶囊的描边
const HEAD := Color("f6f7f9")        # 最亮的一层：级数、任务行
const ROW_A := Color("e5e7ec")       # 普通档那排
const ROW_B := Color("d2d5dc")       # 第几季那格、灰按钮
const PALE := Color("cddafa")        # 进阶档那排，解锁以后
const PAID := Color("ffe9cf")        # 进阶档那排还没解锁时：一层很浅的橙
const PALE_L := Color("dde6fc")      # 任务的票根、领过的行、空行
const PALE_T := Color("4d5a7d")      # 写在浅蓝上的次要字
const GONE := Color("8f97ad")        # 领过的
const RULE := Color("a8acb7")        # 格子之间的细线
const INK := Cap.INK
const INK_SUB := Color("585c67")     # 浅底上的次要字，最深的灰底上也有 4.5:1
const TXT_SUB := Color("a5a9b5")     # 黑底上的次要字
const TXT_OFF := Color("6d717d")
const ACC := VK.ACCENT
const ACC_L := Color("8fb2ff")       # 黑底上的蓝字
const HOT := Color("ff6b14")
const HOT_D := Color("e25204")       # 橙的暗面、按下
const HOT_L := Color("ff9a4d")       # 黑底上的橙字
const AMB := Color("ffa51f")         # 只用来印网点：印在橙和黄上
const GO := Color("ffd426")
const GO_D := Color("e6b800")        # 黄的暗面、按下
const GO_L := Color("ffb51c")        # 黄一呼一吸偏过去的那头
const WARN := GO                     # 提醒：黑底上用，只写字
## 底纹染什么颜色：浅底、领过的灰底、蓝底、黑底
const PRINT_L := Color(0.13, 0.16, 0.27, 0.075)
const PRINT_P := Color(0.12, 0.24, 0.62, 0.1)
const PRINT_G := Color(0.05, 0.06, 0.1, 0.1)
const PRINT_B := Color(1, 1, 1, 0.12)
const PRINT_D := Color(1, 1, 1, 0.07)


## 一块会画的东西：paint(pen, 尺寸, cell)。e = 条目，hits 点击范围（[编号, 矩形]，本地坐标）
class Cell:
	extends Control
	var paint: Callable
	var e: Variant = null
	var at := ""
	var i := -1
	var hits: Array = []
	var home := Vector2.ZERO
	var held := false            # 排着队还没轮到画
	# 动画只动这三个：挪多少、转多少、缩多少。直接写画布变换，不重画；
	# Control 自己的 rotation / scale 一动就整块重画（2026-12-29 实测 20 帧重画 19 次）。position 一直是终点，点哪儿都准
	var slip := Vector2.ZERO:
		set(v):
			slip = v
			pose()
	var turn := 0.0:
		set(v):
			turn = v
			pose()
	var zoom := Vector2.ONE:
		set(v):
			zoom = v
			pose()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## 绕 pivot_offset 转和缩
	func pose() -> void:
		var m := Transform2D(turn, zoom.max(Vector2(0.001, 0.001)), 0.0, Vector2.ZERO)
		m.origin = position + slip + pivot_offset - m.basis_xform(pivot_offset)
		RenderingServer.canvas_item_set_transform(get_canvas_item(), m)

	static var draws := 0        # 一共重画了几块，自检数停着时有没有白画

	func _draw() -> void:
		draws += 1
		hits.clear()
		var up := get_parent() as Cell
		if not held and (up == null or not up.held):
			var pen := HK.Pen.new()
			paint.call(pen, size, self)
			pen.flush(self)
		# 引擎每次重画前会把变换摆回去，动到一半的、还空着的都要再摆一次
		if slip != Vector2.ZERO or turn != 0.0 or zoom != Vector2.ONE:
			pose()


## 一页的内容区。页面负责收输入、发请求、放特效，这里只管自己那几块
class Section:
	extends Control
	var page: Node
	var cells: Array[Cell] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func add(paint: Callable, r: Rect2, to: Control = null) -> Cell:
		var c := Cell.new()
		c.paint = paint
		c.position = r.position
		c.home = r.position
		c.size = r.size
		(to if to != null else self).add_child(c)
		cells.append(c)
		return c

	## 进场，过 wait 秒开始。dir > 0 是从左边的页签切过来的
	func enter(_dir: int, _wait := 0.0) -> void:
		pass

	## 数据变了
	func sync(_old: Dictionary) -> void:
		redraw()

	func redraw() -> void:
		for c: Cell in cells:
			c.queue_redraw()

	## 点中了哪一项：[编号, 中心（本地坐标）]
	func hit(p: Vector2) -> Array:
		for i in range(cells.size() - 1, -1, -1):
			var c := cells[i]
			if not c.visible:
				continue
			var o := c.position + ((c.get_parent() as Control).position if c.get_parent() != self else Vector2.ZERO)
			for h: Array in c.hits:
				if (h[1] as Rect2).has_point(p - o):
					return [str(h[0]), o + (h[1] as Rect2).get_center()]
		return ["", Vector2.ZERO]

	## 手指按下来了，p 是本地坐标，id 是按在哪一项上
	func hold(_p: Vector2, _id: String) -> void:
		pass

	## 横着拖：返回 true 表示这一下归它管
	func drag(_p: Vector2, _dx: float) -> bool:
		return false

	func drop(_v: float) -> void:
		pass

	## key 那一项发出去了、有回音了：只重画写着「领取中」的那颗
	func busy(_key: String) -> void:
		pass

	## 往哪边都能拖的栏改写这两个；默认只认横拖。d 是这一帧挪了多少，v 是松手时每秒多少
	func pull(p: Vector2, d: Vector2) -> bool:
		return drag(p, d.x)

	func let_go(v: Vector2) -> void:
		drop(v.x)

	func wheel(_d: float) -> void:
		pass

	## 每帧：滚动的惯性这类。返回 true 表示还在动
	func tick(_dt: float) -> bool:
		return false

	## 这一栏要放到页面底下那条黑边上的按钮，从右往左：[编号, 字, 样子]，编号空着就是点不了
	func actions() -> Array:
		return []

	## 处理自己认得的编号，不认得返回 false 交给页面
	func tap(_id: String, _p: Vector2) -> bool:
		return false


static func flat(pen: HK.Pen, s: String, x: float, y: float, fs: int, col := Color.WHITE, align := 0, f: Font = null) -> float:
	return Cap.flat(pen, s, x, y, fs, col, align, f)


## 放不下就缩字号
static func fit(pen: HK.Pen, s: String, x: float, y: float, fs: int, w: float, col := Color.WHITE, align := 0, f: Font = null) -> float:
	var ft := f if f != null else Cap.font()
	return Cap.flat(pen, s, x, y, VK.fit_fs(ft, s, fs, w, 12), col, align, ft)


static func width(s: String, fs: int) -> float:
	return VK.text_w(Cap.font(), s, fs)


## 按宽断行：中文逐字断，标点不放行首
static func wrap(s: String, fs: int, w: float, most := 9) -> PackedStringArray:
	var out := PackedStringArray()
	for para in s.split("\n"):
		var line := ""
		for i in para.length():
			var ch := para[i]
			if line != "" and not ch in "，。、；：！？）」%" and width(line + ch, fs) > w:
				# 括号、加减号留在行尾，或者把一个数拆成两行都难看：这几个字跟着挪到下一行
				var to := line.length()
				while to > 0 and (line[to - 1] in "（「+−" or (ch in "0123456789." and line[to - 1] in "0123456789.")):
					to -= 1
				to = to if to > 0 else line.length()
				out.append(line.left(to))
				line = line.substr(to)
			line += ch
		out.append(line)
	if out.size() > most:
		out.resize(most)
		out[most - 1] = out[most - 1].left(-1) + "…"
	return out


static func icon(pen: HK.Pen, nm: String, c: Vector2, s: float, col: Color, cut: Color) -> void:
	Glyph.paint(pen, nm, c, s, col, cut)


## 小块的圆角：格子、票、牌子、名牌。大块纸面、整个中间那条用 SHEET。用户 2026-12-29：整体要带一点圆角，别太硬
const SOFT := 14.0
const SHEET := 26.0


## 带圆角的一块。只露出来的角才圆：贴着屏边、贴着另一块的那边给 0（左上、右上、右下、左下）
static func soft(pen: HK.Pen, r: Rect2, col: Color, rad := SOFT) -> void:
	pen.poly(Cap.rr(r, rad), col)


static func soft4(pen: HK.Pen, r: Rect2, col: Color, tl: float, tr: float, br: float, bl: float) -> void:
	pen.poly(Cap.rr4(r, tl, tr, br, bl), col)


## 直角的东西把一个角盖成圆的：at 是那个角，i 0 左上 1 右上 2 右下 3 左下，col 用外面那块的颜色
static func bite(pen: HK.Pen, at: Vector2, i: int, rad: float, col: Color) -> void:
	var o := at + Vector2(rad if i in [0, 3] else -rad, rad if i < 2 else -rad)
	var p := PackedVector2Array([at])
	for j in 9:
		p.append(o + Vector2.from_angle(PI + PI * 0.5 * (float(i) + float(j) / 8.0)) * rad)
	pen.poly(p, col)


## shape 露在 by 里的那部分：圆角格子上的斜角、色条要跟着圆角切
static func inside(shape: PackedVector2Array, by: PackedVector2Array) -> PackedVector2Array:
	var out := Geometry2D.intersect_polygons(shape, by)
	return out[0] if not out.is_empty() else PackedVector2Array()


## 斜切的牌子把尖角磨圆：任意凸多边形，每个角圆一点
static func ease_corners(p: PackedVector2Array, rad := SOFT) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		var a := p[(i + n - 1) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		var q := minf(rad, minf(a.distance_to(b), b.distance_to(c)) * 0.45)
		var s := b + (a - b).normalized() * q
		var e := b + (c - b).normalized() * q
		for j in 6:
			var t := float(j) / 5.0
			out.append(s.lerp(b, t).lerp(b.lerp(e, t), t))
	return out


## 平铺的一块，直角，给贴满边的大色块用；给了 low 就从上往下渐变
static func box(pen: HK.Pen, r: Rect2, col: Color, low := Color(0, 0, 0, 0)) -> void:
	pen.quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col, low if low.a > 0.0 else col)


## 把贴图铺满 r 要取原图的哪一块（归一化）。foc = 焦点
static func cover(t: Texture2D, r: Rect2, foc := Vector2(0.5, 0.5)) -> Rect2:
	if t == null:
		return Rect2(0, 0, 1, 1)
	var k := maxf(r.size.x / t.get_width(), r.size.y / t.get_height())
	var s := Vector2(r.size.x / (t.get_width() * k), r.size.y / (t.get_height() * k))
	return Rect2((Vector2.ONE - s) * foc, s)


## 圆角贴图，直接画到画布上；要盖在它上面的东西等它画完再 flush。沿边一圈渐隐，圆角不起锯齿
static func pic(ci: CanvasItem, r: Rect2, t: Texture2D, rad := 30.0, src := Rect2(0, 0, 1, 1), mod := Color.WHITE) -> void:
	var rim := Cap.rr(r.grow(-0.5), rad)
	var far := Transform2D(0.0, (r.size + Vector2.ONE) / (r.size - Vector2.ONE), 0.0, Vector2.ZERO).translated(r.get_center()) * (Transform2D(0.0, -r.get_center()) * rim)
	var n := rim.size()
	var pts := PackedVector2Array([r.get_center()])
	pts.append_array(rim)
	pts.append_array(far)
	var uv := PackedVector2Array()
	var cols := PackedColorArray()
	for i in pts.size():
		uv.append(src.position + (pts[i] - r.position) / r.size * src.size)
		cols.append(mod if i <= n else Color(mod, 0.0))
	var idx := PackedInt32Array()
	for i in n:
		var a := 1 + i
		var b := 1 + (i + 1) % n
		idx.append_array([0, a, b, a, a + n, b + n, a, b + n, b])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols, uv, PackedInt32Array(), PackedFloat32Array(), t.get_rid() if t != null else RID())


## 底纹：print.webp 里的一格摆在 at，只露 clip 里的那部分
static func stamp(pen: HK.Pen, nm: String, at: Rect2, clip: Rect2, col: Color) -> void:
	var t := MArt.sheet()
	var r := at.intersection(clip)
	if t == null or r.size.x < 1.0 or r.size.y < 1.0:
		return
	var src := MArt.print_at(nm)
	var k := src.size / at.size
	var a := AtlasTexture.new()
	a.atlas = t
	a.region = Rect2(src.position + (r.position - at.position) * k, r.size * k)
	pen.draw_texture_rect(a, r, false, col)


## 底纹：任意形状里露出来的一块贴图，直接画到画布上，先把底下的 flush 掉。src 是原图上的像素范围
static func cut(ci: CanvasItem, shape: PackedVector2Array, at: Rect2, t: Texture2D, src: Rect2, col: Color) -> void:
	if t == null:
		return
	var full := PackedVector2Array([at.position, Vector2(at.end.x, at.position.y), at.end, Vector2(at.position.x, at.end.y)])
	for p: PackedVector2Array in Geometry2D.intersect_polygons(shape, full):
		var uv := PackedVector2Array()
		for v in p:
			uv.append((src.position + (v - at.position) / at.size * src.size) / Vector2(t.get_size()))
		ci.draw_colored_polygon(p, col, uv, t)


## 直角的一块，给 cut 当形状
static func rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## 胶囊按钮。hot 橙底（解锁）/ go 黄底（领）/ main 蓝底 / line 黑底描边 / pay 黑底描边黄字 / light 白底 / off 点不了；
## 放在浅色上的：solid 黑底 / cash 黑底黄字（领）/ soft 灰底 / dead 点不了
static func btn(pen: HK.Pen, r: Rect2, s: String, fs: int, kind := "line", down := false) -> void:
	var c := r.get_center()
	var face := BLACK
	var ink := Color.WHITE
	match kind:
		"main":
			face = VK.ACCENT_D if down else ACC
		"hot":
			face = HOT_D if down else HOT
			ink = INK
		"go":
			face = GO_D if down else GO
			ink = INK
		"light":
			face = ROW_B if down else HEAD
			ink = INK
		"soft":
			face = RULE if down else ROW_B
			ink = INK
		"dead":
			face = ROW_A
			ink = GONE
		"off":
			ink = TXT_OFF
		_:
			face = Color("2c2f38") if down else BLACK
			if kind in ["pay", "cash"]:
				ink = GO
			elif kind == "top":
				ink = HOT_L
	if kind in ["line", "pay", "off", "top"]:
		pen.poly(Cap.rr(r, 999.0), Color("2e3347") if kind == "off" else (HOT if kind == "top" else WIRE))
		r = r.grow(-2.0)
	pen.poly(Cap.rr(r, 999.0), face)
	fit(pen, s, c.x, c.y, fs, r.size.x - 24.0, ink, 1)


## 斜着的圆角块：页签选中、标题条
static func tilt(r: Rect2, rad: float, lean := 0.2) -> PackedVector2Array:
	var out := Cap.rr(r, rad)
	var y := r.get_center().y
	for i in out.size():
		out[i].x += (y - out[i].y) * lean
	return out


## 套色：同一个形状先印一版 low 往 off 错开，再印正的
static func plate(pen: HK.Pen, shape: PackedVector2Array, face: Color, low: Color, off := Vector2(5.0, 5.0)) -> void:
	pen.poly(Transform2D(0.0, off) * shape, low)
	pen.poly(shape, face)


## 黑胶囊数量牌，c 是中心。k 给了就当进度：左边一截填色，做满了填黄、字换黑的
static func tag(pen: HK.Pen, c: Vector2, s: String, fs: int, k := 0.0, face := BLACK, w := 0.0) -> Rect2:
	var h := float(fs) + (8.0 if w <= 0.0 else 13.0)
	if w <= 0.0:
		w = maxf(width(s, fs) + h * 0.9, h * 1.5)
	var r := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	pen.poly(Cap.rr(r, 999.0), face)
	if k > 0.0:
		pen.poly(Cap.rr(Rect2(r.position, Vector2(maxf(w * minf(k, 1.0), h), h)), 999.0), GO if k >= 1.0 else ACC)
	flat(pen, s, c.x, c.y, fs, INK if k >= 1.0 else Color.WHITE, 1)
	return r


## 一排小圆点：票的撕口
static func dots(pen: HK.Pen, a: Vector2, b: Vector2, col: Color, gap := 11.0, r := 2.4) -> void:
	var n := maxi(roundi(a.distance_to(b) / gap), 1)
	for i in n:
		pen.circle(a.lerp(b, (float(i) + 0.5) / float(n)), r, col)


static func check(pen: HK.Pen, c: Vector2, r: float, col := VK.ACCENT, ring := Color.WHITE) -> void:
	pen.circle(c, r + 2.5, ring)
	pen.circle(c, r, col)
	Glyph.paint(pen, "check", c, r * 1.25, Color.WHITE, Color.WHITE)


## 小圆锁
static func lock(pen: HK.Pen, c: Vector2, r := 13.0) -> void:
	pen.circle(c, r + 1.5, Color(BLACK, 0.18))
	pen.circle(c, r, HEAD)
	Glyph.paint(pen, "lock", c, r * 1.25, INK, HEAD)


## 四角星光
static func glow(pen: HK.Pen, c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 8:
		p.append(c + Vector2.from_angle(TAU * float(i) / 8.0 - PI * 0.5) * (r if i % 2 == 0 else r * 0.26))
	pen.poly(p, col)


## 往哪边还有：黑圆片上一个白箭头
static func chevron(pen: HK.Pen, c: Vector2, dir: float, r := 21.0) -> void:
	pen.circle(c, r, Color(BLACK, 0.86))
	var h := r * 0.4
	pen.draw_polyline(PackedVector2Array([c + Vector2(-dir * h * 0.4, -h), c + Vector2(dir * h * 0.6, 0.0), c + Vector2(-dir * h * 0.4, h)]), Color.WHITE, 4.5)
