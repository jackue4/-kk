extends Node3D
## 万仙斗法场（2026-12-03）：大世界乱斗关卡。入口 = 主城南口正前方的宇宙之门（brawl_entry.gd，第三轮起；原来是青龙擂外的黑洞）。
## 用户：「基于抽卡的场景的背景，地面可以是纯平面，不要水，做一个大世界乱斗场景，场景入口放在斗法台，用一个黑洞示意，玩家穿越黑洞来到斗法台
##        给我做一个大世界战斗的关卡，玩家进去后，可以自由格斗，场景中有30-40个真人级别的ai，所有ai都有不同的传承技能，等级段位也不同，
##        有在空战作战的，有在地上作战的，所有ai都在战斗，有独立作战，有群体战斗的，模拟一个大乱斗的场景 …… 让玩家进入游戏能被当前的场面震撼住
##        关卡里面所有的ai战斗演出都要流畅，丝滑，整个场景要抗的住百人同屏，场景中除了真人ai互相斗法外，还需要有随机出现的大批量野生生物，
##        模拟大世界杀怪升级，合理利用对象池等技术，保证场景丝滑，性能稳定」
## 组成：
##   · 天穹 = 启灵星界的 draw_sky（跟着镜头走的大球）；地面 = 一整片纯平的夜蓝石（shaders/brawl_ground：石板 + 场心法阵），远处用深度雾融进地平线
##   · brawl_director.gd：30~40 个 AI 修士（每个一枚传承、境界各不相同；空中 / 地上；单挑 / 群战 / 猎妖），招式是真人实录回放（brawl_clips.res）
##   · brawl_mobs.gd：野兽对象池（成群游荡、谁打死给谁修为）
##   · 主角倒下 = 3 秒后原地再起（不送回主城，乱斗不停）
## 2026-12-03 第三轮（用户：「进入斗法场的时候好卡，避免卡顿，可以不要用传送加载那套机制 …… 斗法场的出口放在天上，出口不要展示黑洞，
##   我希望能通过出口看到大厅的场景」）：
##   · 不再走「空间跳跃 + 黑场载入」：主角在主城里的时候，main.brawl_prebuild 就把这一关在后台一帧一点地建好（dormant：藏着、停着处理、
##     不进物理、修士 / 野兽不在任何组里、环境不挂），进场 = activate() 一帧切过去，回城 = deactivate() 再藏回去（下次进来接着打）
##   · 出口 = 出生点身后天上的一扇圆窗（brawl_exit.gd，透视门：窗里是主城的实时画面），飞进去整体搬回主城
## 接 main.gd 的关卡契约：exit_requested / spawn_point / spawn_yaw / prewarm / stats_text / raid（null）；
## 另外 main 认三个可选钩子：sky_arrive_h（到达的高度）、player_died（倒下由关卡自己处理）、on_player_kill（这里自己用）。
## 这一关的「心得」只在这一局里记（不写存档、不动成长曲线）。

signal exit_requested
signal exit_through(xf: Transform3D, dy: float)      # 飞进天窗：main.brawl_swap_out 按这个变换把主角 / 镜头搬回主城

