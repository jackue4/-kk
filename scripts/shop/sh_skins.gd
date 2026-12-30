extends "res://scripts/shop/sh_deck.gd"
## UI-01 商店的剑光：两层八张海报，每张用这套自己的颜色；右边一整块圆角的是选中的那套，大图、名字和说明。
## 点海报 = 看这套；点底下的牌子或页脚的按钮 = 买、换上。故意不写 class_name。

const VhOwn := preload("res://scripts/vehicle/vh_own.gd")
const Ws := D.Ws
const PAD := 22.0
const GAP := 14.0
const SHOW_R := 20.0             # 右边那块的圆角

var _show_r := Rect2()
var _cards: Array[Cell] = []
var _wall: Cell                  # 右边那块的底
var _art: Cell
var _text: Cell
var _sel := ""


func build(k: Dictionary) -> void:
	_sel = str(k.get("sel", Ws.worn()))
	var sw := clampf(win.size.x * 0.28, 330.0, 430.0)
	_show_r = Rect2(win.end.x - sw, win.position.y + 16.0, sw - 16.0, win.size.y - 32.0)
	shelves(2, win)                  # 隔板一直通到头，右边那块压在上面
	var w := (win.size.x - sw - PAD * 2.0 - GAP * 3.0) * 0.25
	var h := win.size.y * 0.5
	for i in Ws.ORDER.size():
		var c := put(_paint, Rect2(win.position + Vector2(PAD + (w + GAP) * float(i % 4), h * floorf(i / 4.0) + 20.0), Vector2(w, h - 20.0)))
		c.e = Ws.ORDER[i]
		_cards.append(c)
	_wall = put(_paint_wall, _show_r)
	_art = put(_paint_art, _show_r)
	_text = put(_paint_text, _show_r)


func keep() -> Dictionary:
	return {"sel": _sel}


func land(wait: float) -> void:
	for i in _cards.size():
		drop(_cards[i], wait + 0.03 * float(i % 4) + 0.015 * floorf(i / 4.0))
	_swing(wait + 0.06)
	M.from(_text, Vector2(90.0, 0.0), 0.24, wait + 0.12)
	M.show(_text, 0.1, wait + 0.12)


## 大图像挥出来一样甩进来
func _swing(wait: float) -> void:
	_art.turn = -0.9
	M.tw(_art).tween_property(_art, "turn", 0.0, 0.32).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	M.pop(_art, Vector2(0.55, 0.55), 0.3, wait)
	M.show(_art, 0.06, wait)


func actions() -> Array:
	if Ws.worn() == _sel:
		return [["", "用着呢", "off"]]
	return [["act:" + _sel, "换上", "go"]] if Ws.owned(_sel) else [["act:" + _sel, "买下", "hot", 280, 0, Ws.price(_sel)]]


func tap(id: String) -> bool:
	var to := id.get_slice(":", 1)
	if id.begins_with("skin:"):
		pick(to)
	elif id.begins_with("act:"):
		pick(to)
		if Ws.worn() == to:
			return true
		if Ws.owned(to):
			page.call("run", "wear_skin", [to], func(_r: Dictionary) -> void:
				if is_instance_valid(pane):
					pane.call("_hop")
					pane.call("_say", "wear"))
		else:
			page.call("deal", D.skin(page, to))
	else:
		return false
	return true


func pick(id: String) -> void:
	if id == _sel:
		return
	var was := _sel
	_sel = id
	Sfx.play("ui_click", -8.0)
	for c in _cards:
		if c.e in [was, id]:
			c.queue_redraw()
	# 换底色：旧颜色的那块褪掉
	move_child(M.flash(self, _show_r, Ws.SKINS[was]["col"], 0.26, 0.0, SHOW_R), _wall.get_index() + 1)
	for c: Cell in [_wall, _art, _text]:
		c.queue_redraw()
	_swing(0.0)
	M.from(_text, Vector2(70.0, 0.0), 0.2, 0.04)
	page.call("refresh_bars")


