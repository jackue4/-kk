extends "res://scripts/city/city_level_env.gd"
## 涩谷全向十字路口（2026-12-09 新关卡）：按 GSI 高程 + PLATEAU 实测楼高 + OSM 路网还原路口周围 1 公里（核心 ±512 米能拆，外圈到 ±1024 米是远景）。
## 楼是网格不是方块：完整的楼 = 烘好的立面网格（city_world.gd）；楼的破坏走 DK 通用破坏（city_dk.gd → scripts/destruct_kit/）：打到的地方换成体素，打穿承重就整段坍塌。
## 关卡契约同 ex_level（solid_at / blocked / y_cap / floor_at …），主角移动的约束照抄 ex_level（地形是平滑的，没有方块台阶）。
## 启动：`Godot --path . res://scripts/city/city_test.tscn`（不改 main.gd，见 city_boot.gd）。
## 调试键：G 在准星处炸一下（小）/ H 大炸（容易塌）/ J 显示统计 / K 回路口。
## 故意不写 class_name：用 preload 引用。
## PF-55e：环境 / 界面 / 光晕 / 黑场归因拆到 city_level_env.gd（本文件继承它，只搬代码，字段和方法名不变），见那个文件开头。

signal exit_requested
## 12-09 晚循环世界：人飞过接缝被折回到另一头的那一帧发（offset = 这一下挪了多少，±period）。
## 关卡里别的跟着人走的东西（怪、boss、它们的特效）接这个信号一起挪；固定的点比距离前先用 near(p, 人)
signal wrapped(offset: Vector3)
const CityWorld := preload("res://scripts/city/city_world.gd")
const CityDk := preload("res://scripts/city/city_dk.gd")
const Destruct := preload("res://scripts/destruct.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")      # 通用稳帧套件（2026-12-11 PK-01）
const CeZones := preload("res://scripts/city_ext/ce_zones.gd")      # CE-01 外圈分区（默认开，`-- --city-districts=off` 关）
const CePatch := preload("res://scripts/city_ext/ce_patch.gd")
const CeBuild := preload("res://scripts/city_ext/ce_build.gd")
const CelMode := preload("res://scripts/cel/cel_mode.gd")
const CoData := preload("res://scripts/city_coast/co_data.gd")      # CO-01 海岸 / 盘山公路 / 列车（默认开，`-- --city-coast=off` 关 = 原来的循环世界）
const CoBuild := preload("res://scripts/city_coast/co_build.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")      # MC-01 樱丘街区（默认开，`-- --city-machi=off` 关 = 原来的空草坪和外圈楼）
const McPatch := preload("res://scripts/city_machi/mc_patch.gd")
const McBuild := preload("res://scripts/city_machi/mc_build.gd")
const CuSkin := preload("res://scripts/city_up/cu_skin.gd")          # CU-01 全城升级：高楼墙面贴图（默认开，`-- --city-up=off` 关）
const CityLife := preload("res://scripts/city_life/cl_life.gd")        # CL-01 店面贴图 / 街边小件 / 车流 / 行人（默认开，`-- --city-life=off` 关）
const HrPatch := preload("res://scripts/city_hero/hr_patch.gd")       # HR 十字路口精品楼（hero.bin 有就开，`-- --city-hero=off` 关）
const HrBuild := preload("res://scripts/city_hero/hr_build.gd")

const STEP_UP := 1.2            # 平滑地形 + 路沿：1.2 米以内走上去（瓦砾堆也是），再高是墙
const BODY_HEAD := 1.6
const BODY_H := 2.1
const BODY_R := 0.42
const AIR_LIFT := 1.0
const TERR_LIFT := 2.25
const RAMP_MIN := 0.55
const RAMP_K := 0.4
const RAMP_MAX := 1.5
const MANTLE_SPD := 12.0
const RAMP_DIRS: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
		Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(0.7071, -0.7071), Vector2(-0.7071, -0.7071)]
const WARP_MIN := 6.0
## 老数据（meta 里没有 period）才用的边界；12-09 晚起循环世界、没有边界（用户：「从一头飞到另一头，不要空气墙阻挡的感觉」）
const BOUND := 560.0
## 折回时一起挪的特效：离人这么近的（Vfx.root 下的）
const WRAP_FX_R := 400.0
const FLY_CAP := 420.0
## 2026-12-09 用户：「将这个地图作为一个单独的关卡上传到游戏内，元婴可进」→ 主城头顶第 5 颗星球（hub_planets.gd），main._enter_level("city") 建。
## 没有搜打撤管理器（raid = null）：回主城 = 往高空飞（星球的口径：主城往上飞进星球，这里往上飞出去），飞过 EXIT_Y 发 exit_requested；死了 main 照常送回主城
const EXIT_Y := 360.0
## 出生：路口东南角（八公口那边）朝西北看 QFRONT / 109 方向（参考图的机位）
const SPAWN := Vector3(22.0, 0.0, 26.0)
const SPAWN_YAW := 0.85

var player: Player
var cam: CameraRig
var net: Node = null
var raid: Node = null
var data: CityData
var world: CityWorld
## 2026-12-10 DK-01：楼的破坏走 DK 通用破坏（city_dk.gd）。2026-12-12 老的体素系统和 `--city-old-destruct` 对照开关删掉，DK 是唯一路径。
## dk = DK 世界节点（dk_bench 等通用自检按这个名字找）、dk_city = 涩谷的接线
var dk: Node3D = null
var dk_city: CityDk = null
var _raid_glue: Node = null      # scripts/city_raid/city_raid.gd（搜打撤接线、小地图底图）
var debug_keys := false          # city_test.tscn 里开（city_boot 设）：只管藏掉顶上的提示。调试键 2026-12-17 都并进 F10 GM 面板（gm_places / gm_blast）
var _exit_sent := false
var _tip_t := 6.0                # 进图后顶上那句「往高空飞就回主城」显示的秒数
var worst_frame_ms := 0.0
var wall_bumps := 0
var ceil_bumps := 0
var wraps := 0                   # 自检：折回了几次

