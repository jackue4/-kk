extends Node3D
## 涩谷关卡的城市：完整楼体网格 + 打坏的 8 米块换成 0.5 米体素 + 坍塌 + 瓦砾堆 + 碰撞查询。
##
## · 完整的楼：烘好的网格（一栋一段，按 64 米格子合批）。哪个块被体素化了，楼的着色器按「块状态图」把那块里的完整网格丢掉，体素网格补上；
##   楼塌了 → 楼表里这栋的「截断高」降下来，截断以上的完整网格也丢掉。所以完整网格从来不用重建。
## · 打（blast）：球扫到的块先体素化（外墙一圈 + 楼板 + 柱），球里的体素打成 9，重排网格；打掉的体素变碎块飞出去
## · 塌（结构）：按楼、按 8 米一层算剩下的承重（体素化过的块按剩下的实体素比例、没动过的算满）。某一层剩不到 TH_LAYER →
##   这层以上整体坍塌：做成一个运动体（city_collapse.gd）往下沉 + 朝弱的那边倒，沉到断口以下的部分不画，断口处喷碎块、扬尘，
##   最后在原地留一堆瓦砾（能踩）。一次最多 MAX_BODIES 个同时在塌，别的排队 —— 物理可控、开销可控。
## · 查询（关卡移动 / 镜头 / 碎块落地）：height / solid_h / solid_at / solid_ceil / solid_any，和 GridWorld 一个口径
## 故意不写 class_name：用 preload 引用。

const CityData := preload("res://scripts/city/city_data.gd")
const Vox := preload("res://scripts/city/city_voxel.gd")
const Collapse := preload("res://scripts/city/city_collapse.gd")
const Debris := preload("res://scripts/city/city_debris.gd")
const Props := preload("res://scripts/city/city_props.gd")
const SH_BLDG := preload("res://shaders/city/city_bldg.gdshader")
const SH_GROUND := preload("res://shaders/city/city_ground.gdshader")

const ST_HALF := 72            # 块状态图覆盖 ±72 块（±576 米）
const ST_Y0 := -2              # 最低一层块号（y = -16 米）
const ST_LAYERS := 40          # 到 y = 304 米
const TH_LAYER := 0.5          # 一层剩下的承重低于这个 → 以上坍塌
const TH_PIECE := 0.12         # 一块剩下的低于这个 → 这块剩的全碎掉
const MAX_BODIES := 3
const MESH_BUDGET_US := 7000   # 每帧重排体素网格最多花这么久（新体素化的块不受限：它和完整网格要同一帧换）

var d: CityData
var mobile := false
var target: Node3D             # 主角（镜头）：碎块 / 远近用
var mat_bldg: ShaderMaterial   # 完整楼（看块状态图）
var mat_vox: ShaderMaterial    # 体素块（不看）
var mat_ground: ShaderMaterial
var cut := PackedFloat32Array()        # 每栋楼的截断高（塌了以后），初值很大
var vox := {}                  # 块号 → PackedByteArray（体素化了的块）
var vcnt := {}                 # 块号 → {楼号: [原有实体素, 现在]}
var vmi := {}                  # 块号 → MeshInstance3D
var mod_cols := {}             # 块列（cx, cz）→ 列里有体素化 / 截断的块
var debris: Debris
var props: Props
var bodies: Array = []         # 正在塌的
var pending: Array = []        # 等着塌的 [楼号, 层]
var stats := {"blasts": 0, "voxelized": 0, "carved": 0, "collapses": 0, "mesh_ms": 0.0, "max_blast_ms": 0.0, "max_mesh_ms": 0.0}

var _state_img: Image
var _state_tex: ImageTexture
var _state_dirty := false
var _bdata_img: Image
var _bdata_tex: ImageTexture
var _bdata_dirty := false
var _remesh := {}              # 块号 → 1 平常 / 2 新体素化 / 3 坍塌那一下（当帧排）
var _shown := {}               # 块号 → true（体素网格已经出来、块状态图里标上了）
var _rubble := PackedFloat32Array()     # 核心 ±576 米、1 米一格：瓦砾顶的世界高（没有 = -1000）
var _rb_n := 1152
var _elev: Array = []          # 高架：[a(Vector2), b, 半宽, 顶, 底]
var _elev_hash := {}           # 16 米格 → [下标]
var _tiles_core: Array = []    # [{mi, data}]
var _blast_seed := 0


func setup(data: CityData) -> void:
	d = data
	cut.resize(d.count)
	cut.fill(1.0e6)
	_rubble.resize(_rb_n * _rb_n)
	_rubble.fill(-1000.0)
	_build_materials()
	_build_tiles()
	_build_ground()
	_build_elevated()
	debris = Debris.new()
	debris.name = "Debris"
	debris.world = self
	debris.mobile = mobile
	add_child(debris)
	props = Props.new()
	props.name = "Props"
	props.world = self
	add_child(props)
	props.build()


# ---------- 搭建 ----------

static func _compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _build_materials() -> void:
	_bdata_img = Image.create_empty(256, int(ceil(float(d.count) / 256.0)) * 3, false, Image.FORMAT_RGBAF)
	for i in d.count:
		_bdata_row(i)
	_bdata_tex = ImageTexture.create_from_image(_bdata_img)
	_state_img = Image.create_empty(ST_HALF * 2, ST_HALF * 2 * ST_LAYERS, false, Image.FORMAT_R8)
	_state_tex = ImageTexture.create_from_image(_state_img)
	mat_bldg = ShaderMaterial.new()
	mat_bldg.shader = SH_BLDG
	mat_bldg.set_shader_parameter("bdata", _bdata_tex)
	mat_bldg.set_shader_parameter("cstate", _state_tex)
	mat_bldg.set_shader_parameter("st_half", float(ST_HALF))
	mat_bldg.set_shader_parameter("st_y0", float(ST_Y0) * Vox.CS)
	mat_bldg.set_shader_parameter("st_layers", ST_LAYERS)
	mat_bldg.set_shader_parameter("use_state", true)
	mat_bldg.set_shader_parameter("srgb_in", not _compat())
	var st := _tex("res://assets/city/shibuya/shop_signs.png")
	if st != null:
		mat_bldg.set_shader_parameter("signs", st)
	mat_vox = mat_bldg.duplicate() as ShaderMaterial
	mat_vox.set_shader_parameter("use_state", false)


