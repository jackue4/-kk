extends RefCounted
## PF-184 Windows 原生客户端的界面流畅度走查，由 map_route.gd 的 `--mr-pf184ui[=prep,shop,…]` 在大厅调用（缺省全部），
## `--mr-pf184city[=phone,garage,bag,fajue]` 在涩谷里调用。每个界面走玩家真实入口（右上入口按钮的 hud._gate、手机的点按），
## 连开两遍：第 1 遍是开机后头一次，第 2 遍是再次打开。每遍都会切页签、翻内容，再关掉。
## 每一帧记下长度、当时处在哪一段、脚本和提交绘制各占多少，长帧能直接对到是哪一步卡的。
## 段：in 转场扫入 · cov 转场盖严（页在后面搭）· out 揭开 · page 揭开后头 1.2 秒 · act:<动作> · idle 停着不动 · close 关掉后 1 秒
## 测试存档，不碰正式存档。要带 --inherit-mats=9999（星钻数）才抽得了卡。--pf184-shot 第 2 遍存图。

const Same := preload("res://_tasks/perf/pf184_same.gd")
const HUB: Array[String] = ["prep", "shop", "draw", "codex", "fajue", "rank", "notice", "board", "phone", "garage"]
const CITY: Array[String] = ["phone", "garage", "bag", "fajue"]


