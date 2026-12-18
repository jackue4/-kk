extends Node3D
## 关卡小地图（2026-12-10 用户：「左上角不要玩家牌，要做成地图，所有大世界的关卡都一样，只有大厅才用角色牌，pc 端也是一样的」）。
## 大世界 / 搜打撤新图的小地图由 raid_hud.gd 建（数据源 = raid_manager）；涩谷、万仙斗法场、新手教学场这类不建搜打撤管理器的关卡，
## 由 hud.gd（_tick_level_map）建这个节点挂在关卡下，它自己当 minimap.gd 的 mgr：
##   · 底图（PF-14h，R-41，用户定方案 A）：优先用离线烘焙的静态底图（BAKES 表；_tasks/minimap/bake_level_minimap.gd 烘焙，
##     放在各关卡内容包的 textures/minimap.png，经 Content 取用）。用上静态底图时不建 SubViewport、不建拍摄相机和环境、不重拍。
##     代价：底图不显示实时破坏后的楼（以后要显示再评估实时拍摄）。
##   · 退路（没有烘焙图 / 尺寸不对 / 内容包没就绪，或 --pf14h-baseline）：老的实时拍摄——一台俯视的正交相机
##     （SubViewport，共用关卡的 3D 世界、自己的亮环境、不开雾）以主角为中心拍一张 SPAN 米见方的图，走出四分之一再重拍一次（只拍那一帧）。
##   · minimap.gd 走「固定底图」模式（map_tex）。
##   · 标记：enemies / air_foes 组里活着的 = 红点（_dots）；Boss 导演（boss_kit 的 bk_director 及子类）手上的 boss = 红菱（_bosses）。
##   · 小地图本体是屏幕层控件，放在 hud 下、左上角（手机 / 电脑一样）。
## 对照开关 --pf14h-baseline：底图、Boss 查找、标记扫描、循环折回全部走 PF-14h 之前的旧路径。
## 故意不写 class_name：const LevelMap := preload("res://scripts/vivid/level_minimap.gd")。

const Minimap := preload("res://scripts/minimap.gd")
const SPAN := 640.0            # 一张底图覆盖的边长（米）；小地图远景半径 260 米，留出旋转余量
const RES := 256
const RESNAP_K := 0.25         # 主角离底图中心超过 SPAN × 这个数就重拍
const MAP_POS := Vector2(16.0, 12.0)
const PENDING_MAX_S := 120.0   # 循环关卡等地图数据读完（period() > 0）最多等这么久，过了就退回实拍

## PF-14h 静态底图表。键 = 关卡脚本路径（hud 挂载条件：关卡没有搜打撤管理器）。
##   id：main._enter_level 用的关卡 id（烘焙工具 / 探针进图用）；
##   pack / rel：内容包和包内路径（经 Content.ensure / load_res 取，不 preload）；
##   tiles：烘焙时以 (0, 0) 为中心拍 tiles × tiles 张 SPAN 米见方的图（每张 RES 像素 = 2.5 米 / 像素，和实拍同精度），拼成一张；
##   pad：循环世界（period > 0）四边按周期折回补的像素：涩谷周期 1920 米 = 3 × 640，人在接缝边上时远景 260 米也落在图内；
##   period：循环周期（米），和关卡 period() 对不上（地图改了没重烘）就退回实拍。
## 斗法场 BOUND 330、教学场 BOUND 160：2 × 2 张覆盖 ±640 米，人走到边上远景 260 米也在图内。
## 底图中心固定在 (0, 0)，边长 = bake_span()。
const BAKES := {
	"res://scripts/city/city_level.gd": {"id": "city", "pack": "map_shibuya", "rel": "textures/minimap.png", "tiles": 3, "pad": 128, "period": 1920.0},
	"res://scripts/brawl/brawl_level.gd": {"id": "brawl", "pack": "level_brawl", "rel": "textures/minimap.png", "tiles": 2, "pad": 0, "period": 0.0},
	"res://scripts/tutor/tutor_level.gd": {"id": "tutor_basic", "pack": "level_tutor", "rel": "textures/minimap.png", "tiles": 2, "pad": 0, "period": 0.0},
}
## 拍底图前要藏起来的会动的东西（烘焙 / 探针对比用，见 hide_dynamic）
const DYN_GROUPS: Array[String] = ["enemies", "air_foes", "remote_players", "brawl_fighters", "swordsmen"]

