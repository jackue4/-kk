extends SceneTree
## 法诀 · 功法图标「代码画」（2026-12-02，用户：「试一试代码绘制」）：把四类功法画成 256² 透明底 PNG，存到 assets/fajue/drops/<id>.png，
## 大世界地上的图标、拾取卡片、顶部获得、结算都从那儿拿（fj_world.tex）。
##   法术 = 一块方玉牌（本色渐变 + 斜面高光 + 里面一道剑锋 / 一簇冰晶 + 大字）
##   修饰 = 一枚圆钱（按类别镶色的厚边 + 八颗钉 + 黑漆钱面 + 金字）
##   心法 = 一方六角玉印（本色 + 内圈金线 + 角上小点 + 大字）
##   残谱 = 半卷残破的古卷（木轴 + 撕开的边 + 墨行 + 一方朱印，印上是神通名的头一个字）
## 字用随包的马善政毛笔字体（OFL），不依赖本机字体。先画 512² 再缩到 256²（边缘干净）。
## 用法（要真窗口，不能 --headless）：python -I _tasks/trailer/run_hidden.py . <日志> -s res://_tasks/fajue/icons/bake_icons.gd
## 只出总览不覆盖：加 `-- --sheet-only`。总览图 _tasks/fajue/icons/sheet.png。

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")

const S := 512
const OUT := 256
const DIR := "res://assets/fajue/drops/"
const GOLD := Color(0.957, 0.769, 0.408)
## 修饰按类别镶色（同法诀页托盘 fj_page.CAT）
const CAT := {
	"tri": Color(1.0, 0.82, 0.42), "twin": Color(1.0, 0.82, 0.42), "giant": Color(1.0, 0.82, 0.42),
	"seek": Color(0.5, 0.92, 0.76), "pierce": Color(0.5, 0.92, 0.76), "boomer": Color(0.5, 0.92, 0.76),
	"swift": Color(0.5, 0.92, 0.76), "orbit": Color(0.5, 0.92, 0.76), "sky": Color(0.5, 0.92, 0.76),
	"linger": Color(1.0, 0.5, 0.38), "burst": Color(1.0, 0.5, 0.38), "focus": Color(0.72, 0.82, 1.0),
	"temper": Color(1.0, 0.82, 0.42), "dense": Color(1.0, 0.82, 0.42), "extend": Color(1.0, 0.82, 0.42),
	"bounce": Color(0.5, 0.92, 0.76), "drift": Color(0.5, 0.92, 0.76), "blink": Color(0.5, 0.92, 0.76),
	"thread": Color(0.78, 0.64, 1.0), "thunder": Color(0.78, 0.64, 1.0), "rime": Color(0.5, 0.88, 1.0),
	"venom": Color(0.6, 1.0, 0.4), "flame": Color(1.0, 0.5, 0.26),
}

var vp: SubViewport
var cv: Control
var font: Font
var job := {}     # 正在画的：{k, id}


func _init() -> void:
	font = load("res://assets/fonts/MaShanZheng-Regular.subset.ttf") as Font
	vp = SubViewport.new()
	vp.size = Vector2i(S, S)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_2d = Viewport.MSAA_4X
	cv = Control.new()
	cv.size = Vector2(S, S)
	cv.draw.connect(_paint)
	vp.add_child(cv)
	root.add_child(vp)
	_run.call_deferred()


