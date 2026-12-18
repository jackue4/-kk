extends SceneTree
## PF-36c L2 真服探针：在主工程里经桌面传输（desktop.gd + 侧车）连上 real_check.mjs 起的临时独立服，
## 同一进程挂新备战、旧备战、坊市、洞府四页，逐步真实点击；每步等服务端确认后核对视图、余额、成功提示只出一次，
## 并在一笔在途时从其他三个入口点击，证明不发新请求。只由 real_check.mjs 启动，账号在临时文件 KV，探针不写本地档。

const Profile := preload("res://scripts/raid_profile.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const Prep := preload("res://scripts/ex/meta_prep.gd")
const Shop := preload("res://scripts/ex/meta_shop.gd")
const Bay := preload("res://scripts/gear_bay/bay_page.gd")
const WAIT_MS := 20000


## 包一层真实桌面传输：只计数已交给侧车的意图，并在收到基线时确认，其余原样转交账号门面。
class Link:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var net: RefCounted
	var sent: Array[Dictionary] = []
	var tries := 0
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
		tries += 1
		var ok := bool(net.call("account_action", intent))
		if ok:
			sent.append(intent.duplicate(true))
		return ok


class Shell:
	extends Control
	var page: Control
	var notes: Array[String] = []
	var warnings: Array[String] = []
	var approve: Callable
	var money := -1

	func refresh_money(_animate := true) -> void:
		money = Profile.lingshi()

	func click(_pitch := 1.0) -> void:
		pass

	func sfx(_kind: String, _volume := 0.0, _pitch := 1.0) -> void:
		pass

	func warn(text: String) -> void:
		warnings.append(text)

	func ok(text: String) -> void:
		notes.append(text)

	func confirm(_question: String, _label: String, fn: Callable) -> void:
		approve = fn

	func accept() -> bool:
		var fn := approve
		approve = Callable()
		if not fn.is_valid():
			return false
		fn.call()
		return true


## 洞府没有壳，适配器把提示交给 _gear_note；这里只多记一份次数，再走原实现。
class Home:
	extends "res://scripts/abode_ui.gd"
	var notes: Array[String] = []
	var warnings: Array[String] = []

	func _gear_note(text: String, good: bool) -> void:
		if good:
			notes.append(text)
		else:
			warnings.append(text)
		super._gear_note(text, good)


var _net := Desktop.new()
var _link: Link
var _bs := Shell.new()
var _ps := Shell.new()
var _ss := Shell.new()
var _bay := Bay.new()
var _prep := Prep.new()
var _shop := Shop.new()
var _home := Home.new()
var _uid := {"a": "", "b1": "", "b2": "", "c": ""}
var _codes: Array[String] = []
var _ids: Array[String] = []
var _rejected: Array[String] = []
var _failed := false
var _step := ""
var _base_sent := 0
var _base_good := 0
var _money0 := 0
var _pokes := 0


func _initialize() -> void:
	_run.call_deferred()


func _mark(event: String, extra: Dictionary = {}) -> void:
	var row := {"event": event, "step": _step}
	row.merge(extra)
	print("PF36C " + JSON.stringify(row))


func _fail(message: String) -> void:
	if not _failed:
		_failed = true
		_mark("error", {"message": message})


func _check(condition: bool, label: String) -> bool:
	if not condition:
		_fail(label)
	return condition


func _until(cond: Callable, label: String, ms := WAIT_MS) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()):
		if Time.get_ticks_msec() - t0 > ms:
			_fail("等待超时 " + label)
			return false
		await process_frame
	return true


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _find(key: String, uid: String) -> Dictionary:
	var list: Array = Profile.stash() if key == "stash" else (Profile.gear() if key == "gear" else Profile.ring())
	for it: Variant in list:
		if it is Dictionary and str((it as Dictionary).get("uid", "")) == uid:
			return it
	return {}


func _index(uid: String) -> int:
	return Profile.find_uid("stash", uid)


func _reveal_at(key: String) -> int:
	var list: Array = Profile.stash() if key == "stash" else Profile.ring()
	for i in range(list.size()):
		var it: Dictionary = list[i]
		if str(it.get("kind", "")) == "tool" and str(it.get("use", "")) == "reveal":
			return i
	return -1


func _reveals() -> int:
	var n := 0
	for it: Dictionary in Profile.stash():
		if str(it.get("kind", "")) == "tool" and str(it.get("use", "")) == "reveal":
			n += 1
	return n


