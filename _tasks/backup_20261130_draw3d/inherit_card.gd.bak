extends Control
## 上古传承的一张卡（2026-11-26）：小丑牌（Balatro）式——跟指针倾斜的伪 3D、待机轻摆轻浮、按下压扁、弹一下、翻面、品阶辉光。
## 卡面全在 shaders/inherit_card.gdshader 里画（一个材质、一个画布项）：这里只负责把三样东西按约定的 UV 范围画进来
##   影子（UV 4..5）→ 卡（UV 2..3，一张细分网格，倾斜时透视不折）→ 卡面上的字（UV 0..1：名字 / 品阶章 / 问号 / 新 / 装 / 份数角标 ×N）
## 再每帧把倾斜、时间、抬起这些喂给着色器。没有子节点、不建视口，同屏十几张手机上也扛得住。
##
## 尺寸：Control 的 size 就是卡（300 × 450 为准，别的尺寸按宽等比缩，字和线都跟着缩）；四周 MARGIN × 宽 那一圈画辉光 / 火焰 / 浮出的灵丹，
## 点击只认卡本身。外面要缩放就改 scale（pivot 在卡心）。
## 用法：
##   var c := Card.new(); c.size = Vector2(300, 450); parent.add_child(c); c.set_card("hualong")   # 自动按存档读拥有 / 觉醒 / 新 / 装配
##   c.set_back(true) / c.flip_to("hualong") / c.flip_to_back() / c.spin() / c.pop() / c.kick_glow()
##   c.ext_tilt = Vector2(yaw, pitch)（轮播的「两侧朝中间」、卷轴的运动倾斜）；c.dim / c.glow / c.sheen / c.lift 直接设
## 故意不写 class_name：用 preload 引用。

signal tapped                 # 在卡上按下又松开、没怎么挪（拖拽的父节点照样收到事件：这里不吃事件）
signal flip_mid               # 翻面翻到一半（换面那一刻）
signal flip_done

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const SHADER_PATH := "res://shaders/inherit_card.gdshader"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const BACK_PATH := "res://assets/inherit/card_back.png"
const BACK_MONO_PATH := "res://assets/inherit/card_back_mono.png"
const W0 := 300.0
const H0 := 450.0
const MARGIN := 0.25          # 网格比卡四周多画出去多少（卡宽的比例）
const GX := 6                 # 网格细分（倾斜时每个小三角各自仿射，近似透视）
const GY := 9
const MAX_TILT := Vector2(0.34, 0.26)    # 指针跟随最多倾斜多少（弧度）
const TAP_PX := 14.0

## 触屏（inherit_ui 开页时按壳的 touch 设）：倾斜只在手指按着时跟手，松开就回正（触屏模拟的鼠标不发 mouse_exited，悬停会一直挂着）
static var touch_mode := false
static var _shader: Shader
static var _noise: Texture2D
static var _back: Texture2D
static var _back_mono: Texture2D
static var _idx_grid := PackedInt32Array()
static var _idx_quad := PackedInt32Array([0, 1, 2, 0, 2, 3])

var id := ""
var tier := 0
var locked := false           # 未得：墨影剪影 + 问号
var aw := 0                   # 已觉醒几个技能（卡底亮几颗珠）
var is_new := false
var equipped := false
var perfect := false
var show_name := true
var show_pips := true
var show_badges := true       # 新 / 装 两枚小角标
var hover_tilt := true        # 指针跟随倾斜（触屏上按住时跟手指）
var idle := true              # 待机轻摆 + 轻浮
var dim := 0.0
var glow := 0.0
var sheen := 0.0
var lift := 0.0               # 外部再抬多少（本地像素，往上为负）
var ext_tilt := Vector2.ZERO  # 外部给的倾斜（弧度）
var fx := 1.0
var shadow := 1.0             # 影子浓淡（0 = 连影子那块四边形都不画：十连小卡、手机档省填充）
var margin := MARGIN          # 四周多画出去多少（卡宽的比例）；小卡 / 手机档可以调小省填充（辉光 / 卡缘火焰跟着收）
var back_tint := Color(0, 0, 0, 0):   # 启灵：卡背按品阶染色（a = 染多少；0 = 原来的靛蓝卡背）
	set(v):
		back_tint = v
		if _mat != null:
			_mat.set_shader_parameter("back_tint", v)
