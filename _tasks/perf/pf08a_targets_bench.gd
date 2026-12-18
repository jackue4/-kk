extends SceneTree
## 用真实 SceneTree 帧对照旧索敌代码，计时区间只含查询，以免节点构造和比对污染读数。

const Proj := preload("res://scripts/spell_projectile.gd")
const CR := preload("res://scripts/combat/combat_registry.gd")
const GROUPS := [&"enemies", &"swordsmen", &"air_foes", &"combat_foes"]
const TARGETS := 60
const SWORDS := 30
const QUERIES := 3
const WARMUP := 30
const FRAMES := 600


class Target extends Node3D:
	var active := true

	func is_alive() -> bool:
		return active

	func center() -> Vector3:
		return global_position

	func hit_radius() -> float:
		return 0.15


class NativeTarget extends Target:
	var kind := "summon"
	var team := 2

	func is_combatant() -> bool:
		return true

	func hurt_radius() -> float:
		return hit_radius()


class PeerTarget extends Target:
	var peer := 7
	var mate := false

	func pvp_peer() -> int:
		return peer


# 保留改动前的函数体，避免新版 Ref 或缓存间接参与基线测量。
class Legacy:
	const GROUP := "combatants"
	const LEGACY := ["enemies", "swordsmen", "air_foes"]

	static func alive(n: Variant) -> bool:
		return Proj.alive(n)

	static func team_of(n: Node) -> int:
		return CR.team_of(n)

	static func kind_of(n: Node) -> String:
		return CR.kind_of(n)

	class Ref extends RefCounted:
		var n: Node3D
		var team := 0
		var owner_peer := 0
		var kind := "mob"

		func node() -> Node3D:
			return n if is_instance_valid(n) else null

		func is_alive() -> bool:
			return is_instance_valid(n) and Proj.alive(n)

		func center() -> Vector3:
			return Proj.aim_of(n) if is_instance_valid(n) else Vector3.ZERO

		func hurt_radius() -> float:
			return Proj.body_r(n) if is_instance_valid(n) else 0.0

	static func targets(tree: SceneTree) -> Array[Node3D]:
		var out: Array[Node3D] = []
		# 2026-11-30 化龙三期：combat_foes = 和本机主角敌对的通用战斗体（别人召的飞龙、以后的灵宠；scripts/combat/combatant.gd）——
		# 进了这里，空战拳脚 / 技能 hit_area / hit_line / 飞剑 / 法术 / 刀光……所有按 targets 找人的攻击都打得到它
		for g in ["enemies", "swordsmen", "air_foes", "combat_foes"]:
			for n in tree.get_nodes_in_group(g):
				var e := n as Node3D
				if e != null and alive(e) and not out.has(e):   # 搜打撤的怪同时在两个组里：别算两次
					out.append(e)
		return out

	static func is_native(c: Variant) -> bool:
		return is_instance_valid(c) and c is Node and (c as Node).has_method("is_combatant")

	static func node_of(c: Variant) -> Node3D:
		if c is Ref:
			return (c as Ref).node()
		if is_instance_valid(c) and c is Node3D:
			return c as Node3D
		return null

	static func _alive(c: Variant) -> bool:
		if c is Ref:
			return (c as Ref).is_alive()
		return is_instance_valid(c) and c is Node and (c as Node).has_method("is_alive") and bool((c as Node).call("is_alive"))

	static func _center(c: Variant) -> Vector3:
		if c is Ref:
			return (c as Ref).center()
		if is_instance_valid(c) and c is Node3D:
			var n := c as Node3D
			return n.call("center") if n.has_method("center") else n.global_position
		return Vector3.ZERO

	static func _radius(c: Variant) -> float:
		if c is Ref:
			return (c as Ref).hurt_radius()
		if is_instance_valid(c) and c is Node and (c as Node).has_method("hurt_radius"):
			return float((c as Node).call("hurt_radius"))
		return 0.0

	static func get_team(c: Variant) -> int:
		if c is Ref:
			return (c as Ref).team
		if is_native(c):
			return int((c as Node).get("team"))
		return team_of(c as Node) if is_instance_valid(c) and c is Node else 0

	static func get_kind(c: Variant) -> String:
		if c is Ref:
			return (c as Ref).kind
		if is_native(c):
			return str((c as Node).get("kind"))
		return kind_of(c as Node) if is_instance_valid(c) and c is Node else ""

	static func adapt(n: Node3D) -> Variant:
		if not is_instance_valid(n):
			return null
		if n.has_method("is_combatant"):
			return n
		var r := Ref.new()
		r.n = n
		r.kind = kind_of(n)
		r.team = team_of(n)
		r.owner_peer = int(n.call("pvp_peer")) if n.has_method("pvp_peer") else 0
		return r

	static func all(tree: SceneTree) -> Array:
		var out: Array = []
		if tree == null:
			return out
		var seen := {}
		for n: Node in tree.get_nodes_in_group(GROUP):
			if is_instance_valid(n) and n is Node3D and not n.is_queued_for_deletion():
				out.append(n)
				seen[n.get_instance_id()] = true
		for n: Node in tree.get_nodes_in_group("player"):
			if is_instance_valid(n) and n is Node3D and not seen.has(n.get_instance_id()):
				seen[n.get_instance_id()] = true
				out.append(adapt(n as Node3D))
		for g: String in LEGACY:
			for n: Node in tree.get_nodes_in_group(g):
				if is_instance_valid(n) and n is Node3D and not seen.has(n.get_instance_id()):
					seen[n.get_instance_id()] = true
					out.append(adapt(n as Node3D))
		return out

	static func query(tree: SceneTree, pos: Vector3, radius: float, filter: Variant = null) -> Array:
		var out: Array = []
		var fd: Dictionary = filter if filter is Dictionary else {}
		var fc: Callable = filter if filter is Callable else Callable()
		var want_alive := bool(fd.get("alive", true))
		var kinds: Array = fd.get("kinds", [])
		var skip: Array = fd.get("skip", [])
		for c: Variant in all(tree):
			if want_alive and not _alive(c):
				continue
			if fd.has("team_not") and get_team(c) == int(fd["team_not"]):
				continue
			if not kinds.is_empty() and not kinds.has(get_kind(c)):
				continue
			if not skip.is_empty() and skip.has(node_of(c)):
				continue
			if _center(c).distance_to(pos) - _radius(c) > radius:
				continue
			if fc.is_valid() and not bool(fc.call(c)):
				continue
			out.append(c)
		return out