func bought(what: String) -> void:
	for c in _cards:
		if c.e == what:
			drop(c, 0.0)


# ====================================================================
# 画
# ====================================================================

func _paint(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var id := str(c.e)
	var d: Dictionary = Ws.SKINS[id]
	var q := int(d["q"])
	var r := Rect2(0.0, 0.0, sz.x, sz.y - RAIL - 4.0)
	pack(pen, c, r, {"name": d["name"], "hi": d["low"], "low": (d["col"] as Color).lerp(d["low"], 0.3), "tex": Ws.icon(id),
			"tag": VhOwn.Q_NAME[q], "tint": VhOwn.Q_COL[q]}, id == _sel, 46.0, 0.0, 0.98)
	var b := Rect2(sz.x * 0.5 - minf(sz.x * 0.43, 90.0), sz.y - RAIL + 8.0, minf(sz.x * 0.86, 180.0), 46.0)
	if Ws.worn() == id:
		K.check(pen, Vector2(b.position.x + 34.0, b.get_center().y), 13.0)
		K.flat(pen, "用着呢", b.position.x + 58.0, b.get_center().y, 22, Color.WHITE)
	elif Ws.owned(id):
		K.btn(pen, b, "换上", 23, "light")
	else:
		price_tag(pen, b.grow_individual(-4.0, -1.0, -4.0, -3.0), Ws.price(id), Ws.price(id) > int((pane.get("s") as Dictionary)["money"]))
	c.hits.append(["skin:" + id, r])
	c.hits.append(["act:" + id, Rect2(0.0, sz.y - RAIL - 2.0, sz.x, RAIL)])


func _paint_wall(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var d: Dictionary = Ws.SKINS[_sel]
	var low: Color = d["low"]
	var r := Rect2(Vector2.ZERO, sz)
	var body := Cap.rr(r, SHOW_R)
	shade(pen, body, r, low.lerp(K.BLACK, 0.25), (d["col"] as Color).lerp(low, 0.25))
	pen.flush(c)
	var h := sz.y * 0.9
	K.cut(c, body, Rect2(sz - Vector2(h, h), Vector2(h, h)), MArt.sheet(), MArt.print_at("half"), Color(d["hi"], 0.36))
	# 名字和说明那一截压暗，网点不打扰小字
	var dark := low.lerp(K.BLACK, 0.45)
	K.box(pen, Rect2(0.0, sz.y - 300.0, sz.x, 170.0), Color(dark, 0.001), Color(dark, 0.92))
	K.soft4(pen, Rect2(0.0, sz.y - 130.0, sz.x, 130.0), Color(dark, 0.92), 0.0, 0.0, SHOW_R, SHOW_R)


## 图要用 Ws.icon（它留着引用）：临时 load 的画完就放掉，格子上只剩一块白
func _paint_art(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	pen.icon(Ws.icon(_sel), Vector2(sz.x * 0.52, sz.y * 0.36), minf(sz.x * 1.12, sz.y * 0.72))


func _paint_text(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var d: Dictionary = Ws.SKINS[_sel]
	var q := int(d["q"])
	var ls := even(D.skin_text(_sel), 24, sz.x - 62.0, 3)
	var y := sz.y - 28.0 - 34.0 * float(ls.size())
	for i in ls.size():
		K.flat(pen, ls[i], 32.0, y + 34.0 * float(i) + 16.0, 24, Color.WHITE)
	var nm := str(d["name"])
	var w := pen.text(VK.big(Cap.slant(), nm), nm, 24.6, y - 38.0, 62, Color.WHITE)
	var tw := K.width(VhOwn.Q_NAME[q], 22) + 28.0
	var b := Rect2(44.0 + w, y - 48.0, tw, 34.0)
	pen.poly(Cap.rr(b, 999.0), K.BLACK)
	K.flat(pen, VhOwn.Q_NAME[q], b.get_center().x, b.get_center().y, 22, VhOwn.Q_COL[q].lerp(Color.WHITE, 0.25), 1)
