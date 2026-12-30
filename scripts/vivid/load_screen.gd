extends Control
## 关卡载入页（2026-12-17）：所有进图 / 换场的盖场都画这一张，替换掉 12-14 的「超能跃迁」数据隧道（transit_scene.gd，已删）。
## 负责人：「游戏关卡的加载 loading 改一下，参考图一的加载页面，截一些游戏中比较好看的关卡画面作为背景，右侧是一些游戏设定的讲解，
##   右下角展示关卡加载的进度」「处于加载的时候，我不希望还有卡顿的表现」。
##
## 画面（参考图的构图，内容是我们自己的）：
##   · 整屏一张关卡截图（cover 铺满，不动——载入时主线程一帧能卡一两百毫秒，会动的东西一卡就露馅，所以画面本身是静的）
##   · 右边约三分之一压一片暗色，左缘软渐变；栏里：淡淡的大字 INFO 水印 → 「词条」→ 几段讲解
##   · 右下角：学院 Logo 小标 + 大号百分比 + 一根细进度线；栏左下：图名 / 英文名
## 会动的只有百分比（按真实时间追目标值，卡过一帧接着追，不跳回）和 Logo 小标轻轻呼吸，卡住时看起来只是数字慢了一点。
##
## 用法：
##   setup(level_id)      挑一张背景、一条讲解（每次进图随机）；没登记的图用涩谷的
##   target = 0..1        真实进度（调用方给；给负数 = 不知道，自己按时间往 0.9 慢慢爬）
##   cap = 0..1           这一段做完时到哪：数字在 target 和 cap 之间按时间慢慢爬
##   cover_a = 0..1       盖了多少（整页的不透明度）
##   content_k = 0..1     背景 + 讲解显不显（0 = 只是一块黑，短换场用）
##   release()            揭开后放掉背景图（1280×720 一张，别常驻）
##   prime()              盖着黑场的时候（开机预热 / 从关卡回学院）先把下一次要用的背景读进来、字形画一遍：
##                        第一次读图 + 第一次画这些字各要卡一帧几百毫秒（PC 实测 579 ms / 112 ms），放在进图盖场淡入那一帧就露馅
## 故意不写 class_name：const LoadScreen := preload("res://scripts/vivid/load_screen.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const UiStyleLib := preload("res://scripts/ui_style.gd")
const LoadData := preload("res://scripts/vivid/load_screen_data.gd")
const LOGO := "res://assets/ui/app/logo.png"
const SHIELD := Rect2(30, 74, 124, 186)       # logo.png 里左边那枚盾牌（800×350 图里的像素区）
const PANEL := Color(0.028, 0.03, 0.038)

var target := -1.0
var cap := -1.0               # target 之上能按时间自己爬到哪（一段很长、进度给不细时数字别停住）；负数 = 不爬
var cover_a := 0.0
var content_k := 0.0
var shown := 0.0              # 屏幕上的百分比（0..1）

var _bg: Texture2D
var _logo: Texture2D
var _term := ""
var _name := ""
var _en := ""
var _body: Label
var _fake_t := 0.0
var _clock := 0.0
var _last_us := 0
static var _font_body: Font     # 共用：每张载入页各建一个 SystemFont 的话，字形缓存各算各的，预热白做
var _prime_n := 0             # 还要用几乎透明的笔画几帧完整内容（把字形 / 贴图上传压在黑场底下做完）
# 传送门与盖场页可能重叠。每个实际展示者只占一次，旧页不能清掉新一轮的共享图。
var _owned_generation := -1
static var _pick_generation := 0
static var _pick_users := 0

## 下一次进图用的背景 / 讲解：所有载入页实例共用（传送门转场那张和 main 盖场那张显同一张图，也只读一张）
static var _pick_key := ""
static var _pick_bg: Texture2D
static var _pick_tip: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_font_override("font", _regular())
	_body.add_theme_color_override("font_color", Color(0.80, 0.82, 0.86))
	add_child(_body)
	_last_us = Time.get_ticks_usec()
	resized.connect(_layout)


## 正文用常规字重（VK.body() 是粗黑体，大段讲解太重）
static func _regular() -> Font:
	if _font_body != null:
		return _font_body
	if UiStyleLib.system_fonts():
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
		sf.font_weight = 400
		_font_body = sf
	else:
		_font_body = UiStyleLib.bundled(UiStyleLib.BODY_FILE)
	if _font_body == null:
		_font_body = VK.body()
	return _font_body


## 挑一张背景、一条讲解放进共享那份（已经挑好的同一张图不重挑）
static func _pick(level_id: String) -> void:
	var e := LoadData.entry(level_id)
	var key := str(e.get("name", ""))
	if key == _pick_key and _pick_key != "":
		return
	_pick_generation += 1
	_pick_users = 0
	_pick_key = key
	_pick_bg = null
	_pick_tip = []
	var bgs: Array = e.get("bg", [])
	var tips: Array = e.get("tips", [])
	if not bgs.is_empty():
		var p := LoadData.DIR + str(bgs[randi() % bgs.size()])
		if ResourceLoader.exists(p):
			_pick_bg = load(p) as Texture2D
	if not tips.is_empty():
		_pick_tip = tips[randi() % tips.size()]


