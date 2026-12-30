extends "res://scripts/boss_kit/bk_director.gd"
## 涩谷 Boss 战的导演（2026-12-09，设计 _tasks/city_boss/DESIGN.md）：挂在城市关卡下（main._enter_level 建，名字 "CityBoss"），跟关卡一起删。
## 通用的（什么时候开打 / 镜头远景锁定 / 打主角 / 倒下再起 / 脱战 / 天色）在 boss_kit 的 bk_director.gd；这里只有涩谷自己的：
## 落点（路口中心 60 米内、离主角 55~85 米、尽量在镜头前方、脚下没有楼）、登场演出、天色压成暗靛、胜利后裂隙合上。
## 登场（2026-12-15 重做，负责人：「boss 出现的黑洞裂缝特效参考图二来做，裂缝打开的时候要有张力」；裂隙本身在 cb_rift.gd）：
##   0.0 落点身后的天上一截一截撕开一道缝（四下，每下镜头一震）→ 0.95 撑着，丝一根根崩断、镜头慢慢往里收 → 1.66 一缩、全暗、静半拍
##   → 1.82 弹开（视野猛地张开），黑着亮相半秒 → 2.4 中心攒热 → FIRE 一道大激光砸在落点 → 巨像从砸出来的火里升起 → 咆哮 → 题名 → 收镜头。
## main._on_player_dead 先问这里 player_died()（基类实现）。故意不写 class_name。

