extends RefCounted
## UI-01 备战的数据口：装备列表、属性、战力、强化和校准的预估、背包怎么分堆。
## 全是只读：改账号一律走 economy/trade.gd。装备 = 账号里那份字典，规则在 gear/gear.gd，价钱在 economy/econ_rules.gd。
## 每次现读，界面自己存一份到下次账号变了再取（连服务端时 Profile.stash() 是整份复制，别每帧叫）。故意不写 class_name。

const D := preload("res://scripts/gear/gear_defs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const CS := preload("res://scripts/combat_stats.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Trade := preload("res://scripts/economy/trade.gd")
const Unlocks := preload("res://scripts/unlocks.gd")

const SLOTS: Array = D.SLOTS
const FEED_MAX := 60
## 属性列哪些、按什么顺序；OPTIONAL 里的是 0 就不列
const STAT_ROWS: Array[String] = ["hp", "atk", "def", "crit_rate", "crit_dmg", "energy", "morph", "heal", "dmg_fist", "dmg_sword", "dmg_spell", "dmg_morph", "inh_dmg"]
const ROW_NAMES := {"hp": "生命", "atk": "攻击", "def": "防御", "crit_rate": "暴击率", "crit_dmg": "暴击伤害", "energy": "能量回复",
		"morph": "变身充能", "heal": "治疗加成", "dmg_fist": "拳伤害", "dmg_sword": "剑伤害", "dmg_spell": "魔法伤害", "dmg_morph": "变身伤害", "inh_dmg": "传承伤害"}
const OPTIONAL: Array[String] = ["heal", "dmg_fist", "dmg_sword", "dmg_spell", "dmg_morph", "inh_dmg"]


## 人物等级
static func plv() -> int:
	return int(Profile.cult(Profile.realm())[0])


## 商店没开之前别往那儿指：过去只有一扇锁着的门
static func shop_open() -> bool:
	return Unlocks.has("shop")


# ====================================================================
# 装备
# ====================================================================

static func uid_of(it: Dictionary) -> String:
	return str(it.get("uid", ""))


## 身上和仓库里的装备。slot = "" 全要。穿着的最前，然后品质、已鉴定、强化、装备等级
static func gear_list(slot := "") -> Array:
	var on := {}
	var out: Array = []
	for it: Dictionary in Profile.gear():
		if slot == "" or Gear.slot_of(it) == slot:
			out.append(it)
			on[uid_of(it)] = true
	for it: Dictionary in Profile.stash():
		if Gear.is_gear(it) and (slot == "" or Gear.slot_of(it) == slot):
			out.append(it)
	# 排序的数先算好一遍：仓库满的时候一趟要比六百多次
	var row := out.map(func(it: Dictionary) -> Array:
		var id := uid_of(it)
		return [(10000000 if on.has(id) else 0) + Gear.q_of(it) * 100000 + (0 if Gear.unid(it) else 10000) + Gear.lv(it) * 100 + mini(Gear.ilv(it), 99), id, it])
	row.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	return row.map(func(r: Array) -> Dictionary: return r[2])


## 按编号找，没有 = {}
static func find(uid: String) -> Dictionary:
	if uid != "":
		for l: Array in [Profile.gear(), Profile.stash()]:
			for it: Dictionary in l:
				if uid_of(it) == uid:
					return it
	return {}


static func worn(slot: String) -> Dictionary:
	return Profile.worn(slot)


static func is_worn(it: Dictionary) -> bool:
	return Gear.is_gear(it) and uid_of(Profile.worn(Gear.slot_of(it))) == uid_of(it)


## 穿这件要的人物等级；够了 = 0
static func need_lv(it: Dictionary) -> int:
	return Gear.ilv(it) if plv() < Gear.ilv(it) else 0


## 每个部位里仓库比身上强、现在就能穿的那件：{部位: [编号, 战力多多少]}。stash 由外面读一次传进来
static func better(stash: Array) -> Dictionary:
	var r := Profile.realm()
	var lv := plv()
	var on := Profile.gear()
	var base := CS.power(r, lv, Gear.fx(on, lv))
	var out := {}
	for it: Dictionary in stash:
		if not Gear.is_gear(it) or Gear.unid(it) or Gear.ilv(it) > lv:
			continue
		var slot := Gear.slot_of(it)
		var list := on.filter(func(w: Dictionary) -> bool: return Gear.slot_of(w) != slot)
		list.append(it)
		var d := CS.power(r, lv, Gear.fx(list, lv)) - base
		if d >= 1.0 and d > (float(out[slot][1]) if out.has(slot) else 0.0):
			out[slot] = [uid_of(it), d]
	return out


## 这件为什么不能卖、不能当材料；能 = ""
static func keep_why(it: Dictionary) -> String:
	if Gear.is_gear(it):
		if is_worn(it):
			return "先脱下来"
		if Gear.locked(it):
			return "上着锁"
		if not recal_offer(it).is_empty():
			return "校准的词条还没选"
	return ""


## 卖之前该提醒一句的：稀有以上、强化过的
static func dear(it: Dictionary) -> bool:
	return Gear.is_gear(it) and (Gear.q_of(it) >= 2 or Gear.lv(it) > 0)


## 一堆装备编号 → 交易用的 [[下标, 1]…]
static func picks_of(uids: Array) -> Array:
	var out: Array = []
	var s := Profile.stash()
	for i in s.size():
		if uids.has(uid_of(s[i])):
			out.append([i, 1])
	return out


## 变身充能的图标 power 是一张粉紫的画，染不了色，混在一排单色图标里很跳；换成养成页「变身」用的那道闪电
static func _glyph(nm: Variant) -> String:
	return "bolt" if str(nm) == "power" else str(nm)


## 主词条 [图标名, 名字, 值]
static func main_line(it: Dictionary) -> Array:
	var m := Gear.main_line(it)
	return [_glyph(m[0]), m[1], m[2]] if m.size() == 3 else m


## 副词条 [[图标名, 名字, 值, 落了几次]…]；没鉴定 = []
static func sub_lines(it: Dictionary) -> Array:
	var out: Array = []
	for sl: Array in Gear.sub_lines(it):
		out.append([_glyph(sl[0]), sl[1], sl[2], (sl[3] as Array).size() if sl[3] is Array else 1])
	return out


## 一条副词条 {k, r} 的 [图标名, 名字, 值]
static func line_row(it: Dictionary, sub: Dictionary) -> Array:
	var k := str(sub.get("k", ""))
	return [_glyph(Gear.stat_icon(k)), Gear.stat_label(k), "+" + Gear.fmt_stat(k, Gear.sub_val(it, sub), Gear.ilv(it))]


## 套装 {id, name, col, have 身上几件, lines [[件数, 说明, 生效没有]…]}；散件 = {}
static func set_info(it: Dictionary) -> Dictionary:
	var sid := Gear.set_of(it)
	if sid == "":
		return {}
	var on := Profile.gear()
	return {"id": sid, "name": Gear.set_label(sid), "col": Gear.set_col(sid), "have": _set_n(sid, on), "lines": Gear.set_lines(it, on)}


## 身上生效的套装 [{id, name, col, n, text}…]，2 件和 4 件各一条
static func active_sets() -> Array:
	var on := Profile.gear()
	var out: Array = []
	for sid: String in D.SET_IDS:
		var n := _set_n(sid, on)
		var s: Dictionary = D.SETS[sid]
		if n >= 2:
			out.append({"id": sid, "name": str(s["name"]), "col": s["col"] as Color, "n": 2, "text": str(s["two"])})
		if n >= 4:
			out.append({"id": sid, "name": str(s["name"]), "col": s["col"] as Color, "n": 4, "text": str(s["four"])})
	return out


static func _set_n(sid: String, on: Array) -> int:
	var n := 0
	for it: Dictionary in on:
		if Gear.set_of(it) == sid and not Gear.unid(it):
			n += 1
	return n


# ---------------------------------------------------------------- 强化
## 能不能强化；能 = ""
static func enhance_why(it: Dictionary) -> String:
	if Gear.unid(it):
		return "先鉴定"
	if not recal_offer(it).is_empty():
		return "先选好校准的词条"
	if Gear.lv(it) >= Gear.max_lv(it):
		return "强化满了"
	return ""


## 能当材料的：仓库里没上锁、不是它自己、没有待选词条的装备，便宜的在前
static func feed_list(uid: String) -> Array:
	var out: Array = []
	for it: Dictionary in Profile.stash():
		if Gear.is_gear(it) and uid_of(it) != uid and not Gear.locked(it) and recal_offer(it).is_empty():
			out.append(it)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka := Gear.q_of(a) * 1000 + Gear.lv(a) * 40 + Gear.ilv(a)
		var kb := Gear.q_of(b) * 1000 + Gear.lv(b) * 40 + Gear.ilv(b)
		return ka < kb if ka != kb else uid_of(a) < uid_of(b))
	return out


