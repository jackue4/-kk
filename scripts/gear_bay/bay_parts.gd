extends RefCounted
## 备战页改版的零件（bay_page.gd 用）：星空底、装备光球的画法、总览舞台（五件装备 + 本命传承绕着人转）、左侧页签、属性面板、
## 装备格、部位页签、详情卡、详情页中间上下浮动的那件。全是程序画（圆润层 vk_soft + 程序图标 vk_icons），装备图读 assets/ui/gear/。
## 星空上用暗色玻璃片 + 白字（像局内 HUD），详情卡是白卡（亮底深字，和晴空漫画的卡一致）。
## 2026-12-14 传承当第六个部位：格子 / 详情卡遇到传承（BayData.is_inh）换一套画法（品阶色、份数、熟练进度、四招）。
## 按钮字照样写在 Button.text（自检按字找），自己画的按钮把主题的字 / 底清空。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const BayData := preload("res://scripts/gear_bay/bay_data.gd")
const SKY_SHADER := preload("res://scripts/gear_bay/bay_sky.gdshader")
const Dr := preload("res://scripts/gear_bay/bay_draw.gd")

const TXT := Color(1, 1, 1, 0.94)
const TXT2 := Color(0.86, 0.89, 1.0, 0.72)
const GOOD := Color("27c07a")          # 详情卡（白底）里生效的套装行
const GOOD_DARK := Color("4ff0a8")     # 暗底上的「生效」绿
const ORB_R := 82.0                    # 总览里装备光球的半径（最前面那颗）


# ====================================================================
# 星空底
# ====================================================================

class StarSky:
	extends ColorRect
	var mat: ShaderMaterial

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		color = Color.WHITE
		mat = ShaderMaterial.new()
		mat.shader = SKY_SHADER
		material = mat
		resized.connect(func() -> void: mat.set_shader_parameter("view", size))

	func cam(pan: Vector2, zoom: float, warp: float, warp_c: Vector2) -> void:
		mat.set_shader_parameter("pan", pan)
		mat.set_shader_parameter("zoom", zoom)
		mat.set_shader_parameter("warp", warp)
		mat.set_shader_parameter("warp_c", warp_c)

	func tint(c: Color, k: float) -> void:
		mat.set_shader_parameter("tint", c)
		mat.set_shader_parameter("tint_k", k)

	func glow(c: Vector2, k: float) -> void:
		mat.set_shader_parameter("glow_c", c)
		mat.set_shader_parameter("glow_k", k)

	func lite(on: bool) -> void:
		mat.set_shader_parameter("lite", 1.0 if on else 0.0)


# ====================================================================
# 总览舞台：五件装备 + 本命传承绕着人转（椭圆轨道，靠后的小、暗、压在人后面）
# ====================================================================

