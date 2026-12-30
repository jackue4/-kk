extends RefCounted
## 物品格子（局内背包 raid_hud.gd 用）。
## 2026-12-08「晴空漫画」换风格（_tasks/vivid/STYLE.md）：
## tile：手机上用的方格 —— 背包 / 洞府都是全屏打开的「亮」面板，格子换成 vk_meta.gd 的 Tile（白卡 + 顶上一抹品阶淡色 + 底边品阶色条，
##   大图标 + 墨色名字，右上切角；选中 = 粗墨边 + 粉色错位硬影 + 右下黄绿三角，选中那一下弹一下；古宝 / 通天灵宝隔一会儿扫一道光）。
##   接口不变：corner = 右上角的小签（叠了几件「×12」/ 灵材「2格」，空着时法宝写品阶）；note = 名字下面一行粉字（坊市的价钱）；it 为空 = 空格子（虚线框 + empty_text）。
## card：大世界里的拾取小卡片（2026-12-29 用户给参考图，换掉 12-08 的白底黑字）：近黑胶囊 + 金边，左头品质色圆片托图标，白字名字 + 一行小字，
##   从右边滑进来（带回弹，一张张错开）。点一下就拾取。细节见 LootCard。
## slot：老的横条格子（现在没人用了，留着备查；换成亮色样式）。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const UiStyle := preload("res://scripts/vivid/vk_style.gd")
const VKMeta := preload("res://scripts/vivid/vk_meta.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const Prog := preload("res://scripts/progression.gd")    # 2026-11-23：信用点 / 价值也走统一的短写（short_num）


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
	var extra := _ink(("%s 信用点" % Prog.short_num(price)) if price >= 0 else Items.badge(it), 15, UiStyle.CINNABAR if price >= 0 else UiStyle.TEXT_SOFT)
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


## 拾取小卡片（大世界右侧那一列；黑胶囊 + 金边）。key 非空时胶囊左边一颗键位圆点（键盘 T 拾取最上面那张）；
## delay = 进场错开（一列卡片一张张滑进来），< 0 = 直接在位；key_col = 左边给键位圆点留位置（电脑整列都留，触屏不留）；
## count / worth = 这一叠几件、一共值多少（一件时不用给）
static func card(it: Dictionary, size: Vector2, key := "", delay := 0.0, key_col := false, count := 1, worth := 0) -> Button:
	var b := LootCard.new()
	b.setup(it, size, key, delay, key_col or key != "", count, worth)
	return b


# ====================================================================
# 拾取卡片（2026-12-29 改：黑胶囊 + 金边）
# ====================================================================
## 2026-12-29 用户给参考图：近黑胶囊、一圈细金边，左头品质色圆片托着图标，白粗字名字，底下一行小字，键位是胶囊外面左侧的黑圆点。
## 规范 docs/10_界面设计规范.md 第 5 节「拾取卡」；样张 _tasks/vivid/loot_card_test.gd，实景 loot_card_live.gd。
##   · 每张卡一个样子（同一圈金边），品质只看圆片和第二行的品阶字；T 能捡的那张靠键位圆点认；
##   · 第二行：一件写「品阶　价值 / 主词条」，一叠写「×N　共多少信用点」（×N 和名字一样大）；放不下整行一起缩字号，不出胶囊；
##   · 悬停：面亮一档、金边提亮；按下：面暗一档（不下沉、不缩放）；
##   · 整张画在 _face 上一次提交，进场只挪 _face 的位置，不重画；史诗 / 传说进场后扫一道光，扫完就停，停着的卡不跑每帧逻辑。
class LootCard:
	extends Button
	const M := 4.0                    # 胶囊四周留的边：外面那圈暗边画在这里，滚动容器才不会裁掉
	const RIM := 2.6                  # 金边粗细
	const KEY_W := 38.0               # 键位圆点占的宽（电脑每张都留，胶囊才对得齐）
	const GOLD := VK.YELLOW
	const SLIDE := 70.0               # 从右边多远滑进来
	const IN_T := 0.34
	const SWEEP_T := 0.55
	var _face: Control = null
	var _shine: Control = null
	var _tex: Texture2D = null
	var _key := ""
	var _key_w := 0.0
	var _delay := 0.0
	var _tier := 0
	var _title := ""
	var _count := ""
	var _word := ""
	var _sub := ""
	var _t := 0.0
	var _last := 0

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(k, StyleBoxEmpty.new())
		_face = _layer(_draw_face)
		for s: Signal in [mouse_entered, mouse_exited, button_down, button_up]:
			s.connect(_face.queue_redraw)

	func _layer(draw_fn: Callable) -> Control:
		var c := Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.draw.connect(draw_fn)
		add_child(c)
		return c

	## key_col = 左边要不要给键位圆点留位置；d < 0 = 已经在列表里的，直接在位
	func setup(it: Dictionary, sz: Vector2, k: String, d: float, key_col: bool, count: int, worth: int) -> void:
		custom_minimum_size = sz
		size = sz
		_key = k
		_key_w = KEY_W if key_col else 0.0
		_delay = d
		_tier = clampi(int(it.get("tier", 0)), 0, 4)
		_tex = ItemViewIcon.of(it)
		_title = str(it.get("name", ""))
		_count = "×%d" % count if count > 1 else ""
		_word = Items.tier_word(it) if count <= 1 else ""      # 一叠的第二行让给 ×N 和总价，品质看圆片颜色
		# 法诀这类没有标价的不写「0 信用点」
		_sub = "" if str(it.get("kind", "")).begins_with("fj_") else Items.badge(it)
		if count > 1 and worth > 0:
			_sub = "共 %d 信用点" % worth      # 一叠写总价，写单价会以为整叠只值这么多
		if d < 0.0:
			set_process(false)
			return
		_face.position.x = SLIDE
		_face.modulate.a = 0.0
		if _tier >= 3:
			_shine = _layer(_draw_shine)

	func _pill() -> Rect2:
		return Rect2(Vector2(_key_w + M, M), size - Vector2(_key_w + M * 2.0, M * 2.0))

	## 圆片：和胶囊左头同心
	func _disc_r() -> float:
		return _pill().size.y * 0.5 - RIM - 4.0

	func _text_x() -> float:
		var r := _pill()
		return r.position.x + r.size.y + 4.0

	func _text_w() -> float:
		var r := _pill()
		return r.end.x - r.size.y * 0.26 - _text_x()

	func _name_fs() -> int:
		return VK.fit_fs(Cap.font(), _title, roundi(size.y * 0.27), _text_w(), 15)

	## 自检用：[名字用的字号, 缩到底还是放不下]
	func name_fit() -> Array:
		var fs := _name_fs()
		return [fs, VK.text_w(Cap.font(), _title, fs) > _text_w() + 0.5]

	func _process(_dt: float) -> void:
		var us := Time.get_ticks_usec()
		_t += clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
		_last = us
		var lt := _t - _delay
		var e := clampf(lt / IN_T, 0.0, 1.0)
		_face.position.x = 0.0 if e >= 1.0 else roundf(SLIDE * (1.0 - HK.out_back(e)))      # 停下时精确回 0，字落在整像素上
		_face.modulate.a = clampf(lt / 0.1, 0.0, 1.0)
		if e < 1.0:
			return
		if _shine != null:
			_shine.queue_redraw()
			if lt < IN_T + SWEEP_T:
				return
		set_process(false)

	func _draw_face() -> void:
		var pen := HudPen.Pen.new()
		var mode := get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var hot := mode == BaseButton.DRAW_HOVER
		var r := _pill()
		var cy := r.get_center().y
		# 胶囊：外圈暗边 → 近黑的面 → 金边
		pen.poly(Cap.rr(r.grow(M - 1.0), 999.0), Color(Cap.EDGE, 0.42))
		pen.poly(Cap.rr(r.grow(-1.0), 999.0), Color(Color("0c0c0e") if down else (Color("363638") if hot else Cap.PLATE), 0.92))
		pen.outline(Cap.rr(r.grow(-RIM * 0.5), 999.0), GOLD.lightened(0.35) if hot else GOLD, RIM)
		# 品质色圆片 + 图标
		var dr := _disc_r()
		var dc := Vector2(r.position.x + r.size.y * 0.5, cy)
		var qc := VK.q_col(_tier)
		pen.circle(dc, dr, qc.darkened(0.08))
		pen.band(dc, dr - 2.0, dr, 0.0, TAU, qc.lightened(0.28))
		pen.icon(_tex, dc, dr * 1.8)
		# 名字 + 第二行
		var x := _text_x()
		Cap.text(pen, _title, x, cy - size.y * 0.145, _name_fs(), Cap.TXT)
		if _count != "":
			x += Cap.text(pen, _count, x, cy + size.y * 0.175, roundi(size.y * 0.25), Cap.TXT) + size.y * 0.12
		var parts: Array = []
		if _word != "":
			parts.append([_word, qc.lightened(0.3)])
		if _sub != "":
			parts.append([_sub, Cap.TXT_SUB.lightened(0.35)])
		var whole := "  ".join(parts.map(func(p: Array) -> String: return str(p[0])))
		var fs := VK.fit_fs(Cap.font(), whole, roundi(size.y * 0.2), _text_w() - (x - _text_x()), 11)
		var gap := VK.text_w(Cap.font(), "  ", fs)
		for p: Array in parts:
			x += Cap.text(pen, str(p[0]), x, cy + size.y * 0.18, fs, p[1]) + gap
		# 键位：胶囊外面的黑圆点
		if _key != "":
			var kc := Vector2(M + 13.0, cy)
			pen.circle(kc, 15.0, Color(Cap.EDGE, 0.42))
			pen.circle(kc, 13.0, Color("0c0c0e"))
			Cap.flat(pen, _key, kc.x, kc.y, 17, Cap.TXT, 1)
		pen.flush(_face)

	## 史诗 / 传说：停稳后一道品质色的光从左扫到右，只扫一次
	func _draw_shine() -> void:
		var k := (_t - _delay - IN_T) / SWEEP_T
		if k <= 0.0 or k >= 1.0:
			return
		var r := _pill().grow(-RIM)
		var h := r.size.y
		var sx := lerpf(r.position.x - h, r.end.x + h * 0.5, k)
		var g := PackedVector2Array([Vector2(sx, r.end.y), Vector2(sx + 26.0, r.end.y), Vector2(sx + 26.0 + h * 0.5, r.position.y), Vector2(sx + h * 0.5, r.position.y)])
		VK.fill_clip(_shine, g, Cap.rr(r, 999.0), Color(VK.q_soft(_tier), 0.34 * sin(PI * k)))


## 内部类调不到外层的静态函数：取图标的这一小段单独放一个类
class ItemViewIcon:
	static func of(it: Dictionary) -> Texture2D:
		var t := UiStyle.icon(Items.icon_name(it))
		if t == null:
			t = UiStyle.icon(str(it.get("kind", "")))
		if t == null:
			t = UiStyle.icon("pouch")
		return t