## 每帧最先跑，把上一帧整帧的时间记到上一帧开始时的那一段上
class Rec extends Node:
	var stage := ""
	var on := false
	var say := OS.get_cmdline_user_args().has("--pf184-say")      # 长帧当场打一行，配 --verbose 看那时在读什么文件
	var rows: Array = []      # [从点下去起多少毫秒, 帧长, 段, 脚本, 提交绘制, 显卡]
	var t0 := 0
	var _prev := 0
	var _prev_stage := ""
	var _pre := 0
	var _post := 0
	# 长帧归因：这一帧里新编了几条管线、多了几个资源 / 节点、现算了几个距离场大字
	const PIPE := [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]
	var why: Array = []       # [从点下去起多少毫秒, 帧长, 段, 管线五样, 资源, 节点, 大字]，只记 ≥ 25 毫秒的
	var _m: Array = []
	var _glyphs := 0
	# --pf184-trace 配引擎的 --verbose：每帧末尾打一行，日志里夹在两行之间的「Loading resource」就是这一帧现读的
	var _trace: bool = OS.get_cmdline_user_args().has("--pf184-trace")

	# --pf184-prof 配引擎的 -d：整段每个脚本函数花了多少时间。量具自己会拖慢帧，只看谁占得多
	var _prof: bool = OS.get_cmdline_user_args().has("--pf184-prof") and EngineDebugger.is_active() and EngineDebugger.has_profiler("scripts")

	# --pf184-rprof 配 --remote-debug：逐帧的函数耗时发给 artifacts/pcwin-1226/rprof.py，不在游戏里打印，帧时基本不受拖累
	var _far_prof: bool = OS.get_cmdline_user_args().has("--pf184-rprof") and EngineDebugger.is_active()

	func _marks() -> Array:
		var out := []
		for id: int in PIPE:
			out.append(int(Performance.get_monitor(id as Performance.Monitor)))
		out.append(int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)))
		out.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		return out

	func _count_glyphs() -> int:
		var ts := TextServerManager.get_primary_interface()
		var seen := {}
		var n := 0
		var tw: Dictionary = (load("res://scripts/vivid/vk.gd") as GDScript).get("_msdf")
		for k: Variant in tw:
			for rid: RID in (tw[k] as Font).get_rids():
				if seen.has(rid) or not ts.font_is_multichannel_signed_distance_field(rid):
					continue
				seen[rid] = true
				for sz: Vector2i in ts.font_get_size_cache_list(rid):
					n += ts.font_get_glyph_list(rid, sz).size()
		return n

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -2000000
		_rid = get_viewport().get_viewport_rid()
		RenderingServer.frame_pre_draw.connect(_on_pre)
		RenderingServer.frame_post_draw.connect(_on_post)

	func _exit_tree() -> void:
		RenderingServer.frame_pre_draw.disconnect(_on_pre)
		RenderingServer.frame_post_draw.disconnect(_on_post)

	func _on_pre() -> void:
		_pre = Time.get_ticks_usec()

	func _on_post() -> void:
		_post = Time.get_ticks_usec()

	# 开了单独渲染线程时，主线程直接去读会等它画完，把帧拖长。改到渲染线程上读，晚一帧拿到
	var _rid: RID
	var _gpu := PackedFloat64Array([0.0])

	func _read() -> void:
		_gpu[0] = RenderingServer.viewport_get_measured_render_time_gpu(_rid)

	func _process(_dt: float) -> void:
		var now := Time.get_ticks_usec()
		RenderingServer.call_on_render_thread(_read)
		if on and _prev > 0:
			var script := float(_pre - _prev) / 1000.0 if _pre > _prev else 0.0
			var draw := float(_post - _pre) / 1000.0 if _post > _pre and _pre > _prev else 0.0
			rows.append([float(_prev - t0) / 1000.0, float(now - _prev) / 1000.0, _prev_stage, script, draw,
					_gpu[0]])
			var m := _marks()
			if _trace:
				print("PF184FR %d %.1f %.1f %s" % [roundi(float(_prev - t0) / 1000.0), float(now - _prev) / 1000.0, script, _prev_stage])
			if now - _prev >= 25000 and not _m.is_empty():
				var d := []
				for i in m.size():
					d.append(int(m[i]) - int(_m[i]))
				var g := _count_glyphs()
				why.append([roundi(float(_prev - t0) / 1000.0), roundi(float(now - _prev) / 1000.0), _prev_stage, d.slice(0, 5), d[5], d[6], g - _glyphs])
				if say:
					print("PF184LONG ", why[-1])
				_glyphs = g
				now = Time.get_ticks_usec()      # 数大字自己花的时间不算进下一帧
			_m = m
		_prev = now
		_prev_stage = stage

	func start(s: String) -> void:
		rows = []
		why = []
		_m = _marks()
		_glyphs = _count_glyphs()
		stage = s
		_prev_stage = s
		t0 = Time.get_ticks_usec()
		_prev = t0      # 点下去这一下的同步开销算进第一帧
		on = true
		if _far_prof:
			EngineDebugger.send_message("pf184:stage", [s])
			EngineDebugger.profiler_enable("servers", true, [128])
		if _prof:
			print("PF184PF 开始 ", s)
			EngineDebugger.profiler_enable("scripts", true)

	func stop() -> void:
		on = false
		if _far_prof:
			EngineDebugger.profiler_enable("servers", false)
		if _prof:
			EngineDebugger.profiler_enable("scripts", false)      # 引擎在这时候把整段每个函数的耗时打出来
			print("PF184PF 结束 ", stage, " 帧数 ", rows.size())


static func _list(prefix: String, all: Array[String]) -> Array[String]:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix + "="):
			var out: Array[String] = []
			out.assign(Array(a.trim_prefix(prefix + "=").split(",", false)))
			return out
	return all


static func run(route: Node, m: Node, tree: SceneTree) -> void:
	await _go(route, m, tree, _list("--mr-pf184ui", HUB), "ui.")


static func run_city(route: Node, m: Node, tree: SceneTree) -> void:
	await _go(route, m, tree, _list("--mr-pf184city", CITY), "city.ui.")


