extends Node3D

const Motion := preload("res://scripts/net_v2/motion.gd")
const Search := preload("res://scripts/raid_search.gd")
const Raid := preload("res://scripts/raid_manager.gd")
const Director := preload("res://scripts/city_boss/cb_director.gd")
const Truce := preload("res://scripts/boss_aid/ba_truce.gd")
# 东京没有周期边界，不能把城外的阵或掉落折到玩家身边。
var wrap_period := Motion.CITY_WRAP
var avatar: Node3D
var transport: RefCounted
var rid := 0
var entries := {}
var bag: Array = []
var _tags := {}
var _next := {}
var _tip := Label.new()
# 终局动画不能阻塞房间收包，也不能让恢复前的页面替新视图发出退出。
signal result_closed
const Feed := preload("res://scripts/net_v2/raid_feed.gd")
const ResultView := preload("res://scripts/net_v2/raid_result_view.gd")
var _feed: Feed
var _result_view: ResultView
var _dismissed := false


func _notices(msg: Dictionary, ended: bool) -> void:
	if not ended:
		# 同轮再起没有重建地图，必须先撤下上一条命的阵亡页。
		if is_instance_valid(_result_view):
			_result_view.queue_free()
			_result_view = null
		_dismissed = false
		if msg.get("feed") is Dictionary:
			if not is_instance_valid(_feed):
				_feed = Feed.new()
				var fonts := Theme.new()
				fonts.default_font = Feed.VK.body()
				_feed.theme = fonts
				_tip.get_parent().add_child(_feed)
			_feed.receive(msg.feed)
		return
	if is_instance_valid(_feed):
		_feed.queue_free()
		_feed = null
	if _dismissed or is_instance_valid(_result_view):
		return
	var summary: Variant = msg.get("summary")
	if summary is Dictionary and summary.get("kind") == msg.get("result") and msg.result in ["dead", "out"]:
		_result_view = ResultView.new()
		add_child(_result_view)
		_result_view.dismissed.connect(_dismiss, CONNECT_ONE_SHOT)
		_result_view.present(summary)


func _dismiss() -> void:
	if is_queued_for_deletion():
		return
	_dismissed = true
	_result_view.queue_free()
	result_closed.emit()


var _last := -1
var _state := -1
var _dead := false
# 连点提示只认本人同轮受控状态；缺字段的旧服或其他受击都不能开放攻键。
var _duel_id := -1
var _duel_birth := -1
var _duel_start := -1
var _gates := {}
var _bridge_notice := ""
const LairView := preload("res://scripts/net_v2/lair_view.gd")
var _lair: LairView


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(_tip)
	# 单改锚点会保留原来的绝对位置，导致左半段出屏、右半段被小地图遮住。
	# 用视口宽度居中，给两侧的地图和功能键留白，休战倒计时变长也不偏移。
	_tip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_tip.offset_left = 180
	_tip.offset_right = -180
	_tip.offset_top = 30
	_tip.offset_bottom = 66
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Web 默认字体不含中文字形，沿用主场景已加载的正文字体，避免提示只显示数字。
	if Vfx.font != null:
		_tip.add_theme_font_override("font", Vfx.font)
	_tip.add_theme_font_size_override("font_size", 26)
	_tip.add_theme_color_override("font_outline_color", Color.BLACK)
	_tip.add_theme_constant_override("outline_size", 5)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE


# 换轮、返厅后不能沿用上一轮的休战。
func _exit_tree() -> void:
	Truce.room_set(0.0)


func _remove(key: String) -> void:
	if _tags.has(key):
		_tags[key].queue_free()
	_tags.erase(key)
	entries.erase(key)
	_next.erase(key)


func _put(key: String, pos: Vector3, text: String, col: Color) -> void:
	var tag := _tags.get(key) as Label3D
	if tag == null:
		tag = Label3D.new()
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 34
		tag.outline_size = 8
		tag.pixel_size = 0.009
		add_child(tag)
		_tags[key] = tag
	tag.text = text
	tag.modulate = col
	tag.global_position = pos + Vector3.UP * 1.3


# 显示推进和按下使用同一份对手与受控起点。只验证按下会导致下一帧撤掉等待取样的按键。
func brawl_ready(round_id: int, sync: RefCounted, start: int) -> bool:
	return _duel_id >= 40 and round_id > 0 and rid == round_id and start == _duel_start and not _dead \
			and bool(sync.call("matches_birth", _duel_id, _duel_birth))