var _floor: StaticBody3D
var _last := Vector3(INF, 0, 0)
var _last_phys := Vector2(INF, 0)
var _bump_t := 0.0
var _v_pre := Vector3.ZERO
var _early: Node
var _old_far := 4000.0
var _old_hook: Callable
var _flare_k := 0.0
var _mood: Node = null           # scripts/city/city_mood.gd（氛围预设，12-14）
var ext: Node3D = null           # scripts/city_ext/ce_build.gd（CE-01 外圈分区视觉）
var coast: CoData = null         # scripts/city_coast/（CO-01）：城市四边接的海岸；空 = 循环世界
var coast_view: Node3D = null
var machi: McData = null         # scripts/city_machi/（MC-01）：街区的数据与碰撞；空 = 没开
var machi_view: Node3D = null
var up: Node = null                 # scripts/city_up/（CU-01）高楼墙面贴图
var life: CityLife = null           # scripts/city_life/（CL-01）
var hero_view: Node3D = null        # scripts/city_hero/hr_build.gd（HR 十字路口精品楼，挂在 world 下）
var _shadow_px := 0                 # CO-01 进城临时提过太阳阴影图（离场还原）
var _edge_t := 0.0               # 走到最远的海面被拦下来时，提示还显示几秒
# 光晕强度仍逐帧平滑，昂贵的楼体遮挡查询按墙钟最多 10 Hz。
var _flare_next_usec := 0
var _flare_occluded := false
var _load_baseline := false
var _load_ready := false
## PF-55c：关卡对象构造的时刻（main._enter_level 里 load(脚本) + new() 之后、add_child 之前）。
## 探针拿它和 load_timings.started（_ready 时刻）把进场那一帧拆成「入口同步段」与「关卡 _ready 之后」两截，
## 见 _tasks/perf/pf55c_black_frames.gd。只读一个时间戳，不影响加载流程。
var created_usec := Time.get_ticks_usec()
## PF-55f：预热分段打印开关（见 _warm_trace）
var _warm_trace_on: bool = OS.get_cmdline_user_args().has("--warm-trace")


func _ready() -> void:
	process_priority = 10
	process_physics_priority = 50
	# 进图入口还在同帧读出生点，真正的工序由它已等待的 prewarm 放行。
	set_process(false)
	set_physics_process(false)
	set_process_unhandled_input(false)
	load_timings = CityData.LoadTimings.new()
	get_tree().process_frame.connect(load_timings.sample_frame)
	# 紧跟加载采样连上：两者同一口径（_ready 起、每帧开头），长帧编号和「最长帧」对得上。
	_trace_last = load_timings.started
	get_tree().process_frame.connect(_trace_frame)
	_load_baseline = OS.get_cmdline_user_args().has("--pf55-baseline")
	if _load_baseline:
		await _load_city(false)
	else:
		# Boss 导演挂好后会立即安排预热，先就绪日光才能编到实战用的变体。
		_load_sky()


func _load_city(sliced: bool) -> void:
	var tree := get_tree()
	data = CityData.new()
	if not await data.load_all(load_timings, tree, not sliced):
		# 让入口按失败状态返回，避免用半读完的地图接管玩家和相机。
		return
	# CE-01 外圈分区（默认开，`-- --city-districts=off` 关）：数据载入后、世界搭建前在内存里补丁（挖外圈合成楼 / 加新楼 / 抬坡），scripts/city_ext/
	if CeZones.enabled():
		var tc := Time.get_ticks_usec()
		await CePatch.apply(data, tree if sliced else null)
		if not is_inside_tree():
			return
		load_timings.mark("外圈分区补丁（含让帧）", tc)
	if CoData.enabled():
		var tk := Time.get_ticks_usec()
		var co := CoData.new()
		if co.open(data.package_dir + "coast.bin"):
			coast = co
			data.coast = co
		load_timings.mark("海岸数据", tk)
	if McData.enabled():
		var tm := Time.get_ticks_usec()
		var mc := McData.new()
		if mc.open(data.package_dir + "machi.bin"):
			machi = mc
			await McPatch.apply(data, mc, tree if sliced else null)
			if not is_inside_tree():
				return
		load_timings.mark("樱丘街区补丁（含让帧）", tm)
	# HR 十字路口精品楼（_tasks/city_hero/DESIGN.md）：格子网格里挖掉要换的楼、换大屏行；没有 hero.bin 就什么都不做
	if HrPatch.enabled():
		var th := Time.get_ticks_usec()
		await HrPatch.apply(data, tree if sliced else null)
		if not is_inside_tree():
			return
		load_timings.mark("十字路口精品楼补丁（含让帧）", th)
	if sliced:
		await tree.process_frame
	if sliced:
		_show_load_stage("搭建楼体、道路和街景")
		await tree.process_frame
	else:
		_load_sky()
	world = CityWorld.new()
	world.name = "City"
	world.mobile = mobile
	world.target = player
	# 合并：搜打撤的空地扫描（city_geo.open_at 读地面层 B 通道）和小地图底图（city_raid._bake_map 按 4 字节步长读）要整张 RGBA8 地面栅格，
	# 建城时先不做 PF-89 的地面压缩，搜打撤挂好以后再压（_connect_play_area 末尾）
	world.machi = machi
	world.keep_ground_rgba = not OS.get_cmdline_user_args().has("--city-no-raid")
	add_child(world)
	if not await world.setup(data, load_timings, sliced):
		return
	var td := Time.get_ticks_usec()
	dk_city = CityDk.new()
	add_child(dk_city)
	dk_city.build(self)
	dk = dk_city.dk
	load_timings.mark("DK 破坏接线", td)
	if data.has_meta(HrPatch.META):
		td = Time.get_ticks_usec()
		hero_view = HrBuild.new()
		if not await hero_view.call("setup", self, sliced):
			hero_view.free()
			hero_view = null
		if not is_inside_tree():
			return
		load_timings.mark("十字路口精品楼建模（含让帧）", td)
	if sliced:
		await tree.process_frame
	if sliced:
		await tree.process_frame
	var t := Time.get_ticks_usec()
	_load_ready = true
	_connect_play_area(sliced)
	load_timings.mark("玩家落脚、镜头与界面", t)
	if CeZones.enabled():
		t = Time.get_ticks_usec()
		ext = CeBuild.new()
		add_child(ext)
		await ext.call("setup", self, sliced)
		if _mood != null:
			_mood.call("refresh")      # 分区的招牌刚建好，对上现在的时辰
		load_timings.mark("外圈分区建模（含让帧）", t)
	if coast != null:
		t = Time.get_ticks_usec()
		coast_view = CoBuild.new()
		add_child(coast_view)
		await coast_view.call("setup", self, sliced)
		if _mood != null:
			_mood.call("coast_ready", coast_view)
		# 山坡多是斜面：法线偏移加大一档，受光面不长阴影麻点；电脑上把太阳阴影图提到 4096（离场还原），树影边缘不起锯齿
		_sun_bias()
		if not mobile and _quality_far <= 0.0 and cam != null:
			cam.cam.far = maxf(cam.cam.far, 4200.0)      # 站在海上要看得见对面的山
		if not mobile and not OS.has_feature("web") and CelMode.level == 0:
			_shadow_px = 4096
			RenderingServer.directional_shadow_atlas_set_size(_shadow_px, true)
		load_timings.mark("海岸建模（含让帧）", t)
		if CityLife.enabled():
			t = Time.get_ticks_usec()
			life = CityLife.new()
			add_child(life)
			await life.setup(self, sliced)
			if _mood != null:
				_mood.call("refresh")
			load_timings.mark("城市生活（含让帧）", t)
	if machi != null:
		t = Time.get_ticks_usec()
		machi_view = McBuild.new()
		add_child(machi_view)
		await machi_view.call("setup", self, sliced)
		if _mood != null:
			_mood.call("refresh")
		load_timings.mark("樱丘街区建模（含让帧）", t)
	if CuSkin.enabled():
		up = CuSkin.new()
		add_child(up)
		up.call("setup", self)
		if _mood != null:
			_mood.call("refresh")
	if _mood != null:
		_mood.call("lamps_ready")      # 路灯照在地上的光：三处的灯都建好了再收


