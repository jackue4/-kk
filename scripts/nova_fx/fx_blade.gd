extends RefCounted
## 手机合批的第二批画件（黑鲨 4S 一轮，2026-12-25）：剑武器的刀光拖尾、光带、新月、针芒、飞剑，和两种空间波动圈。
## 原来放一个就建一个节点、一份材质、一条补间，一段剑武器普攻二十到五十个；百人放技能时大半的开招时间和绘制次数都在这儿。
## 这里一种画件全场一池（nova_fx/fx_batch.gd），放一个只写一格，之后怎么扫、怎么转、怎么散全在着色器里按出生时刻算，曲线照抄原来的补间。
## 片元一个字没动，画出来是同一个样子。每个入口返回 false = 这台机器不合批或池子建不了，调用方走原来的画法。
## 调用方：heroes/cg_fx.gd、heroes/cg_m1_fx.gd、heroes/cg_m1.gd（飞剑）、vfx.gd 的 space_ring。故意不写 class_name。

const Batch := preload("res://scripts/nova_fx/fx_batch.gd")

const TRAIL := preload("res://shaders/cg_trail.gdshader")
const WAVE := preload("res://shaders/blade_wave.gdshader")
const NEEDLE := preload("res://shaders/needle_burst.gdshader")
const SWORD := preload("res://shaders/cg_sword.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const FLAT_WARP := preload("res://shaders/space_wave.gdshader")
const FACE_WARP := preload("res://shaders/aura_warp.gdshader")

const V4 := "vec4"
const F := "float*"
const NEEDLES := 16          # 一把针最多几根（手机档的调用点最多就是 16）
const SEGS := 48             # 一弯刀光分几段

static var _pools := {}      # 名字 → 池子节点。节点跟着特效根走，换关一起没
static var _gen := 0         # 飞剑池换过几次。旧池子里的剑晚一步才来还，不能还到新池子头上
static var _dress := {}      # 飞剑的号 → 三色（压好的）


# ---------- 池子 ----------

static func _pool(key: String) -> Batch:
	if not Batch.on():
		return null
	var had: Variant = _pools.get(key)
	var root := Vfx.root
	if not is_instance_valid(root) or not root.is_inside_tree() or root.is_queued_for_deletion():
		return null
	if Batch.keep(had, root):
		return had as Batch
	var sh: Shader = null
	var mesh: Mesh = null
	var n := 128
	var own := 32
	var order := 0.0
	var prio := 0
	var fixed := {}
	match key:
		"trail":
			sh = Batch.weave(TRAIL, {"col_hot": V4, "col_light": V4, "col_body": V4, "col_deep": V4, "age": F, "sweep": F, "thick": F, "arc_len": F,
					"seed": F, "halo": F, "threads": F, "linger": F, "sym": F, "mirror": F}, TRAIL_VERT)
			mesh = _strip([1.0, 0.86, 0.0])
			n = 192
			own = 64
		"wave":
			sh = Batch.weave(WAVE, {"col_edge": V4, "col_body": V4, "col_dark": V4, "age": F, "flow": F, "seed": F, "ink": F}, WAVE_VERT)
			mesh = _strip([1.0, 0.0, 0.88, 0.1, 0.1])
			n = 192      # 飞出去的剑气一道占将近一秒
			own = 48
			order = 0.1
		"needle0", "needle1", "needle2", "needle3":
			sh = Batch.weave(NEEDLE, {"col_hot": V4, "col_body": V4, "col_dark": V4}, NEEDLE_VERT)
			mesh = _burst(int(key.right(1)))
			n = 192 if key == "needle3" else 96
			own = 48 if key == "needle3" else 24
			order = 0.2
		"sword":
			sh = Batch.weave(SWORD, {"col_core": V4, "col_body": V4, "col_rim": V4, "alpha": F, "hot": F, "tail": F}, SWORD_VERT)
			mesh = _blade()
			n = 256
			own = 0
			order = 0.3
		"tear":
			sh = Batch.weave(TEAR, {"age": F, "seed": F}, TEAR_VERT)
			mesh = QuadMesh.new()
			n = 48
			own = 12
			order = -0.1
			fixed = {"alpha": 0.92}
		"flat_warp":
			sh = Batch.weave(FLAT_WARP, {"tint": "vec3", "power": F, "pulse": F}, WARP_VERT)
			mesh = QuadMesh.new()
			prio = -90      # 抢在别的半透明特效之前画，不盖住它们
			fixed = {"calm": 0.5, "flow_dir": 1.0, "front_k": 1.0, "hole": 0.02, "from": 0.15, "bend": 1.0, "stay": 0.55}
		"face_warp":
			sh = Batch.weave(FACE_WARP, {"tint": "vec3", "power": F, "pulse": F}, WARP_VERT)
			mesh = QuadMesh.new()
			n = 192
			own = 48
			prio = -90
			fixed = {"gap": 0.0, "calm": 0.3, "from": 0.0, "bend": 0.0, "stay": 0.6}
	if sh == null or mesh == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = prio
	for k: String in fixed:
		m.set_shader_parameter(k, fixed[k])
	var p := Batch.make(root, mesh, m, n, own, Batch.TWEEN, Batch.LAST + order) as Batch
	_pools[key] = p
	if key == "sword":
		_gen += 1
		_dress.clear()
	return p


## 颜色压进一个数（每色 8 位），着色器里 fx_rgb 拆开。只能放进变换那 12 个数，颜色和自定义那 8 个是半精度，装不下
static func rgb(c: Color) -> float:
	return float((clampi(roundi(c.r * 255.0), 0, 255) << 16) | (clampi(roundi(c.g * 255.0), 0, 255) << 8) | clampi(roundi(c.b * 255.0), 0, 255))


static func turn_of(b: Basis) -> Vector3:
	var q := b.get_rotation_quaternion()
	return Vector3(q.x, q.y, q.z) if q.w >= 0.0 else Vector3(-q.x, -q.y, -q.z)


static func _six(v: float, top: float) -> int:
	return clampi(roundi(v / top * 63.0), 0, 63)


# ---------- 入口 ----------

## 一条刀光拖尾，参数同 cg_m1_fx._arc。dist = 往鼓出去的那边飞多远
static func arc(b: Basis, center: Vector3, radius: float, span: int, p: Array, dur: float, o: Dictionary, dist := 0.0) -> bool:
	if o.has("alpha"):
		return false
	var pool := _pool("trail")
	if pool == null:
		return false
	var tilt := float(o.get("tilt", 0.12))
	var delay := float(o.get("delay", 0.0))
	var form := (_six(float(o.get("thick", 0.85)), 1.0) << 18) | (_six(float(o.get("sweep", 0.3)), 1.0) << 12) | (_six(float(o.get("linger", 1.0)), 2.0) << 6) \
			| _six(float(o.get("halo", 0.55)), 1.0)
	var flags := clampi(span / 2, 0, 255) + (256 if float(o.get("threads", 1.0)) > 0.0 else 0) + (512 if float(o.get("sym", 0.0)) > 0.5 else 0)
	pool.put(center, Basis(turn_of(b), Vector3(pool.now + delay, rgb(p[0]), rgb(p[1])), Vector3(rgb(p[2]), rgb(p[3]), float(form))),
			Color(dur, radius, tilt if absf(tilt) > 0.02 else 0.02, float(o.get("spin", 0.1))), Color(float(o.get("grow", 0.05)), dist, randf() * 10.0, float(flags)), dur + delay)
	return true


## 一条直的光带，参数同 cg_m1_fx.beam 里摆好的那块面片：axis 走向、l 全长、side 横向、half 半宽
static func beam(mid: Vector3, axis: Vector3, l: float, side: Vector3, half: float, cols: Array, dur: float) -> bool:
	var pool := _pool("trail")
	if pool == null:
		return false
	var form := (63 << 18) | (_six(0.2, 1.0) << 12) | (_six(0.8, 2.0) << 6)
	pool.put(mid, Basis(turn_of(Basis(axis, side, axis.cross(side))), Vector3(pool.now, rgb(cols[0]), rgb((cols[0] as Color).lerp(cols[1], 0.4))),
			Vector3(rgb(cols[1]), rgb(cols[2]), float(form))), Color(dur, l, half, 0.0), Color(0.0, 0.0, randf() * 10.0, 1024.0), dur)
	return true


## 一弯新月，参数同 cg_fx.slash（kind 0）和 fly_arc（kind 1，往前飞 dist 米）
static func wave(b: Basis, center: Vector3, radius: float, span: int, kind: int, p: Array, dur: float, dist := 0.0) -> bool:
	var pool := _pool("wave")
	if pool == null:
		return false
	pool.put(center, Basis(turn_of(b), Vector3(pool.now, rgb(p[0]), rgb(p[1])), Vector3(rgb(p[2]), dur, radius)),
			Color(float(clampi(span / 2, 0, 255) + 256 * kind), 3.0 if kind == 0 else 5.0, dist, 1.0), Color(randf() * 10.0, 0.6, 0.0, 0.0), dur)
	return true


## 一路飞出去的一弯新月（cg_wave.gd 的剑气）：每秒 speed 米、飞 reach 米，飞到头时大 far 倍，再用 fade 秒散掉
static func flight(b: Basis, from: Vector3, radius: float, p: Array, ink: float, flow: float, speed: float, reach: float, far: float, fade: float) -> bool:
	var pool := _pool("wave")
	if pool == null:
		return false
	var dur := reach / speed
	pool.put(from, Basis(turn_of(b), Vector3(pool.now, rgb(p[0]), rgb(p[1])), Vector3(rgb(p[2]), dur, radius)),
			Color(65.0 + 512.0, flow, speed, far), Color(randf() * 10.0, ink, reach, fade), dur + fade)
	return true


## 一把针，参数同 cg_fx.needles。p = [芯, 针色, 深色]
static func needles(pos: Vector3, axis: Vector3, kind: int, n: int, p: Array, reach: float, width: float, dur: float) -> bool:
	if n > NEEDLES:
		return false
	var pool := _pool("needle%d" % clampi(kind, 0, 3))
	if pool == null:
		return false
	var y := axis.normalized() if axis.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT
	var x := ref.cross(y).normalized().rotated(y, randf() * TAU)
	var body: Color = p[1]
	var dark: Color = p[2]
	pool.put(pos, Basis(x, y, Vector3(reach, dur, pool.now)), Color(body.r, body.g, body.b, width), Color(_rgb_half(dark), _rgb_half(p[0]), float(n), 0.0), dur)
	return true


## 每色 3 位多一点压进半精度：深色和白芯本来就只有几种，差一两级看不出来
static func _rgb_half(c: Color) -> float:
	return float(clampi(roundi(c.r * 11.0), 0, 11) * 144 + clampi(roundi(c.g * 11.0), 0, 11) * 12 + clampi(roundi(c.b * 11.0), 0, 11))


## 一片破空的气浪圈，参数同 cg_fx.tear
static func tear(pos: Vector3, b: Basis, turn: float, r0: float, r1: float, dur: float) -> bool:
	var pool := _pool("tear")
	if pool == null:
		return false
	pool.put(pos, Basis(turn_of(b), Vector3(pool.now, dur, randf() * 20.0), Vector3(r0, r1, turn)), Color.WHITE, Color(0, 0, 0, 0), dur)
	return true


## 一圈空间波动。x、y = 圆片的两根轴（单位长）。flat_ = 立在世界里的那种（cg_fx.ring_warp），否则是朝镜头的（Vfx.space_ring）
static func warp(flat_: bool, pos: Vector3, x: Vector3, y: Vector3, radius: float, col: Color, dur: float) -> bool:
	var pool := _pool("flat_warp" if flat_ else "face_warp")
	if pool == null:
		return false
	pool.put(pos, Basis(x * radius * 2.0, y * radius * 2.0, Vector3(dur, 0.0, pool.now)), Color(col.r, col.g, col.b, 1.0), Color(0, 0, 0, 0), dur)
	return true


# ---------- 飞剑：每帧要跟着人和对手摆，占一格、用完还 ----------

## 要一柄，返回它的号，-1 = 没有空的（调用方照旧建节点）
static func sword_take(cols: Array) -> int:
	var pool := _pool("sword")
	if pool == null:
		return -1
	var i := pool.take()
	if i < 0:
		return -1
	i += _gen * 1024
	_dress[i] = Vector3(rgb(cols[0]), rgb(cols[1]), rgb(cols[2]))
	return i


## 摆一柄：hilt 剑柄末端，dir 剑尖朝哪（单位长），len_ 剑长，wid 半宽
static func sword_pose(id: int, hilt: Vector3, dir: Vector3, len_: float, wid: float, hot: float, tail: float) -> void:
	var pool: Variant = _pools.get("sword")
	if _dress.has(id) and is_instance_valid(pool):
		(pool as Batch).pose(id % 1024, Transform3D(Basis(dir * len_, _dress[id], Vector3(wid, 0.0, 0.0)), hilt), Color(hot, tail, 0.0, 1.0))


## 还这一柄，剑身在 dur 秒里淡掉（0 = 当场没）
static func sword_drop(id: int, dur: float) -> void:
	var pool: Variant = _pools.get("sword")
	if not _dress.has(id) or not is_instance_valid(pool):
		return
	_dress.erase(id)
	var p := pool as Batch
	var xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	if dur > 0.0:
		xf = p.multimesh.get_instance_transform(id % 1024)
		xf.basis.z = Vector3(xf.basis.z.x, p.now, dur)
	p.give(id % 1024, xf, dur)


## 每个池子放一格，趁黑幕把池子建好、着色器编好（warmup.gd）。飞出去的剑气和新月同一池，不用另放
static func warm(at: Vector3) -> void:
	var p: Array = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]
	arc(Basis.IDENTITY, at, 0.4, 150, p, 0.3, {})
	wave(Basis.IDENTITY, at, 0.4, 150, 0, p, 0.3)
	for kind in 4:
		needles(at, Vector3.UP, kind, 8, p, 0.4, 0.05, 0.3)
	tear(at, Basis.IDENTITY, 0.0, 0.2, 0.4, 0.3)
	warp(true, at, Vector3.RIGHT, Vector3.UP, 0.4, Color.WHITE, 0.3)
	warp(false, at, Vector3.RIGHT, Vector3.UP, 0.4, Color.WHITE, 0.3)
	var id := sword_take(p)
	if id >= 0:
		sword_pose(id, at, Vector3.UP, 0.5, 0.05, 0.0, 0.5)
		sword_drop(id, 0.3)


