extends Node
## 涩谷 Boss 战自检（`-- --max-lv --cb-test[=all|moves|die]`，由 cb_director 在命令行带 --cb-test 时挂上；入口 boss_test.tscn）。
##   all（缺省）：登场三张 → 一阶四招（地面）→ 转二阶 → 二阶三招（空中）→ 转三阶 → 崩界（击碎四根界钉）→ 破绽 → 碎晶冠 → 击败 → 胜利；每一段拍 _shots/preview/cb_*.jpg
##   moves：只看一阶四招 + 二阶三招（不打完）
##   die：开打后把主角打死，看导演接管倒下（再起 / Boss 退场 / 过一会儿重新开打）
##   ground：不逐招点，让 Boss 自己走、自己出招（跟真玩一样），每 0.5 秒量「蒙皮网格最低点离街面多高」（按骨骼把顶点算出来，
##           不靠脚骨 + 估的脚底高度），每 3 秒从侧面贴地拍一张 cb_gnd_*.jpg。12-09 负责人试玩说「还是浮空」而 all 模式报站在地上，加这个查
##   cam：Boss 站着不动，主角在地上 / 空中各摆两种视角（默认、玩家自己抬头 / 平视），停手 4 秒，记镜头俯仰被锁定拉到哪（cb_cam_*.jpg）。
##        12-10 负责人：「相机老自动往下拉，看起来是自动索敌的问题」
##   intro：只看登场（12-15 天裂重做）：从撕开到巨像站定，按 INTRO_AT 的时刻一张张拍（cb_in_*.jpg），进战斗就退出
## 自检里主角每帧回满血（除了 die），Boss 不自己出招（逐招点）。打印 [cb-test] 结果后退出。
## 故意不写 class_name。

var dir: Node = null
var m: Node = null
var boss: Node3D = null
var player: Player = null
var fails: Array[String] = []
## intro 模式拍照的时刻（导演的 _st，秒）
const INTRO_AT := [0.16, 0.48, 0.78, 1.15, 1.50, 1.72, 1.86, 2.00, 2.30, 2.80, 3.03, 3.20, 3.50, 4.10, 5.00, 6.00, 7.00]

var _heal := true
var _worst := 0.0
var _frames := 0
var _tag := ""
var _skip := 0                   # 截图存盘那一帧（和下一帧）不算长帧
var _pipe0 := 0
var _added: Array[String] = []    # 上一帧起新挂上的节点（长帧时看是谁）
var _long: Array = []            # 长帧：[毫秒, 帧号, Boss 状态 / 招, 拆城队列, 炸了几下]


func _ready() -> void:
	get_tree().node_added.connect(func(n: Node) -> void:
		if _added.size() < 400 and n.get_child_count() > 0:
			_added.append(str(n.name) + ("" if n.scene_file_path == "" else ":" + n.scene_file_path.get_file())))
	_run.call_deferred()


func _process(delta: float) -> void:
	if _heal and player != null and not player.dead:
		player.melee.hp = player.melee.HP_MAX
		player.mp = player.mp_max()
	if dir != null:
		_rift_fixed(false)
	if dir != null and int(dir.get("state")) == 2:
		if _skip > 0:
			_skip -= 1
			_pipe0 = _pipes()
			_added.clear()
			return
		var ms := delta * 1000.0
		_worst = maxf(_worst, ms)
		_frames += 1
		if ms > 40.0 and boss != null and is_instance_valid(boss):
			var wk: Node = boss.get("wreck")
			var ws: Dictionary = wk.get("stats")
			# 拆城那几下是上一帧炸的（wreck 的 _process 在这帧之前跑完、frame_ms 记的就是那一帧）
			var e := [snappedf(ms, 0.1), Engine.get_process_frames(), "%d/%s" % [int(boss.get("state")), str(boss.get("atk"))], (wk.get("q") as Array).size(), int(ws["done"]),
				snappedf(float(wk.get("frame_ms")), 0.1), int(wk.get("frame_n"))]
			_long.append(e)
			print("[cb-frame] 长帧 %.1f ms · 帧 %d · Boss %s · 拆城队列 %d · 已炸 %d · 这帧炸楼 %.1f ms（%d 下）" % e + " · 这帧现编管线 %d · 新挂节点 %s" % [_pipes() - _pipe0, str(_added.slice(0, 10))])
	_pipe0 = _pipes()
	_added.clear()


