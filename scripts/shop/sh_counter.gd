extends "res://scripts/metro/mt_pane.gd"
## UI-01 商店这一屏。左边蓝牌子：四类竖着排，底下站着店长；右边一台自动贩卖机，橱窗里一层货（sh_goods / sh_order / sh_skins）。
## 进场接在公用转场（load_veil.gd）后头：菱形窗打开时卷帘门已经收了一半多，接着收完，货一件件掉到隔板上，店长跳出来搭话。
## 机器和牌子早就在那儿了，不再撞进来，也不从关着的门演起，不然像揭了两次幕。
## 换类：整层货往上或往下推一层。还没开放的那类卷帘门落下来，写几级开。故意不写 class_name。

const D := preload("res://scripts/shop/sh_data.gd")
const Deck := preload("res://scripts/shop/sh_deck.gd")
const DECKS := {
	"tool": preload("res://scripts/shop/sh_goods.gd"),
	"gear": preload("res://scripts/shop/sh_goods.gd"),
	"order": preload("res://scripts/shop/sh_order.gd"),
	"blade": preload("res://scripts/shop/sh_skins.gd"),
}

const LINTEL := 64.0             # 机器上沿的招牌多高
const SIDE := 20.0
const SILL := 34.0               # 下沿，中间是取货口
const ROUND := 26.0
const AJAR := 0.6                # 开窗那一下卷帘门已经收了多少

var s := {}                      # D.snap()
var cat := "tool"
var win := Rect2()               # 橱窗
var _rack: Control               # 一层层货挂这儿
var _deck: Deck
var _lock := 0                   # 现在这类几级开，开了是 0
var _door: Cell                  # 卷帘门
var _door_tw: Tween
var _frame: Cell
var _slot := Rect2()             # 四类那条槽
var _mark: Cell
var _cats: Cell
var _seg := 0.0
var _seg_tw: Tween
var _clerk: Cell
var _bubble: Cell
static var _said := -1           # 说到第几句，关了再开接着往下
var _held_c: Cell
var _mood := ""                  # 店长现在操心什么


# ==================================================================== 摆
func build(arg: Dictionary) -> void:
	s = D.snap()
	cat = str(arg.get("cat", "tool"))
	_lock = D.lock_lv(cat)
	var mx := LEFT_W + inset
	win = Rect2(mx + SIDE, LINTEL, size.x - mx - SIDE * 2.0 - inset, size.y - LINTEL - SILL)
	# 蓝牌子垫在机器底下多出一截，机器左边那两个圆角才压得住它
	var card := add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var r := Rect2(Vector2.ZERO, sz)
		K.box(pen, r, VK.ACCENT)
		K.stamp(pen, "half", Rect2(sz - Vector2(560.0, 560.0), Vector2(560.0, 560.0)), r, Color(1, 1, 1, 0.12)), Rect2(0.0, 0.0, mx + K.SHEET, size.y))
	var wall := add(_paint_wall, win.grow(2.0))
	_rack = Control.new()
	_rack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rack)
	_door = add(_paint_door, win)
	_door.visible = _lock > 0
	_frame = add(_paint_frame, Rect2(mx, 0.0, size.x - mx, size.y))
	var row := clampf(size.y * 0.087, 60.0, 76.0)
	_slot = Rect2(inset + 24.0, 22.0, LEFT_W - 48.0, row * float(D.CATS.size()) + 10.0)
	var track := add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var r := Rect2(Vector2.ZERO, sz)
		pen.poly(Cap.rr(r, 40.0), K.BLACK), _slot)
	_mark = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.plate(pen, K.tilt(Rect2(6.0, 0.0, sz.x - 12.0, sz.y), 999.0, 0.12), K.GO, K.HOT, Vector2(4.0, 5.0)), Rect2(_slot.position.x - 4.0, 0.0, _slot.size.x + 8.0, row + 2.0))
	_mark.pivot_offset = _mark.size * 0.5
	_cats = add(_paint_cats, _slot)
	_seg_to(float(D.at(cat)), true)
	var big := clampf(size.y - _slot.end.y - 84.0, 330.0, minf(LEFT_W + inset, 400.0))
	_clerk = add(_paint_clerk, Rect2(inset * 0.5 + (LEFT_W - big) * 0.5 + 8.0, size.y - big + 6.0, big, big))
	_clerk.pivot_offset = Vector2(big * 0.5, big * 0.96)
	_bubble = add(_paint_bubble, Rect2(inset + 14.0, _clerk.position.y - 62.0, LEFT_W - 28.0, 84.0))
	_bubble.pivot_offset = Vector2(150.0, 84.0)
	_talk()
	if _lock == 0:
		_deck = _make(arg.get("deck", {}))
	# 一帧画一块：机器和牌子先画，货在后
	var first: Array[Cell] = [card, wall, _frame, _door, track, _mark, _cats, _clerk]
	for c in cells:
		if not first.has(c):
			first.append(c)
	cells = first


