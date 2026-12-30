extends "res://scripts/shop/sh_deck.gd"
## UI-01 商店的货架：道具两大格，装备上下两层（普通一层、精良一层）。点一件就弹买卖弹窗。故意不写 class_name。

const PAD := 26.0
const GAP := 18.0

var _list: Array = []
var _cards: Array[Cell] = []
var _sel := -1


func build(k: Dictionary) -> void:
	_list = D.goods(cat)
	_sel = int(k.get("sel", -1))
	var big := cat == "tool"
	var cols := 2 if big else 5
	var rows := ceili(_list.size() / float(cols))
	shelves(rows, win)
	var w := (win.size.x - PAD * 2.0 - GAP * float(cols - 1)) / float(cols)
	var h := win.size.y / float(rows)
	for i in _list.size():
		var at := win.position + Vector2(PAD + (w + GAP) * float(i % cols), h * floorf(i / float(cols)) + 22.0)
		var c := put(_paint_big if big else _paint, Rect2(at, Vector2(w, h - 22.0)))
		c.i = i
		_cards.append(c)


func keep() -> Dictionary:
	return {"sel": _sel}


func sync() -> void:
	_list = D.goods(cat)
	redraw()


func land(wait: float) -> void:
	for i in _cards.size():
		drop(_cards[i], wait + 0.03 * float(i % 5) + 0.015 * floorf(i / 5.0))


func tap(id: String) -> bool:
	if not id.begins_with("g:"):
		return false
	pick(int(id.trim_prefix("g:")))
	var spec := D.buy(page, _list[_sel])
	page.call("deal", spec)
	return true


func pick(i: int) -> void:
	var was := _sel
	_sel = i
	for q: int in [was, i]:
		if q >= 0:
			_cards[q].queue_redraw()


func bought(what: String) -> void:
	for i in _list.size():
		if str(_list[i]["sku"]) == what:
			drop(_cards[i], 0.0)


func _face(g: Dictionary) -> Dictionary:
	var it: Dictionary = g["it"]
	var d: Dictionary = g["d"]
	var col: Color = d["col"]
	var q := int(d["q"])
	return {"name": D.Gear.slot_name(str(it["slot"])), "hi": col.lerp(Color.WHITE, 0.2), "low": col.lerp(K.BLACK, 0.18),
			"tex": d["tex"], "tag": D.Gear.q_name(q), "tint": col}


func _paint(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var g: Dictionary = _list[c.i]
	pack(pen, c, Rect2(0.0, 0.0, sz.x, sz.y - RAIL - 4.0), _face(g), c.i == _sel)
	price_tag(pen, Rect2(sz.x * 0.5 - minf(sz.x * 0.4, 84.0), sz.y - RAIL + 9.0, minf(sz.x * 0.8, 168.0), 42.0), int(g["price"]), _poor(g))
	c.hits.append(["g:%d" % c.i, Rect2(Vector2.ZERO, sz)])


func _poor(g: Dictionary) -> bool:
	return int(g["price"]) > int((pane.get("s") as Dictionary)["money"])


## 道具：图大，底下一条黑的写用处
func _paint_big(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var g: Dictionary = _list[c.i]
	var use := str(g["it"]["use"])
	var t: Dictionary = D.TOOLS[use]
	var col: Color = t["col"]
	var r := Rect2(0.0, 0.0, sz.x, sz.y - RAIL - 4.0)
	var foot := 104.0
	var have := int((pane.get("s") as Dictionary)["have"].get(use, 0))
	pack(pen, c, r, {"name": g["d"]["name"], "hi": col.lerp(Color.WHITE, 0.16), "low": col.lerp(K.BLACK, 0.12), "tex": g["d"]["tex"],
			"tag": "手里有 %d 张" % have if have > 0 else "", "tint": col}, c.i == _sel, 66.0, foot, 0.94)
	var y := r.end.y - foot * 0.5
	var ls := even(str(t["line"]), 25, r.size.x - 52.0, 2)
	for i in ls.size():
		K.flat(pen, ls[i], 26.0, y + (float(i) - float(ls.size() - 1) * 0.5) * 36.0, 25, Color("d5d9e6"))
	price_tag(pen, Rect2(sz.x * 0.5 - 100.0, sz.y - RAIL + 8.0, 200.0, 44.0), int(g["price"]), _poor(g))
	c.hits.append(["g:%d" % c.i, Rect2(Vector2.ZERO, sz)])
