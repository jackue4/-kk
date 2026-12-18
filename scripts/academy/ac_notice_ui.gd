extends "res://scripts/academy/ac_page.gd"
## 学院公告（2026-12-11）：左边一列公告卡，右边选中那条的内容（配图 = 传送门里的画）。公告内容在 assets/academy/notices.json。
## 故意不写 class_name：用 load 引用。

## 公告正文（notices.json）里用到的字：裁字体的两个脚本（_tasks/vivid/font_smiley_subset.py、_tasks/ui_kit/font_check.py）只扫 .gd，
## 改了公告把新字补进来、重跑那两个脚本，手机上才不缺字
const GLYPHS := "一万三上下不与东两个临主乱了二云京亮人仙代件份会传你使侧保储光公六出分到前动北匹十千南厅去发只台同告商回园图在场城塔夜大天始字学完宝室就屏己已带广库店座开式往悬战才打技拟按排推搜搬撤播擂收改放数整文斗新施时明昼有杂来标校桥植榜模正每法活海涩温灵点爆物珠生用的看码种空站竞端第等签算箱约级纽终经结绩胜能自舱色荐落藏行街西要览角记设说课谷赢走超轮边返这进送遗配里金钟铁锁门阵降院险随集颜飞高"

var _notes: Array = []
var _sel := 0
var _cards: Array[Button] = []
var _pane: Control
var _tex: Texture2D


func _init() -> void:
	title = "学院公告"
	en = "NOTICE"


func _fill() -> void:
	_notes = Data.notices()
	var im := Image.new()
	if im.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://assets/academy/portal.webp.bin")) == OK:
		_tex = ImageTexture.create_from_image(im)
	var h := 122.0
	for i in _notes.size():
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(0.0, float(i) * (h + 14.0))
		b.size = Vector2(500.0, h)
		b.add_to_group("touch_ui")
		for st: String in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.draw.connect(_draw_card.bind(b, i))
		b.pressed.connect(_pick.bind(i))
		body.add_child(b)
		_cards.append(b)
	_pane = _drawer(body, Rect2(536.0, 0.0, 944.0, BODY.y), _draw_pane)
	VKFx.slide_in(_pane, Vector2(60.0, 0.0), 0.0, 0.3)
	VKFx.cascade(_cards, 0.04)


func _pick(i: int) -> void:
	if i == _sel:
		return
	_sel = i
	for b: Button in _cards:
		b.queue_redraw()
	_pane.queue_redraw()
	VKFx.pop(_pane, 1.015, 0.2)


func _draw_card(b: Button, i: int) -> void:
	var n: Dictionary = _notes[i]
	var on := i == _sel
	var r := Rect2(Vector2.ZERO, b.size)
	var col := Color(str(n["col"]))
	if on:
		VKSoft.shadow(b, r, 22.0, 0.0, 18.0, Color(VK.BLUE, 0.30), Vector2(0, 8))
		VKSoft.face(b, r, 22.0, 0.0, Color("4d76ff"), VK.BLUE, 0.12)
	else:
		VKSoft.panel(b, r, 22.0)
	var f := VK.title()
	var tag := str(n["tag"])
	var tw := VK.text_w(f, tag, 21) + 30.0
	VKSoft.fill_v(b, VKSoft.rr(Rect2(26.0, 20.0, tw, 34.0), 11.0), col.lightened(0.12), col)
	VK.text(b, f, tag, 26.0 + tw * 0.5, 37.0, 21, VK.WHITE, 1)
	VK.text(b, f, str(n["date"]), 26.0 + tw + 16.0, 38.0, 20, Color(1, 1, 1, 0.75) if on else VK.MUTE)
	var t := str(n["title"])
	VK.text(b, f, t, 26.0, 84.0, VK.fit_fs(f, t, 33, b.size.x - 52.0), VK.WHITE if on else VK.INK)


func _draw_pane(c: Control) -> void:
	var n: Dictionary = _notes[_sel]
	var r := Rect2(Vector2.ZERO, c.size)
	VKSoft.panel(c, r, 28.0)
	var col := Color(str(n["col"]))
	# 配图：圆角的一条横幅
	var pr := Rect2(18.0, 18.0, c.size.x - 36.0, 268.0)
	var pts := VKSoft.rr(pr, 20.0)
	var pi := int(n.get("pic", 0))
	var uv := PackedVector2Array()
	var cols := PackedColorArray()
	for p: Vector2 in pts:
		var q := (p - pr.position) / pr.size
		# 一格 512×512，取中间的一条（和横幅一样的长宽比）
		var vh := pr.size.y / pr.size.x
		var u := Vector2(q.x * 0.98 + 0.01, 0.5 + (q.y - 0.5) * vh)
		uv.append(Vector2((float(pi % 3) + u.x) / 3.0, (floorf(float(pi) / 3.0) + u.y) / 2.0))
		cols.append(Color.WHITE)
	if _tex != null:
		c.draw_polygon(pts, cols, uv, _tex)
	var f := VK.title()
	var tag := str(n["tag"])
	var tw := VK.text_w(f, tag, 26) + 40.0
	VKSoft.fill_v(c, VKSoft.rr(Rect2(40.0, 40.0, tw, 46.0), 15.0), col.lightened(0.12), col)
	VK.text(c, f, tag, 40.0 + tw * 0.5, 63.0, 26, VK.WHITE, 1)
	var t := str(n["title"])
	var w := VK.text(c, f, t, 48.0, 346.0, VK.fit_fs(f, t, 52, c.size.x - 200.0), VK.INK)
	VK.text(c, f, str(n["date"]), 48.0 + w + 20.0, 354.0, 24, VK.MUTE)
	c.draw_line(Vector2(48.0, 394.0), Vector2(c.size.x - 48.0, 394.0), VK.LINE, 2.0)
	var y := 446.0
	for s: Variant in (n["lines"] as Array):
		c.draw_circle(Vector2(62.0, y), 8.0, col, true, -1.0, true)
		VK.text(c, VK.body(), str(s), 88.0, y, VK.fit_fs(VK.body(), str(s), 30, c.size.x - 140.0), VK.INK2)
		y += 68.0
