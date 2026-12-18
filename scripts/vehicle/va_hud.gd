extends CanvasLayer
## VA-01 飞行器 · 仪表（调研第 10 节：速度、高度、航向、模式、推进、低空警告，只留飞的时候要看的）：
##   底部正中 —— 和车共用的数字仪表盘（vh_dash.gd，2026-12-17 VS-01 起；换掉了右下圆表和竖高度尺）：模式签（悬停 / 巡航 / 推进 / 制动 / 失速 / 滑行）
##     + 离地高度刻度（几米、升还是降、升限前一段粉）+ 速度 + 推进罐（烧空锁住闪红）
##   顶上正中 —— 一条窄航向带
##   画面正中偏下 —— 「拉起」「已到升限」「失速」这几个只在要紧时冒出来的字
##   左边 —— 上机 / 换机那几秒的性能卡（品质、五项能力）；左下按键提示
## 图形全画进一支笔（scripts/vivid/hud_pen.gd），一次绘制调用；30 Hz 重画。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const Dash := preload("res://scripts/vehicle/vh_dash.gd")      # 和车共用的底部数字仪表盘（VS-01）
const BLUE := Color("38c6ff")
const GOLD := Color("ffc933")
const DARK := Color(0.06, 0.07, 0.115)
const QCOL := {"传说": Color("ff9a3c"), "神话": Color("ff5a8a"), "至臻": Color("ffd84a"), "史诗": Color("b06cff")}

var touch := false
var _c: Control
var _s: RefCounted
var _t := 0.0
var _v := 0.0
var _alt := 0.0
var _vs := 0.0
var _show := 0.0
var _hint := 0.0
var _hints: Array = []
var _deny := 0.0
var _card: Dictionary = {}
var _card_t := 0.0
var _warn := 0.0
var _ceil := 0.0
var _stall := 0.0
var _clock := 0.0


func _ready() -> void:
	layer = 11
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	add_child(_c)
	visible = false


func open(s: RefCounted, hints: Array) -> void:
	_s = s
	_hints = hints
	_hint = 8.0 if not hints.is_empty() else 0.0
	visible = true


func hint(list: Array, sec: float) -> void:
	_hints = list
	_hint = sec
	visible = true


func card(d: Dictionary) -> void:
	_card = d
	_card_t = 4.0
	visible = true


func close() -> void:
	_s = null
	_hint = 0.0
	_card_t = 0.0


func deny() -> void:
	_deny = 1.0


func _process(dt: float) -> void:
	_show = move_toward(_show, 1.0 if _s != null else 0.0, dt * 4.0)
	_hint = maxf(_hint - dt, 0.0)
	_card_t = maxf(_card_t - dt, 0.0)
	if _show <= 0.0 and _hint <= 0.0 and _card_t <= 0.0:
		visible = false
		return
	_deny = maxf(_deny - dt * 3.0, 0.0)
	_clock += dt
	if _s != null:
		_v = lerpf(_v, float(_s.call("speed")) * 3.6, 1.0 - exp(-14.0 * dt))
		var gc: float = _s.get("gc")
		_alt = lerpf(_alt, gc, 1.0 - exp(-10.0 * dt))
		var vel: Vector3 = _s.get("vel")
		_vs = lerpf(_vs, vel.y, 1.0 - exp(-8.0 * dt))
		var w: float = _s.get("warn")
		_warn = lerpf(_warn, 1.0 if w > 0.55 and not bool(_s.get("grounded")) else 0.0, 1.0 - exp(-10.0 * dt))
		var pos: Vector3 = _s.get("pos")
		var cl: float = _s.call("ceiling")
		_ceil = lerpf(_ceil, 1.0 if pos.y > cl - 6.0 and vel.y > -1.0 and float(_s.get("in_climb")) > 0.3 else 0.0, 1.0 - exp(-6.0 * dt))
		_stall = lerpf(_stall, 1.0 if bool(_s.get("stall")) else 0.0, 1.0 - exp(-10.0 * dt))
	_t += dt
	if _t >= 1.0 / 31.0:
		_t = 0.0
		_c.queue_redraw()


func _draw() -> void:
	var vs := _c.size
	if _show > 0.0 and _s != null:
		_dash(vs)
		_compass(vs)
		_alerts(vs)
	_keys(vs)
	if _card_t > 0.0:
		_draw_card(vs)