static func _go(route: Node, m: Node, tree: SceneTree, keys: Array[String], pre: String) -> void:
	var rec := Rec.new()
	tree.root.add_child(rec)
	(load("res://_tasks/perf/pf184_pipe.gd") as GDScript).call("attach", tree)
	var shot := OS.get_cmdline_user_args().has("--pf184-shot")
	for turn: int in ([1] if OS.get_cmdline_user_args().has("--pf184-once") else [1, 2]):
		for key: String in keys:
			await _wait(tree, 0.7)
			var info := {}
			match key:
				"idle":
					await _idle(rec, m, tree, info)
				"phone":
					await _phone(rec, m, tree, info)
				"garage":
					await _garage(rec, m, tree, info, route if shot and turn == 2 else null, pre)
				"bag", "fajue_key":
					await _by_key(rec, tree, KEY_B)
				"notice", "board":
					await _board(rec, m, tree, "notice" if key == "notice" else "rank")
				_:
					if pre == "city.ui.":
						await _by_key(rec, tree, KEY_L)
					else:
						await _page(rec, m, tree, key, info, route if shot and turn == 2 else null)
			rec.stop()
			var d := _report(rec.rows)
			d["why"] = rec.why
			d.merge(info)
			route.call("_emit", "%s%s%d" % [pre, key, turn], d)
	rec.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.get_cmdline_user_args().has("--pf184-chars"):
		_chars()


## 这一趟里每款字体现算了哪些距离场大字（`--pf184-chars`）：给提前备字的清单用。每款一行：PF184CH <字体> <字>
static func _chars() -> void:
	var vk: GDScript = load("res://scripts/vivid/vk.gd")
	var ui: GDScript = load("res://scripts/ui_style.gd")
	var name_of := {vk.get("_title"): "title", vk.get("_body"): "body", vk.get("_plain"): "plain", ui.get("_kai"): "kai", ui.get("_brush"): "brush", vk.get("_smiley"): "smiley"}
	var tw: Dictionary = vk.get("_msdf")
	for src: Variant in tw:
		var f := tw[src] as FontFile
		if f == null:
			print("PF184CH ", name_of.get(src, "?"), " 系统字体 ", tw[src])
			continue
		var have := {}
		for ci in f.get_cache_count():
			for sz: Vector2i in f.get_size_cache_list(ci):
				for g: int in f.get_glyph_list(ci, sz):
					have[g] = true
		var out := ""
		for ch: String in (f.get_supported_chars() if not have.is_empty() else ""):
			if ch.unicode_at(0) > 32 and have.has(f.get_glyph_index(int(vk.get("MSDF_SIZE")), ch.unicode_at(0), 0)):
				out += ch
		print("PF184CH ", name_of.get(src, str((src as Resource).resource_path)), " ", have.size(), " ", out)


# ---------- 右上入口的七个全屏页 ----------

static func _page(rec: Rec, m: Node, tree: SceneTree, key: String, info: Dictionary, shot: Node) -> void:
	var hud: Node = m.get("hud")
	var ui: Node = m.get("level_ui")
	var gate_s: GDScript = load("res://scripts/entry_gate.gd")
	rec.start("in")
	hud.call("_gate", key)
	var gate: Variant = gate_s.get("cur")
	if not is_instance_valid(gate):
		info["error"] = "没开成"
		return
	var veil: Variant = (gate as Node).get("_veil")
	var limit := Time.get_ticks_msec() + 25000
	while is_instance_valid(veil) and Time.get_ticks_msec() < limit:
		if not bool((veil as Node).call("covering")):
			rec.stage = "out"
		elif bool((veil as Node).call("is_covered")):
			rec.stage = "cov"
		await tree.process_frame
	info["enter_ms"] = roundi(float(Time.get_ticks_usec() - rec.t0) / 1000.0)
	var page: Node = _find_page(ui)
	if page == null:
		info["error"] = "页没搭出来"
		return
	rec.stage = "page"
	await _wait(tree, 1.2)
	if key == "fajue" and not Same.dir_of().is_empty():
		var same := Same.new()
		same.dir = Same.dir_of()
		await same.fajue(tree, page as Control)
	else:
		await _acts(rec, tree, key, page)
	rec.stage = "idle"
	await _wait(tree, 1.0)
	if shot != null:
		rec.stop()
		await shot.call("_shot", "pf184_" + key)
		rec.on = true
		rec._prev = 0
		await tree.process_frame
	rec.stage = "close"
	page.call("_close" if page.has_method("_close") else "close")
	limit = Time.get_ticks_msec() + 4000
	while is_instance_valid(page) and Time.get_ticks_msec() < limit:
		await tree.process_frame
	await _wait(tree, 1.0)


