extends RefCounted
## 武器等级 → 技能开放 + 技能属性成长（2026-12-17，用户：「看一下现在剑武器，拳头武器，技能的经验成长，这些武器的所有技能+技能属性成长，
## 有没有跟等级挂钩，每个不同的等级阶段，解锁新的技能+技能属性成长……并且在新手教学关说明」）。
## 武器经验本身在 wx.gd（拳 / 剑 / 法诀各攒各的，1 ~ 30 级）；这里是「这把武器到几级给什么」的表和查询，技能脚本 / 界面 / 教学都只问这里。
##
## 改之前：四个技能键按玩家总等级开（unlocks.gd：E 1 级 / Z 11 级 / Q R 21 级，所有武器一起开，换剑一上来就有好几招）；
##   热视线射程、剑气时长、剑海柄数这些成长按玩家等级 1 → 90 走（kit 的 lvk）；武器经验只攒着、什么都不给。
## 现在（照传承熟练那套：inherit_defs 的 UNLOCK / DMG_PER_LV / 里程碑，曲线 wx.gd 本来就照抄它）：
##   阶段   武器等级  解锁 / 成长
##   入门   Lv1       技能一（E）
##   熟练   Lv5       技能二（Z）
##   精通   Lv10      技能三（Q）
##   专精   Lv15      技能四（R）
##   大师   Lv20      四招冷却 −10%
##   传奇   Lv25      觉醒时长 +3 秒
##   极限   Lv30      四招冷却 −20%（替换 Lv20 那一档）
##   每升一级：四招伤害 +1%（Lv30 +29%；和传承熟练的 PvP 封顶 +30% 对齐，PvE / PvP 同一个数，不用分开算）；
##     技能自己的成长（拳：热视线时长 3 → 6 秒、射程 32 → 60 米，日冕射线 4 → 7 秒、60 → 120 米，极寒吐息 2.5 → 5 秒；
##     剑：剑气状态 3 → 6 秒，无量剑海 40 → 240 柄、合计 3.0 → 6.0 单位、射完 1.3 → 2.6 秒）按武器等级 1 → 30 线性走（grow_k）。
##   2026-12-18 负责人认可：上面的阶段、解锁等级、每级 +1% 和三档里程碑就按这个定（服务端那条【需人工确认】另算，见下）。
##   普通攻击（M1 连段 / 派生 / 追击 / 蓄力重击）、剑痕引爆不吃这些加成；法诀没有四个技能，等级先只攒着。
## 节奏（只用一把、每只普通怪 10 点）：Lv5 ≈ 143 只、Lv10 ≈ 443 只、Lv15 ≈ 971 只、Lv20 ≈ 1903 只、Lv30 ≈ 6437 只；
##   原来技能二在玩家 11 级（约 122 只）、三四在 21 级（约 619 只），只练拳的新人前两招时间差不多，第四招晚一点；剑 14 级才拿到，从 Lv1 重新练。
## 觉醒本身还是按玩家等级开（unlocks.gd 的 awaken，31 级）；觉醒后的四招按同一个槽位的武器等级锁 / 开。
## 教学场（Unl.force(9999)）和带 -- 参数的自检（Unl 默认全开）按满级算；--wpn-lv=N 把所有武器当成 N 级（截图 / 自检用）。
##
## 【需人工确认】改数据：武器等级来自 wx.gd（现在客户端算、存本机存档）。这里是纯查表（输入只有 武器 id + 等级），
##   服务端接管武器经验后照抄这张表、开放和倍率改用服务端下发的等级即可。作弊最多拿到：改存档把武器等级改满 →
##   四招全开 + 技能伤害 +29% + 冷却 −20% + 觉醒 +3 秒（和现在玩家等级能改出来的量级一样，伤害本身也还是客户端结算）。
## 故意不写 class_name：const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")。
## 依赖：只 preload wx.gd / hero_defs.gd / unlocks.gd；unlocks.gd 反过来用这里时运行时 load（preload 会成环）。

