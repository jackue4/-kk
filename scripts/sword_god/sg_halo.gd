extends Node3D
## 三阶的剑轮：它身后一把打开的剑扇，每套招后面跟着射几柄（先画线，半秒后到）。挂在 sg_boss 下。故意不写 class_name。

const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const SgFx := preload("res://scripts/sword_god/sg_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Combat := preload("res://scripts/combat.gd")

const N := 7
const KIND: Array[int] = [1, 0, 2, 1, 2, 0, 1]
const LEN := 46.0

var b: Node3D = null               # sg_boss
var on := false
var _it: Array = []                # [节点, 长出来多少, 冷却]
var _t := 0.0


func show_on(v: bool) -> void:
	on = v
	if not v or not _it.is_empty():
		return
	for i in N:
		var m := MeshInstance3D.new()
		m.mesh = Rig.mesh_of("god%d" % KIND[i])
		var mt: ShaderMaterial = Rig.blade_mat("burial")
		mt.set_shader_parameter("shade_dir", b.get("sun"))
		mt.set_shader_parameter("hue", Color(1.0, 0.25, 0.28))
		m.material_override = mt
		m.top_level = true
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_it.append([m, 0.0, 0.12 * float(absi(i - 3))])


func _process(delta: float) -> void:
	if _it.is_empty():
		return
	var dt: float = Combat.cdt(delta)
	_t += dt
	var bk: Basis = b.global_basis
	var z := bk.z.normalized()
	var c: Vector3 = (b.call("aim_point") as Vector3) + z * 1.8 + Vector3.UP * 1.1
	for i in N:
		var e: Array = _it[i]
		var m: MeshInstance3D = e[0]
		e[2] = maxf(float(e[2]) - dt, 0.0)
		var up := on and float(e[2]) <= 0.0
		e[1] = move_toward(float(e[1]), 1.0 if up else 0.0, dt * (1.6 if up else 20.0))
		var k := float(e[1])
		m.visible = k > 0.02 and b.visible
		if not m.visible:
			continue
		var a := (float(i) - 3.0) * 0.40 + sin(_t * 0.9) * 0.04
		var out := (bk.x.normalized() * sin(a) + Vector3.UP * cos(a)).normalized()
		var h := (3.7 if i % 2 == 0 else 3.0) * k
		var y := -out                       # 剑尖朝外：模型的 y 从尖到柄
		m.global_transform = Transform3D(Basis(y.cross(z).normalized(), y, z).scaled_local(Vector3.ONE * h), c + out * (1.5 + h))


func fire(cnt: int) -> void:
	if not on or _it.is_empty():
		return
	for j in cnt:
		b.call("_at", 0.12 * float(j), _one.bind((j * 3 + 1) % N))


func _one(i: int) -> void:
	var e: Array = _it[i]
	var a: Vector3 = (e[0] as Node3D).global_position
	var d := ((b.call("tgt_center") as Vector3) + (b.call("tgt_vel") as Vector3) * 0.45 - a).normalized()
	b.call("_live", Nv.line(a, a + d * LEN, 0.52, 0.10, 0.08, Rig.PALS["burial"]))
	b.call("_at", 0.52, func() -> void:
		e[2] = 1.4
		e[1] = 0.0
		b.call("_snd", "sword_sea_fire", -6.0, 1.3)
		SgFx.bolt(a, a + d * LEN, 0.2, 0.2, Color(1.0, 0.2, 0.25), 0.0, 3)
		b.call("_line_hit", b.call("_tag", "ha"), a, a + d * LEN, 0.8, b.call("_i", 6.0, false, 5.0), 0.08))
