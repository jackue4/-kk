extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 养成：一枚传承的整页。左边是它自己的海报：一整片主色、两排对着滚的名字、一张大吊卡，底下一条选别的传承；
## 右边一叠斜边的纸，三张（lo_grow_stats / _skills / _wake），往后翻是新的一张推上来，往前翻是把上面这张抽走，左边不动。
## 斜边和滚动大字是用户点名要的（参考图 4），整屏就留这两样，别的都是圆角块（用户 2026-12-29）。
## 换一枚传承只换内容：旧卡甩走、新卡甩进来，斜面铺上新颜色，右边的数滚过去。
## 每张纸：setup(这一屏, 参数) / enter(等几秒) / swap(往哪边) / sync() / actions() / tap() / keep()。故意不写 class_name。

const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Unl := preload("res://scripts/unlocks.gd")
const SHEETS := {
	"stats": preload("res://scripts/loadout/lo_grow_stats.gd"),
	"skills": preload("res://scripts/loadout/lo_grow_skills.gd"),
	"wake": preload("res://scripts/loadout/lo_grow_wake.gd"),
}
const ORDER := ["stats", "skills", "wake"]
const ASPECT := 400.0 / 848.0    # 吊卡宽比高
const HOLE := 0.055              # 挂孔在卡高的几成，晃和飞都绕着它
const PLATE := Rect2(0.03, 0.865, 0.94, 0.12)
const TILT := -0.075             # 卡和大字歪多少
const TRAY_H := 108.0            # 小头像那条黑槽
const TRAY_GAP := 20.0           # 离底边
const STRIP_H := TRAY_H + TRAY_GAP + 10.0       # 吊卡让出来多高
const AV := 84.0
const AV_GAP := 13.0
const TIER_COL: Array[Color] = [K.BLACK, K.BLACK, VK.ACCENT, K.HOT, K.GO, K.BLACK]

var id := ""
var tab := "stats"
var sheet: Control
var lw := 640.0                  # 海报多宽（斜边的中点）
var lean := 60.0                 # 斜边上下各偏多少
var _ids: Array = []             # 自己有的：本命在前，然后高阶、熟练高的
var _from := Rect2()             # 上一屏那张卡在哪儿
var _bound := ""
var _slab: Cell
var _rows: Control
var _types: Array[Type] = []
var _card: Cell
var _badge: Cell
var _rail: Cell
var _strip: Control
var _veils: Array[Cell] = []     # 槽两头渐渐变黑，后面还有
var _avs: Array[Cell] = []
var _sx := 0.0                   # 小头像带滚到哪儿
var _sv := 0.0
var _grab := ""                  # 手指抓着哪一块：strip / card / feed
var _gx := 0.0
var _rest := ""                  # 刚办成，按钮先写着什么歇一下
var _nap: Tween


func build(arg: Dictionary) -> void:
	lw = inset + clampf((size.x - inset * 2.0) * 0.4, 640.0, 780.0)
	lean = size.y * 0.06
	_from = arg.get("from", Rect2())
	tab = str(arg.get("tab", "stats"))
	_ids = _owned()
	id = str(arg.get("id", ""))
	if not _ids.has(id):
		id = str(_ids[0]) if not _ids.is_empty() else ""
	var base := ColorRect.new()
	base.color = K.STAGE
	base.size = size
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	if id == "":
		_empty()
		return
	_bound = Store.bound_id_raw()
	_slab = _new_slab()
	_rows = Control.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.rotation = TILT
	add_child(_rows)
	var h := size.y * 0.42
	for i in 2:
		var t := Type.new()
		t.position = Vector2(-40.0, 14.0 + h * float(i))
		t.size = Vector2(lw + lean + 90.0, h)
		_rows.add_child(t)
		_types.append(t)
	_name_rows()
	_rail = raw(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.soft(pen, Rect2(Vector2.ZERO, sz), K.BLACK, K.SOFT + 6.0), Rect2())
	_card = _new_card()
	sheet = _new_sheet(arg)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.clip_contents = true
	add_child(_strip)
	move_child(_strip, _rail.get_index() + 1)
	_veils.clear()
	for i in 2:
		var c := raw(_paint_veil, Rect2(0.0, 0.0, 40.0, TRAY_H - 8.0))
		c.i = i
		move_child(c, _strip.get_index() + 1 + i)
		_veils.append(c)
	_fill_strip()