func _ensure_logo() -> void:
	if _logo == null and ResourceLoader.exists(LOGO):
		_logo = load(LOGO) as Texture2D


func setup(level_id: String) -> void:
	var e := LoadData.entry(level_id)
	_name = str(e.get("name", ""))
	_en = str(e.get("en", ""))
	_pick(level_id)
	if _owned_generation != _pick_generation:
		_owned_generation = _pick_generation
		_pick_users += 1
	_bg = _pick_bg
	_ensure_logo()
	_term = ""
	_body.text = ""
	if _pick_tip.size() >= 2:
		_term = str(_pick_tip[0])
		_body.text = str(_pick_tip[1])
	target = -1.0
	cap = -1.0
	shown = 0.0
	_fake_t = 0.0
	_prime_n = 0
	_layout()
	queue_redraw()


## 盖着黑场时调：先挑好下一次的背景 / 讲解（读图），再用几乎透明的笔把整页画两帧（字形、贴图在这时候建好）
func prime(level_id := "city") -> void:
	_pick(level_id)
	_ensure_logo()
	var e := LoadData.entry(level_id)
	_name = str(e.get("name", ""))
	_en = str(e.get("en", ""))
	if _pick_tip.size() >= 2 and _body.text == "":
		_term = str(_pick_tip[0])
		_body.text = str(_pick_tip[1])
	_prime_n = 2
	queue_redraw()


func primed() -> bool:
	return _pick_key != "" and _prime_n <= 0


# 预热只准备下一次展示，不占在用名额。取消时也归还当前页，避免持图直到下一次进不同地图。
func _exit_tree() -> void:
	release()


func release() -> void:
	_bg = null
	if _owned_generation == _pick_generation:
		_pick_users -= 1
		if _pick_users == 0:
			_pick_key = ""
			_pick_bg = null
			_pick_tip = []
	_owned_generation = -1
	if is_inside_tree():
		queue_redraw()


func _k() -> float:
	return size.y / 900.0


## 右侧栏的左缘（暗色从这里起实）
func _panel_x() -> float:
	return size.x - maxf(size.x * 0.36, 560.0 * _k())


func _layout() -> void:
	if _body == null:
		return
	var k := _k()
	var px := _panel_x()
	_body.add_theme_font_size_override("font_size", maxi(12, int(round(19.0 * k))))
	_body.add_theme_constant_override("line_spacing", int(round(9.0 * k)))
	_body.position = Vector2(px + 52.0 * k, 238.0 * k)
	_body.size = Vector2(size.x - px - 104.0 * k, size.y * 0.5)


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.25)
	_last_us = us
	_clock += minf(dt, 0.05)
	var goal := target
	if goal < 0.0:
		# 不知道进度：按时间往 0.9 爬（越往后越慢）
		_fake_t += dt
		goal = 0.9 * (1.0 - exp(-_fake_t / 3.5))
	elif cap > goal and shown >= goal - 0.002:
		# 这一段还没做完：在 target 和 cap 之间慢慢爬（每秒走剩下的一成多，永远到不了 cap）
		shown = minf(shown + (cap - shown) * (1.0 - exp(-dt / 6.0)), cap - 0.001)
	goal = clampf(goal, 0.0, 1.0)
	if goal > shown:
		# 追目标：每秒最多 0.8，卡过一帧接着追（一帧最多跳 0.2）；离得近了放慢
		shown = minf(goal, shown + maxf((goal - shown) * 4.0, 0.12) * dt)
	_body.modulate.a = clampf(cover_a * content_k, 0.0, 1.0)
	_body.visible = _body.modulate.a > 0.01
	if _prime_n > 0 and _body.text != "":
		_body.modulate.a = maxf(_body.modulate.a, 0.004)
		_body.visible = true
	queue_redraw()


func _draw() -> void:
	var a := clampf(cover_a, 0.0, 1.0)
	var w := size.x
	var h := size.y
	var k := _k()
	if _prime_n > 0:
		# 预热：整页用几乎看不见的笔画一遍（压在黑场里，看不出来）
		_prime_n -= 1
		_draw_content(w, h, k, 0.004, _pick_bg)
		_draw_progress(w, h, k, 0.004)
		if _prime_n == 0 and _bg == null:
			_body.text = ""
	if a <= 0.002:
		return
	var ck := clampf(content_k, 0.0, 1.0) * a
	draw_rect(Rect2(Vector2.ZERO, size), Color(PANEL, a))
	if ck > 0.002:
		_draw_content(w, h, k, ck, _bg)
	_draw_progress(w, h, k, a)


