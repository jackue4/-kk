extends Node3D
## 一剑开天门 · 场景被打坏的样子（2026-12-14 第七版）。负责人原话：「觉醒大招没有场景破坏，要大面积，大破坏」。
## 真的把楼 / 台面打坏是技能脚本调 Destruct 做的（kit_canghong3.gd 的 _gate_hit / _gate_burst）；这里管的是「地」——
## 多数关卡的地面是整张网格、挖不了，所以地被劈开、炸翻的样子自己画，所有关卡都有：
##   cleave()   劈到底的那一下：那一线两边的地往两侧翻起来（两排大石板，从脚下一路翻到剑尖外面），地上留一道焦黑的口子
##   erupt(ctr) 地爆天星：落点四周一圈圈石板往外翻（越靠里越大越陡），一批大块被掀上天、悬在火柱四周，另一批往外飞；地上一大圈龟裂的焦痕
## 石块一张 MultiMesh 一次画完，动作全在顶点着色器里（shaders/cg_ruin.gdshader），CPU 只在放出来的那一下写一次；焦痕是地上一张面片
## （shaders/cg_ruin_scar.gdshader）。演出散了以后再留一秒多，整片沉回地里（破坏的碎块不常驻 —— 负责人 2026-11-25 的话，见 destruct_fx.gd）。
## 自己挂在特效根下、自己计时、自己释放：大招那边（cg_oath.gd）提前收掉也不影响它收尾。
## 故意不写 class_name：用 preload 引用。

const ROCK_SH := preload("res://shaders/cg_ruin.gdshader")
const SCAR_SH := preload("res://shaders/cg_ruin_scar.gdshader")

const CAP := 236              # 石块最多几块（桌面档；手机档放得少，用不满）
const SCAR_R := 50.0          # 焦痕那张面片的半边长（米）
const LINE_W := 5.5           # 劈开的那一线，焦痕两边各多宽
const DISC_R := 32.0          # 炸翻的那一大圈多大
const STAY_CUT := 2.6         # 只劈了、没等到地爆天星（放招的人被打断）：留这么久
const STAY := 3.2             # 地爆天星之后留这么久再沉回去
const SINK := 1.3             # 沉回去用多久（含各块错开的时间）
const SKIP_R := 4.2           # 放招的人脚边这么大一圈不翻石板（别把人埋在里面）
const STEP_MAX := 3.5         # 这一处的地面比劈到的地面高 / 低出这么多：不摆（楼里面、崖边）

var g0 := Vector3.ZERO        # 放招的人脚下（地面上）
var fwd := Vector3.FORWARD
var far := 42.0               # 那一线劈到多远
var floor_fn := Callable()    # func(p: Vector3) -> 这一点的地面多高；没有就全按 g0 那么高
var who := Vector3.INF        # 放招的人在哪

var _side := Vector3.RIGHT
var _t := 0.0
var _n := 0
var _mm: MultiMesh
var _mat: ShaderMaterial
var _scar: MeshInstance3D
var _smat: ShaderMaterial
var _line_t := -1.0
var _disc_t := -1.0
var _out_t := -1.0
var _disc_x := 0.0
var _dusk := 0.0
var _dusk_fr := -10

static var _shard: ArrayMesh = null
static var _flat: ArrayMesh = null


static func make(at: Vector3, dir: Vector3, reach: float, ffn: Callable, caster: Vector3) -> Node3D:
	var n: Node3D = (load("res://scripts/heroes/cg_ruin.gd") as GDScript).new()
	n.set("g0", at)
	var f := Vector3(dir.x, 0.0, dir.z)
	n.set("fwd", f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD)
	n.set("far", reach)
	n.set("floor_fn", ffn)
	n.set("who", caster)
	return n


