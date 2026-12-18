extends Node3D
## DK 通用场景破坏 · 体素四边形的画法：一个区域（8×4×8 块 = 64×32×64 米）一个 MultiMesh，一个实例 = 一个合并好的四边形。
## 实例不带变换、不带颜色：四边形码（dk_mesher.gd）按实例号排进这个区域的一张 RGBA8 数据纹理（宽 256），顶点着色器自己拆
## （shaders/destruct_kit/dk_quad.gdshaderinc）。一块重排只是换这块的那段码，flush 时把区域里各块的码接起来传一次纹理（4 字节 / 四边形），
## 不用在 CPU 上拼顶点数组、不 add_surface（涩谷老做法一块重排要拼几千个顶点 × 4 种属性再建网格）。
## 容量按 256 × 2^n 分档：档位不变就只更新纹理（ImageTexture.update），变了才重建纹理和实例数。
## 故意不写 class_name：用 preload 引用。

const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")

const QW := 256

var shader: Shader
var common := {}               # 所有区域材质都要设的 uniform（关卡给：部件栅格 / 部件表 / srgb_in …）
var cast_shadow := true
## 循环世界（涩谷）：每个区域在这些偏移处各多画一份（同一个 MultiMesh、同一张数据纹理，材质只多一个平移 uniform mirror_param）。
## 可玩范围是 ±mirror_half 的方块：偏移后离可玩范围最近也超过 mirror_range 的那份不建；建了的远过 mirror_range 不画（visibility_range）。
## 关卡的四边形着色器自己认 mirror_param（只挪画的位置，上色仍按原位置）。空 = 不复制（纽约）
var mirrors: Array[Vector3] = []
var mirror_param := "dk_shift"
var mirror_half := 0.0
var mirror_range := 1400.0
var regions := {}              # 区域号 → Region
var chunk_q := {}              # 块号 → PackedInt32Array（这块的四边形码）
var _dirty := {}
var _quad: ArrayMesh
## 数据纹理池：按行数分几档，载入时建好、用完还回来，玩的时候不新建也不释放纹理
## （兼容渲染器 / 手机 WebGL 在 GPU 忙的时候建 / 删纹理会让驱动同步等一帧：实测电脑兼容档每次 11.7 毫秒）
const POOL_ROWS := [4, 16, 64, 256]
var pool_counts := {4: 384, 16: 224, 64: 40, 256: 8}
var _pool := {}
## 坍塌快照用的 MultiMesh 也进池：现建要按 行数 × 256 个实例分配 GPU 缓冲（兼容渲染器里和建纹理一样会等 GPU）
var mm_pool_counts := {4: 32, 16: 24, 64: 8, 256: 2}
var _mm_pool := {}
var stats := {"uploads": 0, "upload_us": 0, "quads": 0, "regions": 0, "grow": 0, "cat_us": 0, "img_us": 0, "tex_us": 0, "tex_max_us": 0, "grow_us": 0, "grow_max_us": 0, "vis_us": 0}


class Region extends RefCounted:
	var mmi: MultiMeshInstance3D
	var mm: MultiMesh
	var img: Image
	var tex: ImageTexture
	var mat: ShaderMaterial
	var rows := 0
	var n := 0
	var keys := {}
	var org := Vector3.ZERO
	var mir: Array = []        # 邻格复制体的 MultiMeshInstance3D（材质 = mat 的复制 + 平移）


func _init() -> void:
	name = "DkRender"
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_quad = ArrayMesh.new()
	_quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)


static func rkey_of(k: int) -> int:
	return ((((Grid.kx(k) >> 3) + 512) << 20) | (((Grid.kz(k) >> 3) + 512) << 8) | ((Grid.ky(k) >> 2) + 64))


static func rorg_of(rk: int) -> Vector3:
	return Vector3(float((rk >> 20) - 512) * 64.0, float((rk & 0xFF) - 64) * 32.0, float(((rk >> 8) & 0xFFF) - 512) * 64.0)


## 换这块的四边形（空数组 = 这块现在没有面）
func set_chunk(k: int, q: PackedInt32Array) -> void:
	var rk := rkey_of(k)
	var r: Region = regions.get(rk)
	if r == null:
		var t0 := Time.get_ticks_usec()
		r = _new_region(rk)
		var us := Time.get_ticks_usec() - t0
		stats["newreg_us"] = int(stats.get("newreg_us", 0)) + us
		stats["newreg_max_us"] = maxi(int(stats.get("newreg_max_us", 0)), us)
	r.keys[k] = true
	if q.is_empty():
		chunk_q.erase(k)
	else:
		chunk_q[k] = q
	_dirty[rk] = true


