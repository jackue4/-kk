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
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")      # 通用稳帧套件（2026-12-11 PK-01）
const CeZones := preload("res://scripts/city_ext/ce_zones.gd")      # CE-01 外圈分区（默认开，`-- --city-districts=off` 关）
const CePatch := preload("res://scripts/city_ext/ce_patch.gd")
# PF-182：下面五个建模脚本只有真的挂那块视图才用。写成 preload 会让默认联机城进图也把整串脚本编译一遍（K20 上约 5 秒），所以用到才读。
const CE_BUILD := "res://scripts/city_ext/ce_build.gd"
const CelMode := preload("res://scripts/cel/cel_mode.gd")
const CoData := preload("res://scripts/city_coast/co_data.gd")      # CO-01 海岸 / 盘山公路 / 列车（默认开，`-- --city-coast=off` 关 = 原来的循环世界）
const CO_BUILD := "res://scripts/city_coast/co_build.gd"
const McData := preload("res://scripts/city_machi/mc_data.gd")      # MC-01 樱丘街区（默认开，`-- --city-machi=off` 关 = 原来的空草坪和外圈楼）
const McPatch := preload("res://scripts/city_machi/mc_patch.gd")
const MC_BUILD := "res://scripts/city_machi/mc_build.gd"
const CuSkin := preload("res://scripts/city_up/cu_skin.gd")          # CU-01 全城升级：高楼墙面贴图（默认开，`-- --city-up=off` 关）
const CITY_LIFE := "res://scripts/city_life/cl_life.gd"        # CL-01 店面贴图 / 街边小件 / 车流 / 行人（默认开，`-- --city-life=off` 关）
const HrPatch := preload("res://scripts/city_hero/hr_patch.gd")       # HR 十字路口精品楼（hero.bin 有就开，`-- --city-hero=off` 关）
const HR_BUILD := "res://scripts/city_hero/hr_build.gd"
const CityBaked := preload("res://scripts/city/city_baked.gd")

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
var boulevard: Node3D = null
var harbor_view: Node3D = null
var machi: McData = null         # scripts/city_machi/（MC-01）：街区的数据与碰撞；空 = 没开
var machi_view: Node3D = null
var up: Node = null                 # scripts/city_up/（CU-01）高楼墙面贴图
var life: Node = null                # scripts/city_life/（CL-01）
var hero_view: Node3D = null        # scripts/city_hero/hr_build.gd（HR 十字路口精品楼，挂在 world 下）
var _shadow_px := 0                 # CO-01 进城临时提过太阳阴影图（离场还原）
var _edge_t := 0.0               # 走到最远的海面被拦下来时，提示还显示几秒
# 光晕强度仍逐帧平滑，昂贵的楼体遮挡查询按墙钟最多 10 Hz。
var _flare_next_usec := 0
var _flare_occluded := false
var _flare_put: Array = []       # 光晕上次按什么摆的：[太阳在屏幕哪, 强度, 控件大小]
var _load_baseline := false
var _load_ready := false
## PF-55c：关卡对象构造的时刻（main._enter_level 里 load(脚本) + new() 之后、add_child 之前）。
## 探针拿它和 load_timings.started（_ready 时刻）把进场那一帧拆成「入口同步段」与「关卡 _ready 之后」两截，
## 见 _tasks/perf/pf55c_black_frames.gd。只读一个时间戳，不影响加载流程。
var created_usec := Time.get_ticks_usec()
## PF-55f：预热分段打印开关（见 _warm_trace）
var _warm_trace_on: bool = OS.get_cmdline_user_args().has("--warm-trace")


## PF-182：晴湾数据在网页上归 map_shibuya_bay 分片，不和核心数据同目录。本地烘焙目录有就直接读。
func _bay_file(file: String) -> String:
	var here := data.package_dir + file
	var depot := get_node_or_null("/root/Content")
	if depot == null or FileAccess.file_exists(here):
		return here
	return str(depot.call("file_path", CityData.PACK, "data/" + file))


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
	# 总开关与单项对照需共用PF-55 的取值。
	_load_baseline = PerfFlags.baseline("PF-55")
	if _load_baseline:
		await _load_city(false)
	else:
		# Boss 导演挂好后会立即安排预热，先就绪日光才能编到实战用的变体。
		_load_sky()


