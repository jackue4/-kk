extends Node3D
## 涩谷城市生活（CL-02）· 天上：高处飞过的客机（拖两道慢慢散开的白线）、三架编队的红战机（拖彩烟）、十字路口和海滩上空拉横幅的双翼机、
## 绕着最高那栋楼转的直升机、海边和公园上空的热气球。都按世界时钟沿大圆飞，大家看到的一样；只是画面，撞不到、打不着。
## 圆心、半径、高度对着楼高核过（cl_boot.gd 的 `--cl-test` 会再查一遍不穿楼）。故意不写 class_name。

const Clock := preload("res://scripts/world/world_clock.gd")
## [网格, 圆心, 半径, 米 / 秒（负 = 反着转）, 起点角度, 压坡度, 放大, 尾迹编号（-1 = 没有）]
const FLY := [
	["a_liner", Vector3(0, 340, -2300), 2650.0, 92.0, 0.0, 0.05, 1.7, 0],
	["a_liner2", Vector3(2300, 380, 260), 2420.0, -88.0, 2.4, -0.05, 1.7, 0],
	["a_liner", Vector3(0, 340, -2300), 2650.0, 92.0, 3.3, 0.05, 1.7, 0],
	["a_jet", Vector3(40, 238, 60), 430.0, 105.0, 0.0, 0.80, 1.8, 1],
	["a_jet", Vector3(40, 233, 60), 412.0, 100.6047, -0.056, 0.80, 1.8, 2],
	["a_jet", Vector3(40, 243, 60), 448.0, 109.3953, -0.056, 0.80, 1.8, 3],
	["a_prop", Vector3(-60, 84, -60), 130.0, 19.0, 1.0, 0.34, 1.9, -1],
	["a_prop", Vector3(80, 104, 1170), 150.0, -19.0, 0.0, -0.30, 1.9, -1],
	["a_heli", Vector3(152, 122, 125), 100.0, 14.0, 0.0, 0.16, 2.0, -1],
]
## [圆心, 半径, 换色]
const BALLOON := [[Vector3(-120, 91, 1235), 26.0, 0], [Vector3(290, 92, 1225), 30.0, 1], [Vector3(-560, 132, 40), 22.0, 1], [Vector3(-105, 98, -150), 16.0, 0]]
## 尾迹：[颜色, 多长, 起头多宽, 散开多宽, 浓淡, 左右两道各离中线多远（0 = 一道）]
const TRAIL := [[Color(1, 1, 1), 560.0, 1.1, 8.0, 0.75, 10.5], [Color(1.0, 0.62, 0.74), 170.0, 0.8, 4.6, 0.85, 0.0], [Color(0.62, 0.92, 0.88), 170.0, 0.8, 4.6, 0.85, 0.0], [Color(1.0, 0.90, 0.62), 170.0, 0.8, 4.6, 0.85, 0.0]]

const See := preload("res://scripts/city_life/cl_see.gd")
var see: See
var _reach := {}
var life: Node3D
var _mm := {}                      # 网格名 → [MultiMesh, 个数, 可见节点, 上一帧画了几个]
var _trail: Array = []             # 每架 → [材质, 节点, 上次灌的亮度, 上一帧画没画]
var _off := {}
var _far := 4000.0
var t_off := 0.0                   # 截图时拨快
# FLY / TRAIL 里每帧要用的，建好时拆成定型的列
var _hub := PackedVector3Array()
var _rad := PackedFloat64Array()
var _spd := PackedFloat64Array()
var _ang := PackedFloat64Array()
var _span := PackedFloat64Array()  # 看不看得见按多大算
var _arc := PackedFloat64Array()   # 尾迹半段弧长，-1 = 没有尾迹
var _jet := PackedByteArray()
var _lean := false                 # 手机：隔一帧算一次，中间那帧只挪画面里看得出在动的
var _hot := PackedInt32Array()     # 看得出在动的是第几架
var _seat := PackedInt32Array()    # 每架在自己那张实例表的第几格，-1 = 没出图


