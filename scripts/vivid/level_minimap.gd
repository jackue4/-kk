extends Node3D
## 关卡小地图（2026-12-10 用户：「左上角不要玩家牌，要做成地图，所有大世界的关卡都一样，只有大厅才用角色牌，pc 端也是一样的」）。
## 大世界 / 搜打撤新图的小地图由 raid_hud.gd 建（数据源 = raid_manager）；涩谷、万仙斗法场、新手教学场这类不建搜打撤管理器的关卡，
## 由 hud.gd（_tick_level_map）建这个节点挂在关卡下，它自己当 minimap.gd 的 mgr：
##   · 底图：一台俯视的正交相机（SubViewport，共用关卡的 3D 世界、自己的亮环境、不开雾）以主角为中心拍一张 SPAN 米见方的图，
##     走出四分之一再重拍一次（只拍那一帧）；minimap.gd 走「固定底图」模式（map_tex）。
##   · 标记：enemies / air_foes 组里活着的 = 红点（_dots）；关卡下有 boss_name 的节点（boss_kit 的 Boss）= 红菱（_bosses）。
##   · 小地图本体是屏幕层控件，放在 hud 下、左上角（手机 / 电脑一样）。
## 故意不写 class_name：const LevelMap := preload("res://scripts/vivid/level_minimap.gd")。

const Minimap := preload("res://scripts/minimap.gd")
const SPAN := 640.0            # 一张底图覆盖的边长（米）；小地图远景半径 260 米，留出旋转余量
const RES := 256
const RESNAP_K := 0.25         # 主角离底图中心超过 SPAN × 这个数就重拍

var host: Node                 # 关卡本体
var player: Node3D
var cam: Node                  # CameraRig（minimap 读 yaw）
var font: Font
var touch := false
var ui_parent: Node            # 小地图控件挂到哪（hud）
var map: Control

# minimap.gd 读的 mgr 字段：level / level.world 不能是空的（这里都指自己），没有的字段它会跳过
var level: Node3D
var world: Node3D
var _dots: Array = []
var no_exits := true           # minimap.gd：圆盘下面不写「撤离点 / 传送阵」那行
var _bosses: Array = []

var _vp: SubViewport
var _shot_cam: Camera3D
var _center := Vector2(1.0e9, 1.0e9)
var _scan_t := 0.0
var _boss_t := 0.0
var _boss_nodes: Array = []
var _age := 0.0
var _next_fix := 3.0
var snaps := 0                 # 自检用：拍了几次底图


func _ready() -> void:
	level = self
	world = self
	_vp = SubViewport.new()
	_vp.size = Vector2i(RES, RES)
	_vp.world_3d = get_viewport().world_3d
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.positional_shadow_atlas_size = 0
	add_child(_vp)
	_shot_cam = Camera3D.new()
	_shot_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_shot_cam.size = SPAN
	_shot_cam.near = 1.0
	_shot_cam.far = 2400.0
	_shot_cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)      # 朝下：画面上方 = -Z、右 = +X（和 minimap 着色器的 uv 一致）
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_shot_cam.environment = env
	_shot_cam.current = true
	_vp.add_child(_shot_cam)
	map = Minimap.new()
	map.set("big_tag", touch)
	map.set("mgr", self)
	map.set("font", font)
	map.position = Vector2(16.0, 12.0)
	map.add_to_group("touch_ui")
	(ui_parent if ui_parent != null else self).add_child(map)


func _exit_tree() -> void:
	if map != null and is_instance_valid(map):
		map.queue_free()


func _process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var p3 := player.global_position
	var p := Vector2(p3.x, p3.z)
	# 进图头几秒在补拍：从天上落下来那一段有空间跳跃的光柱 / 隧道之类的东西，会被拍进底图
	_age += dt
	if p.distance_to(_center) > SPAN * RESNAP_K or (_age >= _next_fix and _next_fix > 0.0):
		_snap(p3)
		_next_fix = [-1.0, 3.0, 8.0, 16.0, -1.0][clampi(snaps, 0, 4)] as float
	map.position = Vector2(16.0, 12.0)
	map.visible = true
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.25
		_scan()


## 以 p 为中心拍一张底图（只渲染这一帧）
func _snap(p3: Vector3) -> void:
	_center = Vector2(p3.x, p3.z)
	_shot_cam.global_position = Vector3(p3.x, maxf(p3.y, 0.0) + 900.0, p3.z)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	snaps += 1
	if OS.get_cmdline_user_args().has("--lvmap-dump"):
		_dump.call_deferred()


func _dump() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_jpg("res://_shots/preview/lvmap_%d.jpg" % snaps, 0.9)


## minimap.gd 固定底图模式
func map_tex(_p: Vector3) -> Dictionary:
	return {"tex": _vp.get_texture(), "center": _center, "span": SPAN}


## minimap.gd 固定底图模式还会要关卡点表（撤离点）：这类关卡没有
func map_marks(_layer: Variant) -> Array:
	return []


func _scan() -> void:
	_dots.clear()
	var seen := {}
	for g: String in ["enemies", "air_foes"]:
		for n: Node in get_tree().get_nodes_in_group(g):
			if seen.has(n) or not (n is Node3D) or n == player or not (n as Node3D).is_visible_in_tree():
				continue
			seen[n] = true
			if n.has_method("is_alive") and not bool(n.call("is_alive")):
				continue
			_dots.append((n as Node3D).global_position)
	# Boss（boss_kit：有 boss_name 和 hp_ratio 的节点）：关卡树大，隔几秒找一次
	_boss_t -= 0.25
	if _boss_t <= 0.0:
		_boss_t = 3.0
		_boss_nodes.clear()
		if host != null and is_instance_valid(host):
			for c: Node in host.get_children():
				_find_boss(c, 0)
	_bosses.clear()
	for b: Node in _boss_nodes:
		if is_instance_valid(b) and (b as Node3D).is_visible_in_tree():
			_bosses.append({"state": 1, "pos": (b as Node3D).global_position, "node": b})


func _find_boss(n: Node, depth: int) -> void:
	if n is Node3D and n.get("boss_name") != null and n.has_method("hp_ratio"):
		_boss_nodes.append(n)
		return
	if depth >= 2:
		return
	for c: Node in n.get_children():
		_find_boss(c, depth + 1)