## 一块有棱有角的石头：五边的底、收小并且歪到一边的斜顶（y 0 ~ 1，x / z ±0.5）。每个面自己的法线 —— 赛璐璐的硬棱
static func shard_mesh() -> ArrayMesh:
	if _shard != null:
		return _shard
	var br := [0.5, 0.42, 0.48, 0.38, 0.46]
	var ba := [0.1, 1.42, 2.6, 3.75, 5.1]
	var tr := [0.3, 0.2, 0.26, 0.16, 0.24]
	var ty := [1.0, 0.82, 0.7, 0.78, 0.92]
	var top_off := Vector3(0.1, 0.0, -0.06)
	var b: Array[Vector3] = []
	var tp: Array[Vector3] = []
	for i in 5:
		b.append(Vector3(cos(float(ba[i])) * float(br[i]), 0.0, sin(float(ba[i])) * float(br[i])))
		tp.append(Vector3(cos(float(ba[i]) + 0.25) * float(tr[i]), float(ty[i]), sin(float(ba[i]) + 0.25) * float(tr[i])) + top_off)
	var mid := Vector3(0.03, 0.45, -0.02)
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var tris: Array = []
	var tc := Vector3.ZERO
	for p: Vector3 in tp:
		tc += p / 5.0
	for i in 5:
		var j := (i + 1) % 5
		tris.append([b[i], b[j], tp[j]])
		tris.append([b[i], tp[j], tp[i]])
		tris.append([tp[i], tp[j], tc])
		tris.append([b[j], b[i], Vector3.ZERO])
	for tri: Array in tris:
		var a: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		var nrm := (p2 - a).cross(p1 - a).normalized()      # 顺时针是正面
		if nrm.dot((a + p1 + p2) / 3.0 - mid) < 0.0:
			var sw := p1
			p1 = p2
			p2 = sw
			nrm = -nrm
		for p: Vector3 in [a, p1, p2]:
			vs.append(p)
			ns.append(nrm)
			uv.append(Vector2(0.5, p.y))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	_shard = ArrayMesh.new()
	_shard.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _shard


static func _flat_quad() -> ArrayMesh:
	if _flat == null:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_flat = ArrayMesh.new()
		_flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _flat


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_side = fwd.cross(Vector3.UP).normalized()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = shard_mesh()
	_mm.instance_count = CAP
	_mm.visible_instance_count = 0
	_mat = ShaderMaterial.new()
	_mat.shader = ROCK_SH
	_mat.render_priority = -9         # 压暗天色的那层（-30）之后、地上的赤光和各种光之前
	_mat.set_shader_parameter("hot_at", g0 + fwd * far * 0.5)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(g0 - Vector3(130.0, 20.0, 130.0), Vector3(260.0, 120.0, 260.0))
	add_child(mi)
	_smat = ShaderMaterial.new()
	_smat.shader = SCAR_SH
	_smat.render_priority = -10
	_smat.set_shader_parameter("size", SCAR_R)
	_smat.set_shader_parameter("seed", randf())
	_smat.set_shader_parameter("line_a", 1.5 - far * 0.5)
	_smat.set_shader_parameter("line_b", far * 0.5 + 5.0)
	_smat.set_shader_parameter("line_w", LINE_W)
	_smat.set_shader_parameter("disc_r", DISC_R)
	_smat.set_shader_parameter("alpha", 0.0)
	_scar = MeshInstance3D.new()
	_scar.mesh = _flat_quad()
	_scar.material_override = _smat
	_scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scar.extra_cull_margin = SCAR_R
	_scar.visible = false
	add_child(_scar)
	_scar.global_transform = Transform3D(Basis(fwd * SCAR_R, Vector3.UP, _side * SCAR_R), g0 + fwd * far * 0.5 + Vector3.UP * 0.18)


## 巨剑那边每帧给：天现在被压暗了几成（石头跟着换成夜里那套颜色）。不再给了就自己退回白天
func set_dusk(v: float) -> void:
	_dusk = clampf(v, 0.0, 1.0)
	_dusk_fr = Engine.get_process_frames()


func _floor(p: Vector3) -> float:
	if floor_fn.is_valid():
		return float(floor_fn.call(p))
	return g0.y


func _put(xf: Transform3D, kind: float, t0: float, p1: float, p2: float, off: Vector3) -> void:
	if _n >= CAP:
		return
	_mm.set_instance_transform(_n, xf)
	_mm.set_instance_custom_data(_n, Color(t0, kind, p1, p2))
	_mm.set_instance_color(_n, Color(off.x, off.y, off.z, randf()))
	_n += 1
	_mm.visible_instance_count = _n


## 一块翻起来的石板：立在 pos，往 out 那边歪 tilt 弧度；w 宽、h 高、th 厚；t0 哪一刻顶出来。地面对不上 / 在人脚边的不摆
func _slab(pos: Vector3, out: Vector3, tilt: float, w: float, h: float, th: float, t0: float) -> void:
	if who != Vector3.INF and Vector2(pos.x - who.x, pos.z - who.z).length() < SKIP_R:
		return
	var fy := _floor(pos)
	if absf(fy - g0.y) > STEP_MAX:
		return
	var up := (Vector3.UP * cos(tilt) + out * sin(tilt)).normalized()
	var tg := out.cross(Vector3.UP).normalized().rotated(Vector3.UP, randf_range(-0.35, 0.35))
	tg = (tg - up * tg.dot(up)).normalized()
	var b := Basis(tg * w, up * h, tg.cross(up).normalized() * th)
	_put(Transform3D(b, Vector3(pos.x, fy - 0.25 - 0.12 * h, pos.z)), 0.0, t0, randf_range(0.12, 0.2), 0.0, Vector3.ZERO)


