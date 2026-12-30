extends RefCounted
## 上古传承：拥有 / 熟练 / 觉醒 / 本命 / 保底的读取，启灵（抽取）和绑定。全部静态。
## 房间模式读服务端确认过的本人视图（Profile.remote_inherit()），改动只走 request_remote()；
## 本地模式读写 Profile.data()["inherit"]，只给编辑器自检用，规则和服务端 inherit_rules.ts 同表。常量表在 inherit_defs.gd。
##
## 存档结构（JSON 读回来数字都是 float，data() 第一次读到时转回 int）：
##   "inherit": {
##     "v": 6,
##     "owned": {"<id>": {"n": 累计得到几份, "cnt": 手里可用的份数, "lv": 熟练等级 1..30, "xp": 这一级的经验, "aw": 已觉醒几级 0..4,
##                        "new": 新得未看, "in": 图鉴里演过入册}},
##     "bound": 本命传承的 id（"" = 没有）, "eq": 同 bound（老读者用）,
##     "pity": {"since_hi": 距上次天阶以上几抽, "since_top": 距上次神阶几抽},
##     "draws": 有生以来启灵几抽, "granted": 见面礼发过了,
##     "seen": 上次看启灵页时有多少星钻（红点：之后又攒了才亮）
##   }
## 觉醒花觉醒碎片（Profile.shards()，全部传承共用一种），每级要多少看 Defs.awaken_cost，和份数无关。星钻在 Profile.diamonds()。这两种余额都不在这一块。
## 不认识的 id（名录改名 / 新版本的存档）原样留着、所有接口都当没有。
## 启灵和绑定在 Profile.in_raid() 时拒绝；结算类（add_exp / settle）局内局外都能调（raid_manager._finish 在 Profile.end_raid 之前调）。
## 本地模式每次修改后 Profile.save()（autosave = false 时不存，只给 _tasks/inherit/sim.gd 的大批量统计用）。
## 故意不写 class_name：用 preload 引用。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Profile := preload("res://scripts/raid_profile.gd")

const V := Defs.STATE_V
const LOCK_DRAW := "先回主城再抽"
const LOCK_EQUIP := "先回主城，局里不能换本命"
const POOL_EMPTY := "有品阶暂时没有开放的传承，先不能抽"

static var autosave := true      # 自检的大批量统计时关掉（别每抽写一次盘）
static var last_err := ""        # 最近一次失败的原因（draw 不返回文本，看这个）
static var last_replace := false # 最近一次 bind 因为要替换别的本命被拒（界面问过再 bind(id, true)）
static var _rng := RandomNumberGenerator.new()
static var _seeded := false
static var _ref: Dictionary = {}     # 上次核对过的那份 inherit 字典（同一个对象就不再核对）


# ---------- 存档 ----------

static var _remote_source: WeakRef
static var _remote_notes := -1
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
	var stamp := actions.notes_stamp() if actions != null else 0
	if same_owner and revision == _remote_revision and stamp == _remote_notes:
		return _remote_view
	var prior := _remote_view if same_owner else {}
	_remote_source = weakref(actions) if actions != null else null
	_remote_revision = revision
	_remote_notes = stamp
	_remote_view = Profile.remote_inherit()
	if _remote_view.is_empty():
		# 入房未确认、退出或坏档都不能回退到本地档或触发化龙见面礼。
		_remote_view = {"v": V, "granted": false, "owned": {}, "eq": "", "bound": "", "draws": 0,
				"pity": {"since_hi": 0, "since_top": 0}}
	elif prior.get("granted", false):
		# 已读和入册只影响本会话红点，不能把旧余额或别的账号的标记写回服务端。
		_remote_view["seen"] = prior.get("seen", -1)
		for id: String in _remote_view.owned:
			var old: Dictionary = prior.owned.get(id, {})
			_remote_view.owned[id]["new"] = old.is_empty() or old.get("new", false)
			_remote_view.owned[id]["in"] = old.get("in", false)
	# 已读和入册跟账号走：服务端记过的以它为准，还没记过的老账号当作全看过。
	if not Profile.remote_notes().is_empty() and _remote_view.get("granted", false):
		var b: Variant = Profile.remote_notes()["badges"]
		_remote_view["seen"] = int(b.stars) if b is Dictionary else -1
		for id: String in _remote_view.owned:
			_remote_view.owned[id]["new"] = b is Dictionary and not (b.old as Array).has(id)
			_remote_view.owned[id]["in"] = not b is Dictionary or (b.shelf as Array).has(id)
	return _remote_view


