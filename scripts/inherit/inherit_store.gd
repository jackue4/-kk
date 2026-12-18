extends RefCounted
## 上古传承（2026-11-26）：存档读写——拥有 / 熟练 / 觉醒 / 装配 / 材料 / 碎片 / 保底，启灵（抽卡）、炼化（合成 / 融合 / 分解）、熟练经验。
## 全部静态；读写 Profile.data()["inherit"]（照 farm_plots.data() 的写法：data() 就地核对类型、补默认、一次性发见面礼）。
## 接口约定见 _tasks/inherit/DESIGN.md §九（名字别改）；常量表在 inherit_defs.gd。
##
## 存档结构（JSON 读回来数字都是 float，data() 第一次读到时转回 int）：
##   "inherit": {
##     "v": 5,
##     "owned": {"<id>": {"n": 得到过几份, "cnt": 手里的份数（2026-11-27 消耗品：化龙一次吃一份）, "perm": 永久（吃了不扣份数；付费购买以后做，现在只有存档字段）,
##                        "lv": 熟练等级 1..30, "xp": 这一级的经验, "aw": 已觉醒技能数 0..4（E Z Q R 顺序）, "new": 新得未看}},
##       （v1 的 "spare" 余份第一次读到时迁成 cnt = max(1, spare + 1)、删掉 spare 键，只迁一次）
##     "bound": 本命传承的 id（"" = 没有；2026-11-27 §十四，照 Blox Fruits：吃下一份 = 绑定，之后化龙不限次数）,
##     "eq": 老名字（v2 的「装配」）：第一次读到 v2 存档时迁成 bound，之后每次写 bound 都抄一份（给还没改的老读者）,
##     "mats": {"shougu": n, "lingjing": n, "guhun": n},
##     "shard_tiers": [凡, 灵, 玄, 天, 神] 五阶碎片各自的个数（2026-11-30 §十八：碎片回到分阶）。老存档只折一次（按键在不在判断，幂等）：
##        v3 的统一碎片 "shard": n → 按价值全折成凡阶（× Defs.SHARD_UNI_TO_FAN，向下取整），删掉 shard 键（不凭空变出高阶碎片）；
##        v2 的分阶 "shards": [..] → 留着、按本阶价值折（× Defs.SHARD_V2_RATE[t]，向下取整）加进来，删掉 shards 键,
##     "shard_k": 碎片余额已经是哪个量级（2026-12-08 §二十五，v5：掉落 / 合成价都 ×Defs.SHARD_K）。没有这个键 = 老量级 1 → 读到时 shard_tiers 各阶 ×SHARD_K 一次、
##        写上 shard_k = SHARD_K；按这个键判断、不看版本号（老版本的代码读写过也会原样留着它），重复读 / 存盘再读都不会再乘,
##     "pity": {"since_hi": 距上次天阶以上几抽, "since_top": 距上次神阶几抽},
##     "draws": 有生以来启灵几抽,
##     "granted": 见面礼发过了（化龙 Lv1 觉醒 0/4 + 装配 + STARTER 材料；新档和没有这个键的老存档各发一次）,
##     "seen": 上次看启灵页时的三样材料数（红点：之后又攒了才亮；没有这个键 = 算新的）
##   }
## 不认识的 id（名录改名 / 新版本的存档）原样留着、所有接口都当没有；数量一律不小于 0。
## 大厅里的操作（启灵 / 合成 / 融合 / 分解 / 装配）在 Profile.in_raid() 时拒绝，返回「历练中不能…」；
## 结算类（add_exp / add_mats / add_shards / settle）局内局外都能调（raid_manager._finish 在 Profile.end_raid 之前调）。
## 每次修改后 Profile.save()（autosave = false 时不存，只给 _tasks/inherit/sim.gd 的十万次统计用）。
## 2026-11-27 份数（DESIGN §十三）：cnt(id) / perm(id) / can_use(id) / use_one(id)（化龙吃一份，局内也立刻存盘）/ spendable(id, force)（融合 / 分解能动的份数：
##   装配中的那枚留一份，force = 界面确认过可以用掉最后一份）/ fuse(ids, force) 被「留一份」挡住时返回 {ok: false, err: KEEP_HINT, keep: true, id}，
##   decompose(id, n, force) 同样情况把 last_keep 置真。得到一份的结果 outcome = "new" | "awaken" | "copy"（取代原来的 "spare"），带 cnt（"spare" 键 = cnt，老调用方兼容）。
##   老接口 spare(id) / spare_count(t) / fuse_pick(t) 还在，意思改成「不动装配中那一份的可用份数」。
## 2026-11-27 §十四（照 Blox Fruits：吃了永久 + 高阶稀缺）：
##   bound_id() / is_bound(id) / bind(id, force)（花一份绑成本命；永久的不花；要替换别的本命时不带 force 拒绝、返回 Defs.BIND_HINT 开头的文本，
##   last_replace = true，界面确认后带 force 再调；已是本命 / 没份数 / 未开放 / 历练中都拒绝）。equipped() / equip(id) 是老名字（= bound_id() / bind(id, false)）。
##   fruit_layer 吃（化龙）不再花份数（use_one / refund_one 留着给老自检，游戏里没人调）。本命那枚不再「留一份备用」：keep_n 恒 0、spendable = cnt。
##   五合一按品阶要 Defs.fuse_n(t) 份。
## 2026-11-30 §十八 碎片分五阶：shards(t)（t = 0..4 那一阶；-1 = 五阶合计）/ shard_total() / shard_arr()（五个数的拷贝）、add_shards(t, n)（越界忽略）/
##   add_shard(n, do_save, t := 0)（老接口，默认凡阶）；synth 花本阶 Defs.SYNTH_COST[t] 个、decompose 得本阶 Defs.DUP_SHARDS[t] × n 个；
##   settle 的碎片收 [五阶各几个]（int = 老调用方，记成凡阶），返回 shards / lost_shards 也是五个数。
## 故意不写 class_name：用 preload 引用。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Profile := preload("res://scripts/raid_profile.gd")

const V := 5      # 2026-12-08 §二十五：碎片量级 ×Defs.SHARD_K（老档余额一次放大，按 shard_k 键判断）
const LOCK_DRAW := "历练中不能启灵"
const LOCK_EQUIP := "历练中不能更换本命传承"
const LOCK_SYNTH := "历练中不能炼化"
const LOCK_FUSE := "历练中不能融合"
const LOCK_DECOMP := "历练中不能分解"

static var autosave := true      # 自检的大批量统计时关掉（别每抽写一次盘）
static var last_err := ""        # 最近一次失败的原因（draw / decompose 这类不返回文本的接口看这个）
static var last_keep := false    # 老字段（§十三「留一份」）：§十四 起恒为 false
static var last_replace := false # 最近一次 bind 因为要替换别的本命被拒（界面问过再 bind(id, true)）
static var _rng := RandomNumberGenerator.new()
static var _seeded := false
static var _ref: Dictionary = {}     # 上次核对过的那份 inherit 字典（同一个对象就不再核对）
static var _tier_ids: Array = []     # 各品阶的 id 列表（按名录顺序）


# ---------- 存档 ----------

