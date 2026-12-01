extends SceneTree
## 神龙网格摸底：材质参数、贴图透明度、连通块（按共用顶点位置）各自的包围盒 / 顶点数 / 平均 UV
func _init() -> void:
	var ps: PackedScene = load("res://assets/fruit/shenlong.glb")
	var n := ps.instantiate()
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var m: Mesh = mi.mesh
	var mat := m.surface_get_material(0) as StandardMaterial3D
	print("mat cull=", mat.cull_mode, " tr=", mat.transparency, " albedo=", mat.albedo_color, " tex=", mat.albedo_texture, " emis=", mat.emission_enabled, " etex=", mat.emission_texture, " emul=", mat.emission_energy_multiplier, " ecol=", mat.emission, " normal=", mat.normal_enabled, " shading=", mat.shading_mode, " vcol=", mat.vertex_color_use_as_albedo)
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	print("verts=", v.size(), " tris=", idx.size() / 3, " has_col=", arr[Mesh.ARRAY_COLOR] != null, " has_tan=", arr[Mesh.ARRAY_TANGENT] != null, " uv2=", arr[Mesh.ARRAY_TEX_UV2] != null)
	# 贴图透明度
	var img: Image = (mat.albedo_texture as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	print("img ", img.get_size(), " fmt=", img.get_format(), " alpha=", img.detect_alpha())
	var lo := 0
	var tot := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			tot += 1
			if img.get_pixel(x, y).a < 0.5:
				lo += 1
	print("alpha<0.5 frac=", float(lo) / tot)
	# 连通块：按位置并查集
	var par := PackedInt32Array()
	par.resize(v.size())
	for i in v.size():
		par[i] = i
	var key := {}
	for i in v.size():
		var k := Vector3i((v[i] * 10.0).round())
		if key.has(k):
			_union(par, i, key[k])
		else:
			key[k] = i
	for t in range(0, idx.size(), 3):
		_union(par, idx[t], idx[t + 1])
		_union(par, idx[t], idx[t + 2])
	var comps := {}
	for i in v.size():
		var r := _find(par, i)
		if not comps.has(r):
			comps[r] = {"n": 0, "aabb": AABB(v[i], Vector3.ZERO), "uv": Vector2.ZERO}
		var c: Dictionary = comps[r]
		c["n"] += 1
		c["aabb"] = (c["aabb"] as AABB).expand(v[i])
		c["uv"] += uv[i]
	var ks := comps.keys()
	ks.sort_custom(func(a, b): return comps[a]["n"] > comps[b]["n"])
	for r in ks:
		var c: Dictionary = comps[r]
		print("comp root=", r, " n=", c["n"], " aabb=", c["aabb"], " uv=", c["uv"] / float(c["n"]))
	# 最前端（头尖）
	var mx := -1e9
	var mi_i := 0
	for i in v.size():
		if v[i].x > mx:
			mx = v[i].x
			mi_i = i
	print("snout tip ", v[mi_i])
	n.free()
	quit()

func _find(p: PackedInt32Array, i: int) -> int:
	while p[i] != i:
		p[i] = p[p[i]]
		i = p[i]
	return i

func _union(p: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(p, a)
	var rb := _find(p, b)
	if ra != rb:
		p[ra] = rb
