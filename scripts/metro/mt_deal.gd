extends Control
## UI-01 公用套件：买卖弹窗。任何花钱、换钱、花材料的动作都走这一张，确认、等待、结果是一条连着的动作：
##   问：黑条从中线拉开，大字在后面横着滚，东西、价钱、按钮依次进来
##   等：按钮锁住，大字越滚越快；没等到准信时写「正在核对」，不说成也不说败
##   成：黑条翻成白纸，橙黄两条歪色带冲进来，到手的一件件弹出来；写的数全来自回执（economy/trade.gd），不是自己算的
##   败：按钮放开，原因写在条上，数量和价钱当场重算
##   收：东西先走，条收成一条线
## 弹窗不认识账号，只认 spec：
##   title 大标题 / word 后面滚的字 / yes 按钮上的字 / kind "hot" 花钱、"go" 换钱
##   items [条目…]（mt_item.gd）或 func(n) -> [条目…] / arrow 两件之间画箭头（换掉谁）
##   text 一件时写在右边的说明 / rows func(n) -> [[名字, 前, 后]…] / note func(n) -> 要提醒的一句
##   qty [开始几件, 最多几件] / cost func(n) -> 花多少（负数是进账）/ coin "lingshi" 或 "star_diamond"
##   lock func(n) -> 不能按的原因 / fix [按钮字, func()] 不能按时给条出路，也可以是 func(n)（只有背包满才给，差钱不给）
##   send func(n) -> [op, args] / ok func(回执) -> {title, items, line} / then func(回执) 收起以后做什么 / alive func() -> bool 东西还在不在
## 每块只画一次，动起来只改变换。点击由 mt_page.gd 转进来。尺寸按 900 高的界面单位。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const Type := preload("res://scripts/metro/mt_type.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const DIM := Color("0b1640")
const AUTO := 6.0                # 结果没人点就自己收
const SLOW := 3.0                # 等多久改口说「正在核对」
const REPEAT := 0.09             # 按住加减多快跳一下
const MANY := 16                 # 最多摆几格
const EARLY := 0.45              # 弹出来这么久以内按下的不算：多半是刚才那一下的连点，手指底下正好换成了「买下」

var page: Node
var st := "ask"                  # ask 问 / wait 等 / done 成
var n := 1
var receipt := {}
var _spec := {}
var _max := 1
var _items: Array = []
var _msg := ""                   # 失败原因
var _checking := false
var _res := {}                   # 结果这面：{title, items, line}
var _down := "-"                 # 不能是空串：开弹窗的那根手指松开时会被当成点空白
var _from := Vector2.ZERO
var _t := 0.0
var _st_t := 0.0
var _out := -1.0
var _rep := 0.0
var _auto := false               # 这一按已经自己跳过数了，松手不再多算一下
var _slide := false
var _laid := Vector2.ZERO
var _dim: ColorRect
var _lines: Cell
var _rib: Array[Cell] = []
var _ink: Cell                   # 黑条
var _paper: Cell                 # 白纸
var _type: Type
var _type2: Type
var _head: Cell
var _body: Cell
var _tiles: Array[Cell] = []
var _foot: Cell
var _shine: ColorRect
var _band := Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------------------------------------------------------- 开、收
func open(spec: Dictionary, at := Vector2.ZERO) -> void:
	_spec = spec
	_from = at
	if spec.has("qty"):
		_max = maxi(int(spec["qty"][1]), 1)
		n = clampi(int(spec["qty"][0]), 1, _max)
	_items = _of("items", [])
	Sfx.play("ui_popup", -8.0)
	_build(true)


## 直接亮结果：没有「问」这一步的动作（抽到、奖励）也用同一面
func show_result(res: Dictionary) -> void:
	_spec = {}
	st = "done"
	_res = res
	_build(true)
	_reveal(true)


func shut() -> void:
	if _out >= 0.0 or st == "wait":
		return
	_out = 0.0
	Sfx.play("ui_page_close", -14.0)
	_leave()


func _of(key: String, dflt: Variant) -> Variant:
	var v: Variant = _spec.get(key, dflt)
	return (v as Callable).call(n) if v is Callable else v


