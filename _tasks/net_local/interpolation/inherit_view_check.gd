extends SceneTree
## 同一份 JSON 先走房间恢复门，再驱动桌面和触屏。显示正确也不能替代房间的技能许可。

const Sync := preload("res://scripts/net_v2/sync.gd")
const ClientHud := preload("res://scripts/hud.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")


class Pad:
	extends "res://scripts/touch_controls.gd"

	func _size() -> Vector2:
		return Vector2(1600, 900)


var sync := Sync.new()
var checks := 0
var errors := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("本命资源 " + label)


func open(rid: int) -> void:
	check(sync.baseline({"recoveryId": rid, "selfEntityId": 0, "baselineTick": 10, "tickMs": 50,
			"entityCount": 1, "combat": true, "lastReceivedInputSeq": 1,
			"actors": [{"id": 0, "incarnation": 42}]}, PackedFloat32Array([0, 0, 1, 0])), "同代基线")
	sync.control("state", {"state": "ready"})


func _initialize() -> void:
	var meter := sync.inherit_view
	open(7)
	var skills := {"aw": 1, "slots": [0, 180, 2, 40, 80, 2, 0, 0, 18, 0, 90, 4], "fuel": [32, 80]}
	var row := {"id": "hualong", "lv": 10, "time": [240, 300, 0, 0], "skills": skills}
	var msg := {"recoveryId": 7, "tick": 15, "hp": 80, "mp": 10, "inherit": "hualong", "awake": 10,
			"forced": {"active": true, "air": true, "start": 12},
			"ride": {"phase": "ready", "yaw": 0.5, "pitch": -0.1, "fire": [21, 0]}, "inheritInfo": row}
	check(sync.raid_state(JSON.parse_string(JSON.stringify(msg))), "本人完整包")
	check(meter.active and meter.fruit_t == 12.0 and is_equal_approx(meter.ratio(), 0.8), "变身倒计时")
	check(meter.skill_info(0).aw and not meter.skill_info(1).aw, "觉醒一栏")
	check(meter.attack_ticks == 21 and is_equal_approx(meter.skill_info(0).energy, 0.4), "两口独立火量")
	check(not meter.skill_info(2).ready and meter.skill_info(3).ready, "分别检查蓝量与冷却")
	# 只建原控制器的界面组件，不进树启动单机行为。带着法诀也应能显出本命 Z。
	var p := Player.new()
	p.st = Player.St.AIR
	p.hero_id = "yujian"
	p.weapon = "fajue"
	p.kit = Node.new()
	p.air = preload("res://scripts/air_melee.gd").new()
	p.air.player = p
	p.air.awake_t = 10
	p.add_child(p.kit)
	p.add_child(p.air)
	var hud := ClientHud.new()
	hud.room_meter = meter
	hud.font = ThemeDB.fallback_font
	hud._build_air()
	hud._pf14g_reset()
	hud._refresh_hero_skills(p, meter, 140, 0, Color.WHITE)
	check(hud._sk_box[1].visible and hud._sk_name[1].text.begins_with(Defs.skill_row("hualong", 1).name), "桌面 Z 不被御剑覆盖")
	check(hud._sk_cd[1].size.y == 23.0 and hud._fr_name.text.contains("12s"), "桌面回转与剩余秒")
	check(hud._sk_en[0].visible and hud._sk_name[0].text.contains("1.6s"), "桌面 E 余火")
	var pad := Pad.new()
	pad.player = p
	pad.room_navigation = true
	pad.room_combat = true
	pad.room_meter = meter
	pad.room_inherit = "hualong"
	check(pad._btn_state("art") == Vector2(0.5, 0.0) and pad._cd_secs("art") == 2.0, "触摸 Z 继承同一时钟")
	for i in pad.BUTTONS.size():
		if pad.BUTTONS[i].id == "weapon":      # 2026-12-22 果实并进切换键：变身中切换键上写剩余秒数
			check(pad._btn_look(i).get("num") == "12", "触屏切换键显示变身剩余秒数")
	check(not sync.raid_state(msg) and meter.active, "重复不能改状态")
	open(8)
	check(not meter.active and meter.attack_ticks == -1, "旧轮停喷")
	check(not sync.raid_state(msg) and not meter.active, "上轮包不能覆盖")
	msg.recoveryId = 8
	check(sync.raid_state(msg) and meter.active, "同代恢复")
	msg.tick = 16
	msg.inherit = ""
	msg.inheritInfo = {"id": "hualong", "time": [0, 700, 630, 10]}
	check(sync.raid_state(msg) and not meter.active and meter.weak_t > 0 and meter.skill_info(0).is_empty(), "退场只保留冷却")
	hud._refresh_fruit(p, 16, 0)
	check(hud._fr_name.text == "虚弱" and is_equal_approx(meter.cd_ratio(), 0.9), "虚弱期")
	pad.room_inherit = ""
	check(is_equal_approx(pad._btn_state("fruit").x, 0.9) and pad._cd_secs("fruit") == 31.5, "果键退场回转")
	msg.tick = 17
	msg.erase("inheritInfo")
	check(sync.raid_state(msg) and meter.id == "" and sync.has_transform, "旧包保留输入能力但清资源")
	msg.inherit = "hualong"
	for invalid: Variant in [null, [], {}, {"id": "bad", "time": [1, 2, 3, 4]}]:
		msg.tick += 1
		msg.inheritInfo = invalid
		check(sync.raid_state(msg) and meter.id == "", "无效资源不能影响生命包")
	msg.inheritInfo = row
	msg.tick += 1
	skills.fuel = [81, 80]
	check(sync.raid_state(msg) and meter.id == "", "超池上限")
	skills.fuel = [20, 80]
	msg.tick += 1
	skills.slots[0] = -1
	check(sync.raid_state(msg) and meter.id == "", "非法冷却")
	skills.slots[0] = 0
	msg.tick += 1
	check(sync.raid_state(msg) and meter.active, "合法包恢复")
	msg.hp = 0
	msg.tick += 1
	check(sync.raid_state(msg) and meter.id == "", "死亡清理")
	# 各本命使用实际静态定义；仅切换展示用的已解锁版本，不能因未加载技能控制器显示旧兵器。
	for id: String in Sync.INHERITS:
		var data := {"aw": 0, "slots": skills.slots}
		if id == "hualong":
			data["fuel"] = [60, 60]
		if id == "zhusha_pilidan" or id == "jingang_fozhang":
			data["charges"] = [2, 3]
		meter.receive({"id": id, "lv": 10, "time": [1, 300, 0, 0], "skills": data}, id, false, null, 20, Sync.INHERITS)
		check(meter.active and meter.id == id and meter.display_name() != "", "本人名称 " + id)
		for i in 4:
			check(meter.skill_info(i).name == Defs.skill_row(id, i).name, "槽名 " + id)
		if id == "zhusha_pilidan" or id == "jingang_fozhang":
			check(meter.skill_charges(0) == Vector2i(2, 3), "朱砂逐发与金刚掌数")
		# 只读本人条，不由客户端重建离火消耗、雷矢段位或实际锁定目标。
		var extra := {"id": id, "lv": 10, "time": [100, 300, 0, 0], "skills": data, "gauge": [750, 0]}
		meter.receive(extra, id, false, null, 20, Sync.INHERITS)
		if id in ["lihuo_hulu", "leishen_zeus"]:
			check(meter.attack_ring == 0.75 and meter.ring_color() != Color.WHITE, "攻键量条 " + id)
		elif id in ["canghai_mingzhu", "xuantie_benleiquan", "baixiao_yufeng"]:
			check(meter.skill_info(1 if id == "baixiao_yufeng" else 0).energy == 0.75, "专属能量格 " + id)
		else:
			check(meter.attack_ring == -1.0, "其他本命清除旧攻键圈 " + id)
	sync.clear()
	pad.free()
	hud.free()
	p.free()
	print("PF59 INHERIT VIEW checks=", checks, " errors=", errors)
	quit(0 if errors == 0 else 1)
