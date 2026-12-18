extends SceneTree
## VH-01 · _base/cars.bin（bake_lib.py 从 miniw_assets 烘的）→ assets/vehicle/<名>_{body,wf,wr}.res
##   python _tasks/vehicle/bake_lib.py 然后 Godot --headless --path . -s res://_tasks/vehicle/bake_cars.gd
## 轮子以轮心为原点、外侧朝 +x（右边的轮子 = 左边的转 180 度）。
## 2026-12-17 VS-01：飞行器只有一件机身（<名>_body.res）；三角多的（南瓜车、几台飞行器）顺手生成 LOD，远处别人开的车省点面。

func _init() -> void:
	var f := FileAccess.open("res://_tasks/vehicle/_base/cars.bin", FileAccess.READ)
	var ln := f.get_32()
	var head: Dictionary = JSON.parse_string(f.get_buffer(ln).get_string_from_utf8())
	var base := 4 + ln
	for nm: String in head:
		var parts: Array = (head[nm] as Dictionary)["parts"]
		for g in parts.size():
			var o := base + int(parts[g][0])
			var nv := int(parts[g][1])
			var ni := int(parts[g][2])
			var a: Array = []
			a.resize(Mesh.ARRAY_MAX)
			f.seek(o)
			a[Mesh.ARRAY_VERTEX] = f.get_buffer(nv * 12).to_vector3_array()
			a[Mesh.ARRAY_NORMAL] = f.get_buffer(nv * 12).to_vector3_array()
			a[Mesh.ARRAY_TEX_UV] = f.get_buffer(nv * 8).to_vector2_array()
			a[Mesh.ARRAY_INDEX] = f.get_buffer(ni * 4).to_int32_array()      # 面朝向、法线对不对：nrm_test.gd
			var m := ArrayMesh.new()
			if ni / 3 > 4000:
				var im := ImporterMesh.new()
				im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
				im.generate_lods(25.0, 60.0, [])
				m = im.get_mesh()
			else:
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			var path := "res://assets/vehicle/%s_%s.res" % [nm, ["body", "wf", "wr"][g]]
			print(path, " ", nv, " 顶点 ", ni / 3, " 三角 ", m.get_aabb(), " 存盘 ", ResourceSaver.save(m, path, ResourceSaver.FLAG_COMPRESS))
	quit()
