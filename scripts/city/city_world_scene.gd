extends "res://scripts/city/city_world_base.gd"
## 涩谷城市世界的第 2 层（PF-55e 从 city_world.gd 拆出，只搬代码）：循环世界的邻格复制体、楼体渲染（完好版材质、DK 挨打象限换材质）、
## Web / 手机档外圈楼合并网格与远景 LOD（PF-52c）、搭建（材质、楼块、地面、高架）。层次和规则见 city_world_base.gd 开头。
## 故意不写 class_name。

# ---------- 循环世界的邻格复制体 ----------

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
		bq.append([PackedVector3Array(), PackedVector3Array(), PackedVector2Array()])
		gq.append(null if pf89 else SurfaceTool.new())
		gtiles.append([])
		_mirror_parts.append([])
		_mirror_props.append([])
		_mirror_bounds.append(AABB())
	# 2026-12-12 修：原来写 (acc[0] as PackedVector3Array).append_array(...)，Packed 数组放在 Array 里取出来是副本，
	# 追加没写回，四个象限的楼体数组一直是空的 → 邻格（循环世界接缝那边）的楼全部不画。改成取出、追加、写回。
	if not pf89:
		for t: Dictionary in d.tiles:
			var pos: PackedVector3Array = t["pos"]
			if pos.is_empty():
				continue
			var q := _quad_of(pos[0].x, pos[0].z)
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
		var acc: Array = bq[q]
		if pf89:
			# 只拼本象限的楼格（d.tiles 原顺序），拼完、提交后这份数组随 acc 一起放掉
			for t: Dictionary in d.tiles:
				var pos: PackedVector3Array = t["pos"]
				if pos.is_empty() or _quad_of(pos[0].x, pos[0].z) != q:
					continue
				_acc_tile(acc, t)
		if not (acc[0] as PackedVector3Array).is_empty():
			var bm := _render_mesh(acc[0], acc[1], acc[2], mat_bldg)
			_mirror_parts[q].append(bm)
			_expand_mirror_bounds(q, bm.get_aabb())
		else:
			_mirror_parts[q].append(null)
		# 两处引用都清掉，本象限楼体数组在建地面之前就释放（基线保持旧的生命周期）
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
const PF55H_FAR_ALL_WIN := Vector2(-2.0, -1.0)


## PF-55h 对照开关：--pf55h-baseline 两项（C / D）全走旧路径；--pf55h-baseline-c / -d 只让那一项走旧路径。
## C 在 level_minimap.gd 里按同样的开关判断。
static func _pf55h_base(args: PackedStringArray, item: String) -> bool:
	return args.has("--pf55h-baseline") or args.has("--pf55h-baseline-" + item)


## 楼格平时挂完好版材质；DK 换块 / 截断时由 DK 换成 city_bldg_dk 的材质（city_dk.gd），这里不再换。
## 2026-12-12 删老体素破坏：city_bldg.gdshader 里只给老系统用的裁切段（块状态图 / 截断高 / 坍塌体）删掉以后，
## 完好版和 mat_bldg 是同一份着色器（原来的 #define CITY_INTACT 没有可剔的了），只是不同的材质实例。
func _init_building_render() -> void:
	var args := OS.get_cmdline_user_args()
	_lazy_mirrors = not (args.has("--pf52a-baseline") or args.has("--pf52a-no-mirrors"))
	_pf52d_base = args.has("--pf52d-baseline")
	if args.has("--pf52a-baseline") or args.has("--pf52a-no-shader"):
		return
	_mat_intact = mat_bldg.duplicate() as ShaderMaterial
	# 材质参数依赖同一份楼表和招牌图集，避免变体切换时色调或贴图跳变。
	for uniform_name: String in ["bdata", "signs", "srgb_in"]:
		_mat_intact.set_shader_parameter(uniform_name, mat_bldg.get_shader_parameter(uniform_name))
	_init_far_lod(args)
	_warm_building_variants.call_deferred()


