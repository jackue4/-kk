extends SceneTree
## 仅在独立无窗口进程计数。调用正式画面入口，不建账号、房间或战斗角色。
## --script res://_tasks/perf/pf166_fx.gd -- --pf166-baseline；另加 --pf166-lite 走网页档。
const Fx := preload("res://scripts/hero_fx.gd")
const Fj := preload("res://scripts/fajue/fj_fx.gd")
const COLORS := [Color(0.4, 0.3, 0.2), Color(0.8, 0.5, 0.3), Color(0.6, 0.45, 0.32)]
var report := {"valid": false, "errors": [], "rings": []}


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, reason: String) -> void:
	if not value:
		report.errors.append(reason)


func _rings(stage: Node3D, old: bool) -> Dictionary:
	# 同一批次保留全部实例直至数完资源标识。逐件检查色序、深度预写、无描边及阴影。
	seed(166)
	var count := 8 if Vfx.lite else 12
	var start := Time.get_ticks_usec()
	for i in 40:
		Fx.block_ring(Vector3(i % 8 * 6, 0, int(i / 8) * 6), 2.0, COLORS, 12, 0.7, 1.2, 0.2)
	var spent := Time.get_ticks_usec() - start
	var nonce := randi()
	var mats := {}
	var signature := 0
	var blocks := stage.get_child_count()
	_check(blocks == count * 40, "数量")
	for i in blocks:
		var n := stage.get_child(i) as MeshInstance3D
		var m := n.material_override as StandardMaterial3D
		var key := m.get_instance_id()
		var group := int(i / count)
		_check(int(mats.get(key, group)) == group, "跨施法共用材质")
		mats[key] = group
		_check(m.albedo_color.is_equal_approx(COLORS[(i % count) % 3]) and m.next_pass == null and \
				m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS and \
				n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "色序或深度")
		signature = hash([signature, n.transform, m.albedo_color])
	_check(mats.size() == (blocks if old else 120), "同环内的创建数")
	return {"blocks": blocks, "mats": mats.size(), "us": spent, "hash": signature, "nonce": nonce}


func _bodies(stage: Node3D) -> void:
	# 飞剑和玄冰锥都把着色参数交给调用者，不能为了省分配复用可写的主体或描边。
	var ids := {}
	var bodies := []
	for i in 40:
		var n := Fj.body("sword" if i < 20 else "ice")
		stage.add_child(n)
		bodies.append(n)
		var m := n.material_override as ShaderMaterial
		ids[m.get_instance_id()] = true
		ids[m.next_pass.get_instance_id()] = true
		if i % 2 == 0:
			m.set_shader_parameter("fade", 0.1)
			(m.next_pass as ShaderMaterial).set_shader_parameter("fade", 0.2)
	for i in 40:
		var m := (bodies[i] as MeshInstance3D).material_override as ShaderMaterial
		_check(is_equal_approx(float(m.get_shader_parameter("fade")), 0.1 if i % 2 == 0 else 1.0), "本体串色")
		_check(is_equal_approx(float((m.next_pass as ShaderMaterial).get_shader_parameter("fade")), 0.2 if i % 2 == 0 else 1.0), "描边串色")
		bodies[i].free()
	report["spell_mats"] = ids.size()
	_check(ids.size() == 80, "可写材质合并")


func _run() -> void:
	if not OS.has_feature("editor") or DisplayServer.get_name() != "headless":
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var old := args.has("--pf166-baseline")
	var stage := Node3D.new()
	root.add_child(stage)
	Vfx.root = stage
	Vfx.lite = args.has("--pf166-lite")
	Vfx.lights = not Vfx.lite
	report.merge({"baseline": old, "lite": Vfx.lite})
	Fx.cube_mesh()
	for i in 2:
		report.rings.append(_rings(stage, old))
		await create_timer(1.1).timeout
		_check(stage.get_child_count() == 0, "石环残留")
	_check(report.rings[0].hash == report.rings[1].hash and report.rings[0].nonce == report.rings[1].nonce, "重复施法位姿或随机流变化")
	_bodies(stage)
	# 同色并行但寿命不同，先消失的本体、描边与无描边叠加块都不能影响另一个。
	var line := Color(0.2, 0.1, 0.05, 0.65)
	var a := Fx.block(Fx.cube_mesh(), Vector3.ZERO, Vector3.FORWARD, Color.GOLD, 1.0, 0.8, false, line)
	var b := Fx.block(Fx.cube_mesh(), Vector3.ONE, Vector3.FORWARD, Color.GOLD, 1.0, 0.8, false, line)
	var c := Fx.block(Fx.cube_mesh(), Vector3.ONE, Vector3.FORWARD, Color.GOLD, 1.0, 0.8, true)
	var mb := b.material_override as StandardMaterial3D
	_check(a.material_override != mb and a.material_override.next_pass != mb.next_pass and c.material_override.next_pass == null, "淡出资源不独立")
	Fx.fade_out(a, 0.24)
	Fx.fade_out(b, 0.2, 0.55)
	Fx.fade_out(c, 0.24)
	await create_timer(0.38).timeout
	_check(not is_instance_valid(a) and not is_instance_valid(c) and is_instance_valid(b) and \
			is_equal_approx(mb.albedo_color.a, 0.8) and (mb.next_pass as StandardMaterial3D).albedo_color.is_equal_approx(line), "错峰淡出异常")
	await create_timer(0.55).timeout
	_check(stage.get_child_count() == 0, "淡出残留")
	# 引雷本身调用一次闪光，内部雷击还会调用一次。统计真正创建的灯，避免只查表层调用点。
	for i in 40:
		Fj.thunder_fx(Vector3(i % 8, 0, int(i / 8)), 1.0)
	var lights := 0
	for n: Node in stage.get_children():
		if n is OmniLight3D:
			lights += 1
	report.merge({"lights": lights, "thunder_nodes": stage.get_child_count()})
	_check(lights == (0 if Vfx.lite else 80), "引雷灯数")
	await create_timer(1.4).timeout
	report["remaining"] = stage.get_child_count()
	_check(stage.get_child_count() == 0, "引雷残留")
	var ref: WeakRef = weakref(stage)
	Vfx.root = null
	stage.queue_free()
	await process_frame
	await process_frame
	_check(ref.get_ref() == null, "退场未回收")
	report.valid = report.errors.is_empty()
	print("PF166 RESULT ", JSON.stringify(report))
	quit(0 if report.valid else 1)
