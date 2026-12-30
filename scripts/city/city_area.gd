extends RefCounted
## PF-182 手机档：街区和海岸的表面着色器按地块拆开。故意不写 class_name。
## 浜町的巷道、潮见岛山道、乐园铺装这些段落各只管一小块地，写在同一份着色器里，不经过它们的地方也要多花几到十几毫秒
## （黑鲨 4S 樱丘街 34 → 20 ms，画面一样）。建好场以后按每块网格的范围，换成只带那几段的一份。
## 桌面拿到的是原着色器，split() 什么也不做。

const CityLite := preload("res://scripts/city/city_lite.gd")

# 每段代码管哪些地：Rect2(x, z, 宽, 深)。和着色器里的范围判断对应，改了那边要跟着改
const LAND := {
	"MC_ISLE": [Rect2(1340.0, -650.0, 580.0, 900.0)],
	"CO_HAMA": [Rect2(-766.0, 956.0, 1532.0, 242.0)],
	"CO_MEADOW": [Rect2(-946.0, 969.0, 222.0, 110.0), Rect2(724.0, 969.0, 222.0, 110.0), Rect2(-1156.0, 967.0, 220.0, 77.0)],
	"CO_PATH": [Rect2(-605.0, 1465.0, 166.0, 166.0)],
	"CO_QUAY": [Rect2(1056.0, -923.0, 15.0, 1846.0)],
}
# 外圈三个街区，一份只管一个。网格整块落在里面才用
const WARDS := [Rect2(-850.0, -850.0, 260.0, 260.0), Rect2(590.0, -730.0, 260.0, 260.0), Rect2(-850.0, 470.0, 260.0, 260.0)]


## 换材质参数：原材质和拆出来的几份一起写
static func put(mat: ShaderMaterial, key: StringName, value: Variant) -> void:
	mat.set_shader_parameter(key, value)
	for kin: ShaderMaterial in mat.get_meta("kin", []):
		kin.set_shader_parameter(key, value)


## 大面和小件分两遍画（CityLite.PAIRS）。材质的贴图都给完再调；桌面上什么也不做
static func two_pass(mat: ShaderMaterial) -> void:
	var two := CityLite.pair(mat.shader)
	if two.is_empty():
		return
	mat.shader = two[0]
	var cut := mat.duplicate() as ShaderMaterial
	cut.shader = two[1]
	CityLite.join(mat)
	CityLite.join(cut)
	mat.next_pass = cut
	mat.set_meta("kin", (mat.get_meta("kin", []) as Array) + [cut])


## 换过着色器的材质，按「普通网格 / 实例」各在镜头前画一个小点，把程序编好。清单录的是旧源码，不先画会在第一次飞过去时卡
## 要在黑幕盖严以后调，后面由 PkGl.settle 等编完。小点挂在镜头上，黑幕里城市停画也照样画得到
static func warm(root: Node3D) -> void:
	var camera := root.get_viewport().get_camera_3d()
	if camera == null or not CityLite.split_on():
		return
	var kinds := {}
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var mat := g.material_override as ShaderMaterial
		if mat == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() == 1:
			mat = (g as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
		if mat != null and mat.shader != null and mat.shader.has_meta("lite_of"):
			kinds[[mat.shader, g is MultiMeshInstance3D, g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]] = mat
	var dot := QuadMesh.new()
	dot.size = Vector2(0.012, 0.012)
	var panel := Node3D.new()
	camera.add_child(panel)
	panel.position = Vector3(-0.5, 0.0, -3.0)
	for key: Array in kinds:
		var one: GeometryInstance3D
		if key[1]:
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = dot
			batch.instance_count = 1
			batch.set_instance_transform(0, Transform3D.IDENTITY)
			one = MultiMeshInstance3D.new()
			(one as MultiMeshInstance3D).multimesh = batch
		else:
			one = MeshInstance3D.new()
			(one as MeshInstance3D).mesh = dot
		one.material_override = kinds[key]
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		one.position.x = 0.02 * panel.get_child_count()
		panel.add_child(one)
	for i in 3:
		await RenderingServer.frame_post_draw
	if is_instance_valid(panel):
		panel.queue_free()


## root 下面用街区表面的网格各换成合适的一份，返回换了几个
static func split(root: Node) -> int:
	if not CityLite.split_on():
		return 0
	var made := {}
	var n := 0
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var mat := g.material_override as ShaderMaterial
		if mat == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() == 1:
			mat = (g as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
		if mat == null or mat.shader == null or not mat.shader.has_meta("lite_of"):
			continue
		var file := CityLite.file_of(mat.shader)
		if not CityLite.SURF.has(file) or (CityLite.SURF[file] as Array).is_empty() and file != "ce_surf.gdshader":
			continue
		var box := g.global_transform * g.get_aabb()
		var parts := _parts(file, Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
		if parts == CityLite.SURF[file]:
			continue
		var key := [mat, ",".join(parts)]
		if not made.has(key):
			made[key] = _kin(mat, parts)
		g.material_override = made[key]
		n += 1
	print("[city] 街区着色器按地块拆开：换了 %d 块，%d 份" % [n, made.size()])
	return n


static func _parts(file: String, area: Rect2) -> Array:
	var out: Array = []
	if file == "ce_surf.gdshader":
		for i in WARDS.size():
			if (WARDS[i] as Rect2).encloses(area):
				out.append("CE_WARD %d" % i)
		return out
	for part: String in CityLite.SURF[file]:
		if (LAND[part] as Array).any(func(r: Rect2) -> bool: return r.intersects(area, true)):
			out.append(part)
	return out


static func _kin(mat: ShaderMaterial, parts: Array) -> ShaderMaterial:
	var out := mat.duplicate() as ShaderMaterial
	out.remove_meta("kin")
	out.shader = CityLite.pick(load(str(mat.shader.get_meta("lite_of"))) as Shader, parts)
	CityLite.join(out)
	mat.set_meta("kin", (mat.get_meta("kin", []) as Array) + [out])
	return out
