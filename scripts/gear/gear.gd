extends RefCounted
## 装备系统（2026-12-10，参考原神圣遗物）的逻辑。常量在 gear_defs.gd，规则见 docs/装备系统方案/。
##
## 一件装备就是一个能直接存进 JSON 的字典（kind 仍是 "gear"，所以仓库 / 背包 / 拾取 / 结算 / 出售的老代码照常收发）：
##   gv 结构版本（2）、uid 唯一号（同名同品质的两件也不会叠成一摞）、name、tier = 品质 0..4、slot 部位、set 套装（白 / 绿为 ""）、
##   ilv 装备等级（= 掉落处的怪物等级，穿戴要人物等级 ≥ 它）、lv 强化等级、exp 这一级攒的经验、xp_in 一共吃进去的经验、
##   unid 未鉴定（局内捡到的都是；看得到部位 / 品质 / 等级 / 套装，看不到词条）、b4 来自首领（鉴定时传说初始 4 条的几率高）、
##   lk 上锁（不会被一键强化吃掉、不能卖）、main 主词条 id、subs 副词条 [{k: 词条 id, r: [每次强化落在哪一档 0..3]}]、value / v0 价值。
## 规则：
##   · 局内捡到 = 未鉴定，死了会丢；撤离带出来的普通 / 精良自动鉴定，稀有起在仓库里花钱鉴定；鉴定过的永远不丢（穿着进图也不丢）。
##   · 固定值词条（固定攻击 / 生命）存的是「装备等级下人物光身攻击 / 生命」的比例；算到人身上时按人物等级折（高等级时低等级装备的固定值就弱了）。
##     百分比词条和装备等级无关，只看品质和强化等级。
##   · 每强化 4 级一次副词条成长：不满 4 条加新的，满了随机强化一条；每次落在 70 / 80 / 90 / 100% 四档之一。
## 故意不写 class_name：用 preload 引用。不 preload raid_items / raid_profile（它们 preload 本文件）。

const D := preload("res://scripts/gear/gear_defs.gd")
const Prog := preload("res://scripts/progression.gd")
const CS := preload("res://scripts/combat_stats.gd")
const Data := preload("res://scripts/raid_data.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")

const GV := 2
const ICON_DIR := "res://assets/ui/gear/"

## 主角打出暴击：scripts/crit.gd 掷出来时置上（局内经 raid_manager.player_dmg_vs，别处经 Crit.hit），挨打的那个算完这一下取走（Crit.take）、在飘字的 o 里给 crit = true（样子在 dmg_pop.gd）
static var crit_flag := false
## raid_mob 把这一下算进伤害前记下是不是重击（铁拳 4 件）
static var hit_heavy := false
static var _rng: RandomNumberGenerator


static func rng() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng


# ====================================================================
# 读字段
# ====================================================================

static func is_gear(it: Dictionary) -> bool:
	return str(it.get("kind", "")) == "gear"


static func q_of(it: Dictionary) -> int:
	return clampi(int(it.get("tier", 0)), 0, 4)


static func slot_of(it: Dictionary) -> String:
	var s := str(it.get("slot", ""))
	return s if D.SLOTS.has(s) else "glove"


static func slot_index(it: Dictionary) -> int:
	return D.SLOTS.find(slot_of(it))


static func set_of(it: Dictionary) -> String:
	var s := str(it.get("set", ""))
	return s if D.SETS.has(s) else ""


static func ilv(it: Dictionary) -> int:
	return maxi(int(it.get("ilv", 1)), 1)


static func lv(it: Dictionary) -> int:
	return clampi(int(it.get("lv", 0)), 0, max_lv(it))


static func max_lv(it: Dictionary) -> int:
	return D.Q_MAX_LV[q_of(it)]


static func unid(it: Dictionary) -> bool:
	return bool(it.get("unid", false))


static func locked(it: Dictionary) -> bool:
	return bool(it.get("lk", false))


static func q_name(q: int) -> String:
	return D.Q_NAMES[clampi(q, 0, 4)]


static func slot_name(slot: String) -> String:
	return str(D.SLOT_NAMES.get(slot, "装备"))


