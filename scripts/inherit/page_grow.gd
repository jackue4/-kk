extends Control
## 上古传承 · 养成页（壳 = inherit_ui.gd）。2026-12-08 重排成「晴空漫画」亮版（规范 _tasks/vivid/STYLE.md、版式 _tasks/vivid/ROSTER_PAGES.md §二）。
## 用户原话（第一轮）：「养成这块的管理做的很不好，也不方便管理，一次只能看到一张卡片，点一下张才能切换，我希望左侧有个预览，能简单看到三-4个即可，
##   可以通过左侧这个列表快速切换到其它的传承去养成」；
## 第二轮（给了绝区零式角色页的参考图）：「养成做的太花了，我觉得你可以参考这个交互，左侧是一个轮盘的样式，去选要养成的卡片，
##   右侧是详细的信息，也可以看到属性，技能，觉醒状态，通过小页签切换，调整一下交互方向」。
## 版式：
##   左：传承轮盘——贴着屏幕左缘一只深色大轮，圆头像沿着轮的右弧排开（一屏 5 个），转到正中（右端）的那个 = 选中：放大 + 粉色名字签往右探出来；
##       上下拖 = 转轮（松手吸到最近的一格、换成那一枚）、点头像 = 转过去、滚轮 / 方向键一格一格；左下「已得 / 全部」切换 + 第几 / 共几。
##   中：大卡（inherit_card，不换皮；点一下转、左右划换），身后只有一行很淡的名字水印 + 一块硬影子，不加别的装饰。
##   右：一块白面板——顶上三颗小页签「属性 / 技能 / 觉醒」→ 名字卡（名字 + 品阶 / 类型 / 灵丹 ×N / 本命 + 右边图标）→ 熟练条（经验 + Lv）
##       → 页签内容（属性两列表格 / 技能四行 / 觉醒四行，点一行出全文）→ 底下粉色「碎片合成一份」（份数吃光了左边多一颗「去启灵 / 去融合」）。
## 第三轮（12-08 晚）：「质感不够，不要用这种直角，做点倒角，圆润一点，卡片底下的投影也很假……将整体质感提升一下」
##   → 全页换 vk_soft.gd 的圆润画法：圆角面 + 釉面渐变 + 羽化软影；页签 = 凹槽里滑动的粉色胶囊；轮盘有厚度、头像是有体积的圆；
##     卡下的影子 = 径向羽化的接触影，跟着卡的待机浮动 / 翻面 / 抬起变淡变宽；卡后一团柔光把卡从网格底上托出来。
## 以前的规则都留着：键字同图鉴 / 局内（Store.skill_glyph）；碎片不够照样能点、说碎片哪里掉；本命 0 份不算用尽；帝阶「去融合」；数字滚动。
## 页约定：var shell / var arg / layout(us) / enter() / refresh() / goto(id) / toast_x() / lite_block()（有 = 亮页）。故意不写 class_name。
## 自检（_tasks/inherit/ui_test.gd 的 grow / apexgrow）认：_id / _btn / _cost_lab / _cost_ic / _btn_get / _cnt_tag（meta lab / empty）/ _card / goto / refresh / ← 键。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKSoftButton := preload("res://scripts/vivid/vk_soft_button.gd")

const STEP := 0.4                   # 轮上相邻两个头像差多少弧度（约 23°）
const ARC := 1.05                   # 轮半径按这个角度撑满内容区高度（±60°）
const VIS_A := 0.86                 # 离正中多少弧度以内画头像（±49°：选中 + 上下各两个，一屏 5 个；再往外的淡出，不贴着屏幕边露半个）
const AV_R := 40.0                  # 头像半径
const AV_R_SEL := 58.0              # 选中的
const TABS := ["属性", "技能", "觉醒"]
## 亮底上的品阶色：凡阶本色近白、帝阶白金，压在白面上看不见 → 换成看得清的同色系
const ACC := [Color("8a95aa"), Color("10bd77"), Color("2f72ff"), Color("9d4bff"), Color("ffa81f"), Color("ff4fc4")]

static var _last_tab := 0           # 记住上次看的页签（关了再开还是那一页）

var shell
var arg := ""

var _id := ""
var _ids: Array = []                # 轮上排着的（按筛选）
var _filter := "owned"              # owned 已得 / all 全部
var _us := Vector2(1600, 900)
var _cr := Rect2(0, 96, 1600, 780)
var _cc := Vector2(800, 420)        # 大卡中心（页坐标）
var _gs := 1.0
var _t := 0.0
var _in := 1.0                      # 进场 0 → 1（轮从左边转进来）
var _lv_d := 1.0                    # 显示中的数（滚动用）
var _frac_d := 0.0
var _dmg_d := 0.0
var _busy := false
var _drag := false
var _dx0 := 0.0
var _tab := 0
var _tab_f := 0.0                   # 页签滑块位置（补间）
var _row_kick := [0.0, 0.0, 0.0, 0.0]     # 觉醒到手：那一行闪一下

# ---- 轮盘 ----
var _wheel: Control
var _wc := Vector2(-160, 450)       # 轮心（页坐标，在屏幕左外面）
var _wr := 360.0                    # 头像所在的半径
var _scroll := 0.0                  # 正中是第几个（转的时候是小数）
var _scroll_t := 0.0
var _press := {}
var _wheel_dirty := true
var _fbtn: Array[Button] = []

# ---- 中间 ----
var _stage: Control
var _swipe: Control
var _card: Control

# ---- 右栏 ----
var _panel: Control
var _pr := Rect2()
var _lay := {}
var _tbtn: Array[Button] = []
var _cnt_tag: PanelContainer
var _btn: Button
var _cost_lab: Label
var _cost_ic: TextureRect
var _btn_get: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab = _last_tab
	_tab_f = float(_tab)
	_id = arg if Defs.has(arg) else (str(shell.sel_id) if shell != null else "")
	if not Defs.has(_id):
		var o := UI.ordered("owned")
		_id = str(o[0]) if not o.is_empty() else Defs.STARTER_ID
	_filter = "owned" if Store.is_owned(_id) else "all"
	_ids = _list_ids()
	_build()
	_set_id(_id, false)
	_scroll = float(maxi(_ids.find(_id), 0))
	_scroll_t = _scroll


func _touch() -> bool:
	return shell != null and bool(shell.get("touch"))


func _th(h: float) -> float:
	return float(shell.th(h)) if shell != null else h


func _list_ids() -> Array:
	var o := UI.ordered(_filter)
	if o.is_empty() and _filter == "owned":
		_filter = "all"
		o = UI.ordered("all")
	return o


static func acc(t: int) -> Color:
	return ACC[clampi(t, 0, ACC.size() - 1)]


# ====================================================================
# 搭
# ====================================================================

