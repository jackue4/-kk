extends Node2D
## 漫画拟声字（2026-12-09）：用户「蓄力的矛砸下去的时候，我希望有个动漫的 bump 特效，参考图片，尽量一比一还原，我的游戏现在改为了异次元学院战斗风」。
## 照参考图一层层画（从后往前）：黑色墨团炸开 → 橙色网点区 → 橙黄的大弧光（带辉光）→ 黄色放射速度线 → 红色锯齿电纹（空心双线）→ 黄火星 →
##   「BUMP!」：每个字母各歪一点、各大一点小一点，深色立体厚边 + 黑描边 + 暗红内描边 + 上黄下橙渐变填色 + 下半截网点（shaders/comic_sfx.gdshader）。
## 动画：0.06 秒弹到 1.28 倍 → 回落 0.94 → 定住；前 0.22 秒抖；最后 0.22 秒放大一点淡出（缺省共 0.85 秒，走真实时间，顿帧时照样弹出来）。
##   ComicSfx.pop(world_pos, "BUMP!", {"size": 1.0, "life": 0.85, "tilt": -0.12})
## 12-09 第二版（用户：「字体效果太强了，占据了一整个屏幕，做成场景 3D 的字体特效，控制一下大小，注意美观度」）：
##   不再画在屏幕层上。每个字画进一张自己的小离屏画布（SubViewport，桌面 640×400 / 手机 448×280，只活 0.8 秒），
##   再贴成世界里朝镜头的公告板（Sprite3D，宽 WORLD_W × size 米，缺省约 3.4 米）：离得远就小、会被场景挡住、跟着场景走。
##   构图也收了：墨团小一号、弧光细一点、电纹 / 速度线少几道。
## 故意不写 class_name（用 preload 引用）。

const SH := preload("res://shaders/comic_sfx.gdshader")
const PATH := "res://scripts/comic_sfx.gd"
const FONT_FILE := "res://assets/fonts/SmileySans-Oblique.subset.ttf"
const INK := Color(0.055, 0.045, 0.085, 0.94)
const RED := Color(0.9, 0.1, 0.07, 1.0)
const ORANGE := Color(1.0, 0.55, 0.08, 1.0)
const YELLOW := Color(1.0, 0.93, 0.5, 1.0)
const MARK_FILL := Color(1.0, 0.0, 1.0, 1.0)

const VP := Vector2i(640, 400)
const VP_LITE := Vector2i(448, 280)
const WORLD_W := 3.4           # size = 1 时公告板多宽（米）；字本身约占一半
const SCR_MIN := 0.15          # 公告板在屏幕上至少占屏宽多少（远处的落点也看得清）
const SCR_MAX := 0.28          # 最多占多少（近处别糊满屏：用户 12-09「占据了一整个屏幕」）

static var _font: Font = null
static var n_spawned := 0

var _holder: Node3D = null
var _spr: Sprite3D = null
var _px0 := 0.01
var _vw := 640.0
var _wp := Vector3.ZERO
var _text := "BUMP!"
var _k := 1.0
var _life := 0.85
var _tilt := -0.12
var _age := 0.0
var _t_ms := 0
var _mat: ShaderMaterial = null
var _rng := RandomNumberGenerator.new()
var _shake := Vector2.ZERO
var _ink: Array = []       # [中心(U), 半径(U), PackedFloat32Array 各角的半径倍数]
var _zig: Array = []       # [角度, 起点半径, 段长, 振幅, 段数]
var _rays: Array = []      # [角度, 起, 止, 宽]
var _sparks: Array = []    # [方向, 速度, 大小]
var _arcs: Array = []      # [半径, 起角, 张角, 宽]
var _letters: Array = []   # [字, 转角, 缩放, 竖向偏移]
var _fields: Array = []    # [中心(U), 半轴(U)]


static func _get_font() -> Font:
	if _font == null:
		var base: Variant = load(FONT_FILE)
		if base is Font:
			var fv := FontVariation.new()
			fv.base_font = base
			fv.variation_embolden = 1.1
			_font = fv
		else:
			_font = ThemeDB.fallback_font
	return _font


