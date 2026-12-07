extends Control
## 上古传承 · 图鉴古卷的一页纸（2026-11-30）。2D：画进一只小离屏视口，当 3D 书页的贴图（scripts/inherit/codex_book.gd），只在内容变了时画一次。
## 最底下一层做旧宣纸（shaders/codex_paper.gdshader），上面这里画：文武栏版框、页眉（品阶章 + 卷名 + 已得几枚）、卡位、页码。
## 卡位两种：已得 = 一圈细金线的卡托（真卡是 3D 的，嵌在上面，这里不画卡）；未得 = 虚线框 + 这枚灵丹的淡墨剪影 + 名字。
## spec["kind"]：
##   page   一页卡（tier / side 0 左 1 右 / first 这一卷的第一页 / part 卷里第几页 / got / total / slots [{id, rect, owned, bound, new, big}] / no 页码）
##   title  扉页（书名）      toc  目录（rows [{tier, got, total, rect}]，点了跳过去）
##   filler 连翻时中间那几张（朱丝栏 + 一行行看不清的字）
##   tabs   品阶书签的图集（一阶一条：凡 → 神五条 + 帝阶一条；没有纸底；sel = 现在在哪一卷）
## 一页的逻辑尺寸固定 720 × 960（PW × PH），视口再按画质缩。故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const PW := 720.0
const PH := 960.0
const TAB_CELL := Vector2(240.0, 150.0)
const INK := Color(0.2, 0.125, 0.08)
const INK_DIM := Color(0.43, 0.33, 0.23)
const CINNABAR := Color(0.74, 0.17, 0.1)
const GOLD := Color(0.74, 0.55, 0.22)
## 各卷的墨色（版框 / 品阶章；印在纸上的颜色，比卡上的品阶色沉）
## （第 6 项 = 帝阶，2026-12-07：白金印在纸上不显，墨色用一道沉的「铂青」；章另画成白金底墨字 + 棱彩细线，见 _seal 的 apex）
const TIER_INK := [Color(0.34, 0.36, 0.4), Color(0.1, 0.42, 0.3), Color(0.12, 0.3, 0.6), Color(0.43, 0.2, 0.6), Color(0.76, 0.44, 0.07), Color(0.2, 0.25, 0.37)]
## 各卷纸的底色（乘到宣纸上）和洒金多少
const TIER_TONE := [Color(1.0, 1.0, 1.0), Color(0.985, 1.0, 0.985), Color(0.98, 0.99, 1.0), Color(0.992, 0.975, 1.0), Color(1.0, 0.985, 0.94), Color(0.978, 0.988, 1.0)]
const TIER_FLECK := [0.12, 0.2, 0.3, 0.7, 1.6, 0.9]
const TIER_TITLE := ["凡品", "灵品", "玄品", "天品", "神品", "帝品"]
## （用字都挑随包毛笔字体里有的：_tasks/codex3d/font_probe.gd 查）
const TIER_MOTTO := ["一草一木　皆有灵机", "灵光一点　照破山河", "玄之又玄　万法之门", "道自天来　不可轻传", "神物自藏　有缘者得", "帝临八荒　万法来朝"]
## 书签丝带的底色（比品阶色沉、偏丝绸）
const TAB_COL := [Color(0.42, 0.44, 0.5), Color(0.08, 0.46, 0.34), Color(0.11, 0.31, 0.66), Color(0.46, 0.2, 0.66), Color(0.78, 0.5, 0.1), Color(0.86, 0.87, 0.9)]
## 帝阶的「棱彩」：一道低饱和的 青 → 藤紫 → 绯 → 淡金（只当细线用：章的内线、目录进度、书签的边线；不闪、不动）
const PRISM := [Color(0.42, 0.78, 0.9), Color(0.66, 0.6, 0.94), Color(0.94, 0.56, 0.78), Color(0.95, 0.8, 0.52)]
const APEX_FACE := Color(0.93, 0.945, 0.97)      # 帝印 / 帝阶书签的白金底
const NUM := ["〇", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]