# ---------- 网格 ----------

## 一条带子：横着 SEGS 段，竖着几排，摆形状在顶点着色器里。VERTEX = (沿弧 0~1, 第几排)，UV = (沿弧, 这一排的 v)
static func _strip(rows: Array) -> ArrayMesh:
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var k := rows.size()
	for i in SEGS + 1:
		var u := float(i) / float(SEGS)
		for r in k:
			vs.append(Vector3(u, float(r), 0.0))
			uv.append(Vector2(u, float(rows[r])))
	# 刀光三排相邻两两相接；新月五排是平躺的一片（0-1）和上下两截光幕（2-3、2-4）
	var bands: Array = [[0, 1], [1, 2]] if k == 3 else [[0, 1], [2, 3], [2, 4]]
	for band: Array in bands:
		for i in SEGS:
			var a := i * k + int(band[0])
			var b := i * k + int(band[1])
			idx.append_array(PackedInt32Array([a, a + k, b + k, a, b + k, b]))
	return _mesh(vs, uv, idx)


static func _mesh(vs: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array, uv2 := PackedVector2Array(), nm := PackedVector3Array()) -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	if not uv2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	if not nm.is_empty():
		arr[Mesh.ARRAY_NORMAL] = nm
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## NEEDLES 根针，往哪窜的排布照 cg_fx.needle_mesh。VERTEX = (第几根, 圈上错开多少, 这把是不是贴面的一圈)，UV2 = (长度倍数, 晚多久)
static func _burst(kind: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + kind * 131 + NEEDLES
	var vs := PackedVector3Array()
	var nm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in NEEDLES:
		var d := Vector3.UP
		var slip := 0.0
		match kind:
			0:
				d = Vector3.UP.rotated(Vector3.RIGHT, rng.randf_range(0.05, 1.05)).rotated(Vector3.UP, rng.randf() * TAU)
			1:
				d = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
				d = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
			2:
				slip = rng.randf_range(-0.3, 0.3)
				d = Vector3(0.99, rng.randf_range(-0.12, 0.12), 0.0).normalized()
			_:
				d = Vector3.UP.rotated(Vector3.RIGHT, rng.randf_range(0.0, 0.38)).rotated(Vector3.UP, rng.randf() * TAU)
		var far := Vector2(rng.randf_range(0.35, 1.0) * (0.8 if i % 4 == 3 else 1.0), rng.randf())
		for q: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, 1)]:
			vs.append(Vector3(float(i), slip, 1.0 if kind == 2 else 0.0))
			nm.append(d)
			uv.append(q)
			uv2.append(far)
		var k := i * 4
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))
	return _mesh(vs, uv, idx, uv2, nm)


