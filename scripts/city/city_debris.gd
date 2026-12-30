extends Node3D
## 涩谷关卡的碎块 + 扬尘。
## 碎块：一张 MultiMesh（固定池子，满了顶掉最早的），自己算抛物线 + 旋转，落地问城市的 floor_at（错帧问），弹一下、滑停；
##   12-09 晚用户：「场景中破碎的方块，1 秒后消失，节省内存开销，不要存留」→ 每块从崩出来算只活 LIFE 秒，最后 FADE 秒缩没。
##   玻璃碎片是薄片、反光（INSTANCE_CUSTOM.x = 1）。
## 扬尘：一张 MultiMesh 公告板（CPU 算：越长越大、慢慢升、减速、淡掉），满了顶掉最老的。
## 故意不写 class_name：用 preload 引用。

## PF-52c（PD-02，2026-12-10 用户同意）：碎块池收到规范口径 240 / 手机 96（规范 §2.7，原来 1600 / 420）。
## 超额策略：环形槽照旧顶掉最老的一块（O(1)，不扫池、不报错）；另外
##   · 一炸最多发半池（桌面 120 / 手机 48，原来 170 / 60），连着几炸时前一炸的碎块不会被同一帧全部顶光；
##   · 一帧里发出的碎块累计到一整池就不再生成（再发也只会在同一帧里互相顶掉，白算一遍抛物线和朝向）。
## 碎块只是表现（不进碰撞、不改楼体状态），各档拆楼几何不变（PF-51 的 R-35）。--pf52c-baseline 回到旧口径对照。
# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const CAP := 240
const CAP_LITE := 96
const CAP_OLD := 1600
const CAP_LITE_OLD := 420
const GRAV := 24.0
const LIFE := 1.0
const FADE := 0.3
const DUST_CAP := 900
const Cel := preload("res://scripts/city/city_cel.gd")
const Quality := preload("res://scripts/quality.gd")
## PF-92 debris（用户 2026-12-10 确认的手机档观感项，PC 档不变）：碎块池 96 → 48、扬尘池 260 → 130，
## 离镜头 PF92_FAR_M 以外不出碎块和扬尘。--pf92-baseline / --pf92-baseline-debris 关掉。
## 2026-12-12 删老体素破坏：楼的碎块 / 扬尘走 DK（dk_debris.gd）；这里只剩街景（广告牌 / 灯杆 / 树 / 车，city_props.on_blast）的碎块和预热样本。
const PF92_CAP := 48
const PF92_DUST_CAP := 130
const PF92_FAR_M := 150.0
var pf92_on := false
var pf92_culled := 0                # 读数：因离镜头太远没出的碎块 / 尘
var _cam_ok := false
var _cam_local := Vector3.ZERO
var _cam_at := -1                   # 镜头位置是第几帧取的。没东西可出的帧不取

var world: Node3D
var mobile := false
var live := 0
var spawned := 0
## PF-52c 读数（探针用）：活跃峰值、因「一帧满一池」没生成的块数、被环形槽顶掉的还活着的块数
var live_peak := 0
var skipped := 0
var evicted := 0
var _old_caps := false
var _frame_spawned := 0

var _mmi: MultiMeshInstance3D
var _mm: MultiMesh
var _cap := CAP
var _st := PackedByteArray()      # 0 空 1 飞 2 停
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _w := PackedVector3Array()
var _sz := PackedVector3Array()
var _q: Array[Basis] = []
var _t := PackedFloat32Array()      # 还剩几秒
var _fy := PackedFloat32Array()
var _next := 0
var _frame := 0
# 模拟继续按环形槽覆盖最老碎块，绘制时独立压实，避免过期空槽仍占用 GPU 实例。
var _draw_source := PackedInt32Array()
var _piece_color := PackedColorArray()
var _piece_custom := PackedColorArray()
var _piece_dirty := PackedByteArray()
var _full_draw := false
var _dust: MultiMeshInstance3D
var _dmm: MultiMesh
var _dcap := DUST_CAP
var _dp := PackedVector3Array()
var _dv := PackedVector3Array()
var _ds := PackedFloat32Array()     # 初始大小
var _da := PackedFloat32Array()     # 年龄
var _dl := PackedFloat32Array()     # 寿命（0 = 空）
var _dc := PackedColorArray()
var _dnext := 0
var dust_live := 0
var _span := 0              # 从 _next 往回数多少格以内可能有活的
var _dspan := 0
var _rng := RandomNumberGenerator.new()

