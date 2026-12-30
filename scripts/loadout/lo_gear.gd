extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 装备：看、穿、脱、鉴定、上锁、卖。强化和校准是另外两屏，这里只跳过去。
## 左边蓝底一列部位，选中的是一块滑来滑去的圆角黄块；中间一张圆角纸，筛选和格子都在上面；右边一整片选中那件的品质色，放它和名字，底下压一张卡写词条。
## 中间那张纸压在蓝底和品质色上面，换一件时新的颜色从纸底下（或屏边）推出来。
## 批量卖是同一屏的另一副样子：筛选那排翻成快捷挑选，格子变成打勾的，页脚换成卖掉。
## 参数：{uid} 选中它并翻到它的部位 / {slot} 翻到那个部位 / {sell} 直接进批量卖；重摆时还会收回 q、pick、y。
## 账号只在 _read() 里读一次，画的时候只看 _all 里存好的；数全来自 lo_data.gd 和 gear.gd。

const Data := preload("res://scripts/loadout/lo_data.gd")
const Boost := preload("res://scripts/loadout/lo_boost.gd")
const Trade := Data.Trade
const Profile := Data.Profile
const Gear := Data.Gear
const NumFmt := Data.NumFmt

const TOP := 76.0                # 筛选那排多高
const SIDE := 24.0               # 中间那张纸两边留多宽
const RIM := 16.0                # 右边那张卡四周露多少品质色
const CMP := 60.0                # 卡底下「和身上那件比」多高
const PAD := 12.0                # 卡里的块离卡边多远
const TXT := 30.0                # 卡里的图标离卡边多远
const COL := 82.0                # 卡里的名字都从这儿写起
const MOST := 60                 # 一笔最多卖几件（服务端定的）
const UNID := 5                  # 筛选：没鉴定的，排在五个品质后面
const PRINT := {"": "crate", "badge": "badge", "glove": "gauntlet", "watch": "watch", "core": "core", "goggle": "goggle"}
## 批量卖的快捷挑选
const QUICK := [["q0", "普通"], ["q1", "精良"], ["unid", "没鉴定的"], ["same", "重复的"]]

var _slots: Array = [""] + Data.SLOTS
var _all: Array = []             # 一件一份：{it, d 条目, uid, slot, q, unid, worn, need 还差的等级}，不能卖的原因看 _why
var _by := {}                    # 编号 → 上面那份
var _on := {}                    # 部位 → 身上那份
var _best := {}                  # 部位 → 仓库里比身上强、现在就能穿的那件：[编号, 多多少战力]
var _show: Array = []            # 格子里现在这些
var _power := 0
var _room := ""                  # 页脚左边那句
var _unid := 0
var _slot := ""
var _q := -1
var _uid := ""
var _sell := false
var _pick := {}
var _dw := 560.0
var _hh := 240.0
var _g: Grid
var _bx := 14.0                  # 左边黄块从哪儿开始
var _board: Cell
var _under: Cell                 # 上一件的品质色，垫在新的底下
var _mid: Cell
var _strip: Cell
var _plate: Cell
var _plate_tw: Tween
var _rows: Array[Cell] = []
var _paper: Cell
var _head: Cell
var _art: Cell
var _name: Cell
var _head_tw: Tween
var _body: Cell
var _cmp: Cell
var _lock: Cell
var _none: Cell                  # 一件都没有时盖住中间和右边
var _hold := ["", {}]            # 正有一件往那个部位飞：到之前先画原来那件
var _tip: Cell                   # 冒出来的战力条


func build(arg: Dictionary) -> void:
	_read()
	_uid = str(arg.get("uid", ""))
	_slot = str(arg.get("slot", _by[_uid]["slot"] if _by.has(_uid) else ""))
	_q = int(arg.get("q", -1))
	_sell = bool(arg.get("sell", false))
	_pick = arg.get("pick", {})
	var lw := LEFT_W + inset
	_bx = maxf(inset, 14.0)
	_dw = clampf(size.x * 0.35, 560.0, 640.0) + inset
	_hh = clampf(size.y * 0.345, 240.0, 320.0)
	var x := size.x - _dw
	_board = add(_paint_board, Rect2(0.0, 0.0, lw + K.SHEET, size.y))
	for i in 2:
		var c := add(_paint_slab, Rect2(x - K.SHEET, 0.0, _dw + K.SHEET, size.y))
		if i == 0:
			_under = c
		else:
			_head = c
	_mid = add(_paint_mid, Rect2(lw, 0.0, x - lw, size.y))
	var gw := x - lw - SIDE * 2.0
	var cols := 5 if gw < 820.0 else 6
	var s := floorf((gw - 14.0 * float(cols - 1)) / float(cols))
	_g = new_grid(Rect2(lw + SIDE - Grid.PAD, TOP, gw + Grid.PAD * 2.0, size.y - TOP), cols, Vector2(s, s), Vector2(14.0, 14.0), _paint_tile)
	_strip = add(_paint_strip, Rect2(lw, 0.0, x - lw, TOP))
	_strip.pivot_offset = _strip.size * 0.5
	var card := Rect2(x + RIM, _hh, _dw - inset - RIM * 2.0, size.y - _hh - RIM)
	_paper = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: K.soft(pen, Rect2(Vector2.ZERO, sz), K.HEAD, K.SHEET), card)
	_body = add(_paint_body, Rect2(card.position, card.size - Vector2(0.0, CMP + PAD)))
	_cmp = add(_paint_cmp, Rect2(card.position.x + PAD, card.end.y - PAD - CMP, card.size.x - PAD * 2.0, CMP))
	_name = add(_paint_name, Rect2(x, 0.0, _dw, _hh))
	_art = add(_paint_art, Rect2(x, 0.0, _dw, _hh + 30.0))
	_art.pivot_offset = _art_at()
	_lock = add(_paint_lock, Rect2(size.x - inset - 86.0, 12.0, 72.0, 72.0))
	_lock.pivot_offset = Vector2(36.0, 36.0)
	_none = add(_paint_none, Rect2(lw, 0.0, size.x - lw, size.y))
	var h := size.y / float(_slots.size())
	_plate = add(_paint_plate, Rect2(0.0, h * float(_slots.find(_slot)), lw, h))
	for i in _slots.size():
		var c := add(_paint_slot, Rect2(0.0, h * float(i), lw, h))
		c.i = i
		c.pivot_offset = _seat()
		_rows.append(c)
	# 排队一帧画一块：先露出来的排前头。摆的先后还是上面那样，管谁压着谁
	cells.assign([_mid, _board, _under, _head, _plate, _paper] + _rows + [_name, _art, _body, _strip, _cmp, _lock, _none])
	_fill()
	_under.e = _tint()
	_head.e = _under.e
	_g.scroll_to(float(arg.get("y", 0.0)))
	if not arg.has("y"):
		_g.show_index(_g.sel)


