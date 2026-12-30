extends Control
## Boss 登场题名（2026-12-17 负责人给的参考图：「改成图一这样的……简约美观，字体能不能做成 3D 的形式，有种视差的感觉」）：
## 屏幕正中一行白色粗黑体大字 + 一行小字，没有色带、印签、英文。
##   · 立体：字真有厚度（字形挤出来的网格），侧面是压暗的 Boss 本色；真透视，着色器里算（shaders/boss_title.gdshader）；
##   · 视差：整块自己慢慢转过一个角度，再跟着游戏镜头的转动滞后一点（像半挂在场景里）；小字放得比大字深，走得慢；
##   · 入场：字从中间往两边一个个翻过来、由近到远落定，一道亮光扫过；小字从一条线下面升上来；出场：横着切成几条收掉。
## 用法：BossTitle.new() 挂到全屏 CanvasLayer 下；prepare(名字) 先把网格和着色器备好（可选，Boss 出来时调，免得起字那一帧卡）；show_realm(名字, 本色, 小字)。
## 便宜：大字一张网格一次绘制，不开 SubViewport；动的时候只改着色器参数，不重画；放完关 _process。
## 按真实时间走。新 Boss 的名字要补字：_tasks/vivid/font_boss_title.py --write，再 --import（没补也能显示，细一点）。
## 故意不写 class_name：const BossTitle := preload("res://scripts/vivid/boss_title.gd")

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const SHADER := preload("res://shaders/boss_title.gdshader")
const FONT_FILE := "res://assets/fonts/NotoSansSC-Black.boss.ttf"

const FS := 196.0             # 大字字号（900 高的界面单位）
const FS_SUB := 30.0
const MAX_W := 0.7            # 最宽占屏幕几成，放不下整块缩
const TRACK := 0.035          # 字距（字号的几成）
const TRACK_SUB := 0.22
const Y_FRAC := 0.44          # 大字中线在屏幕多高
const TOUCH_K := 0.86
const MAX_CH := 12            # 和着色器里的一致
const CAM := 4.2
const DEPTH := 0.24
const INK := Color(0.05, 0.05, 0.13)

const IN_CH := 0.62           # 一个字翻过来多久
const IN_GAP := 0.06
const SUB_AT := 0.42
const SUB_T := 0.45
const OUT_CH := 0.3
const OUT_GAP := 0.03

var hold := 1.9               # 字到齐以后停多久
var size_k := 1.0             # 整块再放大 / 缩小（触屏 TOUCH_K：右边别碰到技能键）

var _text := ""
var _sub := ""
var _col := Color.WHITE
var _t := -1.0
var _last := 0
var _warm := 0                # 预热还剩几帧（画着但全透明）
var _prep := ""               # 正在分帧备着的名字
var _after: Array = []        # 备完要起的那条 [名字, 本色, 小字]
var _mesh: ArrayMesh = null
var _mesh_of := ""
var _mat: ShaderMaterial = null
var _big: Control = null
var _small: Control = null
var _dim: TextureRect = null
var _xs := PackedFloat32Array()      # 每个字的中线（字号为 1）
var _em_w := 1.0
var _oy := 0.0                # 整行字形的竖直中心
var _fs := FS
var _k := 1.0
var _pos := PackedVector4Array()
var _rot := PackedVector4Array()
var _cam_b := Basis.IDENTITY
var _cam_ok := false
var _lag := Vector2.ZERO      # 镜头转动攒下的角度（会自己消掉）
var _sway := Vector2.ZERO     # 滤过的，真正用的