## 依赖完好 / 裁切材质的切换记录，PF-52a 对照关闭完好材质时也关远景合批。
func _init_far_lod(args: PackedStringArray) -> void:
	# 桌面默认不淡出窗户，显式选档才覆盖；PF-52c 对照仍关闭这条路径。
	var default_m: float = FAR_WIN_M if mobile else 0.0
	_far_win_m = float(Quality.value("far_win", default_m))
	_bldg_lod = _far_win_m > 0.0 and _mat_intact != null and not args.has("--pf52c-baseline")
	if not _bldg_lod:
		return
	var win := Vector2(_far_win_m - FAR_WIN_FADE_M, _far_win_m)
	for m: ShaderMaterial in [mat_bldg, _mat_intact]:
		m.set_shader_parameter("far_win", win)
	if not _pf55h_base(args, "d"):
		# PF-55h D：远景不再单编一份 CITY_FAR 着色器，直接用完好版那份 Shader（同一组 GL 程序），far_win 设成恒为 1：
		# smoothstep(-2, -1, length(VERTEX)) 对所有片元都是 1，细节段整段跳过、只算 far_wall，和 CITY_FAR 是同一个函数。
		_mat_far = _mat_intact.duplicate() as ShaderMaterial
		_mat_far.shader = _mat_intact.shader
		_mat_far.set_shader_parameter("far_win", PF55H_FAR_ALL_WIN)
		for uniform_name: String in ["bdata", "signs", "srgb_in"]:
			_mat_far.set_shader_parameter(uniform_name, mat_bldg.get_shader_parameter(uniform_name))
		return
	# --pf55h-baseline(-d)：旧路径，另编一份 CITY_FAR 的 Shader
	var defines := ""
	for name: String in Warm.CITY_BUILDING_LITE_VARIANTS:
		defines += "#define %s\n" % name
	var far_shader := Shader.new()
	far_shader.code = defines + SH_BLDG.code
	_mat_far = mat_bldg.duplicate() as ShaderMaterial
	_mat_far.shader = far_shader
	for uniform_name: String in ["bdata", "signs", "srgb_in"]:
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
	_bdata_img = Image.create_empty(256, int(ceil(float(d.count) / 256.0)) * 3, false, Image.FORMAT_RGBAF)
	for i in d.count:
		_bdata_row(i)
	_bdata_tex = ImageTexture.create_from_image(_bdata_img)
	# 主控 2026-12-10（iPhone 真机）：设备不支持浮点线性过滤时（iOS Safari 的 WebGL2），兼容渲染器会把传进去的图片**原地**转成
	# RGBAH（drivers/gles3/storage/texture_storage.cpp:561），而 ImageTexture 记的格式还是 RGBAF，之后每次 update 都报
	# 「The new image format must match the texture's image format」，被炸楼的截断高度永远传不上去。这里发现被转了就按新格式重建一次。
	if _bdata_img.get_format() != Image.FORMAT_RGBAF:
		_bdata_tex = ImageTexture.create_from_image(_bdata_img)
	mat_bldg = ShaderMaterial.new()
	mat_bldg.shader = SH_BLDG
	mat_bldg.set_shader_parameter("bdata", _bdata_tex)
	mat_bldg.set_shader_parameter("srgb_in", not _compat())
	var st := _tex("res://assets/city/shibuya/shop_signs.png")
	# PF-55m：shop_signs.png 改成 Basis 导入（RGB8 12 MB → BC7 / ASTC 4 MB）。--pf55m-baseline 在源码目录下直接读 PNG，
	# 不生成 mipmap，和原来的无损导入（RGB8、无 mip）逐像素相同，供截图 / 显存对照；导出包里没有源 PNG，照旧用导入的
	if OS.get_cmdline_user_args().has("--pf55m-baseline") and FileAccess.file_exists("res://assets/city/shibuya/shop_signs.png"):
		var raw := Image.load_from_file(ProjectSettings.globalize_path("res://assets/city/shibuya/shop_signs.png"))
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