## 贴图：导入过的直接 load；美术刚换进来还没导入的读源文件（只在源码目录下有效）
static func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null


func _bdata_row(i: int) -> void:
	var x := i % 256
	var y := (i / 256) * 3
	_bdata_img.set_pixel(x, y, Color(d.b_base[i], d.b_top[i], d.b_floor[i], float(d.b_style[i])))
	var c := d.b_col[i]
	_bdata_img.set_pixel(x, y + 1, Color(c.r, c.g, c.b, float(d.b_seed[i]) / 255.0))
	_bdata_img.set_pixel(x, y + 2, Color(cut[i] if i < cut.size() else 1.0e6, 0.0, 0.0, 0.0))


func _build_tiles() -> void:
	for t: Dictionary in d.tiles:
		var am := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = t["pos"]
		arr[Mesh.ARRAY_NORMAL] = t["nrm"]
		arr[Mesh.ARRAY_TEX_UV2] = t["uv2"]
		if (t["pos"] as PackedVector3Array).is_empty():
			continue
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, mat_bldg)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.name = "T%s_%d_%d" % ["c" if t["core"] else "r", t["tx"], t["tz"]]
		if not t["core"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		if t["core"]:
			_tiles_core.append({"mi": mi, "data": t})


## 地面：核心 2 米网格（按 64 米分块）、外圈 8 米
func _build_ground() -> void:
	var img := Image.create_from_data(d.n, d.n, false, Image.FORMAT_RGBA8, d.ground)
	var tex := ImageTexture.create_from_image(img)
	var cls := img.duplicate() as Image
	cls.convert(Image.FORMAT_R8)        # R 通道 = 地类
	var ctex := ImageTexture.create_from_image(cls)
	mat_ground = ShaderMaterial.new()
	mat_ground.shader = SH_GROUND
	mat_ground.set_shader_parameter("gmap", tex)
	mat_ground.set_shader_parameter("gcls", ctex)
	mat_ground.set_shader_parameter("half_n", float(d.half))
	mat_ground.set_shader_parameter("n_px", float(d.n))
	mat_ground.set_shader_parameter("srgb_in", not _compat())
	var span := float(d.half)
	var tile := 128.0
	var x := -span
	while x < span - 0.1:
		var z := -span
		while z < span - 0.1:
			var near := absf(x + tile * 0.5) < 640.0 and absf(z + tile * 0.5) < 640.0
			if near:
				# 近处 2 米网格、远了换 8 米的（按块中心离镜头的距离切；两档都带一圈往下的裙边，接缝不漏天）
				_ground_tile(x, z, tile, 2.0, 0.0, GROUND_LOD_M)
				_ground_tile(x, z, tile, 8.0, GROUND_LOD_M, 0.0)
			else:
				_ground_tile(x, z, tile, 8.0, 0.0, 0.0)
			z += tile
		x += tile


const GROUND_LOD_M := 230.0

func _ground_tile(x0: float, z0: float, size: float, step: float, vis_begin: float, vis_end: float) -> void:
	var n := int(size / step)
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	pos.resize((n + 1) * (n + 1))
	nrm.resize((n + 1) * (n + 1))
	# 顶点相对块中心（可见距离按节点位置算）
	var ctr := Vector3(x0 + size * 0.5, 0.0, z0 + size * 0.5)
	for j in n + 1:
		for i in n + 1:
			var x := x0 + float(i) * step
			var z := z0 + float(j) * step
			pos[i + j * (n + 1)] = Vector3(x, d.height(x, z), z) - ctr
	for j in n + 1:
		for i in n + 1:
			var x := x0 + float(i) * step
			var z := z0 + float(j) * step
			var hx := d.height(x + 1.0, z) - d.height(x - 1.0, z)
			var hz := d.height(x, z + 1.0) - d.height(x, z - 1.0)
			nrm[i + j * (n + 1)] = Vector3(-hx, 2.0, -hz).normalized()
	var idx := PackedInt32Array()
	idx.resize(n * n * 6)
	var k := 0
	for j in n:
		for i in n:
			var a := i + j * (n + 1)
			var b := a + 1
			var c := a + n + 1
			var e := c + 1
			idx[k] = a
			idx[k + 1] = b
			idx[k + 2] = c
			idx[k + 3] = b
			idx[k + 4] = e
			idx[k + 5] = c
			k += 6
	# 裙边：四条边各往下垂 1.5 米（相邻块网格疏密不同，边上高度对不齐的缝用它挡住）
	var edges: Array = []
	for i in n:
		edges.append([i, i + 1])
		edges.append([n * (n + 1) + i + 1, n * (n + 1) + i])
		edges.append([(i + 1) * (n + 1), i * (n + 1)])
		edges.append([i * (n + 1) + n, (i + 1) * (n + 1) + n])
	for e2: Array in edges:
		var ia := int(e2[0])
		var ib := int(e2[1])
		var base := pos.size()
		pos.append(pos[ia] - Vector3(0, 1.5, 0))
		pos.append(pos[ib] - Vector3(0, 1.5, 0))
		nrm.append(nrm[ia])
		nrm.append(nrm[ib])
		idx.append_array(PackedInt32Array([ia, base, ib, ib, base, base + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, mat_ground)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.position = ctr
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = vis_begin
	mi.visibility_range_end = vis_end
	add_child(mi)


## 高架（JR 山手线 / 首都高 3 号线 / 过街天桥）：混凝土桥面 + 两侧护墙 + 桥墩。只看、能踩、不破坏
func _build_elevated() -> void:
	var segs: Array = d.props().get("elevated", [])
	if segs.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Array in segs:
		var a := Vector2(float(s[0]), float(s[1]))
		var b := Vector2(float(s[2]), float(s[3]))
		var hw := float(s[4]) * 0.5
		var top := float(s[5])
		var kind := int(s[6])
		var th := 1.6 if kind != 3 else 0.8
		var ln := a.distance_to(b)
		if ln < 0.5:
			continue
		var dn := (b - a) / ln
		var sd := Vector2(-dn.y, dn.x)
		# 两头各多出 0.4 米，接缝不漏
		var a2 := a - dn * 0.4
		var b2 := b + dn * 0.4
		_box_quad(st, a2, b2, sd, hw, top - th, top, Color(0.70, 0.69, 0.66))
		# 护墙
		var wall_h := 1.2 if kind != 1 else 1.0
		for side: float in [-1.0, 1.0]:
			var off := sd * side * (hw - 0.2)
			_box_quad(st, a2 + off, b2 + off, sd, 0.2, top, top + wall_h, Color(0.78, 0.77, 0.74))
		# 桥墩：每 22 米一对
		var t := 6.0
		while t < ln:
			var p := a + dn * t
			var gy := d.height(p.x, p.y)
			if top - th - gy > 2.0:
				for side2: float in ([-1.0, 1.0] if hw > 5.0 else [0.0]):
					var pp := p + sd * side2 * (hw - 1.4)
					_box_quad(st, pp - dn * 0.8, pp + dn * 0.8, sd, 0.8, gy - 0.5, top - th, Color(0.66, 0.65, 0.62))
					_elev_add(pp - dn * 0.8, pp + dn * 0.8, 0.8, top - th, gy - 0.5)
			t += 22.0
		_elev_add(a2, b2, hw, top + 0.0, top - th)
	var sh := Shader.new()
	sh.code = ELEV_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("srgb_in", not _compat())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.name = "Elevated"
	add_child(mi)


## 高架（铁路 / 高架路 / 天桥）：混凝土，按世界坐标画：分段的伸缩缝、雨水冲出来的竖条污渍、底下一圈湿暗、
## 桥面顶上是深色（沥青 / 道砟），护墙顶一条亮的压顶
const ELEV_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (wn.y > 0.5) {
		// 桥面 / 护墙顶
		c = c.r > 0.75 ? vec3(0.82, 0.81, 0.78) : vec3(0.30, 0.29, 0.28) * (0.85 + 0.25 * vn(wp.xz * 0.7));
	} else if (wn.y < -0.5) {
		c *= 0.85;
	} else {
		float u = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
		// 伸缩缝：每 11 米一条
		float j = abs(fract(u / 11.0) - 0.5) * 11.0;
		c *= 1.0 - 0.35 * (1.0 - smoothstep(0.03, 0.07 + fwidth(u), 5.5 - j));
		// 竖向雨痕：上面起头、往下淡
		float streak = vn(vec2(fract(u / 512.0) * 512.0 * 1.7, 0.0)) * vn(vec2(u * 0.37, 3.0));
		c *= 1.0 - 0.07 * step(0.45, streak);
		// 混凝土的斑（低频、很淡：三渲二平涂）
		c *= 0.97 + 0.04 * step(0.5, vn(vec2(u, wp.y) * 0.2));
	}
	ALBEDO = srgb_in ? pow(c, vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""


func _box_quad(st: SurfaceTool, a: Vector2, b: Vector2, sd: Vector2, hw: float, y0: float, y1: float, col: Color) -> void:
	var c := [a + sd * hw, b + sd * hw, b - sd * hw, a - sd * hw]
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for p: Vector2 in c:
		lo.append(Vector3(p.x, y0, p.y))
		hi.append(Vector3(p.x, y1, p.y))
	st.set_color(col)
	var faces := [[hi[0], hi[1], hi[2], hi[3]], [lo[3], lo[2], lo[1], lo[0]]]
	for i in 4:
		var j := (i + 1) % 4
		faces.append([lo[i], lo[j], hi[j], hi[i]])
	var mid := (lo[0] + hi[2]) * 0.5
	for f: Array in faces:
		var f0: Vector3 = f[0]
		var nv: Vector3 = (f[1] - f0).cross(f[2] - f0).normalized()
		if nv.dot((f0 + (f[2] as Vector3)) * 0.5 - mid) < 0.0:
			nv = -nv
		st.set_normal(nv)
		for v: Vector3 in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.add_vertex(v)


func _elev_add(a: Vector2, b: Vector2, hw: float, top: float, bot: float) -> void:
	var i := _elev.size()
	_elev.append([a, b, hw, top, bot])
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * hw
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * hw
	for gx in range(int(floor(lo.x / 16.0)), int(floor(hi.x / 16.0)) + 1):
		for gz in range(int(floor(lo.y / 16.0)), int(floor(hi.y / 16.0)) + 1):
			var k := Vector2i(gx, gz)
			if not _elev_hash.has(k):
				_elev_hash[k] = []
			(_elev_hash[k] as Array).append(i)


## (x, z) 上的高架：[[顶, 底], ...]
func _elev_at(x: float, z: float) -> Array:
	var e: Variant = _elev_hash.get(Vector2i(int(floor(x / 16.0)), int(floor(z / 16.0))))
	if e == null:
		return []
	var out := []
	var p := Vector2(x, z)
	for i: int in e:
		var s: Array = _elev[i]
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if p.distance_to(a + ab * t) <= float(s[2]):
			out.append([float(s[3]), float(s[4])])
	return out


# ---------- 查询（和 GridWorld 同一套口径）----------

func height(x: float, z: float) -> float:
	return d.height(x, z)


func rubble_at(x: float, z: float) -> float:
	var i := int(floor(x)) + _rb_n / 2
	var j := int(floor(z)) + _rb_n / 2
	if i < 0 or j < 0 or i >= _rb_n or j >= _rb_n:
		return -1000.0
	return _rubble[i + j * _rb_n]


static func _ck(cx: int, cy: int, cz: int) -> int:
	return Vox.key(cx, cy, cz)


static func _colk(cx: int, cz: int) -> int:
	return ((cx + 128) << 8) | (cz + 128)


## 全局体素格 (gx, gy, gz) 的值（块外邻居用；完整的块 = INTACT）
func vox_value(gx: int, gy: int, gz: int) -> int:
	var cx := gx >> 4
	var cy := gy >> 4
	var cz := gz >> 4
	var a: Variant = vox.get(_ck(cx, cy, cz))
	if a != null:
		return (a as PackedByteArray)[(gx & 15) + (gz & 15) * 16 + (gy & 15) * 256]
	var b := d.bid_px(int(floor(float(gx) * 0.5)) + d.half, int(floor(float(gz) * 0.5)) + d.half)
	if b == 0 or not d.is_core(b):
		return Vox.AIR
	var wy := float(gy) * 0.5 + 0.25
	if wy < d.b_base[b] or wy > d.b_top[b]:
		return Vox.AIR
	return Vox.BROKEN if wy > cut[b] else Vox.INTACT


## 点在不在楼 / 瓦砾 / 高架里（不含地形）
func solid_box_at(p: Vector3) -> bool:
	if p.y < rubble_at(p.x, p.z):
		return true
	var b := d.bid_at(p.x, p.z)
	if b != 0 and p.y >= d.b_base[b] and p.y < d.b_top[b]:
		if not d.is_core(b):
			return true
		if p.y < cut[b]:
			var gx := int(floor(p.x * 2.0))
			var gy := int(floor(p.y * 2.0))
			var gz := int(floor(p.z * 2.0))
			var a: Variant = vox.get(_ck(gx >> 4, gy >> 4, gz >> 4))
			if a == null:
				return true
			var v := (a as PackedByteArray)[(gx & 15) + (gz & 15) * 16 + (gy & 15) * 256]
			if v >= 1 and v <= 3:
				return true
	for e: Array in _elev_at(p.x, p.z):
		if p.y <= float(e[0]) and p.y >= float(e[1]):
			return true
	return false


func solid_at(p: Vector3) -> bool:
	return p.y < d.height(p.x, p.z) - 0.05 or solid_box_at(p)


## 体素格实不实（完整块 = 实）
func _vsolid(b: int, gx: int, gy: int, gz: int) -> bool:
	var wy := float(gy) * 0.5 + 0.25
	if wy < d.b_base[b] or wy > minf(d.b_top[b], cut[b]):
		return false
	var a: Variant = vox.get(_ck(gx >> 4, gy >> 4, gz >> 4))
	if a == null:
		return true
	var v := (a as PackedByteArray)[(gx & 15) + (gz & 15) * 16 + (gy & 15) * 256]
	return v >= 1 and v <= 3


## (x, z) 这一列：底面低于 below 的实心段里，最高那段的顶（没有 = -1e9）。另一个参数 lim 兼容 GridWorld（不用）
func solid_h(x: float, z: float, below := 1.0e9, _lim := 1.0e9) -> float:
	var best := -1.0e9
	var rb := rubble_at(x, z)
	if rb > -999.0 and d.height(x, z) < below:
		best = rb
	var b := d.bid_at(x, z)
	if b != 0 and d.b_base[b] < below:
		var top := minf(d.b_top[b], cut[b]) if d.is_core(b) else d.b_top[b]
		var gx := int(floor(x * 2.0))
		var gz := int(floor(z * 2.0))
		if not d.is_core(b) or not mod_cols.has(_colk(gx >> 4, gz >> 4)):
			if top > d.b_base[b]:
				best = maxf(best, top)
		else:
			best = maxf(best, _col_top(b, gx, gz, below, top))
	for e: Array in _elev_at(x, z):
		if float(e[1]) < below:
			best = maxf(best, float(e[0]))
	return best


func _col_top(b: int, gx: int, gz: int, below: float, top: float) -> float:
	var g_hi := int(floor((minf(below, top) - 0.001) * 2.0))
	var g_lo := int(floor(d.b_base[b] * 2.0))
	var g := g_hi
	while g >= g_lo:
		if _vsolid(b, gx, g, gz):
			# 往上找这段的顶
			var gt := g + 1
			var g_max := int(ceil(top * 2.0))
			while gt < g_max and _vsolid(b, gx, gt, gz):
				gt += 1
			return minf(float(gt) * 0.5, top)
		g -= 1
	return -1.0e9


## 头顶：above 以上第一块实心的底（没有 = 1e9）
func solid_ceil(x: float, z: float, above: float) -> float:
	var best := 1.0e9
	var b := d.bid_at(x, z)
	if b != 0:
		var top := minf(d.b_top[b], cut[b]) if d.is_core(b) else d.b_top[b]
		if d.b_base[b] >= above:
			best = d.b_base[b]
		elif top > above and d.is_core(b):
			var gx := int(floor(x * 2.0))
			var gz := int(floor(z * 2.0))
			if mod_cols.has(_colk(gx >> 4, gz >> 4)):
				var g := int(floor(above * 2.0)) + 1
				var g_max := int(ceil(top * 2.0))
				while g < g_max:
					if _vsolid(b, gx, g, gz):
						best = float(g) * 0.5
						break
					g += 1
			else:
				best = above      # 在完整楼里（不该在）：别往上顶
	for e: Array in _elev_at(x, z):
		if float(e[1]) >= above:
			best = minf(best, float(e[1]))
	return best


func solid_any(x: float, z: float, r: float) -> bool:
	for dz: float in [-r, 0.0, r]:
		for dx: float in [-r, 0.0, r]:
			if d.bid_at(x + dx, z + dz) != 0 or rubble_at(x + dx, z + dz) > -999.0:
				return true
	return not _elev_at(x, z).is_empty()


func ceil_at(_x: float, _z: float) -> float:
	return 1.0e9


## 脚在 y 的东西在 (x, z) 踩多高（碎块落地也用它）
func floor_at(x: float, z: float, y := 1.0e9) -> float:
	var h := d.height(x, z)
	return maxf(h, solid_h(x, z, (maxf(y, h) + 0.6) if y < 1.0e8 else 1.0e9))


# ---------- 破坏 ----------

## 球形爆破。返回有没有打坏楼。opts：quiet（不放表现）、chain（坍塌体砸出来的：不再引发新的整栋坍塌之外的连锁表现）
func blast(c: Vector3, r: float, power := 1.0, dir := Vector3.ZERO, opts := {}) -> bool:
	var t0 := Time.get_ticks_usec()
	r = clampf(r, 0.8, 18.0)
	# 球里有哪些核心楼（按 1 米栅格粗扫）
	var hit := {}
	var x := c.x - r
	while x <= c.x + r:
		var z := c.z - r
		while z <= c.z + r:
			var b := d.bid_at(x, z)
			if b != 0 and d.is_core(b) and c.y + r > d.b_base[b] and c.y - r < minf(d.b_top[b], cut[b]):
				hit[b] = true
			z += 1.0
		x += 1.0
	if hit.is_empty():
		return false
	_blast_seed += 1
	var removed: Array = []
	var touched := {}
	var tv := 0
	var tc := 0
	var nv := 0
	var lo := c - Vector3.ONE * (r + 0.6)
	var hi := c + Vector3.ONE * (r + 0.6)
	for cx in range(int(floor(lo.x / Vox.CS)), int(floor(hi.x / Vox.CS)) + 1):
		for cz in range(int(floor(lo.z / Vox.CS)), int(floor(hi.z / Vox.CS)) + 1):
			if absi(cx) >= ST_HALF or absi(cz) >= ST_HALF:
				continue
			for cy in range(int(floor(lo.y / Vox.CS)), int(floor(hi.y / Vox.CS)) + 1):
				if cy < ST_Y0 or cy >= ST_Y0 + ST_LAYERS:
					continue
				# 球碰不到的块（盒子的角）不体素化：挖的时候最远到 r × 1.18
				var bmin := Vector3(cx, cy, cz) * Vox.CS
				var cq := c.clamp(bmin, bmin + Vector3.ONE * Vox.CS)
				if cq.distance_to(c) > r * 1.2:
					continue
				var k := _ck(cx, cy, cz)
				if not vox.has(k):
					if not _chunk_has_core(cx, cy, cz):
						continue
					var tq := Time.get_ticks_usec()
					_voxelize(cx, cy, cz)
					tv += Time.get_ticks_usec() - tq
					nv += 1
				var tq2 := Time.get_ticks_usec()
				var n := Vox.carve(self, cx, cy, cz, vox[k], vcnt[k], c, r, _blast_seed, removed)
				tc += Time.get_ticks_usec() - tq2
				if n > 0:
					touched[k] = true
	if removed.is_empty():
		return false
	stats["carved"] = int(stats["carved"]) + removed.size()
	for k: int in touched:
		_queue_remesh_around(k)
	var td := Time.get_ticks_usec()
	if not bool(opts.get("quiet", false)):
		debris.from_voxels(removed, c, dir, power, d)
	var ts := Time.get_ticks_usec()
	# 结构
	for b: int in hit:
		_check_building(b, touched)
	var te := Time.get_ticks_usec()
	if OS.get_cmdline_user_args().has("--city-perf"):
		print("[city-blast] 体素化 %.1f（%d 块）/ 挖 %.1f / 碎块 %.1f / 结构 %.1f / 共 %.1f ms，掉 %d" % [tv / 1000.0, nv, tc / 1000.0, (ts - td) / 1000.0, (te - ts) / 1000.0, (te - t0) / 1000.0, removed.size()])
	stats["blasts"] = int(stats["blasts"]) + 1
	stats["max_blast_ms"] = maxf(float(stats["max_blast_ms"]), float(Time.get_ticks_usec() - t0) / 1000.0)
	return true


## 沿线连炸（犁沟）：每 r 米一个
func trench(a: Vector3, b: Vector3, width: float, power := 1.0) -> bool:
	var ln := a.distance_to(b)
	var n := clampi(int(ceil(ln / maxf(width * 0.8, 1.0))), 1, 24)
	var any := false
	for i in n + 1:
		var p := a.lerp(b, float(i) / float(n))
		if blast(p, width * 0.6, power, (b - a).normalized(), {"quiet": i % 2 == 1}):
			any = true
	return any


func _chunk_has_core(cx: int, cy: int, cz: int) -> bool:
	var y0 := float(cy) * Vox.CS
	var y1 := y0 + Vox.CS
	var px0 := cx * 8 + d.half
	var pz0 := cz * 8 + d.half
	for j in range(pz0, pz0 + 8):
		for i in range(px0, px0 + 8):
			var b := d.bid_px(i, j)
			if b != 0 and d.is_core(b) and d.b_base[b] < y1 and minf(d.b_top[b], cut[b]) > y0:
				return true
	return false


func _voxelize(cx: int, cy: int, cz: int) -> void:
	var k := _ck(cx, cy, cz)
	var r := Vox.voxelize(self, cx, cy, cz)
	vox[k] = r["vox"]
	var cc := {}
	for b: int in r["cnt"]:
		cc[b] = [int(r["cnt"][b]), int(r["cnt"][b])]
	vcnt[k] = cc
	mod_cols[_colk(cx, cz)] = true
	_remesh[k] = 2          # 2 = 新体素化：排在最前；网格出来那一帧才把块状态图里这块标上（完整网格那一块才藏），两边同一帧换
	stats["voxelized"] = int(stats["voxelized"]) + 1


func _set_state(cx: int, cy: int, cz: int, v: int) -> void:
	var ix := cx + ST_HALF
	var iz := cz + ST_HALF
	var iy := cy - ST_Y0
	if ix < 0 or iz < 0 or ix >= ST_HALF * 2 or iz >= ST_HALF * 2 or iy < 0 or iy >= ST_LAYERS:
		return
	_state_img.set_pixel(ix, iz + iy * ST_HALF * 2, Color8(v, 0, 0))
	_state_dirty = true


func _queue_remesh_around(k: int) -> void:
	if int(_remesh.get(k, 0)) < 1:
		_remesh[k] = 1
	if not _shown.has(k):
		_remesh[k] = 2
	var c := Vox.unkey(k)
	for o: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var n := _ck(c.x + o.x, c.y + o.y, c.z + o.z)
		if vox.has(n) and not _remesh.has(n):
			_remesh[n] = 1


## 重排体素网格。must_only：只排标了 3（坍塌那一下，不限时）的；平时 _process 按预算排：新体素化的（2）先、离镜头近的先
func _flush_remesh(must_only: bool) -> void:
	var t0 := Time.get_ticks_usec()
	var keys := _remesh.keys()
	if not must_only and keys.size() > 1:
		var cp := Vector3.ZERO
		var c3 := get_viewport().get_camera_3d() if is_inside_tree() else null
		if c3 != null:
			cp = c3.global_position
		var pri := {}
		for k: int in keys:
			var c := Vox.unkey(k)
			var dd := (Vector3(c.x, c.y, c.z) * Vox.CS + Vector3.ONE * 4.0).distance_to(cp)
			pri[k] = dd - (100000.0 if int(_remesh[k]) >= 2 else 0.0)
		keys.sort_custom(func(a: int, b: int) -> bool: return float(pri[a]) < float(pri[b]))
	for k: int in keys:
		var lvl := int(_remesh.get(k, 0))
		if must_only and lvl < 3:
			continue
		if not must_only and Time.get_ticks_usec() - t0 > MESH_BUDGET_US:
			break
		_remesh.erase(k)
		_mesh_chunk(k)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	stats["max_mesh_ms"] = maxf(float(stats["max_mesh_ms"]), ms)
	if _state_dirty:
		_state_tex.update(_state_img)
		_state_dirty = false


func _mesh_chunk(k: int) -> void:
	if not vox.has(k):
		return
	var c := Vox.unkey(k)
	var t0 := Time.get_ticks_usec()
	var m := Vox.mesh(self, c.x, c.y, c.z, vox[k])
	stats["mesh_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	if not _shown.has(k):
		_shown[k] = true
		_set_state(c.x, c.y, c.z, 255)
	var mi: MeshInstance3D = vmi.get(k)
	var pos: PackedVector3Array = m["pos"]
	if pos.is_empty():
		if mi != null:
			mi.queue_free()
			vmi.erase(k)
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = m["nrm"]
	arr[Mesh.ARRAY_TEX_UV2] = m["uv2"]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, mat_vox)
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "V%d" % k
		add_child(mi)
		vmi[k] = mi
	mi.mesh = am


# ---------- 结构 / 坍塌 ----------

## 这栋楼被打过的那几层：承重够不够
func _check_building(b: int, touched: Dictionary) -> void:
	var layers := {}
	for k: int in touched:
		var cc: Dictionary = vcnt.get(k, {})
		if cc.has(b):
			layers[Vox.unkey(k).y] = true
		# 一块剩得太少：剩的全碎（悬着的一小截不好看）
		if cc.has(b):
			var e: Array = cc[b]
			if int(e[0]) > 40 and float(e[1]) < float(e[0]) * TH_PIECE:
				_crumble(k, b)
	var top_l := int(floor((minf(d.b_top[b], cut[b]) - 0.01) / Vox.CS))
	var ys: Array = layers.keys()
	ys.sort()
	for ly: int in ys:
		if ly >= top_l and minf(d.b_top[b], cut[b]) - float(ly) * Vox.CS < 3.0:
			continue
		var r := _layer_integrity(b, ly)
		if r.x < TH_LAYER:
			_request_collapse(b, ly, Vector2(r.y, r.z))
			return


## 一层的承重比例 + 弱的方向：Vector3(比例, 弱方向 x, 弱方向 z)
func _layer_integrity(b: int, ly: int) -> Vector3:
	var x0 := d.b_box[b * 4] - d.half
	var z0 := d.b_box[b * 4 + 1] - d.half
	var x1 := d.b_box[b * 4 + 2] - d.half
	var z1 := d.b_box[b * 4 + 3] - d.half
	var tot := 0.0
	var have := 0.0
	var ctr := Vector2.ZERO
	var weak := Vector2.ZERO
	var y_mid := (float(ly) + 0.5) * Vox.CS
	if y_mid < d.b_base[b]:
		return Vector3(1.0, 0.0, 0.0)
	for cx in range(int(floor(float(x0) / Vox.CS)), int(floor(float(x1) / Vox.CS)) + 1):
		for cz in range(int(floor(float(z0) / Vox.CS)), int(floor(float(z1) / Vox.CS)) + 1):
			var w := _px_in(b, cx, cz)
			if w <= 0:
				continue
			var k := _ck(cx, ly, cz)
			var f := 1.0
			var cc: Variant = (vcnt.get(k, {}) as Dictionary).get(b)
			if cc != null and int((cc as Array)[0]) > 0:
				f = clampf(float((cc as Array)[1]) / float((cc as Array)[0]), 0.0, 1.0)
			var p := Vector2((float(cx) + 0.5) * Vox.CS, (float(cz) + 0.5) * Vox.CS)
			tot += float(w)
			have += float(w) * f
			ctr += p * float(w)
			weak += p * float(w) * (1.0 - f)
	if tot <= 0.0:
		return Vector3(1.0, 0.0, 0.0)
	ctr /= tot
	var lost := tot - have
	var wd := Vector2.ZERO
	if lost > 0.0:
		wd = weak / lost - ctr
	return Vector3(have / tot, wd.x, wd.y)


## 这栋楼在块列 (cx, cz) 里占几个像素（缓存）
var _px_cache := {}

func _px_in(b: int, cx: int, cz: int) -> int:
	var ck := Vector3i(b, cx, cz)
	var v: Variant = _px_cache.get(ck)
	if v != null:
		return int(v)
	var n := 0
	var px0 := cx * 8 + d.half
	var pz0 := cz * 8 + d.half
	for j in range(pz0, pz0 + 8):
		for i in range(px0, px0 + 8):
			if d.bid_px(i, j) == b:
				n += 1
	_px_cache[ck] = n
	return n


## 一块里这栋楼剩下的全碎成碎块
func _crumble(k: int, b: int) -> void:
	var a: PackedByteArray = vox[k]
	var c := Vox.unkey(k)
	var org := Vector3(c.x, c.y, c.z) * Vox.CS
	var removed: Array = []
	for vy in 16:
		for vz in 16:
			for vx in 16:
				var i := vx + vz * 16 + vy * 256
				var v := a[i]
				if v < 1 or v > 3:
					continue
				var p := org + (Vector3(vx, vy, vz) + Vector3(0.5, 0.5, 0.5)) * 0.5
				if d.bid_at(p.x, p.z) != b:
					continue
				a[i] = Vox.BROKEN
				removed.append([p, v, b])
	(vcnt[k][b] as Array)[1] = 0
	_queue_remesh_around(k)
	debris.from_voxels(removed, org + Vector3.ONE * 4.0, Vector3.ZERO, 0.5, d)


func _request_collapse(b: int, ly: int, weak: Vector2) -> void:
	for e: Array in pending:
		if int(e[0]) == b:
			return
	for bd: Node in bodies:
		if is_instance_valid(bd) and int(bd.get("bid")) == b:
			return
	pending.append([b, ly, weak])


func _start_collapse(b: int, ly: int, weak: Vector2) -> void:
	var cut_y := float(ly) * Vox.CS
	if cut_y >= cut[b] - 0.01:
		return
	var old_cut := minf(cut[b], d.b_top[b])
	var _t0 := Time.get_ticks_usec()
	# 坍塌体的网格：完整网格里这栋楼那一段（着色器只留截断以上）+ 截断以上已体素化的块里这栋楼的体素
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv2 := PackedVector2Array()
	for t: Dictionary in d.tiles:
		var pcs: PackedInt32Array = t["pieces"]
		var i := 0
		while i < pcs.size():
			if pcs[i + 1] == b:
				var s := pcs[i + 2]
				var n := pcs[i + 3]
				pos.append_array((t["pos"] as PackedVector3Array).slice(s, s + n))
				nrm.append_array((t["nrm"] as PackedVector3Array).slice(s, s + n))
				uv2.append_array((t["uv2"] as PackedVector2Array).slice(s, s + n))
			i += 4
	var _t1 := Time.get_ticks_usec()
	# 体素部分：直接借这几块现成的网格（坍塌体的着色器只留这栋楼的面），不重排
	var vmeshes: Array = []
	var vox_keys: Array = []
	for k: int in vox:
		var c := Vox.unkey(k)
		if c.y < ly or not (vcnt[k] as Dictionary).has(b):
			continue
		vox_keys.append(k)
		var mi0: MeshInstance3D = vmi.get(k)
		if mi0 != null and mi0.mesh != null and _shown.has(k):
			vmeshes.append(mi0.mesh)
	var snap := ImageTexture.create_from_image(_state_img.duplicate() as Image) if not _shown.is_empty() else null
	var _t2 := Time.get_ticks_usec()
	# 截断：完整网格 / 体素网格 / 查询 / 体素化都认这个高（着色器按它把截断以上藏起来，体素块慢慢重排）
	cut[b] = cut_y
	_bdata_row(b)
	_bdata_dirty = true
	for k: int in vox_keys:
		var a: PackedByteArray = vox[k]
		var c2 := Vox.unkey(k)
		var org := Vector3(c2.x, c2.y, c2.z) * Vox.CS
		# 先按 16×16 根柱子判一遍是不是这栋楼的，再只清这些柱子
		var cols := PackedInt32Array()
		for vz in 16:
			for vx in 16:
				if d.bid_at(org.x + float(vx) * 0.5 + 0.25, org.z + float(vz) * 0.5 + 0.25) == b:
					cols.append(vx + vz * 16)
		for ci in cols:
			var i2 := ci
			for vy in 16:
				var v := a[i2]
				if v >= 1 and v <= 3:
					a[i2] = Vox.AIR
				i2 += 256
		(vcnt[k][b] as Array)[1] = 0
		_queue_remesh_around(k)
		_remesh[k] = 2
	# 截断面下面那层：体素化过的块要重排（顶上露出断面）；完整的块由坍塌体留下的「封口」盖住
	var x0 := d.b_box[b * 4] - d.half
	var z0 := d.b_box[b * 4 + 1] - d.half
	var x1 := d.b_box[b * 4 + 2] - d.half
	var z1 := d.b_box[b * 4 + 3] - d.half
	for cx in range(int(floor(float(x0) / Vox.CS)), int(floor(float(x1) / Vox.CS)) + 1):
		for cz in range(int(floor(float(z0) / Vox.CS)), int(floor(float(z1) / Vox.CS)) + 1):
			mod_cols[_colk(cx, cz)] = true
			var kb := _ck(cx, ly - 1, cz)
			if vox.has(kb):
				_remesh[kb] = 2
	var _t3 := Time.get_ticks_usec()
	var _t4 := Time.get_ticks_usec()
	var body: Node3D = Collapse.new()
	body.set("world", self)
	body.set("bid", b)
	body.set("cut_y", cut_y)
	body.set("top_y", old_cut)
	body.set("weak", weak)
	add_child(body)
	body.call("build", pos, nrm, uv2, vmeshes, snap)
	bodies.append(body)
	props.on_cut(b, cut_y)
	stats["collapses"] = int(stats["collapses"]) + 1
	var _t5 := Time.get_ticks_usec()
	stats["collapse_ms"] = maxf(float(stats.get("collapse_ms", 0.0)), (_t5 - _t0) / 1000.0)
	print("[city] 坍塌开始耗时：完整片 %.1f / 借体素网格 %.1f（%d 块）/ 清体素 %.1f / 建坍塌体 %.1f ms" % [(_t1 - _t0) / 1000.0, (_t2 - _t1) / 1000.0, vox_keys.size(), (_t3 - _t2) / 1000.0, (_t5 - _t4) / 1000.0])


## 瓦砾堆：坍塌体每帧往这里堆（目标高度按体积算，cap 以内往上长）
func rubble_raise(b: int, cut_y: float, k: float, h_max: float) -> void:
	var x0 := d.b_box[b * 4] - d.half - 4
	var z0 := d.b_box[b * 4 + 1] - d.half - 4
	var x1 := d.b_box[b * 4 + 2] - d.half + 5
	var z1 := d.b_box[b * 4 + 3] - d.half + 5
	var cxm := float(x0 + x1) * 0.5
	var czm := float(z0 + z1) * 0.5
	var rx := maxf(float(x1 - x0) * 0.5, 2.0)
	var rz := maxf(float(z1 - z0) * 0.5, 2.0)
	for j in range(z0, z1):
		for i in range(x0, x1):
			var ii := i + _rb_n / 2
			var jj := j + _rb_n / 2
			if ii < 0 or jj < 0 or ii >= _rb_n or jj >= _rb_n:
				continue
			var inside := d.bid_px(i + d.half, j + d.half) == b
			var dd := Vector2((float(i) + 0.5 - cxm) / rx, (float(j) + 0.5 - czm) / rz).length()
			var f := clampf(1.0 - dd * 0.85, 0.0, 1.0)
			if not inside:
				f *= 0.45
				# 楼外只铺在空地 / 路上（别把邻楼埋了）
				if d.bid_px(i + d.half, j + d.half) != 0:
					continue
			var hsh := float(((i * 73856093) ^ (j * 19349663)) & 255) / 255.0
			var ground := d.height(float(i) + 0.5, float(j) + 0.5)
			var base := maxf(ground, cut_y) if inside else ground
			var tgt := base + h_max * k * pow(f, 0.7) * (0.75 + 0.5 * hsh)
			if f > 0.0 and tgt > _rubble[ii + jj * _rb_n]:
				_rubble[ii + jj * _rb_n] = tgt


## 瓦砾堆的高度清掉（堆沉下去以后）：和 rubble_raise 同一块范围
func rubble_clear(b: int) -> void:
	var x0 := d.b_box[b * 4] - d.half - 4
	var z0 := d.b_box[b * 4 + 1] - d.half - 4
	var x1 := d.b_box[b * 4 + 2] - d.half + 5
	var z1 := d.b_box[b * 4 + 3] - d.half + 5
	for j in range(z0, z1):
		var jj := j + _rb_n / 2
		if jj < 0 or jj >= _rb_n:
			continue
		for i in range(x0, x1):
			var ii := i + _rb_n / 2
			if ii >= 0 and ii < _rb_n:
				_rubble[ii + jj * _rb_n] = -1000.0


const HEAP_KEEP := 1.0
const HEAP_SINK := 0.45

## 坍塌收尾（city_collapse._finish 调）。12-09 晚用户：「场景中破碎的方块，1 秒后消失，节省内存开销，不要存留」→
## 瓦砾堆落定 HEAP_KEEP 秒后沉进地里、删掉，可踩的瓦砾高度一起清；原来靠瓦砾堆盖住的断口换成一层平的「断面」封顶
func collapse_done(b: int, cut_y: float, heap: Node3D, heap_h: float) -> void:
	_cap_stump(b, cut_y)
	var tw := create_tween()
	tw.tween_interval(HEAP_KEEP)
	if is_instance_valid(heap):
		tw.tween_property(heap, "position:y", -heap_h * 1.15 - 1.0, HEAP_SINK).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_heap_gone.bind(b, heap))


func _heap_gone(b: int, heap: Variant) -> void:
	rubble_clear(b)
	if is_instance_valid(heap):
		(heap as Node).queue_free()


## 断口封顶：这栋楼的占地（楼号图）按行贪心合成矩形，在 y 高铺一层朝上的「断面」（UV2.y = 3）。
## 用楼体同一个材质：截断面以下的块要是已经体素化了，着色器按块状态图把这层丢掉，体素网格自己露出断面
func _cap_stump(b: int, y: float) -> void:
	var x0 := d.b_box[b * 4]
	var z0 := d.b_box[b * 4 + 1]
	var w := d.b_box[b * 4 + 2] - x0 + 1
	var h := d.b_box[b * 4 + 3] - z0 + 1
	if w <= 0 or h <= 0:
		return
	var m := PackedByteArray()
	m.resize(w * h)
	for j in h:
		for i in w:
			m[i + j * w] = 1 if d.bid_px(x0 + i, z0 + j) == b else 0
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var tag := Vector2(float(b), 3.0)
	for j in h:
		var i := 0
		while i < w:
			if m[i + j * w] == 0:
				i += 1
				continue
			var e := i
			while e < w and m[e + j * w] == 1:
				e += 1
			var j2 := j + 1
			while j2 < h:
				var full := true
				for k in range(i, e):
					if m[k + j2 * w] == 0:
						full = false
						break
				if not full:
					break
				j2 += 1
			for jj in range(j, j2):
				for k in range(i, e):
					m[k + jj * w] = 0
			var X0 := float(x0 + i - d.half)
			var X1 := float(x0 + e - d.half)
			var Z0 := float(z0 + j - d.half)
			var Z1 := float(z0 + j2 - d.half)
			# 从上往下看顺时针 = 正面朝上
			for p: Vector3 in [Vector3(X0, y, Z0), Vector3(X1, y, Z0), Vector3(X1, y, Z1), Vector3(X0, y, Z0), Vector3(X1, y, Z1), Vector3(X0, y, Z1)]:
				pos.append(p)
				nrm.append(Vector3.UP)
				uv2.append(tag)
			i = e
	if pos.is_empty():
		return
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, mat_bldg)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.name = "Cap%d" % b
	add_child(mi)


func _process(_dt: float) -> void:
	if not _remesh.is_empty():
		_flush_remesh(false)
	if _bdata_dirty:
		_bdata_tex.update(_bdata_img)
		_bdata_dirty = false
	for i in range(bodies.size() - 1, -1, -1):
		if not is_instance_valid(bodies[i]):
			bodies.remove_at(i)
	while not pending.is_empty() and bodies.size() < MAX_BODIES:
		var e: Array = pending.pop_front()
		_start_collapse(int(e[0]), int(e[1]), e[2])


func stats_text() -> String:
	return "体素块 %d（网格 %d）· 打 %d 次 / 打掉体素 %d · 塌 %d 栋（在塌 %d，排队 %d）· 碎块 %d · 最慢一炸 %.1f ms · 最慢重排 %.1f ms" % [
		vox.size(), vmi.size(), int(stats["blasts"]), int(stats["carved"]), int(stats["collapses"]), bodies.size(), pending.size(),
		debris.live, float(stats["max_blast_ms"]), float(stats["max_mesh_ms"])]
