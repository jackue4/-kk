extends Control
## 圆润描边细条（2026-12-17 负责人给了两张参考图：「圆润带描边，细小的效果，简约好看，不要用现在的倒角这套」，要全游戏统一）：
##   胶囊形（两头半圆）、外面一圈深色细描边、两端各一个朝外的小尖角（tips）、里面半透深槽；
##   填充可左→右渐变（col → col2，Boss 条红 → 橙），上沿一道细高光，填充前沿一道亮竖线（edge_tick）；
##   掉血时后面留一截浅色慢慢收（lag）；notches = 竖刻度（阶段血线）；text 压在条正中（字比条高，白字墨描边）。
## 接口：set_value / snap / flash / col / pulse / text / text_r；mirror 从右往左填，centered 从正中往两边涨。
##   2026-12-17 起全游戏的进度条都是它（老的斜切分段 vk_bar.gd 删了）；segs / skew / sheen / tip 只是老调用方 set() 的空壳，不起作用。
##   头顶的 3D 小血条是同款的 slim_bar_3d.gd。
## 整条攒进一支 HudPen 一次画完（1 次绘制调用 + 字）；值没变不重画。别处想在自己的画布里画同样的条：paint(pen, 矩形, 选项)。
## 故意不写 class_name：const SlimBar := preload("res://scripts/vivid/slim_bar.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")

const EDGE := Color(0.05, 0.055, 0.08, 0.92)       # 描边
const TRACK := Color(0.03, 0.035, 0.06, 0.6)       # 空槽
const CAP_N := 7                                   # 半圆分几段

var k := 1.0
var lag := 1.0
var col := Color(0.97, 0.98, 1.0)
var col2 := Color(0, 0, 0, 0)                      # 右端颜色（不给 = 和 col 一样）
var track := TRACK
var edge := EDGE
var edge_w := 1.6
var tips := true
var lag_col := Color(1.0, 1.0, 1.0, 0.85)
var edge_tick := true
var gloss := true
var notches: Array[float] = []
var text := ""
var text_fs := 0                                   # 0 = 按条高自动
var text_col := Color.WHITE
var font: Font
var pulse := 0.0
## 老调用方 set() 的空壳（不起作用）
var segs := 0
var skew := 0.0
var sheen := false
var tip := Color.WHITE
var mirror := false                                # 从右往左填（对面的血条）
var centered := false                              # 从正中往两边涨（架势条）
var text_l := ""
var text_r := ""

var _flash := 0.0
var _hold := 0.0
var _t := 0.0
var _fresh := true
var _rt := 0.0
var _k_drawn := -1.0
var _drawn := []                                   # 上次画的时候的颜色 / 字（别处直接改了属性没调 queue_redraw 也能跟上）


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font == null:
		font = num_font()


func set_value(v: float, flash_on_drop := true) -> void:
	v = clampf(v, 0.0, 1.0)
	if _fresh:
		_fresh = false
		snap(v)
		return
	if v < k - 0.002:
		if flash_on_drop:
			_flash = 1.0
		_hold = 0.35
		lag = maxf(lag, k)
	elif v > k and lag < v:
		lag = v
	if absf(v - _k_drawn) > 0.0005:
		_k_drawn = v
		queue_redraw()
	k = v


func snap(v: float) -> void:
	k = clampf(v, 0.0, 1.0)
	lag = k
	_hold = 0.0
	queue_redraw()


func flash(a := 1.0) -> void:
	_flash = maxf(_flash, a)


func _process(dt: float) -> void:
	_t += dt
	if _hold > 0.0:
		_hold -= dt
	elif lag > k:
		lag = maxf(k, lag - dt * maxf(0.6, (lag - k) * 3.0))
	var was := _flash
	_flash = maxf(_flash - dt * 3.2, 0.0)
	if not is_visible_in_tree():
		return
	if _drawn != [col, col2, text, text_r, notches.size()]:
		queue_redraw()
	# 有动静（残影在收 / 闪 / 呼吸）才画；平时不画
	if was > 0.0 or lag > k + 0.0005:
		queue_redraw()
	elif pulse > 0.0:
		_rt -= dt
		if _rt <= 0.0:
			_rt = 0.033
			queue_redraw()


func _draw() -> void:
	_drawn = [col, col2, text, text_r, notches.size()]
	var pen := HudPen.Pen.new()
	var c2 := col2 if col2.a > 0.0 else col
	var fl := _flash
	if pulse > 0.0:
		fl = maxf(fl, pulse * (0.5 + 0.5 * sin(_t * 9.0)) * 0.45)
	paint(pen, Rect2(Vector2.ZERO, size), {"k": k, "lag": lag, "col": col, "col2": c2, "track": track, "edge": edge,
		"edge_w": edge_w, "tips": tips, "lag_col": lag_col, "edge_tick": edge_tick, "gloss": gloss, "flash": fl, "notches": notches, "mirror": mirror, "centered": centered})
	if text != "":
		var fs := text_fs if text_fs > 0 else maxi(int(size.y * 1.6), 13)
		pen.text(font, text, size.x * 0.5, size.y * 0.5, fs, text_col, 1, maxi(int(float(fs) * 0.3), 4), VK.INK)      # 白字压白条：描边要够粗字才认得出
	if text_r != "":
		var fr := maxi(int(size.y * 1.15), 12)
		pen.text(font, text_r, size.x + edge_w + 10.0, size.y * 0.5, fr, Color(1, 1, 1, 0.9), 0, 3, VK.INK)
	pen.flush(self)


