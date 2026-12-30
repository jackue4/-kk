extends Node3D
## 晴湾潮騒线。只在明治通高架显示，站间的限速及加减速曲线在烘焙时计算。
## 两股轨道各一列，车头朝外。折返不掉转车身。主材质跟随晴湾时辰。

const DWELL := 7.5
const BOGIE := 3.88
const OUTSIDE := 0.24

class Track:
	var points: PackedVector3Array
	var meters := PackedFloat32Array()
	var run: PackedFloat32Array
	var duration := 0.0
	var offset := 0.0

	func position_at(s: float) -> Vector3:
		var j := clampi(meters.bsearch(s), 1, meters.size() - 1)
		var a := meters[j - 1]
		return points[j - 1].lerp(points[j], clampf((s - a) / (meters[j] - a), 0.0, 1.0))

	func center(time: float) -> float:
		# 在南北端都停站。回程倒放同一条曲线，所以弯道前后都遵守各自限速。
		var half := duration + DWELL
		var t := fposmod(time + offset, half * 2.0)
		var x := clampf(minf(t, 2.0 * half - t) - DWELL * 0.5, 0.0, duration)
		var f := x * (run.size() - 1) / duration
		var j := mini(floori(f), run.size() - 2)
		return lerpf(run[j], run[j + 1], f - j)

	# 两端各停 7.5 秒。制动结束后再开门，发车前预留 0.46 秒闭合。
	func doors(time: float) -> float:
		var half := duration+DWELL
		var phase := fposmod(time+offset+half*.5,half)-half*.5
		return 1.-smoothstep(2.12,3.29,absf(phase))

	# 发车点取停车窗的右端。每侧列车按自己的实测行程计，不用动画时钟。
	func departure(time:float, terminal:int) -> float:
		var half:=duration+DWELL
		return ceilf(fposmod(float(terminal)*half+DWELL*.5-time-offset,2.*half))

	func destination(time: float) -> float:
		var half := duration+DWELL
		return 1. if fposmod(time+offset+DWELL*.5,2.*half)<half else 0.


var _routes: Array[Track] = []
var _pitch := 0.0
var _cabs: MultiMesh
var _cars: MultiMesh
var _time := 0.0
var _distance := 0.0
var _check := 0.0
var _active := true
var platform:ShaderMaterial
var _last_display:=Vector4(-1.,-1.,-1.,-1.)


func setup(_lv: Node3D, data: RefCounted, mat: ShaderMaterial, mobile: bool, glass: ShaderMaterial) -> void:
	name = "ShiosaiLine"
	set_process(false)
	var head: Dictionary = data.get("head")
	if not head.has("rail_runs") or not head.has("rail_pitch"):
		return
	_pitch = float(head["rail_pitch"])
	for spec: Array in head["rail_runs"]:
		var line := Track.new()
		line.points = (data.call("block", "path%d" % int(spec[0])) as PackedByteArray).to_vector3_array()
		line.run = (data.call("block", "extra." + str(spec[1])) as PackedByteArray).to_float32_array()
		line.duration = float(spec[2])
		if line.points.size() < 2 or line.run.size() < 2 or line.duration <= 0.0:
			push_warning("[harbor] 潮騒线轨迹数据无效")
			return
		line.meters.resize(line.points.size())
		line.meters[0] = 0.0
		for i in range(1, line.points.size()):
			line.meters[i] = line.meters[i - 1] + line.points[i].distance_to(line.points[i - 1])
		line.offset = 19.0 if _routes.is_empty() else -2.0
		_routes.append(line)
	if _routes.is_empty():
		return
	_distance = 355.0 if mobile else 650.0
	var suffix := "_lite" if mobile else ""
	_cabs = _batch(_coach(data,"cab",suffix,mat,glass),_routes.size()*2,not mobile,"Cab")
	_cars = _batch(_coach(data,"car",suffix,mat,glass),_routes.size(),not mobile,"Coach")
	_pose()
	set_process(true)


func _coach(data: RefCounted,kind: String,suffix: String,mat: Material,glass: Material) -> ArrayMesh:
	var shape: ArrayMesh=data.call("mesh_of","ptrain_"+kind+suffix)
	shape.surface_set_material(0,mat)
	if glass!=null:
		var panes: ArrayMesh=data.call("mesh_of","pglass_train_"+kind)
		shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,panes.surface_get_arrays(0))
		shape.surface_set_material(1,glass)
	return shape


func _batch(shape: Mesh, count: int, shadow: bool, label: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = shape
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.name = label
	mi.multimesh = mm
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


func refresh_board() -> void:
	if platform==null or _routes.size()!=2:
		return
	var display:=Vector4(_routes[0].departure(_time,0),_routes[1].departure(_time,0),
			_routes[0].departure(_time,1),_routes[1].departure(_time,1))
	if _last_display!=display:
		platform.set_shader_parameter("departures",display)
		_last_display=display


func _pose() -> void:
	for i in _routes.size():
		var route := _routes[i]
		var s := route.center(_time)
		var fraction := route.doors(_time)
		var marker := route.destination(_time)
		for j in 3:
			# 车身按两个转向架的弦定位，车厢经过曲线时各自转向，保持固定车长。
			var d := s + (j - 1) * _pitch
			var a := route.position_at(d - BOGIE)
			var b := route.position_at(d + BOGIE)
			var x := (a - b if j == 0 else b - a).normalized()
			var z := x.cross(Vector3.UP).normalized()
			var xf := Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5)

			# 烘焙轨序是 -N、+N，后端驾驶室的模型转了半周。
			# 只有站台外侧的两对车门与站名灯箱读这些值。
			var right := (i==1)!=(j==0)
			var zone := Color(fraction,1. if right else 0.,marker,1.)
			if j == 1:
				_cars.set_instance_transform(i,xf)
				_cars.set_instance_custom_data(i,zone)
			else:
				var car := 2*i+(0 if j==0 else 1)
				_cabs.set_instance_transform(car,xf)
				_cabs.set_instance_custom_data(car,zone)


func _process(dt: float) -> void:
	_time += dt
	# 即使车厢暂时在远端被剔除，站内显示仍与同一趟列车同步。
	if platform and (get_parent() as Node3D).is_visible_in_tree():
		refresh_board()
	_check -= dt
	if _check <= 0.0:
		_check = OUTSIDE
		var cam := get_viewport().get_camera_3d()
		var draw := false
		if cam != null and (get_parent() as Node3D).is_visible_in_tree():
			var p := cam.global_position
			for track: Track in _routes:
				if p.distance_squared_to(track.position_at(track.center(_time))) < _distance * _distance:
					draw = true
					break
		if draw != _active:
			_active = draw
			visible = draw
	if _active:
		_pose()
