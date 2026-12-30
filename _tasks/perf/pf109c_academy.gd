extends SceneTree
## 在学院揭幕后按同一组真实门位和机位核对两档，旧版运行加 --pf109c-before，只读取旧接口。
## godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf109c_academy.gd -- --web-tier --max-lv --low-mem --pf109c-trip
## 普通档用 --no-low-mem，--pf109c-out=绝对目录 指定截图目录，--pf109c-trip 额外进出本地斗法场。

const Tier := preload("res://scripts/mem_tier.gd")
const Warm := preload("res://scripts/warmup.gd")
var args := OS.get_cmdline_user_args()
var before := args.has("--pf109c-before")
var out := "user://pf109c"
var prefix := ""
var main: Node
var hub: Node
var board: Node
var rig: CameraRig
var player: Player
var failed: Array[String] = []
var max_vps := 0
# --pf109c-repeat 在同一进程走两次门。跨轮只存弱引用和计数，避免探针替场景续命。
# 子树归因单独开三轮，才能看清首轮遗留对象复入后是被替换、退树还是持续留存。
var branches := args.has("--pf109c-branches")
var repeat_trip := branches or args.has("--pf109c-repeat")
var _prev_return: Dictionary[int, String] = {}
var _first_return: Dictionary[int, String] = {}
var _refs := {}
var _returns := 0
var _initial_refs := 0
# 只留编号，确保复入时检查的正是上次返厅停下的实例。
var _resume_clash_id := 0


# 只替换预建回调，不挂进场景树。走原有距离、停留计时和门位判定，不发请求也不加载关卡。
class BuildCounter extends Node:
	var level: Node
	var brawl_cache: Node
	var _switching := false
	var starts := 0
	var requests := 0

	func brawl_prebuild_ok() -> bool:
		requests += 1
		return true

	func brawl_prebuild() -> void:
		starts += 1


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, key: String) -> void:
	if not ok:
		failed.append(key)
		print("PF109C FAIL ", key)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(key: String) -> void:
	await _frames(5)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out.path_join(prefix + key + ".png")
	_check(img != null and not img.is_empty() and img.save_png(path) == OK, key)
	print("PF109C SHOT ", ProjectSettings.globalize_path(path))


func _view(eye: Vector3, target: Vector3) -> void:
	rig.cine_xf = Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)
	rig.cine_k = 1.0
	rig.cine_fov = 55.0


func _count_vps() -> int:
	return board.find_children("*", "SubViewport", true, false).size()


func _track(n: Node) -> void:
	if n is SubViewport and n.get_parent() != null and n.get_parent().name == &"Boards":
		max_vps = maxi(max_vps, n.get_parent().find_children("*", "SubViewport", true, false).size())


func _sample(tag: String) -> void:
	print("PF109C READ %s board_vps=%d max_board_vps=%d draws=%d static_mb=%.2f peak_mb=%.2f tex_mb=%.2f video_mb=%.2f" % [
		tag, _count_vps(), max_vps, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		OS.get_static_memory_usage() / 1048576.0, OS.get_static_memory_peak_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])


func _check_gate(portal: Node, key: String, snapshot: bool) -> void:
	_check(portal != null, key + "_exists")
	if portal == null:
		return
	var mat: ShaderMaterial = portal.get("_mat")
	var live := portal.get_node_or_null("PortalView") != null
	var copies := int(portal.call("copies"))
	var frame: Transform3D = portal.get("frame")
	var p := Vector3(0.0, float(portal.get("height")) * 0.5, 0.0)
	_check(bool(portal.call("crossed", frame * (p + Vector3.BACK), frame * (p + Vector3.FORWARD))), key + "_cross")
	_check(live != snapshot and (copies == 0) == snapshot, key + "_vp")
	_check(mat != null and is_equal_approx(float(mat.get_shader_parameter("live")), 0.0 if snapshot else 1.0), key + "_live")
	print("PF109C PORTAL %s live=%s copies=%d center=%s" % [key, live, copies, frame * p])