## 在世界点 wp 上弹一个拟声字。opts：size 大小倍数（1 = 宽 WORLD_W 米）· life 秒 · tilt 整串字的斜度（弧度，负 = 右边往上翘）
static func pop(wp: Vector3, text := "BUMP!", opts := {}) -> Node3D:
	if Vfx.mute >= 2 or Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var sz := VP_LITE if Vfx.lite else VP
	var holder := Node3D.new()
	holder.name = "ComicSfx"
	Vfx.root.add_child(holder)
	holder.global_position = wp
	var sv := SubViewport.new()
	sv.size = sz
	sv.transparent_bg = true
	sv.disable_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(sv)
	var n: Node2D = (load(PATH) as GDScript).new()
	n.call("_setup", wp, text, opts)
	n.position = Vector2(sz) * 0.5
	sv.add_child(n)
	var spr := Sprite3D.new()
	spr.texture = sv.get_texture()
	spr.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spr.shaded = false
	spr.double_sided = true
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	spr.render_priority = 20
	spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spr.pixel_size = WORLD_W * clampf(float(opts.get("size", 1.0)), 0.3, 2.5) / float(sz.x)
	n.set("_px0", spr.pixel_size)
	n.set("_vw", float(sz.x))
	holder.add_child(spr)
	n.set("_holder", holder)
	n.set("_spr", spr)
	n_spawned += 1
	return holder


func _setup(wp: Vector3, text: String, opts: Dictionary) -> void:
	_wp = wp
	_text = text
	_k = 1.0      # 大小由公告板的 pixel_size 管，画布里按画布高度排
	_life = maxf(float(opts.get("life", 0.85)), 0.3)
	_tilt = float(opts.get("tilt", -0.12))
	_rng.randomize()
	_mat = ShaderMaterial.new()
	_mat.shader = SH
	material = _mat
	visible = false
	# 墨团：一大两小，尖刺一长一短
	for b in 3:
		var c := [Vector2(-0.25, -0.85), Vector2(1.55, -0.55), Vector2(-1.7, -0.25)][b] as Vector2
		var r := [1.55, 0.85, 0.7][b] as float
		var mul := PackedFloat32Array()
		var n := 22
		for i in n:
			mul.append(_rng.randf_range(0.95, 1.45) if i % 2 == 0 else _rng.randf_range(0.45, 0.68))
		_ink.append([c, r, mul])
	# 网点区：左下、右上、字底下一片
	_fields = [[Vector2(-1.6, 0.5), Vector2(1.5, 0.9)], [Vector2(1.7, -0.5), Vector2(1.3, 0.8)]]
	# 大弧光：左上一道长的、右边一道、右下一小段
	_arcs = [[2.55, PI * 0.98, PI * 0.4, 0.13], [2.7, -PI * 0.32, PI * 0.46, 0.15]]
	# 红色锯齿电纹
	for i in 5:
		var ang := TAU * float(i) / 5.0 + _rng.randf_range(-0.3, 0.3)
		_zig.append([ang, _rng.randf_range(1.55, 1.9), _rng.randf_range(0.26, 0.38), _rng.randf_range(0.12, 0.2), _rng.randi_range(3, 5)])
	# 放射速度线
	for i in 9:
		var ang2 := TAU * float(i) / 9.0 + _rng.randf_range(-0.2, 0.2)
		_rays.append([ang2, _rng.randf_range(1.7, 2.1), _rng.randf_range(2.5, 3.0), _rng.randf_range(0.04, 0.08)])
	# 火星
	for i in 16:
		var ang3 := _rng.randf() * TAU
		_sparks.append([Vector2(cos(ang3), sin(ang3) * 0.8), _rng.randf_range(2.5, 6.0), _rng.randf_range(0.04, 0.1)])
	# 字母：各歪一点、各大一点小一点
	for i in _text.length():
		var sc := _rng.randf_range(0.94, 1.08)
		if i == 0:
			sc = 1.16
		_letters.append([_text.substr(i, 1), _rng.randf_range(-0.09, 0.09), sc, _rng.randf_range(-0.07, 0.07)])


