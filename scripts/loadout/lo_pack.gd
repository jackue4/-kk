extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 背包：仓库里的所有东西、扩容、随身四格、储物戒、卖材料和道具。装备在这里只列出来，点了去装备页。
## 左边一整片蓝：大书包和容量环、扩容；底下压上来一块深色架子，放储物戒和随身。
## 右边一张圆角的纸：分类、格子（空位也画出来，扩容多一排看得见）；底下一只拉链口袋写选中的那样，拉链头停在它那一列底下。
## 只有材料和道具进口袋；一件都没得选（全是装备）的时候口袋收起来，格子铺到底，话写在页脚。
## 进场：左右两块合上，拉链头从右往左划一下，划到哪一列哪一列翻出来。转场归公用的 load_veil.gd，这里不再盖一层。
## 弹窗的说明都用静态函数拼，不抓着这一屏：开着弹窗改窗口大小，这一屏会重摆，弹窗还要接着用。故意不写 class_name。

const Data := preload("res://scripts/loadout/lo_data.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Items := preload("res://scripts/raid_items.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")

const SIDE := 360.0              # 左边多宽
const PADX := 24.0
const EDGE := 28.0               # 东西离纸边多远
const TOP := 78.0                # 分类那排占多高
const POUCH := 118.0             # 口袋连拉链多高
const FLOOR := 18.0              # 口袋离底边多远
const TEETH := 18.0              # 拉链多粗
const TILE := 130.0              # 格子至少多大
const GAP := 14.0
const CAT_W := 138.0
const SELL_MAX := 99             # 同样的一笔最多卖几件，和服务端一致
const SLOT_N := 4                # 储物戒扩满和随身都是四格
const SLOT_OFF := Color("26305c")        # 空着的
const SLOT_NO := Color("0e1430")         # 还没扩出来的
const ZIP := 0.26                # 拉链头划过去要多久
const CATS := [["", "全部"], ["tool", "道具"], ["mat", "材料"], ["gear", "装备"]]
const PRINT := {"": "crate", "tool": "radar", "mat": "core", "gear": "badge"}
const NONE := {"tool": ["一件道具都没有", "商店里有卖，进图前带上"], "mat": ["一样材料都没有", "出击的时候见到就捡"], "gear": ["一件备用的都没有", "打赢了就有"]}

var _box := {"s": []}            # 仓库，每次账号变了读一次。弹窗也看这一份
var _all: Array = []
var _cat := ""
var _key := ""                   # 选中的是哪一堆
var _used := 0
var _cap := 60
var _ring: Array = []
var _carry: Array = []
var _ring_cap := 1
var _worth := 0                  # 这一类一共能卖多少
var _mats := 0
var _airy := false               # 这一类没几样，底下空着一大片
var _hide := 0                   # 刚扩出来、等弹窗收了再亮相的空位
var _new := 0                    # 刚亮相的空位，先染成浅蓝，下回再读账号就和别的一样了
var _blank := {}
var _x0 := 0.0                   # 纸上的东西从哪儿到哪儿
var _right := 0.0
var _seam := 0.0                 # 拉链的上沿
var _pressed := -1
var _seen := false               # 这一屏画过没有：盖着转场的时候早画好了
var _g: Grid
var _side: Cell
var _hero: Cell
var _dial: Cell
var _num: Cell
var _more: Cell
var _rack: Cell
var _slots: Array[Cell] = []     # 前四个是储物戒，后四个是随身
var _paper: Cell
var _mark: Cell
var _cats: Cell
var _void: Cell
var _pouch: Cell
var _info: Cell
var _shot: Cell
var _pull: Cell
var _ghost: Cell


# ==================================================================== 摆
func build(arg: Dictionary) -> void:
	_read()
	_cat = str(arg.get("cat", ""))
	_key = str(arg.get("key", ""))
	var bw := SIDE + inset
	_x0 = bw + EDGE
	_right = size.x - 40.0 - inset
	_seam = size.y - FLOOR - POUCH
	_build_side()
	_paper = add(_paint_paper, Rect2(bw, 0.0, size.x - bw, size.y))
	var gw := _right - _x0
	var cols := maxi(floori((gw + GAP) / (TILE + GAP)), 6)
	var w := (gw + GAP) / float(cols) - GAP
	# 口袋上沿最后露出来的那排只剩一条细边很碎：多排一列，格子小一点，露得多一点
	if fposmod(_seam - TOP - Grid.PAD, w + GAP) < 30.0 and (gw + GAP) / float(cols + 1) - GAP > 112.0:
		cols += 1
		w = (gw + GAP) / float(cols) - GAP
	_g = new_grid(Rect2(_x0 - Grid.PAD, TOP, gw + Grid.PAD * 2.0, _seam + 2.0 - TOP), cols, Vector2(w, w), Vector2(GAP, GAP), _paint_tile, "it")
	_void = add(_paint_void, Rect2(bw, TOP, size.x - bw, size.y - TOP))
	_mark = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: K.soft(pen, Rect2(Vector2.ZERO, sz), VK.ACCENT, 999.0), Rect2(_cat_x(_cat_i()), 18.0, CAT_W, 52.0))
	_cats = add(_paint_cats, Rect2(bw, 0.0, size.x - bw, TOP))
	_pouch = add(_paint_pouch, Rect2(_x0, _seam, gw, POUCH))
	_info = add(_paint_info, Rect2(_x0, _seam + TEETH, gw, POUCH - TEETH))
	_shot = add(_paint_shot, Rect2(_x0 + 48.0, _seam + TEETH, 130.0, POUCH - TEETH))
	_shot.pivot_offset = _shot.size * 0.5
	_pull = add(_paint_pull, Rect2(_x0, _seam - 6.0, 44.0, 38.0))
	_ghost = Cell.new()
	_ghost.size = Vector2(120, 120)
	_ghost.pivot_offset = Vector2(60, 60)
	_ghost.visible = false
	_ghost.paint = func(pen: HK.Pen, sz: Vector2, c: Cell) -> void: pen.icon(c.e as Texture2D, sz * 0.5, sz.x)
	add_child(_ghost)
	_fill(false)
	_g.scroll_to(float(arg.get("y", 0.0)))
	_aim(false)