func _build_tiles(timings: CityData.LoadTimings, sliced: bool) -> void:
	var tree := get_tree()
	var start := Time.get_ticks_usec()
	var submitted := 0
	_init_building_render()
	for t: Dictionary in d.tiles:
		# 网格提交本身会触发引擎分配和上传，每帧最多提交两格。
		if sliced and submitted >= 2:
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
func _build_ground(timings: CityData.LoadTimings, sliced: bool) -> bool:
	var tree := get_tree()
	var start := Time.get_ticks_usec()
	mat_ground = ShaderMaterial.new()
	mat_ground.shader = SH_GROUND
	# PF-55n：着色器只用地面图的 G（路面覆盖率）和 B（离楼距离）；R（地类）另有 gcls，A（离路距离）没人读。
	# 所以只上传 G、B 两个通道，存成 RG8（2048² 16 MB → 8 MB）。打包用 Image.convert 的原生循环，不在 GDScript 里逐像素搬：
	# 字节整体前移一位，每个像素的 R、G 就成了原来的 G、B，再 RGBA8 → RG8 只留前两个通道（A 拿到的是下一像素的 R，丢掉）。
	# 线性过滤按通道各算各的，采样值与旧路径相同。d.ground 本身不动（land_at / road_cov 还要查）。
	# --pf55n-baseline：旧路径，整张 RGBA8 上传，着色器读 .gb（gmap_rgba = true），供截图和显存对照。
	var gmap_rgba := OS.get_cmdline_user_args().has("--pf55n-baseline")
	var rgba: Image = null
	if gmap_rgba or not d.layered_grid:
		rgba = Image.create_from_data(d.n, d.n, false, Image.FORMAT_RGBA8, d.ground)
	if gmap_rgba:
		mat_ground.set_shader_parameter("gmap", ImageTexture.create_from_image(rgba))
	else:
		# PF-89：新路径（分层包、没建 rgba）改由 d.take_ground_gb 原地移位，不再 slice 拷 16 MB、append 再扩成 24 MB；
		# gmap 字节与下面原写法相同，顺带把 CPU 地面栅格压成 RG8。--pf89-baseline(-gmap)：原写法。
		var gb: Image = d.take_ground_gb() if rgba == null and not keep_ground_rgba else null
		if gb == null:
			var shifted := d.ground.slice(1)
			shifted.append(0)
			gb = Image.create_from_data(d.n, d.n, false, Image.FORMAT_RGBA8, shifted)
			gb.convert(Image.FORMAT_RG8)
			shifted = PackedByteArray()
		mat_ground.set_shader_parameter("gmap", ImageTexture.create_from_image(gb))
		if not CityData.pf89_base("gmap"):
			gb = null       # 协程后面还要跨很多帧建地面网格，局部变量别把 8 MB 的图一直拿着
	mat_ground.set_shader_parameter("gmap_rgba", gmap_rgba)
	if d.layered_grid:
		rgba = null
	mat_ground.set_shader_parameter("half_n", float(d.half))
	mat_ground.set_shader_parameter("n_px", float(d.n))
	mat_ground.set_shader_parameter("srgb_in", not _compat())
	mat_ground.set_shader_parameter("period", d.period)
	_hr_ground()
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
	var x := -span
	var tile_count := 0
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
				if sliced and tile_count % 2 == 0:
					timings.mark("地面网格", start)
					await tree.process_frame
					start = Time.get_ticks_usec()
			z += 128.0
		x += 128.0
	timings.mark("地面网格", start)
	return baked == null or (tile_count == declared_count and baked.get_position() == baked.get_length())


