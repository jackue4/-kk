extends Control
## 上古传承 · 养成页（2026-11-26，壳 = inherit_ui.gd）。用户原话：「传承有自己的熟练度……到等级解锁主动技能、提高技能伤害……单独的养成界面」；
## 觉醒：「抽到重复的 → 每个重复觉醒一个技能」「碎片合成（……一定数量合成一个类型的传承）」。
## 版式：
##   左：正中这张卡 + 一圈熟练度环（这一级的经验弧 + 外圈三十格刻度亮到当前等级）+ 环底一枚 Lv 章（数字滚动）+ 经验数；
##       环上四颗觉醒珠（E Z Q R，顺时针，亮几颗 = 觉醒几个）；两边箭头 / 左右划换一枚（顺序同图鉴当前的筛选）
##   右：名字 + 品阶 → 一条竖着的熟练度路线（Lv1 / 5 / 10 / 15 四个技能解锁、Lv20 / 25 / 30 三个里程碑，到了的点亮）→
##       伤害加成（PvP 封顶另写）→「碎片合成一份」（花本阶碎片；不够就灰着）——合成到手 = 卡翻过来 / 那颗觉醒珠炸亮
## fix 轮：键字和图鉴 / 局内同一条规则（Store.skill_glyph：觉醒了才用觉醒版的字）；解锁路线的节点按这一枚的解锁等级排；
##   ← / → 在拥有的里面翻（没得的就在全部里翻）；碎片不够时按钮照样能点、说碎片哪里掉；右栏一整块竖着居中、底下垫深色底板。
## 页约定：var shell / var arg / layout(us) / enter() / refresh() / goto(id)。故意不写 class_name。
## fix2：toast_x() —— 壳的提示条摆在左边那一组（卡 + 环）的正上方，别压住右栏的传承名字。
## 2026-11-27 消耗品（DESIGN §十三）：名字 / 品阶章旁一枚「灵丹 ×N」小牌（UI.copies_tag），卡上画窗右下角「×N」角标；
##   0 份：小牌和角标发灰、卡略暗，熟练环 / 路线 / 伤害照常显示，伤害那栏右边换成「去启灵」；碎片合成到手 → 数字滚上去、角标跳一下。
## 2026-11-27 §十四：碎片统一一种（合成价按品阶 Defs.SYNTH_COST，按钮右边「有/要」、图标是统一的紫晶片）；本命那枚 0 份不算「用尽」（能力已绑定）。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const RING_R := 280.0
const ORB_A := [215.0, 325.0, 35.0, 145.0]     # 四颗觉醒珠在环上的角度（度，顺时针：左上 E / 右上 Z / 右下 Q / 左下 R）
const MILES := [[20, "mile", 0], [25, "mile", 1], [30, "mile", 2]]
const TRACK_STEP := 64.0

var shell
var arg := ""

var _id := ""
var _ids: Array = []
var _us := Vector2(1600, 900)
var _cc := Vector2(540, 440)      # 卡心（页坐标）
var _gs := 1.0                    # 左边这一组（卡 + 环）缩放
var _t := 0.0
var _lv_d := 1.0                  # 显示中的数（滚动用）
var _frac_d := 0.0
var _dmg_d := 0.0
var _orb_kick := [0.0, 0.0, 0.0, 0.0]
var _ring_kick := 0.0
var _busy := false
var _drag := false
var _dx0 := 0.0

var _ring: Control
var _card: Control
var _swipe: Control
var _arrow_l: Button
var _arrow_r: Button
var _right: Control
var _nm: Label
var _tier_tag: PanelContainer
var _track: Control
var _dmg: Control
var _btn: Button
var _cost_lab: Label
var _cost_ic: TextureRect
var _track_bg: Panel
var _cnt_tag: PanelContainer      # 2026-11-27 消耗品：名字 / 品阶旁「灵丹 ×N」（没得的不显示）
var _btn_get: Button              # 份数吃光了：伤害那一栏右边一颗「去启灵」（斗法那几个字让位）


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ids = UI.ordered(str(shell.filter) if shell != null else "all")
	_id = arg if Defs.has(arg) else (str(shell.sel_id) if shell != null else "")
	if not Defs.has(_id):
		_id = str(_ids[0]) if not _ids.is_empty() else Defs.STARTER_ID
	if not _ids.has(_id):
		_ids = UI.ordered("all")
	_build()
	_set_id(_id, false)