static func request_remote(action: Dictionary) -> Dictionary:
	# 只传操作选择。回执与更新后的本人快照都装好才准许揭示，不在本机预抽或预扣。
	var actions := Profile.remote_actions()
	if actions == null or not actions.submit_inherit(action):
		# 上一笔没等到回执时，再点一次只去核对账号，不重发抽取和绑定
		if actions != null and actions.busy():
			if actions.pending_request_id().is_empty():
				actions.refresh()
			return {"ok": false, "code": "ACCOUNT_CHECKING"}
		return {"ok": false, "code": "NOT_READY"}
	var result: Dictionary = await actions.inherit_finished
	if result.get("ok", false):
		last_err = ""
	return result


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
		if not Profile.remote_notes().is_empty() and _remote_view.get("granted", false):
			var own: Dictionary = _remote_view.owned
			Profile.remote_note("badge", {"stars": int(_remote_view.get("seen", -1)),
					"old": own.keys().filter(func(i: String) -> bool: return not own[i].get("new", false)),
					"shelf": own.keys().filter(func(i: String) -> bool: return own[i].get("in", false))})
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
	if not (h.get("pity") is Dictionary):
		h["pity"] = {}
	var p: Dictionary = h["pity"]
	p["since_hi"] = clampi(_i(p.get("since_hi", 0)), 0, Defs.PITY_HI - 1)      # §十四 保底拉长：老存档的计数接着数
	p["since_top"] = clampi(_i(p.get("since_top", 0)), 0, Defs.PITY_TOP - 1)
	h["draws"] = maxi(_i(h.get("draws", 0)), 0)
	h["granted"] = _b(h.get("granted", false))
	h["seen"] = _i(h.get("seen", -1), -1)


static func _fix_entry(e: Dictionary) -> void:
	e["cnt"] = clampi(_i(e.get("cnt", 1), 1), 0, Defs.MAX_CNT)
	e["n"] = maxi(maxi(_i(e.get("n", 1), 1), 1), int(e["cnt"]))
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


static func _new_entry() -> Dictionary:
	return {"n": 1, "cnt": 1, "lv": 1, "xp": 0.0, "aw": 0, "new": true}


## 见面礼：化龙（Lv1、觉醒 0/4）直接是本命传承，没有备份。只发一次（granted）
static func _grant_starter(h: Dictionary) -> void:
	var own: Dictionary = h["owned"]
	if not own.has(Defs.STARTER_ID):
		own[Defs.STARTER_ID] = _new_entry()
		(own[Defs.STARTER_ID] as Dictionary)["cnt"] = 0
	if str(h.get("bound", "")) == "":
		h["bound"] = Defs.STARTER_ID
		h["eq"] = Defs.STARTER_ID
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


static func _r() -> RandomNumberGenerator:
	if not _seeded:
		_rng.randomize()
		_seeded = true
	return _rng


## 自检用：固定随机数（之后 draw 的结果可复现）
static func seed_rng(s: int) -> void:
	_rng.seed = s
	_seeded = true


# ---------- 读 ----------

## 拥有的那份（拷贝）：{n, cnt, lv, xp, aw, new}；没有 / 不认识 → {}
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


# ---------- 份数和觉醒 ----------

## 手里有几份可用（没有 / 不认识 → 0）
static func cnt(id: String) -> int:
	var e: Variant = _e(id)
	return int((e as Dictionary)["cnt"]) if e != null else 0


## 有没有份数可花在绑定上
static func can_use(id: String) -> bool:
	return cnt(id) > 0


## 觉醒进度：[觉醒级, 手里有几个觉醒碎片, 这一级要几个]。觉醒满了后两项都是 0。
## 碎片是全部传承共用的，第二项会比第三项大。够了也不会自己升，要玩家点一下（awaken）
static func awaken_progress(id: String) -> Array:
	var at := aw(id)
	var need := Defs.awaken_cost(id, at)
	return [at, Profile.shards() if need > 0 else 0, need]


## 现在能不能点觉醒
static func can_awaken(id: String) -> bool:
	var p := awaken_progress(id)
	return is_owned(id) and int(p[2]) > 0 and int(p[1]) >= int(p[2])


