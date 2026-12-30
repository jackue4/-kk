extends Node3D
## 涩谷城市生活（CL-02）· 网点半透明：行人、车、街上的小件和树挡在镜头和主角之间，或者和主角叠在一起时，变成一片看得穿的小圆点，
## 主角一直看得清。人和车整个变（画到单独一份「看穿版」里），固定的小件、树只变挡住的那一块。房子、站台、高架、列车归 cl_wall.gd（CL-03）。
## 平时的材质不带 discard，不挡的时候不多花。每帧最后算（process_priority），别人画完才收尾。故意不写 class_name。

const Wall := preload("res://scripts/city_life/cl_wall.gd")
const Props := preload("res://scripts/city_life/cl_props.gd")
const Sight := preload("res://scripts/city_harbor/sight.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const Quality := preload("res://scripts/quality.gd")
const CHEST := 0.95
const CAP := 5
const REST_DT := 0.028             # 电脑：一帧比这还长就不隔帧，再隔就看得出一顿一顿
const REST_MB := 0.050             # 手机：帧长时照样隔（不然越慢越贵），画面里看得清的人和车歇的那帧顺着滑一小步

var life: Node3D
var level: Node3D
var ok := false                    # 镜头在主角身边（演出、远景不管）
var cam := Vector3(0, -1.0e4, 0)
var feet := Vector3(0, -1.0e4, 0)
var chest := Vector3(0, -1.0e4, 0)
var reach := 0.0
# 每个行人、每辆车先拿这两个数粗筛，够不着主角的不用再调 man / box。ok 为假时取负数，谁都过不了
var gate := -1.0e6                 # = reach
var gate2 := -1.0                  # = reach 的平方
var lean := false                  # 手机档、电脑「流畅」档：行人和街车隔帧轮着算（PF-182 / PF-185，建场时定一次）
var wide := false                  # 电脑：屏幕大、看得清，主角身边每帧都算的那一圈放大
var warm := 6                      # 进图头几帧把看穿版画一遍（缩成 0），网页上编译着色器的那一顿放在进图里
var hits := 0                      # 这一帧有几个变网点（自检用）
var _hit := 0
var _kinds := {}                   # 车型 → [MultiMesh, 节点, 个数, 上一帧画了几个]
var _drawn := 0                    # 这一帧登记了几辆
var _shown := 0                    # 上一帧有几种在画，都没有就不用收尾
var _mat: ShaderMaterial
var _trees: Array[ShaderMaterial] = []
var _next := 0
var _swap: Array = []              # 换上看穿版的小件
var _near_kinds: Array[Props.Kind] = []      # 主角附近有的、或正换着看穿版的那几种
var _parked: MultiMeshInstance3D
var _park_at: Array = []
var _park_near: Array = []         # 主角附近的停放车，走出 10 米才重挑
var _park_from := Vector2(1.0e9, 0.0)
var _park_left := 0                # 再查几次就重挑一遍（撞飞、复原会挪位置）
var _park_fly := false
var _tree_p := Vector4(0.0, -9999.0, 0.0, 0.0)
var _tree_n := 0
var _zone := 0.0
var _sight := Sight.new()
var _sight_at := -1
var _pose := Transform3D.IDENTITY
var _pose_at := -1
var _still := false
var _swing := 1.0                  # 和上一帧镜头朝向的夹角余弦
var _pace := 0.017                 # 抹平的帧长：偶尔一帧慢不算掉帧
var loose := false                 # 手机：镜头正在转，这一帧画人画车时四周多留一圈，下一帧才歇得住
var _tick := 0
var wall: Wall                     # 房子那一摊（cl_wall.gd）
var _wall_owed := 0.0              # 歇掉的那帧欠的时间
var _wall_ok := false
var _wall_at := Vector3.ZERO
var _wall_mats: Array[ShaderMaterial] = []      # 正用着的看穿版材质
var _wall_fall := false            # 有楼正在倒：参数每帧都要抄


func setup(l: Node3D) -> void:
	life = l
	level = l.get("level")
	name = "See"
	process_priority = 100
	wide = not bool(l.get("mobile"))
	lean = (not wide or bool(Quality.value("lean_life", false))) and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	wall = Wall.new()
	add_child(wall)
	wall.setup(l)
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
	_kinds[nm] = [mm, mi, 0, 0]


## 停着的那一片车（一个 MultiMesh）：离得近、挡着了才整份换材质，按像素变
func set_parked(mi: MultiMeshInstance3D, st: Array) -> void:
	_parked = mi
	_park_at = st


# ---------- 几摊共用的 ----------

## 行人、街车、海岸车、飞机同一帧共用一份视锥。刚接进来的那摊先不筛几帧，让它的着色器在进图里编译
func join_sight() -> void:
	_sight._priming = maxi(_sight._priming, 4)


func sight(c3: Camera3D) -> Sight:
	var f := Engine.get_process_frames()
	if f != _sight_at:
		_sight_at = f
		_sight.update(c3)
	return _sight


## 手机档这一帧能不能歇。beat = 轮到自己算的那一拍，mask = 1 两帧一轮、3 四帧一轮。
## 镜头猛转、窜出去或帧率低的时候不歇，免得画面边上少人少车、动作一顿一顿。
## roomy = 手机上那摊上一回画的时候照 loose 多留了一圈：镜头转着也能歇，边上不会少
func may_rest(c3: Camera3D, dt: float, beat: int, mask := 1, roomy := false) -> bool:
	if not lean:
		return false
	var f := Engine.get_process_frames()
	if f != _pose_at:
		var pose := c3.global_transform
		# 手机上画面外多留 5 米、最远画到 69 米（车 12 米、115 米），一帧转 2 度、连着两帧也露不出来
		_swing = pose.basis.z.dot(_pose.basis.z)
		_still = pose.origin.distance_squared_to(_pose.origin) < 4.0
		_pose = pose
		_pose_at = f
		_pace = lerpf(_pace, dt, 0.12)
		loose = not wide and _swing < 0.9998
	if not wide:
		if dt > REST_DT or loose:
			mask &= 1      # 帧长了、镜头在转，最多隔一帧（多留的那一圈只够转一帧）
		return _still and _swing > (0.985 if roomy else (0.9996 if mask > 1 else 0.9994)) and dt <= REST_MB and (f & mask) != beat
	# 一帧里头一个问的不一定歇得一样久，转角按各自的来比
	return _still and _swing > 0.9996 and dt <= REST_DT and (f & mask) != beat


## 帧率够不够高（近处每帧都算的那一圈按它收放）。手机上看抹平的，偶尔慢一帧不放大
func brisk(dt: float) -> bool:
	return dt < 0.022 or (not wide and _pace < 0.020)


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
	_drawn += 1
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
	gate = -1.0e6
	gate2 = -1.0
	if c3 == null:
		return
	cam = c3.global_position
	if ok:
		feet = pl.global_position
		chest = feet + Vector3(0, CHEST, 0)
		reach = cam.distance_to(chest) + 0.8
		ok = reach < 24.0
	if ok:
		gate = reach
		gate2 = reach * reach
	_wall(dt)
	if warm > 0 or _drawn > 0 or _shown > 0:
		_flush(c3)
	var p := Vector4(chest.x, chest.y, chest.z, 1.0 if ok else 0.0)
	# w = 0 时着色器不看位置。后来登记进来的树还没拿到过参数，个数变了也重灌一遍
	if _trees.size() != _tree_n or (p != _tree_p and (p.w > 0.0 or _tree_p.w > 0.0)):
		_tree_p = p
		_tree_n = _trees.size()
		for m in _trees:
			m.set_shader_parameter("see_p", p)
	_statics(p)
	hits = _hit + _swap.size()
	_hit = 0


## 手机上挡着的楼没在变的时候，隔一帧查一次（同电脑端：几条线轮一遍 0.13 秒，短于 cl_wall 的 HOLD，不会闪；一帧超过 34 毫秒就每帧查）。
## 歇的那帧只把主角位置灌过去，挖的洞照样每帧跟着人
func _wall(dt: float) -> void:
	_wall_owed += dt
	if not wide and lean and _tick % 2 == 0 and ok == _wall_ok and dt < 0.034 and _wall_owed < 0.045 and chest.distance_squared_to(_wall_at) < 4.0 and _wall_calm():
		var p := Vector4(chest.x, chest.y, chest.z, wall.zone)
		for m in _wall_mats:
			m.set_shader_parameter("clw_p", p)
		return
	_wall_ok = ok
	_wall_at = chest
	wall.tick(ok, cam, chest, _wall_owed)
	_wall_owed = 0.0
	_wall_mats.clear()
	_wall_fall = false
	var active := wall.active
	for g: Variant in active:
		var e: Array = active[g]
		if not _wall_mats.has(e[1]):
			_wall_mats.append(e[1])
			_wall_fall = _wall_fall or (e[2] as ShaderMaterial).get_shader_parameter("dk_fall_on") == true


## 没有正在登记 / 预编译的，没有正变到一半的，没有正在倒的楼，换上的看穿版也没被别处换掉
func _wall_calm() -> bool:
	if _wall_fall or not wall._todo.is_empty() or not wall._first.is_empty() or not wall._warm.is_empty():
		return false
	var k := wall.zone
	if k > 0.0 and k < 1.0:
		return false
	var ids := wall.ids
	for i: int in ids:
		if float(ids[i]) < 1.0:
			return false
	var active := wall.active
	for g: Variant in active:
		if not is_instance_valid(g) or (g as GeometryInstance3D).material_override != (active[g] as Array)[1]:
			return false
	return true


## 看穿版的车：有几辆画几辆，上一帧画过、这一帧没有的收起来
func _flush(c3: Camera3D) -> void:
	_drawn = 0
	_shown = 0
	var big := AABB(cam - Vector3(60, 60, 60), Vector3(120, 120, 120))
	for nm: String in _kinds:
		var e: Array = _kinds[nm]
		var n := int(e[2])
		if n == 0 and int(e[3]) == 0 and warm <= 0:
			continue
		var mm: MultiMesh = e[0]
		var mi: MultiMeshInstance3D = e[1]
		if warm > 0 and n == 0:
			mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), cam - c3.global_basis.z * 5.0))
			n = 1
		mm.visible_instance_count = n
		mi.visible = n > 0
		if n > 0:
			mi.custom_aabb = big
			_shown += 1
		e[2] = 0
		e[3] = n
	if warm > 0:
		warm -= 1


