extends Control
## 上古传承 · 图鉴页（2026-11-26，壳 = inherit_ui.gd）。照用户给的参考图一（Roblox 武器页）的版式：
##   左：类型栏（全部 / 已得 / 兽 / 元素 / 武 / 魂 / 宝 / 护，各带「得了几 / 共几」）+ 收集度「n / 48」
##   中：大卡轮播——正中一张大的，两侧往后缩、压暗、朝中间转（卡是 inherit_card.gd，小丑牌式倾斜 / 品阶着色器）；
##       拖 / 划（带惯性、吸到最近一张）、点侧卡或左栏 → 弹簧滑过去，←/→ 键、滚轮；点正中那张 = 转一圈给你看
##   右：名字 / 副名 / 品阶章 / 类型 / 熟练 Lv 条 / 四个技能（名字、解锁等级、觉醒珠；未开放的写「技能待参悟」）/ 「养成」「装配」
## 少写字：说明只在点了某个技能那一行时才出一句。卡在正中停稳一会儿，「新」标就消掉；离开图鉴时所有「新」一起消掉。
## fix 轮：轮播首尾相接（≥ 5 枚时两侧总有卡）；左栏每类一枚固定的代表图标；技能键字和局内按钮同一条规则（Store.skill_glyph）；
##   没开放的传承右栏只写一行「传承未启 · 技能待参悟」+ 怎么得到；底下按钮：没得 =「合成 n/m」「去启灵」，未启 / 已装配也能点（提示原因）；
##   触屏时行 / 按钮加高（能点的地方 ≥ 86~88）。
## 2026-11-27 消耗品（DESIGN §十三）：卡上画窗右下角「×N」角标（inherit_card），右栏标签行一枚「灵丹 ×N」小牌（UI.copies_tag）；
##   0 份：卡略暗、数字发灰，熟练 / 觉醒照常显示；桌面在技能行底下说一句「灵丹已用尽 · 启灵或碎片合成再得一份」。
## 2026-11-27 §十四（照 Blox Fruits）：右下那颗主按钮 =「吃下」（花一份灵丹，把它绑成本命传承，之后化龙不限次数）/「本命」（已是本命）；
##   已有别的本命时先确认「将替换当前本命『化龙』」再 Store.bind(id, true)；没份数点了说怎么得。标签行「本命」金章；本命那枚 0 份不压暗。
## 页约定：var shell / var arg / layout(us) / enter() / refresh() / goto(id)。故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const FILTERS := [["all", "全部"], ["owned", "已得"], ["beast", "兽"], ["elem", "元素"], ["arms", "武"], ["soul", "魂"], ["relic", "宝"], ["guard", "护"]]
const RAIL_W := 236.0
const RAIL_Y0 := 100.0           # 左栏第一行从哪儿起（上面是收集度）
const RAIL_STEP := 72.0
const RAIL_H := 68.0
const PANEL_W := 452.0
const ROW_H := 62.0
const CARD_W := 300.0
const BIG := 1.08                # 正中那张放大多少
const SPAN := 260.0              # 拖过这么多（界面单位）= 换一张
const TAP_PX := 14.0
const NEW_CLEAR := 0.9           # 在正中停稳多久消掉「新」
## 左栏每一类的代表图标（固定一枚；这一类一枚没得时画成淡淡的灰影）。全部 = 卡背，已得 = 装配着的那枚
const EMBLEM := {"beast": "jinhu_lieshanzhao", "elem": "jiuxiao_yinlei", "arms": "qiyao_jianzhen", "soul": "yinhun_ling", "relic": "zhoutian_xingpan", "guard": "liuli_huti"}

var shell
var arg := ""
var wheel := true                # 滚轮换卡（自检关掉：隐藏窗口也收得到真鼠标的滚轮）

var _ids: Array = []
var _offset := 0.0
var _target := 0.0
var _ov := 0.0
var _index := -1
var _settled := -1
var _settle_t := 0.0
var _drag := false
var _dx0 := 0.0
var _off0 := 0.0
var _far := 0.0
var _lx := 0.0
var _lt := 0
var _vel := 0.0
var _us := Vector2(1600, 900)
var _cx := 800.0
var _cy := 450.0
var _t := 0.0
var _deal := -1.0                # 进场发牌的计时（负 = 没在发）
var _skill := -1                 # 右栏点开说明的那一行
var _wrap := false               # 轮播首尾相接（≥ 5 枚）
var _touch := false
var _rail_step := RAIL_STEP
var _rail_y0 := RAIL_Y0
var _row_y0 := 262.0
var _row_step := ROW_H + 6.0
var _lv_y := 176.0
var _head: Control
var _desc_bg: Panel

var _stage: Control
var _cards := {}                 # 下标 → 卡
var _spare: Array = []
var _rail: Control
var _rail_btns: Array[Button] = []
var _rail_hl: Control
var _rail_hl_y := 0.0
var _count_big: Label
var _count_bar: Control
var _panel: Control
var _pbg: Panel
var _nm: Label
var _sub: Label
var _tags: HBoxContainer
var _cnt_tag: PanelContainer      # 2026-11-27 消耗品：标签行里的「灵丹 ×N」（没得 = null）
var _lv: Control
var _rows: Array[Button] = []
var _desc: Label
var _btn_grow: Button
var _btn_eq: Button
var _pad := 28.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch = shell != null and bool(shell.get("touch"))
	var t0 := Time.get_ticks_usec()
	_build()
	if OS.get_cmdline_user_args().has("--inh-prof"):
		print("[inh-prof] 图鉴 _build %.1f ms" % (float(Time.get_ticks_usec() - t0) * 0.001))
	_set_filter(str(shell.filter) if shell != null else "all", false)
	var want := arg if Defs.has(arg) else (str(shell.sel_id) if shell != null else "")
	var i := _ids.find(want)
	if i < 0 and Defs.has(want) and shell != null and str(shell.filter) != "all":
		_set_filter("all", false)      # 要看的那枚不在当前筛选里：回到全部
		i = _ids.find(want)
	_index = -1
	_offset = float(maxi(i, 0))
	_target = _offset
	var t1 := Time.get_ticks_usec()
	_place_cards(0.0)
	var t2 := Time.get_ticks_usec()
	_on_index()
	if OS.get_cmdline_user_args().has("--inh-prof"):
		print("[inh-prof] 图鉴 摆卡 %.1f ms  右栏 %.1f ms" % [float(t2 - t1) * 0.001, float(Time.get_ticks_usec() - t2) * 0.001])


# ====================================================================
# 搭
# ====================================================================

