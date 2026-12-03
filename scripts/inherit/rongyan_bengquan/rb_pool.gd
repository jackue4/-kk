extends Node3D
## 熔岩崩拳的一滩熔池 / 一条熔脉（只管画；判定在 kit 的 _pools 里）。本机 kit 和联机 remote_fx 同一个节点。
##   shape 0 熔池：圆，半径 r，池心 c（地面）
##   shape 1 熔脉 / 熔河：从 a 到 b 的长条，宽 w；reveal_t 秒里沿长度铺开（跟着地裂前锋）
## 画面：rb_lava 贴花（12-02 第二版：地裂透光 —— 网状发光裂缝 + 很淡的烫痕 + 一圈细边界，不再铺整块熔岩贴图）+
##   从裂缝里一直往上舔的虚影火苗 / 热烟（平躺的贴花从身后看会扁，体积靠往上窜的火）。
##   life 秒后冷成黑壳淡掉；boil_for(sec) = 要喷发了（壳化开、整片发白、翻泡加快）；erupt() = 喷完（0.35 秒淡掉）。
## 不放 static var；一个节点一个火团驱动（dragon_breath，cap 28）。故意不写 class_name。

const RbFx := preload("res://scripts/inherit/rongyan_bengquan/rb_fx.gd")

var shape := 0
var c := Vector3.ZERO
var r := 3.0
var a := Vector3.ZERO
var b := Vector3.ZERO
var w := 2.4
var life := 6.0
var aw := false
var reveal_t := 0.22

var _t := 0.0
var _mi: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _drv: Node3D = null
var _boil := 0.0
var _boil_rate := 0.0
var _out := -1.0               # 喷完 / 被顶掉：淡出进度（-1 = 没在淡）
var _out_dur := 0.35
var _len := 1.0


## 建一滩（挂 Vfx.root）；没画面环境时返回 null
static func make_pool(center: Vector3, radius: float, dur: float, aw_on: bool) -> Node3D:
	if not RbFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/rongyan_bengquan/rb_pool.gd") as GDScript).new()
	me.set("shape", 0)
	me.set("c", center)
	me.set("r", radius)
	me.set("life", dur)
	me.set("aw", aw_on)
	Vfx.root.add_child(me)
	return me


static func make_strip(from: Vector3, to: Vector3, width: float, dur: float, aw_on: bool, reveal := 0.3) -> Node3D:
	if not RbFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/rongyan_bengquan/rb_pool.gd") as GDScript).new()
	me.set("shape", 1)
	me.set("a", from)
	me.set("b", to)
	me.set("w", width)
	me.set("life", dur)
	me.set("aw", aw_on)
	me.set("reveal_t", reveal)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	top_level = true
	var size: Vector2
	var xf: Transform3D
	if shape == 1:
		var d := b - a
		d.y = 0.0
		_len = maxf(d.length(), 0.5)
		var f := d / _len if _len > 0.01 else Vector3.FORWARD
		var right := Vector3.UP.cross(f).normalized()
		var mid := (a + b) * 0.5
		mid.y = minf(a.y, b.y)
		size = Vector2(w, _len + w)
		xf = Transform3D(Basis(right * size.x, Vector3.UP, f * size.y), mid + Vector3.UP * 0.07)
		c = mid
	else:
		size = Vector2(r * 2.0, r * 2.0)
		xf = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(size.x, 1.0, size.y)), c + Vector3.UP * 0.07)
	_mat = RbFx.lava_mat(shape, aw, size)
	_mat.set_shader_parameter("reveal", 0.0)
	_mi = MeshInstance3D.new()
	_mi.mesh = RbFx.plane()
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 4.0
	add_child(_mi)
	_mi.top_level = true
	_mi.global_transform = xf
	_start_driver()


