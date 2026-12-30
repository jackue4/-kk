extends RefCounted
## 手机合批的第三批画件（黑鲨 4S 一轮，2026-12-25）：拳的四招和一剑开天门用的光团 / 光线 / 弧光、光流 / 光波 / 羽状光流、地上的裂纹。
## 原来一片一个节点一份材质，脚本每帧挨片算大小、淡出、朝向再写回去（heroes/sn_art.gd 的 _glows_tick / _silks_tick）。
## 这里一种画件的一档先后（render_priority）一池，放一片只写一格，那几段算式照抄进顶点着色器；片元一个字没动。
## 只接放出去就不再管的。握在手里每帧改位置、中途要掐掉的（激光身子、本人的终结）照旧用节点。
## 每个入口返回 false = 走原来的画法。故意不写 class_name。

const Batch := preload("res://scripts/nova_fx/fx_batch.gd")
const Blade := preload("res://scripts/nova_fx/fx_blade.gd")
const Plume := preload("res://scripts/nova_fx/nv_plume.gd")

const SH := {"glow": preload("res://shaders/cg_gate_glow.gdshader"), "arc": preload("res://shaders/cg_gate_arc.gdshader"),
		"silk": preload("res://shaders/cg_gate_silk.gdshader"), "wave": preload("res://shaders/cg_gate_wave.gdshader"), "plume": Plume.SH,
		"ground": preload("res://shaders/cg_gate_ground.gdshader")}
const F := "float*"
const V4 := "vec4"
const FLOW_LANES := {"open": F, "rise": F, "fade": F, "w0": F, "w1": F, "curve": F, "flow": F, "jag": F, "white": F, "sway": F, "tip": F, "seed": F, "alpha": F,
		"c_core": V4, "c_hot": V4, "c_body": V4, "c_edge": V4, "c_rim": V4}
const LANES := {"glow": {"beam": F, "alpha": F, "soft": F, "rays": F, "wave": F, "star": F, "seed": F, "c_in": V4, "c_out": V4},
		"arc": {"alpha": F, "radius": F, "thick": F, "arc": F, "spin": F, "seed": F, "c_in": V4, "c_out": V4},
		"silk": {"open": F, "rise": F, "fade": F, "base_w": F, "spread": F, "curve": F, "flow": F, "seed": F, "tone": F, "white": F, "alpha": F, "tip": F,
				"c_red": V4, "c_deep": V4, "c_pink": V4, "c_mag": V4, "c_vio": V4, "c_ink": V4},
		"wave": FLOW_LANES, "plume": FLOW_LANES,
		"ground": {"alpha": F, "glow": F, "crack": F, "line_k": F, "line_a": F, "line_b": F, "jag": F, "line_w": F, "wave_k": F, "wave_r": F, "seed": F,
				"c_red": V4, "c_pink": V4, "c_vein": V4, "c_fire": V4}}
## 一片光流的形状参数：[参数, 顶到多少]，三个一组压进一个数。最后一个恒是 flow
const FORM := {"silk": [["base_w", 0.25], ["spread", 1.0], ["curve", 2.0], ["tone", 1.0], ["white", 1.0], ["narrow", 1.0], ["tip", 1.0], ["alpha", 1.0], ["flow", 32.0]],
		"wave": [["w0", 1.0], ["w1", 1.0], ["curve", 2.0], ["jag", 1.0], ["white", 1.0], ["sway", 1.0], ["tip", 1.0], ["alpha", 1.0], ["flow", 32.0]]}
const HUES := {"silk": ["c_red", "c_deep", "c_pink", "c_mag", "c_vio", "c_ink"], "wave": ["c_core", "c_hot", "c_body", "c_edge", "c_rim"],
		"ground": ["c_red", "c_pink", "c_vein", "c_fire"]}
## 同一档先后里谁叠在谁上面
const ORDER := {"ground": 0.0, "silk": 0.6, "wave": 0.7, "plume": 0.8, "arc": 0.9, "glow": 1.0}
const LONG := 20.0           # 停得比这还久的是握在手里的，不接
const ROWS := 32             # 最多记几套颜色

