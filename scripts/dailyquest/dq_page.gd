extends CanvasLayer
## QUEST-01 每日任务页（手机里的「任务」应用，也能从大厅入口直接开）。手机横过来放大成一整屏，五张竖卡。
## 每周和本季任务 2026-12-29 起归都市计划（scripts/season/sp_page.gd），页顶那颗胶囊过去。
## 数据只从 dq_data.gd 拿，动作只发意图（account_actions.submit_quest），成没成、给了多少都等服务端回执。
## 省的办法：每张卡一个控件，内容变了才重画；进场、换页只挪控件。不暂停游戏（联机局内照样能看）。
## 开关归 scripts/phone/ph_ctl.gd 管（鼠标、虚化、断线收起）。故意不写 class_name。

signal closed(to_phone: bool)
signal switched(to: String)      # 去别的页（"season"），总控接着开

const D := preload("res://scripts/dailyquest/dq_data.gd")
const P := preload("res://scripts/dailyquest/dq_paint.gd")
const Txt := preload("res://scripts/dailyquest/dq_text.gd")
const Modal := preload("res://scripts/dailyquest/dq_modal.gd")
const Finger := preload("res://scripts/metro/mt_finger.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Season := preload("res://scripts/season/sp_data.gd")
const Actions := preload("res://scripts/net_v2/account_actions.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const Cap := P.Cap
const VK := P.VK
const HK := P.HK

const OPEN_T := 0.36

var from_phone := false
var from := Rect2()              # 从哪儿长出来（手机在屏幕上的框）；空 = 右下


## 一块会画的东西：paint(pen, 尺寸, cell)。e = 条目，hits 点击范围
class Cell:
	extends Control
	var paint: Callable
	var e := {}
	var at := ""
	var hits: Array = []
	var home := Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		hits.clear()
		var pen := HK.Pen.new()
		paint.call(pen, size, self)
		pen.flush(self)


var _root: Control               # 按 900 高排版，整体缩放
var _frame: Control
var _in: Control                 # 手机屏幕里的全部内容
var _head: Cell
var _foot: Cell
var _body: Control
var _fx: Control
var _modal: Modal
var _act: Actions
var _s := {}
var _stamp := 0
var _sp := {}                    # 都市计划那颗胶囊上的等级
var _v := Vector2(1600, 900)
var _f := Rect2()
var _k := 1.0
var _t := 0.0
var _closing := -1.0
var _veil: Control               # 公用转场（load_veil.gd）还盖着：先在后头画好，菱形窗打开时卡片才进场
var _wait_tw: Array[Tween] = []
var _to_phone := false
var _finger: Finger              # 手指和鼠标都先过它（metro/mt_finger.gd）
var _down := ""
var _hover := ""
var _wait := ""                  # 等回执的那一项
var _wait_from := Vector2.ZERO   # 奖励从哪儿飞出来
var _wait_all := false
var _bal: Array[float] = [0.0, 0.0, 0.0]
var _bal_tw: Tween
var _shown := {}                 # 条目编号 → 进度圈画到多少
var _chk := {}                   # 条目编号 → 打勾多大
var _cells: Array[Cell] = []
var _late: Array[Cell] = []             # 开页时排队等着画的几块
var _fly: Array[Dictionary] = []
var _poll := 0.0
var _foot_s := ""
var _msg := ""
var _msg_t := 0.0
var _asked_ms := -60000
var _hold: Array[Texture2D] = []      # 画的贴图要一直拿着：画完没人引用会当场释放，出来是白方块


func _init() -> void:
	layer = 63
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	D.page_open = true
	if is_instance_valid(LoadVeil.gate):
		_veil = LoadVeil.gate
		_veil.set("adopted", true)
		process_priority = 10      # 排在它后面走，窗开的那一帧就开始进场
	_finger = Finger.new(_press, _move, _cancel)
	add_child(_finger)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_root)
	_frame = _sub(_root)
	_frame.draw.connect(_draw_frame)
	_in = _sub(_root)
	_body = _sub(_in)
	_head = _cell(_in, _paint_head)
	_foot = _cell(_in, _paint_foot)
	_fx = _sub(_root)
	_fx.draw.connect(_draw_fx)
	_hold = [P.UiStyle.icon("star_diamond"), P.UiStyle.icon("lingshi"), load("res://assets/ui/season/mark.webp") as Texture2D, P.UiStyle.icon("awaken_shard")]
	_act = Profile.remote_actions()
	if _act != null:
		_act.quest_finished.connect(_finished)
		_act.refreshed.connect(_sync)
	_s = D.state()
	_stamp = D.stamp()
	_sp = Season.state()
	_bal = _have()
	_layout()
	get_viewport().size_changed.connect(_layout)
	_in.modulate.a = 0.0 if _veil == null else 1.0
	Sfx.play("ui_page_open", -9.0)
	_build(0.2 if _veil == null else 0.06)
	# 头一回开要现排几十个字，挤在一帧里网页上要卡两百毫秒。趁手机展开、内容还没显出来，一帧放一块
	_late = [_head, _foot]
	_late.append_array(_cells)
	for c: Cell in _late:
		c.visible = false
	_foot_s = _foot_line()


func _exit_tree() -> void:
	D.page_open = false
	if _act != null:
		if _act.quest_finished.is_connected(_finished):
			_act.quest_finished.disconnect(_finished)
		if _act.refreshed.is_connected(_sync):
			_act.refreshed.disconnect(_sync)


func _sub(to: Node) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to.add_child(c)
	return c


func _cell(to: Node, paint: Callable) -> Cell:
	var c := Cell.new()
	c.paint = paint
	to.add_child(c)
	return c


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	_k = minf(vs.x / 1600.0, vs.y / 900.0)
	_v = vs / _k
	_root.scale = Vector2(_k, _k)
	_root.size = _v
	var fw := minf(_v.x - 72.0, 1680.0)
	_f = Rect2((_v.x - fw) * 0.5, (_v.y - 846.0) * 0.5, fw, 846.0)
	for c: Control in [_frame, _in, _fx, _body]:
		c.size = _v
	_head.position = _f.position
	_head.size = Vector2(fw, 108.0)
	_foot.position = Vector2(_f.position.x, _f.end.y - 98.0)
	_foot.size = Vector2(fw, 98.0)
	_body.position = _f.position + Vector2(44.0, 122.0)
	if is_instance_valid(_modal):
		_modal.size = _v
	_frame.queue_redraw()
	if not _cells.is_empty():
		_build(-1.0)


# ====================================================================
# 收起
# ====================================================================

func shut(to_phone := false, now := false) -> void:
	if now:
		D.page_open = false
		closed.emit(false)
		queue_free()
		return
	if _closing >= 0.0:
		return
	_closing = 0.0
	_to_phone = to_phone
	D.page_open = false
	Sfx.play("ui_page_close", -10.0)


## 要换到别的页了：原样停着垫底，转场盖严了由总控收走
func hold() -> void:
	D.page_open = false
	_closing = 0.0
	set_process(false)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	if _veil != null and _closing < 0.0:
		_step_veil()
		return
	_t += dt
	if _closing >= 0.0:
		_closing += dt / 0.2
		_in.modulate.a = clampf(1.0 - _closing * 2.0, 0.0, 1.0)
		_frame.queue_redraw()
		if _closing >= 1.0:
			set_process(false)
			closed.emit(_to_phone)
			queue_free()
		return
	if not _late.is_empty():
		var next: Variant = _late.pop_front()
		if is_instance_valid(next):
			(next as Cell).visible = true
	if _t < OPEN_T + 0.1:
		_in.modulate.a = clampf((_t - OPEN_T * 0.5) / 0.16, 0.0, 1.0)
		_frame.queue_redraw()
	if not _fly.is_empty():
		_step_fly(dt)
	if _msg_t > 0.0:
		_msg_t -= dt
		_fx.queue_redraw()
	_poll -= dt
	if _poll <= 0.0:
		_poll = 0.25
		_sync()
		var line := _foot_line()
		if line != _foot_s:
			_foot_s = line
			_foot.queue_redraw()
		# 开着页面跨过 04:00：向服务端重取一次，不在本机清零
		if D.stale(_s) and _act != null and not _act.busy() and Time.get_ticks_msec() - _asked_ms > 15000:
			_asked_ms = Time.get_ticks_msec()
			_act.refresh()


## 转场还盖着：一帧画一块，画齐了叫它开窗；窗一开卡片进场
func _step_veil() -> void:
	_t = OPEN_T + 0.1
	if not is_instance_valid(_veil) or not bool(_veil.call("covering")):
		_veil = null
		for tw in _wait_tw:
			if tw.is_valid():
				tw.play()
		_wait_tw.clear()
		return
	while not _late.is_empty():
		var c: Variant = _late.pop_front()
		if is_instance_valid(c):
			(c as Cell).visible = true
			return
	_veil.call("finish")


## 盖着的时候排好的进场先按住
func _hold_tw(tw: Tween) -> void:
	if _veil != null:
		tw.pause()
		_wait_tw.append(tw)


## 新进度到了：只更新变了的卡，圈和条从旧值走到新值
func _sync() -> void:
	var st := D.stamp()
	if st == _stamp:
		return
	_stamp = st
	var old := _s
	_s = D.state()
	_sp = Season.state()
	if old.is_empty() != _s.is_empty():
		_build(0.0)
	else:
		for c: Cell in _cells:
			if c.at != "":
				_update(c, _find(c.at))
			c.queue_redraw()
	_head.queue_redraw()
	_foot.queue_redraw()
	if _fly.is_empty() and _wait == "":
		_roll_to()


func _find(at: String) -> Dictionary:
	for e: Dictionary in D.dailies(_s):
		if str(e["at"]) == at:
			return e
	return {}


func _update(c: Cell, e: Dictionary) -> void:
	if e.is_empty() or e == c.e:
		return
	var old := c.e
	if str(old.get("id", "")) != str(e["id"]):
		# 换了一条：翻一下牌
		var tw := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		c.pivot_offset = c.size * 0.5
		tw.tween_property(c, "scale:x", 0.0, 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func() -> void:
			c.e = e
			_shown[c.at] = 0.0
			_chk[c.at] = 0.0
			c.queue_redraw())
		tw.tween_property(c, "scale:x", 1.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_callback(_grow.bind(c))
		return
	c.e = e
	if int(old["st"]) == D.OPEN and int(e["st"]) != D.OPEN:
		Sfx.play("ui_toast", -8.0)
	_grow(c)


static func ratio(e: Dictionary) -> float:
	return clampf(float(e["have"]) / float(maxi(int(e["need"]), 1)), 0.0, 1.0)


## 圈 / 条长到现在的进度，做完的再弹出一个勾
func _grow(c: Cell, delay := 0.0) -> void:
	var to := ratio(c.e)
	var at := c.at
	var from_k := float(_shown.get(at, 0.0))
	if absf(from_k - to) <= 0.0005 and float(_chk.get(at, 0.0)) == (1.0 if int(c.e["st"]) != D.OPEN else 0.0):
		return
	var tw := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_hold_tw(tw)
	if delay > 0.0:
		tw.tween_interval(delay)
	if absf(from_k - to) > 0.0005:
		tw.tween_method(func(v: float) -> void:
			_shown[at] = v
			c.queue_redraw(), from_k, to, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	var want := 1.0 if int(c.e["st"]) != D.OPEN else 0.0
	if float(_chk.get(at, 0.0)) != want:
		tw.tween_method(func(v: float) -> void:
			_chk[at] = v
			c.queue_redraw(), 0.0, want, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


# ====================================================================
# 排一页
# ====================================================================

## delay < 0 = 直接摆好（改窗口大小）
func _build(delay := 0.0) -> void:
	for c: Cell in _cells:
		if delay < 0.0:
			c.queue_free()
			continue
		var out := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
		out.tween_property(c, "modulate:a", 0.0, 0.1)
		out.chain().tween_callback(c.queue_free)
	_cells.clear()
	_hover = ""
	if delay >= 0.0:
		_shown.clear()
		_chk.clear()
	var w := _f.size.x - 88.0
	if _s.is_empty():
		_add(_paint_empty, Rect2(0, 0, w, 600.0))
	else:
		_add(_paint_day, Rect2(0, 0, w, 62.0))
		var cw := (w - 18.0 * 4.0) / 5.0
		var list := D.dailies(_s)
		for i in list.size():
			_add(_paint_daily, Rect2(float(i) * (cw + 18.0), 80.0, cw, 526.0), list[i])
	for i in _cells.size():
		var c := _cells[i]
		if delay < 0.0:
			if c.at != "":
				_shown[c.at] = ratio(c.e)
				_chk[c.at] = 1.0 if int(c.e["st"]) != D.OPEN else 0.0
			continue
		var wait := delay + 0.04 * float(i)
		c.modulate.a = 0.0
		c.position = c.home + Vector2(0.0, 34.0)
		var tw := c.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
		_hold_tw(tw)
		tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(wait)
		tw.tween_property(c, "position", c.home, 0.3).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		if c.at != "":
			_grow(c, wait + 0.12)


func _add(paint: Callable, r: Rect2, e := {}) -> void:
	var c := _cell(_body, paint)
	c.position = r.position
	c.home = r.position
	c.size = r.size
	c.e = e
	c.at = str(e.get("at", ""))
	_cells.append(c)


# ====================================================================
# 画
# ====================================================================

## 手机：从竖着的那台放大成横着的一整屏
func _draw_frame() -> void:
	var src := Rect2(from.position / _k, from.size / _k) if from.has_area() else Rect2(_f.end - Vector2(420.0, 760.0), Vector2(380.0, 720.0))
	var k := Modal._oc(_t / OPEN_T)
	var a := clampf(_t / 0.12, 0.0, 1.0)
	if _closing >= 0.0:
		k = 1.0 - Modal._oc(_closing) * (1.0 if _to_phone else 0.22)
		a = clampf((1.0 - _closing) * 2.4, 0.0, 1.0)
	var r := Rect2(src.position.lerp(_f.position, k), src.size.lerp(_f.size, k))
	var pen := HK.Pen.new()
	pen.poly(Cap.rr(Rect2(Vector2(-4, -4), _v + Vector2(8, 8)), 0.5), Color(0.02, 0.02, 0.03, 0.34 * a * k))
	pen.poly(Cap.rr(r.grow(13.0), 63.0), Color(0, 0, 0, 0.35 * a))
	pen.poly(Cap.rr(r.grow(10.0), 60.0), Color(Color("33363c"), a))
	pen.poly(Cap.rr(r.grow(7.0), 57.0), Color(Color("0c0d0f"), a))
	pen.poly(Cap.rr(r, 50.0), Color(Color("1f1f23"), 0.98 * a))
	# 横过来以后听筒在左边、底部横条
	pen.poly(Cap.rr(Rect2(r.position.x + 11.0, r.get_center().y - 34.0 * k, 8.0, 68.0 * k), 4.0), Color(0, 0, 0, 0.7 * a * k))
	pen.poly(Cap.rr(Rect2(r.get_center().x - 90.0 * k, r.end.y - 12.0, 180.0 * k, 5.0), 2.5), Color(1, 1, 1, 0.3 * a * k))
	pen.flush(_frame)


func _paint_empty(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	Cap.flat(pen, "对账中", sz.x * 0.5, sz.y * 0.5, 26, Cap.TXT_SUB, 1)


func _pill_x() -> Array[float]:
	# 右上三块余额各自的左缘，顺序同 P.KINDS，奖励往这儿飞
	var x := _head.size.x - 112.0
	var out: Array[float] = [0.0, 0.0, 0.0]
	for i in [2, 1, 0]:
		x -= P.coin_w(30.0, P.num(int(_bal[i])), 23) + 34.0
		out[i] = x
		x -= 12.0
	return out


func _paint_head(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var x := 40.0
	if from_phone:
		var bc := Vector2(x + 28.0, 60.0)
		Cap.disc(pen, bc, 28.0, _down == "back")
		pen.draw_polyline(PackedVector2Array([bc + Vector2(5, -10), bc + Vector2(-5, 0), bc + Vector2(5, 10)]), Cap.INK if _down == "back" else Cap.TXT, 5.0)
		c.hits.append(["back", Rect2(bc - Vector2(34, 34), Vector2(68, 68))])
		x += 76.0
	var ic := Cap.header(pen, Vector2(x, 30.0), "任务", 60.0, 176.0)
	P.icon(pen, "list", ic, 32.0, Color.WHITE, Cap.PLATE)
	# 每周和本季的任务在都市计划里，从这儿过去
	if not _sp.is_empty():
		var on := _hover == "season" or _down == "season"
		var q := Rect2(minf(sz.x * 0.5 - 190.0, _pill_x()[0] - 404.0), 30.0, 380.0, 60.0)      # 余额位数多了往左让
		pen.poly(Cap.rr(q, 999.0), Color("26262b") if on else Color("0e0e10"))
		pen.icon(_hold[2], q.position + Vector2(34.0, 29.0), 62.0)
		var tx := q.position.x + 76.0 + Cap.flat(pen, "都市计划", q.position.x + 76.0, 60.0, 24, Cap.TXT)
		Cap.flat(pen, "%d 级" % int(_sp["lv"]), tx + 14.0, 60.0, 21, VK.LIME)
		var ac := Vector2(q.end.x - 32.0, 60.0)
		pen.draw_polyline(PackedVector2Array([ac + Vector2(-5, -9), ac + Vector2(5, 0), ac + Vector2(-5, 9)]), Cap.TXT if on else Cap.TXT_SUB, 4.5)
		if Season.news():
			pen.circle(Vector2(q.end.x - 10.0, q.position.y + 8.0), 7.5, Cap.BADGE)
		c.hits.append(["season", q])
	# 余额
	var px := _pill_x()
	for i in 3:
		var tx := P.num(int(_bal[i]))
		pen.poly(Cap.rr(Rect2(px[i], 36.0, P.coin_w(30.0, tx, 23) + 34.0, 48.0), 999.0), Color("0e0e10"))
		P.coin(pen, P.KINDS[i], px[i] + 15.0, 60.0, 30.0, tx, 23, Cap.TXT)
	var xc := Vector2(sz.x - 66.0, 60.0)
	Cap.disc(pen, xc, 28.0, _down == "close")
	var col := Cap.INK if _down == "close" else Cap.TXT
	pen.draw_line(xc + Vector2(-8, -8), xc + Vector2(8, 8), col, 4.5)
	pen.draw_line(xc + Vector2(8, -8), xc + Vector2(-8, 8), col, 4.5)
	c.hits.append(["close", Rect2(xc - Vector2(36, 36), Vector2(72, 72))])


func _foot_line() -> String:
	if _s.is_empty() or D.now_ms() <= 0:
		return ""
	var now := D.now_ms()
	return "%s后换新" % Txt.left(D.day_end(_s) - now)


func _paint_foot(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	if _s.is_empty():
		return
	var y := 46.0
	P.icon(pen, "clock", Vector2(58.0, y), 26.0, Cap.TXT_SUB, Color("1f1f23"))
	var x := 80.0 + Cap.flat(pen, _foot_s, 80.0, y, 21, Cap.TXT_SUB)
	Cap.flat(pen, Txt.EXIT_TIP, x + 34.0, y, 18, Color(1, 1, 1, 0.36))
	var n := D.claimable(_s)
	var b := Rect2(sz.x - 44.0 - 206.0, y - 31.0, 206.0, 62.0)
	Cap.button(pen, b, "领取中" if _wait == "all" else "全部领取", 24, "main" if n > 0 and _wait == "" else "off", _down == "all")
	c.hits.append(["all", b])
	var left := b.position.x - 24.0
	if D.picks(_s, true) > 0:
		var q := Rect2(left - 172.0, y - 31.0, 172.0, 62.0)
		Cap.button(pen, q, "挑传承", 23, "normal", _down == "pick")
		pen.circle(Vector2(q.end.x - 10.0, q.position.y + 8.0), 7.5, Cap.BADGE)
		c.hits.append(["pick", q])
		left = q.position.x - 24.0
	var pot: Array = _s["pot"]
	if pot.any(func(v: int) -> bool: return v > 0):
		var gw := P.gains(pen, pot, left, y, 26.0, 20, Cap.TXT, 2)
		Cap.flat(pen, "存钱罐", left - gw - 14.0, y, 19, Cap.TXT_SUB, 2)


func _opt(c: Cell) -> Dictionary:
	return {"down": _down, "hover": _hover, "wait": _wait == c.at}


func _paint_daily(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	P.daily(pen, sz, c.e, float(_shown.get(c.at, 0.0)), float(_chk.get(c.at, 0.0)), _opt(c), c.hits)


## 今天做了几条
func _paint_day(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var n := D.done_n(_s["ds"])
	var all := (_s["ds"] as Array).size()
	pen.poly(Cap.rr(Rect2(Vector2.ZERO, sz), 999.0), Color(1, 1, 1, 0.04))
	var w := Cap.flat(pen, "今天 %d/%d" % [n, all], 30.0, sz.y * 0.5, 25, Cap.TXT)
	P.dots_line(pen, Rect2(30.0 + w + 34.0, 0.0, sz.x - w - 410.0, sz.y), all, float(n) / float(all))
	var pay: Dictionary = D.Rules.RULES["DAILY"]
	var gw := P.gains(pen, [int(pay["diamonds"]) * all, int(pay["credits"]) * all * D.rank(), int(pay["shards"]) * all], sz.x - 28.0, sz.y * 0.5, 27.0, 21, Cap.TXT, 2)
	Cap.flat(pen, "全天", sz.x - 28.0 - gw - 14.0, sz.y * 0.5, 19, Cap.TXT_SUB, 2)


# ====================================================================
# 奖励飞进余额 + 提示
# ====================================================================

func _spray(gain: Array, at: Vector2) -> void:
	var px := _pill_x()
	for i in 3:
		if int(gain[i]) <= 0:
			continue
		var to := _head.position + Vector2(px[i] + 30.0, 60.0)
		for j in 7:
			var side := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 0.2)) * 120.0
			_fly.append({"tex": P.UiStyle.icon(P.KINDS[i]), "a": at, "b": at + side, "c": to, "t": -0.035 * float(j) - 0.05 * float(i)})


func _step_fly(dt: float) -> void:
	var alive: Array[Dictionary] = []
	for p: Dictionary in _fly:
		p["t"] = float(p["t"]) + dt / 0.62
		if float(p["t"]) < 1.0:
			alive.append(p)
	if alive.size() < _fly.size() and not (_bal_tw != null and _bal_tw.is_valid()):
		_roll_to()
		Sfx.play("ui_count", -12.0)
	_fly = alive
	_fx.queue_redraw()


## 手里有多少，顺序同 P.KINDS
static func _have() -> Array[float]:
	return [float(Profile.diamonds()), float(Profile.lingshi()), float(Profile.shards())]


## 余额滚到档案里的数
func _roll_to() -> void:
	var to := _have()
	if to == _bal:
		return
	if _bal_tw != null:
		_bal_tw.kill()
	var was := _bal.duplicate()
	_bal_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bal_tw.tween_method(func(v: float) -> void:
		for i in 3:
			_bal[i] = roundf(lerpf(was[i], to[i], v))
		_head.queue_redraw(), 0.0, 1.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _draw_fx() -> void:
	var pen := HK.Pen.new()
	for p: Dictionary in _fly:
		var t := float(p["t"])
		if t <= 0.0:
			continue
		var a: Vector2 = p["a"]
		var b: Vector2 = p["b"]
		var e := t * t * (3.0 - 2.0 * t)
		var q := a.lerp(b, Modal._oc(minf(t * 2.4, 1.0))).lerp(p["c"], e * e)
		pen.icon(p["tex"], q, lerpf(46.0, 28.0, e), Color(1, 1, 1, minf(t * 8.0, 1.0)))
	if _msg_t > 0.0:
		var ma := clampf(_msg_t * 4.0, 0.0, 1.0)
		var w := VK.text_w(Cap.font(), _msg, 22) + 56.0
		var r := Rect2(_v.x * 0.5 - w * 0.5, _f.end.y - 160.0, w, 50.0)
		Cap.pill(pen, r, ma, 0.94)
		Cap.flat(pen, _msg, r.get_center().x, r.get_center().y, 22, Color(1, 1, 1, ma), 1)
	pen.flush(_fx)


func say(s: String) -> void:
	_msg = s
	_msg_t = 1.9
	_fx.queue_redraw()


# ====================================================================
# 动作
# ====================================================================

func _ask(action: Dictionary, key: String, at: Vector2) -> void:
	if _act == null or _wait != "":
		return
	if not _act.submit_quest(action):
		Sfx.play("ui_deny", -9.0)
		say(Txt.code("BUSY"))
		return
	_wait = key
	_wait_from = at
	_wait_all = key == "all"
	_redraw_all()


func _finished(r: Dictionary) -> void:
	var key := _wait
	_wait = ""
	if not bool(r.get("ok", false)):
		if is_instance_valid(_modal) and _modal.mode == "pick":
			_modal.shut()
		say(Txt.code(str(r.get("code", ""))))
		if str(r.get("code", "")) != "ACCOUNT_REFRESHED":
			Sfx.play("ui_deny", -9.0)
		_sync()
		_redraw_all()
		return
	match str(r.get("op", "")):
		"claim":
			var g: Variant = r.get("gain")
			var gain: Array = g if g is Array and (g as Array).size() == 3 else [0, 0, 0]
			_wait = key      # 先占住，余额等奖励飞到了再滚
			_sync()
			_wait = ""
			if _wait_all:
				_popup().show_gain(gain.map(func(v: Variant) -> int: return int(v)))
			else:
				Sfx.play("ui_confirm", -7.0)
			_spray(gain, _wait_from)
			if _fly.is_empty():
				_roll_to()
		"choose":
			if is_instance_valid(_modal):
				_modal.queue_free()
			_sync()
			_popup().show_gain([0, 0, 0], str(r.get("id", "")))
		"swap":
			Sfx.play("ui_equip", -8.0)
			_sync()
	_redraw_all()


func _redraw_all() -> void:
	for c: Cell in _cells:
		c.queue_redraw()
	_head.queue_redraw()
	_foot.queue_redraw()


func _popup() -> Modal:
	if is_instance_valid(_modal):
		_modal.queue_free()
	_modal = Modal.new()
	_modal.size = _v
	_modal.chosen.connect(func(pick: String, id: String) -> void:
		_ask({"op": "choose", "pick": pick, "id": id}, "choose", _v * 0.5)
		if _wait == "" and is_instance_valid(_modal):      # 没发出去：让玩家再点
			_modal.wait = false
			_modal.queue_redraw())
	_root.add_child(_modal)
	_root.move_child(_fx, -1)      # 飞的奖励和提示在最上面
	return _modal


func _open_pick() -> void:
	if _act == null or not _act.in_lobby():
		Sfx.play("ui_deny", -9.0)
		say(Txt.code("IN_RAID"))
		return
	var kind := D.next_pick(_s, true)
	if kind != "":
		_popup().show_pick(kind, D.pick_ids(kind))


## 点了哪一项；自检也从这里点。at = 从哪儿飞奖励（界面单位）
func tap(id: String, at := Vector2(800, 450)) -> void:
	match id:
		"back":
			shut(true)
		"close":
			shut()
		"pick":
			_open_pick()
		"season":
			switched.emit("season")
		"all":
			if _s.is_empty() or D.claimable(_s) == 0:
				Sfx.play("ui_deny", -12.0)
			else:
				_ask({"op": "claim", "at": "all"}, id, at)
		_:
			if id.begins_with("swap:"):
				_ask({"op": "swap", "slot": id.trim_prefix("swap:")}, id, at)
			else:
				_ask({"op": "claim", "at": id}, id, at)


# ====================================================================
# 操作：手指和鼠标都在这里收，底下的界面和战斗收不到
# ====================================================================

func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		if (e as InputEventKey).pressed and not (e as InputEventKey).echo and (e as InputEventKey).physical_keycode == KEY_ESCAPE:
			if is_instance_valid(_modal) and _modal._out < 0.0:
				if not _modal.wait:
					_modal.shut()
			else:
				shut()
			get_viewport().set_input_as_handled()
		elif (e as InputEventKey).pressed and (_closing < 0.0 or not is_processing()) and (e as InputEventKey).physical_keycode in [KEY_M, KEY_B]:
			# 地图和背包会开在这页底下，还会把点击收走。松开照样放过去，免得按着的键卡住
			get_viewport().set_input_as_handled()
		return
	if _closing >= 0.0 or _veil != null:
		return
	if _finger.read(e):
		get_viewport().set_input_as_handled()


func _hit(p: Vector2) -> Array:
	var all: Array[Cell] = [_head, _foot]
	all.append_array(_cells)
	for c: Cell in all:
		var o := c.position + (_body.position if c.get_parent() == _body else Vector2.ZERO)
		for h: Array in c.hits:
			if (h[1] as Rect2).has_point(p - o):
				return [str(h[0]), o + (h[1] as Rect2).get_center()]
	return ["", Vector2.ZERO]


func _press(screen: Vector2, down: bool) -> void:
	var p := screen / _k
	if down and _finger.touching() and _hover != "":
		_hover = ""              # 换手指来点了，鼠标停过的那颗别一直亮着
		_redraw_all()
	if is_instance_valid(_modal) and _modal._out < 0.0:
		if down:
			_modal.press(p)
		else:
			_modal.release(p)
			_down = ""
		return
	var h := _hit(p)
	if down:
		_down = str(h[0])
	else:
		var id := _down
		_down = ""
		if id != "" and id == str(h[0]) and _t > OPEN_T * 0.8:
			tap(id, h[1])
	_redraw_all()


## 没松开就断了（上滑回桌面、来电、断线层盖上来、切走窗口）：当没按过
func _cancel() -> void:
	_down = ""
	if is_instance_valid(_modal):
		_modal.down = "-"
		_modal.queue_redraw()
	_redraw_all()


func _move(screen: Vector2) -> void:
	if _finger.touching():
		return                   # 只管鼠标停在哪一颗上，手指没有这回事
	var p := screen / _k
	if is_instance_valid(_modal) and _modal._out < 0.0:
		_modal.move(p)
		return
	var h := str(_hit(p)[0])
	if h != _hover:
		_hover = h
		_redraw_all()


## 自检用：各块占的框（界面单位），两两不许压
func ui_boxes() -> Array:
	var out: Array = [Rect2(_head.position, _head.size), Rect2(_foot.position, _foot.size)]
	for c: Cell in _cells:
		out.append(Rect2(_body.position + c.home, c.size))
	return out


func ui_overlaps() -> Array:
	var b := ui_boxes()
	var out: Array = []
	for i in b.size():
		if not _f.grow(0.5).encloses(b[i]):
			out.append(["出框", i])
		for j in range(i + 1, b.size()):
			if (b[i] as Rect2).grow(-0.5).intersects((b[j] as Rect2).grow(-0.5)):
				out.append([i, j])
	return out