static var _remote_source: WeakRef
static var _remote_revision := -1
static var _remote_view: Dictionary = {}


static func is_remote() -> bool:
	return Profile.is_remote()


static func _read() -> Dictionary:
	# 图鉴、红点与技能查询会反复读同一份账本。只在本人版本变化时复制，避免每帧按全图鉴平方级复制。
	if not is_remote():
		return data()
	var actions := Profile.remote_actions()
	var revision := actions.view_revision() if Profile.has_remote_inherit() else 0
	var same_owner: bool = actions != null and _remote_source != null and _remote_source.get_ref() == actions
	if same_owner and revision == _remote_revision:
		return _remote_view
	var prior := _remote_view if same_owner else {}
	_remote_source = weakref(actions) if actions != null else null
	_remote_revision = revision
	_remote_view = Profile.remote_inherit()
	if _remote_view.is_empty():
		# 入房未确认、退出或坏档都不能回退到本地档或触发化龙见面礼。
		_remote_view = {"v": V, "granted": false, "owned": {}, "eq": "", "bound": "", "draws": 0,
				"pity": {"since_hi": 0, "since_top": 0}, "mats": {"shougu": 0, "lingjing": 0, "guhun": 0},
				"shard_k": Defs.SHARD_K, "shard_tiers": [0, 0, 0, 0, 0, 0]}
	elif prior.get("granted", false):
		# 已读和入册只影响本会话红点，不能把旧余额或别的账号的标记写回服务端。
		_remote_view["seen"] = prior.get("seen", {})
		for id: String in _remote_view.owned:
			var old: Dictionary = prior.owned.get(id, {})
			_remote_view.owned[id]["new"] = old.is_empty() or old.get("new", false)
			_remote_view.owned[id]["in"] = old.get("in", false)
	return _remote_view


static func request_remote(action: Dictionary) -> Dictionary:
	# 只传操作选择。回执与更新后的本人快照都装好才准许揭示，不在本机预抽或预扣。
	var actions := Profile.remote_actions()
	if actions == null or not actions.submit_inherit(action):
		return {"ok": false, "code": "NOT_READY"}
	var result: Dictionary = await actions.inherit_finished
	if result.get("ok", false):
		last_err = ""
		if result.op == "draw":
			last_refund = int(result.refund)
	return result


static func fuse_intent(ids: Array) -> Dictionary:
	# 同一种传承可投入多份，合成唯一计数行，保留原界面的多选语义。
	var counts := {}
	for id: String in ids:
		counts[id] = int(counts.get(id, 0)) + 1
	var inputs := []
	for id: String in counts:
		inputs.append({"id": id, "count": counts[id]})
	return {"op": "fuse", "inputs": inputs}


static func data() -> Dictionary:
	if is_remote():
		return _read().duplicate(true)
	var d := Profile.data()
	if not (d.get("inherit") is Dictionary):
		d["inherit"] = {}
	var h: Dictionary = d["inherit"]
	if is_same(h, _ref):
		return h
	_normalize(h)
	_ref = h
	if not _b(h.get("granted", false)):
		_grant_starter(h)
		_save()
	return h


static func _save() -> void:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return
	if autosave:
		Profile.save()


static func _i(v: Variant, dflt := 0) -> int:
	if v is int:
		return v
	if v is float and not is_nan(v) and not is_inf(v):
		return int(v)
	return dflt


static func _f(v: Variant) -> float:
	if (v is float or v is int) and not is_nan(float(v)) and not is_inf(float(v)):
		return float(v)
	return 0.0


static func _b(v: Variant) -> bool:
	if v is bool:
		return v
	if v is int or v is float:
		return float(v) != 0.0
	return false


static func _normalize(h: Dictionary) -> void:
	h["v"] = V
	if not (h.get("owned") is Dictionary):
		h["owned"] = {}
	var own: Dictionary = h["owned"]
	for k: Variant in own.keys():
		if not (k is String) or not (own[k] is Dictionary):
			own.erase(k)
			continue
		if Defs.has(k):
			_fix_entry(own[k])
	# §十四：v2 的「装配」eq 第一次读到时迁成本命 bound（只迁一次：之后 bound 键已经在了）
	if not h.has("bound"):
		h["bound"] = str(h["eq"]) if h.get("eq") is String else ""
	h["bound"] = str(h["bound"]) if h.get("bound") is String else ""
	if h["bound"] != "" and not own.has(h["bound"]):
		h["bound"] = ""
	h["eq"] = h["bound"]
	if not (h.get("mats") is Dictionary):
		h["mats"] = {}
	var ms: Dictionary = h["mats"]
	for m: Array in Defs.MATS:
		ms[m[0]] = maxi(_i(ms.get(m[0], 0)), 0)
	# §十八：碎片分五阶（shard_tiers）。老存档只折一次——按键在不在判断（折完就删），不看版本号，重复读 / 重复 _normalize 都不会再折
	var nt := Defs.TIERS.size()
	var tiers: Array = []
	var old_t: Variant = h.get("shard_tiers")
	for t in nt:
		tiers.append(maxi(_i((old_t as Array)[t]), 0) if old_t is Array and t < (old_t as Array).size() else 0)
	# §二十五（v5）：碎片量级 ×SHARD_K。已有的分阶余额只放大一次——看 shard_k 键（没有 = 老量级 1），放大完写上；下面老键折算的率本来就是新量级
	var k_old := clampi(_i(h.get("shard_k", 1), 1), 1, Defs.SHARD_K)
	if k_old < Defs.SHARD_K:
		for t in nt:
			tiers[t] = mini(int(tiers[t]), MAX_SHARD) * Defs.SHARD_K / k_old
	h["shard_k"] = Defs.SHARD_K
	if h.has("shard"):      # v3 的统一碎片 → 全折成凡阶（按价值：统一价凡阶 30 → 凡阶 20），不凭空变出高阶
		var u := maxi(_i(h.get("shard", 0)), 0)
		tiers[0] = int(tiers[0]) + int(floor(float(u) * Defs.SHARD_UNI_TO_FAN + 0.0001))
		h.erase("shard")
	if h.has("shards"):     # v2 的分阶碎片 → 留着，按本阶价值折到新价（老价 20 / 30 / 50 / 80 / 100）
		if h["shards"] is Array:
			var sh: Array = h["shards"]
			for t in mini(sh.size(), nt):
				tiers[t] = int(tiers[t]) + int(floor(float(maxi(_i(sh[t]), 0)) * float(Defs.SHARD_V2_RATE[t]) + 0.0001))
		h.erase("shards")
	for t in nt:
		tiers[t] = clampi(int(tiers[t]), 0, MAX_SHARD)
	h["shard_tiers"] = tiers
	if not (h.get("pity") is Dictionary):
		h["pity"] = {}
	var p: Dictionary = h["pity"]
	p["since_hi"] = clampi(_i(p.get("since_hi", 0)), 0, Defs.PITY_HI - 1)      # §十四 保底拉长：老存档的计数接着数
	p["since_top"] = clampi(_i(p.get("since_top", 0)), 0, Defs.PITY_TOP - 1)
	h["draws"] = maxi(_i(h.get("draws", 0)), 0)
	h["granted"] = _b(h.get("granted", false))
	if h.get("seen") is Dictionary:
		var se: Dictionary = h["seen"]
		for m: Array in Defs.MATS:
			se[m[0]] = maxi(_i(se.get(m[0], 0)), 0)
	else:
		h.erase("seen")


