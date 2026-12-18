extends RefCounted
## 搜打撤三档改造的自检：`-- --raid-shot --raid-econ [--touch]`（要渲染：run_hidden 起，约 3 分钟；截图 _shots/preview/raid_e*.jpg）。
## 用的是自检专用存档（raid_profile.gd 的 TEST_PATH，每次开机清空），不碰玩家的档。按顺序：
##   1 坊市 / 储物的存档操作      2 洞府两页截图
##   2b 老存档：丹 / 破境丹 / 残片折灵石；卡在老瓶颈、攒着结转修为的档读进来按新规则升上去
## 2026-12-10 木兰草原下线：原来的 3~8（进图搜点、自动突破、时间线、破界符撤离、困死）都在木兰草原里跑，跟着删了；
## 涩谷里的搜打撤（常驻世界：不限时、没有困死，陨落原地附近再起）见 --world-test / --city-raid-test
## 故意不写 class_name：用 preload 引用。

const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")


static func _find(list: Array, nm: String) -> int:
	for i in list.size():
		if str((list[i] as Dictionary).get("name", "")) == nm:
			return i
	return -1


static func _buy(nm: String) -> String:
	for g: Dictionary in Items.shop():
		if str(g["item"]["name"]) == nm:
			return Profile.buy(g)
	return "坊市里没有 " + nm


static func _names(list: Array) -> String:
	var out: Array = []
	for it: Dictionary in list:
		out.append(str(it["name"]))
	return "、".join(out)


