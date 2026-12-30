extends "res://_tasks/season/fake_room.gd"
## UI-01 备战、商店、传承页自检共用的假服务端：装备、交易和传承的意图真的会算、会改账号，规则照服务端 shop.ts / inherit_rules.ts 写。
## 只在内存里，不连服、不写存档。lag = 隔多久回；fail = 下一笔直接回这个码；mute = 收到不回（测没等到准信）；after = 回之前先做一件事（测库存变了）。
## 结果不明的几条路：land = 下一笔照样记账，回的却是这个码，"-" 是什么都不回；jam = 头几次重取依次回这些码；save_error(码) = 插一条不带请求号的存档报错。
## 用法：var f := Fake.new(); f.rich(); f.bind()。改了 f.row 里的东西要 f.push()。

const Gear := preload("res://scripts/gear/gear.gd")
const Items := preload("res://scripts/raid_items.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")

var lag := 0.12
var fail := ""
var mute := false
var land := ""
var jam: Array[String] = []      # 真服务端上一笔还没落盘时重取回 BUSY，点得太密回 RATE_LIMITED
var after := Callable()
var auto := true                 # 收到就自己办
var box := {"stash": [], "gear": [], "ring": [], "carry": []}      # 没压缩过的那份，push 时编码
var inh := {"v": Inh.STATE_V, "granted": true, "bound": "hualong", "pity": {"since_hi": 3, "since_top": 12}, "draws": 24, "owned": []}
var _g := RandomNumberGenerator.new()
var _seen := 0


func _init() -> void:
	super()
	_g.seed = 20261229
	row["blade"] = ["aurora"]
	inh["owned"] = [["hualong", 1, 0, 1, 0.0, 0]]


func uid() -> String:
	var h := ""
	for i in 32:
		h += "%x" % _g.randi_range(0, 15)
	return "%s-%s-4%s-a%s-%s" % [h.substr(0, 8), h.substr(8, 4), h.substr(13, 3), h.substr(17, 3), h.substr(20, 12)]


func gear(q: int, slot: String, set_id := "", ilv := 26, lv := 0, unid := false) -> Dictionary:
	var it := Gear.make(q, slot, set_id, ilv, false, _g)
	it["uid"] = uid()
	it["v0"] = it["value"]
	if not unid:
		Gear.identify(it, _g)
		if lv > 0:
			Gear.add_exp(it, Gear.exp_to(it, lv), _g)
	return it


## 一个玩了一阵的号：身上三件，背包里装备四十来件、道具材料一堆，传承十来枚
func rich() -> void:
	row["lv"] = 36
	row["realm"] = 3
	row["lingshi"] = 86420
	row["diamonds"] = 2360
	row["shards"] = 1240
	row["wxp"] = {"fist": [12, 300], "sword": [7, 120], "fajue": [1, 0]}
	row["blade"] = ["ice", "ice", "gold"]
	row["ring_cap"] = 2
	var sets: Array = Gear.D.SET_IDS
	box["gear"] = [gear(3, "badge", str(sets[0]), 30, 8), gear(2, "glove", str(sets[0]), 28, 4), gear(1, "watch", "", 24, 0)]
	for i in 34:
		box["stash"].append(gear([0, 1, 1, 2, 2, 3, 0, 1, 2, 4][i % 10], Gear.D.SLOTS[(i * 3 + i / 7) % 5], str(sets[(i * 5) % sets.size()]), 18 + (i * 7) % 20, [0, 0, 0, 4, 0, 0, 0, 0, 12, 0][i % 10], i % 9 == 4 or i % 11 == 7))
	box["stash"][3]["lk"] = true
	for i in 26:
		box["stash"].append(Items.herb(i % 3))
	for i in 6:
		box["stash"].append(Items.mat(i % 3))
	for i in 5:
		box["stash"].append(Items.tool("reveal" if i % 2 == 0 else "rune"))
	box["ring"] = [Items.herb(1)]
	box["carry"] = [Items.tool("reveal")]
	var own: Array = []
	var i := 0
	for e: Dictionary in Inh.ROSTER:
		var id := str(e["id"])
		if not Inh.playable(id) or i >= 13:
			continue
		var n: int = [4, 2, 7, 1, 3, 12, 2, 1, 5, 1, 2, 1, 1][i]
		var lv: int = [14, 6, 21, 1, 9, 30, 3, 1, 12, 1, 5, 1, 2][i]
		own.append([id, n, clampi(n - 1, 0, 9), lv, 0.0 if lv >= 30 else floorf(Inh.xp_need(lv) * 0.4), [2, 1, 4, 0, 3, 4, 1, 0, 2, 0, 1, 0, 0][i]])
		i += 1
	inh["owned"] = own
	if not _entry("hualong").is_empty():
		inh["bound"] = "hualong"
	else:
		own.append(["hualong", 1, 0, 1, 0.0, 0])