## 喂 n 份能升到哪：{n 实际用得上几份, xp 换多少, lv, frac 这一级的进度}。只读，界面预览用，规则和服务端同一条
static func train_preview(id: String, n: int) -> Dictionary:
	var e: Variant = _e(id)
	if e == null:
		return {"n": 0, "xp": 0, "lv": 0, "frac": 0.0}
	var d: Dictionary = (e as Dictionary).duplicate()
	var per := int(Defs.COPY_XP[clampi(Defs.tier_of(id), 0, Defs.APEX_TIER)])
	var used := mini(mini(n, int(d["cnt"])), ceili((float(Defs.xp_total(Defs.MAX_LV)) - float(Defs.xp_total(int(d["lv"]))) - float(d["xp"])) / float(per)))
	used = maxi(used, 0)
	d["xp"] = float(d["xp"]) + float(per * used)
	_settle_lv(d)
	return {"n": used, "xp": per * used, "lv": int(d["lv"]), "frac": 1.0 if int(d["lv"]) >= Defs.MAX_LV else float(d["xp"]) / float(Defs.xp_need(int(d["lv"])))}


## 最多用得上几份
static func train_max(id: String) -> int:
	return int(train_preview(id, cnt(id))["n"])


## 单机：把多余的份数喂给自己换熟练度。返回 "" 或原因码（文字在 economy/trade.gd）。联机走 inherit/train
static func train(id: String, n: int) -> String:
	if is_remote() or Profile.in_raid():
		return "IN_RAID"
	var e: Variant = _e(id)
	if e == null:
		return "INHERIT_NOT_OWNED"
	if lv(id) >= Defs.MAX_LV:
		return "INHERIT_MAX"
	if n < 1 or cnt(id) < n:
		return "INSUFFICIENT_COPIES"
	var p := train_preview(id, n)
	var d: Dictionary = e
	d["cnt"] = int(d["cnt"]) - int(p["n"])
	d["xp"] = float(d["xp"]) + float(p["xp"])
	_settle_lv(d)
	_save()
	return ""


## 单机：花觉醒碎片升一级，不花份数。联机走 inherit/awaken
static func awaken(id: String) -> String:
	if is_remote() or Profile.in_raid():
		return "IN_RAID"
	if not is_owned(id):
		return "INHERIT_NOT_OWNED"
	var cost := Defs.awaken_cost(id, aw(id))
	if cost == 0:
		return "AWAKEN_MAX"
	if Profile.shards() < cost:
		return "INSUFFICIENT_SHARDS"
	Profile.data()["shards"] = Profile.shards() - cost
	(_e(id) as Dictionary)["aw"] = aw(id) + 1
	_save()
	return ""


## 本命传承（§十四：已拥有且能用；否则 ""）。果键 / 化龙用它
static func bound_id() -> String:
	var id := bound_id_raw()
	return id if id != "" and is_owned(id) and Defs.playable(id) else ""


## 存档里记的本命（不管能不能用；界面「本命」标记用）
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


## 星钻够几抽（上限 10）
static func draw_max() -> int:
	return clampi(Profile.diamonds() / Defs.PULL_PRICE, 0, Defs.TEN)


## 抽 n 次还差几星钻（够 = 0）
static func draw_short(n: int) -> int:
	return maxi(n * Defs.PULL_PRICE - Profile.diamonds(), 0)


static func pity() -> Dictionary:
	var h := _read()
	var p: Dictionary = h["pity"]
	var sh := int(p["since_hi"])
	var st := int(p["since_top"])
	return {"since_hi": sh, "since_top": st, "draws": int(h["draws"]),
			"hi_left": Defs.PITY_HI - sh, "top_left": Defs.PITY_TOP - st,
			"first": int(h["draws"]) == 0, "soft": st + 1 >= Defs.SOFT_TOP}


## 下一抽各品阶的概率（%，和为 100），含保底（软保底加成 / 硬保底强制 / 新手首抽）；不含十连保底（要看那一批前面出了什么）
static func odds_now() -> Array:
	var p := pity()
	return _dist(int(p["since_hi"]) + 1, int(p["since_top"]) + 1, bool(p["first"]), 0)["p"]


## 有新得未看的，或上次进启灵页以后又攒了星钻、够启灵（主城圆钮小红点）。
## 只看「够不够启灵」的话，攒着不抽的人红点就一直亮着、等于没有
static func has_news() -> bool:
	return any_new() or draw_news()


