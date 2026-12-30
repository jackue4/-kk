extends SceneTree
## PF-89 涩谷进图 / 元气弹内存归因探针（窗口跑，不能 headless：显存读数在 headless 下是 0）。
## 用桌面 --web-tier 代替网页：静态内存（引擎自己记的分配量）和网页 wasm 堆的口径接近。网页 wasm 堆只涨不缩、
## 按「装不下就扩 20%」长，所以要看两样：**峰值**（OS.get_static_memory_peak_usage，进程内单调，相当于堆要长到多大）
## 和**常驻**（OS.get_static_memory_usage，决定后面元气弹还剩多少余量不用扩堆）。
##
## 用法（在 游戏源码/ 下；改前 / 改后各起一个进程）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf89_city_mem.gd -- --web-tier
##   godot ...同上... -- --web-tier --pf89-baseline           # 关掉 PF-89 全部改动（游戏侧读这个开关）
##   单项对照：--pf89-baseline-gmap / -ground / -props / -mirror / -trim
##   PF-89b 单独对照加 --pf89b-baseline，保留 PF-89 的释放阶段，才能量出光是少解析摆点的差别。
## 可选：--pf89-casts=5（元气弹次数，0 = 不放）· --pf89-rounds=1（进出涩谷几轮，第 1 轮放元气弹，最后一轮做实测分项）
##       · --pf89-boss（Boss 照常开打；默认关掉自动开打，免得被打断施放）· --pf89-no-measure（不做末尾的分项实测）
## 流程：
##   A 主城静置 → E 进涩谷（每帧采静态内存，按 city_level.load_timings 的加载分段打 PF89 STAGE）→ B0 进图完成 → B1 静置 6 s
##   → PART 分项（只读大小，不分配）→ Y 元气弹 ×N（每发：出手前 / 期间逐帧最大 / 稳定后，PF89 YQD）→ PART 分项（元气弹后）
##   → M 分项实测（最后一轮、仍在涩谷：在旁边临时重做一遍，量静态内存差；会推高峰值，所以放在峰值读完之后）
##   → R 回主城静置。末行 PF89 RESULT。
## 读数行：PF89 READ / STAGE / PART / YQD / MEASURE / RESULT。MB = 2^20 字节。PART 里标 est 的是按元素个数 × 字节数估算。
## 自检代码只放 _tasks/，不进导出包。

const MAIN_SCENE := "res://scenes/main.tscn"
const SKILL := "res://_tasks/test_skill/yqd_city_skill.gd"
const MB := 1048576.0
const WATCHDOG_S := 1500.0

var _args := OS.get_cmdline_user_args()
var m: Node = null
var _notes: PackedStringArray = []
var _done_flag := false
var _frame_max := 0.0           # 采样窗口里逐帧静态内存最大值（MB）
# 摆点在 B1 前就会释放，另记解析结束时仍持有摆点的内存。
var _meta_static := -1.0


func _initialize() -> void:
	_run.call_deferred()