func _build() -> void:
	# ---- 中：轮播的舞台（接拖拽 / 点击 / 滚轮）----
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_stage.gui_input.connect(_stage_input)
	_stage.draw.connect(_draw_stage)
	add_child(_stage)
	# ---- 左：类型栏 ----
	_rail = Control.new()
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rail)
	var head := Control.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.position = Vector2.ZERO
	head.size = Vector2(RAIL_W, 96)
	_rail.add_child(head)
	_head = head
	_count_big = UI.outlined(UI.label("", 44, UI.GOLD.lightened(0.15), true), 6)
	_count_big.position = Vector2(4, -6)
	head.add_child(_count_big)
	_count_bar = Control.new()
	_count_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_bar.position = Vector2(6, 60)
	_count_bar.size = Vector2(RAIL_W - 12, 14)
	_count_bar.draw.connect(_draw_count_bar)
	head.add_child(_count_bar)
	_rail_hl = Control.new()
	_rail_hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail_hl.size = Vector2(RAIL_W, RAIL_H)
	_rail_hl.draw.connect(_draw_rail_hl)
	_rail.add_child(_rail_hl)
	for i in FILTERS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size = Vector2(RAIL_W, RAIL_H)
		b.custom_minimum_size = b.size
		b.position = Vector2(0, RAIL_Y0 + float(i) * RAIL_STEP)
		for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		b.draw.connect(_draw_rail_btn.bind(b, i))
		b.pressed.connect(func() -> void:
			if shell != null:
				shell.click(1.0 + 0.04 * float(i))
			_set_filter(str(FILTERS[i][0]), true))
		MetaKit.press_fx(b)
		_rail.add_child(b)
		_rail_btns.append(b)
	# ---- 右：说明栏 ----
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_pbg = Panel.new()
	_pbg.mouse_filter = Control.MOUSE_FILTER_STOP
	_pbg.add_theme_stylebox_override("panel", UI.box(Color(0.07, 0.065, 0.085, 0.86), 24.0, 8.0, Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.07), 2))
	_panel.add_child(_pbg)
	_nm = UI.outlined(UI.label("", 52, UI.TEXT, true), 8)
	_panel.add_child(_nm)
	_sub = UI.label("", 24, UI.TEXT_DIM)
	_panel.add_child(_sub)
	_tags = HBoxContainer.new()
	_tags.add_theme_constant_override("separation", 10)
	_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_tags)
	_lv = Control.new()
	_lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lv.draw.connect(_draw_lv)
	_panel.add_child(_lv)
	for i in 4:
		var r := Button.new()
		r.focus_mode = Control.FOCUS_NONE
		for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			r.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		r.draw.connect(_draw_row.bind(r, i))
		r.pressed.connect(func() -> void:
			_skill = -1 if _skill == i else i
			if shell != null:
				shell.click(1.05 + 0.05 * float(i))
			_show_desc()
			for rr in _rows:
				rr.queue_redraw())
		MetaKit.press_fx(r)
		_panel.add_child(r)
		_rows.append(r)
	# 说明：桌面写在技能行底下；触屏没地方，浮在右栏左边一块深色底上
	_desc_bg = Panel.new()
	_desc_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_bg.add_theme_stylebox_override("panel", UI.box(Color(0.05, 0.045, 0.06, 0.92), 16.0, 5.0, Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.1), 1))
	_desc_bg.visible = false
	_panel.add_child(_desc_bg)
	_desc = UI.label("", 22, Color(UI.TEXT, 0.82))
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_desc)
	var bh := 88.0 if _touch else 70.0
	_btn_grow = UI.btn("养成", 170.0, bh, "gold", 30)
	_btn_grow.pressed.connect(_press_grow)
	_panel.add_child(_btn_grow)
	_btn_eq = UI.btn("吃下", 210.0, bh, "red", 34)
	_btn_eq.pressed.connect(equip)
	_panel.add_child(_btn_eq)


func layout(us: Vector2) -> void:
	_us = us
	var cr: Rect2 = shell.content_rect() if shell != null else Rect2(0, 96, us.x, us.y - 200)
	var top := cr.position.y + (4.0 if _touch else 12.0)
	var bot := cr.end.y - (2.0 if _touch else 8.0)
	_rail.position = Vector2(UI.MARGIN, top)
	_rail.size = Vector2(RAIL_W, bot - top)
	# 左栏：触屏把收集度那块收掉（「全部」那一行本来就写着 n/48），一行行尽量撑到 88 高
	if _touch:
		_head.visible = false
		_rail_y0 = 0.0
		_rail_step = clampf((bot - top) / float(FILTERS.size()), RAIL_STEP, 88.0)
	else:
		_head.visible = true
		_rail_y0 = RAIL_Y0
		_rail_step = RAIL_STEP
	for i in _rail_btns.size():
		_rail_btns[i].size = Vector2(RAIL_W, _rail_step - 4.0)
		_rail_btns[i].position = Vector2(0, _rail_y0 + float(i) * _rail_step)
	_rail_hl.size = Vector2(RAIL_W, _rail_step - 4.0)
	_rail_hl.position.y = _rail_y0 + float(_filter_i()) * _rail_step
	_rail_hl_y = _rail_hl.position.y
	_panel.size = Vector2(PANEL_W, bot - top)
	_panel.position = Vector2(us.x - UI.MARGIN - PANEL_W, top)
	_pbg.size = _panel.size
	var sx0 := UI.MARGIN + RAIL_W + 10.0
	var sx1 := _panel.position.x - 10.0
	_stage.position = Vector2(sx0, cr.position.y)
	_stage.size = Vector2(sx1 - sx0, cr.size.y)
	_cx = (sx1 - sx0) * 0.5
	_cy = cr.size.y * 0.5 - 4.0
	# 右栏里面
	var pad := 28.0
	var w := PANEL_W - pad * 2.0
	_pad = pad
	_nm.position = Vector2(pad, 2.0 if _touch else 14.0)
	_sub.position = Vector2(pad + 4.0, 74.0 if _touch else 86.0)
	_lv_y = 150.0 if _touch else 176.0
	_row_y0 = 212.0 if _touch else 262.0
	_row_step = 86.0 if _touch else ROW_H + 6.0
	_place_head()
	_lv.size = Vector2(w, 56.0 if _touch else 72.0)
	for i in _rows.size():
		_rows[i].position = Vector2(pad - 8.0, _row_y0 + float(i) * _row_step)
		_rows[i].size = Vector2(w + 16.0, _row_step - 4.0 if _touch else ROW_H)
	var by := _panel.size.y - pad - _btn_eq.size.y + (4.0 if not _touch else 8.0)
	_desc.custom_minimum_size = Vector2(w, 0)
	_place_desc()
	_btn_grow.position = Vector2(pad, by)
	_btn_eq.position = Vector2(_panel.size.x - pad - _btn_eq.size.x, by)
	_focus()


