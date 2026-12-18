extends Node3D
## 涩谷城市生活（CL-01）· 街上和海边的小件。每种小件只有一个 MultiMesh，镜头走远一点就拿附近格子（64 米）里的那些重新装一遍，
## 画几次 = 有几种，不随件数涨。技能炸到：附近的藏掉、飞出几件打滚的；楼塌了，挂在那栋楼墙上的跟着没；首领打完一起复原。
## 只是画面，不挡人。故意不写 class_name。

const REFILL := 12.0               # 镜头动多远重装一次（米）
## 看得见多远：没写的 = 小件
const FAR := {"bl": 2, "awn": 2, "bunt": 2, "lstr": 2, "sdir": 2, "bus": 2, "truck": 2, "guard": 2, "vnet": 2, "acw": 1, "hyd": 1, "snop": 1, "sped": 1, "nb": 1, "cafe": 1, "surf0": 1, "surf1": 1, "buoy": 2, "rail": 1, "siglamp": 2}
const R_PC := [105.0, 150.0, 280.0]
const R_MB := [42.0, 60.0, 110.0]
## 手机档不画的（看不太出来、又多一次绘制）
const MB_SKIP := ["petal", "leaf", "hole", "mp_blue", "mp_big", "mp_aloe", "acf", "rack", "ubox", "snop", "ball", "mp_melon", "mp_basket", "cone", "post", "boll", "arrl", "arrr", "crate", "bike", "florist", "surf1", "vending2", "wash", "mp_green"]
const SHADOW := ["bl", "awn", "bunt", "lstr", "sdir", "bus", "truck", "guard", "fbox", "cafe", "fruit", "florist", "gacha", "vending", "vending2", "bikes", "nb", "surf0", "surf1", "castle", "rack"]
const FLYERS := 26

class Kind:
	var nm := ""
	var buf := PackedFloat32Array()
	var cells := {}                # 格号 → [起点, 个数]
	var own := PackedInt32Array()  # 挂在哪栋楼上（0 = 不是挂墙的）
	var mm: MultiMesh
	var mi: MultiMeshInstance3D
	var r := 100.0
	var dead := {}                 # 第几件 → 藏之前的 12 个数
	var at := Vector2(1.0e9, 0.0)
	var dirty := true
	var lv := 0
	var rad := 1.0                 # 网点半透明用：从中心算多大（0 = 太小、挡不住人）
	var mid := Vector3.ZERO
	var near := PackedVector3Array()
	var seen := Vector3(1.0e9, 0.0, 0.0)
	var see := false
	var show := false              # 路边停的跑车

var life: Node3D
var kinds: Array[Kind] = []
var mats: Array[ShaderMaterial] = []
var see_mats: Array[ShaderMaterial] = []      # 同样三档的看穿版（cl_see.gd 换）
var lamp_mat: ShaderMaterial       # 红绿灯的灯芯（cl_cars.gd 每帧灌哪边绿）
var _next := 0
var _cam := Vector2(1.0e9, 0.0)
var _fly: Array = []               # [节点, 速度, 角速度, 剩几秒]
var _rng := RandomNumberGenerator.new()
var _by_own := {}                  # 楼号 → [[Kind, 第几件]…]


func setup(l: Node3D) -> void:
	life = l
	name = "Props"
	_rng.seed = 11
	var mobile: bool = l.get("mobile")
	var head: Dictionary = l.get("head")
	var rs: Array = R_MB if mobile else R_PC
	for i in 3:
		mats.append(l.call("surf_mat", float(rs[i])))
		see_mats.append(l.call("surf_mat", float(rs[i]), true))
	lamp_mat = ShaderMaterial.new()
	lamp_mat.shader = preload("res://shaders/city_life/cl_signal.gdshader")
	lamp_mat.set_shader_parameter("srgb_in", not bool(l.get("compat")))
	for nm: String in head["inst"]:
		if mobile and MB_SKIP.has(nm):
			continue
		var k := Kind.new()
		var lv := int(FAR.get(nm, 0)) if not (mobile and (nm == "siglamp" or nm == "rail")) else (1 if nm == "siglamp" else 0)
		k.nm = nm
		k.r = rs[lv]
		k.buf = (l.call("block", "i." + nm) as PackedByteArray).to_float32_array()
		for c: Array in (head["inst"] as Dictionary)[nm]:
			k.cells[int(c[0])] = Vector2i(int(c[1]), int(c[2]))
		if bool(l.call("has_block", "o." + nm)):
			k.own = (l.call("block", "o." + nm) as PackedByteArray).to_int32_array()
			for i in k.own.size():
				var b := k.own[i]
				if b > 0:
					if not _by_own.has(b):
						_by_own[b] = []
					(_by_own[b] as Array).append([k, i])
		k.lv = lv
		_mount(k, l.call("proto", nm + "@" if mobile and bool(l.call("has_block", "p.%s@.pos" % nm)) else nm))      # 手机档有简模用简模
		await l.call("step")
	for i in (8 if mobile else FLYERS):
		var m := MeshInstance3D.new()
		m.visible = false
		m.material_override = l.get("mat_car")
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_fly.append([m, Vector3.ZERO, Vector3.ZERO, 0.0])