func _arg(prefix: String, def: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _static_mb() -> float:
	return float(OS.get_static_memory_usage()) / MB


func _peak_mb() -> float:
	return float(OS.get_static_memory_peak_usage()) / MB


func _run() -> void:
	create_timer(WATCHDOG_S, true, false, true).timeout.connect(func() -> void: _done("reason=watchdog"))
	if DisplayServer.get_name() == "headless":
		_done("reason=headless（要窗口跑）")
		return
	if change_scene_to_file(MAIN_SCENE) != OK:
		_done("reason=scene")
		return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 300_000:
		await process_frame
		m = current_scene
		if m == null or not is_instance_valid(m) or m.get("hub") == null:
			continue
		var fade: Variant = (m.get("level_ui") as Node).get("_fade") if m.get("level_ui") != null else null
		var player: Node = m.get("player")
		if not bool(m.get("_switching")) and m.get("level") == null and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT \
				and fade is ColorRect and (fade as ColorRect).color.a < 0.02:
			break
	if m == null or m.get("hub") == null:
		_done("reason=no_hub")
		return
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var base := _args.has("--pf89-baseline")
	var base_props := _args.has("--pf89b-baseline")
	var items := PackedStringArray()
	for a: String in _args:
		if a.begins_with("--pf89-baseline-"):
			items.append(a.substr(16))
	# 分开标记两个基线，免得把 PF-89 的多项收益算进摆点解析。
	print("PF89 SETUP mode=%s items_off=%s renderer=%s web_tier=%s boot_s=%.1f peak_supported=%s pf89b_baseline=%s" % [
		"baseline" if base else "new", ",".join(items) if not items.is_empty() else "-", RenderingServer.get_current_rendering_method(),
		str(_args.has("--web-tier")), float(Time.get_ticks_msec() - t0) / 1000.0, str(OS.get_static_memory_peak_usage() > 0), str(base_props)])
	_to_spawn()
	await _settle(4.0)
	var a := _read("A 主城静置")
	var rounds := maxi(1, int(_arg("--pf89-rounds=", "1")))
	var backs: Array[Dictionary] = []
	var res := {}
	for r in rounds:
		var first := r == 0
		var last := r == rounds - 1
		# ---- E 进涩谷 ----
		var e0 := _read("E%d 进图前" % (r + 1))
		var lv := await _enter_city(r + 1)
		if lv == null:
			_done("reason=city_timeout round=%d" % (r + 1))
			return
		var b0 := _read("B0-%d 进图完成" % (r + 1))
		b0["frame_max"] = _frame_max
		await _settle(6.0)
		var b1 := _read("B1-%d 进图后静置" % (r + 1))
		var parts := _parts(lv, "B1-%d" % (r + 1))
		if first:
			res["load_peak_rise"] = float(b0["peak"]) - float(e0["peak"])
			res["load_frame_max"] = _frame_max
			res["meta_static"] = _meta_static
			res["load_peak"] = float(b0["peak"])
			res["resident"] = float(b1["static"])
			res["resident_rise"] = float(b1["static"]) - float(a["static"])
			res["e0_static"] = float(e0["static"])
			res["parts_b1"] = parts
		# ---- Y 元气弹 ----
		var casts := int(_arg("--pf89-casts=", "5")) if first else 0
		if casts > 0:
			var y := await _yqd_series(lv, casts)
			for k: String in y:
				res[k] = y[k]
			await _settle(8.0)
			var y1 := _read("Y 元气弹后静置")
			res["yqd_resident"] = float(y1["static"])
			res["yqd_peak"] = float(y1["peak"])
			var parts_y := _parts(lv, "Y")
			var keys := ["grid_mb", "meta_props_rows", "dk_shown", "dk_quads", "props_mm_mb"]
			var diff := PackedStringArray()
			for k: String in keys:
				diff.append("%s=%+.2f" % [k, float(parts_y.get(k, 0.0)) - float(parts.get(k, 0.0))])
			print("PF89 PARTDIFF 元气弹前后 %s" % " ".join(diff))
		# ---- M 分项实测（最后一轮）----
		if last and not _args.has("--pf89-no-measure"):
			await _measure(lv)
		# ---- R 回主城 ----
		await m.call("_return_to_hall")
		_to_spawn()
		await _settle(4.0)
		backs.append(_read("R%d 回主城静置" % (r + 1)))
	var back: Dictionary = backs[0]
	var b1_parts: Dictionary = res.get("parts_b1", {})
	_done("mode=%s hub_static=%.1f hub_peak=%.1f load_peak=%.1f load_peak_rise=%+.1f load_frame_max=%.1f resident=%.1f resident_rise=%+.1f yqd_frame_max=%.1f yqd_peak=%.1f yqd_peak_rise=%+.1f yqd_resident=%.1f yqd_resident_rise=%+.1f yqd1_peak_rise=%+.1f yqd1_frame_rise=%+.1f back_static=%.1f back_drift=%s pf89b_baseline=%s pf89b_meta=%s pf89b_skipped_rows=%d pf89b_meta_static=%.1f pf89b_baked_paint=%s pf89b_cars=%d pf89b_car_hash=%d meta_props_rows=%d %s" % [
		"baseline" if base else ("new" if items.is_empty() else "partial"), float(a["static"]), float(a["peak"]),
		float(res.get("load_peak", -1.0)), float(res.get("load_peak_rise", 0.0)), float(res.get("load_frame_max", -1.0)),
		float(res.get("resident", -1.0)), float(res.get("resident_rise", 0.0)), float(res.get("yqd_frame_max", -1.0)),
		float(res.get("yqd_peak", -1.0)), float(res.get("yqd_peak", 0.0)) - float(res.get("load_peak", 0.0)),
		float(res.get("yqd_resident", -1.0)), float(res.get("yqd_resident", 0.0)) - float(res.get("resident", 0.0)),
		float(res.get("yqd1_peak_rise", 0.0)), float(res.get("yqd1_frame_rise", 0.0)),
		float(back["static"]), _drift(backs), str(base_props),
		b1_parts.get("pf89b_meta", "-"), b1_parts.get("pf89b_skipped_rows", -1), res.get("meta_static", -1.0),
		str(b1_parts.get("pf89b_baked_paint", false)), b1_parts.get("pf89b_cars", -1),
		b1_parts.get("pf89b_car_hash", 0), b1_parts.get("meta_props_rows", -1), " ".join(_notes)])


# ---------------------------------------------------------------- 进图

func _enter_city(round_i: int) -> Node:
	(m.get("level_ui") as Node).set("mode", "solo")
	var seen := {}
	var last_peak := _peak_mb()
	var stage_max := _static_mb()
	_frame_max = _static_mb()
	_meta_static = -1.0
	var td := Time.get_ticks_msec()
	m.call("_enter_level", "city")
	var lv: Node = null
	while Time.get_ticks_msec() - td < 300_000:
		await process_frame
		var s := _static_mb()
		_frame_max = maxf(_frame_max, s)
		stage_max = maxf(stage_max, s)
		var cand: Variant = m.get("level")
		if cand != null and is_instance_valid(cand):
			lv = cand as Node
			var lt: Variant = lv.get("load_timings")
			if lt != null:
				var sections: Dictionary = (lt as Object).get("sections")
				for key: String in sections:
					if seen.has(key):
						continue
					seen[key] = true
					# 取解析后第一帧读数，以免把后面的栅格和摆点释放算进来。
					if key == "解析元数据":
						_meta_static = s
					var pk := _peak_mb()
					# 分段第一次出现时的读数：本段结束时的静态内存、上一段以来逐帧最大、峰值抬了多少（抬了 = 这段把全进程峰值推高了）
					print("PF89 STAGE r%d %-14s static %7.1f | frame_max %7.1f | peak %7.1f (%+.1f) | t=%.1fs" % [
						round_i, key, s, stage_max, pk, pk - last_peak, float(Time.get_ticks_msec() - td) / 1000.0])
					last_peak = pk
					stage_max = s
			if not bool(m.get("_switching")) and bool(lv.get("_load_ready")):
				break
	if lv == null or not bool(lv.get("_load_ready")):
		return null
	_notes.append("r%d_enter_s=%.1f" % [round_i, float(Time.get_ticks_msec() - td) / 1000.0])
	# Boss 默认不自动开打（它会打断施放、拉镜头）；它的模型和预热在进图时已经做了，读数里照样算
	var boss := lv.get_node_or_null("CityBoss")
	if boss != null and not _args.has("--pf89-boss"):
		boss.set("auto", false)
	var player: Node3D = m.get("player")
	if player != null and lv.has_method("spawn_point"):
		player.global_position = lv.call("spawn_point")
		player.set("velocity", Vector3.ZERO)
	return lv


# ---------------------------------------------------------------- 元气弹

func _yqd_series(lv: Node, casts: int) -> Dictionary:
	var out := {}
	var world: Node = lv.get("world")
	var skill: Node = (load(SKILL) as GDScript).call("create", lv, {})
	await _settle(0.5)
	var targets := _pick_targets(lv, casts)
	if targets.size() < casts:
		_notes.append("yqd_targets=%d" % targets.size())
	var before := _read("Y0 元气弹前")
	var series_max := float(before["static"])
	for i in targets.size():
		var tgt: Vector3 = targets[i]
		var tw := Time.get_ticks_msec()
		while str(skill.call("blocked_reason")) != "" and Time.get_ticks_msec() - tw < 10_000:
			await process_frame
		var r0 := _row()
		skill.set("aim_target", tgt)
		if not bool(skill.call("press")):
			print("PF89 NOTE 第 %d 发按不下去：%s" % [i + 1, str(skill.get("last_blocked"))])
			continue
		_frame_max = float(r0["static"])
		var charge := float((skill.get("params") as Dictionary).get("charge_time", 3.0))
		var tc := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tc < int(charge * 1000.0) + 200:
			await process_frame
			_frame_max = maxf(_frame_max, _static_mb())
		skill.call("release")
		var ts := Time.get_ticks_msec()
		var settled := false
		while Time.get_ticks_msec() - ts < 90_000:
			await process_frame
			_frame_max = maxf(_frame_max, _static_mb())
			if bool(skill.call("busy")):
				continue
			# 只读取排空条件，避免在采样中首次载入整套压测依赖。
			if bool((load("res://_tasks/perf/pf117b_idle.gd") as GDScript).call("idle", lv)):
				settled = true
				break
		var settle_s := float(Time.get_ticks_msec() - ts) / 1000.0
		await _settle(3.0)
		var r1 := _row()
		_frame_max = maxf(_frame_max, float(r1["static"]))
		series_max = maxf(series_max, _frame_max)
		var rep: Dictionary = {}
		var blaster := lv.get_node_or_null("YqdCityBlast")
		if blaster != null:
			rep = blaster.get("report")
		print("PF89 YQD %d at=(%.0f,%.0f,%.0f) settled=%s settle_s=%.1f static %7.1f → %7.1f (%+.1f) | frame_max %7.1f (%+.1f) | peak %7.1f → %7.1f (%+.1f) | r=%.1f inside=%d edge=%d carved=%d collapses=%d" % [
			i + 1, tgt.x, tgt.y, tgt.z, str(settled), settle_s, float(r0["static"]), float(r1["static"]), float(r1["static"]) - float(r0["static"]),
			_frame_max, _frame_max - float(r0["static"]), float(r0["peak"]), float(r1["peak"]), float(r1["peak"]) - float(r0["peak"]),
			float(rep.get("end_radius", 0.0)), int(rep.get("vol_inside", 0)), int(rep.get("vol_edge", 0)), int(rep.get("vol_carved", 0)),
			int(rep.get("collapses", 0))])
		if i == 0:
			out["yqd1_peak_rise"] = float(r1["peak"]) - float(r0["peak"])
			out["yqd1_frame_rise"] = _frame_max - float(r0["static"])
	out["yqd_frame_max"] = series_max
	skill.queue_free()
	return out


## 选可拆的大楼：离出生点 50～200 米、彼此相距 ≥ 70 米，按占地从大到小；瞄楼中心的地面（目标点模式：飞过去沿途挖穿，到点爆炸）
func _pick_targets(lv: Node, count: int) -> Array[Vector3]:
	var d: Object = lv.get("data")
	var player: Node3D = m.get("player")
	var p0 := player.global_position
	var half: int = d.get("half")
	var cnt: int = d.get("count")
	var box: PackedInt32Array = d.get("b_box")
	var area: PackedInt32Array = d.get("b_area")
	var cands: Array = []
	for b in range(1, cnt):
		if not bool(d.call("is_core", b)):
			continue
		var c := Vector3(float(box[b * 4] + box[b * 4 + 2]) * 0.5 + 0.5 - half, 0.0, float(box[b * 4 + 1] + box[b * 4 + 3]) * 0.5 + 0.5 - half)
		c = d.call("near", c, p0)
		var dist := Vector2(c.x - p0.x, c.z - p0.z).length()
		if dist < 50.0 or dist > 200.0:
			continue
		cands.append([area[b], c])
	cands.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	var picks: Array[Vector3] = []
	for e: Array in cands:
		if picks.size() >= count:
			break
		var c: Vector3 = e[1]
		var ok := true
		for q: Vector3 in picks:
			if Vector2(q.x - c.x, q.z - c.z).length() < 70.0:
				ok = false
				break
		if ok:
			c.y = float(d.call("height", c.x, c.z))
			picks.append(c)
	return picks


# ---------------------------------------------------------------- 分项（只读大小，不分配）

func _parts(lv: Node, tag: String) -> Dictionary:
	var d: Object = lv.get("data")
	var w: Node = lv.get("world")
	var p := {}
	var terr: PackedByteArray = d.get("terr")
	var bid: PackedByteArray = d.get("bid")
	var ground: PackedByteArray = d.get("ground")
	p["grid_mb"] = float(terr.size() + bid.size() + ground.size()) / MB
	p["ground_stride"] = int(d.get("ground_stride")) if d.get("ground_stride") != null else 4
	# meta.json 的摆点表：还在的行数（放掉以后只剩 elevated）
	var rows := 0
	var pr: Dictionary = d.call("props")
	for kind: String in pr:
		if pr[kind] is Array:
			rows += (pr[kind] as Array).size()
	p["meta_props_rows"] = rows
	# 加载时省掉的行与 PF-89 释放后还在的行分开记，另记路面漆路径和车辆状态以便核对回归。
	var props_node: Node = w.get("props")
	var cars: Array = props_node.get("_car_st")
	p["pf89b_meta"] = "compact" if bool(d.get("pf89b_compact_meta")) else "full"
	p["pf89b_skipped_rows"] = int(d.get("pf89b_skipped_rows"))
	p["pf89b_baked_paint"] = bool(props_node.get("road_paint"))
	p["pf89b_cars"] = cars.size()
	p["pf89b_car_hash"] = cars.hash()
	print("PF89B META %s source=%s skipped_rows=%d resident_rows=%d baked_paint=%s cars=%d car_hash=%d" % [
		tag, p["pf89b_meta"], p["pf89b_skipped_rows"], rows, str(p["pf89b_baked_paint"]), p["pf89b_cars"], p["pf89b_car_hash"]])
	var tiles_b := 0
	for t: Dictionary in d.get("tiles"):
		tiles_b += (t["pos"] as PackedVector3Array).size() * 24 + (t["uv2"] as PackedVector2Array).size() * 8 + (t["pieces"] as PackedInt32Array).size() * 4
	p["tiles_mb"] = float(tiles_b) / MB
	# PF-100：瓦砾表稀疏格 = 块池 + 块表；旧写法（--pf100-baseline 或改前源码）只有整张表。按元素个数 × 4 字节估
	var rb_b := (w.get("_rubble") as PackedFloat32Array).size() * 4
	var rb_pool: Variant = w.get("_rb_pool")
	var rb_idx: Variant = w.get("_rb_idx")
	if rb_pool is PackedFloat32Array and rb_idx is PackedInt32Array:
		rb_b += (rb_pool as PackedFloat32Array).size() * 4 + (rb_idx as PackedInt32Array).size() * 4
		p["rubble_blocks"] = (rb_pool as PackedFloat32Array).size() / 1024
	else:
		p["rubble_blocks"] = -1
	p["rubble_mb"] = float(rb_b) / MB
	print("PF100 RUBBLE %s sparse=%s blocks=%d est_mb=%.3f" % [tag, str(w.get("_rb_sparse")), int(p["rubble_blocks"]), p["rubble_mb"]])
	# 2026-12-12 删涩谷老体素破坏：原来的体素表 / 细网格 / 退化网格 / 倒楼体几项随老系统删掉，改记 DK 已显示的块和四边形数
	var dk: Node = lv.get("dk")
	p["dk_shown"] = (dk.get("shown") as Dictionary).size() if dk != null else 0
	p["dk_quads"] = int(((dk.get("render") as Node).get("stats") as Dictionary).get("quads", 0)) if dk != null else 0
	# 道具 MultiMesh：兼容渲染器改过实例的 MultiMesh 在 CPU 留一份 data_cache（按 实例 × 每实例浮点数 × 4 字节估）
	var mms := {}
	_collect_mm(props_node, mms)
	var mm_b := 0
	var inst := 0
	for mm: MultiMesh in mms.values():
		var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
		mm_b += mm.instance_count * stride * 4
		inst += mm.instance_count
	p["props_mm_mb"] = float(mm_b) / MB
	p["props_instances"] = inst
	p["tex_mb"] = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB
	p["buf_mb"] = Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB
	p["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	p["objs"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("PF89 PART %-6s grid %.1f MB (ground 每像素 %d 字节) | meta 摆点表 %d 行 | 楼格数组 %.2f MB est | 瓦砾表 %.2f MB | DK 显示块 %d、四边形 %d | 道具 MultiMesh CPU %.2f MB est（%d 实例）| 显存 贴图 %.1f 缓冲 %.1f | 节点 %d 对象 %d" % [
		tag, p["grid_mb"], p["ground_stride"], rows, p["tiles_mb"], p["rubble_mb"], p["dk_shown"], p["dk_quads"],
		p["props_mm_mb"], inst, p["tex_mb"], p["buf_mb"], p["nodes"], p["objs"]])
	return p