## 名字底下那几样跟着有没有副名上下挪
func _place_head() -> void:
	if _touch:
		_tags.position = Vector2(_pad, 110.0 if _sub.visible else 80.0)
		_lv.position = Vector2(_pad, _lv_y if _sub.visible else _lv_y - 26.0)
	else:
		_tags.position = Vector2(_pad, 124.0 if _sub.visible else 96.0)
		_lv.position = Vector2(_pad, _lv_y)


## 说明摆哪：桌面 = 技能行底下；触屏 = 右栏左边浮一块（对着点开的那一行）；没开放的 = 第一行底下（一句怎么得到）
func _place_desc() -> void:
	var w := PANEL_W - _pad * 2.0
	var by := _panel.size.y - _pad - _btn_eq.size.y
	var id := cur_id()
	if id != "" and not Defs.playable(id):
		_desc_bg.visible = false
		_desc.position = Vector2(_pad, _row_y0 + _row_step + 6.0)
		_desc.size = Vector2(w, maxf(by - _desc.position.y - 8.0, 30.0))
		return
	if not _touch:
		_desc_bg.visible = false
		_desc.position = Vector2(_pad, _row_y0 + 4.0 * _row_step + 4.0)
		_desc.size = Vector2(w, maxf(by - _desc.position.y - 8.0, 30.0))
		return
	var dw := 380.0
	_desc.custom_minimum_size = Vector2(dw - 36.0, 0)
	_desc.size = Vector2(dw - 36.0, 0)
	var row_y := _row_y0 + float(maxi(_skill, 0)) * _row_step
	var hgt := maxf(_desc.get_minimum_size().y, 30.0)
	_desc.position = Vector2(-dw - 4.0, row_y + 10.0)
	_desc_bg.position = _desc.position - Vector2(18, 12)
	_desc_bg.size = Vector2(dw, hgt + 24.0)
	_desc_bg.visible = _desc.text != ""
	_desc.custom_minimum_size = Vector2(dw - 36.0, 0)


func enter() -> void:
	MetaKit.slide_in(_rail, Vector2(-80, 0), 0.04, 0.38)
	MetaKit.slide_in(_panel, Vector2(90, 0), 0.08, 0.4)
	_deal = 0.0
	for i in _rail_btns.size():
		var b := _rail_btns[i]
		b.modulate.a = 0.0
		var t := MetaKit.tween(b)
		t.tween_property(b, "modulate:a", 1.0, 0.18).set_delay(0.1 + 0.035 * float(i))


## 壳的提示条横着摆在哪（UI 坐标的中心 x）：中间卡片轮播的正上方（fix2：别压住右栏顶上的名字）
func toast_x() -> float:
	var c := _stage.position + Vector2(_cx, 0.0)
	return (shell.to_ui(self, c) as Vector2).x if shell != null else c.x


func refresh() -> void:
	for c: Control in _cards.values():
		c.call("sync_store")
	_show_panel(false)
	for b in _rail_btns:
		b.queue_redraw()
	_count_bar.queue_redraw()


func goto(id: String) -> void:
	var i := _ids.find(id)
	if i < 0:
		_set_filter("all", true)
		i = _ids.find(id)
	if i >= 0:
		_jump(i)


# ====================================================================
# 筛选 / 轮播
# ====================================================================