## 启灵红点：够启灵，而且比上次看启灵页时多了星钻（没看过 = 算新的）
static func draw_news() -> bool:
	return draw_max() > 0 and Profile.diamonds() > int(_read().get("seen", -1))


## 看过启灵页了：记下现在的星钻数（之后又攒了才再亮红点）
static func mark_seen() -> void:
	var h := _read()
	if int(h.get("seen", -1)) == Profile.diamonds():
		return
	h["seen"] = Profile.diamonds()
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
## 没有的 / 已经看过的（「新」消掉了）/ 落过位的 = true。老存档没有 "in" 键：只有还带着「新」的会演一次。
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

## 绑定：花一份，把 id 变成本命传承。成功返回 ""，否则返回提示（同时记进 last_err）：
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
		return _fail("这枚传承暂未开放")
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
	e["cnt"] = int(e["cnt"]) - 1
	if Defs.RESET_ON_SWAP and old != "" and old != id and _e(old) != null:
		var o: Dictionary = _e(old)
		o["lv"] = 1
		o["xp"] = 0.0
		o["n"] = 1
		o["aw"] = 0
	h["bound"] = id
	h["eq"] = id
	_save()
	return ""


## 换本命前的提醒：图鉴、养成、备战页和行囊都用这一句。old_id = 现在的本命，new_id = 要换上的；没有旧的要替换时返回 ""
static func replace_warning(old_id: String, new_id: String) -> String:
	if old_id == "" or old_id == new_id or not Defs.has(old_id):
		return ""
	var left := cnt(old_id)
	if left <= 0:
		return "%s一份多的都没有，换下来想再带，得重新去弄" % Defs.name_of(old_id)
	return "%s剩余 %d 份，换回来要再用 1 份" % [Defs.name_of(old_id), left]


## 老名字（v2「装配」）：= bind(id, false)——不会悄悄替换掉别的本命（返回「将替换当前本命…」让调用方去问）。id = "" 等于 unequip
static func equip(id: String) -> String:
	if id == "":
		return unequip()
	return bind(id, false)


## 放弃本命（能力没了，要再花一份才回来）。只给自检 / 老调用方；界面里没有这个按钮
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

## 一抽的分布：k_hi / k_top = 这一抽是距上次天阶以上 / 神阶的第几抽（从 1 数）；
## first = 有生以来第一抽；extra_min = 调用方另加的最低品阶（十连保底）。
## 返回 {"p": [5 个百分比，和为 100], "min": 最低品阶, "why": "" / "soft" / "ten" / "hi" / "first" / "top"}
static func _dist(k_hi: int, k_top: int, first: bool, extra_min: int) -> Dictionary:
	var p: Array = []
	var s := 0.0
	for w: float in Defs.ODDS:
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

## 概率公示的「综合概率」（含天阶 / 神阶保底的长期每抽概率，单抽；精确值，不是模拟）：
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
			var p: Array = _dist(hh + 1, k + 1, false, 0)["p"]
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


## 自检用：不看保底、不动存档，只按基础概率掷一次品阶
static func roll_base() -> int:
	return _roll_tier(_dist(1, 1, false, 0)["p"])


## 得到一份：可用份数 + 1，累计 + 1。
## 返回 {outcome: "new" | "copy", aw, cnt}。多出来的份数用来绑定和喂熟练，不推觉醒
static func _gain(id: String) -> Dictionary:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return {}
	var own: Dictionary = data()["owned"]
	var e: Variant = own.get(id)
	var outcome := "new"
	if e is Dictionary:
		var d: Dictionary = e
		d["n"] = int(d["n"]) + 1
		d["cnt"] = mini(int(d["cnt"]) + 1, Defs.MAX_CNT)
		outcome = "copy"
	else:
		own[id] = _new_entry()
	return {"outcome": outcome, "aw": aw(id), "cnt": cnt(id)}


## 定向的那一枚：本命是神阶，而且已开放的神阶不止一枚；没有 → ""
static func rate_up_id() -> String:
	var id := bound_id()
	return id if id != "" and Defs.tier_of(id) == Defs.DRAW_TOP and Defs.released_ids(Defs.DRAW_TOP).size() > 1 else ""


## 能不能抽：每个可能出的品阶都得有已开放的传承，不然扣费前就拒绝
static func pool_ready() -> bool:
	for t in Defs.ODDS.size():
		if float(Defs.ODDS[t]) > 0.0 and Defs.released_ids(t).is_empty():
			return false
	return true


