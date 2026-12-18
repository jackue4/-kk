extends RefCounted
## 法诀 · 数据：两道法术、十二条修饰、诀位数，以及把一条诀链编成「出手单元」（compile）。
## 规则就一条：修饰只管它右边最近的那道法术。设计见 _tasks/fajue/DESIGN.md。
## 伤害用项目里的「招式单位」（× 境界底数 = 原始伤害，目标那边再按老机制折算）；灵力按 player.mp 的单位（池子 90 ~ 130）。
## 故意不写 class_name：const FjDefs := preload("res://scripts/fajue/fj_defs.gd")。

## 诀位数：下标 = 境界（炼气 … 大乘）
const SLOTS := [3, 4, 5, 6, 7, 8, 9, 10, 10]      # 2026-12-10 LV-90 加神格者（到 SLOT_MAX 封顶）
const SLOT_MAX := 10
## 一轮放完后诀盘回转的时间（秒）
const RECHARGE := 0.55
const RECHARGE_MIN := 0.2

const SPELLS := {
	"sword": {
		"name": "飞剑", "glyph": "剑", "tip": "快、准、省。斩中冻住的目标 = 碎冰，伤害翻倍",
		"dmg": 0.8, "mp": 6.0, "delay": 0.24, "speed": 34.0, "reach": 46.0, "hit_r": 0.85,
		"kb": 3.0, "stun": 0.28, "chill": 0,
		"col": Color(0.62, 0.42, 1.0), "hi": Color(1.0, 0.95, 1.0), "dark": Color(0.07, 0.03, 0.24),
	},
	"ice": {
		"name": "玄冰锥", "glyph": "冰", "tip": "重、慢、控。命中叠一层寒意，三层冻住",
		"dmg": 1.3, "mp": 10.0, "delay": 0.44, "speed": 26.0, "reach": 40.0, "hit_r": 1.0,
		"kb": 5.0, "stun": 0.4, "chill": 1,
		"col": Color(0.36, 0.84, 1.0), "hi": Color(0.94, 1.0, 1.0), "dark": Color(0.03, 0.12, 0.36),
	},
}