## 到现在为止现编的管线数：长帧里它涨了 = 有特效没预热到
func _pipes() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))


var _rift_x0 := Transform3D()      # 裂隙刚建好时的位置朝向（相对落点：循环世界整体平移时不算动）
var _rift_boss0 := Vector3.ZERO
var _rift_seen := 0
var _rift_off := 0.0
var _rift_walk := 0.0


## 裂隙钉在场景里（负责人 2026-12-16）：每帧量一下离刚建好时挪了 / 转了多少；last = 最后一次，出结论。打赢后裂隙已经合上，只看合上之前的
func _rift_fixed(last: bool) -> void:
	var rf: Variant = dir.get("_rift")
	if rf != null and is_instance_valid(rf) and boss != null and is_instance_valid(boss):
		var x := (rf as Node3D).global_transform
		var spot: Vector3 = dir.get("_spot")
		x.origin -= spot
		if _rift_seen == 0:
			_rift_x0 = x
		_rift_seen += 1
		_rift_off = maxf(_rift_off, x.origin.distance_to(_rift_x0.origin) + x.basis.x.distance_to(_rift_x0.basis.x) + x.basis.y.distance_to(_rift_x0.basis.y))
		_rift_walk = maxf(_rift_walk, Vector2(boss.global_position.x - spot.x, boss.global_position.z - spot.z).length())
	if last:
		_check(_rift_seen > 1 and _rift_off < 0.01, "裂隙钉在场景里：量了 %d 次，最多挪 / 转了 %.4f（Boss 期间离开落点最远 %.1f 米）" % [_rift_seen, _rift_off, _rift_walk])


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _shot(tag: String) -> void:
	await m.call("_shot", "cb_%s%s" % [_tag, tag])
	_skip = 2


