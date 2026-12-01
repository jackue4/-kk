extends SceneTree
## Only calls pure data functions; never loads or writes player profile data.
const Prog = preload("res://scripts/progression.gd")
const Stats = preload("res://scripts/combat_stats.gd")
const Items = preload("res://scripts/raid_items.gd")
const Inherit = preload("res://scripts/inherit/inherit_defs.gd")
const Farm = preload("res://scripts/farm_data.gd")

func _initialize() -> void:
	var realms: Array = []
	for r in range(8):
		var first: int = r * 3 + 1
		var last: int = first + 2
		var needs: Array = []
		var pills: Array = []
		for l in range(first, last + 1):
			needs.append(Prog.xp_need(l))
		for g in range(4):
			pills.append(Prog.pill_exp(r, g))
		realms.append({"realm": Realm.LIST[r]["name"], "first_lv": first, "last_lv": last,
			"xp_needs": needs, "realm_total": Prog.realm_total(r), "pills": pills,
			"pill_name": Items.PILL_NAMES[r], "pill_heal": Items.PILL_HEAL[r],
			"med_per_sec": Prog.med_rate(r), "offline_8h_theoretical": Prog.med_rate(r) * 14400.0,
			"insight_cap": Prog.insight_cap(r), "overlord_xp": Prog.overlord_exp(r),
			"atk_first": Stats.atk(first), "hp_first": Stats.hp(first), "def_first": Stats.def(first),
			"power_first": Stats.power(r, first, {}), "atk_last": Stats.atk(last),
			"hp_last": Stats.hp(last), "power_last": Stats.power(r, last, {}),
			"mp_units": Stats.mp_max(r), "mp_display": Realm.LIST[r]["mp"],
			"hero_speed": maxf(float(Realm.LIST[r]["speed"]), 28.0),
			"boost": Realm.LIST[r]["boost"], "ceiling": Realm.LIST[r]["ceiling"],
			"pill_craft": Items.craft_cost(r), "break_cost_to": Prog.break_cost(r),
			"key_craft": Prog.KEY_CRAFT_COST[r]})
	var levels: Array = []
	for l in [1, 3, 6, 10, 16, 20, 25, 30]:
		levels.append({"lv": l, "total_xp": Inherit.xp_total(l), "next_xp": Inherit.xp_need(l),
			"dmg_mult": Inherit.dmg_at(l), "pvp_mult": Inherit.dmg_at(l, true)})
	var plants: Array = []
	for p in Farm.PLANTS:
		plants.append({"name": p["name"], "realm": p["realm"], "tier": p["tier"],
			"grow_s": p["grow"], "seed_cost": p["price"], "yield": p["n"],
			"output": Farm.out_name(p), "sale": Items.herb(p["tier"])["value"] if p["out"] == "herb" else Farm.fruit(p["out"])["value"]})
	var data := {"date": "2026-11-27", "basis": "current worktree pure functions; no save access or gameplay run",
		"realms": realms, "inherit_levels": levels, "plants": plants,
		"combat_growth_per_realm": pow(Stats.G_LV, 3) * Stats.G_REALM,
		"combat_breakthrough_step": Stats.G_LV * Stats.G_REALM,
		"dragon_skills": Inherit.get_def("hualong").get("skills", [])}
	var file := FileAccess.open("res://reports/修仙数值快照_2026-11-27.json", FileAccess.WRITE)
	if file == null:
		push_error("Could not write report snapshot")
		quit(1)
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	print("NUMBER_SNAPSHOT_OK realms=8 inheritance_levels=8 plants=9")
	quit(0)