func keep() -> Dictionary:
	return {"uid": _uid, "slot": _slot, "q": _q, "sell": _sell, "pick": _pick, "y": _g.scroll_y()}


# ====================================================================
# 数
# ====================================================================

func _read() -> void:
	_all.clear()
	_by.clear()
	_on.clear()
	_unid = 0
	_power = Data.power()
	var stash := Profile.stash()
	_best = Data.better(stash)
	var used := Profile.stash_slots(stash)
	var cap := Profile.stash_cap()
	_room = "背包%s %d／%d" % ["满了" if used >= cap else "", used, cap]
	var on := Profile.gear().map(Data.uid_of)
	for it: Dictionary in Data.gear_list():
		var un := Gear.unid(it)
		var worn := on.has(Data.uid_of(it))
		var e := {"it": it, "d": Item.of(it), "uid": Data.uid_of(it), "slot": Gear.slot_of(it), "q": Gear.q_of(it), "unid": un, "worn": worn, "need": Data.need_lv(it)}
		e["d"]["worn"] = worn
		_all.append(e)
		_by[e["uid"]] = e
		if worn:
			_on[e["slot"]] = e
		_unid += 1 if un and not worn else 0


## 不能卖的原因，"" = 能卖。每问一件都要去翻身上穿的，所以用到才问、问过记着
func _why(e: Dictionary) -> String:
	if not e.has("why"):
		e["why"] = Data.keep_why(e["it"])
	return e["why"]


func _cur() -> Dictionary:
	return _by.get(_uid, {})


## 按部位和筛选重排格子。选中的不在里面了就换成原来那个位置上的
func _fill(stay := false) -> void:
	var was := maxi(_g.sel, 0)
	_show = _all.filter(func(e: Dictionary) -> bool:
		return (_slot == "" or e["slot"] == _slot) and (_q < 0 or _sell or (bool(e["unid"]) if _q == UNID else int(e["q"]) == _q)))
	for u: String in _pick.keys():
		if not _by.has(u) or _why(_by[u]) != "":
			_pick.erase(u)
	var i := _show.find_custom(func(e: Dictionary) -> bool: return e["uid"] == _uid)
	if i < 0 and not _show.is_empty():
		i = mini(was, _show.size() - 1) if stay else 0
		_uid = _show[i]["uid"]
	elif i < 0 and (not _by.has(_uid) or (_slot != "" and _by[_uid]["slot"] != _slot)):
		# 这个部位没有这种颜色的：右边摆它的头一件。整个部位都空着就连筛选也放掉，走「空着」那一版
		var k := _all.find_custom(func(e: Dictionary) -> bool: return _slot == "" or e["slot"] == _slot)
		_uid = str(_all[k]["uid"]) if k >= 0 else ""
		if k < 0:
			_q = -1
	_g.fill(_show, stay)
	_g.sel = i
	var none := _show.is_empty() and (_q < 0 or _sell)
	_none.visible = none
	for c: Cell in [_strip, _under, _head, _paper, _art, _name, _body, _cmp, _lock]:
		c.visible = not none
	_mid.queue_redraw()


func sync(_r: Dictionary) -> void:
	_read()
	_fill(true)
	for c: Cell in [_strip, _none] + _rows:
		c.queue_redraw()
	_redraw_item()


func _redraw_item() -> void:
	if _head.e != _tint():
		_head.e = _tint()
		_head.queue_redraw()
	for c: Cell in [_art, _name, _body, _cmp, _lock]:
		c.queue_redraw()


## 选中那件的品质色
func _tint() -> Color:
	var e := _cur()
	return e["d"]["col"] if not e.is_empty() else K.GONE


func _offline() -> bool:
	return (page.get("trade") as Trade).can() == "OFFLINE"


func note() -> String:
	return "断线了，连上再弄" if _offline() else _room


## 断线时要动账号的都按不了，翻页和退出多选照样能按
func actions() -> Array:
	var out := _foot()
	if _offline():
		for b: Array in out:
			if not b[0] in ["boost", "recal", "done"]:
				b[0] = ""
				b[2] = "off"
				# 角标和价钱灰不下来，断线就先不写
				for i in range(4, b.size()):
					b[i] = 0
	return out


func _foot() -> Array:
	# 翻到一个空部位也得能收尾：别处已经勾了几件
	if _sell and not (_none.visible and _pick.is_empty()):
		var n := _pick.size()
		return [["sold", "卖掉 %d 件  +%s" % [n, VK.fmt_int(_worth(_pick.keys()))], "go", 330] if n > 0 else ["", "点几件要卖的" if _show.any(func(e: Dictionary) -> bool: return _why(e) == "") else "没有能卖的", "off", 330],
				["done", "不卖了", "line", 170]]
	var e := _cur()
	if e.is_empty() or _none.visible:
		return [["kit", "领一套补给", "go", 240]] if _all.is_empty() and Trade.kit_ok() else []
	var it: Dictionary = e["it"]
	var out: Array = []
	if bool(e["unid"]):
		var c := _price(it)
		out.append(["ident", "鉴定" if c > 0 else "免费鉴定", "hot" if c > 0 else "go", 240, 0, c])
	elif bool(e["worn"]):
		out.append(["off", "脱下", "light", 200])
	elif int(e["need"]) > 0:
		out.append(["", "%d 级能穿" % int(e["need"]), "off", 200])
	else:
		out.append(["wear", "穿上", "go", 200])
	if not bool(e["unid"]):
		var offer := not Data.recal_offer(it).is_empty()
		var full := Gear.lv(it) >= Gear.max_lv(it)
		out.append(["" if full or offer else "boost", "强化满了" if full else "强化", "off" if full or offer else "line", 150])
		var why := Data.recal_why(it)
		if why == "":
			out.append(["recal", "挑词条" if offer else "校准", "pay" if offer else "line", 150])
		elif Gear.q_of(it) >= int(Data.Econ.ECON.RECAL.minTier):
			out.append(["", "%d 级能校准" % int(Data.Econ.ECON.RECAL.level), "off", 190])
	out.append(["sell", "卖出", "line", 150])
	if _unid > 1:
		out.append(["all", "全部鉴定", "line", 180, _unid])
	return out


