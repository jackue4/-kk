extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 强化：左边这件装备立在它品质色的面上等着挨锤，右边点装备丢进料斗，够了就锤。
## 左边写三样：几级到几级、经验条（蓝 = 已有，黄 = 这次会涨的，圆点 = 长词条的等级）、词条会变成多少。副词条涨哪条是随机的，只在圆点上写会涨。
## 锤的时候材料飞进大图，等级和经验条跟着跳，长出来的词条盖一下，一秒以内，中途点别的就直接摆到最后的样子。
## 演的是回执里的前后两份（trade.gd），这里不算结果。参数 {uid}。故意不写 class_name。

const Data := preload("res://scripts/loadout/lo_data.gd")
const Gear := preload("res://scripts/gear/gear.gd")

const FLY := 8                   # 最多演几件飞过去
const PILE := 16                 # 料斗里最多摆几张小图
const MINI := 72.0
const HOP := Rect2(28.0, 20.0, 0.0, 100.0)       # 料斗在右边那张纸上的位置，宽跟着格子走
const HOP_H := 132.0
const WARN_H := 54.0

var uid := ""
var it := {}
var _q := 0
var _top := 4                    # 这个品质最高几级
var _list: Array = []            # 能当材料的
var _by := {}                    # 编号 → 材料
var _feed: Array[String] = []    # 放进去的，按先后
var _pre := {}                   # 喂了会怎样
var _lv := 0                     # 画面上写着几级，演的时候一级级跳
var _rows: Array = []            # 画面上的副词条
var _fresh := {}                 # 刚长的：第几条 → 涨了多少
var _sent := false
var _show := false               # 正在演
var _tw: Array[Tween] = []
var _lw := 736.0
var _bar := Rect2()
var _slab: Cell
var _low: Cell
var _hero: Cell
var _who: Cell
var _plate: Cell
var _rail: Cell
var _marks: Cell
var _main: Cell
var _subs: Array[Cell] = []
var _gold: ColorRect
var _blue: ColorRect
var _paper: Cell
var _hop: Cell
var _g: Grid
var _pile: Control
var _mini := {}                  # 编号 → 料斗里那张小图
var _flying: Array = []
var _warn: Cell
var _done: Cell                  # 满级以后右边换成它


## 贴纸一样的大图：底下压一版错开的影
static func sticker(pen: HK.Pen, tex: Texture2D, c: Vector2, s: float, low: Color) -> void:
	pen.icon(tex, c + Vector2(s, s) * 0.035, s, low)
	pen.icon(tex, c, s)


## 写在品质色上的字用黑还是白
static func ink_on(q: int) -> Color:
	return Color.WHITE if q in [2, 3] else K.INK


func build(arg: Dictionary) -> void:
	uid = str(arg.get("uid", ""))
	_feed.assign(arg.get("feed", []))
	_load()
	if it.is_empty():
		_gone()
		return
	_q = Gear.q_of(it)
	_top = Gear.max_lv(it)
	_lv = Gear.lv(it)
	_rows = Data.sub_lines(it)
	_lw = roundf((size.x - inset) * 0.46) + inset
	var x := 40.0 + inset
	var w := _lw - x - 40.0
	var low := 330.0 + (size.y - 704.0) * 0.42
	var up := size.y - low
	_slab = add(_paint_slab, Rect2(0.0, 0.0, _lw + K.SHEET, up + K.SHEET))
	_low = add(_paint_low, Rect2(0.0, up, _lw + K.SHEET, low))
	var s := minf(up * 0.9, w * 0.47)
	_hero = add(_paint_hero, Rect2(x - 4.0, up * 0.5 - s * 0.5, s, s))
	_hero.pivot_offset = Vector2(s * 0.5, s * 0.86)
	var rx := _hero.position.x + s + 18.0
	_who = add(_paint_who, Rect2(rx, up * 0.5 - 128.0, _lw - rx - 30.0, 82.0))
	_plate = add(_paint_plate, Rect2(rx - 6.0, up * 0.5 - 30.0, _lw - rx - 26.0, 122.0))
	_plate.pivot_offset = _plate.size * 0.5
	var top := size.y - low
	_bar = Rect2(x, top + 54.0, w, 24.0)
	_rail = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: K.soft(pen, Rect2(Vector2.ZERO, sz), Color("2b3560"), 8.0), _bar)
	_gold = M.veil(self, Rect2(_bar.position, Vector2(0.0, _bar.size.y)), K.GO)
	_blue = M.veil(self, Rect2(_bar.position, Vector2(0.0, _bar.size.y)), VK.ACCENT)
	_marks = add(_paint_marks, Rect2(_bar.position - Vector2(24.0, 40.0), _bar.size + Vector2(48.0, 60.0)))
	var y := _bar.end.y + 32.0
	var rh := (size.y - 26.0 - y - 16.0) / 3.0
	_main = add(_paint_main, Rect2(x, y, w, rh))
	for i in 4:
		var c := add(_paint_sub, Rect2(x + (w + 8.0) * 0.5 * float(i % 2), y + (rh + 8.0) * float(1 + floori(i / 2.0)), (w - 8.0) * 0.5, rh))
		c.i = i
		c.pivot_offset = c.size * 0.5
		_subs.append(c)
	_build_right()
	_fill(false)
	_forecast({})
	_g.scroll_to(float(arg.get("y", 0.0)))
	if _lv >= _top:
		_finish_top(false)