static func set_label(set_id: String) -> String:
	return str((D.SETS[set_id] as Dictionary)["name"]) if D.SETS.has(set_id) else ""


static func set_col(set_id: String) -> Color:
	return (D.SETS[set_id] as Dictionary)["col"] if D.SETS.has(set_id) else Color(0.62, 0.66, 0.74)


static func stat_name(k: String) -> String:
	return str(D.STAT_NAMES.get(k, k))


static func stat_icon(k: String) -> String:
	return str(D.STAT_ICON.get(k, "star"))


# ====================================================================
# 造装备
# ====================================================================

static func new_uid(g: RandomNumberGenerator = null) -> String:
	var r := g if g != null else rng()
	return "%x%06x" % [Time.get_ticks_usec() % 0xffffff, r.randi() % 0xffffff]


static func make_name(slot: String, set_id: String) -> String:
	if D.SETS.has(set_id):
		return set_label(set_id) + slot_name(slot)
	return D.PLAIN_NAME + slot_name(slot)


## 造一件未鉴定的装备。slot = "" 随机部位；set_id = "" 且品质够套装 → 八套里随机
static func make(q: int, slot: String, set_id: String, item_lv: int, boss := false, g: RandomNumberGenerator = null) -> Dictionary:
	var r := g if g != null else rng()
	var qq := clampi(q, 0, 4)
	var sl: String = slot if D.SLOTS.has(slot) else D.SLOTS[r.randi() % D.SLOTS.size()]
	var st := ""
	if qq >= D.SET_MIN_Q:
		st = set_id if D.SETS.has(set_id) else D.SET_IDS[r.randi() % D.SET_IDS.size()]
	var v := int(float(Data.TIER_VALUE[qq]) * r.randf_range(0.8, 1.3))
	return {"kind": "gear", "gv": GV, "uid": new_uid(r), "name": make_name(sl, st), "tier": qq, "slot": sl, "set": st,
		"ilv": maxi(item_lv, 1), "lv": 0, "exp": 0, "xp_in": 0, "unid": true, "b4": boss, "lk": false, "main": "", "subs": [],
		"value": v, "v0": v}


## 造一件并直接鉴定（坊市买到的、散件补给、老法宝迁移）
static func make_identified(q: int, slot: String, set_id: String, item_lv: int, g: RandomNumberGenerator = null) -> Dictionary:
	var it := make(q, slot, set_id, item_lv, false, g)
	identify(it, g)
	return it


## 掉落：raid_items.roll 的 gear 那一档调这里。ri = 区域，depth = 深度（定怪物等级），bonus = 来源加成（定普通怪 / 精英 / 首领档）
## up = 那一圈的回报加成（0~1，geo.zone_k 的 bonus，2026-12-11）：这么大的机会按高一档的来源掷品质——普通怪 / 低档搜点 → 精英档，
## 精英 → 首领档只算一半机会，首领到顶。以前是直接加在 bonus 上比门槛：+0.15 哪道门槛都够不着等于没有，+0.35 把所有普通怪都抬成了精英档
static func roll_drop(ri: int, depth: float, bonus: float, g: RandomNumberGenerator = null, up := 0.0) -> Dictionary:
	var r := g if g != null else rng()
	var mob_lv := Prog.mob_level(ri, depth)
	var src := src_class(bonus)
	var qs := src
	if up > 0.0 and src != "boss" and r.randf() < (up if src == "mob" else up * 0.5):
		qs = "elite" if src == "mob" else "boss"
	var q := roll_q(qs, band_of(mob_lv), r)
	var pool: Array = D.REGION_SETS[clampi(ri, 0, D.REGION_SETS.size() - 1)]
	if pool.is_empty():
		pool = D.SET_IDS
	var st: String = str(pool[r.randi() % pool.size()]) if q >= D.SET_MIN_Q else ""
	# 首领掉的高一级，但不跨段位（2026-12-10 LV-90：30 级首领掉 31 级的，共鸣者穿不上）
	var il := mini(mob_lv + 1, Prog.top_lv(Prog.realm_of(mob_lv))) if src == "boss" else mob_lv
	return make(q, "", st, il, src == "boss", r)


