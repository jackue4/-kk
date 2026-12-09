extends Control
## 通用载入页（2026-12-03，用户：「现在进入法诀，启灵的界面，都会卡加载，需要加载的情况，我希望你跟图鉴界面一样，有一个loading的界面，避免卡顿」）。
## 2026-12-08 换成「晴空漫画」风格（规范 _tasks/vivid/STYLE.md；原来是图鉴同款星空 + 毛笔大字 + 一道细金线）：
##   · 浅灰蓝网格底（右上英文小字、稀疏「+」、左下 /// 和三色小块）
##   · 左边一大块斜切皇家蓝（墨蓝硬投影、斜纹慢慢滚、右下网点、大水印「LOADING」），题名得意黑大字（白字墨描边）+ 黑底斜角题签写副题
##   · 右下大号英文「LOADING」一个字母一个字母上下跳（波浪），后面三个粉点轮流亮
##   · 斜切分段进度条（墨描边、深槽、蓝色填充、黄绿前沿、扫光）+ 大号斜体百分比
##   · 左下一行小提示（墨签「TIP」+ 正文）
##   · 搭好了：整页像幕布一样往上收走（不做半透明淡出）
## 用法不变：var v := LoadVeil.make(page, "上古启灵", "引 星 入 界")   # 先盖上（页在后面一步步搭）
##       v.progress = 0..1                                       # 搭到哪了（显示的条会缓缓追过去）
##       v.finish()                                              # 搭好了：条走满、至少盖够 MIN_S 秒，再收走、自己删（发 gone）
##       v.covering()                                            # 还盖着（没开始收）
## 盖着的时候吃掉鼠标（底下的页还没好），树暂停也照走。网格底只画一次，每帧只重画前景（一个节点）。
## 故意不写 class_name：const LoadVeil := preload("res://scripts/load_veil.gd")。

signal gone

const SELF_PATH := "res://scripts/load_veil.gd"
const VK := preload("res://scripts/vivid/vk.gd")
const OKit := preload("res://scripts/vivid/overlay_kit.gd")
const MIN_S := 0.5          # 至少盖这么久（搭得快的机器上别一闪而过）
const FADE_S := 0.32
const TIP := "页面搭好就自动打开，稍等一下"

const LOGO := "res://assets/ui/app/logo.png"
var _logo: TextureRect
var title_text := ""
var sub_text := ""
var progress := 0.0

var _shown := 0.0
var _t := 0.0
var _done := false
var _fade := -1.0           # ≥ 0 = 在收走（已经走了几秒）
var _bgc: Control
var _fg: Control
var _tf: Font
var _bf: Font


static func make(parent: Node, title: String, sub: String) -> Control:
	var v: Control = (load(SELF_PATH) as GDScript).new()
	v.set("title_text", title)
	v.set("sub_text", sub)
	parent.add_child(v)
	return v


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tf = VK.title()
	_bf = VK.body()
	_bgc = _layer(_draw_bg)
	if ResourceLoader.exists(LOGO):
		# 2026-12-09 美术交的游戏 Logo（「超能学院」）：左上角，挂在背景层上（跟着幕布一起收走）
		_logo = TextureRect.new()
		_logo.texture = load(LOGO)
		_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bgc.add_child(_logo)
	_fg = _layer(_draw_fg)
	resized.connect(_layout)
	_layout()


