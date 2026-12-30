extends Control
## 通用载入页（2026-12-03，用户：「现在进入法诀，启灵的界面，都会卡加载，需要加载的情况，我希望你跟图鉴界面一样，有一个loading的界面，避免卡顿」）。
## 2026-12-14 整个重做成「斜条扫入 → 白线拼框 → 菱形窗打开」的转场（负责人给了一段参考视频：「除了地图以外，其它几个用到加载 loading 的地方，
##   按照视频中这种加载的 loading 方式来改造，这种动效我非常喜欢，给我还原」）。12-08 那版（浅灰蓝网格底 + 左边一大块蓝 + 字母波浪跳 + 分段条）整个换掉。
##   三段，节奏照参考视频（搭得快的页全程约 1.4 秒）：
##   · 进（T_IN 秒）：两道红色斜条从左下 / 右上两个角往中间扫，条上各带一根白色粗杠；红条后面跟着暗红的底把画面盖住，
##     红条在正中收成一根细线、粗杠变成带小方头的细白线；
##   · 等（页在后面搭）：四根白线转着拼成一个方框，方框一边转一边缩成正中的菱形（外面再套两个慢慢转的细框）；
##     两道横贯全屏的细红线从中间往两边拉开，中间题名一个字一个字出来；下面那道线同时是进度（亮的那一截 + 一颗四角星），右端小字百分比，线下一行副题；
##   · 出（OUT_S 秒）：字和线先收，菱形窗从正中打开（套着的细框跟着转着放大），窗里露出搭好的页，直到整屏。
##   配色用项目自己的红 / 粉（VK.RED / VK.PINK）压在暗红底上；题名是各页自己的名字（不抄参考视频里别的游戏的名字和字体）。
## 用法不变：var v := LoadVeil.make(page, "上古启灵", "引 星 入 界")   # 先盖上（页在后面一步步搭）
##       v.progress = 0..1                                       # 搭到哪了（显示的进度会缓缓追过去）
##       v.finish()                                              # 搭好了：进度走满、至少盖够 MIN_S 秒，再打开、自己删（发 gone）
##       v.covering()                                            # 还盖着（没开始打开）
## 12-14 新增：v.is_covered() / 信号 covered —— 斜条扫完、整屏盖严了。一帧里要干重活的页等它再动手（不然扫到一半卡住、还会从缝里看见半搭好的页）。
## 12-14 第二轮（负责人：「加载改成通用的……第一次进去的时候会卡顿，不流畅」）：
##   · 主城入口先由 scripts/entry_gate.gd 盖一张（make_gate）、盖严了才真开页；页自己照旧调 make —— 这时拿到的就是入口盖的那一张（接管），不会叠两张。
##     注意接管来的那张可能已经盖严了：要等 covered 的页先问一句 is_covered()。
##   · finish() 之后不马上打开：等连着几帧都不卡了（页头几帧的现编着色器 / 读贴图都压在后面）再开菱形窗，最多多等 SETTLE_MAX 秒。
## 盖着的时候吃掉鼠标（底下的页还没好），树暂停也照走。每帧只重画一个节点。
## 故意不写 class_name：const LoadVeil := preload("res://scripts/load_veil.gd")。

const SfxLib := preload("res://scripts/sfx.gd")
signal gone
signal covered

const SELF_PATH := "res://scripts/load_veil.gd"
const VK := preload("res://scripts/vivid/vk.gd")
const T_IN := 0.52          # 斜条扫完、整屏盖严
const T_FRAME := 0.64       # 四根白线拼成方框
const HOLD_S := 0.42        # 盖严以后至少再等这么久（题名来得及出完）
const MIN_S := T_IN + HOLD_S
const OUT_S := 0.5
const SETTLE_N := 4         # finish() 之后要连着这么多帧不卡才打开
const SETTLE_MAX := 1.5     # 最多为「等帧稳」多盖这么久（秒，真实时间）
const DARK := Color("1b0d14")       # 暗红的底
const DARK2 := Color("581230")      # 底下三分之一往这个颜色过渡
const LOGO := "res://assets/ui/app/logo.png"
const FLANK := "NOW LOADING"   # 题名两边的英文小字（装饰，把那一行撑满屏宽）