## 劈到底的那一下：那一线两边的地往两侧翻起来
func cleave() -> void:
	if _line_t >= 0.0:
		return
	_line_t = _t
	_out_t = _t + STAY_CUT
	_scar.visible = true
	var lite := Vfx.lite
	var span := far + 5.0
	for s: float in [-1.0, 1.0]:
		# 贴着口子的一排：大、陡
		var x := 2.6 + randf() * 1.2
		while x < span:
			var f := x / span
			var big := 1.0 + 0.85 * sin(f * PI)
			var w := randf_range(2.0, 3.6) * (0.9 + 0.25 * big)
			var h := randf_range(3.0, 5.6) * big
			var out := (_side * s + fwd * randf_range(-0.15, 0.55)).normalized()
			_slab(g0 + fwd * x + _side * s * (randf_range(1.3, 2.4) + 0.12 * h), out, randf_range(0.4, 0.95), w, h, randf_range(0.8, 1.4), _t + f * 0.14 + randf() * 0.03)
			x += w * randf_range(0.7, 1.0) * (1.7 if lite else 1.0)
		if lite:
			continue
		# 外面一排：小、快躺平了
		x = 4.0 + randf() * 2.0
		while x < span - 2.0:
			var f2 := x / span
			var h2 := randf_range(1.3, 2.6) * (1.0 + 0.4 * sin(f2 * PI))
			var out2 := (_side * s + fwd * randf_range(-0.3, 0.6)).normalized()
			_slab(g0 + fwd * x + _side * s * randf_range(4.6, 7.4), out2, randf_range(0.85, 1.25), h2 * randf_range(0.7, 1.1), h2, randf_range(0.6, 1.0), _t + f2 * 0.14 + 0.05 + randf() * 0.04)
			x += randf_range(2.6, 4.4)
	for i in (2 if lite else 4):
		var dp := g0 + fwd * span * (float(i) + 0.5) / (2.0 if lite else 4.0)
		Vfx.dust(Vector3(dp.x, _floor(dp) + 0.3, dp.z), 6 if lite else 10, 9.0, 2.6)


## 地爆天星：落点四周的地一圈圈往外翻，大块被掀上天、往外飞
## petal（第十二版，只有开天门用）：最里面两圈矮下去、往外躺，像托着光柱的一圈花瓣（照图二），不然光柱张开的根全被挡住；
## 悬着的大块也小一点、让开正中。别的招（sn_fin.gd）不传，还是原来的样子
func erupt(ctr: Vector3, petal := false) -> void:
	if _disc_t >= 0.0:
		return
	if _line_t < 0.0:
		_line_t = _t
	_disc_t = _t
	_out_t = _t + STAY
	_disc_x = (ctr - (g0 + fwd * far * 0.5)).dot(fwd)
	_scar.visible = true
	_mat.set_shader_parameter("hot_at", ctr)
	var lite := Vfx.lite
	var k := 0.55 if lite else 1.0
	# [离落点多远, 几块, 最矮, 最高, 最陡, 最平]：越靠里越大越陡
	var in0: Array = [10.5, 9, 3.0, 5.0, 0.7, 1.0] if petal else [6.5, 7, 8.0, 13.0, 0.2, 0.45]
	var in1: Array = [14.5, 12, 4.0, 6.5, 0.6, 0.95] if petal else [12.0, 11, 7.0, 11.5, 0.3, 0.6]
	for ring: Array in [in0, in1, [18.0, 15, 5.5, 9.5, 0.45, 0.8], [24.5, 18, 4.0, 7.5, 0.6, 1.0], [31.0, 20, 2.8, 5.5, 0.75, 1.15]]:
		var r: float = ring[0]
		var n := int(round(float(ring[1]) * k))
		var a0 := randf() * TAU
		for i in n:
			var a := a0 + TAU * (float(i) + randf_range(-0.3, 0.3)) / float(n)
			var out := fwd * cos(a) + _side * sin(a)
			var rr := r + randf_range(-1.8, 1.8)
			var h := randf_range(float(ring[2]), float(ring[3]))
			_slab(ctr + out * rr, out, randf_range(float(ring[4]), float(ring[5])), h * randf_range(0.42, 0.72), h, randf_range(0.9, 1.6), _t + rr / 31.0 * 0.22 + randf() * 0.04)
	# 被掀上天的大块：悬在火柱四周（地爆天星）
	for i in (12 if lite else 24):
		var a2 := randf() * TAU
		var out2 := fwd * cos(a2) + _side * sin(a2)
		var r2 := randf_range(12.0, 26.0) if petal else randf_range(7.0, 23.0)
		var s2 := randf_range(1.4, 3.8) if petal else randf_range(2.0, 5.5)
		var b2 := Basis(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU) * Basis.from_scale(Vector3(s2, s2 * randf_range(0.6, 1.0), s2 * randf_range(0.7, 1.1)))
		var p2 := ctr + out2 * r2
		_put(Transform3D(b2, Vector3(p2.x, g0.y + 0.5, p2.z)), 1.0, _t + randf() * 0.22, randf_range(1.5, 3.2), randf_range(-0.7, 0.7),
				out2 * randf_range(-2.0, 7.0) + Vector3.UP * randf_range(8.0, 42.0))
	# 往外飞的
	for i in (14 if lite else 30):
		var a3 := randf() * TAU
		var out3 := fwd * cos(a3) + _side * sin(a3)
		var s3 := randf_range(0.8, 2.4)
		var b3 := Basis(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU) * Basis.from_scale(Vector3(s3, s3 * randf_range(0.6, 1.0), s3))
		var p3 := ctr + out3 * randf_range(1.0, 10.0)
		var d3 := randf_range(14.0, 46.0)
		_put(Transform3D(b3, Vector3(p3.x, g0.y + 0.3, p3.z)), 2.0, _t + randf() * 0.08, randf_range(0.9, 1.7), randf_range(2.0, 6.0) * (1.0 if randf() < 0.5 else -1.0),
				Vector3(out3.x * d3, randf_range(8.0, 26.0), out3.z * d3))
	for i in (3 if lite else 7):
		var a4 := TAU * (float(i) + randf() * 0.5) / (3.0 if lite else 7.0)
		var dp := ctr + (fwd * cos(a4) + _side * sin(a4)) * randf_range(12.0, 24.0)
		Vfx.dust(Vector3(dp.x, _floor(dp) + 0.3, dp.z), 6 if lite else 12, 11.0, 3.4)