class Stage:
	extends Control
	signal picked(slot: String)

	var data: BayData
	var center := Vector2(800, 520)      # 轨道中心（舞台坐标）
	var rx := 380.0
	var ry := 110.0
	var tilt := -0.1                     # 轨道整圈歪一点（左高右低），比水平的一圈有动势
	var base := 0.0                      # 轨道转到哪（弧度）
	var speed := TAU / 48.0              # 一圈 48 秒
	var spinning := true
	var focus_i := -1                    # 聚焦动画中的那颗（-1 = 没有）
	var focus_k := 0.0                   # 0..1：别的球 / 人淡出去，聚焦那颗的浮动 / 摆动收住
	var doll: Control                    # 中间的人（HeroDoll，可为空）
	var hover_i := -1
	var _t := 0.0
	var _front: Control                  # 前排的球画在人前面
	var _press := Vector2.ZERO
	var _pressing := false
	var _dragged := 0.0
	var _drag_v := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_front = Control.new()
		_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_front.draw.connect(_draw_front)

	func _ready() -> void:
		add_child(_front)

	func set_doll(d: Control) -> void:
		doll = d
		add_child(d)
		move_child(_front, -1)

	func _process(dt: float) -> void:
		_t += dt
		if spinning and not _pressing and focus_i < 0:
			base += speed * dt + _drag_v * dt
			_drag_v = lerpf(_drag_v, 0.0, minf(dt * 2.5, 1.0))
		_front.size = size
		queue_redraw()
		_front.queue_redraw()

	func slots() -> Array[String]:
		return data.slots()

	func count() -> int:
		return data.slots().size()

	func angle_of(i: int) -> float:
		return base + TAU * float(i) / float(count())

	## 前后：1 = 最前（轨道最下面），-1 = 最后
	func depth_of(i: int) -> float:
		return sin(angle_of(i))

	func scale_of(i: int) -> float:
		return lerpf(0.66, 1.0, (depth_of(i) + 1.0) * 0.5)

	func bob_of(i: int) -> float:
		var k := 1.0 - (focus_k if i == focus_i else 0.0)
		return sin(_t * 1.5 + float(i) * 1.3) * 9.0 * k

	## 第 i 颗的中心（舞台坐标，含浮动）
	func pos_of(i: int) -> Vector2:
		var a := angle_of(i)
		return center + Vector2(cos(a) * rx, sin(a) * ry).rotated(tilt) + Vector2(0.0, bob_of(i))

	func radius_of(i: int) -> float:
		return ORB_R * scale_of(i) * (1.0 + 0.06 * (1.0 if i == hover_i and focus_i < 0 else 0.0))

	func _alpha_of(i: int) -> float:
		var a := lerpf(0.62, 1.0, (depth_of(i) + 1.0) * 0.5)
		if focus_i >= 0 and i != focus_i:
			a *= clampf(1.0 - focus_k * 1.7, 0.0, 1.0)
		return a

	func _draw() -> void:
		# 轨道一圈淡淡的椭圆（后半在人后面）
		if focus_i < 0:
			_ring(true)
		for i in _order():
			if depth_of(i) < 0.0 and i != focus_i:
				_orb(self, i)

	func _draw_front() -> void:
		if focus_i < 0:
			_ring(false)
		for i in _order():
			if depth_of(i) >= 0.0 or i == focus_i:
				_orb(_front, i)

	func _ring(back: bool) -> void:
		var n := 48
		var pts := PackedVector2Array()
		for k in n + 1:
			var a := PI + PI * float(k) / float(n) if back else PI * float(k) / float(n)
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry).rotated(tilt))
		var ci: CanvasItem = self if back else _front
		ci.draw_polyline(pts, Color(0.75, 0.82, 1.0, 0.12 if back else 0.2), 2.0, true)

	## 画的先后：后面的先画
	func _order() -> Array[int]:
		var out: Array[int] = []
		for i in count():
			out.append(i)
		out.sort_custom(func(a: int, b: int) -> bool: return depth_of(a) < depth_of(b))
		return out

	func _orb(ci: CanvasItem, i: int) -> void:
		var slot: String = slots()[i]
		var it := data.worn_item(slot)
		var c := pos_of(i)
		var r := radius_of(i)
		var a := _alpha_of(i)
		var col := BayData.col_of(it) if not it.is_empty() else Color(0.6, 0.7, 1.0)
		var spin := sin(_t * 0.9 + float(i)) * 0.07 * (1.0 - (focus_k if i == focus_i else 0.0))
		var hi := 1.0 if i == hover_i and focus_i < 0 else 0.0
		Dr.draw_orb(ci, c, r, data.icon(it) if not it.is_empty() else null, col, a, _t + float(i), data.slot_tex(slot), hi, spin, BayData.slot_icon(slot))
		# 球下面一行小字：部位 · +等级 / 传承 · 名字（聚焦时淡掉）
		var la := a * (1.0 - focus_k) * lerpf(0.55, 1.0, (depth_of(i) + 1.0) * 0.5)
		if la > 0.02:
			var f := VK.title()
			var s := data.orb_label(slot)
			VK.text(ci, f, s, c.x, c.y + r + 26.0, 21, Color(1, 1, 1, 0.9 * la), 1, 5, Color(0.04, 0.05, 0.16, 0.7 * la))

	## 点到哪颗（前面的优先）；没点到 = -1
	func pick_at(p: Vector2) -> int:
		var best := -1
		var best_d := -INF
		for i in count():
			var r := radius_of(i) + 12.0
			if p.distance_to(pos_of(i)) <= r and depth_of(i) > best_d:
				best = i
				best_d = depth_of(i)
		return best

	func _gui_input(e: InputEvent) -> void:
		if focus_i >= 0:
			return
		if e is InputEventMouseMotion:
			var mm := e as InputEventMouseMotion
			if _pressing:
				var dx := mm.relative.x
				_dragged += absf(dx) + absf(mm.relative.y)
				base -= dx * 0.006
				_drag_v = -dx * 0.006 / maxf(get_process_delta_time(), 0.001) * 0.5
			var h := pick_at(mm.position)
			if h != hover_i:
				hover_i = h
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h >= 0 else Control.CURSOR_ARROW
		elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := e as InputEventMouseButton
			if mb.pressed:
				_pressing = true
				_press = mb.position
				_dragged = 0.0
				_drag_v = 0.0
			else:
				_pressing = false
				_drag_v = clampf(_drag_v, -2.5, 2.5)
				if _dragged < 16.0:
					var i := pick_at(mb.position)
					if i >= 0:
						picked.emit(slots()[i])
			accept_event()


# ====================================================================
# 左侧页签（总览 / 仓库）：菱形点 + 字，选中的字大一号、后面拖一道光
# ====================================================================