var title_text := ""
var sub_text := ""
var progress := 0.0
var pre := 1.0              # 入口盖的那张：开页之前读资源读到哪了（0..1，占进度线的前三成半）；页自己盖的 = 1
var gated := false          # 是入口（entry_gate.gd）盖的
var adopted := false        # 入口盖的这张被页接管了（页来管 progress / finish）
var speed := 1.0            # 整段动画的倍速（> 1 = 快进场：备战 / 坊市 / 境界这类轻页，entry_gate.gd 的 QUICK 设；扫入、题名、开窗按同一比例变快）

static var gate: Control    # 入口刚盖上、还没被页接管的那一张（make 先认它）

var _shown := 0.0
var _t := 0.0
var _done := false
var _out := -1.0            # ≥ 0 = 在打开（已经走了几秒）
var _cov := false
var _last_us := 0           # 上一帧的时刻（量真实帧长用：dt 会被引擎掐头、暂停时也不准）
var _base_ms := 1000.0      # 盖着的这段时间里最顺的一帧有多长（各台机器 / 各档渲染器的「不卡」不一样）
var _calm := 0              # 连着多少帧不卡了
var _settle := 0.0          # 为等帧稳已经多盖了多久
var _prime := -1            # ≥ 0 = 预画（make_primer）：走到第几帧
var _prime_titles: Array[String] = []
var _fg: Control
var _tf: Font
var _bf: Font
var _logo: Texture2D
var _red := Color("ff3a4f")
var _lit := Color("ff8aa0")


static func make(parent: Node, title: String, sub: String) -> Control:
	# 入口已经盖了一张、正等着页来接：就用它（题名副题是同一套），不再叠一张
	if gate != null and is_instance_valid(gate) and not gate.is_queued_for_deletion() and bool(gate.call("covering")) and not bool(gate.get("_done")):
		var g := gate
		gate = null
		g.set("adopted", true)
		return g
	gate = null
	var v: Control = (load(SELF_PATH) as GDScript).new()
	v.set("title_text", title)
	v.set("sub_text", sub)
	parent.add_child(v)
	return v


## 把载入页上要用的字按它的字号先排一遍（words = [题名, 副题, 题名, 副题 …]，h = 屏高）：字形第一次用到要现栅格化，
## 题名那一行 104 号、背后那排淡淡的大字有三百多号，现排会卡在斜条刚扫进来的那一帧。entry_gate.prime 在主城开场时调（不用进树）
func prime_text(words: Array, h: float) -> void:
	var k := clampf(h / 900.0, 0.4, 1.6)
	var tf := VK.title()
	var bf := VK.body()
	for i in words.size():
		var w := str(words[i])
		if i % 2 == 0:
			tf.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(104.0 * k))
			tf.get_string_size(w.replace(" ", ""), HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(h * 0.36))
		else:
			bf.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(24.0 * k))
	tf.get_string_size(FLANK, HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(62.0 * k))
	tf.get_string_size("LOADING 0123456789%", HORIZONTAL_ALIGNMENT_LEFT, -1.0, int(21.0 * k))


## 预画（entry_gate.prime 在主城开场时调）：一张几乎全透明、不挡鼠标的载入页，把「斜条 → 题名（每个题名两帧）→ 菱形窗」各画两帧就删。
## 不发信号、不算入口盖的那一张。看不见（透明度 0.004），但画是真画了：渲染管线编好、大字的贴图传上去
static func make_primer(parent: Node, words: Array) -> Control:
	var v: Control = (load(SELF_PATH) as GDScript).new()
	var titles: Array[String] = []
	var i := 0
	while i < words.size():
		titles.append(str(words[i]))
		i += 2
	v.set("_prime_titles", titles)
	v.set("_prime", 0)
	v.set("sub_text", str(words[1]) if words.size() > 1 else "")
	parent.add_child(v)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.modulate = Color(1, 1, 1, 0.004)
	return v


