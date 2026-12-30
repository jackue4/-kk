extends "res://scripts/loadout/lo_grow_sheet.gd"
## UI-01 养成 · 觉醒：一根绳上挂四盏灯，一盏管一招，按顺序亮。底下一张深蓝卡写挑中那盏变成什么、还差多少觉醒碎片。
## 点亮的那一下只有波纹：三圈环各画一次，放大、变淡，不闪白。故意不写 class_name。

const Unl := preload("res://scripts/unlocks.gd")
const DROP := [0.0, 34.0, 10.0, 46.0]      # 四盏挂得高低不一

var R := 58.0                    # 灯多大，屏高了跟着大一点
var _aw := 0                     # 现在画着亮了几盏
var _sel := 0
var _lamps: Array[Cell] = []
var _slab: Cell
var _txt: Cell


func lay(arg: Dictionary) -> void:
	R = 58.0 * clampf(H / 704.0, 1.0, 1.2)
	_aw = Store.aw(id())
	_sel = int(arg.get("lamp", mini(_aw, 3)))
	var x := left()
	var w := x1() - x
	var h := 236.0 + (H - 704.0) * 0.3
	var top := H - EDGE - h
	for i in 4:
		var c := part(_paint_lamp, Rect2(x + w * 0.25 * float(i), 0.0, w * 0.25, top))
		c.i = i
		c.pivot_offset = Vector2(w * 0.125, -30.0)
		_lamps.append(c)
	_slab = part(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: card(pen, sz, K.PANEL, K.SHEET), Rect2(x, top, w, h))
	_txt = part(_paint_txt, Rect2(x, top, w, h))


func keep() -> Dictionary:
	return {"lamp": _sel}


func enter(wait: float) -> void:
	for i in 4:
		_hang(_lamps[i], wait + 0.03 * float(i), 1.0 if i % 2 == 0 else -1.0)
	M.from(_slab, Vector2(size.x * 0.7, 0.0), 0.28, wait + 0.04)
	M.from(_txt, Vector2(size.x * 0.7, 0.0), 0.3, wait + 0.1)


## 从上面放下来，绷直了晃两下
func _hang(c: Cell, wait: float, dir: float) -> void:
	c.slip = Vector2(0.0, -H * 0.7)
	c.turn = 0.12 * dir
	M.tw(c).tween_property(c, "slip", Vector2.ZERO, 0.24).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var t := M.tw(c)
	t.tween_property(c, "turn", -0.05 * dir, 0.18).set_delay(wait + 0.04).set_trans(Tween.TRANS_SINE)
	t.tween_property(c, "turn", 0.0, 0.14).set_trans(Tween.TRANS_SINE)


func swap(dir: float) -> void:
	_aw = Store.aw(id())
	_sel = mini(_aw, 3)
	for i in 4:
		_lamps[i].queue_redraw()
		_nudge(_lamps[i], 0.13 * dir, 0.03 * float(i))
	_turn(dir)


func _nudge(c: Cell, a: float, wait := 0.0) -> void:
	c.turn = a
	var t := M.tw(c)
	t.tween_property(c, "turn", -a * 0.4, 0.17).set_delay(wait).set_trans(Tween.TRANS_SINE)
	t.tween_property(c, "turn", 0.0, 0.15).set_trans(Tween.TRANS_SINE)


func _turn(dir: float) -> void:
	_txt.queue_redraw()
	M.from(_txt, Vector2(34.0 * dir, 0.0), 0.24)


## 亮了几盏变了：从现在画着的往上一盏盏点
func sync() -> void:
	var to := Store.aw(id())
	if to > _aw:
		_sel = to - 1
		_aw = to
		_light(_sel)
	else:
		_aw = to
		_txt.queue_redraw()
	for c in _lamps:
		c.queue_redraw()


func _light(i: int) -> void:
	Sfx.play("awaken", -6.0)
	Sfx.play("ui_unlock", -8.0)
	var c := _lamps[i]
	_nudge(c, 0.1)
	M.pop(c, Vector2(1.08, 1.08), 0.34)
	var at := c.position + _bulb(c)
	for k in 3:
		_ripple(at, 0.09 * float(k), k)
	_turn(1.0)
	g.call("cheer")
	g.call("rest", "亮了")


