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
# 试用演出只消费当前请求确认，偏好另走本轮设置消息。
signal tutorial_finished(result: Dictionary)
signal tutorial_settings_changed
# QUEST-01：领奖、换任务、选传承的本次结果。gain 只用来播动画，余额看本人档。
signal quest_finished(result: Dictionary)
# NET-01：新手任务、座驾、已读标记的账号副本到了（或重连后又对了一遍）。
signal notes_changed
# 服务端记的这张图的探索进度，data 为空 = 服务端还没有这张图。
signal map_received(level: String, data: Dictionary)
# SEASON-01：都市计划的领奖、换经验、赠礼和付款结果。付款分下单和付款两次请求，各回各的。
signal season_finished(result: Dictionary)

const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")
const VERSION := 1
const TIMEOUT_SECONDS := 15.0
# 冻结后自己去核对账号，间隔逐次拉长。
const THAW_WAITS := [1.0, 3.0, 6.0, 12.0, 20.0]
const NOTE_TIMEOUT := 10.0
const NOTE_RETRY := 4.0
# 这些回执说明内容本身不被接受，再发一遍结果一样。
const NOTE_DROP := ["INVALID_ACTION", "VALIDATION_FAILED", "NOT_OWNED"]

var _source: Variant
var _proxy := Proxy.new()
var _pending := ""
var _pending_fajue := false
var _pending_inherit := ""
var _pending_tutorial := ""
var _pending_quest := ""
var _pending_season := ""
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
# 只有本机打、服务端核对收益的房间才打开：自动核对账号、收发随账号走的进度。
var field_mode := false
var _lost := false            # 号已经不归这个连接了，等重新进房
var _thaw_step := 0
var _thaw_on := false
# 进度类意图另走一条队列，和上面的操作互不等待。同一个键只留最新的一份。
var _notes: Dictionary = {}
var _notes_stamp := 0
var _note_queue: Dictionary = {}
var _note_id := ""
var _note_key := ""
var _note_action: Dictionary = {}
var _note_hold := false
var _note_misses := 0
var _map_parts: Array = []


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
	_notes.clear()
	_note_queue.clear()
	_note_id = ""


func field(key: String, fallback: Variant) -> Variant:
	return _proxy.field(key, fallback)


func snapshot() -> Dictionary:
	return _proxy.snapshot()


func is_ready() -> bool:
	return _source != null and bool(_source.ready) and not _awaiting and _proxy.loaded() and not _frozen


## 能不能继续打：本人档到了、号还在手里。存档一时没对上账只挡买卖和换装，不把人定在原地
func can_play() -> bool:
	return _source != null and bool(_source.ready) and not _awaiting and _proxy.loaded() and not _lost


func busy() -> bool:
	return not _pending.is_empty() or _frozen


func pending_request_id() -> String:
	return _pending


func select_weapon(weapon: String) -> bool:
	if not is_ready() or busy() or weapon not in ["fist", "sword", "fajue"] or field("weapon", "") == weapon:
		return false
	return _send({"op": "weapon", "weapon": weapon})


# 页面复用当前确认版本和既有互斥，不允许把显示快照、结果或任意消息塞入桥接层。
## 跨日重取时版本号不变、内容变了，要靠这个认
func view_installs() -> int:
	return _proxy.installs


func view_revision() -> int:
	return _proxy.revision


func _gear_action(action: Dictionary) -> bool:
	if not _lobby or not is_ready() or busy():
		return false
	return _send({"op": "gear", "recoveryId": _round, "action": action})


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
		"trial":
			if action.size() != 1:
				return false
		"mute":
			var id: Variant = action.get("id")
			if action.size() != 2 or not id is String or id.is_empty() or id.length() > 16:
				return false
		"seen":
			if action.size() != 2 or not _proxy._integer(action.get("level"), 1, int(field("lv", 0))):
				return false
		_:
			return false
	return _send({"op": "tutorial", "recoveryId": _round, "action": action.duplicate()})


func _receive_tutorial_settings(data: Dictionary) -> void:
	if _round == 0 or data.get("recoveryId") != _round:
		return
	var level: Variant = data.get("readLevel", 0)
	var muted: Variant = data.get("mutedTips", [])
	if level != null and not _proxy._integer(level, 0, 90):
		return
	if muted == null:
		muted = []
	if not muted is Array or muted.size() > 26:
		return
	for id: Variant in muted:
		if not id is String or id.is_empty() or id.length() > 16:
			return
	_tutorial_settings = {"readLevel": int(level) if level != null else 0, "mutedTips": muted.duplicate()}
	tutorial_settings_changed.emit()


