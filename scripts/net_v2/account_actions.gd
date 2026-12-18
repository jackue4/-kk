extends RefCounted
## 房间传输与角色档案之间只保留一条意图通道。未确认时不乐观改余额、武器或本地文件。

signal refreshed
signal failed(code: String)
# 装备页只认本次已安装的本人档；刷新和恢复不会冒充上次点击成功。
signal action_confirmed(request_id: String)
# 页面只把匹配请求号与轮次的最终法诀回执视为本次保存成功。
signal fajue_confirmed
# 串行账号请求只唤醒当前等待页，失败、离开和超时也必须解除等待。
signal inherit_finished(result: Dictionary)
# 选择、长按凭据及播收结果都用本人版本确认后再更新农场。
signal farm_finished(result: Dictionary)
# 试用演出只消费当前请求确认，偏好另走本轮设置消息。
signal tutorial_finished(result: Dictionary)
signal tutorial_settings_changed

const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")
const VERSION := 1
const TIMEOUT_SECONDS := 15.0

var _source: Variant
var _proxy := Proxy.new()
var _pending := ""
var _pending_fajue := false
var _pending_inherit := ""
var _pending_farm := ""
var _pending_tutorial := ""
var _tutorial_settings: Dictionary = {}
var _tip_seconds: Dictionary = {}
var _tip_retry_ms: Dictionary = {}
var _awaiting := true
var _frozen := false
# 公共基线提供唯一轮次。旧连接的私有片与回执即使 requestId 相同也不能写入新场景。
var _round := 0
var _lobby := false
var _refreshing := false
var _need_refresh := false


func _init(transport: RefCounted) -> void:
	_source = transport
	_source.received.connect(_receive)


func close() -> void:
	if _source != null and _source.received.is_connected(_receive):
		_source.received.disconnect(_receive)
	_source = null
	_clear_pending()
	_proxy.clear()
	_tutorial_settings.clear()
	_tip_seconds.clear()
	_tip_retry_ms.clear()


func field(key: String, fallback: Variant) -> Variant:
	return _proxy.field(key, fallback)


func snapshot() -> Dictionary:
	return _proxy.snapshot()


func is_ready() -> bool:
	return _source != null and bool(_source.ready) and not _awaiting and _proxy.loaded() and not _frozen


func busy() -> bool:
	return not _pending.is_empty() or _frozen


func pending_request_id() -> String:
	return _pending


func select_weapon(weapon: String) -> bool:
	if not is_ready() or busy() or weapon not in ["fist", "sword", "fajue"] or field("weapon", "") == weapon:
		return false
	return _send({"op": "weapon", "weapon": weapon})


# 页面复用当前确认版本和既有互斥，不允许把显示快照、结果或任意消息塞入桥接层。
func view_revision() -> int:
	return _proxy.revision


func _gear_action(action: Dictionary) -> bool:
	if not _lobby or not is_ready() or busy():
		return false
	return _send({"op": "gear", "recoveryId": _round, "action": action})


func has_farm() -> bool:
	return _proxy.has_farm()


func tutorial_settings() -> Dictionary:
	return _tutorial_settings.duplicate(true)


func tutorial_tip_seconds(id: String) -> float:
	return float(_tip_seconds.get(id, 0.0))


func tutorial_tip_elapsed(id: String, dt: float, limit: float) -> void:
	# 显示时长只存在当前账号的客户端内存。达到上限后至多每四秒尝试送一次已读意图。
	if _tutorial_settings.is_empty() or id in _tutorial_settings.mutedTips:
		return
	var elapsed := float(_tip_seconds.get(id, 0.0)) + dt
	_tip_seconds[id] = elapsed
	if elapsed >= limit and Time.get_ticks_msec() >= int(_tip_retry_ms.get(id, 0)):
		if tutorial_action({"op": "mute", "id": id}):
			_tip_retry_ms[id] = Time.get_ticks_msec() + 4000


