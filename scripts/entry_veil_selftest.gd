extends Node
## 六张整屏页的「载入页 + 首次进入卡不卡」自检（2026-12-14）：`-- --entry-veil-test[=fajue,codex,draw,prep,shop,rank] --max-lv`。
## 在主城里照真人那样点入口（hud._gate），每页连开两次（第一次 = 冷的，第二次 = 热的。备战 / 商店 / 等级热了以后不该再出载入页）：
##   · 量从点下去到载入页撤掉这一段每一帧的耗时，报最长的一帧、超过 50 毫秒的帧各在哪一段（扫入 / 等 / 打开 / 撤掉后一秒）。
##     每帧拆成两个数：整帧间隔（机器忙、别的会话抢盘抢显卡时会虚高）和「自家耗时」= 这一帧所有脚本 + 画（判定只认这个）
##   · 载入页盖严时、撤掉后各截一张 _shots/preview/entry_<入口>_<n>.jpg（看页里的东西在不在）
## 末行「总计 失败 N 项」。失败 = 该出载入页没出（或者热了还出）/ 40 秒没撤 / 点的那一下、扫入、打开、撤掉后这几段里有自家耗时超过 HITCH_MS 的帧
## （「等」那一段页在载入页后面搭，卡是该卡在这儿的，只报不判）。加 --ev-trace 卡帧当场打印（配 --verbose 看那一帧在读什么）。故意不写 class_name。

const VEIL_PATH := "res://scripts/load_veil.gd"
const ALL := ["fajue", "codex", "draw", "prep", "shop", "rank"]
const HITCH_MS := 50.0

var m: Node
var arg := ""
var fails := 0
var _rec := false
var _last_us := 0
var _frames: Array = []      # [从点下去起的毫秒, 整帧间隔毫秒, 段, 自家耗时毫秒]
var _t0_us := 0
var _phase := "点"


## 最先走的一个小节点：记下每帧「各节点 _process 开始」的时刻（卡帧时好分清卡在脚本里还是卡在画上）
class First extends Node:
	var us := 0
	func _process(_dt: float) -> void:
		us = Time.get_ticks_usec()


var _first: First
var _us_pre := 0       # 上一次开始画的时刻
var _us_post := 0      # 上一次画完的时刻


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100000      # 最后走：这一帧别人的 _process 都算进去了
	_first = First.new()
	_first.process_mode = Node.PROCESS_MODE_ALWAYS
	_first.process_priority = -100000
	add_child(_first)
	RenderingServer.frame_pre_draw.connect(func() -> void: _us_pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _us_post = Time.get_ticks_usec())
	_run.call_deferred()


func say(s: String) -> void:
	print("[entry-veil] ", s)


func ok(c: bool, what: String) -> void:
	if not c:
		fails += 1
	say("%s %s" % ["OK  " if c else "FAIL", what])


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _rec:
		# 自家耗时 = 上一帧的画 + 这一帧所有节点的 _process（上一帧画完到这一帧开始之间是引擎等垂直同步 / 别的进程抢走的时间，不算）
		var own := float(_us_post - _us_pre) * 0.001 + float(now - _first.us) * 0.001
		_frames.append([float(now - _t0_us) * 0.001, float(now - _last_us) * 0.001, _phase, own])
		if own > HITCH_MS and OS.get_cmdline_user_args().has("--ev-trace"):
			# 这一帧拆开：上一帧脚本走完 → 开始画 → 画完 → 这一帧脚本开始 → 这一帧脚本走完
			print("[entry-veil] >>> 卡帧 %s %.0f 毫秒（结束于 %.0f）：上帧收尾 %.0f + 画 %.0f + 画完到下一帧 %.0f + 这帧脚本 %.0f" % [_phase, float(now - _last_us) * 0.001, float(now - _t0_us) * 0.001,
					float(_us_pre - _last_us) * 0.001, float(_us_post - _us_pre) * 0.001, float(_first.us - _us_post) * 0.001, float(now - _first.us) * 0.001])
	_last_us = now


