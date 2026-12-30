extends Node3D
## 涩谷外圈分区（CE-01）· 视觉节点：世界建好后由 city_level 挂（默认开，`-- --city-districts=off` 关）；进图黑幕里分帧建（ce_kit.step）。把 ce_patch 补好的数据画出来：
## 神宫参道（ce_shrine）、竹下通（ce_take）、道玄坂（ce_dogen）、三个异象口袋（ce_pocket）、远景地标（ce_far）、异象口袋染色（ce_mood）。
## 重铺区里原来的地面网格按三角形去掉（它是烘好的、不跟着改过的地形走，会从新地面里戳出来）。
## 另外给调试用：`teleport(id)` 把人传到某个分区的调试点（city_test 里按数字键 1~6）。故意不写 class_name。

const Zones := preload("res://scripts/city_ext/ce_zones.gd")
const Kit := preload("res://scripts/city_ext/ce_kit.gd")
# 这几份只有现拼网格才用。联机房手机档用离线烘好的网格，不预载就不用在进房时编它们。
const RENDER := {"shrine": "res://scripts/city_ext/ce_shrine.gd", "street": "res://scripts/city_ext/ce_take.gd", "slope": "res://scripts/city_ext/ce_dogen.gd"}
const HOUSE := "res://scripts/city_ext/ce_house.gd"
const POCKET := "res://scripts/city_ext/ce_pocket.gd"
const Far := preload("res://scripts/city_ext/ce_far.gd")
const Mood := preload("res://scripts/city_ext/ce_mood.gd")
const M := preload("res://scripts/city_ext/ce_mesh.gd")
const CityBaked := preload("res://scripts/city/city_baked.gd")

var level: Node3D
var kit: RefCounted
var far: Node3D
var mood: Node
var build_ms := 0.0
var stats := {}


func _exit_tree() -> void:
	if kit != null:
		kit.call("drop_tex")


func setup(lv: Node3D, sliced := false) -> void:
	level = lv
	name = "CityExt"
	var t0 := Time.get_ticks_usec()
	var d: RefCounted = lv.get("data")
	var report: Dictionary = (d.get("meta") as Dictionary).get("ce", {})
	var infos: Dictionary = report.get("districts", {})
	kit = Kit.new(bool(lv.get("mobile")), func(x: float, z: float) -> float: return float(d.call("height", x, z)))
	kit.get("distance_mesh").open(lv)
	var coast: Object=lv.get("coast")
	kit.set("bay",coast!=null and coast.get("harbor")!=null)
	kit.set("canopy",bool(kit.get("bay")) and lv.get("machi")!=null and preload("res://scripts/city_life/cl_life.gd").enabled())
	if sliced:
		kit.set("st", get_tree())
		kit.set("slice_ms", maxf(kit.get("slice_ms"), CityBaked.slice_us(lv) / 1000.0))
		await get_tree().process_frame
	await kit.call("load_tex")
	# PF-182：联机房手机档的分区网格是定死的，离线烘好直接取。摆放、材质、远档都和现拼的一样；对不上就现拼。
	var ready: RefCounted = lv.get("baked_mesh")
	if ready != null and not ready.call("fits", kit):
		ready = null
	var cut := 0
	if ready != null:
		var cuts: Dictionary = ready.get("head")["cuts"]["ce"]
		var done := {}
		cut = await CityBaked.cut_ground(lv.get("world"), cuts, kit.step.bind("挖原地面"), done)
		if done.size() < cuts.size():
			cut += await _cut_ground(lv.get("world"), done)
		for row: Array in ready.get("head")["rows"]["ce"]:
			_ready_node(self, ready, row)
			await kit.call("step", str(row[0]))
		kit.set("lamps", ready.get("head")["lamps"])
	else:
		cut = await _cut_ground(lv.get("world"))
		var _house := load(HOUSE)      # ce_kit 里每个街块都 load 它，这里拿着引用免得重编
		var pocket := load(POCKET) as GDScript
		for z: Dictionary in Zones.DISTRICTS:
			await (load(RENDER[str(z["kind"])]) as GDScript).call("build", self, kit, z, infos.get(z["id"], {}))
			await kit.call("step", str(z["name"]) + "小件")
		for p: Dictionary in Zones.POCKETS:
			pocket.call("build", self, kit, p)
			await kit.call("step", str(p["name"]))
	kit.get("distance_mesh").close()
	far = Far.new()
	add_child(far)
	far.call("setup", lv, kit, d, ready)
	if ready != null:
		for row: Array in ready.get("head")["rows"]["far"]:
			_ready_node(far, ready, row)
	mood = Mood.new()
	add_child(mood)
	mood.call("setup", lv)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if sliced:
		await _warm()
	_count()
	print("[city-ext] 视觉节点建好：%.0f ms（最长一段 %s %.0f ms），网格节点 %d，顶点 %d，三角形 %d（原地面去掉 %d）" % [build_ms, str(kit.get("worst_name")), float(kit.get("worst_ms")), int(stats["meshes"]), int(stats["verts"]), int(stats["tris"]), cut])


