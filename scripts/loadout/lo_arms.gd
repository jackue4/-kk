extends "res://scripts/metro/mt_pane.gd"
## UI-01 备战 · 武器：拳 / 剑 / 魔法同一屏里翻（页签由 lo_page.gd 管，叫 show_tab）。
## 左边一整片武器自己的颜色，斜着压一把大武器，剑背后是正拿着的那道剑光，底下一条等级。
## 右边一张整纸：四招一排，选中那招的说明和数值一块，几级给什么一块，剑再多一块剑光。魔法没有四招，换成排好的那一串。
## 用户 2026-12-29：整体要圆角、柔和、简单，原来的斜坡、黑斜条、滚动大字、竖牌都去掉。
## 翻页：武器甩出去、新的甩进来，底色只换 modulate，右边一块块翻面，翻到最扁的那一刻才换内容和位置。故意不写 class_name。

const Moves := preload("res://scripts/loadout/lo_moves.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")

const IDS: Array[String] = ["fist", "sword", "fajue"]
## name = 说「剑 5 级」时怎么叫；ink = 写在这个颜色上的字
const LOOK := {
	"fist": {"name": "拳", "col": Color("f7691c"), "ink": K.INK},
	"sword": {"name": "剑", "col": Color("2f6bff"), "ink": Color.WHITE},
	"fajue": {"name": "魔法", "col": Color("8a42f2"), "ink": Color.WHITE},
}
const DIM := Color("4a5478")     # 还没开放的武器，左边用这个颜色
const PAPER := Color("dfe2e9")   # 右边那张纸，和校准页一个灰
const OFF := Color("d2d6e0")     # 还没学会的、还没给的
const WAY := Vector2(0.78, -0.63)    # 武器尖头朝哪儿，进场顺着它冲上来
const UP := Vector2(0.4, -1.0)       # 翻页：往右翻从上面落下来，往左翻从底下冲上来
const DOWN := Vector2(-1.0, 0.72)
const FLAT := Vector2(1.0, 0.004)
const LV_H := 108.0              # 等级条多高
const PAD := 32.0
const GAP := 16.0

var id := "fist"
var sel := {"fist": 0, "sword": 0, "fajue": 0}
var hand := ""
var plv := 1
var st := {}                     # 武器 → {open 开放没有, need 几级开放, lv, xp 这一级攒了多少}
var skins: Array = []            # 有哪几套剑光
var worn := ""
var chain: Array = []            # 魔法排好的那一串
var dead := {}                   # 其中哪几格排了也没用
var _lw := 0.0                   # 左边那片颜色多宽，纸从这儿开始
var _wc := Vector2.ZERO          # 武器的中心
var _ws := 0.0
var _base: Cell
var _paper: Cell
var _arm := {}
var _glow: Cell                  # 剑背后那道剑光
var _sweep: Cell                 # 换剑光时刷的那一道
var _card: Cell
var _tiles: Array[Cell] = []
var _more: Cell
var _rail: Cell
var _skins: Cell
var _runs := {}                  # 每块上正在走的动作，接手前先停掉：进场没走完就翻页，不能两边抢着挪
var _tex := {}
var _touch := DisplayServer.is_touchscreen_available() or OS.get_cmdline_user_args().has("--touch")


func has_back() -> bool:
	return true


func keep() -> Dictionary:
	return {"id": id, "sel": sel}


