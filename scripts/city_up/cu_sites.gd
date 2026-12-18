extends Node3D
## CU-01 新场地：海湾新城人工岛、悬索桥、地标塔、游乐园、工地、沙排赛场（content/map_shibuya/data/cu_sites.bin，_tasks/city_up/bake_up.py 烘的）。
## - 数据和碰撞：同 MC-01 的容器（mc_data.gd 读），实心盒挂到 world.up_sites，并进 city_world 的四个碰撞查询；
## - 网格按 128 米（细节 64 米）一格，**靠近才建、离远就放**：轮廓件 1600 米内、细节件 300 米内（手机档 350 / 160，再远换 lo 简模）；
## - 塔楼走城里同一份楼体着色器（city_bldg）：复制 world.mat_bldg，换上自己的 bdata 表，每 0.5 秒把氛围参数从城里的楼抄过来；
## - 会动的件：转盘、摩天轮（吊舱始终竖直）、跳楼机、过山车。
## `-- --city-up=off` 整个不建。故意不写 class_name。

const McData := preload("res://scripts/city_machi/mc_data.gd")
const McKit := preload("res://scripts/city_machi/mc_kit.gd")
const FILE := "cu_sites.bin"

var level: Node3D
var data: McData = null
var kit: McKit = null
var mobile := false
var stats := {"chunks": 0, "built": 0}
var _tables := {}                  # 表名 → [块, [[格 x, 格 z, v0, nv, i0, ni], …], 远界, 材质]
var _live := {}                    # "表|序号" → MeshInstance3D
var _tw_mat: ShaderMaterial = null
var _tw_src: ShaderMaterial = null
var _anims: Array = []             # [类型, 节点, 参数…]
var _apos: Array[Vector3] = []     # 每件会动的件的位置、可见距离：镜头离得比这远就不算（角度按绝对时间算，跳过不影响）
var _arng: PackedFloat32Array = PackedFloat32Array()
var _far := 1600.0
var _own_kit := false
var _isl := Rect2()                # 岛面（行人高度用）
var _isl_y := 6.15
var _ts := 0.0
var _tsync := 0.0


func setup(lv: Node3D) -> bool:
	level = lv
	mobile = bool(lv.get("mobile"))
	var world: Object = lv.get("world")
	var d: McData = null
	if world != null and world.get("up_sites") is McData:
		d = world.get("up_sites")      # 刷点那边（city_geo._load_up）已经读过了
	else:
		d = McData.new()
		var dir: String = (lv.get("data") as Object).get("package_dir")
		if not d.open(dir + FILE):
			push_warning("[city-up] 新场地数据没有：%s" % FILE)
			return false
	data = d
	if world != null:
		world.set("up_sites", d)
	# 贴图层材质：和樱丘街区共用一份（没开街区就自己载）
	var mv: Variant = lv.get("machi_view")
	if mv != null and (mv as Object).get("kit") != null:
		kit = (mv as Object).get("kit")
	else:
		kit = McKit.new(mobile)
		_own_kit = true
		await kit.load_all(lv.get_node_or_null("/root/Content"))
	# 远近分档（米）：st 轮廓件、lf 树叶、dt / lfd 细节、fr 高架远景简模（近处让给细节件）、lo 远景 / 手机简模（接在 st 后面）
	var far := 350.0 if mobile else 1600.0
	_far = far
	var rc: Array = d.head.get("rect", [])
	if rc.size() == 4:
		_isl = Rect2(float(rc[0]), float(rc[1]), float(rc[2]) - float(rc[0]), float(rc[3]) - float(rc[1]))
	var near := 160.0 if mobile else 300.0
	var rng := {"st": [0.0, far], "lf": [0.0, 260.0 if mobile else 900.0], "dt": [0.0, near], "lfd": [0.0, near], "fr": [near - 20.0, far], "lff": [near - 20.0, far],
		"lo": [far, 3200.0], "lfl": [far, 3200.0]}
	for nm: String in rng:
		var tb: Array = d.head.get(nm, [])
		if tb.is_empty():
			continue
		var r: Array = rng[nm]
		# [表名, 格, 远界, 材质, 近界, 格边长, 按块存]
		_tables[nm] = [nm, tb, float(r[1]), kit.leaf if nm.begins_with("lf") else kit.surf, float(r[0]), float(d.head.get(nm + "_c", 64.0)), int(d.head.get(nm + "_pc", 0)) == 1]
		stats["chunks"] += tb.size()
	_towers(world)
	_build_anims()
	print("[city-up] 新场地：%d 格网格、%d 栋塔楼、%d 件会动、实心盒 %d（%.1f ms）" % [stats["chunks"], (d.head.get("tw_rows", []) as Array).size(), _anims.size(), d._s.size() / 9, d.load_ms])
	return true


