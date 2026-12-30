extends RefCounted
## UI-01 商店的数据：四类货、账号里要看的几个数、买卖弹窗的 spec。
## 只读。价钱都从 economy/econ_rules.gd 来，和服务端同一张表；扣多少、给什么由服务端定。
## 弹窗的 spec 不抓着商店那一屏：开着弹窗改窗口大小时，那一屏会整个重建。故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const Items := preload("res://scripts/raid_items.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const GearDefs := preload("res://scripts/gear/gear_defs.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Unlocks := preload("res://scripts/unlocks.gd")
const Ws := preload("res://scripts/weapon_skin/ws.gd")
const Item := preload("res://scripts/metro/mt_item.gd")
const VK := preload("res://scripts/vivid/vk.gd")

const MOST := 10                 # 道具一次最多拿几件
const EPIC := 3
const LEGEND := 4
## [编号, 名字, 底纹]，从上到下
const CATS := [["tool", "道具", "radar"], ["gear", "装备", "gauntlet"], ["order", "定制", "tool"], ["blade", "剑光", "sword"]]
## 老入口的名字
const OLD := {"skin": "blade", "sword": "blade"}
## 两种道具：一句用处、牌子的颜色
const TOOLS := {
	"reveal": {"line": "用一张，方圆 400 米能搜的地方全标上小地图。", "col": Color("ffb61f")},
	"rune": {"line": "原地开门撤离。读条 14 秒，谁都看得见，别站路口。", "col": Color("7a63ff")},
}
## 店长的话。hello 进门，full 仓库满，poor 差钱，lock 没开放，off 断线，bye 买成了
const TALK := {
	"tool": ["出门不揣两张？心真大。", "买完记得塞进随身格。", "雷达一响，宝贝全亮。"],
	"gear": ["刚拆封的，还热乎。", "便宜，但能打。", "先穿暖，再耍帅。"],
	"order": ["想要哪样，写下来。", "保底史诗，不坑鸽。", "一周三单，累着呢。"],
	"blade": ["伤害没变，气势变了。", "换个色，心情翻倍。", "剑光一亮，谁不回头。"],
	"bye": ["好眼光！", "钱货两清！", "拿稳，别掉了。", "下回还来啊。"],
	"wear": ["转一圈我看看。", "帅，绝对帅。"],
	"full": ["背包都鼓了，先腾腾。"],
	"poor": ["钱包在喊饿。", "先去打两只？"],
	"lock": ["给你留着，先练级。"],
	"off": ["信号断了，等等我。"],
}


## 「shop:gear」「order」「skin」……→ 哪一类
static func cat_of(tab: String) -> String:
	for k in tab.split(":"):
		k = str(OLD.get(k, k))
		if CATS.any(func(c: Array) -> bool: return c[0] == k):
			return k
	return "tool"


static func at(cat: String) -> int:
	return CATS.find_custom(func(c: Array) -> bool: return c[0] == cat)


## 这一类还差几级才开；开了 = 0
static func lock_lv(cat: String) -> int:
	var need := Unlocks.lv_of("shop")
	if cat == "order":
		need = maxi(need, int(Econ.ECON.ORDER.level))
	elif cat == "blade":
		need = maxi(need, Unlocks.lv_of("w_sword"))
	return need if Unlocks.lv() < need else 0


## 这一屏要用的数，账号变一次读一次：Profile.stash() 连服务端时是整份复制
static func snap() -> Dictionary:
	var st := Profile.stash()
	var have := {"reveal": 0, "rune": 0}
	for it: Dictionary in st + Profile.carry():
		if str(it.get("kind", "")) == "tool":
			have[it["use"]] = int(have.get(it["use"], 0)) + 1
	var own := Ws.ORDER.filter(func(id: String) -> bool: return Ws.owned(id))
	return {"lv": Profile.lv(), "money": Profile.lingshi(), "free": maxi(Profile.stash_cap() - Profile.stash_slots(st), 0), "have": have,
			"left": Trade.orders_left(), "own": own, "worn": Ws.worn()}