static func _fix_entry(e: Dictionary) -> void:
	e["n"] = maxi(_i(e.get("n", 1), 1), 1)
	# 2026-11-27 消耗品：v1 的「余份」迁成份数 cnt = max(1, spare + 1)（手里那份 + 余份），删掉 spare 键——下次读到已经有 cnt，不再迁（幂等）
	if e.has("cnt"):
		e["cnt"] = clampi(_i(e.get("cnt", 0)), 0, Defs.MAX_CNT)
	else:
		# 老玩家至少给到和新档一样的 3 份（见面礼化龙 ×3），免得老档反而吃亏
		e["cnt"] = clampi(maxi(maxi(_i(e.get("spare", 0)), 0) + 1, 3), 1, Defs.MAX_CNT)
	e.erase("spare")
	e["perm"] = _b(e.get("perm", false))
	e["aw"] = clampi(_i(e.get("aw", 0)), 0, 4)
	e["lv"] = clampi(_i(e.get("lv", 1), 1), 1, Defs.MAX_LV)
	e["xp"] = maxf(_f(e.get("xp", 0.0)), 0.0)
	e["new"] = _b(e.get("new", false))
	_settle_lv(e)


## 经验够了就接着升（add_xp 同款循环，溢出接着升）；满级经验归零。返回升前等级
static func _settle_lv(e: Dictionary) -> int:
	var lv0 := int(e["lv"])
	var lv := lv0
	var x := float(e["xp"])
	while lv < Defs.MAX_LV and x >= float(Defs.xp_need(lv)):
		x -= float(Defs.xp_need(lv))
		lv += 1
	if lv >= Defs.MAX_LV:
		x = 0.0
	e["lv"] = lv
	e["xp"] = x
	return lv0


const MAX_SHARD := 9999999      # 每阶碎片上限（防坏档）


static func _new_entry() -> Dictionary:
	return {"n": 1, "cnt": 1, "perm": false, "lv": 1, "xp": 0.0, "aw": 0, "new": true}


## 见面礼「仙缘」：化龙（Lv1、觉醒 0/4）直接是本命传承（§十四：不送份数，STARTER.cnt = 0）+ STARTER 材料。只发一次（granted）
static func _grant_starter(h: Dictionary) -> void:
	var own: Dictionary = h["owned"]
	var fresh := not own.has(Defs.STARTER_ID)
	if fresh:
		own[Defs.STARTER_ID] = _new_entry()
		(own[Defs.STARTER_ID] as Dictionary)["cnt"] = 0
	var se: Dictionary = own[Defs.STARTER_ID]
	se["cnt"] = clampi(maxi(_i(se.get("cnt", 0)), int(Defs.STARTER.get("cnt", 0))), 0, Defs.MAX_CNT)
	if str(h.get("bound", "")) == "":
		h["bound"] = Defs.STARTER_ID
		h["eq"] = Defs.STARTER_ID
	var ms: Dictionary = h["mats"]
	var st: Dictionary = Defs.STARTER.get("mats", {})
	for k: String in st.keys():
		ms[k] = maxi(_i(ms.get(k, 0)) + int(st[k]), 0)
	h["granted"] = true


static func _e(id: String) -> Variant:
	if not Defs.has(id):
		return null
	var own: Dictionary = _read()["owned"]
	var e: Variant = own.get(id)
	return e if e is Dictionary else null


static func _fail(msg: String) -> String:
	last_err = msg
	return msg


static func _fd(msg: String) -> Dictionary:
	last_err = msg
	return {"ok": false, "err": msg}


static func _r() -> RandomNumberGenerator:
	if not _seeded:
		_rng.randomize()
		_seeded = true
	return _rng


## 自检用：固定随机数（之后 draw / fuse 的结果可复现）
static func seed_rng(s: int) -> void:
	_rng.seed = s
	_seeded = true


static func _ids_of_tier(t: int) -> Array:
	if _tier_ids.is_empty():
		for tt in Defs.TIERS.size():
			_tier_ids.append(Defs.ids_by_tier(tt))
	return _tier_ids[t] if t >= 0 and t < _tier_ids.size() else []


# ---------- 读 ----------

## 拥有的那份（拷贝）：{n, cnt, perm, lv, xp, aw, new}；没有 / 不认识 → {}
static func owned(id: String) -> Dictionary:
	var e: Variant = _e(id)
	return (e as Dictionary).duplicate() if e != null else {}


static func is_owned(id: String) -> bool:
	return _e(id) != null


## 收集度：拥有的（名录里认识的）有几枚
static func collect_count() -> int:
	var n := 0
	for k: String in (_read()["owned"] as Dictionary).keys():
		if Defs.has(k) and (_read()["owned"] as Dictionary)[k] is Dictionary:
			n += 1
	return n


static func owned_ids() -> Array:
	var out: Array = []
	for e: Dictionary in Defs.ROSTER:
		if is_owned(str(e["id"])):
			out.append(e["id"])
	return out


static func mat(k: String) -> int:
	return maxi(_i((_read()["mats"] as Dictionary).get(k, 0)), 0)


## 传承碎片（§十八 五阶各自记账）：t = 0..4 → 那一阶的个数；-1（或越界）→ 五阶合计
static func shards(t := -1) -> int:
	var a: Array = _read()["shard_tiers"]
	if t >= 0 and t < a.size():
		return maxi(_i(a[t]), 0)
	var n := 0
	for v: Variant in a:
		n += maxi(_i(v), 0)
	return n


static func shard_total() -> int:
	return shards(-1)


## 五阶碎片的个数（拷贝）[凡, 灵, 玄, 天, 神]
static func shard_arr() -> Array:
	return (_read()["shard_tiers"] as Array).duplicate()


# ---------- 份数（2026-11-27 消耗品，DESIGN §十三）----------

## 手里有几份灵丹（没有 / 不认识 → 0）。永久的（perm）照样记份数，只是吃了不扣
static func cnt(id: String) -> int:
	var e: Variant = _e(id)
	return int((e as Dictionary)["cnt"]) if e != null else 0


## 同 cnt（界面里叫「份数」的地方用哪个都行）
static func copies(id: String) -> int:
	return cnt(id)


## 永久传承（吃了不扣份数）。付费购买以后做，现在只有存档字段（自检能改）
static func perm(id: String) -> bool:
	var e: Variant = _e(id)
	return e != null and _b((e as Dictionary).get("perm", false))


## 有没有份数可花（拥有，且永久或份数 > 0）。§十四：只管「吃下 / 绑定」能不能花；化龙本身不再花份数
static func can_use(id: String) -> bool:
	var e: Variant = _e(id)
	return e != null and (_b((e as Dictionary).get("perm", false)) or int((e as Dictionary)["cnt"]) > 0)


