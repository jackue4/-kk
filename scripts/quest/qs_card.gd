extends CanvasLayer
## NQ-01 首次教学卡（设计 _tasks/newbie/DESIGN.md 第 5 节；2026-12-22 负责人：参考图的「横贯一条 + 实机视频 + 一段话」，但布局要和原版拉开差异）：
##   画面暂停 + 虚化压暗 → 横贯全屏一条白面：顶条是靛蓝到天蓝的渐变，铺一层细碎的切面三角纹理；左栏往下多延一截、S 弧线向右收起，下面垫斜纹深色底条；左栏大字标题 + 渐隐细线、
##   一段话（关键词粉色），下面页码短杠 + 浅灰胶囊「下一页」；右边一张白边大视频，上下都探出条外，循环播一小段实机画面。
## 用法：var c := QsCard.new(); add_child(c); c.open("dodge", {"touch": true, "touch_ctl": 触屏层}); await c.closed
##   opt：touch 手机文案 | pause_world 暂停世界（默认 true；联机时传 false，只挡输入不停世界）| touch_ctl 触屏层（开着时 blocked）
## 视频：内容包 common_newbie 的 data/<clip>.ogv，本地直读；网页看哪张取哪张。没有视频就在框里画一枚图标，不影响看字。
## 静态的东西（条、纹、框）只在改窗口大小时重画。故意不写 class_name：const QsCard := preload("res://scripts/quest/qs_card.gd")。

signal closed(id: String)
signal paged(i: int)

const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const PhBlur := preload("res://scripts/phone/ph_blur.gd")
const QD := preload("res://scripts/quest/qs_defs.gd")

const LAYER := 61              # 盖住 HUD 和解锁卡（60），压在手机（62）下面
const GUARD := 0.6             # 刚弹出这么久不认输入：打架时连点的那几下不会把卡点掉
const W := 1600.0              # 版心宽：更宽的屏左右留白，条本身照样通到边

# 条内坐标（条左上角为 0,0；x 是版心里的，画的时候加 _ox）
const BAND_H := 492.0           # 连底条一共多高
const LOW := 468.0             # 白面下沿：左边文字这半往下多延一截……
const HIGH := 396.0            # ……过了按钮用一道 S 弧线收上去，沿着视频下沿走平（负责人 2026-12-22 画的箭头）
const BEND := Vector2(556.0, 672.0)                   # S 弧线从哪到哪（版心里的 x）
const STRIP_H := 36.0          # 渐变顶条
const FRAME := Rect2(676.0, -16.0, 824.0, 424.0)      # 视频的白边框：比条高，上下探出去
const VID := Rect2(688.0, -4.0, 800.0, 400.0)         # 视频 2:1
const HEAD := Vector2(120.0, 86.0)                    # 标题：图标左沿、字的中线
const TEXT := Rect2(120.0, 146.0, 510.0, 210.0)
const DOTS := Vector2(122.0, 413.0)                   # 页码短杠的左端
const BTN := Rect2(330.0, 383.0, 214.0, 60.0)

const STRIP_COLS: Array[Color] = [Color("2b25a8"), Color("2f4df0"), Color("2f8dff"), Color("5fd6ff")]      # 顶条从左到右
const TRI := 18.0              # 顶条纹理一格三角多大（STRIP_H 要是它的整数倍）
const BTN_FACE := Color("e4e4e6")
const BTN_RING := Color("2a2b30")
const FOOT := Color("1b1d25")
const DARK2 := Color("23262f")
const BLUE_L := Color("8fb0ff")
const FS := 30

var card := ""
var page := 0
var touch := false
var vid: VideoStreamPlayer = null       # 自检用
var btn: Button = null

var _root: Control
var _veil: Control
var _blur: ColorRect
var _band: Control
var _face: Control
var _text: RichTextLabel
var _dots: Control
var _pic: Control
var _ox := 0.0
var _vs := Vector2.ZERO
var _age := 0.0
var _closing := false
var _opened := false
var _paused_by_me := false
var _pause_world := true
var _mouse_was := Input.MOUSE_MODE_VISIBLE
var _touch_ctl: Node = null
var _touch_was := false
var _pack := false                      # 内容包我 ensure 过
var _tmp := ""                          # 网页把视频字节写到这儿再播