func _layer(fn: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(fn)
	add_child(c)
	return c


func _layout() -> void:
	for c: Control in [_bgc, _fg]:
		c.position = Vector2.ZERO
		c.size = size
	if _logo != null:
		var lw := 300.0 * _k()
		_logo.position = Vector2(34.0, 18.0) * _k()
		_logo.size = Vector2(lw, lw * 0.4375)
	_bgc.queue_redraw()


func _k() -> float:
	return clampf(size.y / 900.0, 0.75, 1.6)


## 搭好了：条走满、盖够 MIN_S 秒后收走、自己删
func finish() -> void:
	_done = true


## 还盖着（没开始收）
func covering() -> bool:
	return _fade < 0.0


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	var want := 1.0 if _done else clampf(progress, 0.0, 0.97)
	_shown = move_toward(_shown, want, dt * (3.0 if _done else 1.6))
	_fg.queue_redraw()
	if _fade < 0.0:
		if _done and _t >= MIN_S and _shown >= 0.999:
			_fade = 0.0
			mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	_fade += dt
	# 幕布往上收：先慢后快
	var u := clampf(_fade / FADE_S, 0.0, 1.0)
	var e := u * u * u
	_bgc.position.y = -size.y * e
	_fg.position.y = -size.y * e
	if _fade >= FADE_S:
		gone.emit()
		queue_free()


# ---------------------------------------------------------------- 画

## 网格底（静的，只画一次）
func _draw_bg() -> void:
	var ci := _bgc
	var s := size
	var k := _k()
	ci.draw_rect(Rect2(Vector2.ZERO, s), VK.BG)
	VK.fill_vgrad(ci, PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0.0), Vector2(s.x, s.y * 0.5), Vector2(0.0, s.y * 0.5)]), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0))
	var g := 64.0 * k
	var x := 0.0
	while x < s.x:
		ci.draw_line(Vector2(x, 0.0), Vector2(x, s.y), VK.GRID, 1.0)
		x += g
	var y := 0.0
	while y < s.y:
		ci.draw_line(Vector2(0.0, y), Vector2(s.x, y), VK.GRID, 1.0)
		y += g
	var cx := g * 3.0
	var ix := 0
	while cx < s.x:
		var cy := g * (2.0 if ix % 2 == 0 else 5.0)
		while cy < s.y:
			VK.cross(ci, Vector2(cx, cy), 7.0 * k, Color(VK.INK, 0.2), 1.5)
			cy += g * 6.0
		cx += g * 5.0
		ix += 1
	VK.text(ci, _tf, "XIUXIAN // NOW LOADING", s.x - 40.0 * k, 34.0 * k, int(15.0 * k), Color(VK.INK, 0.35), 2)
	VK.slashes(ci, Vector2(40.0 * k, s.y - 56.0 * k), 26.0 * k, 3, [VK.BLUE, VK.BLUE, VK.BLUE])
	VK.tri_squares(ci, Vector2(130.0 * k, s.y - 48.0 * k), 10.0 * k)


func _block() -> Rect2:
	var s := size
	var k := _k()
	return Rect2(Vector2(-40.0 * k, s.y * 0.2), Vector2(s.x * 0.62 + 40.0 * k, s.y * 0.4))


func _draw_fg() -> void:
	var ci := _fg
	var s := size
	var k := _k()
	# ---- 左边蓝块：一进来从左边滑进（带回弹）
	var b := _block()
	var ein := OKit.out_back(clampf(_t / 0.36, 0.0, 1.0), 1.4)
	var dx := -(b.size.x + 80.0 * k) * (1.0 - ein)
	b.position.x += dx
	var d := b.size.y * VK.SKEW
	var pts := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), Vector2(b.end.x - d, b.end.y), Vector2(b.position.x, b.end.y)])
	VK.fill(ci, VK.shift(pts, Vector2(9.0, 11.0) * k), VK.BLUE_D)
	VK.fill_vgrad(ci, pts, Color("4d7bff"), VK.BLUE)
	OKit.stripes(ci, pts, b, 30.0 * k, _t * 36.0 * k, Color(1, 1, 1, 0.07), 2.0 * k)
	VK.halftone(ci, Rect2(b.position + Vector2(b.size.x * 0.55, b.size.y * 0.35), Vector2(b.size.x * 0.4, b.size.y * 0.65)), 15.0 * k, Color(1, 1, 1, 0.12))
	VK.text(ci, _tf, "LOADING", b.position.x + 70.0 * k, b.end.y - b.size.y * 0.24, int(b.size.y * 0.42), Color(1, 1, 1, 0.1))
	# 右缘粉 + 黄绿两道
	VK.fill(ci, PackedVector2Array([Vector2(b.end.x + 8.0 * k, b.position.y), Vector2(b.end.x + 24.0 * k, b.position.y),
			Vector2(b.end.x + 24.0 * k - d, b.end.y), Vector2(b.end.x + 8.0 * k - d, b.end.y)]), VK.PINK)
	VK.fill(ci, PackedVector2Array([Vector2(b.end.x + 30.0 * k, b.position.y), Vector2(b.end.x + 37.0 * k, b.position.y),
			Vector2(b.end.x + 37.0 * k - d * 0.4, b.position.y + b.size.y * 0.4), Vector2(b.end.x + 30.0 * k - d * 0.4, b.position.y + b.size.y * 0.4)]), VK.LIME)
	# 题签（副题）+ 题名大字
	var tx := b.position.x + 120.0 * k
	if sub_text != "":
		VK.head_tab(ci, Vector2(tx, b.position.y + 30.0 * k), sub_text, int(24.0 * k), 44.0 * k)
	var title := title_text.replace(" ", "")
	VK.text(ci, _tf, title, tx + 6.0 * k, b.get_center().y + 22.0 * k, int(minf(110.0 * k, b.size.y * 0.36)), VK.WHITE, 0, int(12.0 * k), VK.INK)
	VK.text(ci, _tf, "STAGE // %s" % ("READY" if _done else "BUILDING"), tx + 8.0 * k, b.end.y - 30.0 * k, int(16.0 * k), Color(1, 1, 1, 0.65))
	# ---- 右下：大号「LOADING」字母波浪跳 + 三个粉点
	var lfs := int(84.0 * k)
	var word := "LOADING"
	var ww := VK.text_w(_tf, word, lfs)
	var rx := s.x - 70.0 * k
	var ly := b.end.y + 92.0 * k
	var dots_w := 70.0 * k
	var x := rx - dots_w - ww
	for i in word.length():
		var ch := word.substr(i, 1)
		var cw := VK.text_w(_tf, ch, lfs)
		var ph := fmod(_t * 1.6 - float(i) * 0.09, 1.0)
		var hop := -18.0 * k * sin(clampf(ph / 0.25, 0.0, 1.0) * PI)
		VK.text(ci, _tf, ch, x + 5.0 * k, ly + hop + 6.0 * k, lfs, Color(VK.BLUE, 0.9))
		VK.text(ci, _tf, ch, x, ly + hop, lfs, VK.INK)
		x += cw
	for j in 3:
		var on := int(floorf(_t * 3.0)) % 3 == j
		var dp := Vector2(rx - dots_w + 12.0 * k + float(j) * 21.0 * k, ly + 22.0 * k)
		VK.fill(ci, VK.para(Rect2(dp - Vector2(7.0, 7.0) * k, Vector2(14.0, 14.0) * k)), VK.PINK if on else Color(VK.INK, 0.25))
	# ---- 进度条 + 百分比
	var bw := minf(560.0 * k, s.x * 0.42)
	var br := Rect2(Vector2(rx - bw, ly + 62.0 * k), Vector2(bw, 30.0 * k))
	_bar(ci, br, _shown)
	VK.text(ci, _tf, "%d%%" % int(roundf(_shown * 100.0)), br.position.x - 22.0 * k, br.get_center().y - 2.0 * k, int(44.0 * k), VK.INK, 2)
	# ---- 左下：小提示
	var tp := Vector2(200.0 * k, s.y - 52.0 * k)
	var tg := VK.tag(ci, tp - Vector2(0.0, 15.0 * k), "TIP", VK.INK, VK.LIME, int(16.0 * k), 30.0 * k)
	VK.text(ci, _bf, TIP, tp.x + tg.x + 12.0 * k, tp.y, int(21.0 * k), VK.SOFT)


