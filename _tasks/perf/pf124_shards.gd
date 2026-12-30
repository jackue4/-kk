extends SceneTree
## PF-124：固定随机种子、镜头和战斗步长；不推进 Boss 的玩法逻辑，渲染慢帧也不改变样本进度。
const B := preload("res://scripts/boss_kit/bk_fx.gd")
const Director := preload("res://scripts/city_boss/cb_director.gd")
const Combat := preload("res://scripts/combat.gd")
const DT := 1.0 / 32.0
var host := Node3D.new()
var eye := Camera3D.new()
var fails := PackedStringArray()
var out := ""
var lite := false
var instanced := false
var fixed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok and not fails.has(reason):
		fails.append(reason)
		printerr("PF124 FAIL ", reason)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	lite = args.has("--lite")
	instanced = B.shard_instances_enabled()
	fixed = args.has("--pf124-ground-ring")
	for arg in args:
		if arg.begins_with("--pf124-out="):
			out = arg.trim_prefix("--pf124-out=")
	if out != "":
		if not out.is_absolute_path() or DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(out) != OK:
			printerr("PF124 截图需要图形窗口和绝对输出目录")
			quit(2)
			return
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1280, 720)
	root.add_child(host)
	host.add_child(eye)
	eye.position = Vector3(18, 14, 23)
	eye.look_at(Vector3.UP)
	eye.fov = 55.0
	eye.current = true
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80, 80)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("363a49")
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.material_override = mat
	host.add_child(ground)
	await _warm()
	B.setup(host, {}, lite)
	B.root.process_mode = Node.PROCESS_MODE_DISABLED
	seed(124)
	_stress()
	await process_frame
	B.clear()
	await process_frame
	_check(B.live() == 0, "特效根释放")
	B.setup(host, {"c_lit": Color.CYAN}, lite)
	B.root.process_mode = Node.PROCESS_MODE_DISABLED
	seed(124)
	B.shards(Vector3.UP * 3.0, 2.2, 32)
	_step(10)
	if instanced:
		var m := B._ring.material_override as ShaderMaterial
		_check(m.get_shader_parameter("lit") == Color.CYAN, "换首领调色板")
		_check(B._ring.multimesh.visible_instance_count == 32, "可见实例数")
	await _capture("shards_" + ("ring" if instanced else "pool"))
	_step(22)
	await _wave()
	await _realtime()
	var old_root := B.root
	B.shards(Vector3.ZERO, 0.5, 4)
	B.clear()
	await process_frame
	await process_frame
	_check(not is_instance_valid(old_root) and B.live() == 0 and B.pool_stats()["idle"] == 0, "带活动槽撤场")
	host.queue_free()
	await process_frame
	print("PF124 RESULT instanced=", instanced, " lite=", lite, " ground_fix=", fixed, " ok=", fails.is_empty(), " errors=", fails)
	quit(0 if fails.is_empty() else 1)


func _warm() -> void:
	# 使用真实导演的建样分支；不把导演加入树，避免触发怪物、地形和战斗入口。
	var d := Director.new()
	var samples := Node3D.new()
	eye.add_child(samples)
	var path := B.SH_CRYSTAL.resource_path
	_check(d._spawn_warm_sample(path, samples, Vector3(-0.1, 0, -1.1)), "普通晶体样本")
	if instanced:
		_check(d._spawn_warm_sample(path + "#shards", samples, Vector3(0.1, 0, -1.1)), "实例样本")
		var mi := samples.get_child(1) as MultiMeshInstance3D
		_check(mi != null and mi.multimesh.mesh == B.crystal() and mi.multimesh.visible_instance_count == 1, "实例布局")
		var material := mi.material_override as ShaderMaterial
		_check(material.shader == B.SH_CRYSTAL and material.next_pass == null and is_equal_approx(float(material.get_shader_parameter("glow")), 0.4), "实例材质")
	_check(not is_instance_valid(B._ring), "黑幕误建战斗环")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	d.free()
	samples.queue_free()
	await process_frame


func _step(count: int) -> void:
	for i in count:
		for child: Node in B.root.get_children():
			if child is B.Fx and child.on:
				child._process(DT)
			elif child is MultiMeshInstance3D and child.is_processing():
				child.call("_process", DT)


