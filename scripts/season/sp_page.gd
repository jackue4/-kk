extends CanvasLayer
## SEASON-01 都市计划：整屏页。上下两条黑：上面余额和页签，下面倒计时和按钮；中间一整条平铺到两边，左边是蓝牌子和票（等级、本周经验），
## 右边是三栏之一（sp_track / sp_tasks / sp_gifts）。底子干净（用户 2026-12-29：背景太花，看不清重点），只留一层很浅的单色印花。
## 购买页（sp_shop.gd）和弹窗（sp_modal.gd）盖在上面。数据只从 sp_data.gd 拿，动作只发意图（account_actions.submit_season），
## 给了什么、升到几级都等服务端回执。奖励飞、经验条涨只是表现。
## 切页（用户 2026-12-29：要有冲劲，照参考视频）：旧的那栏压暗、顶开，新的一栏用自己的办法冲进来（各栏的 enter），
## 到站那一下票、鸽子标、底下的大按钮跟着一震（_answer）。
## 省的办法：每块一个控件，内容变了才重画；动的东西只改位置和透明度。大图从内容包一帧取一张，没到时页面照样能用。
## 开关归 scripts/phone/ph_ctl.gd 管（鼠标、虚化、停 3D、断线收起）。故意不写 class_name。

signal closed(to_phone: bool)
signal switched(to: String)      # 去别的页（"quest" / "shop" / "prep"），总控接着开