const Director := preload("res://scripts/brawl/brawl_director.gd")
const Mobs := preload("res://scripts/brawl/brawl_mobs.gd")
const ExitWin := preload("res://scripts/brawl/brawl_exit.gd")
const InsightFx := preload("res://scripts/insight_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Look := preload("res://scripts/look.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const NoteFeed := preload("res://scripts/vivid/notify_feed.gd")      # 2026-12-09 右上角「击败」队列（和大世界同一个）
const VK := preload("res://scripts/vivid/vk.gd")      # 2026-12-08 晴空漫画风界面（_tasks/vivid/STYLE.md）
const SH_SKY := preload("res://shaders/draw_sky.gdshader")
const SH_GROUND := preload("res://shaders/brawl_ground.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const STAR_PATH := "res://assets/inherit/draw3d/stars.png"

const SPAWN := Vector3(0.0, 0.05, 62.0)
const BOUND := 330.0
const HOR := Color(0.58, 0.69, 1.0)      # SCN-12：灰紫的地平线换成清透的夜蓝（雾和天共用这一个色）
const HOR_NIGHT := Color(0.13, 0.14, 0.3)
const NIGHT := 0.42              # 天色比启灵的待机暗一些（修士的光才跳得出来），比演出时亮
const N_FIGHTERS := 36
const N_FIGHTERS_MOBILE := 30
const N_MOBS := 64
const N_MOBS_MOBILE := 40

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null            # 没有搜打撤管理器（main 看它是不是 null）
var director: Director
var mobs: Mobs
var insight: Node
var env: Environment
var moon: DirectionalLight3D
var worst_frame_ms := 0.0
var kills_fighter := 0
var kills_mob := 0
var insight_total := 0.0
var insight_shown := 0.0
var deaths := 0

var hub: Node = null             # 主城（hub_hall.gd）：天窗里的画面就是它的副本
var dormant := true              # 藏着（后台建 / 回了主城）
var built := false               # 修士 / 野兽 / 天窗都建好了
var hold := false                # 后台建的时候先停一停（主角离开了主城：别和别的关卡的载入抢）
var rush := false                # 进门了还没建完：赶工（不再 hold）
var exit_win: Node3D             # 天上的出口（brawl_exit.gd）
const EXIT_C := Vector3(0.0, 42.0, 104.0)      # 天窗中心：出生点身后（南）四十多米、离地四十来米，窗面朝场心（北）
const EXIT_D := 24.0                           # 天窗面片边长（米；窗洞直径约 0.78 倍）
const EXIT_HUB := Vector3(0.0, 27.0, 100.0)    # 从天窗出来落在主城哪（窗心对上这一点）：南口外的上空，面朝主城（北）

var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _ground_mat: ShaderMaterial
var _floor: StaticBody3D
var _we: WorldEnvironment
var _warmed := false
var _prev_p := Vector3.ZERO
var _exit_cd := 0.0
var _t := 0.0
var _old_far := 4000.0
var _old_dof := Vector2(260.0, 500.0)
var _old_dof_on := true
var _old_dof_amt := 0.1
var _dof: CameraAttributesPractical = null
var dof_on := true               # 自检对照开关
var _reviving := false
var _ui: CanvasLayer
var _title: Label
var _sub: Label
var _mine: Label
var _feed: VBoxContainer
var _toast: Label
var _note: Control          # 右上角提示队列：主角击败修士 / 妖兽（notify_feed.gd）
var _toast_t := 0.0
var _ui_t := 0.0
var _tick: Node
## 斗法场自己的特效根（进场时 Vfx.root 换成它、回城换回主城那个）：特效跟着这一关一起藏起来 / 停下，
## 不会像以前那样挂在主城和斗法场共用的 Vfx.root 下、回城后在主城里接着放（12-03 用户：「场景中会有特效残留」）
var _fx_root: Node3D
var _hub_fx: Node3D
# 只记录本次休眠主动停下的对象。原来已停、后来新建或移到别处的对撞器都不能在重入时打开。
var _idle_clash: Node


class _Tick extends Node:
	var cb: Callable
	func _process(dt: float) -> void:
		if cb.is_valid():
			cb.call(dt)


## 场景范围（back_blur.gd 每帧问）：主角活动的圆（BOUND）以内都清楚，外面的平地 / 地平线才虚化
func scene_bounds() -> Array:
	return [Vector3.ZERO, BOUND, 260.0]


func spawn_point() -> Vector3:
	return SPAWN


func spawn_yaw() -> float:
	return 0.0


## 空间跳跃到了：放在出生点上空这么高（不像大图那样从 170 米高处看地貌：这里一睁眼就该在乱战的高度上）
func sky_arrive_h() -> float:
	return 26.0


func _ready() -> void:
	# 一建好就是藏着的：不画、不处理、不进物理（StaticBody 跟着停掉就从物理里撤了），界面层也藏起来；environment 不挂
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	_build_env()
	_build_sky()
	_build_ground()
	_fx_root = Node3D.new()
	_fx_root.name = "BrawlVfx"
	add_child(_fx_root)
	# 野兽 / 修士
	mobs = Mobs.new()
	mobs.name = "Mobs"
	mobs.set("level", self)
	mobs.set("player", player)
	mobs.set("mobile", mobile)
	add_child(mobs)
	director = Director.new()
	director.name = "Director"
	director.set("level", self)
	director.set("player", player)
	director.set("cam", cam)
	director.set("mobs", mobs)
	director.set("mobile", mobile)
	add_child(director)
	mobs.set("director", director)
	director.connect("feed", _on_feed)
	# 修士 / 野兽在 prewarm 里分帧建（这时主角还在空间隧道里，隧道画面不卡）
	# 心得光点（和大世界同一套：怪倒下冒光、飞到身上、头顶飘「心得 +N」）
	insight = InsightFx.new()
	insight.name = "Insight"
	insight.set("mgr", self)
	insight.set("player", player)
	insight.set("mobile", mobile)
	add_child(insight)
	_build_ui()
	_ui.visible = false
	# 天穹跟着镜头：要在镜头（process_priority 20）挪完之后
	_tick = _Tick.new()
	(_tick as _Tick).cb = _late
	_tick.process_priority = 30
	add_child(_tick)


func _exit_tree() -> void:
	if not dormant:
		_restore_cam()
		_swap_fx_root(false)
	if insight != null and is_instance_valid(insight):
		insight.call("clear")
	if _we != null and is_instance_valid(_we) and _we.get_parent() == null:
		_we.free()


# ====================================================================
# 后台建场 / 进场 / 回城（2026-12-03 第三轮：不再黑场载入）
# ====================================================================

## 后台建（main.brawl_prebuild 起；主角还在主城里逛）：分帧建修士、野兽池，最后建天窗。budget_us = 每帧最多花多久
## 进门时还没建完：main 把 budget 调大（这时画面盖着进门的光幕）
func build(budget_us: int) -> void:
	if built:
		return
	var t0 := Time.get_ticks_msec()
	set_budget(budget_us)
	await _preload_scripts()
	await director.setup(N_FIGHTERS_MOBILE if mobile else N_FIGHTERS)
	await mobs.setup(N_MOBS_MOBILE if mobile else N_MOBS)
	if dormant:
		_stash_groups(true)
	await get_tree().process_frame
	var te := Time.get_ticks_usec()
	_build_exit()
	var te_ms := float(Time.get_ticks_usec() - te) / 1000.0
	built = true
	print("[brawl] 后台建场 %.1f 秒：修士 %d 个 %.0f ms · 野兽池 %.0f ms（分帧，每帧 ≤ %.1f ms；实际最长一片 修士 %.1f / 野兽 %.1f ms）· 天窗 %.1f ms" % [
			float(Time.get_ticks_msec() - t0) / 1000.0, director.fighters.size(), director.build_ms, mobs.build_ms, float(budget_us) / 1000.0,
			float(director.slice_max_us) / 1000.0, float(mobs.slice_max_us) / 1000.0, te_ms])


## 传承 / 英雄的技能脚本、外形脚本先在后台线程载好（攥在 _keep 里不让缓存丢）：
## 不载的话斗法场第一次进去、AI 第一次放某个传承的招时才 load()，一次一百多毫秒的卡顿（12-03 实测）
var _keep: Array = []
func _preload_scripts() -> void:
	var t0 := Time.get_ticks_msec()
	var InhDefs: GDScript = load("res://scripts/inherit/inherit_defs.gd")
	var paths: Array = []
	for k: Array in HeroFx.KITS:
		paths.append(str(k[2]))
	for e: Dictionary in InhDefs.get("ROSTER"):
		var id := str(e["id"])
		var dp := str(e.get("def", ""))
		if dp != "":
			paths.append(dp)
		for kind: String in ["def", "kit", "poses", "look", "walk"]:
			paths.append(str(InhDefs.call("conv_path", id, kind)))
	await _thread_load(paths)
	# 第二轮：def 里写的外形脚本（def 已经载好，get_def 不再卡）
	var more: Array = []
	for e: Dictionary in InhDefs.get("ROSTER"):
		var d: Dictionary = InhDefs.call("get_def", str(e["id"]))
		for key: String in ["look", "kit", "poses", "walk"]:
			var v: Variant = d.get(key)
			if v is String and str(v).begins_with("res://"):
				more.append(str(v))
	await _thread_load(more)
	print("[brawl] 预载技能脚本 %d 个 %.0f ms" % [_keep.size(), float(Time.get_ticks_msec() - t0)])


func _thread_load(paths: Array) -> void:
	var req: Array = []
	for p: String in paths:
		if p in req or not ResourceLoader.exists(p):
			continue
		if ResourceLoader.has_cached(p):
			_keep.append(load(p))
			continue
		if ResourceLoader.load_threaded_request(p, "", true) == OK:
			req.append(p)
	while not req.is_empty():
		await get_tree().process_frame
		var left: Array = []
		for p: String in req:
			var st := ResourceLoader.load_threaded_get_status(p)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				left.append(p)
			elif st == ResourceLoader.THREAD_LOAD_LOADED:
				_keep.append(ResourceLoader.load_threaded_get(p))
		req = left


func set_budget(budget_us: int) -> void:
	director.slice_us = budget_us
	mobs.slice_us = budget_us


## 出口天窗：窗里摆主城的副本（共享网格 / 材质），门对门的变换 = 窗心 → 主城南口外上空
func _build_exit() -> void:
	if hub == null or not is_instance_valid(hub) or exit_win != null:
		return
	var root: Node3D = hub.get("_root")
	var hwe: WorldEnvironment = hub.get("_env")
	var hsun: DirectionalLight3D = hub.get("_sun")
	if root == null or hwe == null:
		return
	var w: Node3D = ExitWin.new()
	w.name = "ExitWindow"
	# 窗面朝北（+Z 是看窗的那一面 = 世界 -Z）；原点 = 窗面片底边中点
	var b := Basis(Vector3.UP, PI)
	w.set("frame", Transform3D(b, EXIT_C - Vector3(0.0, EXIT_D * 0.5, 0.0)))
	# 主城那头不转：斗法场里是往南飞进窗，出来在主城南口外上空、掉头朝北 —— 窗里看到的、回来第一眼看到的都是主城（窗口朝南就只有云海）
	var eh: Vector3 = hub.call("brawl_exit_at") if hub.has_method("brawl_exit_at") else EXIT_HUB      # 2026-12-11 学院大厅自己说出来落哪
	w.set("dest", Transform3D(Basis(), eh - Vector3(0.0, EXIT_D * 0.5, 0.0)))
	w.set("width", EXIT_D)
	w.set("height", EXIT_D)
	w.set("scale_k", 0.42 if mobile else 0.55)
	w.set("max_dist", 420.0)
	w.set("font", font)
	w.set("col_a", Color(1.0, 0.66, 0.86))
	w.set("col_b", Color(1.0, 0.88, 0.6))
	var se := hsun.light_energy / 0.11 if hsun != null and RenderingServer.get_current_rendering_method() == "gl_compatibility" else (hsun.light_energy if hsun != null else 1.0)
	w.set("sun_energy", se)
	add_child(w)
	# 退出天窗同样会复制整座学院，低内存档改用静态门面，圆形穿越判断仍由天窗自己处理。
	var static_gate := ExitWin.pf84_static()
	if static_gate:
		w.call("build_static")
	else:
		w.call("build", [root], hwe.environment, hsun, null)
	w.call("dress")
	if static_gate:
		# 圆窗换过着色器，明确禁用实时画面，避免错误显示占位噪声。
		(w.get("_mat") as ShaderMaterial).set_shader_parameter("live", 0.0)
	exit_win = w


## 进场（main.brawl_swap_in）：挂上环境、亮出来、开处理，镜头 / 主角的关卡设置照原来 _ready 那样改
func activate() -> void:
	if not dormant:
		return
	dormant = false
	if _we.get_parent() == null:
		add_child(_we)
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	_ui.visible = true
	_stash_groups(false)
	_swap_fx_root(true)
	# 交还斗法场专用根后，恢复同一实例的帧回调，不改全局暂停时的处理模式。
	if is_instance_valid(_idle_clash) and _idle_clash.get_parent() == _fx_root:
		_idle_clash.set_process(true)
	_idle_clash = null
	_old_far = cam.cam.far
	cam.cam.far = 900.0 if mobile else 1300.0
	var attr := cam.cam.attributes as CameraAttributesPractical
	if attr != null:
		_old_dof = Vector2(attr.dof_blur_far_distance, attr.dof_blur_far_transition)
		_old_dof_on = attr.dof_blur_far_enabled
		_old_dof_amt = attr.dof_blur_amount
		# 2026-12-03 第二轮（用户：「整个场景远处可以虚化一点，让场景更有氛围，聚焦眼前的战斗」）：
		# 景深跟着镜头到主角的距离走（_late 里每帧对焦），只糊最外圈的远景；
		# 网页 / 手机那套渲染器（兼容）没有景深，靠深度雾做「远处虚化」
		attr.dof_blur_far_enabled = not mobile
		attr.dof_blur_amount = 0.06
		_dof = attr
	cam.floor_fn = _cam_floor
	cam.occl_fn = Callable()
	player.bound = BOUND
	player.ground_ref = 0.0
	_prev_p = player.global_position
	_exit_cd = 1.0
	if exit_win != null:
		exit_win.set("on", true)
		if not _warmed:
			exit_win.call("prime", 3)
	_t = maxf(_t, 0.0)
	worst_frame_ms = 0.0


## 进场头几帧（这时画面还盖着进门的光幕）：等几帧让这边第一次画到的东西在幕后画出来再褪幕。
## 原来这里（和老的 prewarm）调 HeroFx.warm 把各英雄 / 传承技能的材质全摆一遍，实测一帧卡 9 秒——大头是读全部技能脚本；
## 现在脚本在后台建场时已经由线程载好（_preload_scripts），这里只剩摆材质、等着色器编完，盖在光幕底下做（只第一次进场）
## 电脑版（Forward+）第一次画到新材质不会整帧卡住，不预热；网页 / 手机那套兼容渲染器第一次编着色器一下一百多毫秒，
## 不预热的话到场头一秒连着卡几下（12-03 实测 130~140 ms × 8 帧），预热盖在光幕底下约 2 秒，到场后最长 69 ms
func warm_frames() -> void:
	if _warmed or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_warmed = true
		for i in 3:
			await get_tree().process_frame
		return
	_warmed = true
	var t0 := Time.get_ticks_usec()
	var holder := Node3D.new()
	add_child(holder)
	var c3 := cam.cam
	var fwd := -c3.global_basis.z
	var at := c3.global_position + fwd * 6.0
	var right := c3.global_basis.x
	# 分批摆（HeroFx.warm 的同一套，拆成一枚技能脚本一批、每批画一帧）：网页冷缓存时一共要编几十秒，光幕上给个进度
	var gold := Color(1.0, 0.74, 0.28)
	var base: Array = [
		[HeroFx.fist_mesh(), HeroFx.block_mat(gold, 0.8), true],
		[HeroFx.cube_mesh(), HeroFx.block_mat(gold, 0.6, true), false],
		[HeroFx.cube_mesh(), HeroFx.block_mat(Color(0.6, 0.85, 1.0), 1.0), true],
	]
	for i in base.size():
		var mi := MeshInstance3D.new()
		mi.mesh = base[i][0]
		var bm: StandardMaterial3D = base[i][1]
		if bool(base[i][2]):
			bm.next_pass = HeroFx.outline_mat(Color(0.4, 0.25, 0.1), 0.8)
		mi.material_override = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.3), at + right * (float(i) - 1.0) * 0.6)
	var qn: Array = (load("res://scripts/qi_fx.gd") as GDScript).call("warm_nodes")
	for qi in qn.size():
		var qm: Node3D = qn[qi]
		holder.add_child(qm)
		qm.global_position = at + right * (float(qi) - 0.5) * 0.5 - Vector3.UP * 0.4
		qm.scale = Vector3.ONE * 0.2
	var kits: Array = HeroFx._all_kits()
	var t_place := 0
	for ki in kits.size():
		_warm_note(ki, kits.size())
		await get_tree().process_frame
		var tp := Time.get_ticks_usec()
		var path := str(kits[ki][2])
		if not ResourceLoader.exists(path):
			continue
		var ks: GDScript = load(path)
		if ks == null:
			continue
		if ks.has_method("warm"):
			ks.call("warm", holder, at, right)
		if ks.has_method("warm_nodes"):
			var ns: Variant = ks.call("warm_nodes")
			if ns is Array:
				var wi := 0
				for n: Variant in ns:
					if n is Node3D:
						if (n as Node3D).get_parent() == null:
							holder.add_child(n)
						(n as Node3D).global_position = at + right * (float(wi % 8) - 3.5) * 0.5 + Vector3.UP * (0.6 + 0.4 * float(wi / 8))
						(n as Node3D).scale = Vector3.ONE * 0.25
						wi += 1
		t_place += Time.get_ticks_usec() - tp
	_warm_note(kits.size(), kits.size())
	for i in 4:
		await get_tree().process_frame
	holder.queue_free()
	if veil_text != null and is_instance_valid(veil_text):
		veil_text.text = ""
	print("[brawl] 预热特效材质 %d 批：摆 %.0f ms · 连同画出来 %.0f ms" % [kits.size(), float(t_place) / 1000.0, float(Time.get_ticks_usec() - t0) / 1000.0])


