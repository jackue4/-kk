extends Node
## PF-182 按脚本文件拆开每帧的脚本耗时，手机网页上也能用。map_route.gd 加 `--mr-cpu` 时在大厅和每个机位各跑一次。
## 做法：把场景里正在跑 _process / _physics_process 的脚本节点全部接管过来，由这里按原来的先后顺序逐个调用并计时。
## 只用于看谁贵，不用于报帧率：调用次序有细微变化，计时本身也有开销（每个节点两次取时）。
## 网页的时钟最粗 0.1 毫秒，单次读数会跳，按几十帧累加后的平均值看。

var _idle: Array = []
var _phys: Array = []
var _us := {}
var _frames := 0
var _ticks := 0
var _last := 0
var spikes: Array = []      # 单次调用超过 slow_us 的：[脚本, 毫秒, 第几帧]
var slow_us := 40000
var long_us := 100000       # 整帧超过这个也记
var most := 40


static func run(tree: SceneTree, secs: float) -> Dictionary:
	var probe: Node = (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).new()
	probe.name = "Pf182Cpu"
	probe.process_mode = Node.PROCESS_MODE_ALWAYS
	probe.process_priority = -100000
	probe.process_physics_priority = -100000
	tree.root.add_child(probe)
	probe.call("_take", tree.root)
	await tree.create_timer(secs, true, false, true).timeout
	var out: Dictionary = probe.call("_give_back")
	probe.free()
	return out


func _take(root: Node) -> void:
	var order := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var kids := n.get_children()
		kids.reverse()
		stack.append_array(kids)
		order += 1
		# 停用的分支（人在地图里时的大厅）is_processing 仍是真，引擎并不会调，不能算进来
		if n == self or n.get_script() == null or not n.can_process():
			continue
		var key := str((n.get_script() as Script).resource_path).trim_prefix("res://")
		if key.is_empty():
			key = "内嵌脚本 " + str(n.name)
		if n.is_processing() and n.has_method("_process"):
			_idle.append([n.process_priority, order, n, key])
			n.set_process(false)
		if n.is_physics_processing() and n.has_method("_physics_process"):
			_phys.append([n.process_physics_priority, order, n, key + " ·物理"])
			n.set_physics_process(false)
	_idle.sort_custom(_before)
	_phys.sort_custom(_before)


func _before(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])


func _drive(rows: Array, method: StringName, dt: float) -> void:
	for row: Array in rows:
		if not is_instance_valid(row[2]):
			continue
		var n: Node = row[2]
		if not n.is_inside_tree() or not n.can_process():
			continue
		var t := Time.get_ticks_usec()
		n.call(method, dt)
		var kept: Array = _us.get_or_add(row[3], [0, 0])
		var cost := Time.get_ticks_usec() - t
		kept[0] += cost
		if cost > slow_us and spikes.size() < most:
			spikes.append([row[3], snappedf(cost / 1000.0, 0.1), _frames])
		kept[1] += 1


func _process(dt: float) -> void:
	_frames += 1
	# 长帧也记下来：和单次调用对不上的，就是出在协程、补间、延迟调用或渲染里
	var now := Time.get_ticks_usec()
	if _last > 0 and now - _last > long_us and spikes.size() < most:
		spikes.append(["整帧", roundi((now - _last) / 1000.0), _frames - 1])
	_last = now
	_drive(_idle, &"_process", dt)


func _physics_process(dt: float) -> void:
	_ticks += 1
	_drive(_phys, &"_physics_process", dt)


func _give_back() -> Dictionary:
	for row: Array in _idle:
		if is_instance_valid(row[2]):
			(row[2] as Node).set_process(true)
	for row: Array in _phys:
		if is_instance_valid(row[2]):
			(row[2] as Node).set_physics_process(true)
	var rows: Array = []
	var total := 0.0
	for key: String in _us:
		var ms := float(_us[key][0]) / 1000.0 / maxf(_frames, 1.0)
		total += ms
		rows.append([key, snappedf(ms, 0.001), snappedf(float(_us[key][1]) / maxf(_frames, 1.0), 0.1)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return {"frames": _frames, "ticks": _ticks, "nodes": _idle.size(), "phys_nodes": _phys.size(),
			"spikes": spikes, "ms_per_frame": snappedf(total, 0.01), "top": rows.slice(0, 45)}
