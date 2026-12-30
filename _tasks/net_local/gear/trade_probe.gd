extends SceneTree
## UI-01 交易冒烟探针：不开窗口、不挂页面，经桌面传输连上 trade_check.mjs 起的本机房间服，
## 只用 economy/trade.gd（备战、商店、养成页改账号的唯一入口）把几种交易各走一遍，逐笔核对回执。
## 中间不停顿，十次以内连着点不该被限流。只由 trade_check.mjs 启动。

const Profile := preload("res://scripts/raid_profile.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const WAIT_MS := 20000
const INH := "tayun_bu"


## 收到基线时替画面确认一次，其余原样转交账号门面
class Link:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var net: RefCounted
	var ids: Array[String] = []
	var ready: bool:
		get:
			return net != null and bool(net.get("ready"))

	func _init(transport: RefCounted) -> void:
		net = transport
		net.connect("received", _relay)

	func _relay(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
		if kind == "baseline":
			net.call("applied", int(header.get("recoveryId", 0)))
		received.emit(kind, header, positions)

	func account_action(intent: Dictionary) -> bool:
		var ok := bool(net.call("account_action", intent))
		if ok:
			ids.append(str(intent.requestId))
		return ok


var _net := Desktop.new()
var _link: Link
var _trade: Trade
var _failed := false
var _step := ""
var _done: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _mark(event: String, extra: Dictionary = {}) -> void:
	var row := {"event": event, "step": _step}
	row.merge(extra)
	print("UI01 " + JSON.stringify(row))


func _check(ok: bool, label: String) -> bool:
	if not ok and not _failed:
		_failed = true
		_mark("error", {"message": label})
	return ok


func _until(cond: Callable, label: String, ms := WAIT_MS) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()):
		if Time.get_ticks_msec() - t0 > ms:
			return _check(false, "等待超时 " + label)
		_trade_tick()
		await process_frame
	return true


func _trade_tick() -> void:
	if _trade != null:
		_trade.tick(1.0 / 60.0)


## 办一笔，等回执。code = 应该得到的拒绝码，"" = 应该办成
func _deal(op: String, args: Array, code := "") -> Dictionary:
	if _failed:
		return {}
	_step = op + ("" if code == "" else " 应拒绝")
	var got: Array[Dictionary] = []
	var err := _trade.run(op, args, func(r: Dictionary) -> void: got.append(r))
	if not _check(err == "", "没发出去 " + err) or not await _until(func() -> bool: return not got.is_empty(), "回执"):
		return {}
	var r: Dictionary = got[0]
	if not _check(got.size() == 1 and r.ok == (code == "") and r.code == code and not r.late, "回执不符 %s %s" % [r.code, r.text]):
		return {}
	if code == "":
		_done.append(_link.ids.back())
	else:
		_check(r.credits == 0 and r.gain.is_empty() and r.lost.is_empty() and r.inh.is_empty(), "拒绝了账号却变了")
		_check(str(r.text) == Trade.say(code) and Trade.TEXT.has(code), "拒绝没有对应的话 " + code)
	return r


## 第一件符合条件的在仓库第几格
func _at(test: Callable) -> int:
	var s := Profile.stash()
	for i in s.size():
		if test.call(s[i]):
			return i
	return -1


func _deals() -> void:
	var r := await _deal("buy", ["reveal", 3])
	if _failed:
		return
	_check(r.gain.size() == 1 and r.gain[0][1] == 3 and r.credits < 0, "买三张不是三张")
	# 点第一株草，卖掉的应是最靠后那株深处的，总价和界面先报的一样。
	var herb := _at(func(it: Dictionary) -> bool: return it.kind == "herb")
	var white := _at(func(it: Dictionary) -> bool: return it.kind == "gear" and not it.get("lk", false))
	var locked := _at(func(it: Dictionary) -> bool: return it.kind == "gear" and it.get("lk", false))
	var mat := _at(func(it: Dictionary) -> bool: return it.kind == "mat")
	var tool := _at(func(it: Dictionary) -> bool: return it.kind == "tool")
	var picks := [[herb, 1], [white, 1], [mat, 1], [tool, 2]]
	var stash := Profile.stash()
	var keep: int = stash[herb].value
	var worth := Trade.sell_value(stash, picks)
	await _deal("sell", [picks + [[locked, 1]]], "GEAR_LOCKED")
	r = await _deal("sell", [picks])
	if _failed:
		return
	var n := 0
	for row: Array in r.lost:
		n += int(row[1])
	_check(n == 5 and worth > 0 and r.credits == worth, "卖了 %d 件得 %d，界面报 %d" % [n, r.credits, worth])
	herb = _at(func(it: Dictionary) -> bool: return it.kind == "herb")
	_check(herb >= 0 and Profile.stash()[herb].value == keep, "没有从后往前取")
	# 觉醒：碎片刚好够两招，点两下，第三下不够。不花份数。
	_check(Store.aw(INH) == 0 and Store.can_awaken(INH) and Store.cnt(INH) == 3, "碎片够了没点的觉醒没有照原样下发")
	r = await _deal("awaken", [INH])
	_check(not _failed and Store.aw(INH) == 1 and Store.cnt(INH) == 3 and r.inh.has(INH), "觉醒没有升一级或花了份数")
	await _deal("awaken", [INH])
	await _deal("awaken", [INH], "INSUFFICIENT_SHARDS")
	if _failed:
		return
	var want := Store.train_preview(INH, 2)
	await _deal("train", [INH, 2])
	_check(Store.cnt(INH) == 1 and Store.lv(INH) == want.lv and Store.train_preview(INH, 0).frac == want.frac, "喂份数的结果和预览不一样")
	r = await _deal("upgrade_stash", [])
	_check(not _failed and Profile.stash_cap() == 70 and r.note == "背包 70 格", "扩容回执不符")
	r = await _deal("buy_skin", ["gold"])
	_check(not _failed and Ws.worn() == "gold" and Ws.owned("gold") and r.credits == -Ws.price("gold"), "剑光没买到或扣费不符")


func _run() -> void:
	_mark("started", {"enginePid": OS.get_process_id()})
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-ui01-trade.json")
	_link = Link.new(_net)
	Profile.bind_remote(_link)
	if _check(_net.start(), "未启动桌面传输") and await _until(func() -> bool: return Profile.remote_ready(), "本人账号就绪", 40000):
		_mark("ready", {"sidecarPid": _net.get("_sidecar_pid")})
		_trade = Trade.new()
		await _deals()
	if not _failed:
		var own := {}
		for id: String in Store.owned_ids():
			var e := Store.owned(id)
			own[id] = {"n": e.n, "cnt": e.cnt, "lv": e.lv, "xp": e.xp, "aw": e.aw}
		_mark("final", {"done": _done, "requests": _link.ids.size(), "credits": Profile.lingshi(), "diamonds": Profile.diamonds(), "stashCap": Profile.stash_cap(),
				"blade": Ws.worn(), "owned": own, "stash": Profile.stash().map(func(it: Dictionary) -> Array: return [it.kind, it.get("uid", it.get("use", "")), it.value])})
	if _trade != null:
		_trade.close()
	Profile.unbind_remote()
	_net.leave()
	_check(not FileAccess.file_exists(Profile.path_override), "误写本地档")
	_mark("exit", {"ok": not _failed})
	quit(0 if not _failed else 1)
