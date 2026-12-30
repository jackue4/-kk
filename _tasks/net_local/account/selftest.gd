extends SceneTree
## 仅注入测试传输，在临时路径旁检查旧存档从未被创建，不能碰玩家的实际用户文件。

const Profile := preload("res://scripts/raid_profile.gd")
const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const Unl := preload("res://scripts/unlocks.gd")


class FakeTransport:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var sent: Array[Dictionary] = []

	func account_action(intent: Dictionary) -> bool:
		sent.append(intent.duplicate(true))
		return true

	func deliver(kind: String, payload: Dictionary) -> void:
		received.emit(kind, payload, PackedFloat32Array())


var _errors := 0
var _refreshes := 0
var _last_error := ""
var _fajue_confirmed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_errors += 1
		push_error(reason)


# 用同一桥信号模拟恢复轮次、私有分片和最后的操作回执，避免测试绕过实际收包状态机。
func _piece(t: FakeTransport, round_id: int, base: int, version: int, body: String, request := "", index := 0, count := 1) -> void:
	t.deliver("game:account", {"recoveryId": round_id, "baseRevision": base, "revision": version,
			"requestId": request, "body": body, "index": index, "count": count})


func _result(t: FakeTransport, round_id: int, request: String, version: int, code := "OK") -> void:
	t.deliver("game:account-result", {"version": 1, "requestId": request, "code": code,
			"recoveryId": round_id, "revision": version})