func keep() -> Dictionary:
	var out := {"id": id, "tab": tab}
	if sheet != null:
		out.merge(sheet.keep())
	return out


func has_back() -> bool:
	return true


func hit_t() -> float:
	return 0.3


## 自己有的。没得到的在图鉴里看
func _owned() -> Array:
	var out := Store.owned_ids().filter(func(k: String) -> bool: return Inh.playable(k))
	var rank := func(k: String) -> int: return (100000 if Store.is_bound(k) else 0) + Inh.tier_of(k) * 1000 + Store.lv(k)
	out.sort_custom(func(a: String, b: String) -> bool:
		var ka: int = rank.call(a)
		var kb: int = rank.call(b)
		return ka > kb if ka != kb else Inh.index_of(a) < Inh.index_of(b))
	return out


# ==================================================================== 量
## 纸的斜边在 y 这一行的 x
func edge(y: float) -> float:
	return lw + lean * (1.0 - 2.0 * y / size.y)


## 右边所有的块贴着的两条线：左边让出斜边和圆角，右边和页脚的按钮对齐
func left() -> float:
	return lw + lean + 26.0


func x1() -> float:
	return size.x - inset - 40.0


## 右边那张纸的形状：斜边上下两个尖角磨圆，另外两个角在屏外
func paper() -> PackedVector2Array:
	return K.ease_corners(PackedVector2Array([Vector2(edge(0.0), 0.0), Vector2(size.x + 60.0, 0.0), Vector2(size.x + 60.0, size.y), Vector2(edge(size.y), size.y)]), K.SHEET)


func tint() -> Color:
	return MArt.tint(id)


# ==================================================================== 摆
## 不进页的排队：便宜的，或者进场第一帧就得看得见的
func raw(paint: Callable, r: Rect2, to: Control = null) -> Cell:
	var c := add(paint, r, to)
	cells.erase(c)
	return c


func _new_slab() -> Cell:
	var c := raw(_paint_slab, Rect2(0.0, 0.0, lw + lean + K.SHEET * 2.0, size.y))
	c.e = id
	return c


func _name_rows() -> void:
	for i in 2:
		var t := _types[i]
		t.core = tint()
		t.setup(Inh.name_of(id) + "／", roundi(t.size.y * 0.84), Color(1, 1, 1, 0.3 if i == 0 else 0.6), 70.0 if i == 0 else -54.0, i == 1)


func _new_card() -> Cell:
	var h0 := size.y - (STRIP_H if _ids.size() > 1 else 0.0)
	var h := h0 * 0.92
	var w := h * ASPECT
	var c := raw(_paint_card, Rect2((inset + lw) * 0.5 - w * 0.5 - 6.0, (h0 - h) * 0.5, w, h))
	c.e = id
	c.pivot_offset = Vector2(w * 0.5, h * HOLE)
	_badge = raw(_paint_badge, Rect2(-34.0, h * 0.14, 116.0, 56.0), c)
	_badge.pivot_offset = _badge.size * 0.5
	_badge.visible = Store.is_bound(id)
	_need(c)
	return c


## 卡面没在手里就排队去取
func _need(c: Cell) -> void:
	var cid := str(c.e)
	if MArt.card_held(cid) != null or not bool(page.call("cards")):
		return
	var ref: WeakRef = weakref(c)
	page.call("late", func() -> void:
		MArt.card(cid)
		var o := ref.get_ref() as Cell
		if o != null:
			o.queue_redraw())


func cards_ready() -> void:
	if _card != null:
		_need(_card)


func _new_sheet(arg: Dictionary) -> Control:
	var s: Control = (SHEETS[tab] as GDScript).new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.size = size
	add_child(s)
	move_child(s, _card.get_index())
	s.call("setup", self, arg)
	return s


# ---------------------------------------------------------------- 小头像带
func _fill_strip() -> void:
	for c in _avs:
		cells.erase(c)
		c.queue_free()
	_avs.clear()
	for i in _ids.size():
		var c := add(_paint_av, Rect2(0.0, (TRAY_H - AV) * 0.5, AV, AV), _strip)
		c.e = _ids[i]
		c.i = i
		c.pivot_offset = c.size * 0.5
		_avs.append(c)
	_lay_tray()
	# 就一枚没得换，不摆这条槽，卡挂正中
	for c: Control in [_rail, _strip] + _veils:
		c.visible = _ids.size() > 1
	_show_av(_ids.find(id))