## 老接口（§十三「化龙一次扣一份」，§十四 作废，游戏里没人调了，留给老自检）：扣一份；永久的不扣、返回 true；份数 0 / 没有 → false
static func use_one(id: String) -> bool:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return false
	last_err = ""
	var e: Variant = _e(id)
	if e == null:
		_fail("尚未得到这枚传承")
		return false
	var d: Dictionary = e
	if _b(d.get("perm", false)):
		return true
	if int(d["cnt"]) <= 0:
		_fail(Defs.EMPTY_HINT)
		return false
	d["cnt"] = int(d["cnt"]) - 1
	_save()
	return true


## 老接口（§十三 的退回，§十四 作废）：加回一份。永久的 / 没有 → false
static func refund_one(id: String) -> bool:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return false
	var e: Variant = _e(id)
	if e == null:
		return false
	var d: Dictionary = e
	if _b(d.get("perm", false)):
		return false
	d["cnt"] = mini(int(d["cnt"]) + 1, Defs.MAX_CNT)
	_save()
	return true


## 融合 / 分解要给这枚留几份：§十四 起恒 0（本命的能力已经绑定，不靠份数；§十三 的「装配中留一份」作废）。参数留着给老调用方
static func keep_n(_id: String, _force := false) -> int:
	return 0


## 融合 / 分解能动的份数（= 份数 cnt）
static func spendable(id: String, _force := false) -> int:
	return cnt(id)


## 某品阶一共有几份能动的（融合界面用）
static func spendable_count(t: int, force := false) -> int:
	var n := 0
	for id: String in _ids_of_tier(t):
		n += spendable(id, force)
	return n


## 一键放入融合槽：挑 Defs.fuse_n(t) 份 t 阶的份数（不够返回已有的，界面看 size）。
## 先挑份数多的（同样多按名录顺序），本命那枚放到最后挑（真要用它凑也行，能力不受影响，只是少一份存货）
static func pick_copies(t: int, _force := false) -> Array:
	var out: Array = []
	var need := Defs.fuse_n(t)
	if need <= 0:
		return out
	var order: Array = _ids_of_tier(t).duplicate()
	var bid := bound_id_raw()
	order.sort_custom(func(a: String, b: String) -> bool:
		var ka := (1 if a == bid else 0)
		var kb := (1 if b == bid else 0)
		if ka != kb:
			return ka < kb
		if cnt(a) != cnt(b):
			return cnt(a) > cnt(b)
		return Defs.index_of(a) < Defs.index_of(b))
	for id: String in order:
		for j in cnt(id):
			if out.size() >= need:
				return out
			out.append(id)
	return out


## 老接口（v1 叫「余份」）：= spendable(id)，不动装配中那一份
static func spare(id: String) -> int:
	return spendable(id)


## 老接口：= spendable_count(t)
static func spare_count(t: int) -> int:
	return spendable_count(t)


## 老接口：= pick_copies(t)
static func fuse_pick(t: int) -> Array:
	return pick_copies(t)


## 本命传承（§十四：已拥有且能用；否则 ""）。果键 / 化龙用它
static func bound_id() -> String:
	var id := bound_id_raw()
	return id if id != "" and is_owned(id) and Defs.playable(id) else ""


## 存档里记的本命（不管能不能用；界面「本命」标记、一键放入的排序用）
static func bound_id_raw() -> String:
	return str(_read().get("bound", ""))


static func is_bound(id: String) -> bool:
	return id != "" and bound_id_raw() == id


## 老名字（v2「装配」）：= bound_id()
static func equipped() -> String:
	return bound_id()


static func lv(id: String) -> int:
	var e: Variant = _e(id)
	return int((e as Dictionary)["lv"]) if e != null else 0


static func xp(id: String) -> float:
	var e: Variant = _e(id)
	return float((e as Dictionary)["xp"]) if e != null else 0.0


## 这一级的进度 0..1（满级 = 1；没有 = 0）
static func lv_frac(id: String) -> float:
	var l := lv(id)
	if l <= 0:
		return 0.0
	if l >= Defs.MAX_LV:
		return 1.0
	return clampf(xp(id) / float(Defs.xp_need(l)), 0.0, 1.0)


static func aw(id: String) -> int:
	var e: Variant = _e(id)
	return int((e as Dictionary)["aw"]) if e != null else 0


static func unlock_lv(id: String, i: int) -> int:
	return Defs.unlock_of(id, i)


## 第 i 个技能（0..3 = E Z Q R）熟练够了没有
static func skill_unlocked(id: String, i: int) -> bool:
	return i >= 0 and i < 4 and lv(id) >= unlock_lv(id, i)


## 第 i 个技能觉醒了没有（觉醒按 E → Z → Q → R 的顺序一个个点亮）
static func skill_awakened(id: String, i: int) -> bool:
	return i >= 0 and i < 4 and aw(id) > i


## 伤害倍率：1 + 0.02 × (Lv − 1)；PvP 加成封顶 +30%；没有 → 1
static func dmg_mult(id: String, pvp := false) -> float:
	var l := lv(id)
	return Defs.dmg_at(l, pvp) if l > 0 else 1.0


## 里程碑：Lv20 传承时长 +2 秒
static func dur_bonus(id: String) -> float:
	return Defs.DUR_BONUS if lv(id) >= Defs.DUR_LV else 0.0


## 里程碑：Lv25 冷却 ×0.9
static func cd_mult(id: String) -> float:
	return Defs.CD_MULT if lv(id) >= Defs.CD_LV else 1.0


## 里程碑：Lv30 圆满（卡面金边）
static func perfect(id: String) -> bool:
	return lv(id) >= Defs.PERFECT_LV


## 一键放入：材料最多够几抽（上限 10）
static func draw_max() -> int:
	var n := Defs.TEN
	for k: String in Defs.DRAW_COST.keys():
		var c := int(Defs.DRAW_COST[k])
		if c > 0:
			n = mini(n, floori(float(mat(k)) / float(c)))
	return maxi(n, 0)


## 一键放入：能放几个古魂（每抽最多一个）
static func boost_avail() -> int:
	return mini(mat(Defs.BOOST_MAT), draw_max())


static func pity() -> Dictionary:
	var h := _read()
	var p: Dictionary = h["pity"]
	var sh := int(p["since_hi"])
	var st := int(p["since_top"])
	return {"since_hi": sh, "since_top": st, "draws": int(h["draws"]),
			"hi_left": Defs.PITY_HI - sh, "top_left": Defs.PITY_TOP - st,
			"first": int(h["draws"]) == 0, "soft": st + 1 >= Defs.SOFT_TOP}


## 下一抽各品阶的概率（%，和为 100），含保底（软保底加成 / 硬保底强制 / 新手首抽）；不含十连保底（要看那一批前面出了什么）
static func odds_now(boost := false) -> Array:
	var p := pity()
	return _dist(boost, int(p["since_hi"]) + 1, int(p["since_top"]) + 1, bool(p["first"]), 0)["p"]


## 有新得未看的，或上次进启灵页以后又攒了材料、够启灵（主城圆钮小红点）。
## 只看「够不够启灵」的话，刷图的人红点就一直亮着、等于没有（fix 轮改）
static func has_news() -> bool:
	return any_new() or draw_news()