## 自己载的贴图层材质（没开樱丘街区时）跟着夜色走；city_mood 经 cu_skin.set_night 调
func set_night(n: float) -> void:
	if _own_kit and kit != null:
		kit.set_night(n)


## 行人脚下高：岛面是平的（人行道 / 广场 y = 6.15）；别处用传进来的地形高
func walk_y(x: float, z: float, h: float) -> float:
	return _isl_y if _isl.has_point(Vector2(x, z)) else h


## 夜里地上的灯光（city_lamps 收）：[[位置, 地面高], …]
func lamp_list() -> Array:
	var out: Array = []
	if data == null:
		return out
	for l: Array in data.head.get("lamps", []):
		var p := Vector3(float(l[0]), float(l[1]), float(l[2]))
		out.append([p, float(level.call("floor_at", p.x, p.z, p.y - 0.5))])
	return out


# ---------- 塔楼 ----------

func _towers(world: Object) -> void:
	var rows: Array = data.head.get("tw_rows", [])
	if rows.is_empty() or world == null or world.get("mat_bldg") == null:
		return
	var img := Image.create_empty(256, int(ceil(float(rows.size()) / 256.0)) * 3, false, Image.FORMAT_RGBAF)
	for i in rows.size():
		var r: Array = rows[i]
		var x := i % 256
		var y := (i / 256) * 3
		img.set_pixel(x, y, Color(float(r[0]), float(r[1]), float(r[2]), float(r[3])))
		img.set_pixel(x, y + 1, Color(float(r[4]), float(r[5]), float(r[6]), float(r[7]) / 255.0))
		img.set_pixel(x, y + 2, Color(0.0, 0.0, 0.0, 0.0))
	var tex := ImageTexture.create_from_image(img)
	if img.get_format() != Image.FORMAT_RGBAF:      # 见 city_world_scene._build_materials：iOS 上会被原地转成半精度
		tex = ImageTexture.create_from_image(img)
	_tw_src = world.get("mat_bldg")
	_tw_mat = _tw_src.duplicate() as ShaderMaterial
	_tw_mat.set_shader_parameter("bdata", tex)
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v3(data.block("tw.pos").to_float32_array())
	a[Mesh.ARRAY_NORMAL] = _v3(data.block("tw.nrm").to_float32_array())
	a[Mesh.ARRAY_TEX_UV2] = _v2(data.block("tw.uv2").to_float32_array())
	a[Mesh.ARRAY_INDEX] = data.block("tw.idx").to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.name = "Towers"
	mi.mesh = m
	mi.material_override = _tw_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)