## 服务端时间（毫秒），没收到时为 0
func now_ms() -> int:
	return _proxy.now_ms()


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
			if action.size() != 2 or action.get("n") not in [1, Proxy.Inh.TEN]:
				return false
		"bind", "unbind":
			if not action.get("id") is String or not Proxy.Inh.has(action.id):
				return false
			if action.op == "bind" and action.has("replace"):
				if action.size() != 3 or not action.replace is String or not Proxy.Inh.has(action.replace):
					return false
			elif action.size() != 2:
				return false
		"train":
			# 份数够不够、满没满级由服务端再查
			if action.size() != 3 or not action.get("id") is String or not Proxy.Inh.has(action.id) \
					or not _proxy._integer(action.get("n"), 1, Proxy.Inh.MAX_CNT):
				return false
		"awaken":
			if action.size() != 2 or not action.get("id") is String or not Proxy.Inh.has(action.id):
				return false
		_:
			return false
	return _send({"op": "inherit", "recoveryId": _round, "action": action.duplicate(true)})


## QUEST-01：领奖和换任务在局内也行，选传承只在大厅。进度够不够由服务端判
func submit_quest(action: Dictionary) -> bool:
	if not is_ready() or busy() or int(field("lv", 0)) < 7:
		return false
	match action.get("op"):
		"claim":
			if action.size() != 2 or not action.get("at") is String:
				return false
		"swap":
			if action.size() != 2 or not action.get("slot") is String:
				return false
		"choose":
			if not _lobby or action.size() != 3 or not action.get("pick") is String or not Proxy.Inh.has(str(action.get("id"))):
				return false
		_:
			return false
	return _send({"op": "quest", "recoveryId": _round, "action": action.duplicate()})


## SEASON-01：只有做完任务换经验和「看过了」在局内也行，其余回大厅。该不该给、给多少由服务端定
func submit_season(action: Dictionary) -> bool:
	if not is_ready() or busy() or int(field("lv", 0)) < 7:
		return false
	var op := str(action.get("op", ""))
	if not _lobby and op not in ["task", "seen"]:
		return false
	match op:
		"claim", "task":
			if action.size() != 2 or not action.get("at") is String:
				return false
		"gift":
			if action.size() != 3 or not action.get("season") is int or not Proxy.Inh.has(str(action.get("id"))):
				return false
		"order":
			if action.size() != 3 or action.get("sku") not in ["plus", "max", "up", "lv"] or not action.get("n") is int:
				return false
		"pay":
			if action.size() != 2 or str(action.get("id")).length() != 32:
				return false
		"seen":
			if action.size() != 1:
				return false
		_:
			return false
	return _send({"op": "season", "recoveryId": _round, "action": action.duplicate()})


## 当前轮次：任务的局内进度只认同一轮的
func round_id() -> int:
	return _round


func in_lobby() -> bool:
	return _lobby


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


func enhance_auto(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "enhance-auto", "uid": uid})


func equip(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "equip", "uid": uid})


func unequip(uid: String) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "unequip", "uid": uid})


func set_lock(uid: String, on: bool) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "gear-lock", "uid": uid, "on": on})


func buy(sku: String, quantity := 1) -> bool:
	# 买几件都只发送一次请求，实际购得几件由确认版库存前后差值决定。
	if sku in ["reveal", "rune"]:
		if quantity < 1 or quantity > 10:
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


## 仓库再加十格。带上现在的格数，连点两次时第二次对不上，不会多扣
func upgrade_stash() -> bool:
	var cap := int(field("stash_cap", 0))
	return Proxy.Econ.stash_price(cap) > 0 and _gear_action({"op": "upgrade-stash", "cap": cap})


## 定制一件装备：部位和套装自选，等级、品质和词条由服务端定
func order_gear(slot: String, set_id: String) -> bool:
	return slot in Proxy.Gear.D.SLOTS and Proxy.Gear.D.SETS.has(set_id) \
			and _gear_action({"op": "order", "slot": slot, "set": set_id})


## 重校 line 那条副词条。新词条先由服务端存好再下发，之后用 recal_choose 决定留哪条
func recal(uid: String, line: int) -> bool:
	return _valid_uid(uid) and line >= 0 and line < 4 and _gear_action({"op": "recal", "uid": uid, "line": line})


func recal_choose(uid: String, take: bool) -> bool:
	return _valid_uid(uid) and _gear_action({"op": "recal-take" if take else "recal-keep", "uid": uid})