func build(arg: Dictionary) -> void:
	id = str(arg.get("id", "fist"))
	if not IDS.has(id):
		id = "fist"
	sel = arg.get("sel", sel)
	_load()
	var w := roundf((size.x - inset * 2.0) * 0.4)
	_lw = w + inset
	var room := size.y - LV_H - 28.0
	# 尖头离顶上留一点，别像被切掉了；尾巴搭在等级条上
	_ws = minf(w * 0.97, room - 4.0)
	_wc = Vector2(_lw * 0.5 + inset * 0.3, room * 0.5 + 12.0)
	_base = add(_paint_base, Rect2(0.0, 0.0, _lw + K.SHEET, size.y))
	_base.modulate = _face()
	var box := Rect2(_wc - Vector2(_ws, _ws) * 0.5, Vector2(_ws, _ws))
	_glow = add(_paint_glow, box)
	_paper = add(func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		K.soft4(pen, Rect2(Vector2.ZERO, sz), PAPER, K.SHEET, 0.0, 0.0, K.SHEET), Rect2(_lw, 0.0, size.x - _lw, size.y))
	# 等级条垫在武器底下：武器的尾巴压着它的上沿
	_card = add(_paint_card, Rect2(inset + 28.0, size.y - LV_H - 28.0, w - 56.0, LV_H))
	_card.pivot_offset = _card.size * 0.5
	for k in IDS:
		var c := add(_paint_arm, box)
		c.at = k
		c.visible = k == id
		_arm[k] = c
	_sweep = add(_paint_sweep, box)
	_sweep.visible = false
	for i in 10 if id == "fajue" else 4:
		_tile(i)
	_more = add(_paint_more, Rect2())
	_rail = add(_paint_rail, Rect2())
	_skins = add(_paint_skins, Rect2())
	for c: Cell in _arm.values() + [_glow, _sweep]:
		c.pivot_offset = c.size * 0.5
	for c: Cell in _right():
		_lay(c)
	_warm.call_deferred()
	page.idle(func() -> void:
		for k in IDS:
			MArt.weapon(k))


func _tile(i: int) -> Cell:
	while _tiles.size() <= i:
		var c := Cell.new()
		c.paint = _paint_tile
		c.i = _tiles.size()
		c.visible = false
		add_child(c)
		if _more != null:
			move_child(c, _more.get_index())
		cells.append(c)
		_tiles.append(c)
	return _tiles[i]


func _right() -> Array:
	return _tiles + [_more, _rail, _skins]


# ---------------------------------------------------------------- 数据
func _load() -> void:
	hand = Profile.weapon()
	plv = Unl.lv()
	for w in IDS:
		var u := str(HeroDefs.weapon(w)["unl"])
		var s: Array = WX.state(w)
		st[w] = {"open": u == "" or Unl.has(u), "need": Unl.lv_of(u) if u != "" else 1, "lv": WxSk.lv(w), "xp": int(s[1])}
	worn = Ws.worn()
	skins = Ws.ORDER.filter(func(s: String) -> bool: return Ws.owned(s))
	chain = FjStore.chain()
	dead = FjDefs.compile(chain)["dead"]


func _open() -> bool:
	return bool(st[id]["open"])


func _lv() -> int:
	return int(st[id]["lv"])


func _face() -> Color:
	return LOOK[id]["col"] if _open() else DIM


func sync(_r: Dictionary) -> void:
	_load()
	_base.modulate = _face()
	_warm()
	for c: Cell in _arm.values() + [_glow, _card]:
		c.queue_redraw()
	for c: Cell in _right():
		_again(c)


func note() -> String:
	if not _open():
		return "先拿别的练着，到级就给你"
	return "拿哪把打怪，哪把就长经验" if WxSk.has_skills(id) else "从左往右放，一轮放完回头再来"


func actions() -> Array:
	if not _open():
		return []                # 几级开放写在左边那条上，底下不再说一遍
	var out: Array = [["", "正拿着", "off", 200] if hand == id else ["hold", "拿上", "line" if id == "fajue" else "go", 200]]
	if id == "fajue":
		out.push_front(["spell", "排魔法", "go", 220])
	return out


# ---------------------------------------------------------------- 摆位置
## 右边那张纸能放东西的地方
func _room() -> Rect2:
	var x := _lw + 40.0
	return Rect2(x, PAD, size.x - inset - 40.0 - x, size.y - PAD * 2.0)


