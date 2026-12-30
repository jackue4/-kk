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
var _dirty := {}               # 区域号 → 首次变脏的帧号，没轮到上传的留在表里
# 飞行预览的块已经先藏了整墙，所在区域不能推迟，否则会露空。
var urgent := {}
const BOX := Vector3(64.0, 32.0, 64.0)
const OVERDUE := 3             # 等过这么多帧的隔帧排到最前，画面外的也不会一直欠着
var _quad: ArrayMesh
## 数据纹理池：按行数分几档，载入时建好、用完还回来，玩的时候不新建也不释放纹理
## （兼容渲染器 / 手机 WebGL 在 GPU 忙的时候建 / 删纹理会让驱动同步等一帧：实测电脑兼容档每次 11.7 毫秒）
const POOL_ROWS := [4, 16, 64, 256]
var pool_counts := {4: 384, 16: 224, 64: 40, 256: 8}
var _pool := {}
## 坍塌快照用的 MultiMesh 也进池：现建要按 行数 × 256 个实例分配 GPU 缓冲（兼容渲染器里和建纹理一样会等 GPU）
var mm_pool_counts := {4: 32, 16: 24, 64: 8, 256: 2}
var _mm_pool := {}
## 弱机在房间里用：首击才建破坏世界，几百张备用纹理正好挤在打得最凶的那几秒里建。先备开头够用的，不够再一张张补，用完照旧进池留着。
## 坍塌快照的 MultiMesh 照旧备足：它只在倒楼那一帧成批借，那一帧本来就最重，不能再加上现建
var lean := false
const LEAN_TEX := {4: 32, 16: 16, 64: 4, 256: 1}
var stats := {"uploads": 0, "upload_us": 0, "quads": 0, "regions": 0, "grow": 0, "cat_us": 0, "img_us": 0, "tex_us": 0, "tex_max_us": 0, "grow_us": 0, "grow_max_us": 0, "vis_us": 0}


class Region extends RefCounted:
	var mmi: MultiMeshInstance3D
	var mm: MultiMesh
	var img: Image
	var tex: ImageTexture
	var mat: ShaderMaterial
	var rows := 0
	var n := 0
	var sent := -100           # 上一次上传是第几帧
	var keys := {}
	var org := Vector3.ZERO
	var mir: Array = []        # 邻格复制体的 MultiMeshInstance3D（材质 = mat 的复制 + 平移）


func _init() -> void:
	name = "DkRender"
	_quad = _make_quad()


# 预热和实战须提交同一套顶点通道，但房间揭幕时还没有区域、纹理池或碰撞世界。
static func _make_quad() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return quad


static func rkey_of(k: int) -> int:
	# 每次换块都要找区域。块号的横向偏移 1024 和竖向偏移 64 都能整除分组大小，直接取高位并合并偏移，省去三次脚本解码。
	return (((k >> 23) + 384) << 20) | ((((k >> 11) & 511) + 384) << 8) | (((k >> 2) & 63) + 48)


static func rorg_of(rk: int) -> Vector3:
	return Vector3(float((rk >> 20) - 512) * 64.0, float((rk & 0xFF) - 64) * 32.0, float(((rk >> 8) & 0xFFF) - 512) * 64.0)


## 换这块的四边形（空数组 = 这块现在没有面）
func set_chunk(k: int, q: PackedInt32Array) -> void:
	var rk := rkey_of(k)
	var r: Region = regions.get(rk)
	# 无面时不保留空区域。脏表和镜像必须一并释放，快照使用独立纹理不受影响。
	if q.is_empty():
		chunk_q.erase(k)
		if r != null and r.keys.erase(k):
			if r.keys.is_empty():
				_dirty.erase(rk)
				regions.erase(rk)
				stats["regions"] = regions.size()
				stats["quads"] -= r.n
				stats["mirror_inst"] -= r.mir.size()
				if r.tex != null:
					give(r.tex, r.rows)
				r.mmi.hide()
				r.mmi.queue_free()
				for mi: MultiMeshInstance3D in r.mir:
					mi.hide()
					mi.queue_free()
			elif not _dirty.has(rk):
				_dirty[rk] = Engine.get_process_frames()
		return
	if r == null:
		var t0 := Time.get_ticks_usec()
		r = _new_region(rk)
		var us := Time.get_ticks_usec() - t0
		stats["newreg_us"] = int(stats.get("newreg_us", 0)) + us
		stats["newreg_max_us"] = maxi(int(stats.get("newreg_max_us", 0)), us)
	r.keys[k] = true
	chunk_q[k] = q
	if not _dirty.has(rk):
		_dirty[rk] = Engine.get_process_frames()


func has_dirty() -> bool:
	return not _dirty.is_empty()


func waiting() -> int:
	return _dirty.size()


## 这个区域还有没传上去的改动
func pending(rk: int) -> bool:
	return _dirty.has(rk)


