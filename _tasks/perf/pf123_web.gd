extends "res://_tasks/sim_test/map_route.gd"
## 主工程直接继承现有路线，避免普通导入找不到临时父脚本。仅在隔离测量工程先复制原 map_route.gd
## 为同目录的 pf123_base.gd，再用本文件覆盖 map_route.gd，并把副本首行的 map_route.gd 改为 pf123_base.gd，避免自继承。
## 正式入口仍负责大厅就绪。加 --pf123-play 在剑的单技能计划后验证真实首刀和复放，不动档案、玩家、相机、网络和技能状态。
const WARM_123 := preload("res://scripts/warmup.gd")
const FX_123 := preload("res://scripts/hero_fx.gd")
const SWORD_123 := "res://scripts/heroes/kit_canghong3.gd"
const WATCH_123 := ["kit_canghong2.gd", "cg_oath.gd", "kit_canghong3.gd"]


# 只以路径登记化龙，避免未开启选测的包提前载入脚本，污染原剑迹对照。
const DRAGON_123 := "res://scripts/heroes/kit_dragon.gd"
const DRAGON_WATCH_123 := ["dragon_body.gd", "dragon_fx.gd", "kit_dragon.gd"]


func _cached_123(files: Array = WATCH_123) -> Dictionary:
	# 只观察资源路径，提前 load 会把字节码冷载和首次建样混成热缓存成绩。
	var hits := {}
	for file: String in files:
		hits[file] = ResourceLoader.has_cached(SWORD_123.get_base_dir().path_join(file))
	return hits


