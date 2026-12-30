extends "res://scripts/shop/sh_deck.gd"
## UI-01 商店的定制：上面一排选部位，底下八套选一套，右边一整块是做出来的那件。下单和价钱在页脚。
## 八套只写名字和两件的效果，四件的说明只有选中的那套才在右边展开（用户 2026-12-29：太密，说明字放大）。
## 品质和词条由服务端定，这里只交部位和套装。故意不写 class_name。

const PAD := 16.0
const GAP := 14.0
const EPIC_C := VK.Q_COL[3]
const NAVY := Color("26336e")    # 没选中的部位、右边写字的那截
const LINE := 34.0               # 右边说明一行多高

static var last := ["badge", "assault"]      # 上次选的，换类回来还在

var _slot := ""
var _set := ""
var _slots: Array[Cell] = []
var _sets: Array[Cell] = []
var _card: Cell
var _up := 0.0


func build(_k: Dictionary) -> void:
	_slot = last[0]
	_set = last[1]
	var p := win.grow(-PAD)
	var cw := clampf(p.size.x * 0.33, 370.0, 480.0)
	var w := p.size.x - cw - GAP
	var top := clampf(p.size.y * 0.15, 86.0, 120.0)
	var ids: Array = D.GearDefs.SLOTS
	var sw := (w - 10.0 * float(ids.size() - 1)) / float(ids.size())
	for i in ids.size():
		var c := put(_paint_slot, Rect2(p.position + Vector2((sw + 10.0) * float(i), 0.0), Vector2(sw, top)))
		c.e = ids[i]
		_slots.append(c)
	var sets: Array = D.GearDefs.SET_IDS
	var y := p.position.y + top + 18.0
	var h := (p.end.y - y - GAP * 3.0) * 0.25
	for i in sets.size():
		var c := put(_paint_set, Rect2(p.position.x + ((w - GAP) * 0.5 + GAP) * float(i % 2), y + (h + GAP) * floorf(i / 2.0), (w - GAP) * 0.5, h))
		c.e = sets[i]
		_sets.append(c)
	_card = put(_paint_card, Rect2(p.end.x - cw, p.position.y, cw, p.size.y))
	# 写字的那截从哪儿开始：对着左边哪一行的上沿，八套里最长的说明也放得下
	var most := 2
	for id: String in sets:
		most = maxi(most, _four(id, cw).size())
	for i: int in [2, 1, 0]:
		_up = y + (h + GAP) * float(i) - p.position.y
		if p.size.y - _up >= 114.0 + LINE * float(most):
			break


## 部位、套装一格格弹出来，右边那块推进来拍上
func land(wait: float) -> void:
	for i in _slots.size():
		M.from(_slots[i], Vector2(0.0, -80.0), 0.2, wait + 0.03 * float(i))
		M.show(_slots[i], 0.06, wait + 0.03 * float(i))
	for i in _sets.size():
		var at := wait + 0.05 + 0.03 * floorf(i / 2.0) + 0.02 * float(i % 2)
		M.pop(_sets[i], Vector2(0.8, 0.8), 0.2, at)
		M.show(_sets[i], 0.06, at)
	M.from(_card, Vector2(_card.size.x + PAD, 0.0), 0.24, wait + 0.06, true)


func actions() -> Array:
	var why := D.order_why()
	return [["", why, "off", 280]] if why != "" else [["order", "下单", "hot", 280, 0, D.Econ.order_price(int((pane.get("s") as Dictionary)["lv"]))]]


func tap(id: String) -> bool:
	if id.begins_with("slot:") and id != "slot:" + _slot:
		_slot = id.trim_prefix("slot:")
		for c in _slots:
			c.queue_redraw()
		# 八套的图跟着换部位，一帧换一张
		for c in _sets:
			page.call("late_cell", c)
		_turned()
	elif id.begins_with("set:") and id != "set:" + _set:
		_set = id.trim_prefix("set:")
		for c in _sets:
			c.queue_redraw()
		_turned()
	elif id == "order":
		page.call("deal", D.order(page, _slot, _set))
	else:
		return id.begins_with("slot:") or id.begins_with("set:")
	return true


func _turned() -> void:
	last = [_slot, _set]
	Sfx.play("ui_click", -8.0)
	_card.queue_redraw()
	M.pop(_card, Vector2(0.97, 0.97), 0.2)


func bought(_what: String) -> void:
	M.from(_card, Vector2(_card.size.x + 40.0, 0.0), 0.3, 0.0, true)


# ====================================================================
# 画
# ====================================================================