class RailTab:
	extends Button
	var en := ""
	var on := false

	func _init(txt: String, english: String) -> void:
		text = txt
		en = english
		Dr.bare(self)
		custom_minimum_size = Vector2(250, 66)
		size = custom_minimum_size
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var f := VK.title()
		var cy := size.y * 0.5
		var hov := is_hovered()
		if on:
			# 一道往右淡掉的光
			var g := PackedVector2Array([Vector2(10, cy - 24), Vector2(size.x, cy - 24), Vector2(size.x, cy + 24), Vector2(10, cy + 24)])
			draw_polygon(g, PackedColorArray([Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.2)]))
			draw_rect(Rect2(10, cy - 24, 4, 48), Color(VK.PINK, 0.95))
		Dr.diamond(self, Vector2(34, cy), 8.0 if on else 6.0, VK.PINK if on else Color(1, 1, 1, 0.6), on)
		var fs := 34 if on else 27
		VK.text(self, f, text, 56, cy - 2.0, fs, TXT if on or hov else TXT2, 0, 5, Color(0.03, 0.04, 0.14, 0.55))
		var tw := VK.text_w(f, text, fs)
		VK.text(self, f, en, 56 + tw + 12.0, cy + 4.0, 15, Color(1, 1, 1, 0.38 if on else 0.24))


# ====================================================================
# 总览右上角：属性面板（战力大字 + 各项属性 + 生效的套装）
# ====================================================================

class StatPanel:
	extends Control
	var rows: Array = []              # BayData.stats()
	var sets: Array = []              # BayData.active_sets()
	var pw: Label                     # 战力数字（滚数用）
	var pw_delta: Label
	const PAD := 22.0
	const HEAD_H := 112.0
	const ROW_H := 37.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		pw = VK.label("0", 50, VK.LIME, true)
		VK.outlined(pw, 6, Color(0.03, 0.04, 0.14, 0.6))
		add_child(pw)
		pw_delta = VK.label("", 26, VK.LIME, true)
		VK.outlined(pw_delta, 5, Color(0.03, 0.04, 0.14, 0.7))
		pw_delta.modulate.a = 0.0
		add_child(pw_delta)

	func set_data(r: Array, s: Array) -> void:
		rows = r
		sets = s
		queue_redraw()

	## 按现在的内容要多高（宽 w）
	func need_h(w: float) -> float:
		var h := HEAD_H + float(rows.size()) * ROW_H + 10.0
		if not sets.is_empty():
			h += 46.0
			for st: Dictionary in sets:
				h += _set_h(st, w) + 6.0
		return h + PAD

	func _set_h(st: Dictionary, w: float) -> float:
		var f := VK.body()
		var s := _set_text(st)
		return f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w - PAD * 2.0 - 30.0, 19).y

	func _set_text(st: Dictionary) -> String:
		return "%s %d件：%s" % [str(st["name"]), int(st["n"]), str(st["text"])]

	## 战力数字右对齐、宽度固定（滚数时字宽在变，别让它左右跳）
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			pw.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var h := pw.get_minimum_size().y
			pw.size = Vector2(size.x * 0.6, h)
			pw.position = Vector2(size.x - PAD - pw.size.x, 82.0 - h * 0.5)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		Dr.glass(self, r, 24.0)
		var f := VK.title()
		var b := VK.body()
		VK.text(self, f, "属性", PAD, 40.0, 30, TXT)
		VK.text(self, f, "ATTRIBUTES", PAD + VK.text_w(f, "属性", 30) + 12.0, 44.0, 15, Color(1, 1, 1, 0.35))
		VKIcons.draw(self, "power", Rect2(PAD, 70.0, 26, 26), VK.LIME, VK.YELLOW)
		VK.text(self, b, "战力", PAD + 34.0, 84.0, 22, TXT2)
		draw_line(Vector2(PAD, HEAD_H - 4.0), Vector2(size.x - PAD, HEAD_H - 4.0), Color(1, 1, 1, 0.12), 1.5, true)
		var y := HEAD_H + 6.0
		for row: Dictionary in rows:
			var cy := y + ROW_H * 0.5
			VKIcons.draw(self, str(row["icon"]), Rect2(PAD, cy - 11.0, 22, 22), Color(0.78, 0.84, 1.0, 0.9), VK.PINK)
			VK.text(self, b, str(row["name"]), PAD + 34.0, cy, 21, TXT2)
			var vw := VK.text(self, f, str(row["val"]), size.x - PAD, cy, 24, TXT, 2)
			var add := str(row["add"])
			if add != "":
				VK.text(self, f, add, size.x - PAD - vw - 12.0, cy + 1.0, 18, GOOD_DARK, 2)
			y += ROW_H
		if not sets.is_empty():
			y += 10.0
			draw_line(Vector2(PAD, y), Vector2(size.x - PAD, y), Color(1, 1, 1, 0.12), 1.5, true)
			VK.text(self, f, "套装效果", PAD, y + 22.0, 22, TXT)
			y += 46.0
			for st: Dictionary in sets:
				var h := _set_h(st, size.x)
				VKIcons.draw(self, "check", Rect2(PAD, y + 3.0, 20, 20), GOOD_DARK, GOOD_DARK)
				var col: Color = (st["col"] as Color).lerp(Color.WHITE, 0.35)
				draw_multiline_string(b, Vector2(PAD + 30.0, y + b.get_ascent(19)), _set_text(st), HORIZONTAL_ALIGNMENT_LEFT,
						size.x - PAD * 2.0 - 30.0, 19, -1, col)
				y += h + 6.0