const DEBRIS_SHADER := """
shader_type spatial;
// 12-09 晚起两段式三渲二光照（scripts/city/city_cel.gd 的说明）；玻璃碎片画成浅蓝 + 一点自亮（不靠引擎反射）
#include "res://shaders/cel/cel_light.gdshaderinc"
varying flat vec4 v_c;
void vertex() { v_c = INSTANCE_CUSTOM; }
void fragment() {
	float glass = v_c.x;
	vec3 c = mix(COLOR.rgb, vec3(0.70, 0.84, 0.97), glass * 0.75);
	ALBEDO = pow(c, vec3(2.2));
	METALLIC = 0.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = pow(COLOR.rgb, vec3(2.2)) * v_c.y * 3.0 + vec3(0.45, 0.66, 0.92) * glass * 0.22;
}
"""

const DUST_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
uniform sampler2D puff : source_color, filter_linear;
varying vec4 v_col;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, length(MODEL_MATRIX[2].xyz), 0), vec4(0, 0, 0, 1));
	v_col = COLOR;
}
void fragment() {
	vec4 t = texture(puff, UV);
	// 底下暗、上面亮一点（像被太阳照着的尘团）
	vec3 c = v_col.rgb * mix(0.78, 1.08, 1.0 - UV.y);
	ALBEDO = pow(c, vec3(2.2));
	ALPHA = t.r * v_col.a;
}
"""


func _ready() -> void:
	_rng.randomize()
	var args := OS.get_cmdline_user_args()
	# 总开关与单项对照需共用PF-52c 的取值。
	_old_caps = PerfFlags.baseline("PF-52c", args)
	pf92_on = mobile and not Quality.debris_source_baseline
	# 旧卡对照仍按建场平台取值；预设只影响纯表现池，不能改城市的 mobile。
	var use_quality: bool = not _old_caps and not Quality.debris_source_baseline
	var visual_mobile: bool = bool(Quality.value("mobile", mobile)) if use_quality else mobile
	if use_quality:
		pf92_on = bool(Quality.value("debris_lite", pf92_on))
	if _old_caps:
		_cap = CAP_LITE_OLD if mobile else CAP_OLD
	else:
		_cap = CAP_LITE if visual_mobile else CAP
	if pf92_on:
		_cap = mini(_cap, PF92_CAP)
	# 总开关与单项对照需共用PF-52a 的取值。
	_full_draw = PerfFlags.baseline("PF-52a", args) or args.has("--pf52a-no-debris")
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_mm.mesh = bm
	_mm.instance_count = _cap
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	# 短命碎块仍保留受光，省去整池实例额外写入日光阴影图的开销。
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m: ShaderMaterial
	if Cel.baseline():
		var sh := Shader.new()
		sh.code = DEBRIS_SHADER
		m = ShaderMaterial.new()
		m.shader = sh
	else:
		# PF-55i：并进 city_cel 的合并着色器的碎块分支（原 DEBRIS_SHADER 留作 --pf55i-baseline 对照）
		m = Cel.unified_mat("debris")
	_mmi.material_override = m
	_mmi.custom_aabb = AABB(Vector3(-1200, -100, -1200), Vector3(2400, 600, 2400))
	add_child(_mmi)
	_st.resize(_cap)
	_p.resize(_cap)
	_v.resize(_cap)
	_w.resize(_cap)
	_sz.resize(_cap)
	_q.resize(_cap)
	_t.resize(_cap)
	_fy.resize(_cap)
	if _full_draw:
		_mm.visible_instance_count = _cap
	else:
		_draw_source.resize(_cap)
		_draw_source.fill(-1)
		_piece_color.resize(_cap)
		_piece_custom.resize(_cap)
		_piece_dirty.resize(_cap)
	for i in _cap:
		_q[i] = Basis()
		if _full_draw:
			_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	_build_dust(visual_mobile, use_quality)


func _build_dust(visual_mobile: bool, use_quality: bool) -> void:
	_dcap = 260 if visual_mobile else DUST_CAP
	if use_quality:
		_dcap = int(Quality.value("dust_cap", _dcap))
	if pf92_on:
		_dcap = PF92_DUST_CAP
	_dmm = MultiMesh.new()
	_dmm.transform_format = MultiMesh.TRANSFORM_3D
	_dmm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_dmm.mesh = q
	_dmm.instance_count = _dcap
	_dp.resize(_dcap)
	_dv.resize(_dcap)
	_ds.resize(_dcap)
	_da.resize(_dcap)
	_dl.resize(_dcap)
	_dc.resize(_dcap)
	for i in _dcap:
		_dmm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	_dust = MultiMeshInstance3D.new()
	_dust.multimesh = _dmm
	var sh := Shader.new()
	sh.code = DUST_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("puff", _puff_tex())
	_dust.material_override = m
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.custom_aabb = AABB(Vector3(-1200, -100, -1200), Vector3(2400, 700, 2400))
	add_child(_dust)


## 软边、带点起伏的尘团贴图（启动时现画一张 128²）
func _puff_tex() -> ImageTexture:
	var n := 128
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	for y in n:
		for x in n:
			var dx := (float(x) + 0.5) / float(n) * 2.0 - 1.0
			var dy := (float(y) + 0.5) / float(n) * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var nz := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var a := clampf(1.0 - smoothstep(0.35, 1.0, r + (nz - 0.5) * 0.45), 0.0, 1.0)
			img.set_pixel(x, y, Color(a, a, a, a))
	return ImageTexture.create_from_image(img)


## 放一团尘：位置、初速、大小（米）、能活多久（秒）
func dust(p: Vector3, v: Vector3, size: float, life: float) -> void:
	if _dmm == null:
		return
	if pf92_on and _pf92_far(p):
		return
	var i := _dnext
	_dnext = (_dnext + 1) % _dcap
	_dspan += 1
	if _dl[i] <= 0.0:
		dust_live += 1
	_dp[i] = p
	_dv[i] = v
	_ds[i] = size
	_da[i] = 0.0
	_dl[i] = life
	_dc[i] = Color(0.76, 0.72, 0.66).lerp(Color(0.62, 0.6, 0.57), _rng.randf())


func _tick_dust(dt: float) -> void:
	if dust_live <= 0:
		return
	_dspan = mini(_dspan, _dcap)
	while _dspan > 0 and _dl[(_dnext - _dspan + _dcap) % _dcap] <= 0.0:
		_dspan -= 1
	for j in _dspan:
		var i := (_dnext - _dspan + _dcap + j) % _dcap
		var l := _dl[i]
		if l <= 0.0:
			continue
		var a := _da[i] + dt
		if a >= l:
			_dl[i] = 0.0
			dust_live -= 1
			_dmm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		_da[i] = a
		var v := _dv[i] * (1.0 - 1.4 * dt) + Vector3(0.0, 0.25 * dt, 0.0)
		_dv[i] = v
		_dp[i] += v * dt
		var k := a / l
		var sz := _ds[i] * (0.45 + 1.0 * sqrt(k))
		_dmm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sz), _dp[i]))
		var c := _dc[i]
		c.a = smoothstep(0.0, 0.08, k) * (1.0 - smoothstep(0.45, 1.0, k)) * 0.8
		_dmm.set_instance_color(i, c)


## PF-92：离镜头超过 PF92_FAR_M。拿不到镜头位置时不剔。
func _pf92_far(p: Vector3) -> bool:
	var frame := Engine.get_process_frames()
	if _cam_at != frame:
		_cam_at = frame
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		_cam_ok = cam != null
		if _cam_ok:
			_cam_local = to_local(cam.global_position)
	if _cam_ok and p.distance_squared_to(_cam_local) > PF92_FAR_M * PF92_FAR_M:
		pf92_culled += 1
		return true
	return false


## 环形分配：按顺序发下一格（发出去的顺序就是新旧顺序，下一格总是最老的那块），满了直接顶掉 —— O(1)，
## 原来满了以后每块都扫一遍整个池子，一炸 170 块要 15 毫秒
func _slot() -> int:
	var i := _next
	_next = (_next + 1) % _cap
	_span += 1
	if _st[i] != 0:
		live -= 1
		evicted += 1
	return i


## 一块碎块
func piece(p: Vector3, v: Vector3, size: Vector3, col: Color, glass := false, glow := 0.0) -> void:
	if pf92_on and _pf92_far(p):
		return
	# 本帧已发满一整池：再发只会在同一帧里把刚发的顶掉，直接不生成
	if not _old_caps and _frame_spawned >= _cap:
		skipped += 1
		return
	_frame_spawned += 1
	var i := _slot()
	_st[i] = 1
	_p[i] = p
	_v[i] = v
	_w[i] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized() * _rng.randf_range(2.0, 9.0)
	_sz[i] = size
	_q[i] = Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU))
	_t[i] = LIFE * _rng.randf_range(0.9, 1.0)
	_fy[i] = -1.0e9
	var custom := Color(1.0 if glass else 0.0, glow, 0, 0)
	if _full_draw:
		_mm.set_instance_color(i, col)
		_mm.set_instance_custom_data(i, custom)
	else:
		_piece_color[i] = col
		_piece_custom[i] = custom
		_piece_dirty[i] = 1
	live += 1
	spawned += 1
	live_peak = maxi(live_peak, live)


func _process(dt: float) -> void:
	_tick(dt)


func _tick(dt: float) -> void:
	dt = minf(dt, 1.0 / 30.0)
	_frame += 1
	_frame_spawned = 0
	_tick_dust(dt)
	if live <= 0:
		return
	var w: Node3D = world
	var draw_count := 0
	# 2026-12-11 PK-01：环形池，活着的都挤在「最后发出去的那一段」里 —— 只扫那一段（原来每帧把整池扫一遍，只剩一两块也一样贵）
	# 合并：和 PF-52a 的绘制压实一起用（按发出先后压进 draw_count 槽，换槽才重传颜色）
	_span = mini(_span, _cap)
	while _span > 0 and _st[(_next - _span + _cap) % _cap] == 0:
		_span -= 1
	for j in _span:
		var i := (_next - _span + _cap + j) % _cap
		var s := _st[i]
		if s == 0:
			continue
		_t[i] -= dt
		if _t[i] <= 0.0:
			_st[i] = 0
			live -= 1
			if _full_draw:
				_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var p := _p[i]
		if s == 1:
			var v := _v[i]
			v.y -= GRAV * dt
			v *= 1.0 - 0.15 * dt
			p += v * dt
			# 落地：三帧问一次地面（错开）
			if (i + _frame) % 3 == 0 or _fy[i] < -1.0e8:
				_fy[i] = float(w.call("floor_at", p.x, p.z, p.y + 0.6))
			var fy := _fy[i] + _sz[i].y * 0.5
			if p.y < fy:
				p.y = fy
				if v.y < -3.0:
					v.y = -v.y * 0.28
					v.x *= 0.55
					v.z *= 0.55
					_w[i] *= 0.5
				else:
					_st[i] = 2
					v = Vector3.ZERO
			_v[i] = v
			var wv := _w[i]
			if wv.length_squared() > 0.0001:
				_q[i] = (Basis(wv.normalized(), wv.length() * dt) * _q[i]).orthonormalized()
			_p[i] = p
		var k := clampf(_t[i] / FADE, 0.0, 1.0)
		var draw_slot := i if _full_draw else draw_count
		# 停稳了、还没开始缩、槽位也没换：上一帧写的就是这个样子
		if s == 2 and k >= 1.0 and not _full_draw and _draw_source[draw_slot] == i and _piece_dirty[i] == 0:
			draw_count += 1
			continue
		_mm.set_instance_transform(draw_slot, Transform3D(_q[i].scaled_local(_sz[i] * k), p))
		if not _full_draw and (_draw_source[draw_slot] != i or _piece_dirty[i] != 0):
			# 只有换槽或环形池覆盖了原碎块才重传颜色和玻璃参数。
			_mm.set_instance_color(draw_slot, _piece_color[i])
			_mm.set_instance_custom_data(draw_slot, _piece_custom[i])
			_draw_source[draw_slot] = i
			_piece_dirty[i] = 0
		draw_count += 1
	if not _full_draw and _mm.visible_instance_count != draw_count:
		_mm.visible_instance_count = draw_count