func setup(l: Node3D) -> void:
	life = l
	see = l.get("see")
	_lean = see.lean and not see.wide
	name = "Sky"
	_off = (l.get("head") as Dictionary)["rides"]
	var cnt := {"a_rotor": 1, "a_balloon": BALLOON.size(), "a_balloon@": BALLOON.size()}
	for f: Array in FLY:
		cnt[f[0]] = int(cnt.get(f[0], 0)) + 1
	for nm: String in cnt:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true      # 同 cl_props：网页档要有
		mm.use_custom_data = true
		mm.mesh = l.call("proto", nm + "@" if nm == "a_jet" and bool(l.get("mobile")) else nm)
		var box := mm.mesh.get_aabb()
		_reach[nm] = box.get_center().length() + .5 * box.size.length()
		mm.instance_count = int(cnt[nm])
		for i in mm.instance_count:
			mm.set_instance_color(i, Color.WHITE)
		var mi := MultiMeshInstance3D.new()
		mi.name = nm.replace("@", "_lo")
		mi.multimesh = mm
		mi.material_override = l.get("mat_car")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-5200, -50, -5200), Vector3(10400, 900, 10400))
		mm.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)      # 节点自己有盒子，不用引擎每次改动再逐架算一遍
		add_child(mi)
		mi.visible = false
		_mm[nm] = [mm, 0, mi, -1]
		await l.call("step")
	_reach["a_heli"] = maxf(_reach["a_heli"],_reach["a_rotor"])
	var strip := _strip(48)
	for f: Array in FLY:
		var out: Array = []
		if int(f[7]) >= 0:
			var t: Array = TRAIL[int(f[7])]
			for s: float in ([-1.0, 1.0] if float(t[5]) > 0.0 else [0.0]):
				var m := ShaderMaterial.new()
				m.shader = preload("res://shaders/city_life/cl_trail.gdshader")
				m.set_shader_parameter("srgb_in", not bool(l.get("compat")))
				m.set_shader_parameter("c", f[1])
				m.set_shader_parameter("r", float(f[2]) + s * float(t[5]))
				m.set_shader_parameter("dirn", signf(float(f[3])))
				m.set_shader_parameter("col", t[0])
				m.set_shader_parameter("len", t[1])
				m.set_shader_parameter("w0", t[2])
				m.set_shader_parameter("w1", t[3])
				m.set_shader_parameter("dense", t[4])
				m.set_shader_parameter("gap", 26.0 if int(f[7]) == 0 else 7.0)
				var mi := MeshInstance3D.new()
				mi.name = "Trail"
				mi.mesh = strip
				mi.material_override = m
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.custom_aabb = AABB(Vector3(-5200, -50, -5200), Vector3(10400, 900, 10400))
				add_child(mi)
				out.append([m, mi, -1.0, true])
		_trail.append(out)
	for f: Array in FLY:
		_hub.append(f[1])
		_rad.append(float(f[2]))
		_spd.append(float(f[3]))
		_ang.append(float(f[4]))
		_span.append(float(_reach[f[0]]) * float(f[6]) + 18.0)
		_arc.append(float(TRAIL[int(f[7])][1]) * 0.5 if int(f[7]) >= 0 else -1.0)
		_jet.append(1 if f[0] == "a_jet" else 0)
	_seat.resize(FLY.size())
	see.join_sight()


## 一条长带子：x = ±1 两边，z = 0 头 → 1 尾，弯成圆弧在着色器里做
func _strip(n: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for i in n + 1:
		v.append(Vector3(-1, 0, float(i) / n))
		v.append(Vector3(1, 0, float(i) / n))
		if i < n:
			ix.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2])
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


## 第 i 架在 t 时刻的样子（自检也用）
static func pose(i: int, t: float) -> Transform3D:
	var f: Array = FLY[i]
	var r: float = f[2]
	var a := fmod(float(f[4]) + float(f[3]) * t / r, TAU)
	var s := signf(float(f[3]))
	var fw := Vector3(-sin(a), 0, cos(a)) * s
	var x := Vector3.UP.cross(fw)
	var b := Basis(x, Vector3.UP, fw) * Basis(Vector3.BACK, float(f[5]))
	return Transform3D(b.scaled_local(Vector3.ONE * float(f[6])), (f[1] as Vector3) + Vector3(cos(a), 0, sin(a)) * r + Vector3(0, sin(t * 0.31 + i) * 1.6, 0))


func _put(nm: String, xf: Transform3D, uv := Vector2.ZERO) -> void:
	var e: Array = _mm[nm]
	(e[0] as MultiMesh).set_instance_transform(int(e[1]), xf)
	(e[0] as MultiMesh).set_instance_custom_data(int(e[1]), Color(uv.x, uv.y, 0, 0))
	e[1] = int(e[1]) + 1


