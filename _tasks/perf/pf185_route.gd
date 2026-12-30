extends RefCounted
## PF-185 固定路线回放，由 map_route.gd 的 `--mr-pf185=<段,段…>` 在涩谷里调用。优化前后走同一条路、同样的限速，才能比。
##   walk      主角冲刺，沿中心区车道转弯（真的按键 + 真的移动约束）
##   town      喵喵车在中心区连续转弯，限速 90 公里/时
##   cross     流星车横穿几个街区到城边再折回，限速 215 公里/时
##   ring      环城大道 + 接出去的公路，限速 215 公里/时
##   coast     外圈环线（海岸、铁路并行段），限速 200 公里/时
##   jet       喷气机低空穿城、海岸线、再穿回来，全程推进（约 470 公里/时）
##   sword     御剑贴楼顶绕中心区
##   mobs      单人打一群怪：普攻 + 四招轮流放
## 参数：--pf185-secs=20 每段秒数；--pf185-csv=<目录> 逐帧明细写成 CSV；--pf185-shots=秒,秒… 在这些时刻各存一张图（会拖慢那一帧，量帧时别开）
##       --pf185-slow=<毫秒> 打怪段显卡连着 8 帧超过它就存一张图，并列出镜头跟前的特效
## 每段先原地停 2.5 秒再开始记，放人、换车那一下不算。路线点从地图自己的车道图和环线取，按最短路连起来，每次一样。

const PARTS: Array[String] = ["walk", "town", "cross", "ring", "coast", "jet", "sword", "mobs"]


class Rec extends Node:
	## 每帧只记几个数，不分配字典。at/pos 用来回查长帧发生在哪
	var on := false
	var ft := PackedFloat64Array()
	var script_ms := PackedFloat64Array()
	var draw_ms := PackedFloat64Array()
	var phys_ms := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var rcpu := PackedFloat64Array()
	var draws := PackedInt32Array()
	var prims := PackedInt32Array()
	var pipes := PackedInt32Array()
	var ress := PackedInt32Array()
	var nodes := PackedInt32Array()
	var pos := PackedVector3Array()
	var _prev := 0
	var _pre := 0
	var _post := 0
	var _rid: RID
	var eye: Callable

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -2000000
		_rid = get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_rid, true)
		RenderingServer.frame_pre_draw.connect(_on_pre)
		RenderingServer.frame_post_draw.connect(_on_post)

	func _exit_tree() -> void:
		RenderingServer.frame_pre_draw.disconnect(_on_pre)
		RenderingServer.frame_post_draw.disconnect(_on_post)

	func _on_pre() -> void:
		_pre = Time.get_ticks_usec()

	func _on_post() -> void:
		_post = Time.get_ticks_usec()

	## 渲染开了单独线程时，主线程去读这几个数会等它画完。改成到渲染线程上读，晚一帧拿到
	var _seen := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])

	func _read() -> void:
		_seen[0] = RenderingServer.viewport_get_measured_render_time_gpu(_rid)
		_seen[1] = RenderingServer.viewport_get_measured_render_time_cpu(_rid)
		_seen[2] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		_seen[3] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)

	func start() -> void:
		for a: String in ["ft", "script_ms", "draw_ms", "phys_ms", "gpu", "rcpu", "draws", "prims", "pipes", "ress", "nodes", "pos"]:
			set(a, get(a).slice(0, 0))
		_prev = 0
		on = true

	func _process(_dt: float) -> void:
		var now := Time.get_ticks_usec()
		RenderingServer.call_on_render_thread(_read)
		if on and _prev > 0:
			ft.append(float(now - _prev) / 1000.0)
			script_ms.append(float(_pre - _prev) / 1000.0 if _pre > _prev else 0.0)
			draw_ms.append(float(_post - _pre) / 1000.0 if _post > _pre and _pre > _prev else 0.0)
			phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
			gpu.append(_seen[0])
			rcpu.append(_seen[1])
			draws.append(int(_seen[2]))
			prims.append(int(_seen[3]))
			pipes.append(int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
					+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)))
			ress.append(int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)))
			nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
			pos.append(eye.call() if eye.is_valid() else Vector3.ZERO)
		_prev = Time.get_ticks_usec()


