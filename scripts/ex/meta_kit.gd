extends RefCounted
## 抽传承、图鉴这几页还在用的老样式小件：渐变贴图、圆片按钮、按下 / 弹一下 / 淡入这类小动画，还有物品图标、千分位。
## 备战、商店、等级的新样子在 scripts/metro/，不走这里。
## 故意不写 class_name：const MetaKit := preload("res://scripts/ex/meta_kit.gd")。

const UiStyle := preload("res://scripts/ui_style.gd")
const Items := preload("res://scripts/raid_items.gd")
const WS := preload("res://scripts/weapon_skin/ws.gd")
const CS := preload("res://scripts/combat_stats.gd")

const GOLD := Color(0.9, 0.76, 0.46)
const TEXT := Color(0.95, 0.92, 0.85)

## 2026-12-03 彩色图标（用户做的 celestial 那套：金 + 奶白 + 青玉的立体图标，_tasks/ui_style_sample/celestial）：原色画、不染金、不垫墨玉圆片；
## 没列在这里的（法诀 / 返回）还是白线稿染金那一路。
const COLOR_ICONS := ["meta_icon_hero", "meta_icon_prep", "meta_icon_shop", "meta_icon_rank", "meta_icon_inherit", "meta_icon_codex", "meta_icon_draw"]

static var _grad_up: GradientTexture2D
static var _grad_glow: GradientTexture2D


static func font() -> Font:
	return UiStyle.kai()


static func tex(name: String) -> Texture2D:
	return UiStyle.tex(name)


# ====================================================================
# 样式
# ====================================================================

## 自下而上的一抹光（白 → 透明），格子底下的品质色、按钮的高光
static func grad_up() -> GradientTexture2D:
	if _grad_up == null:
		_grad_up = _grad([[0.0, Color(1, 1, 1, 0.0)], [0.55, Color(1, 1, 1, 0.12)], [1.0, Color(1, 1, 1, 0.5)]], Vector2(0.5, 0.0), Vector2(0.5, 1.0), false)
	return _grad_up


## 一团柔光（白 → 透明）
static func grad_glow() -> GradientTexture2D:
	if _grad_glow == null:
		_grad_glow = _grad([[0.0, Color(1, 1, 1, 0.9)], [0.4, Color(1, 1, 1, 0.3)], [1.0, Color(1, 1, 1, 0.0)]], Vector2(0.5, 0.5), Vector2(1.0, 0.5), true)
	return _grad_glow


static func _grad(stops: Array, from: Vector2, to: Vector2, radial: bool) -> GradientTexture2D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s: Array in stops:
		offs.append(float(s[0]))
		cols.append(s[1] as Color)
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 64
	t.height = 64
	t.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	t.fill_from = from
	t.fill_to = to
	return t


## 一条渐变贴图（界面自己要的各种暗角）
static func grad_tex(stops: Array, from: Vector2, to: Vector2, radial := false) -> GradientTexture2D:
	return _grad(stops, from, to, radial)


## 物品图标：Items.icon_name（异植 / 能晶各区一张），没有图就退回种类的通用图，再没有用储物袋
static func icon(it: Dictionary) -> Texture2D:
	if it.has("skin"):
		return WS.icon(str(it["skin"]))      # 剑光外观：用特效本身的图
	var t := UiStyle.icon(Items.icon_name(it))
	if t == null:
		t = UiStyle.icon(str(it.get("kind", "")))
	if t == null:
		t = UiStyle.icon("pouch")
	return t


## 物品种类的名字（法宝 / 异植 / 能晶……）
static func kind_name(it: Dictionary) -> String:
	return str(Items.KIND_NAMES.get(str(it.get("kind", "")), ""))


# ====================================================================
# 战力（只给人看的总分，不参与任何结算）
# ====================================================================

## 2026-11-25 主干解耦：和左上玩家牌 / 一键服丹同一个口径 —— CS.power(境界, 修为等级, 佩戴法宝的被动合计)
static func power(realm: int, lv: int, gear: Array) -> int:
	return int(roundf(CS.power(realm, lv, Items.fx_total(gear, lv))))      # 2026-12-10 装备：固定值词条按人物等级折


## 整数加千分位（17,683）
static func fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if v < 0 else "") + s + out


# ====================================================================
# 小部件
# ====================================================================