func _build() -> void:
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.draw.connect(_draw_stage)
	add_child(_stage)
	_swipe = Control.new()
	_swipe.mouse_filter = Control.MOUSE_FILTER_STOP
	_swipe.gui_input.connect(_swipe_input)
	add_child(_swipe)
	_card = Card.new()
	_card.size = Vector2(Card.W0, Card.H0)
	_card.set("hd", true)
	_swipe.add_child(_card)
	_card.connect("tapped", func() -> void:
		_card.call("spin")
		if shell != null:
			shell.sfx("card_flip", -4.0))
	# ---- 左：轮盘 ----
	_wheel = Control.new()
	_wheel.mouse_filter = Control.MOUSE_FILTER_STOP
	_wheel.draw.connect(_draw_wheel)
	_wheel.gui_input.connect(_wheel_input)
	add_child(_wheel)
	for i in 2:
		var b := _chip(func() -> bool: return _filter == ("owned" if i == 0 else "all"),
				func() -> String: return "已得 %d" % Store.collect_count() if i == 0 else "全部 %d" % Defs.ROSTER.size(), 132.0)
		b.pressed.connect(func() -> void:
			var f := "owned" if i == 0 else "all"
			if _filter != f:
				if shell != null:
					shell.click(1.05)
				_set_filter(f))
		add_child(b)
		_fbtn.append(b)
	# ---- 右栏 ----
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_panel)
	_panel.gui_input.connect(_panel_input)
	add_child(_panel)
	for i in TABS.size():
		var b := _chip(func() -> bool: return _tab == i, func() -> String: return str(TABS[i]), 124.0, true)
		b.pressed.connect(func() -> void:
			if _tab != i:
				if shell != null:
					shell.click(1.1)
				_set_tab(i))
		_panel.add_child(b)
		_tbtn.append(b)
	_cnt_tag = _make_copies_tag()
	_panel.add_child(_cnt_tag)
	_btn = VKSoftButton.make("碎片合成一份", 440.0, _th(80.0), "pink", 30)
	_btn.set("align", 0)
	_btn.pressed.connect(synth)
	_panel.add_child(_btn)
	var cost := HBoxContainer.new()
	cost.add_theme_constant_override("separation", 4)
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn.add_child(cost)
	_cost_ic = TextureRect.new()
	_cost_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cost_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cost_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cost_ic.custom_minimum_size = Vector2(38, 46)
	_cost_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost.add_child(_cost_ic)
	_cost_lab = VK.label("", 27, VK.WHITE, true)
	_cost_lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cost.add_child(_cost_lab)
	# 份数吃光了：主按钮左边一颗「去启灵」（帝阶 = 去融合：启灵抽不到，从神阶融合来）
	_btn_get = VKSoftButton.make("去启灵", 150.0, _th(80.0), "blue", 27)
	_btn_get.visible = false
	_btn_get.pressed.connect(func() -> void:
		if shell != null:
			shell.click(1.1)
			if UI.no_draw(Defs.tier_of(_id)):
				shell.open_page("forge", "fuse:%d" % (Defs.tier_of(_id) - 1))
			else:
				shell.open_page("draw"))
	_panel.add_child(_btn_get)


## 筛选签 / 页签。筛选签：圆角胶囊，选中 = 粉色釉面白字 + 粉色软影；没选中 = 白面淡边 + 软影。
## 页签（seg）：按钮只写字，底下的凹槽和滑动的粉色胶囊由右栏 _draw_panel 画
func _chip(is_on: Callable, txt: Callable, w: float, seg := false) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(w, 58.0 if _touch() else 50.0)
	b.custom_minimum_size = b.size
	for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.draw.connect(func() -> void:
		var on: bool = is_on.call()
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var hot := mode == BaseButton.DRAW_HOVER
		var s: String = txt.call()
		var r := Rect2(Vector2.ZERO, b.size)
		if not seg:
			r = Rect2(Vector2(3, 2 + (2 if down else 0)), b.size - Vector2(6, 10))
			var rad := r.size.y * 0.5
			if on:
				VKSoft.shadow(b, r, rad, VKSoft.K, 10.0, Color(VK.PINK_D, 0.34), Vector2(0, 5))
				VKSoft.face(b, r, rad, VKSoft.K, VK.PINK.lightened(0.12), VK.PINK_D.lightened(0.08), 0.18)
			else:
				VKSoft.shadow(b, r, rad, VKSoft.K, 9.0, VKSoft.SHADOW, Vector2(0, 4))
				VKSoft.face(b, r, rad, VKSoft.K, VK.WHITE if not hot else Color("f3f6ff"), Color("eef1f7"), 0.0, VKSoft.EDGE)
		var c := r.get_center()
		var col := VK.WHITE if on else (VK.INK if not seg else (VK.INK if hot else VK.SOFT))
		VK.text(b, VK.title(), s, c.x, c.y + (1.0 if down else 0.0), VK.fit_fs(VK.title(), s, 25, r.size.x - 24.0, 18), col, 1))
	MetaKit.press_fx(b)
	return b