static func _v3(f: PackedFloat32Array) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(f.size() / 3)
	for i in o.size():
		o[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return o


static func _v2(f: PackedFloat32Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	o.resize(f.size() / 2)
	for i in o.size():
		o[i] = Vector2(f[i * 2], f[i * 2 + 1])
	return o


## 城里的楼材质被氛围改了参数：抄过来（bdata 除外）
func _sync_tower_mat() -> void:
	if _tw_mat == null or _tw_src == null:
		return
	for u: Dictionary in _tw_src.shader.get_shader_uniform_list():
		var n: String = u["name"]
		if n == "bdata":
			continue
		var v: Variant = _tw_src.get_shader_parameter(n)
		if v != null and v != _tw_mat.get_shader_parameter(n):
			_tw_mat.set_shader_parameter(n, v)


# ---------- 按距离建 / 放网格 ----------

func _process(dt: float) -> void:
	_tick_anims(dt)
	_tsync -= dt
	if _tsync <= 0.0:
		_tsync = 0.5
		_sync_tower_mat()
	if data == null:
		return
	_ts -= dt
	if _ts <= 0.0:
		_ts = 0.35
		_plan()
	# 按时间分批建：每帧最多 4 毫秒（手机 2 毫秒），近的先建
	var t0 := Time.get_ticks_usec()
	var cap := 2000 if mobile else 4000
	while not _todo.is_empty() and Time.get_ticks_usec() - t0 < cap:
		var it: Array = _todo.pop_back()
		var key: String = it[0]
		if not _live.has(key):
			_live[key] = _chunk(_tables[it[1]], int(it[2]))


var _todo: Array = []              # [key, 表名, 块序号, 距离]，按距离从远到近排（从尾巴取）


## 看一圈：该建的排进队、太远的放掉
func _plan() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := Vector2(cam.global_position.x, cam.global_position.z)
	var want: Array = []
	for tn: String in _tables:
		var t: Array = _tables[tn]
		var tb: Array = t[1]
		var r: float = t[2]
		var r0: float = t[4]
		for i in tb.size():
			var e: Array = tb[i]
			var cs := float(t[5])
			# 可见距离按块中心算（_chunk 给每块设了整格的 custom_aabb），这里同口径：中心距离
			var dc := Vector2((float(e[0]) + 0.5) * cs, (float(e[1]) + 0.5) * cs).distance_to(p)
			var key := "%s|%d" % [tn, i]
			if dc < r + 40.0 and dc > r0 - 60.0:
				if not _live.has(key):
					want.append([key, tn, i, dc])
			elif (dc > r + 260.0 or dc < r0 - 200.0) and _live.has(key):
				(_live[key] as Node).queue_free()
				_live.erase(key)
	want.sort_custom(func(a: Array, b: Array) -> bool: return float(a[3]) > float(b[3]))
	_todo = want


var _blocks := {}                  # 老格式（整表一块）才用：表名 → 解好的整表


func _chunk(t: Array, i: int) -> MeshInstance3D:
	var nm: String = t[0]
	var e: Array = (t[1] as Array)[i]
	var mi := MeshInstance3D.new()
	if bool(t[6]):
		mi.mesh = McData.to_mesh(data.mesh_tables("%s@%d" % [nm, i]))      # 一块一块存：只解这一块
	else:
		if not _blocks.has(nm):
			_blocks[nm] = data.mesh_tables(nm)
		var b: Array = _blocks[nm]
		var v0 := int(e[2])
		var v1 := v0 + int(e[3])
		mi.mesh = McData.to_mesh([(b[0] as PackedVector3Array).slice(v0, v1), (b[1] as PackedVector3Array).slice(v0, v1), (b[2] as PackedVector2Array).slice(v0, v1),
			(b[3] as PackedVector2Array).slice(v0, v1), (b[4] as PackedColorArray).slice(v0, v1), (b[5] as PackedInt32Array).slice(int(e[4]), int(e[4]) + int(e[5]))])
	# 整格当包围盒：远近两张表同一格的块中心一样，可见距离一刀切开，不重叠也不留缝（高度取全场最高的塔）
	var cs := float(t[5])
	mi.custom_aabb = AABB(Vector3(float(e[0]) * cs, -30.0, float(e[1]) * cs), Vector3(cs, 370.0, cs))
	mi.material_override = t[3]
	mi.visibility_range_end = float(t[2])
	mi.visibility_range_begin = float(t[4])
	var big := nm == "st"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	stats["built"] += 1
	return mi


# ---------- 会动的件 ----------

func _mesh(nm: String) -> ArrayMesh:
	return McData.to_mesh(data.mesh_tables(nm)) if data.has_block(nm + ".pos") else null


func _place(a: Dictionary, local: Variant) -> Vector3:
	var o: Array = a["_xyz"]
	var yaw := float(a["_yaw"])
	var q := Vector3(float(local[0]), float(local[1]), float(local[2]))
	return Vector3(float(o[0]), float(o[1]), float(o[2])) + Basis(Vector3.UP, yaw) * q


func _build_anims() -> void:
	var list: Array = data.head.get("anim", [])
	for i in list.size():
		var a: Dictionary = list[i]
		var yaw := float(a["_yaw"])
		var ty := str(a.get("type", ""))
		var n0 := get_child_count()
		var ae := 3200.0 if str(a.get("_nm", "")) in ["ferris", "tower"] else _far      # 摩天轮 / 地标塔的静止部分在 lo 表（远景也有）
		if ty == "spin" or ty == "wheel":
			var piv := _place(a, a.get("pivot", a.get("hub", [0, 0, 0])))
			var ax: Array = a.get("axis", [0, 1, 0])
			var axis := (Basis(Vector3.UP, yaw) * Vector3(float(ax[0]), float(ax[1]), float(ax[2]))).normalized()
			var n := Node3D.new()
			n.position = piv
			n.rotation.y = yaw
			add_child(n)
			var rot := Node3D.new()
			n.add_child(rot)
			var m := _mesh("an.%d.%s" % [i, "g" if ty == "spin" else "rotor"])
			if m != null:
				var mi := MeshInstance3D.new()
				mi.mesh = m
				mi.material_override = kit.surf
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				rot.add_child(mi)
			var lax := Vector3(float(ax[0]), float(ax[1]), float(ax[2])).normalized()
			var w := float(a.get("rpm", 1.0)) * TAU / 60.0
			if ty == "spin":
				_anims.append(["spin", rot, lax, w])
			else:
				# 吊舱：有几种颜色就几个 MultiMesh，第 k 个吊舱用第 k % 种数 种
				var cnt := int(a.get("n", 24))
				var kinds: Array[Mesh] = []
				for j in int(a.get("pods", 0)):
					var pj := _mesh("an.%d.pod%d" % [i, j])
					if pj != null:
						kinds.append(pj)
				if kinds.is_empty():
					kinds.append(_mesh("an.%d.pod" % i))
				var pms: Array = []
				for j in kinds.size():
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = kinds[j]
					mm.instance_count = (cnt - j + kinds.size() - 1) / kinds.size()
					var pm := MultiMeshInstance3D.new()
					pm.multimesh = mm
					pm.material_override = kit.surf
					pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					n.add_child(pm)
					pms.append(pm)
				_anims.append(["wheel", rot, lax, w, pms, float(a.get("r", 40.0)), cnt])
		elif ty == "slide":
			var n2 := Node3D.new()
			n2.rotation.y = yaw
			add_child(n2)
			var m2 := _mesh("an.%d.g" % i)
			if m2 != null:
				var mi2 := MeshInstance3D.new()
				mi2.mesh = m2
				mi2.material_override = kit.surf
				mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				n2.add_child(mi2)
			_anims.append(["slide", n2, _place(a, a["a"]), _place(a, a["b"]), float(a.get("period", 12.0))])
		elif ty == "train":
			var path: Array = a.get("path", [])
			if path.size() < 4:
				continue
			var pts := PackedVector3Array()
			for q: Variant in path:
				pts.append(_place(a, q))
			var m3 := _mesh("an.%d.g" % i)
			var cars: Array[Node3D] = []
			var ytop := -1e9
			for q3: Vector3 in pts:
				ytop = maxf(ytop, q3.y)
			for k in int(a.get("cars", 4)):
				var mi3 := MeshInstance3D.new()
				mi3.mesh = m3
				mi3.material_override = kit.surf
				mi3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				add_child(mi3)
				cars.append(mi3)
			# 轨道法向：部件给了（回环、侧倾都算好的）就用它的，转到世界朝向；没给就自己按平行移动算
			var ups: Array = _frames(pts)
			var given: Array = a.get("up", [])
			if given.size() == pts.size():
				var rb := Basis(Vector3.UP, yaw)
				for k2 in given.size():
					var g2: Array = given[k2]
					ups[k2] = (rb * Vector3(float(g2[0]), float(g2[1]), float(g2[2]))).normalized()
			_anims.append(["train", cars, pts, ups, _arclen(pts), 0.0, float(a.get("speed", 14.0)), ytop, float(a.get("gap", 3.4))])
		if _anims.size() > _apos.size():
			var o: Array = a["_xyz"]
			_apos.append(Vector3(float(o[0]), float(o[1]), float(o[2])))
			_arng.append(ae + 150.0)
			for k5 in range(n0, get_child_count()):
				var c5 := get_child(k5)
				var gs: Array[Node] = c5.find_children("*", "GeometryInstance3D", true, false)
				gs.append(c5)
				for g5: Node in gs:
					if g5 is GeometryInstance3D:
						(g5 as GeometryInstance3D).visibility_range_end = ae


static func _arclen(p: PackedVector3Array) -> PackedFloat32Array:
	var s := PackedFloat32Array([0.0])
	for i in range(1, p.size() + 1):
		s.append(s[i - 1] + p[i - 1].distance_to(p[i % p.size()]))
	return s


## 沿轨道的「不扭的」坐标系（平行移动）：过回环时车头朝前、车底贴着轨道
static func _frames(p: PackedVector3Array) -> Array:
	var ups: Array[Vector3] = []
	var n := p.size()
	var t0 := (p[1] - p[n - 1]).normalized()
	var up := Vector3.UP - t0 * Vector3.UP.dot(t0)
	up = up.normalized() if up.length() > 0.01 else Vector3.BACK
	for i in n:
		var t := (p[(i + 1) % n] - p[(i - 1 + n) % n]).normalized()
		up = (up - t * up.dot(t)).normalized()
		ups.append(up)
	return ups


func _tick_anims(dt: float) -> void:
	var now := float(Time.get_ticks_msec()) / 1000.0
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else Vector3.ZERO
	for ai in _anims.size():
		var a: Array = _anims[ai]
		if ai < _apos.size() and cp.distance_to(_apos[ai]) > _arng[ai]:
			if str(a[0]) == "train":
				var sl0: PackedFloat32Array = a[4]
				a[5] = fposmod(float(a[5]) + float(a[6]) * dt, sl0[sl0.size() - 1])
			continue
		match str(a[0]):
			"spin":
				(a[1] as Node3D).transform.basis = Basis((a[2] as Vector3), fposmod(now * float(a[3]), TAU))
			"wheel":
				var ang := fposmod(now * float(a[3]), TAU)
				var ax: Vector3 = a[2]
				(a[1] as Node3D).transform.basis = Basis(ax, ang)
				var pms: Array = a[4]
				var r := float(a[5])
				var cnt := int(a[6])
				var ref := Vector3.UP if absf(ax.dot(Vector3.UP)) < 0.9 else Vector3.FORWARD
				for k in cnt:
					var q := Basis(ax, ang + TAU * float(k) / float(cnt)) * (ref - ax * ref.dot(ax)).normalized() * r
					(pms[k % pms.size()] as MultiMeshInstance3D).multimesh.set_instance_transform(k / pms.size(), Transform3D(Basis.IDENTITY, q))
			"slide":
				var per := float(a[4])
				var f := fposmod(now, per) / per
				var k2 := 0.0
				if f < 0.55:
					k2 = smoothstep(0.0, 0.55, f)
				elif f < 0.68:
					k2 = 1.0
				elif f < 0.76:
					var u := (f - 0.68) / 0.08
					k2 = 1.0 - u * u
				var pa: Vector3 = a[2]
				var pb: Vector3 = a[3]
				(a[1] as Node3D).position = pa.lerp(pb, k2)
			"train":
				var pts: PackedVector3Array = a[2]
				var ups: Array = a[3]
				var sl: PackedFloat32Array = a[4]
				var total := sl[sl.size() - 1]
				# 速度按高度：坡顶慢、坡底快（能量守恒的近似），最慢 5 米 / 秒
				var s := float(a[5])
				var i0 := _seg(sl, s)
				var ytop := float(a[7])
				var v := maxf(5.0, sqrt(maxf(2.0 * 9.8 * (ytop - pts[i0].y), 0.0)) * 0.8 + float(a[6]) * 0.25)
				s = fposmod(s + v * dt, total)
				a[5] = s
				var cars: Array = a[1]
				for c in cars.size():
					var sc := fposmod(s - float(c) * float(a[8]), total)
					var j := _seg(sl, sc)
					var f2 := (sc - sl[j]) / maxf(sl[j + 1] - sl[j], 0.001)
					var p0 := pts[j]
					var p1 := pts[(j + 1) % pts.size()]
					var fw := (p1 - p0).normalized()
					var up2: Vector3 = (ups[j] as Vector3).lerp(ups[(j + 1) % pts.size()], f2).normalized()
					var side := up2.cross(fw).normalized()
					up2 = fw.cross(side).normalized()
					(cars[c] as Node3D).global_transform = Transform3D(Basis(side, up2, fw), p0.lerp(p1, f2))


static func _seg(sl: PackedFloat32Array, s: float) -> int:
	var lo := 0
	var hi := sl.size() - 2
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if sl[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return lo
