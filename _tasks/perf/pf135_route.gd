extends Node
## PF-135 只把此文件复制到临时工程的 _tasks/sim_test/map_route.gd。
## 复用 PF-107 的房间入口与报告协议，生产工程、真实账户和共享探针均不参与写入。

const ContentNode := preload("res://scripts/content/content.gd")
const MAPS := {
	"sfgate": ["map_sfgate", "res://scripts/sf_boss/se_eye.gd", "models/sf_boss/void_eye.glb"],
	"tokyo_tower": ["map_tokyo_tower", "res://scripts/tt_boss/tb_dragon.gd", "models/tt_boss/fire_dragon.glb"],
}
var m: Node
var arg := ""
var _t0 := 0
var _room := true
var _content: ContentNode
var _errors := PackedStringArray()

func _ready() -> void:
	if get_tree().root.has_meta("pf_map_route"):
		return
	get_tree().root.set_meta("pf_map_route", true)
	# 共享路线允许父节点挂载。启动记录用于区分脚本未装入和入房未完成，不能充当房间就绪。
	if m == null:
		m = get_parent()
	print("PF135CHECK mounted ", arg)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_errors.append(label)


func _run() -> void:
	_t0 = Time.get_ticks_usec()
	# 启动失败也必须回传，不能让外层页面心跳掩盖脚本已停。只允许本地模拟页运行。
	if not OS.has_feature("web") or not bool(JavaScriptBridge.eval(
			"location.hostname==='127.0.0.1' && location.pathname==='/route_probe.html' && typeof window.__pfRoutePost==='function'", true)):
		push_error("PF135 仅支持回环模拟页")
		return
	if not bool(JavaScriptBridge.eval("!!window.XiuxianTransport && /^r[0-9]+g[0-9]+$/.test(new URLSearchParams(location.search).get('seat'))", true)) \
			or not is_instance_valid(m) or not bool(m.get("_server_room")) or not MAPS.has(arg):
		_emit("done", {"ok": false, "reason": "缺少本机试玩席位、房间或指定分段", "target": arg})
		return
	_content = get_tree().root.get_node_or_null("Content") as ContentNode
	if _content == null:
		_emit("done", {"ok": false, "reason": "未挂载 Content", "target": arg})
		return
	if not await _hub_ready(300.0):
		_emit("done", {"ok": false, "reason": "本机房间大厅未就绪"})
		return
	_emit("boot", {"room": true, "target": arg, "web": true})
	await _enter_boss()
	_emit("done", {"ok": _errors.is_empty(), "target": arg, "errors": Array(_errors)})


func _enter_boss() -> void:
	# 正常走已鉴权的本地房间切图。两张图都在本页结束，绝不发撤离、击败或结算请求。
	var info: Array = MAPS[arg]
	var pack := str(info[0])
	var deadline := Time.get_ticks_msec() + 30000
	var sent := false
	while not sent and Time.get_ticks_msec() < deadline:
		sent = bool(m.call("_request_room_scene", arg))
		await get_tree().process_frame
	deadline = Time.get_ticks_msec() + 240000
	while sent and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if m.get("level") == null or bool(m.get("_switching")) or str(m.get("_level_id")) != arg:
			continue
		var refs := _content.refcount(pack)
		_emit(arg + ".enter1", {"pack": pack, "refs": refs, "room": str(m.get("_room_state"))})
		if refs < 1 or not _content.is_ready(pack):
			_errors.append("当前房间没有持有 " + pack)
			return
		await _render_boss(pack, str(info[1]), str(info[2]))
		_check(_content.refcount(pack) == refs, "模型展示泄漏内容包引用")
		return
	_errors.append(arg + " 房间切图超时或未接受")


