extends Node
## PF-184：普查场上用过的材质（带 --pf184-mats 才挂，走查专用、不计帧时）。每几帧扫一遍全树，记三样：
##   着色器文件里后台没先编过的 · 代码拼出来的着色器 · 引擎自带材质（StandardMaterial3D / 粒子材质）的开关组合
## 引擎自带材质按开关组合各编一份着色器，头一次出现的那一帧要等十几毫秒。结果给 pf184_keep_gen.py 生成 pc_keep_res.gd 的 MATS。

const EVERY := 2
const SKIP := ["render_priority", "resource_local_to_scene"]

var out := {}                  # 键 → {"kind", "n", "at", "who"}
var stage := ""
var _seen := {}                # 材质编号 → true
var _defs := {}                # 类名 → 缺省值表
var _f := 0


static func attach(tree: SceneTree) -> Node:
	if not OS.get_cmdline_user_args().has("--pf184-mats"):
		return null
	var n: Node = (load("res://_tasks/perf/pf184_mats.gd") as GDScript).new()
	n.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(n)
	return n


func _process(_dt: float) -> void:
	_f += 1
	if _f % EVERY == 0:
		_walk(get_tree().root)


func dump() -> void:
	for k: String in out:
		print("PF184MAT ", JSON.stringify(out[k]))


func _walk(n: Node) -> void:
	if n is CanvasItem:
		_mat((n as CanvasItem).material, n)
	elif n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		_mat(g.material_override, n)
		_mat(g.material_overlay, n)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			_mesh(mi.mesh, n)
			for i in mi.get_surface_override_material_count():
				_mat(mi.get_surface_override_material(i), n)
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			_mesh((n as MultiMeshInstance3D).multimesh.mesh, n)
		elif n is GPUParticles3D:
			var p := n as GPUParticles3D
			_mat(p.process_material, n)
			for i in p.draw_passes:
				_mesh(p.get_draw_pass_mesh(i), n)
		elif n is CPUParticles3D:
			_mesh((n as CPUParticles3D).mesh, n)
		elif n is Label3D or n is SpriteBase3D:
			_flat(n)
	for c in n.get_children(true):
		_walk(c)


func _mesh(m: Mesh, who: Node) -> void:
	if m == null or _seen.has(m.get_instance_id()):
		return
	_seen[m.get_instance_id()] = true
	for i in m.get_surface_count():
		_mat(m.surface_get_material(i), who)


func _mat(m: Material, who: Node) -> void:
	if m == null or _seen.has(m.get_instance_id()):
		return
	_seen[m.get_instance_id()] = true
	_mat(m.next_pass, who)
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		if sh == null or _seen.has(sh.get_instance_id()):
			return
		_seen[sh.get_instance_id()] = true
		var keep := get_tree().root.find_child("PcKeep", true, false)
		var warm: bool = keep != null and (keep.get("_seen_res") as Dictionary).has(sh.get_instance_id())
		var file := sh.resource_path
		if file.is_empty():
			_put("code:" + sh.code.md5_text(), {"kind": "code", "head": sh.code.substr(0, 90), "len": sh.code.length()}, who)
		elif not warm:
			_put("file:" + file, {"kind": "file", "path": file}, who)
		return
	_put("", {"kind": "mat", "cls": m.get_class(), "set": _diff(m)}, who)


# 只看开关和枚举（着色器按它们分份），颜色、数值、贴图不分
func _diff(m: Object) -> Dictionary:
	var cls := m.get_class()
	if not _defs.has(cls):
		_defs[cls] = ClassDB.instantiate(cls)
	var d := {}
	for p: Dictionary in m.get_property_list():
		var nm := str(p["name"])
		if not (int(p["usage"]) & PROPERTY_USAGE_STORAGE) or SKIP.has(nm):
			continue
		var v: Variant = m.get(nm)
		if (v is bool or v is int) and v != (_defs[cls] as Object).get(nm):
			d[nm] = v
		elif m is ParticleProcessMaterial and v is Texture2D:
			d["tex:" + nm] = (v as Texture2D).get_class()
	return d


func _flat(n: Node) -> void:
	var d := {}
	for k: String in ["billboard", "shaded", "double_sided", "no_depth_test", "fixed_size", "alpha_cut", "texture_filter", "alpha_antialiasing_mode"]:
		d[k] = n.get(k)
	if n is Label3D:
		var f := (n as Label3D).font
		d["msdf"] = f is FontFile and (f as FontFile).multichannel_signed_distance_field
	_put("", {"kind": "flat", "cls": n.get_class(), "set": d}, n)


func _put(key: String, d: Dictionary, who: Node) -> void:
	var k := key if key != "" else JSON.stringify(d, "", true)
	if out.has(k):
		out[k]["n"] += 1
		return
	d["n"] = 1
	d["stage"] = stage
	d["who"] = str(who.get_path()).right(110)
	var s: Script = who.get_script()
	var up := who
	while s == null and up.get_parent() != null:
		up = up.get_parent()
		s = up.get_script()
	d["by"] = s.resource_path if s != null else ""
	out[k] = d


func _exit_tree() -> void:
	for k: String in _defs:
		if not (_defs[k] is RefCounted):
			(_defs[k] as Object).free()