static func _arg(prefix: String, dflt: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return dflt


static func _wait(tree: SceneTree, sec: float) -> void:
	var end := Time.get_ticks_usec() + int(sec * 1000000.0)
	while Time.get_ticks_usec() < end:
		await tree.process_frame


static func _q(a: PackedFloat64Array, k: float) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return snappedf(s[int((s.size() - 1) * k)], 0.01)


## 每段的结果。low1 = 最慢 1% 的帧平均多长，换算成帧率；over = 超过 16.7 / 20 / 25 / 33.4 / 50 毫秒的帧占百分之几和几帧
static func report(rec: Rec) -> Dictionary:
	var n := rec.ft.size()
	if n == 0:
		return {"n": 0}
	var s := rec.ft.duplicate()
	s.sort()
	var sum := 0.0
	var over := [0, 0, 0, 0, 0]
	var lim := [16.8, 20.0, 25.0, 33.4, 50.0]
	for v: float in s:
		sum += v
		for i in 5:
			if v > float(lim[i]):
				over[i] += 1
	var slow := maxi(1, int(ceil(n * 0.01)))
	var tail := 0.0
	for i in slow:
		tail += s[n - 1 - i]
	var out := {"n": n, "secs": snappedf(sum / 1000.0, 0.1), "fps": snappedf(1000.0 * n / sum, 0.1), "p50": _q(rec.ft, 0.5), "p95": _q(rec.ft, 0.95), "p99": _q(rec.ft, 0.99),
			"max": snappedf(s[n - 1], 0.1), "low1_fps": snappedf(1000.0 * slow / tail, 0.1), "over": over}
	for k: Array in [["script", rec.script_ms], ["draw", rec.draw_ms], ["phys", rec.phys_ms], ["gpu", rec.gpu], ["rcpu", rec.rcpu]]:
		out[k[0]] = [_q(k[1], 0.5), _q(k[1], 0.95), _q(k[1], 1.0)]
	var d := 0
	var p := 0
	for i in n:
		d += rec.draws[i]
		p += rec.prims[i]
	out["draws"] = d / n
	out["prims"] = p / n
	# 最慢的十帧：第几秒、多长、脚本、提交绘制、新编几条管线、多几个资源 / 节点、在哪
	var order: Array = range(n)
	order.sort_custom(func(a: int, b: int) -> bool: return rec.ft[a] > rec.ft[b])
	var at := PackedFloat64Array()
	var t := 0.0
	for i in n:
		at.append(t)
		t += rec.ft[i] / 1000.0
	var worst := []
	for i: int in order.slice(0, 10):
		var j := maxi(i - 1, 0)
		worst.append([snappedf(at[i], 0.01), snappedf(rec.ft[i], 0.1), snappedf(rec.script_ms[i], 0.1), snappedf(rec.draw_ms[i], 0.1), rec.pipes[i] - rec.pipes[j], rec.ress[i] - rec.ress[j], rec.nodes[i] - rec.nodes[j],
				[roundi(rec.pos[i].x), roundi(rec.pos[i].y), roundi(rec.pos[i].z)]])
	out["worst"] = worst
	return out


static func _csv(rec: Rec, seg: String) -> void:
	var dir := _arg("--pf185-csv=", "")
	if dir == "":
		return
	var f := FileAccess.open(dir.path_join(seg + ".csv"), FileAccess.WRITE)
	if f == null:
		return
	f.store_line("ms,script,draw,phys,gpu,rcpu,draws,prims,pipes,ress,nodes,x,y,z")
	for i in rec.ft.size():
		f.store_line("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d,%d,%.0f,%.0f,%.0f" % [rec.ft[i], rec.script_ms[i], rec.draw_ms[i], rec.phys_ms[i], rec.gpu[i], rec.rcpu[i], rec.draws[i], rec.prims[i],
				rec.pipes[i], rec.ress[i], rec.nodes[i], rec.pos[i].x, rec.pos[i].y, rec.pos[i].z])
	f.close()


# ---------- 路线 ----------

## 在车道图上按最短路把几个路过点连成一条线
class Net extends RefCounted:
	var P: PackedVector3Array
	var st: PackedInt32Array
	var cnt: PackedInt32Array
	var nxt: PackedInt32Array
	var length: PackedFloat32Array
	var big := {}

	func setup(cars: Object) -> void:
		P = cars.get("P")
		st = cars.get("st")
		cnt = cars.get("cnt")
		nxt = cars.get("nxt")
		length = cars.get("length")
		# 车道图里有不少断头小段：正着、反着各铺一遍，两边都到得了的最大一片才拿来连路
		var back := []
		back.resize(st.size())
		for i in st.size():
			back[i] = []
		for i in st.size():
			for q in 4:
				if nxt[i * 4 + q] >= 0:
					(back[nxt[i * 4 + q]] as Array).append(i)
		for seed_i in range(0, st.size(), maxi(1, st.size() / 24)):
			if big.has(seed_i):
				continue
			var fw := {seed_i: true}
			var todo := [seed_i]
			while not todo.is_empty():
				var c: int = todo.pop_back()
				for q in 4:
					var nx := nxt[c * 4 + q]
					if nx >= 0 and not fw.has(nx):
						fw[nx] = true
						todo.append(nx)
			var both := {seed_i: true}
			todo = [seed_i]
			while not todo.is_empty():
				var c: int = todo.pop_back()
				for nx: int in back[c]:
					if fw.has(nx) and not both.has(nx):
						both[nx] = true
						todo.append(nx)
			if both.size() > big.size():
				big = both
		print("PF185 走得通的车道 ", big.size(), " / ", st.size())

	func near_lane(x: float, z: float) -> int:
		var best := -1
		var bd := INF
		for i in st.size():
			if length[i] < 20.0 or not big.has(i):
				continue
			for q in range(st[i], st[i] + cnt[i], 3):
				var d := Vector2(P[q].x - x, P[q].z - z).length_squared()
				if d < bd:
					bd = d
					best = i
		return best

	func way(a: int, b: int) -> PackedInt32Array:
		var dist := {a: 0.0}
		var from := {}
		var open := {a: 0.0}
		while not open.is_empty():
			var cur := -1
			var cd := INF
			for k: int in open:
				if float(open[k]) < cd:
					cd = open[k]
					cur = k
			open.erase(cur)
			if cur == b:
				break
			for q in 4:
				var nx := nxt[cur * 4 + q]
				if nx < 0:
					continue
				var nd := cd + length[nx]
				if nd < float(dist.get(nx, INF)):
					dist[nx] = nd
					from[nx] = cur
					open[nx] = nd
		var out := PackedInt32Array()
		if not dist.has(b):
			return out
		var k := b
		while k != a:
			out.append(k)
			k = from[k]
		out.append(a)
		out.reverse()
		return out

	func line(stops: Array) -> PackedVector3Array:
		var lanes := PackedInt32Array()
		var last := near_lane(stops[0].x, stops[0].y)
		lanes.append(last)
		for i in range(1, stops.size()):
			var to := near_lane(stops[i].x, stops[i].y)
			if to == last:
				continue
			var w := way(last, to)
			if w.is_empty():
				print("PF185 走不通 ", stops[i])
				continue
			lanes.append_array(w.slice(1))
			last = to
		var raw := PackedVector3Array()
		for l in lanes:
			for q in range(st[l], st[l] + cnt[l]):
				if raw.is_empty() or raw[raw.size() - 1].distance_to(P[q]) > 0.05:
					raw.append(P[q])
		return (load("res://_tasks/perf/pf185_route.gd") as GDScript).call("even", raw, 2.0)


## 重新按 step 米一个点排匀，再把折角抹圆一点
static func even(raw: PackedVector3Array, step: float, soft := 3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if raw.size() < 2:
		return raw
	var carry := 0.0
	for i in raw.size() - 1:
		var a := raw[i]
		var b := raw[i + 1]
		var ln := a.distance_to(b)
		var t := carry
		while t < ln:
			out.append(a.lerp(b, t / ln))
			t += step
		carry = t - ln
	for _k in soft:
		var c := out.duplicate()
		for i in range(1, out.size() - 1):
			c[i] = (out[i - 1] + out[i] * 2.0 + out[i + 1]) * 0.25
		out = c
	return out


static func _len(p: PackedVector3Array) -> float:
	var s := 0.0
	for i in p.size() - 1:
		s += p[i].distance_to(p[i + 1])
	return s


# ---------- 段 ----------

static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var want: Array[String] = []
	want.assign(Array(_arg("--mr-pf185=", ",".join(PARTS)).split(",", false)))
	var secs := float(_arg("--pf185-secs=", "20"))
	var rec := Rec.new()
	tree.root.add_child(rec)
	var pl: Node3D = m.get("player")
	rec.eye = func() -> Vector3: return tree.root.get_viewport().get_camera_3d().global_position
	var keep: Node = (load("res://_tasks/perf/pf184_fight.gd") as GDScript).get("Keep").new()
	keep.set("p", pl)
	tree.root.add_child(keep)
	m.call("ensure_vehicle")
	var v := m.get_node("Vehicle")
	v.set("auto_input", true)
	var life: Object = lv.get("life")
	var net := Net.new()
	net.setup(life.get("cars"))
	# --pf185-set=名字+名字：开跑前先套上 pf185_ab.gd 里的几项画面开关，拿路线验证同机位量出来的省不省
	var sets := _arg("--pf185-set=", "")
	if sets != "":
		var ab: GDScript = load("res://_tasks/perf/pf185_ab.gd")
		var q: GDScript = load("res://scripts/quality.gd")
		var vars: Dictionary = ab.call("_vars", tree.root, q.call("_env", m), q.call("sun_of", lv), m, lv)
		for one: String in sets.split("+", false):
			((vars[one] as Array)[0] as Callable).call()
	print("PF185 世界一圈 ", lv.call("period"), " 车道 ", net.st.size())
	var coast: PackedVector3Array = ((lv.get("coast_view") as Object).get("traffic") as Object).get("path")
	for part: String in want:
		var line := PackedVector3Array()
		match part:
			"walk":
				line = net.line([Vector2(30, 20), Vector2(-140, -60), Vector2(-120, 140), Vector2(120, 120), Vector2(140, -120)])
				await _walk(route, m, lv, tree, rec, line, secs)
			"town":
				line = net.line([Vector2(200, 180), Vector2(20, 10), Vector2(-180, -120), Vector2(-60, -230), Vector2(180, -160), Vector2(60, 60), Vector2(-200, 160), Vector2(60, 230), Vector2(230, 20)])
				await _drive(route, m, lv, v, tree, rec, part, "cat", line, 25.0, secs)
			"cross":
				line = net.line([Vector2(-880, -620), Vector2(-420, -300), Vector2(20, 20), Vector2(480, 300), Vector2(880, 560), Vector2(860, -500), Vector2(300, -420), Vector2(-300, 380), Vector2(-860, 600)])
				await _drive(route, m, lv, v, tree, rec, part, "meteor", line, 60.0, secs * 1.5)
			"ring":
				line = net.line([Vector2(-900, -950), Vector2(900, -960), Vector2(960, 900), Vector2(-900, 960), Vector2(-960, -800)])
				await _drive(route, m, lv, v, tree, rec, part, "meteor", line, 60.0, secs)
			"coast":
				var raw := PackedVector3Array()
				var from := int(float(_arg("--pf185-from=", "0.35")) * coast.size())
				for i in coast.size():
					raw.append(coast[(from + i) % coast.size()])
				line = even(raw, 2.0, 1)
				await _drive(route, m, lv, v, tree, rec, part, "meteor", line, 55.0, secs * 1.5)
			"jet":
				await _fly(route, m, lv, v, tree, rec, part, "jet", [Vector3(0, 110, 420), Vector3(0, 95, 0), Vector3(-60, 95, -700), Vector3(700, 90, -1250), Vector3(1400, 70, -700), Vector3(1450, 70, 500), Vector3(800, 100, 1250),
						Vector3(100, 95, 500), Vector3(0, 95, -200), Vector3(-900, 100, -600), Vector3(-1400, 90, 200), Vector3(-500, 100, 900), Vector3(0, 95, 200)], true, secs * 2.0)
			"sword":
				await _fly(route, m, lv, v, tree, rec, part, "sword", [Vector3(150, 118, 150), Vector3(-150, 118, 100), Vector3(-160, 118, -160), Vector3(120, 118, -200), Vector3(260, 118, 40), Vector3(60, 118, 240), Vector3(-260, 118, 200),
						Vector3(-300, 118, -260), Vector3(200, 118, -300)], false, secs)
			"mobs":
				await _mobs(route, m, lv, tree, rec, secs)
	rec.queue_free()
	keep.queue_free()


## --pf185-cpu：整段按脚本文件拆开耗时（pf182_cpu.gd 接管逐个调用）。次序会变一点，只看谁贵，不和正式读数混
static var _cpu: Node = null


static func _go(rec: Rec) -> void:
	if OS.get_cmdline_user_args().has("--pf185-cpu"):
		_cpu = (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).new()
		_cpu.process_mode = Node.PROCESS_MODE_ALWAYS
		_cpu.process_priority = -100000
		_cpu.process_physics_priority = -100000
		_cpu.set("slow_us", 2500)
		_cpu.set("long_us", 18000)
		_cpu.set("most", 400)
		rec.get_tree().root.add_child(_cpu)
		_cpu.call("_take", rec.get_tree().root)
	# --pf184-rprof 配 --remote-debug：逐帧的函数耗时发给 artifacts/pcwin-1227/rprof.py
	if OS.get_cmdline_user_args().has("--pf184-rprof") and EngineDebugger.is_active():
		_part_n += 1
		EngineDebugger.send_message("pf184:stage", ["p%d" % _part_n])
		EngineDebugger.profiler_enable("servers", true, [256])
	rec.start()


static var _part_n := 0


static func _done(route: Node, rec: Rec, seg: String, extra := {}) -> void:
	rec.on = false
	if OS.get_cmdline_user_args().has("--pf184-rprof") and EngineDebugger.is_active():
		EngineDebugger.profiler_enable("servers", false)
	if _cpu != null:
		route.call("_emit", "r185cpu." + seg, _cpu.call("_give_back"))
		_cpu.free()
		_cpu = null
	var d := report(rec)
	_csv(rec, seg)
	d.merge(route.call("_mem"))
	d.merge(extra)
	var lv: Variant = route.get("m").get("level")
	var pk := (lv as Node).get_node_or_null("PkLevel")
	d["pk_lv"] = int(pk.get("lv")) if pk != null else -1
	d["scale3d"] = snappedf(route.get_viewport().scaling_3d_scale, 0.01)
	d["msaa"] = route.get_viewport().msaa_3d
	route.call("_emit", "r185." + seg, d)


## 定点存图：到点了才存，存完把那一帧排除不了，所以只在出图的那趟开
class Snap extends RefCounted:
	var at := PackedFloat64Array()
	var route: Node
	var seg := ""
	var dir := ""
	var k := 0
	var rec: Rec
	var slow := 0.0
	var run := 0

	func tick(t: float) -> void:
		if slow > 0.0 and rec != null and not rec.gpu.is_empty():
			run = run + 1 if rec.gpu[-1] > slow else mini(run, 0)
			if run == 8:
				run = -90      # 一阵子只报一次
				_who(t)
				await RenderingServer.frame_post_draw
				route.get_viewport().get_texture().get_image().save_png(dir.path_join("%s_slow_%.1f.png" % [seg, t]))
		if k < at.size() and t >= at[k]:
			k += 1
			await RenderingServer.frame_post_draw
			var im := route.get_viewport().get_texture().get_image()
			im.save_png(dir.path_join("%s_%02d.png" % [seg, k]))

	## 镜头 15 米内看得见的粒子和半透明片，按来处数个数
	func _who(t: float) -> void:
		var eye := route.get_viewport().get_camera_3d()
		var tally := {}
		for g: GeometryInstance3D in route.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			if not g.is_visible_in_tree() or g.global_position.distance_to(eye.global_position) > 15.0:
				continue
			var up: Node = g
			while up != null and up.get_script() == null:
				up = up.get_parent()
			var src := str((up.get_script() as Script).resource_path).get_file() if up != null else "?"
			var mt: Material = g.material_override
			var key := "%s/%s/%s" % [src, g.get_class(), str((mt as ShaderMaterial).shader.resource_path).get_file() if mt is ShaderMaterial and (mt as ShaderMaterial).shader != null else "-"]
			tally[key] = int(tally.get(key, 0)) + 1
		print("PFSLOW ", seg, " ", snappedf(t, 0.1), " gpu ", snappedf(rec.gpu[-1], 0.1), " ", tally)

static func _snap(route: Node, seg: String, rec: Rec = null) -> Snap:
	var s := Snap.new()
	s.rec = rec
	s.slow = float(_arg("--pf185-slow=", "0"))
	s.route = route
	s.seg = seg
	s.dir = _arg("--pf185-dir=", "user://")
	for x: String in _arg("--pf185-shots=", "").split(",", false):
		s.at.append(float(x))
	return s


static func _stand(m: Node, lv: Node, p: Vector3, yaw: float) -> void:
	var pl: Node3D = m.get("player")
	pl.call("force_ground")
	pl.global_position = p
	pl.set("velocity", Vector3.ZERO)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))
	(m.get("cam") as Node).call("snap", yaw + PI, -0.2, 8.0)