func _connect_play_area(adjust_entry_height: bool) -> void:
	_old_hook = Vfx.terrain_hook
	Destruct.attach(self)
	_floor = StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(6.0, 2.0, 6.0)
	fcs.shape = fsh
	_floor.add_child(fcs)
	add_child(_floor)
	_build_ui()
	if cam != null:
		_old_far = cam.cam.far
		cam.cam.far = 2600.0      # 循环世界：四周 8 个邻格的复制体至少还有一整格（1920 米）远，雾 + 远处小到看不清
		if mobile and not OS.get_cmdline_user_args().has("--pf98-baseline"):
			cam.occl_step = 0.5      # PF-98：手机档镜头遮挡采样步长 0.25 → 0.5（每点要查楼高，涩谷的楼是大块多边形）
		if mobile and not pf93_base:
			cam.cam.far = PF93_FAR      # PF-93：手机档视距收短（雾在 city_level_env 跟着收），远处楼和邻格复制体都不画
		# PF-93：--pf93-far=N 覆盖视距（对照用），砍掉远处楼和循环邻格复制体的绘制；雾用 --cenv=fogb:..,foge:.. 跟着收
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--pf93-far="):
				cam.cam.far = clampf(float(a.get_slice("=", 1)), 100.0, 2600.0)
				print("[PF93] 视距 ", cam.cam.far)
		cam.floor_fn = _cam_floor
		cam.occl_fn = _cam_occl
	# 2026-12-10 搜打撤（scripts/city_raid/，CR-01）：挂修仙局内循环 raid_manager（刷怪点 / 搜点 / 撤离 / 陨落），建好塞进 raid。
	# 合并：origin/develop 在 _ready 最后建；本地是分帧载入（PF-55），入口读出生点时城还没建好（拿到的是 SPAWN 占位点），
	# 所以挂在这里、放人之前：下面按搜打撤挑的出生点把人整个挪过去
	_raid_glue = (load("res://scripts/city_raid/city_raid.gd") as GDScript).new()
	_raid_glue.name = "CityRaid"
	_raid_glue.set("level", self)
	add_child(_raid_glue)
	if world.keep_ground_rgba:
		# PF-89：搜打撤扫完空地、烘完底图，CPU 地面栅格压成 RG8（常驻 −8 MB）
		data.compact_ground()
	if player != null:
		player.bound = 1.0e9
		var sp := spawn_point()
		if adjust_entry_height:
			# 入口可能已经加了星球落地的高空偏移，只补占位点与实测出生点的差（搜打撤的随机出生点连水平位置一起挪）。
			player.global_position += sp - SPAWN
			if _spawn_overridden():
				player.face_now(spawn_yaw())
			if cam != null:
				cam.snap(spawn_yaw() if _spawn_overridden() else cam.yaw, cam.pitch, cam.zoom)
		player.ground_ref = sp.y
		_floor.global_position = sp - Vector3(0, 1.0, 0)
	_early = _Tick.new()
	(_early as _Tick).cb = func(_dt: float) -> void:
		if player != null:
			_v_pre = player.velocity
	_early.process_priority = -100
	add_child(_early)
	print("[city] 载入 %.0f ms：楼 %d 栋（能拆 %d）、楼体网格 %d 格" % [data.load_ms, data.count - 1, int(data.meta.get("core_buildings", 0)), data.tiles.size()])
	# 氛围（scripts/city/city_mood.gd）：全图一个时辰，按公共时钟走（12-16）；`--city-hour=` 钉死钟点、`--city-mood=old` = 原来的画面
	_mood = (load("res://scripts/city/city_mood.gd") as GDScript).new()
	_mood.name = "CityMood"
	add_child(_mood)
	_mood.call("setup", self)
	Perf.attach(self, {"sun": sun, "env": env, "dk": dk, "period": period(), "tier": (2 if OS.has_feature("web") else 1) if mobile else 0, "steps": world.perf_steps()})


func _exit_tree() -> void:
	# 手动中断切场时，先解除加载采样；未接管时不重置别处的镜头或特效钩子。
	if load_timings != null and get_tree().process_frame.is_connected(load_timings.sample_frame):
		get_tree().process_frame.disconnect(load_timings.sample_frame)
	_stop_trace()
	if env == null:
		return
	if _cel_node != null and is_instance_valid(_cel_node):
		_cel_node.set("scene_lines", 0.0)
	if _shadow_px > 0 and CelMode.level == 0:
		RenderingServer.directional_shadow_atlas_set_size(int(get_tree().current_scene.get_meta("pf84_shadow_atlas", 2048)) if get_tree().current_scene != null else 2048, true)
	# 硬阴影是全局设置：三渲二开着（cel_mode ≥ 1 档）就是它要的，关着的时候还原项目设置
	if CelMode.level == 0:
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
	if not _load_ready:
		return
	Destruct.detach(self)
	Vfx.terrain_hook = _old_hook if _old_hook.is_valid() else Callable()
	if cam != null:
		cam.floor_fn = Callable()
		cam.occl_fn = Callable()
		cam.cam.far = _old_far
	if player != null:
		player.ground_ref = 0.0
		player.bound = Player.BOUND


# ---------- 契约 ----------

func ground(x: float, z: float) -> float:
	# 有些相机和过场查询早于地图加载完成，用同一个占位高度。
	return data.height(x, z) if _load_ready else SPAWN.y


func floor_at(x: float, z: float, y := INF) -> float:
	if not _load_ready:
		return SPAWN.y
	var h := data.height(x, z)
	var below := (maxf(y, h) + BODY_HEAD) if y < 1.0e8 else 1.0e9
	return maxf(h, world.solid_h(x, z, below))


func spawn_point() -> Vector3:
	if not _load_ready:
		return SPAWN
	if _raid_glue != null:      # 2026-12-10 搜打撤：外城一圈随机出生（city_raid.gd）
		var o: Vector3 = _raid_glue.call("spawn_override")
		if o.is_finite():
			return o
	return Vector3(SPAWN.x, floor_at(SPAWN.x, SPAWN.z) + 0.05, SPAWN.z)


func spawn_yaw() -> float:
	if _spawn_overridden():
		return float(_raid_glue.get("spawn_yaw"))
	return SPAWN_YAW


func _spawn_overridden() -> bool:
	return _raid_glue != null and Vector3(_raid_glue.call("spawn_override")).is_finite()


## 从主城星球跳过来：一睁眼在路口上空这么高（main._enter_level 用）
func sky_arrive_h() -> float:
	return 70.0