func _check(ok: bool, what: String) -> void:
	print("[cb-test] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _run() -> void:
	m = dir.get("main")
	if m == null:
		m = get_tree().root.get_node_or_null("Main")
	player = dir.get("player")
	var mode := "all"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb-test="):
			mode = a.get_slice("=", 1)
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1) + "_"
	var t := 0.0
	while bool(m.get("_switching")) and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	var cam: CameraRig = dir.get("cam")
	cam.capture_mouse = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	to_crossing(dir.get("level"), player)
	await _secs(0.8)
	print("[cb-test] 模式 ", mode, " 主角境界 ", player.realm_idx, " 位置 ", player.global_position.snapped(Vector3.ONE))
	dir.call("start")
	boss = dir.get("boss")
	_check(boss != null, "导演建出了 Boss")
	if mode == "intro":
		for i in INTRO_AT.size():
			while float(dir.get("_st")) < float(INTRO_AT[i]) and int(dir.get("state")) == 1:
				await get_tree().process_frame
			var rf: Variant = dir.get("_rift")
			var c3 := get_viewport().get_camera_3d()
			if rf != null and is_instance_valid(rf) and c3 != null:
				var rp: Vector3 = (rf as Node3D).global_position
				print("[cb-test] 裂隙 _st %.2f 自己的钟 %.2f 位置 %s 屏幕 %s 视野 %.0f 镜头 %s" % [float(dir.get("_st")), float((rf as Node).get("_t")), str(rp.snapped(Vector3.ONE * 0.1)),
						str(c3.unproject_position(rp).round()), c3.fov, str(c3.global_position.snapped(Vector3.ONE * 0.1))])
			await _shot("in_%02d" % i)
	else:
		await _secs(1.3)
		await _shot("intro1")
		await _secs(1.6)
		await _shot("intro2")
		await _secs(2.1)
		await _shot("intro3")
	while int(dir.get("state")) != 2 and t < 90.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(int(dir.get("state")) == 2, "登场演出后进入战斗")
	_check(cam.lock != null, "镜头远景锁定（lock_zoom %.0f）" % cam.lock_zoom)
	boss.set("_gap", 999.0)
	print("[cb-test] Boss 缩放 %.2f  血 %d  位置 %s" % [float(boss.get("s")), int(boss.get("max_hp")), str(boss.global_position.snapped(Vector3.ONE))])
	await _secs(0.6)
	_feet("站定")
	if mode == "die":
		await _die_test()
	elif mode == "ground":
		await _ground_test()
	elif mode == "cam":
		await _cam_test()
	elif mode == "intro":
		await _secs(3.5)
		await _shot("in_sky")
		# 裂隙绕一圈看：钉在场景里的东西，换个方向看它和楼的前后关系得对得上（Boss 这时已经走开了）
		var sp: Vector3 = dir.get("_spot")
		for k in 4:
			var a := TAU * float(k) / 4.0 + 0.6
			var e := sp + Vector3(cos(a) * 62.0, 0.0, sin(a) * 62.0)
			e.y = maxf(float((dir.get("level") as Node).call("floor_at", e.x, e.z)), 0.0) + 3.0
			for i in 12:
				cam.cine_xf = Transform3D(Basis.looking_at((sp + Vector3.UP * 40.0 - e).normalized(), Vector3.UP), e)
				cam.cine_fov = 75.0
				cam.cine_k = 1.0
				await get_tree().process_frame
			await _shot("orbit%d" % k)
		cam.cine_k = 0.0
	else:
		await _moves()
		if mode == "all":
			await _finish()
	_rift_fixed(true)
	print("[cb-test] 招式次数 ", boss.get("stat") if is_instance_valid(boss) else "-")
	if is_instance_valid(boss):
		var wk: Node = boss.get("wreck")
		var ws: Dictionary = wk.get("stats")
		print("[cb-test] 拆城：排队 %d · 炸了 %d（打坏楼 %d）· 丢弃 %d · 最长队 %d · 最慢一炸 %.1f ms · 共 %.0f ms" % [int(ws["queued"]), int(ws["done"]), int(ws["did"]), int(ws["dropped"]), int(ws["max_q"]), float(ws["worst_ms"]), float(ws["total_ms"])])
		_check(int(ws["did"]) > 0, "Boss 的招 / 身子打坏了楼（%d 下）" % int(ws["did"]))
	var lvl: Node = dir.get("level")
	if lvl.has_method("stats_text"):
		print("[cb-test] 关卡 ", lvl.call("stats_text"))
	var lh: Array = dir.get("log_hits")
	print("[cb-test] 打中主角记录（秒, 伤害, 结果 0 中 / 1 挡 / 2 闪 / -1 无效, 状态）共 %d 条：" % lh.size())
	for e: Array in lh:
		print("    ", e)
	print("[cb-test] 战斗中最慢一帧 %.1f 毫秒（%d 帧，不算截图帧）· 特效节点还剩 %d" % [_worst, _frames, CbFxCount.n()])
	_long.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	print("[cb-test] 超过 40 ms 的帧 %d 个，最慢 8 个：%s" % [_long.size(), str(_long.slice(0, 8))])
	print("[cb-test] 结果 ", "全部通过" if fails.is_empty() else "失败 %d 项：%s" % [fails.size(), str(fails)])
	get_tree().quit()


class CbFxCount:
	static func n() -> int:
		var fx: GDScript = load("res://scripts/boss_kit/bk_fx.gd")
		return int(fx.call("live"))


## 拍照那一刻 Boss 的高度：本体离街面、悬空量 / 目标、模型偏移、胸口离街面
func _pose(tag: String) -> void:
	var lvl: Node = dir.get("level")
	var g := float(lvl.call("ground", boss.global_position.x, boss.global_position.z))
	var m: Node3D = boss.get("_m")
	print("[cb-test] 姿态 %s：状态 %d 招 %s · 本体离街面 %.1f · 悬空 %.1f→%.1f · 模型 y %.1f · 胸口离街面 %.1f · 时刻 %.2f · 主角状态 %d 离 Boss %.0f 米 高 %.0f" % [tag, int(boss.get("state")), str(boss.get("atk")),
		boss.global_position.y - g, float(boss.get("hover")), float(boss.get("_hover_goal")), m.position.y, (boss.call("pt", "body") as Vector3).y - g, float(boss.get("_t")),
		int(player.st), Vector2(player.global_position.x - boss.global_position.x, player.global_position.z - boss.global_position.z).length(), player.global_position.y - g])


