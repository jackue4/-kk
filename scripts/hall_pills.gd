extends CanvasLayer
## 主城底部的「渡劫突破」条（节点名还叫 HallPills：main.gd 建、觉醒 / 法诀页 / 自检都按这个名字找它）。
## 来历：2026-11-20 起这里是「一键服丹」（吃洞府仓库里的修为丹）；2026-12-03 瓶颈时主按钮改成「渡劫突破」。
## 2026-12-04 丹药改版（用户：「我不要做吃丹这种玩法了，我想做大世界打怪升级……唯一可以保留的丹药，就是突破用的」）：
##   修为丹 / 回春丹 / 一键服丹全删，修为只从杀怪（当场涨）和离线收益来。这条只在主城里、修为到了大境界瓶颈时出现：
##   · 上面一行「渡劫所需」—— 破境丹 有 / 要、灵石 有 / 要；
##   · 左边「X期 · 修为 Lv.x　已满 · 结转 +N」+ 一道满格的条，右边主按钮「渡劫突破」；
##     都够 → 点了就地起劫（hub_hall.gd 的 start_break_here）；不够 → 点了在头上飘一行缺什么、去哪弄。键盘 H 同样。
##   · 第一次到瓶颈（炼气修为满）送一颗筑基丹（Prog.gift_first_key，每个存档一次）。
##   不在瓶颈时整条藏起来（主城不留常驻的大按钮；修为进度看左上的玩家牌）。老大厅（试剑台）没有主城那套渡劫结算，不出现。
##   擂台对战、雷劫 / 结婴演出、择境 / 洞府界面开着时也藏。
## 2026-12-08「晴空漫画」换风格（_tasks/vivid/STYLE.md；用户：「二游，漫画风，轻松明亮，简约，高饱和，有设计感……GUI 动效流畅」）：
##   · 底：深色斜切片 + 白细边 + 左边一道粉条 + 硬投影（局内暗底）；
##   · 材料行：「▌渡劫所需 //」小题 + 两枚斜签 —— 够了 = 白签墨字 + 青勾，缺 = 深色签粉描边 + 粉叉；
##   · 境界行：得意黑白字墨描边 + 蓝色斜切条（满格，右端写 MAX；材料齐了整条呼吸）；
##   · 主按钮：粉色立体斜切钮（vk_button：右下黄绿三角 + 箭头 + 隔几秒扫一道光 + 黄绿「GO!」角标上下浮），材料不足时整颗灰（照样能点：点了提示缺什么）；
##   · 动效：整条出现时从下面弹上来、材料签依次冒出来；材料凑齐的那一下按钮弹一下 + 一圈黄绿往外扩；某一项从缺变够，那枚签弹一下。
## 按钮的字照旧写在 _btn.text 里（自检读它：「渡劫突破」/「渡劫突破 · 材料不足」）。
## 画法：底板 / 小题 / 材料签 / 修为条 / 主按钮都画进合批的笔（scripts/vivid/hud_pen.gd，一个画布一次绘制调用）——
##   兼容渲染器（网页 / 手机）里每块多边形 / 抗锯齿描边各算一次绘制调用，照 vk_button / vk_bar / 斜切底板直接画，这一条露着时要 ~83 次。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
const Sfx := preload("res://scripts/sfx.gd")
const Tribulation := preload("res://scripts/tribulation.gd")
const YuanCine := preload("res://scripts/yuanying_cine.gd")
const Unl := preload("res://scripts/unlocks.gd")          # 坊市开没开（缺破境丹时提示去哪弄）
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const HKP := preload("res://scripts/vivid/hud_pen.gd")

var main: Node                  # main.gd（看 level / level_ui 判断是不是在大厅）
var player: Node3D
var font: Font
var touch := false

