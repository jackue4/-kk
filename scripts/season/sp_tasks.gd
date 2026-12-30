extends "res://scripts/season/sp_kit.gd".Section
## SEASON-01 都市任务：上面一条深色页头（还有多久换新 + 今日 / 本周 / 本季），下面一行挨一行平铺到底。
## 本季多一条章节切换和一行剧情。一行是一张票：左边写任务，右边是票根，能领的是黄的，没做完的是深蓝，领过的是浅蓝；领了就撕走。
## 进场是候车牌：一道黄杠从上往下拉，蓝牌子跟着落下来，票根上压一溜橙，再一块块翻开露出字，票根从右边顶进来。
## 换今日 / 本周 / 本季是小一号的同一下：蓝牌子盖上旧的那行，翻开就是新的。故意不写 class_name。

const K := preload("res://scripts/season/sp_kit.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Art := K.Art
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const TOP := 64.0
const ROWS := 5                   # 一屏几行，不够的用空行补满
const PAY := 248.0                # 右边放按钮那截多宽
const EDGE := 40.0                # 按钮、页签离页边多远，和上下两条对齐
const TXT_GONE := K.PALE_T        # 领过的、没轮到的
const FLAP := [K.VK.ACCENT, Color("1f49bd")]
const OVER := 28.0                # 票根往右多画一截，顶过头时右边不露缝
const SUB_W := 138.0
## 在大厅里就能做的，点「前往」直接过去；其余的写进度
const GO := {"sell": "sell", "tune": "gear", "buy": "shop"}      # 卖和打理都在备战的装备屏

## 底纹：任务的图标 → 印哪个图案；每季剧情条上印什么
const MARKS := {
	"skull": "mask", "crown": "mask", "trophy": "mask", "flame": "ball", "bolt": "ball", "up": "feather", "fist": "fist", "sword": "sword",
	"search": "radar", "chest": "crate", "bag": "crate", "exit": "train", "route": "train", "pin": "day", "clock": "day",
	"coin": "coins", "cart": "coins", "hammer": "tool",
}
const SCENE := {"winter": "train", "seaside": "feather", "crossing": "star", "festival": "mask"}

static var last_sub := 0

var s := {}
var _sub := 0
var _seg := 0.0
var _seg_tw: Tween
var _flaps: Array = []           # 正盖着的牌子，翻完就没了
var _ch := 0
var _head: Cell
var _mark: Cell                  # 小页签里选中的那块
var _tabs: Cell
var _story: Cell
var _chs: Cell
var _rest: Cell                  # 底下空着的几行
var _rows: Array[Cell] = []
var _pays: Array[Cell] = []      # 每行右边的票根
var _lit := ""                   # 正按着的那一行
var _tick := 0.0
var _line := ""
var _kept: Array = []            # 改窗口大小重建时带过来的：[哪一段, 哪一章]


func build(st: Dictionary) -> void:
	s = st
	var base := ColorRect.new()
	base.color = K.PALE_L
	base.size = size
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	_ch = int(s["ch"]) - 1
	var r := S.ready_subs(s)
	_sub = last_sub
	if not _kept.is_empty():
		_sub = int(_kept[0])
		_ch = mini(int(_kept[1]), _ch)
	elif r[_sub] == 0:
		for i in 3:
			if r[i] > 0:
				_sub = i
				break
	_head = add(_paint_head, Rect2(0.0, 0.0, size.x, TOP))
	var r0 := _sub_rect()
	_mark = add(_paint_mark, Rect2(0.0, r0.position.y - 3.0, SUB_W, r0.size.y + 6.0))
	_mark.pivot_offset = _mark.size * 0.5
	_tabs = add(_paint_tabs, Rect2(0.0, 0.0, size.x, TOP))
	_seg_to(float(_sub), true)
	_line = _until()
	_fill()


## 改窗口大小时，正看着的那一段、那一章带过去（take 在 build 前面调）
func keep() -> Array:
	return [_sub, _ch]


func take(v: Array) -> void:
	_kept = v


func _sub_rect() -> Rect2:
	return Rect2(size.x - EDGE - float(page.call("inset")) - SUB_W * 3.0, 9.0, SUB_W * 3.0, TOP - 18.0)


func _seg_to(v: float, still := false) -> void:
	var k := 0.0 if still else minf(absf(v - _seg) * 1.6, 0.4)
	_seg = v
	_mark.position.x = _sub_rect().position.x + SUB_W * v
	_mark.zoom = Vector2(1.0 + k, 1.0 - k * 0.3)
	_tabs.queue_redraw()


func enter(_dir: int, wait := 0.0) -> void:
	# 露多少由外头的框管：它跟着黄杠往下长
	var port := get_parent() as Control
	var h := port.size.y
	var bar := M.veil(port, Rect2(position.x, -12.0, size.x, 12.0), K.GO)
	port.size.y = 0.0
	var drop := M.tw(port)
	drop.tween_method(func(y: float) -> void:
		port.size.y = minf(y, h)
		bar.position.y = y - 12.0, 0.0, h + 14.0, 0.2).set_delay(wait + 0.02).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	drop.tween_callback(bar.queue_free)
	for c: Cell in [_head, _mark, _tabs]:
		M.from(c, Vector2(0.0, -TOP), 0.16, wait)
	var all := _pieces()
	var gap := minf(0.045, 0.2 / float(maxi(all.size() - 1, 1)))
	for i in all.size():
		var q: Array = all[i]
		var v := M.veil(self, q[0], _flap_col(q, i))
		_flaps.append(v)
		v.pivot_offset.y = v.size.y
		var at := wait + 0.11 + gap * float(i)
		_open(v, q, at, 0.12)
		var w := _stub_flap(q)
		if w != null:
			w.pivot_offset.y = w.size.y
			_shut_flap(w, at + 0.05, 0.12)


## 票根上另压一块橙的，比整行的晚一步翻：一溜橙跟着蓝牌子往下走。只有一块的（章节、剧情）没有票根
func _stub_flap(q: Array) -> ColorRect:
	if (q[1] as Array).size() < 2:
		return null
	var c: Cell = q[1][1]
	var w := M.veil(self, Rect2(c.position, c.size), K.HOT)
	_flaps.append(w)
	return w


func _shut_flap(w: ColorRect, at: float, secs: float) -> void:
	var tw := M.tw(w)
	tw.tween_property(w, "scale:y", 0.0, secs).set_delay(at).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(w.queue_free)


## 这一页从上到下有哪几块：[占的框, 要画的那几格]
func _pieces() -> Array:
	var out: Array = []
	for c: Cell in [_chs, _story]:
		if is_instance_valid(c):
			out.append([Rect2(c.position, c.size), [c]])
	for i in _rows.size():
		out.append([Rect2(_rows[i].position, Vector2(size.x, _rows[i].size.y)), [_rows[i], _pays[i]]])
	if is_instance_valid(_rest):
		out.append([Rect2(_rest.position, _rest.size), [_rest]])
	return out


## 能领的那行牌子是黄的，字还没露出来就知道钱在哪儿
func _flap_col(q: Array, i: int) -> Color:
	var e: Variant = (q[1][0] as Cell).e
	return K.GO if e is Dictionary and int((e as Dictionary).get("st", -1)) == S.READY else FLAP[i % 2]


## 一块牌子往下翻走：字从上往下露。票根跟着顶进来
func _open(v: ColorRect, q: Array, at: float, secs: float) -> void:
	var tw := M.tw(v)
	tw.tween_callback(func() -> void:
		for c: Variant in q[1]:
			if is_instance_valid(c):
				page.call("paint_now", c)).set_delay(maxf(at - 0.02, 0.0))
	tw.tween_property(v, "scale:y", 0.0, secs).set_delay(0.02).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(v.queue_free)
	if (q[1] as Array).size() > 1:
		var stub: Cell = q[1][1]
		M.from(stub, Vector2(stub.size.x, 0.0), 0.2, at + 0.05 + secs * 0.45, true)


## 这一段的条目
func _list() -> Array[Dictionary]:
	match _sub:
		0:
			return S.today(s)
		1:
			return S.weekly(s)
	return S.chapter(s, _ch)


## 第 i 行从哪儿起。取整，方屏上行和行之间才不露缝
func _edge(i: int) -> float:
	return TOP + roundf((size.y - TOP) * float(i) / float(ROWS))


## 把这一页的几块从名单上摘下来，交给调用的人收
func _drop_list() -> Array[Cell]:
	var out: Array[Cell] = []
	for c: Variant in _rows + _pays + ([_story, _chs, _rest] as Array):
		if is_instance_valid(c):
			cells.erase(c)
			out.append(c)
	_rows.clear()
	_pays.clear()
	_story = null
	_chs = null
	_rest = null
	return out


func _fill() -> void:
	for c in _drop_list():
		c.queue_free()
	# 能领的排前面，领过的沉底。只在打开和换页签时排，开着的时候不动，免得手指底下换了行
	var list: Array[Dictionary] = []
	for st: int in [S.READY, S.OPEN, S.DONE]:
		for e: Dictionary in _list():
			if int(e["st"]) == st:
				list.append(e)
	var n := 0
	if _sub == 2:
		_chs = add(_paint_chapters, Rect2(0.0, TOP, size.x, 62.0))
		_story = add(_paint_story, Rect2(0.0, TOP + 62.0, size.x, _edge(2) - TOP - 62.0))
		n = 2
	for e: Dictionary in list:
		var pay := PAY + float(page.call("inset"))
		var h := _edge(n + 1) - _edge(n)
		var c := add(_paint_row, Rect2(0.0, _edge(n), size.x - pay, h))
		var q := add(_paint_pay, Rect2(size.x - pay, _edge(n), pay, h))
		for o: Cell in [c, q]:
			o.e = e
			o.at = str(e["at"])
			o.i = n
		_rows.append(c)
		_pays.append(q)
		n += 1
	if n < ROWS:
		_rest = add(_paint_rest, Rect2(0.0, _edge(n), size.x, size.y - _edge(n)))


func _switch(sub: int, ch: int) -> void:
	var dir := 1 if sub > _sub or (sub == _sub and ch > _ch) else -1
	_sub = sub
	last_sub = sub
	_ch = ch
	_line = _until()
	for v: Variant in _flaps:
		if is_instance_valid(v):
			(v as ColorRect).queue_free()
	_flaps.clear()
	page.set("_tab_t", 0.0)      # 翻牌子这会儿别去读图
	var was := _drop_list()
	_fill()
	_head.queue_redraw()
	if _seg_tw != null:
		_seg_tw.kill()
	_seg_tw = M.tw(_mark)
	_seg_tw.tween_method(_seg_to, _seg, float(sub), 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_seg_tw.tween_callback(_seg_to.bind(float(sub), true))
	# 牌子先盖上旧的那行，盖严了底下才换成新的，再翻开。往右换从上往下来，往左换从下往上来
	var all := _pieces()
	var gap := minf(0.024, 0.15 / float(maxi(all.size() - 1, 1)))
	for i in all.size():
		var q: Array = all[i]
		var at := gap * float(i if dir > 0 else all.size() - 1 - i)
		var v := M.veil(self, q[0], _flap_col(q, i))
		_flaps.append(v)
		v.pivot_offset.y = 0.0 if dir > 0 else v.size.y
		v.scale.y = 0.0
		for c: Cell in q[1]:
			c.visible = false
		var tw := M.tw(v)
		tw.tween_property(v, "scale:y", 1.0, 0.07).set_delay(at).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			v.pivot_offset.y = v.size.y - v.pivot_offset.y
			# 盖严了：底下旧的先藏，不然新票根滑进来时旧的还在旁边
			var under := (q[0] as Rect2).grow(-2.0)
			for o: Variant in was:
				if is_instance_valid(o) and under.intersects(Rect2((o as Cell).position, (o as Cell).size)):
					(o as Cell).visible = false
			for c: Variant in q[1]:
				if is_instance_valid(c):
					(c as Cell).visible = true)
		tw.tween_property(v, "scale:y", 0.0, 0.11).set_delay(0.02).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(v.queue_free)
		var w := _stub_flap(q)
		if w != null:
			w.pivot_offset.y = v.pivot_offset.y
			w.scale.y = 0.0
			var wt := M.tw(w)
			wt.tween_property(w, "scale:y", 1.0, 0.07).set_delay(at).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
			wt.tween_callback(func() -> void: w.pivot_offset.y = w.size.y - w.pivot_offset.y)
			wt.tween_property(w, "scale:y", 0.0, 0.11).set_delay(0.06).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			wt.tween_callback(w.queue_free)
			M.from(q[1][1], Vector2((q[1][1] as Cell).size.x, 0.0), 0.18, at + 0.17, true)
	M.after(self, 0.24, func() -> void:
		for c: Variant in was:
			if is_instance_valid(c):
				(c as Cell).queue_free())


func _process(dt: float) -> void:
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		var u := _until()
		if u != _line:
			_line = u
			_head.queue_redraw()


func _until() -> String:
	if S.D.now_ms() <= 0:
		return ""
	var end := S.D.day_end(s) if _sub == 0 else (S.D.week_end(s) if _sub == 1 else S.season_end(s))
	return "%s后换新" % Txt.Q.left(maxi(end - S.D.now_ms(), 0))


func sync(_old: Dictionary) -> void:
	s = S.state()
	_ch = mini(_ch, int(s["ch"]) - 1)
	var now := {}
	for e: Dictionary in _list():
		now[str(e["at"])] = e
	if now.size() != _rows.size() or _rows.any(func(c: Cell) -> bool: return not now.has(c.at)):
		_fill()
		_head.queue_redraw()
		return
	var n := 0
	for i in _rows.size():
		var e: Dictionary = now[_rows[i].at]
		if int(_rows[i].e["st"]) == S.READY and int(e["st"]) == S.DONE:
			_tear(_pays[i], 0.07 * float(n))
			M.flash(_rows[i], Rect2(Vector2.ZERO, _rows[i].size), K.GO, 0.36, 0.07 * float(n))
			n += 1
		if _rows[i].e != e:
			_rows[i].e = e
			_pays[i].e = e
			_rows[i].queue_redraw()
			_pays[i].queue_redraw()
	for c: Variant in [_tabs, _chs]:
		if is_instance_valid(c):
			(c as Cell).queue_redraw()


func busy(key: String) -> void:
	for c: Cell in _pays:
		if key == "all" or c.at == key:
			c.queue_redraw()


## 领了：票根从撕口上头裂开，转着往右飞走，底下露出「领过了」
func _tear(q: Cell, wait: float) -> void:
	var g := Cell.new()
	g.paint = _paint_pay
	g.e = q.e
	g.i = q.i
	g.position = q.home
	g.size = q.size
	g.pivot_offset = Vector2(0.0, q.size.y)
	add_child(g)
	var tw := M.tw(g)
	tw.tween_property(g, "turn", 0.12, 0.12).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(g, "turn", 0.5, 0.26).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(g, "slip", Vector2(q.size.x + 120.0, -60.0), 0.26).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(g.queue_free)


## 只有按下去才变样子，别的行不用跟着重画
func hover() -> void:
	var on := ""
	for c: Cell in _pays:
		for h: Array in c.hits:
			if int(page.call("hot", str(h[0]))) == 2:
				on = c.at
	for c: Cell in _pays:
		if c.at == on or c.at == _lit:
			c.queue_redraw()
	_lit = on


func tap(id: String, at: Vector2) -> bool:
	if id.begins_with("sub"):
		var i := int(id.trim_prefix("sub"))
		if i != _sub:
			Sfx.play("ui_tab", -10.0)
			_switch(i, _ch)
	elif id.begins_with("ch"):
		var i := int(id.trim_prefix("ch"))
		if i >= int(s["ch"]):
			Sfx.play("ui_deny", -11.0)
			page.call("say", "第 %d 周开这一章" % (i + 1))
		elif i != _ch:
			Sfx.play("ui_tab", -10.0)
			_switch(2, i)
	elif not S.find_task(s, id).is_empty():
		page.call("ask", {"op": "task", "at": id}, id, at)
	else:
		return false
	return true


# ====================================================================
# 画
# ====================================================================

func _paint_head(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var y := sz.y * 0.5
	K.box(pen, Rect2(Vector2.ZERO, sz), K.PANEL)
	K.icon(pen, "clock", Vector2(40.0, y), 26.0, K.GO, K.PANEL)
	K.flat(pen, _line, 66.0, y, 22, Color.WHITE)
	var r := _sub_rect()
	pen.poly(Cap.rr(r, 999.0), K.WIRE)
	pen.poly(Cap.rr(r.grow(-2.0), 999.0), K.BLACK)


## 第二层的页签用白的，黄的留给上面那排
func _paint_mark(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz), 999.0), K.HEAD)