## 刚进来的新号：什么都没有
func fresh(lv := 7) -> void:
	row["lv"] = lv
	row["realm"] = 0
	row["lingshi"] = 60
	row["diamonds"] = 0
	row["shards"] = 0


func _entry(id: String) -> Array:
	for r: Array in inh["owned"]:
		if str(r[0]) == id:
			return r
	return []


static func _code(it: Dictionary) -> Variant:
	if it["kind"] == "gear":
		var o := {}
		for k: String in ["kind", "uid", "slot", "set", "tier", "ilv", "lv", "exp", "xp_in", "lk", "unid", "main", "subs", "value"]:
			o[k] = it[k]
		o["ident_cost"] = Gear.ident_cost(it)
		if o["unid"]:
			o["main"] = ""
			o["subs"] = []
		if it.has("recal"):
			o["recal"] = it["recal"]
		return o
	var c := 10 if it.get("use") == "rune" else 11
	if it["kind"] == "herb":
		c = int(it["region"])
	elif it["kind"] == "mat":
		c = 5 + int(it["region"])
	return int(it["value"]) * 16 + c


func push(request := "") -> void:
	for k: String in box:
		row[k] = (box[k] as Array).map(_code)
	row["inherit"] = inh
	rev += 1
	row["quest"] = quest
	row["season"] = season
	# 一片最多 7 KB，和真服务端一样拆开发
	var body := JSON.stringify(row)
	var n := ceili(body.length() / 6000.0)
	for i in n:
		emit("game:account", {"recoveryId": round_no, "baseRevision": 0, "revision": rev, "requestId": request,
				"body": body.substr(i * 6000, 6000), "index": i, "count": n, "serverTimeMs": now} if i == 0 else {"recoveryId": round_no, "baseRevision": 0, "revision": rev,
				"requestId": request, "body": body.substr(i * 6000, 6000), "index": i, "count": n})


func bind() -> bool:
	var ok := super()
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_tick)
	return ok


func unbind() -> void:
	(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_tick)
	Profile.unbind_remote()


func _tick() -> void:
	while _seen < t.sent.size():
		var m := t.sent[_seen]
		_seen += 1
		if auto and str(m["op"]) in ["gear", "inherit", "weapon", "refresh"]:
			(Engine.get_main_loop() as SceneTree).create_timer(lag).timeout.connect(_serve.bind(m))


## 定时存档、保存设置出错时服务端发的那种：不说是哪一笔，多半和在路上的那笔无关
func save_error(code: String) -> void:
	emit("game:save-error", {"code": code})


func _refuse(id: String, code: String) -> void:
	emit("game:account-result", {"version": 1, "requestId": id, "code": code, "recoveryId": round_no, "revision": rev})


