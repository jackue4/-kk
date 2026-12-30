extends "res://_tasks/sim_test/map_route.gd"
## 只在隔离工程把原路线另存为 pf115_base.gd，再用本文件覆盖原路线并改首行继承。
## --pf115-web 走可直接返厅的真实房间，--map-route=city,nyc，--quality=none。没有开关仍跑原路线。
const Q := preload("res://scripts/quality.gd")
const Mem := preload("res://scripts/mem_tier.gd")
const PK := preload("res://scripts/perf_kit/pk_level.gd")
# 期望取两张地图各自的近距和高档中点，不从待验的合成函数反算，防止纽约误套涩谷仍通过。
const METERS := {"city": [80.0, 230.0], "nyc": [200.0, 380.0]}
const DEBUG_KEYS := ["debug_quality_preset", "debug_quality_scale", "debug_quality_msaa",
	"debug_quality_shadow", "debug_quality_glow", "debug_quality_debris_lite"]
var _failures := PackedStringArray()
var _base := 1.0
var _checked := 0


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--pf115-web"):
		await super._run()
		return
	_t0 = Time.get_ticks_usec()
	_room = bool(m.get("_server_room"))
	var ids := arg.split(",", false) if not arg.is_empty() else PackedStringArray(["city", "nyc"])
	# 不覆盖玩家原配置或命令行对照档，避免将有单项的结果误报为未选档。
	if not _room or not bool(m.get("_mobile")) or Q.baseline or Q.current() != "" or not Q._items.is_empty():
		_failures.append("需要手机档真实房间、--quality=none 且无单项覆盖")
	elif ids.is_empty() or not await _hub_ready(300.0):
		_failures.append("大厅未就绪或没有地图")
	else:
		_base = get_viewport().scaling_3d_scale
		_emit("boot", {"room": _room, "mobile": true, "web": OS.has_feature("web"),
			"renderer": RenderingServer.get_current_rendering_method(), "low_mem": Mem.low_mem,
			"auto": Q.auto_target(), "base": _base, "args": Array(OS.get_cmdline_user_args())})
		for id: String in ids:
			if not METERS.has(id):
				_failures.append("本路线只测可直接返厅的涩谷与纽约")
				break
			for r in maxi(1, int(_argf("--mr-rounds=", 1.0))):
				await _visit(id, r)
				if not _failures.is_empty():
					break
			if not _failures.is_empty():
				break
	_emit("done", {"ok": _checked > 0 and _failures.is_empty(), "checks": _checked,
		"failures": Array(_failures), "total_ms": _round(float(Time.get_ticks_usec() - _t0) / 1000.0)})
	_finish()


func _visit(id: String, r: int) -> void:
	var tag := "%s.pf115.%d" % [id, r + 1]
	var vp := get_viewport()
	var before := _meta(vp, ["q_scale_k", "q_scale_base"])
	var lv := await _enter(id, r)
	if lv == null:
		_failures.append(tag + " 进图超时")
		return
	# 不调用摆拍机位或压测拆项。只在场景门放行后取当前地图自己的稳帧、日光和碎块。
	var pk := lv.get_node_or_null("PkLevel") as PK
	var sun := Q.sun_of(lv)
	var exit_info := {}
	if str(m.get("_level_id")) != id or pk == null or sun == null or pk.opts.get("sun") != sun or pk._forced >= 0:
		_failures.append(tag + " 实景或稳帧接线不符，不能钉死档位")
	else:
		pk.tree_exited.connect(_sun_exit.bind(weakref(sun), exit_info), CONNECT_ONE_SHOT)
		await _switches(tag, id, lv, pk, sun)
	if is_instance_valid(lv) and m.get("level") == lv:
		m.call("_return_to_hall")
	var ready := await _hub_ready(120.0)
	# 先核验真退树撤销系数，再清夹具。提前手动复位会遮住 PkLevel._exit_tree 漏清的问题。
	var k := float(vp.get_meta("q_scale_k", -1.0))
	var ok := ready and not is_instance_valid(pk) and Q.current() == "" and is_equal_approx(k, 1.0) \
		and is_equal_approx(vp.scaling_3d_scale, _base) and is_equal_approx(float(exit_info.get("k", -1)), 1.0) \
		and is_equal_approx(float(exit_info.get("meters", -1)), float(METERS[id][0]))
	_emit(tag + ".back", {"ok": ok, "ready": ready, "scale": vp.scaling_3d_scale, "scale_k": k,
		"sun_exit": exit_info, "quality": Q.current(), "released": not is_instance_valid(pk)})
	if not ok:
		_failures.append(tag + " 返厅未恢复")
	if ready:
		_restore_meta(vp, before)
		vp.scaling_3d_scale = _base
	elif is_instance_valid(pk):
		pk._go(0, "返厅超时清理")
		pk._forced = -1


