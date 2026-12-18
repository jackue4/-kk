extends RefCounted
## 按等级开放（2026-12-02，设计 _tasks/unlock/DESIGN.md）。用户原话：「将现在的一些功能，技能随着等级开放……让玩家每次升级都有新体验，
## 一步一步学习游戏中的内容」「注意手机端上的交互，跟教学说明」；拍板：炼气 / 筑基也是空战但只能低空（B 方案）、传承「抽得到、境界够才能用」、
## 新号给化龙试用一次当钩子、主城没开的按钮藏起来。
##
## 等级 = 存档里的总等级 lv（progression.gd：2026-12-10 LV-90 起每个段位 10 级，觉醒者 1~10、掌控者 11~20、共鸣者 21~30、超限者 31~40、领域者 41~50……）。
## 2026-12-10 LV-90：表里的 lv 从老的 3 级一境换过来（老 1/2/3/4/5/6/7/8/9/10/13 → 1/4/7/11/14/17/21/24/27/31/41），开放顺序不变
## 只认存档（Profile），不认 player.realm_idx：大厅 GM 换境界、自检改的是运行时境界，开放进度跟着修为走。
##
## 存档 data()["unlock"] = {"seen": 已经播过开放演出的最高 lv, "used": [第一次用过的 id], "trial": 化龙试用用掉了没, "shown": {id: 提示累计显示秒数}}
##   新号 seen = 0：第一次回到主城时播「初入仙途」（Lv1 的几样）；老存档（没有这个键、已经玩过）一律当成全看过，不刷屏。
##
## 自检 / 演示：命令行带任何 -- 参数（Profile.test_mode）时默认全开，老自检不受影响；
##   --unlock-test 照常门控（用测试存档）并跑自检；--new-player 只照常门控（全新测试存档、不碰正式存档，给人试新手流程）；
##   --unlock-lv=N 把等级当成 N（截图用）。
## 2026-12-17 技能二 / 三 / 四改成按武器等级开放（weapon_xp/wx_skill.gd：手里那把 Lv5 / Lv10 / Lv15），表里标 wpn：
##   不进按玩家等级的开放演出（between / at / next_lv 跳过），has / skill_open 问 wx_skill，第一次用的引导等那把武器到级了才出。
## 故意不写 class_name：用 preload 引用（const Unl := preload("res://scripts/unlocks.gd")）。

const Profile := preload("res://scripts/raid_profile.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")

