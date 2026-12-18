extends RefCounted
## 「晴空漫画」元界面皮库（2026-12-08）：接口和 scripts/ex/meta_kit.gd 一一对应（常量 / box / glass / button / tab / tag / money /
## round_button / divider / rule / 动画 / 境界徽记 / Tile 物品卡……），换皮的页面把
##   const MetaKit := preload("res://scripts/ex/meta_kit.gd")
## 换成 preload("res://scripts/vivid/vk_meta.gd")。局外页面是亮色的：浅灰蓝网格底 + 白卡片 + 墨色字 + 皇家蓝 / 亮粉 / 黄绿点色，
## 所以 TEXT = 墨（深色字），GOLD（原金色强调）= 皇家蓝。页面里自己写死的深色（Color(0.07, 0.065, 0.08 …)）要逐处换成这里的常量。
## meta_kit.gd 原样留给这次不改的启灵 / 图鉴 / 卡片页（inherit_ui、page_* 还在用它）。故意不写 class_name。

const Base := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const Items := preload("res://scripts/raid_items.gd")

const INK := Color("161a26")
const GLASS := Color(1.0, 1.0, 1.0, 0.96)       # 原「墨玉片」→ 白卡
const GLASS_HI := Color(1.0, 1.0, 1.0, 1.0)
const SLATE := Color("eef1f7")
const GOLD := Color("2f5bff")                    # 原「金」强调 → 皇家蓝（白底上压得住）
const GOLD_DIM := Color("8ea2e6")
const TEXT := Color("161a26")                    # 原浅字 → 墨
const TEXT_DIM := Color("5a6378")
const TEXT_FAINT := Color("98a1b4")
const CINNABAR := Color("ff3d8e")                # 原朱砂 → 亮粉
const JADE := Color("0fae8f")                    # 青（白底上压深一点）
const BAD := Color("ff3a4f")
const PINK := Color("ff3d8e")
const BLUE := Color("2f5bff")
const LIME := Color("d4f53c")
const YELLOW := Color("ffd23c")
const LINE := Color("d3d9e5")

## 段位色（旧段位徽记用）：亮色底上压得住的六档
const TIER_COL := [Color("98a1b4"), Color("ff962a"), Color("3a86ff"), Color("ffb31a"), Color("9a5cff"), Color("ff3d8e")]
const COLOR_ICONS := ["meta_icon_hero", "meta_icon_prep", "meta_icon_shop", "meta_icon_rank", "meta_icon_inherit", "meta_icon_codex", "meta_icon_draw"]
## 段位徽记正中那一个字（2026-12-10 LV-90：九个段位，换掉修仙的炼 / 筑 / 丹……）
const REALM_GLYPH := ["觉", "控", "鸣", "限", "域", "配", "律", "越", "神"]
## 老图标名 → 程序化图标名（vk_icons.gd）
const ICON_MAP := {"meta_icon_hero": "user", "meta_icon_prep": "prep", "meta_icon_shop": "shop", "meta_icon_rank": "realm",
		"meta_icon_inherit": "inherit", "meta_icon_codex": "codex", "meta_icon_draw": "draw", "meta_icon_back": "back",
		"meta_icon_fajue": "fajue", "fajue": "fajue", "lingshi": "lingshi"}

static var _sb := {}


static func font() -> Font:
	return VK.body()


static func brush() -> Font:
	return VK.title()


static func tex(name: String) -> Texture2D:
	return UiStyle.tex(name)


# ====================================================================
# 样式
# ====================================================================

## 色块（缓存）：返回 StyleBoxFlat（调用方会 duplicate() as StyleBoxFlat 改边距）。新风格：小圆角、shadow > 0 = 硬投影（不糊）
static func box(bg: Color, line := Color(0, 0, 0, 0), w := 0.0, r := 12.0, shadow := 0.0) -> StyleBoxFlat:
	var key := "%s|%s|%.1f|%.1f|%.1f" % [bg.to_html(), line.to_html(), w, r, shadow]
	if not _sb.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		var rr := r if r >= 20.0 else minf(r, 6.0)      # 胶囊（≥20）照旧圆，其余收成小圆角
		s.set_corner_radius_all(int(rr))
		s.corner_detail = 5
		s.anti_aliasing = true
		if w > 0.0:
			s.border_color = line
			s.set_border_width_all(int(maxf(roundf(w), 1.0)))
		if shadow > 0.0:
			s.shadow_color = Color(INK, 0.14)
			s.shadow_size = 1
			s.shadow_offset = Vector2(5, 6)
		_sb[key] = s
	return _sb[key]