## 池面往上冒的东西：火星 / 烟 / 气泡（冒泡要喷发时翻得更凶）
func _start_driver() -> void:
	var wr: WeakRef = weakref(self)
	var lite := Vfx.lite
	var st := {"acc": 0.0}
	var tick := func(nd: Variant, dt: float, _tt: float) -> bool:
		var me: Variant = wr.get_ref()
		if me == null or not is_instance_valid(me):
			return false
		var pool := me as Node3D
		var k := float(pool.call("activity"))
		if k <= 0.0:
			return float(pool.get("_out")) < 0.0
		var rate := (9.0 + 7.0 * float(pool.call("area_k"))) * k * (0.5 if lite else 1.0)
		st["acc"] = float(st["acc"]) + dt * rate
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var p: Vector3 = pool.call("rand_point")
			var boil := float(pool.get("_boil"))
			if randf() < 0.8:
				# 虚影火苗：从裂缝里往上舔（细高、暗边），要喷发时窜得更高更旺
				nd.puff(p + Vector3.UP * 0.1, Vector3(randf_range(-0.3, 0.3), randf_range(2.2, 3.6) + 6.0 * boil, randf_range(-0.3, 0.3)),
						randf_range(0.3, 0.45), 0.22, randf_range(0.55, 0.9) + 0.7 * boil, randf_range(0.55, 1.0), 2.0, 1.6, 1.5, 1.0)
			else:
				# 一缕热烟
				nd.puff(p + Vector3.UP * 0.4, Vector3(randf_range(-0.3, 0.3), randf_range(1.0, 1.8), randf_range(-0.3, 0.3)),
						randf_range(0.8, 1.1), 0.35, randf_range(1.0, 1.4), 0.08, 1.0, 0.8, 1.2, 0.6)
		return true
	_drv = RbFx.driver(aw, tick, 40)


## 冒东西的强度（0 = 不冒了）
func activity() -> float:
	if _out >= 0.0:
		return 0.0
	return 1.0 - clampf((_t - (life - 1.2)) / 1.2, 0.0, 1.0) * 0.8


## 面积系数（大池冒得多）
func area_k() -> float:
	return clampf((_len * w) / 20.0, 0.3, 2.0) if shape == 1 else clampf(r * r / 9.0, 0.3, 2.0)


## 池里随便一点（已铺开的部分，地面）
func rand_point() -> Vector3:
	if shape == 1:
		var rv := clampf(_t / maxf(reveal_t, 0.01), 0.0, 1.0)
		var t := randf() * rv
		var d := b - a
		d.y = 0.0
		var f := d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
		var side := f.cross(Vector3.UP).normalized()
		var p := a.lerp(Vector3(b.x, a.y, b.z), t) + side * randf_range(-w * 0.4, w * 0.4)
		p.y = c.y
		return p
	var ang := randf() * TAU
	return c + Vector3(cos(ang), 0.0, sin(ang)) * r * sqrt(randf()) * 0.85


func boil_for(sec: float) -> void:
	_boil_rate = 1.0 / maxf(sec, 0.05)


## 喷完 / 被顶掉：淡掉（不再冒东西）
func erupt(dur := 0.35) -> void:
	if _out >= 0.0:
		return
	_out = 0.0
	_out_dur = maxf(dur, 0.05)


func alive() -> bool:
	return is_inside_tree() and _out < 0.0


func _process(dt: float) -> void:
	_t += dt
	if _mat == null:
		return
	# 长出来：圆 = 半径从小弹到满；长条 = 沿长度铺开
	var rv := clampf(_t / maxf(reveal_t, 0.01), 0.0, 1.0)
	_mat.set_shader_parameter("reveal", rv if shape == 1 else (1.0 - (1.0 - rv) * (1.0 - rv)))
	_mat.set_shader_parameter("age", clampf((_t - (life - 1.6)) / 1.6, 0.0, 1.0) * 0.9 + clampf(_t / life, 0.0, 1.0) * 0.1)
	if _boil_rate > 0.0:
		_boil = minf(_boil + _boil_rate * dt, 1.0)
		_mat.set_shader_parameter("boil", _boil)
	if _out >= 0.0:
		_out += dt / _out_dur
		_mat.set_shader_parameter("alpha", 1.0 - clampf(_out, 0.0, 1.0))
		_mat.set_shader_parameter("boil", maxf(_boil, 1.0 - _out))
		if _out >= 1.0:
			queue_free()
		return
	if _t >= life:
		queue_free()


func _exit_tree() -> void:
	if _mi != null and is_instance_valid(_mi):
		_mi.queue_free()