const CbBoss := preload("res://scripts/city_boss/cb_boss.gd")
const CbEvent := preload("res://scripts/city_boss/cb_event.gd")
const CbFx := preload("res://scripts/city_boss/cb_fx.gd")
const CbRift := preload("res://scripts/city_boss/cb_rift.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Restore := preload("res://scripts/boss_kit/bk_restore.gd")      # 2026-12-15 打完场景复原（通用）

## 2026-12-10 新手关挡位：Boss 是结丹档（cb_boss.TIER_REALM）。招式的 dmg 是「扣气血条的百分数」，原来不分境界（按元婴配的）；
## 现在按主角境界乘：炼气挨得最重、越级越轻（下标 = 主角境界，超出表按最后一格）
const DMG_BY_REALM := [1.0, 0.85, 0.7, 0.5, 0.35]

const Models := preload("res://scripts/creature_model.gd")
const Warm := preload("res://scripts/warmup.gd")
const ComicHit := preload("res://scripts/comic_hit.gd")

# 模型只在进涩谷后读取，避免大厅启动时就常驻一份 Boss 场景。
const MODEL_KEY := "crystal_golem"
const WARM_BATCH := 4
## PF-51b：网页 / 手机档（Vfx.lite、关卡手机档或兼容渲染器）每个着色器首编 0.3–1.5 s，一帧只画一个，把单帧摊短；总编译量不变。
const WARM_BATCH_LITE := 1

## 登场的大激光几秒打下来（_st）
const FIRE := 2.95
## 裂隙钉死在场景里：从撕开到合上，位置 / 朝向 / 大小都不变（负责人 2026-12-16：「应该是固定位置的，现在是跟随 boss 会移动，看起来很假」——
## 原来 Boss 升起时它也往上让、开打后再升到天上、还一直转着正对镜头）。高度一次给够（巨像 34 米），别再加任何挪它的动画。
const RIFT_H := 66.0             # 多高（米）、落点身后多远、半宽
const RIFT_BACK := 6.0
const RIFT_HALF := 54.0
const RIFT_TILT := 0.52          # 整片往下俯（弧度）：人在地上绕着走，从侧面 / 背面抬头也看得见，不会变成一条线
const RIFT_BIAS := 0.0           # 按真实远近画，楼该挡就挡（往镜头拉的话，一走动就和楼对不上，像贴在屏幕上）

## 2026-12-15 特效第三版实战用到的着色器（进图黑场里预热）；老的 bk_* 只剩部位碎裂那几片碎晶还在用
const OWN_SHADERS: Array[String] = [
	"res://shaders/city_boss/cb_rift.gdshader", "res://shaders/city_boss/cb_ray.gdshader", "res://shaders/city_boss/cb_burst.gdshader",
	"res://shaders/city_boss/cb_wall.gdshader", "res://shaders/city_boss/cb_gring.gdshader", "res://shaders/city_boss/cb_sweep.gdshader",
	"res://shaders/city_boss/cb_tele.gdshader", "res://shaders/city_boss/cb_cage.gdshader", "res://shaders/city_boss/cb_crack.gdshader",
	"res://shaders/city_boss/cb_crystal.gdshader", "res://shaders/city_boss/cb_crystal.gdshader#row", "res://shaders/city_boss/cb_scar.gdshader",
	"res://shaders/nova_fx/nv_flare.gdshader", "res://shaders/nova_fx/nv_part.gdshader",
]

var _rift: Node3D = null
var _hush_nodes: Array[WeakRef] = []
const DUST_BOSS := Color(0.47, 0.40, 0.58)
var _dust0 := Color(0, 0, 0, 0)
var _recoil := 0.0               # 弹开 / 开炮那一下镜头被往后推（米）
# 进图期间持有 PackedScene，并记录已提交给实际视口绘制的预热项，供关卡探针核对。
var _model_scene: PackedScene
var _warm_drawn: Array[String] = []
# PF-51b：本档实战用不到、故意不画的（手机 / 网页档的 bk_hull），探针据此核对「画了 + 跳过 = 名单」。
var _warm_skipped: Array[String] = []
var _warm_samples: Node3D
## 2026-12-10 Boss 改成随机降临的活动（cb_event.gd）：什么时候允许开打 + 顶部 1 分钟倒计时播报都归它
var event: Node = null


func _init() -> void:
	boss_script = CbBoss
	wake_delay = 7.0             # 关卡顶上那句「往高空飞就回主城」显示 6 秒，同一个位置，等它退了再出血条
	wake_r = 160.0
	flee_r = 320.0
	retry = 8.0
	center = Vector3.ZERO        # 路口中心
	lock_zoom = 20.0
	lock_zoom_high = 27.0
	intro_len = 7.2
	beats = {"rise": FIRE + 0.08, "roar": 5.78, "title": 5.98, "cine_off": 6.28}
	# 2026-12-15 天压得更暗更靛：光道（黄白 / 珊瑚）和裂隙的蓝白电边要靠暗底衬出来
	sky_boss = {"zenith": Color(0.05, 0.03, 0.18), "horizon": Color(0.30, 0.12, 0.44), "haze": Color(0.38, 0.22, 0.54),
		# 黄昏 / 夜的那几条（city_mood.gd）也一起压下去，不然朝太阳那半边还是一片橙
		"horizon_sun": Color(0.40, 0.14, 0.44), "haze_sun": Color(0.46, 0.22, 0.52), "band": Color(0.32, 0.13, 0.46), "band_sun": Color(0.42, 0.15, 0.44),
		"halo_col": Color(0.16, 0.07, 0.20), "wide_col": Color(0.08, 0.03, 0.14), "cloud_rim": Color(0.40, 0.20, 0.50),
		"ground_c": Color(0.20, 0.13, 0.30), "cloud_lit": Color(0.31, 0.18, 0.49), "cloud_mid": Color(0.19, 0.11, 0.36), "cloud_dark": Color(0.10, 0.055, 0.24)}
	cel_boss = {"shadow": Color(0.42, 0.37, 0.72), "lit": Color(0.96, 0.86, 1.0), "haze": Color(0.42, 0.28, 0.60)}
	selftest_flag = "--cb-test"
	room_id = "golem"
	room_boss = "res://scripts/boss_kit/room_golem.gd"
	selftest_path = "res://scripts/city_boss/cb_selftest.gd"


func _ready() -> void:
	super()
	_prewarm_entry()
	event = CbEvent.new()
	event.name = "BossEvent"
	event.set("dir", self)
	add_child(event)


func _exit_tree() -> void:
	_dust(false)
	# 样本借挂在相机下，提前离关时也随导演回收。
	if is_instance_valid(_warm_samples):
		_warm_samples.queue_free()
	# 晶石巨像与旧金山的晶像共用内容票。这里只还导演的引用，不得清掉另一张图仍在用的场景。
	_model_scene = null
	super()


func _prewarm_entry() -> void:
	var tree := get_tree()
	# 正式入口已盖上遮罩，并在挂导演后等关卡预热四帧。先让一帧，把模型读取与城市数据载入分开。
	await tree.process_frame
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var model_start := Time.get_ticks_usec()
	# 预热和实战都取这张图持有的晶像，不能再按旧主包路径查缓存。
	_model_scene = Models.packed_model(MODEL_KEY)
	var model_ms := float(Time.get_ticks_usec() - model_start) / 1000.0
	if DisplayServer.get_name() == "headless":
		return
	if _model_scene != null and (load("res://scripts/pc/pc_keep.gd") as GDScript).call("on"):
		await tree.process_frame
		if not is_inside_tree() or is_queued_for_deletion():
			return
		var ahead: Node3D = (boss_script as GDScript).new()      # 只量脚底，不进树
		ahead.set("mobile", mobile)
		ahead.call("calib_ahead", self)
		ahead.free()

	# 每批真画一帧，兼容渲染器只有看见几何才会编译；黑场结束前清掉样本。
	# PF-51b：名单 = Boss 套件着色器 + Boss 战调用的通用特效；本档实战不用的先剔掉，免得空占一帧。
	var todo: Array[String] = []
	for path: String in Warm.CITY_BOSS_SHADERS:
		if _warm_needed(path):
			todo.append(path)
			# 碎晶在兼容渲染器走独立实例变体，单列一项以保留手机档每帧一个变体的节奏。
			if path == BkFx.SH_CRYSTAL.resource_path and BkFx.shard_instances_enabled():
				todo.append(path + "#shards")
		else:
			_warm_skipped.append(path)
	todo.append_array(OWN_SHADERS)
	todo.append_array(Warm.CITY_BOSS_SHARED_FX)
	var per := WARM_BATCH_LITE if _warm_one_by_one() else WARM_BATCH
	var t_warm := Time.get_ticks_usec()
	var worst_ms := 0.0
	for begin in range(0, todo.size(), per):
		await tree.process_frame
		if not is_inside_tree() or is_queued_for_deletion():
			return
		var eye := get_viewport().get_camera_3d()
		if eye == null:
			return
		var t_batch := Time.get_ticks_usec()
		var samples := Node3D.new()
		# 跟随相机在这一帧的最终位置，避免进图镜头更新后把样本甩出视锥。
		_warm_samples = samples
		eye.add_child(samples)
		var submitted: Array[String] = []
		var count := mini(begin + per, todo.size()) - begin
		for i in range(begin, begin + count):
			var path := todo[i]
			var slot := Vector3((float(i - begin) - float(count - 1) * 0.5) * 0.16, 0.0, -1.1)
			var ok := false
			if Warm.CITY_BOSS_SHARED_FX.has(path):
				ok = _spawn_shared_fx(path, eye.global_transform * slot)
			else:
				ok = _spawn_warm_sample(path, samples, slot)
			if ok:
				submitted.append(path)
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or not is_instance_valid(samples):
			return
		var b_ms := float(Time.get_ticks_usec() - t_batch) / 1000.0
		worst_ms = maxf(worst_ms, b_ms)
		if b_ms > 120.0:
			print("[city-boss] 预热慢批 %.0f ms：%s" % [b_ms, str(submitted.map(func(p: String) -> String: return p.get_file()))])
		samples.queue_free()
		_warm_samples = null
		_warm_drawn.append_array(submitted)
	for p: String in todo:
		if not _warm_drawn.has(p):
			print("[city-boss] 没预热上：", p)
	print("[city-boss] 黑场预热 %d/%d（跳过 %d）· 每批 %d · 最长批 %.1f ms · 共 %.1f ms · 巨像缓存 %s · 读取 %.1f ms" % [
		_warm_drawn.size(), todo.size(), _warm_skipped.size(), per, worst_ms,
		float(Time.get_ticks_usec() - t_warm) / 1000.0, _model_scene != null, model_ms])


## PF-51b：网页 / 手机档一帧只编一个。兼容渲染器（含桌面上用 --rendering-method gl_compatibility 模拟网页）也按这一档走。
func _warm_one_by_one() -> bool:
	return Vfx.lite or mobile or RenderingServer.get_current_rendering_method() == "gl_compatibility"


## PF-51b：本档实战会不会用到。2026-12-15 特效第三版之后老的 bk_* 只剩碎晶（bk_crystal，基类破部位那几片）+ 桌面档它的描边 bk_hull。
func _warm_needed(path: String) -> bool:
	match path.get_file():
		"bk_hull.gdshader":
			return not mobile
		"bk_crystal.gdshader", "cb_veins.gdshader":
			return true
	return false


## PF-51b：通用特效直接调实战函数放一个（很小、很快自己消失），材质参数、渲染优先级、公告板设置都和 Boss 战里一致。
func _spawn_shared_fx(path: String, at: Vector3) -> bool:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return false
	var col := BkFx.c("body")
	match path.get_file():
		"aura_warp.gdshader":
			if Vfx.mute >= 1:
				return false
			Vfx.space_ring(at, 0.05, col, 0.25, 0.05)      # 同 bk_boss / bk_director 的 Vfx.space_ring
		"comic_hit.gdshader":
			ComicHit.burst(at, col, true, 0.06)          # 同 BkFx.petals / boom 的星芒
		"comic_sfx.gdshader":
			return ComicSfx.pop(at, "BREAK!", {"size": 0.3, "life": 0.3}) != null      # 同 Boss 破防 / 击倒的拟声字
		_:
			return false
	return true


## 特效第三版的样本：网格 / 材质 / 合批方式和 cb_fx.gd 实战里一致（晶刺排走 MultiMesh，兼容渲染器里是另一份变体，单独画一个）
func _spawn_own_sample(path: String, samples: Node3D, slot: Vector3) -> bool:
	var row := path.ends_with("#row")
	var sh := load(path.trim_suffix("#row")) as Shader
	if sh == null:
		return false
	var mesh: Mesh = Nv.quad2()
	var params := {}
	var tilt := 0.0
	match sh.resource_path.get_file():
		"cb_rift.gdshader":
			params = {"tear": 1.0, "open": 0.8, "lite": mobile}
		"cb_ray.gdshader":
			mesh = CbFx.tube()
			params = {"k": 1.0, "zl": 6.0}
		"cb_wall.gdshader", "cb_cage.gdshader", "cb_sweep.gdshader":
			mesh = Nv.tube()
			params = {"trail": 0.5, "fill": 0.5}
		"cb_gring.gdshader", "cb_tele.gdshader", "cb_crack.gdshader", "cb_scar.gdshader":
			mesh = Nv.plane()
			tilt = PI * 0.25
			params = {"fill": 0.6, "heat": 0.6, "reach": 1.0, "k": 0.3}
		"cb_crystal.gdshader":
			mesh = CbFx.crystal(row)
			params = {"row": 1.0 if row else 0.0}
		"cb_burst.gdshader":
			params = {"k": 0.3, "power": 1.0, "smoke": 1.0}
		"nv_flare.gdshader", "nv_part.gdshader":
			pass
		_:
			return false
	var m: ShaderMaterial = null
	var sample: GeometryInstance3D = null
	var part := path.ends_with("nv_part.gdshader")
	if part or path.ends_with("nv_flare.gdshader"):
		m = Nv.mat(sh, {}, CbFx.PAL)
	else:
		m = CbFx.mat(sh, params)
	if row or part:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = part
		mm.use_custom_data = true
		mm.mesh = Nv.quad1() if part else mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		mm.set_instance_custom_data(0, Color(0.0, 9.0, 0.5, 1.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		sample = mmi
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		sample = mi
	sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sample.extra_cull_margin = 4.0
	samples.add_child(sample)
	sample.position = slot
	sample.rotation.x = tilt
	sample.scale = Vector3.ONE * 0.065
	return true


func _spawn_warm_sample(path: String, samples: Node3D, slot: Vector3) -> bool:
	# 与普通晶体、描边分别画一帧，样本随本批清理，不提前创建 Boss 战斗根。
	if path == BkFx.SH_CRYSTAL.resource_path + "#shards":
		BkFx.warm_shard_sample(samples, slot)
		return true
	if OWN_SHADERS.has(path):
		return _spawn_own_sample(path, samples, slot)
	var shader := load(path) as Shader
	if shader == null:
		return false
	var mat := BkFx.mat(shader)
	var mesh: Mesh
	var tilt := 0.0
	# 沿用实战的着色器资源与网格，保留原混合、裁剪、深度设置，避免预热别的变体。
	match path.get_file():
		"bk_tele.gdshader", "bk_crack.gdshader", "bk_rift.gdshader":
			mesh = BkFx.plane()
			tilt = PI * 0.25
			mat.set_shader_parameter("t", 0.1)
			if path.ends_with("bk_tele.gdshader"):
				mat.set_shader_parameter("fill", 0.6)
			elif path.ends_with("bk_crack.gdshader"):
				mat.set_shader_parameter("heat", 0.6)
		# 通用 Boss 套件的预警筒与光柱分别用这两份材质。
		"bk_cyl.gdshader", "bk_beam.gdshader":
			mesh = BkFx.tube()
		"bk_crystal.gdshader":
			mesh = BkFx.crystal()
		# PF-51b：桌面档晶体的墨描边（正面剔除的外壳），单独占一项，网页档一帧只编一个时不和晶体本体挤一帧。
		"bk_hull.gdshader":
			mesh = BkFx.crystal()
			mat.set_shader_parameter("ink", BkFx.c("ink"))
			mat.set_shader_parameter("w", 0.3)
		# PF-51b：地面波贴地圈、预警筒、刀幕（L-07 回退时漏掉的三项），网格同 BkFx.wave / warn_cyl / sweep。
		"bk_gring.gdshader":
			mesh = BkFx.plane()
			tilt = PI * 0.25
		"bk_warn.gdshader", "bk_sweep.gdshader":
			mesh = BkFx.tube()
		"bk_petal.gdshader":
			mesh = BkFx.quad()
		"cb_veins.gdshader":
			return _warm_skinned_veins(samples, slot, mat)
		_:
			return false
	var sample := BkFx.mesh_node(mesh, mat, samples)
	sample.position = slot
	sample.rotation.x = tilt
	sample.scale = Vector3.ONE * 0.065
	return true


func _warm_skinned_veins(samples: Node3D, slot: Vector3, veins: ShaderMaterial) -> bool:
	if _model_scene == null:
		return false
	# 晶脉在实战是骨骼蒙皮上的叠加材质第二遍。在同一模型上走同一条绘制路径，也提前完成模型库的首次准备。
	var model := Node3D.new()
	samples.add_child(model)
	var placed := Models.place(MODEL_KEY, model, not mobile)
	if placed.is_empty():
		return false
	var overlay := BkFx.mat(BkBoss.OVERLAY)
	overlay.next_pass = veins
	veins.set_shader_parameter("k", 0.6)
	for mi: MeshInstance3D in placed["meshes"]:
		mi.material_overlay = overlay
	var box: AABB = placed["aabb"]
	var factor := 0.20 / maxf(box.get_longest_axis_size(), 0.01)
	model.scale = Vector3.ONE * factor
	model.position = slot - box.get_center() * factor
	return not (placed["meshes"] as Array).is_empty()


func _event_allows() -> bool:
	return event == null or bool(event.call("allows"))


## 只有活动的降临窗口里才开打（自检 auto 关着，直接调 start()，不经过这里）
func _can_start() -> bool:
	if event != null and not bool(event.call("allows")):
		return false
	return super()


func _intro_begin() -> void:
	_dust(true)
	_recoil = 0.0
	var away := BkBoss._flat(_spot - player.center())
	var rf := CbRift.new()
	rf.name = "Rift"
	Nv.root.add_child(rf)
	rf.global_position = _spot + away * RIFT_BACK + Vector3.UP * RIFT_H
	rf.rotation = Vector3(RIFT_TILT, atan2(-away.x, -away.z), 0.0)
	rf.setup(RIFT_HALF, RIFT_BIAS, mobile)
	rf.jerked.connect(_on_rift_jerk)
	rf.snapped.connect(_on_rift_snap)
	rf.begin()
	_rift = rf
	_snd("boss_cg_arrive", 1.0)
	_snd("portal", -6.0, 0.42)


func _rift_ok() -> bool:
	return _rift != null and is_instance_valid(_rift)


## 登场的声音：没接上战斗的（联机别人在远处叫醒的）按距离衰减
func _snd(id: String, db: float, pitch := 1.0) -> void:
	if engaged:
		Sfx.play(id, db, pitch)
	else:
		Sfx.play_at(id, _spot, db, pitch, 90.0, 420.0)


## 又扯开一截：一下比一下重
func _on_rift_jerk(i: int) -> void:
	_snd("ice_shatter", -3.0 + 1.5 * float(i), 0.62 - 0.06 * float(i))
	_snd("rock_break", -7.0 + 2.0 * float(i), 0.5)
	if cam != null and engaged and state == D.INTRO:
		cam.add_trauma(0.20 + 0.07 * float(i))
		_recoil = maxf(_recoil, 0.5 + 0.2 * float(i))


## 弹开
func _on_rift_snap() -> void:
	_snd("shatter", 6.0, 0.42)
	_snd("boss_cg_ult_boom", 0.0, 0.8)
	if not _rift_ok():
		return
	Vfx.space_ring(_rift.global_position, RIFT_HALF * 1.5, Color(0.72, 0.82, 1.0), 0.85, 0.10)
	if cam != null and engaged and state == D.INTRO:
		cam.add_trauma(0.8)
		_recoil = 3.2


## 登场的机位：主角身后贴着地、往上看（人影压在画面底下，整颗裂隙铺在头顶）；身后有楼就站近一点
func _low_eye() -> Vector3:
	var pc := player.center()
	var back := BkBoss._flat(pc - _spot)
	var side := back.cross(Vector3.UP)
	var best := pc + back * 4.0
	for i in range(8, 23):
		var q := pc + back * float(i) * 0.5 + side * 2.6
		if level.has_method("floor_at") and float(level.call("floor_at", q.x, q.z)) - _gy(q.x, q.z) > 1.5:
			break
		best = q
	best.y = minf(_gy(best.x, best.z) + 0.8, pc.y) if pc.y - _gy(pc.x, pc.z) < 4.0 else pc.y - 1.0
	return best


func _intro_tick(dt: float) -> void:
	if _rift_ok():
		_rift.set("drive", _st)
	if engaged and _once("eye", 0.0):
		_cine_eye0 = _low_eye()
		_hush(true)
	if _once("hud", float(beats["roar"]) - 0.1):
		_hush(false)
	if _once("strain", CbRift.T_STRAIN):
		_snd("quake", -2.0, 0.5)
	# 撑着的那一段：镜头一直在颤，越到后面越厉害
	if cam != null and engaged and _st > CbRift.T_STRAIN and _st < CbRift.T_HOLD:
		cam.add_trauma(dt * (1.3 + 1.6 * (_st - CbRift.T_STRAIN)))
	if _once("charge", FIRE - 0.52) and _rift_ok():      # 弹开后先黑着亮相半秒，再攒热
		_rift.call("charge", 0.48)
		_snd("boss_cg_pillar", 3.0, 0.8)
	if _once("meteor", FIRE):
		_first_ray()
	if _once("cool", FIRE + 0.95) and _rift_ok():
		_rift.call("charge", 0.5, 0.0)
	super(dt)


## 裂隙中心打下来的第一炮：砸在落点上，巨像从这片火里升起来
func _first_ray() -> void:
	if not _rift_ok():
		return
	var rw: WeakRef = weakref(_rift)
	var p0 := _rift.global_position
	CbFx.ray(func() -> Vector3:
		var r := rw.get_ref() as Node3D
		return r.global_position + r.global_basis.z * 1.5 if r != null else p0, CbFx.fix(_spot), 6.5, 1.25, {"mouth": 2.3, "foot": 1.0, "neck": 0.8})
	_snd("boss_cg_ult_boom", 2.0, 1.1)
	if cam != null and engaged:
		_recoil = 2.4


## 砸在落点那一下（基类的 rise 节点调）：整套换成自己的画面，声音 / 拆城 / 镜头照旧
func _impact(p: Vector3, r: float) -> void:
	CbFx.impact(p, r * 1.2, 1.6)
	CbFx.gring(p, r * 0.6, r * 4.6, 0.85, r * 1.2)
	CbFx.shards(p + Vector3.UP * 2.0, 3.0, 14 if mobile else 30, 1.3)
	ComicSfx.pop(p + Vector3.UP * 14.0, "DOOM!", {"size": 1.8, "tilt": -0.1})
	_snd("slam", 6.0, 0.45)
	_snd("quake", 4.0, 0.5)
	_snd("rock_break", 2.0, 0.6)
	var wk: Variant = boss.get("wreck") if boss != null and is_instance_valid(boss) else null
	if wk != null:
		(wk as Node).call("hit", p + Vector3.UP * 4.0, 18.0, 4.0, Vector3.DOWN, false, false, true)
	if cam != null and engaged:
		cam.add_trauma(0.8)
		cam.fov_punch(-5.0)


## 登场镜头：先抬头看裂隙（撑着的时候慢慢往里收、视野变窄），弹开那一下视野猛地张开、人被往后推；开炮后顺着光落到巨像身上
func _tick_cine(dt: float) -> void:
	if cam == null or (_cine_goal <= 0.0 and _cine <= 0.0):
		return
	_cine = move_toward(_cine, _cine_goal, dt / (0.35 if _cine_goal > _cine else 0.7))
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-dt * 4.5))
	var fov := 62.0
	if _cine_goal > 0.0 and boss != null and is_instance_valid(boss):
		var body: Vector3 = boss.call("aim_point") if bool(boss.call("alive")) and state != D.WAIT else _spot + Vector3.UP * float(boss.get("height")) * 0.4
		var sky := body
		if _rift_ok():
			sky = _rift.global_position - Vector3.UP * 18.0
		var to := sky.lerp(body, smoothstep(FIRE - 0.02, FIRE + 0.55, _st))
		var fw := (to - _cine_eye0).normalized()
		var u := clampf((_st - 0.2) / (CbRift.T_HOLD - 0.2), 0.0, 1.0)
		var push := 3.0 * u * u if _st < CbRift.T_SNAP else 3.0 * exp(-(_st - CbRift.T_SNAP) * 5.0)
		push += minf(maxf(_st - FIRE, 0.0) * 1.2, 6.0)
		var eye := _cine_eye0 + fw * (push - _recoil)
		eye.y = maxf(eye.y, _gy(eye.x, eye.z) + 0.6)
		if _st < CbRift.T_SNAP:
			fov = 64.0 - 14.0 * u * u
		else:
			var s := _st - CbRift.T_SNAP
			fov = 64.0 + 14.0 * exp(-s * 4.0) * cos(s * 7.0) if _st < FIRE else 62.0 + 7.0 * exp(-(_st - FIRE) * 3.0)
		_cine_xf = Transform3D(Basis.looking_at((to - eye).normalized(), Vector3.UP), eye)
		cam.cine_fov = fov
	cam.cine_xf = _cine_xf
	cam.cine_k = _cine * _cine * (3.0 - 2.0 * _cine)


func _begin_fight() -> void:
	if _rift_ok():
		_rift.set("drive", -1.0)
	_hush(false)
	super()


## 登场演出时把局内那层 HUD（地名条、提示队列、小地图）和还空着的 Boss 血条收起来：裂隙整颗铺在天上，别拿字条压着它。
## 触屏按键 / 技能条照留（演出里照样能动）。只还原自己收的那几层
func _hush(on: bool) -> void:
	if on:
		var raid: Variant = level.get("raid") if level != null else null
		var rh: Variant = (raid as Node).get("hud") if raid is Node else null
		for n: Variant in [rh, hud]:
			if n is CanvasLayer and (n as CanvasLayer).visible:
				(n as CanvasLayer).visible = false
				_hush_nodes.append(weakref(n))
		return
	for w: WeakRef in _hush_nodes:
		var nd := w.get_ref() as CanvasLayer
		if nd != null:
			nd.visible = true
	_hush_nodes.clear()


## 打 Boss 时塌楼扬的灰染成灰紫（原来是奶油色，压暗的紫天底下一团团发白，比招式还抢眼）；打完 / 撤了还原
func _dust(on: bool) -> void:
	var dk: Variant = level.get("dk") if level != null and is_instance_valid(level) else null
	if not (dk is Object and is_instance_valid(dk)) or (dk as Object).get("dust_col") == null:
		return
	if on and _dust0.a == 0.0:
		_dust0 = (dk as Object).get("dust_col")
		(dk as Object).set("dust_col", DUST_BOSS)
	elif not on and _dust0.a > 0.0:
		(dk as Object).set("dust_col", _dust0)
		_dust0 = Color(0, 0, 0, 0)


## 天色在裂隙撕开那两秒里就要压下来（基类 2.2 秒压满，来不及衬托）
## 12-16 天光统一归 city_mood.gd 写（时辰一直在走，基类那种「记一次底再混」会把时间钉死在开打那一刻），这里只交「压几成」
func _tick_tint(dt: float) -> void:
	dt *= 2.2 if state == D.INTRO else 1.0
	var mood: Variant = level.get("_mood")
	if mood == null:
		super(dt)
		return
	if absf(_tint - _tint_goal) < 0.0005:
		return
	_tint = move_toward(_tint, _tint_goal, dt / (2.2 if _tint_goal > _tint else 4.0))
	(mood as Object).call("set_boss", sky_boss, cel_boss, _tint)


## 中途加入：裂隙直接是开好的样子（落点同一处；朝向各人按自己进场的方向定，定了就不动）
func net_start(spot: Vector3, max_hp_v: float, late: bool, hp_v: float, phase_v: int) -> void:
	super(spot, max_hp_v, late, hp_v, phase_v)
	if not late or not _rift_ok():
		return
	for k: String in ["eye", "strain", "charge", "cool"]:
		_fired[k] = true
	_rift.call("skip")


## Boss 落在哪：路口中心 60 米内，离主角 55~85 米、尽量在镜头前方、脚下和周围 10 米没有楼
func _pick_spot() -> Vector3:
	var pp := player.global_position
	var fw := Vector3.FORWARD
	if cam != null:
		fw = BkBoss._flat(-cam.global_basis.z)
	var best := center
	var best_s := -1e9
	for i in 48:
		var a := TAU * float(i % 16) / 16.0
		var rr := 12.0 + 24.0 * float(i / 16)
		var q := center + Vector3(sin(a), 0.0, cos(a)) * rr
		var d := _hd(q, pp)
		var sc := -absf(d - 70.0) * 0.6
		sc += BkBoss._flat(q - pp).dot(fw) * 18.0
		if sc <= best_s:
			continue      # 下面只会再扣分，比不过了，不用查那九处地形
		var blocked := 0
		for j in 9:
			var b := TAU * float(j) / 8.0
			var o := Vector3.ZERO if j == 8 else Vector3(sin(b), 0.0, cos(b)) * 10.0
			var x := q.x + o.x
			var z := q.z + o.z
			if float(level.call("floor_at", x, z)) - float(level.call("ground", x, z)) > 0.8:
				blocked += 1
		sc -= float(blocked) * 25.0
		if sc > best_s:
			best_s = sc
			best = q
	best.y = float(level.call("ground", best.x, best.z))
	return best


## Boss 打主角：按主角境界缩放伤害（见 DMG_BY_REALM），其余照基类
func hit_player(info: Dictionary, from: Vector3) -> int:
	var inf := info.duplicate()
	if player != null:
		var r := clampi(int(player.realm_idx), 0, DMG_BY_REALM.size() - 1)
		inf["dmg"] = float(info.get("dmg", 0.0)) * float(DMG_BY_REALM[r])
	return super(inf, from)


## 打赢时算不算「参与过」（联机每人各爆一份遗藏，只给参与的人）：打出过伤害，或者倒下时人在 Boss 220 米内
func participated() -> bool:
	if boss == null or not is_instance_valid(boss) or player == null:
		return false
	return float(boss.get("my_dmg")) > 0.0 or _hd(player.global_position, boss.global_position) < 220.0


func _on_won() -> void:
	_dust(false)
	# 2026-12-10 搜打撤进行中打赢：倒下的地方爆一地遗藏（scripts/city_raid/city_raid.gd 的 boss_loot）；
	# 联机时每个参与的人各自这样爆一份（spill 只落在自己这边），没参与的人只看到击破播报。
	# 2026-12-15 先把打烂的街区复原（boss_kit/bk_restore.gd，撤离那套消融），遗藏等复原完再爆：先爆的话会被长回来的楼埋住
	var mine := participated()
	var at: Vector3 = boss.global_position if boss != null and is_instance_valid(boss) else center
	Restore.after_fight(self, {"center": center, "near": 450.0, "apply": _scene_back, "after": func() -> void: _drop_loot(mine, at)})
	if _rift_ok():
		_rift.call("close")
		_snd("portal", 0.0, 0.5)
	_rift = null


func _scene_back() -> void:
	if level.has_method("dk_reset"):
		level.call("dk_reset")


func _drop_loot(mine: bool, at: Vector3) -> void:
	if bool(bn.call("room")):
		return      # 房间联机：遗藏由服务端发给参与的人
	var glue: Node = level.get_node_or_null("CityRaid") if level != null else null
	if glue == null or not mine:
		return
	var q := Restore.open_near(level, at)
	# 遗藏提示由 raid_view 根据房间清单生成，避免联机界面仅为显示提示就加载本地首领逻辑。
	glue.call("boss_loot", q if q.is_finite() else at)


func _on_retreat(_why: String) -> void:
	_dust(false)
	_hush(false)
	_rift = null                 # 裂隙挂在 Boss 的特效根下，跟着 Boss 一起删了
	_scene_back()                # 2026-12-15 没打完也放回去（同东京铁塔）：下一场从头来
