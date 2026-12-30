extends SceneTree
## 学院立体卡的样片台（card_v3.gd）。
## 截图：python -I _tasks/trailer/run_hidden.py . _shots/rv/card_v3 --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/inherit/card_art/lab3d.gd -- --shots [--tag=x] [--ids=a,b]
##       图：_shots/preview/card_v3<tag>_<n>.jpg（n = 1..4 六张卡一排摆不同角度）、_big<n>（单张大图，三个角度）
## 录像：同上，参数 --rec=<帧目录> [--ids=…]（每张卡翻出来 → 弹成立体 → 左右摇；30 帧 / 秒，存 jpg，再用 ffmpeg 拼）
## 试玩：去掉 run_hidden 直接开窗口、不带参数：拖 = 转卡，点一下 = 重新翻一次，← → 或 1~6 = 换卡。

const Card := preload("res://_tasks/inherit/card_art/card_v3.gd")
const IDS := ["liuxia_fuxianling", "tianyu_jianjue", "baigu_liekongzhao", "zhumian_xiangmo", "hualong", "leishen_zeus"]
const GLOW := ["#5c6f96", "#109a86", "#2360f0", "#7a3df0", "#ff7a1c", "#5d86ff"]
const FACE := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))

var cam: Camera3D
var bg_mat: ShaderMaterial
var bg_from := Color("#2360f0")


func _initialize() -> void:
	_run.call_deferred()


func _stage() -> void:
	cam = Camera3D.new()
	cam.fov = 34.0
	root.add_child(cam)
	cam.current = true
	root.msaa_3d = Viewport.MSAA_4X
	# 底：深蓝 + 一团本阶颜色的光，托住卡
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded, depth_draw_never, fog_disabled, shadows_disabled;\nuniform vec3 c = vec3(0.1, 0.3, 0.9);\nvoid vertex() { POSITION = vec4(VERTEX.xy * 2.0, CURRENT_RENDERER == RENDERER_COMPATIBILITY ? 0.9999 : 0.00001, 1.0); }\nvoid fragment() {\n\tvec2 p = (UV - vec2(0.5, 0.47)) * vec2(1.7, 1.0);\n\tfloat d = length(p);\n\tvec3 o = mix(vec3(0.028, 0.045, 0.13), vec3(0.01, 0.015, 0.05), smoothstep(0.1, 0.95, d));\n\to += c * (exp(-d * d * 9.0) * 0.5 + exp(-d * 3.2) * 0.2);\n#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\n\tALBEDO = o;\n#else\n\tALBEDO = pow(o, vec3(2.2));\n#endif\n}\n"
	bg_mat = ShaderMaterial.new()
	bg_mat.shader = sh
	bg_mat.render_priority = -100
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var n := MeshInstance3D.new()
	n.mesh = q
	n.material_override = bg_mat
	n.extra_cull_margin = 10000.0
	root.add_child(n)
	var e := WorldEnvironment.new()
	e.environment = Environment.new()
	e.environment.background_mode = Environment.BG_COLOR
	e.environment.background_color = Color(0.01, 0.015, 0.05)
	root.add_child(e)


func _bg(c: Color) -> void:
	bg_mat.set_shader_parameter("c", Vector3(c.r, c.g, c.b))


func _new(cid: String) -> Node3D:
	var c: Node3D = Card.new()
	root.add_child(c)
	c.call("setup", cid, cid == "baigu_liekongzhao" or cid == "hualong")
	return c


func _pose(c: Node3D, yaw: float, pit: float, s: float, roll := 0.0) -> void:
	c.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pit) * Basis(Vector3.BACK, roll) * FACE).scaled(Vector3(s, s, s))


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.94)


func _run() -> void:
	var tag := ""
	var rec := ""
	var shots := false
	var ids: Array = IDS.duplicate()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--rec="):
			rec = a.substr(6)
		elif a == "--shots":
			shots = true
		elif a.begins_with("--ids="):
			ids = Array(a.substr(6).split(","))
	_stage()
	if shots:
		await _shots(tag, ids)
		quit(0)
	elif rec != "":
		await _record(rec, ids)
		quit(0)
	else:
		_play(ids)


func _shots(tag: String, ids: Array) -> void:
	var dir := ProjectSettings.globalize_path("res://_shots/preview")
	cam.position = Vector3(0, 0, 6.2)
	_bg(Color("#2a4fb0"))
	var cards: Array = []
	for i in ids.size():
		var c := _new(str(ids[i]))
		c.position = Vector3((float(i % 3) - 1.0) * 1.72, 0.94 - float(i / 3) * 1.88, 0.0)
		cards.append(c)
	var poses := [Vector2(0.0, 0.0), Vector2(0.46, 0.1), Vector2(-0.46, 0.14), Vector2(0.25, -0.36)]
	for pi in poses.size():
		for c: Node3D in cards:
			_pose(c, poses[pi].x, poses[pi].y, 1.02)
		for f in 8:
			await process_frame
			for c: Node3D in cards:
				c.call("tick", 1.0 / 60.0, cam.global_position)
		await _save(dir.path_join("card_v3%s_%d.jpg" % [tag, pi + 1]))
	for c: Node3D in cards:
		c.visible = false
	cam.position = Vector3(0, 0, 4.9)
	for i in cards.size():
		var id := str(ids[i])
		if not id in ["baigu_liekongzhao", "zhumian_xiangmo", "hualong"]:
			continue
		var trio: Array = [cards[i], _new(id)]
		_bg(Color(GLOW[int(trio[0].get("tier"))]))
		for k in 2:
			var c: Node3D = trio[k]
			c.visible = true
			c.position = Vector3(-0.98 + 1.96 * k, 0.0, 0.0)
			_pose(c, [-0.5, 0.52][k], [0.12, 0.2][k], 1.62)
		for f in 8:
			await process_frame
			for c: Node3D in trio:
				c.call("tick", 1.0 / 60.0, cam.global_position)
		await _save(dir.path_join("card_v3%s_big%d.jpg" % [tag, i]))
		for c: Node3D in trio:
			c.visible = false
	print("[v3] shots done")