func _sun_exit(ref: WeakRef, info: Dictionary) -> void:
	# 日光会随关卡释放，等返厅才读已太晚。退出信号在稳帧的退出清理之后发出。
	var sun := ref.get_ref() as DirectionalLight3D
	if sun != null:
		info["k"] = sun.get_meta("q_shadow_k", -1.0)
		info["meters"] = sun.directional_shadow_max_distance


func _meta(obj: Object, keys: Array) -> Dictionary:
	var values := {}
	for key: String in keys:
		values[key] = obj.get_meta(key) if obj.has_meta(key) else null
	return values


func _restore_meta(obj: Object, values: Dictionary) -> void:
	for key: String in values:
		obj.set_meta(key, values[key])


func _switches(tag: String, id: String, lv: Node, pk: PK, sun: DirectionalLight3D) -> void:
	var debug := _meta(m, DEBUG_KEYS)
	var preset := Q._preset
	var env := Q._env(m)
	var glow := env.glow_enabled if env != null else false
	var glow_meta := _meta(env, ["q_glow_base", "q_glow_cut"]) if env != null else {}
	var debris := Q.debris_lite(lv)
	var original_m := float(sun.get_meta("q_shadow_base", sun.directional_shadow_max_distance))
	var mode := sun.directional_shadow_mode
	var on := sun.shadow_enabled
	var lite := Vfx.lite
	var lights := Vfx.lights
	# 仅暂停自动采样的决策，保留真实节点的每帧预算、队列和绘制。调用正式收放入口，免受机器帧率影响。
	pk._forced = 0
	pk._go(0, "实图基准")
	var near_m := float(METERS[id][0])
	var high_m := float(METERS[id][1])
	var target := Q.auto_target()
	var auto_scale := 0.67 if target == "low" else _base
	var auto_m := high_m if target == "high" else near_m
	# 顺序为日志名、切换目标、请求步数、期望步数、分辨率基准、日照基准、实际动态收缩、特效因子。
	# 固定低档暂停栈里的两项而不丢弃它们。固定高档从空栈开始，必须只能压两次特效和碎块预算。
	var cases := [
		["none", "", 0, 0, _base, near_m, false, 1.0],
		["auto_down", "auto", 3, 3, auto_scale, auto_m, true, 0.65],
		["low", "low", 99, 4, 0.67, near_m, false, 0.4],
		["auto_resume", "auto", -1, 4, auto_scale, auto_m, true, 0.4],
		["auto_up", "", 0, 0, auto_scale, auto_m, false, 1.0],
		["high_first", "high", 1, 1, _base, high_m, false, 0.65],
		["high_down", "", 99, 2, _base, high_m, false, 0.4],
		["high_up", "", 0, 0, _base, high_m, false, 1.0],
	]
	for row: Array in cases:
		if not is_instance_valid(pk) or m.get("level") != lv:
			_failures.append(tag + " 中途换图")
			break
		await _take(tag, lv, pk, sun, row)
	# 还原未选档。直接恢复临时输入和这两张地图原有的硬阴影，不经会写配置的选择和单项接口。
	Q._id = ""
	Q._preset = preset
	Q._apply_rendering(m, "", {"mobile": true})
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	Vfx.lite = lite
	Vfx.lights = lights
	if env != null:
		env.glow_enabled = glow
		_restore_meta(env, glow_meta)
	if is_instance_valid(pk) and m.get("level") == lv:
		pk._go(0, "撤下固定档")
		Q._apply_scene(m, lv)
		if debris >= 0:
			Q._set_debris_lite(m, lv, debris == 1)
		sun.set_meta("q_shadow_mode", mode)
		sun.set_meta("q_shadow_on", on)
		sun.set_meta("q_shadow_base", original_m)
	_restore_meta(m, debug)
	if is_instance_valid(pk) and m.get("level") == lv:
		# 有意带着分辨率和投影收缩退图，只有正式退出逻辑能把它们升回来。
		await _take(tag, lv, pk, sun, ["exit_down", "", 3, 3, _base, near_m, true, 0.65])