## 修饰。mp_k / mp_add、delay_k / delay_add 按诀链里从左到右的顺序依次作用到法术的底数上
const MODS := {
	"tri": {"name": "一化三", "glyph": "三", "tip": "一道化三道，每道只有一半威力、打得也轻", "mp_k": 1.6, "delay_add": 0.10},
	"seek": {"name": "追魂", "glyph": "追", "tip": "自己拐弯追人", "mp_add": 2.0, "delay_add": 0.04},
	"pierce": {"name": "穿云", "glyph": "穿", "tip": "再穿三个目标", "mp_add": 3.0, "delay_add": 0.04},
	"boomer": {"name": "回旋", "glyph": "旋", "tip": "飞出去再飞回来，来回各打一次；接住返两成灵力", "mp_add": 4.0, "delay_add": 0.08},
	"giant": {"name": "化巨", "glyph": "巨", "tip": "又大又重，砸得人飞", "mp_k": 1.9, "delay_add": 0.30},
	"swift": {"name": "疾光", "glyph": "疾", "tip": "更快、更远、更疼一点", "mp_add": 1.0, "delay_add": -0.06},
	"orbit": {"name": "环身", "glyph": "环", "tip": "先绕身转一圈护体，再出手", "mp_add": 3.0},
	"sky": {"name": "天降", "glyph": "降", "tip": "从目标头顶的天门落下，落地溅射", "mp_add": 4.0, "delay_add": 0.08},
	"linger": {"name": "驻阵", "glyph": "驻", "tip": "打到哪插在哪，停三秒成阵", "mp_add": 5.0, "delay_add": 0.10},
	"burst": {"name": "迸裂", "glyph": "裂", "tip": "命中炸开一圈碎片", "mp_add": 4.0, "delay_add": 0.06},
	"twin": {"name": "双发", "glyph": "双", "tip": "后面两道法术一起放", "mp_add": 2.0},
	"focus": {"name": "凝神", "glyph": "凝", "tip": "这一道省灵力、出手快，威力打八折", "mp_k": 0.65, "delay_k": 0.75},
	# ---- 第二批（2026-12-01 晚，对标魔法工艺的强化法术补的九条；界面上在「灵纹」页签）----
	"temper": {"name": "淬锋", "glyph": "锋", "tip": "伤害 +40%，更耗灵力", "mp_k": 1.3, "delay_add": 0.02},
	"dense": {"name": "凝芒", "glyph": "芒", "tip": "缩成一点寒芒：伤害 +60%，个头小、更难打中", "mp_add": 3.0},
	"extend": {"name": "绵延", "glyph": "绵", "tip": "飞得更远；阵、环身、溅射更久更大", "mp_add": 3.0, "delay_add": 0.04},
	"bounce": {"name": "折光", "glyph": "折", "tip": "命中后折向最近的另一个目标，折两次，每折减两成", "mp_add": 4.0, "delay_add": 0.05},
	"drift": {"name": "滞空", "glyph": "滞", "tip": "飞得很慢，粘在敌人身上连磨五下，每下五成", "mp_add": 5.0, "delay_add": 0.08},
	"thread": {"name": "牵丝", "glyph": "丝", "tip": "和上一道法术之间牵一根剑丝，丝扫过的敌人持续受伤", "mp_add": 4.0, "delay_add": 0.04},
	"thunder": {"name": "引雷", "glyph": "雷", "tip": "法术结束时引一道雷劈在落点，溅到一圈", "mp_add": 5.0, "delay_add": 0.06},
	"rime": {"name": "凝霜", "glyph": "霜", "tip": "命中多叠一层寒意（飞剑也能把人冻住）", "mp_add": 4.0, "delay_add": 0.04},
	"blink": {"name": "移形", "glyph": "移", "tip": "法术打到哪，人就闪到哪", "mp_add": 6.0, "delay_add": 0.12},
	"venom": {"name": "蚀毒", "glyph": "毒", "tip": "命中叠毒，层数越多掉血越快（多段越赚）", "mp_add": 4.0, "delay_add": 0.04},
	"flame": {"name": "离火", "glyph": "焰", "tip": "命中点燃，三秒内再烧掉这一下的九成（大单发越赚）", "mp_add": 5.0, "delay_add": 0.05},
}

const SPELL_ORDER := ["sword", "ice"]
const MOD_ORDER := ["tri", "seek", "pierce", "boomer", "giant", "swift", "orbit", "sky", "linger", "burst", "twin", "focus"]
## 第二批（界面上单独一页「灵纹」）；联机编码按 MOD_ALL 的顺序
const MOD_ORDER2 := ["temper", "dense", "extend", "bounce", "drift", "thread", "thunder", "rime", "venom", "flame", "blink"]
const MOD_ALL := ["tri", "seek", "pierce", "boomer", "giant", "swift", "orbit", "sky", "linger", "burst", "twin", "focus",
		"temper", "dense", "extend", "bounce", "drift", "thread", "thunder", "rime", "blink", "venom", "flame"]

## 现成的诀谱：[名字, 诀链, 至少几个诀位]
const PRESETS := [
	["三才", ["tri", "sword", "ice"]],
	["护体剑阵", ["orbit", "tri", "sword"]],
	["冰狱", ["sky", "linger", "ice"]],
	["回风", ["pierce", "boomer", "sword"]],
	["万剑", ["tri", "tri", "seek", "sword"]],
	["剑冰双修", ["tri", "ice", "giant", "sword"]],
	["冰魄穿云", ["swift", "pierce", "burst", "ice", "sword"]],
	["天罚", ["twin", "sky", "giant", "sword", "sky", "burst", "ice"]],
]

const COUNT_MAX := 9


static func slots_of(realm_idx: int) -> int:
	return int(SLOTS[clampi(realm_idx, 0, SLOTS.size() - 1)])


static func is_spell(id: String) -> bool:
	return SPELLS.has(id)


static func is_mod(id: String) -> bool:
	return MODS.has(id)


static func info(id: String) -> Dictionary:
	if SPELLS.has(id):
		return SPELLS[id]
	if MODS.has(id):
		return MODS[id]
	return {}