## 启灵页签 / 主城红点：够启灵，而且比上次看启灵页时多了材料（seen = 那时的三样材料数；新档 / 老存档没有 = 算新的）
static func draw_news() -> bool:
	if draw_max() <= 0:
		return false
	var seen: Variant = _read().get("seen")
	if not (seen is Dictionary):
		return true
	for m: Array in Defs.MATS:
		if mat(str(m[0])) > _i((seen as Dictionary).get(m[0], 0)):
			return true
	return false


## 看过启灵页了：记下现在的材料数（之后又攒了才再亮红点）
static func mark_seen() -> void:
	var s := {}
	for m: Array in Defs.MATS:
		s[m[0]] = mat(str(m[0]))
	var h := _read()
	if h.get("seen") is Dictionary and (h["seen"] as Dictionary) == s:
		return
	h["seen"] = s
	_save()


## 第 i 个技能现在的键字（觉醒了用觉醒版的字）；没有 → 「？」
static func skill_glyph(id: String, i: int) -> String:
	var g := Defs.skill_glyph(id, i, skill_awakened(id, i))
	return g if g != "" else "？"


static func any_new() -> bool:
	for id: String in owned_ids():
		if _b((_e(id) as Dictionary).get("new", false)):
			return true
	return false


static func is_new(id: String) -> bool:
	var e: Variant = _e(id)
	return e != null and _b((e as Dictionary).get("new", false))


static func clear_new(id: String) -> void:
	var e: Variant = _e(id)
	if e != null and _b((e as Dictionary).get("new", false)):
		(e as Dictionary)["new"] = false
		_save()


static func clear_all_new() -> void:
	var ch := false
	for id: String in owned_ids():
		var e: Dictionary = _e(id)
		if _b(e.get("new", false)):
			e["new"] = false
			ch = true
	if ch:
		_save()


## 2026-11-30 图鉴古卷「新卡入册」：这一枚在书里落过位没有。新得（带着「新」）、还没落过位的 = false，图鉴翻到它那页时演一次入册、落位那一下记下来（owned 里的 "in" 键）；
## 没有的 / 已经看过的（「新」消掉了）/ 落过位的 = true。老存档没有 "in" 键：只有还带着「新」的会演一次。分解光了再得到 = 新的一份，重演。
static func is_shelved(id: String) -> bool:
	var e: Variant = _e(id)
	if e == null:
		return true
	var d: Dictionary = e
	return _b(d.get("in", false)) or not _b(d.get("new", false))


static func mark_shelved(ids: Array) -> void:
	var ch := false
	for id: Variant in ids:
		var e: Variant = _e(str(id))
		if e != null and not _b((e as Dictionary).get("in", false)):
			(e as Dictionary)["in"] = true
			ch = true
	if ch:
		_save()


# ---------- 本命传承（§十四，照 Blox Fruits）----------

## 吃下：花一份（永久的不花），把 id 绑成本命传承。成功返回 ""，否则返回提示（同时记进 last_err）：
##   历练中 / 不认识 / 没得到 / 未开放 / 已是本命（BOUND_HINT）/ 没份数（NO_COPY_HINT）都拒绝；
##   已有别的本命、没带 force → 拒绝，返回「BIND_HINT「旧名」」、last_replace = true（界面弹确认「将替换当前本命『化龙』」，确认了 bind(id, true)）。
##   替换：旧的那枚能力没了（要换回来得再花它一份）；熟练 / 觉醒按传承各自保留，Defs.RESET_ON_SWAP = true 时旧的清零。
static func bind(id: String, force := false) -> String:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return _fail("请等待服务端确认")
	last_err = ""
	last_replace = false
	if Profile.in_raid():
		return _fail(LOCK_EQUIP)
	if not Defs.has(id):
		return _fail("没有这枚传承")
	if not is_owned(id):
		return _fail("尚未得到这枚传承")
	if not Defs.playable(id):
		return _fail("传承未启，暂不能吃下")
	var h := data()
	var old := str(h.get("bound", ""))
	if old == id:
		return _fail(Defs.BOUND_HINT)
	if not can_use(id):
		return _fail(Defs.NO_COPY_HINT)
	if old != "" and is_owned(old) and not force:
		last_replace = true
		return _fail("%s「%s」" % [Defs.BIND_HINT, Defs.name_of(old)])
	var e: Dictionary = _e(id)
	if not _b(e.get("perm", false)):
		e["cnt"] = int(e["cnt"]) - 1
	if Defs.RESET_ON_SWAP and old != "" and old != id and _e(old) != null:
		var o: Dictionary = _e(old)
		o["lv"] = 1
		o["xp"] = 0.0
		o["aw"] = 0
	h["bound"] = id
	h["eq"] = id
	_save()
	return ""


## 吃下要花几份：永久的 0，否则 1（界面写在按钮 / 确认框里）
static func bind_cost(id: String) -> int:
	return 0 if perm(id) else 1


## 老名字（v2「装配」）：= bind(id, false)——不会悄悄替换掉别的本命（返回「将替换当前本命…」让调用方去问）。id = "" 等于 unequip
static func equip(id: String) -> String:
	if id == "":
		return unequip()
	return bind(id, false)


## 放弃本命（能力没了，要再吃一份才回来）。只给自检 / 老调用方；界面里没有这个按钮
static func unequip() -> String:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return _fail("请等待服务端确认")
	last_err = ""
	if Profile.in_raid():
		return _fail(LOCK_EQUIP)
	var h := data()
	if str(h.get("bound", "")) != "":
		h["bound"] = ""
		h["eq"] = ""
		_save()
	return ""


# ---------- 启灵（抽卡）----------

## 一抽的分布：boosted = 天灵加持（去凡阶按比例放大）；k_hi / k_top = 这一抽是距上次天阶以上 / 神阶的第几抽（从 1 数）；
## first = 有生以来第一抽；extra_min = 调用方另加的最低品阶（十连保底）。
## 返回 {"p": [5 个百分比，和为 100], "min": 最低品阶, "why": "" / "soft" / "ten" / "hi" / "first" / "top"}
static func _dist(boosted: bool, k_hi: int, k_top: int, first: bool, extra_min: int) -> Dictionary:
	var p: Array = []
	var s := 0.0
	for t in Defs.ODDS.size():
		var w := 0.0 if (boosted and t == 0) else float(Defs.ODDS[t])
		p.append(w)
		s += w
	for t in p.size():
		p[t] = float(p[t]) * 100.0 / s
	var why := ""
	if k_top >= Defs.SOFT_TOP:
		var top0 := float(p[4])
		var top1 := minf(100.0, top0 + Defs.SOFT_STEP * float(k_top - Defs.SOFT_TOP + 1))
		if top0 < 100.0:
			var f := (100.0 - top1) / (100.0 - top0)
			for t in 4:
				p[t] = float(p[t]) * f
			p[4] = top1
		why = "soft"
	var mn := 0
	if k_top >= Defs.PITY_TOP:
		mn = 4
		why = "top"
	elif first:
		mn = Defs.FIRST_MIN_TIER
		why = "first"
	elif k_hi >= Defs.PITY_HI:
		mn = 3
		why = "hi"
	if extra_min > mn:
		mn = extra_min
		why = "ten"
	if mn > 0:
		var s2 := 0.0
		for t in p.size():
			if t < mn:
				p[t] = 0.0
			s2 += float(p[t])
		for t in p.size():
			p[t] = float(p[t]) * 100.0 / s2 if s2 > 0.0 else (100.0 if t == mn else 0.0)
	return {"p": p, "min": mn, "why": why}


