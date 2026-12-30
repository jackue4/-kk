extends RefCounted
## 法诀 · 规则引擎：诀链之外的两层 ——
##   神通（fj_arts.gd）：编链之后把对上配方的那道法术换成神通的参数；
##   心法（本文件 XINFA）：装在心法位上的被动，**改规则**而不是加数值。同一条诀链换一条心法就是另一种打法，几条叠起来倍率会滚。
## 主角（fj_caster.gd）和试诀台（fj_stage.gd）各拿一个引擎：编链、出手前问一句「这一发怎么算」、一轮放完 / 哑火 / 回旋接住时各告诉它一声。
## 心法对单发法术的影响全部写进那一发的 spec 副本里（x_ 开头的字段），飞行物自己读；引擎只管跨发的状态（这一轮第几发、接了几次、歇了多久）。
## 伤害分乘区（2026-12-01，照魔法工艺「同类相加、异类相乘」）：
##   加法区：淬锋 / 凝芒（修饰）+ 连环 / 返璞 / 周流 / 蓄势 / 灵涌（心法）—— 全部相加成一个「+X%」，叠得越多每条越不值钱；
##   形态区：化巨 / 一化三 / 凝神 / 滞空 / 回旋 / 疾光这些改形态、带代价的倍率，在修饰里各自乘（fj_defs.spec_of）；
##   状态区：碎冰 / 三才剑意 ×2、冰魄 ×1.4、感电 ×1.2，看目标的状态，各自乘（fj_proj._strike）；
##   最终区：留给以后稀有的东西，现在空着。
## 原来心法之间全是相乘：连环 + 返璞 + 蓄势 + 灵涌 叠满是 1.6 × 1.3 × 2.5 × 1.25 = 6.5 倍；现在是 1 + 0.6 + 0.3 + 1.5 + 0.25 = 3.65 倍。
## 故意不写 class_name：const FjRules := preload("res://scripts/fajue/fj_rules.gd")。

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")

## 心法位数：下标 = 境界
const SLOTS := [1, 1, 2, 2, 3, 3, 3, 3, 3]      # 2026-12-10 LV-90 加神格者

const XINFA := {
	"chain": {"name": "连环", "glyph": "连", "tip": "一轮里每放一发，后面的伤害 +12%；新一轮重新算", "col": Color(1.0, 0.8, 0.42)},
	"charge": {"name": "蓄势", "glyph": "蓄", "tip": "停手 2 秒后的第一发，伤害 ×2.5", "col": Color(1.0, 0.8, 0.42)},
	"echo": {"name": "回响", "glyph": "响", "tip": "一轮的最后一发再放一遍（六成伤害，不耗能量）", "col": Color(1.0, 0.8, 0.42)},
	"pure": {"name": "返璞", "glyph": "璞", "tip": "排了至少三张修饰、还没有重样的，伤害全 +30%", "col": Color(1.0, 0.8, 0.42)},
	"third": {"name": "三才剑意", "glyph": "才", "tip": "每第三道飞剑必定打出碎冰，伤害翻倍", "col": Color(0.74, 0.58, 1.0)},
	"sun": {"name": "贯日", "glyph": "贯", "tip": "穿云每穿一个目标伤害 +25%（原本是减）", "col": Color(0.74, 0.58, 1.0)},
	"flow": {"name": "周流", "glyph": "流", "tip": "回旋每接住一次伤害 +20%，最多五层；能量不够放空就清零", "col": Color(0.74, 0.58, 1.0)},
	"cold": {"name": "寒髓", "glyph": "髓", "tip": "玄冰锥多叠一层寒意（两发就冻住），飞得慢一成半", "col": Color(0.5, 0.88, 1.0)},
	"frost": {"name": "冰魄", "glyph": "魄", "tip": "冻住的目标吃魔法伤害 +40%", "col": Color(0.5, 0.88, 1.0)},
	"heart": {"name": "剑心", "glyph": "心", "tip": "碎冰之后目标马上能再冻，并立刻带上一层寒意", "col": Color(0.5, 0.88, 1.0)},
	"surge": {"name": "灵涌", "glyph": "涌", "tip": "能量八成以上伤害 +25%；两成以下出手快三成", "col": Color(0.55, 0.95, 0.78)},
	"hollow": {"name": "空明", "glyph": "空", "tip": "每空一格：能量省 8%、一轮转得快 0.08 秒", "col": Color(0.55, 0.95, 0.78)},
}
const ORDER := ["chain", "charge", "echo", "pure", "third", "sun", "flow", "cold", "frost", "heart", "surge", "hollow"]

const CHAIN_STEP := 0.12
const CHARGE_REST := 2.0
const CHARGE_K := 2.5
const ECHO_K := 0.6
const FLOW_STEP := 0.2
const FLOW_MAX := 5
const FLOW_KEEP := 8.0

