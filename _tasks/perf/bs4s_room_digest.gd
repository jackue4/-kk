extends SceneTree
## 涩谷房间建场结果逐节点摘要：新旧两条路各跑一遍，两份摘要一样 = 网格、实例、材质、摆放一字节不差。
## Godot --headless --path 游戏源码 -s res://_tasks/perf/bs4s_room_digest.gd -- --web-tier --touch --pf182-mid --digest=<绝对路径.txt> [--bs-entry=old]
## 每行：节点路径 | 类型与摆放 | 网格表面 | 实例表 | 材质。另有 DATA 行（地形、楼号、地表、楼表、摆点、补丁报告、破坏栅格）。

const Packs := preload("res://scripts/content/content.gd")


class Cover extends Node:
	var _fade := ColorRect.new()
	func set_loading(_s: String) -> void:
		pass


class Stage extends Node3D:
	var level_ui := Cover.new()


var _mesh_sum := {}
var _mat_sum := {}
var _out: FileAccess
var _bytes := {}


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return or_else


static func md5(b: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	if not b.is_empty():
		h.update(b)
	return h.finish().hex_encode().left(16)


# 对象引用只写类型和路径，别的按值。计时字段每次都变，不比
static func plain(v: Variant) -> Variant:
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			if str(k) not in ["ms", "worst_ms", "load_ms"]:
				out[k] = plain(v[k])
		return out
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return plain(x))
	if v is Object:
		return (v as Object).get_class()
	return v


func _surfaces(m: Mesh) -> String:
	if m == null:
		return "-"
	if _mesh_sum.has(m):
		return _mesh_sum[m]
	var s := ""
	if m is ArrayMesh:
		for d: Dictionary in m.get("_surfaces"):
			var body := PackedByteArray()
			for k: String in ["vertex_data", "attribute_data", "skin_data", "index_data"]:
				if d.has(k):
					body.append_array(d[k])
			for lod: Variant in d.get("lods", []):
				body.append_array(var_to_bytes(lod))
			_bytes["顶点"] = int(_bytes.get("顶点", 0)) + int(d["vertex_count"])
			_bytes["字节"] = int(_bytes.get("字节", 0)) + body.size()
			s += "[%d v%d i%d %s %s %s]" % [int(d["format"]), int(d["vertex_count"]), int(d.get("index_count", 0)), d["aabb"], md5(body), _mat(d.get("material"))]
		s += str(m.get("custom_aabb"))
	else:
		s = m.get_class() + str(m.get_aabb())
	_mesh_sum[m] = s
	return s


func _mat(v: Variant) -> String:
	var m := v as Material
	if m == null:
		return "-"
	if _mat_sum.has(m):
		return _mat_sum[m]
	var s := m.get_class()
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var sh := (m as ShaderMaterial).shader
		s = sh.resource_path.get_file() + "#" + md5(sh.code.to_utf8_buffer()) + "("
		for u: Dictionary in sh.get_shader_uniform_list():
			var p: Variant = (m as ShaderMaterial).get_shader_parameter(u["name"])
			if p is Texture:
				s += "%s=%s:%s;" % [u["name"], (p as Texture).get_class(), (p as Texture).resource_path.get_file()]
			elif p != null:
				s += "%s=%s;" % [u["name"], str(p)]
		s = sh.resource_path.get_file() + "#" + s.md5_text().left(12)
	_mat_sum[m] = s
	return s


func _node(n: Node, path: String) -> void:
	var row := path + "|" + n.get_class()
	if n is Node3D:
		var q := n as Node3D
		row += " %s vis=%s" % [var_to_str(q.transform), q.visible]
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		row += " cast=%d r=%s..%s m=%s/%s aabb=%s margin=%s lod=%s lay=%d fade=%d mat=%s over=%s" % [g.cast_shadow, g.visibility_range_begin, g.visibility_range_end,
				g.visibility_range_begin_margin, g.visibility_range_end_margin, g.custom_aabb, g.extra_cull_margin, g.lod_bias, g.layers, g.visibility_range_fade_mode, _mat(g.material_override), _mat(g.material_overlay)]
	if n is MeshInstance3D:
		row += "|" + _surfaces((n as MeshInstance3D).mesh)
	elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
		var mm := (n as MultiMeshInstance3D).multimesh
		row += "|" + _surfaces(mm.mesh) + "|x%d/%d %s" % [mm.instance_count, mm.visible_instance_count, md5(mm.buffer.to_byte_array())]
	_out.store_line(row)
	var seen := {}
	for ch in n.get_children():
		var nm := str(ch.name)
		if nm.begins_with("@"):
			nm = "@" + ch.get_class()
		seen[nm] = int(seen.get(nm, 0)) + 1
		_node(ch, path + "/" + nm + ("" if int(seen[nm]) == 1 else "~%d" % int(seen[nm])))


func _run() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	current_scene = stage
	stage.add_child(stage.level_ui)
	stage.level_ui.add_child(stage.level_ui._fade)
	stage.level_ui._fade.color = Color(0, 0, 0, 1)
	var content := root.get_node("Content")
	if not bool(content.call("ensure", Packs.CITY_ROOM)):
		await content.call("wait_ready", Packs.CITY_ROOM)
	var view: Node = (load("res://scripts/net_v2/city_view.gd") as GDScript).new()
	view.set("mobile", OS.get_cmdline_user_args().has("--touch"))
	stage.add_child(view)
	var ok: bool = await view.call("prepare_view")
	if not ok:
		printerr("DIGEST 涩谷没建好")
		quit(1)
		return
	_out = FileAccess.open(_arg("digest", "user://room_digest.txt"), FileAccess.WRITE)
	var d: Object = view.get("data")
	for k: String in ["terr", "bid", "ground"]:
		_out.store_line("DATA %s %s" % [k, md5(d.get(k))])
	for k: String in ["b_base", "b_top", "b_floor", "b_style", "b_col", "b_core", "b_seed", "b_box", "b_area", "count"]:
		_out.store_line("DATA %s %s" % [k, md5(var_to_bytes(d.get(k)))])
	_out.store_line("DATA meta %s" % md5(var_to_bytes(plain(d.get("meta")))))
	_out.store_line("DATA ce %s" % md5(var_to_bytes(plain((d.get("meta") as Dictionary)["ce"]))))
	_out.store_line("DATA trim %s" % var_to_str(d.get_meta("hero_trim")))
	_out.store_line("DATA own %s %s" % [md5((view.get("machi") as Object).get("own")), (view.get("machi") as Object).get("rect")])
	_out.store_line("DATA grid %s" % md5(view.get("_room_grid")))
	var ext: Object = view.get("ext")
	if ext != null:
		var kit: Object = ext.get("kit")
		_out.store_line("DATA kit lamps=%s broad=%s cars=%s stats=%s" % [md5((kit.get("lamps") as PackedVector3Array).to_byte_array()), md5(var_to_bytes(plain(kit.get("broadleaf")))), md5(var_to_bytes(plain(kit.get("court_cars")))), ext.get("stats")])
	_out.store_line("DATA mc %s co %s" % [(view.get("machi_view") as Object).get("stats"), (view.get("coast_view") as Object).get("stats")])
	_node(view, "")
	_out.close()
	print("DIGEST 完成 ", _bytes, " 网格 ", _mesh_sum.size(), " 材质 ", _mat_sum.size())
	quit()
