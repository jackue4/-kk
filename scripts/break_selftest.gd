extends RefCounted
## 渡劫突破自检（2026-12-03）：`-- --hub-shot --break-test [--touch] [--break-quick]`（hub_hall.gd 的 selftest 调 run），打印 [brk]，
## 截图 _shots/preview/brk_*.jpg。走的是主城里的真流程（测试存档）：
##   1 炼气三层修为满、没有筑基丹、灵石 300 → 底部条：送一颗筑基丹（只送一次）、主按钮变「渡劫突破」、材料行里灵石是缺的；点了不起劫
##   2 灵石补够 → 材料行全青；离修炼场很远的地方点主按钮 → 就地起劫（不传送）
##   3 演出逐段截图：升空 / 正面打坐 + 灵气旋涡 / 聚气的一拍 / 劫云压上来 / 渡劫 / 「渡劫成功」四个金字 / 定阶转轮（快转、吊胃口、落定）/ 回到场景
##   4 结算：境界、等级、破境丹、灵石、主角恢复处理、镜头交还
##   5 越级：化神劫（档位 4）强制越级 → 转轮跳上去、金光、四个大字；等级应是化神二层
##   6 大乘劫（档位 7）的正面定妆（灵气最强的一档；大乘上面没有格子，不越级）
## --break-quick：只跑 1 ~ 4。故意不写 class_name：用 load 引用（写坏了不连累主城）。

const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const Items := preload("res://scripts/raid_items.gd")
const Tribulation := preload("res://scripts/tribulation.gd")