var _rest := false                 # 没人要看穿，而且换过的都换回去了


## 街上的小件：每帧看几种，主角附近有哪几件；真挡住了，那一种临时换看穿版
func _statics(p: Vector4) -> void:
	var props: Props = life.get("props")
	if props == null:
		return
	# PF-185：坐车、坐飞机、过场时没有要看穿的人，收干净一轮以后就不再挑（原来照挑，每帧半毫秒）
	if ok:
		_rest = false
	elif _rest:
		return
	_zone = wall.zone
	var ks := props.kinds
	for q in mini(5, ks.size()):
		_next = (_next + 1) % ks.size()
		var got := ks[_next]
		props.see_near(got, feet, 13.0)
		if (got.see or not got.near.is_empty()) and not _near_kinds.has(got):
			_near_kinds.append(got)
	if _tick % 3 == 0:
		_swap.clear()
		for i in range(_near_kinds.size() - 1, -1, -1):
			var k := _near_kinds[i]
			if k.near.is_empty() and not k.see:
				_near_kinds.remove_at(i)      # 附近一件都没有，也没换着看穿版
				continue
			var on := false
			if ok:
				for c: Vector3 in k.near:
					if _close(c, k.rad):
						on = true
						break
			props.see_swap(k, on)
			if on:
				_swap.append(k)
		if _parked != null and _tick % 6 == 0:
			var hit := false
			if ok:
				for c: Dictionary in _parked_by():
					var v: Vector3 = c["p"]
					if absf(v.x - feet.x) < 16.0 and absf(v.z - feet.z) < 16.0 and _close(v + Vector3(0, 0.8, 0), 2.6):
						hit = true
						break
			var want: Material = life.get("mat_car_see" if hit else "mat_car")
			if _parked.material_override != want:
				_parked.material_override = want
	if not _swap.is_empty() or (_parked != null and _parked.material_override == _mat):
		life.call("see_point", p, _zone)
	if not ok and _tick % 6 == 0:
		_rest = _swap.is_empty()


