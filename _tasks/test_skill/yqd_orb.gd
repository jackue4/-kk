extends Node3D
## 元气弹共用的外观与飞行。场景适配实现引爆和途中破坏，以便沿用关卡的提交队列。

const Sfx := preload("res://scripts/sfx.gd")
const Destruct := preload("res://scripts/destruct.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

const COLOR := Color(0.36, 0.72, 1.0)
const MIN_R := 0.25
const BLAST_MIN := 3.0         # 蓄力刚够时的爆炸半径
const TICK_S := 0.1            # 途中破坏按 0.1 秒攒一批（性能规范 3.5 第 3 条）
const TICK_MIN_M := 1.5
const OVERLAP_PROBE_K := 0.55  # 7 点球内采样偏移比例（中心 + 正交 6 点，≥ 4 点实心即交叉过半）
enum M { CHARGE, FLY, DONE }

const Energy := preload("res://_tasks/test_skill/yqd_energy.gdshader")
const DEBRIS_GAP_MS := 180       # 蓄力时脚下碎石被吸起来的间隔
# 固定缓存本体、爆点各两档，蓄力和飞行只转动电弧网格，省掉运行中重建。

static var _sphere: SphereMesh
static var _bit: SphereMesh
static var _ring: TorusMesh
static var _bolt_mat: StandardMaterial3D
static var _bolt_meshes: Dictionary = {}

var mode := M.CHARGE
var radius := MIN_R
## 读数：自检和面板看
var stats := {"path_cuts": 0, "blast_ms": 0.0, "geom_ms": 0.0, "hurt_ms": 0.0,
		 "ground": 0.0, "fx_ms": 0.0, "blast_radius": 0.0, "hurt": 0,
		"at": Vector3.ZERO, "travel": 0.0, "explode_reason": ""}

var _ctrl: Node
var _level: Node
var _params: Dictionary
var _k := 0.0
var _dir := Vector3.FORWARD
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _launch_pos := Vector3.ZERO
var _travel := 0.0
var _cut_pos := Vector3.ZERO
var _cut_travel := 0.0
var _ticks := 0
var _core: MeshInstance3D
var _glow: MeshInstance3D
var _aura: MeshInstance3D
var _bolts_mi: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _ripples: Array[MeshInstance3D] = []
var _next_debris := 0
var _gather: CPUParticles3D
var _lamp: OmniLight3D
var _world: Node3D
## 本发的飞行距离（< 0 = 用参数里的射程）。地图适配版按「目标点」引爆时设成到目标点的距离
var range_override := -1.0


func _range_m() -> float:
	return range_override if range_override > 0.0 else float(_params["range"])


func begin(ctrl: Node, level: Node, params: Dictionary) -> void:
	_ctrl = ctrl
	_level = level
	_params = params
	_world = level.get("world")
	_build_visual()


func _build_visual() -> void:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 28
		_sphere.rings = 14
		_bit = SphereMesh.new()
		_bit.radius = 0.5
		_bit.height = 1.0
		_bit.radial_segments = 6
		_bit.rings = 3
		_bit.material = _flat(Color(0.75, 0.93, 1.0, 0.85))
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.94
		_ring.outer_radius = 1.0
		_ring.rings = 48
		_ring.ring_segments = 6
	# 留出通透的蓝色球心，边缘的亮度给折线电弧让位，白天也能看清蓝边和白芯。
	_core = _layer(energy(Color(0.82, 0.95, 1.0), COLOR, 1.02, 0.76, 2.0, 0.95, 0.0))
	_glow = _layer(energy(COLOR.lerp(Color.WHITE, 0.2), COLOR, 1.42, 0.035, 2.7, 0.6, 0.0))
	_aura = _layer(energy(COLOR, COLOR, 0.54, 0.0, 3.6, 0.35, 0.0))
	_bolts_mi = MeshInstance3D.new()
	_bolts_mi.mesh = bolt_mesh(false)
	_bolts_mi.material_override = bolt_material()
	_bolts_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bolts_mi)
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.mesh = _ring
		ring.material_override = _flat(Color(COLOR.lerp(Color.WHITE, 0.25), 0.52))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_rings.append(ring)
	# 脚下向外扩散的光环（不跟着球走）
	for i in 2:
		var ripple := MeshInstance3D.new()
		ripple.mesh = _ring
		ripple.material_override = _flat(Color(COLOR, 0.0))
		ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ripple.top_level = true
		add_child(ripple)
		_ripples.append(ripple)
	_gather = CPUParticles3D.new()
	_gather.mesh = _bit
	_gather.local_coords = true
	_gather.amount = 24 if Vfx.lite else 56
	_gather.lifetime = 0.7
	_gather.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_gather.gravity = Vector3.ZERO
	_gather.scale_amount_curve = Vfx.shrink_curve()
	_gather.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_gather)
	if Vfx.lights:
		_lamp = OmniLight3D.new()
		_lamp.light_color = COLOR.lerp(Color.WHITE, 0.3)
		_lamp.shadow_enabled = false
		add_child(_lamp)
	_apply_size(0.0)


