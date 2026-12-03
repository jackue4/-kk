extends Node3D
## 熔岩崩拳的飞行物（只管画）：kind 0 = E 的熔岩巨拳（虚影，拳面朝飞行方向）· 1 = 觉醒 E 的熔岩陨石 / 火山的熔岩弹（一团火球，没有网格）。
## 2026-12-02 用户：「不要用实体建模，都用虚影」→ 巨拳不再是实心玄武岩块，走 rb_ghost（暗边亮轮廓、身上流着熔岩脉、半透明）；陨石只是火。
## 本机：kit 每帧 move_to(位置, 方向)，打中 / 落地时 kit 调 explode()。联机 / 熔岩弹：self_drive = true，按 vel（+ grav 重力）自己飞，
##   撞地 / 飞满 max_t 秒自己炸。
## 拖尾：火团 + 黑烟（dragon_breath 驱动）；巨拳每飞 5 米一圈立着的破空圈 + 气浪弧。
## 远端的巨拳登记在 Vfx.root 的 meta "rb38_fists"（weakref），FX 炸开那一下按位置找最近的一只。故意不写 class_name。

const RbFx := preload("res://scripts/inherit/rongyan_bengquan/rb_fx.gd")

var kind := 0
var aw := false
var size := 2.2
var self_drive := false
var vel := Vector3.ZERO
var grav := 0.0
var max_t := 2.0
var boom_r := 3.0
var rings := true

var _t := 0.0
var _mi: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _dir := Vector3.FORWARD
var _went := 0.0
var _ring_at := 2.0
var _last := Vector3.INF
var _dead := false


static func make(k: int, at: Vector3, dir: Vector3, aw_on: bool, sz: float) -> Node3D:
	if not RbFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/rongyan_bengquan/rb_rock.gd") as GDScript).new()
	me.set("kind", k)
	me.set("aw", aw_on)
	me.set("size", sz)
	Vfx.root.add_child(me)
	me.call("move_to", at, dir)
	return me


func _ready() -> void:
	top_level = true
	if kind == 0:
		_mat = RbFx.ghost_mat(aw, size, Vector2(0.0, 1.0), 0.38)
		RbFx.set_ghost(_mat, "flash", 0.8)
		_mi = MeshInstance3D.new()
		_mi.mesh = RbFx.fist_mesh()
		_mi.material_override = _mat
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mi)
	_start_trail()


func _start_trail() -> void:
	var wr: WeakRef = weakref(self)
	var lite := Vfx.lite
	var st := {"acc": 0.0, "core": 0.0}
	var tick := func(nd: Variant, dt: float, _tt: float) -> bool:
		var me: Variant = wr.get_ref()
		if me == null or not is_instance_valid(me) or bool((me as Node).get("_dead")):
			return false
		var rk := me as Node3D
		var d: Vector3 = rk.get("_dir")
		var sz := float(rk.get("size"))
		var k := int(rk.get("kind"))
		var p := rk.global_position
		# 陨石 / 熔岩弹：火球本体就是一团一团叠在头上的火（亮芯在前、焰身往后拖）
		if k != 0:
			st["core"] = float(st["core"]) + dt * (60.0 if not lite else 30.0)
			while float(st["core"]) >= 1.0:
				st["core"] = float(st["core"]) - 1.0
				var o2 := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * sz * 0.15
				nd.puff(p + o2, -d * randf_range(1.0, 3.0), randf_range(0.14, 0.22), sz * 0.55, sz * 0.8, randf_range(0.8, 1.0), 1.6, 2.0, 0.0, 1.0)
		st["acc"] = float(st["acc"]) + dt * (55.0 if not lite else 26.0)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var o := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * sz * 0.22
			if randf() < 0.6:
				# 火：贴着后面往后拖
				nd.puff(p - d * sz * 0.35 + o, -d * randf_range(3.0, 6.0) + o * 2.0, randf_range(0.25, 0.4), sz * 0.3, sz * 0.62,
						randf_range(0.55, 0.95), 2.2, 3.0, 1.0, 1.0)
			else:
				# 黑烟：慢、大、冷，留得久一点（飞过去的路线看得见）
				nd.puff(p - d * sz * 0.5 + o, -d * randf_range(1.0, 2.0) + Vector3.UP * 0.8, randf_range(0.6, 0.85), sz * 0.3, sz * 0.75,
						0.05, 1.2, 1.5, 1.0, 0.8)
		return true
	RbFx.driver(aw, tick, 90)


func move_to(at: Vector3, dir: Vector3) -> void:
	if dir.length_squared() > 1e-6:
		_dir = dir.normalized()
	if _last != Vector3.INF:
		_went += _last.distance_to(at)
	_last = at
	global_position = at
	if _mi != null:
		# 拳面（-Z）朝飞行方向，拳背朝上
		var up := Vector3.UP if absf(_dir.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
		_mi.global_transform = Transform3D(Basis.looking_at(_dir, up).scaled(Vector3.ONE * size), at)
	# 前锋：每 5 米一圈破空（巨拳才有；陨石 / 熔岩弹往下砸，不放）
	if kind == 0 and rings and _went >= _ring_at:
		_ring_at += 5.0 if not Vfx.lite else 9.0
		RbFx.air_ring(at + _dir * size * 0.6, _dir, size * 0.95, aw)


func _process(dt: float) -> void:
	if _dead:
		return
	_t += dt
	if _mat != null:
		RbFx.set_ghost(_mat, "flash", maxf(0.0, 0.8 - _t * 3.0))
	if not self_drive:
		return
	vel += Vector3.DOWN * grav * dt
	var to := global_position + vel * dt
	move_to(to, vel)
	var g := RbFx.floor_at(to)
	if to.y <= g + 0.3 or _t >= max_t:
		explode(Vector3(to.x, maxf(to.y, g), to.z))


## 炸开（本机 kit / 自驱落地 / 联机 FX 调）
func explode(at := Vector3.INF) -> void:
	if _dead:
		return
	_dead = true
	var p := at if at != Vector3.INF else global_position
	RbFx.boom(p, _dir, boom_r, aw, kind == 0)
	queue_free()


## 远端：登记 / 按位置找最近的一只巨拳
static func remember(n: Node3D) -> void:
	if n == null or Vfx.root == null:
		return
	var arr: Array = Vfx.root.get_meta("rb38_fists") if Vfx.root.has_meta("rb38_fists") else []
	var keep: Array = []
	for wr: Variant in arr:
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o != null and is_instance_valid(o):
			keep.append(wr)
	keep.append(weakref(n))
	Vfx.root.set_meta("rb38_fists", keep)


static func nearest(p: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not Vfx.root.has_meta("rb38_fists"):
		return null
	var best: Node3D = null
	var bd := within
	for wr: Variant in (Vfx.root.get_meta("rb38_fists") as Array):
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o == null or not is_instance_valid(o) or bool((o as Node).get("_dead")):
			continue
		var d := (o as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = o as Node3D
	return best
