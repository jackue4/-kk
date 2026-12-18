extends "res://scripts/xiu_map_selftest.gd"
## 法诀 · 玄冰锥砸地凿小坑的自检（2026-12-02）：`-- --fj-chip [--touch]`（main.gd 的探针表）。
## 2026-12-10 木兰草原 / 沙海古墟下线后只剩涩谷：涩谷的路面挖不动（楼和街边杂物能打坏），凿坑大小没地方量了，
## 现在只查「玄冰锥落地触发破坏（Destruct 爆破 ≥ 1 次）、飞剑不触发」，地面高度变化只打印。进涩谷来一遍：清场、没有目标，
##   1 「天降 + 玄冰锥」落在前面的空地上 → 地面低下去一点（量前后地面高度变化的格子数和最深处）
##   2 「一化三 + 天降 + 玄冰锥」一把落三根 → 只凿一个坑（不连成大窟窿）
##   3 只有飞剑 → 不凿
## 截图 _shots/preview/fj_chip_*.jpg。故意不写 class_name。

const FjStore := preload("res://scripts/fajue/fj_store.gd")
const Destruct := preload("res://scripts/destruct.gd")


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	FjStore.set_own_all(true)
	for mp: String in ["city"]:
		arg = mp
		map_id = mp
		if await enter(3):
			await _steps(mp)
			mgr.call("_finish", true)
			await wait_hub()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _gy(x: float, z: float, hint: float) -> float:
	if level.has_method("floor_at"):
		return float(level.call("floor_at", x, z, hint))
	return float(mgr.call("_floor", x, z, hint))


## 前方 4~16 米、左右 6 米的地面高度（每 0.5 米一格）
func _sample(o: Vector3, f: Vector3) -> Array:
	var r := Vector3(f.z, 0.0, -f.x)
	var out: Array = []
	for i in 25:
		for j in 25:
			var p := o + f * (4.0 + 0.5 * float(i)) + r * (-6.0 + 0.5 * float(j))
			out.append(_gy(p.x, p.z, o.y + 6.0))
	return out


func _diff(a: Array, b: Array) -> Array:
	var n := 0
	var deep := 0.0
	for k in a.size():
		var d := float(a[k]) - float(b[k])
		if d > 0.2:
			n += 1
			deep = maxf(deep, d)
	return [n, deep]


func _cast(chain: Array, wait_s := 1.6) -> void:
	var fj: Node = player.get("fajue")
	FjStore.force(chain, maxi(chain.size(), 3))
	fj.call("reload")
	fj.set("cd", 0.0)
	player.mp = player.mp_max()
	await frames(2)
	fj.call("press")
	await wait(wait_s)


func _steps(mp: String) -> void:
	keep = true
	await hush()
	var f: Vector3 = cam.flat_forward()
	var cases := [
		[["sky", "ice"], "天降玄冰锥落空地：凿一个小坑", 1],
		[["tri", "sky", "ice"], "一把落三根：只凿一处、坑不大", 1],
		[["sword"], "飞剑：不凿", 0],
	]
	if mp == "city":
		# 涩谷路面挖不动：「一把落三根只凿一处」量不出来（三根落在哪随出生点变，扎到车 / 灯杆上就不算落地），这条不跑
		cases.remove_at(1)
		say("涩谷：跳过「一把落三根只凿一处」（路面挖不动，量不出坑；12-10 前在木兰草原 / 沙海古墟量）")
	var k := 0
	for c: Array in cases:
		# 每条换一块没打过的地：往旁边挪 20 米
		var o := player.global_position + Vector3(f.z, 0.0, -f.x) * 20.0
		player.force_ground()
		player.global_position = Vector3(o.x, _gy(o.x, o.z, o.y + 8.0) + 0.05, o.z)
		player.velocity = Vector3.ZERO
		await wait(0.8)
		player.face_now(atan2(-f.x, -f.z))
		cam.snap(atan2(-f.x, -f.z), CameraRig.PITCH_DEFAULT, 8.5)
		await wait(0.3)
		var base := player.global_position
		var h0 := _sample(base, f)
		var b0 := int(Destruct.stat["blasts"])
		await _cast(c[0] as Array, 2.2)
		await wait(0.6)      # 大世界的坑是攒批做的
		k += 1
		if DisplayServer.get_name() != "headless":
			await m.call("_shot", "fj_chip_%s_%d" % [mp, k])
		var h1 := _sample(base, f)
		var dd := _diff(h0, h1)
		var blasts := int(Destruct.stat["blasts"]) - b0
		var want := int(c[2])
		var dig_ok := (int(dd[0]) > 0 and float(dd[1]) < 2.6 and int(dd[0]) < 160) if want > 0 else int(dd[0]) == 0
		var ok := dig_ok
		if mp == "city":
			ok = blasts >= 1 if want > 0 else blasts == 0      # 涩谷路面不凿坑：只看触没触发破坏
		check("%s %s" % [mp, str(c[1])], ok, "地面变低的格子 %d（每格 0.5 米见方）、最深 %.2f 米、爆破 %d 次" % [int(dd[0]), float(dd[1]), blasts])
	keep = false