var _city_pack_owner: Node
var _city_art := preload("res://scripts/city_harbor/palette.gd").new()


var build_slice_us := 0           # 手机黑幕里建场每帧最多干多久，各模块经 CityBaked.slice_us 读；0 = 照自己的老节奏


func _load_city(sliced: bool) -> void:
	var tree := get_tree()
	# 关卡直启也需要有引用的内容包，否则直到搜打撤接入前只能拿到原始文件，贴图全部缺失。
	var depot := tree.root.get_node_or_null("Content")
	if depot != null and not depot.call("is_ready", CityData.PACK):
		_city_pack_owner = depot
		if not depot.call("ensure", CityData.PACK) and not await depot.call("wait_ready", CityData.PACK):
			push_error("[city] 无法挂载涩谷内容包")
			return
		if not is_inside_tree():
			return
	if not await _city_art.mount(depot) or not is_inside_tree():
		return
	data = CityData.new()
	if not await data.load_all(load_timings, tree, not sliced):
		# 让入口按失败状态返回，避免用半读完的地图接管玩家和相机。
		return
	# CE-01 外圈分区（默认开，`-- --city-districts=off` 关）：数据载入后、世界搭建前在内存里补丁（挖外圈合成楼 / 加新楼 / 抬坡），scripts/city_ext/
	# 手机：三层补丁（外圈、樱丘、十字路口）的结果离线算好了就直接贴，逐字节相同；没有、过期或关了分区照旧现算
	var pasted := {}
	if mobile and sliced and CityBaked.on() and CeZones.enabled() and CoData.enabled() and McData.enabled() and HrPatch.enabled():
		build_slice_us = 40_000
		pasted = await CityBaked.apply(data, tree)
		if not is_inside_tree():
			return
		await CityBaked.fetch_art(data, tree, build_slice_us)
		if not is_inside_tree():
			return
	if CeZones.enabled():
		var tc := Time.get_ticks_usec()
		if pasted.is_empty():
			await CePatch.apply(data, tree if sliced else null)
		if not is_inside_tree():
			return
		load_timings.mark("外圈分区补丁（含让帧）", tc)
	if CoData.enabled():
		var tk := Time.get_ticks_usec()
		var co: CoData = pasted["coast"] if not pasted.is_empty() else CoData.new()
		if not pasted.is_empty() or co.open(data.package_dir + "coast.bin"):
			coast = co
			data.coast = co
			var harbor := CoData.Harbor.new()
			if harbor.attach(_bay_file("hb_city.bin")):
				co.harbor = harbor
				var concourse := CoData.Harbor.new()
				if concourse.open(_bay_file("hb_center.bin")):
					co.concourse = concourse
				var plaza := CoData.Harbor.new()
				if plaza.open(_bay_file("hb_plaza.bin")):
					co.plaza = plaza
			else:
				push_warning("[city] 晴湾地形未能读取")
		load_timings.mark("海岸数据", tk)
	# 读完海岸索引就让浏览器并行编译临海地表。预热覆盖静态网格
	# 和实例两种格式，与主城地面、樱丘和楼体的准备重叠。
	var warming: Node3D
	if OS.has_feature("web") and sliced and coast != null and coast.harbor != null:
		var thb := Time.get_ticks_usec()
		warming = (load("res://scripts/city_harbor/harbor.gd") as GDScript).new()
		add_child(warming)
		await warming.call("prepare",sliced)
		if not is_inside_tree():
			return
		load_timings.mark("晴湾地面预热",thb)
	if McData.enabled():
		var tm := Time.get_ticks_usec()
		var mc: McData = pasted["machi"] if not pasted.is_empty() else McData.new()
		if not pasted.is_empty() or mc.open(data.package_dir + "machi.bin"):
			machi = mc
			if pasted.is_empty():
				await McPatch.apply(data, mc, tree if sliced else null)
			if not is_inside_tree():
				return
		load_timings.mark("樱丘街区补丁（含让帧）", tm)
	# HR 十字路口精品楼（_tasks/city_hero/DESIGN.md）：格子网格里挖掉要换的楼、换大屏行；没有 hero.bin 就什么都不做
	if HrPatch.enabled() and pasted.is_empty():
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
	# PF-114：空地回退扫描独立取离楼距离，建城不再为搜打撤延后压缩。
	# 街区碰撞仍要接入同一个世界，地面像素由分层数据接口读取。
	world.machi = machi
	add_child(world)
	# PF-184：只给 Windows 原生端。随机格点图在后台线程里先算着，场建完再用
	var pc_ground: GDScript = load("res://scripts/pc/pc_ground.gd") if not mobile and not OS.has_feature("web") else null
	var noise: Array = pc_ground.call("begin") if pc_ground != null else []
	if not await world.setup(data, load_timings, sliced):
		return
	var td := Time.get_ticks_usec()
	dk_city = CityDk.new()
	add_child(dk_city)
	# DK 裁图和池预建随 PF-55 黑场分批提交；同步对照入口仍可在当前帧完成接线。
	if sliced:
		if not await dk_city.build_sliced(self):
			return
	else:
		dk_city.build(self)
	dk = dk_city.dk
	load_timings.mark("DK 破坏接线", td)
	if data.has_meta(HrPatch.META):
		td = Time.get_ticks_usec()
		hero_view = (load(HR_BUILD) as GDScript).new()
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
		ext = (load(CE_BUILD) as GDScript).new()
		add_child(ext)
		await ext.call("setup", self, sliced)
		if _mood != null:
			_mood.call("refresh")      # 分区的招牌刚建好，对上现在的时辰
		load_timings.mark("外圈分区建模（含让帧）", t)
	if coast != null:
		t = Time.get_ticks_usec()
		coast_view = (load(CO_BUILD) as GDScript).new()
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
		if bool((load(CITY_LIFE) as GDScript).call("enabled")):
			t = Time.get_ticks_usec()
			life = (load(CITY_LIFE) as GDScript).new()
			add_child(life)
			await life.setup(self, sliced)
			if _mood != null:
				_mood.call("refresh")
			load_timings.mark("城市生活（含让帧）", t)
	if machi != null:
		t = Time.get_ticks_usec()
		machi_view = (load(MC_BUILD) as GDScript).new()
		add_child(machi_view)
		await machi_view.call("setup", self, sliced)
		if not OS.get_cmdline_user_args().has("--haru-off"):
			var spring: Node = (load("res://scripts/haru/spring.gd") as GDScript).new()
			spring.name = "Haru"
			add_child(spring)
			await spring.call("setup", machi_view, sliced)
		if mobile:
			machi_view.call("finish_trees")
		if _mood != null:
			_mood.call("refresh")
		load_timings.mark("樱丘街区建模（含让帧）", t)
	if coast_view != null and (life != null or (coast != null and coast.harbor != null)):
		t = Time.get_ticks_usec()
		boulevard = (load("res://scripts/city_boulevard/boulevard.gd") as GDScript).new()
		add_child(boulevard)
		await boulevard.call("setup", self, sliced)
		if not is_inside_tree():
			return
		if _mood != null:
			_mood.call("refresh")
		load_timings.mark("主城林荫道（含让帧）", t)
	if CuSkin.enabled():
		up = CuSkin.new()
		add_child(up)
		await up.call("setup", self)
		if not is_inside_tree():
			return
		if _mood != null:
			_mood.call("refresh")
	if coast != null and coast.harbor != null:
		t = Time.get_ticks_usec()
		harbor_view=warming
		if harbor_view == null:
			harbor_view = (load("res://scripts/city_harbor/harbor.gd") as GDScript).new()
			add_child(harbor_view)
		await harbor_view.call("setup", self, sliced)
		if not is_inside_tree():
			return
		if _mood != null:
			_mood.call("refresh")
		load_timings.mark("晴湾建筑与街具（含让帧）",t)
		if mobile and machi_view != null:
			t = Time.get_ticks_usec()
			var hill := preload("res://scripts/city_harbor/hill_visibility.gd").new()
			add_child(hill)
			await hill.setup(self,sliced)
			if not is_inside_tree():
				return
			load_timings.mark("樱丘远景遮挡表（含让帧）",t)
	build_slice_us = 0
	if _mood != null:
		_mood.call("lamps_ready")      # 路灯照在地上的光：三处的灯都建好了再收
	if pc_ground != null:
		t = Time.get_ticks_usec()
		pc_ground.call("start", world, noise)      # PF-184：地面按地块整理着色器，画面不变
		load_timings.mark("地面着色器整理", t)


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
		# 总开关与单项对照需共用PF-98 的取值。
		if mobile and not PerfFlags.baseline("PF-98"):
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
	# 日光由玩家画质设置管理。自动收放特效、分辨率和远景时，不能反复切换级联或关掉整座城市的投影。
	Perf.attach(self, {"env": env, "dk": dk, "period": period(), "tier": (2 if OS.has_feature("web") else 1) if mobile else 0, "steps": world.perf_steps()})