## 把这一帧动过的区域传上去
func flush() -> void:
	if _dirty.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for rk: int in _dirty:
		_upload(regions[rk])
	_dirty.clear()
	urgent.clear()
	stats["upload_us"] = int(stats["upload_us"]) + Time.get_ticks_usec() - t0


## 限额版。离镜头 near 米内的和预览要用的当帧全传。其余先传画面里的、近的，到 rows 行（一行 1 KB）或时限为止，
## 每帧至少传一个。far_ok = false 时远处的整帧让开，给截断那种拆不开的尖峰腾位置。
## gap：近处同一区域两次上传至少隔几帧，弱机用。连着挨打时每帧都在变，隔一帧传一次就把两帧的改动合成一次；停了一阵再挨打仍当帧传。
func flush_some(eye: Vector3, planes: Array[Plane], near: float, rows: int, until: int, far_ok := true, gap := 0) -> void:
	if _dirty.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var near2 := near * near
	var per := mirror_half * 2.0 if not mirrors.is_empty() else 0.0
	var frame := Engine.get_process_frames()
	# 积压多时单双帧轮流：一帧先还最久的，一帧先传画面里最近的。只按先后还，眼前新打的洞要排完整张表才出。
	var old_first := (frame & 1) == 1
	var keys := PackedInt64Array()
	var ranks := PackedFloat64Array()
	var sent := 0
	for rk: int in _dirty.keys():
		var r: Region = regions[rk]
		var org := r.org
		if per > 0.0:
			# 循环地图按离镜头最近的那份算远近。
			org.x -= per * roundf((org.x + 32.0 - eye.x) / per)
			org.z -= per * roundf((org.z + 32.0 - eye.z) / per)
		var d2 := eye.distance_squared_to(eye.clamp(org, org + BOX))
		if d2 <= near2 or urgent.has(rk):
			if frame - r.sent < gap and not urgent.has(rk):
				continue
			_upload(r)
			_dirty.erase(rk)
			sent += 1
			continue
		if not far_ok:
			continue
		var first := int(_dirty[rk])
		keys.append(rk)
		if old_first and frame - first > OVERDUE:
			ranks.append(float(first - frame) - 1.0)
		else:
			ranks.append(d2 if _seen(planes, AABB(org, BOX)) else d2 + 1.0e9)
	urgent.clear()
	var left := rows
	for n in keys.size():
		if n > 0 and (left <= 0 or Time.get_ticks_usec() >= until):
			break
		var best := 0
		for i in range(1, ranks.size()):
			if ranks[i] < ranks[best]:
				best = i
		var pick := int(keys[best])
		ranks[best] = INF
		var far_r: Region = regions[pick]
		_upload(far_r)
		_dirty.erase(pick)
		left -= maxi(far_r.rows, 4)
		sent += 1
	stats["held_max"] = maxi(int(stats.get("held_max", 0)), _dirty.size())
	stats["sent_max"] = maxi(int(stats.get("sent_max", 0)), sent)
	stats["upload_us"] = int(stats["upload_us"]) + Time.get_ticks_usec() - t0


static func _seen(planes: Array[Plane], box: AABB) -> bool:
	for pl: Plane in planes:
		if pl.distance_to(box.get_support(-pl.normal)) > 0.0:
			return false
	return true


## 只读，给实测归因用。区域和邻格复制体各有多少、开着多少、落在视锥里多少，一个节点一次主绘制，投影另算。
func draw_counts(planes: Array[Plane]) -> Dictionary:
	var o := {"regions": regions.size(), "regions_on": 0, "regions_seen": 0, "mirrors": 0, "mirrors_seen": 0,
		"region_rows": 0, "region_shadow": cast_shadow}
	for rk: int in regions:
		var r: Region = regions[rk]
		o["region_rows"] += r.rows
		o["mirrors"] += r.mir.size()
		if r.mmi.visible and r.n > 0:
			o["regions_on"] += 1
			if _seen(planes, r.mmi.custom_aabb):
				o["regions_seen"] += 1
		for mi: MultiMeshInstance3D in r.mir:
			if mi.visible and _seen(planes, AABB(mi.custom_aabb.position + mi.position, mi.custom_aabb.size)):
				o["mirrors_seen"] += 1
	return o


# 区域刚建时只有公共参数和原点。镜像直接按同一张表建独立材质，省去逐份通用资源复制和属性枚举。
# 不缓存参数，确保新区域沿用当前昼夜、远窗及楼体贴图，四边形纹理仍由首次上传一并绑定。
func _region_material(org: Vector3) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for u: String in common:
		mat.set_shader_parameter(u, common[u])
	mat.set_shader_parameter("dk_org", org)
	join_air(mat)
	return mat