## 一键放入挑哪些（稀有及以下、没上锁，凑到下一个长词条的等级）
static func feed_auto(uid: String) -> Array:
	var key := "stash" if Profile.find_uid("stash", uid) >= 0 else "gear"
	var out: Array = []
	var s := Profile.stash()
	for j: int in Profile.enhance_auto(key, Profile.find_uid(key, uid)):
		if recal_offer(s[j]).is_empty():
			out.append(uid_of(s[j]))
	return out


## 喂这些会怎样：{exp, cost, from, to, frac 到了以后这级的进度, over 白喂了多少, marks 会长几条词条}
static func feed_preview(it: Dictionary, feed: Array) -> Dictionary:
	var e := 0
	for f: Dictionary in feed:
		e += Gear.fodder_exp(f)
	var q := Gear.q_of(it)
	var l := Gear.lv(it)
	var top := Gear.max_lv(it)
	var x := int(it.get("exp", 0)) + e
	while l < top and x >= Gear.exp_need(q, l):
		x -= Gear.exp_need(q, l)
		l += 1
	return {"exp": e, "cost": Gear.feed_cost(e, Gear.ilv(it)), "from": Gear.lv(it), "to": l, "frac": 1.0 if l >= top else float(x) / float(Gear.exp_need(q, l)),
			"over": x if l >= top else 0, "marks": floori(l / float(D.SUB_STEP)) - floori(Gear.lv(it) / float(D.SUB_STEP))}


