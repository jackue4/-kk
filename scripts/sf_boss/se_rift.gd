extends Node3D
## SF-BOSS 天上的恶魔之眼（一个节点 = 一只眼），两种样子。只管看的，判定在 se_boss.gd。
##   sky()  二阶段：天上撕开一道长缝，里面睁开一只大眼（裂缝就是眼眶）
##   flame() 三阶段：换到另一个空间（天空盒在 se_void.gd），八只火焰之眼，真放在 260~1300 米不同的远处 —— 近大远小、有视差
##   deep() 大招第三次凝视：火眼从脚底下的虚空里浮上来
## 用法（se_director.gd）：建好 → tick(dt, 主角) 每帧叫；rip() 撕开 / arrive() 从深处冲过来、wake() 睁眼扫视、gaze(dur) 盯住并蓄力、stare() 只盯着、
## calm() 放松、fire() 开火、melt() 裂缝化进异空间（晶片留着）、shut() 退场（完了自己删）。平时自己左看右看、偶尔盯人、眨眼。
## 第几只眼在哪由 EYES 定死，src_at() 给 Boss 当判定的光源 —— 看到的和打到的是同一个地方。故意不写 class_name。

const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const SH_RIFT := preload("res://shaders/sf_boss/sf_rift.gdshader")
const SH_MOTE := preload("res://shaders/sf_boss/sf_mote.gdshader")
const SH_SHARD := preload("res://shaders/sf_boss/sf_shard.gdshader")
const SH_FLAME := preload("res://shaders/sf_boss/sf_flame.gdshader")

const R := 600.0                  # 裂缝所在的球面
const EYE_D := 800.0              # 裂缝里那只：眼珠中心多远、多大（换到异空间时 EYES[0] 原地接上，再往前逼近）
const EYE_R := 262.0
const S_HALF := 84.0              # 网格沿裂缝 ±84°、横着 ±34°（和着色器里写死的一致）
const V_HALF := 34.0
const S_MID := -8.0               # 刚睁开时眼睛在哪
## 会开火的八只：[方位（度，0 = 东南，往桥南头 + ）, 仰角, 离场地中心多远, 火环半径]（两翼再伸到 2.7 倍）。0 号就是裂缝里那只，换过来以后又逼近两百米。
## 近的两百多米、远的一千多米，远近错开才有纵深；仰角别超过 32：再高镜头抬不上去（地面会把镜头顶到主角脸上）、碎晶的影子也罩不住人
const EYES: Array = [
	[-8.0, 27.0, 590.0, 205.0],
	[-68.0, 12.0, 340.0, 40.0], [44.0, 10.0, 265.0, 30.0], [58.0, 31.0, 1300.0, 105.0], [102.0, 24.0, 400.0, 92.0],
	[146.0, 30.0, 950.0, 88.0], [-108.0, 25.0, 460.0, 112.0], [-160.0, 25.0, 560.0, 62.0],
]
const DEEP_R := 52.0              # 脚底下那只
const DEEP_Y := -30.0

var mid := Vector3.FORWARD        # 裂缝正中朝哪（水平）
var side := Vector3.RIGHT         # s 变大的那边
var kind := 0                     # 0 裂缝 · 1 火眼 · 2 脚底下的火眼
var idx := 0
var crowd := 0.2                  # 满天小泡眼出来多少（0 号管）
var crowd_rage := 0.0
var _mi: MeshInstance3D = null
var _melt := -1.0
var _come := 0.0                  # 火眼：0 = 还在深处，1 = 到了
var _eye_at := Vector3.ZERO       # 眼停在哪
var _eye_rad := EYE_R
var _dimk := 0.0                  # 别的眼在蓄力，自己暗一点
var _lunge := 0.0                 # 蓄力时往跟前扑
var _crowd := 0.0
var _roam_in := 2.0
var _blink := 0.0
var _blink_in := 3.0
var _stare := false
var lite := false

