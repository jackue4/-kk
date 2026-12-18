extends VBoxContainer
## GM「时段」页（2026-12-16，负责人：「做一个gm工具，快速让我看各个时段的光照」；2026-12-17 从单独的 F6 面板并进 F10 面板，见 _tasks/gm/gm_pages.gd）。
## 涩谷里按 F10 → 时段；启动参数 `--tod-gm` = 进图就开着这一页。
##   拖时间条 / 点时段按钮 = 把钟点停在那里；「快进一天」= 从现在的钟点连着走完一天看过渡（收起面板照样走）；「跟随游戏时间」= 还给公共时钟。
##   地点按钮把人送过去（房间里有别人时不给用）。
## 只改自己这台机器画出来的钟点：公共时钟、存档、别人看到的都不动。
## 故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Views := preload("res://_tasks/city_tod/tod_boot.gd")

const HOURS := [["清晨", 5.4], ["上午", 9.0], ["正午", 12.0], ["下午", 15.4], ["金色午后", 17.3], ["黄昏", 18.7], ["蓝调", 19.8], ["入夜", 20.6], ["深夜", 23.0]]
## 机位名（tod_boot.VIEWS）→ 按钮上的字
const PLACES := {"core": "路口", "air": "高空俯瞰", "shrine": "神宫参道", "take": "竹下通", "dogen": "道玄坂", "sea": "海岸", "pocket": "异象口袋"}
const SPEEDS := [30.0, 60.0, 180.0]      # 快进一天用多少秒

var level: Node3D
var mood: Node

var playing := false
var _panel: Node
var _spd := 1
var _sl: HSlider
var _time_l: Label
var _state_l: Label
var _hour_btns := {}
var _play_btn: Button
var _spd_btn: Button
var _live_btn: Button


static func can(_host: Node, lv: Node) -> bool:
	var m: Variant = lv.get("_mood")
	return is_instance_valid(m) and (m as Object).has_method("gm_hour")


func setup(p: Node) -> void:
	_panel = p
	level = p.get("_level")
	mood = level.get("_mood")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _step(d: float) -> void:
	pick(fposmod(float(mood.get("hour")) + d, 24.0))


func pick(h: float) -> void:
	playing = false
	mood.call("gm_hour", h)


func live() -> void:
	playing = false
	mood.call("gm_hour", -1.0)


func play() -> void:
	playing = not playing


func go(id: String) -> void:
	if not P.alone(_panel.get("_host")):
		return
	var ve: Variant = (_panel.get("_host") as Node).get("_veh")
	if is_instance_valid(ve) and bool((ve as Node).get("driving")):
		_panel.call("close_panel")
		(ve as Node).call("leave", true)
	for v: Array in Views.VIEWS:
		if v[0] == id:
			Views._put(level, _place, v)


func _place(lv: Node, p: Vector3, yaw: float, pitch: float, zoom: float, fly: bool) -> void:
	var pl: Node3D = lv.get("player")
	if fly:
		pl.set("st", 2)       # Player.St.FLY
		pl.global_position = p
	else:
		pl.call("force_ground")
		pl.global_position = Vector3(p.x, float(lv.call("floor_at", p.x, p.z)) + 0.05, p.z)
	pl.set("velocity", Vector3.ZERO)
	pl.call("face_now", yaw)
	(lv.get("cam") as Node).call("snap", yaw, pitch, zoom)
	lv.set("_last", Vector3(INF, 0, 0))
	lv.set("_last_phys", Vector2(INF, 0))


func _process(dt: float) -> void:
	if playing:
		mood.call("gm_hour", fposmod(float(mood.get("hour")) + 24.0 * dt / float(SPEEDS[_spd]), 24.0))
	if is_visible_in_tree():
		_sync()


# ---------- 页面 ----------

func _build() -> void:
	var head := HBoxContainer.new()
	add_child(head)
	_time_l = VK.label("00:00", 28, Color(1.0, 0.86, 0.45), true)
	_time_l.custom_minimum_size.x = 96.0
	head.add_child(_time_l)
	_state_l = P.note(head, "")
	_state_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_sl = HSlider.new()
	_sl.min_value = 0.0
	_sl.max_value = 23.95
	_sl.step = 0.05
	_sl.custom_minimum_size = Vector2(0.0, 34.0)
	_sl.focus_mode = Control.FOCUS_NONE
	_sl.value_changed.connect(pick)
	add_child(_sl)

	var sr := P.row(self)
	P.btn(sr, "早一小时", _step.bind(-1.0))
	P.btn(sr, "晚一小时", _step.bind(1.0))
	_live_btn = P.btn(sr, "跟随游戏时间", live)
	var hr := P.row(self)
	for h: Array in HOURS:
		_hour_btns[h[1]] = P.btn(hr, str(h[0]), pick.bind(float(h[1])))
	var pr := P.row(self)
	_play_btn = P.btn(pr, "快进一天", play)
	_spd_btn = P.btn(pr, "", func() -> void: _spd = (_spd + 1) % SPEEDS.size())
	P.note(self, "去看看（房间里有别人时不能用）")
	var gr := P.row(self)
	for id: String in PLACES:
		P.btn(gr, PLACES[id], go.bind(id))


func _sync() -> void:
	var h: float = mood.get("hour")
	var mins := int(h * 60.0 + 0.5) % 1440
	_time_l.text = "%02d:%02d" % [mins / 60, mins % 60]
	_sl.set_value_no_signal(h)
	var following := float(mood.get("_pin")) < 0.0
	_state_l.text = "快进中" if playing else ("跟随游戏时间" if following else "已停在这个时间（只影响自己这边）")
	for k: float in _hour_btns:
		P.mark(_hour_btns[k], not following and not playing and absf(h - k) < 0.03)
	P.mark(_play_btn, playing)
	_play_btn.text = "暂停" if playing else "快进一天"
	_spd_btn.text = "%d 秒走完" % int(SPEEDS[_spd])
	P.mark(_live_btn, following)
