extends "res://scripts/season/sp_kit.gd".Section
## SEASON-01 解锁都市计划：左边一张安静的画，右边两张卡，成长 ¥68 是蓝的，典藏 ¥128 是橙的。已经有成长的只剩一张升级卡。
## 只有卡底那条价钱能下单，中间那排图标点开是清单。
## 付款是占位的：下单、确认都走服务端，收银台写明不扣钱；正式接支付时只换收银台那一步。故意不写 class_name。

const K := preload("res://scripts/season/sp_kit.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Art := preload("res://scripts/season/sp_art.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const NIGHT := Color("070e2b")    # 画的底色，画铺不到的地方接着用
const CARD_W := 540.0
const BAR_H := 70.0

var s := {}
var _bg: Control
var _art: TextureRect
var _over: Control
var _wait := 0.0
var _art_tw: Tween
var _calm := false               # 两张卡都停稳了


func layout(v: Vector2) -> void:
	size = v
	position = Vector2.ZERO
	if not s.is_empty():
		_make()


func build(st: Dictionary) -> void:
	s = st
	_make()


func _make() -> void:
	for c: Cell in cells:
		c.queue_free()
	cells.clear()
	if _bg == null:
		_bg = _layer(Control.new())
		_bg.draw.connect(func() -> void: _bg.draw_rect(Rect2(Vector2.ZERO, _bg.size), NIGHT))
		_art = _layer(TextureRect.new()) as TextureRect
		_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art.modulate.a = 0.0
		_over = _layer(Control.new())
		_over.draw.connect(_draw_over)
	for c: Control in [_bg, _over]:
		c.size = size
		c.queue_redraw()
	_place_art()
	var side := 40.0 + float(page.call("inset"))
	var x := size.x - side - CARD_W
	add(_paint_title, Rect2(side + 8.0, size.y - 168.0, x - side - 60.0, 130.0))
	if int(s["tier"]) == 0:
		var y := (size.y - 712.0) * 0.5 + 26.0
		_offer("plus", Rect2(x, y, CARD_W, 336.0))
		_offer("max", Rect2(x, y + 358.0, CARD_W, 354.0))
	else:
		_offer("up", Rect2(x, (size.y - 330.0) * 0.5, CARD_W, 330.0))
	add(_paint_back, Rect2(size.x - side - 64.0, 12.0, 72.0, 72.0))


func _layer(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## 人和鸽子占画的左边三分之二，摆在卡片左边那块的正中，底下留一截放字
func _place_art() -> void:
	if _art_tw != null:
		_art_tw.kill()
	if _art.texture == null:
		return
	var room := size.x - CARD_W - 60.0
	var t := Vector2(_art.texture.get_size())
	var h := size.y - 120.0
	_art.size = t * minf(h / t.y, room / (t.x * 0.66))
	_art.position = Vector2(room - _art.size.x * 0.66, h - _art.size.y) * 0.5


func _offer(sku: String, r: Rect2) -> void:
	var c := add(_paint_offer, r)
	c.at = sku
	# 价钱那条单独一块：按下去、等回执只重画它
	var b := Cell.new()
	b.at = sku
	b.position = Vector2(0.0, r.size.y - BAR_H)
	b.size = Vector2(r.size.x, BAR_H)
	b.paint = _paint_price
	c.add_child(b)


## 整页从底下升上来（页面管），两张卡接着从右边甩进来，笔刷跟着贵的那张
func enter(_dir: int, _wait_s := 0.0) -> void:
	var n := 0
	for c in cells:
		if c.at == "":
			continue
		var at := 0.04 + 0.08 * float(n)
		c.pivot_offset = c.size * 0.5
		c.turn = 0.06
		M.from(c, Vector2(CARD_W + 120.0, 0.0), 0.3, at, true)
		M.tw(c).tween_property(c, "turn", 0.0, 0.34).set_delay(at).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		n += 1
	M.from(_over, Vector2(CARD_W + 260.0, 0.0), 0.36, 0.1)
	M.show(cells[0], 0.12, 0.12)
	M.from(cells[0], Vector2(-90.0, 0.0), 0.24, 0.12)
	M.after(self, 0.54, func() -> void: _calm = true)


func _process(dt: float) -> void:
	# 趁空先读好了就跟着进场；没有的话等两张卡滑到位再读，不抢那几帧
	_wait += dt
	if not bool(page.call("pack_ready")) or (not _calm and not bool(page.call("held", "shop"))):
		return
	set_process(false)
	_art.texture = page.call("big", "shop")
	_place_art()
	# 压暗一点，别抢卡片和标题
	if _wait < 0.1:
		_art.modulate.a = 0.94      # 早就读好了，跟着整页一起升上来
	else:
		M.tw(_art).tween_property(_art, "modulate:a", 0.94, 0.16)
	_art_tw = M.from(_art, Vector2(-150.0, 0.0), 0.34)
	if page.call("tone") == null:
		# 卡上的鸽子脸和笔刷
		page.call("late", func() -> void:
			page.call("big", "tone")
			_over.queue_redraw()
			redraw())


func sync(_old: Dictionary) -> void:
	var was := int(s["tier"])
	s = S.state()
	if int(s["tier"]) != was:
		_make()
	else:
		redraw()


func redraw() -> void:
	super()
	busy("")


func busy(_key: String) -> void:
	for c in cells:
		if c.at != "":
			(c.get_child(0) as Cell).queue_redraw()


## 按下、松开的是哪颗就画哪颗
func hover(id: String) -> void:
	for c in cells:
		if c.at == "":
			continue
		if id == "buy:" + c.at:
			(c.get_child(0) as Cell).queue_redraw()
		elif id == "loot:" + c.at:
			c.queue_redraw()
	if id == "shop_x":
		cells.back().queue_redraw()


func tap(id: String, _at: Vector2) -> bool:
	if id.begins_with("loot:"):
		var plus := id == "loot:plus"
		page.call("pop_list", "进阶档 60 级一共给" if plus else "升完当场能领的", _inside(id.trim_prefix("loot:")))
		return true
	if not id.begins_with("buy:"):
		return false
	if int(s["pay"]) == 0:
		page.call("deny", "PAY_CLOSED")
	else:
		page.call("ask", {"op": "order", "sku": id.trim_prefix("buy:"), "n": 1}, "order", size * 0.5)
	return true


## 送的等级里真能升上去的，升过头的一级折一箱
func _gain(sku: String) -> int:
	return clampi(S.LEVELS - int(s["lv"]), 0, int(S.Rules.RULES["SKU"][sku]["levels"]))


## 卡中间那排：成长是进阶档一整季的，典藏和升级是升这几级当场开出来的
func _inside(sku: String) -> Array[Array]:
	if sku == "plus":
		return S.items(S.total(s, true, 0, S.LEVELS))
	var lv := int(s["lv"])
	var up := _gain(sku)
	var out := S.items(S.both(s, lv, lv + up))
	var over := int(S.Rules.RULES["SKU"][sku]["levels"]) - up
	if over > 0:
		out.append(["box", "", over])
	return out


# ====================================================================
# 画
# ====================================================================

func _draw_over() -> void:
	# 贵的那张后面几道橙笔刷，左头露出来一截，别盖到鸽子
	var tone: Texture2D = page.call("tone")
	if tone == null:
		return
	for c in cells:
		if c.at in ["max", "up"]:
			var r := Rect2(c.position - Vector2(118.0, 44.0), Vector2(size.x - c.position.x + 200.0, c.size.y + 88.0))
			K.cut(_over, K.rect(Rect2(Vector2.ZERO, size)), r, tone, Art.TONES["brush"], K.HOT)


func _paint_title(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var tx := "解锁" + Txt.NAME if int(s["tier"]) == 0 else "升级" + Txt.TIER[2]
	K.flat(pen, tx, 0.0, 34.0, 54, Color.WHITE, 0, K.big(tx))
	var lv := int(s["lv"])
	var line := "%s还剩 %s" % [Txt.season(int(s["s"])), Txt.Q.left(S.left_ms(s))]
	if int(s["tier"]) == 0 and lv > 0:
		line = "你在 %d 级，解锁后当场补领 %d 格。" % [lv, lv] + line
	K.fit(pen, line, 2.0, 88.0, 22, sz.x, Color("d5dbea"))
	if int(s["pay"]) == 1:
		K.flat(pen, "测试环境，付款是演示，不会扣钱", 2.0, 120.0, 17, K.TXT_SUB)


func _paint_offer(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var sku := c.at
	var big := sku != "plus"
	var info: Dictionary = S.Rules.RULES["SKU"][sku]
	var lv := int(s["lv"])
	var up := _gain(sku)
	var over := int(info["levels"]) - up
	pen.poly(Transform2D(0.0, Vector2(7.0, 8.0)) * Cap.rr(Rect2(Vector2.ZERO, sz), 24.0), K.GO if big else VK.ACCENT)
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz).grow(2.5), 26.5), K.HOT if big else K.WIRE)
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz), 24.0), K.PANEL)
	# 底纹：卡角上一张大鸽子脸
	pen.flush(c)
	var tone: Texture2D = page.call("tone")
	if tone != null:
		var at := Rect2(sz.x - 297.0, -66.0, 330.0, 330.0) if big else Rect2(sz.x - 215.0, -30.0, 250.0, 250.0)
		K.cut(c, Cap.rr4(Rect2(0.0, 0.0, sz.x, sz.y - BAR_H - 102.0), 24.0, 24.0, 0.0, 0.0), at, tone, Art.TONES["face_b" if big else "face_a"], Color(0.72, 0.82, 1.0, 0.15) if big else Color(1, 1, 1, 0.13))
	K.flat(pen, Txt.TIER[1 if sku == "plus" else 2], 28.0, 46.0, 38, Color.WHITE, 0, Cap.slant())
	# 几条好处
	var g := S.total(s, true, 0, S.LEVELS)
	var v := {"pull": floori(int(g["d"]) / 100.0), "lv": up, "box": over}
	var y := 92.0
	if not big:
		for i in 2:
			K.flat(pen, Txt.fill(Txt.PERK_PLUS[i], v), 28.0, 85.0 + 28.0 * float(i), 20, Color("d5dbea"))
	else:
		if sku == "max":
			K.flat(pen, Txt.PERK_MAX[0], 28.0, y, 20, Color("d5dbea"))
			y += 36.0
		var w := K.flat(pen, Txt.fill(Txt.PERK_MAX[1 if up > 0 else 2], v), 28.0, y, 24, K.GO)
		if up > 0:
			# 升过头的不白给，一级折一箱
			K.flat(pen, "%d 级 → %d 级%s" % [lv, lv + up, "，外加 %d 箱补给" % over if over > 0 else ""], 28.0 + w + 18.0, y, 20, Color("d5dbea"))
	# 里头有什么
	var q := Rect2(16.0, sz.y - BAR_H - 16.0 - 104.0, sz.x - 32.0, 104.0)
	pen.poly(Cap.rr(q, 18.0), K.BLACK)
	var list := _inside(sku)
	var x0 := q.position.x
	if up > 0:
		# 头一格写升几级，竖线后面是这几级开出来的
		var b := Rect2(q.position + Vector2(16.0, 16.0), Vector2(72.0, 72.0))
		pen.poly(Cap.rr(b, 16.0), K.GO)
		K.flat(pen, "+%d" % up, b.get_center().x, b.get_center().y - 9.0, 30, K.INK, 1)
		K.flat(pen, "级", b.get_center().x, b.get_center().y + 20.0, 16, K.INK, 1)
		pen.poly(Cap.rr(Rect2(b.end.x + 15.0, b.position.y + 8.0, 2.0, 56.0), 1.0), K.WIRE)
		x0 = b.end.x + 22.0
	# 放不下的收进最后一格，点开是清单
	var room_n := 5 if up > 0 else 6
	var n := list.size() if list.size() <= room_n else room_n - 1
	var step := (q.end.x - x0 - 6.0) / float(room_n)
	if n < list.size():
		var m := Vector2(x0 + step * (float(n) + 0.5), q.get_center().y)
		pen.poly(Cap.rr(Rect2(m - Vector2(36.0, 36.0), Vector2(72.0, 72.0)), 16.0), Color("34373f") if int(page.call("hot", "loot:" + sku)) == 2 else K.PANEL)
		K.flat(pen, "全部", m.x, m.y - 13.0, 19, Color.WHITE, 1)
		K.flat(pen, "%d 样" % list.size(), m.x, m.y + 13.0, 17, K.TXT_SUB, 1)
	var each: Array = []
	if big and up == 0:
		# 满级了只剩补给箱，一格孤零零的，写成一行说清楚
		each.append([q.position + Vector2(62.0, 45.0), 72.0, list[0], false])
		var tx := q.position.x + 124.0
		K.flat(pen, Art.title(list[0]), tx, q.get_center().y - 15.0, 24)
		K.flat(pen, "每箱 %s 信用点，段位越高给得越多" % VK.fmt_int(int(S.Rules.RULES["BOX"]["credits"])), tx, q.get_center().y + 18.0, 18, K.TXT_SUB)
		n = 0
	for i in n:
		each.append([Vector2(x0 + step * (float(i) + 0.5), q.position.y + 45.0), 62.0, list[i], false])
	# 黑底上的数量牌要亮一档才看得见
	K.loot(pen, c, each, 1.0, Color("34373f"))
	c.hits.append(["loot:" + sku, q])
	c.hits.append(["buy:" + sku, Rect2(0.0, sz.y - BAR_H, sz.x, BAR_H)])