func _good() -> int:
	return _bs.notes.size() + _ps.notes.size() + _ss.notes.size() + _home.notes.size()


func _begin(label: String) -> void:
	_step = label
	_base_sent = _link.sent.size()
	_base_good = _good()
	_money0 = Profile.lingshi()
	_codes.clear()


## 本步唯一一条新意图：核对操作、字段与在途请求号，返回请求号。
func _expect(op: String, fields: Dictionary) -> String:
	if not _check(_link.sent.size() == _base_sent + 1, "应只发一条新请求，实际 %d" % (_link.sent.size() - _base_sent)):
		return ""
	var req: Dictionary = _link.sent.back()
	var action: Dictionary = req.get("action", {})
	if not _check(req.get("op") == "gear" and action.get("op") == op, "意图不符 " + JSON.stringify(req)):
		return ""
	for k: String in fields:
		if not _check(action.get(k) == fields[k], "字段 %s 不符 %s" % [k, JSON.stringify(action)]):
			return ""
	var id := str(req.get("requestId", ""))
	_check(id != "" and id == Profile.remote_actions().pending_request_id(), "请求号未挂在途")
	return id


func _bay_idle() -> bool:
	return await _until(func() -> bool: return not _bay.busy(), "新备战页动画")


## 一笔在途时，从除 owner 外的其余入口各真实点一次会发请求的按钮：每页都应收到「正在核对」提示，传输层一次都不被调用。
func _poke(owner: String) -> bool:
	var tries := _link.tries
	var sent := _link.sent.size()
	var pending := Profile.remote_actions().pending_request_id()
	if not _check(pending != "", "在途请求号为空，无法验证互斥"):
		return false
	if owner != "bay":
		var w := _bs.warnings.size()
		if not _check(_bay.state() == "detail" and not _bay.busy() and _bay.action_text() != "", "新备战页按钮不可点"):
			return false
		_bay.press_action()
		_check(_bs.warnings.size() == w + 1, "新备战页未提示等待确认")
		_pokes += 1
	if owner != "prep":
		var w := _ps.warnings.size()
		var j := _index(str(_uid.b2)) if _index(str(_uid.b2)) >= 0 else _index(str(_uid.a))
		_prep.select("stash", j)
		var pressed := _prep.press_action("上锁") or _prep.press_action("解锁")
		_check(pressed and _ps.warnings.size() == w + 1, "旧备战上锁未点到或未提示等待")
		_pokes += 1
	if owner != "shop":
		var w := _ss.warnings.size()
		_shop.goto("tool")
		_shop.select(0)
		_check(_shop.press_action("买 1") and _ss.warnings.size() == w + 1, "坊市买入未点到或未提示等待")
		_pokes += 1
	if owner != "home":
		var w := _home.warnings.size()
		_home._set_tab(0)
		var j := _index(str(_uid.a))
		if j < 0:
			j = _reveal_at("stash")
		_home._select("stash", j)
		_check(_home_press("收进储物戒") and _home.warnings.size() == w + 1, "洞府收戒未点到或未提示等待")
		_pokes += 1
	return _check(_link.tries == tries and _link.sent.size() == sent and Profile.remote_actions().pending_request_id() == pending,
			"在途时其他入口发出了新请求")


func _home_press(label: String) -> bool:
	for btn: Node in _home._acts.get_children():
		if btn is Button and not (btn as Button).disabled and not btn.is_queued_for_deletion() and (btn as Button).text.begins_with(label):
			(btn as Button).pressed.emit()
			return true
	return false


## 等本步回执：请求号清掉后再多等几帧，确认没有第二次成功提示，然后核对公共项。
func _settle(id: String, owner: String) -> bool:
	if id == "" or _failed:
		return false
	if not await _until(func() -> bool: return Profile.remote_actions().pending_request_id() != id, "服务端确认"):
		return false
	await _frames(20)
	if not _check(_codes.is_empty(), "服务端拒绝 " + str(_codes)) or not _check(Profile.remote_ready(), "确认后账号未就绪"):
		return false
	_check(_good() == _base_good + 1, "成功提示应只出现一次，实际 %d" % (_good() - _base_good))
	_check(_home._head_ls.text == "%d 灵石" % Profile.lingshi(), "洞府余额未同步 " + _home._head_ls.text)
	var badge := ""
	for it: Dictionary in Profile.gear():
		if str(it.get("slot", "")) == "badge":
			badge = str(it.get("uid", ""))
	_check(_bay.worn_uid("badge") == badge, "新备战页穿戴未同步")
	_ids.append(id)
	_mark("step", {"owner": owner, "requestId": id, "lingshi": Profile.lingshi(), "delta": Profile.lingshi() - _money0})
	return not _failed