## HR（_tasks/city_hero/street_kit.py）：路面骨料 / 裂缝贴图 hr_ground + 路口车辙 / 补丁图 hr_wear，从内容包取；
## 取不到（旧包 / --city-hero=off / --hr-ground=off 对照用）就不开，着色器照旧
func _hr_ground() -> void:
	if OS.get_cmdline_user_args().has("--city-hero=off") or OS.get_cmdline_user_args().has("--hr-ground=off"):
		return
	# 同 hr_build._tex：内容包就绪走 Content.load_res，没就绪（本机直接进城）按包内路径取
	var content: Node = get_node_or_null("/root/Content")
	var ready := content != null and bool(content.call("is_ready", "map_shibuya"))
	var got: PackedStringArray = []
	for pair: Array in [["hr_gnd", "textures/hr_ground.png"], ["hr_wear", "textures/hr_wear.png"]]:
		if OS.get_cmdline_user_args().has("--hr-ground=no-" + str(pair[0]).substr(3)):      # 对照：--hr-ground=no-gnd / no-wear
			continue
		var rp := "res://content/map_shibuya/" + str(pair[1])
		var t0 := Time.get_ticks_usec()
		var t: Texture2D = null
		if ready:
			t = content.call("load_res", "map_shibuya", str(pair[1]), "Texture2D") as Texture2D
		if t == null and ResourceLoader.exists(rp):
			t = load(rp) as Texture2D
		if t != null:
			mat_ground.set_shader_parameter(str(pair[0]), t)
			mat_ground.set_shader_parameter(str(pair[0]) + "_on", 1.0)
			got.append("%s %d² %.1f ms" % [str(pair[0]), t.get_width(), float(Time.get_ticks_usec() - t0) / 1000.0])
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
func _add_ground_tile(x0: float, z0: float, step: float, ctr: Vector3, vis_begin: float, vis_end: float,
		pos: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array) -> void:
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
	mi.name = "G%d_%d_%d" % [int(x0), int(z0), int(step)]      # 循环世界的邻格按名字认 8 米那档（_build_mirrors）
	add_child(mi)


## 高架（JR 山手线 / 首都高 3 号线 / 过街天桥）：混凝土桥面 + 两侧护墙 + 桥墩。只看、能踩、不破坏
func _build_elevated() -> void:
	var segs: Array = d.props().get("elevated", [])
	if segs.is_empty():
		return
	# PF-55k：默认单面（三角形改成从外面看顺时针）+ 合并平涂着色器；--pf55k-baseline 回到原来的双面 ELEV_SHADER
	var single := not OS.get_cmdline_user_args().has("--pf55k-baseline")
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
		_box_quad(st, a2, b2, sd, hw, top - th, top, Color(0.70, 0.69, 0.66), single)
		# 护墙
		var wall_h := 1.2 if kind != 1 else 1.0
		for side: float in [-1.0, 1.0]:
			var off := sd * side * (hw - 0.2)
			_box_quad(st, a2 + off, b2 + off, sd, 0.2, top, top + wall_h, Color(0.78, 0.77, 0.74), single)
		# 桥墩：每 22 米一对
		var t := 6.0
		while t < ln:
			var p := a + dn * t
			var gy := d.height(p.x, p.y)
			if top - th - gy > 2.0:
				for side2: float in ([-1.0, 1.0] if hw > 5.0 else [0.0]):
					var pp := p + sd * side2 * (hw - 1.4)
					_box_quad(st, pp - dn * 0.8, pp + dn * 0.8, sd, 0.8, gy - 0.5, top - th, Color(0.66, 0.65, 0.62), single)
					_elev_add(pp - dn * 0.8, pp + dn * 0.8, 0.8, top - th, gy - 0.5)
			t += 22.0
		_elev_add(a2, b2, hw, top + 0.0, top - th)
	var mat: ShaderMaterial
	if single:
		# PF-55k：并进 city_cel 的合并着色器（elev 分支），网页上不再为高架单独整套链接一份（PF-55j 估约 1.9 s）
		mat = Cel.unified_mat()
		mat.set_shader_parameter("elev", true)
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
func _box_quad(st: SurfaceTool, a: Vector2, b: Vector2, sd: Vector2, hw: float, y0: float, y1: float, col: Color, cw := false) -> void:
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
		var inward := nv.dot((f0 + (f[2] as Vector3)) * 0.5 - mid) < 0.0
		if inward:
			nv = -nv
		st.set_normal(nv)
		# f0-f1-f2 的叉积朝外 = 从外面看逆时针，单面时倒过来出；朝里的本来就是顺时针，照旧
		var tri: Array = [f[0], f[1], f[2], f[0], f[2], f[3]]
		if cw and not inward:
			tri = [f[0], f[2], f[1], f[0], f[3], f[2]]
		for v: Vector3 in tri:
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
