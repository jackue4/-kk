extends Node3D
## 天罗银丝（2026-12-02 美术打磨）的弧线拖尾：荡丝 / 甩出 / 绕茧时身后一条连续的「刷」—— 朝镜头的带子沿最近 life 秒走过的路，
## 头宽尾尖（尾巴按年龄收细）、钢蓝芯 + 银白沿 + 墨边（ty_silk.gdshader 烘好网格那一档），每帧用 ImmediateMesh 重画。挂在 Vfx.root 下（名 TyTrail）。
## push(p) 每帧加一个点；stop() 之后不再加点，剩下的点老掉就自己释放。故意不写 class_name。

const TyFx := preload("res://scripts/inherit/tianluo_yinsi/ty_fx.gd")

const NODE_NAME := "TyTrail"

var aw := false
var w := 0.9
var life := 0.36
var _pts: Array = []          # [位置, 时刻]
var _t := 0.0
var _open := true
var _im: ImmediateMesh = null
var _mi: MeshInstance3D = null
var _mat: ShaderMaterial = null


static func make(aw_on: bool, width := 0.9, secs := 0.36) -> Node3D:
	if not TyFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/tianluo_yinsi/ty_trail.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("aw", aw_on)
	me.set("w", width)
	me.set("life", secs)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	_im = ImmediateMesh.new()
	_mat = TyFx.silk_mat(aw, false)
	_mat.set_shader_parameter("glow", 0.35)
	_mat.set_shader_parameter("flow", 1.6)
	_mi = MeshInstance3D.new()
	_mi.mesh = _im
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.top_level = true
	add_child(_mi)


func push(p: Vector3) -> void:
	if not _open:
		return
	if not _pts.is_empty() and (_pts.back()[0] as Vector3).distance_to(p) < 0.05:
		return
	_pts.append([p, _t])


func stop() -> void:
	_open = false


func _process(dt: float) -> void:
	_t += dt
	while not _pts.is_empty() and _t - float(_pts[0][1]) > life:
		_pts.pop_front()
	_im.clear_surfaces()
	if _pts.size() < 2:
		if not _open:
			queue_free()
		return
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var n := _pts.size()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_u := 0.0
	for i in n:
		var p: Vector3 = _pts[i][0]
		var a := clampf((_t - float(_pts[i][1])) / life, 0.0, 1.0)
		var dir: Vector3 = ((_pts[mini(i + 1, n - 1)][0] as Vector3) - (_pts[maxi(i - 1, 0)][0] as Vector3))
		dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
		var side := dir.cross(cp - p)
		side = side.normalized() if side.length_squared() > 1e-6 else Vector3.UP
		var hw := w * 0.5 * (1.0 - a) * (1.0 - a)
		var l := p - side * hw
		var r := p + side * hw
		var u := float(i) / float(n - 1)
		if i > 0:
			for q: Array in [[prev_l, prev_u, 0.0], [l, u, 0.0], [r, u, 1.0], [prev_l, prev_u, 0.0], [r, u, 1.0], [prev_r, prev_u, 1.0]]:
				_im.surface_set_normal(Vector3.UP)
				_im.surface_set_uv(Vector2(float(q[1]), float(q[2])))
				_im.surface_add_vertex(q[0])
		prev_l = l
		prev_r = r
		prev_u = u
	_im.surface_end()