var _bar: PanelContainer
var _lab: Label
var _exp: Control               # FullBar（满格的修为条）
var _btn: Button                # PillBtn（vk_button.gd 的子类：材料不足时整颗灰）
var _mats: HBoxContainer        # 条上面那一行「渡劫所需」
var _head: Control
var _mat_key: Chip
var _mat_ls: Chip
var _fx: Control                # 一圈圈往外扩的环挂这里（不挂进容器，免得被排版）
var _mat_to := -1               # 这一行现在写的是通往哪个境界的（换了才重排图标）
var _break_mode := false        # 正在显示（修为到了瓶颈、在主城里）
var _ready_was := false
var _in_t := 1.0                # 出现后过了几秒（从下面弹上来）
var _float_n := 0


## 主按钮：vk_button 的粉色立体钮；dim = 材料不足（整颗灰，但照样能点 —— 点了提示缺什么）
## 画法照 vk_button 的 _draw（底座 / 卡面 / 高光 / 黄绿角 / 扫光 / 字 + 箭头 + 英文小字 / GO! 角标），只是画进合批的笔
class PillBtn extends "res://scripts/vivid/vk_button.gd":
	const HKP := preload("res://scripts/vivid/hud_pen.gd")
	var dim := false

	func _colors() -> Array:
		if dim:
			return [Color(0.4, 0.43, 0.5), Color(0.22, 0.24, 0.29), Color(1, 1, 1, 0.82), Color(0, 0, 0, 0)]
		return super._colors()

	static func _clip(p: RefCounted, a: PackedVector2Array, b: PackedVector2Array, col: Color) -> void:
		for part: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
			p.call("poly", part, col)

	func _draw() -> void:
		var cs := _colors()
		var face: Color = cs[0]
		var base: Color = cs[1]
		var fg: Color = cs[2]
		var line: Color = cs[3]
		var mode := get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		if _hover > 0.0:
			face = face.lerp(VK.WHITE, 0.12 * _hover)
		var p := HKP.Pen.new()
		var sink := depth * 0.75 if down else 0.0
		var fr := Rect2(Vector2(0.0, sink), Vector2(size.x, size.y - depth))
		var pts := VK.para(fr, skew)
		p.poly(VK.para(Rect2(Vector2(0.0, depth), Vector2(size.x, size.y - depth)), skew), base)
		p.poly(pts, face)
		_clip(p, VK.para(Rect2(fr.position, Vector2(fr.size.x, fr.size.y * 0.42)), skew), pts, Color(1, 1, 1, 0.13))
		if line.a > 0.0:
			p.outline(pts, line, 1.5)
		if corner:
			var t := minf(fr.size.y * 0.36, 22.0)
			var br := fr.end - Vector2(fr.size.y * skew, 0.0)
			p.poly(PackedVector2Array([br, br - Vector2(t, 0.0), br + Vector2(skew * t, -t)]), VK.LIME)
		if shine:
			var u := fmod(_shine_t, 2.6) / 0.55
			if u < 1.0:
				var x := lerpf(-fr.size.y, fr.size.x + fr.size.y, u)
				_clip(p, PackedVector2Array([Vector2(x, fr.end.y), Vector2(x + fr.size.y * 0.5, fr.position.y),
						Vector2(x + fr.size.y * 0.5 + 22.0, fr.position.y), Vector2(x + 22.0, fr.end.y)]), pts, Color(1, 1, 1, 0.32))
		var f := VK.title()
		var cy := fr.get_center().y - (5.0 if sub != "" else 0.0)
		var tw := VK.text_w(f, text, fs)
		var aw := float(fs) * 0.85 if arrow else 0.0
		var x0 := (fr.size.x - tw - (aw + 12.0 if arrow else 0.0)) * 0.5
		p.text(f, text, x0, cy, fs, fg)
		if arrow:
			# 「→」：照 vk_icons 的 arrow 比例
			var ar := Rect2(Vector2(x0 + tw + 12.0, cy - aw * 0.5), Vector2(aw, aw))
			var q := PackedVector2Array()
			for v: Vector2 in [Vector2(0.1, 0.42), Vector2(0.56, 0.42), Vector2(0.56, 0.22), Vector2(0.92, 0.5), Vector2(0.56, 0.78), Vector2(0.56, 0.58), Vector2(0.1, 0.58)]:
				q.append(ar.position + v * ar.size)
			p.poly(q, fg)
		if sub != "":
			p.text(f, sub, fr.size.x * 0.5, cy + float(fs) * 0.62 + 4.0, maxi(int(fs * 0.42), 11), Color(fg, 0.7), 1)
		if badge != "":
			var bf := maxi(int(fs * 0.5), 13)
			var bw := VK.text_w(f, badge, bf) + 18.0
			var bh := float(bf) + 10.0
			var bp := Vector2(size.x - bw - 4.0, -bh * 0.55 + sin(_t * 4.0) * 2.0)
			p.poly(VK.para(Rect2(bp + Vector2(2, 3), Vector2(bw, bh))), Color(VK.INK, 0.5))
			p.poly(VK.para(Rect2(bp, Vector2(bw, bh))), badge_col)
			p.text(f, badge, bp.x + bw * 0.5, bp.y + bh * 0.5, bf, VK.INK if badge_col == VK.LIME or badge_col == VK.YELLOW else VK.WHITE, 1)
		p.flush(self)