func _exit_tree() -> void:
	_city_art.unmount()
	if is_instance_valid(_city_pack_owner):
		_city_pack_owner.call("release", CityData.PACK)
		_city_pack_owner = null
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
# 总开关与单项对照需共用PF-98b 的取值。
static var _pf98b_base: bool = PerfFlags.baseline("PF-98b")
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
	var ahead := c3.global_position - c3.global_basis.z * 6.0 if c3 != null else spawn_point() + Vector3(0, 2, 0)
	dk_city.warm(ahead)
	var tidy: Callable = (load("res://scripts/pc/pc_keep.gd") as GDScript).call("pose", player.get("hero") if player != null else null, ahead)
	t = load_timings.mark("预热样本提交", t)
	for _i in 4:
		await tree.process_frame
	if tidy.is_valid():
		tidy.call()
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
	# 手机：这几样只跟着画质档、氛围和高度慢慢变，隔一帧核对一次，时间攒着一起给
	_slow_t += dt
	var f := Engine.get_process_frames()
	var turn := not mobile or _pf182_base or (f & 1) == 0
	if turn:
		_sun_bias()
	# 平时每十帧才比一次（见 _cel_env 开头），不到那一帧不用进去
	if f % 10 == 0 or _cel_tune_values.is_empty() or _pf98_base or _baseline_cel:
		_cel_env()
	if turn:
		CityLite.air(env)      # PF-182：弱显卡档自己算环境光和雾，房间边界也会改雾，所以一直核对
		_cel_lines()
		_tick_exit(_slow_t)
		_slow_t = 0.0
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