## 货架上的一类：[{sku, it, price, d 条目}…]
static func goods(cat: String) -> Array:
	var out: Array = []
	for g: Dictionary in Items.shop():
		var it: Dictionary = g["item"]
		if str(it["kind"]) != cat:
			continue
		var d := Item.of(it)
		d["unid"] = false        # 店里的一律买到就鉴定好
		out.append({"sku": Trade.sku(it), "it": it, "price": int(g["price"]), "d": d})
	return out


static func lv_text(n: int) -> String:
	return "%d 级" % n


## 上面那条牌子写的规矩
static func rule(cat: String, s: Dictionary) -> String:
	match cat:
		"gear":
			return "都是 %s，买到就鉴定好" % lv_text(int(s["lv"]))
		"order":
			return "一定是史诗以上，%d%% 出传说" % odds()
		"blade":
			return "只换样子，不加伤害"
	return "一次最多拿 %d 张" % MOST


static func odds() -> int:
	return roundi(float(Econ.ECON.ORDER.legendary) * 100.0)


# ====================================================================
# 买卖弹窗的 spec
# ====================================================================

## 仓库满不满在画的时候老要问，读一次存着，账号变了（recheck 先叫 max）再读
static func _box() -> Dictionary:
	return {"free": Trade.free_slots()}


## 背包满了往哪儿走：[按钮上的字, 去哪儿]。扩到头了就只剩卖东西
static func room_go() -> Array:
	return ["去扩容", "stash"] if Trade.stash_price() > 0 else ["去卖东西", "sell"]


## 背包满了：给条出路。只差钱时弹窗自己会写差多少
static func _room(page: Node, box: Dictionary) -> Dictionary:
	return {
		"lock": func(_n: int) -> String: return "背包满了" if int(box["free"]) < 1 else "",
		"fix": func(_n: int) -> Array: return [room_go()[0], func() -> void: page.call("leave_to", room_go()[1])] if int(box["free"]) < 1 else [],
	}


static func _price(it: Dictionary) -> int:
	return Econ.tool_price(it["use"], Profile.lv()) if it["kind"] == "tool" else Econ.shop_gear_price(int(it["tier"]), Profile.lv())


static func buy(page: Node, g: Dictionary) -> Dictionary:
	var it: Dictionary = g["it"]
	var tool := str(it["kind"]) == "tool"
	var box := _box()
	var most := func() -> int:
		box["free"] = Trade.free_slots()
		return clampi(mini(int(box["free"]), Profile.lingshi() / maxi(_price(it), 1)), 1, MOST) if tool else 1
	var out := _room(page, box)
	out.merge({
		"title": "买下", "word": "买下／入手／", "yes": "买下", "kind": "hot", "qty": [1, most.call()], "max": most,
		"items": func(n: int) -> Array:
			var d: Dictionary = (g["d"] as Dictionary).duplicate()
			d["n"] = n
			return [d],
		"text": str(TOOLS[it["use"]]["line"]) if tool else _main_text(str(it["slot"])),
		"cost": func(n: int) -> int: return _price(it) * n,
		"note": func(_n: int) -> String: return "背包满了，先腾一格" if int(box["free"]) < 1 else ("" if tool else _better(it)),
		"send": func(n: int) -> Array: return ["buy", [g["sku"], n]],
		"ok": func(r: Dictionary) -> Dictionary: return {"line": _tool_line(r) if tool else _gear_line(r)},
		"then": func(_r: Dictionary) -> void: page.call("bought", str(g["sku"])),
	})
	return out


## 这个部位会出什么主词条
static func _main_text(slot: String) -> String:
	var names: Array = (GearDefs.MAIN_W[slot] as Dictionary).keys().map(func(k: String) -> String: return Gear.stat_name(k))
	return "主词条一定是%s。" % names[0] if names.size() == 1 else "主词条从%s里出一条。" % "、".join(names)


