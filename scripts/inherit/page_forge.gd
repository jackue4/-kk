extends Control
## 上古传承 · 炼化页（2026-11-26；壳 = inherit_ui.gd，设计 _tasks/inherit/DESIGN.md §三 / §七.4）。
## 用户原话：「碎片合成（大世界打怪掉碎片，一定数量合成一个类型的传承，不同品质数量不同）；5 个低阶合成 1 个高阶」。
##
## 2026-11-27 消耗品（DESIGN §十三；「留一份」那几条 §十四 起作废，见下）：没有「余份」了——融合 / 分解从份数（InheritStore.cnt）里取；装配中的那枚默认留一份（Store.spendable），
##   格子上写「留一份备用」，要用掉最后一份点它 → 二次确认（融合：放进槽，融合时 fuse(…, true)；分解：decompose(…, true)）；
##   「全部分解」不含留着的那份（确认框里写明）。品阶片 = 这一阶的份数「×N」（融合：能放进槽的；分解：手里的）。
## 版式：左上三个模式页签（合成 / 融合 / 分解）；左边一列五枚品阶片（碎片数 / 份数）+ 一格格的传承；右边是台子：
##   合成：选品阶 → 选传承 → 右边大卡 +「得到 / 觉醒 n → n+1 / 灵丹 +1 份」+ 碎片「有的 / 要的」+「合成」。
##         演出：碎片从顶栏一颗颗飞进卡里 → 卡翻成卡背、缩进一团光（火星旋进来）→ 光团绽开、迸出一张新卡 → 小丑牌式揭晓（reveal_fx.gd）→ 印章 / 觉醒珠。
##   融合：五个槽围成一圈、中间一团光核；点格子 = 放一份进槽（点槽 = 拿回来）；「一键放入」（不动留着的那份）；满五份同阶 →「融合」。
##         演出：五张卡绕着光核越转越快、越转越近，一张张烧起来（卡片消融，火星旋进光核）→ 光核鼓起来 → 一团柔光绽开，迸出一张高一阶的卡 → 小丑牌式揭晓。神阶不能再融合。
##   分解：选一枚 → 「分解 ×1」/「全部分解」→ 卡片消融（scripts/inherit/dissolve_fx.gd：从一个点烧起来、火星旋回卡心凝成碎片），碎片一颗颗飞回顶栏的数量牌、数字一格格跳上去；
##         「全部分解」几份就从台子上那张发出几张（最多 5 张）排成一把扇子，一张张错开烧（一波）。
## 2026-11-27 用户：「分解的效果好丑，你不要用这个闪电裂开的效果，你写一个卡片消融的 shader」「合成的时候也有闪电的效果，记得都替换了」——
##   这一页不再有裂纹（reveal_fx.crack 已删）：分解 / 融合用卡片消融，融合 / 合成的「炸」是一团柔光绽开 + 火星。
## fix 轮：揭晓挪到画面正中、揭晓完「点击继续」才收（4 秒没点也收）；碎片合成结果是自己挑的，不再憋劲（短短一段炼成动画）；
##   演出里点一下 = 快进、两下 = 直接看结果（Esc / 返回键同「直接看结果」）；没开放的传承结果上盖「未启」。
## 2026-11-27 §十四（照 Blox Fruits + 高阶稀缺）：碎片统一一种「传承碎片」——合成价按目标品阶（Defs.SYNTH_COST，品阶片上写这一阶的价），
##   分解得统一碎片（≈ 合成价一成），碎片飞回顶栏那一个数量牌；融合的份数随品阶变多（Defs.fuse_n：凡 5 / 灵 6 / 玄 8 / 天 20），
##   槽数跟着变（圈变大、卡变小，_slot_n / _ring_r / _fscale）；本命那枚不再「留一份备用」（能力已绑定），格子底下写「本命」，用它不用确认。
## 页约定：var shell / var arg（"synth" / "fuse" / "decomp" 或某个传承 id）/ layout(us) / enter() / refresh() / goto(id)。
## 自检：_tasks/inherit/ui_test.gd 的 --inherit-ui-test=synth / synthaw / fuse / decomp。故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Fx := preload("res://scripts/inherit/reveal_fx.gd")
const Dissolve := preload("res://scripts/inherit/dissolve_fx.gd")

const MODES := [["synth", "合成"], ["fuse", "融合"], ["decomp", "分解"]]
const TILE := Vector2(136, 176)
const CHIP := Vector2(152, 74)
const GLOW_PATH := "res://assets/inherit/glow.png"

var shell
var arg := ""

var _mode := "synth"
var _tier := 4
var _sel := ""
var _fslots: Array = []            # 融合槽里放的 id（≤ _slot_n()，同一个 id 可以出现几次）
var _busy := false
var _us := Vector2(1600, 900)
var _cr := Rect2(0, 96, 1600, 700)
var _t := 0.0
var _sc := Vector2(1200, 420)      # 台子中心（页坐标）
var _ps := 0.85                    # 台子上那张卡的缩放
var _fr := 170.0                   # 融合圈半径
var _core_k := 0.0                 # 融合光核的亮度（演出时冲高）
var _core_r := 0.0
var _by := 700.0                   # 台子底下那排按钮的 y
var _lite := false
var _stage_k := ""                 # 演出里：show（演）/ wait（揭晓完等点一下）
var _taps := 0
var _tapped := false
var _busy_t := 0.0

var _root: Control
var _mode_btns: Array[Button] = []
var _chips: Array[Button] = []
var _scroll: ScrollContainer
var _grid: GridContainer
var _empty: Label
var _stage: Control                # 台子上的东西（换模式时整块淡出淡入）
var _ring: Control                 # 融合圈 / 合成台的底（画）
var _card: Control                 # 合成 / 分解：右边那张大卡
var _info: Label
var _cost_ic: TextureRect
var _cost_lab: Label
var _cost_box: HBoxContainer
var _btn_main: Button
var _btn_alt: Button
var _fcards: Array = []            # 融合槽里的五张小卡（Card 或 null）
var _rv: Fx
var _glow_tex: Texture2D
var _catch: Control                # 演出时铺满：点一下快进 / 继续
var _hint: Label
var _keep: PanelContainer          # 分解台上：装配中的那枚 → 卡右边一枚「留一份备用」小牌
var _dfx: Array = []               # 正在烧的卡片消融（分解一张 / 一波；融合五张）：点一下 = 快进（dissolve_fx.skip）
var _wave: Array = []              # 「全部分解」临时发出来的那几张卡（自检看）
var _core_anchor: Control          # 融合：光核那一点（消融的火星往这儿旋；挂在 _root 下，跟着页一起震）


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow_tex = load(GLOW_PATH) as Texture2D if ResourceLoader.exists(GLOW_PATH) else null
	_lite = (shell != null and (bool(shell.lite) or bool(shell.touch))) or RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if arg in ["synth", "fuse", "decomp"]:
		_mode = arg
	# 「fuse:4」= 开在融合台、停在这一阶（2026-12-07：图鉴 / 养成里帝阶传承的「去融合」→ 神 ×N → 帝）
	var want_t := -1
	if arg.begins_with("fuse:"):
		_mode = "fuse"
		want_t = int(arg.get_slice(":", 1))
	var sid := arg if Defs.has(arg) else (str(shell.sel_id) if shell != null else "")
	_pick_defaults(sid)
	if want_t >= 0 and want_t < Defs.TIERS.size() - 1:
		_tier = want_t
	_build()
	Fx.prime(self)


func _pick_defaults(sid: String) -> void:
	match _mode:
		"synth":
			_tier = Defs.tier_of(sid) if Defs.has(sid) else 4
			_sel = sid if Defs.has(sid) else str(Defs.ids_by_tier(_tier)[0])
		"fuse":
			# 默认停在哪一阶：照旧只在 凡 → 天 里挑手里有闲份数的最高一阶（2026-12-07 加帝阶后别一开页就停在神阶——
			# 没人想被默认劝着把神阶拿去融；神 → 帝要自己点神阶片，或从帝阶传承的「去融合」进来）；这四阶都没有、神阶有闲份数才停神阶
			_tier = -1
			for t in range(Defs.DRAW_TOP - 1, -1, -1):
				if Store.spendable_count(t) > 0:
					_tier = t
					break
			if _tier < 0:
				_tier = Defs.DRAW_TOP if Store.spendable_count(Defs.DRAW_TOP) > 0 else 0
			_sel = ""
		_:
			_tier = -1
			_sel = ""
			for t in range(Defs.TIERS.size() - 1, -1, -1):
				for id: String in Defs.ids_by_tier(t):
					if Store.cnt(id) > 0:
						_tier = t
						_sel = id
						break
				if _sel != "":
					break
			if _tier < 0:
				_tier = 0