var _slow_t := 0.0


func _tick_flare(dt: float) -> void:
	# 手机：光晕灭着的时候隔一帧看一眼太阳进没进画面，亮着时照旧每帧
	if mobile and not _pf182_base and (Engine.get_process_frames() & 1) == 0 and _flare_k == 0.0 and _flare != null \
			and not _flare.visible and not _baseline_flare and not Beat.slow():
		return
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or _flare == null:
		return
	var sdir: Vector3      # 指向太阳
	if _mood != null:
		sdir = _mood.get("sky_sun")      # 天上画的太阳：主光黄昏压得没那么低、夜里归月亮用（12-16）
	else:
		sdir = sun.global_transform.basis.z.normalized()
	var vis := 0.0
	var fl := _flare as _Flare
	var cxf := c3.global_transform
	var eye := cxf.origin
	# 夹角余弦过了 0.2，一百米外那点必在镜头前面，不用再问 is_position_behind
	if (-cxf.basis.z).dot(sdir) > 0.2:
		var sp := c3.unproject_position(eye + sdir * 1000.0)
		var vr := get_viewport().get_visible_rect().size
		fl.sun_px = sp
		var inside := clampf(1.0 - maxf(absf(sp.x / vr.x - 0.5), absf(sp.y / vr.y - 0.5)) * 2.0 + 0.15, 0.0, 1.0)
		var now := Time.get_ticks_usec()
		if Beat.slow():
			if inside > 0.0 or _pf182_base:
				_sun_step(eye, sdir)
			else:
				# 太阳在屏幕外（平视时多半如此），挡没挡住都没有光晕，这条光路不用走。
				# 转回来时先当被挡住，走完一趟（十来帧）再亮，不会隔着楼闪一下
				_ray_n = -1
				_flare_occluded = true
		elif _baseline_flare or (inside > 0.0 and now >= _flare_next_usec):      # 太阳在屏幕外时挡没挡住都没有光晕
			_flare_next_usec = now + 100_000
			_flare_occluded = _sun_occluded(eye, sdir)
		vis = 0.0 if _flare_occluded else inside
	if vis == 0.0 and _flare_k == 0.0 and not _baseline_flare and not _flare.visible:
		return      # 早就灭透、藏好了，下面几样写进去也还是原来的值
	_flare_k = move_toward(_flare_k, vis, dt * 3.0)
	fl.k = _flare_k
	if not _baseline_flare:
		_flare.visible = _flare_k > 0.01      # PK-01（origin/develop）：看不见时整个控件不画
	if _baseline_flare:
		_flare.queue_redraw()
	elif _flare.visible:
		# 镜头没动时太阳也在原处，九块控件不用重摆
		var put: Array = [fl.sun_px, _flare_k, fl.size]
		if put != _flare_put:
			_flare_put = put
			fl.place()


