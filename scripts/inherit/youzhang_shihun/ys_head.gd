extends Node3D
## 上古传承「幽瘴噬魂」R 魂潮的鬼头（2026-12-02）：一只骨白瘴气骷髅（0.75 米、咯咯笑）追人飞，身后一道品红针形拖尾 + 一串雾团。
## 本机（local）：kit 每帧问 pos() 判命中、打中调 pop()；远端：只画，自己挑一个追（初始方向那一侧最近的人），碰到 / 到时自己散。
## 追踪：14 米/秒、拐弯 5 弧度/秒（转弯半径约 2.8 米 —— 横移 / 急闪甩得掉）；目标一闪（这一帧跳 2 米以上）而鬼头离他 6 米以上 = 丢目标、直飞散掉。
## 故意不写 class_name。

const YsFx := preload("res://scripts/inherit/youzhang_shihun/ys_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const PATH := "res://scripts/inherit/youzhang_shihun/ys_head.gd"
const GROUP := "ys8_head"

var aw := false
var local := true
var speed := 14.0
var turn := 5.0
var life := 3.0
var target_wr: WeakRef = null
var vel := Vector3.ZERO
var prev := Vector3.ZERO       # 上一帧的位置（本机判命中按线段）
var age := 0.0
var lost := false
var popped := false
var _sk: Node3D = null
var _streak: MeshInstance3D = null
var _last_tp := Vector3.ZERO
var _has_last := false
var _delay := 0.0


static func spawn(at: Vector3, dir: Vector3, aw_on: bool, is_local: bool, target: Node3D, delay := 0.0) -> Node3D:
	if not YsFx.ok():
		return null
	var n: Node3D = (load(PATH) as GDScript).new()
	n.set("aw", aw_on)
	n.set("local", is_local)
	n.set("vel", (dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD) * 14.0)
	n.set("target_wr", weakref(target) if target != null else null)
	n.set("_delay", delay)
	n.add_to_group(GROUP)
	n.add_to_group(YsFx.GROUP)
	Vfx.root.add_child(n)
	n.global_position = at
	return n


func _ready() -> void:
	top_level = true
	_sk = YsFx.skull_node(0.75, aw, 0.024, self)
	if _sk != null:
		_sk.scale = Vector3.ONE * 0.1
	_streak = Vfx.persistent_sprite(YsFx.glow(aw), 2)
	if _streak != null:
		_streak.add_to_group(YsFx.GROUP)
		_streak.visible = false
	var me: WeakRef = weakref(self)
	YsFx.puffer(aw, func(node: Node3D, dt: float, _t: float) -> bool:
		var h: Node3D = me.get_ref() as Node3D
		if h == null or not is_instance_valid(h) or bool(h.get("popped")):
			return false
		if float(h.get("_delay")) > 0.0:
			return true
		var acc: float = float(node.get_meta("acc", 0.0)) + dt
		var gap := 0.05 if not Vfx.lite else 0.09
		while acc >= gap:
			acc -= gap
			var v: Vector3 = h.get("vel")
			node.call("puff", h.global_position - v.normalized() * 0.45, -v * 0.06 + Vector3.UP * 0.3, randf_range(0.35, 0.5), 0.45, 0.95,
					randf_range(0.25, 0.5), 1.4, 1.5, 0.4, 1.0)
		node.set_meta("acc", acc)
		return true, 30)
	if not local and (target_wr == null or target_wr.get_ref() == null):
		_pick_remote()


## 远端：在初始方向那一侧挑最近的人追（本机主角 / 联机木偶 / 野怪 / 木桩）
func _pick_remote() -> void:
	var cands: Array = []
	cands.append_array(get_tree().get_nodes_in_group("player"))
	cands.append_array(Proj.targets(get_tree()))
	var best: Node3D = null
	var bd := 30.0
	var d0 := vel.normalized()
	for n: Variant in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var p := _aim(n as Node3D)
		var v := p - global_position
		if v.length() < 0.5 or v.normalized().dot(d0) < 0.3:
			continue
		if v.length() < bd:
			bd = v.length()
			best = n as Node3D
	target_wr = weakref(best) if best != null else null


static func _aim(n: Node3D) -> Vector3:
	if n.has_method("aim_point"):
		return n.call("aim_point")
	if n.has_method("center"):
		return n.call("center")
	return n.global_position + Vector3.UP


func target() -> Node3D:
	return target_wr.get_ref() as Node3D if target_wr != null and not lost else null


func pos() -> Vector3:
	return global_position


func pop() -> void:
	if popped:
		return
	popped = true
	if YsFx.ok():
		YsFx.hit_ring(global_position, vel.normalized(), aw)
		YsFx.puff_burst(global_position, 8, 3.0, 0.5, 1.1, aw, 0.5, 0.5)
	if is_instance_valid(_streak):
		_streak.queue_free()
	var m: ShaderMaterial = _sk.get_meta("mat") if is_instance_valid(_sk) else null
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(_sk):
			_sk.scale = Vector3.ONE * 0.75 * (1.0 + 0.5 * t)
		YsFx.set_fade(m, 1.0 - t), 0.0, 1.0, 0.15)
	tw.tween_callback(queue_free)


func _exit_tree() -> void:
	if is_instance_valid(_streak):
		_streak.queue_free()


func _process(dt: float) -> void:
	if popped:
		return
	if _delay > 0.0:
		_delay -= dt
		prev = global_position
		return
	age += dt
	prev = global_position
	if age >= life:
		pop()
		return
	var t := target()
	if t != null and is_instance_valid(t) and Proj.alive(t):
		var tp := _aim(t)
		# 他一闪：6 米外的鬼头丢目标。要「一帧跳 2 米以上」才算闪（光看速度的话，木桩挨打的后仰 / 联机位置校正在 60 帧时 0.4 米就过 24 米/秒，
		#   第一只鬼头打中后其余的全当他闪了）
		var jump := (tp - _last_tp).length()
		if _has_last and jump > 2.0 and jump / maxf(dt, 0.001) > 24.0 and global_position.distance_to(tp) > 6.0:
			lost = true
		_last_tp = tp
		_has_last = true
		if not lost:
			var want := (tp - global_position).normalized()
			var cur := vel.normalized()
			var ang := cur.angle_to(want)
			# 离得近（5 米内）拐得快一倍：站着不动的人一定吃得到；跑 / 闪的人靠「转弯半径」和「一闪丢目标」甩
			var tr := turn * (2.0 if global_position.distance_to(tp) < 5.0 else 1.0)
			if ang > 1e-4:
				var ax := cur.cross(want)
				if ax.length_squared() < 1e-8:
					ax = Vector3.UP
				cur = cur.rotated(ax.normalized(), minf(ang, tr * dt))
			vel = cur * speed
			if not local and global_position.distance_to(tp) < 1.1:
				pop()
				return
	global_position += vel * dt
	var grow := clampf(age / 0.15, 0.1, 1.0)
	if is_instance_valid(_sk):
		_sk.global_transform = Transform3D(YsFx._look(vel).scaled(Vector3.ONE * 0.75 * grow), global_position)
		YsFx.set_jaw(_sk, 0.35 + 0.35 * sin(age * 30.0))
	if is_instance_valid(_streak):
		_streak.visible = true
		Vfx.place_streak(_streak, global_position - vel.normalized() * 1.9, vel, 3.4, 0.5)