# ---------------------------------------------------------------- 校准
## 能不能校准；能 = ""
static func recal_why(it: Dictionary) -> String:
	if Gear.unid(it):
		return "先鉴定"
	if Gear.q_of(it) < int(Econ.ECON.RECAL.minTier):
		return "史诗以上才能校准"
	if plv() < int(Econ.ECON.RECAL.level):
		return "%d 级开放校准" % int(Econ.ECON.RECAL.level)
	return ""


## 认准了第几条副词条；还没校准过 = -1
static func recal_line(it: Dictionary) -> int:
	return int((it["recal"] as Dictionary).get("i", -1)) if it.get("recal") is Dictionary else -1


static func recal_tries(it: Dictionary) -> int:
	return int((it["recal"] as Dictionary).get("n", 0)) if it.get("recal") is Dictionary else 0


## 花过钱、还没选的新词条 {k, r}；没有 = {}
static func recal_offer(it: Dictionary) -> Dictionary:
	if it.get("recal") is Dictionary and (it["recal"] as Dictionary).get("o") is Dictionary:
		return (it["recal"] as Dictionary)["o"]
	return {}


static func recal_price(it: Dictionary) -> int:
	return Econ.recal_price(Gear.ilv(it), recal_tries(it))


# ====================================================================
# 属性和战力
# ====================================================================

