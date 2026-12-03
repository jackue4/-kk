extends "res://_tasks/promo/shots/h_common.gd"
## 启灵单抽：主城点「启灵」→ 星界 → 启灵一次 → 天门 / 远处飞来的卡 / 吊胃口 → 神阶「化龙」新得。
## 参数：--h-tease=miss_flip|flip|none（缺省 miss_flip）、--h-tier=4、--h-id=hualong

var _tease := "miss_flip"
var _tier := 4
var _id := "hualong"


func setup_profile() -> void:
	_h_load()
	for a: String in args:
		if a.begins_with("--h-tease="):
			_tease = a.get_slice("=", 1)
		elif a.begins_with("--h-tier="):
			_tier = int(a.get_slice("=", 1))
		elif a.begins_with("--h-id="):
			_id = a.get_slice("=", 1)
	var h: Dictionary = Store.call("data")           # 发见面礼
	# 见面礼的化龙拿掉：这一抽抽到的化龙才是「新得」
	(h["owned"] as Dictionary).erase("hualong")
	h["bound"] = ""
	h["eq"] = ""
	h["draws"] = 23
	var ms: Dictionary = h["mats"]
	ms["shougu"] = 2400
	ms["lingjing"] = 600
	ms["guhun"] = 0


func run() -> void:
	await wait(2.5)
	say("hub ready, hud dock: %s" % str((hud.get("_draw_btn") as Button).get_global_rect()))
	clip("h_d1_enter")
	await wait(1.2)
	await open_from_hud("_draw_btn")
	if ui == null:
		return
	var pg: Control = ui.get("page")
	await wait_until(func() -> bool: return bool((pg.get("_scene") as Object).get("built")), 20.0)
	await wait(3.0)
	clip_end()
	var sd := seed_one(_tier, _id)
	say("seed=%d tier=%d id=%s tease=%s" % [sd, _tier, _id, _tease])
	pg.set("force_tease", _tease)
	hide_skip_hint(pg)
	Store.call("seed_rng", sd)
	clip("h_d1_pull")
	await wait(0.6)
	await click_ctl(pg.call("btn", 1) as Button)
	await wait(0.5)
	say("state=%s results=%s" % [str(pg.call("state")), res_text(pg.get("_results"))])
	await wait_until(func() -> bool: return str(pg.call("state")) == "result", 60.0)
	say("result at")
	await wait(4.0)
	clip("h_d1_hold")
	# 结果页：按着卡拖一拖（卡跟着歪），再松手
	var rc: Rect2 = (pg.get("_scene") as Object).call("card_rect_final", 0)
	var c := rc.get_center()
	await m_move(c)
	await m_btn(c, true)
	await glide(c, c + Vector2(rc.size.x * 0.45, -rc.size.y * 0.2), 0.9, true)
	await glide(c + Vector2(rc.size.x * 0.45, -rc.size.y * 0.2), c + Vector2(-rc.size.x * 0.4, rc.size.y * 0.25), 1.2, true)
	await glide(c + Vector2(-rc.size.x * 0.4, rc.size.y * 0.25), c + Vector2(40, 40), 0.8, true)
	await m_btn(c + Vector2(40, 40), false)
	await wait(2.0)
	clip_end()
