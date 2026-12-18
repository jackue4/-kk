extends RefCounted
## DK-04 整件道具打碎的自检（关卡要有 brk = dk_break.gd、dx_city_blast、solid_at）：
##   车打碎（死了、碰撞没了、碎块出来、会连锁炸）→ 路障一节打碎旁边那节还在 → 叠着的集装箱下面碎了上面跟着碎 → 拍照。
##   打印 [brk-check] ok / FAIL，截图 _shots/preview/brk_<tag>_*.jpg。旧金山：sfgate_test.tscn -- --brk-shot [--tag=名]
## 故意不写 class_name：用 preload / load 引用。

const DkBreak := preload("res://scripts/destruct_kit/dk_break.gd")


static func _secs(tree: SceneTree, t: float) -> void:
	var a := 0.0
	while a < t:
		await tree.process_frame
		a += tree.root.get_process_delta_time()


static func _ok(nm: String, pass_: bool, info := "") -> bool:
	print("[brk-check] %s %s %s" % ["ok  " if pass_ else "FAIL", nm, info])
	return pass_


static func _ctr(b: Object, i: int) -> Vector3:
	var lo: PackedVector3Array = b.get("lo")
	var hi: PackedVector3Array = b.get("hi")
	return (lo[i] + hi[i]) * 0.5


static func _cam(lv: Node, at: Vector3, look: Vector3) -> Camera3D:
	var fc := Camera3D.new()
	fc.fov = 60.0
	fc.far = 4000.0
	lv.add_child(fc)
	fc.global_position = at
	fc.look_at(look, Vector3.UP)
	fc.make_current()
	return fc


static func run(lv: Node, m: Node) -> void:
	var tree := lv.get_tree()
	var b: Object = lv.get("brk")
	if b == null:
		_ok("这关接上了整件道具破坏", false)
		return
	var tag := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
	var cam_rig: Node = m.get("cam")
	if cam_rig != null:
		cam_rig.set("capture_mouse", false)
	for c: Node in m.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var player: Node3D = m.get("player")
	if player != null:
		player.visible = false
	var kinds: PackedByteArray = b.get("kind")
	var n := int(b.call("count"))
	var cnt := [0, 0, 0, 0]
	for i in range(1, n + 1):
		cnt[int(kinds[i])] += 1
	print("[brk-check] 道具 %d 件：一般 %d、车 %d、重的 %d、会炸的 %d" % [n, cnt[0], cnt[1], cnt[2], cnt[3]])
	var sp: Vector3 = lv.call("spawn_point")
	# ---- 1. 车：离出生点最近的一辆（没烧的，会连锁）
	var v := int(b.call("nearest", sp, DkBreak.VEH, 400.0))
	if not _ok("出生点 400 米内找到一辆车", v > 0):
		return
	var vc := _ctr(b, v)
	var lo: PackedVector3Array = b.get("lo")
	var hi: PackedVector3Array = b.get("hi")
	var probe := Vector3(vc.x, lerpf(lo[v].y, hi[v].y, 0.4), vc.z)
	var was_solid := bool(lv.call("solid_at", probe))
	var side := (Vector3(vc.x - sp.x, 0.0, vc.z - sp.z)).normalized()
	if side.length() < 0.5:
		side = Vector3.FORWARD
	var fc := _cam(lv, vc - side * 16.0 + Vector3(0, 6.5, 0) + side.cross(Vector3.UP) * 5.0, vc)
	await _secs(tree, 1.0)
	await m.call("_shot", "brk_%s_0before" % tag)
	var k0 := int((b.get("stats") as Dictionary)["killed"])
	lv.call("dx_city_blast", vc + Vector3(0, 0.5, 0), 4.5, 1.4, side, {})
	if bool(b.call("alive", v)):
		lv.call("dx_city_blast", vc + Vector3(0, 0.5, 0), 4.5, 1.4, side, {})
	await _secs(tree, 0.12)
	await m.call("_shot", "brk_%s_1break" % tag)
	_ok("车打碎了（两炸以内）", not bool(b.call("alive", v)), "道具 %d" % v)
	_ok("车的碰撞没了", was_solid and not bool(lv.call("solid_at", probe)), "之前 %s 之后 %s" % [str(was_solid), str(lv.call("solid_at", probe))])
	await _secs(tree, 0.9)
	await m.call("_shot", "brk_%s_2chain" % tag)
	var st: Dictionary = b.get("stats")
	_ok("车碎了自己又炸了一下（连锁）", int(st["chains"]) >= 1, "连锁 %d、一共打掉 %d 件" % [int(st["chains"]), int(st["killed"]) - k0])
	await _secs(tree, 1.5)
	await m.call("_shot", "brk_%s_3after" % tag)
	# ---- 2. 一节路障：打一节，旁边那节还在
	var j := 0
	var jn := 0
	for i in range(1, n + 1):
		if not bool(b.call("alive", i)) or int(kinds[i]) != DkBreak.LIGHT:
			continue
		var sz := hi[i] - lo[i]
		if sz.y > 2.2 or maxf(sz.x, sz.z) < 2.5:
			continue
		for i2 in [i - 1, i + 1]:
			if i2 >= 1 and i2 <= n and bool(b.call("alive", i2)) and _ctr(b, i2).distance_to(_ctr(b, i)) < 3.6 and _ctr(b, i2).distance_to(_ctr(b, i)) > 2.0:
				j = i
				jn = i2
				break
		if j > 0:
			break
	if _ok("找到一排相邻的路障", j > 0):
		var jc := _ctr(b, j)
		fc.global_position = jc + Vector3(9.0, 5.0, 7.0)
		fc.look_at(jc, Vector3.UP)
		await _secs(tree, 0.4)
		await m.call("_shot", "brk_%s_4barrier_before" % tag)
		lv.call("dx_city_blast", jc + Vector3(0, 0.6, 0), 2.0, 1.0, Vector3.ZERO, {})
		await _secs(tree, 0.2)
		_ok("被打那节碎了、旁边那节还在", not bool(b.call("alive", j)) and bool(b.call("alive", jn)), "%d 碎=%s、%d 在=%s" % [j, str(not bool(b.call("alive", j))), jn, str(bool(b.call("alive", jn)))])
		await _secs(tree, 0.6)
		await m.call("_shot", "brk_%s_5barrier_after" % tag)
	# ---- 3. 叠着的：下面那件碎了，上面那件跟着碎
	var lower := 0
	var upper := 0
	for i in range(1, n + 1):
		if not bool(b.call("alive", i)):
			continue
		for i2 in range(maxi(1, i - 6), mini(n, i + 6) + 1):
			if i2 != i and bool(b.call("alive", i2)) and lo[i2].y > hi[i].y - 1.2 and lo[i2].y < hi[i].y + 0.6 \
					and lo[i2].x < hi[i].x and hi[i2].x > lo[i].x and lo[i2].z < hi[i].z and hi[i2].z > lo[i].z:
				lower = i
				upper = i2
				break
		if lower > 0:
			break
	if _ok("找到叠着的两件", lower > 0, "下 %d 上 %d" % [lower, upper]):
		b.call("smash", lower, _ctr(b, lower) + Vector3(0, -2, 0))
		_ok("下面碎了上面跟着碎", not bool(b.call("alive", upper)))
	await _secs(tree, 0.3)
	print("[brk-check] %s" % str(b.call("stats_text")))
	fc.queue_free()