func _serve(m: Dictionary) -> void:
	var id := str(m["requestId"])
	if m["op"] == "refresh" and not jam.is_empty():
		_refuse(id, jam.pop_front())
		return
	if after.is_valid():
		var f := after
		after = Callable()
		f.call()
	if mute and m["op"] != "refresh":
		return
	var keep := [box.duplicate(true), row.duplicate(true), inh.duplicate(true)]
	var detail := {}
	var code := fail
	fail = ""
	if code == "" and m["op"] != "refresh":
		detail = {"op": ""}
		code = _do(m, detail)
	if code != "":
		box = keep[0]
		row = keep[1]
		inh = keep[2]
		_refuse(id, code)
		return
	if land != "" and m["op"] != "refresh":
		var c := land
		land = ""
		rev += 1
		if c != "-":
			_refuse(id, c)
		return
	push(id)
	var r := {"version": 1, "requestId": id, "code": "OK", "recoveryId": round_no, "revision": rev}
	if m["op"] == "inherit":
		r["inherit"] = detail
	emit("game:account-result", r)


func _find(uid_: String) -> Array:
	for k: String in ["stash", "gear"]:
		for i in (box[k] as Array).size():
			if str(box[k][i].get("uid", "")) == uid_:
				return [k, i, box[k][i]]
	return []


func _pay(n: int) -> bool:
	if int(row["lingshi"]) < n:
		return false
	row["lingshi"] = int(row["lingshi"]) - n
	return true


func _free() -> int:
	return int(row["stash_cap"]) - Profile.stash_slots(box["stash"])


