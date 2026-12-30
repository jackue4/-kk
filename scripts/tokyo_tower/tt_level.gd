extends Node3D
## TT-01 东京铁塔夜景关卡（2026-12-11）：按 _tasks/worlds/tokyo_tower 的真实数据还原铁塔周围 1 公里。
## - 地形：国土地理院 5 米 DEM（1 米重采样）→ 2 米网格；外圈 6.4 公里（核心边上外推 + 东边东京湾）
## - 楼：PLATEAU 港区的真实轮廓拉伸 + OSM 补（12-11 战斗改造：草地全清成石板广场、街道拓宽、东麻布的居民房重排成战斗街区，见 _tasks/tokyo_tower/relayout.py）；麻布台之丘森 JP 塔收圆顶；首都高高架（都心环状线 / 2 号目黑线）
## - 东京铁塔：程序化格构塔（333 米、塔脚间距 88 米、大展望台 150 米、顶层展望台 249.6 米、红白色带），夜里自发光
## - 夜：蓝紫天 + 粉地平线 + 硬边星点（tt_sky）、粉紫深度雾、亮窗 / 路灯光斑 / 店面溢光 / 车流尾灯、高楼红色航空障碍灯
## - 空中漂着红色碎晶和碎地块（tt_float，参考图的那种）
## - 画面走游戏的两段式三渲二（shaders/cel/cel_light.gdshaderinc），环境光 = 暗部的紫
## 接法同纽约：独立场景 scripts/tokyo_tower/tokyo_tower_test.tscn（= 主场景 + tt_boot.gd），不改 main.gd。往高空飞过 EXIT_Y 回主城。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
signal exit_requested
## TB-01 铁塔 Boss 场外面那圈能拆的楼（scripts/tt_boss/tb_dk.gd）：第 i 栋开始塌（centre = 占地中心、断口那么高；alive = 塌完还剩一半以上）/ 塌完落定
signal dk_collapsed(i: int, centre: Vector3, cut: float, alive: bool)
signal dk_settled(i: int, centre: Vector3, cut: float)

const TtData := preload("res://scripts/tokyo_tower/tt_data.gd")
# PF-113c：流式读网格与分帧队列共用，地图已有 DK，稳帧套件必须绑定这份世界而非另建。
const TtGroundLod := preload("res://scripts/tokyo_tower/tt_ground_lod.gd")
const MeshStream := preload("res://scripts/tokyo_tower/tt_mesh_stream.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")
const TtFloat := preload("res://scripts/tokyo_tower/tt_float.gd")
const CityCel := preload("res://scripts/city/city_cel.gd")
const SH_SKY := preload("res://shaders/tokyo_tower/tt_sky.gdshader")
const SH_GROUND := preload("res://shaders/tokyo_tower/tt_ground.gdshader")
const SH_WATER := preload("res://shaders/tokyo_tower/tt_water.gdshader")
const SH_BLDG := preload("res://shaders/tokyo_tower/tt_bldg.gdshader")
# 塔身与灯牌只在对照时读两份独立程序。正常路径共用程序，但保持两份材质及各自纹理。
const SH_LIGHTS := preload("res://shaders/tokyo_tower/tt_lights.gdshader")
const Tune := preload("res://scripts/cel/cel_tune.gd")
const CelMode := preload("res://scripts/cel/cel_mode.gd")

const STEP_UP := 1.2
const BODY_HEAD := 1.6
const BODY_H := 2.1
const BODY_R := 0.42
const AIR_LIFT := 1.0
const TERR_LIFT := 2.25
const MANTLE_SPD := 12.0
const WARP_MIN := 6.0
const EXIT_Y := 560.0            # 铁塔天线顶海拔约 351 米、森 JP 塔约 330 米：飞过这些还要有余量才回主城
const FLY_CAP := 620.0
const EDGE := 20.0               # 1 公里数据边上留的空

# 塔身半宽剖面（同 bake.py 的 PROF_Y / PROF_W，给碎片躲塔身用）
const PROF_Y := [0.0, 12.0, 25.0, 40.0, 55.0, 80.0, 110.0, 145.0, 160.0, 200.0, 225.0, 250.0, 262.0, 280.0, 292.0, 333.0]
const PROF_W := [44.0, 39.5, 34.8, 30.2, 26.6, 22.6, 18.8, 15.2, 13.8, 10.2, 8.0, 5.6, 4.6, 2.9, 1.9, 0.5]

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null
var cel_own := true              # SCN-12：告诉 cel_mode.gd 光照 / 环境本关自己管，不然挂着搜打撤会被盖成老大世界的白天配色（同涩谷）
var data: TtData
var env: Environment
var sun: DirectionalLight3D
var quality_shadow_m := Vector2(200.0, 600.0)  # PF-115：声明本图近远距离，避免共用爆破接口的地图互套阴影档。
var debug_keys := false
var worst_frame_ms := 0.0
var wall_bumps := 0
var ceil_bumps := 0
var build_ms := 0.0
var tri_count := 0
var tower_pos := Vector3.ZERO
var floater: Node3D
var dk: Node3D = null            # TB-01 DK 破坏世界（DkWorld；tb_dk.gd 建 / 复原时换新的）。null = 没接上
var _tb: Node = null             # TB-01 接线节点 scripts/tt_boss/tb_dk.gd
var tb_cut_y := INF              # TB-01 Boss 把塔熔断了：世界高度这么高以上的塔身不再算实心（scripts/tt_boss/tb_tower.gd 写；INF = 塔完好）
var tb_solids: Array = []        # TB-01 断塔落下来留在场上的几截，按竖圆柱算实心：[x, z, 半径, 底, 顶]（同上）

## 夜：暗部 = 蓝紫、受光 = 冷的淡蓝紫（月光）、雾 = 淡紫（SCN-12：红紫往蓝里收、暗部提一档，夜色清透不发浑）
var cel := {"shadow": Color(0.46, 0.43, 0.74), "lit": Color(0.71, 0.68, 1.0), "haze": Color(0.56, 0.36, 0.74), "haze_k": 0.82,
		"glow": 0.80, "sat": 1.10, "con": 1.0, "bri": 1.0}
var _cel_sig := ""
var _cel_node: Node = null
var scene_lines := 0.6
var scene_far := 260.0

var _floor: StaticBody3D
var _last := Vector3(INF, 0, 0)
var _last_phys := Vector2(INF, 0)
var _bump_t := 0.0
var _v_pre := Vector3.ZERO
var _early: Node
var _old_far := 4000.0
var _exit_sent := false
var _exit_hint: Label
var _tip_t := 6.0
var _stats: Label
var _spawn := Vector3.ZERO
var _spawn_yaw := 0.0
var _noise: NoiseTexture2D
var _glow_tex: Texture2D


# ---------- 搭建 ----------

# 同房切图在权威基线抵达前只保存候选数据，避免提前安装相机和物理地板。
var room_candidate := false
var _room_active := false

# 分帧只覆盖不参与权威镜像和碰撞的显示层。原建法保留作相同包、画质和线路的对照。
const STAGES := ["core_cls", "core_mesh", "far_cls", "far_mesh", "water", "filler_mesh", "trees", "lamps", "float"]
const SLICE_US := 3500
# 总开关与单项对照需共用PF-113c 的取值。
var _baseline := PerfFlags.baseline("PF-113c")
# 只在候选中附加核心地形的远景索引。基线与无开关的正式入口都保持原网格。
var _ground_lod: TtGroundLod
var _compress_terrain := OS.get_cmdline_user_args().has("--pf113c-terrain")
var _edge_fog := OS.get_cmdline_user_args().has("--pf113c-edge-fog")
var _builder: _Tick
var _stream: MeshStream
var _tiles: Node3D
var _tile_mat: ShaderMaterial
# 待合批的外圈地表和远城格属于本关，不能跟临时文件流销毁，否则断线重读跳过已解码格时会缺面。
var _far_groups: Dictionary[Vector2i, MeshStream.FarBlock] = {}
var _terrain: Node3D
var _stage := 0
var _stage_us := {}
var _started_us := 0
var _complete := false
var _failed := false
var _max_tiles := 0
var _submitted := 0
var _connection: RefCounted
var _skip_tiles := 0


