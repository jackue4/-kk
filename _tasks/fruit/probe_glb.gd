extends SceneTree
func _init() -> void:
	var path := "res://assets/fruit/shenlong.glb"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glb="): path = a.substr(6)
	var ps: PackedScene = load(path)
	var n := ps.instantiate()
	_walk(n, 0, Transform3D.IDENTITY)
	quit()
func _walk(n: Node, d: int, xf: Transform3D) -> void:
	var t := xf
	if n is Node3D: t = xf * (n as Node3D).transform
	var s := "  ".repeat(d) + n.name + " <" + n.get_class() + ">"
	if n is Node3D: s += " pos=" + str((n as Node3D).position) + " rot=" + str((n as Node3D).rotation_degrees) + " scl=" + str((n as Node3D).scale)
	if n is MeshInstance3D:
		var m: Mesh = (n as MeshInstance3D).mesh
		var vc := 0
		for i in m.get_surface_count():
			vc += (m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		s += " surf=" + str(m.get_surface_count()) + " verts=" + str(vc) + " aabb=" + str(m.get_aabb()) + " world_aabb=" + str(t * m.get_aabb()) + " skin=" + str((n as MeshInstance3D).skin != null)
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i)
			s += "\n" + "  ".repeat(d+2) + "mat" + str(i) + "=" + str(mat) + (" tr=" + str((mat as BaseMaterial3D).transparency) if mat is BaseMaterial3D else "")
	if n is AnimationPlayer: s += " anims=" + str((n as AnimationPlayer).get_animation_list())
	print(s)
	for c in n.get_children(): _walk(c, d + 1, t)
