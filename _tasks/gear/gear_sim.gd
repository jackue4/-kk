extends SceneTree
## 装备系统数据层自检（无界面）：godot --headless --path . -s res://_tasks/gear/gear_sim.gd
## 掉落品质分布、鉴定、强化到满、属性汇总、老法宝迁移、存档读写（用 path_override 的临时档，不碰玩家的档）

const Gear := preload("res://scripts/gear/gear.gd")
const GD := preload("res://scripts/gear/gear_defs.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var fails := 0


func ok(c: bool, msg: String) -> void:
	if not c:
		fails += 1
		print("[gear-sim] FAIL ", msg)


func _init() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	# 1. 掉落品质分布：各来源 × 几个段位，抽 20000 次对表
	for src: String in ["mob", "elite", "boss"]:
		for band in [0, 2, 8]:
			var cnt := [0, 0, 0, 0, 0]
			for i in 20000:
				cnt[Gear.roll_q(src, band, r)] += 1
			var row: Array = GD.Q_TABLE[src][band]
			var line := ""
			for q in 5:
				var got := float(cnt[q]) / 200.0
				line += "%s %.1f/%.1f  " % [GD.Q_NAMES[q], got, float(row[q])]
				ok(absf(got - float(row[q])) < 1.2, "%s 段 %d %s 偏差大" % [src, band, GD.Q_NAMES[q]])
			print("[gear-sim] %-5s 段%d  %s" % [src, band, line])
	# 2. 造 + 鉴定
	var n4 := 0
	for i in 2000:
		var it := Gear.make(4, "", "", 20, false, r)
		ok(Gear.unid(it), "新造的应未鉴定")
		Gear.identify(it, r)
		ok(not Gear.unid(it) and str(it["main"]) != "", "鉴定后有主词条")
		var keys := {}
		for sb: Dictionary in it["subs"]:
			ok(not keys.has(sb["k"]) and sb["k"] != it["main"], "副词条重复 / 和主词条相同")
			keys[sb["k"]] = true
		if (it["subs"] as Array).size() == 4:
			n4 += 1
	print("[gear-sim] 传说初始 4 条：%.1f%%（应约 20%%）" % (n4 / 20.0))
	ok(absf(n4 / 20.0 - 20.0) < 3.5, "传说 4 条比例")
	# 3. 强化到满：副词条 4 条 + 成长 5 次
	var lg := Gear.make_identified(4, "goggle", "assault", 20, r)
	var n0 := (lg["subs"] as Array).size()
	var evs := Gear.add_exp(lg, 999999, r)
	ok(Gear.lv(lg) == 20, "传说满级 20")
	ok(evs.size() == 5, "传说成长 5 次（实际 %d）" % evs.size())
	var rolls := 0
	for sb: Dictionary in lg["subs"]:
		rolls += (sb["r"] as Array).size()
	ok(rolls == n0 + 5, "副词条次数 = 初始 + 5")
	print("[gear-sim] 满级传说：", Gear.desc(lg))
	var tot := 0
	for a in 20:
		tot += Gear.exp_need(4, a)
	print("[gear-sim] 传说 0→20 经验 %d（应 27000）" % tot)
	ok(tot == 27000, "传说总经验")
	# 4. 一套 5 件满级传说突击：属性
	var set5: Array = []
	for sl: String in GD.SLOTS:
		var it := Gear.make_identified(4, sl, "assault", 20, r)
		Gear.add_exp(it, 999999, r)
		set5.append(it)
	var f := Gear.fx(set5, 20)
	print("[gear-sim] 五件满级传说突击（同级）：攻 +%.0f%% 守 %.0f%% 暴击 %.1f%% 暴伤 %.0f%% 套装 %s / %s" % [float(f["atk"]) * 100.0,
		float(f["guard"]) * 100.0, float(f["crit_rate"]) * 100.0, float(f["crit_dmg"]) * 100.0, str(f["set2"]), str(f["set4"])])
	ok((f["set4"] as Array).has("assault"), "突击 4 件")
	var f_hi := Gear.fx(set5, 60)
	ok(float(f_hi["atk"]) < float(f["atk"]), "高等级时低等级装备的固定值变弱")
	# 5. 老法宝迁移
	var old := {"kind": "gear", "name": "青钢盾", "tier": 2.0, "fx": "guard", "amt": 17.0, "value": 500.0}
	Gear.fix(old, 9)
	ok(int(old["gv"]) == Gear.GV and str(old["slot"]) == "badge" and str(old["set"]) == "bulwark" and not Gear.unid(old), "老法宝迁移")
	print("[gear-sim] 老「青钢盾」→ ", Gear.desc(old))
	# 6. 存档：穿戴 / 换下 / 死亡规则 / 强化 / 鉴定
	Profile.path_override = "user://gear_sim_profile.json"
	if FileAccess.file_exists(Profile.path_override):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.path_override))
	var d := Profile.data()
	d["stash"] = []      # 无界面跑时会读到老仓库文件（只读），这里从空仓库开始
	d["gear"] = []
	d["lv"] = 30
	d["lingshi"] = 999999
	var g1 := Gear.make_identified(3, "glove", "ironfist", 10, r)
	var g2 := Gear.make_identified(4, "glove", "assault", 12, r)
	var u1 := Gear.make(3, "core", "chant", 12, false, r)
	Profile.stash().append_array([g1, g2, u1])
	ok(Profile.equip(0) == "", "穿手套 1")
	ok(Profile.gear().size() == 1 and Profile.stash().size() == 2, "穿上后仓库少一件")
	ok(Profile.equip(0) == "", "换手套 2")
	ok(Profile.gear().size() == 1 and str(Profile.gear()[0]["uid"]) == str(g2["uid"]), "同部位换下")
	ok(Profile.equip(Profile.find_uid("stash", str(u1["uid"]))) != "", "未鉴定不能穿")
	# 死亡：穿着的不丢、背包里鉴定过的退回、未鉴定的丢
	var lo := Profile.begin_raid()
	var bag: Array = [Gear.make(2, "watch", "", 8, false, r), Gear.make_identified(1, "badge", "", 8, r)]
	var res := Profile.end_raid(false, bag, [], lo["gear"], 0)
	ok(Profile.gear().size() == 1, "死了穿着的不丢")
	ok(int(res["kept"]) == 1 and int(res["lost_unid"]) == 1, "死亡：鉴定过的退回 1、未鉴定的丢 1（%s）" % str(res))
	# 撤离：普通 / 精良自动鉴定
	lo = Profile.begin_raid()
	var bag2: Array = [Gear.make(0, "", "", 5, false, r), Gear.make(1, "", "", 5, false, r), Gear.make(3, "", "", 5, false, r)]
	res = Profile.end_raid(true, bag2, [], lo["gear"], 0)
	ok(int(res["ident"]) == 2, "撤离自动鉴定 2 件（%s）" % str(res))
	var ac := Profile.identify_all_cost()
	print("[gear-sim] 仓库未鉴定 %d 件，鉴定要 %d" % [int(ac[0]), int(ac[1])])
	ok(Profile.identify_all() == "", "一键鉴定")
	# 强化：身上的手套吃仓库里的材料
	var feed := Profile.enhance_auto("gear", 0)
	var pv := Profile.enhance_preview("gear", 0, feed)
	var n_before := Profile.stash().size()
	var er := Profile.enhance("gear", 0, feed)
	print("[gear-sim] 强化：材料 %d 件 经验 %d 花 %d → Lv %d→%d 成长 %s" % [feed.size(), int(pv["exp"]), int(pv["cost"]), int(er["from"]), int(er["to"]),
		str((er["evs"] as Array).map(func(e: Dictionary) -> String: return Gear.ev_text(Profile.gear()[0], e)))])
	ok(str(er["err"]) == "" and Profile.stash().size() == n_before - feed.size(), "强化吃材料")
	# 存读档
	Profile.save()
	Profile._d = {}
	ok(Profile.gear().size() == 1 and int(Profile.gear()[0]["lv"]) == int(er["to"]), "存读档后强化等级还在")
	# 7. 掉落（raid_items.roll）
	var gears := 0
	for i in 200:
		for it: Dictionary in Items.roll(4, 1, r, 1.4, 1.0):
			if Gear.is_gear(it):
				gears += 1
				ok(Gear.unid(it) and Gear.q_of(it) >= 2, "首领掉的装备 ≥ 稀有、未鉴定")
	print("[gear-sim] 区域五首领 200 次掉了 %d 件装备" % gears)
	print("[gear-sim] 图标名：", Items.icon_name(g2), " / ", Items.badge(g2))
	print("[gear-sim] %s，失败 %d 项" % ["通过" if fails == 0 else "没通过", fails])
	quit(1 if fails > 0 else 0)
