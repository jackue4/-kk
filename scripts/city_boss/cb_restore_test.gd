extends Node
## 涩谷打完 Boss 场景复原自检（2026-12-15，通用演出在 boss_kit/bk_restore.gd，把城放回去的是 city_level.dk_reset）：
## `res://scripts/city_boss/boss_test.tscn -- --max-lv --cb-restore-test [--tag=名]`。
## 记下没打过的样子 → 开打 → 拆楼 / 街上的东西 / 掀车 → 人站进塌掉的楼里、打死 → 复原演出 → 逐项对回原样、人没被埋、遗藏在复原后才爆且没埋进楼里 →
## 再拆一次、人跑远 → 不演、直接放回去。截图 cbr_<名>_*，打印 [cb-restore] 后退出。故意不写 class_name。

var m: Node = null
var lv: Node3D = null
var dir: Node = null
var pl: Node3D = null
var fails: Array = []
var _heal := true


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	if _heal and pl != null and is_instance_valid(pl) and not bool(pl.get("dead")):
		(pl.get("melee") as Node).set("hp", 100.0)


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _until(f: Callable, t: float) -> bool:
	var a := 0.0
	while a < t and not bool(f.call()):
		await get_tree().process_frame
		a += get_process_delta_time()
	return bool(f.call())


func _check(ok: bool, what: String) -> void:
	print("[cb-restore] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


## 路口边最近的几栋楼（够大、够高）：[楼号]
func _near_blds(n: int) -> Array:
	var d: Object = lv.world.d
	var got: Array = []
	for b in range(1, int(d.count)):
		if not bool(d.call("is_core", b)):
			continue
		var x0 := float(d.b_box[b * 4] - d.half)
		var z0 := float(d.b_box[b * 4 + 1] - d.half)
		var x1 := float(d.b_box[b * 4 + 2] - d.half + 1)
		var z1 := float(d.b_box[b * 4 + 3] - d.half + 1)
		var h := float(d.b_top[b]) - float(d.b_base[b])
		if x1 - x0 < 12.0 or z1 - z0 < 12.0 or x1 - x0 > 45.0 or z1 - z0 > 45.0 or h < 15.0:
			continue
		got.append([Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5).length(), b])
	got.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) < float(c[0]))
	return got.slice(0, n).map(func(e: Array) -> int: return int(e[1]))


## 把一栋楼的底下几层炸空（够它塌）
func _wreck(b: int) -> void:
	var d: Object = lv.world.d
	var x0 := int(d.b_box[b * 4] - d.half)
	var z0 := int(d.b_box[b * 4 + 1] - d.half)
	var x1 := int(d.b_box[b * 4 + 2] - d.half)
	var z1 := int(d.b_box[b * 4 + 3] - d.half)
	var y := float(d.b_base[b]) + 5.0
	for x in range(x0 + 3, x1 + 1, 8):
		for z in range(z0 + 3, z1 + 1, 8):
			lv.call("dx_city_blast", Vector3(x, y, z), 8.0, 2.0, Vector3.UP, {})
		await get_tree().process_frame


## 现在这座城长什么样（拿来对「放回去了没有」）：楼体采样点的实 / 空、藏掉的街景、车的位置
func _snap(blds: Array) -> Dictionary:
	var d: Object = lv.world.d
	var solid := PackedByteArray()
	for b: int in blds:
		for j in range(int(d.b_box[b * 4 + 1]) - int(d.half), int(d.b_box[b * 4 + 3]) - int(d.half) + 1, 3):
			for i in range(int(d.b_box[b * 4]) - int(d.half), int(d.b_box[b * 4 + 2]) - int(d.half) + 1, 3):
				for y: float in [1.5, 6.5, 12.5]:
					solid.append(1 if bool(lv.call("solid_at", Vector3(i + 0.5, float(d.b_base[b]) + y, j + 0.5))) else 0)
	var cars: Array = []
	for c: Dictionary in lv.world.props._car_st:
		cars.append(c["p"])
	var hid := 0
	for mm: MultiMesh in lv.world.props._hidden:
		hid += (lv.world.props._hidden[mm] as Dictionary).size()
	var zero := 0
	for mm2: MultiMesh in lv.world.props._cells:
		for i in mm2.instance_count:
			if mm2.get_instance_transform(i).basis.get_scale().length_squared() < 1.0e-6:
				zero += 1
	var swapped := 0
	for t: Dictionary in lv.world._tiles_core:
		# 完好的楼格平时挂 _mat_intact（PF-52a），挨过打才换成 DK 材质
		if (t["mi"] as MeshInstance3D).material_override == lv.world._mat_dk:
			swapped += 1
	var rb := 0
	for v: float in (lv.world._rb_pool if lv.world._rb_sparse else lv.world._rubble):      # PF-100 起默认存稀疏格
		if v > -999.0:
			rb += 1
	var cut := 0
	for v2: float in lv.world.cut:
		if v2 < 1.0e5:
			cut += 1
	return {"solid": solid, "cars": cars, "hidden": hid, "zero": zero, "swapped": swapped, "rubble": rb, "cut": cut}