const S := preload("res://scripts/season/sp_data.gd")
const K := preload("res://scripts/season/sp_kit.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Art := preload("res://scripts/season/sp_art.gd")
const Track := preload("res://scripts/season/sp_track.gd")
const Tasks := preload("res://scripts/season/sp_tasks.gd")
const Gifts := preload("res://scripts/season/sp_gifts.gd")
const Shop := preload("res://scripts/season/sp_shop.gd")
const Modal := preload("res://scripts/season/sp_modal.gd")
const PickModal := preload("res://scripts/dailyquest/dq_modal.gd")
const Finger := preload("res://scripts/metro/mt_finger.gd")
const Actions := preload("res://scripts/net_v2/account_actions.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const D := S.D
const Profile := S.Profile
const Cap := K.Cap
const VK := K.VK
const HK := K.HK
const Cell := K.Cell
const M := K.M

const LEFT_W := 320.0
const HEAD_H := 96.0
const FOOT_H := 100.0
const TICKET := Vector2(272.0, 412.0)
const OUT_T := 0.22
## 每一栏进来以后多久「到站」那一下：[等级回馈, 都市任务, 都市赠礼]。旧的那页在这一刻收走，票、鸽子、按钮跟着一震
const HIT: Array[float] = [0.27, 0.23, 0.3]

static var last_tab := 0

var from_phone := false
var from := Rect2()              # 手机在屏幕上的位置，总控统一塞进来的，这页不用
var want := ""                   # 开到哪一页："tasks" 直接到都市任务

var _root: Control               # 按 900 高排版，整体缩放
var _bg: Control
var _rim: Control                 # 中间那条的四个圆角，盖在内容上面、上下两条下面
var _left: K.Section             # 牌子底、鸽子标、票
var _head: K.Section             # 余额、页签的槽、选中的那块、页签的字
var _foot: K.Section             # 倒计时、一颗颗按钮
var _purse: Cell
var _bar: Cell
var _mark: Cell                  # 页签里选中的那块黄的
var _tabs: Cell
var _board: Cell
var _crest: Cell
var _wings: Array[Cell] = []     # 鸽子标的两只翅膀，单独能扇
var _ticket: Cell
var _meter: Cell                 # 票上会动的那块：圆环、经验、等级
var _tk_slip: Tween              # 票正在落、正在晃
var _tk_turn: Tween
var _clock: Cell
var _btns: Array[Cell] = []
var _glint: Cell                 # 解锁按钮上隔一会儿扫过去的一道光
var _glint_t := 0.0
var _press_c: Cell               # 按下去缩着的那颗
var _fx: Control
var _rib_box: Control            # 围巾只在这个框里露
var _rib: M.Ribbon
var _wipe_tw: Tween
var _hit_tw: Tween
var _port: Control               # 裁着 _sec 的框，露多少由各栏自己拉
var _old: Control                # 正在被盖掉的那页，最多留一页
var _tab_t := 0.0                # 这一栏开了多久
var _lane := false               # 刚解锁：回到等级那栏时放一遍「这排归你了」
var _sec: K.Section
var _sec_at := Rect2()           # 那一栏最后停在哪儿，滑进来时自己会偏一点
var _shop: K.Section
var _shop_port: Control
var _rise: Tween                 # 购买页正在升
var _modal: Control
var _queue: Array[Callable] = []      # 一个弹窗关了再弹下一个
var _act: Actions
var _s := {}
var _stamp := 0
var _tab := 0
var _seg := 0.0
var _seg_tw: Tween
var _v := Vector2(1600, 900)
var _in := 0.0                   # 屏幕比 16:9 宽时两头让出来的一截，躲开刘海
var _band := Rect2()             # 中间那一整条
var _ring := Vector2.ZERO        # 等级圆环在牌子上的位置，经验往这儿飞
var _k := 1.0
var _t := 0.0
var _started := false                 # 开头要用的都画好了，动作可以走了
var _veil: Control                    # 公用转场（load_veil.gd）还盖着：先在后头全画好，菱形窗打开时才进场
var _pop_at := 0.0               # 领到的闪光先亮一下，弹窗等到这时候
var _mute_ms := 0                # 上一层刚在这儿关掉：同一处紧跟着的第二下不算，免得点穿
var _mute_p := Vector2.ZERO
var _closing := -1.0
var _to_phone := false
var _finger: Finger              # 手指和鼠标都先过它（metro/mt_finger.gd）
var _down := ""
var _down_in: Object             # 按下时在哪一层
var _hover := ""
var _at := Vector2.ZERO
var _press_p := Vector2.ZERO
var _held := false
var _drag := false
var _vel := 0.0
var _wait := ""                  # 等回执的那一项
var _wait_at := Vector2.ZERO     # 奖励从哪儿飞出来
var _bal: Array[float] = [0.0, 0.0, 0.0]      # 星钻、信用点、觉醒碎片
var _bal_tw: Tween
var _lv := 0.0                   # 票上显示的等级，小数部分是经验条
var _lv_tw: Tween
var _fly: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []      # 点到、领到溅开的
var _poll := 0.0
var _foot_s := ""
var _msg := ""
var _msg_t := 0.0
var _asked_ms := -60000
var _seen_due := false
var _pack := false               # 内容包到了，能取图
var _pack_held := false          # 向内容包借了一份，不管到没到，关页时都要还
var _slides: Array[Tween] = []   # 还在滑的几块，改窗口大小时先停
var _move_ms := 0                # 手指上一次动是什么时候
var _tex := {}                   # 大图，名字 → 贴图
var _late: Array = []            # 排队一帧做一件的：Callable，或者等着画的 Cell
var _idle: Array[Callable] = []  # 都忙完了才做的：先把后面要用的小图标读好
var _idle_t := 0.0
const COIN: Array[int] = [0, 1, 5]     # 三样余额的图在 _hold 里排第几
var _hold: Array[Texture2D] = []      # 画的贴图要一直拿着，画完没人引用会当场释放


func _init() -> void:
	layer = 63
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	S.page_open = true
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
	_bg = _sub()
	_bg.draw.connect(_draw_bg)
	_left = _bars()
	_board = _left.add(_paint_board, Rect2())
	for i in 2:
		_wings.append(_left.add(_paint_wing, Rect2()))
		_wings[i].i = -2 - i      # 负的：不是等级列，排队时别当成一对放
	_crest = _left.add(_paint_crest, Rect2())
	_rib_box = _sub()
	_rib_box.clip_contents = true
	_rib = M.Ribbon.new()
	_rib_box.add_child(_rib)
	_ticket = _left.add(_paint_ticket, Rect2())
	_meter = Cell.new()
	_meter.paint = _paint_meter
	_ticket.add_child(_meter)
	_rim = _sub()
	_rim.draw.connect(_draw_rim)
	_head = _bars()
	_purse = _head.add(_paint_purse, Rect2())
	_bar = _head.add(_paint_bar, Rect2())
	_mark = _head.add(_paint_mark, Rect2())
	_tabs = _head.add(_paint_tabs, Rect2())
	_foot = _bars()
	_clock = _foot.add(_paint_clock, Rect2())
	_fx = _sub()
	_fx.draw.connect(_draw_fx)
	# 贴图和各块一帧做一件，免得开页那一帧卡住。头四步趁底色淡进来时做：动起来以后才不用读图，左边的牌子一露面就是画好的
	_hold.resize(6)
	late(func() -> void: Art.main("print"))
	late(func() -> void:
		_hold[2] = Art.main("mark")
		_hold[4] = Art.main("mark_parts")
		_hold[3] = Art.icon("xp"))
	_late_group(([_board, _crest, _ticket] as Array[Cell]) + _wings)
	late(func() -> void:
		_hold[0] = K.Art.UiStyle.icon("star_diamond")
		_hold[1] = K.Art.UiStyle.icon("lingshi")
		_hold[5] = K.Art.UiStyle.icon("awaken_shard")
		if _sec.has_method("front"):
			_sec.call("front")
		_port.modulate.a = 1.0
		_started = _veil == null)
	_late_cell(_purse)
	_late_group([_bar, _mark] as Array[Cell])
	_late_cell(_tabs)
	_act = Profile.remote_actions()
	if _act != null:
		_act.season_finished.connect(_finished)
		_act.quest_finished.connect(_picked)
		_act.refreshed.connect(_sync)
	_s = S.state()
	_stamp = _now_stamp()
	_tab = _first_tab()
	_seg = float(_tab)
	_lv = _level_of(_s)
	_bal = _have()
	_layout()
	get_viewport().size_changed.connect(_layout)
	for c: Cell in _foot.cells:
		_late_cell(c)
	_root.modulate.a = 0.0
	_slides.append(M.from(_head, Vector2(0, -HEAD_H), 0.24))
	_slides.append(M.from(_foot, Vector2(0, FOOT_H), 0.24, 0.04))
	if _tab != 2:
		_slides.append(M.from(_left, Vector2(-_left.size.x, 0), 0.24, 0.05))
	_drop_ticket(0.2)
	_show_tab(0, 0.16)
	_port.modulate.a = 0.0
	if _tab == 0:
		# 车还没开，档名那列先跟着左边的牌子一起推进来
		_slides.append(M.from(_port, Vector2(-_left.size.x - 200.0, 0), 0.24, 0.05))
	late(_load_poster)
	_breathe()
	Sfx.play("ui_page_open", -8.0)
	_foot_s = _foot_line()
	_warm()
	_load_art()
	if not _s.is_empty() and S.fresh(_s):
		_queue.append(func() -> void: _pop().show_intro(_s))


func _exit_tree() -> void:
	S.page_open = false
	if _act != null:
		if _act.season_finished.is_connected(_finished):
			_act.season_finished.disconnect(_finished)
		if _act.quest_finished.is_connected(_picked):
			_act.quest_finished.disconnect(_picked)
		if _act.refreshed.is_connected(_sync):
			_act.refreshed.disconnect(_sync)
	_tex.clear()
	if _pack:
		Art.type_out()
	_pack = false
	if _pack_held:
		_pack_held = false
		Art.release()
	Art.drop()


## 排队，一帧做一件
func late(f: Callable) -> void:
	_late.append(f)


func _late_cell(c: Cell) -> void:
	c.held = true
	_late.append(c)


## 几块小的凑一帧画
func _late_group(list: Array[Cell]) -> void:
	for c in list:
		c.held = true
	late(func() -> void:
		for c in list:
			_release(c))


func _step_late() -> void:
	while not _late.is_empty():
		var n: Variant = _late.pop_front()
		if n is Callable:
			if not (n as Callable).is_valid():      # 改窗口大小，那一栏已经换掉了
				continue
			(n as Callable).call()
			return
		if is_instance_valid(n):
			_release(n)
			# 等级那几列内容少，一帧放两列
			if (n as Cell).i >= 0 and not _late.is_empty() and _late[0] is Cell and is_instance_valid(_late[0]) and (_late[0] as Cell).i >= 0:
				_release(_late.pop_front())
			return


func _step_veil() -> void:
	if not is_instance_valid(_veil) or not bool(_veil.call("covering")):
		_veil = null
		_started = true
		_t = 0.0
		return
	_root.modulate.a = 1.0
	for i in 2:
		_step_late()
	# 内容包正在来就等一等，免得开了窗再换图
	if _late.is_empty() and (_pack or not _pack_held or _t > 1.2):
		_veil.call("finish")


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


## 这一季会出现的传承图标，趁空一张张读，免得头一回滑到那一列、点开清单时卡一下
func _warm() -> void:
	_idle.clear()
	if _s.is_empty():
		return
	for it: Array in S.items(S.both(_s, 0, S.LEVELS)):
		if str(it[0]) == "skill":
			_idle.append(func() -> void: Art.tex(it))
	for nm: String in ["conductor", "nap"]:
		_idle.append(func() -> void: Art.main(nm))


## 赠礼页的墙和六张卡面，内容包到了就趁空一张张读好：切过去的时候卡片正在滑，那会儿再读就卡了
func _warm_gifts() -> void:
	if _s.is_empty() or not _pack:
		return
	var old: Array = _s["old"]
	var n := int(old[0]) if not old.is_empty() else int(_s["s"])
	var list: Array[String] = ["mural"]
	for g: Array in S.theme(n)["gifts"]:
		list.append("card_" + str(g[0]))
	for nm in list:
		_idle.push_front(func() -> void: big(nm))
	if int(_s["tier"]) < 2:
		_idle.push_front(func() -> void: big("shop"))
	_idle.push_front(func() -> void: big("tone"))      # 到手那条浅底上的鸽子和羽毛


func _sub() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(c)
	return c


func _bars() -> K.Section:
	var c := K.Section.new()
	c.page = self
	_root.add_child(c)
	return c


func _now_stamp() -> int:
	return hash([S.stamp(), S.picks(), Profile.diamonds(), Profile.lingshi()])


func _first_tab() -> int:
	if want == "tasks":
		return 1
	var r := S.ready_tabs(_s)
	if r[last_tab]:
		return last_tab
	var i := r.find(true)
	return i if i >= 0 else last_tab


static func _level_of(s: Dictionary) -> float:
	return 0.0 if s.is_empty() else float(s["lv"]) + minf(float(s["xp"]) / float(S.level_xp(int(s["lv"]))), 0.999)


# ====================================================================
# 大图：内容包到了以后谁要用谁取
# ====================================================================

func _load_art() -> void:
	# 一开口要就算借了。页面在下载途中关掉的话这个函数不会再往下走，所以先记着，由 _exit_tree 还
	_pack_held = Art.has_content()
	if not await Art.fetch():
		_pack_held = false       # 失败时那一份已经退掉了
		return
	if not is_inside_tree() or _closing >= 0.0:
		return
	_pack = true
	Art.type_in()
	_warm_gifts()
	late(_load_poster)


## 内容包里的一张大图；包还没到就是 null
func big(nm: String) -> Texture2D:
	if not _pack:
		return null
	if not _tex.has(nm):
		_tex[nm] = Art.big(nm)
	return _tex[nm]


## 底纹那张；还没读就不画，不在点按钮的那一帧去读
func tone() -> Texture2D:
	return _tex.get("tone")


## 这张已经在手里了吗
func held(nm: String) -> bool:
	return _tex.has(nm)


func pack_ready() -> bool:
	return _pack


## 这一季的插画，开季介绍上用；还没读好就是 null
func poster() -> Texture2D:
	return null if _s.is_empty() else _tex.get("poster_" + S.theme_id(_s)) as Texture2D


## 没有专门画的、内容包没下来的，用主包里同主题的本季任务插画
func _load_poster() -> void:
	if _s.is_empty() or not S.fresh(_s):
		return
	var id := S.theme_id(_s)
	var key := "poster_" + id
	# 开场已经摆着一张了就别当面换
	if _tex.has(key) and is_instance_valid(_modal):
		return
	if _pack and ResourceLoader.exists("res://content/%s/textures/%s.webp" % [Art.PACK, key]):
		_tex[key] = Art.big(key)
	elif not _tex.has(key):
		_tex[key] = load("res://assets/ui/quest/event_%s.webp" % id) as Texture2D
	if is_instance_valid(_modal):
		_modal.queue_redraw()


# ====================================================================
# 排版
# ====================================================================

func _layout() -> void:
	for tw in _slides:
		tw.kill()
	_slides.clear()
	var vs := get_viewport().get_visible_rect().size
	_k = minf(vs.x / 1600.0, vs.y / 900.0)
	_v = vs / _k
	_in = clampf((_v.x - 1600.0) * 0.5, 0.0, 70.0)
	var more := maxf(_v.y - 900.0, 0.0)      # 方一点的屏，多出来的大半给中间
	_band = Rect2(0.0, HEAD_H + more * 0.12, _v.x, 900.0 - HEAD_H - FOOT_H + more * 0.76)
	_root.scale = Vector2(_k, _k)
	_root.size = _v
	for c: Control in [_bg, _fx]:
		c.size = _v
	_rib.fit(_v.y)
	var side := 40.0 + _in
	_put(_head, Rect2(side, _band.position.y - HEAD_H, _v.x - side * 2.0, HEAD_H))
	for c: Cell in [_purse, _bar, _tabs]:
		_put(c, Rect2(Vector2.ZERO, _head.size))
	var s := _seg_rect()
	_put(_mark, Rect2(0.0, s.position.y - 5.0, s.size.x / 3.0 + 14.0, s.size.y + 10.0))
	_mark.pivot_offset = _mark.size * 0.5
	_seg_to(float(_tab), true)
	_put(_left, Rect2(0.0, _band.position.y, LEFT_W + _in, _band.size.y))
	_put(_board, Rect2(Vector2.ZERO, _left.size))
	var cx := _left.size.x * 0.5 + _in * 0.25
	_put(_ticket, Rect2(cx - TICKET.x * 0.5, _left.size.y - TICKET.y - 24.0, TICKET.x, TICKET.y))
	_ticket.home = _ticket.position
	_ticket.turn = 0.0
	_ticket.slip = Vector2.ZERO
	_meter.size = TICKET
	_meter.queue_redraw()
	_ticket.pivot_offset = Vector2(TICKET.x * 0.5, 0.0)
	var d := minf(_ticket.position.y * 0.84, LEFT_W * 0.74)
	_put(_crest, Rect2(cx - d * 0.5, _ticket.position.y * 0.5 + 6.0 - d * 0.5, d, d))
	_crest.pivot_offset = Vector2(d * 0.5, d)
	for i in 2:
		_put(_wings[i], Rect2(_crest.position, _crest.size))
		_wings[i].pivot_offset = Vector2(0.31 if i == 0 else 0.69, 0.5) * d
	_ring = _ticket.position + Vector2(TICKET.x * 0.5, 212.0)
	_put(_foot, Rect2(side, _band.end.y, _v.x - side * 2.0, FOOT_H))
	_put(_clock, Rect2(0.0, 0.0, 460.0, FOOT_H))
	_bg.queue_redraw()
	_rim.queue_redraw()
	if _sec != null:
		_show_tab(0, -1.0)
	_fill_foot()
	if is_instance_valid(_shop):
		if _rise != null:
			_rise.kill()
		_cover(true)
		_shop_port.position = Vector2.ZERO
		_shop_port.size = _v
		_shop.call("layout", _v)
	if is_instance_valid(_modal):
		_modal.size = _v
	_show_left(false)


## 屏幕两头让出来多宽
func inset() -> float:
	return _in


static func _put(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size
	if c is Cell:
		c.queue_redraw()


## 赠礼页要整条宽，左边的牌子让开：围巾扫到时把它顶出去；回来时从左边冲进来，内容贴着它的右边一起进
func _show_left(anim := true) -> void:
	var x := 0.0 if _tab != 2 else -_left.size.x
	if not anim:
		_left.position.x = x
		return
	if x < 0.0:
		var tw := M.tw(_left)
		_slides.append(tw)
		tw.tween_property(_left, "position:x", x, 0.09).set_delay(0.09).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	else:
		_port.position.x = _left.position.x
		for c: Control in [_left, _port]:
			var go := M.tw(c)
			go.tween_property(c, "position:x", 0.0, 0.17).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
			_slides.append(go)
		_drop_ticket(0.06)


## 票从上头落下来，挂在牌子上晃两下
func _drop_ticket(wait: float) -> void:
	_tk_slip = M.from(_ticket, Vector2(0.0, -36.0), 0.3, wait, true)
	_ticket.turn = -0.09
	_tk_turn = M.tw(_ticket)
	_tk_turn.tween_property(_ticket, "turn", 0.0, 0.62).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	_slides.append(_tk_slip)
	_slides.append(_tk_turn)


## 到站那一下，边上的东西跟着应一声：票晃一下或者往下一顿，鸽子扇一下翅膀，底下那颗大按钮弹一下
func _answer(tab: int) -> void:
	Sfx.play("thud", -15.0)
	if tab != 2:
		# 票还在晃就从这儿接过来，不然两个动作抢着写
		var was := _tk_turn if tab == 0 else _tk_slip
		if was != null:
			was.kill()
		var tk := M.tw(_ticket)
		if tab == 0:
			tk.tween_property(_ticket, "turn", 0.03, 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
			tk.tween_property(_ticket, "turn", -0.012, 0.1).set_trans(Tween.TRANS_SINE)
			tk.tween_property(_ticket, "turn", 0.0, 0.09).set_trans(Tween.TRANS_SINE)
		else:
			tk.tween_property(_ticket, "slip", Vector2(0.0, 7.0), 0.07).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
			tk.tween_property(_ticket, "slip", Vector2.ZERO, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_slides.append(tk)
		_flap()
	if not _btns.is_empty() and _btns[0].visible:
		var b := _btns[0]
		b.pivot_offset = b.size * 0.5
		M.pop(b, Vector2(1.07, 0.9), 0.24)


## 鸽子标扇一下翅膀，身子往上一蹿
func _flap() -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var w := M.tw(_wings[i])
		w.tween_property(_wings[i], "turn", 0.34 * side, 0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		w.tween_property(_wings[i], "turn", -0.24 * side, 0.12).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		w.tween_property(_wings[i], "turn", 0.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	for c: Cell in _wings + ([_crest] as Array[Cell]):
		var t := M.tw(c)
		t.tween_property(c, "slip", Vector2(0.0, -11.0), 0.1).set_delay(0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t.tween_property(c, "slip", Vector2.ZERO, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## dir：往哪边切；delay < 0 = 直接摆好（改窗口大小）。
## 旧的那页先压暗、被往新页来的方向顶开，到站时收走；新的那页怎么进来各栏自己管（enter）
func _show_tab(dir: int, delay := 0.0) -> void:
	var old := _sec
	var was := _port
	var kinds: Array[GDScript] = [Track, Tasks, Gifts]
	# 数据没到时只放一块空的，三栏自己的动作都要有数据才能跑
	_sec = K.Section.new() if _s.is_empty() else kinds[_tab].new() as K.Section
	_sec.page = self
	var x := 0.0 if _tab == 2 else _left.size.x
	_sec_at = Rect2(x, _band.position.y, _v.x - x, _band.size.y)
	_sec.position = Vector2(x, 0.0)
	_sec.size = _sec_at.size
	_port = _sub()
	_port.clip_contents = true
	_port.position.y = _band.position.y
	_port.size = _band.size
	_port.add_child(_sec)
	_root.move_child(_port, _left.get_index())
	_settle()
	if is_instance_valid(was):
		_late = _late.filter(func(q: Variant) -> bool: return q is Callable or (is_instance_valid(q) and not was.is_ancestor_of(q)))
		if delay < 0.0:
			if old.has_method("keep") and _sec.has_method("take"):
				_sec.call("take", old.call("keep"))
			was.free()
		else:
			_old = was
			_shove(was)
	if _s.is_empty():
		_sec.add(_paint_empty, Rect2(Vector2.ZERO, _sec.size))
	else:
		_sec.call("build", _s)
	if delay < 0.0:
		return
	if _tab == 2 and not _s.is_empty():
		_sweep(delay)
	_sec.enter(dir, delay)
	var tab := _tab
	_tab_t = 0.0
	_hit_tw = M.after(_root, delay + HIT[_tab] + (0.02 if _tab == 2 else 0.0), func() -> void:
		_drop_old()
		_answer(tab))
	for q: Cell in _sec.cells + (_sec.get("_late") if _sec.get("_late") != null else []):
		_late_cell(q)


## 上一次切页没走完的，当场收拾干净
func _settle() -> void:
	for tw: Tween in [_wipe_tw, _hit_tw]:
		if tw != null:
			tw.kill()
	_rib.position.x = M.AWAY
	_drop_old()


func _drop_old() -> void:
	if is_instance_valid(_old):
		_old.queue_free()
	_old = null


## 旧的那页：压暗，去等级被车头往右顶，去任务被翻牌往下压，去赠礼被围巾往左带
func _shove(c: Control) -> void:
	var tw := M.tw(c).set_parallel()
	tw.tween_property(c, "modulate", Color(0.42, 0.48, 0.66), 0.08)
	match _tab:
		0:
			tw.tween_property(c, "position:x", c.position.x + 110.0, 0.16).set_delay(0.05).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		1:
			# 挪框里头的，框不动：框一挪，底下就耷拉到按钮后面去了
			tw.tween_property(c.get_child(0), "position:y", 90.0, 0.18).set_delay(0.02).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		2:
			tw.tween_property(c, "position:x", c.position.x - 90.0, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## 鸽子的蓝围巾从右往左扫过整条，赠礼那栏从它后头露出来。画在左边牌子上面，牌子躲在它底下走
func _sweep(wait: float) -> void:
	_rib_box.position = _band.position
	_rib_box.size = _band.size
	_rib.position.y = -_band.position.y
	_rib.tint(K.ACC, K.GO)
	var port := _port
	var sec := _sec
	var step := func(k: float) -> void:
		var x := lerpf(_v.x + M.BODY * 0.2, -_rib.reach(), k)
		_rib.at(x, false)
		x = clampf(x, 0.0, _v.x)
		port.position.x = x
		port.size.x = _v.x - x
		sec.position.x = -x
	step.call(0.0)
	_wipe_tw = M.tw(port)
	_wipe_tw.tween_method(step, 0.0, 1.0, M.WIPE).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_wipe_tw.tween_callback(func() -> void: _rib.position.x = M.AWAY)


func _paint_empty(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), K.ROW_A)
	K.flat(pen, "对账中", sz.x * 0.5, sz.y * 0.5, 26, K.INK_SUB, 1)


func _goto(i: int) -> void:
	if i == _tab:
		return
	var dir := 1 if i > _tab else -1
	var side := (_tab == 2) != (i == 2)
	_tab = i
	last_tab = i
	Sfx.play("ui_tab", -8.0)
	Sfx.play("swing_heavy" if i == 0 else "dodge", -17.0)
	_show_tab(dir)
	if side:
		_show_left()
	if _seg_tw != null:
		_seg_tw.kill()
	_seg_tw = M.tw(_mark)
	_seg_tw.tween_method(_seg_to, _seg, float(i), 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_seg_tw.tween_callback(_seg_to.bind(float(i), true))
	_foot_s = _foot_line()
	_fill_foot(true)


## 选中的那块滑到第几格；滑得越快拉得越长
func _seg_to(v: float, still := false) -> void:
	var s := _seg_rect()
	var k := 0.0 if still else minf(absf(v - _seg) * 1.6, 0.45)
	_seg = v
	_mark.position.x = s.position.x + s.size.x / 3.0 * v - 7.0
	_mark.zoom = Vector2(1.0 + k, 1.0 - k * 0.3)
	_tabs.queue_redraw()


## 选中的那块一直在黄和橘黄之间呼吸
func _breathe() -> void:
	var tw := M.tw(_mark).set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(_mark, "self_modulate", K.GO_L / K.GO, 1.5).set_delay(0.4)
	tw.tween_property(_mark, "self_modulate", Color.WHITE, 1.5)


# ====================================================================
# 收起
# ====================================================================

func shut(to_phone := false, now := false) -> void:
	if now:
		S.page_open = false
		closed.emit(false)
		queue_free()
		return
	if _closing >= 0.0:
		return
	_closing = 0.0
	_to_phone = to_phone
	S.page_open = false
	if _seen_due and _act != null and _act.submit_season({"op": "seen"}):
		_seen_due = false
	_close_shop()
	Sfx.play("ui_page_close", -10.0)


## 要换到别的页了：原样停着垫底，转场盖严了由总控收走
func hold() -> void:
	S.page_open = false
	_closing = 0.0
	if _seen_due and _act != null and _act.submit_season({"op": "seen"}):
		_seen_due = false
	set_process(false)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	_t += dt
	if _veil != null and _closing < 0.0:
		_step_veil()
		return
	if not _started and _closing < 0.0:
		# 底色先淡进来，这几帧把要冲进来的先画好
		_root.modulate.a = minf(_t / 0.16, 1.0)
		_step_late()
		return
	var md := minf(dt, 0.04)      # 和 M.step 一个走法，卡一下也不跳
	M.step(dt)
	if _closing >= 0.0:
		_closing += dt / OUT_T
		var q := clampf(_closing, 0.0, 1.0)
		# 底色先没，上下两条和牌子各回各的方向，中间往右开走：门一开就是大厅
		var go := q * q
		_bg.modulate.a = 1.0 - clampf(q / 0.4, 0.0, 1.0)
		_rim.visible = false
		_root.modulate.a = 1.0 - clampf((q - 0.8) / 0.2, 0.0, 1.0)
		_head.position.y = _band.position.y - HEAD_H * (1.0 + go * 1.4)
		_foot.position.y = _band.end.y + FOOT_H * go * 1.4
		_left.position.x = minf(_left.position.x, -_left.size.x * go * 1.4)
		_port.position.x = _v.x * 1.05 * go
		if _closing >= 1.0:
			set_process(false)
			closed.emit(_to_phone)
			queue_free()
		return
	if not _late.is_empty():
		_step_late()
	elif not _idle.is_empty() and _t > 0.9 and _tab_t > 0.7 and _fly.is_empty() and not _held and not is_instance_valid(_modal) and not is_instance_valid(_shop):
		_idle_t += dt
		if _idle_t > 0.05:
			_idle_t = 0.0
			(_idle.pop_front() as Callable).call()
	if _root.modulate.a < 1.0:
		_root.modulate.a = minf(_t / 0.16, 1.0)
	_step_glint(dt)
	if not _sparks.is_empty():
		for p: Dictionary in _sparks:
			p["t"] = float(p["t"]) + md
		_fx.queue_redraw()
	_tab_t += md
	if _lane and _tab == 0 and _tab_t > 0.7 and _queue.is_empty() and not is_instance_valid(_modal) and not is_instance_valid(_shop) and _sec.has_method("lane"):
		_lane = false
		_sec.call("lane")
	if not _fly.is_empty():
		_step_fly(md)
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t < 0.25:
			_fx.queue_redraw()
	if not is_instance_valid(_modal) and not _queue.is_empty() and _t > maxf(_pop_at, 0.5) and _late.is_empty():
		(_queue.pop_front() as Callable).call()
	_poll -= dt
	if _poll > 0.0:
		return
	_poll = 0.25
	_sync()
	var line := _foot_line()
	if line != _foot_s:
		_foot_s = line
		_clock.queue_redraw()
	if _act == null or _act.busy() or _wait != "":
		return
	if _seen_due:
		_seen_due = not _act.submit_season({"op": "seen"})
	elif S.stale(_s) and Time.get_ticks_msec() - _asked_ms > 15000:
		# 开着页面跨过 04:00：向服务端重取一次，不在本机清零
		_asked_ms = Time.get_ticks_msec()
		_act.refresh()


func _sync() -> void:
	var st := _now_stamp()
	if st == _stamp:
		return
	_stamp = st
	var old := _s
	_s = S.state()
	if old.is_empty() != _s.is_empty() or (not _s.is_empty() and old["s"] != _s["s"]):
		_lv = _level_of(_s)
		_close_shop()
		_show_tab(0, 0.0)
		if not old.is_empty():
			_turn()
	elif not _s.is_empty():
		_sec.sync(old)
		_lane = _lane or (int(old["tier"]) == 0 and int(_s["tier"]) > 0)
		if int(_s["tier"]) > int(old["tier"]) and _wait == "":
			# 付款当时没等到准信，对账对出来是成的：照样收起购买页，把解锁补放一遍
			_close_shop()
			if is_instance_valid(_modal) and str(_modal.get("mode")) == "cashier":
				_modal.call("shut")
			var st1 := _s
			_queue.append(func() -> void: _pop().show_unlock(st1, int(st1["tier"]), int(old["lv"]), int(st1["lv"])))
		elif is_instance_valid(_shop) and int(_s["tier"]) == int(old["tier"]):
			# 档位变了的话这页马上就收，别在落下去的时候换成升级卡
			_shop.sync(old)
	redraw_bars()
	if _fly.is_empty() and _wait == "":
		_roll_to()
		_grow_to()


## 开着页面换了季：上一季的购买页、弹窗和排着队的都收掉，按新一季重来
func _turn() -> void:
	_lane = false
	_close_shop()
	_queue.clear()
	if is_instance_valid(_modal) and _modal is Modal:
		_modal.queue_free()      # 不走 shut()：它会替新一季报「介绍看过了」
		_modal = null
	if _s.is_empty():
		return
	_warm()
	if S.fresh(_s):
		late(_load_poster)
		_queue.append(func() -> void: _pop().show_intro(_s))
	else:
		say("%s开张" % Txt.season(int(_s["s"])))


## 上下两条、左边的牌子和盖着的购买页
func redraw_bars() -> void:
	for c: Cell in [_purse, _tabs, _ticket, _meter]:
		c.queue_redraw()
	_fill_foot()
	if is_instance_valid(_shop):
		_shop.redraw()


## 发出去了、有回音了：只重画写着「领取中」的那几颗，别的没变
func _mark_busy(key: String) -> void:
	_fill_foot()
	if key in ["box", "all"]:
		_ticket.queue_redraw()
	_sec.busy(key)
	if is_instance_valid(_shop):
		_shop.busy(key)


## 等级和经验条涨到现在的数
func _grow_to() -> void:
	var to := _level_of(_s)
	if absf(to - _lv) < 0.0005:
		return
	if _lv_tw != null:
		_lv_tw.kill()
	if to < _lv:
		_lv = to
		_meter.queue_redraw()
		return
	_lv_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_lv_tw.tween_method(func(v: float) -> void:
		if floori(v) > floori(_lv):
			Sfx.play("ui_count", -9.0)
			_bump(_ticket, 1.06)
			if not is_instance_valid(_modal):
				_flap()
				burst(_left.position + _ring)
		_lv = v
		_meter.queue_redraw(), _lv, to, clampf((to - _lv) * 0.5, 0.45, 1.5)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_lv_tw.finished.connect(_grow_to)      # 涨的时候又来了一笔，接着涨


## 往外一鼓再缩回来
func _bump(c: Cell, k: float) -> void:
	M.pop(c, Vector2(k, k), 0.3)


# ====================================================================
# 画
# ====================================================================

func _draw_rim() -> void:
	var pen := HK.Pen.new()
	for i in 4:
		K.bite(pen, Vector2(_band.position.x if i in [0, 3] else _band.end.x, _band.position.y if i < 2 else _band.end.y), i, K.SHEET, K.BLACK)
	pen.flush(_rim)


func _draw_bg() -> void:
	_bg.draw_rect(Rect2(Vector2.ZERO, _v), K.BLACK)
	_bg.draw_rect(_band, K.PANEL)


## 左边的牌子：蓝底、两道大折痕、一层很浅的印花
func _paint_board(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), VK.ACCENT)
	pen.poly(PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0.0), Vector2(sz.x, sz.y * 0.13), Vector2(0.0, sz.y * 0.4)]), Color(1, 1, 1, 0.055))
	pen.poly(PackedVector2Array([Vector2(0.0, sz.y * 0.74), Vector2(sz.x, sz.y * 0.47), sz, Vector2(0.0, sz.y)]), Color(K.BLACK, 0.07))
	# 底纹：左上角一只放大的鸽子标，右下角一片网点
	pen.icon(_hold[2], Vector2(sz.x * 0.06, sz.y * 0.44), sz.x * 1.5, Color(1, 1, 1, 0.05))
	var hd := sz.y * 0.8
	K.stamp(pen, "half", Rect2(sz.x - hd, sz.y - hd, hd, hd), Rect2(Vector2.ZERO, sz), Color(1, 1, 1, 0.12))


## 身子在 mark_parts 的左半张，两只翅膀在右半张
func _paint_crest(_pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	K.cut(c, K.rect(r), r, _hold[4], Rect2(0.0, 0.0, 320.0, 320.0), Color.WHITE)


func _paint_wing(_pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var x := 0.0 if c.i == -2 else 0.5
	var r := Rect2(sz.x * x, 0.0, sz.x * 0.5, sz.y)
	K.cut(c, K.rect(r), r, _hold[4], Rect2(320.0 + 320.0 * x, 0.0, 160.0, 320.0), Color.WHITE)


## 票：右上角翻起来一点，露出背面的橙
func _paint_ticket(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var cx := sz.x * 0.5
	var fold := 34.0
	var cutp := PackedVector2Array()
	for q: Vector2 in Cap.rr4(Rect2(Vector2.ZERO, sz), 14.0, 0.0, 14.0, 14.0):
		if q.x > sz.x - 1.0 and q.y < 1.0:
			cutp.append(Vector2(sz.x - fold, 0.0))
			cutp.append(Vector2(sz.x, fold))
		else:
			cutp.append(q)
	pen.poly(Transform2D(0.0, Vector2(6.0, 7.0)) * cutp, Color(K.BLACK, 0.16))
	pen.poly(cutp, K.HEAD)
	pen.poly(PackedVector2Array([Vector2(sz.x - fold, 0.0), Vector2(sz.x, fold), Vector2(sz.x - fold, fold)]), K.HOT)
	K.flat(pen, Txt.NAME, cx, 46.0, 42, K.INK, 1, Cap.slant())
	if _s.is_empty():
		return
	K.fit(pen, str(Txt.theme(S.theme_id(_s))["title"]), cx, 84.0, 18, sz.x - 40.0, K.INK_SUB, 1)
	K.dots(pen, Vector2(10.0, 110.0), Vector2(sz.x - 10.0, 110.0), VK.ACCENT, 12.0, 2.6)
	# 小屏：经验、等级、本周
	var bank := int(_s["bank"])
	var q := Rect2(14.0, 124.0, sz.x - 28.0, 214.0)
	pen.poly(Cap.rr(q, 12.0), K.PANEL)
	var cap := int(S.Rules.RULES["WEEK_CAP"])
	var wk := int(_s["wk"])
	var y := q.end.y - (66.0 if bank > 0 else 53.0)
	K.flat(pen, "本周满了" if wk >= cap else "本周经验", cx, y, 16, K.TXT_SUB, 1)
	K.flat(pen, "%s/%s" % [VK.fmt_int(wk), VK.fmt_int(cap)], cx, y + 23.0, 18, K.GO if wk >= cap else Color.WHITE, 1)
	if bank > 0:
		K.fit(pen, ("%s 季末折成信用点" if S.last_week(_s) else "存到下周 %s") % VK.fmt_int(bank), cx, y + 47.0, 16, q.size.x - 16.0, K.HOT_L, 1)
	var b := Rect2(q.position.x, sz.y - 62.0, q.size.x, 48.0)
	if int(_s["lv"]) < S.LEVELS:
		K.btn(pen, b, "买等级", 22, "solid", _down == "lv")
		c.hits.append(["lv", b.grow(7.0)])
	elif int(_s["box"]) > 0:
		K.btn(pen, b, "领取中" if _wait in ["box", "all"] else "领 %d 箱" % int(_s["box"]), 22, "cash", _down == "box")
		c.hits.append(["box", b.grow(7.0)])
	else:
		K.flat(pen, "满级啦", cx, b.get_center().y, 21, K.INK_SUB, 1)


## 经验、圆环、等级。单独一块：数在涨的时候只重画这里
func _paint_meter(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if _s.is_empty():
		return
	var cx := sz.x * 0.5
	var top := 124.0
	var lv := floori(_lv)
	var need := S.level_xp(lv)
	var k := _lv - float(lv)
	var have := int(_s["xp"]) if absf(_lv - _level_of(_s)) < 0.0005 else roundi(k * need)
	var tx := VK.fmt_int(have)
	var rest := "/" + VK.fmt_int(need)
	var x := cx - (K.width(tx, 20) + K.width(rest, 20)) * 0.5
	x += K.flat(pen, tx, x, top + 22.0, 20, K.GO)
	K.flat(pen, rest, x, top + 22.0, 20)
	var o := Vector2(cx, 212.0)
	pen.band(o, 37.0, 46.0, 0.0, TAU, Color(1, 1, 1, 0.13))
	if k > 0.004:
		pen.band(o, 37.0, 46.0, -PI * 0.5, -PI * 0.5 + TAU * k, VK.ACCENT)
		# 走到哪儿了：一颗黄的
		pen.circle(o + Vector2.from_angle(-PI * 0.5 + TAU * k) * 41.5, 7.5, K.PANEL)
		pen.circle(o + Vector2.from_angle(-PI * 0.5 + TAU * k) * 41.5, 5.0, K.GO)
	K.flat(pen, str(lv), o.x, o.y, 42, Color.WHITE, 1)


func _pill_x() -> Array[float]:
	# 左上三样余额各自的左缘，奖励往这儿飞；末尾一个是接着往下排的位置
	var x := 84.0 if from_phone else 0.0
	var out: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for i in 3:
		out[i] = x
		x += 44.0 + K.width(VK.fmt_int(int(_bal[i])), 24) + 34.0
	out[3] = x
	return out


func _seg_rect() -> Rect2:
	return Rect2(_head.size.x - 84.0 - 528.0, 19.0, 528.0, 58.0)


## 余额，和攒着没挑的自选传承：它也是手里的东西
func _paint_purse(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var y := sz.y * 0.5
	if from_phone:
		var bc := Vector2(28.0, y)
		_round(pen, bc, "back", c)
		pen.draw_polyline(PackedVector2Array([bc + Vector2(5, -10), bc + Vector2(-5, 0), bc + Vector2(5, 10)]), Color.WHITE, 5.0)
	var px := _pill_x()
	for i in 3:
		pen.icon(_hold[COIN[i]], Vector2(px[i] + 18.0, y), 36.0)
		K.flat(pen, VK.fmt_int(int(_bal[i])), px[i] + 44.0, y, 24)
	var picks := S.picks()
	if picks > 0:
		var tx := "挑传承 ×%d" % picks
		var pr := Rect2(px[3], y - 29.0, K.width(tx, 22) + 52.0, 58.0)
		K.btn(pen, pr, tx, 22, "pay", _down == "pick")
		pen.circle(Vector2(pr.end.x - 16.0, pr.position.y + 7.0), 6.5, Cap.BADGE)
		c.hits.append(["pick", pr.grow_individual(6.0, 7.0, 6.0, 7.0)])


## 页签的槽和右上角的叉
func _paint_bar(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var s := _seg_rect()
	pen.poly(Cap.rr(s, 999.0), K.WIRE)
	pen.poly(Cap.rr(s.grow(-2.0), 999.0), K.BLACK)
	var xc := Vector2(sz.x - 28.0, sz.y * 0.5)
	_round(pen, xc, "close", c)
	pen.draw_line(xc + Vector2(-8, -8), xc + Vector2(8, 8), Color.WHITE, 4.5)
	pen.draw_line(xc + Vector2(8, -8), xc + Vector2(-8, 8), Color.WHITE, 4.5)


## 选中的那块：比槽高一圈，底下错出来一版橙
func _paint_mark(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.plate(pen, K.tilt(Rect2(6.0, 0.0, sz.x - 12.0, sz.y), 999.0, 0.16), K.GO, K.HOT, Vector2(4.0, 4.0))


func _paint_tabs(pen: HK.Pen, _sz: Vector2, c: Cell) -> void:
	var s := _seg_rect()
	var w := s.size.x / 3.0
	var ready := S.ready_tabs(_s)
	for i in 3:
		var q := Rect2(s.position.x + w * float(i), s.position.y, w, s.size.y)
		var on := clampf(1.0 - absf(_seg - float(i)) * 1.6, 0.0, 1.0)
		var tw := K.flat(pen, Txt.TABS[i], q.get_center().x, q.get_center().y, 25, (Color.WHITE if _hover == "tab%d" % i else K.TXT_SUB).lerp(K.INK, on), 1)
		if ready[i] and i != _tab:
			pen.circle(q.get_center() + Vector2(tw * 0.5 + 12.0, -12.0), 6.5, Cap.BADGE)
		c.hits.append(["tab%d" % i, q.grow_individual(0.0, 6.0, 0.0, 6.0)])


## 黑底描边的圆按钮，里头的记号自己画
func _round(pen: HK.Pen, at: Vector2, id: String, c: Cell) -> void:
	pen.circle(at, 28.0, K.WIRE)
	pen.circle(at, 26.0, Color("2c2f38") if _down == id else K.BLACK)
	c.hits.append([id, Rect2(at - Vector2(36, 36), Vector2(72, 72))])


func _foot_line() -> String:
	if _s.is_empty() or D.now_ms() <= 0:
		return ""
	return "本季还剩 %s" % Txt.Q.left(S.left_ms(_s))


func _paint_clock(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if _s.is_empty():
		return
	K.icon(pen, "clock", Vector2(14.0, sz.y * 0.5), 28.0, K.TXT_SUB, K.BLACK)
	K.flat(pen, _foot_s, 40.0, sz.y * 0.5, 22, Color("e3e5ea"))


## 底下该有哪几颗按钮，从右往左：[编号, 字, 样子, 多宽, 角标]
func _foot_list() -> Array:
	var out: Array = []
	if _s.is_empty():
		return out
	var tier := int(_s["tier"])
	if tier < 2:
		out.append(["shop", "解锁" + Txt.NAME if tier == 0 else "升级典藏计划", "hot" if tier == 0 else "top", 264.0, 0])
	if _tab == 2:
		for e: Array in _sec.actions():
			out.append([e[0], e[1], e[2], 200.0, 0])
	else:
		var n := S.claimable(_s) if _tab == 0 else S.tasks_ready(_s)
		var busy := _wait == "all"
		out.append(["all", "领取中" if busy else "全部领取", "off" if n == 0 or busy else ("pay" if tier == 0 else "go"), 200.0, 0 if busy else mini(n, 99)])
	out.append(["rules", "?", "round", 56.0, 0])
	return out


## 按钮一颗一个控件：按下去只缩那一颗，变了的才重画。hop = 切了页签，换样子的那几颗弹一下
func _fill_foot(hop := false) -> void:
	var list := _foot_list()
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
		var r := Rect2(x - float(e[3]), (FOOT_H - (64.0 if str(e[2]) != "round" else 56.0)) * 0.5, e[3], 64.0 if str(e[2]) != "round" else 56.0)
		x = r.position.x - 16.0
		c.position = r.position
		c.size = r.size
		var now: Array = e + [_down == str(e[0]) and str(e[0]) != ""]
		if c.e is Array and c.e == now:
			continue
		var was: Array = c.e if c.e is Array else []
		c.e = now
		c.at = str(e[0])
		c.queue_redraw()
		if hop and (was.is_empty() or was[1] != e[1]):
			# 翻个面换字
			c.pivot_offset = c.size * 0.5
			M.pop(c, Vector2(1.0, 0.02), 0.22, 0.03 * float(i))


func _paint_btn(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	if not c.e is Array:
		return
	var e: Array = c.e
	var r := Rect2(Vector2.ZERO, sz)
	var id := str(e[0])
	if str(e[2]) == "round":
		_round(pen, sz * 0.5, id, c)
		K.flat(pen, str(e[1]), sz.x * 0.5, sz.y * 0.5, 30, Color.WHITE, 1)
		return
	if str(e[2]) == "hot":
		pen.poly(Transform2D(0.0, Vector2(4.0, 5.0)) * Cap.rr(r, 999.0), K.GO)
	K.btn(pen, r, str(e[1]), 25, str(e[2]), bool(e[5]))
	if int(e[4]) > 0:
		Cap.badge(pen, Vector2(sz.x - 14.0, 5.0), str(e[4]), 15.0)
	if id != "":
		c.hits.append([id, r.grow_individual(6.0, 8.0, 6.0, 8.0)])


## 解锁按钮上隔几秒扫过去一道光
func _step_glint(dt: float) -> void:
	if _btns.is_empty() or not _btns[0].e is Array or str(_btns[0].e[2]) != "hot" or is_instance_valid(_modal) or is_instance_valid(_shop):
		if _glint != null and _glint_t < 0.6:
			# 扫到一半被盖住、换了按钮：擦掉，不然那道白一直留着
			_glint_t = 0.6
			_glint.queue_redraw()
		return
	if _glint == null:
		_glint = Cell.new()
		_glint.paint = _paint_glint
		_btns[0].add_child(_glint)
	_glint.size = _btns[0].size
	if _t < 1.0 or _btns[0].held:
		return
	var was := _glint_t
	_glint_t = fmod(_glint_t + dt, 4.0)
	if _glint_t < 0.6 or was < 0.6:
		_glint.queue_redraw()


func _paint_glint(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	if _glint_t >= 0.6:
		return
	var x := lerpf(-60.0, sz.x + 60.0, _glint_t / 0.6)
	var band := PackedVector2Array([Vector2(x, 0.0), Vector2(x + 34.0, 0.0), Vector2(x + 14.0, sz.y), Vector2(x - 20.0, sz.y)])
	for q: PackedVector2Array in Geometry2D.intersect_polygons(Cap.rr(Rect2(Vector2.ZERO, sz).grow(-1.0), 999.0), band):
		pen.poly(q, Color(1, 1, 1, 0.5))


# ====================================================================
# 飞的奖励和提示
# ====================================================================

func _throw(tex: Texture2D, n: int, at: Vector2, to: Vector2, big_s: float, small_s: float, late := 0.0) -> void:
	for j in n:
		var side := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 0.2)) * 130.0
		_fly.append({"tex": tex, "a": at, "b": at + side, "c": to, "t": -0.035 * float(j) - late, "s": [big_s, small_s]})


## 星钻、信用点和觉醒碎片飞进余额
func spray(got: Array[int], at: Vector2) -> void:
	var px := _pill_x()
	for i in 3:
		if got[i] > 0:
			_throw(_hold[COIN[i]], 7, at, _head.position + Vector2(px[i] + 18.0, HEAD_H * 0.5), 46.0, 34.0, 0.05 * float(i))


## 经验飞到票上的等级
func spray_xp(at: Vector2, n := 8) -> void:
	_throw(_hold[3], n, at, _left.position + _ring, 62.0, 34.0)


func _step_fly(dt: float) -> void:
	var alive: Array[Dictionary] = []
	for p: Dictionary in _fly:
		p["t"] = float(p["t"]) + dt / 0.62
		if float(p["t"]) < 1.0:
			alive.append(p)
	if alive.size() < _fly.size():
		if not (_bal_tw != null and _bal_tw.is_valid()) and _fly[0]["tex"] != _hold[3]:
			_purse.pivot_offset = Vector2(120.0, HEAD_H * 0.5)
			_bump(_purse, 1.05)
		if not (_bal_tw != null and _bal_tw.is_valid()):
			_roll_to()
		if not (_lv_tw != null and _lv_tw.is_valid()):
			_grow_to()
	_fly = alive
	_fx.queue_redraw()


## 手里有多少，顺序同 _bal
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
	Sfx.play("ui_count", -12.0)
	_bal_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bal_tw.tween_method(func(v: float) -> void:
		for i in 3:
			_bal[i] = roundf(lerpf(was[i], to[i], v))
		_purse.queue_redraw(), 0.0, 1.0, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## 从 at 溅开一圈网点：领到、升级
func burst(at: Vector2, wait := 0.0, cols: Array = [K.GO, K.HOT, Color.WHITE]) -> void:
	_sparks.append({"at": at, "t": -wait, "big": true, "c": cols})


func _draw_fx() -> void:
	var pen := HK.Pen.new()
	_sparks = _sparks.filter(func(p: Dictionary) -> bool: return M.spark(pen, p["at"], p["t"], p["big"], p["c"]))
	for p: Dictionary in _fly:
		var t := float(p["t"])
		if t <= 0.0:
			continue
		var a: Vector2 = p["a"]
		var b: Vector2 = p["b"]
		var e := t * t * (3.0 - 2.0 * t)
		var q := a.lerp(b, M.oc(minf(t * 2.4, 1.0))).lerp(p["c"], e * e)
		pen.icon(p["tex"], q, lerpf(float(p["s"][0]), float(p["s"][1]), e), Color(1, 1, 1, minf(t * 8.0, 1.0)))
	if _msg_t > 0.0:
		var ma := clampf(_msg_t * 4.0, 0.0, 1.0)
		var w := K.width(_msg, 22) + 60.0
		var r := Rect2(_v.x * 0.5 - w * 0.5, _band.end.y - 74.0, w, 54.0)
		pen.poly(Cap.rr(r.grow(2.0), 999.0), Color(K.WIRE, ma))
		pen.poly(Cap.rr(r, 999.0), Color(K.BLACK, ma))
		K.flat(pen, _msg, r.get_center().x, r.get_center().y, 22, Color(1, 1, 1, ma), 1)
	pen.flush(_fx)


func say(s: String) -> void:
	_msg = s
	_msg_t = 2.0
	_fx.queue_redraw()


# ====================================================================
# 动作
# ====================================================================

func lobby() -> bool:
	return _act != null and _act.in_lobby()


func deny(code: String) -> void:
	Sfx.play("ui_deny", -9.0)
	say(Txt.code(code))


## 发一个意图。key 是等回执时哪一项转圈，at 是奖励从哪儿飞
func ask(action: Dictionary, key: String, at: Vector2) -> bool:
	if _act == null or _wait != "":
		return false
	if not lobby() and str(action["op"]) not in ["task", "seen"]:
		deny("IN_RAID")
		return false
	if not _act.submit_season(action):
		deny("BUSY")
		return false
	_wait = key
	_wait_at = at
	_mark_busy(key)
	return true


func waiting() -> String:
	return _wait


func _finished(r: Dictionary) -> void:
	var key := _wait
	var op := str(r.get("op", ""))
	if not bool(r.get("ok", false)):
		_wait = ""
		var code := str(r.get("code", ""))
		if is_instance_valid(_modal) and _modal.has_method("fail"):
			# 付款没等到准信：可能已经成了，收起收银台等对账，别让人对着同一张单再按
			_modal.call("shut" if op == "pay" and (code in Txt.UNSURE or code == "ACCOUNT_REFRESHED") else "fail")
		if op != "seen":
			say(Txt.code(code))
			if code != "ACCOUNT_REFRESHED":
				Sfx.play("ui_deny", -9.0)
		_sync()
		_mark_busy(key)
		return
	# 先占住，余额和等级等东西飞到了再动
	_wait = key if key != "" else "-"
	_sync()
	_wait = ""
	var lv: Array = r.get("lv", [0, 0])
	var gain := S.pack(r.get("gain"))
	match op:
		"claim":
			burst(_wait_at)
			_pop_at = _t + 0.22
			var items := S.items(gain)
			var full := int(r.get("full", 0))
			if items.size() == 1 and str(items[0][0]) in ["d", "c", "shard"] and full == 0:
				Sfx.play("ui_confirm", -7.0)
			else:
				_queue.push_front(func() -> void: _pop().show_gain(items, full))
			spray([int(gain.get("d", 0)), int(gain.get("c", 0)), int(gain.get("shard", 0))], _wait_at)
		"task":
			Sfx.play("ui_confirm", -7.0)
			burst(_wait_at)
			_pop_at = _t + 0.22
			spray_xp(_wait_at)
			if int(r.get("bank", 0)) > 0:
				say(("本周满了，%s 经验季末折成信用点" if S.last_week(_s) else "本周满了，%s 经验存到下周") % VK.fmt_int(int(r["bank"])))
			if int(lv[1]) > int(lv[0]):
				_queue.append(func() -> void: _pop().show_level(_s, int(lv[0]), int(lv[1])))
		"gift":
			var got := S.items(gain)
			var then := func() -> void: _queue.push_front(func() -> void: _pop().show_gain(got, 0))
			if _sec.has_method("give"):
				# 等卡片跳完再报。计时在页面上，中途切走那一栏也照报
				_sec.call("give", str(r.get("id", "")))
				var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
				tw.tween_interval(0.58)
				tw.tween_callback(then)
			else:
				then.call()
		"order":
			_pop().show_cashier(r.get("order", {}))
		"pay":
			var tier := int(_s.get("tier", 0))
			if is_instance_valid(_modal):
				_modal.call("shut")
			var bought := key == "pay:lv"
			if not bought:
				_close_shop()
				Sfx.play("ui_buy", -5.0)
			_queue.append(func() -> void:
				if bought:
					_pop().show_level(_s, int(lv[0]), int(lv[1]))
				else:
					_pop().show_unlock(_s, tier, int(lv[0]), int(lv[1])))
	if _fly.is_empty():
		_roll_to()
		_grow_to()
	_mark_busy(key)


## 自选传承走任务那条线（dq_modal.gd 选，服务端记在 quest.picks）
func _open_pick() -> void:
	if not lobby():
		deny("IN_RAID")
		return
	var q := D.state()
	for i in range(D.PICKS.size() - 1, 0, -1):
		if q.is_empty() or int(q["picks"][i]) <= 0:
			continue
		var kind := D.PICKS[i]
		var m := PickModal.new()
		_mount(m)
		m.show_pick(kind, D.pick_ids(kind))
		m.chosen.connect(func(pick: String, id: String) -> void:
			if _wait != "" or not _act.submit_quest({"op": "choose", "pick": pick, "id": id}):
				deny("BUSY")
				m.wait = false
				m.queue_redraw()
				return
			_wait = "choose")
		return


func _picked(r: Dictionary) -> void:
	if _wait != "choose":
		return
	_wait = ""
	if is_instance_valid(_modal):
		_modal.queue_free()
	_sync()
	if bool(r.get("ok", false)):
		var id := str(r.get("id", ""))
		_queue.push_front(func() -> void: _pop().show_gain([["skill", id, 1]], 0))
	else:
		deny(str(r.get("code", "")))
	redraw_bars()


func _mount(m: Control) -> void:
	if is_instance_valid(_modal):
		_modal.queue_free()
	_modal = m
	m.size = _v
	_root.add_child(m)
	_root.move_child(_fx, -1)      # 飞的奖励和提示在最上面


func _pop() -> Modal:
	var m := Modal.new()
	m.page = self
	m.done.connect(_modal_done)
	_mount(m)
	# 刚开页就弹的，底纹还没轮到读
	if _pack and not _tex.has("tone"):
		late(func() -> void:
			big("tone")
			if is_instance_valid(_modal):
				_modal.queue_redraw())
	return m


## 弹窗里点了什么
func _modal_done(what: String, data: Variant) -> void:
	match what:
		"seen":
			# 当场就报，报不出去的等下一轮再报
			_seen_due = _act == null or not _act.submit_season({"op": "seen"})
		"shop":
			open_shop()
		"claim":
			_close_shop()
			_goto(0)
			if _sec.has_method("home"):
				_sec.call("home")
		"gifts":
			_close_shop()
			_goto(2)
		"order":
			_ask_modal({"op": "order", "sku": str(data[0]), "n": int(data[1])}, "order")
		"pay":
			_ask_modal({"op": "pay", "id": str(data[0])}, "pay:" + str(data[1]))
		"gift":
			if _wait != "":
				deny("BUSY")
				return
			ask({"op": "gift", "season": int(data[0]), "id": str(data[1])}, "gift", _v * 0.5)


## 弹窗里的按钮按下去就锁着等回执。没发出去的话马上放开，不然这个弹窗关不掉
func _ask_modal(action: Dictionary, key: String) -> void:
	if _wait != "":
		deny("BUSY")
	elif ask(action, key, _v * 0.5):
		return
	_modal.call("fail")


## lock = 这一格要解锁都市计划才有，弹窗上直接放去买的按钮
func pop_item(it: Array, note: String, lock := false) -> void:
	Sfx.play("ui_click", -9.0)
	_pop().show_item(it, note, lock)


func pop_list(title: String, items: Array[Array]) -> void:
	_pop().show_list(title, items)


func pop_gift(season: int, row: Array) -> void:
	_pop().show_gift(season, row)


func open_shop() -> void:
	if is_instance_valid(_shop) or _s.is_empty() or int(_s["tier"]) >= 2:
		return
	Sfx.play("ui_popup", -7.0)
	_shop = Shop.new()
	_shop.page = self
	_shop_port = _sub()
	_shop_port.size = _v
	_shop_port.add_child(_shop)
	_root.move_child(_fx, -1)
	_shop.call("layout", _v)
	_shop.call("build", _s)
	# 盖上来的是上下走，换栏是左右走：最上沿一道橙、一道黄领着升上来
	for e: Array in [[-32.0, 11.0, K.GO], [-22.0, 22.0, K.HOT]]:
		M.veil(_shop_port, Rect2(0.0, e[0], _v.x, e[1]), e[2])
	# 升得看得见：缓出别太急，两张卡在半路上就跟进来
	_shop_port.position.y = _v.y + 34.0
	_rise = M.tw(_shop_port)
	_rise.tween_property(_shop_port, "position:y", 0.0, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_rise.tween_callback(_cover.bind(true))
	M.after(_shop_port, 0.26, func() -> void: Sfx.play("thud", -15.0))
	Sfx.play("swing_heavy", -17.0)
	_shop.enter(0)
	# 先画两张卡，标题和叉晚一步露
	for first: bool in [true, false]:
		for c: Cell in _shop.cells:
			if (c.at != "") == first:
				_late_cell(c)


## 购买页盖严了，底下的就不用再画。只在画布上藏，控件还算露着，回来时不用重画
func _cover(on: bool) -> void:
	for c: Control in [_bg, _port, _left, _rib_box, _rim, _head, _foot]:
		RenderingServer.canvas_item_set_visible(c.get_canvas_item(), not on)


func _close_shop() -> void:
	if not is_instance_valid(_shop):
		return
	if _rise != null:
		_rise.kill()
	_cover(false)
	# 落回去
	var port := _shop_port
	_shop = null
	_shop_port = null
	var tw := M.tw(port)
	tw.tween_property(port, "position:y", _v.y + 34.0, 0.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tw.tween_callback(port.queue_free)


func buy_levels() -> void:
	if not lobby():
		deny("IN_RAID")
	elif int(_s["lv"]) >= S.LEVELS:
		deny("SEASON_MAX")
	else:
		_pop().show_levels(_s)


## 点了哪一项；自检也从这里点。at = 从哪儿飞奖励（界面单位）
func tap(id: String, at := Vector2(800, 450)) -> void:
	match id:
		"back":
			shut(true)
		"close":
			shut()
		"rules":
			Sfx.play("ui_click", -9.0)
			_pop().show_rules(_s)
		"shop":
			open_shop()
		"shop_x":
			Sfx.play("ui_back", -9.0)
			_close_shop()
		"lv":
			buy_levels()
		"box":
			ask({"op": "claim", "at": "box"}, "box", at)
		"pick":
			_open_pick()
		"all":
			var n := 0 if _s.is_empty() else (S.claimable(_s) if _tab == 0 else S.tasks_ready(_s))
			if n == 0:
				Sfx.play("ui_deny", -12.0)
			else:
				ask({"op": "claim" if _tab == 0 else "task", "at": "all"}, "all", at)
		_:
			if id.begins_with("tab"):
				_goto(int(id.trim_prefix("tab")))
			elif id.begins_with("go:"):
				_go(id.trim_prefix("go:"))
			elif is_instance_valid(_shop) and _shop.tap(id, at):
				pass
			elif is_instance_valid(_sec):
				_sec.tap(id, at)


## 任务上的「前往」。还没开放的地方说清楚几级开，不关这页
func _go(to: String) -> void:
	if to == "shop" and not S.Unl.has(to):
		Sfx.play("ui_deny", -9.0)
		say("%s · %s" % [S.Unl.title_of(S.Unl.entry(to)), S.Unl.lock_text(to)])
	else:
		switched.emit(to)


# ====================================================================
# 操作：手指和鼠标都在这里收，底下的界面和战斗收不到
# ====================================================================

func _busy_modal() -> bool:
	return is_instance_valid(_modal) and float(_modal.get("_out")) < 0.0


func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		var ke := e as InputEventKey
		if ke.pressed and not ke.echo and ke.physical_keycode == KEY_ESCAPE:
			if _busy_modal():
				if not bool(_modal.get("wait")) or _wait == "":
					_modal.call("shut")
			elif is_instance_valid(_shop):
				tap("shop_x")
			else:
				shut()
			get_viewport().set_input_as_handled()
		elif ke.pressed and (_closing < 0.0 or not is_processing()) and ke.physical_keycode in [KEY_M, KEY_B]:
			# 地图和背包会开在这页底下，还会把点击收走。松开照样放过去，免得按着的键卡住
			get_viewport().set_input_as_handled()
		return
	if _closing >= 0.0 or _veil != null:
		return
	if not _finger.read(e):
		return
	get_viewport().set_input_as_handled()
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not _busy_modal() and not is_instance_valid(_shop):
		_sec.wheel(1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0)


## 点到了什么：[编号, 中心（整页坐标）]
func _hit(p: Vector2) -> Array:
	var over: Array = [_shop] if is_instance_valid(_shop) else []
	if over.is_empty():
		over = [_head, _foot, _left, _sec]
	for s: K.Section in over:
		if is_instance_valid(s):
			# 正在扫进来的那一栏自己会偏，按停下来的位置算
			var o := _sec_at.position if s == _sec else (Vector2.ZERO if s == _shop else s.position)
			var h := s.hit(p - o)
			if str(h[0]) != "":
				return [h[0], o + (h[1] as Vector2)]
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
		_sec.drop(0.0)
	_touch(id)


## 没松开就断了（上滑回桌面、来电、断线层盖上来、切走窗口）：当没按过
func _cancel() -> void:
	_drop_press()
	if is_instance_valid(_modal):
		_modal.set("down" if _modal is PickModal else "_down", "-")
		_modal.queue_redraw()


func _press(screen: Vector2, down: bool) -> void:
	var p := screen / _k
	if down and _finger.touching():
		_hover_to("")      # 换手指来点了，鼠标停过的那颗别一直亮着
	if _busy_modal():
		_drop_press()      # 手指还按着弹窗就盖上来了：底下那颗照样弹回去
		_modal.call("press" if down else "release", p)
		if not down and not _busy_modal():
			_mute(p)
		return
	if down and Time.get_ticks_msec() < _mute_ms and p.distance_to(_mute_p) < 40.0:
		return
	if down:
		var h := _hit(p)
		_down = str(h[0])
		_down_in = _shop if is_instance_valid(_shop) else _sec
		_press_p = p
		_at = p
		_held = true
		_drag = false
		_vel = 0.0
		if not is_instance_valid(_shop):
			_sec.hold(p - _sec_at.position, _down)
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
			# 停住再松手就不往前滑
			_sec.drop(_vel if Time.get_ticks_msec() - _move_ms < 80 else 0.0)
		var id := _down
		_down = ""
		var h := _hit(p)
		if id != "" and id == str(h[0]) and _t > 0.3 and _down_in == (_shop if is_instance_valid(_shop) else _sec):
			_sparks.append({"at": p, "t": 0.0, "big": false, "c": [K.GO, Color.WHITE]})
			if id == "shop_x":
				_mute(p)
			tap(id, h[1])
		_touch(id)
		return
	_touch(_down)


func _mute(p: Vector2) -> void:
	_mute_ms = Time.get_ticks_msec() + 300
	_mute_p = p


## 按下、松开只重画那颗按钮所在的一块，别的不动：切页的头一帧正忙着
func _touch(id: String) -> void:
	match id:
		"":
			return
		"back", "pick":
			_purse.queue_redraw()
		"close":
			_bar.queue_redraw()
		"lv", "box":
			_ticket.queue_redraw()
	_fill_foot()
	if is_instance_valid(_shop):
		_shop.call("hover", id)
	elif _sec.has_method("hover"):
		_sec.call("hover")


func _move(screen: Vector2) -> void:
	var p := screen / _k
	if _busy_modal():
		if _modal.has_method("move"):
			_modal.call("move", p)
		return
	if _held and not is_instance_valid(_shop):
		var dx := p.x - _at.x
		if _drag or absf(p.x - _press_p.x) > 14.0:
			if _sec.drag(_press_p - _sec_at.position, dx):
				_drag = true
				var was := _down
				_down = ""
				_touch(was)
				_vel = lerpf(_vel, dx / maxf(get_process_delta_time(), 0.004), 0.4)
				_move_ms = Time.get_ticks_msec()
		_at = p
		if _drag:
			return
	if not _finger.touching():
		_hover_to(str(_hit(p)[0]))


func _hover_to(h: String) -> void:
	if h == _hover:
		return
	# 鼠标划过只有页签变亮，别的不用重画
	if h.begins_with("tab") or _hover.begins_with("tab"):
		_tabs.queue_redraw()
	_hover = h


func hot(id: String) -> int:
	return 2 if _down == id else (1 if _hover == id else 0)


# ====================================================================
# 自检用
# ====================================================================

## 几大块占的框（界面单位），两两不许压、不许出屏
func ui_overlaps() -> Array:
	var b: Array[Rect2] = [Rect2(_head.position, _head.size), Rect2(_foot.position, _foot.size), _sec_at]
	if _tab != 2:
		b.append(Rect2(_left.position, _left.size))
	var out: Array = []
	for i in b.size():
		if not Rect2(Vector2.ZERO, _v).grow(0.5).encloses(b[i]):
			out.append(["出屏", i])
		for j in range(i + 1, b.size()):
			if b[i].grow(-0.5).intersects(b[j].grow(-0.5)):
				out.append([i, j])
	return out