var host: Node                 # 关卡本体
var player: Node3D
var cam: Node                  # CameraRig（minimap 读 yaw）
var font: Font
var touch := false
var ui_parent: Node            # 小地图控件挂到哪（hud）
var map: Control
var bake_mode := false         # 烘焙工具 / 探针建的：只建拍摄视口（实拍逻辑），不建小地图控件、不自动拍

# minimap.gd 读的 mgr 字段：level / level.world 不能是空的（这里都指自己），没有的字段它会跳过
var level: Node3D
var world: Node3D
var _dots: Array = []
var pings: Array = []          # 联机局内别人撤离时闪的点（net_v2/raid_view.gd 写），格式同 raid_manager.pings
var search: Node = null        # 联机局内寻宝符照出的搜点（net_v2/raid_bag.gd 挂上），没有就不画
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
var _env: Environment
var _env_align := false        # PF-55h C：GL Compatibility 下让小地图环境的着色器特化开关和主视口一致（只在实拍退路里有效）

# PF-14h
var baseline := false          # --pf14h-baseline：全走旧路径
var static_ok := false         # 用上了静态底图（没有视口、不重拍）
var static_key := ""           # BAKES 的键
var static_why := ""           # 没用上静态底图的原因（探针报）
## PF-14h 返工：hud 在 main.level 一赋值就挂小地图，这时涩谷还没读 meta（data 为空，period() = 0，读图在 prewarm 里异步做）。
## 循环关卡先进「等数据」状态：不建视口、小地图先藏着，每帧看一眼 period()，读完再核对周期、取底图（只核对一次）。
var _pending_t := -1.0         # >= 0：在等关卡数据（秒）
var _static_pack := ""         # ensure 过的内容包（离开时 release）
var _tex_info: Dictionary = {} # map_tex 每帧返回的同一份字典（不每帧新建）
var _directors: Array = []     # 关卡下的 Boss 导演（有 boss / boss_script 字段的直接子节点），挂上时登记
var _reg_bosses: Array = []    # register_boss 登记的 Boss（以后别的玩法直接登记用）
var _seen := {}
# PF-14h 打点（探针读）：本脚本 _process 累计微秒、其中标记扫描、拍底图（CPU 侧；渲染另由探针看帧时）
var pf14h_us := 0
var pf14h_scan_us := 0
var pf14h_snap_us := 0
var pf14h_frames := 0


func _ready() -> void:
	level = self
	world = self
	var args := OS.get_cmdline_user_args()
	baseline = args.has("--pf14h-baseline")
	if bake_mode:
		static_why = "bake_mode"
	elif baseline:
		static_why = "baseline"
	else:
		_load_static(true)
	if _pending_t >= 0.0:
		_tex_info = {"tex": _placeholder(), "center": Vector2.ZERO, "span": SPAN}
	elif not static_ok:
		_build_shooter(args)
	if bake_mode:
		return
	if not baseline:
		_hook_host()
	map = Minimap.new()
	map.set("big_tag", touch)
	map.set("mgr", self)
	map.set("font", font)
	map.position = MAP_POS
	map.add_to_group("touch_ui")
	(ui_parent if ui_parent != null else self).add_child(map)


## 实拍退路：拍摄用的 SubViewport + 正交相机 + 自己的亮环境（PF-14h 之前 _ready 里的那段，原样搬过来）
func _build_shooter(args: PackedStringArray) -> void:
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
	_env = env
	_env_align = RenderingServer.get_current_rendering_method() == "gl_compatibility" \
			and not (args.has("--pf55h-baseline") or args.has("--pf55h-baseline-c"))
	_align_env()
	_shot_cam.environment = env
	_shot_cam.current = true
	_vp.add_child(_shot_cam)
	_tex_info = {"tex": _vp.get_texture(), "center": _center, "span": SPAN}