var veil_text: Label = null       # 进门光幕上的那行字（main.brawl_swap_in 交过来）：预热时写进度

func _warm_note(i: int, n: int) -> void:
	if veil_text != null and is_instance_valid(veil_text):
		veil_text.text = "万仙斗法场 · 凝神入场  %d / %d" % [i, n]


## 回主城（main.brawl_swap_out）：藏回去，镜头 / 主角的设置还原；修士 / 野兽原样停住，下次进来接着打
func deactivate() -> void:
	if dormant:
		return
	dormant = true
	_restore_cam()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	_ui.visible = false
	if _we.get_parent() == self:
		remove_child(_we)
	_stash_groups(true)
	_swap_fx_root(false)
	# AI 查询来弹也会创建常开的 FjClash。新法术已改向大厅登记，只有旧根两表全空、
	# 本帧特效计数也无需清零时，才能省掉休眠期间的空回调。留有飞行物或驻阵时沿用原处理。
	var clash := _fx_root.get_node_or_null(^"FjClash")
	if clash != null and clash.is_processing() and is_instance_valid(_hub_fx) and Vfx.root == _hub_fx \
			and (_hub_fx != _fx_root) and (clash.get("_list") as Array).is_empty() \
			and (clash.get("_fields") as Array).is_empty() and clash.get("_fx_n") == 0:
		clash.set_process(false)
		_idle_clash = clash
	# 正在拼招的：对波光核挂在 Vfx.root 下（不跟这一关藏起来），回城前收掉，别在主城半空留一团光
	for f: Node in director.fighters:
		if is_instance_valid(f):
			f.call("_cl_drop_fx", false)
	if exit_win != null:
		exit_win.set("on", false)
	if insight != null and is_instance_valid(insight):
		insight.call("clear")