var _m: ShaderMaterial = null
var _mote: ShaderMaterial = null
var _shard: ShaderMaterial = null
var _t := 0.0
var _tear := 0.0
var _open := 0.0
var _rip := false
var _shut := false
var _awake := false
var _lid := 0.0
var _s := S_MID
var _bulge := 0.0
var _rage := 0.0
var _pupil := 0.2
var _charge := 0.0
var _fire := 0.0
var _scan: Array = []             # [到点秒, 左右度, 上下度]；空了就盯人
var _scan_t := 0.0
var _yaw := 0.0
var _pit := 0.0
var _gz_t := -1.0
var _gz_len := 1.0
var _look := Vector3.UP
var _jit := Vector2.ZERO
var _jit_in := 0.0


## s（度）→ 从场地中心看过去的方向；v = 再往上抬几度
static func dir_at(m: Vector3, sd: Vector3, s: float, v := 0.0) -> Vector3:
	var a := deg_to_rad(s)
	# 同一个仰角在镜头里是两头翘的弧，所以按大圆压平，再斜着往 s 正向抬
	var el := atan(tan(deg_to_rad(29.0)) * cos(a * 0.85)) + deg_to_rad(0.13 * s + v)
	return (m * cos(a) + sd * sin(a)) * cos(el) + Vector3.UP * sin(el)


## 桥的朝向 → [正中, 往 s 正向]：−45° 正好是 −rgt，+45° 正好是 dir
static func frame(d: Vector3, r: Vector3) -> Array:
	return [(d - r).normalized(), (d + r).normalized()]


static func eye_dir(d: Vector3, r: Vector3, i: int) -> Vector3:
	var f := frame(d, r)
	if i == 0:
		return dir_at(f[0], f[1], S_MID)
	var a := deg_to_rad(float((EYES[i] as Array)[0]))
	var el := deg_to_rad(float((EYES[i] as Array)[1]))
	return ((f[0] as Vector3) * cos(a) + (f[1] as Vector3) * sin(a)) * cos(el) + Vector3.UP * sin(el)


static func eye_r(i: int) -> float:
	return float((EYES[i] as Array)[3])


## 蓄力的时候扑到多近：远的也逼到眼前来（最后看上去都有十几度的半径）
static func lunge(i: int) -> float:
	return clampf(eye_r(i) * 4.6, 225.0, float((EYES[i] as Array)[2]))


## 第 i 只眼的光从哪打下来（Boss 判定用）：就是瞳孔那一点（三阶段按扑近以后算）
static func src_at(c: Vector3, d: Vector3, r: Vector3, i: int, rift := false) -> Vector3:
	return c + eye_dir(d, r, i) * (EYE_D - EYE_R if rift else lunge(i))


## 二阶段那道裂缝
func sky(c: Vector3, d: Vector3, r: Vector3, is_lite: bool) -> void:
	lite = is_lite
	var f := frame(d, r)
	mid = f[0]
	side = f[1]
	global_position = c
	_build(func(s: float, v: float) -> Vector3: return dir_at(mid, side, s, v) * R, 64, 16, S_HALF)
	_m.set_shader_parameter("ax_m", mid)
	_m.set_shader_parameter("ax_s", side)
	_m.set_shader_parameter("ax_u", Vector3.UP)
	_m.set_shader_parameter("eye_r", EYE_R)
	_eye_at = dir_at(mid, side, _s) * EYE_D
	_debris()


## 三阶段：第 i 只火眼
func flame(c: Vector3, d: Vector3, r: Vector3, i: int, is_lite: bool) -> void:
	lite = is_lite
	kind = 1
	idx = i
	var f := frame(d, r)
	mid = f[0]
	side = f[1]
	global_position = c
	_eye_at = eye_dir(d, r, i) * float((EYES[i] as Array)[2])
	_eye_rad = eye_r(i)
	_eye_mesh(Fx.Nv.quad2(), {"solo": true, "sd": float(i) * 1.37 + 0.2}, -21)
	_lid = 1.0
	_open = 1.0
	_roam_in = randf_range(0.4, 2.0)