static func default_chain(slots: int) -> Array:
	var out: Array = ["tri", "sword", "ice"]
	while out.size() < slots:
		out.append("")
	return out.slice(0, slots)


## 一道法术 + 它名下的修饰 → 这一道的全部参数
static func spec_of(spell: String, mods: Array) -> Dictionary:
	var sp: Dictionary = SPELLS[spell]
	var s := {
		"spell": spell, "mods": mods.duplicate(),
		"count": 1, "dmg": float(sp["dmg"]), "dmg_add": 0.0, "mp": float(sp["mp"]), "delay": float(sp["delay"]),
		"speed": float(sp["speed"]), "reach": float(sp["reach"]), "hit_r": float(sp["hit_r"]),
		"kb": float(sp["kb"]), "stun": float(sp["stun"]), "chill": int(sp["chill"]),
		"scale": 1.0, "seek": 0, "pierce": 0, "boomer": 0, "giant": 0, "swift": 0,
		"orbit": 0, "sky": 0, "linger": 0, "burst": 0, "focus": 0, "tri": 0,
		"temper": 0, "dense": 0, "extend": 0, "bounce": 0, "drift": 0, "thread": 0, "thunder": 0, "rime": 0, "blink": 0,
		"venom": 0, "flame": 0,
	}
	for m: Variant in mods:
		var id := str(m)
		if not MODS.has(id):
			continue
		var md: Dictionary = MODS[id]
		s["mp"] = float(s["mp"]) * float(md.get("mp_k", 1.0)) + float(md.get("mp_add", 0.0))
		s["delay"] = float(s["delay"]) * float(md.get("delay_k", 1.0)) + float(md.get("delay_add", 0.0))
		match id:
			"tri":
				s["tri"] = int(s["tri"]) + 1
				if int(s["count"]) < COUNT_MAX:
					# 代价：三道加起来 1.5 倍伤害、花 1.6 倍灵力 —— 换的是一下打三个 / 一下叠三层，不是白赚；每道的硬直和击退也轻
					s["count"] = mini(int(s["count"]) * 3, COUNT_MAX)
					s["dmg"] = float(s["dmg"]) * 0.5
					s["kb"] = float(s["kb"]) * 0.7
					s["stun"] = float(s["stun"]) * 0.75
				else:
					s["dmg"] = float(s["dmg"]) * 1.25      # 九道封顶，再叠只加一点伤害
			"seek":
				s["seek"] = int(s["seek"]) + 1
				s["speed"] = float(s["speed"]) * 0.92
			"pierce":
				s["pierce"] = int(s["pierce"]) + 3
			"boomer":
				s["boomer"] = int(s["boomer"]) + 1
				s["dmg"] = float(s["dmg"]) * 0.85
			"giant":
				s["giant"] = int(s["giant"]) + 1
				# 头一层大 2.4 倍；再叠只再大三成半（个头封顶 4 倍），伤害照乘
				var first := int(s["giant"]) == 1
				s["scale"] = minf(float(s["scale"]) * (2.4 if first else 1.35), 4.0)
				s["dmg"] = float(s["dmg"]) * 2.2
				s["speed"] = float(s["speed"]) * (0.7 if first else 0.85)
				s["hit_r"] = float(s["hit_r"]) * (2.0 if first else 1.3)
				s["kb"] = float(s["kb"]) * 2.4
				s["stun"] = float(s["stun"]) + 0.25
			"swift":
				s["swift"] = int(s["swift"]) + 1
				s["speed"] = float(s["speed"]) * 2.1
				s["reach"] = float(s["reach"]) * 1.3
				s["dmg"] = float(s["dmg"]) * 1.15
			"orbit":
				s["orbit"] = int(s["orbit"]) + 1
			"sky":
				s["sky"] = int(s["sky"]) + 1
				if int(s["sky"]) > 1:
					s["dmg"] = float(s["dmg"]) * 1.2
			"linger":
				s["linger"] = int(s["linger"]) + 1
			"burst":
				s["burst"] = int(s["burst"]) + 1
			"focus":
				# 代价：凝而不发 —— 省下来的灵力和时间是拿威力换的（原来只赚不亏，叠两层成了不要钱的机关枪）
				s["focus"] = int(s["focus"]) + 1
				s["dmg"] = float(s["dmg"]) * 0.8
			"temper":
				# 加法区（和心法的增伤一起相加，见 fj_rules.cast）：叠多少条都是加，不是乘
				s["temper"] = int(s["temper"]) + 1
				s["dmg_add"] = float(s["dmg_add"]) + 0.4
			"dense":
				# 取舍：个头和判定缩小换伤害
				s["dense"] = int(s["dense"]) + 1
				s["scale"] = float(s["scale"]) * 0.62
				s["hit_r"] = float(s["hit_r"]) * 0.72
				s["dmg_add"] = float(s["dmg_add"]) + 0.6      # 加法区
				s["speed"] = float(s["speed"]) * 1.15
			"extend":
				s["extend"] = int(s["extend"]) + 1
				s["reach"] = float(s["reach"]) * 1.35
			"bounce":
				s["bounce"] = int(s["bounce"]) + 2
			"drift":
				# 取舍：慢得能被躲开，换贴上去以后的连磨
				s["drift"] = int(s["drift"]) + 1
				s["speed"] = float(s["speed"]) * 0.45
				s["dmg"] = float(s["dmg"]) * 0.5
				s["hit_r"] = float(s["hit_r"]) * 1.3
				s["rehit"] = 0.4
			"thread":
				s["thread"] = int(s["thread"]) + 1
			"thunder":
				s["thunder"] = int(s["thunder"]) + 1
			"rime":
				s["rime"] = int(s["rime"]) + 1
				s["chill"] = int(s["chill"]) + 1
			"blink":
				s["blink"] = int(s["blink"]) + 1
			"venom":
				s["venom"] = int(s["venom"]) + 1
			"flame":
				s["flame"] = int(s["flame"]) + 1
	s["delay"] = maxf(float(s["delay"]), 0.08)
	s["mp"] = maxf(float(s["mp"]), 1.0)
	return s