func open(id: String, opt := {}) -> void:
	if _opened or not QD.CARDS.has(id):
		return
	_opened = true
	card = id
	page = 0
	touch = bool(opt.get("touch", false))
	_pause_world = bool(opt.get("pause_world", true))
	_touch_ctl = opt.get("touch_ctl") as Node
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_hold(true)
	_blur.set("target", 1.0)
	_place()
	_show_page(false)
	# 入场：条从中线展开，里面的东西随后淡入
	_veil.modulate.a = 0.0
	_band.pivot_offset = Vector2(0.0, BAND_H * 0.5)
	_band.scale = Vector2(1.0, 0.0)
	var tw := VKFx.tween(self).set_parallel(true)
	tw.tween_property(_veil, "modulate:a", 1.0, 0.22)
	tw.tween_property(_band, "scale:y", 1.0, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for c: CanvasItem in [_pic, _text, _dots, btn]:
		c.modulate.a = 0.0
		tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(0.16)
	_pic.scale = Vector2(0.94, 0.94)
	tw.tween_property(_pic, "scale", Vector2.ONE, 0.3).set_delay(0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_load_clip()


## 下一页；最后一页就关
func next() -> void:
	if _closing or _age < GUARD:
		return
	if page + 1 >= QD.pages(card):
		close()
		return
	page += 1
	_age = GUARD - 0.25
	_show_page(true)
	paged.emit(page)


func close() -> void:
	if _closing or not _opened:
		return
	_closing = true
	_blur.set("target", 0.0)
	_hold(false)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit(card)
	var tw := VKFx.tween(self).set_parallel(true)
	tw.tween_property(_veil, "modulate:a", 0.0, 0.18)
	tw.tween_property(_band, "modulate:a", 0.0, 0.14)
	tw.tween_property(_band, "scale:y", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_interval(0.12)        # 等虚化自己收干净（它负责把主视口 3D 开回来）
	tw.chain().tween_callback(queue_free)


func _exit_tree() -> void:
	if _opened and not _closing:
		_hold(false)
	if vid != null and is_instance_valid(vid):
		vid.stop()
	if _pack:
		_pack = false
		var ct := _content()
		if ct != null:
			ct.call("release", QD.CLIP_PACK)
	if _tmp != "":
		DirAccess.remove_absolute(_tmp)
		_tmp = ""


func _process(dt: float) -> void:
	_age += dt
	if get_viewport().get_visible_rect().size != _vs:
		_place()


## 键盘全吃掉（不然 Esc 会在卡后面开手机、J 会出拳），只认确定键；鼠标 / 触摸交给按钮
func _input(ev: InputEvent) -> void:
	if _closing or not _opened:
		return
	if ev is InputEventKey or ev is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if not ev.is_pressed() or ev.is_echo():
			return
		var k := ev as InputEventKey
		if (k != null and k.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]) or ev.is_action_pressed("ui_accept"):
			next()


## 停世界、放鼠标、关触屏层；关卡片时原样还回去
func _hold(on: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree      # 换关卡时自己可能已经不在树里
	if on:
		if _pause_world and not tree.paused:
			tree.paused = true
			_paused_by_me = true
		_mouse_was = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _touch_ctl != null:
			_touch_was = bool(_touch_ctl.get("blocked"))
			_touch_ctl.set("blocked", true)
		return
	if _paused_by_me:
		tree.paused = false
		_paused_by_me = false
	if _mouse_was == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = _mouse_was
	if _touch_ctl != null and is_instance_valid(_touch_ctl):
		_touch_ctl.set("blocked", _touch_was)


# ---------------------------------------------------------------- 搭
func _ctl(parent: Node, draw_fn := Callable()) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if draw_fn.is_valid():
		c.draw.connect(draw_fn.bind(c))
	parent.add_child(c)
	return c


func _build() -> void:
	_blur = PhBlur.new()
	add_child(_blur)
	_root = _ctl(self)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_to_group("touch_ui")
	_veil = _ctl(_root, _draw_veil)
	_band = _ctl(_root)
	_face = _ctl(_band, _draw_face)
	_pic = _ctl(_band)
	_ctl(_pic, _draw_frame).name = "Frame"
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("normal_font", VK.body())
	_text.add_theme_font_size_override("normal_font_size", FS)
	_text.add_theme_color_override("default_color", Color("26272c"))
	_text.add_theme_constant_override("line_separation", 12)
	_text.size = TEXT.size
	_band.add_child(_text)
	_dots = _ctl(_band, _draw_dots)
	btn = flat_button("下一页", BTN.size)
	btn.name = "Next"
	btn.pressed.connect(next)
	_band.add_child(btn)


func _place() -> void:
	_vs = get_viewport().get_visible_rect().size
	_ox = roundf((_vs.x - W) * 0.5)
	_root.size = _vs
	_veil.size = _vs
	_band.position = Vector2(0.0, roundf(_vs.y * 0.487 - BAND_H * 0.5))
	_band.size = Vector2(_vs.x, BAND_H)
	_face.size = _band.size
	_pic.position = Vector2(_ox, 0.0)
	_pic.pivot_offset = FRAME.get_center()
	_text.position = TEXT.position + Vector2(_ox, 0.0)
	_dots.position = DOTS + Vector2(_ox, 0.0)
	btn.position = BTN.position + Vector2(_ox, 0.0)
	for c: CanvasItem in [_veil, _face]:
		c.queue_redraw()


func _show_page(anim: bool) -> void:
	_text.text = QD.page_bb(card, page, touch, VK.PINK)
	var last := page + 1 >= QD.pages(card)
	btn.text = "知道了" if last else "下一页"
	_dots.queue_redraw()
	if anim:
		_text.modulate.a = 0.0
		_text.position.x = TEXT.position.x + _ox + 18.0
		var tw := VKFx.tween(_text).set_parallel(true)
		tw.tween_property(_text, "modulate:a", 1.0, 0.18)
		tw.tween_property(_text, "position:x", TEXT.position.x + _ox, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- 视频
func _content() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Content")


func _load_clip() -> void:
	var ct := _content()
	var rel := "data/%s.ogv" % str(QD.CARDS[card]["clip"])
	if ct == null or not FileAccess.file_exists("res://content/%s/pack.json" % QD.CLIP_PACK) and not OS.has_feature("web"):
		return
	_pack = true
	if not bool(ct.call("ensure", QD.CLIP_PACK)):
		if not bool(await ct.call("wait_ready", QD.CLIP_PACK)):
			_pack = false       # 失败时引用已经回滚了
			return
	if not is_inside_tree() or _closing:
		return
	var p := str(ct.call("file_path", QD.CLIP_PACK, rel))
	if p == "" and OS.has_feature("web"):
		var bytes: PackedByteArray = await ct.call("read_bytes_async", QD.CLIP_PACK, rel)
		if bytes.is_empty() or not is_inside_tree() or _closing:
			return
		p = "user://qs_clip_%d.ogv" % get_instance_id()
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f == null:
			return
		f.store_buffer(bytes)
		f.close()
		_tmp = p
	if p == "":
		return
	var st := VideoStreamTheora.new()
	st.file = p
	vid = VideoStreamPlayer.new()
	vid.name = "Clip"
	vid.stream = st
	vid.expand = true
	vid.loop = true
	vid.volume_db = -80.0
	vid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vid.position = VID.position
	vid.size = VID.size
	var sh := _ctl(_pic, _draw_shadow)
	_pic.add_child(vid)
	_pic.move_child(sh, 0)
	_pic.move_child(vid, 1)
	vid.play()
	(_pic.get_node("Frame") as Control).queue_redraw()


## 扁平胶囊按钮（负责人 2026-12-22：「按钮风格都用图二这种即可，图一这种风格太假了」）：浅灰平涂 + 一圈深色细边 + 黑粗体字，
## 不要渐变、厚度、高光、软影。按下 / 悬停只换底色。新手任务这一套界面的按钮都走这里
static func flat_button(txt: String, sz: Vector2, fs := 26) -> Button:
	var b := Button.new()
	b.text = txt
	b.size = sz
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", VK.body())
	b.add_theme_font_size_override("font_size", fs)
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color("26272c"))
	var face := {"normal": BTN_FACE, "hover": Color("f4f4f6"), "pressed": Color("c6c7cc"), "disabled": Color("c6c7cc")}
	for k: String in face:
		var st := StyleBoxFlat.new()
		st.bg_color = face[k]
		st.border_color = BTN_RING
		st.set_border_width_all(5)
		st.set_corner_radius_all(int(sz.y * 0.5))
		st.corner_detail = 16
		st.anti_aliasing_size = 1.0
		b.add_theme_stylebox_override(k, st)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


# ---------------------------------------------------------------- 画
func _draw_veil(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, _vs), Color(0.03, 0.04, 0.09, 0.4))


## 白面 + 蓝色顶条 + 底边深线 + 标题签
func _draw_face(ci: Control) -> void:
	var w := _vs.x
	VKSoft.shadow(ci, Rect2(0.0, 0.0, w, BAND_H), 2.0, 0.0, 26.0, Color(0.0, 0.0, 0.0, 0.35), Vector2.ZERO)
	# 深色底条 + 斜纹：先铺满，再让白面盖上去，露出来的就是弧线下面那一截
	ci.draw_rect(Rect2(0.0, HIGH - 4.0, w, BAND_H - HIGH + 4.0), FOOT)
	var hh := BAND_H - HIGH
	var seg := PackedVector2Array()
	var lx := -hh
	while lx < w:
		seg.append(Vector2(lx, BAND_H))
		seg.append(Vector2(lx + hh, HIGH))
		lx += 12.0
	ci.draw_multiline(seg, Color(1.0, 1.0, 1.0, 0.035), 4.0)
	# 白面：竖着切片，每片上下两端按高度取色（凹多边形直接画，渐变会被三角剖分弄花）
	var top := Color("ffffff")
	var bot := Color("e6ecf8")
	var xs := PackedFloat32Array([0.0])
	for i in 25:
		xs.append(_ox + lerpf(BEND.x, BEND.y, float(i) / 24.0))
	xs.append(w)
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var edge := PackedVector2Array()
	var ecol := PackedColorArray()
	for i in xs.size() - 1:
		var x0 := xs[i]
		var x1 := xs[i + 1]
		var y0 := _bottom(x0)
		var y1 := _bottom(x1)
		var c0 := top.lerp(bot, y0 / LOW)
		var c1 := top.lerp(bot, y1 / LOW)
		pts.append_array(PackedVector2Array([Vector2(x0, 0.0), Vector2(x1, 0.0), Vector2(x1, y1), Vector2(x0, 0.0), Vector2(x1, y1), Vector2(x0, y0)]))
		cols.append_array(PackedColorArray([top, top, c1, top, c1, c0]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _seq(pts.size()), pts, cols)
	# 左下角一片渐隐网点、视频后面一块淡蓝斜面：给白面一点层次
	VK.halftone(ci, Rect2(0.0, LOW - 158.0, maxf(_ox + 100.0, 90.0), 150.0), 15.0, Color(VK.BLUE, 0.13), false)
	var bx := _ox + FRAME.position.x - 4.0
	ci.draw_colored_polygon(PackedVector2Array([Vector2(bx + 82.0, STRIP_H), Vector2(w, STRIP_H), Vector2(w, HIGH), Vector2(bx, HIGH)]), Color(VK.BLUE, 0.09))
	# 弧线上的亮线：和顶条同一组颜色
	for x: float in xs:
		edge.append(Vector2(x, _bottom(x)))
		ecol.append(_strip_col(0.25 + 0.75 * x / maxf(w, 1.0)))
	ci.draw_polyline_colors(edge, ecol, 5.0, true)
	_draw_strip(ci, w)
	# 标题：图标 + 大字直接写在白面上，下面一道往右渐隐的细线
	var nm := str(QD.CARDS[card]["name"])
	var x := _ox + HEAD.x
	VKIcons.draw(ci, str(QD.CARDS[card]["icon"]), Rect2(x - 4.0, HEAD.y - 21.0, 42.0, 42.0), VK.BLUE, VK.PINK)
	VK.text(ci, VK.title(), nm, x + 50.0, HEAD.y, 46, VK.INK)
	var y := HEAD.y + 33.0
	var c0 := Color(VK.BLUE, 0.55)
	var c1 := Color(VK.BLUE, 0.0)
	ci.draw_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + TEXT.size.x, y), Vector2(x + TEXT.size.x, y + 2.0), Vector2(x, y + 2.0)]), PackedColorArray([c0, c1, c1, c0]))