## PF-182：弱显卡手机上把同一条光路分到十来帧走完，每帧三个点，省得每十分之一秒顿一下。
## 只问楼、地形和海岸，高架、瓦砾和打穿的洞不算，光晕早一点晚一点露出来看不出差别。
var _ray_at := Vector3.ZERO
var _ray_dir := Vector3.UP
var _ray_n := -1


func _sun_step(from: Vector3, dir: Vector3) -> void:
	for i in 3:
		var hit := false
		if _ray_n >= 0 and _ray_n < 40 and _ray_at.y <= 260.0:
			hit = world.sight_solid(_ray_at)
			if not hit:
				_ray_n += 1
				_ray_at += _ray_dir * 15.0
				continue
		# 走完一趟（撞上了或走出楼顶高度），记下结果，从当前镜头重新出发
		if _ray_n >= 0:
			_flare_occluded = hit
		_ray_n = 0
		_ray_dir = dir
		_ray_at = from + dir * 15.0
		return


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


# ---------- PF-182：落脚点的备忘 ----------
## 同一个落点一帧里要问好几遍：物理步（慢机一帧两三步，步间人不动）问脚下和抹坡，_constrain 再问头顶、脚下、抹坡，
## 走起来时下一帧又从上一帧的落点问起。每问一遍都要把地形、楼、高架、海岸、街区、扩城几张表翻一遍。
## 这里只在「坐标一个比特都没变、世界版本也没变」时交还上次算出来的那个数，和现算的完全相同，不影响联机上报。
## 版本借镜头遮挡用的 occl_rev（city_view 里有覆盖）：楼、瓦砾、截断高一变就换版本；列车正开过、楼被打坏过的那几列、
## 本机撞墙的临时洞还没确认时给 -1，一律现算。海岸 / 街区 / 扩城的数据是建场途中挂上的，换了也作废。
static var _pf182_base: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
# 脚下记三处：走起来时物理步先问新落点（一帧可能两步），_clip 再问上一帧的落点，然后又问回新落点，只记一处会来回顶掉
var _own_rev := PackedInt64Array([-1, -1, -1])
var _own_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _own_air := PackedByteArray([0, 0, 0])
var _own_h := PackedFloat64Array([0.0, 0.0, 0.0])
var _own_i := 0
var _walk_rev := -1
var _walk_at := Vector3.ZERO      # (x, 脚下高度, z)
var _walk_he := 0.0
var _cap_rev := PackedInt64Array([-1, -1])      # 头顶记两处：这一帧的落点和上一帧的落点
var _cap_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _cap_h := PackedFloat64Array([0.0, 0.0])
var _memo_from: Array = []


## 从 a 走到 b 这一片（连同抹坡要看的一圈）现在的版本；-1 = 不许用备忘
func _memo_rev(a: Vector3, b: Vector3) -> int:
	if _pf182_base or not _load_ready:
		return -1
	# 单机的游乐园小岛放人以后才接进海岸数据，也要看一眼
	var fair: RefCounted = coast.fair if coast != null else null
	if _memo_from.is_empty() or _memo_from[0] != world.coast or _memo_from[1] != world.machi or _memo_from[2] != world.up_sites or _memo_from[3] != fair:
		_memo_from = [world.coast, world.machi, world.up_sites, fair]
		_own_rev.fill(-1)
		_walk_rev = -1
		_cap_rev.fill(-1)
	const PAD := RAMP_MAX + 0.1
	return occl_rev(Vector3(minf(a.x, b.x) - PAD, 0.0, minf(a.z, b.z) - PAD), Vector3(maxf(a.x, b.x) + PAD, 0.0, maxf(a.z, b.z) + PAD))


