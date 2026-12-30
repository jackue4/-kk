extends "res://scripts/loadout/lo_grow_sheet.gd"
## UI-01 养成 · 技能：左边四招竖着排，点一招，右边两张卡换成它：上面深蓝的写现在干什么，下面的写觉醒以后变成什么。
## 觉醒过的那张是橙的，没觉醒的是白的；选中的黄框自己滑过去。故意不写 class_name。

var _sel := 0
var _ring: Cell                  # 选中的黄框，压在四行底下
var _rows: Array[Cell] = []
var _top: Cell
var _low: Cell


func lay(arg: Dictionary) -> void:
	_sel = clampi(int(arg.get("sel", 0)), 0, 3)
	var x := left()
	var w := x1() - x
	var rw := clampf(w * 0.39, 330.0, 400.0)
	var h := H - EDGE * 2.0
	var rh := (h - GAP * 3.0) * 0.25
	_ring = part(_paint_ring, Rect2(x - 8.0, EDGE - 8.0, rw + 20.0, rh + 20.0))
	for i in 4:
		var c := part(_paint_row, Rect2(x, EDGE + (rh + GAP) * float(i), rw, rh))
		c.i = i
		_rows.append(c)
	_ring.position.y = _rows[_sel].position.y - 8.0
	x += rw + GAP + 4.0
	w = x1() - x
	var th := roundf((h - GAP) * 0.55)
	_top = part(_paint_top, Rect2(x, EDGE, w, th))
	_low = part(_paint_low, Rect2(x, EDGE + th + GAP, w, h - GAP - th))


func keep() -> Dictionary:
	return {"sel": _sel}


func enter(wait: float) -> void:
	var off := Vector2(size.x * 0.6, 0.0)
	for i in 4:
		M.from(_rows[i], off, 0.28, wait + 0.04 * float(i))
	M.from(_ring, off, 0.28, wait + 0.04 * float(_sel))
	M.from(_top, off, 0.28, wait + 0.08)
	M.from(_low, off, 0.28, wait + 0.13)


func swap(dir: float) -> void:
	for i in 4:
		_rows[i].queue_redraw()
		M.from(_rows[i], Vector2(50.0 * dir, 0.0), 0.24, 0.03 * float(i))
	M.from(_ring, Vector2(50.0 * dir, 0.0), 0.24, 0.03 * float(_sel))
	_turn(Vector2(70.0 * dir, 0.0))


func _turn(off: Vector2) -> void:
	_top.queue_redraw()
	_low.queue_redraw()
	M.from(_top, off, 0.22)
	M.from(_low, off * 1.4, 0.26)


func sync() -> void:
	for c: Cell in _rows + [_top, _low]:
		c.queue_redraw()


func note() -> String:
	return "招数跟着熟练等级开，变身时才放得出来"


func tap(what: String, _p: Vector2) -> bool:
	if not what.begins_with("sk:"):
		return false
	var i := int(what.trim_prefix("sk:"))
	M.pop(_rows[i], Vector2(0.97, 0.93), 0.22)
	if i == _sel:
		return true
	var was := _ring.position + _ring.slip
	_sel = i
	Sfx.play("ui_tab", -10.0)
	_ring.position.y = _rows[i].position.y - 8.0
	M.from(_ring, was - _ring.position, 0.24, 0.0, true)
	_turn(Vector2(60.0, 0.0))
	return true