var _arena: Node3D
var _actors: Array[Target] = []
var _edge_pass := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_arena = Node3D.new()
	root.add_child(_arena)
	current_scene = _arena
	for i in TARGETS:
		_actors.append(_spawn(i))
	_expect(Proj.targets(self).size() == TARGETS, "60 个目标与跨组去重")
	_expect(_matches(), "初始场景")

	var old_targets := PackedInt64Array()
	var new_targets := PackedInt64Array()
	var old_queries := PackedInt64Array()
	var new_queries := PackedInt64Array()
	var old_total := PackedInt64Array()
	var new_total := PackedInt64Array()
	var alive_floor := PackedInt64Array()
	var mismatches := 0
	for frame in range(-WARMUP, FRAMES):
		await process_frame
		# 交替先后顺序，减少缓存预热、CPU 调频对两组读数的偏差。
		var old_us: Vector2i
		var new_us: Vector2i
		if frame % 2 == 0:
			old_us = _measure(true)
			new_us = _measure(false)
		else:
			new_us = _measure(false)
			old_us = _measure(true)
		var alive_us := _measure_alive()
		if frame >= 0:
			old_targets.append(old_us.x)
			new_targets.append(new_us.x)
			old_queries.append(old_us.y)
			new_queries.append(new_us.y)
			# 总计按同一采样帧相加后再取分位数，避免把两个独立的 p95 当成同一帧。
			old_total.append(old_us.x + old_us.y)
			new_total.append(new_us.x + new_us.y)
			alive_floor.append(alive_us)
			if not _matches():
				mismatches += 1
				if mismatches <= 3:
					print("PF08A 集合或顺序不一致 frame=%d" % frame)
		if frame * 2 == FRAMES:
			# 帧末单测替换窗口，下一帧重新纳入严格一致性比较，避免把预期的一帧延迟算作性能样本。
			_replace_ten()

	await _edge_cases()
	var old_targets_p95 := _print_stats("old_targets", old_targets)
	var new_targets_p95 := _print_stats("new_targets", new_targets)
	_print_stats("old_query", old_queries)
	_print_stats("new_query", new_queries)
	_print_stats("alive_floor", alive_floor)
	var old_p95 := _print_stats("old_total", old_total)
	var new_p95 := _print_stats("new_total", new_total)
	var targets_pass := new_targets_p95 * 3 < old_targets_p95
	var total_pass := new_p95 * 2 < old_p95
	print("PF08A frames=%d mismatched_frames=%d targets_under_third=%s total_under_half=%s" % [
		FRAMES, mismatches, str(targets_pass), str(total_pass)])
	var passed := mismatches == 0 and _edge_pass and targets_pass and total_pass
	print("PF08A RESULT pass=%s old_p95_us=%d new_p95_us=%d" % [str(passed), old_p95, new_p95])
	quit(0 if passed else 1)