func _veil() -> Control:
	for n in get_tree().root.find_children("*", "Control", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == VEIL_PATH and not (n as Node).is_queued_for_deletion() and int(n.get("_prime")) < 0:      # 预画的那张不算
			return n as Control
	return null


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() > 1280:
		img.resize(1280, int(1280.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	img.save_jpg("res://_shots/preview/entry_%s.jpg" % tag, 0.86)


func _press(key: String) -> void:
	var hud: Node = m.get("hud")
	hud.call("_gate", key)      # 和点按钮 / 按 B 是同一条路（通用进场 entry_gate.gd）


## 开着的那一页（挂在 level_ui 下面、有 close 的全屏页）
func _page() -> Node:
	var ui: Node = m.get("level_ui")
	var best: Node = null
	for c in ui.get_children():
		if c.has_signal("closed") and c.has_method("close") and not c.is_queued_for_deletion():
			best = c
	return best


func _run() -> void:
	var cam0: Node = m.get("cam")
	if cam0 != null:
		cam0.set("capture_mouse", false)
	await wait(4.0)
	# 主城开场预画的那张载入页（entry_gate.prime）画完了再开始：机器忙的时候开场那十几帧能拖好几秒
	var tw := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw < 30000:
		var primer := false
		for n in get_tree().root.find_children("*", "Control", true, false):
			var s: Script = n.get_script()
			if s != null and s.resource_path == VEIL_PATH:
				primer = true
		if not primer:
			break
		await wait(0.2)
	await wait(1.0)
	var keys: Array = ALL if arg == "" else Array(arg.split(","))
	for key: String in keys:
		for round_i in 2:
			await _one(key, round_i)
	say("总计 失败 %d 项" % fails)
	await wait(0.3)
	get_tree().quit(1 if fails > 0 else 0)


func _one(key: String, round_i: int) -> void:
	var tag := "%s_%s" % [key, "冷" if round_i == 0 else "热"]
	_frames.clear()
	_phase = "点"
	var pages: Dictionary = m.get("level_ui").get("PAGES")
	var hot := pages.has(key) and ResourceLoader.has_cached(str(pages[key]))
	if OS.get_cmdline_user_args().has("--ev-trace"):
		print("[entry-veil] >>> 点 %s" % tag)      # 在开始计时之前说：print 本身慢（盘忙时一句能卡一秒）
	await get_tree().process_frame
	_t0_us = Time.get_ticks_usec()
	_last_us = _t0_us
	_rec = true
	_press(key)
	var call_ms := float(Time.get_ticks_usec() - _t0_us) * 0.001
	var veil: Control = null
	var seen := false
	var shot_cov := false
	var t_gone := -1.0
	while float(Time.get_ticks_usec() - _t0_us) * 0.000001 < 40.0:
		await get_tree().process_frame
		if veil == null or not is_instance_valid(veil):
			if seen:
				t_gone = float(Time.get_ticks_usec() - _t0_us) * 0.001
				break
			veil = _veil()
			if veil == null:
				if float(Time.get_ticks_usec() - _t0_us) * 0.000001 > 1.5:
					break
				continue
			seen = true
		var out := float(veil.get("_out"))
		_phase = "打开" if out >= 0.0 else ("扫入" if not bool(veil.call("is_covered")) else "等")
		if not shot_cov and _phase == "等" and float(veil.get("_t")) > 0.85:
			shot_cov = true
			_rec = false
			await _shot("%s_%d_a" % [key, round_i])
			_last_us = Time.get_ticks_usec()
			_rec = true
	_phase = "之后"
	var pg := _page()
	var had_page := pg != null
	await wait(1.0)
	_rec = false
	ok(had_page, "%s：页开出来了" % tag)
	ok(seen, "%s：%s走了公用转场" % [tag, "资源热着，照样" if hot else ""])
	if seen:
		ok(t_gone >= 0.0, "%s：载入页撤掉了（%.0f 毫秒）" % [tag, t_gone])
	await _shot("%s_%d_b" % [key, round_i])
	if key == "codex" and had_page:
		# 12-14 踩过：书的视口没按屏幕定尺寸（停在 320 × 180），页开出来只有星空没有书
		var book: Variant = (pg.get("page") as Node).get("_book") if pg.get("page") != null else null
		var vp: Variant = book.get("_vp") if book != null else null
		ok(vp is SubViewport and (vp as SubViewport).size.x >= 600 and float(book.get("reveal")) > 0.9, "%s：图鉴里的书画出来了（视口 %s）" % [tag, str((vp as SubViewport).size) if vp is SubViewport else "无"])
	# 汇总
	var worst := {}      # 各段自家耗时最长的一帧
	var worst_all := {}  # 各段整帧间隔最长的一帧
	var bad: Array = []
	for f: Array in _frames:
		var ph := str(f[2])
		worst[ph] = snappedf(maxf(float(worst.get(ph, 0.0)), float(f[3])), 0.1)
		worst_all[ph] = snappedf(maxf(float(worst_all.get(ph, 0.0)), float(f[1])), 0.1)
		if float(f[3]) > HITCH_MS:
			bad.append("%s@%.0f=%.0f" % [ph, float(f[0]), float(f[3])])
	say("%s 点的那一下 %.0f 毫秒；共 %d 帧；各段自家耗时最长一帧 %s；整帧间隔最长 %s" % [tag, call_ms, _frames.size(), str(worst), str(worst_all)])
	say("%s 自家耗时超过 %.0f 毫秒的帧（段@何时=多长）：%s" % [tag, HITCH_MS, ", ".join(bad) if not bad.is_empty() else "无"])
	if seen:
		ok(call_ms <= HITCH_MS, "%s：点下去的那一下不卡（%.0f 毫秒）" % [tag, call_ms])
		ok(float(worst.get("扫入", 0.0)) <= HITCH_MS, "%s：扫入那段没有卡帧（最长 %.0f 毫秒）" % [tag, float(worst.get("扫入", 0.0))])
		ok(float(worst.get("打开", 0.0)) <= HITCH_MS, "%s：菱形窗打开那段没有卡帧（最长 %.0f 毫秒）" % [tag, float(worst.get("打开", 0.0))])
		ok(float(worst.get("之后", 0.0)) <= HITCH_MS, "%s：撤掉后一秒里没有卡帧（最长 %.0f 毫秒）" % [tag, float(worst.get("之后", 0.0))])
	# 关页
	pg = _page()
	if pg != null:
		if pg.has_method("close"):
			pg.call("close")
		elif pg.has_method("_close"):
			pg.call("_close")
	var tc := Time.get_ticks_msec()
	while _page() != null and Time.get_ticks_msec() - tc < 6000:
		await get_tree().process_frame
	ok(_page() == null and not get_tree().paused, "%s：关得掉、暂停解除" % tag)
	await wait(0.8)