func tutorial_action(action: Dictionary) -> bool:
	if not is_ready() or busy() or field("tutorial", {}).is_empty():
		return false
	match action.get("op"):
		"trial", "guide-seen":
			if action.size() != 1:
				return false
		"mute":
			var id: Variant = action.get("id")
			if action.size() != 2 or not id is String or id.is_empty() or id.length() > 16:
				return false
		"seen":
			if action.size() != 2 or not _proxy._integer(action.get("level"), 1, int(field("lv", 0))):
				return false
		"offer", "complete", "skip":
			var chapter: Variant = action.get("chapter")
			if action.size() != 2 or chapter not in ["basic", "fajue", "inherit"]:
				return false
			if (action.op == "offer" and chapter == "basic") or (action.op == "skip" and chapter != "basic"):
				return false
		_:
			return false
	return _send({"op": "tutorial", "recoveryId": _round, "action": action.duplicate()})


func _receive_tutorial_settings(data: Dictionary) -> void:
	if _round == 0 or data.get("recoveryId") != _round:
		return
	var level: Variant = data.get("readLevel", 0)
	var muted: Variant = data.get("mutedTips", [])
	var guide: Variant = data.get("guide")
	if (level != null and not _proxy._integer(level, 0, 90)) or (guide != null and not guide is bool):
		return
	if muted == null:
		muted = []
	if not muted is Array or muted.size() > 26:
		return
	for id: Variant in muted:
		if not id is String or id.is_empty() or id.length() > 16:
			return
	_tutorial_settings = {"readLevel": int(level) if level != null else 0, "mutedTips": muted.duplicate(), "guide": guide}
	tutorial_settings_changed.emit()


func farm_now_ms() -> int:
	return _proxy.farm_now_ms()


func farm_action(action: Dictionary) -> bool:
	# 客户端只交操作、目标和最多格数，真实位置与按住时长由房间判断。
	if not _lobby or not is_ready() or busy() or not has_farm():
		return false
	var op: String = action.get("op", "")
	if op == "choose":
		if action.size() != 2 or action.get("seed") not in Proxy.FARM_SEEDS:
			return false
	elif op == "harvest":
		if action.size() != 2 or not action.get("field") is int or action.field < 0 or action.field > 5:
			return false
	elif op in ["hold", "sow"]:
		if not action.get("cell") is int or action.cell < 0 or action.cell >= Proxy.FARM_CELLS \
				or action.get("seed") not in Proxy.FARM_SEEDS:
			return false
		if op == "hold" and action.size() != 3:
			return false
		if op == "sow":
			var count: Variant = action.get("count")
			if not count is int or count < 1 or count > 16:
				return false
			if action.has("holdId"):
				if action.size() != 5 or not action.holdId is String or action.holdId.length() != 32 \
						or not action.holdId.is_valid_hex_number(false):
					return false
			elif action.size() != 4 or count != 1:
				return false
	else:
		return false
	return _send({"op": "farm", "recoveryId": _round, "action": action.duplicate()})


func _fajue_action(action: Dictionary) -> bool:
	# 法诀本来就可在局内重排，和局外装备分开判定，但仍须等待当前轮次的本人档。
	if not is_ready() or busy() or not _proxy.has_fajue():
		return false
	return _send({"op": "fajue", "recoveryId": _round, "action": action})


func has_inherit() -> bool:
	return _proxy.has_inherit()


func submit_inherit(action: Dictionary) -> bool:
	# 这里只预防误点和伪造发放字段，场景、解锁、库存与随机结果由服务端另判。
	if not _lobby or not is_ready() or busy() or not has_inherit() or int(field("lv", 0)) < 7:
		return false
	match action.get("op"):
		"draw":
			if action.size() != 3 or not _proxy._integer(action.get("n"), 1, Proxy.Inh.TEN) or not _proxy._integer(action.get("boost"), 0, int(action.n)):
				return false
		"fuse":
			if action.size() != 2 or not action.get("inputs") is Array or action.inputs.is_empty() or action.inputs.size() > 20:
				return false
			var seen := {}
			var total := 0
			for row: Variant in action.inputs:
				if not row is Dictionary or row.size() != 2 or not row.get("id") is String or not Proxy.Inh.has(row.id) \
						or seen.has(row.id) or not _proxy._integer(row.get("count"), 1, 20):
					return false
				seen[row.id] = true
				total += int(row.count)
			if total > 20:
				return false
		"bind", "unbind", "synth", "decompose":
			if not action.get("id") is String or not Proxy.Inh.has(action.id):
				return false
			if action.op == "decompose":
				if action.size() != 3 or not _proxy._integer(action.get("n"), 1, Proxy.Inh.MAX_CNT):
					return false
			elif action.op == "bind" and action.has("replace"):
				if action.size() != 3 or not action.replace is String or not Proxy.Inh.has(action.replace):
					return false
			elif action.size() != 2:
				return false
		_:
			return false
	return _send({"op": "inherit", "recoveryId": _round, "action": action.duplicate(true)})