## 入口盖的那一张（entry_gate.gd 用）：页之后调 make 会接管它；进度线前三成半归「读资源」（pre）
static func make_gate(parent: Node, title: String, sub: String) -> Control:
	gate = null
	var v: Control = (load(SELF_PATH) as GDScript).new()
	v.set("title_text", title)
	v.set("sub_text", sub)
	v.set("gated", true)
	v.set("pre", 0.0)
	parent.add_child(v)
	gate = v
	return v


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tf = VK.title()
	_bf = VK.body()
	_red = VK.RED
	_lit = _red.lerp(Color.WHITE, 0.45)
	if ResourceLoader.exists(LOGO):
		_logo = load(LOGO)
	_fg = Control.new()
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.draw.connect(_draw_fg)
	add_child(_fg)
	resized.connect(_layout)
	_layout()
	if _prime < 0:
		SfxLib.play("ui_veil_in", -7.0)


func _layout() -> void:
	_fg.position = Vector2.ZERO
	_fg.size = size
	_fg.queue_redraw()


func _k() -> float:
	return clampf(size.y / 900.0, 0.4, 1.6)


## 搭好了：进度走满、盖够 MIN_S 秒后打开、自己删
func finish() -> void:
	if not _done:
		_calm = 0      # 「帧稳」从这一刻重新数
	_done = true


## 还盖着（没开始打开）
func covering() -> bool:
	return _out < 0.0


## 斜条扫完、整屏盖严了
func is_covered() -> bool:
	return _cov


func _process(dt: float) -> void:
	if _prime >= 0:
		# 预画：0 ~ 1 帧斜条，之后每个题名两帧，最后两帧菱形窗
		var n := _prime_titles.size()
		if _prime < 2:
			_t = 0.25
		elif _prime < 2 + n * 2:
			_t = 1.3
			_shown = 0.5
			title_text = _prime_titles[(_prime - 2) / 2]
		elif _prime < 4 + n * 2:
			_out = 0.2
		else:
			queue_free()
			return
		_prime += 1
		_fg.queue_redraw()
		return
	# 扫入 / 打开这两段：卡一帧也最多走 0.1 秒（动画不整段跳过；10 帧以上的机器就是实际时间）；
	# 中间等的那段页在后面搭、帧本来就长，照实际时间走（不然帧率低的机器上白白多盖好几秒）
	dt = minf(dt, 0.1 if (_t < T_IN or _out >= 0.0) else 0.25) * speed
	_t += dt
	# 真实帧长：最顺的一帧记下来当「不卡」的尺子（至少按 60 帧算），比它长一倍多就算卡
	var now := Time.get_ticks_usec()
	var ms := float(now - _last_us) * 0.001 if _last_us > 0 else 0.0
	_last_us = now
	if ms > 0.0:
		_base_ms = minf(_base_ms, maxf(ms, 16.0))
		_calm = _calm + 1 if ms <= maxf(_base_ms * 2.2, 42.0) else 0
	var p := clampf(progress, 0.0, 1.0)
	if gated:
		p = 0.35 * clampf(pre, 0.0, 1.0) + 0.65 * p
	var want := 1.0 if _done else minf(p, 0.97)
	_shown = maxf(_shown, move_toward(_shown, want, dt * (3.0 if _done else 1.6)))
	if not _cov and _t >= T_IN:
		_cov = true
		covered.emit()
	if _out < 0.0:
		if _done and _t >= MIN_S and _shown >= 0.999:
			# 等帧稳了再开窗：页刚搭完的头几帧最卡（着色器第一次画到现编、贴图第一次用到才上传），压在后面别让人看见
			_settle += ms * 0.001
			# 快进场的轻页没什么可等的：帧稳只要一半的帧、最多多盖三成的时间
			var quick := speed > 1.0
			if _calm >= (2 if quick else SETTLE_N) or _settle >= (SETTLE_MAX * 0.3 if quick else SETTLE_MAX):
				_out = 0.0
				SfxLib.play("ui_veil_out", -8.0)
				_calm = 0
				if gate == self:
					gate = null
				mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_out += dt
		if _out >= OUT_S:
			gone.emit()
			queue_free()
			return
	_fg.queue_redraw()


# ---------------------------------------------------------------- 缓动 / 几何