func _bay_identify() -> bool:
	_begin("新备战鉴定")
	var a := str(_uid.a)
	_bay.select(a)
	var it := _find("stash", a)
	if not _check(_bay.sel_uid() == a and _bay.action_text() == "鉴定" and bool(it.get("unid", false)), "新备战选不中未鉴定件"):
		return false
	var cost := int(it.get("ident_cost", 0))
	_bay.press_action()
	var id := _expect("identify", {"uid": a})
	_poke("bay")
	if not await _settle(id, "bay"):
		return false
	it = _find("stash", a)
	_check(cost > 0 and not it.is_empty() and not bool(it.get("unid", true)), "鉴定未揭示")
	_check(Profile.lingshi() == _money0 - cost, "鉴定扣费不符 %d" % (_money0 - Profile.lingshi()))
	_check(_bs.notes.back() == "鉴定完成，花费 %d 灵石" % cost and _bs.money == Profile.lingshi(), "鉴定提示或余额 " + str(_bs.notes))
	await _bay_idle()
	return _check(_bay.action_text() == "装备", "鉴定后未重画为装备")


func _bay_wear(on: bool) -> bool:
	_begin("新备战穿上" if on else "新备战卸下")
	var a := str(_uid.a)
	await _bay_idle()
	if not _check(_bay.sel_uid() == a and _bay.action_text() == ("装备" if on else "卸下"), "新备战按钮不符 " + _bay.action_text()):
		return false
	_bay.press_action()
	var id := _expect("equip" if on else "unequip", {"uid": a})
	_check(_bay.worn_uid("badge") == ("" if on else a), "确认前已改穿戴显示")
	_poke("bay")
	if not await _settle(id, "bay"):
		return false
	_check(Profile.lingshi() == _money0, "穿脱改了余额")
	_check(_bay.worn_uid("badge") == (a if on else "") and _find("gear", a).is_empty() != on and _find("stash", a).is_empty() == on,
			"穿脱后账本不符")
	_check(_bs.notes.back() == "物品已更新", "穿脱提示 " + str(_bs.notes))
	await _bay_idle()
	return _check(_bay.action_text() == ("卸下" if on else "装备"), "穿脱后按钮未重画")


func _prep_lock(on: bool) -> bool:
	_begin("旧备战上锁" if on else "旧备战解锁")
	var a := str(_uid.a)
	_prep.select("stash", _index(a))
	if not _check(_prep.press_action("上锁" if on else "解锁"), "旧备战缺锁定按钮 " + str(_prep.action_texts())):
		return false
	var id := _expect("gear-lock", {"uid": a, "on": on})
	_poke("prep")
	if not await _settle(id, "prep"):
		return false
	_check(bool(_find("stash", a).get("lk", not on)) == on and Profile.lingshi() == _money0, "锁定状态或余额不符")
	return _check(_ps.notes.back() == ("装备已上锁" if on else "装备已解锁"), "锁定提示 " + str(_ps.notes))


func _prep_enhance() -> bool:
	_begin("旧备战强化")
	var a := str(_uid.a)
	var before := _find("stash", a)
	_prep.select("stash", _index(a))
	if not _check(_prep.press_action("强化") and _ps.approve.is_valid(), "旧备战缺强化确认 " + str(_prep.action_texts())):
		return false
	_check(_link.sent.size() == _base_sent, "确认框前已发请求")
	_ps.accept()
	var id := _expect("enhance", {"uid": a})
	var feed: Array = (_link.sent.back() as Dictionary).get("action", {}).get("feed", [])
	_check(not feed.is_empty() and feed.all(func(u: Variant) -> bool: return u == _uid.b1 or u == _uid.b2), "强化材料不符 " + str(feed))
	_poke("prep")
	if not await _settle(id, "prep"):
		return false
	var after := _find("stash", a)
	for u: Variant in feed:
		_check(_find("stash", str(u)).is_empty(), "材料未被吃掉")
	_check(int(after.get("lv", 0)) > int(before.get("lv", 0)) or int(after.get("exp", 0)) > int(before.get("exp", 0)), "强化未增加等级或经验")
	var cost := _money0 - Profile.lingshi()
	_check(cost > 0 and _ps.notes.back() == "强化完成，花费 %d 灵石" % cost, "强化扣费或提示 " + str(_ps.notes))
	return not _failed