func _build() -> void:
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	# 卡挂在「划」的这块下面：卡不吃事件，按在卡上拖也算划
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
	add_child(_ring_front())
	_arrow_l = _arrow(-1)
	_arrow_r = _arrow(1)
	# ---- 右边 ----
	_right = Control.new()
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_right)
	_nm = UI.outlined(UI.label("", 52, UI.TEXT, true), 8)
	_right.add_child(_nm)
	_tier_tag = PanelContainer.new()
	_tier_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(_tier_tag)
	_cnt_tag = UI.copies_tag(_id if Defs.has(_id) else Defs.STARTER_ID, 24)
	_right.add_child(_cnt_tag)
	_track_bg = Panel.new()
	_track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track_bg.add_theme_stylebox_override("panel", UI.box(Color(0.05, 0.045, 0.06, 0.62), 18.0, 0.0, Color(0, 0, 0, 0), Color(1, 1, 1, 0.06), 1))
	_right.add_child(_track_bg)
	_track = Control.new()
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.draw.connect(_draw_track)
	_right.add_child(_track)
	_dmg = Control.new()
	_dmg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dmg.draw.connect(_draw_dmg)
	_right.add_child(_dmg)
	_btn = UI.btn("碎片合成一份", 470.0, 88.0 if shell != null and bool(shell.get("touch")) else 78.0, "red", 32)
	_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for sk: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := (_btn.get_theme_stylebox(sk) as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.content_margin_left = 30.0
		_btn.add_theme_stylebox_override(sk, sb)
	_btn.pressed.connect(synth)
	_right.add_child(_btn)
	var cost := HBoxContainer.new()
	cost.add_theme_constant_override("separation", 2)
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn.add_child(cost)
	_cost_ic = TextureRect.new()
	_cost_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cost_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_cost_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cost_ic.custom_minimum_size = Vector2(44, 50)
	_cost_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost.add_child(_cost_ic)
	_cost_lab = UI.outlined(UI.label("", 28, UI.TEXT), 5)
	_cost_lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cost.add_child(_cost_lab)
	cost.set_meta("box", true)
	# 2026-11-27 消耗品：份数吃光了 → 伤害那栏右边「去启灵」（熟练 / 觉醒照常显示，只是吃不了）
	_btn_get = UI.btn("去启灵", 170.0, shell.th(56.0) if shell != null else 56.0, "red", 28)
	_btn_get.visible = false
	_btn_get.pressed.connect(func() -> void:
		if shell != null:
			shell.click(1.1)
			if UI.no_draw(Defs.tier_of(_id)):
				shell.open_page("forge", "fuse:%d" % (Defs.tier_of(_id) - 1))      # 帝阶不进启灵池：去融合台的神阶那一档
			else:
				shell.open_page("draw"))
	_right.add_child(_btn_get)


## 环上压在卡前面的那一层：Lv 章、觉醒珠（卡的上面）
func _ring_front() -> Control:
	var c := Control.new()
	c.name = "Front"
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_front.bind(c))
	return c


func _arrow(dir: int) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(92, 92)
	for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.draw.connect(func() -> void:
		var mode := b.get_draw_mode()
		var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED or mode == BaseButton.DRAW_PRESSED
		var c := b.size * 0.5
		b.draw_circle(c + Vector2(0, 5), 34.0, Color(0, 0, 0, 0.5), true, -1.0, true)
		b.draw_circle(c, 34.0, Color(0.2, 0.19, 0.24, 0.95) if not hot else UI.RED, true, -1.0, true)
		b.draw_arc(c, 33.0, 0.0, TAU, 40, Color(UI.GOLD, 0.7), 2.0, true)
		var d := float(dir)
		var pts := PackedVector2Array([c + Vector2(-6 * d, -13), c + Vector2(8 * d, 0), c + Vector2(-6 * d, 13)])
		b.draw_polyline(pts, Color(1, 0.95, 0.85), 6.0, true))
	b.pressed.connect(func() -> void: step(dir))
	MetaKit.press_fx(b)
	add_child(b)
	return b


func layout(us: Vector2) -> void:
	_us = us
	var cr: Rect2 = shell.content_rect() if shell != null else Rect2(0, 96, us.x, us.y - 200)
	_gs = clampf(cr.size.y / 740.0, 0.66, 0.95)
	_cc = Vector2(us.x * 0.33, cr.position.y + cr.size.y * 0.5 - 36.0 * _gs)
	var span := (RING_R + 80.0) * 2.0 * _gs
	_ring.position = _cc - Vector2(span, span) * 0.5
	_ring.size = Vector2(span, span)
	var fr := get_node("Front") as Control
	fr.position = _ring.position
	fr.size = _ring.size
	_swipe.position = _cc - Vector2(RING_R + 40.0, RING_R + 40.0) * _gs
	_swipe.size = Vector2(RING_R + 40.0, RING_R + 40.0) * 2.0 * _gs
	_card.scale = Vector2(_gs, _gs)
	_card.position = _swipe.size * 0.5 - _card.size * 0.5
	var ax := (RING_R + 86.0) * _gs
	_arrow_l.position = _cc + Vector2(-ax, 0) - _arrow_l.size * 0.5
	_arrow_r.position = _cc + Vector2(ax, 0) - _arrow_r.size * 0.5
	# 右边一栏：名字 → 解锁路线（七个节点）→ 伤害 → 按钮，整块竖着居中（4:3 的平板上别全挤在上半截）
	var x0 := maxf(us.x * 0.6, _cc.x + ax + 70.0)
	var w := us.x - UI.MARGIN - x0
	var bh := _btn.size.y
	var n := 7
	var avail := cr.size.y - 84.0 - 12.0 - 70.0 - 14.0 - bh - 14.0
	var step := minf(TRACK_STEP, avail / float(n))
	var th := step * float(n)
	var block := 84.0 + th + 12.0 + 70.0 + 14.0 + bh
	var top := maxf((cr.size.y - block) * 0.5, 0.0)
	_right.position = Vector2(x0, cr.position.y + top)
	_right.size = Vector2(w, block)
	_nm.position = Vector2(0, 2)
	# fix2：路线框 / 伤害条 / 合成按钮三块一样宽（以前 580 / w / 520，右边缘参差不齐）
	var rw := minf(w, 640.0)      # 桌面 ≈ 顶到右边距（和顶栏的数量条对齐）；20:9 手机上也不至于右边空一大块
	_btn.size = Vector2(rw, bh)
	_btn.custom_minimum_size = _btn.size
	_btn.position = Vector2(0, block - bh)
	var cost := _cost_lab.get_parent() as Control
	cost.size = cost.get_combined_minimum_size()
	cost.position = Vector2(_btn.size.x - cost.size.x - 22.0, (bh - cost.size.y) * 0.5 - 2.0)
	_dmg.position = Vector2(0, _btn.position.y - 14.0 - 70.0)
	_dmg.size = Vector2(rw, 70)
	var ty := 84.0
	_track.position = Vector2(0, ty)
	_track.size = Vector2(rw, th)
	_track_bg.position = Vector2(0, ty - 4.0)
	_track_bg.size = Vector2(rw, th + 8.0)
	_place_tag()
	_place_get()
	_focus()