var spec := {}
var _paper: ColorRect
var _keep: Array = []            # 这一页画到的贴图（得有人拿着：画的命令只记编号，贴图没人引用就被放掉，画出来是一块白）
var _pm: ShaderMaterial


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(PW, PH)


## 纸底（kind = tabs 时不要）。挂在自己底下、画在自己前面（show_behind_parent）
func ensure_paper() -> void:
	if _paper != null:
		return
	_paper = ColorRect.new()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.size = Vector2(PW, PH)
	_paper.show_behind_parent = true
	_pm = ShaderMaterial.new()
	_pm.shader = load("res://shaders/codex_paper.gdshader") as Shader
	_pm.set_shader_parameter("noise_tex", load("res://fx/cine/cine_noise.png") as Texture2D)
	_paper.material = _pm
	add_child(_paper)


func set_spec(s: Dictionary) -> void:
	spec = s
	_keep.clear()
	var kind := str(s.get("kind", "page"))
	if kind != "tabs":
		ensure_paper()
		var tier := clampi(int(s.get("tier", 0)), 0, TIER_INK.size() - 1)
		var plain := kind != "page"
		_pm.set_shader_parameter("tone", Color(1, 1, 1) if plain else TIER_TONE[tier])
		_pm.set_shader_parameter("fleck", 0.35 if plain else float(TIER_FLECK[tier]))
		_pm.set_shader_parameter("seed", float(int(s.get("no", 0))) * 0.137 + 0.21)
		_pm.set_shader_parameter("spine_side", 1.0 if int(s.get("side", 1)) == 0 else 0.0)
	queue_redraw()


## 汉字数目（0..99）
static func cn(n: int) -> String:
	if n <= 10:
		return NUM[clampi(n, 0, 10)]
	if n < 20:
		return "十" + NUM[n - 10]
	var s: String = NUM[n / 10] + "十"
	if n % 10 != 0:
		s += NUM[n % 10]
	return s


func _draw() -> void:
	match str(spec.get("kind", "page")):
		"page":
			_draw_page()
		"title":
			_draw_title()
		"toc":
			_draw_toc()
		"filler":
			_draw_filler()
		"tabs":
			_draw_tabs()


# ====================================================================
# 小件
# ====================================================================