## on = 进场：Vfx.root 换成斗法场自己的；主城那个上面缓存的网格 / 材质（meta）照抄过来，免得再建一遍
func _swap_fx_root(on: bool) -> void:
	if on:
		if Vfx.root == _fx_root:
			return
		_hub_fx = Vfx.root
		if _hub_fx != null and is_instance_valid(_hub_fx):
			for k: StringName in _hub_fx.get_meta_list():
				var v: Variant = _hub_fx.get_meta(k)
				if v is Resource and not _fx_root.has_meta(k):
					_fx_root.set_meta(k, v)
		Vfx.root = _fx_root
	elif Vfx.root == _fx_root and _hub_fx != null and is_instance_valid(_hub_fx):
		Vfx.root = _hub_fx


func _restore_cam() -> void:
	cam.floor_fn = Callable()
	cam.occl_fn = Callable()
	cam.cam.far = _old_far
	var attr := cam.cam.attributes as CameraAttributesPractical
	if attr != null:
		attr.dof_blur_far_enabled = _old_dof_on
		attr.dof_blur_far_distance = _old_dof.x
		attr.dof_blur_far_transition = _old_dof.y
		attr.dof_blur_amount = _old_dof_amt
	player.ground_ref = 0.0
	player.bound = Player.BOUND


