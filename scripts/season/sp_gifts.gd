extends "res://scripts/season/sp_kit.gd".Section
## SEASON-01 都市赠礼：深灰墙上一根蓝挂杆，六张吊卡从挂孔穿在杆上，选一张，每季一次。选中的那张底下写是什么，按钮在页面底边上（actions）。
## 进场：鸽子的蓝围巾往左一扫（sp_page.gd 的 _sweep），六张从右边散着滑过来，挤到一起，挂在杆上晃两下。
## 选中的黄框是单独一块，换一张时滑过去。
## 往季没选的也在这里补选。卡面来自内容包，没到时用一块纯色和传承图标顶着。故意不写 class_name。

const K := preload("res://scripts/season/sp_kit.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Art := preload("res://scripts/season/sp_art.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const ASPECT := 340.0 / 720.0     # 卡面宽比高
const GAP := 22.0
## 卡面里的位置，占整张的比例
const PLATE := Rect2(0.03, 0.865, 0.94, 0.12)
const TOY := Vector2(0.5, 0.62)
const HOLE := 0.055               # 挂孔的中心在卡高的几成
const CORNER := 0.17              # 卡面圆角占宽的几成
const HOLD := Color("4a5688")     # 卡面还没到时顶着的颜色，有名有姓的用各自卡面的主色
const HOLDS := {
	"jingang_fozhang": Color("fdc711"), "rongyan_bengquan": Color("b63214"), "zidian_shuangzhan": Color("b75cf3"),
	"tianyu_jianjue": Color("4aaefb"), "canghai_mingzhu": Color("016cef"), "yinhun_ling": Color("4ad7bd"),
	"chiji_xuechi": Color("d1234d"), "lihuo_hulu": Color("f97217"), "jinmang_poxie": Color("79c117"),
	"liuli_huti": Color("0262f1"), "xuantie_benleiquan": Color("6848c0"), "xukong_sheshi": Color("511488"),
	"youzhang_shihun": Color("bf20a6"), "zhenyue_shanyin": Color("8cbff2"), "baixiao_yufeng": Color("f8c48f"),
}

var s := {}
var season := 0                  # 正在选哪一季的
var _list: Array = []
var _sel := 0
var _bg: Cell
var _wall: TextureRect           # 墙上的暗印画，来自内容包
var _rail: Cell
var _cards: Array[Cell] = []
var _frame: Cell                 # 选中的黄框
var _frame_tw: Tween
var _info: Cell
var _wait_big := 0.0
var _loaded := 0
var _giving := false


func build(st: Dictionary) -> void:
	s = st
	_pick_season()
	var base := ColorRect.new()
	base.color = K.STAGE
	base.size = size
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	_wall = TextureRect.new()
	_wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_wall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_wall.size = size
	_wall.modulate.a = 0.0
	add_child(_wall)
	_bg = add(_paint_bg, Rect2(Vector2.ZERO, size))
	var w := minf((size.x - 130.0 - GAP * 5.0) / 6.0, (size.y - 226.0) * ASPECT)
	var h := w / ASPECT
	var x := (size.x - w * 6.0 - GAP * 5.0) * 0.5
	var top := 126.0 + (size.y - 226.0 - h) * 0.5
	# 黄框在挂杆底下，杆子不能被它盖断
	_frame = add(_paint_frame, Rect2(x, top, w, h))
	_frame.pivot_offset = Vector2(w * 0.5, h * HOLE)
	_rail = add(_paint_rail, Rect2(0.0, top + h * HOLE - 12.0, size.x, 24.0))
	# 右边的先画：色带从右往左扫，先露出来的是它们
	for i in 6:
		var c := Cell.new()
		c.paint = _paint_card
		c.position = Vector2(x + (w + GAP) * float(i), top)
		c.home = c.position
		c.size = Vector2(w, h)
		c.i = i
		c.pivot_offset = Vector2(w * 0.5, h * HOLE)
		add_child(c)
		_cards.append(c)
	for i in range(5, -1, -1):
		cells.append(_cards[i])
	var low := _cards[0].position.y + h
	_info = add(_paint_info, Rect2(0.0, low + 34.0, size.x, size.y - low - 28.0))
	# 回到这一栏时图都还在手里，直接摆上，不用再等一遍
	if bool(page.call("held", "mural")):
		_wall.texture = page.call("big", "mural")
		_wall.modulate.a = 1.0
	_have()
	_sel = maxi(_list.find_custom(func(g: Array) -> bool: return str(g[0]) == str(s["gift"])), 0) if season == int(s["s"]) else 0
	_place(false)


## 已经在手里的卡面有几张
func _have() -> void:
	_loaded = 0
	while _loaded < 6 and bool(page.call("held", _art(_loaded))):
		_loaded += 1


## 先补往季的，再选这一季的
func _pick_season() -> void:
	var old: Array = s["old"]
	season = int(old[0]) if not old.is_empty() else int(s["s"])
	_list = S.theme(season)["gifts"]


func taken() -> bool:
	return season == int(s["s"]) and str(s["gift"]) != ""


func can_take() -> bool:
	return season != int(s["s"]) or S.gift_open(s)


## 发出去了还没回来，或者回来了卡片还在动
func _busy() -> bool:
	return _giving or str(page.call("waiting")) == "gift"


func actions() -> Array:
	var out: Array = [["look", "看说明", "line"]]
	if taken():
		out.push_front(["", "这季选过了", "off"])
	elif can_take():
		var busy := _busy()
		out.push_front(["" if busy else "take", "拿货中" if busy else "就要它", "off" if busy else ("pay" if int(s["tier"]) == 0 else "go")])
	return out


func keep() -> int:
	return _sel


func take(i: int) -> void:
	(func() -> void:
		_sel = i
		_place(false)
		redraw()).call_deferred()


## 选中的那张往外一点、黄框滑过去；选过以后没选的变暗
func _place(anim := true) -> void:
	for i in _cards.size():
		var c := _cards[i]
		var mod := Color(0.42, 0.43, 0.47) if taken() and str(_list[i][0]) != str(s["gift"]) else Color.WHITE
		var k := Vector2(1.04, 1.04) if i == _sel else Vector2.ONE
		if not anim:
			c.zoom = k
			c.modulate = mod
			continue
		var tw := M.tw(c).set_parallel()
		tw.tween_property(c, "zoom", k, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(c, "modulate", mod, 0.16)
	var to := _cards[_sel]
	if _frame_tw != null:
		_frame_tw.kill()
	if not anim:
		_frame.position = to.home
		_frame.zoom = to.zoom
		return
	_frame_tw = M.tw(_frame).set_parallel()
	_frame_tw.tween_property(_frame, "position", to.home, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
	_frame_tw.tween_property(_frame, "zoom", Vector2(1.04, 1.04), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	# 换到的那张晃一下
	to.turn = 0.05
	M.tw(to).tween_property(to, "turn", 0.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)


func enter(_dir: int, wait := 0.0) -> void:
	# 围巾扫到哪儿，那儿的卡得先画好。跟着动作的钟走，慢机器上也赶得上
	for e: Array in [[0.0, [_rail, _cards[2], _cards[3]]], [0.05, [_cards[4], _cards[1]]], [0.09, [_cards[5], _cards[0]]]]:
		M.after(self, wait + float(e[0]), func() -> void:
			for c: Cell in e[1]:
				page.call("paint_now", c))
	for i in _cards.size():
		var c := _cards[i]
		c.slip = Vector2(size.x * 0.42 + 150.0 * float(i), 0.0)
		c.turn = -0.15
		var go := M.tw(c)
		go.tween_property(c, "slip", Vector2.ZERO, 0.34).set_delay(wait + 0.04).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUINT)
		go.tween_property(c, "slip", Vector2(0.0, 5.0), 0.05)
		go.tween_property(c, "slip", Vector2.ZERO, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		# 停下来那一刻往前荡，来回两下
		var sw := M.tw(c)
		sw.tween_property(c, "turn", 0.085, 0.15).set_delay(wait + 0.12).set_trans(Tween.TRANS_SINE)
		sw.tween_property(c, "turn", -0.036, 0.12).set_trans(Tween.TRANS_SINE)
		sw.tween_property(c, "turn", 0.012, 0.1).set_trans(Tween.TRANS_SINE)
		sw.tween_property(c, "turn", 0.0, 0.08).set_trans(Tween.TRANS_SINE)
	M.from(_bg, Vector2(150.0, 0.0), 0.22, wait + 0.12)
	M.show(_frame, 0.05, wait + 0.4)
	_frame.zoom = Vector2(1.16, 1.16)
	M.tw(_frame).tween_property(_frame, "zoom", Vector2(1.04, 1.04), 0.18).set_delay(wait + 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	M.show(_info, 0.1, wait + 0.33)
	M.from(_info, Vector2(0.0, 22.0), 0.16, wait + 0.33)


func _process(dt: float) -> void:
	# 大图一帧取一张
	if _loaded >= 6 or not bool(page.call("pack_ready")):
		return
	_wait_big += dt
	if _wait_big < 0.6 and not bool(page.call("held", _art(_loaded) if _loaded > 0 else "mural")):
		return
	if _wall.texture == null and _loaded == 0 and not _wall.has_meta("asked"):
		_wall.set_meta("asked", true)
		_wall.texture = page.call("big", "mural")
		_wall.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(_wall, "modulate:a", 1.0, 0.35)
		return
	_tex(_loaded)
	_loaded += 1
	_cards[_loaded - 1].queue_redraw()


func _art(i: int) -> String:
	return "card_" + str(_list[i][0])


func _tex(i: int) -> Texture2D:
	return page.call("big", _art(i))


func busy(key: String) -> void:
	if key == "gift":
		redraw()


## 按下和划过都不改样子
func hover() -> void:
	pass


func sync(_old: Dictionary) -> void:
	# 赠礼的回执还在路上，等卡片动完再换样子
	if _busy():
		return
	s = S.state()
	var was := season
	_pick_season()
	if season != was:
		# 往季的补完了，换成这一季的六张：图接着一张张取
		_sel = 0
		_have()
	_place()
	redraw()


func tap(id: String, _at: Vector2) -> bool:
	if id.begins_with("card"):
		var i := int(id.trim_prefix("card"))
		if i != _sel:
			_sel = i
			Sfx.play("ui_click", -8.0)
			_place()
			_info.queue_redraw()
			_info.modulate.a = 0.0
			M.tw(_info).tween_property(_info, "modulate:a", 1.0, 0.16)
	elif id == "take":
		if not bool(page.call("lobby")):
			page.call("deny", "IN_RAID")
		elif can_take() and not taken() and not _busy():
			page.call("pop_gift", season, _list[_sel])
	elif id == "look":
		page.call("pop_item", ["skill", str(_list[_sel][0]), int(_list[_sel][1])], str(Txt.GIFT_LINE.get(str(_list[_sel][0]), "")))
	else:
		return false
	return true


## 确认后：选中的那张往前一跳，别的退下去。「到手」由页面报，这一栏中途没了也不耽误
func give(id: String) -> void:
	var i := _list.find_custom(func(g: Array) -> bool: return str(g[0]) == id)
	if i < 0:
		sync({})
		return
	_giving = true
	for c: Cell in _cards:
		var tw := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		if c.i != i:
			tw.tween_property(c, "modulate", Color(0.42, 0.43, 0.47), 0.2)
			continue
		Sfx.play("ui_confirm", -7.0)
		page.call("burst", page.get("_sec_at").position + c.home + c.size * 0.5, 0.1)
		c.self_modulate = Color(1.9, 1.8, 1.2)
		M.tw(c).tween_property(c, "self_modulate", Color.WHITE, 0.4)
		tw.tween_property(c, "zoom", Vector2(0.94, 0.94), 0.08)
		tw.tween_property(c, "zoom", Vector2(1.09, 1.09), 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_interval(0.3)
		tw.tween_callback(func() -> void:
			_giving = false
			sync({})
			page.call("redraw_bars"))


# ====================================================================
# 画
# ====================================================================

func _paint_bg(pen: HK.Pen, _sz: Vector2, _c: Cell) -> void:
	var x := _cards[0].home.x if not _cards.is_empty() else 65.0
	var old := season != int(s["s"])
	K.flat(pen, "%s的还没挑" % Txt.season(season) if old else "六选一，每季一次", x, 40.0, 32, K.WARN if old else Color.WHITE, 0, Cap.slant())
	var line := "拿了不能换，看准再按。"
	if taken():
		line = "这季的已经拿走，下一季上新货。"
	elif not can_take():
		line = "解锁都市计划就能挑一张带走，拿了不能换。"
	K.flat(pen, line, x, 80.0, 20, Color("a9b4d6"))


## 挂杆：从左到右一根，挂孔里透得见；头尾两颗黄挡头
func _paint_rail(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(0.0, 8.0, sz.x, 8.0), VK.ACCENT)
	K.box(pen, Rect2(0.0, 8.0, sz.x, 2.0), Color(1, 1, 1, 0.45))
	for x: float in [_cards[0].home.x - 26.0, _cards[5].home.x + _cards[5].size.x + 26.0]:
		pen.circle(Vector2(x, 12.0), 11.0, K.STAGE)
		pen.circle(Vector2(x, 12.0), 8.5, K.GO)


func _paint_frame(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var rad := sz.x * CORNER
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz).grow(11.0), rad + 11.0), K.GO)
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz).grow(5.0), rad + 5.0), K.STAGE)


func _paint_card(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var row: Array = _list[c.i]
	var id := str(row[0])
	var tier := Inh.tier_of(id)
	var r := Rect2(Vector2.ZERO, sz)
	var t: Texture2D = _tex(c.i) if _loaded > c.i else null
	var rad := sz.x * CORNER
	if t != null:
		pen.draw_texture_rect(t, r, false)
	else:
		pen.poly(Cap.rr(r, rad), HOLDS.get(id, HOLD))
		if _loaded > c.i or not bool(page.call("pack_ready")):
			pen.icon(Art.tex(["skill", id, 1]), TOY * sz, sz.x * 0.66)      # 图没下来，或者压根没有
	pen.flush(c)
	# 白牌子上：哪一阶、叫什么
	var p := Rect2(PLATE.position * sz, PLATE.size * sz)
	if t == null:
		pen.poly(Cap.rr(p, 14.0), K.HEAD)
	var b := Rect2(p.position + Vector2(9.0, 9.0), Vector2(p.size.y - 18.0, p.size.y - 18.0))
	# 哪一阶：越高越暖
	pen.poly(Cap.rr(b, 9.0), [K.BLACK, K.BLACK, VK.ACCENT, K.HOT, K.GO][clampi(tier, 0, 4)])
	K.flat(pen, Inh.tier_name(tier).left(1), b.get_center().x, b.get_center().y, 21, Color.WHITE if tier < 3 else K.INK, 1)
	K.fit(pen, Inh.name_of(id), (b.end.x + p.end.x) * 0.5 - 1.0, p.get_center().y, 25, p.end.x - b.end.x - 18.0, K.INK, 1)
	K.tag(pen, Vector2(sz.x * 0.5, p.position.y - 8.0), "%d 份" % int(row[1]), 17)
	if taken() and id == str(s["gift"]):
		K.check(pen, Vector2(sz.x - 20.0, 20.0), 20.0)
	c.hits.append(["card%d" % c.i, r])


## 选中的是什么
func _paint_info(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var row: Array = _list[_sel]
	var id := str(row[0])
	var tier := Inh.tier_of(id)
	var joke := str(Txt.GIFT_LINE.get(id, ""))
	# 付钱、六选一之前要让人知道这一阶现在能不能用
	var shut := not S.Unl.tier_open(tier) and not taken()
	var line := "现在还用不了：" + S.Unl.tier_lock_text(tier) if shut else "%s传承，你现在有 %d 份" % [Inh.tier_name(tier), Store.cnt(id)]
	# 跟着选中的那张走；靠边的那张放不下，就和卡片那排的边对齐
	var w := maxf(K.width(joke, 22), K.width(line, 19) + (25.0 if shut else 0.0)) * 0.5
	var edge := _cards[0].home.x
	var mid := _cards[_sel].position.x + _cards[_sel].size.x * 0.5
	var al := 0 if mid - w < edge else (2 if mid + w > sz.x - edge else 1)
	var x: float = [edge, mid, sz.x - edge][al]
	K.flat(pen, joke, x, 14.0, 22, Color.WHITE, al)
	if not shut:
		K.flat(pen, line, x, 44.0, 19, Color("a9b4d6"), al)
		return
	# 锁在字前面，连字一起对齐
	var tw := K.width(line, 19)
	var left: float = [x, x - (tw + 25.0) * 0.5, x - tw - 25.0][al]
	K.icon(pen, "lock", Vector2(left + 9.0, 43.0), 18.0, Color("e3e5ea"), K.STAGE)
	K.flat(pen, line, left + 25.0, 44.0, 19, Color("e3e5ea"))
