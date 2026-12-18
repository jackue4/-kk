extends CanvasLayer
## 新手教学的界面（2026-12-08）。
## 第二版（同日）：用户「按钮没有立体感，整体风格我要轻松明亮那种视觉……我后续都要换掉的，你先打个样」——
## 从参考图的深色卡片改成「明亮卡通」样张：凸起的按钮 / 键帽 / 触屏圆钮（底座 + 卡面，按下去整块下沉）。
## 第三版（同日，全游戏界面换「晴空漫画」风格，规范 _tasks/vivid/STYLE.md）：配色 / 字体 / 形状统一到 scripts/vivid/ ——
##   白卡片（右上切角 + 墨色硬投影）、皇家蓝斜切标题块 + 黑底斜签 + 粉 / 黄绿两道斜块、黄色菱形徽记、
##   标题 / 数字 / 按钮 / 键帽用得意黑（VK.title()）、正文粗黑体（VK.body()）；这一步要做的那行 = 淡粉斜块 + 粉色左条；
##   要按的键 / 钮 = 荧光黄绿；完成 = 青；卡片底的按钮换成 vk_button（粉主按钮 / 白次按钮，按钮字照旧在 .text 里）。
##   「底座 + 卡面下沉」的立体感保留，只是形状换成平行四边形（_bevel）。流程、接口、节点结构都不变。
##
## 布局不变：左边一行行「操作 + 按键图标」，右边一块预览（手机：真实按键布局，要按的那颗发亮、手指点它；桌面：键盘 + 鼠标）。
## 练习时卡片收起，顶上留目标条（点它重看说明），右上角「跳过教学」。
## 主城里问「要不要进教学」也用同一张卡（show_offer）。开着卡片时暂停，触屏操作层不接手指。故意不写 class_name。

signal card_done(action: String)     # 卡片上的按钮：go 继续 / skip 跳过教学 / hub 回主城 / stay 留下练习 / yes / no（问询卡）
signal skip_pressed
signal goal_pressed

const UiStyle := preload("res://scripts/ui_style.gd")
const Steps := preload("res://scripts/tutor/tutor_steps.gd")
const Sfx := preload("res://scripts/sfx.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")                # 2026-12-17 武器等级阶梯图（pic wlv）
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")

# ---- 「晴空漫画」配色（名字沿用第二版，方便对照；值全换成 vk.gd 的语义色） ----
const INK := VK.INK                           # 描边 / 正文：墨
const SUB := VK.SOFT                          # 次要文字
const CREAM := VK.PAPER                       # 卡面：冷白
const PANEL := VK.BG                          # 预览底板：浅灰蓝
const SKY := VK.BLUE                          # 结构色：皇家蓝（标题块、项目符号）
const SKY_D := VK.BLUE_D
const HOT := VK.LIME                          # 要按的键 / 钮：荧光黄绿（小面积）
const PINKC := VK.PINK                        # 这一步要做的那行 / 手指 / 箭头
const PALE := VK.PINK_L                       # 高亮行的底
const MINT := VK.TEAL                         # 完成
const WHITE := Color(1.0, 1.0, 1.0)
const DIM_BG := Color(0.09, 0.12, 0.26, 0.42) # 开卡时压暗（偏蓝，不发灰）
const OUT := 2.5                              # 描边粗细
const SHADOW := Color(0.086, 0.102, 0.149, 0.16)   # 硬投影（不糊）

const CARD := Vector2(1240.0, 636.0)
const HEAD_H := 96.0
const PREV := Rect2(668.0, 120.0, 528.0, 384.0)

var touch := false
var player: Player = null
var touch_ctl: Node = null          # touch_controls.gd（示意图按它的真实按钮位置画）
var font: Font                       # 正文（粗黑体）
var _tf: Font                        # 标题 / 数字 / 键帽（得意黑）

var _card_layer: Control = null      # 开着卡片时非空
var _card: Control
var _prev: Control
var _pic := ""
var _rows_hi: Array = []             # 预览里要高亮的操作 id
var _rows_lo: Array = []             # 也提到的操作 id（淡亮）
var _t := 0.0
var _paused_by_me := false
var _mouse_was := Input.MOUSE_MODE_VISIBLE
var _realm := 0
var _wpn_hero := ""                  # 这张卡讲的那把兵器的英雄 id（招名按它取，不看手里拿的；"" = 看手里的）

var _bar: Button                     # 顶上的目标条
var _bar_badge := ""
var _bar_text := ""
var _bar_n := 0
var _bar_need := 1
var _bar_ok := 0.0                   # >0：刚完成（青色对勾）
var _skip: Button
var skip_text := "跳过教学"
var shown := 0                       # 自检：弹过几张卡
var last_title := ""

# 星球介绍片（tutor_film.gd 录片时每帧喂）：真实画面上的圈 + 标注气泡 + 顶部说明
var _sky: Control
var _sky_marks: Array = []           # [{p 屏幕位置, r 屏幕半径, t 名字, s 小字, hot 正在看的那颗}]
var _sky_cap := ""
var _sky_sub := ""


## 正文字体（2026-12-08 第三版起 = 晴空漫画的粗黑体 VK.body()；名字留着，别处可能还在调）
static func round_font() -> Font:
	return VK.body()


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = round_font()
	_tf = VK.title()
	_bar = Button.new()
	_bar.flat = true
	_bar.focus_mode = Control.FOCUS_NONE
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.add_to_group("touch_ui")
	_bar.visible = false
	_bar.draw.connect(_draw_bar)
	_bar.pressed.connect(func() -> void: goal_pressed.emit())
	_bar.button_down.connect(_bar.queue_redraw)
	_bar.button_up.connect(_bar.queue_redraw)
	add_child(_bar)
	# 右上角「跳过教学」：白色斜切立体按钮（vk_button），字跟着 skip_text 走（练完一章会改成「回到主城」）
	_skip = VKButton.make(skip_text, 206.0, 64.0, "white", 24)
	_skip.set("arrow", true)
	_skip.add_to_group("touch_ui")
	_skip.visible = false
	_skip.pressed.connect(func() -> void: skip_pressed.emit())
	add_child(_skip)
	_sky = Control.new()
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.visible = false
	_sky.draw.connect(_draw_sky)
	add_child(_sky)
	move_child(_sky, 0)


func is_open() -> bool:
	return _card_layer != null


func _vs() -> Vector2:
	return get_viewport().get_visible_rect().size


func _process(dt: float) -> void:
	_t += dt
	_bar_ok = maxf(_bar_ok - dt, 0.0)
	var vs := _vs()
	if _bar.visible:
		var w := 600.0
		_bar.size = Vector2(w, 82.0)
		_bar.position = Vector2((vs.x - w) * 0.5, 12.0)
		_bar.queue_redraw()
	if _skip.visible:
		if _skip.text != skip_text:
			_skip.text = skip_text
			_skip.queue_redraw()
		_skip.position = Vector2(vs.x - _skip.size.x - 22.0, 104.0 if touch else 20.0)
	if _card_layer != null:
		_fit()
		if _card != null:
			_card.propagate_call("queue_redraw")


# ====================================================================
# 立体件：底座 + 卡面 + 高光，按下去卡面沉到底座上（形状 = 平行四边形，往右倾）
# ====================================================================

## 圆角块（手机机身 / 鼠标这些「实物」还是圆的，界面件一律斜切）
func _sb(bg: Color, r: float, edge := Color(0, 0, 0, 0), w := 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(r))
	sb.anti_aliasing = true
	if edge.a > 0.0 and w > 0.0:
		sb.border_color = edge
		sb.set_border_width_all(int(w))
	return sb


## rc = 卡面没按下时的位置；整块占 rc.size + (0, depth)。press 0..1（1 = 按到底）。
## k = 斜切量（VK.para 的斜率，0 = 直角）；返回卡面那一块的外接矩形（字按它居中）
func _bevel(ci: CanvasItem, rc: Rect2, face: Color, k := VK.SKEW * 0.6, depth := 6.0, press := 0.0, edge := INK, shadow := true) -> Rect2:
	var sink := (depth - 1.5) * clampf(press, 0.0, 1.0)
	var kk := minf(k, rc.size.x / maxf(rc.size.y, 1.0) * 0.4)
	if shadow:
		VK.fill(ci, VK.para(Rect2(rc.position + Vector2(5.0, depth + 5.0), rc.size), kk), SHADOW)
	# 底座：同色压深一截（白的压成浅灰蓝，彩的压深）
	var base := face.darkened(0.32) if face.get_luminance() < 0.9 else VK.BG_DEEP.darkened(0.12)
	var bp := VK.para(Rect2(rc.position + Vector2(0.0, depth), rc.size), kk)
	VK.fill(ci, bp, base)
	if edge.a > 0.0:
		VK.outline(ci, bp, edge, OUT)
	var f := Rect2(rc.position + Vector2(0.0, sink), rc.size)
	var fp := VK.para(f, kk)
	VK.fill(ci, fp, face)
	# 顶上一道高光（斜切成同样的角度）
	if face.get_luminance() < 0.97:
		VK.fill_clip(ci, VK.para(Rect2(f.position, Vector2(f.size.x, f.size.y * 0.4)), kk), fp, Color(1, 1, 1, 0.2))
	if edge.a > 0.0:
		VK.outline(ci, fp, edge, OUT)
	return f