# ====================================================================
# 装备格（详情页左边 / 仓库页）：品质渐变底、大图、底下一条「星 + 等级」，穿着的右上角一枚粉圈小人，新的一枚黄「新」
# ====================================================================

class Tile:
	extends Button
	var it: Dictionary = {}
	var tex: Texture2D
	var worn := false
	var sel := false
	var picking := false     # 批量分解：点一下 = 选上 / 取消，右上角一个勾
	var picked := false
	var dim := false         # 批量分解里选不了的（上了锁）：压暗
	var _hov := 0.0

	func _init(item: Dictionary, t: Texture2D, w := 110.0, h := 132.0) -> void:
		it = item
		tex = t
		text = str(item.get("name", ""))
		Dr.bare(self)
		custom_minimum_size = Vector2(w, h)
		size = custom_minimum_size
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func set_sel(v: bool) -> void:
		if sel != v:
			sel = v
			queue_redraw()

	func _draw() -> void:
		var q := BayData.tier_of(it)
		var qc := BayData.col_of(it)
		var inh := BayData.is_inh(it)
		var r := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		if sel:
			VKSoft.soft(self, r.get_center(), r.size * 0.78, Color(1, 1, 1, 0.38))
		VKSoft.shadow(self, r, 14.0, 0.0, 10.0, Color(0, 0, 0.08, 0.3), Vector2(0, 5))
		var pts := VKSoft.rr(r, 14.0)
		VKSoft.fill_v(self, pts, qc.lerp(Color.WHITE, 0.22), qc.darkened(0.32))
		# 斜着一道淡光 + 一圈淡环（让底不平）
		draw_circle(r.get_center() + Vector2(0, -10), r.size.x * 0.38, Color(1, 1, 1, 0.1), false, 2.0, true)
		if tex != null:
			var s := r.size.x * 0.86
			draw_texture_rect(tex, Rect2(Vector2(r.get_center().x - s * 0.5, r.position.y + 2.0), Vector2(s, s)), false)
		# 底条
		var bh := 30.0
		var br := Rect2(Vector2(r.position.x, r.end.y - bh), Vector2(r.size.x, bh))
		VKSoft.fill_v(self, VKSoft.rr(br, Vector4(0, 0, 14, 14)), Color(0.02, 0.03, 0.1, 0.5), Color(0.02, 0.03, 0.1, 0.66))
		Dr.stars(self, Vector2(br.position.x + 8.0, br.position.y + (10.0 if inh else 9.0)), q, 9.0 if inh else 11.0, VK.YELLOW, 1.0)
		# 右下：强化等级；人物等级不够穿的写红色「Lv.要求」；传承写熟练等级
		var il := int(it.get("ilv", 1))
		if inh:
			VK.text(self, VK.title(), "Lv%d" % BayData.lv_of(it), br.end.x - 8.0, br.get_center().y, 18, TXT, 2)
		elif BayData.plv() < il:
			VK.text(self, VK.title(), "Lv.%d" % il, br.end.x - 8.0, br.get_center().y, 17, Color("ff6b7d"), 2)
		else:
			VK.text(self, VK.title(), "+%d" % BayData.lv_of(it), br.end.x - 8.0, br.get_center().y, 19, TXT, 2)
		VK.outline(self, pts, Color(1, 1, 1, 0.95) if sel else (Color(1, 1, 1, 0.45) if is_hovered() else Color(1, 1, 1, 0.16)), 3.0 if sel else 1.5)
		# 角标
		if worn:
			var c := Vector2(r.end.x - 14.0, r.position.y + 14.0)
			draw_circle(c, 15.0, Color.WHITE, true, -1.0, true)
			draw_circle(c, 12.5, VK.PINK, true, -1.0, true)
			VKIcons.draw(self, "hero", Rect2(c - Vector2(8, 8), Vector2(16, 16)), Color.WHITE, Color.WHITE)
		elif bool(it.get("new", false)) and not picking:
			VK.tag(self, Vector2(r.end.x - 36.0, r.position.y + 4.0), "新", VK.YELLOW, VK.INK, 15, 22.0)
		# 左上：未鉴定的签、上了锁的小锁；传承 = 份数（「×N」，永久写「永久」，0 份不写）
		var lx := r.position.x + 5.0
		if inh:
			var cp := BayData.Store.cnt(BayData.inh_id(it))
			var perm := BayData.Store.perm(BayData.inh_id(it))
			if perm or cp > 0:
				VK.tag(self, Vector2(lx, r.position.y + 5.0), "永久" if perm else "×%d" % cp, Color(0.02, 0.03, 0.1, 0.62), VK.WHITE, 14, 22.0)
			return
		if bool(it.get("unid", false)):
			lx += VK.tag(self, Vector2(lx, r.position.y + 5.0), "未鉴定", VK.LIME, VK.INK, 13, 20.0).x + 4.0
		if bool(it.get("lk", false)):
			draw_circle(Vector2(lx + 10.0, r.position.y + 15.0), 11.0, Color(0.02, 0.03, 0.1, 0.6), true, -1.0, true)
			VKIcons.draw(self, "lock", Rect2(Vector2(lx + 3.0, r.position.y + 8.0), Vector2(14, 14)), VK.WHITE, VK.WHITE)
		if picking:
			_draw_pick(r, pts)

	## 批量分解：选上的粉框 + 右上粉底白勾；没选的右上一个空圈；选不了的整格压暗
	func _draw_pick(r: Rect2, pts: PackedVector2Array) -> void:
		if dim:
			draw_colored_polygon(pts, Color(0.02, 0.03, 0.1, 0.55))
			return
		var c := Vector2(r.end.x - 16.0, r.position.y + 16.0)
		if picked:
			draw_colored_polygon(pts, Color(VK.PINK, 0.16))
			VK.outline(self, pts, VK.PINK, 4.0)
			draw_circle(c, 15.0, Color.WHITE, true, -1.0, true)
			draw_circle(c, 12.5, VK.PINK, true, -1.0, true)
			VKIcons.draw(self, "check", Rect2(c - Vector2(8, 8), Vector2(16, 16)), Color.WHITE, Color.WHITE)
		else:
			draw_circle(c, 13.0, Color(0.02, 0.03, 0.1, 0.45), true, -1.0, true)
			draw_circle(c, 13.0, Color(1, 1, 1, 0.85), false, 2.5, true)