## 歇的那帧：近处飞得快的照样每帧挪，表不重排
func _nudge() -> void:
	if _hot.is_empty():
		return
	var t := Clock.now() + t_off
	for i in _hot:
		if _seat[i] >= 0:
			var nm: String = FLY[i][0]
			var xf := pose(i, t)
			(_mm[nm][0] as MultiMesh).set_instance_transform(_seat[i], xf)
			if nm == "a_heli":
				(_mm["a_rotor"][0] as MultiMesh).set_instance_transform(0, xf * Transform3D(Basis(Vector3.UP, fmod(t * 23.0, TAU)), Vector3.ZERO))
		if _arc[i] >= 0.0:
			var angle := fmod(_ang[i] + _spd[i] * t / _rad[i], TAU)
			for e: Array in _trail[i]:
				if e[3]:
					(e[0] as ShaderMaterial).set_shader_parameter("a", angle)


func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or _mm.is_empty() or _trail.size() < FLY.size():
		return
	if _lean and see.may_rest(c3, dt, 0) and not see.loose:
		_nudge()
		return
	_hot.clear()
	var spare := 0.04 if _lean else 0.0      # 歇的那帧镜头会转开一点，远的多留一圈
	var sight := see.sight(c3)
	var cp := c3.global_position
	_far = c3.far + 200.0
	var t := Clock.now() + t_off
	var lum := lerpf(1.0, 0.42, float(life.get("night")))
	for nm: String in _mm:
		(_mm[nm] as Array)[1] = 0
	for i in FLY.size():
		# 先只算在哪（同 pose 的平移），看得见的才算朝向
		var radius := _rad[i]
		var speed := _spd[i]
		var angle := fmod(_ang[i] + speed * t / radius, TAU)
		var hub := _hub[i]
		var at := hub + Vector3(cos(angle), 0, sin(angle)) * radius + Vector3(0, sin(t * 0.31 + i) * 1.6, 0)
		var away := at.distance_to(cp)
		var on := away < _far
		var hot := false
		_seat[i] = -1
		if on and sight.covers(at, _span[i] + away * spare):
			hot = absf(speed) > away * 0.05
			var nm: String = FLY[i][0]
			var xf := pose(i, t)
			_seat[i] = int(_mm[nm][1])
			_put(nm, xf)
			if nm == "a_heli":
				_put("a_rotor", xf * Transform3D(Basis(Vector3.UP, fmod(t * 23.0, TAU)), Vector3.ZERO))
		var arc := _arc[i]
		if arc < 0.0:
			if hot:
				_hot.append(i)
			continue
		# 一道尾迹覆盖整段圆弧，不能跟着机头一起裁掉。弧中点到任一
		# 点的直线距离不超过半段弧长，另算两侧偏移、前端间隔和宽度。
		var mid := angle - signf(speed)*arc/radius
		var center := hub+Vector3(cos(mid),0.,sin(mid))*radius
		var trail_on: bool = (on or _jet[i] == 0) and sight.covers(center,arc+72.)
		for e: Array in _trail[i]:
			if e[3] != trail_on:
				e[3] = trail_on
				(e[1] as MeshInstance3D).visible = trail_on
			if not trail_on:
				continue
			hot = hot or absf(speed) > away * 0.05
			(e[0] as ShaderMaterial).set_shader_parameter("a", angle)
			if float(e[2]) != lum:
				e[2] = lum
				(e[0] as ShaderMaterial).set_shader_parameter("lum", lum)
		if hot:
			_hot.append(i)
	var off: Array = _off["a_balloon"]
	for i in BALLOON.size():
		var b: Array = BALLOON[i]
		var a := t * 0.018 + i * 2.1
		var p := (b[0] as Vector3) + Vector3(cos(a) * float(b[1]), sin(t * 0.21 + i) * 2.5, sin(a) * float(b[1]))
		var d := p.distance_to(cp)
		var u: Array = off[int(b[2])]
		if d < _far and sight.covers(p, float(_reach["a_balloon"])*1.35+18.+d*spare):
			_put("a_balloon" if d < 130.0 else "a_balloon@", Transform3D((Basis(Vector3.UP, t * 0.05 + i) * Basis(Vector3.BACK, sin(t * 0.4 + i) * 0.03)).scaled(Vector3.ONE * 1.35), p), Vector2(float(u[0]), float(u[1])))
	for nm: String in _mm:
		var e: Array = _mm[nm]
		if int(e[1]) != int(e[3]):
			e[3] = e[1]
			(e[0] as MultiMesh).visible_instance_count = int(e[1])
			(e[2] as MultiMeshInstance3D).visible = int(e[1]) > 0