# ---------------- 翻出来那一段（录像和试玩共用）：u = 从 0 开始的秒数 ----------------
func _show(c: Node3D, u: float, drag: Vector2) -> void:
	var tr := int(c.get("tier"))
	# 0 ~ 0.95 秒：从远处背面转进来，越转越快；0.95 正面朝人的一瞬弹开
	var k := clampf(u / 0.95, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var yaw := lerpf(PI * 3.0, 0.0, pow(e, 0.8))
	var s := lerpf(0.75, 1.62, e)
	var z := lerpf(-2.6, 0.0, e)
	var pit := lerpf(0.5, 0.0, e)
	var w := maxf(u - 0.95, 0.0)
	# 弹开：卡往前冲一下再坐回来
	var kick := exp(-w * 5.0) * sin(minf(w * 9.0, PI))
	s *= 1.0 + 0.13 * kick
	pit -= 0.24 * kick
	if w > 0.0:
		var g := smoothstep(0.25, 1.3, w)
		yaw += sin((w - 0.25) * 1.55) * 0.52 * g + drag.x
		pit += (sin((w - 0.25) * 1.1 + 0.6) * 0.17 + 0.03) * g + drag.y
	c.set("hot", exp(-w * 7.0) if w > 0.0 else 0.0)
	c.set("ring_k", 1.0 - pow(1.0 - clampf((w - 0.05) / 0.5, 0.0, 1.0), 3.0) + 0.12 * sin(clampf((w - 0.05) / 0.5, 0.0, 1.0) * PI))
	c.set("plate_k", 1.0 - pow(1.0 - clampf((w - 0.16) / 0.26, 0.0, 1.0), 2.0))
	c.set("spill_k", 1.0 - pow(1.0 - clampf((w - 0.08) / 0.6, 0.0, 1.0), 3.0))
	c.set("light", Vector2(clampf(-yaw * 0.5, -0.5, 0.5) if w > 0.0 else 0.0, 0.0))
	c.position = Vector3(0.0, sin(u * 1.4) * 0.02, z + 0.3 * kick)
	_pose(c, yaw, pit, s, sin(u * 0.9) * 0.02)
	var gl := Color(GLOW[tr])
	_bg(gl * lerpf(0.25, 1.0 + 0.9 * exp(-w * 4.0), e if w <= 0.0 else 1.0))


func _record(out: String, ids: Array) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	cam.position = Vector3(0, 0, 4.9)
	var fi := 0
	for cid: String in ids:
		var c := _new(cid)
		c.set("pop", 0.0)
		c.set("_pop", 0.0)
		var dur := 6.2
		var popped := false
		for f in int(dur * 30.0):
			var u := float(f) / 30.0
			if u >= 0.95 and not popped:
				popped = true
				c.set("pop", 1.0)
				c.call("pop_in")
			_show(c, u, Vector2.ZERO)
			for sub in 2:
				c.call("tick", 1.0 / 60.0, cam.global_position)
			await process_frame
			await _save(out.path_join("f_%05d.jpg" % fi))
			fi += 1
		c.queue_free()
	print("[v3] frames ", fi)


# ---------------- 试玩 ----------------
var _ids: Array = []
var _cur := 4
var _card: Node3D
var _u := 0.0
var _popped := false
var _drag := Vector2.ZERO
var _vel := Vector2.ZERO
var _down := false
var _moved := 0.0
var _on := false


func _play(ids: Array) -> void:
	_ids = ids
	_cur = mini(4, ids.size() - 1)
	cam.position = Vector3(0, 0, 4.9)
	DisplayServer.window_set_title("启灵立体卡试看：拖动 = 转卡，点一下 = 再翻一次，← → 或 1~6 = 换卡")
	root.window_input.connect(_input_ev)
	_swap()
	_on = true


func _swap() -> void:
	if _card != null:
		_card.queue_free()
	_card = _new(str(_ids[_cur]))
	_replay()


func _replay() -> void:
	_u = 0.0
	_popped = false
	_drag = Vector2.ZERO
	_card.set("pop", 0.0)
	_card.set("_pop", 0.0)


func _input_ev(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_down = (e as InputEventMouseButton).pressed
		if _down:
			_moved = 0.0
		elif _moved < 8.0:
			_replay()
	elif e is InputEventMouseMotion and _down:
		var r := (e as InputEventMouseMotion).relative
		_moved += r.length()
		_drag = (_drag + Vector2(r.x, r.y) * 0.006).clamp(Vector2(-0.9, -0.6), Vector2(0.9, 0.6))
	elif e is InputEventKey and (e as InputEventKey).pressed and not (e as InputEventKey).echo:
		var kc := (e as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			quit(0)
		elif kc == KEY_RIGHT or kc == KEY_LEFT:
			_cur = posmod(_cur + (1 if kc == KEY_RIGHT else -1), _ids.size())
			_swap()
		elif kc >= KEY_1 and kc <= KEY_6 and kc - KEY_1 < _ids.size():
			_cur = kc - KEY_1
			_swap()


func _process(dt: float) -> bool:
	if not _on or _card == null:
		return false
	dt = minf(dt, 0.05)
	_u += dt
	if _u >= 0.95 and not _popped:
		_popped = true
		_card.set("pop", 1.0)
		_card.call("pop_in")
	if not _down:
		_drag *= exp(-dt * 2.2)
	_show(_card, _u, _drag)
	_card.call("tick", dt, cam.global_position)
	return false