## 右边一块该在哪儿；这把武器用不着的藏起来
func _lay(c: Cell) -> void:
	var a := _room()
	# 每块多高，按 640 高算，多出来的一起撑开：四招、说明、路线、剑光；魔法是一格、说明
	var hs: Array = {"fist": [204.0, 220.0, 184.0, 0.0], "sword": [150.0, 190.0, 128.0, 124.0], "fajue": [206.0, 196.0, 0.0, 0.0]}[id]
	var n := 3.0 if id == "sword" else 2.0
	var k := (a.size.y - GAP * n) / (640.0 - GAP * n)
	var r := Rect2()
	if c.i >= 0:
		var cols := 5 if id == "fajue" else 4
		var w := (a.size.x - GAP * float(cols - 1)) / float(cols)
		if c.i < (10 if id == "fajue" else 4):
			r = Rect2(a.position + Vector2((w + GAP) * float(c.i % cols), (float(hs[0]) * k + GAP) * float(c.i / cols)), Vector2(w, float(hs[0]) * k))
	else:
		var at_ := [_more, _rail, _skins].find(c) + 1
		var y := (float(hs[0]) * k + GAP) * (2.0 if id == "fajue" else 1.0)
		for j in range(1, at_):
			y += float(hs[j]) * k + GAP
		r = Rect2(a.position + Vector2(0.0, y), Vector2(a.size.x, float(hs[at_]) * k))
	c.at = id
	c.visible = r.size.x > 1.0 and r.size.y > 1.0
	if not c.visible:
		return
	c.position = r.position
	c.home = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	c.pose()


## 重画右边一块。翻页时还没翻过来的不画：内容要等它压到最扁才换
func _again(c: Cell) -> void:
	if c.at == id:
		c.queue_redraw()