static func _price(it: Dictionary) -> int:
	return int(it["ident_cost"]) if it.has("ident_cost") else Gear.ident_cost(it)


# ====================================================================
# 点
# ====================================================================

func tap(id: String, _p: Vector2) -> bool:
	var k := id.get_slice(":", 0)
	var v := id.get_slice(":", 1)
	match k:
		"g":
			_tap_tile(int(v))
		"s":
			_to_slot(v)
		"f":
			_q = -1 if _q == int(v) else int(v)
			Sfx.play("ui_tab", -12.0)
			_strip.queue_redraw()
			_refill()
		"k":
			_quick(v)
		"multi":
			_mode(true)
		"done":
			_mode(false)
		"lock":
			_do_lock()
		"wear", "off":
			_do_wear(k == "wear")
		"ident":
			_do_ident()
		"all":
			_ask_all()
		"boost", "recal":
			page.call("go", k, {"uid": _uid}, 1)
		"sell":
			var e := _cur()
			if _why(e) != "":
				page.call("deny", _no(e))
				_nudge(_lock if Gear.locked(e["it"]) else _cmp)
			else:
				_ask_sell([_uid])
		"sold":
			_ask_sell(_pick.keys())
		"shop":
			page.call("to_shop", "gear")
		"kit":
			page.call("run", "take_kit", [], func(_r: Dictionary) -> void:
				Sfx.play("ui_unlock", -8.0)
				_refill()
				_land(""))
		_:
			return false
	return true


## 为什么不能卖，说全
func _no(e: Dictionary) -> String:
	if bool(e["worn"]):
		return "穿在身上呢，先脱下来"
	return "上着锁呢，先解锁" if Gear.locked(e["it"]) else "校准出来的词条还没挑"


func _tap_tile(i: int) -> void:
	var e: Dictionary = _show[i]
	var c := _g.cell_at(i)
	if _sell:
		if _why(e) != "":
			page.call("deny", _no(e))
			_nudge(c)
			return
		if _pick.has(e["uid"]):
			_pick.erase(e["uid"])
		elif _pick.size() >= MOST:
			page.call("deny", "一次最多卖 %d 件" % MOST)
			return
		else:
			_pick[e["uid"]] = true
		Sfx.play("ui_click", -12.0)
		_strip.queue_redraw()
		page.call("refresh_bars")
	elif e["uid"] == _uid:
		return
	else:
		Sfx.play("ui_click", -10.0)
	var dir := 1 if i >= _g.sel else -1
	_uid = e["uid"]
	_g.sel = i
	_g.touch(i)
	if c != null:
		M.pop(c, Vector2(1.12, 1.12), 0.24)
	_turn(dir)
	page.call("refresh_bars", not _sell)


func _to_slot(s: String) -> void:
	if s == _slot:
		return
	var a := _slots.find(_slot)
	_slot = s
	var b := _slots.find(s)
	Sfx.play("ui_tab", -9.0)
	if _plate_tw != null:
		_plate_tw.kill()
	var y := _plate.position.y + _plate.slip.y
	_plate.position.y = _rows[b].position.y
	_plate_tw = M.from(_plate, Vector2(0.0, y - _plate.position.y), 0.26, 0.0, true)
	for i in [a, b]:
		_rows[i].queue_redraw()
	M.from(_rows[b], Vector2(-26.0, 0.0), 0.24, 0.04, true)
	_uid = ""
	_none.queue_redraw()
	_refill()


## 换了部位或筛选：格子重新翻一遍
func _refill() -> void:
	var was := _uid
	_fill()
	_g.cascade()
	_strip.queue_redraw()
	if _none.visible:
		M.from(_none, Vector2(0.0, 60.0), 0.24)
	elif was != _uid:
		_turn(1)
	page.call("refresh_bars", true)


## 圈着东西的时候按 Esc 是先退出多选，不是关整页
func esc() -> bool:
	if _sell:
		_mode(false)
		return true
	return false


## 进、出批量卖
func _mode(on: bool) -> void:
	_sell = on
	_pick.clear()
	Sfx.play("ui_tab", -9.0)
	_fill(true)
	_strip.queue_redraw()
	M.pop(_strip, Vector2(1.0, 0.02), 0.22)
	for c: Cell in _g.get_child(0).get_children():
		if c.visible:
			M.pop(c, Vector2(0.86, 0.86), 0.24, 0.018 * float(c.i % _g.cols))
	page.call("refresh_bars", true)


## 快捷挑选圈中了哪些
func _match(k: String) -> Array:
	var out: Array = []
	var seen := {}
	for e: Dictionary in _show:
		var ok := false
		match k:
			"unid":
				ok = bool(e["unid"])
			"same":
				# 同部位、同套、同品质的只留最前头那件（列表已经按好坏排过）；没鉴定的看不出好坏，强化过的舍不得，都不算
				var key := "%s|%s|%d" % [e["slot"], Gear.set_of(e["it"]), int(e["q"])]
				if not bool(e["unid"]):
					ok = seen.has(key) and Gear.lv(e["it"]) == 0
					seen[key] = true
			_:
				ok = int(e["q"]) == int(k.right(1)) and not bool(e["unid"])
		if ok and _why(e) == "":
			out.append(e["uid"])
	return out


## 这一类都圈上了没有。超过一趟的上限就圈不全，圈到上限也算，不然那颗按钮再点也放不下来
func _whole(l: Array) -> bool:
	var has := func(u: String) -> bool: return _pick.has(u)
	return not l.is_empty() and (l.all(has) or _pick.size() >= MOST and l.any(has))


func _quick(k: String) -> void:
	var l := _match(k)
	if _whole(l):
		for u: String in l:
			_pick.erase(u)
	else:
		for u: String in l:
			if _pick.size() >= MOST and not _pick.has(u):
				page.call("say", "一次最多卖 %d 件，剩下的下一趟" % MOST)
				break
			_pick[u] = true
	Sfx.play("ui_click", -10.0)
	_strip.queue_redraw()
	_g.redraw()
	for i in _show.size():
		var c := _g.cell_at(i)
		if c != null and l.has(_show[i]["uid"]):
			M.pop(c, Vector2(0.9, 0.9), 0.22)
	page.call("refresh_bars")