## 背景虚化（back_blur.gd）的范围：人周围 640 米以内清楚，再往外慢慢虚（12-09 晚循环世界起跟着人走：在接缝那儿也一样）
func scene_bounds() -> Array:
	if coast != null and player != null:      # 接了海岸：视野开阔，远山和对岸不虚
		return [Vector3(player.global_position.x, 0.0, player.global_position.z), 3600.0, 2400.0]
	if data != null and data.period > 0.0 and player != null:
		return [Vector3(player.global_position.x, 0.0, player.global_position.z), 640.0, 420.0]
	return [Vector3.ZERO, 640.0, 420.0]


# ---------- 循环世界 ----------

## 世界周期（米），0 = 不循环
func period() -> float:
	return data.period if data != null else 0.0


## 坐标折回循环的那一格 [-period/2, period/2)
func wrap(p: Vector3) -> Vector3:
	return data.wrap(p) if data != null else p


## 固定点 p 离 ref 最近的那个「像」（比距离 / 算朝向前先用它）
func near(p: Vector3, ref: Vector3) -> Vector3:
	return data.near(p, ref) if data != null else p


## 人出了那一格（|x| 或 |z| > period/2）：整个挪到另一头。地形 / 楼 / 街景两头一模一样（邻格复制体），
## 镜头的平滑缓存、身上的拖尾 / 披风 / 悬浮的刀、身边的特效一起挪，看上去什么都没发生
func _wrap_player() -> void:
	var P := period()
	if P <= 0.0:
		return
	var p := player.global_position
	var h := P * 0.5
	var off := Vector3.ZERO
	if p.x >= h:
		off.x = -P
	elif p.x < -h:
		off.x = P
	if p.z >= h:
		off.z = -P
	elif p.z < -h:
		off.z = P
	if off == Vector3.ZERO:
		return
	wraps += 1
	player.global_position = p + off
	_last += off
	if _last_phys.x != INF:
		_last_phys += Vector2(off.x, off.z)
	_floor.global_position += off
	for k: String in ["_lsword_tail", "_dodge_from"]:
		var v: Variant = player.get(k)
		if v is Vector3:
			player.set(k, (v as Vector3) + off)
	_shift_tree(player, off)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		for ch: Node in Vfx.root.get_children():
			if ch is Node3D and (ch as Node3D).global_position.distance_to(p) < WRAP_FX_R:
				_shift_node(ch as Node3D, off)
			elif ch.get("_pts") is PackedVector3Array:
				_shift_node(ch as Node3D, off)       # 世界坐标的拖尾（节点在原点、点是世界坐标）：看它的点离人近不近
	if cam != null:
		for k: String in ["_rq_piv", "_fly_piv", "_piv_prev", "_tp_prev", "_eye", "_rq_focus_p", "_rq_follow_p", "_req_piv"]:
			var v: Variant = cam.get(k)
			if v is Vector3 and (v as Vector3).is_finite():
				cam.set(k, (v as Vector3) + off)
		cam.global_position += off
	wrapped.emit(off)


## 脚下的东西（列车）带着人走：人、落脚板、移动约束记的上一帧位置和镜头一起挪 off，镜头跟着车头转 yaw
func ride_shift(off: Vector3, yaw: float) -> void:
	player.global_position += off
	_last += off
	if _last_phys.x != INF:
		_last_phys += Vector2(off.x, off.z)
	_floor.global_position += off
	if cam != null:
		for k: String in ["_rq_piv", "_fly_piv", "_piv_prev", "_tp_prev", "_eye", "_rq_focus_p", "_rq_follow_p", "_req_piv"]:
			var v: Variant = cam.get(k)
			if v is Vector3 and (v as Vector3).is_finite():
				cam.set(k, (v as Vector3) + off)
		cam.global_position += off
		cam.yaw += yaw


## 一个节点挪 off：世界坐标的点列（拖尾 _pts、披风 _pos / _prev / _last）挪点；自己放在世界里的（top_level）挪位置
func _shift_node(n: Node3D, off: Vector3) -> void:
	var pts: Variant = n.get("_pts")
	if pts is PackedVector3Array:
		var a := pts as PackedVector3Array
		if a.is_empty() or a[a.size() - 1].distance_to(player.global_position - off) > WRAP_FX_R:
			return
		for i in a.size():
			a[i] += off
		n.set("_pts", a)
		return
	if n.get("_prev") is PackedVector3Array and n.get("_pos") is PackedVector3Array:
		for k: String in ["_pos", "_prev"]:
			var b := n.get(k) as PackedVector3Array
			for i in b.size():
				b[i] += off
			n.set(k, b)
		if n.get("_last") is Vector3:
			n.set("_last", (n.get("_last") as Vector3) + off)
		return
	n.global_position += off


func _shift_tree(root: Node, off: Vector3) -> void:
	for ch: Node in root.get_children():
		if ch is Node3D:
			var n := ch as Node3D
			if n.get("_pts") is PackedVector3Array or (n.get("_prev") is PackedVector3Array and n.get("_pos") is PackedVector3Array):
				_shift_node(n, off)
			elif n.top_level:
				n.global_position += off
		_shift_tree(ch, off)


## 回主城：飞到 EXIT_Y 以上就走；快到了在顶上提示还差多少米。进图头几秒也提示一句怎么回去
# 高空提示按显示的整米值比较，避免悬停时每帧格式化同一句话。
static var _pf98b_base: bool = OS.get_cmdline_user_args().has("--pf98b-baseline")
var _pf98b_exit_meters: int = -1


## 接了海岸后山有两百多米高、列车从山顶上空过，离场高度跟着抬高
func _exit_y() -> float:
	return EXIT_Y if coast == null else EXIT_Y + 200.0


func _tick_exit(dt: float) -> void:
	if player == null or _exit_hint == null or _exit_sent:
		return
	if get_parent() != null and bool(get_parent().get("_switching")):
		return          # 还在载入 / 跳跃到达的演出里：提示等画面出来了再开始计时
	var y := player.global_position.y
	_tip_t = maxf(_tip_t - dt, 0.0)
	if coast != null and _edge_t > 0.0:
		_edge_t -= dt
		_exit_hint.text = "前面是一望无际的外海，先回岸边吧"
		_pf98b_exit_meters = -1
		_exit_hint.visible = true
		return
	if raid != null and is_instance_valid(raid) and bool(raid.get("running")):
		# 2026-12-10 搜打撤：只能走撤离传送阵 / 陨落离开（飞上去就走 = 东西白带走），提示交给搜打撤的 HUD
		if _exit_hint.visible:
			_exit_hint.visible = false
		return
	if y > _exit_y() - 110.0:
		var meters: int = maxi(int(_exit_y() - y), 0)
		if _pf98b_base or _pf98b_exit_meters != meters:
			_exit_hint.text = "再往上飞 %d 米 · 离开涩谷回主城" % meters
			_pf98b_exit_meters = meters
		if _pf98b_base or not _exit_hint.visible:
			_exit_hint.visible = true
	else:
		_pf98b_exit_meters = -1
		var show_tip: bool = _tip_t > 0.0 and not debug_keys
		if show_tip and (_pf98b_base or _exit_hint.text != "涩谷 · 往高空飞就能回主城"):
			_exit_hint.text = "涩谷 · 往高空飞就能回主城"
		if _pf98b_base or _exit_hint.visible != show_tip:
			_exit_hint.visible = show_tip
	if y > _exit_y():
		_exit_sent = true
		_exit_hint.visible = false
		exit_requested.emit()


