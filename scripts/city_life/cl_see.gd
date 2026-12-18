extends Node3D
## 涩谷城市生活（CL-02）· 网点半透明：行人、车、街上的小件和树挡在镜头和主角之间，或者和主角叠在一起时，变成一片看得穿的小圆点，
## 主角一直看得清。人和车整个变（画到单独一份「看穿版」里），固定的小件、树只变挡住的那一块。房子、站台、高架、列车归 cl_wall.gd（CL-03）。
## 平时的材质不带 discard，不挡的时候不多花。每帧最后算（process_priority），别人画完才收尾。故意不写 class_name。

const Wall := preload("res://scripts/city_life/cl_wall.gd")
const CHEST := 0.95
const CAP := 5

var life: Node3D
var level: Node3D
var ok := false                    # 镜头在主角身边（演出、远景不管）
var cam := Vector3(0, -1.0e4, 0)
var feet := Vector3(0, -1.0e4, 0)
var chest := Vector3(0, -1.0e4, 0)
var reach := 0.0
var warm := 6                      # 进图头几帧把看穿版画一遍（缩成 0），网页上编译着色器的那一顿放在进图里
var hits := 0                      # 这一帧有几个变网点（自检用）
var _hit := 0
var _kinds := {}                   # 车型 → [MultiMesh, 节点, 个数]
var _mat: ShaderMaterial
var _trees: Array[ShaderMaterial] = []
var _next := 0
var _swap: Array = []              # 换上看穿版的小件
var _parked: MultiMeshInstance3D
var _park_at: Array = []
var _tick := 0
var wall: Node3D                   # 房子那一摊（cl_wall.gd）


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	name = "See"
	process_priority = 100
	wall = Wall.new()
	add_child(wall)
	wall.call("setup", l)
	_mat = l.get("mat_car_see")
	var co: Object = l.get("coast_view")
	for nm: String in ["mat_tree", "mat_city_tree"]:
		if co != null and co.get(nm) is ShaderMaterial:
			_trees.append(co.get(nm))


