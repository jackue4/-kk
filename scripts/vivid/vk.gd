extends RefCounted
## 「晴空漫画」界面样式库（2026-12-08 全游戏界面换风格）。
## 用户原话：「现在整体的游戏风格ui都不好看……将现在游戏整体的界面风格改为这种二游，漫画风，轻松明亮，简约，高饱和，有设计感，艺术感的风格」，
## 参考图是 CITY SIGNAL 那套（白底 + 皇家蓝 / 亮粉 / 荧光黄绿三色、斜切平行四边形、黑底斜角题签、大号斜体数字、英文小字装饰、/// 斜杠）
## 和远光 84 的界面动效（荧光色块擦入、菱形大转场、大字逐个砸进来带描边残影、人物身后同心圆扩散）。
##
## 这一层只放「静的」东西：配色、字体、几何（平行四边形 / 切角）、画字、装饰（斜杠 / 十字 / 网点 / 三色块）、样式盒工厂。
## 会动的在 vk_fx.gd，按钮 vk_button.gd，图标 vk_icons.gd，进度条 slim_bar.gd（12-17 起，老的斜切 vk_bar.gd 删了），页签 vk_tabs.gd，页面底 vk_bg.gd；
## 老界面整身换皮用 vk_style.gd（亮，接口同 ui_style.gd）/ scripts/ink_style.gd（暗，原地换成新风格）/ vk_meta.gd（亮，接口同 ex/meta_kit.gd）。规范见 _tasks/vivid/STYLE.md。
## 规矩：
##   · 局外（菜单 / 全屏页）= 亮：白卡片 + 浅灰网格底 + 蓝块；字墨色。局内 HUD = 暗：深色斜切片 + 高饱和点色；字白。
##   · 颜色语义：蓝 = 结构 / 自己 / 主数据；粉 = 主操作 / 选中 / 敌方；黄绿 = 强调 / GO / 进度前沿；黄 = 奖励 / 星；青 = 好消息 / 完成；红 = 危险 / 掉血。
##   · 斜切统一 SKEW（约 12°），往右倾（像斜体字）。标题 / 数字 / 按钮字用得意黑（斜体粗），正文用粗黑体。
##   · 少写字，英文小字只当装饰（「REALM // 01」），不承载信息。
## 故意不写 class_name：const VK := preload("res://scripts/vivid/vk.gd")。

const UiStyle := preload("res://scripts/ui_style.gd")
const SkewBox := preload("res://scripts/vivid/skew_box.gd")

# ---------------------------------------------------------------- 配色
const BG := Color("eef1f7")             # 局外页面底（浅灰蓝）
const BG_DEEP := Color("dfe5ef")
const GRID := Color(0.17, 0.24, 0.45, 0.075)
const WHITE := Color(1, 1, 1)
const PAPER := Color("fbfcff")          # 卡片（比纯白略冷）
const INK := Color("161a26")            # 字 / 黑签 / 描边
const INK2 := Color("272d3f")
const SOFT := Color("5a6378")           # 次要字
const MUTE := Color("98a1b4")           # 英文小字 / 第三层
const LINE := Color("d3d9e5")           # 卡片里的细分隔线
const BLUE := Color("2f5bff")           # 皇家蓝（结构 / 自己 / 主数据）
const BLUE_D := Color("1c3bc2")
const BLUE_L := Color("dde6ff")
const SKY := Color("4fa8ff")
const PINK := Color("ff3d8e")           # 亮粉（主操作 / 选中 / 敌方）
const PINK_D := Color("cf1f69")
const PINK_L := Color("ffe1ef")
const LIME := Color("d4f53c")           # 荧光黄绿（强调 / GO / 进度前沿）
const LIME_D := Color("9ebf12")
const YELLOW := Color("ffd23c")         # 奖励 / 星 / 灵石
const ORANGE := Color("ff962a")
const TEAL := Color("17d7b6")           # 好消息 / 完成 / 回血
const RED := Color("ff3a4f")            # 危险 / 掉血
const VIOLET := Color("9a5cff")
const GLASS := Color(0.075, 0.085, 0.13, 0.86)   # 局内深色片
const GLASS_HI := Color(0.13, 0.15, 0.22, 0.92)