# 对拼只开放已经验证的「攻」按下。重复、松开、修饰键、触控模拟鼠标都不能多加一下。
func brawl_input(e: InputEvent, round_id: int, sync: RefCounted, start: int, touch: bool, captured: bool) -> bool:
	if not brawl_ready(round_id, sync, start) or not e.is_pressed() or e.is_echo():
		return false
	if e is InputEventKey:
		var key: Key = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
		return key == KEY_J and not e.alt_pressed and not e.ctrl_pressed and not e.meta_pressed
	if e is InputEventAction:
		return e.action == &"room_attack"
	return e is InputEventMouseButton and not touch and captured and e.button_index == MOUSE_BUTTON_LEFT


func _duel(msg: Dictionary, tick: int) -> void:
	_duel_id = -1
	var proof: Variant = msg.get("forced")
	var pair: Variant = msg.get("brawl")
	if _dead or msg.has("ride") or not pair is Dictionary or not proof is Dictionary:
		return
	if proof.get("active") != true or proof.get("air") != true:
		return
	for v: Variant in [pair.get("id"), pair.get("incarnation"), pair.get("u"), proof.get("start")]:
		if typeof(v) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(v)):
			return
	if pair.id < 40 or pair.id >= 940 or pair.incarnation <= 0 or pair.incarnation > 9007199254740991 \
			or int(pair.id) != pair.id or int(pair.incarnation) != pair.incarnation or int(proof.start) != proof.start \
			or proof.start < 0 or proof.start > tick or tick - proof.start >= 64 or pair.u < 0.0 or pair.u > 1.0:
		return
	_duel_id = int(pair.id)
	_duel_birth = int(pair.incarnation)
	_duel_start = int(proof.start)
	_tip.text += "   拳劲对拼  连点攻  %d%%" % roundi(float(pair.u) * 100.0)


# 局内背包面板，画面沿用单机那一套，内容和操作都走房间。
const RaidBag := preload("res://scripts/net_v2/raid_bag.gd")
var _bag_ui: CanvasLayer

func _pack_ui() -> CanvasLayer:
	if _bag_ui == null:
		_bag_ui = RaidBag.new()
		_bag_ui.setup(self)
		add_child(_bag_ui)
	return _bag_ui


func bag_open() -> bool:
	return _bag_ui != null and _bag_ui.bag_open()