## 蒙皮网格的真实最低点（世界坐标）：每个顶点按骨骼权重算一遍，取 y 最小的那个。返回 [最低点, 那一点的街面高, 那一点]
func _mesh_low() -> Array:
	var sk: Skeleton3D = boss.get("_sk")
	var meshes: Array = boss.get("_meshes")
	var lvl: Node = dir.get("level")
	var lo := INF
	var at := Vector3.ZERO
	var at_bone := ""
	for mv in meshes:
		var mi := mv as MeshInstance3D
		if mi == null or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var skin := mi.skin
		var xf: Array[Transform3D] = []
		var bnames: Array[String] = []
		if skin != null:
			for j in skin.get_bind_count():
				var bi := skin.get_bind_bone(j)
				if bi < 0:
					bi = sk.find_bone(skin.get_bind_name(j))
				xf.append(sk.global_transform * sk.get_bone_global_pose(maxi(bi, 0)) * skin.get_bind_pose(j))
				bnames.append(sk.get_bone_name(maxi(bi, 0)))
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bn: Variant = arr[Mesh.ARRAY_BONES]
			var wt: Variant = arr[Mesh.ARRAY_WEIGHTS]
			var nb := 0
			if skin != null and bn != null and wt != null and vs.size() > 0:
				nb = (wt as PackedFloat32Array).size() / vs.size()
			for vi in vs.size():
				var w := Vector3.ZERO
				var best := -1.0
				var bb := ""
				if nb > 0:
					for k in nb:
						var ww: float = (wt as PackedFloat32Array)[vi * nb + k]
						if ww > 0.0:
							var bidx := int(bn[vi * nb + k])
							if bidx < xf.size():
								w += (xf[bidx] * vs[vi]) * ww
								if ww > best:
									best = ww
									bb = bnames[bidx]
				else:
					w = mi.global_transform * vs[vi]
				if w.y < lo:
					lo = w.y
					at = w
					at_bone = bb
	return [lo, float(lvl.call("ground", at.x, at.z)), at, at_bone]


## 侧面贴地拍一张：临时一台相机放在 Boss 侧面 70 米、离街面 2 米，平视脚下
func _side_low(tag: String) -> void:
	var lvl: Node = dir.get("level")
	var old := get_viewport().get_camera_3d()
	var c := Camera3D.new()
	c.fov = 50.0
	c.far = 3000.0
	boss.get_parent().add_child(c)
	var b := boss.global_position
	# 找一个看得见脚的方向：45 米外、视线上没有楼（floor_at 高出街面的就是楼）
	var p := Vector3.ZERO
	var best := -1
	for i in 24:
		var a := float(boss.get("_yaw")) + PI * 0.5 + TAU * float(i) / 24.0
		var q := b + Vector3(sin(a), 0.0, cos(a)) * 45.0
		var clear := 0
		for k in 12:
			var u := 0.25 + 0.75 * float(k) / 11.0
			var x := lerpf(b.x, q.x, u)
			var z := lerpf(b.z, q.z, u)
			if float(lvl.call("floor_at", x, z)) - float(lvl.call("ground", x, z)) < 1.0:
				clear += 1
		if clear > best:
			best = clear
			p = q
		if clear == 12:
			break
	p.y = float(lvl.call("ground", p.x, p.z)) + 3.0
	c.global_position = p
	c.look_at(Vector3(b.x, p.y + 6.0, b.z), Vector3.UP)
	c.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	await _shot(tag)
	if old != null:
		old.make_current()
	c.queue_free()