## 模式：给玩家一个「现在飞机在干嘛」的字
func _mode() -> Array:
	var s := _s
	if bool(s.get("stall")):
		return ["失速", VK.PINK]
	if bool(s.get("grounded")):
		return ["地面" if float(s.call("speed")) < 2.0 else "滑行", Color(0.55, 0.6, 0.7)]
	if float(s.get("boost_k")) > 0.3:
		return ["推进", BLUE]
	if float(s.get("in_brake")) > 0.3 and float(s.call("speed")) > 6.0:
		return ["制动", GOLD]
	if float(s.get("wing")) < 0.5 and float(s.call("speed")) < 6.0:
		return ["悬停", Color("7ee0a8")]
	return ["巡航", Color(0.85, 0.9, 1.0)]


## 2026-12-17 VS-01 负责人：「飞行载具也要复用一样的仪表盘，老的那套删掉，接入通用的接口」——右下圆表 + 竖高度尺删了，
## 换成和车同一块底部正中数字仪表盘（vh_dash.gd）：模式签 + 离地高度刻度（升限前一段粉、低空金、升降小三角）/ 速度 / 推进罐（烧空锁住闪红）
func _dash(vs: Vector2) -> void:
	var e := _show * _show * (3.0 - 2.0 * _show)
	var t: Dictionary = _s.get("t")
	var top := float(t["top"]) * 3.6
	var lock: bool = _s.get("lock")
	var bk: float = _s.get("boost_k")
	var cl: float = _s.call("ceiling")
	var pos: Vector3 = _s.get("pos")
	var gnd := pos.y - _alt
	var span_h := maxf(cl - gnd, 40.0)
	var low := _alt < 12.0 and not bool(_s.get("grounded"))
	var md := _mode()
	var st := {
		"v": _v,
		"hot": bk > 0.3 or _v > top + 2.0, "hot_col": BLUE,      # 推进中 / 超过平飞极速：速度字和刻度变蓝
		"badge": str(md[0]), "badge_col": Color(md[1] as Color, 0.85),
		"meter": clampf(_alt / span_h, 0.0, 1.0), "meter_lbl": "ALT", "meter_red": 0.92,
		"meter_txt": "%d m" % int(roundf(_alt)), "meter_dir": (1 if _vs > 0.8 else (-1 if _vs < -0.8 else 0)),
		"meter_col": GOLD if low else Color(0.80, 0.88, 1.0),
		"bar": float(_s.get("fuel")), "bar_lbl": "BOOST", "bar_col": VK.RED.lerp(Color.WHITE, 0.15) if lock else BLUE,
		"bar_blink": lock, "deny": _deny,
	}
	var p: HK.Pen = HK.Pen.new()
	Dash.draw(p, Dash.place(vs, e), e, st)
	p.flush(_c)


## 顶上的航向带（北 = 世界 −z）
func _compass(vs: Vector2) -> void:
	var a := _show
	var yaw: float = _s.get("yaw")
	var hd := fposmod(180.0 - rad_to_deg(yaw), 360.0)      # 机头朝 −z 是 0°（北），朝 +x 是 90°（东）
	var cx := vs.x * 0.5
	var y := 30.0 if not touch else 22.0
	var w := 300.0 if not touch else 240.0
	var p: HK.Pen = HK.Pen.new()
	p.poly(VK.para(Rect2(cx - w * 0.5, y - 14.0, w, 28.0), 0.08), Color(DARK, 0.45 * a))
	var pxd := w / 120.0
	var d0 := int(floor((hd - 60.0) / 15.0)) * 15
	var d := d0
	while float(d) <= hd + 60.0:
		var x := cx + (float(d) - hd) * pxd
		var dd := posmod(d, 360)
		var edge := 1.0 - clampf(absf(x - cx) / (w * 0.5), 0.0, 1.0)
		var al := a * minf(edge * 3.0, 1.0)
		if dd % 90 == 0:
			p.text(VK.title(), ["北", "东", "南", "西"][dd / 90], x, y, 19, Color(GOLD if dd == 0 else Color.WHITE, al), 1, 4, Color(0.05, 0.06, 0.1, 0.8 * al))
		elif dd % 45 == 0:
			p.poly(VK.para(Rect2(x - 1.5, y - 6.0, 3.0, 12.0), 0.0), Color(1, 1, 1, 0.7 * al))
		else:
			p.poly(VK.para(Rect2(x - 1.0, y - 3.0, 2.0, 6.0), 0.0), Color(1, 1, 1, 0.4 * al))
		d += 15
	p.poly(PackedVector2Array([Vector2(cx - 7.0, y + 20.0), Vector2(cx + 7.0, y + 20.0), Vector2(cx, y + 12.0)]), Color(1, 1, 1, 0.9 * a))
	p.flush(_c)