func _do_lock() -> void:
	if _cur().is_empty():
		return
	var u := _uid
	var on := not Gear.locked(_cur()["it"])
	page.call("run", "set_lock", [u, on], func(_r: Dictionary) -> void:
		Sfx.play("ui_confirm", -9.0)
		if u != _uid:
			return                       # 等回执的时候换了一件：那件的锁自己会重画，别弹在这件头上
		M.pop(_lock, Vector2(1.35, 1.35), 0.26)
		page.call("say", "锁上了，卖不掉也喂不掉" if on else "解锁了"))


func _nudge(c: Cell) -> void:
	if c == null:
		return
	var t := M.tw(c)
	for x: float in [10.0, -7.0, 4.0, 0.0]:
		t.tween_property(c, "slip", Vector2(x, 0.0), 0.045)


# ---------------------------------------------------------------- 穿和脱
func _do_wear(on: bool) -> void:
	var e := _cur()
	if not on and Trade.free_slots() < 1:
		# 脱下来没地方放：给条出路。已经扩到头了就只剩卖东西
		var more := Data.Econ.stash_price(Profile.stash_cap()) > 0
		page.call("deal", {"title": "背包满了", "word": "爆仓／满了／", "items": [e["d"]], "text": "脱下来没地方放。扩几格，或者先卖掉点东西。" if more else "脱下来没地方放，先卖掉点东西吧。",
				"lock": func(_n: int) -> String: return "没地方放" if Trade.free_slots() < 1 else "", "yes": "脱下",
				"fix": ["去背包扩容", func() -> void: page.call("go", "pack")] if more else ["去卖东西", _mode.bind(true)], "send": func(_n: int) -> Array: return ["unequip", [e["uid"]]],
				"ok": func(_r: Dictionary) -> Dictionary: return {"title": "脱下了", "items": [e["d"]]}})
		return
	if is_instance_valid(_tip):
		_drop(_tip)
	var was := _power
	var from := _g.rect_of(_g.sel)
	from.position += _g.position
	if from.get_center().y < TOP or from.get_center().y > size.y:
		from = Rect2(_art.position + _art_at() - from.size * 0.5, from.size)
	var slot := str(e["slot"])
	var old: Dictionary = _on.get(slot, {})
	page.call("run", "equip" if on else "unequip", [_uid], func(_r: Dictionary) -> void:
		var row := _rows[_slots.find(slot)]
		var seat := Rect2(row.position + _seat() - Vector2(30.0, 30.0), Vector2(60.0, 60.0))
		if on:
			_hold = [slot, old]
			row.queue_redraw()
		else:
			from = _g.rect_of(_g.sel)
			from.position += _g.position
		Sfx.play("dodge", -12.0)
		_fly(e["d"], from if on else seat, seat if on else from, func() -> void:
			_hold = ["", {}]
			row.queue_redraw()
			_land(slot if on else "")
			_tell(was, row)))


## 一格飞过去：先抬一下，再冲。只挪变换
func _fly(d: Dictionary, a: Rect2, b: Rect2, then: Callable) -> void:
	var c := add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: Item.tile(pen, Rect2(Vector2.ZERO, sz), d, 0, Color.WHITE), a)
	c.pivot_offset = a.size * 0.5
	var t := M.tw(c)
	t.tween_property(c, "zoom", Vector2(1.15, 1.15), 0.07).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "slip", b.get_center() - a.get_center(), 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.parallel().tween_property(c, "zoom", b.size / a.size, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.parallel().tween_property(c, "turn", -0.3, 0.2)
	t.tween_callback(func() -> void:
		_drop(c)
		then.call())


func _drop(c: Cell) -> void:
	cells.erase(c)
	c.queue_free()


## 落到位：那一行弹一下，溅一圈。"" = 全部那行
func _land(slot: String) -> void:
	var row := _rows[_slots.find(slot)]
	Sfx.play("ui_slot_in", -7.0)
	M.pop(row, Vector2(1.1, 1.1), 0.28)
	page.call("burst", page.call("at_of", row.position + _seat()))


## 战力变了：从那一行旁边顶出来一条，过一会儿自己缩回去
func _tell(was: int, row: Cell) -> void:
	var up := _power - was
	if up == 0:
		return
	var now := "战力 " + NumFmt.fmt(_power)
	var w := K.width(now, 30) + K.width(NumFmt.fmt(absi(up)), 26) + 124.0
	var c := add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var y := sz.y * 0.5 - 3.0
		K.plate(pen, Cap.rr(Rect2(8.0, 0.0, sz.x - 22.0, sz.y - 6.0), 20.0), K.BLACK, VK.ACCENT if up > 0 else K.GONE, Vector2(5.0, 6.0))
		var x := 34.0 + K.flat(pen, now, 34.0, y, 30)
		_diff(pen, up, sz.x - 38.0, y, 26, K.ACC_L, K.TXT_SUB)
		K.box(pen, Rect2(x + 14.0, y - 12.0, 2.0, 24.0), K.WIRE), Rect2(row.size.x - 6.0, row.position.y + row.size.y * 0.5 - 35.0, w, 70.0))
	_tip = c
	c.pivot_offset = Vector2(0.0, 35.0)
	M.from(c, Vector2(-40.0, 0.0), 0.2)
	var t := M.pop(c, Vector2(1.0, 0.04), 0.24)
	t.tween_property(c, "zoom", Vector2(1.0, 0.04), 0.1).set_delay(1.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(_drop.bind(c))


# ---------------------------------------------------------------- 鉴定
func _do_ident() -> void:
	if _cur().is_empty():
		return
	var u := _uid
	var it: Dictionary = _cur()["it"]
	if _price(it) == 0:
		page.call("run", "identify", [u], func(_r: Dictionary) -> void:
			Sfx.play("ui_unlock", -8.0)
			if u != _uid:
				return
			_turn(1)
			page.call("burst", page.call("at_of", _art.position + _art_at())))
		return
	page.call("deal", {"title": "鉴定", "word": "鉴定／开盒／", "yes": "鉴定", "kind": "hot", "items": [_cur()["d"]],
			"text": "开出什么词条全看手气。", "cost": _price(it), "fix": ["卖点东西凑钱", _mode.bind(true)],
			"alive": func() -> bool: return _by.has(u) and bool(_by[u]["unid"]), "send": ["identify", [u]], "ok": _shown})


func _ask_all() -> void:
	var list := func(_n: int) -> Array: return _all.filter(func(e: Dictionary) -> bool: return bool(e["unid"])).map(func(e: Dictionary) -> Dictionary: return e["d"])
	page.call("deal", {"title": func(_n: int) -> String: return "鉴定 %d 件" % _unid, "word": "鉴定／开盒／", "yes": "全部鉴定", "kind": "hot", "items": list,
			"cost": func(_n: int) -> int: return int(Trade.identify_cost()[1]), "fix": ["卖点东西凑钱", _mode.bind(true)],
			"alive": func() -> bool: return _unid > 0, "send": ["identify_all", []], "ok": _shown})


## 鉴定完亮相：回执里每件的后一份，好的在前
func _shown(r: Dictionary) -> Dictionary:
	var l: Array = (r["changed"] as Array).map(func(p: Array) -> Dictionary: return p[1])
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Gear.q_of(a) > Gear.q_of(b))
	var line := ""
	if l.size() == 1:
		var m := Data.main_line(l[0])
		line = "%s %s，外加 %d 条副词条" % [str(m[1]), m[2], Data.sub_lines(l[0]).size()]
	return {"title": "亮相！", "items": l.map(func(it: Dictionary) -> Dictionary: return Item.of(it)), "line": line}