func _text(f: Font, p: Vector2, s: String, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(f, p, s, align, w, fs, col)


## 居中的一行（cx = 中心 x，y = 基线）
func _ctext(f: Font, cx: float, y: float, s: String, fs: int, col: Color) -> void:
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(cx - w * 0.5, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 竖着写的一列（x = 这一列的中心，y0 = 第一个字的顶）
func _vtext(f: Font, x: float, y0: float, s: String, fs: int, col: Color, gap := 1.06) -> void:
	var y := y0
	for i in s.length():
		var ch := s.substr(i, 1)
		if ch == "　" or ch == " ":
			y += float(fs) * 0.6
			continue
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(x - w * 0.5, y + f.get_ascent(fs)), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		y += float(fs) * gap


func _box(r: Rect2, bg: Color, rad: float, edge := Color(0, 0, 0, 0), ew := 0) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(int(rad))
	s.corner_detail = 8
	s.anti_aliasing = true
	if ew > 0:
		s.border_color = edge
		s.set_border_width_all(ew)
	draw_style_box(s, r)


## 一方印（实底阳文）：盖歪一点，四边留一道细白
## apex = 帝阶的章（2026-12-07）：白金底、墨字、外一道墨边、里一圈棱彩细线（别的品阶都是实色底 + 纸色字，帝阶反过来）
func _seal(c: Vector2, sz: float, txt: String, col: Color, rot := 0.0, fs := 0, apex := false) -> void:
	draw_set_transform(c, rot, Vector2.ONE)
	var r := Rect2(-sz * 0.5, -sz * 0.5, sz, sz)
	var paper := Color(1.0, 0.96, 0.88)
	if apex:
		_box(r.grow(1.0), Color(col, 0.2), sz * 0.16)
		_box(r, Color(APEX_FACE, 0.97), sz * 0.14, Color(col, 0.92), maxi(int(roundf(sz * 0.04)), 2))
		_prism_rect(r.grow(-sz * 0.105), maxf(sz * 0.026, 1.5), 0.85)
		paper = Color(col.darkened(0.25), 0.96)
	else:
		_box(r, Color(col, 0.94), sz * 0.14)
		draw_rect(r.grow(-sz * 0.07), Color(1.0, 0.95, 0.86, 0.5), false, maxf(sz * 0.022, 1.0))
	var f := UiStyle.brush()
	var n := txt.length()
	if n <= 1:
		var s1 := fs if fs > 0 else int(sz * 0.66)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s1).x
		draw_string(f, Vector2(-w * 0.5, f.get_ascent(s1) - f.get_height(s1) * 0.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, s1, paper)
	else:
		# 两个字：竖排
		var s2 := fs if fs > 0 else int(sz * 0.4)
		for i in mini(n, 2):
			var ch := txt.substr(i, 1)
			var w2 := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, s2).x
			var cy := (-0.22 + 0.44 * float(i)) * sz
			draw_string(f, Vector2(-w2 * 0.5, cy + f.get_ascent(s2) - f.get_height(s2) * 0.5), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, s2, paper)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 棱彩细线（帝阶专用）：沿一个框走一圈 / 沿一条线走一趟，颜色在 PRISM 四色之间慢慢过渡（顶点色，画一次，不动）
func _prism_rect(r: Rect2, w: float, a: float) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position])
	var cols := PackedColorArray([Color(PRISM[0], a), Color(PRISM[1], a), Color(PRISM[2], a), Color(PRISM[3], a), Color(PRISM[0], a)])
	draw_polyline_colors(pts, cols, w, true)


func _prism_line(a: Vector2, b: Vector2, w: float, al: float) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 4:
		pts.append(a.lerp(b, float(i) / 3.0))
		cols.append(Color(PRISM[i], al))
	draw_polyline_colors(pts, cols, w, true)


## 一朵淡墨祥云（几段卷起来的弧）
func _cloud(c: Vector2, k: float, col: Color) -> void:
	var w := maxf(2.2 * k, 1.2)
	draw_arc(c + Vector2(-34, 4) * k, 22.0 * k, PI * 0.55, PI * 2.05, 28, col, w, true)
	draw_arc(c + Vector2(-34, 4) * k, 11.0 * k, PI * 0.9, PI * 2.3, 20, col, w, true)
	draw_arc(c + Vector2(6, -8) * k, 30.0 * k, PI * 1.0, PI * 2.0, 30, col, w, true)
	draw_arc(c + Vector2(6, -8) * k, 15.0 * k, PI * 1.25, PI * 2.45, 22, col, w, true)
	draw_arc(c + Vector2(44, 6) * k, 20.0 * k, PI * 1.1, PI * 2.45, 26, col, w, true)
	draw_line(c + Vector2(-56, 26) * k, c + Vector2(96, 26) * k, col, w, true)
	draw_arc(c + Vector2(96, 16) * k, 10.0 * k, -PI * 0.5, PI * 0.5, 14, col, w, true)


## 版框：外粗内细两道线（文武栏）+ 四角各一小块回纹
func _frame(line: Color) -> Rect2:
	var fr := Rect2(30, 30, PW - 60, PH - 60)
	draw_rect(fr, Color(line, 0.82), false, 4.5)
	var inner := fr.grow(-10)
	draw_rect(inner, Color(line, 0.55), false, 1.5)
	for cx: float in [inner.position.x, inner.end.x]:
		for cy: float in [inner.position.y, inner.end.y]:
			var sx := 1.0 if cx < PW * 0.5 else -1.0
			var sy := 1.0 if cy < PH * 0.5 else -1.0
			var o := Vector2(cx, cy)
			var pts := PackedVector2Array([o + Vector2(sx * 8, sy * 30), o + Vector2(sx * 8, sy * 8), o + Vector2(sx * 30, sy * 8), o + Vector2(sx * 30, sy * 22), o + Vector2(sx * 18, sy * 22), o + Vector2(sx * 18, sy * 16)])
			draw_polyline(pts, Color(line, 0.62), 2.0, true)
	return inner


