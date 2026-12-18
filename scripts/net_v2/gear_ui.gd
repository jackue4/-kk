extends RefCounted
## 旧界面共享账号已有的单笔互斥。只记录本人请求和发出时的选择，绝不把刷新、恢复或另一页的回执当成本页消费成功。

const Profile := preload("res://scripts/raid_profile.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Actions := preload("res://scripts/net_v2/account_actions.gd")
const ALLOWED := ["identify", "identify_all", "enhance", "set_lock", "equip", "unequip", "buy",
		"take_kit", "upgrade_ring", "salvage", "sell_junk", "sell", "pack", "unpack", "to_ring", "from_ring", "submit_inherit"]
const MOVES := {"stash>gear": "equip", "gear>stash": "unequip", "stash>carry": "pack",
		"carry>stash": "unpack", "stash>ring": "to_ring", "ring>stash": "from_ring"}

var _host: Control
var _shell: Control
var _actions: Actions
var _revision := 0
var _choice := 0
var _ticket := {}


func _init(host: Control, shell: Control = null) -> void:
	_host = host
	_shell = shell
	_actions = Profile.remote_actions()
	if _actions != null:
		_revision = _actions.view_revision()
		_actions.action_confirmed.connect(_confirmed)
		_actions.failed.connect(_failed)
		_actions.refreshed.connect(_refreshed)
		host.tree_exiting.connect(_close, CONNECT_ONE_SHOT)


func _close() -> void:
	# 退场动画结束后不再持有任何旧页的回调，原请求仍由账号层等待。
	_actions.action_confirmed.disconnect(_confirmed)
	_actions.failed.disconnect(_failed)
	_actions.refreshed.disconnect(_refreshed)
	_ticket.clear()
	_host = null
	_shell = null
	_actions = null


func _live() -> bool:
	if not is_instance_valid(_host) or not _host.is_inside_tree() or _host.is_queued_for_deletion() \
			or not _host.is_visible_in_tree() or Profile.remote_actions() != _actions:
		return false
	# 壳切页后有一小段旧页仍可见的淡出，不能把旧动画或旧选择带到新页。
	return _shell == null or (is_instance_valid(_shell) and not _shell.is_queued_for_deletion() \
			and ("page" not in _shell or _shell.get("page") == _host))


func changed() -> void:
	_choice += 1


func guard(fn: Callable) -> Callable:
	# 等确认框期间可能重新选格或仓库换版，原索引和原材料组合随即失效。
	var choice := _choice
	var version := _revision
	return func() -> void:
		if _live() and choice == _choice and version == _revision and fn.is_valid():
			fn.call()


func _note(text: String, good := false) -> void:
	if _live():
		if _shell != null:
			_shell.call("ok" if good else "warn", text)
		else:
			_host.call("_gear_note", text, good)


func request(op: String, args: Array = []) -> bool:
	if not _live() or _actions == null or op not in ALLOWED:
		return false
	if not _actions.is_ready() or _actions.busy():
		# 结果不明时，下一次点击只尝试重读。不得排队重放扣费或在别的入口绕开冻结。
		if _actions.busy() and _actions.pending_request_id().is_empty():
			_actions.refresh()
		_note("正在核对账号，请等待确认")
		return false
	if _actions.view_revision() != _revision:
		_refreshed()
		_note("物品已变化，请重新选择")
		return false
	var count := Profile.stash().size() if op in ["buy", "sell_junk"] else 0
	# 分解结果按本人前后两版已确认余额计算，达到上限时不把预览数当成实发数。
	var shards: Array = Profile.remote_inherit().get("shard_tiers", []).duplicate() if op == "salvage" else []
	var money := Profile.lingshi()
	if not bool(_actions.callv(op, args)):
		_note("操作未提交，请在主城核对物品和解锁条件")
		return false
	_ticket = {"id": _actions.pending_request_id(), "choice": _choice, "revision": _revision,
			"op": op, "args": args.duplicate(true), "count": count, "money": money, "shards": shards}
	return true


func move(src: String, index: int, dst: String, item: Dictionary) -> bool:
	var op := str(MOVES.get(src + ">" + dst, ""))
	if item.is_empty() or op == "":
		return false
	return request(op, [str(item.get("uid", ""))] if op in ["equip", "unequip"] else [index])


func _failed(code: String) -> void:
	if _ticket.is_empty():
		return
	var same := int(_ticket.choice) == _choice
	_ticket.clear()
	if not same:
		return
	var msg := "操作未完成，请核对物品"
	match code:
		"COMMIT_UNKNOWN", "LEASE_LOST", "SAVE_UNCONFIRMED", "NOT_READY":
			msg = "结果尚未确认，下一次点击只核对账号"
		"STALE_ACCOUNT", "ACCOUNT_GAP", "ITEM_MISSING", "GEAR_NOT_FOUND":
			msg = "库存已更新，请重新选择"
		"INSUFFICIENT_LINGSHI":
			msg = "灵石不足"
		"STASH_FULL", "RING_FULL", "INVALID_CARRY":
			msg = "没有足够的空格"
		"IN_RAID":
			msg = Profile.RAID_LOCK
		"GEAR_LOCKED":
			msg = "装备已上锁"
		"BUSY", "RATE_LIMITED":
			msg = "操作太快，请稍后再试"
	_note(msg)


func _refreshed() -> void:
	if not _ticket.is_empty() and _actions.pending_request_id() != str(_ticket.id):
		_ticket.clear()
	if _revision == _actions.view_revision() or not _live():
		return
	_revision = _actions.view_revision()
	changed()
	_host.call("_gear_redraw", "", [])


func _confirmed(request_id: String) -> void:
	if request_id == "" or request_id != _ticket.get("id"):
		return
	var ticket := _ticket
	_ticket = {}
	if not _live() or _choice != int(ticket.choice) or _actions.view_revision() <= int(ticket.revision):
		return
	_revision = _actions.view_revision()
	changed()
	if ticket.op == "salvage":
		# 只给本页回传已确认的差额，断线后的单纯刷新不播成功。
		var after: Array = Profile.remote_inherit().get("shard_tiers", [])
		var credited := []
		for i in mini(after.size(), ticket.shards.size()):
			credited.append(int(after[i]) - int(ticket.shards[i]))
		_host.call("_gear_redraw", ticket.op, [ticket.args[0], credited])
		return
	_host.call("_gear_redraw", ticket.op, ticket.args)
	# 只看确认后的实际件数和余额差。十连可能只买到部分，售价也可能因来源不同而不同。
	var delta := Profile.lingshi() - int(ticket.money)
	var text := "物品已更新"
	match str(ticket.op):
		"buy":
			text = "买入 %d 件，花费 %d 灵石" % [Profile.stash().size() - int(ticket.count), -delta]
		"sell":
			text = "卖出 %d 件，得 %d 灵石" % [int(ticket.args[1]), delta]
		"sell_junk":
			text = "卖出 %d 件，得 %d 灵石" % [int(ticket.count) - Profile.stash().size(), delta]
		"identify", "identify_all":
			text = "鉴定完成，花费 %d 灵石" % -delta
		"enhance":
			text = "强化完成，花费 %d 灵石" % -delta
		"take_kit":
			text = "已领取补给，徽章与手套已穿戴"
		"upgrade_ring":
			text = "储物戒扩到 %d 格" % Profile.ring_cap()
		"set_lock":
			text = "装备已上锁" if ticket.args[1] else "装备已解锁"
		"submit_inherit":
			text = "本命传承已更新"
	_note(text, true)


static func sku(it: Dictionary) -> String:
	# 商品只给货号，不带本地货架生成的装备实例、价格或鉴定结果。
	if it.get("kind") == "tool":
		return str(it.get("use", ""))
	if it.get("kind") == "gear":
		return "gear:%d:%s" % [int(it.tier), str(it.slot)]
	return ""


static func ring_price() -> int:
	if not Profile.is_remote():
		return Profile.ring_next_price()
	var cap := Profile.ring_cap()
	return Profile.RING_PRICE[cap + 1] if cap >= 1 and cap < Profile.RING_MAX else -1


static func kit_ok() -> bool:
	# 远端只按当前账本显示资格，实际领取仍由服务端在同一笔事务内重查。
	if not Profile.is_remote():
		return Profile.kit_ok()
	if not Profile.remote_ready() or Profile.lingshi() >= Profile.KIT_LINE or not Profile.gear().is_empty():
		return false
	for item: Dictionary in Profile.stash():
		if Gear.is_gear(item):
			return false
	return true


static func identify_cost() -> Array:
	if not Profile.is_remote():
		return Profile.identify_all_cost()
	var n := 0
	var cost := 0
	for item: Dictionary in Profile.stash():
		if Gear.is_gear(item) and Gear.unid(item):
			n += 1
			cost += int(item.ident_cost)
	return [n, cost]


static func sell_price(stash: Array, index: int, count: int) -> int:
	if index < 0 or index >= stash.size():
		return 0
	if count == 1 or not Profile.is_remote():
		return int(stash[index].get("value", 0)) * count
	# 多件出售从后往前选同种，深度不同的异植要按每件已确认的价值相加。
	var key := Profile.stack_key(stash[index])
	var amount := 0
	for i in range(stash.size() - 1, -1, -1):
		if Profile.stack_key(stash[i]) == key:
			amount += int(stash[i].get("value", 0))
			count -= 1
			if count == 0:
				break
	return amount
