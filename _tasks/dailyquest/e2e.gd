extends SceneTree
## QUEST-01 端到端：真服务端（e2e_server.mjs）+ 真主场景。大厅入口 → 手机 → 任务页 → 全部领取 → 选传承 → 都市计划领任务、领奖、模拟买典藏、挑赠礼 → 进涩谷看局内追踪条。
## 先起服，再：python -I _tasks/trailer/run_hidden.py . _shots/dqe2e --resolution 1600x900 -s res://_tasks/dailyquest/e2e.gd -- --xiuxian-desktop --server=http://127.0.0.1:2611 --debug-player=quest [--tag=e2e] [--touch]
## 图：_shots/preview/dq_<tag>_*.jpg，最后一行 [dq] PASS / FAIL。
const Profile := preload("res://scripts/raid_profile.gd")
const D := preload("res://scripts/dailyquest/dq_data.gd")
const S := preload("res://scripts/season/sp_data.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")

var _tag := "e2e"
var _bad := 0
var _m: Node


func _initialize() -> void:
	_run.call_deferred()


func _need(ok: bool, what: String) -> void:
	print("[dq] ", "ok   " if ok else "FAIL ", what)
	if not ok:
		_bad += 1


func _secs(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func _until(f: Callable, secs: float, what: String) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while not bool(f.call()):
		if Time.get_ticks_msec() > end:
			_need(false, "等不到：" + what)
			return false
		await process_frame
	_need(true, what)
	return true


func _snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.resize(1600, 1600 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/dq_%s_%s.jpg" % [_tag, nm], 0.88)


## 帧时：打印 [中位, p95, 最慢] 毫秒和绘制调用
func _frames(nm: String, secs: float) -> void:
	var v: Array[float] = []
	var calls := 0
	var last := Time.get_ticks_usec()
	var end := last + int(secs * 1e6)
	while last < end:
		await process_frame
		var now := Time.get_ticks_usec()
		v.append(float(now - last) / 1000.0)
		last = now
		calls = maxi(calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	v.sort()
	print("[dq] 帧时 %s 中位 %.1f p95 %.1f 最慢 %.1f 毫秒，绘制调用 %d，%d 帧" % [nm, v[v.size() / 2], v[int(v.size() * 0.95)], v[-1], calls, v.size()])


func _finish() -> void:
	print("[dq] %s %s" % ["PASS" if _bad == 0 else "FAIL", _tag])
	quit(1 if _bad else 0)


## 都市计划整条线走一遍，每一步都等服务端的回执
func _season(ctl: Node) -> void:
	ctl.call("open_season")
	await _frames("打开都市计划", 1.4)
	await _frames("都市计划停着", 2.0)
	var p: Node = ctl.get("quests")
	_need(p != null and S.page_open, "从大厅进了都市计划")
	if p == null:
		return
	var idle := func() -> bool: return str(p.get("_wait")) == ""
	await _shut(p)
	await _snap("season")
	(p.get("_sec") as Node).call("scroll_to", 60)
	await _frames("拖到六十级", 1.2)
	(p.get("_sec") as Node).call("home")
	for i in [1, 2, 0]:
		p.call("tap", "tab%d" % i)
		await _frames("切页 %d" % i, 1.0)
	var s := S.state()
	var was := [int(s["lv"]), int(s["wk"]), int(Profile.diamonds()), S.tasks_ready(s)]
	_need(int(was[3]) > 0 and S.claimable(s) > 0, "%d 级，任务能领 %d 条，奖励能领 %d 格" % [was[0], was[3], S.claimable(s)])
	p.call("tap", "tab1")
	await _secs(0.4)
	p.call("tap", "all")
	await _until(func() -> bool: return bool(idle.call()) and S.tasks_ready(S.state()) == 0, 6.0, "任务经验到账")
	_need(int(S.state()["wk"]) > int(was[1]), "本周经验 %d → %d" % [was[1], int(S.state()["wk"])])
	await _secs(1.2)
	await _shut(p)
	p.call("tap", "tab0")
	p.call("tap", "all")
	await _until(func() -> bool: return bool(idle.call()) and S.claimable(S.state()) == 0, 8.0, "普通档一口气领完")
	_need(int(Profile.diamonds()) >= int(was[2]) + 100, "星钻 %d → %d" % [was[2], Profile.diamonds()])
	await _secs(1.4)
	await _snap("season_gain")
	await _shut(p)
	# 模拟买典藏
	var lv := int(S.state()["lv"])
	_need(int(S.state()["pay"]) == 1, "本机服能模拟付款")
	p.call("tap", "shop")
	await _secs(1.0)
	await _snap("season_shop")
	p.call("tap", "buy:max")
	await _until(func() -> bool: return bool(idle.call()) and is_instance_valid(p.get("_modal")), 6.0, "下单回来了")
	await _secs(0.5)
	await _snap("season_pay")
	var bill: Dictionary = p.get("_modal").get("_bill")
	(p.get("_modal") as Node).emit_signal("done", "pay", [str(bill["id"]), str(bill["sku"])])
	await _until(func() -> bool: return int(S.state()["tier"]) == 2 and bool(idle.call()), 6.0, "典藏解锁")
	_need(int(S.state()["lv"]) == mini(lv + 10, 60), "等级 %d → %d" % [lv, int(S.state()["lv"])])
	await _secs(1.4)
	await _snap("season_unlock")
	await _shut(p)
	p.call("tap", "tab0")
	p.call("tap", "all")
	await _until(func() -> bool: return bool(idle.call()) and S.claimable(S.state()) == 0, 8.0, "进阶档补领完")
	await _secs(1.2)
	await _shut(p)
	# 赠礼
	var id := str((S.theme(int(S.state()["s"]))["gifts"] as Array)[1][0])
	var n := int(Store.cnt(id))
	p.call("tap", "tab2")
	await _secs(1.4)
	p.call("ask", {"op": "gift", "season": int(S.state()["s"]), "id": id}, "gift", Vector2(800, 450))
	await _until(func() -> bool: return str(S.state()["gift"]) == id and bool(idle.call()), 6.0, "赠礼到手")
	await _secs(1.8)
	await _snap("season_gift")
	_need(int(Store.cnt(id)) == n + 4, "%s %d → %d 份" % [id, n, Store.cnt(id)])
	await _shut(p)
	p.call("shut", false, true)
	await _secs(0.4)
	_need(not S.page_open, "都市计划收干净")


func _shut(p: Node) -> void:
	for i in 3:
		if is_instance_valid(p.get("_modal")):
			(p.get("_modal") as Node).call("shut")
		await _secs(0.5)


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
	create_timer(125.0, true, false, true).timeout.connect(func() -> void:
		_need(false, "超时")
		_finish())
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	await _until(func() -> bool: return current_scene != null, 20.0, "主场景")
	_m = current_scene
	if not await _until(func() -> bool: return Profile.is_remote() and Profile.remote_ready() and bool(_m.get("_room_navigation")) and not bool(_m.get("_switching")), 70.0, "进学院、档案到位"):
		await _snap("stuck")
		_finish()
		return
	await _secs(3.0)
	await _snap("lobby")
	await _frames("学院", 2.0)
	var ctl := _m.find_child("Phone", true, false)
	_need(ctl != null and D.news() and int(D.state()["pot"][0]) > 0, "昨天没领的进了存钱罐，红点亮着")
	ctl.call("open_phone")
	await _secs(1.0)
	await _snap("phone")
	await _frames("手机开着", 1.5)
	if OS.get_cmdline_user_args().has("--time-load"):
		var t0 := Time.get_ticks_usec()
		var page: GDScript = load("res://scripts/dailyquest/dq_page.gd")
		var t1 := Time.get_ticks_usec()
		var one: Node = page.new()
		root.add_child(one)
		var t2 := Time.get_ticks_usec()
		await process_frame
		await process_frame
		print("[dq] 帧时 读脚本 %.1f 建页 %.1f 头两帧 %.1f 毫秒" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (Time.get_ticks_usec() - t2) / 1000.0])
		one.queue_free()
		await _secs(0.3)
	(ctl.get("phone") as Node).call("tap", "app_quest")
	await _frames("打开任务页", 1.2)
	await _frames("任务页停着", 2.0)
	var p: Node = ctl.get("quests")
	_need(p != null, "从手机进了任务页")
	if p == null:
		_finish()
		return
	await _snap("page")
	var before := [int(Profile.diamonds()), int(Profile.lingshi()), int(Profile.shards())]
	p.call("tap", "all")
	await _until(func() -> bool: return D.claimable(D.state()) == 0 and str(p.get("_wait")) == "", 6.0, "全部领取收到回执")
	await _secs(1.0)
	await _snap("claimed")
	_need(int(Profile.diamonds()) > before[0] and int(Profile.lingshi()) > before[1] and int(Profile.shards()) > before[2], "星钻 %d → %d，信用点 %d → %d" % [before[0], Profile.diamonds(), before[1], Profile.lingshi()])
	if is_instance_valid(p.get("_modal")):
		(p.get("_modal") as Node).call("shut")
	await _secs(0.5)
	var act: Object = Profile.remote_actions()
	_need(bool(act.call("submit_quest", {"op": "choose", "pick": "first", "id": "tayun_bu"})), "首次三选一发出去了")
	await _until(func() -> bool: return int(D.state()["picks"][0]) == 0, 6.0, "选到踏云步")
	await _secs(0.8)
	await _snap("picked")
	p.call("shut", false, true)
	await _secs(0.4)
	_need(not D.page_open, "收页")
	await _season(ctl)
	# 进涩谷，服务端每 1.5 秒替记 30 只
	_need(bool(_m.call("enter_from_gate", "city")), "进涩谷")
	if await _until(func() -> bool: return is_instance_valid(_m.get("level")) and bool(_m.get("_room_navigation")) and not bool(_m.get("_switching")), 60.0, "到了涩谷"):
		var watch: Node = null
		for n: Node in root.find_children("*", "Control", true, false):
			if n.get_script() == load("res://scripts/dailyquest/dq_watch.gd"):
				watch = n
		# 轮到哪条每周、在哪个位置都会变，只看有没有往上走
		var w0 := str([D.state()["d"], S.state()["w"], S.state()["e"]])
		await _until(func() -> bool: return str([D.state()["d"], S.state()["w"], S.state()["e"]]) != w0, 15.0, "局内进度实时下来了")
		if await _until(func() -> bool: return watch != null and not (watch.get("_show") as Dictionary).is_empty(), 30.0, "追踪条冒出来"):
			await _secs(0.6)
			await _snap("track")
		ctl.call("open_quests")
		await _secs(1.2)
		_need(D.page_open, "局内能开任务页")
		await _snap("raid_page")
		(ctl.get("quests") as Node).emit_signal("switched", "season")
		await _secs(1.5)
		_need(S.page_open and not D.page_open, "局内从任务页换到都市计划")
		await _snap("raid_season")
	_finish()
