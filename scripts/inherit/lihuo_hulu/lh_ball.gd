extends Node3D
## 离火葫芦（2026-12-02）一颗飞行中的火珠 / 火球（只管画）：方块火珠（lh_fx.bead_mesh，火色 + 墨线、自转）+ 身后一串火团拖尾（dragon_breath 画面驱动）。
## 本机：kit_lihuo_hulu 每帧 place(p, dir) 驱动（判定在 kit），炸 / 灭 finish()；远端：fly(p, dir, speed, range, home, turn) 自己飞，撞地 / 飞满自己炸（LhFx.boom）。
## 挂 Vfx.root（top_level），进 LhFx.GROUP。延时回调先 is_instance_valid；拖尾的回调只攥 WeakRef。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/lihuo_hulu/lh_fx.gd")

var aw := false
var hot := false
var radius := 0.5            # 画面半径（米）
var boom_r := 3.5            # 远端自己炸的半径
var remote := false

var _mesh: MeshInstance3D = null
var _drv: Node3D = null
var _p := Vector3.ZERO
var _dir := Vector3.FORWARD
var _self := false
var _speed := 30.0
var _left := 0.0
var _home_wr: WeakRef = null
var _turn := 0.0
var _done := false
var _spin := 0.0


static func make(a: bool, h: bool, r: float, is_remote := false) -> Node3D:
	if not LhFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/lihuo_hulu/lh_ball.gd") as GDScript).new()
	me.set("aw", a)
	me.set("hot", h)
	me.set("radius", r)
	me.set("remote", is_remote)
	me.add_to_group(LhFx.GROUP)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	_mesh = MeshInstance3D.new()
	_mesh.mesh = LhFx.bead_mesh()
	_mesh.material_override = LhFx.shared_flame(aw)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	# 拖尾：每帧从火珠后面喷两团火（往后、往上翻）
	var me_wr: WeakRef = weakref(self)
	var r := radius
	_drv = LhFx.driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		var b: Node3D = me_wr.get_ref() as Node3D
		if b == null or not is_instance_valid(b) or bool(b.get("_done")):
			return false
		var p: Vector3 = b.get("_p")
		var d: Vector3 = b.get("_dir")
		for i in (2 if not Vfx.lite else 1):
			nd.call("puff", p - d * r * randf_range(0.4, 1.0) + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2)) * r,
					-d * randf_range(2.0, 4.0) + Vector3.UP * 1.2, randf_range(0.28, 0.42), r * 1.1, r * randf_range(1.5, 2.1), randf_range(0.5, 0.95), 1.6, 2.5, 2.0)
		return true, hot)


func place(p: Vector3, dir: Vector3) -> void:
	if _done:
		return
	_p = p
	if dir.length_squared() > 1e-6:
		_dir = dir.normalized()
	_spin += 0.35
	global_position = p
	_mesh.transform = Transform3D(Basis.from_euler(Vector3(_spin * 0.7, _spin, _spin * 0.4)).scaled(Vector3.ONE * radius / 1.5), Vector3.ZERO)


func fly(p: Vector3, dir: Vector3, speed: float, rng: float, home: Node3D = null, turn := 0.0) -> void:
	_self = true
	_speed = speed
	_left = rng
	_home_wr = weakref(home) if home != null else null
	_turn = turn
	place(p, dir)


## 收：火珠灭（炸的画面由调用方画）
func finish() -> void:
	if _done:
		return
	_done = true
	queue_free()


func pos() -> Vector3:
	return _p


func _process(dt: float) -> void:
	if _done or not _self:
		return
	var h: Node3D = _home_wr.get_ref() as Node3D if _home_wr != null else null
	if h != null and is_instance_valid(h) and _turn > 0.0:
		var want := (h.global_position + Vector3.UP * 1.1 - _p).normalized()
		var ang := _dir.angle_to(want)
		if ang > 1e-3 and ang < 1.6:
			var ax := _dir.cross(want)
			if ax.length_squared() > 1e-8:
				_dir = _dir.rotated(ax.normalized(), minf(ang, _turn * dt)).normalized()
	var step := _speed * dt
	var np := _p + _dir * step
	_left -= step
	var gy := LhFx.floor_at(np)
	if np.y <= gy + radius * 0.5 or _left <= 0.0:
		np.y = maxf(np.y, gy + 0.2)
		LhFx.boom(np, boom_r, aw, hot)
		finish()
		return
	place(np, _dir)
