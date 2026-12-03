extends "res://_tasks/promo/shots/h_common.gd"
## 启灵十连：十张卡从天而降 → 围成弧自转变形态 → 依次揭晓，神阶挑出来单独翻（神品降世）。
## 参数：--h-gods=1|2（要几张神阶，缺省 1，其中一张是化龙新得）、--h-tease=（缺省随它演）

var _gods := 1
var _tease := ""


func setup_profile() -> void:
	_h_load()
	for a: String in args:
		if a.begins_with("--h-gods="):
			_gods = int(a.get_slice("=", 1))
		elif a.begins_with("--h-tease="):
			_tease = a.get_slice("=", 1)
	var h: Dictionary = Store.call("data")
	(h["owned"] as Dictionary).erase("hualong")
	h["bound"] = ""
	h["eq"] = ""
	h["draws"] = 237
	# 神阶平时 0.35%：把「距上次神阶」摆到软保底区间（第 170 抽起每抽 +3%），这一轮十连里自然会出一张；第二张要靠种子找
	(h["pity"] as Dictionary)["since_top"] = 176
	(h["pity"] as Dictionary)["since_hi"] = 3
	var ms: Dictionary = h["mats"]
	ms["shougu"] = 2400
	ms["lingjing"] = 600
	ms["guhun"] = 0


func _ok(res: Array) -> bool:
	var n4 := 0
	var n3 := 0
	var n2 := 0
	var n0 := 0
	var hl := false
	var hl_at := -1
	var ids := {}
	for j in res.size():
		var r: Dictionary = res[j]
		var t := int(r["tier"])
		ids[str(r["id"])] = true
		if t >= 4:
			n4 += 1
			if str(r["id"]) == "hualong":
				hl = true
				hl_at = j
		elif t == 3:
			n3 += 1
		elif t == 2:
			n2 += 1
		elif t == 0:
			n0 += 1
	# 神阶张数对、有化龙（落在弧的中段）、天阶至少一张、玄阶两张以上、凡阶别太多、十张基本不重样
	return n4 == _gods and hl and hl_at >= 3 and hl_at <= 7 and n3 >= (2 if _gods == 1 else 1) and n3 <= 3 and n2 >= 2 and n0 <= 4 and ids.size() >= 9


func run() -> void:
	await wait(2.5)
	await open_from_hud("_draw_btn")
	if ui == null:
		return
	var pg: Control = ui.get("page")
	var stg: Object = pg.get("_scene")
	await wait_until(func() -> bool: return bool(stg.get("built")), 20.0)
	await wait(2.5)
	var sd := seed_ten(_ok)
	say("seed=%d gods=%d tease=%s" % [sd, _gods, _tease])
	if sd < 0:
		say("!! 没找到合适的种子")
		return
	pg.set("force_tease", _tease)
	hide_skip_hint(pg)
	Store.call("seed_rng", sd)
	clip("h_d10_idle")
	await wait(2.5)
	clip("h_d10_pull")
	await wait(0.5)
	await click_ctl(pg.call("btn", 10) as Button)
	await wait(0.5)
	var res: Array = pg.get("_results")
	say("state=%s results=%s" % [str(pg.call("state")), res_text(res)])
	var last_ph := ""
	var n := 150 * FPS
	while n > 0 and str(pg.call("state")) != "result":
		var ph := str(pg.get("_phase"))
		if ph != last_ph:
			say("phase %s  (clip帧 %d)" % [ph, _mf - _clip_f0])
			last_ph = ph
		await process_frame
		n -= 1
	say("result  (clip帧 %d)  teases=%s" % [_mf - _clip_f0, str(pg.call("teases"))])
	await wait(4.5)
	clip("h_d10_result")
	# 结果页：挨个点神阶 / 天阶那几张（卡自转一圈 + 顶上报名字）
	var order: Array = []
	for j in res.size():
		if int(res[j]["tier"]) >= 4:
			order.append(j)
	for j in res.size():
		if int(res[j]["tier"]) == 3:
			order.append(j)
	await wait(0.8)
	for j: int in order:
		var rc: Rect2 = stg.call("card_rect", j)
		if rc.size.x < 1.0:
			continue
		await click(rc.get_center(), 0.06)
		await wait(1.6)
	await wait(1.5)
	clip_end()
