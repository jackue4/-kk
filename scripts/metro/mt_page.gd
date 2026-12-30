extends Control
## UI-01 公用套件：整屏页的壳。上下两条黑：上面返回、余额、页签、关闭，下面一句话和按钮；中间一整条是一屏屏的内容（mt_pane.gd）。
## 壳管这些：按 900 高排版再整体缩放、收手指和鼠标、切屏、一帧做一件的排队、余额滚动和飞图标、提示、发交易（economy/trade.gd）、买卖弹窗（mt_deal.gd）、停掉背后的 3D。
## 子类只要写：first() 开哪一屏、tabs_of(屏) 有哪些页签、make(屏) 造一屏、go(…) 切过去、on_tap(编号) 自己认得的按钮。
## 省的办法：每块一个控件，内容变了才重画；动的东西只改变换和透明度；停着不动整页不重画。
## 接口（level_select.gd / entry_gate.gd 认这几样）：signal closed / close() / _set_tab(名字) / next（关掉以后接着开哪页）。故意不写 class_name。

signal closed

const K := preload("res://scripts/metro/mt_kit.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const Pane := preload("res://scripts/metro/mt_pane.gd")
const Deal := preload("res://scripts/metro/mt_deal.gd")
const Finger := preload("res://scripts/metro/mt_finger.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const HEAD_H := 96.0
const FOOT_H := 100.0
const TAB_W := 172.0
const OUT_T := 0.2
const NOTE_FS := 26              # 页脚那句话和提示的字号

static var open_page: Node       # 现在开着的那页，自检和手机总控看

var font: Font                   # 老壳留下的口子：level_select 会塞字体进来，这里不用
var next := ""                   # 关掉以后接着开哪页（"shop" / "prep" / "stash" …），hud 看着办
var trade: Trade
var _root: Control               # 按 900 高排版，整体缩放
var _bg: Control
var _stage: Control              # 一屏屏的内容挂这儿
var _head: K.Section
var _foot: K.Section
var _rim: Control                # 中间那条的四个圆角，盖在内容上面、上下两条下面
var _fx: Control
var _purse: Cell
var _bar: Cell                   # 页签的槽和右上角的叉
var _mark: Cell                  # 选中的那块黄的
var _tabs: Cell
var _info: Cell
var _tip: Cell                   # 提示：盖在页脚那句话上的胶囊
var _btns: Array[Cell] = []
var _press_c: Cell
var _pane: Pane
var _port: Control               # 裁着 _pane 的框
var _old: Control                # 正在被盖掉的那屏
var _hit_tw: Tween
var _tablist: Array = []         # [[编号, 字]…]
var _tab := 0
var _seg := 0.0
var _seg_tw: Tween
var _modal: Control
var _queue: Array[Callable] = []
var _v := Vector2(1600, 900)
var _in := 0.0
var _band := Rect2()
var _k := 1.0
var _t := 0.0
var _veil: Control               # 公用转场（load_veil.gd）还盖着：先在后头摆好，菱形窗打开时这一屏才进场
var _closing := -1.0
var _started := false
var _want := {}                  # 还没开始就有人叫翻到哪一屏
var _finger: Finger              # 手指和鼠标都先过它，这里只收按下、挪、松开、断了
var _down := ""
var _hover := ""
var _at := Vector2.ZERO
var _press_p := Vector2.ZERO
var _held := false
var _drag := false
var _dragging: K.Section
var _vel := Vector2.ZERO
var _move_ms := 0
var _bal: Array[float] = [0.0, 0.0]
var _bal_tw: Tween
var _fly: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _chips: Array[Dictionary] = []       # 左下角刚到手的小胶囊
var _msg := ""
var _msg_t := 0.0
var _bad := false                # 这句提示是不是「不行」
var _foot_s := ""
var _late: Array = []            # 等着画的格子，或者 [谁的, 做什么]
var _idle: Array = []            # [谁的, 做什么]
var _idle_t := 0.0
var _hold: Array[Texture2D] = []
var _hid := false                # 主画面的 3D 是不是被这页停掉的
var _pack := false               # 吊卡的内容包到了
var _pack_held := false
var _poll := 0.0
var _relay := false              # 弹窗开着的时候改过窗口大小，收起来以后要重摆


# ==================================================================== 子类写这几个
## 一进来开哪一屏：[屏, 参数]
func first() -> Array:
	return ["", {}]


## 这一屏上面放哪组页签；同一组里切换时页签不动，换了组才翻面
func tabs_of(_key: String) -> Array:
	return []


## 这一屏对应组里的第几个
func tab_index(key: String) -> int:
	for i in _tablist.size():
		if str(_tablist[i][0]) == key:
			return i
	return 0


func make(_key: String) -> Pane:
	return Pane.new()


## 点了页签
func on_tab(id: String) -> void:
	go(id)


## 自己认得的按钮，不认得返回 false
func on_tap(_id: String, _at_: Vector2) -> bool:
	return false


## 外面叫翻到哪一页（老名字：prep / stash / shop …）
func route(_tab_: String) -> Array:
	return first()


## 按了左上角的返回
func on_back() -> void:
	close()


## 某个页签要不要红点
func tab_dot(_id: String) -> bool:
	return false


# ==================================================================== 开关
func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	open_page = self
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finger = Finger.new(_press, _move, _cancel)
	add_child(_finger)
	trade = Trade.new()
	trade.changed.connect(_account_changed)
	trade.unsure.connect(func(on: bool) -> void:
		if is_instance_valid(_modal):
			_modal.call("unsure", on)
		elif on and trade.busy():
			say("没等到准信，正在核对"))
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_root)
	_bg = sub()
	_bg.draw.connect(func() -> void:
		_bg.draw_rect(Rect2(Vector2.ZERO, _v), K.BLACK)
		_bg.draw_rect(_band, K.PANEL))
	_stage = sub()
	_rim = sub()
	_rim.draw.connect(_paint_rim)
	_head = _bars()
	_purse = _head.add(_paint_purse, Rect2())
	_bar = _head.add(_paint_bar, Rect2())
	_mark = _head.add(_paint_mark, Rect2())
	_tabs = _head.add(_paint_tabs, Rect2())
	_foot = _bars()
	_info = _foot.add(_paint_info, Rect2())
	_tip = _foot.add(_paint_tip, Rect2())
	_tip.visible = false
	_fx = sub()
	_fx.draw.connect(_draw_fx)
	_hold.resize(2)
	late(func() -> void:
		_hold[0] = MArt.icon("lingshi")
		_hold[1] = MArt.icon("star_diamond")
		for c in _btns:                  # 按钮可能先画好了，补上价钱前面的图标
			c.queue_redraw())
	late_cell(_purse)
	late_cell(_bar)
	late_cell(_mark)
	late_cell(_tabs)
	_mark.visible = false
	late(func() -> void: MArt.sheet())
	_bal = [float(Profile.lingshi()), float(Profile.diamonds())]
	_measure()
	get_viewport().size_changed.connect(_layout)
	_breathe()
	if is_instance_valid(LoadVeil.gate) and bool(LoadVeil.gate.call("covering")):
		# 入口盖好了才开的页：转场归它，上下两条直接摆好
		_veil = LoadVeil.gate
		_veil.set("adopted", true)
		LoadVeil.gate = null
		process_priority = 10      # 排在它后面走：窗开的那一帧就换成进场的样子，不先露一眼摆好的
		_hide_3d()
	else:
		_root.modulate.a = 0.0
		M.from(_head, Vector2(0, -HEAD_H), 0.24)
		M.from(_foot, Vector2(0, FOOT_H), 0.24, 0.04)
		Sfx.play("ui_page_open", -8.0)
	# 开页的人紧接着会说翻到哪一屏，等这一帧完了再摆
	_start.call_deferred()
	_load_cards()


func _start() -> void:
	if _started or not is_inside_tree():
		return
	_started = true
	var w: Array = [_want["key"], _want["arg"]] if not _want.is_empty() else first()
	go(str(w[0]), w[1], 0, 0.14)


func _exit_tree() -> void:
	if open_page == self:
		open_page = null
	_show_3d()
	if trade != null:
		trade.close()
	if _pack:
		MArt.big_out()
	_pack = false
	if _pack_held:
		_pack_held = false
		MArt.release()
	MArt.drop()


## 外面叫翻到哪一页
func _set_tab(tab: String) -> void:
	var w := route(tab)
	if not _started:
		_want = {"key": w[0], "arg": w[1]}
	else:
		go(str(w[0]), w[1])


func tab_key() -> String:
	return _pane.key if _pane != null else ""


func close() -> void:
	if _closing >= 0.0:
		return
	_closing = 0.0
	if next != "":
		# 接着开另一页：这页原样留着垫底，等公用转场盖严了由 entry_gate.gd 收走；没人接就自己走
		closed.emit()
		if closed.get_connections().is_empty():
			queue_free()
		return
	_rim.visible = false
	_show_3d()
	Sfx.play("ui_page_close", -10.0)


func _close() -> void:
	close()


## 关掉这页，接着开另一页
func leave_to(to: String) -> void:
	next = to
	close()


## 整屏都盖严了，背后的主画面不用再画
func _hide_3d() -> void:
	if not _hid and not get_tree().root.disable_3d:
		_hid = true
		get_tree().root.disable_3d = true


func _show_3d() -> void:
	if _hid:
		_hid = false
		var vp := get_tree().root if get_tree() != null else null
		if vp != null:
			vp.disable_3d = false


# ==================================================================== 排队
## 现在是哪一屏，还没有就是 0
func _who() -> int:
	return _pane.get_instance_id() if _pane != null else 0


## 这件事是谁的：匿名函数里的 self。没用到 self 的算现在这一屏的。存起来等会儿再办的事都要先记下它：
## 主人要是没了，匿名函数问 is_valid() 照样说行，一叫就跑到别的东西身上去了
func _whose(f: Callable) -> int:
	var o := f.get_object()
	return o.get_instance_id() if o is Node else _who()


## 主人还在，而且就在现在这一屏里（正被推走的旧屏、翻走的半页都不算）
func _mine(who: int) -> bool:
	var o := instance_from_id(who) as Node if who != 0 else self
	return o == self or o != null and _pane != null and (o == _pane or _pane.is_ancestor_of(o))


func late(f: Callable) -> void:
	_late.append([_whose(f), f])


func late_cell(c: Cell) -> void:
	c.held = true
	_late.append(c)


func idle(f: Callable) -> void:
	_idle.append([_whose(f), f])


## 马上要露出来了还没轮到画的，插个队
func paint_now(c: Cell) -> void:
	if c.held:
		_late.erase(c)
		_release(c)


func _release(c: Cell) -> void:
	c.held = false
	c.queue_redraw()
	for q in c.get_children():
		if q is Cell:
			(q as Cell).queue_redraw()


func _step_late() -> void:
	while not _late.is_empty():
		var n: Variant = _late.pop_front()
		if n is Array:
			if _mine(n[0]):
				(n[1] as Callable).call()
				return
		elif is_instance_valid(n):
			_release(n)
			return


## 传承吊卡在内容包里。没到之前用圆图标顶着，到了叫这一屏重画
func _load_cards() -> void:
	_pack_held = MArt.has_content()
	if not await MArt.fetch():
		_pack_held = false
		return
	if not is_inside_tree() or _closing >= 0.0:
		return
	_pack = true
	MArt.big_in()
	if _pane == null:
		return
	propagate_call("queue_redraw")      # 包是后到的：先前用位图写的大字换过来
	if _pane.has_method("cards_ready"):
		_pane.call("cards_ready")


func cards() -> bool:
	return _pack


# ==================================================================== 排版
func sub() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)
	return c