# ---------------------------------------------------------------- 卖
func _live(ids: Array) -> Array:
	return ids.filter(func(u: String) -> bool: return _by.has(u) and _why(_by[u]) == "")


func _worth(ids: Array) -> int:
	var v := 0
	for u: String in _live(ids):
		v += int(_by[u]["it"].get("value", 0))
	return v


## 一件和一批是同一张弹窗。东西中途变了就按还在的重新算
func _ask_sell(ids: Array) -> void:
	var one := ids.size() == 1
	page.call("deal", {"title": func(_n: int) -> String: return "卖掉这件" if one else "卖掉 %d 件" % _live(ids).size(), "word": "卖出／回血／", "yes": "卖掉", "kind": "go",
			"items": func(_n: int) -> Array: return _live(ids).map(func(u: String) -> Dictionary: return _by[u]["d"]),
			"text": func(_n: int) -> String: return _main(ids[0]) if one and _by.has(ids[0]) else "",
			"cost": func(_n: int) -> int: return -_worth(ids), "note": func(_n: int) -> String: return _warn(_live(ids)),
			"alive": func() -> bool: return not _live(ids).is_empty(), "send": func(_n: int) -> Array: return ["sell", [Data.picks_of(_live(ids))]],
			"ok": func(r: Dictionary) -> Dictionary: return {"title": "卖掉了", "line": "" if one else "%d 件换来的" % (r["lost"] as Array).size()}})


func _main(uid: String) -> String:
	var m := Data.main_line(_by[uid]["it"])
	return "" if bool(_by[uid]["unid"]) else "%s %s" % [m[1], m[2]]


func _warn(ids: Array) -> String:
	var good := 0
	var up := 0
	for u: String in ids:
		if Data.dear(_by[u]["it"]):
			good += 1 if int(_by[u]["q"]) >= 2 else 0
			up += 1 if Gear.lv(_by[u]["it"]) > 0 else 0
	if good + up == 0:
		return ""
	if ids.size() == 1:
		return "这件强化过，卖了可就没了" if up > 0 else "这是%s货，想好了再卖" % Gear.q_name(int(_by[ids[0]]["q"]))
	var s := PackedStringArray()
	if good > 0:
		s.append("%d 件稀有以上" % good)
	if up > 0:
		s.append("%d 件强化过" % up)
	return "里面有 " + "、".join(s)


# ====================================================================
# 动
# ====================================================================

## 蓝底从左边、品质色从右边推进来，中间那张纸从底下升上来压住两边；部位一行行跟上，黄块最后到，东西砸在颜色上，卡从底下顶起来
func enter(_dir: int, wait := 0.0) -> void:
	var lw := LEFT_W + inset
	M.from(_board, Vector2(-lw - K.SHEET, 0.0), 0.2, wait)
	for i in _rows.size():
		M.from(_rows[i], Vector2(-lw, 0.0), 0.24, wait + 0.05 + 0.03 * float(i), true)
	_plate_tw = M.from(_plate, Vector2(-lw - 20.0, 0.0), 0.24, wait + 0.2)       # 不回弹：冲过头会蹭到中间那张纸上
	M.from(_mid, Vector2(0.0, size.y), 0.2, wait)
	if _none.visible:
		M.from(_none, Vector2(0.0, size.y), 0.26, wait)
		return
	M.from(_strip, Vector2(0.0, size.y), 0.2, wait)
	_g.cascade(wait + 0.02)
	for c: Cell in [_under, _head]:
		M.from(c, Vector2(_dw + K.SHEET, 0.0), 0.22, wait)
	for c: Cell in [_paper, _body, _cmp]:
		M.from(c, Vector2(0.0, size.y - _hh), 0.28, wait + 0.08)
	M.from(_name, Vector2(_dw, 0.0), 0.24, wait + 0.12)
	M.show(_art, 0.05, wait + 0.18)
	M.pop(_art, Vector2(1.7, 1.7), 0.26, wait + 0.18)
	M.show(_lock, 0.05, wait + 0.3)
	M.pop(_lock, Vector2(0.3, 0.3), 0.24, wait + 0.3)


## 换了一件：颜色不一样就把新的推进来盖住旧的，东西从那边甩进来，字跟着
func _turn(dir: int) -> void:
	var col := _tint()
	if _head.e != col:
		if _head_tw != null:
			_head_tw.kill()
		_under.e = _head.e
		_under.queue_redraw()
		_head.e = col
		_head.queue_redraw()
		_head_tw = M.from(_head, Vector2((_dw + K.SHEET) * float(dir), 0.0), 0.26)
	_redraw_item()
	M.from(_art, Vector2(130.0 * float(dir), 0.0), 0.24, 0.0, true)
	M.pop(_art, Vector2(0.8, 0.8), 0.24)
	M.from(_name, Vector2(50.0 * float(dir), 0.0), 0.2)
	M.from(_body, Vector2(30.0 * float(dir), 0.0), 0.2, 0.02)


func hover(id: String) -> void:
	if id == "lock":
		_lock.queue_redraw()
	elif id == "multi":
		_strip.queue_redraw()
	elif id == "shop":
		_none.queue_redraw()


# ====================================================================
# 画
# ====================================================================

## 一行里部位大图标多大
func _big() -> float:
	return clampf(size.y / float(_slots.size()) * 0.69, 78.0, 88.0)


## 身上那件的小图摆在部位行里哪儿
func _seat() -> Vector2:
	return Vector2(_bx + 10.0 + _big(), size.y / float(_slots.size()) * 0.5 + 18.0)