static var _pools := {}      # "种类:先后" → 池子
static var _base := {}       # 种类 → 着色器里写的默认值
static var _pal_img: Image
static var _pal_tex: ImageTexture
static var _pal_at := {}     # 一套颜色 → 第几行


static func _pool(kind: String, prio: int) -> Batch:
	if not Batch.on():
		return null
	var key := "%s:%d" % [kind, prio]
	var had: Variant = _pools.get(key)
	var root := Vfx.root
	if not is_instance_valid(root) or not root.is_inside_tree() or root.is_queued_for_deletion():
		return null
	if Batch.keep(had, root):
		return had as Batch
	var src: Shader = SH[kind]
	var sh := Batch.weave(src, LANES[kind], Blade.TOOLS + str(VERT[kind]))
	if sh == null:
		return null
	if not _base.has(kind):
		var d := {}
		for n: String in LANES[kind]:
			d[n] = RenderingServer.shader_get_parameter_default(src.get_rid(), n)
		_base[kind] = d
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = prio
	if kind != "glow" and kind != "arc":
		m.set_shader_parameter("pals", _palettes())
	var mesh: Mesh = _floor() if kind == "ground" else QuadMesh.new()
	# 冲击环和羽状光流一招好几片，池子大一些。大小按百人同放压测定，挤掉没播完的不到千分之三
	var many := (kind == "arc" and prio == 2) or (kind == "plume" and prio == 1)
	var p := Batch.make(root, mesh, m, 320 if many else 160, 80 if many else 32, Batch.EARLY, Batch.LAST + float(ORDER[kind])) as Batch
	_pools[key] = p
	return p


# ---------- 入口（o 的字段同 heroes/sn_art.gd；t = 那个节点自己的钟走到几）----------

## 一团光 / 一线光 / 一道弧光。out = 没写 c_out 时用什么色
static func glow(o: Dictionary, t: float, prio: int, out: Color) -> bool:
	var sh := str(o.get("sh", ""))
	var hold := float(o.get("hold", 0.0))
	if hold > LONG or (sh != "" and sh != "arc"):
		return false
	var pool := _pool("arc" if sh == "arc" else "glow", prio)
	if pool == null:
		return false
	var form := 0
	if sh == "arc":
		var p: Dictionary = o.get("p", {})
		if p.size() > 3 or (p.size() == 3 and not (p.has("arc") and p.has("radius") and p.has("thick"))):
			return false
		form = (_bits(float(p.get("radius", 0.8)), 1.0, 127) << 17) | (_bits(float(p.get("thick", 0.1)), 0.5, 1023) << 7) | _bits(float(p.get("arc", 1.0)), 1.0, 127)
	else:
		form = (_bits(float(o.get("soft", 2.0)), 8.0, 255) << 15) | (_bits(float(o.get("rays", 0.0)), 1.0, 31) << 10) | (_bits(float(o.get("wave", 0.0)), 1.0, 31) << 5) \
				| _bits(float(o.get("star", 0.0)), 1.0, 31)
	var birth := pool.now + float(o.get("t0", t)) - t
	var grow := maxf(float(o.get("grow", 0.1)), 0.01)
	var fade := maxf(float(o.get("fade", 0.2)), 0.01)
	var at := Vector3.ZERO
	var turn := Vector3.ZERO
	var go := Vector3.ZERO
	var how := 0
	var s0 := float(o.get("s0", 1.0))
	var s1 := float(o.get("s1", 1.0))
	if o.has("beam_a"):
		how = 3
		at = o["beam_a"]
		turn = (o["beam_b"] as Vector3) - at
		s0 = float(o.get("wid", 2.0))
	else:
		at = o["pos"]
		go = o.get("vel", Vector3.ZERO)
		if o.has("basis"):
			how = 1
			var b: Basis = o["basis"]
			turn = Blade.turn_of(Basis(b.x, b.y, b.x.cross(b.y)))
			if o.has("spin"):
				if go != Vector3.ZERO or o.has("back"):
					return false
				how = 2
				go = Vector3(float(o["spin"][0]), float(o["spin"][1]), 0.0)
		else:
			var sp: Array = o.get("spin", [0.0, 0.0])
			turn = Vector3(float(sp[0]), float(sp[1]), float(o.get("back", 0.0)))
	pool.put(at, Basis(Vector3(birth, Blade.rgb(o.get("c_in", Color(1.0, 0.99, 0.95))), Blade.rgb(o.get("c_out", out))), Vector3(float(form), turn.x, turn.y), Vector3(turn.z, s0, s1)),
			Color(go.x, go.y, go.z, float(how + (4 if o.has("ein") else 0))), Color(grow, hold, fade, float(o.get("a", 1.0))), birth - pool.now + grow + hold + fade)
	return true