## 部位：深蓝的牌子，选中的翻成黄的，和左边四类、右上的页签一个意思
func _paint_slot(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	var on: bool = c.e == _slot
	if on:
		K.plate(pen, Cap.rr(r, K.SOFT), K.GO, K.HOT, Vector2(3.0, 5.0))
	else:
		K.soft(pen, r, NAVY)
	var s := minf(sz.y - 14.0, 68.0)
	var nm := D.Gear.slot_name(str(c.e))
	var x := maxf((sz.x - s - 6.0 - K.width(nm, 24)) * 0.5, 6.0)
	pen.icon(MArt.icon(D.Gear.icon_name({"kind": "gear", "slot": c.e, "set": "", "tier": 0})), Vector2(x + s * 0.5, sz.y * 0.5), s)
	K.fit(pen, nm, x + s + 6.0, sz.y * 0.5, 24, sz.x - x - s - 10.0, K.INK if on else Color.WHITE)
	c.hits.append(["slot:" + str(c.e), r.grow_individual(5.0, 8.0, 5.0, 8.0)])


func _paint_set(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var id := str(c.e)
	var d: Dictionary = D.GearDefs.SETS[id]
	var r := Rect2(Vector2.ZERO, sz)
	var on := id == _set
	if on:
		ring(pen, r, K.SOFT)
	K.soft(pen, r, Color.WHITE if on else K.ROW_A)
	var s := minf(sz.y - 24.0, 104.0)
	var b := Rect2(12.0, (sz.y - s) * 0.5, s, s)
	K.soft(pen, b, K.ROW_A.lerp(d["col"], 0.38), 10.0)
	pen.icon(MArt.icon(D.Gear.icon_name({"kind": "gear", "slot": _slot, "set": id, "tier": D.EPIC})), b.get_center(), s * 0.94)
	var x := b.end.x + 18.0
	var gap := clampf(sz.y * 0.18, 18.0, 25.0)
	K.flat(pen, str(d["name"]), x, sz.y * 0.5 - gap, 29, K.INK)
	var a := K.flat(pen, "2 件", x, sz.y * 0.5 + gap, 24, VK.ACCENT)
	K.fit(pen, str(d["two"]), x + a + 10.0, sz.y * 0.5 + gap, 24, sz.x - x - a - 24.0, K.INK if on else K.INK_SUB)
	c.hits.append(["set:" + id, r.grow(GAP * 0.5)])


## 凑齐四件的说明断成几行，w 是右边那块多宽
func _four(id: String, w: float) -> PackedStringArray:
	return even(str(D.GearDefs.SETS[id]["four"]), 25, w - 116.0, 4)


## 做出来的样子：紫底放那件，底下压一块深色写这一套凑齐了有什么、这周还剩几单
func _paint_card(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var x := 24.0
	var w := sz.x - x * 2.0
	var tx := x + 68.0
	var d: Dictionary = D.GearDefs.SETS[_set]
	var four := _four(_set, sz.x)
	var up := _up
	var b := Rect2(0.0, 0.0, sz.x, up + 20.0)
	var body := Cap.rr4(b, K.SOFT, K.SOFT, 0.0, 0.0)
	shade(pen, body, b, EPIC_C.lerp(Color.WHITE, 0.08), EPIC_C.lerp(K.BLACK, 0.12))
	pen.flush(c)
	var k := sz.x * 1.1
	K.cut(c, body, Rect2(sz.x - k * 0.96, up - k * 0.74, k, k), MArt.sheet(), MArt.print_at("half"), Color(1, 1, 1, 0.16))
	var it := D.order_item(_slot, _set)
	var s := minf(sz.x * 0.78, up - 108.0)
	var mid := Vector2(sz.x * 0.5, maxf(14.0 + s * 0.5, (up - 88.0) * 0.5))
	pen.icon(MArt.icon(D.Gear.icon_name(it)), mid + Vector2(s, s) * 0.035, s, Color(K.BLACK, 0.22))
	pen.icon(MArt.icon(D.Gear.icon_name(it)), mid, s)
	K.fit(pen, str(it["name"]), sz.x * 0.5, up - 66.0, 36, w, Color.WHITE, 1, Cap.slant())
	K.flat(pen, D.lv_text(int(it["ilv"])), sz.x * 0.5, up - 28.0, 24, Color(1, 1, 1, 0.9), 1)
	pen.flush(c)
	K.soft(pen, Rect2(0.0, up, sz.x, sz.y - up), NAVY)
	var y := up + 36.0
	K.tag(pen, Vector2(x + 27.0, y), "2 件", 20, 0.0, VK.ACCENT)
	K.fit(pen, str(d["two"]), tx, y, 25, sz.x - tx - x, Color.WHITE)
	y += 44.0
	K.tag(pen, Vector2(x + 27.0, y), "4 件", 20, 0.0, VK.ACCENT)
	for l in four:
		K.flat(pen, l, tx, y, 25, Color.WHITE)
		y += LINE
	y = sz.y - 34.0
	var most := int(D.Econ.ECON.ORDER.weekly)
	var left := int((pane.get("s") as Dictionary)["left"])
	K.flat(pen, "这周还能做", x, y, 23, K.TXT_SUB)
	for i in most:
		var q := Vector2(sz.x - x - 15.0 - 38.0 * float(most - 1 - i), y)
		pen.circle(q, 15.0, VK.ACCENT if i < left else K.PALE_T)
		if i < left:
			K.flat(pen, str(i + 1), q.x, q.y, 18, Color.WHITE, 1)
		else:
			pen.circle(q, 12.5, NAVY)