## 身上那件品质更高就提醒一句
static func _better(it: Dictionary) -> String:
	var on := Profile.worn(str(it["slot"]))
	return "身上那件是%s，比这件好" % Gear.q_name(Gear.q_of(on)) if not on.is_empty() and Gear.q_of(on) > int(it["tier"]) else ""


static func _tool_line(r: Dictionary) -> String:
	var got := 0
	for g: Array in r["gain"]:
		got += int(g[1])
	var ask := int((r["args"] as Array)[1])
	return "只放得下 %d 张，花了 %s 信用点" % [got, VK.fmt_int(-int(r["credits"]))] if got < ask else "花了 %s 信用点" % VK.fmt_int(-int(r["credits"]))


## 到手那件的主词条，后面跟着副词条
static func _gear_line(r: Dictionary) -> String:
	if (r["gain"] as Array).is_empty():
		return ""
	var it: Dictionary = r["gain"][0][0]
	var m := Gear.main_line(it)
	var s := "主词条　%s %s" % [m[1], m[2]]
	var subs := Gear.sub_lines(it).map(func(l: Array) -> String: return "%s %s" % [l[1], l[2]])
	return s if subs.is_empty() else s + "　　副词条　" + "、".join(subs)


static func order_item(slot: String, set_id: String) -> Dictionary:
	return {"kind": "gear", "slot": slot, "set": set_id, "tier": EPIC, "name": Gear.make_name(slot, set_id), "ilv": Econ.order_level(Profile.lv())}


## 现在为什么不能下单；钱另算
static func order_why() -> String:
	return "周一 04:00 再来" if Trade.orders_left() < 1 else ""


static func order(page: Node, slot: String, set_id: String) -> Dictionary:
	var box := _box()
	var room := _room(page, box)
	var full: Callable = room["lock"]
	var set_: Dictionary = GearDefs.SETS[set_id]
	return {
		"title": "下单", "word": "下单／开工／", "yes": "下单", "kind": "hot",
		"items": func(_n: int) -> Array:
			box["free"] = Trade.free_slots()
			var d := Item.of(order_item(slot, set_id))
			d["unid"] = false
			d["sub"] = "史诗 %d%%　传说 %d%%" % [100 - odds(), odds()]
			return [d],
		"rows": [["等级", lv_text(Econ.order_level(Profile.lv()))], ["词条", "随机，做好就鉴定"], ["凑齐两件", str(set_["two"])]],
		"cost": func(_n: int) -> int: return Econ.order_price(Profile.lv()),
		"lock": func(n: int) -> String: return order_why() if order_why() != "" else str(full.call(n)),
		"fix": func(n: int) -> Array: return [] if order_why() != "" else (room["fix"] as Callable).call(n),
		"note": func(_n: int) -> String: return "背包满了，先腾一格" if int(box["free"]) < 1 else "",
		"send": func(_n: int) -> Array: return ["order_gear", [slot, set_id]],
		"ok": func(r: Dictionary) -> Dictionary:
			var top := not (r["gain"] as Array).is_empty() and Gear.q_of(r["gain"][0][0]) >= LEGEND
			return {"title": "出传说了！" if top else "做好了！", "line": _gear_line(r)},
		"then": func(_r: Dictionary) -> void: page.call("bought", "order"),
	}


static func skin(page: Node, id: String) -> Dictionary:
	return {
		"title": "买下", "word": "亮剑／换新／", "yes": "买下", "kind": "hot", "items": [Item.skin(id)], "text": skin_text(id) + "。买下就换上。",
		"cost": func(_n: int) -> int: return Ws.price(id),
		"lock": func(_n: int) -> String: return "已经有了" if Ws.owned(id) else "",
		"send": func(_n: int) -> Array: return ["buy_skin", [id]],
		"ok": func(_r: Dictionary) -> Dictionary: return {"items": [Item.skin(id)], "line": "已经换上了，拿剑就能看见"},
		"then": func(_r: Dictionary) -> void: page.call("bought", id),
	}


## 表里的说明用分号断句，界面上写成逗号
static func skin_text(id: String) -> String:
	return str(Ws.SKINS[id]["desc"]).replace("；", "，")