func buy_vehicle(id: String) -> bool:
	return Proxy.Econ.VEHICLES.has(id) and _gear_action({"op": "buy-vehicle", "id": id})


## 剑光外观：买下就换上；换回默认那套也走 wear
func buy_skin(id: String) -> bool:
	return Proxy.Econ.SWORD_SKINS.has(id) and _gear_action({"op": "buy-skin", "id": id})


func wear_skin(id: String) -> bool:
	return (id == "aurora" or Proxy.Econ.SWORD_SKINS.has(id)) and _gear_action({"op": "wear-skin", "id": id})


## 卖一批：picks = [[仓库下标, 件数]…]。下标和确认版本绑死，版本变了服务端整笔拒绝，不会卖错
func sell(picks: Array) -> bool:
	if picks.is_empty() or picks.size() > 60:
		return false
	var out: Array = []
	var seen := {}
	for p: Variant in picks:
		if not p is Array or p.size() != 2 or not _proxy._integer(p[0], 0, 120 * 99) or not _proxy._integer(p[1], 1, 99) or seen.has(int(p[0])):
			return false
		var item := _proxy.item_at("stash", int(p[0]))
		if item.is_empty() or (item.kind == "gear" and int(p[1]) != 1):
			return false
		seen[int(p[0])] = true
		out.append([int(p[0]), int(p[1])])
	return _gear_action({"op": "sell", "revision": _proxy.revision, "picks": out})


func _position(op: String, index: int) -> bool:
	# 普通物品没有实例号，必须把看到的下标和确认版本绑定。装备额外匹配实例号。
	var key := "carry" if op == "unpack" else ("ring" if op == "from-ring" else "stash")
	var item := _proxy.item_at(key, index)
	if item.is_empty() or (op == "pack" and item.kind != "tool"):
		return false
	var action := {"op": op, "index": index, "revision": _proxy.revision}
	if item.kind == "gear":
		action["uid"] = item.uid
	return _gear_action(action)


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
	_pending_tutorial = str(intent.action.op) if intent.op == "tutorial" else ""
	_pending_quest = str(intent.action.op) if intent.op == "quest" else ""
	_pending_season = str(intent.action.op) if intent.op == "season" else ""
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
	if _pending_tutorial != "":
		var op := _pending_tutorial
		_pending_tutorial = ""
		tutorial_finished.emit({"ok": false, "op": op, "code": code})
	if _pending_quest != "":
		var quest_op := _pending_quest
		_pending_quest = ""
		quest_finished.emit({"ok": false, "op": quest_op, "code": code})
	if _pending_season != "":
		var season_op := _pending_season
		_pending_season = ""
		season_finished.emit({"ok": false, "op": season_op, "code": code})


## 账号冻住以后重取一份，不重发原请求。手机总控隔几秒叫一次：不管是哪一页丢的回执，页面关了也会接着取
func retry_quest() -> void:
	if _frozen and not _awaiting and _pending.is_empty():
		refresh()


func _freeze() -> void:
	_frozen = true
	if field_mode and not _thaw_on and not _lost:
		_thaw_on = true
		_wait(float(THAW_WAITS[mini(_thaw_step, THAW_WAITS.size() - 1)]), _thaw)


## 只重取账号，不重发原来的操作
func _thaw() -> void:
	_thaw_on = false
	if _source == null or not _frozen or _lost or _awaiting:
		return
	_thaw_step += 1
	if not _pending.is_empty() or not refresh():
		_freeze()


