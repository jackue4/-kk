extends SceneTree
## 神龙网格预处理（一次性工具，结果进包）：assets/fruit/shenlong.glb → 两份 ArrayMesh
##   assets/fruit/shenlong_bend.res         龙身（鞍 / 鞍架 / 两侧鞍扣已去掉，飘带保留）
##   assets/fruit/shenlong_bend_saddle.res  只有鞍那几块（set_saddle(true) 时另挂一个网格）
## 顶点改写成脊线坐标（dragon_bend 着色器读）：
##   VERTEX  = (s, 侧向, 向上)：s = 0 头尖 … 1 尾尖；侧向 / 向上按全长归一（着色器乘 length_m）
##   NORMAL  = 同一坐标系里的法线（前 / 侧 / 上）
##   TANGENT = 法线磨平后的方向（描边往外撑用，同位置的顶点取平均，壳不裂）
##   UV      = 原贴图坐标；UV2.x = 飘带（着色器里随风抖）
## 模型原始朝向：头在 +X、上方 = −Z、侧向 = Y（单位约厘米）。
## 跑法：Godot --headless --path . -s res://_tasks/fruit/bake_dragon.gd
const SRC := "res://assets/fruit/shenlong.glb"
const OUT := "res://assets/fruit/shenlong_bend.res"
const OUT_SADDLE := "res://assets/fruit/shenlong_bend_saddle.res"

func _init() -> void:
	var ps: PackedScene = load(SRC)
	var n := ps.instantiate()
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var m: Mesh = mi.mesh
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var aabb := m.get_aabb()
	var x_head := aabb.position.x + aabb.size.x
	var x_tail := aabb.position.x
	var L := x_head - x_tail

	# 连通块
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
			comps[r] = {"n": 0, "aabb": AABB(v[i], Vector3.ZERO)}
		comps[r]["n"] += 1
		comps[r]["aabb"] = (comps[r]["aabb"] as AABB).expand(v[i])
	var body_r := -1
	var ribbon_r := -1
	var saddle := {}
	for r in comps:
		var c: Dictionary = comps[r]
		var b: AABB = c["aabb"]
		if body_r < 0 or c["n"] > comps[body_r]["n"]:
			body_r = r
		if b.size.y > 300.0:
			ribbon_r = r
	for r in comps:
		var b: AABB = comps[r]["aabb"]
		if r == body_r or r == ribbon_r:
			continue
		# 鞍：中段背上的几块（鞍架 / 鞍座 / 两侧鞍扣），x 都落在 −210 … −85
		if b.position.x > -212.0 and b.position.x + b.size.x < -85.0:
			saddle[r] = true
			print("saddle comp ", r, " n=", comps[r]["n"], " ", b)
	# 龙身中轴的高度：中段每一片的上下中点取平均
	var z_sum := 0.0
	var z_n := 0
	for sx in range(-450, 100, 25):
		var lo := 1e9
		var hi := -1e9
		for i in v.size():
			if _find(par, i) != body_r:
				continue
			if v[i].x >= sx and v[i].x < sx + 25:
				lo = minf(lo, v[i].z)
				hi = maxf(hi, v[i].z)
		if hi > lo:
			z_sum += (lo + hi) * 0.5
			z_n += 1
	var z0 := z_sum / maxf(z_n, 1)
	print("L=", L, " x_head=", x_head, " z0=", z0)

	# 法线磨平
	var acc := {}
	for i in v.size():
		var k := Vector3i((v[i] * 10.0).round())
		acc[k] = (acc.get(k, Vector3.ZERO) as Vector3) + nr[i]

	var out_main := _build(v, nr, uv, idx, par, saddle, false, x_head, L, z0, acc, ribbon_r)
	var out_sad := _build(v, nr, uv, idx, par, saddle, true, x_head, L, z0, acc, ribbon_r)
	out_main.surface_set_material(0, null)
	print("main verts=", out_main.surface_get_array_len(0), " saddle verts=", out_sad.surface_get_array_len(0))
	print(ResourceSaver.save(out_main, OUT, ResourceSaver.FLAG_COMPRESS))
	print(ResourceSaver.save(out_sad, OUT_SADDLE, ResourceSaver.FLAG_COMPRESS))
	# 嘴：头尖往后一点、往下一点（脊线坐标）
	var tip := Vector3(-1e9, 0, 0)
	for i in v.size():
		if v[i].x > tip.x:
			tip = v[i]
	print("snout s=0 up=", (z0 - tip.z) / L, " lat=", tip.y / L)
	# 头部（s < 0.12）的上下范围
	var hlo := 1e9
	var hhi := -1e9
	for i in v.size():
		if (x_head - v[i].x) / L < 0.12 and _find(par, i) != ribbon_r:
			hlo = minf(hlo, (z0 - v[i].z) / L)
			hhi = maxf(hhi, (z0 - v[i].z) / L)
	print("head up range ", hlo, " .. ", hhi)
	n.free()
	quit()


func _build(v: PackedVector3Array, nr: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array,
		par: PackedInt32Array, saddle: Dictionary, want_saddle: bool, x_head: float, L: float, z0: float, acc: Dictionary, ribbon_r: int) -> ArrayMesh:
	var remap := {}
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ot := PackedFloat32Array()
	var ouv := PackedVector2Array()
	var ouv2 := PackedVector2Array()
	var oi := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var r := _find(par, idx[t])
		if saddle.has(r) != want_saddle:
			continue
		for j in 3:
			var i := idx[t + j]
			if not remap.has(i):
				remap[i] = ov.size()
				var p := v[i]
				ov.append(Vector3((x_head - p.x) / L, p.y / L, (z0 - p.z) / L))
				var q := nr[i]
				on.append(Vector3(q.x, q.y, -q.z).normalized())
				var sm: Vector3 = acc[Vector3i((p * 10.0).round())]
				sm = Vector3(sm.x, sm.y, -sm.z).normalized() if sm.length_squared() > 1e-8 else Vector3(q.x, q.y, -q.z).normalized()
				ot.append_array([sm.x, sm.y, sm.z, 1.0])
				ouv.append(uv[i])
				ouv2.append(Vector2(1.0 if _find(par, i) == ribbon_r else 0.0, 0.0))
			oi.append(remap[i])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = ov
	a[Mesh.ARRAY_NORMAL] = on
	a[Mesh.ARRAY_TANGENT] = ot
	a[Mesh.ARRAY_TEX_UV] = ouv
	a[Mesh.ARRAY_TEX_UV2] = ouv2
	a[Mesh.ARRAY_INDEX] = oi
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return am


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
