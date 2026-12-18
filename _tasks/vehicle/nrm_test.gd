extends SceneTree
## VH-01 · 车网格的法线和三角面朝向对不对得上（Godot 正面 = 顺时针）
func _init() -> void:
	var ids: Array = (load("res://scripts/vehicle/vh_tune.gd") as GDScript).get_script_constant_map()["ORDER"]
	for id: String in ids + ["bamboo", "sword", "jet", "kite"]:      # 后四个是飞行器（只有机身，2026-12-17 VS-01）
		for q: String in (["body"] if not ids.has(id) else ["body", "wf", "wr"]):
			var a: Array = (load("res://assets/vehicle/%s_%s.res" % [id, q]) as ArrayMesh).surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var ok := 0
			var out := 0
			var mid := (load("res://assets/vehicle/%s_%s.res" % [id, q]) as ArrayMesh).get_aabb().get_center()
			for i in range(0, ix.size(), 3):
				var g := (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]])
				if g.dot(n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]) > 0.0:
					ok += 1
				if g.dot(v[ix[i]] - mid) > 0.0:
					out += 1
			print("PASS " if float(ok) > float(ix.size()) / 3.0 * 0.98 else "FAIL ", "%s_%s 法线同向 %d / %d，面朝外 %d" % [id, q, ok, ix.size() / 3, out])
	quit()