# ==================================================================== 画
## 黄圈底下错开一版橙
func _paint_ring(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var r := Rect2(Vector2(3.0, 3.0), sz - Vector2(10.0, 10.0))
	K.soft(pen, Rect2(r.position + Vector2(2.0, 2.0), r.size + Vector2(3.0, 4.0)), K.HOT, RAD + 5.0)
	K.soft(pen, r, K.GO, RAD + 5.0)


## 一行一招：圆钮（蓝 = 会了，橙 = 觉醒了，灰 = 还没到级）、名字、按哪个键。行里写的是没觉醒的名字，圆钮上的字也用没觉醒的，对得上
func _paint_row(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var sk := id()
	var open := Store.skill_unlocked(sk, c.i)
	var awake := open and Store.skill_awakened(sk, c.i)
	card(pen, sz, K.HEAD if open else OFF)
	var y := sz.y * 0.5
	var rad := minf(sz.y * 0.3, 52.0)
	var o := Vector2(24.0 + rad, y)
	pen.circle(o, rad, K.HOT if awake else (VK.ACCENT if open else Color("b9bfcd")))
	K.flat(pen, Inh.skill_glyph(sk, c.i), o.x, o.y, roundi(rad * 0.94), K.INK if awake else Color.WHITE, 1)
	var end := Vector2(sz.x - 42.0, y)
	if open:
		var kr := Rect2(end - Vector2(19.0, 19.0), Vector2(38.0, 38.0))
		K.soft(pen, kr, K.ROW_B, 10.0)
		K.flat(pen, key_of(c.i), end.x, end.y, 22, K.INK, 1)
	else:
		K.lock(pen, end, 19.0)
	var x := o.x + rad + 20.0
	var w := end.x - 33.0 - x
	K.fit(pen, str(Inh.skill_row(sk, c.i)["name"]), x, y - (0.0 if open else 16.0), 31, w, K.INK if open else OFF_INK)
	if not open:
		K.flat(pen, "%d 级开" % Store.unlock_lv(sk, c.i), x, y + 22.0, 22, OFF_INK)
	c.hits.append(["sk:%d" % c.i, Rect2(Vector2.ZERO, sz).grow(6.0)])


## 这一招几秒能放一次；觉醒的那版可能不一样
func _cd(i: int, awake: bool) -> float:
	var s: Dictionary = (Inh.get_def(id())["skills"] as Array)[i]
	return float(s.get("awake_cd", s["cd"])) if awake else float(s["cd"])


func _paint_top(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var sk := id()
	card(pen, sz, K.PANEL, K.SHEET)
	var x := 32.0
	var w := sz.x - x * 2.0
	K.fit(pen, str(Inh.skill_row(sk, _sel)["name"]), x, 60.0, 44, w, Color.WHITE)
	var y := 120.0
	# 短句最长 16 个字，26 号正好一行放下
	for s in K.wrap(Text.line(sk, _sel, false), 26, w, 3):
		K.flat(pen, s, x, y, 26, Color("dfe4f3"))
		y += 40.0
	# 两块数：伤害跟着熟练走，四招一样多
	var r := Rect2(24.0, sz.y - 24.0 - 80.0, (sz.x - 48.0 - 12.0) * 0.5, 80.0)
	if not Store.skill_unlocked(sk, _sel):
		var need := Store.unlock_lv(sk, _sel)
		r.size.x = sz.x - 48.0
		K.soft(pen, r, DEEP)
		K.lock(pen, Vector2(r.position.x + 36.0, r.get_center().y), 18.0)
		K.fit(pen, "熟练 %d 级开，还差 %d 级" % [need, need - Store.lv(sk)], r.position.x + 68.0, r.get_center().y, 27, r.size.x - 88.0, K.ACC_L)
		return
	for i in 2:
		K.soft(pen, r, DEEP)
		K.flat(pen, ["伤害", "冷却"][i], r.position.x + 20.0, r.get_center().y, 22, Color("a9b4d6"))
		var v := "×" + String.num(Store.dmg_mult(sk), 2).pad_decimals(2) if i == 0 else num(_cd(_sel, false)) + " 秒"
		K.fit(pen, v, r.end.x - 20.0, r.get_center().y, 34, r.size.x - 96.0, Color.WHITE, 2)
		r.position.x = r.end.x + 12.0


func _paint_low(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var sk := id()
	var on := Store.skill_awakened(sk, _sel)
	var row := Inh.skill_row(sk, _sel)
	card(pen, sz, K.HOT if on else K.HEAD, K.SHEET)
	var x := 32.0
	var w := sz.x - x * 2.0
	var y := 46.0
	var tag := "觉醒了" if on else "觉醒后"
	var tw := K.width(tag, 21) + 32.0
	pen.poly(Cap.rr(Rect2(sz.x - 24.0 - tw, y - 19.0, tw, 38.0), 999.0), K.BLACK if on else K.ROW_A)
	K.flat(pen, tag, sz.x - 24.0 - tw * 0.5, y, 21, Color.WHITE if on else K.INK_SUB, 1)
	K.fit(pen, str(row["awake_name"]), x, y, 36, w - tw, K.INK)
	y += 54.0
	var text := Text.line(sk, _sel, true)
	var a := _cd(_sel, false)
	var b := _cd(_sel, true)
	if bool(row["finisher"]):
		text += "\n这是收尾招，放完变身也结束。"
	elif a != b:
		text += "\n冷却%s，%s 秒一次。" % ["也快了" if b < a else "会慢一点", num(b)]
	for l in K.wrap(text, 25, w, 3):
		K.flat(pen, l, x, y, 25, K.INK)
		y += 37.0
	if not on:
		K.flat(pen, _short(), x, sz.y - 40.0, 23, VK.ACCENT)


## 离这一盏还差多少
func _short() -> String:
	var p := Store.awaken_progress(id())
	var at := int(p[0])
	if _sel > at:
		return "先点亮前面 %d 招" % (_sel - at)
	var left_ := int(p[2]) - int(p[1])
	return "碎片够了，去点亮" if left_ <= 0 else "再攒 %s 碎片就能点亮" % VK.fmt_int(left_)