func _take(tag: String, lv: Node, pk: PK, sun: DirectionalLight3D, row: Array) -> void:
	var segment := tag + "." + str(row[0])
	var t := Time.get_ticks_usec()
	if row[1] != "":
		# 面板选择入口会存盘。只代入内存输入，自动档仍按真实设备判别，正式应用链路完全保留。
		Q._id = str(row[1])
		Q._preset = Q.PRESETS[Q.effective()]
		Q.apply_selection(m, lv)
	if int(row[2]) >= 0:
		pk._go(int(row[2]), "实景切档")
	var cpu := Time.get_ticks_usec() - t
	await get_tree().process_frame
	var first := Time.get_ticks_usec() - t
	await get_tree().process_frame
	var second := Time.get_ticks_usec() - t - first
	if not is_instance_valid(pk) or not is_instance_valid(sun):
		_failures.append(segment + " 节点已释放")
		return
	var vp := get_viewport()
	var expect_scale := float(row[4]) * (0.85 if row[6] else 1.0)
	var expect_m := float(row[5]) * (0.55 if row[6] else 1.0)
	var fx := float(row[7])
	var dk := pk.opts.get("dk") as Node
	var bound := is_instance_valid(dk)
	var load_k := float(dk.get("load_k")) if bound else -1.0
	var budget := pk._fx_budget()
	var ok := pk.lv == int(row[3]) and is_equal_approx(pk.fx_k, fx) and budget == int(pk.fx_budget_us * fx) \
		and is_equal_approx(vp.scaling_3d_scale, expect_scale) and is_equal_approx(sun.directional_shadow_max_distance, expect_m) \
		and sun.shadow_enabled and (not Mem.glow_off() or not Q.glow_on(m)) \
		and (not Mem.low_mem or Q.current() != "auto" or Q.effective() == "low")
	# 涩谷首击前和纽约观光房可能没有破坏世界。缺席明确记录，绝不为造样本发起破坏或补挂假节点。
	if is_instance_valid(lv.get("dk")) or bound:
		ok = ok and bound and dk == lv.get("dk") and is_equal_approx(load_k, fx)
	if Q.current() != "":
		if Q.debris_lite(lv) >= 0 and not Q.debris_source_baseline:
			ok = ok and Q.debris_lite(lv) == (0 if Q.effective() == "high" else 1)
		var shadow_mode := DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if Q.effective() == "high" else DirectionalLight3D.SHADOW_ORTHOGONAL
		ok = ok and sun.directional_shadow_mode == shadow_mode
	_checked += 1
	if not ok:
		_failures.append(segment)
	_emit(segment, {"ok": ok, "quality": Q.current(), "effective": Q.effective(), "pk": pk.lv,
		"scale": vp.scaling_3d_scale, "want_scale": expect_scale, "meters": sun.directional_shadow_max_distance,
		"want_m": expect_m, "mode": sun.directional_shadow_mode, "fx": pk.fx_k, "budget_us": budget,
		"dk_bound": bound, "load_k": load_k, "debris_lite": Q.debris_lite(lv), "glow": Q.glow_on(m),
		"sync_us": cpu, "first_frame_us": first, "next_frame_us": second})