func keep() -> Dictionary:
	return {"cat": cat, "deck": _deck.keep() if _deck != null else {}}


func _make(k: Dictionary) -> Deck:
	var d: Deck = (DECKS[cat] as GDScript).new()
	_rack.add_child(d)
	d.setup(self, cat, win)
	d.build(k)
	return d


func enter(_dir: int, wait := 0.0) -> void:
	if _lock == 0:
		_roll(true, wait, AJAR)
		_deck.land(wait)
	_hop(wait, Vector2(-330.0, 0.0), 90.0, 0.25)
	M.show(_bubble, 0.05, wait + 0.28)
	M.pop(_bubble, Vector2(0.4, 0.2), 0.16, wait + 0.28)


# ==================================================================== 换类
func turn_to(to: String) -> void:
	if to == cat:
		return
	var dir := 1.0 if D.at(to) > D.at(cat) else -1.0
	cat = to
	Sfx.play("ui_tab", -8.0)
	if _seg_tw != null:
		_seg_tw.kill()
	_seg_tw = M.tw(_mark)
	_seg_tw.tween_method(_seg_to, _seg, float(D.at(cat)), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_seg_tw.tween_callback(_seg_to.bind(float(D.at(cat)), true))
	_change(dir)
	_talk()
	page.call("refresh_bars", true)


## 换上现在这类：开着的整层推走，没开放的拉下卷帘门
func _change(dir: float) -> void:
	var was := _lock
	var old := _deck
	_lock = D.lock_lv(cat)
	_deck = null
	_frame.queue_redraw()
	if old != null:
		cells = cells.filter(func(c: Cell) -> bool: return not old.mine.has(c))
		var t := M.tw(old)
		if _lock > 0:
			t.tween_interval(0.3)
		else:
			t.tween_property(old, "position:y", -size.y * dir, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
		t.tween_callback(old.queue_free)
	if _lock > 0:
		_door.queue_redraw()
		if was == 0:
			_roll(false, 0.0)
		return
	_deck = _make({})
	for c in _deck.mine:
		page.call("late_cell", c)
	if was > 0:
		_roll(true, 0.04)
		_deck.land(0.08)
		return
	_deck.position.y = size.y * dir
	M.tw(_deck).tween_property(_deck, "position:y", 0.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 卷帘门：up 往上收，不然落下来磕一下。ajar = 从已经收了几成的地方接着收。
## 同时只走一段：门还没收完又点了没开放的那类，前一段要停掉
func _roll(up: bool, wait: float, ajar := 0.0) -> void:
	var off := Vector2(0.0, -win.end.y - 8.0)
	if _door_tw != null:
		_door_tw.kill()
	var t := M.tw(_door)
	_door_tw = t
	_door.visible = true
	if up:
		_door.slip = off * ajar
		var how := Tween.EASE_IN if ajar == 0.0 else Tween.EASE_OUT      # 收到一半接着收的，本来就在动
		t.tween_property(_door, "slip", off, 0.24).set_delay(wait).set_ease(how).set_trans(Tween.TRANS_QUAD)
		t.tween_callback(func() -> void: _door.visible = _lock > 0)
		return
	_door.slip = off
	t.tween_property(_door, "slip", Vector2.ZERO, 0.2).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(func() -> void: Sfx.play("thud", -12.0))
	t.tween_property(_door, "slip", Vector2(0.0, -14.0), 0.06).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_property(_door, "slip", Vector2.ZERO, 0.07).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


func _seg_to(v: float, still := false) -> void:
	var k := 0.0 if still else minf(absf(v - _seg) * 1.6, 0.4)
	_seg = v
	_mark.position.y = _slot.position.y + 4.0 + (_slot.size.y - 10.0) / float(D.CATS.size()) * v
	_mark.zoom = Vector2(1.0 - k * 0.2, 1.0 + k)
	_cats.queue_redraw()


# ==================================================================== 店长
func _hop(wait := 0.0, from := Vector2.ZERO, high := 46.0, secs := 0.3) -> void:
	_clerk.slip = from
	var t := M.tw(_clerk)
	t.tween_method(func(k: float) -> void: _clerk.slip = from * (1.0 - k) - Vector2(0.0, high * 4.0 * k * (1.0 - k)), 0.0, 1.0, secs).set_delay(wait)
	t.tween_property(_clerk, "zoom", Vector2(1.06, 0.93), 0.05)
	t.tween_property(_clerk, "zoom", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 要紧的先说：断线、没开放、仓库满、没几个钱，都没有就说这一类的
func _worry() -> String:
	if _off():
		return "off"
	if _lock > 0:
		return "lock"
	if int(s["free"]) < 1 and cat != "blade":
		return "full"
	return "poor" if int(s["money"]) < 160 else cat


## 换一句话。不给就说现在操心的那句
func _talk(key := "") -> void:
	_mood = _worry()
	if key == "":
		key = _mood
	var list: Array = D.TALK[key]
	_said = (_said + 1) % 1000
	var line: String = list[_said % list.size()]
	if _bubble.e == line:
		return
	_bubble.e = line
	_bubble.queue_redraw()


func _say(key := "") -> void:
	_talk(key)
	M.pop(_bubble, Vector2(0.6, 0.5), 0.2)


## 买成了、换上了
func bought(what: String) -> void:
	if _deck != null:
		_deck.bought(what)
	_hop()
	_say("bye")


# ==================================================================== 账号、按钮
func _off() -> bool:
	return str((page.get("trade") as Object).call("can")) == "OFFLINE"


func sync(_r: Dictionary) -> void:
	s = D.snap()
	_cats.queue_redraw()
	if D.lock_lv(cat) != _lock:
		_change(1.0)
	else:
		_frame.queue_redraw()
		if _deck != null:
			_deck.sync()


func note() -> String:
	if _mood != _worry():
		_say()
	if _mood == "off":
		return "断线了，连上再买"
	if _lock > 0:
		return ""
	if cat == "blade":
		return "收了 %d／%d 套" % [(s["own"] as Array).size(), D.Ws.ORDER.size()]
	return "背包还空 %d 格" % int(s["free"]) if int(s["free"]) > 0 else "背包满了"


func actions() -> Array:
	if _lock > 0:
		return []
	var out: Array = _deck.actions() if _deck != null else []
	if _off():
		return [["", "断线了", "off"]] if not out.is_empty() else []
	if cat != "blade" and int(s["free"]) < 1:
		out.append(["stash", D.room_go()[0], "pay"])
	return out


func tap(id: String, _p: Vector2) -> bool:
	if id.begins_with("cat:"):
		turn_to(id.trim_prefix("cat:"))
	elif id == "clerk":
		_hop()
		_say()
		Sfx.play("ui_click", -10.0)
	elif id == "stash":
		page.call("leave_to", D.room_go()[1])
	else:
		return _deck != null and _deck.tap(id)
	return true


## 按住缩一点，松开往前顶一下再落回去
func hover(id: String) -> void:
	if int(page.call("hot", id)) == 2:
		for c in cells:
			if c.get_parent() != self and c.hits.any(func(h: Array) -> bool: return h[0] == id):
				_held_c = c
				M.press(c, true)
	elif is_instance_valid(_held_c):
		var c := _held_c
		_held_c = null
		var t := M.tw(c)
		t.tween_property(c, "zoom", Vector2(1.045, 1.045), 0.09).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t.tween_property(c, "zoom", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


# ====================================================================
# 画
# ====================================================================

## 橱窗里的后墙：顶上一条灯
func _paint_wall(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), K.STAGE, Color("0f1636"))
	K.box(pen, Rect2(0.0, 0.0, sz.x, 130.0), Color(0.56, 0.7, 1.0, 0.3), Color(0.56, 0.7, 1.0, 0.001))
	var w := sz.y * 1.2
	K.stamp(pen, "vend", Rect2(sz.x - w * 0.8, -w * 0.05, w, w), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.035))


## 机器外壳：中间挖一个圆角橱窗。上沿是招牌和这一类的规矩，下沿一个取货口
func _paint_frame(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var w := Rect2(win.position - c.position, win.size)
	K.soft4(pen, Rect2(0.0, 0.0, sz.x, w.position.y), K.HEAD, K.SHEET, 0.0, 0.0, 0.0)
	K.soft4(pen, Rect2(0.0, w.end.y, sz.x, sz.y - w.end.y), K.ROW_B, 0.0, 0.0, 0.0, K.SHEET)
	var side := Rect2(0.0, w.position.y, w.position.x, w.size.y)
	Deck.shade(pen, K.rect(side), side, K.HEAD, K.ROW_B)      # 和上下两块一样带抗锯齿边，不然左边线上有个台阶
	K.box(pen, Rect2(w.end.x, w.position.y, sz.x - w.end.x, w.size.y), K.HEAD, K.ROW_B)
	for i in 4:
		var k := w.position + Vector2(w.size.x if i in [1, 2] else 0.0, w.size.y if i > 1 else 0.0)
		var o := k + Vector2(-ROUND if i in [1, 2] else ROUND, -ROUND if i > 1 else ROUND)
		var p := PackedVector2Array([k])
		for j in 9:
			p.append(o + Vector2.from_angle(PI + PI * 0.5 * (float(i) + float(j) / 8.0)) * ROUND)
		pen.poly(p, K.HEAD if i < 2 else K.ROW_B)
	pen.outline(Cap.rr(w.grow(2.0), ROUND + 2.0), K.BLACK, 6.0)
	var m := Rect2(w.get_center().x - 150.0, w.end.y + 11.0, 300.0, 14.0)
	pen.poly(Cap.rr(m, 7.0), K.BLACK)
	var y := w.position.y * 0.5 - 1.0
	var t := K.flat(pen, "咕咕小卖部", w.position.x + 8.0, y, 34, K.INK, 0, Cap.slant())
	K.flat(pen, D.rule(cat, s), w.position.x + t + 34.0, y + 2.0, 24, K.INK_SUB)


## 卷帘门：一条条横板。没开放时中间挂一块牌子
func _paint_door(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var y := 0.0
	while y < sz.y:
		var h := minf(40.0, sz.y - y)
		K.box(pen, Rect2(0.0, y, sz.x, h), Color("8ea6ea"), Color("6c86d8"))
		K.box(pen, Rect2(0.0, y + h - 4.0, sz.x, 4.0), Color("4059ad"))
		y += 40.0
	K.box(pen, Rect2(0.0, sz.y - 26.0, sz.x, 26.0), K.BLACK)
	var w := sz.y * 1.05
	pen.flush(c)
	K.stamp(pen, "bag", Rect2(sz.x * 0.5 - w * 0.5, sz.y * 0.5 - w * 0.52, w, w), Rect2(Vector2.ZERO, sz), Color(K.PANEL, 0.16))
	if _lock < 1:
		return
	pen.flush(c)
	var r := Rect2(sz * 0.5 - Vector2(230.0, 120.0), Vector2(460.0, 214.0))
	var tilt := Transform2D(-0.035, sz * 0.5) * Transform2D(0.0, -sz * 0.5)
	pen.poly(tilt * Transform2D(0.0, Vector2(7.0, 8.0)) * Cap.rr(r, 26.0), K.HOT)
	pen.poly(tilt * Cap.rr(r, 26.0), K.BLACK)
	K.icon(pen, "lock", Vector2(sz.x * 0.5, r.position.y + 62.0), 54.0, K.GO, K.BLACK)
	var t := "%d 级开放" % _lock
	pen.text(VK.big(Cap.slant(), t), t, sz.x * 0.5, r.position.y + 132.0, 56, Color.WHITE, 1)
	K.flat(pen, "现在 %d 级" % int(s["lv"]), sz.x * 0.5, r.position.y + 180.0, 24, K.TXT_SUB, 1)


func _paint_cats(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var h := (sz.y - 10.0) / float(D.CATS.size())
	for i in D.CATS.size():
		var id := str(D.CATS[i][0])
		var r := Rect2(0.0, 5.0 + h * float(i), sz.x, h)
		var on := clampf(1.0 - absf(_seg - float(i)) * 1.6, 0.0, 1.0)
		var need := D.lock_lv(id)
		var ink := (K.TXT_OFF if need > 0 else Color.WHITE).lerp(K.INK, on)
		var y := r.get_center().y
		K.stamp(pen, str(D.CATS[i][2]), Rect2(34.0, y - 21.0, 42.0, 42.0), r.grow(20.0), ink)
		K.flat(pen, str(D.CATS[i][1]), 98.0, y, 29, ink)
		if need > 0:
			var lv := D.lv_text(need)
			K.icon(pen, "lock", Vector2(sz.x - 24.0 - K.width(lv, 21) - 16.0, y), 22.0, ink, K.BLACK.lerp(K.GO, on))
			K.flat(pen, lv, sz.x - 24.0, y, 21, ink, 2)
		elif id == "blade" and (s["own"] as Array).size() < 2:
			Cap.badge(pen, Vector2(sz.x - 44.0, y), "新", 17.0)
		c.hits.append(["cat:" + id, r])


## 图里他朝左指，翻过来指着货架
func _paint_clerk(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var oval := PackedVector2Array()
	for i in 24:
		oval.append(Vector2(sz.x * 0.44, sz.y * 0.955) + Vector2.from_angle(TAU * float(i) / 24.0) * Vector2(sz.x * 0.33, 11.0))
	pen.poly(oval, Color(K.BLACK, 0.28))
	pen.draw_texture_rect(MArt.main("clerk"), Rect2(Vector2.ZERO, Vector2(-sz.x, sz.y)), false)
	c.hits.append(["clerk", Rect2(Vector2(sz.x * 0.08, sz.y * 0.05), sz * 0.86)])


func _paint_bubble(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var line := str(c.e)
	var w := minf(K.width(line, 22) + 44.0, sz.x)
	var r := Rect2(sz.x * 0.5 - w * 0.5, 4.0, w, 54.0)
	var tail := PackedVector2Array([Vector2(138.0, r.end.y - 4.0), Vector2(170.0, r.end.y - 4.0), Vector2(158.0, r.end.y + 19.0)])
	pen.poly(Cap.rr(r, 24.0), K.HEAD)
	pen.poly(tail, K.HEAD)
	K.fit(pen, line, r.get_center().x, r.get_center().y, 22, w - 24.0, K.INK, 1)