## 右边 32%（详情栏）+ 左边 22%（装备格）各存一张清楚点的 jpg（_shots/preview，原尺寸不缩）
static func _crop(m: Node, tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = m.get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	img.get_region(Rect2i(int(w * 0.68), 0, w - int(w * 0.68), h)).save_jpg("res://_shots/preview/%s_detail.jpg" % tag, 0.88)
	img.get_region(Rect2i(0, 0, int(w * 0.3), h)).save_jpg("res://_shots/preview/%s_slots.jpg" % tag, 0.88)
	print("[shot] ", tag)


static func run(m: Node) -> void:
	m.player.set_realm(0, false)
	print("[econ] 自检存档=%s 开局灵石 %d 境界 %d" % [Profile.test_mode(), Profile.lingshi(), Profile.realm()])
	# ---------- 1 存档操作 ----------
	Profile.data()["lingshi"] = 20000
	var errs: Array = []
	# 2026-12-10 装备系统：坊市卖普通 / 精良各五个部位的散件（买下就鉴定）；身上一个部位一件，同部位再穿 = 换下来
	for nm: String in ["破界符", "寻宝符"]:
		var e := _buy(nm)
		if e != "":
			errs.append(nm + ":" + e)
	var shop_gear: Array = Items.shop().filter(func(g: Dictionary) -> bool: return str(g["item"]["kind"]) == "gear")
	for g: Dictionary in shop_gear:
		var e1 := Profile.buy(g)
		if e1 != "":
			errs.append(str(g["item"]["name"]) + ":" + e1)
	for k in 5:
		var j := -1
		for i in Profile.stash().size():
			var it: Dictionary = Profile.stash()[i]
			if Items.Gear.is_gear(it) and Items.Gear.q_of(it) == 0 and Profile.worn_index(Items.Gear.slot_of(it)) < 0:
				j = i
				break
		if j >= 0:
			var e2 := Profile.equip(j)
			if e2 != "":
				errs.append(e2)
	var n_worn := Profile.gear().size()
	var j6 := -1
	for i in Profile.stash().size():
		if Items.Gear.is_gear(Profile.stash()[i]) and Items.Gear.q_of(Profile.stash()[i]) == 1:
			j6 = i
			break
	var e3 := Profile.equip(j6)
	print("[econ] 穿了 %d 件（应为 5）；再穿一件精良：%s（应为空 = 同部位换下）身上还是 %d 件" % [n_worn, e3, Profile.gear().size()])
	for nm: String in ["破界符", "寻宝符"]:
		var e4 := Profile.pack(_find(Profile.stash(), nm))
		if e4 != "":
			errs.append(e4)
	print("[econ] 扩储物戒：%s → %d 格" % [Profile.upgrade_ring(), Profile.ring_cap()])
	# 拿一件精良强化（吃仓库里的普通散件）、一件上锁
	var tgt := -1
	for i in Profile.stash().size():
		if Items.Gear.is_gear(Profile.stash()[i]) and Items.Gear.q_of(Profile.stash()[i]) == 1:
			tgt = i
			break
	if tgt >= 0:
		Profile.set_lock("stash", tgt, true)
		var feed := Profile.enhance_auto("stash", tgt)
		var er := Profile.enhance("stash", tgt, feed)
		print("[econ] 强化精良：吃 %d 件 → +%d（%s）" % [feed.size(), int(er["to"]), str(er["err"])])
	Profile.to_ring(_find(Profile.stash(), "寻宝符"))
	Profile.stash().append(Items.gear(0, 0))
	Profile.stash().append(Items.mat(1))
	var junk := Profile.sell_junk()
	print("[econ] 一键出售 %d 件得 %d 灵石；操作失败：%s" % [int(junk[0]), int(junk[1]), errs])
	print("[econ] 穿着：%s　随身：%s　储物戒：%s　仓库 %d 件　灵石 %d" % [_names(Profile.gear()), _names(Profile.carry()),
			_names(Profile.ring()), Profile.stash().size(), Profile.lingshi()])
	# 给截图放几件有词条的：一件传说突击护目镜（满级）、一件史诗未鉴定核心
	var lg := Items.Gear.make_identified(4, "goggle", "assault", 1)
	Items.Gear.add_exp(lg, 999999)
	Profile.stash().insert(0, lg)
	Profile.stash().insert(1, Items.Gear.make(3, "core", "chant", 1))
	# ---------- 2 洞府界面（2026-12-10 老的入境页删了，原来先拍的那张 raid_e00_entry 跟着去掉）----------
	m.level_ui.open_abode()
	await m._wait(0.5)
	var ab: Variant = m.level_ui._abode
	for t in 2:
		ab._set_tab(t)
		if t == 0:
			# 2026-11-25 W4：open_abode 默认开 meta_ui（备战页 select），--old-abode 时还是老洞府的 _select
			var pg: Variant = ab.get("page")
			if pg != null and is_instance_valid(pg) and (pg as Object).has_method("select"):
				pg.call("select", "stash", 0)
			elif (ab as Object).has_method("_select"):
				ab._select("stash", 0)
		await m._wait(0.4)
		await m._shot("raid_e0%d_abode" % (t + 1))
		if t == 0:
			# 2026-12-10 装备：传说护目镜（满级）/ 未鉴定的史诗核心 / 身上的手套，各拍一张详情栏的放大
			var pg2: Variant = ab.get("page")
			if pg2 != null and is_instance_valid(pg2) and (pg2 as Object).has_method("select"):
				await _crop(m, "raid_e10_gear_legend")
				print("[econ] 详情按钮（传说）：%s" % str(pg2.call("action_texts")))
				pg2.call("select", "stash", 1)
				await m._wait(0.4)
				await _crop(m, "raid_e11_gear_unid")
				print("[econ] 详情按钮（未鉴定）：%s" % str(pg2.call("action_texts")))
				pg2.call("select", "gear", 1)
				await m._wait(0.4)
				await _crop(m, "raid_e12_gear_worn")
				print("[econ] 详情按钮（身上）：%s　战力 %d" % [str(pg2.call("action_texts")), int(pg2.call("power_shown"))])
				await m._shot("raid_e13_prep_full")
	ab._close()
	await m._wait(0.3)
	# ---------- 2b 2026-12-04 丹药改版：老存档里的丹折成灵石（2026-12-10 起破境丹 key / 残片 frag 同样）----------
	var old_pills := [{"kind": "pill", "name": "下品黄龙丹", "tier": 0, "value": 40, "realm": 0, "grade": 0},
			{"kind": "pill", "name": "回春丹", "tier": 0, "value": 25, "heal": 25},
			{"kind": "key", "name": "筑基丹", "tier": 1, "value": 300, "to": 1},
			{"kind": "frag", "name": "筑基丹残片", "tier": 1, "value": 60, "to": 1}]
	Profile.stash().append_array(old_pills.duplicate(true))
	Profile.carry().append({"kind": "pill", "name": "霸主精魄·觉醒者", "tier": 1, "value": 100, "min_realm": 0})
	var ls_p0 := Profile.lingshi()
	Profile._purge_pills()
	var left_p := 0
	for k: String in ["stash", "carry", "ring"]:
		for it: Dictionary in (Profile.data()[k] as Array):
			if str(it.get("kind", "")) in Profile.GONE_KINDS:
				left_p += 1
	print("[econ] 老存档的丹 / 破境丹 / 残片：折了 %d 灵石（应为 525）　剩下 %d 颗（应为 0）　提示「%s」" % [Profile.lingshi() - ls_p0, left_p, Profile.notice])
	Profile.notice = ""
	# 2026-12-10 老存档卡在觉醒者瓶颈（本段位最后一级、修为攒过了这一级 50 点）：读档时 _settle_cult 直接升进掌控者第一级，多出来的按 carry_k 换算
	# （LV-90 起一段位 10 级：瓶颈是 Lv.10，升进 Lv.11）
	var top0 := Prog.top_lv(0)
	Profile.data()["realm"] = 0
	Profile.set_cult(top0, Prog.xp_need(top0) + 50.0)
	Profile._settle_cult()
	var cu_s := Profile.cult(Profile.realm())
	print("[econ] 老瓶颈存档读进来：境界 %d Lv.%d 修为 %.1f（应为 1 / %d / 约 %.1f）" % [Profile.realm(), int(cu_s[0]), float(cu_s[1]), top0 + 1, 50.0 * Prog.carry_k(0)])
	Profile.data()["realm"] = 0
	Profile.set_cult(1, 0.0)
	print("[econ] 完")