const SKEW := 0.21                      # 斜切：每往上 1 像素往右错 0.21 像素（约 12°）

## 物品品质（0 普通 … 4 传说；2026-12-10 装备系统起改名，原凡品 … 通天灵宝）：本色（描边 / 字）和淡色（卡底的渐变）
const Q_COL: Array[Color] = [Color("8f9ab0"), Color("22c57a"), Color("3a86ff"), Color("9a5cff"), Color("ff962a")]
const Q_NAME := ["普通", "精良", "稀有", "史诗", "传说"]

# ---------------------------------------------------------------- 字体
const TITLE_FILE := "res://assets/fonts/SmileySans-Oblique.subset.ttf"
static var _title: Font
static var _body: Font
static var _sb := {}


## 标题 / 数字 / 按钮字：得意黑（斜体粗）。缺字落到正文粗黑体上
static func title() -> Font:
	if _title != null:
		return _title
	_pf10d_hook()
	var f: FontFile = null
	if ResourceLoader.exists(TITLE_FILE):
		f = load(TITLE_FILE) as FontFile
	if f == null and not OS.has_feature("web"):
		var abs_path := ProjectSettings.globalize_path(TITLE_FILE)
		if FileAccess.file_exists(abs_path):
			f = FontFile.new()
			if f.load_dynamic_font(abs_path) != OK:
				f = null
	if f == null:
		_title = body()
		return _title
	if f.fallbacks.is_empty():
		var chain: Array[Font] = [body()]
		f.fallbacks = chain
	_title = f
	return _title


## 正文：粗黑体（桌面微软雅黑粗体，网页 / 手机随包 Noto Sans 加粗）
static func body() -> Font:
	if _body != null:
		return _body
	_pf10d_hook()
	if UiStyle.system_fonts():
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
		sf.font_weight = 700
		_body = sf
	else:
		var base := UiStyle.bundled(UiStyle.BODY_FILE)
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_embolden = 0.45
		_body = fv
	return _body


# ---------------------------------------------------------------- 字库（PF-10d：MSDF）
## PF-10d（2026-12-10，总表 M-06）：位图字体按「字号 × 描边 × 缩放倍率」各占一套字库贴图（字号 ≥ 65 一套 1024²，显存和内存各一份约 4 MB）。
## Label3D 和 ≥ BIG_FS 号的大字换成同一款字体的 MSDF 孪生体：一款字体只存一套 MSDF_SIZE 号的距离场，任意字号、任意描边都从它画。
## 小字（< BIG_FS 的 2D 界面字）不动：MSDF 没有 hinting，小字会发虚。字体文件和 .import 都不改。
##   · 孪生体和原字体共用同一份字体数据，后备链逐个换成孪生体；FontVariation（加粗等）照抄参数，字形、字宽、排版不变。
##   · 描边：2D 由引擎自己换算（位图描边半径 = outline_size / 4 像素，MSDF 按字号折到距离场里），最多 MSDF_RANGE / 2 − 1 个源像素。
##     Label3D 的 MSDF 描边不换算（outline_size 直接当距离场里的像素），挂上时按 outline_size × MSDF_SIZE / 4 / font_size 折回去（取整，误差 ≤ 0.5 源像素）。
##   · 接入：body() 第一次被调用时挂 SceneTree.node_added——新进树的 Label3D 当场换；Label 下一帧看字号，≥ BIG_FS 才换。
##     代码里直接画的大字走 text()（≥ BIG_FS 自动换）；dmg_pop.gd 大档飘字在它的 _style 里换。
##   · 命令行 --pf10d-baseline：全部不换，走原来的位图字库（对照用，_tasks/perf/pf10d_fonts.gd）。
const MSDF_SIZE := 48
const MSDF_RANGE := 16
const BIG_FS := 48               # 性能开发规范 §2.4：大字号（≥ 48）和 Label3D 用 MSDF
static var _msdf := {}           # 原字体 → 孪生体
static var _msdf_twins := {}     # 孪生体（以及本来就是 MSDF 的字体）→ true
static var _pf10d_on := -1       # -1 还没读命令行；0 关（--pf10d-baseline）；1 开
static var _pf10d_hooked := false
static var n_msdf_l3d := 0       # 换过的 Label3D 个数（探针读）
static var n_msdf_l2d := 0       # 换过的大字 Label 个数