# ---------------------------------------------------------------- 动
## 颜色从左、纸从右合上，武器顺着尖头冲上来，等级条顶上来，右边一块接一块推进来
func enter(_dir: int, wait := 0.0) -> void:
	var far := size.x - _lw
	M.from(_base, Vector2(-_base.size.x, 0.0), 0.2, wait)
	M.from(_paper, Vector2(far, 0.0), 0.22, wait + 0.02)
	var w: Cell = _arm[id]
	w.turn = -0.5
	var t := M.from(w, -WAY * size.y, 0.36, wait + 0.08, true)
	t.parallel().tween_property(w, "turn", 0.0, 0.34).set_delay(wait + 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_runs[w] = [t]
	M.show(_glow, 0.12, wait + 0.34)
	_runs[_card] = [M.from(_card, Vector2(0.0, LV_H + 40.0), 0.26, wait + 0.12)]
	var n := 0
	for c: Cell in _tiles:
		if c.visible:
			_runs[c] = [M.from(c, Vector2(far, 0.0), 0.26, wait + 0.08 + (0.014 if id == "fajue" else 0.035) * float(n))]
			n += 1
	n = 0
	for c: Cell in [_more, _rail, _skins]:
		if c.visible:
			_runs[c] = [M.from(c, Vector2(far, 0.0), 0.26, wait + 0.2 + 0.04 * float(n))]
			n += 1


func hit_t() -> float:
	return 0.24


## 页签换到另一把
func show_tab(to: String) -> void:
	if to == id or not IDS.has(to):
		return
	var dir := 1.0 if IDS.find(to) > IDS.find(id) else -1.0
	var out: Cell = _arm[id]
	id = to
	_warm()
	M.tw(_base).tween_property(_base, "modulate", _face(), 0.14)
	for w in IDS:
		if w != id and _arm[w] != out:
			(_arm[w] as Cell).visible = false
	var t := _go(out)
	t.tween_property(out, "slip", (DOWN if dir > 0.0 else UP) * _ws * 1.2, 0.15).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	t.parallel().tween_property(out, "turn", -dir * 1.1, 0.15).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void: out.visible = false)
	var in_: Cell = _arm[id]
	in_.visible = true
	in_.zoom = Vector2.ONE
	in_.slip = (UP if dir > 0.0 else DOWN) * _ws * 1.1
	in_.turn = dir * 1.2
	t = _go(in_)
	t.tween_interval(0.07)
	t.tween_property(in_, "slip", Vector2.ZERO, 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	t.parallel().tween_property(in_, "turn", 0.0, 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_sweep.visible = false
	_glow.queue_redraw()
	_glow.modulate.a = 0.0
	M.show(_glow, 0.1, 0.32)
	_flip(_card, 0.02)
	if id == "fajue":
		_tile(9)
	# 这把用不着的先收走，别压在新来的上面
	for c in _tiles:
		_flip(c, 0.018 * float(c.i) if id == "fajue" else (0.035 * float(c.i) if c.i < 4 else 0.0))
	_flip(_more, 0.1)
	_flip(_rail, 0.0 if id == "fajue" else 0.14)
	_flip(_skins, 0.18 if id == "sword" else 0.0)


func _go(c: Cell) -> Tween:
	for t: Tween in _runs.get(c, []):
		t.kill()
	_runs[c] = [M.tw(c)]
	return _runs[c][0]


## 压扁、换内容、弹开。本来就藏着的直接从扁的开始
func _flip(c: Cell, wait: float) -> void:
	var t := _go(c)
	var left := c != _card
	t.tween_interval(maxf(wait, 0.001))
	if c.visible:
		t.tween_property(c, "zoom", FLAT, 0.08).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		if left:
			_lay(c)
		c.slip = Vector2.ZERO    # 进场推到一半就翻页的，在这儿归位
		c.zoom = FLAT
		c.queue_redraw())
	t.tween_property(c, "zoom", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


# ---------------------------------------------------------------- 点
func tap(what: String, _p: Vector2) -> bool:
	if what.begins_with("m:"):
		_pick(int(what.trim_prefix("m:")))
	elif what.begins_with("skin:"):
		var s := what.trim_prefix("skin:")
		if s != worn:
			page.run("wear_skin", [s], func(_r: Dictionary) -> void: _wore())
	elif what == "to_shop":
		page.to_shop("blade")
	elif what == "spell":
		page.leave_to("fajue")
	elif what == "hold":
		var w := id
		page.run("weapon", [w], func(_r: Dictionary) -> void:
			Sfx.play("ui_equip", -6.0)
			if w == id:
				page.burst(page.at_of(_wc), 0.0, [K.GO, _face(), Color.WHITE])
				_kick_arm())
	else:
		return false
	return true


func _pick(i: int) -> void:
	# at 对不上 = 点在还没翻过来的旧块上
	if i == int(sel[id]) or _tiles[i].at != id:
		return
	Sfx.play("ui_click", -10.0)
	var was := int(sel[id])
	sel[id] = i
	_again(_tiles[was])
	for c: Cell in [_tiles[i], _more]:
		c.queue_redraw()
		var t := _go(c)
		c.slip = Vector2.ZERO
		c.zoom = Vector2(1.06, 0.92) if c != _more else Vector2(0.985, 0.92)
		t.tween_property(c, "zoom", Vector2.ONE, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 武器往前一顶
func _kick_arm() -> void:
	var c: Cell = _arm[id]
	var t := _go(c)
	c.turn = 0.0
	c.slip = WAY * 46.0
	c.zoom = Vector2(1.1, 1.1)
	t.tween_property(c, "slip", Vector2.ZERO, 0.36).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	t.parallel().tween_property(c, "zoom", Vector2.ONE, 0.36).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 换好剑光：大图上刷一道
func _wore() -> void:
	Sfx.play("swing", -8.0)
	if id != "sword":
		return
	_sweep.queue_redraw()
	var t := _go(_sweep)
	_sweep.visible = true
	_sweep.modulate.a = 1.0
	_sweep.turn = -1.9
	_sweep.zoom = Vector2(0.9, 0.9)
	t.tween_property(_sweep, "turn", 0.5, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	t.parallel().tween_property(_sweep, "zoom", Vector2(1.3, 1.3), 0.3).set_ease(Tween.EASE_OUT)
	t.tween_property(_sweep, "modulate:a", 0.0, 0.16)
	t.tween_callback(func() -> void: _sweep.visible = false)
	_glow.modulate.a = 0.0
	M.show(_glow, 0.14, 0.24)
	_kick_arm()
	page.burst(page.at_of(_wc), 0.06, [Ws.SKINS[worn]["col"], Ws.SKINS[worn]["hi"], Color.WHITE])


## 按下、松开、鼠标移上去：只重画那一块
func hover(what: String) -> void:
	if what.begins_with("m:") and int(what.trim_prefix("m:")) < _tiles.size():
		_again(_tiles[int(what.trim_prefix("m:"))])
	elif what.begins_with("skin:") or what == "to_shop":
		_again(_skins)


# ---------------------------------------------------------------- 图
## 这一把要用、手里还没有的小图，排队一张张读，读齐了重画
func _warm() -> void:
	if not is_inside_tree():
		return
	var want: Array = []
	if id == "sword":
		want = skins.map(_skin_path)
	elif id == "fajue":
		want = chain.filter(func(s: String) -> bool: return s != "").map(_spell_path)
	var n := 0
	for p: String in want:
		if not _tex.has(p):
			_tex[p] = null
			n += 1
			page.late(func() -> void: _tex[p] = load(p) as Texture2D if ResourceLoader.exists(p) else null)
	if n > 0:
		page.late(func() -> void:
			_glow.queue_redraw()
			for c: Cell in _right():
				_again(c))


static func _skin_path(s: String) -> String:
	return "res://assets/weapon_skin/%s.webp" % s


static func _spell_path(s: String) -> String:
	return "res://assets/fajue/drops/%s.png" % s


# ---------------------------------------------------------------- 画：左边
## 一整片颜色，角上压一点网点。画成白的，颜色靠 modulate，换武器时不用重画
func _paint_base(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	K.box(pen, r, Color.WHITE, Color(0.88, 0.88, 0.9))
	var hd := sz.x * 0.9
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), r, Color(0, 0, 0, 0.08))


func _paint_arm(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var tex := MArt.weapon(c.at)
	pen.icon(tex, sz * 0.5 + Vector2(0.02, 0.026) * sz.x, sz.x, Color(K.BLACK, 0.24))
	pen.icon(tex, sz * 0.5, sz.x, Color.WHITE if bool(st[c.at]["open"]) else Color(0.16, 0.19, 0.33))


func _paint_glow(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if id == "sword" and _open():
		pen.icon(_tex.get(_skin_path(worn)), sz * Vector2(0.44, 0.5), sz.x * 1.12)


func _paint_sweep(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	pen.icon(_tex.get(_skin_path(worn)), sz * 0.5, sz.x * 1.1)


## 等级：几级、哪一阶、还差多少
func _paint_card(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.BLACK, 22.0)
	var y := sz.y * 0.5
	if not _open():
		var o := Vector2(60.0, y)
		pen.circle(o, 32.0, K.PANEL)
		K.icon(pen, "lock", o, 36.0, Color.WHITE, K.PANEL)
		K.flat(pen, "%d 级开放" % int(st[id]["need"]), 112.0, y - 16.0, 34)
		K.flat(pen, "你现在 %d 级" % plv, 112.0, y + 24.0, 22, K.TXT_SUB)
		return
	if not WxSk.has_skills(id):
		# 魔法的武器等级什么都不加，不写等级，写开了几格
		var n := chain.size()
		var tx := str(n)
		var at := 30.0 + pen.text(VK.big(Cap.font(), tx), tx, 30.0, y - 2.0, 80, Color.WHITE) + 10.0
		at += K.flat(pen, "格能排", at, y + 20.0, 26) + 30.0
		K.fit(pen, "%d 级再开一格" % _slot_lv(n) if n < FjDefs.SLOT_MAX else "全开了", sz.x - 32.0, y + 20.0, 22, sz.x - 32.0 - at, K.TXT_SUB, 2)
		return
	var l := _lv()
	var top := l >= WX.MAX_LV
	var ns := str(l)
	var x := 30.0
	x += pen.text(VK.big(Cap.font(), ns), ns, x, y - 2.0, 80, Color.WHITE) + 8.0
	x += K.flat(pen, "级", x, y + 22.0, 26) + 30.0
	var right := sz.x - 32.0
	var need := WX.need(l)
	var xp := mini(int(st[id]["xp"]), need)
	K.flat(pen, WxSk.stage_name(l), x, y - 18.0, 26)
	K.flat(pen, "练满了" if top else "再攒 %s 升级" % VK.fmt_int(need - xp), right, y - 17.0, 21, K.TXT_SUB, 2)
	var bar := Rect2(x, y + 12.0, right - x, 16.0)
	pen.poly(Cap.rr(bar, 8.0), Color("2a3050"))
	pen.poly(Cap.rr(Rect2(bar.position, Vector2(maxf(bar.size.x * (1.0 if top else float(xp) / float(need)), 16.0), 16.0)), 8.0), K.ACC)


# ---------------------------------------------------------------- 画：右边
## 选中的那块：黄圈，底下错开一版橙
func _ring(pen: HK.Pen, r: Rect2, rad := K.SOFT) -> void:
	K.soft(pen, Rect2(r.position + Vector2(-3.0, -3.0), r.size + Vector2(10.0, 11.0)), K.HOT, rad + 5.0)
	K.soft(pen, r.grow(5.0), K.GO, rad + 5.0)


## 左上角的小牌：按哪个键、第几格
func _chip(pen: HK.Pen, s: String, face: Color) -> void:
	var r := Rect2(12.0, 12.0, maxf(K.width(s, 21) + 20.0, 34.0), 32.0)
	K.soft(pen, r, face, 10.0)
	K.flat(pen, s, r.get_center().x, r.get_center().y, 21, K.INK, 1)


func _paint_tile(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	if id == "fajue":
		_paint_slot(pen, sz, c)
		return
	var i := c.i
	var what := "m:%d" % i
	var open := _open() and WxSk.slot_open(id, i)
	var on := i == int(sel[id])
	var face: Color = _face() if on else (K.PANEL if open else OFF)
	var ink: Color = (LOOK[id]["ink"] if _open() else Color.WHITE) if on else (Color.WHITE if open else K.INK_SUB)
	if not on and int(page.hot(what)) > 0:
		face = face.lightened(0.08) if open else face.darkened(0.05)
	var r := Rect2(Vector2.ZERO, sz)
	if on:
		_ring(pen, r)
	K.soft(pen, r, face)
	# 没学会的多一行：武器几级给（不是人的等级）
	var late := not open and (_open() or i > 0)
	var foot := 72.0 if late else 50.0
	var g := minf(sz.x * 0.5, sz.y - foot - 26.0)
	Moves.glyph(pen, id, i, Vector2(sz.x * 0.5, (sz.y - foot) * 0.5 + 8.0), g, Color.WHITE if on or open else K.GONE, face)
	K.fit(pen, WxSk.skill_name(id, i), sz.x * 0.5, sz.y - foot + 18.0, 26, sz.x - 20.0, ink, 1)
	if late:
		var s := "%s %d 级" % [LOOK[id]["name"], WxSk.unlock_lv(i)]
		var x := (sz.x - K.width(s, 21) - 24.0) * 0.5
		K.icon(pen, "lock", Vector2(x + 8.0, sz.y - 22.0), 18.0, ink, face)
		K.flat(pen, s, x + 24.0, sz.y - 22.0, 21, ink)
	_chip(pen, str(i + 1) if _touch else str(HeroDefs.skill(HeroDefs.weapon_hero(id), i).get("key", "")), K.HEAD if on or open else K.ROW_A)
	c.hits.append([what, r])


## 选中的那招：说明和数值在一块里
func _paint_more(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var i := int(sel[id])
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.HEAD)
	if id == "fajue":
		_paint_spell(pen, sz, i)
		return
	var at_ := WxSk.unlock_lv(i)
	_say(pen, sz, K.wrap(Moves.TEXT[id][i], 25, sz.x - 64.0, 3), Moves.stats(id, i, maxi(_lv(), at_)), "" if _lv() >= at_ else "按%s %d 级算" % [LOOK[id]["name"], at_])


## 上面几行话，下面一排数；tail 写在最后一行的右头
func _say(pen: HK.Pen, sz: Vector2, lines: PackedStringArray, stats: Array, tail := "") -> void:
	var foot := 0.0 if stats.is_empty() else minf(sz.y * 0.48, 100.0)
	var fs := 25 if foot > 0.0 else 27
	var mid := (sz.y - foot) * 0.5 + (6.0 if foot > 0.0 else 0.0)
	for n in lines.size():
		K.flat(pen, lines[n], 32.0, mid + (float(n) - float(lines.size() - 1) * 0.5) * float(fs) * 1.42, fs, K.INK)
	if tail != "":
		K.flat(pen, tail, sz.x - 32.0, mid + float(lines.size() - 1) * 0.5 * float(fs) * 1.42, 21, K.INK_SUB, 2)
	if stats.is_empty():
		return
	# 一列有多宽看它写了什么，列和列之间空一样多
	var y := sz.y - foot
	var ws := stats.map(func(e: Array) -> float: return maxf(K.width(str(e[0]), 21), K.width(str(e[1]), 30)))
	var all: float = ws.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	var gap := minf((sz.x - 64.0 - all) / maxf(float(stats.size() - 1), 1.0), 96.0)
	var x := 32.0
	for n in stats.size():
		K.flat(pen, str(stats[n][0]), x, y + foot * 0.26, 21, K.INK_SUB)
		K.flat(pen, str(stats[n][1]), x, y + foot * 0.63, 30, K.INK)
		x += float(ws[n]) + gap


## 路线：站点是级数，站名是给什么，蓝线走到现在。和左边的等级条一样是深色的：讲等级的都是深色
func _paint_rail(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.PANEL)
	var l := _lv()
	var big := sz.y > 170.0
	var y := sz.y * 0.55
	var x := 32.0 + K.flat(pen, "每升 1 级，四招多打 1%", 32.0, sz.y * 0.2, 22)
	if l > 1 and _open():
		K.flat(pen, "现在 +%d%%" % (l - 1), x + 24.0, sz.y * 0.2, 22, K.ACC_L)
	var n := WxSk.STAGES.size()
	var step := (sz.x - 30.0) / float(n)
	var xs := func(i: float) -> float: return 15.0 + step * (i + 0.5)
	var now := 0.0
	for i in n:
		var a := int(WxSk.STAGES[i]["lv"])
		var b := int(WxSk.STAGES[i + 1]["lv"]) if i + 1 < n else a + 1
		if l >= a:
			now = float(i) + minf(float(l - a) / float(b - a), 1.0) * (1.0 if i + 1 < n else 0.0)
	var x0 := float(xs.call(0.0))
	K.box(pen, Rect2(x0, y - 5.0, float(xs.call(float(n - 1))) - x0, 10.0), Color("2f3a68"))
	if _open():
		pen.poly(Cap.rr(Rect2(x0, y - 5.0, float(xs.call(now)) - x0 + 5.0, 10.0), 5.0), K.ACC)
	var rad := 25.0 if big else 21.0
	for i in n:
		var s: Dictionary = WxSk.STAGES[i]
		var done := _open() and l >= int(s["lv"])
		var o := Vector2(float(xs.call(float(i))), y)
		pen.circle(o, rad, K.ACC if done else Color("2f3a68"))
		K.flat(pen, str(s["lv"]), o.x, o.y, 25 if big else 22, Color.WHITE if done else Color("a9b4d6"), 1)
		var what := WxSk.skill_name(id, int(s["slot"])) if s.has("slot") else str(s["perk"]).replace("四招", "").replace("时长", "")
		K.fit(pen, what, o.x, y + (sz.y - y) * 0.64, 21, step - 8.0, Color.WHITE if done else Color("a9b4d6"), 1)


func _paint_skins(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.HEAD)
	K.flat(pen, "剑光", 32.0, sz.y * 0.5, 26, K.INK)
	var x := 112.0
	var end := sz.x - 20.0
	if skins.size() < Ws.ORDER.size() and Unl.has("shop"):
		# 没集齐才有；商店没开就先不提
		var q := Rect2(sz.x - 24.0 - 158.0, sz.y * 0.5 - 31.0, 158.0, 62.0)
		pen.poly(Cap.rr(q, 999.0), K.PALE if int(page.hot("to_shop")) < 2 else K.PALE.darkened(0.1))
		K.icon(pen, "cart", Vector2(q.position.x + 40.0, q.get_center().y), 34.0, K.HOT, K.PALE)
		K.flat(pen, "去商店", q.position.x + 64.0, q.get_center().y, 24, K.INK)
		c.hits.append(["to_shop", q.grow(10.0)])
		end = q.position.x - 18.0
	var step := minf((end - x) / float(skins.size()), 116.0)
	var s := minf(step - 16.0, sz.y - 58.0)
	var top := (sz.y - s - 34.0) * 0.5      # 图和名字当成一块，上下居中
	for i in skins.size():
		var k: String = skins[i]
		var row: Dictionary = Ws.SKINS[k]
		var on := k == worn
		var o := Vector2(x + step * (float(i) + 0.5), top + s * 0.5)
		var r := Rect2(o - Vector2(s, s) * 0.5, Vector2(s, s))
		if on:
			_ring(pen, r)
		var deep := (row["low"] as Color).lerp(K.BLACK, 0.45)
		K.soft(pen, r, deep)
		pen.radial(o, 0.5, s * 0.49, (row["low"] as Color).lerp(row["col"], 0.25), deep)
		pen.icon(_tex.get(_skin_path(k)), o, s * 0.94, Color.WHITE if int(page.hot("skin:" + k)) < 2 else Color(0.8, 0.8, 0.8))
		K.fit(pen, str(row["name"]), o.x, top + s + 23.0, 21, step - 4.0, K.INK if on else K.INK_SUB, 1)
		c.hits.append(["skin:" + k, Rect2(o.x - step * 0.5, 0.0, step, sz.y)])
		if on:
			pen.flush(c)
			K.check(pen, r.position + Vector2(s - 4.0, 4.0), 12.0, K.BLACK)


# ---------------------------------------------------------------- 画：魔法
## 排好的一格。十格都画出来，没到段位的写几级给
func _paint_slot(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var i := c.i
	var what := "m:%d" % i
	var got := i < chain.size()
	var s := str(chain[i]) if got else ""
	var on := i == int(sel[id])
	var face: Color = _face() if on else (K.PANEL if s != "" else (K.HEAD if got else OFF))
	if not on and int(page.hot(what)) > 0:
		face = face.lightened(0.08) if s != "" else face.darkened(0.04)
	var r := Rect2(Vector2.ZERO, sz)
	if on:
		_ring(pen, r)
	K.soft(pen, r, face)
	var o := Vector2(sz.x * 0.5, (sz.y - 48.0) * 0.5 + 10.0)
	var g := minf(sz.x * 0.72, sz.y - 70.0)
	var ink := Color.WHITE if on or s != "" else K.INK_SUB
	if s != "":
		pen.icon(_tex.get(_spell_path(s)), o, g * (1.06 if FjDefs.is_spell(s) else 0.86), Color(1, 1, 1, 0.45) if dead.has(i) else Color.WHITE)
	elif got:
		for d: Vector2 in [Vector2(17.0, 0.0), Vector2(0.0, 17.0)]:
			pen.draw_line(o - d, o + d, Color.WHITE if on else K.GONE, 7.0)
	else:
		K.icon(pen, "lock", o, 36.0, Color.WHITE if on else K.GONE, face)
	K.fit(pen, str(FjDefs.info(s)["name"]) if s != "" else ("空着" if got else "%d 级" % _slot_lv(i)), sz.x * 0.5, sz.y - 30.0, 24, sz.x - 14.0, ink, 1)
	_chip(pen, str(i + 1), K.HEAD if s != "" or on else K.ROW_A)
	c.hits.append([what, r])


## 第 i 格几级给：每升一个段位多一格
static func _slot_lv(i: int) -> int:
	for r in FjDefs.SLOTS.size():
		if int(FjDefs.SLOTS[r]) > i:
			return r * 10 + 1
	return 1


func _paint_spell(pen: HK.Pen, sz: Vector2, i: int) -> void:
	if i >= chain.size():
		_say(pen, sz, ["%d 级多给这一格，能再塞一张。" % _slot_lv(i)], [])
		return
	var s := str(chain[i])
	if s == "":
		_say(pen, sz, ["空着呢，去排一张进来。" if _open() else "这一格给你留着，%d 级来排。" % int(st[id]["need"])], [])
		return
	var tip := str(FjDefs.info(s)["tip"]) + "。"
	if FjDefs.is_mod(s):
		var to := i
		while to < chain.size() and not FjDefs.is_spell(str(chain[to])):
			to += 1
		tip += "\n" + ("右边没有能放的，这张白排了。" if dead.has(i) or to >= chain.size() else "加在第 %d 格的%s上。" % [to + 1, FjDefs.info(str(chain[to]))["name"]])
		_say(pen, sz, K.wrap(tip, 27, sz.x - 64.0, 3), [])
		return
	var mods: Array = []
	for j in range(i - 1, -1, -1):
		if FjDefs.is_spell(str(chain[j])):
			break
		if FjDefs.is_mod(str(chain[j])):
			mods.push_front(chain[j])
	var sp := FjDefs.spec_of(s, mods)
	_say(pen, sz, K.wrap(tip, 25, sz.x - 64.0, 3), [["一次几道", "%d 道" % int(sp["count"])],
			["每道", Moves._x(float(sp["dmg"]) * (1.0 + float(sp["dmg_add"])))], ["射程", Moves._m(float(sp["reach"]))], ["出手", "%.2f 秒" % float(sp["delay"])], ["耗能量", str(roundi(float(sp["mp"])))]])
