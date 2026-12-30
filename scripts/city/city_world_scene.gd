extends "res://scripts/city/city_world_base.gd"
## 涩谷城市世界的第 2 层（PF-55e 从 city_world.gd 拆出，只搬代码）：循环世界的邻格复制体、楼体渲染（完好版材质、DK 挨打象限换材质）、
## Web / 手机档外圈楼合并网格与远景 LOD（PF-52c）、搭建（材质、楼块、地面、高架）。层次和规则见 city_world_base.gd 开头。
## 故意不写 class_name。

# ---------- 循环世界的邻格复制体 ----------

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")

# PF-148：只挡城市几何父级，不能改子格的可见性。预热期间远景切换和房间破坏仍会更新子格。
var _warm_cover := Callable()


func pause_room_draws(covered: Callable) -> void:
	if not is_visible_in_tree() or not covered.is_valid() or not covered.call():
		return
	_warm_cover = covered
	# 退房时旧预热还在收尾，淡出也可能晚于本帧逻辑。离树及绘制前都要能独立恢复。
	tree_exiting.connect(resume_room_draws)
	RenderingServer.frame_pre_draw.connect(_check_room_cover)
	hide()


func _check_room_cover() -> void:
	if not _warm_cover.is_valid() or not _warm_cover.call():
		resume_room_draws()


func resume_room_draws() -> void:
	# 已经提前恢复或进入时本就不可见的节点，不能被旧预热再次强制显示。
	if not RenderingServer.frame_pre_draw.is_connected(_check_room_cover):
		return
	RenderingServer.frame_pre_draw.disconnect(_check_room_cover)
	tree_exiting.disconnect(resume_room_draws)
	_warm_cover = Callable()
	show()


func _build_mirrors() -> void:
	if d.period <= 0.0 or OS.get_cmdline_user_args().has("--city-nomirror"):
		return
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx != 0 or dz != 0:
				_mirror_offsets.append(Vector3(float(dx) * d.period, 0.0, float(dz) * d.period))
	# 继续复用每象限两张大网格，避免每个邻格重画数百个地块；实际副本按镜头距离挂载。
	# PF-89：四个象限的中间数据改成「建完一个象限、放掉、再建下一个」。原来 4 个 SurfaceTool 一起装满（每个约 2.3 万顶点，
	# SurfaceTool::Vertex 约 160 字节、容量按 2 倍长到 32768）再统一提交，加上四象限楼体数组同时在，
	# 这一段是进图末尾的临时峰值（估算约 25 MB）。逐象限做以后同时只有一个象限的中间数据（估算约 7 MB）。
	# 每个象限收到的格子、顺序、变换都和原来一样，提交出来的网格逐字节相同。--pf89-baseline(-mirror)：旧路径。
	var pf89 := not CityData.pf89_base("mirror")
	var bq: Array = []
	var gq: Array = []
	var gtiles: Array = []
	var ground_count := PackedInt32Array([0, 0, 0, 0])
	for i in 4:
		bq.append([] if pf89 else [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()])
		gq.append(null if pf89 else SurfaceTool.new())
		gtiles.append([])
		_mirror_parts.append([])
		_mirror_props.append([])
		_mirror_bounds.append(AABB())
	# 一次按原序分组，免得四个象限各自扫完整楼表。默认只借用格子引用，不提前合并大数组。
	for t: Dictionary in d.tiles:
		var pos: PackedVector3Array = t["pos"]
		if pos.is_empty():
			continue
		var q := _quad_of(pos[0].x, pos[0].z)
		if pf89:
			(bq[q] as Array).append(t)
		else:
			_acc_tile(bq[q], t)
	for ch: Node in get_children():
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name)
		if nm.begins_with("G") and nm.ends_with("_8"):
			var q := _quad_of(mi.position.x, mi.position.z)
			if pf89:
				(gtiles[q] as Array).append(mi)
			else:
				(gq[q] as SurfaceTool).append_from(mi.mesh, 0, Transform3D(Basis(), mi.position))
			ground_count[q] += 1
		elif not nm.begins_with("T") and not nm.begins_with("G"):
			_index_mirror_prop(mi)
	for q in 4:
		var acc: Array = _merge_mirror_tiles(bq[q]) if pf89 else bq[q]
		if not (acc[0] as PackedVector3Array).is_empty():
			var bm := _render_mesh(acc[0], acc[1], acc[2], mat_bldg)
			_mirror_parts[q].append(bm)
			_expand_mirror_bounds(q, bm.get_aabb())
		else:
			_mirror_parts[q].append(null)
		# 及时放掉本象限格子引用和合并数组，不与地面提交的临时数据叠加。基线保留旧的生命周期。
		if pf89:
			bq[q] = []
			acc = []
		if ground_count[q] > 0:
			if pf89:
				gq[q] = SurfaceTool.new()
				for gmi: MeshInstance3D in gtiles[q]:
					(gq[q] as SurfaceTool).append_from(gmi.mesh, 0, Transform3D(Basis(), gmi.position))
			var gm: ArrayMesh = (gq[q] as SurfaceTool).commit()
			if pf89:
				gq[q] = null
			gm.surface_set_material(0, mat_ground)
			_mirror_parts[q].append(gm)
			_expand_mirror_bounds(q, gm.get_aabb())
	for ch: Node in props.get_children():
		if ch is GeometryInstance3D and ch.name != &"Cars":
			_index_mirror_prop(ch as GeometryInstance3D)
	if not _lazy_mirrors:
		_tick_mirrors(Vector3.ZERO, true)


# 逐格从容器取出打包数组再写回会反复交接整段数据，漏写回还会导致接缝缺楼。
# 在局部数组中连续追加，本象限全部就绪后才交给网格提交。
static func _merge_mirror_tiles(tiles: Array) -> Array:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv2 := PackedVector2Array()
	for t: Dictionary in tiles:
		pos.append_array(t["pos"])
		nrm.append_array(t["nrm"])
		uv2.append_array(t["uv2"])
	return [pos, nrm, uv2]


## 把一格楼体的顶点 / 法线 / UV2 追加进象限累加器 acc = [pos, nrm, uv2]（Packed 数组取出来是副本，追加完要写回）
static func _acc_tile(acc: Array, t: Dictionary) -> void:
	var pos: PackedVector3Array = acc[0]
	var nrm: PackedVector3Array = acc[1]
	var uv2: PackedVector2Array = acc[2]
	pos.append_array(t["pos"])
	nrm.append_array(t["nrm"])
	uv2.append_array(t["uv2"])
	acc[0] = pos
	acc[1] = nrm
	acc[2] = uv2


## 邻格复制体挂多远：平时到雾（MIRROR_FOG_M）；稳帧套件收画面（perf_steps 的「远处邻格的复制体」）时只到 MIRROR_NEAR
func _mirror_reach() -> float:
	return MIRROR_NEAR if _mirror_cut else MIRROR_FOG_M