## 一柄飞剑：先光尾后剑身，同 cg_m1_fx.sword_mesh
static func _blade() -> ArrayMesh:
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for part: int in [1, 0]:
		var k := vs.size()
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var along := -q.y if part == 1 else q.y
			vs.append(Vector3(0.0, along, 0.0))
			uv.append(q)
			uv2.append(Vector2(float(part), along))
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))
	return _mesh(vs, uv, idx, uv2)


# ---------- 顶点段 ----------

const TOOLS := Batch.LIN + """
vec3 fx_rgb(float p) {
	uint u = uint(p + 0.25);      // 加 0.5 的话，超过 800 万的整数会被进位，白变成黑
	return fx_lin(vec3(float((u >> 16u) & 255u), float((u >> 8u) & 255u), float(u & 255u)) / 255.0);
}

vec3 fx_rgb_half(float p) {
	float g = mod(p, 144.0);
	return fx_lin(vec3(floor(p / 144.0), floor(g / 12.0), mod(g, 12.0)) / 11.0);
}

vec3 fx_turn(vec3 q, vec3 v) {
	float w = sqrt(max(1.0 - dot(q, q), 0.0));
	return v + 2.0 * cross(q, cross(q, v) + w * v);
}
"""

## 刀光拖尾。基的三列 = 朝向（四元数 xyz）/ (出生时刻, 芯色, 浅色) / (刀色, 深色, 厚·扫·留·晕各 6 位)；
## 颜色 = (时长, 半径, 翘多少, 起始转角)；自定义 = (放大, 飞多远, 种子, 半张角 + 256 丝线 + 512 对称 + 1024 光带)。
## 光带：半径 = 全长，翘多少 = 半宽
const TRAIL_VERT := TOOLS + """
void vertex() {
	vec3 q = MODEL_MATRIX[0].xyz;
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float raw = (now - a.x) / max(COLOR.r, 0.001);
	uint form = uint(b.z + 0.25);
	uint flags = uint(INSTANCE_CUSTOM.w + 0.5);
	age = clamp(raw, 0.0, 1.0);
	col_hot = vec4(fx_rgb(a.y), 1.0);
	col_light = vec4(fx_rgb(a.z), 1.0);
	col_body = vec4(fx_rgb(b.x), 1.0);
	col_deep = vec4(fx_rgb(b.y), 1.0);
	thick = float((form >> 18u) & 63u) / 63.0;
	sweep = float((form >> 12u) & 63u) / 63.0;
	linger = float((form >> 6u) & 63u) / 31.5;
	halo = float(form & 63u) / 63.0;
	threads = (flags & 256u) != 0u ? 1.0 : 0.0;
	sym = (flags & 512u) != 0u ? 1.0 : 0.0;
	mirror = (flags & 1024u) != 0u ? 1.0 : 0.0;
	seed = INSTANCE_CUSTOM.z;
	float span = float(flags & 255u) * 2.0 * 0.01745329;
	arc_len = mirror > 0.5 ? COLOR.g : span;
	if (COLOR.r <= 0.0 || raw < 0.0 || raw >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		vec3 p;
		if (mirror > 0.5) {
			p = vec3((UV.x - 0.5) * COLOR.g, (UV.y * 2.0 - 1.0) * COLOR.b, 0.0);
		} else {
			float k = 1.0 - pow(1.0 - age, 4.0);
			float an = (UV.x - 0.5) * span;
			float row = VERTEX.y;
			float rr = row < 0.5 ? 1.07 : (row < 1.5 ? 1.0 : 0.58);
			float hy = row < 0.5 ? -0.07 / 0.42 : (row < 1.5 ? 0.0 : 1.0);
			float s = mix(COLOR.a, -COLOR.a * 0.4, k);
			float r = COLOR.g * mix(1.0 - INSTANCE_CUSTOM.x, 1.0 + INSTANCE_CUSTOM.x, k);
			an -= s;
			p = vec3(sin(an) * rr, hy * COLOR.b, -cos(an) * rr) * r;
			p.z -= INSTANCE_CUSTOM.y * k;
		}
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + fx_turn(q, p), 1.0)).xyz;
	}
}
"""