static func _find_page(ui: Node) -> Node:
	var found: Node = null
	for c: Node in ui.get_children():
		if c.has_signal("closed") and c.has_method("close") and not c.is_queued_for_deletion():
			found = c
	return found


static func _do(rec: Rec, tree: SceneTree, label: String, fn: Callable, secs: float) -> void:
	rec.stage = "act:" + label
	fn.call()
	await _wait(tree, secs)


## 每个页里玩家常点的几下
static func _acts(rec: Rec, tree: SceneTree, key: String, shell: Node) -> void:
	var page: Variant = shell.get("page")
	match key:
		"prep":
			for to: String in ["gear", "stash", "hub", "arms", "grow"]:
				await _do(rec, tree, to, shell.call.bind("go", to), 1.0)
		"shop":
			for c: String in ["gear", "order", "blade", "tool"]:
				await _do(rec, tree, "换一格", ((shell.call("pane") as Object).call).bind("tap", "cat:" + c, Vector2.ZERO), 0.9)
		"draw":
			await _do(rec, tree, "单抽", (page as Node).call.bind("go", 1), 5.0)
			await _do(rec, tree, "跳过", (page as Node).call.bind("skip_all"), 1.6)
			await _do(rec, tree, "十连", (page as Node).call.bind("go", 10), 7.0)
			await _do(rec, tree, "跳过", (page as Node).call.bind("skip_all"), 2.0)
			for arg: String in OS.get_cmdline_user_args():
				if arg.begins_with("--pf184-ten="):      # 十张卡摊开那一下存一张
					rec.stop()
					tree.root.get_texture().get_image().save_png(arg.trim_prefix("--pf184-ten="))
					rec.on = true
					rec._prev = 0
					await tree.process_frame
			await _do(rec, tree, "回待机", (page as Node).call.bind("on_back"), 1.0)
		"codex":
			for i: int in 3:
				await _do(rec, tree, "翻页", (page as Node).call.bind("go", 1), 0.9)
			await _do(rec, tree, "跳品阶", (page as Node).call.bind("_jump_tier", 3), 1.4)
			await _do(rec, tree, "跳品阶", (page as Node).call.bind("_jump_tier", 0), 1.4)
			await _do(rec, tree, "看一枚", (page as Node).call.bind("_open_inspect", str(shell.get("sel_id"))), 1.4)
			await _do(rec, tree, "放回去", (page as Node).call.bind("_close_inspect"), 1.0)
		"fajue":
			var arts: Array = shell.call("_left_entries")
			for i: int in mini(3, arts.size()):
				await _do(rec, tree, "换神通", _fajue_pick.bind(shell, i), 1.6)
			await _do(rec, tree, "翻名册", shell.call.bind("_page_roster", 1), 0.6)
			await _do(rec, tree, "放一轮", func() -> void: pass, 3.0)


static func _fajue_pick(shell: Node, i: int) -> void:
	shell.call("_tap_roster", (shell.call("_preset_rect", i) as Rect2).get_center())


# ---------- 公告 / 排行 ----------

static func _board(rec: Rec, m: Node, tree: SceneTree, kind: String) -> void:
	var hub: Node = m.get("hub")
	rec.start("page")
	hub.call("open_page", kind)
	await _wait(tree, 1.6)
	rec.stage = "close"
	var page: Variant = hub.get("page")
	if is_instance_valid(page):
		(page as Node).call("close")
	await _wait(tree, 0.8)


# ---------- 大厅里站着不动：后台备料（pc_keep.gd）拖不拖主线程 ----------

