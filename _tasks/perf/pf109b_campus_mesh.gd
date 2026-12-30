extends SceneTree
## 主控在游戏源码下运行，旧建法在 -- 后加 --pf109b-baseline。
## godot --path . --rendering-method gl_compatibility -s res://_tasks/perf/pf109b_campus_mesh.gd -- --web-tier
## 只测校园自身。帧间隔包含等待和渲染，完整开机峰值另跑主场景的预热探针。

const Campus := preload("res://scripts/academy/ac_campus.gd")
var _terrain := false
var _built_us := 0
var _ok := true
var _frames := PackedInt64Array()


func _initialize() -> void:
	_run.call_deferred()


func _stamp() -> void:
	_frames.append(Time.get_ticks_usec())


func _run() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	campus.terrain_ready.connect(func() -> void: _terrain = true)
	campus.visuals_ready.connect(func() -> void: _built_us = Time.get_ticks_usec())
	var baseline := OS.get_cmdline_user_args().has("--pf109b-baseline")
	await process_frame
	var before := OS.get_static_memory_usage()
	# 监听早于建场协程，避免把下一帧的首批网格算进同步建场帧。
	process_frame.connect(_stamp)
	var first := Time.get_ticks_usec()
	_frames.append(first)
	campus.setup(true, true)
	var setup_us := Time.get_ticks_usec() - first
	if not _terrain or not campus.data.has("spawn"):
		push_error("PF109B 当帧未取得栅格或出生点")
		quit(1)
		return
	var spawn: Array = campus.data["spawn"]
	var x := float(spawn[0])
	var z := float(spawn[2])
	var ground := campus.ground(x, z)
	var solid := campus.solid(x, z)
	while _built_us == 0 or _frames[-1] <= _built_us:
		await process_frame
		if Time.get_ticks_usec() - first > 60000000:
			push_error("PF109B 校园建场超时")
			quit(1)
			return
	process_frame.disconnect(_stamp)
	var frames := _frames.size() - 1
	var first_us := _frames[1] - _frames[0]
	var worst_us := 0
	var worst_frame := 0
	for i in range(1, _frames.size()):
		var us := _frames[i] - _frames[i - 1]
		if us > worst_us:
			worst_us = us
			worst_frame = i
	var resident := OS.get_static_memory_usage()
	var peak := OS.get_static_memory_peak_usage()
	var buffers := int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))
	_ok = ground > -100.0 and ground == campus.ground(x, z) and solid == campus.solid(x, z)
	print("PF109B BUILD baseline=%s setup_us=%d wall_us=%d frames=%d first_us=%d worst_us=%d worst_frame=%d ground=%s solid=%s" %
			[baseline, setup_us, _built_us - first, frames, first_us, worst_us, worst_frame, ground, solid])
	print("PF109B MEMORY static_before=%d static_after=%d process_peak=%d engine_buffers=%d" % [before, resident, peak, buffers])
	var total := Vector3i.ZERO
	var groups: Dictionary = campus.data["groups"]
	for nm: String in groups:
		var group := Vector3i.ZERO
		var count := 1
		if not baseline and Campus.REGIONS.has(nm):
			count = Campus.REGIONS[nm].size()
		for i in count:
			var key := campus._part_name(nm, i)
			group += _surface(key, campus.mesh(key), baseline)
		if group.x != int(groups[nm]["n"]) or group.y != int(groups[nm]["t"]) * 3:
			push_error("PF109B 顶点或三角形数量不符：" + nm)
			_ok = false
		total += group
	print("PF109B RESULT ok=%s vertices=%d indices=%d surface_bytes=%d" % [_ok, total.x, total.y, total.z])
	quit(0 if _ok else 1)


func _surface(key: String, am: ArrayMesh, baseline: bool) -> Vector3i:
	if am == null or am.get_surface_count() != 1:
		push_error("PF109B 网格缺失：" + key)
		_ok = false
		return Vector3i.ZERO
	# 按引擎实际格式取步长。回读索引会扩成 32 位，且额外分配会污染峰值。
	var fmt := am.surface_get_format(0)
	var n := am.surface_get_array_len(0)
	var indices := am.surface_get_array_index_len(0)
	var stride := RenderingServer.mesh_surface_get_format_vertex_stride(fmt, n)
	stride += RenderingServer.mesh_surface_get_format_normal_tangent_stride(fmt, n)
	stride += RenderingServer.mesh_surface_get_format_attribute_stride(fmt, n)
	var width := RenderingServer.mesh_surface_get_format_index_stride(fmt, n)
	var compressed := (fmt & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0
	var bytes := n * stride + indices * width
	if (not baseline and (n > 65535 or width != 2)) or compressed != (not baseline and key not in Campus.FULL_PRECISION):
		push_error("PF109B 网格格式不符：" + key)
		_ok = false
	print("PF109B MESH group=%s vertices=%d indices=%d bits=%d compressed=%s stride=%d bytes=%d" %
			[key, n, indices, width * 8, compressed, stride, bytes])
	return Vector3i(n, indices, bytes)