func _collect_mm(n: Node, out: Dictionary) -> void:
	if n == null:
		return
	if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
		var mm := (n as MultiMeshInstance3D).multimesh
		out[mm.get_instance_id()] = mm
	for c: Node in n.get_children():
		_collect_mm(c, out)


# ---------------------------------------------------------------- 分项实测（会推高峰值，放最后）

func _measure(lv: Node) -> void:
	var d: Object = lv.get("data")
	var w: Node = lv.get("world")
	var dir := str(d.get("package_dir"))
	# 1) meta.json：读成字符串（Godot String 按 UTF-32 存）、解析成字典、其中摆点表
	var s0 := _static_mb()
	var text := FileAccess.get_file_as_string(dir + "meta.json")
	var s1 := _static_mb()
	var parsed: Variant = JSON.parse_string(text)
	var s2 := _static_mb()
	text = ""
	var s3 := _static_mb()
	var pr: Variant = (parsed as Dictionary).get("props") if parsed is Dictionary else null
	parsed = null
	var s4 := _static_mb()
	pr = null
	var s5 := _static_mb()
	print("PF89 MEASURE meta.json 字符串 %.2f MB | 解析峰值（字符串 + 字典）%.2f MB | 字典 %.2f MB | 其中摆点表 %.2f MB" % [
		s1 - s0, s2 - s0, s3 - s0, s4 - s5])
	_notes.append("m_meta_str=%.2f m_meta_dict=%.2f m_meta_props=%.2f" % [s1 - s0, s3 - s0, s4 - s5])
	# 2) 镜像地面合批的中间数据：照旧路径 4 个 SurfaceTool 一起装满 vs 新路径一次一个（用现成的 8 米地面格重做一遍，不提交）
	var gt: Array = [[], [], [], []]
	for ch: Node in w.get_children():
		var mi := ch as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var nm := String(mi.name)
		if nm.begins_with("G") and nm.ends_with("_8"):
			(gt[int(w.call("_quad_of", mi.position.x, mi.position.z))] as Array).append(mi)
	var a0 := _static_mb()
	var sts: Array = []
	for q in 4:
		var st := SurfaceTool.new()
		for mi: MeshInstance3D in gt[q]:
			st.append_from(mi.mesh, 0, Transform3D(Basis(), mi.position))
		sts.append(st)
	var a1 := _static_mb()
	sts.clear()
	var one_max := 0.0
	for q in 4:
		var b0 := _static_mb()
		var st := SurfaceTool.new()
		for mi: MeshInstance3D in gt[q]:
			st.append_from(mi.mesh, 0, Transform3D(Basis(), mi.position))
		one_max = maxf(one_max, _static_mb() - b0)
		st = null
	# 楼体四象限数组一起拼 vs 一次一个象限
	var c0 := _static_mb()
	var all_b: Array = []
	for q in 4:
		all_b.append([PackedVector3Array(), PackedVector3Array(), PackedVector2Array()])
	for t: Dictionary in d.get("tiles"):
		var pos: PackedVector3Array = t["pos"]
		if pos.is_empty():
			continue
		var acc: Array = all_b[int(w.call("_quad_of", pos[0].x, pos[0].z))]
		(acc[0] as PackedVector3Array).append_array(pos)
		(acc[1] as PackedVector3Array).append_array(t["nrm"])
		(acc[2] as PackedVector2Array).append_array(t["uv2"])
	var c1 := _static_mb()
	all_b.clear()
	print("PF89 MEASURE 镜像地面中间数据：4 个 SurfaceTool 同时 %.2f MB · 一次一个最多 %.2f MB | 楼体四象限数组同时 %.2f MB（%d 地面格）" % [
		a1 - a0, one_max, c1 - c0, (gt[0] as Array).size() + (gt[1] as Array).size() + (gt[2] as Array).size() + (gt[3] as Array).size()])
	_notes.append("m_mirror_st4=%.2f m_mirror_st1=%.2f m_mirror_bldg4=%.2f" % [a1 - a0, one_max, c1 - c0])
	# 3) 地面图 gmap 的两种做法（用一张同尺寸的假 RGBA8 缓冲，量静态内存差；峰值看「最多」那一项）
	var nn: int = int(d.get("n"))
	var g0 := _static_mb()
	var fake := PackedByteArray()
	fake.resize(nn * nn * 4)
	var g1 := _static_mb()
	var shifted := fake.slice(1)
	var g2 := _static_mb()
	shifted.append(0)               # PF-55n 原写法：超出容量按 1.5 倍重分配
	var g3 := _static_mb()
	var gb := Image.create_from_data(nn, nn, false, Image.FORMAT_RGBA8, shifted)
	gb.convert(Image.FORMAT_RG8)
	var g4 := _static_mb()
	shifted = PackedByteArray()
	gb = null
	var h0 := _static_mb()
	var cpu := Image.create_from_data(nn, nn, false, Image.FORMAT_RGBA8, fake)
	cpu.convert(Image.FORMAT_RG8)
	var keep := cpu.get_data()
	cpu = null
	fake.remove_at(0)               # PF-89：原地移位
	fake.append(0)
	var h1 := _static_mb()
	var gb2 := Image.create_from_data(nn, nn, false, Image.FORMAT_RGBA8, fake)
	gb2.convert(Image.FORMAT_RG8)
	var h2 := _static_mb()
	gb2 = null
	keep = PackedByteArray()
	fake = PackedByteArray()
	print("PF89 MEASURE 地面图 gmap（在 %.2f MB 的 RGBA8 之上另加）：PF-55n 写法 slice %+.2f → append %+.2f → 转 RG8 后共 %+.2f MB | PF-89 写法 CPU RG8 + 原地移位 %+.2f → 转 RG8 后共 %+.2f MB" % [
		g1 - g0, g2 - g1, g3 - g1, g4 - g1, h1 - h0, h2 - h0])
	_notes.append("m_gmap_55n=%.2f m_gmap_89=%.2f" % [g4 - g1, h2 - h0])


