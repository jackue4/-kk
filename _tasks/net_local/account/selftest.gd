extends SceneTree
## 仅注入测试传输，在临时路径旁检查旧存档从未被创建，不能碰玩家的实际用户文件。

const Profile := preload("res://scripts/raid_profile.gd")
const FarmPlots := preload("res://scripts/farm_plots.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Tutor := preload("res://scripts/tutor/tutor_store.gd")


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
	# 重复的异植、独有灵果、能晶、随身符和带副词条的穿戴都要符合旧界面的只读结构。
	var item := {"kind": "gear", "uid": "acfa4106-04cb-4193-a393-e97716ec02fe", "tier": 0, "slot": "badge",
			"set": "", "main": "hp_flat", "subs": [{"k": "atk_flat", "r": [1]}],
			"exp": 0, "ilv": 1, "lv": 0, "lk": false, "unid": false, "value": 30, "ident_cost": 0, "xp_in": 0}
	var source := {"format": 2, "lv": 17.0, "realm": 1.0, "xp": 0.5, "weapon": "fist", "lingshi": 900.0,
			"stats": {"raids": 2, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
			"stash": [630 * 16 + 3, 1134 * 16 + 3, 720 * 16 + 14], "gear": [item], "ring_cap": 2,
			"ring": [4500 * 16 + 9], "carry": [220 * 16 + 10, 70 * 16 + 11]}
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
	_check(Profile.gear().size() == 1 and Profile.stash_slots() == 2 and Profile.stash()[2].fruit, "装备或独有灵果未恢复")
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
	_check(not Profile.spend(1) and Profile.lingshi() == 900 and Profile.stash().size() == 3, "旧路径仍可改档")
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
	_check(actions.sell(0, 2), "合法出售无法投递")
	action = transport.sent.back()
	_check(action.action == {"op": "sell", "revision": 11, "index": 0, "quantity": 2}, "出售缺少位置或版本")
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
	invalid.live = {}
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
	var reference := {"v": 5, "owned": [["hualong", 1, 0, false, 1, 0, 0]], "bound": "hualong",
			"granted": true, "mats": {"shougu": 240, "lingjing": 60, "guhun": 1},
			"shard_k": 10, "shard_tiers": [0, 0, 0, 0, 0, 0], "pity": {"since_hi": 0, "since_top": 0}, "draws": 0}
	var first_draw := {"op": "draw", "n": 1, "boost": 1}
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
	InhStore.data().mats.shougu = 999
	InhStore.add_mats({"shougu": 999})
	_check(not InhStore.grant("leishen_zeus", 30, 4, true, 99) and not InhStore.is_owned("leishen_zeus") \
			and InhStore.draw(1, 1).is_empty() and InhStore.cnt("hualong") == 0 and InhStore.mat("shougu") == 240, "旧路径越权改传承")
	_check(not actions.submit_inherit({"op": "grant", "id": "leishen_zeus"}) \
			and not actions.submit_inherit({"op": "draw", "n": 1, "boost": 0, "authorized": true}), "传承伪授权未拒绝")
	_check(InhStore.fuse_intent(["hualong", "hualong", "hualong"]).inputs == [{"id": "hualong", "count": 3}], "未聚合同种份数")
	var receipts: Array[Dictionary] = []
	actions.inherit_finished.connect(func(result: Dictionary) -> void: receipts.append(result))
	_check(actions.submit_inherit(first_draw) and not actions.submit_inherit(first_draw), "传承没有单笔排他")
	action = transport.sent.back()
	_check(action.op == "inherit" and action.recoveryId == 8 and action.action == first_draw, "启灵请求越界")
	var drawn := reference.duplicate(true)
	drawn.draws = 1
	drawn.mats = {"shougu": 216, "lingjing": 54, "guhun": 1}
	drawn.owned.append(["jingang_fozhang", 1, 1, false, 1, 0, 0])
	drawn.pity.since_top = 1
	_piece(transport, 8, 14, 15, JSON.stringify({"format": 2, "inherit": drawn}), action.requestId)
	_result(transport, 7, action.requestId, 15)
	_check(receipts.is_empty() and not InhStore.is_owned("jingang_fozhang"), "旧轮次提前揭示启灵")
	transport.deliver("game:account-result", {"version": 1, "requestId": action.requestId, "code": "OK", "recoveryId": 8,
			"revision": 15, "inherit": {"op": "draw", "items": [{"id": "jingang_fozhang"}], "refund": 1}})
	_check(receipts.size() == 1 and receipts[0].ok and receipts[0].refund == 1 and InhStore.is_owned("jingang_fozhang") \
			and InhStore.mat("shougu") == 216 and InhStore.pity().since_top == 1, "本人传承确认未生效")
	_check(actions.submit_inherit({"op": "bind", "id": "jingang_fozhang", "replace": "hualong"}), "本命选择投递失败")
	_result(transport, 8, transport.sent.back().requestId, 15, "CONFIRM_REPLACE")
	_check(receipts.size() == 2 and not receipts[1].ok and InhStore.bound_id() == "hualong", "拒绝后本命发生变化")
	drawn.owned.append(drawn.owned[1])
	_piece(transport, 8, 15, 16, JSON.stringify({"format": 2, "inherit": drawn}))
	_check(not Profile.remote_ready() and _last_error == "INVALID_ACCOUNT" and InhStore.cnt("jingang_fozhang") == 1, "重复传承行生效")
	# 农田短码和时间锚只在完整确认后公开，本机时钟、自检偏移、旧回执均不能先成熟或改余额。
	var farm_stamp := 1800000000000
	var times: Array = []
	times.resize(96)
	times.fill(0)
	times[0] = farm_stamp
	var kinds := "1" + "0".repeat(95)
	var farm_baseline := updated.duplicate(true)
	farm_baseline.farm = [1, kinds, times]
	transport.deliver("baseline", {"recoveryId": 9, "scene": {"mapId": "lobby"}})
	transport.deliver("game:account", {"recoveryId": 9, "baseRevision": 0, "revision": 16,
		"requestId": "", "body": JSON.stringify(farm_baseline), "index": 0, "count": 1, "serverTimeMs": farm_stamp})
	_check(Profile.remote_ready() and actions.has_farm() and FarmPlots.cells().size() == 96 \
			and FarmPlots.cell_state(0).id == "ginseng" and FarmPlots.seed_id() == "ginseng", "本人灵田短码未恢复")
	FarmPlots.time_offset = 86400.0
	_check(float(FarmPlots.status(0).p) < 1.0 and Profile.remote_farm_now_ms() >= farm_stamp, "本机改时间使远端先成熟")
	FarmPlots.time_offset = 0.0
	var farm_receipts: Array[Dictionary] = []
	actions.farm_finished.connect(func(value: Dictionary) -> void: farm_receipts.append(value))
	_check(not actions.farm_action({"op": "sow", "cell": 1, "seed": "ginseng", "count": 16}) \
			and not actions.farm_action({"op": "harvest", "field": 0, "nowMs": farm_stamp}), "伪造满批或客户端时间通过")
	_check(actions.farm_action({"op": "hold", "cell": 1, "seed": "ginseng"}), "按下凭据无法投递")
	action = transport.sent.back()
	transport.deliver("game:account-result", {"version": 1, "requestId": action.requestId, "code": "OK", "recoveryId": 9,
		"revision": 16, "farm": {"op": "hold"}})
	var hold_id: String = action.requestId
	_check(farm_receipts.size() == 1 and farm_receipts[0].ok and farm_receipts[0].requestId == hold_id, "按下凭据未确认")
	_check(actions.farm_action({"op": "sow", "cell": 1, "seed": "ginseng", "count": 2, "holdId": hold_id}) \
			and not actions.farm_action({"op": "harvest", "field": 0}), "批次与收获未共用在途锁")
	action = transport.sent.back()
	var new_times := times.duplicate()
	new_times[1] = farm_stamp + 500
	new_times[2] = farm_stamp + 500
	farm_baseline.farm = [1, "111" + "0".repeat(93), new_times]
	transport.deliver("game:account", {"recoveryId": 9, "baseRevision": 16, "revision": 17,
		"requestId": action.requestId, "body": JSON.stringify({"format": 2, "farm": farm_baseline.farm, "lingshi": 892}),
		"index": 0, "count": 1, "serverTimeMs": farm_stamp + 500})
	_result(transport, 8, action.requestId, 17)
	_check(FarmPlots.cell_state(1).is_empty() and Profile.lingshi() == 900 and farm_receipts.size() == 1, "旧轮次提前替换灵田")
	transport.deliver("game:account-result", {"version": 1, "requestId": action.requestId, "code": "OK", "recoveryId": 9,
		"revision": 17, "farm": {"op": "sow", "cells": [1, 2]}})
	_check(farm_receipts.size() == 2 and farm_receipts[1].ok and FarmPlots.cell_state(1).id == "ginseng" \
			and FarmPlots.cell_state(2).id == "ginseng" and Profile.lingshi() == 892, "一次确认没有安装两格和扣费")
	farm_baseline.lingshi = 892
	transport.deliver("baseline", {"recoveryId": 10, "scene": {"mapId": "city"}})
	transport.deliver("game:account", {"recoveryId": 10, "baseRevision": 0, "revision": 17,
		"requestId": "", "body": JSON.stringify(farm_baseline), "index": 0, "count": 1, "serverTimeMs": farm_stamp + 501})
	_check(not actions.farm_action({"op": "harvest", "field": 0}) and FarmPlots.cell_state(2).id == "ginseng" \
			and farm_receipts.size() == 2, "切图丢失灵田或重放奖励")
	transport.deliver("game:account", {"recoveryId": 10, "baseRevision": 17, "revision": 18,
		"requestId": "", "body": JSON.stringify({"format": 2, "farm": [1, "0".repeat(96), new_times]}),
		"index": 0, "count": 1, "serverTimeMs": farm_stamp + 600})
	_check(not Profile.remote_ready() and FarmPlots.cell_state(2).id == "ginseng" and _last_error == "INVALID_ACCOUNT", "坏灵田分片覆盖旧档")
	_tutorial_checks(transport, source)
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
		print("PF-36e FARM ACCOUNT PASS")
		print("PF-36f TUTORIAL ACCOUNT PASS")
	quit(0 if _errors == 0 else 1)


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
	_piece(transport, 11, 0, 18, JSON.stringify(novice))
	transport.deliver("game:tutorial-settings", {"recoveryId": 10, "readLevel": 90, "mutedTips": ["inherit"]})
	_check(Profile.remote_tutorial_settings().is_empty() and not Unl.has("inherit"), "旧轮次偏好或命令行开关解锁玩法")
	transport.deliver("game:tutorial-settings", {"recoveryId": 11, "readLevel": 90, "mutedTips": ["inherit", "trial"]})
	_check(Unl.used("inherit") and not Unl.has("inherit") and Unl.trial_ready("hualong"), "已读提示错误消耗试用或开放玩法")
	Tutor.set_state("basic", 2)
	Unl.use_trial()
	_check(Tutor.state("basic") == 0 and not Tutor.need_basic() and Unl.trial_ready("hualong"), "联机自行标记进度或绕入本地教学")
	events.clear()
	_check(actions.tutorial_action({"op": "trial"}), "当前轮试用意图无法发送")
	var request_id := actions.pending_request_id()
	_piece(transport, 11, 18, 19, JSON.stringify({"format": 2, "tutorial": 64}), request_id)
	_result(transport, 10, request_id, 19)
	_check(Unl.trial_ready("hualong") and trials.is_empty() and events.is_empty(), "旧回执提前消费试用")
	transport.deliver("game:account-result", {"version": 1, "requestId": request_id, "code": "OK", "recoveryId": 11,
		"revision": 19, "tutorial": {"op": "trial"}})
	_check(not Unl.trial_ready("hualong") and trials.size() == 1 and bool(trials[0].ok) and trials[0].requestId == request_id \
			and events == [request_id, "refreshed"], "试用确认或通用信号顺序错误")
	events.clear()
	_check(actions.refresh(), "教学对账无法发送")
	request_id = actions.pending_request_id()
	novice.tutorial = 64
	_piece(transport, 11, 0, 19, JSON.stringify(novice), request_id)
	_result(transport, 11, request_id, 19)
	_check(events == ["refreshed"] and trials.size() == 1 and not Unl.trial_ready("hualong"), "对账重复播放或冒充业务成功")
	events.clear()
	transport.deliver("baseline", {"recoveryId": 12, "scene": {"mapId": "lobby"}})
	_piece(transport, 12, 0, 19, JSON.stringify(novice))
	_check(events == ["refreshed"] and Profile.remote_tutorial_settings().is_empty() and not Unl.trial_ready("hualong"), "换图重置试用或复用旧偏好")