## 脚底下那只：面片贴着虚空的「地」，眼在它下面朝上看
func deep(c: Vector3, d: Vector3, _r: Vector3, is_lite: bool) -> void:
	lite = is_lite
	kind = 2
	mid = Vector3.DOWN
	side = d
	global_position = c
	_eye_at = Vector3.UP * DEEP_Y
	_eye_rad = DEEP_R
	var q := PlaneMesh.new()
	q.size = Vector2(620.0, 620.0)
	_eye_mesh(q, {"plane": true, "sd": 4.1, "side": d}, -20)
	_lid = 1.0
	_open = 1.0


func _eye_mesh(mesh: Mesh, params: Dictionary, pri: int) -> void:
	_m = Fx.mat(SH_FLAME, params)
	_m.set_shader_parameter("lite", lite)
	_m.set_shader_parameter("eye_r", _eye_rad)
	_m.set_shader_parameter("come", 0.0)
	_m.render_priority = pri
	_mi = Fx.Nv.mesh_node(mesh, _m, self, 16000.0)


func _build(at: Callable, nx: int, ny: int, sh: float) -> void:
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var ids := PackedInt32Array()
	for j in ny + 1:
		for i in nx + 1:
			var u := Vector2(float(i) / float(nx), float(j) / float(ny))
			var s := (u.x - 0.5) * 2.0 * sh
			uv.append(Vector2(0.5 + s / (2.0 * S_HALF), u.y))
			vs.append(at.call(s, (0.5 - u.y) * 2.0 * V_HALF))
	for j in ny:
		for i in nx:
			var q := j * (nx + 1) + i
			ids.append_array(PackedInt32Array([q, q + 1, q + nx + 2, q, q + nx + 2, q + nx + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ids
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_m = Fx.mat(SH_RIFT, {"lite": lite, "tear": 0.0, "open": 0.0, "lid": 0.0})
	_m.render_priority = -20
	_mi = Fx.Nv.mesh_node(mesh, _m, self, 50.0)


## 薄三角晶片：三个角 + 前后各鼓一点，UV.x = 离边多远
static func _shard_mesh() -> ArrayMesh:
	var p: Array[Vector3] = [Vector3(-0.9, -0.45, 0.0), Vector3(1.0, -0.2, 0.0), Vector3(-0.15, 0.75, 0.0)]
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	for z: float in [0.16, -0.16]:
		for i in 3:
			vs.append_array([p[i], p[(i + 1) % 3], Vector3(-0.02, 0.03, z)])
			uv.append_array([Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 0.5)])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _multi(mesh: Mesh, m: ShaderMaterial, n: int, fill: Callable) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		var e: Array = fill.call(i)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(e[1])), e[0]))
		mm.set_instance_custom_data(i, e[2])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4000.0
	add_child(mi)


func _debris() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_mote = Fx.mat(SH_MOTE, {"k": 0.0})
	_mote.render_priority = -19
	_multi(Fx.Nv.quad2(), _mote, 26 if lite else 64, func(i: int) -> Array:
		# 三分之一贴着主裂缝，其余铺满整个天；大的少
		var near := i % 3 == 0
		var v := rng.randf_range(9.0, 16.0) * (1.0 if i % 6 == 0 else -1.0)
		var big := 1.0 if i % 7 == 0 else 0.0
		var sz := (rng.randf_range(8.0, 20.0) + big * 16.0) * (1.0 if near else 0.8)
		if i < 2:                                   # 两颗大的，像参考图右边那颗暗星
			return [dir_at(mid, side, 34.0 if i == 0 else -70.0, -17.0 if i == 0 else 22.0) * 590.0, 74.0 if i == 0 else 46.0, Color(0.0, 0.3 + 0.4 * float(i), 0.5, 0.0)]
		var dr := dir_at(mid, side, rng.randf_range(-78.0, 78.0), v)
		if not near:
			var a := float(i) * 2.39996 + rng.randf_range(-0.3, 0.3)
			var h := lerpf(0.10, 0.92, rng.randf())
			dr = Vector3(cos(a) * sqrt(1.0 - h * h), h, sin(a) * sqrt(1.0 - h * h))
		return [dr * rng.randf_range(500.0, 575.0), sz,
				Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if i % 5 != 3 else 0.0)])
	_shard = Fx.mat(SH_SHARD, {"k": 0.0})
	_shard.render_priority = -18
	_multi(_shard_mesh(), _shard, 34 if lite else 90, func(i: int) -> Array:
		var close := i % 6 == 0                     # 有几片飘得离场子近，有远近
		var dist := rng.randf_range(150.0, 260.0) if close else rng.randf_range(380.0, 590.0)
		var v := rng.randfn(0.0, 8.0) + (4.0 if close else 0.0)
		var sz := dist * rng.randf_range(0.009, 0.026) * (2.0 if i % 9 == 0 else 1.0)
		return [dir_at(mid, side, rng.randf_range(-76.0, 70.0), v) * dist, sz,
				Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if i % 11 == 5 else 0.0)])


