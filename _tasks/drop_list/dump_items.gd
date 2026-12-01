extends SceneTree
## 把对局里能掉的每种物品的数值打出来（写策划案用）。只读：不碰存档。
const Items := preload("res://scripts/raid_items.gd")
const Data := preload("res://scripts/raid_data.gd")
const Prog := preload("res://scripts/progression.gd")

func _init() -> void:
	var out := {}
	var pills := []
	for r in 8:
		for g in 4:
			var p := Items.rpill(r, g)
			pills.append([r, g, p["name"], p["exp"], p["heal"], p["value"], Data.TIER_NAMES[p["tier"]]])
	out["pills"] = pills
	var ov := []
	for r in 8:
		var o := Items.overlord(r)
		ov.append([r, o["name"], o["exp"], o["value"]])
	out["overlord"] = ov
	var hp := Items.heal_pill()
	out["heal"] = [hp["name"], hp["heal"], hp["value"]]
	var keys := []
	for r in range(1, 8):
		var k := Items.key(r); var f := Items.frag(r)
		keys.append([r, k["name"], k["value"], f["name"], f["value"], Prog.KEY_CRAFT_COST[r], Prog.break_cost(r)])
	out["keys"] = keys
	var gear := []
	for t in 5:
		for i in 4:
			var g := Items.gear(t, i)
			gear.append([t, Data.TIER_NAMES[t], g["name"], g["fx"], g["amt"], g["value"]])
	out["gear"] = gear
	var hm := []
	for r in 5:
		hm.append([r, Data.REGIONS[r]["name"], Items.herb(r)["name"], Items.herb(r)["value"], Items.mat(r)["name"], Items.mat(r)["value"]])
	out["herb_mat"] = hm
	out["tools"] = [[Items.tool("rune")["name"], Items.tool("rune")["value"]], [Items.tool("reveal")["name"], Items.tool("reveal")["value"]]]
	# 法宝品阶概率：按区域 + 运气（bonus + 深度）
	var tiers := []
	for r in 5:
		for luck: float in [0.0, 0.5, 1.0, 1.5, 2.0, 2.4]:
			var ws := []; var acc := 0.0
			for t in 5:
				var w := float(Data.TIER_W[t]) * 4.0 * pow(1.6, (float(r) + luck) * float(t))
				ws.append(w); acc += w
			var pct := []
			for w: float in ws:
				pct.append(snappedf(w / acc * 100.0, 0.01))
			tiers.append([r, luck, pct])
	out["gear_tier_pct"] = tiers
	var reg := []
	for r in 5:
		var row := []
		for d: float in [0.0, 0.5, 1.0]:
			var lv := Prog.mob_level(r, d)
			row.append([d, lv, Realm.LIST[Prog.pill_realm_at(r, d)]["name"]])
		reg.append([r, Data.REGIONS[r]["name"], row, Prog.REGION_KEYS[r], Prog.frag_to(r), Prog.lair_tag(r), Prog.OVERLORD_P[Prog.lair_tag(r)], Data.REGIONS[r].get("boss", "")])
	out["regions"] = reg
	out["grade_table"] = Prog.GRADE_TABLE
	print("DUMP_JSON " + JSON.stringify(out))
	quit()
