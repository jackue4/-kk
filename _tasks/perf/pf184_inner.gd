extends RefCounted
## PF-184：脚本以外、引擎自己每帧花掉的处理器时间花在谁身上。pf184_fight.gd 带 --pf184-inner 时在每段末尾调。
## 一、逐个节点手动叫一次「引擎内部的每帧处理」并计时（动画、粒子、骨骼、补间都在这一步），按类型和挂在谁身上汇总
## 二、把几大块轮流停掉，和不停的交替量整帧时长（夹在中间比，场面自己的起伏不会算进去）

const ALT := 5             # 每块停 / 不停交替几回
const HOLD := 16           # 每回多少帧，前 4 帧不算


static func run(tree: SceneTree, lv: Node, m: Node) -> Dictionary:
	var out := {"inner": _inner(tree), "tweens": tree.get_processed_tweens().size(), "nodes": tree.get_node_count()}
	out["cut"] = await _cuts(tree, lv, m)
	return out


static func _owner_of(n: Node) -> String:
	var up := n
	while up != null:
		var s: Script = up.get_script()
		if s != null and s.resource_path != "":
			return s.resource_path.trim_prefix("res://scripts/")
		up = up.get_parent()
	return "?"


static func _inner(tree: SceneTree) -> Array:
	var by := {}
	var todo: Array[Node] = [tree.root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children(true))
		var kinds: Array = []
		if n.is_processing_internal() and n.can_process():
			kinds.append([n.get_class(), Node.NOTIFICATION_INTERNAL_PROCESS])
		if n is Skeleton3D:
			kinds.append(["Skeleton3D 重算", -1])
		for k: Array in kinds:
			var t0 := Time.get_ticks_usec()
			if int(k[1]) < 0:
				(n as Skeleton3D).force_update_all_bone_transforms()
			else:
				n.notification(int(k[1]))
			var us := Time.get_ticks_usec() - t0
			var key := "%s @ %s" % [k[0], _owner_of(n)]
			var e: Array = by.get_or_add(key, [0, 0])
			e[0] += 1
			e[1] += us
	var rows: Array = []
	for key: String in by:
		rows.append([key, by[key][0], snappedf(float(by[key][1]) * 0.001, 0.001)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return rows.slice(0, 30)


static func _cuts(tree: SceneTree, lv: Node, m: Node) -> Array:
	var all: Array[Node] = []
	var todo: Array[Node] = [tree.root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		all.append(n)
		todo.append_array(n.get_children())
	var pick := func(f: Callable) -> Array[Node]:
		var got: Array[Node] = []
		for n in all:
			if f.call(n):
				got.append(n)
		return got
	var by_script := func(tail: String) -> Array[Node]:
		return pick.call(func(n: Node) -> bool: return n.get_script() != null and (n.get_script() as Script).resource_path.ends_with(tail))
	var sets := {
		"动画": ["proc", pick.call(func(n: Node) -> bool: return n is AnimationMixer)],
		"粒子画": ["hide", pick.call(func(n: Node) -> bool: return n is GPUParticles3D or n is CPUParticles3D)],
		"助战的人": ["proc", by_script.call("ba_squad.gd")],
		"路人": ["proc", by_script.call("cl_folk.gd")],
		"车流": ["proc", by_script.call("cl_cars.gd")],
		"看穿": ["proc", by_script.call("cl_see.gd")],
		"街具": ["proc", by_script.call("cl_props.gd") + by_script.call("city_props.gd")],
		"界面": ["hide", pick.call(func(n: Node) -> bool: return n is CanvasLayer)],
		"界面停": ["proc", pick.call(func(n: Node) -> bool: return n is CanvasLayer)],
		"首领": ["hide", by_script.call("cb_boss.gd")],
		"首领停": ["proc", by_script.call("cb_boss.gd") + by_script.call("cb_director.gd")],
		"主角停": ["proc", [m.get("player")]],
		"人群停": ["proc", pick.call(func(n: Node) -> bool: return n is Node3D and n.get_script() != null and (n.get_script() as Script).resource_path.ends_with("remote_player.gd"))],
		"关卡全停": ["proc", [lv]],
		"关卡全藏": ["hide", pick.call(func(n: Node) -> bool: return n is VisualInstance3D and n.get_parent() != null)],
		"影子": ["shadow", pick.call(func(n: Node) -> bool: return n is DirectionalLight3D and (n as Light3D).shadow_enabled)],
	}
	var rows: Array = []
	for key: String in sets:
		var how: String = sets[key][0]
		var list: Array = (sets[key][1] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n))
		var on_ms: Array[float] = []
		var off_ms: Array[float] = []
		for _r in ALT:
			on_ms.append_array(await _hold(tree))
			var back := _cut(how, list)
			off_ms.append_array(await _hold(tree))
			back.call()
		on_ms.sort()
		off_ms.sort()
		rows.append([key, list.size(), snappedf(on_ms[on_ms.size() / 2], 0.01), snappedf(on_ms[on_ms.size() / 2] - off_ms[off_ms.size() / 2], 0.01)])
	return rows


## 停掉一批，返回还原用的函数
static func _cut(how: String, list: Array) -> Callable:
	var old: Array = []
	for n: Variant in list:
		if not is_instance_valid(n):
			continue
		match how:
			"proc":
				old.append([n, "process_mode", (n as Node).process_mode])
				(n as Node).process_mode = Node.PROCESS_MODE_DISABLED
			"hide":
				old.append([n, "visible", (n as Object).get("visible")])
				(n as Object).set("visible", false)
			"shadow":
				old.append([n, "shadow_enabled", true])
				(n as Light3D).shadow_enabled = false
	return func() -> void:
		for e: Array in old:
			if is_instance_valid(e[0]):
				(e[0] as Object).set(e[1], e[2])


static func _hold(tree: SceneTree) -> Array[float]:
	var out: Array[float] = []
	var last := 0
	for i in HOLD:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		if i >= 4:
			out.append(float(now - last) * 0.001)
		last = now
	return out
