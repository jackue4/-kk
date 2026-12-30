extends RefCounted
## 「晴空漫画」局外的几样小件（2026-12-08）：标签 tag()、段位徽章图 realm_tex()、物品卡 Tile。
## 老的整套元界面 2026-12-30 起没人用了，那部分已经删掉；新页面走 scripts/metro/。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const Items := preload("res://scripts/raid_items.gd")

const INK := Color("161a26")
const TEXT := Color("161a26")                    # 原浅字 → 墨
const TEXT_DIM := Color("5a6378")


static func font() -> Font:
	return VK.body()


static func brush() -> Font:
	return VK.title()


## 品阶色（白底上也看得清的高饱和）：tier 0 凡品 … 4 通天灵宝
static func q_col(tier: int) -> Color:
	return VK.q_col(tier)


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


## 第 ri 境（0 起）的徽章图；没有 = null（退回程序画的章）
static var _realm_art := {}
static func realm_tex(ri: int) -> Texture2D:
	if not _realm_art.has(ri):
		var path := "res://assets/ui/realm/realm_%d.png" % (ri + 1)
		_realm_art[ri] = load(path) if ResourceLoader.exists(path) else null
	return _realm_art[ri]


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
	var note_col := Color("2f6bff")
	var empty_text := ""
	var corner := ""
	var faded := false
	var show_name := true
	var _t := 0.0
	var _pick := 0.0          # 选中那一下的弹性（0 → 1）
	var _swept := false       # 上一帧画着扫光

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
		# PF-182：只有扫光那 0.7 秒在动，扫完补画一帧把光带擦掉，其余 2.5 秒不重画
		var sweep := fmod(_t, 3.2) < 0.7
		if sweep or _swept:
			queue_redraw()
		_swept = sweep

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
		# 往里收 3 像素：外面那圈描边 / 选中圈是往外扩的，不收会被滚动框裁掉一边
		var r := Rect2(Vector2.ZERO, size).grow(-3.0)
		var mode := get_draw_mode()
		var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
		var f: Font = VKs.call("body")
		var tf: Font = VKs.call("title")
		var ink := Color("161a26")
		var cut := minf(size.x, size.y) * 0.14
		var shape: PackedVector2Array = VKs.call("cut", r, 0.0, cut, 0.0, 0.0)
		if item.is_empty():
			VKs.call("fill", self, shape, Color(1, 1, 1, 0.55))
			VKs.call("dash_loop", self, shape, Color(ink, 0.35 if selected or hot else 0.16))
			if empty_text != "":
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
		VKs.call("fill", self, VKs.call("shift", shape, so), Color(Color("2f6bff") if selected else ink, (1.0 if selected else 0.13) * a))
		# 卡面：顶上品阶淡色 → 白
		VKs.call("fill_vgrad", self, shape, Color(qc.lerp(Color.WHITE, 0.6), a), Color(1, 1, 1, a))
		# 底边品阶色条
		var bar_h := maxf(5.0, size.y * 0.045)
		VKs.call("fill_clip", self, PackedVector2Array([Vector2(0.0, size.y - bar_h), Vector2(size.x, size.y - bar_h), size, Vector2(0.0, size.y)]), shape, Color(qc, a))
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
				lbg = Color("ff962a")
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
			VKs.call("outline", self, shape, Color("2f6bff"), 3.5)
		else:
			VKs.call("outline", self, shape, Color(ink, 0.9) if hot else Color(qc, 0.55 * a) if tier >= 2 else Color(ink, 0.14 * a), 2.5 if hot else 2.0)