## 槽有多少枚就多宽，装不下才滚
func _lay_tray() -> void:
	var full := edge(size.y - TRAY_GAP) - 28.0 - inset - 24.0
	var w := minf(24.0 + float(_avs.size()) * (AV + AV_GAP) - AV_GAP, full)
	_rail.position = Vector2(inset + 24.0, size.y - TRAY_GAP - TRAY_H)
	_rail.size = Vector2(w, TRAY_H)
	_rail.queue_redraw()
	_strip.position = _rail.position + Vector2(6.0, 0.0)
	_strip.size = Vector2(w - 12.0, TRAY_H)
	_veils[0].position = _strip.position + Vector2(0.0, 4.0)
	_veils[1].position = _strip.position + Vector2(_strip.size.x - _veils[1].size.x, 4.0)


func _max_sx() -> float:
	return maxf(12.0 + float(_avs.size()) * (AV + AV_GAP) - AV_GAP - _strip.size.x, 0.0)


func _lay_strip() -> void:
	for i in _avs.size():
		var c := _avs[i]
		c.position.x = 6.0 + float(i) * (AV + AV_GAP) - _sx
		c.visible = c.position.x > -AV - 8.0 and c.position.x < _strip.size.x + 8.0
	_veils[0].self_modulate.a = clampf(_sx / 30.0, 0.0, 1.0)
	_veils[1].self_modulate.a = clampf((_max_sx() - _sx) / 30.0, 0.0, 1.0)


## 选中的那枚露出来，旁边再多露半个
func _show_av(i: int) -> void:
	var x := 6.0 + float(i) * (AV + AV_GAP)
	_sx = clampf(clampf(_sx, x + AV * 1.5 + AV_GAP - _strip.size.x, x - AV * 0.6), 0.0, _max_sx())
	_lay_strip()


# ==================================================================== 进场、换
func enter(_dir: int, wait := 0.0) -> void:
	if id == "":
		_swing(cells[0], 1.0, wait, Vector2(-size.x * 0.6, -60.0))
		M.from(cells[1], Vector2(size.x * 0.5, 0.0), 0.3, wait + 0.1)
		return
	M.from(_slab, Vector2(-lw * 1.3, 0.0), 0.28, wait)
	for t in _types:
		t.kick(1500.0)
		M.show(t, 0.12, wait + 0.12)
	for c: Cell in [_rail] + _veils:
		M.from(c, Vector2(0.0, STRIP_H + 10.0), 0.24, wait + 0.1)
	for i in _avs.size():
		if _avs[i].visible:
			M.from(_avs[i], Vector2(0.0, STRIP_H + 10.0), 0.26, wait + 0.12 + 0.025 * float(mini(i, 8)), true)
	sheet.position.x = _off()
	M.tw(sheet).tween_property(sheet, "position:x", 0.0, 0.3).set_delay(wait + 0.02).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	sheet.call("enter", wait + 0.12)
	_fly_in(wait)


func _off() -> float:
	return size.x - lw + lean + 60.0


## 卡从上一屏挂着的地方飞过来，一路放大，走一段弧线；没有就从左边甩进来
func _fly_in(wait: float) -> void:
	var c := _card
	if _from.size.y < 10.0:
		_swing(c, 1.0, wait, Vector2(-lw * 0.95, -60.0))
		return
	var a := _from.position + Vector2(_from.size.x * 0.5, _from.size.y * HOLE) - c.position - c.pivot_offset
	var k := _from.size.y / c.size.y
	var fly := func(x: float) -> void:
		var q := 1.0 - pow(1.0 - x, 2.4)
		c.slip = a * (1.0 - q) + Vector2(0.0, -110.0 * sin(PI * q))
		c.zoom = Vector2.ONE * lerpf(k, 1.0, q)
		c.turn = lerpf(-TILT, 0.0, q) - 0.16 * sin(PI * q)
	fly.call(0.0)
	var t := M.tw(c)
	t.tween_method(fly, 0.0, 1.0, 0.32).set_delay(wait)
	t.tween_callback(_land.bind(c))