static func _roll_tier(p: Array) -> int:
	var x := _r().randf() * 100.0
	var acc := 0.0
	var last := 0
	for t in p.size():
		if float(p[t]) <= 0.0:
			continue
		last = t
		acc += float(p[t])
		if x < acc:
			return t
	return last      # 浮点误差落到 100 上：给最后一个概率不为 0 的品阶


static var _eff: Dictionary = {}

## 概率公示的「综合概率」（含天阶 / 神阶保底的长期每抽概率，单抽、不加持；精确值，不是模拟）：
## 每出一次神阶计数回零，一个「神阶周期」里各阶的期望张数 / 周期期望长度（更新报酬定理）。
## 返回 {"p": [5 个百分比], "cycle": 平均几抽一个神阶}；§十四 的设定约 53.7 / 30.5 / 10.8 / 4.1 / 0.90，约 111 抽一个神阶（_tasks/inherit/econ_model.py 同一个算法）
static func effective_odds() -> Dictionary:
	if not _eff.is_empty():
		return _eff
	var f: Array = [1.0]      # 第 k 抽开始时、这个周期还没出神阶、since_hi = h 的概率
	for hh in range(1, Defs.PITY_HI):
		f.append(0.0)
	var acc_n := [0.0, 0.0, 0.0, 0.0, 0.0]
	var length := 0.0
	for k in Defs.PITY_TOP:
		var nx: Array = []
		nx.resize(Defs.PITY_HI)
		nx.fill(0.0)
		for hh in Defs.PITY_HI:
			var m := float(f[hh])
			if m <= 0.0:
				continue
			var p: Array = _dist(false, hh + 1, k + 1, false, 0)["p"]
			length += m
			for t in 5:
				acc_n[t] = float(acc_n[t]) + m * float(p[t]) / 100.0
			nx[0] = float(nx[0]) + m * float(p[3]) / 100.0
			if hh + 1 < Defs.PITY_HI:
				nx[hh + 1] = float(nx[hh + 1]) + m * (float(p[0]) + float(p[1]) + float(p[2])) / 100.0
		f = nx
	var out: Array = []
	for t in 5:
		out.append(100.0 * float(acc_n[t]) / length)
	_eff = {"p": out, "cycle": length}
	return _eff


## 自检用：不看保底、不动存档，只按基础 / 加持分布掷一次品阶
static func roll_base(boosted := false) -> int:
	return _roll_tier(_dist(boosted, 1, 1, false, 0)["p"])


## 得到一份（2026-11-27 消耗品）：份数 cnt + 1；没有 → 获得（NEW，cnt 1）；有、觉醒 < 4 → 同时觉醒下一个技能；觉醒 4/4 → 只加份数（"copy"）。
## 返回 {outcome: "new" | "awaken" | "copy", aw, cnt, spare}（spare = cnt，给还没改的老调用方）
static func _gain(id: String) -> Dictionary:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return {}
	var own: Dictionary = data()["owned"]
	var e: Variant = own.get(id)
	if not (e is Dictionary):
		own[id] = _new_entry()
		return {"outcome": "new", "aw": 0, "cnt": 1, "spare": 1}
	var d: Dictionary = e
	d["n"] = int(d["n"]) + 1
	d["cnt"] = mini(int(d["cnt"]) + 1, Defs.MAX_CNT)
	if int(d["aw"]) < 4:
		d["aw"] = int(d["aw"]) + 1
		return {"outcome": "awaken", "aw": int(d["aw"]), "cnt": int(d["cnt"]), "spare": int(d["cnt"])}
	return {"outcome": "copy", "aw": 4, "cnt": int(d["cnt"]), "spare": int(d["cnt"])}


## 定向的那一枚：本命的、能用的神阶（不看觉醒进度：份数照样有用——觉醒 / 五合一 / 分解 / 换回来吃）；没有 → ""
static func rate_up_id() -> String:
	var eq := bound_id()
	if eq != "" and Defs.tier_of(eq) == Defs.DRAW_TOP:
		return eq
	return ""


static var last_refund := 0      # 上一次 draw 退回了几个古魂（落在本来就有保底的抽上、用不上的）


## 启灵 n 次（1..10），放了 boost 个古魂（天灵加持）。材料不够 / 历练中返回 []（原因在 last_err）。
## 每项 {id, tier, outcome: "new" | "awaken" | "copy", aw, cnt（这一抽之后手里几份）, spare（= cnt，老调用方兼容）, boosted, pity: "" | "soft" | "ten" | "hi" | "first" | "top", rate_up}
## 古魂按顺序给这一批里「不加持也会出凡阶」的抽（首抽 / 天阶 / 神阶 / 十连保底那几抽本来就不出凡阶，加持了白费）；用不上的退回（last_refund）。
## 十连（n = 10）：前 9 张都没有玄阶以上时，第 10 张保底玄阶以上。神阶：定向（rate_up_id）有 RATE_UP 的概率是它。
static func draw(n: int, boost: int) -> Array:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return []
	last_err = ""
	if Profile.in_raid():
		_fail(LOCK_DRAW)
		return []
	n = clampi(n, 0, Defs.TEN)
	boost = clampi(boost, 0, n)
	if n <= 0:
		_fail("先放入材料")
		return []
	for k: String in Defs.DRAW_COST.keys():
		if mat(k) < int(Defs.DRAW_COST[k]) * n:
			_fail("%s不足" % Defs.mat_name(k))
			return []
	if mat(Defs.BOOST_MAT) < boost:
		_fail("%s不足" % Defs.mat_name(Defs.BOOST_MAT))
		return []
	var h := data()
	var ms: Dictionary = h["mats"]
	for k: String in Defs.DRAW_COST.keys():
		ms[k] = mat(k) - int(Defs.DRAW_COST[k]) * n
	ms[Defs.BOOST_MAT] = mat(Defs.BOOST_MAT) - boost
	var p: Dictionary = h["pity"]
	var out: Array = []
	var got_mid := false
	var left := boost
	for i in n:
		var ten_min := Defs.TEN_MIN_TIER if (n >= Defs.TEN and i == n - 1 and not got_mid) else 0
		var k_hi := int(p["since_hi"]) + 1
		var k_top := int(p["since_top"]) + 1
		var first := int(h["draws"]) == 0
		var d := _dist(false, k_hi, k_top, first, ten_min)
		var boosted := left > 0 and int(d["min"]) == 0
		if boosted:
			left -= 1
			d = _dist(true, k_hi, k_top, first, ten_min)
		var t := _roll_tier(d["p"])
		var pool := _ids_of_tier(t)
		var id := str(pool[_r().randi_range(0, pool.size() - 1)])
		var ru := false
		if t == Defs.DRAW_TOP:
			var want := rate_up_id()
			if want != "" and _r().randf() < Defs.RATE_UP:
				id = want
				ru = true
		var g := _gain(id)
		p["since_top"] = 0 if t >= 4 else int(p["since_top"]) + 1
		p["since_hi"] = 0 if t >= 3 else int(p["since_hi"]) + 1
		h["draws"] = int(h["draws"]) + 1
		got_mid = got_mid or t >= Defs.TEN_MIN_TIER
		out.append({"id": id, "tier": t, "outcome": g["outcome"], "aw": g["aw"], "cnt": g["cnt"], "spare": g["spare"],
				"boosted": boosted, "pity": d["why"], "rate_up": ru})
	last_refund = left
	if left > 0:
		ms[Defs.BOOST_MAT] = mat(Defs.BOOST_MAT) + left
	_save()
	return out


