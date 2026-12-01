extends SceneTree
## 看 rulai.glb 的节点树 / 尺寸 / 砸地动画里双拳的高度（挑落掌的时刻）

func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var m := (load("res://assets/inherit/fozhang/rulai.glb") as PackedScene).instantiate() as Node3D
	root.add_child(m)
	_dump(m, 0)
	var sk := m.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ap := m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	print("anims ", ap.get_animation_list())
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		print("mesh ", mi.name, " aabb ", mi.get_aabb(), " gxf ", mi.global_transform.basis.get_scale(), " surf ", mi.mesh.get_surface_count())
		for s in mi.mesh.get_surface_count():
			var mt := mi.mesh.surface_get_material(s)
			print("  mat ", s, " ", mt, " ", (mt as BaseMaterial3D).albedo_texture.resource_path if mt is BaseMaterial3D and (mt as BaseMaterial3D).albedo_texture else "")
	var bl := sk.find_bone("Bip01 L Forearm")
	for c in sk.get_bone_children(bl):
		print("child ", sk.get_bone_name(c), " rest ", sk.get_bone_rest(c).origin)
		for c2 in sk.get_bone_children(c):
			print("  child2 ", sk.get_bone_name(c2), " rest ", sk.get_bone_rest(c2).origin)
	var br := sk.find_bone("Bip01 R Forearm")
	var hd := sk.find_bone("Head")
	for nm in ["130040", "100100"]:
		ap.play(nm)
		var L := ap.get_animation(nm).length
		var t := 0.0
		while t <= L + 0.001:
			ap.seek(t, true)
			var pl := (sk.global_transform * sk.get_bone_global_pose(bl)).origin
			var pr := (sk.global_transform * sk.get_bone_global_pose(br)).origin
			var ph := (sk.global_transform * sk.get_bone_global_pose(hd)).origin
			print("%s t=%.2f L=%s R=%s head=%s" % [nm, t, str(pl.snapped(Vector3.ONE * 0.01)), str(pr.snapped(Vector3.ONE * 0.01)), str(ph.snapped(Vector3.ONE * 0.01))])
			t += 0.05 if nm == "130040" else 0.5
	quit()


func _dump(n: Node, d: int) -> void:
	var s := "  ".repeat(d) + n.name + " (" + n.get_class() + ")"
	if n is Node3D:
		s += " pos=%s scl=%s rot=%s" % [str((n as Node3D).position), str((n as Node3D).scale), str((n as Node3D).rotation)]
	if d < 4 and not (n is Skeleton3D and d > 6):
		print(s)
	for c in n.get_children():
		if not (n is Skeleton3D):
			_dump(c, d + 1)
		elif c is MeshInstance3D:
			_dump(c, d + 1)
