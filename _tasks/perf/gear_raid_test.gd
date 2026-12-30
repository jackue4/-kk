extends Node
## 只供自检入口按需加载，移到开发目录避免随正式包常驻分发。
## 2026-12-10 装备系统局内自检（main.gd 自检表 `-- --gear-test`，要渲染：run_hidden 起，约 40 秒；截图 _shots/preview/gear_raid_*.jpg）：
##   穿一套 4 件突击 + 1 件进涩谷 → 局内装备 / 套装生效；背包里塞一件未鉴定、一件鉴定过的 → 打开背包截图、未鉴定的没有「穿上」；
##   打 400 下算暴击率；陨落 → 穿着的 5 件不丢、背包里鉴定过的退回仓库、未鉴定的丢；回主城。末行 RESULT 后退出。
## 用自己的测试存档：一起带 `--profile-tag=gear`（几个会话同时跑自检时别清了别人的）。故意不写 class_name。

const Gear := preload("res://scripts/gear/gear.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var m: Node
var arg := ""
var _fails := 0
const TAG := "[gear-test]"


func _ready() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	print("%s %s %s" % [TAG, "OK " if cond else "BAD", what])


func _run() -> void:
	if m == null:
		m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	await _go()
	print("%s RESULT %s（%d 项不对）" % [TAG, "PASS" if _fails == 0 else "FAIL", _fails])
	await _secs(0.5)
	get_tree().quit(0 if _fails == 0 else 1)


func _go() -> void:
	# 穿一套：突击 4 件（徽章 / 手套 / 腕表 / 核心，满级传说）+ 一件精良护目镜
	var d := Profile.data()
	d["gear"] = []
	for sl: String in ["badge", "glove", "watch", "core"]:
		var it := Gear.make_identified(4, sl, "assault", 1)
		Gear.add_exp(it, 999999)
		(d["gear"] as Array).append(it)
	(d["gear"] as Array).append(Gear.make_identified(1, "goggle", "", 1))
	Profile._tidy_worn()
	Profile.save()
	_ok(Profile.gear().size() == 5, "进图前穿着 5 件")
	var ok := bool(m.call("enter_from_sky", "city"))
	_ok(ok, "enter_from_sky(city) 放行")
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var lv0: Variant = m.get("level")
		if lv0 != null and is_instance_valid(lv0) and str((lv0 as Node).name) == "City" and not bool(m.get("_switching")):
			break
	var lv: Node = m.get("level")
	_ok(lv != null and str(lv.name) == "City", "进了涩谷（%.1f 秒）" % t)
	if lv == null:
		return
	await _secs(2.0)
	var raid: Node = lv.get("raid")
	_ok(raid != null and bool(raid.get("running")), "涩谷挂着局内循环")
	if raid == null:
		return
	var fx: Dictionary = raid.get("fx")
	_ok((raid.get("gear") as Array).size() == 5, "局内穿着 5 件")
	_ok(Gear.has4(fx, "assault"), "突击 4 件生效：set4=%s" % str(fx.get("set4", [])))
	print("%s     局内属性：攻 +%.0f%% 守 %.0f%% 暴击 %.1f%% / %.0f%%" % [TAG, float(fx["atk"]) * 100.0, float(fx["guard"]) * 100.0,
			float(fx["crit_rate"]) * 100.0, float(fx["crit_dmg"]) * 100.0])
	var player: Node = m.get("player")
	_ok(is_equal_approx(float(player.get_meta("gear_mp_k", 0.0)), 1.0 + float(fx["energy"])), "能量回复挂到主角 meta 上")
	# 2026-12-10 EQ-02：地上的装备 = 部位模型 + 品质染色。在主角前方 6 米抛五件（五个部位 × 普通 ~ 传说），落稳后拍一张
	var cam3: Camera3D = get_viewport().get_camera_3d()
	var fwd := Vector3.FORWARD
	if cam3 != null:
		fwd = -cam3.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var at: Vector3 = (player as Node3D).global_position + fwd * 6.0
	var drops: Array = []
	var gd: GDScript = load("res://scripts/gear/gear_defs.gd")
	for q in 5:
		drops.append(Gear.make(q, str(gd.SLOTS[q]), "" if q < 2 else str(gd.SET_IDS[q]), 3))
	var pk0 := (raid.get("_pickups") as Array).size()
	raid.call("spill", at + Vector3.UP * 0.9, drops, at)
	await _secs(2.6)
	var dyed := 0
	for pk: Variant in raid.get("_pickups"):
		if not is_instance_valid(pk) or str(((pk as Node).get("item") as Dictionary).get("kind", "")) != "gear":
			continue
		for mi: MeshInstance3D in (pk as Node).find_children("*", "MeshInstance3D", true, false):
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
				if mat != null and mat.albedo_texture != null and mat.albedo_texture.resource_path.contains("gear_") and mat.albedo_texture.resource_path.contains("_q"):
					dyed += 1
	_ok((raid.get("_pickups") as Array).size() - pk0 == 5, "抛出 5 件装备掉落")
	_ok(dyed >= 5, "地上的装备换成了部位模型 + 品质染色贴图（%d 件）" % dyed)
	await m.call("_shot", "gear_raid_drops")
	# 暴击率：同一下打 400 次（PvE，没目标 = 突击 4 件不算）
	var crits := 0
	for i in 400:
		raid.call("player_dmg_vs", 10.0, null)
		if Gear.crit_flag:
			crits += 1
	var cr := float(crits) / 4.0
	print("%s     400 下暴击 %d 次（%.1f%%，应约 %.1f%%）" % [TAG, crits, cr, float(fx["crit_rate"]) * 100.0])
	_ok(absf(cr - float(fx["crit_rate"]) * 100.0) < 6.0, "暴击率对得上")
	# 背包：一件未鉴定、一件鉴定过的
	var unid := Gear.make(3, "core", "chant", 3)
	var known := Gear.make_identified(2, "watch", "homebound", 1)
	var bag: Array = raid.get("bag")
	bag.append(unid)
	bag.append(known)
	var acts_u: Array = raid.call("bag_actions", bag.size() - 2)
	var acts_k: Array = raid.call("bag_actions", bag.size() - 1)
	_ok(not acts_u.has("equip"), "未鉴定的不能穿：%s" % str(acts_u))
	_ok(acts_k.has("equip"), "鉴定过的能穿：%s" % str(acts_k))
	var hud: Node = raid.get("hud")
	hud.call("toggle_bag")
	await _secs(0.8)
	await m.call("_shot", "gear_raid_bag")
	hud.call("toggle_bag")
	await _secs(0.4)
	# 陨落
	(player.get("melee") as Node).set("hp", 0.0)
	await _secs(0.6)
	_ok(bool(raid.get("_dying")), "气血打空 → 陨落")
	await _secs(4.5)
	_ok((raid.get("gear") as Array).size() == 5, "陨落后局内还穿着 5 件")
	_ok(Profile.gear().size() == 5, "存档里穿着的 5 件没丢")
	_ok(Profile.find_uid("stash", str(known["uid"])) >= 0, "背包里鉴定过的那件退回了仓库")
	_ok(Profile.find_uid("stash", str(unid["uid"])) < 0, "未鉴定的那件丢了")
	await m.call("_shot", "gear_raid_respawn")
	m.call("_return_to_hall")
	t = 0.0
	while t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if m.get("level") == null and not bool(m.get("_switching")):
			break
	_ok(m.get("level") == null, "回到主城")
	_ok(Profile.gear().size() == 5, "回主城后还穿着 5 件")
	# 直接 _return_to_hall（不走传送阵）时存档里的 live 留着、洞府照旧锁到下次开机归还——常驻世界原来就这样，这里只打印
	print("%s     回主城后 in_raid=%s（不走传送阵出图时原本就留着 live）" % [TAG, Profile.in_raid()])