static func _walk(route: Node, m: Node, lv: Node, tree: SceneTree, rec: Rec, line: PackedVector3Array, secs: float) -> void:
	var pl: Node3D = m.get("player")
	var rig: Node = m.get("cam")
	var a := line[0]
	var b := line[4]
	_stand(m, lv, Vector3(a.x, float(lv.call("floor_at", a.x, a.z)) + 0.05, a.z), atan2(b.x - a.x, b.z - a.z))
	await _wait(tree, 2.5)
	var shot := _snap(route, "walk")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var idx := 0
	var dist := 0.0
	var last := pl.global_position
	var far := 0.0
	var t := 0.0
	_go(rec)
	while t < secs:
		var p := pl.global_position
		while idx < line.size() - 1 and line[idx + 1].distance_squared_to(p) < line[idx].distance_squared_to(p):
			idx += 1
		far = maxf(far, Vector2(line[idx].x - p.x, line[idx].z - p.z).length())
		var tg := line[mini(idx + 4, line.size() - 1)]
		var want := atan2(tg.x - p.x, tg.z - p.z) + PI
		var dt := tree.root.get_process_delta_time()
		rig.set("yaw", lerp_angle(float(rig.get("yaw")), want, 1.0 - exp(-8.0 * dt)))
		await tree.process_frame
		t += tree.root.get_process_delta_time()
		dist += last.distance_to(pl.global_position)
		last = pl.global_position
		await shot.tick(t)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	_done(route, rec, "walk", {"m": roundi(dist), "off": snappedf(far, 0.1), "line": roundi(_len(line))})