# ---------- 画法（静态：别的画布也能用）----------

static var _name_font: Font
static var _num_font: Font

## 条上数字用的字：得意黑（本身是斜体）加粗一档 = 参考图那种粗斜体数字
static func num_font() -> Font:
	if _num_font == null:
		var fv := FontVariation.new()
		fv.base_font = VK.title()
		fv.variation_embolden = 0.7
		_num_font = fv
	return _num_font

## Boss 名字那行用的字：登场题名那款粗黑体（Noto Sans SC Black，只裁了 Boss 名的字）往右斜一点 = 参考图那种粗斜体
static func name_font() -> Font:
	if _name_font == null:
		var base: Font = (load("res://scripts/vivid/boss_title.gd") as GDScript).call("title_font")
		var slant := Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)      # 文档的斜体写法 Transform2D(1, slant, 0, 1, 0, 0)：斜率放在 x 轴的 y 分量
		# 那款粗黑体只裁了 Boss 名的字：玩家名 / 怪名里别的字落到正文粗黑体，也一样加粗、斜过来
		var fb := FontVariation.new()
		fb.base_font = VK.body()
		fb.variation_embolden = 0.6
		fb.variation_transform = slant
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_transform = slant
		var chain: Array[Font] = [fb]
		fv.fallbacks = chain
		_name_font = fv
	return _name_font

## 胶囊外形（r 的高 = 直径），顺时针一圈
static func capsule(r: Rect2) -> PackedVector2Array:
	var rad := r.size.y * 0.5
	var cy := r.position.y + rad
	var xl := r.position.x + rad
	var xr := r.end.x - rad
	if xr < xl:
		xl = r.get_center().x
		xr = xl
	var p := PackedVector2Array()
	for i in CAP_N + 1:
		var a := -PI * 0.5 + PI * float(i) / float(CAP_N)
		p.append(Vector2(xr + cos(a) * rad, cy + sin(a) * rad))
	for i in CAP_N + 1:
		var a := PI * 0.5 + PI * float(i) / float(CAP_N)
		p.append(Vector2(xl + cos(a) * rad, cy + sin(a) * rad))
	return p


## 胶囊在 x 处的半高
static func _half(r: Rect2, x: float) -> float:
	var rad := r.size.y * 0.5
	var dx := 0.0
	if x < r.position.x + rad:
		dx = r.position.x + rad - x
	elif x > r.end.x - rad:
		dx = x - (r.end.x - rad)
	return sqrt(maxf(rad * rad - dx * dx, 0.0))


## 胶囊里 x ∈ [xa, xb] 那一段，竖向 [y0, y1]（0..1，按当地半高缩）：一串竖条四边形，颜色左 ca → 右 cb
static func _span(pen: Object, r: Rect2, xa: float, xb: float, ca: Color, cb: Color, y0 := 0.0, y1 := 1.0) -> void:
	xa = maxf(xa, r.position.x)
	xb = minf(xb, r.end.x)
	if xb - xa < 0.05 or (ca.a <= 0.0 and cb.a <= 0.0):
		return
	var rad := r.size.y * 0.5
	var cy := r.position.y + rad
	var xs := PackedFloat32Array([xa])
	for i in range(1, CAP_N + 1):      # 左右半圆上的采样点（只取落在这段里的）
		var e := rad * (1.0 - cos(PI * 0.5 * float(i) / float(CAP_N)))
		for x: float in [r.position.x + e, r.end.x - e]:
			if x > xa + 0.05 and x < xb - 0.05:
				xs.append(x)
	xs.append(xb)
	xs.sort()
	var w := maxf(xb - xa, 0.001)
	for i in xs.size() - 1:
		var x0 := xs[i]
		var x1 := xs[i + 1]
		var h0 := _half(r, x0)
		var h1 := _half(r, x1)
		var c0 := ca.lerp(cb, (x0 - xa) / w)
		var c1 := ca.lerp(cb, (x1 - xa) / w)
		var t0 := cy - h0 + 2.0 * h0 * y0
		var b0 := cy - h0 + 2.0 * h0 * y1
		var t1 := cy - h1 + 2.0 * h1 * y0
		var b1 := cy - h1 + 2.0 * h1 * y1
		# quad 的 ab 边用 c0、cd 边用 c1：左边一竖（上、下）→ 右边一竖（下、上）
		pen.call("quad", Vector2(x0, t0), Vector2(x0, b0), Vector2(x1, b1), Vector2(x1, t1), c0, c1)