func _draw_content(w: float, h: float, k: float, ck: float, bg: Texture2D) -> void:
	# 背景：cover 铺满
	if bg != null:
		var ts := bg.get_size()
		var s := maxf(w / ts.x, h / ts.y)
		var ds := ts * s
		draw_texture_rect(bg, Rect2(Vector2((w - ds.x) * 0.5, (h - ds.y) * 0.5), ds), false, Color(1, 1, 1, ck))
	# 右侧暗栏：左缘一段软渐变（三段，避免一条硬边）
	var px := _panel_x()
	var g0 := px - w * 0.20
	var g1 := px + 40.0 * k
	var c0 := Color(PANEL, 0.0)
	var c1 := Color(PANEL, 0.62 * ck)
	var c2 := Color(PANEL, 0.93 * ck)
	var gm := (g0 + g1) * 0.5
	draw_polygon(PackedVector2Array([Vector2(g0, 0), Vector2(gm, 0), Vector2(gm, h), Vector2(g0, h)]), PackedColorArray([c0, c1, c1, c0]))
	draw_polygon(PackedVector2Array([Vector2(gm, 0), Vector2(g1, 0), Vector2(g1, h), Vector2(gm, h)]), PackedColorArray([c1, c2, c2, c1]))
	draw_rect(Rect2(g1, 0.0, w - g1 + 1.0, h), c2)
	# 底边压暗一点（左下不至于太亮，和右栏接得上）
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.78), Vector2(w, h * 0.78), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color(PANEL, 0.0), Color(PANEL, 0.0), Color(PANEL, 0.55 * ck), Color(PANEL, 0.55 * ck)]))
	var x0 := px + 52.0 * k
	var tf := VK.title()
	var bf := VK.body()
	# 水印大字 INFO + 一小截实块（参考图左上那种淡淡的标头）
	draw_string(tf, Vector2(x0 - 6.0 * k, 128.0 * k), "INFO", HORIZONTAL_ALIGNMENT_LEFT, -1, int(104.0 * k), Color(1, 1, 1, 0.065 * ck))
	draw_rect(Rect2(x0 + 268.0 * k, 92.0 * k, 46.0 * k, 9.0 * k), Color(1, 1, 1, 0.06 * ck))
	draw_rect(Rect2(x0 + 320.0 * k, 92.0 * k, 12.0 * k, 9.0 * k), Color(1, 1, 1, 0.06 * ck))
	# 词条
	if _term != "":
		draw_string(bf, Vector2(x0, 172.0 * k), "「%s」" % _term, HORIZONTAL_ALIGNMENT_LEFT, -1, int(31.0 * k), Color(1, 1, 1, ck))
		draw_rect(Rect2(x0 + 4.0 * k, 200.0 * k, w - x0 - 56.0 * k, maxf(1.0, 1.0 * k)), Color(1, 1, 1, 0.12 * ck))
		draw_rect(Rect2(x0 + 4.0 * k, 199.0 * k, 36.0 * k, maxf(2.0, 3.0 * k)), Color(VK.PINK, 0.9 * ck))
	# 栏左下：图名 / 英文名
	if _name != "":
		draw_string(bf, Vector2(x0, h - 66.0 * k), _name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * k), Color(1, 1, 1, 0.9 * ck))
		draw_string(tf, Vector2(x0, h - 40.0 * k), _en, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15.0 * k), Color(1, 1, 1, 0.38 * ck))


## 右下角：Logo 盾牌小标 + 百分比 + 细进度线（content 关着时也画，短换场里能看到在读）
func _draw_progress(w: float, h: float, k: float, a: float) -> void:
	var tf := VK.title()
	var pct := "%d%%" % int(floor(shown * 100.0 + 0.0001))
	var fs := int(40.0 * k)
	var rx := w - 56.0 * k
	var by := h - 44.0 * k
	draw_string(tf, Vector2(rx - VK.text_w(tf, pct, fs), by), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
	# 进度线：百分比左边一截，从盾牌右边到数字左边
	var lw := 150.0 * k
	var lx1 := rx - VK.text_w(tf, "100%", fs) - 18.0 * k
	var lx0 := lx1 - lw
	var ly := by - 12.0 * k
	draw_rect(Rect2(lx0, ly, lw, maxf(2.0, 2.0 * k)), Color(1, 1, 1, 0.16 * a))
	draw_rect(Rect2(lx0, ly, lw * shown, maxf(2.0, 2.0 * k)), Color(1, 1, 1, 0.9 * a))
	draw_string(tf, Vector2(lx0, ly - 10.0 * k), "LOADING", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13.0 * k), Color(1, 1, 1, 0.42 * a))
	if _logo != null:
		var sh := 58.0 * k
		var sw := sh * SHIELD.size.x / SHIELD.size.y
		var breathe := 0.82 + 0.18 * (0.5 + 0.5 * sin(_clock * 3.2))
		draw_texture_rect_region(_logo, Rect2(lx0 - sw - 18.0 * k, by - sh + 4.0 * k, sw, sh), SHIELD, Color(1, 1, 1, a * breathe))