func has_fajue() -> bool:
	return _proxy.has_fajue()


func fajue_mark(field_name: String, id: String) -> int:
	return _proxy.fajue_mark(field_name, id)


func configure_fajue(chain: Array, xinfa: Array) -> bool:
	# 只发送完整选择，心法和神通不会按本地试诀台结果写回。
	if chain.size() < 3 or chain.size() > 10 or xinfa.size() > 3:
		return false
	for id: Variant in chain + xinfa:
		if not id is String or id.length() > 16:
			return false
	return _fajue_action({"op": "configure", "chain": chain.duplicate(), "xinfa": xinfa.duplicate()})


func learn_fajue(id: String) -> bool:
	return not id.is_empty() and id.length() <= 16 and _fajue_action({"op": "learn", "id": id})


func _valid_uid(uid: String) -> bool:
	# 先在界面拒绝明显无效的编号，避免侧车异步拒绝后白等回执。
	var hex := uid.replace("-", "")
	return uid.length() == 36 and uid[8] == "-" and uid[13] == "-" and uid[18] == "-" and uid[23] == "-" \
			and uid[14] == "4" and uid[19] in ["8", "9", "a", "b"] and hex.length() == 32 \
			and hex == hex.to_lower() and hex.is_valid_hex_number(false)


func identify(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "identify", "uid": uid})


func identify_all() -> bool:
	return _gear_action({"op": "identify-all"})


func enhance(uid: String, feed: Array) -> bool:
	if not _valid_uid(uid) or feed.is_empty() or feed.size() > 60:
		return false
	var seen := {}
	for id: Variant in feed:
		if not id is String or not _valid_uid(id) or id == uid or seen.has(id):
			return false
		seen[id] = true
	return _gear_action({"op": "enhance", "uid": uid, "feed": feed.duplicate()})


# 批量分解只携带选中的独立实例号，价值和碎片品阶由服务端在同一笔交易中计算。
func salvage(uids: Array) -> bool:
	if uids.is_empty() or uids.size() > 60:
		return false
	var seen := {}
	for uid: Variant in uids:
		if not uid is String or not _valid_uid(uid) or seen.has(uid):
			return false
		seen[uid] = true
	return _gear_action({"op": "salvage", "uids": uids.duplicate()})


func enhance_auto(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "enhance-auto", "uid": uid})


func equip(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "equip", "uid": uid})


func unequip(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "unequip", "uid": uid})


func set_lock(uid: String, on: bool) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "gear-lock", "uid": uid, "on": on})


func buy(sku: String, quantity := 1) -> bool:
	# 买十件只发送一次请求，实际购得几件由确认版库存前后差值决定。
	if sku in ["reveal", "rune"]:
		if quantity not in [1, 10]:
			return false
	else:
		var ids := sku.split(":")
		if quantity != 1 or ids.size() != 3 or ids[0] != "gear" or ids[1] not in ["0", "1"] or ids[2] not in Proxy.Gear.D.SLOTS:
			return false
	return _gear_action({"op": "buy", "sku": sku, "quantity": quantity})


func take_kit() -> bool:
	return _gear_action({"op": "kit"})


func upgrade_ring() -> bool:
	var cap := int(field("ring_cap", 0))
	return cap in [1, 2, 3] and _gear_action({"op": "upgrade-ring", "cap": cap})


func sell_junk() -> bool:
	return _gear_action({"op": "sell-junk", "revision": _proxy.revision})


