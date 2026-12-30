extends SceneTree
## -s res://_tasks/perf/pf112_mirrors.gd -- --quality=none [--web-tier] [--pf89-baseline-mirror]
## 有窗口加 --pf112-out=绝对目录 保存接缝图，再加 --pf112-textures 比对贴图。联机实图只建视图，模拟已解包的房间战损，不连服、不启动本机导演。
## 两次独立进程分别对烘焙输入断言，防止基线和优化共享同一处空数组错误而同时通过。

const View := preload("res://scripts/net_v2/city_view.gd")
const Quality := preload("res://scripts/quality.gd")
const PACK := "map_shibuya"
# 这栋东侧高楼从周期边界两边都看得见，截断后的顶层在原楼顶下方近百米。
const TOWER := 750
const AIM := Vector3(420, 140, 62)
const CUT_LAYER := 12

var _args := OS.get_cmdline_user_args()
var _city: View
var _cam: Camera3D
var _out := ""
var _fail := PackedStringArray()
var _last := 0
var _frames := PackedFloat64Array()
# 脚本异常会提前返回。必须逐项跑完才签，不以没有显式错误作为通过依据。
var _checked_sides := 0
var _shots := 0


func _initialize() -> void:
	_run.call_deferred()


func _sample() -> void:
	var now := Time.get_ticks_usec()
	_frames.append((now - _last) / 1000.0)
	_last = now


func _run() -> void:
	for arg in _args:
		if arg.begins_with("--pf112-out="):
			_out = arg.trim_prefix("--pf112-out=")
	var baseline := _args.has("--pf89-baseline-mirror")
	var mobile := _args.has("--touch") or DisplayServer.is_touchscreen_available() or OS.has_feature("web") or _args.has("--web-tier")
	if _args.has("--pf112-textures") and _out.is_empty():
		push_error("贴图对照需指定 --pf112-out=绝对目录")
		quit(1)
		return
	if not _out.is_empty():
		if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(_out) != OK:
			push_error("有截图要求时需有窗口和可写目录")
			quit(1)
			return
		_out = _out.path_join(("base" if baseline else "on") + ("_mobile_" if mobile else "_desktop_"))
	for bad in ["--pf52a-baseline", "--pf52a-no-shader", "--pf52a-no-mirrors", "--pf89-baseline", "--city-nomirror"]:
		if _args.has(bad):
			push_error("混入其他对照开关：" + bad)
			quit(1)
			return
	var content := root.get_node("Content")
	if not content.call("ensure", PACK) and not await content.call("wait_ready", PACK):
		quit(1)
		return
	var before := OS.get_static_memory_usage()
	_city = View.new()
	_city.mobile = mobile
	root.add_child(_city)
	await process_frame
	_last = Time.get_ticks_usec()
	process_frame.connect(_sample)
	var ready := await _city.prepare_view()
	await process_frame
	process_frame.disconnect(_sample)
	_frames.sort()
	# 离屏截图、回读和战损夹具都放在计时之后，避免污染镜像合批及进图帧时。
	print("PF112 VIEW ", JSON.stringify({"baseline_mirror": baseline, "mobile": mobile, "selected": Quality.current(),
		"effective": Quality.effective(), "renderer": RenderingServer.get_current_rendering_method(),
		"mirror_us": _city.load_timings.sections.get("镜像合批与索引", -1), "frames": _frames.size(),
		"p50_p95_p99_max_ms": [_frames[int(_frames.size() * 0.5)], _frames[int(_frames.size() * 0.95)], _frames[int(_frames.size() * 0.99)], _frames[-1]],
		"static_before": before, "static_ready": OS.get_static_memory_usage(), "static_process_peak": OS.get_static_memory_peak_usage()}))
	if ready:
		_check_meshes()
		for arg in _args:
			if arg.begins_with("--pf112-elevated=") and not _check_elevated(arg.trim_prefix("--pf112-elevated=")):
				_fail.append("高架网格或落脚索引对照失败")
		if _fail.is_empty():
			await _seam()
	else:
		_fail.append("prepare_view")
	if _checked_sides != 4 or (not _out.is_empty() and _shots < (11 if _args.has("--pf112-textures") else 4)):
		_fail.append("接缝或截图未完成")
	_city.free()
	content.call("release", PACK)
	await process_frame
	await process_frame
	print("PF112 RESULT ", JSON.stringify({"ok": _fail.is_empty(), "failed": Array(_fail),
		"static_after": OS.get_static_memory_usage(), "shots": _out}))
	quit(0 if _fail.is_empty() else 1)


