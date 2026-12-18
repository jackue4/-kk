extends RefCounted
## TB-LT 遗藏自检（`--ttb=loot [--realm=4]`，tb_selftest.gd 转过来）：打死烛阴 → 爆一地 → 入库对账 → 挨个走过去捡完；
## 再按领域者 / 支配者 / 规则者各掷 8 场，打印件数 / 等级 / 品质。故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const TbLoot := preload("res://scripts/tt_boss/tb_loot.gd")


func run(t: Node) -> void:
	var dir: Node = t.get("dir")
	var player: Player = t.get("player")
	var level: Node3D = dir.get("level")
	var realm := int(t.call("_argf", "realm", 4.0))
	_as(player, realm)
	await t.call("_wait_fight")
	var boss: Node3D = dir.get("boss")
	var d := Profile.data()
	var st0 := (d["stash"] as Array).size()
	var ls0 := Profile.lingshi()
	var sh0 := InhStore.shard_total()
	var k0 := int(Profile.stats().get("kills", 0))
	var x0 := [Profile.lv(), float(d["xp"])]
	boss.call("_die")
	var w := 0.0
	while int(dir.get("state")) != 3 and w < 40.0:
		await t.get_tree().process_frame
		w += t.get_process_delta_time()
	t.call("_check", int(dir.get("state")) == 3, "打赢")
	# 2026-12-15 起先演场景复原（boss_kit/bk_restore.gd），演完才爆
	w = 0.0
	while level.get_node_or_null("TbLoot") == null and w < 15.0:
		await t.get_tree().process_frame
		w += t.get_process_delta_time()
	var loot: Node3D = level.get_node_or_null("TbLoot")
	t.call("_check", loot != null, "复原完爆了遗藏（打赢后 %.1f 秒）" % w)
	if loot == null:
		return
	var all: Array = loot.get("items_all")
	var bk: Dictionary = loot.get("booked")
	var gear := 0
	var epic := 0
	for it: Dictionary in all:
		if str(it["kind"]) == "gear":
			gear += 1
			epic += 1 if int(it["tier"]) >= 3 else 0
	t.call("_check", gear >= 12 and epic >= 1, "装备 %d 件（≥ 12），史诗起 %d 件（≥ 1）" % [gear, epic])
	t.call("_check", Profile.realm() != realm or int(loot.get("lv")) >= realm * 10 + 1 and int(loot.get("lv")) <= realm * 10 + 10, "等级 Lv%d 在段位 %d 里" % [int(loot.get("lv")), realm])
	var st1 := (d["stash"] as Array).size()
	t.call("_check", st1 - st0 == int(bk["stash"]) and Profile.lingshi() - ls0 == int(bk["sold_value"]), "仓库 +%d，折灵石 %d 件 +%d" % [st1 - st0, int(bk["sold"]), Profile.lingshi() - ls0])
	t.call("_check", int(bk["stash"]) + int(bk["sold"]) + int(bk["inh"]) + int(bk["fj"]) == all.size(), "一件不漏：共 %d 件 %s" % [all.size(), bk])
	t.call("_check", InhStore.shard_total() > sh0, "传承碎片 +%d" % (InhStore.shard_total() - sh0))
	t.call("_check", float(loot.get("xp_got")) > 0.0 and int(Profile.stats()["kills"]) == k0 + 1, "修为 +%.0f（Lv %s → %d），击杀 +1" % [float(loot.get("xp_got")), x0, Profile.lv()])
	await t.call("_secs", 1.6)
	var bad := 0
	var pks: Array = (loot.get("_pk") as Array).duplicate()
	for pk: Node3D in pks:
		if is_instance_valid(pk) and (bool(level.call("solid_at", pk.global_position + Vector3.UP)) or absf(pk.global_position.y - float(level.call("ground", pk.global_position.x, pk.global_position.z))) > 0.6):
			bad += 1
	t.call("_check", bad == 0, "落点都在能站的地面上（埋住 / 悬空 %d）" % bad)
	# 站到遗藏外面看一眼
	var c: Vector3 = (pks[pks.size() - 1] as Node3D).global_position if not pks.is_empty() else player.global_position
	var out := Vector3(player.global_position.x - c.x, 0.0, player.global_position.z - c.z).normalized()
	_put(level, player, c + out * 20.0)
	var cam: CameraRig = dir.get("cam")
	cam.snap(atan2(out.x, out.z), -0.25, 9.0)
	await t.call("_secs", 4.6)
	await t.call("_shot", "loot_ground")
	var shot := false
	for pk: Variant in pks:
		if is_instance_valid(pk) and (loot.get("_pk") as Array).has(pk):
			_put(level, player, (pk as Node3D).global_position)
			await t.call("_secs", 0.3)
			if not shot and int(loot.get("n_picked")) >= 18:
				shot = true
				await t.call("_shot", "loot_pick")
	var w2 := 0.0
	while not (loot.get("_pk") as Array).is_empty() and w2 < 8.0:
		await t.call("_secs", 0.1)
		w2 += 0.1
	t.call("_check", int(loot.get("n_picked")) == all.size(), "走一圈全捡到 %d / %d" % [int(loot.get("n_picked")), all.size()])
	# 仓库塞满 + 差一点升段位：多的折灵石，段位当场跟上
	Profile.data()["realm"] = 4
	Profile.set_cult(50, Prog.xp_need(50) - 10.0)
	player.set_realm(4, false)
	var stash: Array = Profile.data()["stash"]
	stash.clear()
	for i in Profile.STASH_CAP - 5:
		stash.append(Profile.Gear.make(2, "", "", 45))
	var ls1 := Profile.lingshi()
	var l2 := TbLoot.new()
	l2.level = level
	l2.player = player
	l2.cam = cam
	level.add_child(l2)
	l2.drop(c, "烛阴")
	var b2: Dictionary = l2.booked
	t.call("_check", int(b2["sold"]) > 0 and Profile.stash_slots() <= Profile.STASH_CAP and Profile.lingshi() - ls1 == int(b2["sold_value"]),
			"仓库满：%d / %d 格，%d 件折 %d 灵石" % [Profile.stash_slots(), Profile.STASH_CAP, int(b2["sold"]), int(b2["sold_value"])])
	var kept := 9
	for i in range(Profile.STASH_CAP - 5, stash.size()):
		kept = mini(kept, int((stash[i] as Dictionary).get("tier", 0)))
	t.call("_check", kept >= 2, "仓库满时留下的是好东西（最低品质 %d）" % kept)
	await t.call("_secs", 1.0)
	t.call("_check", Profile.realm() == 5 and player.realm_idx == 5, "Lv50 满修为打赢 → 段位 %d / 主角 %d（Lv%d）" % [Profile.realm(), player.realm_idx, Profile.lv()])
	l2.queue_free()
	# 各段位掷几场看分布
	for r: int in [2, 4, 5, 6, 8]:
		_as(player, r)
		var q := [0, 0, 0, 0, 0]
		var n := 0
		var xs := 0.0
		var need := Prog.realm_total(r)
		var lvv := 0
		for i in 8:
			_as(player, r)
			(Profile.data()["stash"] as Array).clear()
			var l := TbLoot.new()
			l.level = level
			l.player = player
			l.cam = cam
			level.add_child(l)
			n += l.drop(boss.global_position if is_instance_valid(boss) else c, "烛阴")
			lvv = l.lv
			xs += l.xp_got
			for it: Dictionary in l.items_all:
				if str(it["kind"]) == "gear":
					q[int(it["tier"])] = int(q[int(it["tier"])]) + 1
			l.set_process(false)
			l.queue_free()
			await t.get_tree().process_frame
		print("[ttb] 段位 %d：Lv%d，每场 %.1f 件，装备品质（白绿蓝紫金，每场）%s，修为 = 本段位总量的 %.2f%%" % [r, lvv, float(n) / 8.0,
				q.map(func(v: int) -> float: return float(v) / 8.0), xs / 8.0 / need * 100.0])


func _as(player: Player, r: int) -> void:
	Profile.data()["realm"] = r
	Profile.set_cult(r * 10 + 5, 0.0)
	player.set_realm(r, false)


func _put(level: Node3D, player: Player, p: Vector3) -> void:
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 0.5)) + 0.05, p.z)
	player.velocity = Vector3.ZERO
