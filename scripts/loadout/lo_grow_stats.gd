extends "res://scripts/loadout/lo_grow_sheet.gd"
## UI-01 养成 · 属性：四块左右对齐的圆角块。熟练等级一个大数带一根条；三个里程碑连成一条线；伤害、变身、冷却三格；最底下喂份数。
## 没得喂的时候底下那块收成一条，高度让给上面三块，免得空着一大片。
## 显示的是 _v（等级 + 这一级的进度），账号变了就从现在显示的滚到新的，所以不管回执先到还是账号先到都接得上。故意不写 class_name。

const Unl := preload("res://scripts/unlocks.gd")
const NODE := ["变身多 2 秒", "冷却快一成", "卡面镶金边"]
const BAR_H := 40.0
const RAIL := Color("2f3a66")    # 还没走到的线和还没到的数
const NODE_W := 72.0
const STRIP := 92.0              # 没得喂时底下那条多高

var _v := 1.0
var _lv := 1                     # 现在写着几级
var _n := 1                      # 打算喂几份
var _lvl: Cell                   # 大数和条底下那块
var _num: Cell
var _tip: Cell
var _clip: Control
var _fill: Cell
var _ghost: Cell
var _road: Cell
var _tiles: Array[Cell] = []
var _feed: Cell
var _bar_w := 100.0
var _run: Tween
var _slide_r := Rect2()          # 滑条在哪儿（本屏坐标）


func lay(arg: Dictionary) -> void:
	_n = clampi(int(arg.get("feed", 1)), 1, maxi(Store.train_max(id()), 1))
	_lvl = part(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void: card(pen, sz, K.HEAD), Rect2())
	_num = part(_paint_num, Rect2())
	_bar_w = x1() - left() - 424.0
	_tip = part(_paint_tip, Rect2())
	_clip = Control.new()
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.clip_contents = true
	_clip.position = Vector2(0.0, 60.0)
	_clip.size = Vector2(_bar_w, BAR_H)
	_tip.add_child(_clip)
	for i in 4:
		# 填的那两条多出 7 像素的亮边，满了正好挪到外头
		var c: Cell = g.call("raw", _paint_bar, Rect2(0.0, 0.0, _bar_w + (7.0 if i == 2 else 0.0), BAR_H), _clip)
		c.i = i
		if i == 1:
			_ghost = c
		elif i == 2:
			_fill = c
	_road = part(_paint_road, Rect2())
	for i in 3:
		_tiles.append(part(_paint_tile, Rect2()))
		_tiles[i].i = i
	_feed = part(_paint_feed, Rect2())
	_place()
	_v = _now()
	_lv = int(_v)
	_pose_bar()


func _idle() -> bool:
	return Store.cnt(id()) < 1 or Store.lv(id()) >= Inh.MAX_LV


## 四块各占多高。返回每一块比原来往上挪了多少，换一枚时拿去接着动
func _place() -> Dictionary:
	var was := {}
	for c: Cell in [_lvl, _num, _tip, _road, _feed] + _tiles:
		was[c] = c.position.y
	var x := left()
	var w := x1() - x
	# 高出来的分给各行，别全堆在底下
	var more := H - 704.0
	var a := 172.0 + more * 0.2
	var b := 122.0 + more * 0.15
	var d := 122.0 + more * 0.25
	var low := H - EDGE * 2.0 - GAP * 3.0 - a - b - d
	if _idle():
		a += (low - STRIP) * 0.4
		b += (low - STRIP) * 0.24
		d += (low - STRIP) * 0.36
		low = STRIP
	_put(_lvl, Rect2(x, EDGE, w, a))
	_put(_num, Rect2(x + 30.0, EDGE, 340.0, a))
	_put(_tip, Rect2(x + 390.0, EDGE + a * 0.5 - 56.0, _bar_w, 108.0))
	var y := EDGE + a + GAP
	_put(_road, Rect2(x, y, w, b))
	y += b + GAP
	var tw := (w - GAP * 2.0) / 3.0
	for i in 3:
		_put(_tiles[i], Rect2(x + float(i) * (tw + GAP), y, tw, d))
	_put(_feed, Rect2(x, y + d + GAP, w, low))
	for c: Cell in was:
		was[c] = float(was[c]) - c.position.y
	return was