## 换上这件以后身上是哪几件（只用来预估）
static func worn_with(it: Dictionary) -> Array:
	var out: Array = []
	for w: Dictionary in Profile.gear():
		if Gear.slot_of(w) != Gear.slot_of(it):
			out.append(w)
	out.append(it)
	return out


static func power(on: Variant = null) -> int:
	var r := Profile.realm()
	var lv := plv()
	return roundi(CS.power(r, lv, Gear.fx(on if on is Array else Profile.gear(), lv)))


## [{k, name, val 总值的字, add 装备加了多少的字}…]
static func stats(on: Variant = null) -> Array:
	var lv := plv()
	var list: Array = on if on is Array else Profile.gear()
	var s: Dictionary = Gear.stats(list, lv)
	var fx: Dictionary = Gear.fx(list, lv)
	var out: Array = []
	for k: String in STAT_ROWS:
		var val := 0.0
		var add := 0.0
		var flat := false
		match k:
			"hp":
				flat = true
				val = CS.hp(lv)
				add = val * (float(s["hp_pct"]) + float(s["hp_flat"]))
			"atk":
				flat = true
				val = CS.atk(lv)
				add = val * minf(float(s["atk_pct"]) + float(s["atk_flat"]), CS.GEAR_ATK_CAP)
			"def":
				flat = true
				val = CS.def(lv)
				add = val * float(s["def_pct"])
			"crit_rate", "crit_dmg":
				add = float(s.get(k, 0.0))
				val = float(fx.get(k, 0.0)) - add
			"energy", "morph":
				add = float(s.get(k, 0.0))
				val = 1.0
			"inh_dmg":
				var bid := Store.bound_id()
				val = Store.dmg_mult(bid) - 1.0 if bid != "" else 0.0
				if val > 0.0005:
					out.append({"k": k, "name": str(ROW_NAMES[k]), "val": "+%.1f%%" % (val * 100.0), "add": ""})
				continue
			_:
				add = float(s.get(k, 0.0))
		if OPTIONAL.has(k) and is_zero_approx(add):
			continue
		out.append({"k": k, "name": str(ROW_NAMES[k]),
				"val": NumFmt.fmt(val + add) if flat else "%.1f%%" % ((val + add) * 100.0),
				"add": ("+" + NumFmt.fmt(add) if add >= 0.5 else "") if flat else ("+%.1f%%" % (add * 100.0) if add > 0.0005 else "")})
	return out


# ====================================================================
# 背包
# ====================================================================

## 仓库按堆列：[{i 第一件的下标, n 件数, it}…]。kind = "" 全部 / tool 道具 / mat 材料（异植和能晶）/ gear 装备
static func pack_list(kind := "") -> Array:
	var s := Profile.stash()
	var out: Array = []
	for p: Array in Profile.stacks_of(s):
		var it: Dictionary = s[p[0]]
		var k := str(it.get("kind", ""))
		if kind == "" or k == kind or (kind == "mat" and k == "herb"):
			out.append({"i": int(p[0]), "n": int(p[1]), "it": it})
	var rank := {"tool": 0, "mat": 1, "herb": 2, "gear": 3}
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = rank.get(str(a["it"].get("kind", "")), 9)
		var rb: int = rank.get(str(b["it"].get("kind", "")), 9)
		if ra != rb:
			return ra < rb
		if int(a["it"].get("tier", 0)) != int(b["it"].get("tier", 0)):
			return int(a["it"].get("tier", 0)) > int(b["it"].get("tier", 0))
		return int(a["i"]) < int(b["i"]))
	return out


## 这一堆同样的在仓库里一共几件（异植满 99 件会拆成几堆）
static func same_n(it: Dictionary) -> int:
	var key := Profile.stack_key(it)
	var n := 0
	for o: Dictionary in Profile.stash():
		n += 1 if Profile.stack_key(o) == key else 0
	return n