## 一片光流。kind = silk / wave / plume；cols = 没在 p 里另写的颜色（着色器参数名 → 颜色）
static func flow(kind: String, o: Dictionary, t: float, prio: int, cols: Dictionary) -> bool:
	var hold := float(o.get("hold", 0.0))
	if hold > LONG:
		return false
	var pool := _pool(kind, prio)
	if pool == null:
		return false
	var p: Dictionary = o.get("p", {})
	var group := "silk" if kind == "silk" else "wave"
	var row := _row(group, kind, p, cols)
	if row < 0:
		return false
	var base: Dictionary = _base[kind]
	var form: Array = FORM[group]
	var s := PackedFloat32Array([0.0, 0.0, 0.0])
	for i in 9:
		var n: String = form[i][0]
		var v: Variant = o.get("narrow", 1.0) if n == "narrow" else p.get(n, base.get(n))
		s[i / 3] = s[i / 3] * 256.0 + float(_bits(float(v) if v != null else 0.0, float(form[i][1]), 255))
	var birth := pool.now + float(o.get("t0", t)) - t
	var open := maxf(float(o.get("open", 0.01)), 0.01)
	var rise := float(o.get("rise", 0.0))
	var fade := maxf(float(o.get("fade", 0.3)), 0.01)
	var d: Vector3 = (o["dir"] as Vector3).normalized() * float(o["len"])
	pool.put(o["base"], Basis(Vector3(birth, s[0], s[1]), d, Vector3(s[2], float(row), randf())),
			Color(float(o["wid"]), open, rise, hold), Color(fade, float(o.get("over", 0.0)), 0.0, 0.0), birth - pool.now + maxf(open, rise) + hold + fade)
	return true


## 地上的一张，字段同 sn_art._scar
static func scar(at: Vector3, r: float, fwd: Vector3, o: Dictionary, t: float, cols: Dictionary) -> bool:
	var pool := _pool("ground", -8)
	if pool == null:
		return false
	var row := _row("ground", "ground", {}, cols)
	if row < 0:
		return false
	var birth := pool.now + float(o.get("t0", t)) - t
	var grow := float(o.get("grow", 0.4))
	var hold := float(o.get("hold", 0.5))
	var fade := float(o.get("fade", 0.7))
	pool.put(at, Basis(Vector3(birth, fwd.x, fwd.z), Vector3(r, grow, hold), Vector3(fade, float(row), float(o.get("line_a", -1.0)))),
			Color(float(o.get("crack", 1.0)), float(o.get("wave", 1.0)), float(o.get("a", 1.0)), float(o.get("glow", 1.0))),
			Color(float(o.get("line_k", 0.0)), float(o.get("line_b", 1.0)), float(o.get("line_w", 1.0)), float(o.get("jag", 0.04))), birth - pool.now + grow + hold + fade)
	return true