func _process(_dt: float) -> void:
	# 真实时间（顿帧 / 慢动作时照样弹出来）
	var now := Time.get_ticks_msec()
	if _t_ms > 0:
		_age += minf(float(now - _t_ms) * 0.001, 0.05)
	_t_ms = now
	if _age >= _life:
		if _holder != null and is_instance_valid(_holder):
			_holder.queue_free()
		else:
			queue_free()
		return
	visible = true
	if _spr != null and is_instance_valid(_spr):
		_spr.modulate.a = 1.0 - smoothstep(_life - 0.22, _life, _age)
		# 按离镜头远近把世界宽度夹在屏宽 SCR_MIN ~ SCR_MAX 之间（仍是场景里的物体：会被挡、跟着场景走）
		var cam := _spr.get_viewport().get_camera_3d() if _spr.get_viewport() != null else null
		if cam != null:
			var d := maxf(-(cam.global_transform.affine_inverse() * _spr.global_position).z, 0.5)
			var vps := _spr.get_viewport().get_visible_rect().size
			var view_w := 2.0 * d * tan(deg_to_rad(cam.fov) * 0.5) * vps.x / maxf(vps.y, 1.0)
			var want := clampf(_px0 * _vw, view_w * SCR_MIN, view_w * SCR_MAX)
			_spr.pixel_size = want / _vw
	if _age < 0.22:
		var s := 1.0 - _age / 0.22
		_shake = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * 0.08 * s
	else:
		_shake = Vector2.ZERO
	queue_redraw()


func _ease_out(x: float) -> float:
	var u := clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)


## 字的缩放：0.06 秒弹到 1.28 → 0.13 秒落到 0.94 → 0.19 秒回 1；最后 0.22 秒放大到 1.12
func _pop_s() -> float:
	var t := _age
	var s := 1.0
	if t < 0.06:
		s = lerpf(0.35, 1.28, _ease_out(t / 0.06))
	elif t < 0.13:
		s = lerpf(1.28, 0.94, (t - 0.06) / 0.07)
	elif t < 0.19:
		s = lerpf(0.94, 1.0, (t - 0.13) / 0.06)
	var tail := _life - 0.22
	if t > tail:
		s *= 1.0 + 0.12 * (t - tail) / 0.22
	return s