func _check_triggers(spawn: Vector3) -> void:
	var g: Node3D = hub.get("brawl_gate")
	var xf: Array = hub.get("_gate_xf")
	var index := int(hub.call("gate_index", "brawl"))
	var gate: Transform3D = xf[index]
	var cases := {"spawn": spawn, "plaza": Vector3.ZERO, "outside": gate.origin + Vector3.LEFT * 60.1,
		"inside": gate.origin + Vector3.LEFT * 59.9, "approach": gate * Vector3(0.0, 0.0, 13.0)}
	for id: String in ["city", "nyc"]:
		var other: Transform3D = xf[int(hub.call("gate_index", id))]
		cases[id] = other * Vector3(0.0, 0.0, 4.0)
	var counter := BuildCounter.new()
	var saved := player.global_position
	g.set("main", counter)
	for key: String in cases:
		counter.starts = 0
		counter.requests = 0
		g.set("_idle", 0.0)
		player.global_position = cases[key]
		g.call("_tick_prebuild", 0.7)
		_check(counter.starts == 0, key + "_short")
		g.call("_tick_prebuild", 0.4)
		var wanted := key in ["inside", "approach"]
		if not before:
			_check(counter.starts == int(wanted) and (counter.requests > 0) == wanted, key + "_trigger")
		print("PF109C GATE %s requests=%d starts=%d" % [key, counter.requests, counter.starts])
	g.set("_idle", 0.0)
	g.set("main", main)
	player.global_position = saved
	counter.free()


func _check_warm() -> void:
	# 直接对照磁盘上的学院目录。只查清单、实际绑定的天空及环境键，驱动编译次数需另看图形日志。
	var script := load("res://scripts/warmup.gd") as GDScript
	var declared: Array = script.get_script_constant_map().get("ACADEMY_SHADERS", [])
	var missing: Array[String] = []
	for f in DirAccess.get_files_at("res://shaders/academy"):
		if f.ends_with(".gdshader") and not declared.has("res://shaders/academy/" + f):
			missing.append(f)
	var sun: DirectionalLight3D = hub.get("_sun")
	var we: WorldEnvironment = hub.get("_env")
	var sky := we.environment.sky.sky_material as ShaderMaterial
	var warmed := Warm._envs.has("academy")
	print("PF109C WARM env=%s listed=%d missing=%s mode=%d distance=%.1f blur=%.2f" % [
		warmed, declared.size(), missing, sun.directional_shadow_mode, sun.directional_shadow_max_distance, sun.shadow_blur])
	_check(sky != null and sky.shader.resource_path.ends_with("/ac_sky.gdshader"), "sky")
	if not before:
		_check(warmed and missing.is_empty() and declared.size() >= 12, "warm_list")
		if bool(hub.get("mobile")) and not main.has_meta("debug_quality_shadow"):
			_check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_ORTHOGONAL and is_equal_approx(sun.directional_shadow_max_distance, 80.0), "mobile_shadow")


func _screens(snapshot: bool) -> void:
	var mats: Array = board.get("_mats")
	var initial := 0
	for i in 2:
		var id := "notice" if i == 0 else "rank"
		var q := board.get_node("Screen_" + id) as MeshInstance3D
		var tex := (mats[i] as ShaderMaterial).get_shader_parameter("pic") as Texture2D
		_check(q.visible and tex != null and (tex is ImageTexture) == snapshot, id + "_texture")
		if tex == null:
			continue
		var img := tex.get_image()
		_check(img != null and not img.is_empty(), id + "_read")
		if img != null and not img.is_empty():
			_check(img.get_pixel(8, 8) != img.get_pixel(8, img.get_height() - 10), id + "_pixels")
			if i == 0:
				initial = hash(img.get_data())
		_view(q.global_position + q.global_basis.z * (q.mesh as QuadMesh).size.x * 0.85, q.global_position)
		await _shot(id)
	# 强制到轮播边界并同时触发排行榜重画，捕捉同帧重复分配和读回后没有释放的问题。
	board.set("_t", 10.0)
	board.set("_rt", 0.0)
	board.set("_sig", "")
	await _frames(8)
	var updated := (mats[0] as ShaderMaterial).get_shader_parameter("pic") as Texture2D
	if (board.get("_notes") as Array).size() > 1:
		_check(updated != null and updated.get_image() != null and hash(updated.get_image().get_data()) != initial, "notice_refresh")
	_check(_count_vps() == (0 if snapshot else 2), "settled_vps")
	if snapshot:
		_check(max_vps == 1, "serial_views")
	_sample("after_refresh")


