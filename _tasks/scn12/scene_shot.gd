extends SceneTree
## SCN-12 fixed cameras in ANY playable scene, through the game's own player camera.
## NOT RUN YET (written by the harness audit). Copy to <project copy>/_tasks/scn12/scene_shot.gd, never into the live tree.
##   -s res://_tasks/scn12/scene_shot.gd -- --max-lv --profile-tag=scn12 --map=<hub|city|nyc|sfgate|tokyo_tower|brawl|test|puppet_god>
##      --tag=X --take=name,x,y,z,tx,ty,tz,fov,hour [--take=...]
## y / ty: a plain number is absolute, "g1.7" = metres above the highest floor at that x,z, "s1.7" = snapped to the nearest open street, eye 1.7 m.
## hour: hub and city only (city: negative = rain). The other maps have one fixed light.
## Timing instead of pictures (visible window via run_quiet.py + --disable-vsync, never run_hidden.py): --secs=3 measures every --take,
##   --fly=120:x,y,z;x,y,z;... flies the camera and the player along the line at that many m/s. Lines: SCN12PERF <name> {json}
## Why the player camera: cel_mode.gd parents the outline quad (CelInk) to it. A free Camera3D draws no outlines, so it is not what players see.

const OUT := "res://_shots/preview/"
const EXIT_SAFE := 190.0      # the levels stream around the player and send him home above EXIT_Y (city 560, sfgate 420, tokyo 560, nyc 600)

var m: Node


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d


func _initialize() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var e := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame


func _until(ok: Callable, limit: float) -> bool:
	var e := Time.get_ticks_msec() + int(limit * 1000.0)
	var good := 0
	while Time.get_ticks_msec() < e:
		await process_frame
		good = good + 1 if ok.call() else 0
		if good > 30:
			return true
	return false


func _faded_in() -> bool:
	var ui: Variant = m.get("level_ui")
	var fade: ColorRect = (ui as Node).get("_fade") if ui != null else null
	return fade != null and fade.color.a < 0.02


func _hub_ok() -> bool:
	return m.get("player") != null and m.get("hub") != null and not bool(m.get("_switching")) and m.get("level") == null and _faded_in()


func _in_ok() -> bool:
	return not bool(m.get("_switching")) and m.get("level") != null and _faded_in()


func _run() -> void:
	var id := _arg("map", "hub")
	var tag := _arg("tag", "a")
	var scene := "res://scripts/puppet_god/puppet_god_test.tscn" if id == "puppet_god" else str(ProjectSettings.get_setting("application/run/main_scene"))
	m = (load(scene) as PackedScene).instantiate()
	root.add_child(m)
	if id != "puppet_god" and not await _until(_hub_ok, 300.0):
		_fail("hub not ready")
		return
	if id == "puppet_god":      # pg_boot.gd enters by itself
		if not await _until(_in_ok, 300.0):
			_fail("stage not ready")
			return
	elif id == "test":
		m.call("_goto_test_hall")
		await _secs(1.0)
		if not await _until(func() -> bool: return not bool(m.get("_switching")) and _faded_in(), 120.0):
			_fail("test hall not ready")
			return
	elif id != "hub":
		if not bool(m.call("enter_from_gate", id)):
			_fail("map refused (level lock? pass --max-lv)")
			return
		if not await _until(_in_ok, 300.0):
			_fail("map not ready")
			return
	print("[scn12] in ", id)
	await _secs(2.5)
	var lv: Node = m.get("level")
	var player: Node3D = m.get("player")
	var rig: Node = m.get("cam")
	var cam: Camera3D = rig.get("cam")
	for n: Node in [player, rig]:
		n.set_process(false)
		n.set_physics_process(false)
	rig.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.visible = false
	cam.top_level = true
	var secs := float(_arg("secs", "0"))
	var line := _arg("fly", "")
	if line != "":
		_hour(lv, float(_arg("hour", "12")))
		await _fly(lv, player, cam, line, id)
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--take="):
			continue
		var f := a.trim_prefix("--take=").split(",")
		if f.size() != 9:
			push_error("[scn12] bad take " + a)
			continue
		var eye := _point(lv, f[1], f[2], f[3], Vector2(float(f[4]) - float(f[1]), float(f[6]) - float(f[3])))
		var at := _point(lv, f[4], f[5], f[6], Vector2.ZERO)
		_hour(lv, float(f[8]))
		player.set("velocity", Vector3.ZERO)
		player.global_position = Vector3(eye.x, minf(eye.y - 1.6, EXIT_SAFE), eye.z)
		if id == "city":      # restart the streaming cursors, same as city_boot.gd _place
			lv.set("_last", Vector3(INF, 0, 0))
			lv.set("_last_phys", Vector2(INF, 0))
		cam.global_position = eye
		cam.look_at(at)
		cam.fov = float(f[7])
		await _secs(1.2)
		for i in 16:
			await process_frame
		for c: Node in root.find_children("*", "CanvasLayer", true, false):      # late HUD layers too
			(c as CanvasLayer).visible = false
		await process_frame
		if secs > 0.0:
			var stop := Time.get_ticks_msec() + int(secs * 1000.0)
			await _measure("%s.%s" % [id, f[0]], func(_dt: float) -> bool: return Time.get_ticks_msec() < stop)
			continue
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_jpg(ProjectSettings.globalize_path(OUT + "%s_%s_%s.jpg" % [tag, id, f[0]]), 0.95)
		print("[scn12] %s eye %s at %s draws %d prim %d inside %s" % [f[0], eye.snappedf(0.1), at.snappedf(0.1),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), str(_buried(lv, eye))])
	print("[scn12] done")
	await create_timer(0.4).timeout
	OS.kill(OS.get_process_id())        # 东京塔正常退出会卡住（后台载入线程没收尾），图已经存好，直接结束


