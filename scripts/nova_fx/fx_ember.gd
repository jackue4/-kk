extends RefCounted
## 手机合批的火星和碎石（黑鲨 4S 一轮，2026-12-25）。拳的四招和一剑开天门每一下都撒一两把，
## 原来一把一个 CPUParticles3D：百人同放时场上一百七十多个，引擎每帧挨个推、挨个传、各画一次。
## 这里一格画十六粒，怎么飞、怎么变色、怎么淡全在顶点着色器里按出生时刻算；散开和减速的算法照抄 CPUParticles3D。
## 只接一次放完的（shot）。往里收的、盒子里撒的、一直开着的照旧用节点：那几样少，还要能中途掐掉。
## 调用方：heroes/sn_art.gd 的 _embers。返回 false = 走原来的画法。故意不写 class_name。

const Batch := preload("res://scripts/nova_fx/fx_batch.gd")
const Blade := preload("res://scripts/nova_fx/fx_blade.gd")
const EACH := 16

static var _pools: Array = [null, null]
static var _codes: Array = [null, null]


## o 同 sn_art._embers；n = 实际撒几粒（手机减半以后的）；cols = [热, 身, 边]，碎石 = [石色]；
## big = 碎石最大的一粒是 size 的几倍
static func burst(at: Vector3, o: Dictionary, n: int, cols: Array, big := 2.2) -> bool:
	if not Batch.on() or not bool(o.get("shot", false)) or o.has("ring") or o.has("box"):
		return false
	var rock := bool(o.get("rock", false))
	var pool := _pool(1 if rock else 0)
	if pool == null:
		return false
	# 全场放得太多时远处的少撒一些，同别的合批特效（fx_batch.gd 的 level）
	n = maxi(n >> Batch.level(pool, at), 4)
	var life := float(o.get("life", 0.8))
	var size := float(o.get("size", 1.0))
	var d: Vector3 = o.get("dir", Vector3.UP)
	var hot := Blade.rgb(cols[0])
	var body := 0.5 * size if rock else Blade.rgb(cols[1])
	var edge := big * size if rock else Blade.rgb(cols[2])
	var col := Color(float(o.get("v0", 4.0)), float(o.get("v1", 9.0)), float(o.get("g", 3.0)), float(o.get("damp", 0.5)))
	var spread := deg_to_rad(float(o.get("spread", 30.0)))
	var r := float(o.get("r", 0.6))
	while n > 0:
		pool.put(at, Basis(Vector3(pool.now, hot, body), Vector3(edge, d.x, d.y), Vector3(d.z, life, randf() * 13.7)), col, Color(size, spread, r, float(mini(n, EACH))), life * 1.08)
		n -= EACH
	return true


static func _pool(k: int) -> Batch:
	var root := Vfx.root
	if not is_instance_valid(root) or not root.is_inside_tree() or root.is_queued_for_deletion():
		return null
	if Batch.keep(_pools[k], root):
		return _pools[k] as Batch
	if _codes[k] == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode skip_vertex_transform, unshaded, cull_disabled, depth_draw_never, shadows_disabled, " \
				+ ("blend_mix;\n#define ROCK\n" if k == 1 else "blend_add;\n") + CODE
		_codes[k] = sh
	var m := ShaderMaterial.new()
	m.shader = _codes[k]
	_pools[k] = Batch.make(root, _rocks() if k == 1 else _dots(), m, 128 if k == 1 else 384, 32 if k == 1 else 96, Batch.TWEEN, Batch.LAST + (0.4 if k == 1 else 0.5))
	return _pools[k] as Batch


## 预热：两池各放一把，摆在镜头前
static func warm(at: Vector3) -> void:
	var o := {"shot": true, "life": 0.3, "n": 8, "v0": 0.5, "v1": 1.0, "size": 0.3}
	burst(at, o, 8, [Color.WHITE, Color.WHITE, Color.WHITE])
	burst(at, o.merged({"rock": true}), 8, [Color(0.2, 0.15, 0.1)])


