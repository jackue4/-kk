extends RefCounted
## 通用投放（2026-12-11，RK-01）· 活动首领（随机降临那种，不是巢穴首领）的遗藏：按那里的等级自动配，涩谷的晶渊巨像用它。
## 装备（等级 = 那里的怪等级，品质按首领档、稀有起，套装按等级带）+ 杂项 + 传承材料两次 + 功法两次，分三堆炸在朝主角那侧；再记一次击杀和一大口修为。
## 件数和修为见 rk_rules.boss_chest。巢穴首领的遗藏走 raid_manager._xb_died，不在这里。故意不写 class_name。

const Data := preload("res://scripts/raid_data.gd")
const Prog := preload("res://scripts/progression.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")
const Rules := preload("res://scripts/raid_kit/rk_rules.gd")

const BONUS := 2.6                 # 来源加成：远超首领档的门槛
const PILES := 3
const PILE_R := 9.0                # 离首领落点几米（巨像倒下来 34 米长，别把东西埋在身子底下）


## 首领倒在 pos；at = 按哪里的等级给（一般就是 pos）；name = 首领名。返回爆了几件
static func event_boss(raid: Node, level: Node, pos: Vector3, at: Vector3, name: String, rng: RandomNumberGenerator) -> int:
	var geo: RefCounted = raid.get("geo")
	var ri := int(geo.call("region_of", at))
	var dep := float(geo.call("depth_of", ri, at))
	var lv: int = Prog.mob_level(ri, dep)
	var rank: int = Prog.mob_tag(ri, lv)
	var rule := Rules.boss_chest(rank)
	var vk := Prog.value_mult(dep)
	var pool: Array = Gear.D.REGION_SETS[clampi(ri, 0, Gear.D.REGION_SETS.size() - 1)]
	var items: Array = []
	for i in int(rule["gear"]):
		var q := maxi(Gear.roll_q("boss", Gear.band_of(lv), rng), 2)
		var st: String = str(pool[rng.randi() % pool.size()]) if q >= Gear.D.SET_MIN_Q and not pool.is_empty() else ""
		var g: Dictionary = Gear.make(q, "", st, lv, true, rng)
		g["value"] = int(roundf(float(g["value"]) * vk))
		items.append(g)
	items.append_array(raid.call("_loot", ri, int(rule["mix"]), BONUS, dep))
	for k in 2:
		items.append_array(raid.call("_inh_roll", "boss_lair", ri, BONUS + dep))
		items.append_array(FjWorld.roll(raid, "boss", ri, dep, rank))
	items.shuffle()
	var p: Node3D = level.get("player")
	var to_p := Vector3(p.global_position.x - pos.x, 0.0, p.global_position.z - pos.z)
	var a0 := atan2(to_p.x, to_p.z) if to_p.length_squared() > 1.0 else rng.randf() * TAU
	for k2 in PILES:
		var a := a0 + (float(k2) - 1.0) * 0.7
		var c := pos + Vector3(sin(a), 0.0, cos(a)) * PILE_R
		c.y = float(level.call("floor_at", c.x, c.z, pos.y + 2.0))
		var part: Array = []
		for i2 in range(k2, items.size(), PILES):
			part.append(items[i2])
		raid.call("spill", c + Vector3.UP * 2.2, part, c)
	raid.set("kills", int(raid.get("kills")) + 1)
	raid.call("add_insight", lv, float(rule["xp"]), pos + Vector3.UP * 8.0, 2, ri, false, 14.0)
	var hud: Variant = raid.get("hud")
	if hud != null and is_instance_valid(hud):
		(hud as Node).call("banner", "%s的遗藏" % name, "%d 件宝物散落一地 · 撤离才能带走" % items.size(), Color(1.0, 0.84, 0.36))
		(hud as Node).call("note", "[b]%s[/b]：散落 [color=#ffd23c][b]%d[/b][/color] 件（装备 %d 件起）" % [name, items.size(), int(rule["gear"])], "chest", Color(1.0, 0.8, 0.3))
	print("[raid-kit] %s 遗藏 %d 件（Lv%d，装备 %d 件起）" % [name, items.size(), lv, int(rule["gear"])])
	return items.size()
