extends SceneTree
## 窗口 GL 兼容渲染器加 -- --quality=none --web-tier --pf112-props=<冻结的 city_props.gd 绝对路径>。
## 在同一进程、同一份真实栅格和摆点上先后建两套道具。摘要验证和破坏都在计时外，不能拿两次冷暖缓存直接算收益。
const Data := preload("res://scripts/city/city_data.gd")
const World := preload("res://scripts/city/city_world.gd")
const Props := preload("res://scripts/city/city_props.gd")
const Debris := preload("res://scripts/city/city_debris.gd")
const FROZEN := "37b2bd7b03dedda7186a6eadcc4f0373b6d47cec0c943b722e7e36102ea56c9e"


# 另认本轮冻结的街景脚本，避免把此前几轮的模型优化算进本批分格收益。
const FROZEN22 := "769a1da090e4cbab192c121a4cd9349edb78d658d926a91b6c56070f00ab5ba9"


# 只增加本次确实冻结的脚本指纹，防止分格与广告复用混入前一轮的建格优化。
const FROZEN23 := "69fe0eb2d736511ba31764d2223f0ca506ccdb1dfec4c3e8b84d898b5c5799ba"


# 近树和爆破格都在原摘要内。固定本轮改动前的入口，避免沿用旧分格版本混入其它差异。
const FROZEN25 := "4e77d198c75abd40de79cd61f8a54b7985ed5ea2fc2c038332637b40795968b9"


# 对照原先逐件计算旋转基的版本，避免把旧的索引改动一并算进来。
const FROZEN26 := "bf8f832ec82aff145f2eaa39c904007196e8ff377d8afbde7d83542a51f96235"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf112-props="):
			path = a.trim_prefix("--pf112-props=")
	# 无窗口时空缓冲也可能相等。先核对冻结源码，防止两边误用同一份脚本。
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path) or FileAccess.get_sha256(path) not in [FROZEN, FROZEN22, FROZEN23, FROZEN25, FROZEN26]:
		printerr("PF112 PROPS 需要窗口渲染及指定的冻结源码")
		quit(2)
		return
	var prior := GDScript.new()
	prior.source_code = FileAccess.get_file_as_string(path)
	if prior.reload() != OK or prior.source_code == FileAccess.get_file_as_string("res://scripts/city/city_props.gd"):
		quit(2)
		return
	var content := root.get_node("Content")
	if not content.call("ensure", Data.PACK) and not await content.call("wait_ready", Data.PACK):
		quit(2)
		return
	var d := Data.new()
	var ok := await d.load_all(null, self)
	if ok:
		var old := await _one(prior, d)
		var candidate := await _one(Props, d)
		print("PF112 PROPS before=", old, " after=", candidate)
		ok = old.has_all(["built", "damaged", "restored", "meshes"]) and not old.meshes.is_empty() and old == candidate and old.built != old.damaged
	content.call("release", Data.PACK)
	await process_frame
	print("PF112 PROPS ok=", ok)
	quit(0 if ok else 1)


func _one(source: GDScript, d: Data) -> Dictionary:
	# 隔离显示和逐帧动画，只改变建场脚本；真实地面材质接收漆图，爆点沿用真实碎块池。
	var w := World.new()
	w.mobile = OS.get_cmdline_user_args().has("--web-tier")
	w.d = d
	w.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	w.mat_ground = ShaderMaterial.new()
	w.mat_ground.shader = World.SH_GROUND
	root.add_child(w)
	w.debris = Debris.new()
	w.debris.mobile = w.mobile
	w.debris.world = w
	w.add_child(w.debris)
	var p: Variant = source.new()
	p.world = w
	w.add_child(p)
	await process_frame
	var start := Time.get_ticks_usec()
	var wait_us: int = await p.build(self)
	print("PF112 PROPS work_us=", Time.get_ticks_usec() - start - wait_us, " wait_us=", wait_us)
	var result := {}
	# 显式检查建场完成和非空数据，避免脚本提前返回、两组都漏掉同一张表而误报通过。
	if p.visible and p.is_processing() and p._blast_ready and p._kinds.size() == 5 and p._cells.size() >= 8 \
			and p._boards.buffer.size() > 0 and p._frames.instance_count == 404 and p._roof.instance_count == 895 \
			and p._kinds.tree.pts.size() == 3271 and not p._blast_kind_grid.is_empty():
		result["built"] = _digest(p)
		result["meshes"] = _mesh_digest(p)
		# 先按建场索引打掉一棵树，另取一栋的牌子、框和屋顶，再比较主表、分格与恢复状态。
		p.on_blast(p._kinds.tree.pts[0], 3.0, Vector3.RIGHT, 1.0)
		var building := int(p._board_info[0][0])
		p.on_cut(int(p._roof_info[0][0]), -1000.0)
		var taken: MultiMesh = p.take_boards(building, -1000.0, Vector3.ZERO)
		if taken != null and taken.instance_count > 0 and p._kinds.tree.alive[0] == 0:
			result["damaged"] = _digest(p)
			result["taken"] = taken.instance_count
			result["count"] = p.restore()
			result["restored"] = _digest(p)
	w.free()
	await process_frame
	return result


# 实例缓冲不含零件的几何和顶点色。计时后单列七种模型，包括容器内的近树，不改变三段原摘要。
func _mesh_digest(p: Node) -> String:
	var seen := {}
	var rows := []
	for node: Node in p.find_children("*", "MultiMeshInstance3D", true, false):
		var mesh := (node as MultiMeshInstance3D).multimesh.mesh as ArrayMesh
		if mesh == null or seen.has(mesh):
			continue
		seen[mesh] = true
		if mesh.get_surface_count() != 1:
			return ""
		rows.append(mesh.surface_get_arrays(0))
	if rows.size() != 7:
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(rows))
	return ctx.finish().hex_encode()


func _digest(p: Variant) -> String:
	# 字节摘要保留字典插入顺序、单精度实例、颜色和自定义通道。跨版本不比较对象 ID。
	var rows := [p._rng.state, p._board_info, p._roof_info, p._car_st, p._board_of, p._frame_of, p._roof_of,
		p._blast_board_grid, p._blast_board_reach, p._blast_kind_grid, p._tree_grid, p._tree_xf, p.road_paint]
	for kind: String in p._kinds:
		var kd: Dictionary = p._kinds[kind]
		rows.append([kind, kd.pts, kd.alive])
	for mm: MultiMesh in p._cells:
		var cell: Dictionary = p._cells[mm]
		rows.append([mm.instance_count, mm.buffer, cell.ci, cell.li])
	# 格子顺序、局部变换和可见距离决定镜像如何复制，不能只核对主表。
	for node: Node in p.get_children():
		if node is MultiMeshInstance3D:
			var mi := node as MultiMeshInstance3D
			rows.append([str(mi.name), mi.transform, mi.visibility_range_begin, mi.visibility_range_end,
				mi.cast_shadow, mi.multimesh.instance_count, mi.multimesh.buffer])
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(rows))
	return ctx.finish().hex_encode()
