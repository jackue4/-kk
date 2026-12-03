extends MeshInstance3D
## 飞瀑凝霜（2026-12-02）的水道 / 冰道：一段贴地的带子（宽 3 米、≤ 3 米长），本机（kit 记账：冲浪判定、冰道转换）和远端（FX_LANE）同一个节点。
## 水道 = fn_water 流动的碧青 + 白沫边 + 墨边；冰道 = fn_ice 白霜面 + 冰裂纹 + 墨边。抬 4 厘米、每段错开几毫米（look-and-zfight 的规矩：叠在一起的带子别闪）。
## life 到了淡掉删掉；to_ice(life) 换成冰道重新计时。名字 "FnLane"（走查 / 远端按名字找）。故意不写 class_name。

const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")
const W := 3.0
const FADE := 0.45

var kind := 0              # 0 水道 · 1 冰道
var life := 6.0
var aw := false
var a := Vector3.ZERO      # 两头（地面高度）
var b := Vector3.ZERO
var _m: ShaderMaterial = null
static var _n := 0


static func make(pa: Vector3, pb: Vector3, k: int, secs: float, on: bool) -> MeshInstance3D:
	if not FnFx.ok():
		return null
	var d := pb - pa
	d.y = 0.0
	if d.length() < 0.2:
		return null
	var me: MeshInstance3D = (load("res://scripts/inherit/feipu_ningshuang/fn_lane.gd") as GDScript).new()
	me.name = "FnLane"
	me.set("kind", k)
	me.set("life", secs)
	me.set("aw", on)
	me.set("a", pa)
	me.set("b", pb)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	_n = (_n + 1) % 7
	var d := b - a
	var len := Vector2(d.x, d.z).length()
	mesh = FnFx.strip(len + 0.6, W)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var f := Vector3(d.x, d.y, d.z).normalized()
	var x := Vector3.UP.cross(-f).normalized()
	var up := (-f).cross(x).normalized()
	global_transform = Transform3D(Basis(x, up, -f), a - f * 0.3 + Vector3.UP * (0.04 + 0.004 * float(_n)))
	_apply()
	scale = Vector3(1.0, 1.0, 0.1)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.12)


func _apply() -> void:
	if kind == 1:
		_m = FnFx.ice_mat(aw, true, 0.88, 1.0, 0.62)
	else:
		_m = FnFx.water_mat(aw, 0.0, 0.72, 3.5)
	material_override = _m


## 水道冻成冰道（重新计时）
func to_ice(secs: float) -> void:
	if kind == 1:
		life = maxf(life, secs)
		return
	kind = 1
	life = secs
	_apply()
	_m.set_shader_parameter("crack", 1.0)
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		if _m != null:
			_m.set_shader_parameter("crack", x), 1.0, 0.3, 0.4)


func _process(dt: float) -> void:
	life -= dt
	if _m != null and life < FADE:
		_m.set_shader_parameter("age", clampf(1.0 - life / FADE, 0.0, 1.0))
	if life <= 0.0:
		queue_free()


## p（地面附近）到这段带子中线的水平距离
func dist_to(p: Vector3) -> float:
	var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0.0, p.z), Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z))
	return q.distance_to(Vector3(p.x, 0.0, p.z))


func mid() -> Vector3:
	return a.lerp(b, 0.5)


## 远端：冻住 a → b 那一段（找同一位置的水道换成冰；找不到就新铺一段冰道）
static func ice_at(pa: Vector3, pb: Vector3, secs: float, on: bool) -> void:
	if not FnFx.ok():
		return
	for c in Vfx.root.get_children():
		if str(c.name).begins_with("FnLane") and c.has_method("to_ice"):
			var ca: Vector3 = c.get("a")
			var cb: Vector3 = c.get("b")
			if ca.distance_to(pa) < 0.8 and cb.distance_to(pb) < 0.8:
				c.call("to_ice", secs)
				return
	make(pa, pb, 1, secs, on)


## 铺一条从 from 到 to 的道（地面），切成 ≤ step 米的段；返回节点列表
static func lay(from: Vector3, to: Vector3, k: int, secs: float, on: bool, step := 3.0) -> Array:
	var out: Array = []
	var d := to - from
	d.y = 0.0
	var n := maxi(int(ceil(d.length() / step)), 1)
	var prev := Vector3(from.x, FnFx.floor_at(from.x, from.z), from.z)
	for i in n:
		var t := float(i + 1) / float(n)
		var p := from.lerp(to, t)
		p.y = FnFx.floor_at(p.x, p.z)
		var seg := make(prev, p, k, secs, on)
		if seg != null:
			out.append(seg)
		prev = p
	return out