func _ready() -> void:
	if room_candidate:
		process_mode = Node.PROCESS_MODE_DISABLED
		set_process_unhandled_input(false)
		return
	_build_level()


func activate_view(avatar: Player, camera: CameraRig) -> void:
	if not room_candidate or _room_active:
		return
	_room_active = true
	player = avatar
	cam = camera
	_build_level()
	process_mode = Node.PROCESS_MODE_INHERIT


func set_navigation(enabled: bool) -> void:
	# 断线期间禁止旧输入触发离场，等新基线确认后再恢复。
	set_process(enabled)
	set_physics_process(enabled)


# 联机不启动单机搜打撤。由本轮服务端私有投影显示阵位和掉落，撤离结果不能在客户端自行推断。
var _raid_view: Node3D


func room_raid_reset(rid: int, transport: RefCounted) -> void:
	# 场景门可能在同图沿用旧视图，只有新基线可以继续先前暂停的背景层。导航是否开启与建场无关。
	if _room_active and is_instance_valid(_builder):
		_resume_build(transport)
	if is_instance_valid(_raid_view):
		_raid_view.queue_free()
		_raid_view = null
	if not room_candidate or not _room_active or rid <= 0:
		return
	_exit_sent = false
	_raid_view = (load("res://scripts/net_v2/raid_view.gd") as GDScript).new()
	_raid_view.set("rid", rid)
	_raid_view.set("transport", transport)
	_raid_view.set("avatar", player)
	_raid_view.set("wrap_period", 0.0)
	# 回城要等本席结算动画关闭，旧恢复轮的回调不得退出当前地图。
	_raid_view.connect("result_closed", _raid_return.bind(_raid_view))
	add_child(_raid_view)


func room_raid(kind: String, packet: Dictionary) -> void:
	if is_instance_valid(_raid_view) and _raid_view.call("receive", kind, packet):
		_raid_return(_raid_view)


func _raid_return(source: Node3D) -> void:
	if source == _raid_view and not _exit_sent:
		_exit_sent = true
		exit_requested.emit()


func resume_exit() -> void:
	_exit_sent = false


func _build_level() -> void:
	process_priority = 10
	process_physics_priority = 50
	_started_us = Time.get_ticks_usec()
	if not _baseline and OS.get_cmdline_user_args().has("--pf113c-lod"):
		_ground_lod = TtGroundLod.new()
	# 入口已在大厅校验并传入数据，避免切场时重复解压碰撞层。独立预览仍可自行加载。
	if data == null:
		data = TtData.new()
	if data.meta.is_empty() and not data.load_all():
		_failed = true
		push_error("[tokyo] 数据载入失败")
		return
	var tw: Dictionary = data.meta["tower"]
	tower_pos = Vector3(float(tw["x"]), float(tw["y0"]), float(tw["z"]))
	_noise = _noise_tex(0.03, 3, 11)
	_build_env()
	# 建楼材质要共用地面光贴图。DK 在激活当帧读取楼网格、霓虹材质，烛阴镜像同时要找塔身。
	# 这四类先同步流式读取；把没有查询依赖的地形、远城和装饰移到黑幕下分帧推进。
	if _baseline:
		_build_terrain()
		_build_water()
	else:
		var cn := int(data.meta["core"]["size"])
		_glow_tex = _image("glow", cn, Image.FORMAT_RGB8, 3)
	_build_buildings()
	_build_tower()
	_build_neon()
	if _failed:
		_stop_build()
		return
	if _baseline:
		_build_trees()
		_build_lamps()
		_build_float()
	_pick_spawn()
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
		cam.cam.far = 6000.0
		cam.floor_fn = _cam_floor
		cam.occl_fn = _cam_occl
	if player != null:
		player.bound = 1.0e9
		player.ground_ref = _spawn.y
		_floor.global_position = _spawn - Vector3(0, 1.0, 0)
	_early = _Tick.new()
	(_early as _Tick).cb = func(_dt: float) -> void:
		if player != null:
			_v_pre = player.velocity
	_early.process_priority = -100
	add_child(_early)
	_build_tb_dk()        # TB-01
	# 联机由房间启动 Boss 和搜打撤。重复挂单机导演会另起活动时钟、抢占阵位和本地奖励。
	if not room_candidate:
		_build_tb_boss()      # TB-01
		_build_raid()         # TK-RAID
	_stage_us["sync"] = Time.get_ticks_usec() - _started_us
	if _baseline:
		_finish_build()
	else:
		# 导航禁用会暂停关卡自己的 _process，单独挂在关卡下推进，退树就停止。
		_builder = _Tick.new()
		_builder.cb = _build_frame
		add_child(_builder)


func view_ready() -> bool:
	return _complete


func view_failed() -> bool:
	return _failed


func _disconnect_build() -> void:
	if _connection != null:
		_connection.disconnect("received", _on_build_packet)
		_connection = null


func _resume_build(transport: RefCounted) -> void:
	_disconnect_build()
	if transport != null and transport.has_signal("received"):
		_connection = transport
		_connection.connect("received", _on_build_packet)
	_builder.set_process(true)


