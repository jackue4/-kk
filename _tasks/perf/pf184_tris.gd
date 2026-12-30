extends RefCounted
## PF-184：现在这个画面里，面都花在哪些网格上，它们带没带引擎的自动减面档（LOD）。只读不改。
## map_route.gd 的 --mr-pf184tris 每个机位调一次，pf184_fight.gd 带 --pf184-tris 时每段末尾调一次。
## 对没带减面档的，现场用引擎导入模型的那套算法试算一份，按当时的远近估出用上以后还剩多少面（误差不超过 1 个像素才换）

const SHADOW_M := 380.0


static func run(tree: SceneTree, top := 60) -> Dictionary:
	var vp := tree.root
	var cam := vp.get_camera_3d()
	var from := cam.global_position
	# 引擎选减面档：误差 / (距离 × 这个数) 不超过阈值像素
	var mult := 2.0 * tan(deg_to_rad(cam.fov) * 0.5)
	var px := vp.mesh_lod_threshold / float(vp.get_visible_rect().size.y)
	var planes := cam.get_frustum()
	var by := {}
	var todo: Array[Node] = [tree.root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children(true))
		var g := n as GeometryInstance3D
		if g == null or not g.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		var count := 1
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			var mm := (g as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			count = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		if mesh == null or count == 0:
			continue
		var box := g.global_transform * (g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb())
		var near := box.get_center() - (box.get_center() - from).limit_length(box.size.length() * 0.5)
		var d := maxf(from.distance_to(near), 0.0) if not box.has_point(from) else 0.0
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end or g.visibility_range_begin > d:
			continue
		var seen := true
		for p: Plane in planes:
			if p.distance_to(box.get_support(-p.normal)) > 0.0:
				seen = false
				break
		var cast := g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and d < SHADOW_M
		if not seen and not cast:
			continue
		var key := mesh.get_rid()
		var e: Dictionary = by.get_or_add(key, {"mesh": mesh, "who": "", "uses": [], "sum": 0, "tris": _tris(mesh)})
		if e["who"] == "":
			e["who"] = str(g.get_path()).trim_prefix("/root/Main/").right(70)
			var mat := g.material_override if g.material_override != null else (mesh.surface_get_material(0) if mesh.get_surface_count() > 0 else null)
			e["mat"] = (mat as ShaderMaterial).shader.resource_path.get_file() if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null else (mat.get_class() if mat != null else "")
		(e["uses"] as Array).append([d, count, seen, cast])
		e["sum"] += int(e["tris"]) * count * ((2 if seen else 0) + (1 if cast else 0))
	var list := by.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["sum"] > b["sum"])
	var total := 0
	for e: Dictionary in list:
		total += int(e["sum"])
	var rows: Array = []
	for e: Dictionary in list.slice(0, top):
		var t0 := Time.get_ticks_usec()
		var had := _lods(e["mesh"])
		var lods: Array = had if not had.is_empty() else _try(e["mesh"])
		var ms := float(Time.get_ticks_usec() - t0) * 0.001
		var left := 0
		for u: Array in e["uses"]:
			var best := int(e["tris"])
			for l: Array in lods:      # [误差, 面数]，由细到粗
				if float(l[0]) / maxf(float(u[0]) * mult, 0.01) <= px:
					best = int(l[1])
			left += best * int(u[1]) * ((2 if u[2] else 0) + (1 if u[3] else 0))
		rows.append([e["who"], e["mat"], e["tris"], (e["uses"] as Array).size(), int(e["sum"]), left, not had.is_empty(), snappedf(ms, 0.1), lods.slice(0, 4)])
	return {"meshes": list.size(), "total": total, "rows": rows}


## 眼下看得见的东西里谁在读屏幕 / 读深度：只要有一个，引擎每帧就整屏拷一份
static func readers(tree: SceneTree) -> Array:
	var planes := tree.root.get_camera_3d().get_frustum()
	var out: Array = []
	for g: GeometryInstance3D in tree.root.find_children("*", "GeometryInstance3D", true, false):
		if not g.is_visible_in_tree() or g.get_viewport() != tree.root:
			continue
		var mats: Array = [g.material_override, g.material_overlay]
		var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null else null)
		if mesh != null and g.material_override == null:
			for i in mesh.get_surface_count():
				mats.append((g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i))
		var hit := ""
		while not mats.is_empty() and hit == "":
			var m: Material = mats.pop_back()
			if m == null:
				continue
			mats.append(m.next_pass)
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
				var code := (m as ShaderMaterial).shader.code
				for key: String in ["hint_screen_texture", "hint_depth_texture", "hint_normal_roughness_texture"]:
					if code.contains(key):
						hit += " " + key
				if hit != "":
					hit = (m as ShaderMaterial).shader.resource_path + hit
			elif m is BaseMaterial3D and ((m as BaseMaterial3D).refraction_enabled or (m as BaseMaterial3D).proximity_fade_enabled):
				hit = "自带材质"
		if hit == "":
			continue
		var box := g.global_transform * (g.custom_aabb if g.custom_aabb.size != Vector3.ZERO else g.get_aabb()).grow(minf(g.extra_cull_margin, 1.0e4))
		var seen := true
		for p: Plane in planes:
			if p.distance_to(box.get_support(-p.normal)) > 0.0:
				seen = false
		out.append([hit, str(g.get_path()).trim_prefix("/root/Main/").right(90), seen])
	return out


## 显卡分段毫秒，要配引擎的 -d
static func passes(tree: SceneTree) -> Dictionary:
	var vp := tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var old: Node = (load("res://_tasks/perf/pf182_pc_gpu.gd") as GDScript).new()
	tree.root.add_child(old)
	var out := {}
	for one: Array in await old.call("_passes"):
		out[one[0]] = one[1]
	old.free()
	return {"passes": out}


static func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var am := mesh as ArrayMesh
		if am != null:
			var c := am.surface_get_array_index_len(s)
			n += (c if c > 0 else am.surface_get_array_len(s)) / 3
		else:
			var a := mesh.surface_get_arrays(s)
			n += ((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n


static func _lods(mesh: Mesh) -> Array:
	var out: Array = []
	for s in mesh.get_surface_count():
		var d := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
		var i := 0
		for l: Dictionary in d.get("lods", []):
			var n := (l["index_data"] as PackedByteArray).size() / (2 if int(d["vertex_count"]) <= 65536 else 4) / 3
			if i < out.size():
				out[i][1] += n
			else:
				out.append([float(l["edge_length"]), n])
			i += 1
	return out


static func _try(mesh: Mesh) -> Array:
	var out: Array = []
	for s in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(s))
		im.generate_lods(60.0, 25.0, [])
		for i in im.get_surface_lod_count(0):
			var n := im.get_surface_lod_indices(0, i).size() / 3
			if i < out.size():
				out[i][1] += n
				out[i][0] = maxf(out[i][0], im.get_surface_lod_size(0, i))
			else:
				out.append([im.get_surface_lod_size(0, i), n])
	return out