## 自己打（不点招）：量真实最低点离街面、按状态汇总；侧面贴地拍照
func _ground_test() -> void:
	var lvl: Node = dir.get("level")
	boss.set("_gap", 1.0)
	_place(70.0)
	var by: Dictionary = {}
	var t := 0.0
	var shot_t := 0.0
	var n := 0
	while t < 40.0:
		await _secs(0.5)
		t += 0.5
		if not is_instance_valid(boss):
			break
		var r := _mesh_low()
		var gap := float(r[0]) - float(r[1])
		var gc := float(lvl.call("ground", boss.global_position.x, boss.global_position.z))
		var fc := float(lvl.call("floor_at", boss.global_position.x, boss.global_position.z))
		var key := "%d/%s" % [int(boss.get("state")), str(boss.get("atk"))]
		var e: Array = by.get(key, [INF, -INF, 0])
		by[key] = [minf(float(e[0]), gap), maxf(float(e[1]), gap), int(e[2]) + 1]
		print("[cb-gnd] %.1fs %s · 网格最低点离街面 %.2f 米（那一点 %s，骨 %s）· 本体离街面 %.2f · 悬空 %.2f · 贴地修正 %.2f · 模型 y %.2f · 本体处 floor_at−ground %.2f · 主角离 Boss %.0f 米" % [t, key, gap,
			str((r[2] as Vector3).snapped(Vector3.ONE * 0.1)), str(r[3]), boss.global_position.y - gc, float(boss.get("hover")), float(boss.get("_plant")),
			(boss.get("_m") as Node3D).position.y, fc - gc, Vector2(player.global_position.x - boss.global_position.x, player.global_position.z - boss.global_position.z).length()])
		if t >= shot_t:
			shot_t = t + 3.0
			n += 1
			await _side_low("gnd_%02d" % n)
		if t > 14.0 and int(boss.get("state")) == 3:
			_place(30.0)       # 走过来以后把主角放近一点，让它出招
	for k: String in by:
		var e: Array = by[k]
		print("[cb-gnd] 汇总 %s：网格最低点离街面 %.2f ~ %.2f 米（%d 次）" % [k, float(e[0]), float(e[1]), int(e[2])])
		if not (k.begins_with("1/") or k.begins_with("6/") or k.begins_with("8/") or k == "4/slam"):     # 升起 / 倒地 / 击败 / 跳起压城不算
			_check(float(e[0]) < 0.5, "%s 时脚底着地（最低点离街面最少 %.2f 米）" % [k, float(e[0])])


## 锁定镜头会不会在玩家停手后把视角往下拽：四种摆法各停手 4 秒，记俯仰的变化
func _cam_test() -> void:
	var cam: CameraRig = dir.get("cam")
	boss.set("_gap", 999.0)
	var cases := [["ground_default", 40.0, 0.0, NAN], ["ground_lookup", 40.0, 0.0, 0.45], ["near_lookup", 16.0, 0.0, 0.7],
		["air_default", 45.0, 25.0, NAN], ["air_level", 45.0, 25.0, 0.05], ["ground_lookdown", 40.0, 0.0, -1.0]]
	for c: Array in cases:
		if not is_instance_valid(boss) or not bool(boss.call("alive")):
			_check(false, "镜头测试中 Boss 没了（脱战 / 被打死），后面几种摆法没测")
			break
		_place(float(c[0 + 1]), float(c[2]))
		await _secs(0.5)
		var p0 := float(c[3])
		if not is_nan(p0):
			cam.pitch = p0
		var start := cam.pitch
		var mn := start
		var samples: Array[String] = []
		for i in 16:
			await _secs(0.25)
			if not is_instance_valid(boss):
				break
			mn = minf(mn, cam.pitch)
			if i % 4 == 3:
				var to := boss.call("aim_point") as Vector3
				var e := Vector2(to.x - player.global_position.x, to.z - player.global_position.z)
				var yaw_err := rad_to_deg(wrapf(atan2(-e.x, -e.y) - cam.yaw, -PI, PI))
				samples.append("%.1fs 俯仰 %.2f · 偏航差 %.0f° · st %d duel %s 锁 %s 停手 %.1f 高 %.1f" % [float(i + 1) * 0.25, cam.pitch, yaw_err,
					int(player.st), str(cam.duel), "Boss" if cam.lock == dir.get("_focus") else str(cam.lock), float(cam.get("_mouse_idle")), player.global_position.y])
		if not is_instance_valid(boss):
			_check(false, "镜头测试中 Boss 没了（%s 那一段）" % str(c[0]))
			break
		print("[cb-cam] %s：起始俯仰 %.2f → 4 秒后 %.2f（最低 %.2f，往下拉了 %.2f）· 主角离地 %.0f 米 · Boss 瞄准点比主角 %+.0f 米 · %s" % [str(c[0]), start, cam.pitch, mn, maxf(start - mn, 0.0),
			player.global_position.y - float((dir.get("level") as Node).call("ground", player.global_position.x, player.global_position.z)),
			(boss.call("aim_point") as Vector3).y - player.center().y, " / ".join(samples)])
		if str(c[0]) == "ground_lookdown":
			# 低头看脚下：Boss 出了画面上边，要推回框边（抬起来），但不拉到正对 Boss
			_check(cam.pitch > start + 0.2, "镜头（低头看地）：Boss 出画时推回框里（俯仰 %.2f → %.2f）" % [start, cam.pitch])
		else:
			_check(start - mn < 0.05, "镜头（%s）：停手 4 秒没被往下拉（拉了 %.2f）" % [str(c[0]), maxf(start - mn, 0.0)])
		await _shot("cam_" + str(c[0]))