func _on_build_packet(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
	if kind != "state" or header.get("state") not in ["closed", "reconnecting", "synchronizing"]:
		return
	# 立即释放文件和半块数据。重连按当前层重新开流，重放时仅丢弃已交付的块，不能重复建楼或回滚战损。
	_disconnect_build()
	_builder.set_process(false)
	if _stream != null:
		_skip_tiles = maxi(_skip_tiles, _stream.tile)
		_stream.close()
		_stream = null


func _stop_build() -> void:
	_disconnect_build()
	if _builder != null and is_instance_valid(_builder):
		_builder.cb = Callable()
		if _builder.is_inside_tree():
			_builder.queue_free()
	_builder = null
	if _stream != null:
		_stream.close()
		_stream = null
	_far_groups.clear()
	_terrain = null
	_tiles = null
	_tile_mat = null


func _build_frame(_dt: float) -> void:
	if is_queued_for_deletion():
		_stop_build()
		return
	var start := Time.get_ticks_usec()
	var stage: String = STAGES[_stage]
	var done := true
	_submitted = 0
	match stage:
		"core_cls", "far_cls": _prepare_ground(stage == "core_cls")
		"water": _build_water()
		"trees": _build_trees()
		"lamps": _build_lamps()
		"float": done = _step_float()
		_: done = _advance_tiles(stage, start + SLICE_US)
	_max_tiles = maxi(_max_tiles, _submitted)
	var elapsed := Time.get_ticks_usec() - start
	_stage_us[stage] = int(_stage_us.get(stage, 0)) + elapsed
	if _failed:
		push_error("[tokyo] 建场失败 " + stage)
		_stop_build()
		return
	if done:
		_stage += 1
		if _stage == STAGES.size():
			_stop_build()
			_finish_build()


func _finish_build() -> void:
	# 绑定前先等建场结束，以免把黑场的编译帧误算作游玩卡顿。画质档的阴影基准由 PF-115 统一合成。
	if not _baseline:
		Perf.attach(self, {"sun": sun, "env": env, "dk": dk, "tier": (2 if OS.has_feature("web") else 1) if mobile else 0})
	_complete = true
	build_ms = float(Time.get_ticks_usec() - _started_us) / 1000.0
	# 建成的远景面数是容量，不是实际绘制数。是否选中看同机位 PFROUTE 的 prims。
	if _ground_lod != null:
		print("[tokyo] PF113C LOD tiles=", _ground_lod.tiles, " triangles=", _ground_lod.triangles,
				" total_us=", _ground_lod.total_us, " max_us=", _ground_lod.max_us)
	print("[tokyo] PF113C baseline=", _baseline, " stage_us=", _stage_us, " 分帧网格上限=", _max_tiles)
	print("[tokyo] 载入 %.0f ms（读数据 %.0f）：楼 %d 栋、远城 %d 栋、树 %d、路灯 %d、碎片 %d、三角形 %d" % [build_ms, data.load_ms,
			int(data.meta["buildings"]), int(data.meta["filler"]), int(data.meta["trees"]), int(data.meta["lamps"]),
			int(floater.get("n_shard")) + int(floater.get("n_rock")), tri_count])


## TB-01 铁塔 Boss 场外面那圈 22 栋楼接 DK 通用场景破坏（scripts/tt_boss/tb_dk.gd，里面顺手 Destruct.attach / 退场 detach）。
## load() 着用：那边载入 / 建不起来关卡照旧，只是楼拆不了。`--tt-nodk` = 不接（对照）
func _build_tb_dk() -> void:
	if OS.get_cmdline_user_args().has("--tt-nodk"):
		return
	var scr := load("res://scripts/tt_boss/tb_dk.gd") as GDScript
	if scr == null or not scr.can_instantiate():
		push_warning("[tokyo] tb_dk.gd 载入失败：环形楼不能拆")
		return
	var n: Node = scr.new()
	add_child(n)
	if bool(n.call("build", self)):
		_tb = n
	else:
		n.queue_free()


## TB-01 塔底的 Boss 战「烛阴」（scripts/tt_boss/，设计 _tasks/tt_boss/DESIGN.md）：导演挂在关卡下（节点 TtBoss），跟关卡一起删。
## load() 着用：那边载入不了关卡照旧，只是没有 Boss。`--tt-noboss` = 不挂（对照 / 只逛街）；关卡自己的自检开关（--tt-check 等）下也不挂
func _build_tb_boss() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--tt-noboss") or has_node("TtBoss"):
		return
	for f: String in ["--tt-check", "--tt-shot", "--tt-perf", "--tt-dk", "--dk-shot", "--dk-bench", "--dk-low"]:
		if args.has(f):
			return      # 关卡自己的自检 / 量帧：不让龙出来搅局
	var scr := load("res://scripts/tt_boss/tb_director.gd") as GDScript
	if scr == null or not scr.can_instantiate():
		push_warning("[tokyo] tb_director.gd 载入失败：没有 Boss 战")
		return
	var n: Node = scr.new()
	n.name = "TtBoss"
	n.set("main", get_parent())      # 导演问它「是不是正在切关卡」；单独搭关卡（没有 main）时是别的节点 / 空，导演自己判
	add_child(n)


## 2026-12-15 TK-RAID 搜打撤（scripts/tokyo_raid/）：刷怪点 / 搜点 / 传送阵，建好塞进 raid。`--tt-no-raid` = 不挂（只逛 / 拍片）；
## 关卡自己的自检 / 量帧开关、Boss 招式自检（--ttb=…）下也不挂：要的是空场子
func _build_raid() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a in ["--tt-no-raid", "--tt-check", "--tt-shot", "--tt-perf", "--tt-dk", "--dk-shot", "--dk-bench", "--dk-low"] or a.begins_with("--ttb="):
			return
	var scr := load("res://scripts/tokyo_raid/tokyo_raid.gd") as GDScript
	if scr == null or not scr.can_instantiate():
		push_warning("[tokyo] tokyo_raid.gd 载入失败：没有搜打撤")
		return
	var n: Node = scr.new()
	n.name = "TokyoRaid"
	n.set("level", self)
	add_child(n)


## TB-01 主角倒下（main._on_player_dead 认这个钩子）：Boss 战里归导演管（片刻后在出生点满状态再起，龙回塔上、塔和楼复原）；
## 不在 Boss 战 → 和没有这个钩子时一样，停一拍回大厅
func player_died() -> void:
	var bd := get_node_or_null("TtBoss")
	if bd != null and bool(bd.call("player_died")):
		return
	await get_tree().create_timer(1.3, true, false, true).timeout
	if is_inside_tree():
		exit_requested.emit()


func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sm := ShaderMaterial.new()
	sm.shader = SH_SKY
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.0065
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	fn.fractal_gain = 0.5
	fn.seed = 37
	nt.noise = fn
	sm.set_shader_parameter("cloud_noise", nt)
	# 地平线最亮的那边：从出生点看铁塔的方向（铁塔背后的天最粉）
	var sp: Array = data.meta["spawn"]
	var gd := Vector3(tower_pos.x - float(sp[0]), 0.0, tower_pos.z - float(sp[2])).normalized()
	sm.set_shader_parameter("glow_dir", gd)
	# SCN-12：Boss 导演开打时读材质上的天色、打完还原；没写过的参数读不到，会还原成 Boss 一阶段的红天。这里把着色器默认色写实
	for k: String in ["zenith", "upper", "low", "horizon", "cloud_lit", "cloud_mid", "cloud_dark"]:
		sm.set_shader_parameter(k, RenderingServer.shader_get_parameter_default(SH_SKY.get_rid(), k))
	var sky := Sky.new()
	sky.sky_material = sm
	# SCN-12：环境光是纯色、反射关着，辐照贴图没人用，取最小一档（同学院大厅）
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 200.0
	env.fog_depth_end = 2600.0
	env.fog_depth_curve = 1.15
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = .001 if OS.has_feature("web") else 0.0      # 和大厅同一套着色器，见 ac_daynight.gd
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 1 and i <= 5 else 0.0)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	# 月光：从出生点看铁塔时在左上、略靠后（美术规范：光从左上来）
	var f := Vector3(gd.x, 0.0, gd.z)
	var left := Vector3(f.z, 0.0, -f.x)
	var mdir := (left * 0.55 - f * 0.30 + Vector3.UP * 0.78).normalized()
	sun.transform = Transform3D(Basis.looking_at(-mdir, Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = not OS.get_cmdline_user_args().has("--tt-noshadow")
	sun.shadow_blur = 0.0
	sun.shadow_opacity = 1.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	# 东京塔只读本图 PF-115 声明，避免首次建场与手动回档走两份距离。默认保持原夜景的两 / 四级联。
	sun.directional_shadow_max_distance = quality_shadow_m.x if mobile else quality_shadow_m.y
	if mobile and OS.get_cmdline_user_args().has("--pf113c-single-shadow"):
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_split_1 = 0.25 if mobile else 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_cel_env()


## 同 ny_level._cel_env：环境光 = 暗部色、主光 = 受光色 − 暗部色（线性空间减）、线性色调映射；F9 调参面板的光照几项照样生效
func _cel_env() -> void:
	var tk := ["cool_k", "shadow_k", "warm_k", "lit_k", "haze_k", "glow_k", "env_sat", "env_contrast", "env_bright"]
	var sig := str(cel)
	for k: String in tk:
		sig += ",%.3f" % Tune.val(k)
	if sig == _cel_sig:
		return
	_cel_sig = sig
	var shadow: Color = _tint(cel["shadow"], Tune.val("cool_k")) * Tune.val("shadow_k")
	var lit: Color = _tint(cel["lit"], Tune.val("warm_k")) * Tune.val("lit_k")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = shadow
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.fog_light_color = cel["haze"]
	var hz: Color = cel["haze"]
	(env.sky.sky_material as ShaderMaterial).set_shader_parameter("ground_c", Vector3(hz.r, hz.g, hz.b))      # 天的下半截 = 雾色，和远处的地接得上
	env.fog_light_energy = 1.0
	env.fog_density = float(cel["haze_k"]) * Tune.val("haze_k")
	env.glow_enabled = float(cel["glow"]) > 0.001
	env.glow_intensity = float(cel["glow"]) * Tune.val("glow_k")
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_saturation = float(cel["sat"]) * Tune.val("env_sat") / Tune.default_of("env_sat")
	env.adjustment_contrast = float(cel["con"]) * Tune.val("env_contrast")
	env.adjustment_brightness = float(cel["bri"]) * Tune.val("env_bright")
	var ll := lit.srgb_to_linear()
	var ls := shadow.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
	sun.light_energy = en


static func _tint(c: Color, k: float) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(maxf(l + (c.r - l) * k, 0.0), maxf(l + (c.g - l) * k, 0.0), maxf(l + (c.b - l) * k, 0.0))


func _cel_lines() -> void:
	if _cel_node == null or not is_instance_valid(_cel_node):
		_cel_node = get_tree().root.find_child("CelMode", true, false)
		if _cel_node == null:
			return
	_cel_node.set("scene_lines", scene_lines)
	_cel_node.set("scene_far", scene_far)


static func _srgb_in() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(TtData.file_path(path)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


func _noise_tex(freq: float, octaves: int, sd: int) -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	fn.fractal_octaves = octaves
	fn.seed = sd
	nt.noise = fn
	return nt


# PF-113c：各阶段只留下一步要用的贴图引用，尺寸不符就中止，避免黑场揭开半成品。
func _image(key: String, side: int, format: Image.Format, channels: int) -> Texture2D:
	# 贴图尺寸已由地图元数据给出，定长解压可避免数兆字节的输出缓冲反复扩容。
	var expected := side * side * channels
	var bytes := data._gz(key + ".bin.gz", expected)
	if bytes.is_empty() or bytes.size() != expected:
		_failed = true
		push_error("[tokyo] 地表贴图尺寸不符 " + key)
		return null
	return ImageTexture.create_from_image(Image.create_from_data(side, side, false, format, bytes))


func _prepare_ground(core: bool) -> void:
	if not core:
		var far: Dictionary = data.meta["far"]
		var fcn := int(far["cls_n"])
		var size := float(fcn) * float(far["res"])
		_tile_mat = _ground_mat(_image("far_cls", fcn, Image.FORMAT_L8, 1), _glow_tex,
				Vector2(float(far["x0"]), float(far["z0"])), Vector2(size, size), false)
		return
	_terrain = Node3D.new()
	_terrain.name = "Terrain"
	add_child(_terrain)
	var cn := int(data.meta["core"]["size"])
	var mc := _ground_mat(_image("core_cls", cn, Image.FORMAT_RGBA8, 4), _glow_tex,
			Vector2(-512.0, -512.0), Vector2(cn, cn), true)
	mc.set_shader_parameter("paint_tex", _image("paint", cn * 2, Image.FORMAT_L8, 1))
	var ar: Dictionary = data.meta["arena"]
	mc.set_shader_parameter("arena", Vector3(float(ar["x"]), float(ar["z"]), float(ar["r"])))
	var td := Vector2(tower_pos.x - float(ar["x"]), tower_pos.z - float(ar["z"])).normalized()
	mc.set_shader_parameter("tower_dir", td)
	var bo: Dictionary = data.meta["boss"]
	mc.set_shader_parameter("boss", Vector4(float(bo["x"]), float(bo["z"]), float(bo["r"]), float(bo["ang"])))
	_tile_mat = mc


func _open_tiles(file: String, group: String, mat: ShaderMaterial) -> bool:
	_stream = MeshStream.new()
	if not _stream.open(TtData.file_path(file)):
		_failed = true
		push_error("[tokyo] 网格流打开失败 " + file)
		return false
	_tile_mat = mat
	if group.is_empty():
		_tiles = _terrain
	else:
		_tiles = Node3D.new()
		_tiles.name = group
		add_child(_tiles)
	return true


func _advance_tiles(stage: String, until_us: int) -> bool:
	var filler := stage == "filler_mesh"
	if _stream == null and _tiles != null:
		# 同图恢复保留材质及父节点，重读流的游标不能用于新建第二个 FarCity。
		_stream = MeshStream.new()
		if not _stream.open(TtData.file_path(stage + ".bin.gz")):
			_failed = true
			return false
	elif _stream == null:
		if filler:
			_tile_mat = ShaderMaterial.new()
			_tile_mat.shader = SH_BLDG
			_tile_mat.set_shader_parameter("srgb_in", _srgb_in())
		if not _open_tiles(stage + ".bin.gz", "FarCity" if filler else "", _tile_mat):
			return false
	if filler:
		return _transfer_tiles(true, false, 0.0, until_us, "FarCity")
	return _transfer_tiles(false, false, 0.0, until_us, "Core" if stage == "core_mesh" else "Far")


# 只对无同步依赖的背景采用截止时间；超时可在同一通道继续，DK 用的块名、材质与原三角形顺序保持不变。
func _transfer_tiles(has_uv: bool, shadow: bool, vis_end: float, until_us: int, prefix := "") -> bool:
	# 手机远城和外圈地表都不投影、不可破坏，也没有逐格视距。压缩试验仍用原包围盒，避免改变量化精度。
	var batch_city := mobile and prefix == "FarCity"
	var batch_ground := mobile and prefix == "Far" and not _compress_terrain
	while until_us == 0 or (_submitted < 2 and Time.get_ticks_usec() < until_us):
		var arrays: Array
		var key: Vector2i
		if batch_city and _stream.tile == _stream.total:
			# 边缘和海面有缺格，读完才知道哪些组凑不齐；仍按每帧两张网格的上限提交。
			key = _far_groups.keys().back()
			arrays = _far_groups[key].arrays
			_far_groups.erase(key)
		else:
			# 缓存文件名不能可靠区分两层地表，只有核心规则网格可以按相邻列重排。
			arrays = _stream.next_tile(has_uv, until_us, prefix == "Core")
			if arrays.is_empty():
				_failed = _stream.failed
				if _failed:
					push_error("[tokyo] 网格流损坏 " + str(_tiles.name))
				return false
			if _stream.tile <= _skip_tiles:
				continue
			key = _stream.key
			if batch_city or (batch_ground and _stream.total == 64):
				if batch_city:
					# 横向跨零点配对能少带入视锥外的楼。负坐标要向下取整，不能用截断除法。
					key = Vector2i((key.x + 1) >> 1, key.y >> 1)
				else:
					# bake.py 把地表块头的坐标都写成零。只对完整的 8×8 布局按行序合并相邻四格，
					# 重连也用流中原序号，不能按已经提交的网格数推算位置。
					var index := _stream.tile - 1
					key = Vector2i((index % 8) >> 1, index >> 4)
				if not _far_groups.has(key):
					_far_groups[key] = MeshStream.FarBlock.new()
				var block := _far_groups[key]
				block.add(arrays)
				if block.count < 4:
					continue
				arrays = block.arrays
				_far_groups.erase(key)
		var mesh := ArrayMesh.new()
		# 含 UV2 的楼号、灯牌编码不能量化。纯地形压缩先留给近景和接缝截图对照，不影响默认几何。
		var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if not has_uv and _compress_terrain else 0
		# 外圈有挖空和不规则边缘，不能套核心区的规则网格。近景始终保留全部原三角。
		var lods := _ground_lod.build(arrays) if _ground_lod != null and prefix == "Core" and not has_uv else {}
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, flags)
		if mesh.get_surface_count() == 0:
			_failed = true
			return false
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [str(_tiles.name).left(1), key.x, key.y] if has_uv else "%s_%d" % [prefix, _stream.tile - 1]
		mi.mesh = mesh
		mi.material_override = _tile_mat
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			mi.visibility_range_end = vis_end
		_tiles.add_child(mi)
		tri_count += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_submitted += 1
		if _stream.tile == _stream.total and _far_groups.is_empty():
			_skip_tiles = 0
			_stream.close()
			_stream = null
			_tiles = null
			_tile_mat = null
			return true
	return false


func _build_terrain() -> void:
	var far: Dictionary = data.meta["far"]
	var cn := int(data.meta["core"]["size"])
	var ct := ImageTexture.create_from_image(Image.create_from_data(cn, cn, false, Image.FORMAT_RGBA8, _bytes("core_cls.bin.gz")))
	var gt := ImageTexture.create_from_image(Image.create_from_data(cn, cn, false, Image.FORMAT_RGB8, _bytes("glow.bin.gz")))
	_glow_tex = gt
	var fcn := int(far["cls_n"])
	var ft := ImageTexture.create_from_image(Image.create_from_data(fcn, fcn, false, Image.FORMAT_L8, _bytes("far_cls.bin.gz")))
	var mc := _ground_mat(ct, gt, Vector2(-512.0, -512.0), Vector2(cn, cn), true)
	var pb := _bytes("paint.bin.gz")
	var pn := int(round(sqrt(float(pb.size()))))
	mc.set_shader_parameter("paint_tex", ImageTexture.create_from_image(Image.create_from_data(pn, pn, false, Image.FORMAT_L8, pb)))
	var ar: Dictionary = data.meta["arena"]
	mc.set_shader_parameter("arena", Vector3(float(ar["x"]), float(ar["z"]), float(ar["r"])))
	var td := Vector2(tower_pos.x - float(ar["x"]), tower_pos.z - float(ar["z"])).normalized()
	mc.set_shader_parameter("tower_dir", td)
	var bo: Dictionary = data.meta["boss"]
	mc.set_shader_parameter("boss", Vector4(float(bo["x"]), float(bo["z"]), float(bo["r"]), float(bo["ang"])))
	var fsz := float(fcn) * float(far["res"])
	var mf := _ground_mat(ft, gt, Vector2(float(far["x0"]), float(far["z0"])), Vector2(fsz, fsz), false)
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)
	_load_tiles(root, _bytes("core_mesh.bin.gz"), mc, "Core", false)
	_load_tiles(root, _bytes("far_mesh.bin.gz"), mf, "Far", false)


func _ground_mat(tex: Texture2D, glow: Texture2D, org: Vector2, size: Vector2, is_core: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_GROUND
	m.set_shader_parameter("cls_l", tex)
	m.set_shader_parameter("glow_tex", glow)
	m.set_shader_parameter("org", org)
	m.set_shader_parameter("size_m", size)
	m.set_shader_parameter("core", is_core)
	m.set_shader_parameter("noise_tex", _noise)
	m.set_shader_parameter("srgb_in", _srgb_in())
	return m


func _load_tiles(root: Node3D, b: PackedByteArray, mat: Material, nm: String, shadows: bool) -> void:
	var n := b.decode_u32(0)
	var o := 4
	for i in n:
		var nv := b.decode_u32(o + 8)
		var ni := b.decode_u32(o + 12)
		o += 16
		var pos := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var nrm := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var ix := b.slice(o, o + ni * 4).to_int32_array()
		o += ni * 4
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [nm, i]
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		tri_count += ni / 3


## 东京湾：一块大水面压在外圈东边（岸线以西被地形盖住）
func _build_water() -> void:
	var m := ShaderMaterial.new()
	m.shader = SH_WATER
	m.set_shader_parameter("wave_noise", _noise_tex(0.02, 2, 5))
	m.set_shader_parameter("srgb_in", _srgb_in())
	var pm := PlaneMesh.new()
	pm.size = Vector2(8000.0, 16000.0)
	pm.subdivide_width = 15
	pm.subdivide_depth = 31
	var mi := MeshInstance3D.new()
	mi.name = "Bay"
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(5300.0, data.sea, 0.0)
	add_child(mi)


## 楼 + 首都高：烘焙好的网格（256 米一块）。顶点：pos / nrm / UV / UV2（种类 × 32 + 样式 + 256 × 楼号, 楼高）
func _build_buildings() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SH_BLDG
	mat.set_shader_parameter("srgb_in", _srgb_in())
	mat.set_shader_parameter("glow_tex", _glow_tex)
	mat.set_shader_parameter("wall_glow", 1.0)
	_build_mesh_file("bldg_mesh.bin.gz", "Buildings", mat, true)
	# 阳台 / 线脚 / 雨棚 / 电线……的细节网格：离远了整块不画（楼本身的墙面着色器接得上）
	_build_mesh_file("detail_mesh.bin.gz", "Details", mat, false, 190.0 if mobile else 420.0)
	# 远城不参与 DK，分帧时不再同步生成同一批实例。
	if not _baseline:
		return
	# 远城在 1 公里外，地面光贴图盖不到：另给一份不采样的材质
	var fm := ShaderMaterial.new()
	fm.shader = SH_BLDG
	fm.set_shader_parameter("srgb_in", _srgb_in())
	_build_mesh_file("filler_mesh.bin.gz", "FarCity", fm, false)


# 仅切换程序，不变更纹理、图集坐标、隐藏条件和塔身级别。
func _split_lights() -> bool:
	return _baseline or OS.get_cmdline_user_args().has("--pf113c-split")


func _build_tower() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = (load("res://shaders/tokyo_tower/tt_tower.gdshader") as Shader) if _split_lights() else SH_LIGHTS
	mat.set_shader_parameter("srgb_in", _srgb_in())
	mat.set_shader_parameter("base_y", tower_pos.y)
	_build_mesh_file("tower_mesh.bin.gz", "TokyoTower", mat, true)


## 霓虹灯牌 / LED 大屏 / 滚动播报：烘焙好的网格 + 三张图（_tasks/tokyo_tower/detail.py）
func _build_neon() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = (load("res://shaders/tokyo_tower/tt_neon.gdshader") as Shader) if _split_lights() else SH_LIGHTS
	if mat.shader == SH_LIGHTS:
		mat.set_shader_parameter("neon_panel", true)
	mat.set_shader_parameter("srgb_in", _srgb_in())
	# 三图随混合包导入，以原尺寸保留字形和图集边界。正式包要走持有中的 PCK，只有独立本地预览走资源路径。
	var content := get_node_or_null("/root/Content")
	for it: Array in TtData.NEON:
		var tex := TtData.neon_texture(content, it)
		if tex == null:
			_failed = true
			return
		mat.set_shader_parameter(str(it[0]), tex)
	_build_mesh_file("neon_mesh.bin.gz", "Neon", mat, false, 420.0 if mobile else 900.0)


func _build_mesh_file(file: String, nm: String, mat: ShaderMaterial, shadow: bool, vis_end := 0.0) -> void:
	# 塔身、霓虹、完好楼和楼饰保留同步可用性，先把整文件解压改为逐通道读取。
	if _failed:
		return
	if not _baseline:
		if _open_tiles(file, nm, mat):
			_transfer_tiles(true, shadow, vis_end, 0)
		return
	var b := _bytes(file)
	var root := Node3D.new()
	root.name = nm
	add_child(root)
	var n := b.decode_u32(0)
	var o := 4
	for i in n:
		var kx := b.decode_s32(o)
		var kz := b.decode_s32(o + 4)
		var nv := b.decode_u32(o + 8)
		var ni := b.decode_u32(o + 12)
		o += 16
		var pos := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var nrm := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var uv := b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		var uv2 := b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		var ix := b.slice(o, o + ni * 4).to_int32_array()
		o += ni * 4
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [nm.left(1), kx, kz]
		mi.mesh = m
		mi.material_override = mat
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			mi.visibility_range_end = vis_end
		root.add_child(mi)
		tri_count += ni / 3


## 树：芝公园 / 增上寺 / 各处绿地的圆团树冠（三团）+ 树干；夜里是深青绿，一个 MultiMesh
func _build_trees() -> void:
	var raw := FileAccess.get_file_as_bytes(TtData.file_path("trees.bin"))
	var n := raw.decode_u32(0)
	if n == 0:
		return
	var f := raw.slice(4).to_float32_array()
	var mesh := _tree_mesh()
	var mat := CityCel.flat(Color.WHITE, {"vcol": true, "soft": 0.18})
	var greens := [Color(0.24, 0.44, 0.44), Color(0.28, 0.48, 0.46), Color(0.22, 0.39, 0.46), Color(0.33, 0.46, 0.52)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	for k in n:
		var j := k * 5
		var sc := f[j + 3]
		var hs := 0.9 + 0.3 * fposmod(f[j + 4] * 3.7, 1.0)
		var bas := Basis(Vector3.UP, f[j + 4]).scaled(Vector3(sc, sc * hs, sc))
		mm.set_instance_transform(k, Transform3D(bas, Vector3(f[j], f[j + 1] - 0.3, f[j + 2])))
		mm.set_instance_color(k, greens[k % greens.size()])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Trees"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	tri_count += n * mesh.get_faces().size() / 3


func _tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sp := SphereMesh.new()
	sp.radial_segments = 7
	sp.rings = 4
	for bl: Array in [[Vector3(0, 6.0, 0), 3.3], [Vector3(1.2, 7.4, 0.6), 2.5], [Vector3(-1.0, 8.2, -0.5), 2.1]]:
		sp.radius = float(bl[1])
		sp.height = float(bl[1]) * 1.7
		var arr := sp.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for id in ids:
			st.set_color(Color(1, 1, 1))
			st.set_normal(ns[id])
			st.add_vertex(vs[id] + (bl[0] as Vector3))
	_box(st, Vector3(0, 2.2, 0), Vector3(0.32, 2.3, 0.32), Color(0.36, 0.28, 0.34))
	return st.commit()


## 路灯：灯杆（深色）+ 伸向路面的灯臂 + 灯头（顶点色 a < 1 = 自发光）；实例色 = 暖 / 冷
func _build_lamps() -> void:
	var raw := FileAccess.get_file_as_bytes(TtData.file_path("lamps.bin"))
	var n := raw.decode_u32(0)
	if n == 0:
		return
	var f := raw.slice(4).to_float32_array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pole := Color(0.30, 0.28, 0.38)
	_box(st, Vector3(0, 3.6, 0), Vector3(0.11, 3.6, 0.11), pole)
	_box(st, Vector3(0.8, 7.1, 0), Vector3(0.85, 0.07, 0.07), pole)
	_box(st, Vector3(1.55, 6.95, 0), Vector3(0.38, 0.1, 0.2), Color(1.0, 1.0, 1.0, 0.84))
	var mesh := st.commit()
	var cols := [Color(1.0, 0.80, 0.55), Color(0.80, 0.90, 1.0)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	for k in n:
		var j := k * 5
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, -f[j + 3]), Vector3(f[j], f[j + 1] - 0.1, f[j + 2])))
		mm.set_instance_color(k, cols[int(f[j + 4]) % 2])
	var mi := MultiMeshInstance3D.new()
	mi.name = "StreetLamps"
	mi.multimesh = mm
	mi.material_override = CityCel.flat(Color.WHITE, {"vcol": true})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	tri_count += n * mesh.get_faces().size() / 3


## SurfaceTool 里加一个轴对齐盒子（中心 c、半尺寸 h），六个面（同 ny_level._add_box）
static func _box(st: SurfaceTool, c: Vector3, h: Vector3, col: Color) -> void:
	var faces := [
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD]]
	for fc: Array in faces:
		var n: Vector3 = fc[0]
		var u: Vector3 = fc[1]
		var v: Vector3 = fc[2]
		var o := c + n * h
		var uu := u * h
		var vv := v * h
		var p := [o - uu - vv, o + uu - vv, o + uu + vv, o - uu + vv]
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p[k])