func _set_filter(f: String, animate: bool) -> void:
	var keep := cur_id()
	if shell != null:
		shell.filter = f
	_ids = UI.ordered(f)
	for c: Control in _cards.values():
		_release(c)
	_cards.clear()
	var i := maxi(_ids.find(keep), 0)
	_offset = float(i)
	_target = _offset
	_ov = 0.0
	_index = -1
	_settled = -1
	_wrap = _ids.size() >= 5
	if animate:
		_deal = 0.0
		var t := MetaKit.tween(self)
		t.tween_method(func(v: float) -> void:
			_rail_hl_y = v
			_rail_hl.position.y = v, _rail_hl_y, _rail_y0 + float(_filter_i()) * _rail_step, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_rail_hl_y = _rail_y0 + float(_filter_i()) * _rail_step
		_rail_hl.position.y = _rail_hl_y
	_count_big.text = "%d / %d" % [Store.collect_count(), Defs.ROSTER.size()]
	for b in _rail_btns:
		b.queue_redraw()
	_count_bar.queue_redraw()
	if is_inside_tree():
		_place_cards(0.0)
		_on_index()


func cur_id() -> String:
	if _index >= 0 and _index < _ids.size():
		return str(_ids[_index])
	return str(shell.sel_id) if shell != null else ""


## 现在的筛选在左栏第几行
func _filter_i() -> int:
	var f := str(shell.filter) if shell != null else "all"
	for j in FILTERS.size():
		if str(FILTERS[j][0]) == f:
			return j
	return 0


## 轮播的「虚」下标（首尾相接时可以一直往一个方向走）→ 名录里第几枚
func _ri(v: int) -> int:
	var n := _ids.size()
	if n <= 0:
		return 0
	return posmod(v, n) if _wrap else clampi(v, 0, n - 1)


## 往左 / 右一张
func go(dir: int) -> void:
	if _ids.is_empty():
		return
	var t := roundi(_target) + dir
	if not _wrap:
		t = clampi(t, 0, _ids.size() - 1)
	if float(t) != _target:
		_target = float(t)
		if shell != null:
			shell.sfx("reel_tick", -8.0, randf_range(0.95, 1.1))


## 弹簧滑到第 i 枚（首尾相接时走近的那边；远了先把起点挪近，免得一路刷过去）
func _jump(i: int) -> void:
	var v := i
	if _wrap:
		var n := _ids.size()
		var cur := roundi(_offset)
		var d := posmod(i - posmod(cur, n), n)
		if d > n / 2:
			d -= n
		v = cur + d
	if absf(float(v) - _offset) > 2.5:
		_offset = float(v) - signf(float(v) - _offset) * 2.2
	_target = float(v)


func _cur_card() -> Control:
	return _cards.get(roundi(_offset))


func _new_card() -> Control:
	var c: Control = Card.new()
	c.size = Vector2(CARD_W, CARD_W * Card.H0 / Card.W0)
	c.set("hd", true)          # fix2：轮播的卡都是大卡，天 / 神阶用 384² 的图标
	_stage.add_child(c)
	return c


func _release(c: Control) -> void:
	c.visible = false
	_spare.append(c)


## x 方向：正中两侧越远挤得越紧；s：越远越小
static func _xcurve(a: float) -> float:
	if a <= 1.0:
		return 262.0 * a
	if a <= 2.0:
		return 262.0 + 118.0 * (a - 1.0)
	return 380.0 + 60.0 * (a - 2.0)


static func _scurve(a: float) -> float:
	return BIG - (BIG - 0.64) * minf(a, 1.0) - 0.14 * clampf(a - 1.0, 0.0, 1.0) - 0.08 * clampf(a - 2.0, 0.0, 1.0)


func _place_cards(dt: float) -> void:
	var n := _ids.size()
	if n == 0:
		for c: Control in _cards.values():
			_release(c)
		_cards.clear()
		return
	var lo := floori(_offset) - 3
	var hi := ceili(_offset) + 3
	if not _wrap:
		lo = maxi(lo, 0)
		hi = mini(hi, n - 1)
	for i: int in _cards.keys():
		# 首尾相接、枚数不多时：离正中太远（看不见）的那几格别建，免得同一枚在两头各出现一次
		if i < lo or i > hi or (_wrap and n < 7 and absf(float(i) - _offset) > 2.4):
			_release(_cards[i])
			_cards.erase(i)
	var order: Array = []
	for i in range(lo, hi + 1):
		if _wrap and n < 7 and absf(float(i) - _offset) > 2.4:
			continue
		var c: Control = _cards.get(i)
		if c == null:
			c = _spare.pop_back() if not _spare.is_empty() else _new_card()
			c.visible = true
			c.call("set_card", str(_ids[_ri(i)]))
			_cards[i] = c
		var d := float(i) - _offset
		var a := absf(d)
		var s := _scurve(a)
		# 进场发牌：按离正中远近错开，从下面弹上来
		var dy := 0.0
		var da := 1.0
		if _deal >= 0.0:
			var p := clampf((_deal - 0.06 - 0.07 * a) / 0.5, 0.0, 1.0)
			var e := 1.0 + 2.70158 * pow(p - 1.0, 3.0) + 1.70158 * pow(p - 1.0, 2.0)
			dy = (1.0 - e) * 420.0
			da = clampf(p * 3.0, 0.0, 1.0)
		c.scale = Vector2(s, s)
		c.position = Vector2(_cx + signf(d) * _xcurve(a), _cy + a * 16.0 + dy) - c.size * 0.5
		var lean := clampf(-_ov * 0.06, -0.22, 0.22)
		c.set("ext_tilt", Vector2(clampf(d * 0.58, -0.66, 0.66) + lean, 0.0))
		c.set("dim", clampf(a * 0.6, 0.0, 0.72))
		c.set("hover_tilt", a < 0.35 and not _drag)
		c.set("glow", 0.18 * clampf(1.0 - a * 2.0, 0.0, 1.0))
		c.set("fx", 1.0 - clampf(a - 1.0, 0.0, 1.0) * 0.5)
		c.modulate.a = clampf(2.35 - a, 0.0, 1.0) * da
		order.append([a, c])
	order.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
	for j in order.size():
		var cc: Control = order[j][1]
		if cc.get_index() != j:
			_stage.move_child(cc, j)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	if _deal >= 0.0:
		_deal += dt
		if _deal > 1.4:
			_deal = -1.0
	var n := _ids.size()
	if not _drag and n > 0:
		var acc := (_target - _offset) * 150.0 - _ov * 17.0
		_ov += acc * dt
		_offset += _ov * dt
		if absf(_target - _offset) < 0.0015 and absf(_ov) < 0.02:
			_offset = _target
			_ov = 0.0
	_place_cards(dt)
	var ni := _ri(roundi(_offset))
	if n > 0 and ni != _index:
		_index = ni
		_on_index()
		if shell != null and _drag:
			shell.sfx("reel_tick", -10.0, randf_range(0.92, 1.12))
	# 停稳：正中那张弹一下、亮一下；停够一会儿把「新」消掉
	if n > 0 and not _drag and absf(_offset - _target) < 0.03 and absf(_ov) < 0.3:
		if _settled != _index:
			_settled = _index
			_settle_t = 0.0
			var c := _cur_card()
			if c != null and _deal < 0.0:
				c.call("pop", 1.06)
				c.call("kick_glow", 0.5)
		else:
			_settle_t += dt
			if _settle_t >= NEW_CLEAR and _settle_t - dt < NEW_CLEAR:
				var id := cur_id()
				if Store.is_new(id):
					Store.clear_new(id)
					var c2 := _cur_card()
					if c2 != null:
						c2.call("sync_store")
						c2.call("pop", 1.1)
					_show_panel(false)
					for b in _rail_btns:
						b.queue_redraw()
	elif _drag:
		_settled = -1
	_lv.queue_redraw()
	_stage.queue_redraw()
	if shell != null:
		shell.page_par = sin(_offset * 0.6) * 36.0


## 舞台底下：正中那张卡脚下一汪品阶色的光（像展台）
func _draw_stage() -> void:
	var id := cur_id()
	if id == "":
		return
	var col := Defs.tier_col(Defs.tier_of(id))
	if not Store.is_owned(id):
		col = col.lerp(Color(0.5, 0.5, 0.55), 0.6)
	var g := MetaKit.grad_glow()
	var w := 420.0
	var h := 90.0
	var p := Vector2(_cx, _cy + 255.0)
	_stage.draw_texture_rect(g, Rect2(p - Vector2(w, h) * 0.5, Vector2(w, h)), false, Color(col, 0.42 + 0.06 * sin(_t * 2.0)))
	_stage.draw_texture_rect(g, Rect2(p - Vector2(w, h) * 0.25, Vector2(w, h) * 0.5), false, Color(col.lerp(Color.WHITE, 0.5), 0.3))


## 正中换了一张：右栏换内容、壳的背景光换色
func _on_index() -> void:
	if _ids.is_empty():
		_show_panel(true)
		return
	if shell != null:
		shell.sel_id = cur_id()
	_skill = -1
	_show_panel(true)
	_focus()


func _focus() -> void:
	if shell == null or _ids.is_empty():
		return
	var id := cur_id()
	var t := Defs.tier_of(id)
	var col := Defs.tier_col(t)
	if not Store.is_owned(id):
		col = col.lerp(Color(0.5, 0.5, 0.55), 0.6)
	shell.set_focus(_stage.position + Vector2(_cx, _cy), col, 0.55 if t >= 3 and Store.is_owned(id) else (0.18 if t >= 2 else 0.0), 600.0)


# ====================================================================
# 右栏
# ====================================================================

func _show_panel(animate: bool) -> void:
	var id := cur_id()
	if id == "" or not Defs.has(id):
		_nm.text = ""
		_sub.text = ""
		return
	var e := Defs.entry(id)
	var t := int(e["tier"])
	var tc := Defs.tier_col(t)
	var owned := Store.is_owned(id)
	var play := Defs.playable(id)
	_nm.text = str(e["name"])
	_nm.add_theme_color_override("font_color", tc.lerp(Color.WHITE, 0.55) if owned else UI.TEXT_DIM)
	_sub.text = str(e.get("sub", ""))
	_sub.visible = _sub.text != ""
	_place_head()
	for c in _tags.get_children():
		c.queue_free()
	var ttag := _tag(Defs.tier_name(t), tc, true)
	if UI.no_draw(t):
		UI.apex_chip(ttag)      # 帝阶：墨青底 + 霜白边
	_tags.add_child(ttag)
	_tags.add_child(_tag(Defs.type_name(str(e["type"])), Color(0.75, 0.74, 0.8), false))
	if Store.is_bound(id) and play:
		_tags.add_child(_tag("本命", Color(1.0, 0.72, 0.28), true))
	elif owned and not play:
		_tags.add_child(_tag("传承未启", Color(0.62, 0.6, 0.66), false))
	if owned:
		# 2026-11-27 消耗品：手里几份灵丹（小灵丹 + ×N；0 份发灰，熟练 / 觉醒照常显示；永久写「永久」）
		_cnt_tag = UI.copies_tag(id, 23)
		_tags.add_child(_cnt_tag)
	else:
		_cnt_tag = null
	# 没开放的：四行「技能待参悟」收成一行
	for i in _rows.size():
		_rows[i].visible = play or i == 0
		_rows[i].queue_redraw()
	_show_desc()
	# 底下两颗（都能点：做不了的点了说为什么）：
	#   没得 =「合成 有/要」（去炼化合成这一枚）+「去启灵」；没开放 =「养成」+「未启」；本命 =「养成」+「本命」；否则「养成」+「吃下」（没份数是灰的）
	var t2 := Defs.tier_of(id)
	if not owned:
		_btn_grow.text = "合成 %s/%s" % [_kfmt(Store.shards(t2)), _kfmt(int(Defs.SYNTH_COST[t2]))]      # §十八：本阶碎片
		# fix2：随包毛笔字下「合成 160/100」比 170 宽的钮还宽；§十四 碎片数上千了：千以上写成 4.6k（手机上字别小于 21）
		_btn_grow.add_theme_font_size_override("font_size", 22)
		UI.style_btn(_btn_grow, "gold" if Store.shards(t2) >= int(Defs.SYNTH_COST[t2]) else "slate")
		_btn_eq.text = "去融合" if UI.no_draw(t2) else "去启灵"      # 帝阶不进启灵池
		UI.style_btn(_btn_eq, "red")
	else:
		_btn_grow.text = "养成"
		_btn_grow.add_theme_font_size_override("font_size", 30)
		UI.style_btn(_btn_grow, "gold")
		if not play:
			_btn_eq.text = "未启"
			UI.style_btn(_btn_eq, "slate")
		elif Store.is_bound(id):
			_btn_eq.text = "本命"
			UI.style_btn(_btn_eq, "slate")
		else:
			_btn_eq.text = "吃下"
			UI.style_btn(_btn_eq, "red" if Store.can_use(id) else "slate")
	_btn_grow.reset_size()        # 字变短了也缩回 170（别留着上一枚撑大的宽）
	_btn_eq.disabled = false
	if animate:
		for c: Control in [_nm, _sub, _tags, _lv]:
			c.modulate.a = 0.0
			MetaKit.tween(c).tween_property(c, "modulate:a", 1.0, 0.16)
		_nm.position.x = _pad + 18.0
		MetaKit.tween(_nm).tween_property(_nm, "position:x", _pad, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for i in _rows.size():
			var r := _rows[i]
			r.modulate.a = 0.0
			MetaKit.tween(r).tween_property(r, "modulate:a", 1.0, 0.14).set_delay(0.03 * float(i))


## 上万才写成「12.3k」（§二十五 合成价是三位数、余额常见四位数，9999 以内照写；按钮上的「合成 有/要」别撑宽）
static func _kfmt(n: int) -> String:
	return Defs.short_n(n)


func _tag(text: String, col: Color, solid: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(col.darkened(0.35), 0.95) if solid else Color(col, 0.12)
	s.border_color = Color(col.lightened(0.2), 0.9)
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 2.0
	s.content_margin_bottom = 4.0
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 1
	s.shadow_offset = Vector2(0, 3)
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label(text, 23, Color(1, 0.98, 0.92) if solid else col.lightened(0.3), solid)
	p.add_child(l)
	return p


func _show_desc() -> void:
	var id := cur_id()
	if id != "" and not Defs.playable(id):
		# 没开放的：一句怎么得到 / 能拿它干什么
		var t := Defs.tier_of(id)
		if Store.is_owned(id):
			_desc.text = "技能还在参悟，暂不能吃下；可以收藏、攒觉醒、当融合材料"
		elif UI.no_draw(t):
			_desc.text = "%s可得，或花%s ×%d 合成（现有 %d）" % [UI.fuse_src(t), Defs.shard_name(t), int(Defs.SYNTH_COST[t]), Store.shards(t)]
		else:
			_desc.text = "启灵抽取，或花%s ×%d 合成（现有 %d）" % [Defs.shard_name(t), int(Defs.SYNTH_COST[t]), Store.shards(t)]
		_desc.add_theme_color_override("font_color", Color(UI.TEXT, 0.82))
		_desc.modulate.a = 1.0
		_place_desc()
		return
	if _skill < 0:
		# §十四：桌面在技能行底下说一句（触屏那块浮窗只给技能说明）——本命 = 化龙不限次数；手里没灵丹的 = 怎么再得一份才能吃下
		var bound := not _touch and id != "" and Store.is_bound(id)
		var out := not _touch and not bound and id != "" and Store.is_owned(id) and not Store.can_use(id)
		_desc.text = "本命传承 · 化龙不限次数，只看冷却" if bound else (("没有灵丹 · %s得一份才能吃下" % UI.get_hint(Defs.tier_of(id))) if out else "")
		_desc.add_theme_color_override("font_color", Color(1.0, 0.82, 0.5, 0.95) if bound else (Color(1.0, 0.66, 0.56, 0.95) if out else Color(UI.TEXT, 0.82)))
		_place_desc()
		return
	_desc.add_theme_color_override("font_color", Color(UI.TEXT, 0.82))
	var row := Defs.skill_row(id, _skill)
	var txt := str(row.get("desc", ""))
	if Store.skill_awakened(id, _skill) and str(row.get("awake", "")) != "":
		txt = str(row.get("awake", ""))
	_desc.text = txt
	_place_desc()
	_desc.modulate.a = 0.0
	MetaKit.tween(_desc).tween_property(_desc, "modulate:a", 1.0, 0.16)


## 熟练度：「熟练」+ Lv 大字 + 经验条（满级写圆满，没得写未得）
func _draw_lv() -> void:
	var id := cur_id()
	if id == "":
		return
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	var w := _lv.size.x
	var owned := Store.is_owned(id)
	var tc := Defs.tier_col(Defs.tier_of(id))
	var ink := Color(0.02, 0.02, 0.03, 0.9)
	var lv := Store.lv(id)
	if not owned:
		# 没得：一个「未得」就够（不画空经验条）
		_lv.draw_string_outline(bf, Vector2(0, 34), "未得", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 6, ink)
		_lv.draw_string(bf, Vector2(0, 34), "未得", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(UI.TEXT_DIM, 0.95))
		return
	_lv.draw_string_outline(f, Vector2(0, 30), "熟练", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, ink)
	_lv.draw_string(f, Vector2(0, 30), "熟练", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(UI.TEXT_DIM, 0.95))
	var big := "Lv %d" % lv
	_lv.draw_string_outline(f, Vector2(62, 34), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 6, ink)
	_lv.draw_string(f, Vector2(62, 34), big, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, UI.GOLD.lightened(0.2))
	var frac := Store.lv_frac(id)
	var note := "圆满" if lv >= Defs.MAX_LV else "%d / %d" % [int(Store.xp(id)), Defs.xp_need(lv)]
	var ns := f.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	_lv.draw_string_outline(f, Vector2(w - ns.x, 32), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, ink)
	_lv.draw_string(f, Vector2(w - ns.x, 32), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.95, 0.86, 0.92))
	var br := Rect2(0, 40 if _touch else 48, w, 16)
	_lv.draw_style_box(UI.box(Color(0.02, 0.02, 0.03, 0.85), 8.0), br)
	if frac > 0.0:
		var fr := Rect2(br.position + Vector2(2, 2), Vector2((br.size.x - 4) * frac, br.size.y - 4))
		_lv.draw_style_box(UI.box(tc.darkened(0.1), 6.0), fr)
		_lv.draw_rect(Rect2(fr.position + Vector2(4, 1), Vector2(maxf(fr.size.x - 8, 0), 3)), Color(1, 1, 1, 0.35))
		var gx := fr.position.x + fr.size.x
		_lv.draw_circle(Vector2(gx, br.position.y + 8), 6.0 + 1.5 * sin(_t * 4.0), Color(tc.lightened(0.5), 0.8), true, -1.0, true)


## 一行技能：键字圆片 + 名字 + 解锁等级（没到才写）+ 觉醒珠
func _draw_row(b: Button, i: int) -> void:
	var id := cur_id()
	if id == "":
		return
	var row := Defs.skill_row(id, i)
	var open := bool(row["open"])
	var owned := Store.is_owned(id)
	var unlocked := owned and Store.skill_unlocked(id, i)
	var awake := owned and Store.skill_awakened(id, i)
	var tc := Defs.tier_col(Defs.tier_of(id))
	var mode := b.get_draw_mode()
	var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
	var sel := _skill == i
	var r := Rect2(Vector2.ZERO, b.size)
	b.draw_style_box(UI.box(Color(1, 1, 1, 0.07 if hot or sel else 0.035), 14.0, 0.0, Color(0, 0, 0, 0), Color(tc, 0.8) if sel else Color(0, 0, 0, 0), 2 if sel else 0), r)
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	# 键字圆片
	var c := Vector2(36, r.size.y * 0.5)
	var glyph := "？"
	if open:
		glyph = Store.skill_glyph(id, i) if owned else (Defs.skill_glyph(id, i) if Defs.skill_glyph(id, i) != "" else str(row["key"]))
	var lit := open and unlocked
	b.draw_circle(c + Vector2(0, 3), 25.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	b.draw_circle(c, 25.0, tc.darkened(0.55) if lit else Color(0.12, 0.115, 0.14), true, -1.0, true)
	b.draw_arc(c, 24.0, 0.0, TAU, 40, Color(tc.lightened(0.2), 0.95) if lit else Color(1, 1, 1, 0.18), 2.5, true)
	var gs := bf.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
	b.draw_string(bf, c + Vector2(-gs.x * 0.5, bf.get_ascent(30) - bf.get_height(30) * 0.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
			Color(1, 0.97, 0.9) if lit else Color(1, 1, 1, 0.35))
	# 名字
	var nm := str(row["name"])
	if awake and str(row.get("awake_name", "")) != "":
		nm = str(row["awake_name"])
	if not open:
		nm = "传承未启 · 技能待参悟"
	var ncol := UI.TEXT if lit else Color(UI.TEXT_DIM, 0.75)
	if not open:
		ncol = Color(UI.TEXT_DIM, 0.55)
	if awake:
		ncol = tc.lerp(Color.WHITE, 0.45)
	var fs := 26 if open else 23
	b.draw_string(f, Vector2(74, r.size.y * 0.5 + f.get_ascent(fs) - f.get_height(fs) * 0.5), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ncol)
	if not open:
		return      # 没开放的：就这一行，不画觉醒珠
	# 右边：觉醒珠（亮 = 这一招觉醒了）
	var pc := Vector2(r.size.x - 30.0, r.size.y * 0.5)
	var pts := PackedVector2Array([pc + Vector2(0, -15), pc + Vector2(15, 0), pc + Vector2(0, 15), pc + Vector2(-15, 0)])
	if awake:
		b.draw_circle(pc, 20.0 + 2.0 * sin(_t * 4.0 + float(i)), Color(tc, 0.22), true, -1.0, true)
		b.draw_colored_polygon(pts, tc.lerp(Color.WHITE, 0.3))
	else:
		b.draw_colored_polygon(pts, Color(0.08, 0.075, 0.1))
	var loop := pts.duplicate()
	loop.append(pts[0])
	b.draw_polyline(loop, Color(tc.lightened(0.3), 0.95) if awake else Color(1, 1, 1, 0.25), 2.0, true)
	var aw_s := "觉"
	var as_ := bf.get_string_size(aw_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
	b.draw_string(bf, pc + Vector2(-as_.x * 0.5, bf.get_ascent(21) - bf.get_height(21) * 0.5), aw_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 21,
			Color(0.1, 0.06, 0.02) if awake else Color(1, 1, 1, 0.3))
	# 解锁等级：没到才写（带一把小锁；未开放的传承不写）
	if open and not unlocked:
		var u := "Lv%d" % int(row["unlock"])
		var us_ := f.get_string_size(u, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		var ux := pc.x - 30.0 - us_.x
		b.draw_string(f, Vector2(ux, r.size.y * 0.5 + f.get_ascent(22) - f.get_height(22) * 0.5), u, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UI.GOLD, 0.75))
		var lk := Vector2(ux - 18.0, r.size.y * 0.5 + 2.0)
		b.draw_rect(Rect2(lk + Vector2(-8, -3), Vector2(16, 12)), Color(UI.GOLD, 0.7))
		b.draw_arc(lk + Vector2(0, -4), 5.5, PI, TAU, 12, Color(UI.GOLD, 0.7), 2.5, true)


# ====================================================================
# 左栏
# ====================================================================

func _filter_count(f: String) -> Array:
	var ids := UI.ordered(f)
	var got := 0
	for id: Variant in ids:
		if Store.is_owned(str(id)):
			got += 1
	return [got, ids.size()]


func _draw_rail_btn(b: Button, i: int) -> void:
	var key := str(FILTERS[i][0])
	var sel := shell != null and str(shell.filter) == key
	var mode := b.get_draw_mode()
	var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
	if hot and not sel:
		b.draw_style_box(UI.box(Color(1, 1, 1, 0.06), 14.0), Rect2(Vector2.ZERO, b.size))
	var bf := UiStyle.brush()
	var f := UiStyle.kai()
	var txt := str(FILTERS[i][1])
	var fs := 31
	var y := b.size.y * 0.5 + bf.get_ascent(fs) - bf.get_height(fs) * 0.5
	# 这一类的代表图标（固定一枚，EMBLEM）：这一类得过就是亮的，一枚没得是淡淡的灰影；全部 = 一叠卡背，已得 = 装配着的那枚
	var isz := 50.0 if sel else 44.0
	var ip := Vector2(10.0 + (50.0 - isz) * 0.5, (b.size.y - isz) * 0.5)
	if key == "all":
		var bk := UI._tex("res://assets/inherit/card_back.png")
		if bk != null:
			for kk in 2:
				var rr := Rect2(ip + Vector2(6.0 + 10.0 * float(kk), 2.0 - 2.0 * float(kk)), Vector2(isz * 0.62, isz * 0.92))
				b.draw_texture_rect(bk, rr, false, Color(1, 1, 1, 0.75 + 0.25 * float(kk)))
	else:
		var rep_id := str(EMBLEM.get(key, ""))
		if key == "owned":
			rep_id = Store.equipped() if Store.equipped() != "" else (str(Store.owned_ids()[0]) if not Store.owned_ids().is_empty() else "")
		var any_owned: bool = key == "owned" or int(_filter_count(key)[0]) > 0
		var ic := UI.icon(rep_id) if rep_id != "" else null
		if ic != null:
			b.draw_texture_rect(ic, Rect2(ip + Vector2(2, 4), Vector2(isz, isz)), false, Color(0, 0, 0, 0.3))
			b.draw_texture_rect(ic, Rect2(ip, Vector2(isz, isz)), false, Color(1, 1, 1, 1) if any_owned else Color(0.55, 0.55, 0.62, 0.55))
	var tx := 70.0
	b.draw_string_outline(bf, Vector2(tx, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.02, 0.02, 0.03, 0.85))
	b.draw_string(bf, Vector2(tx, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.GOLD.lightened(0.3) if sel else (UI.TEXT if hot else UI.TEXT_DIM))
	var cnt := _filter_count(key)
	var ct := str(cnt[0]) if key == "owned" else "%d/%d" % [int(cnt[0]), int(cnt[1])]
	var cs := f.get_string_size(ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	var cp := Vector2(b.size.x - 16 - cs.x, b.size.y * 0.5 + f.get_ascent(24) - f.get_height(24) * 0.5)
	b.draw_string_outline(f, cp, ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, Color(0.02, 0.02, 0.03, 0.85))
	b.draw_string(f, cp, ct, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.95, 0.85, 0.95) if sel else Color(0.86, 0.84, 0.8, 0.92))
	# 这一类里有新得的：小红点
	if key != "all":
		for id: Variant in UI.ordered(key):
			if Store.is_new(str(id)):
				b.draw_circle(Vector2(54, 14), 7.0, Color(1, 0.26, 0.2), true, -1.0, true)
				break


## 选中那一类底下的一块厚色片（切换时弹簧滑过去）
func _draw_rail_hl() -> void:
	var r := Rect2(Vector2.ZERO, _rail_hl.size)
	_rail_hl.draw_style_box(UI.box(UI.RED.darkened(0.25), 14.0), Rect2(r.position + Vector2(0, 5), r.size))
	_rail_hl.draw_style_box(UI.box(UI.RED, 14.0, 0.0, Color(0, 0, 0, 0), Color(UI.GOLD, 0.7), 2), r)
	_rail_hl.draw_rect(Rect2(Vector2(14, 5), Vector2(r.size.x - 28, 3)), Color(1, 1, 1, 0.2))


func _draw_count_bar() -> void:
	var r := Rect2(Vector2.ZERO, _count_bar.size)
	_count_bar.draw_style_box(UI.box(Color(0.02, 0.02, 0.03, 0.8), 7.0), r)
	var k := float(Store.collect_count()) / float(maxi(Defs.ROSTER.size(), 1))
	if k > 0.0:
		var fr := Rect2(r.position + Vector2(2, 2), Vector2((r.size.x - 4) * k, r.size.y - 4))
		_count_bar.draw_style_box(UI.box(UI.GOLD.darkened(0.1), 5.0), fr)
		_count_bar.draw_rect(Rect2(fr.position + Vector2(3, 1), Vector2(maxf(fr.size.x - 6, 0), 2)), Color(1, 1, 1, 0.4))


# ====================================================================
# 操作
# ====================================================================

## 底下右边那颗：没得 = 去启灵；没开放 / 已是本命 / 没灵丹 = 说一句为什么；否则「吃下」——花一份把它绑成本命传承（§十四）。
## 已有别的本命：先确认「将替换当前本命『X』」，确认了 Store.bind(id, true)。名字沿用「装配」那版（ui_test 直接调它）
func equip() -> void:
	var id := cur_id()
	if shell != null:
		if not Store.is_owned(id):
			shell.click(1.1)
			if UI.no_draw(Defs.tier_of(id)):
				shell.open_page("forge", "fuse:%d" % (Defs.tier_of(id) - 1))      # 帝阶：开在融合台的神阶那一档
			else:
				shell.open_page("draw")
			return
		if not Defs.playable(id):
			shell.warn("传承未启：技能还在参悟，暂不能吃下")
			MetaKit.pop(_btn_eq, 1.06)
			return
		if Store.is_bound(id):
			shell.toast("本命传承：局内果键化的就是「%s」，不限次数" % Defs.name_of(id), UI.GOLD)
			MetaKit.pop(_btn_eq, 1.06)
			return
		if not Store.can_use(id):
			shell.warn(("没有这枚传承的灵丹 · %s可得" % UI.get_hint(Defs.tier_of(id))) if UI.no_draw(Defs.tier_of(id)) else Defs.NO_COPY_HINT)
			MetaKit.pop(_btn_eq, 1.06)
			return
		var old := Store.bound_id()
		if old != "" and old != id:
			var cost := Store.bind_cost(id)
			var left := Store.cnt(id) - cost
			shell.confirm("%s「%s」\n吃下「%s」%s\n要换回「%s」得再花它一份灵丹" % [Defs.BIND_HINT, Defs.name_of(old), Defs.name_of(id),
					("（永久传承，不花灵丹）" if cost == 0 else "花一份灵丹（剩 ×%d）" % left), Defs.name_of(old)], "吃下替换",
					func() -> void: _do_bind(id, true, old))
			return
	_do_bind(id, false)


func _do_bind(id: String, force: bool, previous := "") -> void:
	var err := ""
	if Store.is_remote():
		# 确认弹窗针对特定旧本命，不能让迟到的确认替换另一枚。
		var intent := {"op": "bind", "id": id}
		if force:
			intent["replace"] = previous
		var reply: Dictionary = await shell.request_inherit(intent)
		if not is_inside_tree() or not reply.get("ok", false):
			return
	else:
		err = Store.bind(id, force)
	if err != "":
		if shell != null:
			shell.warn(err)
		return
	var c := _cur_card()
	for cc: Control in _cards.values():
		cc.call("sync_store")
	if c != null:
		c.call("pop", 1.18)
		c.call("kick_glow", 1.6)
	if shell != null:
		var tc := Defs.tier_col(Defs.tier_of(id))
		var p: Vector2 = shell.to_ui(_stage, Vector2(_cx, _cy))
		shell.burst(p, tc.lerp(Color.WHITE, 0.3), 34, 760.0)
		shell.burst(p, tc, 14, 260.0, "glow", 46.0)
		shell.sfx("awaken", -6.0, 1.15)
		shell.shake(0.35)
		shell.ok("本命传承：%s" % Defs.name_of(id))
	_show_panel(false)
	if _cnt_tag != null and is_instance_valid(_cnt_tag):
		UI.update_copies_tag(_cnt_tag, id, true)
	MetaKit.pop(_btn_eq, 1.12)


## 底下左边那颗：有 = 养成；没得 = 去炼化合成这一枚
func _press_grow() -> void:
	if shell == null:
		return
	shell.click(1.1)
	var id := cur_id()
	if Store.is_owned(id):
		shell.open_page("grow", id)
	else:
		shell.open_page("forge", id)


## 离开图鉴（换页 / 关页）：所有「新」一起消掉（十连以后一张张去正中停一会儿太累）
func _exit_tree() -> void:
	Store.clear_all_new()


func _stage_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag = true
				_dx0 = mb.position.x
				_off0 = _offset
				_far = 0.0
				_lx = mb.position.x
				_lt = Time.get_ticks_msec()
				_vel = 0.0
			elif _drag:
				_drag = false
				_release_drag(mb.position)
			_stage.accept_event()
		elif wheel and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_UP):
			go(1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			_stage.accept_event()
	elif e is InputEventMouseMotion and _drag:
		var mm := e as InputEventMouseMotion
		var dx := mm.position.x - _dx0
		_far = maxf(_far, absf(dx))
		var o := _off0 - dx / SPAN
		var hi := float(maxi(_ids.size() - 1, 0))
		if not _wrap:
			if o < 0.0:
				o *= 0.3
			elif o > hi:
				o = hi + (o - hi) * 0.3
		var now := Time.get_ticks_msec()
		var el := float(now - _lt) * 0.001
		if el > 0.004:
			_vel = lerpf(_vel, -(mm.position.x - _lx) / SPAN / el, 0.6)
			_lx = mm.position.x
			_lt = now
		_ov = (o - _offset) / maxf(get_process_delta_time(), 0.001) if _far > TAP_PX else 0.0
		_offset = o
		_stage.accept_event()


## 松手：挪得少 = 点（点正中 = 转一圈，点两侧 = 滑过去）；划了 = 带惯性、吸到最近一张
func _release_drag(p: Vector2) -> void:
	var n := _ids.size()
	if n == 0:
		return
	if _far < TAP_PX:
		_offset = _off0
		var hit := _hit(p)
		if hit < 0:
			return
		if hit == roundi(_offset):
			var c := _cur_card()
			if c != null:
				c.call("spin")
				if shell != null:
					shell.sfx("card_flip", -4.0, 1.0)
		else:
			_target = float(hit)
			_ov = 0.0
			if shell != null:
				shell.sfx("reel_tick", -6.0, 1.05)
		return
	if float(Time.get_ticks_msec() - _lt) > 110.0:
		_vel = 0.0
	_ov = _vel
	var t := roundi(_offset + clampf(_vel * 0.28, -4.0, 4.0))
	_target = float(t if _wrap else clampi(t, 0, n - 1))


## 点在哪张卡上（先看画在上面的）
func _hit(p: Vector2) -> int:
	var best := -1
	var best_a := 99.0
	for i: int in _cards.keys():
		var c: Control = _cards[i]
		if not c.visible:
			continue
		var d := float(i) - _offset
		var a := absf(d)
		if a > 2.35:
			continue      # 看不见的那几张
		var s := _scurve(a)
		var cxp := _cx + signf(d) * _xcurve(a)
		var hw := c.size.x * 0.5 * s * (0.8 if a > 0.3 else 1.0)
		var hh := c.size.y * 0.5 * s
		if absf(p.x - cxp) <= hw and absf(p.y - (_cy + a * 16.0)) <= hh and a < best_a:
			best = i
			best_a = a
	return best


func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree() or (shell != null and bool(shell.modal_open())):
		return
	if e.is_action_pressed("ui_left"):
		go(-1)
	elif e.is_action_pressed("ui_right"):
		go(1)
	else:
		return
	get_viewport().set_input_as_handled()