func _build_side() -> void:
	var x := inset + PADX
	var w := SIDE - PADX * 2.0
	var cs := (w - 10.0 * float(SLOT_N - 1)) / float(SLOT_N)
	var row := cs + 58.0
	var rack := row * 2.0 + 14.0
	var top := size.y - rack                     # 上面这截是书包的地方
	_side = add(_paint_side.bind(top), Rect2(0.0, 0.0, SIDE + inset + K.SHEET, size.y))
	_more = add(_paint_more, Rect2(x, top - 88.0, w, 64.0))
	_more.pivot_offset = _more.size * 0.5
	var free := top - 88.0
	var s := minf(free * 0.84, 310.0)
	var r := clampf(free * 0.25, 84.0, 94.0)
	_hero = add(_paint_hero, Rect2(x - 6.0, (free - s) * 0.48, s, s))
	_hero.pivot_offset = Vector2(s * 0.5, s)
	var c := Vector2(x + w - r + 6.0, minf(_hero.position.y + s - r * 0.72, free - r - 16.0))
	_dial = add(_paint_dial, Rect2(c - Vector2(r, r) - Vector2(10, 10), Vector2(r, r) * 2.0 + Vector2(20, 20)))
	_dial.pivot_offset = _dial.size * 0.5
	_num = add(_paint_num, Rect2(_dial.position, _dial.size))
	_num.pivot_offset = _dial.pivot_offset
	_rack = add(_paint_rack, Rect2(0.0, top, SIDE + inset + K.SHEET, rack))
	_slots.clear()
	for i in SLOT_N * 2:
		var q := _child(_rack, _paint_slot, Rect2(x + (cs + 10.0) * float(i % SLOT_N), 48.0 + row * float(floori(i / float(SLOT_N))), cs, cs))
		q.i = i
		_slots.append(q)
	_lay_slots()


## 跟着上一层一起画的小块。点哪儿由上一层管
func _child(up: Cell, paint: Callable, r: Rect2) -> Cell:
	var c := Cell.new()
	c.paint = paint
	c.position = r.position
	c.home = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	up.add_child(c)
	return c


func keep() -> Dictionary:
	return {"cat": _cat, "key": _key, "y": _g.scroll_y()}


func enter(_dir: int, wait := 0.0) -> void:
	var bw := SIDE + inset
	var far := Vector2(size.x - bw, 0.0)
	if not _seen:
		# 从别的页签翻过来，格子还一个都没画：跟在别的块后面一排一排地画，不挤在头一帧
		for row in ceili(_g._pool.size() / float(_g.cols)):
			var line := _g._pool.slice(row * _g.cols, (row + 1) * _g.cols)
			for c in line:
				c.held = true
			page.call("late", func() -> void:
				for c: Cell in line:
					if is_instance_valid(c):
						c.held = false
						c.queue_redraw())
	# 左右两块合上，架子从底下顶上来
	M.from(_side, Vector2(-bw - K.SHEET, 0.0), 0.2, wait)
	M.from(_rack, Vector2(0.0, _rack.size.y), 0.24, wait + 0.1)
	for c: Cell in [_paper, _cats, _mark, _void]:
		M.from(c, far, 0.22, wait + 0.02)
	for i in _slots.size():
		M.pop(_slots[i], Vector2(0.5, 0.5), 0.2, wait + 0.16 + 0.014 * float(i))
	M.show(_hero, 0.04, wait + 0.12)
	M.from(_hero, Vector2(0.0, -size.y * 0.3), 0.24, wait + 0.12)
	M.pop(_hero, Vector2(0.9, 1.14), 0.36, wait + 0.14)
	for c: Cell in [_dial, _num, _more]:
		M.show(c, 0.04, wait + 0.2)
		M.pop(c, Vector2(0.6, 0.6), 0.26, wait + 0.2)
	# 口袋立住，拉链头从右头往左划，划到哪一列哪一列翻出来
	var at := wait + 0.12
	for c: Cell in [_pouch, _info]:
		M.from(c, Vector2(0.0, POUCH + FLOOR + 10.0), 0.2, wait + 0.08)
	M.from(_shot, Vector2(0.0, POUCH + FLOOR), 0.26, wait + 0.24, true)
	M.show(_pull, 0.03, at)
	_pull.slip = Vector2(_right - _pull.position.x - _pull.size.x - 8.0, 0.0)
	var t := M.tw(_pull)
	t.tween_property(_pull, "slip", Vector2.ZERO, ZIP).set_delay(at).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	M.after(self, at, func() -> void: Sfx.play("ui_unlock", -13.0))
	_flip(at + 0.02, ZIP - 0.06)


## 格子翻出来：一排排的；进场时跟着拉链头从右往左，划完全程要 zip 秒
func _flip(wait: float, zip := 0.0) -> void:
	for c in _g._pool:
		if not c.visible:
			continue
		var col := float(c.i % _g.cols)
		var row := float(floori(c.i / float(_g.cols)) - _g._top)
		var t := wait + minf(0.036 * row + 0.01 * col, 0.2)
		if zip > 0.0:
			t = wait + zip * (1.0 - (col + 0.5) / float(_g.cols)) + minf(0.018 * row, 0.06)
		M.pop(c, Vector2(0.9, 0.02), 0.2, t)
		M.show(c, 0.05, t)