func _build_right() -> void:
	_paper = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.soft4(pen, Rect2(Vector2.ZERO, sz), K.HEAD, K.SHEET, 0.0, 0.0, K.SHEET)
		if _done != null:
			return
		var s := sz.y * 0.74
		K.stamp(pen, "tool", Rect2(sz.x - s * 0.82, sz.y - s * 0.86, s, s), Rect2(Vector2.ZERO, sz), K.PRINT_L)
		if _list.is_empty():
			var c := Vector2(sz.x * 0.5, HOP_H + (sz.y - HOP_H) * 0.5)
			K.flat(pen, "没有能喂的", c.x, c.y - 20.0, 34, K.INK, 1, Cap.slant())
			K.flat(pen, "穿着的、上了锁的不算，去捡几件回来", c.x, c.y + 26.0, 21, K.INK_SUB, 1), Rect2(_lw, 0.0, size.x - _lw, size.y))
	var gw := size.x - 40.0 - inset - _lw - 28.0
	var n := maxi(roundi(gw / 136.0), 4)
	var cw := floorf((gw - 14.0 * float(n - 1)) / float(n))
	_g = new_grid(Rect2(_lw + 28.0 - Grid.PAD, HOP_H, gw + Grid.PAD * 2.0, size.y - HOP_H), n, Vector2(cw, cw), Vector2(14.0, 14.0), func(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
		Item.tile(pen, Rect2(Vector2.ZERO, sz), c.e, 2 if _feed.has(str(c.e["id"])) else 0))
	_hop = add(_paint_hop, Rect2(_lw + HOP.position.x, HOP.position.y, gw, HOP.size.y))
	_pile = Control.new()
	_pile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pile)
	_warn = add(_paint_warn, Rect2(_lw, size.y - WARN_H, size.x - _lw, WARN_H))
	_warn.visible = false


func keep() -> Dictionary:
	return {"uid": uid, "feed": _feed.duplicate(), "y": _g.scroll_y() if _g != null else 0.0}


func has_back() -> bool:
	return true


## 读一遍账号里的这件和能喂的。放进去的有不在了的就拿掉
func _load() -> void:
	it = Data.find(uid).duplicate(true)
	_list = Data.feed_list(uid) if not it.is_empty() else []
	_by = {}
	for f: Dictionary in _list:
		_by[Data.uid_of(f)] = f
	_feed.assign(_feed.filter(func(u: String) -> bool: return _by.has(u)))


func _gone() -> void:
	page.call("say", "这件已经不在了")
	page.call_deferred("on_back")


func _fill(stay: bool) -> void:
	_g.fill(_list.map(func(f: Dictionary) -> Dictionary: return Item.of(f)), stay)
	_paper.queue_redraw()


## 经验走到整条的哪儿：0～_top
func _pos(d: Dictionary) -> float:
	var l := Gear.lv(d)
	return float(_top) if l >= _top else float(l) + float(int(d.get("exp", 0))) / float(Gear.exp_need(_q, l))