## 藏着的时候修士 / 野兽不能在任何组里：主角的拳脚 / 技能 / 飞剑、传承的画面都按组找目标，主城里会锁到看不见的人。
## on = 收起来（记在 meta 里），off = 放回去
func _stash_groups(on: bool) -> void:
	for holder: Node in [director, mobs]:
		if holder == null:
			continue
		for n: Node in holder.get_children():
			stash_node(n, on)


static func stash_node(n: Node, on: bool) -> void:
	if on:
		var gs: Array = n.get_meta("bgrp", [])
		for g: StringName in n.get_groups():
			var s := String(g)
			if s.begins_with("_"):
				continue
			if not gs.has(s):
				gs.append(s)
			n.remove_from_group(g)
		if not gs.is_empty():
			n.set_meta("bgrp", gs)
	elif n.has_meta("bgrp"):
		for s: String in n.get_meta("bgrp"):
			n.add_to_group(s)
		n.remove_meta("bgrp")


# ====================================================================
# 场景
# ====================================================================

func _hor() -> Color:
	return HOR.lerp(HOR_NIGHT, NIGHT)


func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.98)
	env.ambient_light_energy = 0.62
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 3.0
	env.glow_enabled = not mobile
	env.glow_intensity = 0.5
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_luminance_cap = 3.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# 深度雾：近处的修士不蒙雾，百米开外慢慢融进地平线（雾色 = 星界的地平线色，地面在天地相接处看不出边）
	env.fog_enabled = true
	env.fog_sun_scatter = .001 if OS.has_feature("web") else 0.0      # 和大厅同一套着色器，见 ac_daynight.gd
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = _hor()
	env.fog_light_energy = 1.0
	env.fog_density = 1.0
	# 2026-12-03 第二轮：只让场景最外面的远景（一百多米外的地平线一带）融进雾里，场上打架的人不蒙雾；
	# 网页 / 手机没有景深，最外圈靠这层雾。第一版从 40~50 米就开始蒙（用户嫌虚化太严重）
	env.fog_depth_begin = 120.0 if mobile else 150.0
	env.fog_depth_end = 520.0 if mobile else 650.0
	env.fog_depth_curve = 1.4
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	Look.apply(env)
	we.environment = env
	_we = we          # 先不挂：同一个世界里只能有一套环境（主城那套还挂着），进场 activate() 时才挂上
	# 月光：斜着从左后方打过来（主角面朝场心时脸是亮的），带影子（只在桌面档、只照近处）
	moon = DirectionalLight3D.new()
	moon.basis = Basis.looking_at(Vector3(0.45, -0.62, -0.64).normalized(), Vector3.UP)
	moon.light_color = Color(0.8, 0.85, 1.0)
	moon.light_energy = 1.05
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	moon.shadow_enabled = not mobile and not compat
	moon.shadow_blur = 1.4
	moon.shadow_opacity = 0.8
	moon.shadow_bias = 0.06
	moon.shadow_normal_bias = 1.4
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 140.0      # 2026-12-03 第三轮：电脑档影子照远一点（原 70）
	moon.directional_shadow_fade_start = 0.75
	add_child(moon)
	# 场心那边一点暖的补光（法阵的光往上返）
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(-0.3, -0.35, 1.0).normalized(), Vector3.UP)
	fill.light_color = Color(0.72, 0.62, 1.0)
	fill.light_energy = 0.3
	add_child(fill)
	if mobile:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED


func _build_sky() -> void:
	var sm := SphereMesh.new()
	sm.radius = 860.0 if not mobile else 820.0
	sm.height = sm.radius * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky = MeshInstance3D.new()
	_sky.mesh = sm
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 4000.0
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SH_SKY
	_sky_mat.set_shader_parameter("star_tex", load(STAR_PATH))
	_sky_mat.set_shader_parameter("noise_tex", NOISE)
	# 银河斜着横过斗法场上空（从出生点看过去在场心偏右的天上）
	var ma := Vector3(-0.762, 0.105, -0.639).normalized()
	var mn := ma.cross(Vector3(0.452, 0.616, -0.645).normalized()).normalized()
	_sky_mat.set_shader_parameter("mw_n", mn)
	_sky_mat.set_shader_parameter("mw_a", ma)
	_sky_mat.set_shader_parameter("mw_b", mn.cross(ma).normalized())
	_sky_mat.set_shader_parameter("mw_k", 1.15)
	_sky_mat.set_shader_parameter("neb_dir", Vector3(0.72, 0.42, -0.55).normalized())
	var hc := _hor()
	_sky_mat.set_shader_parameter("hor_col", Vector3(hc.r, hc.g, hc.b))
	_sky_mat.set_shader_parameter("night", NIGHT)
	_sky.material_override = _sky_mat
	add_child(_sky)


func _build_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400.0, 2400.0)
	var gi := MeshInstance3D.new()
	gi.name = "Ground"
	gi.mesh = pm
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = SH_GROUND
	_ground_mat.set_shader_parameter("noise_tex", NOISE)
	gi.material_override = _ground_mat
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)
	_floor = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	_floor.add_child(cs)
	add_child(_floor)


func _cam_floor(_x: float, _z: float) -> float:
	return 0.0


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	_t += dt
	_check_exit(dt)
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0) if _t > 3.0 else 0.0
	_sky_mat.set_shader_parameter("t", _t)
	_ground_mat.set_shader_parameter("t", _t)
	_place_note()
	_toast_t -= dt
	_toast.modulate.a = clampf(_toast_t / 0.4, 0.0, 1.0)
	_ui_t -= dt
	if _ui_t <= 0.0:
		_ui_t = 0.5
		_refresh_ui()
	for c: Node in _feed.get_children():
		var lb := c as Label
		var life := float(lb.get_meta("t", 0.0)) - dt
		lb.set_meta("t", life)
		lb.modulate.a = clampf(life / 0.6, 0.0, 1.0)
		if life <= 0.0:
			lb.queue_free()