## 办一笔，返回 "" 或原因码
func _do(m: Dictionary, detail: Dictionary) -> String:
	if m["op"] == "weapon":
		row["weapon"] = m["weapon"]
		return ""
	var a: Dictionary = m["action"]
	if m["op"] == "inherit":
		detail["op"] = a["op"]
		return _inherit(a, detail)
	var lv := int(row["lv"])
	if a.has("revision") and int(a["revision"]) != rev:
		return "STALE_ACCOUNT"
	var at := _find(str(a.get("uid", "")))
	if a.has("uid") and at.is_empty():
		return "GEAR_NOT_FOUND"
	var it: Dictionary = at[2] if not at.is_empty() else {}
	var stash: Array = box["stash"]
	match str(a["op"]):
		"identify":
			if not _pay(Gear.ident_cost(it)):
				return "INSUFFICIENT_LINGSHI"
			Gear.identify(it, _g)
		"identify-all":
			var sum := 0
			for g: Dictionary in stash:
				if Gear.is_gear(g) and Gear.unid(g):
					sum += Gear.ident_cost(g)
			if not _pay(sum):
				return "INSUFFICIENT_LINGSHI"
			for g: Dictionary in stash:
				if Gear.is_gear(g):
					Gear.identify(g, _g)
		"equip":
			if Gear.ilv(it) > lv:
				return "LEVEL_LOCKED"
			for i in (box["gear"] as Array).size():
				if box["gear"][i]["slot"] == it["slot"]:
					stash.append(box["gear"].pop_at(i))
					break
			stash.erase(it)
			box["gear"].append(it)
		"unequip":
			if _free() < 1:
				return "STASH_FULL"
			box["gear"].erase(it)
			stash.append(it)
		"gear-lock":
			it["lk"] = a["on"]
		"enhance":
			var e := 0
			for u: String in a["feed"]:
				var f := _find(u)
				if f.is_empty() or f[0] != "stash" or Gear.locked(f[2]):
					return "INVALID_MATERIALS"
				if (f[2] as Dictionary).get("recal", {}).has("o"):
					return "OFFER_PENDING"
				e += Gear.fodder_exp(f[2])
			if not _pay(Gear.feed_cost(e, Gear.ilv(it))):
				return "INSUFFICIENT_LINGSHI"
			for u: String in a["feed"]:
				stash.erase(_find(u)[2])
			Gear.add_exp(it, e, _g)
		"buy":
			var p := str(a["sku"]).split(":")
			var price := Econ.tool_price(p[0], lv) if p.size() == 1 else Econ.shop_gear_price(int(p[1]), lv)
			var n := mini(mini(int(a["quantity"]), _free()), int(row["lingshi"]) / price)
			if n < 1:
				return "STASH_FULL" if _free() < 1 else "INSUFFICIENT_LINGSHI"
			_pay(price * n)
			for i in n:
				stash.append(Items.tool(p[0]) if p.size() == 1 else gear(int(p[1]), p[2], "", lv))
		"kit":
			if int(row["lingshi"]) >= 200 or not (box["gear"] as Array).is_empty() or stash.any(func(x: Dictionary) -> bool: return x["kind"] == "gear"):
				return "KIT_UNAVAILABLE"
			for s: String in ["badge", "glove"]:
				var x := gear(0, s, "", lv)
				x["value"] = 0
				box["gear"].append(x)
		"upgrade-stash":
			if int(a["cap"]) != int(row["stash_cap"]):
				return "STASH_CHANGED"
			if not _pay(Econ.stash_price(int(row["stash_cap"]))):
				return "INSUFFICIENT_LINGSHI"
			row["stash_cap"] = int(row["stash_cap"]) + 10
		"upgrade-ring":
			if int(a["cap"]) != int(row["ring_cap"]):
				return "RING_CHANGED"
			if not _pay(Econ.ring_price(int(row["ring_cap"]))):
				return "INSUFFICIENT_LINGSHI"
			row["ring_cap"] = int(row["ring_cap"]) + 1
		"order":
			if lv < int(Econ.ECON.ORDER.level):
				return "LEVEL_LOCKED"
			if int(row["weekly"][3]) >= int(Econ.ECON.ORDER.weekly):
				return "ORDER_LIMIT"
			if _free() < 1:
				return "STASH_FULL"
			if not _pay(Econ.order_price(lv)):
				return "INSUFFICIENT_LINGSHI"
			row["weekly"][3] = int(row["weekly"][3]) + 1
			stash.append(gear(4 if _g.randf() < 0.15 else 3, str(a["slot"]), str(a["set"]), Econ.order_level(lv)))
		"recal":
			var rc: Dictionary = it.get("recal", {})
			if lv < int(Econ.ECON.RECAL.level) or Gear.q_of(it) < 3 or Gear.unid(it):
				return "INVALID_RECAL"
			if rc.has("o"):
				return "OFFER_PENDING"
			if rc.has("i") and int(rc["i"]) != int(a["line"]):
				return "RECAL_LINE"
			if not _pay(Econ.recal_price(Gear.ilv(it), int(rc.get("n", 0)))):
				return "INSUFFICIENT_LINGSHI"
			# 和 roll.ts 的 rerollSub 一样：档数不变，不和主词条、别的副词条重样
			var old: Dictionary = it["subs"][int(a["line"])]
			var keys: Array = Gear.D.SUB_ROLL.keys().filter(func(k: String) -> bool:
				return k != str(it["main"]) and not (it["subs"] as Array).any(func(x: Dictionary) -> bool: return not is_same(x, old) and str(x["k"]) == k))
			it["recal"] = {"i": int(a["line"]), "n": int(rc.get("n", 0)) + 1, "o": {"k": keys[_g.randi() % keys.size()], "r": (old["r"] as Array).map(func(_r: Variant) -> int: return _g.randi() % 4)}}
		"recal-keep", "recal-take":
			var rk: Dictionary = it.get("recal", {})
			if not rk.has("o"):
				return "NO_OFFER"
			if a["op"] == "recal-take":
				it["subs"][int(rk["i"])] = rk["o"]
			rk.erase("o")
		"buy-skin", "wear-skin":
			var id := str(a["id"])
			var has := id == "aurora" or (row["blade"] as Array).find(id, 1) > 0
			if a["op"] == "buy-skin":
				if has:
					return "OWNED"
				if not _pay(Econ.skin_price(id)):
					return "INSUFFICIENT_LINGSHI"
				row["blade"].append(id)
			elif not has:
				return "NOT_OWNED"
			row["blade"][0] = id
		"sell":
			var gone := {}
			var v := 0
			for q: Array in a["picks"]:
				var i := int(q[0])
				if i >= stash.size():
					return "ITEM_MISSING"
				var key := Profile.stack_key(stash[i])
				var left := int(q[1])
				for j in range(stash.size() - 1, -1, -1):
					if left > 0 and Profile.stack_key(stash[j]) == key and not gone.has(j):
						if Gear.is_gear(stash[j]) and Gear.locked(stash[j]):
							return "GEAR_LOCKED"
						if (stash[j] as Dictionary).get("recal", {}).has("o"):
							return "OFFER_PENDING"
						gone[j] = true
						v += int(stash[j]["value"])
						left -= 1
				if left > 0:
					return "ITEM_MISSING"
			var rest: Array = []
			for j in stash.size():
				if not gone.has(j):
					rest.append(stash[j])
			box["stash"] = rest
			row["lingshi"] = int(row["lingshi"]) + v
		"pack", "unpack", "to-ring", "from-ring":
			var from: String = {"pack": "stash", "unpack": "carry", "to-ring": "stash", "from-ring": "ring"}[a["op"]]
			var to: String = {"pack": "carry", "unpack": "stash", "to-ring": "ring", "from-ring": "stash"}[a["op"]]
			if int(a["index"]) >= (box[from] as Array).size():
				return "ITEM_MISSING"
			var x: Dictionary = box[from][int(a["index"])]
			if to == "carry" and (x["kind"] != "tool" or (box["carry"] as Array).size() >= 4):
				return "INVALID_CARRY"
			if to == "ring" and Items.slots_used(box["ring"]) + Items.size_of(x) > int(row["ring_cap"]):
				return "RING_FULL"
			if to == "stash" and Profile.stash_slots(stash + [x]) > int(row["stash_cap"]):
				return "STASH_FULL"
			box[from].remove_at(int(a["index"]))
			box[to].append(x)
		_:
			return "INVALID_ACTION"
	return ""


