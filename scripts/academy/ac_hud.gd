extends Control
## 学院大厅的两块小界面（2026-12-11，画在主城自己的界面层上）：
##   · 顶上正中一枚时辰牌：太阳 / 月亮在小弧线上走 + 钟点 + 清晨 / 早上 / 黄昏…（只在变的时候重画）
##   · 走近某座传送门：底部一张信息牌（图名、英文、一句话、几人在里面；进不去的写进不去的原因），离开就收
## 故意不写 class_name：用 preload 引用。

const VK := preload("res://scripts/vivid/vk.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const CLOCK := Vector2(236.0, 54.0)
const CARD := Vector2(640.0, 112.0)

var hub: Node
var _clk: Control
var _card: Control
var _hm := ""
var _gate := -1               # 牌上现在写的是哪座门
var _k := 0.0                 # 牌露出来多少
var _online := 0
var _lock := ""
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clk = Control.new()
	_clk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clk.size = CLOCK
	_clk.draw.connect(_draw_clock)
	add_child(_clk)
	_card = Control.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.size = CARD
	_card.pivot_offset = CARD * Vector2(0.5, 1.0)
	_card.visible = false
	_card.draw.connect(_draw_card)
	add_child(_card)
	# 时间按十分钟取整，回厅清理后可能很久都不变。重画真实绘制文字的子控件，避免留下整块底色。
	_clk.add_to_group(FontCache.REDRAW_GROUP)
	_card.add_to_group(FontCache.REDRAW_GROUP)


func _process(dt: float) -> void:
	var dn: Node = hub.get("daynight")
	if dn == null:
		return
	# 左边玩家牌到 430、右边图标从 880 起：时辰牌坐中间这段（按左边钉，窗口多宽都不压）
	_clk.position = Vector2(16.0, 14.0)      # 2026-12-17 老的左上角玩家牌删了（玩家条在底部正中）：时间牌回到左上角
	var h := float(dn.get("hour"))
	var m := int(fposmod(h, 24.0) * 60.0)
	var hm := "%02d:%02d" % [m / 60, (m % 60) / 10 * 10]
	if hm != _hm:
		_hm = hm
		_clk.queue_redraw()
	# 门的信息牌
	var g := int(hub.get("near_gate"))
	if bool(hub.get("gate_busy")):
		g = -1
	if g >= 0 and g != _gate:
		_gate = g
		_t = 0.0
		_k = minf(_k, 0.3)
	_t -= dt
	if g >= 0 and _t <= 0.0:
		_t = 1.0
		_lock = str((hub.get("_lock_txt") as Array)[g])
		_online = int(hub.call("online_in", str((hub.get("campus").get("gates") as Array)[g]["id"])))
		_card.queue_redraw()
	_k = move_toward(_k, 1.0 if g >= 0 else 0.0, dt * 5.0)
	_card.visible = _k > 0.01
	if _card.visible:
		var e := 1.0 - pow(1.0 - _k, 3.0)
		_card.position = Vector2((size.x - CARD.x) * 0.5, size.y - 226.0 + (1.0 - e) * 26.0)
		_card.modulate.a = _k
		_card.scale = Vector2.ONE * lerpf(0.94, 1.0, e)


func _draw_clock() -> void:
	var dn: Node = hub.get("daynight")
	var h := float(dn.get("hour"))
	var r := Rect2(Vector2.ZERO, CLOCK)
	VKSoft.shadow(_clk, r, 27.0, 0.0, 10.0, Color(0.0, 0.0, 0.06, 0.3), Vector2(0, 4))
	var pen := HudPen.Pen.new()      # 图形攒在一起一次画完
	VKSoft.face(pen, r, 27.0, 0.0, Color(0.13, 0.16, 0.28, 0.9), Color(0.07, 0.085, 0.16, 0.9), 0.08, Color(1, 1, 1, 0.16), 1.5)
	# 天色小窗：日月在弧上走
	var c := Vector2(38.0, 29.0)
	var cur: Dictionary = dn.get("cur")
	pen.draw_circle(c, 19.0, (cur["m"] as Color), true, -1.0, true)
	var night := float(dn.get("night")) > 0.5
	var p := c
	if night:
		pen.draw_circle(p, 9.0, Color("fff3c4"), true, -1.0, true)
		pen.draw_circle(p + Vector2(4.5, -3.0), 8.0, cur["m"], true, -1.0, true)
	else:
		for i in 8:
			var a := TAU * float(i) / 8.0
			pen.draw_line(p + Vector2.from_angle(a) * 10.5, p + Vector2.from_angle(a) * 14.0, Color("ffd84a"), 2.5, true)
		pen.draw_circle(p, 8.0, Color("ffd84a"), true, -1.0, true)
	pen.draw_arc(c, 19.5, 0.0, TAU, 40, Color(1, 1, 1, 0.5), 1.5, true)
	VK.text(pen, VK.title(), _hm, 70.0, 28.0, 30, VK.WHITE)
	VK.text(pen, VK.title(), str(dn.call("label")), CLOCK.x - 24.0, 29.0, 22, Color("ffd84a") if not night else Color("a9b8ff"), 2)
	pen.flush(_clk)


func _draw_card() -> void:
	if _gate < 0:
		return
	var g: Dictionary = (hub.get("campus").get("gates") as Array)[_gate]
	var col := Color(str(g["col"]))
	var r := Rect2(Vector2.ZERO, CARD)
	VKSoft.shadow(_card, r, 24.0, 0.0, 16.0, Color(0.0, 0.0, 0.06, 0.34), Vector2(0, 7))
	VKSoft.face(_card, r, 24.0, 0.0, Color(0.13, 0.16, 0.28, 0.93), Color(0.07, 0.085, 0.16, 0.93), 0.07, Color(1, 1, 1, 0.16), 1.5)
	VKSoft.fill_v(_card, VKSoft.rr(Rect2(14.0, 16.0, 8.0, CARD.y - 32.0), 4.0), col.lightened(0.2), col)
	var f := VK.title()
	var w := VK.text(_card, f, str(g["name"]), 40.0, 40.0, 44, VK.WHITE)
	VK.text(_card, f, str(g["en"]), 40.0 + w + 16.0, 49.0, 19, col.lerp(Color.WHITE, 0.4))
	if _lock != "":
		VKIcons.draw(_card, "lock", Rect2(38.0, 68.0, 28.0, 28.0), Color("ff8a94"), Color("ff8a94"))
		VK.text(_card, VK.body(), _lock, 74.0, 83.0, VK.fit_fs(VK.body(), _lock, 22, CARD.x - 100.0), Color("ffb0b6"))
	else:
		VK.text(_card, VK.body(), str(g["tag"]), 40.0, 83.0, 22, Color(0.80, 0.86, 1.0))
		# 右边：往门里走的小箭头 + 人数
		var x := CARD.x - 34.0
		for i in 3:
			var q := Vector2(x - float(i) * 20.0, 40.0)
			_card.draw_polyline(PackedVector2Array([q + Vector2(-8, -11), q + Vector2(3, 0), q + Vector2(-8, 11)]), Color(col, 1.0 - 0.3 * float(i)), 5.0, true)
		if _online > 0:
			VK.text(_card, f, "%d 人在里面" % _online, CARD.x - 26.0, 83.0, 23, Color("4cf0b0"), 2)