static func _shot(hub: Node, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := hub.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	img.resize(960, int(960.0 * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_BILINEAR)
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/brk_%s.jpg" % tag), 0.88)
	print("[shot] brk_", tag)


static func _wait(hub: Node, sec: float) -> void:
	await hub.get_tree().create_timer(sec).timeout


static func _until(hub: Node, cond: Callable, limit: float) -> bool:
	var t := 0.0
	while t < limit:
		if cond.call():
			return true
		await hub.get_tree().process_frame
		t += hub.get_process_delta_time()
	return false


static func _keys(to: int) -> int:
	var n := 0
	for k: String in ["stash", "carry", "ring"]:
		for it: Variant in (Profile.data().get(k, []) as Array):
			if it is Dictionary and str((it as Dictionary).get("kind", "")) == "key" and int((it as Dictionary).get("to", 0)) == to:
				n += 1
	return n


## 存档摆成「realm 境界最后一层、修为正好满」
static func _at_cap(hub: Node, realm: int) -> void:
	Profile.data()["realm"] = realm
	var lv := Prog.top_lv(realm)
	Profile.set_cult(lv, Prog.xp_need(lv))
	hub.player.set_realm(realm, false)


static func _trib(hub: Node) -> Node:
	for c: Node in hub.main.get_children():
		if c.get_script() == Tribulation:
			return c
	return null


static func run(hub: Node) -> void:
	var args := OS.get_cmdline_user_args()
	var pills: Node = hub.main.get_node_or_null("HallPills")
	var player: Node3D = hub.player
	await _wait(hub, 1.5)
	# ---- 1 第一次到瓶颈：送筑基丹；灵石不够，点了不起劫 ----
	for k: String in ["stash", "carry", "ring"]:
		var l: Array = Profile.data()[k]
		for i in range(l.size() - 1, -1, -1):
			if str((l[i] as Dictionary).get("kind", "")) == "key":
				l.remove_at(i)
	Profile.data().erase("gift_key1")
	Profile.data()["lingshi"] = 300
	_at_cap(hub, 0)
	await _wait(hub, 0.8)
	var gifted := _keys(1)
	await _shot(hub, "01_bar_short")
	pills.call("_on_main")
	await _wait(hub, 0.3)
	var started_short := Tribulation.running
	# 再到一次瓶颈不会再送
	for k2: String in ["stash", "carry", "ring"]:
		var l2: Array = Profile.data()[k2]
		for i2 in range(l2.size() - 1, -1, -1):
			if str((l2[i2] as Dictionary).get("kind", "")) == "key":
				l2.remove_at(i2)
	await _wait(hub, 0.4)
	var regift := _keys(1)
	print("[brk] 第一次到瓶颈：送了筑基丹 %d 颗（应为 1）；灵石 300 / 500 时点主按钮起劫=%s（应为 false）；丹没了再等一会儿又送=%d 颗（应为 0）；主按钮「%s」" % [
			gifted, started_short, regift, str(pills.get("_btn").text)])
	# ---- 2 材料齐了：离修炼场很远的地方就地起劫 ----
	Profile.stash().append(Items.key(1))
	Profile.data()["lingshi"] = 5000
	await _wait(hub, 0.5)
	await _shot(hub, "02_bar_ready")
	var p0 := player.global_position
	var btn_ready := str(pills.get("_btn").text)
	pills.call("_on_main")
	await _wait(hub, 0.1)
	var tb := _trib(hub)
	if tb == null:
		print("[brk] 失败：点了「渡劫突破」没有起劫")
		return
	tb.set("demo_auto", 1.0)
	tb.set("demo_leap", 0)
	print("[brk] 材料齐了主按钮「%s」；就地起劫=%s 离原地 %.2f 米（应接近 0，不传送到修炼场）灵石剩 %d（应为 4500）" % [
			btn_ready, Tribulation.running, Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length(), Profile.lingshi()])
	await _film(hub, tb, "a")
	var cu := Profile.cult(Profile.realm())
	print("[brk] 渡劫后：存档境界 %d（应为 1）等级 %d（应为 4 = 筑基一层）筑基丹剩 %d（应为 0）主角恢复处理=%s 镜头交还=%s 主角境界 %s" % [
			Profile.realm(), int(cu[0]), _keys(1), player.process_mode == Node.PROCESS_MODE_INHERIT, hub.cam.cine_k <= 0.001, str(player.realm["name"])])
	if args.has("--break-quick"):
		return
	# ---- 5 越级：化神劫强制越级 ----
	await _wait(hub, 1.0)
	_at_cap(hub, 3)
	Profile.stash().append(Items.key(4))
	Profile.data()["lingshi"] = 9000000
	await _wait(hub, 0.4)
	pills.call("_on_main")
	await _wait(hub, 0.1)
	tb = _trib(hub)
	if tb == null:
		print("[brk] 失败：化神劫没有起")
		return
	tb.set("demo_auto", 1.0)
	tb.set("demo_leap", 1)
	await _film(hub, tb, "b")
	cu = Profile.cult(Profile.realm())
	print("[brk] 越级：存档境界 %d（应为 4）等级 %d（应为 14 = 化神二层）" % [Profile.realm(), int(cu[0])])
	# ---- 6 大乘劫：灵气最强的一档 ----
	await _wait(hub, 1.0)
	_at_cap(hub, 6)
	Profile.stash().append(Items.key(7))
	await _wait(hub, 0.4)
	pills.call("_on_main")
	await _wait(hub, 0.1)
	tb = _trib(hub)
	if tb == null:
		print("[brk] 失败：大乘劫没有起")
		return
	tb.set("demo_auto", 1.0)
	tb.set("demo_leap", 1)
	await _film(hub, tb, "c")
	cu = Profile.cult(Profile.realm())
	print("[brk] 大乘：存档境界 %d（应为 7）等级 %d（应为 22，大乘不越级）" % [Profile.realm(), int(cu[0])])


## 一场雷劫从头拍到尾（tag = 这一场的前缀）
static func _film(hub: Node, tb: Node, tag: String) -> void:
	var tref: WeakRef = weakref(tb)
	var alive := func() -> bool: return tref.get_ref() != null
	var t0 := Time.get_ticks_msec()
	for at: Array in [[0.7, "10_rise"], [1.45, "11_turn"], [2.05, "12_front"], [2.75, "13_beat"], [3.7, "14_cloud"], [5.2, "15_play"]]:
		await _until(hub, func() -> bool: return not alive.call() or float(tb.get("_t")) >= float(at[0]), 8.0)
		if not alive.call():
			return
		await _shot(hub, "%s%s" % [tag, at[1]])
	await _until(hub, func() -> bool: return not alive.call() or int(tb.get("_done")) >= 2, 10.0)
	if alive.call():
		await _shot(hub, "%s16_block" % tag)
	await _until(hub, func() -> bool: return not alive.call() or int(tb.get("_phase")) >= 2, 30.0)
	if not alive.call():
		return
	await _wait(hub, 0.55)
	await _shot(hub, "%s20_success" % tag)
	await _wait(hub, 0.5)
	await _shot(hub, "%s21_success2" % tag)
	await _until(hub, func() -> bool: return not alive.call() or int(tb.get("_phase")) >= 3, 5.0)
	var reel: Node = tb.get("_reel") if alive.call() else null
	if reel == null:
		return
	var rref: WeakRef = weakref(reel)
	await _wait(hub, 0.6)
	await _shot(hub, "%s30_spin" % tag)
	await _wait(hub, 1.5)
	await _shot(hub, "%s31_slow" % tag)
	await _until(hub, func() -> bool: return rref.get_ref() == null or int(reel.get("_st")) >= 1, 6.0)
	await _wait(hub, 0.15)
	await _shot(hub, "%s32_tease" % tag)
	await _until(hub, func() -> bool: return rref.get_ref() == null or int(reel.get("_st")) >= 5, 4.0)
	for at2: Array in [[0.1, "33_land"], [0.42, "34_land2"], [0.9, "35_title"], [1.5, "36_hold"]]:
		await _until(hub, func() -> bool: return rref.get_ref() == null or float(reel.get("_lt")) >= float(at2[0]), 4.0)
		if rref.get_ref() == null:
			break
		await _shot(hub, "%s%s" % [tag, at2[1]])
	await _until(hub, func() -> bool: return rref.get_ref() == null, 6.0)
	await _wait(hub, 0.2)
	await _shot(hub, "%s40_back" % tag)
	await _until(hub, func() -> bool: return not alive.call(), 6.0)
	await _wait(hub, 0.6)
	await _shot(hub, "%s41_ground" % tag)
	print("[brk] 这一场（%s）从起劫到落地 %.1f 秒" % [tag, float(Time.get_ticks_msec() - t0) / 1000.0])