## 白卡（原墨玉片）：白底 + 一圈浅线 + 右下硬投影。line_a 越大线越深
static func glass(r := 16.0, line_a := 0.3, bg := GLASS) -> StyleBoxFlat:
	var b := bg
	if bg.v < 0.5:          # 调用方传了老的深色：一律换成白卡
		b = GLASS
	return box(b, Color(INK, clampf(line_a * 0.5, 0.08, 0.35)), 2.0, minf(r, 6.0), 8.0)


static func grad_up() -> GradientTexture2D:
	return Base.grad_up()


static func grad_glow() -> GradientTexture2D:
	return Base.grad_glow()


static func grad_tex(stops: Array, from: Vector2, to: Vector2, radial := false) -> GradientTexture2D:
	return Base.grad_tex(stops, from, to, radial)


## 品阶色（白底上也看得清的高饱和）：tier 0 凡品 … 4 通天灵宝
static func q_col(tier: int) -> Color:
	return VK.q_col(tier)


static func q_soft(tier: int) -> Color:
	return VK.q_soft(tier)


static func item_col(it: Dictionary) -> Color:
	return q_col(int(it.get("tier", 0)))


static func icon(it: Dictionary) -> Texture2D:
	return Base.icon(it)


static func kind_name(it: Dictionary) -> String:
	return Base.kind_name(it)


static func power(realm: int, lv: int, gear: Array) -> int:
	return Base.power(realm, lv, gear)


static func realm_col(realm: int) -> Color:
	return VK.realm_col(realm)


static func fmt_int(v: int) -> String:
	return Base.fmt_int(v)


# ====================================================================
# 小部件
# ====================================================================

static func label(text: String, size: int, col := TEXT, use_brush := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", brush() if use_brush else font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 「贴纸」描边：深色字配白边、浅色字配墨边
static func outlined(l: Label, w := 6) -> Label:
	var c: Color = l.get_theme_color("font_color")
	var oc := Color(1, 1, 1, 0.92) if c.get_luminance() < 0.55 else Color(INK, 0.92)
	l.add_theme_color_override("font_outline_color", oc)
	l.add_theme_constant_override("outline_size", maxi(int(float(w) * 0.8), 3))
	return l


static func para(text: String, size: int, width: float, col := TEXT_DIM) -> Label:
	var l := label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_constant_override("line_spacing", 3)
	return l


## 线稿图（老的水墨装饰）：新风格里不要了 → 给一块空的（占位保持布局）
static func art(_name: String, size: Vector2, _col := GOLD) -> TextureRect:
	var t := TextureRect.new()
	t.size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 分隔线：一小截粗蓝头 + 细墨线 + 尾巴上三道斜杠
static func divider(width: float, col := Color(GOLD, 0.8)) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 18.0)
	c.size = Vector2(width, 18.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var w := c.size.x
		var y := c.size.y * 0.5
		c.draw_line(Vector2(0.0, y), Vector2(w - 40.0, y), Color(INK, 0.16), 1.5, true)
		c.draw_line(Vector2(0.0, y), Vector2(minf(56.0, w * 0.3), y), Color(col, 1.0), 4.0, true)
		VK.slashes(c, Vector2(w - 34.0, y - 7.0), 14.0, 3, [PINK, Color(INK, 0.6), LIME]))
	return c


## 长线（顶栏底下那道）：细墨线 + 头上一截粗色
static func rule(width: float, col := Color(GOLD, 0.4)) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 12.0)
	c.size = Vector2(width, 12.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var y := c.size.y * 0.5
		c.draw_line(Vector2(0.0, y), Vector2(c.size.x, y), Color(INK, 0.16), 1.5, true)
		c.draw_line(Vector2(0.0, y), Vector2(minf(46.0, c.size.x), y), Color(col, 1.0), 4.0, true))
	return c


## 按钮。kind："primary" 粉色主按钮 / "gold" 蓝色次按钮 / "ghost" 白底墨边。返回 vk_button.gd（Button 子类，.text 照常可读写）
static func button(text: String, w: float, h := 64.0, kind := "gold", fs := 26) -> Button:
	var b: Button = VKButton.make(text, w, h, _kind(kind), fs)
	if kind == "primary":
		b.set("shine", true)
	return b


static func _kind(kind: String) -> String:
	match kind:
		"primary":
			return "pink"
		"ghost":
			return "white"
		"ink":
			return "ink"
		"lime":
			return "lime"
		_:
			return "blue"