func _diff(a: PackedByteArray, b: PackedByteArray) -> int:
	var n := 0
	for i in a.size():
		n += 1 if a[i] != b[i] else 0
	return n


func _moved(a: Array, b: Array) -> int:
	var n := 0
	for i in a.size():
		n += 1 if (a[i] as Vector3).distance_to(b[i]) > 0.05 else 0
	return n


func _look(yaw: float, pitch: float, z: float) -> void:
	(dir.get("cam") as Node).call("snap", yaw, pitch, z)


func _run() -> void:
	var tag := "d"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	await _until(func() -> bool: return m.get("level") != null and not bool(m.get("_switching")) and (m.get("level") as Node).get_node_or_null("CityBoss") != null, 120.0)
	lv = m.get("level")
	dir = lv.get_node_or_null("CityBoss")
	pl = dir.get("player")
	dir.set("auto", false)
	(dir.get("event") as Node).set("_roll", 1.0e9)
	var cam: Node = dir.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(load("res://scripts/city_boss/cb_selftest.gd") as GDScript).call("to_crossing", lv, pl)
	await _secs(2.0)
	var raid: Node = lv.get("raid")
	_check(raid != null and bool(raid.get("running")), "搜打撤在跑")
	if raid != null:
		raid.set("_credits", -1.0e9)
		for mb: Variant in (raid.get("_mobs") as Array).duplicate():
			if is_instance_valid(mb):
				(raid.get("_mobs") as Array).erase(mb)
				(mb as Node).queue_free()
	var blds := _near_blds(6)
	var d: Object = lv.world.d
	var b0: int = blds[0]
	var bc := Vector3((d.b_box[b0 * 4] + d.b_box[b0 * 4 + 2]) * 0.5 - d.half, d.b_base[b0], (d.b_box[b0 * 4 + 1] + d.b_box[b0 * 4 + 3]) * 0.5 - d.half)
	var yaw := atan2(pl.global_position.x - bc.x, pl.global_position.z - bc.z)
	# 走过来这几秒路过的怪可能已经打碎了点东西（精英的炮会拆楼）：先放回去再记
	var pre := _snap(blds)
	if int(pre["hidden"]) > 0 or int(pre["swapped"]) > 0:
		print("[cb-restore] 开打前怪已经打坏了街景 %d 件、换材质 %d 片，先放回去" % [int(pre["hidden"]), int(pre["swapped"])])
		lv.call("dk_reset")
		await _secs(0.5)
	var s0 := _snap(blds)
	_check(int(s0["hidden"]) == 0 and int(s0["swapped"]) == 0 and (s0["solid"] as PackedByteArray).count(1) > 100, "开打前：没坏过（采样 %d 点，实心 %d）" % [(s0["solid"] as PackedByteArray).size(), (s0["solid"] as PackedByteArray).count(1)])
	_look(yaw, 0.05, 12.0)
	await _secs(0.5)
	await m.call("_shot", "cbr_%s_0before" % tag)
	# ---------- 开打，拆城 ----------
	dir.call("start")
	await _until(func() -> bool: return int(dir.get("state")) == 2, 20.0)
	var boss: Node3D = dir.get("boss")
	for b: int in blds:
		await _wreck(b)
	for i in 10:
		var cp: Vector3 = (s0["cars"] as Array)[i * (s0["cars"] as Array).size() / 10]
		lv.call("dx_city_blast", cp + Vector3(1.0, 0.5, 0.6), 9.0, 1.0, Vector3.UP, {})
	await _secs(7.0)
	var s1 := _snap(blds)
	_check(_diff(s0["solid"], s1["solid"]) > 100 and int(s1["cut"]) >= 3 and int(s1["hidden"]) > 10 and _moved(s0["cars"], s1["cars"]) >= 5 and int(s1["swapped"]) > 0,
			"拆了：采样变了 %d 点、塌 %d 栋、街景藏了 %d 件、车挪了 %d 辆、换材质 %d 片" % [_diff(s0["solid"], s1["solid"]), int(s1["cut"]), int(s1["hidden"]), _moved(s0["cars"], s1["cars"]), int(s1["swapped"])])
	cam.set("lock", null)
	_look(yaw, 0.05, 12.0)
	await m.call("_shot", "cbr_%s_1wreck" % tag)
	# ---------- 打死：Boss 倒在塌掉的楼里，人也站在里面 ----------
	boss.global_position = Vector3(bc.x, float(lv.call("floor_at", bc.x, bc.z)), bc.z)
	pl.global_position = Vector3(bc.x + 2.0, float(lv.call("floor_at", bc.x + 2.0, bc.z + 2.0)) + 0.1, bc.z + 2.0)
	var pk0 := (raid.get("_pickups") as Array).size()
	var dk0: Node = lv.get("dk")
	boss.call("_die")
	_check(await _until(func() -> bool: return int(dir.get("wins")) == 1, 20.0), "打赢")
	_check(await _until(func() -> bool: return dir.get_node_or_null("Restore") != null, 8.0), "复原演出开始")
	var rn: Node = dir.get_node_or_null("Restore")
	_check((raid.get("_pickups") as Array).size() == pk0, "演完之前还没爆遗藏")
	await _secs(1.35)
	await m.call("_shot", "cbr_%s_2out" % tag)
	await _until(func() -> bool: return bool(rn.get("applied")), 5.0)
	print("[cb-restore] 换新用了 %.1f ms" % float((lv.get("dk_city") as Node).get("stats")["reset_ms"]))
	await _secs(0.7)
	await m.call("_shot", "cbr_%s_3in" % tag)
	await _until(func() -> bool: return dir.get_node_or_null("Restore") == null, 6.0)
	await _secs(0.6)
	var s2 := _snap(blds)
	_check(s2["solid"] == s0["solid"], "楼的碰撞和开打前一模一样（差 %d 点）" % _diff(s0["solid"], s2["solid"]))
	_check(int(s2["hidden"]) == 0 and int(s2["zero"]) == int(s0["zero"]) and _moved(s0["cars"], s2["cars"]) == 0, "牌子 / 灯杆 / 树 / 屋顶机组都回来了，车停回原位")
	_check(int(s2["cut"]) == 0 and int(s2["rubble"]) == int(s0["rubble"]) and int(s2["swapped"]) == 0, "没有瓦砾高度、截断，楼换回平时的材质")
	var heaps := 0
	for c: Node in lv.world.get_children():
		heaps += 1 if String(c.name).begins_with("Rubble") else 0
	_check(lv.get("dk") != dk0 and not is_instance_valid(dk0) and heaps == 0, "老的 DK 世界删了、换了新的，瓦砾堆没剩")
	var pk: Variant = lv.get_node_or_null("PkLevel")
	_check(pk == null or (pk.get("opts") as Dictionary)["dk"] == lv.get("dk"), "稳帧套件盯的是新的 DK 世界")
	_check(not is_instance_valid(boss) and dir.get("boss") == null, "倒下的 Boss 一起收掉了")
	_check(not bool(lv.call("solid_at", pl.global_position + Vector3.UP)), "人没被埋在楼里（挪了 %.0f 米）" % pl.global_position.distance_to(bc))
	var got: Array = (raid.get("_pickups") as Array).slice(pk0)
	await _secs(1.8)
	var bad := 0
	for p: Variant in got:
		if is_instance_valid(p) and bool(lv.call("solid_at", (p as Node3D).global_position + Vector3.UP * 0.6)):
			bad += 1
	_check(got.size() >= 15 and bad == 0, "复原完才爆遗藏 %d 件，埋进楼里 %d 件" % [got.size(), bad])
	await m.call("_shot", "cbr_%s_4loot" % tag)
	(load("res://scripts/city_boss/cb_selftest.gd") as GDScript).call("to_crossing", lv, pl)
	_look(yaw, 0.05, 12.0)
	await _secs(1.2)
	await m.call("_shot", "cbr_%s_5after" % tag)
	# ---------- 放回去的城还能再拆；人不在跟前 → 不演、直接放回去 ----------
	dir.call("start")
	await _until(func() -> bool: return int(dir.get("state")) == 2, 20.0)
	for b2: int in blds.slice(0, 2):
		await _wreck(b2)
	await _secs(6.0)
	var s3 := _snap(blds)
	_check(int(s3["cut"]) >= 1 and _diff(s0["solid"], s3["solid"]) > 30, "复原过的楼还能再拆（塌 %d 栋）" % int(s3["cut"]))
	(dir.get("boss") as Node).call("_die")
	await _until(func() -> bool: return int(dir.get("wins")) == 2, 20.0)
	pl.global_position = lv.call("spawn_point")
	await _secs(4.4)
	_check(dir.get_node_or_null("Restore") == null and int(_snap(blds)["cut"]) == 0, "人离 %d 米：不演，直接放回去" % int(Vector2(pl.global_position.x, pl.global_position.z).length()))
	print("[cb-restore] RESULT ", "PASS" if fails.is_empty() else "FAIL %s" % str(fails))
	get_tree().quit()