func _inherit(a: Dictionary, detail: Dictionary) -> String:
	if a["op"] == "draw":      # 只管扣钱、给一样的凡阶，不管保底
		row["diamonds"] = int(row["diamonds"]) - 100 * int(a["n"])
		detail["items"] = []
		for i in int(a["n"]):
			detail["items"].append({"id": "jingang_fozhang", "tier": Inh.tier_of("jingang_fozhang"), "pity": "", "rate_up": false, "outcome": "copy", "aw": 0, "cnt": 1})
		return ""
	var id := str(a.get("id", ""))
	var e := _entry(id)
	detail["id"] = id
	if e.is_empty():
		return "INHERIT_NOT_OWNED"
	match str(a["op"]):
		"bind":
			if not Inh.playable(id):
				return "INHERIT_NOT_PLAYABLE"
			if inh["bound"] == id:
				return "ALREADY_BOUND"
			if int(e[2]) < 1:
				return "INSUFFICIENT_COPIES"
			if str(a.get("replace", "")) != str(inh["bound"]):
				return "CONFIRM_REPLACE"
			e[2] = int(e[2]) - 1
			detail["previous"] = inh["bound"]
			inh["bound"] = id
		"train":
			if int(e[3]) >= Inh.MAX_LV:
				return "INHERIT_MAX"
			if int(e[2]) < int(a["n"]):
				return "INSUFFICIENT_COPIES"
			var per := int(Inh.COPY_XP[Inh.tier_of(id)])
			var need := float(Inh.xp_total(Inh.MAX_LV) - Inh.xp_total(int(e[3]))) - float(e[4])
			var n := mini(int(a["n"]), ceili(need / per))
			e[2] = int(e[2]) - n
			var x := float(e[4]) + n * per
			var l := int(e[3])
			while l < Inh.MAX_LV and x >= Inh.xp_need(l):
				x -= Inh.xp_need(l)
				l += 1
			e[3] = l
			e[4] = 0.0 if l >= Inh.MAX_LV else x
		"awaken":
			var cost := Inh.awaken_cost(id, int(e[5]))
			if cost == 0:
				return "AWAKEN_MAX"
			if int(row["shards"]) < cost:
				return "INSUFFICIENT_SHARDS"
			row["shards"] = int(row["shards"]) - cost
			detail["cost"] = cost
			e[5] = int(e[5]) + 1
		_:
			return "INVALID_ACTION"
	return ""
