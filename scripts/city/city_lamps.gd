extends MultiMeshInstance3D
## 涩谷夜里路灯照在地上的光（2026-12-16，负责人：蓝调以后「不是夜晚的那种感觉，大面积的亮色块，氛围不对」）。
## 底色压暗以后，街面的明暗靠这些一团一团的暖光撑起来。城里、分区、海边的路灯收在一张 MultiMesh 里，一次画完；
## 灯杆被打掉 / 场景复原时跟着灭 / 亮。只有表现，不影响玩法。故意不写 class_name。

const SH := preload("res://shaders/city/city_lamp_pool.gdshader")
const R_CITY := 8.5
const R_EXT := 6.5
const R_COAST := 10.0
const SLICE_US := 6000
const R_MACHI := {"streetlamp": 6.5, "roadlamp": 8.5, "shop": 5.0, "lantern_string": 0.0}

var level: Node3D
var mat: ShaderMaterial
var _props: Node
var _alive := PackedByteArray()
var _city: Array[Transform3D] = []
var _tree: SceneTree      # 给了就分帧算
var _due := 0


## 两千多处光斑要查一万多次地面高度，手机上一口气算完停半秒。建场时先分帧算好（city_view.gd），接入那一帧直接挂。
func ahead(lv: Node3D, tree: SceneTree) -> void:
	_tree = tree
	_due = Time.get_ticks_usec() + SLICE_US
	await setup(lv)
	_tree = null


# 算到点了就让一帧。退图时视图已经离树，调用方会放掉这个节点
func _breathe() -> void:
	if _tree != null and Time.get_ticks_usec() > _due:
		await _tree.process_frame
		_due = Time.get_ticks_usec() + SLICE_US


## 已经分帧算好的不再算第二遍
func setup(lv: Node3D) -> void:
	if multimesh != null and level == lv:
		return
	level = lv
	name = "CityLamps"
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	mat.set_shader_parameter("far", 160.0 if bool(lv.get("mobile")) else 700.0)
	var xs: Array[Transform3D] = []
	_props = (lv.get("world") as Object).get("props")
	var kd: Dictionary = (_props.get("_kinds") as Dictionary).get("lamp", {}) if _props != null else {}
	if not kd.is_empty():
		var mm: MultiMesh = kd["mm"]
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			_city.append(_pool(t * Vector3(0.0, 0.0, 1.9), R_CITY))
			if _tree != null and i % 32 == 31:
				await _breathe()
				if not is_instance_valid(level):
					return
		_alive = (kd["alive"] as PackedByteArray).duplicate()
		xs.append_array(_city)
	var ext: Variant = lv.get("ext")
	var kit: Variant = (ext as Object).get("kit") if ext != null else null
	if kit != null:
		for p: Vector3 in (kit as Object).get("lamps"):
			xs.append(_pool(p, R_EXT))
	if _tree != null:
		await _breathe()
		if not is_instance_valid(level):
			return
	var coast: Variant = lv.get("coast_view")
	var proto: Variant = ((coast as Object).get("protos") as Dictionary).get("lamp") if coast != null else null
	if proto != null:
		for ch: Node in (coast as Node).get_children():
			if ch is MultiMeshInstance3D and (ch as MultiMeshInstance3D).multimesh != null and (ch as MultiMeshInstance3D).multimesh.mesh == proto:
				var cm := (ch as MultiMeshInstance3D).multimesh
				var head := _head(cm.mesh)
				for i in cm.instance_count:
					xs.append(_pool((ch as Node3D).transform * (cm.get_instance_transform(i) * head), R_COAST))
				if _tree != null:
					await _breathe()
					if not is_instance_valid(level):
						return
	var mc: Variant = lv.get("machi")      # MC-01 樱丘街区：路灯、门灯、店面照到门前的光
	if mc != null:
		for l: Array in ((mc as Object).get("head") as Dictionary).get("lamps", []):
			var r: float = R_MACHI.get(str(l[0]), 3.4)
			var p := Vector3(float(l[1]), float(l[2]), float(l[3]))
			if r <= 0.0 or p.y - _h(p.x, p.z) > 9.0:
				continue
			var t := _pool(p, r)
			xs.append(t if t.basis.y.normalized().y > 0.94 else _pool(p, r * 0.4))      # 贴着挡墙的缩小，不然光斑斜着插进墙里
			if _tree != null and xs.size() % 32 == 31:
				await _breathe()
				if not is_instance_valid(level):
					return
	var up: Variant = lv.get("up")      # CU-01 新场地（海湾新城、工地、沙排）：灯头正下方的平地上
	var us: Variant = (up as Object).get("sites") if up != null else null
	if us != null:
		for l: Array in (us as Object).call("lamp_list"):
			var hp: Vector3 = l[0]
			var gy := float(l[1])
			if hp.y - gy > 0.5 and hp.y - gy < 12.0:
				xs.append(Transform3D(Basis(Vector3(R_MACHI["streetlamp"] * 0.5, 0.0, 0.0), Vector3.UP, Vector3(0.0, 0.0, R_MACHI["streetlamp"] * 0.5)), Vector3(hp.x, gy + 0.10, hp.z)))
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = pm
	m.instance_count = xs.size()
	for i in xs.size():
		m.set_instance_transform(i, xs[i])
	multimesh = m
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print("[city-lamps] 路灯光 %d 处（城里 %d）" % [xs.size(), _city.size()])


## 灯头 p 正下方的一片：按四个方向的地面高度摆斜
func _pool(p: Vector3, r: float) -> Transform3D:
	var s := r * 0.5
	var hx0 := _h(p.x - s, p.z)
	var hx1 := _h(p.x + s, p.z)
	var hz0 := _h(p.x, p.z - s)
	var hz1 := _h(p.x, p.z + s)
	var ax := Vector3(2.0 * s, hx1 - hx0, 0.0).normalized()
	var az := Vector3(0.0, hz1 - hz0, 2.0 * s).normalized()
	var up := az.cross(ax).normalized()
	var y := maxf(_h(p.x, p.z), (hx0 + hx1 + hz0 + hz1) * 0.25) + 0.10
	return Transform3D(Basis(ax * r, up, az * r), Vector3(p.x, y, p.z))


func _h(x: float, z: float) -> float:
	return float((level.get("data") as Object).call("height", x, z))


## 灯头在哪：自发光的那几个顶点的中点（没有就取最高处）
static func _head(m: Mesh) -> Vector3:
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cs: Variant = arr[Mesh.ARRAY_COLOR]
	var sum := Vector3.ZERO
	var n := 0
	if cs is PackedColorArray:
		for i in vs.size():
			if (cs as PackedColorArray)[i].a < 0.9:
				sum += vs[i]
				n += 1
	return sum / float(n) if n > 0 else m.get_aabb().get_center()


## city_mood 每次写颜色时调：入夜几成 + 被打掉的灯灭掉
func set_night(n: float) -> void:
	mat.set_shader_parameter("lum", smoothstep(0.40, 0.95, n))


func _process(_dt: float) -> void:
	if _props == null or _city.is_empty() or Engine.get_process_frames() % 20 != 0:
		return
	var now: PackedByteArray = ((_props.get("_kinds") as Dictionary)["lamp"] as Dictionary)["alive"]
	if now == _alive:
		return
	for i in _city.size():
		if now[i] != _alive[i]:
			multimesh.set_instance_transform(i, _city[i] if now[i] == 1 else Transform3D(Basis().scaled(Vector3.ZERO), _city[i].origin))
	_alive = now.duplicate()
