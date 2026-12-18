extends Node3D
## 一柄「名剑」（雷 / 山 / 月 / 葬）不在它手里时的样子：插在地上（能打）、在天上飞、没了。故意不写 class_name。
## plant(落点) 立刻插好；fly(起点, 落点, 秒, 到了干什么) 一道弧飞过去再插下；chase(起点, 追谁, 速度, 到了干什么) 追着人飞；vanish() 收掉。

const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const SH_MARK := preload("res://shaders/sword_god/sg_mark.gdshader")
const Combat := preload("res://scripts/combat.gd")

const K := 3.0                     # 和拿在手里一样大（sg_body.SC）
const GRIP := 3.5                  # 插着的时候握把离地多高：刚好在它胸前，伸手就能拔（吕布胳膊短，比原来低）

enum B { GONE, PLANTED, FLY }

var id := "thunder"
var st := B.GONE
var at := Vector3.ZERO             # 插在哪（地面）
var want := 0.0                    # 它盯上这柄了
var held := false                  # 飞着碰到人、等晚按的弹反（sg_volley.hold）：停在半空
var hurt := 0.0                    # 快碎了（0~1）
var mi: MeshInstance3D
var mat: ShaderMaterial
var mark: MeshInstance3D
var mark_mat: ShaderMaterial
var vel := Vector3.ZERO
var _t := 0.0
var _shake := 0.0
var _tick := Callable()
var _lean := Basis.IDENTITY
var _emit := 0.0


func setup(nm: String, sun: Vector3) -> void:
	id = nm
	name = "Blade_" + nm
	top_level = true
	mi = MeshInstance3D.new()
	mi.mesh = Rig.mesh_of(nm)
	mat = Rig.blade_mat(nm)
	mat.set_shader_parameter("shade_dir", sun)
	mi.material_override = mat
	mi.extra_cull_margin = 3.0
	add_child(mi)
	mark = MeshInstance3D.new()
	var q := QuadMesh.new()
	mark.mesh = q
	mark_mat = ShaderMaterial.new()
	mark_mat.shader = SH_MARK
	var p: Dictionary = Rig.PALS[nm]
	mark_mat.set_shader_parameter("col", p["c_body"])
	mark.material_override = mark_mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.custom_aabb = AABB(Vector3(-30, -5, -30), Vector3(60, 80, 60))
	mark.top_level = true
	add_child(mark)
	visible = false
	mark.visible = false


func pal() -> Dictionary:
	return Rig.PALS[id]


## 握把正中离地多高
func grip_h() -> float:
	return minf(float(Rig.SWORD_LEN[id]) * K - 0.55, GRIP)


## 拔剑时它站哪：脸朝 f（朝着主角），剑在右手边身前
func perch_p(f := Vector3.FORWARD) -> Vector3:
	return at - f * 1.15 - f.cross(Vector3.UP) * 1.0


func mid() -> Vector3:
	return at + Vector3.UP * 1.7 if st == B.PLANTED else global_position


func planted() -> bool:
	return st == B.PLANTED


func plant(p: Vector3, fx := true) -> void:
	st = B.PLANTED
	at = p
	want = 0.0
	hurt = 0.0
	_tick = Callable()
	var a := randf() * TAU
	_lean = Basis(Vector3(cos(a), 0.0, sin(a)), randf_range(0.05, 0.17))
	_pose_planted()
	visible = true
	mark.visible = true
	mark.global_position = p + Vector3.UP * (grip_h() + 0.6)
	mat.set_shader_parameter("crackk", 0.0)
	mat.set_shader_parameter("form", 1.0)
	_shake = 1.0
	if fx:
		Nv.ring(p + Vector3.UP * 0.1, 0.6, 5.0, 0.5, -1.0, 0.8)
		Nv.sparks(p + Vector3.UP * 0.3, 14, 14.0, 0.3, Vector3.UP, 0.9, 0.6, -22.0, (pal()["c_hot"] as Color))
		Nv.flare(p + Vector3.UP * 1.6, 4.5, 0.28, {"power": 0.4, "pal": pal()})


