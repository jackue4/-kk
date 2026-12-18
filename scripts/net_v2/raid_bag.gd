extends "res://scripts/raid_hud.gd"
## 联机局内背包。面板、格子、按钮全用单机的 raid_hud，只换数据来源：
## 内容按房间下发的整份显示，点按钮只发操作名、位置和看到的修订号，成不成看下一份背包。

const Sfx := preload("res://scripts/sfx.gd")
const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")

var view: Node3D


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
	_build_panel()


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
	_marks.rows = msg.get("marks", []) if msg.get("marks") is Array else []
	_hang_marks()
	# 同名的两件互换，名字签名看不出来，修订号变了就重排。
	_sig = ""
	return true


func ask(act: String, index: int) -> void:
	var pack := mgr as Pack
	if view == null or view.get("transport") == null or pack.rev <= 0:
		return
	view.get("transport").call("bag", int(view.get("rid")), act, index, pack.rev)
	Sfx.play("ui_equip" if act in ["equip", "unequip"] else "ui_click", -6.0)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("bag") or _panel.visible and e.is_action_pressed("ui_cancel"):
		if _panel.visible or view != null and not bool(view.get("_dead")):
			toggle_bag()
			get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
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
		_pf14e_txt(_panel_title, "%d / %d 格　共 %d 灵石" % [int(mgr.bag_used()), Data.BAG_SIZE, mgr.bag_value()])
		if _open_t >= 0.0:
			_open_t += clampf(dt, 0.0, 0.05)
			if _open_t > 0.45:
				_open_t = -1.0
		_place_panel(get_viewport().get_visible_rect().size)
	_dim.visible = _panel.visible