## 开放表（按 lv 排）。字段：
##   id | lv | kind：skill 英雄技能 / weapon 兵器（2026-12-03）/ move 操作 / system 主城入口或玩法 / place 去处 / info 只在演出里说一句
##   title 演出里的大字 | desc 一行说明（手机上一行放得下）| glyph 圆片上的字（技能用英雄触屏键的字，见 glyph_of）
##   btn 触屏上对应的按钮 id（touch_controls.gd 的 BUTTONS；第一次用的引导圈它）| key 桌面键位
##   tip 第一次用的引导（手机）| tip_pc（桌面）；没有 tip 的不做引导
const LIST := [
	{"id": "skill1", "lv": 1, "kind": "skill", "slot": 0, "title": "技能一", "desc": "空战里放出本命神通", "btn": "shot", "key": "E",
	 "tip": "点这里放技能", "tip_pc": "按 E 放技能"},
	{"id": "dash", "lv": 1, "kind": "move", "title": "闪身", "glyph": "闪", "desc": "瞬间挪开，躲掉来招", "btn": "dash", "key": "Shift",
	 "tip": "被围住时点「闪」挪开", "tip_pc": "按 Shift 闪身"},
	{"id": "fly", "lv": 1, "kind": "move", "title": "御剑", "glyph": "飞", "desc": "低空飞行，升限 25 米；往天上飞能找到星球", "btn": "move", "key": "F"},
	{"id": "guard", "lv": 4, "kind": "move", "title": "护体", "glyph": "御", "desc": "按住挡下攻击；挨打时点一下挣脱", "btn": "guard", "key": "K / 右键",
	 "tip": "按住「御」挡下攻击", "tip_pc": "按住 K（右键）护体"},
	{"id": "shenshi", "lv": 4, "kind": "move", "title": "神识", "glyph": "识", "desc": "点小地图一扫，找出宝箱和藏着的敌人", "key": "C",
	 "tip": "点左上的小地图：神识一扫", "tip_pc": "按 C 神识一扫"},
	{"id": "inherit", "lv": 7, "kind": "system", "title": "上古传承", "glyph": "果", "desc": "启灵抽传承、图鉴收藏；凡阶传承可以吃下变身", "btn": "fruit", "key": "X",
	 "tip": "点「果」吃下传承变身", "tip_pc": "按 X 吃下传承"},
	{"id": "skill2", "lv": 1, "wpn": true, "kind": "skill", "slot": 1, "title": "技能二", "desc": "两招接起来打连段", "btn": "art", "key": "Z",
	 "tip": "新技能：点这里", "tip_pc": "按 Z 放第二个技能"},
	{"id": "fly2", "lv": 11, "kind": "info", "title": "御器御风", "glyph": "飞", "desc": "升限升到 80 米，飞得更快"},
	{"id": "farm", "lv": 11, "kind": "system", "title": "灵田", "glyph": "田", "desc": "主城东边的牌坊门：种异植灵果，收了去坊市卖灵石"},
	{"id": "tier1", "lv": 11, "kind": "info", "title": "灵阶传承", "glyph": "灵", "desc": "灵阶传承可以用了"},
	{"id": "charge", "lv": 14, "kind": "move", "title": "蓄力重击", "glyph": "攻", "desc": "按住「攻」蓄力，松手打出破防重击", "btn": "attack", "key": "按住 J",
	 "tip": "按住「攻」不放：蓄力重击", "tip_pc": "按住 J（左键）蓄力重击"},
	{"id": "shop", "lv": 14, "kind": "system", "title": "坊市", "glyph": "市", "desc": "卖掉战利品换灵石，买灵种和丹药"},
	# 2026-12-03 一个主角 + 三把武器：拳一开始就有；剑 / 法诀按等级开放，开了第二把「换」才露出来
	{"id": "w_sword", "lv": 14, "kind": "weapon", "title": "剑", "glyph": "剑", "desc": "新兵器：点「换」切成剑，长按挑兵器", "btn": "weapon", "key": "2",
	 "tip": "点「换」切成剑", "tip_pc": "按 2 换剑（1 拳）"},
	{"id": "fajue", "lv": 17, "kind": "weapon", "title": "法诀", "glyph": "诀", "desc": "新兵器：主城「法诀」排诀链，拿着法诀点「攻」连放", "btn": "weapon", "key": "3",
	 "tip": "点「换」切成法诀，「攻」放法诀", "tip_pc": "按 3 换法诀，J 放法诀"},
	{"id": "skill3", "lv": 1, "wpn": true, "kind": "skill", "slot": 2, "title": "技能三", "desc": "", "btn": "summon", "key": "Q",
	 "tip": "新技能：点这里", "tip_pc": "按 Q 放第三个技能"},
	{"id": "skill4", "lv": 1, "wpn": true, "kind": "skill", "slot": 3, "title": "技能四", "desc": "", "btn": "ult", "key": "R",
	 "tip": "新技能：点这里", "tip_pc": "按 R 放第四个技能"},
	{"id": "clash", "lv": 21, "kind": "move", "title": "飞剑对波", "glyph": "波", "desc": "对手万剑齐发时接住它，连点「攻」压回去"},
	{"id": "dun", "lv": 21, "kind": "info", "title": "遁光", "glyph": "遁", "desc": "不再受升限，遁速翻倍"},
	{"id": "tier2", "lv": 21, "kind": "info", "title": "玄阶传承", "glyph": "玄", "desc": "玄阶传承可以用了"},
	{"id": "arena", "lv": 24, "kind": "system", "title": "擂台", "glyph": "擂", "desc": "主城擂台站上去自动匹配，1v1 切磋"},
	{"id": "vanish", "lv": 27, "kind": "move", "title": "瞬身", "glyph": "瞬", "desc": "对手出招的一瞬点「御」，闪到它身后", "btn": "guard", "key": "K",
	 "tip": "按钮亮金圈时点：瞬身", "tip_pc": "对手出招一瞬按 K：瞬身"},
	{"id": "awaken", "lv": 31, "kind": "move", "title": "觉醒", "glyph": "觉", "desc": "打出觉醒槽，满了点「觉」：四招全换", "btn": "awk", "key": "V",
	 "tip": "觉醒满了：点「觉」", "tip_pc": "觉醒满了：按 V"},
	{"id": "tier3", "lv": 31, "kind": "info", "title": "天阶传承", "glyph": "天", "desc": "天阶传承可以用了（金刚佛掌）"},
	# 2026-12-10 关卡只留涩谷 / 旧金山 / 试剑台 / 教学场：沙海古墟（老 lv 7）、天工秘所（老 lv 10）两张去处卡跟着星球一起摘掉
	{"id": "test", "lv": 41, "kind": "place", "title": "试剑台", "glyph": "剑", "desc": "试剑台星球放行"},
	{"id": "tier4", "lv": 41, "kind": "info", "title": "神阶传承", "glyph": "神", "desc": "神阶传承可以用了（化龙）"},
]