# ---------- 炼化 ----------

## 碎片合成：花 SYNTH_COST[t] 个**本阶**碎片（§十八：t = 目标的品阶），得指定传承一份（份数 + 1；没有 → 获得，有 → 觉醒下一个 / 觉醒满了只加份数）。
## 成功 {ok: true, id, tier, cost, outcome, aw, cnt, spare}；失败 {ok: false, err}
static func synth(id: String) -> Dictionary:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return _fd("请等待服务端确认")
	last_err = ""
	if Profile.in_raid():
		return _fd(LOCK_SYNTH)
	if not Defs.has(id):
		return _fd("没有这枚传承")
	var t := Defs.tier_of(id)
	var c := int(Defs.SYNTH_COST[t])
	if shards(t) < c:
		return _fd("%s不足（%d/%d）" % [Defs.shard_name(t), shards(t), c])
	(data()["shard_tiers"] as Array)[t] = shards(t) - c
	var g := _gain(id)
	_save()
	return {"ok": true, "id": id, "tier": t, "cost": c, "outcome": g["outcome"], "aw": g["aw"], "cnt": g["cnt"], "spare": g["spare"]}


## 融合：ids = Defs.fuse_n(t) 个 t 阶的 id（凡 5 / 灵 6 / 玄 8 / 天 20；同一个 id 可以出现几次，每次用掉它一份），必须同阶、不是神阶；
## 随机得一份高一阶的传承。份数从 cnt 里取（§十四：本命那枚也能用，能力不受影响；force 参数留给老调用方，没用了）。
## 成功 {ok: true, id, tier, from, outcome, aw, cnt, spare}；失败 {ok: false, err}
static func fuse(ids: Array, _force := false) -> Dictionary:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return _fd("请等待服务端确认")
	last_err = ""
	last_keep = false
	if Profile.in_raid():
		return _fd(LOCK_FUSE)
	if ids.is_empty():
		return _fd("需要 %d 份同阶传承" % Defs.FUSE_N)
	var need := {}
	var t := -1
	for v: Variant in ids:
		var id := str(v)
		if not Defs.has(id):
			return _fd("没有这枚传承")
		var tt := Defs.tier_of(id)
		if t < 0:
			t = tt
		elif tt != t:
			return _fd("只能融合同一品阶的传承")
		need[id] = int(need.get(id, 0)) + 1
	if t >= Defs.TIERS.size() - 1:
		return _fd("%s传承已臻极境，不能再融合" % Defs.tier_name(Defs.TIERS.size() - 1))
	if ids.size() != Defs.fuse_n(t):
		return _fd("需要 %d 份%s传承" % [Defs.fuse_n(t), Defs.tier_name(t)])
	for id: String in need.keys():
		if cnt(id) < int(need[id]):
			return _fd("%s的份数不足" % Defs.name_of(id))
	for id: String in need.keys():
		var e: Dictionary = _e(id)
		e["cnt"] = int(e["cnt"]) - int(need[id])
	var pool := _ids_of_tier(t + 1)
	var nid := str(pool[_r().randi_range(0, pool.size() - 1)])
	var g := _gain(nid)
	_save()
	return {"ok": true, "id": nid, "tier": t + 1, "from": ids.duplicate(), "outcome": g["outcome"], "aw": g["aw"], "cnt": g["cnt"], "spare": g["spare"]}


## 分解 n 份 → 本阶碎片（DUP_SHARDS[t] × n，约合成价一成；§十八 记到这一枚的品阶）。返回得到的碎片数；0 = 没分（原因在 last_err）。
## n 夹到 0..份数（§十四：本命那枚也能分，能力不受影响；force 参数留给老调用方）
static func decompose(id: String, n := 1, force := false) -> int:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return 0
	last_err = ""
	last_keep = false
	if Profile.in_raid():
		_fail(LOCK_DECOMP)
		return 0
	var e: Variant = _e(id)
	if e == null:
		_fail("尚未得到这枚传承")
		return 0
	var have := int((e as Dictionary)["cnt"])
	var room := spendable(id, force)
	var k := clampi(n, 0, room)
	if k <= 0:
		_fail("没有可分解的份数")
		return 0
	var t := Defs.tier_of(id)
	(e as Dictionary)["cnt"] = have - k
	var got := int(Defs.DUP_SHARDS[t]) * k
	(data()["shard_tiers"] as Array)[t] = mini(shards(t) + got, MAX_SHARD)
	_save()
	return got


# ---------- 结算类（局内局外都能调）----------

## 熟练经验：溢出接着升，满级为止。返回 {lv0, lv1, unlocked: [升级途中新解锁的技能下标…], milestones: [跨过的里程碑等级…], gained}
static func add_exp(id: String, v: float, do_save := true) -> Dictionary:
	var res := {"lv0": 0, "lv1": 0, "unlocked": [], "milestones": [], "gained": 0.0}
	# 局内收益待权威结算，不作本地模拟入账。
	if is_remote():
		return res
	var e: Variant = _e(id)
	if e == null:
		return res
	var d: Dictionary = e
	res["lv0"] = int(d["lv"])
	res["lv1"] = int(d["lv"])
	if is_nan(v) or v <= 0.0 or int(d["lv"]) >= Defs.MAX_LV:
		return res
	var lv0 := int(d["lv"])
	var room := float(Defs.xp_total(Defs.MAX_LV) - Defs.xp_total(lv0)) - float(d["xp"])
	var g := minf(v, room)
	if v >= room:
		d["lv"] = Defs.MAX_LV      # 够满级：直接满（免得逐级减浮点误差差一点卡在 29）
		d["xp"] = 0.0
	else:
		d["xp"] = float(d["xp"]) + g
		_settle_lv(d)
	var lv1 := int(d["lv"])
	res["lv1"] = lv1
	res["gained"] = g
	for i in 4:
		var u := unlock_lv(id, i)
		if u > lv0 and u <= lv1:
			(res["unlocked"] as Array).append(i)
	for m: int in [Defs.DUR_LV, Defs.CD_LV, Defs.PERFECT_LV]:
		if lv0 < m and m <= lv1:
			(res["milestones"] as Array).append(m)
	if do_save:
		_save()
	return res


## 材料加减（{k: n}，n 可以是负数，结果不低于 0；不认识的材料忽略）
static func add_mats(d: Dictionary, do_save := true) -> void:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return
	var ms: Dictionary = data()["mats"]
	var ch := false
	for k: Variant in d.keys():
		var key := str(k)
		if Defs.mat_name(key) == "":
			continue
		var n := _i(d[k])
		if n == 0:
			continue
		ms[key] = maxi(mat(key) + n, 0)
		ch = true
	if ch and do_save:
		_save()