## PF-55f：`-- --warm-trace` 时打印带帧号的预热分段（[warm-trace] city …），网页探针 --gl-trace 按控制台时刻对齐 GL 编译 / 链接
func _warm_trace(step: String) -> void:
	if _warm_trace_on:
		print("[warm-trace] city %s +%.1f ms（帧 %d）" % [step, float(Time.get_ticks_usec() - load_timings.started) / 1000.0,
				Engine.get_process_frames()])


func prewarm(_timeout := 10.0) -> float:
	if load_timings.wall_ms > 0.0:
		return load_timings.wall_ms / 1000.0
	var tree := get_tree()
	_warm_trace("prewarm 开始")
	if not _load_baseline:
		_show_load_stage("读取地图")
		await tree.process_frame
		await _load_city(true)
	_warm_trace("地图载入完")
	if not _load_ready:
		tree.process_frame.disconnect(load_timings.sample_frame)
		_stop_trace()
		push_error("[city] 数据载入失败，返回主城")
		_leave_failed_entry.call_deferred()
		return 0.0
	if not _load_baseline:
		_show_load_stage("预热场景")
	# 保留原碎块样本及四帧预热；PF-52a 的楼体样本仍走原入口。
	# PF-55f：网页 PF-50 冷缓存这一帧 2.16 s（界面首绘、碎块、尘土三样的着色器挤在同一帧编译）。分帧阶段改成
	# 界面先画一帧、碎块一帧、尘土一帧；样本和位置不变，四帧等待照旧从尘土提交后算。同步基线（--pf55-baseline）保持原样。
	if not _load_baseline:
		await tree.process_frame
		_warm_trace("界面首绘完")
	var t := Time.get_ticks_usec()
	world.debris.piece(spawn_point() + Vector3(0, -30, 0), Vector3.ZERO, Vector3.ONE * 0.2, Color.GRAY)
	if not _load_baseline:
		await tree.process_frame
		_warm_trace("碎块样本画完")
	world.debris.dust(spawn_point() + Vector3(0, -30, 0), Vector3.ZERO, 0.2, 0.2)
	# DK 四边形 / 完整楼 DK 变体 / 瓦砾堆材质在镜头前摆一帧（city_dk.warm）
	if not _load_baseline:
		await tree.process_frame
		_warm_trace("尘土样本画完")
	var c3 := get_viewport().get_camera_3d()
	dk_city.warm(c3.global_position - c3.global_basis.z * 6.0 if c3 != null else spawn_point() + Vector3(0, 2, 0))
	t = load_timings.mark("预热样本提交", t)
	for _i in 4:
		await tree.process_frame
	# 2026-12-11 PK-01：网页上等 GL 的着色器编译排空（pk_gl.settle，最多 10 秒），算进预热等待
	await (load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("settle", tree)
	load_timings.warm_wait_ms = float(Time.get_ticks_usec() - t) / 1000.0
	_warm_trace("预热样本四帧画完")
	tree.process_frame.disconnect(load_timings.sample_frame)
	_stop_trace()
	var mode := "同步基线" if _load_baseline else "分阶段"
	load_timings.print_summary(mode + ("/分层包" if data.layered_grid else "/旧包"))
	# PF-55c：编号 #1 = _ready 起到下一帧开头（含同帧挂 Boss 导演和第一次渲染）；只列前 TRACE_MAX_ROWS 条。
	print("[city] 黑场长帧（>%d ms）%d/%d 帧：%s" % [int(TRACE_LONG_MS), _trace_long, _trace_idx,
		" ; ".join(_trace_rows) if not _trace_rows.is_empty() else "无"])
	set_process(true)
	set_physics_process(true)
	set_process_unhandled_input(true)
	# 开发工具等地图和镜头就绪再挂载，发布包也无需加载 _tasks 下的脚本。
	# PF-55e：面板连同依赖首编约 300 ms，原来在 prewarm 完成那一帧现编（黑场长帧）。改成黑幕揭开后由 _DebugMount
	# 每帧读一个文件（叶子在前），全部进缓存后再挂面板；F10 在挂上之前不响应（进图后约一两秒）。
	# 主控 2026-12-10（演示冲刺，用户要求演示包带调试面板）：去掉 is_debug_build 限制，发布模板只要带 pf58_debug 特性也挂面板。
	# 正式导出预设 custom_features 为空，不受影响；性能采集仍默认关（map_perf_sampler.enabled=false）。
	# 主场景已有常驻入口时，由它按需创建面板；独立测试场景保留原来的挂法。
	if (OS.has_feature("editor") or OS.has_feature("pf58_debug")) and not get_parent().has_node("GameDebugEntry"):
		var dm := _DebugMount.new()
		dm.name = "DebugMount"
		dm.level = self
		add_child(dm)
	# PF-101：这里先登记，等通用预热也结束、遮罩仍盖着时再放主视口的读屏缓冲。
	preload("res://scripts/pf100_screen_buf.gd").arm_level_release(self)
	return load_timings.wall_ms / 1000.0


func _mount_debug_panel() -> void:
	const PANEL_PATH := "res://_tasks/bigmap/map_debug_panel.gd"
	# 内部调试导出可以省略开发脚本，入口仍能正常完成加载。
	if is_queued_for_deletion() or not ResourceLoader.exists(PANEL_PATH):
		return
	var script := load(PANEL_PATH) as GDScript
	if script == null:
		return
	var panel: CanvasLayer = script.new()
	panel.name = "MapDebugPanel"
	panel.call("setup", self)
	add_child(panel)


## PF-55e：调试面板的分帧挂载（只在开发会话建）。等切场锁放开（黑幕已揭开）后：先逐个文件查依赖（每帧查一个），
## 再按叶子在前每帧 load 一个没进缓存的，最后调 _mount_debug_panel 并删掉自己。跟着关卡一起释放，关卡中途退出也不留协程。
class _DebugMount extends Node:
	const PANEL_PATH := "res://_tasks/bigmap/map_debug_panel.gd"
	var level: Node
	var _stack: Array = []          # [路径, 依赖已展开?]，深度优先
	var _seen := {}
	var _order: Array[String] = []  # 叶子在前
	var _keep: Array = []           # 拿着读到的脚本，挂面板前不被放掉
	var _started := false

	func _process(_dt: float) -> void:
		if not is_instance_valid(level) or level.get_tree().paused or bool(level.get_parent().get("_switching")):
			return
		if not _started:
			_started = true
			if not ResourceLoader.exists(PANEL_PATH):
				queue_free()
				return
			_stack.append([PANEL_PATH, false])
			_seen[PANEL_PATH] = true
			return
		if not _stack.is_empty():
			var top: Array = _stack[_stack.size() - 1]
			if bool(top[1]) or ResourceLoader.has_cached(str(top[0])):
				_stack.pop_back()
				_order.append(str(top[0]))
				return
			top[1] = true
			for dep: String in ResourceLoader.get_dependencies(str(top[0])):
				var p := dep.get_slice("::", dep.get_slice_count("::") - 1)
				if p.begins_with("res://") and not _seen.has(p) and ResourceLoader.exists(p):
					_seen[p] = true
					_stack.append([p, false])
			return
		while not _order.is_empty():
			var p: String = _order.pop_front()
			if not ResourceLoader.has_cached(p):
				var res: Resource = load(p)
				if res != null:
					_keep.append(res)
				return
		# 体验脚本 _tasks/perf/pf58_city_panel.gd 等不到面板会自己补挂一个同名的，这里就不再挂第二个
		if level.get_node_or_null("MapDebugPanel") == null:
			level.call("_mount_debug_panel")
		_keep.clear()
		queue_free()


func debug_controls_ready() -> bool:
	# 开合会改变角色输入，等黑幕与切关锁交接完毕，并把试招限制在单机开发会话。
	return _load_ready and is_instance_valid(player) and not get_tree().paused \
			and not bool(get_parent().get("_switching")) and (net == null or not net.active)


func _leave_failed_entry() -> void:
	# 正式入口在淡出前拒绝退场，等它释放切场锁后走同一条回城路径。
	var tree := get_tree()
	while bool(get_parent().get("_switching")):
		await tree.process_frame
	exit_requested.emit()


func stats_text() -> String:
	if not _load_ready:
		return "涩谷数据尚未就绪"
	return "涩谷全向十字路口：楼 %d 栋（能拆 %d）· 载入 %.0f ms · 最长帧 %.1f ms · FPS %d\n%s" % [
		data.count - 1, int(data.meta.get("core_buildings", 0)), data.load_ms, worst_frame_ms, Engine.get_frames_per_second(), dk_city.stats_text()]


func layer_of(_p: Vector3) -> String:
	return "surface"


## 小地图固定底图（minimap.gd 有搜打撤管理器时用）：city_raid.gd 载入时烘的俯视图
func map_tex(p: Vector3) -> Dictionary:
	return _raid_glue.call("map_tex", p) if _raid_glue != null else {}


func map_tex_layer(_ln: String) -> Dictionary:
	return map_tex(Vector3.ZERO)


func points(_kind: String) -> Array:
	return []


func remote_blast(p: Vector3, r: float) -> void:
	Destruct.blast(p, r, 1.0, Vector3.ZERO, {"remote": true})


func find_spawn_near(center: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator = null) -> Vector3:
	var r := rng if rng != null else RandomNumberGenerator.new()
	for _i in 24:
		var q := center + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(r_min, r_max)
		if data.bid_at(q.x, q.z) == 0:
			return Vector3(q.x, floor_at(q.x, q.z) + 0.05, q.z)
	return spawn_point()


func solid_at(p: Vector3) -> bool:
	# 遮罩内只有出生占位点，避免提前用半就绪的楼表做遮挡。
	return _load_ready and world.solid_at(p)


func blocked(from: Vector3, to: Vector3) -> bool:
	if not _load_ready:
		return false
	var d := Vector2(to.x - from.x, to.z - from.z)
	var ln := d.length()
	if ln < 0.01:
		return false
	var y := from.y
	var n := int(ceilf(ln / 0.5))
	for i in range(1, n + 1):
		var q := Vector2(from.x, from.z) + d * (float(i) / float(n))
		var h := _fl(q.x, q.y, y)
		if h - y > STEP_UP:
			return true
		y = maxf(y, h) if h - y > 0.0 else y
	return false


func y_cap(p: Vector3) -> float:
	if not _load_ready:
		return FLY_CAP
	var cap := FLY_CAP
	var sc := world.solid_ceil(p.x, p.z, p.y + 0.5)
	if sc < 1.0e8:
		cap = minf(cap, sc - BODY_H)
	return cap


## Destruct 第 4 种（城市）：楼走 DK 打坏 + 街上的灯杆 / 树 / 车 / 广告
func dx_city_blast(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	world.props.on_blast(pos, r, dir, power)
	return dk_city.blast(pos, r, power, dir, bool(opts.get("quiet", false)))


func dx_city_trench(from: Vector3, to: Vector3, width: float, power: float) -> void:
	var n := clampi(int(ceil(from.distance_to(to) / maxf(width, 1.5))), 1, 24)
	for i in n + 1:
		var p := from.lerp(to, float(i) / float(n))
		world.props.on_blast(p, width * 0.6, (to - from).normalized(), power)
	dk_city.trench(from, to, width, power)


## 2026-12-15 场景复原（首领打完，boss_kit/bk_restore.gd 的 apply）：楼、街上的牌子 / 灯杆 / 树 / 车全部回到没打过的样子。没坏过 = 空操作。
## 老体素系统（--city-old-destruct）不管楼
func dk_reset() -> void:
	var t0 := Time.get_ticks_usec()
	var n: int = world.props.restore()
	if dk_city == null:
		return
	var did := dk_city.reset()
	if did:
		dk = dk_city.dk
		# 稳帧套件建的时候记的是老的那个：换成新的（同 tb_dk._attach）
		var pk := get_node_or_null("PkLevel")
		if pk != null and pk.get("opts") is Dictionary:
			(pk.get("opts") as Dictionary)["dk"] = dk
	if did or n > 0:
		print("[city] 场景复原：楼%s、街上的东西 %d 件，%.1f ms" % ["换新" if did else "没坏", n, float(Time.get_ticks_usec() - t0) / 1000.0])


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0)
	if _stats.visible:
		_stats.text = stats_text()
		_stats.position = Vector2(18.0, get_viewport().get_visible_rect().size.y - 110.0)
	_tick_flare(dt)
	_sun_bias()
	_cel_env()
	_cel_lines()
	_tick_exit(dt)
	if player != null:
		_constrain(dt)


## 太阳投影的法线偏移跟着级联数走：帧数低时 PkLevel（还有画质档「高」）会换成 2 级联，那时每级的阴影图是长方形，
## 引擎把像素大小少算一半，1.8 压不住，海滩 / 步道这种大平地会满地细条纹（`--co-shot --cl-acne` 量过：1.8 → 132，5.0 → 1.7）
func _sun_bias() -> void:
	if sun == null or coast_view == null:
		return
	var b := 5.0 if sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS else 1.8
	if not is_equal_approx(sun.shadow_normal_bias, b):
		sun.shadow_normal_bias = b


func _tick_flare(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or _flare == null:
		return
	var sdir := sun.global_transform.basis.z.normalized()      # 指向太阳
	if _mood != null:
		sdir = _mood.get("sky_sun")      # 天上画的太阳：主光黄昏压得没那么低、夜里归月亮用（12-16）
	var vis := 0.0
	var fwd := -c3.global_transform.basis.z
	if fwd.dot(sdir) > 0.2 and not c3.is_position_behind(c3.global_position + sdir * 100.0):
		var sp := c3.unproject_position(c3.global_position + sdir * 1000.0)
		var vr := get_viewport().get_visible_rect().size
		(_flare as _Flare).sun_px = sp
		var inside := clampf(1.0 - maxf(absf(sp.x / vr.x - 0.5), absf(sp.y / vr.y - 0.5)) * 2.0 + 0.15, 0.0, 1.0)
		var now := Time.get_ticks_usec()
		if _baseline_flare or now >= _flare_next_usec:
			_flare_next_usec = now + 100_000
			_flare_occluded = _sun_occluded(c3.global_position, sdir)
		vis = 0.0 if _flare_occluded else inside
	var was_visible := _flare_k > 0.01
	_flare_k = move_toward(_flare_k, vis, dt * 3.0)
	(_flare as _Flare).k = _flare_k
	if not _baseline_flare:
		_flare.visible = _flare_k > 0.01      # PK-01（origin/develop）：看不见时整个控件不画
	if _baseline_flare or was_visible or _flare_k > 0.01:
		_flare.queue_redraw()


func _sun_occluded(from: Vector3, dir: Vector3) -> bool:
	# 与原光路一致，保证 10 Hz 采样只改变遮挡刷新时机。
	var q := from
	for i in 40:
		q += dir * 15.0
		if q.y > 260.0:
			break
		if world.solid_at(q):
			return true
	return false


func _is_warp(mv: Vector2, dt: float) -> bool:
	var ln := mv.length()
	if ln <= WARP_MIN:
		return false
	for v: Vector3 in [_v_pre, player.velocity]:
		var e := Vector2(v.x, v.z) * dt
		var el := e.length()
		if el > 0.5 and ln <= el * 1.35 + 1.5 and mv.dot(e) >= 0.8 * ln * el:
			return false
	return true


## 同 ex_level._constrain：头顶夹住、撞墙沿墙滑、地上走贴缓坡、夹进边界
func _constrain(dt: float) -> void:
	var p := player.global_position
	if _last.x == INF:
		_last = p
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var mv := Vector2(p.x - _last.x, p.z - _last.z)
	if not _is_warp(mv, dt):
		# 静止时两个坐标相同，只读一次当前楼体，破坏或移动仍在本帧参与判定。
		var cap_pos: Vector3 = Vector3(p.x, minf(p.y, _last.y), p.z)
		var cap: float = y_cap(cap_pos)
		if _pf98b_base or cap_pos != _last:
			cap = minf(cap, y_cap(_last) + 6.0)
		if p.y > cap:
			p.y = cap
			if player.velocity.y > 0.0:
				player.velocity.y = 0.0
			ceil_bumps += 1 if _last.y < cap - 0.01 else 0
		if mv.length() > 0.0005:
			var np := _clip(Vector2(_last.x, _last.z), Vector2(p.x, p.z), minf(p.y, maxf(_last.y, p.y - 0.5)), air)
			if np.distance_to(Vector2(p.x, p.z)) > 0.0005:
				if absf(np.x - p.x) > 0.0005:
					player.velocity.x = 0.0
				if absf(np.y - p.z) > 0.0005:
					player.velocity.z = 0.0
				p.x = np.x
				p.z = np.y
				if _bump_t <= 0.0:
					wall_bumps += 1
				_bump_t = 0.5
		if player.st == Player.St.GROUND:
			var h := _fl(p.x, p.z, p.y)
			if h - p.y <= STEP_UP:
				var he := _walk_h(p.x, p.z, h)
				var rise := he - p.y
				if (rise > 0.02 and rise <= STEP_UP and (player.is_on_floor() or rise < 0.6)) \
						or (rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6)):
					p.y = he
					_floor.global_position = Vector3(p.x, he - 1.0, p.z)
	if period() > 0.0:
		# 循环世界：没有边界，出了这一格就折回另一头
		player.global_position = p
		_last = p
		_wrap_player()
		return
	if coast != null:
		# 海岸：最远的海面上有一圈柔和的拦截（越靠外推得越狠），过不去
		var lim: float = coast.limit
		var over := maxf(absf(p.x), absf(p.z)) - (lim - 40.0)
		if over > 0.0:
			_edge_t = 1.6
			var inw := Vector3(-signf(p.x) if absf(p.x) > lim - 40.0 else 0.0, 0.0, -signf(p.z) if absf(p.z) > lim - 40.0 else 0.0)
			p += inw * clampf(over / 40.0, 0.0, 1.0) * 26.0 * dt
		player.global_position = Vector3(clampf(p.x, -lim, lim), p.y, clampf(p.z, -lim, lim))
		_last = player.global_position
		return
	var q := Vector3(clampf(p.x, -BOUND, BOUND), p.y, clampf(p.z, -BOUND, BOUND))
	if q.x != p.x:
		player.velocity.x = 0.0
	if q.z != p.z:
		player.velocity.z = 0.0
	player.global_position = q
	_last = q


func _wall_at(q: Vector2, y: float, air: bool) -> bool:
	# 地面路径的 _fl 已查同一个高程，空中抬升判断才需要额外读一次。
	var h: float = 0.0
	if _pf98b_base or air:
		h = data.height(q.x, q.y)
	if air:
		if h - y > TERR_LIFT:
			return true
		return world.solid_h(q.x, q.y, y + BODY_H - 0.05) - y > AIR_LIFT
	return _fl(q.x, q.y, y) - y > STEP_UP


func _clip(from: Vector2, to: Vector2, y: float, air: bool) -> Vector2:
	var d := to - from
	if d.length() < 0.0005:
		return to
	if _wall_at(from, y, air):
		return to
	var at := _sweep(from, to, y, air)
	if at == to:
		return to
	var rest := to - at
	var sx := _sweep(at, Vector2(at.x + rest.x, at.y), y, air) if absf(rest.x) > 0.0005 else at
	var sz := _sweep(at, Vector2(at.x, at.y + rest.y), y, air) if absf(rest.y) > 0.0005 else at
	return sx if sx.distance_squared_to(at) >= sz.distance_squared_to(at) else sz


func _sweep(from: Vector2, to: Vector2, y: float, air: bool) -> Vector2:
	var d := to - from
	var ln := d.length()
	if ln < 0.0005:
		return to
	var dn := d / ln
	var n := maxi(int(ceilf(ln / 0.3)), 1)
	var lo := 0.0
	var hit := -1.0
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		if _wall_at(from + d * t + dn * BODY_R, y, air):
			hit = t
			break
		lo = t
	if hit < 0.0:
		return to
	var hi := hit
	for k in 4:
		var mid := (lo + hi) * 0.5
		if _wall_at(from + d * mid + dn * BODY_R, y, air):
			hi = mid
		else:
			lo = mid
	return from + d * lo


func _fl(x: float, z: float, y: float) -> float:
	var h := data.height(x, z)
	return maxf(h, world.solid_h(x, z, maxf(y, h) + BODY_HEAD))


func _fl_own(p: Vector3) -> float:
	var h := data.height(p.x, p.z)
	var y := maxf(p.y, h)
	if player.st != Player.St.GROUND and player.st != Player.St.DIVE:
		return maxf(h, world.solid_h(p.x, p.z, y + AIR_LIFT))
	return maxf(h, world.solid_h(p.x, p.z, y + BODY_HEAD))


## 瓦砾堆 / 断口边上：附近一圈有矮的实心顶面就按距离抹成缓坡（地形本身是平滑的，不用抹）
func _walk_h(x: float, z: float, h0: float) -> float:
	if not world.solid_any(x, z, RAMP_MAX):
		return h0
	var best := h0
	var lim := h0 + BODY_HEAD
	for dir: Vector2 in RAMP_DIRS:
		var r := 0.3
		while r <= RAMP_MAX + 0.01:
			var up: float = world.solid_h(x + dir.x * r, z + dir.y * r, lim) - h0
			if up > STEP_UP:
				break
			if up >= 0.05:
				var w := clampf(RAMP_MIN + RAMP_K * up, RAMP_MIN, RAMP_MAX)
				if r < w:
					var t := 1.0 - r / w
					best = maxf(best, h0 + up * t * t * (3.0 - 2.0 * t))
				break
			r += 0.3
	return best


func _jump_reach(y: float) -> float:
	var vy := maxf(player.velocity.y, 0.0)
	return y + vy * vy / (2.0 * Player.GRAVITY)


func _physics_process(dt: float) -> void:
	if player == null or world == null:
		return
	var p := player.global_position
	var h := _fl_own(p)
	_bump_t -= dt
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var warped := _last_phys.x == INF or Vector2(p.x, p.z).distance_to(_last_phys) > 4.0
	if air:
		if h > p.y + 0.02:
			player.global_position.y = h
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
	elif player.st == Player.St.GROUND and not warped:
		if h - p.y > STEP_UP:
			var hb2 := _fl(_last_phys.x, _last_phys.y, p.y)
			if not player.is_on_floor() and hb2 - p.y <= STEP_UP and h - p.y <= STEP_UP * 2.0 and player.velocity.y > -6.0 \
					and _jump_reach(p.y) >= h - STEP_UP and p.y + BODY_H + 0.5 < y_cap(p) + BODY_H:
				player.global_position.x = _last_phys.x
				player.global_position.z = _last_phys.y
				var my := p.y + MANTLE_SPD * dt
				player.global_position.y = my
				player.velocity.y = maxf(player.velocity.y, 0.0)
				_floor.global_position = Vector3(_last_phys.x, minf(hb2, my) - 1.0, _last_phys.y)
				_last_phys = Vector2(player.global_position.x, player.global_position.z)
				_last = player.global_position
				return
			var np := _clip(_last_phys, Vector2(p.x, p.z), p.y, false)
			player.global_position.x = np.x
			player.global_position.z = np.y
			p = player.global_position
			h = _fl_own(p)
		var he := _walk_h(p.x, p.z, h)
		var rise := he - p.y
		if rise > 0.02 and rise <= STEP_UP:
			if player.is_on_floor() or rise < 0.6:
				player.global_position.y = he
			else:
				player.global_position.y = minf(he, p.y + MANTLE_SPD * dt)
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
		elif rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6):
			player.global_position.y = he
		if rise <= STEP_UP:
			h = he
	p = player.global_position
	player.ground_ref = lerpf(player.ground_ref, h, 1.0 - exp(-3.0 * dt))
	if p.y < h - 0.05:
		player.global_position.y = h
		if player.velocity.y < 0.0:
			player.velocity.y = 0.0
	_last_phys = Vector2(player.global_position.x, player.global_position.z)
	_floor.global_position = Vector3(_last_phys.x, h - 1.0, _last_phys.y)


