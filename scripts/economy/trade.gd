extends RefCounted
## UI-01 交易服务：备战、商店、养成页改账号的唯一入口。单机和连服务端同一个接口：
##   run(op, args, done) → "" 表示发出去了，别的是没发的原因码；有结果了调 done(回执)。同一时间只有一笔在路上。
## 回执 = {ok, op, args, code, text 失败时给人看的话, gain [[条目原件, 件数]…], lost 同, changed [[前, 后]…], credits 信用点差, diamonds 星钻差,
##   inh {id: [前, 后]}, note 扩到几格之类, late 是不是对账才知道的}
## 回执是确认前后两份账号的差，不是界面自己算的：买十件只成了七件，就是七件和七件的钱。
## 结果不明（超时、断线、没确认落盘）时不报成功也不报失败：checking 变 true，隔几秒重取一次账号（不重发），按重取到的账号说话。
## 等太久就放开界面，说一句「回头看一眼余额」，自己接着对账，对上了照样发 changed。
## 不碰界面，也不排队重发。价钱和条件的只读查询也放在这里（下半截），界面别自己算。故意不写 class_name。

signal changed                   # 账号换了一版（不管是谁动的）
signal unsure(on: bool)          # 没等到准信，正在核对 / 核对完了

const Profile := preload("res://scripts/raid_profile.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Items := preload("res://scripts/raid_items.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Actions := preload("res://scripts/net_v2/account_actions.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")

const RETRY := 4.0               # 没准信时隔几秒重取一次
const GIVE_UP := 24.0            # 一直取不回来就先放开界面
const NEED_NET := "NEED_NET"
## 这些码说明结果不知道，不能当失败
const UNSURE: Array[String] = ["COMMIT_UNKNOWN", "LEASE_LOST", "SAVE_UNCONFIRMED", "NOT_READY", "ACCOUNT_GAP", "INVALID_ACCOUNT"]
const TEXT := {
	"BUSY": "稍等，上一笔还没办完", "CHECKING": "正在对账，马上就好", "RATE_LIMITED": "点太快了，缓一缓", "OFFLINE": "断线了，连上再试", "IN_RAID": "出击中，回大厅再弄",
	"UNSURE": "网不太稳，回头看一眼余额", "NOT_DONE": "刚才没办成，再试一次", "STALE_ACCOUNT": "东西变了，再看一眼",
	"ITEM_MISSING": "这件已经不在了", "GEAR_NOT_FOUND": "这件已经不在了", "INVALID_PICK": "东西变了，再看一眼",
	"INSUFFICIENT_LINGSHI": "信用点不够", "INSUFFICIENT_DIAMONDS": "星钻不够", "STASH_FULL": "背包满了", "RING_FULL": "储物戒放不下", "INVALID_CARRY": "随身四格满了",
	"GEAR_LOCKED": "上了锁，先解锁", "LEVEL_LOCKED": "等级还不够", "ORDER_LIMIT": "这周的定制做完了，周一 04:00 再来",
	"STASH_CHANGED": "格数变了，再看一眼价钱", "RING_CHANGED": "格数变了，再看一眼价钱", "OFFER_PENDING": "先选好校准出来的那条",
	"RECAL_LINE": "只能接着校准第一次选的那条", "INVALID_RECAL": "鉴定过的史诗、传说才能校准", "NO_OFFER": "没有等着选的词条",
	"INVALID_ENHANCEMENT": "材料变了，重新挑一下", "INVALID_MATERIALS": "材料变了，重新挑一下", "NO_UNIDENTIFIED_GEAR": "没有要鉴定的",
	"KIT_UNAVAILABLE": "现在领不了补给", "INVALID_GOOD": "这件下架了", "OWNED": "已经有了", "NOT_OWNED": "还没有这套",
	"INHERIT_NOT_OWNED": "还没得到这枚传承", "INHERIT_NOT_PLAYABLE": "这枚还没开放", "ALREADY_BOUND": "已经带着了", "INSUFFICIENT_COPIES": "份数不够",
	"CONFIRM_REPLACE": "本命刚换过，再看一眼", "INHERIT_MAX": "已经满级了", "INSUFFICIENT_SHARDS": "觉醒碎片不够", "AWAKEN_MAX": "四招都亮了", "INHERIT_LOCKED": "7 级开放传承",
	"WEAPON_LOCKED": "等级还不够，先拿别的", "WEAPON_BLOCKED": "手上正忙，等下再换",
	"INVALID_ACTION": "这一步没办成，回大厅看看", "NEED_NET": "连上服务器才能用", "SAME": "已经是这样了",
}
## 对账时只看这一笔该动的那样动没动：别处刚好进了一笔账，不能当成它办成了
const MOVES := {
	"buy": ["stash"], "order_gear": ["stash"], "sell": ["stash"], "identify": ["stash"], "identify_all": ["stash"], "enhance": ["stash"],
	"equip": ["gear"], "unequip": ["gear"], "take_kit": ["gear"], "set_lock": ["stash", "gear"], "recal": ["stash", "gear"], "recal_choose": ["stash", "gear"],
	"pack": ["carry"], "unpack": ["carry"], "to_ring": ["ring"], "from_ring": ["ring"], "upgrade_stash": ["stash_cap"], "upgrade_ring": ["ring_cap"],
	"buy_skin": ["skin"], "wear_skin": ["skin"], "weapon": ["weapon"], "bind": ["bound"], "train": ["own"], "awaken": ["own"],
}

var checking := false
var _act: Actions
var _t := {}                     # 在路上的这笔：{id, op, args, done, before, rev, secs}
var _next := 0.0
var _rev := -1
var _gone := false               # 中间断过：界面可能照着空账号画了，接上以后版本没变也要叫一遍


func _init() -> void:
	_act = Profile.remote_actions()
	if _act != null:
		_act.action_confirmed.connect(_confirmed)
		_act.failed.connect(_failed)
		_act.refreshed.connect(_refreshed)
	_rev = revision()


## 页面关掉时叫一下。在路上的那笔服务端照办，只是没人听回执了
func close() -> void:
	if _act != null:
		_act.action_confirmed.disconnect(_confirmed)
		_act.failed.disconnect(_failed)
		_act.refreshed.disconnect(_refreshed)
	_act = null
	_t = {}


static func say(code: String) -> String:
	return str(TEXT.get(code, "没办成，回大厅看看"))


## 还有一笔没回来
func busy() -> bool:
	return not _t.is_empty()


func pending() -> String:
	return str(_t.get("op", ""))


## 账号冻着，也没有请求在路上：不去重取就一直这样
func _stuck() -> bool:
	return _act != null and _act.busy() and _act.pending_request_id() == ""


## 账号能不能动：连服务端时要在大厅、账号已就绪
func can() -> String:
	if not Profile.is_remote():
		return "IN_RAID" if Profile.in_raid() else ""
	if _act == null:
		return "OFFLINE"
	if not _act.is_ready():
		return "CHECKING" if _stuck() else ("BUSY" if _act.busy() else "OFFLINE")
	return "" if _act.in_lobby() else "IN_RAID"


func revision() -> int:
	return _act.view_revision() if _act != null else 0


func run(op: String, args: Array = [], done := Callable()) -> String:
	if busy():
		return "BUSY"
	var no := can()
	if no != "":
		if _stuck():
			_check(true)
			_act.refresh()       # 账号冻着：这一下只去对账，不办事
		return no
	_t = {"op": op, "args": args.duplicate(true), "done": done, "before": snapshot(), "rev": revision(), "secs": 0.0, "id": ""}
	if not Profile.is_remote():
		var err := _solo(op, args)
		_finish.call_deferred(err == "", err if TEXT.has(err) or err == "" else "SOLO", err)
		return ""
	if _act.busy():
		_t = {}
		return "BUSY"
	if not _send(op, args):
		_t = {}
		return "STALE_ACCOUNT"
	_t["id"] = _act.pending_request_id()
	_check(false)                # 能发出去就是账号好了，别拿上一回的对账挡住这笔的回音
	return ""


## 每帧叫一下，管结果不明时的重取
func tick(dt: float) -> void:
	if _act == null:
		return
	_gone = _gone or not loaded()
	if busy():
		_t["secs"] = float(_t["secs"]) + dt
		if _act.pending_request_id() != str(_t["id"]):
			_check(true)         # 断线、换房间会把等着的那条悄悄丢掉，不发失败
	elif _stuck():
		_check(true)             # 账号冻着（开页前就冻了、放开界面以后、别的页丢了回执）：没人会来解，自己去对
	if checking:
		_next -= dt
		if busy() and float(_t["secs"]) > GIVE_UP + 15.0:
			_finish(false, "UNSURE")
			return               # 界面放开了，账号还冻着，下一帧接着对
		if _next <= 0.0 and _act.pending_request_id() == "":
			_next = RETRY
			_act.refresh()


func _send(op: String, args: Array) -> bool:
	match op:
		"bind":
			var a := {"op": "bind", "id": str(args[0])}
			if str(args[1]) != "":
				a["replace"] = str(args[1])
			return _act.submit_inherit(a)
		"train":
			return _act.submit_inherit({"op": "train", "id": str(args[0]), "n": int(args[1])})
		"awaken":
			return _act.submit_inherit({"op": "awaken", "id": str(args[0])})
		"weapon":
			return _act.select_weapon(str(args[0]))
	return _act.has_method(op) and bool(_act.callv(op, args))


func _confirmed(id: String) -> void:
	if busy() and id != "" and id == str(_t["id"]):
		if (_t["done"] as Callable).is_valid():
			_rev = revision()    # 收回执的那屏会自己重读，紧跟着的 refreshed 不用再整屏来一遍
		_finish(true, "")


func _failed(code: String) -> void:
	if not busy() or checking:
		return                   # 重取碰上「忙着」「太快」，说的是重取，不是这笔
	if code in UNSURE:
		_check(true)             # 这笔可能还在路上，编号留着：回执真来了还认得
	elif _act.pending_request_id() != str(_t["id"]):
		_finish(false, code)     # 还在路上就是别处的存档报错，和这笔无关


func _refreshed() -> void:
	if busy() and _act.pending_request_id() != str(_t["id"]):
		# 对过账了：该动的动过就是成了，没动就是没成。比的是整样东西，穿脱、上锁这种没多没少的也认得出来
		var was: Dictionary = _t["before"]
		var now := snapshot()
		var moved := revision() > int(_t["rev"]) and (MOVES.get(_t["op"], was.keys()) as Array).any(func(k: String) -> bool: return was[k] != now[k])
		_check(false)
		_t["late"] = true
		_finish(moved, "" if moved else "NOT_DONE")
	else:
		_check(false)
	if revision() != _rev or _gone:
		_rev = revision()
		_gone = false
		changed.emit()


func _check(on: bool) -> void:
	if checking != on:
		checking = on
		_next = 1.0
		unsure.emit(on)


func _finish(ok: bool, code: String, text := "") -> void:
	if _t.is_empty():
		return
	var t := _t
	_t = {}
	if checking:
		_check(false)
	var r := diff(t["before"], snapshot())
	r["ok"] = ok
	r["op"] = t["op"]
	r["args"] = t["args"]
	r["code"] = code
	r["text"] = "" if ok else (text if code == "SOLO" else say(code))
	r["late"] = bool(t.get("late", false))
	if not Profile.is_remote() and ok:
		changed.emit()
	var f: Callable = t["done"]
	if f.is_valid():
		f.call(r)


# ====================================================================
# 前后两份账号的差
# ====================================================================

static func snapshot() -> Dictionary:
	var own := {}
	for id: String in Store.owned_ids():
		own[id] = Store.owned(id)
		own[id].erase("new")     # 「看过没有」是客户端自己记的，账号一更新就会添上，不算账号动过
		own[id].erase("in")
	# 连服务端时读出来的本来就是副本，单机给的是存档本身
	var copy := func(l: Array) -> Array: return l if Profile.is_remote() else l.duplicate(true)
	return {"credits": Profile.lingshi(), "diamonds": Profile.diamonds(), "shards": Profile.shards(), "stash": copy.call(Profile.stash()), "gear": copy.call(Profile.gear()),
			"ring": copy.call(Profile.ring()), "carry": copy.call(Profile.carry()), "ring_cap": Profile.ring_cap(), "stash_cap": Profile.stash_cap(),
			"own": own, "bound": Store.bound_id_raw(), "skin": Ws.worn(), "weapon": Profile.weapon()}


static func diff(a: Dictionary, b: Dictionary) -> Dictionary:
	var was := _count(a)
	var now := _count(b)
	var gain: Array = []
	var lost: Array = []
	var same: Array = []
	for k: String in now:
		var n := int(now[k][1]) - (int(was[k][1]) if was.has(k) else 0)
		if n > 0:
			gain.append([now[k][0], n])
		if was.has(k) and k.begins_with("gear|") and was[k][0] != now[k][0]:
			same.append([was[k][0], now[k][0]])
	for k: String in was:
		var n := int(was[k][1]) - (int(now[k][1]) if now.has(k) else 0)
		if n > 0:
			lost.append([was[k][0], n])
	var inh := {}
	for id: String in b["own"]:
		var p: Dictionary = (a["own"] as Dictionary).get(id, {})
		var q: Dictionary = (b["own"] as Dictionary)[id]
		if p.is_empty() or int(p["n"]) != int(q["n"]) or int(p["cnt"]) != int(q["cnt"]) or int(p["lv"]) != int(q["lv"]) or p["xp"] != q["xp"] or int(p["aw"]) != int(q["aw"]):
			inh[id] = [p, q]
	var note := ""
	if a["stash_cap"] != b["stash_cap"]:
		note = "背包 %d 格" % int(b["stash_cap"])
	elif a["ring_cap"] != b["ring_cap"]:
		note = "储物戒 %d 格" % int(b["ring_cap"])
	elif a["skin"] != b["skin"]:
		note = "换上%s" % str(Ws.SKINS[b["skin"]]["name"])
	elif a["bound"] != b["bound"] and str(b["bound"]) != "":
		note = "本命换成%s" % Inh.name_of(str(b["bound"]))
	elif a["weapon"] != b["weapon"]:
		note = str(b["weapon"])
	return {"gain": gain, "lost": lost, "changed": same, "credits": int(b["credits"]) - int(a["credits"]), "diamonds": int(b["diamonds"]) - int(a["diamonds"]),
			"shards": int(b["shards"]) - int(a["shards"]), "inh": inh, "note": note}


## 身上、背包、戒指、随身合起来数。挪来挪去不算得到
static func _count(s: Dictionary) -> Dictionary:
	var same := {}               # 满仓有几千件，先按整件一样的并起来，再去拼叠放用的那串字
	for key: String in ["gear", "stash", "ring", "carry"]:
		for it: Dictionary in s[key]:
			same[it] = int(same.get(it, 0)) + 1
	var out := {}
	for it: Dictionary in same:
		var k := Profile.stack_key(it)
		if out.has(k):
			out[k][1] = int(out[k][1]) + int(same[it])
		else:
			out[k] = [it, int(same[it])]
	return out


# ====================================================================
# 单机（编辑器和自检用）：规则和服务端同表，成了返回 ""
# ====================================================================

static func _solo(op: String, a: Array) -> String:
	match op:
		"equip":
			return Profile.equip(Profile.find_uid("stash", str(a[0])))
		"unequip":
			return Profile.unequip(Profile.find_uid("gear", str(a[0])))
		"set_lock":
			var key := "stash" if Profile.find_uid("stash", str(a[0])) >= 0 else "gear"
			return Profile.set_lock(key, Profile.find_uid(key, str(a[0])), bool(a[1]))
		"identify":
			return Profile.identify(Profile.find_uid("stash", str(a[0])))
		"identify_all":
			return Profile.identify_all()
		"enhance":
			var at := "stash" if Profile.find_uid("stash", str(a[0])) >= 0 else "gear"
			var feed: Array = []
			for u: Variant in a[1]:
				feed.append(Profile.find_uid("stash", str(u)))
			return str(Profile.enhance(at, Profile.find_uid(at, str(a[0])), feed)["err"])
		"sell":
			return _solo_sell(a[0])
		"buy":
			return _solo_buy(str(a[0]), int(a[1]))
		"take_kit":
			return Profile.take_kit()
		"upgrade_stash":
			return Profile.upgrade_stash()
		"upgrade_ring":
			return Profile.upgrade_ring()
		"pack", "unpack", "to_ring", "from_ring":
			return str((load("res://scripts/raid_profile.gd") as GDScript).call(op, int(a[0])))
		"buy_skin":
			return Ws.buy(str(a[0]))
		"wear_skin":
			return Ws.wear(str(a[0]))
		"weapon":
			Profile.set_weapon(str(a[0]))
			return ""
		"bind":
			return Store.bind(str(a[0]), true)
		"train":
			return Store.train(str(a[0]), int(a[1]))
		"awaken":
			return Store.awaken(str(a[0]))
	return NEED_NET


static func _solo_sell(picks: Array) -> String:
	var s := Profile.stash()
	var gone := pick_rows(s, picks)
	if gone.is_empty():
		return "ITEM_MISSING"
	var v := 0
	for i: int in gone:
		if Gear.is_gear(s[i]) and Gear.locked(s[i]):
			return "GEAR_LOCKED"
		v += int(s[i].get("value", 0))
	gone.sort()
	gone.reverse()
	for i: int in gone:
		s.remove_at(i)
	Profile.data()["lingshi"] = Profile.lingshi() + v
	Profile.save()
	return ""


static func _solo_buy(sku_: String, n: int) -> String:
	var got := 0
	for i in n:
		var err := ""
		for g: Dictionary in Items.shop():
			if sku(g["item"]) == sku_:
				err = Profile.buy(g)
				got += 1 if err == "" else 0
				break
		if err != "":
			return "" if got > 0 else err
	return "" if got > 0 else "INVALID_GOOD"


# ====================================================================
# 只读：价钱和条件
# ====================================================================

## 卖出选了哪些：picks = [[下标, 件数]…]。同一叠从后往前取，和服务端 shop.ts 同一个取法。有一项对不上就整个作废，返回 []
static func pick_rows(stash: Array, picks: Array) -> Array:
	var out: Array = []
	var seen := {}
	for p: Array in picks:
		var at := int(p[0])
		var n := int(p[1])
		if at < 0 or at >= stash.size() or n < 1:
			return []
		var key := Profile.stack_key(stash[at])
		if seen.has(key):
			return []
		seen[key] = true
		for i in range(stash.size() - 1, -1, -1):
			if n > 0 and Profile.stack_key(stash[i]) == key:
				out.append(i)
				n -= 1
		if n > 0:
			return []
	return out


## 这些一共卖多少
static func sell_value(stash: Array, picks: Array) -> int:
	var v := 0
	for i: int in pick_rows(stash, picks):
		v += int(stash[i].get("value", 0))
	return v


## 货号。商品只报货号，不带本机生成的样子和价钱
static func sku(it: Dictionary) -> String:
	if it.get("kind") == "tool":
		return str(it.get("use", ""))
	if it.get("kind") == "gear":
		return "gear:%d:%s" % [int(it["tier"]), str(it["slot"])]
	return ""


## 还差多少信用点；够了是 0
static func short(price: int) -> int:
	return maxi(price - Profile.lingshi(), 0)


static func stash_price() -> int:
	return Econ.stash_price(Profile.stash_cap())


static func ring_price() -> int:
	return Econ.ring_price(Profile.ring_cap())


static func free_slots() -> int:
	return maxi(Profile.stash_cap() - Profile.stash_slots(), 0)


## 这周还能定制几件
static func orders_left() -> int:
	return maxi(int(Econ.ECON.ORDER.weekly) - int(Profile.weekly()[3]), 0)


## 账号在不在手上。断线时读到的是空的：钱是零、东西全没了，别拿它重算
static func loaded() -> bool:
	return not Profile.is_remote() or Profile.remote_ready()


## 能不能领补给：手头见底，身上和背包都没有装备
static func kit_ok() -> bool:
	if not loaded():
		return false
	if Profile.lingshi() >= Profile.KIT_LINE or not Profile.gear().is_empty():
		return false
	for it: Dictionary in Profile.stash():
		if Gear.is_gear(it):
			return false
	return true


## 没鉴定的 [几件, 一共多少钱]
static func identify_cost() -> Array:
	var n := 0
	var cost := 0
	for it: Dictionary in Profile.stash():
		if Gear.is_gear(it) and Gear.unid(it):
			n += 1
			cost += int(it["ident_cost"]) if it.has("ident_cost") else Gear.ident_cost(it)
	return [n, cost]
