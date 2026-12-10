extends Node3D
## 涩谷关卡的街景：广告（大屏 / 广告牌 / 竖招牌）、路灯、红绿灯、电线杆 + 电线、行道树、斑马线 / 车道线、屋顶设备、停着的车。
## 全是 MultiMesh（一类一次绘制）；摆点是烘焙出的（meta.json 的 props），车是按车道线现摆的。
## 广告图：assets/city/shibuya/ads/ 下 wide_00..23.png（512×256）+ tall_00..15.png（128×512），启动时拼成一张图集。
##   现在是占位图（_tasks/tokyo/tools/make_ads.py 生成），美术出图后同名替换即可。
## 破坏：on_blast 把球里的灯杆 / 树 / 车 / 广告打飞或打掉；on_cut（楼塌了）把那栋楼断口以上的广告交给坍塌体（take_boards）。
## 故意不写 class_name：用 preload 引用。

const SH_BOARD := preload("res://shaders/city/city_board.gdshader")
const Cel := preload("res://scripts/city/city_cel.gd")
const ADS := "res://assets/city/shibuya/ads/"

const PROP_SHADER := """
shader_type spatial;
// 顶点色 rgb = 颜色，a < 1 = 自发光（1 - a）× 12（红绿灯亮的那盏、灯罩）
// 12-09 晚起两段式三渲二光照（scripts/city/city_cel.gd 的说明）；树冠 / 灯杆这些圆的东西明暗交界有一窄条网点
#define CEL_SOFT 0.22
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
void fragment() {
	vec3 c = srgb_in ? pow(COLOR.rgb, vec3(2.2)) : COLOR.rgb;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = c * (1.0 - COLOR.a) * 12.0;
}
"""

var world: Node3D
var board_mat: ShaderMaterial
var atlas: ImageTexture

var _boards: MultiMesh
var _board_info: Array = []        # [楼号, 世界变换, custom, 在不在]
var _frames: MultiMesh
var _kinds := {}                   # 名字 → {mm, pts: [位置], alive: PackedByteArray}
var _cars: MultiMesh
var _car_st: Array = []            # [{p, v, w, q, fly, yaw}]
var _roof: MultiMesh
var _roof_info: Array = []         # [楼号, 位置]
var _rng := RandomNumberGenerator.new()
var _prop_mat: ShaderMaterial
## 12-09 晚循环世界：街景铺满一格（1920 米）后，一种道具一整张 MultiMesh 盖全图、永远剔不掉 → 建完按 CELL 米切成格子
## （每格一张、节点放在格子中心，看不见 / 太远的格子直接不画），小东西远了不画、树远了换低模。
## 原来那张（主表）留着记账、不进场景；藏掉一个实例一律走 _hide()（主表和格子一起改）
const CELL := 240.0
var _cells := {}                   # 主表 MultiMesh → {g: [[格子的 MultiMesh（近 / 远低模）]], ci: 实例在第几格, li: 格子里第几个}


func build() -> void:
	_rng.seed = 909
	var sh := Shader.new()
	sh.code = PROP_SHADER
	_prop_mat = ShaderMaterial.new()
	_prop_mat.shader = sh
	_prop_mat.set_shader_parameter("srgb_in", not Cel.compat())
	var pr: Dictionary = world.get("d").call("props")
	_build_atlas()
	_build_boards(pr.get("boards", []))
	_build_markings(pr.get("stripes", []), pr.get("dashes", []))
	_build_kind("lamp", _lamp_mesh(), pr.get("lamps", []), true)
	_build_kind("signal", _signal_mesh(), pr.get("signals", []), true)
	_build_kind("pole", _pole_mesh(), pr.get("poles", []), true)
	_build_trees(pr.get("trees", []))
	_build_hedges(pr.get("hedges", []))
	_build_wires(pr.get("poles", []))
	_build_roof(pr.get("roof", []))
	_build_cars(pr.get("dashes", []))
	_cellize_all()


## 藏掉主表 mm 的第 i 个实例（切了格子的话格子里那个也藏）
func _hide(mm: MultiMesh, i: int) -> void:
	var z := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	mm.set_instance_transform(i, z)
	var c: Variant = _cells.get(mm)
	if c != null:
		var li: int = (c["li"] as PackedInt32Array)[i]
		for cm: MultiMesh in (c["g"] as Array)[(c["ci"] as PackedInt32Array)[i]]:
			cm.set_instance_transform(li, z)


## 各种道具多远不画（米）：手机近一点。树：TREE_NEAR 以内整模、以外低模（远到 TREE_FAR 不画）
const TREE_NEAR := 420.0
const TREE_FAR := 1500.0