func rip() -> void:
	_rip = true


var delay := -1.0                 # ≥ 0：过这么久从深处冲过来


## 火眼：delay 秒后从深处冲到自己的位置。now = 不演，直接在那
func arrive(after: float, now := false) -> void:
	delay = after
	_awake = true
	if idx == 0 and kind == 1:
		_come = 0.0
	if now:
		delay = -1.0
		_come = 1.0


## 裂缝化进异空间：裂口和里面那只眼淡掉（火眼 0 号原地接上），只留飘着的晶片
func melt(now := false) -> void:
	_melt = 1.0 if now else 0.0


## 睁眼，左右各扫一遍，再盯住人（q = 快慢：1 = 登场那样慢慢看，大的快）
func wake(q := 1.0) -> void:
	_awake = true
	_stare = false
	_scan_t = 0.0
	_scan = [[0.55 / q, 0.0, 10.0], [1.40 / q, -40.0, 3.0], [2.35 / q, 40.0, -2.0], [2.75 / q, 16.0, 5.0]]
	_roam_in = 3.0


## 盯住，变红，dur 秒后开火
func gaze(dur: float) -> void:
	_awake = true
	_rip = true
	_gz_t = 0.0
	_gz_len = maxf(dur, 0.1)
	_scan_t = 0.0
	_scan.clear()
	if dur > 3.0:
		_scan = [[0.25, 0.0, 0.0], [0.75, -36.0, 0.0], [1.30, 34.0, 0.0]]


## 只盯着（别的眼在开火的时候，剩下的都一起看你）
func stare(on := true) -> void:
	_stare = on
	if on:
		_scan.clear()


func calm() -> void:
	_stare = false
	if _gz_t >= 0.0 and _gz_t < _gz_len:
		_gz_t = -1.0


func fire() -> void:
	_fire = 1.0


func shut() -> void:
	_shut = true
	_gz_t = -1.0


## 瞳孔现在在哪（光从这打出来）
func pupil_pos() -> Vector3:
	return eye_pos() + _look * (_eye_rad if kind == 0 else 0.0)


func eye_pos() -> Vector3:
	if kind == 0:
		return global_position + _eye_at
	if kind == 2:
		return global_position + _eye_at + Vector3.DOWN * 420.0 * pow(1.0 - _come, 3.0)
	var at := _eye_at.normalized() * lerpf(_eye_at.length(), lunge(idx), smoothstep(0.0, 1.0, _lunge))
	if idx == 0:                      # 从裂缝里那个位置往前逼近
		return global_position + at.normalized() * lerpf(EYE_D, at.length(), smoothstep(0.0, 1.0, _come))
	# 慢慢地浮：越近的看着动得越多
	var bob := Vector3(cos(_t * 0.23 + float(idx) * 2.1), sin(_t * 0.31 + float(idx) * 1.7), sin(_t * 0.19 + float(idx))) * _eye_rad * 0.045
	return global_position + (at + bob * _come * (1.0 - _lunge)) * lerpf(6.0, 1.0, 1.0 - pow(1.0 - _come, 3.0))