func _spawn(i: int) -> Target:
	var group: StringName = GROUPS[i % GROUPS.size()]
	var actor := NativeTarget.new() if group == &"combat_foes" else Target.new()
	actor.position = Vector3(float(i % 12) * 2.0, 0.0, float(i) / 12.0 * 2.0)
	actor.add_to_group(group)
	if i % 6 == 0:
		actor.add_to_group(&"swordsmen")
		actor.add_to_group(&"air_foes")
	if actor is NativeTarget:
		actor.add_to_group(&"combatants")
	_arena.add_child(actor)
	return actor


func _measure(legacy: bool) -> Vector2i:
	var start := Time.get_ticks_usec()
	var targets_end: int
	if legacy:
		for _i in SWORDS:
			Legacy.targets(self)
		targets_end = Time.get_ticks_usec()
		for i in QUERIES:
			Legacy.query(self, Vector3(3.0 * i, 0.0, 2.0), 8.0, {"team_not": 1})
	else:
		for _i in SWORDS:
			Proj.targets(self)
		targets_end = Time.get_ticks_usec()
		for i in QUERIES:
			CR.query(self, Vector3(3.0 * i, 0.0, 2.0), 8.0, {"team_not": 1})
	return Vector2i(targets_end - start, Time.get_ticks_usec() - targets_end)


func _measure_alive() -> int:
	# 下限只做 30 × 60 次 alive() 和循环计数，便于判断组员缓存之外还剩多少成本。
	var living := 0
	var start := Time.get_ticks_usec()
	for _i in SWORDS:
		for actor: Variant in _actors:
			if Proj.alive(actor):
				living += 1
	var elapsed := Time.get_ticks_usec() - start
	_expect(living == SWORDS * TARGETS, "判活下限样本应全为存活目标")
	return elapsed


func _matches() -> bool:
	# 额外比较顺序。若距离完全相同，飞剑和召唤物的命中依赖旧遍历顺序。
	if Legacy.targets(self) != Proj.targets(self) or not _same_combatants(Legacy.all(self), CR.all(self)):
		return false
	for i in QUERIES:
		var center := Vector3(3.0 * i, 0.0, 2.0)
		var filter := {"team_not": 1}
		if not _same_combatants(Legacy.query(self, center, 8.0, filter), CR.query(self, center, 8.0, filter)):
			return false
	return true


func _same_combatants(old: Array, current: Array) -> bool:
	if old.size() != current.size():
		return false
	for i in old.size():
		var a: Variant = old[i]
		var b: Variant = current[i]
		if Legacy.node_of(a) != CR.node_of(b) or Legacy.get_kind(a) != CR.get_kind(b) or Legacy.get_team(a) != CR.get_team(b):
			return false
	return true


func _replace_ten() -> void:
	# 先读缓存再释放十个节点。同一阶段只剔除旧节点，补进来的等下一帧。
	_expect(_matches(), "替换前")
	var old_ref := CR.adapt(_actors[0]) as CR.Ref
	var old_id := _actors[0].get_instance_id()
	var old_registered_count := CR.all(self).size()
	for i in 10:
		_actors[i].free()
		_actors[i] = _spawn(i)
	_expect(old_ref.node() == null and not CR._refs.has(old_id), "释放节点后删除对应 Ref")
	_expect(Proj.targets(self).size() == TARGETS - 10 and CR.all(self).size() == old_registered_count - 10,
			"同帧过滤释放节点，新节点留到下一帧")
	_expect(Legacy.targets(self).size() == TARGETS and Legacy.all(self).size() == old_registered_count, "同帧基线已包含补入节点")