static var _font: Font
static var _sub_font: Font    # 得有人拿着：画完就没人引用的话字体被放掉，字库贴图跟着没了，字会变成方块
static var _glyphs := {}      # 字 → {tri, e0, e1, n, adv, lo, hi}
static var _blocks := {}      # 字 + 第几个 → [侧面 [顶点, UV, 色], 正面 [顶点, UV, 色]]（第几个写在 UV 里，所以分开存）


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pos.resize(MAX_CH)
	_rot.resize(MAX_CH)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("cam", CAM)
	_mat.set_shader_parameter("depth", DEPTH)
	# 底下一团很淡的墨：亮天上白字也读得出来
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(INK, 0.5), Color(INK, 0.26), Color(INK, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	_dim = TextureRect.new()
	_dim.texture = gt
	_dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_big = Control.new()
	_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big.material = _mat
	_big.draw.connect(func() -> void:
		if _mesh != null:
			_big.draw_mesh(_mesh, null))
	add_child(_big)
	# 顶点是着色器里摆的，引擎按原始坐标算的包围盒对不上：给一个盖满屏幕的
	RenderingServer.canvas_item_set_custom_rect(_big.get_canvas_item(), true, Rect2(-4000, -4000, 12000, 12000))
	_small = Control.new()
	_small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_small.clip_contents = true
	_small.draw.connect(_draw_sub)
	add_child(_small)
	resized.connect(_layout)


func _ready() -> void:
	set_process(_t >= 0.0 or _warm > 0 or _prep != "")      # 只能写在这里：_init 里关掉的，进树时引擎见有 _process 又会打开


# ---------------------------------------------------------------- 接口

## 先备好：一帧拆一个字的轮廓，拆完拼成网格，再画两帧全透明的让着色器编好
func prepare(text: String) -> void:
	if _t >= 0.0 or text == "" or _mesh_of == text.substr(0, MAX_CH):
		return
	_prep = text.substr(0, MAX_CH)
	set_process(true)


## 电脑端进图黑幕里调（pc_keep.gd）：names 是这张图上首领的名字，sub 是小字里会出现的字。一次做一点，做完返回 false。
## 拆一个字的轮廓要五六毫秒，还得等渲染线程把顶点交回来；留到首领现身再做，那半秒就是一串卡顿（PF-185）
var _stock := ""              # 正在往字库里印的小字

func stock(names: Array[String], sub: String) -> bool:
	if _t >= 0.0 or _prep != "" or _warm > 0:
		return true
	for nm: String in names:
		for i in mini(nm.length(), MAX_CH):
			if not _blocks.has(nm[i] + str(i)):
				_block(nm[i], i)
				return true
	if _stock == sub:
		visible = false
		_big.visible = true
		return false
	# 真画一遍，字号和描边粗细才对得上。透明的，也在黑幕底下
	_stock = sub
	_layout()
	visible = true
	_big.visible = false
	_dim.visible = false
	_small.visible = true
	_small.modulate.a = 0.0
	_small.queue_redraw()
	return true


func _prep_step() -> void:
	if _font == null:
		title_font()      # 读字体单独占一帧
		return
	for i in _prep.length():
		if not _blocks.has(_prep[i] + str(i)):
			_block(_prep[i], i)
			return
	_build(_prep)
	_prep = ""
	if not _after.is_empty():      # show_realm 等着呢：直接起
		var a := _after
		_after = []
		show_realm(a[0], a[1], a[2])
		return
	_layout()
	_warm = 2
	_pose(0.0)
	_big.visible = true
	_small.visible = false
	_dim.visible = false
	visible = true


## text 名字、col 本色（染侧面）、sub 小字。最后一个参数是老接口的印签字，不用了
func show_realm(text: String, col: Color, sub := "", _seal := "") -> void:
	if text == "":
		return
	var s := text.substr(0, MAX_CH)
	for i in s.length():
		if not _blocks.has(s[i] + str(i)):      # 没备过：分几帧备完再起（晚不到 0.1 秒），不卡一下
			_prep = s
			_after = [text, col, sub]
			set_process(true)
			return
	_sub = sub
	_col = col
	_prep = ""
	_after = []
	_build(text)
	var tint := Color.from_hsv(col.h, minf(col.s, 0.72), 1.0)
	_mat.set_shader_parameter("face_lo", Color.WHITE.lerp(tint, 0.13))
	_mat.set_shader_parameter("side_hi", tint.lerp(INK, 0.3))
	_mat.set_shader_parameter("side_lo", tint.lerp(INK, 0.84))
	_t = 0.0
	_last = 0
	_warm = 0
	_cam_ok = false
	_lag = Vector2.ZERO
	_sway = Vector2.ZERO
	_big.visible = true
	_small.visible = sub != ""
	_dim.visible = true
	_layout()
	_pose(0.0)
	_small.queue_redraw()
	visible = true
	set_process(true)


func busy() -> bool:
	return _t >= 0.0 or not _after.is_empty()


## 马上收（走出场动画）
func dismiss() -> void:
	if _t >= 0.0:
		_t = maxf(_t, _in_len() + hold)


# ---------------------------------------------------------------- 字形 → 网格

static func title_font() -> Font:
	if _font == null:
		var f: Font = load(FONT_FILE) as Font if ResourceLoader.exists(FONT_FILE) else null
		if f != null and f.fallbacks.is_empty():
			var chain: Array[Font] = [VK.body()]
			f.fallbacks = chain
		_font = f if f != null else VK.body()
	return _font


## 一个字的正面三角形和轮廓边（字号为 1）。TextMesh 帮忙拆轮廓：正反面三角形交替、每条边四个点（背 0 背 1 正 0 正 1）
static func _glyph(ch: String) -> Dictionary:
	if _glyphs.has(ch):
		return _glyphs[ch]
	var d := _trace(title_font(), ch)
	if (d["tri"] as PackedVector2Array).is_empty() and ch.strip_edges() != "":
		d = _trace(VK.body(), ch)      # 粗黑体里少数字形自己和自己相交（N 6 9 & 逗号），拆不开：换正文字体的
	_glyphs[ch] = d
	return d


static func _trace(f: Font, ch: String) -> Dictionary:
	var tri := PackedVector2Array()
	var e0 := PackedVector2Array()
	var e1 := PackedVector2Array()
	var nn := PackedVector2Array()
	var lo := INF
	var hi := -INF
	if ch.strip_edges() != "":
		var m := TextMesh.new()
		m.font = f
		m.font_size = 64
		m.pixel_size = 1.0 / 64.0
		m.curve_step = 2.0
		m.depth = 0.2
		m.text = ch
		if m.get_surface_count() > 0:
			var a := m.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var i := 0
			while i < v.size():
				if absf(n[i].z) < 0.5:
					if i + 3 < v.size():
						e0.append(Vector2(v[i].x, v[i].y))
						e1.append(Vector2(v[i + 1].x, v[i + 1].y))
						nn.append(Vector2(n[i].x, n[i].y).normalized())
					i += 4
					continue
				if n[i].z > 0.5:
					tri.append(Vector2(v[i].x, v[i].y))
					lo = minf(lo, v[i].y)
					hi = maxf(hi, v[i].y)
				i += 1
	return {"tri": tri, "e0": e0, "e1": e1, "n": nn, "lo": lo, "hi": hi,
		"adv": f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x / 64.0}


## 一个字的两段网格：侧面（连背面那圈羽化边）/ 正面（连一圈羽化边）
static func _block(ch: String, i: int) -> Array:
	var key := ch + str(i)
	if _blocks.has(key):
		return _blocks[key]
	var g := _glyph(ch)
	var e0: PackedVector2Array = g["e0"]
	var e1: PackedVector2Array = g["e1"]
	var nn: PackedVector2Array = g["n"]
	var tri: PackedVector2Array = g["tri"]
	var id := float(i)
	var n := e0.size()
	var sv := PackedVector2Array()
	var su := PackedVector2Array()
	var sc := PackedColorArray()
	sv.resize(n * 12)
	su.resize(n * 12)
	sc.resize(n * 12)
	var fv := PackedVector2Array()
	var fu := PackedVector2Array()
	var fc := PackedColorArray()
	fv.resize(n * 6)
	fu.resize(n * 6)
	fc.resize(n * 6)
	for j in n:
		var a := e0[j]
		var b := e1[j]
		var cs := Color(nn[j].x * 0.5 + 0.5, nn[j].y * 0.5 + 0.5, 0.0, 0.0)
		_quad(sv, su, sc, j * 12, a, b, Vector2(0.0, id), Vector2(1.0, id), cs, cs)
		_quad(sv, su, sc, j * 12 + 6, a, b, Vector2(1.0, id), Vector2(1.0, id), cs, Color(cs, 1.0))
		cs.b = 1.0
		_quad(fv, fu, fc, j * 6, a, b, Vector2(0.0, id), Vector2(0.0, id), cs, Color(cs, 1.0))
	fv.append_array(tri)
	var u := PackedVector2Array()
	u.resize(tri.size())
	u.fill(Vector2(0.0, id))
	fu.append_array(u)
	var c := PackedColorArray()
	c.resize(tri.size())
	c.fill(Color(0.5, 0.5, 1.0, 0.0))
	fc.append_array(c)
	var out := [[sv, su, sc], [fv, fu, fc]]
	_blocks[key] = out
	return out


## 轮廓上一条边拉出的四边形：近的一边用 u0 / c0，远的一边用 u1 / c1
static func _quad(vs: PackedVector2Array, uv: PackedVector2Array, cs: PackedColorArray, k: int, a: Vector2, b: Vector2, u0: Vector2, u1: Vector2, c0: Color, c1: Color) -> void:
	vs[k] = a
	vs[k + 1] = b
	vs[k + 2] = a
	vs[k + 3] = b
	vs[k + 4] = b
	vs[k + 5] = a
	uv[k] = u0
	uv[k + 1] = u0
	uv[k + 2] = u1
	uv[k + 3] = u0
	uv[k + 4] = u1
	uv[k + 5] = u1
	cs[k] = c0
	cs[k + 1] = c0
	cs[k + 2] = c1
	cs[k + 3] = c0
	cs[k + 4] = c1
	cs[k + 5] = c1


func _build(text: String) -> void:
	_text = text.substr(0, MAX_CH)
	if _mesh_of == _text and _mesh != null:
		return
	_mesh_of = _text
	_xs.clear()
	var x := 0.0
	var lo := INF
	var hi := -INF
	var vs := PackedVector2Array()
	var uv := PackedVector2Array()
	var cs := PackedColorArray()
	for i in _text.length():
		var g := _glyph(_text[i])
		var adv := float(g["adv"])
		_xs.append(x + adv * 0.5)
		x += adv + TRACK
		lo = minf(lo, float(g["lo"]))
		hi = maxf(hi, float(g["hi"]))
	_em_w = maxf(x - TRACK, 0.1)
	for i in _xs.size():
		_xs[i] -= _em_w * 0.5
	_oy = (lo + hi) * 0.5 if hi > lo else 0.0
	# 画布没有深度：先全部侧面，再全部正面
	for part in 2:
		for i in _text.length():
			var b: Array = _block(_text[i], i)[part]
			vs.append_array(b[0] as PackedVector2Array)
			uv.append_array(b[1] as PackedVector2Array)
			cs.append_array(b[2] as PackedColorArray)
	_mesh = ArrayMesh.new()
	if vs.size() >= 3:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = vs
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = cs
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_big.queue_redraw()


# ---------------------------------------------------------------- 排版 / 动

func _layout() -> void:
	if size.y <= 0.0:
		return
	_k = clampf(size.y / 900.0, 0.5, 1.6)
	_fs = minf(FS * _k, size.x * MAX_W / _em_w) * size_k
	var st := get_viewport_transform().get_scale().y if is_inside_tree() else 1.0
	_mat.set_shader_parameter("px", _fs)
	_mat.set_shader_parameter("aa", 1.0 / maxf(st, 0.1))
	var w := maxf(_fs * _em_w * 1.7, 620.0 * _k)
	_dim.size = Vector2(w, _fs * 3.0)
	_dim.position = Vector2((size.x - w) * 0.5, size.y * Y_FRAC - _fs * 1.35)
	_small.size = Vector2(size.x, FS_SUB * _k * 1.7)
	_small.pivot_offset = _small.size * 0.5
	_small.queue_redraw()


func _reach() -> float:
	return float(_xs.size() - 1) * 0.5


func _in_len() -> float:
	return maxf(_reach() * IN_GAP + IN_CH, SUB_AT + SUB_T if _sub != "" else 0.0)


func _process(_dt: float) -> void:
	if _prep != "":
		_prep_step()
		return
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			visible = false
			set_process(false)
		return
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
	_last = us
	_t += dt
	if _t >= _in_len() + hold + _reach() * OUT_GAP + OUT_CH:
		_t = -1.0
		visible = false
		set_process(false)
		return
	_follow(dt)
	_pose(_t)


## 游戏镜头转了多少 → 字往反方向让一点、再慢慢回正。镜头硬切（一帧转太多）不算
func _follow(dt: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c == null:
		_cam_ok = false
		return
	var b := c.global_basis.orthonormalized()
	if _cam_ok:
		var f := b.inverse() * -_cam_b.z      # 上一帧的正前方，在现在的镜头里看偏到哪
		var d := Vector2(f.x, f.y)
		if d.length() < 0.25:
			_lag = (_lag + d * 1.5).limit_length(0.42)
	_cam_b = b
	_cam_ok = true
	_lag *= exp(-2.4 * dt)
	_sway = _sway.lerp(_lag, 1.0 - exp(-9.0 * dt))      # 滤掉震屏的抖


func _pose(t: float) -> void:
	var t_out := t - _in_len() - hold
	var mid := _reach()
	for i in _xs.size():
		var d := absf(float(i) - mid)
		var side := signf(float(i) - mid)
		var u := clampf((t - d * IN_GAP) / IN_CH, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 4.0)
		var show := clampf(u / 0.4, 0.0, 1.0)
		var q := clampf((t_out - d * OUT_GAP) / OUT_CH, 0.0, 1.0)
		if _warm > 0:
			show = 0.0
		_pos[i] = Vector4(_xs[i] * (1.0 + 0.22 * (1.0 - e)), -_oy, 1.3 * (1.0 - e) - 0.5 * q * q, show * (1.0 - q))
		_rot[i] = Vector4((side if side != 0.0 else 1.0) * -1.15 * (1.0 - e), -0.35 * (1.0 - e), 1.0, 0.0)
	# 整块：转过一个角度，越走越慢但一直不停；慢慢往前推
	var s := 1.0 - exp(-1.1 * t)
	var tilt := Vector2(lerpf(-0.34, 0.1, s) + _sway.x * 0.8, lerpf(0.2, 0.06, s) - _sway.y * 0.8)
	var sh := Vector3(_sway.x * 0.7, _sway.y * 0.7, 0.05 * t)
	_mat.set_shader_parameter("g_pos", _pos)
	_mat.set_shader_parameter("g_rot", _rot)
	_mat.set_shader_parameter("tilt", tilt)
	_mat.set_shader_parameter("shift", sh)
	_mat.set_shader_parameter("center", Vector2(size.x * 0.5, size.y * Y_FRAC))
	_mat.set_shader_parameter("sheen", lerpf(-_em_w * 0.5 - 1.0, _em_w * 0.5 + 1.0, clampf((t - 0.5) / 0.9, 0.0, 1.0)))
	var gone := clampf(t_out / (OUT_CH + mid * OUT_GAP), 0.0, 1.0)
	_dim.modulate.a = clampf(t / 0.35, 0.0, 1.0) * (1.0 - gone)
	if _sub != "":
		# 小字挂在大字下面、比大字深：同一个转动下走得不一样多
		var p := Vector3(0.0, -0.9, -0.75)
		p = Vector3(sin(tilt.x) * p.z, p.y * cos(tilt.y) - p.z * sin(tilt.y), p.z * cos(tilt.x)) + sh * 0.6
		var w := CAM / (CAM - p.z)
		var c := Vector2(size.x * 0.5 + p.x * w * _fs, size.y * Y_FRAC - p.y * w * _fs)
		_small.position = c - _small.size * 0.5
		_small.modulate.a = (1.0 - gone)
		if t < SUB_AT + SUB_T + 0.12:
			_small.queue_redraw()


## 小字：从框的下沿升上来（框会裁），字距从宽收到正常
func _draw_sub() -> void:
	var text := _sub
	var e := HK.out_cubic(clampf((_t - SUB_AT) / SUB_T, 0.0, 1.0))
	if _t < 0.0:
		text = _stock
		e = 1.0
	if e <= 0.0 or text == "":
		return
	if _sub_font == null:
		_sub_font = UiStyle.bundled(UiStyle.BODY_FILE)
		if _sub_font == null:
			_sub_font = VK.body()
	var f := _sub_font
	var fs := int(FS_SUB * _k)
	var sp := float(fs) * TRACK_SUB * (1.0 + 0.8 * (1.0 - e))
	var tw := -sp
	for ch in text:
		tw += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp
	var y := _small.size.y * 0.5 + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5 + _small.size.y * (1.0 - e)
	for l: Array in [[12, 0.1], [7, 0.22], [2, 1.0], [0, 1.0]]:
		var ow := roundi(float(l[0]) * _k)
		var c := Color(INK, float(l[1])) if float(l[1]) < 1.0 else Color.WHITE
		var x := (_small.size.x - tw) * 0.5
		for ch in text:
			if ow > 0:
				_small.draw_char_outline(f, Vector2(x, y), ch, fs, ow, c)
			else:
				_small.draw_char(f, Vector2(x, y), ch, fs, c)
			x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sp