func _run() -> void:
	var sheet_only := OS.get_cmdline_user_args().has("--sheet-only")
	var jobs: Array = []
	for id: String in FjDefs.SPELL_ORDER:
		jobs.append({"k": "spell", "id": id})
	for id: String in FjDefs.MOD_ALL:
		jobs.append({"k": "mod", "id": id})
	for id: String in FjRules.ORDER:
		jobs.append({"k": "xinfa", "id": id})
	for id: String in FjArts.ORDER:
		jobs.append({"k": "hint", "id": id})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var imgs: Array = []
	for j: Dictionary in jobs:
		job = j
		cv.queue_redraw()
		for i in 3:
			await process_frame
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(OUT, OUT, Image.INTERPOLATE_LANCZOS)
		imgs.append(img)
		if not sheet_only:
			img.save_png(DIR + str(j["id"]) + ".png")
	# 总览：每行 8 个，深浅两种底各一半看看
	var cols := 9
	var rows := int(ceil(float(imgs.size()) / float(cols)))
	var cell := 140
	var sh := Image.create(cols * cell, rows * cell, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		var x := (i % cols) * cell
		var y := (i / cols) * cell
		var bg := Color(0.16, 0.17, 0.2) if (i / cols) % 2 == 0 else Color(0.62, 0.66, 0.6)
		sh.fill_rect(Rect2i(x, y, cell, cell), bg)
		var small: Image = (imgs[i] as Image).duplicate()
		small.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		sh.blend_rect(small, Rect2i(0, 0, 128, 128), Vector2i(x + 6, y + 6))
	sh.save_png("res://_tasks/fajue/icons/sheet.png")
	print("[bake] %d 张 → %s%s" % [imgs.size(), DIR, "（只出总览）" if sheet_only else ""])
	quit(0)


# ------------------------------------------------------------------ 画

func _paint() -> void:
	var k := str(job.get("k", ""))
	var id := str(job.get("id", ""))
	match k:
		"spell":
			_spell(id)
		"mod":
			_mod(id)
		"xinfa":
			_xinfa(id)
		"hint":
			_hint(id)


func _c() -> Vector2:
	return Vector2(S, S) * 0.5


## 软影子：几层越来越大越来越淡的形状
func _shadow(pts: PackedVector2Array, off: Vector2, layers := 6) -> void:
	var c := _c()
	for i in layers:
		var g := 1.0 + 0.025 * float(i)
		var q := PackedVector2Array()
		for p in pts:
			q.append(c + (p - c) * g + off)
		cv.draw_colored_polygon(q, Color(0, 0, 0, 0.09))


func _rrect(c: Vector2, half: float, r: float, seg := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cs := [Vector2(half - r, -half + r), Vector2(half - r, half - r), Vector2(-half + r, half - r), Vector2(-half + r, -half + r)]
	var a0 := [-PI * 0.5, 0.0, PI * 0.5, PI]
	for q in 4:
		for s in seg + 1:
			var a := float(a0[q]) + PI * 0.5 * float(s) / float(seg)
			pts.append(c + (cs[q] as Vector2) + Vector2(cos(a), sin(a)) * r)
	return pts


func _circle(c: Vector2, r: float, n := 96) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


func _hexp(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 6:
		var a := TAU * float(k) / 6.0 + PI / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## 竖直渐变填充（上 top 下 bot）
func _grad_fill(pts: PackedVector2Array, top: Color, bot: Color) -> void:
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bot, (p.y - y0) / maxf(y1 - y0, 1.0)))
	cv.draw_polygon(pts, cols)


## 斜面描边：左上亮、右下暗（每段按法线朝向取色）
func _bevel(pts: PackedVector2Array, w: float, lit: Color, shade: Color) -> void:
	var n := pts.size()
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= float(n)
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var nrm := ((a + b) * 0.5 - c).normalized()
		var t := clampf(0.5 - 0.5 * nrm.dot(Vector2(0.7, 0.7).normalized()), 0.0, 1.0)
		cv.draw_line(a, b, shade.lerp(lit, t), w, true)


func _glyph(g: String, c: Vector2, fs: int, col: Color, ol: Color, olw: int) -> void:
	var ts := font.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	var p := c + Vector2(-ts.x * 0.5, (asc - desc) * 0.5)
	if olw > 0:
		cv.draw_string_outline(font, p, g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, olw, ol)
	cv.draw_string(font, p, g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 左上一道斜着的柔光（玉 / 漆面的反光）
func _sheen(c: Vector2, r: float, a: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-r * 0.78, -r * 0.2), c + Vector2(-r * 0.2, -r * 0.8), c + Vector2(r * 0.05, -r * 0.74),
			c + Vector2(-r * 0.72, -r * 0.0)])
	cv.draw_colored_polygon(pts, Color(1, 1, 1, a))


# ---------- 法术：方玉牌 ----------

