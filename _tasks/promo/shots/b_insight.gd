extends "res://_tasks/promo/shots/b_common.gd"
## 带 HUD 的真实游玩：一群小怪 → 一招清场 → 心得光点飞到身上、头顶「心得 +N」、信息牌滚数 → 修为精进（升级提示 + 战力变化）。
## 片段 b_insight（跟随机位，界面全开）。

func setup_profile() -> void:
	# 存档对齐到结丹一层（局内修为就是存档里的：升级提示按存档的等级算）
	var d: Dictionary = Profile.call("data")
	d["realm"] = 2
	d["lv"] = 7
	d["xp"] = 0.0


func run() -> void:
	libs()
	set_realm(2)
	await enter_level("mulan")
	var sp := spot("plaza")
	var yaw := float(sp[2])
	await goto(float(sp[0]), float(sp[1]), yaw)
	var R: Node = rd()
	for mm: Variant in (R.get("_mobs") as Array).duplicate():
		if is_instance_valid(mm) and (mm as Node3D).global_position.distance_to(player.global_position) < 90.0:
			(mm as Node).queue_free()
	var f := fwd_of(yaw)
	var s := right_of(yaw)
	var Data: GDScript = load("res://scripts/raid_data.gd")
	var pool: Array = (Data.get("REGIONS") as Array)[0]["mobs"]
	var mobs: Array = []
	for i in 6:
		var ang := deg_to_rad(-75.0 + 30.0 * float(i))
		var q: Vector3 = player.global_position + (f * cos(ang) + s * sin(ang)) * (4.6 + 1.2 * float(i % 2))
		q.y = float(R.call("_ground", q.x, q.z))
		var mob: Node3D = R.call("_spawn_mob", int(pool[i % pool.size()]), 0, q, i == 2)
		(R.get("_mobs") as Array).append(mob)
		mobs.append(mob)
	cam.call("snap", yaw + 0.3, -0.24, 7.6)
	await wait(1.6)
	clip("b_insight")
	await wait(0.8)
	for mob: Node3D in mobs:
		if is_instance_valid(mob):
			mob.set("hp", 1.0)
	var kit: Node = player.get("kit")
	kit.call("press", 3)      # 镇岳 R「震岳」：身周 7 米一圈震波
	await wait(1.3)
	var left := 0
	for mob: Variant in mobs:
		if is_instance_valid(mob) and bool((mob as Node).call("is_alive")):
			left += 1
			(mob as Node).set("hp", 0.5)
			(mob as Node).call("receive_hit", player, {"dmg": 8.0, "dir": f, "heavy": true, "kb": 0.5})
	say("技能后还活着 %d 只（补刀）  心得 %.1f" % [left, float(R.get("insight"))])
	await wait(2.6)
	# 修为精进：正好补满这一级
	var Prog: GDScript = load("res://scripts/progression.gd")
	var need := float(Prog.call("xp_need", int(R.get("lv")))) - float(R.get("xp")) + 1.0
	R.call("add_exp", maxf(need, 1.0))
	say("升级后 Lv.%d" % int(R.get("lv")))
	await wait(3.6)
	clip_end()
