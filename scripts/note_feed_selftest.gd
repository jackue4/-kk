extends "res://scripts/xiu_map_selftest.gd"
## 右上角提示队列（击败 / 获得，scripts/vivid/notify_feed.gd）的自检（2026-12-09）：`-- --note-test [--touch]`。
## 进涩谷（测试存档）→ 连着推几条「击败」「获得」→ 截图（排成一列、右对齐在小地图下面、没底图）→
## 查：同名合并成 ×N、条数封顶、最老的先走且一条一条走（相邻离场间隔 ≥ GAP_OUT）、走完清空；真杀一只怪看有没有「击败」。
## 截图 _shots/preview/note_*.jpg。故意不写 class_name。

const NF := preload("res://scripts/vivid/notify_feed.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "city"
	say("右上角提示队列自检：测试存档 %s" % Profile.test_mode())
	if await enter(2):
		await _steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "note_" + tag)


func _steps() -> void:
	keep = true
	await hush()
	var hud: Node = mgr.get("hud")
	var nt: Control = hud.get("_note")
	await wait(4.0)      # 进图时的提示先走完
	var c0 := int(nt.get("n_pushed"))
	hud.call("kill_note", "赤焰狼", 0)
	await wait(0.25)
	hud.call("feed", Items.herb(1), 1)
	await wait(0.25)
	hud.call("kill_note", "赤焰狼", 0)
	await frames(1)
	var txt := str(nt.call("text_of", "kill|赤焰狼|0|"))
	await wait(0.2)
	hud.call("kill_note", "精英·铁背熊", 1)
	await wait(0.25)
	hud.call("feed", InhDefs.copy_item(InhDefs.released_ids(1)[0]), 1)
	await wait(0.25)
	hud.call("kill_note", "张三", 3, "掉落储物袋")
	hud.call("toast", "背包已满（打开背包丢弃、使用，或放进储物戒）", Color(1.0, 0.5, 0.4))      # 杂项提示条：手机上接在队列下面
	var starts := {}
	var tw := 0.0
	await wait(0.45)
	await _shot("1_list")
	check("同名合并：两只赤焰狼 = 一条「×2」", txt.contains("×2") and int(nt.get("n_pushed")) - c0 == 5, "「%s」起了 %d 条" % [txt, int(nt.get("n_pushed")) - c0])
	# 位置：右对齐在小地图右沿、在小地图下面
	var mm: Control = hud.get("minimap")
	var rows: Array = nt.get("_rows")
	var ok_pos := true
	var r_max := 0.0
	for e: Dictionary in rows:
		var rn: Control = e["node"]
		r_max = maxf(r_max, rn.position.x + rn.size.x)
		if mm.position.x < 400.0:      # 2026-12-10 起电脑端小地图也在左上角（raid_hud.LEFT_MAP）
			if rn.position.x < mm.position.x + mm.size.x:
				ok_pos = false      # 手机（12-09）：小地图在左上角，提示队列在右上、不压小地图
		elif rn.position.y < mm.position.y + mm.size.y:
			ok_pos = false
	var want := float(nt.get("anchor").x)
	var vsx: float = hud.get("_root").size.x
	check("右上角：桌面贴小地图右沿排在它下面 / 手机在右上（小地图在左上）", ok_pos and absf(r_max - want) < 4.0 and (mm.position.x < 400.0 or want <= mm.position.x + mm.size.x + 0.5),
			"右沿 %.0f / 锚点 %.0f / 小地图右沿 %.0f / 屏宽 %.0f" % [r_max, want, mm.position.x + mm.size.x, vsx])
	# 依次离场：记下每条开始离场的时刻（从这里一帧帧看，最老那条在 1.6 秒后才到点）
	var shot2 := false
	while nt.call("count") > 0 and tw < 9.0:
		if not shot2 and starts.size() >= 2:
			shot2 = true
			await _shot("2_leaving")
		for e: Dictionary in nt.get("_rows"):
			if float(e["out"]) >= 0.0 and not starts.has(e["node"]):
				starts[e["node"]] = float(Time.get_ticks_msec()) / 1000.0 - float(e["out"])
		await frames(1)
		tw += get_process_delta_time()
	var ts: Array = starts.values()
	var gap_ok := ts.size() >= 4
	for i in range(1, ts.size()):
		if float(ts[i]) - float(ts[i - 1]) < NF.GAP_OUT - 0.04:
			gap_ok = false
	check("一条一条往上走：最老的先走、相邻间隔 ≥ %.2f 秒，走完清空" % NF.GAP_OUT, gap_ok and nt.call("count") == 0, "离场时刻 %s，剩 %d 条" % [str(ts.map(func(x: float) -> String: return "%.2f" % (x - float(ts[0])))), int(nt.call("count"))])
	# 封顶：一口气推 10 条 → 同时亮着的不超过 cap
	for i in 10:
		hud.call("kill_note", "妖兽%d" % i, 0)
		await frames(2)
	var live := 0
	for e: Dictionary in nt.get("_rows"):
		if NF._waiting(e):
			live += 1
	check("封顶：一口气 10 条，亮着的 ≤ %d" % int(nt.get("cap")), live <= int(nt.get("cap")), "亮着 %d 条" % live)
	await wait(0.4)
	await _shot("3_burst")
	await wait(6.0)
	# 真杀一只怪
	var c1 := int(nt.get("n_pushed"))
	var killed := false
	var tm := 0.0
	while get_tree().get_nodes_in_group("air_foes").filter(func(x: Node) -> bool: return x.has_method("_take_raw") and not bool(x.get("boss")) and not bool(x.get("puppet"))).is_empty() and tm < 15.0:
		await wait(0.5)
		tm += 0.5
	for mob: Node in get_tree().get_nodes_in_group("air_foes"):
		if mob is Node3D and is_instance_valid(mob) and mob.has_method("_take_raw") and not bool(mob.get("boss")) and not bool(mob.get("puppet")):
			mob.call("_take_raw", 1e9, Vector3.FORWARD, false)
			killed = true
			break
	await wait(0.8)
	check("真杀一只怪 → 右上角「击败」", not killed or int(nt.get("n_pushed")) > c1, "杀了=%s，新起 %d 条：%s" % [str(killed), int(nt.get("n_pushed")) - c1, str(nt.call("text_of", ""))])
	await _shot("4_kill")
	# 手机底部状态条（12-09）：玩家牌在底部正中、觉醒条有蓄力才浮出来、摆在气血条上面
	var pl: Control = get_tree().get_first_node_in_group("player_plate")
	if bool(hud.get("touch")) and pl != null:
		var vs := pl.get_viewport_rect().size
		var bot_ok := bool(pl.get("bottom")) and absf(pl.position.x + pl.size.x * pl.scale.x * 0.5 - vs.x * 0.5) < 2.0 and pl.position.y + pl.size.y * pl.scale.y > vs.y - 20.0
		check("手机：玩家牌成了底部正中的状态条", bot_ok, "bottom=%s 位置 %s 大小 %s 屏 %s" % [str(pl.get("bottom")), str(pl.position), str(pl.size), str(vs)])
		var air: Node = player.get("air")
		air.set("awaken", 62.0)
		await wait(0.8)
		await _shot("5_awaken")
		var mhud: Node = m.get("hud")
		var vb: Control = mhud.get("_awk_vb")
		check("手机：觉醒蓄力后条浮出来、在气血条上面", vb.visible and vb.modulate.a > 0.9 and vb.position.y < pl.position.y + 28.0 and vb.position.y > pl.position.y - 20.0,
				"显 %s a %.2f 条 y %.0f 牌 y %.0f" % [str(vb.visible), vb.modulate.a, vb.position.y, pl.position.y])
		air.set("awaken", 0.0)