## t 阶碎片加减（§十八；n 可以是负数，结果夹在 0..MAX_SHARD；t 越界忽略）
static func add_shards(t: int, n: int, do_save := true) -> void:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return
	if t < 0 or t >= Defs.TIERS.size() or n == 0:
		return
	(data()["shard_tiers"] as Array)[t] = clampi(shards(t) + n, 0, MAX_SHARD)
	if do_save:
		_save()


## 老接口（§十四 统一碎片时代）：默认记成凡阶；新代码用 add_shards(t, n)
static func add_shard(n: int, do_save := true, t := 0) -> void:
	add_shards(t, n, do_save)


## 一局结算（raid_manager._finish 在 Profile.end_raid 之前调；只存一次盘）：
##   熟练经验全收（撤离 / 身死都算）；材料 / 碎片撤离全收、身死保留一半（向下取整）。
##   exp_id = 局里用的传承（"" = 没有），mats = {k: n}，shard_n = 局里捡的碎片 [凡, 灵, 玄, 天, 神]（§十八；int = 老调用方，记成凡阶）。
##   身死：每阶各留一半（凡 / 灵 / 玄向下取整，天 / 神阶向上取整——Defs.death_keep_shard）。
## 返回 {exp: add_exp 的结果, mats: 实收的 {k: n}, shards: 实收的 [五阶], lost_mats: 丢的 {k: n}, lost_shards: 丢的 [五阶]}
static func settle(ok: bool, exp_id: String, exp_v: float, mats: Dictionary, shard_n: Variant) -> Dictionary:
	var res := {"exp": add_exp(exp_id, exp_v, false), "mats": {}, "shards": [0, 0, 0, 0, 0], "lost_mats": {}, "lost_shards": [0, 0, 0, 0, 0]}
	# 局内收益待权威结算，不作本地模拟入账。
	if is_remote():
		return res
	var keep_m := {}
	for k: Variant in mats.keys():
		if Defs.mat_name(str(k)) == "":
			continue
		var n := maxi(_i(mats[k]), 0)
		var kept := n if ok else Defs.death_keep_mat(str(k), n)
		if kept > 0:
			keep_m[str(k)] = kept
		if n - kept > 0:
			(res["lost_mats"] as Dictionary)[str(k)] = n - kept
	add_mats(keep_m, false)
	res["mats"] = keep_m
	var sn := [0, 0, 0, 0, 0]
	if shard_n is Array:
		for t in mini((shard_n as Array).size(), sn.size()):
			sn[t] = maxi(_i((shard_n as Array)[t]), 0)
	else:
		sn[0] = maxi(_i(shard_n), 0)
	for t in sn.size():
		var kept_s := int(sn[t]) if ok else Defs.death_keep_shard(t, int(sn[t]))
		add_shards(t, kept_s, false)
		(res["shards"] as Array)[t] = kept_s
		(res["lost_shards"] as Array)[t] = int(sn[t]) - kept_s
	_save()
	return res


# ---------- 自检开关（main 开机时调 apply_cmdline；不受历练锁）----------

## 直接给一份：lv / aw 只往上抬（已有的不降级）；能用的顺手设成本命（不花份数）。cnt_to >= 0 → 份数直接设成它（自检要能摆成 0 / 1 份）；
## 默认 -1 = 新得的给 1 份、已有的份数不动。返回是否认识这个 id
static func grant(id: String, lv_to := 1, aw_to := 0, equip_it := true, cnt_to := -1) -> bool:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return false
	if not Defs.has(id):
		return false
	var own: Dictionary = data()["owned"]
	if not (own.get(id) is Dictionary):
		own[id] = _new_entry()
	var e: Dictionary = own[id]
	var l := clampi(lv_to, 1, Defs.MAX_LV)
	if l > int(e["lv"]):
		e["lv"] = l
		e["xp"] = 0.0
	e["aw"] = maxi(int(e["aw"]), clampi(aw_to, 0, 4))
	if cnt_to >= 0:
		e["cnt"] = clampi(cnt_to, 0, Defs.MAX_CNT)
	if equip_it and Defs.playable(id):
		data()["bound"] = id
		data()["eq"] = id
	_save()
	return true


## 自检开关的份数（--inherit-max 给的）：化龙满级满觉醒 + 99 份
const MAX_TEST_CNT := 99
const SHARD_TEST_K := Defs.SHARD_K      # --inherit-mats=n：每阶碎片 = n × SHARD_TEST_K（§二十五 合成价 200~800 = §十八 的 ×10，所以 n 照旧按「几十个就够」写）


## --inherit-max（化龙满级满觉醒、99 份、本命）/ --inherit-grant=<id>[:lv[:aw[:cnt]]]（可以写几个；cnt 不写 = 新得 1 份、已有的不动）/
## --inherit-mats=<n>（三种材料设成 n，五阶碎片各设成 n × SHARD_TEST_K）。返回做了什么（给日志）；没有这些开关返回 ""
static func apply_cmdline(args: PackedStringArray = OS.get_cmdline_user_args()) -> String:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return ""
	var done: Array = []
	for a: String in args:
		if a == "--inherit-max":
			grant(Defs.STARTER_ID, Defs.MAX_LV, 4, true, MAX_TEST_CNT)
			done.append("max %s ×%d" % [Defs.STARTER_ID, MAX_TEST_CNT])
		elif a.begins_with("--inherit-grant="):
			var parts := a.trim_prefix("--inherit-grant=").split(":")
			var id := parts[0]
			var l := int(parts[1]) if parts.size() > 1 and parts[1].is_valid_int() else 1
			var w := int(parts[2]) if parts.size() > 2 and parts[2].is_valid_int() else 0
			var c := int(parts[3]) if parts.size() > 3 and parts[3].is_valid_int() else -1
			done.append("grant %s Lv%d aw%d ×%s %s" % [id, l, w, str(c) if c >= 0 else "-", "ok" if grant(id, l, w, true, c) else "unknown"])
		elif a.begins_with("--inherit-mats="):
			var n := maxi(int(a.trim_prefix("--inherit-mats=")) if a.trim_prefix("--inherit-mats=").is_valid_int() else 0, 0)
			var ms: Dictionary = data()["mats"]
			for m: Array in Defs.MATS:
				ms[m[0]] = n
			var st: Array = data()["shard_tiers"]
			for t in st.size():
				st[t] = clampi(n * SHARD_TEST_K, 0, MAX_SHARD)
			_save()
			done.append("mats %d" % n)
		elif a.begins_with("--inherit-draws="):
			# 2026-11-30 测试账号：材料正好够抽 n 次（每抽 DRAW_COST + 一个天灵加持 BOOST_MAT），碎片不动
			var n := maxi(int(a.trim_prefix("--inherit-draws=")) if a.trim_prefix("--inherit-draws=").is_valid_int() else 0, 0)
			var ms: Dictionary = data()["mats"]
			for m: Array in Defs.MATS:
				ms[m[0]] = n * int(Defs.DRAW_COST.get(m[0], 1 if m[0] == Defs.BOOST_MAT else 0))
			_save()
			done.append("draws %d %s" % [n, str(ms)])
	return ", ".join(done)