## 车型登记（同一个网格各处共用一份）
func add_car(nm: String, mesh: Mesh) -> void:
	if _kinds.has(nm):
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = CAP
	for i in CAP:
		mm.set_instance_color(i, Color.WHITE)
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if bool(life.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visible = false
	add_child(mi)
	_kinds[nm] = [mm, mi, 0]


## 停着的那一片车（一个 MultiMesh）：离得近、挡着了才整份换材质，按像素变
func set_parked(mi: MultiMeshInstance3D, st: Array) -> void:
	_parked = mi
	_park_at = st


# ---------- 挡没挡住 ----------

## 站着的人 / 动物：脚在 p、高 h
func man(p: Vector3, h: float) -> bool:
	if not ok:
		return false
	var dx := p.x - chest.x
	var dz := p.z - chest.z
	var d2 := dx * dx + dz * dz
	if d2 > reach * reach:
		return false
	if d2 < 0.62 and absf(p.y - feet.y) < 1.4:
		return true
	var sx := chest.x - cam.x
	var sz := chest.z - cam.z
	var n2 := sx * sx + sz * sz
	if n2 < 0.09:
		return false
	var ex := p.x - cam.x
	var ez := p.z - cam.z
	var t := (ex * sx + ez * sz) / n2
	if t > 1.0 or t * sqrt(n2) < -0.45:
		return false
	t = maxf(t, 0.0)
	if absf(ex * sz - ez * sx) > (0.30 + 0.42 * t) * sqrt(n2):
		return false
	var y := lerpf(cam.y, chest.y, t)
	return y > p.y - 0.3 - 0.6 * t and y < p.y + h + 0.25 + 0.5 * t


## 车：xf 原点在车底中间、+z 车头，半长 hl、半宽 hw、高 h
func box(xf: Transform3D, hl: float, hw := 0.95, h := 1.5) -> bool:
	if not ok:
		return false
	var v := chest - xf.origin
	var r := reach + hl
	if v.length_squared() > r * r:
		return false
	var b := v * xf.basis
	if absf(b.x) < hw + 0.35 and absf(b.z) < hl + 0.35 and b.y > -0.3 and b.y < h + 0.7:
		return true
	var a := (cam - xf.origin) * xf.basis
	var d := b - a
	var t0 := 0.0
	var t1 := 0.97
	var lo := Vector3(-hw - 0.28, -0.1, -hl - 0.28)
	var hi := Vector3(hw + 0.28, h + 0.35, hl + 0.28)
	for q in 3:
		if absf(d[q]) < 1.0e-4:
			if a[q] < lo[q] or a[q] > hi[q]:
				return false
			continue
		var u := (lo[q] - a[q]) / d[q]
		var w := (hi[q] - a[q]) / d[q]
		t0 = maxf(t0, minf(u, w))
		t1 = minf(t1, maxf(u, w))
	return t0 < t1


static func ease(k: float, on: bool, dt: float) -> float:
	return move_toward(k, 1.0 if on else 0.0, dt * (7.0 if on else 4.0))


## 这辆车这一帧画成网点的；放不下了返回 false，照常画
func car(nm: String, xf: Transform3D, uv: Vector2, paint: Vector2, k: float) -> bool:
	var e: Array = _kinds[nm]
	if int(e[2]) >= CAP:
		return false
	(e[0] as MultiMesh).set_instance_transform(int(e[2]), xf)
	(e[0] as MultiMesh).set_instance_custom_data(int(e[2]), Color(uv.x + 2.0 * floorf(k * 20.0 + 0.5), uv.y, paint.x, paint.y))
	e[2] = int(e[2]) + 1
	_hit += 1
	return true


func note() -> void:
	_hit += 1


# ---------- 每帧收尾 ----------

func _process(dt: float) -> void:
	_tick += 1
	var c3 := get_viewport().get_camera_3d()
	var pl: Node3D = level.get("player")
	ok = c3 != null and pl != null and is_instance_valid(pl) and pl.visible
	if c3 == null:
		return
	cam = c3.global_position
	if ok:
		feet = pl.global_position
		chest = feet + Vector3(0, CHEST, 0)
		reach = cam.distance_to(chest) + 0.8
		ok = reach < 24.0
	wall.call("tick", ok, cam, chest, dt)
	var big := AABB(cam - Vector3(60, 60, 60), Vector3(120, 120, 120))
	for nm: String in _kinds:
		var e: Array = _kinds[nm]
		var n := int(e[2])
		var mm: MultiMesh = e[0]
		var mi: MultiMeshInstance3D = e[1]
		if warm > 0 and n == 0:
			mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), cam - c3.global_basis.z * 5.0))
			n = 1
		mm.visible_instance_count = n
		mi.visible = n > 0
		if n > 0:
			mi.custom_aabb = big
		e[2] = 0
	if warm > 0:
		warm -= 1
	var p := Vector4(chest.x, chest.y, chest.z, 1.0 if ok else 0.0)
	for m in _trees:
		m.set_shader_parameter("see_p", p)
	_statics(p)
	hits = _hit + _swap.size()
	_hit = 0


## 街上的小件：每帧看几种，主角附近有哪几件；真挡住了，那一种临时换看穿版
func _statics(p: Vector4) -> void:
	var props: Object = life.get("props")
	if props == null:
		return
	var ks: Array = props.get("kinds")
	for q in mini(5, ks.size()):
		_next = (_next + 1) % ks.size()
		props.call("see_near", ks[_next], feet, 13.0)
	if _tick % 3 == 0:
		_swap.clear()
		for k: Object in ks:
			var on := false
			if ok:
				var r: float = k.get("rad")
				for c: Vector3 in k.get("near"):
					if _close(c, r):
						on = true
						break
			props.call("see_swap", k, on)
			if on:
				_swap.append(k)
		if _parked != null and _tick % 6 == 0:
			var hit := false
			if ok:
				for c: Dictionary in _park_at:
					var v: Vector3 = c["p"]
					if absf(v.x - feet.x) < 16.0 and absf(v.z - feet.z) < 16.0 and _close(v + Vector3(0, 0.8, 0), 2.6):
						hit = true
						break
			_parked.material_override = life.get("mat_car_see" if hit else "mat_car")
	if not _swap.is_empty() or (_parked != null and _parked.material_override == _mat):
		life.call("see_point", p, float(wall.get("zone")))


## 半径 r 的东西离「镜头 → 主角」这条线近不近
func _close(c: Vector3, r: float) -> bool:
	var d := chest - cam
	var t := clampf((c - cam).dot(d) / maxf(d.length_squared(), 0.01), 0.0, 1.0)
	return c.distance_to(cam + d * t) < r + 0.4 + 0.9 * t + (0.8 * t * d.length() if float(wall.get("zone")) > 0.0 else 0.0)      # 楼都透了，墙上挂的也跟着