## 主城右上角入口 → 开放项（没在这里的入口一开始就有：英雄 / 备战 / 境界）
const DOCK := {"传承": "inherit", "启灵": "inherit", "图鉴": "inherit", "坊市": "shop", "法诀": "fajue"}
## 传承品阶 → 开放项（凡阶跟着「上古传承」一起开）
const TIER_ID := ["inherit", "tier1", "tier2", "tier3", "tier4"]
## 化龙试用：新号在开放上古传承之前可以吃一次本命化龙
const TRIAL_ID := "hualong"
## 一条引导最多显示这么久（累计秒数），过了就不再提（别一直挂着）
const TIP_MAX := 45.0

const NUM := ["一", "二", "三"]


# ---------- 等级 ----------

static var _force_lv := -2      # -2 = 还没看过命令行；-1 = 没强制；>= 0 = 强制的等级（9999 = 全开）


static func _forced() -> int:
	# 联机等级只认本人权威档，离线演示参数不能开放正式玩法。
	if Profile.is_remote():
		return -1
	if _force_lv == -2:
		_force_lv = -1
		var args := OS.get_cmdline_user_args()
		for a: String in args:
			if a.begins_with("--unlock-lv="):
				_force_lv = maxi(int(a.get_slice("=", 1)), 1)
		if _force_lv < 0 and Profile.test_mode() and not args.has("--unlock-test") and not args.has("--new-player"):
			_force_lv = 9999
	return _force_lv


## 自检用：换强制等级（-1 = 跟存档）
static func force(lv_v: int) -> void:
	_force_lv = lv_v


## 现在的等级（存档里的总等级）
static func lv() -> int:
	var f := _forced()
	if f >= 0:
		return f
	var r := Profile.realm()
	return int(Profile.cult(r)[0])


static func entry(id: String) -> Dictionary:
	for e: Dictionary in LIST:
		if str(e["id"]) == id:
			return e
	return {}


## 这一项要到多少级（表里没有 = 1，一开始就有）
static func lv_of(id: String) -> int:
	var e := entry(id)
	return int(e.get("lv", 1)) if not e.is_empty() else 1


static func has(id: String) -> bool:
	# JC-069：无参网页也是普通玩家，传承品阶与服务端使用同一等级门槛。
	var e := entry(id)
	if _wpn(e):
		return skill_open(int(e.get("slot", 0)))      # 2026-12-17 技能二三四看武器等级
	return lv() >= lv_of(id)


## 2026-12-17 按武器等级开放的项（技能二 / 三 / 四）：不跟玩家等级走
static func _wpn(e: Dictionary) -> bool:
	return bool(e.get("wpn", false))


## weapon_xp/wx_skill.gd（它 preload 这个文件：这边运行时 load，免得成环）
static func _wx() -> GDScript:
	return load("res://scripts/weapon_xp/wx_skill.gd")


## 技能按哪把武器的等级算：手里那把；拿着法诀时底下是拳那套四招，按拳算
static func _skill_weapon() -> String:
	return HeroDefs.weapon_of_hero(Profile.hero())


