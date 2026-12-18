extends RefCounted
## 通用投放（2026-12-11，RK-01）· 规则：一圈只填「几级到几级、有哪些怪」，别的按段位和「离中心多近」算出来。用法见同目录 README.md。
## 两个自变量：
##   rank = 这一圈中间等级的段位（0 觉醒者 … 8 神格者）
##   heat = 这一圈在本关的位置（最外圈 0，最内圈 1，只有一圈算 0.5）
## 涩谷（觉醒者 ~ 共鸣者）和旧金山（共鸣者 ~ 领域者）两关是手调过的，下面的式子按那两关拟合；关卡表里写了哪一项就用写的。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Prog := preload("res://scripts/progression.gd")

const NEAR_MOBS := 24.0             # 站在一圈里，身边 100 米内平均该有几只怪（同屏上限 22 / 20，刚好刷满还有富余）
const PACK := 0.696                 # 随机撒点撒满时：点数 ≈ PACK × 面积 ÷ 间距²
const GAP_MIN := 30.0               # 刷怪点最密也隔这么远
const ELITE_RANK := [0.67, 0.85, 1.0, 1.0, 1.0, 1.0, 1.05, 1.1, 1.15]   # 精英比例的段位系数：新手少、高段位略多


## 等级（可以是小数）→ [等级带 ri, 带内深度 0~1]：关卡只管「这里几级」，带和深度由这里换（Prog.mob_level 的反函数）
static func place(lv: float) -> Array:
	var l := clampf(lv, 1.0, float(Prog.MAX_LV))
	var ri := 0
	for i in range(Data.REGIONS.size() - 1, -1, -1):
		if roundi(l) >= int(Data.REGIONS[i]["lv"]):
			ri = i
			break
	return [ri, clampf((l - float(Data.REGIONS[ri]["lv"])) / float(Prog.DEPTH_LV[ri]), 0.0, 1.0)]


## 回报加成：外 0 / 中 0.15 / 内 0.35。意思是「装备有这么大的机会按高一档的来源掷品质」（gear.roll_drop 的 up）
static func bonus(heat: float) -> float:
	return snappedf(0.35 * pow(heat, 1.222), 0.01)


## 一个刷怪点是精英点的机会：外 12% → 内 22%，再乘段位系数
static func elite_p(rank: int, heat: float) -> float:
	return snappedf(lerpf(0.12, 0.22, pow(heat, 1.32)) * float(ELITE_RANK[clampi(rank, 0, 8)]), 0.01)


## 一个普通刷怪点几只（2026-12-16 负责人：「怪物的投放可以分散点」：前两个段位从 3~5 只减到 2~3 只）
static func group(rank: int) -> Array:
	return [2, 3] if rank <= 1 else ([4, 5] if rank >= 7 else [3, 5])


## 搜点种类的权重：外圈翻杂物 / 补给，中圈开始有保险箱，内圈有金库（段位越高金库越多，封顶三成）
static func site_mix(rank: int, heat: float) -> Array:
	if heat < 0.34:
		return [["jar", 0.55], ["herb", 0.45]]
	if heat < 0.75:
		return [["jar", 0.48], ["grave", 0.35], ["herb", 0.17]]
	var v := clampf(0.04 + 0.04 * float(rank), 0.06, 0.3)
	return [["grave", 0.48], ["jar", 0.52 - v], ["vault", v]]


## 一圈几个搜点：按空地面积开方（大一倍的图多四成，不是多一倍），越往里越密
static func site_n(heat: float, open_ha: float) -> int:
	return maxi(roundi(lerpf(3.8, 5.6, heat) * sqrt(maxf(open_ha, 0.0))), 4)


## 一圈几个刷怪点：让身边 100 米内（3.14 公顷）平均有 near_mobs 只。total_ha = 这一圈的总面积（楼、水也算，人走到哪都要有怪）
static func camp_n(near_mobs: float, total_ha: float, grp: Array, elite: float) -> int:
	var avg := lerpf((float(grp[0]) + float(grp[1])) * 0.5, 3.0, elite)
	return roundi(near_mobs / avg * total_ha / 3.1416)


## 要撒 n 个点，间距取多大
static func camp_gap(n: int, open_ha: float) -> float:
	return maxf(sqrt(PACK * open_ha * 10000.0 / float(maxi(n, 1))), GAP_MIN)


## 活动首领（随机降临那种）的遗藏：装备几件、杂项几件、修为按几只同级怪算
static func boss_chest(rank: int) -> Dictionary:
	return {"gear": 7 + clampi(rank, 0, 4), "mix": 9, "xp": 40.0}


## 补齐一张关卡表：zones 从外到里，每圈至少 {name, lv: [低, 高], pool: [[怪 id, 权重], …]}，
## 可选 elite（精英怪：id 列表，或 [id, 权重] 列表）、fly（一窝飞的怪 id）。下面这些不写就自动
static func fill(spec: Dictionary) -> Array:
	var out: Array = []
	var zs: Array = spec.get("zones", [])
	for i in zs.size():
		var z: Dictionary = zs[i]
		var lv: Array = z["lv"]
		var rank: int = Prog.realm_of(roundi((float(lv[0]) + float(lv[1])) * 0.5))
		var heat := float(i) / float(zs.size() - 1) if zs.size() > 1 else 0.5
		var o := {"name": "第 %d 圈" % (i + 1), "rank": rank, "heat": heat, "bonus": bonus(heat), "elite_p": elite_p(rank, heat),
				"fly": "", "fly_p": 0.14, "group": group(rank), "sites": site_mix(rank, heat), "near_mobs": NEAR_MOBS,
				"hp": 1.0, "atk": 1.0, "xp": 1.0}
		o.merge(z, true)
		if not o.has("elite"):
			o["elite"] = [str((o["pool"] as Array)[0][0])]      # 没指定精英怪：用这一圈最常见那种的精英版
		if str(o["fly"]) == "":
			o["fly_p"] = 0.0
		out.append(o)
	return out
