extends CanvasLayer

signal dismissed

const Hud := preload("res://scripts/raid_hud.gd")
const Fx := preload("res://scripts/raid_result_fx.gd")
const Feed := preload("res://scripts/net_v2/raid_feed.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Prog := preload("res://scripts/progression.gd")
const UiStyle := preload("res://scripts/ui_style.gd")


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
	# 格子有上限，传承排最前，免得被「+N」收掉。
	fx.res = _copies(s.copies)
	if int(s.get("shards", 0)) > 0:
		fx.res.append({"icon": UiStyle.icon("awaken_shard"), "name": "觉醒碎片", "n": int(s.shards), "col": Color("7f8cff"), "tier": 3, "note": ""})
	fx.res.append_array(Hud.result_res(items, {}))
	for book: Dictionary in s.books:
		var cards := Hud.result_res([], {"got": [book]})
		cards[0].n = int(book.count)
		fx.res.append(cards[0])
	for entry: Dictionary in s.mastery:
		if float(entry.gained) > 0.5:
			_mastery(fx, entry)
			break
	fx.closed.connect(func() -> void: dismissed.emit(), CONNECT_ONE_SHOT)
	add_child(fx)
	# 动画底栏左侧有两行空位，按实际按钮和提示位置限宽，避开手机横屏的继续按钮。
	var stats := "击杀 %d　带出来的值 %s 信用点　进背包 %d 件　鉴定 %d 件　储物戒 %d 件" % [
			int(s.kills), VK.fmt_int(int(s.value)), int(s.stashed), int(s.identified), int(s.ring)]
	var receipt := _receipt(s)
	var width := fx._hint.position.x - 72.0 * fx._k
	var fs := int(24 * fx._k)
	while fs > 16 and maxf(VK.text_w(VK.body(), stats, fs), VK.text_w(VK.body(), receipt, fs)) > width:
		fs -= 1
	var label := VK.label(stats + "\n" + receipt, fs)
	# 页面左下角有一组斜条装饰，整段抬到它上面，免得第二行压住。
	label.position = Vector2(36.0 * fx._k, fx._btn_r.get_center().y - label.get_minimum_size().y - 6.0 * fx._k)
	fx._page.add_child(label)


# 结果以房间入账时的回执为准，不拿本机存档推算是不是新的。
static func _copies(rows: Array) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		var item := Inh.copy_item(str(row.id))
		var note := "多一份"
		if row.outcome == "new":
			note = "新传承"
		elif row.outcome == "capped":
			note = "本周已满"
		var same := out.filter(func(e: Dictionary) -> bool: return e.name == item.name and e.note == note)
		if not same.is_empty():
			same[0].n += 1
			continue
		out.append({"icon": Inh.tex(item.id), "name": item.name, "n": 1, "col": Inh.tier_col(int(item.tier)), "tier": int(item.tier), "note": note})
	return out


func _receipt(s: Dictionary) -> String:
	var parts: Array[String] = []
	if int(s.sold) > 0:
		parts.append("背包满了，%d 件直接卖掉  +%s 信用点" % [int(s.sold), VK.fmt_int(int(s.soldValue))])
	if int(s.paid) > 0:
		parts.append("撤离费用 -%s" % VK.fmt_int(int(s.paid)))
	parts.append("信用点余额 %s" % VK.fmt_int(int(s.balance)))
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
			"line_w": 0.0, "shadow": VK.INK, "shadow_off": Vector2(10, 12), "margin_h": 40.0, "margin_v": 28.0}))
	center.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	panel.add_child(list)
	list.add_child(VK.label("下次一定 · 等待再起", 52, VK.RED, true))
	list.add_child(VK.label("击杀 %d　经验 +%s　%d 级" % [int(s.kills), Prog.short_num(float(s.insight)), int(s.lv)], 30))
	list.add_child(VK.label("掉了 %d 件（值 %s 信用点，没鉴定的装备 %d 件）　还掉了魔法 %d 份" % [
			int(s.dropped), VK.fmt_int(int(s.value)), int(s.lostUnid), int(s.spells)], 24))
	list.add_child(VK.label("鉴定过的回背包 %d 件　穿着的还在 %d 件　储物戒里还在 %d 件" % [
			int(s.kept), int(s.worn), int(s.ring)], 24, VK.BLUE))
	var kept: Array[String] = []
	var lost: Array[String] = []
	for id: String in s.lostCopies:
		lost.append(Inh.name_of(id))
	for row: Dictionary in s.mastery:
		if float(row.gained) > 0:
			kept.append("%s熟练 +%s" % [Inh.name_of(row.id), Prog.short_num(float(row.gained))])
	if not kept.is_empty():
		list.add_child(VK.para_label("保住  " + "　".join(kept), 23, 1000, VK.BLUE))
	if not lost.is_empty():
		list.add_child(VK.para_label("没带出来的传承 %d 份  " % lost.size() + "　".join(lost), 23, 1000, VK.RED))
	if int(s.get("shards", 0)) > 0:
		list.add_child(VK.label("没带出来的觉醒碎片 %d" % int(s.shards), 23, VK.RED))
	list.add_child(VK.label(_receipt(s), 23, VK.SOFT))