func _cost() -> int:
	return int(_of("cost", 0))


func _coin() -> String:
	return str(_spec.get("coin", "lingshi"))


## 现在按不了的原因；钱不够也算
func why() -> String:
	if not Trade.loaded():
		return ""                # 空账号上看什么都不够，不写假的。真按下去再说断线了
	var s := str(_of("lock", ""))
	if s != "":
		return s
	var c := _cost()
	if c > 0:
		var have := int(page.call("balance", _coin()))
		if have < c:
			return "差 %s %s" % [VK.fmt_int(c - have), "信用点" if _coin() == "lingshi" else "星钻"]
	return ""


# ---------------------------------------------------------------- 办
func confirm() -> void:
	if st != "ask" or _out >= 0.0:
		return
	if why() != "":
		Sfx.play("ui_deny", -9.0)
		_jolt()
		return
	if not Trade.loaded():       # 空账号问不出要发什么
		_got({"ok": false, "text": Trade.say((page.get("trade") as Trade).can())})
		return
	var q: Variant = _of("send", [])
	if not q is Array or (q as Array).size() < 2:
		shut()                   # 问不出要发什么：先收起来，别进到「等」里出不来
		return
	_msg = ""
	st = "wait"
	_st_t = 0.0
	var no: String = (page.get("trade") as Trade).run(str(q[0]), q[1], _got)
	if no != "":
		_got({"ok": false, "text": Trade.say(no), "code": no})
		return
	Sfx.play("ui_confirm", -8.0)
	_type.kick(1500.0)
	_type.speed = 420.0
	_redraw()


func _got(r: Dictionary) -> void:
	if not is_inside_tree() or _out >= 0.0:
		return
	_checking = false
	_down = "-"            # 等回执时按下去的那一下，不许算到新换的这一面上：松在空处会把刚到手的收掉
	_slide = false
	receipt = r
	if not bool(r["ok"]):
		st = "ask"
		_type.speed = 60.0
		Sfx.play("ui_deny", -8.0)
		recheck()
		_msg = str(r["text"])
		_jolt()
		_redraw()
		return
	st = "done"
	_st_t = 0.0
	_res = {"title": "到手！", "items": gains(r), "line": ""}
	if _spec.has("ok"):
		_res.merge((_spec["ok"] as Callable).call(r), true)
	_reveal(true)
	page.call("deal_done", r, _band.get_center())


## 没等到准信 / 核对完了
func unsure(on: bool) -> void:
	_checking = on
	if st == "wait":
		_head.queue_redraw()
		_foot.queue_redraw()
	elif not on:
		_calm()


## 账号又能动了：「稍等」「正在对账」这两句不用再挂着
func _calm() -> void:
	if _msg in [Trade.say("BUSY"), Trade.say("CHECKING")]:
		_msg = ""
		_redraw()


## 账号变了：东西还在就按新的数重算，没了就收起
func recheck() -> void:
	if st != "ask" or _out >= 0.0:
		return
	_calm()
	if not Trade.loaded():
		return                   # 断线了，手上是个空账号：数量会被压成 1，还会说东西没了。接上以后再算
	if _spec.has("alive") and not bool((_spec["alive"] as Callable).call()):
		page.call("say", Trade.say("ITEM_MISSING"))
		shut()
		return
	if _spec.has("max"):
		_max = maxi(int((_spec["max"] as Callable).call()), 1)
		n = clampi(n, 1, _max)
	_items = _of("items", [])
	_redraw()


## 回执里到手的东西，好的在前
static func gains(r: Dictionary) -> Array:
	var out: Array = []
	for g: Array in r.get("gain", []):
		out.append(Item.of(g[0], int(g[1])))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["q"]) > int(b["q"]))
	if int(r.get("credits", 0)) > 0:
		out.push_front(Item.money("lingshi", int(r["credits"])))
	if int(r.get("diamonds", 0)) > 0:
		out.push_front(Item.money("star_diamond", int(r["diamonds"])))
	return out