func has_dirty() -> bool:
	return not _dirty.is_empty()


## 把这一帧动过的区域传上去
func flush() -> void:
	if _dirty.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for rk: int in _dirty:
		_upload(regions[rk])
	_dirty.clear()
	stats["upload_us"] = int(stats["upload_us"]) + Time.get_ticks_usec() - t0


func _new_region(rk: int) -> Region:
	var r := Region.new()
	r.org = rorg_of(rk)
	r.mm = MultiMesh.new()
	r.mm.transform_format = MultiMesh.TRANSFORM_2D
	r.mm.mesh = _quad
	r.mat = ShaderMaterial.new()
	r.mat.shader = shader
	for u: String in common:
		r.mat.set_shader_parameter(u, common[u])
	r.mat.set_shader_parameter("dk_org", r.org)
	r.mmi = MultiMeshInstance3D.new()
	r.mmi.multimesh = r.mm
	r.mmi.material_override = r.mat
	r.mmi.custom_aabb = AABB(r.org - Vector3(1, 1, 1), Vector3(66, 34, 66))
	r.mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.mmi.visible = false
	add_child(r.mmi)
	for off: Vector3 in mirrors:
		var c := r.org + Vector3(32.0, 16.0, 32.0) + off
		# 离可玩范围（±mirror_half 的方块）最近的点
		var near := Vector2(c.x - clampf(c.x, -mirror_half, mirror_half), c.z - clampf(c.z, -mirror_half, mirror_half)).length()
		if near > mirror_range + 48.0:
			continue
		var mm := r.mat.duplicate() as ShaderMaterial
		mm.set_shader_parameter(mirror_param, off)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = r.mm
		mi.material_override = mm
		mi.position = off
		mi.custom_aabb = r.mmi.custom_aabb
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = mirror_range
		mi.visible = false
		add_child(mi)
		r.mir.append(mi)
	regions[rk] = r
	stats["regions"] = regions.size()
	stats["mirror_inst"] = int(stats.get("mirror_inst", 0)) + r.mir.size()
	return r


func _upload(r: Region) -> void:
	var t0 := Time.get_ticks_usec()
	var all := PackedInt32Array()
	for k: int in r.keys:
		var q: Variant = chunk_q.get(k)
		if q != null:
			all.append_array(q as PackedInt32Array)
	var n := all.size()
	stats["quads"] = int(stats["quads"]) - r.n + n
	r.n = n
	if n == 0:
		r.mmi.visible = false
		for mi0: MultiMeshInstance3D in r.mir:
			mi0.visible = false
		r.mm.visible_instance_count = 0
		return
	var rows := rows_for(n)
	all.resize(rows * QW)
	var bytes := all.to_byte_array()
	var t1 := Time.get_ticks_usec()
	stats["cat_us"] += t1 - t0
	if rows != r.rows:
		if r.tex != null:
			give(r.tex, r.rows)
		r.rows = rows
		r.img = Image.create_from_data(QW, rows, false, Image.FORMAT_RGBA8, bytes)
		r.tex = take(rows)
		r.tex.update(r.img)
		r.mat.set_shader_parameter("dk_quads", r.tex)
		for mi1: MultiMeshInstance3D in r.mir:
			(mi1.material_override as ShaderMaterial).set_shader_parameter("dk_quads", r.tex)
		r.mm.instance_count = rows * QW
		stats["grow"] = int(stats["grow"]) + 1
		var tg := Time.get_ticks_usec() - t1
		stats["grow_us"] += tg
		stats["grow_max_us"] = maxi(stats["grow_max_us"], tg)
	else:
		r.img.set_data(QW, rows, false, Image.FORMAT_RGBA8, bytes)
		var t2 := Time.get_ticks_usec()
		stats["img_us"] += t2 - t1
		r.tex.update(r.img)
		var tt := Time.get_ticks_usec() - t2
		stats["tex_us"] += tt
		stats["tex_max_us"] = maxi(stats["tex_max_us"], tt)
	var t3 := Time.get_ticks_usec()
	r.mm.visible_instance_count = n
	r.mmi.visible = true
	for mi2: MultiMeshInstance3D in r.mir:
		mi2.visible = true
	stats["vis_us"] += Time.get_ticks_usec() - t3
	stats["uploads"] = int(stats["uploads"]) + 1


