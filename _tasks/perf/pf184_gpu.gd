extends Node
## PF-184 Windows 原生客户端：一个机位上，每一块东西往主画面和影子里各送了多少面、藏掉它显卡省多少毫秒。
## map_route.gd 加 `--mr-pf184gpu` 时每个机位跑一次，要配 --disable-vsync 和 --city-hour=<时辰>（太阳在走的话影子面数一直变）。
## 引擎开着调试器（命令行加 -d）时，另附引擎自己的分段时间。
## 先只数面数（藏一下、等三帧、读数），再挑面数最多的和几个整屏的，开关交替量时间。

const Old := preload("res://_tasks/perf/pf182_pc_gpu.gd")
const TOP := 16
const ROUNDS := 2
const TAKE := 14

var _vp: RID


static func run(tree: SceneTree) -> Dictionary:
	var probe: Node = (load("res://_tasks/perf/pf184_gpu.gd") as GDScript).new()
	probe.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(probe)
	var out: Dictionary = await probe.call("_mats" if OS.get_cmdline_user_args().has("--mr-pf184gpu=mat") else "_scan")
	probe.free()
	return out


func _wait(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func _info() -> Array[int]:
	var out: Array[int] = []
	for t: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		out.append(RenderingServer.viewport_get_render_info(_vp, t, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		out.append(RenderingServer.viewport_get_render_info(_vp, t, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	return out


func _gpu(n: int) -> Array[float]:
	var g: Array[float] = []
	await _wait(5)
	for i in n:
		await RenderingServer.frame_post_draw
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
	return g


static func _mid(a: Array[float]) -> float:
	a.sort()
	return a[a.size() / 2]


## 开关交替：每轮先开着量、再关着量，取两边的中位数相减
func _ab(off: Callable, on: Callable) -> float:
	var a: Array[float] = []
	var b: Array[float] = []
	for i in ROUNDS:
		a.append_array(await _gpu(TAKE))
		off.call()
		b.append_array(await _gpu(TAKE))
		on.call()
	return snappedf(_mid(a) - _mid(b), 0.01)


## 用的哪个着色器；带 discard 或改顶点的，影子那几遍走不了引擎的公用快路
static func _paint(n: Variant) -> String:
	if not is_instance_valid(n) or not n is GeometryInstance3D:
		return ""
	var m: Material = (n as GeometryInstance3D).material_override
	if m == null and n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).mesh.get_surface_count() > 0:
		m = (n as MeshInstance3D).get_active_material(0)
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var code := (m as ShaderMaterial).shader.code
		return (m as ShaderMaterial).shader.resource_path.get_file() + (" 镂空" if code.contains("discard") else "") + (" 改顶点" if code.contains("VERTEX =") or code.contains("VERTEX +=") else "")
	return m.get_class() if m != null else ""


## 离镜头水平三千米以外还有哪些东西（背景虚化要不要画，看这个）
func _wide(cam: Camera3D) -> Array:
	var o := cam.global_position
	var out: Array = []
	for g: GeometryInstance3D in get_tree().root.get_node("Main").find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree():
			continue
		var b := g.global_transform * (g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb())
		var far := 0.0
		for i in 8:
			var q := b.get_endpoint(i)
			far = maxf(far, Vector2(q.x - o.x, q.z - o.z).length())
		if far > 3000.0:
			out.append([str(g.get_path()).right(60), roundi(far), str(b)])
	return out


## 这时候画面上有哪些东西在读整屏画面
func _screen_readers(root: Node) -> Array:
	var out: Array = []
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree():
			continue
		var ms: Array = [g.material_override, g.material_overlay]
		if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			for i in (g as MeshInstance3D).mesh.get_surface_count():
				ms.append((g as MeshInstance3D).get_active_material(i))
		for m: Variant in ms:
			var sh: Shader = (m as ShaderMaterial).shader if m is ShaderMaterial else null
			if sh != null and sh.code.contains("hint_screen_texture"):
				out.append([str(g.get_path()).right(60), sh.resource_path.get_file()])
				break
	return out


## 引擎分段时间，取二十帧中位
func _pass_ms() -> Dictionary:
	var rd := RenderingServer.get_rendering_device()
	var all := {}
	await _wait(4)
	for i in 20:
		await RenderingServer.frame_post_draw
		var one := {}
		for k in rd.get_captured_timestamps_count() - 1:
			var nm := rd.get_captured_timestamp_name(k)
			one[nm] = float(one.get(nm, 0.0)) + float(rd.get_captured_timestamp_gpu_time(k + 1) - rd.get_captured_timestamp_gpu_time(k)) / 1.0e6
		for nm: String in one:
			var list: Array[float] = []
			if all.has(nm):
				list = all[nm]
			list.append(one[nm])
			all[nm] = list
	var out := {}
	for nm: String in all:
		out[nm] = _mid(all[nm])
	return out


static func _less(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["Pre-Pass", "Shadows", "Opaque Pass", "Transparent Pass"]:
		var x := 0.0
		for nm: String in a:
			if nm.contains(key):
				x += float(a[nm])
		for nm: String in b:
			if nm.contains(key):
				x -= float(b[nm])
		out[key] = snappedf(x, 0.01)
	return out


## 按材质分组：整组藏掉、整组换成最便宜的不受光白材质，各省多少（引擎分段，要配 -d）
func _mats() -> Dictionary:
	var root := get_tree().root
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	EngineDebugger.profiler_enable("visual", true)
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var groups := {}
	for g: GeometryInstance3D in root.get_node("Main").find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree() or g is Label3D:
			continue
		var m: Material = g.material_override
		if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
			m = (g as MeshInstance3D).get_active_material(0)
		if m == null:
			continue
		var key := str(m.get_instance_id())
		if not groups.has(key):
			groups[key] = [m, []]
		(groups[key][1] as Array).append(g)
	# 先按送的面数和占屏粗排：藏一下数面
	var order: Array = []
	for key: String in groups:
		var a := _info()
		for g: Variant in groups[key][1]:
			if is_instance_valid(g):
				(g as Node3D).visible = false
		await _wait(3)
		var b := _info()
		for g: Variant in groups[key][1]:
			if is_instance_valid(g):
				(g as Node3D).visible = true
		await _wait(3)
		var d: Array[int] = [a[0] - b[0], a[1] - b[1], a[2] - b[2], a[3] - b[3]]
		if d[0] + d[2] > 0:
			order.append([d[1] + d[3], key, d])
	order.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var rows: Array = []
	for o: Array in order.slice(0, 20):
		var list: Array = groups[o[1]][1]
		var m: Variant = groups[o[1]][0]
		var base := await _pass_ms()
		for g: Variant in list:
			if is_instance_valid(g):
				(g as Node3D).visible = false
		var gone := await _pass_ms()
		var kept: Array = []
		for g: Variant in list:
			if is_instance_valid(g):
				(g as Node3D).visible = true
				kept.append((g as GeometryInstance3D).material_override)
				(g as GeometryInstance3D).material_override = plain
			else:
				kept.append(null)
		var cheap := await _pass_ms()
		for i in list.size():
			if is_instance_valid(list[i]):
				(list[i] as GeometryInstance3D).material_override = kept[i]
		var one: Variant = list[0]
		rows.append([_paint(one), str((one as Node).get_path()).trim_prefix("/root/Main/") if is_instance_valid(one) else "", list.size(), o[2], _less(base, gone), _less(base, cheap)])
	var total := await _pass_ms()
	EngineDebugger.profiler_enable("visual", false)
	return {"mats": rows, "passes": total, "load": _info()}


func _scan() -> Dictionary:
	var root := get_tree().root
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	var old: Node = Old.new()
	add_child(old)
	var out := {"passes": await old.call("_passes")}
	old.free()
	out["gpu"] = snappedf(_mid(await _gpu(40)), 0.01)
	out["load"] = _info()
	# 数面数：主场景往下逐层藏，自己带面的和子节点少的继续拆
	var rows: Array = []
	var todo: Array = [[root.get_node("Main"), 0]]
	while not todo.is_empty():
		var job: Array = todo.pop_front()
		if not is_instance_valid(job[0]):
			continue
		var n: Node = job[0]
		var depth: int = job[1]
		if n is Node3D:
			if not (n as Node3D).visible:
				continue
			if not n is GeometryInstance3D and n.find_children("*", "GeometryInstance3D", true, false).is_empty():
				continue
			var a := _info()
			(n as Node3D).visible = false
			await _wait(3)
			var b := _info()
			if is_instance_valid(n):
				(n as Node3D).visible = true
			await _wait(3)
			var c := _info()
			var d: Array[int] = []
			for i in 4:
				d.append((a[i] + c[i]) / 2 - b[i])
			var sc := n.get_script() as Script if is_instance_valid(n) else null
			rows.append([n, d, depth, sc.resource_path.get_file() if sc != null else "", str(n.get_path()).trim_prefix("/root/Main/")])
			if d[1] + d[3] < 15000 and depth > 1:
				continue
		elif n is CanvasItem or n is CanvasLayer or n is Window:
			continue
		if is_instance_valid(n) and n.get_child_count() < 400:
			for ch in n.get_children():
				if ch is Node3D or ch.get_child_count() > 0:
					todo.append([ch, depth + 1])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[1][1] + x[1][3] > y[1][1] + y[1][3])
	var list: Array = []
	var timed := 0
	for r: Array in rows.slice(0, 70):
		var n: Variant = r[0]
		var ms: Variant = null
		if timed < TOP and int(r[2]) >= 2 and is_instance_valid(n):
			timed += 1
			ms = await _ab(func() -> void:
				if is_instance_valid(n):
					(n as Node3D).visible = false,
				func() -> void:
				if is_instance_valid(n):
					(n as Node3D).visible = true)
		list.append([r[4], r[3], r[1], ms, _paint(n)])
	out["blocks"] = list
	# 整屏的几样和画面功能
	var cam := root.get_camera_3d()
	var env: Environment = cam.environment if cam.environment != null else root.world_3d.environment
	var feat := {}
	for key: String in ["ssao_enabled", "ssr_enabled", "glow_enabled", "fog_enabled", "adjustment_enabled"]:
		if bool(env.get(key)):
			feat[key] = await _ab(func() -> void: env.set(key, false), func() -> void: env.set(key, true))
	for ch in cam.get_children():
		if ch is GeometryInstance3D and (ch as Node3D).visible:
			var was := ch.process_mode
			feat[str(ch.name)] = await _ab(func() -> void:
				ch.process_mode = Node.PROCESS_MODE_DISABLED
				(ch as Node3D).visible = false,
				func() -> void:
				ch.process_mode = was
				(ch as Node3D).visible = true)
	for s: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		if s.is_visible_in_tree() and s.shadow_enabled:
			feat["影子 " + str(s.name)] = await _ab(func() -> void: s.shadow_enabled = false, func() -> void: s.shadow_enabled = true)
	out["feat"] = feat
	out["wide"] = _wide(cam)
	out["screen"] = _screen_readers(root)
	out["gpu_end"] = snappedf(_mid(await _gpu(40)), 0.01)
	out["load_end"] = _info()
	return out
