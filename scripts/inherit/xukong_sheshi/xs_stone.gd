extends Node3D
## 上古传承「虚空摄石」飞出去的紫晶（2026-12-02）：一颗切面紫晶（滚着飞）+ 身后一道紫白针形拖尾。
## 本机（local）：kit 每帧问它的位置判命中 / 判穿门，打中 / 穿门 kit 调 pop() / port()；远端：只画，直飞（追踪的画面按方向直飞 + 慢拐），
##   碰到远端那份裂隙的入口就钻进去不见（出口那边由 FX_EMERGE 再放一颗出来），到点 / 碰到人自己散。
## 故意不写 class_name。

const XsFx := preload("res://scripts/inherit/xukong_sheshi/xs_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const PATH := "res://scripts/inherit/xukong_sheshi/xs_stone.gd"
const GROUP := "xs21_stone"

var aw := false
var local := true
var vel := Vector3.ZERO
var life := 0.7
var turn := 0.0
var target_wr: WeakRef = null
var age := 0.0
var popped := false
var hide_t := 0.0          # 在门里（出口闪 0.2 秒后才出来）
var ported := false
var prev := Vector3.ZERO
var size := 0.42
var _cr: MeshInstance3D = null
var _streak: MeshInstance3D = null
var _spin := 0.0


static func spawn(at: Vector3, v: Vector3, aw_on: bool, is_local: bool, sec: float, target: Node3D = null, turn_rate := 0.0, sz := 0.42) -> Node3D:
	if not XsFx.ok():
		return null
	var n: Node3D = (load(PATH) as GDScript).new()
	n.set("aw", aw_on)
	n.set("local", is_local)
	n.set("vel", v)
	n.set("life", sec)
	n.set("turn", turn_rate)
	n.set("target_wr", weakref(target) if target != null else null)
	n.set("size", sz)
	n.add_to_group(GROUP)
	n.add_to_group(XsFx.GROUP)
	Vfx.root.add_child(n)
	n.global_position = at
	n.set("prev", at)
	return n


func _ready() -> void:
	top_level = true
	_cr = XsFx.crystal(size, aw, self, 0.02)
	_streak = Vfx.persistent_sprite(XsFx.glow(aw), 2)
	if _streak != null:
		_streak.add_to_group(XsFx.GROUP)
	_spin = randf_range(9.0, 14.0)


## 穿门：hide 秒后从 at 以 v 冲出来（追 t）
func port(at: Vector3, v: Vector3, hide: float, t: Node3D, turn_rate: float, sec: float) -> void:
	ported = true
	hide_t = hide
	global_position = at
	prev = at
	vel = v
	turn = turn_rate
	target_wr = weakref(t) if t != null else null
	life = age + hide + sec
	visible = false
	if is_instance_valid(_streak):
		_streak.visible = false


func pop(hit := false) -> void:
	if popped:
		return
	popped = true
	if hit and XsFx.ok():
		XsFx.hit_ring(global_position, vel.normalized(), aw, false)
	if is_instance_valid(_streak):
		_streak.queue_free()
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_streak):
		_streak.queue_free()


func _process(dt: float) -> void:
	if popped:
		return
	age += dt
	if hide_t > 0.0:
		hide_t -= dt
		if hide_t <= 0.0:
			visible = true
		return
	if age >= life:
		pop(false)
		return
	var t: Node3D = target_wr.get_ref() as Node3D if target_wr != null else null
	if t != null and is_instance_valid(t) and Proj.alive(t) and turn > 0.0:
		var want := (Proj.aim_of(t) - global_position).normalized()
		var cur := vel.normalized()
		var ang := cur.angle_to(want)
		if ang > 1e-4:
			var ax := cur.cross(want)
			if ax.length_squared() > 1e-8:
				cur = cur.rotated(ax.normalized(), minf(ang, turn * dt))
		vel = cur * vel.length()
	prev = global_position
	global_position += vel * dt
	if is_instance_valid(_cr):
		_cr.global_transform = Transform3D(XsFx._look(vel).rotated(vel.normalized(), age * _spin) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3.ONE * size), global_position)
	if is_instance_valid(_streak):
		_streak.visible = true
		Vfx.place_streak(_streak, global_position - vel.normalized() * 2.0, vel, 3.8, 0.5)
	if not local:
		# 远端：碰到远端裂隙的入口就钻进去（出口那颗由 FX_EMERGE 放）；碰到人就散
		for r: Node in get_tree().get_nodes_in_group("xs21_rift"):
			if is_instance_valid(r) and not bool(r.get("local")) and str(r.get("role")) == "in" and not bool(r.get("ending")) \
					and (r as Node3D).global_position.distance_to(global_position) < 1.5 and not ported:
				if XsFx.ok():
					r.call("pulse_pass", false)
				pop(false)
				return
		if t != null and is_instance_valid(t) and Proj.aim_of(t).distance_to(global_position) < 1.0:
			pop(true)
