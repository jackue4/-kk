extends CanvasLayer
## VH-01 载具 · 仪表：2026-12-17 起是底部正中的数字仪表盘（vh_dash.gd，换掉了右下的圆表）—— 挡位 + 转速刻度、三位车速、蓝氮条 + 三格金氮；
## 漂移时仪表上方冒出这一把漂了多少米。只在开车时出现。图形全画进一支笔（scripts/vivid/hud_pen.gd），一次绘制调用；30 Hz 重画。
## 故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const Dash := preload("res://scripts/vehicle/vh_dash.gd")      # VS-01：底部正中的数字仪表盘（换掉右下的圆表）
const BLUE := Color("38c6ff")
const GOLD := Color("ffc933")

var touch := false
var _c: Control
var _s: RefCounted
var _t := 0.0
var _v := 0.0
var _show := 0.0
var _pulse := 0.0              # 黄氮满一格鼓一下
var _pulse_i := 0
var _dm := 0.0                 # 漂移米数（收尾时停一会儿）
var _dm_t := 0.0
var _dm_on := false
var _hint := 0.0
var _hints: Array = []
var _deny := 0.0
var _card: Dictionary = {}     # 上车 / 换车那几秒：车名、类型、五项能力
var _card_t := 0.0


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
	_hint = 7.0 if not hints.is_empty() else 0.0
	_dm_t = 0.0
	visible = true


func hint(list: Array, sec: float) -> void:
	_hints = list
	_hint = sec
	visible = true


func card(d: Dictionary) -> void:
	_card = d
	_card_t = 3.6


func close() -> void:
	_s = null
	_hint = 0.0
	_card_t = 0.0


func tier_up(n: int) -> void:
	_pulse = 1.0
	_pulse_i = n


func deny() -> void:
	_deny = 1.0


func drift_end(m: float) -> void:
	_dm = m
	_dm_t = 1.3 if m > 15.0 else 0.0


func _process(dt: float) -> void:
	_show = move_toward(_show, 1.0 if _s != null else 0.0, dt * 4.0)
	_hint = maxf(_hint - dt, 0.0)
	if _show <= 0.0 and _hint <= 0.0 and _card_t <= 0.0:
		visible = false
		return
	_pulse = maxf(_pulse - dt * 2.4, 0.0)
	_deny = maxf(_deny - dt * 3.0, 0.0)
	_card_t = maxf(_card_t - dt, 0.0)
	_dm_t = maxf(_dm_t - dt, 0.0)
	if _s != null:
		_v = lerpf(_v, float(_s.call("speed")) * 3.6, 1.0 - exp(-14.0 * dt))
		_dm_on = bool(_s.get("drift"))
		if _dm_on:
			_dm = float(_s.get("drift_m"))
	_t += dt
	if _t >= 1.0 / 31.0:
		_t = 0.0
		_c.queue_redraw()


func _draw() -> void:
	var vs := _c.size
	if _show > 0.0:
		_dash(vs)
	_keys(vs)
	if _card_t > 0.0:
		_draw_card(vs)


## 上车 / 换车：左边滑出一张性能卡
func _draw_card(vs: Vector2) -> void:
	var a := clampf(_card_t * 2.5, 0.0, 1.0) * clampf((3.6 - _card_t) * 5.0, 0.0, 1.0)
	var p: HK.Pen = HK.Pen.new()
	var x := (34.0 if not touch else 118.0) - (1.0 - a) * 60.0      # 触屏：左边那颗「调试」键（测试版才有）让开
	var y := vs.y * 0.5 - (150.0 if not touch else 190.0)
	var gl := Color(0.06, 0.07, 0.115, 0.72 * a)
	p.poly(VK.para(Rect2(x, y, 330.0, 222.0), 0.06), gl)
	p.poly(VK.para(Rect2(x + 18.0, y + 62.0, 120.0, 26.0), 0.2), Color(GOLD, a))
	p.text(VK.title(), str(_card["name"]), x + 20.0, y + 34.0, 42, Color(1, 1, 1, a), 0)
	p.text(VK.title(), str(_card["kind"]), x + 78.0, y + 75.0, 18, Color(VK.INK, a), 1)
	var st: Array = _card["show"]
	for i in 5:
		var yy := y + 108.0 + 22.0 * float(i)
		p.text(VK.title(), ["极速", "加速", "操控", "漂移", "越野"][i], x + 18.0, yy, 18, Color(1, 1, 1, 0.9 * a), 0)
		for q in 10:
			p.poly(VK.para(Rect2(x + 72.0 + 23.0 * float(q), yy - 5.0, 20.0, 10.0), 0.4), Color(BLUE if q < int(st[i]) else Color(1, 1, 1, 0.16), a * (1.0 if q < int(st[i]) else 0.16)))
	p.flush(_c)


## 2026-12-17 VS-01：底部正中数字仪表盘（vh_dash.gd 通用接口，飞行器 va_hud.gd 也用它）：挡位 + 转速 / 车速 / 蓝氮 + 三格金氮 / 漂移米数
func _dash(vs: Vector2) -> void:
	var e := _show * _show * (3.0 - 2.0 * _show)
	var rpm := clampf(float(_s.get("rpm")), 0.0, 1.0) if _s != null else 0.0
	var g := int(_s.get("gear")) if _s != null else 1
	var gold: bool = _s != null and float(_s.get("boost_t")) > 0.0
	var on: bool = _s != null and bool(_s.get("boosting"))
	var st := {
		"v": _v,
		"hot": on or gold, "hot_col": GOLD if gold else BLUE,
		"badge": "R" if g < 0 else ("N" if g == 0 else str(g)),
		"badge_col": Color(VK.PINK, 1.0) if rpm > 0.86 else Color(1, 1, 1, 0.0),      # 过红线：挡位方块变粉，提示换挡
		"meter": rpm, "meter_lbl": "RPM",
		"bar": float(_s.get("nitro")) if _s != null else 0.0, "bar_lbl": "NITRO", "bar_col": BLUE, "deny": _deny,
		"chips": float(_s.get("burst")) if _s != null else 0.0, "chip_n": 3, "pulse": _pulse, "pulse_i": _pulse_i,
		"top_txt": "漂移 %d 米" % int(_dm),
		"top_a": (1.0 if _dm_on else clampf(_dm_t * 2.5, 0.0, 1.0)) if ((_dm_on and _dm > 8.0) or _dm_t > 0.0) else 0.0,
	}
	var p: HK.Pen = HK.Pen.new()
	Dash.draw(p, Dash.place(vs, e), e, st)
	p.flush(_c)


## 左下角的按键提示
func _keys(vs: Vector2) -> void:
	if _hint > 0.0 and not touch:
		var ha := clampf(_hint * 1.5, 0.0, 1.0)
		var q: HK.Pen = HK.Pen.new()
		var y := vs.y - 78.0 - 44.0 * float(_hints.size())      # 左下角一列，不压车
		for h: Array in _hints:
			var kw := maxf(VK.text_w(VK.title(), str(h[0]), 22) + 24.0, 72.0)
			q.poly(VK.para(Rect2(34.0, y, kw, 34.0), 0.18), Color(1, 1, 1, 0.94 * ha))
			q.text(VK.title(), str(h[0]), 34.0 + kw * 0.5, y + 17.0, 22, Color(VK.INK, ha), 1)
			q.text(VK.title(), str(h[1]), 34.0 + kw + 12.0, y + 17.0, 23, Color(1, 1, 1, ha), 0, 6, Color(0.05, 0.06, 0.1, 0.85 * ha))
			y += 44.0
		q.flush(_c)