func _fly(lv: Node, player: Node3D, cam: Camera3D, line: String, id: String) -> void:
	var speed := float(line.get_slice(":", 0))
	var pts := PackedVector3Array()
	for w: String in line.get_slice(":", 1).split(";"):
		var c := w.split_floats(",")
		pts.append(Vector3(c[0], c[1], c[2]))
	cam.fov = 70.0
	for lap in 2:      # lap 0 streams and compiles, lap 1 is the number to compare; both are printed
		var at := [0, 0.0]
		await _measure("%s.fly%d.lap%d" % [id, int(speed), lap], func(dt: float) -> bool:
			at[1] = float(at[1]) + dt * speed
			while int(at[0]) < pts.size() - 1 and float(at[1]) > pts[at[0]].distance_to(pts[int(at[0]) + 1]):
				at[1] = float(at[1]) - pts[at[0]].distance_to(pts[int(at[0]) + 1])
				at[0] = int(at[0]) + 1
			if int(at[0]) >= pts.size() - 1:
				return false
			var a: Vector3 = pts[at[0]]
			var b: Vector3 = pts[int(at[0]) + 1]
			var p := a.move_toward(b, float(at[1]))
			player.global_position = Vector3(p.x, minf(p.y - 1.6, EXIT_SAFE), p.z)
			cam.global_position = p
			var aim := Basis.looking_at((b - a).normalized() * 60.0 + Vector3.DOWN * 9.0)
			cam.global_basis = cam.global_basis.orthonormalized().slerp(aim, minf(dt * 4.0, 1.0))
			return true)


func _measure(name: String, step: Callable) -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var ms := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var draws := 0.0
	var prims := 0.0
	var last := Time.get_ticks_usec()
	while true:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		if not step.call(minf(dt, 0.1)):
			break
		ms.append(dt * 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var n := ms.size()
	if n < 10:
		push_error("[scn12] too few frames " + name)
		return
	ms.sort()
	gpu.sort()
	print("SCN12PERF ", name, " ", JSON.stringify({"n": n, "p50": snappedf(ms[n / 2], 0.01), "p95": snappedf(ms[int(n * 0.95)], 0.01), "p99": snappedf(ms[int(n * 0.99)], 0.01), "max": snappedf(ms[n - 1], 0.1),
			"gpu50": snappedf(gpu[n / 2], 0.01), "gpu95": snappedf(gpu[int(n * 0.95)], 0.01), "draws": int(draws / n), "prims": int(prims / n),
			"video_mb": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0), "tex_mb": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0)}))


func _fail(why: String) -> void:
	push_error("[scn12] " + why)
	quit(1)


func _hour(lv: Node, h: float) -> void:
	if lv == null:
		var dn: Variant = (m.get("hub") as Node).get("daynight") if m.get("hub") != null else null
		if dn != null:
			(dn as Node).set("fixed_hour", absf(h))
			(dn as Node).call("apply_now")
	elif lv.get("_mood") != null:
		(lv.get("_mood") as Node).call("gm_hour", absf(h))
		if h < 0.0:
			(lv.get("_mood") as Node).call("apply", "rain")


func _floor(lv: Node, x: float, z: float) -> float:
	var who: Node = lv if lv != null else m.get("hub")
	return float(who.call("floor_at", x, z)) if who != null and who.has_method("floor_at") else 0.0


func _ground(lv: Node, x: float, z: float) -> float:
	var d: Variant = lv.get("data") if lv != null else null
	return float((d as Object).call("terrain", x, z)) if d is Object and (d as Object).has_method("terrain") else _floor(lv, x, z)


func _point(lv: Node, xs: String, ys: String, zs: String, dir: Vector2) -> Vector3:
	var p := Vector3(float(xs), 0.0, float(zs))
	if ys.begins_with("g"):
		p.y = _floor(lv, p.x, p.z) + float(ys.substr(1))
	elif ys.begins_with("s"):
		p = _street(lv, p, dir)
		p.y = _ground(lv, p.x, p.z) + float(ys.substr(1))
	else:
		p.y = float(ys)
	return p


## Nearest spot with nothing on it (4 m cross) and 50 m of open view, same idea as ny_boot.gd _street
func _street(lv: Node, p: Vector3, dir: Vector2) -> Vector3:
	var u := dir.normalized()
	for ring in 54:
		for k in (24 if ring > 0 else 1):
			var q := p + Vector3(cos(TAU * k / 24.0), 0.0, sin(TAU * k / 24.0)) * ring * 3.0
			var free := true
			for o: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
				free = free and _floor(lv, q.x + o.x, q.z + o.y) < _ground(lv, q.x + o.x, q.z + o.y) + 0.3
			for step in range(4, 51, 4):
				free = free and _floor(lv, q.x + u.x * step, q.z + u.y * step) < _ground(lv, q.x + u.x * step, q.z + u.y * step) + 2.5
			if free:
				return q
	push_warning("[scn12] no open street near %s" % p)
	return p


func _buried(lv: Node, eye: Vector3) -> bool:
	return lv != null and lv.has_method("solid_at") and bool(lv.call("solid_at", eye))