# ====================================================================
# 部位页签（详情页左上：五个部位的剪影，快速切换）
# ====================================================================

class TypeBtn:
	extends Button
	var slot := ""
	var tex: Texture2D
	var on := false

	func _init(s: String, t: Texture2D, w := 84.0) -> void:
		slot = s
		tex = t
		text = BayData.slot_name(s)
		Dr.bare(self)
		custom_minimum_size = Vector2(w, 74)
		size = custom_minimum_size
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		if on:
			VKSoft.shadow(self, r, 16.0, 0.0, 10.0, Color(VK.PINK_D, 0.45), Vector2(0, 5))
			VKSoft.fill_v(self, VKSoft.rr(r, 16.0), VK.PINK.lightened(0.12), VK.PINK_D)
		elif is_hovered():
			VKSoft.fill_v(self, VKSoft.rr(r, 16.0), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.08))
		if tex != null:
			var s := r.size.y * 0.78
			draw_texture_rect(tex, Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, 1.0 if on else 0.62))
		elif BayData.slot_icon(slot) != "":
			var s2 := r.size.y * 0.6
			var ic := Color(1, 1, 1, 1.0 if on else 0.62)
			VKIcons.draw(self, BayData.slot_icon(slot), Rect2(r.get_center() - Vector2(s2, s2) * 0.5, Vector2(s2, s2)), ic, ic)


# ====================================================================
# 详情页中间：上下浮动的那件；换部位 / 换一件时旧的往一边飞走、新的从另一边弹进来
# ====================================================================

