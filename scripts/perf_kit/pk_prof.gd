extends Node
## 脚本计时器（2026-12-11 PK-01）：哪个脚本的 _process 最费。网页 / 正式包里也能用（不靠编辑器的分析器）。
## 做法：把（开着以后新出现的 + 已有的）节点的 _process 停掉、由这里挨个叫并计时。只是量具：节点自己中途开关 process 的会叫错几次，别留在正式流程里。
## 用法：`var pf := Prof.new(); tree.root.add_child(pf)`，完了 `pf.report()` 打印。涩谷压测 `--pk-prof`。
## 故意不写 class_name：用 preload 引用。

var _list: Array = []
var _new: Array = []
var acc := {}       # 名字 → [微秒, 次数, 最长]
var frames := 0
var spikes := {}    # 名字 → [当了几次「尖峰帧里最费的」, 最多花了多少微秒]
var spike_n := 0
const SPIKE_US := 11000
var only: Node = null      # 只看这个节点下面的（空 = 全树）


func _ready() -> void:
	process_priority = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	var st: Array = [only if only != null else get_tree().root]
	while not st.is_empty():
		var n: Node = st.pop_back()
		_take(n)
		for c: Node in n.get_children():
			st.append(c)
	get_tree().node_added.connect(func(n: Node) -> void: _new.append(n))


func _take(n: Node) -> void:
	if n == self or n.get_script() == null or not n.has_method("_process") or not n.is_processing():
		return
	if only != null and not only.is_ancestor_of(n):
		return
	n.set_process(false)
	_list.append(n)


static func _nm(n: Node) -> String:
	var sc: Script = n.get_script()
	var p := sc.resource_path
	if p != "":
		return p.trim_prefix("res://scripts/")
	var base: Script = sc.get_base_script()
	var par := n.get_parent()
	var ps := ""
	while par != null:
		if par.get_script() != null and (par.get_script() as Script).resource_path != "":
			ps = (par.get_script() as Script).resource_path.get_file()
			break
		par = par.get_parent()
	var pr: PackedStringArray = []
	for d: Dictionary in sc.get_script_property_list():
		if int(d["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			pr.append(str(d["name"]))
		if pr.size() >= 5:
			break
	return "内嵌类(%s…) ⊂ %s%s" % [",".join(pr), ps, (" : " + base.resource_path.get_file()) if base != null else ""]


func _process(dt: float) -> void:
	frames += 1
	var nw := _new
	_new = []
	for x: Variant in nw:
		if is_instance_valid(x):
			_take(x as Node)
	var keep: Array = []
	var fr := {}
	for x2: Variant in _list:
		if not is_instance_valid(x2):
			continue
		var n := x2 as Node
		keep.append(n)
		if not n.is_inside_tree() or not n.can_process() or n.is_queued_for_deletion():
			continue
		var t0 := Time.get_ticks_usec()
		n.call("_process", dt)
		var us := Time.get_ticks_usec() - t0
		if not is_instance_valid(n):
			continue
		var k := _nm(n) if not n.has_meta("pk_nm") else str(n.get_meta("pk_nm"))
		n.set_meta("pk_nm", k)
		var a: Array = acc.get(k, [0, 0, 0])
		a[0] = int(a[0]) + us
		a[1] = int(a[1]) + 1
		a[2] = maxi(int(a[2]), us)
		acc[k] = a
		fr[k] = int(fr.get(k, 0)) + us
	_list = keep
	var tot := 0
	var tk := ""
	for k3: String in fr:
		tot += int(fr[k3])
		if tk == "" or int(fr[k3]) > int(fr[tk]):
			tk = k3
	if tot > SPIKE_US:      # 这一帧脚本花得特别多：记账给最费的那一个
		spikes[tk] = [int((spikes.get(tk, [0, 0]) as Array)[0]) + 1, maxi(int((spikes.get(tk, [0, 0]) as Array)[1]), int(fr[tk]))]
		spike_n += 1


func report(top := 40) -> void:
	var tot := 0
	for k: String in acc:
		tot += int(acc[k][0])
	print("[pk-prof] %d 帧 · 每帧 _process 合计 %.2f ms" % [frames, float(tot) / 1000.0 / maxf(1.0, float(frames))])
	var ks: Array = acc.keys()
	ks.sort_custom(func(x: String, y: String) -> bool: return int(acc[x][0]) > int(acc[y][0]))
	for k2: String in ks.slice(0, top):
		var a: Array = acc[k2]
		print("[pk-prof] %7.3f ms/帧 · %5.1f 个/帧 · 每次 %6.1f µs · 最长 %6d µs  %s" % [float(a[0]) / 1000.0 / float(frames), float(a[1]) / float(frames), float(a[0]) / float(a[1]), a[2], k2])
	print("[pk-prof] 脚本超过 %d ms 的尖峰帧 %d 个，各自最费的：%s" % [SPIKE_US / 1000, spike_n, str(spikes)])