## PF-14h：按关卡脚本查 BAKES，经 Content 取静态底图。取不到就留 static_ok = false（退回实拍），原因写进 static_why。
## 经自动加载节点 /root/Content 调用（同 city_props.gd：--check-only 和 -s 自检脚本里全局名 Content 不一定能解析）。
func _load_static(allow_wait: bool) -> void:
	if host == null or not is_instance_valid(host) or host.get_script() == null:
		static_why = "no_host"
		return
	var key := (host.get_script() as Script).resource_path
	if not BAKES.has(key):
		static_why = "no_bake_entry"
		return
	var b: Dictionary = BAKES[key]
	var per := float(b["period"])
	if per > 0.0:
		var hp := float(host.call("period")) if host.has_method("period") else -1.0
		if hp == 0.0 and allow_wait:
			# 关卡数据还没读完（涩谷：data 为空或 meta 还没解析）：等读完再核对
			_pending_t = 0.0
			static_why = "pending"
			return
		if not is_equal_approx(hp, per):
			static_why = "period_mismatch" if hp != 0.0 else "period_timeout"
			push_warning("[lvmap] %s 的循环周期（%.0f 米）和底图表（%.0f 米）对不上，退回实拍；地图改了要重烘底图" % [key, hp, per])
			return
	var content: Node = get_tree().root.get_node_or_null("Content")
	if content == null:
		static_why = "no_content"
		return
	var pack: String = String(b["pack"])
	var rel: String = String(b["rel"])
	var legacy: bool = OS.get_cmdline_user_args().has("--pf62b-baseline")
	if legacy:
		# 保留旧版先查文件再尝试同步取包的顺序，供冷启动对照。
		var path: String = String(content.call("path", pack, rel))
		if path.is_empty() or not ResourceLoader.exists(path):
			static_why = "not_baked"
			return
		if not bool(content.call("ensure", pack)):
			content.call("release", pack)
			static_why = "pack_not_ready"
			return
	elif not bool(content.call("is_ready", pack)):
		# 入口负责等包和归还引用；失败走实拍，HUD 不再发起下载。
		static_why = "pack_not_ready"
		return
	var t: Texture2D = content.call("load_res", pack, rel, "Texture2D") as Texture2D
	var px: int = bake_px(b)
	if t == null or t.get_width() != px or t.get_height() != px:
		if legacy:
			content.call("release", pack)
		static_why = "not_baked" if t == null and not legacy else "bad_size"
		if t != null or legacy:
			push_warning("[lvmap] 底图 %s/%s 尺寸不对（要 %d²），退回实拍；重跑 _tasks/minimap/bake_level_minimap.gd" % [pack, rel, px])
		return
	if legacy:
		_static_pack = pack
	static_key = key
	static_ok = true
	static_why = ""
	_tex_info = {"tex": t, "center": Vector2.ZERO, "span": bake_span(b)}


## 等数据时给 minimap.gd 的占位图（1 × 1 底色；小地图这时藏着，进图黑场里也看不到）
func _placeholder() -> Texture2D:
	var img := Image.create(1, 1, false, Image.FORMAT_RGB8)
	img.fill(Color(0.16, 0.18, 0.24))
	return ImageTexture.create_from_image(img)


## 等数据状态每帧调：period() 有值了（或等超时）就核对一次周期，取底图；取不到退回实拍
func _poll_pending(dt: float) -> void:
	_pending_t += dt
	var hp := float(host.call("period")) if host != null and is_instance_valid(host) and host.has_method("period") else -1.0
	if hp == 0.0 and _pending_t < PENDING_MAX_S:
		return
	_pending_t = -1.0
	_load_static(false)
	if not static_ok:
		_build_shooter(OS.get_cmdline_user_args())


## 静态底图的边长（像素）
static func bake_px(b: Dictionary) -> int:
	return int(b["tiles"]) * RES + 2 * int(b["pad"])


## 静态底图覆盖的边长（米），中心 (0, 0)
static func bake_span(b: Dictionary) -> float:
	return float(bake_px(b)) * SPAN / float(RES)


## PF-14h：接关卡的循环折回信号；Boss 导演在挂上时登记（不再隔几秒遍历关卡树）
func _hook_host() -> void:
	if host == null or not is_instance_valid(host):
		return
	if host.has_signal("wrapped"):
		host.connect("wrapped", _on_wrapped)
	for c: Node in host.get_children():
		_maybe_director(c)
	host.child_entered_tree.connect(_maybe_director)


## 关卡直接子节点里的 Boss 导演（boss_kit 的 bk_director.gd 及子类：有 boss 和 boss_script 字段）
func _maybe_director(n: Node) -> void:
	if ("boss" in n) and ("boss_script" in n) and not _directors.has(n):
		_directors.append(n)


## 别的玩法可以直接登记自己的 Boss（有 global_position 的节点）；释放后自动剔除
func register_boss(n: Node3D) -> void:
	if n != null and not _reg_bosses.has(n):
		_reg_bosses.append(n)


## 循环世界折回（city_level.wrapped）：实拍底图的中心跟着挪（两头一模一样，不用重拍）；标记马上重扫，不等 0.25 秒
## 静态底图：中心固定 (0, 0)、图已按周期补边，主角折回后还在图内，不用动
func _on_wrapped(off: Vector3) -> void:
	if not static_ok and _center.x < 1.0e8:
		_center += Vector2(off.x, off.z)
		_tex_info["center"] = _center
	_scan_t = 0.0