# 六种漂浮物共享随机序列；分批提交不能改变抽样顺序和最终数量。
func _step_float() -> bool:
	if floater == null:
		floater = TtFloat.new()
		floater.name = "Floating"
		add_child(floater)
		(floater as TtFloat).prepare(tower_pos, func(x: float, z: float) -> float: return _top_at(x, z), tower_half, mobile, _noise, _srgb_in())
		return false
	var done := (floater as TtFloat).step_build()
	if done:
		tri_count += int(floater.get("tri_count"))
	return done


func _build_float() -> void:
	floater = TtFloat.new()
	floater.name = "Floating"
	add_child(floater)
	floater.call("build", tower_pos, func(x: float, z: float) -> float: return _top_at(x, z), tower_half, mobile, _noise, _srgb_in())
	tri_count += int(floater.get("tri_count"))


## 楼顶 / 地面里高的那个（碎片别插进楼里）
func _top_at(x: float, z: float) -> float:
	return maxf(data.height(x, z), data.solid_h(x, z))


## 展望台顶上一点（which 0 大展望台 / 1 顶层展望台）：沿塔的 u 轴、塔身外侧和展望台外沿中间；dy = 离台顶的高度
func deck_point(which: int, dy: float) -> Vector3:
	var tw: Dictionary = data.meta["tower"]
	var ang := float(tw["ang"])
	var top := float(tw["main_deck"][1]) if which == 0 else float(tw["top_deck"][1])
	var half := float(tw["main_deck_half"]) if which == 0 else float(tw["top_deck_half"])
	var shaft := tower_half(top) + 0.25 * tower_half(top) * 0.5 + 0.45 + 0.5
	var r := (shaft + half) * 0.5
	return Vector3(tower_pos.x + cos(ang) * r, tower_pos.y + top + dy, tower_pos.z + sin(ang) * r)