# ---------- 镜头 ----------

func _cam_floor(x: float, z: float) -> float:
	return data.height(x, z)


func _cam_occl(x: float, z: float) -> float:
	var h := data.height(x, z)
	return maxf(h, world.solid_h(x, z, player.global_position.y + 2.2))


# ---------- GM 面板用 ----------

## 准星（屏幕中心）往前打出去碰到的第一处实心（地面 / 楼）；400 米内没有返回 INF
func aim_point() -> Vector3:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return Vector3.INF
	var vr := get_viewport().get_visible_rect().size
	var o := c3.project_ray_origin(vr * 0.5)
	var d := c3.project_ray_normal(vr * 0.5)
	var t := maxf(1.0, (player.global_position + Vector3(0, 0.95, 0) - o).dot(d)) if player != null else 1.0      # CL-03：镜头可能退在楼里，主角身后的墙不算
	while t < 400.0:
		var q := o + d * t
		if world.solid_at(q):
			# 往回二分贴近表面
			var lo := t - 0.5
			var hi := t
			for _k in 5:
				var mid := (lo + hi) * 0.5
				if world.solid_at(o + d * mid):
					hi = mid
				else:
					lo = mid
			return o + d * hi
		t += 0.5
	return Vector3.INF


## GM 面板「场景」页（_tasks/gm/gm_place.gd）的传送点：[名字, 怎么去]。2026-12-17 起原来测试场景里的 1~7 / K 键并到这里
func gm_places() -> Array:
	var out: Array = [["出生点", func() -> void:
		player.global_position = spawn_point()]]
	if machi != null:
		out.append(["樱丘街区", func() -> void:      # MC-01：樱花坡脚，面朝坡上
			player.call("force_ground")
			player.global_position = Vector3(41.0, world.floor_at(41.0, 297.0, data.height(41.0, 297.0)) + 0.05, 297.0)
			var yw := atan2(21.0, -48.0)      # 看向 (20, 345)
			player.call("face_now", yw)
			cam.snap(yw, -0.06, cam.zoom)])
	if ext != null:
		# CE-01：分区调试点（神宫参道 / 竹下通 / 道玄坂 / 三个异象口袋）
		for t: Dictionary in CeZones.teleports():
			var id := str(t["id"])
			out.append([str(t["name"]), func() -> void: ext.call("teleport", id)])
	return out


## GM 面板「场景」页的「小炸 / 大炸」：在准星处炸（原来测试场景里的 G / H）
func gm_blast(big: bool) -> void:
	var p := aim_point()
	if p.x == INF:
		return
	var c3 := get_viewport().get_camera_3d()
	var dir := -c3.global_transform.basis.z if c3 != null else Vector3.ZERO
	Destruct.blast(p, 9.0 if big else 4.0, 1.6 if big else 1.0, dir)
	if big:
		cam.add_trauma(0.4)