# 恢复必须从空投影开始。撤回只影响本轮显示，未获新增量前不猜测拾取成功。
func receive(kind: String, msg: Dictionary) -> bool:
	if int(msg.get("recoveryId", 0)) != rid or rid <= 0:
		return false
	var tick := int(msg.tick)
	if kind == "game:raid":
		if tick <= _last:
			return false
		_last = tick
		if msg.get("pack") is Dictionary and _pack_ui().receive_pack(msg.pack):
			bag = _pack_ui().mgr.bag
		elif msg.has("bag"):
			bag = msg.bag
		for key: String in msg.remove:
			_remove(key)
		for row: Dictionary in msg.add + msg.update:
			entries[row.key] = row
			var site := str(row.key).begins_with("site:")
			var style := Search.room_site(row.data) if site else {"text": Director.room_loot(row.data), "color": Color.GOLD}
			_put(row.key, Vector3(row.x, row.y, row.z), style.text, style.color)
	elif kind == "game:raid-state" and tick > _state:
		_state = tick
		var ended := float(msg.hp) <= 0 or msg.get("result") != null
		# 再起沿用恢复轮号，新局不会发旧局撤回包，须在终局清空旧掉落与拾取等待。
		if ended and not _dead:
			for key: String in entries.keys():
				_remove(key)
			bag = []
		if ended and bag_open():
			_bag_ui.toggle_bag()
		_dead = ended
		# 只有同恢复轮、步号递增的状态能推进提示和结算。
		_notices(msg, ended)
		_tip.text = Raid.room_summary(msg, bag.size())
		if not ended and msg.has("exit"):
			_tip.text += " %d%%" % roundi(float(msg.exit) * 100.0)
		elif not ended and msg.get("poor") == true:
			_tip.text += "   灵石不够，开不了灵石阵"
		# 别人在撤离，小地图上闪一下。名单由房间给，没有就清空。
		var map := RaidBag._map()
		if map != null:
			var rows: Array = msg.get("alarms", []) if not ended and msg.get("alarms") is Array else []
			map.set("pings", rows.filter(func(p: Variant) -> bool: return p is Array and p.size() == 3).map(
					func(p: Array) -> Array: return [Vector3(float(p[0]), float(p[1]), float(p[2])), 0, 1.0]))
		_duel(msg, tick)
		# 只有东京近席携带镇守快照。缺席即撤销，避免重连、倒地和远离后继续显示旧预警。
		if not ended and msg.get("lair") is Dictionary:
			if _lair == null:
				_lair = LairView.new()
				add_child(_lair)
			_tip.text += _lair.update_state(msg.lair, tick)
		elif _lair != null:
			_lair.clear()
		# 金门活动只在换段或修订时附带，不能因下一包只有本人受击就抹掉正在生效的预警。
		if msg.has("sf"):
			var timeline: Dictionary = msg.sf.timeline
			_bridge_notice = "   渊瞳即将出现" if timeline.phase == "WARN" else ("   渊瞳降临" if timeline.phase == "OPEN" else "")
		if not ended:
			# 只在可见帧显示阶段和血量。远席仍读原活动公告，不能从本机时间推算胜负。
			if msg.get("eye") is Dictionary:
				var eye: Dictionary = msg.eye
				_tip.text += "   渊瞳 · %d 阶  %d%%" % [int(eye.phase) + 1, ceili(100.0 * float(eye.hp) / maxf(1.0, float(eye.maxHp)))]
				# 第三次凝视从海底向上，继续提示躲晶后会把人引向缺口。
				if int(eye.get("round", -1)) >= 0:
					_tip.text += "  站上桥块" if int(eye.round) == 2 else "  躲到碎晶后"
			else:
				_tip.text += _bridge_notice
		# 只显示服务端裁定的剩余时间。参战期间恒为满窗，脱战或击败后才开始倒数。
		var truce := float(msg.get("truce", 0.0))
		Truce.room_set(truce)
		if truce > 0.0 and not ended:
			# 随包字库没有“休”，用现有字形直接说明限制，避免网页端误读。
			_tip.text += "   首领战 · 禁止互攻" if truce >= Truce.HOLD else "   禁止互攻剩余 %d 秒" % ceili(truce)
		if msg.get("result") == "out":
			# 已发过结算的重连只有终局标志，可直接返厅；动画期间的重复回执不能提前退。
			return _dismissed or not is_instance_valid(_result_view)
		# 名单没变时房间不重发，沿用上一份。
		if not msg.has("gates"):
			_nearby(tick)
			return false
		var seen := {}
		for gate: Dictionary in msg.gates:
			if not gate.active:
				continue
			var key := "gate:" + str(gate.id)
			seen[key] = true
			var pos: Array = gate.position
			# 镇守阵是独立撤离点，不应把它标成需要灵石的常规阵。
			var boss_gate: bool = gate.kind == "boss"
			var label := "镇守阵" if boss_gate else ("灵石撤离阵" if gate.kind == "paid" else ("破界符阵" if gate.kind == "rune" else "撤离阵"))
			_put(key, Vector3(pos[0], pos[1], pos[2]), label, Color.GOLD if boss_gate else Color.AQUAMARINE)
		for key: String in _gates:
			if not seen.has(key):
				_remove(key)
		_gates = seen
		_nearby(tick)
	return false


# 每次低频状态只尝试一个最近可见物，服务端再次检查高度、距离、保护期和仓容。
func _nearby(tick: int) -> void:
	if not is_instance_valid(avatar):
		return
	var best := ""
	var dist := INF
	for key: String in _tags:
		var tag: Label3D = _tags[key]
		tag.global_position = Motion.nearest(tag.global_position, avatar.global_position, wrap_period)
		var d := tag.global_position - Vector3.UP * 1.3 - avatar.global_position
		var d2 := d.x * d.x + d.z * d.z
		tag.visible = d2 < 90.0 * 90.0 or key.begins_with("gate:")
		if _dead or not key.begins_with("drop:") or int(_next.get(key, 0)) > tick:
			continue
		var row: Dictionary = entries[key].data
		if d2 < dist and d2 < (17.64 if row.get("chest") else 12.96) and absf(d.y) < 5 and float(row.get("readyAt", 0)) <= tick * 50:
			dist = d2
			best = key
	if best != "" and transport != null and transport.call("pick", rid, entries[best].data.id):
		_next[best] = tick + 20