## DK 接上以后（use_dk）：主格的楼格被 DK 换成 DK 材质（挨打 / 塌了），就把同象限的邻格楼体也换成 DK 材质。
## 由 city_world._process 每 0.4 秒调一次；四个象限都换过就不再扫
func _dk_mark_damage() -> void:
	if _mat_dk == null or _damaged_quadrants.size() >= 4:
		return
	for e: Dictionary in _tiles_core:
		var mi: MeshInstance3D = e["mi"]
		if not is_instance_valid(mi) or mi.material_override != _mat_dk:
			continue
		var q: int = _tile_quadrants.get(mi, _quad_of(mi.get_aabb().get_center().x, mi.get_aabb().get_center().z))
		if _damaged_quadrants.has(q):
			continue
		_damaged_quadrants[q] = true
		for key: Vector3i in _mirror_static:
			if key.y == q:
				var building := (_mirror_static[key] as Node3D).get_node_or_null("Building") as MeshInstance3D
				if building != null:
					building.material_override = _mat_dk


func _expand_mirror_bounds(q: int, box: AABB) -> void:
	var merged := _mirror_bounds[q]
	_mirror_bounds[q] = merged.merge(box) if merged.has_surface() else box


func _index_mirror_prop(src: GeometryInstance3D) -> void:
	var box := src.transform * src.get_aabb()
	var center := box.get_center()
	var q := _quad_of(center.x, center.z)
	_mirror_props[q].append(src)
	_expand_mirror_bounds(q, box)


func _tick_mirrors(camera_pos: Vector3, eager := false) -> void:
	if not eager:
		_tick_far_lod(camera_pos)
	if _mirror_offsets.is_empty() or (not _lazy_mirrors and not eager):
		return
	var moved := eager or (_mirror_camera != camera_pos if _pf52d_base
			else _mirror_camera.distance_squared_to(camera_pos) >= MIRROR_TICK_MOVE_M * MIRROR_TICK_MOVE_M)
	if not moved and not _mirror_fill_pending:
		return
	if moved:
		_mirror_camera = camera_pos
	_mirror_fill_pending = false
	var budget := 32 if not eager else 0x7fffffff
	for i in _mirror_offsets.size():
		var off := _mirror_offsets[i]
		for q in 4:
			var id := Vector3i(i, q, 0)
			var holder: Node3D = _mirror_static.get(id)
			if moved:
				var box := _mirror_bounds[q]
				box.position += off
				var box_d2 := _distance_sq_to_box(box, camera_pos)
				var needed := eager or box_d2 <= _mirror_reach() * _mirror_reach()
				if needed and holder == null:
					holder = _start_mirror_quadrant(q, off)
					_mirror_static[id] = holder
				elif not needed and holder != null:
					holder.hide()
					holder.queue_free()
					_mirror_static.erase(id)
					continue
				if _bldg_lod and holder != null:
					_mirror_far(holder, q, box_d2)
			if holder == null:
				continue
			var next := int(holder.get_meta(&"next_prop", 0))
			var sources: Array = _mirror_props[q]
			var end := mini(next + budget, sources.size())
			_mirror_fill_pending = _mirror_fill_pending or end < sources.size()
			if end == next:
				continue
			for j in range(next, end):
				_copy_mirror(sources[j], holder)
			holder.set_meta(&"next_prop", end)
			budget -= end - next


func _start_mirror_quadrant(q: int, off: Vector3) -> Node3D:
	var holder := Node3D.new()
	holder.position = off
	add_child(holder)
	for i in _mirror_parts[q].size():
		var mesh: Mesh = _mirror_parts[q][i]
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if i == 0:
			mi.name = "Building"
			if _mat_dk != null and (_mat_intact == null or _damaged_quadrants.has(q)):
				# DK 接上以后：挨过打的象限（或没有完好版材质的对照档）邻格楼体用 DK 材质（按 DK 块状态 / 截断藏）
				mi.material_override = _mat_dk
			elif _mat_intact != null and not _damaged_quadrants.has(q):
				mi.material_override = _mat_intact
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
	return holder


func _copy_mirror(src: GeometryInstance3D, parent: Node3D) -> GeometryInstance3D:
	var copy: GeometryInstance3D
	if src is MultiMeshInstance3D:
		var mm := MultiMeshInstance3D.new()
		mm.multimesh = (src as MultiMeshInstance3D).multimesh
		copy = mm
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = (src as MeshInstance3D).mesh
		copy = mi
	copy.material_override = src.material_override
	copy.cast_shadow = src.cast_shadow
	copy.visibility_range_begin = src.visibility_range_begin
	copy.visibility_range_end = src.visibility_range_end
	copy.custom_aabb = src.custom_aabb
	copy.transform = src.transform
	parent.add_child(copy)
	return copy


## PF-55h D：远景材质的 far_win。length(VERTEX) ≥ 0 > -1，smoothstep 恒为 1（= 旧 CITY_FAR 的 wf = 1.0）。
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const PF55H_FAR_ALL_WIN := Vector2(-2.0, -1.0)


## PF-55h 对照开关：--pf55h-baseline 两项（C / D）全走旧路径；--pf55h-baseline-c / -d 只让那一项走旧路径。
static func _pf55h_base(args: PackedStringArray, item: String) -> bool:
	# 总开关与单项对照需共用PF-55h 的取值。
	return PerfFlags.baseline("PF-55h", args) or args.has("--pf55h-baseline-" + item)


## 楼格平时挂完好版材质；DK 换块 / 截断时由 DK 换成 city_bldg_dk 的材质（city_dk.gd），这里不再换。
## PF-112：完好主格和镜像的楼表、招牌、颜色、窗户距离都一致，直接共用一份材质，保留空引用表示关闭优化的对照档。
func _init_building_render() -> void:
	var args := OS.get_cmdline_user_args()
	# 总开关与单项对照需共用PF-52a 的取值。
	_lazy_mirrors = not (PerfFlags.baseline("PF-52a", args) or args.has("--pf52a-no-mirrors"))
	# 总开关与单项对照需共用PF-52d 的取值。
	_pf52d_base = PerfFlags.baseline("PF-52d", args)
	# 总开关与单项对照需共用PF-52a 的取值。
	if PerfFlags.baseline("PF-52a", args) or args.has("--pf52a-no-shader"):
		return
	_mat_intact = mat_bldg
	_init_far_lod(args)
	_warm_building_variants.call_deferred()