func _layer(mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = _sphere
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	return mesh


## 能量体着色器的材质（球、壳、光柱、爆炸光效共用），参数见 yqd_energy.gdshader
static func energy(core: Color, edge: Color, intensity: float, fill: float, rim: float, swirl: float, streak: float, fx_mode := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Energy
	mat.set_shader_parameter("core_color", core)
	mat.set_shader_parameter("edge_color", edge)
	mat.set_shader_parameter("intensity", intensity)
	mat.set_shader_parameter("fill", fill)
	mat.set_shader_parameter("rim_power", rim)
	mat.set_shader_parameter("swirl", swirl)
	mat.set_shader_parameter("streak", streak)
	mat.set_shader_parameter("fx_mode", fx_mode)
	return mat


static func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return mat


## 蓄力比 0~1 对应球的半径：从小到大平滑膨胀。
func radius_for(k: float) -> float:
	var grow := pow(clampf(k, 0.0, 1.0), 1.15)
	return lerpf(MIN_R, float(_params["orb_max"]), grow)


## 蓄力比 0~1 对应球的半径。anchor 是球心位置，feet 是主角脚下（脚下光环、吸起的碎石用）。
func set_charge(k: float, anchor: Vector3, feet := Vector3.INF) -> void:
	_k = clampf(k, 0.0, 1.0)
	radius = radius_for(_k)
	global_position = anchor
	_apply_size(_k)
	if feet.is_finite():
		_charge_fx(_k, feet)


func _apply_size(charge_k: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var pulse := 1.0 + (0.04 + 0.05 * charge_k) * sin(t * 12.0)
	_core.scale = Vector3.ONE * radius * 0.36 * pulse
	_glow.scale = Vector3.ONE * radius * pulse
	_aura.scale = Vector3.ONE * radius * (1.25 + 0.06 * sin(t * 7.0))
	# 连续转动中掺入小幅跳动，让电弧在聚气和飞行时有瞬间改道的感觉。
	var jump := sin(floorf(t * 9.0) * 2.4)
	_bolts_mi.scale = Vector3.ONE * radius * pulse
	_bolts_mi.rotation = Vector3(t * 0.72, t * 1.45 + jump * 0.24, t * 0.43 + jump * 0.14)
	# 两道斜着转的光环绕球
	_rings[0].scale = Vector3.ONE * radius * 1.32
	_rings[0].rotation = Vector3(0.5, t * 1.3, 0.3)
	_rings[1].scale = Vector3.ONE * radius * 1.48
	_rings[1].rotation = Vector3(-0.95, -t * 1.0, 0.2)
	# 外圈的光点从三倍半径处收向球心（只在蓄力期发射）
	_gather.emission_sphere_radius = radius * 3.0
	_gather.radial_accel_min = -radius * 10.0
	_gather.radial_accel_max = -radius * 14.0
	_gather.scale_amount_min = radius * 0.1
	_gather.scale_amount_max = radius * 0.26
	if _lamp != null:
		_lamp.light_energy = 1.5 + 4.0 * charge_k
		_lamp.omni_range = 6.0 + radius * 8.0


## 脚下的光环和吸起的碎石强化聚气方向，电弧随球体一起更新。
func _charge_fx(ease_k: float, feet: Vector3) -> void:
	var t := Time.get_ticks_msec()
	var reach := clampf(2.5 + radius * 0.9, 3.0, 16.0)
	for i in _ripples.size():
		var phase := fposmod(float(t) * 0.001 * 0.9 + float(i) * 0.5, 1.0)
		var r := lerpf(0.6, reach, phase)
		var ripple := _ripples[i]
		ripple.global_position = feet + Vector3.UP * 0.12
		ripple.scale = Vector3(r, 1.0, r)
		(ripple.material_override as StandardMaterial3D).albedo_color = Color(COLOR.lerp(Color.WHITE, 0.35), (1.0 - phase) * (0.25 + 0.65 * ease_k))
	var lite := Vfx.lite
	if t >= _next_debris:
		_next_debris = t + int(DEBRIS_GAP_MS * (2.0 if lite else 1.0))
		var fx := Destruct.fx()
		if fx != null and absf(feet.y - float(_world.call("height", feet.x, feet.z))) < 3.0:
			var cols := _ground_colors(feet)
			var count := 1 + int(ease_k * (2 if lite else 4))
			for i in count:
				var a := randf() * TAU
				var rr := randf_range(2.5, reach + 1.5)
				var p := Vector3(feet.x + cos(a) * rr, 0.0, feet.z + sin(a) * rr)
				p.y = float(_world.call("height", p.x, p.z)) + 0.2
				var to_orb := (global_position - p).normalized()
				var sz := randf_range(0.15, 0.32 + radius * 0.015)
				fx.chunk(p, Vector3.UP * randf_range(7.0, 13.0) + to_orb * 2.0, Vector3(sz, sz * 0.8, sz), cols[randi() % cols.size()] as Color, p.y)


# ---------- 本体电弧与爆炸雷束 ----------

static func bolt_material() -> StandardMaterial3D:
	if _bolt_mat == null:
		_bolt_mat = StandardMaterial3D.new()
		_bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_bolt_mat.vertex_color_use_as_albedo = true
		_bolt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# 普通透明混合能在亮天和白闪上保住蓝色轮廓，深度测试仍允许楼体遮挡电弧。
		_bolt_mat.render_priority = 1
	return _bolt_mat


static func bolt_mesh(blast: bool) -> ArrayMesh:
	var lite := Vfx.lite
	var key := (2 if blast else 0) + int(lite)
	if _bolt_meshes.has(key):
		return _bolt_meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211 + key
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var count := (5 if lite else 8) if blast else (3 if lite else 6)
	for i in count:
		var az := float(i) * 2.39996323 + rng.randf_range(-0.15, 0.15)
		var y := lerpf(-0.78, 0.78, (float(i) + 0.5) / float(count))
		if blast:
			# 落地时也要能看见雷束，保留近水平和斜上方向，覆盖整个爆点的周向。
			y = rng.randf_range(0.04, 0.70) if i % 2 == 0 else rng.randf_range(-0.12, 0.25)
		var hori := sqrt(1.0 - y * y)
		var radial := Vector3(cos(az) * hori, y, sin(az) * hori)
		var axis := radial.cross(Vector3.UP).normalized()
		var tangent := axis.rotated(radial, rng.randf_range(-1.3, 1.3))
		var side := tangent * (-1.0 if i % 2 == 0 else 1.0)
		var a := (radial - side * 0.54).normalized() * 1.07
		var b := (radial + side * 0.78).normalized() * rng.randf_range(1.13, 1.26)
		var bend := radial * 0.24
		var jitter := 0.17
		var width := 0.062
		if blast:
			a = radial * rng.randf_range(0.12, 0.23)
			b = radial * rng.randf_range(0.96, 1.38)
			bend = Vector3.UP * 0.07
			jitter = 0.21
			width = 0.057
		var pts := _bolt_path(rng, a, b, 5 if lite else 6, jitter, bend)
		_append_bolt(pts, width, verts, colors, indices)
		var pivot := pts[2]
		var tip := (pivot + side * 0.36 + radial * 0.22) if blast else (pivot + axis * 0.38 + radial * 0.16).normalized() * 1.34
		var fork := _bolt_path(rng, pivot, tip, 2, jitter * 0.45, Vector3.ZERO)
		_append_bolt(fork, width * 0.55, verts, colors, indices, true)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_bolt_meshes[key] = mesh
	return mesh


static func _bolt_path(rng: RandomNumberGenerator, a: Vector3, b: Vector3, segments: int, jitter: float, bend: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	pts.append(a)
	var dir := (b - a).normalized()
	var ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var side := dir.cross(ref).normalized()
	var cross := dir.cross(side)
	for i in range(1, segments):
		# 交替折向能在远镜头下留下明确的锯齿轮廓，弯曲量把本体电弧托出球壳。
		var t := float(i) / float(segments)
		var zig := jitter * rng.randf_range(0.48, 1.0) * (-1.0 if i % 2 == 0 else 1.0)
		var offset := side * zig + cross * rng.randf_range(-0.4, 0.4) * jitter
		pts.append(a.lerp(b, t) + (bend + offset) * sin(t * PI))
	pts.append(b)
	return pts


static func _append_bolt(pts: PackedVector3Array, width: float, verts: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array, fork := false) -> void:
	var dir := (pts[-1] - pts[0]).normalized()
	var ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var side := dir.cross(ref).normalized()
	var last := pts.size() - 1
	# 两条交叉带让侧面也能看见雷电，白芯和钴蓝边缘一起合在一个表面里。
	for axis: Vector3 in [side, dir.cross(side)]:
		for i in pts.size():
			var t := float(i) / float(last)
			var w := width * lerpf(1.0, 0.2, t)
			var fade := 0.16 if i == last else (0.95 if i > 0 or fork else 0.7)
			var edge := Color(0.12, 0.38, 0.96, fade * 0.84)
			var core := Color(0.88, 0.98, 1.0, fade)
			var base := verts.size()
			verts.append(pts[i] - axis * w)
			verts.append(pts[i] - axis * w * 0.27)
			verts.append(pts[i] + axis * w * 0.27)
			verts.append(pts[i] + axis * w)
			colors.append(edge)
			colors.append(core)
			colors.append(core)
			colors.append(edge)
			if i < last:
				for j in 3:
					var v := base + j
					indices.append_array(PackedInt32Array([v, v + 1, v + 5, v, v + 5, v + 4]))


func launch(dir: Vector3, charged: float) -> void:
	mode = M.FLY
	_k = clampf(charged, 0.0, 1.0)
	_dir = dir.normalized()
	var ref_up := Vector3.UP if absf(_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	_right = _dir.cross(ref_up).normalized()
	_up = _right.cross(_dir).normalized()
	_launch_pos = global_position
	_travel = 0.0
	_cut_pos = global_position
	_cut_travel = 0.0
	# 飞行期沿用球壳电弧，收掉蓄力粒子来保持弹体轮廓清晰
	_gather.emitting = false
	for ripple: MeshInstance3D in _ripples:
		ripple.hide()


## 蓄力被取消或飞行被中止：不爆炸，收掉
func fizzle() -> void:
	if mode == M.DONE:
		return
	if mode == M.FLY or _k > 0.3:
		_ctrl_call("blast_fx", [global_position, radius * 1.2, global_position.y, false, 0.35])
	_finish()


func _process(delta: float) -> void:
	if mode != M.FLY:
		return
	var dt := minf(delta, 0.05)
	var range_m := _range_m()
	var prev := global_position
	var step := minf(float(_params["speed"]) * dt, range_m - _travel)
	global_position += _dir * step
	_travel += step
	# 先判深度交叉（与地形/建筑交叉 ≥ 一半即提前在交点爆炸）；未触发则继续飞行并沿途破坏
	var hit := _find_deep_impact(prev, global_position)
	if hit.is_finite():
		_travel = _launch_pos.distance_to(hit)
		global_position = hit
		var blast := lerpf(BLAST_MIN, float(_params["blast_max"]), _k)
		var flush_t := maxf(_travel - maxf(radius, blast * 0.5), 0.0)
		if flush_t > _cut_travel + 0.25:
			var flush_pos := _launch_pos + _dir * flush_t
			_path_cut(_cut_pos, flush_pos)
			_cut_pos = flush_pos
			_cut_travel = flush_t
		stats["explode_reason"] = "impact"
		explode(hit)
		return
	var rad := radius * float(_params.get("path_k", 1.0))
	var done := _travel >= range_m - 0.001
	# 破坏进度滞后球心一个半径，保留前方碰撞判定所需的场景几何。
	var target_cut := maxf(_travel - rad, 0.0)
	if target_cut - _cut_travel >= maxf(float(_params["speed"]) * TICK_S, TICK_MIN_M):
		var next_cut := _launch_pos + _dir * target_cut
		_path_cut(_cut_pos, next_cut)
		_cut_pos = next_cut
		_cut_travel = target_cut
	if done:
		var end_cut := maxf(_travel - minf(rad, lerpf(BLAST_MIN, float(_params["blast_max"]), _k) * 0.5), 0.0)
		if end_cut > _cut_travel + 0.25:
			_path_cut(_cut_pos, _launch_pos + _dir * end_cut)
			_cut_travel = end_cut
		stats["explode_reason"] = "range"
		explode(global_position)
		return
	_apply_size(_k)


# ---------- 轻量深度交叉判定（7 点对跖球内采样，O(1)） ----------

## 沿 [a, b] 检查是否与地形或建筑交叉过半；命中后二分细化到表面附近（误差 < 0.2 m），未命中返回 Vector3.INF
func _find_deep_impact(a: Vector3, b: Vector3) -> Vector3:
	var dist := a.distance_to(b)
	var sub := mini(maxi(1, ceili(dist / maxf(radius * 0.65, 2.0))), 16)
	var prev := a
	for i in range(1, sub + 1):
		var cur := a.lerp(b, float(i) / float(sub))
		if _deep_overlap(cur):
			var lo := prev
			var hi := cur
			for _j in 3:
				var mid := (lo + hi) * 0.5
				if _deep_overlap(mid):
					hi = mid
				else:
					lo = mid
			return hi
		prev = cur
	return Vector3.INF


## 中心 + 沿飞行正交基的 6 个对跖点（共 7 点，偏移 0.55×半径）。
## 对任意角度的平面半空间（平地、斜坡、山壁）：球心在实心外时至多 3/7 命中（擦边继续飞），
## 球心进入实心（交叉 ≥ 50%）时至少 4/7 命中（立即爆炸）；细树或薄墙只命中 1~2 点，不会被挡停。
func _deep_overlap(at: Vector3) -> bool:
	var d := radius * OVERLAP_PROBE_K
	var pts: Array[Vector3] = [
		at,
		at + _dir * d,
		at - _up * d,
		at + _right * d,
		at - _right * d,
		at + _up * d,
		at - _dir * d,
	]
	var hits := 0
	for i in 7:
		if _point_solid(pts[i]):
			hits += 1
			if hits >= 4:
				return true
		elif hits + (6 - i) < 4:
			return false
	return false


func _point_solid(p: Vector3) -> bool:
	return bool(_level.call("solid_at", p))


## 基类也用于静态视觉预热，飞行中的破坏由关卡版本接管。
func _path_cut(_a: Vector3, _b: Vector3) -> void:
	pass


func _touches_ground(a: Vector3, b: Vector3, rad: float) -> bool:
	var length := a.distance_to(b)
	var n := maxi(1, ceili(length / 2.0))
	for i in n + 1:
		var p := a.lerp(b, float(i) / float(n))
		var top := float(_world.call("height", p.x, p.z))
		for off: Vector2 in [Vector2(rad * 0.8, 0.0), Vector2(-rad * 0.8, 0.0), Vector2(0.0, rad * 0.8), Vector2(0.0, -rad * 0.8)]:
			top = maxf(top, float(_world.call("height", p.x + off.x, p.z + off.y)))
		if p.y - rad <= top:
			return true
	return false


# ---------- 爆炸 ----------

func explode(_at: Vector3) -> void:
	_finish()


func _ground_top(at: Vector3, blast: float) -> float:
	var top := float(_world.call("height", at.x, at.z))
	for i in 6:
		var p := at + Vector3(blast * 0.5, 0.0, 0.0).rotated(Vector3.UP, TAU * float(i) / 6.0)
		top = maxf(top, float(_world.call("height", p.x, p.z)))
	for i in 12:
		var p := at + Vector3(blast * 0.95, 0.0, 0.0).rotated(Vector3.UP, TAU * float(i) / 12.0)
		top = maxf(top, float(_world.call("height", p.x, p.z)))
	return top


## 范围内的角色按离爆心的远近受伤：中心满额，边缘三成半
func _hurt_characters(at: Vector3, blast: float) -> int:
	var player: Player = _level.get("player")
	var full := float(_params["damage"]) * lerpf(0.2, 1.0, _k)
	var n := 0
	for e: Node3D in Proj.targets(get_tree()):
		var ap := Proj.aim_of(e)
		var d := ap.distance_to(at)
		if d > blast + Proj.body_r(e):
			continue
		var fall := 1.0 - 0.65 * clampf(d / blast, 0.0, 1.0)
		var away := ap - at
		Proj.hurt(player, e, full * fall, away.normalized() if away.length_squared() > 1e-4 else Vector3.UP, COLOR, true)
		n += 1
	return n


func _effects(at: Vector3, blast: float, ground: float, near_ground: bool) -> void:
	var lite := Vfx.lite
	var scale_k := clampf(blast / 14.0, 0.4, 2.0)
	_ctrl_call("blast_fx", [at, blast, ground, near_ground, 1.0])
	Vfx.line_sparks(at, Vector3.UP, COLOR.lerp(Color.WHITE, 0.55), int((16 if lite else 44) * minf(scale_k, 1.6)), 22.0 + minf(blast, 60.0) * 1.4, 180.0, 1.05)
	var fx := Destruct.fx()
	if near_ground:
		Vfx.dust(Vector3(at.x, ground + 0.3, at.z), int((12 if lite else 30) * minf(scale_k, 1.6)), 8.0 + blast * 0.9, 2.2 + blast * 0.3)
		if fx != null:
			_ground_debris(fx, at, blast, power_of_blast())
	var cam: Node = _level.get("cam")
	var away := ((cam.get("cam") as Camera3D).global_position).distance_to(at)
	var near_k := clampf(1.0 - away / (blast * 6.0 + 40.0), 0.0, 1.0)
	cam.call("add_trauma", clampf(0.35 + blast * 0.04, 0.4, 1.0) * near_k)
	cam.call("fov_punch", 5.0 * near_k)
	Sfx.play("fist_boom", 2.0, 0.8)
	Sfx.play("slam", 0.0, 0.7)
	Sfx.play("rock_break", -2.0)


func power_of_blast() -> float:
	return lerpf(0.6, 2.0, _k)


## 地面被炸开：爆炸球切到地表的那个圆里，碎片从各自的位置沿水平方向往外扩散飞出，
## 越靠外越快，再带一个向上的抛起；大块的在后、小块的在前。碎块走共享碎块池，上限由池子管。
func _ground_debris(fx: Node, at: Vector3, blast: float, power: float) -> void:
	var cam: Camera3D = (_level.get("cam") as Node).get("cam")
	if cam.global_position.distance_to(at) > blast + 170.0:
		return
	var lite := Vfx.lite
	var count := int(clampf(blast * 9.0, 36.0, 150.0) * (0.45 if lite else 1.0))
	var spread_r := minf(blast, 45.0)
	var cols := _ground_colors(at)
	for i in count:
		var angle := randf() * TAU
		# 靠外圈的碎片更多，这样往外扩散的一圈看得清
		var frac := pow(randf(), 0.7)
		var p := Vector3(at.x + cos(angle) * frac * spread_r, 0.0, at.z + sin(angle) * frac * spread_r)
		var gy := float(_world.call("height", p.x, p.z))
		var dy := gy - at.y
		if dy * dy + (frac * spread_r) * (frac * spread_r) > blast * blast:
			continue      # 这一点在爆炸球外面
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var speed := spread_r * lerpf(0.9, 2.3, randf()) * (0.45 + 0.75 * frac) * power
		var vel := out * speed + Vector3.UP * randf_range(5.0, 12.0 + spread_r * 0.45)
		var size := clampf(randf_range(0.2, 0.55) + spread_r * 0.025, 0.2, 1.3)
		fx.chunk(Vector3(p.x, gy + 0.25, p.z), vel, Vector3(size * randf_range(0.8, 1.3), size * randf_range(0.5, 0.95), size * randf_range(0.8, 1.3)),
				(cols[randi() % cols.size()] as Color).darkened(randf_range(0.0, 0.18)), gy)


func _ground_colors(_at: Vector3) -> Array:
	return Destruct.ground_cols(_at)


func _ctrl_call(method: String, args: Array) -> void:
	if is_instance_valid(_ctrl):
		_ctrl.callv(method, args)


## 球体马上收掉，稍后释放（留一点余量给外部读数和蓄力粒子收尾）。
func _finish() -> void:
	var wait_s := 0.5 if not _gather.emitting else _gather.lifetime + 0.1
	mode = M.DONE
	_core.hide()
	_glow.hide()
	_aura.hide()
	if _bolts_mi != null:
		_bolts_mi.hide()
	for ring: MeshInstance3D in _rings:
		ring.hide()
	for ripple: MeshInstance3D in _ripples:
		ripple.hide()
	_gather.emitting = false
	if _lamp != null:
		_lamp.hide()
	_ctrl_call("orb_done", [self])
	get_tree().create_timer(wait_s).timeout.connect(queue_free)