## 怪物等级 → 品质表的档（段位：0 觉醒者 … 8 神格者）
static func band_of(mob_lv: int) -> int:
	return clampi(Prog.realm_of(mob_lv), 0, (D.Q_TABLE["mob"] as Array).size() - 1)


static func src_class(bonus: float) -> String:
	if bonus >= D.SRC_BOSS_AT:
		return "boss"
	if bonus >= D.SRC_ELITE_AT:
		return "elite"
	return "mob"


static func roll_q(src: String, band: int, g: RandomNumberGenerator = null) -> int:
	var r := g if g != null else rng()
	var rows: Array = D.Q_TABLE.get(src, D.Q_TABLE["mob"])
	var row: Array = rows[clampi(band, 0, rows.size() - 1)]
	var tot := 0.0
	for x: Variant in row:
		tot += float(x)
	var pick := r.randf() * tot
	for i in row.size():
		pick -= float(row[i])
		if pick < 0.0:
			return i
	for i in range(row.size() - 1, -1, -1):
		if float(row[i]) > 0.0:
			return i
	return 0


static func _pick(w: Dictionary, g: RandomNumberGenerator, skip: Array = []) -> String:
	var tot := 0.0
	var last := ""
	for k: String in w:
		if not skip.has(k):
			tot += float(w[k])
			last = k
	if tot <= 0.0:
		return ""
	var x := g.randf() * tot
	for k: String in w:
		if skip.has(k):
			continue
		x -= float(w[k])
		if x <= 0.0:
			return k
	return last


## 鉴定：定主词条 + 初始副词条
static func identify(it: Dictionary, g: RandomNumberGenerator = null) -> void:
	if not unid(it) and str(it.get("main", "")) != "":
		return
	var r := g if g != null else rng()
	var q := q_of(it)
	it["main"] = _pick(D.MAIN_W.get(slot_of(it), {}), r)
	var pair: Array = D.Q_INIT[q]
	var p_more := D.P_MORE_BOSS if q >= 4 and bool(it.get("b4", false)) else D.Q_P_MORE[q]
	var n := int(pair[1]) if r.randf() < p_more else int(pair[0])
	var subs: Array = []
	it["subs"] = subs
	for i in n:
		_add_sub(it, r)
	it["unid"] = false
	it.erase("b4")


static func ident_cost(it: Dictionary) -> int:
	if not unid(it) or q_of(it) <= D.AUTO_IDENT_MAX_Q:
		return 0
	return int(ceilf(float(int(it.get("v0", it.get("value", 0)))) * D.IDENT_K))


static func _add_sub(it: Dictionary, g: RandomNumberGenerator) -> Dictionary:
	var subs: Array = it["subs"]
	var skip: Array = [str(it.get("main", ""))]
	for sb: Dictionary in subs:
		skip.append(str(sb.get("k", "")))
	var k := _pick(D.SUB_W, g, skip)
	if k == "":
		return {}
	var tier := g.randi() % D.ROLL_K.size()
	subs.append({"k": k, "r": [tier]})
	return {"k": k, "new": true, "r": tier}


# ====================================================================
# 数值
# ====================================================================

## 主词条现在的值（比例；固定值词条 = 装备等级下光身攻 / 血的比例）
static func main_val(it: Dictionary) -> float:
	var k := str(it.get("main", ""))
	if k == "" or not D.MAIN_MAX.has(k):
		return 0.0
	var f := float(lv(it)) / float(max_lv(it))
	return float(D.MAIN_MAX[k]) * D.Q_COEF[q_of(it)] * (D.MAIN_START + (1.0 - D.MAIN_START) * f)


static func sub_val(it: Dictionary, sb: Dictionary) -> float:
	var k := str(sb.get("k", ""))
	if not D.SUB_ROLL.has(k):
		return 0.0
	var s := 0.0
	for x: Variant in sb.get("r", []):
		s += D.ROLL_K[clampi(int(x), 0, 3)]
	return s * float(D.SUB_ROLL[k]) * D.Q_COEF[q_of(it)]


static func roll_val(it: Dictionary, k: String, tier: int) -> float:
	return D.ROLL_K[clampi(tier, 0, 3)] * float(D.SUB_ROLL.get(k, 0.0)) * D.Q_COEF[q_of(it)]