func _shop_buy() -> bool:
	_begin("坊市买入")
	_shop.goto("tool")
	_shop.select(0)
	var goods: Array = _shop.get("_goods")
	if not _check(not goods.is_empty() and str((goods[0] as Dictionary).item.get("use", "")) == "reveal", "坊市首件不是显形符"):
		return false
	var n := _reveals()
	if not _check(_shop.press_action("买 1"), "坊市缺买 1"):
		return false
	var id := _expect("buy", {"sku": "reveal", "quantity": 1})
	_poke("shop")
	if not await _settle(id, "shop"):
		return false
	var cost := _money0 - Profile.lingshi()
	_check(_reveals() == n + 1 and cost > 0, "买入件数或扣费不符")
	return _check(_ss.notes.back() == "买入 1 件，花费 %d 灵石" % cost and _ss.money == Profile.lingshi(), "买入提示 " + str(_ss.notes))


func _shop_sell() -> bool:
	_begin("坊市卖出")
	var c := str(_uid.c)
	var value := int(_find("stash", c).get("value", 0))
	_shop.goto("sell")
	var goods: Array = _shop.get("_goods")
	var pick := -1
	for i in range(goods.size()):
		if str(((goods[i] as Dictionary).item as Dictionary).get("uid", "")) == c:
			pick = i
	if not _check(pick >= 0 and value > 0, "出售栏缺目标装备"):
		return false
	_shop.select(pick)
	if not _check(_shop.press_action("卖出") and _ss.approve.is_valid(), "高品出售缺确认 " + str(_shop.action_texts())):
		return false
	_ss.accept()
	var id := _expect("sell", {"uid": c, "quantity": 1, "index": _index(c)})
	_poke("shop")
	if not await _settle(id, "shop"):
		return false
	_check(_find("stash", c).is_empty() and Profile.lingshi() == _money0 + value, "出售后账本不符")
	return _check(_ss.notes.back() == "卖出 1 件，得 %d 灵石" % value, "出售提示 " + str(_ss.notes))


func _home_ring(store: bool) -> bool:
	_begin("洞府收戒" if store else "洞府取回")
	_home._set_tab(0)
	var j := _reveal_at("stash" if store else "ring")
	if not _check(j >= 0, "洞府找不到显形符"):
		return false
	var n := _reveals()
	var ring := Profile.ring().size()
	_home._select("stash" if store else "ring", j)
	if not _check(_home_press("收进储物戒" if store else "取回仓库"), "洞府缺按钮"):
		return false
	var id := _expect("to-ring" if store else "from-ring", {"index": j})
	_poke("home")
	if not await _settle(id, "home"):
		return false
	_check(Profile.ring().size() == ring + (1 if store else -1) and _reveals() == n + (-1 if store else 1), "储物戒移动不符")
	_check(Profile.lingshi() == _money0, "移动改了余额")
	return _check(_home.notes.back() == "物品已更新", "洞府提示 " + str(_home.notes))


## 服务端账号操作限频（令牌桶）：连点上锁 / 解锁直到被拒，被拒那笔不改账本、不报成功、只提示太快；之后按限频间隔继续。
func _burst() -> bool:
	var a := str(_uid.a)
	for i in range(12):
		_begin("超频")
		var on := not bool(_find("stash", a).get("lk", false))
		_prep.select("stash", _index(a))
		if not _check(_prep.press_action("上锁" if on else "解锁"), "超频缺锁定按钮"):
			return false
		var id := _expect("gear-lock", {"uid": a, "on": on})
		if id == "" or not await _until(func() -> bool: return Profile.remote_actions().pending_request_id() != id, "超频回执"):
			return false
		await _frames(20)
		if _codes == ["RATE_LIMITED"]:
			_check(_good() == _base_good and Profile.lingshi() == _money0 and bool(_find("stash", a).get("lk", false)) != on,
					"限频拒绝改了账本或报了成功")
			_check(_ps.warnings.back() == "操作太快，请稍后再试", "限频提示 " + str(_ps.warnings))
			_rejected.append(id)
			_mark("rate_limited", {"requestId": id, "accepted": i})
			await _pace()
			if bool(_find("stash", a).get("lk", false)):
				return await _prep_lock(false)
			return not _failed
		if not await _settle(id, "prep"):
			return false
	return _check(false, "连点 12 次未触发服务端限频")