## 站 `--pf184-idle=` 秒（缺省 26）。段名写成这一帧里备了什么：sh 着色器、mat 材质、ink 大字、file 文件，没有就是 -
static func _idle(rec: Rec, m: Node, tree: SceneTree, info: Dictionary) -> void:
	var secs := 26.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf184-idle="):
			secs = float(a.trim_prefix("--pf184-idle="))
	rec.start("-")
	var was := [0, 0, 0, 0]
	var slow: Array = []      # 慢帧里读进来了哪几个文件（多带一个：卡住的那个往往下一帧才算读完）
	var prev := Time.get_ticks_usec()
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		var k: Node = m.get_node_or_null(^"PcKeep")
		var what := ""
		if k != null:
			var now := [int(k.get("_shader_n")), int(k.get("_mat_n")), int(k.get("_ink_n")), (k.get("_keep") as Array).size()]
			for i: int in 4:
				if now[i] != was[i]:
					what += str(["sh ", "mat ", "ink ", "file "][i])
			var ms := float(Time.get_ticks_usec() - prev) * 0.001
			prev = Time.get_ticks_usec()
			if ms > 22.0:
				slow.append([roundi(ms), what, was[3], now[3], roundi(float(Time.get_ticks_msec()) * 0.001)])
			was = now
		rec.stage = what if what != "" else "-"
		await tree.process_frame
	info["when"] = Time.get_ticks_msec()
	var kk: Node = m.get_node_or_null(^"PcKeep")
	if kk != null:
		var keep: Array = kk.get("_keep")
		for one: Array in slow:
			var names: Array = []
			for i: int in range(int(one[2]), mini(int(one[3]) + 1, keep.size())):
				names.append((keep[i] as Resource).resource_path.trim_prefix("res://") if (keep[i] as Resource).resource_path != "" else str(keep[i]))
			print("PF184IDLE ", one[0], " ms 第 ", one[4], " 秒 [", one[1], "] ", names)


# ---------- 手机和车库 ----------

static func _phone(rec: Rec, m: Node, tree: SceneTree, info: Dictionary) -> void:
	var ph: Node = m.get_node_or_null("Phone")
	if ph == null or not bool(ph.call("_can_open")):
		info["error"] = "手机打不开"
		return
	rec.start("page")
	ph.call("open_phone")
	await _wait(tree, 1.6)
	var panel: Node = ph.get("phone")
	await _do(rec, tree, "设置", panel.call.bind("tap", "app_quality"), 0.8)
	await _do(rec, tree, "返回", panel.call.bind("tap", "q_back"), 0.6)
	rec.stage = "close"
	ph.call("close_phone")
	await _wait(tree, 0.9)


static func _garage(rec: Rec, m: Node, tree: SceneTree, info: Dictionary, shot: Node, pre: String) -> void:
	var ph: Node = m.get_node_or_null("Phone")
	if ph == null or str(ph.call("garage_block")) != "" or not bool(ph.call("_can_open")):
		info["error"] = "车库打不开"
		return
	ph.call("open_phone")
	await _wait(tree, 1.4)
	rec.start("in")
	(ph.get("phone") as Node).call("tap", "app_car")
	var limit := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < limit:
		var g: Variant = ph.get("garage")
		if is_instance_valid(g):
			if bool((g as Node).get("built")):
				rec.stage = "out"
				if not bool(ph.get("_busy")):
					break
			elif bool((g as Node3D).visible if g is Node3D else (g as Node).get("visible")):
				rec.stage = "cov"
		await tree.process_frame
	info["enter_ms"] = roundi(float(Time.get_ticks_usec() - rec.t0) / 1000.0)
	var gar: Variant = ph.get("garage")
	if not is_instance_valid(gar):
		info["error"] = "车库没搭出来"
		return
	rec.stage = "page"
	await _wait(tree, 1.2)
	if not Same.dir_of().is_empty():
		var same := Same.new()
		same.dir = Same.dir_of()
		await same.garage(tree, gar as Node)
	var ids: Array = (gar as Node).get("ids")
	info["cars"] = ids.size()
	for i: int in mini(4, ids.size() - 1):
		await _do(rec, tree, "换车", (gar as Node).call.bind("select", i + 1), 0.8)
	await _do(rec, tree, "换涂装", (gar as Node).call.bind("set_skin", 1), 0.6)
	rec.stage = "idle"
	await _wait(tree, 1.0)
	if shot != null:
		rec.stop()
		await shot.call("_shot", "pf184_%sgarage" % pre.replace(".", "_"))
		rec.on = true
		rec._prev = 0
		await tree.process_frame
	rec.stage = "close"
	(gar as Node).call("back", false)
	limit = Time.get_ticks_msec() + 8000
	while (is_instance_valid(ph.get("garage")) or bool(ph.get("_busy"))) and Time.get_ticks_msec() < limit:
		await tree.process_frame
		# 盖布盖满时才换回外面的画面，那一帧要把城重新画一遍，玩家看到的只有盖布
		var hid := false
		for c: Node in ph.get_children():
			hid = hid or (str(c.get("mode")) == "swipe" and bool(c.get("_cov_done")) and float(c.get("_tail_t")) < 0.0)
		if hid:
			rec._prev_stage = "cov"
		rec.stage = "cov" if hid else "close"
	await _wait(tree, 1.0)