func _spell(id: String) -> void:
	var inf: Dictionary = FjDefs.SPELLS[id]
	var col: Color = inf["col"]
	var dark: Color = inf["dark"]
	var hi: Color = inf["hi"]
	var c := _c() + Vector2(0, -6)
	var half := 186.0
	var body := _rrect(c, half, 62.0)
	_shadow(body, Vector2(0, 16))
	# 外框（厚边）+ 里面一块略小的玉面
	_grad_fill(body, col.lerp(hi, 0.25), col.darkened(0.45))
	var face := _rrect(c, half - 22.0, 46.0)
	_grad_fill(face, dark.lerp(col, 0.42), dark.lerp(col, 0.12))
	_bevel(body, 8.0, hi.lerp(col, 0.3), dark)
	_bevel(face, 5.0, dark, col.lerp(hi, 0.45))
	# 纹样
	if id == "sword":
		var d := Vector2(1, -1).normalized()
		var nrm := Vector2(d.y, -d.x)
		var tip := c + d * 150.0
		var base := c - d * 70.0
		var blade := PackedVector2Array([tip, base + nrm * 22.0, base - nrm * 22.0])
		cv.draw_colored_polygon(blade, Color(hi, 0.24))
		cv.draw_line(tip, base, Color(hi, 0.35), 4.0, true)
		cv.draw_line(base + nrm * 52.0, base - nrm * 52.0, Color(col.lightened(0.4), 0.4), 14.0, true)       # 剑格
		cv.draw_line(base, base - d * 70.0, Color(col.lightened(0.2), 0.35), 16.0, true)                      # 剑柄
	else:
		for s: Array in [[Vector2(-10, -8), 132.0, 40.0, -0.18], [Vector2(-74, 52), 86.0, 30.0, -0.7], [Vector2(70, 58), 92.0, 30.0, 0.55]]:
			var cc: Vector2 = c + (s[0] as Vector2)
			var ln := float(s[1])
			var wd := float(s[2])
			var rot := float(s[3])
			var up := Vector2(sin(rot), -cos(rot))
			var sd := Vector2(-up.y, up.x)
			var cr := PackedVector2Array([cc + up * ln, cc + sd * wd, cc - up * ln * 0.35, cc - sd * wd])
			cv.draw_colored_polygon(cr, Color(hi, 0.2))
			cv.draw_line(cc + up * ln, cc - up * ln * 0.35, Color(hi, 0.3), 3.0, true)
	_sheen(c, half - 22.0, 0.1)
	_glyph(str(inf["glyph"]), c + Vector2(0, 6), 230, hi, dark.darkened(0.4), 22)


# ---------- 修饰：圆钱 ----------

func _mod(id: String) -> void:
	var col: Color = CAT.get(id, GOLD)
	var inf: Dictionary = FjDefs.MODS[id]
	var c := _c() + Vector2(0, -6)
	var r := 200.0
	var outer := _circle(c, r)
	_shadow(outer, Vector2(0, 16))
	_grad_fill(outer, col.lerp(Color.WHITE, 0.2), col.darkened(0.5))
	_bevel(outer, 7.0, col.lerp(Color.WHITE, 0.55), col.darkened(0.7))
	# 钱面：黑漆
	var face := _circle(c, r - 34.0)
	_grad_fill(face, Color(0.16, 0.13, 0.12), Color(0.05, 0.04, 0.04))
	_bevel(face, 5.0, Color(0.02, 0.02, 0.02), col.lerp(Color.WHITE, 0.3))
	# 八颗钉
	for i in 8:
		var a := TAU * float(i) / 8.0 + PI / 8.0
		var p := c + Vector2(cos(a), sin(a)) * (r - 17.0)
		cv.draw_circle(p, 8.5, col.darkened(0.55), true, -1.0, true)
		cv.draw_circle(p + Vector2(-2, -2), 5.5, col.lerp(Color.WHITE, 0.6), true, -1.0, true)
	# 内圈金线 + 四个小方块（方孔钱的意思）
	cv.draw_arc(c, r - 62.0, 0.0, TAU, 96, Color(GOLD, 0.32), 3.0, true)
	for i in 4:
		var a := TAU * float(i) / 4.0
		var p := c + Vector2(cos(a), sin(a)) * (r - 62.0)
		var q := _rrect(p, 9.0, 2.0, 2)
		cv.draw_colored_polygon(q, Color(col, 0.85))
	_sheen(c, r - 34.0, 0.06)
	_glyph(str(inf["glyph"]), c + Vector2(0, 4), 196, GOLD.lerp(col, 0.35).lightened(0.18), Color(0.03, 0.02, 0.02), 14)


# ---------- 心法：六角玉印 ----------

func _xinfa(id: String) -> void:
	var inf: Dictionary = FjRules.XINFA[id]
	var col: Color = inf["col"]
	var c := _c() + Vector2(0, -4)
	var r := 214.0
	var outer := _hexp(c, r)
	_shadow(outer, Vector2(0, 16))
	_grad_fill(outer, col.lerp(Color.WHITE, 0.25), col.darkened(0.5))
	_bevel(outer, 7.0, col.lerp(Color.WHITE, 0.6), col.darkened(0.75))
	var face := _hexp(c, r - 30.0)
	_grad_fill(face, Color(0.08, 0.09, 0.13).lerp(col, 0.3), Color(0.04, 0.05, 0.08).lerp(col, 0.1))
	_bevel(face, 4.0, Color(0.02, 0.02, 0.03), col.lerp(Color.WHITE, 0.4))
	var inner := _hexp(c, r - 60.0)
	inner.append(inner[0])
	cv.draw_polyline(inner, Color(GOLD, 0.4), 3.0, true)
	for p in _hexp(c, r - 45.0):
		cv.draw_circle(p, 6.0, Color(GOLD, 0.6), true, -1.0, true)
	_sheen(c, r - 30.0, 0.07)
	_glyph(str(inf["glyph"]), c + Vector2(0, 4), 200, col.lightened(0.45), col.darkened(0.8), 16)