## 「拉起」「已到升限」「失速」
func _alerts(vs: Vector2) -> void:
	var list: Array = []
	if _warn > 0.05:
		list.append(["拉起", VK.PINK, _warn * (0.65 + 0.35 * absf(sin(_clock * 12.0)))])
	if _stall > 0.05:
		list.append(["失速 · 推头加速", GOLD, _stall])
	if _ceil > 0.05:
		list.append(["已到升限", Color(0.8, 0.9, 1.0), _ceil * 0.85])
	if list.is_empty():
		return
	var p: HK.Pen = HK.Pen.new()
	var y := vs.y * 0.64
	for it: Array in list:
		var al := float(it[2]) * _show
		p.text(VK.title(), str(it[0]), vs.x * 0.5, y, 40 if not touch else 32, Color(it[1] as Color, al), 1, 8, Color(0.05, 0.06, 0.1, 0.85 * al))
		y += 48.0
	p.flush(_c)


## 上机 / 换机：左边滑出一张性能卡
func _draw_card(vs: Vector2) -> void:
	var a := clampf(_card_t * 2.5, 0.0, 1.0) * clampf((4.0 - _card_t) * 5.0, 0.0, 1.0)
	var p: HK.Pen = HK.Pen.new()
	var x := (34.0 if not touch else 118.0) - (1.0 - a) * 60.0
	var y := vs.y * 0.5 - (160.0 if not touch else 200.0)
	var q := str(_card.get("quality", ""))
	var qc: Color = QCOL.get(q, GOLD)
	p.poly(VK.para(Rect2(x, y, 340.0, 250.0), 0.06), Color(DARK, 0.74 * a))
	p.poly(VK.para(Rect2(x + 4.0, y, 8.0, 250.0), 0.0), Color(qc, 0.95 * a))
	p.text(VK.title(), str(_card["name"]), x + 24.0, y + 34.0, 40, Color(1, 1, 1, a), 0)
	var tw := 0.0
	if q != "":
		p.poly(VK.para(Rect2(x + 22.0, y + 62.0, 62.0, 26.0), 0.2), Color(qc, a))
		p.text(VK.title(), q, x + 53.0, y + 75.0, 18, Color(VK.INK, a), 1)
		tw = 70.0
	p.poly(VK.para(Rect2(x + 22.0 + tw, y + 62.0, 120.0, 26.0), 0.2), Color(1, 1, 1, 0.9 * a))
	p.text(VK.title(), str(_card["kind"]), x + 82.0 + tw, y + 75.0, 18, Color(VK.INK, a), 1)
	p.text(VK.body(), str(_card.get("feel", "")), x + 24.0, y + 108.0, 16, Color(1, 1, 1, 0.82 * a), 0)
	var st: Array = _card["show"]
	for i in 5:
		var yy := y + 138.0 + 22.0 * float(i)
		p.text(VK.title(), ["极速", "加速", "操控", "升限", "续航"][i], x + 22.0, yy, 18, Color(1, 1, 1, 0.9 * a), 0)
		for j in 10:
			var on := j < int(st[i])
			p.poly(VK.para(Rect2(x + 76.0 + 23.0 * float(j), yy - 5.0, 20.0, 10.0), 0.4), Color(qc if on else Color(1, 1, 1), a * (1.0 if on else 0.16)))
	p.flush(_c)


func _keys(vs: Vector2) -> void:
	if _hint > 0.0 and not touch:
		var ha := clampf(_hint * 1.5, 0.0, 1.0)
		var q: HK.Pen = HK.Pen.new()
		var y := vs.y - 78.0 - 40.0 * float(_hints.size())
		for h: Array in _hints:
			var kw := maxf(VK.text_w(VK.title(), str(h[0]), 20) + 22.0, 64.0)
			q.poly(VK.para(Rect2(34.0, y, kw, 31.0), 0.18), Color(1, 1, 1, 0.94 * ha))
			q.text(VK.title(), str(h[0]), 34.0 + kw * 0.5, y + 15.5, 20, Color(VK.INK, ha), 1)
			q.text(VK.title(), str(h[1]), 34.0 + kw + 12.0, y + 15.5, 21, Color(1, 1, 1, ha), 0, 6, Color(0.05, 0.06, 0.1, 0.85 * ha))
			y += 40.0
		q.flush(_c)