## 满格的修为条（瓶颈时永远是满的）：蓝色斜切条 + 分格 + 上半提亮 + 右端黄绿一截 + 「MAX」；
## 材料齐了整条呼吸（只改 modulate，不重画）
class FullBar extends Control:
	const VK := preload("res://scripts/vivid/vk.gd")
	const HKP := preload("res://scripts/vivid/hud_pen.gd")
	var col := VK.BLUE
	var segs := 10
	var text_r := "MAX"
	var pulse := 0.0
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## 同 vk_bar 的接口（这里永远满格，只管重画一次）
	func set_value(_v: float, _flash := true) -> void:
		pass

	func _process(dt: float) -> void:
		if pulse > 0.0:
			_t += dt
			var k := (0.5 + 0.5 * sin(_t * 4.0)) * pulse
			modulate = Color(1.0 + 0.3 * k, 1.0 + 0.3 * k, 1.0 + 0.3 * k)
		elif modulate != Color.WHITE:
			modulate = Color.WHITE

	func _draw() -> void:
		var p := HKP.Pen.new()
		var r := Rect2(Vector2.ZERO, size)
		var k := VK.SKEW
		var d := r.size.y * k
		var w := r.size.x
		var h := r.size.y
		p.poly(VK.para(r.grow(2.5), k), VK.INK)
		p.poly(VK.para(r, k), col)
		p.poly(PackedVector2Array([Vector2(d, 0.0), Vector2(w, 0.0), Vector2(w - d * 0.45, h * 0.45), Vector2(d * 0.55, h * 0.45)]), col.lightened(0.22))
		for i in range(1, segs):
			var u := float(i) / float(segs)
			var xt := d + u * (w - d)
			var xb := u * (w - d)
			p.poly(PackedVector2Array([Vector2(xt - 1.0, 0.0), Vector2(xt + 1.0, 0.0), Vector2(xb + 1.0, h), Vector2(xb - 1.0, h)]), Color(VK.INK, 0.55))
		p.poly(PackedVector2Array([Vector2(w - 7.0, 0.0), Vector2(w, 0.0), Vector2(w - d, h), Vector2(w - d - 7.0, h)]), VK.LIME)
		if text_r != "":
			p.text(VK.title(), text_r, w - d - 12.0, h * 0.5, 14, VK.WHITE, 2, 3, VK.INK)
		p.flush(self)


