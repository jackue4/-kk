extends "res://scripts/city/city_boot.gd"
## 只供独立模拟快照。沿用同一套房间门和 PFCITY 读数，防止误入旧单人大厅或把探针操作发给房间。

class Route extends "res://_tasks/sim_test/map_route.gd":
	var entry: Dictionary = {}

	func _ready() -> void:
		# 只借用 PF-107 的就绪等待和切图接口，不能并发跑另一条全图路线。
		_room = true
		_t0 = Time.get_ticks_usec()

	func _emit(seg: String, d: Dictionary) -> void:
		if seg == "city.enter1":
			entry = d


var _eye: Camera3D
var _issued := 0
var _views_ok := true


func _web_perf() -> void:
	var root := get_tree().root
	if root.has_meta("pf_city_web_perf"):
		return
	root.set_meta("pf_city_web_perf", true)
	_wp_t0_us = Time.get_ticks_usec()
	if not bool(m.get("_server_room")):
		_wp_finish(false, "专用测量需要真实房间")
		return
	var route := Route.new()
	route.m = m
	add_child(route)
	get_tree().process_frame.connect(_wp_tick)
	var boot_ready := await route._hub_ready(300.0)
	_wp_emit("boot", {"ok": boot_ready, "room": true, "web": OS.has_feature("web"), "mobile": bool(m.get("_mobile")),
			"wait_ms": _wp_r(float(Time.get_ticks_usec() - _wp_t0_us) / 1000.0), "args": Array(OS.get_cmdline_user_args()),
			"renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(),
			"viewport": get_viewport().get_visible_rect().size, "window": DisplayServer.window_get_size(), "mem": _wp_mem()})
	if not boot_ready:
		_wp_finish(false, "房间大厅未就绪")
		return
	_wp_phase = "entry"
	var start := Time.get_ticks_usec()
	var lv := await route._enter("city", 0)
	_wp_phase = ""
	var usable := is_instance_valid(lv) and lv.has_method("_room_prepare_dk") and str(m.get("_level_id")) == "city"
	_wp_emit("entry", {"ok": usable, "path": "room", "note": "场景门切图，黑场按 PF-107 遮罩口径",
			"black_ms": route.entry.get("black_ms"), "black_frames": _wp_fstats(route._black),
			"trigger_to_playable_ms": route.entry.get("total_ms"), "entry_frames": _wp_fstats(_wp_entry_ft), "mem": _wp_mem()})
	route.queue_free()
	if not usable:
		_wp_finish(false, "房间没有进入涩谷")
		return
	_wp_emit("ready", _wp_ready_seg(lv, start))
	await _wp_views(lv)
	if not is_instance_valid(lv) or lv != m.get("level") or str(m.get("_room_state")) != "ready":
		_wp_finish(false, "采样中房间已切换")
		return

	# 房间按需建 DK，不把初始化摊到普通机位，也不隐藏它的单次开销。
	var init := Time.get_ticks_usec()
	lv.call("_room_prepare_dk")
	var init_ms := _wp_r(float(Time.get_ticks_usec() - init) / 1000.0)
	var damage := await _wp_destruct(lv)
	damage["init_ms"] = init_ms
	damage["source"] = "local_visual_replay"
	damage["issued"] = _issued
	var delta: Dictionary = damage.get("dk_stats_delta", {})
	var ok := _issued >= WP_HITS.size() and int(delta.get("blasts", 0)) >= _issued \
			and int(delta.get("hit", 0)) > 0 and bool(damage.get("idle", false))
	damage["ok"] = ok
	_wp_emit("destruct", damage)
	# 房间只接受已确认结果，不能像桌面夹具那样启动本地导演或每帧修改角色状态。
	_wp_emit("boss", {"ok": false, "skipped": true, "reason": "联机视图没有本地 Boss 导演，桌面自检单列"})
	if is_instance_valid(_eye):
		_eye.queue_free()
		(m.get("cam").get("cam") as Camera3D).make_current()
	ok = ok and _views_ok and lv == m.get("level") and str(m.get("_room_state")) == "ready"
	_wp_finish(ok, "" if ok else "机位、房间状态或本机破坏回放校验失败")


func _place(lv: Node, p: Vector3, yaw: float, pitch: float, zoom: float, fly := false) -> void:
	# 房间会校正玩家坐标。单独挂相机，沿用桌面取景中心的高度和后退距离。
	if not is_instance_valid(_eye):
		var src: Camera3D = m.get("cam").get("cam")
		_eye = Camera3D.new()
		_eye.fov = src.fov
		_eye.near = src.near
		_eye.far = src.far
		_eye.environment = src.environment
		_eye.attributes = src.attributes
		_eye.cull_mask = src.cull_mask
		lv.add_child(_eye)
	if not fly:
		p.y = float(lv.call("floor_at", p.x, p.z)) + 0.05
	var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	_eye.global_transform = Transform3D(basis, p + Vector3.UP * (1.8 if fly else 1.45) + basis.z * zoom)
	_eye.make_current()


func _wp_blast(lv: Node, point: Vector3, radius: float, power: float, direction: Vector3) -> void:
	# 与本机 DK 压测共用固定种子。只回放显示，不发操作、不注入服务端坍塌或改权威开关。
	var dk: Node = lv.get("dk")
	dk.call("blast", point, radius, power, direction, false, 117000 + _issued)
	_issued += 1


func _wp_emit(seg: String, d: Dictionary) -> void:
	if seg.begins_with("view_"):
		var valid := is_instance_valid(_eye) and _eye.is_current() and int(d["frames"]["n"]) > 0
		_views_ok = _views_ok and valid
		d["ok"] = valid
		if valid:
			d["eye"] = _eye.global_position
	super._wp_emit(seg, d)
	# 复用统一路线的试玩服和回传通道。先保留原始 PFCITY，再交给同页采样脚本。
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){if(!window.__pfRoutePost)return;var s=window.__pfCity.segs,r=s[s.length-1];" +
				"if(window.__mem_snap)r.page=JSON.parse(window.__mem_snap());window.__pfRoutePost(r);})();", true)