func _bars() -> K.Section:
	var c := K.Section.new()
	c.page = self
	_root.add_child(c)
	return c


static func put(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size
	if c is Cell:
		c.queue_redraw()


func _measure() -> void:
	var vs := get_viewport().get_visible_rect().size
	_k = minf(vs.x / 1600.0, vs.y / 900.0)
	_v = vs / _k
	_in = clampf((_v.x - 1600.0) * 0.5, 0.0, 70.0)
	var more := maxf(_v.y - 900.0, 0.0)
	_band = Rect2(0.0, HEAD_H + more * 0.12, _v.x, 900.0 - HEAD_H - FOOT_H + more * 0.76)
	_root.scale = Vector2(_k, _k)
	_root.size = _v
	for c: Control in [_bg, _fx]:
		c.size = _v
	_bg.queue_redraw()
	_rim.queue_redraw()
	var side := 40.0 + _in
	put(_head, Rect2(side, _band.position.y - HEAD_H, _v.x - side * 2.0, HEAD_H))
	for c: Cell in [_purse, _bar, _tabs]:
		put(c, Rect2(Vector2.ZERO, _head.size))
	put(_foot, Rect2(side, _band.end.y, _v.x - side * 2.0, FOOT_H))
	put(_info, Rect2(0.0, 0.0, 700.0, FOOT_H))
	_lay_mark()


func _layout() -> void:
	if not is_inside_tree():
		return
	_measure()
	if is_instance_valid(_modal):
		# 弹窗上的字、价钱、要发什么都是现问底下那屏的，这时候换掉那屏它就成了空壳。先只改弹窗，收起来再重摆
		_relay = true
		_modal.size = _v
		_modal.queue_redraw()
		put(_port, _band)
		_pane.scale = Vector2.ONE * maxf(_band.size.x / _pane.size.x, _band.size.y / _pane.size.y)      # 垫在底下的先撑满，别露出一条直边
	elif _pane != null:
		_swap(_pane.key, _pane.keep(), 0, -1.0)
	refresh_bars()


func view() -> Vector2:
	return _v


func inset() -> float:
	return _in


func band() -> Rect2:
	return _band


## 那一屏里的坐标换成整页的
func at_of(p: Vector2) -> Vector2:
	return _band.position + p


func pane() -> Pane:
	return _pane


# ==================================================================== 切屏
## 切到另一屏。dir > 0 往右边的页签走；0 自己算；wait 是进场前等几秒
func go(key: String, arg := {}, dir := 0, wait := 0.0) -> void:
	if not _started:
		_want = {"key": key, "arg": arg}
		return
	if _busy_modal():      # 弹窗里的价钱和要发什么都是现问这一屏的，不能在它眼皮底下换屏
		if str(_modal.get("st")) != "ask":
			after_modal(go.bind(key, arg, dir, wait))
			return
		_modal.hide()          # 可能就是它自己的按钮叫过来的，不能当场删
		_modal.process_mode = Node.PROCESS_MODE_DISABLED
		_modal.queue_free()
		_modal = null
	var set_ := tabs_of(key)
	var was := _tab
	var flip := set_ != _tablist
	_tablist = set_
	_tab = tab_index(key)
	if _pane != null and _pane.key == key and arg.is_empty():
		return
	if dir == 0:
		dir = 1 if _tab >= was else -1
	if _pane != null:
		Sfx.play("ui_tab", -8.0)
		Sfx.play("dodge", -17.0)
	_swap(key, arg, dir, wait)
	if flip:
		_tabs.hits.clear()       # 换了一组，旧的点击范围要等重画才换掉：同一帧里又点一下，别认成新页签
		_flip_tabs()
	else:
		_slide()
	refresh_bars(true)


func _slide() -> void:
	if _seg_tw != null:
		_seg_tw.kill()
	_seg_tw = M.tw(_mark)
	_seg_tw.tween_method(_seg_to, _seg, float(_tab), 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_seg_tw.tween_callback(_seg_to.bind(float(_tab), true))


## 同一屏里换了一格（养成的三样、三把武器）：只挪页签上那块黄的
func mark_tab() -> void:
	_tab = tab_index(_pane.key)
	Sfx.play("ui_tab", -8.0)
	_slide()


## wait < 0 直接摆好（改窗口大小、数据整个换了）
func _swap(key: String, arg: Dictionary, dir: int, wait: float) -> void:
	var from := _pane
	var was := _port
	_settle()
	_pane = make(key)
	_pane.key = key
	_pane.page = self
	_pane.inset = _in
	_pane.size = _band.size
	_port = Control.new()
	_port.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_port.clip_contents = true
	_port.position = _band.position
	_port.size = _band.size
	_port.add_child(_pane)
	_stage.add_child(_port)
	if is_instance_valid(was):
		_late = _late.filter(func(q: Variant) -> bool: return _mine(q[0]) if q is Array else is_instance_valid(q) and not was.is_ancestor_of(q))
		_idle = _idle.filter(func(q: Array) -> bool: return _mine(q[0]))
		if wait < 0.0:
			was.free()
		else:
			_old = was
			if not from.leave(key):
				_shove(was, dir)
	_pane.build(arg)
	if wait < 0.0:
		return
	if _veil == null:
		_arrive(dir, wait)
	for c: Cell in _pane.cells:
		late_cell(c)


func _arrive(dir: int, wait: float) -> void:
	_pane.enter(dir, wait)
	_hit_tw = M.after(_root, wait + _pane.hit_t(), func() -> void:
		_drop_old()
		Sfx.play("thud", -16.0)
		if not _btns.is_empty() and _btns[0].visible:
			_btns[0].pivot_offset = _btns[0].size * 0.5
			M.pop(_btns[0], Vector2(1.07, 0.9), 0.24))


## 盖着的时候把整页画好（没人看，一帧多做几件），好了叫它开窗；窗一开这一屏进场
func _step_veil() -> void:
	if not is_instance_valid(_veil) or not bool(_veil.call("covering")):
		_veil = null
		if _pane != null:
			_arrive(1, 0.06)
		return
	for i in 2:
		_step_late()
	# 吊卡的包正在来就等一等，别开了窗再从圆图标跳成卡
	if _started and _late.is_empty() and (_pack or not _pack_held or _t > 1.2):
		_veil.call("finish")


func _settle() -> void:
	if _hit_tw != null:
		_hit_tw.kill()
	_drop_old()


func _drop_old() -> void:
	if is_instance_valid(_old):
		_old.queue_free()
	_old = null


## 旧的那屏压暗、被往新屏来的方向顶开
func _shove(c: Control, dir: int) -> void:
	var tw := M.tw(c).set_parallel()
	tw.tween_property(c, "modulate", Color(0.42, 0.48, 0.66), 0.08)
	tw.tween_property(c, "position:x", c.position.x - 110.0 * float(dir), 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## 换了一组页签：整条翻个面
func _flip_tabs() -> void:
	if _seg_tw != null:
		_seg_tw.kill()
	_seg = float(_tab)
	_lay_mark()
	_bar.queue_redraw()
	_tabs.queue_redraw()
	_mark.visible = not _tablist.is_empty()
	for c: Cell in [_bar, _tabs, _mark]:
		var r := _seg_rect()
		c.pivot_offset = r.get_center() - c.position
		M.pop(c, Vector2(1.0, 0.02), 0.24)


func _seg_rect() -> Rect2:
	var w := maxf(TAB_W * float(_tablist.size()), 1.0)
	return Rect2(_head.size.x - 84.0 - w, 19.0, w, 58.0)


func _lay_mark() -> void:
	var s := _seg_rect()
	put(_mark, Rect2(0.0, s.position.y - 5.0, TAB_W + 14.0, s.size.y + 10.0))
	_mark.pivot_offset = _mark.size * 0.5
	_seg_to(float(_tab), true)


func _seg_to(v: float, still := false) -> void:
	var k := 0.0 if still else minf(absf(v - _seg) * 1.6, 0.45)
	_seg = v
	_mark.position.x = _seg_rect().position.x + TAB_W * v - 7.0
	_mark.zoom = Vector2(1.0 + k, 1.0 - k * 0.3)
	_tabs.queue_redraw()


func _breathe() -> void:
	var tw := M.tw(_mark).set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(_mark, "self_modulate", K.GO_L / K.GO, 1.5).set_delay(0.4)
	tw.tween_property(_mark, "self_modulate", Color.WHITE, 1.5)


# ==================================================================== 上下两条
func _pill_x() -> Array[float]:
	var x := 84.0 if _pane != null and _pane.has_back() else 0.0
	var out: Array[float] = [0.0, 0.0]
	for i in 2:
		out[i] = x
		x += 44.0 + K.width(VK.fmt_int(int(_bal[i])), 24) + 34.0
	return out


func _paint_purse(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var y := sz.y * 0.5
	if _pane != null and _pane.has_back():
		var bc := Vector2(28.0, y)
		_round(pen, bc, "back", c)
		pen.draw_polyline(PackedVector2Array([bc + Vector2(5, -10), bc + Vector2(-5, 0), bc + Vector2(5, 10)]), Color.WHITE, 5.0)
	var px := _pill_x()
	for i in 2:
		pen.icon(_hold[i], Vector2(px[i] + 18.0, y), 36.0)
		K.flat(pen, VK.fmt_int(int(_bal[i])), px[i] + 44.0, y, 24)


func _paint_bar(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	if not _tablist.is_empty():
		var s := _seg_rect()
		pen.poly(Cap.rr(s, 999.0), K.WIRE)
		pen.poly(Cap.rr(s.grow(-2.0), 999.0), K.BLACK)
	var xc := Vector2(sz.x - 28.0, sz.y * 0.5)
	_round(pen, xc, "close", c)
	pen.draw_line(xc + Vector2(-8, -8), xc + Vector2(8, 8), Color.WHITE, 4.5)
	pen.draw_line(xc + Vector2(8, -8), xc + Vector2(-8, 8), Color.WHITE, 4.5)


func _paint_mark(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.plate(pen, K.tilt(Rect2(6.0, 0.0, sz.x - 12.0, sz.y), 999.0, 0.16), K.GO, K.HOT, Vector2(4.0, 4.0))


func _paint_tabs(pen: HK.Pen, _sz: Vector2, c: Cell) -> void:
	var s := _seg_rect()
	for i in _tablist.size():
		var q := Rect2(s.position.x + TAB_W * float(i), s.position.y, TAB_W, s.size.y)
		var on := clampf(1.0 - absf(_seg - float(i)) * 1.6, 0.0, 1.0)
		var id := str(_tablist[i][0])
		var tw := K.flat(pen, str(_tablist[i][1]), q.get_center().x, q.get_center().y, 25, (Color.WHITE if _hover == "tab:" + id else K.TXT_SUB).lerp(K.INK, on), 1)
		if tab_dot(id) and i != _tab:
			pen.circle(q.get_center() + Vector2(tw * 0.5 + 12.0, -12.0), 6.5, Cap.BADGE)
		c.hits.append(["tab:" + id, q.grow_individual(0.0, 6.0, 0.0, 6.0)])


## 黑底描边的圆按钮
func _round(pen: HK.Pen, at: Vector2, id: String, c: Cell) -> void:
	pen.circle(at, 28.0, K.WIRE)
	pen.circle(at, 26.0, Color("2c2f38") if _down == id else K.BLACK)
	c.hits.append([id, Rect2(at - Vector2(36, 36), Vector2(72, 72))])


func _paint_info(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if _foot_s != "":
		K.fit(pen, _foot_s, 0.0, sz.y * 0.5, NOTE_FS, sz.x, K.TXT_SUB)


func _paint_tip(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if _msg == "" or sz.x < 40.0:
		return
	var r := Rect2(0.0, sz.y * 0.5 - 29.0, sz.x - 4.0, 58.0)
	pen.poly(Transform2D(0.0, Vector2(4.0, 5.0)) * Cap.rr(r, 999.0), K.HOT if _bad else VK.ACCENT)
	pen.poly(Cap.rr(r, 999.0), K.HEAD)
	K.fit(pen, _msg, r.get_center().x, r.get_center().y, NOTE_FS, r.size.x - 40.0, K.INK, 1)


## 胶囊跟着字走，放不下就到按钮跟前为止
func _lay_tip() -> void:
	put(_tip, Rect2(0.0, 0.0, minf(K.width(_msg, NOTE_FS) + 60.0, _info.size.x), FOOT_H))
	_tip.pivot_offset = Vector2(minf(_tip.size.x * 0.5, 90.0), FOOT_H * 0.5)


## 余额、页签、页脚。hop = 换了屏，换样子的按钮翻个面
func refresh_bars(hop := false) -> void:
	_purse.queue_redraw()
	_tabs.queue_redraw()
	var s := _pane.note() if _pane != null else ""
	if s != _foot_s:
		_foot_s = s
		_info.queue_redraw()
	_fill_foot(hop)


func _paint_rim() -> void:
	var pen := HK.Pen.new()
	for i in 4:
		K.bite(pen, Vector2(_band.position.x if i in [0, 3] else _band.end.x, _band.position.y if i < 2 else _band.end.y), i, K.SHEET, K.BLACK)
	pen.flush(_rim)


## 页脚的按钮：[编号, 字, 样子, 多宽, 角标, 多少信用点]，从右往左
func _fill_foot(hop := false) -> void:
	var list: Array = _pane.actions() if _pane != null else []
	while _btns.size() < list.size():
		_btns.append(_foot.add(_paint_btn, Rect2()))
	var x := _foot.size.x
	for i in _btns.size():
		var c := _btns[i]
		c.visible = i < list.size()
		if not c.visible:
			c.e = null
			c.at = ""
			c.hits.clear()
			continue
		var e: Array = list[i]
		var w := float(e[3]) if e.size() > 3 else 200.0
		var r := Rect2(x - w, (FOOT_H - 64.0) * 0.5, w, 64.0)
		x = r.position.x - 16.0
		if c.position != r.position or c.size != r.size:
			c.position = r.position
			c.size = r.size
			c.queue_redraw()
		var now: Array = [str(e[0]), str(e[1]), str(e[2]), w, int(e[4]) if e.size() > 4 else 0, _down == str(e[0]) and str(e[0]) != "", int(e[5]) if e.size() > 5 else 0]
		if c.e is Array and c.e == now:
			continue
		var was: Array = c.e if c.e is Array else []
		if was.is_empty() or was[0] != now[0]:
			c.hits.clear()
		c.e = now
		c.at = str(e[0])
		c.queue_redraw()
		if hop and (was.is_empty() or was[1] != now[1]):
			c.pivot_offset = c.size * 0.5
			M.pop(c, Vector2(1.0, 0.02), 0.22, 0.03 * float(i))
	# 左边那句话让着按钮
	if _info.size.x != maxf(x - 10.0, 0.0):
		_info.size.x = maxf(x - 10.0, 0.0)
		_info.queue_redraw()
		if _tip.visible:
			_lay_tip()


func _paint_btn(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	if not c.e is Array:
		return
	var e: Array = c.e
	var r := Rect2(Vector2.ZERO, sz)
	if str(e[2]) in ["hot", "go"]:
		pen.poly(Transform2D(0.0, Vector2(4.0, 5.0)) * Cap.rr(r, 999.0), K.GO if str(e[2]) == "hot" else K.HOT)
	var cost := int(e[6])
	K.btn(pen, r, str(e[1]) if cost == 0 else "", 25, str(e[2]), bool(e[5]))
	if cost > 0:
		var n := VK.fmt_int(cost)
		var a := K.width(str(e[1]), 25)
		var x := (sz.x - a - K.width(n, 24) - 50.0) * 0.5
		var off := str(e[2]) in ["off", "dead"]
		var ink := K.INK if str(e[2]) in ["hot", "go", "light", "soft"] else Color.WHITE
		if off:
			ink = K.TXT_OFF if str(e[2]) == "off" else K.GONE
		K.flat(pen, str(e[1]), x, sz.y * 0.5, 25, ink)
		pen.icon(_hold[0], Vector2(x + a + 29.0, sz.y * 0.5), 32.0, Color(1, 1, 1, 0.4 if off else 1.0))
		K.flat(pen, n, x + a + 50.0, sz.y * 0.5, 24, ink)
	if int(e[4]) > 0:
		Cap.badge(pen, Vector2(sz.x - 14.0, 5.0), str(mini(int(e[4]), 99)), 15.0)
	if str(e[0]) != "":
		c.hits.append([str(e[0]), r.grow_individual(6.0, 8.0, 6.0, 8.0)])


# ==================================================================== 每帧
func _process(dt: float) -> void:
	_t += dt
	M.step(dt)
	trade.tick(dt)
	if _closing >= 0.0 and next != "":
		return
	if _closing >= 0.0:
		_closing += dt / OUT_T
		var q := clampf(_closing, 0.0, 1.0)
		var go_ := q * q
		_root.modulate.a = 1.0 - clampf((q - 0.4) / 0.6, 0.0, 1.0)
		_head.position.y = _band.position.y - HEAD_H * (1.0 + go_ * 1.4)
		_foot.position.y = _band.end.y + FOOT_H * go_ * 1.4
		_stage.position.x = _v.x * 0.3 * go_
		if _closing >= 1.0:
			set_process(false)
			closed.emit()
			queue_free()
		return
	if _veil != null:
		_step_veil()
	if not _late.is_empty():
		_step_late()
	elif not _idle.is_empty() and _t > 0.9 and _fly.is_empty():
		_idle_t += dt
		if _idle_t > 0.05:
			_idle_t = 0.0
			var q: Array = _idle.pop_front()
			if _mine(q[0]):
				(q[1] as Callable).call()
	if _root.modulate.a < 1.0:
		_root.modulate.a = minf(_t / 0.16, 1.0)
		if _root.modulate.a >= 1.0:
			_hide_3d()
	if _pane != null:
		_pane.tick(dt)
	var fx := false
	if not _sparks.is_empty():
		for p: Dictionary in _sparks:
			p["t"] = float(p["t"]) + dt
		fx = true
	if not _fly.is_empty():
		_step_fly(dt)
	if not _chips.is_empty():
		for p: Dictionary in _chips:
			p["t"] = float(p["t"]) + dt
		_chips = _chips.filter(func(p: Dictionary) -> bool: return float(p["t"]) < 2.6)
		fx = true
	if _msg_t > 0.0:
		# 只改透明度，两块都不重画
		_msg_t -= dt
		var a := clampf(_msg_t * 5.0, 0.0, 1.0)
		_tip.self_modulate.a = a
		_info.self_modulate.a = 1.0 - a
		_tip.visible = _msg_t > 0.0
	if fx:
		_fx.queue_redraw()
	if _relay and not is_instance_valid(_modal):
		_relay = false
		_layout()
	if not is_instance_valid(_modal) and not _queue.is_empty() and _t > 0.4 and _veil == null:
		(_queue.pop_front() as Callable).call()
	_poll -= dt
	if _poll <= 0.0:
		_poll = 0.5
		if _pane != null:
			var s := _pane.note()
			if s != _foot_s:
				refresh_bars()
		if not is_instance_valid(_modal) and _fly.is_empty():
			roll()               # 弹窗开着时不滚（钱要等飞过去才跳），关掉以后补上


## 账号换了一版：不管是这页办的还是别处动的，余额和这一屏都跟着变
func _account_changed() -> void:
	if _closing >= 0.0 or _pane == null:
		return
	_pane.sync({})
	refresh_bars()
	if not is_instance_valid(_modal):
		roll()
		return
	if str(_modal.get("st")) == "ask":
		roll()
	_modal.call("recheck")


# ==================================================================== 飞图标、溅、提示
func spray(tex: Texture2D, n: int, at: Vector2, to: Vector2, a := 46.0, b := 34.0) -> void:
	for j in n:
		var side := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 0.2)) * 130.0
		_fly.append({"tex": tex, "a": at, "b": at + side, "c": to, "t": -0.035 * float(j), "s": [a, b]})


## 信用点飞进余额，落地时数才跳
func spray_money(at: Vector2) -> void:
	spray(_hold[0], 8, at, _head.position + Vector2(_pill_x()[0] + 18.0, HEAD_H * 0.5))


func _step_fly(dt: float) -> void:
	var alive: Array[Dictionary] = []
	for p: Dictionary in _fly:
		p["t"] = float(p["t"]) + dt / 0.6
		if float(p["t"]) < 1.0:
			alive.append(p)
	if alive.size() < _fly.size():
		if not (_bal_tw != null and _bal_tw.is_valid()):
			_purse.pivot_offset = Vector2(120.0, HEAD_H * 0.5)
			M.pop(_purse, Vector2(1.05, 1.05), 0.3)
		roll()
	_fly = alive
	_fx.queue_redraw()


## 余额滚到现在的数
func roll() -> void:
	if _bal_tw != null and _bal_tw.is_valid() and _bal_tw.is_running() or not Trade.loaded():
		return
	var to: Array[float] = [float(Profile.lingshi()), float(Profile.diamonds())]
	if to == _bal:
		return
	var was := _bal.duplicate()
	Sfx.play("ui_count", -12.0)
	_bal_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bal_tw.tween_method(func(v: float) -> void:
		_bal[0] = roundf(lerpf(was[0], to[0], v))
		_bal[1] = roundf(lerpf(was[1], to[1], v))
		_purse.queue_redraw(), 0.0, 1.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_bal_tw.finished.connect(func() -> void: roll.call_deferred())


func burst(at: Vector2, wait := 0.0, cols: Array = [K.GO, K.HOT, Color.WHITE]) -> void:
	_sparks.append({"at": at, "t": -wait, "big": true, "c": cols})


## 左下角冒一排小胶囊：刚到手的、刚花掉的。list = [[图, 字]…]
func chips(list: Array) -> void:
	for i in mini(list.size(), 4):
		_chips.append({"tex": list[i][0], "s": str(list[i][1]), "t": -0.07 * float(i), "i": i})
	_fx.queue_redraw()


## 一句提示，盖在页脚那句话上弹出来，两秒就走。不挡中间的东西
func say(s: String, bad := false) -> void:
	_msg = s
	_msg_t = 2.0
	_bad = bad
	_tip.visible = true
	_tip.self_modulate.a = 1.0
	_info.self_modulate.a = 0.0
	_lay_tip()
	M.pop(_tip, Vector2(0.6, 0.45), 0.28)
	if bad:
		var t := M.tw(_tip)
		for x: float in [18.0, -11.0, 6.0, 0.0]:
			t.tween_property(_tip, "slip", Vector2(x, 0.0), 0.05)
	else:
		M.from(_tip, Vector2(-40.0, 0.0), 0.24)


func deny(s: String) -> void:
	Sfx.play("ui_deny", -9.0)
	say(s, true)


func _draw_fx() -> void:
	var pen := HK.Pen.new()
	_sparks = _sparks.filter(func(p: Dictionary) -> bool: return M.spark(pen, p["at"], p["t"], p["big"], p["c"]))
	for p: Dictionary in _fly:
		var t := float(p["t"])
		if t <= 0.0:
			continue
		var e := t * t * (3.0 - 2.0 * t)
		var q := (p["a"] as Vector2).lerp(p["b"], M.oc(minf(t * 2.4, 1.0))).lerp(p["c"], e * e)
		pen.icon(p["tex"], q, lerpf(float(p["s"][0]), float(p["s"][1]), e), Color(1, 1, 1, minf(t * 8.0, 1.0)))
	for p: Dictionary in _chips:
		var t := float(p["t"])
		if t <= 0.0:
			continue
		var a := minf(t * 7.0, 1.0) * clampf((2.6 - t) * 4.0, 0.0, 1.0)
		var w := K.width(str(p["s"]), 20) + 74.0
		var r := Rect2(40.0 + _in - 60.0 * (1.0 - M.oc(t * 5.0)), _band.end.y - 62.0 - 58.0 * float(p["i"]), w, 48.0)
		pen.poly(Cap.rr(r, 999.0), Color(K.BLACK, 0.92 * a))
		pen.icon(p["tex"], r.position + Vector2(28.0, 24.0), 36.0, Color(1, 1, 1, a))
		K.flat(pen, str(p["s"]), r.position.x + 52.0, r.get_center().y, 20, Color(1, 1, 1, a))
	pen.flush(_fx)


# ==================================================================== 交易
## 不用问的小动作（穿脱、上锁、挪格子、换剑光）：点了就办，办成了叫 then(回执)。
## 等回执的时候翻到别的屏去了，账照样跟着变，then 不叫：那是走掉那屏的收尾
func run(op: String, args: Array, then := Callable()) -> bool:
	var who := _who()
	var whose := _whose(then)
	var no := trade.run(op, args, func(r: Dictionary) -> void:
		if not is_inside_tree() or _closing >= 0.0:
			return
		if not bool(r["ok"]):
			deny(str(r["text"]))
		_pane.sync(r if who == _who() else {})
		refresh_bars()
		roll()
		if is_instance_valid(_modal):
			_modal.call("recheck")   # 等回执的时候又点开了一张：上面写的还是旧样子
		if bool(r["ok"]) and _mine(whose) and then.is_valid():
			then.call(r))
	if no != "":
		deny(Trade.say(no))
		return false
	return true


## 开一张买卖弹窗，spec 见 mt_deal.gd
func deal(spec: Dictionary) -> Deal:
	var m := Deal.new()
	m.page = self
	_mount(m)
	m.open(spec, _at)
	return m


func balance(coin: String) -> int:
	return Profile.lingshi() if coin == "lingshi" else Profile.diamonds()


## 弹窗里那笔成了：这一屏跟着变，进账从条上飞进余额，出账直接滚下去
func deal_done(r: Dictionary, at: Vector2) -> void:
	_pane.sync(r)
	refresh_bars()
	if int(r.get("credits", 0)) > 0:
		spray_money(at)
	else:
		roll()


## 一个弹窗关了再开下一个
func after_modal(f: Callable) -> void:
	_queue.append(f)


func _mount(m: Control) -> void:
	if is_instance_valid(_modal):
		_modal.queue_free()
	_modal = m
	m.size = _v
	_root.add_child(m)
	_root.move_child(_fx, -1)


func modal() -> Control:
	return _modal if is_instance_valid(_modal) else null


# ==================================================================== 操作
## 点了哪一项；自检也从这里点
func tap(id: String, at := Vector2(800, 450)) -> void:
	match id:
		"":
			return
		"close":
			close()
		"back":
			Sfx.play("ui_back", -9.0)
			on_back()
		_:
			if id.begins_with("tab:"):
				on_tab(id.trim_prefix("tab:"))
			elif not on_tap(id, at) and _pane != null:
				_pane.tap(id, at - _band.position)


func _busy_modal() -> bool:
	return is_instance_valid(_modal) and float(_modal.get("_out")) < 0.0


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e is InputEventKey:
		var ke := e as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_ESCAPE and _closing < 0.0:
			if is_instance_valid(_modal):
				_modal.call("shut")      # 正在收的也归它：连按两下别把整页关了
			elif _pane != null and _pane.esc():
				pass
			elif _pane != null and _pane.has_back():
				tap("back")
			else:
				close()
			get_viewport().set_input_as_handled()
		elif ke.pressed and _closing < 0.0 and ke.physical_keycode in [KEY_M, KEY_B]:
			get_viewport().set_input_as_handled()
		return
	if _closing >= 0.0:
		return
	if not _finger.read(e):
		return
	get_viewport().set_input_as_handled()
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var d := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
		if _busy_modal():
			_modal.call("wheel", d)
		elif _pane != null and not is_instance_valid(_modal):
			_pane.wheel(d)


## 点到了什么：[编号, 中心（整页坐标）]
func _hit(p: Vector2) -> Array:
	for s: K.Section in [_head, _foot]:
		var h := s.hit(p - s.position)
		if str(h[0]) != "":
			return [h[0], s.position + (h[1] as Vector2)]
	if _pane != null and _band.has_point(p):
		var h := _pane.hit(p - _band.position)
		if str(h[0]) != "":
			return [h[0], _band.position + (h[1] as Vector2)]
	return ["", Vector2.ZERO]


## 页面上按着的、拖着的都放掉，不算点
func _drop_press() -> void:
	var id := _down
	_down = ""
	_held = false
	if _press_c != null:
		M.press(_press_c, false)
		_press_c = null
	if _drag:
		_drag = false
		_pane.let_go(Vector2.ZERO)
	_touch(id)


## 没松开就断了（上滑回桌面、来电、断线层盖上来、切走窗口）：当没按过
func _cancel() -> void:
	_drop_press()
	if is_instance_valid(_modal):
		_modal.call("cancel")


func _press(screen: Vector2, down: bool) -> void:
	var p := screen / _k
	if down and _finger.touching():
		_hover_to("")            # 换手指来点了，鼠标停过的那颗别一直亮着
	if is_instance_valid(_modal):
		_at = p
		_drop_press()
		# 正在收的那零点几秒谁都点不到：穿到底下会又弹一张，把它没做完的收尾顶掉
		if _busy_modal():
			_modal.call("press" if down else "release", p)
		return
	if down:
		if _veil != null:
			return
		_down = str(_hit(p)[0])
		_press_p = p
		_at = p
		_held = true
		_drag = false
		_vel = Vector2.ZERO
		if _pane != null:
			_pane.hold(p - _band.position, _down)
		for c: Cell in _btns:
			if _down != "" and c.at == _down:
				_press_c = c
				M.press(c, true)
	else:
		_held = false
		if _press_c != null:
			M.press(_press_c, false)
			_press_c = null
		if _drag:
			_drag = false
			_pane.let_go(_vel if Time.get_ticks_msec() - _move_ms < 80 else Vector2.ZERO)
		var id := _down
		_down = ""
		var h := _hit(p)
		if id != "" and id == str(h[0]) and _t > 0.3:
			_sparks.append({"at": p, "t": 0.0, "big": false, "c": [K.GO, Color.WHITE]})
			tap(id, h[1])
		_touch(id)
		return
	_touch(_down)


## 按下、松开只重画那颗按钮所在的一块
func _touch(id: String) -> void:
	match id:
		"":
			return
		"back":
			_purse.queue_redraw()
		"close":
			_bar.queue_redraw()
	_fill_foot()
	if _pane != null and _pane.has_method("hover"):
		_pane.call("hover", id)


func _move(screen: Vector2) -> void:
	var p := screen / _k
	if is_instance_valid(_modal):
		if _busy_modal():
			_modal.call("move", p)
		return
	if _held and _pane != null:
		var d := p - _at
		if _drag or p.distance_to(_press_p) > 14.0:
			if _pane.pull(_press_p - _band.position, d):
				_drag = true
				var was := _down
				_down = ""
				_touch(was)
				_vel = _vel.lerp(d / maxf(get_process_delta_time(), 0.004), 0.4)
				_move_ms = Time.get_ticks_msec()
		_at = p
		if _drag:
			return
	if not _finger.touching():
		_hover_to(str(_hit(p)[0]))


func _hover_to(h: String) -> void:
	if h == _hover:
		return
	if h.begins_with("tab:") or _hover.begins_with("tab:"):
		_tabs.queue_redraw()
	var old := _hover
	_hover = h
	if _pane != null and _pane.has_method("hover"):
		_pane.call("hover", old)
		_pane.call("hover", h)


## 0 平常 / 1 鼠标在上面 / 2 按着
func hot(id: String) -> int:
	return 2 if _down == id and id != "" else (1 if _hover == id and id != "" else 0)


# ==================================================================== 自检用
## 还有没有没画完、没停稳的
func settled() -> bool:
	return _veil == null and _late.is_empty() and _t > 0.5 and not is_instance_valid(_old) and _fly.is_empty()