func _cellize_all() -> void:
	if OS.get_cmdline_user_args().has("--city-nocell"):      # 对照开关：不切格子（一种道具一整张）
		return
	var k := 0.7 if bool(world.get("mobile")) else 1.0
	var plan := {"lamp": 650.0, "signal": 650.0, "pole": 500.0, "hedge": 450.0, "Wires": 350.0, "RoofUnits": 900.0,
			"Markings": 600.0, "BoardFrames": 900.0, "Boards": 1300.0}
	for ch: Node in get_children():
		if not (ch is MultiMeshInstance3D):
			continue
		var nm := String(ch.name)
		if nm == "tree":
			_cellize(ch as MultiMeshInstance3D, 0.0, _tree_mesh_lo(), TREE_NEAR * k, TREE_FAR * k)
		elif plan.has(nm):
			_cellize(ch as MultiMeshInstance3D, float(plan[nm]) * k)


func _cellize(mi: MultiMeshInstance3D, vis_end: float, lo_mesh: Mesh = null, lo_at := 0.0, lo_end := 0.0) -> void:
	var mm := mi.multimesh
	var n := mm.instance_count
	if n == 0:
		return
	var buckets := {}
	for i in n:
		var o := mm.get_instance_transform(i).origin
		var key := Vector2i(floori(o.x / CELL), floori(o.z / CELL))
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(i)
	var ci := PackedInt32Array()
	ci.resize(n)
	var li := PackedInt32Array()
	li.resize(n)
	var groups: Array = []
	var meshes: Array = [mm.mesh] if lo_mesh == null else [mm.mesh, lo_mesh]
	for key: Vector2i in buckets:
		var idx: Array = buckets[key]
		var ctr := Vector3((float(key.x) + 0.5) * CELL, 0.0, (float(key.y) + 0.5) * CELL)
		var g: Array = []
		for lv in meshes.size():
			var cm := MultiMesh.new()
			cm.transform_format = MultiMesh.TRANSFORM_3D
			cm.use_colors = mm.use_colors
			cm.use_custom_data = mm.use_custom_data
			cm.mesh = meshes[lv]
			cm.instance_count = idx.size()
			for j in idx.size():
				var i: int = idx[j]
				var t := mm.get_instance_transform(i)
				cm.set_instance_transform(j, Transform3D(t.basis, t.origin - ctr))
				if mm.use_colors:
					cm.set_instance_color(j, mm.get_instance_color(i))
				if mm.use_custom_data:
					cm.set_instance_custom_data(j, mm.get_instance_custom_data(i))
				if lv == 0:
					ci[i] = groups.size()
					li[i] = j
			var cmi := MultiMeshInstance3D.new()
			cmi.multimesh = cm
			cmi.material_override = mi.material_override
			cmi.cast_shadow = mi.cast_shadow
			cmi.position = ctr
			cmi.name = "%s_%d_%d%s" % [mi.name, key.x, key.y, "_lo" if lv == 1 else ""]
			if lo_mesh == null:
				cmi.visibility_range_end = vis_end
			elif lv == 0:
				cmi.visibility_range_end = lo_at
			else:
				cmi.visibility_range_begin = lo_at
				cmi.visibility_range_end = lo_end
				cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(cmi)
			g.append(cm)
		groups.append(g)
	_cells[mm] = {"g": groups, "ci": ci, "li": li}
	remove_child(mi)
	mi.queue_free()


# ---------- 广告 ----------

func _build_atlas() -> void:
	var img := Image.create_empty(2048, 2048, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.1, 0.1, 0.12))
	for i in 24:
		var src := _load_img(ADS + "wide_%02d.png" % i)
		if src != null:
			src.resize(512, 256, Image.INTERPOLATE_BILINEAR)
			img.blit_rect(src, Rect2i(0, 0, 512, 256), Vector2i((i % 4) * 512, (i / 4) * 256))
	for i in 16:
		var src := _load_img(ADS + "tall_%02d.png" % i)
		if src != null:
			src.resize(128, 512, Image.INTERPOLATE_BILINEAR)
			img.blit_rect(src, Rect2i(0, 0, 128, 512), Vector2i(i * 128, 1536))
	img.generate_mipmaps()
	atlas = ImageTexture.create_from_image(img)
	board_mat = ShaderMaterial.new()
	board_mat.shader = SH_BOARD
	board_mat.set_shader_parameter("atlas", atlas)


