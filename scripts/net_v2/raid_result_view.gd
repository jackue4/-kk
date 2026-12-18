extends CanvasLayer

signal dismissed

const Hud := preload("res://scripts/raid_hud.gd")
const Fx := preload("res://scripts/raid_result_fx.gd")
const Feed := preload("res://scripts/net_v2/raid_feed.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Prog := preload("res://scripts/progression.gd")


func present(summary: Dictionary) -> void:
	# 常驻图阵亡后还要原席再起，只有已确认的撤离才能打开回城按钮。
	layer = 50
	if summary.kind == "dead":
		_death(summary)
	else:
		_success(summary)


func _success(s: Dictionary) -> void:
	var fx := Fx.new()
	fx.lite = OS.has_feature("web") or DisplayServer.is_touchscreen_available()
	fx.ins = float(s.insight)
	fx.lv1 = int(s.lv)
	fx.xp1 = float(s.xp)
	fx.realm = Prog.realm_of(fx.lv1)
	# 原版资源格只接已入库的物品。变卖所得在账单中单列，防止一个物品显示两次。
	var items: Array = []
	for row: Dictionary in s.items:
		items.append(Feed.display_item(row))
	fx.res = Hud.result_res(items, s, {})
	for book: Dictionary in s.books:
		var cards := Hud.result_res([], {}, {"got": [book]})
		cards[0].n = int(book.count)
		fx.res.append(cards[0])
	for entry: Dictionary in s.mastery:
		if float(entry.gained) > 0.5:
			_mastery(fx, entry)
			break
	fx.closed.connect(func() -> void: dismissed.emit(), CONNECT_ONE_SHOT)
	add_child(fx)
	# 动画底栏左侧有两行空位，按实际按钮和提示位置限宽，避开手机横屏的继续按钮。
	var stats := "击杀 %d　背包价值 %d 灵石　入仓 %d 件　鉴定 %d 件　储物戒 %d 件" % [
			int(s.kills), int(s.value), int(s.stashed), int(s.identified), int(s.ring)]
	var receipt := _receipt(s)
	var width := fx._hint.position.x - 72.0 * fx._k
	var fs := int(24 * fx._k)
	while fs > 16 and maxf(VK.text_w(VK.body(), stats, fs), VK.text_w(VK.body(), receipt, fs)) > width:
		fs -= 1
	var label := VK.label(stats + "\n" + receipt, fs)
	# 页面左下角有一组斜条装饰，整段抬到它上面，免得第二行压住。
	label.position = Vector2(36.0 * fx._k, fx._btn_r.get_center().y - label.get_minimum_size().y - 6.0 * fx._k)
	fx._page.add_child(label)


func _receipt(s: Dictionary) -> String:
	var parts: Array[String] = []
	if int(s.sold) > 0:
		parts.append("仓满变卖 %d 件  +%d 灵石" % [int(s.sold), int(s.soldValue)])
	if int(s.paid) > 0:
		parts.append("撤离费用 -%d" % int(s.paid))
	parts.append("洞府灵石 %d" % int(s.balance))
	return "　".join(parts)


func _mastery(fx: Fx, row: Dictionary) -> void:
	# 存档基线可能晚于终局回执，动画两端均用本次已确认的熟练度。
	var id := str(row.id)
	fx.inh_name = Inh.name_of(id)
	fx.inh_icon = (load("res://scripts/inherit/inherit_ui.gd") as GDScript).call("icon", id) as Texture2D
	fx.inh_v = float(row.gained)
	fx.inh_lv0 = int(row.lv)
	fx.inh_x0 = float(row.xp)
	fx.inh_lv1 = int(row.endLv)
	fx.inh_x1 = float(row.endXp)
	fx.inh_max = Inh.MAX_LV
	for i in Inh.UNLOCK.size():
		var level := Inh.unlock_of(id, i)
		if level > fx.inh_lv0 and level <= fx.inh_lv1:
			fx.inh_unl.append(Inh.skill_row(id, i).name)


func _death(s: Dictionary) -> void:
	# 不暂停场景或启动本地复活计时器。由下一次存活状态撤下整页，重连也不会重播。
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.05, 0.14, 0.67)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PAPER, "cut": 22.0, "line": VK.INK,
			"line_w": 3.0, "shadow": VK.PINK, "shadow_off": Vector2(10, 12), "margin_h": 40.0, "margin_v": 28.0}))
	center.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	panel.add_child(list)
	list.add_child(VK.label("陨落  //  等待再起", 52, VK.PINK_D, true))
	list.add_child(VK.label("击杀 %d　修为 +%s　Lv.%d" % [int(s.kills), Prog.short_num(float(s.insight)), int(s.lv)], 30))
	list.add_child(VK.label("散落 %d 件（价值 %d 灵石，含未鉴定装备 %d 件）　另掉落功法 %d 件" % [
			int(s.dropped), int(s.value), int(s.lostUnid), int(s.spells)], 24))
	list.add_child(VK.label("鉴定装备退仓 %d 件　穿戴保留 %d 件　储物戒保留 %d 件" % [
			int(s.kept), int(s.worn), int(s.ring)], 24, VK.BLUE))
	var kept := Hud._inh_parts(s.mats, s.shards)
	var lost := Hud._inh_parts(s.lost, s.lostShards)
	for row: Dictionary in s.mastery:
		if float(row.gained) > 0:
			kept.append("%s熟练 +%s" % [Inh.name_of(row.id), Prog.short_num(float(row.gained))])
	if not kept.is_empty():
		list.add_child(VK.para_label("保住  " + "　".join(kept), 23, 1000, VK.BLUE))
	if not lost.is_empty():
		list.add_child(VK.para_label("失落  " + "　".join(lost), 23, 1000, VK.PINK_D))
	list.add_child(VK.label(_receipt(s), 23, VK.SOFT))