## 一圈波纹：画一次，放大到盖过整张纸，一路变淡
func _ripple(at: Vector2, wait: float, k: int) -> void:
	var s := 300.0
	var c: Cell = g.call("raw", func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var o := sz * 0.5
		pen.band(o, s - 7.0, s, 0.0, TAU, Color(VK.ACCENT, 0.9))
		pen.band(o, s - 15.0, s - 12.0, 0.0, TAU, Color(K.ACC_L, 0.8))
		pen.radial(o, s * 0.6, s - 15.0, Color(VK.ACCENT, 0.0), Color(VK.ACCENT, 0.14)), Rect2(at - Vector2(s, s), Vector2(s, s) * 2.0), self)
	c.pivot_offset = Vector2(s, s)
	c.zoom = Vector2(0.12, 0.12)
	c.modulate.a = 0.0
	var t := M.tw(c).set_parallel()
	t.tween_property(c, "modulate:a", 1.0 - 0.25 * float(k), 0.03).set_delay(wait)
	t.tween_property(c, "zoom", Vector2.ONE * 3.4, 0.62).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(c, "modulate:a", 0.0, 0.34).set_delay(wait + 0.26)
	t.chain().tween_callback(c.queue_free)


## 觉醒键没到级之前，这页点亮的还用不上，先说几级能用
func note() -> String:
	if Unl.has("awaken"):
		return "变身时攒满觉醒槽，按觉醒键，放的就是亮着的那几招"
	var need := int(g.call("shut_lv", id()))
	return "觉醒键 %d 级能用，%s" % [Unl.lv_of("awaken"), "这枚 %d 级才变得了身" % need if need > 0 else "灯可以先点亮"]


func actions() -> Array:
	if bool(g.call("waiting", "awaken")):
		return [["", "点着呢", "off", 200.0]]
	var p := Store.awaken_progress(id())
	if int(p[2]) == 0:
		return []          # 四盏都亮着，看得见，不用再摆一颗点不动的
	if Store.can_awaken(id()):
		return [["awaken", "觉醒", "go", 200.0]]
	return [["", "还差 %s 碎片" % VK.fmt_int(int(p[2]) - int(p[1])), "off", 250.0]]


func tap(what: String, _p: Vector2) -> bool:
	if what == "awaken":
		var page: Node = g.get("page")
		page.call("run", "awaken", [id()])
		page.call("refresh_bars")
		return true
	if not what.begins_with("lamp:"):
		return false
	var i := int(what.trim_prefix("lamp:"))
	_nudge(_lamps[i], 0.07)
	if i != _sel:
		var on := 1.0 if i > _sel else -1.0
		_lamps[_sel].queue_redraw()
		_sel = i
		_lamps[i].queue_redraw()
		Sfx.play("ui_tab", -10.0)
		_turn(on)
	return true


# ==================================================================== 画
## 灯泡在这一块里的哪儿
func _bulb(c: Cell) -> Vector2:
	return Vector2(c.size.x * 0.5, c.size.y * 0.42 + float(DROP[c.i]) * R / 58.0)