func _page_no(n: int, line: Color) -> void:
	var f := UiStyle.kai()
	var s := cn(n)
	_ctext(f, PW * 0.5, PH - 50.0, s, 22, Color(INK_DIM, 0.85))
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x * 0.5 + 14.0
	draw_line(Vector2(PW * 0.5 - w - 38.0, PH - 58.0), Vector2(PW * 0.5 - w, PH - 58.0), Color(line, 0.5), 1.5, true)
	draw_line(Vector2(PW * 0.5 + w, PH - 58.0), Vector2(PW * 0.5 + w + 38.0, PH - 58.0), Color(line, 0.5), 1.5, true)


# ====================================================================
# 一页卡
# ====================================================================

func _draw_page() -> void:
	var tier := clampi(int(spec.get("tier", 0)), 0, TIER_INK.size() - 1)
	var apex := tier > Defs.DRAW_TOP
	var side := int(spec.get("side", 1))
	var tc: Color = TIER_INK[tier]
	var line := INK.lerp(tc, 0.5)
	var inner := _frame(line)
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	var got := int(spec.get("got", 0))
	var total := int(spec.get("total", 0))
	# ---- 页眉：靠外沿一方品阶章，卷名，另一头是「已得」----
	var out_left := side == 0            # 左页的外沿在左边
	var hy := 86.0
	var seal_c := Vector2(inner.position.x + 62.0 if out_left else inner.end.x - 62.0, hy)
	if bool(spec.get("first", false)):
		_seal(seal_c, 76.0, str(Defs.TIERS[tier]["short"]), tc.darkened(0.12), -0.05 if out_left else 0.05, 0, apex)
		var title: String = TIER_TITLE[tier] + "传承"
		var tw := bf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
		var tx := seal_c.x + 56.0 if out_left else seal_c.x - 56.0 - tw
		_text(bf, Vector2(tx, hy + 18.0), title, 50, INK)
		var note := "已得 %d / %d" % [got, total]
		var nw := f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var nx := inner.end.x - 26.0 - nw if out_left else inner.position.x + 26.0
		_text(f, Vector2(nx, hy + 12.0), note, 26, Color(INK_DIM, 0.95))
		if total > 0 and got >= total:
			_seal(Vector2(nx + nw * 0.5, hy - 8.0) + Vector2(0, 0), 84.0, "圆满", CINNABAR, 0.16 if out_left else -0.16)
	else:
		_seal(seal_c + Vector2(-14.0 if out_left else 14.0, 0.0), 48.0, str(Defs.TIERS[tier]["short"]), tc.darkened(0.12), 0.04, 0, apex)
		var run: String = "%s · 其%s" % [TIER_TITLE[tier], cn(int(spec.get("part", 1)))]
		var rw := f.get_string_size(run, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		_text(f, Vector2(seal_c.x + 24.0 if out_left else seal_c.x - 24.0 - rw, hy + 10.0), run, 28, Color(INK, 0.9))
		var motto: String = TIER_MOTTO[tier]
		var mw := f.get_string_size(motto, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_text(f, Vector2(inner.end.x - 26.0 - mw if out_left else inner.position.x + 26.0, hy + 9.0), motto, 22, Color(INK_DIM, 0.7))
	draw_line(Vector2(inner.position.x + 18.0, 132.0), Vector2(inner.end.x - 18.0, 132.0), Color(line, 0.6), 1.5, true)
	draw_line(Vector2(inner.position.x + 18.0, 136.0), Vector2(inner.end.x - 18.0, 136.0), Color(line, 0.28), 1.0, true)
	if apex:
		_prism_line(Vector2(inner.position.x + 18.0, 140.5), Vector2(inner.end.x - 18.0, 140.5), 2.0, 0.6)      # 帝卷：页眉栏线底下多一道棱彩细线
	# ---- 卡位 ----
	var slots: Array = spec.get("slots", [])
	for sl: Dictionary in slots:
		_draw_slot(sl, tier, tc, line)
	# ---- 空着的地方：淡墨祥云 / 卷末小记 ----
	for d: Dictionary in spec.get("deco", []):
		var dc: Vector2 = d["at"]
		match str(d["kind"]):
			"cloud":
				_cloud(dc, float(d.get("k", 1.0)), Color(line, 0.2))
			"motto":
				var mt: String = TIER_MOTTO[tier]
				var mw := bf.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
				_ctext(bf, dc.x, dc.y, mt, 34, Color(INK, 0.55))
				draw_line(Vector2(dc.x - mw * 0.5 - 96.0, dc.y - 12.0), Vector2(dc.x - mw * 0.5 - 22.0, dc.y - 12.0), Color(line, 0.45), 1.5, true)
				draw_line(Vector2(dc.x + mw * 0.5 + 22.0, dc.y - 12.0), Vector2(dc.x + mw * 0.5 + 96.0, dc.y - 12.0), Color(line, 0.45), 1.5, true)
			"end":
				_cloud(dc + Vector2(0, -92), 1.25, Color(line, 0.22))
				_ctext(bf, dc.x, dc.y + 12.0, "%s · 卷终" % TIER_TITLE[tier], 38, Color(INK, 0.62))
				_ctext(f, dc.x, dc.y + 58.0, TIER_MOTTO[tier], 24, Color(INK_DIM, 0.75))
				_cloud(dc + Vector2(-20, 150), 1.0, Color(line, 0.16))
	_page_no(int(spec.get("no", 1)), line)


func _draw_slot(sl: Dictionary, tier: int, tc: Color, line: Color) -> void:
	var r: Rect2 = sl["rect"]
	var id := str(sl["id"])
	var f := UiStyle.kai()
	var cap_y := r.end.y + (40.0 if bool(sl.get("big", false)) else 34.0)
	var cx := r.get_center().x
	if bool(sl.get("owned", false)):
		# 卡托：纸上压下去的一块 + 一圈细金线，四角各一枚小金角
		var m := r.grow(10.0)
		_box(m, Color(0.3, 0.2, 0.1, 0.2), 18.0)
		_box(r.grow(3.0), Color(0.22, 0.14, 0.08, 0.3), 14.0)
		var gl := Color(GOLD.lerp(tc, 0.25), 0.9)
		_box(m.grow(4.0), Color(0, 0, 0, 0), 20.0, gl, 2)
		for kx: float in [-1.0, 1.0]:
			for ky: float in [-1.0, 1.0]:
				var o := m.get_center() + Vector2(kx * (m.size.x * 0.5 + 4.0), ky * (m.size.y * 0.5 + 4.0))
				draw_colored_polygon(PackedVector2Array([o, o + Vector2(-kx * 30.0, 0), o + Vector2(0, -ky * 30.0)]), Color(gl, 0.75))
		# 题签：类型 · 熟练（本命 / 新得各一枚小章）
		var cap := "%s · 熟练 %d" % [Defs.type_name(Defs.type_of(id)), Store.lv(id)]
		var cw := f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
		_text(f, Vector2(cx - cw * 0.5, cap_y), cap, 23, Color(INK, 0.86))
		if bool(sl.get("bound", false)):
			_seal(Vector2(cx - cw * 0.5 - 30.0, cap_y - 9.0), 40.0, "本命", CINNABAR, -0.1, 16)
		if bool(sl.get("new", false)):
			_seal(Vector2(cx + cw * 0.5 + 28.0, cap_y - 9.0), 34.0, "新", CINNABAR, 0.12)
	else:
		# 没得到的：虚线框 + 淡墨剪影 + 名字
		var col := Color(INK.lerp(tc, 0.35), 0.42)
		var rr := r.grow(4.0)
		var c0 := rr.position
		var c1 := rr.end
		draw_dashed_line(Vector2(c0.x + 14, c0.y), Vector2(c1.x - 14, c0.y), col, 2.0, 12.0, true, true)
		draw_dashed_line(Vector2(c0.x + 14, c1.y), Vector2(c1.x - 14, c1.y), col, 2.0, 12.0, true, true)
		draw_dashed_line(Vector2(c0.x, c0.y + 14), Vector2(c0.x, c1.y - 14), col, 2.0, 12.0, true, true)
		draw_dashed_line(Vector2(c1.x, c0.y + 14), Vector2(c1.x, c1.y - 14), col, 2.0, 12.0, true, true)
		draw_arc(c0 + Vector2(14, 14), 14.0, PI, PI * 1.5, 8, col, 2.0, true)
		draw_arc(Vector2(c1.x - 14, c0.y + 14), 14.0, PI * 1.5, TAU, 8, col, 2.0, true)
		draw_arc(c1 - Vector2(14, 14), 14.0, 0.0, PI * 0.5, 8, col, 2.0, true)
		draw_arc(Vector2(c0.x + 14, c1.y - 14), 14.0, PI * 0.5, PI, 8, col, 2.0, true)
		_box(r.grow(-6.0), Color(0.36, 0.26, 0.14, 0.055), 12.0)
		var ic := Defs.tex(id)
		if ic != null:
			_keep.append(ic)
			var isz := r.size.x * 0.66
			var ir := Rect2(r.get_center() - Vector2(isz, isz) * 0.5 + Vector2(0, -r.size.y * 0.05), Vector2(isz, isz))
			draw_texture_rect(ic, Rect2(ir.position + Vector2(3, 4), ir.size), false, Color(0.2, 0.12, 0.06, 0.07))
			draw_texture_rect(ic, ir, false, Color(0.17, 0.11, 0.07, 0.2))
		var nm := Defs.name_of(id)
		_ctext(f, cx, r.end.y - 30.0, "未 得", 22, Color(INK_DIM, 0.6))
		_ctext(f, cx, cap_y, nm, 24, Color(INK_DIM, 0.82))


# ====================================================================
# 扉页 / 目录 / 填充页 / 书签
# ====================================================================

func _draw_title() -> void:
	var line := INK.lerp(TIER_INK[4], 0.4)
	_frame(line)
	var bf := UiStyle.brush()
	var f := UiStyle.kai()
	# 题签：一条竖着的签条（朱砂边、米白底），上面书名
	var lab := Rect2(PW * 0.5 - 84.0, 150.0, 168.0, 560.0)
	_box(lab.grow(8.0), Color(0, 0, 0, 0), 6.0, Color(CINNABAR, 0.85), 3)
	_box(lab, Color(1.0, 0.97, 0.9, 0.5), 3.0, Color(CINNABAR, 0.5), 1)
	_vtext(bf, PW * 0.5, lab.position.y + 34.0, "上古传承录", 92, INK, 1.08)
	_seal(Vector2(lab.end.x - 6.0, lab.end.y + 2.0), 74.0, "藏", CINNABAR, 0.1)
	# 两侧小字题记
	_vtext(f, 132.0, 210.0, "天地有灵　万法归宗", 30, Color(INK_DIM, 0.85), 1.25)
	_vtext(f, PW - 132.0, 300.0, "得其一者　可见大道", 30, Color(INK_DIM, 0.85), 1.25)
	_cloud(Vector2(PW * 0.5 - 20.0, 800.0), 1.5, Color(line, 0.26))
	var got := int(spec.get("got", 0))
	var total := int(spec.get("total", 0))
	_ctext(f, PW * 0.5, 880.0, "已 集  %d / %d" % [got, total], 28, Color(INK, 0.8))


func _draw_toc() -> void:
	var line := INK.lerp(TIER_INK[4], 0.4)
	var inner := _frame(line)
	var bf := UiStyle.brush()
	var f := UiStyle.kai()
	_ctext(bf, PW * 0.5, 124.0, "目  录", 58, INK)
	draw_line(Vector2(inner.position.x + 60.0, 152.0), Vector2(inner.end.x - 60.0, 152.0), Color(line, 0.6), 1.5, true)
	for row: Dictionary in spec.get("rows", []):
		var r: Rect2 = row["rect"]
		var t := int(row["tier"])
		var tc: Color = TIER_INK[t]
		var got := int(row["got"])
		var total := int(row["total"])
		var cy := r.get_center().y
		_seal(Vector2(r.position.x + 44.0, cy), 70.0, str(Defs.TIERS[t]["short"]), tc.darkened(0.12), -0.04 + 0.03 * float(t % 3), 0, t > Defs.DRAW_TOP)
		_text(bf, Vector2(r.position.x + 100.0, cy + 6.0), TIER_TITLE[t] + "传承", 42, INK)
		var note := "%d / %d" % [got, total]
		var nw := f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		_text(f, Vector2(r.end.x - 8.0 - nw, cy + 2.0), note, 30, Color(INK, 0.9) if got > 0 else Color(INK_DIM, 0.8))
		# 进度：一道细墨线，已得的那一截描成品阶色
		var bx0 := r.position.x + 100.0
		var bx1 := r.end.x - 8.0
		var by := cy + 34.0
		draw_line(Vector2(bx0, by), Vector2(bx1, by), Color(line, 0.35), 2.0, true)
		if total > 0 and got > 0:
			if t > Defs.DRAW_TOP:
				_prism_line(Vector2(bx0, by), Vector2(lerpf(bx0, bx1, float(got) / float(total)), by), 5.0, 0.95)      # 帝阶：进度描成棱彩
			else:
				draw_line(Vector2(bx0, by), Vector2(lerpf(bx0, bx1, float(got) / float(total)), by), Color(tc, 0.95), 5.0, true)
		if total > 0 and got >= total:
			_seal(Vector2(r.end.x - 120.0, cy - 8.0), 56.0, "圆满", CINNABAR, 0.14, 21)
	_cloud(Vector2(PW * 0.5 - 20.0, 846.0), 1.2, Color(line, 0.22))
	_page_no(int(spec.get("no", 1)), line)


func _draw_filler() -> void:
	var line := INK.lerp(CINNABAR, 0.35)
	var inner := _frame(line)
	var rng := RandomNumberGenerator.new()
	rng.seed = 97 + int(spec.get("no", 0)) * 13
	var cols := 9
	var cw := (inner.size.x - 40.0) / float(cols)
	for i in cols + 1:
		var x := inner.position.x + 20.0 + cw * float(i)
		draw_line(Vector2(x, inner.position.y + 26.0), Vector2(x, inner.end.y - 26.0), Color(CINNABAR, 0.3), 1.5, true)
	for i in cols:
		var x2 := inner.position.x + 20.0 + cw * (float(i) + 0.5)
		var y := inner.position.y + 44.0
		var stop := inner.end.y - 50.0 - (rng.randf() * 320.0 if rng.randf() < 0.3 else 0.0)
		while y < stop:
			var h := rng.randf_range(18.0, 34.0)
			draw_rect(Rect2(x2 - rng.randf_range(11.0, 17.0), y, rng.randf_range(22.0, 34.0), h), Color(INK, rng.randf_range(0.2, 0.42)))
			y += h + rng.randf_range(8.0, 16.0)


## 品阶书签（图集：一条一格，从上到下 凡 → 神 → 帝）：丝带底色 + 金边 + 题字 + 已得数；右端（压在书页底下的那头）留白
## 帝阶那条（2026-12-07）：白金丝带、墨字，两道边线换成棱彩细线
func _draw_tabs() -> void:
	var bf := UiStyle.brush()
	var f := UiStyle.kai()
	var sel := int(spec.get("sel", -1))
	var rows: Array = spec.get("rows", [])
	for t in mini(Defs.TIERS.size(), TAB_COL.size()):
		var o := Vector2(0.0, TAB_CELL.y * float(t))
		var col: Color = TAB_COL[t]
		var on := t == sel
		var apex := t > Defs.DRAW_TOP
		var body := Rect2(o + Vector2(8, 10), TAB_CELL - Vector2(8, 20))
		# 丝带：左端是燕尾（两个尖），右端平
		var pts := PackedVector2Array([
			body.position + Vector2(0, 0), Vector2(body.end.x, body.position.y), body.end,
			Vector2(body.position.x, body.end.y), Vector2(body.position.x + 26.0, body.get_center().y)])
		draw_colored_polygon(pts, col.darkened(0.08) if not on else col.lightened(0.06))
		# 上亮下暗一点（丝的光）
		draw_colored_polygon(PackedVector2Array([body.position, Vector2(body.end.x, body.position.y), Vector2(body.end.x, body.position.y + 26.0), Vector2(body.position.x + 10.0, body.position.y + 26.0)]), Color(1, 1, 1, 0.1))
		draw_colored_polygon(PackedVector2Array([Vector2(body.position.x + 10.0, body.end.y - 26.0), Vector2(body.end.x, body.end.y - 26.0), body.end, Vector2(body.position.x, body.end.y)]), Color(0, 0, 0, 0.14))
		var gold := Color(0.96, 0.8, 0.44, 0.95 if on else 0.7)
		if apex:
			_prism_line(body.position + Vector2(6, 9), Vector2(body.end.x, body.position.y + 9), 3.0, 0.95 if on else 0.75)
			_prism_line(Vector2(body.end.x, body.end.y - 9), Vector2(body.position.x + 6, body.end.y - 9), 3.0, 0.95 if on else 0.75)
		else:
			draw_line(body.position + Vector2(6, 9), Vector2(body.end.x, body.position.y + 9), gold, 2.5, true)
			draw_line(Vector2(body.position.x + 6, body.end.y - 9), Vector2(body.end.x, body.end.y - 9), gold, 2.5, true)
		var g := str(Defs.TIERS[t]["short"])
		var gs := 84
		var gw := bf.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, gs).x
		var gp := Vector2(o.x + 44.0 + (86.0 - gw) * 0.5, o.y + TAB_CELL.y * 0.5 + bf.get_ascent(gs) - bf.get_height(gs) * 0.5)
		var ink_apex := Color(TIER_INK[mini(t, TIER_INK.size() - 1)].darkened(0.3), 0.96 if on else 0.84)      # 白金丝带上写墨字（别的几条是深色丝带 + 米白字）
		if apex:
			draw_string(bf, gp + Vector2(1, 2), g, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, Color(1, 1, 1, 0.6))
			draw_string(bf, gp, g, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, ink_apex)
		else:
			draw_string(bf, gp + Vector2(2, 3), g, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, Color(0, 0, 0, 0.35))
			draw_string(bf, gp, g, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, Color(1.0, 0.95, 0.82) if on else Color(1.0, 0.93, 0.8, 0.86))
		if t < rows.size():
			# 已得数只写在翻到的那一卷上（它探出来得多，写得下）：别的几条只露一小截，数会被书页切掉半个（2026-11-30 用户：「左侧的页签有穿帮」）
			if on:
				var note := "%d/%d" % [int(rows[t][0]), int(rows[t][1])]
				var nw := f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
				draw_string(f, Vector2(o.x + 140.0 + (72.0 - nw) * 0.5, o.y + TAB_CELL.y * 0.5 + 11.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ink_apex if apex else Color(1.0, 0.94, 0.8, 0.95))
			if bool(rows[t][2]):
				draw_circle(Vector2(o.x + 58.0, o.y + 30.0), 9.0, Color(1.0, 0.3, 0.22), true, -1.0, true)