## 新月。基的三列 = 朝向 / (出生时刻, 刃线色, 刀色) / (暗色, 时长, 半径)；颜色 = (半张角 + 256 × 飞出去的那种, 碎丝多快, 飞多远)；自定义 = (种子, 勾边)。
## + 512 = 一路飞的剑气：时长是飞的那段，颜色 = (.., .., 每秒几米, 飞到头大几倍)，自定义 = (.., .., 飞多远, 散多久)。大小和远近同 cg_wave.gd 的 _process
const WAVE_VERT := TOOLS + """
void vertex() {
	vec3 q = MODEL_MATRIX[0].xyz;
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float raw = (now - a.x) / max(b.y, 0.001);
	float u = clamp(raw, 0.0, 1.0);
	bool far = COLOR.r > 511.5;
	bool fly = COLOR.r > 255.5;
	age = fly ? u : u * u;
	if (far) {
		age = clamp((now - a.x - b.y) / max(INSTANCE_CUSTOM.w, 0.001), 0.0, 1.0);
		raw = age >= 1.0 ? 1.0 : min(raw, 0.99);
	}
	ink = INSTANCE_CUSTOM.y;
	flow = COLOR.g;
	seed = INSTANCE_CUSTOM.x;
	col_edge = vec4(fx_rgb(a.y), 1.0);
	col_body = vec4(fx_rgb(a.z), 1.0);
	col_dark = vec4(fx_rgb(b.x), 1.0);
	if (b.y <= 0.0 || raw < 0.0 || raw >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float k = fly ? 1.0 - (1.0 - u) * (1.0 - u) : 1.0 - pow(1.0 - u, 4.0);
		float span = (far ? COLOR.r - 512.0 : (fly ? COLOR.r - 256.0 : COLOR.r)) * 2.0 * 0.01745329;
		float x = clamp(UV.x, 0.0, 1.0);
		float sn = max(sin(3.14159265 * x), 0.0);
		float w = fly ? 0.6 * pow(sn, 0.75) : 0.46 * pow(sn, 0.6) * (0.45 + 0.55 * x);
		float h = w * (fly ? 0.5 : 0.42);
		float rr = VERTEX.y > 2.5 ? 1.0 - w * 0.12 : (abs(VERTEX.y - 1.0) < 0.5 ? 1.0 - max(w, 0.01) : 1.0);
		float hy = VERTEX.y > 3.5 ? -h : (VERTEX.y > 2.5 ? h : 0.0);
		float an = (UV.x - 0.5) * span - (fly ? 0.0 : mix(0.5, -0.16, k));
		vec3 p = vec3(sin(an) * rr, hy, -cos(an) * rr) * (b.z * (fly ? mix(0.7, 1.15, k) : mix(0.84, 1.1, k)));
		if (far) {
			float d = min(COLOR.b * (now - a.x), INSTANCE_CUSTOM.z);
			p = vec3(sin(an) * rr, hy, -cos(an) * rr) * (b.z * mix(0.5, 1.0, clamp((now - a.x) / 0.07, 0.0, 1.0)) * mix(1.0, COLOR.a, d / max(INSTANCE_CUSTOM.z, 1.0)));
			p.z -= d;
		} else {
			p.z -= fly ? COLOR.b * k : 0.0;
		}
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + fx_turn(q, p), 1.0)).xyz;
	}
}
"""