## 现成网格 → 节点，同 ce_kit.node。row = [名, 发光倍数, 投影, 看得见多远]
func _ready_node(root: Node3D, store: RefCounted, row: Array) -> void:
	var mi := MeshInstance3D.new()
	mi.name = row[0]
	mi.mesh = store.call("mesh", row[0], kit.call("mat", row[1]))
	mi.cast_shadow = row[2]
	mi.visibility_range_end = row[3]
	root.add_child(mi)


## 黑幕里在镜头前画一帧小样本，把分区材质的着色器编掉，免得第一次看到分区时卡一下
func _warm() -> void:
	if not is_inside_tree():      # 建到一半退了图
		return
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or DisplayServer.get_name() == "headless":
		return
	var g := M.new()
	g.prism(Vector3.ZERO, 4, 0.02, 0.02, 0.04, M.FLAT, Color.GRAY, Color.GRAY)
	var mi: MeshInstance3D = kit.call("node", self, g, "CeWarm", 1.0)
	mi.global_position = c3.global_position - c3.global_basis.z * 4.0
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(mi):
		remove_child(mi)
		mi.queue_free()


## 原地面网格：三角形三个顶点都在重铺区里的去掉。只换原件，循环世界的邻格复制体留着旧地面（远看一片路面，不会露洞）
func _cut_ground(world: Node, done := {}) -> int:
	var dropped := 0
	if world == null:
		return 0
	for ch in world.get_children():
		if not (ch is MeshInstance3D) or not str(ch.name).begins_with("G") or done.has(str(ch.name)):
			continue
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		var bounds := mi.transform * mi.mesh.get_aabb()
		var tile := Rect2(bounds.position.x,bounds.position.z,bounds.size.x,bounds.size.z)
		var hit: Array[Rect2] = []
		for z: Dictionary in Zones.DISTRICTS:
			if Zones.site(z).intersects(tile):
				hit.append(Zones.site(z).grow(0.1))
		if hit.is_empty():
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var inside := PackedByteArray()
		inside.resize(pos.size())
		for i in pos.size():
			for r: Rect2 in hit:
				if r.has_point(Vector2(pos[i].x + mi.position.x, pos[i].z + mi.position.z)):
					inside[i] = 1
		var keep := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			if inside[idx[i]] + inside[idx[i + 1]] + inside[idx[i + 2]] == 3:
				dropped += 1
			else:
				keep.append(idx[i])
				keep.append(idx[i + 1])
				keep.append(idx[i + 2])
		if keep.is_empty():
			mi.visible = false
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(0, mi.mesh.surface_get_material(0))
		mi.mesh = am
		await kit.call("step", "挖原地面")
	return dropped


func _count() -> void:
	var meshes := 0
	var verts := 0
	var tris := 0
	for ch in get_children():
		if ch is MeshInstance3D:
			meshes += 1
			var m := (ch as MeshInstance3D).mesh as ArrayMesh
			if m != null and m.get_surface_count() > 0:
				verts += m.surface_get_array_len(0)
				tris += m.surface_get_array_index_len(0) / 3
	stats = {"meshes": meshes, "verts": verts, "tris": tris}


## 把人传到分区调试点（地面高 + 0.6 米；朝向 yaw）；返回是否传了
func teleport(id: String) -> bool:
	for t: Dictionary in Zones.teleports():
		if str(t["id"]) == id:
			var y: float = float((level.get("world") as Object).call("floor_at", float(t["x"]), float(t["z"])))
			var pl: Variant = level.get("player")
			if pl == null:
				return false
			(pl as Node3D).global_position = Vector3(float(t["x"]), y + 0.6, float(t["z"]))
			if (pl as Object).has_method("face_now"):
				(pl as Object).call("face_now", float(t["yaw"]))
			var cam: Variant = level.get("cam")
			if cam != null and (cam as Object).has_method("snap"):
				(cam as Object).call("snap", float(t["yaw"]), float((cam as Object).get("pitch")), float((cam as Object).get("zoom")))
			return true
	return false