# ---------- 局内按键开的（背包 B、法诀 L） ----------

static func _by_key(rec: Rec, tree: SceneTree, key: Key) -> void:
	rec.start("page")
	_tap(tree, key)
	await _wait(tree, 2.0)
	rec.stage = "close"
	_tap(tree, key)
	await _wait(tree, 1.0)


static func _tap(tree: SceneTree, key: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = down
		tree.root.push_input(e, true)


# ---------- 汇总 ----------

static func _wait(tree: SceneTree, secs: float) -> void:
	var end := Time.get_ticks_usec() + int(secs * 1000000.0)
	while Time.get_ticks_usec() < end:
		await tree.process_frame


static func _one(v: PackedFloat64Array) -> Dictionary:
	var s := v.duplicate()
	s.sort()
	var n := s.size()
	var sum := 0.0
	var late := 0
	for x: float in s:
		sum += x
		if x > 33.4:
			late += 1
	return {"n": n, "avg": snappedf(sum / n, 0.1), "p50": snappedf(s[int((n - 1) * 0.5)], 0.1), "p95": snappedf(s[int((n - 1) * 0.95)], 0.1),
			"p99": snappedf(s[int((n - 1) * 0.99)], 0.1), "max": snappedf(s[n - 1], 0.1), "over33": late}


## 总的、分段的，再加最慢的 10 帧：[段, 点下去后多少毫秒, 帧长, 脚本, 提交绘制]
static func _report(rows: Array) -> Dictionary:
	if rows.is_empty():
		return {"n": 0}
	var all := PackedFloat64Array()
	var shown := PackedFloat64Array()      # 盖严那段看不见页面，另算
	var by := {}
	var gpu := {}
	for r: Array in rows:
		all.append(r[1])
		if r[2] != "cov":
			shown.append(r[1])
		if not by.has(r[2]):
			by[r[2]] = []
			gpu[r[2]] = []
		(by[r[2]] as Array).append(r[1])      # 打包数组转型会复制一份，加不进去，这里用普通数组
		(gpu[r[2]] as Array).append(r[5])
	var parts := {}
	for k: String in by:
		var a := PackedFloat64Array(by[k])
		var g: Array = gpu[k]
		parts[k] = _one(a)
		g.sort()
		parts[k]["gpu"] = snappedf(g[int((g.size() - 1) * 0.5)], 0.1)
	var top := rows.duplicate()
	top.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
	var worst: Array = []
	for r: Array in top.slice(0, 10):
		worst.append([r[2], roundi(r[0]), snappedf(r[1], 0.1), snappedf(r[3], 0.1), snappedf(r[4], 0.1)])
	return {"all": _one(all), "shown": _one(shown) if not shown.is_empty() else {}, "parts": parts, "worst": worst}