# ---------- 神通残谱：半卷残破的古卷 ----------

func _hint(id: String) -> void:
	var nm := FjArts.name_of(id)
	var c := _c()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var x0 := 108.0
	var x1 := 446.0
	var y0 := 104.0
	var y1 := 398.0
	# 纸：右边撕开的毛边
	var paper := PackedVector2Array([Vector2(x0, y0), Vector2(x1 - 20.0, y0 + 6.0)])
	var n := 14
	for i in range(1, n):
		var t := float(i) / float(n)
		paper.append(Vector2(x1 - 28.0 + rng.randf_range(-22.0, 18.0), lerpf(y0 + 6.0, y1 - 8.0, t)))
	paper.append(Vector2(x1 - 34.0, y1 - 8.0))
	paper.append(Vector2(x0, y1))
	_shadow(paper, Vector2(0, 14))
	_grad_fill(paper, Color(0.96, 0.9, 0.76), Color(0.82, 0.72, 0.54))
	# 旧渍
	for i in 5:
		var p := Vector2(rng.randf_range(x0 + 60.0, x1 - 80.0), rng.randf_range(y0 + 30.0, y1 - 30.0))
		cv.draw_circle(p, rng.randf_range(18.0, 40.0), Color(0.55, 0.4, 0.22, 0.07), true, -1.0, true)
	# 墨行（竖排，几行字迹，越往右越残）
	for col_i in 5:
		var x := x0 + 92.0 + 46.0 * float(col_i)
		var yy := y0 + 34.0
		while yy < y1 - 40.0:
			var len := rng.randf_range(14.0, 30.0)
			if rng.randf() < 0.82 - 0.1 * float(col_i):
				cv.draw_line(Vector2(x, yy), Vector2(x + rng.randf_range(-3.0, 3.0), yy + len), Color(0.15, 0.1, 0.07, 0.62), rng.randf_range(5.0, 9.0), true)
			yy += len + rng.randf_range(8.0, 16.0)
	# 左边木轴
	var ax := x0 - 4.0
	var axis := _rrect(Vector2(ax, (y0 + y1) * 0.5), 1.0, 1.0, 1)
	axis = PackedVector2Array([Vector2(ax - 26.0, y0 - 28.0), Vector2(ax + 26.0, y0 - 28.0), Vector2(ax + 26.0, y1 + 28.0), Vector2(ax - 26.0, y1 + 28.0)])
	var ac := PackedColorArray([Color(0.42, 0.24, 0.12), Color(0.24, 0.12, 0.06), Color(0.24, 0.12, 0.06), Color(0.42, 0.24, 0.12)])
	cv.draw_polygon(axis, ac)
	cv.draw_line(Vector2(ax - 12.0, y0 - 24.0), Vector2(ax - 12.0, y1 + 24.0), Color(0.75, 0.5, 0.3, 0.5), 6.0, true)
	for yc: float in [y0 - 34.0, y1 + 34.0]:
		var cap := _rrect(Vector2(ax, yc), 34.0, 10.0, 3)
		var cap2 := PackedVector2Array()
		for p in cap:
			cap2.append(Vector2(p.x, yc + (p.y - yc) * 0.42))
		_grad_fill(cap2, GOLD.lerp(Color.WHITE, 0.2), GOLD.darkened(0.45))
	# 朱印：神通名的头一个字
	var sc := Vector2(x1 - 110.0, y1 - 92.0)
	var seal := _rrect(sc, 58.0, 10.0, 3)
	cv.draw_colored_polygon(seal, Color(0.78, 0.13, 0.1, 0.92))
	var seal_in := _rrect(sc, 48.0, 6.0, 3)
	seal_in.append(seal_in[0])
	cv.draw_polyline(seal_in, Color(1.0, 0.9, 0.82, 0.8), 3.0, true)
	_glyph(nm.substr(0, 1), sc + Vector2(0, 3), 84, Color(1.0, 0.94, 0.88), Color(0, 0, 0, 0), 0)
	# 右上角一个「谱」字（小，墨色）
	_glyph("谱", Vector2(x0 + 50.0, y0 + 62.0), 74, Color(0.2, 0.12, 0.08, 0.8), Color(0, 0, 0, 0), 0)