func tick(dt: float, pp: Vector3) -> void:
	_t += dt
	if kind > 0:
		if _shut:
			_come = move_toward(_come, 0.0, dt * 1.1)
			if _come <= 0.0:
				queue_free()
				return
		elif delay >= 0.0:
			delay -= dt
		else:
			_come = move_toward(_come, 1.0, dt / (2.2 if idx == 0 and kind == 1 else 1.1))
	elif _shut:
		_lid = move_toward(_lid, 0.0, dt * 3.2)
		_open = move_toward(_open, 0.0, dt * (1.5 if _lid < 0.3 else 0.2))
		if _open < 0.12:
			_tear = move_toward(_tear, 0.0, dt * 1.6)
		if _tear <= 0.0:
			queue_free()
			return
	elif _rip:
		_tear = move_toward(_tear, 1.0, dt * 1.1)
		if _tear > 0.72:
			_open = move_toward(_open, 1.0, dt * 0.95)
	if kind == 1:
		_dimk = lerpf(_dimk, 1.0 if _stare else 0.0, 1.0 - exp(-dt * 4.0))
		_lunge = move_toward(_lunge, 1.0, dt * 1.7) if _gz_t >= 0.0 or _fire > 0.0 else move_toward(_lunge, 0.0, dt * 0.8)
	if _melt >= 0.0:
		_melt = move_toward(_melt, 1.0, dt / 0.7)
		_mi.visible = _melt < 1.0
	if _awake and not _shut:
		_lid = move_toward(_lid, 1.0, dt * 2.1)
	# 裂口在眼睛那一段鼓开；眨眼时跟着收一点
	var bg := (1.0 if _awake else 0.35) * (0.0 if _shut else 1.0)
	_bulge = lerpf(_bulge, bg, 1.0 - exp(-dt * 5.0))
	# 看哪：扫视是猛地甩过去、停住，不是匀速转
	var ep := eye_pos()
	var to_p := (pp - ep).normalized()
	var yaw_to := 0.0
	var pit_to := 0.0
	_scan_t += dt
	while not _scan.is_empty() and _scan_t > float((_scan[0] as Array)[0]):
		_scan.remove_at(0)
	var busy := _stare or _gz_t >= 0.0
	if _awake and not _shut and not busy and _scan.is_empty():
		# 没事的时候：盯你一会儿，猛地甩去左边、右边看一眼，再回来
		_roam_in -= dt
		if _roam_in <= 0.0:
			_roam_in = randf_range(1.6, 3.6)
			_scan_t = 0.0
			var sg := 1.0 if randf() < 0.5 else -1.0
			_scan = [[randf_range(0.7, 1.2), 38.0 * sg, randf_range(-6.0, 8.0)], [randf_range(1.7, 2.4), -36.0 * sg, randf_range(-6.0, 8.0)]]
	_blink_in -= dt
	if _blink_in <= 0.0 and not busy:
		_blink_in = randf_range(2.5, 7.0)
		_blink = 1.0
	_blink = move_toward(_blink, 0.0, dt * 4.0)
	var lock := _scan.is_empty() and _awake
	if not _scan.is_empty():
		yaw_to = float((_scan[0] as Array)[1])
		pit_to = float((_scan[0] as Array)[2])
	_jit_in -= dt
	if _jit_in <= 0.0:
		_jit_in = randf_range(0.12, 0.5)
		_jit = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * (1.6 if not lock else 0.7)
	_yaw = lerpf(_yaw, yaw_to + _jit.x, 1.0 - exp(-dt * 13.0))
	_pit = lerpf(_pit, pit_to + _jit.y, 1.0 - exp(-dt * 13.0))
	# 盯人的时候把人的左右位移放大，远远的也看得出它跟着你转
	var base := (global_position - ep).normalized()
	var look := (base + (to_p - base) * (2.6 if kind == 0 else 1.0)).normalized()
	var turn := 1.0 if kind == 0 else 0.85
	var up := side.cross(mid).normalized() if kind == 2 else Vector3.UP
	if absf(look.dot(up)) > 0.95:
		up = Vector3.FORWARD
	look = look.rotated(up, deg_to_rad(_yaw * turn)).normalized()
	look = look.rotated(up.cross(look).normalized(), deg_to_rad(-_pit)).normalized()
	_look = look
	# 盯住：瞳孔一缩；蓄力：变红、缝里亮
	var u := 0.0
	if _gz_t >= 0.0:
		_gz_t += dt
		u = _gz_t / _gz_len
		if u > 1.0 + 1.2 / _gz_len:
			_gz_t = -1.0
	_rage = lerpf(_rage, smoothstep(0.36, 0.62, u) if _gz_t >= 0.0 else 0.0, 1.0 - exp(-dt * 5.0))
	var ch := smoothstep(0.58, 1.0, u) if _gz_t >= 0.0 else 0.0
	_fire = move_toward(_fire, 0.0, dt * 0.85)
	_charge = lerpf(_charge, maxf(ch, _fire), 1.0 - exp(-dt * 14.0))
	_pupil = lerpf(_pupil, (0.085 if busy and lock else (0.14 if lock else 0.21)) + 0.16 * _fire, 1.0 - exp(-dt * 9.0))
	_m.set_shader_parameter("t", _t)
	if kind > 0:
		_m.set_shader_parameter("come", _come)
		_m.set_shader_parameter("rage", _rage)
		_m.set_shader_parameter("charge", _charge)
		_m.set_shader_parameter("pupil", _pupil)
		_m.set_shader_parameter("open", smoothstep(0.0 if idx == 0 and kind == 1 else 0.30, 0.34 if idx == 0 and kind == 1 else 1.0, _come) * (1.0 - 0.94 * sin(_blink * PI)))
		_m.set_shader_parameter("dimk", _dimk)
		_m.set_shader_parameter("eye_c", ep)
		_m.set_shader_parameter("look", look)
		if kind == 1:
			_mi.global_position = ep          # 只为前后排序：近的后画
		return
	_m.set_shader_parameter("fade", 1.0 - maxf(_melt, 0.0))
	_m.set_shader_parameter("tear", _tear)
	_m.set_shader_parameter("open", _open * _open * (3.0 - 2.0 * _open))
	_m.set_shader_parameter("eye_s", _s)
	_m.set_shader_parameter("bulge", _bulge * (1.0 - 0.25 * sin(_blink * PI)))
	_m.set_shader_parameter("lid", smoothstep(0.0, 1.0, _lid) * (1.0 - 0.9 * sin(_blink * PI)))
	_m.set_shader_parameter("rage", _rage)
	_m.set_shader_parameter("charge", _charge)
	_m.set_shader_parameter("pupil", _pupil)
	_m.set_shader_parameter("power", 1.0 + 0.3 * _fire)
	_m.set_shader_parameter("eye_c", ep)
	_m.set_shader_parameter("look", look)
	if _mote != null:
		_mote.set_shader_parameter("t", _t)
		_crowd = move_toward(_crowd, crowd if _open > 0.5 and _melt < 0.0 else 0.0, dt * (0.7 if _melt < 0.0 else 2.0))
		_mote.set_shader_parameter("k", _crowd)
		_mote.set_shader_parameter("rage", crowd_rage)
		_mote.set_shader_parameter("look_w", pp)
		_shard.set_shader_parameter("t", _t)
		_shard.set_shader_parameter("k", smoothstep(0.0, 0.3, _open) if not _shut else _open)
		_shard.set_shader_parameter("out_k", clampf(_open * 1.2, 0.0, 1.0) if not _shut else 1.0)
		_shard.set_shader_parameter("hub", global_position + dir_at(mid, side, S_MID) * R)