func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# 模式页签
	for i in MODES.size():
		var b := UI.btn(str(MODES[i][1]), 156.0, _th(62.0), "slate", 30)
		b.pressed.connect(func() -> void:
			if _busy:
				return
			_click()
			set_mode(str(MODES[i][0])))
		_root.add_child(b)
		_mode_btns.append(b)
	# 品阶片
	for t in Defs.TIERS.size():
		var c := Button.new()
		c.focus_mode = Control.FOCUS_NONE
		c.size = Vector2(CHIP.x, _th(CHIP.y))
		c.custom_minimum_size = c.size
		for sk: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			c.add_theme_stylebox_override(sk, StyleBoxEmpty.new())
		c.draw.connect(_draw_chip.bind(c, t))
		c.pressed.connect(func() -> void:
			if _busy:
				return
			_click()
			pick_tier(t))
		MetaKit.press_fx(c)
		_root.add_child(c)
		_chips.append(c)
	# 格子
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_root.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_grid)
	_empty = UI.outlined(UI.label("暂无可用份数", 28, UI.TEXT_DIM), 5)
	_empty.visible = false
	_root.add_child(_empty)
	# 台子
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_root.add_child(_ring)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stage)
	_card = Card.new()
	_card.size = Vector2(Card.W0, Card.H0)
	_card.set("hd", true)
	_card.connect("tapped", _tap_card)
	_stage.add_child(_card)
	_info = UI.outlined(UI.label("", 28, UI.TEXT), 5)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_child(_info)
	_keep = PanelContainer.new()
	_keep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color(0.06, 0.05, 0.04, 0.9)
	ks.border_color = Color(UI.GOLD, 0.8)
	ks.set_border_width_all(2)
	ks.set_corner_radius_all(12)
	ks.content_margin_left = 14.0
	ks.content_margin_right = 14.0
	ks.content_margin_top = 4.0
	ks.content_margin_bottom = 6.0
	ks.shadow_color = Color(0, 0, 0, 0.45)
	ks.shadow_size = 1
	ks.shadow_offset = Vector2(0, 3)
	_keep.add_theme_stylebox_override("panel", ks)
	_keep.add_child(UI.label("本命 · 分了不影响", 24, UI.GOLD.lightened(0.2), true))
	_keep.visible = false
	_stage.add_child(_keep)
	_cost_box = HBoxContainer.new()
	_cost_box.add_theme_constant_override("separation", 4)
	_cost_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_cost_box)
	_cost_ic = TextureRect.new()
	_cost_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cost_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cost_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cost_ic.custom_minimum_size = Vector2(52, 60)
	_cost_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_box.add_child(_cost_ic)
	_cost_lab = UI.outlined(UI.label("", 34, UI.TEXT), 6)
	_cost_lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cost_box.add_child(_cost_lab)
	_btn_alt = UI.btn("一键放入", 230.0, _th(74.0), "gold", 30)
	_btn_alt.pressed.connect(func() -> void:
		if _busy:
			return
		_click()
		if _mode == "fuse":
			auto_fill()
		elif _mode == "decomp":
			_ask_decomp_all())
	_stage.add_child(_btn_alt)
	_btn_main = UI.btn("合成", 260.0, _th(78.0), "red", 34)
	_btn_main.pressed.connect(_press_main)
	_stage.add_child(_btn_main)
	for i in Defs.FUSE_COST.max():
		_fcards.append(null)
	_rv = Fx.new()
	_rv.shell = shell
	_rv.shake_root = _root
	_rv.lite = _lite
	_root.add_child(_rv)
	_hint = UI.outlined(UI.label("点击跳过", 24, Color(1, 0.96, 0.88)), 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	add_child(_hint)
	_catch = Control.new()
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.visible = false
	_catch.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			tap_skip()
			_catch.accept_event())
	add_child(_catch)


## 手机上能点的地方至少 88 高（DESIGN §七）
func _th(h: float) -> float:
	return maxf(h, 88.0) if shell != null and bool(shell.get("touch")) else h


## 演出里点一下：揭晓完在等 = 继续；否则第一下快进、第二下直接看结果
func tap_skip() -> void:
	if not _busy:
		return
	if _stage_k == "wait":
		_tapped = true
		return
	_skip_dissolves()
	_taps += 1
	_rv.hurry = true
	if _taps >= 2:
		_rv.ff = true


func _show_begin() -> void:
	_busy = true
	_busy_t = 0.0
	_taps = 0
	_tapped = false
	_stage_k = "show"
	_rv.ff = false
	_rv.hurry = false
	_hint.text = "点击跳过"
	_catch.visible = true


## 壳的 Esc / 返回键先问页：演出中 = 直接看结果 / 继续（别把人踢出去）
func on_back() -> bool:
	if not _busy:
		return false
	if _stage_k == "wait":
		_tapped = true
	else:
		_skip_dissolves()
		_taps = 2
		_rv.hurry = true
		_rv.ff = true
	return true


## 正在烧的卡片消融全部快进（0.12 秒烧完，碎片当场到账、数量牌闪一下）
func _skip_dissolves() -> void:
	for fx: Variant in _dfx:
		if is_instance_valid(fx):
			(fx as Node).call("skip")


## 等一个消融（或一波）烧完、碎片都到账。按页自己的帧等（页被关掉时协程跟着没了，不会在没了的页上醒过来）；cap = 最多等几秒
func _await_fx(fx: Node, cap := 8.0) -> void:
	var done := [false]
	fx.connect("finished", func() -> void: done[0] = true)
	var e := 0.0
	while not done[0] and e < cap:
		var d: float = await _rv.frame
		e += d


# ====================================================================
# 版式
# ====================================================================

func layout(us: Vector2) -> void:
	_us = us
	_cr = shell.content_rect() if shell != null else Rect2(0, 96, us.x, us.y - 200)
	_root.size = us
	_rv.size = us
	_ring.size = us
	_stage.size = us
	_catch.size = us
	_hint.size = Vector2(us.x, 34)
	_hint.position = Vector2(0, us.y - 64.0)
	var x0 := UI.MARGIN + 12.0
	var y0 := _cr.position.y + 6.0
	for i in _mode_btns.size():
		_mode_btns[i].position = Vector2(x0 + float(i) * 168.0, y0)
	var ry := y0 + _mode_btns[0].size.y + 22.0
	for t in _chips.size():
		_chips[t].position = Vector2(x0, ry + float(t) * (_chips[t].size.y + 12.0))
	var stage_x0 := us.x * 0.56
	var gx := x0 + CHIP.x + 22.0
	var gw := stage_x0 - 30.0 - gx
	_scroll.position = Vector2(gx, ry)
	_scroll.size = Vector2(gw, _cr.end.y - ry - 8.0)
	_grid.columns = maxi(int(floor((gw + 12.0) / (TILE.x + 12.0))), 1)
	_empty.size = _empty.get_minimum_size()
	_empty.position = Vector2(gx + (gw - _empty.size.x) * 0.5, ry + 120.0)
	# 台子
	var sx := (stage_x0 + us.x - UI.MARGIN) * 0.5
	_ps = clampf((_cr.size.y - 165.0) / Card.H0, 0.6, 0.95)
	_sc = Vector2(sx, _cr.position.y + Card.H0 * _ps * 0.5)
	_fr = clampf((_cr.size.y - 100.0) * 0.5 - 62.0 - 14.0, 120.0, 190.0)
	_style_modes()
	_rebuild_grid()
	_refresh_stage()
	_layout_stage()


func _layout_stage() -> void:
	# 台子上一摞（卡 + 一行字 + 底下一排按钮 / 融合圈 + 按钮）在内容区里竖着居中
	var ch := Card.H0 * _ps
	var bh := _btn_main.size.y
	if _mode == "fuse":
		var ext := _ring_r() + 62.0 * _fscale() / FSCALE
		var total := 2.0 * ext + 22.0 + bh
		var top := _cr.position.y + maxf((_cr.size.y - total) * 0.5, 4.0)
		_sc = Vector2(_sc.x, top + ext)
		_by = top + 2.0 * ext + 22.0
	else:
		var stack := ch + 8.0 + 40.0 + 20.0 + bh
		var top2 := _cr.position.y + maxf((_cr.size.y - stack) * 0.5, 4.0)
		_sc = Vector2(_sc.x, top2 + ch * 0.5)
		_by = top2 + ch + 8.0 + 40.0 + 20.0
	_card.scale = Vector2(_ps, _ps)
	Fx.place(_card, _sc)
	_card.visible = _mode != "fuse" and (_mode == "synth" or _sel != "")
	_info.size = Vector2(560, 40)
	_info.position = Vector2(_sc.x - 280.0, _sc.y + ch * 0.5 + 8.0)
	_info.visible = _mode != "fuse"
	_place_keep()
	_place_bottom()
	_place_fcards(false)
	_update_focus()


## 台子后面那团背景光（壳的 set_focus）按当前品阶：天 / 神带一点放射光。点格子换了品阶也要跟着换
## （2026-11-27：以前只在换模式 / 换品阶片时更新——分解台从化龙点到凡阶那枚，卡烧没了露出神阶留下的放射光）
func _update_focus() -> void:
	if shell != null and not _busy:
		var tc := Defs.tier_col(clampi(_tier, 0, Defs.TIERS.size() - 1))
		var fc: Vector2 = shell.to_ui(_root, _sc) if is_inside_tree() else _sc
		shell.set_focus(fc, tc.lerp(Color(0.6, 0.6, 0.7), 0.4), 0.2 if _tier >= 3 else 0.0, 520.0)


## 「本命」小牌（§十四；原来是「留一份备用」）：分解台上选的是本命那枚时挂在大卡右边、靠上——提醒一下：分了只少存货，能力还在
func _place_keep() -> void:
	var on := _mode == "decomp" and _sel != "" and Store.is_bound(_sel) and Store.cnt(_sel) > 0
	_keep.visible = on and not _busy
	if not on:
		return
	_keep.size = _keep.get_combined_minimum_size()
	var half := Card.W0 * _ps * 0.5
	var x := _sc.x + half + 14.0
	if x + _keep.size.x > _us.x - 8.0:
		x = _sc.x - half - 14.0 - _keep.size.x      # 右边放不下就挂左边
	_keep.position = Vector2(x, _sc.y - Card.H0 * _ps * 0.5 + 34.0)


## 底下一排：合成 = 碎片「有的 / 要的」+「合成」；融合 / 分解 = 两颗按钮
func _place_bottom() -> void:
	var w_main := 260.0
	var w_alt := 230.0
	if _mode == "synth":
		_cost_box.visible = true
		_btn_alt.visible = false
		_cost_box.size = _cost_box.get_combined_minimum_size()
		var tw := _cost_box.size.x + 26.0 + w_main
		_cost_box.position = Vector2(_sc.x - tw * 0.5, _by + (_btn_main.size.y - _cost_box.size.y) * 0.5)
		_btn_main.position = Vector2(_sc.x - tw * 0.5 + _cost_box.size.x + 26.0, _by)
	else:
		_cost_box.visible = false
		_btn_alt.visible = true
		var tw2 := w_alt + 26.0 + w_main
		_btn_alt.position = Vector2(_sc.x - tw2 * 0.5, _by + 2.0)
		_btn_main.position = Vector2(_sc.x - tw2 * 0.5 + w_alt + 26.0, _by)


