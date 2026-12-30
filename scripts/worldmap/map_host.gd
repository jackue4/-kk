extends Node
## 一关的地图数据：底图、探索进度、自己插的点。小地图（scripts/minimap.gd）建它、挂在自己下面，跟着关卡来去；
## 世界地图页也从这里拿数据。电脑按 M 开关世界地图。
## 故意不写 class_name：const MapHost := preload("res://scripts/worldmap/map_host.gd")

const MapSheet := preload("res://scripts/worldmap/map_sheet.gd")
const MapExplore := preload("res://scripts/worldmap/map_explore.gd")
const MapView := preload("res://scripts/worldmap/map_view.gd")
const Marks := preload("res://scripts/worldmap/map_markers.gd")
const Feeds := preload("res://scripts/worldmap/map_feeds.gd")
const WorldMap := preload("res://scripts/worldmap/world_map.gd")

const SETTLE := 0.6            # 落地后站稳这么久才开始记探索：进图头几帧主角还在原点
const JUMP := 60.0             # 一帧挪这么远算传送，重新等站稳

signal loaded

static var current: Node       # 现在这一关的；别的系统要开世界地图、插点时用

var mgr: Node                  # raid_manager 或 level_minimap
var sheet := MapSheet.new()
var explore := MapExplore.new()
var level_id := ""
var page: CanvasLayer          # 世界地图，第一次打开才建，之后留着
var load_us := 0               # 载底图一共花了多少、最长的一步多少（微秒）
var load_max := 0
var us := 0                    # 探针读：每帧耗时累计（微秒）

var _coming: MapSheet          # 还在一片片载的底图
var _wait := 0.0
var _settle := SETTLE
var _last := Vector2.INF
var _lite := OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _saved := 0.0


func _ready() -> void:
	current = self
	var lv: Variant = mgr.get("host")
	if lv == null or not is_instance_valid(lv):
		lv = mgr.get("level")
	level_id = MapSheet.id_of(lv as Node, mgr.get("geo"))
	explore.setup(sheet)
	Marks.add_source("raid", Feeds.raid.bind(mgr), self)
	_try_load()


func _exit_tree() -> void:
	explore.save()
	if is_instance_valid(page):
		page.call("shut", true)
		page.queue_free()
	Marks.clear_owner(self)
	if current == self:
		current = null
		Marks.clear()


func _notification(what: int) -> void:
	# 关页面、切后台：网页上不一定等得到 _exit_tree
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		explore.save()


## 底图在关卡自己的内容包里，进图时就等好了；万一这一刻还没好，隔半秒再看，不自己去下载
func _try_load() -> void:
	var pack := MapSheet.pack_of(level_id)
	if pack == "":
		_wait = INF
		return
	var content := get_tree().root.get_node_or_null("Content")
	if content == null or not bool(content.call("is_ready", pack)):
		_wait = 0.5
		return
	_wait = INF
	var t0 := Time.get_ticks_usec()
	if _coming == null:
		_coming = MapSheet.new()
		if not _coming.load_from(content, level_id):
			return
	elif not _coming.load_tile(content):
		return
	load_max = maxi(load_max, Time.get_ticks_usec() - t0)
	load_us += Time.get_ticks_usec() - t0
	if not _coming.ready:
		_wait = 0.0      # 下一帧接着载
		return
	t0 = Time.get_ticks_usec()
	sheet = _coming
	MapSheet.drop_warm()      # 切片现在由 sheet 拿着
	explore = MapExplore.new()
	explore.setup(sheet)
	_put_pins()
	loaded.emit()
	load_max = maxi(load_max, Time.get_ticks_usec() - t0)
	load_us += Time.get_ticks_usec() - t0


func _process(dt: float) -> void:
	# 网页 / 手机三帧看一次走到哪一格；底图还在载、新格子正在淡入时照旧每帧
	_saved += dt
	if _lite and _saved < 0.045 and _wait == INF and explore._fading.is_empty():
		return
	dt = _saved
	_saved = 0.0
	var t0 := Time.get_ticks_usec()
	_step(dt)
	us += Time.get_ticks_usec() - t0


func _step(dt: float) -> void:
	if _wait < INF:
		_wait -= dt
		if _wait <= 0.0:
			_try_load()
	var pl := player()
	if pl == null:
		return
	var p := Vector2(pl.global_position.x, pl.global_position.z)
	if _loading() or p.distance_squared_to(_last) > JUMP * JUMP:
		_settle = SETTLE
	_last = p
	if _settle > 0.0:
		_settle -= dt
		return
	explore.tick(p, dt)


func _unhandled_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_M and can_open():
		open_world()
		get_viewport().set_input_as_handled()


func _loading() -> bool:
	var m := get_tree().current_scene
	return m != null and is_instance_valid(m.get("_map_loading"))


func can_open() -> bool:
	return not get_tree().paused and not _loading() and player() != null


func open_world() -> void:
	if not can_open():
		return
	if not is_instance_valid(page):
		page = WorldMap.new()
		page.set("host", self)
		get_tree().root.add_child(page)
	page.call("open")


## 这一关的分圈线；没有搜打撤的关卡没有
func rings() -> Array:
	var g: Variant = mgr.get("geo") if is_instance_valid(mgr) else null
	return g.call("map_rings") if g is Object and is_instance_valid(g) and (g as Object).has_method("map_rings") else []


# ---------- 主角 ----------

func player() -> Node3D:
	var p: Variant = mgr.get("player") if is_instance_valid(mgr) else null
	return p as Node3D if is_instance_valid(p) and (p as Node).is_inside_tree() else null


## 身体朝哪（弧度，0 = 朝北）
func facing() -> float:
	var pl := player()
	var v: Variant = pl.get("visual") if pl != null else null
	return (v as Node3D).rotation.y if is_instance_valid(v) and v is Node3D else 0.0


func cam_yaw() -> float:
	var c: Variant = mgr.get("cam") if is_instance_valid(mgr) else null
	return float(c.get("yaw")) if is_instance_valid(c) else 0.0


# ---------- 自己插的点 ----------

func add_pin(p: Vector2) -> String:
	if explore.pins.size() >= MapExplore.PINS_MAX:
		drop_pin("pin:0")      # 满了就顶掉最早的
	explore.pins.append([p.x, p.y, 0])
	explore.mark_dirty()
	_put_pins()
	return "pin:%d" % (explore.pins.size() - 1)


func drop_pin(id: String) -> void:
	var i := int(id.trim_prefix("pin:"))
	if not id.begins_with("pin:") or i < 0 or i >= explore.pins.size():
		return
	# 后面的编号会往前挪，追踪也跟着挪
	var t := int(Marks.tracked.trim_prefix("pin:")) if Marks.tracked.begins_with("pin:") else -1
	explore.pins.remove_at(i)
	explore.mark_dirty()
	for k in MapExplore.PINS_MAX + 1:
		Marks.remove("pin:%d" % k)
	_put_pins()
	if t >= 0 and t != i:
		Marks.tracked = "pin:%d" % (t - 1 if t > i else t)


func _put_pins() -> void:
	for i in explore.pins.size():
		var q: Array = explore.pins[i]
		Marks.add("pin:%d" % i, "pin", Vector3(float(q[0]), 0.0, float(q[1])), {"owner": self})