func _run() -> void:
	_t0 = Time.get_ticks_usec()
	_room = bool(m.get("_server_room"))
	if not await _hub_ready(300.0):
		_emit("done", {"ok": false, "reason": "大厅未就绪"})
		_finish()
		return
	_emit("boot", {"web": OS.has_feature("web"), "room": _room, "mobile": bool(m.get("_mobile")),
		"low_mem": WARM_123.low_mem, "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "engine_ms": Time.get_ticks_msec()})
	await _wait(_argf("--mr-settle=", 2.0))
	var before := _cached_123()
	_emit("pf123.before", {"cached": before, "mem": _mem(), "lights": Vfx.lights})
	# 日志桥、内存采样放在整个试验前后，避免它们占用任一建样或首次绘制帧。
	await get_tree().process_frame
	var result := await _warm_123(SWORD_123, WATCH_123)
	_emit("pf123.sword", result)
	var cold: bool = not before.values().has(true) and result["loads_us"].size() == WATCH_123.size()
	var passed: bool = result["ok"]
	var released: bool = result["released"]
	# 预热日志先发完再播放，分别对照每段的网页编译计数，不混入原预热耗时或内存采样。
	if passed and OS.get_cmdline_user_args().has("--pf123-play"):
		var pair := await play_123(self, _emit)
		passed = pair["ok"]
		released = released and pair["released"]
		if not passed:
			_emit("pf123.failed", pair)
	# 选测排在原剑迹段后，只交给单技能计划。真实大厅不能像桌面夹具那样覆盖档案和强制升阶。
	if passed and OS.get_cmdline_user_args().has("--pf123-dragon"):
		await get_tree().process_frame
		var dragon := await _warm_123(DRAGON_123, DRAGON_WATCH_123)
		_emit("pf123.dragon", dragon)
		passed = dragon["ok"]
		released = released and dragon["released"]
		for n in 2:
			if not passed:
				break
			var claw := await _claw_123()
			_emit("pf123.claw%d" % (n + 1), claw)
			passed = claw["ok"]
			released = released and claw["cleared"]
	_emit("done", {"ok": passed, "cold": cold, "released": released,
		"total_ms": _round(float(Time.get_ticks_usec() - _t0) / 1000.0), "mem": _mem()})
	_finish()


# 只走 cg_m1._s1_a 的第一刀绘制。画面号 40 是旧刀光，51 会查找远端玩家并延时触发命中特效，
# 因此直接调正式的 trail，让原网格、材质和补间实际播放。两端都在预热后才取脚本，避免污染冷载。
static func play_123(parent: Node, report: Callable = Callable()) -> Dictionary:
	var path := "res://scripts/heroes/cg_m1_fx.gd"
	if not FX_123.ok() or not Vfx.root.has_meta("cgm1_arc_150") or not ResourceLoader.has_cached(path):
		return {"ok": false, "released": true, "reason": "首刀绘制脚本或网格未预热"}
	var fx := load(path) as GDScript
	var vp := SubViewport.new()
	vp.size = Vector2i(384, 216)
	vp.own_world_3d = true
	vp.transparent_bg = true
	# 空世界会把大厅的深度雾程序换成无雾程序，额外冷编译会被误记为预热漏项。保留空场参数单独复现。
	var main := parent.get_viewport()
	var blank := OS.get_cmdline_user_args().has("--pf123-blank")
	if not blank:
		vp.msaa_3d = main.msaa_3d
		vp.screen_space_aa = main.screen_space_aa
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(vp)
	var eye := Camera3D.new()
	eye.position = Vector3(0.0, 1.8, 4.5)
	# 对齐正式解锁观察器的相机优先级。只借用环境，不写回共享资源。
	if not blank:
		var camera := main.get_camera_3d()
		eye.environment = camera.environment if camera != null and camera.environment != null else main.find_world_3d().environment
	vp.add_child(eye)
	eye.look_at(Vector3(0.0, 0.0, -1.6))
	eye.current = true
	var stage := Node3D.new()
	vp.add_child(stage)
	var ref_vp: WeakRef = weakref(vp)
	var rows := []
	var tree := parent.get_tree()
	# 两次沿用同一台相机和同一视口，空画两帧后计时，避免把建视口当成首放。
	for n in 2:
		await tree.process_frame
		await tree.process_frame
		var row := await _trail_123(fx, stage)
		row["environment"] = "blank" if blank else ("camera" if eye.environment != null else "none")
		rows.append(row)
		if report.is_valid():
			report.call("pf123.play%d" % (n + 1), row)
		if not row["ok"]:
			break
	vp.queue_free()
	await tree.process_frame
	await tree.process_frame
	var released := ref_vp.get_ref() == null
	return {"ok": released and rows.size() == 2 and rows[1]["ok"], "released": released, "plays": rows}


static func _trail_123(fx: GDScript, stage: Node3D) -> Dictionary:
	var root := Vfx.root
	var first := root.get_child_count()
	var swing := Vector3(-0.45, 1.0, 0.0).normalized()
	var start := Time.get_ticks_usec()
	var colors: Array = fx.call("pal4", fx.call("slash_col", 1), false)
	fx.call("trail", Vector3.ZERO, Vector3.FORWARD, swing, 2.7, 150, colors, 0.3)
	var sync_us := Time.get_ticks_usec() - start
	# 改 Vfx.root 会回收精灵池并触发贴图切换。只接走本次同步创建的刀光和碎瓣，主视口一帧也不画。
	var primary: ShaderMaterial = null
	for i in range(root.get_child_count() - 1, first - 1, -1):
		var piece := root.get_child(i) as MeshInstance3D
		if piece == null:
			continue
		var mat := piece.material_override as ShaderMaterial
		if mat == null or mat.shader == null or mat.shader.resource_path.get_file() not in ["cg_trail.gdshader", "cg_petal.gdshader"]:
			continue
		if i == first and mat.shader.resource_path.get_file() == "cg_trail.gdshader":
			primary = mat
		piece.reparent(stage)
	if primary == null:
		return {"ok": false, "reason": "首刀没有生成剑迹"}
	var count := stage.get_child_count()
	var setup_us := Time.get_ticks_usec() - start - sync_us
	var tree := stage.get_tree()
	var vp := stage.get_viewport() as SubViewport
	var frames: Array[int] = []
	var last := start
	var age := 0.0
	# 对齐原桌面首放的六帧窗口。低帧率时在刀光消散前提前取证并报告实际帧数，读回始终在计时外。
	for frame in 6:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		frames.append(now - last)
		last = now
		age = float(primary.get_shader_parameter("age"))
		if age >= 0.45:
			break
	var img := vp.get_texture().get_image()
	var area := 0
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGBA8)
		area = img.get_used_rect().get_area()
	var visible := area > 0 and area < vp.size.x * vp.size.y and age > 0.0
	# 等原补间自行回收全部节点，避免复放承接前一刀的活跃网格。超时由上层连同临时视口兜底销毁。
	var deadline := Time.get_ticks_msec() + 3000
	while stage.get_child_count() > 0 and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	var cleared := stage.get_child_count() == 0
	return {"ok": visible and cleared, "sync_us": sync_us, "isolate_us": setup_us, "nodes": count,
		"frames_us": frames, "peak_us": frames.max(), "age": age, "bounds_area": area, "cleared": cleared}


func _draw_id_123(sample: Node3D) -> String:
	# 对齐桌面 PF123 DRAW 的渲染类型与着色器名，数量一致也要能查出顺序变化。
	var tag := "draw/" + sample.get_class()
	if sample is GeometryInstance3D:
		var mat := (sample as GeometryInstance3D).material_override as ShaderMaterial
		if mat != null and mat.shader != null:
			tag += "/" + mat.shader.resource_path.get_file()
	return tag


# 103 同步出第一道、后两道由原补间延时创建。只观察本地画面，不调用施法、命中、广播或结算。
# 不替换共享根，也不挪走补间节点，避免精灵池重建或后两道爪痕落在另一视口。
func _claw_123() -> Dictionary:
	var eye := get_viewport().get_camera_3d()
	if eye == null or not FX_123.ok() or not Vfx.root.has_meta("dfx_claw"):
		return {"ok": false, "cleared": true, "reason": "缺少化龙相机、特效根或爪痕网格"}
	var root := Vfx.root
	var mesh := root.get_meta("dfx_claw") as ArrayMesh
	var refs: Array[WeakRef] = []
	var track := func(child: Node) -> void:
		if child is MeshInstance3D and (child as MeshInstance3D).mesh == mesh:
			refs.append(weakref(child))
	await get_tree().process_frame
	var front := -eye.global_basis.z.normalized()
	var pos := eye.global_position + front * 4.0
	var first := root.get_child_count()
	var cached: bool = (root.get_meta("hfx_kits", {}) as Dictionary).has(103)
	var start := Time.get_ticks_usec()
	FX_123.play(103, pos, front, 0.0, Color.WHITE)
	var sync_us := Time.get_ticks_usec() - start
	# 同步计时结束才安装观察，避免把同步创建的其它粒子回调算进派发耗时。
	for i in range(first, root.get_child_count()):
		track.call(root.get_child(i))
	root.child_entered_tree.connect(track)
	var frames: Array[int] = []
	var last := start
	var seen := false
	for i in 6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append(now - last)
		last = now
		if not seen and not refs.is_empty():
			var arc := refs[0].get_ref() as MeshInstance3D
			if arc != null and arc.is_visible_in_tree() and eye.is_position_in_frustum(arc.global_position):
				seen = float(arc.material_override.get("shader_parameter/age")) > 0.0
	# 沿用桌面两次播放间隔，弱引用只验证三道爪痕本身，不能把共用粒子池当作泄漏。
	await get_tree().create_timer(0.6).timeout
	var kit: GDScript
	if is_instance_valid(root):
		root.child_entered_tree.disconnect(track)
		kit = (root.get_meta("hfx_kits", {}) as Dictionary).get(103) as GDScript
	var cleared := true
	for ref: WeakRef in refs:
		if ref.get_ref() != null:
			cleared = false
	var matched := kit != null and kit.resource_path == DRAGON_123
	return {"ok": matched and seen and refs.size() == 3 and cleared, "cached": cached, "matched": matched,
		"nodes": refs.size(), "in_frustum": seen, "cleared": cleared, "sync_us": sync_us,
		"frames_us": frames, "peak_us": frames.max()}


func _warm_123(target: String, files: Array) -> Dictionary:
	# 只复用原观察器的临时视口和回收，禁止触发其玩家轮询。独立相机不入树，仅为视口提供环境。
	var watch := WARM_123._UnlockWarm.new()
	watch.host = self
	add_child(watch)
	watch.set_process(false)
	var reference := Camera3D.new()
	# 与后续两次试放取同一环境，避免镜头覆盖关卡环境时预热出另一套程序。
	var current := get_viewport().get_camera_3d()
	reference.environment = current.environment if current != null and current.environment != null else get_viewport().find_world_3d().environment
	if reference.environment == null:
		reference.environment = Environment.new()
	var refs: Array[WeakRef] = [weakref(watch), weakref(reference)]
	var steps := []
	var groups := []
	var draws := []
	var loads := {}
	var cached := _cached_123(files)
	var horn_vertices := 0
	await get_tree().process_frame
	var begin := Time.get_ticks_usec()
	var plan := FX_123.unlock_plan(target)
	var plan_us := Time.get_ticks_usec() - begin
	await get_tree().process_frame
	var plan_frame_us := Time.get_ticks_usec() - begin
	var valid := not plan.is_empty()
	var peak := 0
	var sum_us := 0
	var draw_peak := 0
	# 一帧只做一件，和正式流程一样先画完当前组再继续。逐步记录同步耗时及到下一帧的间隔。
	while valid and not FX_123.warm_done(plan) and steps.size() < 128:
		var job: Dictionary = plan["queue"][0]
		var action := str(job["k"])
		var path := str(job.get("path", ""))
		var src := path.get_file()
		# 整段化龙会碰主角和镜头，计划若误排该步必须在执行前失败。
		if action == "warm":
			valid = false
			break
		var is_load: bool = action == "res" and files.has(src)
		var was_cached := is_load and ResourceLoader.has_cached(path)
		var start := Time.get_ticks_usec()
		if action in ["nodes", "part"] and watch.pending == null:
			watch.pending = Node3D.new()
			watch.pending.process_mode = Node.PROCESS_MODE_DISABLED
			refs.append(weakref(watch.pending))
		FX_123.warm_next(plan, watch.pending, Vector3.ZERO, Vector3.RIGHT)
		var sync_us := Time.get_ticks_usec() - start
		await get_tree().process_frame
		var interval := Time.get_ticks_usec() - start
		var row := {"k": action, "src": src, "us": sync_us, "frame_us": interval}
		steps.append(row)
		if is_load:
			row["cached"] = was_cached
			row["loaded"] = ResourceLoader.has_cached(path)
			if not was_cached and row["loaded"]:
				loads[src] = sync_us
			if not row["loaded"]:
				valid = false
		if action != "nodes" and action != "part":
			continue
		row["group"] = job.get("group", -1)
		row["count"] = watch.pending.get_child_count()
		groups.append(row["count"])
		peak = maxi(peak, sync_us)
		sum_us += sync_us
		while watch.pending.get_child_count() > 0:
			var sample := watch.pending.get_child(0) as Node3D
			var tag := _draw_id_123(sample)
			# 仅读已生成的表面长度，不额外构建完整挂件或回读全部顶点。
			if target == DRAGON_123 and sample.name == &"DragonHalfWarm" and sample.get_child_count() == 1:
				var horn := sample.get_child(0) as MeshInstance3D
				var horn_mesh := horn.mesh as ArrayMesh if horn != null else null
				if horn_mesh != null and horn_mesh.get_surface_count() == 1:
					horn_vertices = horn_mesh.surface_get_array_len(0)
					tag = "draw/DragonHalfWarm"
			refs.append(weakref(sample))
			var stamp := Time.get_ticks_usec()
			watch.pending.remove_child(sample)
			watch._stage(reference)
			watch.holder.add_child(sample)
			sample.position = Vector3.UP * 1.2
			var draw_us := Time.get_ticks_usec() - stamp
			if draws.is_empty():
				refs.append(weakref(watch.vp))
			await get_tree().process_frame
			var draw_frame_us := Time.get_ticks_usec() - stamp
			draw_peak = maxi(draw_peak, draw_frame_us)
			var draw := {"id": tag, "us": draw_us, "frame_us": draw_frame_us}
			if Vfx.lights:
				stamp = Time.get_ticks_usec()
				watch.light.visible = true
				watch.vp.render_target_update_mode = SubViewport.UPDATE_ONCE
				await get_tree().process_frame
				draw["light_frame_us"] = Time.get_ticks_usec() - stamp
			draws.append(draw)
			watch.holder.queue_free()
			watch.holder = null
	var elapsed := Time.get_ticks_usec() - begin
	var complete := valid and FX_123.warm_done(plan)
	var after := _cached_123(files)
	var skipped: Array = plan.get("skipped", [])
	# 脚本可由大厅共享，不要求清缓存。监测的是本次独立视口、观察器、树外容器和每个样本。
	watch._cancel()
	watch.queue_free()
	reference.free()
	plan.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	var remaining := 0
	for item: WeakRef in refs:
		if item.get_ref() != null:
			remaining += 1
	# 化龙只提交两条龙、龙角和四个特效样本，原剑的 29 项提交顺序与输出不变。
	var ok := complete and remaining == 0 and not after.values().has(false)
	var result := {"ok": ok and draws.size() == 29, "complete": complete, "cached": cached, "loaded": after, "loads_us": loads,
		"plan_us": plan_us, "plan_frame_us": plan_frame_us, "elapsed_us": elapsed, "steps": steps,
		"groups": groups, "nodes_peak_us": peak, "nodes_sum_us": sum_us, "draws": draws,
		"draw_peak_frame_us": draw_peak, "released": remaining == 0, "remaining": remaining}
	if target == DRAGON_123:
		result["skipped"] = skipped
		result["horn_vertices"] = horn_vertices
		result["ok"] = ok and skipped == ["化龙"] and draws.size() == 7 and horn_vertices == 576
	return result