func _art_at() -> Vector2:
	return Vector2(_dw - inset - 60.0 - _art_s() * 0.5, _hh * 0.53)


## 东西画多大。4:3 的屏颜色那块高、卡却窄，只按高算会把左边的字挤小
func _art_s() -> float:
	return minf(_hh * 1.03, (_dw - inset) * 0.45)


## ▲ 多多少、▼ 少多少。x 是右边缘
static func _diff(pen: HK.Pen, v: int, x: float, y: float, fs: int, up: Color, low: Color) -> float:
	var col := up if v > 0 else low
	var w := K.flat(pen, NumFmt.fmt(absi(v)), x, y, fs, col, 2)
	_tri(pen, Vector2(x - w - fs * 0.62, y), fs * 0.36, v > 0, col)
	return w + fs * 1.1


static func _tri(pen: HK.Pen, c: Vector2, r: float, up: bool, col: Color) -> void:
	var d := -1.0 if up else 1.0
	pen.poly(PackedVector2Array([c + Vector2(-r, -r * 0.75 * d), c + Vector2(r, -r * 0.75 * d), c + Vector2(0.0, r * 0.85 * d)]), col)


## 左边一整片蓝，角上压一点网点，别的都不放
func _paint_board(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), VK.ACCENT)
	var hd := sz.x * 1.5
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.1))