var xinfa: Array = []
var comp: Dictionary = {}
## 灵力池上限（0 = 不管）。一个出手单元要的灵力比它还多 = 永远放不出来：编链时直接摘掉（不然诀链会卡死在这一发上），
## 占的诀位记进 comp["over"]，界面上标红。主角 / 试诀台 / 界面编链前各自填上。
var mp_cap := 0.0
## 灵力消耗按境界放大：× 灵力池 / 炼气的灵力池（90）。灵力池和回气都随境界涨四成多，消耗不跟着涨的话
## 同一条诀链到大乘能多放四成（2026-12-01 各境界实测：满配到合体 / 大乘是英雄自己的两倍多）。
## 这样每一发占灵力池的比例各境界一样，变强靠的是诀位、心法位多了，不是灵力白涨。主角 / 试诀台 / 界面编链前填上（mp_cap / 90）
var mp_k := 1.0
var units: Array = []

var _cyc := 0              # 这一轮已经放了几发
var _swords := 0           # 一共放了几道飞剑（三才）
var _rest := 99.0          # 歇了多久
var _flow := 0             # 周流层数
var _flow_t := 0.0
var _pure := false
var last_tags: Array = []  # 上一发触发了哪些心法（界面 / 诀盘上冒字用）


static func slots_of(realm_idx: int) -> int:
	return int(SLOTS[clampi(realm_idx, 0, SLOTS.size() - 1)])


func has(id: String) -> bool:
	return xinfa.has(id)


func set_xinfa(list: Array) -> void:
	xinfa = []
	for v: Variant in list:
		if XINFA.has(str(v)) and not xinfa.has(str(v)):
			xinfa.append(str(v))


## 编链：先照老规矩编成出手单元，再套神通、套心法里「编链时就定了」的那几条
func compile(chain: Array) -> Dictionary:
	comp = FjDefs.compile(chain)
	units = comp["units"]
	var arts: Array = []
	for u: Dictionary in units:
		u["art"] = ""
		if FjArts.match_pair(u):
			# 剑冰合璧：两道并成一道
			var merged := FjDefs.spec_of("sword", [])
			FjArts.apply(merged, "hebi")
			merged["mp"] = float(u["mp"])
			u["groups"] = [merged]
			u["spells"] = ["sword"]
			u["art"] = "hebi"
			arts.append("hebi")
			continue
		for g: Dictionary in (u["groups"] as Array):
			var id := FjArts.match_spec(g)
			if id != "":
				FjArts.apply(g, id)
				if str(u["art"]) == "":
					u["art"] = id
				arts.append(id)
	comp["arts"] = arts
	# 返璞：修饰没有重样、至少三条
	var seen := {}
	var dup := false
	var n_mod := 0
	var empty := 0
	for v: Variant in chain:
		var id := str(v)
		if id == "":
			empty += 1
		elif FjDefs.is_mod(id):
			n_mod += 1
			if seen.has(id):
				dup = true
			seen[id] = true
	_pure = has("pure") and not dup and n_mod >= 3
	for u: Dictionary in units:
		for g: Dictionary in (u["groups"] as Array):
			if has("cold") and str(g["spell"]) == "ice" and int(g["chill"]) > 0:
				g["chill"] = int(g["chill"]) + 1
				g["speed"] = float(g["speed"]) * 0.85
			if has("sun"):
				g["x_pierce_k"] = 1.25
			if has("frost"):
				g["x_frozen_k"] = 1.4
			if has("heart"):
				g["x_rechill"] = true
	if has("hollow") and empty > 0:
		var e := mini(empty, 5)
		var mp_all := 0.0
		for u: Dictionary in units:
			u["mp"] = float(u["mp"]) * (1.0 - 0.08 * float(e))
			mp_all += float(u["mp"])
		comp["mp"] = mp_all
		var rc0 := float(comp["recharge"])
		var rc := maxf(rc0 - 0.08 * float(e), FjDefs.RECHARGE_MIN)
		comp["time"] = float(comp["time"]) - (rc0 - rc)
		comp["recharge"] = rc
	if mp_k != 1.0:
		var mp_sum0 := 0.0
		for u: Dictionary in units:
			u["mp"] = float(u["mp"]) * mp_k
			mp_sum0 += float(u["mp"])
		comp["mp"] = mp_sum0
	# 阀门：灵力池装不下的单元摘掉（魔法工艺的做法：组魔耗高于上限就跳过这一组，免得法杖卡死）
	var over := {}
	var over_info: Array = []
	if mp_cap > 0.0:
		var keep: Array = []
		for u: Dictionary in units:
			if float(u["mp"]) > mp_cap + 0.01:
				for k: int in (u["slots"] as Array):
					over[k] = true
				over_info.append({"mp": float(u["mp"]), "slots": u["slots"], "art": str(u.get("art", ""))})
			else:
				keep.append(u)
		if keep.size() != units.size():
			units = keep
			comp["units"] = keep
			var su: Array = comp["slot_unit"]
			su.fill(-1)
			var mp_sum := 0.0
			var t_sum := 0.0
			for i in keep.size():
				var ku: Dictionary = keep[i]
				for k: int in (ku["slots"] as Array):
					su[k] = i
				mp_sum += float(ku["mp"])
				t_sum += float(ku["delay"])
			comp["mp"] = mp_sum
			comp["time"] = t_sum + (float(comp["recharge"]) if not keep.is_empty() else 0.0)
			var arts2: Array = []
			for ku: Dictionary in keep:
				if str(ku.get("art", "")) != "":
					arts2.append(str(ku["art"]))
			comp["arts"] = arts2
	comp["over"] = over
	comp["over_info"] = over_info
	# 界面上的「威力」把常驻的倍率算进去（按条件触发的不算）
	var power := 0.0
	for u: Dictionary in units:
		for g: Dictionary in (u["groups"] as Array):
			power += FjDefs.spec_power(g)
	var pa := 0.3 if _pure else 0.0
	if has("chain") and units.size() > 1:
		pa += CHAIN_STEP * float(units.size() - 1) * 0.5
	power *= 1.0 + pa
	if has("echo") and not units.is_empty():
		var last: Dictionary = units[units.size() - 1]
		for g: Dictionary in (last["groups"] as Array):
			power += FjDefs.spec_power(g) * ECHO_K
	comp["power"] = power
	_cyc = 0
	return comp