func _place_tag() -> void:
	_tier_tag.size = _tier_tag.get_combined_minimum_size()
	_nm.size = _nm.get_minimum_size()
	_tier_tag.position = Vector2(_nm.size.x + 18.0, 22.0)
	# 份数小牌跟在品阶章后面、和它竖着对中
	_cnt_tag.size = _cnt_tag.get_combined_minimum_size()
	_cnt_tag.position = Vector2(_tier_tag.position.x + _tier_tag.size.x + 12.0, _tier_tag.position.y + (_tier_tag.size.y - _cnt_tag.size.y) * 0.5)


## 份数吃光了：「去启灵」摆在伤害那栏的右边（竖着对中；触屏 88 高，上下各探出去一点，落在栏与栏的空当里）
func _place_get() -> void:
	var out := _out_of_copies()
	_btn_get.visible = out
	var get_txt := "去融合" if UI.no_draw(Defs.tier_of(_id)) else "去启灵"
	if _btn_get.text != get_txt:
		_btn_get.text = get_txt
	_btn_get.position = Vector2(_dmg.size.x - _btn_get.size.x - 10.0, _dmg.position.y + (_dmg.size.y - _btn_get.size.y) * 0.5)
	_dmg.queue_redraw()


## 拥有、不是本命、手里没灵丹（又不是永久）：吃不下（进度照样显示）。§十四：本命那枚能力已绑定，0 份不算
func _out_of_copies() -> bool:
	return Store.is_owned(_id) and not Store.is_bound(_id) and not Store.can_use(_id)


## 份数小牌 / 「去启灵」照存档刷新（animate：份数变了数字滚过去、小牌弹一下）
func _sync_cnt(animate: bool) -> void:
	var owned := Store.is_owned(_id)
	_cnt_tag.visible = owned
	if owned:
		UI.update_copies_tag(_cnt_tag, _id, animate)
	if is_inside_tree():
		_place_tag.call_deferred()
		_place_get()


