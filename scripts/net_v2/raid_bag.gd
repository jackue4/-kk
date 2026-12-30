extends "res://scripts/raid_hud.gd"
## 联机局内背包。面板、格子、按钮全用单机的 raid_hud，只换数据来源：
## 内容按房间下发的整份显示，点按钮只发操作名、位置和看到的修订号，成不成看下一份背包。
## 拾取卡也在这儿（2026-12-29 用户定，和单机同一列卡）：近处有什么由 raid_view 报，点了只交掉落编号回去请求。

const Sfx := preload("res://scripts/sfx.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const LootStack := preload("res://scripts/loot_stack.gd")
const LOOT_KINDS := 5             # 最多列几种，和单机一样（raid_manager.NEAR_KINDS）

var view: Node3D
var _beat := Beat.new(4)
# PF-182：背包只会随下发的整份变，开着时没必要每帧重新拼签名、数格子、摆面板。对照档照旧每帧做。
var _lazy := not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
var _was_sel: Dictionary = {}
var _was_realm := -1
var _was_vs := Vector2.ZERO
var _was_ps := Vector2.ZERO
# 局内捡到、还没带出去的传承编号。不占格，但倒下就没了，所以单独一枚牌子一直亮着。
var _held: Array = []
var _held_shards := 0             # 这一趟搜到打到的觉醒碎片，同样撤离才归自己
var _held_known := false           # 整份背包里带了名单就以它为准，不再自己累计
var _held_chip: Label
var _held_text: Label
var _icons: Array = []             # 还没读进来的物品图标，关着时一次读一张，不留到第一次打开时一起读


# 冒充单机的搜打撤管理器，只有背包面板会读的那几项。
class Pack:
	extends Node3D
	var owner_ui: CanvasLayer
	var bag: Array = []
	var gear: Array = []
	var ring: Array = []
	var ring_cap := 1
	var rev := 0
	var cam: Node
	var loot: Array = []       # 拾取卡：loot_stack.gd 的格式，来源是掉落的键

	func loot_stacks() -> Array:
		return loot

	func pick_nearest() -> void:
		if not loot.is_empty():
			pick_stack(loot[0]["parts"])

	## 捡一叠：头一件总会请求，后面的装得下才请求，免得把别人也想要的抢过来又装不下
	func pick_stack(parts: Array) -> void:
		var room := int(Data.BAG_SIZE) - bag_used()
		var keys: Array = []
		for p: Array in parts:
			var key := str(p[0])
			if keys.has(key):
				continue
			var need: int = owner_ui.Items.slots_used(owner_ui.view.call("loot_items", key))
			if not keys.is_empty() and need > room:
				break
			room -= need
			keys.append(key)
		owner_ui.take_loot(keys)

	## 房间会拿包里最不值钱的换（服务端 loot.ts 的 pick，同单机 _swap_out）。连换都换不出来就是真满了
	func fits(it: Dictionary) -> bool:
		var need := int(owner_ui.Items.size_of(it))
		var free := int(Data.BAG_SIZE) - bag_used()
		var worth := float(it.get("value", 0))
		if free >= need or worth <= 0.0:
			return true      # 价钱不知道的交给房间判
		for old: Dictionary in bag:
			var sz := int(owner_ui.Items.size_of(old))
			if str(old.kind) in ["gear", "herb", "mat"] and free + sz >= need and float(old.get("value", 0)) / sz < worth / need / 1.25:
				return true
		return false

	func bag_used() -> int:
		return owner_ui.Items.slots_used(bag)

	func bag_value() -> int:
		var n := 0
		for it: Dictionary in bag:
			n += int(it.get("value", 0))
		return n

	func bag_actions(i: int) -> Array:
		if i < 0 or i >= bag.size():
			return []
		var out: Array = []
		match str(bag[i].kind):
			"tool":
				out.append("use")
			"gear":
				if not bool(bag[i].get("unid", false)):
					out.append("equip")
		out.append_array(["ring", "drop"])
		return out

	func use_item(i: int, act := "") -> void:
		owner_ui.ask({"ring": "protect"}.get(act, act), i)

	func unequip(i: int) -> void:
		owner_ui.ask("unequip", i)

	func from_ring(i: int) -> void:
		owner_ui.ask("take", i)

	func sort_bag() -> void:
		owner_ui.ask("sort", 0)


# 寻宝符照出来的搜点，冒充单机的搜点管理器给小地图画。范围和时长都由房间定，这里只按远近筛。
class Marks:
	extends Node
	var rows: Array = []

	func marks(p: Vector3, range_m: float) -> Array:
		var out: Array = []
		for row: Variant in rows:
			if row is Array and row.size() == 4:
				var pos := Vector3(float(row[1]), float(row[2]), float(row[3]))
				if Vector2(pos.x - p.x, pos.z - p.z).length() < range_m:
					out.append([pos, str(row[0])])
		return out


var _marks := Marks.new()

# 小地图由主界面在进图后才建，拿到标点时再挂上。
func _hang_marks() -> void:
	var map := _map()
	if map != null:
		map.set("search", _marks)


static func _map() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	var hud: Variant = tree.current_scene.get("hud") if tree != null and tree.current_scene != null else null
	return hud.get("_lvmap") if hud != null and is_instance_valid(hud.get("_lvmap")) else null


func setup(owner_view: Node3D) -> void:
	add_child(_marks)
	view = owner_view
	var pack := Pack.new()
	pack.owner_ui = self
	add_child(pack)
	mgr = pack
	font = Vfx.font
	var tree := Engine.get_main_loop() as SceneTree
	var main := tree.current_scene if tree != null else null
	touch = main != null and main.get("touch") != null
	pack.cam = main.get("cam") if main != null else null


# 不调单机的整套建法，小地图、读条、提示都由联机画面自己管。
func _ready() -> void:
	layer = 12
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = VK.body()
	th.default_font_size = 18
	_root.theme = th
	add_child(_root)
	_bag_btn = UiStyle.round_icon_button("bag")
	_bag_btn.pressed.connect(toggle_bag)
	_bag_btn.add_to_group("touch_ui")
	_bag_btn.position = Vector2(16.0 + Minimap.SIZE + 14.0, 8.0)
	_root.add_child(_bag_btn)
	_held_chip = VK.label("", 20, Cap.TXT)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(Cap.PLATE, 0.86)
	plate.set_corner_radius_all(99)
	plate.content_margin_left = 16.0
	plate.content_margin_right = 16.0
	plate.content_margin_top = 5.0
	plate.content_margin_bottom = 5.0
	_held_chip.add_theme_stylebox_override("normal", plate)
	_held_chip.position = _bag_btn.position + Vector2(0.0, UiStyle.CORNER_BTN + 6.0)
	_held_chip.visible = false
	_root.add_child(_held_chip)
	_build_panel()
	_build_loot()
	# 储物戒那一排右边本来空着，正好写这一趟身上的传承
	_held_text = VK.para_label("", 20, 260.0, VK.BLUE)
	_held_text.max_lines_visible = 3
	_held_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_held_text.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_held_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ring_row.get_parent().add_child(_held_text)


func gain_copies(ids: Array) -> void:
	if not _held_known and not ids.is_empty():
		_show_held(_held + ids, _held_shards)


# 撤离入账或倒下都清空：到手的在结算页写，丢了的在阵亡页写。
func clear_copies() -> void:
	if not _held.is_empty() or _held_shards > 0:
		_show_held([], 0)


func _show_held(ids: Array, shards: int) -> void:
	_held = ids.duplicate()
	_held_shards = shards
	var brief: Array[String] = []
	if not _held.is_empty():
		brief.append("传承 ×%d" % _held.size())
	if shards > 0:
		brief.append("觉醒碎片 ×%d" % shards)
	_held_chip.visible = not brief.is_empty()
	_held_chip.text = " · ".join(brief + (["撤离后归你"] as Array[String]))
	var names := {}
	for id: Variant in _held:
		names[InhDefs.name_of(str(id))] = int(names.get(InhDefs.name_of(str(id)), 0)) + 1
	var parts: Array[String] = []
	for nm: String in names:
		parts.append(nm if int(names[nm]) == 1 else "%s ×%d" % [nm, names[nm]])
	if shards > 0:
		parts.append("觉醒碎片 ×%d" % shards)
	_held_text.text = "" if parts.is_empty() else "撤离后归你，倒下就没了：" + "、".join(parts)
	_sig = ""


func receive_pack(msg: Dictionary) -> bool:
	var proxy := Proxy.new()
	for key: String in ["bag", "gear", "ring"]:
		if not proxy._inventory("gear" if key == "gear" else "stash", msg.get(key)):
			return false
	var pack := mgr as Pack
	pack.rev = int(msg.get("rev", 0))
	pack.ring_cap = int(msg.get("ringCap", 1))
	pack.bag = msg.bag
	pack.gear = msg.gear
	pack.ring = msg.ring
	if msg.get("copies") is Array:
		_held_known = true
		var shards := int(msg.get("shards", 0))
		if msg.copies != _held or shards != _held_shards:
			_show_held(msg.copies, shards)
	_marks.rows = msg.get("marks", []) if msg.get("marks") is Array else []
	_hang_marks()
	# 同名的两件互换，名字签名看不出来，修订号变了就重排。
	_sig = ""
	if _lazy:
		_icons = pack.bag + pack.gear + pack.ring
	return true


func ask(act: String, index: int) -> void:
	var pack := mgr as Pack
	if view == null or view.get("transport") == null or pack.rev <= 0:
		return
	view.get("transport").call("bag", int(view.get("rid")), act, index, pack.rev)
	Sfx.play("ui_equip" if act in ["equip", "unequip"] else "ui_click", -6.0)


## 房间给的是账号里的原样物品，补上卡片要的名字和价钱。价钱按产地和深度查同一张表，只是显示，入账仍以房间为准
static func loot_item(raw: Dictionary) -> Dictionary:
	match str(raw.get("kind", "")):
		"herb", "mat":
			var r := clampi(int(raw.region), 0, 4)
			var rank := Prog.zone_rank(int(raw.get("sourceRegion", r)), float(raw.get("depth", 0.0)))
			return Items.herb(r, rank) if raw.kind == "herb" else Items.mat(r, rank)
		"tool":
			return Items.tool(str(raw.use)) if Items.TOOLS.has(str(raw.use)) else {}
		"gear":
			var it := raw.duplicate()
			it["gv"] = Gear.GV
			it["name"] = Gear.make_name(str(raw.slot), str(raw["set"]))
			it["value"] = int(raw.get("v0", 0))
			return it
	return {}


## 近处能捡的，[[掉落的键, 箱子里第几件, 物品], ...]，近的在前
func show_loot(entries: Array) -> void:
	var pack := mgr as Pack
	pack.loot = LootStack.group(entries).slice(0, LOOT_KINDS)
	var sig := ""
	for st: Dictionary in pack.loot:
		sig += "%s*%s;" % [st["key"], st["parts"]]
	if sig != _loot_sig and not _loot_held():
		_loot_sig = sig
		_rebuild_loot()
	_loot_wrap.visible = not pack.loot.is_empty() and not _panel.visible
	if _loot_wrap.visible:
		_place_loot(get_viewport().get_visible_rect().size)


func take_loot(keys: Array) -> void:
	if keys.is_empty() or _panel.visible:
		return
	var items: Array = view.call("loot_items", keys[0])
	if not items.any(func(it: Dictionary) -> bool: return (mgr as Pack).fits(it)):
		view.call("say", "背包已满（打开背包丢弃、使用，或放进储物戒）")
		return
	Sfx.play("ui_click", -6.0)
	view.call("pick_drops", keys)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pickup") and _loot_wrap.visible:
		(mgr as Pack).pick_nearest()
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("bag") or _panel.visible and e.is_action_pressed("ui_cancel"):
		if _panel.visible or view != null and not bool(view.get("_dead")):
			toggle_bag()
			get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if _loot_wrap.visible and _panel.visible:
		_loot_wrap.visible = false      # 收起背包后，下一份状态到了再露出来
	if not _panel.visible:
		dt = _beat.due(dt)
		if dt < 0.0:
			return
		if not _icons.is_empty():
			(load("res://scripts/ex/meta_kit.gd") as GDScript).call("icon", _icons.pop_back())
	elif _lazy and not _stale():
		return
	var badge := "%d/%d" % [int(mgr.bag_used()), Data.BAG_SIZE]
	if badge != str(_bag_btn.get_meta("badge", "")):
		_bag_btn.set_meta("badge", badge)
		_bag_btn.set_meta("badge_hot", int(mgr.bag_used()) >= Data.BAG_SIZE)
		_bag_btn.queue_redraw()
	if _panel.visible:
		var sig := _signature()
		if sig != _sig:
			_sig = sig
			_rebuild_grid()
		_pf14e_txt(_panel_title, "%d / %d 格　共 %s 信用点" % [int(mgr.bag_used()), Data.BAG_SIZE, VK.fmt_int(int(mgr.bag_value()))])
		if _open_t >= 0.0:
			_open_t += clampf(dt, 0.0, 0.05)
			if _open_t > 0.45:
				_open_t = -1.0
		_place_panel(get_viewport().get_visible_rect().size)
	_dim.visible = _panel.visible


# 开着的背包这一帧有没有东西要更新：内容、选中、段位、弹出动画、屏幕或面板大小。
func _stale() -> bool:
	var realm := _my_realm()
	var vs := get_viewport().get_visible_rect().size
	var ps := _panel.get_combined_minimum_size()
	# 面板会被折行的字临时撑大、又不会自己缩回去：量出来的最小尺寸没变也要看它现在是不是这么大
	if _sig != "" and _open_t < 0.0 and is_same(_sel, _was_sel) and realm == _was_realm and vs == _was_vs and ps == _was_ps \
			and _panel.size.is_equal_approx(ps) and _dim.visible:
		return false
	_was_sel = _sel
	_was_realm = realm
	_was_vs = vs
	_was_ps = ps
	return true
