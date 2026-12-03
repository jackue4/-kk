extends "res://_tasks/promo/shots/d_common.gd"
## AI 道友（第二版）：主角 + 三位道友围杀一头大妖（只留大妖和两三只小怪，画面干净）——对峙、环绕全景、贴地仰拍、合力击杀 + 遗藏炸开
## 用法：rec.py d_ally2 -- --no-fajue [--x=79 --z=-208 --realm=3 --hero=shuanghua]

var site := Vector3(79, 0, -208)
var hero_id := "shuanghua"
var realm_i := 3
var boss: Node3D
var hp_floor := 0.0


func _process(delta: float) -> bool:
	if hp_floor > 0.0 and boss != null and is_instance_valid(boss) and bool(boss.call("is_alive")):
		boss.set("hp", maxf(float(boss.get("hp")), float(boss.get("hp_max")) * hp_floor))
	return super(delta)


func run() -> void:
	for a: String in args:
		if a.begins_with("--x="):
			site.x = float(a.get_slice("=", 1))
		elif a.begins_with("--z="):
			site.z = float(a.get_slice("=", 1))
		elif a.begins_with("--hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--realm="):
			realm_i = int(a.get_slice("=", 1))
	(m.get("net") as Node).set("team_size", 4)
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	await tp(on_ground(site.x, site.z + 9.0), 0.0, 3.5)
	clear_mobs()
	var p0 := player.global_position
	var ri := int(Data.call("region_at", site.x, site.z))
	var pool: Array = Data.REGIONS[ri]["mobs"]
	var c := on_ground(site.x, site.z - 9.0)
	boss = spawn(int(Data.REGIONS[ri]["boss"]), c, false, 1.0)
	boss.set("hp_max", 1.0e13)      # 打不死（草原的狼王对元婴来说一下就没）：到「合力击杀」那一段再放开
	boss.set("hp", 1.0e13)
	hold(boss)
	await air_up()
	await wait(1.6)
	var allies: Array = rd.get("_allies")
	say("boss %s hp=%.0f allies=%d solids=%.1f" % [str(boss.get("display_name")), float(boss.get("hp")), allies.size(), solids_near(site.x, site.z, 20.0)])
	# ---- 1 对峙：从四人身后看大妖 ----
	var st1 := {}
	cam_fn(func(t: float) -> Dictionary:
		var u := ease_io(t / 3.4)
		var pc := player.global_position
		var bpz := boss.global_position if is_instance_valid(boss) else c
		return guard({"pos": pc + Vector3(lerpf(3.5, 2.0, u), lerpf(2.6, 1.8, u), lerpf(8.5, 7.0, u)), "look": pc.lerp(bpz, 0.6) + Vector3(0, 1.8, 0), "fov": lerpf(50.0, 46.0, u)}, st1))
	await frames(4)
	clip("d_ally_face")
	await wait(1.6)
	boss.set("_cd", 0.4)
	boss.set("_slam_cd", 2.0)
	boss.call("alert")
	var adds: Array = [boss]
	for i in 3:
		var a := PI * (0.25 + 0.25 * float(i))
		var mb := spawn(int(pool[i % pool.size()]), c + Vector3(cos(a) * 7.0, 0, -sin(a) * 5.0), false, 3.0)
		mb.call("alert")
		adds.append(mb)
	await wait(1.6)
	brawl([boss], 60.0, [[3.0, 0], [7.0, 2], [11.0, 1], [15.5, -1], [18.5, 3], [22.0, 0]])
	await wait(1.2)
	# ---- 2 环绕全景：四人围着大妖打 ----
	clip("d_ally_wide")
	orbit_g(boss, 13.0, 11.0, 6.0, 4.5, 0.5, 1.9, 8.5, 48.0, 46.0, 1.4, "lin", 0.3)
	await wait(8.5)
	# ---- 3 贴地仰拍 ----
	clip("d_ally_low")
	orbit_g(boss, 8.5, 7.5, 1.3, 1.9, 1.9, 3.4, 7.5, 50.0, 46.0, 1.8, "lin", 0.3)
	await wait(7.5)
	# ---- 4 合力击杀：遗藏炸开 ----
	clip("d_ally_kill")
	orbit_g(boss, 9.0, 11.5, 3.2, 5.0, 3.4, 4.3, 7.0, 46.0, 48.0, 1.4, "lin", 0.3)
	await wait(1.2)
	hp_floor = 0.0
	if alive(boss):
		boss.set("hp", 0.5)
	await wait_until(func() -> bool: return not alive(boss), 4.0)
	if alive(boss):
		say("fallback kill")
		boss.set("hp", 0.5)
		boss.call("air_hit", player, {"dmg": 1.0e12, "dir": Vector3(0, 0, -1), "heavy": true, "kb": 0.0, "stun": 0.3})
	say("boss dead=%s allies=%d" % [str(not alive(boss)), (rd.get("_allies") as Array).size()])
	await wait(4.0)
	clip_end()