var boosted := false:              # 启灵：天灵加持（古魂）的那一抽：右上角紫火章 + 卡角紫光（正反两面）
	set(v):
		boosted = v
		if _mat != null:
			_mat.set_shader_parameter("boost", 1.0 if v else 0.0)
var back_icon := false:            # 启灵单抽的天 / 神：卡背正中印这枚灵丹（和卷轴上那格一样；要先 set_card(id)）
	set(v):
		back_icon = v
		if _mat != null:
			_mat.set_shader_parameter("back_icon", 1.0 if v else 0.0)
var hd := false                    # 大卡（图鉴正中 / 养成 / 单抽结果 / 炼化揭晓）：天 / 神阶用 384² 的图标（Defs.tex_hd），小格子照旧 192
var sealed := false                # 启灵结果：这枚传承还没开放 → 画窗右下角一把淡淡的小锁（代替以前的「未启」印章）
## 2026-11-27 消耗品（DESIGN §十三）：画窗右下角「×N」份数角标。sync_store 从存档读；set_card(id, false) / 启灵结果那种不按存档的卡 = -1（不画）。
## 0 份（非永久）：数字发灰、整张卡略压暗（EMPTY_DIM），熟练 / 觉醒照常显示；份数变了角标跳一下（同一枚）
var show_cnt := true
var cnt := -1
var perm_cnt := false              # 永久传承（吃了不扣份）：角标写「永」
const EMPTY_DIM := 0.42             # 2026-11-27 复核：0.3 几乎看不出来（×0 和 ×3 一个样）；压暗本身带去色
const EMPTY_FX := 0.4               # 0 份：品阶火焰 / 灵光压到这么多（神阶的火别照旧烧得旺）

var _cnt_id := ""
var _cnt_kick := 0.0
var _mat: ShaderMaterial
var _t := 0.0
var _ph := 0.0
var _tilt := Vector2.ZERO
var _tv := Vector2.ZERO
var _zoom := Vector2.ONE
var _zv := Vector2.ZERO
var _hover := false
var _down := false
var _press_at := Vector2.ZERO
var _moved := 0.0
var _back_on := false
var _flip := 0.0
var _flip_tw: Tween
var _glow_kick := 0.0
var _lift_kick := 0.0
var _name := ""
var _soul := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_NONE
	size = Vector2(W0, H0)
	_ph = randf() * TAU
	_t = randf() * 20.0
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
		_noise = load(NOISE_PATH) as Texture2D
		_back = load(BACK_PATH) as Texture2D if ResourceLoader.exists(BACK_PATH) else null
		_back_mono = load(BACK_MONO_PATH) as Texture2D if ResourceLoader.exists(BACK_MONO_PATH) else null
		_idx_grid = PackedInt32Array()
		for j in GY:
			for i in GX:
				var a := j * (GX + 1) + i
				_idx_grid.append_array([a, a + 1, a + GX + 2, a, a + GX + 2, a + GX + 1])
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("noise_tex", _noise)
	_mat.set_shader_parameter("back_tex", _back)
	_mat.set_shader_parameter("back_mono_tex", _back_mono)
	material = _mat


## 关掉传承页时调（inherit_ui._exit_tree）：静态拿着的卡背 / 噪声 / 着色器放掉（网页上内存只涨不缩），下次建卡再读
static func release_statics() -> void:
	_shader = null
	_noise = null
	_back = null
	_back_mono = null


func _ready() -> void:
	resized.connect(_on_resized)
	mouse_entered.connect(func() -> void: _hover = true)
	mouse_exited.connect(func() -> void: _hover = false)
	_on_resized()
	_push_static()


func _on_resized() -> void:
	pivot_offset = size * 0.5
	if _mat != null:
		_mat.set_shader_parameter("card_px", size)
		_mat.set_shader_parameter("margin_px", margin * size.x)
	queue_redraw()


## 换外圈多画多少（十连小卡 / 手机档调小）
func set_margin(m: float) -> void:
	margin = clampf(m, 0.04, MARGIN)
	_on_resized()


# ====================================================================
# 设置
# ====================================================================