# ---------------------------------------------------------------- 每帧和点击
func _process(dt: float) -> void:
	_t += dt
	_st_t += dt
	if _out >= 0.0:
		_out += dt / 0.24
		if _out >= 1.0:
			set_process(false)
			var f: Variant = _spec.get("then")
			if f is Callable and bool(receipt.get("ok", false)):
				(f as Callable).call(receipt)
			queue_free()
		return
	if st == "wait" and _st_t > SLOW and _st_t - dt <= SLOW:
		_head.queue_redraw()
	if st == "done" and _st_t > AUTO:
		shut()
	if _down in ["n:-1", "n:1"]:
		_rep += dt
		if _rep > 0.4:
			_rep -= REPEAT
			_auto = true
			_step(int(_down.trim_prefix("n:")))


func _draw() -> void:
	if _out < 0.0 and _laid != Vector2.ZERO and size != _laid:
		_build(false)
		if st == "done":
			_reveal(false)


func press(p: Vector2) -> void:
	_down = "-" if _t < EARLY or (st == "done" and _st_t < EARLY) else _hit(p)
	_rep = 0.0
	_auto = false
	if _down == "slide" and st == "ask":
		_slide = true
		_drag(p)
	_foot.queue_redraw()


## 手指被系统收走了：当没按过
func cancel() -> void:
	_down = "-"
	_slide = false
	_foot.queue_redraw()


func move(p: Vector2) -> void:
	if _slide:
		_drag(p)


func wheel(d: float) -> void:
	if st == "ask" and _max > 1:
		_step(-int(d))


func release(p: Vector2) -> void:
	var id := _down
	_down = "-"
	_foot.queue_redraw()
	if _slide:
		_slide = false
		return
	if _out >= 0.0 or id != _hit(p):
		return
	match id:
		"":
			if st != "wait":
				shut()
		"no":
			shut()
		"yes":
			if st == "done":
				Sfx.play("ui_confirm", -10.0)
				shut()
			else:
				confirm()
		"fix":
			var f: Callable = (_of("fix", []) as Array)[1]
			shut()
			f.call()
		"n:1", "n:-1":
			if not _auto:
				_step(int(id.trim_prefix("n:")))
		"n:max":
			_set_n(_max)


func _step(d: int) -> void:
	_set_n(n + d)


func _set_n(v: int) -> void:
	v = clampi(v, 1, _max)
	if v == n or st != "ask":
		return
	n = v
	_msg = ""
	_items = _of("items", [])
	Sfx.play("ui_count", -14.0)
	_body.queue_redraw()
	_foot.queue_redraw()
	_head.queue_redraw()
	for c in _tiles:
		c.queue_redraw()
	if not _tiles.is_empty():
		M.pop(_tiles[0], Vector2(1.05, 1.05), 0.16)


func _track() -> Rect2:
	var c := Vector2(size.x * 0.5, _band.end.y - 104.0)
	return Rect2(c - Vector2(190.0, 6.0), Vector2(380.0, 12.0))


func _drag(p: Vector2) -> void:
	var t := _track()
	_set_n(1 + roundi(clampf((p.x - t.position.x) / t.size.x, 0.0, 1.0) * float(_max - 1)))


func _hit(p: Vector2) -> String:
	for c: Cell in [_foot, _body]:
		for i in range(c.hits.size() - 1, -1, -1):
			if (c.hits[i][1] as Rect2).has_point(p):
				return str(c.hits[i][0])
	return "band" if _band.has_point(p) else ""


## 自检和外面用：直接按哪一颗
func tap(id: String) -> void:
	match id:
		"yes":
			if st == "done":
				shut()
			else:
				confirm()
		"no":
			shut()
		_:
			if id.begins_with("n:"):
				_set_n(_max if id == "n:max" else n + int(id.trim_prefix("n:")))


func _redraw() -> void:
	for c: Cell in [_head, _body, _foot]:
		c.queue_redraw()
	for c in _tiles:
		c.queue_redraw()


# ====================================================================
# 摆
# ====================================================================

