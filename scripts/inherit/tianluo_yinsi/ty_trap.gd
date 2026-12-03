extends Node3D
## 天罗银丝（2026-12-02）留在场上的丝：绊丝（WIRE，两头钉在地上的一根，离地 1 米）· 天罗网（NET，地上一张，先从上面罩下来）·
## 天罗地网（DOME，半球网，网边是墙）。挂在 Vfx.root 下（名 TyTrap）。
## 判定在放的那台机器的 kit 里（solid = true 的才算）；远端只画（solid = false）。snap() = 绊丝断（两头弹回去）、reel_to() = 收网（往中心缩、断成银屑）。
## 故意不写 class_name。

const TyFx := preload("res://scripts/inherit/tianluo_yinsi/ty_fx.gd")

const NODE_NAME := "TyTrap"
enum K { WIRE, NET, DOME }

var kind := K.WIRE
var aw := false
var solid := false
var life := 5.0
var age := 0.0
var a := Vector3.ZERO          # 绊丝两头
var b := Vector3.ZERO
var c := Vector3.ZERO          # 网心（地面）
var r := 3.5
var land_t := 0.0              # 网：罩下来要多久（这之前不算落地）
var done := false
var _mi: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _pins: Array = []


static func _new(k: int, aw_on: bool, is_solid: bool, secs: float) -> Node3D:
	var me: Node3D = (load("res://scripts/inherit/tianluo_yinsi/ty_trap.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("kind", k)
	me.set("aw", aw_on)
	me.set("solid", is_solid)
	me.set("life", secs)
	return me


static func wire(pa: Vector3, pb: Vector3, secs: float, aw_on: bool, is_solid: bool) -> Node3D:
	if not TyFx.ok():
		return null
	var me := _new(K.WIRE, aw_on, is_solid, secs)
	me.set("a", pa)
	me.set("b", pb)
	Vfx.root.add_child(me)
	return me


static func net(center: Vector3, radius: float, secs: float, aw_on: bool, is_solid: bool, delay := 0.4) -> Node3D:
	if not TyFx.ok():
		return null
	var me := _new(K.NET, aw_on, is_solid, secs + delay)
	me.set("c", center)
	me.set("r", radius)
	me.set("land_t", delay)
	Vfx.root.add_child(me)
	return me


static func dome(center: Vector3, radius: float, secs: float, aw_on: bool, is_solid: bool) -> Node3D:
	if not TyFx.ok():
		return null
	var me := _new(K.DOME, aw_on, is_solid, secs)
	me.set("c", center)
	me.set("r", radius)
	me.set("land_t", 0.3)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	match kind:
		K.WIRE:
			_mat = TyFx.silk_mat(aw, true)
			_mi = TyFx.mesh_node(TyFx.strand_mesh(), _mat, self)
			_mi.top_level = true
			TyFx.place(_mi, a, b, 0.11)
			for p: Vector3 in [a, b]:
				var pin := TyFx.mesh_node(TyFx.strand_mesh(), _mat, self)
				pin.top_level = true
				var g := Vector3(p.x, TyFx.floor_at(p.x, p.z), p.z)
				TyFx.place(pin, g, p + Vector3.UP * 0.15, 0.09)
				_pins.append(pin)
		K.NET:
			_mat = TyFx.silk_mat(aw)
			_mi = TyFx.mesh_node(TyFx.web_mesh(), _mat, self)
			_mi.top_level = true
			_mi.global_position = c + Vector3.UP * 3.0
			_mi.scale = Vector3(r * 0.3, 1.0, r * 0.3)
			_mat.set_shader_parameter("glow", 0.6)
		K.DOME:
			_mat = TyFx.silk_mat(aw)
			_mi = TyFx.mesh_node(TyFx.dome_mesh(), _mat, self)
			_mi.top_level = true
			_mi.global_position = c
			_mi.scale = Vector3(r, r * 0.05, r)
			_mat.set_shader_parameter("glow", 0.8)


func _process(dt: float) -> void:
	age += dt
	if done:
		return
	match kind:
		K.NET:
			if age < land_t:
				var u := clampf(age / maxf(land_t, 0.01), 0.0, 1.0)
				var e := u * u
				_mi.global_position = c + Vector3.UP * lerpf(3.0, 0.06, e)
				_mi.scale = Vector3.ONE * 0.0 + Vector3(r * lerpf(0.3, 1.0, sqrt(u)), 1.0, r * lerpf(0.3, 1.0, sqrt(u)))
			else:
				_mi.global_position = c + Vector3.UP * 0.06
				_mi.scale = Vector3(r, 1.0, r)
				_mi.rotation.y += dt * 0.08
				_mat.set_shader_parameter("glow", maxf(0.6 - (age - land_t) * 1.5, 0.0))
		K.DOME:
			var u2 := clampf(age / maxf(land_t, 0.01), 0.0, 1.0)
			_mi.scale = Vector3(r, r * maxf(u2 * u2 * (3.0 - 2.0 * u2), 0.05), r)
			_mat.set_shader_parameter("glow", maxf(0.8 - age * 1.2, 0.15))
	var left := life - age
	if left < 0.3:
		TyFx.set_fade(_mat, left / 0.3)
	if left <= 0.0:
		queue_free()


## 现在算不算数（网罩下来之前不算；断了 / 收了不算）
func live() -> bool:
	return solid and not done and age >= land_t and age < life


func center_pos() -> Vector3:
	return a.lerp(b, 0.5) if kind == K.WIRE else c


## 绊丝：p 离这根丝多远
func seg_dist(p: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-4), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## 网 / 半球网：水平离网心多远
func flat_dist(p: Vector3) -> float:
	return Vector2(p.x - c.x, p.z - c.z).length()


func set_glow(x: float) -> void:
	if _mat != null and not done:
		_mat.set_shader_parameter("glow", x)


## 绊丝断：两半往两头的钉弹回去、一地银屑
func snap() -> void:
	if done:
		return
	done = true
	var mid := a.lerp(b, 0.5)
	TyFx.shards(mid, aw, 0.9)
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void: _snap_draw(mid, u), 0.0, 1.0, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float) -> void: TyFx.set_fade(_mat, x), 1.0, 0.0, 0.2)
	tw.tween_callback(queue_free)


func _snap_draw(mid: Vector3, u: float) -> void:
	if is_instance_valid(_mi):
		TyFx.place(_mi, a, mid.lerp(a, u), 0.11)


## 收网：往 p 缩过去（dur 秒），断成银屑没掉
func reel_to(p: Vector3, dur := 0.3) -> void:
	if done:
		return
	done = true
	if _mat != null:
		_mat.set_shader_parameter("glow", 1.0)
	var tw := create_tween()
	if kind == K.WIRE:
		tw.tween_method(func(u: float) -> void: _reel_draw(p, u), 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		var tw2 := create_tween()
		tw2.set_parallel(true)
		tw2.tween_property(_mi, "scale", Vector3(0.2, 0.2, 0.2), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw2.tween_property(_mi, "global_position", p, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(dur)
	tw.tween_method(func(x: float) -> void: TyFx.set_fade(_mat, x), 1.0, 0.0, 0.15)
	tw.tween_callback(queue_free)


func _reel_draw(p: Vector3, u: float) -> void:
	if is_instance_valid(_mi):
		TyFx.place(_mi, a.lerp(p, u), b.lerp(p, u), 0.11)
		for pin: MeshInstance3D in _pins:
			pin.visible = u < 0.3