## 启灵 n 次（1 或 10）。星钻不够 / 历练中 / 有品阶没开放时不扣费，返回 []（原因在 last_err）。只给本地自检；房间模式走 request_remote。
## 每项 {id, tier, outcome, aw, cnt, have, need, pity: "" | "soft" | "ten" | "hi" | "first" | "top", rate_up}，和服务端回执同形。
## 十连：前 9 张都没有玄阶以上时，第 10 张保底玄阶以上。神阶：定向（rate_up_id）有 RATE_UP 的概率是它。
static func draw(n: int) -> Array:
	# 远端账本只接收服务端确认，旧同步接口不能重复结算。
	if is_remote():
		return []
	last_err = ""
	if Profile.in_raid():
		_fail(LOCK_DRAW)
		return []
	if n != 1 and n != Defs.TEN:
		_fail("只能抽一次或十次")
		return []
	if draw_short(n) > 0:
		_fail("还差 %d 星钻" % draw_short(n))
		return []
	if not pool_ready():
		_fail(POOL_EMPTY)
		return []
	Profile.data()["diamonds"] = Profile.diamonds() - n * Defs.PULL_PRICE
	var h := data()
	var p: Dictionary = h["pity"]
	var out: Array = []
	var got_mid := false
	for i in n:
		var ten_min := Defs.TEN_MIN_TIER if (n >= Defs.TEN and i == n - 1 and not got_mid) else 0
		var d := _dist(int(p["since_hi"]) + 1, int(p["since_top"]) + 1, int(h["draws"]) == 0, ten_min)
		var t := _roll_tier(d["p"])
		var pool := Defs.released_ids(t)
		var id := str(pool[_r().randi_range(0, pool.size() - 1)])
		var ru := false
		if t == Defs.DRAW_TOP:
			var want := rate_up_id()
			if want != "" and _r().randf() < Defs.RATE_UP:
				id = want
				ru = true
		var item := {"id": id, "tier": t, "pity": d["why"], "rate_up": ru}
		item.merge(_gain(id))
		p["since_top"] = 0 if t >= 4 else int(p["since_top"]) + 1
		p["since_hi"] = 0 if t >= 3 else int(p["since_hi"]) + 1
		h["draws"] = int(h["draws"]) + 1
		got_mid = got_mid or t >= Defs.TEN_MIN_TIER
		out.append(item)
	_save()
	return out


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


## 一局结算（raid_manager._finish 在 Profile.end_raid 之前调；只存一次盘）：熟练经验全收，撤离 / 身死都算。
## exp_id = 局里用的传承（"" = 没有）。返回 {exp: add_exp 的结果}
static func settle(exp_id: String, exp_v: float) -> Dictionary:
	var res := {"exp": add_exp(exp_id, exp_v, false)}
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
	if cnt_to >= 0:
		e["cnt"] = clampi(cnt_to, 0, Defs.MAX_CNT)
	e["n"] = maxi(int(e["n"]), int(e["cnt"]))
	e["aw"] = maxi(int(e["aw"]), clampi(aw_to, 0, 4))
	if equip_it and Defs.playable(id):
		data()["bound"] = id
		data()["eq"] = id
	_save()
	return true


## 自检开关的份数（--inherit-max 给的）：化龙满级满觉醒 + 99 份
const MAX_TEST_CNT := 99


## --inherit-max（化龙满级满觉醒、99 份、本命）/ --inherit-grant=<id>[:lv[:aw[:cnt]]]（可以写几个；cnt 不写 = 新得 1 份、已有的不动）/
## --inherit-mats=<n>（星钻设成 n）/ --inherit-shards=<n>（觉醒碎片设成 n）/ --inherit-draws=<n>（星钻正好够抽 n 次）。返回做了什么（给日志）；没有这些开关返回 ""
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
			Profile.data()["diamonds"] = n
			_save()
			done.append("diamonds %d" % n)
		elif a.begins_with("--inherit-shards="):
			var n := maxi(a.trim_prefix("--inherit-shards=").to_int(), 0)
			Profile.data()["shards"] = n
			_save()
			done.append("shards %d" % n)
		elif a.begins_with("--inherit-draws="):
			var n := maxi(int(a.trim_prefix("--inherit-draws=")) if a.trim_prefix("--inherit-draws=").is_valid_int() else 0, 0)
			Profile.data()["diamonds"] = n * Defs.PULL_PRICE
			_save()
			done.append("draws %d" % n)
	return ", ".join(done)