func _pose_planted() -> void:
	var b := _lean * Basis(Vector3.RIGHT, PI)
	global_transform = Transform3D(b.scaled_local(Vector3.ONE * K), at + _lean.y * grip_h())


func vanish() -> void:
	st = B.GONE
	visible = false
	mark.visible = false
	want = 0.0
	_tick = Callable()


## 剑尖朝 d 摆在 p
func aim(p: Vector3, d: Vector3, k := 1.3, roll := 0.0) -> void:
	var y := d.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var b := Basis(x, y, x.cross(y))
	global_transform = Transform3D((b * Basis(Vector3.UP, roll)).scaled_local(Vector3.ONE * k), p)


func fly(from: Vector3, to: Vector3, sec: float, peak: float, done: Callable) -> void:
	st = B.FLY
	visible = true
	mark.visible = false
	_t = 0.0
	var s := {"last": from}
	_tick = func(dt: float) -> void:
		_t += dt
		var u := clampf(_t / sec, 0.0, 1.0)
		var p := from.lerp(to, u) + Vector3.UP * peak * 4.0 * u * (1.0 - u)
		var d: Vector3 = p - (s["last"] as Vector3)
		s["last"] = p
		aim(p, d if d.length_squared() > 1e-6 and u < 0.96 else Vector3.DOWN, lerpf(1.3, K, u), _t * 16.0)
		_dust(p, d, dt)
		if u >= 1.0:
			plant(to)
			if done.is_valid():
				done.call()


## 追着飞：fn() 给出要打中的点；离得够近就 done()
func chase(from: Vector3, fn: Callable, spd: float, done: Callable) -> void:
	st = B.FLY
	visible = true
	mark.visible = false
	_t = 0.0
	var s := {"p": from, "d": Vector3.UP}
	_tick = func(dt: float) -> void:
		_t += dt
		var to: Vector3 = fn.call()
		var p: Vector3 = s["p"]
		var want_d := (to - p).normalized()
		var d: Vector3 = (s["d"] as Vector3).lerp(want_d, 1.0 - exp(-(6.0 + _t * 26.0) * dt)).normalized()
		s["d"] = d
		var v := lerpf(16.0, spd, clampf(_t / 0.3, 0.0, 1.0))
		var np := p + d * v * dt
		s["p"] = np
		aim(np, d, 1.7, _t * 22.0)
		_dust(np, d, dt)
		if np.distance_to(to) < maxf(v * dt * 1.2, 1.3) or _t > 4.0:
			vanish()
			done.call()


func _dust(p: Vector3, d: Vector3, dt: float) -> void:
	_emit += dt * (45.0 if Nv.lite else 110.0)
	while _emit >= 1.0:
		_emit -= 1.0
		Nv.emit(Nv.SPARK, p + Nv.rand_dir() * 0.35, -d.normalized() * randf_range(2.0, 9.0), randf_range(0.2, 0.45), 0.32, 0.05, 0.8, 1.0, 0.0, 2.4, 0.0, pal()["c_hot"])


func hit(k: float) -> void:
	hurt = k
	_shake = 1.0
	mat.set_shader_parameter("crackk", k)


func tick(dt: float) -> void:
	if _tick.is_valid() and not held:
		_tick.call(dt)
	if st != B.PLANTED:
		return
	_t += dt
	var w := want
	mark_mat.set_shader_parameter("want", w)
	mark_mat.set_shader_parameter("k", lerpf(0.55, 1.5, w))
	mark_mat.set_shader_parameter("len", lerpf(22.0, 46.0, w))
	mat.set_shader_parameter("charge", w * 0.9)
	mat.set_shader_parameter("glow", 1.0 + w * 0.8 + 0.25 * sin(_t * 2.4))
	if _shake > 0.01:
		_shake *= exp(-6.0 * dt)
		_pose_planted()
		global_position += _lean.x * sin(_t * 60.0) * 0.10 * _shake
		rotate_object_local(Vector3.FORWARD, sin(_t * 47.0) * 0.05 * _shake)