## 换成某一枚（id = "" 只画卡背 / 空）。sync = 按存档读 拥有 / 觉醒 / 新 / 装配 / 圆满
func set_card(nid: String, sync := true) -> void:
	id = nid
	var e := Defs.entry(nid)
	tier = int(e.get("tier", 0))
	_name = str(e.get("name", ""))
	if sync:
		sync_store()
	else:
		cnt = -1          # 不按存档的卡（启灵结果 / 融合槽）不画份数角标
		perm_cnt = false
		_cnt_id = nid
	_push_static()
	queue_redraw()


## 照存档刷新 拥有 / 觉醒 / 新 / 装配 / 圆满 / 份数（养成、装配、合成之后调）
func sync_store() -> void:
	if id == "":
		return
	locked = not Store.is_owned(id)
	aw = Store.aw(id)
	is_new = Store.is_new(id)
	equipped = Store.is_bound(id)      # §十四：本命（存档 bound；名字沿用「装配」那版）
	perfect = Store.perfect(id)
	var oc := cnt
	cnt = Store.cnt(id) if not locked else -1
	perm_cnt = Store.perm(id)
	if _cnt_id == id and oc >= 0 and cnt >= 0 and cnt != oc:
		_cnt_kick = 1.0          # 同一枚份数变了（合成 +1 / 分解 −1）：角标跳一下
	_cnt_id = id
	_push_static()
	queue_redraw()


## 手里没有灵丹（拥有、非永久、0 份）、又不是本命：整张卡略压暗（吃不了）。§十四：本命那枚能力已绑定，0 份也不压暗
func is_empty() -> bool:
	return cnt == 0 and not perm_cnt and not locked and not equipped


## 不按存档、直接指定（启灵结果 / 自检）
func set_state(p_locked: bool, p_aw := 0, p_new := false, p_equipped := false, p_perfect := false) -> void:
	locked = p_locked
	aw = p_aw
	is_new = p_new
	equipped = p_equipped
	perfect = p_perfect
	_push_static()
	queue_redraw()


func _push_static() -> void:
	if _mat == null:
		return
	var tt: Dictionary = Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]
	_mat.set_shader_parameter("icon_tex", (Defs.tex_hd(id) if hd else Defs.tex(id)) if id != "" else null)
	_mat.set_shader_parameter("col_a", tt["col"])
	_mat.set_shader_parameter("col_b", tt["col2"])
	_mat.set_shader_parameter("tier", float(tier))
	_mat.set_shader_parameter("locked", 1.0 if locked else 0.0)
	_mat.set_shader_parameter("aw", float(aw))
	_mat.set_shader_parameter("pips", 1.0 if show_pips else 0.0)
	_mat.set_shader_parameter("perfect", 1.0 if perfect else 0.0)
	_soul = tier >= 4
	_mat.set_shader_parameter("soul", 1.0 if _soul else 0.0)
	_mat.set_shader_parameter("show_back", 1.0 if _back_on else 0.0)
	_mat.set_shader_parameter("show_plate", 1.0 if show_name else 0.0)
	_mat.set_shader_parameter("boost", 1.0 if boosted else 0.0)
	_mat.set_shader_parameter("back_icon", 1.0 if back_icon else 0.0)


## 卡背朝人（启灵卷轴）
func set_back(b: bool) -> void:
	_back_on = b
	_flip = 0.0
	_push_static()
	queue_redraw()


func is_back() -> bool:
	return _back_on


## 翻面：现在是卡背 → 翻成 nid（不给 = 当前这枚）的正面；现在是正面 → 翻成 nid 的正面（换卡）。dur = 整个翻面用多久
func flip_to(nid := "", dur := 0.42, sync := true) -> void:
	if nid != "" and nid != id:
		if _back_on:
			set_card(nid, sync)
		else:
			# 正面换正面：翻到一半再换
			_flip_anim(dur, func() -> void: set_card(nid, sync), false)
			return
	if not _back_on:
		# 已经是正面的同一张（炼化页点品阶片 / 点格子时台上已换好）：原地翻一圈、停在正面——以前会翻到卡背停住（11-27 部署探针发现）
		_flip_anim(dur, Callable(), false)
		return
	_flip_anim(dur, Callable(), true)