func _part(paint: Callable, piv: Vector2) -> Cell:
	var c := Cell.new()
	c.size = size
	c.pivot_offset = piv
	c.paint = func(pen: HK.Pen, _sz: Vector2, me: Cell) -> void: paint.call(pen, me)
	add_child(c)
	return c


## 一件时左图右字；几件排一排；多了两排，再多并成「还有 N 件」
func _grid(list: Array) -> Array:
	var k := mini(list.size(), MANY)
	if k <= 1:
		return [1, 180.0, 226.0 if st == "done" else 180.0]
	var w := 138.0 if k <= 5 else (116.0 if k <= 8 else 98.0)
	var per := k if k <= 8 else ceili(k * 0.5)
	return [per, w, w * float(ceili(k / float(per))) + (46.0 if k <= 8 else 26.0)]


func _solo_text() -> bool:
	return st != "done" and _items.size() == 1


func _band_h() -> float:
	var list: Array = _res["items"] if st == "done" else _items
	var h := 104.0 + float(_grid(list)[2]) + 66.0
	if list.is_empty():
		h = 236.0
	if st != "done":
		if _max > 1:
			h += 78.0
		var rows: Array = _of("rows", [])
		if not _solo_text():
			h += 40.0 * float(rows.size())
		h += 34.0
	elif str(_res.get("line", "")) != "":
		h += 34.0
	return maxf(h, 340.0)


func _place_band() -> void:
	var h := _band_h()
	_band = Rect2(0.0, size.y * 0.5 - h * 0.5 - 14.0, size.x, h)


func _build(go: bool) -> void:
	_laid = size
	for c: Node in get_children():
		c.free()
	_tiles.clear()
	_rib.clear()
	_place_band()
	var mid := _band.get_center()
	_dim = M.veil(self, Rect2(Vector2.ZERO, size), Color(DIM, 0.84))
	_lines = _part(_paint_lines, mid)
	for i in 2:
		_rib.append(_part(_paint_rib.bind(i), mid))
		_rib[i].visible = false
	_ink = _part(func(pen: HK.Pen, _c: Cell) -> void:
		K.box(pen, _band, K.BLACK)
		var col: Color = K.GO if str(_spec.get("kind", "hot")) == "go" else K.HOT
		K.box(pen, Rect2(0.0, _band.position.y, size.x, 5.0), col)
		K.box(pen, Rect2(0.0, _band.end.y - 5.0, size.x, 5.0), col), mid)
	_paper = _part(func(pen: HK.Pen, _c: Cell) -> void:
		K.box(pen, _band, K.HEAD), mid)
	_paper.visible = false
	var word := str(_spec.get("word", ""))
	if word != "":
		_type = _line(word, 0, Color(1, 1, 1, 0.075), 60.0)
		_type2 = _line(word, 1, Color(1, 1, 1, 0.05), -44.0)
	else:
		_type = _line("到手／", 0, Color(1, 1, 1, 0.075), 60.0)
		_type2 = _line("到手／", 1, Color(1, 1, 1, 0.05), -44.0)
	_head = _part(_paint_head, Vector2(size.x * 0.5, _band.position.y + 56.0))
	_body = _part(_paint_body, mid)
	_lay_tiles(_items if st != "done" else [], go, 0.1)
	_foot = _part(_paint_foot, Vector2(size.x * 0.5, _band.end.y))
	_shine = M.veil(self, _band, Color(1, 1, 1, 0.0))
	if not go:
		return
	_dim.modulate.a = 0.0
	M.tw(_dim).tween_property(_dim, "modulate:a", 0.84, 0.12)
	M.show(_lines, 0.16, 0.04)
	M.pop(_ink, Vector2(1.0, 0.012), 0.2, 0.02, false)
	_flash_band(0.13, 0.02)
	for t: Type in [_type, _type2]:
		t.kick(1300.0)
		M.show(t, 0.16, 0.08)
	_slam(_head, 0.1, 1.7)
	M.show(_body, 0.1, 0.16)
	M.from(_body, Vector2(60.0, 0.0), 0.26, 0.14)
	M.show(_foot, 0.08, 0.18)
	M.from(_foot, Vector2(0.0, 60.0), 0.28, 0.18, true)