static func pf10d_enabled() -> bool:
	if _pf10d_on < 0:
		_pf10d_on = 0 if OS.get_cmdline_user_args().has("--pf10d-baseline") else 1
	return _pf10d_on == 1


## f 的 MSDF 孪生体（同一字体数据、同样的加粗 / 后备链）。f 为空、本来就是 MSDF、或 --pf10d-baseline 时原样返回
static func msdf(f: Font) -> Font:
	if f == null or not pf10d_enabled() or _msdf_twins.has(f):
		return f
	var hit: Variant = _msdf.get(f)
	if hit != null:
		return hit as Font
	var t: Font = f
	if f is FontFile:
		var s := f as FontFile
		if not s.multichannel_signed_distance_field and not s.data.is_empty():
			var n := FontFile.new()
			n.data = s.data
			n.antialiasing = s.antialiasing
			n.disable_embedded_bitmaps = s.disable_embedded_bitmaps
			n.force_autohinter = s.force_autohinter
			n.hinting = s.hinting
			n.subpixel_positioning = s.subpixel_positioning
			n.keep_rounding_remainders = s.keep_rounding_remainders
			n.allow_system_fallback = s.allow_system_fallback
			n.modulate_color_glyphs = s.modulate_color_glyphs
			n.opentype_feature_overrides = s.opentype_feature_overrides
			n.multichannel_signed_distance_field = true
			n.msdf_pixel_range = MSDF_RANGE
			n.msdf_size = MSDF_SIZE
			t = n
	elif f is SystemFont:
		var s := f as SystemFont
		if not s.multichannel_signed_distance_field:
			var n := SystemFont.new()
			n.font_names = s.font_names
			n.font_weight = s.font_weight
			n.font_stretch = s.font_stretch
			n.font_italic = s.font_italic
			n.antialiasing = s.antialiasing
			n.disable_embedded_bitmaps = s.disable_embedded_bitmaps
			n.force_autohinter = s.force_autohinter
			n.hinting = s.hinting
			n.subpixel_positioning = s.subpixel_positioning
			n.keep_rounding_remainders = s.keep_rounding_remainders
			n.allow_system_fallback = s.allow_system_fallback
			n.modulate_color_glyphs = s.modulate_color_glyphs
			n.multichannel_signed_distance_field = true
			n.msdf_pixel_range = MSDF_RANGE
			n.msdf_size = MSDF_SIZE
			t = n
	elif f is FontVariation:
		var s := f as FontVariation
		var n := FontVariation.new()
		n.variation_opentype = s.variation_opentype
		n.variation_face_index = s.variation_face_index
		n.variation_embolden = s.variation_embolden
		n.variation_transform = s.variation_transform
		n.opentype_features = s.opentype_features
		n.baseline_offset = s.baseline_offset
		for k: int in [TextServer.SPACING_GLYPH, TextServer.SPACING_SPACE, TextServer.SPACING_TOP, TextServer.SPACING_BOTTOM]:
			n.set_spacing(k as TextServer.SpacingType, s.get_spacing(k as TextServer.SpacingType))
		t = n
	_msdf[f] = t
	_msdf_twins[t] = true
	if t != f:
		if f is FontVariation:
			(t as FontVariation).base_font = msdf((f as FontVariation).base_font)
		var chain: Array[Font] = []
		for fb: Font in f.fallbacks:
			chain.append(msdf(fb))
		t.fallbacks = chain
	return t


