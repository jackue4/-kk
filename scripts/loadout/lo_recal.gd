extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 校准：左边只放这件装备，右边是它的四条副词条。挑一条，花钱抽一次，新词条出来以后两张卡对着放，留一张。
## 第一次抽了哪条，这件以后就只能抽那条，所以第一次要按两下。新词条由服务端存好，走开、断线再回来还停在二选一。
## 抽的时候新卡翻几下停住（只动变换）；停下来的就是回执里那条，翻的时候写的是随便挑的。
## 用户 2026-12-29：左边的转盘、滚动大字和价钱柱子都去掉，版面简单一点。
## 参数 {uid}。规则和价钱全在 lo_data.gd 的 recal_*。故意不写 class_name。

const Data := preload("res://scripts/loadout/lo_data.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Boost := preload("res://scripts/loadout/lo_boost.gd")

const FLIP: Array[float] = [0.06, 0.07, 0.08, 0.1, 0.12, 0.15]
const SURE_MS := 450             # 「认准它」亮出来这么久才认下一下
const PAPER := Color("dfe2e9")   # 卡底下的灰
const OFF := Color("d2d6e0")     # 动不了的那几条
const OFF_INK := Color("6f768c")

var uid := ""
var it := {}
var _q := 0
var _fixed := -1                 # 认准了第几条，-1 = 还没抽过
var _tries := 0
var _offer := {}                 # 等着选的新词条
var _sel := -1
var _sure := false               # 第一次抽：按过一下了
var _sure_at := 0
var _sent := ""                  # 在路上的：roll 抽 / pick 选
var _seen_at := 0                # 新的那张什么时候停住的
var _rolling := false            # 新卡还在翻
var _fake := {}                  # 翻的时候写的
var _two := [{}, {}]             # 二选一的两条：旧的、新的。选完缩回去的时候还要画
var _pow: Array[int] = [0, 0]    # 各是多少战力
var _tw: Array[Tween] = []
var _lw := 576.0
var _base: Cell
var _hero: Cell
var _who: Cell
var _paper: Cell
var _tix: Array[Cell] = []
var _old: Cell
var _new: Cell


func build(arg: Dictionary) -> void:
	uid = str(arg.get("uid", ""))
	_load()
	if it.is_empty():
		_gone()
		return
	_q = Gear.q_of(it)
	_sel = _fixed if _fixed >= 0 else int(arg.get("sel", -1))
	var w := roundf((size.x - inset) * 0.36)
	_lw = w + inset
	_base = add(_paint_base, Rect2(0.0, 0.0, _lw + K.SHEET, size.y))
	# 装备图原图只有 256 见方，再大就看得见锯齿
	var s := minf(w * 0.6, 340.0)
	var mid := Vector2(inset + w * 0.5, size.y * 0.41)
	_hero = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		Boost.sticker(pen, MArt.icon(Gear.icon_name(it)), sz * 0.5, sz.x, Color(K.BLACK, 0.22)), Rect2(mid - Vector2(s, s) * 0.5, Vector2(s, s)))
	_hero.pivot_offset = Vector2(s * 0.5, s * 0.8)
	_who = add(_paint_who, Rect2(inset, mid.y + s * 0.5 + 24.0, w, 110.0))
	_paper = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.soft4(pen, Rect2(Vector2.ZERO, sz), PAPER, K.SHEET, 0.0, 0.0, K.SHEET), Rect2(_lw, 0.0, size.x - _lw, size.y))
	var x := _lw + 40.0
	var tw := size.x - 40.0 - inset - x
	var th := minf((size.y - 80.0 - 42.0) * 0.25, 164.0)
	var y0 := (size.y - th * 4.0 - 42.0) * 0.5
	for i in 4:
		var c := add(_paint_line, Rect2(x, y0 + (th + 14.0) * float(i), tw, th))
		c.i = i
		c.pivot_offset = c.size * 0.5
		_tix.append(c)
	var cw := (tw - 28.0) * 0.5
	var ch := minf(size.y - 80.0, 700.0)
	for i in 2:
		var c := add(_paint_card, Rect2(x + (cw + 28.0) * float(i), (size.y - ch) * 0.5, cw, ch))
		c.i = i
		c.pivot_offset = c.size * 0.5
		if i == 0:
			_old = c
		else:
			_new = c
	_lay()