func _paint_tabs(pen: HK.Pen, _sz: Vector2, c: Cell) -> void:
	var r := _sub_rect()
	var ready := S.ready_subs(s)
	for i in 3:
		var q := Rect2(r.position.x + SUB_W * float(i), r.position.y, SUB_W, r.size.y)
		var on := clampf(1.0 - absf(_seg - float(i)) * 1.6, 0.0, 1.0)
		var tw := K.flat(pen, Txt.SUB[i], q.get_center().x, q.get_center().y, 22, K.TXT_SUB.lerp(K.INK, on), 1)
		if ready[i] > 0 and i != _sub:
			pen.circle(q.get_center() + Vector2(tw * 0.5 + 12.0, -9.0), 6.0, Cap.BADGE)
		c.hits.append(["sub%d" % i, q.grow_individual(0.0, 9.0, 0.0, 9.0)])


## 哪一章：四段平铺，选中的是最亮那层
func _paint_chapters(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var n := int(S.D.Rules.RULES["EVENT"]["chapters"])
	var per := int(S.D.Rules.RULES["EVENT"]["perWeek"])
	var w := sz.x / float(n)
	for i in n:
		var q := Rect2(w * float(i), 0.0, w, sz.y)
		var on := i == _ch
		var open := i < int(s["ch"])
		K.box(pen, q, K.HEAD if on else K.ROW_B)
		if on:
			K.box(pen, Rect2(q.position, Vector2(w, 6.0)), K.HOT)
		if i > 0:
			K.box(pen, Rect2(q.position, Vector2(1.5, sz.y)), K.RULE)
		var part: Array = (s["es"] as Array).slice(i * per, (i + 1) * per)
		var col := K.INK if on or open else TXT_GONE
		if open:
			var tw := K.flat(pen, "第 %d 章" % (i + 1), q.get_center().x - 24.0, q.get_center().y, 22, col, 1)
			# 三条做了几条
			for j in per:
				pen.circle(Vector2(q.get_center().x - 24.0 + tw * 0.5 + 18.0 + 16.0 * float(j), q.get_center().y), 5.0, VK.ACCENT_D if int(part[j]) != S.OPEN else Color(K.INK_SUB, 0.55))
			if part.has(S.READY):
				pen.circle(Vector2(q.end.x - 18.0, 18.0), 6.0, Cap.BADGE)
		else:
			var tw := K.flat(pen, "第 %d 周开" % (i + 1), q.get_center().x + 13.0, q.get_center().y, 20, col, 1)
			K.icon(pen, "lock", Vector2(q.get_center().x - tw * 0.5 - 6.0, q.get_center().y), 20.0, col, K.ROW_B)
		c.hits.append(["ch%d" % i, q])


## 这一章的一句话
func _paint_story(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var ch: Array = Txt.theme(S.theme_id(s))["chapters"][_ch]
	var y := sz.y * 0.5
	K.box(pen, Rect2(Vector2.ZERO, sz), K.HEAD)
	var d := sz.y * 1.5
	K.stamp(pen, str(SCENE.get(S.theme_id(s), "star")), Rect2(sz.x - PAY - d * 0.5, sz.y * 0.5 - d * 0.42, d, d), Rect2(Vector2.ZERO, sz), K.PRINT_L)
	pen.poly(Cap.rr(Rect2(34.0, y - 48.0, 8.0, 96.0), 4.0), K.HOT)
	K.flat(pen, str(ch[0]), 62.0, y - 28.0, 36, K.INK, 0, Cap.slant())
	K.fit(pen, "%s：「%s」" % [ch[1], ch[2]], 62.0, y + 26.0, 22, sz.x - 110.0, K.INK_SUB)
	K.box(pen, Rect2(0.0, sz.y - 1.5, sz.x, 1.5), K.RULE)


## 空着的行
func _paint_rest(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), K.PALE_L)
	# 地方够就让鸽子趴在大票上睡；不够就印一枚列车章
	var t := Art.main("nap")
	var h := minf(sz.y - 14.0, 190.0)
	var w := 0.0 if t == null else h * float(t.get_width()) / float(t.get_height())
	if t != null and h >= 86.0:
		pen.draw_texture_rect(t, Rect2(sz.x - PAY - w + 30.0, sz.y - h - 7.0, w, h), false)
	else:
		var d := maxf(sz.y * 1.7, 230.0)
		K.stamp(pen, "train", Rect2(sz.x - PAY - d * 0.38, sz.y * 0.5 - d * 0.2, d * 0.56, d * 0.56), Rect2(Vector2.ZERO, sz), K.PRINT_L)
	K.flat(pen, "今天就这些，明天 04:00 上新" if _sub == 0 else "就这些了", 32.0, sz.y * 0.5, 22, K.PALE_T)


## 一行的左边：经验、名字、进度和目标
func _paint_row(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var e: Dictionary = c.e
	var st := int(e["st"])
	var ready := st == S.READY
	var gone := st == S.DONE
	var my := sz.y * 0.5
	var px := sz.x
	K.box(pen, Rect2(0.0, 0.0, px, sz.y), K.PALE_L if gone else K.HEAD)
	# 一行一个图案，左右错开着放，别连成一串
	var d := sz.y * 1.34
	K.stamp(pen, str(MARKS.get(str(e["icon"]), "star")), Rect2(px - (28.0 if c.i % 2 == 0 else 128.0) - d, my - d * 0.44, d, d), Rect2(0.0, 0.0, px, sz.y - 1.5), K.PRINT_L)
	K.box(pen, Rect2(0.0, sz.y - 1.5, sz.x, 1.5), K.RULE)
	var ink := TXT_GONE if gone else K.INK
	var sub := TXT_GONE if gone else K.INK_SUB
	K.loot(pen, c, [[Vector2(76.0, my - 6.0), 84.0, ["xp", "", int(e["xp"])], gone]])
	# 名字一行，进度和目标一行
	var x := 152.0
	var room := px - 28.0 - x
	var goal := str(e["goal"])
	var cnt := "%s/%s" % [VK.fmt_int(int(e["have"])), VK.fmt_int(int(e["need"]))]
	var k := float(e["have"]) / maxf(float(e["need"]), 1.0)
	var alt: Dictionary = e["alt"]
	if not alt.is_empty():
		goal += "，或" + str(alt["goal"])
		if st == S.OPEN:
			cnt += " 或 %s/%s" % [VK.fmt_int(int(alt["have"])), VK.fmt_int(int(alt["need"]))]
			k = maxf(k, float(alt["have"]) / maxf(float(alt["need"]), 1.0))
	K.fit(pen, str(e["title"]), x, my - 21.0, 28, room, ink)
	var w := maxf(K.width(cnt, 19) + 30.0, 92.0)
	# 做了多少就填多少蓝，做满了整颗黄
	var r := K.tag(pen, Vector2(x + w * 0.5, my + 22.0), cnt, 19, 1.0 if ready else (0.0 if gone else minf(k, 0.99)), Color("7b7f8a") if gone else K.BLACK, w)
	if str(e["title"]) != str(e["goal"]) or not alt.is_empty():
		K.fit(pen, goal, r.end.x + 16.0, my + 22.0, 20, px - 28.0 - r.end.x - 16.0, sub)
	if ready:
		c.hits.append([c.at, Rect2(Vector2.ZERO, sz)])


## 右边的票根：撕口一排点，上下两头各缺半个圆
func _paint_pay(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var e: Dictionary = c.e
	var st := int(e["st"])
	var ready := st == S.READY
	var gone := st == S.DONE
	var go := "" if ready or gone or not bool(page.call("lobby")) else str(GO.get(str(e["metric"]), ""))
	var r := Rect2(0.0, 0.0, sz.x + OVER, sz.y)
	var dark := not ready and not gone      # 还没做完的是深色票根：黄的等你撕，浅的撕过了
	pen.poly(K.rect(r), K.GO if ready else (K.PANEL if dark else K.PALE_L))
	if ready:
		K.stamp(pen, "half", Rect2(0.0, sz.y - sz.x, sz.x, sz.x), r, Color(K.AMB, 0.9))
		pen.flush(c)      # 笔是先图形后贴图，按钮要盖在网点上面
	else:
		K.box(pen, Rect2(0.0, sz.y - 1.5, r.size.x, 1.5), Color(1, 1, 1, 0.14) if dark else K.RULE)
	K.dots(pen, Vector2(0.0, 12.0), Vector2(0.0, sz.y - 12.0), Color(K.BLACK, 0.55) if ready else (K.PANEL if dark else Color(K.BLACK, 0.3)), 12.0, 2.2)
	for y: float in [0.0, sz.y]:
		pen.circle(Vector2(0.0, y), 8.0, K.PANEL)
	var m := Vector2(PAY - EDGE - 84.0, sz.y * 0.5)
	var b := Rect2(m - Vector2(84.0, 28.0), Vector2(168.0, 56.0))
	var sub := TXT_GONE if gone else K.INK_SUB
	if ready:
		var busy := str(page.call("waiting")) in [c.at, "all"]
		K.btn(pen, b, "领取中" if busy else "领取", 25, "cash", int(page.call("hot", c.at)) == 2)
		c.hits.append([c.at, Rect2(Vector2.ZERO, sz)])
	elif gone:
		K.flat(pen, "领过了", m.x + 14.0, m.y, 22, sub, 1)
		K.icon(pen, "check", Vector2(m.x - 38.0, m.y), 22.0, sub, sub)
	elif go != "":
		var id := "go:" + go
		K.btn(pen, b, "前往", 25, "main", int(page.call("hot", id)) == 2)
		c.hits.append([id, Rect2(Vector2.ZERO, sz)])
	else:
		K.flat(pen, "进行中", m.x, m.y, 21, K.TXT_SUB, 1)