## 两只脚底离街面多高（贴地修正 _plant 之后）：着地的那只应该在 ±0.5 米内
func _feet(when: String) -> void:
	var sk: Skeleton3D = boss.get("_sk")
	var lvl: Node = dir.get("level")
	var sole_h := float(boss.get("_sole_h")) * float(boss.get("s"))
	var lo := INF
	for bn: String in ["Bip01 L Foot", "Bip01 R Foot"]:
		var bi := sk.find_bone(bn)
		var wp := sk.global_transform * sk.get_bone_global_pose(bi).origin
		lo = minf(lo, wp.y - sole_h - float(lvl.call("ground", wp.x, wp.z)))
	print("[cb-test] 脚（%s）：着地脚底离街面 %.2f 米 · 贴地修正 %.2f 米 · 脚骨离脚底 %.2f 米" % [when, lo, float(boss.get("_plant")), sole_h])
	_check(absf(lo) < 0.6, "%s时脚踩在街面上（%.2f 米）" % [when, lo])


## 2026-12-10 涩谷挂了搜打撤后出生点挪到外城一圈（700 米开外）：自检先把主角送回路口边的八公口（关卡的 SPAWN），Boss 才在范围里
static func to_crossing(lvl: Node, player: Node3D) -> void:
	var sp: Vector3 = (lvl.get_script() as GDScript).get_script_constant_map()["SPAWN"]
	player.global_position = Vector3(sp.x, float(lvl.call("floor_at", sp.x, sp.z)) + 0.1, sp.z)
	player.set("velocity", Vector3.ZERO)


## 把主角放到 Boss 正前方 dist 米（alt > 0：空中，切进空战）
func _place(dist: float, alt := 0.0, side := 0.0) -> void:
	var b := boss.global_position
	var lvl: Node = dir.get("level")
	var sp: Vector3 = lvl.call("spawn_point")
	var d := Vector3(sp.x - b.x, 0.0, sp.z - b.z).normalized()
	if d.length_squared() < 0.1:
		d = Vector3.BACK
	d = d.rotated(Vector3.UP, side)
	var p := b + d * dist
	p.y = float(lvl.call("ground", p.x, p.z))
	player.force_ground()
	if alt > 0.0:
		p.y += alt
		player.global_position = p
		player.velocity = Vector3.ZERO
		player.enter_air_combat()
	else:
		player.global_position = p + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
	var to := b - p
	player.face_now(atan2(-to.x, -to.z))
	var cam: CameraRig = dir.get("cam")
	cam.yaw = atan2(-to.x, -to.z)


## 出一招：shots = [秒, 名] 依次拍，total 秒后收
func _move(nm: String, shots: Array, total: float) -> void:
	var before := int((boss.get("stat") as Dictionary).get(nm, 0))
	boss.set("_last_atk", "")
	boss.call("attack", nm)
	var t := 0.0
	for s: Array in shots:
		await _secs(float(s[0]) - t)
		t = float(s[0])
		await _shot(str(s[1]))
		_pose(str(s[1]))
	await _secs(maxf(total - t, 0.0))
	boss.set("_gap", 999.0)
	_check(int((boss.get("stat") as Dictionary).get(nm, 0)) == before + 1, "出招 " + nm)