## 预热：每一池摆一片在镜头前。同一种着色器只编一次，但每档先后是单独一池，建一池也要时间，一起在黑幕里建好
static func warm(at: Vector3) -> void:
	# 一种先后一个池子，照实际招式用到的列全（_tasks/perf/bs4s_fx.gd --mode=first --names=1 会打印），少列的到第一次放才建
	for prio: int in [-6, -5, -3, -2, 0, 1, 2, 3, 4]:
		glow({"pos": at, "s0": 0.5, "s1": 0.6, "grow": 0.05, "hold": 0.3, "fade": 0.1, "star": 1.0}, 0.0, prio, Color.WHITE)
	for prio: int in [2, 3]:
		glow({"sh": "arc", "pos": at, "s0": 0.5, "s1": 0.6, "grow": 0.05, "hold": 0.3, "fade": 0.1}, 0.0, prio, Color.WHITE)
	var line := {"base": at, "dir": Vector3.UP, "len": 0.6, "wid": 0.4, "open": 0.05, "hold": 0.3, "fade": 0.1}
	for pair: Array in [["silk", [-4, -3, -1, 0, 1]], ["wave", [-1, 0, 1, 2]], ["plume", [-4, 0, 1, 2]]]:
		for prio: int in pair[1]:
			flow(str(pair[0]), line, 0.0, prio, {})
	scar(at, 0.5, Vector3.FORWARD, {"grow": 0.05, "hold": 0.3, "fade": 0.1}, 0.0, {})


static func _bits(v: float, top: float, most: int) -> int:
	return clampi(roundi(v / top * float(most)), 0, most)


# ---------- 颜色表：一套颜色一行，格子里只写第几行 ----------

static func _palettes() -> ImageTexture:
	if _pal_tex == null:
		_pal_img = Image.create_empty(8, ROWS, false, Image.FORMAT_RGBA8)
		_pal_tex = ImageTexture.create_from_image(_pal_img)
	return _pal_tex


static func _row(group: String, kind: String, p: Dictionary, cols: Dictionary) -> int:
	var six: Array[Color] = []
	for n: String in HUES[group]:
		var c: Variant = p.get(n, cols.get(n, (_base[kind] as Dictionary).get(n)))
		six.append(c as Color if c is Color else Color.WHITE)
	var had: Variant = _pal_at.get(six)
	if had != null:
		return had
	var row := _pal_at.size()
	if row >= ROWS:
		return -1
	_pal_at[six] = row
	for i in six.size():
		_pal_img.set_pixel(i, row, six[i])
	_palettes().update(_pal_img)
	return row


static func _floor() -> ArrayMesh:
	return Blade._mesh(PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]),
			PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), PackedInt32Array([0, 1, 2, 0, 2, 3]))


# ---------- 顶点段 ----------

const SEED := """
float fx_seed(float birth, float id) {
	return fract(sin(birth * 78.233 + id * 12.9898) * 43758.5453);
}
"""

