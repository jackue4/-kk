extends CanvasLayer
## 全屏播报：一条横贯整个屏幕的横幅——大世界里有人结婴成功时通告全场（raid_manager.gd 的 _on_yuanying / net_announce）。
## 2026-12-08 换成「晴空漫画」风格（规范 _tasks/vivid/STYLE.md；原来是宣纸 / 墨玉卷轴 + 朱印 + 行楷）：
##   · 一条横贯全屏的斜切皇家蓝色带（墨色硬投影、上缘粉 / 下缘黄绿、斜纹、右边网点），从一条线往上下弹开
##   · 左边一枚粉色斜切大印（「贺」）从大砸下来；标题得意黑大字逐个砸进来带黄绿描边残影；下面一枚墨色斜签写那一行说明，从左边滑进来
##   · 左上角英文小字「WORLD // ANNOUNCE」；放完色带收回成一条线（不做半透明淡出）
## 用法不变：var b = Broadcast.make(host, "结婴功成", "某某 于木兰草原凝结元婴 · 天地同贺", "贺", 0.7)，到点了调 b.play()。
##   · make 之后节点就在场景里了，只是全透明（先画一遍）：大号字形趁这时候先光栅化，真正亮出来的那一帧不卡
##   · y_frac 是色带中线在屏幕高度的几成处
##   · 一个节点画全部，按真实时间走；只有亮着的那几秒每帧重画
## 故意不写 class_name：用 preload 引用。

const Sfx := preload("res://scripts/sfx.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const OKit := preload("res://scripts/vivid/overlay_kit.gd")
const HOLD := 3.6          # 亮着多久
const IDLE_FREE := 40.0    # 建好之后一直没人调 play（过场被跳过 / 出了岔子）：这么久后自己清掉
const T_OPEN := 0.34
const T_CLOSE := 0.3

var title := ""
var line := ""
var seal_text := "贺"
var y_frac := 0.2

var _root: Control
var _played := false
var _t := -1.0
var _last_us := 0
var _slams := 0
var _tf: Font
var _bf: Font
var _fx: OKit.Confetti


static func make(host: Node, title_text: String, line_text: String, seal := "贺", y := 0.2) -> CanvasLayer:
	var b: CanvasLayer = (load("res://scripts/realm_broadcast.gd") as GDScript).new()
	b.title = title_text
	b.line = line_text
	b.seal_text = seal
	b.y_frac = y
	host.add_child(b)
	return b


func _ready() -> void:
	layer = 37                  # 压在过场的黑边（36）上面
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tf = VK.title()
	_bf = VK.body()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0      # 先全透明画一遍：字形先光栅化
	_root.draw.connect(_draw)
	add_child(_root)
	_fx = OKit.Confetti.new()
	add_child(_fx)
	set_process(false)
	get_tree().create_timer(IDLE_FREE, true, false, true).timeout.connect(func() -> void:
		if not _played and is_inside_tree():
			queue_free())


## 亮出来：色带从一条线弹开，停一会儿，收回成一条线，自己清掉
func play() -> void:
	if _played:
		return
	_played = true
	_t = 0.0
	_slams = 0
	_last_us = Time.get_ticks_usec()
	_root.modulate.a = 1.0
	Sfx.play("thud", -8.0, 1.25)
	set_process(true)


func _k() -> float:
	return clampf(_root.size.y / 900.0, 0.6, 2.4)


func _process(_dt: float) -> void:
	if _t < 0.0:
		return
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.1)
	_last_us = us
	_t += dt
	var n := title.length()
	while _slams < n and _t >= 0.2 + 0.08 * float(_slams) + 0.08:
		_slams += 1
		Sfx.play("thud", -12.0, 1.15 + 0.06 * float(_slams))
		if _slams == 1:
			var k := _k()
			_fx.chips(Vector2(_root.size.x * 0.5 - _content_w() * 0.5 + 46.0 * k, _root.size.y * y_frac), 12, 1.0 * k, [VK.PINK, VK.LIME, VK.YELLOW, VK.WHITE])
	_fx.step(dt)
	_root.queue_redraw()
	if _t >= T_OPEN + HOLD + T_CLOSE:
		set_process(false)
		queue_free()


func _content_w() -> float:
	var k := _k()
	var tw := VK.text_w(_tf, title, int(72.0 * k))
	var lw := VK.text_w(_bf, line, int(24.0 * k)) + 60.0 * k
	return 92.0 * k + 34.0 * k + maxf(tw, lw)