## 一枚材料签：斜切小块 + 物品图标 + 字；够了 = 白签墨字 + 青勾，缺 = 深色签 + 粉描边 + 粉叉
class Chip extends Control:
	const VK := preload("res://scripts/vivid/vk.gd")
	const HKP := preload("res://scripts/vivid/hud_pen.gd")
	const H := 46.0
	const FS := 22
	var icon: Texture2D
	var text := ""
	var ok := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## 返回 true = 由缺变够（调用方弹一下）
	func set_info(t: String, good: bool) -> bool:
		if t == text and good == ok:
			return false
		var flip := good and not ok and text != ""
		text = t
		ok = good
		custom_minimum_size = Vector2(H * VK.SKEW * 0.5 + 12.0 + 32.0 + 8.0 + VK.text_w(VK.title(), text, FS) + 12.0 + 22.0 + 14.0, H)
		queue_redraw()
		return flip

	func _draw() -> void:
		var p := HKP.Pen.new()
		var r := Rect2(Vector2.ZERO, size)
		var pts := VK.para(r, 0.22)
		p.poly(VK.shift(pts, Vector2(3.0, 4.0)), Color(0, 0, 0, 0.35))
		p.poly(pts, VK.PAPER if ok else Color(VK.INK2, 0.96))
		if not ok:
			p.outline(pts, VK.PINK, 2.0)
		var x := r.size.y * 0.22 * 0.5 + 12.0 + 40.0
		p.text(VK.title(), text, x, r.size.y * 0.5, FS, VK.INK if ok else VK.WHITE, 0, 0 if ok else 3, VK.INK)
		# 勾 / 叉（照 vk_icons 的 check / close 比例）
		var ir := Rect2(Vector2(r.size.x - r.size.y * 0.22 * 0.5 - 36.0, (r.size.y - 22.0) * 0.5), Vector2(22.0, 22.0))
		if ok:
			var q := PackedVector2Array()
			for v: Vector2 in [Vector2(0.1, 0.52), Vector2(0.24, 0.38), Vector2(0.42, 0.56), Vector2(0.78, 0.18), Vector2(0.92, 0.32), Vector2(0.42, 0.84)]:
				q.append(ir.position + v * ir.size)
			p.poly(q, VK.TEAL)
		else:
			var lw := ir.size.x * 0.13
			p.draw_line(ir.position + ir.size * 0.22, ir.position + ir.size * 0.78, VK.PINK, lw)
			p.draw_line(ir.position + ir.size * Vector2(0.78, 0.22), ir.position + ir.size * Vector2(0.22, 0.78), VK.PINK, lw)
		p.flush(self)
		if icon != null:
			draw_texture_rect(icon, Rect2(Vector2(r.size.y * 0.22 * 0.5 + 12.0, (r.size.y - 32.0) * 0.5), Vector2(32.0, 32.0)), false)


func _ready() -> void:
	layer = 11
	_bar = PanelContainer.new()
	var sb := StyleBoxEmpty.new()      # 只留边距；底板在 _draw_bar 里画进笔（深色斜切片 + 白细边 + 左边粉条 + 硬投影）
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_bar.add_theme_stylebox_override("panel", sb)
	_bar.draw.connect(_draw_bar)
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 18
	_bar.theme = th
	_bar.visible = false
	add_child(_bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_bar.add_child(col)
	_build_mats(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	col.add_child(row)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 6)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	_lab = Label.new()
	_lab.add_theme_font_override("font", VK.title())
	_lab.add_theme_font_size_override("font_size", 23)
	_lab.add_theme_color_override("font_color", VK.WHITE)
	_lab.add_theme_color_override("font_outline_color", VK.INK)
	_lab.add_theme_constant_override("outline_size", 4)
	info.add_child(_lab)
	var bar := FullBar.new()
	bar.custom_minimum_size = Vector2(250, 20)
	info.add_child(bar)
	_exp = bar
	var b := PillBtn.new()
	b.text = "渡劫突破"
	b.kind = "pink"
	b.fs = 26
	b.arrow = true
	b.sub = "BREAKTHROUGH"
	b.shine = true
	b.badge_col = VK.LIME
	b.custom_minimum_size = Vector2(330, 68)
	b.pressed.connect(_on_main)
	row.add_child(b)
	_btn = b
	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx)
	if not InputMap.has_action("hall_break"):
		InputMap.add_action("hall_break")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_H
		InputMap.action_add_event("hall_break", ev)