func _put(c: Cell, r: Rect2) -> void:
	c.position = r.position
	c.home = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	c.queue_redraw()


func keep() -> Dictionary:
	return {"feed": _n}


func enter(wait: float) -> void:
	M.from(_lvl, Vector2(size.x * 0.6, 0.0), 0.26, wait)
	M.pop(_num, Vector2(1.5, 1.5), 0.26, wait + 0.06)
	M.show(_num, 0.05, wait + 0.06)
	M.from(_tip, Vector2(size.x * 0.6, 0.0), 0.28, wait + 0.03)
	M.from(_road, Vector2(size.x * 0.6, 0.0), 0.28, wait + 0.06)
	for i in 3:
		M.from(_tiles[i], Vector2(size.x * 0.6, 0.0), 0.28, wait + 0.08 + 0.03 * float(i))
	M.from(_feed, Vector2(size.x * 0.6, 0.0), 0.28, wait + 0.13)
	var to := _v
	_v = floorf(to)
	_pose_bar()
	_roll(to, 0.3, wait + 0.12)


func swap(dir: float) -> void:
	_n = 1
	var up := _place()
	_roll(_now(), 0.3)
	for c: Cell in [_num, _tip, _road]:
		if absf(float(up[c])) > 0.5:
			M.from(c, Vector2(0.0, up[c]), 0.24)
	for i in 3:
		M.from(_tiles[i], Vector2(70.0 * dir, up[_tiles[i]]), 0.26, 0.03 * float(i))
	M.from(_feed, Vector2(70.0 * dir, up[_feed]), 0.28, 0.05)


func sync() -> void:
	_n = clampi(_n, 1, maxi(Store.train_max(id()), 1))
	if _idle() != (_feed.size.y <= STRIP):
		var up := _place()
		for c: Cell in up:
			if absf(float(up[c])) > 0.5:
				M.from(c, Vector2(0.0, up[c]), 0.3)
	var to := _now()
	if absf(to - _v) > 0.0005 and not (_run != null and _run.is_valid() and _run.is_running()):
		_roll(to, clampf(0.22 + 0.06 * (to - _v), 0.25, 0.6))
	_feed.queue_redraw()
	for c in _tiles:
		c.queue_redraw()


func _now() -> float:
	var l := Store.lv(id())
	return float(l) + (0.0 if l >= Inh.MAX_LV else minf(Store.lv_frac(id()), 0.9999))


## 从现在写着的滚到 to
func _roll(to: float, secs: float, wait := 0.0) -> void:
	if _run != null:
		_run.kill()
	_run = M.tw(self)
	_run.tween_method(_set_v, _v, to, secs).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_run.tween_callback(func() -> void:
		_tip.queue_redraw()
		_pose_bar())


func _set_v(v: float) -> void:
	_v = v
	_pose_bar()
	if int(v) == _lv:
		return
	_lv = int(v)
	Sfx.play("ui_count", -14.0)
	M.pop(_num, Vector2(1.14, 1.14), 0.16)
	for c: Cell in [_num, _tip, _road] + _tiles:
		c.queue_redraw()


## 条只挪位置；浅的那截是喂完能到哪儿
func _pose_bar() -> void:
	var fr := 1.0 if _v >= float(Inh.MAX_LV) else _v - floorf(_v)
	_fill.position.x = (fr - 1.0) * _bar_w - 7.0 * (1.0 - minf(fr * 30.0, 1.0))      # 一点都没有时亮边也收起来
	var p := Store.train_preview(id(), _n)
	var to := 1.0 if int(p["lv"]) > int(_v) else float(p["frac"])
	_ghost.position.x = ((to if int(p["n"]) > 0 else 0.0) - 1.0) * _bar_w