## 针芒。基的三列 = 横轴 / 锥的轴 / (最长的针, 时长, 出生时刻)；颜色 = 针色 + 针宽；自定义 = (深色, 芯色, 几根)
const NEEDLE_VERT := TOOLS + """
void vertex() {
	vec3 ax = MODEL_MATRIX[0].xyz;
	vec3 ay = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float raw = (now - b.z) / max(b.y, 0.001);
	col_body = vec4(fx_lin(COLOR.rgb), 1.0);
	col_dark = vec4(fx_rgb_half(floor(INSTANCE_CUSTOM.x + 0.5)), 1.0);
	col_hot = vec4(fx_rgb_half(floor(INSTANCE_CUSTOM.y + 0.5)), 1.0);
	float ord = floor(VERTEX.x + 0.5);
	v_dark = mod(ord, 4.0) > 2.5 ? 1.0 : 0.0;
	v_t = 0.0;
	if (b.y <= 0.0 || raw < 0.0 || raw >= 1.0 || ord + 0.5 > INSTANCE_CUSTOM.z) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float ag = 1.0 - (1.0 - raw) * (1.0 - raw);
		vec3 d = NORMAL;
		if (VERTEX.z > 0.5) {
			float an = 6.2831853 * (ord + VERTEX.y) / INSTANCE_CUSTOM.z;
			d = vec3(cos(an) * d.x, d.y, sin(an) * d.x);
		}
		vec3 dir = normalize(ax * d.x + ay * d.y + cross(ax, ay) * d.z);
		float delay = UV2.y * 0.3;
		float t = clamp((ag - delay) / (1.0 - delay), 0.0, 1.0);
		float tip = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t);
		float tail = tip * smoothstep(0.25, 1.0, t);
		vec3 p = MODEL_MATRIX[3].xyz + dir * (b.x * UV2.x * mix(tail, tip, UV.x));
		vec3 side = cross(dir, normalize(INV_VIEW_MATRIX[3].xyz - p));
		side = length(side) > 1e-4 ? normalize(side) : vec3(0.0, 1.0, 0.0);
		float w = COLOR.a * sin(UV.x * 3.14159) * (1.0 - t * 0.7) * (0.6 + 0.4 * UV2.x);
		v_t = t;
		VERTEX = (VIEW_MATRIX * vec4(p + side * UV.y * w, 1.0)).xyz;
	}
}
"""