## 条上面那一行「渡劫所需」：小题 + 破境丹（图标 + 名字 + 有 / 要）+ 灵石（图标 + 有 / 要）
func _build_mats(host: VBoxContainer) -> void:
	_mats = HBoxContainer.new()
	_mats.add_theme_constant_override("separation", 12)
	_mats.alignment = BoxContainer.ALIGNMENT_BEGIN
	host.add_child(_mats)
	_head = Control.new()
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.custom_minimum_size = Vector2(VK.text_w(VK.title(), "渡劫所需", 22) + 92.0, 46.0)
	_head.draw.connect(_draw_head)
	_mats.add_child(_head)
	_mat_key = Chip.new()
	_mats.add_child(_mat_key)
	_mat_ls = Chip.new()
	_mat_ls.icon = UiStyle.icon("lingshi")
	_mats.add_child(_mat_ls)


## 「▌渡劫所需 //」：蓝竖条 + 白字 + 粉 / 黄绿两道斜块 + 一行英文小字
func _draw_head() -> void:
	var p := HKP.Pen.new()
	var h := _head.size.y
	p.poly(VK.cut(Rect2(Vector2(0.0, h * 0.18), Vector2(6.0, h * 0.64))), VK.BLUE)
	var w := p.text(VK.title(), "渡劫所需", 16.0, h * 0.42, 22, VK.WHITE, 0, 4, VK.INK)
	var sx := 16.0 + w + 8.0
	var sh := h * 0.42
	p.poly(VK.para(Rect2(Vector2(sx, h * 0.21), Vector2(6.0 + sh * 0.45, sh)), 0.45), VK.PINK)
	p.poly(VK.para(Rect2(Vector2(sx + 11.0, h * 0.21), Vector2(4.0 + sh * 0.45, sh)), 0.45), VK.LIME)
	p.text(VK.title(), "REQUIRE // 01", 16.0, h * 0.84, 12, Color(1, 1, 1, 0.42))
	p.flush(_head)


## 整条的底板（PanelContainer 的 draw 信号里画，压在子节点下面）：照原来 VK.sbox 那块（斜 0.08、投影 (6, 7)、左边 7 像素粉条、白细边）
func _draw_bar() -> void:
	var p := HKP.Pen.new()
	var r := Rect2(Vector2.ZERO, _bar.size)
	var k := 0.08
	var pts := VK.para(r, k)
	p.poly(VK.shift(pts, Vector2(6.0, 7.0)), Color(0, 0, 0, 0.32))
	p.poly(pts, Color(0.075, 0.085, 0.13, 0.9))
	var d := r.size.y * k
	p.poly(PackedVector2Array([Vector2(d, 0.0), Vector2(d + 7.0, 0.0), Vector2(7.0, r.size.y), Vector2(0.0, r.size.y)]), VK.PINK)
	p.outline(pts, Color(1, 1, 1, 0.2), 1.5)
	p.flush(_bar)


func in_hall() -> bool:
	if main == null or main.get("level") != null:
		return false
	# 2026-11-24 用户：擂台对战时不要这个按钮（入场倒数 / 对决 / 结算都算；匹配等人的那十秒还在大厅里，照常显示）
	var hub: Variant = main.get("hub")
	if is_instance_valid(hub) and hub.has_method("duel_busy") and bool(hub.call("duel_busy")):
		return false
	var ui: Variant = main.get("level_ui")
	return ui == null or not bool(ui.is_open())


## 2026-11-20 数值框架：修为按存档里的境界算（和 Prog 一致），不看主角身上的 realm_idx（GM 换境界时两者会不一样）
func _realm() -> int:
	return Profile.realm()


## 有雷劫 / 结婴演出在播：整条藏起来
func _busy() -> bool:
	return Tribulation.running or YuanCine.playing != null