func tower_half(y: float) -> float:
	var yy := clampf(y, 0.0, 333.0)
	for i in range(PROF_Y.size() - 1):
		if yy <= float(PROF_Y[i + 1]):
			return lerpf(float(PROF_W[i]), float(PROF_W[i + 1]), (yy - float(PROF_Y[i])) / (float(PROF_Y[i + 1]) - float(PROF_Y[i])))
	return 0.5


func _pick_spawn() -> void:
	# 增上寺：三解脱门和大殿之间的广场，面朝铁塔（大殿屋顶后面就是塔）
	var sp: Array = data.meta["spawn"]
	_spawn = Vector3(float(sp[0]), data.height(float(sp[0]), float(sp[2])) + 0.05, float(sp[2]))
	_spawn_yaw = float(data.meta["spawn_yaw"])


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 4
	add_child(ui)
	var cr := Label.new()
	cr.text = "地图数据：国土地理院 · 国土交通省 PLATEAU（CC BY 4.0）· © OpenStreetMap contributors (ODbL)"
	cr.add_theme_font_size_override("font_size", 12)
	cr.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	cr.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12, 0.5))
	cr.add_theme_constant_override("outline_size", 3)
	if font != null:
		cr.add_theme_font_override("font", font)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mobile:
		cr.set_anchors_preset(Control.PRESET_TOP_LEFT)
		cr.position = Vector2(336.0, 6.0)      # 小地图和它右边那列按钮的右边
	else:
		cr.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		cr.offset_left = 12.0
		cr.offset_top = -24.0
		cr.offset_bottom = -6.0
		cr.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ui.add_child(cr)
	_exit_hint = Label.new()
	_exit_hint.add_theme_font_size_override("font_size", 24)
	_exit_hint.add_theme_color_override("font_color", Color(1, 1, 1))
	_exit_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.07, 0.18))
	_exit_hint.add_theme_constant_override("outline_size", 7)
	if font != null:
		_exit_hint.add_theme_font_override("font", font)
	_exit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_exit_hint.offset_top = 96.0
	_exit_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_exit_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_hint.visible = false
	ui.add_child(_exit_hint)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 15)
	_stats.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_stats.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_stats.add_theme_constant_override("outline_size", 4)
	if font != null:
		_stats.add_theme_font_override("font", font)
	_stats.visible = OS.get_cmdline_user_args().has("--tt-stats")
	ui.add_child(_stats)


