extends "res://scripts/vivid/notify_feed.gd"

const Items := preload("res://scripts/raid_items.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Style := preload("res://scripts/ink_style.gd")
const Prog := preload("res://scripts/progression.gd")


func _ready() -> void:
	# 沿用原版横屏避让战斗键的留白，旋转或改变窗口时才重排。
	touch = DisplayServer.is_touchscreen_available() or OS.has_feature("web")
	cap = 4 if touch else 6
	super()
	get_viewport().size_changed.connect(_place)
	_place()


func _place() -> void:
	anchor = Vector2(get_viewport().get_visible_rect().size.x - (244 if touch else 28), 86)


# 物品只查本地图鉴里的名字和图标，不能按图鉴价格反推服务器的入账金额。
static func display_item(row: Dictionary) -> Dictionary:
	match row.kind:
		"gear":
			return {"kind": "gear", "slot": row.slot, "set": row["set"], "tier": int(row.tier),
					"name": Gear.make_name(row.slot, row["set"])}
		"herb", "mat":
			var t := clampi(int(row.region), 0, 4)
			return {"kind": row.kind, "name": Items.HERBS[t] if row.kind == "herb" else Items.MATS[t], "tier": t, "region": t}
		"tool":
			var tool: Array = Items.TOOLS[row.use]
			return {"kind": "tool", "use": row.use, "name": tool[0], "tier": tool[1]}
	return {}


func _gain(item: Dictionary, n: int) -> void:
	if item.is_empty() or n <= 0:
		return
	var title := str(item.name)
	var tier := clampi(int(item.get("tier", 0)), 0, VK.Q_COL.size() - 1)
	var col := VK.q_col(tier).lightened(0.3) if tier > 0 else VK.WHITE      # 压在街景上，提亮一档才读得清
	var prefix := "[color=#bcff48]获得[/color] [b][color=#%s]%s[/color][/b]" % [col.to_html(false), title]
	push("%s|%d" % [title, tier], func(k: int) -> String: return prefix + " [color=#ffdf45]×%d[/color]" % k,
			n, Style.icon(Items.icon_name(item)))


# 传承是一局里最值钱的收获，和普通物品分开写，用它自己的品阶色。
func _copy(item: Dictionary) -> void:
	var prefix := "[color=#bcff48]获得传承[/color] [b][color=#%s]%s[/color][/b]" % [
			Inh.tier_col(int(item.tier)).to_html(false), item.name]
	push("copy|" + str(item.id), func(k: int) -> String: return prefix + (" [color=#ffdf45]×%d[/color]" % k if k > 1 else ""),
			1, Style.icon(Items.icon_name(item)))


func receive(batch: Dictionary) -> void:
	# 只消费本席增量。同批击杀和修为合成一行各自的总量，避免大量击杀挤掉升级提示。
	if int(batch.kills) > 0:
		push("kills", func(n: int) -> String: return "[color=#4fa8ff]击败[/color] 敌人 ×%d" % n, int(batch.kills), "skull")
	for row: Dictionary in batch.items:
		_gain(display_item(row), 1)
	if int(batch.get("shards", 0)) > 0:
		push("shards", func(n: int) -> String: return "[color=#bcff48]获得[/color] 觉醒碎片 [color=#ffdf45]×%d[/color]" % n,
				int(batch.shards), Style.icon("awaken_shard"))
	if int(batch.spells) > 0:
		push("books", func(n: int) -> String: return "获得魔法 ×%d" % n, int(batch.spells), "chest")
	if float(batch.mastery) > 0:
		_line("传承熟练 +" + _amount(float(batch.mastery)), VK.BLUE)
	if float(batch.insight) > 0:
		_line("经验 +" + _amount(float(batch.insight)), VK.LIME)
	if int(batch.level) > 0:
		_line("升到 %d 级" % int(batch.level), VK.YELLOW)
	# 手机上同时只留四条、旧的先走，传承放最后才不会被同一批的修为和升级挤掉。
	for id: String in batch.copies:
		_copy(Inh.copy_item(id))


static func _amount(value: float) -> String:
	return Prog.short_num(value) if value >= 1.0 else str(value)


func _line(title: String, color: Color) -> void:
	push("", func(_n: int) -> String: return "[b][color=#%s]%s[/color][/b]" % [color.to_html(false), title],
			1, "star", [color, VK.INK])