## 依赖完好 / 裁切材质的切换记录，PF-52a 对照关闭完好材质时也关远景合批。
func _init_far_lod(args: PackedStringArray) -> void:
	# 桌面默认不淡出窗户，显式选档才覆盖；PF-52c 对照仍关闭这条路径。
	var default_m: float = FAR_WIN_M if mobile else 0.0
	_far_win_m = float(Quality.value("far_win", default_m))
	# 总开关与单项对照需共用PF-52c 的取值。
	_bldg_lod = _far_win_m > 0.0 and _mat_intact != null and not PerfFlags.baseline("PF-52c", args)
	if not _bldg_lod:
		return
	var win := Vector2(_far_win_m - FAR_WIN_FADE_M, _far_win_m)
	mat_bldg.set_shader_parameter("far_win", win)
	if not _pf55h_base(args, "d"):
		# PF-55h D：远景不再单编一份 CITY_FAR 着色器，直接用完好版那份 Shader（同一组 GL 程序），far_win 设成恒为 1：
		# smoothstep(-2, -1, length(VERTEX)) 对所有片元都是 1，细节段整段跳过、只算 far_wall，和 CITY_FAR 是同一个函数。
		_mat_far = _mat_intact.duplicate() as ShaderMaterial
		_mat_far.shader = _mat_intact.shader
		Warm.CityLite.join(_mat_far)
		_mat_far.set_shader_parameter("far_win", PF55H_FAR_ALL_WIN)
		for uniform_name: String in ["bdata", "signs", "srgb_in", "hb_center", "hb_center_on", "hb_book", "hb_stock", "front_t", "front_on"]:
			_mat_far.set_shader_parameter(uniform_name, mat_bldg.get_shader_parameter(uniform_name))
		return
	# --pf55h-baseline(-d)：旧路径，另编一份 CITY_FAR 的 Shader
	var defines := ""
	for name: String in Warm.CITY_BUILDING_LITE_VARIANTS:
		defines += "#define %s\n" % name
	var far_shader := Shader.new()
	far_shader.code = defines + SH_BLDG.code
	_mat_far = mat_bldg.duplicate() as ShaderMaterial
	Warm.CityLite.tag(far_shader)
	_mat_far.shader = far_shader
	Warm.CityLite.join(_mat_far)
	for uniform_name: String in ["bdata", "signs", "srgb_in", "hb_center", "hb_center_on", "hb_book", "hb_stock", "front_t", "front_on"]:
		_mat_far.set_shader_parameter(uniform_name, mat_bldg.get_shader_parameter(uniform_name))


func _warm_building_variants() -> void:
	var tree := get_tree()
	if tree == null or DisplayServer.get_name() == "headless":
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		await tree.process_frame
		if not is_inside_tree():
			return
		camera = get_viewport().get_camera_3d()
	if camera == null or _building_tiles.is_empty():
		return
	var tile: MeshInstance3D = _building_tiles[0]
	var center := tile.mesh.get_aabb().get_center()
	# 用真实楼格的顶点布局、日光和深度状态，在进图遮罩内实际绘制完好版（和手机档的远景变体）。
	var sample := MeshInstance3D.new()
	sample.mesh = tile.mesh
	sample.scale = Vector3.ONE * 0.015
	add_child(sample)
	var forward := -camera.global_basis.z
	sample.global_position = camera.global_position + forward * maxf(camera.near + 4.0, 8.0) - center * 0.015
	# 2026-12-12 删老体素破坏：原来的裁切版（mat_bldg 带 discard）只有老系统会画，和完好版并成同一份着色器，样本只画完好版一次。
	# DK 的完整楼变体（city_bldg_dk）和体素四边形由 city_dk.warm 在镜头前摆一帧。
	var mats: Array[ShaderMaterial] = [_mat_intact]
	# PF-52c：Web / 手机档再画一次远景变体，桌面档没有这个材质、不编。
	# PF-55h D 之后远景和完好版是同一份 Shader（只差 uniform），已经画过，不再单占一帧；对照开关下仍是单独的 CITY_FAR。
	if _mat_far != null and _mat_far.shader != _mat_intact.shader:
		mats.append(_mat_far)
	for m: ShaderMaterial in mats:
		sample.material_override = m
		await RenderingServer.frame_post_draw
		await tree.process_frame
		if not is_instance_valid(sample) or not is_inside_tree():
			return
	sample.queue_free()
	print("[city] 楼体预热 %d/%d" % [mats.size(), mats.size()])


func _index_building_tile(mi: MeshInstance3D, t: Dictionary) -> void:
	_building_tiles.append(mi)
	if _mat_intact == null:
		return
	mi.material_override = _mat_intact
	_tile_quadrants[mi] = _quad_of(t["pos"][0].x, t["pos"][0].z)
	if _bldg_lod and not bool(t["core"]):
		if t.has("block"):
			# 一组共用一份几何。近远档沿用同一包围盒、切换距离和材质。
			var key := Vector2i(int(t["tx"]),int(t["tz"]))
			_far_groups[key] = {"mi":mi, "box":mi.mesh.get_aabb(), "far":false}
		else:
			_far_add_tile(mi, t)


# ---------- PF-52c：Web / 手机档外圈楼合并网格 + 远景变体 ----------

## 楼格建好时顺手拼进所属组（只追加三段顶点数组）；组里最后一格到齐就提交合并网格。
## 跟着 _build_tiles 的分帧走，单组约 4 格、几百个顶点，不另占黑场时间片。
func _far_add_tile(mi: MeshInstance3D, t: Dictionary) -> void:
	if _far_root == null:
		# 挂在普通 Node3D 下：镜像索引和 PF-55 探针只看直接子网格，合并网格既不被当道具复制，也不多算楼格。
		_far_root = Node3D.new()
		_far_root.name = "FarBldg"
		add_child(_far_root)
		for tt: Dictionary in d.tiles:
			if bool(tt["core"]) or (tt["pos"] as PackedVector3Array).is_empty():
				continue
			var k := _far_key(tt)
			if not _far_groups.has(k):
				_far_groups[k] = {"mi": null, "tiles": [], "box": AABB(), "far": false, "want": 0,
					"pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv2": PackedVector2Array()}
			_far_groups[k]["want"] = int(_far_groups[k]["want"]) + 1
	var key := _far_key(t)
	var g: Dictionary = _far_groups.get(key, {})
	if g.is_empty():
		return
	var tiles: Array = g["tiles"]
	var box: AABB = mi.mesh.get_aabb()
	g["box"] = box if tiles.is_empty() else (g["box"] as AABB).merge(box)
	tiles.append(mi)
	# 取出、追加、写回：不依赖字典里打包数组是否按引用共享
	var pos: PackedVector3Array = g["pos"]
	var nrm: PackedVector3Array = g["nrm"]
	var uv2: PackedVector2Array = g["uv2"]
	pos.append_array(t["pos"])
	nrm.append_array(t["nrm"])
	uv2.append_array(t["uv2"])
	g["pos"] = pos
	g["nrm"] = nrm
	g["uv2"] = uv2
	if tiles.size() < int(g["want"]):
		return
	var gm := MeshInstance3D.new()
	gm.mesh = _render_mesh(pos, nrm, uv2, _mat_far)
	gm.name = "F%d_%d" % [key.x, key.y]
	gm.cast_shadow = mi.cast_shadow
	gm.visible = false
	_far_root.add_child(gm)
	g["mi"] = gm
	g.erase("pos")
	g.erase("nrm")
	g.erase("uv2")