static func _base(kind: String, l: int) -> float:
	return CS.atk(l) if kind == "atk" else CS.hp(l)


## 一个词条的值显示成字：固定值写实数（按装备等级的光身数值折），百分比写 12.3%
static func fmt_stat(k: String, v: float, item_lv: int) -> String:
	if D.FLAT.has(k):
		return NumFmt.fmt(roundf(v * _base(str(D.FLAT[k]), item_lv)))
	return "%.1f%%" % (v * 100.0)


## 词条名（百分比的攻击 / 生命 / 防御后面加 %，和固定值分得开）
static func stat_label(k: String) -> String:
	var n := stat_name(k)
	if k in ["atk_pct", "hp_pct", "def_pct"]:
		return n + "%"
	return n


## 身上这一套加起来（比例）。plv = 人物等级：固定值按它折（< 0 = 按各自的装备等级，等于「同级」）。未鉴定的不算
static func stats(list: Array, plv := -1) -> Dictionary:
	var s := {}
	for k: String in D.STAT_NAMES:
		s[k] = 0.0
	s["seek"] = 0.0
	s["vital"] = 0.0
	var sets := {}
	for v: Variant in list:
		if not (v is Dictionary):
			continue
		var it: Dictionary = v
		if not is_gear(it) or unid(it):
			continue
		var il := ilv(it)
		var mk := str(it.get("main", ""))
		if s.has(mk):
			s[mk] = float(s[mk]) + _conv(mk, main_val(it), il, plv)
		for sb: Variant in it.get("subs", []):
			if sb is Dictionary:
				var k := str((sb as Dictionary).get("k", ""))
				if s.has(k):
					s[k] = float(s[k]) + _conv(k, sub_val(it, sb), il, plv)
		var st := set_of(it)
		if st != "":
			sets[st] = int(sets.get(st, 0)) + 1
	var set2: Array = []
	var set4: Array = []
	for st: String in sets:
		if int(sets[st]) >= 2:
			set2.append(st)
			var b2: Dictionary = (D.SETS[st] as Dictionary)["b2"]
			for k: String in b2:
				s[k] = float(s.get(k, 0.0)) + float(b2[k])
		if int(sets[st]) >= 4:
			set4.append(st)
	s["sets"] = sets
	s["set2"] = set2
	s["set4"] = set4
	return s


static func _conv(k: String, v: float, il: int, plv: int) -> float:
	if D.FLAT.has(k) and plv > 0:
		var kind := str(D.FLAT[k])
		return v * _base(kind, il) / maxf(_base(kind, plv), 1e-6)
	return v


## 给战斗用的汇总（raid_items.fx_total 转到这里）。老键照旧：atk（攻击加成）/ guard（受伤减免，按防御% + 生命 折成等效）/ seek / vital；
## 另有 hp / def / crit_rate / crit_dmg（含人物基础 5% / 50%）/ energy / morph / heal / dmg_* / set2 / set4 / ext_k（撤离读条倍数）/ seek_map（小地图）
static func fx(list: Array, plv := -1) -> Dictionary:
	var s := stats(list, plv)
	var atk := float(s["atk_pct"]) + float(s["atk_flat"])
	var hp := float(s["hp_pct"]) + float(s["hp_flat"])
	var dfp := float(s["def_pct"])
	# 防御% 在 Hammer 公式里折成「挨同级怪打少掉多少」；生命% 等于条被打得慢 1 / (1 + hp)
	var kk := 3.5 * CS.DEF_K / CS.A_NOM
	var ratio := (1.0 + kk) / (1.0 + kk * (1.0 + dfp))
	var guard := clampf(1.0 - ratio / (1.0 + hp), 0.0, 0.6)
	var set4: Array = s["set4"]
	var out := {
		"atk": atk, "guard": guard, "seek": float(s["seek"]), "vital": float(s["vital"]),
		"hp": hp, "def": dfp, "heal": float(s["heal"]), "energy": float(s["energy"]), "morph": float(s["morph"]),
		"crit_rate": clampf(D.BASE_CRIT_RATE + float(s["crit_rate"]), 0.0, 1.0), "crit_dmg": D.BASE_CRIT_DMG + float(s["crit_dmg"]),
		"dmg_fist": float(s["dmg_fist"]), "dmg_sword": float(s["dmg_sword"]), "dmg_spell": float(s["dmg_spell"]), "dmg_morph": float(s["dmg_morph"]),
		"sets": s["sets"], "set2": s["set2"], "set4": set4,
		"ext_k": 0.65 if set4.has("homebound") else 1.0,
		"seek_map": float(s["seek"]) + (0.5 if set4.has("scavenger") else 0.0),
	}
	return out