## 「觉醒者 4 级」「共鸣者 1 级」：段位 + 段内第几级（2026-12-10 LV-90：原来是「炼气三层」）
static func lv_name(l: int) -> String:
	var r := clampi(int(floorf(float(l - 1) / 10.0)), 0, Realm.LIST.size() - 1)
	var nm := str(Realm.LIST[r]["name"])
	return "%s %d 级" % [nm, clampi(l - r * 10, 1, 10)]


## 「筑基二层开放」
static func lock_text(id: String) -> String:
	var e := entry(id)
	if _wpn(e):
		return str(_wx().lock_text(_skill_weapon(), int(e.get("slot", 0))))
	return "%s开放" % lv_name(lv_of(id))


## 这一级开放的东西
static func at(l: int) -> Array:
	var out: Array = []
	for e: Dictionary in LIST:
		if int(e["lv"]) == l and not _wpn(e):
			out.append(e)
	return out


## lv 在 (a, b] 之间开放的
static func between(a: int, b: int) -> Array:
	var out: Array = []
	for e: Dictionary in LIST:
		var l := int(e["lv"])
		if l > a and l <= b and not _wpn(e):
			out.append(e)
	return out


## 下一个有东西开放的等级（没有了返回 -1）
static func next_lv(from := -1) -> int:
	var l := lv() if from < 0 else from
	var best := -1
	for e: Dictionary in LIST:
		var x := int(e["lv"])
		if x > l and (best < 0 or x < best) and not _wpn(e):
			best = x
	return best


# ---------- 英雄技能 ----------

static func skill_id(slot: int) -> String:
	return "skill%d" % (slot + 1)


## 2026-12-17 起看手里那把武器的等级（wx_skill.gd：E Lv1 / Z Lv5 / Q Lv10 / R Lv15）；全开（教学 / 自检）时都开
static func skill_open(slot: int) -> bool:
	return bool(_wx().slot_open(_skill_weapon(), slot))


## 演出 / 引导里写的名字：技能写英雄那一招的名字
static func title_of(e: Dictionary, hero_id := "") -> String:
	if str(e.get("kind", "")) == "skill":
		var hid := hero_id if hero_id != "" else Profile.hero()
		var nm := str(HeroDefs.skill(hid, int(e.get("slot", 0))).get("name", ""))
		if nm != "":
			return "%s · %s" % [str(e["title"]), nm]
	return str(e["title"])


static func desc_of(e: Dictionary, hero_id := "") -> String:
	if str(e.get("kind", "")) == "skill":
		var hid := hero_id if hero_id != "" else Profile.hero()
		var d := str(HeroDefs.skill(hid, int(e.get("slot", 0))).get("desc", ""))
		if d != "":
			return d.split("\n")[0]
	return str(e.get("desc", ""))


static func glyph_of(e: Dictionary, hero_id := "") -> String:
	if str(e.get("kind", "")) == "skill":
		var hid := hero_id if hero_id != "" else Profile.hero()
		var t: Array = HeroDefs.def_of(hid).get("touch", [])
		var i := int(e.get("slot", 0))
		if i < t.size():
			return str(t[i])
	return str(e.get("glyph", "?"))


# ---------- 传承品阶 ----------

## 品阶 t（0 凡 … 4 神）的传承现在能不能用
static func tier_open(t: int) -> bool:
	return has(str(TIER_ID[clampi(t, 0, TIER_ID.size() - 1)]))


static func tier_lock_text(t: int) -> String:
	return lock_text(str(TIER_ID[clampi(t, 0, TIER_ID.size() - 1)]))


# ---------- 存档 ----------