## 光团 / 弧光。基的三列 = (出生时刻, 里色, 外色) / (形状, 转 xy) / (转 z, 起始大小, 结束大小)；颜色 = (飞 xyz, 怎么摆 + 4 越来越快)；
## 自定义 = (长开, 停, 淡, 多亮)。怎么摆：0 正对镜头，转 = (起始转角, 结束转角, 往后退多远)；1 自己的朝向，转 = 四元数；2 同 1，飞 = 起止转角；3 一线光，转 = 全长
const GLOW_VERT := SEED + """
void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 q = vec3(b.yz, c.x);
	float how = mod(COLOR.a, 4.0);
	float u = now - a.x;
	float grow = INSTANCE_CUSTOM.x;
	float hold = INSTANCE_CUSTOM.y;
	float fdur = INSTANCE_CUSTOM.z;
	float g = clamp(u / max(grow, 0.001), 0.0, 1.0);
	float k = COLOR.a > 3.5 ? pow(g, 2.4) : 1.0 - (1.0 - g) * (1.0 - g);
	float off = clamp((u - grow - hold) / max(fdur, 0.001), 0.0, 1.0);
	uint form = uint(b.x + 0.25);
	alpha = INSTANCE_CUSTOM.w * clamp(u / 0.04, 0.0, 1.0) * (1.0 - off);
	seed = fx_seed(a.x, float(INSTANCE_ID));
	c_in = vec4(fx_rgb(a.y), 1.0);
	c_out = vec4(fx_rgb(a.z), 1.0);
	float su = clamp(u / max(grow + hold + fdur, 0.001), 0.0, 1.0);
	su = 1.0 - (1.0 - su) * (1.0 - su);
	float turned = how < 0.5 ? mix(q.x, q.y, su) : (how > 1.5 && how < 2.5 ? mix(COLOR.r, COLOR.g, su) : 0.0);
	SHAPE
	if (fdur <= 0.0 || u < 0.0 || off >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else if (how > 2.5) {
		float l = max(length(q), 0.01);
		vec3 d = q / l;
		vec3 mid = at + q * 0.5;
		vec3 x = cross(d, INV_VIEW_MATRIX[3].xyz - mid);
		float xl = length(x);
		x = xl > 0.001 ? x / xl : normalize(cross(d, abs(d.y) < 0.98 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0)));
		VERTEX = (VIEW_MATRIX * vec4(mid + x * (VERTEX.x * c.y * mix(0.3, 1.0, k)) + q * VERTEX.y, 1.0)).xyz;
	} else {
		float sz = mix(c.y, c.z, k);
		if (how < 1.5) {
			at += COLOR.rgb * u;
		}
		if (how < 0.5) {
			at -= normalize(INV_VIEW_MATRIX[3].xyz - at) * q.z;
			VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.xy * sz, 0.0);
		} else {
			VERTEX = (VIEW_MATRIX * vec4(at + fx_turn(q, vec3(VERTEX.xy * sz, 0.0)), 1.0)).xyz;
		}
	}
}
"""

const GLOW_SHAPE := """beam = how > 2.5 ? 1.0 : 0.0;
	soft = float((form >> 15u) & 255u) / 255.0 * 8.0;
	rays = float((form >> 10u) & 31u) / 31.0;
	wave = float((form >> 5u) & 31u) / 31.0;
	star = float(form & 31u) / 31.0;"""

const ARC_SHAPE := """radius = float((form >> 17u) & 127u) / 127.0;
	thick = float((form >> 7u) & 1023u) / 1023.0 * 0.5;
	arc = float(form & 127u) / 127.0;
	spin = turned;"""

## 光流 / 光波 / 羽状光流。基的三列 = (出生时刻, 形状一, 形状二) / 走向 × 长 / (形状三, 第几行颜色, 种子)；颜色 = (宽, 绽开, 长到梢, 停)；自定义 = (散, 冲过头, 0, 0)
const FLOW_VERT := """
uniform sampler2D pals : filter_nearest, repeat_disable;

vec3 fx_three(float p) {
	uint u = uint(p + 0.25);
	return vec3(float((u >> 16u) & 255u), float((u >> 8u) & 255u), float(u & 255u)) / 255.0;
}

vec4 fx_pal(int i, float row) {
	return vec4(fx_lin(texelFetch(pals, ivec2(i, int(row + 0.5)), 0).rgb), 1.0);
}

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 d = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
	float u = now - a.x;
	float o = max(COLOR.g, 0.001);
	float r = COLOR.b;
	float over = INSTANCE_CUSTOM.y;
	vec3 s1 = fx_three(a.y);
	vec3 s2 = fx_three(a.z);
	vec3 s3 = fx_three(c.x);
	open = (1.0 - pow(1.0 - clamp(u / o, 0.0, 1.0), 2.6)) * (1.0 + over * (1.0 - clamp(u / (o * 5.0), 0.0, 1.0)));
	rise = r <= 0.0 ? 1.0 : clamp(u / max(r, 0.001), 0.0, 1.0);
	fade = clamp((u - max(o, r) - COLOR.a) / max(INSTANCE_CUSTOM.x, 0.001), 0.0, 1.0);
	seed = c.z;
	curve = s1.z * 2.0;
	white = s2.y;
	tip = s3.x;
	alpha = s3.y;
	flow = s3.z * 32.0;
	SHAPE
	if (INSTANCE_CUSTOM.x <= 0.0 || u < 0.0 || fade >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		vec3 mid = MODEL_MATRIX[3].xyz + d * 0.5;
		vec3 x = cross(d, INV_VIEW_MATRIX[3].xyz - mid);
		float xl = length(x);
		x = xl > 0.001 ? x / xl : INV_VIEW_MATRIX[0].xyz;
		VERTEX = (VIEW_MATRIX * vec4(mid + x * (VERTEX.x * COLOR.r) + d * VERTEX.y, 1.0)).xyz;
	}
}
"""