# ==================================================================== 数据
func _read() -> void:
	_box["s"] = Profile.stash()
	_all = Data.pack_list()
	_cap = Profile.stash_cap()
	_used = Profile.stash_slots(_box["s"])
	_ring = Profile.ring()
	_carry = Profile.carry()
	_ring_cap = Profile.ring_cap()
	_mats = Trade.sell_value(_box["s"], mat_picks(_box["s"]))


static func kind_of(it: Dictionary) -> String:
	var k := str(it.get("kind", ""))
	return "mat" if k == "herb" else k


func _cat_i() -> int:
	return CATS.find_custom(func(c: Array) -> bool: return str(c[0]) == _cat)


func _count(cat: String) -> int:
	var n := 0
	for e: Dictionary in _all:
		if cat == "" or kind_of(e["it"]) == cat:
			n += int(e["n"])
	return n


func _fill(stay: bool) -> void:
	var was := _g.sel
	var list: Array = _all.filter(func(e: Dictionary) -> bool: return _cat == "" or kind_of(e["it"]) == _cat)
	_worth = 0
	for it: Dictionary in _box["s"]:
		if _cat == "" or kind_of(it) == _cat:
			_worth += int(it.get("value", 0))
	var n := list.size()
	if _cat == "" and n > 0:
		for i in maxi(_cap - _used - _hide, 0):
			list.append(_blank)
	_g.fill(list, stay)
	_void.visible = n == 0
	# 选中的卖光了就换旁边那堆，旁边是装备就从头找一样
	var at := _index(_key)
	if at < 0:
		at = was if stay and was >= 0 and was < n and not _is_gear(was) else -1
		for i in n:
			if at < 0 and not _is_gear(i):
				at = i
		_key = Profile.stack_key(list[at]["it"]) if at >= 0 else ""
	_g.sel = at
	_airy = n > 0 and n <= _g.cols * 2 and _cat != ""
	_lay_pouch(at >= 0)


## 有东西可选才有口袋，没有就收起来，格子铺到底
func _lay_pouch(on: bool) -> void:
	for c: Cell in [_pouch, _info, _shot, _pull]:
		c.visible = on
	var h := (_seam + 2.0 if on else size.y) - TOP
	if h != _g.size.y:
		var sel := _g.sel
		_g.size.y = h
		_g.fill(_g.list, true)
		_g.sel = sel


func _index(key: String) -> int:
	if key != "":
		for i in _g.list.size():
			var e: Dictionary = _g.list[i]
			if not e.is_empty() and Profile.stack_key(e["it"]) == key:
				return i
	return -1


func _is_gear(i: int) -> bool:
	return kind_of((_g.list[i] as Dictionary).get("it", {})) == "gear"


func _sel_it() -> Dictionary:
	return _g.list[_g.sel]["it"] if _g != null and _g.sel >= 0 and _g.sel < _g.list.size() else {}


func sync(r: Dictionary) -> void:
	var used := _used
	var cap := _cap
	_read()
	_new = 0
	if str(r.get("op", "")) == "upgrade_stash" and bool(r["ok"]):
		_hide = _cap - cap
	var key := _key
	_fill(true)
	_lay_slots()
	for c: Cell in [_paper, _hero, _dial, _num, _more, _rack, _cats, _info, _shot, _void]:
		c.queue_redraw()
	for c in _slots:
		c.queue_redraw()
	if used != _used:
		M.pop(_num, Vector2(1.24, 1.24), 0.26)
	_aim(_key != key)


## 储物戒里的能晶占两格，画成一整条
func _lay_slots() -> void:
	var at := 0
	var cs := _slots[0].size.y
	for i in SLOT_N:
		_slots[i].e = null
		_slots[i].visible = true
		_slots[i].size.x = cs
	for j in _ring.size():
		if at >= SLOT_N:
			break
		var n := mini(Items.size_of(_ring[j]), SLOT_N - at)
		_slots[at].e = [j, Item.of(_ring[j])]
		_slots[at].size.x = cs * float(n) + 10.0 * float(n - 1)
		for k in range(1, n):
			_slots[at + k].visible = false
		at += n
	for i in SLOT_N:
		_slots[SLOT_N + i].e = [i, Item.of(_carry[i])] if i < _carry.size() else null
	for c in _slots:
		c.pivot_offset = c.size * 0.5


func _ring_left() -> int:
	return _ring_cap - Items.slots_used(_ring)


# ==================================================================== 按钮和点击
func _offline() -> bool:
	return (page.get("trade") as Trade).can() == "OFFLINE"


func note() -> String:
	if _offline():
		return "断线了，连上再弄"
	if _g != null and _g.sel < 0 and not _g.list.is_empty():
		return "点哪件装备，就去它的装备页"
	return ""


func actions() -> Array:
	if _all.is_empty() or _cat == "tool" and _count("tool") == 0:
		return [["shop", "去商店看看", "main", 230]] if Data.shop_open() else []
	var out: Array = []
	var it := _sel_it()
	if not it.is_empty():
		var no := _ring_left() < Items.size_of(it)
		var ring := ["ring", ("戒指满了" if _ring_left() < 1 else "戒指放不下") if no else "放进戒指", "off" if no else "line", 190]
		if kind_of(it) == "tool":
			var full := _carry.size() >= Profile.CARRY_SLOTS
			out = [["carry", "随身满了" if full else "随身带上", "off" if full else "go", 200], ring, ["sell", "卖出", "line", 160]]
		else:
			out = [["sell", "卖出", "go", 200], ring]
	if _mats > 0:
		out.append(["mats", "材料全卖", "line", 270, 0, _mats])
	if _offline():
		for b: Array in out:
			b[0] = ""
			b[2] = "off"
			if b.size() > 5:
				b[5] = 0             # 带价钱的按钮灰不下来（价钱一直是白字），断线就先不写
	return out


