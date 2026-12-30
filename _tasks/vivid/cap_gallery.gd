extends SceneTree
## 「圆润胶囊」界面样张（规范 docs/10_界面设计规范.md）。走 run_hidden，不进关卡，约 5 秒跑完：
##   python _tasks/trailer/run_hidden.py . _shots/cap --resolution 1600x900 -s res://_tasks/vivid/cap_gallery.gd -- <输出目录> [--tag=xx] [--bg=图片绝对路径] [--web-fonts]
## 出三张：cap_<tag>_kit.jpg（全部组件）、_hud.jpg（Boss 大招倒计时 + 擂台那枚）、_event.jpg（首领降临播报条，最后 10 秒）。日志 [cap] 一行一条检查。
const Cap := preload("res://scripts/vivid/cap.gd")
const CapTimer := preload("res://scripts/vivid/cap_timer.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const BkHud := preload("res://scripts/boss_kit/bk_hud.gd")
const BkEvent := preload("res://scripts/boss_kit/bk_event.gd")

var _dir := ""
var _tag := "d"
var _bg: TextureRect
var _kit: Control
var _hud: CanvasLayer
var _boss: Node3D
var _ev: Node
var _duel: CapTimer
var _timers: Array[CapTimer] = []
var _t := 0.0
var _step := 0
var _bad := 0
var _d0 := 0


class FakeBoss extends Node3D:
	var boss_name := "晶渊巨像"
	var phase_at: Array[float] = [0.66, 0.33]
	var col_main := Color(1.0, 0.26, 0.22)
	var lv := 90
	var cd := 33.18

	func hp_ratio() -> float:
		return 0.52

	func hud_info() -> Dictionary:
		return {"phase": 1, "phase_name": "", "pips": 3, "pips_left": 2, "countdown": cd, "counter": "躲进掩体"}

	func hud_text(_e: String, _a: Variant = null) -> Array:
		return []


class FakeDir extends Node:
	var state := 0
	var auto := false
	var wins := 0
	var bn: Variant = null


func _initialize() -> void:
	var bg := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bg="):
			bg = a.trim_prefix("--bg=")
		elif a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
		elif not a.begins_with("--"):
			_dir = a
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if bg != "":
		_bg.texture = ImageTexture.create_from_image(Image.load_from_file(bg))
	root.add_child(_bg)
	_kit = Control.new()
	_kit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kit.draw.connect(_draw_kit)
	root.add_child(_kit)
	for v: Array in [[44.0, 33.18, Vector2(1130, 60)], [44.0, 7.62, Vector2(1360, 60)]]:
		var t := CapTimer.new()
		_kit.add_child(t)
		t.fit(v[0])
		t.set_left(v[1])
		t.position = v[2]
		_timers.append(t)
	_boss = FakeBoss.new()
	root.add_child(_boss)
	_hud = BkHud.new()
	root.add_child(_hud)
	var dir := FakeDir.new()
	root.add_child(dir)
	_ev = BkEvent.new()
	_ev.set("dir", dir)
	_ev.set("boss_name", "晶渊巨像")
	_ev.set("where", "十字路口")
	root.add_child(_ev)
	var cl := CanvasLayer.new()
	root.add_child(cl)
	_duel = CapTimer.new()
	_duel.visible = false
	cl.add_child(_duel)
	_duel.fit(34.0)


func _check(ok: bool, s: String) -> void:
	if not ok:
		_bad += 1
	print("[cap] %s %s" % ["PASS" if ok else "FAIL", s])


func _shot(nm: String) -> void:
	var img := root.get_texture().get_image()
	img.save_jpg("%s/cap_%s_%s.jpg" % [_dir, _tag, nm], 0.92)


func _process(dt: float) -> bool:
	_t += dt
	match _step:
		0:
			if _t > 0.6:
				var f := Cap.font()
				_check(f != VK.body(), "圆润字体已随包载入（%s）" % f.get_font_name())
				_check(Cap.font().has_char("闪".unicode_at(0)) and f.has_char("渊".unicode_at(0)), "常用字在字库里")
				_shot("kit")
				_kit.visible = false
				_hud.call("attach", _boss)
				_hud.set("_intro_done", true)
				_hud.set("_ult", true)
				_duel.visible = true
				_next()
		1:
			var b := _boss as FakeBoss
			b.cd -= dt
			_duel.position = Vector2(300, 60)
			_duel.set_left(b.cd + 40.0)
			var tm: CapTimer = _hud.get("_timer")
			if _t > 0.2 and _d0 == 0:
				_d0 = tm.draws
				_t0 = Time.get_ticks_msec()
			if _t > 2.0:
				var sec := float(Time.get_ticks_msec() - _t0) / 1000.0
				var n := float(tm.draws - _d0) / sec
				_check(n > 5.0 and n <= 32.0, "百分秒在走，数字重画 %.1f 次 / 秒（上限约 30）" % n)
				_check(tm.visible and tm.position.y >= float(_hud.call("bar_bottom")), "倒计时排在 Boss 条下面，不压条")
				_shot("hud")
				_hud.call("detach", "")
				_hud.set("_alpha", 0.0)
				_duel.visible = false
				_ev.call("trigger", 11.5)
				(_ev.get("_band") as Control).visible = false
				_next()
		2:
			(_ev.get("_band") as Control).modulate.a = 0.0
			if _t > 3.1:
				var tm: CapTimer = _ev.get("_timer")
				var r: Rect2 = _ev.call("_plate", clampf(root.get_visible_rect().size.y / 900.0, 0.6, 1.6))
				_check(tm.visible and r.encloses(Rect2(tm.position, tm.size)), "倒计时在播报牌子里面")
				_check(not (_hud.get("_timer") as CapTimer).visible, "Boss 退场后大招倒计时收掉")
				_shot("event")
				print("[cap] %s" % ("全部通过" if _bad == 0 else "%d 条没过" % _bad))
				return true
	return false


var _t0 := 0


func _next() -> void:
	_step += 1
	_t = 0.0


func _cap_txt(pen: Object, s: String, x: float, y: float) -> void:
	Cap.text(pen, s, x, y, 18, Color(1, 1, 1, 0.75))


func _draw_kit() -> void:
	var pen := HudPen.Pen.new()
	pen.poly(Cap.rr(Rect2(0, 0, 1600, 900), 0.0), Color(0.09, 0.085, 0.095, 0.82))
	# 左上：页名
	var ic := Cap.header(pen, Vector2(40, 34), "邮件")
	pen.outline(Cap.rr(Rect2(ic - Vector2(14, 10), Vector2(28, 20)), 4.0), Cap.TXT, 2.6)
	pen.draw_line(ic + Vector2(-12, -8), ic + Vector2(0, 2), Cap.TXT, 2.6)
	pen.draw_line(ic + Vector2(12, -8), ic + Vector2(0, 2), Cap.TXT, 2.6)
	# 色板
	var pal := [["黑胶囊", Cap.PLATE], ["暗面板", Cap.PANEL], ["暗行", Cap.ROW], ["浅纸", Cap.PAPER], ["按钮", Cap.BTN], ["不可用", Cap.OFF], ["主题蓝", Cap.ACCENT], ["暗蓝", Cap.ACCENT_D], ["角标红", Cap.BADGE]]
	for i in pal.size():
		var c := Vector2(360.0 + float(i) * 82.0, 56.0)
		pen.circle(c, 23.0, Color(1, 1, 1, 0.25))
		pen.circle(c, 21.0, pal[i][1] as Color)
		Cap.text(pen, str(pal[i][0]), c.x, 98.0, 15, Color(1, 1, 1, 0.8), 1)
	Cap.close_x(pen, Vector2(1550, 160), 26.0)
	# 暗列表
	for i in 3:
		var r := Rect2(48, 140 + i * 104, 520, 84)
		Cap.row(pen, r, i == 0)
		var c := r.position + Vector2(64, 42)
		pen.circle(c, 31.0, Color("151516"))
		pen.circle(c, 9.0, Cap.ACCENT if i == 0 else Cap.TXT_SUB)
		Cap.flat(pen, ["学院来信", "活动补偿", "赛季奖励"][i], r.position.x + 112, r.position.y + 29, 25, Cap.TXT if i == 0 else Cap.TXT_SUB)
		Cap.flat(pen, "学院事务处", r.position.x + 112, r.position.y + 60, 18, Color(Cap.TXT_SUB, 0.75))
		Cap.badge(pen, Vector2(r.end.x - 26, r.position.y + 4), "!" if i == 0 else "新")
	# 按钮
	Cap.button(pen, Rect2(48, 476, 240, 56), "全部领取", 24)
	Cap.button(pen, Rect2(318, 476, 240, 56), "领取", 24, "main")
	Cap.button(pen, Rect2(48, 556, 240, 56), "上一条", 24, "off")
	Cap.disc(pen, Vector2(350, 584), 26.0, true)
	pen.band(Vector2(347, 581), 7.0, 10.5, 0.0, TAU, Cap.INK)
	pen.draw_line(Vector2(355, 589), Vector2(362, 596), Cap.INK, 4.5)
	Cap.pages(pen, Vector2(450, 584), 3, 0)
	# 等级牌
	var lv := Rect2(48, 648, 500, 62)
	Cap.pill(pen, lv, 1.0, 0.62)
	var lx := lv.position.x + 24.0
	lx += Cap.text(pen, "学员等级", lx, lv.get_center().y + 3.0, 23)
	lx += Cap.text(pen, "04", lx + 8.0, lv.get_center().y - 1.0, 34) + 24.0
	var bar := Rect2(lx, lv.get_center().y - 5.0, lv.end.x - 28.0 - lx, 10.0)
	pen.poly(Cap.rr(bar, 99.0), Color(0, 0, 0, 0.5))
	pen.poly(Cap.rr(Rect2(bar.position, Vector2(bar.size.x * 0.3, 10.0)), 99.0), Cap.ACCENT)
	Cap.text(pen, "180/600", bar.get_center().x + 30.0, bar.get_center().y, 18, Cap.TXT, 1)
	# 载入条
	Cap.text(pen, "资源校验中", 48, 760, 19)
	Cap.text(pen, "72%", 548, 760, 24, Cap.TXT, 2)
	SlimBar.paint(pen, Rect2(48, 784, 500, 10), {"k": 0.72, "lag": 0.72, "col": Cap.ACCENT, "col2": Color("8cc4ff"), "tips": false, "notches": []})
	# 浅纸卡
	var card := Rect2(630, 160, 860, 420)
	Cap.card(pen, card, 90.0)
	for i in 3:
		var r := Rect2(664, 192 + i * 84, 360, 66)
		Cap.row_light(pen, r, i == 0)
		var on := i == 0
		pen.circle(Vector2(r.position.x + 52, r.get_center().y), 7.0, Cap.ACCENT if on else Color("a0a0a0"))
		Cap.flat(pen, ["闪避", "快速移动", "弹反"][i], r.position.x + 74, r.get_center().y, 24, Cap.TXT if on else Cap.INK)
	Cap.badge(pen, Vector2(1014, 282))
	pen.poly(Cap.rr(Rect2(1062, 192, 396, 150), 20.0), Cap.EDGE)
	pen.poly(Cap.rr(Rect2(1068, 198, 384, 138), 15.0), Color("4a5876"))
	Cap.pill(pen, Rect2(1170, 324, 180, 36), 1.0, 1.0)
	Cap.flat(pen, "闪避", 1260, 342, 21, Cap.TXT, 1)
	var y := 386.0
	var x := 1064.0
	x += Cap.flat(pen, "在敌人命中前使用", x, y, 22)
	x += Cap.flat(pen, "闪避", x, y, 22, Cap.ACCENT)
	Cap.flat(pen, "，可躲开这一", x, y, 22)
	x = 1064.0
	x += Cap.flat(pen, "击并触发", x, y + 32, 22)
	x += Cap.flat(pen, "「极限闪避」", x, y + 32, 22, Cap.ACCENT)
	Cap.flat(pen, "，短暂无敌。", x, y + 32, 22)
	Cap.button(pen, Rect2(1240, 508, 210, 54), "下一页", 23)
	Cap.pages(pen, Vector2(1060, 535), 2, 0)
	# 属性
	Cap.segments(pen, Rect2(630, 632, 400, 46), ["属性", "效果"] as Array[String], 0, 22)
	var st := [["生命值", "1180"], ["攻击力", "55"], ["暴击率", "5.00%"]]
	for i in 3:
		Cap.stat(pen, Rect2(630, 692 + i * 46, 400, 40), st[i][0], st[i][1], 21)
	# 字
	Cap.text(pen, "圆润粗体 描边 00'33\"18", 1090, 660, 34)
	Cap.text(pen, "Lv.90  晶渊巨像", 1090, 716, 32, Cap.TXT, 0, Cap.slant())
	Cap.text(pen, "1180 / 1180", 1090, 768, 26, Cap.TXT, 0, Cap.slant())
	_cap_txt(pen, "画面上的字带深描边，实心面上的字不描边", 1090, 812)
	pen.flush(_kit)
