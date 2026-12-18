extends RefCounted
## 通用投放（2026-12-11，RK-01）· 体检：一张关卡表铺出来的东西对不对、难度和产出是不是越往里越高。新关卡写完先跑它。
## 跑法：`-s res://scripts/raid_kit/rk_audit_run.gd -- --level=city`（city / sfgate / demo）。故意不写 class_name。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Prog := preload("res://scripts/progression.gd")
const CS := preload("res://scripts/combat_stats.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")

const KILL_DROP := 0.2             # 同 raid_manager.KILL_DROP
const SITE := {"jar": [1.5, 0.0], "grave": [2.5, 0.5], "vault": [4.5, 1.4], "urn": [3.5, 1.2]}      # 几件、来源加成：同 raid_search.KINDS


## 打印一张分圈表，返回不对的地方（空 = 全对）
static func check(geo: RefCounted) -> Array:
	var bad: Array = []
	var zones: Array = geo.get("zones")
	var camps: Array = geo.call("camp_points")
	var sites: Array = geo.call("search_points")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in zones.size():
		var z: Dictionary = zones[i]
		for id: String in _ids(z):
			if not ExMobs.MOBS.has(id):
				bad.append("%s：没有这种怪 %s" % [str(z["name"]), id])
		if i > 0 and int(z["lv"][0]) <= int(zones[i - 1]["lv"][0]):
			bad.append("%s 的等级没有比外面一圈高" % str(z["name"]))
	var last_xp := 0.0
	var last_site := 0.0
	for i in zones.size():
		var z: Dictionary = zones[i]
		var lo := int(z["lv"][0])
		var hi := int(z["lv"][1])
		var mine: Array = camps.filter(func(c: Dictionary) -> bool: return int(geo.call("tier_of", c["pos"])) == i)
		var my_sites: Array = sites.filter(func(s: Dictionary) -> bool: return int(geo.call("tier_of", s["pos"])) == i)
		var mobs := 0
		var elites := 0
		var flies := 0
		var xp := 0.0
		var near: Array = []
		for k in mine.size():
			var c: Dictionary = mine[k]
			var p: Vector3 = c["pos"]
			var lv := int(geo.call("level_at", p.x, p.z))
			if lv < lo or lv > hi:
				bad.append("%s 的刷怪点 %s 是 %d 级" % [str(z["name"]), str(c["id"]), lv])
			mobs += int(c["n"])
			elites += 1 if bool(c["elite"]) else 0
			flies += 1 if str(z["fly"]) != "" and c["kinds"] == [str(z["fly"])] else 0
			xp += Prog.insight(lv, 1.0, int(geo.call("region_of", p))) * float(c["n"])
			if k % 7 == 0:
				var cnt := 0
				for o: Dictionary in camps:
					var q: Vector3 = o["pos"]
					if Vector2(q.x - p.x, q.z - p.z).length() < 100.0:
						cnt += int(o["n"])
				near.append(cnt)
		near.sort()
		var med := int(near[near.size() / 2]) if not near.is_empty() else 0
		# 一只普通怪 / 一个搜点平均开出多少价值、装备里稀有以上占几成（按这一圈的点抽样）
		var mob_q := [0, 0]
		var mob_v := 0.0
		var up := float(z["bonus"])
		for k in 600:
			if mine.is_empty():
				break
			var p2: Vector3 = mine[k % mine.size()]["pos"]
			mob_v += _value(geo, p2, 1, 0.0, up, rng, mob_q) * KILL_DROP / 600.0
		var kinds := {}
		var site_v := 0.0
		var site_q := [0, 0]
		for s: Dictionary in my_sites:
			var kd := str(s["kind"])
			kinds[kd] = int(kinds.get(kd, 0)) + 1
			var r: Array = SITE.get(kd, SITE["jar"])
			for rep in 8:
				site_v += _value(geo, s["pos"], 2, float(r[1]), up, rng, site_q) * float(r[0]) / 16.0
		site_v /= maxf(float(my_sites.size()), 1.0)
		var xp1 := xp / maxf(float(mobs), 1.0)
		var ha: Array = geo.call("zone_ha")[i]
		print("[rk] %s  Lv%d~%d（段位 %d）  空地 %.0f 公顷 / 共 %.0f" % [str(z["name"]), lo, hi, int(z["rank"]), float(ha[0]), float(ha[1])])
		print("[rk]    刷怪点 %d（怪 %d 只，身边 100 米中位 %d 只），精英点 %.0f%%（表 %.0f%%），飞怪点 %.0f%%" % [mine.size(), mobs, med,
				100.0 * float(elites) / maxf(float(mine.size()), 1.0), 100.0 * float(z["elite_p"]), 100.0 * float(flies) / maxf(float(mine.size()), 1.0)])
		print("[rk]    搜点 %d %s" % [my_sites.size(), str(kinds)])
		print("[rk]    一只怪：修为 %s、掉落均价 %s，装备稀有以上 %.0f%%（回报加成 +%d%%）；一个搜点均价 %s，装备稀有以上 %.0f%%" % [_n(xp1), _n(mob_v),
				100.0 * float(mob_q[1]) / maxf(float(mob_q[0]), 1.0), roundi(up * 100.0), _n(site_v), 100.0 * float(site_q[1]) / maxf(float(site_q[0]), 1.0)])
		if mine.size() < 4:
			bad.append("%s 只有 %d 个刷怪点" % [str(z["name"]), mine.size()])
		if med < 8:
			bad.append("%s 太稀：身边 100 米中位只有 %d 只" % [str(z["name"]), med])
		if my_sites.size() < 3:
			bad.append("%s 只有 %d 个搜点" % [str(z["name"]), my_sites.size()])
		if xp1 <= last_xp:
			bad.append("%s 的怪给的修为不比外面一圈多" % str(z["name"]))
		if site_v <= last_site:
			bad.append("%s 的搜点不比外面一圈值钱" % str(z["name"]))
		last_xp = xp1
		last_site = site_v
	var gates: Array = geo.call("gates")
	var spawns: Array = geo.call("spawn_points")
	print("[rk] 传送阵 %d、出生点候选 %d、巢穴 %s" % [gates.size(), spawns.size(), str((geo.call("lairs") as Array).map(
			func(l: Dictionary) -> String: return "%s Lv%d" % [str(l["name"]), _lair_lv(geo, l)]))])
	if gates.size() < int(geo.call("gates_free")) + 1:
		bad.append("传送阵只有 %d 座" % gates.size())
	if spawns.size() < 3:
		bad.append("出生点候选只有 %d 个" % spawns.size())
	for p3: Vector3 in spawns:
		if int(geo.call("tier_of", p3)) != 0:
			bad.append("出生点 %s 不在最外圈" % str(p3))
	for l2: Dictionary in geo.call("lairs"):
		var zl: Array = zones[int(geo.call("tier_of", l2["pos"]))]["lv"]
		if _lair_lv(geo, l2) < int(zl[0]) or _lair_lv(geo, l2) > int(zl[1]):
			bad.append("巢穴首领 %s %d 级，不在那一圈的 %d~%d 级里" % [str(l2["name"]), _lair_lv(geo, l2), int(zl[0]), int(zl[1])])
	return bad