## n 个四边形要几行（按池子的档往上取）
static func rows_for(n: int) -> int:
	var need := maxi(1, (n + QW - 1) / QW)
	for r: int in POOL_ROWS:
		if r >= need:
			return r
	var rows := 512
	while rows < need:
		rows <<= 1
	return rows


## 建池（载入时调一次）
func prealloc() -> void:
	var t0 := Time.get_ticks_usec()
	for rows: int in pool_counts:
		var arr: Array = _pool.get(rows, [])
		var img := Image.create_empty(QW, rows, false, Image.FORMAT_RGBA8)
		for i in int(pool_counts[rows]):
			arr.append(ImageTexture.create_from_image(img))
		_pool[rows] = arr
	for rows: int in mm_pool_counts:
		var marr: Array = _mm_pool.get(rows, [])
		for i in int(mm_pool_counts[rows]):
			marr.append(_new_mm(rows))
		_mm_pool[rows] = marr
	stats["pool_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0


func _new_mm(rows: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.mesh = _quad
	mm.instance_count = rows * QW
	mm.visible_instance_count = 0
	return mm


## 快照用的 MultiMesh：池里拿（池空了才现建，记 mm_new），用完 give_mm 还回来
func take_mm(rows: int) -> MultiMesh:
	var arr: Array = _mm_pool.get(rows, [])
	if not arr.is_empty():
		return arr.pop_back()
	stats["mm_new"] = int(stats.get("mm_new", 0)) + 1
	return _new_mm(rows)


func give_mm(mm: MultiMesh, rows: int) -> void:
	mm.visible_instance_count = 0
	if not _mm_pool.has(rows):
		_mm_pool[rows] = []
	(_mm_pool[rows] as Array).append(mm)


## 从池里拿一张 rows 行的数据纹理（池空了才现建，记 tex_new）
func take(rows: int) -> ImageTexture:
	var arr: Array = _pool.get(rows, [])
	if not arr.is_empty():
		return arr.pop_back()
	stats["tex_new"] = int(stats.get("tex_new", 0)) + 1
	stats["tex_new_%d" % rows] = int(stats.get("tex_new_%d" % rows, 0)) + 1
	return ImageTexture.create_from_image(Image.create_empty(QW, rows, false, Image.FORMAT_RGBA8))


func give(tex: ImageTexture, rows: int) -> void:
	if not _pool.has(rows):
		_pool[rows] = []
	(_pool[rows] as Array).append(tex)


## 坍塌用：这些区域现在的样子拍一份（池里拿纹理传一份），给下落副本画。返回 [[MultiMesh, 纹理, 原点, 行数], …]；用完 give 回来
func snapshot(rect: Rect2, y0: float) -> Array:
	var out: Array = []
	for rk: int in regions:
		var r: Region = regions[rk]
		if r.n == 0:
			continue
		if r.org.y + 32.0 < y0 or r.org.x > rect.end.x + 1.0 or r.org.x + 64.0 < rect.position.x or r.org.z > rect.end.y + 1.0 or r.org.z + 64.0 < rect.position.y:
			continue
		var t0 := Time.get_ticks_usec()
		var mm := take_mm(r.rows)
		mm.visible_instance_count = r.n
		var t1 := Time.get_ticks_usec()
		var tex := take(r.rows)
		tex.update(r.img)
		var t2 := Time.get_ticks_usec()
		stats["snap_mm_us"] = int(stats.get("snap_mm_us", 0)) + (t1 - t0)
		stats["snap_tex_us"] = int(stats.get("snap_tex_us", 0)) + (t2 - t1)
		stats["snaps"] = int(stats.get("snaps", 0)) + 1
		out.append([mm, tex, r.org, r.rows])
	return out


## 预热：着色器头一回画要现编（兼容渲染器尤其卡），载入时在镜头前画一帧
func make_warm_mesh() -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.mesh = _quad
	mm.instance_count = QW
	var q := PackedInt32Array()
	q.resize(QW)
	q[0] = (2 << 16) | (3 << 19) | (7 << 10) | (7 << 13)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for u: String in common:
		mat.set_shader_parameter(u, common[u])
	mat.set_shader_parameter("dk_quads", ImageTexture.create_from_image(Image.create_from_data(QW, 1, false, Image.FORMAT_RGBA8, q.to_byte_array())))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(Vector3(-1.0e4, -1.0e4, -1.0e4), Vector3(2.0e4, 2.0e4, 2.0e4))
	return mi