static func _st() -> Dictionary:
	if Profile.is_remote():
		# 旧提示页仍读相同显示字段。已读与试用来自两份确认通道。
		var prefs := Profile.remote_tutorial_settings()
		var muted: Array = prefs.get("mutedTips", [])
		var actions := Profile.remote_actions()
		var shown := {"trial": TIP_MAX if muted.has("trial") else (minf(actions.tutorial_tip_seconds("trial"), TIP_MAX - 0.001) if actions != null else 0.0)}
		return {"seen": prefs.get("readLevel", 0), "used": muted, "trial": Profile.remote_tutorial().get("trial", true), "shown": shown}
	var d: Dictionary = Profile.data()
	var u: Variant = d.get("unlock")
	if not (u is Dictionary):
		# 第一次读到：新号（没打过、还在炼气一层）从头播；老存档当成全看过、全用过
		var st: Dictionary = Profile.stats()
		var fresh := int(st.get("raids", 0)) == 0 and int(d.get("lv", 1)) <= 1 and int(d.get("realm", 0)) == 0
		var cur := int(Profile.cult(Profile.realm())[0])
		u = {"seen": 0 if fresh else cur, "used": [], "trial": not fresh, "shown": {}}
		if not fresh:
			for e: Dictionary in LIST:
				if int(e["lv"]) <= cur:
					(u["used"] as Array).append(str(e["id"]))
		d["unlock"] = u
	var ud: Dictionary = u
	if not (ud.get("used") is Array):
		ud["used"] = []
	if not (ud.get("shown") is Dictionary):
		ud["shown"] = {}
	return ud


## 还没播过开放演出的东西（新号第一次是 Lv1 那几样）
static func pending() -> Array:
	if (Profile.is_remote() and Profile.remote_tutorial_settings().is_empty()) or _forced() >= 9999:
		return []
	return between(int(_st().get("seen", 0)), lv())


static func pending_lv() -> int:
	return lv() if not pending().is_empty() else -1


## 演出播完：记到现在这一级
static func ack() -> void:
	if Profile.is_remote():
		var actions := Profile.remote_actions()
		if actions != null:
			actions.tutorial_action({"op": "seen", "level": lv()})
		return
	var u := _st()
	u["seen"] = maxi(int(u.get("seen", 0)), lv())
	Profile.save()


## 第一次用过（引导不再出现）
static func mark_used(id: String) -> void:
	if _forced() >= 9999:
		return
	if Profile.is_remote():
		var actions := Profile.remote_actions()
		if actions != null and not used(id):
			actions.tutorial_action({"op": "mute", "id": id})
		return
	var u := _st()
	var used: Array = u["used"]
	if not used.has(id):
		used.append(id)
		Profile.save()


static func used(id: String) -> bool:
	return (_st()["used"] as Array).has(id)


## 现在该提示的那一条（开放了、没用过、没提示够；按开放顺序）。只返回有 tip 的；filter(e) 返回 false 的跳过（按钮不在屏幕上之类）
static func tip_now(filter := Callable()) -> Dictionary:
	if (Profile.is_remote() and Profile.remote_tutorial_settings().is_empty()) or _forced() >= 9999:
		return {}
	var u := _st()
	var shown: Dictionary = u["shown"]
	var l := lv()
	for e: Dictionary in LIST:
		var id := str(e["id"])
		if not e.has("tip") or (u["used"] as Array).has(id):
			continue
		if (not has(id)) if _wpn(e) else int(e["lv"]) > l:
			continue      # 技能二三四：手里那把武器到级了才提示
		if float(shown.get(id, 0.0)) >= TIP_MAX:
			continue
		if filter.is_valid() and not bool(filter.call(e)):
			continue
		return e
	return {}


## 提示显示了 dt 秒（累计到 TIP_MAX 就退休；不每帧存盘，用完 / 退休时存）
static func tip_tick(id: String, dt: float) -> void:
	if Profile.is_remote():
		var actions := Profile.remote_actions()
		if actions != null:
			actions.tutorial_tip_elapsed(id, dt, TIP_MAX)
		return
	var shown: Dictionary = _st()["shown"]
	var v := float(shown.get(id, 0.0)) + dt
	shown[id] = v
	if v >= TIP_MAX and v - dt < TIP_MAX:
		Profile.save()


# ---------- 化龙试用 ----------

## 还能试用吗：没开放上古传承、试用没用掉、本命正好是化龙
static func trial_ready(bound_id: String) -> bool:
	if has("inherit") or bound_id != TRIAL_ID:
		return false
	return not bool(_st().get("trial", false))


static func use_trial() -> void:
	# 联机确认由果实层等待专属请求回执，不能把本机点击当作消费。
	if Profile.is_remote():
		return
	_st()["trial"] = true
	Profile.save()