func _mount(k: Kind, mesh: Mesh) -> void:
	k.mm = MultiMesh.new()
	k.mm.transform_format = MultiMesh.TRANSFORM_3D
	k.mm.use_colors = true      # 一直是白的：网页档（gl_compatibility）不带颜色通道时会把顶点色也乘成 0
	k.mm.use_custom_data = true
	k.mm.mesh = mesh
	var box := mesh.get_aabb()
	k.rad = box.size.length() * 0.5 if box.size.length() > 0.6 and box.size.y > 0.3 else 0.0
	k.mid = box.get_center()
	k.mi = MultiMeshInstance3D.new()
	k.mi.name = k.nm
	k.mi.multimesh = k.mm
	k.mi.material_override = mats[k.lv] if k.nm != "siglamp" else lamp_mat
	k.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (SHADOW.has(k.nm) or k.show) and not bool(life.get("mobile")) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.mi.visible = false
	add_child(k.mi)
	kinds.append(k)


## 另外加一种（路边停的跑车，cl_cars 给）：rows = 每件 20 个数
func add_kind(nm: String, rows: Array, mesh: Mesh) -> void:
	var by := {}
	for e: Array in rows:
		var c := int(floorf(float(e[3]) / 64.0)) + 64 + (int(floorf(float(e[11]) / 64.0)) + 64) * 128
		if not by.has(c):
			by[c] = []
		(by[c] as Array).append(e)
	var k := Kind.new()
	k.nm = nm
	k.lv = 1
	k.show = true
	k.r = float((R_MB if bool(life.get("mobile")) else R_PC)[1])
	for c: int in by:
		k.cells[c] = Vector2i(k.buf.size() / 20, (by[c] as Array).size())
		for e: Array in by[c]:
			k.buf.append_array(PackedFloat32Array(e))
	_mount(k, mesh)


## 主角附近有哪几件（cl_see.gd 每帧轮几种问；没走远就用上次的）
func see_near(k: Kind, p: Vector3, r: float) -> void:
	if k.rad <= 0.0 or k.nm == "siglamp" or (not k.dirty and k.seen.distance_squared_to(p) < 4.0):
		return
	k.seen = p
	k.near = PackedVector3Array()
	var g := r + k.rad
	for j in range(int(floorf((p.z - g) / 64.0)), int(floorf((p.z + g) / 64.0)) + 1):
		for i in range(int(floorf((p.x - g) / 64.0)), int(floorf((p.x + g) / 64.0)) + 1):
			var e: Variant = k.cells.get(i + 64 + (j + 64) * 128)
			if e == null:
				continue
			for n in range((e as Vector2i).x, (e as Vector2i).x + (e as Vector2i).y):
				var o := n * 20
				if absf(k.buf[o + 3] - p.x) > g or absf(k.buf[o + 11] - p.z) > g:
					continue
				k.near.append(Vector3(k.buf[o + 3] + k.buf[o] * k.mid.x + k.buf[o + 2] * k.mid.z, k.buf[o + 7] + k.buf[o + 5] * k.mid.y, k.buf[o + 11] + k.buf[o + 8] * k.mid.x + k.buf[o + 10] * k.mid.z))


func see_swap(k: Kind, on: bool) -> void:
	if k.see != on and k.nm != "siglamp":
		k.see = on
		k.mi.material_override = see_mats[k.lv] if on else mats[k.lv]


func _refill(k: Kind, p: Vector2) -> void:
	k.at = p
	k.dirty = false
	var r := k.r + REFILL + 4.0
	var out := PackedFloat32Array()
	var c0 := Vector2i(int(floorf((p.x - r) / 64.0)), int(floorf((p.y - r) / 64.0)))
	var c1 := Vector2i(int(floorf((p.x + r) / 64.0)), int(floorf((p.y + r) / 64.0)))
	for j in range(c0.y, c1.y + 1):
		for i in range(c0.x, c1.x + 1):
			var e: Variant = k.cells.get(i + 64 + (j + 64) * 128)
			if e == null:
				continue
			var q := Vector2(clampf(p.x, i * 64.0, i * 64.0 + 64.0), clampf(p.y, j * 64.0, j * 64.0 + 64.0))
			if q.distance_squared_to(p) > r * r:
				continue
			out.append_array(k.buf.slice((e as Vector2i).x * 20, ((e as Vector2i).x + (e as Vector2i).y) * 20))
	var n := out.size() / 20
	k.mi.visible = n > 0
	if n == 0:
		return
	if k.mm.instance_count < n:
		k.mm.instance_count = n + n / 4 + 4
	out.resize(k.mm.instance_count * 20)
	k.mm.buffer = out
	k.mm.visible_instance_count = n
	k.mi.custom_aabb = AABB(Vector3(p.x - r - 64.0, -20.0, p.y - r - 64.0), Vector3(r * 2.0 + 128.0, 220.0, r * 2.0 + 128.0))