# ==================================================================== 页脚、点
func note() -> String:
	var lv := Store.lv(id())
	if Inh.dmg_at(lv) > Inh.dmg_at(lv, true):
		return "擂台里伤害最多算 %s" % ("×" + String.num(Inh.dmg_at(Inh.MAX_LV, true), 2).pad_decimals(2))
	return "带它变身打怪，熟练也会涨" if Store.lv(id()) < Inh.MAX_LV else ""


func actions() -> Array:
	if bool(g.call("waiting", "train")):
		return [["", "升着呢", "off", 200.0]]
	var full := Store.lv(id()) >= Inh.MAX_LV
	if Store.cnt(id()) > 0:
		return [] if full else [["train", "升级", "go", 200.0]]
	if full and Store.is_bound(id()):
		return []
	# 没得喂、也带不上：直接给一条去弄份数的路
	if Unl.has("inherit") and Inh.obtainable(id()):
		return [["draw", "去抽", "go", 200.0]]
	return [] if full else [["", "没有多的份数", "off", 230.0]]


func tap(what: String, _p: Vector2) -> bool:
	match what:
		"feed":
			pass
		"feed-":
			_set_n(_n - 1)
		"feed+":
			_set_n(_n + 1)
		"train":
			var page: Node = g.get("page")
			var who := str(id())
			page.call("run", "train", [who, _n], func(_r: Dictionary) -> void:
				Sfx.play("levelup", -8.0)
				if who != str(id()):
					return               # 等回执的时候换了一枚：别在新的这枚上放升级的动作
				g.call("cheer")
				g.call("rest", "喂好了")
				page.call("burst", page.call("at_of", Vector2.ZERO) + _num.position + _num.size * Vector2(0.4, 0.5)))
			page.call("refresh_bars")
		_:
			return false
	return true


func slide(p: Vector2) -> void:
	var most := Store.train_max(id())
	_set_n(1 + roundi((p.x - _slide_r.position.x) / maxf(_slide_r.size.x, 1.0) * float(most - 1)))


func _set_n(n: int) -> void:
	n = clampi(n, 1, maxi(Store.train_max(id()), 1))
	if n == _n:
		return
	_n = n
	Sfx.play("ui_click", -14.0)
	_pose_bar()
	_feed.queue_redraw()
	for c in _tiles:
		c.queue_redraw()