func _process(dt: float) -> void:
	_t += dt
	if Engine.get_process_frames() - _dusk_fr > 2:
		_dusk = move_toward(_dusk, 0.0, dt * 2.5)
	var heat := 0.0
	if _line_t >= 0.0:
		heat = lerpf(1.0, 0.4, smoothstep(0.15, 0.55, _t - _line_t))
	if _disc_t >= 0.0:
		heat = maxf(heat * (1.0 - smoothstep(0.0, 0.2, _t - _disc_t)), 1.0 - smoothstep(0.8, 2.6, _t - _disc_t))
	elif _line_t >= 0.0:
		heat *= 1.0 - smoothstep(STAY_CUT - 1.2, STAY_CUT, _t - _line_t)
	_mat.set_shader_parameter("now", _t)
	_mat.set_shader_parameter("heat", heat)
	_mat.set_shader_parameter("dusk", _dusk)
	_mat.set_shader_parameter("t_out", _out_t if _out_t >= 0.0 else 1.0e6)
	if _scar.visible:
		_smat.set_shader_parameter("line_k", smoothstep(0.0, 0.16, _t - _line_t) if _line_t >= 0.0 else 0.0)
		_smat.set_shader_parameter("disc_x", _disc_x)
		_smat.set_shader_parameter("disc_k", 1.0 - pow(1.0 - clampf((_t - _disc_t) / 0.3, 0.0, 1.0), 2.0) if _disc_t >= 0.0 else 0.0)
		_smat.set_shader_parameter("heat", heat)
		_smat.set_shader_parameter("dusk", _dusk)
		_smat.set_shader_parameter("alpha", 1.0 - smoothstep(0.0, SINK, _t - _out_t) if _out_t >= 0.0 else 1.0)
	if (_out_t >= 0.0 and _t > _out_t + SINK + 0.1) or (_out_t < 0.0 and _t > 1.0):
		queue_free()


## 载入时预热：石块（MultiMesh 的那个变体）和焦痕各摆一份
static func warm_nodes() -> Array:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = shard_mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.2), Vector3.ZERO))
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.1, 0.0))
	mm.set_instance_color(0, Color(0.0, 0.0, 0.0, 0.5))
	var m := ShaderMaterial.new()
	m.shader = ROCK_SH
	m.set_shader_parameter("now", 1.0)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = SCAR_SH
	sm.set_shader_parameter("size", 1.0)
	sm.set_shader_parameter("line_k", 1.0)
	sm.set_shader_parameter("line_a", -0.5)
	sm.set_shader_parameter("line_b", 0.5)
	sm.set_shader_parameter("line_w", 0.5)
	var si := MeshInstance3D.new()
	si.mesh = _flat_quad()
	si.material_override = sm
	si.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	si.scale = Vector3.ONE * 0.3
	return [mi, si]