func _far_set(g: Dictionary, far: bool) -> void:
	g["far"] = far
	if not g.has("tiles"):
		(g["mi"] as MeshInstance3D).material_override = _mat_far if far else _mat_intact
		return
	(g["mi"] as MeshInstance3D).visible = far
	for tile: MeshInstance3D in g["tiles"]:
		tile.visible = not far


## 每帧由 _tick_mirrors 带进来；镜头动了 FAR_TICK_MOVE_M 才重算（几十个组的包围盒距离）
func _tick_far_lod(cp: Vector3) -> void:
	if not _bldg_lod or cp.distance_squared_to(_far_cam) < FAR_TICK_MOVE_M * FAR_TICK_MOVE_M:
		return
	_far_cam = cp
	# 合批等窗户淡完才换，避免远景材质切换时跳变。
	var go := (_far_win_m + FAR_HYST_M) * (_far_win_m + FAR_HYST_M)
	var back := _far_win_m * _far_win_m
	for key: Vector2i in _far_groups:
		var g: Dictionary = _far_groups[key]
		if g["mi"] == null:
			continue
		var d2 := _distance_sq_to_box(g["box"], cp)
		var far := bool(g["far"])
		var want := d2 >= back if far else d2 > go
		if want != far:
			_far_set(g, want)


## 镜像象限楼体：整象限离镜头够远就换 CITY_FAR；受损象限由 _dk_mark_damage 换成 DK 材质，这里不碰
func _mirror_far(holder: Node3D, q: int, d2: float) -> void:
	if _damaged_quadrants.has(q):
		return
	var b := holder.get_node_or_null(^"Building") as MeshInstance3D
	if b == null:
		return
	var far := b.material_override == _mat_far
	# 镜像也要和原象限用同一个进图阈值，否则越过地图边界时会跳变。
	var want := d2 >= _far_win_m * _far_win_m if far else d2 > (_far_win_m + FAR_HYST_M) * (_far_win_m + FAR_HYST_M)
	if want != far:
		b.material_override = _mat_far if want else _mat_intact


## 探针读：外圈组总数 / 正画合并网格的（外圈楼不能拆，没有「固定回原格」的组了，pinned 恒为 0，留着给老探针对字段）
func far_lod_stats() -> Dictionary:
	var far := 0
	for g: Dictionary in _far_groups.values():
		far += 1 if bool(g["far"]) else 0
	return {"on": _bldg_lod, "groups": _far_groups.size(), "far": far, "pinned": 0}


# ---------- 搭建 ----------

func _build_materials() -> void:
	_bdata_img = Image.create_empty(256, int(ceil(float(d.count) / 256.0)) * 4, false, Image.FORMAT_RGBAF)
	for i in d.count:
		_bdata_row(i)
	preload("res://scripts/city_harbor/retail.gd").bounds(get_node_or_null("/root/Content"), _bdata_img, d.count)
	_bdata_tex = ImageTexture.create_from_image(_bdata_img)
	# 主控 2026-12-10（iPhone 真机）：设备不支持浮点线性过滤时（iOS Safari 的 WebGL2），兼容渲染器会把传进去的图片**原地**转成
	# RGBAH（drivers/gles3/storage/texture_storage.cpp:561），而 ImageTexture 记的格式还是 RGBAF，之后每次 update 都报
	# 「The new image format must match the texture's image format」，被炸楼的截断高度永远传不上去。这里发现被转了就按新格式重建一次。
	if _bdata_img.get_format() != Image.FORMAT_RGBAF:
		_bdata_tex = ImageTexture.create_from_image(_bdata_img)
	mat_bldg = ShaderMaterial.new()
	mat_bldg.shader = SH_BLDG
	Warm.CityLite.join(mat_bldg)
	preload("res://scripts/city_harbor/finish.gd").dress(mat_bldg)
	# 显式传关闭值，避免桌面和对照档首次接入破坏时读不到着色器默认值。
	mat_bldg.set_shader_parameter("far_win", Vector2.ZERO)
	mat_bldg.set_shader_parameter("bdata", _bdata_tex)
	mat_bldg.set_shader_parameter("srgb_in", not _compat())
	# PF-67：入口已持有涩谷包，建楼时才解析路径，避免大厅提前载入；保留独立探针与美术未导入时的源码读图。
	var scene_tree := Engine.get_main_loop() as SceneTree
	var content: Node = scene_tree.root.get_node_or_null("Content") if scene_tree != null else null
	if content != null and bool(content.call("is_ready", "map_shibuya")):
		var echo:Texture2D=CityArt.fetch(content,"textures/hb_crosslight.png","Texture2D")
		if echo:
			mat_bldg.set_shader_parameter("hb_echo",echo)
			mat_bldg.set_shader_parameter("hb_echo_m",.5)
		var center: Texture2D = CityArt.fetch(content, "textures/hb_center.png", "Texture2D")
		if center != null:
			mat_bldg.set_shader_parameter("hb_center",center)
			mat_bldg.set_shader_parameter("hb_center_on",1.0)
		if not PerfFlags.baseline("PF-55m"):
			var arr := CityArt.fetch(content, "textures/hb_parlor.png", "TextureLayered") as TextureLayered
			if arr != null and arr.get_layers() == 24:
				mat_bldg.set_shader_parameter("front_t",arr)
				mat_bldg.set_shader_parameter("front_on",1.0)
				return
	var signs_path: String = content.call("path", CityData.PACK, "textures/shop_signs.png") if content != null else ""
	var st := _tex(signs_path) if not signs_path.is_empty() else null
	# PF-55m：shop_signs.png 改成 Basis 导入（RGB8 12 MB → BC7 / ASTC 4 MB）。--pf55m-baseline 在源码目录下直接读 PNG，
	# 不生成 mipmap，和原来的无损导入（RGB8、无 mip）逐像素相同，供截图 / 显存对照；导出包里没有源 PNG，照旧用导入的
	# 总开关与单项对照需共用PF-55m 的取值。
	if PerfFlags.baseline("PF-55m") and not signs_path.is_empty() and FileAccess.file_exists(signs_path):
		var raw := Image.load_from_file(ProjectSettings.globalize_path(signs_path))
		if raw != null and not raw.is_empty():
			st = ImageTexture.create_from_image(raw)
	if st != null:
		mat_bldg.set_shader_parameter("signs", st)