func _wait(seconds: float, done: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.create_timer(seconds).timeout.connect(done, CONNECT_ONE_SHOT)


func _timeout(id: String) -> void:
	if _pending != id:
		return
	_clear_pending()
	_proxy.discard()
	_freeze()
	failed.emit("SAVE_UNCONFIRMED")


func _repair(code: String) -> void:
	# 只重取一次完整视图，不重放原操作。若对账本身也损坏，保持冻结并交由用户主动重试。
	var retry := _pending.is_empty() or not _refreshing
	_clear_pending()
	_proxy.discard()
	_freeze()
	_need_refresh = retry and not bool(_source.ready)
	if retry and bool(_source.ready):
		refresh()
	failed.emit(code)


func _part_timeout(round_id: int, request: String, target: int) -> void:
	if _source != null and round_id == _round and request == _pending and _proxy.incomplete(target):
		_repair("ACCOUNT_GAP")


func _install(version: Variant, require_snapshot: bool, detail: Variant = null, tutorial_detail: Variant = null, quest_detail: Variant = null, season_detail: Variant = null) -> void:
	if not _proxy.install(version, require_snapshot):
		_repair("ACCOUNT_GAP")
		return
	# 回执和全部分片同时匹配才展示。重复请求只有账本，不拿旧结果冒充新抽取。
	var confirmed_inherit := _pending_inherit
	_pending_inherit = ""
	var confirmed_fajue := _pending_fajue
	var action_request := _pending if not _refreshing and not _awaiting else ""
	var confirmed_tutorial := _pending_tutorial
	_pending_tutorial = ""
	var confirmed_quest := _pending_quest
	_pending_quest = ""
	var confirmed_season := _pending_season
	_pending_season = ""
	_clear_pending()
	var first := _awaiting
	_awaiting = false
	_frozen = false
	_lost = false
	_thaw_step = 0
	_need_refresh = false
	if field_mode:
		if first:
			_note_hold = false
			_note_misses = 0
			_note_queue["open"] = {"k": "open"}
		_pump_notes.call_deferred()
	if confirmed_inherit != "":
		if is_ready() and detail is Dictionary and detail.get("op") == confirmed_inherit:
			var result: Dictionary = detail.duplicate(true)
			result["ok"] = true
			inherit_finished.emit(result)
		else:
			inherit_finished.emit({"ok": false, "code": "ACCOUNT_REFRESHED"})
	if confirmed_tutorial != "":
		# 重放可能只返回同版本的本人档。没有本次专属的服务端明细就不重复播放试用。
		var ok: bool = is_ready() and not action_request.is_empty() and tutorial_detail is Dictionary \
				and tutorial_detail.get("op") == confirmed_tutorial
		tutorial_finished.emit({"ok": ok, "op": confirmed_tutorial, "requestId": action_request})
	if confirmed_quest != "":
		if is_ready() and quest_detail is Dictionary and quest_detail.get("op") == confirmed_quest:
			var quest_result: Dictionary = quest_detail.duplicate(true)
			quest_result["ok"] = true
			quest_finished.emit(quest_result)
		else:
			quest_finished.emit({"ok": false, "op": confirmed_quest, "code": "ACCOUNT_REFRESHED"})
	if confirmed_season != "":
		if is_ready() and season_detail is Dictionary and season_detail.get("op") == confirmed_season:
			var season_result: Dictionary = season_detail.duplicate(true)
			season_result["ok"] = true
			season_finished.emit(season_result)
		else:
			season_finished.emit({"ok": false, "op": confirmed_season, "code": "ACCOUNT_REFRESHED"})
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
				_pump_notes.call_deferred()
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
				_requeue_note()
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
			_requeue_note()
			_proxy.discard()
		"game:notes":
			_receive_notes(data)
		"game:map":
			if data.get("recoveryId") == _round and _note_key == "get:" + str(data.get("level")):
				_map_parts.append(data)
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
			if not _note_id.is_empty() and data.get("requestId") == _note_id:
				if data.get("recoveryId") == _round:
					_note_result(str(data.get("code", "SAVE_FAILED")))
				return
			if _pending.is_empty() or data.get("requestId") != _pending or data.get("version") != VERSION \
					or data.get("recoveryId") != _round:
				return
			var code := str(data.get("code", "SAVE_FAILED"))
			if code == "OK":
				_install(data.get("revision"), _refreshing, data.get("inherit"), data.get("tutorial"), data.get("quest"), data.get("season"))
			elif code == "STALE_ACCOUNT":
				# 下标可能已经移动。只刷新一次，不替用户再次执行买卖或转移。
				_repair(code)
			else:
				_clear_pending(code)
				_proxy.discard()
				_lost = _lost or code == "LEASE_LOST"
				if code in ["COMMIT_UNKNOWN", "LEASE_LOST", "NOT_READY"]:
					_freeze()
				failed.emit(code)
		"game:save-error":
			var code := str(data.get("code", "SAVE_FAILED"))
			_lost = _lost or code in ["LEASE_LOST", "LEASE_BUSY"]
			if code in ["COMMIT_UNKNOWN", "LEASE_LOST", "LEASE_BUSY"]:
				_freeze()
			failed.emit(code)


# ---------------------------------------------------------------- 随账号走的进度（NET-01）
# 新手任务、座驾涂装、已读标记、地图探索。都不产生收益：本机先改、随后告诉服务端；没送到就再送一遍，重复送也只有一个结果。

## 还没收到时是空的。内容见服务端 src/shared/note_intent.ts 的 NotesView
func notes() -> Dictionary:
	return _notes


## 每收到一次服务端的整份加一
func notes_stamp() -> int:
	return _notes_stamp


## what = newbie / ride / badge，state = 这一项的整份内容
func put_note(what: String, state: Dictionary) -> void:
	if not field_mode or _notes.is_empty():
		return
	_notes["badges" if what == "badge" else what] = state
	send_note(what, {"k": what, "state": state})


func request_map(level: String) -> void:
	send_note("get:" + level, {"k": "map-get", "level": level})


## key 相同的后一份顶掉还没发出去的前一份
func send_note(key: String, action: Dictionary) -> void:
	if not field_mode or _source == null:
		return
	_note_queue[key] = action.duplicate(true)
	_pump_notes()


func _pump_notes() -> void:
	if not field_mode or _source == null or not _note_id.is_empty() or _note_hold or _note_queue.is_empty() \
			or _round == 0 or _awaiting or not bool(_source.ready):
		return
	var key: String = _note_queue.keys()[0]
	# 打开排在最前：先拿到服务端那份，再送本机改过的。
	if _note_queue.has("open"):
		key = "open"
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	if id.length() != 32:
		return
	_note_id = id
	_note_key = key
	_note_action = _note_queue[key]
	_note_queue.erase(key)
	_map_parts.clear()
	if not bool(_source.account_action({"version": VERSION, "requestId": id, "op": "note", "recoveryId": _round, "action": _note_action})):
		_note_missed()
		return
	_wait(NOTE_TIMEOUT, func() -> void:
		if _note_id == id:
			_note_missed())


## 在途的那份放回队列。等的时候又改过同一项，就只留新的
func _requeue_note() -> void:
	if _note_id.is_empty():
		return
	if not _note_queue.has(_note_key):
		_note_queue[_note_key] = _note_action
	_note_id = ""
	_note_key = ""


func _note_missed() -> void:
	_requeue_note()
	_note_misses += 1
	# 旧服务端不会回：越等越久，最长 32 秒问一次，不停死。
	_note_hold = true
	_wait(NOTE_RETRY * float(mini(_note_misses, 8)), func() -> void:
		_note_hold = false
		_pump_notes())


func _note_result(code: String) -> void:
	if code != "OK" and not code in NOTE_DROP:
		_note_missed()
		return
	var key := _note_key
	_note_id = ""
	_note_key = ""
	_note_misses = 0
	if key.begins_with("get:") and code == "OK":
		var data := _join_map()
		_map_parts.clear()
		map_received.emit(key.trim_prefix("get:"), data)
	_pump_notes()


func _receive_notes(data: Dictionary) -> void:
	if _round == 0 or data.get("recoveryId") != _round:
		return
	var newbie: Variant = data.get("newbie")
	var ride: Variant = data.get("ride")
	var badges: Variant = data.get("badges")
	var who: Variant = data.get("who")
	if not newbie is Dictionary or not ride is Dictionary or not who is String or str(who).length() != 16 \
			or not str(who).is_valid_hex_number(false) or not (badges == null or badges is Dictionary):
		return
	var next := {"who": who, "newbie": newbie, "ride": ride, "badges": badges}
	# 本机改过还没送到的以本机为准，服务端收到后会按只增不减合并。
	for what: String in ["newbie", "ride", "badge"]:
		if _note_queue.has(what):
			next["badges" if what == "badge" else what] = _note_queue[what]["state"]
	_notes = next
	_notes_stamp += 1
	notes_changed.emit()


## 分段的位图拼回整张；缺段或尺寸不对当作没有
func _join_map() -> Dictionary:
	if _map_parts.is_empty() or not _map_parts[0].get("grid") is Dictionary:
		return {}
	var grid: Dictionary = _map_parts[0]["grid"]
	var seen := PackedByteArray()
	var shown := PackedByteArray()
	for i in _map_parts.size():
		var part: Dictionary = _map_parts[i]
		if int(part.get("index", -1)) != i or int(part.get("count", 0)) != _map_parts.size() or part.get("grid") != grid:
			return {}
		seen.append_array(Marshalls.base64_to_raw(str(part.get("seen", ""))))
		shown.append_array(Marshalls.base64_to_raw(str(part.get("shown", ""))))
	var pins: Variant = _map_parts[0].get("pins")
	return {"cols": int(grid.get("cols", 0)), "rows": int(grid.get("rows", 0)), "x0": float(grid.get("x0", 0.0)),
			"z0": float(grid.get("z0", 0.0)), "cell": float(grid.get("cell", 0.0)),
			"seen": Marshalls.raw_to_base64(seen), "shown": Marshalls.raw_to_base64(shown), "pins": pins if pins is Array else []}