func _px(v: float) -> float:
	return _bar.size.x * v / float(_top)


# ==================================================================== 挑材料
## 放进去的变了：重算会怎样，左边跟着变。from = 编号 → 从哪儿飞进料斗（这一屏的坐标）
func _forecast(from: Dictionary) -> void:
	var was := int(_pre.get("to", _lv))
	_pre = Data.feed_preview(it, _feed.map(func(u: String) -> Dictionary: return _by[u]))
	var to := int(_pre["to"])
	var w := _px(float(to) + (0.0 if to >= _top else float(_pre["frac"])))
	if from.is_empty():
		_gold.size.x = w
	else:
		_run(_gold).tween_property(_gold, "size:x", w, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	_blue.size.x = _px(_pos(it))
	if to != was and not from.is_empty():
		M.pop(_plate, Vector2(1.12, 1.12), 0.24)
	for c: Cell in [_plate, _marks, _main, _hop] + _subs:
		c.queue_redraw()
	_lay_pile(from)
	_lay_warn()


## 自己这一套动作里的，_settle 时一起停
func _run(n: Node) -> Tween:
	var t := M.tw(n)
	_tw = _tw.filter(func(o: Tween) -> bool: return o.is_valid())
	_tw.append(t)
	return t


## 料斗里的小图：最后放的压在最上面、最右边
func _lay_pile(from: Dictionary) -> void:
	var list := _feed.slice(maxi(_feed.size() - PILE, 0))
	for u: String in _mini.keys():
		if not list.has(u):
			(_mini[u] as Cell).queue_free()
			_mini.erase(u)
	var x0 := _hop.position.x + 164.0
	var room := _hop.position.x + _hop.size.x - 20.0 - x0 - MINI
	var step := minf(room / maxf(float(list.size() - 1), 1.0), MINI + 10.0)
	for i in list.size():
		var u := str(list[i])
		var to := Vector2(x0 + step * float(i), _hop.position.y + (_hop.size.y - MINI) * 0.5)
		var c: Cell = _mini.get(u)
		var at := c.position if c != null else (from.get(u, to) as Vector2)
		if c == null:
			c = Cell.new()
			c.size = Vector2(MINI, MINI)
			c.pivot_offset = c.size * 0.5
			var d := Item.of(_by[u])
			c.paint = func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
				K.soft(pen, Rect2(Vector2(3.0, 4.0), sz), Color(0, 0, 0, 0.35), 9.0)
				Item.tile(pen, Rect2(Vector2.ZERO, sz), d, 0, K.HEAD)
			_pile.add_child(c)
			_mini[u] = c
			M.pop(c, Vector2(1.5, 1.5), 0.24, 0.0, false)
		_pile.move_child(c, i)
		c.position = to
		c.turn = [-0.07, 0.05, -0.03, 0.08][u.hash() % 4]
		if at != to:
			M.from(c, at - to, 0.22)


func _lay_warn() -> void:
	var s := _caution()
	var on := s != "" and _lv < _top
	if on:
		_warn.e = s
		_warn.queue_redraw()
	if on == _warn.visible:
		return
	_warn.visible = on
	_g.size.y = size.y - HOP_H - (WARN_H if on else 0.0)
	_g.fill(_g.list, true)
	if on:
		M.from(_warn, Vector2(0.0, WARN_H), 0.18)


## 按下去之前该提醒的
func _caution() -> String:
	var out: Array[String] = []
	if int(_pre["over"]) > 0:
		out.append("多喂了，%s 经验白搭" % VK.fmt_int(int(_pre["over"])))
	var n := _feed.filter(func(u: String) -> bool: return Data.dear(_by[u])).size()
	if n > 0:
		out.append("里面有 %d 件稀有以上或强化过的" % n)
	return "　　".join(out)


func _toggle(i: int) -> void:
	if i >= _list.size() or _sent:
		return
	_settle()
	var u := Data.uid_of(_list[i])
	var from := {}
	if _feed.has(u):
		_feed.erase(u)
		from["-"] = Vector2.ZERO
		Sfx.play("ui_slot_out", -10.0)
	else:
		var no := Data.enhance_why(it)
		if no == "" and _feed.size() >= Data.FEED_MAX:
			no = "料斗满了，一次最多 %d 件" % Data.FEED_MAX
		elif no == "" and int(_pre["to"]) >= _top:
			no = "够到顶了，再放就浪费"
		if no != "":
			page.call("deny", no)
			return
		_feed.append(u)
		var r := _g.rect_of(i)
		from[u] = _g.position + r.get_center() - Vector2(MINI, MINI) * 0.5
		Sfx.play("ui_slot_in", -10.0)
	_fresh = {}
	_forecast(from)
	_g.touch(i)
	var c := _g.cell_at(i)
	if c != null:
		M.pop(c, Vector2(0.88, 0.88), 0.22)
	page.call("refresh_bars")


func _auto() -> void:
	_settle()
	var pick := Data.feed_auto(uid)
	if pick.is_empty():
		page.call("deny", "剩下的都挺贵，自己挑吧")
		return
	_feed.assign(pick.slice(0, Data.FEED_MAX))
	var from := {}
	for i in _list.size():
		var u := Data.uid_of(_list[i])
		if _feed.has(u):
			var r := _g.rect_of(i)
			from[u] = _g.position + r.get_center().clamp(Vector2.ZERO, _g.size) - Vector2(MINI, MINI) * 0.5
	Sfx.play("ui_slot_in", -8.0)
	_fresh = {}
	_forecast(from)
	_g.redraw()
	page.call("refresh_bars")


func _clear() -> void:
	_settle()
	_feed.clear()
	Sfx.play("ui_slot_out", -8.0)
	_forecast({"-": Vector2.ZERO})
	_g.redraw()
	page.call("refresh_bars")


# ==================================================================== 锤
func _go() -> void:
	if _sent or _feed.is_empty():
		return
	_settle()
	_sent = true
	if not bool(page.call("run", "enhance", [uid, _feed.duplicate()])):
		_sent = false
		return
	# 先蹲一下等着，成了才锤下来
	_run(_hero).tween_property(_hero, "zoom", Vector2(1.05, 0.93), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	page.call("refresh_bars")


func sync(r: Dictionary) -> void:
	if it.is_empty():
		return
	if _sent:
		# 回执没到之前账号可能先到，等回执一起演
		if str(r.get("op", "")) != "enhance":
			return
		_sent = false
		_show = true
		if bool(r["ok"]):
			_play(r)
			return
		_settle()
	var was := [it, _list]
	_load()
	if it.is_empty():
		_gone()
		return
	if was == [it, _list]:
		return
	_settle()
	_fill(true)
	_settled()


## 成了：材料飞进去，等级一级级跳，长出来的词条盖上来
func _play(r: Dictionary) -> void:
	var was := it
	for p: Array in r["changed"]:
		if Data.uid_of(p[0]) == uid:
			was = p[0]
	_feed.clear()
	_load()
	if it.is_empty():
		_gone()
		return
	_flying = _mini.values()
	_mini = {}
	_pre = Data.feed_preview(it, [])
	_warn.visible = false
	_g.size.y = size.y - HOP_H
	_fill(true)
	_hop.queue_redraw()
	Sfx.play("ui_enhance", -7.0)
	var goal := _hero.position + _hero.size * 0.5
	var n := 0
	for c: Cell in _flying:
		var t := _run(c)
		if n >= FLY:
			t.tween_property(c, "modulate:a", 0.0, 0.12)
			continue
		var wait := 0.035 * float(n)
		t.tween_property(c, "slip", goal - c.position - c.size * 0.5, 0.2).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.parallel().tween_property(c, "zoom", Vector2(0.55, 0.55), 0.2).set_delay(wait)
		t.tween_callback(func() -> void:
			c.visible = false
			_hero.zoom = Vector2(1.06, 0.96))
		n += 1
	var steps := Gear.lv(it) - Gear.lv(was)
	var secs := clampf(0.2 + 0.03 * float(steps), 0.2, 0.42)
	_run(_blue).tween_method(_walk, _pos(was), _pos(it), secs).set_delay(0.16).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_QUAD)
	_run(self).tween_callback(_land.bind(was, steps)).set_delay(0.16 + secs)


func _walk(v: float) -> void:
	_blue.size.x = _px(v)
	var l := mini(floori(v + 0.0001), _top)
	if l != _lv:
		_lv = l
		M.pop(_plate, Vector2(1.14, 1.14), 0.14)
		Sfx.play("ui_count", -12.0, 1.0 + 0.04 * float(l))
		for c: Cell in [_plate, _marks, _main]:
			c.queue_redraw()


## 最后那一锤，和长出来的词条
func _land(was: Dictionary, steps: int) -> void:
	_walk(_pos(it))
	_hero.zoom = Vector2(1.24, 1.24)
	_run(_hero).tween_property(_hero, "zoom", Vector2.ONE, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_hero.turn = -0.05
	_run(_hero).tween_property(_hero, "turn", 0.0, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	page.call("burst", page.call("at_of", _hero.position + _hero.size * 0.5))
	Sfx.play("levelup" if steps > 0 else "thud", -10.0)
	var wait := 0.0
	var now := Data.sub_lines(it)
	for i in now.size():
		var old: Dictionary = was["subs"][i] if i < (was["subs"] as Array).size() else {}
		var sb: Dictionary = it["subs"][i]
		var more: Array = (sb["r"] as Array).slice((old["r"] as Array).size() if not old.is_empty() else 0)
		if more.is_empty():
			continue
		var k := str(sb["k"])
		_fresh[i] = "新" if old.is_empty() else "+" + Gear.fmt_stat(k, Gear.sub_val(it, {"k": k, "r": more}), Gear.ilv(it))
		var c := _subs[i]
		var t := _run(c)
		t.tween_callback(func() -> void:
			while _rows.size() <= i:
				_rows.append([])
			_rows[i] = now[i]
			c.queue_redraw()
			c.slip = Vector2(90.0, 0.0)
			c.zoom = Vector2(1.3, 1.3)
			_flash(c)
			Sfx.play("ui_step_done", -12.0)).set_delay(wait)
		t.tween_property(c, "slip", Vector2.ZERO, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
		t.parallel().tween_property(c, "zoom", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		wait += 0.06
	_run(self).tween_callback(_settle).set_delay(0.28 + wait)


func _flash(c: Cell) -> void:
	M.flash(self, Rect2(c.position, c.size), Color(K.GO, 0.9), 0.24, 0.0, K.SOFT)


## 没演完的直接摆到最后
func _settle() -> void:
	if not _show:
		return
	_show = false
	for t in _tw:
		if t.is_valid():
			t.kill()
	_tw = []
	for c: Cell in _flying:
		c.queue_free()
	_flying = []
	for c: Cell in _subs + [_hero, _plate]:
		c.slip = Vector2.ZERO
		c.zoom = Vector2.ONE
		c.turn = 0.0
	_settled()


## 画面和账号对齐
func _settled() -> void:
	_lv = Gear.lv(it)
	_rows = Data.sub_lines(it)
	_forecast({})
	if _lv >= _top and _done == null:
		_finish_top(true)
	page.call("refresh_bars")


## 满级了：料斗和格子收走，右边只剩一块「满了」
func _finish_top(anim: bool) -> void:
	_g.visible = false
	_hop.visible = false
	_warn.visible = false
	var s := Vector2(460.0, 236.0)
	var w := size.x - _lw
	_done = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var r := Rect2(Vector2.ZERO, sz)
		K.plate(pen, Cap.rr(r, K.SHEET), K.BLACK, K.GO, Vector2(6.0, 8.0))
		pen.text(VK.big(Cap.slant(), "满了"), "满了", sz.x * 0.5, 96.0, 124, K.GO, 1)
		K.flat(pen, "再喂也长不动了", sz.x * 0.5, sz.y - 40.0, 24, Color.WHITE, 1), Rect2(Vector2(_lw + (w - s.x) * 0.5, (size.y - s.y) * 0.5), s))
	_done.pivot_offset = s * 0.5
	_paper.queue_redraw()
	if anim:
		M.pop(_done, Vector2(1.5, 1.5), 0.26)
		Sfx.play("ui_unlock", -8.0)


# ==================================================================== 进场
## 品质色从左边铺过来，装备从上面砸到面上，料斗落下来，材料一排排翻上来
func enter(_dir: int, wait := 0.0) -> void:
	if it.is_empty():
		return
	var i := 0
	M.from(_slab, Vector2(-_lw, 0.0), 0.22, wait)
	M.from(_low, Vector2(-_lw, 0.0), 0.24, wait + 0.05)
	M.from(_hero, Vector2(0.0, -_hero.position.y - _hero.size.y - 40.0), 0.16, wait + 0.14)
	_hero.turn = -0.16
	var t := M.tw(_hero)
	t.tween_property(_hero, "turn", 0.0, 0.16).set_delay(wait + 0.14)
	t.tween_property(_hero, "zoom", Vector2(1.1, 0.86), 0.06)
	t.tween_property(_hero, "zoom", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	M.from(_rail, Vector2(-_lw, 0.0), 0.24, wait + 0.07)
	i = 0
	for c: Cell in [_who, _plate]:
		M.from(c, Vector2(260.0, 0.0), 0.26, wait + 0.18 + 0.05 * float(i), true)
		M.show(c, 0.06, wait + 0.18 + 0.05 * float(i))
		i += 1
	M.show(_marks, 0.1, wait + 0.3)
	for b: ColorRect in [_blue, _gold]:
		var w := b.size.x
		b.size.x = 0.0
		M.tw(b).tween_property(b, "size:x", w, 0.24).set_delay(wait + 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	i = 0
	for c: Cell in [_main] + _subs:
		M.from(c, Vector2(-_lw, 0.0), 0.24, wait + 0.16 + 0.03 * float(i))
		i += 1
	M.from(_paper, Vector2(size.x - _lw, 0.0), 0.24, wait + 0.04)
	if _done != null:
		M.show(_done, 0.04, wait + 0.2)
		M.pop(_done, Vector2(1.5, 1.5), 0.26, wait + 0.2)
		return
	M.from(_hop, Vector2(0.0, -HOP_H - 10.0), 0.24, wait + 0.12, true)
	_g.cascade(wait + 0.1)


# ==================================================================== 按钮
## 离下一个长词条的等级还差多少
func note() -> String:
	if it.is_empty() or _pre.is_empty() or _lv >= _top or Data.enhance_why(it) != "":
		return ""
	var m := Gear.next_mark(it)
	while m < _top and int(_pre["to"]) >= m:
		m = mini(m + Gear.D.SUB_STEP, _top)
	var need := Gear.exp_to(it, m) - int(_pre["exp"])
	return "够到顶了" if need <= 0 else "离 +%d 还差 %s 经验" % [m, VK.fmt_int(need)]


func actions() -> Array:
	if it.is_empty():
		return []
	var no := Data.enhance_why(it)
	if Gear.lv(it) >= _top and not _show:
		return [["recal", "去校准", "main", 200]] if Data.recal_why(it) == "" else [["", "满级了", "off", 200]]
	if not Data.recal_offer(it).is_empty():
		return [["recal", "先去选词条", "go", 240]]
	if no != "" and not _show:
		return [["", no, "off", 300]]
	var out: Array = []
	var cost := int(_pre["cost"])
	var less := cost - int(page.call("balance", "lingshi"))
	if _sent:
		out.append(["", "锤着呢", "off", 300])
	elif _feed.is_empty():
		out.append(["", "强化", "off", 300])
	elif less > 0:
		out.append(["", "差 %s 信用点" % VK.fmt_int(less), "off", 300])
	else:
		out.append(["boost", "强化", "hot", 300, 0, cost])
	var idle := not _sent and not _list.is_empty()
	out.append(["auto" if idle else "", "一键放入", "line" if idle else "off", 190])
	if not _feed.is_empty():
		out.append(["" if _sent else "clear", "清空", "off" if _sent else "line", 140])
	return out


func tap(id: String, _p: Vector2) -> bool:
	if id.begins_with("g:"):
		_toggle(int(id.trim_prefix("g:")))
		return true
	match id:
		"boost":
			_go()
		"auto":
			_auto()
		"clear":
			_clear()
		"recal":
			page.call("go", "recal", {"uid": uid}, 1)
		_:
			return false
	return true


# ==================================================================== 画
func _paint_slab(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var col := VK.q_col(_q)
	var r := Rect2(Vector2.ZERO, sz)
	K.box(pen, r, col.lerp(Color.WHITE, 0.06), col.lerp(K.BLACK, 0.1))
	var hd := sz.y * 1.1
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd * 0.92, hd, hd), r, Color(1, 1, 1, 0.1))


func _paint_low(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft4(pen, Rect2(Vector2.ZERO, sz), K.PANEL, K.SHEET, K.SHEET, 0.0, 0.0)


func _paint_hero(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	sticker(pen, MArt.icon(Gear.icon_name(it)), sz * 0.5, sz.x, Color(0.02, 0.03, 0.1, 0.34))


func _paint_who(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var ink := ink_on(_q)
	K.fit(pen, str(it.get("name", "")), 0.0, 24.0, 38, sz.x, ink, 0, Cap.slant())
	K.fit(pen, "%s · %s · %d 级" % [Gear.slot_name(Gear.slot_of(it)), Gear.q_name(_q), Gear.ilv(it)], 0.0, 64.0, 21, sz.x, Color(ink, 0.85))


func _paint_plate(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var to := maxi(int(_pre.get("to", _lv)), _lv)
	var r := Rect2(12.0, 0.0, sz.x - 30.0, sz.y - 10.0)
	K.plate(pen, Cap.rr(r, 20.0), K.BLACK, K.GO if to > _lv else VK.q_col(_q).lerp(K.BLACK, 0.5), Vector2(6.0, 7.0))
	var y := r.get_center().y
	var a := "+%d" % _lv
	var f := VK.big(Cap.font(), a)
	if to == _lv:
		var w := VK.text_w(f, a, 84)
		var all := w + 14.0 + K.width("／%d" % _top, 34)
		pen.text(f, a, r.get_center().x - all * 0.5, y, 84, K.GO if _lv >= _top else Color.WHITE)
		K.flat(pen, "／%d" % _top, r.get_center().x - all * 0.5 + w + 14.0, y + 16.0, 34, K.TXT_SUB)
		return
	var b := "+%d" % to
	var wa := VK.text_w(f, a, 62)
	var wb := VK.text_w(f, b, 84)
	# 两头都是两位数的时候整排缩一点
	var k := minf((r.size.x - 48.0) / (wa + wb + 74.0), 1.0)
	var x := r.get_center().x - (wa + wb + 74.0) * 0.5 * k
	pen.text(f, a, x, y + 6.0 * k, roundi(62.0 * k), Color.WHITE)
	for i in 2:
		var c := Vector2(x + (wa + 26.0 + 19.0 * float(i)) * k, y + 4.0)
		pen.draw_polyline(PackedVector2Array([c + Vector2(-6.0, -13.0) * k, c + Vector2(6.0, 0.0) * k, c + Vector2(-6.0, 13.0) * k]), K.GO, 6.0 * k)
	pen.text(f, b, x + (wa + 74.0) * k, y, roundi(84.0 * k), K.GO)


## 每级一道细线，长词条的等级一颗圆点。灰的还没到，黄的这次能到，蓝的到过了
func _paint_marks(pen: HK.Pen, _sz: Vector2, _c: Cell) -> void:
	var o := Vector2(24.0, 40.0)
	var to := maxi(int(_pre.get("to", _lv)), _lv)
	var free := 4 - _rows.size()
	var told := false
	# 蓝条、黄条是直角的方块，左头盖成圆的
	for i: int in [0, 3]:
		K.bite(pen, o + Vector2(0.0, _bar.size.y if i == 3 else 0.0), i, 8.0, K.PANEL)
	for l in range(1, _top + 1):
		var x := o.x + _px(float(l))
		if l % Gear.D.SUB_STEP != 0:
			K.box(pen, Rect2(x - 1.0, o.y, 2.0, _bar.size.y), Color(K.PANEL, 0.7))
			continue
		var c := Vector2(x, o.y + _bar.size.y * 0.5)
		var hit := l > _lv and l <= to
		pen.circle(c, 21.0, K.PANEL)
		pen.circle(c, 17.0, K.GO if hit else (VK.ACCENT if l <= _lv else Color("3a4473")))
		K.flat(pen, str(l), c.x, c.y, 18, K.INK if hit else Color.WHITE, 1)
		if l > _lv and (hit or not told):
			told = told or not hit
			var s := "长词条"
			if hit:
				s = "长条新的" if free > 0 else "随机涨一条"
				free -= 1
			K.flat(pen, s, minf(c.x, o.x + _bar.size.x + 14.0 - K.width(s, 18) * 0.5), 6.0, 18, K.GO if hit else Color("a9b4d6"), 1)


func _paint_main(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), Color("26305c"))
	var y := sz.y * 0.5
	var to := maxi(int(_pre.get("to", _lv)), _lv)
	var d := it.duplicate()
	d["lv"] = _lv
	var a := Data.main_line(d)
	K.icon(pen, str(a[0]), Vector2(36.0, y), 32.0, K.ACC_L, Color("26305c"))
	K.flat(pen, str(a[1]), 66.0, y, 24)
	if to == _lv:
		K.flat(pen, str(a[2]), sz.x - 22.0, y, 32, Color.WHITE, 2)
		return
	d["lv"] = to
	var s := str(Data.main_line(d)[2])
	K.flat(pen, s, sz.x - 22.0, y, 32, K.GO, 2)
	var x := sz.x - 22.0 - K.width(s, 32) - 30.0
	pen.draw_polyline(PackedVector2Array([Vector2(x - 5.0, y - 9.0), Vector2(x + 4.0, y), Vector2(x - 5.0, y + 9.0)]), K.GO, 4.5)
	K.flat(pen, str(a[2]), x - 22.0, y, 25, Color("a9b4d6"), 2)


func _paint_sub(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var y := sz.y * 0.5
	var face := Color("1d2549")
	K.soft(pen, Rect2(Vector2.ZERO, sz), face)
	if c.i >= _rows.size() or (_rows[c.i] as Array).is_empty():
		# 空着的那几格按顺序在后面的长词条等级补上
		var m := (floori(_lv / float(Gear.D.SUB_STEP)) + 1 + c.i - _rows.size()) * Gear.D.SUB_STEP
		var on := m <= maxi(int(_pre.get("to", _lv)), _lv)
		if m <= _top:
			K.flat(pen, "+%d 长一条" % m, sz.x * 0.5, y, 20, K.GO if on else Color("7c88b4"), 1)
		return
	var row: Array = _rows[c.i]
	K.icon(pen, str(row[0]), Vector2(30.0, y), 26.0, K.ACC_L, face)
	var x := sz.x - 18.0
	var w := K.width(str(row[2]), 25)
	K.flat(pen, str(row[2]), x, y, 25, Color.WHITE, 2)
	K.fit(pen, str(row[1]), 52.0, y, 21, x - w - 62.0, Color("c3cce8"))
	if _fresh.has(c.i):
		var s := str(_fresh[c.i])
		var fw := K.width(s, 18) + 18.0
		var r := Rect2(sz.x - fw, -11.0, fw, 25.0)
		pen.poly(Cap.rr(r, 999.0), K.GO)
		pen.flush(c)
		K.flat(pen, s, r.get_center().x, r.get_center().y, 18, K.INK, 1)


## 料斗：纸上嵌的一格黑
func _paint_hop(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.BLACK, K.SOFT + 4.0)
	var y := sz.y * 0.5
	var s := str(_feed.size())
	K.flat(pen, "已放入", 28.0, y - 25.0, 20, K.TXT_SUB)
	var w := K.flat(pen, s, 28.0, y + 14.0, 42, Color.WHITE if not _feed.is_empty() else K.TXT_OFF)
	K.flat(pen, "／%d" % Data.FEED_MAX, 28.0 + w + 4.0, y + 19.0, 24, K.TXT_OFF)
	if _feed.is_empty() and not _show and Data.enhance_why(it) == "":
		K.flat(pen, "点下面的装备，丢进来当材料" if not _list.is_empty() else "料斗空空", 168.0, y, 24, K.TXT_SUB)


func _paint_warn(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	K.soft4(pen, Rect2(Vector2.ZERO, sz), K.BLACK, 0.0, 0.0, 0.0, K.SHEET)
	K.fit(pen, str(c.e), sz.x - 40.0 - inset, sz.y * 0.5 + 4.0, 22, sz.x - 80.0 - inset, K.WARN, 2)