## 甩进来，挂住晃两下
func _swing(c: Cell, dir: float, wait: float, off: Vector2) -> void:
	c.slip = off
	c.turn = -0.42 * dir
	var t := M.tw(c).set_parallel()
	t.tween_property(c, "slip", Vector2.ZERO, 0.26).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	t.tween_property(c, "turn", 0.05 * dir, 0.22).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var s := M.tw(c)
	s.tween_property(c, "turn", -0.02 * dir, 0.1).set_delay(wait + 0.22).set_trans(Tween.TRANS_SINE)
	s.tween_property(c, "turn", 0.0, 0.1).set_trans(Tween.TRANS_SINE)


func _land(c: Cell) -> void:
	Sfx.play("thud", -13.0)
	M.pop(c, Vector2(1.04, 0.965), 0.2)
	c.turn = 0.03
	M.tw(c).tween_property(c, "turn", 0.0, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 上面换了页签
func show_tab(to: String) -> void:
	if to == tab or id == "":
		tab = to
		return
	var on := ORDER.find(to) > ORDER.find(tab)
	tab = to
	_wake_up()
	var old := sheet
	cells = cells.filter(func(c: Cell) -> bool: return not old.is_ancestor_of(c))
	sheet = _new_sheet({})
	Sfx.play("dodge", -17.0)
	var t := M.tw(old)
	if on:
		sheet.position.x = _off()
		M.tw(sheet).tween_property(sheet, "position:x", 0.0, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
		t.tween_property(old, "modulate", Color(0.42, 0.48, 0.66), 0.08)
		t.tween_interval(0.2)
	else:
		move_child(sheet, old.get_index())
		t.tween_property(old, "position:x", _off(), 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(old.queue_free)
	sheet.call("enter", 0.05)
	# 一帧画一块，手机上翻页那一下不顿
	for c: Cell in sheet.get("parts"):
		page.call("late_cell", c)


## 换一枚传承
func pick(to: String) -> void:
	if to == id or not _ids.has(to):
		return
	var dir := 1.0 if _ids.find(to) > _ids.find(id) else -1.0
	id = to
	_wake_up()
	Sfx.play("ui_tab", -8.0)
	Sfx.play("dodge", -17.0)
	var was := _slab
	_slab = _new_slab()
	move_child(_slab, was.get_index() + 1)
	M.from(_slab, Vector2(lw * 1.25 * dir, 0.0), 0.26)
	M.after(was, 0.27, was.queue_free)
	_name_rows()
	for t in _types:
		t.kick(1300.0)
	var old := _card
	var o := M.tw(old).set_parallel()
	o.tween_property(old, "slip", Vector2(-dir * lw, 60.0), 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	o.tween_property(old, "turn", 0.5 * dir, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	o.chain().tween_callback(old.queue_free)
	_card = _new_card()
	_swing(_card, -dir, 0.03, Vector2(dir * lw * 1.05, -60.0))
	for c in _avs:
		c.queue_redraw()
	var i := _ids.find(id)
	_show_av(i)
	M.pop(_avs[i], Vector2(1.18, 1.18), 0.26)
	sheet.call("swap", dir)
	page.call("refresh_bars")


## 点了升级、觉醒：卡弹一下
func cheer() -> void:
	M.pop(_card, Vector2(1.09, 1.09), 0.34)
	_card.turn = 0.07
	M.tw(_card).tween_property(_card, "turn", 0.0, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	for t in _types:
		t.kick(1500.0)


func sync(_r: Dictionary) -> void:
	var now := _owned()
	if now.is_empty() or id == "" or (now.size() > 1) != (_ids.size() > 1):
		if now != _ids:
			_again()
		return
	var gone := not now.has(id)
	if now != _ids:
		_ids = now
		_fill_strip()
	if gone:
		id = ""
		pick(str(_ids[0]))
	var b := Store.bound_id_raw()
	if b != _bound:
		_bound = b
		_badge.visible = b == id
		if b == id:
			M.pop(_badge, Vector2(2.2, 2.2), 0.26)
			cheer()
	for c in _avs:
		c.queue_redraw()
	_card.queue_redraw()
	if not gone:
		sheet.call("sync")


## 从有到没有、从没有到有、从一枚到两枚：整屏重摆
func _again() -> void:
	var arg := keep()
	for c: Node in get_children():
		c.free()
	cells.clear()
	_types.clear()
	_avs.clear()
	_strip = null
	sheet = null
	build(arg)


# ==================================================================== 页脚
func note() -> String:
	if id == "":
		return ""
	var need := shut_lv(id)
	if need > 0 and tab != "wake":
		return "%s传承 %d 级能用，现在还变不了身" % [Inh.tier_name(Inh.tier_of(id)), need]
	return str(sheet.call("note"))


## 这枚几级才变得了身，0 = 现在就能
static func shut_lv(k: String) -> int:
	var t := Inh.tier_of(k)
	return 0 if Unl.tier_open(t) else Unl.lv_of(str(Unl.TIER_ID[mini(t, Unl.TIER_ID.size() - 1)]))


func dots() -> Array:
	return ["wake"] if id != "" and Store.can_awaken(id) else []


func waiting(op: String) -> bool:
	return str(page.get("trade").call("pending")) == op


## 刚喂完、刚点亮：按钮先写着这几个字歇一下再亮，免得接着又花一份
func rest(word: String) -> void:
	_wake_up()
	_rest = word
	_nap = M.after(self, 0.8, func() -> void:
		_wake_up()
		page.call("refresh_bars"))
	page.call("refresh_bars")


func _wake_up() -> void:
	_rest = ""
	if _nap != null:
		_nap.kill()


func actions() -> Array:
	if id == "":
		return [["draw", "去抽", "go", 200.0] if Unl.has("inherit") else ["", "%d 级开放传承" % Unl.lv_of("inherit"), "off", 240.0]]
	var out: Array = [["", _rest, "off", 200.0]] if _rest != "" else sheet.call("actions")
	if Store.is_bound(id):
		out.append(["", "带着呢", "off", 160.0])
	elif Store.cnt(id) < 1:
		if out.is_empty() and Unl.has("inherit") and Inh.obtainable(id):
			out.append(["draw", "去抽", "go", 200.0])      # 三张纸都一样：带不上就给一条去弄份数的路
		out.append(["", "带上要 1 份", "off", 200.0])
	else:
		out.append(["bind", "带上", "go" if out.is_empty() else "line", 160.0])
	return out


func tap(what: String, p: Vector2) -> bool:
	if what.begins_with("av:"):
		var i := int(what.trim_prefix("av:"))
		if i < _ids.size():
			pick(str(_ids[i]))
	elif what == "bind":
		_ask_bind()
	elif what == "draw":
		page.call("leave_to", "inherit")
	else:
		return sheet != null and bool(sheet.call("tap", what, p))
	return true


func _ask_bind() -> void:
	var me := id
	page.call("deal", {
		"title": "换它上场", "word": "换人／上场／", "yes": "带上", "kind": "go", "arrow": true,
		"items": func(_n: int) -> Array:
			var old := Store.bound_id_raw()
			return ([Item.skill(old)] if Store.is_owned(old) else []) + [Item.skill(me)],
		"text": func(_n: int) -> String: return "花 1 份，还剩 %d 份。熟练和觉醒各归各的，换来换去都在。" % maxi(Store.cnt(me) - 1, 0),
		"note": func(_n: int) -> String: return bind_note(me),
		"send": func(_n: int) -> Array: return ["bind", [me, Store.bound_id_raw()]],
		"ok": func(_r: Dictionary) -> Dictionary: return {"title": "带上了！", "items": [Item.skill(me)], "line": "以后按变身，就是它"},
		"alive": func() -> bool: return Store.cnt(me) > 0 and not Store.is_bound(me),
	})


## 换之前要提醒的：旧的拿不回来、新的现在用不了
static func bind_note(me: String) -> String:
	var old := Store.bound_id_raw()
	var out := PackedStringArray()
	var warn := Store.replace_warning(old, me)
	if warn != "" and Store.cnt(old) < 1:
		warn = "%s一份多的都没有，换下来想再带，得重新去弄" % Inh.name_of(old)
	if warn != "":
		out.append(warn)
	if shut_lv(me) > 0:
		out.append("现在带上也用不了，%d 级才变得了身" % shut_lv(me))
	return "；".join(out)


# ==================================================================== 手指
func _in_strip(p: Vector2) -> bool:
	return _strip != null and _strip.visible and Rect2(_strip.position, _strip.size).has_point(p)


func hit(p: Vector2) -> Array:
	var h := super(p)
	return h if not str(h[0]).begins_with("av:") or _in_strip(p) else ["", Vector2.ZERO]


func hold(p: Vector2, what: String) -> void:
	_grab = ""
	_gx = 0.0
	if id == "":
		return
	if _in_strip(p):
		_grab = "strip"
		_sv = 0.0
	elif what == "feed":
		_grab = "feed"
		sheet.call("slide", p)
	elif p.x < edge(p.y) and not Rect2(_rail.position, _rail.size).has_point(p):
		_grab = "card"


func pull(p: Vector2, d: Vector2) -> bool:
	match _grab:
		"strip":
			_sx -= d.x * (0.35 if _sx < 0.0 or _sx > _max_sx() else 1.0)
			_lay_strip()
		"feed":
			sheet.call("slide", (page.get("_at") as Vector2) + d - (page.call("band") as Rect2).position)
		"card":
			# 拽着卡往旁边一甩就换一枚
			_gx += d.x
			_card.slip.x = _gx * 0.6
			_card.turn = _gx * 0.0007
		_:
			return super(p, d)
	return true


func let_go(v: Vector2) -> void:
	super(v)
	match _grab:
		"strip":
			_sv = -v.x
		"card":
			var i := _ids.find(id) + (1 if _gx < 0.0 else -1)
			if absf(_gx + v.x * 0.12) > 110.0 and i >= 0 and i < _ids.size():
				pick(str(_ids[i]))
			else:
				var t := M.tw(_card).set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
				t.tween_property(_card, "slip", Vector2.ZERO, 0.28)
				t.tween_property(_card, "turn", 0.0, 0.32)
	_grab = ""


func wheel(d: float) -> void:
	if _strip != null:
		_sv += d * 900.0


func tick(dt: float) -> bool:
	var on := super(dt)
	if _strip == null or _grab == "strip":
		return on
	var to := clampf(_sx, 0.0, _max_sx())
	if absf(_sv) < 4.0 and to == _sx:
		return on
	_sx += _sv * dt
	_sv *= exp(-dt * 5.5)
	to = clampf(_sx, 0.0, _max_sx())
	if to != _sx:
		_sv = 0.0
		_sx = to if absf(_sx - to) < 0.6 else lerpf(_sx, to, 1.0 - exp(-dt * 16.0))
	_lay_strip()
	return true


# ==================================================================== 画
## 一枚都没有：一张空着的吊卡，旁边一句话
func _empty() -> void:
	var h := size.y * 0.66
	var w := h * ASPECT
	var x := size.x * 0.5 - (w + 60.0 + 380.0) * 0.5
	var c := add(func(pen: HK.Pen, sz: Vector2, q: Cell) -> void:
		q.draw_set_transform(sz * 0.5, TILT)
		var r := Rect2(sz * -0.5, sz)
		var col := Color("26305c")
		pen.poly(Transform2D(0.0, Vector2(12.0, 14.0)) * Cap.rr(r, sz.x * 0.17), Color(K.BLACK, 0.3))
		pen.poly(Cap.rr(r, sz.x * 0.17), col)
		pen.poly(Cap.rr(Rect2(-sz.x * 0.13, r.position.y + sz.y * 0.04, sz.x * 0.26, sz.y * 0.035), 999.0), K.STAGE)
		pen.poly(Cap.rr(Rect2(r.position + PLATE.position * sz, PLATE.size * sz), 16.0), Color("37437a"))
		pen.circle(Vector2(0.0, -sz.y * 0.04), sz.x * 0.33, Color("37437a"))
		K.icon(pen, "bolt", Vector2(0.0, -sz.y * 0.04), sz.x * 0.4, col, Color("37437a"))
		if Unl.has("inherit"):
			q.hits.append(["draw", Rect2(Vector2.ZERO, sz)]), Rect2(x, (size.y - h) * 0.5, w, h))
	c.pivot_offset = Vector2(w * 0.5, h * HOLE)
	add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.flat(pen, "一枚传承都还没有", 0.0, sz.y * 0.5 - 26.0, 44, Color.WHITE)
		K.flat(pen, "先去抽一张，再回来养它", 0.0, sz.y * 0.5 + 34.0, 25, K.TXT_SUB), Rect2(x + w + 60.0, size.y * 0.5 - 90.0, 400.0, 180.0))


## 一整片主色，角上压一点网点。两头是圆的，换一枚推过来的时候看得见
func _paint_slab(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var col := MArt.tint(str(c.e))
	var r := Rect2(-30.0, 0.0, sz.x + 30.0, sz.y)
	K.soft(pen, r, col, K.SHEET)
	var hd := sz.y * 0.8
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), r, Color(1, 1, 1, 0.12))


func _paint_veil(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var a := Color(K.BLACK, 1.0 if c.i == 0 else 0.0)
	pen.quad(Vector2.ZERO, Vector2(0.0, sz.y), sz, Vector2(sz.x, 0.0), a, Color(K.BLACK, 1.0 - a.a))


func _paint_card(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var cid := str(c.e)
	var r := Rect2(sz * -0.5, sz)
	var rad := sz.x * 0.17
	c.draw_set_transform(sz * 0.5, TILT)
	pen.poly(Transform2D(0.0, Vector2(13.0, 15.0)) * Cap.rr(r, rad), Color(K.BLACK, 0.34))
	if Store.perfect(cid):
		pen.poly(Cap.rr(r.grow(9.0), rad + 9.0), K.GO)
	var t := MArt.card_held(cid)
	if t != null:
		pen.draw_texture_rect(t, r)
	else:
		pen.poly(Cap.rr(r, rad), MArt.tint(cid).lerp(Color.WHITE, 0.35))
		pen.icon(MArt.skill(cid), Vector2(0.0, sz.y * 0.1), sz.x * 0.72)
	pen.flush(c)
	var p := Rect2(r.position + PLATE.position * sz, PLATE.size * sz)
	var k := p.size.y / 65.0         # 4:3 的屏上卡大一圈，字跟着大
	if t == null:
		pen.poly(Cap.rr(p, 16.0), K.HEAD)
	var tier := clampi(Inh.tier_of(cid), 0, 5)
	var b := Rect2(p.position + Vector2(11.0, 11.0), Vector2(p.size.y - 22.0, p.size.y - 22.0))
	pen.poly(Cap.rr(b, 10.0), TIER_COL[tier])
	K.flat(pen, Inh.tier_name(tier).left(1), b.get_center().x, b.get_center().y, roundi(27.0 * k), Color.WHITE if tier < 3 else (K.INK if tier < 5 else K.GO), 1)
	K.fit(pen, Inh.name_of(cid), (b.end.x + p.end.x) * 0.5 - 2.0, p.get_center().y, roundi(34.0 * k), p.end.x - b.end.x - 22.0, K.INK, 1)
	var n := Store.cnt(cid)
	if n > 0:
		K.tag(pen, Vector2(0.0, p.position.y - 10.0), "多 %d 份" % n, roundi(21.0 * k))


func _paint_badge(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	c.draw_set_transform(sz * 0.5, -0.16)
	var r := Rect2(sz * -0.5, sz)
	K.plate(pen, Cap.rr(r, K.SOFT), K.GO, K.HOT, Vector2(4.0, 5.0))
	K.flat(pen, "本命", 0.0, 0.0, 29, K.INK, 1)


func _paint_av(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var cid := str(c.e)
	Item.tile(pen, Rect2(Vector2.ZERO, sz), Item.skill(cid), 1 if cid == id else 0)
	pen.flush(c)
	if Store.is_bound(cid):
		K.soft4(pen, Rect2(0.0, 0.0, 50.0, 28.0), K.GO, 10.0, 0.0, 10.0, 0.0)
		K.flat(pen, "本命", 25.0, 14.0, 20, K.INK, 1)
	if Store.is_bound(cid) and Store.can_awaken(cid):      # 碎片是通用的，一够就人人都够，红点只提醒本命那枚
		pen.circle(Vector2(sz.x - 2.0, 2.0), 10.0, K.BLACK)
		pen.circle(Vector2(sz.x - 2.0, 2.0), 7.5, Cap.BADGE)
	c.hits.append(["av:%d" % c.i, Rect2(Vector2.ZERO, sz).grow(6.0)])