## 已有按钮改个样子：vk_button 直接改 kind；普通 Button 套斜切样式盒
static func style_button(b: Button, kind: String) -> void:
	if b.get_script() == VKButton:
		b.set("kind", _kind(kind))
		b.queue_redraw()
		return
	var fill := PINK if kind == "primary" else (BLUE if kind != "ghost" else Color.WHITE)
	var fg := Color.WHITE if kind != "ghost" else INK
	var line := Color(0, 0, 0, 0) if kind != "ghost" else INK
	var sk := VK.SKEW * 0.7
	b.add_theme_stylebox_override("normal", VK.sbox({"fill": fill, "line": line, "line_w": 2.0, "skew": sk, "shadow": Color(INK, 0.9), "shadow_off": Vector2(0, 5), "margin_h": 18.0}))
	b.add_theme_stylebox_override("hover", VK.sbox({"fill": fill.lightened(0.08), "line": INK, "line_w": 2.0, "skew": sk, "shadow": Color(INK, 0.9), "shadow_off": Vector2(0, 5), "margin_h": 18.0}))
	b.add_theme_stylebox_override("pressed", VK.sbox({"fill": fill.darkened(0.12), "line": INK, "line_w": 2.0, "skew": sk, "margin_h": 18.0}))
	b.add_theme_stylebox_override("disabled", VK.sbox({"fill": Color("d9dee8"), "skew": sk, "margin_h": 18.0}))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fg)
	b.add_theme_color_override("font_disabled_color", TEXT_FAINT)
	b.add_theme_font_override("font", brush())