## = _fl_own(p)；air = 这会儿不是走着也不是俯冲。走着时和 _fl(p.x, p.z, p.y) 是同一个式子
func _own_memo(p: Vector3, air: bool, rev: int) -> float:
	if rev < 0:
		return _fl_own(p) if air else _fl(p.x, p.z, p.y)
	for i in 3:
		if _own_rev[i] == rev and _own_at[i] == p and (_own_air[i] == 1) == air:
			return _own_h[i]
	var h := _fl_own(p) if air else _fl(p.x, p.z, p.y)
	_own_i = (_own_i + 1) % 3
	_own_rev[_own_i] = rev
	_own_at[_own_i] = p
	_own_air[_own_i] = 1 if air else 0
	_own_h[_own_i] = h
	return h


func _walk_memo(x: float, z: float, h0: float, rev: int) -> float:
	var at := Vector3(x, h0, z)
	if rev >= 0 and rev == _walk_rev and at == _walk_at:
		return _walk_he
	_walk_he = _walk_h(x, z, h0)
	_walk_rev = rev
	_walk_at = at
	return _walk_he


func _cap_memo(p: Vector3, rev: int) -> float:
	if rev >= 0:
		for i in 2:
			if _cap_rev[i] == rev and _cap_at[i] == p:
				return _cap_h[i]
	var v := y_cap(p)
	_cap_rev[1] = _cap_rev[0]
	_cap_at[1] = _cap_at[0]
	_cap_h[1] = _cap_h[0]
	_cap_rev[0] = rev
	_cap_at[0] = p
	_cap_h[0] = v
	return v


## 同 ex_level._constrain：头顶夹住、撞墙沿墙滑、地上走贴缓坡、夹进边界
func _constrain(dt: float) -> void:
	var p := player.global_position
	var was := p
	if _last.x == INF:
		_last = p
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var mv := Vector2(p.x - _last.x, p.z - _last.z)
	if not _is_warp(mv, dt):
		var rev := _memo_rev(p, _last)
		# 静止时两个坐标相同，只读一次当前楼体，破坏或移动仍在本帧参与判定。
		var cap_pos: Vector3 = Vector3(p.x, minf(p.y, _last.y), p.z)
		var cap: float = _cap_memo(cap_pos, rev)
		if _pf98b_base or cap_pos != _last:
			cap = minf(cap, _cap_memo(_last, rev) + 6.0)
		if p.y > cap:
			p.y = cap
			if player.velocity.y > 0.0:
				player.velocity.y = 0.0
			ceil_bumps += 1 if _last.y < cap - 0.01 else 0
		if mv.length() > 0.0005:
			var np := _clip(Vector2(_last.x, _last.z), Vector2(p.x, p.z), minf(p.y, maxf(_last.y, p.y - 0.5)), air, rev)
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
			var h := _own_memo(p, false, rev)
			if h - p.y <= STEP_UP:
				var he := _walk_memo(p.x, p.z, h, rev)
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
		# 没挪动就不写：写一次整个人连骨骼、兵器都要重算一遍世界变换
		var to := Vector3(clampf(p.x, -lim, lim), p.y, clampf(p.z, -lim, lim))
		if to != was or _pf182_base:
			player.global_position = to
			_last = player.global_position
		else:
			_last = was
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


func _clip(from: Vector2, to: Vector2, y: float, air: bool, rev := -1) -> Vector2:
	var d := to - from
	if d.length() < 0.0005:
		return to
	# 起点就是上一帧的落点，平地和上坡时脚下高度那会儿问过（_own_memo），式子和 _wall_at 的地面那支一样。
	# y 是双精度，坐标只存单精度：装进去会变的（极少）不走备忘，免得和现算的差一个尾数
	var foot := Vector3(from.x, y, from.y)
	var stuck: bool
	if rev >= 0 and not air and not _pf98b_base and foot.y == y:
		stuck = _own_memo(foot, false, rev) - y > STEP_UP
	else:
		stuck = _wall_at(from, y, air)
	if stuck:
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
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var rev := _memo_rev(p, p)
	var h := _own_memo(p, air, rev)
	_bump_t -= dt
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
			rev = _memo_rev(p, p)
			h = _own_memo(p, air, rev)
		var he := _walk_memo(p.x, p.z, h, rev)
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
	_last_phys = Vector2(p.x, p.z)      # 上面只可能改了 y
	var under := Vector3(p.x, h - 1.0, p.z)
	if _floor.global_position != under or _pf182_base:
		_floor.global_position = under


# ---------- 镜头 ----------