func _moves() -> void:
	# ---- 一阶（地面）
	_place(32.0)
	await _secs(1.0)
	await _move("smash", [[1.0, "smash_a"], [1.85, "smash_b"], [2.25, "smash_c"]], 3.8)
	_place(26.0, 0.0, 0.5)
	await _secs(0.6)
	await _move("sweep", [[0.7, "sweep_a"], [1.05, "sweep_b"], [1.42, "sweep_c"]], 2.4)
	_place(34.0)
	await _secs(0.6)
	await _move("vein", [[0.8, "vein_a"], [1.6, "vein_b"], [2.0, "vein_c"]], 3.2)
	_place(45.0)
	await _secs(0.6)
	await _move("pillars", [[1.25, "pillar_a"], [1.75, "pillar_b"]], 4.0)
	await _walk_through()
	var hits_g := int((boss.get("stat") as Dictionary).get("hits", 0)) + int((boss.get("stat") as Dictionary).get("blocked", 0))
	_check(hits_g > 0, "一阶的招打得到地上的主角（%d 下）" % hits_g)
	# ---- 转二阶
	boss.set("hp", float(boss.get("max_hp")) * 0.66)
	boss.call("part_hit", (boss.get("parts") as Dictionary)["body"], {"dmg": float(boss.get("max_hp")) * 0.1}, null)
	_check(int(boss.get("phase")) == 1, "血线 65% 转二阶")
	await _secs(1.0)
	await _shot("phase2")
	await _secs(2.4)
	_check(float(boss.get("hover")) < 1.0, "二阶照样站在地上（离地 %.1f 米）" % float(boss.get("hover")))
	boss.set("_gap", 999.0)
	_feet("二阶")
	# ---- 二阶（空中）
	_place(36.0, 18.0)
	await _secs(0.8)
	await _move("shards", [[0.68, "shards_a"], [1.15, "shards_b"], [1.5, "shards_c"]], 3.0)
	_place(34.0, 20.0)
	await _secs(0.6)
	await _move("ring", [[0.6, "ring_a"], [1.3, "ring_b"], [1.8, "ring_c"]], 2.8)
	_place(30.0, 4.0)
	await _secs(0.6)
	await _move("slam", [[1.2, "slam_a"], [2.55, "slam_b"], [2.85, "slam_c"]], 6.8)
	var hits_a := int((boss.get("stat") as Dictionary).get("hits", 0)) + int((boss.get("stat") as Dictionary).get("blocked", 0))
	_check(hits_a > hits_g, "二阶的招打得到空中的主角（%d 下）" % (hits_a - hits_g))


## 撞楼：找离 Boss 最近的一栋楼，把主角放到楼后面，让 Boss 自己走过去（不出招），看身子有没有把楼撞穿 / 撞塌
func _walk_through() -> void:
	var wk: Node = boss.get("wreck")
	var c := boss.global_position
	var best := 1e9
	var bdir := Vector3.ZERO
	for i in 24:
		var a := TAU * float(i) / 24.0
		var d := Vector3(sin(a), 0.0, cos(a))
		var r := 10.0
		while r < 70.0:
			var q := c + d * r
			if float(wk.call("bh", q.x, q.z)) > 6.0:
				break
			r += 2.0
		if r < best:
			best = r
			bdir = d
	if bdir == Vector3.ZERO or best >= 70.0:
		print("[cb-test] 撞楼：70 米内没找到楼，跳过")
		return
	var did0 := int((wk.get("stats") as Dictionary)["did"])
	var lvl: Node = dir.get("level")
	var pp := c + bdir * (best + 70.0)
	player.force_ground()
	player.global_position = Vector3(pp.x, float(lvl.call("floor_at", pp.x, pp.z)) + 0.2, pp.z)
	player.velocity = Vector3.ZERO
	var cam: CameraRig = dir.get("cam")
	cam.yaw = atan2(bdir.x, bdir.z)
	print("[cb-test] 撞楼：最近的楼在 %.0f 米外，主角放到楼后 %s" % [best, str(player.global_position.snapped(Vector3.ONE))])
	var t := 0.0
	var shot := false
	while t < 11.0:
		boss.set("_move_t", 0.0)
		await get_tree().process_frame
		t += get_process_delta_time()
		if not shot and t > 5.0:
			shot = true
			await _shot("walk_a")
			_feet("走路")
		if boss.global_position.distance_to(c) > best + 10.0:
			break
	await _shot("walk_b")
	await _secs(1.0)
	await _shot("walk_c")
	var did := int((wk.get("stats") as Dictionary)["did"]) - did0
	_check(did > 0, "Boss 走过去把楼撞坏了（%d 下，走了 %.0f 米）" % [did, boss.global_position.distance_to(c)])
	# 放回原处：后面按固定距离摆主角的那几招（尤其空中的）别摆进楼里
	boss.global_position = c
	boss.set("_gap", 999.0)
	await _secs(0.5)