func _exit_tree() -> void:
	# 临时流和跨帧数组属于当前地图，断线换图或撤销候选时不能留到下一次。
	_stop_build()
	# 取消的候选没有接管大厅环境，不得重置阴影。
	if room_candidate and not _room_active:
		return
	if _cel_node != null and is_instance_valid(_cel_node):
		_cel_node.set("scene_lines", 0.0)
		_cel_node.set("scene_far", 0.0)
	if CelMode.level == 0:
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
	if cam != null:
		cam.floor_fn = Callable()
		cam.occl_fn = Callable()
		cam.cam.far = _old_far
	if player != null:
		player.ground_ref = 0.0
		player.bound = Player.BOUND


class _Tick extends Node:
	var cb: Callable
	func _process(dt: float) -> void:
		if cb.is_valid():
			cb.call(dt)


# ---------- 契约（同 ny_level / sf_level） ----------

func ground(x: float, z: float) -> float:
	return data.height(x, z)


func floor_at(x: float, z: float, y := INF) -> float:
	var h := data.height(x, z)
	var below := (maxf(y, h) + BODY_HEAD) if y < 1.0e8 else 1.0e9
	return maxf(h, _sh(x, z, below))        # TB-01


func spawn_point() -> Vector3:
	return _spawn


func spawn_yaw() -> float:
	return _spawn_yaw