## 圆片按钮：深色圆片 + 一圈金线 + 正中一张线稿图标（返回 / 主城入口）。label 非空 = 底下压一行小字
static func round_button(icon_name: String, d := 84.0, text := "") -> Button:
	var b := Button.new()
	var hh := d + (30.0 if text != "" else 0.0)
	b.custom_minimum_size = Vector2(d, hh)
	b.size = Vector2(d, hh)
	b.focus_mode = Control.FOCUS_NONE
	for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	var colored := COLOR_ICONS.has(icon_name) and tex(icon_name) != null
	if colored:
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # 256 的图缩到八九十像素：走多级渐远才不碎
	b.draw.connect(func() -> void:
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var hot := mode == BaseButton.DRAW_HOVER
		var c := Vector2(d * 0.5, d * 0.5)
		var r := d * 0.5 - 3.0
		if colored:
			# 彩色图标：悬停时背后一团暖光，图标原色铺满整颗钮（2026-12-03 用户：脚下不要那团影子，「好丑」）
			if hot or down:
				b.draw_circle(c, d * 0.52, Color(1.0, 0.88, 0.55, 0.16), true, -1.0, true)
				b.draw_circle(c, d * 0.4, Color(1.0, 0.88, 0.55, 0.14), true, -1.0, true)
			var s2 := d * 1.08
			b.draw_texture_rect(tex(icon_name), Rect2(c - Vector2(s2, s2) * 0.5, Vector2(s2, s2)), false, Color(0.8, 0.78, 0.76) if down else Color.WHITE)
		else:
			_round_plate(b, icon_name, c, r, d, hot, down)
		if text != "":
			var f := font()
			var fs := 20
			var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var p := Vector2(c.x - ts.x * 0.5, d + 3.0 + f.get_ascent(fs))
			b.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.04, 0.035, 0.04, 0.9))
			b.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT if not hot else GOLD.lightened(0.3)))
	press_fx(b)
	return b


## 老的一路：墨玉圆片 + 金线圈 + 白线稿染金
static func _round_plate(b: Button, icon_name: String, c: Vector2, r: float, d: float, hot: bool, down: bool) -> void:
	b.draw_circle(c + Vector2(0, 3), r + 1.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	b.draw_circle(c, r, Color(0.3, 0.2, 0.14, 0.95) if down else Color(0.09, 0.085, 0.1, 0.9 if hot else 0.8), true, -1.0, true)
	b.draw_arc(c, r, 0.0, TAU, 56, Color(GOLD, 1.0 if hot or down else 0.75), 2.0, true)
	b.draw_arc(c, r - 5.0, 0.0, TAU, 56, Color(GOLD, 0.22), 1.0, true)
	var ic := tex(icon_name)
	if ic != null:
		var s := d * 0.66
		b.draw_texture_rect(ic, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, GOLD.lightened(0.35 if hot or down else 0.12))


# ====================================================================
# 动画（界面开着时树是暂停的：补间都设成暂停时照走）
# ====================================================================

static func tween(n: Node) -> Tween:
	return n.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)


## 按下缩一点、松开弹回
static func press_fx(b: BaseButton) -> void:
	b.button_down.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		tween(b).tween_property(b, "scale", Vector2(0.94, 0.94), 0.06))
	b.button_up.connect(func() -> void:
		b.pivot_offset = b.size * 0.5
		tween(b).tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


## 弹一下（选中 / 到账）
static func pop(c: Control, k := 1.12) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(k, k)
	tween(c).tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func fade_in(c: CanvasItem, delay := 0.0, dur := 0.22) -> void:
	c.modulate.a = 0.0
	tween(c).tween_property(c, "modulate:a", 1.0, dur).set_delay(delay)


## 一格格冒出来（格子 / 列表项）：从 0.6 倍放大到原样，一个接一个
static func cascade(items: Array, step := 0.018, delay := 0.0) -> void:
	var i := 0
	for it: Variant in items:
		var c := it as Control
		if c == null:
			continue
		c.pivot_offset = c.custom_minimum_size * 0.5
		c.scale = Vector2(0.6, 0.6)
		c.modulate.a = 0.0
		var d := delay + minf(float(i) * step, 0.42)
		var t := tween(c)
		t.set_parallel(true)
		t.tween_property(c, "scale", Vector2.ONE, 0.2).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "modulate:a", 1.0, 0.14).set_delay(d)
		i += 1


## 数字滚到新值（货币）：fmt 把数变成字
static func roll(l: Label, from: float, to: float, fmt: Callable, dur := 0.45) -> void:
	if is_equal_approx(from, to):
		l.text = str(fmt.call(to))
		return
	tween(l).tween_method(func(v: float) -> void: l.text = str(fmt.call(v)), from, to, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	pop(l, 1.18)


# ====================================================================
# 段位
# ====================================================================

## 段位 → [档（0 未入流 … 5 化神）, 阶（0 三阶 / 1 二阶 / 2 一阶；没有阶的是 -1）]
static func rank_tier(rank: int) -> Array:
	if rank <= 0:
		return [0, -1]
	if rank >= 13:
		return [5, -1]
	return [(rank - 1) / 3 + 1, (rank - 1) % 3]
