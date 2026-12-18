extends RefCounted
## 大厅查重叠面用（`-- --hub-shot --ac-zdump`）：把大厅里所有看得见的实心网格（连多实例）按世界坐标写成一串三角形 → _shots/ac_tris.bin，
## 再跑 python _tasks/academy/zfight.py 找「同一平面叠着两层面」的地方。只给自检用。

static func dump(hub: Node3D) -> void:
	var f := FileAccess.open("res://_shots/ac_tris.bin", FileAccess.WRITE)
	var n := 0
	for nd: Node in hub.find_children("*", "GeometryInstance3D", true, false):
		var gi := nd as GeometryInstance3D
		if not gi.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		var xfs: Array[Transform3D] = []
		if gi is MeshInstance3D:
			if (gi as MeshInstance3D).skin != null or (gi as MeshInstance3D).skeleton != NodePath("..") and gi.get_node_or_null((gi as MeshInstance3D).skeleton) is Skeleton3D:
				continue
			mesh = (gi as MeshInstance3D).mesh
			xfs.append(gi.global_transform)
		elif gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			mesh = mm.mesh
			var cnt := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			for k in cnt:
				xfs.append(gi.global_transform * mm.get_instance_transform(k))
		if mesh == null or xfs.is_empty():
			continue
		var fc := mesh.get_faces()
		var mat := gi.material_override
		var sh := ""
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
			sh = (mat as ShaderMaterial).shader.resource_path.get_file()
		if fc.is_empty() or fc.size() * xfs.size() > 900000:
			print("[zdump] 跳过 ", gi.get_path(), " ", fc.size(), " x ", xfs.size())
			continue
		var all := PackedVector3Array()
		for xf in xfs:
			all.append_array(xf * fc)
		f.store_pascal_string("%s|%s|%d" % [str(hub.get_path_to(gi)), sh, xfs.size()])
		f.store_32(all.size() / 3)
		f.store_buffer(all.to_byte_array())
		n += all.size() / 3
	f.close()
	print("[zdump] 三角形 ", n)
