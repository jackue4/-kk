extends "res://_tasks/metro/ui_case.gd"
## PF-36c L2 真服探针（UI-01 起用新的备战和商店）：在主工程里经桌面传输（desktop.gd + 侧车）连上 real_check.mjs 起的临时独立服，
## 两页同时开着，逐步真的按下松开；每步核对只发一条、没确认前账本一个字不变、确认恰好一次、扣的钱就是写的钱，
## 并在一笔在途时从另一页点一下，证明传输层一次都不被调用。只由 real_check.mjs 启动，账号在临时文件 KV，探针不写本地档。
## 只有匹配的请求号才算数、结果不明、走开和关页这些要自己控制回执的，在 selftest.gd / bay_selftest.gd（内存假传输）。

const Desktop := preload("res://scripts/net_v2/desktop.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Items := preload("res://scripts/raid_items.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Data := preload("res://scripts/loadout/lo_data.gd")
const WS := Trade.Ws
const WAIT_MS := 20000
const GAP_MS := 1050             # 服务端攒二十枚令牌、每三秒回一枚：两笔之间隔这么久，二十几步走完还有富余
const INH := "tayun_bu"


## 包一层真实桌面传输：只计数已交给侧车的意图，并在收到基线时确认，其余原样转交账号门面。
class Link:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var net: RefCounted
	var sent: Array[Dictionary] = []
	var tries := 0
	var fault := ""                  # 传输自己报的错（侧车没起来、断线），没有它只会看到等账号超时
	var ready: bool:
		get:
			return net != null and bool(net.get("ready"))

	func _init(transport: RefCounted) -> void:
		net = transport
		net.connect("received", _relay)

	func _relay(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
		if kind == "baseline":
			net.call("applied", int(header.get("recoveryId", 0)))
		elif kind == "error":
			fault = str(header.get("message", ""))
		received.emit(kind, header, positions)

	func account_action(intent: Dictionary) -> bool:
		tries += 1
		var ok := bool(net.call("account_action", intent))
		if ok:
			sent.append(intent.duplicate(true))
		return ok


var _net := Desktop.new()
var _link: Link
var _lo: Control
var _sh: Control
var _uid := {"a": "", "b1": "", "b2": "", "c": "", "d1": "", "d2": ""}
var _codes: Array[String] = []           # 这一步收到的拒绝码
var _good: Array[String] = []            # 这一步收到的确认
var _ids: Array[String] = []
var _kinds: Array[String] = []
var _rejected: Array[String] = []
var _failed := false
var _step := ""
var _base_sent := 0
var _money0 := 0
var _pokes := 0
var _sent_ms := 0


func _mark(event: String, extra: Dictionary = {}) -> void:
	var row := {"event": event, "step": _step}
	row.merge(extra)
	print("PF36C " + JSON.stringify(row))


## 底子里「点不到」也走这里：第一处不对就记下来，后面的步子不再走
func need(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		if not _failed:
			_failed = true
			_mark("error", {"message": what})


func _check(ok: bool, what: String) -> bool:
	need(ok, what)
	return ok


func _until(cond: Callable, label: String, ms := WAIT_MS) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()):
		if Time.get_ticks_msec() - t0 > ms:
			return _check(false, "等待超时 " + label)
		await process_frame
	return true


func _find(key: String, uid: String) -> Dictionary:
	for it: Dictionary in Profile.data()[key]:
		if str(it.get("uid", "")) == uid:
			return it
	return {}


func _count(key: String, use: String) -> int:
	return (Profile.data()[key] as Array).filter(func(it: Dictionary) -> bool: return str(it.get("use", "")) == use).size()


# ==================================================================== 点
## 等它露出来，再在一帧里按下松开：发出去以后还能赶在回执前头去点别处
func _tap(id: String) -> bool:
	if _failed or not await _until(func() -> bool: return where(id) != Vector2.INF, "露出 " + id, 3000):
		return false
	await secs(0.55)                   # 刚换的屏、刚开的弹窗头 0.45 秒不认（mt_deal 的 EARLY）
	_click(id)
	return not _failed


func _click(id: String) -> void:
	var p := where(id)
	if _check(p != Vector2.INF, "点不到 " + id):
		_mouse(p, true)
		_mouse(p, false)


func _turn(tab: String) -> void:
	page = _lo
	_lo.call("_set_tab", tab)
	await secs(0.4)


func _shelf(tab: String) -> void:
	page = _sh
	if deal() != null:
		await _close()
	_sh.call("_set_tab", tab)
	await secs(0.4)


func _close() -> void:
	deal().call("shut")
	await secs(0.35)


## 备战办事时，商店那边先摆好一张「买下」的弹窗，等着在途时去点
func _arm() -> void:
	page = _sh
	if deal() == null or str(deal().get("st")) != "ask":
		_sh.call("_set_tab", "shop:tool")
		await secs(0.4)
		await _tap("g:0")
		await secs(0.35)
	page = _lo


# ==================================================================== 一步
func _begin(label: String) -> void:
	_step = label
	await _until(func() -> bool: return Time.get_ticks_msec() - _sent_ms > GAP_MS, "令牌")
	_base_sent = _link.sent.size()
	_money0 = Profile.lingshi()
	_codes.clear()
	_good.clear()


## 本步唯一一条新意图：核对操作、字段与在途请求号，返回请求号。
func _expect(fields: Dictionary, line := "gear") -> String:
	_sent_ms = Time.get_ticks_msec()
	if _failed or not _check(_link.sent.size() == _base_sent + 1, "应只发一条新请求，实际 %d" % (_link.sent.size() - _base_sent)):
		return ""
	var req: Dictionary = _link.sent.back()
	var action: Dictionary = req.get("action", {})
	if not _check(req.get("op") == line and action == fields, "意图不符 %s，该是 %s" % [JSON.stringify(req), JSON.stringify(fields)]):
		return ""
	var id := str(req.get("requestId", ""))
	_check(id != "" and id == Profile.remote_actions().pending_request_id(), "请求号未挂在途")
	return id


## 一笔在途时从另一页真的点一次会发请求的按钮：该提示稍等，传输层一次都不被调用。
func _poke() -> void:
	if _failed:
		return
	var me := page
	var tries := _link.tries
	var pending := Profile.remote_actions().pending_request_id()
	_check(pending != "", "在途请求号为空，无法验证互斥")
	page = _sh if me == _lo else _lo
	if page == _sh:
		_check(deal() != null and str(deal().get("st")) == "ask", "商店那张弹窗没摆好")
		_click("yes")
		_check(str(deal().get("_msg")) == Trade.say("BUSY"), "商店没提示稍等：%s" % deal().get("_msg"))
	else:
		page.set("_msg", "")
		_click("lock")
		_check(str(page.get("_msg")) == Trade.say("BUSY"), "备战没提示稍等：%s" % page.get("_msg"))
	_pokes += 1
	page = me
	_check(_link.tries == tries and Profile.remote_actions().pending_request_id() == pending, "在途时另一页发出了新请求")


## 等本步回执：没回来之前账本一个字不许变；回来以后确认恰好一次、没有拒绝，办事那页的余额跟上。
func _settle(id: String) -> bool:
	if id == "" or _failed:
		return false
	var was := Profile.remote_actions().snapshot().hash()
	_poke()
	var t0 := Time.get_ticks_msec()
	while Profile.remote_actions().pending_request_id() == id:
		_check(Profile.remote_actions().snapshot().hash() == was, "确认前账本就变了")
		if _failed or not _check(Time.get_ticks_msec() - t0 < WAIT_MS, "等待超时 服务端确认"):
			return false
		await process_frame
	for i in 5:
		await process_frame
	if not _check(_codes.is_empty(), "服务端拒绝 " + str(_codes)) or not _check(Profile.remote_ready(), "确认后账号未就绪"):
		return false
	_check(_good == [id], "该恰好确认这一笔，实际 %s" % [_good])
	_check(not bool((page.get("trade") as Object).call("busy")), "确认到了这页还在等")
	if deal() != null:
		var r: Dictionary = deal().get("receipt")
		_check(str(deal().get("st")) == "done" and bool(r.get("ok")) and not bool(r["late"]) and int(r["credits"]) == Profile.lingshi() - _money0, "弹窗没说成，或者写的钱和账上的差不一样")
	_ids.append(id)
	_kinds.append(str(_link.sent.back()["op"]))
	_mark("step", {"owner": "备战" if page == _lo else "商店", "requestId": id, "lingshi": Profile.lingshi(), "delta": Profile.lingshi() - _money0})
	if deal() != null:
		await _tap("yes")
		await secs(0.35)
		_check(deal() == null, "收下以后弹窗没关")
	await _until(func() -> bool: return page.get("_bal")[0] == float(Profile.lingshi()), "余额滚到位", 4000)
	return not _failed


## 会花钱、换钱的都先问：写着多少钱，点确认之前一条都不发
func _asked(cost: int) -> void:
	if _failed or not await _until(func() -> bool: return deal() != null, "弹窗", 3000):
		return
	_check(_link.sent.size() == _base_sent, "确认框前已发请求")
	_check(int(deal().call("_cost")) == cost and str(deal().call("why")) == "", "弹窗写的钱 %d，该是 %d；%s" % [int(deal().call("_cost")), cost, deal().call("why")])


func _paid(cost: int) -> void:
	_check(_money0 - Profile.lingshi() == cost, "扣费不符 %d，该是 %d" % [_money0 - Profile.lingshi(), cost])


# ==================================================================== 装备
func _identify() -> void:
	await _begin("鉴定")
	await _turn("gear:" + str(_uid.a))
	var it := _find("stash", _uid.a)
	var cost := int(it.get("ident_cost", 0))
	_check(bool(it.get("unid", false)) and cost > 0 and where("wear") == Vector2.INF, "没鉴定的不该能穿")
	await _arm()
	await _tap("ident")
	await _asked(cost)
	await _tap("yes")
	if await _settle(_expect({"op": "identify", "uid": _uid.a})):
		_check(not bool(_find("stash", _uid.a).get("unid", true)) and where("wear") != Vector2.INF, "鉴定未揭示，或者按钮没换成穿上")
		_paid(cost)


func _wear(on: bool) -> void:
	await _begin("穿上" if on else "脱下")
	await _arm()
	await _tap("wear" if on else "off")
	var id := _expect({"op": "equip" if on else "unequip", "uid": _uid.a})
	_check(Data.is_worn(Data.find(_uid.a)) != on, "确认前已改穿戴")
	if await _settle(id):
		await secs(0.4)
		_check(_find("gear", _uid.a).is_empty() != on and _find("stash", _uid.a).is_empty() == on, "穿脱后账本不符")
		_check((pane().get("_on") as Dictionary).has("badge") == on and where("off" if on else "wear") != Vector2.INF, "穿脱后备战页没跟上")
		_paid(0)


func _lock(on: bool) -> void:
	await _begin("上锁" if on else "解锁")
	await _arm()
	_lo.set("_msg", "")
	await _tap("lock")
	if await _settle(_expect({"op": "gear-lock", "uid": _uid.a, "on": on})):
		_check(bool(_find("stash", _uid.a).get("lk", not on)) == on and str(_lo.get("_msg")).contains("锁上了" if on else "解锁了"), "锁没换，或者没说：%s" % _lo.get("_msg"))
		_paid(0)


## 服务端账号操作限频（令牌桶）：连点上锁直到被拒，被拒那笔不改账本、不报成功、只说点太快。
func _burst() -> void:
	for i in 30:
		if _failed:
			return
		_step = "超频"
		_base_sent = _link.sent.size()
		_money0 = Profile.lingshi()
		_codes.clear()
		_good.clear()
		_lo.set("_msg", "")
		var on := not bool(_find("stash", _uid.a).get("lk", false))
		_lo.call("tap", "lock")        # 手指连点会被这一页当成手快拦下，要测的是服务端，直接叫
		var id := _expect({"op": "gear-lock", "uid": _uid.a, "on": on})
		if id == "" or not await _until(func() -> bool: return Profile.remote_actions().pending_request_id() != id, "超频回执"):
			return
		await process_frame
		if _codes == ["RATE_LIMITED"]:
			_check(_good.is_empty() and Profile.lingshi() == _money0 and bool(_find("stash", _uid.a).get("lk", false)) != on, "限频拒绝改了账本或报了成功")
			_check(str(_lo.get("_msg")) == Trade.say("RATE_LIMITED"), "限频提示 " + str(_lo.get("_msg")))
			_rejected.append(id)
			_mark("rate_limited", {"requestId": id, "accepted": i})
			await secs(3.5)      # 等回一枚
			if bool(_find("stash", _uid.a).get("lk", false)):
				await _lock(false)
			return
		_check(_codes.is_empty() and _good == [id], "超频途中被拒 %s" % [_codes])
		_ids.append(id)
		_kinds.append("gear")
	_check(false, "连点 30 次未触发服务端限频")


func _enhance() -> void:
	await _begin("强化")
	await _tap("boost")
	await secs(0.5)
	var list: Array = (pane().get("_list") as Array).map(func(it: Dictionary) -> String: return str(it["uid"]))
	for k: String in ["b1", "b2"]:
		await _tap("g:%d" % list.find(str(_uid[k])))
	var feed: Array = (pane().get("_feed") as Array).duplicate()
	_check(feed == [_uid.b1, _uid.b2], "料斗里放的不对 %s" % [feed])
	var cost := int((pane().get("_pre") as Dictionary)["cost"])
	var was := _find("stash", _uid.a)
	await _arm()
	await _tap("boost")
	if await _settle(_expect({"op": "enhance", "uid": _uid.a, "feed": feed})):
		var now := _find("stash", _uid.a)
		_check(_find("stash", _uid.b1).is_empty() and _find("stash", _uid.b2).is_empty(), "材料未被吃掉")
		_check(int(now["lv"]) > int(was["lv"]) or int(now["exp"]) > int(was["exp"]), "强化未增加等级或经验")
		_check(cost > 0, "强化没写价钱")
		_paid(cost)
		await secs(0.6)
		await _tap("back")


# ==================================================================== 买卖
func _buy() -> void:
	await _turn("gear:" + str(_uid.a))
	await _shelf("shop:tool")
	await _begin("买两张寻宝符")
	await _tap("g:0")
	await secs(0.3)
	await _tap("n:1")
	var cost := 2 * Econ.tool_price("reveal", Profile.lv())
	await _asked(cost)
	await _tap("yes")
	if await _settle(_expect({"op": "buy", "sku": "reveal", "quantity": 2})):
		_check(_count("stash", "reveal") == 2, "买入件数不符")
		_paid(cost)


## 一件史诗：先问再卖
func _sell_one() -> void:
	await _begin("卖一件")
	var value := int(_find("stash", _uid.c).get("value", 0))
	await _turn("gear:" + str(_uid.c))
	await _arm()
	await _tap("sell")
	await _asked(-value)
	await _tap("yes")
	if await _settle(_expect({"op": "sell", "revision": Profile.remote_actions().view_revision(), "picks": [[Profile.find_uid("stash", _uid.c), 1]]})):
		_check(value > 0 and _find("stash", _uid.c).is_empty(), "卖了还在")
		_paid(-value)


## 多选：普通的一把圈上，一条请求
func _sell_many() -> void:
	await _begin("批量卖")
	var worth := int(_find("stash", _uid.d1).get("value", 0)) + int(_find("stash", _uid.d2).get("value", 0))
	await _turn("sell")
	await _arm()
	await _tap("k:q0")
	await _tap("sold")
	await _asked(-worth)
	var at := [Profile.find_uid("stash", _uid.d1), Profile.find_uid("stash", _uid.d2)]
	at.sort()
	await _tap("yes")
	if await _settle(_expect({"op": "sell", "revision": Profile.remote_actions().view_revision(), "picks": [[at[0], 1], [at[1], 1]]})):
		_check(worth > 0 and _find("stash", _uid.d1).is_empty() and _find("stash", _uid.d2).is_empty() and not _find("stash", _uid.a).is_empty(), "批量卖：该走的没走，或者多卖了")
		_paid(-worth)


func _pile(use: String) -> String:
	var s: Array = Profile.stash()
	var i := s.find_custom(func(it: Dictionary) -> bool: return str(it.get("use", str(it["kind"]))) == use)
	return "it:%d" % int(pane().call("_index", Profile.stack_key(s[i]))) if i >= 0 else "没有"


func _sell_tool() -> void:
	await _begin("卖一张寻宝符")
	await _turn("pack")
	await _arm()
	await _tap(_pile("reveal"))
	var at: int = Profile.stash().find_custom(func(it: Dictionary) -> bool: return str(it.get("use", "")) == "reveal")
	var value := int(Profile.stash()[at]["value"])
	await _tap("sell")
	await _asked(-value)
	await _tap("yes")
	if await _settle(_expect({"op": "sell", "revision": Profile.remote_actions().view_revision(), "picks": [[at, 1]]})):
		_check(value > 0 and _count("stash", "reveal") == 1, "卖一张却不是少一张")
		_paid(-value)


## 仓库和随身、储物戒之间挪一次：不花钱。key 是从哪儿、到哪儿
func _move(op: String, tap_: String, from: String, to: String) -> void:
	await _begin("挪动 " + op)
	await _turn("pack")
	await _arm()
	var kind := "tool" if "carry" in [from, to] else "herb"
	if from == "stash":
		await _tap(_pile("reveal" if kind == "tool" else "herb"))
	var had := [(Profile.data()[from] as Array).size(), (Profile.data()[to] as Array).size()]
	var at: int = (Profile.data()[from] as Array).find_custom(func(it: Dictionary) -> bool: return str(it["kind"]) == kind)
	await _tap(tap_)
	if await _settle(_expect({"op": op, "index": at, "revision": Profile.remote_actions().view_revision()})):
		_check([(Profile.data()[from] as Array).size(), (Profile.data()[to] as Array).size()] == [int(had[0]) - 1, int(had[1]) + 1], "挪动后账本不符")
		_check((pane().get("_carry") as Array).size() == Profile.carry().size() and (pane().get("_ring") as Array).size() == Profile.ring().size(), "挪动后背包页没跟上")
		_paid(0)


# ==================================================================== 扩容、剑光、传承
func _expand() -> void:
	await _begin("扩仓库")
	await _turn("pack")
	await _arm()
	await _tap("grow")
	var cost := Econ.stash_price(60)
	await _asked(cost)
	await _tap("yes")
	if await _settle(_expect({"op": "upgrade-stash", "cap": 60})):
		_check(Profile.stash_cap() == 70 and int(pane().get("_cap")) == 70, "没扩到 70 格")
		_paid(cost)


## 剑光外观：买要问，换不用；买下就换上。
func _skin(op: String, id: String) -> void:
	var buy := op == "buy-skin"
	await _turn("gear:" + str(_uid.a))
	await _shelf("shop:blade")
	await _begin("剑光 %s %s" % [op, id])
	var cost := WS.price(id) if buy else 0
	await _tap("skin:" + id)
	await _tap("act:" + id)
	if buy:
		await _asked(cost)
		await _tap("yes")
	var req := _expect({"op": op, "id": id})
	_check(WS.worn() != id, "确认前已换上")
	if await _settle(req):
		_check(WS.worn() == id and WS.owned(id), "确认后没有换上")
		_check(str((pane().call("actions") as Array)[0][1]) == "用着呢", "换上后按钮不符")
		_paid(cost)


## 传承升级（喂两份）和觉醒（花觉醒碎片点亮一盏，AWK-01）
func _grow(op: String, tab: String) -> void:
	await _begin("传承 " + op)
	await _turn("grow:%s:%s" % [INH, tab])
	await _arm()
	var was := Store.owned(INH)
	var want := Store.train_preview(INH, 2)
	if op == "train":
		await _tap("feed+")
	var purse := Profile.shards()
	var cost := int(Store.awaken_progress(INH)[2])
	await _tap(op)
	if deal() != null:                 # 花碎片的要是先问一句，就再点确认
		_check(_link.sent.size() == _base_sent, "确认框前已发请求")
		await _tap("yes")
	var act := {"op": op, "id": INH}
	if op == "train":
		act["n"] = 2
	if await _settle(_expect(act, "inherit")):
		var now := Store.owned(INH)
		if op == "train":
			_check(int(now["cnt"]) == int(was["cnt"]) - 2 and int(now["lv"]) == int(want["lv"]) and int(now["lv"]) > int(was["lv"]), "升级后和预览不一样 %s → %s" % [was, now])
		else:
			_check(int(now["aw"]) == int(was["aw"]) + 1 and int(now["cnt"]) == int(was["cnt"]), "觉醒没升一级，或者花了份数")
			_check(cost > 0 and Profile.shards() == purse - cost, "觉醒碎片扣得不对 %d → %d，该扣 %d" % [purse, Profile.shards(), cost])
		_paid(0)


# ====================================================================
func _ledger() -> Dictionary:
	var out := {"lingshi": Profile.lingshi(), "ring_cap": Profile.ring_cap(), "stash_cap": Profile.stash_cap(), "shards": Profile.shards()}
	for key: String in ["stash", "gear", "ring", "carry"]:
		out[key] = (Profile.data()[key] as Array).map(func(it: Dictionary) -> Dictionary:
			if str(it["kind"]) == "gear":
				return {"kind": "gear", "uid": str(it.uid), "lv": int(it["lv"]), "exp": int(it["exp"]), "lk": bool(it["lk"]), "unid": bool(it["unid"])}
			return {"kind": str(it["kind"]), "use": str(it.get("use", ""))})
	var e := Store.owned(INH)
	out["inherit"] = {"n": int(e["n"]), "cnt": int(e["cnt"]), "lv": int(e["lv"]), "xp": float(e["xp"]), "aw": int(e["aw"])}
	return out


func _open_both() -> void:
	open("res://scripts/shop/sh_page.gd", "shop:tool")
	_sh = page
	open("res://scripts/loadout/lo_page.gd", "gear:" + str(_uid.a))
	_lo = page
	for p: Control in [_lo, _sh]:
		p.set_process_input(false)      # 真鼠标不许进来，点击是直接叫 _input 的
	await secs(0.8)


func cases() -> void:
	name_ = "real"
	_mark("started", {"enginePid": OS.get_process_id()})
	for arg: String in OS.get_cmdline_user_args():
		for k: String in _uid:
			if arg.begins_with("--uid-%s=" % k):
				_uid[k] = arg.substr(("--uid-%s=" % k).length())
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-pf36c-real-%s.json" % Crypto.new().generate_random_bytes(16).hex_encode())
	_link = Link.new(_net)
	Profile.bind_remote(_link)
	Profile.remote_actions().failed.connect(func(code: String) -> void: _codes.append(code))
	Profile.remote_actions().action_confirmed.connect(func(id: String) -> void: _good.append(id))
	if _check(_uid.values().all(func(u: Variant) -> bool: return str(u).length() == 36), "缺装备编号参数") and _check(_net.start(), "未启动桌面传输") \
			and await _until(func() -> bool: return Profile.remote_ready() or _link.fault != "", "本人账号就绪", 40000) \
			and _check(_link.fault == "", "传输没连上：" + _link.fault):
		_mark("ready", {"sidecarPid": _net.get("_sidecar_pid"), "lingshi": Profile.lingshi(), "ledger": _ledger()})
		await _open_both()
		for step: Callable in [_identify, _wear.bind(true), _wear.bind(false), _lock.bind(true), _lock.bind(false), _enhance, _sell_one, _sell_many,
				_grow.bind("train", "stats"), _grow.bind("awaken", "wake"), _expand, _buy, _move.bind("pack", "carry", "stash", "carry"), _move.bind("unpack", "in:4", "carry", "stash"),
				_move.bind("to-ring", "ring", "stash", "ring"), _move.bind("from-ring", "in:0", "ring", "stash"), _sell_tool,
				_skin.bind("buy-skin", "gold"), _skin.bind("buy-skin", "ice"), _skin.bind("wear-skin", "aurora"), _skin.bind("wear-skin", "gold"), _burst]:      # 超频会把令牌用光，放最后
			if not _failed:
				await step.call()
	_step = "收尾"
	if not _failed:
		_check(_link.sent.size() == _ids.size() + _rejected.size(), "请求数与确认、拒绝步数不符")
		_mark("final", {"requests": _link.sent.size(), "pokes": _pokes, "requestIds": _ids, "kinds": _kinds, "rejectedIds": _rejected, "ledger": _ledger(),
				"sidecarPid": _net.get("_sidecar_pid")})
	for p: Variant in [_lo, _sh]:
		if is_instance_valid(p):
			(p as Node).queue_free()
	await process_frame
	Profile.unbind_remote()
	_net.leave()
	_check(not FileAccess.file_exists(Profile.path_override), "误写本地档")
	_mark("exit", {"ok": not _failed})