## 巢穴首领几级（同 raid_manager._xb_spawn）
static func _lair_lv(geo: RefCounted, l: Dictionary) -> int:
	var p: Vector3 = l["pos"]
	var here := int(geo.call("level_at", p.x, p.z))
	return Prog.boss_level(Prog.mob_tag(int(l["ri"]), here), here + 2)


static func _ids(z: Dictionary) -> Array:
	var out: Array = []
	for e: Array in z["pool"]:
		out.append(str(e[0]))
	for e2: Variant in z["elite"]:
		out.append(str((e2 as Array)[0]) if e2 is Array else str(e2))
	if str(z["fly"]) != "":
		out.append(str(z["fly"]))
	return out


## 在 p 掷 n 件的总价值；q = [装备几件, 稀有以上几件] 累加
static func _value(geo: RefCounted, p: Vector3, n: int, bonus: float, up: float, rng: RandomNumberGenerator, q: Array) -> float:
	var ri := int(geo.call("region_of", p))
	var dep := float(geo.call("depth_of", ri, p))
	var v := 0.0
	for it: Dictionary in Items.roll(ri, n, rng, bonus, dep, up):
		v += float(it["value"]) * Prog.value_mult(dep)
		if str(it["kind"]) == "gear":
			q[0] += 1
			q[1] += 1 if int(it["tier"]) >= 2 else 0
	return v


static func _n(v: float) -> String:
	if v >= 1.0e8:
		return "%.2f亿" % (v / 1.0e8)
	return "%.1f万" % (v / 1.0e4) if v >= 1.0e4 else "%.1f" % v