func hold(_p: Vector2, id: String) -> void:
	if id.begins_with("it:"):
		_pressed = int(id.trim_prefix("it:"))
		var c := _g.cell_at(_pressed)
		if c != null and not (_g.list[_pressed] as Dictionary).is_empty():
			M.press(c, true)


func hover(id: String) -> void:
	if _pressed >= 0 and int(page.call("hot", "it:%d" % _pressed)) != 2:
		var c := _g.cell_at(_pressed)
		if c != null:
			M.press(c, false)
		_pressed = -1
	if id == "grow":
		_more.queue_redraw()


func tap(id: String, _p: Vector2) -> bool:
	var p := id.split(":")
	match p[0]:
		"it":
			_pick(int(p[1]))
		"cat":
			_turn_to(p[1])
		"grow":
			if Trade.stash_price() > 0:
				page.call("deal", up_spec(page, "stash"))
		"ring_up":
			page.call("deal", up_spec(page, "ring"))
		"in":
			_take_back(int(p[1]))
		"put":
			_put_in(p[1])
		"carry", "ring":
			_put_in(p[0])
		"sell":
			var it := _sel_it()
			page.call("deal", sell_spec(_box, _key, it, 1 if kind_of(it) == "tool" else SELL_MAX))
		"mats":
			page.call("deal", mats_spec(_box))
		"shop":
			page.call("to_shop", "tool")
		_:
			return false
	return true


func _pick(i: int) -> void:
	var e: Dictionary = _g.list[i]
	if e.is_empty():
		return
	if _is_gear(i):
		page.call("go", "gear", {"uid": Data.uid_of(e["it"])})
		return
	if i == _g.sel:
		return
	Sfx.play("ui_click", -9.0)
	_g.sel = i
	_key = Profile.stack_key(e["it"])
	_g.show_index(i)
	var c := _g.cell_at(i)
	M.pop(c, Vector2(0.9, 0.9), 0.24)
	_info.queue_redraw()
	_shot.queue_redraw()
	_aim(true)
	page.call("refresh_bars", true)