static func has4(f: Dictionary, set_id: String) -> bool:
	return (f.get("set4", []) as Array).has(set_id)


## 空的汇总（老代码 fx 字典的默认值也能用）
static func fx_empty() -> Dictionary:
	return fx([], -1)


# ====================================================================
# 强化
# ====================================================================

## 第 at 级 → at+1 级要多少经验
static func exp_need(q: int, at: int) -> int:
	return int(roundf(float(D.EXP_BASE + D.EXP_STEP * at) * D.Q_COEF[clampi(q, 0, 4)]))


## 从现在强化到 to_lv 还差多少经验
static func exp_to(it: Dictionary, to_lv: int) -> int:
	var q := q_of(it)
	var l := lv(it)
	var need := 0
	for a in range(l, mini(to_lv, max_lv(it))):
		need += exp_need(q, a)
	return maxi(need - int(it.get("exp", 0)), 0)


## 下一个副词条成长点（4 的倍数；满级 = 满级）
static func next_mark(it: Dictionary) -> int:
	var l := lv(it)
	return mini((l / D.SUB_STEP + 1) * D.SUB_STEP, max_lv(it))


## 当材料吃掉能给多少经验
static func fodder_exp(it: Dictionary) -> int:
	return D.FODDER_EXP[q_of(it)] + int(float(int(it.get("xp_in", 0))) * D.FEED_KEEP)


static func feed_cost(e: int) -> int:
	return int(ceilf(float(e) * D.COIN_PER_EXP))


## 加经验、升级、到 4 的倍数长副词条。返回这次的成长事件 [{k, new, r}]
static func add_exp(it: Dictionary, e: int, g: RandomNumberGenerator = null) -> Array:
	var r := g if g != null else rng()
	var evs: Array = []
	if unid(it):
		return evs
	var q := q_of(it)
	var l := lv(it)
	var cur := int(it.get("exp", 0)) + maxi(e, 0)
	it["xp_in"] = int(it.get("xp_in", 0)) + mini(maxi(e, 0), exp_to(it, max_lv(it)))      # 满级以后溢出的不算（当材料时返还按它）
	while l < max_lv(it) and cur >= exp_need(q, l):
		cur -= exp_need(q, l)
		l += 1
		if l % D.SUB_STEP == 0:
			it["lv"] = l
			var ev := _grow_sub(it, r)
			if not ev.is_empty():
				evs.append(ev)
	if l >= max_lv(it):
		cur = 0
	it["lv"] = l
	it["exp"] = cur
	it["value"] = int(it.get("v0", it.get("value", 0))) + int(float(int(it["xp_in"])) * 0.05)
	return evs


static func _grow_sub(it: Dictionary, g: RandomNumberGenerator) -> Dictionary:
	var subs: Array = it.get("subs", [])
	it["subs"] = subs
	if subs.size() < D.SUB_MAX_N:
		return _add_sub(it, g)
	if subs.is_empty():
		return {}
	var sb: Dictionary = subs[g.randi() % subs.size()]
	var tier := g.randi() % D.ROLL_K.size()
	(sb["r"] as Array).append(tier)
	return {"k": str(sb["k"]), "new": false, "r": tier}


## 一句话说一次成长：「暴击率 +2.9%（新词条）」
static func ev_text(it: Dictionary, ev: Dictionary) -> String:
	var k := str(ev.get("k", ""))
	return "%s +%s%s" % [stat_label(k), fmt_stat(k, roll_val(it, k, int(ev.get("r", 0))), ilv(it)), "（新词条）" if bool(ev.get("new", false)) else ""]