func _finish() -> void:
	# ---- 转三阶 → 崩界
	boss.set("hp", float(boss.get("max_hp")) * 0.31)
	boss.call("part_hit", (boss.get("parts") as Dictionary)["body"], {"dmg": float(boss.get("max_hp")) * 0.1}, null)
	_check(int(boss.get("phase")) == 2, "血线 30% 转三阶")
	_place(60.0, 26.0)
	var tw := 0.0
	while int(boss.get("state")) != 7 and tw < 10.0:
		await get_tree().process_frame
		tw += get_process_delta_time()
	await _secs(0.4)
	_check(int(boss.get("state")) == 7, "三阶开场放晶渊崩界（转阶段后 %.1f 秒）" % tw)
	await _shot("ult_a")
	var anchors: Array = boss.get("_anchors")
	_check(anchors.size() == 4, "四根界钉")
	if anchors.size() < 4:
		return
	for i in 3:
		var a: Node = anchors[i]
		if is_instance_valid(a):
			a.call("receive_hit", {"dmg": 1e9}, player)
		await _secs(0.3)
	await _shot("ult_b")
	_check(int(boss.get("anchors_left")) == 1, "碎了三根还剩一根")
	var a4: Node = anchors[3]
	if is_instance_valid(a4):
		a4.call("receive_hit", {"dmg": 1e9}, player)
	await _secs(0.2)
	_check(int(boss.get("state")) == 6, "四根全碎 → 破绽倒地")
	await _secs(2.3)
	_place(24.0, 8.0)
	await _secs(0.8)
	await _shot("down")
	_pose("down")
	var hp0 := float(boss.get("hp"))
	(boss.get("parts") as Dictionary)["core"].call("receive_hit", {"dmg": 100.0}, player)
	var dh := hp0 - float(boss.get("hp"))
	_check(absf(dh - 160.0) < 1.0, "倒地时核心 ×1.6（掉了 %.1f）" % dh)
	await _secs(6.5)
	# ---- 碎晶冠 → 破绽
	boss.set("_gap", 999.0)
	var cr: Node = (boss.get("parts") as Dictionary)["crown_l"]
	cr.call("receive_hit", {"dmg": float(cr.get("own_hp")) + 1.0}, player)     # 刚好打碎（多出来的会算到本体上，别一下打死）
	await _secs(0.3)
	_check(int(boss.call("crowns_left")) == 1 and int(boss.get("state")) == 6, "打碎一顶晶冠 → 破绽")
	await _secs(1.2)
	await _shot("crown")
	await _secs(1.5)
	# ---- 击败
	boss.set("hp", 10.0)
	(boss.get("parts") as Dictionary)["core"].call("receive_hit", {"dmg": 1e6}, player)
	_check(int(boss.get("state")) == 8, "血空 → 击败演出")
	await _secs(1.6)
	await _shot("dying")
	await _secs(2.2)
	await _shot("shatter")
	var tv := 0.0
	while int(dir.get("state")) != 3 and tv < 10.0:
		await get_tree().process_frame
		tv += get_process_delta_time()
	await _secs(0.6)
	await _shot("won")
	_check(int(dir.get("state")) == 3, "导演进入胜利（碎裂后 %.1f 秒）" % tv)
	await _secs(4.5)
	_check(dir.get("cam").lock == null, "胜利后镜头解锁")
	await _shot("after")


func _die_test() -> void:
	_heal = false
	_place(30.0)
	await _secs(0.8)
	var r := int(dir.call("hit_player", {"dmg": 999.0, "heavy": true, "brk": true, "kb": 20.0}, boss.global_position))
	_check(r == 0, "致命一击打中（%d）" % r)
	await _secs(0.5)
	_check(player.dead, "主角倒下")
	_check(int(dir.get("deaths")) == 1, "导演接管倒下")
	await _shot("dead")
	await _secs(3.6)
	_check(not player.dead and player.melee.hp > 50.0, "路口边满状态再起")
	_check(int(dir.get("state")) == 0 and dir.get("boss") == null, "Boss 退回裂隙、等下一轮")
	_check(m.get("level") != null, "还在涩谷（没被送回主城）")
	await _shot("revived")
	dir.set("auto", true)
	await _secs(15.5)
	_check(int(dir.get("state")) >= 1, "过一会儿重新开打（state %d）" % int(dir.get("state")))