static func _pf10d_hook() -> void:
	if _pf10d_hooked or not pf10d_enabled():
		return
	_pf10d_hooked = true
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.node_added.is_connected(_pf10d_node_added):
		tree.node_added.connect(_pf10d_node_added)


static func _pf10d_node_added(n: Node) -> void:
	if n is Label3D:
		var l := n as Label3D
		if l.font == null or l.has_meta(&"pf10d"):
			return
		var t := msdf(l.font)
		if t == l.font:
			return
		l.set_meta(&"pf10d", true)
		if l.outline_size > 0 and l.font_size > 0:
			l.outline_size = maxi(1, roundi(float(l.outline_size) * float(MSDF_SIZE) / 4.0 / float(l.font_size)))
		l.font = t
		n_msdf_l3d += 1
	elif n is Label:
		_pf10d_label2d.call_deferred(n)


static func _pf10d_label2d(n: Variant) -> void:
	if not is_instance_valid(n):
		return
	var l := n as Label
	if l == null or not l.is_inside_tree() or l.has_meta(&"pf10d") or l.get_theme_font_size(&"font_size") < BIG_FS:
		return
	var f := l.get_theme_font(&"font")
	var t := msdf(f)
	l.set_meta(&"pf10d", true)
	if t != f:
		l.add_theme_font_override(&"font", t)
		n_msdf_l2d += 1


# ---------------------------------------------------------------- 颜色小工具
static func q_col(tier: int) -> Color:
	return Q_COL[clampi(tier, 0, Q_COL.size() - 1)]


## 品阶的淡色（卡底渐变的上端）
static func q_soft(tier: int) -> Color:
	return q_col(tier).lerp(WHITE, 0.72)


static func realm_col(realm: int) -> Color:
	var c: Color = Realm.LIST[clampi(realm, 0, Realm.LIST.size() - 1)]["col_b"]
	return Color.from_hsv(c.h, clampf(c.s * 1.05, 0.0, 1.0), clampf(maxf(c.v, 0.82), 0.0, 1.0))


static func alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


# ---------------------------------------------------------------- 几何
## 平行四边形（往右倾）：上边往右错 d、下边贴着 rect 左缘 —— 整块不出 rect
static func para(r: Rect2, k := SKEW) -> PackedVector2Array:
	var d := r.size.y * k
	if d > r.size.x:
		# 比斜切量还窄（血条前沿那种细线）：原来的四个点会交叉成「蝴蝶结」→ draw_colored_polygon 报 triangulation failed。改画一根同样斜度、宽 size.x 的细斜条
		return PackedVector2Array([r.position + Vector2(d, 0.0), r.position + Vector2(d + r.size.x, 0.0), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)])
	return PackedVector2Array([r.position + Vector2(d, 0.0), Vector2(r.end.x, r.position.y), Vector2(r.end.x - d, r.end.y), Vector2(r.position.x, r.end.y)])


## 平行四边形但两头只斜一边（left = 只有左边斜，右边是直的；用在贴着屏幕右缘的条）
static func para_side(r: Rect2, k := SKEW, left := true) -> PackedVector2Array:
	var d := r.size.y * k
	if left:
		return PackedVector2Array([r.position + Vector2(d, 0.0), Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - d, r.end.y), Vector2(r.position.x, r.end.y)])