func _draw() -> void:
	var vs := get_viewport_rect().size
	var u := vs.y / 6.2      # 画布里排版单位：整套（弧光 + 辉光）正好装进画布
	var c := _shake * u
	var t := _age
	var fade := 1.0 - smoothstep(_life - 0.22, _life, t)
	_mat.set_shader_parameter("fade", fade)
	_mat.set_shader_parameter("dot_px", maxf(u * 0.085, 4.0))
	var grow := _ease_out(t / 0.1)
	var spin := t * 0.35
	# 1 墨团
	for b: Array in _ink:
		var bc := c + (b[0] as Vector2) * u * (0.85 + 0.15 * grow)
		var br := float(b[1]) * u * (0.25 + 0.75 * grow) * (1.0 + 0.12 * t)
		var mul: PackedFloat32Array = b[2]
		var pts := PackedVector2Array()
		for i in mul.size():
			var a := TAU * float(i) / float(mul.size()) + spin * 0.3
			pts.append(bc + Vector2(cos(a), sin(a) * 0.85) * br * mul[i])
		# 星形对中心是星凸的：按扇形直接画（draw_colored_polygon 要三角化，刚长出来很小时会报 triangulation failed）
		for i in pts.size():
			draw_primitive(PackedVector2Array([bc, pts[i], pts[(i + 1) % pts.size()]]), PackedColorArray([INK, INK, INK]), PackedVector2Array())
	# 2 网点区（记号青 + 顶点 alpha = 网点大小）
	for f: Array in _fields:
		var fc := c + (f[0] as Vector2) * u
		var ax := (f[1] as Vector2) * u * (0.4 + 0.6 * grow)
		var n := 20
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			draw_primitive(PackedVector2Array([fc, fc + Vector2(cos(a0) * ax.x, sin(a0) * ax.y), fc + Vector2(cos(a1) * ax.x, sin(a1) * ax.y)]),
					PackedColorArray([Color(0, 1, 1, 0.95), Color(0, 1, 1, 0.0), Color(0, 1, 1, 0.0)]), PackedVector2Array())
	# 3 大弧光（外辉光 → 橙 → 黄芯），扫出来
	var sweep := _ease_out(t / 0.14)
	for a: Array in _arcs:
		var r := float(a[0]) * u * (0.92 + 0.08 * grow + 0.06 * t)
		var a0 := float(a[1]) + spin
		var span := float(a[2]) * sweep
		var w := float(a[3]) * u
		if span < 0.02:
			continue
		draw_arc(c, r, a0, a0 + span, 40, Color(1.0, 0.5, 0.08, 0.28 * fade), w * 3.2, true)
		draw_arc(c, r, a0, a0 + span, 40, ORANGE, w, true)
		draw_arc(c, r, a0 + span * 0.08, a0 + span * 0.92, 40, YELLOW, w * 0.38, true)
	# 4 放射速度线（细长三角，往外走）
	for ry: Array in _rays:
		var ang := float(ry[0])
		var d := Vector2(cos(ang), sin(ang) * 0.82)
		var pd := Vector2(-d.y, d.x)
		var r0 := (float(ry[1]) + t * 1.6) * u
		var r1 := (float(ry[2]) + t * 2.4) * u * (0.6 + 0.4 * grow)
		var w2 := float(ry[3]) * u
		if r1 > r0 + 2.0:
			var rc := Color(1.0, 0.86, 0.32, 0.9)
			draw_primitive(PackedVector2Array([c + d * r0, c + d * r1 + pd * w2, c + d * r1 - pd * w2]), PackedColorArray([rc, rc, rc]), PackedVector2Array())
	# 5 红色锯齿电纹（空心双线）
	var reach := _ease_out(t / 0.12)
	for z: Array in _zig:
		var ang4 := float(z[0])
		var d4 := Vector2(cos(ang4), sin(ang4) * 0.85)
		var p4 := Vector2(-d4.y, d4.x)
		var segs := int(z[4])
		var shown := maxi(int(ceil(float(segs) * reach)), 1)
		var line := PackedVector2Array()
		var line2 := PackedVector2Array()
		for i in shown + 1:
			var along := (float(z[1]) + float(z[2]) * float(i) + t * 0.6) * u
			var side := float(z[3]) * u * (1.0 if i % 2 == 0 else -1.0)
			line.append(c + d4 * along + p4 * side)
			line2.append(c + d4 * along + p4 * (side + 0.1 * u * (1.0 if i % 2 == 0 else -1.0)) + d4 * 0.06 * u)
		draw_polyline(line, RED, maxf(u * 0.05, 2.0), true)
		draw_polyline(line2, Color(0.55, 0.04, 0.03, 0.9), maxf(u * 0.03, 1.5), true)
	# 6 火星
	for sp: Array in _sparks:
		var sd: Vector2 = sp[0]
		var sp_r := (1.2 + float(sp[1]) * t) * u
		var sz := float(sp[2]) * u * (1.0 - t / _life)
		draw_rect(Rect2(c + sd * sp_r - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), Color(1.0, 0.9, 0.4, 0.95))
	# 7 字
	_draw_word(c, u)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_word(c: Vector2, u: float) -> void:
	var font := _get_font()
	var fs := int(u * 1.95)
	var ps := _pop_s()
	var widths: Array = []
	var total := 0.0
	for l: Array in _letters:
		var w := font.get_string_size(str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * float(l[2])
		widths.append(w)
		total += w * 0.9
	var base_dir := Vector2(cos(_tilt), sin(_tilt))
	var x := -total * 0.5
	var asc := font.get_ascent(fs)
	# 渐变范围（画布坐标）：字顶到字底
	var mid_y := position.y + c.y
	_mat.set_shader_parameter("y0", mid_y - fs * 0.42 * ps)
	_mat.set_shader_parameter("y1", mid_y + fs * 0.34 * ps)
	var o_black := int(maxf(u * 0.3, 6.0))
	var o_red := int(maxf(u * 0.13, 3.0))
	for i in _letters.size():
		var l: Array = _letters[i]
		var w := float(widths[i])
		var lc := c + base_dir * (x + w * 0.45) * ps + Vector2(0.0, float(l[3]) * u)
		x += w * 0.9
		var sc := float(l[2]) * ps
		var rot := _tilt + float(l[1])
		var org := Vector2(-w / float(l[2]) * 0.5, asc * 0.36)
		# 立体厚边：往右下叠几层深色
		for k in 4:
			draw_set_transform(lc + Vector2(float(k + 1) * 0.022 * u, float(k + 1) * 0.032 * u) * ps, rot, Vector2(sc, sc))
			draw_string_outline(font, org, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o_black, Color(0.16, 0.04, 0.02))
		draw_set_transform(lc, rot, Vector2(sc, sc))
		draw_string_outline(font, org, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o_black, Color(0.03, 0.025, 0.04))
		draw_string_outline(font, org, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, o_red, Color(0.72, 0.11, 0.05))
		draw_string(font, org, str(l[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MARK_FILL)