## 飞剑。基的三列 = 剑尖方向 × 剑长 / 三色 / (半宽, 从哪一刻起淡, 淡多久)；颜色 = (白热, 光尾)
const SWORD_VERT := TOOLS + """
void vertex() {
	vec3 axis = MODEL_MATRIX[0].xyz;
	vec3 c = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float len = length(axis);
	col_core = vec4(fx_rgb(c.x), 1.0);
	col_body = vec4(fx_rgb(c.y), 1.0);
	col_rim = vec4(fx_rgb(c.z), 1.0);
	hot = COLOR.r;
	tail = COLOR.g;
	alpha = b.z > 0.0 ? 1.0 - clamp((now - b.y) / b.z, 0.0, 1.0) : 1.0;
	if (len < 1.0e-4 || alpha <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		axis /= len;
		bool is_tail = UV2.x > 0.5;
		vec3 p = MODEL_MATRIX[3].xyz + axis * (is_tail ? (len * 0.55 + UV2.y * tail) : UV2.y * len);
		vec3 side = cross(axis, INV_VIEW_MATRIX[3].xyz - p);
		float sl = length(side);
		side = sl > 1e-4 ? side / sl : vec3(1.0, 0.0, 0.0);
		VERTEX = (VIEW_MATRIX * vec4(p + side * (UV.x * 2.0 - 1.0) * b.x * (is_tail ? tail_w : 1.0), 1.0)).xyz;
	}
}
"""

