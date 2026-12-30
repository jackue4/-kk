extends Node3D
## 主城头顶的四颗星球（2026-11-26 用户定的「星球飞行」）：四张图做成悬在主城上空的星球，
## 越往上越远（木兰草原 → 沙海古墟 → 天工秘所 → 试剑台）。玩家御遁光一直往上飞，对准一颗星飞过去。
## 第二版（同日，参考无人深空）：主城低处还是原来的粉紫天空，飞高了天空淡成宇宙星空（_sky_by_height）、遁速加快；
## 进星球：离星球表面 JUMP_D 以内就进图（main.enter_from_sky），和学院的传送门一样走盖场 + 关卡载入页（scripts/vivid/load_screen.gd）。
## 2026-12-17 原来的空间跳跃（黑洞 → 空间隧道 → 闪白，space_jump.gd）删了（负责人：「之前的一个星际穿越动画还残留在游戏内，有时候会自动化测试到」）。
## 遁程：境界够不着的星球外面有一圈屏障（lock_radius），飞近了被挡回去；主城上空统一高度上限 HUB_CEIL。
## 挂在主城的 _root 下（主城关掉时跟着藏起来）。学院大厅用子类 scripts/academy/ac_planets.gd：低处藏起来、天空混成宇宙走学院昼夜（ac_daynight.space_k）。
## 2026-12-12 老主城删了：按高度混老主城全景天空 / 雾 / 环境光、宇宙星空图按需读（PF-83b / PF-102 / PF-102b）那套随之删了，_sky_by_height 由子类实现。