## 「灵丹 ×N」小签（同老的 UI.copies_tag 的 meta：ic / lab / empty / n / id，自检认这个）
func _make_copies_tag() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var ic := TextureRect.new()
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.custom_minimum_size = Vector2(28, 28)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := VK.label("", 21, VK.INK, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	p.set_meta("ic", ic)
	p.set_meta("lab", l)
	return p


## 份数小签照存档刷新（animate：同一枚份数变了 = 数字滚过去 + 弹一下）。0 份发灰；永久写「永久」
func _sync_cnt(animate: bool) -> void:
	var owned := Store.is_owned(_id)
	_cnt_tag.visible = owned
	var ic: TextureRect = _cnt_tag.get_meta("ic")
	var l: Label = _cnt_tag.get_meta("lab")
	var n := Store.cnt(_id)
	var perm := Store.perm(_id)
	var empty := n <= 0 and not perm
	var old := int(_cnt_tag.get_meta("n", -1)) if str(_cnt_tag.get_meta("id", "")) == _id else -1
	_cnt_tag.set_meta("id", _id)
	_cnt_tag.set_meta("n", n)
	_cnt_tag.set_meta("empty", empty)
	ic.texture = UI.icon(_id)
	ic.modulate = Color(1, 1, 1) if not empty else Color(0.55, 0.58, 0.66, 0.8)
	l.add_theme_color_override("font_color", VK.INK if not empty else VK.MUTE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = VKSoft.TILE if not empty else Color("e9ecf2")
	sb.set_corner_radius_all(16)
	sb.corner_detail = 8
	sb.anti_aliasing = true
	sb.border_color = VKSoft.EDGE
	sb.set_border_width_all(1)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	_cnt_tag.add_theme_stylebox_override("panel", sb)
	if perm:
		l.text = "永久"
	elif animate and old >= 0 and old != n:
		VKFx.roll(l, float(old), float(n), func(x: float) -> String: return "×%d" % int(roundf(x)), 0.4)
		VKFx.pop(_cnt_tag, 1.2)
	else:
		l.text = "×%d" % n
	if is_inside_tree():
		_place_tags.call_deferred()
		_place_btns()


# ====================================================================
# 排版
# ====================================================================

func layout(us: Vector2) -> void:
	_us = us
	_cr = shell.content_rect() if shell != null else Rect2(0, 96, us.x, us.y - 118)
	var m := UI.MARGIN
	# ---- 左：轮盘（轮心在屏幕左外面；正中那个头像落在 x ≈ 210）----
	_wr = clampf((_cr.size.y * 0.5 - 70.0) / sin(ARC), 300.0, 420.0)
	_wc = Vector2(212.0 - _wr, _cr.get_center().y - 14.0)
	_wheel.position = Vector2(0, _cr.position.y)
	_wheel.size = Vector2(500.0, _cr.size.y - 70.0)
	var fy := _cr.end.y - _fbtn[0].size.y - 4.0
	_fbtn[0].position = Vector2(m, fy)
	_fbtn[1].position = Vector2(m + _fbtn[0].size.x + 6.0, fy)
	# ---- 右栏 ----
	_layout_panel(clampf(us.x * 0.31, 480.0, 540.0))
	# ---- 中间：卡 ----
	var cl := 500.0
	var crt := _pr.position.x - 24.0
	var cw := crt - cl
	_gs = clampf(minf((cw - 40.0) / Card.W0, (_cr.size.y - 90.0) / Card.H0), 0.6, 1.2)
	_cc = Vector2((cl + crt) * 0.5, _cr.get_center().y - 6.0)
	_stage.position = Vector2.ZERO
	_stage.size = us
	var sw := Vector2(Card.W0 + 80.0, Card.H0 + 40.0) * _gs
	_swipe.position = _cc - sw * 0.5
	_swipe.size = sw
	_card.scale = Vector2(_gs, _gs)
	_card.position = _swipe.size * 0.5 - _card.size * _gs * 0.5
	_scroll_t = clampf(_scroll_t, 0.0, _max_scroll())
	_scroll = clampf(_scroll, 0.0, _max_scroll())
	_wheel_dirty = true
	_place_tags()
	_place_btns()
	_sync_lite()


## 右栏（整块一张白卡）竖着排：页签凹槽 → 名字卡 → 熟练条 → 页签内容 → 按钮；内容区最高 430，矮了往下压，整块竖着居中
func _layout_panel(pw: float) -> void:
	var tab_h := _tbtn[0].size.y
	var head := 128.0
	var lvl := 58.0
	var bh := _btn.size.y
	var fixed := 20.0 + tab_h + 18.0 + head + lvl + 14.0 + 16.0 + bh + 22.0
	var body := clampf(_cr.size.y - 8.0 - fixed, 250.0, 430.0)
	var h := fixed + body
	_pr = Rect2(Vector2(_us.x - UI.MARGIN - pw, _cr.position.y + maxf((_cr.size.y - h) * 0.5, 2.0)), Vector2(pw, h))
	_panel.position = _pr.position
	_panel.size = _pr.size
	var x := 24.0
	var w := pw - 48.0
	var y := 20.0
	_lay["card"] = Rect2(0, 0, pw, h)
	_lay["tabs"] = Rect2(x, y, w, tab_h)
	var tw := w / float(_tbtn.size())
	for i in _tbtn.size():
		_tbtn[i].custom_minimum_size = Vector2(tw, tab_h)
		_tbtn[i].size = Vector2(tw, tab_h)
		_tbtn[i].position = Vector2(x + float(i) * tw, y)
	y += tab_h + 18.0
	_lay["head"] = Rect2(x, y, w, head - 10.0)
	y += head
	_lay["lvl"] = Rect2(x, y, w, lvl)
	y += lvl + 14.0
	_lay["body"] = Rect2(x, y, w, body)
	y += body + 16.0
	_lay["btn"] = Rect2(x, y, w, bh)


## 名字卡里名字下面一排签：品阶（画的）→ 类型（画的）→ 灵丹 ×N（控件）→ 本命（画的）
func _place_tags() -> void:
	if not _lay.has("head"):
		return
	var hr: Rect2 = _lay["head"]
	_cnt_tag.size = _cnt_tag.get_combined_minimum_size()
	var x := hr.position.x + _tag_w(Defs.tier_name(Defs.tier_of(_id))) + 6.0 + _tag_w(Defs.type_name(Defs.type_of(_id))) + 6.0
	_cnt_tag.position = Vector2(x, hr.position.y + 90.0 - _cnt_tag.size.y * 0.5)


func _tag_w(s: String) -> float:
	return VK.text_w(VK.title(), s, 20) + 30.0


## 底下的按钮：份数吃光了左边让出「去启灵」，主按钮缩短、字缩成「合成」
func _place_btns() -> void:
	if not _lay.has("btn"):
		return
	var r: Rect2 = _lay["btn"]
	var out := _out_of_copies()
	_btn_get.visible = out
	var get_txt := "去融合" if UI.no_draw(Defs.tier_of(_id)) else "去启灵"
	if _btn_get.text != get_txt:
		_btn_get.text = get_txt
	# 先改最小尺寸再改尺寸（不然缩短时被老的最小宽度顶回去）
	var bw := r.size.x - _btn_get.size.x - 12.0 if out else r.size.x
	_btn.custom_minimum_size = Vector2(bw, r.size.y)
	_btn.size = Vector2(bw, r.size.y)
	_btn_get.position = r.position
	_btn.position = Vector2(r.position.x + (_btn_get.size.x + 12.0 if out else 0.0), r.position.y)
	var want := "合成" if out else "碎片合成一份"
	if _btn.text != want:
		_btn.text = want
	var cost := _cost_lab.get_parent() as Control
	cost.size = cost.get_combined_minimum_size()
	cost.position = Vector2(_btn.size.x - cost.size.x - 28.0, (_btn.size.y - cost.size.y) * 0.5 - 3.0)
	_panel.queue_redraw()


## 亮页（壳铺浅灰网格底）；不要蓝斜块（用户嫌花），名字水印自己画在卡后面
func lite_block() -> Rect2:
	return Rect2()


func lite_mark() -> String:
	return ""


func _sync_lite() -> void:
	if shell != null and shell.has_method("set_lite"):
		shell.call("set_lite", true, Rect2(), "")


func _out_of_copies() -> bool:
	return Store.is_owned(_id) and not Store.is_bound(_id) and not Store.can_use(_id)


# ====================================================================
# 页约定
# ====================================================================

func enter() -> void:
	_in = 0.0
	VKFx.tween(self).tween_property(self, "_in", 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	VKFx.slide_in(_panel, Vector2(100, 0), 0.06, 0.4)
	_card.modulate.a = 0.0
	_card.set("lift", 300.0)
	var t := VKFx.tween(_card)
	t.set_parallel(true)
	t.tween_property(_card, "modulate:a", 1.0, 0.2).set_delay(0.06)
	t.tween_property(_card, "lift", 0.0, 0.55).set_delay(0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lv_d = 1.0
	_frac_d = 0.0
	_dmg_d = 0.0
	_roll_to_store(0.8)


func toast_x() -> float:
	return (shell.to_ui(self, _cc) as Vector2).x if shell != null else _cc.x


func refresh() -> void:
	_card.call("sync_store")
	_ids = _list_ids()
	if not _ids.has(_id):
		_filter = "all"
		_ids = UI.ordered("all")
	_scroll_t = float(maxi(_ids.find(_id), 0))
	_roll_to_store(0.4)
	_update_btn()
	_sync_cnt(true)
	_wheel_dirty = true
	for b: Button in _fbtn:
		b.queue_redraw()


func goto(id: String) -> void:
	if not Defs.has(id):
		return
	if not _ids.has(id):
		_filter = "all"
		_ids = UI.ordered("all")
		for b: Button in _fbtn:
			b.queue_redraw()
	if id != _id:
		_set_id(id, true)


# ====================================================================
# 轮盘：筛选 / 转 / 换一枚
# ====================================================================

func _max_scroll() -> float:
	return maxf(float(_ids.size() - 1), 0.0)


func _set_filter(f: String) -> void:
	_filter = f
	_ids = _list_ids()
	if not _ids.has(_id) and not _ids.is_empty():
		_set_id(str(_ids[0]), true)
	_scroll_t = float(maxi(_ids.find(_id), 0))
	_scroll = _scroll_t
	_in = 0.0
	VKFx.tween(self).tween_property(self, "_in", 1.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_wheel_dirty = true
	for b: Button in _fbtn:
		b.queue_redraw()


func step(dir: int) -> void:
	if _ids.is_empty() or _busy:
		return
	var i := _ids.find(_id)
	var j := clampi(i + dir, 0, _ids.size() - 1)
	if j == i:
		_card.call("pop", 1.05)
		return
	if shell != null:
		shell.sfx("card_flip", -6.0, 1.0 + 0.05 * float(dir))
	_set_id(str(_ids[j]), true)


func _set_id(id: String, animate: bool) -> void:
	_id = id
	if shell != null:
		shell.sel_id = id
		if animate and shell.has_method("hide_toast"):
			shell.call("hide_toast")
	if animate:
		_card.call("flip_to", id, 0.36)
	else:
		_card.call("set_card", id)
	_sync_cnt(false)
	_cost_ic.texture = Defs.shard_icon(Defs.tier_of(id))      # §十八：本阶碎片
	_update_btn()
	_roll_to_store(0.45 if animate else 0.0)
	var i := _ids.find(id)
	if i >= 0 and not bool(_press.get("drag", false)):
		_scroll_t = float(i)
	_wheel_dirty = true
	if is_inside_tree():
		_place_tags.call_deferred()
		_place_btns()


func _set_tab(i: int) -> void:
	_tab = i
	_last_tab = i
	for b: Button in _tbtn:
		b.queue_redraw()
	_panel.queue_redraw()


func _roll_to_store(dur: float) -> void:
	var owned := Store.is_owned(_id)
	var lv := float(Store.lv(_id)) if owned else 0.0
	var fr := Store.lv_frac(_id) if owned else 0.0
	var dm := (Store.dmg_mult(_id) - 1.0) * 100.0 if owned else 0.0
	if dur <= 0.0:
		_lv_d = lv
		_frac_d = fr
		_dmg_d = dm
		return
	var t := VKFx.tween(self)
	t.set_parallel(true)
	t.tween_method(func(v: float) -> void: _lv_d = v, _lv_d, lv, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: _frac_d = v, _frac_d, fr, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: _dmg_d = v, _dmg_d, dm, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _update_btn() -> void:
	var t := clampi(Defs.tier_of(_id), 0, Defs.TIERS.size() - 1)
	var c := int(Defs.SYNTH_COST[t])
	var have := Store.shards(t)
	var ok := have >= c
	_cost_lab.text = "%s/%d" % [Defs.short_n(have), c]      # §二十五：上万才缩写
	_btn.set("kind", "pink" if ok else "white")
	_btn.queue_redraw()
	_cost_lab.add_theme_color_override("font_color", VK.WHITE if ok else VK.RED)
	_btn.disabled = false      # 不够也能点：点了说碎片哪里掉
	if is_inside_tree():
		_place_btns()


# ====================================================================
# 碎片合成一份
# ====================================================================

func synth() -> void:
	if _busy:
		return
	var r: Dictionary
	if Store.is_remote():
		# 扣料和产出必须一起入账，只有本人的确认回执才能触发演出。
		r = await shell.request_inherit({"op": "synth", "id": _id})
		if not is_inside_tree() or not r.get("ok", false):
			return
	else:
		r = Store.synth(_id)
	if not bool(r.get("ok", false)):
		if shell != null:
			var t0 := Defs.tier_of(_id)
			var short := Store.shards(t0) < int(Defs.SYNTH_COST[t0])
			shell.warn(str(r.get("err", "")) + ("\n" + UI.shard_src(t0) if short else ""))
		VKFx.pop(_btn, 1.05)
		return
	_busy = true
	var tier := int(r["tier"])
	var ac := acc(tier)
	var outcome := str(r["outcome"])
	var cp: Vector2 = shell.to_ui(self, _cc) if shell != null else _cc
	if shell != null:
		shell.refresh_top(true)
		var from: Vector2 = shell.counter_pos("s%d" % tier)
		for i in 6:
			var tx: Texture2D = _cost_ic.texture
			get_tree().create_timer(0.04 * float(i), true, false, true).timeout.connect(func() -> void:
				shell.call("fly_tex", tx, from, cp + Vector2(randf_range(-40, 40), randf_range(-60, 60))))
	_card.call("kick_glow", 1.0)
	var t := VKFx.tween(self)
	t.tween_interval(0.34)
	t.tween_callback(func() -> void:
		var ch := Card.H0 * _gs
		if outcome == "new":
			_card.call("reveal", 0.55)
			VKFx.rings(self, _cc, ac, ch * 0.3, ch * 0.9, 2, 0.16, 0.8, 6.0)
			if shell != null:
				shell.sfx("reveal_%d" % tier, -2.0)
				shell.shake(0.4)
				shell.ok("得到 %s" % Defs.name_of(_id))
		elif outcome == "awaken":
			var i := clampi(int(r["aw"]) - 1, 0, 3)
			_row_kick[i] = 1.0
			_set_tab(2)      # 觉醒到手：右栏翻到「觉醒」那一页，那一行闪一下
			_card.call("sync_store")
			_card.call("pop", 1.14)
			_card.call("kick_glow", 2.0)
			VKFx.rings(self, _cc, ac, ch * 0.3, ch * 0.85, 2, 0.16, 0.7, 6.0)
			if shell != null:
				shell.sfx("awaken", -2.0)
				shell.shake(0.35)
				var row := Defs.skill_row(_id, i)
				shell.ok("觉醒 %d/4  %s" % [int(r["aw"]), str(row["awake_name"]) if bool(row["open"]) and str(row["awake_name"]) != "" else ""])
		else:
			_card.call("sync_store")
			_card.call("pop", 1.1)
			if shell != null:
				shell.sfx("card_flip", -3.0, 0.9)
				shell.ok("灵丹 +1 份（共 %d 份）" % int(r.get("cnt", r.get("spare", 0))))
		_roll_to_store(0.6)
		_update_btn()
		_sync_cnt(true)
		_wheel_dirty = true
		for b: Button in _fbtn:
			b.queue_redraw()
		VKFx.pop(_btn, 1.06))
	t.tween_interval(0.5)
	t.tween_callback(func() -> void: _busy = false)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	var kick := false
	for i in 4:
		if float(_row_kick[i]) > 0.0:
			_row_kick[i] = maxf(float(_row_kick[i]) - dt * 1.2, 0.0)
			kick = true
	_tab_f = lerpf(_tab_f, float(_tab), 1.0 - exp(-16.0 * dt))
	if absf(_scroll - _scroll_t) > 0.0005 and not bool(_press.get("drag", false)):
		_scroll = lerpf(_scroll, _scroll_t, 1.0 - exp(-12.0 * dt))
		if absf(_scroll - _scroll_t) < 0.001:
			_scroll = _scroll_t
		_wheel_dirty = true
	if _in < 1.0:
		_wheel_dirty = true
	if _wheel_dirty:
		_wheel_dirty = false
		_wheel.queue_redraw()
	_stage.queue_redraw()
	_panel.queue_redraw()
	if kick:
		_panel.queue_redraw()


# ====================================================================
# 画：轮盘
# ====================================================================

## 第 i 个头像在轮上的角度（0 = 正右，往下为正）
func _ang(i: int) -> float:
	return (float(i) - _scroll) * STEP - (1.0 - _in) * 1.2


func _av_pos(i: int) -> Vector2:
	var a := _ang(i)
	return _wc - _wheel.position + Vector2(cos(a), sin(a)) * _wr


func _draw_wheel() -> void:
	var ci := _wheel
	var c := _wc - _wheel.position
	var e := 1.0 - pow(1.0 - _in, 3.0)
	var band := 128.0
	var a0 := -1.7
	var a1 := 1.7
	# 软影：几层越来越宽的淡弧叠出羽化
	for j in 4:
		ci.draw_arc(c + Vector2(4, 12), _wr, a0, a1, 96, Color(VKSoft.SHADOW, 0.06 * e), band + 8.0 + 14.0 * float(j), true)
	# 轮身：从内到外由深到浅的几圈（有厚度），外沿一道亮边 + 一层淡光、内沿一道暗边
	var n := 8
	for j in n:
		var u := (float(j) + 0.5) / float(n)
		ci.draw_arc(c, _wr - band * 0.5 + band * u, a0, a1, 96, Color(Color("151926").lerp(Color("323a52"), u), e), band / float(n) + 1.2, true)
	ci.draw_arc(c, _wr + band * 0.5 - 1.5, a0, a1, 96, Color(1, 1, 1, 0.3 * e), 2.0, true)
	ci.draw_arc(c, _wr + band * 0.5 - 8.0, a0, a1, 96, Color(1, 1, 1, 0.05 * e), 10.0, true)
	ci.draw_arc(c, _wr - band * 0.5 + 1.0, a0, a1, 96, Color(0, 0, 0, 0.35 * e), 2.0, true)
	# 头像走的那条槽（压暗一圈）
	ci.draw_arc(c, _wr, a0, a1, 96, Color(0, 0, 0, 0.18 * e), AV_R * 2.0 + 16.0, true)
	# 跟着转的刻度（只在外沿那一圈，很淡）
	var rot := -_scroll * STEP
	for k in 72:
		var aa := wrapf(rot + TAU * float(k) / 72.0, -PI, PI)
		if absf(aa) > 1.6:
			continue
		var big := k % 3 == 0
		var dir := Vector2(cos(aa), sin(aa))
		ci.draw_line(c + dir * (_wr + band * 0.5 - 12.0), c + dir * (_wr + band * 0.5 - (22.0 if big else 17.0)), Color(1, 1, 1, (0.2 if big else 0.1) * e), 2.0, true)
	# 正中的指针：轮外沿一颗带光晕的黄绿小圆点
	var tip := c + Vector2(_wr + band * 0.5 + 14.0, 0.0)
	VKSoft.soft(ci, tip, Vector2(20, 20), Color(VK.LIME, 0.6 * e))
	ci.draw_circle(tip, 6.0, Color(VK.LIME, e), true, -1.0, true)
	# 头像：远的先画，选中的最后画
	var cnt := _ids.size()
	var lo := maxi(int(floor(_scroll - VIS_A / STEP)) - 1, 0)
	var hi := mini(int(ceil(_scroll + VIS_A / STEP)) + 1, cnt - 1)
	var order: Array = []
	for i in range(lo, hi + 1):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(_ang(a)) > absf(_ang(b)))
	for i: int in order:
		_draw_avatar(ci, i)
	# 筛选签右边：第几 / 共几
	var cur := _ids.find(_id)
	var fb := _fbtn[1]
	VK.text(ci, VK.title(), "%d / %d" % [cur + 1, cnt] if cur >= 0 else "— / %d" % cnt, fb.position.x + fb.size.x + 12.0 - _wheel.position.x,
			fb.position.y + fb.size.y * 0.5 - 4.0 - _wheel.position.y, 22, Color(VK.SOFT, e))


func _draw_avatar(ci: CanvasItem, i: int) -> void:
	var a := _ang(i)
	if absf(a) > VIS_A + 0.15:
		return
	var id := str(_ids[i])
	var p := _av_pos(i)
	var fade := clampf((VIS_A + 0.15 - absf(a)) / 0.15, 0.0, 1.0)
	var near := clampf(1.0 - absf(a) / (STEP * 0.9), 0.0, 1.0)      # 越靠正中越大
	var r := lerpf(AV_R, AV_R_SEL, near)
	var owned := Store.is_owned(id)
	var t := Defs.tier_of(id)
	var ac := acc(t)
	var sel := id == _id
	if sel:
		VKSoft.soft(ci, p, Vector2(r, r) * 1.75, Color(VK.PINK, 0.5 * near))
	var tint := ac.lerp(Color.WHITE, 0.7) if owned else Color("b4bccb")
	VKSoft.orb(ci, p, r, tint, VK.WHITE if owned else Color("d6dbe5"), fade, 7.0)
	var tex: Texture2D = UI.icon(id)
	if tex != null:
		var s := r * 1.62
		var mod := Color(1, 1, 1, fade) if owned else Color(0.2, 0.23, 0.32, 0.8 * fade)
		ci.draw_texture_rect(tex, Rect2(p - Vector2(s, s) * 0.5 + Vector2(0, -r * 0.04), Vector2(s, s)), false, mod)
	ci.draw_arc(p, r - 2.0, 0.0, TAU, 48, Color(ac if owned else VK.MUTE, fade), 3.0 if not sel else 4.0, true)
	if sel:
		# 选中：外面一圈粉 + 往右探出去的名字签（参考图的红签）
		ci.draw_arc(p, r + 5.0, 0.0, TAU, 56, Color(VK.PINK, near), 3.5, true)
		var nm := Defs.name_of(id)
		var f := VK.title()
		var fs := VK.fit_fs(f, nm, 30, 190.0, 20)
		var tw := VK.text_w(f, nm, fs) + 44.0
		var tr := Rect2(Vector2(p.x + r + 12.0, p.y - 25.0), Vector2(tw, 46.0))
		var k := clampf(near * 1.4 - 0.2, 0.0, 1.0)
		var trk := Rect2(tr.position, Vector2(lerpf(46.0, tw, k), tr.size.y))
		VKSoft.shadow(ci, trk, 23.0, VKSoft.K, 10.0, Color(0, 0, 0, 0.36 * k), Vector2(0, 5))
		VKSoft.face(ci, trk, 23.0, VKSoft.K, Color(VK.PINK.lightened(0.12), k), Color(VK.PINK_D.lightened(0.06), k), 0.18 * k)
		if k > 0.6:
			var ta := (k - 0.6) / 0.4
			VK.text(ci, f, nm, tr.position.x + 24.0, tr.get_center().y, fs, Color(1, 1, 1, ta))
			var sub := "%s · Lv%d" % [Defs.tier_name(t), Store.lv(id)] if owned else "%s · 未得" % Defs.tier_name(t)
			var sr := Rect2(Vector2(tr.position.x + 8.0, tr.end.y + 6.0), Vector2(VK.text_w(VK.body(), sub, 20) + 30.0, 30.0))
			VKSoft.face(ci, sr, 15.0, VKSoft.K, Color(VK.INK2, ta), Color(VK.INK, ta), 0.0)
			VK.text(ci, VK.body(), sub, sr.get_center().x, sr.get_center().y, 20, Color(1, 1, 1, ta), 1)
	elif owned and Store.is_bound(id):
		ci.draw_circle(p + Vector2(r * 0.72, -r * 0.72), 10.0, Color(1, 1, 1, fade), true, -1.0, true)
		ci.draw_circle(p + Vector2(r * 0.72, -r * 0.72), 7.0, Color(VK.PINK, fade), true, -1.0, true)


# ====================================================================
# 画：中间（柔光 + 淡水印 + 接触影）
# ====================================================================

func _draw_stage() -> void:
	var ch := Card.H0 * _gs
	var cw := Card.W0 * _gs
	var f := VK.title()
	var nm := Defs.name_of(_id)
	# 卡后一团柔光（白 + 一点品阶色），把卡从网格底上托出来
	VKSoft.soft(_stage, _cc - Vector2(0, ch * 0.04), Vector2(cw * 1.3, ch * 0.8), Color(1, 1, 1, 0.8))
	VKSoft.soft(_stage, _cc - Vector2(0, ch * 0.02), Vector2(cw * 0.95, ch * 0.62), Color(acc(Defs.tier_of(_id)), 0.1))
	var fs := int(clampf(ch * 0.42, 120.0, 230.0))
	fs = VK.fit_fs(f, nm, fs, (_pr.position.x - 500.0) * 1.1, 90)
	VK.text(_stage, f, nm, _cc.x, _cc.y - ch * 0.12, fs, Color(VK.INK, 0.045), 1)
	# 接触影：径向羽化，跟着卡的待机浮动 / 翻面 / 抬起（抬得越高越淡越散）
	var up := 0.0
	var yaw := 1.0
	if _card != null:
		var ct := float(_card.get("_t"))
		var ph := float(_card.get("_ph"))
		var fl := (sin(ct * 1.45 + ph) * 4.5 - 2.0) if bool(_card.get("idle")) else 0.0
		up = -(fl + float(_card.get("lift")) + float(_card.get("_lift_kick"))) * _gs
		var tl: Vector2 = _card.get("_tilt")
		yaw = absf(cos(tl.x + float(_card.get("_flip")) * PI))
	var gy := _cc.y + ch * 0.5 + 14.0 * _gs
	var spread := 1.0 + clampf(up, -20.0, 300.0) * 0.004
	var fade := clampf(1.0 - up * 0.012, 0.2, 1.0)
	var w := cw * 0.58 * maxf(yaw, 0.3) * spread
	VKSoft.soft(_stage, Vector2(_cc.x, gy + 8.0 * _gs), Vector2(w * 1.45, 36.0 * _gs * spread), Color(VKSoft.SHADOW, 0.32 * fade))
	VKSoft.soft(_stage, Vector2(_cc.x, gy), Vector2(w, 15.0 * _gs * spread), Color(Color("0d1222"), 0.42 * fade))


# ====================================================================
# 画：右栏
# ====================================================================

func _draw_panel() -> void:
	var ci := _panel
	var t := Defs.tier_of(_id)
	var ac := acc(t)
	var owned := Store.is_owned(_id)
	var f := VK.title()
	var bf := VK.body()
	# 白卡：圆角 + 羽化软影 + 淡边
	VKSoft.panel(ci, _lay["card"], 26.0, {"ss": 28.0, "so": Vector2(0, 14)})
	# ---- 页签：凹槽 + 滑动的粉色胶囊（字是三颗按钮自己写的）----
	var tr: Rect2 = _lay["tabs"]
	VKSoft.well(ci, tr, tr.size.y * 0.5, 0.0, Color("e6eaf2"))
	var tw := tr.size.x / float(TABS.size())
	var sr := Rect2(Vector2(tr.position.x + _tab_f * tw + 4.0, tr.position.y + 4.0), Vector2(tw - 8.0, tr.size.y - 8.0))
	VKSoft.shadow(ci, sr, sr.size.y * 0.5, 0.0, 10.0, Color(VK.PINK_D, 0.34), Vector2(0, 4))
	VKSoft.face(ci, sr, sr.size.y * 0.5, 0.0, VK.PINK.lightened(0.12), VK.PINK_D.lightened(0.08), 0.2)
	# ---- 名字卡：名字 + 签 + 右边图标 ----
	var hr: Rect2 = _lay["head"]
	var ib := Rect2(Vector2(hr.end.x - 104.0, hr.position.y), Vector2(104.0, 104.0))
	var c0 := ac if owned else VK.MUTE
	VKSoft.shadow(ci, ib, 22.0, 0.0, 14.0, Color(c0.darkened(0.55), 0.3), Vector2(0, 7))
	VKSoft.face(ci, ib, 22.0, 0.0, c0.lightened(0.5), c0.lightened(0.08), 0.22)
	var tex: Texture2D = UI.icon(_id)
	if tex != null:
		ci.draw_texture_rect(tex, ib.grow(-6.0), false, Color(1, 1, 1) if owned else Color(0.2, 0.23, 0.32, 0.9))
	VK.text(ci, f, "LEGACY // %s" % Defs.tier_name(t), hr.position.x, hr.position.y + 6.0, 15, VK.MUTE)
	var nm := Defs.name_of(_id)
	VK.text(ci, f, nm, hr.position.x, hr.position.y + 46.0, VK.fit_fs(f, nm, 46, hr.size.x - 130.0, 28), VK.INK)
	var ty := hr.position.y + 90.0
	var x := hr.position.x
	x += _tag(ci, Vector2(x, ty), Defs.tier_name(t), c0, VK.WHITE) + 6.0
	x += _tag(ci, Vector2(x, ty), Defs.type_name(Defs.type_of(_id)), VK.PAPER, VK.INK, true) + 6.0
	if _cnt_tag.visible:
		x = _cnt_tag.position.x + _cnt_tag.size.x + 6.0
	if Store.is_bound(_id):
		_tag(ci, Vector2(x, ty), "本命", VK.PINK, VK.WHITE)
	elif not owned:
		_tag(ci, Vector2(x, ty), "未得", VK.INK2, VK.WHITE)
	# ---- 熟练条：胶囊经验条（条里写经验）+ 右边「熟练 13」----
	var lr: Rect2 = _lay["lvl"]
	var bar := Rect2(lr.position + Vector2(0, 10.0), Vector2(lr.size.x - 128.0, 34.0))
	_draw_bar(ci, bar, _frac_d if owned else 0.0)
	var xs := "未得"
	if owned:
		var lv := Store.lv(_id)
		xs = "圆满" if lv >= Defs.MAX_LV else "%d / %d" % [int(roundf(_frac_d * float(Defs.xp_need(lv)))), Defs.xp_need(lv)]
	VK.text(ci, f, xs, bar.position.x + 20.0, bar.get_center().y, 22, VK.WHITE)
	VK.text(ci, bf, "熟练", lr.end.x - 116.0, bar.get_center().y + 4.0, 21, VK.SOFT)
	VK.text(ci, f, str(int(roundf(_lv_d))) if owned else "—", lr.end.x, bar.get_center().y - 2.0, 46, VK.INK, 2)
	# ---- 页签内容 ----
	var br: Rect2 = _lay["body"]
	match _tab:
		0:
			_draw_stats(ci, br, owned, ac)
		1:
			_draw_skills(ci, br, owned, ac)
		_:
			_draw_awaken(ci, br, owned, ac)


func _tag(ci: CanvasItem, pos: Vector2, s: String, bg: Color, fg: Color, line := false) -> float:
	var w := _tag_w(s)
	var r := Rect2(Vector2(pos.x, pos.y - 16.0), Vector2(w, 32.0))
	if line:
		VKSoft.face(ci, r, 16.0, 0.0, VKSoft.TILE, VKSoft.TILE2, 0.0, VKSoft.EDGE)
	else:
		VKSoft.face(ci, r, 16.0, 0.0, bg.lightened(0.1), bg.darkened(0.06), 0.18)
	VK.text(ci, VK.title(), s, r.get_center().x, r.get_center().y, 20, fg, 1)
	return w


## 经验条：凹进去的胶囊槽 + 粉色釉面胶囊（前沿一点柔光）
func _draw_bar(ci: CanvasItem, r: Rect2, v: float) -> void:
	VKSoft.well(ci, r, r.size.y * 0.5, 0.0, Color("2e3448"))
	if v > 0.002:
		var ih := r.size.y - 6.0
		var fr := Rect2(r.position + Vector2(3, 3), Vector2(maxf((r.size.x - 6.0) * v, ih), ih))
		VKSoft.face(ci, fr, ih * 0.5, 0.0, VK.PINK.lightened(0.15), VK.PINK_D, 0.24)
		VKSoft.soft(ci, Vector2(fr.end.x - ih * 0.5, fr.get_center().y), Vector2(ih, ih) * 0.75, Color(1, 1, 1, 0.3))


## 属性页：两列圆角浅格（左边名、右边数；关键的数用蓝色）
func _draw_stats(ci: CanvasItem, br: Rect2, owned: bool, _ac: Color) -> void:
	var lv := Store.lv(_id) if owned else 0
	var dash := "—"
	var dmg := "+%d%%" % int(roundf(_dmg_d)) if owned else dash
	var nxt := dash
	if owned:
		nxt = "已满" if lv >= Defs.MAX_LV else "+%d%%" % int(roundf((Defs.dmg_at(lv + 1) - 1.0) * 100.0))
	var pv := "+%d%%" % int(roundf(minf(_dmg_d, Defs.PVP_DMG_CAP * 100.0))) if owned else dash
	var dur := dash
	var cd := dash
	if owned:
		dur = "+%d 秒" % int(Defs.DUR_BONUS) if lv >= Defs.DUR_LV else "Lv%d 开" % Defs.DUR_LV
		cd = "-%d%%" % int(roundf((1.0 - Defs.CD_MULT) * 100.0)) if lv >= Defs.CD_LV else "Lv%d 开" % Defs.CD_LV
	var cnt := ("永久" if Store.perm(_id) else "×%d" % Store.cnt(_id)) if owned else dash
	var rows := [
		["熟练等级", "%d / %d" % [int(roundf(_lv_d)), Defs.MAX_LV] if owned else "未得", true], ["品阶", Defs.tier_name(Defs.tier_of(_id)), false],
		["伤害加成", dmg, true], ["下一级", nxt, false],
		["斗法加成", pv, true], ["斗法上限", "+%d%%" % int(roundf(Defs.PVP_DMG_CAP * 100.0)), false],
		["传承时长", dur, false], ["传承冷却", cd, false],
		["觉醒", "%d / 4" % Store.aw(_id) if owned else dash, true], ["灵丹", cnt, false],
		["类型", Defs.type_name(Defs.type_of(_id)), false], ["圆满", ("已圆满" if lv >= Defs.PERFECT_LV else "Lv%d" % Defs.PERFECT_LV) if owned else dash, false],
	]
	var nr := 6
	var rh := br.size.y / float(nr)
	var cw := (br.size.x - 10.0) * 0.5
	var f := VK.title()
	var bf := VK.body()
	for j in rows.size():
		var row: Array = rows[j]
		var col := j % 2
		var ri := j / 2
		var r := Rect2(br.position + Vector2(float(col) * (cw + 10.0), float(ri) * rh), Vector2(cw, rh - 6.0))
		VKSoft.fill_v(ci, VKSoft.rr(r, 12.0), VKSoft.TILE, VKSoft.TILE)
		VK.text(ci, bf, str(row[0]), r.position.x + 16.0, r.get_center().y, 21, VK.SOFT)
		VK.text(ci, f, str(row[1]), r.end.x - 16.0, r.get_center().y, VK.fit_fs(f, str(row[1]), 26, cw * 0.5, 18), VK.BLUE if bool(row[2]) and owned else VK.INK, 2)
	if not owned:
		var hs := "尚未得到 · %s可得" % UI.get_hint(Defs.tier_of(_id))
		var hr := Rect2(Vector2(br.position.x, br.end.y - rh), Vector2(br.size.x, rh - 6.0))
		VKSoft.face(ci, hr, 12.0, 0.0, VK.INK2, VK.INK, 0.08)
		VK.text(ci, bf, hs, hr.get_center().x, hr.get_center().y, VK.fit_fs(bf, hs, 21, hr.size.x - 24.0, 16), VK.WHITE, 1)


## 一行字太长：截掉、补「…」
static func _clip(f: Font, s: String, fs: int, w: float) -> String:
	if VK.text_w(f, s, fs) <= w:
		return s
	var o := s
	while o.length() > 1 and VK.text_w(f, o + "…", fs) > w:
		o = o.left(o.length() - 1)
	return o + "…"


## 技能页：四行圆角浅格（键字小圆珠 + 名字 + 右边解锁状态 + 一句说明）；点一行出全文
func _draw_skills(ci: CanvasItem, br: Rect2, owned: bool, ac: Color) -> void:
	var d_open := Defs.playable(_id)
	var rh := br.size.y / 4.0
	var f := VK.title()
	var bf := VK.body()
	for i in 4:
		var r := Rect2(br.position + Vector2(0, float(i) * rh), Vector2(br.size.x, rh - 8.0))
		var ulv := Store.unlock_lv(_id, i)
		var unlocked := owned and d_open and Store.lv(_id) >= ulv
		var awk := owned and d_open and Store.skill_awakened(_id, i)
		VKSoft.fill_v(ci, VKSoft.rr(r, 14.0), VKSoft.TILE, VKSoft.TILE)
		var gr := minf(rh * 0.3, 26.0)
		var gc := Vector2(r.position.x + 14.0 + gr, r.get_center().y)
		VKSoft.orb(ci, gc, gr, ac if unlocked else Color("cfd5e1"), VK.WHITE, 1.0, 4.0)
		if unlocked:
			var g := Store.skill_glyph(_id, i)
			VK.text(ci, f, g if g != "" else "？", gc.x, gc.y, int(gr * 1.05), VK.WHITE, 1, 3, Color(ac.darkened(0.55), 0.7))
		else:
			VKIcons.draw(ci, "lock", Rect2(gc - Vector2(gr, gr) * 0.55, Vector2(gr, gr) * 1.1), Color(VK.SOFT, 0.7), VK.MUTE)
		var row := Defs.skill_row(_id, i)
		var nm := str(row["name"]) if d_open else "待参悟"
		var tx := gc.x + gr + 14.0
		var right := ""
		var rc := VK.MUTE
		if awk:
			right = "已觉醒"
			rc = VK.PINK
		elif unlocked:
			right = "Lv%d 已解锁" % ulv
			rc = VK.TEAL.darkened(0.2)
		else:
			right = "Lv%d 解锁" % ulv
		var rw := VK.text(ci, f, right, r.end.x - 16.0, r.position.y + r.size.y * 0.32, 20, rc, 2)
		VK.text(ci, f, nm, tx, r.position.y + r.size.y * 0.32, VK.fit_fs(f, nm, 25, r.end.x - tx - rw - 30.0, 18), VK.INK if unlocked else VK.SOFT)
		var desc := str(row["desc"]) if d_open else "这枚传承的招式还在参悟中"
		VK.text(ci, bf, _clip(bf, desc, 21, r.end.x - tx - 16.0), tx, r.position.y + r.size.y * 0.7, 21, VK.SOFT)


## 觉醒页：一句怎么觉醒 + 四行圆角格（亮 / 灭的编号小圆珠 + 觉醒名 + 一句说明）；刚觉醒的那行闪一下
func _draw_awaken(ci: CanvasItem, br: Rect2, owned: bool, ac: Color) -> void:
	var d_open := Defs.playable(_id)
	var f := VK.title()
	var bf := VK.body()
	var awn := Store.aw(_id) if owned else 0
	var hint := "抽到重复 / 碎片合成 → 觉醒 +1（依次点亮）"
	VK.text(ci, bf, hint, br.position.x + 4.0, br.position.y + 16.0, VK.fit_fs(bf, hint, 21, br.size.x, 16), VK.SOFT)
	var top := br.position.y + 38.0
	var rh := (br.end.y - top) / 4.0
	for i in 4:
		var r := Rect2(Vector2(br.position.x, top + float(i) * rh), Vector2(br.size.x, rh - 8.0))
		var lit := i < awn
		var kk := float(_row_kick[i])
		if lit:
			VKSoft.fill_v(ci, VKSoft.rr(r, 14.0), ac.lerp(Color.WHITE, 0.84), ac.lerp(Color.WHITE, 0.76))
		else:
			VKSoft.fill_v(ci, VKSoft.rr(r, 14.0), VKSoft.TILE, VKSoft.TILE)
		if kk > 0.0:
			VKSoft.fill_v(ci, VKSoft.rr(r.grow(2.0 * kk), 16.0), Color(VK.LIME, kk * 0.8), Color(VK.LIME, kk * 0.55))
		var c := Vector2(r.position.x + 32.0, r.get_center().y)
		var s := minf(rh * 0.28, 20.0)
		VKSoft.orb(ci, c, s, ac if lit else Color("cfd5e1"), VK.WHITE, 1.0, 4.0)
		VK.text(ci, f, str(i + 1), c.x, c.y, 18, VK.WHITE if lit else VK.SOFT, 1)
		var row := Defs.skill_row(_id, i)
		var an := str(row["awake_name"])
		var nm := (an if an != "" else str(row["name"]) + " · 觉醒") if d_open else "待参悟"
		var tx := c.x + s + 16.0
		var right := "已觉醒" if lit else ("下一个" if i == awn and owned else "")
		var rw := 0.0
		if right != "":
			rw = VK.text(ci, f, right, r.end.x - 16.0, r.position.y + r.size.y * 0.32, 20, VK.PINK if lit else VK.BLUE, 2)
		VK.text(ci, f, nm, tx, r.position.y + r.size.y * 0.32, VK.fit_fs(f, nm, 25, r.end.x - tx - rw - 30.0, 18), VK.INK if lit else VK.SOFT)
		var desc := str(row["awake"]) if d_open and str(row["awake"]) != "" else ("觉醒后「%s」变强" % str(row["name"]) if d_open else "")
		VK.text(ci, bf, _clip(bf, desc, 21, r.end.x - tx - 16.0), tx, r.position.y + r.size.y * 0.7, 21, VK.SOFT)


# ====================================================================
# 输入
# ====================================================================

## 轮盘：上下拖 = 转（跟手），松手吸到最近一格并换成那一枚；没拖动就松手 = 点中的头像转到正中；滚轮一格一格
func _wheel_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				step(-1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
			_wheel.accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_press = {"pos": mb.position, "s0": _scroll, "drag": false}
		elif not _press.is_empty():
			var was_drag := bool(_press.get("drag", false))
			_press = {}
			if was_drag:
				var j := clampi(int(roundf(_scroll)), 0, maxi(_ids.size() - 1, 0))
				_scroll_t = float(j)
				if j < _ids.size() and str(_ids[j]) != _id:
					if shell != null:
						shell.sfx("card_flip", -6.0, 1.05)
					_set_id(str(_ids[j]), true)
			else:
				_tap_wheel(mb.position)
		_wheel.accept_event()
	elif e is InputEventMouseMotion and not _press.is_empty():
		var dy := (e as InputEventMouseMotion).position.y - (_press["pos"] as Vector2).y
		if absf(dy) > 12.0:
			_press["drag"] = true
		if bool(_press["drag"]):
			var s := float(_press["s0"]) - dy / (_wr * STEP)
			var ms := _max_scroll()
			if s < 0.0:
				s *= 0.35
			elif s > ms:
				s = ms + (s - ms) * 0.35
			_scroll = s
			_wheel_dirty = true
		_wheel.accept_event()


func _tap_wheel(p: Vector2) -> void:
	var best := -1
	var bd := 1e9
	for i in _ids.size():
		if absf(_ang(i)) > VIS_A + 0.1:
			continue
		var d := p.distance_to(_av_pos(i))
		if d < AV_R_SEL + 10.0 and d < bd:
			bd = d
			best = i
	if best < 0:
		return
	var id := str(_ids[best])
	if id == _id:
		_card.call("pop", 1.06)
		return
	if shell != null:
		shell.sfx("card_flip", -6.0, 1.05)
	_set_id(id, true)


## 右栏：技能 / 觉醒页点一行 = 出全文
func _panel_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton) or not (e as InputEventMouseButton).pressed or (e as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	if _tab == 0 or not _lay.has("body") or shell == null:
		return
	var br: Rect2 = _lay["body"]
	var p := (e as InputEventMouseButton).position
	if not br.has_point(p):
		return
	var top := br.position.y + (38.0 if _tab == 2 else 0.0)
	var i := int((p.y - top) / ((br.end.y - top) / 4.0))
	if i < 0 or i > 3:
		return
	shell.click(1.1)
	var row := Defs.skill_row(_id, i)
	if not bool(row["open"]):
		shell.toast("这枚传承的招式还在参悟中")
		return
	var s := ""
	if _tab == 1:
		s = "%s　%s" % [str(row["name"]), str(row["desc"])]
		if not (Store.is_owned(_id) and Store.lv(_id) >= Store.unlock_lv(_id, i)):
			s = "熟练 Lv%d 解锁\n" % Store.unlock_lv(_id, i) + s
	else:
		s = "觉醒 %d · %s　%s" % [i + 1, str(row["awake_name"]) if str(row["awake_name"]) != "" else str(row["name"]), str(row["awake"])]
	shell.toast(s)
	_panel.accept_event()


## 大卡上左右划换一枚（卡不吃事件，按在卡上拖也算划）
func _swipe_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		if mb.pressed:
			_drag = true
			_dx0 = mb.position.x
		elif _drag:
			_drag = false
			_card.set("ext_tilt", Vector2.ZERO)
			var dx := mb.position.x - _dx0
			if absf(dx) > 70.0:
				step(-1 if dx > 0.0 else 1)
		_swipe.accept_event()
	elif e is InputEventMouseMotion and _drag:
		var dx := (e as InputEventMouseMotion).position.x - _dx0
		_card.set("ext_tilt", Vector2(clampf(-dx * 0.0016, -0.4, 0.4), 0.0))
		if absf(dx) > 70.0:
			_card.set("ext_tilt", Vector2.ZERO)


func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree() or (shell != null and bool(shell.modal_open())):
		return
	if e.is_action_pressed("ui_left") or e.is_action_pressed("ui_up"):
		step(-1)
	elif e.is_action_pressed("ui_right") or e.is_action_pressed("ui_down"):
		step(1)
	else:
		return
	get_viewport().set_input_as_handled()