## 一键强化挑哪些材料：list 里（仓库）没上锁、已鉴定或普通 / 精良、品质 ≤ AUTO_FEED_MAX_Q、不是它自己的装备，从差的吃起，吃到下一个成长点为止。
## 返回 {idx: [list 下标…], exp, cost, to}；没材料 = idx 为空
static func auto_feed(target: Dictionary, list: Array) -> Dictionary:
	var out := {"idx": [], "exp": 0, "cost": 0, "to": lv(target)}
	if unid(target) or lv(target) >= max_lv(target):
		return out
	var need := exp_to(target, next_mark(target))
	var cand: Array = []
	for i in list.size():
		var v: Variant = list[i]
		if not (v is Dictionary):
			continue
		var it: Dictionary = v
		if not is_gear(it) or locked(it) or str(it.get("uid", "")) == str(target.get("uid", "-")):
			continue
		if q_of(it) > D.AUTO_FEED_MAX_Q or (unid(it) and q_of(it) > D.AUTO_IDENT_MAX_Q):
			continue
		cand.append(i)
	cand.sort_custom(func(a: int, b: int) -> bool:
		var ia: Dictionary = list[a]
		var ib: Dictionary = list[b]
		if q_of(ia) != q_of(ib):
			return q_of(ia) < q_of(ib)
		return fodder_exp(ia) < fodder_exp(ib))
	var got := 0
	var idx: Array = []
	for i: int in cand:
		if got >= need:
			break
		idx.append(i)
		got += fodder_exp(list[i])
	out["idx"] = idx
	out["exp"] = got
	out["cost"] = feed_cost(got)
	# 吃完到几级（不真改）
	var l := lv(target)
	var cur := int(target.get("exp", 0)) + got
	var q := q_of(target)
	while l < max_lv(target) and cur >= exp_need(q, l):
		cur -= exp_need(q, l)
		l += 1
	out["to"] = l
	return out


# ====================================================================
# 界面用的字
# ====================================================================

## [图标, 名字, 值]
static func main_line(it: Dictionary) -> Array:
	var k := str(it.get("main", ""))
	if unid(it) or k == "":
		return ["star", "主词条", "未鉴定"]
	return [stat_icon(k), stat_label(k), fmt_stat(k, main_val(it), ilv(it))]


## [[图标, 名字, 值, 每次的档 Array]]
static func sub_lines(it: Dictionary) -> Array:
	var out: Array = []
	if unid(it):
		return out
	for v: Variant in it.get("subs", []):
		if not (v is Dictionary):
			continue
		var sb: Dictionary = v
		var k := str(sb.get("k", ""))
		out.append([stat_icon(k), stat_label(k), "+" + fmt_stat(k, sub_val(it, sb), ilv(it)), sb.get("r", [])])
	return out


## 套装说明：[[件数门槛, 说明, 是否生效]]（worn = 身上的那一套，算件数）
static func set_lines(it: Dictionary, worn: Array) -> Array:
	var st := set_of(it)
	if st == "":
		return []
	var n := 0
	for v: Variant in worn:
		if v is Dictionary and set_of(v) == st and not unid(v):
			n += 1
	var d: Dictionary = D.SETS[st]
	return [[2, str(d["two"]), n >= 2], [4, str(d["four"]), n >= 4]]


## 格子右下 / 拾取卡上的一行小字
static func badge(it: Dictionary) -> String:
	if unid(it):
		return "未鉴定 · Lv.%d" % ilv(it)
	var ml: Array = main_line(it)
	return "%s %s" % [str(ml[1]), str(ml[2])]


## 一句话说明（拾取卡 / 背包 / 详情里没有专门排版的地方）
static func desc(it: Dictionary) -> String:
	var head := "%s · %s · Lv.%d" % [q_name(q_of(it)), slot_name(slot_of(it)), ilv(it)]
	if set_of(it) != "":
		head += " · %s套装" % set_label(set_of(it))
	if unid(it):
		return head + "；未鉴定：带出去后才知道词条（死了会丢）"
	var ml: Array = main_line(it)
	var parts: Array = ["%s %s" % [str(ml[1]), str(ml[2])]]
	for sl: Array in sub_lines(it):
		parts.append("%s %s" % [str(sl[1]), str(sl[2])])
	return head + "；" + "；".join(parts)


