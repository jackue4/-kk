extends SceneTree
## 武器等级 → 技能开放 / 成长的表逻辑自检（2026-12-17，表在 scripts/weapon_xp/wx_skill.gd）。不开场景，纯查表 + 存档：
##   godot --headless --path . -s res://_tasks/weapon_xp/wx_skill_test.gd -- --unlock-test
## （带 --unlock-test：Profile 用测试存档、unlocks.gd 不默认全开；这里只改内存里的存档，不存盘）
## 打印 [wx-skill] 每项 PASS / FAIL，最后一行总计；有失败退出码 1。

const WX := preload("res://scripts/weapon_xp/wx.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")

var fails := 0
var passes := 0


func check(name: String, ok: bool, info := "") -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	print("[wx-skill] %s %s %s" % ["PASS" if ok else "FAIL", name, info])


func _set_wlv(id: String, l: int) -> void:
	var all: Variant = Profile.data().get("wxp", {})
	if not (all is Dictionary):
		all = {}
	(all as Dictionary)[id] = [l, 0.0]
	Profile.data()["wxp"] = all


func _init() -> void:
	Unl.force(-1)
	WxSk.force(-1)
	print("[wx-skill] 测试存档 %s  Unl 强制 %d" % [str(Profile.test_mode()), Unl._forced()])
	# ---- 开放 ----
	_set_wlv("fist", 1)
	_set_wlv("sword", 1)
	check("拳 Lv1：只有技能一", WxSk.slot_open("fist", 0) and not WxSk.slot_open("fist", 1) and WxSk.next_slot("fist") == 1)
	_set_wlv("fist", 4)
	check("拳 Lv4：技能二还锁着", not WxSk.slot_open("fist", 1))
	_set_wlv("fist", 5)
	check("拳 Lv5：技能二开、三没开", WxSk.slot_open("fist", 1) and not WxSk.slot_open("fist", 2) and WxSk.next_slot("fist") == 2)
	_set_wlv("fist", 15)
	check("拳 Lv15：四招全开", WxSk.slot_open("fist", 3) and WxSk.next_slot("fist") == -1)
	check("剑各算各的：拳 15、剑 1 → 剑只有技能一", WxSk.slot_open("sword", 0) and not WxSk.slot_open("sword", 1))
	check("锁着的提示「剑 Lv10 解锁」", WxSk.lock_text("sword", 2) == "剑 Lv10 解锁", WxSk.lock_text("sword", 2))
	# unlocks.gd 的技能二三四走武器（手里那把 = 存档的 weapon）
	Profile.data()["weapon"] = "sword"
	check("Unl.skill_open 看手里的剑", not Unl.skill_open(1) and Unl.skill_open(0))
	Profile.data()["weapon"] = "fist"
	check("Unl.skill_open 看手里的拳", Unl.skill_open(3) and Unl.has("skill4"))
	Profile.data()["weapon"] = "fajue"
	check("拿着法诀按拳算", Unl.skill_open(3))
	Profile.data()["weapon"] = "fist"
	var ids: Array = Unl.between(0, 90).map(func(e: Dictionary) -> String: return str(e["id"]))
	check("玩家等级的开放卡里没有技能二三四", not ids.has("skill2") and not ids.has("skill3") and not ids.has("skill4") and ids.has("skill1"), str(ids))
	check("Unl.lock_text(skill3) 写武器等级", Unl.lock_text("skill3") == "拳 Lv10 解锁", Unl.lock_text("skill3"))
	# ---- 成长 ----
	_set_wlv("fist", 1)
	check("Lv1 伤害 ×1、冷却 ×1、成长 0", is_equal_approx(WxSk.dmg_k("fist"), 1.0) and is_equal_approx(WxSk.cd_k("fist"), 1.0) and WxSk.grow_k("fist") == 0.0)
	_set_wlv("fist", 11)
	check("Lv11 伤害 ×1.10", is_equal_approx(WxSk.dmg_k("fist"), 1.10), str(WxSk.dmg_k("fist")))
	_set_wlv("fist", 20)
	check("Lv20 冷却 ×0.9、觉醒 +0", is_equal_approx(WxSk.cd_k("fist"), 0.9) and WxSk.awake_bonus("fist") == 0.0)
	_set_wlv("fist", 25)
	check("Lv25 觉醒 +3 秒", is_equal_approx(WxSk.awake_bonus("fist"), 3.0))
	_set_wlv("fist", 30)
	check("Lv30 伤害 ×1.29、冷却 ×0.8、成长 1", is_equal_approx(WxSk.dmg_k("fist"), 1.29) and is_equal_approx(WxSk.cd_k("fist"), 0.8) and is_equal_approx(WxSk.grow_k("fist"), 1.0))
	# ---- 阶段 / 飘字 ----
	check("阶段名", WxSk.stage_name(1) == "入门" and WxSk.stage_name(9) == "熟练" and WxSk.stage_name(30) == "极限")
	var t1 := WxSk.up_text("fist", 4, 5)
	check("跨阶飘字带招名", t1.contains("熟练") and t1.contains(WxSk.skill_name("fist", 1)) and WxSk.is_stage_up(4, 5), t1)
	var t2 := WxSk.up_text("sword", 5, 6)
	check("普通升级飘字写伤害", t2 == "剑 Lv.6　技能伤害 +5%" and not WxSk.is_stage_up(5, 6), t2)
	var t3 := WxSk.up_text("fist", 9, 15)
	check("一下跨两阶都写上", t3.contains("技能三") and t3.contains("技能四") and t3.contains("专精"), t3)
	check("法诀只报等级", WxSk.up_text("fajue", 2, 3) == "法诀 Lv.3")
	# ---- 强制 ----
	WxSk.force(10)
	check("--wpn-lv / force：所有武器当成 10 级", WxSk.lv("sword") == 10 and WxSk.slot_open("sword", 2) and not WxSk.slot_open("sword", 3))
	WxSk.force(-1)
	_set_wlv("sword", 1)
	Unl.force(9999)
	check("全开（教学场）当满级", WxSk.lv("sword") == WX.MAX_LV and WxSk.slot_open("sword", 3) and Unl.skill_open(3))
	Unl.force(-1)
	check("还原后跟存档", WxSk.lv("sword") == 1)
	# ---- 节奏（只用一把、每只 10 点） ----
	var acc := 0
	var at: Dictionary = {}
	for l in range(1, WX.MAX_LV):
		acc += WX.need(l)
		if [4, 9, 14, 19, 29].has(l):
			at[l + 1] = acc / 10
	print("[wx-skill] 只练一把要杀几只普通怪：Lv5 %d / Lv10 %d / Lv15 %d / Lv20 %d / Lv30 %d" % [at[5], at[10], at[15], at[20], at[30]])
	print("[wx-skill] 总计 失败 %d 项（通过 %d 项）" % [fails, passes])
	quit(0 if fails == 0 else 1)