## 服务端每 4 秒回一枚令牌；限频后正常操作按真人节奏间隔。
func _pace() -> void:
	await create_timer(4.3).timeout


func _mount() -> bool:
	root.add_child(_ps)
	root.add_child(_ss)
	_ps.page = _prep
	_ss.page = _shop
	_prep.shell = _ps
	_shop.shell = _ss
	_ps.add_child(_prep)
	_ss.add_child(_shop)
	_home.font = ThemeDB.fallback_font
	root.add_child(_home)
	_bs.size = Vector2(1600, 900)
	root.add_child(_bs)
	_bay.shell = _bs
	_bs.page = _bay
	_bs.add_child(_bay)
	_bay.layout(Vector2(1600, 900))
	_bay.focus("badge")
	if not await _bay_idle():
		return false
	return _check(_bay.state() == "detail", "新备战进不了徽章详情")


func _ledger() -> Dictionary:
	var out := {"lingshi": Profile.lingshi(), "ring_cap": Profile.ring_cap()}
	for key: String in ["stash", "gear", "ring", "carry"]:
		var rows: Array = []
		var list: Array = Profile.stash() if key == "stash" else (Profile.gear() if key == "gear" else (Profile.ring() if key == "ring" else Profile.carry()))
		for it: Dictionary in list:
			if str(it.get("kind", "")) == "gear":
				rows.append({"kind": "gear", "uid": str(it.uid), "lv": int(it.get("lv", 0)), "exp": int(it.get("exp", 0)),
						"lk": bool(it.get("lk", false)), "unid": bool(it.get("unid", false))})
			else:
				rows.append({"kind": str(it.get("kind", "")), "use": str(it.get("use", ""))})
		out[key] = rows
	return out


func _run() -> void:
	_mark("started", {"enginePid": OS.get_process_id()})
	for arg: String in OS.get_cmdline_user_args():
		for k: String in _uid:
			if arg.begins_with("--uid-%s=" % k):
				_uid[k] = arg.substr(("--uid-%s=" % k).length())
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-pf36c-real-%s.json" % Crypto.new().generate_random_bytes(16).hex_encode())
	_link = Link.new(_net)
	Profile.bind_remote(_link)
	Profile.remote_actions().failed.connect(func(code: String) -> void: _codes.append(code))
	var ok := _check(_uid.values().all(func(u: Variant) -> bool: return str(u).length() == 36), "缺装备编号参数") \
			and _check(_net.start(), "未启动桌面传输")
	if ok:
		ok = await _until(func() -> bool: return Profile.remote_ready(), "本人账号就绪", 40000)
	if ok:
		_mark("ready", {"sidecarPid": _net.get("_sidecar_pid"), "lingshi": Profile.lingshi(), "ledger": _ledger()})
		ok = await _mount()
	if ok:
		ok = await _bay_identify()
	if ok:
		ok = await _bay_wear(true)
	if ok:
		ok = await _bay_wear(false)
	if ok:
		ok = await _prep_lock(true)
	if ok:
		ok = await _prep_lock(false)
	if ok:
		ok = await _burst()
	for next: Callable in [_prep_enhance, _shop_buy, _shop_sell, _home_ring.bind(true), _home_ring.bind(false)]:
		if ok:
			await _pace()
			ok = await next.call()
	_step = "收尾"
	if ok:
		_check(_link.sent.size() == _ids.size() + _rejected.size(), "请求数与确认、拒绝步数不符")
		_mark("final", {"requests": _link.sent.size(), "pokes": _pokes, "requestIds": _ids, "rejectedIds": _rejected, "ledger": _ledger(),
				"sidecarPid": _net.get("_sidecar_pid")})
	for node: Node in [_ps, _ss, _bs, _home]:
		if is_instance_valid(node):
			node.queue_free()
	await process_frame
	Profile.unbind_remote()
	_net.leave()
	_check(not FileAccess.file_exists(Profile.path_override), "误写本地档")
	_mark("exit", {"ok": not _failed})
	quit(0 if not _failed else 1)
