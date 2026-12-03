extends Node3D
## 枯木回春印（2026-12-02）的准星圈：扎根时摇杆推的那一圈（贴地 2.4 米树根纹 + 立着的一圈短光幕，从身后的镜头看得清），挂 Vfx.root。
## 本机由 kit 摆位置（place）；联机远端（puppet）按 FX_RETICLE 每 0.25 秒一包摆，0.6 秒没新包自己淡掉。
## 不判定（判定在 kit）。故意不写 class_name。

const KhFx := preload("res://scripts/inherit/kumu_huichunyin/kh_fx.gd")

const R := 1.2

var aw := false
var puppet := false
var ttl := 0.6
var _ring: MeshInstance3D = null
var _tube: MeshInstance3D = null
var _t := 0.0
var _a := 0.0
var _want := Vector3.INF
var _on := true


static func make(aw_on: bool, as_puppet := false) -> Node3D:
	if not KhFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/kumu_huichunyin/kh_reticle.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("puppet", as_puppet)
	me.name = "KhReticle"
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	_ring = KhFx.mark_node(0, aw, R)
	add_child(_ring)
	_ring.position = Vector3.UP * 0.07
	_tube = KhFx.mark_node(2, aw, R * 0.92, 0.7)
	add_child(_tube)
	_tube.position = Vector3.UP * 0.35
	scale = Vector3.ONE * 0.2


func place(p: Vector3) -> void:
	if _want == Vector3.INF:
		global_position = p
	_want = p
	_t = 0.0
	_on = true


func hide_out() -> void:
	_on = false


func _process(dt: float) -> void:
	_t += dt
	if _want != Vector3.INF:
		global_position = global_position.lerp(_want, minf(1.0, dt * (10.0 if puppet else 30.0)))
	if puppet and _t > ttl:
		_on = false
	_a = move_toward(_a, 1.0 if _on else 0.0, dt * 6.0)
	scale = Vector3.ONE * lerpf(0.3, 1.0, _a) * (0.75 if puppet else 1.0)
	var m := _ring.material_override as ShaderMaterial
	m.set_shader_parameter("spin", _t * 0.8)
	m.set_shader_parameter("alpha", _a * (0.55 if puppet else 1.0))
	m.set_shader_parameter("blink", 0.5 + 0.5 * sin(_t * 5.0))
	var m2 := _tube.material_override as ShaderMaterial
	m2.set_shader_parameter("spin", _t)
	m2.set_shader_parameter("alpha", _a * (0.45 if puppet else 0.85))
	visible = _a > 0.01
	if not _on and _a <= 0.0 and puppet:
		queue_free()