# ---------------------------------------------------------------- 工具

func _settle(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(sec * 1000.0):
		await process_frame
		_frame_max = maxf(_frame_max, _static_mb())
	await process_frame


func _row() -> Dictionary:
	return {"static": _static_mb(), "peak": _peak_mb()}


func _read(tag: String) -> Dictionary:
	var d := {
		"tag": tag,
		"static": _static_mb(),
		"peak": _peak_mb(),
		"tex": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MB,
		"buf": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MB,
		"vid": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MB,
		"objs": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"res": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
	}
	print("PF89 READ %-16s static %7.1f MB | peak %7.1f MB | tex %6.1f | buf %6.1f | video %6.1f | obj %6d | node %6d | res %5d" % [
		tag, d["static"], d["peak"], d["tex"], d["buf"], d["vid"], d["objs"], d["nodes"], d["res"]])
	return d


## 回城读数相对第一次的最大偏差（规范 §2.4：往返 3 次回落到首次 ±10%）
func _drift(rows: Array[Dictionary]) -> String:
	if rows.size() < 2:
		return "na"
	var f := float(rows[0]["static"])
	var worst := 0.0
	for r: Dictionary in rows:
		worst = maxf(worst, absf(float(r["static"]) - f))
	return "%.1fMB/%.1f%%" % [worst, 100.0 * worst / maxf(f, 0.001)]


func _to_spawn() -> void:
	var hub: Node = m.get("hub")
	var player: Node3D = m.get("player")
	if hub == null or player == null or not bool(hub.get("active")):
		return
	var q: Vector3 = hub.call("spawn_point")
	q.y = float(hub.call("ground", q.x, q.z)) + 0.1
	player.global_position = q
	player.set("velocity", Vector3.ZERO)


func _done(msg: String) -> void:
	if _done_flag:
		return
	_done_flag = true
	print("PF89 RESULT " + msg)
	quit(0)