## 圆形的立体钮（触屏按钮 / 星球）
func _bevel_circle(ci: CanvasItem, c: Vector2, r: float, face: Color, depth := 5.0, press := 0.0, edge := INK, ow := OUT) -> Vector2:
	var sink := (depth - 1.0) * clampf(press, 0.0, 1.0)
	ci.draw_circle(c + Vector2(3.0, depth + 3.0), r + 1.0, SHADOW, true, -1.0, true)
	ci.draw_circle(c + Vector2(0.0, depth), r, face.darkened(0.32), true, -1.0, true)
	if edge.a > 0.0:
		ci.draw_arc(c + Vector2(0.0, depth), r, 0.0, PI, 24, edge, ow, true)
	var fc := c + Vector2(0.0, sink)
	ci.draw_circle(fc, r, face, true, -1.0, true)
	ci.draw_circle(fc + Vector2(-r * 0.24, -r * 0.3), r * 0.36, Color(1, 1, 1, 0.34), true, -1.0, true)
	if edge.a > 0.0:
		ci.draw_arc(fc, r, 0.0, TAU, 40, edge, ow, true)
	return fc


## 正文：深字（可带描边）。pos = 基线左端
func _str(ci: CanvasItem, pos: Vector2, s: String, fs: int, col: Color, outline := 0, ocol := INK, width := -1.0) -> void:
	if outline > 0:
		ci.draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, outline, ocol)
	ci.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, col)


## 以 c 为中心写一行正文
func _txt(ci: CanvasItem, c: Vector2, s: String, fs: int, col: Color, outline := 0, ocol := INK) -> void:
	VK.text(ci, font, s, c.x, c.y, fs, col, 1, outline, ocol)


## 以 c 为中心写一行得意黑（标题 / 数字 / 键帽 / 按钮字）
func _ttl(ci: CanvasItem, c: Vector2, s: String, fs: int, col: Color, outline := 0, ocol := INK) -> void:
	VK.text(ci, _tf, s, c.x, c.y, fs, col, 1, outline, ocol)


## 黄色菱形徽记（步骤表里写的「标题左边黄色菱形里的字」）：墨色实投影 + 墨边 + 右角一小块黄绿
func _badge(ci: CanvasItem, c: Vector2, r: float, glyph: String, face := VK.YELLOW) -> void:
	var dia := PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r, 0.0), c + Vector2(0.0, r), c + Vector2(-r, 0.0)])
	VK.fill(ci, VK.shift(dia, Vector2(3.0, 5.0)), INK)
	VK.fill(ci, dia, face)
	VK.fill(ci, PackedVector2Array([c + Vector2(r * 0.52, -r * 0.48), c + Vector2(r, 0.0), c + Vector2(r * 0.52, r * 0.48)]), VK.LIME if face != VK.LIME else VK.PINK)
	VK.outline(ci, dia, INK, 3.0)
	_ttl(ci, c + Vector2(0.0, 1.0), glyph, int(r * 0.92), INK)


# ====================================================================
# 卡片
# ====================================================================