## 一整根条画进 pen。o：k / lag / col / col2 / track / edge / edge_w / tips / lag_col / edge_tick / gloss / flash / notches / alpha / mirror（从右往左填）/ centered（从正中往两边涨，不画残影和前沿）
static func paint(pen: Object, r: Rect2, o: Dictionary) -> void:
	var a := float(o.get("alpha", 1.0))
	if a <= 0.0 or r.size.x < 2.0:
		return
	var ew := float(o.get("edge_w", 1.6))
	var ec: Color = o.get("edge", EDGE)
	ec.a *= a
	var h := r.size.y
	var cy := r.get_center().y
	# 两端朝外的小尖角（参考图血条两头那个）
	if bool(o.get("tips", true)):
		var tl := 3.0 + h * 0.35
		var th := maxf(h * 0.32, 2.0)
		pen.call("poly", PackedVector2Array([Vector2(r.position.x - ew - tl, cy), Vector2(r.position.x + 0.5, cy - th),
			Vector2(r.position.x + 0.5, cy + th)]), ec)
		pen.call("poly", PackedVector2Array([Vector2(r.end.x + ew + tl, cy), Vector2(r.end.x - 0.5, cy + th),
			Vector2(r.end.x - 0.5, cy - th)]), ec)
	pen.call("poly", capsule(r.grow(ew)), ec)
	var tc: Color = o.get("track", TRACK)
	tc.a *= a
	pen.call("poly", capsule(r), tc)
	var kk := clampf(float(o.get("k", 1.0)), 0.0, 1.0)
	var lg := clampf(float(o.get("lag", kk)), kk, 1.0)
	var mir := bool(o.get("mirror", false))
	var cen := bool(o.get("centered", false))
	if cen:
		lg = kk
	var x0 := r.position.x
	var xk := x0 + r.size.x * kk
	if mir:      # 从右往左：填充占 [右端 − k, 右端]，残影在它左边
		xk = r.end.x - r.size.x * kk
	if lg > kk + 0.0005:
		var lc: Color = o.get("lag_col", Color(1, 1, 1, 0.85))
		lc.a *= a
		if mir:
			_span(pen, r, r.end.x - r.size.x * lg, xk, lc, lc)
		else:
			_span(pen, r, xk, x0 + r.size.x * lg, lc, lc)
	if kk > 0.0005:
		var ca: Color = o.get("col", Color.WHITE)
		var cb: Color = o.get("col2", ca)
		var fl := float(o.get("flash", 0.0))
		if fl > 0.0:
			ca = ca.lerp(Color.WHITE, 0.7 * fl)
			cb = cb.lerp(Color.WHITE, 0.7 * fl)
		ca.a *= a
		cb.a *= a
		var fa := xk if mir else x0      # 填充那一段 [fa, fb]
		var fb := r.end.x if mir else xk
		if cen:
			fa = r.get_center().x - r.size.x * kk * 0.5
			fb = r.get_center().x + r.size.x * kk * 0.5
			_span(pen, r, fa, fb, ca, ca)
		elif mir:
			_span(pen, r, fa, fb, ca.lerp(cb, kk), ca)      # 镜像：起点在右端
		else:
			_span(pen, r, fa, fb, ca, ca.lerp(cb, kk))      # 渐变按整根条算：半条血时右端是中间色
		if bool(o.get("gloss", true)) and h >= 5.0:
			var gc := Color(1, 1, 1, 0.32 * a)
			_span(pen, r, fa, fb, gc, gc, 0.14, 0.4)
		if bool(o.get("edge_tick", true)) and kk < 0.999 and not cen:
			var hh := _half(r, xk)
			var tw := maxf(h * 0.16, 1.2)
			var lc2 := Color(cb.lerp(Color.WHITE, 0.75), a)
			var tx := xk + tw if mir else xk
			pen.call("quad", Vector2(tx - tw, cy - hh), Vector2(tx - tw, cy + hh), Vector2(tx, cy + hh), Vector2(tx, cy - hh), lc2, lc2)
	# 竖刻度（阶段血线）：一道深色细线 + 一道亮细线
	for t: float in o.get("notches", []):
		var nx := x0 + r.size.x * t
		var nh := _half(r, nx)
		if nh < 1.0:
			continue
		var dc := Color(ec, 0.9 * a)
		var bc := Color(1, 1, 1, 0.8 * a)
		pen.call("quad", Vector2(nx - 1.6, cy - nh - ew), Vector2(nx - 1.6, cy + nh + ew), Vector2(nx + 1.6, cy + nh + ew), Vector2(nx + 1.6, cy - nh - ew), dc, dc)
		pen.call("quad", Vector2(nx - 0.6, cy - nh), Vector2(nx - 0.6, cy + nh), Vector2(nx + 0.6, cy + nh), Vector2(nx + 0.6, cy - nh), bc, bc)