func _stress() -> void:
	var before := B.made_nodes
	var mats := B.made_mats
	var batch := 8 if lite else 12
	var high := 0
	var peak_us := 0
	var start := Time.get_ticks_usec()
	for i in 64:
		var t := Time.get_ticks_usec()
		B.shards(Vector3.UP, 1.2, batch)
		var expected := mini(8, i + 1) * batch
		_check(B.live() == expected, "连续出片或到寿命回收计数")
		high = maxi(high, B.live())
		if i == 0:
			Combat.hold = true
			_step(33)
			Combat.hold = false
			_check(B.live() == batch, "顿帧时误回收")
			B.root.global_position += Vector3(100, 0, -90)
		_step(4)
		peak_us = maxi(peak_us, Time.get_ticks_usec() - t)
	_step(32)
	var cost := Time.get_ticks_usec() - start
	var st := B.pool_stats()
	_check(B.live() == 0 and st["idle"] == B.root.get_child_count(), "空闲计数")
	print("PF124 stress batches=64 count=", batch * 64, " peak=", high, " nodes=", B.made_nodes - before,
		" mats=", B.made_mats - mats, " total_us=", cost, " peak_batch_us=", peak_us, " pool=", st)
	if not instanced:
		return
	var ring := B._ring
	var cap := ring.sizes.size()
	_check(B.made_nodes - before == 1 and B.made_mats - mats == 1, "常规峰值建样次数")
	_check(ring.reused == batch * 64 - cap and ring.overflow == 0 and ring.high == high, "环形槽未复用")
	_check(not ring.is_processing() and ring.multimesh.visible_instance_count == 0, "空闲未停")
	# 超出环容量仍须保留全部既有碎晶，并验证世界挪动后新槽使用正确的局部坐标。
	var slot := ring.head
	var pos := Vector3(6, 1, 3)
	B.shards(pos, 1.0, cap + 3)
	_check(B.live() == cap + 3 and ring.overflow == 3 and ring.active == cap, "满环挤掉旧碎晶")
	_check(B.root.to_global(ring.positions[slot]).is_equal_approx(pos), "循环世界位置")
	var v := ring.velocities[slot]
	v.y -= 30.0 * DT
	_step(1)
	_check(B.root.to_global(ring.positions[slot]).distance_to(pos + v * DT) < 0.0001, "首帧重力积分")
	_step(31)
	_check(B.live() == 0 and B.root.get_child_count() == 4 and ring.active == 0, "超量回退未排空")


func _realtime() -> void:
	# 定步对照之外再让引擎实际调度一次，避免手动调用掩盖空闲停转后未重新唤醒的问题。
	B.root.process_mode = Node.PROCESS_MODE_INHERIT
	var until := Time.get_ticks_msec() + 6000
	var start := Time.get_ticks_usec()
	var prior := start
	var peak_us := 0
	var emitted := 0
	for i in 12:
		B.shards(Vector3.UP, 0.8, 6)
		emitted += 6
		await process_frame
		var now := Time.get_ticks_usec()
		peak_us = maxi(peak_us, now - prior)
		prior = now
	while B.live() > 0 and Time.get_ticks_msec() < until:
		await process_frame
		var now := Time.get_ticks_usec()
		peak_us = maxi(peak_us, now - prior)
		prior = now
	_check(B.live() == 0 and B.pool_stats()["idle"] == B.root.get_child_count(), "真实帧未唤醒或未回收")
	print("PF124 realtime emitted=", emitted, " elapsed_us=", Time.get_ticks_usec() - start, " peak_us=", peak_us, " live=", B.live())


func _wave() -> void:
	var wave := B.wave(Vector3.ZERO, 3.0, 7.0, 1.8, 1.25, {"kick": false})
	var pivot := wave.get_child(1) as Node3D
	var plate := pivot.get_child(0) as MeshInstance3D
	var m := plate.material_override as ShaderMaterial
	for t: float in [0.5, 1.125]:
		wave.tick.call(wave, t, DT)
		var radius := 3.0 + 7.0 * t
		_check(is_equal_approx(float(wave.get_meta("r")), radius), "波半径")
		var life: Variant = m.get_shader_parameter("life")
		var band: Variant = m.get_shader_parameter("band")
		if fixed:
			_check(life != null and is_equal_approx(float(life), minf((1.25 - t) / 0.4, 1.0)), "贴地圈收尾")
			_check(band != null and is_equal_approx(float(band), clampf(5.0 / radius, 0.03, 0.6)), "贴地圈带宽")
			_check(is_equal_approx(plate.global_position.y, 0.25), "贴地高度")
		else:
			_check((life == null or is_equal_approx(float(life), 1.0)) and (band == null or is_equal_approx(float(band), 0.1)), "默认画面改变")
			_check(is_equal_approx(plate.global_position.y, 1.8 * 2.6 * 0.25), "默认高度改变")
		print("PF124 wave t=", t, " radius=", radius, " y=", plate.global_position.y, " life=", life, " band=", band)
		await _capture(("fixed_" if fixed else "default_") + ("middle" if t < 1.0 else "end"))
	wave.finish()
	var air := B.wave(Vector3.UP, 2, 4, 1, 1, {"air": true})
	_check(air.get_child_count() == 1, "空中波误挂贴地圈")
	air.finish()


func _capture(label: String) -> void:
	if out.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out.path_join(("lite_" if lite else "desktop_") + label + ".png")
	_check(img != null and img.get_size() == Vector2i(1280, 720) and img.save_png(path) == OK, "截图 " + path)
