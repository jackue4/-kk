extends Node3D
## 上古传承「虚空摄石」的虚空裂隙（2026-12-02；设计 _tasks/inherit/xukong_sheshi/DESIGN.md 第三 / 七节）—— 场上的门：本机 kit 建一对（local，穿门 / 石头穿门的判定按它），
## 对面机器上 remote_fx 的 FX_RIFT_IN / OUT 建同样的一对（只画；对面的人穿不过去 —— 不远程改别人位置）。
## 画面（动漫里画「空间的洞」）：纯黑椭圆 + 一圈参差的白边（往外撕出几道裂纹）+ 两侧错开的青 / 品红细边（色散，抖着）+
##   门边每 0.6 秒一圈立着的空间波动（CgFx.ring_warp，法线 = 门的朝向 —— 项目招牌的空间波动用在门上）。
##   开门：一道白线竖着裂开、往两边撑开（open_t 秒）；石头要从出口出来前 flash()：白边一亮 + 一圈白环往外荡；合门：往中间一合 + 一圈往里收的波。
## role：in = 入口（正面朝着放门的人）· out = 出口（正面朝你冲出来的方向）。门的大小：半宽 1.0 × size、半高 1.3 × size（size 缺省 1.2 → 2.4 米宽、3.1 米高）。
## 故意不写 class_name。

const XsFx := preload("res://scripts/inherit/xukong_sheshi/xs_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/xukong_sheshi/xs_rift.gd"
const GROUP := "xs21_rift"

var role := "in"
var pid := 0
var normal := Vector3.BACK
var life := 5.0
var aw := false
var local := true
var size := 1.2
var open_t := 0.3
var age := 0.0
var ending := false

var _fill: MeshInstance3D = null
var _rims: Array = []
var _rim_m: Array = []
var _wave_t := 0.0
var _jit_t := 0.0
var _end_t := 0.0
var _flash := 0.0


static func spawn(c: Vector3, n: Vector3, sec: float, aw_on: bool, r: String, id: int, is_local: bool, open := 0.3, sz := 1.2) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var node: Node3D = (load(PATH) as GDScript).new()
	node.set("normal", n.normalized() if n.length_squared() > 1e-6 else Vector3.BACK)
	node.set("life", sec)
	node.set("aw", aw_on)
	node.set("role", r)
	node.set("pid", id)
	node.set("local", is_local)
	node.set("open_t", open)
	node.set("size", sz)
	node.add_to_group(GROUP)
	node.add_to_group(XsFx.GROUP)
	Vfx.root.add_child(node)
	node.global_position = c
	return node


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


static func find(tree: SceneTree, id: int, r: String, is_local: bool) -> Node3D:
	if tree == null:
		return null
	for n: Node in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and int(n.get("pid")) == id and str(n.get("role")) == r and bool(n.get("local")) == is_local and not bool(n.get("ending")):
			return n as Node3D
	return null


## 开好了（能穿）
func is_open() -> bool:
	return not ending and age >= open_t


func _ready() -> void:
	if not XsFx.ok():
		return
	_fill = MeshInstance3D.new()
	_fill.mesh = XsFx.rift_fill_mesh()
	_fill.material_override = XsFx.void_mat()
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fill)
	for pair: Array in [["cyan", Vector3(0.06, 0.02, -0.03)], ["mag", Vector3(-0.06, -0.02, -0.03)], ["white", Vector3.ZERO]]:
		var m := XsFx.mat(aw, str(pair[0]), 0.03)
		var rim := MeshInstance3D.new()
		rim.mesh = XsFx.rift_rim_mesh()
		rim.material_override = m
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim.position = pair[1]
		rim.set_meta("base", pair[1])
		add_child(rim)
		_rims.append(rim)
		_rim_m.append(m)
	_apply(0.0)
	XsFx.sfx("portal", -9.0 if role == "in" else -7.0, 1.4)


func _apply(k: float) -> void:
	var b := XsFx.door_basis(normal)
	var sx := maxf(k, 0.02)
	# 离本机镜头 6.5 米内往小缩（出口开在对手身后 4 米 = 正贴在他的镜头前，整扇门会挡掉他小半个屏幕）；3 米时约 0.3 倍，最小 0.22 倍，出口闪照样看得见
	var near_k := clampf((XsFx._cam_d(global_position) - 1.5) / 5.0, 0.22, 1.0)
	var sz := size * near_k
	global_basis = b * Basis.from_scale(Vector3(sz * sx, sz * (0.6 + 0.4 * minf(k * 1.6, 1.0)), 1.0))


## 出口白光一闪（石头 0.2 秒后从这里出来）
func flash() -> void:
	_flash = 1.0
	for m: Variant in _rim_m:
		XsFx.pulse(self, m as ShaderMaterial, 0.8, 0.22)
	if XsFx.ok():
		XsFx.ring(global_position, normal, 0.6, 2.2, 0.22, aw, "white")
		Vfx.space_ring(global_position, 1.4, XsFx.glow(aw), 0.25, 0.04)


## 有人 / 石头穿过去：入口往里收、出口往外荡
func pulse_pass(out_side: bool) -> void:
	if not XsFx.ok():
		return
	if out_side:
		XsFx.ring(global_position, normal, 0.8, 2.6, 0.28, aw, "white")
		QiFx.wave(global_position, 3.2, XsFx.glow(aw), 0.3, false, 0.05)
	else:
		XsFx.ring(global_position, normal, 2.4, 0.5, 0.25, aw, "white")
		QiFx.wave(global_position, 3.0, XsFx.glow(aw), 0.25, true, 0.05)
	for m: Variant in _rim_m:
		XsFx.pulse(self, m as ShaderMaterial, 0.5, 0.2)


func end_now() -> void:
	if ending:
		return
	ending = true
	_end_t = 0.0
	if XsFx.ok():
		QiFx.wave(global_position, 2.6, XsFx.glow(aw), 0.28, true, 0.05)
		XsFx.sfx("warp", -12.0, 1.5)


func _process(dt: float) -> void:
	age += Combat.cdt(dt)      # 门的寿命走战斗时钟
	if not ending and age >= life:
		end_now()
	if ending:
		_end_t += dt
		var k := clampf(1.0 - _end_t / 0.22, 0.0, 1.0)
		_apply(k)
		if _end_t >= 0.24:
			queue_free()
		return
	var u := clampf(age / maxf(open_t, 0.05), 0.0, 1.0)
	_apply(1.0 - (1.0 - u) * (1.0 - u))
	# 色散的两层边抖一抖（每 0.08 秒换个错位，动漫里「空间不稳」的样子）
	_jit_t -= dt
	if _jit_t <= 0.0:
		_jit_t = 0.08
		for i in 2:
			var rim := _rims[i] as Node3D
			if is_instance_valid(rim):
				var b: Vector3 = rim.get_meta("base", Vector3.ZERO)
				rim.position = b * randf_range(0.6, 1.6) + Vector3(randf_range(-0.015, 0.015), randf_range(-0.015, 0.015), 0.0)
	# 门边的空间波动（招牌）
	_wave_t -= dt
	if _wave_t <= 0.0 and u >= 1.0:
		_wave_t = 1.2 if Vfx.lite else 0.6
		if XsFx.ok() and XsFx._cam_d(global_position) > 4.5:
			CgFx.ring_warp(global_position, normal, 2.0 * size, XsFx.glow(aw), 0.5, 0.045)
	if _flash > 0.0:
		_flash = maxf(_flash - dt * 5.0, 0.0)