func sky_arrive_h() -> float:
	return 180.0


func scene_bounds() -> Array:
	return [Vector3(0.0, 0.0, 0.0), 760.0, 700.0]


func period() -> float:
	return 0.0


func wrap(p: Vector3) -> Vector3:
	return p


func near(p: Vector3, _ref: Vector3) -> Vector3:
	return p


# 联机由主控等 view_ready，单机在同一个黑场等建场；两路都用同一个 DK 与碎晶预热入口。
func warm_view() -> void:
	if _tb != null:        # TB-01：DK 的着色器（体素四边形 / 碎块 / 烟 / 楼的 DK 变体）趁载入黑场先编好
		var c3 := get_viewport().get_camera_3d()
		_tb.call("warm", c3.global_position - c3.global_basis.z * 6.0 if c3 != null else _spawn + Vector3(0.0, 2.0, 0.0))
	if is_instance_valid(floater) and not _baseline:
		(floater as TtFloat).warm(get_viewport().get_camera_3d())


func prewarm(_timeout := 10.0) -> float:
	while not _complete:
		if _failed or not is_inside_tree() or is_queued_for_deletion():
			return 0.0
		await get_tree().process_frame
	warm_view()
	for _i in 4:
		await get_tree().process_frame
	return 0.1 + float(await preload("res://scripts/perf_kit/pk_gl.gd").settle(get_tree()))


func stats_text() -> String:
	var p := player.global_position if player != null else Vector3.ZERO
	return "东京 · 东京铁塔：楼 %d 栋 · 远城 %d 栋 · 三角形 %d · 载入 %.0f ms · 最长帧 %.1f ms · FPS %d\n位置 (%.0f, %.0f, %.0f) %s" % [
		int(data.meta["buildings"]), int(data.meta["filler"]), tri_count, build_ms, worst_frame_ms, Engine.get_frames_per_second(),
		p.x, p.y, p.z, "核心区" if data.in_core(p.x, p.z) else "数据外"]


func layer_of(_p: Vector3) -> String:
	return "surface"


func points(_kind: String) -> Array:
	return []


func remote_blast(_p: Vector3, _r: float) -> void:
	pass


# ---------- TB-01 环形楼破坏（接线在 scripts/tt_boss/tb_dk.gd）：Destruct 模式 4 的入口 + 给 Boss 的接口 ----------

## 球形爆破 / 沿线犁一道（签名同涩谷 / 纽约；Destruct.blast、联机同步、scripts/boss_kit/bk_wreck.gd 都走这里）。返回打没打到环形楼
func dx_city_blast(pos: Vector3, r: float, power: float, dir: Vector3, opts := {}) -> bool:
	# 砸地特效会同步调用破坏入口。本地先挖会让角色跌穿仍被房间认作实心的楼顶；联机破坏只消费权威结果。
	if room_candidate:
		return false
	return _tb != null and bool(_tb.call("blast", pos, r, power, dir, opts))


func dx_city_trench(from: Vector3, to: Vector3, width: float, power: float) -> bool:
	# 剑气同样不能在服务端裁定之前改变脚底和遮挡。
	if room_candidate:
		return false
	return _tb != null and bool(_tb.call("trench", from, to, width, power))


## 这圈楼现在的样子：[{"i", "bid", "x0", "z0", "x1", "z1", "base", "top", "style", "cut" 现在的顶高, "alive" 还立着}]
func dk_ring() -> Array:
	return _tb.call("ring_info") if _tb != null else []


## 第 i 栋整栋推倒（dir = 往哪边倒）；演出是 DK 平时的坍塌，一帧只开塌一栋
func dk_flatten(i: int, dir: Vector3) -> void:
	if _tb != null:
		_tb.call("flatten", i, dir)


## 这圈楼全部复原（Boss 重打）
func dk_reset() -> void:
	if _tb != null:
		_tb.call("reset")


## 断面 / 室内的余烬色和亮度（0 = 关）
func dk_ember(col: Color, k: float) -> void:
	if _tb != null:
		_tb.call("set_ember", col, k)


## 碰撞：打过 / 塌过的列（dk.touched）环形楼按体素答，别的照烘焙数据（同 ny_level 的 _sh / _sc / _sa）
## 塔被熔断之后（tb_cut_y）塔身那一片断口以上不算实心；落在场上的几截（tb_solids）按竖圆柱算实心
func _sh(x: float, z: float, below := 1.0e9) -> float:
	var h: float
	if dk == null or not bool(dk.call("touched", x, z)):
		h = data.solid_h(x, z, below)
	else:
		h = float(_tb.call("solid_h", x, z, below))
	if h > tb_cut_y and _tb_in_tower(x, z):
		h = minf(data.solid_top(x, z), tb_cut_y)
		var sl := data.slab_at(x, z)
		if sl.x < minf(below, tb_cut_y):
			h = maxf(h, minf(sl.y, tb_cut_y))
	for c: Array in tb_solids:
		if float(c[3]) < below and Vector2(x - float(c[0]), z - float(c[1])).length_squared() < float(c[2]) * float(c[2]):
			h = maxf(h, float(c[4]))
	return h


func _sc(x: float, z: float, y: float) -> float:
	var c: float
	if dk == null or not bool(dk.call("touched", x, z)):
		c = data.solid_ceil(x, z, y)
	else:
		c = float(_tb.call("solid_ceil", x, z, y))
	if c >= tb_cut_y and c < 1.0e8 and _tb_in_tower(x, z):
		return INF
	return c


func _sa(p: Vector3) -> bool:
	for c: Array in tb_solids:
		if p.y >= float(c[3]) and p.y <= float(c[4]) and Vector2(p.x - float(c[0]), p.z - float(c[1])).length_squared() < float(c[2]) * float(c[2]):
			return true
	if p.y > tb_cut_y and _tb_in_tower(p.x, p.z):
		return false
	if dk == null or not bool(dk.call("touched", p.x, p.z)):
		return data.solid_at(p)
	return bool(_tb.call("solid_at", p))


## DK-03 破坏自检 / 压测的起点（scripts/destruct_kit/dk_bench.gd）：芝公园西边一栋 36 米的楼，西面是一整面直墙、前面是街。`--dk-at=x,z` 改
func dk_test_point() -> Vector3:
	var at := Vector2(-245.0, -319.0)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dk-at="):
			var xs := a.substr(8).split(",")
			if xs.size() == 2:
				at = Vector2(float(xs[0]), float(xs[1]))
	return Vector3(at.x, data.height(at.x, at.y), at.y)


func _tb_in_tower(x: float, z: float) -> bool:
	return Vector2(x - tower_pos.x, z - tower_pos.z).length_squared() < 70.0 * 70.0


func find_spawn_near(center: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator = null) -> Vector3:
	var r := rng if rng != null else RandomNumberGenerator.new()
	for _i in 24:
		var q := center + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(r_min, r_max)
		if _sh(q.x, q.z) == -INF and data.in_data(q.x, q.z, EDGE):        # TB-01
			return Vector3(q.x, floor_at(q.x, q.z) + 0.05, q.z)
	return spawn_point()


func solid_at(p: Vector3) -> bool:
	return _sa(p)        # TB-01