func _load_img(path: String) -> Image:
	if not ResourceLoader.exists(path):
		# 美术刚换进来、还没导入：直接读文件（只在编辑器 / 源码目录下有效）
		if FileAccess.file_exists(path):
			var raw := Image.load_from_file(ProjectSettings.globalize_path(path))
			if raw != null:
				raw.convert(Image.FORMAT_RGBA8)
			return raw
		return null
	var t := load(path) as Texture2D
	if t == null:
		return null
	var im := t.get_image()
	if im == null:
		return null
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _build_boards(list: Array) -> void:
	var xs: Array[Transform3D] = []
	var cs: Array[Color] = []
	var fr: Array[Transform3D] = []
	for e: Array in list:
		var b := int(e[0])
		var p := Vector3(float(e[1]), float(e[2]), float(e[3]))
		var nrm := Vector3(float(e[4]), 0.0, float(e[5])).normalized()
		var w := float(e[6])
		var h := float(e[7])
		var kind := int(e[8])
		var ad := int(e[9])
		var bright := 1.0
		if kind == 2:
			# 竖招牌：垂直于墙伸出去，两面都有
			var along := Vector3.UP.cross(nrm).normalized()
			var c := p + nrm * (w * 0.5 + 0.35)
			for sgn: float in [1.0, -1.0]:
				var z := along * sgn
				var bs := Basis(z.cross(Vector3.UP).normalized() * -1.0, Vector3.UP, z)
				bs = Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)
				var t := Transform3D(bs.scaled_local(Vector3(w, h, 1.0)), c + z * 0.11)
				xs.append(t)
				cs.append(Color(float(ad), 2.0, _rng.randf(), bright))
				_board_info.append([b, t, cs.back(), true])
			fr.append(Transform3D(Basis(Vector3.UP.cross(along).normalized(), Vector3.UP, along).scaled_local(Vector3(w + 0.15, h + 0.15, 0.12)), c))
			continue
		var bs2 := Basis(Vector3.UP.cross(nrm).normalized(), Vector3.UP, nrm)
		var t2 := Transform3D(bs2.scaled_local(Vector3(w, h, 1.0)), p + nrm * 0.2)
		xs.append(t2)
		cs.append(Color(float(ad), float(kind), _rng.randf(), bright))
		_board_info.append([b, t2, cs.back(), true])
		# 框做深一点、插进墙里：斜立面是 1 米一级的台阶，牌子贴在最外沿，框把后面的空当挡住
		var fw := 0.25 if kind != 0 else 0.6
		fr.append(Transform3D(bs2.scaled_local(Vector3(w + fw, h + fw, 1.4)), p - nrm * 0.62))
	_boards = MultiMesh.new()
	_boards.transform_format = MultiMesh.TRANSFORM_3D
	_boards.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_boards.mesh = q
	_boards.instance_count = xs.size()
	for i in xs.size():
		_boards.set_instance_transform(i, xs[i])
		_boards.set_instance_custom_data(i, cs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _boards
	mi.material_override = board_mat
	mi.name = "Boards"
	add_child(mi)
	_frames = MultiMesh.new()
	_frames.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_frames.mesh = bm
	_frames.instance_count = fr.size()
	for i in fr.size():
		_frames.set_instance_transform(i, fr[i])
	var fm := MultiMeshInstance3D.new()
	fm.multimesh = _frames
	fm.material_override = Cel.flat(Color(0.30, 0.32, 0.36))
	fm.name = "BoardFrames"
	add_child(fm)


## 楼塌了：断口以上的广告交给坍塌体（返回一张 MultiMesh，变换是世界坐标）。主表里藏掉
func take_boards(b: int, cut_y: float, _pivot: Vector3) -> MultiMesh:
	var got: Array = []
	for i in _board_info.size():
		var e: Array = _board_info[i]
		if int(e[0]) == b and bool(e[3]) and (e[1] as Transform3D).origin.y > cut_y:
			e[3] = false
			got.append(e)
			_hide(_boards, i)
	_hide_frames_of(b, cut_y)
	if got.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _boards.mesh
	mm.instance_count = got.size()
	for i in got.size():
		mm.set_instance_transform(i, got[i][1])
		mm.set_instance_custom_data(i, got[i][2])
	return mm


var _frame_owner: Array = []    # 和 _frames 一一对应：[楼号, y]

func _hide_frames_of(b: int, cut_y: float) -> void:
	# 框和牌子是同一个顺序建的（竖招牌两块牌子一个框）：按位置找最近的牌子的楼
	if _frames == null:
		return
	for i in _frames.instance_count:
		var t := _frames.get_instance_transform(i)
		if t.basis.get_scale().length() < 0.001:
			continue
		if t.origin.y > cut_y and world.get("d").call("bid_at", t.origin.x - t.basis.z.normalized().x * 0.6, t.origin.z - t.basis.z.normalized().z * 0.6) == b:
			_hide(_frames, i)


func on_cut(b: int, cut_y: float) -> void:
	for i in _roof_info.size():
		var e: Array = _roof_info[i]
		if int(e[0]) == b and (e[1] as Vector3).y > cut_y - 0.5:
			_hide(_roof, i)


## 爆点附近：广告牌碎成发光的碎片、灯杆 / 树 / 红绿灯打掉（碎块）、车掀飞
func on_blast(c: Vector3, r: float, dir: Vector3, power: float) -> void:
	var deb: Node = world.get("debris")
	for i in _board_info.size():
		var e: Array = _board_info[i]
		if not bool(e[3]):
			continue
		var t: Transform3D = e[1]
		var half := t.basis.get_scale() * 0.5
		if t.origin.distance_to(c) < r + maxf(half.x, half.y) * 0.7:
			e[3] = false
			_hide(_boards, i)
			var ad_c := Color.from_hsv(_rng.randf(), 0.6, 1.0)
			var n := int(clampf(half.x * half.y * 1.5, 4.0, 22.0))
			for k in n:
				var p := t.origin + t.basis.x.normalized() * _rng.randf_range(-half.x, half.x) + Vector3.UP * _rng.randf_range(-half.y, half.y)
				var v := (p - c).normalized() * _rng.randf_range(4.0, 12.0) + dir * 4.0 + Vector3(0, _rng.randf_range(1, 5), 0)
				var s := _rng.randf_range(0.5, 1.4)
				deb.call("piece", p, v, Vector3(s, s * 0.6, 0.08), ad_c.lerp(Color(0.1, 0.1, 0.1), _rng.randf() * 0.6), false, 0.8 if int((e[2] as Color).g) == 0 else 0.0)
	for name: String in _kinds:
		var kd: Dictionary = _kinds[name]
		var pts: PackedVector3Array = kd["pts"]
		var alive: PackedByteArray = kd["alive"]
		var mm: MultiMesh = kd["mm"]
		for i in pts.size():
			if alive[i] == 0:
				continue
			var p2 := pts[i]
			if Vector2(p2.x - c.x, p2.z - c.z).length() < r + 0.8 and c.y - p2.y < r + 6.0 and p2.y - c.y < r:
				alive[i] = 0
				_hide(mm, i)
				var green := name == "tree" or name == "hedge"
				var col := Color(0.28, 0.52, 0.2) if green else Color(0.6, 0.62, 0.64)
				for k in 6:
					var pp := p2 + Vector3(0, _rng.randf_range(0.5, 6.0), 0)
					deb.call("piece", pp, (pp - c).normalized() * _rng.randf_range(5, 12) + Vector3(0, 3, 0), Vector3(0.3, _rng.randf_range(0.8, 2.2), 0.3) if not green else Vector3.ONE * _rng.randf_range(0.6, 1.3), col)
		kd["alive"] = alive
	for i in _car_st.size():
		var cs: Dictionary = _car_st[i]
		var cp: Vector3 = cs["p"]
		var dd := cp.distance_to(c)
		if dd < r + 3.0:
			var k2 := clampf(1.0 - dd / (r + 3.0), 0.2, 1.0) * clampf(power, 0.5, 2.0)
			var v2 := ((cp - c).normalized() + Vector3(0, 0.9, 0)).normalized() * 18.0 * k2 + dir * 6.0
			cs["v"] = (cs["v"] as Vector3) + v2
			cs["w"] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 5.0 * k2
			cs["fly"] = true


func _process(dt: float) -> void:
	dt = minf(dt, 1.0 / 30.0)
	for i in _car_st.size():
		var cs: Dictionary = _car_st[i]
		if not bool(cs["fly"]):
			continue
		var v: Vector3 = cs["v"]
		v.y -= 24.0 * dt
		var p: Vector3 = (cs["p"] as Vector3) + v * dt
		var w: Vector3 = cs["w"]
		var q: Basis = cs["q"]
		if w.length_squared() > 1e-4:
			q = (Basis(w.normalized(), w.length() * dt) * q).orthonormalized()
		var fy: float = world.call("floor_at", p.x, p.z, p.y + 0.5)
		if p.y < fy:
			p.y = fy
			if v.y < -4.0:
				v = Vector3(v.x * 0.5, -v.y * 0.3, v.z * 0.5)
				w *= 0.5
			else:
				v = Vector3.ZERO
				w = Vector3.ZERO
				cs["fly"] = false
				# 落定：翻回到「随便哪面朝上」的一个稳定姿态
				q = Basis(Vector3.UP, q.get_euler().y) if absf(q.y.y) > 0.5 else q
		cs["v"] = v
		cs["w"] = w
		cs["p"] = p
		cs["q"] = q
		_cars.set_instance_transform(i, Transform3D(q, p))


# ---------- 斑马线 / 车道线 ----------

func _build_markings(stripes: Array, dashes: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# 漆是贴地的一张面（不要盒子：路面按 2 米网格起伏，盒子的侧面会露出来像一块块白砖）
	var bm := PlaneMesh.new()
	bm.size = Vector2.ONE
	mm.mesh = bm
	mm.instance_count = stripes.size() + dashes.size()
	var i := 0
	var d: Object = world.get("d")
	for e: Array in stripes:
		var x := float(e[0])
		var z := float(e[2])
		var y := float(d.call("height", x, z))
		var bs := Basis(Vector3.UP, float(e[3])).scaled_local(Vector3(float(e[5]), 1.0, float(e[4])))
		mm.set_instance_transform(i, Transform3D(bs, Vector3(x, y + 0.03, z)))
		i += 1
	for e: Array in dashes:
		var x := float(e[0])
		var z := float(e[2])
		var y := float(d.call("height", x, z))
		var bs := Basis(Vector3.UP, float(e[3])).scaled_local(Vector3(float(e[5]), 1.0, float(e[4])))
		mm.set_instance_transform(i, Transform3D(bs, Vector3(x, y + 0.03, z)))
		i += 1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var sh := Shader.new()
	sh.code = PAINT_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	m.render_priority = 1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Markings"
	add_child(mi)


## 路面的漆：白、磨损（车轮压过的地方淡一截、零星掉漆）、离地很近要往镜头拉一点防闪
const PAINT_SHADER := """
shader_type spatial;
render_mode cull_disabled;
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
varying vec3 wp;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// 12-09 晚：三渲二平涂 —— 磨损画成硬边的一块块淡斑，不要细碎的渐变
	float w = vn(wp.xz * 1.3) * 0.6 + vn(wp.xz * 5.1 + 3.0) * 0.4;
	vec3 c = vec3(0.95, 0.95, 0.94);
	c = mix(c, vec3(0.78, 0.78, 0.80), step(0.72, w) * 0.6);
	if (vn(wp.xz * 7.0) > 0.9) { c = mix(c, vec3(0.42, 0.43, 0.46), 0.4); }
	ALBEDO = srgb_in ? pow(c, vec3(2.2)) : c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""


# ---------- 灯杆 / 红绿灯 / 电线杆 / 树 ----------

func _build_kind(name: String, mesh: ArrayMesh, list: Array, align_yaw: bool) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	var pts := PackedVector3Array()
	var d: Object = world.get("d")
	for i in list.size():
		var e: Array = list[i]
		var x := float(e[0])
		var z := float(e[2])
		var p := Vector3(x, float(d.call("height", x, z)), z)
		var yaw := float(e[3]) if align_yaw else _rng.randf() * TAU
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), p))
		pts.append(p)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _prop_mat
	mi.name = name
	add_child(mi)
	var alive := PackedByteArray()
	alive.resize(list.size())
	alive.fill(1)
	_kinds[name] = {"mm": mm, "pts": pts, "alive": alive}


## 树：一张主表，建完由 _cellize_all 切格子（近处整模、远处低模）
func _build_trees(list: Array) -> void:
	if list.is_empty():
		return
	_build_kind("tree", _tree_mesh(), list, false)
	var kd: Dictionary = _kinds["tree"]
	var mm: MultiMesh = kd["mm"]
	for i in list.size():
		var t := mm.get_instance_transform(i)
		var sc := float((list[i] as Array)[3])
		mm.set_instance_transform(i, Transform3D(t.basis.scaled(Vector3.ONE * sc), t.origin))


## 绿篱：矮花坛（灰色水泥沿）+ 齐腰高的圆鼓鼓的绿篱，沿路摆，长度按烘的
func _build_hedges(list: Array) -> void:
	if list.is_empty():
		return
	_build_kind("hedge", _hedge_mesh(), list, true)
	var kd: Dictionary = _kinds["hedge"]
	var mm: MultiMesh = kd["mm"]
	for i in list.size():
		var t := mm.get_instance_transform(i)
		var ln := float((list[i] as Array)[4])
		mm.set_instance_transform(i, Transform3D(t.basis.scaled_local(Vector3(1.0, 1.0, ln)), t.origin))


## 电线：同一条路上相邻两根电线杆（30 米内）之间拉三根，带下垂
func _build_wires(list: Array) -> void:
	var xs: Array[Transform3D] = []
	var d: Object = world.get("d")
	for i in range(1, list.size()):
		var a: Array = list[i - 1]
		var b: Array = list[i]
		var pa := Vector3(float(a[0]), 0, float(a[2]))
		var pb := Vector3(float(b[0]), 0, float(b[2]))
		var dist := pa.distance_to(pb)
		if dist > 32.0 or dist < 4.0:
			continue
		pa.y = float(d.call("height", pa.x, pa.z))
		pb.y = float(d.call("height", pb.x, pb.z))
		for hgt: float in [9.6, 9.25, 8.1]:
			var segs := 5
			for k in segs:
				var t0 := float(k) / float(segs)
				var t1 := float(k + 1) / float(segs)
				var q0 := pa.lerp(pb, t0) + Vector3(0, hgt - 0.9 * sin(PI * t0) * dist / 30.0, 0)
				var q1 := pa.lerp(pb, t1) + Vector3(0, hgt - 0.9 * sin(PI * t1) * dist / 30.0, 0)
				var dv := q1 - q0
				var ln := dv.length()
				var z := dv / ln
				var xax := Vector3.UP.cross(z).normalized()
				var yax := z.cross(xax).normalized()
				xs.append(Transform3D(Basis(xax, yax, z).scaled_local(Vector3(0.035, 0.035, ln)), (q0 + q1) * 0.5))
	if xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Cel.flat(Color(0.16, 0.16, 0.20))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "Wires"
	add_child(mi)


func _build_roof(list: Array) -> void:
	var cols := [Color(0.82, 0.82, 0.8), Color(0.74, 0.7, 0.62), Color(0.55, 0.56, 0.57)]
	_roof = MultiMesh.new()
	_roof.transform_format = MultiMesh.TRANSFORM_3D
	_roof.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_roof.mesh = bm
	_roof.instance_count = list.size()
	for i in list.size():
		var e: Array = list[i]
		var p := Vector3(float(e[1]), float(e[2]) + float(e[5]) * 0.5, float(e[3]))
		_roof.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(float(e[4]), float(e[5]), float(e[6]))), p))
		_roof.set_instance_color(i, (cols[int(e[7])] as Color).darkened(_rng.randf() * 0.15))
		_roof_info.append([int(e[0]), p])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _roof
	mi.material_override = Cel.flat(Color(1.08, 1.08, 1.08), {"vcol": true})
	mi.name = "RoofUnits"
	add_child(mi)


## 停着的车：沿主路车道线（路口 360 米内）隔一段摆一辆，偏到车道里
func _build_cars(dashes: Array) -> void:
	var picks: Array = []
	for e: Array in dashes:
		var x := float(e[0])
		var z := float(e[2])
		# 路口一圈是空的（录像里怪兽来了、路口疏散了，车都停在外面的路上）
		var dl := Vector2(x, z).length()
		if dl > 360.0 or dl < 70.0 or float(e[4]) < 4.0:
			continue
		if _rng.randf() > 0.13:
			continue
		picks.append(e)
	var mesh := _car_mesh()
	_cars = MultiMesh.new()
	_cars.transform_format = MultiMesh.TRANSFORM_3D
	_cars.use_colors = true
	_cars.mesh = mesh
	_cars.instance_count = picks.size()
	var paint := [Color(0.05, 0.05, 0.06), Color(0.93, 0.93, 0.92), Color(0.92, 0.75, 0.15), Color(0.15, 0.45, 0.3), Color(0.6, 0.62, 0.66), Color(0.55, 0.08, 0.1), Color(0.2, 0.3, 0.55)]
	var d: Object = world.get("d")
	for i in picks.size():
		var e: Array = picks[i]
		var yaw := float(e[3]) + (PI if _rng.randf() < 0.5 else 0.0)
		var side := Basis(Vector3.UP, yaw).x
		var p := Vector3(float(e[0]), 0, float(e[2])) + side * 1.9
		p.y = float(d.call("height", p.x, p.z))
		var q := Basis(Vector3.UP, yaw)
		_cars.set_instance_transform(i, Transform3D(q, p))
		_cars.set_instance_color(i, paint[_rng.randi() % paint.size()])
		_car_st.append({"p": p, "v": Vector3.ZERO, "w": Vector3.ZERO, "q": q, "fly": false})
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _cars
	# 车：漆面一个硬边的高光点 + 受光侧一道亮边（动画里车的画法）
	mi.material_override = Cel.flat(Color(1.0, 1.0, 1.0), {"vcol": true, "spec": 0.7, "rim": 0.35})
	mi.custom_aabb = AABB(Vector3(-600, -50, -600), Vector3(1200, 300, 1200))
	mi.name = "Cars"
	add_child(mi)


# ---------- 小模型（基本体拼起来，顶点色）----------

class _Kit:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()

	func add(m: PrimitiveMesh, xf: Transform3D, c: Color) -> void:
		var a := m.get_mesh_arrays()
		var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var base := pos.size()
		for i in p.size():
			pos.append(xf * p[i])
			nrm.append((xf.basis * n[i]).normalized())
			col.append(c)
		for i in ix:
			idx.append(base + i)

	func box(size: Vector3, at: Vector3, c: Color) -> void:
		var b := BoxMesh.new()
		b.size = size
		add(b, Transform3D(Basis(), at), c)

	func sph(r: float, at: Vector3, c: Color, seg := 7, rg := 4) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 1.7
		m.radial_segments = seg
		m.rings = rg
		add(m, Transform3D(Basis(), at), c)

	func boxr(size: Vector3, at: Vector3, bs: Basis, c: Color) -> void:
		var b := BoxMesh.new()
		b.size = size
		add(b, Transform3D(bs, at), c)

	func cylr(r: float, h: float, at: Vector3, bs: Basis, c: Color, seg := 8) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		add(m, Transform3D(bs, at), c)

	func cyl(r: float, h: float, at: Vector3, c: Color, seg := 8) -> void:
		var m := CylinderMesh.new()
		m.top_radius = r
		m.bottom_radius = r
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		add(m, Transform3D(Basis(), at), c)

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am


func _lamp_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var grey := Color(0.58, 0.6, 0.62)
	k.cyl(0.11, 8.0, Vector3(0, 4.0, 0), grey)
	k.box(Vector3(0.12, 0.12, 2.0), Vector3(0, 7.9, 0.95), grey)
	k.box(Vector3(0.45, 0.16, 0.8), Vector3(0, 7.8, 1.9), grey)
	k.box(Vector3(0.36, 0.04, 0.66), Vector3(0, 7.70, 1.9), Color(1.0, 0.97, 0.9, 0.9))
	return k.mesh()


func _signal_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var pole := Color(0.62, 0.64, 0.66)
	var housing := Color(0.70, 0.72, 0.73)
	k.cyl(0.14, 6.2, Vector3(0, 3.1, 0), pole)
	k.box(Vector3(0.14, 0.14, 3.6), Vector3(0, 5.9, 1.8), pole)
	# 横排三灯（日本是横排）：绿灯亮
	k.box(Vector3(1.25, 0.42, 0.32), Vector3(0, 5.9, 3.3), housing)
	k.box(Vector3(0.3, 0.3, 0.05), Vector3(-0.4, 5.9, 3.47), Color(0.1, 0.85, 0.6, 0.85))
	k.box(Vector3(0.3, 0.3, 0.05), Vector3(0.0, 5.9, 3.47), Color(0.25, 0.22, 0.12))
	k.box(Vector3(0.3, 0.3, 0.05), Vector3(0.4, 5.9, 3.47), Color(0.25, 0.1, 0.1))
	# 行人灯（竖的两格）
	k.box(Vector3(0.42, 0.85, 0.28), Vector3(0, 3.1, 0.28), housing)
	k.box(Vector3(0.3, 0.3, 0.05), Vector3(0, 3.3, 0.44), Color(0.25, 0.1, 0.1))
	k.box(Vector3(0.3, 0.3, 0.05), Vector3(0, 2.9, 0.44), Color(0.2, 0.75, 0.9, 0.88))
	# 蓝色圆牌
	k.cyl(0.32, 0.04, Vector3(0, 4.2, -0.16), Color(0.15, 0.35, 0.75), 12)
	return k.mesh()


func _pole_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var conc := Color(0.66, 0.65, 0.62)
	k.cyl(0.18, 11.0, Vector3(0, 5.5, 0), conc)
	k.box(Vector3(1.8, 0.12, 0.12), Vector3(0, 9.6, 0), Color(0.4, 0.4, 0.42))
	k.box(Vector3(1.2, 0.1, 0.1), Vector3(0, 8.1, 0), Color(0.4, 0.4, 0.42))
	k.cyl(0.32, 0.9, Vector3(0.45, 7.2, 0), Color(0.55, 0.57, 0.58), 10)
	k.box(Vector3(0.36, 0.5, 0.1), Vector3(0, 2.6, 0.2), Color(0.9, 0.75, 0.2))
	return k.mesh()


## 行道树（对照录像）：细树干 + 几团圆鼓鼓的树冠，亮的黄绿 → 深绿，朝上的团偏亮
func _tree_mesh() -> ArrayMesh:
	var k := _Kit.new()
	k.cyl(0.14, 3.6, Vector3(0, 1.8, 0), Color(0.34, 0.27, 0.2), 6)
	k.cyl(0.06, 1.6, Vector3(0.35, 3.6, 0.1), Color(0.34, 0.27, 0.2), 5)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 7:
		var s := r.randf_range(1.3, 2.0)
		var p := Vector3(r.randf_range(-1.2, 1.2), r.randf_range(3.9, 6.0), r.randf_range(-1.2, 1.2))
		var up := clampf((p.y - 3.9) / 2.1, 0.0, 1.0)
		var g := Color(0.22, 0.46, 0.16).lerp(Color(0.46, 0.70, 0.22), up * 0.7 + r.randf() * 0.3)
		k.sph(s, p, g)
	return k.mesh()


## 远处的树（TREE_NEAR 以外）：同样的树干 + 三团大一点的低模树冠（~80 三角形，整模 ~560）
func _tree_mesh_lo() -> ArrayMesh:
	var k := _Kit.new()
	k.cyl(0.16, 3.8, Vector3(0, 1.9, 0), Color(0.34, 0.27, 0.2), 4)
	k.sph(2.1, Vector3(0.0, 5.3, 0.0), Color(0.40, 0.64, 0.20), 6, 3)
	k.sph(1.7, Vector3(-0.9, 4.5, 0.6), Color(0.28, 0.52, 0.18), 5, 3)
	k.sph(1.6, Vector3(0.9, 4.6, -0.5), Color(0.30, 0.55, 0.18), 5, 3)
	return k.mesh()


func _hedge_mesh() -> ArrayMesh:
	var k := _Kit.new()
	# 单位长度 1 米（沿 z），实例按长度拉
	k.box(Vector3(1.25, 0.42, 1.0), Vector3(0, 0.21, 0), Color(0.62, 0.62, 0.60))
	k.box(Vector3(1.05, 0.55, 0.98), Vector3(0, 0.66, 0), Color(0.24, 0.48, 0.18))
	k.box(Vector3(0.95, 0.16, 0.96), Vector3(0, 0.98, 0), Color(0.36, 0.62, 0.22))
	return k.mesh()


## 小轿车：车身（实例色）+ 一圈深色车窗 + 斜的前后挡风 + 车顶 + 保险杠 / 灯 / 轮子
func _car_mesh() -> ArrayMesh:
	var k := _Kit.new()
	var white := Color(1, 1, 1)
	var glass := Color(0.10, 0.12, 0.15)
	var dark := Color(0.13, 0.13, 0.14)
	# 车身下半截：中间高、前后两头低一点（引擎盖 / 后备箱）
	k.box(Vector3(1.74, 0.52, 4.3), Vector3(0, 0.62, 0), white)
	k.box(Vector3(1.70, 0.16, 1.1), Vector3(0, 0.94, 1.55), white)
	k.box(Vector3(1.70, 0.14, 0.8), Vector3(0, 0.93, -1.72), white)
	# 车舱：深色窗带 + 车顶，前后挡风斜着
	k.box(Vector3(1.56, 0.44, 1.9), Vector3(0, 1.1, -0.3), glass)
	k.box(Vector3(1.46, 0.07, 1.62), Vector3(0, 1.35, -0.35), white)
	k.boxr(Vector3(1.5, 0.05, 0.75), Vector3(0, 1.1, 0.88), Basis(Vector3.RIGHT, -0.62), glass)
	k.boxr(Vector3(1.5, 0.05, 0.6), Vector3(0, 1.1, -1.42), Basis(Vector3.RIGHT, 0.75), glass)
	# 腰线
	k.box(Vector3(1.76, 0.03, 3.6), Vector3(0, 0.78, 0), Color(0.75, 0.75, 0.75))
	# 保险杠
	k.box(Vector3(1.70, 0.26, 0.16), Vector3(0, 0.44, 2.18), dark)
	k.box(Vector3(1.70, 0.26, 0.16), Vector3(0, 0.44, -2.18), dark)
	# 灯 / 后视镜
	for sx: float in [-0.62, 0.62]:
		k.box(Vector3(0.36, 0.12, 0.05), Vector3(sx, 0.78, 2.16), Color(1, 0.97, 0.88))
		k.box(Vector3(0.34, 0.12, 0.05), Vector3(sx, 0.8, -2.16), Color(0.85, 0.08, 0.08))
		k.box(Vector3(0.12, 0.1, 0.16), Vector3(sx * 1.45, 1.0, 0.75), white)
	# 轮子（横着的圆柱）+ 轮毂
	for sx: float in [-0.80, 0.80]:
		for sz: float in [-1.38, 1.38]:
			k.cylr(0.33, 0.24, Vector3(sx, 0.33, sz), Basis(Vector3.BACK, PI * 0.5), Color(0.06, 0.06, 0.06), 12)
			k.cylr(0.18, 0.25, Vector3(sx, 0.33, sz), Basis(Vector3.BACK, PI * 0.5), Color(0.55, 0.56, 0.58), 8)
	return k.mesh()
