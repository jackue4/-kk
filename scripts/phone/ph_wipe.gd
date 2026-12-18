extends CanvasLayer
## PH-01 手机系统 · 转场（参考视频里点「车库」那一段）。画面全在 shaders/phone/ph_wipe.gdshader，这里只排时间轴、画中间那枚字标。
## intro（进车库，约 1.6 秒）：
##   0.00 淡白光楔从右往左扫 → 0.06 深橄榄盖布带着两道黑带、两根白线跟上，0.40 盖满（on_covered：这时候在黑幕后面建车库）
##   0.40~0.78 金色虚线环浮出，两根白线从斜转平、往中间收成一条横带（带里天际线剪影）→ 0.72 字标带着黄色错位闪进来、0.9 定成白字
##   车库建好（is_ready）且过了 1.05 秒 → 横带 / 字标收掉、圆孔从中间张开（孔沿白环）露出车库 → on_done
## swipe（回世界，约 0.85 秒）：前半段和 intro 一样盖满（on_covered：关车库、放车），停 0.08 秒，尾沿接着往左扫走。
## 不暂停时也走（PROCESS_MODE_ALWAYS）。故意不写 class_name。

const S := preload("res://scripts/phone/ph_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const SH := preload("res://shaders/phone/ph_wipe.gdshader")
const Sfx := preload("res://scripts/sfx.gd")

const S_END := -2.6            # 盖布前沿扫到这里 = 盖满（屏幕最左下角 s 约 -1.4，黑带还拖在后面 0.45）

var mode := "intro"
var on_covered := Callable()
var is_ready := Callable()
var on_done := Callable()
var title := "座驾"
var sub := "GARAGE"
var _rect: ColorRect
var _txt: Control
var _mat: ShaderMaterial
var _t := 0.0
var _cov_done := false
var _iris_t := -1.0
var _tail_t := -1.0
var _logo := 0.0
var _logo_glitch := 0.0
var _logo_out := 0.0
var _hold := 0.0
var _ready_ok := false


func _ready() -> void:
	layer = 64
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP      # 转场中别点穿
	_mat = ShaderMaterial.new()
	_mat.shader = SH
	_rect.material = _mat
	add_child(_rect)
	_txt = Control.new()
	_txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_txt.draw.connect(_draw_logo)
	add_child(_txt)
	_apply(0.0)
	Sfx.play("ui_page_open", -6.0, 0.85)


func _process(dt: float) -> void:
	_t += minf(dt, 1.0 / 15.0)      # 卡了一帧也别跳过一整段
	_apply(dt)


func _apply(_dt: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var asp := vs.x / maxf(vs.y, 1.0)
	_mat.set_shader_parameter("asp", asp)
	var t := _t
	# 光楔 + 盖布前沿（两种模式一样）
	var lf := lerpf(1.9, S_END - 0.6, S.io(S.seg(t, 0.0, 0.34)))
	var fr := lerpf(2.1, S_END, _sweep(S.seg(t, 0.06, 0.34)))
	_mat.set_shader_parameter("lightf", lf)
	_mat.set_shader_parameter("front", fr)
	_mat.set_shader_parameter("bands", 1.0)
	if not _cov_done and t >= 0.4:
		_cov_done = true
		if on_covered.is_valid():
			on_covered.call()
	if mode == "swipe":
		if _cov_done and _tail_t < 0.0:
			_hold += _dt
			if _hold >= 0.08:
				_tail_t = 0.0
		if _tail_t >= 0.0:
			_tail_t += minf(_dt, 1.0 / 15.0)
			_mat.set_shader_parameter("tail", lerpf(2.4, S_END - 0.2, _sweep(S.seg(_tail_t, 0.0, 0.36))))
			if _tail_t >= 0.4:
				_finish()
		return
	# ---- intro：环、两根白线、横带、字标 ----
	var rk := S.out_cubic(S.seg(t, 0.36, 0.4))
	var k := S.io(S.seg(t, 0.40, 0.4))
	var out := 0.0
	# 盖满以后每帧问一次（车库在这时候一帧建一样），建好了且过了 1.05 秒才开孔
	if _cov_done and not _ready_ok:
		_ready_ok = not is_ready.is_valid() or bool(is_ready.call())
	if _iris_t < 0.0 and t >= 1.05 and _ready_ok:
		_iris_t = 0.0
		Sfx.play("ui_equip", -8.0, 1.2)
	if _iris_t >= 0.0:
		_iris_t += minf(_dt, 1.0 / 15.0)
		out = S.seg(_iris_t, 0.0, 0.14)
	_mat.set_shader_parameter("rings", rk * (1.0 - out))
	_mat.set_shader_parameter("ring_t", t)
	_mat.set_shader_parameter("st_ang", lerpf(0.896, 0.0, k))
	_mat.set_shader_parameter("st_off", lerpf(0.34, 0.052, k) * (1.0 - 0.6 * out))
	_mat.set_shader_parameter("st_a", S.seg(t, 0.3, 0.1) * (1.0 - out))
	_mat.set_shader_parameter("band_a", S.seg(t, 0.64, 0.14) * (1.0 - out))
	_logo = S.seg(t, 0.72, 0.06)
	_logo_glitch = 1.0 - S.seg(t, 0.78, 0.14)
	_logo_out = out
	if _iris_t >= 0.0:
		var ik := S.seg(_iris_t, 0.08, 0.52)
		var diag := sqrt(asp * asp + 1.0) * 0.5
		_mat.set_shader_parameter("iris", lerpf(0.04, diag + 0.1, 1.0 - pow(1.0 - ik, 2.4)))
		if _iris_t >= 0.62:
			_finish()
	_txt.queue_redraw()


## 扫的节奏：起步快、中间匀、收尾稍缓
static func _sweep(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 1.7)


func _finish() -> void:
	set_process(false)
	if on_done.is_valid():
		on_done.call()
	queue_free()


func _draw_logo() -> void:
	if _logo <= 0.0 or _logo_out >= 1.0:
		return
	var ci := _txt
	var vs := ci.size
	var c := vs * 0.5
	var u := vs.y / 900.0
	var a := _logo * (1.0 - _logo_out)
	var sc := 1.0 + 0.18 * _logo_out
	ci.draw_set_transform(c, 0.0, Vector2(sc, sc))
	var fs := int(78.0 * u)
	var g := _logo_glitch
	# 黄色错位（刚闪进来那 0.15 秒左右抖）
	if g > 0.0:
		var j := sin(_t * 90.0) * 10.0 * u * g
		VK.text(ci, VK.title(), title, j + 6.0 * u, -4.0 * u, fs, Color(1.0, 0.78, 0.18, 0.85 * g * a), 1)
		VK.text(ci, VK.title(), title, -j - 4.0 * u, 3.0 * u, fs, Color(0.3, 0.75, 1.0, 0.5 * g * a), 1)
	var col := Color(1.0, 0.86, 0.3).lerp(Color.WHITE, 1.0 - g)
	var tw := VK.text(ci, VK.title(), title, 0.0, -2.0 * u, fs, Color(col, a), 1)
	# 两边的小方块
	for sd: float in [-1.0, 1.0]:
		for i in 3:
			var x := sd * (tw * 0.5 + 34.0 * u + float(i) * 13.0 * u)
			S.fill(ci, Rect2(Vector2(x - 4.0 * u, -4.0 * u), Vector2(8.0 * u, 8.0 * u)), 1.0, Color(1.0, 0.8, 0.3, 0.9 * a))
	VK.text(ci, VK.title(), _spaced(sub), 0.0, 76.0 * u, int(18.0 * u), Color(1, 1, 1, 0.55 * a), 1)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _spaced(s: String) -> String:
	var o := ""
	for i in s.length():
		o += s[i] + (" " if i < s.length() - 1 else "")
	return o