## 价钱：卡底一整条
func _paint_price(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var sku := c.at
	var big := sku != "plus"
	var shut := int(s["pay"]) == 0
	var down := int(page.call("hot", "buy:" + sku)) == 2
	var shape := Cap.rr4(Rect2(Vector2.ZERO, sz), 0.0, 0.0, 24.0, 24.0)
	pen.poly(shape, K.GONE if shut else ((K.HOT_D if down else K.HOT) if big else (VK.ACCENT_D if down else VK.ACCENT)))
	var tone: Texture2D = page.call("tone")
	if tone != null and not shut:
		pen.flush(c)
		K.cut(c, shape, Rect2(-20.0, -52.0, sz.x + 60.0, 170.0), tone, Art.TONES["brush"], Color(K.AMB, 0.6) if big else Color(1, 1, 1, 0.13))
	var price := "没开卖" if shut else ("下单中" if str(page.call("waiting")) == "order" else Txt.yuan(int(S.Rules.RULES["SKU"][sku]["fen"])))
	K.flat(pen, price, sz.x * 0.5, sz.y * 0.5, 34, K.INK if shut or big else Color.WHITE, 1)


func _paint_back(pen: HK.Pen, _sz: Vector2, c: Cell) -> void:
	var at := Vector2(36.0, 36.0)
	pen.circle(at, 28.0, K.WIRE)
	pen.circle(at, 26.0, Color("2c2f38") if int(page.call("hot", "shop_x")) == 2 else K.BLACK)
	pen.draw_line(at + Vector2(-8, -8), at + Vector2(8, 8), Color.WHITE, 4.5)
	pen.draw_line(at + Vector2(8, -8), at + Vector2(-8, 8), Color.WHITE, 4.5)
	c.hits.append(["shop_x", Rect2(Vector2.ZERO, Vector2(72.0, 72.0))])