func _position(op: String, index: int, quantity := 1) -> bool:
	# 普通物品没有实例号，必须把看到的下标和确认版本绑定。装备额外匹配实例号。
	var key := "carry" if op == "unpack" else ("ring" if op == "from-ring" else "stash")
	var item := _proxy.item_at(key, index)
	if item.is_empty() or (op == "pack" and item.kind != "tool"):
		return false
	var action := {"op": op, "index": index, "revision": _proxy.revision}
	if item.kind == "gear":
		action["uid"] = item.uid
	if op == "sell":
		if quantity < 1 or quantity > 99 or (item.kind == "gear" and quantity != 1):
			return false
		action["quantity"] = quantity
	return _gear_action(action)


func sell(index: int, quantity := 1) -> bool:
	return _position("sell", index, quantity)


func pack(index: int) -> bool:
	return _position("pack", index)


func unpack(index: int) -> bool:
	return _position("unpack", index)


func to_ring(index: int) -> bool:
	return _position("to-ring", index)


func from_ring(index: int) -> bool:
	return _position("from-ring", index)


func refresh() -> bool:
	# 提交未确认时只允许主动对账，不能重发原有消耗。
	return _send({"op": "refresh"})


func _send(intent: Dictionary) -> bool:
	if _source == null or _round == 0 or not bool(_source.ready) or not _pending.is_empty():
		return false
	# 同一请求号贯穿回执和服务端流水，重连后绝不自动重放在途消息。
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	if id.length() != 32:
		return false
	intent["requestId"] = id
	intent["version"] = VERSION
	_proxy.discard()
	_pending = id
	_pending_fajue = intent.op == "fajue"
	_pending_inherit = str(intent.action.op) if intent.op == "inherit" else ""
	_pending_farm = str(intent.action.op) if intent.op == "farm" else ""
	_pending_tutorial = str(intent.action.op) if intent.op == "tutorial" else ""
	_refreshing = intent.op == "refresh"
	if not bool(_source.account_action(intent)):
		_clear_pending()
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.create_timer(TIMEOUT_SECONDS).timeout.connect(_timeout.bind(id), CONNECT_ONE_SHOT)
	return true


func _clear_pending(code := "SAVE_UNCONFIRMED") -> void:
	# 切图、断线与超时都释放旧等待，后续基线只能恢复快照，不能替旧法诀请求报成功。
	_pending = ""
	_pending_fajue = false
	if _pending_inherit != "":
		_pending_inherit = ""
		inherit_finished.emit({"ok": false, "code": code})
	if _pending_farm != "":
		var op := _pending_farm
		_pending_farm = ""
		farm_finished.emit({"ok": false, "op": op, "code": code})
	if _pending_tutorial != "":
		var op := _pending_tutorial
		_pending_tutorial = ""
		tutorial_finished.emit({"ok": false, "op": op, "code": code})


func _timeout(id: String) -> void:
	if _pending != id:
		return
	_clear_pending()
	_proxy.discard()
	_frozen = true
	failed.emit("SAVE_UNCONFIRMED")


func _repair(code: String) -> void:
	# 只重取一次完整视图，不重放原操作。若对账本身也损坏，保持冻结并交由用户主动重试。
	var retry := _pending.is_empty() or not _refreshing
	_clear_pending()
	_proxy.discard()
	_frozen = true
	_need_refresh = retry and not bool(_source.ready)
	if retry and bool(_source.ready):
		refresh()
	failed.emit(code)


func _part_timeout(round_id: int, request: String, target: int) -> void:
	if _source != null and round_id == _round and request == _pending and _proxy.incomplete(target):
		_repair("ACCOUNT_GAP")