## 原地翻一下、翻到一半按存档刷新（碎片合成到手 / 觉醒之后：剪影翻成真身）
func reveal(dur := 0.5) -> void:
	_flip_anim(dur, func() -> void: sync_store(), false)


## 正面 → 卡背
func flip_to_back(dur := 0.36) -> void:
	if _back_on:
		return
	_flip_anim(dur, Callable(), true)


## 展示转一圈（点正中那张时）
func spin(dur := 0.8) -> void:
	if _flip_tw != null and _flip_tw.is_valid():
		return
	_flip_tw = _tween()
	_flip_tw.tween_method(func(v: float) -> void: _flip = v, 0.0, 2.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_flip_tw.tween_callback(func() -> void:
		_flip = 0.0
		flip_done.emit())
	_lift_kick = -26.0
	pop(1.08)


## swap_side = 翻过去以后另一面朝人（卡背 ↔ 正面）；mid = 翻到一半时调。
## 正面换正面（swap_side = false）：翻过 90° 那一刻把 show_back 也反过来，转到 180° 时朝人的仍是正面（换好的那枚），收尾再反回来
func _flip_anim(dur: float, mid: Callable, swap_side: bool) -> void:
	if _flip_tw != null and _flip_tw.is_valid():
		_flip_tw.kill()
	_flip = 0.0
	var fired := [false]
	_flip_tw = _tween()
	_flip_tw.tween_method(func(v: float) -> void:
		_flip = v
		_mat.set_shader_parameter("flip", v)
		if not fired[0] and v >= 0.5:
			fired[0] = true
			if mid.is_valid():
				mid.call()
			if not swap_side:
				_back_on = not _back_on
				_push_static()
			flip_mid.emit(), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_flip_tw.tween_callback(func() -> void:
		_flip = 0.0
		_mat.set_shader_parameter("flip", 0.0)
		_back_on = not _back_on
		_push_static()
		flip_done.emit())
	_lift_kick = -34.0
	_zv += Vector2(1.4, 1.4)


## 弹一下（选中 / 到手）
func pop(k := 1.14) -> void:
	_zoom = Vector2(k, k)
	_zv = Vector2.ZERO


## 辉光猛地亮一下再退
func kick_glow(v := 1.2) -> void:
	_glow_kick = maxf(_glow_kick, v)


func _tween() -> Tween:
	return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	if not visible:
		return          # 轮播池里收着的卡
	dt = minf(dt, 0.05)
	_t += dt
	var k := size.x / W0
	# 指针跟随：桌面悬停 / 触屏按住时，按下去的那边往里压
	var target := Vector2.ZERO
	if hover_tilt and (_down or (_hover and not touch_mode)) and is_visible_in_tree():
		var rel := (get_local_mouse_position() - size * 0.5) / (size * 0.5)
		rel = rel.clamp(Vector2(-1.2, -1.2), Vector2(1.2, 1.2))
		target = Vector2(rel.x * MAX_TILT.x, rel.y * MAX_TILT.y)
	if idle:
		target += Vector2(sin(_t * 0.73 + _ph) * 0.07, cos(_t * 0.91 + _ph * 1.3) * 0.05)
	var acc := (target - _tilt) * 170.0 - _tv * 15.0
	_tv += acc * dt
	_tilt += _tv * dt
	# 压扁 / 弹回（弹簧，会过冲一点）
	var zt := Vector2(1.0, 1.0)
	if _down:
		zt = Vector2(0.95, 0.93)
	elif _hover and hover_tilt and not touch_mode:
		zt = Vector2(1.035, 1.035)
	var za := (zt - _zoom) * 260.0 - _zv * 16.0
	_zv += za * dt
	_zoom += _zv * dt
	_glow_kick = maxf(_glow_kick - dt * 2.2, 0.0)
	_lift_kick = lerpf(_lift_kick, 0.0, 1.0 - exp(-7.0 * dt))
	if _cnt_kick > 0.0:
		_cnt_kick = maxf(_cnt_kick - dt * 2.0, 0.0)
		queue_redraw()
	var fl := 0.0
	if idle:
		fl = (sin(_t * 1.45 + _ph) * 4.5 - 2.0) * k
	if _hover and hover_tilt and not touch_mode:
		fl -= 8.0 * k
	if _mat != null:
		_mat.set_shader_parameter("t", _t)
		_mat.set_shader_parameter("tilt", _tilt + ext_tilt)
		_mat.set_shader_parameter("flip", _flip)
		_mat.set_shader_parameter("lift", fl + lift + _lift_kick * k)
		_mat.set_shader_parameter("zoom", _zoom)
		# 0 份：在外面给的压暗（轮播两侧）上再略压一层
		_mat.set_shader_parameter("dim", (1.0 - (1.0 - dim) * (1.0 - EMPTY_DIM)) if is_empty() else dim)
		_mat.set_shader_parameter("glow", glow + _glow_kick)
		_mat.set_shader_parameter("sheen", sheen)
		_mat.set_shader_parameter("fx", fx * (EMPTY_FX if is_empty() else 1.0))
		_mat.set_shader_parameter("shadow_a", shadow)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		if mb.pressed:
			_down = true
			_press_at = mb.position
			_moved = 0.0
		elif _down:
			_down = false
			_zv += Vector2(2.6, 2.6)       # 松手弹一下
			if touch_mode or mb.device == InputEvent.DEVICE_ID_EMULATION:
				_hover = false             # 触屏：手指抬起来就不算悬停了（不然卡一直歪着、抬着）
			if _moved < TAP_PX:
				tapped.emit()
	elif e is InputEventMouseMotion and _down:
		_moved = maxf(_moved, (e as InputEventMouseMotion).position.distance_to(_press_at))


# ====================================================================
# 画：影子 → 卡（细分网格）→ 字
# ====================================================================

func _draw() -> void:
	var ci := get_canvas_item()
	var s := size
	if s.x < 4.0 or s.y < 4.0:
		return
	var m := margin * s.x
	var r0 := -Vector2(m, m)
	var r1 := s + Vector2(m, m)
	# 影子：一张四边形，UV 4..5（shadow = 0 时不画：省一整块填充）
	if shadow > 0.01:
		var sp := PackedVector2Array([r0, Vector2(r1.x, r0.y), r1, Vector2(r0.x, r1.y)])
		var su := PackedVector2Array([Vector2(4, 4), Vector2(5, 4), Vector2(5, 5), Vector2(4, 5)])
		var wc := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
		RenderingServer.canvas_item_add_triangle_array(ci, _idx_quad, sp, wc, su)
	# 卡：(GX+1) × (GY+1) 个点，UV 2..3
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for j in GY + 1:
		for i in GX + 1:
			var u := Vector2(float(i) / GX, float(j) / GY)
			pts.append(r0 + (r1 - r0) * u)
			uvs.append(u + Vector2(2.0, 2.0))
			cols.append(Color.WHITE)
	RenderingServer.canvas_item_add_triangle_array(ci, _idx_grid, pts, cols, uvs)
	_draw_text()


## 卡面上的字（照参考尺寸 300 × 450 摆，按宽等比缩）
func _draw_text() -> void:
	if id == "":
		return
	var s := size
	var k := s.x / W0
	var c := s * 0.5
	var bf := UiStyle.brush()
	var tt: Dictionary = Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]
	var tc: Color = tt["col"]
	var ink := Color(0.02, 0.02, 0.03, 0.92)
	# 名牌：名字（太长就缩字号）
	if show_name and _name != "":
		var fs := int(roundf(34.0 * k))
		var maxw := 226.0 * k
		var tw := bf.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > maxw:
			# 太长就缩一档（只用 34 / 30 / 26 / 22 这几档：每种字号都要另开一页字库贴图）
			var want := float(fs) * maxw / tw
			fs = 22
			for cand: int in [30, 26]:
				if float(cand) <= want:
					fs = cand
					break
			tw = bf.get_string_size(_name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var py := c.y + 159.0 * k
		var bp := Vector2(c.x - tw * 0.5, py + bf.get_ascent(fs) - bf.get_height(fs) * 0.5)
		var ncol := Color(0.97, 0.95, 0.9) if not locked else Color(0.66, 0.66, 0.7)
		draw_string_outline(bf, bp, _name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(int(6.0 * k), 2), ink)
		draw_string(bf, bp, _name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ncol)
	# 品阶章里一个字
	var seal_c := c + Vector2(-150.0 + 37.0, -225.0 + 37.0) * k
	var sfs := int(roundf(30.0 * k))
	var sh := str(tt["short"])
	var ss := bf.get_string_size(sh, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs)
	var sbp := Vector2(seal_c.x - ss.x * 0.5, seal_c.y + bf.get_ascent(sfs) - bf.get_height(sfs) * 0.5)
	draw_string_outline(bf, sbp, sh, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, maxi(int(5.0 * k), 2), ink)
	draw_string(bf, sbp, sh, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, tc.lightened(0.35) if not locked else Color(0.7, 0.7, 0.74))
	# 未得：剪影正中一个淡淡的问号（线条画的：120 像素的字形一枚就要开一整页 1024² 的字库贴图）
	if locked:
		_draw_qmark(c + Vector2(0.0, -40.0 * k), k, Color(tc.lightened(0.35), 0.6))
	elif sealed:
		_draw_lock(c + Vector2(104.0, 84.0) * k, k)
	if not show_badges or locked:
		return
	if show_cnt and cnt >= 0:
		_cnt_badge(c, k)
	# 右上角：新（朱砂签）/ 命（§十四 本命传承：金赤圆章；原来是「装」青玉章）
	var bx := c.x + 150.0 * k - 30.0 * k
	if is_new:
		_badge(Vector2(bx, c.y - 225.0 * k + 24.0 * k), "新", Color(0.86, 0.22, 0.16), k)
		bx -= 54.0 * k
	if equipped:
		_badge(Vector2(bx, c.y - 225.0 * k + 24.0 * k), "命", Color(0.82, 0.5, 0.12), k)


## 问号：一道弯 + 一截竖 + 一个点（先一层深色描边再一层亮的）。都是本地坐标里的线（别用 draw_set_transform，原因见 _badge）
func _draw_qmark(qc: Vector2, k: float, col: Color) -> void:
	var r := 27.0 * k
	var hc := qc + Vector2(0.0, -24.0 * k)
	var stem0 := hc + Vector2(0.0, r)
	var stem1 := stem0 + Vector2(0.0, 20.0 * k)
	var dot := stem1 + Vector2(0.0, 26.0 * k)
	for pass_i in 2:
		var w := (17.0 if pass_i == 0 else 11.0) * k
		var cc := Color(0, 0, 0, 0.35) if pass_i == 0 else col
		draw_arc(hc, r, PI * 1.08, PI * 2.42, 24, cc, w, true)
		draw_line(stem0 + Vector2(0.0, -3.0 * k), stem1, cc, w, true)
		draw_circle(stem1, w * 0.5, cc, true, -1.0, true)
		draw_circle(dot, (9.0 if pass_i == 0 else 6.5) * k, cc, true, -1.0, true)


## 未开放的传承（启灵结果）：画窗右下角一把淡淡的小锁（暗底圆片 + 锁身 + 锁梁），别抢灵丹的戏
func _draw_lock(p: Vector2, k: float) -> void:
	var r := 21.0 * k
	draw_circle(p + Vector2(0, 2.0 * k), r + 1.5 * k, Color(0, 0, 0, 0.4), true, -1.0, true)
	draw_circle(p, r, Color(0.08, 0.075, 0.1, 0.82), true, -1.0, true)
	draw_arc(p, r - 2.0 * k, 0.0, TAU, 32, Color(0.75, 0.73, 0.8, 0.45), maxf(1.5 * k, 1.0), true)
	var lc := Color(0.82, 0.8, 0.86, 0.85)
	var body := Rect2(p + Vector2(-8.5, -1.5) * k, Vector2(17.0, 12.5) * k)
	draw_arc(p + Vector2(0, -2.5) * k, 5.5 * k, PI, TAU, 16, lc, maxf(2.6 * k, 1.5), true)
	draw_rect(body, lc, true)
	draw_circle(p + Vector2(0, 4.0) * k, 1.8 * k, Color(0.08, 0.075, 0.1), true, -1.0, true)


## 份数角标（2026-11-27 消耗品）：画窗右下角一颗墨色圆角小牌「×N」（金字、品阶色描边；0 份灰字灰边；永久写「永」）。
## 份数变了（_cnt_kick）：往上跳一下 + 背后一圈金光扩开。都是本地坐标里的几何（不用 draw_set_transform，原因见 _badge）
func _cnt_badge(c: Vector2, k: float) -> void:
	var bf := UiStyle.brush()
	var fs := 28 if k >= 0.85 else (22 if k >= 0.68 else 18)      # 只用这几档字号（每种字号另开一页字库贴图；大卡都是 300 宽、靠 scale 缩放）
	var txt := "永" if perm_cnt else str(cnt)
	var empty := is_empty()
	# 2026-11-27 复核：「×」用正文楷体画（毛笔字库里没有这个字，退回的字体里像个拉丁「X」），数字照旧毛笔
	var xf := UiStyle.kai()
	var xs := 0 if perm_cnt else (22 if fs >= 28 else 18)      # 字号也只用那几档（网页上正文 / 题字是同一款随包字体，别多开字库页）
	var xw := 0.0 if perm_cnt else xf.get_string_size("×", HORIZONTAL_ALIGNMENT_LEFT, -1, xs).x + 1.0 * k
	var ts := bf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs) + Vector2(xw, 0.0)
	var h := 38.0 * k
	var w := maxf(ts.x + 26.0 * k, h + 6.0 * k)
	var kk := clampf(_cnt_kick, 0.0, 1.0)
	var jump := sin(kk * PI) * 18.0 * k
	var br := Vector2(c.x + 120.0 * k, c.y + 100.0 * k - jump)
	var r := Rect2(br - Vector2(w, h), Vector2(w, h))
	var tc: Color = Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]["col"]
	var gold := Color(1.0, 0.86, 0.5)
	if kk > 0.0:
		draw_circle(r.get_center(), h * 0.55 + 34.0 * k * (1.0 - kk), Color(gold, 0.42 * kk), true, -1.0, true)
	_pill(Rect2(r.position + Vector2(0, 3.0 * k), r.size), Color(0, 0, 0, 0.45))
	_pill(r.grow(2.0 * k), Color(1, 1, 1, 0.22) if empty else Color(tc.lerp(gold, 0.55), 0.95))
	_pill(r, Color(0.13, 0.125, 0.15, 0.94) if empty else Color(0.05, 0.04, 0.06, 0.93))
	var col := Color(0.6, 0.58, 0.62) if empty else gold.lerp(Color.WHITE, 0.25 + 0.5 * kk)
	var p := Vector2(r.get_center().x - ts.x * 0.5, r.get_center().y + bf.get_ascent(fs) - bf.get_height(fs) * 0.5)
	if xs > 0:
		draw_string(xf, Vector2(p.x, r.get_center().y + xf.get_ascent(xs) - xf.get_height(xs) * 0.5), "×", HORIZONTAL_ALIGNMENT_LEFT, -1, xs, col)
		p.x += xw
	draw_string(bf, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 一条两头圆的牌子（一整块多边形：半透明的也不会在接缝处叠深）+ 一圈抗锯齿的边
func _pill(r: Rect2, col: Color) -> void:
	var rad := r.size.y * 0.5
	var pts := PackedVector2Array()
	var c0 := r.position + Vector2(rad, rad)
	var c1 := r.position + Vector2(r.size.x - rad, rad)
	for i in 11:
		pts.append(c1 + Vector2.from_angle(-PI * 0.5 + PI * float(i) / 10.0) * rad)
	for i in 11:
		pts.append(c0 + Vector2.from_angle(PI * 0.5 + PI * float(i) / 10.0) * rad)
	draw_colored_polygon(pts, col)
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, col, 1.2, true)


## 一枚小圆章。别用 draw_set_transform：着色器的顶点倾斜按「卡的本地坐标」算，套了变换的那几笔会转歪（翻面时飞出去）
func _badge(p: Vector2, txt: String, col: Color, k: float) -> void:
	var r := 23.0 * k
	draw_circle(p + Vector2(0, 2.5 * k), r + 1.5 * k, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(p, r, col, true, -1.0, true)
	draw_arc(p, r - 3.0 * k, 0.0, TAU, 32, Color(1, 0.95, 0.85, 0.75), maxf(1.5 * k, 1.0), true)
	var bf := UiStyle.brush()
	var fs := int(roundf(28.0 * k))
	var ts := bf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_string(bf, p + Vector2(-ts.x * 0.5, bf.get_ascent(fs) - bf.get_height(fs) * 0.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.97, 0.9))
