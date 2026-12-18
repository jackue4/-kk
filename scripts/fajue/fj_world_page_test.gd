extends "res://scripts/xiu_map_selftest.gd"
## 法诀 · 大世界里开法诀页的自检（2026-12-02）：`-- --fj-wpage [--touch]`（main.gd 的探针表）。
##   进涩谷 → 背包下面有「法诀」圆钮（截图）→ 点开：单人局暂停 / 连着常驻世界不暂停、局内 HUD 收起（截图）→ 换一枚诀位 → 关掉：
##   不再暂停、HUD 回来、主角身上的诀链当场换了（下一道法术跟着变）。截图 _shots/preview/fj_wpage_*.jpg。故意不写 class_name。

const FjStore := preload("res://scripts/fajue/fj_store.gd")


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "city"
	Profile.data()["fajue"] = {}      # 测试档：见面礼（飞剑 ×2、玄冰锥、一化三、穿云、回旋）
	FjStore.set_chain(["tri", "sword", "ice", "", ""], true)
	if await enter(3):
		await _steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "fj_wpage_" + tag)


func _steps() -> void:
	keep = true
	await hush()
	await wait(1.0)
	var hud: Node = mgr.get("hud")
	var btn: Button = hud.get("_fj_btn")
	check("背包下面有「法诀」钮", btn != null and btn.visible, "位置 %s" % (str(btn.position) if btn != null else "没有"))
	await _shot("1_button")
	var fj: Node = player.get("fajue")
	var g0 := str(fj.call("next_glyph"))
	btn.emit_signal("pressed")
	await wait(1.2)
	var page: Control = hud.get("_fj_open")
	# 2026-12-10 常驻世界：进涩谷就连着世界（net_on），世界照走不暂停（raid_hud.open_fajue 的 no_pause）；连不上的单人局才暂停
	var want_pause := not bool(mgr.call("net_on"))
	check("点开：页开着、%s、局内 HUD 收起" % ("单人局暂停" if want_pause else "连着世界不暂停"), page != null and get_tree().paused == want_pause and not bool(hud.get("visible")),
			"页 %s 暂停 %s（应为 %s）HUD 可见 %s" % [str(page != null), str(get_tree().paused), str(want_pause), str(hud.get("visible"))])
	await _shot("2_page")
	await wait(7.0)
	await _shot("2b_loaded")      # 载入页揭开后的整页（12-04 查「法诀界面变糊」：场景外虚化不许糊到页面自己的台子）
	# 把头一个诀位换成玄冰锥（见面礼里有一枚、诀链里已经排着一枚 → 拦住），再换成穿云
	page.call("_take", 0)
	page.call("_take", 2)
	page.call("_put", 0, "ice")
	await wait(0.3)
	var ch: Array = page.get("chain")
	page.call("close")
	await wait(0.6)
	var c2 := FjStore.chain(player.realm_idx)
	var g1 := str(fj.call("next_glyph"))
	check("关掉：不暂停、HUD 回来、诀链当场换上", not get_tree().paused and bool(hud.get("visible")) and str(c2[0]) == "ice" and hud.get("_fj_open") == null,
			"页上 %s → 存档 %s，下一道 %s → %s" % [str(ch), str(c2), g0, g1])
	# U 键也能开
	var ev := InputEventAction.new()
	ev.action = "fajue_page"
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(0.8)
	var p2: Variant = hud.get("_fj_open")
	check("键盘 U 也能开", p2 != null, "")
	if p2 != null:
		(p2 as Node).call("close")
		await wait(0.5)
	keep = false