func _bdata_row(i: int) -> void:
	var x := i % 256
	var y := (i / 256) * 3
	_bdata_img.set_pixel(x, y, Color(d.b_base[i], d.b_top[i], d.b_floor[i], float(d.b_style[i])))
	var c := d.b_col[i]
	_bdata_img.set_pixel(x, y + 1, Color(c.r, c.g, c.b, float(d.b_seed[i]) / 255.0))
	# 第三格：(空, 能拆, -, -)。能拆 = 核心区的楼（DK 的完整楼着色器只给能拆的楼传楼号）；
	# x 原来是老体素系统的截断高（2026-12-12 随老系统删掉，DK 的截断在 dk_cut 里），留空不改布局
	_bdata_img.set_pixel(x, y + 2, Color(0.0, 1.0 if d.is_core(i) else 0.0, 0.0, 0.0))


# PF-182：建场时读一次，关掉后回到每帧两块、联机基础城不合批。
var _pf182_base := PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
# K20 每让一帧要等三四十毫秒，每帧只建两块时三百多次让帧就占了建场的一大截。
# 盖场的遮幕完全不透明时没人看得到城市，改成一帧累计满这个时长才让。没盖严时仍是每帧两块。
const COVERED_SLICE_US := 16000
var _slice_veil: ColorRect


func _watch_slice_veil() -> void:
	_slice_veil = null
	if _pf182_base:
		return
	# 探针和直启场景没有主界面，留空就走原来的节奏。
	var main := get_tree().current_scene
	var ui: Variant = main.get("level_ui") if main != null else null
	if ui is Node and is_instance_valid(ui):
		_slice_veil = (ui as Node).get("_fade") as ColorRect


func _slice_full(submitted: int, since: int) -> bool:
	# 取消和断线会中途揭幕，每块都重看一次，不沿用开头的判断。
	# 合批整理可能先用掉这一帧，至少交出一块再让，楼体试画在让帧那一刻要借第一块网格。
	if is_instance_valid(_slice_veil) and _slice_veil.color.a >= 0.999 and _slice_veil.is_visible_in_tree():
		return submitted > 0 and Time.get_ticks_usec() - since >= COVERED_SLICE_US
	return submitted >= 2


## 只合并手机档的渲染网格。原格和楼号留给物理、补丁和损毁。
## 旧城换成 HR / MC 实体楼后，很多格只剩孤立的 10 个三角形。
## PF-182：联机基础城没有晴湾，楼格、楼号和 DK 换材质的接线与单机相同，一样合并。
func _street_blocks() -> Array:
	if not mobile or d.coast == null or (_pf182_base and d.coast.get("harbor") == null):
		return d.tiles
	# 弱显卡手机每次绘制约 50 微秒。实体楼接管后整座城只剩几千个三角形，能拆的和不能拆的各并成一张。
	var verts := 0
	for t: Dictionary in d.tiles:
		verts += (t["pos"] as PackedVector3Array).size()
	var whole := verts < 60000 and Beat.slow()
	var groups := {}
	for t: Dictionary in d.tiles:
		var p: PackedVector3Array = t["pos"]
		if p.is_empty():
			continue
		var core := bool(t["core"])
		var side := 4.0 if core else 3.0
		var key := Vector3i(0, 0, int(core)) if whole else Vector3i(floori(float(t["tx"])/side),floori(float(t["tz"])/side),int(core))
		if not groups.has(key):
			groups[key] = [PackedVector3Array(),PackedVector3Array(),PackedVector2Array()]
		_acc_tile(groups[key],t)
	var result := []
	for key: Vector3i in groups:
		var a: Array = groups[key]
		result.append({"tx":key.x, "tz":key.y, "core":key.z!=0, "pos":a[0], "nrm":a[1], "uv2":a[2], "block":true})
	return result


func _build_tiles(timings: CityData.LoadTimings, sliced: bool) -> void:
	var tree := get_tree()
	var start := Time.get_ticks_usec()
	var submitted := 0
	_init_building_render()
	_watch_slice_veil()
	for t: Dictionary in _street_blocks():
		# 网格提交本身会触发引擎分配和上传，没盖严时每帧最多提交两格。
		if sliced and _slice_full(submitted, start):
			timings.mark("楼体网格", start)
			await tree.process_frame
			start = Time.get_ticks_usec()
			submitted = 0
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
		_index_building_tile(mi, t)
		if t["core"]:
			_tiles_core.append({"mi": mi, "data": t})
		submitted += 1
	timings.mark("楼体网格", start)


## 地面仍用原 128 米格、2/8 米两档；分开上传两张纹理，以免大图临时数据叠在同一帧。
const StreetGrade := preload("res://scripts/city_machi/mc_data.gd")
var _street_grade: StreetGrade



# 新的道路距离场只在同一版单机扩展地图启用。四个 RG8 层各留两像素公共边，
# 替代原先的 2048² RG8 显示层。地类、破坏和路线仍用 d.ground。
func _street_paint(sliced: bool) -> TextureLayered:
	if d.coast == null or d.coast.get("harbor") == null or d.n != 2048 or not is_equal_approx(d.period,1920.):
		return null
	var flags := OS.get_cmdline_user_args()
	if CityData.pf89_base("gmap") or flags.has("--city-ext=off") or flags.has("--city-machi=off"):
		return null
	var file := d.package_dir+"hb_kerb.bin"
	var depot := get_node_or_null("/root/Content")
	if depot != null and not FileAccess.file_exists(file):
		# PF-182：网页上这份归晴湾分片，不和核心数据同目录
		file = str(depot.call("file_path", CityData.PACK, "data/hb_kerb.bin"))
	if not FileAccess.file_exists(file):
		return null
	var block := StreetGrade.new()
	if not block.open(file):
		return null
	var slices: Array[Image] = []
	for i in 4:
		var chunk := block.block(str(i))
		if chunk.size()!=964*964*2:
			block.close()
			return null
		slices.append(Image.create_from_data(964,964,false,Image.FORMAT_RG8,chunk))
		if sliced and i < 3:
			await get_tree().process_frame
	block.close()
	var streets := Texture2DArray.new()
	if streets.create_from_images(slices)!=OK:
		return null
	set_meta(&"hb_furniture",block.head.get("covers",{}))
	return streets


# 只换 GPU 包装。无分区、性能基线和老地面共用和四层 RG8 相同的绑定点。
func _single_street(grid: Image) -> bool:
	var streets := Texture2DArray.new()
	if streets.create_from_images([grid]) != OK:
		return false
	mat_ground.set_shader_parameter("street_data", streets)
	return true