# 斗法场回厅按设计休眠，环境节点也会暂时离树。区分保留同一实例与反复新建，
# 不主动清理缓存或等待退出回收。战斗特效、临时界面可能波动，计数仅作观察。
func _retention(turn: int, entered: bool) -> void:
	var lv := main.get("brawl_cache") as Node3D
	_check(is_instance_valid(lv) and lv.get_parent() == main, "retained_scene_%d" % turn)
	if not is_instance_valid(lv):
		return
	var we := lv.get("_we") as WorldEnvironment
	var director := lv.get("director") as Node
	var fighters: Array = director.get("fighters")
	var fx := lv.get("_fx_root") as Node
	var tracked := {"scene": lv, "window": lv.get("exit_win"), "environment": we, "env_resource": we.environment,
		"director": director, "fighter": fighters.front() if not fighters.is_empty() else null, "fx": fx}
	var same := 0
	for key: String in tracked:
		var obj: Object = tracked[key]
		if is_instance_valid(obj):
			if turn == 1 and entered:
				_refs[key] = weakref(obj)
			if _refs.has(key) and (_refs[key] as WeakRef).get_ref() == obj:
				same += 1
				continue
		_check(false, "weak_%s_%d" % [key, turn])
	var pack_refs := int(root.get_node("Content").call("refcount", "level_brawl"))
	if entered:
		_check(main.get("level") == lv and not bool(lv.get("dormant")) and we.get_parent() == lv, "active_%d" % turn)
	else:
		_returns += 1
		_check(bool(lv.get("dormant")) and not lv.visible and lv.process_mode == Node.PROCESS_MODE_DISABLED
			and we.get_parent() == null and Vfx.root != fx, "hidden_%d" % turn)
		_check(pack_refs == _initial_refs, "pack_return_%d" % turn)
	var row := {"turn": turn, "phase": "inside" if entered else "return", "scene": lv.get_instance_id(),
		"same": same, "tracked": tracked.size(), "cache_roots": main.find_children("Brawl", "", false, false).size(),
		"fighters": fighters.size(), "kept": (lv.get("_keep") as Array).size(), "pack_refs": pack_refs,
		"exit_hooks": lv.tree_exited.get_connections().size(), "hide_hooks": lv.visibility_changed.get_connections().size(),
		"scene_nodes": 1 + lv.find_children("*", "", true, false).size(), "fx_nodes": 1 + fx.find_children("*", "", true, false).size(),
		"nodes": get_node_count(), "resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT))}
	row["clash"] = _clash_state(lv, fx, turn, entered)
	print("PF109C RETAIN ", JSON.stringify(row))
	if branches:
		_branches(lv, turn, entered, int(row["scene_nodes"]))


# can_process 只反映暂停与继承，不能证明节点订阅了帧回调。只读专用根，不能调用会创建节点的 inst。
func _clash_state(lv: Node, fx: Node, turn: int, entered: bool) -> Dictionary:
	var clash := fx.get_node_or_null(^"FjClash")
	if entered and _resume_clash_id != 0:
		_check(clash != null and clash.get_instance_id() == _resume_clash_id and clash.is_processing(), "clash_resume_%d" % turn)
		_resume_clash_id = 0
	if clash == null:
		return {"present": false}
	var shots := (clash.get("_list") as Array).size()
	var fields := (clash.get("_fields") as Array).size()
	var count := int(clash.get("_fx_n"))
	var stopped: bool = not before and lv.get("_idle_clash") == clash
	_check(clash.process_mode == Node.PROCESS_MODE_ALWAYS, "clash_mode_%d" % turn)
	if entered:
		_check(not stopped and clash.is_processing(), "clash_active_%d" % turn)
	elif not before:
		if stopped:
			_check(not clash.is_processing() and shots == 0 and fields == 0 and count == 0, "clash_idle_%d" % turn)
			_resume_clash_id = clash.get_instance_id()
		else:
			# 返厅采样在穿门后约 0.8 秒。交接时仍待清零的特效计数可能已恢复，不能据当前值倒推当时为空。
			_check(clash.is_processing(), "clash_pending_%d" % turn)
	return {"id": clash.get_instance_id(), "shots": shots, "fields": fields, "fx_n": count,
		"allowed": clash.can_process(), "processing": clash.is_processing(), "stopped": stopped}


# 不用自动编号的节点名分组，避免同一类战斗面片因重建而产生大量一次性分组。
func _kind(n: Node) -> String:
	var script := n.get_script() as Script
	if script != null and not script.resource_path.is_empty():
		return script.resource_path.get_file()
	if n is MeshInstance3D:
		var mat := (n as MeshInstance3D).material_override as ShaderMaterial
		if mat != null and mat.shader != null and not mat.shader.resource_path.is_empty():
			return mat.shader.resource_path.get_file()
	return n.get_class()


# 对齐原 scene_nodes 统计范围。跨帧只存实例编号和类别，避免引用延长战斗对象寿命。
# 每组依次为当前数、相对上次返厅新入、已离开、离开但实例仍有效、首返同实例、允许处理。
func _branches(lv: Node, turn: int, entered: bool, expected: int) -> void:
	var current: Dictionary[int, String] = {}
	var groups := {}
	var nodes := lv.find_children("*", "", true, false)
	nodes.append(lv)
	for n: Node in nodes:
		var branch := n
		while branch != lv and branch.get_parent() != lv:
			branch = branch.get_parent()
		var label := str(branch.name)
		if label.begins_with("@"):
			label = _kind(branch)
		var key := label + "/" + _kind(n)
		var id := n.get_instance_id()
		current[id] = key
		var counts: Array = groups.get_or_add(key, [0, 0, 0, 0, 0, 0])
		counts[0] += 1
		counts[1] += int(not _prev_return.has(id))
		counts[4] += int(_first_return.has(id))
		counts[5] += int(n.can_process())
	for id: int in _prev_return:
		if not current.has(id):
			var gone: Array = groups.get_or_add(_prev_return[id], [0, 0, 0, 0, 0, 0])
			gone[2] += 1
			gone[3] += int(is_instance_id_valid(id))
	_check(current.size() == expected, "subtree_count_%d" % turn)
	print("PF109C BRANCH ", JSON.stringify({"turn": turn, "phase": "inside" if entered else "return", "groups": groups}))
	if not entered:
		_prev_return = current
		if turn == 1:
			_first_return = current


func _trip(snapshot: bool, turn := 0) -> void:
	# 通过学院自己的入场及天窗回程流程取证，不走会被命令行白名单拦住的后台预建。
	rig.cine_k = 0.0
	var index := int(hub.call("gate_index", "brawl"))
	var gate: Transform3D = (hub.get("_gate_xf") as Array)[index]
	var at := gate * Vector3(0.0, 0.0, 4.0)
	at.y = float(hub.call("ground", at.x, at.z)) + 0.1
	player.global_position = at
	player.velocity = Vector3.ZERO
	await _frames(5)
	await hub.call("enter_gate", index)
	var lv: Node = main.get("level")
	_check(lv != null and lv.name == &"Brawl", "entered")
	if lv == null:
		return
	var exit_win: Node = lv.get("exit_win")
	_check_gate(exit_win, "exit", snapshot)
	if exit_win == null:
		return
	var center: Vector3 = exit_win.call("center")
	player.call("enter_air_combat")
	player.global_position = center + Vector3(0.0, -6.0, -40.0)
	player.velocity = Vector3.ZERO
	rig.snap(PI, 0.08, 10.0)
	await create_timer(1.25).timeout
	# 复入单独命名，保留第一轮原截图和原有稳定帧。
	# 三轮归因也保留各轮截图，不能让第三次覆盖首次样本。
	var suffix := str(turn) if turn > 1 else ""
	await _shot("exit" + suffix)
	_sample("brawl")
	if turn > 0:
		_retention(turn, true)
	for z: float in [-2.0, 1.0]:
		player.global_position = center + Vector3(0.0, 0.0, z)
		player.velocity = Vector3.ZERO
		await _frames(2)
	await create_timer(0.8).timeout
	_check(main.get("level") == null and bool(hub.get("active")), "returned")
	await _shot("returned" + suffix)
	_sample("return")
	if turn > 0:
		_retention(turn, false)


# 独立检查只需进场时读取玩家坐标，跳过整套角色、战斗组件和碰撞体的初始化。
class IdlePlayer extends Player:
	func _ready() -> void:
		pass


func _clash_edges() -> void:
	if before or is_instance_valid(Vfx.root):
		_check(false, "clash_requires_clean_process")
		return
	# 只让坐标参照入树。场景、旧特效根和对撞器始终在树外，非空标记不可能进入真实碰撞循环。
	var lv = (load("res://scripts/brawl/brawl_level.gd") as GDScript).new()
	var home := Node3D.new()
	var fx := Node3D.new()
	var avatar := IdlePlayer.new()
	avatar.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(avatar)
	lv.player = avatar
	lv.cam = CameraRig.new()
	lv.cam.add_child(lv.cam.cam)
	lv.director = (load("res://scripts/brawl/brawl_director.gd") as GDScript).new()
	lv._ui = CanvasLayer.new()
	lv._we = WorldEnvironment.new()
	lv._fx_root = fx
	lv.add_child(lv.cam)
	lv.add_child(lv.director)
	lv.add_child(lv._ui)
	lv.add_child(fx)
	Vfx.root = home
	lv.activate()
	var clash: Node = (load("res://scripts/fajue/fj_clash.gd") as GDScript).call("inst")
	var shots: Array = clash.get("_list")
	var fields: Array = clash.get("_fields")
	# 每轮只改变一项。先检查旧根上的状态，再激活同一实例，防止只测到了回厅时没有误停。
	for key: String in ["shots", "fields", "budget", "stopped", "empty"]:
		var enabled := key != "stopped"
		clash.set_process(enabled)
		if key == "shots":
			shots.append(null)
		if key == "fields":
			fields.append(null)
		clash.set("_fx_n", int(key == "budget"))
		lv.deactivate()
		var saved: bool = lv._idle_clash == clash
		_check(lv.dormant and Vfx.root == home and saved == (key == "empty"), key + "_sleep")
		_check(clash.is_processing() == (enabled and not saved), key + "_processing")
		lv.activate()
		_check(not lv.dormant and lv._idle_clash == null and Vfx.root == fx and fx.get_node_or_null(^"FjClash") == clash, key + "_identity")
		_check(not clash.is_inside_tree() and clash.process_mode == Node.PROCESS_MODE_ALWAYS and clash.is_processing() == enabled, key + "_resume")
		_check(shots.size() == int(key == "shots") and fields.size() == int(key == "fields") and clash.get("_fx_n") == int(key == "budget"), key + "_untouched")
		print("PF109C CLASH ", key, " saved=", saved, " resumed=", clash.is_processing())
		shots.clear()
		fields.clear()
	Vfx.root = null
	lv.free()
	home.free()
	avatar.free()


func _run() -> void:
	# 该入口不打开主场景或复用实战对象，允许无窗口快速验证。原截图和往返路线仍按原条件执行。
	if args.has("--pf109c-clash"):
		_clash_edges()
		print("PF109C RESULT clash pass=", failed.is_empty(), " failures=", failed)
		quit(0 if failed.is_empty() else 1)
		return
	if DisplayServer.get_name() == "headless" or change_scene_to_file("res://scenes/main.tscn") != OK:
		print("PF109C RESULT requires_window")
		quit(1)
		return
	for a: String in args:
		if a.begins_with("--pf109c-out="):
			out = a.trim_prefix("--pf109c-out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	node_added.connect(_track)
	create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		print("PF109C RESULT timeout")
		quit(1))
	while true:
		await process_frame
		main = current_scene
		if main == null or main.get("hub") == null or main.get("level_ui") == null:
			continue
		var fade := (main.get("level_ui") as Node).get("_fade") as ColorRect
		player = main.get("player")
		if fade != null and fade.color.a < 0.02 and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT and not bool(main.get("_switching")):
			break
	hub = main.get("hub")
	board = hub.get("board")
	rig = main.get("cam")
	rig.capture_mouse = false
	var snapshot := Tier.low_mem and not before
	prefix = ("before_" if before else "after_") + ("low_" if Tier.low_mem else "normal_")
	var campus: Node = hub.get("campus")
	var s: Array = (campus.get("data") as Dictionary)["spawn"]
	var spawn := Vector3(float(s[0]), float(s[1]) + 0.1, float(s[2]))
	player.global_position = spawn
	player.velocity = Vector3.ZERO
	player.face_now(0.0)
	rig.snap(0.0, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	await _frames(12)
	_sample("spawn")
	_check_warm()
	# 联机大厅无旧斗法场入口，不能在远端触发本地自检。
	if not hub.has_meta("server_room"):
		_check_triggers(spawn)
	var dn: Node = hub.get("daynight")
	for hour: float in [10.0, 22.0]:
		dn.set("fixed_hour", hour)
		dn.call("apply_now")
		rig.cine_k = 0.0
		await _shot("spawn_%d" % int(hour))
		_view(Vector3(0.0, 13.0, 32.0), Vector3(0.0, 1.0, -8.0))
		await _shot("square_%d" % int(hour))
	dn.set("fixed_hour", 10.0)
	dn.call("apply_now")
	board.set("_ni", 0)
	board.set("_t", 0.0)
	board.call("_redraw", 0)
	await _frames(5)
	await _screens(snapshot)
	var local := not hub.has_meta("server_room")
	if local:
		# 复用原穿门和天窗回程；若首轮未返回则不要继续移动仍在斗法场的角色。
		if repeat_trip:
			_initial_refs = int(root.get_node("Content").call("refcount", "level_brawl"))
			var rounds := 3 if branches else 2
			for turn in range(1, rounds + 1):
				await _trip(snapshot, turn)
				if main.get("level") != null or _returns != turn:
					break
			_check(_returns == rounds, "three_returns" if branches else "two_returns")
		elif args.has("--pf109c-trip"):
			await _trip(snapshot)
	else:
		_check(not repeat_trip, "repeat_requires_local")
	print("PF109C RESULT %s pass=%s failures=%s" % [prefix, failed.is_empty(), failed])
	quit(0 if failed.is_empty() else 1)