## 主角身边的停放车。全城几百辆，不必每次翻一遍；有车正在飞、刚飞完或刚复原就当场重挑
func _parked_by() -> Array:
	var city: Object = level.get("world")
	var stock: Object = city.get("props") if city != null else null
	var fly: bool = stock != null and stock.get("_cars_flying") == true
	var at := Vector2(feet.x, feet.z)
	_park_left -= 1
	if fly or _park_fly or _park_left <= 0 or _park_from.distance_squared_to(at) > 100.0:
		_park_from = at
		_park_left = 10
		_park_near.clear()
		for c: Dictionary in _park_at:
			var v: Vector3 = c["p"]
			if absf(v.x - at.x) < 26.5 and absf(v.z - at.y) < 26.5:
				_park_near.append(c)
	_park_fly = fly
	return _park_near


## 半径 r 的东西离「镜头 → 主角」这条线近不近
func _close(c: Vector3, r: float) -> bool:
	var d := chest - cam
	var t := clampf((c - cam).dot(d) / maxf(d.length_squared(), 0.01), 0.0, 1.0)
	return c.distance_to(cam + d * t) < r + 0.4 + 0.9 * t + (0.8 * t * d.length() if _zone > 0.0 else 0.0)      # 楼都透了，墙上挂的也跟着