func _build_ground(timings: CityData.LoadTimings, sliced: bool) -> bool:
	var tree := get_tree()
	var start := Time.get_ticks_usec()
	mat_ground = ShaderMaterial.new()
	mat_ground.shader = Warm.CityLite.pick(SH_GROUND)
	preload("res://scripts/city_harbor/finish.gd").dress(mat_ground)
	# PF-55n：着色器只用地面图的 G（路面覆盖率）和 B（离楼距离）；R（地类）另有 gcls，A（离路距离）没人读。
	# 所以只上传 G、B 两个通道，存成 RG8（2048² 16 MB → 8 MB）。打包用 Image.convert 的原生循环，不在 GDScript 里逐像素搬：
	# 字节整体前移一位，每个像素的 R、G 就成了原来的 G、B，再 RGBA8 → RG8 只留前两个通道（A 拿到的是下一像素的 R，丢掉）。
	# 线性过滤按通道各算各的，采样值与旧路径相同。CPU 查询另留 R、G。
	# --pf55n-baseline：旧路径，整张 RGBA8 上传，着色器读 .gb（gmap_rgba = true），供截图和显存对照。
	# 总开关与单项对照需共用PF-55n 的取值。
	var gmap_rgba := PerfFlags.baseline("PF-55n")
	var rgba: Image = null
	if gmap_rgba or not d.layered_grid:
		rgba = Image.create_from_data(d.n, d.n, false, Image.FORMAT_RGBA8, d.ground)
	var fitting: TextureLayered
	if not gmap_rgba:
		fitting = await _street_paint(sliced)
	if fitting != null:
		# 地面上传完成后由 CityWorld.setup 统一压缩，保留分区改写后的离楼距离。
		mat_ground.set_shader_parameter("street_data",fitting)
		mat_ground.set_shader_parameter("fitted", true)
	elif gmap_rgba:
		if not _single_street(rgba):
			return false
	else:
		# PF-114：优先消费解压阶段拆出的 GB。分区需要先改写地表，直到这里才拆，避免丢掉改后的离楼距离。
		var gb: Image = d.take_ground_gb() if rgba == null else null
		if gb == null:
			var shifted := d.ground.slice(1)
			shifted.append(0)
			gb = Image.create_from_data(d.n, d.n, false, Image.FORMAT_RGBA8, shifted)
			gb.convert(Image.FORMAT_RG8)
			shifted = PackedByteArray()
		if not _single_street(gb):
			return false
		if not CityData.pf89_base("gmap"):
			gb = null       # 协程后面还要跨很多帧建地面网格，局部变量别把 8 MB 的图一直拿着
	mat_ground.set_shader_parameter("gmap_rgba", gmap_rgba)
	if fitting != null or gmap_rgba:
		mat_ground.shader = Warm.CityLite.ground_any(mat_ground.shader)
	Warm.CityLite.join(mat_ground)
	if d.layered_grid:
		rgba = null
	mat_ground.set_shader_parameter("half_n", float(d.half))
	mat_ground.set_shader_parameter("n_px", float(d.n))
	mat_ground.set_shader_parameter("srgb_in", not _compat())
	mat_ground.set_shader_parameter("period", d.period)
	await _hr_ground(sliced)
	timings.mark("地表贴图", start)
	if sliced:
		await tree.process_frame
	start = Time.get_ticks_usec()
	var classes: Image
	if d.layered_grid:
		var red := d.take_ground_classes()
		if red.is_empty():
			return false
		classes = Image.create_from_data(d.n, d.n, false, Image.FORMAT_R8, red)
	else:
		# 旧包及同步对照复用原有的通道转换，确保两条路径采样一致。
		classes = rgba.duplicate() as Image
		rgba = null
		classes.convert(Image.FORMAT_R8)
	mat_ground.set_shader_parameter("gcls", ImageTexture.create_from_image(classes))
	classes = null
	timings.mark("地类贴图", start)
	if sliced:
		await tree.process_frame

	start = Time.get_ticks_usec()
	var baked: FileAccess
	var indices: Array[PackedInt32Array] = []
	if d.layered_grid and sliced:
		baked = FileAccess.open(d.package_dir + "ground_mesh.bin", FileAccess.READ)
		if baked == null or baked.get_length() < 8 or baked.get_buffer(4).get_string_from_ascii() != "CTG1":
			push_error("[city] ground_mesh.bin 缺失或版本错误")
			return false
	# 与旧版地面布局和镜像命名保持一致，CTG1 也按这个顺序读取。
	var span := d.period * 0.5 if d.period > 0.0 else float(d.half)
	# 单机晴湾的实际地表和原始 CTG1 一起做过误差检验。只换三角索引，
	# 保留高度、边缘裙边与碰撞。在线基础城不读取海岸扩展。
	# PF-182：联机画的也是这份 CTG1 顶点，306 格逐格核过，近档差 1.5 cm、远档 3.4 cm、230 米外的重叠档 13.2 cm，全部在烘焙上限内。
	# 只放给手机档。电脑联机保持原索引，现算高度的旧包没核过也不用。
	var bay: bool = d.coast != null and d.coast.get("harbor") != null
	var room_grade: bool = not bay and mobile and not _pf182_base and d.coast != null and baked != null \
			and FileAccess.file_exists(d.package_dir + "hb_grade.bin")
	if (bay or room_grade) and is_equal_approx(span,960.):
		_street_grade = StreetGrade.new()
		if not _street_grade.open(d.package_dir+"hb_grade.bin"):
			_street_grade = null
		elif mobile:
			mat_ground.set_shader_parameter("hb_lod",GROUND_LOD_M)
	var x := -span
	var tile_count := 0
	var in_frame := 0
	var declared_count := 0
	if baked != null:
		declared_count = baked.get_32()
		for side: int in [64, 16]:
			var size := (side * side + 4 * side) * 6 * 4
			var chunk := _read_ground_block(baked, size)
			if chunk.is_empty():
				return false
			indices.append(chunk.to_int32_array())
	while x < span - 0.1:
		var z := -span
		while z < span - 0.1:
			var near_tile := absf(x + 64.0) < 640.0 and absf(z + 64.0) < 640.0
			for step: int in ([2, 8] if near_tile else [8]):
				var vis_begin := GROUND_LOD_M if near_tile and step == 8 else 0.0
				var vis_end := GROUND_LOD_M if step == 2 else 0.0
				if not _load_ground_tile(baked, indices, x, z, step, vis_begin, vis_end):
					return false
				tile_count += 1
				in_frame += 1
				if sliced and _slice_full(in_frame, start):
					timings.mark("地面网格", start)
					await tree.process_frame
					start = Time.get_ticks_usec()
					in_frame = 0
			z += 128.0
		x += 128.0
	timings.mark("地面网格", start)
	if _street_grade != null:
		_street_grade.close()
		_street_grade = null
	return baked == null or (tile_count == declared_count and baked.get_position() == baked.get_length())