func enter() -> void:
	MetaKit.slide_in(_right, Vector2(90, 0), 0.06, 0.4)
	_card.modulate.a = 0.0
	_card.set("lift", 300.0)
	var t := MetaKit.tween(_card)
	t.set_parallel(true)
	t.tween_property(_card, "modulate:a", 1.0, 0.2).set_delay(0.04)
	t.tween_property(_card, "lift", 0.0, 0.55).set_delay(0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ring.modulate.a = 0.0
	MetaKit.tween(_ring).tween_property(_ring, "modulate:a", 1.0, 0.4).set_delay(0.12)
	# 环上的数从 0 滚上去
	_lv_d = 1.0
	_frac_d = 0.0
	_dmg_d = 0.0
	_roll_to_store(0.8)


## 壳的提示条横着摆在哪（UI 坐标的中心 x）：左边卡 + 环的正上方（右栏顶上是名字）
func toast_x() -> float:
	return (shell.to_ui(self, _cc) as Vector2).x if shell != null else _cc.x


func refresh() -> void:
	_card.call("sync_store")
	_roll_to_store(0.4)
	_update_btn()
	_sync_cnt(true)


func goto(id: String) -> void:
	if Defs.has(id) and id != _id:
		_set_id(id, true)


## ← / → 翻的顺序：现在这枚拥有 = 在拥有的里面翻（筛选的顺序）；没得 = 全部
func _nav_ids() -> Array:
	if not Store.is_owned(_id):
		return _ids
	var out: Array = []
	for v: Variant in _ids:
		if Store.is_owned(str(v)):
			out.append(v)
	return out if out.size() > 1 else _ids


# ====================================================================
# 换一枚
# ====================================================================

func step(dir: int) -> void:
	var ids := _nav_ids()
	if ids.is_empty() or _busy:
		return
	var i := ids.find(_id)
	var j := clampi(i + dir, 0, ids.size() - 1)
	if j == i:
		_card.call("pop", 1.05)
		return
	if shell != null:
		shell.sfx("card_flip", -6.0, 1.0 + 0.05 * float(dir))
	_set_id(str(ids[j]), true)


func _set_id(id: String, animate: bool) -> void:
	_id = id
	if shell != null:
		shell.sel_id = id
		if animate and shell.has_method("hide_toast"):
			shell.call("hide_toast")      # 上一枚的提示（「觉醒 3/4 龙卷」）别挂到这一枚上
	if animate:
		_card.call("flip_to", id, 0.36)
	else:
		_card.call("set_card", id)
	var e := Defs.entry(id)
	var t := int(e.get("tier", 0))
	var tc := Defs.tier_col(t)
	_nm.text = str(e.get("name", ""))
	_nm.add_theme_color_override("font_color", tc.lerp(Color.WHITE, 0.55) if Store.is_owned(id) else UI.TEXT_DIM)
	for c in _tier_tag.get_children():
		c.queue_free()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(tc.darkened(0.35), 0.95)
	s.border_color = tc.lightened(0.2)
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.content_margin_left = 14.0
	s.content_margin_right = 14.0
	s.content_margin_top = 2.0
	s.content_margin_bottom = 4.0
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 1
	s.shadow_offset = Vector2(0, 3)
	_tier_tag.add_theme_stylebox_override("panel", s)
	if UI.no_draw(t):
		UI.apex_chip(_tier_tag)      # 帝阶：墨青底 + 霜白边（本阶色近白，压暗了托不住字）
	_tier_tag.add_child(UI.label(Defs.tier_name(t), 24, Color(1, 0.98, 0.92), true))
	_sync_cnt(false)
	_place_tag.call_deferred()
	_cost_ic.texture = Defs.shard_icon(t)      # §十八：本阶碎片
	_update_btn()
	_roll_to_store(0.45 if animate else 0.0)
	_focus()
	var nav := _nav_ids()
	_arrow_l.visible = nav.find(id) > 0
	_arrow_r.visible = nav.find(id) < nav.size() - 1


func _focus() -> void:
	if shell == null:
		return
	var t := Defs.tier_of(_id)
	var col := Defs.tier_col(t)
	if not Store.is_owned(_id):
		col = col.lerp(Color(0.5, 0.5, 0.55), 0.6)
	shell.set_focus(_cc, col, 0.5 if t >= 3 and Store.is_owned(_id) else 0.0, 640.0 * _gs)


## 环上的数（Lv / 这一级的进度 / 伤害加成）滚到存档里的值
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
	var t := MetaKit.tween(self)
	t.set_parallel(true)
	t.tween_method(func(v: float) -> void: _lv_d = v, _lv_d, lv, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: _frac_d = v, _frac_d, fr, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_method(func(v: float) -> void: _dmg_d = v, _dmg_d, dm, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _update_btn() -> void:
	var t := Defs.tier_of(_id)
	var c := int(Defs.SYNTH_COST[clampi(t, 0, Defs.TIERS.size() - 1)])
	var have := Store.shards(clampi(t, 0, Defs.TIERS.size() - 1))      # §十八：花本阶碎片
	_cost_lab.text = "%d/%d" % [have, c]
	_cost_lab.add_theme_color_override("font_color", Color(1, 0.97, 0.9) if have >= c else Color(1.0, 0.55, 0.5))
	_btn.disabled = false      # 不够也能点：点了说碎片哪里掉
	UI.style_btn(_btn, "red" if have >= c else "slate")
	for sk: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := (_btn.get_theme_stylebox(sk) as StyleBoxFlat).duplicate() as StyleBoxFlat
		sb.content_margin_left = 30.0      # 字靠左（右边是碎片数）；换了样式要重新垫一下
		_btn.add_theme_stylebox_override(sk, sb)
	var cost := _cost_lab.get_parent() as Control
	cost.modulate.a = 1.0 if have >= c else 0.75
	if is_inside_tree():
		cost.size = cost.get_combined_minimum_size()
		cost.position = Vector2(_btn.size.x - cost.size.x - 22.0, (_btn.size.y - cost.size.y) * 0.5 - 2.0)


# ====================================================================
# 碎片合成一份
# ====================================================================

func synth() -> void:
	if _busy:
		return
	var r := Store.synth(_id)
	if not bool(r.get("ok", false)):
		if shell != null:
			var t0 := Defs.tier_of(_id)
			var short := Store.shards(t0) < int(Defs.SYNTH_COST[t0])
			shell.warn(str(r.get("err", "")) + ("\n" + UI.shard_src(t0) if short else ""))
		MetaKit.pop(_btn, 1.05)
		return
	_busy = true
	var tier := int(r["tier"])
	var tc := Defs.tier_col(tier)
	var outcome := str(r["outcome"])
	var cp: Vector2 = shell.to_ui(self, _cc) if shell != null else _cc
	if shell != null:
		shell.refresh_top(true)
		# 碎片从顶上的数量牌飞进卡里
		var from: Vector2 = shell.counter_pos("s%d" % tier)      # §十八：从本阶那个数飞出来
		for i in 6:
			var tx: Texture2D = _cost_ic.texture
			get_tree().create_timer(0.04 * float(i), true, false, true).timeout.connect(func() -> void:
				shell.call("fly_tex", tx, from, cp + Vector2(randf_range(-40, 40), randf_range(-60, 60))))
	_card.call("kick_glow", 1.0)
	var t := MetaKit.tween(self)
	t.tween_interval(0.34)
	t.tween_callback(func() -> void:
		if outcome == "new":
			_card.call("reveal", 0.55)
			if shell != null:
				shell.sfx("reveal_%d" % tier, -2.0)
				shell.flash(tc, 0.28)
				shell.burst(cp, tc.lerp(Color.WHITE, 0.3), 48, 900.0)
				shell.burst(cp, tc, 18, 300.0, "glow", 56.0)
				shell.shake(0.6)
				shell.ok("得到 %s" % Defs.name_of(_id))
		elif outcome == "awaken":
			var i := clampi(int(r["aw"]) - 1, 0, 3)
			_orb_kick[i] = 1.0
			_ring_kick = 1.0
			_card.call("sync_store")
			_card.call("pop", 1.16)
			_card.call("kick_glow", 2.0)
			if shell != null:
				var op: Vector2 = shell.to_ui(self, _orb_pos(i))
				shell.sfx("awaken", -2.0)
				shell.burst(op, tc.lerp(Color.WHITE, 0.4), 40, 820.0)
				shell.burst(op, tc, 12, 260.0, "glow", 50.0)
				shell.burst(cp, tc.lerp(Color.WHITE, 0.5), 22, 600.0)
				shell.flash(tc, 0.22)
				shell.shake(0.55)
				var row := Defs.skill_row(_id, i)
				shell.ok("觉醒 %d/4  %s" % [int(r["aw"]), str(row["awake_name"]) if bool(row["open"]) and str(row["awake_name"]) != "" else ""])
		else:
			_card.call("sync_store")      # 卡角「×N」跳一下
			_card.call("pop", 1.1)
			if shell != null:
				shell.sfx("card_flip", -3.0, 0.9)
				shell.burst(cp, tc.lerp(Color.WHITE, 0.5), 16, 420.0)
				shell.ok("灵丹 +1 份（共 %d 份）" % int(r.get("cnt", r.get("spare", 0))))      # 2026-11-27 消耗品：原「余份 +1」
		_nm.add_theme_color_override("font_color", tc.lerp(Color.WHITE, 0.55))
		_roll_to_store(0.6)
		_update_btn()
		_sync_cnt(true)      # 2026-11-27 消耗品：份数 +1（小牌数字滚上去；吃光了的「去启灵」收起）
		_focus()
		MetaKit.pop(_btn, 1.08))
	t.tween_interval(0.5)
	t.tween_callback(func() -> void: _busy = false)


# ====================================================================
# 每帧 / 画
# ====================================================================

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	for i in 4:
		_orb_kick[i] = maxf(float(_orb_kick[i]) - dt * 1.4, 0.0)
	_ring_kick = maxf(_ring_kick - dt * 1.6, 0.0)
	_ring.queue_redraw()
	(get_node("Front") as Control).queue_redraw()
	_track.queue_redraw()
	_dmg.queue_redraw()


func _orb_pos(i: int) -> Vector2:
	return _cc + Vector2.from_angle(deg_to_rad(float(ORB_A[i]))) * RING_R * _gs


## 环（压在卡后面）：星盘淡影慢慢转 + 底圈 + 外圈三十格刻度 + 这一级的经验弧
func _draw_ring() -> void:
	var c := _ring.size * 0.5
	var r := RING_R * _gs
	var tc := Defs.tier_col(Defs.tier_of(_id))
	var owned := Store.is_owned(_id)
	var astro := UiStyle.tex("meta_ring")
	if astro != null:
		var s := r * 2.5
		_ring.draw_set_transform(c, _t * 0.06, Vector2.ONE)
		_ring.draw_texture_rect(astro, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(tc.lerp(Color.WHITE, 0.4), 0.13))
		_ring.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_ring.draw_arc(c, r, 0.0, TAU, 128, Color(0, 0, 0, 0.55), 22.0 * _gs, true)
	_ring.draw_arc(c, r, 0.0, TAU, 128, Color(1, 1, 1, 0.08), 16.0 * _gs, true)
	# 外圈刻度：Lv1..30，到了的亮
	var lv := int(floor(_lv_d + 0.001))
	for i in Defs.MAX_LV:
		var a := -PI * 0.5 + TAU * (float(i) + 0.5) / float(Defs.MAX_LV)
		var on := i < lv
		var big := (i + 1) % 5 == 0
		var p0 := c + Vector2.from_angle(a) * (r + 18.0 * _gs)
		var p1 := c + Vector2.from_angle(a) * (r + (34.0 if big else 27.0) * _gs)
		_ring.draw_line(p0, p1, Color(tc.lerp(Color.WHITE, 0.35), 0.95) if on else Color(1, 1, 1, 0.16), (4.0 if big else 3.0) * _gs, true)
	# 这一级的经验弧（从正上方顺时针）
	if owned and _frac_d > 0.002:
		var a1 := -PI * 0.5 + TAU * _frac_d
		var w := (14.0 + 6.0 * _ring_kick) * _gs
		_ring.draw_arc(c, r, -PI * 0.5, a1, 96, Color(tc, 0.35), w + 10.0 * _gs, true)
		_ring.draw_arc(c, r, -PI * 0.5, a1, 96, tc.lerp(Color.WHITE, 0.2 + 0.4 * _ring_kick), w, true)
		_ring.draw_arc(c, r - 3.0 * _gs, -PI * 0.5, a1, 96, Color(1, 1, 1, 0.45), 2.5 * _gs, true)
		var hp := c + Vector2.from_angle(a1) * r
		_ring.draw_circle(hp, (11.0 + 2.0 * sin(_t * 5.0)) * _gs, tc.lerp(Color.WHITE, 0.6), true, -1.0, true)
	if _ring_kick > 0.0:
		_ring.draw_arc(c, r * (1.0 + (1.0 - _ring_kick) * 0.35), 0.0, TAU, 96, Color(tc.lerp(Color.WHITE, 0.5), _ring_kick * 0.8), 8.0 * _gs * _ring_kick, true)


## 压在卡前面的：四颗觉醒珠 + 底下的 Lv 章 + 经验数
func _draw_front(cv: Control) -> void:
	var c := cv.size * 0.5
	var r := RING_R * _gs
	var tc := Defs.tier_col(Defs.tier_of(_id))
	var owned := Store.is_owned(_id)
	var awn := Store.aw(_id) if owned else 0
	var bf := UiStyle.brush()
	var f := UiStyle.kai()
	var ink := Color(0.02, 0.02, 0.03, 0.92)
	for i in 4:
		var p := c + Vector2.from_angle(deg_to_rad(float(ORB_A[i]))) * r
		var lit := i < awn
		var k := float(_orb_kick[i])
		var orr := (30.0 + 14.0 * k) * _gs
		cv.draw_circle(p + Vector2(0, 5) * _gs, orr + 3.0, Color(0, 0, 0, 0.5), true, -1.0, true)
		if lit:
			cv.draw_circle(p, orr * (1.7 + 0.12 * sin(_t * 3.0 + float(i))), Color(tc, 0.18), true, -1.0, true)
			cv.draw_circle(p, orr, tc.darkened(0.2), true, -1.0, true)
			cv.draw_circle(p - Vector2(orr, orr) * 0.25, orr * 0.55, Color(tc.lerp(Color.WHITE, 0.6), 0.75), true, -1.0, true)
			cv.draw_arc(p, orr, 0.0, TAU, 40, tc.lerp(Color.WHITE, 0.5), 3.0 * _gs, true)
		else:
			cv.draw_circle(p, orr, Color(0.07, 0.065, 0.085, 0.95), true, -1.0, true)
			cv.draw_arc(p, orr, 0.0, TAU, 40, Color(1, 1, 1, 0.22), 2.5 * _gs, true)
		if k > 0.0:
			cv.draw_arc(p, orr * (1.0 + (1.0 - k) * 2.2), 0.0, TAU, 48, Color(tc.lerp(Color.WHITE, 0.6), k), 6.0 * k * _gs, true)
		var g := str(["一", "二", "三", "四"][i])      # 未开放的传承没有键字：写第几个
		var gl := Store.skill_glyph(_id, i) if owned else Defs.skill_glyph(_id, i)
		if gl != "" and gl != "？":
			g = gl
		var fs := 30 if _gs > 0.8 else 26
		var gs := bf.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var gp := p + Vector2(-gs.x * 0.5, bf.get_ascent(fs) - bf.get_height(fs) * 0.5)
		cv.draw_string_outline(bf, gp, g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, ink)
		cv.draw_string(bf, gp, g, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.98, 0.9) if lit else Color(1, 1, 1, 0.3))
	# Lv 章（环底）
	var bp := c + Vector2(0, r)
	var br := 56.0 * _gs
	cv.draw_circle(bp + Vector2(0, 6) * _gs, br + 2.0, Color(0, 0, 0, 0.55), true, -1.0, true)
	cv.draw_circle(bp, br, Color(0.09, 0.085, 0.11), true, -1.0, true)
	cv.draw_circle(bp, br - 6.0 * _gs, tc.darkened(0.55) if owned else Color(0.13, 0.13, 0.15), true, -1.0, true)
	cv.draw_arc(bp, br, 0.0, TAU, 48, UI.GOLD if owned else Color(1, 1, 1, 0.25), 3.0 * _gs, true)
	var lvs := str(int(roundf(_lv_d))) if owned else "未得"
	var fs2 := (44 if _gs > 0.8 else 36) if owned else (28 if _gs > 0.8 else 24)
	var ls := f.get_string_size(lvs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2)
	var lp := bp + Vector2(-ls.x * 0.5, f.get_ascent(fs2) - f.get_height(fs2) * 0.5 + 6.0 * _gs)
	cv.draw_string_outline(f, lp, lvs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, 6, ink)
	cv.draw_string(f, lp, lvs, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, UI.GOLD.lightened(0.3) if owned else UI.TEXT_DIM)
	var tag := "Lv"
	var tfs := 22
	var tsz := f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs)
	if owned:
		cv.draw_string(f, bp + Vector2(-tsz.x * 0.5, -br * 0.42), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Color(UI.GOLD, 0.8))
	# 经验数
	if owned:
		var lv := Store.lv(_id)
		var xs := "圆满" if lv >= Defs.MAX_LV else "%d / %d" % [int(roundf(_frac_d * float(Defs.xp_need(lv)))), Defs.xp_need(lv)]
		var xfs := 24 if _gs > 0.8 else 22
		var xsz := f.get_string_size(xs, HORIZONTAL_ALIGNMENT_LEFT, -1, xfs)
		var xp := bp + Vector2(-xsz.x * 0.5, br + 30.0 * _gs)
		cv.draw_string_outline(f, xp, xs, HORIZONTAL_ALIGNMENT_LEFT, -1, xfs, 5, ink)
		cv.draw_string(f, xp, xs, HORIZONTAL_ALIGNMENT_LEFT, -1, xfs, Color(1, 0.95, 0.85, 0.85))


## 解锁路线上的七个节点：四个技能按这一枚的解锁等级（def 的 unlock 可覆盖）+ 三个里程碑，按等级排
func _nodes() -> Array:
	var out: Array = []
	for i in 4:
		out.append([Store.unlock_lv(_id, i), "skill", i])
	out.append_array(MILES)
	out.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]):
			return int(a[0]) < int(b[0])
		return str(a[1]) == "skill" and str(b[1]) != "skill")
	return out