func _exit_tree() -> void:
	if map != null and is_instance_valid(map):
		map.queue_free()
	if host != null and is_instance_valid(host) and host.child_entered_tree.is_connected(_maybe_director):
		host.child_entered_tree.disconnect(_maybe_director)
	if _static_pack != "":
		var content: Node = get_tree().root.get_node_or_null("Content") if get_tree() != null else null
		if content != null:
			content.call("release", _static_pack)
		_static_pack = ""
	_tex_info = {}


func _process(dt: float) -> void:
	if bake_mode:
		return
	if _pending_t >= 0.0:
		_poll_pending(dt)
		if _pending_t >= 0.0:
			if map != null and map.visible:
				map.visible = false
			return
	if player == null or not is_instance_valid(player):
		return
	var t0 := Time.get_ticks_usec()
	if not static_ok:
		var p3 := player.global_position
		var p := Vector2(p3.x, p3.z)
		# 进图头几秒在补拍：从天上落下来那一段有空间跳跃的光柱 / 隧道之类的东西，会被拍进底图
		_age += dt
		if p.distance_to(_center) > SPAN * RESNAP_K or (_age >= _next_fix and _next_fix > 0.0):
			var ts := Time.get_ticks_usec()
			_snap(p3)
			pf14h_snap_us += Time.get_ticks_usec() - ts
			_next_fix = [-1.0, 3.0, 8.0, 16.0, -1.0][clampi(snaps, 0, 4)] as float
	if baseline:
		map.position = MAP_POS
	elif map.position != MAP_POS:
		map.position = MAP_POS
	map.visible = true
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.25
		var tsc := Time.get_ticks_usec()
		if baseline:
			_scan_old()
		else:
			_scan()
		pf14h_scan_us += Time.get_ticks_usec() - tsc
	pf14h_us += Time.get_ticks_usec() - t0
	pf14h_frames += 1


## 以 p 为中心拍一张底图（只渲染这一帧）
func _snap(p3: Vector3) -> void:
	_center = Vector2(p3.x, p3.z)
	_tex_info["center"] = _center
	_shot_cam.global_position = Vector3(p3.x, maxf(p3.y, 0.0) + 900.0, p3.z)
	_align_env()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	snaps += 1
	if OS.get_cmdline_user_args().has("--lvmap-dump"):
		_dump.call_deferred()


## 烘焙工具 / 探针用（bake_mode）：以 c 为中心按实拍逻辑拍一张，等画完读回（RGB8，RES × RES）
func shoot_image(c: Vector3) -> Image:
	_snap(c)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


## 烘焙工具 / 探针用：拍之前把会动的东西（主角、飞剑、怪、修士、Boss、特效）藏起来。返回 [[节点, 原来是否可见], …]，拍完交给 restore_dynamic
func hide_dynamic() -> Array:
	var saved: Array = []
	var nodes: Array = []
	if player != null and is_instance_valid(player):
		nodes.append(player)
	var m: Node = get_tree().current_scene
	if m != null:
		var sw: Variant = m.get("swords")
		if sw is Node3D:
			nodes.append(sw)
	for g: String in DYN_GROUPS:
		nodes.append_array(get_tree().get_nodes_in_group(g))
	if Vfx.root != null and is_instance_valid(Vfx.root):
		nodes.append(Vfx.root)
	if host != null and is_instance_valid(host):
		for c: Node in host.get_children():
			if ("boss" in c) and ("boss_script" in c):
				var bo: Variant = c.get("boss")
				if bo is Node3D and is_instance_valid(bo):
					nodes.append(bo)
	for n: Variant in nodes:
		if n is Node3D and is_instance_valid(n) and (n as Node3D).visible:
			saved.append([n, true])
			(n as Node3D).visible = false
	return saved


func restore_dynamic(saved: Array) -> void:
	for it: Array in saved:
		if is_instance_valid(it[0]):
			(it[0] as Node3D).visible = bool(it[1])