## 破空的气浪圈。基的三列 = 朝向 / (出生时刻, 时长, 种子) / (起始半径, 结束半径, 转多少)
const TEAR_VERT := TOOLS + """
void vertex() {
	vec3 a = MODEL_MATRIX[1].xyz;
	vec3 b = MODEL_MATRIX[2].xyz;
	float raw = (now - a.x) / max(a.y, 0.001);
	age = clamp(raw, 0.0, 1.0);
	seed = a.z;
	if (a.y <= 0.0 || raw < 0.0 || raw >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float k = 1.0 - pow(1.0 - age, 4.0);
		float c = cos(b.z * k);
		float s = sin(b.z * k);
		vec2 v = VERTEX.xy * (2.0 * mix(b.x, b.y, k));
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + fx_turn(MODEL_MATRIX[0].xyz, vec3(v.x * c - v.y * s, v.x * s + v.y * c, 0.0)), 1.0)).xyz;
	}
}
"""

## 空间波动圈。基的三列 = 圆片的两根轴 × 直径 / (时长, 0, 出生时刻)；颜色 = 染色。from 波前从哪起，bend 1 = 先快后慢，stay 前几成时间不淡
const WARP_VERT := TOOLS + """
uniform float from = 0.0;
uniform float bend = 0.0;
uniform float stay = 0.6;

void vertex() {
	vec3 b = MODEL_MATRIX[2].xyz;
	float raw = (now - b.z) / max(b.x, 0.001);
	float u = clamp(raw, 0.0, 1.0);
	tint = fx_lin(COLOR.rgb);
	pulse = mix(from, 1.0, mix(u, 1.0 - (1.0 - u) * (1.0 - u), bend));
	power = 1.0 - clamp((u - stay) / (1.0 - stay), 0.0, 1.0);
	if (b.x <= 0.0 || raw < 0.0 || raw >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * VERTEX.x + MODEL_MATRIX[1].xyz * VERTEX.y, 1.0)).xyz;
	}
}
"""