## 每帧：主角从天窗正面飞过窗洞 → 交给 main 整体搬回主城（窗里画的就是那边，接得上）
func _check_exit(dt: float) -> void:
	_exit_cd -= dt
	var pp := player.global_position
	_lift_ceiling(pp)
	if exit_win != null and _exit_cd <= 0.0 and not player.dead and pp.distance_to(_prev_p) < 12.0 and bool(exit_win.call("crossed", _prev_p, pp)):
		_exit_cd = 2.0
		var w := exit_win
		exit_through.emit(w.call("xfer"), float(w.call("xfer_yaw")))
	_prev_p = player.global_position


## 炼气 / 筑基有升限（Realm.LIST 的 ceiling，从 player.ground_ref 起算：炼气 25 米）—— 天窗窗洞在 33~51 米，
## 炼气原来够不着、飞不出去（12-08 用户：「大乱斗场景，练气期飞不出去」）。离天窗水平 LIFT_R 米以内把升限抬到窗洞顶上面，
## 再往外 LIFT_FADE 米慢慢落回 0（场里打架照旧按境界的升限；飞远了不往下拽，只是不许再升）
const LIFT_R := 90.0
const LIFT_FADE := 60.0
func _lift_ceiling(pp: Vector3) -> void:
	var ceil_h := float(player.realm["ceiling"])
	if ceil_h <= 0.0:
		player.ground_ref = 0.0
		return
	var need := maxf(EXIT_C.y + EXIT_D * 0.39 + 4.0 - ceil_h, 0.0)
	var d := Vector2(pp.x - EXIT_C.x, pp.z - EXIT_C.z).length()
	player.ground_ref = need * clampf(1.0 - (d - LIFT_R) / LIFT_FADE, 0.0, 1.0)


func _late(_dt: float) -> void:
	if _sky != null and cam != null:
		_sky.global_position = cam.cam.global_position
	if _dof != null and cam != null and player != null:
		# 只糊场景最外面的远景（用户 12-03：「远景虚化的太严重了，我让你虚化的是场景最外面的远景」）：
		# 修士都在离主角一百来米以内，景深从 150 米外才开始、再过 150 米到最糊 —— 场上的人都是清楚的，只有天边的地平线 / 远处剪影糊
		_dof.dof_blur_far_enabled = dof_on and not mobile
		_dof.dof_blur_far_distance = cam.cam.global_position.distance_to(player.global_position) + 150.0
		_dof.dof_blur_far_transition = 150.0


## 老的载入接口（main._enter_level 走黑场载入时 await 它；2026-12-03 第三轮起正常进场走 main.brawl_swap_in，不再经过这里）：建完、进场、预热
func prewarm() -> float:
	var t0 := Time.get_ticks_msec()
	await build(30000 if OS.has_feature("web") else 14000)
	activate()
	await warm_frames()
	return float(Time.get_ticks_msec() - t0) / 1000.0


func stats_text() -> String:
	return "万仙斗法场：修士 %d（在场 %d）· 野兽 %d / %d · 特效 %d（省 %d）· 最长帧 %.1f ms" % [
			(director.get("fighters") as Array).size(), int(director.call("alive_count")),
			int(mobs.call("alive_count")), int(mobs.get("cap")),
			int((director.get("stat") as Dictionary).get("fx", 0)), int((director.get("stat") as Dictionary).get("fx_skip", 0)),
			worst_frame_ms]


# ====================================================================
# 主角：击杀、心得、倒下
# ====================================================================

func on_player_kill(kind: String, who: Node3D) -> void:
	if who == null or not is_instance_valid(who):
		return
	var at: Vector3 = who.call("center") if who.has_method("center") else who.global_position + Vector3.UP
	if kind == "fighter":
		kills_fighter += 1
		var amt := 40.0 + 12.0 * float(who.get("realm_idx") if who.get("realm_idx") != null else 0)
		insight_total += amt
		insight.call("launch", at, amt, 2)
		_note.call("kill", str(who.get("display_name") if who.get("display_name") != null else "修士"), 3)      # 2026-12-09 右上角队列（原来是屏幕正中的提示条）
	else:
		kills_mob += 1
		insight_total += 6.0
		insight.call("launch", at, 6.0, 0)
		_note.call("kill", str(who.call("state_name")) if who.has_method("state_name") else "妖兽", 0)


## insight_fx 的光点飞到身上时回调
func insight_arrived(v: float) -> void:
	insight_shown += v


## main._on_player_dead 交过来的：乱斗不停，3 秒后原地再起（不送回主城）
func player_died() -> void:
	if _reviving:
		return
	_reviving = true
	deaths += 1
	say("你被击倒了 · 片刻后原地再起", Color(1.0, 0.5, 0.42))
	await get_tree().create_timer(2.8, true, false, true).timeout
	if not is_inside_tree() or player == null:
		return
	player.force_ground()
	player.revive()
	var p := player.global_position
	p.y = 0.05
	var flat := Vector2(p.x, p.z)
	if flat.length() > BOUND - 10.0:
		flat = flat.normalized() * (BOUND - 10.0)
	player.global_position = Vector3(flat.x, 0.05, flat.y)
	player.velocity = Vector3.ZERO
	Vfx.reappear(player.center(), Realm.line_color(player.realm))
	_reviving = false