## 主城（hub_hall.gd）开着：渡劫结算在它那边，这条才出现
func _hub() -> Node:
	var hub: Variant = main.get("hub") if main != null else null
	if is_instance_valid(hub) and bool(hub.get("active")) and hub.has_method("start_break_here"):
		return hub
	return null


## 修为到了瓶颈时要去的境界；不在瓶颈 / 已是大乘 / 不在主城返回 -1
func break_to() -> int:
	var r := _realm()
	if r >= Prog.REALMS - 1 or not Prog.profile_at_cap() or _hub() == null:
		return -1
	return r + 1


## 仓库 / 随身 / 储物戒里有几颗通往 to 的破境丹
func key_count(to: int) -> int:
	var n := 0
	for k: String in ["stash", "carry", "ring"]:
		for it: Variant in (Profile.data().get(k, []) as Array):
			if it is Dictionary and str((it as Dictionary).get("kind", "")) == "key" and int((it as Dictionary).get("to", 0)) == to:
				n += 1
	return n


## 渡劫的材料齐了没有
func break_ready(to: int) -> bool:
	return to >= 0 and key_count(to) > 0 and Profile.lingshi() >= Prog.break_cost(to)


## 主按钮：瓶颈时「渡劫突破」（不在瓶颈时整条藏着，按 H 也没反应）
func _on_main() -> void:
	if break_to() >= 0:
		start_break()


## 点了「渡劫突破」：材料够就地起劫；不够飘一行缺什么、去哪弄
func start_break() -> void:
	var to := break_to()
	var hub := _hub()
	if to < 0 or hub == null or not in_hall() or _busy():
		return
	if key_count(to) <= 0:
		var key_name := str(Items.KEYS[clampi(to, 0, Items.KEYS.size() - 1)])
		var where := "禁地里搜得到，首领掉的残片也能回丹房合"
		if Prog.SHOP_KEY.has(to) and Unl.has("shop"):
			where = "坊市有卖，禁地里也搜得到"
		_float("缺【%s】· %s" % [key_name, where], Color(1.0, 0.7, 0.45))
		Sfx.play("chip", -8.0, 0.7)
		_nudge(_mat_key)
		return
	var cost := Prog.break_cost(to)
	if Profile.lingshi() < cost:
		_float("灵石不足 · 渡劫要 %s（现有 %s），去禁地带些东西回来卖" % [Prog.short_num(float(cost)), Prog.short_num(float(Profile.lingshi()))],
				Color(1.0, 0.7, 0.45))
		Sfx.play("chip", -8.0, 0.7)
		_nudge(_mat_ls)
		return
	var err := str(hub.call("start_break_here"))
	if err != "":
		_float(err, Color(1.0, 0.7, 0.45))


## 缺的那枚签左右抖一下（点了灰按钮：告诉人缺的是哪一样）
func _nudge(c: Control) -> void:
	if c == null or not c.is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	var t := VKFx.tween(c)
	for k in 4:
		t.tween_property(c, "rotation", (0.06 if k % 2 == 0 else -0.06) * (1.0 - float(k) * 0.2), 0.05)
	t.tween_property(c, "rotation", 0.0, 0.05)


