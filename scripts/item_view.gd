extends RefCounted
## 物品格子（局内背包 raid_hud.gd、洞府 abode_ui.gd 共用）。
## 2026-12-08「晴空漫画」换风格（_tasks/vivid/STYLE.md）：
## tile：手机上用的方格 —— 背包 / 洞府都是全屏打开的「亮」面板，格子换成 vk_meta.gd 的 Tile（白卡 + 顶上一抹品阶淡色 + 底边品阶色条，
##   大图标 + 墨色名字，右上切角；选中 = 粗墨边 + 粉色错位硬影 + 右下黄绿三角，选中那一下弹一下；古宝 / 通天灵宝隔一会儿扫一道光）。
##   接口不变：corner = 右上角的小签（叠了几件「×12」/ 灵材「2格」，空着时法宝写品阶）；note = 名字下面一行粉字（坊市的价钱）；it 为空 = 空格子（虚线框 + empty_text）。
## card：大世界里的拾取小卡片（12-08 晚用户要白底黑字）：不透明白卡 + 墨边 + 实色墨投影、左边品阶色条，图标垫在品阶淡色方片上，墨字名字 + 品阶实心签，
##   从右边滑进来（带回弹，一张张错开）；悬停投影变粉、按下卡面沉进投影；古宝 / 通天灵宝隔一会儿扫一道光。点一下就拾取。全部硬边、不缩放（见 LootCard）。
## slot：老的横条格子（现在没人用了，留着备查；换成亮色样式）。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const UiStyle := preload("res://scripts/vivid/vk_style.gd")
const VKMeta := preload("res://scripts/vivid/vk_meta.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const Prog := preload("res://scripts/progression.gd")    # 2026-11-23：灵石 / 价值也走统一的短写（short_num）


static func _ink(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	return l


static func _icon_of(it: Dictionary) -> Texture2D:
	var t := UiStyle.icon(Items.icon_name(it))
	if t == null:
		t = UiStyle.icon(str(it.get("kind", "")))
	if t == null:
		t = UiStyle.icon("pouch")
	return t


## it 为空 = 空格子（disabled）。size 是格子的最小尺寸；price >= 0 时右下角写价钱（老格子，没人用了）
static func slot(it: Dictionary, size: Vector2, selected := false, price := -1, empty_text := "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", UiStyle.slot(it.is_empty(), selected))
	b.add_theme_stylebox_override("hover", UiStyle.slot(false, true))
	b.add_theme_stylebox_override("pressed", UiStyle.slot(false, true))
	b.add_theme_stylebox_override("disabled", UiStyle.slot(true))
	if selected:
		b.add_theme_stylebox_override("normal", UiStyle.outline(UiStyle.CINNABAR))
		b.add_theme_stylebox_override("hover", UiStyle.outline(UiStyle.CINNABAR))
	if it.is_empty():
		b.disabled = true
		if empty_text != "":
			var e := _ink(empty_text, 15, Color(UiStyle.TEXT_SOFT, 0.55))
			e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			e.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			e.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			b.add_child(e)
		return b
	var h := size.y
	var ic_s := minf(h - 20.0, 64.0)
	var tier := int(it.get("tier", 0))
	var col := UiStyle.on_paper(VK.q_col(tier))
	var ic := TextureRect.new()
	ic.texture = _icon_of(it)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2(8.0, (h - ic_s) * 0.5)
	ic.size = Vector2(ic_s, ic_s)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var x0 := ic_s + 14.0
	var w := size.x - x0 - 8.0
	var fs := 19 if h >= 80.0 else 17
	var nm := _ink(str(it.get("name", "")), fs, UiStyle.TEXT_INK)
	nm.position = Vector2(x0, h * 0.5 - fs - 4.0)
	nm.size = Vector2(w, fs + 6)
	b.add_child(nm)
	var narrow := size.x < 200.0
	if narrow:
		nm.add_theme_color_override("font_color", col)
	else:
		var tl := _ink(Items.tier_word(it), 15, col)
		tl.position = Vector2(x0, h * 0.5 + 4.0)
		tl.size = Vector2(56.0, 20.0)
		b.add_child(tl)
	var extra := _ink(("%s 灵石" % Prog.short_num(price)) if price >= 0 else Items.badge(it), 15, UiStyle.CINNABAR if price >= 0 else UiStyle.TEXT_SOFT)
	extra.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if narrow else HORIZONTAL_ALIGNMENT_RIGHT
	extra.position = Vector2(x0 if narrow else x0 + 40.0, h * 0.5 + 4.0)
	extra.size = Vector2(w if narrow else maxf(w - 40.0, 20.0), 20.0)
	b.add_child(extra)
	return b


## 手机上用的方格（2026-11-23 用户：仓库「展示的信息太多了，导致也有点看不清」→ 只有大图标 + 一行名字；品阶、效果、价值点中了在详情里看）。
## 2026-12-08 起画法交给 vk_meta.gd 的 Tile（白卡淡彩品阶卡）；参数不变。返回的是 Button（pressed 照常连）
static func tile(it: Dictionary, size: Vector2, selected := false, corner := "", note := "", empty_text := "") -> Button:
	var t: Button = VKMeta.Tile.new()
	t.set("item", it)
	t.set("corner", corner)
	t.set("note", note)
	t.set("note_col", VK.PINK)
	t.set("empty_text", empty_text)
	t.custom_minimum_size = size
	t.size = size
	if it.is_empty():
		t.disabled = true
	elif selected:
		# 选中的那张进树以后再「选上」：粉色错位硬影弹一下（面板每次选中都整批重建，直接给 selected 就没有这一下了）
		t.ready.connect(func() -> void: t.call("set_selected", true), CONNECT_ONE_SHOT)
	return t


## 拾取小卡片（大世界右侧那一列；白底墨字）。key 非空时右上角一枚黄绿小签（键盘 T 拾取最上面那张）；
## delay = 进场错开（一列卡片一张张滑进来）
static func card(it: Dictionary, size: Vector2, key := "", delay := 0.0) -> Button:
	var b := LootCard.new()
	b.setup(it, size, key, delay)
	return b


## 选中物品的说明：名字 · 品阶 · 种类 —— 一句话效果 —— 价值
static func detail_text(it: Dictionary) -> String:
	if it.is_empty():
		return ""
	return "%s · %s%s　%s　值 %s 灵石" % [str(it.get("name", "")), Items.tier_word(it),
			str(Items.KIND_NAMES.get(str(it.get("kind", "")), "")), Items.desc(it), Prog.short_num(float(it.get("value", 0)))]


# ====================================================================
# 拾取卡片（12-08 晚改亮：白底墨字）
# ====================================================================
## 2026-12-08 晚用户看局内截图：「资源小卡片的样式不好，做成白底黑字，现在渲染看起来有毛边抗锯齿的感觉，优化一下」。
## 原来是半透明深色斜卡 + 一圈 1.5 像素半透明白边 + 每块多边形外面再描一道 1 像素的抗锯齿线：半透明深底叠在 3D 画面上本来就发糊，
## 细软边又是一圈虚的，看起来就是「毛边」。现在：
##   · 不透明白卡 VK.PAPER + 2 像素墨边 + 实色墨投影（错开 4,5，像贴纸），右上角切一刀（STYLE.md 亮色卡片）；
##   · 所有块都是不带抗锯齿描线的硬边多边形；卡身是横平竖直的矩形，顶点全落在整像素上（进场滑动停下时 _off 精确回 0，名字 Label 的 x 取整）；
##   · 不用 Control.scale（字按原字号栅格化后再拉伸一定糊）：进场只挪位置、按下只往投影那边沉；
##   · 字：名字墨色粗黑体，品阶实心签（浅色签配墨字、深色签配白字），价值 / 加成次要灰；
##   · 左边一道品阶色条，图标垫一块品阶淡色方片（底边一道品阶色）；悬停投影变粉、按下卡面沉进投影；古宝 / 通天灵宝隔一会儿扫一道品阶淡色斜光。
class LootCard:
	extends Button
	const SO := Vector2(4.0, 5.0)      # 投影错开多少（按下去卡面往这边沉）
	const BORDER := 2.0
	const STRIPE := 6.0
	const CUT := 12.0
	var item := {}
	var key := ""
	var delay := 0.0
	var _tex: Texture2D = null
	var _name: Label = null
	var _nx := 0.0
	var _tier := 0
	var _qc := Color.WHITE
	var _sub := ""
	var _tw := ""
	var _big := false
	var _t := 0.0
	var _last := 0
	var _off := 0.0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(k, StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(_on_down)
		button_up.connect(_on_up)

	func setup(it: Dictionary, sz: Vector2, k: String, d: float) -> void:
		item = it
		key = k
		delay = d
		custom_minimum_size = sz
		size = sz
		_tier = clampi(int(it.get("tier", 0)), 0, 4)
		_qc = VK.q_col(_tier)
		_tex = ItemViewIcon.of(it)
		_big = sz.y >= 80.0
		_tw = Items.tier_word(it)
		_sub = Items.badge(it)
		var ch := _card_h()
		_nx = roundf(BORDER + STRIPE + 7.0 + _plate_s() + 10.0)
		_name = Label.new()
		_name.text = str(it.get("name", ""))
		_name.add_theme_font_override("font", VK.body())
		_name.add_theme_font_size_override("font_size", 21 if _big else 18)
		_name.add_theme_color_override("font_color", VK.INK)
		_name.add_theme_constant_override("line_spacing", -4)
		_name.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY      # 中文没有空格，按字折行
		_name.max_lines_visible = 2
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name.position = Vector2(_nx, 4.0)
		_name.size = Vector2(roundf(sz.x - SO.x - _nx - (26.0 if key != "" else 8.0)), roundf(ch - _chip_h() - 14.0))
		add_child(_name)
		modulate.a = 0.0
		set_process(true)

	## 卡身高度（底下让出投影）
	func _card_h() -> float:
		return size.y - SO.y

	func _ic_s() -> float:
		return minf(_card_h() - 24.0, 56.0 if _big else 44.0)

	func _plate_s() -> float:
		return _ic_s() + 8.0

	func _chip_h() -> float:
		return 22.0 if _big else 19.0

	## 按下：卡面往投影那边沉（只挪位置，不缩放）
	func _sink() -> Vector2:
		var mode := get_draw_mode()
		return Vector2(3.0, 4.0) if mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED else Vector2.ZERO

	func _on_down() -> void:
		if _name != null:
			_name.position = Vector2(_nx + _off, 4.0) + _sink()
		queue_redraw()

	func _on_up() -> void:
		if _name != null:
			_name.position = Vector2(_nx + _off, 4.0)
		queue_redraw()

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
		_last = us
		_t += dt
		var lt := _t - delay
		var e := clampf(lt / 0.34, 0.0, 1.0)
		# 进场：从右边 70 像素外滑进来带回弹；e = 1 时 out_back 精确等于 1，_off 精确回 0（停在整像素上）
		_off = 0.0 if e >= 1.0 else roundf(70.0 * (1.0 - HK.out_back(e)))
		modulate.a = clampf(lt / 0.1, 0.0, 1.0)
		if _name != null:
			_name.position = Vector2(_nx + _off, 4.0) + _sink()
		var entering := lt < 0.36
		# 古宝 / 通天灵宝：每 2.6 秒扫一道光（扫的那 0.6 秒重画）；别的进场完就停
		if _tier >= 3:
			if entering or fmod(maxf(lt, 0.0), 2.6) < 0.62:
				queue_redraw()
		elif not entering:
			set_process(false)
			queue_redraw()
		if entering:
			queue_redraw()

	func _draw() -> void:
		var mode := get_draw_mode()
		var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var sk := _sink()
		var ch := _card_h()
		var base := Rect2(Vector2(_off, 0.0), Vector2(size.x - SO.x, ch))
		# 投影：实色墨（悬停 / 按下变粉），不动；卡面按下时往它那边沉
		VK.fill(self, VK.cut(Rect2(base.position + SO, base.size), 0.0, CUT, 0.0, 0.0), VK.PINK if hot else VK.INK, false)
		var r := Rect2(base.position + sk, base.size)
		var outer := VK.cut(r, 0.0, CUT, 0.0, 0.0)
		var inner_r := r.grow(-BORDER)
		var inner := VK.cut(inner_r, 0.0, CUT - BORDER * 0.6, 0.0, 0.0)
		VK.fill(self, outer, VK.INK, false)
		VK.fill(self, inner, VK.PAPER, false)
		# 扫光（古宝 / 通天灵宝）：一道品阶淡色斜带扫过卡面
		if _tier >= 3:
			var ph := fmod(maxf(_t - delay, 0.0), 2.6) / 0.6
			if ph < 1.0:
				var sx := lerpf(-ch, size.x + ch * 0.3, ph)
				var g := PackedVector2Array([Vector2(sx, r.end.y), Vector2(sx + 22.0, r.end.y), Vector2(sx + 22.0 + ch * 0.5, r.position.y), Vector2(sx + ch * 0.5, r.position.y)])
				VK.fill_clip(self, g, inner, VK.q_soft(_tier))
		# 左边品阶色条
		draw_rect(Rect2(inner_r.position, Vector2(STRIPE, inner_r.size.y)), _qc)
		# 图标垫一块品阶淡色方片，底边一道品阶色
		var ps := _plate_s()
		var plate := Rect2(Vector2(inner_r.position.x + STRIPE + 7.0, r.position.y + roundf((ch - ps) * 0.5)), Vector2(ps, ps))
		draw_rect(plate, VK.q_soft(_tier))
		draw_rect(Rect2(Vector2(plate.position.x, plate.end.y - 4.0), Vector2(ps, 4.0)), _qc)
		if _tex != null:
			var ic_s := _ic_s()
			draw_texture_rect(_tex, Rect2(plate.position + Vector2(4.0, 3.0), Vector2(ic_s, ic_s)), false)
		# 底下：品阶实心签 + 一行次要灰字（法宝的加成 / 价值）
		var chh := _chip_h()
		var cy := r.position.y + ch - chh - 7.0
		var x := _nx + r.position.x
		var cfs := 15 if _big else 13
		if _tw != "":
			var tf := VK.title()
			var cw := roundf(VK.text_w(tf, _tw, cfs) + chh * VK.SKEW * 2.0 + 14.0)
			var cr := Rect2(Vector2(x, cy), Vector2(cw, chh))
			VK.fill(self, VK.para(cr), _qc, false)
			VK.text(self, tf, _tw, cr.get_center().x, cr.get_center().y, cfs, VK.INK if _qc.get_luminance() > 0.55 else VK.WHITE, 1)
			x += cw + 7.0
		var room := r.end.x - BORDER - 6.0 - x
		if room > 20.0 and _sub != "":
			var sfs := VK.fit_fs(VK.body(), _sub, cfs + 1, room, 11)
			VK.text(self, VK.body(), _sub, x, cy + chh * 0.5, sfs, VK.SOFT)
		# 键位：右上切角下面一枚黄绿小签（墨边墨字）
		if key != "":
			var kr := Rect2(Vector2(r.end.x - BORDER - 24.0, r.position.y + CUT + 2.0), Vector2(20.0, 20.0))
			draw_rect(kr, VK.INK)
			draw_rect(kr.grow(-2.0), VK.LIME)
			VK.text(self, VK.title(), key, kr.get_center().x, kr.get_center().y, 14, VK.INK, 1)


## 内部类调不到外层的静态函数：取图标的这一小段单独放一个类
class ItemViewIcon:
	static func of(it: Dictionary) -> Texture2D:
		var t := UiStyle.icon(Items.icon_name(it))
		if t == null:
			t = UiStyle.icon(str(it.get("kind", "")))
		if t == null:
			t = UiStyle.icon("pouch")
		return t