func _style_modes() -> void:
	for i in _mode_btns.size():
		UI.style_btn(_mode_btns[i], "red" if str(MODES[i][0]) == _mode else "slate")
	for c in _chips:
		c.queue_redraw()


func enter() -> void:
	for i in _mode_btns.size():
		MetaKit.slide_in(_mode_btns[i], Vector2(0, -50), 0.03 * float(i), 0.3)
	for t in _chips.size():
		MetaKit.slide_in(_chips[t], Vector2(-90, 0), 0.05 + 0.04 * float(t), 0.32)
	MetaKit.cascade(_grid.get_children(), 0.02, 0.12)
	_card.modulate.a = 0.0
	_card.set("lift", 300.0)
	var tw := MetaKit.tween(_card)
	tw.set_parallel(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.2).set_delay(0.06)
	tw.tween_property(_card, "lift", 0.0, 0.55).set_delay(0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ring.modulate.a = 0.0
	MetaKit.tween(_ring).tween_property(_ring, "modulate:a", 1.0, 0.4)
	Dissolve.prime()      # 卡片消融：噪声 / 粒子图读进来、网页上四条音效注册成采样（别等到点「分解」那一下）


func refresh() -> void:
	_rebuild_grid()
	_refresh_stage()


func goto(id: String) -> void:
	if _busy or not Defs.has(id):
		return
	if _mode != "synth":
		set_mode("synth")
	pick_tier(Defs.tier_of(id))
	select(id)


# ====================================================================
# 自检 / 外部用
# ====================================================================

func mode() -> String:
	return _mode


func busy() -> bool:
	return _busy


func fuse_count() -> int:
	return _fslots.size()


func set_mode(m: String) -> void:
	if m == _mode or not (m in ["synth", "fuse", "decomp"]):
		return
	_clear_fuse(false)
	_mode = m
	_pick_defaults(_sel if _mode == "synth" else "")
	_layout_stage()
	_style_modes()
	_rebuild_grid()
	_refresh_stage()
	MetaKit.cascade(_grid.get_children(), 0.015, 0.0)
	_stage.modulate.a = 0.0
	MetaKit.tween(_stage).tween_property(_stage, "modulate:a", 1.0, 0.25)
	if _mode != "fuse":
		_card.set("lift", 120.0)
		MetaKit.tween(_card).tween_property(_card, "lift", 0.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func pick_tier(t: int) -> void:
	if t < 0 or t >= Defs.TIERS.size():
		return
	if _mode == "fuse" and t >= Defs.TIERS.size() - 1:
		if shell != null:
			shell.warn("%s已臻极境，不能再融合" % Defs.tier_name(Defs.TIERS.size() - 1))
		MetaKit.pop(_chips[t], 1.08)
		return
	if t == _tier:
		MetaKit.pop(_chips[t], 1.06)
		return
	_tier = t
	_clear_fuse(false)
	if _mode == "synth":
		_sel = str(Defs.ids_by_tier(t)[0])
	elif _mode == "decomp":
		_sel = ""
		for id: String in Defs.ids_by_tier(t):
			if Store.cnt(id) > 0:
				_sel = id
				break
	MetaKit.pop(_chips[t], 1.1)
	_rebuild_grid()
	MetaKit.cascade(_grid.get_children(), 0.015, 0.0)
	_refresh_stage()
	_layout_stage()
	for c in _chips:
		c.queue_redraw()
	if _mode != "fuse" and _sel != "":
		_card.call("flip_to", _sel, 0.34)      # 同一张正面时 flip_to 原地翻一圈停在正面（inherit_card 已修）


func select(id: String) -> void:
	if not Defs.has(id) or _busy:
		return
	if id == _sel:
		_card.call("pop", 1.06)
		return
	_sel = id
	if Defs.tier_of(id) != _tier:
		_tier = Defs.tier_of(id)
		_rebuild_grid()
		_update_focus()
	_card.visible = true
	_card.call("flip_to", id, 0.34)
	_sfx("card_flip", -8.0, 1.05)
	if shell != null:
		shell.sel_id = id
	_refresh_stage()
	for c in _grid.get_children():
		(c as Control).queue_redraw()


# ====================================================================
# 格子 / 品阶片
# ====================================================================

## 格子里放哪些：合成 = 这一阶全部；融合 / 分解 = 这一阶手里有份数的
func _grid_ids() -> Array:
	var out: Array = []
	for id: String in Defs.ids_by_tier(_tier):
		if _mode == "synth" or Store.cnt(id) > 0:
			out.append(id)
	return out


func _rebuild_grid() -> void:
	for c in _grid.get_children():
		c.queue_free()
	var ids := _grid_ids()
	for id: String in ids:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = TILE
		b.size = TILE
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		for sk: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(sk, StyleBoxEmpty.new())
		b.draw.connect(_draw_tile.bind(b, id))
		b.pressed.connect(_tap_tile.bind(b, id))
		MetaKit.press_fx(b)
		_grid.add_child(b)
	_empty.visible = ids.is_empty() and _mode != "synth"
	if _empty.visible:
		_empty.text = "这一阶没有可融合的份数" if _mode == "fuse" else "暂无可分解的份数"
		_empty.size = _empty.get_minimum_size()


## 融合：这一枚还能往槽里放几份（§十四：= 份数 − 槽里已有的；本命那枚也一样）
func _left(id: String) -> int:
	return Store.cnt(id) - _fslots.count(id)


## 老的「只剩装配中留着的那一份」（§十三）：§十四 本命不再留一份，恒假（格子的小锁 / 确认都不会再出现）
func _kept(_id: String) -> bool:
	return false


func _draw_tile(b: Button, id: String) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var t := Defs.tier_of(id)
	var tc := Defs.tier_col(t)
	var owned := Store.is_owned(id)
	var sel := (_mode != "fuse" and id == _sel)
	var hot := b.get_draw_mode() == BaseButton.DRAW_HOVER or b.get_draw_mode() == BaseButton.DRAW_HOVER_PRESSED
	var left := _left(id)
	var used_up := _mode == "fuse" and left <= 0
	var keep := _mode != "synth" and Store.is_bound(id) and owned      # §十四：本命那枚底下写「本命」（只是提示，不挡）
	b.draw_style_box(UI.box(Color(0, 0, 0, 0.5), 18.0), Rect2(r.position + Vector2(0, 6), r.size))
	var bg := Color(tc.darkened(0.78), 0.94)
	if hot:
		bg = bg.lightened(0.07)
	b.draw_style_box(UI.box(bg, 18.0, 0.0, Color(0, 0, 0, 0), Color(tc, 0.95) if sel else Color(tc, 0.3), 3 if sel else 2), r)
	if sel and _glow_tex != null:
		b.draw_texture_rect(_glow_tex, Rect2(Vector2(-10, -10), r.size + Vector2(20, 20)), false, Color(tc, 0.18 + 0.06 * sin(_t * 4.0)))
	var ic := UI.icon(id)
	if ic != null:
		var isz := 104.0
		var p := Vector2((r.size.x - isz) * 0.5, 8.0)
		var mod := Color(1, 1, 1, 1) if owned else Color(0.06, 0.06, 0.09, 0.95)
		if used_up:
			mod = Color(0.4, 0.4, 0.45, 0.6)
		b.draw_texture_rect(ic, Rect2(p, Vector2(isz, isz)), false, mod)
		if not owned:
			var qf := UiStyle.brush()
			var qs := qf.get_string_size("？", HORIZONTAL_ALIGNMENT_LEFT, -1, 44)
			b.draw_string(qf, Vector2((r.size.x - qs.x) * 0.5, 8.0 + isz * 0.5 + qf.get_ascent(44) * 0.5 - 6.0), "？", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(tc.lightened(0.3), 0.55))
	var f := UiStyle.kai()
	var nm := Defs.name_of(id)
	var fs := 21
	var nw := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if nw > r.size.x - 12.0:
		fs = 18 if float(fs) * (r.size.x - 12.0) / nw >= 18.0 else 16      # 只用 21 / 18 / 16 三档（每种字号另开一页字库贴图）
		nw = f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	b.draw_string_outline(f, Vector2((r.size.x - nw) * 0.5, 138.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.02, 0.03, 0.9))
	b.draw_string(f, Vector2((r.size.x - nw) * 0.5, 138.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT if owned else UI.TEXT_DIM)
	# 底下：觉醒珠（合成）/「留一份备用」（融合 / 分解里装配中的那枚）；右上角：份数 ×n（合成 = 手里几份；融合 = 还能放几份；分解 = 手里几份）
	if _mode == "synth":
		if owned:
			var aw := Store.aw(id)
			for i in 4:
				var pc := Vector2(r.size.x * 0.5 + (float(i) - 1.5) * 20.0, 158.0)
				var dia := PackedVector2Array([pc + Vector2(0, -7), pc + Vector2(7, 0), pc + Vector2(0, 7), pc + Vector2(-7, 0)])
				b.draw_colored_polygon(dia, tc.lerp(Color.WHITE, 0.3) if i < aw else Color(0.05, 0.05, 0.07))
		else:
			var s := "未得"
			var sw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			b.draw_string_outline(f, Vector2((r.size.x - sw) * 0.5, 167.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 4, Color(0.02, 0.02, 0.03, 0.9))
			b.draw_string(f, Vector2((r.size.x - sw) * 0.5, 167.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(UI.TEXT_DIM, 0.95))
	elif keep:
		var ks := "本命"      # 21 号（手机上字 ≥ 21）
		var kw := f.get_string_size(ks, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		var kp := Vector2((r.size.x - kw) * 0.5, 167.0)
		b.draw_string_outline(f, kp, ks, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 4, Color(0.02, 0.02, 0.03, 0.9))
		b.draw_string(f, kp, ks, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(UI.GOLD.lightened(0.15), 0.95 if _kept(id) else 0.75))
	if owned:
		var n := left if _mode == "fuse" else Store.cnt(id)
		_tile_count(b, r, n, tc, keep and _kept(id))


## 格子右上角的份数小牌「×n」（0 份灰；only_kept = 只剩装配中留着的那一份：数字前一把小锁）
func _tile_count(b: Button, r: Rect2, n: int, tc: Color, only_kept: bool) -> void:
	var s2 := "×%d" % (1 if only_kept else n)
	var bf := UiStyle.brush()
	var bw := bf.get_string_size(s2, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var lw := 18.0 if only_kept else 0.0
	var br := Rect2(Vector2(r.size.x - bw - lw - 22.0, 6.0), Vector2(bw + lw + 16.0, 32.0))
	var lit := n > 0 or only_kept
	var edge := Color(UI.GOLD, 0.85) if only_kept else Color(tc, 0.7)
	b.draw_style_box(UI.box(Color(0.05, 0.04, 0.05, 0.9) if lit else Color(0.2, 0.2, 0.22, 0.8), 10.0, 0.0, Color(0, 0, 0, 0), edge, 2), br)
	if only_kept:
		var lp := br.position + Vector2(15.0, 17.0)
		var lc := Color(UI.GOLD.lightened(0.2), 0.95)
		b.draw_arc(lp + Vector2(0, -2.5), 4.5, PI, TAU, 12, lc, 2.2, true)
		b.draw_rect(Rect2(lp + Vector2(-6.5, -1.5), Vector2(13.0, 9.5)), lc, true)
	var col := UI.GOLD.lightened(0.2) if only_kept else (tc.lerp(Color.WHITE, 0.5) if lit else UI.TEXT_DIM)
	b.draw_string(bf, br.position + Vector2(8.0 + lw, 16.0 + bf.get_ascent(26) * 0.5 - 4.0), s2, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, col)


func _draw_chip(c: Button, t: int) -> void:
	var sel := t == _tier
	var tc := Defs.tier_col(t)
	var r := Rect2(Vector2.ZERO, c.size)
	var oy := (c.size.y - CHIP.y) * 0.5      # 手机上片子加高到 88：里面的东西竖着居中
	var dis := _mode == "fuse" and t >= Defs.TIERS.size() - 1
	c.draw_style_box(UI.box(Color(0, 0, 0, 0.55), 18.0), Rect2(r.position + Vector2(0, 6), r.size))
	var bg := Color(tc.darkened(0.6), 0.95) if sel else Color(0.08, 0.075, 0.1, 0.9)
	c.draw_style_box(UI.box(bg, 18.0, 0.0, Color(0, 0, 0, 0), Color(tc, 0.95) if sel else Color(tc, 0.25), 3 if sel else 1), r)
	if _mode == "synth":
		var tx: Texture2D = Defs.shard_icon(t)      # §十八：本阶碎片
		if tx != null:
			c.draw_texture_rect(tx, Rect2(Vector2(6, 8 + oy), Vector2(52, 58)), false, Color(1, 1, 1, 0.35 if dis else 1.0))
	else:
		_draw_mini_cards(c, Vector2(31, 37 + oy), tc, dis)      # fix2：融合 / 分解数的是份数（卡），图标换成两张叠着的小卡，别和顶栏的碎片数混
	var bf := UiStyle.brush()
	var nm := str(Defs.TIERS[t]["short"])
	c.draw_string_outline(bf, Vector2(60, 46 + oy), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 5, Color(0.02, 0.02, 0.03, 0.9))
	c.draw_string(bf, Vector2(60, 46 + oy), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, tc.lerp(Color.WHITE, 0.45) if not dis else UI.TEXT_DIM)
	var f := UiStyle.kai()
	# 合成 = 本阶碎片「有/要」（§十八 碎片分五阶：够了亮、不够暗）；融合 = 这一阶的份数「×N」（右下小字「N 合一」）；分解 = 这一阶手里的份数
	var n := tier_copies(t)
	var s := "×%d" % n
	var lit := n > 0
	if _mode == "synth":
		# 「有/要」写在品阶字底下一行（挤在右边会压着「神」字）；上万写成 12.3k
		var cost := int(Defs.SYNTH_COST[t])
		var hv := Store.shards(t)
		var cs := "%s/%d" % [_kfmt(hv), cost]
		var clit := hv >= cost
		var cfs := 21      # §二十五：「12.3k/200」这种九个字的窄一号，别出片
		while cfs > 15 and f.get_string_size(cs, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x > r.size.x - 66.0:
			cfs -= 1
		c.draw_string_outline(f, Vector2(60, 70 + oy), cs, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, 4, Color(0.02, 0.02, 0.03, 0.9))
		c.draw_string(f, Vector2(60, 70 + oy), cs, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, Color(1, 0.95, 0.85) if clit else UI.TEXT_DIM)
		return
	if dis:
		s = "极"
	var fs := 26
	var sw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if sw > 42.0:
		fs = 21      # 两位数的「×22」别压着品阶字（字号只用 26 / 21 两档）
		sw = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	c.draw_string_outline(f, Vector2(r.size.x - 12.0 - sw, 48 + oy), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.02, 0.03, 0.9))
	c.draw_string(f, Vector2(r.size.x - 12.0 - sw, 48 + oy), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT if lit else UI.TEXT_DIM)
	if _mode == "fuse" and not dis:
		var hs := "%d合一" % Defs.fuse_n(t)
		var hw := f.get_string_size(hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		c.draw_string_outline(f, Vector2(r.size.x - 12.0 - hw, 70 + oy), hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 4, Color(0.02, 0.02, 0.03, 0.9))
		c.draw_string(f, Vector2(r.size.x - 12.0 - hw, 70 + oy), hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(tc.lerp(Color.WHITE, 0.5), 0.8))


## 品阶片上的份数：融合 / 分解 = 这一阶手里的份数（§十四 不再留一份）
## 碎片数写短（合成片「有/要」那一行）：§二十五 合成价是三位数，9999 以内照写，上万才 12.3k
static func _kfmt(n: int) -> String:
	return Defs.short_n(n)


func tier_copies(t: int) -> int:
	var n := 0
	for id: String in Defs.ids_by_tier(t):
		n += Store.cnt(id)
	return n


## 品阶片上的小图标（融合 / 分解）：两张叠着的小卡（按品阶染色的卡背），后一张往左歪
func _draw_mini_cards(c: Button, at: Vector2, tc: Color, dis: bool) -> void:
	var a := 0.4 if dis else 1.0
	var sz := Vector2(30, 44)
	for k in 2:
		var off := Vector2(-7.0, 2.0) if k == 0 else Vector2(5.0, -1.0)
		var rot := -0.24 if k == 0 else 0.1
		c.draw_set_transform(at + off, rot, Vector2.ONE)
		var rr := Rect2(-sz * 0.5, sz)
		c.draw_style_box(UI.box(Color(0, 0, 0, 0.45 * a), 6.0), Rect2(rr.position + Vector2(0, 3), rr.size))
		var fill := tc.darkened(0.55 if k == 0 else 0.35)
		c.draw_style_box(UI.box(Color(fill, a), 6.0, 0.0, Color(0, 0, 0, 0), Color(tc.lerp(Color.WHITE, 0.35), a), 2), rr)
		c.draw_style_box(UI.box(Color(0, 0, 0, 0), 4.0, 0.0, Color(0, 0, 0, 0), Color(tc.lerp(Color.WHITE, 0.6), 0.45 * a), 1), rr.grow(-5.0))
		if k == 1:
			var dia := PackedVector2Array([Vector2(0, -8), Vector2(6, 0), Vector2(0, 8), Vector2(-6, 0)])
			c.draw_colored_polygon(dia, Color(tc.lerp(Color.WHITE, 0.55), 0.9 * a))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 台子：合成 / 分解 = 卡后面一圈慢转的卦盘；融合 = 一圈槽（份数随品阶：5 / 6 / 8 / 20）+ 中间一团光核 + 槽之间的星形连线
func _draw_ring() -> void:
	var c := _sc
	var tc := Defs.tier_col(clampi(_tier, 0, Defs.TIERS.size() - 1))
	var ring := UiStyle.tex("meta_ring")
	if _mode != "fuse":
		if ring != null:
			var s := Card.H0 * _ps * 1.5
			_ring.draw_set_transform(c, _t * 0.06, Vector2.ONE)
			_ring.draw_texture_rect(ring, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(tc.lerp(Color.WHITE, 0.4), 0.12))
			_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var nt := clampi(_tier + 1, 0, Defs.TIERS.size() - 1)
	var nc := Defs.tier_col(nt)
	var full := _fslots.size() >= _slot_n()
	var nn := _slot_n()
	var rr0 := _ring_r()
	if ring != null:
		var s2 := rr0 * 2.9
		_ring.draw_set_transform(c, _t * (0.08 + 0.6 * _core_k), Vector2.ONE)
		_ring.draw_texture_rect(ring, Rect2(-Vector2(s2, s2) * 0.5, Vector2(s2, s2)), false, Color(tc.lerp(Color.WHITE, 0.3), 0.16 + 0.3 * _core_k))
		_ring.draw_set_transform(c, -_t * 0.11, Vector2.ONE)
		_ring.draw_texture_rect(ring, Rect2(-Vector2(s2, s2) * 0.32, Vector2(s2, s2) * 0.64), false, Color(nc, 0.14 + 0.3 * _core_k))
		_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 槽之间连成星形（5 = 五芒；6 / 8 / 20 隔几个连一条），放了的那几条亮
	var pts: Array = []
	for i in nn:
		pts.append(_slot_pos(i))
	var step := 2 if nn <= 6 else (3 if nn <= 8 else 7)
	for i in nn:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + step) % nn]
		var on := i < _fslots.size() and (i + step) % nn < _fslots.size()
		_ring.draw_line(a, b, Color(tc.lerp(Color.WHITE, 0.3), 0.55 + 0.2 * sin(_t * 3.0)) if on else Color(1, 1, 1, 0.08), 3.0 if on else 2.0, true)
	_ring.draw_arc(c, rr0, 0.0, TAU, 96, Color(tc, 0.35), 3.0, true)
	# 空槽：虚线圆 + 一个淡淡的品阶字（演出时不画；槽多了圈和字跟着卡一起缩）
	var kk := _fscale() / FSCALE
	for i in nn:
		if i < _fslots.size() or _busy:
			continue
		var p: Vector2 = pts[i]
		var rr := 52.0 * kk
		var segs := 16 if kk > 0.7 else 10
		for k in segs:
			var a0 := TAU * float(k) / float(segs) + _t * 0.4
			_ring.draw_arc(p, rr, a0, a0 + TAU / float(segs * 2), 6, Color(tc, 0.55), 3.0 if kk > 0.7 else 2.0, true)
		_ring.draw_circle(p, rr - 6.0 * kk, Color(0.03, 0.03, 0.04, 0.6), true, -1.0, true)
		if kk > 0.7:
			var bf := UiStyle.brush()
			var sh := str(Defs.TIERS[clampi(_tier, 0, Defs.TIERS.size() - 1)]["short"])
			var ss := bf.get_string_size(sh, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
			_ring.draw_string(bf, p + Vector2(-ss.x * 0.5, bf.get_ascent(34) * 0.5 - 4.0), sh, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(tc, 0.35))
	# 光核
	if _glow_tex != null:
		var k := 0.35 + 0.12 * sin(_t * 3.0) + 0.1 * float(_fslots.size()) + (0.25 if full else 0.0) + _core_k
		var gr := 70.0 + 14.0 * float(_fslots.size()) + 120.0 * _core_k + _core_r
		_ring.draw_texture_rect(_glow_tex, Rect2(c - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(nc.lerp(Color.WHITE, 0.3), clampf(k, 0.0, 1.0)))
		_ring.draw_texture_rect(_glow_tex, Rect2(c - Vector2(gr, gr) * 0.4, Vector2(gr, gr) * 0.8), false, Color(1, 1, 1, clampf(k * 0.8, 0.0, 1.0)))
	# 中间写「→ 天」（满了跳）
	if _core_k <= 0.01 and _tier < Defs.TIERS.size() - 1:
		var bf2 := UiStyle.brush()
		var txt := "→" + str(Defs.TIERS[nt]["short"])
		var fs := 44         # 满了跳：用缩放跳，别改字号（每个字号都要另开一页字库贴图）
		var sc := 1.0 + (0.14 * maxf(sin(_t * 5.0), 0.0) if full else 0.0)
		var ts := bf2.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tp := Vector2(-ts.x * 0.5, bf2.get_ascent(fs) * 0.5 - 6.0)
		_ring.draw_set_transform(c, 0.0, Vector2(sc, sc))
		_ring.draw_string_outline(bf2, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.02, 0.02, 0.03, 0.85))
		_ring.draw_string(bf2, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, nc.lerp(Color.WHITE, 0.4))
		_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _slot_pos(i: int) -> Vector2:
	return _sc + Vector2.from_angle(-PI * 0.5 + TAU * float(i) / float(_slot_n())) * _ring_r()


## 这一阶融合要几份 = 几个槽（§十四：Defs.fuse_n，凡 5 / 灵 6 / 玄 8 / 天 20；神阶 / 越界按 5 画）
func _slot_n() -> int:
	var n := Defs.fuse_n(clampi(_tier, 0, Defs.TIERS.size() - 1))
	return n if n > 0 else Defs.FUSE_N


## 槽多了：圈放大一点、槽里的小卡缩小（20 个也排得下）
func _ring_r() -> float:
	var n := _slot_n()
	return _fr * (1.0 if n <= 6 else (1.06 if n <= 8 else 1.2))


func _fscale() -> float:
	var n := _slot_n()
	return FSCALE * (1.0 if n <= 6 else (0.84 if n <= 8 else 0.5))


# ====================================================================
# 台子上的字 / 按钮
# ====================================================================

func _refresh_stage() -> void:
	var locked := Profile.in_raid()
	match _mode:
		"synth":
			if _sel != "" and str(_card.get("id")) != _sel:
				_card.call("set_card", _sel)
			_card.call("sync_store")
			var t := Defs.tier_of(_sel)
			var tk := clampi(t, 0, Defs.TIERS.size() - 1)
			var cost := int(Defs.SYNTH_COST[tk])
			var have := Store.shards(tk)      # §十八：花本阶碎片
			_cost_ic.texture = Defs.shard_icon(tk)
			_cost_lab.text = "%s/%d" % [_kfmt(have), cost]      # §二十五：上万才缩写
			_cost_lab.add_theme_color_override("font_color", Color(1, 0.97, 0.9) if have >= cost else Color(1.0, 0.5, 0.42))
			var o := Store.owned(_sel)
			if o.is_empty():
				_info.text = "合成 → 得到「%s」" % Defs.name_of(_sel)
			elif int(o["aw"]) < 4:
				_info.text = "合成 → 觉醒 %d → %d · +1 份" % [int(o["aw"]), int(o["aw"]) + 1]      # 2026-11-27 消耗品：得到的一份照样进份数
			else:
				_info.text = "合成 → 灵丹 +1 份"
			_info.add_theme_color_override("font_color", Defs.tier_col(t).lerp(Color.WHITE, 0.5))
			_btn_main.text = "历练中" if locked else "合成"
			UI.style_btn(_btn_main, "red" if have >= cost and not locked else "slate")
		"fuse":
			var full := _fslots.size() >= _slot_n()
			_btn_main.text = "历练中" if locked else "融合"
			UI.style_btn(_btn_main, "red" if full and not locked else "slate")
			_btn_alt.text = "一键放入"
			UI.style_btn(_btn_alt, "gold" if Store.spendable_count(_tier) > 0 else "slate")
		_:
			if _sel != "":
				if str(_card.get("id")) != _sel:
					_card.call("set_card", _sel)
				_card.call("sync_store")
				_card.visible = true
				var t2 := Defs.tier_of(_sel)
				var sp := Store.cnt(_sel)
				_info.text = "灵丹 ×%d　每份 → %s ×%d" % [sp, Defs.shard_name(t2), int(Defs.DUP_SHARDS[t2])]
				_info.add_theme_color_override("font_color", Defs.tier_col(t2).lerp(Color.WHITE, 0.5))      # 本命那枚：卡右边一枚「本命」小牌（_place_keep）
			else:
				_card.visible = false
				_info.text = ""
			var ok := _sel != "" and Store.spendable(_sel) > 0 and not locked
			_btn_main.text = "历练中" if locked else "分解 ×1"
			UI.style_btn(_btn_main, "red" if ok else "slate")
			_btn_alt.text = "全部分解"
			UI.style_btn(_btn_alt, "slate")
	for c in _chips:
		c.queue_redraw()
	_ring.queue_redraw()
	if is_inside_tree():
		_place_keep()
		_place_bottom()


func _click() -> void:
	if shell != null:
		shell.click()


func _sfx(nm: String, db := 0.0, pitch := 1.0) -> void:
	if shell != null:
		shell.sfx(nm, db, pitch)


func _tap_card() -> void:
	if _busy:
		return
	_card.call("spin")
	_sfx("card_flip", -6.0)


## 点格子：合成 / 分解 = 选中；融合 = 放一份进下一个空槽
func _tap_tile(b: Button, id: String) -> void:
	if _busy:
		return
	_click()
	if _mode != "fuse":
		select(id)
		return
	if _fslots.size() >= _slot_n():
		if shell != null:
			shell.toast("%d 个槽满了" % _slot_n(), UI.GOLD)
		return
	if _left(id) <= 0:
		MetaKit.pop(b, 1.06)
		return
	var from := _to_root(b, b.size * 0.5)
	_add_fuse(id, from)
	b.queue_redraw()


func _to_root(ctrl: Control, local: Vector2) -> Vector2:
	return _root.get_global_transform_with_canvas().affine_inverse() * (ctrl.get_global_transform_with_canvas() * local)


# ====================================================================
# 融合槽
# ====================================================================

const FSCALE := 0.36

func _add_fuse(id: String, from: Vector2) -> void:
	var i := _fslots.size()
	_fslots.append(id)
	var c: Control = Card.new()
	c.size = Vector2(Card.W0, Card.H0)
	c.set("show_badges", false)
	c.set("show_name", false)
	_rv.stage.add_child(c)
	c.call("set_card", id, false)
	c.call("set_state", false, 4, false, false, false)
	c.scale = Vector2(0.2, 0.2) * (_fscale() / FSCALE)
	Fx.place(c, from)
	_fcards[i] = c
	c.connect("tapped", func() -> void: _remove_fuse(c))
	var to := _slot_pos(i)
	var mid := (from + to) * 0.5 + Vector2(0, -140)
	var tw := MetaKit.tween(c)
	tw.set_parallel(true)
	tw.tween_method(func(u: float) -> void: Fx.place(c, from.lerp(mid, u).lerp(mid.lerp(to, u), u)), 0.0, 1.0, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE * _fscale(), 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		c.call("kick_glow", 1.2)
		_rv.ring(to, Defs.tier_col(_tier), 20.0, 90.0, 0.35, 6.0)
		_sfx("pickup", -12.0, minf(0.9 + 0.08 * float(i), 1.9))
		if _fslots.size() >= _slot_n():
			_sfx("awaken", -12.0, 1.3)
			MetaKit.pop(_btn_main, 1.12))
	_refresh_stage()
	for g in _grid.get_children():
		(g as Control).queue_redraw()


func _remove_fuse(c: Control) -> void:
	if _busy:
		return
	var i := _fcards.find(c)
	if i < 0 or i >= _fslots.size():
		return
	_fslots.remove_at(i)
	_fcards.remove_at(i)
	_fcards.append(null)
	var tw := MetaKit.tween(c)
	tw.set_parallel(true)
	tw.tween_property(c, "scale", Vector2(0.05, 0.05), 0.2)
	tw.tween_property(c, "modulate:a", 0.0, 0.2)
	tw.chain().tween_callback(c.queue_free)
	_click()
	_place_fcards(true)
	_refresh_stage()
	for g in _grid.get_children():
		(g as Control).queue_redraw()


func _place_fcards(animate: bool) -> void:
	for i in _fcards.size():
		var c: Variant = _fcards[i]
		if c == null or not is_instance_valid(c):
			continue
		var cc := c as Control
		if animate:
			var from := Fx.center_of(cc)
			var to := _slot_pos(i)
			MetaKit.tween(cc).tween_method(func(p: Vector2) -> void: Fx.place(cc, p), from, to, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			Fx.place(cc, _slot_pos(i))
			cc.scale = Vector2.ONE * _fscale()


func _clear_fuse(animate: bool) -> void:
	for i in _fcards.size():
		var c: Variant = _fcards[i]
		if c != null and is_instance_valid(c):
			if animate:
				var cc := c as Control
				MetaKit.tween(cc).tween_property(cc, "modulate:a", 0.0, 0.2)
				MetaKit.tween(cc).tween_callback(cc.queue_free).set_delay(0.21)
			else:
				(c as Control).queue_free()
		_fcards[i] = null
	_fslots.clear()


## 一键放入：这一阶的份数放满槽（Defs.fuse_n 个；不够就放能放的；份数多的先放、本命那枚放到最后）
func auto_fill() -> void:
	if _busy or _mode != "fuse":
		return
	var pick := Store.pick_copies(_tier)
	if pick.is_empty():
		if shell != null:
			shell.warn("%s没有可融合的份数" % Defs.tier_name(_tier))
		return
	_clear_fuse(true)
	var k := 0
	for id: String in pick:
		var tile := _tile_of(id)
		var from := _to_root(tile, tile.size * 0.5) if tile != null else _sc
		var idv := id
		var fr := from
		get_tree().create_timer((0.07 if pick.size() <= 8 else 0.035) * float(k), true, false, true).timeout.connect(func() -> void:
			if is_instance_valid(_root) and _fslots.size() < _slot_n():
				_add_fuse(idv, fr))
		k += 1


func _tile_of(id: String) -> Control:
	var ids := _grid_ids()
	var i := ids.find(id)
	if i >= 0 and i < _grid.get_child_count():
		return _grid.get_child(i) as Control
	return null


# ====================================================================
# 演出
# ====================================================================

func _bars(on: bool) -> void:
	if shell == null:
		return
	if shell.has_method("set_busy"):
		shell.call("set_busy", not on)
	var bar: Control = shell.get("_bar")
	var tabs: Control = shell.get("_tabbar")
	if bar != null:
		MetaKit.tween(bar).tween_property(bar, "modulate:a", 1.0 if on else 0.35, 0.3)
	if tabs != null:
		if on:
			tabs.visible = true
		var tw := MetaKit.tween(tabs)
		tw.tween_property(tabs, "modulate:a", 1.0 if on else 0.0, 0.25)
		if not on:
			tw.tween_callback(func() -> void: tabs.visible = false)


func _ui_fade(on: bool) -> void:
	var targets: Array = [_info, _cost_box, _btn_main, _btn_alt, _scroll] + _chips + _mode_btns
	for c: Variant in targets:
		var cc := c as Control
		MetaKit.tween(cc).tween_property(cc, "modulate:a", 1.0 if on else 0.25, 0.25)


## 演出用的卡：卡背按品阶染色，状态先摆成「揭晓前」（觉醒的珠先少亮一颗）
func _make_card(r: Dictionary, s: float) -> Control:
	var t := int(r["tier"])
	var card: Control = Card.new()
	card.size = Vector2(Card.W0, Card.H0)
	card.set("hd", true)
	_rv.stage.add_child(card)
	card.call("set_card", "", false)
	card.set("tier", t)
	card.call("set_back", true)
	card.set("back_tint", Color(Defs.tier_col(t), 1.0))
	card.set("glow", [0.0, 0.05, 0.18, 0.4, 0.6, 0.6][clampi(t, 0, 5)])
	card.set("hover_tilt", false)
	card.set("idle", false)
	card.set("show_badges", false)
	card.scale = Vector2(s, s)
	var outcome := str(r["outcome"])
	var aw0 := 0
	if outcome == "awaken":
		aw0 = int(r["aw"]) - 1
	elif outcome == "copy" or outcome == "spare":      # 2026-11-27：觉醒满了只加份数
		aw0 = 4
	card.call("set_state", false, aw0, false, false, false)
	return card


## 揭晓放在画面正中多大（左边那一列压暗着、空着，结果别挤在五芒星那儿）
func _mid() -> Array:
	var s := minf(_ps * 1.12, (_cr.size.y * 0.66) / Card.H0)
	return [Vector2(_us.x * 0.5, _cr.position.y + _cr.size.y * 0.44), s]


## 等点一下（或者 sec 秒没点也走）
func _wait_tap(sec: float) -> void:
	_stage_k = "wait"
	_tapped = false
	_hint.text = "点击继续"
	var e := 0.0
	while e < sec and not _tapped:
		var d: float = await _rv.frame
		e += d
	_stage_k = "show"
	_hint.text = ""


## 揭晓之后：印章 + 大名字（+ 觉醒珠 / 未启），点一下再收；新卡飞回台子变成台子上那张（融合：淡掉）
func _after_reveal(card: Control, r: Dictionary, at: Vector2, s: float) -> void:
	var t := int(r["tier"])
	var outcome := str(r["outcome"])
	var n := int(r["aw"]) if outcome == "awaken" else int(r.get("cnt", r.get("spare", 0)))
	var ch := Card.H0 * s
	var tags: Array = []
	tags.append(_rv.title(at + Vector2(0, ch * 0.5 + 44.0), Defs.name_of(str(r["id"])), Defs.tier_col(t).lerp(Color.WHITE, 0.45), 52))
	var sp := at + Vector2(Card.W0 * s * 0.5 + 8.0, -ch * 0.5 + 64.0)
	await _rv.wait(0.25)
	tags.append(_rv.stamp(sp, outcome, n, t, 0.9))
	# 2026-11-27 复核：未开放的同启灵页一个口径——不盖「未启」印章，卡上画窗角一把小锁 + 名字底下一行小字
	var sealed := not Defs.playable(str(r["id"]))
	if sealed:
		card.set("sealed", true)
	if outcome == "awaken":
		tags.append(_rv.pips(at + Vector2(0, ch * 0.5 + 96.0), n - 1, n, t, 0.9, 0.4))
	# 名字底下一行：这一份进了份数，手里一共几份（同启灵单抽的「灵丹 共 N 份」）/ 传承未启
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.add_child(UI.outlined(UI.label("灵丹 共 %d 份" % int(r.get("cnt", r.get("spare", 1))), 26, UI.GOLD.lerp(Color.WHITE, 0.25)), 5))
	if sealed:
		row.add_child(UI.outlined(UI.label("·", 26, Color(UI.TEXT_DIM, 0.8)), 5))
		row.add_child(UI.outlined(UI.label("传承未启 · 技能参悟中", 26, Color(UI.TEXT_DIM, 0.95)), 5))
	_rv.add_child(row)
	row.size = row.get_combined_minimum_size()
	row.position = at + Vector2(-row.size.x * 0.5, ch * 0.5 + (138.0 if outcome == "awaken" else 98.0) - row.size.y * 0.5)
	row.modulate.a = 0.0
	MetaKit.tween(row).tween_property(row, "modulate:a", 1.0, 0.25)
	tags.append(row)
	if outcome == "awaken":
		await _rv.wait(0.4)
		card.call("set_state", false, n, false, false, false)
	await _wait_tap(4.0)
	for g: Variant in tags:
		if is_instance_valid(g):
			var gc := g as Control
			var tw := MetaKit.tween(gc)
			tw.tween_property(gc, "modulate:a", 0.0, 0.25)
			tw.tween_callback(gc.queue_free)
	_rv.rays(at, t, 0.0, 0.0, 0.4)
	_rv.pillar(at, Color.WHITE, 0.0, 0.35)
	_rv.set_dim(0.0, 0.35)
	_hint.modulate.a = 0.0
	if _mode != "fuse":
		# 新卡飞回台子，接替台子上那张
		Fx.kill_tw(card)
		card.set("hover_tilt", false)
		var tw2 := Fx.scale_tw(card)
		tw2.set_parallel(true)
		tw2.tween_method(func(q: Vector2) -> void: Fx.place(card, q), at, _sc, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw2.tween_property(card, "scale", Vector2(_ps, _ps), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw2.tween_property(card, "lift", 0.0, 0.32)
		await _rv.wait(0.34)
		var old := _card
		_card = card
		card.reparent(_stage)
		card.connect("tapped", _tap_card)
		card.call("sync_store")
		card.set("sealed", false)      # 小锁只在揭晓那会儿（台子上的卡照旧不画）
		card.set("show_badges", true)
		card.set("back_tint", Color(0, 0, 0, 0))
		card.set("hover_tilt", true)
		if is_instance_valid(old):
			old.queue_free()
	else:
		var tw3 := MetaKit.tween(card)
		tw3.set_parallel(true)
		tw3.tween_property(card, "modulate:a", 0.0, 0.3)
		tw3.tween_property(card, "scale", card.scale * 0.8, 0.3)
		tw3.chain().tween_callback(card.queue_free)
		await _rv.wait(0.3)


## 碎片合成：结果是自己挑的，不憋劲——碎片飞进卡里 → 卡翻成卡背被吸进一团光 → 光里迸出那一枚、挪到正中翻开（约两秒）
func do_synth() -> void:
	if _busy or _mode != "synth" or _sel == "":
		return
	var r: Dictionary
	if Store.is_remote():
		# 扣料和产出必须一起入账，只有本人的确认回执才能触发演出。
		r = await shell.request_inherit({"op": "synth", "id": _sel})
		if not is_inside_tree() or not r.get("ok", false):
			return
	else:
		r = Store.synth(_sel)
	if not bool(r.get("ok", false)):
		_click()
		if shell != null:
			shell.warn(str(r.get("err", "")) + "\n" + UI.shard_src(Defs.tier_of(_sel)))
		_shake_btn(_btn_main)
		return
	_show_begin()
	_sfx("button", -4.0, 0.85)
	var t := int(r["tier"])
	var tc := Defs.tier_col(t)
	_bars(false)
	_ui_fade(false)
	if shell != null:
		shell.refresh_top(true)
	# 碎片从顶栏一颗颗飞进卡里
	var tex := _cost_ic.texture
	var to_ui: Vector2 = shell.to_ui(_root, _sc) if shell != null else _sc
	for i in 9:
		var last := i == 8
		get_tree().create_timer(0.04 * float(i), true, false, true).timeout.connect(func() -> void:
			if shell == null or not is_instance_valid(_root):
				return
			shell.fly_tex(tex, shell.counter_pos("s%d" % t), to_ui + Vector2(randf_range(-50, 50), randf_range(-70, 70)), func() -> void:
				if not is_instance_valid(_rv):
					return
				_rv.sparks(_sc, tc, 4, 260.0, 12.0)
				_sfx("pickup", -16.0, 0.8 + randf() * 0.4)
				if last and is_instance_valid(_card):
					_card.call("kick_glow", 1.5), 58.0, 30.0, 0.34))
	_rv.set_dim(0.45, 0.4)
	await _rv.wait(0.45)
	# 卡翻成卡背、被吸进光里
	_card.set("back_tint", Color(tc, 1.0))
	_card.call("flip_to_back", 0.22)
	_card.set("hover_tilt", false)
	await _rv.wait(0.22)
	# 缩进一团光：卡转一点点缩成一个点，后面那团光越来越亮，一把火星绕着旋进来（以前是转着缩 + 一圈硬直线往里扎 + 快转的放射光，像闪电）
	_core_r = 0.0
	var tw := MetaKit.tween(_card)
	tw.set_parallel(true)
	tw.tween_property(_card, "scale", Vector2(0.04, 0.04), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_card, "rotation", 0.45, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_card, "glow", 2.0, 0.24)
	_rv.orb(_sc, tc.lerp(Color.WHITE, 0.25), 120.0, 1.0, 0.34, Tween.TRANS_QUAD, Tween.EASE_IN)
	_rv.swirl(_sc, tc.lerp(Color.WHITE, 0.3), 16, 320.0, 0.36, 1.0)
	_sfx("warp", -8.0, 1.3)
	await _rv.wait(0.34)
	_card.visible = false
	_card.rotation = 0.0
	# 光团绽开（一团柔光推开 + 一圈冲击波 + 火星），迸出一张新卡，挪到画面正中
	_rv.orb(_sc, tc, 220.0, 0.0, 0.22, Tween.TRANS_QUAD, Tween.EASE_OUT)
	_rv.bloom(_sc, tc.lerp(Color.WHITE, 0.3), 60.0, 380.0, 0.5)
	var mid := _mid()
	var at: Vector2 = mid[0]
	var s: float = mid[1]
	_rv.ring(_sc, tc, 10.0, 300.0, 0.45, 12.0)
	_rv.shake(0.3)
	if shell != null:
		shell.burst(shell.to_ui(_root, _sc), tc.lerp(Color.WHITE, 0.4), 24, 700.0, "spark", 22.0)
	var card := _make_card(r, 0.05)
	Fx.place(card, _sc)
	var tw2 := Fx.scale_tw(card)
	tw2.set_parallel(true)
	tw2.tween_property(card, "scale", Vector2(s * 0.8, s * 0.8), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_method(func(q: Vector2) -> void: Fx.place(card, q), _sc, at, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_rv.rays(at, t, 0.0, 0.3, 0.3)
	await _rv.wait(0.3)
	await _rv.present(card, r, at, s, true)
	if t >= 3:
		_rv.rays(at, t, 0.45, 0.85, 0.6, 0.03)
	await _after_reveal(card, r, at, s)
	_card.visible = true
	_card.scale = Vector2(_ps, _ps)
	Fx.place(_card, _sc)
	_card.set("hover_tilt", true)
	_finish()


## 融合（Defs.fuse_n 份同阶 → 随机一份高一阶；§十四 不再有「留一份」，force 参数留给老调用方）
func do_fuse(_force_arg := false) -> void:
	if _busy or _mode != "fuse":
		return
	if _fslots.size() < _slot_n():
		_click()
		if shell != null:
			shell.warn("需要 %d 份%s传承（还差 %d）" % [_slot_n(), Defs.tier_name(_tier), _slot_n() - _fslots.size()])
		_shake_btn(_btn_main)
		return
	var r: Dictionary
	if Store.is_remote():
		# 扣料和产出必须一起入账，只有本人的确认回执才能触发演出。
		r = await shell.request_inherit(Store.fuse_intent(_fslots))
		if not is_inside_tree() or not r.get("ok", false):
			return
	else:
		r = Store.fuse(_fslots.duplicate())
	if not bool(r.get("ok", false)):
		_click()
		if shell != null:
			shell.warn(str(r.get("err", "")))
		return
	_show_begin()
	_sfx("button", -4.0, 0.85)
	var t0 := _tier
	var t1 := int(r["tier"])
	var c0 := Defs.tier_col(t0)
	var c1 := Defs.tier_col(t1)
	_bars(false)
	_ui_fade(false)
	_rv.set_dim(0.55, 0.6)
	_sfx("fuse", -2.0)
	# 五张卡绕着光核越转越快、越转越近，一张张烧起来（卡片消融，和分解同一套）：烧边的火星绕着旋进光核（以前是转着缩没 → 压成一点 → 裂开几道闪电纹）
	var cards: Array = []
	for c: Variant in _fcards:
		if c != null and is_instance_valid(c):
			cards.append(c)
			(c as Control).set("idle", false)
			(c as Control).set("hover_tilt", false)
			(c as Control).set("glow", 0.15)      # 外圈辉光别太亮（亮边框套着烧剩的碎块像带电）
	_place_core_anchor()
	_dfx.clear()
	# 槽多（天 → 神 20 份）：前 8 张照样一张张烧，其余的跟着旋进光核里缩没（20 张一起烧太挤、手机上也重）
	var nburn := mini(cards.size(), 8)
	var gap := 0.11 if cards.size() <= 8 else 0.08
	for i in cards.size():
		if i < nburn:
			_dfx.append(Dissolve.play(cards[i], {"tier": t0, "shards": 0, "sink": true, "target": _core_anchor, "spin": 1.0,
					"delay": 0.16 + gap * float(i), "speed": 1.55, "skippable": false, "quiet": i > 0, "ign_snd": i % 2 == 0,
					"sfx": Callable(shell, "sfx") if shell != null else Callable()}))
		else:
			var fc: Control = cards[i]
			var ftw := MetaKit.tween(fc)
			ftw.tween_property(fc, "modulate:a", 0.0, 0.5).set_delay(0.3 + 0.04 * float(i - nburn))
	var dur := 1.45
	var e := 0.0
	_rv.orb(_sc, c1.lerp(Color.WHITE, 0.3), 70.0, 0.45, dur, Tween.TRANS_SINE, Tween.EASE_IN)      # 光核（压暗层上面）跟着火星喂进来慢慢亮
	while (e < dur or _fx_running()) and e < 3.5:
		if _rv.hurry or _rv.ff:
			_skip_dissolves()
			break
		var d: float = await _rv.frame
		e += d
		var u := clampf(e / dur, 0.0, 1.0)
		var ang := pow(u, 1.7) * TAU * 2.3
		var rad := _ring_r() * (1.0 - 0.85 * pow(u, 1.5))
		for i in cards.size():
			var cc: Control = cards[i]
			if not is_instance_valid(cc):
				continue
			var a := -PI * 0.5 + TAU * float(i) / float(cards.size()) + ang
			Fx.place(cc, _sc + Vector2.from_angle(a) * rad)
			var sc := _fscale() * (1.0 - 0.4 * pow(u, 2.0))
			cc.scale = Vector2(sc, sc)
			cc.rotation = a + PI * 0.5
		_core_k = u * 0.9
		_rv.shake(0.2 * u)
	if _rv.hurry or _rv.ff:
		await _rv.wait(0.14)      # 快进：0.12 秒烧完再收
	for cc: Control in cards:
		if is_instance_valid(cc):
			cc.queue_free()
	for i in _fcards.size():
		_fcards[i] = null
	_fslots.clear()
	_dfx.clear()
	# 光核鼓起来：最后一把火星旋进去，越来越亮、越来越大
	_rv.swirl(_sc, c1.lerp(Color.WHITE, 0.3), 14, 260.0, 0.34, 1.0)
	_sfx("warp", -8.0, 1.1)
	_rv.orb(_sc, c1.lerp(Color.WHITE, 0.3), 170.0, 1.0, 0.32, Tween.TRANS_QUAD, Tween.EASE_IN)
	var tw := MetaKit.tween(self)
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void: _core_r = v, 0.0, 46.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float) -> void: _core_k = v, _core_k, 1.25, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_rv.shake(0.35)
	await _rv.wait(0.32)
	tw.kill()
	# 绽开：一团柔光往外推开 + 冲击波 + 火星（没有裂纹），迸出一张高一阶的卡，飞到画面正中揭晓
	_core_k = 0.0
	_core_r = 0.0
	_rv.orb(_sc, c1, 320.0, 0.0, 0.2, Tween.TRANS_QUAD, Tween.EASE_OUT)
	_rv.bloom(_sc, c1.lerp(Color.WHITE, 0.3), 90.0, 640.0, 0.7)
	_rv.bloom(_sc, Color(1, 1, 1, 0.6), 40.0, 260.0, 0.32)
	if shell != null:
		shell.flash(c1, 0.22)
		shell.burst(shell.to_ui(_root, _sc), c1.lerp(Color.WHITE, 0.4), 60, 1100.0, "spark", 26.0)
		shell.burst(shell.to_ui(_root, _sc), c1, 14, 360.0, "glow", 64.0)
	_rv.ring(_sc, c1, 40.0, 620.0, 0.6, 18.0)
	_rv.ring(_sc, c0, 30.0, 380.0, 0.45, 8.0, 0.08)
	_rv.shake(0.9)
	_sfx("slam", -8.0, 0.8)
	var mid := _mid()
	var at: Vector2 = mid[0]
	var s: float = mid[1]
	var card := _make_card(r, 0.05)
	Fx.place(card, _sc)
	var tw2 := Fx.scale_tw(card)
	tw2.set_parallel(true)
	tw2.tween_property(card, "scale", Vector2(s * 0.75, s * 0.75), 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_method(func(q: Vector2) -> void: Fx.place(card, q), _sc, at, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	card.call("kick_glow", 2.0)
	await _rv.wait(0.34)
	await _rv.present(card, r, at, s)
	if t1 >= 3:
		_rv.rays(at, t1, 0.5, 0.9, 0.6, 0.03)
	await _after_reveal(card, r, at, s)
	_finish()


## 分解（all = 这一枚的份数全分）。§十四：天 / 神阶分一份也先确认（分了就换不回那份灵丹，碎片只给合成价一成）——
## 「分解 ×1」点下去问一次，确认了 confirmed = true 再来；force 参数留给老调用方
func do_decomp(all := false, _force_arg := false, confirmed := false) -> void:
	if _busy or _mode != "decomp" or _sel == "":
		return
	var t := Defs.tier_of(_sel)
	if not all and not confirmed and t >= 3 and Store.cnt(_sel) > 0 and shell != null:
		var sid0 := _sel
		shell.confirm("把一份「%s」（%s）分解？\n可得%s ×%d（合成一份要 %d）%s" % [Defs.name_of(_sel), Defs.tier_name(t), Defs.shard_name(t), int(Defs.DUP_SHARDS[t]),
				int(Defs.SYNTH_COST[t]), "\n本命的能力不受影响" if Store.is_bound(_sel) else ""], "分解",
				func() -> void:
					if _sel == sid0:
						do_decomp(false, false, true))
		return
	var n := Store.spendable(_sel) if all else 1
	var got := 0
	if Store.is_remote():
		# 余额触顶时只演示真实增加量，零入账同样刷新已消耗的库存。
		var reply: Dictionary = await shell.request_inherit({"op": "decompose", "id": _sel, "n": maxi(n, 1)})
		if not is_inside_tree() or not reply.get("ok", false):
			return
		got = int(reply.credited)
		if got == 0:
			refresh()
			shell.refresh_top(false)
			shell.warn("分解完成，碎片已达上限")
			return
	else:
		got = Store.decompose(_sel, maxi(n, 1))
	if got <= 0:
		_click()
		if shell != null:
			shell.warn(Store.last_err if Store.last_err != "" else "没有可分解的份数")
		_shake_btn(_btn_main)
		return
	# 卡片消融（dissolve_fx，用户认可的那一版）：卡从一个点烧起来、整张烧成灰，火星旋回卡心凝成几颗碎片，一颗颗飞到顶栏这一阶的数量牌。
	# Store.decompose 已经先记好账：顶栏先停在分解前的数，碎片到一颗跳一格（以前是抖一下 → 闪电裂纹 → 压扁转没 → 一把晶片飞走）
	_show_begin()
	_keep.visible = false
	_click()
	if shell != null and shell.has_method("set_busy"):
		shell.call("set_busy", true)      # 页签 / 返回钮锁上（顶栏不压暗：碎片要飞回数量牌）
	var tc := Defs.tier_col(t)
	var key := "s%d" % t      # §十八：碎片飞回顶栏本阶那个数
	var before := Store.shards(t) - got
	var lab: Label = shell.call("counter_label", key) as Label if shell != null else null
	if shell != null:
		shell.call("show_count", key, before, false)
	var arrived := [0]
	var opts := {"tier": t, "skippable": false, "target": lab,
			"sfx": Callable(shell, "sfx") if shell != null else Callable(),
			"on_arrive": func(a: int, _g: int, _n: int) -> void:
				arrived[0] += a
				if shell != null:
					shell.call("show_count", key, before + mini(arrived[0], got), true)}
	var copies := maxi(got / maxi(int(Defs.DUP_SHARDS[t]), 1), 1)
	var fx: Node
	if copies >= 2:
		fx = await _decomp_wave(copies, got, opts)
	else:
		opts["shards"] = got
		fx = Dissolve.play(_card, opts)
	_dfx = [fx]
	if _rv.hurry or _rv.ff:
		fx.call("skip")
	await _await_fx(fx, 10.0)
	_dfx.clear()
	if shell != null:
		shell.call("show_count", key, Store.shards(t), false)
		shell.toast("%s ×%d" % [Defs.shard_name(t), got], Defs.shard_col(t))
	for c: Variant in _wave:
		if is_instance_valid(c):
			(c as Node).queue_free()
	_wave.clear()
	# 台子上那张：还有份数 = 淡回来、弹一下（份数角标跟着跳）；分光了 = 换成这一阶下一枚有份数的（都没了台子空着）
	if Store.cnt(_sel) <= 0:
		_sel = ""
		for id: String in Defs.ids_by_tier(_tier):
			if Store.cnt(id) > 0:
				_sel = id
				break
		if _sel != "":
			_card.call("set_card", _sel)
	Dissolve.restore(_card)
	_finish()


## 「全部分解」两份以上：台子上那张收一下、发出 k 张（最多 5 张；份数多就一张代表几份，碎片照份数分）排成一把扇子，再一张张错开烧（一波）
func _decomp_wave(copies: int, got: int, opts: Dictionary) -> Node:
	var t := int(opts["tier"])
	var k := mini(copies, 5)
	var avail := maxf(_us.x - UI.MARGIN - _us.x * 0.56 - 24.0, 360.0)
	var s := minf(_ps * 0.7, avail / (Card.W0 * (1.0 + 0.72 * float(k - 1))))
	var step := Card.W0 * s * 0.72
	var tw0 := MetaKit.tween(_card)
	tw0.tween_property(_card, "modulate:a", 0.0, 0.16)
	_card.call("pop", 0.92)
	var cards: Array = []
	var sh: Array = []
	for i in k:
		var c: Control = Card.new()
		c.size = Vector2(Card.W0, Card.H0)
		c.set("hd", true)
		c.set("show_badges", false)
		c.set("hover_tilt", false)
		_rv.stage.add_child(c)
		c.call("set_card", _sel)
		c.scale = Vector2(_ps, _ps) * 0.9
		Fx.place(c, _sc)
		var off := float(i) - float(k - 1) * 0.5
		var to := _sc + Vector2(off * step, off * off * 9.0 * s + 12.0)
		var dl := 0.035 * float(i)
		var tw := MetaKit.tween(c)
		tw.set_parallel(true)
		tw.tween_method(func(p: Vector2) -> void: Fx.place(c, p), _sc, to, 0.3).set_delay(dl).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "scale", Vector2(s, s), 0.3).set_delay(dl).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "rotation", off * 0.08, 0.3).set_delay(dl).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		cards.append(c)
		sh.append(got / k + (1 if i < got % k else 0))
	_wave = cards
	_sfx("card_flip", -6.0, 1.1)
	await _rv.wait(0.24 + 0.035 * float(k))      # 发到位前一点就点火（消融自己还有 0.2 秒起势：抬起、晃、点火点发红）
	var o := opts.duplicate()
	o["shards"] = sh
	o["target"] = {t: opts.get("target")}
	o["stagger"] = 0.13
	return Dissolve.decompose_all(cards, o)


## 融合：光核那一点（一个不画东西的小控件，挂在 _root 下：跟着页一起震；消融的火星认它旋进去）
func _place_core_anchor() -> void:
	if not is_instance_valid(_core_anchor):
		_core_anchor = Control.new()
		_core_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_core_anchor.size = Vector2.ZERO
		_root.add_child(_core_anchor)
	_core_anchor.position = _sc


func _fx_running() -> bool:
	for fx: Variant in _dfx:
		if is_instance_valid(fx) and not bool((fx as Node).get("_done")):
			return true
	return false


func _press_main() -> void:
	if _busy:
		return
	if _mode == "synth":
		do_synth()
	elif _mode == "fuse":
		do_fuse()
	else:
		do_decomp(false)


func _ask_decomp_all() -> void:
	if _sel == "" or Store.spendable(_sel) <= 0:
		if shell != null:
			shell.warn("没有可分解的份数")
		return
	var t := Defs.tier_of(_sel)
	var n := Store.spendable(_sel)
	# §十四：本命那枚也能全分（能力已绑定，只少存货）——确认框里提一句
	var keep := "\n本命的能力不受影响" if Store.is_bound(_sel) else ""
	if shell != null:
		var sid := _sel
		shell.confirm("把「%s」的 %d 份全部分解？\n可得%s ×%d%s" % [Defs.name_of(_sel), n, Defs.shard_name(t), n * int(Defs.DUP_SHARDS[t]), keep], "分解",
				func() -> void:
					if _sel == sid:
						do_decomp(true))


func _finish() -> void:
	_busy = false
	_stage_k = ""
	_catch.visible = false
	_rv.ff = false
	_rv.hurry = false
	_hint.text = ""
	_bars(true)
	_ui_fade(true)
	_rebuild_grid()
	_refresh_stage()
	_layout_stage()
	if shell != null:
		shell.refresh_top(false)


func _shake_btn(b: Button) -> void:
	var x0 := b.position.x
	var tw := MetaKit.tween(b)
	for i in 4:
		tw.tween_property(b, "position:x", x0 + (10.0 if i % 2 == 0 else -10.0) * (1.0 - float(i) * 0.2), 0.04)
	tw.tween_property(b, "position:x", x0, 0.05)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_ring.queue_redraw()
	# 「点击跳过」演了一秒才出；「点击继续」揭晓完马上出
	var ha := 0.0
	if _busy:
		_busy_t += dt
		if _stage_k == "wait":
			ha = 0.6 + 0.18 * sin(_t * 3.0)
		elif _busy_t > 1.0 and _hint.text != "":
			ha = 0.4 + 0.16 * sin(_t * 3.0)
	_hint.modulate.a = lerpf(_hint.modulate.a, ha, 1.0 - exp(-6.0 * dt))
	if _busy:
		return
	_core_k = lerpf(_core_k, 0.0, 1.0 - exp(-4.0 * dt))
	for c in _grid.get_children():
		if (c as Control).get_global_rect().has_point(get_global_mouse_position()) or str(_sel) != "":
			(c as Control).queue_redraw()
