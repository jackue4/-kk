extends "res://_tasks/promo/shots/h_common.gd"
## 图鉴：主城点「图鉴」→ 载入页 → 星空里的古卷亮相 → 连翻到神卷、化龙新卡入册（凝 / 落 / 印）
## → 点书签连翻（天卷两张新卡接着入册）→ 回神卷点化龙拿到面前把玩（视差 / 拖着转 / 点一下自转）。

const NEW_IDS := ["hualong", "jiuxiao_yinlei", "zhoutian_xingpan"]


func setup_profile() -> void:
	_h_load()
	Store.call("data")
	var roster: Array = Defs.get_script_constant_map()["ROSTER"]
	var i := 0
	for e: Dictionary in roster:
		i += 1
		var id := str(e["id"])
		var t := int(e["tier"])
		# 收了大半：凡 / 灵 / 玄基本齐，天阶缺两枚，神阶缺一枚（留剪影）
		var have := true
		if t <= 2:
			have = i % 7 != 0
		elif t == 3:
			have = i % 4 != 0
		elif t == 4:
			have = id != "chaohuang_fenhai"
		if NEW_IDS.has(id):
			have = true
		if have and not bool(Store.call("is_owned", id)):
			Store.call("grant", id, 1 + (i * 5) % 14, i % 4, false)
	Store.call("grant", "hualong", 12, 2, true)
	Store.call("clear_all_new")
	var own: Dictionary = (Store.call("data") as Dictionary)["owned"]
	for id2: String in NEW_IDS:
		(own[id2] as Dictionary)["new"] = true
		(own[id2] as Dictionary).erase("in")
	say("图鉴种子：拥有 %d 枚" % int(Store.call("collect_count")))


func book() -> Control:
	return (ui.get("page") as Object).get("_book") as Control


func page() -> Control:
	return ui.get("page") as Control


func wait_idle(t := 12.0) -> void:
	await wait(0.1)
	await wait_until(func() -> bool: return not bool(book().call("busy")), t)


func slot_pos(id: String) -> Vector2:
	var sx: Dictionary = book().call("_slot_xf", id)
	if not bool(sx["ok"]):
		return Vector2(-1, -1)
	return page().get_global_transform_with_canvas() * (book().call("to_ui", (sx["xf"] as Transform3D).origin) as Vector2)


func tab(t: int) -> void:
	var btns: Array = page().get("_tab_btns")
	var b: Button = btns[t]
	await m_move(ctl_center(b) + Vector2(60, 30))
	await glide(ctl_center(b) + Vector2(60, 30), ctl_center(b), 0.25)
	await wait(0.15)
	await click_ctl(b)


func run() -> void:
	await wait(2.5)
	clip("h_cx_open")
	await wait(1.0)
	await open_from_hud("_codex_btn")
	if ui == null:
		return
	await wait_until(func() -> bool: return bool(book().get("built")) and bool(book().get("shown")), 30.0)
	say("book shown (clip帧 %d) spread=%s pending=%s" % [_mf - _clip_f0, str(book().get("spread")), str(book().call("pending_spread"))])
	await wait_idle()
	say("riffle done (clip帧 %d) spread=%s entry_left=%s" % [_mf - _clip_f0, str(book().get("spread")), str(book().call("entry_left"))])
	await wait_until(func() -> bool: return int(book().call("entry_left")) == 0, 8.0)
	await wait(2.0)
	clip("h_cx_marks")
	await wait(0.5)
	await tab(0)
	await wait_idle()
	await wait(1.0)
	await tab(3)
	await wait_idle()
	say("天卷 (clip帧 %d) entry_left=%s" % [_mf - _clip_f0, str(book().call("entry_left"))])
	await wait_until(func() -> bool: return int(book().call("entry_left")) == 0, 10.0)
	await wait(1.6)
	await tab(1)
	await wait_idle()
	await wait(0.8)
	await tab(4)
	await wait_idle()
	await wait(1.2)
	clip("h_cx_inspect")
	await wait(0.5)
	var sp := slot_pos("hualong")
	say("hualong slot at %s" % str(sp))
	await m_move(sp + Vector2(120, 90))
	await glide(sp + Vector2(120, 90), sp, 0.4)
	await wait(0.2)
	await click(sp, 0.06)
	await wait(1.6)
	say("inspect=%s rect=%s" % [str(book().call("inspect_id")), str(book().call("inspect_rect"))])
	# 视差：指针在书上慢慢划（右边是批注笺，别划上去）
	var r: Rect2 = book().call("inspect_rect")
	var c := page().get_global_transform_with_canvas() * r.get_center()
	await glide(sp, Vector2(200, 200), 1.2)
	await glide(Vector2(200, 200), Vector2(980, 760), 1.8)
	await glide(Vector2(980, 760), Vector2(220, 720), 1.6)
	await glide(Vector2(220, 720), c + Vector2(-60, 0), 1.0)
	await wait(0.3)
	# 按着卡拖：转过去看卡背再转回来
	var a := c + Vector2(-60, 0)
	await m_btn(a, true)
	await glide(a, a + Vector2(260, -20), 1.1, true)
	await glide(a + Vector2(260, -20), a + Vector2(-120, 30), 1.4, true)
	await m_btn(a + Vector2(-120, 30), false)
	await wait(1.4)
	# 点一下：自转一圈
	await click(c, 0.05)
	await wait(2.4)
	clip("h_cx_close")
	await wait(0.3)
	await press("ui_cancel")
	await wait(1.6)
	clip_end()