func _edge_cases() -> void:
	var previous_all := CR.all(self)
	var peer := PeerTarget.new()
	peer.add_to_group(&"player")
	_arena.add_child(peer)
	_expect(is_same(CR.all(self), previous_all), "同帧新玩家延迟到下一帧登记")
	await process_frame
	_expect(_matches(), "下一帧登记玩家")
	_expect(is_same(Proj.targets(self), Proj.targets(self)) and is_same(CR.all(self), CR.all(self)), "同帧同组复用数组")
	var old_ref := CR.adapt(peer) as CR.Ref
	var first := _actors[0]
	var previous := Proj.targets(self)
	first.active = false
	_expect(_matches() and not Proj.targets(self).has(first) and previous.has(first), "同帧死亡与旧数组快照")
	first.active = true
	_expect(_matches() and Proj.targets(self).has(first), "同帧复活")
	var detached := _actors[2]
	_arena.remove_child(detached)
	_expect(not Proj.targets(self).has(detached) and _matches(), "节点退树但尚未释放时立即过滤")
	detached.free()

	var other := _actors[1]
	var previous_targets := Proj.targets(self)
	previous_all = CR.all(self)
	first.remove_from_group(&"enemies")
	other.add_to_group(&"enemies")
	_arena.move_child(other, 0)
	_expect(is_same(Proj.targets(self), previous_targets) and is_same(CR.all(self), previous_all), "组员和树序沿用同帧首次快照")
	peer.peer = 19
	peer.set_meta("combat_kind", "pet")
	peer.set_meta("combat_team", 1)
	_expect(old_ref.owner_peer == 7 and old_ref.kind == "player" and old_ref.team == 1007, "同帧继续使用 Ref 快照字段")
	_expect(CR.query(self, Vector3.ZERO, 100.0, {"kinds": ["player"], "team_not": 1}).has(old_ref), "同帧查询使用快照字段")
	await process_frame
	# 由下一帧的首次查询驱动快照更新，持有的 Ref 也随之更新。
	_expect(_matches(), "下帧组员、树序和队伍过滤追上基线")
	_expect(is_same(CR.adapt(peer), old_ref) and old_ref.owner_peer == 19 and old_ref.kind == "pet" and old_ref.team == 1,
			"下帧原位刷新 Ref 字段")

	# queue_free 尚未退树。旧分组先在下一帧进入快照，再核对原生组的立即排除和旧组回退。
	var native := _actors[3]
	var mixed := _actors[7]
	mixed.add_to_group(&"enemies")
	await process_frame
	_expect(_matches(), "原生战斗体加入旧组")
	native.queue_free()
	mixed.queue_free()
	_expect(_matches(), "原生组排除待释放节点并保留旧组回退")

	var physics_actor := _spawn(0)
	_expect(not Proj.targets(self).has(physics_actor), "空闲帧快照延迟纳入新目标")
	await physics_frame
	_expect(Engine.is_in_physics_frame() and Proj.targets(self).has(physics_actor) and _matches(), "物理步独立刷新组员")
	await process_frame
	_expect(not Engine.is_in_physics_frame() and _matches(), "切回空闲帧")

	# 在同一空闲帧切换 current_scene，验证换图立即清理旧组，新关依然遵守帧内快照规则。
	var old_arena := _arena
	_arena = Node3D.new()
	root.add_child(_arena)
	current_scene = _arena
	old_arena.free()
	_actors.clear()
	_expect(Proj.targets(self).is_empty() and CR.all(self).is_empty() and _matches(), "换场后空组")
	_spawn(0)
	_expect(Proj.targets(self).is_empty() and CR.all(self).is_empty(), "新场景同帧保持已取过的空组")
	await process_frame
	_expect(Proj.targets(self).size() == 1 and _matches(), "新场景下一帧索敌")


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_edge_pass = false
		print("PF08A FAIL %s" % label)


func _print_stats(label: String, samples: PackedInt64Array) -> int:
	samples.sort()
	var p50 := samples[ceili(float(samples.size()) * 0.50) - 1]
	var p95 := samples[ceili(float(samples.size()) * 0.95) - 1]
	var p99 := samples[ceili(float(samples.size()) * 0.99) - 1]
	print("PF08A %s p50_us=%d p95_us=%d p99_us=%d max_us=%d" % [label, p50, p95, p99, samples[-1]])
	return p95