const WX := preload("res://scripts/weapon_xp/wx.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")

## E / Z / Q / R 各在武器几级解锁
const UNLOCK: Array[int] = [1, 5, 10, 15]
const DMG_PER_LV := 0.01           # 四招伤害 1 + 0.01 × (Lv − 1)
const CD_LV := 20                  # 大师：四招冷却 ×0.9
const CD_MULT := 0.9
const CD_LV2 := 30                 # 极限：四招冷却 ×0.8（替换上一档）
const CD_MULT2 := 0.8
const AWAKE_LV := 25               # 传奇：觉醒时长 +3 秒
const AWAKE_BONUS := 3.0
## 阶段表（界面 / 教学 / 升级飘字都按它）：slot = 这一阶解锁第几个技能；perk = 这一阶的属性里程碑（short / glyph = 教学阶梯图上的短字 / 圆片字）。
## 改这里的数要同步改 scripts/tutor/tutor_steps.gd 的「武器等级」那张卡（字是写死的）
const STAGES := [
	{"lv": 1, "name": "入门", "slot": 0},
	{"lv": 5, "name": "熟练", "slot": 1},
	{"lv": 10, "name": "精通", "slot": 2},
	{"lv": 15, "name": "专精", "slot": 3},
	{"lv": 20, "name": "大师", "perk": "四招冷却 −10%", "short": "−10%", "glyph": "冷"},
	{"lv": 25, "name": "传奇", "perk": "觉醒时长 +3 秒", "short": "+3秒", "glyph": "觉"},
	{"lv": 30, "name": "极限", "perk": "四招冷却 −20%", "short": "−20%", "glyph": "冷"},
]
## 有四个技能键的武器（法诀没有）
const SKILL_WEAPONS := ["fist", "sword"]
const NUM := ["一", "二", "三", "四"]


# ---------- 等级 ----------

static var _force := -2      # -2 = 还没看过命令行；-1 = 跟存档；> 0 = 强制的等级


## 强制的武器等级（-1 = 不强制）：--wpn-lv=N / force(N)；教学场、自检全开（Unl 强制 9999）时当满级
static func _forced() -> int:
	if _force == -2:
		_force = -1
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--wpn-lv="):
				_force = clampi(int(a.get_slice("=", 1)), 1, WX.MAX_LV)
	if _force > 0:
		return _force
	if Unl._forced() >= 9999:
		return WX.MAX_LV
	return -1


## 自检用：所有武器当成 lv 级（-1 = 跟存档）
static func force(lv_v: int) -> void:
	_force = clampi(lv_v, 1, WX.MAX_LV) if lv_v > 0 else -1


## 武器 id 现在几级（强制的优先，否则存档）
static func lv(id: String) -> int:
	var f := _forced()
	return f if f > 0 else WX.lv(id)


## 给人看的等级（教学阶梯图上的「你」）：--wpn-lv / force 强制的照用，教学场 / 自检的全开不算（照存档画真实等级）
static func shown_lv(id: String) -> int:
	_forced()      # 读一遍命令行
	return _force if _force > 0 else WX.lv(id)


static func has_skills(id: String) -> bool:
	return SKILL_WEAPONS.has(id)


# ---------- 开放 ----------

## 第 slot 个技能（0 E · 1 Z · 2 Q · 3 R）在武器几级解锁
static func unlock_lv(slot: int) -> int:
	return UNLOCK[clampi(slot, 0, UNLOCK.size() - 1)]


static func slot_open(id: String, slot: int) -> bool:
	if slot < 0 or slot >= UNLOCK.size():
		return false
	return lv(id) >= unlock_lv(slot)


## 下一个还没开的技能槽（全开了 = -1）
static func next_slot(id: String) -> int:
	var l := lv(id)
	for i in UNLOCK.size():
		if l < UNLOCK[i]:
			return i
	return -1


