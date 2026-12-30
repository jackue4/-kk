extends Node3D
## 没有搜打撤管理器的关卡（联机房间、斗法场、观光）用的小地图数据源：hud.gd（_tick_level_map）建它、挂在关卡下，
## 它代替 raid_manager 当 minimap.gd 的 mgr，把附近的敌人和 Boss 报上去。
##   · 底图、探索、世界地图都在 scripts/worldmap/ 里，这里不管；
##   · 标记：enemies / air_foes 组里活着的 = _dots；Boss 导演（boss_kit 的 bk_director 及子类）手上的 boss = _bosses；
##   · 小地图本体是屏幕层控件，挂在 hud 下、左上角（手机 / 电脑一样）。
## 2026-12-28 MAP-01：俯拍底图的视口、烘好的俯拍图和它们的核对逻辑全删了，换成离线底图。
## 故意不写 class_name：const LevelMap := preload("res://scripts/vivid/level_minimap.gd")。

const Minimap := preload("res://scripts/minimap.gd")
const MAP_POS := Vector2(16.0, 12.0)
const SCAN_EVERY := 0.25

var host: Node                 # 关卡本体
var player: Node3D
var cam: Node                  # CameraRig（小地图读 yaw）
var font: Font
var touch := false
var ui_parent: Node            # 小地图控件挂到哪（hud）
var map: Control

# map_feeds.gd 按 raid_manager 的字段名来取；没有的字段它会跳过
var level: Node3D
var _dots: Array = []
var _bosses: Array = []
var pings: Array = []          # 联机局内别人撤离时闪的点（net_v2/raid_view.gd 写），格式同 raid_manager.pings
var search: Node = null        # 联机局内寻宝符照出的搜点（net_v2/raid_bag.gd 挂上），没有就不画
var _extracts: Array = []      # 联机局内开着的撤离阵（net_v2/raid_view.gd 写）：{id, pos, kind, name}
## 和 raid_manager.EX_KINDS 一致；不引用它，联机不为几个颜色去编译整条单机搜打撤
const EX_COLS := {"paid": Color(1.0, 0.82, 0.35), "boss": Color(1.0, 0.5, 0.4), "rune": Color(1.0, 0.95, 0.6)}

var _scan_t := 0.0
var _directors: Array = []     # 关卡下的 Boss 导演，挂上时登记
var _reg_bosses: Array = []    # register_boss 登记的
var _seen := {}


func _ready() -> void:
	level = self
	if is_instance_valid(host):
		for c: Node in host.get_children():
			_maybe_director(c)
		host.child_entered_tree.connect(_maybe_director)
	map = Minimap.new()
	map.set("touch", touch)
	map.set("mgr", self)
	map.set("font", font)
	map.position = MAP_POS
	map.add_to_group("touch_ui")
	(ui_parent if ui_parent != null else self).add_child(map)


func _exit_tree() -> void:
	if is_instance_valid(map):
		map.queue_free()
	if is_instance_valid(host) and host.child_entered_tree.is_connected(_maybe_director):
		host.child_entered_tree.disconnect(_maybe_director)


## 关卡直接子节点里的 Boss 导演（有 boss 和 boss_script 字段）
func _maybe_director(n: Node) -> void:
	if ("boss" in n) and ("boss_script" in n) and not _directors.has(n):
		_directors.append(n)


## 撤离阵画什么颜色，和 raid_manager.ex_col 一个用法
func ex_col(kind: String) -> Color:
	return EX_COLS.get(kind, Color(0.4, 0.95, 1.0))


## 别的玩法可以直接登记自己的 Boss（有 global_position 的节点）；释放后自动剔除
func register_boss(n: Node3D) -> void:
	if n != null and not _reg_bosses.has(n):
		_reg_bosses.append(n)


func _process(dt: float) -> void:
	if not is_instance_valid(player):
		return
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN_EVERY
		_scan()


func _scan() -> void:
	_dots.clear()
	_seen.clear()
	for g: String in ["enemies", "air_foes"]:
		for n: Node in get_tree().get_nodes_in_group(g):
			if _seen.has(n) or not (n is Node3D) or n == player or not (n as Node3D).is_visible_in_tree():
				continue
			_seen[n] = true
			if n.has_method("is_alive") and not bool(n.call("is_alive")):
				continue
			_dots.append((n as Node3D).global_position)
	_bosses.clear()
	for i in range(_directors.size() - 1, -1, -1):
		var d: Variant = _directors[i]
		if not is_instance_valid(d):
			_directors.remove_at(i)
			continue
		_add_boss((d as Node).get("boss"))
	for i in range(_reg_bosses.size() - 1, -1, -1):
		var rb: Variant = _reg_bosses[i]
		if not is_instance_valid(rb):
			_reg_bosses.remove_at(i)
			continue
		_add_boss(rb)


func _add_boss(b: Variant) -> void:
	if not is_instance_valid(b) or not (b is Node3D) or not (b as Node3D).is_visible_in_tree():
		return
	var nm: Variant = (b as Node3D).get("boss_name")
	_bosses.append({"state": 1, "pos": (b as Node3D).global_position, "node": b, "name": nm if nm is String else ""})