## 图标名（UiStyle.icon 用）：gear_<套装或 plain>_<部位>。第一次用到时把 assets/ui/gear/ 里的图塞进 UiStyle 的图缓存：
## 先找 item_<套装>_<部位>.png，没有找 item_plain_<部位>.png，再没有用老的法宝图
static func icon_name(it: Dictionary) -> String:
	var st := set_of(it)
	var sl := slot_of(it)
	var nm := "gear_%s_%s" % [st if st != "" else "plain", sl]
	var key := "icon_" + nm
	if not UiStyle._tex.has(key):
		var t: Texture2D = null
		for f: String in ["item_%s_%s" % [st, sl] if st != "" else "", "item_plain_%s" % sl]:
			if f == "":
				continue
			var p := ICON_DIR + f + ".png"
			if ResourceLoader.exists(p):
				t = load(p) as Texture2D
				break
		UiStyle._tex[key] = t if t != null else UiStyle.tex("icon_gear")
	return nm


## 空格子剪影（assets/ui/gear/slot_<部位>.png；没有 = null）
static func slot_art(slot: String) -> Texture2D:
	var p := ICON_DIR + "slot_%s.png" % slot
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


## 套装徽记（assets/ui/gear/set_<套装>.png；没有 = null，界面自己画色块）
static func set_art(set_id: String) -> Texture2D:
	var p := ICON_DIR + "set_%s.png" % set_id
	return load(p) as Texture2D if set_id != "" and ResourceLoader.exists(p) else null


# ====================================================================
# 存档：类型修正 + 老法宝迁移
# ====================================================================

## 读档时每件装备过一遍：老法宝（有 fx、没有 gv）换成新装备；JSON 读回来的数字转回 int；缺的字段补上
static func fix(it: Dictionary, plv := 1) -> void:
	if int(it.get("gv", 0)) < GV:
		_migrate_old(it, plv)
	for k: String in ["tier", "ilv", "lv", "exp", "xp_in", "value", "v0"]:
		if it.has(k):
			it[k] = int(it[k])
	if not (it.get("uid") is String) or str(it["uid"]) == "":
		it["uid"] = new_uid()
	it["slot"] = slot_of(it)
	it["set"] = set_of(it) if q_of(it) >= D.SET_MIN_Q else ""
	it["unid"] = bool(it.get("unid", false))
	it["lk"] = bool(it.get("lk", false))
	if not (it.get("main") is String):
		it["main"] = ""
	var subs: Array = []
	for v: Variant in (it.get("subs", []) if it.get("subs") is Array else []):
		if v is Dictionary and D.SUB_ROLL.has(str((v as Dictionary).get("k", ""))):
			var rr: Array = []
			for x: Variant in (v as Dictionary).get("r", []):
				rr.append(clampi(int(x), 0, 3))
			if rr.is_empty():
				rr.append(0)
			subs.append({"k": str((v as Dictionary)["k"]), "r": rr})
	it["subs"] = subs
	if not unid(it) and str(it["main"]) == "":
		it["unid"] = true
		identify(it)
	if not it.has("v0"):
		it["v0"] = int(it.get("value", 0))


## 老法宝 {name, tier, fx 攻 / 守 / 识 / 养, amt, value} → 新装备（已鉴定、同品质；攻 → 手套 / 守 → 徽章 / 识 → 拾荒者腕表 / 养 → 归途腕表）
static func _migrate_old(it: Dictionary, plv: int) -> void:
	var q := clampi(int(it.get("tier", 0)), 0, 4)
	var fxk := str(it.get("fx", "atk"))
	var slot: String = {"atk": "glove", "guard": "badge", "seek": "watch", "vital": "watch"}.get(fxk, "glove")
	var st: String = {"atk": "assault", "guard": "bulwark", "seek": "scavenger", "vital": "homebound"}.get(fxk, "assault")
	var nw := make_identified(q, slot, st, maxi(plv, 1))
	var keep_v := int(it.get("value", nw["value"]))
	it.clear()
	it.merge(nw)
	it["value"] = keep_v
	it["v0"] = keep_v