static func _drive(route: Node, m: Node, lv: Node, v: Node, tree: SceneTree, rec: Rec, seg: String, id: String, line: PackedVector3Array, cap: float, secs: float) -> void:
	if line.size() < 40:
		route.call("_emit", "r185." + seg, {"error": "路线太短", "n": line.size()})
		return
	if bool(v.get("driving")):
		v.call("leave", true)
	if v.get("car") != null and is_instance_valid(v.get("car")):
		(v.get("car") as Node).queue_free()
		v.set("car", null)
	v.set("car_id", id)
	await tree.process_frame
	var a := line[0]
	var b := line[3]
	var yaw := atan2(b.x - a.x, b.z - a.z)
	_stand(m, lv, Vector3(a.x, float(lv.call("floor_at", a.x, a.z, a.y + 1.5)) + 0.05, a.z), yaw)
	await _wait(tree, 1.5)
	if not bool(v.call("enter")):
		route.call("_emit", "r185." + seg, {"error": "上不了车 " + str(v.call("block"))})
		return
	var s: RefCounted = v.get("sim")
	s.call("place", Vector3(a.x, a.y, a.z), yaw, Vector3.ZERO)
	await _wait(tree, 2.5)
	var shot := _snap(route, seg)
	var idx := 0
	var t := 0.0
	var dist := 0.0
	var last: Vector3 = s.get("pos")
	var walls := 0
	var off := 0.0
	var resets := 0
	var n := line.size()
	var vsum := 0.0
	var vtop := 0.0
	var stuck := 0.0
	_go(rec)
	while t < secs and idx < n - 12 and is_instance_valid(v) and bool(v.get("driving")):
		var p: Vector3 = s.get("pos")
		var vv: float = s.call("speed")
		for q in 40:
			if idx < n - 1 and line[idx + 1].distance_squared_to(p) < line[idx].distance_squared_to(p):
				idx += 1
			else:
				break
		var o := Vector2(line[idx].x - p.x, line[idx].z - p.z).length()
		off = maxf(off, o)
		var look := 5.0 + vv * 0.34
		var ahead := func(d: float) -> Vector3: return line[mini(idx + int(d / 2.0), n - 1)]
		var tg: Vector3 = ahead.call(look)
		var vel: Vector3 = s.get("vel")
		var hd: float = atan2(vel.x, vel.z) if vv > 3.0 else float(s.get("yaw"))
		var e := wrapf(atan2(tg.x - p.x, tg.z - p.z) - hd, -PI, PI)
		var vmax := cap
		var far := 14.0 + vv * vv / 40.0
		for qd in 12:
			var d := 4.0 + far * float(qd) / 11.0
			var a1: Vector3 = ahead.call(d)
			var a2: Vector3 = ahead.call(d + 8.0)
			var a0: Vector3 = ahead.call(maxf(d - 8.0, 0.0))
			var da := absf(wrapf(atan2(a2.x - a1.x, a2.z - a1.z) - atan2(a1.x - a0.x, a1.z - a0.z), -PI, PI)) if a2.distance_to(a1) > 1.0 and a1.distance_to(a0) > 1.0 else 0.0
			vmax = minf(vmax, sqrt(15.0 / maxf(da / 8.0, 0.002) + 2.0 * 17.0 * maxf(d - 9.0, 0.0)))
		s.set("in_gas", 1.0 if vv < vmax else 0.0)
		s.set("in_brake", 1.0 if vv > vmax * 1.05 else 0.0)
		s.set("in_steer", clampf(e * 3.0, -1.0, 1.0))
		s.set("in_hand", false)
		s.set("in_nitro", vv < vmax * 0.9 and vmax > 45.0 and vv > 25.0)
		var w0 := float(s.get("contact"))
		await tree.process_frame
		var dt := tree.root.get_process_delta_time()
		t += dt
		stuck = stuck + dt if vv < 2.0 else 0.0
		if stuck > 2.0 or o > 25.0:      # 卡住 / 冲出去了：放回路线上，记一次
			resets += 1
			stuck = 0.0
			var c := line[mini(idx + 6, n - 2)]
			var c1 := line[mini(idx + 9, n - 1)]
			s.call("place", c, atan2(c1.x - c.x, c1.z - c.z), (c1 - c).normalized() * 12.0)
			last = c
		walls += 1 if float(s.get("contact")) > 0.0 and w0 <= 0.0 else 0
		var np: Vector3 = s.get("pos")
		dist += last.distance_to(np)
		last = np
		vsum += vv * dt
		vtop = maxf(vtop, vv)
		await shot.tick(t)
	for k: String in ["in_gas", "in_steer"]:
		s.set(k, 0.0)
	s.set("in_brake", 1.0)
	s.set("in_nitro", false)
	_done(route, rec, seg, {"m": roundi(dist), "kmh": roundi(vsum / maxf(t, 0.1) * 3.6), "top_kmh": roundi(vtop * 3.6), "walls": walls, "off": snappedf(off, 0.1), "resets": resets, "line": roundi(_len(line)), "veh_us": roundi(float(v.get("cost_us")))})
	if bool(v.get("driving")):
		v.call("leave", true)
	await tree.process_frame