## EACH 张小方片，z 是第几粒
static func _dots() -> ArrayMesh:
	var vs := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in EACH:
		var z := float(i)
		vs.append_array(PackedVector3Array([Vector3(-1, -1, z), Vector3(1, -1, z), Vector3(1, 1, z), Vector3(-1, 1, z)]))
		idx.append_array(PackedInt32Array([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## EACH 块小石头，形状同 sn_art._rock_mesh；第几粒写在 UV 里
static func _rocks() -> ArrayMesh:
	var one := SphereMesh.new()
	one.radius = 0.5
	one.height = 0.72
	one.radial_segments = 5
	one.rings = 2
	var src := one.get_mesh_arrays()
	var v0: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var i0: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in EACH:
		var k := vs.size()
		vs.append_array(v0)
		for j in v0.size():
			uv.append(Vector2(float(i), 0.0))
		for j in i0:
			idx.append(k + j)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## 基的三列 = (出生时刻, 热色 / 石色, 身色 / 石头最小) / (边色 / 石头最大, 方向 xy) / (方向 z, 寿命, 种子)；
## 颜色 = (初速最小, 最大, 重力, 阻尼)；自定义 = (大小, 散开弧度, 出生的球多大, 几粒)。
## 一粒从头走八小步，同 fx_batch.gd 的 SPARK_CODE
const CODE := Blade.TOOLS + """
varying flat vec4 tone;
varying vec2 at_uv;

float fx_hash(float n) {
	return fract(sin(n * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
#ifdef ROCK
	float id = UV.x;
#else
	float id = VERTEX.z;
#endif
	at_uv = VERTEX.xy;
	// 一把不是同一刻全出来的：前 8% 的寿命里陆续出（explosiveness 0.92）
	float age = now - a.x - id / 16.0 * c.y * 0.08;
	tone = vec4(0.0);
	if (id + 0.5 > INSTANCE_CUSTOM.w || age < 0.0 || age >= c.y) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		float u = age / c.y;
		float sd = id * 0.731 + c.z;
		vec3 dir = normalize(vec3(b.yz, c.x));
		float a1 = (fx_hash(sd) * 2.0 - 1.0) * INSTANCE_CUSTOM.y;
		float a2 = (fx_hash(sd + 1.37) * 2.0 - 1.0) * INSTANCE_CUSTOM.y;
		vec3 s = vec3(sin(a1) * cos(a2), sin(a2), cos(a1) * cos(a2));
		vec3 bn = cross(vec3(0.0, 1.0, 0.0), dir);
		float bl = length(bn);
		bn = bl > 0.0001 ? bn / bl : vec3(0.0, 0.0, 1.0);
		vec3 d = normalize(bn * s.x + cross(bn, dir) * s.y + dir * s.z);
		vec3 v = d * mix(COLOR.x, COLOR.y, fx_hash(sd + 2.71));
		float damp = mix(COLOR.w, COLOR.w * 2.0 + 0.5, fx_hash(sd + 4.13));
		float q = fx_hash(sd + 6.17) * 2.0 - 1.0;
		float th = fx_hash(sd + 7.31) * 6.2831853;
		float rd = sqrt(max(1.0 - q * q, 0.0));
		vec3 at = MODEL_MATRIX[3].xyz + vec3(rd * cos(th), rd * sin(th), q) * (INSTANCE_CUSTOM.z * fx_hash(sd + 8.93));
		float h = age / 8.0;
		for (int i = 0; i < 8; i++) {
			v.y += COLOR.z * h;
			float sp = length(v);
			v = sp > 0.0001 ? v * (max(sp - damp * h, 0.0) / sp) : v;
			at += v * h;
		}
		float k = fx_hash(sd + 5.59);
#ifdef ROCK
		tone = vec4(fx_rgb(a.y), 1.0 - clamp((u - 0.75) / 0.25, 0.0, 1.0));
		VERTEX = (VIEW_MATRIX * vec4(at + VERTEX * mix(a.z, b.x, k), 1.0)).xyz;
#else
		vec4 hot = vec4(fx_rgb(a.y), 1.0);
		vec4 body = vec4(fx_rgb(a.z), 0.7);
		vec4 edge = vec4(fx_rgb(b.x), 0.0);
		tone = u < 0.3 ? mix(vec4(1.0, 0.98, 0.92, 1.0), hot, u / 0.3) : (u < 0.7 ? mix(hot, body, (u - 0.3) / 0.4) : mix(body, edge, (u - 0.7) / 0.3));
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.xy * (0.25 * INSTANCE_CUSTOM.x * mix(0.35, 1.1, k)), 0.0);
#endif
	}
}

void fragment() {
	ALBEDO = tone.rgb;
#ifdef ROCK
	ALPHA = tone.a;
#else
	// 中间亮、三成处半亮、边上没有，同 sn_art._ember_quad 的那张小贴图
	float r = length(at_uv);
	ALPHA = tone.a * (r < 0.3 ? 1.0 - r / 0.6 : max(0.5 * (1.0 - (r - 0.3) / 0.7), 0.0));
#endif
}
"""
