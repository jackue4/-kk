extends RefCounted
## 雷神宙斯走查分片 lz48_rfilm（2026-12-14 全远程重构）：不判 PASS / FAIL，只连拍 —— 每招从按下起每隔几十毫秒一张，拼图看画面。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_rfilm --timeout=600 -- --tsb-show=yujian --tsb-only=lz48_rfilm --touch [--lz-film=m1,e,z,q,r,ae,az,aq,chg] [--lz-film-step=0.05] [--lz-film-dist=9] [--tsb-side]
##   （不带 --lz-film = 全拍；再加 --gl 看手机那套渲染）
## 连拍存 _shots/preview/tsb_yujian_rf_<招>_<序号>.jpg；拼图：python -I _tasks/inherit/leishen_zeus/tools/rng_sheet.py _rf_e_ rf_e 4
## 三根木桩都在场（看大面积）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var m1: Variant
var _only: Array = []
var _step := 0.05
var _dist := 9.0


func _now() -> float:
	return float(kit.now()) if kit != null and is_instance_valid(kit) else float(Time.get_ticks_msec()) / 1000.0


func _want(k: String) -> bool:
	return _only.is_empty() or _only.has(k)


func _stage(dist: float, aw: bool) -> bool:
	for act: String in ["attack", "move_back", "move_forward", "move_left", "move_right"]:
		Input.action_release(act)
	s.call("_reset")
	if not aw and float(player.air.awake_t) > 0.0:
		player.air.end_awaken()      # 上一条是觉醒版：先收掉觉醒，不然这一条量到的还是觉醒招
		await s.call("wait", 0.3)
	if not await w._keep(aw):
		return false
	kit = w.kit
	m1 = (kit._mods as Dictionary).get("m1")
	s.call("_reset")
	s.call("_park", dist)
	var t0 := _now()
	while _now() - t0 < 0.4:
		await s.get_tree().process_frame
	return true


## E 的那一条顺带拍联动：门开着接普攻，3.1 秒再按一次 E 放神罚炮
func _combo_e() -> Callable:
	var st := {"n": 0, "e2": false}
	return func(t: float) -> void:
		if t > 1.3 and t < 2.9 and (int(m1.seg()) < 0 or bool(m1._free())) and int(st["n"]) < 4:
			player.air.press_attack()
			st["n"] = int(st["n"]) + 1
		if t >= 3.1 and not bool(st["e2"]):
			st["e2"] = true
			kit.call("press", 0)


## 从现在起拍 sec 秒，每 _step 秒一张；each（可空）每帧调一次（传已经过去的秒数）
func _film(name: String, sec: float, each := Callable()) -> void:
	var t0 := _now()
	var next := 0.0
	var n := 0
	var w0 := Time.get_ticks_msec()
	while _now() - t0 < sec and Time.get_ticks_msec() - w0 < int((sec * 4.0 + 3.0) * 1000.0):
		var t := _now() - t0
		if each.is_valid():
			each.call(t)
		if t >= next:
			next += _step
			n += 1
			await s.call("snap", "rf_%s_%02d" % [name, n])
		else:
			await s.get_tree().process_frame
	s.call("flush")
	w._say("lz48 rfilm %s：%d 张（%.2f 秒）" % [name, n, sec])


func run(wk: Variant) -> void:
	w = wk
	s = w.s
	player = w.player
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--lz-film="):
			_only = Array(a.trim_prefix("--lz-film=").split(","))
		elif a.begins_with("--lz-film-step="):
			_step = maxf(float(a.trim_prefix("--lz-film-step=")), 0.016)
		elif a.begins_with("--lz-film-dist="):
			_dist = float(a.trim_prefix("--lz-film-dist="))
	await w._equip(99, 4)
	if _want("m1"):
		if await _stage(_dist, false):
			# 连点五下：能接下一段就按
			var st := {"n": 0}
			await _film("m1", 3.0, func(_t: float) -> void:
				var k := int(st["n"])
				if k < 5 and (k == 0 or (int(m1.seg()) == k - 1 and bool(m1._free()))):
					player.air.press_attack()
					st["n"] = int(st["n"]) + 1)
	if _want("chg"):
		if await _stage(_dist, false):
			Input.action_press("attack")
			player.air.press_attack()
			var st2 := {"up": false}
			await _film("chg", 2.2, func(t: float) -> void:
				if t >= 1.0 and not bool(st2["up"]):
					st2["up"] = true
					Input.action_release("attack")
					kit.call("m1_release"))
	for i in 4:
		var tag: String = ["e", "z", "q", "r"][i]
		if _want(tag):
			if await _stage(3.5 if i == 1 else _dist, false):
				kit.call("press", i)
				await _film(tag, [5.0, 2.8, 3.2, 4.0][i], _combo_e() if i == 0 else Callable())
	for i in 3:
		var tag2: String = ["ae", "az", "aq"][i]
		if _want(tag2):
			if await _stage(3.5 if i == 1 else _dist, true):
				kit.call("press", i)
				await _film(tag2, [5.0, 3.0, 3.6][i], _combo_e() if i == 0 else Callable())
	if _want("ar"):
		if await _stage(_dist, true):
			kit.call("press", 3)
			await _film("ar", 8.0)
	for act: String in ["attack"]:
		Input.action_release(act)