## 飞行：真机身、真操控，朝下一个路过点转；高度也按点来
static func _fly(route: Node, m: Node, lv: Node, v: Node, tree: SceneTree, rec: Rec, seg: String, id: String, pts: Array, boost: bool, secs: float) -> void:
	if bool(v.get("driving")):
		v.call("leave", true)
	await tree.process_frame
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[1]
	var yaw := atan2(b.x - a.x, b.z - a.z)
	var pl: Node3D = m.get("player")
	v.set("car_id", id)
	(v.get("air") as Node).set("id", id)
	_stand(m, lv, a, yaw)
	await _wait(tree, 0.3)
	pl.global_position = a
	pl.set("velocity", Vector3(sin(yaw), 0.0, cos(yaw)) * 40.0)
	if not bool(v.call("enter")):
		route.call("_emit", "r185." + seg, {"error": "上不了飞行器 " + str(v.call("block"))})
		return
	var s: RefCounted = v.get("sim")
	s.set("yaw", yaw)
	var shot := _snap(route, seg)
	var hold := func(p: Vector3, vv: Vector3) -> void:
		s.call("place", p, yaw, vv)
	# 上机后先原地耗 2.5 秒：每帧放回起点
	var end := Time.get_ticks_usec() + 2500000
	while Time.get_ticks_usec() < end:
		hold.call(a, Vector3(sin(yaw), 0.0, cos(yaw)) * 60.0)
		await tree.process_frame
	var k := 1
	var t := 0.0
	var dist := 0.0
	var last: Vector3 = s.get("pos")
	var vsum := 0.0
	var laps := 0
	_go(rec)
	while t < secs and bool(v.get("driving")):
		var p: Vector3 = s.get("pos")
		var tg: Vector3 = pts[k]
		if Vector2(tg.x - p.x, tg.z - p.z).length() < (110.0 if boost else 45.0):
			k += 1
			if k >= pts.size():
				k = 1
				laps += 1
			tg = pts[k]
		var vel: Vector3 = s.get("vel")
		var hd := atan2(vel.x, vel.z) if Vector2(vel.x, vel.z).length() > 4.0 else float(s.get("yaw"))
		var e := wrapf(atan2(tg.x - p.x, tg.z - p.z) - hd, -PI, PI)
		var gy := maxf(float(lv.call("floor_at", p.x + sin(hd) * 90.0, p.z + cos(hd) * 90.0, 9999.0)) + 22.0, tg.y)
		s.set("in_gas", 1.0)
		s.set("in_brake", 0.0)
		s.set("in_steer", clampf(e * 2.4, -1.0, 1.0))
		s.set("in_climb", clampf((gy - p.y) * 0.05 - vel.y * 0.03, -1.0, 1.0))
		s.set("in_nitro", boost)
		if boost:
			s.set("fuel", 1.0)      # 罐子一直满：量的是一直最快时的补建压力
		await tree.process_frame
		var dt := tree.root.get_process_delta_time()
		t += dt
		var np: Vector3 = s.get("pos")
		dist += last.distance_to(np)
		last = np
		vsum += float(s.call("speed")) * dt
		await shot.tick(t)
	s.set("in_nitro", false)
	_done(route, rec, seg, {"m": roundi(dist), "kmh": roundi(vsum / maxf(t, 0.1) * 3.6), "top_kmh": roundi(float(s.get("max_speed")) * 3.6), "hits": s.get("hits"), "stops": k + laps * pts.size()})
	if bool(v.get("driving")):
		v.call("leave", true)
	await tree.process_frame