## 主角头上飘一行字：匀速往上走（1.5 m/s），连着飘的左右稍微错开，排成一列不叠在一起
func _float(text: String, col: Color, up := 0.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = Color(0.06, 0.06, 0.08, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	player.get_parent().add_child(l)
	var k := _float_n % 2
	_float_n += 1
	var cam := player.get_viewport().get_camera_3d()
	var side := cam.global_basis.x if cam != null else Vector3.RIGHT
	l.global_position = player.global_position + Vector3.UP * (2.6 + up) + side * (0.0 if up > 0.0 else (0.3 if k == 1 else -0.3) + randf_range(-0.06, 0.06))
	l.scale = Vector3.ONE * 0.5
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.8, 1.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("hall_break") and _bar.visible:
		_on_main()


func _process(dt: float) -> void:
	var to := break_to() if in_hall() and not _busy() else -1
	if to == 1 and Prog.gift_first_key():
		# 第一次到瓶颈：送一颗筑基丹（每个存档一次）
		_float("初至瓶颈 · 天道降下【筑基丹】一颗", Color(1.0, 0.86, 0.45), 0.5)
		Vfx.breakthrough(player.global_position, Data.TIER_COLORS[0], 0.4)
		Sfx.play("perfect", -8.0, 1.1)
	var was := _break_mode
	_break_mode = to >= 0
	_bar.visible = _break_mode
	if not _break_mode:
		return
	if not was:
		# 整条出现：从下面弹上来，材料签依次冒出来
		_in_t = 0.0
		VKFx.cascade([_head, _mat_key, _mat_ls], 0.07, 0.12)
	var r := _realm()
	var cu := Profile.cult(r)
	var lv := int(cu[0])
	_lab.text = "%s期 · 修为 Lv.%d" % [Realm.LIST[r]["name"], lv]
	# 2026-11-23：瓶颈时杀怪的修为照收（突破时结转），写一下已经结转了多少
	var ov := Prog.carry_over(lv, float(cu[1]), r)      # 突破后带进下一境界的量（下一境界的单位，和渡劫成功的提示一致）
	_lab.text += ("　已满 · 结转 +%s" % Prog.short_num(ov)) if ov >= 0.5 else "　已满"
	_exp.call("set_value", 1.0, false)
	_tick_break(to, dt)
	var vs := get_viewport().get_visible_rect().size
	_bar.reset_size()
	_in_t = minf(_in_t + dt / maxf(Engine.time_scale, 0.05), 1.0)
	var u := clampf(_in_t / 0.42, 0.0, 1.0)
	var c1 := 1.7
	var e := 1.0 + (c1 + 1.0) * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)
	_bar.position = Vector2(roundf((vs.x - _bar.size.x) * 0.5), roundf(vs.y - 14.0 - _bar.size.y + (1.0 - e) * 90.0))
	_bar.modulate.a = clampf(u * 3.0, 0.0, 1.0)


## 材料行（破境丹 有 / 要、灵石 有 / 要）+ 主按钮「渡劫突破」（材料齐了亮、带 GO! 角标；不齐整颗灰）
func _tick_break(to: int, _dt: float) -> void:
	if _mat_to != to:
		_mat_to = to
		var kt := UiStyle.icon("key_%d" % clampi(to, 1, 7))
		_mat_key.icon = kt if kt != null else UiStyle.icon("key")
		_mat_key.queue_redraw()
	var have := key_count(to)
	var cost := Prog.break_cost(to)
	var ls := Profile.lingshi()
	if _mat_key.set_info("%s  %d / 1" % [str(Items.KEYS[clampi(to, 0, Items.KEYS.size() - 1)]), have], have > 0):
		VKFx.pop(_mat_key, 1.18)
	if _mat_ls.set_info("灵石  %s / %s" % [Prog.short_num(float(ls)), Prog.short_num(float(cost))], ls >= cost):
		VKFx.pop(_mat_ls, 1.18)
	var ready := have > 0 and ls >= cost
	_btn.text = "渡劫突破" if ready else "渡劫突破 · 材料不足"
	_btn.disabled = false
	var pb := _btn as PillBtn
	if pb.dim == ready or (ready and pb.badge == ""):
		pb.dim = not ready
		pb.shine = ready
		pb.corner = ready
		pb.badge = "GO!" if ready else ""
		pb.set_process(true)
		pb.queue_redraw()
	_exp.set("pulse", 1.0 if ready else 0.0)
	if ready and not _ready_was and _bar.is_visible_in_tree() and _btn.size.x > 1.0:
		# 材料刚凑齐：按钮弹一下 + 一圈黄绿往外扩
		VKFx.pop(_btn, 1.14)
		VKFx.rings(_fx, _btn.get_global_rect().get_center(), VK.LIME, 30.0, 190.0, 2, 0.16, 0.7, 6.0)
		Sfx.play("perfect", -14.0, 1.3)
	_ready_was = ready