## 一次装完（进图 / 传送）
func fill_all(p: Vector3) -> void:
	for k: Kind in kinds:
		_refill(k, Vector2(p.x, p.z))


func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return
	var p := c3.global_position
	var p2 := Vector2(p.x, p.z)
	for i in mats.size():
		mats[i].set_shader_parameter("eye", p)
		see_mats[i].set_shader_parameter("eye", p)
	if p2.distance_squared_to(_cam) > 90.0 * 90.0:
		_cam = p2
		fill_all(p)      # 传送：别一帧一种慢慢冒
	else:
		_cam = p2
		var todo := 2
		for q in kinds.size():
			_next = (_next + 1) % kinds.size()
			var k := kinds[_next]
			if k.dirty or p2.distance_squared_to(k.at) > REFILL * REFILL:
				_refill(k, p2)
				todo -= 1
				if todo == 0:
					break
	for f: Array in _fly:
		if float(f[3]) <= 0.0:
			continue
		f[3] = float(f[3]) - dt
		var m: MeshInstance3D = f[0]
		if float(f[3]) <= 0.0:
			m.visible = false
			continue
		f[1] = (f[1] as Vector3) + Vector3(0, -22.0 * dt, 0)
		m.position += (f[1] as Vector3) * dt
		var w: Vector3 = f[2]
		m.basis = (Basis(w.normalized(), w.length() * dt) * m.basis.orthonormalized()).scaled(Vector3.ONE * minf(1.0, float(f[3]) * 2.5))


func _hide(k: Kind, i: int) -> bool:
	if k.dead.has(i):
		return false
	var o := i * 20
	k.dead[i] = k.buf.slice(o, o + 12)
	for q: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
		k.buf[o + q] = 0.0
	k.dirty = true
	return true


func on_blast(c: Vector3, r: float, dir: Vector3, power: float) -> void:
	var r2 := r + 0.6
	var c0 := Vector2i(int(floorf((c.x - r2) / 64.0)), int(floorf((c.z - r2) / 64.0)))
	var c1 := Vector2i(int(floorf((c.x + r2) / 64.0)), int(floorf((c.z + r2) / 64.0)))
	for k: Kind in kinds:
		var flat := k.nm == "hole" or k.nm.begins_with("arr") or k.nm == "petal" or k.nm == "leaf" or k.nm == "siglamp"
		for j in range(c0.y, c1.y + 1):
			for i in range(c0.x, c1.x + 1):
				var e: Variant = k.cells.get(i + 64 + (j + 64) * 128)
				if e == null:
					continue
				for n in range((e as Vector2i).x, (e as Vector2i).x + (e as Vector2i).y):
					var o := n * 20
					var dx := k.buf[o + 3] - c.x
					var dz := k.buf[o + 11] - c.z
					if dx * dx + dz * dz > r2 * r2:
						continue
					var dy := k.buf[o + 7] - c.y
					if dy > r2 or dy < -r - 5.0 or k.dead.has(n):
						continue
					var xf := Transform3D(Basis(Vector3(k.buf[o], k.buf[o + 4], k.buf[o + 8]), Vector3(k.buf[o + 1], k.buf[o + 5], k.buf[o + 9]), Vector3(k.buf[o + 2], k.buf[o + 6], k.buf[o + 10])), Vector3(k.buf[o + 3], k.buf[o + 7], k.buf[o + 11]))
					_hide(k, n)
					if not flat:
						_launch(k, xf, c, dir, power)


func _launch(k: Kind, xf: Transform3D, c: Vector3, dir: Vector3, power: float) -> void:
	for f: Array in _fly:
		if float(f[3]) > 0.0:
			continue
		var m: MeshInstance3D = f[0]
		m.mesh = k.mm.mesh
		m.transform = Transform3D(xf.basis, xf.origin + Vector3(0, 0.3, 0))
		m.visible = true
		f[1] = ((xf.origin - c).normalized() * 7.0 + Vector3(0, _rng.randf_range(6.0, 11.0), 0) + dir * 4.0) * clampf(power, 0.6, 1.5)
		f[2] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 9.0 + Vector3(0.1, 0, 0)
		f[3] = _rng.randf_range(1.0, 1.6)
		return


## 楼被切掉上半截：挂在切口以上的一起没
func on_cut(b: int, cut_y: float) -> void:
	for e: Array in _by_own.get(b, []):
		var k: Kind = e[0]
		if k.buf[int(e[1]) * 20 + 7] > cut_y - 1.5:
			_hide(k, int(e[1]))


func restore() -> int:
	var n := 0
	for k: Kind in kinds:
		for i: int in k.dead:
			var s: PackedFloat32Array = k.dead[i]
			for q in 12:
				k.buf[i * 20 + q] = s[q]
			n += 1
		if not k.dead.is_empty():
			k.dead.clear()
			k.dirty = true
	return n