func tick(dt: float) -> void:
	_rest += dt
	if _flow > 0:
		_flow_t -= dt
		if _flow_t <= 0.0:
			_flow = 0


## 心法的常驻增伤（加法区里心法那一份，不含按条件触发的蓄势 / 灵涌）
func add_now() -> float:
	var a := 0.0
	if _pure:
		a += 0.3
	if has("chain"):
		a += CHAIN_STEP * float(_cyc)
	if has("flow"):
		a += FLOW_STEP * float(_flow)
	return a


## 现在的总倍率（诀盘旁边那个数）
func mult_now() -> float:
	return 1.0 + add_now()


## 要放第 idx 个单元了：这一发每道法术的参数（副本，倍率 / 心法标记都写进去了）、出手间隔的倍数、放完还要不要回响一遍
## mp_ratio = 出手前灵力还剩几成
func cast(idx: int, mp_ratio: float) -> Dictionary:
	var u: Dictionary = units[idx]
	var xa := add_now()           # 加法区里心法那一份
	var delay_k := 1.0
	last_tags = []
	if has("charge") and _rest >= CHARGE_REST:
		xa += CHARGE_K - 1.0
		last_tags.append("charge")
	if has("surge"):
		if mp_ratio >= 0.8:
			xa += 0.25
			last_tags.append("surge")
		elif mp_ratio <= 0.2:
			delay_k = 0.7
	if has("chain") and _cyc > 0:
		last_tags.append("chain")
	if _pure:
		last_tags.append("pure")
	var specs: Array = []
	for g: Dictionary in (u["groups"] as Array):
		var s := g.duplicate()
		var k := 1.0 + float(s.get("dmg_add", 0.0)) + xa      # 加法区：修饰的 + 心法的，一起加
		s["dmg"] = float(s["dmg"]) * k
		s["dmg_add"] = 0.0       # 已经乘进去了（下游再读 spec 不会重复算）
		s["x_mult"] = 1.0 + xa   # 斗法里心法倍率要封顶（fj_proj 打真人 / AI 修士时除回去）
		if str(s["spell"]) == "sword":
			_swords += 1
			if has("third") and _swords % 3 == 0:
				s["x_crush"] = true
				last_tags.append("third")
		specs.append(s)
	_cyc += 1
	_rest = 0.0
	var is_last := idx >= units.size() - 1
	return {"specs": specs, "mult": 1.0 + xa, "delay_k": delay_k, "echo": has("echo") and is_last, "art": str(u.get("art", ""))}


## 回响那一遍的参数（上一发的副本再打个折）
func echo_specs(specs: Array) -> Array:
	var out: Array = []
	for g: Dictionary in specs:
		var s := g.duplicate()
		s["dmg"] = float(s["dmg"]) * ECHO_K
		s["x_echo"] = true
		out.append(s)
	return out


func cycle_end() -> void:
	_cyc = 0


func fizzle() -> void:
	_flow = 0


## 回旋接住了
func caught() -> void:
	if has("flow"):
		_flow = mini(_flow + 1, FLOW_MAX)
		_flow_t = FLOW_KEEP


func flow_stacks() -> int:
	return _flow