func keep() -> Dictionary:
	return {"uid": uid, "sel": _sel}


func has_back() -> bool:
	return true


## 走开的时候词条还没选
func leave(_to: String) -> bool:
	if not _offer.is_empty():
		page.call("say", "词条还没选，先放着也行")
	return false


func _load() -> void:
	it = Data.find(uid).duplicate(true)
	if it.is_empty():
		return
	_fixed = Data.recal_line(it)
	_tries = Data.recal_tries(it)
	_offer = Data.recal_offer(it)
	if _fixed >= 0:
		_sel = _fixed
	if not _offer.is_empty():
		var d: Dictionary = it.duplicate(true)
		d["subs"][_fixed] = _offer
		_two = [it["subs"][_fixed], _offer]
		_pow = [Data.power(Data.worn_with(it)), Data.power(Data.worn_with(d))]


func _gone() -> void:
	page.call("say", "这件已经不在了")
	page.call_deferred("on_back")


## 四条还是两张卡对着，直接摆好
func _lay() -> void:
	var pick := not _offer.is_empty()
	for c in _tix:
		c.visible = not pick
		c.modulate = Color.WHITE
	for c: Cell in [_old, _new]:
		c.visible = pick
	for c: Cell in _tix + [_old, _new, _hero]:
		c.slip = Vector2.ZERO
		c.zoom = Vector2.ONE
		c.turn = 0.0
	redraw()


func _run(n: Node) -> Tween:
	var t := M.tw(n)
	_tw = _tw.filter(func(o: Tween) -> bool: return o.is_valid())
	_tw.append(t)
	return t


## 没演完的直接摆到最后
func _settle() -> void:
	for t in _tw:
		if t.is_valid():
			t.kill()
	_tw = []
	_rolling = false
	_fake = {}
	_lay()


# ==================================================================== 抽和选
func _pick(i: int) -> void:
	if _sent != "" or i == _sel or _fixed >= 0:
		return
	var was := _sel
	_sel = i
	_sure = false
	Sfx.play("ui_click", -8.0)
	for c in _tix:
		if c.i in [was, i]:
			c.queue_redraw()
	M.pop(_tix[i], Vector2(0.975, 0.94), 0.2)
	page.call("refresh_bars")