class BigGear:
	extends Control
	var center := Vector2(800, 480)
	var r := 150.0
	var en := ""                      # 身后一行巨大的淡英文（部位）
	var cur := {}                     # {tex, col, ghost}
	var old := {}
	var swap_u := 1.0                 # 0..1：换的进度
	var swap_dir := 1.0               # 1 = 新的从右边进
	var bob_on := true
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		if not visible:
			return
		_t += dt
		queue_redraw()

	func reset_bob() -> void:
		_t = 0.0

	func show_item(tex: Texture2D, col: Color, ghost: Texture2D, dir := 0.0, gicon := "") -> void:
		if dir == 0.0 or cur.is_empty():
			cur = {"tex": tex, "col": col, "ghost": ghost, "gicon": gicon}
			old = {}
			swap_u = 1.0
			return
		old = cur
		cur = {"tex": tex, "col": col, "ghost": ghost, "gicon": gicon}
		swap_dir = dir
		swap_u = 0.0
		var tw := VKFx.tween(self)
		tw.tween_property(self, "swap_u", 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func bob() -> float:
		return sin(_t * 2.2) * 14.0 if bob_on else 0.0

	func _draw() -> void:
		var f := VK.title()
		if en != "":
			VK.text(self, f, en, center.x, center.y + 8.0, 150, Color(1, 1, 1, 0.05), 1)
		# 脚下一团光（浮着的感觉：越往上越淡）
		var by := bob()
		VKSoft.soft(self, center + Vector2(0, r * 1.22), Vector2(r * 0.95 - by * 1.2, r * 0.2), Color(0.7, 0.8, 1.0, 0.22 - by * 0.004))
		var u := swap_u
		if not old.is_empty() and u < 1.0:
			var e := u
			var oc := center + Vector2(-swap_dir * 320.0 * e, by)
			_one(old, oc, r * lerpf(1.0, 0.45, e), 1.0 - e, -swap_dir * e * 1.2)
		if not cur.is_empty():
			var e2 := u
			var nk := lerpf(0.55, 1.0, e2) if u < 1.0 else 1.0
			var nc := center + Vector2(swap_dir * 300.0 * (1.0 - e2), by)
			_one(cur, nc, r * nk, clampf(e2 * 1.6, 0.0, 1.0) if u < 1.0 else 1.0, swap_dir * (1.0 - e2) * 0.8 + sin(_t * 1.1) * 0.05)

	func _one(d: Dictionary, c: Vector2, rr: float, a: float, spin: float) -> void:
		Dr.draw_orb(self, c, rr, d.get("tex") as Texture2D, d.get("col", Color.WHITE) as Color, a, _t, d.get("ghost") as Texture2D, 0.0, spin, str(d.get("gicon", "")))


# ====================================================================
# 详情卡（右边）：品质色的题头（名字 / 部位 / 主词条大字 / 星 / 等级）+ 白卡（副词条、套装两档、一句说明）
# ====================================================================

class Card:
	extends Control
	var data: BayData
	var it: Dictionary = {}
	var slot := ""
	const PAD := 24.0
	const HEAD_H := 214.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_item(d: BayData, item: Dictionary, s: String) -> void:
		data = d
		it = item
		slot = s
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var f := VK.title()
		var b := VK.body()
		var q := BayData.tier_of(it) if not it.is_empty() else -1
		var qc := BayData.col_of(it) if q >= 0 else Color(0.45, 0.5, 0.65)
		VKSoft.shadow(self, r, 24.0, 0.0, 28.0, Color(0, 0, 0.08, 0.4), Vector2(0, 14))
		var body := VKSoft.rr(r, 24.0)
		VKSoft.fill_v(self, body, VK.WHITE, Color("eef2f9"))
		# 题头
		var hr := Rect2(Vector2.ZERO, Vector2(size.x, HEAD_H))
		var hp := VKSoft.rr(hr, Vector4(24, 24, 0, 0))
		VKSoft.fill_v(self, hp, qc.lightened(0.08), qc.darkened(0.38))
		VK.halftone(self, Rect2(size.x * 0.45, 0, size.x * 0.55, HEAD_H), 12.0, Color(1, 1, 1, 0.1))
		VK.text(self, f, BayData.slot_en(slot), size.x - PAD + 6.0, HEAD_H - 38.0, 64, Color(1, 1, 1, 0.1), 2)
		if it.is_empty():
			VK.text(self, f, BayData.slot_name(slot), PAD, 48.0, 34, VK.WHITE)
			VK.text(self, b, "还没有传承灵丹 · 启灵或碎片合成可得" if slot == BayData.INH else "还没有这个部位的装备", PAD, HEAD_H + 50.0, 22, VK.SOFT)
			return
		if BayData.is_inh(it):
			_draw_inh(f, b, q)
			return
		var nm := str(it.get("name", ""))
		var name_fs := VK.fit_fs(f, nm, 34, size.x - PAD * 2.0 - (34.0 if data.is_locked(it) else 0.0), 22)
		VK.text(self, f, nm, PAD, 44.0, name_fs, VK.WHITE)
		VK.text(self, b, data.card_sub(it), PAD, 82.0, 20, Color(1, 1, 1, 0.82))
		if data.is_locked(it):
			VKIcons.draw(self, "lock", Rect2(size.x - PAD - 26.0, 30.0, 26, 26), VK.WHITE, VK.WHITE)
		var ml: Array = data.main_line(it)
		if not ml.is_empty():
			VK.text(self, b, str(ml[1]), PAD, 116.0, 20, Color(1, 1, 1, 0.78))
			VK.text(self, f, str(ml[2]), PAD, 152.0, 46, VK.WHITE)
		var sw: float = Dr.stars(self, Vector2(PAD, HEAD_H - 34.0), q, 22.0, VK.YELLOW, 3.0)
		var lv := "+%d" % BayData.lv_of(it)
		VK.tag(self, Vector2(PAD + sw + 14.0, HEAD_H - 37.0), lv, Color(0.02, 0.03, 0.1, 0.55), VK.WHITE, 18, 28.0)
		# 白卡部分
		var y := HEAD_H + 18.0
		var sv: Dictionary = data.salvage_view(it)
		var bottom := size.y - (142.0 if bool(sv["show"]) else 104.0)          # 底下留给「已装备」/「分解可得」和按钮
		for sl: Array in data.sub_lines(it):
			var cy := y + 17.0
			draw_circle(Vector2(PAD + 6.0, cy), 4.0, VK.INK2, true, -1.0, true)
			VK.text(self, b, str(sl[1]), PAD + 20.0, cy, 22, VK.INK2)
			VK.text(self, f, str(sl[2]), size.x - PAD, cy, 24, VK.INK, 2)
			y += 38.0
		var si: Dictionary = data.set_info(it)
		if not si.is_empty():
			y += 6.0
			draw_line(Vector2(PAD, y), Vector2(size.x - PAD, y), VK.LINE, 1.5, true)
			y += 12.0
			var sc: Color = (si["col"] as Color).darkened(0.12)
			var tw := VK.text(self, f, "%s套装" % str(si["name"]), PAD, y + 15.0, 24, sc)
			VK.text(self, b, "(%d/4)" % int(si["have"]), PAD + tw + 10.0, y + 16.0, 20, VK.SOFT)
			y += 38.0
			for ln: Array in si["lines"]:
				var on := bool(ln[2])
				var s := "%d件套：%s" % [int(ln[0]), str(ln[1])]
				var w := size.x - PAD * 2.0 - 28.0
				var h := b.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, 21).y
				if y + h > bottom:
					break
				if on:
					VKIcons.draw(self, "check", Rect2(PAD, y + 4.0, 20, 20), GOOD, GOOD)
				else:
					draw_circle(Vector2(PAD + 10.0, y + 14.0), 7.0, VK.LINE, false, 2.0, true)
				draw_multiline_string(b, Vector2(PAD + 28.0, y + b.get_ascent(21)), s, HORIZONTAL_ALIGNMENT_LEFT, w, 21, -1, GOOD if on else VK.MUTE)
				y += h + 8.0
		var bl := data.blurb(it)
		if bl != "":
			var w2 := size.x - PAD * 2.0
			var h2 := b.get_multiline_string_size(bl, HORIZONTAL_ALIGNMENT_LEFT, w2, 19).y
			if y + 10.0 + h2 <= bottom:
				draw_multiline_string(b, Vector2(PAD, y + 10.0 + b.get_ascent(19)), bl, HORIZONTAL_ALIGNMENT_LEFT, w2, 19, -1, VK.MUTE)
		# 底：穿着的写「已装备」
		if data.is_worn(it):
			var cy2 := size.y - 52.0
			draw_circle(Vector2(PAD + 16.0, cy2), 16.0, VK.PINK, true, -1.0, true)
			VKIcons.draw(self, "hero", Rect2(Vector2(PAD + 6.0, cy2 - 10.0), Vector2(20, 20)), Color.WHITE, Color.WHITE)
			VK.text(self, b, "已装备", PAD + 40.0, cy2, 22, VK.INK2)
		elif bool(sv["show"]):
			_draw_salv_line(f, b, size.y - 118.0, str(sv["sub"]))

	## 按钮上面一行：分解可得 ◆ 灵阶碎片 ×3（本阶色）；上了锁的写「已上锁 · 不能分解」
	func _draw_salv_line(f: Font, b: Font, cy: float, sub: String) -> void:
		draw_line(Vector2(PAD, cy - 22.0), Vector2(size.x - PAD, cy - 22.0), VK.LINE, 1.5, true)
		if data.is_locked(it):
			VKIcons.draw(self, "lock", Rect2(PAD, cy - 10.0, 20, 20), VK.MUTE, VK.MUTE)
			VK.text(self, b, "已上锁 · 不能分解", PAD + 28.0, cy, 19, VK.MUTE)
			return
		var t := int(BayData.salvage_yield(it)[0])
		var col := BayData.shard_ink(t)
		var x := PAD + VK.text(self, b, "分解可得", PAD, cy, 19, VK.MUTE) + 10.0
		VKIcons.draw(self, "gem", Rect2(x, cy - 11.0, 22, 22), col, BayData.Defs.tier_col(t))
		VK.text(self, f, sub, x + 28.0, cy, 21, col)

	## 传承的卡：题头（名字 / 传承 · 品阶 · 类型 / 熟练等级大字 / 星 / 份数）+ 熟练进度条 + 四招（E Z Q R）+ 一句说明，本命的底下写「本命传承」
	func _draw_inh(f: Font, b: Font, q: int) -> void:
		var nm := str(it.get("name", ""))
		VK.text(self, f, nm, PAD, 44.0, VK.fit_fs(f, nm, 34, size.x - PAD * 2.0, 22), VK.WHITE)
		VK.text(self, b, data.card_sub(it), PAD, 82.0, 20, Color(1, 1, 1, 0.82))
		var ml: Array = data.main_line(it)
		VK.text(self, b, str(ml[1]), PAD, 116.0, 20, Color(1, 1, 1, 0.78))
		VK.text(self, f, str(ml[2]), PAD, 152.0, 46, VK.WHITE)
		var sw: float = Dr.stars(self, Vector2(PAD, HEAD_H - 34.0), q, 22.0, VK.YELLOW, 3.0)
		var cp := data.inh_copies(it)
		if cp != "":
			VK.tag(self, Vector2(PAD + sw + 14.0, HEAD_H - 37.0), cp, Color(0.02, 0.03, 0.1, 0.55), VK.WHITE, 18, 28.0)
		var y := HEAD_H + 20.0
		var bottom := size.y - 104.0
		# 熟练进度
		var fr := data.inh_frac(it)
		VK.text(self, b, "熟练进度", PAD, y + 12.0, 20, VK.INK2)
		var pct := "%d%%" % int(roundf(fr * 100.0))
		var pw := VK.text(self, f, pct, size.x - PAD, y + 12.0, 20, VK.INK, 2)
		var bx := PAD + 96.0
		var bar := Rect2(Vector2(bx, y + 5.0), Vector2(size.x - PAD - pw - 12.0 - bx, 14.0))
		VKSoft.fill_v(self, VKSoft.rr(bar, 7.0), Color("e4e8f0"), Color("d9dee8"))
		if fr > 0.001:
			var fb := Rect2(bar.position, Vector2(maxf(bar.size.x * fr, 14.0), bar.size.y))
			VKSoft.fill_v(self, VKSoft.rr(fb, 7.0), VK.BLUE.lightened(0.15), VK.BLUE)
		y += 40.0
		# 四招
		var sk: Array = data.inh_skills(it)
		if not sk.is_empty():
			draw_line(Vector2(PAD, y), Vector2(size.x - PAD, y), VK.LINE, 1.5, true)
			y += 12.0
			VK.text(self, f, "招式", PAD, y + 14.0, 22, VK.INK)
			y += 34.0
			for row: Dictionary in sk:
				if y + 40.0 > bottom:
					break
				var open := bool(row["open"])
				var awake := bool(row["awake"])
				var kr := Rect2(Vector2(PAD, y + 4.0), Vector2(40.0, 30.0))
				VKSoft.fill_v(self, VKSoft.rr(kr, 8.0), VK.INK if open else Color("d3d9e5"), VK.INK2 if open else Color("c7cedb"))
				VK.text(self, f, str(row["key"]), kr.get_center().x, kr.get_center().y, 19, VK.WHITE if open else VK.MUTE, 1)
				var right := 0.0
				if not open:
					right = VK.text(self, f, "Lv %d 解锁" % int(row["unlock"]), size.x - PAD, y + 19.0, 18, VK.MUTE, 2) + 10.0
				elif awake:
					right = VK.tag(self, Vector2(size.x - PAD - 40.0, y + 6.0), "觉", VK.LIME, VK.INK, 17, 26.0).x + 10.0
				var sn := str(row["name"])
				var fs := VK.fit_fs(b, sn, 22, size.x - PAD * 2.0 - 56.0 - right, 15)
				VK.text(self, b, sn, PAD + 54.0, y + 19.0, fs, (VK.BLUE if awake else VK.INK) if open else VK.MUTE)
				y += 40.0
		var bl := data.blurb(it)
		if bl != "":
			var w2 := size.x - PAD * 2.0
			var h2 := b.get_multiline_string_size(bl, HORIZONTAL_ALIGNMENT_LEFT, w2, 19).y
			if y + 10.0 + h2 <= bottom:
				draw_multiline_string(b, Vector2(PAD, y + 10.0 + b.get_ascent(19)), bl, HORIZONTAL_ALIGNMENT_LEFT, w2, 19, -1, VK.MUTE)
		if data.is_worn(it):
			var cy2 := size.y - 52.0
			draw_circle(Vector2(PAD + 16.0, cy2), 16.0, VK.PINK, true, -1.0, true)
			VKIcons.draw(self, "inherit", Rect2(Vector2(PAD + 6.0, cy2 - 10.0), Vector2(20, 20)), Color.WHITE, Color.WHITE)
			VK.text(self, b, "本命传承", PAD + 40.0, cy2, 22, VK.INK2)