func _cam_floor(x: float, z: float) -> float:
	return data.height(x, z)


func _cam_occl(x: float, z: float) -> float:
	var h := data.height(x, z)
	return maxf(h, world.solid_h(x, z, player.global_position.y + 2.2))


## PF-182：镜头遮挡的两个加速入口，camera_rig.gd 按名字找。版本没变、镜头没动就用上一帧的结果；要重算时整条线一次走完，判定和逐点问 _cam_occl 相同
func occl_rev(from: Vector3, to: Vector3) -> int:
	return world.occl_rev(minf(from.x, to.x), minf(from.z, to.z), maxf(from.x, to.x), maxf(from.z, to.z))


func occl_march(start: Vector3, soff: Vector3, n: int, margin: float, from: Vector3, own: float, own_solid: bool) -> int:
	var below := player.global_position.y + 2.2
	var i := 1
	var end := start + soff
	var open: bool = world.sky_open(minf(start.x, end.x), minf(start.z, end.z), maxf(start.x, end.x), maxf(start.z, end.z))
	while i <= n:
		var q := start + soff * (float(i) / float(n))
		var last := i
		if open:
			# 这条线在同一个 4 米格里走到第几个点；一路都比格里最高的东西还高，就整格跳过
			var cx := floori(q.x * 0.25)
			var cz := floori(q.z * 0.25)
			var t := 1.0
			if soff.x > 0.0001:
				t = (float(cx + 1) * 4.0 - start.x) / soff.x
			elif soff.x < -0.0001:
				t = (float(cx) * 4.0 - start.x) / soff.x
			if soff.z > 0.0001:
				t = minf(t, (float(cz + 1) * 4.0 - start.z) / soff.z)
			elif soff.z < -0.0001:
				t = minf(t, (float(cz) * 4.0 - start.z) / soff.z)
			last = clampi(int(t * float(n) - 0.01), i, n)
			if minf(q.y, start.y + soff.y * (float(last) / float(n))) - margin >= world.sky_cap(Vector2i(cx, cz)):
				i = last + 1
				continue
		while true:
			var h := maxf(data.height(q.x, q.z), world.solid_h(q.x, q.z, below))
			if h > q.y - margin and not (own_solid and absf(h - own) < 0.01 and Vector2(q.x - from.x, q.z - from.z).length() < 2.0):
				return i
			i += 1
			if i > last:
				break
			q = start + soff * (float(i) / float(n))
	return 0


## 镜头只收地面和瓦砾时（cl_wall.gd 的 _cam_h）先问这句：线上最低的一头都高过经过的各个 4 米格里最高的地面，就肯定没挡。
## 拿不准一律 false，camera_rig.gd 照旧逐点问，所以结果不变
var _ground_top := {}


func occl_clear(a: Vector3, b: Vector3, margin: float) -> bool:
	var x0 := floori(minf(a.x, b.x) * 0.25)
	var z0 := floori(minf(a.z, b.z) * 0.25)
	var x1 := floori(maxf(a.x, b.x) * 0.25)
	var z1 := floori(maxf(a.z, b.z) * 0.25)
	if x0 < -237 or z0 < -237 or x1 > 236 or z1 > 236 or (x1 - x0 + 1) * (z1 - z0 + 1) > 20 or data.period > 0.0:
		return false
	var live := world._room_live
	if not live and not (world._rb_sparse and world._rb_pool.is_empty()):
		return false      # 单机有过瓦砾
	var low := minf(a.y, b.y) - margin
	for j in range(z0, z1 + 1):
		for i in range(x0, x1 + 1):
			var cell := Vector2i(i, j)
			var top: Variant = _ground_top.get(cell)
			if top == null:
				var peak := 0
				for v in range(j * 4 + data.half - 1, j * 4 + data.half + 5):
					for u in range(i * 4 + data.half - 1, i * 4 + data.half + 5):
						peak = maxi(peak, data.terr.decode_u16((v * data.n + u) * 2))
				top = float(peak - 5000) * 0.01 + 0.001
				if _ground_top.size() > 2048:
					_ground_top.clear()
				_ground_top[cell] = top
			if low < float(top) or (live and low < float(world._room_rubble.get(cell, -1000.0))):
				return false
	return true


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


## 联机回大厅没成（断线、被拒）：还能再飞一次出口
func resume_exit() -> void:
	_exit_sent = false