func _run() -> void:
	var transport := FakeTransport.new()
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-remote-%s.json" % Crypto.new().generate_random_bytes(16).hex_encode())
	# 模拟同进程已有本地缓存，重连和换账号都不能带入旧值或留下活动引用。
	var previous := {"lingshi": 233, "seen": 10}
	Profile._d = previous
	Profile.bind_remote(transport)
	_check(Profile._d.is_empty() and previous.lingshi == 233, "本地缓存未隔离或改写了旧引用")
	var actions := Profile.remote_actions()
	actions.refreshed.connect(func() -> void: _refreshes += 1)
	actions.failed.connect(func(code: String) -> void: _last_error = code)
	actions.fajue_confirmed.connect(func() -> void: _fajue_confirmed += 1)
	_check(not Profile.remote_ready() and Profile.lv() == 0 and Profile.lingshi() == 0, "加载前误套新号资产")
	_check(Profile.take_boot_seen() < 0.0 and not Profile.spend(1), "加载前允许离线结算或扣款")
	Profile.set_weapon("sword")
	_check(transport.sent.is_empty(), "加载前不应发送操作")
	# 重复的异植、能晶、随身符和带副词条的穿戴都要符合旧界面的只读结构。
	var item := {"kind": "gear", "uid": "acfa4106-04cb-4193-a393-e97716ec02fe", "tier": 0, "slot": "badge",
			"set": "", "main": "hp_flat", "subs": [{"k": "atk_flat", "r": [1]}],
			"exp": 0, "ilv": 1, "lv": 0, "lk": false, "unid": false, "value": 30, "ident_cost": 0, "xp_in": 0}
	var source := {"format": 2, "lv": 17.0, "realm": 1.0, "xp": 0.5, "weapon": "fist", "lingshi": 900.0, "diamonds": 500.0, "shards": 260.0,
			"stash_cap": 70, "garage": ["meteor"], "weekly": [2951, 3, 1, 2, 90],
			# 武器门槛按服务端已确认的等级判断，完整账号夹具须使用同版视图。
			"wxp": {"fist": [5, 0], "sword": [1, 0], "fajue": [1, 0]},
			"stats": {"raids": 2, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
			"stash": [630 * 16 + 3, 1134 * 16 + 3], "gear": [item], "ring_cap": 2,
			"ring": [4500 * 16 + 9], "carry": [220 * 16 + 10, 70 * 16 + 11]}
	# 旧快照和坏数据不能替换已确认的武器经验，普通增量可以省略未变字段。
	var proxy := Proxy.new()
	for mode in ["current", "missing", "invalid", "delta"]:
		var sample := source.duplicate(true)
		if mode == "missing":
			sample.erase("wxp")
		elif mode == "invalid":
			sample.wxp.fist[0] = 31
		elif mode == "delta":
			sample = {"format": 2, "lingshi": 77}
		var version := 1 if mode == "current" else 2
		var status := proxy.collect({"revision": version, "baseRevision": 1 if mode == "delta" else 0,
				"count": 1, "index": 0, "body": JSON.stringify(sample)}, false)
		var accepted: bool = mode in ["current", "delta"]
		_check(status == ("staged" if accepted else "invalid") and proxy.install(version) == accepted, "武器快照校验 " + mode)
		_check(proxy.field("wxp", {}) == source.wxp, "未确认的武器经验进入视图 " + mode)
		proxy.discard()
	_reject_checks(source)
	var body := JSON.stringify(source)
	transport.deliver("baseline", {"recoveryId": 1, "scene": {"mapId": "lobby"}})
	_piece(transport, 1, 0, 3, body.left(10), "", 0, 2)
	_check(not Profile.remote_ready() and Profile.stash().is_empty(), "不完整快照提前生效")
	_piece(transport, 1, 0, 3, body.left(10), "", 0, 2)
	_piece(transport, 1, 0, 3, body.substr(10), "", 1, 2)
	_check(Profile.remote_ready() and _refreshes == 1 and Profile.lv() == 17, "未应用本人快照")
	if not Profile.remote_ready():
		quit(1)
		return
	_check(Profile.gear().size() == 1 and Profile.stash_slots() == 1, "装备或仓库未恢复")
	_check(Profile.diamonds() == 500 and Profile.stash_cap() == 70 and Profile._field("garage", []) == ["meteor"] \
			and Profile.shards() == 260 and Profile._field("weekly", []) == [2951, 3, 1, 2, 90], "星钻、觉醒碎片、仓库格数、载具或本周计数未恢复")
	_check(Profile.carry()[0].use == "rune" and Profile.ring()[0].region == 4 and Profile.ring_cap() == 2, "随身或储物戒错误")
	Profile.gear()[0].subs[0].r[0] = 3
	Profile.data().gear[0].subs.clear()
	Profile.stash()[0].region = 0
	_check(Profile.gear()[0].subs[0].r[0] == 1 and Profile.stash()[0].region == 3, "缓存中的嵌套物品被界面直接篡改")
	# 原路径的就地修改不能影响下一次读取，离线结算、领奖与买卖也不能在客户端成功。
	Profile.data()["lingshi"] = 10000
	Profile.stash().append({"kind": "mat"})
	Profile.add_lingshi(300)
	Profile.add_stat("raids")
	Profile.set_cult(90, 0.0)
	Profile.save()
	_check(not Profile.spend(1) and Profile.lingshi() == 900 and Profile.stash().size() == 2, "旧路径仍可改档")
	_check(Profile.lv() == 17 and Profile.cult(8) == [17, 0.5] and Profile.stats().raids == 2, "重写等级或战绩")
	_check(not Profile.take_kit().is_empty() and not Profile.upgrade_ring().is_empty(), "未接管操作假成功")
	_check(transport.sent.is_empty(), "旧路径意外反写")
	Profile.set_weapon("sword")
	Profile.set_weapon("fajue")
	_check(transport.sent.size() == 1 and actions.busy() and Profile.weapon() == "fist", "连点或本地预改")
	if transport.sent.is_empty():
		quit(1)
		return
	var first := transport.sent.front() as Dictionary
	_check(first.size() == 4 and first.op == "weapon" and first.weapon == "sword", "超出意图白名单")
	var newer := source.duplicate()
	newer.weapon = "sword"
	_result(transport, 1, "stale", 4)
	_check(Profile.weapon() == "fist" and actions.busy(), "迟到回执改变当前状态")
	_result(transport, 1, first.requestId, 3, "COMMIT_UNKNOWN")
	_check(_last_error == "COMMIT_UNKNOWN" and not Profile.remote_ready(), "未知提交未冻结")
	_piece(transport, 1, 0, 3, body)
	_check(not actions.select_weapon("fajue") and actions.refresh(), "冻结期间应只允许对账")
	if transport.sent.size() != 2:
		quit(1)
		return
	var second := transport.sent.back() as Dictionary
	_check(second.op == "refresh" and second.requestId != first.requestId, "对账不应重放原请求")
	_piece(transport, 1, 0, 4, JSON.stringify(newer), second.requestId)
	_check(Profile.weapon() == "fist" and actions.busy(), "未核对操作回执就替换了快照")
	_result(transport, 1, second.requestId, 4)
	_check(Profile.remote_ready() and Profile.weapon() == "sword" and not actions.busy(), "确认后没有恢复")
	transport.ready = false
	transport.deliver("state", {"state": "reconnecting"})
	_check(not Profile.remote_ready() and not actions.select_weapon("fist"), "短断线仍开放操作")
	transport.deliver("baseline", {"recoveryId": 2, "scene": {"mapId": "lobby"}})
	_piece(transport, 1, 0, 12, body)
	_piece(transport, 2, 0, 4, JSON.stringify(newer))
	transport.ready = true
	transport.deliver("state", {"state": "ready"})
	_check(Profile.remote_ready() and transport.sent.size() == 2 and _refreshes == 3, "重连重放或丢失刷新")
	# 接受连续增量，拒绝旧轮次、重复版本和同轮次中已经被更新版本取代的分片。
	_piece(transport, 2, 4, 5, JSON.stringify({"format": 2, "lingshi": 77}))
	_piece(transport, 2, 4, 5, JSON.stringify({"format": 2, "lingshi": 66}))
	_piece(transport, 2, 0, 4, body)
	_check(Profile.lingshi() == 77 and Profile.weapon() == "sword" and Profile.gear().size() == 1, "旧版倒退或增量误清容器")
	_piece(transport, 2, 0, 6, body.left(10), "", 0, 2)
	newer.lingshi = 88
	_piece(transport, 2, 0, 7, JSON.stringify(newer))
	_piece(transport, 2, 0, 6, body.substr(10), "", 1, 2)
	_check(Profile.lingshi() == 88 and Profile.remote_ready(), "同轮旧分片覆盖新版本")
	_piece(transport, 2, 8, 9, JSON.stringify({"format": 2, "lingshi": 111}))
	_piece(transport, 2, 8, 9, JSON.stringify({"format": 2, "lingshi": 112}))
	_check(not Profile.remote_ready() and transport.sent.size() == 3 and Profile.lingshi() == 88, "缺版本未冻结或重复请求")
	var repair: Dictionary = transport.sent.back()
	_check(repair.op == "refresh" and _last_error == "ACCOUNT_GAP", "缺版本应自动重取基线")
	_piece(transport, 2, 0, 9, JSON.stringify(newer), repair.requestId)
	_result(transport, 2, repair.requestId, 9)
	_check(Profile.remote_ready() and Profile.lingshi() == 88, "补发基线未恢复")
	_piece(transport, 2, 0, 10, body.substr(10), "", 1, 2)
	_check(not Profile.remote_ready() and transport.sent.size() == 4 and Profile.lingshi() == 88, "缺首片没有重取")
	repair = transport.sent.back()
	_piece(transport, 2, 0, 10, JSON.stringify(newer), repair.requestId)
	_result(transport, 2, repair.requestId, 10)
	# 原武器切换走同一私有增量，末片和成功回执必须属于同一轮和版本。
	Profile.set_weapon("fist")
	var change: Dictionary = transport.sent.back()
	_piece(transport, 2, 10, 11, JSON.stringify({"format": 2, "weapon": "fist"}), change.requestId)
	_result(transport, 1, change.requestId, 11)
	_check(Profile.weapon() == "sword" and actions.busy(), "旧轮次回执提前通过")
	_result(transport, 2, change.requestId, 11)
	_check(Profile.weapon() == "fist" and not actions.busy(), "成功增量未显示")
	# 只改变门面输入，真正扣款、等级和材料结果由服务端双账号用例核对。
	_check(Profile.stash()[0].value == 630 and Profile.stash()[1].value == 1134 and Profile.gear()[0].value == 30, "同码不同深度售价丢失")
	_check(actions.buy("reveal", 10) and not actions.take_kit(), "商店没有共用在途锁")
	var action: Dictionary = transport.sent.back()
	_check(action.op == "gear" and action.recoveryId == 2 and action.action == {"op": "buy", "sku": "reveal", "quantity": 10}, "购买意图夹带其他字段")
	_result(transport, 2, action.requestId, 11, "INSUFFICIENT_LINGSHI")
	_check(Profile.lingshi() == 88 and not actions.busy(), "拒绝时本地余额被改动")
	# 道具一到十张都能买，装备一次一件。
	var before := transport.sent.size()
	_check(not actions.buy("reveal", 0) and not actions.buy("rune", 11) and not actions.buy("gear:1:core", 2) and transport.sent.size() == before,
			"购买数量越界仍然发出")
	_check(actions.buy("rune", 3), "买三张发不出去")
	action = transport.sent.back()
	_check(action.action == {"op": "buy", "sku": "rune", "quantity": 3}, "购买数量不符")
	_result(transport, 2, action.requestId, 11, "INSUFFICIENT_LINGSHI")
	# 卖出按位置和件数报，仓库里没有的位置和明显无效的不发。六十叠的消息长度由服务端 gear_actions 用例核对。
	before = transport.sent.size()
	for bad: Array in [[], [[0, 0]], [[0, 100]], [[-1, 1]], [[2, 1]], [[0]], [[0, 1], [0, 1]], [0, 1]]:
		_check(not actions.sell(bad), "无效出售仍然发出：" + str(bad))
	_check(transport.sent.size() == before, "无效出售占用了传输")
	_check(actions.sell([[0, 2]]), "合法出售无法投递")
	action = transport.sent.back()
	_check(action.action == {"op": "sell", "revision": 11, "picks": [[0, 2]]}, "出售缺少位置或版本")
	_result(transport, 2, action.requestId, 11, "STALE_ACCOUNT")
	action = transport.sent.back()
	_check(action.op == "refresh" and not Profile.remote_ready(), "库存过期应只触发对账")
	_piece(transport, 2, 0, 11, JSON.stringify(newer), action.requestId)
	_result(transport, 2, action.requestId, 11)
	var feed := []
	for i in 60:
		feed.append("%08x-1234-4234-8234-000000000000" % i)
	_check(not actions.enhance(item.uid, [item.uid]) and not actions.enhance(item.uid, [feed[0], feed[0]]), "目标或重复材料未拒绝")
	_check(not actions.enhance(item.uid, feed + [item.uid]) and actions.enhance(item.uid, feed), "最大材料列表无法投递")
	action = transport.sent.back()
	_check(action.action.feed.size() == 60 and JSON.stringify(action).length() <= 3072, "材料列表被截断或越界")
	_result(transport, 2, action.requestId, 11, "INVALID_MATERIALS")
	transport.deliver("baseline", {"recoveryId": 3, "scene": {"mapId": "city"}})
	_piece(transport, 3, 0, 11, JSON.stringify(newer))
	_check(Profile.remote_ready() and not actions.unequip(item.uid) and not actions.upgrade_ring(), "局内仍开放商店或换装")
	# 即使旧端空仓的格式碰巧相同，也必须拒绝缺少标记的正文。
	var old := newer.duplicate()
	old.erase("format")
	_piece(transport, 3, 0, 12, JSON.stringify(old))
	_check(not Profile.remote_ready() and _last_error == "INVALID_ACCOUNT", "无版本的旧短码被误当作带售价的新格式")
	transport.deliver("baseline", {"recoveryId": 4, "scene": {"mapId": "lobby"}})
	_piece(transport, 4, 0, 11, JSON.stringify(newer))
	var invalid := newer.duplicate()
	invalid.garage = "meteor"
	_piece(transport, 4, 0, 12, JSON.stringify(invalid))
	_check(not Profile.remote_ready() and _last_error == "INVALID_ACCOUNT", "异常档未拒绝")

	# 局内法诀只发完整选择，门面要抵抗旧本机入口、试诀强制配置和延迟回执。
	var equipped := newer.duplicate(true)
	equipped.fajue = {"own": {"sword": 2, "ice": 1, "tri": 1, "twin": 1},
		"chain": ["tri", "sword", "ice", ""], "xinfa_owned": ["cold"], "xinfa": [],
		"hints": ["wanjian"], "arts": []}
	transport.deliver("baseline", {"recoveryId": 5, "scene": {"mapId": "city"}})
	_piece(transport, 5, 0, 12, JSON.stringify(equipped))
	_check(Profile.remote_ready() and FjStore.own_count("twin") == 1 and FjStore.has_hint("wanjian"), "本人法诀未恢复")
	FjStore.force(["sword"], 1)
	FjStore.force_xinfa(["echo"])
	FjStore.set_own_all(true)
	FjStore.set_chain(["sword"])
	FjStore.set_xinfa(["echo"])
	FjStore.bag_add({"k": "item", "id": "sword"})
	_check(FjStore.chain() == ["tri", "sword", "ice", ""] and FjStore.xinfa().is_empty() \
			and FjStore.own_count("sword") == 2 and FjStore.bag_size() == 0 and not FjStore.learn("hebi"), "旧法诀路径可以越权")
	_check(not FjStore.grant_xinfa("echo") and not FjStore.grant_hint("bingyu") \
			and not FjStore.bank({"k": "item", "id": "sword"}).new, "旧法诀入库仍能给出成功结果")
	var new_chain: Array = ["twin", "sword", "ice", ""]
	_check(FjStore.submit_configuration(new_chain, ["cold"]), "局内法诀意图未投递")
	action = transport.sent.back()
	_check(action.op == "fajue" and action.recoveryId == 5 \
			and action.action == {"op": "configure", "chain": new_chain, "xinfa": ["cold"]}, "法诀意图包含额外结果")
	var configured: Dictionary = equipped.fajue.duplicate(true)
	configured.chain = new_chain
	configured.xinfa = ["cold"]
	configured.arts = ["hebi"]
	_piece(transport, 5, 12, 13, JSON.stringify({"format": 2, "fajue": configured}), action.requestId)
	_result(transport, 4, action.requestId, 13)
	_check(FjStore.chain() != new_chain and not FjStore.knows("hebi") and _fajue_confirmed == 0, "旧轮回执提前确认法诀")
	_result(transport, 5, action.requestId, 13)
	_check(FjStore.chain() == new_chain and FjStore.xinfa() == ["cold"] and FjStore.knows("hebi") \
			and _fajue_confirmed == 1, "本人确认未更新诀链、心法及神通")
	var forged_view := Profile.remote_fajue()
	forged_view.own.sword = 9
	_check(FjStore.own_count("sword") == 2, "法诀视图引用可以覆盖本人确认值")
	equipped.fajue = configured
	transport.deliver("baseline", {"recoveryId": 6, "scene": {"mapId": "lobby"}})
	_piece(transport, 6, 0, 13, JSON.stringify(equipped))
	_check(FjStore.chain() == new_chain and FjStore.knows("hebi") and _fajue_confirmed == 1, "恢复基线重领奖或丢失法诀")
	configured = configured.duplicate(true)
	configured.arts = ["hebi", "hebi"]
	_piece(transport, 6, 13, 14, JSON.stringify({"format": 2, "fajue": configured}))
	_check(not Profile.remote_ready() and FjStore.knows("hebi") and _last_error == "INVALID_ACCOUNT", "异常法诀增量替换确认档")
	# 传承沿用同一轮次与私有确认，旧副本、乱序回执和无参赠送开关不能改变本人资产。
	var price := int(InhStore.Defs.PULL_PRICE)
	var reference := {"v": InhStore.Defs.STATE_V, "owned": [["hualong", 1, 0, 1, 0, 0]], "bound": "hualong",
			"granted": true, "pity": {"since_hi": 0, "since_top": 0}, "draws": 0}
	var first_draw := {"op": "draw", "n": 1}
	var updated := source.duplicate(true)
	updated.inherit = reference
	transport.deliver("baseline", {"recoveryId": 7, "scene": {"mapId": "city"}})
	_piece(transport, 7, 0, 14, JSON.stringify(updated))
	_check(Profile.remote_ready() and Profile.has_remote_inherit() and InhStore.equipped() == "hualong", "传承基线未恢复")
	_check(not actions.submit_inherit(first_draw), "局内发出了启灵请求")
	transport.deliver("baseline", {"recoveryId": 8, "scene": {"mapId": "lobby"}})
	_piece(transport, 8, 0, 14, JSON.stringify(updated))
	var tampered := Profile.remote_inherit()
	tampered.owned.hualong.cnt = 99
	InhStore.data().owned.hualong.cnt = 99
	Profile.data()["diamonds"] = 9999
	_check(not InhStore.grant("leishen_zeus", 30, 4, true, 99) and not InhStore.is_owned("leishen_zeus") \
			and InhStore.draw(1).is_empty() and InhStore.cnt("hualong") == 0 and Profile.diamonds() == 500, "旧路径越权改传承")
	_check(not actions.submit_inherit({"op": "grant", "id": "leishen_zeus"}) and not actions.submit_inherit({"op": "draw", "n": 5}) \
			and not actions.submit_inherit({"op": "draw", "n": 1, "boost": 0}) \
			and not actions.submit_inherit({"op": "fuse", "inputs": []}), "传承伪授权或已取消的操作未拒绝")
	var receipts: Array[Dictionary] = []
	actions.inherit_finished.connect(func(result: Dictionary) -> void: receipts.append(result))
	_check(actions.submit_inherit(first_draw) and not actions.submit_inherit(first_draw), "传承没有单笔排他")
	action = transport.sent.back()
	_check(action.op == "inherit" and action.recoveryId == 8 and action.action == first_draw, "启灵请求越界")
	var drawn := reference.duplicate(true)
	drawn.draws = 1
	drawn.owned.append(["jingang_fozhang", 1, 1, 1, 0, 0])
	drawn.pity.since_top = 1
	_piece(transport, 8, 14, 15, JSON.stringify({"format": 2, "inherit": drawn, "diamonds": 500 - price}), action.requestId)
	_result(transport, 7, action.requestId, 15)
	_check(receipts.is_empty() and not InhStore.is_owned("jingang_fozhang") and Profile.diamonds() == 500, "旧轮次提前揭示启灵")
	transport.deliver("game:account-result", {"version": 1, "requestId": action.requestId, "code": "OK", "recoveryId": 8,
			"revision": 15, "inherit": {"op": "draw", "items": [{"id": "jingang_fozhang"}]}})
	_check(receipts.size() == 1 and receipts[0].ok and receipts[0].items.size() == 1 and InhStore.is_owned("jingang_fozhang") \
			and Profile.diamonds() == 500 - price and InhStore.pity().since_top == 1, "本人传承确认未生效")
	_check(actions.submit_inherit({"op": "bind", "id": "jingang_fozhang", "replace": "hualong"}), "本命选择投递失败")
	_result(transport, 8, transport.sent.back().requestId, 15, "CONFIRM_REPLACE")
	_check(receipts.size() == 2 and not receipts[1].ok and InhStore.bound_id() == "hualong", "拒绝后本命发生变化")
	drawn.owned.append(drawn.owned[1])
	_piece(transport, 8, 15, 16, JSON.stringify({"format": 2, "inherit": drawn}))
	_check(not Profile.remote_ready() and _last_error == "INVALID_ACCOUNT" and InhStore.cnt("jingang_fozhang") == 1, "重复传承行生效")
	_builder_checks(transport, updated)
	_tutorial_checks(transport, source)
	_grow_checks(transport, updated)
	Profile.unbind_remote()
	_check(not Profile.has_remote_inherit() and InhStore.owned_ids().is_empty(), "解绑后仍能读取上个账号传承")
	_piece(transport, 2, 0, 13, body)
	Profile.save()
	_check(not Profile.remote_ready() and Profile.lingshi() == 0, "解绑后退回本地档")
	# 新会话在完整基线前只能读空视图，原连接晚到的回包不应污染新号。
	var replacement := FakeTransport.new()
	Profile.bind_remote(replacement)
	_piece(transport, 2, 0, 14, body)
	_check(not Profile.remote_ready() and Profile.lv() == 0 and Profile.take_boot_seen() < 0, "换号读到了上个会话")
	Profile.unbind_remote()
	_check(not FileAccess.file_exists(Profile.path_override), "不应创建旧存档")
	if _errors == 0:
		print("PF-36a ACCOUNT PASS")
		print("PF-42b PRIVATE VIEW PASS")
		print("PF-36c4 GEAR ACTIONS PASS")
		print("PF-36h FAJUE ACCOUNT PASS")
		print("PF-36g INHERIT ACCOUNT PASS")
		print("ECON-V4 ACCOUNT PASS")
		print("PF-36f TUTORIAL ACCOUNT PASS")
	quit(0 if _errors == 0 else 1)


## 每一种坏账号都要整份拒收，上一版已确认的内容不变
func _reject_checks(source: Dictionary) -> void:
	var good := source.duplicate(true)
	good.inherit = {"v": InhStore.Defs.STATE_V, "owned": [["hualong", 1, 0, 1, 0, 0]], "bound": "hualong",
			"granted": true, "pity": {"since_hi": 0, "since_top": 0}, "draws": 0}
	var good_gear: Dictionary = good.gear[0].duplicate(true)
	good_gear.recal = {"i": 0, "n": 2, "o": {"k": "hp_pct", "r": [2, 3]}}
	good.gear = [good_gear]
	var proxy := Proxy.new()
	_check(_feed(proxy, 1, good), "带重校记录的正常账号被拒收")
	var kept := proxy.snapshot()
	# 名称 → 怎么改坏
	var cases := {
		"缺星钻": func(v: Dictionary) -> void: v.erase("diamonds"),
		"星钻为负": func(v: Dictionary) -> void: v.diamonds = -1,
		"星钻带小数": func(v: Dictionary) -> void: v.diamonds = 1.5,
		"缺觉醒碎片": func(v: Dictionary) -> void: v.erase("shards"),
		"觉醒碎片为负": func(v: Dictionary) -> void: v.shards = -1,
		"觉醒碎片带小数": func(v: Dictionary) -> void: v.shards = 1.5,
		"缺仓库格数": func(v: Dictionary) -> void: v.erase("stash_cap"),
		"仓库格数不是整十": func(v: Dictionary) -> void: v.stash_cap = 65,
		"仓库格数过大": func(v: Dictionary) -> void: v.stash_cap = Econ.STASH_MAX + 10,
		"储物戒五格": func(v: Dictionary) -> void: v.ring_cap = 5,
		"缺载具": func(v: Dictionary) -> void: v.erase("garage"),
		"没买过的剑光": func(v: Dictionary) -> void: v["blade"] = ["gold"],
		"没有这套剑光": func(v: Dictionary) -> void: v["blade"] = ["aurora", "nosuch"],
		"剑光重复": func(v: Dictionary) -> void: v["blade"] = ["aurora", "ice", "ice"],
		"默认剑光记成买的": func(v: Dictionary) -> void: v["blade"] = ["aurora", "aurora"],
		"载具不是列表": func(v: Dictionary) -> void: v.garage = "meteor",
		"没有这辆载具": func(v: Dictionary) -> void: v.garage = ["tank"],
		"喵喵不该下发": func(v: Dictionary) -> void: v.garage = ["cat"],
		"载具重复": func(v: Dictionary) -> void: v.garage = ["meteor", "meteor"],
		"载具编号不是文字": func(v: Dictionary) -> void: v.garage = [1],
		"缺本周计数": func(v: Dictionary) -> void: v.erase("weekly"),
		"本周计数少一项": func(v: Dictionary) -> void: v.weekly = [1, 0, 0, 0],
		"本周计数多一项": func(v: Dictionary) -> void: v.weekly = [1, 0, 0, 0, 0, 0],
		"本周计数为负": func(v: Dictionary) -> void: v.weekly = [1, -1, 0, 0, 0],
		"本周计数带小数": func(v: Dictionary) -> void: v.weekly = [1, 0, 0.5, 0, 0],
		"任务不是字典": func(v: Dictionary) -> void: v.quest = [],
		"重校多一项": func(v: Dictionary) -> void: v.gear[0].recal.x = 1,
		"重校词条越界": func(v: Dictionary) -> void: v.gear[0].recal.i = 1,
		"重校次数为零": func(v: Dictionary) -> void: v.gear[0].recal.n = 0,
		"重校待选词条坏": func(v: Dictionary) -> void: v.gear[0].recal.o = {"k": "hp_pct", "r": [4]},
		"重校待选为空": func(v: Dictionary) -> void: v.gear[0].recal.o = null,
		"未鉴定却重校过": func(v: Dictionary) -> void: v.gear[0].unid = true,
		"装备多一个键": func(v: Dictionary) -> void: v.gear[0].free = 1,
		"传承版本旧": func(v: Dictionary) -> void: v.inherit.v = 5,
		"传承多出材料": func(v: Dictionary) -> void: v.inherit.mats = {},
		"传承行旧格式": func(v: Dictionary) -> void: v.inherit.owned = [["hualong", 1, 0, false, 1, 0, 0]],
		"传承行缺项": func(v: Dictionary) -> void: v.inherit.owned = [["hualong", 1, 0, 1, 0]],
		"传承份数为零": func(v: Dictionary) -> void: v.inherit.owned = [["hualong", 0, 0, 1, 0, 0]],
		"传承觉醒超过四招": func(v: Dictionary) -> void: v.inherit.owned = [["hualong", 1, 0, 1, 0, 5]],
		"没有这枚传承": func(v: Dictionary) -> void: v.inherit.owned = [["nobody", 1, 0, 1, 0, 0]],
		"本命没得到": func(v: Dictionary) -> void: v.inherit.bound = "jingang_fozhang",
		"保底次数多过抽数": func(v: Dictionary) -> void: v.inherit.pity.since_top = 1,
	}
	# 12 到 15 是取消了的物品编号，仓库、储物戒、随身都不能再收
	for code: int in [12, 13, 14, 15]:
		cases["仓库编号 %d" % code] = func(v: Dictionary) -> void: v.stash = [720 * 16 + code]
		cases["储物戒编号 %d" % code] = func(v: Dictionary) -> void: v.ring = [720 * 16 + code]
		cases["随身编号 %d" % code] = func(v: Dictionary) -> void: v.carry = [720 * 16 + code]
	for nm: String in cases:
		var bad := good.duplicate(true)
		(cases[nm] as Callable).call(bad)
		_check(not _feed(proxy, 2, bad) and proxy.revision == 1 and proxy.snapshot() == kept, "坏账号没有拒收：" + nm)
		proxy.discard()
	_check(_feed(proxy, 2, good), "拒收坏账号后收不了正常账号")
	# 服务端先升级时会多出不认识的字段：只丢这一项，别的照收，也不能流到界面手里
	var wider := good.duplicate(true)
	wider.farm = [1, "", []]
	_check(_feed(proxy, 3, wider) and not proxy.snapshot().has("farm"), "多出一个字段就拒收整份账号，或者把它交给了界面")


func _feed(proxy: Proxy, version: int, view: Dictionary) -> bool:
	return proxy.collect({"revision": version, "baseRevision": 0, "count": 1, "index": 0, "body": JSON.stringify(view)}, false) == "staged" \
			and proxy.install(version)


## 新增的几种花钱操作：只发选择，不带价格和结果；和别的操作共用一把锁；局内不发。最后核对服务端时间锚
func _builder_checks(transport: FakeTransport, base: Dictionary) -> void:
	var actions := Profile.remote_actions()
	var uid: String = base.gear[0].uid
	var set_id: String = Proxy.Gear.D.SETS.keys()[0]
	transport.deliver("baseline", {"recoveryId": 9, "scene": {"mapId": "lobby"}})
	_piece(transport, 9, 0, 16, JSON.stringify(base))
	_check(Profile.remote_ready() and Profile.remote_now_ms() == 0, "没收到时间锚却给出了服务端时间")
	var before := transport.sent.size()
	_check(not actions.buy_vehicle("cat") and not actions.buy_vehicle("tank") and not actions.order_gear("hat", set_id) \
			and not actions.order_gear("badge", "") and not actions.order_gear("badge", "none") and not actions.recal(uid, -1) \
			and not actions.recal(uid, 4) and not actions.recal("x", 0) and not actions.recal_choose("x", true) \
			and transport.sent.size() == before, "明显无效的操作仍然发出")
	# [怎么发, 应该发出去的内容]
	var builders := [
		[func() -> bool: return actions.buy_vehicle("twist"), {"op": "buy-vehicle", "id": "twist"}],
		[func() -> bool: return actions.upgrade_stash(), {"op": "upgrade-stash", "cap": 70}],
		[func() -> bool: return actions.upgrade_ring(), {"op": "upgrade-ring", "cap": 2}],
		[func() -> bool: return actions.order_gear("badge", set_id), {"op": "order", "slot": "badge", "set": set_id}],
		[func() -> bool: return actions.recal(uid, 0), {"op": "recal", "uid": uid, "line": 0}],
		[func() -> bool: return actions.recal_choose(uid, true), {"op": "recal-take", "uid": uid}],
		[func() -> bool: return actions.recal_choose(uid, false), {"op": "recal-keep", "uid": uid}],
	]
	for row: Array in builders:
		var want: Dictionary = row[1]
		_check((row[0] as Callable).call() and not (row[0] as Callable).call(), "没有发出或能连发两次：" + str(want.op))
		var sent: Dictionary = transport.sent.back()
		_check(sent.op == "gear" and sent.recoveryId == 9 and sent.size() == 5 and sent.action == want, "操作内容不对：" + str(want.op))
		_result(transport, 9, sent.requestId, 16, "INSUFFICIENT_LINGSHI")
		_check(not actions.busy() and Profile.lingshi() == int(base.lingshi), "拒绝后没解锁或改了余额：" + str(want.op))
	_check(transport.sent.size() == before + builders.size(), "发出的次数不对")
	# 买车：回执和新账号都到了才算买到
	_check(actions.buy_vehicle("twist"), "买车没有发出")
	var buy: Dictionary = transport.sent.back()
	_piece(transport, 9, 16, 17, JSON.stringify({"format": 2, "garage": ["meteor", "twist"], "lingshi": 5}), buy.requestId)
	_check(Profile._field("garage", []) == ["meteor"] and Profile.lingshi() == 900, "回执没到就算买到了")
	_result(transport, 9, buy.requestId, 17)
	_check(Profile._field("garage", []) == ["meteor", "twist"] and Profile.lingshi() == 5, "确认后没有记上载具或扣款")
	# 格数到顶就不再发
	_piece(transport, 9, 17, 18, JSON.stringify({"format": 2, "stash_cap": Econ.STASH_MAX, "ring_cap": 4}))
	_check(Profile.stash_cap() == Econ.STASH_MAX and not actions.upgrade_stash() and not actions.upgrade_ring(), "扩满后仍能发出扩容")
	# 服务端时间只跟着完整确认的分片走，坏分片不能改
	var stamp := 1800000000000
	transport.deliver("game:account", {"recoveryId": 9, "baseRevision": 18, "revision": 19, "requestId": "",
			"body": JSON.stringify({"format": 2, "weekly": [2952, 0, 0, 0, 0]}), "index": 0, "count": 1, "serverTimeMs": stamp})
	var now := Profile.remote_now_ms()
	_check(now >= stamp and now < stamp + 60000 and Profile._field("weekly", []) == [2952, 0, 0, 0, 0], "换周或服务端时间未生效")
	transport.deliver("game:account", {"recoveryId": 9, "baseRevision": 19, "revision": 20, "requestId": "",
			"body": JSON.stringify({"format": 2, "weekly": [2952, 0]}), "index": 0, "count": 1, "serverTimeMs": stamp * 2})
	_check(not Profile.remote_ready() and Profile.remote_now_ms() < stamp + 60000 and Profile._field("weekly", []) == [2952, 0, 0, 0, 0], "坏的本周计数覆盖了旧值")
	transport.deliver("baseline", {"recoveryId": 10, "scene": {"mapId": "city"}})
	_piece(transport, 10, 0, 19, JSON.stringify(base))
	before = transport.sent.size()
	for row: Array in builders:
		_check(not (row[0] as Callable).call(), "局内仍能发出：" + str(row[1].op))
	_check(Profile.remote_ready() and transport.sent.size() == before, "局内发出了花钱操作")


## 喂份数和觉醒：只报编号和份数。碎片够了没点的觉醒照原样显示，不替玩家升
func _grow_checks(transport: FakeTransport, base: Dictionary) -> void:
	var actions := Profile.remote_actions()
	var id := "jingang_fozhang"
	var view := base.duplicate(true)
	view.inherit.owned.append([id, 3, 3, 1, 0, 0])
	view.shards = 260
	transport.deliver("baseline", {"recoveryId": 13, "scene": {"mapId": "lobby"}})
	_piece(transport, 13, 0, 22, JSON.stringify(view))
	_check(Profile.remote_ready() and InhStore.aw(id) == 0 and InhStore.can_awaken(id) and InhStore.awaken_progress(id) == [0, 260, 200],
			"没点的觉醒被拒收，或者替玩家升了")
	var sent := transport.sent.size()
	for bad: Dictionary in [{"op": "train", "id": id}, {"op": "train", "id": id, "n": 0}, {"op": "train", "id": id, "n": 10000},
			{"op": "train", "id": "nobody", "n": 1}, {"op": "awaken", "id": "nobody"}, {"op": "awaken", "id": id, "aw": 4}]:
		_check(not actions.submit_inherit(bad), "无效的喂份数或觉醒仍然发出：" + JSON.stringify(bad))
	_check(transport.sent.size() == sent, "无效的传承操作占用了传输")
	# 喂一份神阶换八千熟练度，从一级升到十三级还剩零头。
	var rev := 22
	for step: Array in [[{"op": "awaken", "id": id}, [id, 3, 3, 1, 0, 1]], [{"op": "train", "id": id, "n": 1}, [id, 3, 2, 13, 760, 1]]]:
		_check(actions.submit_inherit(step[0]), "喂份数或觉醒发不出去")
		var action: Dictionary = transport.sent.back()
		_check(action.op == "inherit" and action.recoveryId == 13 and action.action == step[0], "喂份数或觉醒夹带其他字段")
		view.inherit.owned[1] = step[1]
		_piece(transport, 13, rev, rev + 1, JSON.stringify({"format": 2, "inherit": view.inherit}), action.requestId)
		_result(transport, 13, action.requestId, rev + 1)
		rev += 1
		var e := InhStore.owned(id)
		_check(Profile.remote_ready() and [id, e.n, e.cnt, e.lv, int(e.xp), e.aw] == step[1], "确认后没有生效：" + str(e))
	# 一共四招，第五级整份拒收。
	view.inherit.owned[1] = [id, 3, 2, 13, 760, 5]
	_piece(transport, 13, rev, rev + 1, JSON.stringify({"format": 2, "inherit": view.inherit}))
	_check(not Profile.remote_ready() and InhStore.aw(id) == 1, "越过上限的觉醒生效")


func _tutorial_checks(transport: FakeTransport, source: Dictionary) -> void:
	var actions := Profile.remote_actions()
	var events: Array[String] = []
	var trials: Array[Dictionary] = []
	actions.tutorial_finished.connect(func(value: Dictionary) -> void: trials.append(value))
	actions.action_confirmed.connect(func(id: String) -> void:
		_check(actions.pending_request_id().is_empty() and Profile.remote_ready(), "通用确认发出前未清理请求或安装视图")
		events.append(id))
	actions.refreshed.connect(func() -> void: events.append("refreshed"))
	var novice := source.duplicate(true)
	novice.lv = 1
	novice.realm = 0
	novice.tutorial = 0
	transport.deliver("baseline", {"recoveryId": 11, "scene": {"mapId": "city"}})
	_piece(transport, 11, 0, 20, JSON.stringify(novice))
	transport.deliver("game:tutorial-settings", {"recoveryId": 10, "readLevel": 90, "mutedTips": ["inherit"]})
	_check(Profile.remote_tutorial_settings().is_empty() and not Unl.has("inherit"), "旧轮次偏好或命令行开关解锁玩法")
	transport.deliver("game:tutorial-settings", {"recoveryId": 11, "readLevel": 90, "mutedTips": ["inherit", "trial"]})
	_check(Unl.used("inherit") and not Unl.has("inherit") and Unl.trial_ready("hualong"), "已读提示错误消耗试用或开放玩法")
	Unl.use_trial()
	_check(Unl.trial_ready("hualong"), "联机不等回执就自行用掉试用")
	events.clear()
	_check(actions.tutorial_action({"op": "trial"}), "当前轮试用意图无法发送")
	var request_id := actions.pending_request_id()
	_piece(transport, 11, 20, 21, JSON.stringify({"format": 2, "tutorial": 64}), request_id)
	_result(transport, 10, request_id, 21)
	_check(Unl.trial_ready("hualong") and trials.is_empty() and events.is_empty(), "旧回执提前消费试用")
	transport.deliver("game:account-result", {"version": 1, "requestId": request_id, "code": "OK", "recoveryId": 11,
		"revision": 21, "tutorial": {"op": "trial"}})
	_check(not Unl.trial_ready("hualong") and trials.size() == 1 and bool(trials[0].ok) and trials[0].requestId == request_id \
			and events == [request_id, "refreshed"], "试用确认或通用信号顺序错误")
	events.clear()
	_check(actions.refresh(), "教学对账无法发送")
	request_id = actions.pending_request_id()
	novice.tutorial = 64
	_piece(transport, 11, 0, 21, JSON.stringify(novice), request_id)
	_result(transport, 11, request_id, 21)
	_check(events == ["refreshed"] and trials.size() == 1 and not Unl.trial_ready("hualong"), "对账重复播放或冒充业务成功")
	events.clear()
	transport.deliver("baseline", {"recoveryId": 12, "scene": {"mapId": "lobby"}})
	_piece(transport, 12, 0, 21, JSON.stringify(novice))
	_check(events == ["refreshed"] and Profile.remote_tutorial_settings().is_empty() and not Unl.trial_ready("hualong"), "换图重置试用或复用旧偏好")