const SILK_SHAPE := """base_w = s1.x * 0.25;
	float na = smoothstep(0.0, 1.0, fade * 1.3);
	spread = s1.y * mix(1.0, s2.z, na);
	tone = s2.x;
	c_red = fx_pal(0, c.y);
	c_deep = fx_pal(1, c.y);
	c_pink = fx_pal(2, c.y);
	c_mag = fx_pal(3, c.y);
	c_vio = fx_pal(4, c.y);
	c_ink = fx_pal(5, c.y);"""

const WAVE_SHAPE := """w0 = s1.x;
	w1 = s1.y;
	jag = s2.x;
	sway = s2.z;
	c_core = fx_pal(0, c.y);
	c_hot = fx_pal(1, c.y);
	c_body = fx_pal(2, c.y);
	c_edge = fx_pal(3, c.y);
	c_rim = fx_pal(4, c.y);"""

## 地上的一张。基的三列 = (出生时刻, 朝向 x, 朝向 z) / (半径, 长开, 停) / (淡, 第几行颜色, 线从哪起)；颜色 = (裂纹, 波, 多亮, 赤光)；自定义 = (线, 线到哪, 线宽, 毛边)
const GROUND_VERT := SEED + """
uniform sampler2D pals : filter_nearest, repeat_disable;

vec4 fx_pal(int i, float row) {
	return vec4(fx_lin(texelFetch(pals, ivec2(i, int(row + 0.5)), 0).rgb), 1.0);
}

void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	vec3 c = MODEL_MATRIX[2].xyz;
	float u = now - a.x;
	float k = clamp(u / max(b.y, 0.001), 0.0, 1.0);
	float off = clamp((u - b.y - b.z) / max(c.x, 0.001), 0.0, 1.0);
	alpha = COLOR.b * smoothstep(0.0, 0.05, u) * (1.0 - off);
	crack = COLOR.r * (1.0 - (1.0 - k) * (1.0 - k));
	wave_r = k * 0.92;
	wave_k = COLOR.g * (1.0 - smoothstep(0.0, 1.0, k));
	glow = COLOR.a;
	line_k = INSTANCE_CUSTOM.x;
	line_a = c.z;
	line_b = INSTANCE_CUSTOM.y;
	line_w = INSTANCE_CUSTOM.z;
	jag = INSTANCE_CUSTOM.w;
	seed = fx_seed(a.x, float(INSTANCE_ID));
	c_red = fx_pal(0, c.y);
	c_pink = fx_pal(1, c.y);
	c_vein = fx_pal(2, c.y);
	c_fire = fx_pal(3, c.y);
	if (c.x <= 0.0 || u < 0.0 || off >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 1.0e6);
	} else {
		vec3 f = vec3(a.y, 0.0, a.z);
		// 右手边，同 sn_art 的 fwd.cross(UP)
		vec3 s = vec3(-a.z, 0.0, a.y);
		VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + (f * VERTEX.x + s * VERTEX.z) * b.x, 1.0)).xyz;
	}
}
"""

static var VERT := {"glow": GLOW_VERT.replace("SHAPE", GLOW_SHAPE), "arc": GLOW_VERT.replace("SHAPE", ARC_SHAPE), "silk": FLOW_VERT.replace("SHAPE", SILK_SHAPE),
		"wave": FLOW_VERT.replace("SHAPE", WAVE_SHAPE), "plume": FLOW_VERT.replace("SHAPE", WAVE_SHAPE), "ground": GROUND_VERT}
