extends RefCounted
## 武器经验（2026-12-17 负责人：「经验条（切换不同武器的时候，经验值也要对应切换）作为最长的值放在底部」）。
## 改了 12-04 的「武器没有单独经验」：拳 / 剑 / 法诀各攒各的，杀怪时给手里那把加，底部状态条的经验条跟着手里的武器切。
## 武器等级给什么：2026-12-17 定了，表在同目录 wx_skill.gd（拳 / 剑的四个技能按武器等级 Lv1 / 5 / 10 / 15 解锁，伤害每级 +1%、Lv20 / 30 冷却 −10% / −20%、Lv25 觉醒 +3 秒）。
## 【需人工确认】改数据：现在在客户端算、存本机存档（Profile 的 "wxp" 键）。按防作弊规矩要搬到服务端算或校验——
##   为此数值全在下面的常量表、每次加经验只走 award() 一个函数、输入只有（武器, 怪的经验系数, 是否首领, 是否被压制），服务端照抄即可。
## 2026-12-18 PF-138（用户确认方案 A）：联机（Profile.is_remote）时以服务端为准——服务端在击杀时按同一公式给出战兵器入账、
##   技能二～四按服务端的武器等级放行；这里读服务端下发的 "wxp"，award() 只记一份本机预测（_pred，不落档），
##   让升级飘字和新技能不用等服务端存档检查点；服务端值追上或超过预测后就只用服务端的。
## 曲线照传承熟练（inherit_defs）：need(L) = round(300 × 1.12^(L−1))，30 级封顶；每只怪 round(xp_k × 10)，首领 ×2，被境界压制 ×0.25。
## 故意不写 class_name：const WX := preload("res://scripts/weapon_xp/wx.gd")。

const Profile := preload("res://scripts/raid_profile.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")

const KEY := "wxp"
const MAX_LV := 30
const XP_BASE := 300.0
const XP_GROWTH := 1.12
const EXP_K := 10.0
const BOSS_MULT := 2.0
const SUPPRESS_MULT := 0.25


## 从 lv 升到 lv+1 要多少
static func need(lv: int) -> int:
	return int(round(XP_BASE * pow(XP_GROWTH, float(clampi(lv, 1, MAX_LV) - 1))))


## 一只怪给多少（xp_k = 怪的经验系数，和传承熟练同一个口径）
static func gain(xp_k: float, boss: bool, suppressed: bool) -> int:
	if xp_k <= 0.0:
		return 0
	var v := xp_k * EXP_K * (BOSS_MULT if boss else 1.0) * (SUPPRESS_MULT if suppressed else 1.0)
	return maxi(int(round(v)), 1)


static var _pred := {}      # 联机时本机预测：武器 id → [等级, 这一级已攒]（只在内存，不落档）


## [等级, 这一级已攒]
static func state(id: String) -> Array:
	if Profile.is_remote():
		var s := _parse(Profile.remote_wxp(), id)
		var p: Variant = _pred.get(id)
		if p is Array and (int(p[0]) > int(s[0]) or (int(p[0]) == int(s[0]) and float(p[1]) > float(s[1]))):
			return [int(p[0]), float(p[1])]
		_pred.erase(id)
		return s
	return _parse(Profile.data().get(KEY, {}), id)


static func _parse(all: Variant, id: String) -> Array:
	if all is Dictionary and (all as Dictionary).has(id):
		var e: Variant = (all as Dictionary)[id]
		if e is Array and (e as Array).size() >= 2:
			return [clampi(int((e as Array)[0]), 1, MAX_LV), maxf(float((e as Array)[1]), 0.0)]
	return [1, 0.0]


static func lv(id: String) -> int:
	return int(state(id)[0])


## 这一级的进度 0..1（满级 = 1）
static func ratio(id: String) -> float:
	var s := state(id)
	if int(s[0]) >= MAX_LV:
		return 1.0
	return clampf(float(s[1]) / float(need(int(s[0]))), 0.0, 1.0)


## 结算：给武器 id 加一只怪的经验；返回 [加了多少, 原等级, 新等级]。只改内存里的存档，存盘由调用方（raid_manager 隔一会儿存）
static func award(id: String, xp_k: float, boss: bool, suppressed: bool) -> Array:
	if not HeroDefs.weapon_ids().has(id):
		return [0, 0, 0]
	var s := state(id)
	var l0 := int(s[0])
	var v := gain(xp_k, boss, suppressed)
	if v <= 0 or l0 >= MAX_LV:
		return [0, l0, l0]
	var l := l0
	var x := float(s[1]) + float(v)
	while l < MAX_LV and x >= float(need(l)):
		x -= float(need(l))
		l += 1
	if l >= MAX_LV:
		x = 0.0
	if Profile.is_remote():
		_pred[id] = [l, x]      # 服务端那边同一只怪也会入账；这里只是预测，不写档
		return [v, l0, l]
	var d := Profile.data()
	var all: Variant = d.get(KEY, {})
	if not (all is Dictionary):
		all = {}
	(all as Dictionary)[id] = [l, x]
	d[KEY] = all
	return [v, l0, l]