func _install(version: Variant, require_snapshot: bool, detail: Variant = null, farm_detail: Variant = null, tutorial_detail: Variant = null) -> void:
	if not _proxy.install(version, require_snapshot):
		_repair("ACCOUNT_GAP")
		return
	# 回执和全部分片同时匹配才展示。重复请求只有账本，不拿旧结果冒充新抽取。
	var confirmed_inherit := _pending_inherit
	_pending_inherit = ""
	var confirmed_fajue := _pending_fajue
	var confirmed_farm := _pending_farm
	var farm_request := _pending
	var action_request := _pending if not _refreshing and not _awaiting else ""
	var confirmed_tutorial := _pending_tutorial
	_pending_tutorial = ""
	_pending_farm = ""
	_clear_pending()
	_awaiting = false
	_frozen = false
	_need_refresh = false
	if confirmed_inherit != "":
		if is_ready() and detail is Dictionary and detail.get("op") == confirmed_inherit:
			var result: Dictionary = detail.duplicate(true)
			result["ok"] = true
			inherit_finished.emit(result)
		else:
			inherit_finished.emit({"ok": false, "code": "ACCOUNT_REFRESHED"})
	if confirmed_farm != "":
		if is_ready() and farm_detail is Dictionary and farm_detail.get("op") == confirmed_farm:
			var farm_result: Dictionary = farm_detail.duplicate(true)
			farm_result["ok"] = true
			farm_result["requestId"] = farm_request
			farm_finished.emit(farm_result)
		else:
			# 同号重放及单纯恢复只有确认档，旧收获提示不能再次当作新入仓。
			farm_finished.emit({"ok": false, "op": confirmed_farm, "code": "ACCOUNT_REFRESHED"})
	if confirmed_tutorial != "":
		# 重放可能只返回同版本的本人档。没有本次专属的服务端明细就不重复播放试用。
		var ok: bool = is_ready() and not action_request.is_empty() and tutorial_detail is Dictionary \
				and tutorial_detail.get("op") == confirmed_tutorial
		tutorial_finished.emit({"ok": ok, "op": confirmed_tutorial, "requestId": action_request})
	if is_ready():
		if not action_request.is_empty():
			action_confirmed.emit(action_request)
		if confirmed_fajue:
			fajue_confirmed.emit()
		refreshed.emit()


func _receive(kind: String, data: Dictionary, _positions: PackedFloat32Array) -> void:
	match kind:
		"state":
			if data.get("state") == "ready":
				# 建场时可能先收到缓存的私有档，待传输也就绪后才开放操作。
				if _need_refresh:
					_need_refresh = false
					refresh()
				elif is_ready():
					refreshed.emit()
			else:
				_awaiting = true
				_clear_pending()
				_round = 0
				_lobby = false
				_need_refresh = false
				_proxy.discard()
				if data.get("state") == "closed":
					_proxy.clear()
		"baseline":
			# 轮次由传输层单调校验，尚未收到新的本人基线时只允许显示之前的完整缓存。
			_round = int(data.get("recoveryId", 0))
			_tutorial_settings.clear()
			_lobby = data.get("scene") is Dictionary and data.scene.get("mapId") == "lobby"
			_awaiting = true
			_clear_pending()
			_proxy.discard()
		"game:tutorial-settings":
			_receive_tutorial_settings(data)
		"game:account":
			if _round == 0 or data.get("recoveryId") != _round or data.get("requestId") != _pending:
				return
			if _pending.is_empty() and _frozen and not _awaiting:
				return
			match _proxy.collect(data, _awaiting or (_refreshing and not _pending.is_empty())):
				"staged":
					# 有在途意图时，等其回执也核对版本，通过后一次性公开新字典。
					if _pending.is_empty():
						_install(data.revision, _awaiting)
				"wait":
					var tree := Engine.get_main_loop() as SceneTree
					if data.index == 0 and tree != null:
						tree.create_timer(5.0).timeout.connect(_part_timeout.bind(_round, _pending, int(data.revision)), CONNECT_ONE_SHOT)
				"gap":
					_repair("ACCOUNT_GAP")
				"invalid":
					_repair("INVALID_ACCOUNT")
		"game:account-result":
			if _pending.is_empty() or data.get("requestId") != _pending or data.get("version") != VERSION \
					or data.get("recoveryId") != _round:
				return
			var code := str(data.get("code", "SAVE_FAILED"))
			if code == "OK":
				_install(data.get("revision"), _refreshing, data.get("inherit"), data.get("farm"), data.get("tutorial"))
			elif code == "STALE_ACCOUNT":
				# 下标可能已经移动。只刷新一次，不替用户再次执行买卖或转移。
				_repair(code)
			else:
				_clear_pending(code)
				_proxy.discard()
				if code in ["COMMIT_UNKNOWN", "LEASE_LOST", "NOT_READY"]:
					_frozen = true
				failed.emit(code)
		"game:save-error":
			var code := str(data.get("code", "SAVE_FAILED"))
			if code in ["COMMIT_UNKNOWN", "LEASE_LOST", "LEASE_BUSY"]:
				_frozen = true
			failed.emit(code)