func _paint_lamp(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var i := c.i
	var sk := id()
	var o := _bulb(c)
	var on := i < _aw
	var next := i == _aw
	var p := Store.awaken_progress(sk)
	# 绳、灯座
	pen.draw_line(Vector2(o.x, -40.0), Vector2(o.x, o.y - R - 20.0), K.INK, 5.0)
	if on:
		# 一圈圈往外变小的网点当光
		for ring in 3:
			var n := 20 + ring * 4
			for j in n:
				var d := Vector2.from_angle(TAU * (float(j) + 0.5 * float(ring % 2)) / float(n))
				if ring == 0 or d.y < 0.72:      # 底下要写名字，光不往那儿铺
					pen.circle(o + d * (R + 17.0 + 14.0 * float(ring)), 5.0 - 1.4 * float(ring), K.AMB)
	pen.poly(Cap.rr(Rect2(o.x - 23.0, o.y - R - 26.0, 46.0, 34.0), 10.0), K.INK)
	if i == _sel:
		pen.circle(o + Vector2(3.0, 4.0), R + 8.0, K.HOT)
		pen.circle(o, R + 8.0, K.GO)
	pen.circle(o, R, K.HOT if on else Color("bcc2d0"))
	if next and int(p[1]) > 0:
		pen.band(o, R - 9.0, R, -PI * 0.5, -PI * 0.5 + TAU * minf(float(p[1]) / float(p[2]), 1.0), VK.ACCENT)
	pen.circle(o, R - 9.0, K.HOT if on else K.HEAD)
	if on:
		# 玻璃上一道反光
		pen.draw_arc(o, R - 13.0, PI * 1.08, PI * 1.42, 10, Color(1, 1, 1, 0.75), 6.0)
	K.flat(pen, Inh.skill_glyph(sk, i, true), o.x, o.y + 1.0, 46, K.INK if on or next else K.GONE, 1)
	if not on and not next:
		K.lock(pen, o + Vector2(R, R) * 0.72, 17.0)
	var y := o.y + R + 50.0
	K.fit(pen, str(Inh.skill_row(sk, i)["awake_name"]), o.x, y, 27, sz.x - 18.0, K.INK if on or next else OFF_INK, 1)
	y += 40.0
	if on:
		K.check(pen, Vector2(o.x - 28.0, y), 11.0, VK.ACCENT, PAPER)
		K.flat(pen, "亮了", o.x - 10.0, y, 22, K.INK_SUB)
	elif next:
		K.tag(pen, Vector2(o.x, y), "%s／%s" % [VK.fmt_int(mini(int(p[1]), int(p[2]))), VK.fmt_int(int(p[2]))], 21, float(p[1]) / float(p[2]))
	c.hits.append(["lamp:%d" % i, Rect2(4.0, o.y - R - 30.0, sz.x - 8.0, R * 2.0 + 150.0)])


func _paint_txt(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var sk := id()
	var row := Inh.skill_row(sk, _sel)
	var on := _sel < _aw
	var x0 := 36.0
	var w := sz.x - x0 * 2.0
	# 亮了的底下没有价钱那行，字往中间落
	var y := 54.0 + (sz.y - 236.0) * 0.2 + (26.0 if on else 0.0)
	var kr := Rect2(x0, y - 20.0, 40.0, 40.0)
	K.soft(pen, kr, K.HOT if on else Color("3a4473"), 11.0)
	K.flat(pen, key_of(_sel), kr.get_center().x, kr.get_center().y, 24, K.INK if on else Color.WHITE, 1)
	# 原来叫什么 → 变成什么
	var x := kr.end.x + 34.0 + K.flat(pen, str(row["name"]), kr.end.x + 18.0, y, 28, Color("a9b4d6"))
	pen.draw_polyline(PackedVector2Array([Vector2(x, y - 9.0), Vector2(x + 10.0, y), Vector2(x, y + 9.0)]), K.HOT_L, 4.5)
	K.fit(pen, str(row["awake_name"]), x + 28.0, y, 38, x0 + w - x - 28.0, Color.WHITE)
	y += 56.0
	var text := Text.line(sk, _sel, true) + ("放完变身也结束。" if bool(row["finisher"]) else "")
	for s in K.wrap(text, 27, w, 2):
		K.flat(pen, s, x0, y, 27, Color("dfe4f3"))
		y += 38.0
	if on:
		return
	y = sz.y - 44.0
	var p := Store.awaken_progress(sk)
	if _sel > _aw:
		K.fit(pen, "按顺序亮，先点「%s」" % str(Inh.skill_row(sk, _aw)["awake_name"]), x0, y, 24, w, Color("a9b4d6"))
		return
	var need := int(p[2])
	var have := int(p[1])
	pen.icon(MArt.icon("awaken_shard"), Vector2(x0 + 18.0, y), 40.0)
	var br := Rect2(x0 + 48.0, y - 10.0, 200.0, 20.0)
	K.soft(pen, br, Color("3a4473"), 10.0)
	if have > 0:
		K.soft(pen, Rect2(br.position, Vector2(maxf(br.size.x * minf(float(have) / float(need), 1.0), 20.0), 20.0)), K.GO if have >= need else VK.ACCENT, 10.0)
	x = br.end.x + 18.0
	var s := "花 %s 碎片点亮，手里有 %s" % [VK.fmt_int(need), VK.fmt_int(have)] if have >= need \
			else "还差 %s 碎片，搜点、打首领、做每日都给" % VK.fmt_int(need - have)
	K.fit(pen, s, x, y, 24, x0 + w - x, K.GO if have >= need else Color("a9b4d6"))
