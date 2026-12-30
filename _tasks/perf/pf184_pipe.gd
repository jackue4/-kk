extends Node
## PF-184：画到一半现编管线的那一帧，列出这一帧头一次画的是什么（带 --pf184-pipe 才挂，走查专用、不计帧时）。
## 引擎的「DRAW」计数涨了 = 画的时候没有现成的通用管线，主线程干等显卡驱动编：驱动存过的一个几毫秒，没存过的一个几百毫秒。
## 每帧画之前把全树的几何体过一遍，网格、材质、投影、镜像、可见有一样没见过的就记下来；画完计数涨了才打印。

const PIPE := [Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
		Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]

var _seen := {}
var _kinds := {}               # 见过的「材质 | 网格类型 | …」组合：组合也没见过的才最可疑
var _fresh: Array[String] = []
var _was: Array[int] = [0, 0, 0, 0]
var _booted := false


static func attach(tree: SceneTree) -> void:
	if not OS.get_cmdline_user_args().has("--pf184-pipe") or tree.root.has_node(^"Pf184Pipe"):
		return
	var n: Node = (load("res://_tasks/perf/pf184_pipe.gd") as GDScript).new()
	n.name = "Pf184Pipe"
	n.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(n)


func _ready() -> void:
	RenderingServer.frame_pre_draw.connect(_before)
	RenderingServer.frame_post_draw.connect(_after)


func _before() -> void:
	_fresh.clear()
	_was = _now()
	_walk(get_tree().root)
	_booted = true      # 头一帧把已经在场上的全记成见过


func _after() -> void:
	var m := _now()
	# 「面」是东西一进场就编的，编不完这一帧照样等：新电脑头一回放招顿的就是它
	if m[2] > _was[2] or m[1] - _was[1] >= 4 or m[0] - _was[0] >= 2:
		print("PF184PIPE 帧 %d 网格 %d 面 %d 画时 %d 特化 %d 新画 %d 样" % [Engine.get_frames_drawn(), m[0] - _was[0], m[1] - _was[1], m[2] - _was[2],
				m[3] - _was[3], _fresh.size()])
		for i in mini(_fresh.size(), 24):
			print("   ", _fresh[i])


static func _now() -> Array[int]:
	var out: Array[int] = []
	for id: int in PIPE:
		out.append(int(Performance.get_monitor(id as Performance.Monitor)))
	return out


func _walk(n: Node) -> void:
	if n is Node3D and not (n as Node3D).visible:
		return
	if n is GeometryInstance3D:
		_geo(n as GeometryInstance3D)
	elif n is Light3D or n is Decal or n is ReflectionProbe or n is FogVolume:
		var k := "%d" % n.get_instance_id()
		if n is Light3D:
			k += "|%s" % (n as Light3D).shadow_enabled
		if not _seen.has(k):
			_seen[k] = true
			_fresh.append("灯类 %s %s %s" % [n.get_class(), k.get_slice("|", 1), str(n.get_path()).right(70)])
	for c in n.get_children(true):
		_walk(c)


func _geo(g: GeometryInstance3D) -> void:
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	elif g is GPUParticles3D:
		mesh = (g as GPUParticles3D).draw_pass_1
	elif g is CPUParticles3D:
		mesh = (g as CPUParticles3D).mesh
	var mats: Array = [g.material_override, g.material_overlay]
	if mesh != null and g.material_override == null:
		for i in mesh.get_surface_count():
			var one: Material = (g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i)
			mats.append(one)
	var flip := g.global_transform.basis.determinant() < 0.0
	var k := "%d|%d|%d|%s" % [g.get_instance_id(), mesh.get_instance_id() if mesh != null else 0, g.cast_shadow, flip]
	for m: Material in mats:
		k += "|%d" % (m.get_instance_id() if m != null else 0)
	if _seen.has(k):
		return
	_seen[k] = true
	var what := ""
	for m: Material in mats:
		var p := m
		while p != null:
			what += " " + _name_of(p)
			p = p.next_pass
	var fmt := ""
	if mesh is ArrayMesh:
		for i in mesh.get_surface_count():
			fmt += "%x," % (mesh as ArrayMesh).surface_get_format(i)
	elif mesh != null:
		fmt = mesh.get_class()
	var kind := "%s [%s] 影%d%s 格式 %s 透明%s 骨%s" % [g.get_class(), what.strip_edges(), g.cast_shadow, " 镜像" if flip else "", fmt, g.transparency > 0.0,
			g is MeshInstance3D and (g as MeshInstance3D).skin != null]
	var brand := not _kinds.has(kind)
	_kinds[kind] = true
	if brand and _booted:
		_row(g, mesh, mats, flip)
	_fresh.append(("★ " if brand else "  ") + kind + " " + str(g.get_path()).right(60))


static func _name_of(m: Material) -> String:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null:
			return "空"
		return sh.resource_path.trim_prefix("res://") if sh.resource_path != "" else "代码:" + sh.code.md5_text().left(6) + ":" + sh.code.substr(0, 70).replace("\n", " ")
	var out := m.get_class()
	for p: Dictionary in m.get_property_list():
		var n: String = p["name"]
		if int(p["usage"]) & PROPERTY_USAGE_STORAGE == 0 or n.begins_with("resource") or n in ["script", "next_pass", "render_priority"]:
			continue
		var v: Variant = m.get(n)
		if (v is bool or v is int) and v != ClassDB.class_get_property_default_value(m.get_class(), n):
			out += ",%s=%s" % [n, v]
	return out


## 一种搭配一行，pf184_mats_gen.py 收成 pc_keep_mats.gd 的 DRAWS：着色器文件（或引擎材质的开关）+ 网格格式 + 镜像 + 投影
func _row(g: GeometryInstance3D, mesh: Mesh, mats: Array, flip: bool) -> void:
	var fmts: Array[String] = []
	if mesh is ArrayMesh:
		for i in mesh.get_surface_count():
			fmts.append("%x" % (mesh as ArrayMesh).surface_get_format(i))
	elif mesh is PrimitiveMesh:
		fmts.append(mesh.get_class())
	for m: Material in mats:
		var p := m
		while p != null:
			var what := ""
			if p is ShaderMaterial and (p as ShaderMaterial).shader != null:
				what = (p as ShaderMaterial).shader.resource_path
			elif p is BaseMaterial3D:
				what = JSON.stringify(_flags_of(p))
			if what != "" and not what.contains("::"):
				for f in fmts:
					print("PF184KIND ", JSON.stringify([what, f, flip, g.cast_shadow]))
			p = p.next_pass


static func _flags_of(m: Material) -> Dictionary:
	var out := {}
	var plain := ClassDB.instantiate(m.get_class()) as Material
	for one: Dictionary in m.get_property_list():
		if not (int(one["usage"]) & PROPERTY_USAGE_STORAGE) or int(one["type"]) not in [TYPE_BOOL, TYPE_INT]:
			continue
		var k := str(one["name"])
		if k != "render_priority" and not k.begins_with("resource_") and m.get(k) != plain.get(k):
			out[k] = m.get(k)
	return out