## 单人打怪：挑离出生点最近的营地，站过去，普攻 + 四招轮流放
static func _mobs(route: Node, m: Node, lv: Node, tree: SceneTree, rec: Rec, secs: float) -> void:
	var pl: Node3D = m.get("player")
	var glue: Object = lv.get("_raid_glue")
	var mgr: Object = glue.get("raid") if glue != null else null
	if mgr == null:
		route.call("_emit", "r185.mobs", {"error": "没有搜打撤管理器"})
		return
	var home: Vector3 = lv.call("spawn_point")
	var best := Vector3.INF
	for c: Dictionary in ((mgr.get("geo") as Object).call("camp_points") as Array):
		var p: Vector3 = c["pos"]
		if p.distance_to(home) < best.distance_to(home) and p.distance_to(home) > 60.0:
			best = p
	_stand(m, lv, best + Vector3.UP * 0.1, 0.0)
	pl.call("set_weapon", "sword", false, true)
	await _wait(tree, 2.0)
	var region := int((mgr.get("geo") as Object).call("region_of", best))
	mgr.call("spawn_guards", best, region, 8, true, true)
	await _wait(tree, 2.0)
	var more := 6.0
	var rig: Node = m.get("cam")
	var kit: Variant = pl.get("kit")
	var t := 0.0
	var nx := 0.0
	var ns := 1.5
	var sk := 0
	var shot := _snap(route, "mobs", rec)
	var most := 0
	_go(rec)
	while t < secs:
		var near: Node3D = null
		var cnt := 0
		for mb: Variant in (mgr.get("_mobs") as Array):
			if is_instance_valid(mb) and float((mb as Object).get("hp")) > 0.0:
				var q := (mb as Node3D).global_position
				if q.distance_to(pl.global_position) < 30.0:
					cnt += 1
					if near == null or q.distance_squared_to(pl.global_position) < near.global_position.distance_squared_to(pl.global_position):
						near = mb
		most = maxi(most, cnt)
		if near != null:
			var d := near.global_position - pl.global_position
			rig.set("yaw", lerp_angle(float(rig.get("yaw")), atan2(-d.x, -d.z), 0.1))
			if d.length() > 4.0:
				Input.action_press("move_forward")
			else:
				Input.action_release("move_forward")
		if t > more and cnt < 4:      # 快打光了就补一批，整段都有怪打
			more = t + 6.0
			mgr.call("spawn_guards", pl.global_position, region, 6, false, true)
		if t > nx:
			nx = t + 0.32
			(pl.get("melee") as Object).call("press_attack")
		if t > ns and is_instance_valid(kit):
			ns = t + 1.6
			var cds: Variant = (kit as Object).get("cds")
			if cds is Array:
				(cds as Array).fill(0.0)
			(kit as Node).call("press", sk % 4)
			var kk := sk % 4
			tree.create_timer(0.25).timeout.connect(func() -> void:
				if is_instance_valid(kit):
					(kit as Node).call("release", kk))
			sk += 1
		await tree.process_frame
		t += tree.root.get_process_delta_time()
		await shot.tick(t)
	Input.action_release("move_forward")
	_done(route, rec, "mobs", {"mobs": most, "at": [roundi(best.x), roundi(best.z)]})