func _roll() -> void:
	if _sent != "" or _sel < 0:
		return
	if _fixed < 0 and not _sure:
		_sure = true
		_sure_at = Time.get_ticks_msec()
		Sfx.play("ui_popup", -8.0)
		page.call("refresh_bars", true)
		return
	# 手快连点两下的第二下不算：认准了就改不回来
	if _fixed < 0 and Time.get_ticks_msec() - _sure_at < SURE_MS:
		return
	_sent = "roll"
	if not bool(page.call("run", "recal", [uid, _sel])):
		_sent = ""
		return
	_sure = false
	# 先往下压一点，准信到了再弹起来
	_run(_hero).tween_property(_hero, "zoom", Vector2(1.06, 0.9), 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	page.call("refresh_bars")


func _choose(take: bool) -> void:
	if _sent != "" or _offer.is_empty():
		return
	# 还在翻：这一下只当跳过，看清是哪条再选
	if _rolling:
		_settle()
		_stopped()
		return
	# 刚停住，还没看清就点的不算：选了就回不来
	if Time.get_ticks_msec() - _seen_at < SURE_MS:
		return
	_sent = "pick"
	if not bool(page.call("run", "recal_choose", [uid, take])):
		_sent = ""
		return
	Sfx.play("ui_confirm", -8.0)
	_old.queue_redraw()
	_new.queue_redraw()
	page.call("refresh_bars")


func sync(r: Dictionary) -> void:
	if it.is_empty():
		return
	var did := _sent
	if did != "":
		# 回执没到之前账号可能先到，等回执一起演
		if not str(r.get("op", "")) in ["recal", "recal_choose"]:
			return
		_sent = ""
	var was := it
	_load()
	if it.is_empty():
		_gone()
		return
	if did == "roll" and bool(r["ok"]) and not _offer.is_empty():
		_open()
	elif did == "pick" and bool(r["ok"]) and _offer.is_empty():
		_shut(bool(r["args"][1]))
	elif did != "" or was != it:
		_settle()


## 抽到了：四条让开，抽的那条变成左边的旧卡，新卡翻几下停住，装备跟着弹一下
func _open() -> void:
	_settle()
	_rolling = true
	Sfx.play("swing_heavy", -12.0)
	for c in _tix:
		c.visible = true
		c.queue_redraw()
		var t := _run(c)
		t.tween_property(c, "slip", Vector2(size.x - c.position.x + 20.0, 0.0), 0.2).set_delay(0.02 * float(c.i)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_callback(func() -> void:
			c.visible = false
			c.slip = Vector2.ZERO)
	_tix[_fixed].visible = false
	var from := _tix[_fixed].position + _tix[_fixed].size * 0.5 - _old.position - _old.size * 0.5
	_old.slip = from
	_old.zoom = Vector2(1.5, 0.3)
	var a := _run(_old).set_parallel()
	a.tween_property(_old, "slip", Vector2.ZERO, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	a.tween_property(_old, "zoom", Vector2.ONE, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	_hero.zoom = Vector2(1.06, 0.9)
	_run(_hero).tween_property(_hero, "zoom", Vector2.ONE, 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var keys: Array = Gear.D.SUB_ROLL.keys()
	keys.shuffle()
	var flip := _run(_new)
	_fake = _offer_like(str(keys[0]))
	for i in FLIP.size():
		var last := i == FLIP.size() - 1
		var next: Dictionary = {} if last else _offer_like(str(keys[(i + 1) % keys.size()]))
		flip.tween_property(_new, "zoom", Vector2(1.0, 0.04), FLIP[i] * 0.5)
		flip.tween_callback(func() -> void:
			_fake = next
			_new.queue_redraw()
			Sfx.play("ui_count", -11.0, 0.9 + 0.05 * float(i)))
		var up := flip.tween_property(_new, "zoom", Vector2.ONE, 0.2 if last else FLIP[i] * 0.5)
		if last:
			up.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_run(self).tween_callback(_stopped).set_delay(0.5)


func _offer_like(k: String) -> Dictionary:
	return {"k": k, "r": (_offer["r"] as Array).map(func(_r: Variant) -> int: return randi() % 4)}


## 新卡停住了
func _stopped() -> void:
	_rolling = false
	_seen_at = Time.get_ticks_msec()
	_old.queue_redraw()
	_new.queue_redraw()
	page.call("burst", page.call("at_of", _new.position + Vector2(_new.size.x * 0.5, _new.size.y * 0.42)))
	Sfx.play("ui_unlock", -8.0)
	page.call("refresh_bars")


## 选好了：没要的那张掉下去，留下的缩回那一行
func _shut(take: bool) -> void:
	_settle()
	var win := _new if take else _old
	var lose := _old if take else _new
	var home := _tix[_fixed]
	for c: Cell in [win, lose]:
		c.visible = true
	lose.turn = 0.0
	var a := _run(lose).set_parallel()
	a.tween_property(lose, "slip", Vector2(0.0, size.y), 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	a.tween_property(lose, "turn", 0.12, 0.2)
	var b := _run(win).set_parallel()
	b.tween_property(win, "slip", home.position + home.size * 0.5 - win.position - win.size * 0.5, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	b.tween_property(win, "zoom", Vector2(1.3, 0.24), 0.2)
	b.chain().tween_callback(func() -> void:
		_old.visible = false
		_new.visible = false
		Sfx.play("ui_equip", -8.0))
	for c in _tix:
		var wait := 0.2 if c.i == _fixed else 0.12 + 0.03 * float(c.i)
		c.slip = Vector2(size.x, 0.0) if c.i != _fixed else Vector2.ZERO
		c.modulate.a = 0.0
		var t := _run(c)
		t.tween_property(c, "modulate:a", 1.0, 0.02).set_delay(wait)
		if c.i != _fixed:
			t.parallel().tween_property(c, "slip", Vector2.ZERO, 0.24).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
		else:
			c.zoom = Vector2(1.08, 1.12)
			t.parallel().tween_property(c, "zoom", Vector2.ONE, 0.26).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	page.call("refresh_bars")


# ==================================================================== 进场
## 装备落下来站稳，纸从右边推进来，四条一条接一条
func enter(_dir: int, wait := 0.0) -> void:
	if it.is_empty():
		return
	M.from(_base, Vector2(-_lw, 0.0), 0.2, wait)
	M.from(_paper, Vector2(size.x - _lw, 0.0), 0.22, wait + 0.02)
	M.show(_hero, 0.04, wait + 0.12)
	M.from(_hero, Vector2(0.0, -size.y * 0.3), 0.26, wait + 0.12)
	M.show(_who, 0.14, wait + 0.24)
	M.from(_who, Vector2(0.0, 40.0), 0.24, wait + 0.24)
	for c in _tix:
		if c.visible:
			M.from(c, Vector2(size.x - _lw, 0.0), 0.28, wait + 0.1 + 0.05 * float(c.i))
	if _new.visible:
		M.from(_old, Vector2(size.x - _lw, 0.0), 0.28, wait + 0.1)
		M.from(_new, Vector2(size.x - _lw, 0.0), 0.28, wait + 0.18)


# ==================================================================== 按钮
func note() -> String:
	if it.is_empty() or Data.recal_why(it) != "":
		return ""
	if not _offer.is_empty():
		return "选好之前，这件不能强化，也不能再抽"
	if _fixed < 0:
		return "头一回抽了哪条，以后就只能抽哪条"
	return "越抽越贵，%s 封顶" % VK.fmt_int(Data.Econ.recal_price(Gear.ilv(it), 999))


func actions() -> Array:
	if it.is_empty() or not _offer.is_empty():
		return []
	var no := Data.recal_why(it)
	var cost := Data.recal_price(it)
	var less := cost - int(page.call("balance", "lingshi"))
	if no == "" and _sel < 0:
		no = "先挑一条"
	elif no == "" and less > 0:
		no = "差 %s 信用点" % VK.fmt_int(less)
	if _sent != "":
		no = "抽着呢"
	if no != "":
		return [["", no, "off", 300]]
	return [["roll", "认准它，抽！" if _sure else ("再抽一次" if _tries > 0 else "抽一次"), "hot", 340 if _sure else 320, 0, cost]]


func tap(id: String, _p: Vector2) -> bool:
	if id.begins_with("tix:"):
		_pick(int(id.trim_prefix("tix:")))
		return true
	match id:
		"roll":
			_roll()
		"keep":
			_choose(false)
		"take":
			_choose(true)
		_:
			return false
	return true


# ==================================================================== 画
## 左边一整片品质色，角上压一点网点，别的都不放
func _paint_base(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var col := VK.q_col(_q)
	K.box(pen, Rect2(Vector2.ZERO, sz), col.lerp(Color.WHITE, 0.06), col.lerp(K.BLACK, 0.1))
	var hd := sz.x * 0.9
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.1))


func _paint_who(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var ink := Boost.ink_on(_q)
	K.fit(pen, "%s  +%d" % [str(it.get("name", "")), Gear.lv(it)], sz.x * 0.5, 30.0, 40, sz.x - 80.0, ink, 1, Cap.slant())
	K.fit(pen, "%s · %s · %d 级" % [Gear.slot_name(Gear.slot_of(it)), Gear.q_name(_q), Gear.ilv(it)], sz.x * 0.5, 80.0, 22, sz.x - 80.0, Color(ink, 0.86), 1)


## 这条滚得好不好：一根细条加一句，满值是 100%
func _worth(pen: HK.Pen, sub: Dictionary, x: float, y: float, col: Color, ink: Color, mid := false) -> void:
	var r: Array = sub.get("r", [])
	var k := 0.0
	for v: Variant in r:
		k += Gear.D.ROLL_K[clampi(int(v), 0, 3)]
	k /= maxf(float(r.size()), 1.0)
	var s := "成色 %d%%" % roundi(k * 100.0)
	if mid:
		x -= (118.0 + K.width(s, 21)) * 0.5
	pen.poly(Cap.rr(Rect2(x, y - 4.0, 104.0, 8.0), 4.0), Color(col, 0.2))
	pen.poly(Cap.rr(Rect2(x, y - 4.0, maxf(104.0 * k, 8.0), 8.0), 4.0), col)
	K.flat(pen, s, x + 118.0, y, 21, ink)


func _paint_line(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	var subs: Array = it.get("subs", [])
	var y := sz.y * 0.5
	if c.i >= subs.size():
		K.soft(pen, r, OFF)
		var m := Gear.next_mark(it) + Gear.D.SUB_STEP * (c.i - subs.size())
		K.flat(pen, "先鉴定" if Gear.unid(it) else ("强化到 +%d 再长一条" % m if m <= Gear.max_lv(it) else "空着"), 40.0, y, 24, OFF_INK)
		return
	var on := c.i == _sel
	var no := Data.recal_why(it) != ""
	var shut := not on and (_fixed >= 0 or no)
	var ink := OFF_INK if shut else K.INK
	if on:
		K.soft(pen, Rect2(Vector2(-3.0, -3.0), sz + Vector2(10.0, 11.0)), K.HOT, K.SOFT + 5.0)
		K.soft(pen, r.grow(5.0), K.GO, K.SOFT + 5.0)
	K.soft(pen, r, Color.WHITE if on else (OFF if shut else K.HEAD))
	var row := Data.line_row(it, subs[c.i])
	var s := sz.y - 44.0
	var tile := Rect2(22.0, 22.0, s, s)
	var face := K.GO if on else (Color("b9bfcd") if shut else VK.ACCENT)
	K.soft(pen, tile, face)
	K.icon(pen, str(row[0]), tile.get_center(), s * 0.6, K.INK if on else Color.WHITE, face)
	var x := tile.end.x + 28.0
	var end := sz.x - (36.0 if no else 100.0)
	K.flat(pen, str(row[1]), x, y - 19.0, 32, ink)
	_worth(pen, subs[c.i], x, y + 26.0, OFF_INK if shut else VK.ACCENT, OFF_INK if shut else K.INK_SUB)
	K.flat(pen, str(row[2]), end, y, 46, ink, 2)
	var o := Vector2(sz.x - 52.0, y)
	if no:
		pass
	elif shut:
		K.lock(pen, o, 20.0)
	elif on:
		K.check(pen, o, 22.0, K.BLACK, Color.WHITE)
	else:
		pen.circle(o, 22.0, Color("a8aebd"))
		pen.circle(o, 18.5, K.HEAD)
	if not shut:
		c.hits.append(["tix:%d" % c.i, r.grow(7.0)])


## 二选一的卡，i 0 旧 / 1 新。只有按钮那一块算数，碰到别处不会选；还在翻的时候整张都能点来跳过
func _paint_card(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var fresh := c.i == 1
	var sub: Dictionary = _fake if fresh and not _fake.is_empty() else _two[c.i]
	if sub.is_empty():
		return
	var r := Rect2(Vector2.ZERO, sz)
	var mid := sz.x * 0.5
	var top := roundf(sz.y * 0.32)
	var face := VK.ACCENT if fresh else K.GONE
	if fresh:
		K.soft(pen, Rect2(Vector2(-3.0, -3.0), sz + Vector2(10.0, 11.0)), K.HOT, K.SHEET)
		K.soft(pen, r.grow(5.0), K.GO, K.SHEET)
	K.soft(pen, r, Color.WHITE if fresh else K.HEAD, K.SHEET - 5.0)
	K.soft4(pen, Rect2(0.0, 0.0, sz.x, top), face, K.SHEET - 5.0, K.SHEET - 5.0, 0.0, 0.0)
	K.flat(pen, "新的" if fresh else "旧的", 28.0, 38.0, 28, Color.WHITE, 0, Cap.slant())
	var row := Data.line_row(it, sub)
	K.icon(pen, str(row[0]), Vector2(mid, top * 0.54), top * 0.56, Color.WHITE, face)
	var room := sz.y - top - 108.0
	if _pow[0] == _pow[1]:
		room *= 1.16             # 没有战力那行，另外三行松开一点
	K.fit(pen, str(row[1]), mid, top + room * 0.17, 34, sz.x - 50.0, K.INK, 1)
	var f := VK.big(Cap.font(), str(row[2]))
	pen.text(f, str(row[2]), mid, top + room * 0.44, VK.fit_fs(f, str(row[2]), 76, sz.x - 50.0, 40), K.INK, 1)
	_worth(pen, sub, mid, top + room * 0.68, VK.ACCENT, K.INK_SUB, true)
	if _pow[0] != _pow[1] and not _rolling:
		_power(pen, c.i, mid, top + room * 0.88)
	var id := "take" if fresh else "keep"
	var q := Rect2(26.0, sz.y - 98.0, sz.x - 52.0, 72.0)
	var wait := _sent != "" or _rolling
	if fresh and not wait:
		pen.poly(Transform2D(0.0, Vector2(4.0, 5.0)) * Cap.rr(q, 999.0), K.HOT)
	K.btn(pen, q, "换新的" if fresh else "留旧的", 30, "dead" if wait else ("go" if fresh else "solid"))
	if _sent == "" and not _offer.is_empty():
		c.hits.append([id, r if _rolling else q.grow(12.0)])


## 穿上它一共多少战力，新的那张多写一个差；一样就不写
func _power(pen: HK.Pen, i: int, x: float, y: float) -> void:
	var s := "战力 %s" % Data.NumFmt.fmt(_pow[i])
	var d := _pow[1] - _pow[0]
	if i == 0:
		K.flat(pen, s, x, y, 24, K.INK, 1)
		return
	var t := str(Data.NumFmt.fmt(absi(d)))
	var w := K.width(s, 24)
	var tw := K.width(t, 22) + 48.0
	x -= (w + 14.0 + tw) * 0.5
	K.flat(pen, s, x, y, 24, K.INK)
	var r := Rect2(x + w + 14.0, y - 18.0, tw, 36.0)
	pen.poly(Cap.rr(r, 999.0), VK.ACCENT if d > 0 else Color("8f97ad"))
	var o := Vector2(r.position.x + 20.0, y)
	var k := -1.0 if d > 0 else 1.0
	pen.poly(PackedVector2Array([o + Vector2(-8.0, -5.0 * k), o + Vector2(8.0, -5.0 * k), o + Vector2(0.0, 7.0 * k)]), Color.WHITE)
	K.flat(pen, t, r.position.x + 34.0, y, 22, Color.WHITE)