## 分段页签（toggle）：没选 = 白底浅线，选中 = 墨底白字 + 蓝色硬影
static func tab(text: String, w: float, h := 58.0, fs := 25) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", brush())
	b.add_theme_font_size_override("font_size", fs)
	var sk := VK.SKEW * 0.8
	b.add_theme_stylebox_override("normal", VK.sbox({"fill": Color.WHITE, "line": Color(INK, 0.14), "line_w": 2.0, "skew": sk}))
	b.add_theme_stylebox_override("hover", VK.sbox({"fill": Color.WHITE, "line": INK, "line_w": 2.0, "skew": sk}))
	var on := VK.sbox({"fill": INK, "skew": sk, "shadow": BLUE, "shadow_off": Vector2(5, 5), "cut": 12.0})
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", TEXT_DIM)
	b.add_theme_color_override("font_hover_color", INK)
	for k: String in ["font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	press_fx(b)
	return b


## 一小枚签（品质 / 种类 / 冷却）：实心斜签；浅色（黄 / 黄绿 / 灰白）配墨字，其余白字
static func tag(text: String, col: Color, fs := 20) -> PanelContainer:
	var p := PanelContainer.new()
	var fill := col
	var fg := Color.WHITE
	if col.get_luminance() > 0.62:
		fg = INK
	if col.s < 0.18 and col.v < 0.6:          # 老代码传 TEXT_DIM 之类的灰：浅灰底墨字
		fill = Color("e4e8f0")
		fg = TEXT_DIM
	var s := VK.sbox({"fill": fill, "skew": VK.SKEW, "margin_h": 12.0, "margin_v": 2.0})
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(label(text, fs, fg, true))
	return p


## 货币小牌：白底斜胶囊 + 墨边 + 程序化图标 + 得意黑数字。返回 [整块, 数字 Label]
static func money(icon_name: String, col := GOLD) -> Array:
	var p := PanelContainer.new()
	var s := VK.sbox({"fill": Color.WHITE, "line": INK, "line_w": 2.0, "skew": VK.SKEW * 0.7, "shadow": Color(INK, 0.9), "shadow_off": Vector2(4, 4)}).duplicate() as StyleBox
	s.content_margin_left = 14.0
	s.content_margin_right = 22.0
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(32, 32)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := str(ICON_MAP.get(icon_name, icon_name))
	var c2 := YELLOW if nm == "lingshi" else col
	ic.draw.connect(func() -> void: VKIcons.draw(ic, nm, Rect2(Vector2.ZERO, ic.size), c2, INK))
	h.add_child(ic)
	var l := label("", 28, INK, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return [p, l]


## 圆钮（返回 / 入口）：白圆片 + 墨圈 + 蓝色硬影 + 程序化图标；text 非空 = 底下一枚墨底小签
static func round_button(icon_name: String, d := 84.0, text := "") -> Button:
	var b := Button.new()
	var hh := d + (30.0 if text != "" else 0.0)
	b.custom_minimum_size = Vector2(d, hh)
	b.size = Vector2(d, hh)
	b.focus_mode = Control.FOCUS_NONE
	for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	var nm := str(ICON_MAP.get(icon_name, icon_name.trim_prefix("meta_icon_").trim_prefix("meta_")))
	b.draw.connect(func() -> void:
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var hot := mode == BaseButton.DRAW_HOVER
		var c := Vector2(d * 0.5, d * 0.5)
		var r := d * 0.5 - 4.0
		var off := Vector2(0, 0) if down else Vector2(3, 4)
		b.draw_circle(c + Vector2(3, 4), r, BLUE if not hot else PINK, true, -1.0, true)
		b.draw_circle(c + (Vector2(3, 4) - off), r, INK if down else Color.WHITE, true, -1.0, true)
		b.draw_arc(c + (Vector2(3, 4) - off), r, 0.0, TAU, 48, INK, 2.5, true)
		var s := d * 0.5
		VKIcons.draw(b, nm, Rect2(c + (Vector2(3, 4) - off) - Vector2(s, s) * 0.5, Vector2(s, s)), Color.WHITE if down else INK, PINK)
		if text != "":
			var f := brush()
			var fs := 19
			var tw := VK.text_w(f, text, fs) + 22.0
			var tr := Rect2(Vector2(c.x - tw * 0.5, d + 1.0), Vector2(tw, 26.0))
			VK.fill(b, VK.para(tr), INK)
			VK.text(b, f, text, tr.get_center().x, tr.get_center().y, fs, Color.WHITE, 1))
	press_fx(b)
	return b


## 2026-12-08 用户出的主城七颗入口徽章（第二版：魔法 / 技能 / 图鉴 / 抽卡 / 备战 / 商店 单张 1254²，等级从总图里切出来；图里自带中英文字签），
## 各自按内容外框裁好、等比塞进同一张 240×250 透明画布（水平居中、底边对齐 → 七条字签在一条线上），放 assets/ui/hub_icons/（开了 mipmap）；
## 原图在 _tasks/vivid/hub_icons_src/（不进包）。有图的入口 dock_tile 就整张画这张图，按钮尺寸 = ART_K × d（宽高比同画布）
const ART_K := Vector2(1.19, 1.24)
const DOCK_ART := {"meta_icon_fajue": "fajue", "meta_icon_codex": "codex", "meta_icon_draw": "draw", "meta_icon_inherit": "inherit",
		"meta_icon_prep": "prep", "meta_icon_shop": "shop", "meta_icon_rank": "rank"}


static func dock_art(icon_name: String) -> Texture2D:
	if not DOCK_ART.has(icon_name):
		return null
	var p := "res://assets/ui/hub_icons/hub_%s.png" % str(DOCK_ART[icon_name])
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


## 主城右上角的入口块（hud.gd 的 _dock_button）：白色微斜方块 + 墨边 + 蓝色硬影（悬停变粉、整块往上抬）+ 两色扁平图标 +
## 底下一枚墨色斜签写字；右上角一粒黄绿小块。红点 / 锁由 hud 自己画在按钮上（右上角 / 右下角）
static func dock_tile(icon_name: String, d := 84.0, text := "") -> Button:
	var b := Button.new()
	var hh := d + (30.0 if text != "" else 0.0)
	b.custom_minimum_size = Vector2(d, hh)
	b.size = Vector2(d, hh)
	b.focus_mode = Control.FOCUS_NONE
	for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	var nm := str(ICON_MAP.get(icon_name, icon_name.trim_prefix("meta_icon_").trim_prefix("meta_")))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	var art := dock_art(icon_name)
	if art != null:
		# 用户出的入口徽章：整张画（图里自带中英文字签，所以不画白方块和底下的字签）；按钮就是徽章那么大（hud 按各颗的 size 排）；
		# 悬停往上抬、按下往右下沉 + 压暗一点
		# 窄屏放不下时 hud 会把按钮整体改小（改 size，不动 scale：press_fx 松手会把 scale 设回 1），所以下面按 b.size 现算
		var bs := Vector2(d * ART_K.x, d * ART_K.y)
		b.custom_minimum_size = bs
		b.size = bs
		b.set_meta("art", true)
		b.set_meta("base_size", bs)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.draw.connect(func() -> void:
			var mode := b.get_draw_mode()
			var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
			var hot := mode == BaseButton.DRAW_HOVER
			var cs := b.size
			var asz := art.get_size()
			var k := minf(cs.x / asz.x, cs.y / asz.y)
			var w := asz.x * k
			var h := asz.y * k
			var r := Rect2(Vector2((cs.x - w) * 0.5, cs.y - h + (-3.0 if hot else 0.0)), Vector2(w, h))
			if down:
				r.position += Vector2(2.0, 3.0)
			b.draw_texture_rect(art, r, false, Color(0.84, 0.84, 0.88) if down else Color.WHITE))
		press_fx(b)
		return b
	b.draw.connect(func() -> void:
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var hot := mode == BaseButton.DRAW_HOVER
		var lift := -3.0 if hot else 0.0
		var r := Rect2(5.0, 5.0 + lift, d - 13.0, d - 14.0)
		var shape := VK.para(r, 0.12)
		if down:
			shape = VK.shift(shape, Vector2(3.0, 4.0))
		else:
			VK.fill(b, VK.shift(shape, Vector2(4.0, 5.0 - lift)), PINK if hot else BLUE)
		VK.fill(b, shape, INK if down else Color.WHITE)
		VK.outline(b, shape, INK, 2.5)
		var off := Vector2(3.0, 4.0) if down else Vector2.ZERO
		VK.fill(b, VK.para(Rect2(Vector2(r.end.x - 22.0, r.position.y + 6.0) + off, Vector2(12.0, 6.0))), LIME)
		var s := d * 0.5
		VKIcons.draw(b, nm, Rect2(r.get_center() - Vector2(s, s) * 0.5 + off + Vector2(0.0, 1.0), Vector2(s, s)), Color.WHITE if down else INK, PINK)
		if text != "":
			var f := brush()
			var fs := 19
			var tw := VK.text_w(f, text, fs) + 22.0
			var tr := Rect2(Vector2(d * 0.5 - tw * 0.5 - 2.0, d - 3.0), Vector2(tw, 27.0))
			VK.fill(b, VK.para(tr), INK)
			VK.text(b, f, text, tr.get_center().x, tr.get_center().y, fs, Color.WHITE, 1))
	press_fx(b)
	return b


# ====================================================================
# 动画（同 meta_kit：暂停时照走）
# ====================================================================

static func tween(n: Node) -> Tween:
	return Base.tween(n)


static func press_fx(b: BaseButton) -> void:
	Base.press_fx(b)


static func pop(c: Control, k := 1.12) -> void:
	Base.pop(c, k)


## 进场：带一点回弹（TRANS_BACK）
static func slide_in(c: Control, off: Vector2, delay := 0.0, dur := 0.34) -> void:
	var to := c.position
	c.position = to + off
	c.modulate.a = 0.0
	var t := tween(c)
	t.set_parallel(true)
	t.tween_property(c, "position", to, dur).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, dur * 0.6).set_delay(delay)


static func fade_in(c: CanvasItem, delay := 0.0, dur := 0.22) -> void:
	Base.fade_in(c, delay, dur)


static func cascade(items: Array, step := 0.018, delay := 0.0) -> void:
	Base.cascade(items, step, delay)


static func roll(l: Label, from: float, to: float, fmt: Callable, dur := 0.45) -> void:
	Base.roll(l, from, to, fmt, dur)


# ====================================================================
# 徽记
# ====================================================================

static func rank_tier(rank: int) -> Array:
	return Base.rank_tier(rank)


static func tier_col(rank: int) -> Color:
	return TIER_COL[int(rank_tier(rank)[0])]


static func draw_crest(ci: CanvasItem, c: Vector2, r: float, rank: int, t := 0.0, dim := false) -> void:
	var tier := int(rank_tier(rank)[0])
	_badge(ci, c, r, TIER_COL[tier], ["凡", "炼", "筑", "丹", "婴", "神"][tier], int(rank_tier(rank)[1]), t, dim, tier >= 4)


## 境界徽记：实心圆章（境界色渐变）+ 粗墨圈 + 白内圈 + 正中一个大字（炼 / 筑 / 丹 / 婴…）+ 外面一圈慢转的虚线刻度；
## step = 这一境第几级（底下几枚小斜块）；dim = 还没到（压成灰）
static func draw_realm_crest(ci: CanvasItem, c: Vector2, r: float, realm: int, step := -1, t := 0.0, dim := false) -> void:
	var ri := clampi(realm, 0, REALM_GLYPH.size() - 1)
	var art := realm_tex(ri)
	if art == null:
		_badge(ci, c, r, realm_col(ri), REALM_GLYPH[ri], step, t, dim, ri >= 4)
		return
	# 2026-12-09 美术交的境界徽章（assets/ui/realm/realm_1..8）：图本身带外框和光芒，只画图 + 底下的阶；没到的压成灰蓝半透
	var es := r * (2.5 + 0.04 * sin(t * 1.6))
	ci.draw_texture_rect(art, Rect2(c - Vector2(es, es) * 0.5, Vector2(es, es)), false, Color(0.62, 0.66, 0.76, 0.55) if dim else Color.WHITE)
	if step >= 0:
		var bw := r * 0.24
		var bh := maxf(r * 0.13, 5.0)
		for i in 3:
			var p := c + Vector2((float(i) - 1.0) * bw * 1.3 - bw * 0.5, r * 1.24)
			var rr := Rect2(p, Vector2(bw, bh))
			VK.fill(ci, VK.para(rr.grow(maxf(r * 0.02, 1.5))), INK)
			VK.fill(ci, VK.para(rr), (LIME if i <= step else Color(1, 1, 1, 0.9)) if not dim else Color("c3cad8"))


## 第 ri 境（0 起）的徽章图；没有 = null（退回程序画的章）
static var _realm_art := {}
static func realm_tex(ri: int) -> Texture2D:
	if not _realm_art.has(ri):
		var path := "res://assets/ui/realm/realm_%d.png" % (ri + 1)
		_realm_art[ri] = load(path) if ResourceLoader.exists(path) else null
	return _realm_art[ri]


static func _badge(ci: CanvasItem, c: Vector2, r: float, col0: Color, glyph: String, step: int, t: float, dim: bool, rays: bool) -> void:
	var col := col0
	if dim:
		col = Color("c3cad8")
	var lw := maxf(r * 0.075, 2.0)
	# 外圈：慢转的刻度（虚线）
	var n := 24
	for i in n:
		var a0 := t * 0.35 + TAU * float(i) / float(n)
		ci.draw_arc(c, r * 1.13, a0, a0 + TAU / float(n) * 0.5, 4, Color(col, 0.9 if not dim else 0.6), maxf(lw * 0.45, 1.5), true)
	if rays and not dim:
		for i in 8:
			var d := Vector2.from_angle(-t * 0.5 + TAU * float(i) / 8.0)
			ci.draw_line(c + d * r * 1.22, c + d * r * 1.36, Color(col, 0.75), lw * 0.6, true)
	# 硬投影 + 章体
	ci.draw_circle(c + Vector2(r * 0.06, r * 0.08), r, Color(INK, 0.9), true, -1.0, true)
	ci.draw_circle(c, r, col.lerp(Color.WHITE, 0.15), true, -1.0, true)
	ci.draw_circle(c + Vector2(0, r * 0.18), r * 0.82, col.darkened(0.08), true, -1.0, true)
	ci.draw_circle(c, r * 0.8, col, true, -1.0, true)
	# 斜向高光（左上一道）
	ci.draw_arc(c, r * 0.66, PI * 1.05, PI * 1.45, 12, Color(1, 1, 1, 0.55), lw * 0.7, true)
	ci.draw_arc(c, r, 0.0, TAU, 64, INK, lw, true)
	ci.draw_arc(c, r * 0.8, 0.0, TAU, 64, Color(1, 1, 1, 0.95), maxf(lw * 0.45, 1.5), true)
	# 正中的大字：白字墨边
	var f := VK.title()
	var fs := int(r * 1.0)
	VK.text(ci, f, glyph, c.x, c.y + r * 0.02, fs, Color.WHITE, 1, maxi(int(r * 0.14), 3), INK)
	# 右上一粒黄绿方块
	if not dim:
		var q := r * 0.22
		VK.fill(ci, VK.para(Rect2(c + Vector2(r * 0.62, -r * 0.98), Vector2(q * 1.3, q))), LIME)
	# 阶：底下一排三格（走到第几层亮几格：黄绿实心；没到的白底墨边）
	if step >= 0:
		var bw := r * 0.24
		var bh := maxf(r * 0.13, 5.0)
		for i in 3:
			var p := c + Vector2((float(i) - 1.0) * bw * 1.3 - bw * 0.5, r * 1.24)
			var rr := Rect2(p, Vector2(bw, bh))
			VK.fill(ci, VK.para(rr.grow(maxf(r * 0.02, 1.5))), INK)
			VK.fill(ci, VK.para(rr), (LIME if i <= step else Color(1, 1, 1, 0.9)) if not dim else Color("c3cad8"))


# ====================================================================
# 物品卡（Tile）
# ====================================================================

## 白卡 + 顶上一抹品阶淡色（往下渐白）+ 底边一道品阶色条，大图标 + 墨色名字；右上切角；
## 选中 = 粗墨边 + 粉色错位描边 + 右下黄绿三角；古宝 / 通天灵宝隔一会儿扫过一道斜光
class Tile:
	extends Button
	var item := {}
	var selected := false
	var note := ""
	var note_col := Color("2f5bff")
	var empty_text := ""
	var empty_icon: Texture2D
	var corner := ""
	var faded := false
	var show_name := true
	var _t := 0.0
	var _pick := 0.0          # 选中那一下的弹性（0 → 1）

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(k, StyleBoxEmpty.new())

	func _ready() -> void:
		_t = randf() * 3.0
		set_process(int(item.get("tier", 0)) >= 3)
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "scale", Vector2(0.93, 0.93), 0.05))
		button_up.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func set_selected(v: bool) -> void:
		if v == selected:
			return
		selected = v
		if v:
			_pick = 0.0
			create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_method(func(x: float) -> void:
				_pick = x
				queue_redraw(), 0.0, 1.0, 0.28)
		queue_redraw()

	func _draw() -> void:
		var vk: GDScript = load("res://scripts/vivid/vk.gd")
		var VKs := vk
		var r := Rect2(Vector2.ZERO, size)
		var mode := get_draw_mode()
		var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
		var f: Font = VKs.call("body")
		var tf: Font = VKs.call("title")
		var ink := Color("161a26")
		var cut := minf(size.x, size.y) * 0.14
		var shape: PackedVector2Array = VKs.call("cut", r, 0.0, cut, 0.0, 0.0)
		if item.is_empty():
			VKs.call("fill", self, shape, Color(1, 1, 1, 0.55))
			_dash(shape, Color(ink, 0.35 if selected or hot else 0.16))
			if empty_icon != null:
				var es := minf(size.x, size.y) * 0.56
				draw_texture_rect(empty_icon, Rect2((size - Vector2(es, es)) * 0.5, Vector2(es, es)), false, Color(0.35, 0.4, 0.5, 0.3 if hot else 0.18))
			elif empty_text != "":
				var fs0 := int(minf(size.x, size.y) * 0.3)
				VKs.call("text", self, tf, empty_text, size.x * 0.5, size.y * 0.5, fs0, Color(ink, 0.22), 1)
			if selected:
				VKs.call("outline", self, shape, ink, 3.0)
			return
		var tier := int(item.get("tier", 0))
		var qc: Color = VKs.call("q_col", tier)
		var a := 0.45 if faded else 1.0
		# 硬投影（选中时变粉、错开更多）
		var so := Vector2(5, 6) if not selected else Vector2(7, 8).lerp(Vector2(5, 6), 1.0 - _pick)
		VKs.call("fill", self, VKs.call("shift", shape, so), Color(Color("ff3d8e") if selected else ink, (0.9 if selected else 0.13) * a))
		# 卡面：顶上品阶淡色 → 白
		VKs.call("fill_vgrad", self, shape, Color(qc.lerp(Color.WHITE, 0.6), a), Color(1, 1, 1, a))
		# 斜纹（品阶 ≥ 法宝）
		if tier >= 2:
			var step := 14.0
			var x := -size.y
			while x < size.x:
				var ln := PackedVector2Array([Vector2(x, size.y * 0.62), Vector2(x + 4.0, size.y * 0.62), Vector2(x + 4.0 + size.y * 0.62, 0.0), Vector2(x + size.y * 0.62, 0.0)])
				VKs.call("fill_clip", self, ln, shape, Color(1, 1, 1, 0.22 * a))
				x += step
		# 底边品阶色条
		var bar_h := maxf(5.0, size.y * 0.045)
		draw_rect(Rect2(0.0, size.y - bar_h, size.x, bar_h), Color(qc, a))
		# 图标
		var name_h := 30.0 if show_name else 0.0
		var note_h := 28.0 if note != "" else 0.0
		var room := size.y - name_h - note_h - 14.0 - bar_h
		var ic_s := clampf(minf(size.x - 26.0, room), 24.0, 112.0)
		var ic: Texture2D = load("res://scripts/ex/meta_kit.gd").call("icon", item)
		if ic != null:
			draw_texture_rect(ic, Rect2((size.x - ic_s) * 0.5, 8.0 + (room - ic_s) * 0.5, ic_s, ic_s), false, Color(1, 1, 1, a))
		# 名字
		if show_name:
			var fs := 21 if size.x < 150.0 else 23
			var nm := str(item.get("name", ""))
			var ts := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			while ts.x > size.x - 10.0 and nm.length() > 2:
				nm = nm.left(nm.length() - 1)
				ts = f.get_string_size(nm + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			if nm != str(item.get("name", "")):
				nm += "…"
			var ny := size.y - bar_h - note_h - name_h * 0.5 - 4.0
			VKs.call("text", self, f, nm, size.x * 0.5, ny, fs, Color(ink, a), 1)
		if note != "":
			VKs.call("text", self, tf, note, size.x * 0.5, size.y - bar_h - note_h * 0.5 - 3.0, 21, Color(note_col.darkened(0.1), a), 1)
		# 右上：叠数（墨签）/ 法宝品质（品阶色签）
		var cn := corner
		var cbg := ink
		if cn == "":
			if int(item.get("n", 1)) > 1:
				cn = "×%d" % int(item.get("n", 1))
			elif str(item.get("kind", "")) == "gear":
				cn = Items.tier_word(item)
				cbg = qc
		if cn != "":
			var cs := 16
			var tw: float = VKs.call("text_w", tf, cn, cs) + 16.0
			var tr := Rect2(Vector2(size.x - cut - tw + 6.0, 5.0), Vector2(tw, 22.0))
			VKs.call("fill", self, VKs.call("para", tr), Color(cbg, a))
			VKs.call("text", self, tf, cn, tr.get_center().x, tr.get_center().y, cs, Color(1, 1, 1, a), 1)
		# 2026-12-10 装备：左上角 未鉴定「?」/ 强化等级「+N」，锁住的左下角一枚小锁签
		if str(item.get("kind", "")) == "gear":
			var lt := ""
			var lbg := ink
			if bool(item.get("unid", false)):
				lt = "?"
				lbg = Color("ff3d8e")
			elif int(item.get("lv", 0)) > 0:
				lt = "+%d" % int(item.get("lv", 0))
			if lt != "":
				var lw: float = VKs.call("text_w", tf, lt, 16) + 14.0
				var lr := Rect2(Vector2(5.0, 5.0), Vector2(lw, 22.0))
				VKs.call("fill", self, VKs.call("para", lr), Color(lbg, a))
				VKs.call("text", self, tf, lt, lr.get_center().x, lr.get_center().y, 16, Color(1, 1, 1, a), 1)
			if bool(item.get("lk", false)):
				var kr := Rect2(Vector2(5.0, size.y - bar_h - 24.0), Vector2(22.0, 20.0))
				VKs.call("fill", self, VKs.call("para", kr), Color(ink, 0.85 * a))
				VKs.call("text", self, f, "锁", kr.get_center().x, kr.get_center().y, 13, Color(1, 1, 1, a), 1)
		# 扫光（古宝 / 通天灵宝）
		if tier >= 3 and not faded:
			var ph := fmod(_t, 3.2) / 0.7
			if ph < 1.0:
				var sx := lerpf(-size.y * 0.6, size.x + size.y * 0.2, ph)
				var band := PackedVector2Array([Vector2(sx, size.y), Vector2(sx + 22.0, size.y), Vector2(sx + 22.0 + size.y * 0.5, 0.0), Vector2(sx + size.y * 0.5, 0.0)])
				VKs.call("fill_clip", self, band, shape, Color(1, 1, 1, 0.5))
		# 描边
		if selected:
			VKs.call("outline", self, shape, ink, 3.5)
			var t2 := maxf(16.0, size.x * 0.16)
			var br := Vector2(size.x, size.y)
			VKs.call("fill", self, PackedVector2Array([br, br - Vector2(t2, 0.0), br - Vector2(0.0, t2)]), Color("d4f53c"))
			draw_line(br - Vector2(t2, 0.0), br - Vector2(0.0, t2), ink, 2.0, true)
		else:
			VKs.call("outline", self, shape, Color(ink, 0.9) if hot else Color(qc, 0.55 * a) if tier >= 2 else Color(ink, 0.14 * a), 2.5 if hot else 2.0)

	func _dash(pts: PackedVector2Array, col: Color) -> void:
		for i in pts.size():
			var p0 := pts[i]
			var p1 := pts[(i + 1) % pts.size()]
			var l := p0.distance_to(p1)
			var n := maxi(int(l / 12.0), 1)
			for k in n:
				var u0 := float(k) / float(n)
				var u1 := u0 + 0.5 / float(n)
				draw_line(p0.lerp(p1, u0), p0.lerp(p1, u1), col, 2.0, true)


static func tile(it: Dictionary, size: Vector2, selected := false, note := "", empty_text := "") -> Tile:
	var t := Tile.new()
	t.item = it
	t.selected = selected
	t.note = note
	t.empty_text = empty_text
	t.custom_minimum_size = size
	t.size = size
	return t