## 顶条：横向渐变 + 一层小三角切面（每块明暗按格子号散开，越往右越亮越密）+ 下沿一道亮线。
## 全部攒成一个三角形数组一次画完：网页档里逐块 draw_* 会多出几百次绘制调用
func _draw_strip(ci: Control, w: float) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var rows := int(STRIP_H / TRI)
	var n := int(ceilf(w / TRI)) + 1
	for r in rows:
		var y0 := float(r) * TRI
		var y1 := y0 + TRI
		for i in n:
			var x0 := float(i) * TRI
			# 相邻两行对角线反着来，拼出菱形
			var flip := (i + r) % 2 == 0
			var a := Vector2(x0, y0)
			var b := Vector2(x0 + TRI, y0)
			var c := Vector2(x0 + TRI, y1)
			var d := Vector2(x0, y1)
			for t in 2:
				var tri: Array = ([a, b, c] if t == 0 else [a, c, d]) if flip else ([a, b, d] if t == 0 else [b, c, d])
				var hs := (i * 7919 + r * 104729 + t * 1299709 + 17) * 48271 % 2147483647
				var u := float(hs % 997) / 997.0
				var k := clampf(x0 / maxf(w, 1.0), 0.0, 1.0)
				# 同一格的两半一明一暗（菱形切面），再叠一点随机
				var lift := ((0.055 if (t == 0) == flip else -0.055) + (u - 0.5) * 0.11) * lerpf(0.9, 1.5, k)
				if u > 0.95 and t == 0:
					lift += 0.2      # 零星几块特别亮，像闪了一下
				for v: Vector2 in tri:
					pts.append(v)
					var col := _strip_col(v.x / maxf(w, 1.0))
					cols.append(col.lightened(lift) if lift >= 0.0 else col.darkened(-lift))
	# 下沿：3 像素亮线
	var m := 24
	for i in m:
		var u0 := float(i) / float(m)
		var u1 := float(i + 1) / float(m)
		var q0 := _strip_col(u0).lightened(0.45)
		var q1 := _strip_col(u1).lightened(0.45)
		pts.append_array(PackedVector2Array([Vector2(u0 * w, STRIP_H - 3.0), Vector2(u1 * w, STRIP_H - 3.0), Vector2(u1 * w, STRIP_H),
				Vector2(u0 * w, STRIP_H - 3.0), Vector2(u1 * w, STRIP_H), Vector2(u0 * w, STRIP_H)]))
		cols.append_array(PackedColorArray([q0, q1, q1, q0, q1, q0]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _seq(pts.size()), pts, cols)


## 白面下沿在 x 处的高度：左低右高，中间一道 S 弧线
func _bottom(x: float) -> float:
	return lerpf(LOW, HIGH, smoothstep(_ox + BEND.x, _ox + BEND.y, x))


static func _seq(n: int) -> PackedInt32Array:
	var idx := PackedInt32Array()
	idx.resize(n)
	for i in n:
		idx[i] = i
	return idx


static func _strip_col(u: float) -> Color:
	var f := clampf(u, 0.0, 1.0) * float(STRIP_COLS.size() - 1)
	var i := mini(int(f), STRIP_COLS.size() - 2)
	return STRIP_COLS[i].lerp(STRIP_COLS[i + 1], f - float(i))


## 视频的白边框（带软影）；没有视频就垫一块深色画图标
func _draw_frame(ci: Control) -> void:
	if vid == null:
		VKSoft.shadow(ci, FRAME, 26.0, 0.0, 18.0, Color(0.02, 0.05, 0.16, 0.4), Vector2(0.0, 8.0))
		VK.fill(ci, VKSoft.rr(FRAME, 26.0), Color.WHITE)
		VK.fill(ci, VKSoft.rr(VID, 16.0), DARK2)
		var ic := Rect2(VID.get_center() - Vector2(62.0, 62.0), Vector2(124.0, 124.0))
		VKIcons.draw(ci, str(QD.CARDS[card]["icon"]), ic, Color(1.0, 1.0, 1.0, 0.9), BLUE_L)
	else:
		_ring(ci, FRAME, 26.0, VID, 16.0, Color.WHITE)      # 视频在下面：白框盖住四个方角


func _draw_shadow(ci: Control) -> void:
	VKSoft.shadow(ci, FRAME, 26.0, 0.0, 18.0, Color(0.02, 0.05, 0.16, 0.4), Vector2(0.0, 8.0))


## 圆角外框减圆角洞：两圈点数一样，一段一段拼四边形，一次画完
func _ring(ci: Control, outer: Rect2, ro: float, inner: Rect2, ri: float, col: Color) -> void:
	var a := VKSoft.rr(outer, ro)
	var b := VKSoft.rr(inner, ri)
	if a.size() != b.size():
		return
	var n := a.size()
	var pts := a.duplicate()
	pts.append_array(b)
	var idx := PackedInt32Array()
	for i in n:
		var j := (i + 1) % n
		idx.append_array(PackedInt32Array([i, j, n + j, i, n + j, n + i]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, PackedColorArray([col]))
	VK.outline(ci, a, col, 1.0)


## 页码：当前页一根长蓝杠，别的短灰杠
func _draw_dots(ci: Control) -> void:
	var x := 0.0
	for i in QD.pages(card):
		var w := 40.0 if i == page else 16.0
		VK.fill(ci, VKSoft.rr(Rect2(x, -5.0, w, 10.0), 5.0), VK.BLUE if i == page else Color("c3cbdc"))
		x += w + 10.0