## 地面用的小图，从内容包取。SCN-12 起沥青不再铺骨料和车辙：hr_gnd 只剩手机档草地分深浅用，电脑档不取；
## 取不到（旧包 / --city-hero=off / --hr-ground=off 对照用）就不开，着色器照旧
func _hr_ground(sliced: bool) -> void:
	if OS.get_cmdline_user_args().has("--city-hero=off") or OS.get_cmdline_user_args().has("--hr-ground=off"):
		return
	# 同 hr_build._tex：内容包就绪走 Content.load_res，没就绪（本机直接进城）按包内路径取
	var content: Node = get_node_or_null("/root/Content")
	var ready := content != null and bool(content.call("is_ready", "map_shibuya"))
	var got: PackedStringArray = []
	for pair: Array in [["hr_gnd", "textures/hb_roadbed.png"], ["walk_lane", "textures/hb_passage.png"],
			["hb_grain", "textures/hb_grain.png"], ["hb_center", "textures/hb_center.png"],
			["hb_gardens", "textures/hb_gardens.png"], ["hb_bloom", "textures/hb_bloom.webp"]]:
		if pair[0] in ["hb_gardens","hb_bloom"] and (d.coast==null or d.coast.get("plaza")==null):
			continue
		if pair[0] == "hr_gnd" and (not mobile or Warm.CityLite.mid()):
			continue
		if sliced and not str(pair[0]).begins_with("hr_"):
			await get_tree().process_frame
			if not is_inside_tree():
				return
		if OS.get_cmdline_user_args().has("--hr-ground=no-" + str(pair[0]).substr(3)):      # 对照：--hr-ground=no-gnd
			continue
		var rp := "res://content/map_shibuya/" + str(pair[1])
		var t0 := Time.get_ticks_usec()
		var t: Texture2D = null
		if ready:
			t = CityArt.fetch(content, str(pair[1]), "Texture2D") as Texture2D
		if t == null and not str(pair[0]).begins_with("hb_") and ResourceLoader.exists(rp):
			t = load(rp) as Texture2D
		if t != null:
			mat_ground.set_shader_parameter(str(pair[0]), t)
			mat_ground.set_shader_parameter(str(pair[0]) + "_on", 1.0)
			got.append("%s %d×%d %.1f ms" % [str(pair[0]), t.get_width(), t.get_height(), float(Time.get_ticks_usec() - t0) / 1000.0])
	print("[city] HR 路面贴图：", ", ".join(got) if not got.is_empty() else "缺")


func _load_ground_tile(baked: FileAccess, indices: Array[PackedInt32Array], x: float, z: float, step: int,
		vis_begin: float, vis_end: float) -> bool:
	if baked == null:
		_ground_tile(x, z, 128.0, float(step), vis_begin, vis_end)
		return true
	var side := 128 / step
	var one_array := ((side + 1) * (side + 1) + 8 * side) * 12
	var geometry := _read_ground_block(baked, one_array * 2)
	if geometry.is_empty():
		return false
	# 只解出正在提交的格；拓扑按两种精度共享，离开本阶段就释放临时数组。
	_add_ground_tile(x, z, float(step), Vector3(x + 64.0, 0.0, z + 64.0), vis_begin, vis_end,
		geometry.slice(0, one_array).to_vector3_array(), geometry.slice(one_array).to_vector3_array(),
		indices[0 if step == 2 else 1])
	return true


# 限定解压目标长度，避免索引或单格损坏时越块读取。
func _read_ground_block(stream: FileAccess, wanted: int) -> PackedByteArray:
	if stream.get_position() + 4 > stream.get_length():
		return PackedByteArray()
	var size := stream.get_32()
	if size <= 0 or size > stream.get_length() - stream.get_position():
		return PackedByteArray()
	var raw := stream.get_buffer(size).decompress(wanted, FileAccess.COMPRESSION_GZIP)
	return raw if raw.size() == wanted else PackedByteArray()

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
	_add_ground_tile(x0, z0, step, ctr, vis_begin, vis_end, pos, nrm, idx)


# 新旧数据共用节点和材质，保留 PF-52a 按名字挑粗网格的约定。
# 8 m 远地表合并为至多 256 m 网格（弱显卡手机 384 m）。每个顶点保留原格的中心点，近远两档在
# 同一帧按同一判据互斥。近地表仍是独立 128 m 格，视锥外与远处不提交。
var _street_rows := {}
## 一组合几格见方。弱显卡手机合到 384 米，画面里少一半左右的绘制（PF-182）
var _far_side := 3 if Beat.slow() else 2