# 真实进图的计时结束后再用同一份高架表重放冻结和当前入口，防止改绕序或漏面仍通过镜像数量检查。
func _check_elevated(path: String) -> bool:
	const FROZEN := "4118bc6c83ed62b80062114f76ead4f25c1604e6a4d33ee65410e44a9b29b8f8"
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != FROZEN:
		return false
	var prior := GDScript.new()
	prior.source_code = FileAccess.get_file_as_string(path)
	var current: GDScript = load("res://scripts/city/city_world_scene.gd")
	if prior.reload() != OK or prior.source_code == current.source_code:
		return false
	var live := _city.world.get_node_or_null("Elevated") as MeshInstance3D
	if live == null or live.mesh == null or live.mesh.get_surface_count() != 1 or _city.world._elev.is_empty():
		return false
	# 通用 Mesh 接口不保证提供 ArrayMesh 的长度方法，直接核对实际顶点通道的长度。
	var channels := live.mesh.surface_get_arrays(0)
	var vertices := (channels[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var arrays := var_to_bytes(channels)
	var times := PackedInt64Array()
	for script: GDScript in [prior, current]:
		var replay: Variant = script.new()
		replay.d = _city.data
		var start := Time.get_ticks_usec()
		replay._build_elevated()
		times.append(Time.get_ticks_usec() - start)
		var mi := replay.get_node_or_null("Elevated") as MeshInstance3D
		var same := mi != null and mi.mesh != null and mi.mesh.get_surface_count() == 1 and mi.cast_shadow == live.cast_shadow \
			and var_to_bytes(mi.mesh.surface_get_arrays(0)) == arrays and var_to_bytes(replay._elev) == var_to_bytes(_city.world._elev) \
			and var_to_bytes(replay._elev_hash) == var_to_bytes(_city.world._elev_hash)
		replay.free()
		if not same:
			return false
	print("PF112 ELEVATED vertices=", vertices, " old_new_us=", times)
	return vertices > 0 and vertices % 36 == 0 and times.size() == 2


func _check_meshes() -> void:
	var w := _city.world
	var counts := [0, 0, 0, 0]
	var sizes := [0, 0, 0, 0]
	for tile: Dictionary in _city.data.tiles:
		var pos: PackedVector3Array = tile.pos
		if pos.is_empty():
			continue
		var q := int(pos[0].x >= 0.0) + 2 * int(pos[0].z >= 0.0)
		counts[q] += 1
		sizes[q] += pos.size()
	if w._mirror_parts.size() != 4:
		_fail.append("象限数")
		return
	for q in 4:
		var parts: Array = w._mirror_parts[q]
		var mesh: ArrayMesh = parts[0] if not parts.is_empty() else null
		var actual := mesh.surface_get_array_len(0) if mesh != null and mesh.get_surface_count() == 1 else 0
		print("PF112 Q ", q, " tiles=", counts[q], " input=", sizes[q], " generated=", actual)
		if counts[q] == 0 or actual == 0 or sizes[q] != actual:
			_fail.append("象限%d顶点" % q)
	var win: Variant = w.mat_bldg.get_shader_parameter("far_win")
	var distance_m := float(Quality.value("far_win", 300.0 if _city.mobile else 0.0))
	var expected := Vector2(distance_m - 24.0, distance_m) if distance_m > 0 and not _args.has("--pf52c-baseline") else Vector2.ZERO
	var far: Variant = w._mat_far.get_shader_parameter("far_win") if w._mat_far != null else null
	print("PF112 WINDOW actual=", win, " expected=", expected, " far=", far)
	if w.mat_bldg != w._mat_intact or win != expected or (expected != Vector2.ZERO and far != Vector2(-2, -1)):
		_fail.append("完好材质或远窗")
	if not _city.data.is_core(TOWER) or _city.data.bid_at(AIM.x, AIM.z) != TOWER or _city.data.b_top[TOWER] <= AIM.y:
		_fail.append("固定塔楼已变，请更新机位")


func _seam() -> void:
	var w := _city.world
	_city.visible = true
	_cam = Camera3D.new()
	_cam.far = _city.PF93_FAR if _city.mobile else 2600.0
	_cam.fov = 24.0
	_city.add_child(_cam)
	_cam.make_current()
	if not _out.is_empty():
		_city._load_sky()
	await _views(false)
	# 从视图提交处触发真实的首次挂接；只给截断，不给过期下落实例，避免依赖演出时长。
	var ok := _city.room_publish({"generation": 1, "full": true, "seed": 710, "last": 1, "tick": 50,
		"blasts": [], "cuts": {TOWER: [2, 1, TOWER, CUT_LAYER]}, "falls": {}, "blocks": {}, "rubble": {}})
	if not ok or _city.dk_city == null:
		_fail.append("房间战损挂接")
		return
	# 视图尚未接管玩家，单独放行破坏调度，不启用移动、战斗和导航。
	_city.dk_city.process_mode = Node.PROCESS_MODE_ALWAYS
	var win: Variant = w.mat_bldg.get_shader_parameter("far_win")
	if w._mat_dk.get_shader_parameter("far_win") != win or _city.dk_city.dk.quad_params.get("far_win") != win:
		_fail.append("受损或体素远窗")
	for i in 240:
		await process_frame
		if _city.dk_city.dk.cut_of(TOWER) == CUT_LAYER * 8.0:
			break
	w._dk_mark_damage()
	if _city.dk_city.dk.cut_of(TOWER) != CUT_LAYER * 8.0 or not w._damaged_quadrants.has(3):
		_fail.append("截断未落地")
	await _views(true)
	if _args.has("--pf112-textures"):
		await _textures()


func _views(damaged: bool) -> void:
	var w := _city.world
	var period := _city.data.period
	for mirror in [false, true]:
		var shift := Vector3.LEFT * period if mirror else Vector3.ZERO
		var eye := Vector3(period * 0.5 + (1.0 if mirror else -1.0), 166.0, AIM.z) + shift
		_cam.look_at_from_position(eye, AIM + shift)
		w._tick_mirrors(eye)
		for i in 100:
			if not w._mirror_fill_pending:
				break
			w._tick_mirrors(eye)
		var key := ("cut_" if damaged else "intact_") + ("mirror" if mirror else "main")
		var mi: MeshInstance3D
		if mirror:
			var id := Vector3i(w._mirror_offsets.find(shift), 3, 0)
			var holder: Node3D = w._mirror_static.get(id)
			if holder != null:
				mi = holder.get_node_or_null("Building") as MeshInstance3D
		else:
			for entry: Dictionary in w._tiles_core:
				if (entry.mi as MeshInstance3D).mesh.get_aabb().has_point(AIM):
					mi = entry.mi
					break
		var ok := mi != null and mi.is_visible_in_tree() and mi.global_position == shift and mi.material_override == (w._mat_dk if damaged else w.mat_bldg)
		print("PF112 SEAM ", key, " ok=", ok)
		if not ok or w._mirror_fill_pending:
			_fail.append(key)
		_checked_sides += 1
		if not _out.is_empty():
			await _save(key)


func _save(key: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty() or img.save_png(_out + key + ".png") != OK:
		_fail.append("截图 " + key)
	else:
		_shots += 1


# 只在截图夹具里替换 GPU 纹理，不改地类、道路查询、烘焙数据。图集只做预览，实际压缩结果需重导后核对。
func _textures() -> void:
	var w := _city.world
	var board: ShaderMaterial = w.props.board_mat
	var atlas: Texture2D = w.props.atlas
	var gmap: Texture2D = w.mat_ground.get_shader_parameter("gmap")
	if not atlas is CompressedTexture2D or gmap == null:
		_fail.append("图集回退或无地面图")
		return
	var img := atlas.get_image()
	if img == null or img.is_empty():
		_fail.append("广告回读")
		return
	print("PF112 TEXTURES atlas=", img.get_size(), " logical=", atlas.get_size(), " gmap=", gmap.get_size())
	# 固定大屏动画时刻，避免两图的广告内容本身发生切换。
	var fixed := Shader.new()
	fixed.code = board.shader.code.replace("TIME", "3.0")
	board.shader = fixed
	board.set_shader_parameter("atlas", atlas)
	_cam.fov = 65.0
	var near := [INF, INF, INF]
	var faces := [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]
	for row: Array in w.props.get("_board_info"):
		var kind := roundi((row[2] as Color).g)
		var pose: Transform3D = row[1]
		if bool(row[3]) and kind >= 0 and kind < 3 and pose.origin.length_squared() < near[kind]:
			near[kind] = pose.origin.length_squared()
			faces[kind] = pose
	var preview: Texture2D
	if img.get_width() == 2048:
		# 直接取原图集的第一级 mip 近似 1024 导入，保留余下 mip，避免混入无压缩和无 mip 的差异。
		if not img.has_mipmaps():
			_fail.append("图集缺少多级纹理")
			return
		var mip := Image.create_from_data(1024, 1024, true, img.get_format(), img.get_data().slice(img.get_mipmap_offset(1)))
		preview = ImageTexture.create_from_image(mip)
	elif img.get_width() != 1024:
		_fail.append("图集尺寸异常")
	for i in 3:
		if near[i] == INF:
			_fail.append("缺少广告种类%d" % i)
			continue
		var pose: Transform3D = faces[i]
		var extent := maxf(pose.basis.x.length(), pose.basis.y.length())
		var eye := pose.origin + pose.basis.z.normalized() * maxf(2.0, extent)
		_cam.look_at_from_position(eye, pose.origin)
		w._tick_mirrors(eye)
		await _save("atlas%d_%d" % [i, img.get_width()])
		if preview != null:
			board.set_shader_parameter("atlas", preview)
			await _save("atlas%d_preview" % i)
			board.set_shader_parameter("atlas", atlas)
	var road := gmap.get_image()
	if road == null or road.is_empty():
		_fail.append("地表回读")
		return
	# 地表只有连续覆盖率和距离两个通道参与降采样，地类索引保持原值。
	road.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	var small := ImageTexture.create_from_image(road)
	var y := _city.data.height(0.0, 0.0)
	for h: float in [2.0, 35.0]:
		var eye := Vector3(16, y + h, 14)
		_cam.look_at_from_position(eye, Vector3(0, y, 0))
		w._tick_mirrors(eye)
		for tex: Texture2D in [gmap, small]:
			w.mat_ground.set_shader_parameter("gmap", tex)
			await _save("ground%d_%d" % [int(h), tex.get_width()])
	w.mat_ground.set_shader_parameter("gmap", gmap)
