extends SceneTree
## CL-01 · 行人减面：读 folk.py 存的 _tasks/city_life/_base/folk_in.bin，用引擎的 ImporterMesh.generate_lods 出近 / 远两档索引 → _tasks/city_life/_base/folk_lod.json
## 用法：godot --headless --path . -s res://_tasks/city_life/folk_lod.gd [-- rides]      rides = 减 rides.py 的车和飞机


func _initialize() -> void:
	var src := "rides" if OS.get_cmdline_user_args().has("rides") else "folk"
	var f := FileAccess.open("res://_tasks/city_life/_base/%s_in.bin" % src, FileAccess.READ)
	var head: Dictionary = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	var base := f.get_position()
	var out := {}
	for nm: String in head:
		var h: Array = head[nm]
		var n := int(h[1])
		f.seek(base + int(h[0]))
		var v := f.get_buffer(n * 12).to_vector3_array()
		var nr := f.get_buffer(n * 12).to_vector3_array()
		var uv := f.get_buffer(n * 8).to_vector2_array()
		var ix := f.get_buffer(int(h[2]) * 4).to_int32_array()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = nr
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_INDEX] = ix
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
		im.generate_lods(60.0, 60.0, [])
		var res := []
		var seen := []
		for want: int in (h[3] if src == "rides" else [3400, 1000]):
			var best := ix
			for k in im.get_surface_lod_count(0):
				var q := im.get_surface_lod_indices(0, k)
				if absi(q.size() / 3 - want) < absi(best.size() / 3 - want):
					best = q
			res.append(Array(best))
		for k in im.get_surface_lod_count(0):
			seen.append(im.get_surface_lod_indices(0, k).size() / 3)
		print("%-8s %d → %d / %d   可选 %s" % [nm, ix.size() / 3, (res[0] as Array).size() / 3, (res[1] as Array).size() / 3, seen])
		out[nm] = res
	var o := FileAccess.open("res://_tasks/city_life/_base/%s_lod.json" % src, FileAccess.WRITE)
	o.store_string(JSON.stringify(out))
	o.close()
	quit()