## PF-55h C（网页着色器链接）：GL Compatibility 按环境给每个材质编不同的程序（特化位），小地图自带的环境（不开雾、无天空、
## 着色器内色调映射）会让每个城市材质在主视口那套之外再编一套。这里只把决定特化位的几项对齐主视口，画面上全部中和掉：
##   · 雾（DISABLE_FOG / USE_DEPTH_FOG / USE_SUN_SCATTER）：开关、模式、太阳散射照抄主视口，但密度、高度雾密度都为 0，
##     起止距离推到 9 万米外 → 雾量恒为 0，像素不变。背景纯色 + 开雾时引擎会多画一遍「只有雾的天空」（另编一个天空程序），
##     所以开雾时把 SubViewport 设成透明背景：清屏颜色照旧，只是 alpha 为 0（minimap 着色器只取 rgb）。
##   · 天空（USE_RADIANCE_MAP）：借主视口同一个 Sky（辐照图已由主视口算好），环境光仍是纯色、反射源仍是背景（纯色 = 不用），
##     着色器里两处采样都由运行时开关关着，不取样。
##   · 色调映射（APPLY_TONEMAPPING）：主视口要后期（调色 / 辉光 / SSAO / 缩放）时，小地图开中性调色（亮度 / 对比 / 饱和度 = 1），
##     色调映射跟着挪到后期；小地图仍是线性映射，值不变。代价：后期多一次 sRGB → 线性 → sRGB 近似往返，
##     8 位 sRGB 值 ≥ 64 的差 ≤ 0.3 级，48 左右暗 1 级，≤ 32 的深暗部最多暗约 7 级（主视口本来就走这条路）。
## Forward+（桌面档）不按环境特化程序，不对齐，和改前完全一样。
## PF-14h：用上静态底图时根本不建这套环境，这段只在实拍退路（没烘焙的关卡 / --pf14h-baseline）和烘焙工具里生效。
func _align_env() -> void:
	if not _env_align or _env == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var src: Environment = null
	var main_cam := vp.get_camera_3d()
	if main_cam != null and main_cam.environment != null:
		src = main_cam.environment
	elif vp.world_3d != null:
		src = vp.world_3d.environment
	if src == null:
		return
	var env := _env
	env.fog_enabled = src.fog_enabled
	env.fog_mode = src.fog_mode
	env.fog_sun_scatter = src.fog_sun_scatter
	env.fog_density = 0.0
	env.fog_height_density = 0.0
	env.fog_depth_curve = 1.0
	env.fog_depth_begin = 90000.0
	env.fog_depth_end = 100000.0
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0
	_vp.transparent_bg = src.fog_enabled
	env.sky = src.sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	var post := src.glow_enabled or src.ssao_enabled or src.adjustment_enabled \
			or (src.background_mode == Environment.BG_CANVAS and src.tonemap_mode != Environment.TONE_MAPPER_LINEAR) \
			or not is_equal_approx(vp.scaling_3d_scale, 1.0)
	env.adjustment_enabled = post
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.0
	env.adjustment_saturation = 1.0
	env.adjustment_color_correction = null


func _dump() -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_jpg("res://_shots/preview/lvmap_%d.jpg" % snaps, 0.9)


## minimap.gd 固定底图模式。PF-14h：返回同一份字典（静态底图 / 实拍的中心在 _snap、_on_wrapped 里改），
## 图源对象不变，minimap.gd 那边不会重设 terrain 参数
func map_tex(_p: Vector3) -> Dictionary:
	if baseline:
		return {"tex": _vp.get_texture(), "center": _center, "span": SPAN}
	return _tex_info


## minimap.gd 固定底图模式还会要关卡点表（撤离点）：这类关卡没有
func map_marks(_layer: Variant) -> Array:
	return []


## PF-14h 标记扫描：两组活着的单位 = 红点（去重表复用，不每次新建）；Boss 从登记的导演手上取，不遍历关卡树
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
		var b: Variant = (d as Node).get("boss")
		if b is Node3D and is_instance_valid(b) and (b as Node3D).is_visible_in_tree():
			_bosses.append({"state": 1, "pos": (b as Node3D).global_position, "node": b})
	for i in range(_reg_bosses.size() - 1, -1, -1):
		var rb: Variant = _reg_bosses[i]
		if not is_instance_valid(rb):
			_reg_bosses.remove_at(i)
			continue
		if (rb as Node3D).is_visible_in_tree():
			_bosses.append({"state": 1, "pos": (rb as Node3D).global_position, "node": rb})


## PF-14h 之前的扫描（--pf14h-baseline）：每次新建去重表，Boss 每 3 秒遍历关卡树找
func _scan_old() -> void:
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
	for b: Variant in _boss_nodes:      # 不写成 b: Node：Boss 退场被删后，给类型变量赋已释放的实例会报错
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