## 斜切分段条：墨描边 + 深槽 + 蓝色填充（上亮下暗）+ 高光 + 扫光 + 黄绿前沿 + 分格
func _bar(ci: CanvasItem, r: Rect2, kk: float) -> void:
	var k := _k()
	var outer := VK.para(r)
	VK.fill(ci, VK.shift(outer, Vector2(5.0, 6.0) * k), Color(VK.INK, 0.16))
	VK.fill(ci, outer, VK.INK)
	var ew := maxf(3.0 * k, 2.0)
	var ir := r.grow(-ew)
	ir.position.x += ew * VK.SKEW * 0.5
	var inner := VK.para(ir)
	VK.fill(ci, inner, Color("2a3150"), false)
	kk = clampf(kk, 0.0, 1.0)
	if kk > 0.002:
		var fp := _span(ir, 0.0, kk)
		VK.fill(ci, fp, VK.BLUE, false)
		VK.fill_clip(ci, VK.para(Rect2(ir.position - Vector2(ir.size.y * VK.SKEW * 0.5, 0.0), Vector2(ir.size.x + ir.size.y, ir.size.y * 0.48))), fp, VK.BLUE.lightened(0.3))
		var sx := fmod(_t * 0.9, 1.6) * (ir.size.x + 80.0) - 40.0 + ir.position.x
		var g := PackedVector2Array([Vector2(sx, ir.end.y), Vector2(sx + ir.size.y * 0.8, ir.position.y), Vector2(sx + ir.size.y * 0.8 + 14.0 * k, ir.position.y), Vector2(sx + 14.0 * k, ir.end.y)])
		VK.fill_clip(ci, g, fp, Color(1, 1, 1, 0.26))
		if kk < 0.998:
			var tw := clampf(ir.size.y * 0.3, 2.0, 7.0) / maxf(ir.size.x, 1.0)
			VK.fill(ci, _span(ir, maxf(kk - tw, 0.0), kk), VK.LIME, false)
	for i in range(1, 10):
		var sp := _span(ir, float(i) / 10.0, float(i) / 10.0)
		ci.draw_line(sp[0], sp[3], Color(VK.INK, 0.55), maxf(2.0 * k, 1.0), true)


static func _span(r: Rect2, a: float, b: float) -> PackedVector2Array:
	var d := r.size.y * VK.SKEW
	var w := r.size.x - d
	var xa := r.position.x + w * a
	var xb := r.position.x + w * b
	return PackedVector2Array([Vector2(xa + d, r.position.y), Vector2(xb + d, r.position.y), Vector2(xb, r.end.y), Vector2(xa, r.end.y)])