func _paint_plate(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.plate(pen, Cap.rr(Rect2(_bx, 8.0, sz.x - 14.0 - _bx, sz.y - 18.0), 20.0), K.GO, K.HOT, Vector2(3.0, 5.0))


## 一行部位：大图标，身上那件扣在它右下角，旁边是名字和它的主词条
func _paint_slot(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var s := str(_slots[c.i])
	var on := s == _slot
	var ink := K.INK if on else Color.WHITE
	var y := sz.y * 0.5
	var d := _big()
	var e: Dictionary = _hold[1] if _hold[0] == s and s != "" else _on.get(s, {})
	K.stamp(pen, PRINT[s], Rect2(_bx + 12.0, y - d * 0.5, d, d), Rect2(Vector2.ZERO, sz), Color(ink, 1.0 if on or s == "" or not e.is_empty() else 0.5))
	pen.flush(c)
	var x := _bx + d + 54.0
	var sub := "空着"
	if s == "":
		sub = "战力 " + NumFmt.fmt(_power)
	elif not e.is_empty():
		var p := _seat()
		var col: Color = e["d"]["col"]
		pen.circle(p, 32.0, K.GO if on else VK.ACCENT)
		pen.circle(p, 28.0, col)
		pen.circle(p, 25.0, col.lerp(Color.WHITE, 0.78))
		pen.icon(e["d"]["tex"], p, 44.0)
		var m := Data.main_line(e["it"])
		sub = "%s %s" % [m[1], m[2]]
	var w := K.flat(pen, "全部" if s == "" else Gear.slot_name(s), x, y - 17.0, 30, ink)
	K.fit(pen, sub, x, y + 19.0, 21, sz.x - 26.0 - x, Color(ink, 0.8))
	if _best.has(s):
		_tri(pen, Vector2(x + w + 20.0, y - 17.0), 9.0, true, K.INK if on else K.GO)
	c.hits.append(["s:" + s, Rect2(Vector2.ZERO, sz)])


## 中间那张纸，四个角都圆。格子没铺满时空的地方印一枚淡的
func _paint_mid(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.HEAD, K.SHEET)
	if _g.can_scroll():
		return
	if _show.is_empty():
		# 部位里有，只是筛空了：图标摆正中间，底下说一声
		var y := sz.y * 0.5
		K.stamp(pen, str(PRINT[_slot]), Rect2(sz.x * 0.5 - 90.0, y - 150.0, 180.0, 180.0), Rect2(Vector2.ZERO, sz), Color(K.PRINT_L, 0.13))
		K.flat(pen, "没有%s的" % ("要鉴定" if _q == UNID else Gear.q_name(_q)), sz.x * 0.5, y + 66.0, 34, K.INK, 1, Cap.slant())
		K.flat(pen, "再点一下那个颜色，就看全部", sz.x * 0.5, y + 112.0, 21, K.INK_SUB, 1)
		return
	var s := sz.y * 0.74
	K.stamp(pen, "price" if _sell else str(PRINT[_slot]), Rect2(sz.x - s * 0.86, sz.y - s * 0.9, s, s), Rect2(Vector2.ZERO, sz), K.PRINT_L)


func _paint_tile(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var e: Dictionary = c.e
	var r := Rect2(Vector2.ZERO, sz)
	var s := sz.x
	var picked := _sell and _pick.has(e["uid"])
	# 批量卖时中间会写「穿着」，角上那个就不重复了
	var d: Dictionary = (e["d"] as Dictionary).merged({"worn": false}, true) if _sell and bool(e["worn"]) else e["d"]
	Item.tile(pen, r, d, 2 if picked else (1 if c.i == _g.sel and not _sell else 0))
	pen.flush(c)
	if _sell:
		if _why(e) != "":
			K.soft(pen, r.grow(0.5), Color(K.HEAD, 0.74), clampf(s * 0.12, 7.0, 18.0))
			var no := "穿着" if bool(e["worn"]) else ("锁着" if Gear.locked(e["it"]) else "等挑词条")
			K.tag(pen, r.get_center(), no, 19, 0.0, K.INK_SUB)
			return
		if not picked:
			var p := Vector2(s - 20.0, 20.0)
			pen.circle(p, 13.0, K.RULE)
			pen.circle(p, 10.5, Color.WHITE)
		var tx := "+" + VK.fmt_int(int(e["it"].get("value", 0)))
		K.flat(pen, tx, s - 9.0, s * 0.95 - 16.0, 19, K.INK, 2)
	elif bool(e["worn"]):
		return
	elif int(e["need"]) > 0:
		K.tag(pen, Vector2(33.0, s * 0.95 - 18.0), "%d 级" % int(e["need"]), 18, 0.0, K.INK_SUB, 56.0)
	elif _best.has(e["slot"]) and _best[e["slot"]][0] == e["uid"]:
		pen.circle(Vector2(22.0, s * 0.95 - 21.0), 14.0, K.BLACK)
		_tri(pen, Vector2(22.0, s * 0.95 - 21.0), 8.5, true, K.GO)


## 筛选直接写在纸上：几件、五个品质小圆片和没鉴定的；批量卖时翻成四个快捷挑选
func _paint_strip(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var y := sz.y * 0.5 + 3.0
	if _sell:
		var x := SIDE
		for q: Array in QUICK:
			var l := _match(q[0])
			var on := _whole(l)
			var tx := "%s %d" % [q[1], l.size()]
			var r := Rect2(x, y - 25.0, K.width(tx, 23) + 44.0, 50.0)
			x = r.end.x + 12.0
			pen.poly(Cap.rr(r, 999.0), VK.ACCENT if on else K.ROW_A)
			K.flat(pen, tx, r.get_center().x, y, 23, Color.WHITE if on else (K.GONE if l.is_empty() else K.INK), 1)
			if not l.is_empty():
				c.hits.append(["k:" + str(q[0]), Rect2(r.position.x - 6.0, 0.0, r.size.x + 12.0, sz.y)])
		return
	K.flat(pen, "%d 件" % _show.size(), SIDE + 4.0, y, 25, K.INK)
	var x := SIDE + 124.0
	for i in 6 if _unid > 0 else 5:
		var p := Vector2(x, y)
		var on := _q == i
		var a := 1.0 if on or _q < 0 else 0.35
		if on:
			pen.circle(p + Vector2(2.0, 3.0), 23.0, K.HOT)
			pen.circle(p, 23.0, K.GO)
			pen.circle(p, 18.5, K.HEAD)
		pen.circle(p, 15.0, Color(VK.q_col(i) if i < UNID else K.BLACK, a))
		if i == UNID:
			K.flat(pen, "?", p.x, p.y, 22, K.GO, 1)
		c.hits.append(["f:%d" % i, Rect2(x - 29.0, 0.0, 58.0, sz.y)])
		x += 58.0
	var b := Rect2(sz.x - SIDE - 136.0, y - 25.0, 136.0, 50.0)
	K.btn(pen, b, "批量卖", 23, "soft", int(page.call("hot", "multi")) == 2)
	c.hits.append(["multi", Rect2(b.position.x - 8.0, 0.0, b.size.x + 16.0, sz.y)])


## 右边一整片品质色，和强化、校准那两屏一样
func _paint_slab(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var col: Color = c.e
	var r := Rect2(Vector2.ZERO, sz)
	K.box(pen, r, col.lerp(Color.WHITE, 0.06), col.lerp(K.BLACK, 0.1))
	var hd := sz.y * 1.3
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), r, Color(1, 1, 1, 0.1))


## 东西本身，底下错开印一版它的影子
func _paint_art(pen: HK.Pen, _sz: Vector2, c: Cell) -> void:
	var e := _cur()
	if e.is_empty():
		return
	var p := _art_at()
	var s := _art_s()
	if not bool(e["unid"]):
		Boost.sticker(pen, e["d"]["tex"], p, s, Color(K.BLACK, 0.26))
		return
	pen.icon(e["d"]["tex"], p, s, Color(0.16, 0.18, 0.28, 0.9))
	pen.flush(c)
	pen.circle(p, 46.0, K.GO)
	pen.text(VK.big(Cap.font(), "?"), "?", p.x, p.y, 66, K.INK, 1)


## 名字、部位和 +几，直接写在颜色上
func _paint_name(pen: HK.Pen, _sz: Vector2, _c: Cell) -> void:
	var e := _cur()
	if e.is_empty():
		return
	var it: Dictionary = e["it"]
	var q := int(e["q"])
	var ink := Boost.ink_on(q)
	var x := RIM + 18.0
	var w := _art_at().x - _art_s() * 0.48 - x
	var y := _hh * 0.5
	K.fit(pen, str(it.get("name", "")), x, y - 72.0, 38, w, ink, 0, Cap.slant())
	K.fit(pen, "%s · %s · %d 级" % [Gear.slot_name(e["slot"]), Gear.q_name(q), Gear.ilv(it)], x, y - 30.0, 21, w, Color(ink, 0.88))
	if bool(e["unid"]):
		var r := Rect2(x - 2.0, y + 14.0, 126.0, 50.0)
		pen.poly(Cap.rr(r, 999.0), K.GO)
		K.flat(pen, "没鉴定", r.get_center().x, r.get_center().y, 26, K.INK, 1)
		return
	var tx := "+%d" % Gear.lv(it)
	var top := "／%d" % Gear.max_lv(it)
	var f := VK.big(Cap.slant(), tx)
	var tw := pen.text(f, tx, x - 2.0, y + 42.0, VK.fit_fs(f, tx, 78, w - K.width(top, 28) - 14.0, 54), ink)
	K.flat(pen, top, x + tw + 6.0, y + 58.0, 28, Color(ink, 0.8))


func _paint_lock(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var e := _cur()
	if e.is_empty():
		return
	var on := Gear.locked(e["it"])
	var p := sz * 0.5
	var down := int(page.call("hot", "lock")) == 2
	pen.circle(p, 28.0, (K.RULE if down else K.HEAD) if on else (Color("2c2f38") if down else K.BLACK))
	var ink := K.INK if on else Color.WHITE
	# 锁梁：开着的那边抬起来
	var a := p + Vector2(0.0, -4.0)
	pen.band(a + Vector2(0.0, 0.0 if on else -3.0), 5.5, 9.5, PI, TAU, ink)
	K.box(pen, Rect2(a.x - 9.5, a.y - (0.5 if on else 3.5), 4.0, 6.0 if on else 9.0), ink)
	if on:
		K.box(pen, Rect2(a.x + 5.5, a.y - 0.5, 4.0, 6.0), ink)
	pen.poly(Cap.rr(Rect2(p.x - 13.0, p.y, 26.0, 18.0), 4.0), ink)
	c.hits.append(["lock", Rect2(Vector2.ZERO, sz)])


## 卡上的字：主词条一块，副词条四行，底下是套装
func _paint_body(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var e := _cur()
	if e.is_empty():
		return
	var it: Dictionary = e["it"]
	var un := bool(e["unid"])
	var r := sz.x - TXT
	var set_ := Data.set_info(it)
	var said: Array = (set_["lines"] as Array).map(func(s: Array) -> PackedStringArray: return _wrap(str(s[1]), 21, r - COL)) if not set_.is_empty() else []
	var set_h := 0.0
	for s: PackedStringArray in said:
		set_h += 34.0 + 26.0 * float(s.size() - 1)
	set_h += 44.0 if set_h > 0.0 else 0.0
	var top := Rect2(PAD, PAD, sz.x - PAD * 2.0, clampf(sz.y * 0.165, 58.0, 76.0))
	K.soft(pen, top, K.ROW_A)
	var y := top.get_center().y
	var m := Data.main_line(it)
	if un:
		K.flat(pen, "里头是什么，开了才知道", TXT, y, 23, K.INK_SUB)
	else:
		K.icon(pen, str(m[0]), Vector2(TXT + 15.0, y), 32.0, VK.ACCENT, K.ROW_A)
		K.flat(pen, str(m[1]), COL, y, 28, K.INK)
		K.flat(pen, str(m[2]), r, y, 44, K.INK, 2)
	# 副词条把剩下的地方分了，最多一行 60
	var rh := minf((sz.y - top.end.y - set_h - 10.0) / 4.0, 60.0)
	y = top.end.y + 5.0 + rh * 0.5
	var subs := Data.sub_lines(it)
	for i in int(Data.D.SUB_MAX_N):
		if un:
			var w: float = [90.0, 110.0, 76.0, 100.0][i]
			_blank(pen, TXT, y, [104.0, 84.0, 124.0, 92.0][i])
			_blank(pen, r - w, y, w)
		elif i < subs.size():
			var s: Array = subs[i]
			K.icon(pen, str(s[0]), Vector2(TXT + 15.0, y), 25.0, VK.ACCENT, K.HEAD)
			var w := K.flat(pen, str(s[1]), COL, y, 23, K.INK)
			K.flat(pen, str(s[2]), r, y, 26, K.INK, 2)
			# 强化时涨过几次就几个蓝点
			for j in int(s[3]) - 1:
				pen.circle(Vector2(COL + w + 18.0 + 15.0 * float(j), y), 5.0, VK.ACCENT)
		else:
			var at := (floori(Gear.lv(it) / float(Data.D.SUB_STEP)) + 1 + i - subs.size()) * int(Data.D.SUB_STEP)
			if at > Gear.max_lv(it):
				break
			K.flat(pen, "强化到 +%d 多一条" % at, COL, y, 21, K.INK_SUB)
		y += rh
	if set_.is_empty():
		return
	# 套装：名字和凑了几件，底下两行，生效的亮
	y = sz.y - set_h + 8.0
	pen.circle(Vector2(TXT + 15.0, y + 8.0), 8.0, set_["col"])
	var nw := K.flat(pen, "%s套装" % set_["name"], COL, y + 8.0, 23, K.INK)
	K.flat(pen, "%d／4" % mini(int(set_["have"]), 4), COL + nw + 12.0, y + 9.0, 21, K.INK_SUB)
	y += 43.0
	for i in said.size():
		var s: Array = set_["lines"][i]
		var on := bool(s[2])
		K.flat(pen, "%d 件" % int(s[0]), TXT - 4.0, y, 21, VK.ACCENT if on else K.INK_SUB)
		for t: String in said[i]:
			K.flat(pen, t, COL, y, 21, K.INK if on else K.INK_SUB)
			y += 26.0
		y += 8.0


## 折成两行。第二行只剩一两个字就把头一行收窄一点，两行匀着来
static func _wrap(s: String, fs: int, w: float) -> PackedStringArray:
	var out := K.wrap(s, fs, w, 2)
	return K.wrap(s, fs, w * 0.72, 2) if out.size() == 2 and K.width(out[1], fs) < w * 0.3 else out


## 没鉴定的词条：一条灰的
static func _blank(pen: HK.Pen, x: float, y: float, w: float) -> void:
	pen.poly(Cap.rr(Rect2(x, y - 9.0, w, 18.0), 999.0), K.ROW_A)


## 和身上那件比
func _paint_cmp(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var e := _cur()
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.PALE_L)
	if e.is_empty():
		return
	var y := sz.y * 0.5
	var r := sz.x - TXT + PAD
	var on: Dictionary = _on.get(e["slot"], {})
	var x := TXT - PAD
	if bool(e["worn"]):
		K.check(pen, Vector2(x + 15.0, y), 13.0)
		x = COL - PAD
	elif not on.is_empty():
		Item.tile(pen, Rect2(9.0, 6.0, sz.y - 12.0, sz.y - 12.0), {"tex": on["d"]["tex"], "col": on["d"]["col"]}, 0, K.HEAD)
		x = COL - PAD
	if bool(e["unid"]):
		K.flat(pen, "鉴定完才比得出来", x, y, 22, K.PALE_T)
		return
	K.flat(pen, "正穿着" if bool(e["worn"]) else ("比身上那件" if not on.is_empty() else "这儿还空着"), x, y, 23, K.INK)
	# 穿着的写它顶多少，没穿的写换上差多少
	var rest := Profile.gear().filter(func(w: Dictionary) -> bool: return Data.uid_of(w) != _uid)
	var up := _power - Data.power(rest) if bool(e["worn"]) else Data.power(Data.worn_with(e["it"])) - _power
	if up == 0:
		K.flat(pen, "一样强", r, y, 25, K.PALE_T, 2)
		return
	var w := _diff(pen, up, r, y, 32, VK.ACCENT, K.INK_SUB)
	K.flat(pen, "战力", r - w - 12.0, y, 21, K.PALE_T, 2)


## 一件都没有：纸盖住中间和右边
func _paint_none(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	K.soft4(pen, Rect2(Vector2.ZERO, sz), K.HEAD, K.SHEET, 0.0, 0.0, K.SHEET)
	# 左边留给字，印花别压上去
	var s := minf(sz.y * 0.9, sz.x - inset - 40.0 - 620.0)
	K.stamp(pen, str(PRINT[_slot]), Rect2(sz.x - inset - s - 40.0, (sz.y - s) * 0.5, s, s), Rect2(Vector2.ZERO, sz), K.PRINT_L)
	var y := sz.y * 0.5
	pen.text(VK.big(Cap.slant(), "空空如也"), "空空如也", 90.0, y - 62.0, 64, K.INK)
	var open := Data.shop_open()
	K.flat(pen, ("一件装备都没有。" if _slot == "" else "还没有%s。" % Gear.slot_name(_slot)) + ("进图搜，或者去商店挑一件。" if open else "进图搜一件回来。"), 92.0, y, 24, K.INK_SUB)
	if not open:
		return
	var b := Rect2(90.0, y + 42.0, 220.0, 64.0)
	K.btn(pen, b, "去商店", 25, "main", int(page.call("hot", "shop")) == 2)
	c.hits.append(["shop", b.grow(8.0)])