## 这一道打满的话大约多少单位（界面上的「威力」，只给人看）
static func spec_power(s: Dictionary) -> float:
	var d := float(s["dmg"]) * (1.0 + float(s.get("dmg_add", 0.0))) * float(int(s["count"]))
	var k := 1.0
	if int(s["pierce"]) > 0:
		k += 0.35
	if int(s["boomer"]) > 0:
		k += 0.7
	if int(s["burst"]) > 0:
		k += 0.4 * float(int(s["burst"]))
	if int(s["linger"]) > 0:
		k += 0.6 * float(int(s["linger"]))
	if int(s["orbit"]) > 0:
		k += 0.25
	if int(s["sky"]) > 0:
		k += 0.25
	if int(s.get("bounce", 0)) > 0:
		k += 0.3 * float(int(s["bounce"]))
	if int(s.get("drift", 0)) > 0:
		k += 1.5
	if int(s.get("thunder", 0)) > 0:
		k += 0.7 * float(int(s["thunder"]))
	if int(s.get("thread", 0)) > 0:
		k += 0.3
	if int(s.get("venom", 0)) > 0:
		k += 0.6
	if int(s.get("flame", 0)) > 0:
		k += 0.9 * float(int(s["flame"]))
	return d * k


## 把诀链编成出手单元。chain：每个诀位一个 id（"" = 空）。
## 返回 {units, slot_unit, dead, recharge, mp, time, power}
##   units[i] = {groups: [spec…], slots: [诀位下标…], mp, delay, spells: [法术 id…]}
##   slot_unit[k] = 第 k 个诀位属于哪个单元（−1 = 空 / 不生效）
##   dead[k] = true：放了东西但不生效（后面没有法术的修饰、凑不成对的双发）
static func compile(chain: Array) -> Dictionary:
	var units: Array = []
	var slot_unit: Array = []
	slot_unit.resize(chain.size())
	slot_unit.fill(-1)
	var dead := {}
	var mods: Array = []
	var mod_slots: Array = []
	var twin_slots: Array = []       # 还没兑现的双发
	var need := 0                    # 当前单元还要并进几道法术
	var open_twins: Array = []       # 当前单元名下、还没凑齐的双发所在诀位
	var focus_n := 0
	for k in chain.size():
		var id := str(chain[k])
		if id == "":
			continue
		if id == "twin":
			twin_slots.append(k)
			continue
		if MODS.has(id):
			mods.append(id)
			mod_slots.append(k)
			continue
		if not SPELLS.has(id):
			continue
		var spec := spec_of(id, mods)
		focus_n += int(spec["focus"])
		var mine: Array = mod_slots.duplicate()
		mine.append(k)
		mods = []
		mod_slots = []
		if need > 0 and not units.is_empty():
			var u: Dictionary = units[units.size() - 1]
			(u["groups"] as Array).append(spec)
			(u["spells"] as Array).append(id)
			(u["slots"] as Array).append_array(mine)
			need -= 1
			if need == 0:
				open_twins = []
			# 这道法术前面又写了双发：接着往下并
			if not twin_slots.is_empty():
				need += twin_slots.size()
				(u["slots"] as Array).append_array(twin_slots)
				open_twins.append_array(twin_slots)
				(u["twin"] as Array).append_array(twin_slots)
				twin_slots = []
		else:
			var u := {"groups": [spec], "spells": [id], "slots": mine, "twin": twin_slots.duplicate()}
			(u["slots"] as Array).append_array(twin_slots)
			need = twin_slots.size()
			open_twins = twin_slots.duplicate()
			twin_slots = []
			units.append(u)
	# 收尾：没接上法术的修饰 / 没凑齐的双发都不生效
	for k: int in mod_slots:
		dead[k] = true
	for k: int in twin_slots:
		dead[k] = true
	if need > 0 and not units.is_empty():
		# 末尾那个单元的双发没凑齐：最后 need 个双发作废
		var u: Dictionary = units[units.size() - 1]
		for i in mini(need, open_twins.size()):
			var k: int = open_twins[open_twins.size() - 1 - i]
			dead[k] = true
			(u["slots"] as Array).erase(k)
			(u["twin"] as Array).erase(k)
	var mp_all := 0.0
	var time_all := 0.0
	var power := 0.0
	for i in units.size():
		var u: Dictionary = units[i]
		var mp := 0.0
		var dl := 0.0
		for g: Dictionary in (u["groups"] as Array):
			mp += float(g["mp"])
			dl = maxf(dl, float(g["delay"]))
			power += spec_power(g)
		var tw := (u["twin"] as Array).size()
		if tw > 0:
			mp += float(MODS["twin"]["mp_add"]) * float(tw)
			dl += 0.08 * float(tw)
		u["mp"] = mp
		u["delay"] = dl
		(u["slots"] as Array).sort()
		for k: int in (u["slots"] as Array):
			slot_unit[k] = i
		mp_all += mp
		time_all += dl
	var rc := maxf(RECHARGE - 0.12 * float(focus_n), RECHARGE_MIN)
	return {
		"units": units, "slot_unit": slot_unit, "dead": dead, "recharge": rc,
		"mp": mp_all, "time": time_all + (rc if not units.is_empty() else 0.0), "power": power,
	}


## 联机画面用：一道法术的修饰打成一个整数（每条修饰两位 = 叠了几层，最多 3），和 decode 互逆
static func encode(spec: Dictionary) -> int:
	var code := SPELL_ORDER.find(str(spec["spell"]))
	var cnt := {}
	for m: Variant in (spec["mods"] as Array):
		cnt[str(m)] = int(cnt.get(str(m), 0)) + 1
	var sh := 1
	for id: String in MOD_ALL:
		code |= mini(int(cnt.get(id, 0)), 3) << sh
		sh += 2
	return code


static func decode(code: int) -> Dictionary:
	var spell: String = SPELL_ORDER[code & 1]
	var mods: Array = []
	var sh := 1
	for id: String in MOD_ALL:
		var n := (code >> sh) & 3
		for i in n:
			mods.append(id)
		sh += 2
	return spec_of(spell, mods)