## 右边那条竖路线：四个技能解锁 → Lv20 / 25 / 30 里程碑；到了的节点亮，线按当前等级填到哪
func _draw_track() -> void:
	var sz := _track.size
	var nodes := _nodes()
	var n := nodes.size()
	var step := minf(sz.y / float(n), TRACK_STEP)
	var x := 30.0
	var tc := Defs.tier_col(Defs.tier_of(_id))
	var owned := Store.is_owned(_id)
	var lv := _lv_d if owned else 0.0
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	var ink := Color(0.02, 0.02, 0.03, 0.9)
	var y0 := step * 0.5
	var y1 := step * (float(n) - 0.5)
	_track.draw_line(Vector2(x, y0), Vector2(x, y1), Color(0, 0, 0, 0.6), 10.0, true)
	_track.draw_line(Vector2(x, y0), Vector2(x, y1), Color(1, 1, 1, 0.1), 5.0, true)
	# 填到哪：在相邻两个节点的等级之间按比例插
	var fill := y0
	for i in n - 1:
		var a := float(nodes[i][0])
		var b := float(nodes[i + 1][0])
		if lv >= b:
			fill = step * (float(i + 1) + 0.5)
		elif lv >= a:
			fill = step * (float(i) + 0.5) + step * (lv - a) / (b - a)
			break
	if owned and fill > y0:
		_track.draw_line(Vector2(x, y0), Vector2(x, fill), tc.lerp(Color.WHITE, 0.15), 6.0, true)
	var d_open := Defs.playable(_id)
	for i in n:
		var nd: Array = nodes[i]
		var y := step * (float(i) + 0.5)
		var p := Vector2(x, y)
		var on := owned and lv >= float(nd[0]) - 0.001
		var is_skill := str(nd[1]) == "skill"
		if is_skill:
			_track.draw_circle(p + Vector2(0, 3), 21.0, Color(0, 0, 0, 0.5), true, -1.0, true)
			_track.draw_circle(p, 20.0, tc.darkened(0.45) if on else Color(0.1, 0.095, 0.12), true, -1.0, true)
			_track.draw_arc(p, 19.0, 0.0, TAU, 32, tc.lerp(Color.WHITE, 0.3) if on else Color(1, 1, 1, 0.2), 2.5, true)
			var g := Store.skill_glyph(_id, int(nd[2])) if owned else Defs.skill_glyph(_id, int(nd[2]))
			if not d_open:
				_lock_glyph(p, Color(1, 1, 1, 0.42))      # fix2：没开放的传承 = 一把小锁（以前是空着的「？」）
			else:
				if g == "":
					g = "？"
				var gs := bf.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
				_track.draw_string(bf, p + Vector2(-gs.x * 0.5, bf.get_ascent(24) - bf.get_height(24) * 0.5), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
						Color(1, 0.97, 0.9) if on else Color(1, 1, 1, 0.3))
		else:
			var dia := PackedVector2Array([p + Vector2(0, -15), p + Vector2(15, 0), p + Vector2(0, 15), p + Vector2(-15, 0)])
			if on:
				_track.draw_circle(p, 22.0 + 2.0 * sin(_t * 3.0 + float(i)), Color(UI.GOLD, 0.2), true, -1.0, true)
			_track.draw_colored_polygon(dia, UI.GOLD if on else Color(0.1, 0.095, 0.12))
			var loop := dia.duplicate()
			loop.append(dia[0])
			_track.draw_polyline(loop, UI.GOLD.lightened(0.3) if on else Color(1, 1, 1, 0.22), 2.0, true)
		# Lv + 名字
		var lvt := "Lv%d" % int(nd[0])
		var lcol := UI.GOLD.lightened(0.2) if on else Color(0.86, 0.84, 0.8, 0.92)
		var ly := y + f.get_ascent(24) - f.get_height(24) * 0.5
		_track.draw_string_outline(f, Vector2(x + 36.0, ly), lvt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, ink)
		_track.draw_string(f, Vector2(x + 36.0, ly), lvt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, lcol)
		var nm := ""
		if is_skill:
			var row := Defs.skill_row(_id, int(nd[2]))
			nm = str(row["name"]) if d_open else ("传承未启 · 技能待参悟" if int(nd[2]) == 0 else "待参悟")
			if d_open and owned and Store.skill_awakened(_id, int(nd[2])) and str(row["awake_name"]) != "":
				nm = str(row["awake_name"])
		else:
			nm = str(Defs.MILESTONES[int(nd[2])][1])
		var ncol := UI.TEXT if on else Color(0.86, 0.84, 0.8, 0.95)
		if is_skill and not d_open:
			ncol = Color(0.7, 0.68, 0.74, 0.8)
		if is_skill and owned and Store.skill_awakened(_id, int(nd[2])):
			ncol = tc.lerp(Color.WHITE, 0.45)
		var nfs := 26 if is_skill else 24
		var ny := y + f.get_ascent(nfs) - f.get_height(nfs) * 0.5
		_track.draw_string_outline(f, Vector2(x + 106.0, ny), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, 5, ink)
		_track.draw_string(f, Vector2(x + 106.0, ny), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, ncol)
		if is_skill and owned and Store.skill_awakened(_id, int(nd[2])):
			var aws := "觉"
			var ax := x + 106.0 + f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x + 16.0
			_track.draw_circle(Vector2(ax + 12.0, y), 15.0, tc.darkened(0.1), true, -1.0, true)
			var asz := bf.get_string_size(aws, HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
			_track.draw_string(bf, Vector2(ax + 12.0 - asz.x * 0.5, y + bf.get_ascent(21) - bf.get_height(21) * 0.5), aws, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(0.08, 0.05, 0.02))


## 路线上没开放的技能节点：一把小锁（锁梁 + 锁身）
func _lock_glyph(p: Vector2, col: Color) -> void:
	_track.draw_arc(p + Vector2(0, -2.5), 5.5, PI, TAU, 16, col, 2.6, true)
	_track.draw_rect(Rect2(p + Vector2(-8.0, -1.5), Vector2(16.0, 11.5)), col, true)
	_track.draw_circle(p + Vector2(0, 3.8), 1.8, Color(0.1, 0.095, 0.12), true, -1.0, true)


## 伤害加成（大字，数字滚动）+ 斗法里封顶多少。没得的（fix2）：不摆「+0%」，改写一行怎么得到
func _draw_dmg() -> void:
	var f := UiStyle.kai()
	var owned := Store.is_owned(_id)
	var tc := Defs.tier_col(Defs.tier_of(_id))
	var ink := Color(0.02, 0.02, 0.03, 0.9)
	var r := Rect2(Vector2.ZERO, _dmg.size)
	_dmg.draw_style_box(UI.box(Color(0.05, 0.045, 0.06, 0.62), 16.0), r)
	if not owned:
		var hs := "尚未得到 · %s可得" % UI.get_hint(Defs.tier_of(_id))
		var hw := f.get_string_size(hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var hp := Vector2((r.size.x - hw) * 0.5, r.size.y * 0.5 + f.get_ascent(24) - f.get_height(24) * 0.5)
		_dmg.draw_string_outline(f, hp, hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, ink)
		_dmg.draw_string(f, hp, hs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(tc.lerp(Color.WHITE, 0.55), 0.9))
		return
	_dmg.draw_string(f, Vector2(22, r.size.y * 0.5 + f.get_ascent(24) - f.get_height(24) * 0.5), "伤害", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.9, 0.88, 0.84, 0.95))
	var v := "+%d%%" % int(roundf(_dmg_d))
	_dmg.draw_string_outline(f, Vector2(92, r.size.y * 0.5 + f.get_ascent(44) - f.get_height(44) * 0.5), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, 6, ink)
	_dmg.draw_string(f, Vector2(92, r.size.y * 0.5 + f.get_ascent(44) - f.get_height(44) * 0.5), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 44,
			tc.lerp(Color.WHITE, 0.5) if owned else UI.TEXT_DIM)
	if _btn_get != null and _btn_get.visible:
		return      # 份数吃光了：右边是「去启灵」，斗法那几个字让位
	var pv := minf(_dmg_d, Defs.PVP_DMG_CAP * 100.0)
	var ps := "斗法 +%d%%" % int(roundf(pv))
	var pss := f.get_string_size(ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	var pp := Vector2(r.size.x - 22 - pss.x, r.size.y * 0.5 + f.get_ascent(24) - f.get_height(24) * 0.5)
	_dmg.draw_string_outline(f, pp, ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, ink)
	_dmg.draw_string(f, pp, ps, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.9, 0.88, 0.84, 0.95))


# ====================================================================
# 左右划换一枚
# ====================================================================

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
	if e.is_action_pressed("ui_left"):
		step(-1)
	elif e.is_action_pressed("ui_right"):
		step(1)
	else:
		return
	get_viewport().set_input_as_handled()
