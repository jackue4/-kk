extends "res://scripts/season/sp_kit.gd".Section
## SEASON-01 等级回馈：横着拖的 60 列，紧挨着平铺，上面是级数，上排普通档、下排进阶档，最后一列是满级后的补给箱。
## 只建看得见的几列来回用，拖动只挪位置，换到新的一级才重画那一列。右边钉着下一个大奖。
## 颜色：大奖那列和进阶档的牌子是橙的（进阶档那排没解锁时是浅橙，解锁了变浅蓝），能领的按钮是黄的，当前这一级的头是蓝的，别的都是灰阶。
## 进场：大奖那列当车头从牌子后头冲到最右边，身后拉一排橙车厢，到头以后从左到右一节节开门（只挪位置和改变换，不重画）。故意不写 class_name。

const K := preload("res://scripts/season/sp_kit.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Art := preload("res://scripts/season/sp_art.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const STEP := 156.0               # 一列多宽
const SIDE := 156.0               # 左边写档名的那列
const PIN := 188.0                # 右边钉住的大奖，16:9 上正好剩六列整
const HEAD_H := 168.0
const LABEL := 66.0               # 鸽子底下写档名的黑条
const FREE_K := 0.38              # 普通档占剩下的几成高
const COLS := 61
## 底纹：普通档一列一个字，连起来是「超能学院」；进阶档是圈里的图案
const SEALS: Array[String] = ["s0", "s1", "s2", "s3"]
const MARKS: Array[String] = ["fist", "feather", "sword", "star"]

var s := {}
var _fy := 0.0                   # 两排各从哪儿起、多高
var _fh := 0.0
var _py := 0.0
var _ph := 0.0
var _bed: ColorRect              # 车厢底下的轨道
var _strip: Control              # 一直铺到页边，钉住的那列盖在它上面
var _open := 0.0                 # 没被钉住那列盖着的宽度
var _cols: Array[Cell] = []
var _pin: Cell
var _pin_tw: Tween
var _pinned := true
var _bird: Array[TextureRect] = []
var _side: Cell
var _arrow: Cell
var _x := 0.0
var _v := 0.0                    # 松手后的惯性，单位每秒
var _goal := -1.0                # 滚到这里；小于 0 是没有
var _mile := 10
var _chip := ""                  # 左上角现在是哪颗按钮
var _ends := Vector2i(-1, -1)    # 两头还有没有
var _t := 0.0
var _late: Array[Cell] = []      # 不在 cells 里、也要排队画的
var _run := 0.0                  # 大奖那列要从多远冲过来
var _nose: ColorRect             # 车头前面那道黄
var _star: Cell
var _disc: Cell                  # 进阶档鸽子身后那块
var _sq := Vector2.ONE           # 进阶档那只鸽子蹲一下、蹿一下


func build(st: Dictionary) -> void:
	s = st
	_fy = HEAD_H
	_fh = roundf((size.y - HEAD_H) * FREE_K)
	_py = _fy + _fh
	_ph = size.y - _py
	var pin := PIN + float(page.call("inset"))
	_strip = Control.new()
	_strip.clip_contents = true
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.position = Vector2(SIDE, 0.0)
	_strip.size = Vector2(size.x - SIDE, size.y)
	_open = _strip.size.x - pin
	_bed = M.veil(self, Rect2(_strip.position, _strip.size), K.PANEL)
	add_child(_strip)
	for i in ceili(_strip.size.x / STEP) + 1:
		var c := add(_paint_col, Rect2(0.0, 0.0, STEP, size.y), _strip)
		var g := Cell.new()
		g.paint = _paint_take
		g.size = c.size
		c.add_child(g)
		c.pivot_offset = c.size * 0.5
		_cols.append(c)
	# 车是从档名那列后面开出来的，所以那列和两只鸽子盖在它上面
	_pin = add(_paint_pin, Rect2(size.x - pin, 0.0, pin, size.y))
	var tag := Cell.new()
	tag.size = Vector2(70.0, 32.0)
	tag.position = Vector2(18.0, 119.0)
	tag.pivot_offset = tag.size * 0.5
	tag.paint = func(p: HK.Pen, sz: Vector2, _c: Cell) -> void:
		p.poly(Cap.rr(Rect2(Vector2.ZERO, sz), 999.0), K.BLACK)
		K.flat(p, "大奖", sz.x * 0.5, sz.y * 0.5, 19, K.GO, 1)
	tag.turn = -0.1
	_star = Cell.new()
	_star.size = Vector2(36.0, 36.0)
	_star.position = Vector2(PIN - 52.0, 22.0)
	_star.paint = func(p: HK.Pen, sz: Vector2, _c: Cell) -> void: K.glow(p, sz * 0.5, 17.0, K.GO)
	for c: Cell in [tag, _star]:
		_pin.add_child(c)
	_birds()
	_side = add(_paint_side, Rect2(0.0, 0.0, SIDE, size.y))
	_arrow = add(_paint_arrow, Rect2(SIDE, 0.0, _open, size.y))
	_x = _start()
	_place()
	# 先露出来的先画
	cells.erase(_side)
	cells.erase(_pin)
	cells.push_front(_pin)
	cells.push_front(_side)


## 档名那列里的两只鸽子：普通档是灰的（出图时去的色），一整只；进阶档大一号，脸摆在正中
func _birds() -> void:
	for m: Array in [["pigeon_a", _fy, _fh - LABEL, 156.0, K.ROW_A, 0.5], ["pigeon_b", _py, _ph - LABEL, 214.0, K.HOT if int(s["tier"]) == 0 else VK.ACCENT, 0.7]]:
		var w := ColorRect.new()
		w.color = m[4]
		w.clip_contents = true
		w.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w.position = Vector2(0.0, m[1])
		w.size = Vector2(SIDE, m[2])
		add_child(w)
		if str(m[0]) == "pigeon_b":
			_gold(w)
		var t := TextureRect.new()
		if Art.has(m[0]):
			t.texture = Art.main(m[0])
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.size = Vector2(m[3], m[3])
		t.position = Vector2(SIDE * 0.5 - t.size.x * float(m[5]), maxf((float(m[2]) - t.size.y) * 0.5, 0.0) + 6.0)
		t.pivot_offset = Vector2(t.size.x * 0.5, t.size.y)
		w.add_child(t)
		_bird.append(t)
	if _bird[0].texture == null or _bird[1].texture == null:      # 解锁弹窗只读过其中一只
		page.call("late", front)


## 档名那列先备齐：开页时跟着牌子一起推进来，别空着两块底色。中途才读到图的，从底下蹦上来
func front() -> void:
	for i in 2:
		if _bird[i].texture == null:
			_bird[i].texture = Art.main(["pigeon_a", "pigeon_b"][i])
			if bool(page.get("_started")):
				M.from(_bird[i], Vector2(0.0, 40.0), 0.2)
	page.call("paint_now", _disc)
	page.call("paint_now", _side)


## 进阶档那块底上的东西：一片网点，鸽子身后一颗黄圆盘。画一次就不动了。没解锁是橙的，解锁了归你，变蓝
func _gold(w: Control) -> void:
	var c := Cell.new()
	c.size = w.size
	c.paint = func(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
		var d := sz.x * 1.9
		K.stamp(pen, "half", Rect2(sz.x - d, sz.y - d, d, d), Rect2(Vector2.ZERO, sz), Color(K.AMB, 0.8) if int(s["tier"]) == 0 else Color(1, 1, 1, 0.16))
		pen.flush(c)
		pen.circle(Vector2(sz.x * 0.5, sz.y * 0.5 + 2.0), 72.0, K.GO)
	w.add_child(c)
	_late.append(c)
	_disc = c


## 进场：发车。大奖那列当车头从档名后面冲出去，拉着一节节橙车厢；到头撞一下，黄火从左往右烧过去，格子露出来
func enter(_dir: int, wait := 0.0) -> void:
	_run = SIDE - _pin.size.x - _pin.position.x
	_pin.visible = true
	_pin.modulate.a = 1.0
	if _pin_tw != null:
		_pin_tw.kill()
	M.after(self, wait - 0.05, func() -> void:
		page.call("paint_now", _side)
		page.call("paint_now", _pin))
	_nose = M.veil(_pin, Rect2(_pin.size.x, 0.0, 12.0, size.y), K.GO)
	_ride(0.0)
	var ride := M.tw(self)
	ride.tween_method(_ride, 0.0, 0.36, 0.36).set_delay(wait)
	ride.tween_callback(_arrive)
	# 页面拐回来时少等一会儿，先画好的先掀
	var first := floori(_x / STEP)
	var n := maxi(ceili(_open / STEP), 2)
	for c in _cols:
		var k := c.i - first
		var at := wait + 0.19 + 0.14 * clampf(float(k) / float(n - 1), 0.0, 1.0)
		var v := M.veil(c, Rect2(Vector2.ZERO, c.size), K.HOT)
		v.pivot_offset.x = v.size.x
		var tw := M.tw(v)
		tw.tween_callback(func() -> void: page.call("paint_now", c)).set_delay(maxf(at - 0.03, 0.0))
		tw.tween_property(v, "modulate", K.GO, 0.05).set_delay(0.03)
		tw.tween_property(v, "scale:x", 0.0, 0.13).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(v.queue_free)
		# 领取按钮晚一步从底下弹上来
		var g := c.get_child(0) as Cell
		M.show(g, 0.06, at + 0.1)
		M.from(g, Vector2(0.0, 22.0), 0.18, at + 0.1, true)
	# 鸽子先一蹲，跟着车蹿出去
	var hop := M.tw(self)
	for e: Array in [[Vector2(1.1, 0.88), 0.06], [Vector2(0.93, 1.12), 0.09], [Vector2.ONE, 0.25]]:
		hop.tween_property(self, "_sq", e[0], e[1]).set_delay(wait if e[1] == 0.06 else 0.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK if e[1] > 0.2 else Tween.TRANS_QUAD)
	M.show(_arrow, 0.1, wait + 0.44)


## 开出去 t 秒时，车头、车厢、轨道各在哪儿
func _ride(t: float) -> void:
	var r := _run
	if t < 0.05:
		r += 18.0 * (1.0 - pow(1.0 - t / 0.05, 2.0))
	elif t < 0.27:
		r = lerpf(_run + 18.0, 14.0, M.oc((t - 0.05) / 0.22))
	else:
		r = 14.0 * (0.5 + 0.5 * cos(PI * clampf((t - 0.27) / 0.08, 0.0, 1.0)))
	var gap := 22.0 * smoothstep(0.05, 0.12, t) * (1.0 - smoothstep(0.23, 0.33, t))
	_pin.slip = Vector2(r, 0.0)
	_bed.size.x = maxf(_pin.position.x + r - SIDE + 2.0, 0.0)
	if is_instance_valid(_nose):
		_nose.size.x = 12.0 * minf(t / 0.05, 1.0) + 36.0 * smoothstep(0.05, 0.12, t) * (1.0 - smoothstep(0.12, 0.26, t))
	var last := floori(_x / STEP) + ceili(_open / STEP)
	for c in _cols:
		c.slip = Vector2(r - gap * float(last - c.i), 0.0)
		# 车头后面多出来的那两节先藏着
		c.modulate.a = 1.0 if c.position.x < _open - 2.0 or t >= 0.36 else 0.0


func _arrive() -> void:
	_ride(0.36)
	_bed.size.x = _strip.size.x
	if is_instance_valid(_nose):
		_nose.queue_free()
	_pinned = not _pinned
	_place()


## 刚解锁，回到这一栏时放一遍：档名那格从底下往上变蓝，进阶档一格格从橙里露出来
func lane() -> void:
	var w := _bird[1].get_parent() as Control
	var v := M.veil(w, Rect2(Vector2.ZERO, w.size), K.HOT)
	w.move_child(v, 1)
	M.tw(v).tween_property(v, "size:y", 0.0, 0.26).set_delay(0.06).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	var hop := M.tw(self)
	hop.tween_property(self, "_sq", Vector2(1.12, 0.86), 0.08).set_delay(0.16)
	hop.tween_property(self, "_sq", Vector2(0.92, 1.14), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	hop.tween_property(self, "_sq", Vector2.ONE, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	var first := floori(_x / STEP)
	for c in _cols:
		var at := 0.16 + 0.045 * float(c.i - first)
		M.flash(c, Rect2(0.0, _py, STEP, _ph), K.HOT, 0.3, at)
		var g := c.get_child(0) as Cell
		M.show(g, 0.06, at + 0.08)
		M.from(g, Vector2(0.0, 22.0), 0.2, at + 0.08, true)
	Sfx.play("ui_unlock", -9.0)


## 打开时停在哪：最早一格能领的，没有就停在当前等级
func _start() -> float:
	var i := int(s["lv"]) - 1
	for j in S.LEVELS:
		if S.cell(s, false, j) == S.READY or S.cell(s, true, j) == S.READY:
			i = j
			break
	return _clamp(float(maxi(i, 0) - 1) * STEP)


## 改窗口大小时滚动位置带过去
func keep() -> float:
	return _x


func take(x: float) -> void:
	(func() -> void:
		_x = _clamp(x)
		_place()).call_deferred()


func _clamp(x: float) -> float:
	return clampf(x, 0.0, maxf(float(COLS) * STEP - _strip.size.x + float(page.call("inset")), 0.0))


## 把几列摆到该在的地方；换了级的那列才重画
func _place() -> void:
	var n := _cols.size()
	var first := floori(_x / STEP)
	for k in n:
		var i := first + k
		var c := _cols[posmod(i, n)]
		c.visible = i < COLS and i >= 0
		c.position.x = float(i) * STEP - _x
		c.home = c.position
		if c.slip != Vector2.ZERO:
			c.pose()
		if c.i != i:
			c.i = i
			c.queue_redraw()
			(c.get_child(0) as Cell).queue_redraw()
	# 六十级那列自己露出来了，就不用再钉着一份
	var pin := float(S.LEVELS) * STEP - _x > _open + PIN * 0.5
	if pin != _pinned:
		_pinned = pin
		_arrow.queue_redraw()
		if _pin_tw != null:
			_pin_tw.kill()
		_pin.visible = true
		_pin_tw = _pin.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_pin_tw.tween_property(_pin, "modulate:a", 1.0 if pin else 0.0, 0.14)
		if not pin:
			_pin_tw.tween_callback(_pin.hide)
	var last := clampi(floori((_x + _open - STEP * 0.6) / STEP) + 1, 1, S.LEVELS)
	var m := clampi(ceili(float(last + 1) / 10.0) * 10, 10, S.LEVELS)
	if m != _mile:
		_mile = m
		_pin.queue_redraw()
	var chip := _chip_id()
	if chip != _chip:
		_chip = chip
		_side.queue_redraw()
	var ends := Vector2i(int(_x > 1.0), int(_x < _clamp(INF) - 1.0))
	if ends != _ends:
		_ends = ends
		_arrow.queue_redraw()


## 左上角：上季没领的；没有的话，当前等级滚出去了就给个回来的按钮
func _chip_id() -> String:
	if not (s["left"] as Dictionary).is_empty():
		return "left"
	var x := float(maxi(int(s["lv"]), 1) - 1) * STEP - _x
	return "here" if x < -STEP * 0.5 or x > _open - STEP * 0.5 else ""


func _process(dt: float) -> void:
	_t += dt
	# 两只鸽子站着喘气，错开半拍
	for i in _bird.size():
		var b := sin(_t * 2.1 + 1.7 * float(i))
		_bird[i].scale = Vector2(1.0 - 0.006 * b, 1.0 + 0.012 * b) * (_sq if i == 1 else Vector2.ONE)
	_star.modulate.a = 0.68 + 0.32 * sin(_t * 2.6)
	if _goal >= 0.0:
		_x = lerpf(_x, _goal, 1.0 - exp(-dt * 11.0))
		if absf(_x - _goal) < 0.6:
			_x = _goal
			_goal = -1.0
		_place()
	elif absf(_v) > 8.0:
		var to := _clamp(_x - _v * dt)
		if to == _x:
			_v = 0.0
		_x = to
		_v *= exp(-dt * 4.2)
		_place()


## 滑到那儿。太远的先跳到只差一屏的地方再滑，不然一路上每一列都要重画好几遍
func _glide(to: float) -> void:
	_v = 0.0
	_goal = to
	if absf(to - _x) > _open:
		_x = to - signf(to - _x) * _open
		_place()


func scroll_to(lv: int) -> void:
	_glide(_clamp(float(lv - 1) * STEP - _open * 0.5 + STEP * 0.5))


func home() -> void:
	_glide(_start())


func drag(p: Vector2, dx: float) -> bool:
	if not Rect2(_strip.position, _strip.size).has_point(p):
		return false
	_goal = -1.0
	_v = 0.0
	_x = _clamp(_x - dx)
	_place()
	return true


## 手指按上来就停住；连点箭头是往上加，不能停
func hold(p: Vector2, id: String) -> void:
	if Rect2(_strip.position, _strip.size).has_point(p) and not id in ["prev", "next"]:
		_v = 0.0
		_goal = -1.0


func drop(v: float) -> void:
	_v = clampf(v, -3200.0, 3200.0)


func wheel(d: float) -> void:
	_v = 0.0
	_goal = _clamp((_goal if _goal >= 0.0 else _x) + d * STEP * 3.0)


## 伸到两边底下的那截列点不着
func hit(p: Vector2) -> Array:
	var under := _pinned and p.x > _pin.position.x
	if Rect2(_strip.position, _strip.size).has_point(p) and not under:
		return super(p)
	for c: Cell in ([_pin] if under else [_side]):
		for q: Array in c.hits:
			if (q[1] as Rect2).has_point(p - c.position):
				return [str(q[0]), c.position + (q[1] as Rect2).get_center()]
	return ["", Vector2.ZERO]


func tap(id: String, at: Vector2) -> bool:
	if id.begins_with("d:"):
		var b := id.split(":")
		var plus := b[1].begins_with("p")
		var i := int(b[1].substr(1)) - 1
		var it: Array = S.rewards(s, plus, i)[int(b[2])]
		var st := S.cell(s, plus, i)
		var note := "%d 级领取" % (i + 1)
		if st == S.DONE:
			note = "已经领了"
		elif plus and int(s["tier"]) == 0:
			page.call("pop_item", it, note, true)
			return true
		page.call("pop_item", it, note)
	elif id.begins_with("to:"):
		Sfx.play("ui_click", -9.0)
		scroll_to(int(id.trim_prefix("to:")))
	elif id in ["prev", "next"]:
		Sfx.play("ui_click", -9.0)
		_v = 0.0
		_goal = _clamp((_goal if _goal >= 0.0 else _x) + (1.0 if id == "next" else -1.0) * floorf(_open / STEP - 1.0) * STEP)
	elif id == "here":
		Sfx.play("ui_click", -9.0)
		scroll_to(maxi(int(s["lv"]), 1))
	elif id == "boxinfo":
		page.call("pop_item", ["box", "", 1], "满级后每 %s 经验一箱" % VK.fmt_int(int(S.Rules.RULES["BOX"]["xp"])))
	elif id == "left" or id == "box" or id.left(1) in ["f", "p"]:
		page.call("ask", {"op": "claim", "at": id}, id, at)
	elif id == "unlock":
		page.call("open_shop")
	else:
		return false
	return true


func sync(old: Dictionary) -> void:
	var was := s if old.is_empty() else old
	s = S.state()
	# 刚领到或刚升到的，从左到右一列列弹：领走的那格黄一下，新开的那格橙一下。买了进阶档的等弹窗收了走 lane()
	var n := 0
	for k in _cols.size() if int(was["tier"]) == int(s["tier"]) else 0:
		var i := floori(_x / STEP) + k
		if i < 0 or i >= S.LEVELS:
			continue
		var c := _cols[posmod(i, _cols.size())]
		if c.i != i or (S.cell(was, false, i) == S.cell(s, false, i) and S.cell(was, true, i) == S.cell(s, true, i)):
			continue
		var at := 0.045 * float(n)
		for plus: bool in [false, true]:
			if S.cell(was, plus, i) != S.cell(s, plus, i):
				M.flash(c, Rect2(0.0, _py if plus else _fy, STEP, _ph if plus else _fh), K.GO if S.cell(s, plus, i) == S.DONE else K.HOT, 0.4, at)
		var tw := M.tw(c)
		# 往外鼓，盖在左右两列上面；往里缩的话边上会露黑缝
		_strip.move_child(c, -1)
		tw.tween_property(c, "zoom", Vector2(1.06, 1.06), 0.06).set_delay(at)
		tw.tween_property(c, "zoom", Vector2.ONE, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
		n += 1
	_chip = _chip_id()
	if int(was["tier"]) == 0 and int(s["tier"]) > 0:
		(_disc.get_parent() as ColorRect).color = VK.ACCENT
		_disc.queue_redraw()
	for c in _cols:
		if _changed(was, c.i):
			c.queue_redraw()
			(c.get_child(0) as Cell).queue_redraw()
	if _changed(was, _mile - 1):
		_pin.queue_redraw()
	_side.queue_redraw()


## 这一列和 was 比要不要重画：档位、两格的状态、是不是当前等级、补给箱有几箱
func _changed(was: Dictionary, i: int) -> bool:
	if int(was["tier"]) != int(s["tier"]):
		return true
	if i == S.LEVELS:
		return int(was["box"]) != int(s["box"])
	if i < 0 or i > S.LEVELS:
		return false
	var a := int(was["lv"])
	var b := int(s["lv"])
	return S.cell(was, false, i) != S.cell(s, false, i) or S.cell(was, true, i) != S.cell(s, true, i) or (a != b and (i + 1 == a or i + 1 == b))


func redraw() -> void:
	super()
	for c: Cell in _cols:
		(c.get_child(0) as Cell).queue_redraw()


func busy(key: String) -> void:
	for c in _cols:
		if key == "all" or key.substr(1) == str(c.i + 1) or (key == "box" and c.i == S.LEVELS):
			(c.get_child(0) as Cell).queue_redraw()
	if key == "all" or key.substr(1) == str(_mile):
		_pin.queue_redraw()


## 光标挪来挪去不影响格子，不用跟着重画
func hover() -> void:
	if _chip != "":
		_side.queue_redraw()


# ====================================================================
# 画
# ====================================================================

func _paint_col(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var i := c.i
	if i < 0 or i >= COLS:
		return
	if i == S.LEVELS:
		_box_col(pen, sz, c)
		return
	var lv := int(s["lv"])
	var a := S.cell(s, false, i)
	var b := S.cell(s, true, i)
	var now := i + 1 == lv
	# 这一级没东西可领了，整列退到后面去
	var past := a == S.DONE and b in [S.DONE, S.LOCKED] and not now
	var ten := (i + 1) % 10 == 0
	K.box(pen, Rect2(0.0, 0.0, sz.x, HEAD_H), VK.ACCENT if now else (K.GONE if past else (K.HOT if ten else K.HEAD)))
	if now or (ten and not past):
		K.stamp(pen, "half", Rect2(sz.x - 190.0, HEAD_H - 190.0, 190.0, 190.0), Rect2(0.0, 0.0, sz.x, HEAD_H), Color(1, 1, 1, 0.2) if now else Color(K.AMB, 0.75))
		pen.flush(c)      # 级数和那道短横要压在网点上面
	_number(pen, 0.0, "%02d" % (i + 1), "当前等级" if now else ("大奖" if ten else "等级奖励"), K.GO if now else Color.TRANSPARENT, Color.WHITE if now else K.INK, Color.WHITE if now else (Color("262c42") if past else (K.INK if ten else K.INK_SUB)))
	var free := _slot(pen, Rect2(0.0, _fy, sz.x, _fh), false, i, c.hits)
	var plus := _slot(pen, Rect2(0.0, _py, sz.x, _ph), true, i, c.hits)
	K.dots(pen, Vector2(0.0, HEAD_H), Vector2(sz.x, HEAD_H), Color("7f838e"), 12.0, 2.2)
	K.box(pen, Rect2(sz.x - 1.5, 0.0, 1.5, sz.y), K.RULE)
	K.box(pen, Rect2(0.0, _py - 1.0, sz.x, 3.0), K.HOT)
	K.loot(pen, c, free + plus)
	_marks(pen, Rect2(0.0, _fy, sz.x, _fh), a, free)
	_marks(pen, Rect2(0.0, _py, sz.x, _ph), b, plus)


## 级数、一小截横线、底下一行小字
func _number(pen: HK.Pen, x: float, n: String, sub: String, dash: Color, col: Color, low: Color) -> void:
	K.flat(pen, n, x + 14.0, 56.0, 76, col, 0, VK.big(Cap.font(), n))
	pen.poly(Cap.rr(Rect2(x + 18.0, 106.0, 26.0, 5.0), 2.5), col if dash.a == 0.0 else dash)
	K.flat(pen, sub, x + 18.0, 135.0, 18, low)


## 一格的底色和里头东西摆哪儿。返回给 K.loot 的几条。pin = 钉着的那列有多宽，底是整列一起铺的
func _slot(pen: HK.Pen, r: Rect2, plus: bool, i: int, hits: Array, pin := 0.0) -> Array:
	var st := S.cell(s, plus, i)
	var ready := st == S.READY
	var gone := st == S.DONE
	var mine := int(s["tier"]) > 0
	# 整十级是大奖，没到手之前一直是橙的，和右边钉着的那份一个样
	var prize := pin <= 0.0 and (i + 1) % 10 == 0 and not ready and not gone
	if pin <= 0.0:
		K.box(pen, r, Color.WHITE if ready else (K.GONE if gone else (K.HOT if prize else ((K.PALE if mine else K.PAID) if plus else K.ROW_A))))
	elif gone:
		K.box(pen, Rect2(r.position, Vector2(pin, r.size.y)), K.GONE)
	elif plus:
		K.box(pen, Rect2(r.position, Vector2(r.size.x, 1.5)), Color(1, 1, 1, 0.3))
	var clip := Rect2(r.position, Vector2(pin, r.size.y)) if pin > 0.0 else r.grow_individual(0.0, 0.0, -1.5, 0.0)
	_seal(pen, r, clip, plus, i, Color(K.HOT_D, 0.5) if prize or (pin > 0.0 and not gone) else (Color(K.HOT if plus else VK.ACCENT, 0.12) if ready else (K.PRINT_G if gone else ((K.PRINT_P if mine else Color(K.HOT, 0.12)) if plus else K.PRINT_L))))
	var id := ("p%d" if plus else "f%d") % (i + 1)
	var list := S.rewards(s, plus, i)
	var n := list.size()
	# 能领的底下留一颗按钮的地方
	var room := r.size.y - (58.0 if ready else 0.0)
	var cx := r.get_center().x
	var out: Array = []
	if plus:
		var im := minf(r.size.x * 0.68, (room - 24.0) / float(n) - 34.0)
		var step := im + 38.0
		for j in n:
			out.append([Vector2(cx, r.position.y + room * 0.5 + step * (float(j) - float(n - 1) * 0.5) - 6.0), im, list[j], gone])
	else:
		var im := minf(r.size.x * 0.64, room - 52.0) if n == 1 else minf(r.size.x * 0.44, room - 52.0)
		for j in n:
			out.append([Vector2(cx + (im + 4.0) * (float(j) - float(n - 1) * 0.5), r.position.y + room * 0.5 - 4.0), im, list[j], gone])
	if ready:
		hits.append([id, r])
	else:
		for j in n:
			var part := Rect2(r.position + (Vector2(0.0, r.size.y / float(n) * float(j)) if plus else Vector2(r.size.x / float(n) * float(j), 0.0)), Vector2(r.size.x, r.size.y / float(n)) if plus else Vector2(r.size.x / float(n), r.size.y))
			hits.append(["d:%s:%d" % [id, j], part])
	return out


## 格子里的校章：比格子大，一律偏右，被自己这格的右边裁掉一截；上下错开着放
func _seal(pen: HK.Pen, r: Rect2, clip: Rect2, plus: bool, i: int, col: Color) -> void:
	var d := STEP * (1.22 if plus else 1.08)
	var c := r.get_center() + Vector2(34.0, (r.size.y * 0.2 if plus else 14.0) * (1.0 if i % 2 == 1 else -1.0))
	var at := Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d))
	if not plus:
		K.stamp(pen, SEALS[i % 4], at, clip, col)
		return
	K.stamp(pen, "ring", at, clip, col)
	K.stamp(pen, MARKS[i % 4], Rect2(c - Vector2(d, d) * 0.29, Vector2(d, d) * 0.58), clip, col)


## 盖在图标上面的：领过的打勾，没解锁的挂锁
func _marks(pen: HK.Pen, r: Rect2, st: int, each: Array) -> void:
	if st == S.DONE:
		for e: Array in each:
			K.check(pen, (e[0] as Vector2) + Vector2(float(e[1]) * 0.4, -float(e[1]) * 0.36), 12.0, Color("2b2e36"), K.GONE)
	elif st == S.LOCKED or (st == S.OPEN and int(s["tier"]) == 0 and r.position.y > _fy):
		K.lock(pen, Vector2(r.end.x - 24.0, r.position.y + 24.0))


## 能领的那颗按钮
func _paint_take(pen: HK.Pen, sz: Vector2, g: Cell) -> void:
	var col := g.get_parent() as Cell
	var i := col.i
	if i < 0 or i >= COLS or col.held:      # 那一列还没轮到画，按钮先别露
		return
	if i == S.LEVELS:
		if int(s["box"]) > 0:
			_take(pen, Rect2(0.0, _fy, sz.x, size.y - _fy), "box", "领 %d 箱" % int(s["box"]))
		return
	if S.cell(s, false, i) == S.READY:
		_take(pen, Rect2(0.0, _fy, sz.x, _fh), "f%d" % (i + 1), "领取")
	if S.cell(s, true, i) == S.READY:
		_take(pen, Rect2(0.0, _py, sz.x, _ph), "p%d" % (i + 1), "领取")


func _take(pen: HK.Pen, r: Rect2, id: String, tx: String, dark := false) -> void:
	var b := Rect2(r.get_center().x - 56.0, r.end.y - 58.0, 112.0, 42.0)
	var busy := str(page.call("waiting")) in [id, "all"]
	if not dark and not busy:
		pen.poly(Transform2D(0.0, Vector2(2.5, 3.5)) * Cap.rr(b, 999.0), K.INK)
	pen.poly(Cap.rr(b, 999.0), K.RULE if busy else (K.BLACK if dark else K.GO))
	K.flat(pen, tx, b.get_center().x, b.get_center().y, 22, K.INK_SUB if busy else (K.GO if dark else K.INK), 1)


## 满级以后的补给箱
func _box_col(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var n := int(s["box"])
	var r := Rect2(0.0, _fy, sz.x, sz.y - _fy)
	# 刘海那边让出来的一截也铺上，字和图标还在原来的位置
	var w := sz.x + float(page.call("inset"))
	r.size.x = w
	K.box(pen, Rect2(0.0, 0.0, w, HEAD_H), K.HEAD)
	K.flat(pen, "满级", 16.0, 58.0, 46, K.INK)
	pen.poly(Cap.rr(Rect2(18.0, 106.0, 26.0, 5.0), 2.5), K.INK)
	K.flat(pen, "以后还有", 18.0, 135.0, 18, K.INK_SUB)
	K.box(pen, r, Color.WHITE if n > 0 else K.ROW_A)
	K.stamp(pen, "crate", Rect2(sz.x * 0.5 - 40.0, r.end.y - 170.0, 190.0, 190.0), r, K.PRINT_L)
	K.dots(pen, Vector2(0.0, HEAD_H), Vector2(w, HEAD_H), Color("7f838e"), 12.0, 2.2)
	var y := r.get_center().y
	pen.icon(Art.icon("box"), Vector2(sz.x * 0.5, y - 60.0), 116.0)
	K.flat(pen, "补给箱", sz.x * 0.5, y + 24.0, 24, K.INK, 1)
	K.fit(pen, "%s 经验一箱" % VK.fmt_int(int(S.Rules.RULES["BOX"]["xp"])), sz.x * 0.5, y + 56.0, 17, sz.x - 16.0, K.INK_SUB, 1)
	c.hits.append(["box" if n > 0 else "boxinfo", r])


## 右边：下一个大奖，一整列橙
func _paint_pin(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var i := _mile - 1
	# 压在格子上面的一道浅影
	pen.quad(Vector2(-16.0, 0.0), Vector2(-16.0, sz.y), Vector2(0.0, sz.y), Vector2.ZERO, Color(K.BLACK, 0.0), Color(K.BLACK, 0.26))
	K.box(pen, Rect2(Vector2.ZERO, sz), K.HOT)
	var hd := sz.x * 2.0
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), Rect2(Vector2.ZERO, sz), Color(K.AMB, 0.75))
	pen.flush(c)      # 领过的那格要盖住网点
	K.flat(pen, str(_mile), 18.0, 56.0, 76, K.INK, 0, VK.big(Cap.font(), "0123456789"))      # 底下那颗「大奖」和右上角的星光是单独的两块
	K.dots(pen, Vector2(0.0, HEAD_H), Vector2(sz.x, HEAD_H), Color(1, 1, 1, 0.6), 12.0, 2.2)
	c.hits.append(["to:%d" % _mile, Rect2(0.0, 0.0, sz.x, HEAD_H)])
	K.box(pen, Rect2(PIN, _py, sz.x - PIN, 1.5), Color(1, 1, 1, 0.3))
	var fr := Rect2(0.0, _fy, PIN, _fh)
	var pr := Rect2(0.0, _py, PIN, _ph)
	var a := S.cell(s, false, i)
	var b := S.cell(s, true, i)
	var free := _slot(pen, fr, false, i, c.hits, sz.x)
	var plus := _slot(pen, pr, true, i, c.hits, sz.x)
	K.loot(pen, c, free + plus)
	_marks(pen, fr, a, free)
	_marks(pen, pr, b, plus)
	if a == S.READY:
		_take(pen, fr, "f%d" % _mile, "领取", true)
	if b == S.READY:
		_take(pen, pr, "p%d" % _mile, "领取", true)


## 左边：第几季、两档的名字；鸽子是底下单独的控件
func _paint_side(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	K.box(pen, Rect2(0.0, 0.0, sz.x, HEAD_H), K.ROW_B)
	K.flat(pen, "S%d" % (int(s["s"]) + 1), 14.0, 56.0, 76, K.INK, 0, VK.big(Cap.font(), "S0123456789"))
	if _chip == "":
		pen.poly(Cap.rr(Rect2(18.0, 106.0, 26.0, 5.0), 2.5), K.INK)
		K.flat(pen, Txt.season(int(s["s"])), 18.0, 135.0, 18, K.INK_SUB)
	else:
		var q := Rect2(10.0, 108.0, sz.x - 20.0, 44.0)
		K.btn(pen, q, "上季没领" if _chip == "left" else "回 %d 级" % maxi(int(s["lv"]), 1), 20, "go" if _chip == "left" else "solid", int(page.call("hot", _chip)) == 2)
		c.hits.append([_chip, q.grow_individual(8.0, 10.0, 8.0, 10.0)])
	var tier := int(s["tier"])
	for e: Array in [[Rect2(0.0, _fy, sz.x, _fh), "普通档", "人人都有"], [Rect2(0.0, _py, sz.x, _ph), "进阶档" if tier == 0 else Txt.TIER[tier], "多拿一整排" if tier == 0 else "全归你了"]]:
		var r: Rect2 = e[0]
		var low := Rect2(r.position.x, r.end.y - LABEL, r.size.x, LABEL)
		K.box(pen, low, K.BLACK)
		K.flat(pen, str(e[1]), r.get_center().x, low.position.y + 19.0, 25, (K.HOT_L if tier == 0 else K.GO) if r.position.y > _fy else Color.WHITE, 1)
		K.flat(pen, str(e[2]), r.get_center().x, low.position.y + 47.0, 16, K.TXT_SUB, 1)
	K.dots(pen, Vector2(0.0, HEAD_H), Vector2(sz.x, HEAD_H), Color("7f838e"), 12.0, 2.2)
	K.box(pen, Rect2(sz.x - 1.5, 0.0, 1.5, sz.y), K.RULE)
	if tier == 0:
		K.lock(pen, Vector2(sz.x - 24.0, _py + 24.0))
		c.hits.append(["unlock", Rect2(0.0, _py, sz.x, _ph)])


## 两头的箭头，压在撕口那条线上，不挡格子里的锁和按钮
func _paint_arrow(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	for e: Array in [["prev", _ends.x, 0.0, -1.0], ["next", _ends.y, (sz.x if _pinned else _strip.size.x - float(page.call("inset"))) - 60.0, 1.0]]:
		if int(e[1]) == 0:
			continue
		var q := Rect2(e[2], HEAD_H - 40.0, 60.0, 80.0)
		K.chevron(pen, q.get_center() + Vector2(4.0 * float(e[3]), 0.0), e[3])
		c.hits.append([e[0], q])
