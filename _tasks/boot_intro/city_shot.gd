extends SceneTree
## 开机循环段的底图：把涩谷载进来一次就挂着，照命令文件反复换机位、换钟点拍，不用每次重载。
##   python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 2560x1440 -s res://_tasks/boot_intro/city_shot.gd -- --max-lv --city-no-raid --cel=3 --city-hour=19 --shot-dir=<目录>
## 命令写进 <目录>/cmd.json：{"id": 3, "shots": [{"name", "eye": [x,y,z], "look": [x,y,z], "fov", "hour", "wait", "scale", "sub": [中心x, 中心y, 大小], "depth": 0/1}]}
##   sub = 只拍画面里的一块（0..1 坐标，机位不动，正好能拼回去）；depth = 另存一张远近图。拍完写 <目录>/done.json；{"run": "res://….gd"} 现场跑一段脚本；{"quit": 1} 退出。
var dir := ""
var m: Node
var lv: Node3D
var cam: Camera3D
var far_quad: MeshInstance3D


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shot-dir="):
			dir = a.get_slice("=", 1)
	_run.call_deferred()


func _secs(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func _run() -> void:
	change_scene_to_file("res://scripts/city/city_test.tscn")
	await scene_changed
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 500000:
		await process_frame
		m = root.find_child("Main", true, false)
		if m == null:
			m = current_scene
		if m.get("level") != null and not bool(m.get("_switching")) and bool((m.get("level_ui") as Object).call("is_clear")):
			break
	lv = m.get("level")
	await _secs(4.0)
	(m.get("cam") as Node).set("capture_mouse", false)
	for ch in root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	var src := m.get_viewport().get_camera_3d()
	cam = Camera3D.new()
	m.add_child(cam)
	cam.far = src.far
	cam.near = src.near
	cam.environment = src.environment
	cam.attributes = src.attributes
	cam.cull_mask = src.cull_mask
	cam.current = true
	var pl: Node3D = m.get("player")
	pl.visible = false
	pl.process_mode = Node.PROCESS_MODE_DISABLED
	print("[shot] ready ", (Time.get_ticks_msec() - t0) / 1000)
	_note({"id": 0, "ready": 1})
	var last := 0
	var idle := Time.get_ticks_msec()
	while Time.get_ticks_msec() - idle < 1500000:
		await _secs(0.3)
		var c: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/cmd.json")) if FileAccess.file_exists(dir + "/cmd.json") else null
		if not c is Dictionary or int((c as Dictionary).get("id", 0)) == last:
			continue
		last = int(c["id"])
		idle = Time.get_ticks_msec()
		if c.has("quit"):
			break
		if c.has("run"):      # 现场跑一段脚本：static func run(tool)，改完不用重载城市
			var g: GDScript = ResourceLoader.load(str(c["run"]), "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
			if g != null and g.can_instantiate():
				await g.call("run", self)
			_note({"id": last})
			continue
		for s: Dictionary in c["shots"]:
			await _shoot(s)
		_note({"id": last})
		idle = Time.get_ticks_msec()
	quit()


func _note(d: Dictionary) -> void:
	var f := FileAccess.open(dir + "/done.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(d))


func _shoot(s: Dictionary) -> void:
	var eye := Vector3(s["eye"][0], s["eye"][1], s["eye"][2])
	var look := Vector3(s["look"][0], s["look"][1], s["look"][2])
	# 世界停住（车、行人、红绿灯不动），白天和夜里两张才叠得上；时辰单独手动推
	paused = bool(s.get("still", 0))
	var mood: Node = lv.get("_mood")
	if s.has("hour") and absf(float(mood.get("hour")) - float(s["hour"])) > 0.01:
		mood.call("gm_hour", float(s["hour"]))
		for i in 40:
			await process_frame
			if paused:
				mood.call("_process", 0.1)
	var pl: Node3D = m.get("player")
	pl.global_position = Vector3(lerpf(eye.x, look.x, 0.35), eye.y, lerpf(eye.z, look.z, 0.35))
	cam.global_position = eye
	cam.look_at(look)
	var fov := float(s.get("fov", 50))
	cam.fov = fov
	root.scaling_3d_scale = float(s.get("scale", 1.0))
	if s.has("sub"):      # 同一机位只放大一块：视锥平移，不转镜头，像素对得上
		var c: Array = s["sub"]
		var half := cam.near * tan(deg_to_rad(fov) * 0.5)
		var asp := float(root.size.x) / float(root.size.y)
		var k := float(c[2])
		cam.set_frustum(2.0 * half * k, Vector2((float(c[0]) - 0.5) * 2.0 * half * asp, (0.5 - float(c[1])) * 2.0 * half), cam.near, cam.far)
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
	else:
		cam.set_perspective(fov, cam.near, cam.far)
	cam.current = true
	var fog := depth_quad()
	fog.visible = false
	await _secs(float(s.get("wait", 1.5)))
	cam.global_position = eye
	cam.look_at(look)
	cam.current = true
	for ch in root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(dir + "/" + str(s["name"]) + ".png")
	if int(s.get("thumb", 1)) == 1:
		var th := img.duplicate() as Image
		th.resize(960, 960 * th.get_height() / th.get_width(), Image.INTERPOLATE_LANCZOS)
		th.save_jpg(dir + "/" + str(s["name"]) + ".jpg", 0.9)
	if int(s.get("depth", 0)) == 1:
		fog.visible = true
		fog.reparent(cam, false)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir + "/" + str(s["name"]) + "_depth.png")
		fog.visible = false
	print("[shot] ", s["name"], " hour ", mood.get("hour"), " ", img.get_size())


## 盖满屏的一片，把远近画成灰度：近 = 白，远 = 黑（按 1/距离）
func depth_quad() -> MeshInstance3D:
	if far_quad == null:
		far_quad = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.0, 2.0)
		q.flip_faces = true
		far_quad.mesh = q
		var sh := Shader.new()
		sh.code = "shader_type spatial;render_mode unshaded,depth_test_disabled,fog_disabled;uniform sampler2D d:hint_depth_texture;void vertex(){POSITION=vec4(VERTEX.xy,1.0,1.0);}void fragment(){float z=texture(d,SCREEN_UV).x;vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,z,1.0);float m=-v.z/v.w;ALBEDO=vec3(pow(clamp(6.0/max(m,6.0),0.0,1.0),0.6),z<=0.0?1.0:0.0,0.0);}"
		var mt := ShaderMaterial.new()
		mt.shader = sh
		mt.render_priority = 127
		far_quad.material_override = mt
		far_quad.extra_cull_margin = 16384.0
		cam.add_child(far_quad)
	return far_quad