func _street_far(x: float, z: float, ctr: Vector3, paired: bool, a: Array) -> void:
	var ix := roundi((x+960.0)/128.0)
	var iz := roundi((z+960.0)/128.0)
	var group := Vector2i(ix / _far_side, iz / _far_side)
	var row: Array = _street_rows.get(group,[])
	if row.is_empty():
		row.resize(Mesh.ARRAY_MAX)
		row[Mesh.ARRAY_VERTEX] = PackedVector3Array()
		row[Mesh.ARRAY_NORMAL] = PackedVector3Array()
		row[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
		row[Mesh.ARRAY_INDEX] = PackedInt32Array()
		_street_rows[group] = row
	var pos: PackedVector3Array = row[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = row[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = row[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = row[Mesh.ARRAY_INDEX]
	var tag := Vector2(2048.0+ctr.x,ctr.z) if paired else Vector2(1.0,0.0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var off := pos.size()
	var coords := PackedVector2Array()
	coords.resize(v.size())
	coords.fill(tag)
	var local_idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if off > 0:
		local_idx = local_idx.duplicate()
		for i in local_idx.size():
			local_idx[i] += off
	pos.append_array(Transform3D(Basis.IDENTITY,ctr) * v)
	nrm.append_array(a[Mesh.ARRAY_NORMAL])
	uv.append_array(coords)
	idx.append_array(local_idx)
	row[Mesh.ARRAY_VERTEX] = pos
	row[Mesh.ARRAY_NORMAL] = nrm
	row[Mesh.ARRAY_TEX_UV] = uv
	row[Mesh.ARRAY_INDEX] = idx
	# z 先行，最多保留一排八组临时数组。边界只有一格，到齐即提交。
	if (ix % _far_side == _far_side - 1 or ix == 14) and (iz % _far_side == _far_side - 1 or iz == 14):
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,row)
		m.surface_set_material(0,mat_ground)
		var mi := MeshInstance3D.new()
		mi.name = "Gfar%d_%d_8" % [group.x,group.y]
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_street_rows.erase(group)


func _add_ground_tile(x0: float, z0: float, step: float, ctr: Vector3, vis_begin: float, vis_end: float,
		pos: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	var key := "G%d_%d_%d" % [int(x0), int(z0), int(step)]
	if _street_grade != null and _street_grade.has_block(key):
		var reduced := _street_grade.block(key).to_int32_array()
		arr[Mesh.ARRAY_INDEX] = reduced if reduced.size()>0 and reduced.size()%3==0 else idx
	else:
		arr[Mesh.ARRAY_INDEX] = idx
	var grouped := mobile and _street_grade != null
	if grouped and step == 8.0:
		_street_far(x0,z0,ctr,vis_begin > 0.0,arr)
		return
	var am := ArrayMesh.new()
	# 中距只换索引。近处仍用原地面，顶点、四边、裙边和樱丘接缝保持完全一致。
	var lods := {}
	if grouped and step==2.0 and _street_grade.has_block(key+".b"):
		var middle := _street_grade.block(key+".b").to_int32_array()
		if not middle.is_empty() and middle.size()%3==0 and middle.size()<arr[Mesh.ARRAY_INDEX].size():
			lods[.055]=middle
			# 樱丘建模还会按实际占地重挖 9 块，重建后临时索引即随旧网格释放。
			if key in _street_grade.head.get("joints",[]):
				am.set_meta(&"street_joint",lods)
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
	am.surface_set_material(0, mat_ground)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.position = ctr
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = vis_begin
	mi.visibility_range_end = vis_end
	if grouped:
		# 引擎在 AABB 中心外再留 2 m，230 m 分界的两档统一由 vertex 判定。
		var box := am.get_aabb()
		var h := maxf(absf(box.position.y),absf(box.end.y))
		mi.custom_aabb = AABB(Vector3(-64.,-h,-64.),Vector3(128.,2.0*h,128.))
		mi.visibility_range_end = vis_end+2.0
	mi.name = key      # 循环世界的邻格按名字认 8 米那档（_build_mirrors）
	add_child(mi)


## 高架（JR 山手线 / 首都高 3 号线 / 过街天桥）：混凝土桥面 + 两侧护墙 + 桥墩。只看、能踩、不破坏
func _build_elevated() -> void:
	var segs: Array = d.props().get("elevated", [])
	if segs.is_empty():
		return
	# PF-55k：默认单面（三角形改成从外面看顺时针）+ 合并平涂着色器；--pf55k-baseline 回到原来的双面 ELEV_SHADER
	# 总开关与单项对照需共用PF-55k 的取值。
	var single := not PerfFlags.baseline("PF-55k")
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
		# 车站上盖替换四段原本相邻又互相穿插的护墙。沿用原桥墩和原桥面实体段。
		var terminal := d.coast != null and d.coast.get("concourse") != null and kind == 0 and minf(a.x,b.x)>49. and maxf(a.x,b.x)<83. and maxf(absf(a.y),absf(b.y))<24.
		if not terminal:
			_box_quad(st, a2, b2, sd, hw, top - th, top, Color(0.70, 0.69, 0.66), single)
			var wall_h := 1.2 if kind != 1 else 1.0
			# SCN-11：窄于 2 米的是过街天桥的楼梯踏步（elev_fix.py，一级一条横着的记录），不立护墙
			for side: float in ([-1.0, 1.0] if hw >= 1.0 else []):
				var off := sd * side * (hw - 0.2)
				_box_quad(st, a2 + off, b2 + off, sd, 0.2, top, top + wall_h, Color(0.78, 0.77, 0.74), single, 1)
		# 桥墩：每 22 米一对
		var t := 6.0
		while t < ln:
			var p := a + dn * t
			var gy := d.height(p.x, p.y)
			if top - th - gy > 2.0:
				for side2: float in ([-1.0, 1.0] if hw > 5.0 else [0.0]):
					var pp := p + sd * side2 * (hw - 1.4)
					_box_quad(st, pp - dn * 0.8, pp + dn * 0.8, sd, 0.8, gy - 0.5, top - th, Color(0.66, 0.65, 0.62), single, 0 if terminal or t>ln-.4 else 2)
					_elev_add(pp - dn * 0.8, pp + dn * 0.8, 0.8, top - th, gy - 0.5)
			t += 22.0
		_elev_add(a2, b2, hw, top + 0.0, top - th)
	var mat: ShaderMaterial
	if single:
		# PF-55k：并进 city_cel 的合并着色器（elev 分支），网页上不再为高架单独整套链接一份（PF-55j 估约 1.9 s）
		mat = Cel.unified_mat("elev")
	else:
		var sh := Shader.new()
		sh.code = ELEV_SHADER
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("srgb_in", not _compat())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if single:
		# 原着色器 cull_disabled，阴影图里正反面都画；改单面后用双面投影保持阴影图不变（镜像副本照抄 cast_shadow）
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	mi.name = "Elevated"
	add_child(mi)


## cw（PF-55k）：每个面的三角形按「从外面看顺时针」出（Godot 的正面），材质可以单面剔除。
## 原来不管法线是否翻过都按 f0-f1-f2 出，这几种盒子全是从外面看逆时针（背面），所以原着色器要 cull_disabled。
func _box_quad(st: SurfaceTool, a: Vector2, b: Vector2, sd: Vector2, hw: float, y0: float, y1: float, col: Color, cw := false, buried := 0) -> void:
	# 高架的桥面、护墙和桥墩同一帧建完。盒子拓扑固定，只保留八角点，避免每盒临时拼六个面和两套三角形数组。
	const FACES := [Vector4i(4, 5, 6, 7), Vector4i(3, 2, 1, 0), Vector4i(0, 1, 5, 4),
		Vector4i(1, 2, 6, 5), Vector4i(2, 3, 7, 6), Vector4i(3, 0, 4, 7)]
	var edge := sd * hw
	var p0 := a + edge
	var p1 := b + edge
	var p2 := b - edge
	var p3 := a - edge
	var corners: Array[Vector3] = [
		Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p2.x, y0, p2.y), Vector3(p3.x, y0, p3.y),
		Vector3(p0.x, y1, p0.y), Vector3(p1.x, y1, p1.y), Vector3(p2.x, y1, p2.y), Vector3(p3.x, y1, p3.y)]
	st.set_color(col)
	var mid := (corners[0] + corners[6]) * 0.5
	for f: Vector4i in FACES:
		# 桥墩顶面贴桥板底、护栏底面贴桥板顶，两个内部共面不在外表面。
		if cw and ((buried == 2 and f == FACES[0]) or (buried == 1 and f == FACES[1])):
			continue
		var f0 := corners[f.x]
		var f1 := corners[f.y]
		var f2 := corners[f.z]
		var f3 := corners[f.w]
		var nv := (f1 - f0).cross(f2 - f0).normalized()
		var inward := nv.dot((f0 + f2) * 0.5 - mid) < 0.0
		if inward:
			nv = -nv
		st.set_normal(nv)
		# 单面时只翻朝外叉积对应的逆时针面，保持旧双面路径和两组三角形各自的顶点顺序。
		st.add_vertex(f0)
		if cw and not inward:
			st.add_vertex(f2)
			st.add_vertex(f1)
			st.add_vertex(f0)
			st.add_vertex(f3)
			st.add_vertex(f2)
		else:
			st.add_vertex(f1)
			st.add_vertex(f2)
			st.add_vertex(f0)
			st.add_vertex(f2)
			st.add_vertex(f3)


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
