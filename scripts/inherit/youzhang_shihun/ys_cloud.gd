extends Node3D
## 上古传承「幽瘴噬魂」的瘴雾（2026-12-02；设计 _tasks/inherit/youzhang_shihun/DESIGN.md 第三节）—— 场地：本机 kit 建一份（local = true，判定 / 瘴蚀 / 透视都按它算），
## 对面机器上 remote_fx 的 FX_CLOUD 建一份同样的（local = false，只画 + 遮眼检测：本机主角在雾里 → ys_veil.blind()，不改他的位置 / 输入）。
## 画面（动漫风，不做灰半透明的软雾）：
##   · 雾团 = 化龙龙焰的离散火团（dragon_breath 的 MultiMesh，dragon_fire 四段硬色阶 + 墨边）换瘴雾配色：深紫身、品红焰、毒绿芯、墨边，
##     一半贴着边界转（边界读得出 —— 「雾看得见、走出去」），一半在里面慢慢翻；贴着镜头的雾团着色器自己淡掉（镜头在雾里也不糊屏）
##   · 雾底一圈环（深色厚环 + 品红亮边，慢慢转）= 雾的范围；雾里两三只骨白小骷髅慢慢游、偶尔咯咯一笑
## 范围：水平 ≤ r、竖直 ±0.75 r（贴地的雾往下一直算到地面）。到时 / end_now()：先不再算「在雾里」，雾团烧完、环缩掉后自己释放。
## 故意不写 class_name。