## 白条先亮一下再褪开，露出底下的字
func _flash_band(secs: float, wait := 0.0) -> void:
	_shine.position = _band.position
	_shine.size = _band.size
	_shine.pivot_offset = _band.size * 0.5
	_shine.scale = Vector2(1.0, 0.012)
	_shine.modulate.a = 1.0
	var t := M.tw(_shine).set_parallel()
	t.tween_property(_shine, "scale:y", 1.0, 0.12).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	t.tween_property(_shine, "modulate:a", 0.0, secs).set_delay(wait + 0.1)


func _slam(c: Cell, wait: float, k := 2.0) -> void:
	M.show(c, 0.05, wait)
	c.zoom = Vector2(k, k)
	var t := M.tw(c)
	t.tween_property(c, "zoom", Vector2(0.95, 0.95), 0.13).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.tween_property(c, "zoom", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _jolt() -> void:
	for c: Cell in [_head, _body, _foot]:
		var t := M.tw(c)
		for x: float in [16.0, -11.0, 6.0, 0.0]:
			t.tween_property(c, "slip", Vector2(x, 0.0), 0.05)


## 滚的大字，上下两行，对着走
func _line(word: String, i: int, col: Color, v: float) -> Type:
	var t := Type.new()
	var h := _band.size.y * 0.5
	t.position = Vector2(0.0, _band.position.y + h * float(i))
	t.size = Vector2(size.x, h)
	add_child(t)
	t.setup(word, roundi(minf(h * 0.92, 230.0)), col, v)
	return t


func _lay_tiles(list: Array, go: bool, wait: float) -> void:
	for c in _tiles:
		c.queue_free()
	_tiles.clear()
	var g := _grid(list)
	var per: int = g[0]
	var w: float = g[1]
	var k := mini(list.size(), MANY)
	var y0 := _band.position.y + 104.0
	var gap := 22.0 if k <= 8 else 16.0
	var arrow := bool(_spec.get("arrow", false)) and st != "done" and k == 2
	if arrow:
		gap = 110.0
	for i in k:
		var row := floori(i / float(per))
		var in_row := mini(per, k - row * per)
		var c := Vector2(size.x * 0.5 + (float(i % per) - float(in_row - 1) * 0.5) * (w + gap), y0 + w * 0.5 + float(row) * (w + gap))
		if k == 1 and _solo_text():
			c.x = size.x * 0.5 - 250.0
		var r := Rect2(c - Vector2(w, w) * 0.5, Vector2(w, w))
		var idx := i
		var done := st == "done"
		var q := _part(func(pen: HK.Pen, me: Cell) -> void:
			var now: Array = _res["items"] if done else _items
			if idx >= now.size():
				return
			var d: Dictionary = now[idx]
			if arrow and idx == 1:
				var a := Vector2(size.x * 0.5, c.y)
				for j in 3:
					var x := a.x - 26.0 + 22.0 * float(j)
					pen.draw_polyline(PackedVector2Array([Vector2(x - 7.0, a.y - 15.0), Vector2(x + 7.0, a.y), Vector2(x - 7.0, a.y + 15.0)]), Color(K.GO, 0.4 + 0.3 * float(j)), 6.0)
			var over := now.size() - MANY
			Item.tile(pen, r, d, 0, K.ROW_A if done else K.HEAD)
			if over > 0 and idx == MANY - 1:
				pen.flush(me)        # 笔里图总盖在色块上，不先画掉，「还有几件」就压在图标底下
				K.soft(pen, r, Color(K.BLACK, 0.8), Item.rad(w))
				K.flat(pen, "还有 %d" % (over + 1), r.get_center().x, r.get_center().y, 22, Color.WHITE, 1)
			elif (now.size() > 1 and now.size() <= 8 or done and now.size() == 1) and str(d["kind"]) != "money":
				K.fit(pen, str(d["name"]), c.x, r.end.y + 24.0, 20, w + gap - 6.0 if now.size() > 1 else 420.0, K.INK if done else Color.WHITE, 1), c)
		_tiles.append(q)
		if not go:
			continue
		var at := wait + minf(0.035, 0.28 / float(k)) * float(i)      # 件数多就挤紧一点，都在 0.6 秒上下停稳
		M.show(q, 0.04, at)
		q.turn = -0.25 if i % 2 == 0 else 0.25
		M.pop(q, Vector2(0.3, 0.3), 0.3, at)
		M.tw(q).tween_property(q, "turn", 0.0, 0.3).set_delay(at).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 翻到结果这面
func _reveal(go: bool) -> void:
	for c: Cell in _tiles:
		c.queue_free()
	_tiles.clear()
	_place_band()
	var mid := _band.get_center()
	for c: Cell in [_ink, _paper, _rib[0], _rib[1], _body]:
		c.pivot_offset = mid
		c.queue_redraw()
	_ink.visible = false
	_paper.visible = true
	_head.pivot_offset = Vector2(mid.x, _band.position.y + 56.0)
	_foot.pivot_offset = Vector2(mid.x, _band.end.y)
	var word := str(_res.get("word", str(_res["title"]).trim_suffix("！") + "／"))
	for i in 2:
		var t: Type = [_type, _type2][i]
		var h := _band.size.y * 0.5
		t.position = Vector2(0.0, _band.position.y + h * float(i))
		t.size = Vector2(size.x, h)
		t.setup(word, roundi(minf(h * 0.92, 230.0)), Color(K.INK, 0.05), 60.0 if i == 0 else -44.0)
		t.kick(1500.0)
	_redraw()
	# 图标层压在白纸上面、按钮下面
	_lay_tiles(_res["items"], go, 0.16)
	move_child(_foot, -1)
	move_child(_shine, -1)
	for r in _rib:
		r.visible = true
	if not go:
		return
	Sfx.play("ui_unlock", -7.0)
	M.pop(_paper, Vector2(1.0, 0.0), 0.2, 0.0)
	_flash_band(0.18)
	for i in 2:
		M.from(_rib[i], Vector2(size.x * (-1.3 if i == 0 else 1.3), 0.0), 0.3, 0.03 * float(i))
	_slam(_head, 0.06, 2.1)
	M.show(_foot, 0.08, 0.3)
	M.from(_foot, Vector2(0.0, 40.0), 0.28, 0.3, true)
	page.call("burst", Vector2(mid.x, _band.position.y + 56.0), 0.2)


func _leave() -> void:
	for c: Cell in [_head, _body, _foot] + _tiles:
		M.tw(c).tween_property(c, "modulate:a", 0.0, 0.07)
	for c: Type in [_type, _type2]:
		M.tw(c).tween_property(c, "modulate:a", 0.0, 0.07)
	for i in 2:
		M.tw(_rib[i]).tween_property(_rib[i], "slip", Vector2(size.x * (1.2 if i == 0 else -1.2), 0.0), 0.18).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	for c: Cell in [_ink, _paper]:
		var t := M.tw(c)
		t.tween_property(c, "zoom", Vector2(1.0, 0.012), 0.13).set_delay(0.05).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(c, "zoom", Vector2(0.0, 0.012), 0.07)
	M.tw(_dim).tween_property(_dim, "modulate:a", 0.0, 0.14).set_delay(0.09)
	M.tw(_lines).tween_property(_lines, "modulate:a", 0.0, 0.1)


# ====================================================================
# 画
# ====================================================================

## 压暗的底上一层斜细线
func _paint_lines(pen: HK.Pen, _c: Cell) -> void:
	var x := -size.y
	while x < size.x:
		pen.draw_line(Vector2(x, size.y), Vector2(x + size.y * 0.7, 0.0), Color(1, 1, 1, 0.035), 2.0)
		x += 34.0


func _paint_rib(pen: HK.Pen, _c: Cell, i: int) -> void:
	var h := _band.size.y * 0.5 + 12.0
	pen.poly(Transform2D([-0.034, 0.024][i], _band.get_center()) * K.rect(Rect2(-size.x, -h, size.x * 2.0, h * 2.0)), [K.GO, K.HOT][i])


func _paint_head(pen: HK.Pen, _c: Cell) -> void:
	var y := _band.position.y + 56.0
	if st == "done":
		pen.text(VK.big(Cap.slant(), str(_res["title"])), str(_res["title"]), size.x * 0.5, y, 58, K.INK, 1)
		return
	var s := str(_of("title", ""))
	var col := Color.WHITE
	if st == "wait":
		s = "正在核对" if _checking or _st_t > SLOW else "办理中"
		col = K.GO
	K.flat(pen, s, size.x * 0.5, y, 44, col, 1, Cap.slant())


func _paint_body(pen: HK.Pen, _c: Cell) -> void:
	if st == "done":
		var line := str(_res.get("line", ""))
		if line != "":
			K.fit(pen, line, size.x * 0.5, _band.end.y - 68.0, 23, size.x - 200.0, K.INK_SUB, 1)
		return
	var rows: Array = _of("rows", [])
	var y := _band.position.y + 104.0
	if _solo_text() :
		var d: Dictionary = _items[0]
		var x := size.x * 0.5 - 130.0
		var w := 520.0
		K.fit(pen, str(d["name"]), x, y + 20.0, 34, w, Color.WHITE)
		var ty := y + 60.0
		if str(d.get("sub", "")) != "":
			K.fit(pen, str(d["sub"]), x, ty, 21, w, (d["col"] as Color).lerp(Color.WHITE, 0.35))
			ty += 34.0
		if rows.is_empty():
			for l in K.wrap(str(_of("text", "")), 21, w, 3):
				K.flat(pen, l, x, ty, 21, K.TXT_SUB)
				ty += 30.0
		else:
			for r: Array in rows.slice(0, 3):
				_row(pen, r, x, ty, w)
				ty += 34.0
	else:
		y += float(_grid(_items)[2]) + 16.0 if not _items.is_empty() else 10.0
		var tx := str(_of("text", ""))
		if tx != "" and rows.is_empty():
			K.fit(pen, tx, size.x * 0.5, y, 22, size.x - 240.0, K.TXT_SUB, 1)
		for r: Array in rows:
			_row(pen, r, size.x * 0.5 - 260.0, y, 520.0)
			y += 40.0
	if _max > 1:
		_paint_qty(pen, _c)
	var note := _msg if _msg != "" else (str(_of("note", "")) if st == "ask" else "")
	if note != "":
		K.fit(pen, note, size.x * 0.5, _band.end.y - 58.0, 22, size.x - 200.0, K.GO, 1)


func _row(pen: HK.Pen, r: Array, x: float, y: float, w: float) -> void:
	K.flat(pen, str(r[0]), x, y, 21, K.TXT_SUB)
	if r.size() > 2:
		var tw := K.flat(pen, str(r[2]), x + w, y, 26, K.GO, 2)
		var ax := x + w - tw - 26.0
		pen.draw_polyline(PackedVector2Array([Vector2(ax - 5.0, y - 8.0), Vector2(ax + 4.0, y), Vector2(ax - 5.0, y + 8.0)]), K.TXT_SUB, 4.0)
		K.flat(pen, str(r[1]), ax - 22.0, y, 24, Color.WHITE, 2)
	else:
		K.flat(pen, str(r[1]), x + w, y, 24, Color.WHITE, 2)


func _paint_qty(pen: HK.Pen, c: Cell) -> void:
	var t := _track()
	var y := t.get_center().y
	var k := float(n - 1) / float(maxi(_max - 1, 1))
	pen.poly(Cap.rr(t, 999.0), K.WIRE)
	pen.poly(Cap.rr(Rect2(t.position, Vector2(maxf(t.size.x * k, t.size.y), t.size.y)), 999.0), VK.ACCENT)
	var th := Vector2(t.position.x + t.size.x * k, y)
	pen.circle(th, 22.0, Color.WHITE)
	pen.circle(th, 17.0, VK.ACCENT)
	for i in 2:
		var bc := Vector2(t.position.x - 58.0 if i == 0 else t.end.x + 58.0, y)
		var on := n > 1 if i == 0 else n < _max
		pen.circle(bc, 29.0, K.WIRE)
		pen.circle(bc, 27.0, K.BLACK)
		var ink := Color.WHITE if on else K.TXT_OFF
		pen.draw_line(bc - Vector2(10, 0), bc + Vector2(10, 0), ink, 5.0)
		if i == 1:
			pen.draw_line(bc - Vector2(0, 10), bc + Vector2(0, 10), ink, 5.0)
		c.hits.append(["n:-1" if i == 0 else "n:1", Rect2(bc - Vector2(36, 36), Vector2(72, 72))])
	c.hits.append(["slide", t.grow_individual(12.0, 26.0, 12.0, 26.0)])
	K.flat(pen, "%d" % n, t.end.x + 112.0, y, 34, Color.WHITE)
	var nw := K.width("%d" % n, 34)
	K.flat(pen, "／%d" % _max, t.end.x + 116.0 + nw, y + 3.0, 21, K.TXT_SUB)
	c.hits.append(["n:max", Rect2(t.end.x + 100.0, y - 34.0, 150.0, 68.0)])


## 按钮骑在条的下沿上
func _paint_foot(pen: HK.Pen, c: Cell) -> void:
	var y := _band.end.y
	if st == "done":
		_yes(pen, c, Rect2(size.x * 0.5 - 150.0, y - 38.0, 300.0, 76.0), "收下", "go", 0)
		return
	var no := why()
	var cost := _cost()
	var kind := str(_spec.get("kind", "hot"))
	var fix: Array = _of("fix", []) if no != "" else []
	var w := 340.0
	var x := size.x * 0.5 - (220.0 + 18.0 + w) * 0.5
	if st == "ask":
		K.btn(pen, Rect2(x, y - 34.0, 220.0, 68.0), "算了", 25, "line", _down == "no")
		c.hits.append(["no", Rect2(x - 4.0, y - 40.0, 228.0, 80.0)])
	else:
		x -= 119.0
	var r := Rect2(x + 238.0, y - 38.0, w, 76.0)
	if st == "wait":
		pen.poly(Cap.rr(r, 999.0), K.WIRE)
		pen.poly(Cap.rr(r.grow(-2.0), 999.0), K.BLACK)
		for i in 3:
			pen.circle(r.get_center() + Vector2(float(i - 1) * 30.0, 0.0), 7.0, [VK.ACCENT, K.HOT, K.GO][i])
		return
	if no != "" and not fix.is_empty():
		_yes(pen, c, r, str(fix[0]), "main", 0, "fix")
		return
	if no != "":
		pen.poly(Cap.rr(r, 999.0), K.WIRE)
		pen.poly(Cap.rr(r.grow(-2.0), 999.0), K.BLACK)
		K.fit(pen, no, r.get_center().x, r.get_center().y, 25, w - 30.0, K.HOT_L, 1)
		c.hits.append(["yes", r])
		return
	_yes(pen, c, r, str(_of("yes", "确定")), kind, cost)


func _yes(pen: HK.Pen, c: Cell, r: Rect2, s: String, kind: String, cost: int, id := "yes") -> void:
	var down := _down == id
	pen.poly(Transform2D(0.0, Vector2(5.0, 6.0)) * Cap.rr(r, 999.0), K.HOT if kind == "go" else K.GO)
	K.btn(pen, r, s if cost == 0 else "", 30, kind, down)
	var ink := Color.WHITE if kind == "main" else K.INK
	if cost != 0:
		var v := ("+" if cost < 0 else "") + VK.fmt_int(absi(cost))
		var a := K.width(s, 30)
		var b := K.width(v, 28)
		var x := r.get_center().x - (a + 18.0 + 38.0 + b) * 0.5
		K.flat(pen, s, x, r.get_center().y, 30, ink)
		pen.icon(MArt.icon(_coin()), Vector2(x + a + 18.0 + 17.0, r.get_center().y), 36.0)
		K.flat(pen, v, x + a + 18.0 + 38.0, r.get_center().y, 28, ink)
	c.hits.append([id, r.grow(6.0)])