static func _eo(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


static func _eio(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## 斜条的坐标：s = 垂直于斜条的位置（-1 左下角 … 0 过正中 … 1 右上角），a = 沿着斜条走的像素（往右下为正）
func _p(s: float, a: float) -> Vector2:
	var half := (size.x + size.y) * 0.35355339
	return size * 0.5 + Vector2(0.70710678, -0.70710678) * (s * half) + Vector2(0.70710678, 0.70710678) * a


## 两边各一条斜带：离各自的角 u0 … u1（0 = 角上，1 = 正中）
func _bands(ci: CanvasItem, u0: float, u1: float, col: Color) -> void:
	if u1 - u0 < 0.0005:
		return
	var half := (size.x + size.y) * 0.35355339
	var far := size.x + size.y
	for side: float in [-1.0, 1.0]:
		var mid := side * (1.0 - (u0 + u1) * 0.5)
		ci.draw_line(_p(mid, -far), _p(mid, far), col, (u1 - u0) * half + 1.0)


## 方框的四个角：r = 中心到角，ang = 0 时是菱形（角在正上下左右）
static func _sq(c: Vector2, r: float, ang: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 4:
		p.append(c + Vector2.from_angle(ang + PI * 0.5 * float(i)) * r)
	return p


static func _ring(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	if col.a <= 0.004:
		return
	var q := PackedVector2Array(pts)
	q.append(pts[0])
	q.append(pts[1])
	ci.draw_polyline(q, col, w, true)


## 四角星（细红线上的小亮点）
static func _spark(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r < 0.6 or col.a < 0.004:
		return      # 缩没了 / 透明了：不画（八个点挤成一个点，引擎会报三角化失败）
	var b := r * 0.26
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(b, -b), c + Vector2(r, 0), c + Vector2(b, b),
			c + Vector2(0, r), c + Vector2(-b, b), c + Vector2(-r, 0), c + Vector2(-b, -b)]), col)


## 主框：一开始是歪着的方框，转成菱形、缩小（等的时候轻轻呼吸）
func _main_ang() -> float:
	return deg_to_rad(lerpf(31.0, 90.0, _eo((_t - 0.44) / 0.56)))


func _main_rad(k: float) -> float:
	var r := lerpf(420.0, 188.0, _eio((_t - 0.5) / 0.5))
	return r * k * (1.0 + 0.025 * sin(_t * 2.2))


# ---------------------------------------------------------------- 画

func _draw_fg() -> void:
	var ci := _fg
	var s := size
	var k := _k()
	var c := s * 0.5
	if _out >= 0.0:
		_draw_out(ci, s, k, c)
		return
	if _t < T_IN:
		_draw_wipe(ci)
	else:
		ci.draw_rect(Rect2(Vector2.ZERO, s), DARK)
		_draw_back(ci, s, k, clampf((_t - T_IN) / 0.25, 0.0, 1.0))
		_draw_band(ci, s, k, c, 1.0)
	if _t < T_FRAME:
		_draw_sticks(ci, k, c)
	_draw_frames(ci, k, c, 1.0)


## 进：暗底 + 红条（先到、先走）+ 前头一道细红条
func _draw_wipe(ci: CanvasItem) -> void:
	var lead := _eo((_t - 0.04) / 0.24)
	var trail := _eio((_t - 0.16) / 0.28)
	var dark := _eio((_t - 0.2) / (T_IN - 0.2))
	_bands(ci, -0.05, dark, DARK)
	_bands(ci, trail, lead, _red)
	if lead < 0.9:
		_bands(ci, lead + 0.05, lead + 0.075, Color(_red, 0.85))


## 四根白线：先是红条上的两根粗杠，变细、带小方头，再加两根细的；最后各自转到位、拼成主框的四条边
func _draw_sticks(ci: CanvasItem, k: float, c: Vector2) -> void:
	if _t < 0.13:
		return
	var span := size.x + size.y
	var lead := _eo((_t - 0.04) / 0.24)
	var trail := _eio((_t - 0.16) / 0.28)
	var dark := _eio((_t - 0.2) / (T_IN - 0.2))
	var thin := _eio((_t - 0.3) / 0.07)
	var m := _eio((_t - 0.4) / (T_FRAME - 0.4))
	var corners := _sq(c, _main_rad(k), _main_ang())
	var run := clampf((_t - 0.12) / 0.4, 0.0, 1.0)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var a0: Vector2
		var b0: Vector2
		var w := 2.0 * k
		var al := 1.0
		if i < 2:
			# 粗杠：骑在红条正中，沿着斜条滑
			var u := minf((trail + lead) * 0.5, 0.97)
			var at := side * (0.09 - 0.15 * run) * span
			var hl := lerpf(0.055, 0.085, thin) * span
			a0 = _p(side * (1.0 - u), at - hl)
			b0 = _p(side * (1.0 - u), at + hl)
			w = lerpf(22.0, 3.0, thin) * k
			al = clampf((_t - 0.13) / 0.05, 0.0, 1.0)
		else:
			# 细线：贴着暗底的前沿
			var u2 := clampf(dark - 0.05, 0.0, 0.93)
			var at2 := -side * (0.1 - 0.12 * run) * span
			a0 = _p(side * (1.0 - u2), at2 - 0.1 * span)
			b0 = _p(side * (1.0 - u2), at2 + 0.1 * span)
			al = clampf((_t - 0.3) / 0.06, 0.0, 1.0)
		if al <= 0.0:
			continue
		# 目标：主框的一条边（刚开始只占中间六成，拼的时候伸满）
		var ca := corners[i]
		var cb := corners[(i + 1) % 4]
		var grow := lerpf(0.2, 0.0, m)
		var a1 := ca.lerp(cb, grow)
		var b1 := cb.lerp(ca, grow)
		var pa := a0.lerp(a1, m)
		var pb := b0.lerp(b1, m)
		w = lerpf(w, 4.0 * k, m)
		ci.draw_line(pa, pb, Color(1, 1, 1, al), maxf(w, 1.0), true)
		if i < 2 and thin > 0.5 and m < 0.35:
			# 小方头（在靠中间的那一头）
			var hp := pb if side < 0.0 else pa
			var hs := 12.0 * k * (1.0 - m / 0.35)
			if hs < 0.5 or pa.distance_squared_to(pb) < 1.0:
				continue      # 缩没了的方头引擎切不了三角，会报错
			var dv := (pb - pa).normalized()
			var nv := Vector2(-dv.y, dv.x)
			ci.draw_colored_polygon(PackedVector2Array([hp + (dv + nv) * hs, hp + (dv - nv) * hs, hp - (dv + nv) * hs, hp - (dv - nv) * hs]), Color.WHITE)


## 底上的东西：下半往暗红过渡、一行很淡的大字慢慢漂、左上角 Logo
func _draw_back(ci: CanvasItem, s: Vector2, k: float, a: float) -> void:
	if a <= 0.0:
		return
	ci.draw_polygon(PackedVector2Array([Vector2(0.0, s.y * 0.45), Vector2(s.x, s.y * 0.45), Vector2(s.x, s.y), Vector2(0.0, s.y)]),
			PackedColorArray([Color(DARK2, 0.0), Color(DARK2, 0.0), Color(DARK2, 0.75 * a), Color(DARK2, 0.75 * a)]))
	var ghost := title_text.replace(" ", "")
	if ghost != "":
		var gfs := int(s.y * 0.36)
		var gw := VK.text_w(_tf, ghost, gfs) + s.y * 0.34
		var gx := -fmod(_t * 26.0 * k, gw)
		while gx < s.x:
			VK.text(ci, _tf, ghost, gx, s.y * 0.24, gfs, Color(_red, 0.05 * a))
			gx += gw
	if _logo != null:
		var lw := 190.0 * k
		ci.draw_texture_rect(_logo, Rect2(Vector2(28.0, 16.0) * k, Vector2(lw, lw * float(_logo.get_height()) / maxf(float(_logo.get_width()), 1.0))), false, Color(1, 1, 1, 0.92 * a))


## 两道细红线 + 题名 + 进度 + 副题。a = 整体的不透明度（打开时先收掉）
func _draw_band(ci: CanvasItem, s: Vector2, k: float, c: Vector2, a: float) -> void:
	var t := _t - (T_IN + 0.03)
	if t <= 0.0 or a <= 0.0:
		return
	var gap := 66.0 * k
	var open := _eo(t / 0.26) * (0.4 + 0.6 * a)
	var hw := s.x * 0.5 * open
	var lw := maxf(1.6 * k, 1.0)
	var y0 := c.y - gap
	var y1 := c.y + gap
	ci.draw_line(Vector2(c.x - hw, y0), Vector2(c.x + hw, y0), Color(_red, 0.8 * a), lw, true)
	ci.draw_line(Vector2(c.x - hw, y1), Vector2(c.x + hw, y1), Color(_red, 0.5 * a), lw, true)
	# 进度：下面那道线亮的一截（从左到右），头上一颗四角星
	var px := s.x * _shown
	if px > c.x - hw:
		var p1 := minf(px, c.x + hw)
		ci.draw_line(Vector2(c.x - hw, y1), Vector2(p1, y1), Color(_lit, a), maxf(2.6 * k, 1.5), true)
		_spark(ci, Vector2(p1, y1), (9.0 + 2.5 * sin(_t * 7.0)) * k, Color(1, 1, 1, a))
	# 上面那道线上两颗慢慢滑的小星
	for i in 2:
		var sx := c.x + (0.27 if i == 0 else -0.31) * s.x + sin(_t * 0.7 + float(i) * 2.0) * 22.0 * k
		if absf(sx - c.x) < hw:
			_spark(ci, Vector2(sx, y0), (6.0 + 2.0 * sin(_t * 4.0 + float(i) * 1.7)) * k, Color(_red.lerp(Color.WHITE, 0.3), a))
	# 题名那一行：正中大字题名，两边各一段英文小字把一行撑满（参考视频里是一行横贯全屏的大字）；从中间往两边一个字一个字出来
	var title := title_text.strip_edges()
	var fs := int(104.0 * k)
	var ffs := int(62.0 * k)
	var sp := 74.0 * k                # 题名和英文之间留给四角星的空
	var tw := VK.text_w(_tf, title, fs)
	var fw := VK.text_w(_tf, FLANK, ffs)
	var total := tw + (fw + sp) * 2.0
	if total > s.x * 0.92:
		var sc := s.x * 0.92 / total
		fs = int(float(fs) * sc)
		ffs = int(float(ffs) * sc)
		sp *= sc
		tw = VK.text_w(_tf, title, fs)
		fw = VK.text_w(_tf, FLANK, ffs)
		total = tw + (fw + sp) * 2.0
	var segs: Array = [[FLANK, ffs, c.x - total * 0.5, 0.5], [title, fs, c.x - tw * 0.5, 1.0], [FLANK, ffs, c.x + tw * 0.5 + sp, 0.5]]
	for sg: Array in segs:
		var str_: String = sg[0]
		var f: int = sg[1]
		var x: float = sg[2]
		var strong: float = sg[3]
		for i in str_.length():
			var ch := str_.substr(i, 1)
			var cw := VK.text_w(_tf, ch, f)
			var far := absf(x + cw * 0.5 - c.x) / maxf(total * 0.5, 1.0)
			var e := _eo((t - 0.05 - far * 0.26) / 0.16)
			if e > 0.0 and ch != " ":
				var slide := 16.0 * k * (1.0 - e) * (1.0 if x > c.x else -1.0)
				VK.text(ci, _tf, ch, x + slide, c.y - 2.0 * k, f, Color(_red.lerp(Color.WHITE, 0.14 * strong), e * a * (0.45 + 0.55 * strong)))
			x += cw
	var se := _eo((t - 0.1) / 0.2) * a
	if se > 0.0 and title != "":
		for sx2: float in [c.x - tw * 0.5 - sp * 0.5, c.x + tw * 0.5 + sp * 0.5]:
			_spark(ci, Vector2(sx2, c.y), (11.0 + 2.0 * sin(_t * 3.0 + sx2)) * k * se, Color(_lit, se))
	# 线下：副题（中）、百分比（右）
	var sa := clampf((t - 0.2) / 0.2, 0.0, 1.0) * a
	if sa > 0.0:
		if sub_text != "":
			VK.text(ci, _bf, sub_text, c.x, y1 + 36.0 * k, int(24.0 * k), Color(1, 1, 1, 0.78 * sa), 1)
		VK.text(ci, _tf, "LOADING  %d%%" % int(roundf(_shown * 100.0)), s.x - 36.0 * k, y1 + 28.0 * k, int(21.0 * k), Color(_lit, 0.9 * sa), 2)


## 主框 + 外面套的两个细框。a = 套框的不透明度
func _draw_frames(ci: CanvasItem, k: float, c: Vector2, a: float) -> void:
	var r := _main_rad(k)
	var ang := _main_ang()
	var fa := clampf((_t - 0.5) / 0.2, 0.0, 1.0) * a
	if fa > 0.0:
		_ring(ci, _sq(c, r * 1.2, ang + 0.22 + (_t - 0.5) * 0.38), Color(1, 1, 1, 0.42 * fa), maxf(1.6 * k, 1.0))
		_ring(ci, _sq(c, r * 0.8, ang - 0.3 - (_t - 0.5) * 0.26), Color(1, 1, 1, 0.3 * fa), maxf(1.3 * k, 1.0))
		_ring(ci, _sq(c, r * 1.42, ang - 0.12 + (_t - 0.5) * 0.14), Color(0.8, 0.7, 0.75, 0.16 * fa), maxf(1.2 * k, 1.0))
	if _t >= T_FRAME:
		_ring(ci, _sq(c, r, ang), Color.WHITE, 4.0 * k)


## 出：字和线先收，菱形窗从正中打开，窗外还是暗底（四个半平面拼的），窗里露出搭好的页
func _draw_out(ci: CanvasItem, s: Vector2, k: float, c: Vector2) -> void:
	var u := clampf(_out / OUT_S, 0.0, 1.0)
	var r0 := _main_rad(k)
	var full := (s.x + s.y) * 0.5 * 1.06
	# 先往里收一口气再放开
	var e := pow(clampf((u - 0.1) / 0.9, 0.0, 1.0), 2.4)
	var r := lerpf(r0 * (1.0 - 0.1 * sin(clampf(u / 0.16, 0.0, 1.0) * PI)), full, e)
	var ang := _main_ang() + e * 0.5
	var pts := _sq(c, r, ang)
	var big := s.x + s.y
	for i in 4:
		var pa := pts[i]
		var pb := pts[(i + 1) % 4]
		var dv := (pb - pa).normalized()
		var nv := ((pa + pb) * 0.5 - c).normalized()
		ci.draw_colored_polygon(PackedVector2Array([pa - dv * big, pb + dv * big, pb + dv * big + nv * big, pa - dv * big + nv * big]), DARK)
	var txt := 1.0 - clampf(u / 0.2, 0.0, 1.0)
	if txt > 0.0:
		_draw_back(ci, s, k, txt)
		_draw_band(ci, s, k, c, txt)
	# 窗里一层暗玻璃，很快散掉
	var glass := 0.55 * pow(1.0 - clampf(u / 0.6, 0.0, 1.0), 2.0)
	if glass > 0.01:
		ci.draw_colored_polygon(pts, Color(DARK, glass))
	var fade := 1.0 - clampf((u - 0.78) / 0.22, 0.0, 1.0)
	_ring(ci, _sq(c, r * 0.8, ang - 0.34 - e * 0.9), Color(1, 1, 1, 0.5 * fade), maxf(2.0 * k, 1.0))
	_ring(ci, _sq(c, r * 0.62, ang + 0.3 + e * 1.3), Color(1, 1, 1, 0.3 * fade), maxf(1.5 * k, 1.0))
	_ring(ci, _sq(c, r * 1.16, ang + 0.2 + e * 0.5), Color(1, 1, 1, 0.4 * fade), maxf(1.8 * k, 1.0))
	_ring(ci, pts, Color(1, 1, 1, fade), lerpf(4.0, 9.0, _eo(u / 0.5)) * k)