const Profile := preload("res://scripts/raid_profile.gd")
const PLANET_SHADER := preload("res://shaders/planet.gdshader")
const HALO_SHADER := preload("res://shaders/planet_halo.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const JUMP_D := 260.0         # 离星球表面这么近就进图

## 四颗星：id = main.gd 的关卡 id（试剑台是 "test" = 老大厅）；realm = 能飞到的最低境界（Realm.LIST 下标）
## pos 相对主城原点；r 半径（米）。高度依次递增；x / z 都在 Player.BOUND 1150 以内。
## 2026-11-30 用户：「星球的位置很容易让玩家看不到，改到主城前面，第一个星球要明显、一眼能看到，其它几个散落在周围」——
## 主城出生在南口、面朝北（拱门 / 石墙那边）；默认镜头（俯 15°、竖向视野 62°）在石墙以上只看得见仰角约 7°~16° 的一条天，
## 2026-11-30 晚用户：「第一个星球低一点，其它几个依次变高，向周围分散一点，只需要第一个星球的位置做视觉引导」——
## 木兰草原留在正前方当引导：出生点镜头（抬到 HUB_PITCH）看仰角 10°、视半径 9.5°，悬在拱门石墙上方；
## 其余三颗按高度递增、分散在主城四周：沙海东北偏东（480 米高）、天工西南偏西（850 米）、试剑台南偏东、在背后（1300 米）。
## 从主城中心飞到各星的跃迁圈约 330 / 410 / 680 / 1000 米（宇宙里有遁速加成）。星球压得低了，境界门槛改成「去不了的星外面一圈屏障」（原来按高度卡，炼气只能飞 80 米）。
## 2026-12-10 用户：「将关卡只保留新增的涩谷，旧金山，测试关，教学关，之前的体素方块搭建的关卡都剔除掉」——木兰草原 / 沙海古墟 / 天工秘所三颗摘掉
## 涩谷是新手关，挪到原来木兰那个「正前方、最低、做视觉引导」的位置当第一颗；
## 旧金山挂在原来沙海古墟的位置；试剑台不动。涩谷 / 旧金山是常驻世界（main.WORLD_LEVELS）。
const PLANETS := [
	# 涩谷（scripts/city/ + scripts/city_raid/，2026-12-09 入库、12-10 改新手关）：夜景城市的配色（灰蓝陆地、粉紫霓虹的光晕）
	{"id": "city", "name": "涩谷", "realm": 0, "pos": Vector3(0.0, 127.0, -614.0), "r": 119.0,
		"deep": Color(0.10, 0.12, 0.26), "low": Color(0.38, 0.44, 0.62), "high": Color(0.92, 0.62, 0.86), "atm": Color(0.62, 0.66, 1.0),
		"glow": Color(1.0, 0.45, 0.85), "glow_amt": 0.8, "sea": 0.34, "band": 0.0},
	# 旧金山 · 金门大桥（scripts/sfgate/，2026-12-10）：深蓝海湾、绿的普雷西迪奥、国际橘的桥色当高光和光晕；LV-90 起共鸣者（21 级）可进
	{"id": "sfgate", "name": "旧金山", "realm": 2, "pos": Vector3(611.0, 480.0, -222.0), "r": 140.0,
		"deep": Color(0.08, 0.22, 0.42), "low": Color(0.34, 0.56, 0.36), "high": Color(0.96, 0.52, 0.30), "atm": Color(0.62, 0.84, 1.0),
		"glow": Color(1.0, 0.56, 0.32), "glow_amt": 0.6, "sea": 0.46, "band": 0.0},
	{"id": "test", "name": "试剑台", "realm": 4, "pos": Vector3(178.0, 1300.0, 489.0), "r": 120.0,
		"deep": Color(0.30, 0.45, 0.66), "low": Color(0.62, 0.76, 0.92), "high": Color(0.96, 0.98, 1.0), "atm": Color(0.55, 0.82, 1.0),
		"glow": Color(0.6, 0.9, 1.0), "glow_amt": 0.7, "sea": 0.4, "band": 0.0},
]
const HUB_CEIL := 1200.0      # 主城上空统一的高度上限（谁都一样；够高，飞上去能看到宇宙）
const LOCK_PAD := 140.0       # 境界不够的星球：离表面这么近就被挡回去（遁程之外）
const HUB_PITCH := -0.06      # 进主城时镜头俯仰（默认 -0.26 只看得见石墙上面一条 5° 的天；抬到这里四颗星都在画面里）
const SPACE_Y0 := 90.0        # 镜头高过这里天空开始换成宇宙（11-27 星球拉近后从 150 降下来：飞到第一颗时已经在宇宙里）
const SPACE_Y1 := 220.0       # 到这里全是宇宙
const SPACE_BOOST := 1.6      # 进了宇宙遁速额外加快这么多倍（1 + 它 × 宇宙程度），不然飞到最远那颗要半分钟

var hub: Node = null          # 主城（ac_hall.gd）
var main: Node = null
var player: Player
var font: Font
var mobile := false
var _entering := false        # 已经叫 main 进图了（回到主城 on_hub_active(true) 时清掉）

var _mis: Array[MeshInstance3D] = []
var _labels: Array[Label3D] = []
var _realm_seen := -99
var _toast_cd := 0.0
# 下载失败或取消会让角色留在原圈内。记住已经受理的星球，避免下一帧自动再进图。
var _jump_from := -1
var _space_k := -1.0          # 宇宙程度（0 主城天空 → 1 星空）：子类 _sky_by_height 每帧写


func _ready() -> void:
	process_physics_priority = 50     # 在主角移动之后再夹高度
	for pd: Dictionary in PLANETS:
		_build_planet(pd)


func _build_planet(pd: Dictionary) -> void:
	var r: float = pd["r"]
	var root := Node3D.new()
	root.position = pd["pos"]
	add_child(root)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	mi.mesh = sm
	var m := ShaderMaterial.new()
	m.shader = PLANET_SHADER
	m.set_shader_parameter("noise_tex", NOISE)
	for k: String in ["deep", "low", "high", "atm", "glow"]:
		m.set_shader_parameter("col_" + k, pd[k])
	m.set_shader_parameter("glow_amt", pd["glow_amt"])
	m.set_shader_parameter("sea", pd["sea"])
	m.set_shader_parameter("band", pd["band"])
	m.set_shader_parameter("spin", 0.012 + 0.004 * float(_mis.size()))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation = Vector3(0.25 - 0.12 * float(_mis.size()), 0.0, 0.18)
	root.add_child(mi)
	_mis.append(mi)
	# 大气辉光：朝向镜头的面片，半边长 = r / inner
	var halo := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var inner := 0.76
	qm.size = Vector2.ONE * (r / inner) * 2.0
	halo.mesh = qm
	var hm := ShaderMaterial.new()
	hm.shader = HALO_SHADER
	hm.set_shader_parameter("col_atm", pd["atm"])
	hm.set_shader_parameter("inner", inner)
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.extra_cull_margin = r
	root.add_child(halo)
	# 名字 + 境界：屏幕上固定大小，透过东西也看得见（字号同主城牌匾 PLAQUE_FS 96，共用一套字库贴图）
	var lb := Label3D.new()
	lb.font = font
	lb.font_size = 96
	lb.pixel_size = 0.00055
	lb.fixed_size = true
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = false     # 别的星球挡住时字也被挡住（不然远处那颗的字叠在近处的星球上）
	lb.outline_size = 18
	lb.outline_modulate = Color(0.02, 0.03, 0.08, 0.85)
	lb.position = Vector3(0.0, -r - 18.0, 0.0)
	root.add_child(lb)
	_labels.append(lb)


## 星球里离主城最近的那颗在哪（自检 / 引导用）
static func planet_pos(i: int) -> Vector3:
	return PLANETS[clampi(i, 0, PLANETS.size() - 1)]["pos"]


static func index_of(id: String) -> int:
	for i in PLANETS.size():
		if String(PLANETS[i]["id"]) == id:
			return i
	return -1


func realm_now() -> int:
	return player.realm_idx if player != null else Profile.realm()


func unlocked(i: int) -> bool:
	return realm_now() >= int(PLANETS[i]["realm"])


## 主城上空的高度上限。2026-11-30 星球改到主城正前方、压得低以后，境界门槛不再按高度卡（那样炼气只能飞 80 米），
## 改成：所有人统一 HUB_CEIL；境界不够的星球外面一圈 LOCK_PAD 的屏障把人挡回去（_physics_process）
func cap() -> float:
	return HUB_CEIL


## 境界不够的星球外面那层屏障的半径（离球心）
static func lock_radius(i: int) -> float:
	return float(PLANETS[i]["r"]) + LOCK_PAD


func _refresh_locks() -> void:
	var r := realm_now()
	if r == _realm_seen:
		return
	_realm_seen = r
	for i in PLANETS.size():
		var pd: Dictionary = PLANETS[i]
		var ok := unlocked(i)
		(_mis[i].material_override as ShaderMaterial).set_shader_parameter("lock", 0.0 if ok else 1.0)
		var need := str(Realm.LIST[int(pd["realm"])]["name"])
		_labels[i].text = "%s\n%s" % [pd["name"], ("%s可往" % need) if ok else ("%s方能飞抵" % need)]
		_labels[i].modulate = Color(1.0, 0.96, 0.86) if ok else Color(0.62, 0.62, 0.68)


func _active() -> bool:
	return hub != null and bool(hub.get("active")) and player != null


func _process(dt: float) -> void:
	if not _active():
		return
	_toast_cd -= dt
	_refresh_locks()
	_sky_by_height()
	var sun := hub.get("_sun") as DirectionalLight3D
	var sdir := sun.global_transform.basis.z if sun != null else Vector3(0.45, 0.55, 0.7)
	for mi in _mis:
		(mi.material_override as ShaderMaterial).set_shader_parameter("sun_dir", sdir)
	if main != null and (bool(main.get("_switching")) or main.get("level") != null):
		return              # 正在跳跃 / 换图
	# 离哪颗（去得了的）最近
	var p := player.global_position
	var best := -1
	var best_d := INF
	for i in PLANETS.size():
		if not unlocked(i):
			continue
		var pd: Dictionary = PLANETS[i]
		var d := p.distance_to(pd["pos"]) - float(pd["r"])
		if d < best_d:
			best_d = d
			best = i
	if main != null:
		_jump_tick(best, best_d)


## 进了 JUMP_D 就叫 main 进图（盖场 + 载入页）
func _jump_tick(best: int, best_d: float) -> void:
	# 换图取消后仍可能留在同一个触发圈，等离开再允许自动进入，避免反复弹出下载页。
	if _entering:
		if bool(main.get("_switching")) or main.get("level") != null:
			return
		_entering = false
	if _jump_from >= 0:
		if best == _jump_from and best_d <= JUMP_D:
			return
		_jump_from = -1
	if best < 0 or best_d > JUMP_D:
		return
	var busy: bool = hub.call("_busy") or bool(hub.get("meditating")) or (hub.has_method("duel_busy") and bool(hub.call("duel_busy")))
	if busy or player.dead:
		return
	var pd: Dictionary = PLANETS[best]
	if String(pd["id"]) != "test" and Profile.in_raid():
		if _toast_cd <= 0.0:
			_toast_cd = 3.0
			hub.call("say", Profile.RAID_LOCK, 2.4)
		return
	if bool(main.get("_switching")) or main.get("level") != null:
		return
	_entering = bool(main.call("enter_from_sky", String(pd["id"])))
	if _entering:
		_jump_from = best
		player.velocity = Vector3.ZERO      # 盖场的那半秒别再往星球里冲


## 天空按镜头高度在「主城」和「宇宙」之间混（写 _space_k、远裁面）：学院大厅的子类 ac_planets.gd 实现（推给昼夜 ac_daynight.space_k）
func _sky_by_height() -> void:
	pass


func space_k() -> float:
	return maxf(_space_k, 0.0)


var cam: CameraRig:
	get:
		return hub.get("cam") if hub != null else null


## 主城开 / 关：关掉（进了关卡 / 试剑台）时跃迁交给 main 收尾；ground_ref 还原、远裁面还原
func on_hub_active(on: bool) -> void:
	_space_k = -1.0
	if on:
		_entering = false
		_frame_sky.call_deferred()
		visible = true
		for lb in _labels:
			lb.visible = true
	if not on:
		_jump_from = -1  # 正常离开大厅后，不把上一趟的触发记录带到回城。
		if player != null:
			player.ground_ref = 0.0
		if cam != null:
			cam.cam.far = 4000.0


## 进主城（开机 / 从关卡回来）时把镜头抬一点：main._place_in_hub 先按默认俯角对准，这里延后一帧改俯仰，
## 一进来就看得见正前方的木兰草原和周围几颗星（玩家之后自己转镜头不受影响）
func _frame_sky() -> void:
	if cam != null and hub != null and bool(hub.get("active")):
		cam.snap(cam.yaw, HUB_PITCH, CameraRig.ZOOM_DEFAULT)


func _physics_process(dt: float) -> void:
	if not _active() or player.dead:
		return
	if _entering:
		return
	# 宇宙里遁速加快：在主角自己移动之后按它的速度再多推一段（宇宙里没有碰撞）
	var sk := space_k()
	if sk > 0.0 and player.velocity.length() > 1.0:
		player.global_position += player.velocity * dt * SPACE_BOOST * sk
	# 境界不够的星球：外面一圈屏障，飞近了推回去并提示
	for i in PLANETS.size():
		if unlocked(i):
			continue
		var pd: Dictionary = PLANETS[i]
		var off := player.global_position - (pd["pos"] as Vector3)
		var lr := lock_radius(i)
		if off.length() < lr:
			var n := off.normalized() if off.length() > 0.01 else Vector3.BACK
			player.global_position = (pd["pos"] as Vector3) + n * lr
			if player.velocity.dot(n) < 0.0:
				player.velocity -= n * player.velocity.dot(n) * 1.6      # 撞上去往回弹一点
			if _toast_cd <= 0.0:
				_toast_cd = 3.0
				hub.call("say", "遁程已尽 · %s方能飞抵%s" % [str(Realm.LIST[int(pd["realm"])]["name"]), str(pd["name"])], 2.4)
	var c := cap()
	var ceil_h: float = float(player.realm.get("ceiling", 0.0))
	if ceil_h > 0.0:
		# 炼气 / 筑基本来有升限（Realm.LIST 的 ceiling，从 ground_ref 起算）：主城里把它抬到遁程那么高，交给主角自己的升限逻辑
		player.ground_ref = (c - ceil_h) if c < INF else 4000.0
	elif c < INF:
		var y := player.global_position.y
		if y > c - 3.0:
			player.velocity.y = minf(player.velocity.y, maxf((c - y) * 2.0, 0.0))
	if c < INF and player.global_position.y > c + 1.0:
		player.global_position.y = c + 1.0