# ====================================================================
# 界面：顶上一行名字 + 在场人数，左边击杀播报，主角自己的战绩
# ====================================================================

func _label(size: int, col: Color) -> Label:
	var lb := Label.new()
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", VK.INK)
	lb.add_theme_constant_override("outline_size", 7)
	lb.add_theme_font_override("font", font if font != null else UiStyle.kai())
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


## 局内深色斜签（晴空漫画风）：左边一道色条，硬投影
func _chip(lb: Label, stripe: Color, mh := 16.0, mv := 3.0) -> void:
	lb.add_theme_stylebox_override("normal", VK.sbox({"fill": VK.GLASS, "skew": 0.16, "stripe": stripe, "stripe_w": 6.0,
			"shadow": Color(0, 0, 0, 0.25), "shadow_off": Vector2(4, 5), "margin_h": mh, "margin_v": mv}))
	lb.add_theme_constant_override("outline_size", 0)


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 4
	add_child(_ui)
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_top = 10.0
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.alignment = BoxContainer.ALIGNMENT_BEGIN
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 0)
	_ui.add_child(top)
	# 2026-12-08 晴空漫画风：场名是黑底斜角题签（得意黑白字 + 左蓝条 + 右下粉块），下面在场人数 / 自己战绩各一枚深色斜签
	_title = _label(32 if mobile else 28, Color.WHITE)
	_title.text = "万仙斗法场"
	_title.add_theme_font_override("font", VK.title())
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_stylebox_override("normal", VK.sbox({"fill": VK.INK, "skew": 0.2, "stripe": VK.BLUE, "stripe_w": 9.0,
			"shadow": VK.PINK, "shadow_off": Vector2(6, 6), "margin_h": 34.0, "margin_v": 4.0}))
	_title.add_theme_constant_override("outline_size", 0)
	_title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gap)
	_sub = _label(19 if mobile else 16, Color.WHITE)
	_chip(_sub, VK.SKY)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_sub)
	_mine = _label(19 if mobile else 16, VK.LIME)
	_mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mine.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(_mine)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_feed.offset_left = 18.0
	_feed.offset_top = -140.0
	_feed.custom_minimum_size = Vector2(360.0, 0.0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_theme_constant_override("separation", 5)
	_ui.add_child(_feed)
	_toast = _label(28 if mobile else 24, Color(1.0, 0.86, 0.62))
	_toast.add_theme_stylebox_override("normal", VK.sbox({"fill": Color(VK.INK, 0.92), "skew": 0.13, "stripe": VK.LIME, "stripe_w": 8.0,
			"shadow": Color(0, 0, 0, 0.3), "shadow_off": Vector2(5, 6), "margin_h": 30.0, "margin_v": 8.0}))
	_toast.add_theme_constant_override("outline_size", 0)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_toast.offset_top = -170.0
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	_ui.add_child(_toast)
	_note = NoteFeed.new()
	_note.set("touch", _touch_on())
	_note.set("cap", 4 if _touch_on() else 6)
	_note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_note)
	_refresh_ui()


## 真触屏（有 touch_controls）：右上角让开「飞 / 阵」那列按钮。网页版在电脑上开（mobile 但没触屏）照桌面摆
func _touch_on() -> bool:
	var m := get_parent()
	return m != null and m.get("touch") != null


## 右上角队列的锚点：手机右沿离屏幕右边 244（和大世界 raid_hud.NOTE_RIGHT_TOUCH 一样）；桌面贴右上角
func _place_note() -> void:
	var vs := get_viewport().get_visible_rect().size
	_note.set("anchor", Vector2(roundf(vs.x - 244.0), 14.0) if _touch_on() else Vector2(roundf(vs.x - 28.0), 24.0))


func _refresh_ui() -> void:
	if director == null:
		return
	_sub.text = "在场修士 %d · 妖兽 %d" % [int(director.call("alive_count")), int(mobs.call("alive_count"))]
	if kills_fighter + kills_mob > 0:
		_mine.text = "你：击败修士 %d · 斩妖 %d · 心得 %d" % [kills_fighter, kills_mob, int(round(insight_shown))]
	else:
		_mine.text = ""


func _on_feed(text: String, col: Color) -> void:
	var lb := _label(18 if mobile else 15, col)
	_chip(lb, col, 14.0, 2.0)
	lb.text = text
	lb.set_meta("t", 5.0)
	lb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_feed.add_child(lb)
	# 新的一条从左边弹出来（容器管位置，弹的是横向缩放；透明度由 _process 按剩余寿命管）
	lb.pivot_offset = Vector2(0.0, 14.0)
	lb.scale = Vector2(0.4, 1.0)
	lb.create_tween().tween_property(lb, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	while _feed.get_child_count() > (4 if mobile else 6):
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


func say(text: String, col := Color(1.0, 0.86, 0.62)) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", col)
	_toast_t = 2.6
	_toast.reset_size()
	_toast.pivot_offset = _toast.size * 0.5
	_toast.scale = Vector2(0.86, 0.86)
	_toast.create_tween().tween_property(_toast, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