func _render_boss(pack: String, script_path: String, model: String) -> void:
	# 本地房间不启动单机导演。只让正式角色的 _ready 执行取包、构模、骨架和材质初始化，
	# 用独立世界显示待机姿势，禁用战斗帧回调，不注入玩家、关卡或同步入口。
	var stage := SubViewport.new()
	stage.size = Vector2i(384, 288)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	var actor := (load(script_path) as GDScript).new() as Node3D
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	actor.set("mobile", true)
	stage.add_child(actor)
	var root := actor.get_node_or_null("Model") as Node3D
	if root == null or root.get_child_count() == 0:
		_errors.append("正式角色没有模型 " + model)
		stage.queue_free()
		return
	var scene := root.get_child(0) as Node3D
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	var rig := actor.get("_sk") as Skeleton3D
	var anim := actor.get("_anim") as AnimationPlayer
	var box := AABB()
	var textures := 0
	for node: Node in meshes:
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var bounds: AABB = part.global_transform * part.get_aabb()
		box = box.merge(bounds) if box.has_volume() else bounds
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as ShaderMaterial
			if mat == null:
				continue
			var texture := mat.get_shader_parameter("tex") as Texture2D
			if texture != null and texture.get_width() > 0 and texture.get_height() > 0:
				textures += 1
	var cam := Camera3D.new()
	stage.add_child(cam)
	var center := box.get_center()
	var distance := maxf(3.0, box.size.length() * 1.05)
	cam.fov = 55.0
	cam.far = distance * 5.0
	cam.position = center + Vector3(0.35, 0.15, 1.0).normalized() * distance
	cam.look_at(center)
	cam.current = true
	actor.show()
	var bones := rig.get_bone_count() if rig != null else 0
	# 4.7.2 的动画名是 StringName。统一分支类型，避免空值分支改变后续验收表达式的推断。
	var pose: String = str(anim.current_animation) if anim != null else ""
	var cover := 0
	var picture: Image
	# 网页着色器后台编译有延迟，等待透明背景上真正出现非透明像素。
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until and cover < 120:
		if anim != null:
			anim.advance(0.04)
		await _wait(0.35)
		await RenderingServer.frame_post_draw
		picture = stage.get_texture().get_image()
		if picture == null or picture.is_empty() or picture.detect_alpha() == Image.ALPHA_NONE:
			break
		cover = 0
		for y in range(0, picture.get_height(), 3):
			for x in range(0, picture.get_width(), 3):
				if picture.get_pixel(x, y).a > 0.5:
					cover += 1
	var same_asset: bool = scene.scene_file_path == _content.path(pack, model)
	var ok: bool = same_asset and bones > 0 and not pose.is_empty() and textures > 0 and cover >= 120 and cover < 12288
	_check(ok, arg + " 模型资源、动画、材质或现身读回")
	var result := {"ok": ok, "pack": pack, "model": scene.scene_file_path, "expected": _content.path(pack, model),
		"meshes": meshes.size(), "textured_surfaces": textures, "bones": bones, "pose": pose, "opaque_samples": cover}
	if picture != null and not picture.is_empty():
		var jpg := picture.save_jpg_to_buffer(0.74)
		if jpg.size() < 40000:
			result["jpg"] = Marshalls.raw_to_base64(jpg)
	_emit(arg + ".model", result)
	actor.hide()
	stage.queue_free()
	await _wait(0.35)


func _round(v: float) -> float:
	return snappedf(v, 0.1)


func _hub_ready(limit_s: float) -> bool:
	var limit := Time.get_ticks_msec() + int(limit_s * 1000.0)
	var good := 0
	var next_log := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < limit:
		await get_tree().process_frame
		# 只打印等待原因，保留 PF-107 对授权、淡出及连续就绪帧数的原判据。
		if Time.get_ticks_msec() >= next_log:
			print("PF135CHECK hall map=", arg, " room=", m.get("_room_state"), " navigation=", m.get("_room_navigation"),
					" switching=", m.get("_switching"), " stable=", good)
			next_log += 15000
		var ui: Variant = m.get("level_ui")
		var p: Variant = m.get("player")
		if ui == null or p == null or m.get("hub") == null or bool(m.get("_switching")) or m.get("level") != null \
				or (_room and (str(m.get("_room_state")) != "ready" or not bool(m.get("_room_navigation")))):
			good = 0
			continue
		var fade := (ui as Node).get("_fade") as ColorRect
		if fade != null and fade.color.a < 0.02 and (p as Node).process_mode == Node.PROCESS_MODE_INHERIT:
			good += 1
			if good > 30:
				return true
		else:
			good = 0
	return false


func _wait(sec: float) -> void:
	var end := Time.get_ticks_usec() + int(sec * 1000000.0)
	while Time.get_ticks_usec() < end:
		await get_tree().process_frame


func _emit(seg: String, d: Dictionary) -> void:
	d["seg"] = seg
	d["t_ms"] = _round(float(Time.get_ticks_usec() - _t0) / 1000.0)
	var js := JSON.stringify(d, "", false)
	print("PFROUTE %s" % seg)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){var r=" + js + ";r.page_ms=Math.round(performance.now());if(window.__mem_snap){try{r.page=JSON.parse(window.__mem_snap());}catch(e){}}" +
			"var P=window.__pfRoute=window.__pfRoute||{segs:[],done:false};P.segs.push(r);if(r.seg==='done')P.done=true;" +
			"if(window.__pfRoutePost)window.__pfRoutePost(r);})();", true)