## 摆一张教学卡。step = tutor_steps 的一项；idx / total 页码；buttons = [[字, action, 主按钮?] …]
func show_card(step: Dictionary, idx: int, total: int, buttons: Array, realm := 0) -> void:
	close_card(false)
	shown += 1
	last_title = str(step.get("title", ""))
	_realm = realm
	_pic = str(step.get("pic", "touch"))
	# 2026-12-08 用户：「剑的招式，再一次看的时候名字是错的，还是拳头那套」—— 练的时候换回了拳再点目标条重看，招名就跟着手里的拳走了
	_wpn_hero = HeroDefs.weapon_hero(str(step["weapon"])) if step.has("weapon") else ""
	_rows_hi.clear()
	_rows_lo.clear()
	for r: Dictionary in step.get("rows", []):
		var k := str(r.get("k", ""))
		if k == "":
			continue
		if bool(r.get("hi", false)):
			if not _rows_hi.has(k):
				_rows_hi.append(k)
		elif not _rows_lo.has(k):
			_rows_lo.append(k)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	_card_layer = root
	var dim := ColorRect.new()
	dim.color = DIM_BG
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	_card = Control.new()
	_card.size = CARD
	_card.pivot_offset = CARD * 0.5
	_card.draw.connect(_draw_card.bind(_card, step, idx, total))
	root.add_child(_card)
	# 标题块单独一层：进场时让一块黄绿色斜块把它「擦」出来（VKFx.wipe）
	var head := Control.new()
	head.position = Vector2.ZERO
	head.size = Vector2(_head_w(step), HEAD_H)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.draw.connect(_draw_head.bind(head, step))
	_card.add_child(head)
	var vid := str(step.get("video", ""))
	var wide := false
	if vid != "" and ResourceLoader.exists(vid):
		_video_card(step, vid)
		wide = _vid != null
	# 左边：一行行操作（带视频的卡：视频在左、说明在右边一窄列）；带示范小视频的卡，行的右边界是小视频的左边
	var row_lim := (CLIP.position.x if str(step.get("clip", "")) != "" else PREV.position.x) - 62.0 - 40.0
	var y := 132.0
	for r: Dictionary in ([] if wide else step.get("rows", [])):
		var row := _row(r)
		row.position = Vector2(62.0, y)
		_card.add_child(row)
		# 太长的行（字 + 键 + 「按住」）会顶到右边预览：字号一档档往下收
		var lab := row.get_child(1) as Label
		var fs := 28
		while fs > 22 and row.get_combined_minimum_size().x > row_lim:
			fs -= 1
			lab.add_theme_font_size_override("font_size", fs)
		y += 66.0
	var desc_key := "desc_pc" if not touch and step.has("desc_pc") else "desc"
	var desc := str(step.get(desc_key, ""))
	if desc != "" and not wide:
		var dl := _label(desc, 23, SUB)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(560.0, 0.0)
		dl.size = Vector2(560.0, 0.0)
		dl.position = Vector2(58.0, y + 14.0)
		_card.add_child(dl)
	# 右边：预览（带视频的卡不要；带示范小视频 clip 的卡，预览位置放视频）
	var clip := str(step.get("clip", ""))
	if not wide and clip != "" and ResourceLoader.exists(clip):
		_clip_prev(clip)
	_prev = Control.new()
	_prev.visible = _vid == null
	_prev.position = PREV.position
	_prev.size = PREV.size
	_prev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prev.draw.connect(_draw_prev.bind(_prev))
	_card.add_child(_prev)
	# 底下：按钮（从右往左排）
	var x := CARD.x - 44.0
	var btns: Array[Button] = []
	for i in range(buttons.size() - 1, -1, -1):
		var bd: Array = buttons[i]
		var main := bd.size() > 2 and bool(bd[2])
		var b := _button(str(bd[0]), main)
		x -= b.size.x
		b.position = Vector2(x, CARD.y - 104.0)
		x -= 24.0
		var act := str(bd[1])
		b.pressed.connect(func() -> void:
			Sfx.play("ui_confirm" if main else "ui_back", -8.0)
			card_done.emit(act))
		_card.add_child(b)
		btns.push_front(b)
	_in_k = 0.0
	_fit()
	# 出场：卡片从下面弹上来（回弹）+ 淡入 → 标题块被黄绿斜块擦出来 → 左边的行依次滑进来 → 按钮从下面顶上来。
	# 开着卡片时树是暂停的：补间一律 VKFx.tween（暂停照走）
	_card.modulate.a = 0.0
	var tw := VKFx.tween(_card).set_parallel(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.16)
	tw.tween_method(_set_in.bind(_card), 0.0, 1.0, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	VKFx.wipe(head, VK.LIME, 0.1, 0.4)
	var n := 0
	for c: Node in _card.get_children():
		if c is HBoxContainer:
			var hb := c as Control
			var p0 := hb.position
			hb.modulate.a = 0.0
			hb.position = p0 + Vector2(-30.0, 0.0)
			# 并行补间里用 set_delay 错开（interval 后面接 set_parallel 会和 interval 同时开跑，错开就没了）
			var dl := 0.16 + 0.06 * float(n)
			var t2 := VKFx.tween(hb).set_parallel(true)
			t2.tween_property(hb, "modulate:a", 1.0, 0.16).set_delay(dl)
			t2.tween_property(hb, "position", p0, 0.3).set_delay(dl).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			n += 1
	for i in btns.size():
		VKFx.slide_in(btns[i], Vector2(0.0, 28.0), 0.24 + 0.06 * float(i), 0.3)
	_pause(true)


## 标题块的宽：徽记 + 标题 + 小签 + 一点余量（标题块是皇家蓝斜切块，只盖住这么宽）
func _head_w(step: Dictionary) -> float:
	var tw := _tf.get_string_size(str(step.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x
	var sub := str(step.get("sub", ""))
	var sw := (_tf.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 40.0) if sub != "" else 0.0
	return minf(124.0 + tw + 24.0 + sw + 56.0, CARD.x * 0.66)


## 带视频的卡：左边一大块视频（循环、静音），右边一窄列说明。视频节点跟着卡片一起暂停豁免（这层是 PROCESS_MODE_ALWAYS）
const VID := Rect2(40.0, 116.0, 720.0, 405.0)
var _vid: VideoStreamPlayer = null


## 视频框：右上切角（切掉的那一角用卡面色盖住）+ 墨边；底下一块皇家蓝实色投影（漫画贴纸那种）
func _frame_lid(sz: Vector2) -> Control:
	var lid := Control.new()
	lid.size = sz
	lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lid.draw.connect(func() -> void:
		var rc := Rect2(Vector2.ZERO, sz)
		var cut := 26.0
		VK.fill(lid, PackedVector2Array([Vector2(sz.x - cut - 1.0, -1.0), Vector2(sz.x + 1.0, -1.0), Vector2(sz.x + 1.0, cut + 1.0)]), CREAM)
		VK.outline(lid, VK.cut(rc, 0.0, cut, 0.0, 0.0), INK, 4.0))
	return lid


func _frame_shadow(cd: Control, frame: Control, r: Rect2) -> void:
	cd.draw.connect(func() -> void:
		if is_instance_valid(frame):
			VK.fill(cd, VK.cut(Rect2(r.position + Vector2(9.0, 9.0), r.size), 0.0, 26.0, 0.0, 0.0), SKY))


func _video_card(step: Dictionary, path: String) -> void:
	var st := load(path) as VideoStream
	if st == null:
		return
	var frame := Control.new()
	frame.position = VID.position
	frame.size = VID.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(frame)
	_vid = VideoStreamPlayer.new()
	_vid.stream = st
	_vid.expand = true
	_vid.loop = true
	_vid.volume_db = -80.0
	_vid.size = VID.size
	_vid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_vid)
	_vid.play()
	frame.add_child(_frame_lid(VID.size))
	# 视频底下一块实色投影（淡出时 _card 已经换成下一张 / null：画在自己这张上）
	_frame_shadow(_card, frame, VID)
	_card.move_child(frame, 0)
	# 右边一窄列：说明行（自动换行，不带按键）
	var y := VID.position.y + 6.0
	var x := VID.end.x + 34.0
	var w := CARD.x - x - 44.0
	for r: Dictionary in step.get("rows", []):
		var hi := bool(r.get("hi", false))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(16.0, 34.0)
		dot.draw.connect(func() -> void:
			if hi:
				VK.fill(dot, PackedVector2Array([Vector2(2.0, 8.0), Vector2(14.0, 17.0), Vector2(2.0, 26.0)]), PINKC)
			else:
				VK.fill(dot, VK.para(Rect2(Vector2(1.0, 12.0), Vector2(12.0, 10.0)), 0.3), SKY))
		hb.add_child(dot)
		var l := _label(str(r.get("t", "")), 25, VK.PINK_D if hi else INK)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(w - 26.0, 0.0)
		hb.add_child(l)
		hb.position = Vector2(x, y)
		hb.draw.connect(func() -> void:
			if hi:
				_hi_box(hb, Rect2(Vector2(-12.0, -6.0), hb.size + Vector2(22.0, 12.0))))
		_card.add_child(hb)
		y += hb.get_combined_minimum_size().y + 26.0


## 这一步要做的那行的底：淡粉斜块 + 左边一道粉色粗条 + 粉色细边
func _hi_box(ci: CanvasItem, rc: Rect2) -> void:
	var k := minf(0.18, rc.size.x / maxf(rc.size.y, 1.0) * 0.2)
	var p := VK.para(rc, k)
	VK.fill(ci, VK.shift(p, Vector2(3.0, 3.0)), Color(PINKC, 0.22))
	VK.fill(ci, p, PALE)
	VK.fill_clip(ci, VK.para(Rect2(rc.position - Vector2(rc.size.y * k, 0.0), Vector2(rc.size.y * k + 7.0, rc.size.y)), k), p, PINKC)
	VK.outline(ci, p, Color(PINKC, 0.85), 2.0)


## 示范小视频（右边预览的位置）：循环、静音，切角墨边 + 实色投影；视频上面不叠字
const CLIP := Rect2(640.0, 128.0, 560.0, 315.0)


func _clip_prev(path: String) -> void:
	var st := load(path) as VideoStream
	if st == null:
		return
	var frame := Control.new()
	frame.position = CLIP.position
	frame.size = CLIP.size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(frame)
	_vid = VideoStreamPlayer.new()
	_vid.stream = st
	_vid.expand = true
	_vid.loop = true
	_vid.volume_db = -80.0
	_vid.size = CLIP.size
	_vid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_vid)
	_vid.play()
	frame.add_child(_frame_lid(CLIP.size))      # 视频上面不叠字（用户 12-08）
	_frame_shadow(_card, frame, CLIP)
	_card.move_child(frame, 0)
	var cap := _label("先看一遍示范，再去练", 21, SUB)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.size = Vector2(CLIP.size.x, 30.0)
	cap.position = Vector2(CLIP.position.x, CLIP.end.y + 22.0)
	_card.add_child(cap)


func close_card(unpause := true) -> void:
	if _card_layer == null:
		return
	if _vid != null and is_instance_valid(_vid):
		_vid.stop()
	_vid = null
	var l := _card_layer
	var c := _card
	_card_layer = null
	_card = null
	_prev = null
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch: Node in l.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := VKFx.tween(l).set_parallel(true)
	tw.tween_property(l, "modulate:a", 0.0, 0.16)
	if c != null:
		tw.tween_property(c, "scale", c.scale * 0.92, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(l.queue_free)
	if unpause:
		_pause(false)


## 主城里问一句：要不要进教学场学某一章
func show_offer(ch: String) -> void:
	var nm := str({"fajue": "法诀", "inherit": "上古传承"}.get(ch, "新本领"))
	var step := {"badge": "!", "title": "新本领：%s" % nm, "sub": "教学", "pic": "touch",
		"rows": [{"t": "%s已经开放" % nm}, {"t": "要不要去教学场对着木桩试一试？", "hi": true}, {"t": "只要一两分钟，随时可以离开"}],
		"desc": "以后想学，也可以在主城「境界」页里进教学场。"}
	if ch == "fajue":
		step["rows"][0]["k"] = "weapon"
	elif ch == "inherit":
		step["rows"][0]["k"] = "fruit"
	show_card(step, 0, 0, [["以后再说", "no", false], ["进入教学", "yes", true]])


func _fit_scale() -> float:
	var vs := _vs()
	return clampf(minf((vs.x - 48.0) / CARD.x, (vs.y - 40.0) / CARD.y), 0.5, 1.15)


## 卡片摆在屏幕正中、按屏幕缩放（每帧都摆：转屏 / 改窗口大小跟着变）。
## _in_k = 进场进度 0..1（回弹曲线会略冲过 1）：0 时往下错开 40、缩到 0.86，补间到 1 就是「从下面弹上来」
var _in_k := 1.0


func _fit() -> void:
	if _card == null:
		return
	var vs := _vs()
	_card.scale = Vector2.ONE * _fit_scale() * (0.86 + 0.14 * _in_k)
	_card.position = (vs - CARD) * 0.5 + Vector2(0.0, 40.0 * (1.0 - _in_k))


## c = 这条补间属于哪张卡（换卡时旧卡的补间还在走，别让它改新卡）
func _set_in(v: float, c: Control) -> void:
	if c != _card:
		return
	_in_k = v
	_fit()


func _pause(on: bool) -> void:
	var m := get_parent()
	var tc: Variant = touch_ctl
	if on:
		_paused_by_me = not get_tree().paused
		get_tree().paused = true
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if tc != null and is_instance_valid(tc):
			tc.set("blocked", true)
	else:
		if _paused_by_me:
			# 退出教学场时（tutor_level._exit_tree 关卡）这里已经不在树里了，get_tree() 是空的：用主循环解开暂停，不然整局卡在暂停里
			(Engine.get_main_loop() as SceneTree).paused = false
		_paused_by_me = false
		if _mouse_was == Input.MOUSE_MODE_CAPTURED and m != null:
			Input.mouse_mode = _mouse_was
		if tc != null and is_instance_valid(tc):
			tc.set("blocked", false)


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 一行：文字 + 按键图标。这一步要做的那行：淡粉斜块 + 粉色左条 + 左边一颗跳动的粉色小三角；别的行前面一枚蓝色小斜块
func _row(r: Dictionary) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hi := bool(r.get("hi", false))
	var k := str(r.get("k", ""))
	var txt := str(r.get("t", ""))
	if k.begins_with("skill:"):
		var nm := _skill_name(int(k.get_slice(":", 1)))
		if nm != "":
			txt += " · " + nm
	hb.draw.connect(func() -> void:
		if hi:
			# 上下只多出 3 像素：行距 66、行高 52，相邻两行都高亮时中间还留一道缝（不然粉块连成一片）
			_hi_box(hb, Rect2(Vector2(-20.0, -3.0), Vector2(hb.size.x + 40.0, hb.size.y + 6.0))))
	var dot := Control.new()
	dot.custom_minimum_size = Vector2(18.0, 46.0)
	dot.draw.connect(func() -> void:
		var c := Vector2(8.0, 23.0)
		if hi:
			var bob := 3.0 * sin(_t * 6.0)
			VK.fill(dot, PackedVector2Array([c + Vector2(-5.0 + bob, -9.0), c + Vector2(8.0 + bob, 0.0), c + Vector2(-5.0 + bob, 9.0)]), PINKC)
		else:
			VK.fill(dot, VK.para(Rect2(c - Vector2(6.0, 5.0), Vector2(13.0, 10.0)), 0.3), SKY))
	hb.add_child(dot)
	var l := _label(txt, 28, VK.PINK_D if hi else INK)
	hb.add_child(l)
	if k != "":
		var chip := Control.new()
		var cw := _chip_w(k)
		chip.custom_minimum_size = Vector2(cw, 52.0)
		chip.draw.connect(_draw_chip.bind(chip, k, hi))
		hb.add_child(chip)
		var note := str((Steps.CTRL.get(k, {}) as Dictionary).get("tc_note", "")) if touch else ""
		if note != "":
			hb.add_child(_label("（%s）" % note, 22, SUB))
	return hb


## 卡片底下的大按钮：vk_button（主 = 亮粉 + 右下黄绿三角 + 箭头 + 隔一会儿扫光，次 = 白底墨边），按下去整块下沉；字在 .text 里
func _button(text: String, main: bool) -> Button:
	var fs := 30
	var w := maxf(228.0, _tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (124.0 if main else 96.0))
	var b := VKButton.make(text, w, 76.0, "pink" if main else "white", fs)
	if main:
		b.set("arrow", true)
		b.set("shine", true)
	b.add_to_group("touch_ui")
	return b


# ---------- 按键图标 ----------

func _skill_glyph(i: int) -> String:
	if _wpn_hero != "" and (player == null or player.hero_id != _wpn_hero):
		var t: Array = HeroDefs.def_of(_wpn_hero).get("touch", [])
		if i < t.size():
			return str(t[i])
	if player != null and player.kit != null and is_instance_valid(player.kit) and player.kit.has_method("touch_text"):
		return str(player.kit.call("touch_text", i))
	return ["崩", "连", "靠", "震"][clampi(i, 0, 3)]


func _skill_name(i: int) -> String:
	if _wpn_hero != "" and (player == null or player.hero_id != _wpn_hero):
		return str(HeroDefs.skill(_wpn_hero, i).get("name", ""))
	if player != null and player.kit != null and is_instance_valid(player.kit) and player.kit.has_method("skill_name"):
		return str(player.kit.call("skill_name", i))
	return ""


## 手机上圆片里写什么（"" = 画摇杆 / 滑屏这些特殊图）
func _tc_glyph(k: String) -> String:
	if k.begins_with("skill:"):
		return _skill_glyph(int(k.get_slice(":", 1)))
	var c: Dictionary = Steps.CTRL.get(k, {})
	var g := str(c.get("tc", ""))
	if g == "stick" or g == "swipe" or g == "pinch":
		return ""
	return g


func _chip_w(k: String) -> float:
	if touch:
		var c: Dictionary = Steps.CTRL.get(k, {})
		var g := str(c.get("tc", ""))
		return 66.0 if g in ["stick", "swipe", "pinch"] else 48.0
	var pc := str((Steps.CTRL.get(k, {}) as Dictionary).get("pc", "?"))
	return _tf.get_string_size(pc, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 40.0


func _draw_chip(ci: Control, k: String, hi: bool) -> void:
	var h := ci.size.y
	var face := HOT if hi else WHITE
	if touch:
		var c: Dictionary = Steps.CTRL.get(k, {})
		var g := str(c.get("tc", ""))
		var ctr := Vector2(ci.size.x * 0.5, h * 0.5 - 3.0)
		if g == "stick":
			ci.draw_circle(ctr + Vector2(3.0, 3.0), 22.0, SHADOW, true, -1.0, true)
			ci.draw_circle(ctr, 21.0, VK.BLUE_L, true, -1.0, true)
			ci.draw_arc(ctr, 21.0, 0.0, TAU, 32, INK, 2.5, true)
			_bevel_circle(ci, ctr + Vector2(5.0, -4.0), 11.0, face, 3.0, 0.0, INK, 2.5)
		elif g == "swipe":
			var col := PINKC if hi else SKY
			ci.draw_line(ctr + Vector2(-22.0, 8.0), ctr + Vector2(22.0, 8.0), col, 4.0, true)
			VK.fill(ci, PackedVector2Array([ctr + Vector2(28.0, 8.0), ctr + Vector2(17.0, 0.0), ctr + Vector2(17.0, 16.0)]), col)
			VK.fill(ci, PackedVector2Array([ctr + Vector2(-28.0, 8.0), ctr + Vector2(-17.0, 0.0), ctr + Vector2(-17.0, 16.0)]), col)
			_bevel_circle(ci, ctr + Vector2(0.0, -8.0), 9.0, face, 3.0, 0.0, INK, 2.5)
		elif g == "pinch":
			var col2 := PINKC if hi else SKY
			ci.draw_line(ctr + Vector2(-26.0, 18.0), ctr + Vector2(-17.0, 11.0), col2, 3.0, true)
			ci.draw_line(ctr + Vector2(26.0, -18.0), ctr + Vector2(17.0, -11.0), col2, 3.0, true)
			_bevel_circle(ci, ctr + Vector2(-11.0, 7.0), 8.0, face, 3.0, 0.0, INK, 2.5)
			_bevel_circle(ci, ctr + Vector2(11.0, -7.0), 8.0, face, 3.0, 0.0, INK, 2.5)
		else:
			var gl := _tc_glyph(k)
			var fc := _bevel_circle(ci, ctr, h * 0.5 - 5.0, face, 4.0)
			_ttl(ci, fc, gl, 23, INK)
		return
	# 桌面：斜切的立体键帽（这一步要按的是黄绿的），按键名墨色得意黑
	var pc := str((Steps.CTRL.get(k, {}) as Dictionary).get("pc", "?"))
	var f := _bevel(ci, Rect2(Vector2(0.0, 2.0), Vector2(ci.size.x, h - 10.0)), face, 0.16, 6.0, 0.0, INK, false)
	_ttl(ci, f.get_center() + Vector2(f.size.y * 0.08, 0.0), pc, 22, INK)


# ---------- 卡片底板 ----------

## 卡身：右上切角的白卡 + 墨色硬投影 + 墨边；标题块右边是英文小字 + 页码 + 一串斜切的进度块；左下角「///」
func _draw_card(ci: Control, step: Dictionary, idx: int, total: int) -> void:
	var body := Rect2(Vector2.ZERO, CARD - Vector2(0.0, 12.0))
	var shape := VK.cut(body, 0.0, 40.0, 0.0, 0.0)
	VK.fill(ci, VK.shift(shape, Vector2(9.0, 12.0)), Color(INK, 0.22))
	VK.fill(ci, shape, CREAM)
	# 标题块下面一道细墨线，一直拉到卡片右边
	ci.draw_line(Vector2(0.0, HEAD_H), Vector2(CARD.x - 2.0, HEAD_H), Color(INK, 0.14), 2.0)
	VK.outline(ci, shape, INK, 3.0)
	# 右上：英文小字（装饰）+ 页码（得意黑大字）+ 一串斜切小块（走过的蓝、这一页粉、没到的浅灰）
	if total > 0:
		var pg := "%d / %d" % [idx + 1, total]
		var pw := VK.text_w(_tf, pg, 30)
		var px := CARD.x - 62.0
		VK.text(ci, _tf, pg, px, 42.0, 30, INK, 2)
		VK.text(ci, _tf, "TUTORIAL // %02d" % (idx + 1), px, 72.0, 15, VK.MUTE, 2)
		var segs := mini(total, 24)
		var sw := 11.0
		var gap := 4.0
		var x0 := px - pw - 26.0 - (sw + gap) * float(segs)
		var cur_k := float(idx) / float(maxi(total - 1, 1))
		for i in segs:
			var k := float(i) / float(maxi(segs - 1, 1))
			var on := cur_k >= k - 0.001
			var cur := absf(cur_k - k) < 0.5 / float(maxi(segs - 1, 1))
			var hh := 18.0 if cur else 12.0
			var col := PINKC if cur else (SKY if on else Color(INK, 0.14))
			VK.fill(ci, VK.para(Rect2(Vector2(x0 + (sw + gap) * float(i), 42.0 - hh * 0.5), Vector2(sw, hh)), 0.35), col)
	else:
		VK.text(ci, _tf, "XIUXIAN // TUTORIAL", CARD.x - 62.0, 48.0, 15, VK.MUTE, 2)
	# 左下：「///」+ 练习步骤写「做到了自动进下一步」
	var sx := VK.slashes(ci, Vector2(46.0, CARD.y - 76.0), 22.0, 3, [SKY, PINKC, VK.LIME])
	if str(step.get("kind", "")) == "task":
		VK.text(ci, font, "做到之后自动进入下一步", 46.0 + sx + 14.0, CARD.y - 65.0, 22, SUB)


## 标题块：皇家蓝斜切块（左边贴着卡边、右边斜切）+ 斜纹 + 黄色菱形徽记 + 得意黑白字 + 黑底斜签，块后面一道粉、一道黄绿斜块
func _draw_head(ci: Control, step: Dictionary) -> void:
	var w := ci.size.x
	var r := Rect2(Vector2(1.5, 1.5), Vector2(w - 1.5, HEAD_H - 1.5))
	var blk := VK.para_side(r, VK.SKEW, false)
	VK.fill(ci, blk, SKY)
	# 斜纹（很淡，让大色块不那么平）
	var xx := 160.0
	while xx < w + HEAD_H:
		VK.fill_clip(ci, PackedVector2Array([Vector2(xx, 0.0), Vector2(xx + 26.0, 0.0), Vector2(xx + 26.0 - HEAD_H * 0.5, HEAD_H), Vector2(xx - HEAD_H * 0.5, HEAD_H)]), blk, Color(1, 1, 1, 0.07))
		xx += 64.0
	ci.draw_line(Vector2(1.5, HEAD_H - 2.0), Vector2(w - HEAD_H * VK.SKEW, HEAD_H - 2.0), SKY_D, 4.0)
	var d := HEAD_H * VK.SKEW
	VK.fill(ci, VK.para(Rect2(Vector2(w + 6.0, 1.5), Vector2(14.0 + d, HEAD_H - 1.5))), PINKC)
	VK.fill(ci, VK.para(Rect2(Vector2(w + 26.0, 1.5), Vector2(7.0 + d, HEAD_H * 0.5))), VK.LIME)
	_badge(ci, Vector2(66.0, 48.0), 30.0, str(step.get("badge", "?")))
	var title := str(step.get("title", ""))
	var tw := VK.text(ci, _tf, title, 120.0, 48.0, 42, WHITE)
	var sub := str(step.get("sub", ""))
	if sub != "":
		VK.tag(ci, Vector2(120.0 + tw + 24.0, 31.0), sub, INK, WHITE, 22, 36.0)


# ====================================================================
# 右边的预览
# ====================================================================

## ci 绑的是自己那块（换卡时旧卡还在淡出，不能画到新卡上）
func _draw_prev(ci: Control) -> void:
	var rc := Rect2(Vector2.ZERO, PREV.size)
	var shape := VK.cut(rc, 0.0, 22.0, 0.0, 0.0)
	VK.fill(ci, VK.shift(shape, Vector2(7.0, 8.0)), SKY)
	VK.fill(ci, shape, PANEL)
	# 淡网格 + 两枚「+」，和局外页面的底同一套
	var g := 32.0
	var x := g
	while x < rc.size.x:
		ci.draw_line(Vector2(x, 2.0), Vector2(x, rc.size.y - 2.0), VK.GRID, 1.0)
		x += g
	var y := g
	while y < rc.size.y:
		ci.draw_line(Vector2(2.0, y), Vector2(rc.size.x - 2.0, y), VK.GRID, 1.0)
		y += g
	VK.cross(ci, Vector2(g * 1.0, rc.size.y - g), 6.0, Color(INK, 0.22))
	VK.cross(ci, Vector2(rc.size.x - g * 2.0, g * 2.0), 6.0, Color(INK, 0.22))
	VK.outline(ci, shape, INK, 2.5)
	match _pic:
		"loop":
			_pic_loop(ci, rc)
		"realms":
			_pic_realms(ci, rc)
		"wlv":
			_pic_wlv(ci, rc)
		"planets":
			_pic_planets(ci, rc)
		"done":
			_pic_done(ci, rc)
		_:
			if touch:
				_pic_phone(ci, rc)
			else:
				_pic_keys(ci, rc)
	VK.text(ci, _tf, "PREVIEW // " + {"loop": "LOOP", "realms": "REALM", "wlv": "WEAPON", "planets": "WORLD", "done": "CLEAR"}.get(_pic, "TOUCH" if touch else "KEYS"),
			14.0, 16.0, 14, VK.MUTE)


func _arrow(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w := 3.0) -> void:
	ci.draw_line(a, b, col, w, true)
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	VK.fill(ci, PackedVector2Array([b + d * 5.0, b - d * 13.0 + n * 8.0, b - d * 13.0 - n * 8.0]), col)


## 卡通手指：白色圆头 + 墨边；点 = 一圈扩散的粉环，按住 = 一圈走满的粉色进度环
func _finger(ci: CanvasItem, c: Vector2, hold: bool, ph: float) -> void:
	var tip := c + Vector2(12.0, 16.0)
	if hold:
		var k := fmod(ph, 1.6) / 1.6
		ci.draw_arc(c, 32.0, -PI * 0.5, -PI * 0.5 + TAU * minf(k * 1.4, 1.0), 40, PINKC, 5.0, true)
	else:
		var k2 := fmod(ph, 1.0)
		ci.draw_arc(c, 20.0 + 28.0 * k2, 0.0, TAU, 40, Color(PINKC, 0.9 * (1.0 - k2)), 4.0, true)
		if k2 < 0.25:
			tip = c + Vector2(7.0, 10.0)
	ci.draw_circle(tip + Vector2(6.0, 14.0), 10.0, WHITE, true, -1.0, true)
	ci.draw_arc(tip + Vector2(6.0, 14.0), 10.0, -0.2, PI + 0.2, 16, INK, 2.5, true)
	ci.draw_circle(tip, 13.0, WHITE, true, -1.0, true)
	ci.draw_arc(tip, 13.0, 0.0, TAU, 28, INK, 3.0, true)


## 手机：画一块小屏幕（淡蓝天空 + 青草地），照真实触屏按钮的位置摆（要按的那几颗黄绿、手指点它；摇杆 / 滑屏另画）
func _pic_phone(ci: CanvasItem, rc: Rect2) -> void:
	var vs := _vs()
	var asp := vs.x / maxf(vs.y, 1.0)
	var w := rc.size.x - 48.0
	var h := w / asp
	if h > rc.size.y - 48.0:
		h = rc.size.y - 48.0
		w = h * asp
	var scr := Rect2(rc.position + (rc.size - Vector2(w, h)) * 0.5, Vector2(w, h))
	# 机身：墨色圆角 + 底下一层实色厚度（皇家蓝）
	ci.draw_style_box(_sb(SKY_D, 22.0), Rect2(scr.grow(10.0).position + Vector2(5.0, 7.0), scr.grow(10.0).size))
	ci.draw_style_box(_sb(INK, 22.0), scr.grow(10.0))
	ci.draw_style_box(_sb(Color("cfe0ff"), 10.0), scr)
	var gnd := _sb(Color("9fe3c4"), 10.0)
	gnd.corner_radius_top_left = 0
	gnd.corner_radius_top_right = 0
	ci.draw_style_box(gnd, Rect2(scr.position + Vector2(0.0, h * 0.58), Vector2(w, h * 0.42)))
	# 云 + 木桩（让人知道这是游戏画面）
	for cc: Vector2 in [Vector2(0.22, 0.18), Vector2(0.72, 0.12)]:
		var cp := scr.position + Vector2(w * cc.x, h * cc.y)
		for o: Vector2 in [Vector2(-12, 2), Vector2(0, -4), Vector2(12, 2)]:
			ci.draw_circle(cp + o, 10.0, Color(1, 1, 1, 0.92), true, -1.0, true)
	var dc := scr.position + Vector2(w * 0.52, h * 0.52)
	var wood := Color("e2a86a")
	ci.draw_rect(Rect2(dc + Vector2(-6.0, -16.0), Vector2(12.0, 28.0)), wood, true)
	ci.draw_rect(Rect2(dc + Vector2(-6.0, -16.0), Vector2(12.0, 28.0)), INK, false, 2.0)
	ci.draw_circle(dc + Vector2(0.0, -22.0), 7.0, wood, true, -1.0, true)
	ci.draw_arc(dc + Vector2(0.0, -22.0), 7.0, 0.0, TAU, 20, INK, 2.0, true)
	var k := w / vs.x
	var hot: Array = []
	for id: String in _rows_hi:
		hot.append(id)
	# 摇杆
	var st_c := scr.position + Vector2(w * 0.16, h * 0.74)
	var on_move := hot.has("move")
	var lit_move := on_move or _rows_lo.has("move")
	var sr := 110.0 * k * 1.6
	ci.draw_circle(st_c, sr, Color(1, 1, 1, 0.34 if lit_move else 0.2), true, -1.0, true)
	ci.draw_arc(st_c, sr, 0.0, TAU, 40, Color(INK, 0.7 if lit_move else 0.3), 2.0, true)
	var kp := st_c
	if on_move:
		kp = st_c + Vector2(cos(_t * 2.2), sin(_t * 2.2)) * 110.0 * k
	_bevel_circle(ci, kp, 46.0 * k * 1.6, HOT if on_move else Color(1, 1, 1, 0.95 if lit_move else 0.6), 3.0, 0.0, Color(INK, 0.9 if lit_move else 0.35), 2.0)
	if on_move:
		_finger(ci, kp, true, _t)
	# 右半屏滑动 / 双指
	if hot.has("look"):
		var a := scr.position + Vector2(w * 0.62, h * 0.3)
		var off := sin(_t * 2.0) * w * 0.12
		_arrow(ci, a + Vector2(-w * 0.14, 0.0), a + Vector2(w * 0.14, 0.0), PINKC, 4.0)
		_arrow(ci, a + Vector2(w * 0.14, 0.0), a + Vector2(-w * 0.14, 0.0), PINKC, 4.0)
		_finger(ci, a + Vector2(off, 0.0) - Vector2(12.0, 16.0), true, 0.0)
	if hot.has("zoom") or _rows_lo.has("zoom"):
		var z := scr.position + Vector2(w * 0.62, h * 0.3 + (0.0 if not hot.has("look") else 44.0))
		var sp := 14.0 + 10.0 * (0.5 + 0.5 * sin(_t * 2.6))
		var zc := WHITE if hot.has("zoom") else Color(1, 1, 1, 0.6)
		for zp: Vector2 in [z + Vector2(-sp, sp * 0.6), z + Vector2(sp, -sp * 0.6)]:
			ci.draw_circle(zp, 9.0, zc, true, -1.0, true)
			ci.draw_arc(zp, 9.0, 0.0, TAU, 20, INK, 2.0, true)
	# 按钮
	var tc: Variant = touch_ctl
	var btn_hot: Array = []
	var btn_lo: Array = []
	for id: String in _rows_hi:
		var bid := str((Steps.CTRL.get(id, {}) as Dictionary).get("btn", ""))
		if bid != "":
			btn_hot.append(bid)
	for id: String in _rows_lo:
		var bid2 := str((Steps.CTRL.get(id, {}) as Dictionary).get("btn", ""))
		if bid2 != "":
			btn_lo.append(bid2)
	var hold_ids := []
	for id: String in _rows_hi:
		if str((Steps.CTRL.get(id, {}) as Dictionary).get("tc_note", "")) == "按住":
			hold_ids.append(str((Steps.CTRL.get(id, {}) as Dictionary).get("btn", "")))
	var tc_scr: GDScript = load("res://scripts/touch_controls.gd")
	var buttons: Array = tc_scr.get_script_constant_map().get("BUTTONS", []) if tc_scr != null else []
	var fingers: Array = []
	for b: Dictionary in buttons:
		var bid := str(b["id"])
		if bid in ["rp", "rn"]:
			continue
		var pos := Vector2.ZERO
		var r := float(b["r"])
		if tc != null and is_instance_valid(tc) and (tc as Object).has_method("_btn_pos"):
			pos = tc.call("_btn_pos", b)
			r = float(tc.call("_btn_r", b))
		else:
			var off2: Vector2 = b["off"]
			pos = (Vector2(vs.x, vs.y) if str(b["anchor"]) == "br" else Vector2(vs.x, 0.0)) + off2
		var p := scr.position + pos * k
		var rr := maxf(r * k, 8.0)
		var glyph := str(b["text"])
		var hs := {"shot": 0, "art": 1, "summon": 2, "ult": 3}
		if hs.has(bid):
			glyph = _skill_glyph(int(hs[bid]))
		elif bid == "weapon":
			glyph = "换"
		elif bid == "move":
			glyph = "飞"
		var is_hot := btn_hot.has(bid)
		var is_lo := btn_lo.has(bid)
		var fs := clampi(int(rr * 1.0), 10, 24)
		if is_hot:
			var pulse := 0.5 + 0.5 * sin(_t * 5.0)
			ci.draw_arc(p, rr + 6.0 + 4.0 * pulse, 0.0, TAU, 32, Color(PINKC, 0.85), 3.0, true)
			var press := 1.0 if fmod(_t + 0.4 * fingers.size(), 1.0) < 0.25 and not hold_ids.has(bid) else 0.0
			var fc := _bevel_circle(ci, p, rr, HOT, 3.0, press, INK, 2.0)
			_ttl(ci, fc, glyph, fs, INK)
			fingers.append([p, hold_ids.has(bid)])
		elif is_lo:
			var fc2 := _bevel_circle(ci, p, rr, WHITE, 3.0, 0.0, INK, 2.0)
			_ttl(ci, fc2, glyph, fs, INK)
		else:
			ci.draw_circle(p, rr, Color(1, 1, 1, 0.45), true, -1.0, true)
			ci.draw_arc(p, rr, 0.0, TAU, 28, Color(INK, 0.3), 1.5, true)
			_ttl(ci, p, glyph, fs, Color(INK, 0.45))
	# 手指最后画（压在按钮上面），最多两根
	for i in mini(fingers.size(), 2):
		_finger(ci, fingers[i][0], bool(fingers[i][1]), _t + 0.4 * i)


## 桌面：一块白色小键盘 + 一只鼠标，要按的键黄绿、一下一下按下去
func _pic_keys(ci: CanvasItem, rc: Rect2) -> void:
	var hot_keys: Array = []
	var lo_keys: Array = []
	var mouse_hot := ""
	var mouse_lo := ""
	for id: String in _rows_hi:
		var c: Dictionary = Steps.CTRL.get(id, {})
		hot_keys.append_array(c.get("keys", []))
		if c.has("mouse") and mouse_hot == "":
			mouse_hot = str(c["mouse"])
	for id: String in _rows_lo:
		var c2: Dictionary = Steps.CTRL.get(id, {})
		lo_keys.append_array(c2.get("keys", []))
		if c2.has("mouse") and mouse_lo == "":
			mouse_lo = str(c2["mouse"])
	var rows := [
		[["1", 1.0], ["2", 1.0], ["3", 1.0], ["4", 1.0], ["5", 1.0]],
		[["Tab", 1.4], ["Q", 1.0], ["W", 1.0], ["E", 1.0], ["R", 1.0], ["T", 1.0]],
		[["Caps", 1.6], ["A", 1.0], ["S", 1.0], ["D", 1.0], ["F", 1.0], ["G", 1.0], ["", 0.4], ["J", 1.0], ["K", 1.0], ["L", 1.0]],
		[["Shift", 2.0], ["Z", 1.0], ["X", 1.0], ["C", 1.0], ["V", 1.0], ["B", 1.0]],
		[["", 2.6], ["Space", 5.0]],
	]
	var u := 31.0
	var o := rc.position + Vector2(20.0, 58.0)
	# 键盘底板：白卡 + 墨边 + 实色蓝投影
	var kb := Rect2(o - Vector2(10.0, 10.0), Vector2(392.0, 5.0 * (u + 8.0) + 18.0))
	VK.fill(ci, VK.cut(Rect2(kb.position + Vector2(6.0, 7.0), kb.size), 0.0, 14.0, 0.0, 0.0), SKY)
	VK.fill(ci, VK.cut(kb, 0.0, 14.0, 0.0, 0.0), WHITE)
	VK.outline(ci, VK.cut(kb, 0.0, 14.0, 0.0, 0.0), INK, 2.5)
	for ri in rows.size():
		var x := o.x + float(ri) * 6.0
		var y := o.y + float(ri) * (u + 8.0)
		for kd: Array in rows[ri]:
			var nm := str(kd[0])
			var kw := u * float(kd[1]) + 5.0 * (float(kd[1]) - 1.0)
			if nm != "":
				var is_hot := hot_keys.has(nm)
				var is_lo := lo_keys.has(nm)
				var press := 1.0 if is_hot and fmod(_t, 1.0) < 0.22 else 0.0
				var face := HOT if is_hot else (VK.BLUE_L if is_lo else Color("f3f5fa"))
				var edge := INK if is_hot or is_lo else Color(INK, 0.4)
				var f := _bevel(ci, Rect2(Vector2(x, y), Vector2(kw, u - 4.0)), face, 0.12, 4.0, press, edge, false)
				var fs := 16 if nm.length() <= 1 else 13
				_ttl(ci, f.get_center() + Vector2(f.size.y * 0.06, 0.0), nm, fs, INK if is_hot or is_lo else Color(INK, 0.5))
			x += kw + 5.0
	# 鼠标（实物，还是圆的）
	var mc := rc.position + Vector2(rc.size.x - 66.0, rc.size.y * 0.5 + 4.0)
	var mw := 88.0
	var mh := 138.0
	var body := Rect2(mc - Vector2(mw, mh) * 0.5, Vector2(mw, mh))
	var mlit := mouse_hot != "" or mouse_lo != ""
	ci.draw_style_box(_sb(SKY, 44.0), Rect2(body.position + Vector2(5.0, 7.0), body.size))
	ci.draw_style_box(_sb(WHITE, 44.0, Color(INK, 1.0 if mlit else 0.5), 3.0), body)
	var ml := mouse_hot if mouse_hot != "" else mouse_lo
	var mcol := HOT if mouse_hot != "" else Color(SKY, 0.35)
	if ml == "L" or ml == "R":
		var lx := body.position.x + (0.0 if ml == "L" else mw * 0.5)
		var sb := _sb(mcol, 40.0)
		if ml == "L":
			sb.corner_radius_top_right = 0
		else:
			sb.corner_radius_top_left = 0
		sb.corner_radius_bottom_left = 0
		sb.corner_radius_bottom_right = 0
		ci.draw_style_box(sb, Rect2(Vector2(lx, body.position.y), Vector2(mw * 0.5, mh * 0.42)).grow(-4.0))
	ci.draw_line(body.position + Vector2(mw * 0.5, 4.0), body.position + Vector2(mw * 0.5, mh * 0.42), Color(INK, 0.6), 2.0)
	ci.draw_line(body.position + Vector2(4.0, mh * 0.42), body.position + Vector2(mw - 4.0, mh * 0.42), Color(INK, 0.6), 2.0)
	var wheel := Rect2(body.position + Vector2(mw * 0.5 - 6.0, 16.0), Vector2(12.0, 26.0))
	ci.draw_style_box(_sb(mcol if ml == "M" else VK.BLUE_L, 6.0, INK, 2.0), wheel)
	if ml == "move":
		var off := sin(_t * 2.4) * 26.0
		_arrow(ci, mc + Vector2(-50.0, mh * 0.6), mc + Vector2(50.0, mh * 0.6), PINKC, 3.5)
		_arrow(ci, mc + Vector2(50.0, mh * 0.6), mc + Vector2(-50.0, mh * 0.6), PINKC, 3.5)
		ci.draw_circle(mc + Vector2(off, mh * 0.6), 7.0, PINKC, true, -1.0, true)


## 玩法循环：主城 → 星球历练 → 修为 → 自动突破 → 新神通 → 主城（转着亮：亮的那块粉底白字）
func _pic_loop(ci: CanvasItem, rc: Rect2) -> void:
	var names := ["主城", "星球历练", "斩妖得修为", "修为满了突破", "开放新神通"]
	var cols := [VK.BLUE_L, Color("c9f3e8"), Color("fff0b8"), Color("e6dcff"), Color("efffb0")]
	var c := rc.get_center() + Vector2(0.0, 8.0)
	var R := minf(rc.size.x, rc.size.y) * 0.35
	var n := names.size()
	var lit := int(floorf(_t * 0.9)) % n
	var pts: Array[Vector2] = []
	for i in n:
		var a := -PI * 0.5 + TAU * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * R * 1.3, sin(a) * R))
	for i in n:
		var a2 := pts[i]
		var b2 := pts[(i + 1) % n]
		var d := (b2 - a2).normalized()
		_arrow(ci, a2 + d * 62.0, b2 - d * 62.0, PINKC if i == lit else Color(INK, 0.35), 4.0)
	for i in n:
		var on := i == lit
		var tw := font.get_string_size(str(names[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 36.0
		var bob := -4.0 if on else 0.0
		var r := Rect2(pts[i] - Vector2(tw * 0.5, 24.0 - bob), Vector2(tw, 44.0))
		var f := _bevel(ci, r, PINKC if on else cols[i], 0.18, 6.0, 0.0, INK, false)
		_txt(ci, f.get_center() + Vector2(f.size.y * 0.09, 0.0), str(names[i]), 22, WHITE if on else INK)


## 境界阶梯：八个境界从左往右升高（各自的境界色斜块），现在的那一级实色、头上一枚粉色「你」签
func _pic_realms(ci: CanvasItem, rc: Rect2) -> void:
	var names := ["觉醒者", "掌控者", "共鸣者", "超限者", "领域者", "支配者", "规则者", "超越者"]
	var n := names.size()
	var sw := (rc.size.x - 44.0) / float(n)
	var base := rc.position + Vector2(22.0, rc.size.y - 30.0)
	for i in n:
		var hgt := 84.0 + float(i) * (rc.size.y - 176.0) / float(n - 1)
		var r := Rect2(base + Vector2(sw * float(i) + 4.0, -hgt), Vector2(sw - 8.0, hgt - 6.0))
		var cur := i == clampi(_realm, 0, n - 1)
		var rcol := VK.realm_col(i)
		var col := rcol if cur else rcol.lerp(WHITE, 0.6)
		var f := _bevel(ci, r, col, 0.0, 6.0, 0.0, INK, false)
		var tc := WHITE if cur and rcol.get_luminance() < 0.7 else INK
		var nm := str(names[i])
		for j in nm.length():      # 段位名竖排，三个字
			_ttl(ci, f.position + Vector2(f.size.x * 0.5, 19.0 + 23.0 * float(j)), nm.substr(j, 1), 20, tc, 4 if tc == WHITE else 0)
		if cur:
			var bob := 4.0 * sin(_t * 3.0)
			var tp := f.position + Vector2(f.size.x * 0.5, -26.0 + bob)
			var tr := Rect2(tp - Vector2(22.0, 15.0), Vector2(44.0, 30.0))
			VK.fill(ci, VK.shift(VK.para(tr), Vector2(3.0, 4.0)), INK)
			VK.fill(ci, VK.para(tr), PINKC)
			_ttl(ci, tp, "你", 20, WHITE)
	_txt(ci, rc.position + Vector2(rc.size.x * 0.5, 46.0), "每个境界三层 · 修为满了自动突破", 21, SUB)


## 武器等级阶梯（2026-12-17，表在 weapon_xp/wx_skill.gd 的 STAGES）：七阶从左往右升高，解锁技能的阶粉色、属性里程碑的阶黄色；
## 柱子里竖写阶段名 + 底部一枚圆片（技能阶写这把武器触屏键上的字，属性阶写「冷」「觉」），头上「Lv5」，脚下一行这一阶给什么；
## 手里这把武器到了的阶实色、没到的淡色，现在这一阶头上一枚粉色「你」签（教学场里四招全借你用，这里照存档里的真实等级画）
func _pic_wlv(ci: CanvasItem, rc: Rect2) -> void:
	var hid := _wpn_hero if _wpn_hero != "" else (player.hero_id if player != null and player.hero_id != "" else HeroDefs.DEFAULT)
	var wid := HeroDefs.weapon_of_hero(hid)
	var glyphs: Array = HeroDefs.def_of(hid).get("touch", [])
	var cur := WxSk.shown_lv(wid)
	var st: Array = WxSk.STAGES
	var n := st.size()
	var sw := (rc.size.x - 36.0) / float(n)
	var base := rc.position + Vector2(18.0, rc.size.y - 50.0)
	for i in n:
		var e: Dictionary = st[i]
		var slv := int(e["lv"])
		var nx := int((st[i + 1] as Dictionary)["lv"]) if i + 1 < n else 9999
		var got := cur >= slv
		var skill := e.has("slot")
		var hgt := 100.0 + float(i) * 120.0 / float(n - 1)
		var r := Rect2(base + Vector2(sw * float(i) + 3.0, -hgt), Vector2(sw - 6.0, hgt - 4.0))
		var tone: Color = PINKC if skill else VK.YELLOW
		var f := _bevel(ci, r, tone if got else tone.lerp(WHITE, 0.62), 0.0, 5.0, 0.0, INK, false)
		var tc := WHITE if got and skill else INK
		var nm := str(e["name"])
		for j in nm.length():      # 阶段名竖排，两个字
			_ttl(ci, f.position + Vector2(f.size.x * 0.5, 17.0 + 20.0 * float(j)), nm.substr(j, 1), 17, tc, 4 if tc == WHITE else 0)
		var si := int(e.get("slot", 0))
		var g := (str(glyphs[si]) if si < glyphs.size() else str(WxSk.NUM[si])) if skill else str(e.get("glyph", ""))
		var cap := ("技能%s" % str(WxSk.NUM[si])) if skill else str(e.get("short", ""))
		var cc := f.position + Vector2(f.size.x * 0.5, f.size.y - 21.0)
		_bevel_circle(ci, cc, 15.0, WHITE, 3.0, 0.0, INK, 2.0)
		_ttl(ci, cc, g, 17, INK if got else SUB)
		_txt(ci, Vector2(f.get_center().x, f.position.y - 13.0), "Lv%d" % slv, 16, INK if got else SUB)
		_txt(ci, Vector2(f.get_center().x, base.y + 17.0), cap, 15, INK if got else SUB)
		if got and cur < nx:
			var bob := 3.0 * sin(_t * 3.0)      # 浮在「LvN」上面，别压住它
			var tp := f.position + Vector2(f.size.x * 0.5, -50.0 + bob)
			var tr := Rect2(tp - Vector2(20.0, 13.0), Vector2(40.0, 26.0))
			VK.fill(ci, VK.shift(VK.para(tr), Vector2(3.0, 4.0)), INK)
			VK.fill(ci, VK.para(tr), PINKC)
			_ttl(ci, tp, "你", 18, WHITE)
	_txt(ci, rc.position + Vector2(rc.size.x * 0.5, 46.0), "%s Lv.%d · 每升一级技能伤害 +1%%" % [HeroDefs.weapon_name(wid), cur], 20, SUB)


## 主城和头顶的四颗星球
func _pic_planets(ci: CanvasItem, rc: Rect2) -> void:
	var isl := rc.position + Vector2(rc.size.x * 0.5, rc.size.y - 56.0)
	# 浮岛：土 + 草 + 小房子
	var poly := PackedVector2Array()
	for i in 24:
		var a := PI * float(i) / 23.0
		poly.append(isl + Vector2(cos(a) * 134.0, sin(a) * 48.0))
	ci.draw_colored_polygon(poly, Color("f0c08e"))
	poly.append(poly[0])
	ci.draw_polyline(poly, INK, 2.5, true)
	var grass := VK.para(Rect2(isl + Vector2(-140.0, -12.0), Vector2(280.0, 16.0)), 0.3)
	VK.fill(ci, grass, Color("5fd39a"))
	VK.outline(ci, grass, INK, 2.5)
	for i in 5:
		var hx := -90.0 + 45.0 * float(i)
		var hh := 26.0 + 10.0 * float(i % 2)
		var hr := Rect2(isl + Vector2(hx - 14.0, -12.0 - hh), Vector2(28.0, hh))
		ci.draw_rect(hr, WHITE, true)
		ci.draw_rect(hr, INK, false, 2.0)
		var roof := PackedVector2Array([isl + Vector2(hx - 20.0, -12.0 - hh), isl + Vector2(hx + 20.0, -12.0 - hh), isl + Vector2(hx, -30.0 - hh)])
		ci.draw_colored_polygon(roof, PINKC if i % 2 == 0 else SKY)
		roof.append(roof[0])
		ci.draw_polyline(roof, INK, 2.0, true)
	_txt(ci, isl + Vector2(0.0, 24.0), "主城", 22, INK, 6, WHITE)
	# 2026-12-10 星球只剩三颗（hub_planets.gd）
	var pl := [["涩谷", "觉醒者", PINKC], ["旧金山", "觉醒者", VK.YELLOW], ["试剑台", "领域者", VK.VIOLET]]
	for i in pl.size():
		var px := rc.position.x + rc.size.x * (0.2 + 0.3 * float(i))
		var py := rc.position.y + 70.0 + (18.0 if i % 2 == 1 else 0.0) + 4.0 * sin(_t * 1.6 + float(i))
		var col: Color = pl[i][2]
		ci.draw_arc(Vector2(px, py), 42.0, PI * 0.92, PI * 2.08, 24, Color(INK, 0.5), 3.0, true)
		_bevel_circle(ci, Vector2(px, py), 30.0, col, 4.0, 0.0, INK, 2.5)
		_txt(ci, Vector2(px, py + 54.0), str(pl[i][0]), 21, INK)
		VK.tag(ci, Vector2(px - 24.0, py + 68.0), str(pl[i][1]), INK, WHITE, 16, 26.0)
	# 往上飞的箭头
	var k := fmod(_t * 0.6, 1.0)
	var s := isl + Vector2(0.0, -78.0)
	_arrow(ci, s, s + Vector2(0.0, -56.0), PINKC, 4.0)
	ci.draw_circle(s + Vector2(0.0, -56.0 * k), 6.0, PINKC, true, -1.0, true)


## 学完：一圈漫画放射线 + 彩色小星星绕着转，中间一枚青色大圆钮 + 白色对勾
func _pic_done(ci: CanvasItem, rc: Rect2) -> void:
	var c := rc.get_center() + Vector2(0.0, 6.0)
	var p := 0.5 + 0.5 * sin(_t * 2.4)
	for i in 18:
		var a := TAU * float(i) / 18.0 + _t * 0.15
		var r0 := 96.0
		var r1 := 150.0 + 12.0 * sin(float(i) * 2.3) + 6.0 * p
		var wd := 0.05
		VK.fill(ci, PackedVector2Array([c + Vector2.from_angle(a - wd) * r0, c + Vector2.from_angle(a) * r1, c + Vector2.from_angle(a + wd) * r0]), Color(VK.YELLOW, 0.7))
	var sc := [VK.YELLOW, SKY, PINKC, VK.LIME]
	for i in 10:
		var a2 := TAU * float(i) / 10.0 + _t * 0.4
		var sp := c + Vector2(cos(a2), sin(a2)) * (118.0 + 8.0 * p)
		_star(ci, sp, 11.0 + 3.0 * sin(_t * 3.0 + float(i)), sc[i % sc.size()])
	var fc := _bevel_circle(ci, c, 78.0, MINT, 8.0, 0.0, INK, 4.0)
	ci.draw_polyline(PackedVector2Array([fc + Vector2(-34.0, 2.0), fc + Vector2(-8.0, 28.0), fc + Vector2(38.0, -24.0)]), INK, 18.0, true)
	ci.draw_polyline(PackedVector2Array([fc + Vector2(-34.0, 2.0), fc + Vector2(-8.0, 28.0), fc + Vector2(38.0, -24.0)]), WHITE, 10.0, true)


func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + PI * float(i) / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, INK, 2.0, true)


# ====================================================================
# 顶上的目标条 / 跳过
# ====================================================================

func show_goal(badge: String, text: String, n: int, need: int) -> void:
	_bar_badge = badge
	_bar_text = text
	_bar_n = n
	_bar_need = need
	_bar.visible = true


func hide_goal() -> void:
	_bar.visible = false


func goal_done() -> void:
	_bar_ok = 1.0
	_bar_n = _bar_need


func show_skip(on: bool) -> void:
	_skip.text = skip_text
	_skip.visible = on


## 目标条：白色斜切立体条（底座 + 卡面，点它卡面下沉），左边黄色菱形徽记，下面一根圆润描边细条（蓝填充，几步就刻几道）；
## 完成时整条变青、弹一下、徽记换成对勾
func _draw_bar() -> void:
	var b := _bar
	var ok := _bar_ok > 0.0
	var pop := 1.0 + 0.07 * sin(clampf(1.0 - _bar_ok, 0.0, 1.0) * PI) if ok else 1.0
	var bs := Vector2(b.size.x, b.size.y - 8.0)
	var rc := Rect2((bs - bs * pop) * 0.5, bs * pop)
	var f := _bevel(b, rc, MINT if ok else WHITE, 0.14, 7.0, 1.0 if b.is_pressed() else 0.0)
	var bc := f.position + Vector2(44.0, f.size.y * 0.5 - 1.0)
	if ok:
		_badge(b, bc, 24.0, "", WHITE)
		b.draw_polyline(PackedVector2Array([bc + Vector2(-11.0, 0.0), bc + Vector2(-3.0, 9.0), bc + Vector2(12.0, -9.0)]), MINT.darkened(0.3), 6.0, true)
	else:
		_badge(b, bc, 24.0, _bar_badge)
	var txt := "完成！" if ok else _bar_text
	var ty := f.position.y + 27.0
	var cnt := "%d / %d" % [_bar_n, _bar_need]
	var show_cnt := _bar_need > 1 or ok
	var cw := VK.text_w(_tf, cnt, 28) if show_cnt else 0.0
	var tx := f.position.x + 84.0
	var max_w := f.end.x - 30.0 - cw - 16.0 - tx
	if ok:
		VK.text(b, _tf, txt, tx, ty, 30, WHITE, 0, 6, MINT.darkened(0.45))
	else:
		var fs := VK.fit_fs(font, txt, 26, max_w, 21)
		VK.text(b, font, txt, tx, ty, fs, INK)
	if show_cnt:
		VK.text(b, _tf, cnt, f.end.x - 30.0, ty, 28, WHITE if ok else PINKC, 2, 6 if ok else 0, MINT.darkened(0.45))
	# 进度：圆润描边细条（2026-12-17 全游戏统一 slim_bar；原来的斜切分段条删了），几步的就在条上刻几道
	var k := clampf(float(_bar_n) / float(maxi(_bar_need, 1)), 0.0, 1.0)
	var track := Rect2(Vector2(tx, f.end.y - 23.0), Vector2(f.end.x - 40.0 - tx, 10.0))
	var notes: Array[float] = []
	if _bar_need > 1 and _bar_need <= 12:
		for i in range(1, _bar_need):
			notes.append(float(i) / float(_bar_need))
	var pen := HudPen.Pen.new()
	SlimBar.paint(pen, track, {"k": k, "col": WHITE if ok else Color("3f8cff"), "col2": WHITE if ok else Color("74c6ff"), "tips": false,
		"track": Color(1, 1, 1, 0.5) if ok else VK.BG_DEEP, "edge": Color(INK, 0.55), "notches": notes})
	pen.flush(b)
	if not ok:
		VK.text(b, font, "点这里重看说明", b.size.x * 0.5, b.size.y + 18.0, 21, INK, 1, 6, WHITE)


# ====================================================================
# 星球介绍片的画面标注（tutor_film.gd 录片时每帧喂；真实画面上画圈 + 气泡 + 顶部说明）
# ====================================================================

## 片子在教学卡里缩小播放：录的时候标注整体放大 sky_scale 倍，缩小后字还看得清
var sky_scale := 1.0
var sky_badge := "星"                # 顶部说明左边菱形徽记里的字（示范小视频用招式的字）


## 目标不在画面里（主城引导，tutor_guide.gd）：屏幕边上一颗粉色立体圆钮，里面白箭头朝 ang 指出去、一跳一跳，旁边写目标的名字
func _edge_arrow(ci: CanvasItem, p: Vector2, ang: float, t: String, pulse: float) -> void:
	var d := Vector2.from_angle(ang)
	var c := p + d * 8.0 * pulse
	var f := _bevel_circle(ci, c, 36.0, PINKC, 5.0)
	var tip := f + d * 20.0
	var side := d.orthogonal() * 15.0
	var tri := PackedVector2Array([tip, f - d * 10.0 + side, f - d * 4.0, f - d * 10.0 - side])
	ci.draw_colored_polygon(tri, WHITE)
	ci.draw_polyline(PackedVector2Array([tip, f - d * 10.0 + side, f - d * 4.0, f - d * 10.0 - side, tip]), INK, 2.5, true)
	if t != "":
		# 名字放在圆钮朝屏幕里的那一侧
		_ttl(ci, f - d * 70.0, t, 26, INK, 6, WHITE)


func set_sky(marks: Array, caption: String, sub: String) -> void:
	_sky_marks = marks
	_sky_cap = caption
	_sky_sub = sub
	_sky.visible = true
	_sky.queue_redraw()


func clear_sky() -> void:
	_sky.visible = false
	_sky_marks = []


func _draw_sky() -> void:
	var ci := _sky
	var vs := _vs()
	var S := sky_scale
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	for m: Dictionary in _sky_marks:
		var p: Vector2 = m["p"]
		if bool(m.get("off", false)):
			_edge_arrow(ci, p, float(m["ang"]), str(m.get("t", "")), pulse)
			continue
		var r := clampf(float(m["r"]), 26.0, 420.0)
		var hot := bool(m.get("hot", false))
		var rr := r + 12.0 * S + (6.0 * S * pulse if hot else 0.0)
		var col := PINKC if hot else WHITE
		ci.draw_arc(p, rr, 0.0, TAU, 96, INK, (9.0 if hot else 6.0) * S, true)
		ci.draw_arc(p, rr, 0.0, TAU, 96, col, (5.0 if hot else 3.0) * S, true)
		if not hot or str(m["t"]) == "":
			# 别的星：只在圈下面写个小名字（没名字的只画圈）
			if str(m["t"]) != "":
				_ttl(ci, p + Vector2(0.0, rr + 24.0 * S), str(m["t"]), int(22 * S), INK, int(6 * S), WHITE)
			continue
		# 正在看的那颗：右边（靠右就放左边）一只白色斜切气泡；以圈边上那点为锚整体放大 S 倍
		var tw := maxf(_tf.get_string_size(str(m["t"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x, font.get_string_size(str(m["s"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 34.0) + 56.0
		var bs := Vector2(tw, 100.0)
		var right := p.x + rr + (40.0 + bs.x) * S < vs.x - 24.0
		var edge := p + Vector2(rr if right else -rr, 0.0).rotated(-0.35 if right else 0.35)
		ci.draw_set_transform(edge * (1.0 - S), 0.0, Vector2(S, S))
		var bp := edge + Vector2(40.0, -bs.y * 0.45) if right else edge + Vector2(-40.0 - bs.x, -bs.y * 0.45)
		var tip := Vector2(bp.x if right else bp.x + bs.x, bp.y + bs.y * 0.55)
		ci.draw_line(edge, tip, INK, 7.0, true)
		ci.draw_line(edge, tip, col, 3.5, true)
		ci.draw_circle(edge, 7.0, INK, true, -1.0, true)
		ci.draw_circle(edge, 4.5, col, true, -1.0, true)
		var f := _bevel(ci, Rect2(bp, bs), WHITE, 0.12, 7.0)
		VK.text(ci, _tf, str(m["t"]), f.position.x + 30.0, f.position.y + 30.0, 34, INK)
		var sw := font.get_string_size(str(m["s"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x + 34.0
		var sp := Rect2(f.position + Vector2(22.0, 56.0), Vector2(sw, 34.0))
		VK.fill(ci, VK.para(sp), VK.LIME)
		_txt(ci, sp.get_center(), str(m["s"]), 23, INK)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 顶部说明（左边菱形徽记的白色斜切大条），以屏幕顶边中点为锚放大
	if _sky_cap != "":
		var top := Vector2(vs.x * 0.5, 0.0)
		ci.draw_set_transform(top * (1.0 - S), 0.0, Vector2(S, S))
		var w1 := _tf.get_string_size(_sky_cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		var w2 := font.get_string_size(_sky_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x if _sky_sub != "" else 0.0
		var cw := maxf(w1, w2) + 160.0
		var ch := 108.0 if _sky_sub != "" else 76.0
		var cr := Rect2(Vector2(top.x - cw * 0.5, 16.0), Vector2(cw, ch))
		var cf := _bevel(ci, cr, WHITE, 0.12, 8.0)
		_badge(ci, cf.position + Vector2(56.0, cf.size.y * 0.5 - 1.0), 27.0, sky_badge)
		VK.text(ci, _tf, _sky_cap, cf.position.x + 104.0, cf.position.y + (36.0 if _sky_sub != "" else cf.size.y * 0.5), 34, INK)
		if _sky_sub != "":
			VK.text(ci, font, _sky_sub, cf.position.x + 104.0, cf.position.y + 76.0, 23, SUB)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