func _turn_to(cat: String) -> void:
	if cat == _cat:
		return
	_cat = cat
	Sfx.play("ui_tab", -10.0)
	var tw := M.tw(_mark)
	tw.tween_property(_mark, "position:x", _cat_x(_cat_i()), 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var key := _key
	var had := _pouch.visible
	_fill(false)
	_flip(0.0)
	for c: Cell in [_paper, _cats, _void, _info, _shot]:
		c.queue_redraw()
	if _pouch.visible and not had:
		for c: Cell in [_pouch, _info, _pull]:
			M.from(c, Vector2(0.0, POUCH + FLOOR + 10.0), 0.22)
		_aim(false)
		M.from(_shot, Vector2(0.0, POUCH + FLOOR), 0.26, 0.04, true)
	else:
		_aim(_key != key)
	page.call("refresh_bars", true)


## 选中的那堆：口袋里的东西弹一下，拉链头滑到它那一列底下
func _aim(pop: bool) -> void:
	if _g.sel < 0:
		return
	var x := _g.position.x + _g.rect_of(_g.sel).get_center().x - _pull.size.x * 0.5
	if not pop:
		_pull.position.x = x
		return
	M.tw(_pull).tween_property(_pull, "position:x", x, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	M.from(_shot, Vector2(0.0, 80.0), 0.26, 0.0, true)
	_shot.turn = -0.22
	M.tw(_shot).tween_property(_shot, "turn", 0.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 选中的放一件进随身 / 储物戒
func _put_in(where: String) -> void:
	var it := _sel_it()
	var ring := where == "ring"
	if it.is_empty() or not ring and kind_of(it) != "tool":
		page.call("deny", "先挑一样东西，再放进来" if ring else "先挑一件道具，再带上")
		return
	if ring and _ring_left() < Items.size_of(it):
		page.call("deny", "储物戒空位不够，%s要占 2 格" % str(it["name"]) if Items.size_of(it) > 1 and _ring_left() > 0 else "储物戒满了，拿出来一件，或者扩一格")
		return
	if not ring and _carry.size() >= Profile.CARRY_SLOTS:
		page.call("deny", "随身四格都满了，先放回来一件")
		return
	var from := _g.position + _g.rect_of(_g.sel).get_center()
	var tex: Texture2D = Item.of(it)["tex"]
	page.call("run", "to_ring" if ring else "pack", [int(_g.list[_g.sel]["i"])], func(_r: Dictionary) -> void:
		for c in _slots:
			if c.e is Array and int(c.e[0]) == ((_ring if ring else _carry).size() - 1) and (c.i < SLOT_N) == ring:
				_fly(tex, from, _rack.position + c.position + c.size * 0.5, 100.0, c.size.y * 0.7)
				M.show(c, 0.02, 0.2)
				M.pop(c, Vector2(1.35, 1.35), 0.26, 0.2)
		Sfx.play("ui_confirm", -12.0))


## 点里面的东西：拿回仓库
func _take_back(i: int) -> void:
	var c := _slots[i]
	if not c.e is Array:
		return
	var ring := i < SLOT_N
	var at := int(c.e[0])
	var it: Dictionary = (_ring if ring else _carry)[at]
	var tex: Texture2D = c.e[1]["tex"]
	var from := _rack.position + c.position + c.size * 0.5
	page.call("run", "from_ring" if ring else "unpack", [at], func(_r: Dictionary) -> void:
		_fly(tex, from, _hero.position + _hero.size * Vector2(0.5, 0.4), 52.0, 96.0)
		_hero.zoom = Vector2.ONE
		M.after(self, 0.2, func() -> void: M.pop(_hero, Vector2(1.12, 0.88), 0.34))
		if _index(Profile.stack_key(it)) >= 0 and not Data.Gear.is_gear(it):
			_g.sel = -1
			_pick(_index(Profile.stack_key(it)))
		Sfx.play("ui_confirm", -12.0))


func _fly(tex: Texture2D, a: Vector2, b: Vector2, from: float, to: float) -> void:
	_ghost.e = tex
	_ghost.visible = true
	_ghost.position = b - _ghost.size * 0.5
	_ghost.queue_redraw()
	_ghost.slip = a - b
	_ghost.zoom = Vector2.ONE * from / _ghost.size.x
	var tw := M.tw(_ghost).set_parallel()
	tw.tween_property(_ghost, "slip", Vector2.ZERO, 0.22).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_ghost, "zoom", Vector2.ONE * to / _ghost.size.x, 0.22)
	tw.chain().tween_callback(func() -> void: _ghost.visible = false)


## 扩容的弹窗收掉以后：环转一圈，多出来的一排弹出来
func grown(what: String) -> void:
	if what == "ring":
		var q := _slots[_ring_cap - 1]
		M.pop(q, Vector2(0.1, 0.1), 0.34)
		page.call("burst", page.call("at_of", _rack.position + q.position + q.size * 0.5))
		return
	var n := _hide
	_hide = 0
	_new = n
	if _cat != "":
		_turn_to("")
	_fill(true)
	_dial.turn = -TAU * 0.6
	M.tw(_dial).tween_property(_dial, "turn", 0.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	page.call("burst", page.call("at_of", _dial.position + _dial.size * 0.5))
	_g.show_index(_g.list.size() - 1)
	for j in n:
		var c := _g.cell_at(_g.list.size() - n + j)
		if c != null:
			M.pop(c, Vector2(0.1, 0.1), 0.26, 0.03 * float(j))
	Sfx.play("ui_unlock", -9.0)


# ==================================================================== 弹窗
static func _find(s: Array, key: String) -> int:
	return s.find_custom(func(it: Dictionary) -> bool: return Profile.stack_key(it) == key)


static func _same(s: Array, key: String) -> int:
	return s.reduce(func(n: int, it: Dictionary) -> int: return n + (1 if Profile.stack_key(it) == key else 0), 0)


## 说明从物品表取，怎么卖这半句换成自己的：在这一页卖，占两格说的是储物戒
static func says(it: Dictionary) -> String:
	var tx := Items.desc(it)
	if kind_of(it) == "mat":
		return tx.get_slice("，", 0) + "，拿来换信用点" + ("，放戒指里占 2 格" if Items.size_of(it) > 1 else "")
	return tx.trim_prefix("使用：")


## 卖一堆。box["s"] 是仓库，账号变了弹窗会问 alive，那时重新读
static func sell_spec(box: Dictionary, key: String, it: Dictionary, n: int) -> Dictionary:
	var picks := func(k: int) -> Array: return [[_find(box["s"], key), k]]
	var most := func() -> int: return mini(_same(box["s"], key), SELL_MAX)
	return {"title": "卖掉", "word": "卖出／换钱／", "yes": "卖掉", "kind": "go", "text": says(it), "qty": [mini(n, most.call()), most.call()], "max": most,
			"items": func(k: int) -> Array: return [Item.of(it, k)],
			"cost": func(k: int) -> int: return -Trade.sell_value(box["s"], picks.call(k)),
			"send": func(k: int) -> Array: return ["sell", [picks.call(k)]],
			"alive": func() -> bool:
				box["s"] = Profile.stash()
				return _find(box["s"], key) >= 0,
			"ok": func(r: Dictionary) -> Dictionary: return {"title": "卖掉了", "line": "%s %d 件" % [str(it["name"]), _lost(r)]}}


static func _lost(r: Dictionary) -> int:
	return (r["lost"] as Array).reduce(func(n: int, l: Array) -> int: return n + int(l[1]), 0)


## 每种材料一项，同样的不分两项
static func mat_picks(s: Array) -> Array:
	var n := {}
	var at := {}
	for i in s.size():
		if kind_of(s[i]) == "mat":
			var k := Profile.stack_key(s[i])
			at[k] = at.get(k, i)
			n[k] = mini(int(n.get(k, 0)) + 1, SELL_MAX)
	return at.keys().map(func(k: String) -> Array: return [at[k], n[k]])


static func mats_spec(box: Dictionary) -> Dictionary:
	return {"title": func(_k: int) -> String: return "材料全卖，%d 件" % mat_picks(box["s"]).reduce(func(a: int, p: Array) -> int: return a + int(p[1]), 0),
			"word": "清仓／换钱／", "yes": "卖掉", "kind": "go",
			"items": func(_k: int) -> Array: return mat_picks(box["s"]).map(func(p: Array) -> Dictionary: return Item.of(box["s"][p[0]], p[1])),
			"cost": func(_k: int) -> int: return -Trade.sell_value(box["s"], mat_picks(box["s"])),
			"send": func(_k: int) -> Array: return ["sell", [mat_picks(box["s"])]],
			"alive": func() -> bool:
				box["s"] = Profile.stash()
				return not mat_picks(box["s"]).is_empty(),
			"ok": func(r: Dictionary) -> Dictionary: return {"title": "卖掉了", "line": "%d 件材料" % _lost(r)}}


static func up_spec(pg: Node, what: String) -> Dictionary:
	var ring := what == "ring"
	var nm := "储物戒" if ring else "背包"
	var step := 1 if ring else int(Econ.ECON.STASH_STEP)
	var cap := func() -> int: return Profile.ring_cap() if ring else Profile.stash_cap()
	var pic := AtlasTexture.new()    # 背包就用页上那只书包的印花，一色的，染成蓝
	pic.atlas = MArt.sheet()
	pic.region = MArt.print_at("pack")
	var item := Item.plain(nm, load("res://assets/ui/shop/ring.png") as Texture2D if ring else pic, K.HOT)
	if ring:
		item["sub"] = "多带一件，倒下了也不掉"
	else:
		item["ink"] = VK.ACCENT
	return {"title": "扩容", "word": "扩容／再大点／", "yes": "扩容", "kind": "hot", "items": [item],
			"rows": func(_k: int) -> Array: return [["能放", "%d 格" % cap.call(), "%d 格" % (cap.call() + step)]],
			"cost": func(_k: int) -> int: return maxi(Trade.ring_price() if ring else Trade.stash_price(), 0),
			"send": func(_k: int) -> Array: return ["upgrade_ring" if ring else "upgrade_stash", []],
			"alive": func() -> bool: return (Trade.ring_price() if ring else Trade.stash_price()) > 0,
			"ok": func(_r: Dictionary) -> Dictionary: return {"title": "扩好了", "items": [item], "line": "现在能放 %d 格" % cap.call()},
			"then": func(_r: Dictionary) -> void:
				var p: Object = pg.call("pane")
				if p != null and p.has_method("grown"):
					p.call("grown", what)}


# ==================================================================== 画：左边
## 一整片蓝，右下一点网点，别的都不放。top = 架子从哪儿起
func _paint_side(pen: HK.Pen, sz: Vector2, _c: Cell, top: float) -> void:
	_seen = true
	K.box(pen, Rect2(Vector2.ZERO, sz), VK.ACCENT)
	var hd := sz.x * 0.95
	K.stamp(pen, "half", Rect2(sz.x - hd, top + K.SHEET - hd, hd, hd), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.1))


func _full_col() -> Color:
	return K.GO if _used >= _cap else (K.HOT if _used >= _cap * 0.9 else VK.ACCENT)


## 书包：和都市计划那只鸽子一个画法，一整块、底色挖缝，袋口的拉链当嘴。快满了眯眼，满了挤成一条缝
func _paint_hero(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var w := Color.WHITE
	var b := VK.ACCENT
	var u := sz.x / 200.0
	var t := Transform2D(-0.12, Vector2(u, u), 0.0, sz * 0.5) * Transform2D(0.0, Vector2(-100.0, -100.0))
	var put := func(r: Rect2, rad: float, col: Color) -> void: pen.poly(t * Cap.rr(r, rad), col)
	for x: float in [0.0, 158.0]:
		put.call(Rect2(x, 104.0, 42.0, 74.0), 17.0, w)
	put.call(Rect2(66.0, 2.0, 68.0, 60.0), 26.0, w)
	put.call(Rect2(81.0, 17.0, 38.0, 40.0), 13.0, b)
	put.call(Rect2(21.0, 29.0, 158.0, 170.0), 46.0, b)
	put.call(Rect2(27.0, 35.0, 146.0, 158.0), 40.0, w)
	put.call(Rect2(46.0, 134.0, 108.0, 49.0), 19.0, b)
	put.call(Rect2(53.0, 141.0, 94.0, 35.0), 13.0, w)
	# 袋口：一条底色，上面一颗颗齿，左边挂个拉链头
	var mouth := func(k: float, up: float) -> Vector2: return t * Vector2(lerpf(27.0, 173.0, k), 103.0 + 13.0 * sin(PI * k) + up)
	var lip := PackedVector2Array()
	for i in 17:
		lip.append(mouth.call(float(i) / 16.0, 0.0))
	pen.draw_polyline(lip, b, 15.0 * u)
	for i in 15:
		var k := (float(i) + 0.8) / 15.6
		pen.draw_line(mouth.call(k, -4.0), mouth.call(k, 4.0), w, 4.6 * u)
	put.call(Rect2(52.0, 99.0, 25.0, 23.0), 9.0, b)
	put.call(Rect2(56.0, 103.0, 17.0, 15.0), 6.0, w)
	put.call(Rect2(57.0, 112.0, 15.0, 33.0), 7.5, b)
	put.call(Rect2(60.5, 114.0, 8.0, 27.0), 4.0, w)
	for i in 2:
		var e := Vector2(70.0 + 60.0 * float(i), 71.0)
		if _used >= _cap:
			var d := 1.0 if i == 0 else -1.0
			pen.draw_polyline(t * PackedVector2Array([e + Vector2(-9.0 * d, -9.0), e + Vector2(8.0 * d, 0.0), e + Vector2(-9.0 * d, 9.0)]), b, 7.0 * u)
			continue
		var eye := PackedVector2Array()
		for j in 13:
			eye.append(e + Vector2.from_angle(PI * float(j) / 12.0) * Vector2(14.0, 6.0 if _used >= _cap * 0.9 else 13.0))
		pen.poly(t * eye, b)
		pen.draw_polyline(t * PackedVector2Array([e + Vector2(-18.0, 0.0), e + Vector2(18.0, 0.0)]), b, 6.0 * u)
		pen.circle(t * (e + Vector2(5.0, 4.5)), 2.6 * u, w)


## 容量环：装了多少就填多少，两头是圆的
func _paint_dial(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var c := sz * 0.5
	var r := c.x - 10.0
	pen.circle(c, r + 9.0, VK.ACCENT)
	pen.circle(c, r, K.BLACK)
	var k := clampf(float(_used) / maxf(float(_cap), 1.0), 0.0, 1.0)
	pen.band(c, r - 25.0, r - 10.0, 0.0, TAU, Color("2b3767"))
	if k <= 0.0:
		return
	var col := _full_col()
	var a := -PI * 0.5
	pen.band(c, r - 25.0, r - 10.0, a, a + TAU * k, col)
	if k < 1.0:
		for e: float in [a, a + TAU * k]:
			pen.circle(c + Vector2.from_angle(e) * (r - 17.5), 7.5, col)


func _paint_num(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var c := sz * 0.5
	var full := _used >= _cap
	K.flat(pen, "满了" if full else str(_used), c.x, c.y - 9.0, 40 if full else 46, K.GO if full else Color.WHITE, 1)
	K.flat(pen, "%d／%d 格" % [_used, _cap] if full else "／%d 格" % _cap, c.x, c.y + 27.0, 21, K.TXT_SUB, 1)


func _paint_more(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	var price := Trade.stash_price()
	if price < 0:
		pen.poly(Cap.rr(r, 999.0), Color(K.BLACK, 0.45))
		K.flat(pen, "最大了", sz.x * 0.5, sz.y * 0.5, 24, K.PALE, 1)
		return
	var hot := _used >= _cap
	if hot:
		pen.poly(Transform2D(0.0, Vector2(4.0, 5.0)) * Cap.rr(r, 999.0), K.GO)
	K.btn(pen, r, "", 24, "hot" if hot else "solid", int(page.call("hot", "grow")) == 2)
	var ink := K.INK if hot else Color.WHITE
	var tx := VK.fmt_int(price)
	var w := K.width("扩容", 26) + 58.0 + K.width(tx, 24)
	var x := (sz.x - w) * 0.5
	x += K.flat(pen, "扩容", x, sz.y * 0.5, 26, ink) + 34.0
	pen.icon(MArt.icon("lingshi"), Vector2(x, sz.y * 0.5), 34.0)
	K.flat(pen, tx, x + 24.0, sz.y * 0.5, 24, ink)
	c.hits.append(["grow", r])


## 压在蓝底上的深色架子，上面两个角是圆的；右边多出来的一截垫在纸的圆角后面
func _paint_rack(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var w := SIDE + inset
	K.soft4(pen, Rect2(0.0, 0.0, w, sz.y), K.PANEL, K.SHEET, K.SHEET, 0.0, 0.0)
	K.box(pen, Rect2(w - 2.0, sz.y - K.SHEET * 2.0, sz.x - w + 2.0, K.SHEET * 2.0), K.PANEL)
	var x := inset + PADX
	for i in 2:
		var y := (_slots[SLOT_N].position.y - _slots[0].position.y) * float(i) + 27.0
		K.flat(pen, ["储物戒", "随身"][i], x, y, 24)
		K.flat(pen, ["倒下了也不掉", "进图就能用"][i], w - PADX, y, 21, K.TXT_SUB, 2)
	for q in _slots:
		if not q.visible:
			continue
		var r := Rect2(q.position, q.size)
		if q.e is Array:
			c.hits.append(["in:%d" % q.i, r.grow(4.0)])
		elif q.i >= SLOT_N:
			c.hits.append(["put:carry", r.grow(4.0)])
		else:
			c.hits.append(["put:ring" if q.i < _ring_cap else "ring_up", r.grow(4.0)])


func _paint_slot(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	if c.e is Array:
		Item.tile(pen, r, c.e[1])
		# 小格子按比例算出来的圆角太小，和旁边的空格子盖成一样
		for i in 4:
			K.bite(pen, Vector2(r.position.x if i in [0, 3] else r.end.x, r.position.y if i < 2 else r.end.y), i, K.SOFT, K.PANEL)
		return
	var m := r.get_center()
	if c.i >= SLOT_N or c.i < _ring_cap:
		K.soft(pen, r, SLOT_OFF)
	elif c.i == _ring_cap:
		# 下一格：花钱就能扩出来
		K.soft(pen, r, SLOT_NO)
		for v: Vector2 in [Vector2(28.0, 7.0), Vector2(7.0, 28.0)]:
			K.soft(pen, Rect2(m - v * 0.5, v), K.HOT_L, 3.5)
	else:
		K.soft(pen, r, SLOT_NO)
		K.icon(pen, "lock", m, 24.0, K.TXT_OFF, SLOT_NO)


## 空格子的圆角，和 Item.tile 一样
func _rad(sz: Vector2) -> float:
	return clampf(minf(sz.x, sz.y) * 0.12, 7.0, 18.0)


# ==================================================================== 画：右边
func _cat_x(i: int) -> float:
	return _x0 + CAT_W * float(i)


## 一张纸，左边两个角是圆的，压在左半边上面。东西少的时候右下印一枚淡的，半截插在口袋里，别空着一大片
func _paint_paper(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft4(pen, Rect2(Vector2.ZERO, sz), K.HEAD, K.SHEET, 0.0, 0.0, K.SHEET)
	K.soft(pen, Rect2(EDGE - 4.0, 14.0, CAT_W * float(CATS.size()) + 8.0, 60.0), K.ROW_A, 999.0)
	if _airy or _void.visible and not _all.is_empty():
		var s := sz.y * 0.68
		var end := _seam + TEETH * 0.5 if _pouch.visible else sz.y
		K.stamp(pen, PRINT[_cat], Rect2(_right - _paper.position.x - s, end - s * 0.78, s, s), Rect2(0.0, 0.0, sz.x, end), K.PRINT_L)


func _paint_cats(pen: HK.Pen, _sz: Vector2, c: Cell) -> void:
	var y := 44.0
	for i in CATS.size():
		var q := Rect2(_cat_x(i) - c.position.x, 10.0, CAT_W, 68.0)
		var on := str(CATS[i][0]) == _cat
		# 「全部」不写件数：旁边那圈写的是格子，两个数对不上会让人以为错了
		var n := str(_count(CATS[i][0])) if CATS[i][0] != "" else ""
		var w := K.width(CATS[i][1], 24) + (8.0 + K.width(n, 21) if n != "" else 0.0)
		var x := q.get_center().x - w * 0.5
		K.flat(pen, CATS[i][1], x, y, 24, Color.WHITE if on else K.INK)
		if n != "":
			K.flat(pen, n, x + w, y + 1.0, 21, Color(1, 1, 1, 0.82) if on else K.INK_SUB, 2)
		c.hits.append(["cat:" + str(CATS[i][0]), q])
	# 材料这一类页脚的「材料全卖」已经写着同一个数
	if _worth > 0 and _cat != "mat":
		var ex := _right - c.position.x
		var w := K.flat(pen, VK.fmt_int(_worth), ex, y, 25, K.INK, 2)
		pen.icon(MArt.icon("lingshi"), Vector2(ex - w - 24.0, y), 34.0)
		K.flat(pen, "一共值", ex - w - 50.0, y, 21, K.INK_SUB, 2)


func _paint_tile(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	var e: Dictionary = c.e
	if e.is_empty():
		K.soft(pen, r, K.PALE if c.i >= _g.list.size() - _new else Color(K.ROW_A, 0.62), _rad(sz))
		return
	if not e.has("d"):
		e["d"] = Item.of(e["it"], e["n"])
	Item.tile(pen, r, e["d"], 1 if c.i == _g.sel else 0)


## 口袋：上沿一条拉链，底下两个角是圆的
func _paint_pouch(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft4(pen, Rect2(3.0, TEETH * 0.5, sz.x - 6.0, sz.y - TEETH * 0.5), K.PALE, 0.0, 0.0, K.SHEET, K.SHEET)
	K.soft(pen, Rect2(0.0, 0.0, sz.x, TEETH), K.BLACK, 999.0)
	var n := floori((sz.x - 28.0) / 10.0)
	var x := (sz.x - float(n) * 10.0) * 0.5
	for i in n:
		K.box(pen, Rect2(x + 10.0 * float(i) + 1.0, 4.0 if i % 2 == 0 else 8.0, 8.0, 6.0), K.RULE)


func _paint_info(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var it := _sel_it()
	if it.is_empty():
		return
	var y := sz.y * 0.5
	var x := 194.0
	var ex := sz.x - 32.0
	var lo := 1 << 30
	var hi := 0
	var n := 0
	for o: Dictionary in _box["s"]:
		if Profile.stack_key(o) == _key:
			n += 1
			lo = mini(lo, int(o["value"]))
			hi = maxi(hi, int(o["value"]))
	var nw := K.flat(pen, str(it["name"]), x, y - 15.0, 32, K.INK)
	K.tag(pen, Vector2(x + nw + 16.0 + maxf(K.width(str(n), 21) + 27.0, 43.5) * 0.5, y - 15.0), str(n), 21)
	# 同样的东西产地深浅不同，价钱也不同
	var v := VK.fmt_int(lo) if lo == hi else "%s～%s" % [VK.fmt_int(lo), VK.fmt_int(hi)]
	var vw := K.flat(pen, v, ex, y, 32, K.INK, 2)
	pen.icon(MArt.icon("lingshi"), Vector2(ex - vw - 26.0, y), 40.0)
	var pw := K.flat(pen, "一件", ex - vw - 56.0, y + 1.0, 21, K.PALE_T, 2)
	K.fit(pen, says(it), x, y + 25.0, 21, ex - vw - 56.0 - pw - 30.0 - x, K.PALE_T)


func _paint_shot(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var it := _sel_it()
	if it.is_empty():
		return
	var tex: Texture2D = Item.of(it)["tex"]
	pen.icon(tex, sz * 0.5 + Vector2(3.0, 4.0), 92.0, Color(K.BLACK, 0.16))
	pen.icon(tex, sz * 0.5, 92.0)


## 只垂下来一点点：它会停在名字上头，不能压着字
func _paint_pull(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var x := sz.x * 0.5
	K.plate(pen, Cap.rr(Rect2(x - 18.0, 2.0, 36.0, 26.0), 9.0), K.GO, K.HOT, Vector2(3, 3))
	pen.poly(Cap.rr(Rect2(x - 7.0, 9.0, 14.0, 27.0), 7.0), K.INK)
	pen.circle(Vector2(x, 29.0), 3.0, K.PALE)


## 空的：整个仓库空了店长出来拉客，只是这一类没有就写一句
func _paint_void(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if _all.is_empty():
		var s := minf(sz.y * 0.96, 700.0)
		pen.draw_texture_rect(MArt.main("clerk"), Rect2(sz.x - s - 50.0 - inset, sz.y - s + 6.0, s, s), false)
		var y := sz.y * 0.42
		K.flat(pen, "背包比脸还干净", EDGE + 34.0, y, 46, K.INK, 0, Cap.slant())
		K.flat(pen, "出去跑一趟，或者上我这儿挑两样？" if Data.shop_open() else "出去跑一趟，捡点好的回来。", EDGE + 36.0, y + 56.0, 24, K.INK_SUB)
		return
	var tx: Array = NONE.get(_cat, NONE["tool"])
	var c := Vector2((_right + _x0) * 0.5 - _void.position.x, sz.y * 0.44)
	K.flat(pen, tx[0], c.x, c.y - 24.0, 40, K.INK, 1, Cap.slant())
	K.flat(pen, tx[1] if _cat != "tool" or Data.shop_open() else "进图能搜到", c.x, c.y + 28.0, 23, K.INK_SUB, 1)