## 切角矩形：tl / tr / br / bl 四个角各切掉多少（0 = 直角）
static func cut(r: Rect2, tl := 0.0, tr := 0.0, br := 0.0, bl := 0.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	var a := r.position
	var b := Vector2(r.end.x, r.position.y)
	var c := r.end
	var d := Vector2(r.position.x, r.end.y)
	if tl > 0.0:
		p.append(a + Vector2(0.0, tl))
		p.append(a + Vector2(tl, 0.0))
	else:
		p.append(a)
	if tr > 0.0:
		p.append(b - Vector2(tr, 0.0))
		p.append(b + Vector2(0.0, tr))
	else:
		p.append(b)
	if br > 0.0:
		p.append(c - Vector2(0.0, br))
		p.append(c - Vector2(br, 0.0))
	else:
		p.append(c)
	if bl > 0.0:
		p.append(d + Vector2(bl, 0.0))
		p.append(d - Vector2(0.0, bl))
	else:
		p.append(d)
	return p


static func shift(pts: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var o := PackedVector2Array()
	o.resize(pts.size())
	for i in pts.size():
		o[i] = pts[i] + off
	return o


## 多边形往里收 / 往外扩（凸多边形够用）
static func inset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var res := Geometry2D.offset_polygon(pts, -d, Geometry2D.JOIN_MITER)
	return res[0] if res.size() > 0 else pts


## 填一块多边形；aa = 边上补一圈抗锯齿细线
static func area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


static func fill(ci: CanvasItem, pts: PackedVector2Array, col: Color, aa := true) -> void:
	if pts.size() < 3 or col.a <= 0.0 or area(pts) < 0.25:
		return
	ci.draw_colored_polygon(pts, col)
	if aa:
		var lp := pts.duplicate()
		lp.append(pts[0])
		ci.draw_polyline(lp, col, 1.0, true)


static func outline(ci: CanvasItem, pts: PackedVector2Array, col: Color, w := 2.0) -> void:
	if pts.size() < 2 or col.a <= 0.0:
		return
	var lp := pts.duplicate()
	lp.append(pts[0])
	ci.draw_polyline(lp, col, w, true)


## 一块多边形和另一块的交集里填色（斜光扫过按钮、条里的高光）
static func fill_clip(ci: CanvasItem, pts: PackedVector2Array, clip: PackedVector2Array, col: Color) -> void:
	if area(pts) < 0.25 or area(clip) < 0.25:
		return
	for part: PackedVector2Array in Geometry2D.intersect_polygons(pts, clip):
		if part.size() >= 3 and area(part) >= 0.25:
			ci.draw_colored_polygon(part, col)


## 竖直渐变填一块多边形（上 a 下 b）
static func fill_vgrad(ci: CanvasItem, pts: PackedVector2Array, a: Color, b: Color) -> void:
	if pts.size() < 3:
		return
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var cols := PackedColorArray()
	cols.resize(pts.size())
	for i in pts.size():
		cols[i] = a.lerp(b, (pts[i].y - y0) / maxf(y1 - y0, 0.001))
	if pts.size() == 3 or pts.size() == 4:
		ci.draw_polygon(pts, cols)
	else:
		var tri := Geometry2D.triangulate_polygon(pts)
		for i in range(0, tri.size(), 3):
			ci.draw_polygon(PackedVector2Array([pts[tri[i]], pts[tri[i + 1]], pts[tri[i + 2]]]),
					PackedColorArray([cols[tri[i]], cols[tri[i + 1]], cols[tri[i + 2]]]))


## 横向渐变（左 a 右 b）
static func fill_hgrad(ci: CanvasItem, pts: PackedVector2Array, a: Color, b: Color) -> void:
	if pts.size() < 3:
		return
	var x0 := INF
	var x1 := -INF
	for p in pts:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
	var cols := PackedColorArray()
	cols.resize(pts.size())
	for i in pts.size():
		cols[i] = a.lerp(b, (pts[i].x - x0) / maxf(x1 - x0, 0.001))
	var tri := Geometry2D.triangulate_polygon(pts)
	for i in range(0, tri.size(), 3):
		ci.draw_polygon(PackedVector2Array([pts[tri[i]], pts[tri[i + 1]], pts[tri[i + 2]]]),
				PackedColorArray([cols[tri[i]], cols[tri[i + 1]], cols[tri[i + 2]]]))


# ---------------------------------------------------------------- 画字
## 字竖直居中在 y_mid；align 0 左（x = 左缘）/ 1 中（x = 中线）/ 2 右（x = 右缘）。ow > 0 先描一圈 oc。返回字宽
static func text(ci: CanvasItem, f: Font, s: String, x: float, y_mid: float, fs: int, col: Color, align := 0, ow := 0, oc := INK) -> float:
	if s == "" or f == null:
		return 0.0
	if fs >= BIG_FS:
		f = msdf(f)      # PF-10d：大字走 MSDF 孪生体（见「字库」一节）
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var px := x
	if align == 1:
		px = x - w * 0.5
	elif align == 2:
		px = x - w
	var base := y_mid + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
	if ow > 0:
		ci.draw_string_outline(f, Vector2(px, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, oc)
	ci.draw_string(f, Vector2(px, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w


static func text_w(f: Font, s: String, fs: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## 字太长时缩字号塞进 max_w（不小于 min_fs）
static func fit_fs(f: Font, s: String, fs: int, max_w: float, min_fs := 12) -> int:
	var k := fs
	while k > min_fs and text_w(f, s, k) > max_w:
		k -= 1
	return k


## 一个 Label（不挡点击）。heavy = 得意黑
static func label(s: String, fs: int, col := INK, heavy := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", title() if heavy else body())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 压在场景上的字：深色描边
static func outlined(l: Label, w := 6, oc := INK) -> Label:
	l.add_theme_color_override("font_outline_color", oc)
	l.add_theme_constant_override("outline_size", w)
	return l


static func para_label(s: String, fs: int, width: float, col := SOFT) -> Label:
	var l := label(s, fs, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_constant_override("line_spacing", 4)
	return l


# ---------------------------------------------------------------- 装饰
## 「///」斜杠：n 道，每道宽 w、高 h，颜色轮着用 cols
static func slashes(ci: CanvasItem, pos: Vector2, h: float, n := 3, cols: Array = [], w := 0.0, gap := 0.0) -> float:
	if cols.is_empty():
		cols = [PINK, YELLOW, BLUE]
	var ww := w if w > 0.0 else h * 0.22
	var gg := gap if gap > 0.0 else h * 0.18
	var x := pos.x
	for i in n:
		fill(ci, para(Rect2(Vector2(x, pos.y), Vector2(ww + h * 0.45, h)), 0.45), cols[i % cols.size()] as Color)
		x += ww + gg
	return x - pos.x + h * 0.45


## 「+」十字记号
static func cross(ci: CanvasItem, c: Vector2, s := 7.0, col := Color(INK, 0.25), w := 1.5) -> void:
	ci.draw_line(c - Vector2(s, 0.0), c + Vector2(s, 0.0), col, w, true)
	ci.draw_line(c - Vector2(0.0, s), c + Vector2(0.0, s), col, w, true)


## 网点（一片小圆点）
static func dots(ci: CanvasItem, r: Rect2, step := 14.0, rad := 1.6, col := Color(INK, 0.16)) -> void:
	var y := r.position.y
	var row := 0
	while y <= r.end.y:
		var x := r.position.x + (step * 0.5 if row % 2 == 1 else 0.0)
		while x <= r.end.x:
			ci.draw_circle(Vector2(x, y), rad, col)
			x += step
		y += step
		row += 1


## 渐隐网点（漫画半调）：越往 dir 方向点越大
static func halftone(ci: CanvasItem, r: Rect2, step: float, col: Color, from_right := true) -> void:
	var y := r.position.y + step * 0.5
	var row := 0
	while y < r.end.y:
		var x := r.position.x + step * 0.5 + (step * 0.5 if row % 2 == 1 else 0.0)
		while x < r.end.x:
			var u := (x - r.position.x) / maxf(r.size.x, 1.0)
			if not from_right:
				u = 1.0 - u
			var rad := step * 0.48 * clampf(u * u, 0.0, 1.0)
			if rad > 0.4:
				ci.draw_circle(Vector2(x, y), rad, col)
			x += step
		y += step
		row += 1


## 右下角那三枚小色块（蓝 / 粉 / 黄绿）
static func tri_squares(ci: CanvasItem, pos: Vector2, s := 12.0, gap := 6.0) -> void:
	var cols := [BLUE, PINK, LIME]
	for i in 3:
		fill(ci, para(Rect2(pos + Vector2((s * 1.6 + gap) * float(i), 0.0), Vector2(s * 1.6, s)), 0.25), cols[i] as Color)


## 一道细长线 + 一小段粗头（顶栏标题后面那条）
static func rule(ci: CanvasItem, a: Vector2, b: Vector2, col := Color(INK, 0.18), head := BLUE) -> void:
	ci.draw_line(a, b, col, 1.5, true)
	ci.draw_line(a, a + Vector2(46.0, 0.0), head, 4.0, true)


## 一枚小签（品阶 / 种类）：实心平行四边形 + 字
static func tag(ci: CanvasItem, pos: Vector2, s: String, bg: Color, fg := WHITE, fs := 16, h := 0.0) -> Vector2:
	var f := title()
	var hh := h if h > 0.0 else float(fs) + 10.0
	var w := text_w(f, s, fs) + hh * SKEW * 2.0 + 14.0
	var r := Rect2(pos, Vector2(w, hh))
	fill(ci, para(r), bg)
	text(ci, f, s, r.get_center().x, r.get_center().y, fs, fg, 1)
	return r.size


## 黑底斜角题签（「▌基础属性 //」）：返回占的宽度
static func head_tab(ci: CanvasItem, pos: Vector2, s: String, fs := 26, h := 46.0, bg := INK, fg := WHITE) -> float:
	var f := title()
	var w := text_w(f, s, fs) + 46.0
	var r := Rect2(pos, Vector2(w + h * SKEW, h))
	fill(ci, para_side(r, SKEW, false), bg)
	ci.draw_rect(Rect2(pos, Vector2(6.0, h)), BLUE)
	text(ci, f, s, pos.x + 22.0, pos.y + h * 0.5, fs, fg)
	var sx := r.end.x + 6.0
	fill(ci, para(Rect2(Vector2(sx, pos.y), Vector2(h * 0.22 + h * SKEW, h))), PINK)
	fill(ci, para(Rect2(Vector2(sx + h * 0.3, pos.y), Vector2(h * 0.14 + h * SKEW, h))), LIME)
	return r.size.x + h * 0.62


# ---------------------------------------------------------------- 卡片 / 面板
## 白卡片：硬投影（漫画感） + 可选左侧色条 / 切角 / 描边。opt 见 skew_box.gd 的字段（fill / line / line_w / skew / cut / cut_bl / shadow / shadow_off / stripe / stripe2）
static func card(ci: CanvasItem, r: Rect2, opt := {}) -> void:
	var sb := sbox(opt)
	sb.draw(ci.get_canvas_item(), r)


## 样式盒（Panel / PanelContainer / Button 的 theme override 用）。同一组参数缓存同一个对象，要改边距先 duplicate()
static func sbox(opt := {}) -> StyleBox:
	var key := str(opt)
	if _sb.has(key):
		return _sb[key]
	var s: StyleBox = SkewBox.new()
	for k: String in opt:
		if k == "margin":
			s.set_content_margin_all(float(opt[k]))
		elif k == "margin_h":
			s.content_margin_left = float(opt[k])
			s.content_margin_right = float(opt[k])
		elif k == "margin_v":
			s.content_margin_top = float(opt[k])
			s.content_margin_bottom = float(opt[k])
		else:
			s.set(k, opt[k])
	_sb[key] = s
	return s


## 常用的几种
static func sb_card(margin := 18.0) -> StyleBox:
	return sbox({"fill": PAPER, "shadow": Color(INK, 0.14), "shadow_off": Vector2(5, 6), "margin": margin})


static func sb_glass(margin := 12.0) -> StyleBox:
	return sbox({"fill": GLASS, "skew": SKEW * 0.5, "line": Color(1, 1, 1, 0.16), "line_w": 1.5, "margin": margin})


# ---------------------------------------------------------------- 数
static func fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if v < 0 else "") + s + out