## 有的关卡自己算环境光和雾，着色器上带着登记入口（scripts/city/city_lite.gd 的 tag），新材质要报到才跟着昼夜变
static func join_air(mat: ShaderMaterial) -> void:
	if mat.shader != null and mat.shader.has_meta("air"):
		(mat.shader.get_meta("air") as Callable).call(mat)


func _new_region(rk: int) -> Region:
	var r := Region.new()
	r.org = rorg_of(rk)
	r.mm = MultiMesh.new()
	r.mm.transform_format = MultiMesh.TRANSFORM_2D
	r.mm.mesh = _quad
	r.mat = _region_material(r.org)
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
		var mm := _region_material(r.org)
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
	r.sent = Engine.get_process_frames()
	var all := PackedInt32Array()
	for k: int in r.keys:
		var q: Variant = chunk_q.get(k)
		if q != null:
			all.append_array(q as PackedInt32Array)
	var n := all.size()
	var same_count := n == r.n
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
	# 同帧邻面重排、预览回撤可能最终仍是上次的区域。块数组可原地改，不能以引用或旧块表判定。
	# 仅同面数同档位时比对快照用的内存图与已拼好的字节，不读显存；仍按原时点刷新可见性。
	var unchanged := same_count and rows == r.rows and bytes == r.img.get_data()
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
	elif not unchanged:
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
	if not unchanged:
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


# 预建跨帧保留档位与计数。不能按池内剩余量判断完成，否则实战借出后会反复补建。
var _phase := 0
var _built := 0
var _blank: Image


func prealloc_step(us: int) -> bool:
	if _phase >= POOL_ROWS.size() * 2:
		return true
	var start := Time.get_ticks_usec()
	while _phase < POOL_ROWS.size() * 2:
		var rows: int = POOL_ROWS[_phase % POOL_ROWS.size()]
		var texture := _phase < POOL_ROWS.size()
		var count := int(pool_counts[rows] if texture else mm_pool_counts[rows])
		if lean and texture:
			count = mini(count, int(LEAN_TEX[rows]))
		var pool := _pool if texture else _mm_pool
		if not pool.has(rows):
			pool[rows] = []
		if texture and _blank == null:
			_blank = Image.create_empty(QW, rows, false, Image.FORMAT_RGBA8)
		while _built < count:
			if texture:
				pool[rows].append(ImageTexture.create_from_image(_blank))
			else:
				pool[rows].append(_new_mm(rows))
			_built += 1
			if Time.get_ticks_usec() - start >= us:
				stats["pool_ms"] = float(stats.get("pool_ms", 0.0)) + (Time.get_ticks_usec() - start) * 0.001
				return false
		_blank = null
		_built = 0
		_phase += 1
	stats["pool_ms"] = float(stats.get("pool_ms", 0.0)) + (Time.get_ticks_usec() - start) * 0.001
	return true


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
	# 超额临时借用不能永久推高池水位。
	if _mm_pool[rows].size() < int(mm_pool_counts.get(rows, 0)):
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
	if _pool[rows].size() < int(pool_counts.get(rows, 0)):
		(_pool[rows] as Array).append(tex)


## 坍塌用：这些区域现在的样子拍一份（池里拿纹理传一份），给下落副本画。返回 [[MultiMesh, 纹理, 原点, 行数], …]；用完 give 回来
func snapshot(rect: Rect2, y0: float) -> Array:
	var out: Array = []
	for rk: int in regions:
		var r: Region = regions[rk]
		if r.org.y + 32.0 < y0 or r.org.x > rect.end.x + 1.0 or r.org.x + 64.0 < rect.position.x or r.org.z > rect.end.y + 1.0 or r.org.z + 64.0 < rect.position.y:
			continue
		# 上传限额可能让这个区域还欠着，先补上，倒下去的那段才带着最新的洞。
		if _dirty.has(rk):
			_upload(r)
			_dirty.erase(rk)
		if r.n == 0:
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


# 无需创建区域或分配区域池。六个面朝向不同，避免镜头平视或翻转后，只有一张水平面被裁掉。
static func draw_sample(program: Shader, params: Dictionary, at: Vector3, shadow: bool) -> MultiMeshInstance3D:
	var q := PackedInt32Array()
	q.resize(QW)
	for side in 6:
		q[side] = (side << 16) | (3 << 19) | (1 if side % 2 == 0 else 0)
	var mat := ShaderMaterial.new()
	mat.shader = program
	for key: String in params:
		mat.set_shader_parameter(key, params[key])
	mat.set_shader_parameter("dk_org", at - Vector3.ONE * 0.5)
	mat.set_shader_parameter("dk_quads", ImageTexture.create_from_image(Image.create_from_data(QW, 1, false, Image.FORMAT_RGBA8, q.to_byte_array())))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.mesh = _make_quad()
	mm.instance_count = 6
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.custom_aabb = AABB(at - Vector3.ONE, Vector3.ONE * 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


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
