extends Node3D
## 沧海的明珠弹（2026-12-02）：Z 扔出去的明珠（涨潮大珠 / 落潮小珠 / 觉醒九珠）和珠中 M1 的珠弹都是它，只管画：
## 一颗珍珠（cm_pearl 三道硬色阶珍珠光泽 + 墨线）外面裹一层小水泡壁，身后一道白水痕（Trail3D）+ 偶尔甩一颗白水珠。
## 本机：kit 每帧 move_to(位置)，弹地 / 弹墙那一下 kit 调 bounce()，打中 / 飞完调 pop()。
## 远端：self_drive = true，按 vel 自己飞（带一点重力、撞地弹回、弹满 bounces 次或飞满 max_t 秒自己炸；不查墙 —— 本机那边弹墙会另发 FX 校正）。
## 远端的登记在 Vfx.root 的 meta "cm4_shots"（weakref），弹墙校正那一下按位置找最近的。故意不写 class_name。

const CmFx := preload("res://scripts/inherit/canghai_mingzhu/cm_fx.gd")
const FnSpray := preload("res://scripts/inherit/feipu_ningshuang/fn_spray.gd")

const GRAV := 9.0

var aw := false
var size := 0.6
var self_drive := false
var vel := Vector3.ZERO
var max_t := 1.4
var bounces := 3
var homing: WeakRef = null      # 远端：追人（觉醒珠弹）—— 本机那边才真的追，远端只画个大概
var _t := 0.0
var _pearl: MeshInstance3D = null
var _shell: MeshInstance3D = null
var _trail: Node3D = null
var _dead := false
var _spr := 0.0


static func make(at: Vector3, sz: float, aw_on: bool) -> Node3D:
	if not CmFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/canghai_mingzhu/cm_shot.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("size", sz)
	Vfx.root.add_child(me)
	me.global_position = at
	return me


static func remember(n: Node3D) -> void:
	if n == null or Vfx.root == null:
		return
	var arr: Array = Vfx.root.get_meta("cm4_shots") if Vfx.root.has_meta("cm4_shots") else []
	var keep: Array = []
	for wr: Variant in arr:
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o != null and is_instance_valid(o):
			keep.append(wr)
	keep.append(weakref(n))
	Vfx.root.set_meta("cm4_shots", keep)


static func nearest(p: Vector3, r: float) -> Node3D:
	if Vfx.root == null or not Vfx.root.has_meta("cm4_shots"):
		return null
	var best: Node3D = null
	var bd := r
	for wr: Variant in (Vfx.root.get_meta("cm4_shots") as Array):
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o == null or not is_instance_valid(o) or bool((o as Node).get("_dead")):
			continue
		var d := (o as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = o as Node3D
	return best


func _ready() -> void:
	top_level = true
	_pearl = CmFx._mi(CmFx.sphere(), CmFx.pearl_mat(aw, 0, 0.0))
	add_child(_pearl)
	_pearl.scale = Vector3.ONE * size
	_shell = CmFx._mi(CmFx.sphere(), CmFx.pearl_mat(aw, 1, 0.0))
	add_child(_shell)
	_shell.scale = Vector3.ONE * size * 1.45
	var p := CmFx.pal(aw)
	var tr := Trail3D.new()
	tr.width = size * 0.6
	tr.lifetime = 0.22
	tr.min_px = 2.0
	tr.smooth = 1
	tr.taper = 1.3
	var wr: WeakRef = weakref(self)
	tr.point_fn = func() -> Vector3:
		var me: Variant = wr.get_ref()
		return (me as Node3D).global_position if me != null and is_instance_valid(me) else Vector3.ZERO
	tr.emitting = true
	tr.material_override = MeshLib.trail_material(p["hi"], p["light"], 0, 1.2)
	Vfx.root.add_child(tr)
	_trail = tr


func move_to(p: Vector3) -> void:
	global_position = p


func bounce(at: Vector3) -> void:
	if not CmFx.ok():
		return
	var g := CmFx.ground(at)
	if at.y - g.y < 1.2:
		CmFx.foam_crown(g, size * 1.2, size * 1.3, aw, 0.0, 9)
		CmFx.foam_ring(g, size * 0.6, size * 2.2, 0.28, aw)
	else:
		CmFx.burst_air(at, size * 1.6, aw)


func pop() -> void:
	if _dead:
		return
	_dead = true
	CmFx.pearl_pop(global_position, maxf(size * 2.0, 1.2), aw)
	_end_trail()
	queue_free()


func _end_trail() -> void:
	if _trail != null and is_instance_valid(_trail):
		_trail.set("emitting", false)
		var tw := _trail.create_tween()
		tw.tween_interval(0.3)
		tw.tween_callback(_trail.queue_free)
	_trail = null


func _exit_tree() -> void:
	if _trail != null and is_instance_valid(_trail):
		_trail.queue_free()


func _process(dt: float) -> void:
	if _dead:
		return
	_t += dt
	_pearl.rotation.y += dt * 6.0
	_spr -= dt
	if _spr <= 0.0 and CmFx.ok():
		_spr = 0.12
		FnSpray.burst(global_position, Vector3.UP, 2, 2.5, 1.0, size * 0.35, aw)
	if not self_drive:
		return
	if homing != null:
		var o: Variant = homing.get_ref()
		if o != null and is_instance_valid(o) and (o as Node3D).has_method("center"):
			var to := ((o as Node3D).call("center") as Vector3) - global_position
			vel = vel.lerp(to.normalized() * vel.length(), 1.0 - exp(-4.0 * dt))
	vel.y -= GRAV * dt
	var np := global_position + vel * dt
	var gy := CmFx.floor_at(np.x, np.z)
	if np.y < gy + size * 0.5:
		np.y = gy + size * 0.5
		vel.y = absf(vel.y) * 0.75 + 2.0
		bounces -= 1
		bounce(np)
		if bounces < 0:
			global_position = np
			pop()
			return
	global_position = np
	if _t >= max_t:
		pop()