# ==================================================================== 画
func _paint_num(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var s := str(_lv)
	var f := big(s)
	var y := sz.y * 0.5 + 2.0
	var fs := roundi(164.0 * clampf(sz.y / 172.0, 1.0, 1.24))
	pen.text(f, s, 6.0, y + 6.0, fs, VK.ACCENT)
	pen.text(f, s, 0.0, y, fs, K.INK)
	K.flat(pen, "级", VK.text_w(f, s, fs) + 24.0, y + float(fs) * 0.244, 36, K.INK)


func _paint_tip(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var s := "练到顶了"
	if _lv < Inh.MAX_LV:
		s = "离 %d 级还差 %s 熟练" % [_lv + 1, VK.fmt_int(ceili((1.0 - (_v - floorf(_v))) * float(Inh.xp_need(_lv))))]
	K.fit(pen, s, 2.0, 30.0, 28, sz.x, K.INK)


## 0 底 / 1 喂完能到的 / 2 现在的 / 3 四个角：拿底下那块的颜色把方角磨圆，条就能只挪不重画
func _paint_bar(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	match c.i:
		0:
			K.box(pen, Rect2(Vector2.ZERO, sz), K.ROW_B)
		1:
			K.box(pen, Rect2(Vector2.ZERO, sz), K.ACC_L)
		2:
			K.box(pen, Rect2(Vector2.ZERO, sz), VK.ACCENT)
			K.box(pen, Rect2(sz.x - 7.0, 0.0, 7.0, sz.y), Color.WHITE)
		3:
			for j in 4:
				K.bite(pen, Vector2(sz.x if j in [1, 2] else 0.0, sz.y if j > 1 else 0.0), j, K.SOFT, K.HEAD)


func _paint_road(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	card(pen, sz, K.PANEL)
	var x0 := 40.0
	var span := (sz.x - 104.0 - x0) / 3.0
	var k0 := clampf(sz.y / 122.0, 1.0, 1.25)
	var ly := sz.y * 0.5 - 20.0 * k0
	var from := 1
	pen.poly(Cap.rr(Rect2(x0, ly - 5.0, span * 3.0, 10.0), 5.0), RAIL)
	for i in 3:
		var at := int(Inh.MILESTONES[i][0])
		var k := clampf(float(_lv - from) / float(at - from), 0.0, 1.0)
		if k > 0.0:
			var a := x0 + span * float(i) - (0.0 if i == 0 else 10.0)
			pen.poly(Cap.rr(Rect2(a, ly - 5.0, maxf(x0 + span * (float(i) + k) - a, 10.0), 10.0), 5.0), VK.ACCENT)
		from = at
	for i in 3:
		var at := int(Inh.MILESTONES[i][0])
		var on := _lv >= at
		var p := Vector2(x0 + span * float(i + 1), ly)
		pen.poly(Cap.rr(Rect2(p - Vector2(NODE_W * 0.5 + 6.0, 27.0), Vector2(NODE_W + 12.0, 54.0)), 999.0), K.PANEL)
		pen.poly(Cap.rr(Rect2(p - Vector2(NODE_W * 0.5, 21.0), Vector2(NODE_W, 42.0)), 999.0), VK.ACCENT if on else RAIL)
		K.flat(pen, str(at), p.x, p.y, 26, Color.WHITE if on else Color("a9b4d6"), 1)
		K.flat(pen, str(NODE[i]), p.x, ly + 48.0 * k0, 23, Color.WHITE if on else Color("a9b4d6"), 1)


## 伤害 / 变身 / 冷却：现在多少，喂完多少
func _paint_tile(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var d := Inh.get_def(id())
	var to := int(Store.train_preview(id(), _n)["lv"]) if Store.cnt(id()) > 0 else _lv
	card(pen, sz, K.HEAD)
	var show := [_val(d, c.i, _lv), _val(d, c.i, to)]
	var k := clampf(sz.y / 122.0, 1.0, 1.24)
	var fs := roundi(58.0 * k)
	var y := sz.y * 0.5 - 31.0 * k
	K.icon(pen, str(["fist", "bolt", "clock"][c.i]), Vector2(40.0, y), 28.0, VK.ACCENT, K.HEAD)
	K.flat(pen, ["伤害", "变身", "冷却"][c.i], 62.0, y, 24, K.INK_SUB)
	var f := big(show[0])
	fs = mini(fs, int(float(fs) * (sz.x - 52.0 - (36.0 if c.i > 0 else 0.0)) / VK.text_w(f, show[0], fs)))
	y = sz.y * 0.5 + 22.0 * k
	pen.text(f, show[0], 26.0, y, fs, K.INK)
	var x := 26.0 + VK.text_w(f, show[0], fs) + 10.0
	if c.i > 0:
		K.flat(pen, "秒", x, y + 9.0 * k, 24, K.INK)
	if to > Store.lv(id()) and show[1] != show[0]:
		var w := K.width(show[1], 25) + 28.0
		var r := Rect2(sz.x - w - 16.0, 14.0, w, 38.0)
		pen.poly(Cap.rr(r, 999.0), VK.ACCENT)
		K.flat(pen, show[1], r.get_center().x, r.get_center().y, 25, Color.WHITE, 1)


static func _val(d: Dictionary, i: int, l: int) -> String:
	match i:
		0:
			return "×" + String.num(Inh.dmg_at(l), 2).pad_decimals(2)
		1:
			return num(float(d.get("dur", 15.0)) + (Inh.DUR_BONUS if l >= Inh.DUR_LV else 0.0))
	return num(float(d.get("cd", 35.0)) * (Inh.CD_MULT if l >= Inh.CD_LV else 1.0))


func _paint_feed(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	card(pen, sz, K.PALE)
	var x0 := 32.0
	var right := sz.x - 32.0
	var have := Store.cnt(id())
	var full := Store.lv(id()) >= Inh.MAX_LV
	if full:
		K.fit(pen, "多的份数留着，每带上一次花 1 份", x0, sz.y * 0.5, 28, right - x0, K.INK)
		return
	if have < 1:
		var a := K.flat(pen, "再弄几份来喂它", x0, sz.y * 0.5, 28, K.INK)
		K.fit(pen, _where(), right, sz.y * 0.5, 23, right - x0 - a - 30.0, K.PALE_T, 2)
		return
	var most := Store.train_max(id())
	var p := Store.train_preview(id(), _n)
	# 全喂了又没带着，就没得带了
	var warn := _n >= have and not Store.is_bound(id())
	var y := sz.y * 0.5 - (58.0 if warn else 44.0)
	var x := x0 + K.flat(pen, "喂 %d 份" % _n, x0, y, 32, K.INK)
	K.flat(pen, "手里 %d 份" % have, x + 18.0, y + 3.0, 22, K.PALE_T)
	var up := "%d 级" % int(p["lv"])
	x = right - K.width(up, 36)
	K.flat(pen, up, x, y, 36, VK.ACCENT)
	if int(p["lv"]) > Store.lv(id()):
		var ar := x - 44.0
		pen.draw_polyline(PackedVector2Array([Vector2(ar, y - 11.0), Vector2(ar + 12.0, y), Vector2(ar, y + 11.0)]), VK.ACCENT, 5.0)
		K.flat(pen, "%d 级" % Store.lv(id()), ar - 18.0, y, 28, K.INK, 2)
	else:
		K.flat(pen, "还在", x - 14.0, y, 24, K.PALE_T, 2)
	# 减 —— 滑条 —— 加
	y += 76.0 if warn else 84.0
	var lx := x0 + 29.0
	var rx := right - 29.0
	for i in 2:
		var at := Vector2(lx if i == 0 else rx, y)
		var on := (_n > 1) if i == 0 else (_n < most)
		pen.circle(at, 29.0, K.INK if on else Color(K.INK, 0.16))
		var col := Color.WHITE if on else K.PALE
		pen.draw_line(at - Vector2(10.0, 0.0), at + Vector2(10.0, 0.0), col, 5.0)
		if i == 1:
			pen.draw_line(at - Vector2(0.0, 10.0), at + Vector2(0.0, 10.0), col, 5.0)
		c.hits.append(["feed-" if i == 0 else "feed+", Rect2(at - Vector2(38.0, 36.0), Vector2(76.0, 72.0))])
	var a0 := lx + 70.0
	var a1 := rx - 70.0
	_slide_r = Rect2(c.position.x + a0, c.position.y + y, a1 - a0, 1.0)
	var kx := lerpf(a0, a1, float(_n - 1) / float(most - 1)) if most > 1 else a1
	pen.poly(Cap.rr(Rect2(a0 - 14.0, y - 7.0, a1 - a0 + 28.0, 14.0), 7.0), Color(K.INK, 0.16))
	pen.poly(Cap.rr(Rect2(a0 - 14.0, y - 7.0, kx - a0 + 14.0, 14.0), 7.0), VK.ACCENT)
	if most <= 16:
		for i in most:
			var tx := lerpf(a0, a1, float(i) / float(maxi(most - 1, 1)))
			if tx > kx:
				pen.circle(Vector2(tx, y), 3.5, Color(K.INK, 0.35))
	pen.circle(Vector2(kx, y), 25.0, K.INK)
	pen.circle(Vector2(kx, y), 20.0, Color.WHITE)
	pen.circle(Vector2(kx, y), 8.0, VK.ACCENT)
	if most > 1:
		c.hits.append(["feed", Rect2(a0 - 24.0, y - 34.0, a1 - a0 + 48.0, 68.0)])
	if warn:
		K.fit(pen, "全喂了，换它上场就得再弄 1 份", sz.x * 0.5, y + 54.0, 21, a1 - a0, K.HOT_D, 1)


func _where() -> String:
	if not Inh.obtainable(id()):
		return "现在还没有地方出"
	return "哪儿有：" + Inh.source_text(id()).replace("启灵", "抽传承").replace(" / ", "、")