const YsFx := preload("res://scripts/inherit/youzhang_shihun/ys_fx.gd")
const YsVeil := preload("res://scripts/inherit/youzhang_shihun/ys_veil.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/youzhang_shihun/ys_cloud.gd"
const GROUP := "ys8_cloud"
const VK := 0.75             # 竖直半高 = VK × r

var center := Vector3.ZERO
var r := 4.5
var life := 5.0
var aw := false
var heavy := false           # 瘴海：遮眼更重
var local := true
var cid := 0
var floor_y := -1e9          # 雾底下的地面（建的人给；没给就当没有地面）
var age := 0.0
var ending := false
var veiled := 0.0            # 远端：这团雾遮了本机主角多久（自检读）

var _puffer: Node3D = null
var _ring: MeshInstance3D = null
var _ring_m: ShaderMaterial = null
var _ring_y := 0.0
var _skulls: Array = []
var _acc := 0.0
var _pl_wr: WeakRef = null
var _end_t := 0.0
var _self_in := false        # 本机：放雾的人自己在这团雾里（新冒的雾团半透 —— 「你在雾里看得穿」；对手那边照旧全实）


static func spawn(c: Vector3, rad: float, sec: float, aw_on: bool, heavy_on: bool, is_local: bool, id: int, ground := -1e9) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var n: Node3D = (load(PATH) as GDScript).new()
	n.set("center", c)
	n.set("r", rad)
	n.set("life", sec)
	n.set("aw", aw_on)
	n.set("heavy", heavy_on)
	n.set("local", is_local)
	n.set("cid", id)
	n.set("floor_y", ground)
	n.add_to_group(GROUP)
	Vfx.root.add_child(n)
	return n


## 场上还在的雾（local_only = 只要本机 kit 建的）
static func all(tree: SceneTree, local_only := false) -> Array:
	var out: Array = []
	if tree == null:
		return out
	for n: Node in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or bool(n.get("ending")):
			continue
		if local_only and not bool(n.get("local")):
			continue
		out.append(n)
	return out


static func find(tree: SceneTree, id: int, is_local: bool) -> Node3D:
	if tree == null:
		return null
	for n: Node in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and int(n.get("cid")) == id and bool(n.get("local")) == is_local and not bool(n.get("ending")):
			return n as Node3D
	return null


func _ready() -> void:
	global_position = center
	if not YsFx.ok():
		return
	# 雾底那一圈：贴地的雾画在地上，空中的雾画在雾底
	var low := center.y - VK * r
	_ring_y = maxf(low, floor_y + 0.12) if floor_y > -1e8 else low
	_ring_m = YsFx.mat(aw, "miasma", 0.04)
	_ring = MeshInstance3D.new()
	_ring.mesh = YsFx.ring_mesh()
	_ring.material_override = _ring_m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	add_child(_ring)
	_place_ring(0.2)
	# 雾团驱动（父节点是 Vfx.root：雾到点自己收，雾团还能烧完）
	var me: WeakRef = weakref(self)
	var cap := int(clampf(r * 7.0, 24.0, 70.0)) + 8
	_puffer = YsFx.puffer(aw, func(node: Node3D, dt: float, _t: float) -> bool:
		var c: Node = me.get_ref() as Node
		if c == null or not is_instance_valid(c) or bool(c.get("ending")):
			return false
		c.call("_emit", node, dt)
		return true, cap)
	# 一出来先翻一大把（不用等雾慢慢攒满）
	if _puffer != null:
		var first := int(_want_n() * 0.7)
		for i in first:
			_one(_puffer, true)
	# 游魂：两三只骨白小骷髅
	var n := 2 if r < 7.0 else 3
	if Vfx.lite:
		n = maxi(n - 1, 1)
	for i in n:
		var sk := YsFx.skull_node(0.55 + 0.05 * r * 0.2, aw, 0.018, self)
		if sk != null:
			sk.top_level = true
			sk.scale = Vector3.ONE * 0.05
			_skulls.append(sk)


func _want_n() -> int:
	var n := int(clampf(r * 6.0, 24.0, 64.0))
	return maxi(n / 2, 10) if Vfx.lite else n


## 每帧补雾团（雾团寿命约 2 秒：按「要在场的团数 ÷ 寿命」补）
func _emit(node: Node3D, dt: float) -> void:
	_acc += dt * float(_want_n()) / 2.0
	while _acc >= 1.0:
		_acc -= 1.0
		_one(node, false)


func _one(node: Node3D, first: bool) -> void:
	var a := randf() * TAU
	var edge := randf() < 0.55
	var rr := r * (randf_range(0.74, 0.98) if edge else sqrt(randf()) * 0.72)
	var hv := VK * r
	var y := randf_range(-0.85, 0.55) * hv
	var p := center + Vector3(cos(a) * rr, y, sin(a) * rr)
	if floor_y > -1e8:
		p.y = maxf(p.y, floor_y + 0.35 + randf() * 0.4)
	var tang := Vector3(-sin(a), 0.0, cos(a)) * randf_range(0.5, 1.0)
	var v := tang + Vector3.UP * randf_range(0.05, 0.3) + (Vector3(cos(a), 0, sin(a)) * randf_range(0.3, 0.9) if first else Vector3.ZERO)
	var s0 := clampf(r * 0.28, 1.0, 2.4)
	var s1 := clampf(r * 0.5, 1.8, 3.5) * (1.1 if edge else 0.9)
	# 多数雾团是冷的（深紫身 + 品红边），两成带一点毒绿芯（「毒绿高光点」）
	var heat := randf_range(0.62, 0.8) if randf() < 0.2 else randf_range(0.06, 0.28)
	var alpha := 0.42 if _self_in and not edge else 1.0
	node.call("puff", p, v, randf_range(1.6, 2.4), s0 * randf_range(0.8, 1.15), s1 * randf_range(0.85, 1.15), heat, 1.1, 0.4, 0.12, alpha)


func _place_ring(k: float) -> void:
	if not is_instance_valid(_ring):
		return
	var rot := Basis(Vector3.UP, age * 0.35)
	_ring.global_transform = Transform3D(rot.scaled(Vector3(r * k, 1.0, r * k)), Vector3(center.x, _ring_y, center.z))


## 在不在雾里（ending 之后一律不算）
func contains(p: Vector3, br := 0.3) -> bool:
	if ending:
		return false
	var h := Vector2(p.x - center.x, p.z - center.z).length()
	if h > r + br:
		return false
	var dy := p.y - center.y
	var lo := -VK * r - br
	if floor_y > -1e8:
		lo = minf(lo, floor_y - 0.5 - center.y)
	return dy >= lo and dy <= VK * r + br


func end_now() -> void:
	if ending:
		return
	ending = true
	_end_t = 0.0
	if is_instance_valid(_ring_m):
		pass


func _local_player() -> Node3D:
	var p: Node3D = _pl_wr.get_ref() as Node3D if _pl_wr != null else null
	if p != null and is_instance_valid(p) and p.is_inside_tree():
		return p
	var n := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if n is Node3D:
		_pl_wr = weakref(n)
		return n as Node3D
	return null


func _process(dt: float) -> void:
	age += Combat.cdt(dt)      # 寿命走战斗时钟（和瘴蚀 / 池刺同一个钟：低帧率、顿帧时不会少算几下）
	if not ending and age >= life:
		end_now()
	if ending:
		_end_t += dt
		var k := clampf(1.0 - _end_t / 0.45, 0.0, 1.0)
		_place_ring(maxf(k, 0.02))
		YsFx.set_fade(_ring_m, k)
		for sk: Variant in _skulls:
			if is_instance_valid(sk):
				YsFx.set_fade((sk as Node3D).get_meta("mat") as ShaderMaterial, k)
		if _end_t >= 0.5:
			queue_free()
		return
	# 雾底的环：0.3 秒长出来，之后慢转 + 轻轻呼吸
	var grow := clampf(age / 0.3, 0.0, 1.0)
	_place_ring(lerpf(0.2, 1.0, 1.0 - (1.0 - grow) * (1.0 - grow)) * (1.0 + 0.015 * sin(age * 3.0)))
	if _ring_m != null:
		_ring_m.set_shader_parameter("pulse", 0.12 + 0.1 * sin(age * 2.4))
	# 游魂
	var n := _skulls.size()
	for i in n:
		var sk := _skulls[i] as Node3D
		if not is_instance_valid(sk):
			continue
		var ph := TAU * float(i) / float(maxi(n, 1))
		var a := age * (0.55 + 0.1 * float(i)) + ph
		var rr := r * (0.42 + 0.12 * sin(age * 0.7 + ph))
		var p := center + Vector3(cos(a) * rr, sin(age * 1.3 + ph) * 0.5 * VK * r * 0.5, sin(a) * rr)
		if floor_y > -1e8:
			p.y = maxf(p.y, floor_y + 0.9)
		var v := Vector3(-sin(a), 0.0, cos(a))
		var sc := 0.62 * clampf((age - 0.2) / 0.35, 0.05, 1.0)
		sk.global_transform = Transform3D(YsFx._look(v).scaled(Vector3.ONE * sc), p)
		YsFx.set_jaw(sk, maxf(0.0, sin(age * 3.1 + ph * 2.0)) * 0.6)
	# 本机：放雾的人自己在里面（新雾团半透）
	if local:
		var me := _local_player()
		_self_in = me != null and contains(me.call("center") if me.has_method("center") else me.global_position + Vector3.UP, 0.2)
	# 远端：本机主角在这团雾里 → 遮眼（只他自己的屏幕）
	if not local:
		var pl := _local_player()
		if pl != null:
			var pc: Vector3 = pl.call("center") if pl.has_method("center") else pl.global_position + Vector3.UP
			if contains(pc, 0.3):
				YsVeil.blind(heavy)
				veiled += dt
