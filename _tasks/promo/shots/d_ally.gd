extends "res://_tasks/promo/shots/d_common.gd"
## AI 道友：三位道友和主角一起围杀一头大妖 + 一群小怪（多人混战全景）
## 用法：rec.py d_ally -- --x=<x> --z=<z> [--realm=3] [--hero=shuanghua]

var site := Vector3.INF
var site_ri := 2
var hero_id := "shuanghua"
var realm_i := 3


func run() -> void:
	for a: String in args:
		if a.begins_with("--x="):
			site = Vector3(float(a.get_slice("=", 1)), 0, 0 if site == Vector3.INF else site.z)
		elif a.begins_with("--z="):
			site = Vector3(0 if site == Vector3.INF else site.x, 0, float(a.get_slice("=", 1)))
		elif a.begins_with("--ri="):
			site_ri = int(a.get_slice("=", 1))
		elif a.begins_with("--hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--realm="):
			realm_i = int(a.get_slice("=", 1))
	(m.get("net") as Node).set("team_size", 4)
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	if site == Vector3.INF:
		site = await find_site(site_ri)
	await tp(on_ground(site.x, site.z + 10.0), 0.0, 3.5)
	clear_mobs()
	var p0 := player.global_position
	var allies: Array = rd.get("_allies")
	say("allies=%d want=%d" % [allies.size(), int(rd.call("ally_want"))])
	var ri := int(Data.call("region_at", site.x, site.z))
	var pool: Array = Data.REGIONS[ri]["mobs"]
	var c := on_ground(site.x, site.z - 14.0)
	var pack: Array = []
	for i in 9:
		var a := TAU * float(i) / 9.0
		pack.append(spawn(int(pool[i % pool.size()]), c + Vector3(cos(a) * 9.0, 0, sin(a) * 6.0), i == 0, 3.0))
	var boss := spawn(int(Data.REGIONS[ri]["boss"]), c + Vector3(0, 0, -6.0), false, 0.35)
	boss.call("alert")
	pack.append(boss)
	await wait(1.0)
	say("boss %s hp=%.0f allies=%d" % [str(boss.get("display_name")), float(boss.get("hp")), (rd.get("_allies") as Array).size()])
	for mb: Variant in pack:
		if is_instance_valid(mb):
			mb.call("alert")
	await air_up()
	brawl(pack, 40.0, [[3.0, 0], [7.0, 2], [11.0, 1], [15.0, -1], [18.0, 3], [22.0, 0]])
	await wait(2.5)
	# 1 大全景：高处环绕
	orbit_g(boss, 17.0, 14.0, 8.0, 5.5, 0.4, 1.6, 8.0, 50.0, 46.0, 1.5, "lin")
	await frames(4)
	clip("d_ally_wide")
	await wait(8.0)
	# 2 低机位：从道友身后看过去
	clip("d_ally_low")
	orbit_g(boss, 11.0, 9.0, 1.8, 2.6, 1.6, 3.0, 8.0, 48.0, 44.0, 1.8, "lin")
	await wait(8.0)
	# 3 收掉大妖
	clip("d_ally_kill")
	if is_instance_valid(boss):
		boss.set("hp", minf(float(boss.get("hp")), float(boss.get("hp_max")) * 0.05))
	orbit_g(boss, 9.5, 12.5, 3.5, 5.5, 3.0, 3.8, 6.0, 46.0, 48.0, 1.5, "lin")
	await wait_until(func() -> bool: return not alive(boss), 6.0)
	await wait(3.0)
	clip_end()
	say("allies end=%d" % (rd.get("_allies") as Array).size())