func blocked(from: Vector3, to: Vector3) -> bool:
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
	var cap := FLY_CAP
	var sc := _sc(p.x, p.z, p.y + 0.5)        # TB-01
	if sc < 1.0e8:
		cap = minf(cap, sc - BODY_H)
	return cap


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	# 载入失败后仍需等待上层撤场，残缺的地图不能继续修改环境或约束玩家。
	if _failed:
		return
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0)
	if _stats != null and _stats.visible:
		_stats.text = stats_text()
		_stats.position = Vector2(18.0, get_viewport().get_visible_rect().size.y - 110.0)
	_cel_env()
	_cel_lines()
	# D14 的软边速度必须由服务端一同处理。这里只提供边缘夜雾的截图对照，不改坐标、镜头远裁面和移动。
	if _edge_fog and player != null:
		var p := player.global_position
		var margin := TtData.HALF - EDGE - maxf(absf(p.x), absf(p.z))
		env.fog_depth_end = lerpf(700.0, 2600.0, smoothstep(0.0, 80.0, margin))
	_tick_exit(dt)
	if player != null:
		_constrain(dt)


func _tick_exit(dt: float) -> void:
	if player == null or _exit_hint == null or _exit_sent:
		return
	if get_parent() != null and bool(get_parent().get("_switching")):
		return
	var y := player.global_position.y
	_tip_t = maxf(_tip_t - dt, 0.0)
	# 有正式房投影就只能等撤离阵，不提示玩家走会被服务器拒绝的高空出口。
	if is_instance_valid(_raid_view) or (raid != null and is_instance_valid(raid) and bool(raid.get("running"))):
		_exit_hint.visible = false      # TK-RAID：搜打撤进行中只能走传送阵离开（同 city_level），不然东西白带走
		return
	if y > EXIT_Y - 110.0:
		_exit_hint.text = "再往上飞 %d 米 · 离开东京回主城" % maxi(int(EXIT_Y - y), 0)
		_exit_hint.visible = true
	elif _tip_t > 0.0 and not debug_keys:
		_exit_hint.text = "东京 · 东京铁塔　往高空飞就能回主城"
		_exit_hint.visible = true
	else:
		_exit_hint.visible = false
	if y > EXIT_Y:
		_exit_sent = true
		_exit_hint.visible = false
		exit_requested.emit()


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


## 同 ny_level._constrain：头顶夹住（桥面、塔身底）、撞墙沿墙滑、地上走贴缓坡、夹进 1 公里
func _constrain(dt: float) -> void:
	var p := player.global_position
	if _last.x == INF:
		_last = p
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var mv := Vector2(p.x - _last.x, p.z - _last.z)
	if not _is_warp(mv, dt):
		var cap := minf(y_cap(Vector3(p.x, minf(p.y, _last.y), p.z)), y_cap(_last) + 6.0)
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
			var rise := h - p.y
			if (rise > 0.02 and rise <= STEP_UP and (player.is_on_floor() or rise < 0.6)) \
					or (rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6)):
				p.y = h
				_floor.global_position = Vector3(p.x, h - 1.0, p.z)
	var c := data.clamp_in(p.x, p.z, EDGE)
	if c.x != p.x or c.y != p.z:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
	var q := Vector3(c.x, p.y, c.y)
	player.global_position = q
	_last = q


func _wall_at(q: Vector2, y: float, air: bool) -> bool:
	var h := data.height(q.x, q.y)
	if air:
		if h - y > TERR_LIFT:
			return true
		return _sh(q.x, q.y, y + BODY_H - 0.05) - y > AIR_LIFT        # TB-01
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
	return maxf(h, _sh(x, z, maxf(y, h) + BODY_HEAD))        # TB-01


# 俯冲只需沿水平投影每半米查看脚底高度，避免按整段下落高度循环。
# 第一次跨过表面时二分到接触点，防止旧的移动地板把玩家送到楼外半空。
func dive_contact(a: Vector3, b: Vector3) -> Vector4:
	var steps := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() * 2.0))
	var low := a
	for i in range(1, steps + 1):
		var high := a.lerp(b, float(i) / float(steps))
		if high.y <= _fl_own(high):
			for j in 10:
				var mid := low.lerp(high, 0.5)
				if mid.y <= _fl_own(mid):
					high = mid
				else:
					low = mid
			# 横向撞立面时不能沿墙爬到楼顶，保留靠墙前的水平位置。
			if _fl_own(high) > high.y + 0.06:
				high = Vector3(low.x, b.y, low.z)
				var floor_y := _fl_own(high)
				return Vector4(high.x, maxf(high.y, floor_y), high.z, 1.0 if high.y <= floor_y else 0.0)
			return Vector4(high.x, _fl_own(high), high.z, 1.0)
		low = high
	return Vector4(b.x, b.y, b.z, 0.0)


func _fl_own(p: Vector3) -> float:
	var h := data.height(p.x, p.z)
	var y := maxf(p.y, h)
	if player.st != Player.St.GROUND and player.st != Player.St.DIVE:
		return maxf(h, _sh(p.x, p.z, y + AIR_LIFT))        # TB-01
	return maxf(h, _sh(p.x, p.z, y + BODY_HEAD))        # TB-01


func _jump_reach(y: float) -> float:
	var vy := maxf(player.velocity.y, 0.0)
	return y + vy * vy / (2.0 * Player.GRAVITY)


func _physics_process(dt: float) -> void:
	# 霓虹等资源校验失败时地板尚未创建，跳过残余物理帧以免掩盖原始加载错误。
	if _failed or player == null or data == null:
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
		var rise := h - p.y
		if rise > 0.02 and rise <= STEP_UP:
			if player.is_on_floor() or rise < 0.6:
				player.global_position.y = h
			else:
				player.global_position.y = minf(h, p.y + MANTLE_SPD * dt)
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
		elif rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6):
			player.global_position.y = h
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
	return maxf(h, _sh(x, z, player.global_position.y + 2.2))        # TB-01


# ---------- GM 面板「场景」页（2026-12-17 起原来 tokyo_tower_test 里的 F3 / F4 / F6 / F7 并到 F10 面板；F2 统计在「性能」页） ----------

func gm_places() -> Array:
	return [["出生点", func() -> void: player.global_position = spawn_point()],
		["大展望台顶", func() -> void: player.global_position = deck_point(0, 0.5)],      # 塔身外、展望台檐里
		["中央擂台", goto_arena], ["铁塔 Boss 场", goto_boss]]


## 东麻布中央擂台：站在南头，面朝铁塔
func arena_point() -> Vector3:
	var ar: Dictionary = data.meta["arena"]
	var yaw := float(ar["yaw"])
	var back := Vector3(sin(yaw), 0.0, cos(yaw)) * 24.0
	var x := float(ar["x"]) + back.x
	var z := float(ar["z"]) + back.z
	return Vector3(x, data.height(x, z) + 0.05, z)


func goto_arena() -> void:
	_goto(arena_point(), float(data.meta["arena"]["yaw"]))


## 铁塔 Boss 场：站在东麻布那头的街口里面一点，面朝塔心。Boss 放在塔心（tower_pos），场子半径 data.meta["boss"]["r"]
func boss_point() -> Vector3:
	var bo: Dictionary = data.meta["boss"]
	var a := float((bo["gates"] as Array)[0])
	var x := tower_pos.x + cos(a) * (float(bo["r"]) - 8.0)
	var z := tower_pos.z + sin(a) * (float(bo["r"]) - 8.0)
	return Vector3(x, data.height(x, z) + 0.05, z)


func goto_boss() -> void:
	var p := boss_point()
	_goto(p, atan2(p.x - tower_pos.x, p.z - tower_pos.z))


func _goto(p: Vector3, yaw: float) -> void:
	player.global_position = p
	player.velocity = Vector3.ZERO
	player.face_now(yaw)
	if cam != null:
		cam.snap(yaw, -0.06, 9.0)