## 键盘按到没解锁的技能时头顶那行：「剑 Lv5 解锁」
static func lock_text(id: String, slot: int) -> String:
	return "%s Lv%d 解锁" % [HeroDefs.weapon_name(id), unlock_lv(slot)]


# ---------- 属性成长 ----------

## 四招伤害倍率：1 + 0.01 × (Lv − 1)
static func dmg_k(id: String) -> float:
	return 1.0 + DMG_PER_LV * float(clampi(lv(id), 1, WX.MAX_LV) - 1)


## 四招冷却倍率：Lv20 ×0.9、Lv30 ×0.8
static func cd_k(id: String) -> float:
	var l := lv(id)
	if l >= CD_LV2:
		return CD_MULT2
	if l >= CD_LV:
		return CD_MULT
	return 1.0


## 觉醒多几秒：Lv25 起 +3 秒
static func awake_bonus(id: String) -> float:
	return AWAKE_BONUS if lv(id) >= AWAKE_LV else 0.0


## 技能自己的成长（时长 / 射程 / 柄数）：武器等级 1 → 30 折成 0 → 1
static func grow_k(id: String) -> float:
	return clampf(float(clampi(lv(id), 1, WX.MAX_LV) - 1) / float(WX.MAX_LV - 1), 0.0, 1.0)


# ---------- 阶段 / 文字 ----------

## 等级 l 落在哪一阶（STAGES 里的一项）
static func stage_of(l: int) -> Dictionary:
	var out: Dictionary = STAGES[0]
	for st: Dictionary in STAGES:
		if l >= int(st["lv"]):
			out = st
	return out


static func stage_name(l: int) -> String:
	return str(stage_of(l)["name"])


## 下一阶（满级 = 空）
static func next_stage(l: int) -> Dictionary:
	for st: Dictionary in STAGES:
		if int(st["lv"]) > l:
			return st
	return {}


## 武器 id 的第 slot 招叫什么（拳：热视线 / 超速连打……）
static func skill_name(id: String, slot: int) -> String:
	return str(HeroDefs.skill(HeroDefs.weapon_hero(id), slot).get("name", ""))


## 一阶给什么（一句话）：「解锁技能二「超速连打」」/「四招冷却 −10%」
static func perk_text(st: Dictionary, id: String) -> String:
	if st.has("slot"):
		var i := int(st["slot"])
		var nm := skill_name(id, i)
		return "解锁技能%s「%s」" % [NUM[i], nm] if nm != "" else "解锁技能%s" % NUM[i]
	return str(st.get("perk", ""))


## 从 l0 升到 l1 跨过的阶段（不含 Lv1 那一阶）
static func crossed(l0: int, l1: int) -> Array:
	var out: Array = []
	for st: Dictionary in STAGES:
		var x := int(st["lv"])
		if x > l0 and x <= l1 and x > 1:
			out.append(st)
	return out


## 升级飘字：跨了阶段 =「拳 Lv.5 · 熟练　解锁技能二「超速连打」」；没跨 =「拳 Lv.6　技能伤害 +5%」；法诀只报等级
static func up_text(id: String, l0: int, l1: int) -> String:
	var nm := HeroDefs.weapon_name(id)
	if not has_skills(id):
		return "%s Lv.%d" % [nm, l1]
	var hit := crossed(l0, l1)
	if hit.is_empty():
		return "%s Lv.%d　技能伤害 +%d%%" % [nm, l1, roundi((1.0 + DMG_PER_LV * float(l1 - 1) - 1.0) * 100.0)]
	var parts: Array = hit.map(func(st: Dictionary) -> String: return perk_text(st, id))
	return "%s Lv.%d · %s　%s" % [nm, l1, str((hit.back() as Dictionary)["name"]), "　".join(parts)]


## 跨了阶段没有（升级时要不要大一点的反馈）
static func is_stage_up(l0: int, l1: int) -> bool:
	return not crossed(l0, l1).is_empty()