func _draw() -> void:
	var vs := _root.size
	if vs.y < 8.0:
		return
	var k := _k()
	if not _played:
		# 还没亮：整层是透明的，把要用的字号都画一遍，字形先进缓存
		VK.text(_root, _tf, title, 0.0, vs.y * 0.5, int(72.0 * k), VK.WHITE, 0, int(10.0 * k), VK.INK)
		VK.text(_root, _tf, seal_text + "WORLD // ANNOUNCE", 0.0, vs.y * 0.5, int(54.0 * k), VK.WHITE)
		VK.text(_root, _bf, line, 0.0, vs.y * 0.5, int(24.0 * k), VK.WHITE)
		return
	var t := maxf(_t, 0.0)
	var cy := vs.y * y_frac
	var h := 176.0 * k
	# 弹开 / 收回：高度从一条线到满（带回弹），收的时候反过来
	var e := OKit.out_back(clampf(t / T_OPEN, 0.0, 1.0), 1.6)
	var close := clampf((t - T_OPEN - HOLD) / T_CLOSE, 0.0, 1.0)
	e *= 1.0 - OKit.out_cubic(close)
	var hh := maxf(h * e, 3.0 * k)
	var r := Rect2(Vector2(-60.0, cy - hh * 0.5), Vector2(vs.x + 120.0, hh))
	var pts := VK.para(r)
	VK.fill(_root, VK.shift(pts, Vector2(0.0, 10.0) * k), Color(VK.INK, 0.6))
	VK.fill(_root, pts, VK.BLUE)
	if hh > 20.0 * k:
		OKit.stripes(_root, pts, r, 32.0 * k, t * 40.0 * k, Color(1, 1, 1, 0.07), 2.0 * k)
		VK.halftone(_root, Rect2(Vector2(vs.x * 0.68, r.position.y), Vector2(vs.x * 0.34, hh)), 16.0 * k, Color(1, 1, 1, 0.12))
	var ew := minf(7.0 * k, hh * 0.25)
	VK.fill(_root, VK.para(Rect2(r.position, Vector2(r.size.x, ew)), 0.0), VK.PINK)
	VK.fill(_root, VK.para(Rect2(Vector2(r.position.x, r.end.y - ew), Vector2(r.size.x, ew)), 0.0), VK.LIME)
	if e < 0.4:
		return
	var sy := clampf((e - 0.4) / 0.6, 0.0, 1.0)
	# 内容整体按色带高度压扁（收回时跟着收）
	var cx := vs.x * 0.5
	var xf := Transform2D(0.0, Vector2(1.0, sy), 0.0, Vector2(0.0, cy)) * Transform2D(0.0, Vector2(0.0, -cy))
	_root.draw_set_transform_matrix(xf)
	VK.text(_root, _tf, "WORLD // ANNOUNCE", 70.0 * k, cy - h * 0.5 + 24.0 * k, int(15.0 * k), Color(1, 1, 1, 0.7))
	VK.slashes(_root, Vector2(vs.x - 150.0 * k, cy + h * 0.5 - 40.0 * k), 22.0 * k, 3, [VK.WHITE, VK.WHITE, VK.WHITE])
	var cw := _content_w()
	var x0 := cx - cw * 0.5
	# 粉色大印
	var st := t - 0.18
	if st > 0.0:
		var sc := lerpf(2.0, 1.0, OKit.out_back(clampf(st / 0.24, 0.0, 1.0), 2.4))
		var sp := Vector2(x0 + 46.0 * k, cy)
		_root.draw_set_transform_matrix(xf * Transform2D(-0.08, Vector2(sc, sc), 0.0, sp))
		var sr := Rect2(Vector2(-46.0 * k, -46.0 * k), Vector2(92.0 * k, 92.0 * k))
		OKit.plate(_root, sr, VK.PINK, VK.INK, Vector2(5.0, 6.0) * k)
		VK.outline(_root, VK.para(sr.grow(-7.0 * k)), Color(1, 1, 1, 0.75), 2.0 * k)
		VK.text(_root, _tf, seal_text, 0.0, 0.0, int(54.0 * k), VK.WHITE, 1)
		_root.draw_set_transform_matrix(xf)
	# 标题逐字砸进来
	var tx := x0 + 126.0 * k
	var tw := VK.text_w(_tf, title, int(72.0 * k))
	OKit.kinetic_draw(_root, _tf, title, Vector2(tx + tw * 0.5, cy - 26.0 * k), int(72.0 * k), VK.WHITE, VK.INK, int(10.0 * k), t - 0.2, 0.08,
			VK.LIME, 2.2, xf)
	# 下面一枚墨签写说明，从左边滑进来
	var la := clampf((t - 0.45) / 0.25, 0.0, 1.0)
	if la > 0.0 and line != "":
		var fs := int(24.0 * k)
		var lw := VK.text_w(_bf, line, fs) + 48.0 * k
		var lr := Rect2(Vector2(tx - 6.0 * k - 30.0 * k * (1.0 - OKit.out_cubic(la)), cy + 26.0 * k), Vector2(lw, 42.0 * k))
		OKit.plate(_root, lr, Color(VK.INK, la), Color(VK.BLUE_D, la), Vector2(4.0, 5.0) * k)
		VK.text(_root, _bf, line, lr.position.x + 22.0 * k, lr.get_center().y, fs, Color(VK.WHITE, la))
	_root.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
