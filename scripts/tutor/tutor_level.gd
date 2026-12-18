extends Node3D
## 新手教学场（2026-12-08）。用户原话：「当玩家第一次进入游戏的时候，进入一个纯空白的测试场景，前面放一个木桩，先告诉玩家游戏的大致设定，
## 如何游玩，然后指导玩家整个游戏如何进行，如何格斗，刚进来的时候技能全解锁，每个展示ui都会告诉玩家一个武器功能该如何玩，
## 像法诀，传承这种机制，等解锁到了这个模块，再弹出教学，询问玩家是否要进入教学关卡」
##
## 场景：一整片纯白的网格地面 + 白色天空（远处雾化成白），出生点正前方一个木桩（air_foe.gd 的陪练木人：只挨打、不还手，打残了自己回满）。
## 流程：tutor_steps.gd 的一章一步步走 —— 每步先弹一张说明卡（tutor_ui.gd，暂停），info 步点按钮翻页，task 步收起卡片去练，
##   顶上目标条写要做什么 / 做到几次了，手机上要按的那颗按钮外面一圈金光（借 unlock_ui.gd 的引导圈：tutor_tip），做到了自动进下一步。
## 教学中按等级开放全开（Unl.force(9999)），离开时还原。
## 接 main.gd 的关卡契约：exit_requested / spawn_point / spawn_yaw / prewarm / stats_text / raid（null）/ player_died。
## 故意不写 class_name。

signal exit_requested

const Steps := preload("res://scripts/tutor/tutor_steps.gd")
const Store := preload("res://scripts/tutor/tutor_store.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const TutorUI := preload("res://scripts/tutor/tutor_ui.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Sfx := preload("res://scripts/sfx.gd")
const AirFoe := preload("res://scripts/air_foe.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const CgWave := preload("res://scripts/heroes/cg_wave.gd")
const CgClash := preload("res://scripts/heroes/cg_clash.gd")
const KitCg := preload("res://scripts/heroes/kit_canghong2.gd")
const BkHouse := preload("res://scripts/breakable/bk_house.gd")      # 2026-12-14 超能飞行：「撞穿建筑」那一步的房子（可破坏建筑通用组件）

const SPAWN := Vector3(0.0, 0.05, 14.0)
const DUMMY_HOME := Vector3(0.0, 1.25, 6.0)
const RINGS := [Vector3(-7.0, 0.06, 7.0), Vector3(6.0, 0.06, 4.0)]      # 移动那一步依次走进的两个光圈
## 飞行那一步（2026-12-08 第二版，用户：「起飞 + 落地都要作为教学的一轮……飞的光圈路径多加几轮」）：
## 起飞 → 依次穿过半空的四个光环（绕木桩一圈、越飞越高）→ 降落（落到地上才算这一轮做完）
const SKY_PATH := [Vector3(0.0, 6.0, 3.0), Vector3(-10.0, 9.0, -6.0), Vector3(0.0, 12.0, -16.0), Vector3(10.0, 9.0, -6.0)]
const SKY_R := 3.0               # 光环半径（穿环判定再放宽 0.8 米）
const LAND_AT := Vector3(9.0, 0.06, 4.0)     # 地上「降落」光圈（落在哪儿都算，光圈只是指个地方）
## 「加力飞行与撞穿建筑」那一步（2026-12-14 FL-01）：出生点正前方远处摆一栋方块房子（门朝远处，正对着的是一整面墙），
## 起飞、按住「闪」加力、烧着撞穿它。教学场里飞行按 FLY_TIER 这个段位算燃烧 / 撞击（新人自己的段位还撞不穿），耗蓝减半
const HOUSE_AT := Vector3(0.0, 0.0, -48.0)
const FLY_TIER := 4
const FLY_COST := 0.5
const BOUND := 160.0

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null
var chapter := "basic"
var worst_frame_ms := 0.0

var ui: CanvasLayer
var dummy: AirFoe
var steps: Array = []
var idx := -1
var finished := false            # 这一章走完了（留下练习中）
var step_log: Array = []         # 自检：[步骤 id, 用时]
var auto := false                # 自检：卡片自动点继续

var _env: Environment
var _we: WorldEnvironment
var _floor: StaticBody3D
var _ring: Node3D
var _sky_rings: Array[MeshInstance3D] = []
var _sky_i := 0                  # 下一个要穿的光环
var _fly_last := Vector3.INF     # 上一帧主角的位置（穿环按这一帧走过的线段算，飞得快也漏不掉）
var _landed := false
var _fly_on := false
var _house: Node3D = null        # 「撞穿建筑」那一步的房子（那一步开练才摆出来）
var _ram0 := 0                   # 开练时已经撞穿过几次（player.flight.stat.rams）
var _burned := false             # 这一步里加力烧起来过
var _step: Dictionary = {}
var _practice := false           # 卡片收起、正在练
var _n := 0
var _done_t := -1.0              # >= 0：这一步做到了，倒计时进下一步
var _cine_wait := 0.0
var _t := 0.0
var _started := false
var _step_t := 0.0
var _ring_i := 0
var _yaw_last := 0.0
var _yaw_acc := 0.0
var _dash_was := false
var _dash_n := 0
var _guard_acc := 0.0
var _skill_set := {}
var _fj0 := 0
var _prev_force := -1
var _confirm := ""               # 正在问的事（"skip"）
var _old_far := 4000.0
## 录示范小视频（tutor_clip.gd 设）：不弹卡、不走步骤，场子和木桩照常
var film := false
var _clash_cd := 0.0             # 对波那一步：木桩下一次蓄力的倒计时
var _clash_chg := -1.0           # 木桩蓄力还剩多久（< 0 = 没在蓄）
var _clash_on := false           # 你放蓄力刀光时木桩还一道（clash_arm）
var _clash0 := 0                 # 开练时对冲过几回（cg_clash.played）
var _clash_won := false
var _spar := false               # 实战那一步：木桩开着 AI 还手
var _spar_won := false
var _dead_t := 0.0


func spawn_point() -> Vector3:
	return SPAWN


func spawn_yaw() -> float:
	return 0.0


func scene_bounds() -> Array:
	return [Vector3.ZERO, BOUND, 120.0]


var _local_training := false


func _ready() -> void:
	# 旧单机场不能替联机开练习物件或强制解锁；防止误实例化绕过正式房间。
	if Profile.is_remote():
		set_process(false)
		return
	_local_training = true
	steps = Steps.chapter(chapter)
	_prev_force = Unl._forced()
	Unl.force(9999)      # 教学中神通全开
	if player != null and player.fruit != null:
		player.fruit.set("tutor_open", true)     # 传承四招也不看熟练
	_build_env()
	_build_ground()
	_build_dummy()
	_build_marks()
	ui = TutorUI.new()
	ui.name = "TutorUI"
	add_child(ui)
	ui.set("player", player)
	var m := get_parent()
	ui.set("touch", m != null and m.get("touch") != null)
	ui.set("touch_ctl", m.get("touch") if m != null else null)
	ui.connect("card_done", _on_card)
	ui.connect("skip_pressed", _on_skip)
	ui.connect("goal_pressed", _on_goal_tap)
	if player != null:
		if chapter != "inherit" and player.has_method("set_weapon"):
			player.set_weapon("fist", true, true)      # 从拳开始教（换兵器那一步换剑 / 法诀）
		player.melee.combat_event.connect(_on_evt)
		player.bound = BOUND
		player.ground_ref = 0.0
		if player.flight != null:
			player.flight.tier_as = FLY_TIER      # 教学中神通全开：燃烧 / 撞穿按高段位给新人看
			player.flight.cost_k = FLY_COST
	if cam != null:
		cam.floor_fn = func(_x: float, _z: float) -> float: return 0.0
		cam.occl_fn = Callable()
		_old_far = cam.cam.far
		cam.cam.far = 900.0
	auto = OS.get_cmdline_user_args().has("--tutor-auto")


func _exit_tree() -> void:
	if not _local_training:
		return
	Unl.force(_prev_force)
	clash_arm(false)
	if player != null and is_instance_valid(player):
		if player.melee.combat_event.is_connected(_on_evt):
			player.melee.combat_event.disconnect(_on_evt)
		player.bound = Player.BOUND
		player.ground_ref = 0.0
		if player.flight != null:
			player.flight.tier_as = -1
			player.flight.cost_k = 1.0
		if player.fruit != null:
			player.fruit.set("tutor_open", false)
	if cam != null and is_instance_valid(cam):
		cam.floor_fn = Callable()
		cam.cam.far = _old_far
	if ui != null and is_instance_valid(ui) and bool(ui.call("is_open")):
		ui.call("close_card", true)
	var tc: Variant = get_parent().get("touch") if get_parent() != null else null
	if tc != null and is_instance_valid(tc):
		tc.set("tip_btn", "")
		tc.set("blocked", false)


# ====================================================================
# 场景
# ====================================================================

## 2026-12-08 用户：「测试场景的光照有问题，你直接复用之前的测试关卡即可，只是场景要空白的，不要东西即可」——
## 环境 / 太阳 / 网格地面全照老的灰色测试大厅（test_hall.gd，主城里的试剑台）：同一个 make_env / make_sun / 网格材质，
## 只是不摆它那些尺度方块、长廊、方碑、剑冢；场里只有出生圆台和木桩。
func _build_env() -> void:
	_we = WorldEnvironment.new()
	_env = TestHall.make_env()
	_we.environment = _env
	add_child(_we)
	add_child(TestHall.make_sun())


func _build_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(TestHall.HALF * 2.0, TestHall.HALF * 2.0)
	var gi := MeshInstance3D.new()
	gi.name = "Ground"
	gi.mesh = pm
	gi.material_override = TestHall._grid_mat(Color(0.3, 0.31, 0.33), Color(0.82, 0.84, 0.87), 0.6)
	add_child(gi)
	_floor = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	_floor.add_child(cs)
	add_child(_floor)
	# 出生点圆台（同试剑台那块）+ 木桩底下一截木桩（只是摆设，没有碰撞）
	var pad := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 3.0
	cy.bottom_radius = 3.2
	cy.height = 0.06
	cy.radial_segments = 48
	pad.mesh = cy
	pad.material_override = MeshLib.std_mat(Color(0.62, 0.63, 0.65), 0.7)
	pad.position = Vector3(SPAWN.x, 0.03, SPAWN.z)
	add_child(pad)
	var post := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.28
	pc.bottom_radius = 0.36
	pc.height = 0.9
	post.mesh = pc
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.4, 0.25)
	wood.roughness = 0.9
	post.material_override = wood
	post.position = Vector3(DUMMY_HOME.x, 0.45, DUMMY_HOME.z)
	add_child(post)
	var base := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.9
	bc.bottom_radius = 1.0
	bc.height = 0.12
	base.mesh = bc
	base.material_override = wood
	base.position = Vector3(DUMMY_HOME.x, 0.06, DUMMY_HOME.z)
	add_child(base)


func _build_dummy() -> void:
	dummy = AirFoe.new()
	dummy.player = player
	dummy.display_name = "木桩"
	dummy.ai_enabled = false
	dummy.style = 1
	dummy.hp_max = _dummy_hp()
	dummy.position = DUMMY_HOME
	add_child(dummy)


func _dummy_hp() -> float:
	var d := 18.0
	if player != null and player.realm.has("dmg"):
		d = float(player.realm["dmg"])
	return maxf(d * 120.0, 2000.0)


func _gold_mat(a := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.74, 0.12, a)
	if a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_marks() -> void:
	# 地上的金色光圈（一圈环 + 一道淡淡的光柱 + 「走到这里」）
	_ring = Node3D.new()
	_ring.name = "GoalRing"
	var tor := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.55
	tm.outer_radius = 1.9
	tm.rings = 48
	tor.mesh = tm
	tor.scale = Vector3(1.0, 0.12, 1.0)
	tor.material_override = _gold_mat()
	tor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(tor)
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 1.7
	bm.bottom_radius = 1.7
	bm.height = 6.0
	bm.cap_top = false
	bm.cap_bottom = false
	beam.mesh = bm
	beam.position.y = 3.0
	beam.material_override = _gold_mat(0.16)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(beam)
	var lab := Label3D.new()
	lab.text = "走到这里"
	lab.font = Vfx.font if Vfx.font != null else font
	lab.font_size = 64
	lab.pixel_size = 0.008
	lab.outline_size = 12
	lab.modulate = Color(1.0, 0.8, 0.25)
	lab.outline_modulate = Color(0.15, 0.1, 0.02, 0.9)
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.position.y = 3.4
	_ring.add_child(lab)
	_ring.visible = false
	add_child(_ring)
	# 半空的一串光环（飞行那一步）：每个环面朝飞行路线的走向
	for i in SKY_PATH.size():
		var mi := MeshInstance3D.new()
		var st := TorusMesh.new()
		st.inner_radius = SKY_R - 0.42
		st.outer_radius = SKY_R
		st.rings = 48
		mi.mesh = st
		var prev: Vector3 = SPAWN + Vector3.UP * 3.0 if i == 0 else SKY_PATH[i - 1]
		var nxt: Vector3 = SKY_PATH[i + 1] if i + 1 < SKY_PATH.size() else LAND_AT + Vector3.UP * 4.0
		var tan := (nxt - prev).normalized()
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, tan)), SKY_PATH[i])
		mi.material_override = _gold_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_sky_rings.append(mi)


## 飞行那一步的光环：on = 从第一个开始全亮出来（下一个要穿的闪、后面的淡）
func fly_marks(on: bool) -> void:
	_sky_i = 0
	_landed = false
	_fly_on = on
	_fly_last = Vector3.INF
	for mi in _sky_rings:
		mi.visible = on
	_ring.visible = false
	_fly_tint()


func _fly_tint() -> void:
	for i in _sky_rings.size():
		var mi := _sky_rings[i]
		mi.visible = mi.visible and i >= _sky_i
		mi.material_override = _gold_mat(1.0 if i == _sky_i else 0.4)
	if _fly_on and _sky_i >= _sky_rings.size():
		_ring.position = LAND_AT
		_ring_label("降落")
		_ring.visible = true


func _ring_label(t: String) -> void:
	for c in _ring.get_children():
		if c is Label3D:
			(c as Label3D).text = t
			(c as Label3D).visible = not film      # 示范片里不出字（用户：「视频上面不要文字描述」）


## 「撞穿建筑」那一步的房子：on = 摆出来（已经在的话复原），off = 收掉
func house_on(on: bool) -> void:
	if not on:
		if _house != null and is_instance_valid(_house):
			_house.queue_free()
		_house = null
		return
	if _house != null and is_instance_valid(_house):
		_house.call("restore")
		return
	_house = BkHouse.new()
	_house.call("setup", {"dims": Vector3i(9, 6, 7), "cell": 1.5, "tough": 0.8, "respawn": 7.0})
	_house.name = "RamHouse"
	_house.position = HOUSE_AT
	_house.rotation.y = PI      # 门转到背面：从出生点飞过去正对的是一整面墙
	add_child(_house)


## 穿环：这一帧走过的线段离环心够近（飞得快一帧几米也漏不掉）；跳着穿了后面的也算
func _fly_tick() -> void:
	var c := player.center()
	if _fly_last == Vector3.INF:
		_fly_last = c
	for j in range(_sky_i, SKY_PATH.size()):
		var r: Vector3 = SKY_PATH[j]
		var ab := c - _fly_last
		var t := clampf((r - _fly_last).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if (_fly_last + ab * t).distance_to(r) < SKY_R + 0.8:
			_sky_i = j + 1
			Sfx.play("pickup", -4.0, 1.0 + 0.08 * float(j))
			Vfx.space_ring(r, SKY_R * 1.4, Color(1.0, 0.8, 0.3), 0.4, 0.05)
			_fly_tint()
			break
	_fly_last = c
	if _sky_i >= SKY_PATH.size() and not _landed and player.st == Player.St.GROUND and player.is_on_floor():
		_landed = true


# ====================================================================
# main 的关卡契约
# ====================================================================

func prewarm() -> float:
	await get_tree().process_frame
	await get_tree().process_frame
	return 0.0


func stats_text() -> String:
	return "新手教学场：%s 第 %d / %d 步" % [chapter, idx + 1, steps.size()]


func player_died() -> void:
	await get_tree().create_timer(1.2, true, false, true).timeout
	if not is_inside_tree() or player == null:
		return
	player.force_ground()
	player.revive()
	player.global_position = SPAWN
	player.velocity = Vector3.ZERO


## unlock_ui.gd 每帧问：手机上圈哪颗按钮（{} = 不圈）
func tutor_tip() -> Dictionary:
	if not _practice or _done_t >= 0.0 or _step.is_empty():
		return {}
	var b := str(_step.get("ring", ""))
	if b == "":
		return {}
	return {"btn": b, "tip": str(_step.get("goal", ""))}


# ====================================================================
# 流程
# ====================================================================

func _process(dt: float) -> void:
	_t += dt
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0) if _t > 2.0 else 0.0
	if dummy != null and is_instance_valid(dummy):
		if not dummy.is_alive():
			_dead_t += dt
		else:
			_dead_t = 0.0
		if dummy.hp < dummy.hp_max * 0.25 and dummy.is_alive() and not _spar:
			dummy.hp = dummy.hp_max
		elif not dummy.is_alive() and _t > 1.0 and (_dead_t > 1.6 or not _spar):
			if _spar:
				_spar_won = true      # 实战：打倒了（倒地那一下看完再扶起来）
				_spar_off()
			dummy.demo_reset(DUMMY_HOME)
	if _ring.visible:
		_ring.rotation.y += dt * 0.8
		var k := 1.0 + 0.06 * sin(_t * 4.0)
		(_ring.get_child(0) as Node3D).scale = Vector3(k, 0.12, k)
	if _sky_i < _sky_rings.size() and _sky_rings[_sky_i].visible:
		var k2 := 1.0 + 0.07 * sin(_t * 6.0)
		var mi := _sky_rings[_sky_i]
		mi.transform.basis = mi.transform.basis.orthonormalized().scaled(Vector3(k2, k2, k2))
	if film and _fly_on:
		_fly_tick()      # 录示范片：步骤流程关着，穿环 / 降落光圈照样走
	if film:
		return
	var m := get_parent()
	if not _started:
		# 等进场的黑幕揭开再弹第一张卡
		if _t > 0.9 and m != null and not bool(m.get("_switching")):
			_started = true
			_next()
		return
	if not _practice or player == null:
		return
	_step_t += dt
	if _done_t >= 0.0:
		_done_t -= dt
		# 终结技 / 觉醒的演出镜头（带上下黑边）还在走：等它收完再弹下一张卡，不然卡片一暂停黑边就冻在屏幕上（最多多等 5 秒）
		if _done_t < 0.0 and cam != null and cam.cine_k > 0.001 and _cine_wait < 5.0:
			_cine_wait += dt
			_done_t = 0.35
			return
		if _done_t < 0.0:
			_cine_wait = 0.0
			_next()
		return
	if str(_step.get("check", "")) == "clash":
		_drive_clash(dt)
	var need := int(_step.get("need", 1))
	var n := _check(str(_step.get("check", "")), dt)
	if n != _n:
		if n > _n and need > 1:
			Sfx.play("chip", -6.0, 1.2)
		_n = n
	ui.call("show_goal", str(_step.get("badge", "")), _goal_text(), mini(_n, need), need)
	if _n >= need:
		_complete()


func _goal_text() -> String:
	var touch := bool(ui.get("touch"))
	var w := str(_step.get("weapon", ""))
	if w != "" and player.weapon != w:
		var wn := HeroDefs.weapon_name(w)
		var key := str(HeroDefs.weapon(w).get("key", ""))
		return ("先换回%s（点「换」）" % wn) if touch else ("先按 %s 换回%s" % [key, wn])
	if bool(_step.get("air", false)) and player.st != Player.St.AIR:
		return "先点「攻」腾空进入空战" if touch else "先按 J 腾空进入空战"
	if str(_step.get("check", "")) == "inh_skill" and player.fruit != null and not bool(player.fruit.get("active")):
		return "变身结束了：再吃一次传承（「果」）" if touch else "变身结束了：按 X 再吃一次传承"
	if str(_step.get("check", "")) == "fly":
		if _sky_i >= SKY_PATH.size():
			return "最后一步：降落（点「落」）" if touch else "最后一步：再按 F 降落"
		if player.st == Player.St.GROUND:
			return ("先起飞：按住「%s」" % ("飞" if player.is_light_mode() else "跳")) if touch else "先按 F 起飞"
		return "抬头往前飞，穿过闪着的光环（%d / %d）" % [_sky_i + 1, SKY_PATH.size()]
	if str(_step.get("check", "")) == "ram":
		if player.st == Player.St.GROUND:
			return ("先起飞：按住「%s」" % ("飞" if player.is_light_mode() else "跳")) if touch else "先按 F 起飞"
		if not _burned:
			return "朝前面那栋房子飞，按住「闪」不放：加力" if touch else "朝前面那栋房子飞，按住 Shift 不放：加力"
		return "烧起来了：对准房子撞过去"
	if not touch and _step.has("goal_pc"):
		return str(_step["goal_pc"])
	return str(_step.get("goal", ""))


func _complete() -> void:
	_spar_off()
	clash_arm(false)
	ui.call("goal_done")
	Sfx.play("ui_step_done", -5.0)
	step_log.append([str(_step.get("id", "")), snappedf(_step_t, 0.1)])
	print("[tutor] 完成 %s（%.1fs）" % [str(_step.get("id", "")), _step_t])
	_done_t = 1.1
	_ring.visible = false
	_fly_on = false
	for mi in _sky_rings:
		mi.visible = false


## 下一步：弹它的说明卡
func _next() -> void:
	idx += 1
	house_on(false)
	_practice = false
	_done_t = -1.0
	if idx >= steps.size():
		_finish("hub")
		return
	_step = steps[idx]
	_show_step_card()


func _show_step_card(resume := false) -> void:
	var kind := str(_step.get("kind", "info"))
	var buttons: Array = []
	if bool(_step.get("end", false)):
		buttons = [["留下练习", "stay", false], ["回到主城", "hub", true]]
	elif resume:
		buttons = [["继续练习", "resume", true]]
	elif kind == "task":
		buttons = [["开始练习", "go", true]]
	else:
		buttons = [["下一步", "go", true]]
	ui.call("hide_goal")
	ui.call("show_skip", false)
	ui.call("show_card", _step, idx, steps.size(), buttons, player.realm_idx if player != null else 0)
	if auto:
		_auto_press(buttons)


## 自检：等一下自动点主按钮
func _auto_press(buttons: Array) -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	if not is_inside_tree() or not bool(ui.call("is_open")):
		return
	var act := ""
	for b: Array in buttons:
		if b.size() > 2 and bool(b[2]):
			act = str(b[1])
	_on_card(act)


func _on_card(act: String) -> void:
	if _confirm == "skip":
		_confirm = ""
		ui.call("close_card")
		if act == "yes":
			_finish("skip")
		else:
			_resume_after_confirm()
		return
	ui.call("close_card")
	match act:
		"go":
			if str(_step.get("kind", "")) == "task":
				_begin_task()
			else:
				_next()
		"resume":
			_practice = true
			_want_weapon()
			_show_hud()
		"stay":
			finished = true
			Sfx.play("ui_lesson_done", -4.0)
			_mark_done()
			_practice = false
			ui.call("hide_goal")
			ui.set("skip_text", "回到主城")
			ui.call("show_skip", true)
		"hub":
			_finish("hub")


func _resume_after_confirm() -> void:
	if finished:
		ui.call("show_skip", true)
	elif _practice:
		_show_hud()
	else:
		_show_step_card()


func _show_hud() -> void:
	ui.call("show_skip", true)
	ui.call("show_goal", str(_step.get("badge", "")), _goal_text(), mini(_n, int(_step.get("need", 1))), int(_step.get("need", 1)))


func _on_goal_tap() -> void:
	if _practice and _done_t < 0.0 and not bool(ui.call("is_open")):
		_show_step_card(true)


func _on_skip() -> void:
	if bool(ui.call("is_open")):
		return
	if finished:
		_finish("hub")
		return
	_confirm = "skip"
	ui.call("hide_goal")
	ui.call("show_skip", false)
	ui.call("show_card", {"badge": "?", "title": "跳过教学？", "sub": "", "pic": "loop",
		"rows": [{"t": "跳过后直接去主城"}, {"t": "之后在主城「境界」页里能再进来", "hi": true}],
		"desc": ""}, 0, 0, [["继续教学", "no", false], ["跳过", "yes", true]], 0)


func _mark_done() -> void:
	Store.set_state(chapter, 2)
	if chapter == "basic":
		Store.set_state("guide", 1)      # 回主城后引着去第一颗星球（tutor_guide.gd；已经引完的不会退回 1）


## 离开：skip 跳过 / hub 学完回主城
func _finish(why: String) -> void:
	_spar_off()
	clash_arm(false)
	_practice = false
	_mark_done()
	print("[tutor] 离开教学场（%s）：%s" % [why, str(step_log)])
	ui.call("hide_goal")
	ui.call("show_skip", false)
	exit_requested.emit()


# ====================================================================
# 练习：开始 + 判定
# ====================================================================

func _begin_task() -> void:
	_practice = true
	_n = 0
	_step_t = 0.0
	_skill_set.clear()
	_guard_acc = 0.0
	_yaw_acc = 0.0
	_yaw_last = cam.yaw if cam != null else 0.0
	_dash_was = player.is_dashing()
	_dash_n = 0
	_want_weapon()
	# 上一步把木桩打飞到远处了（挑月 / 抡摔 / 拳的技能）：开练前先让它回到原位，不然这一步打不着
	if dummy != null and is_instance_valid(dummy) and dummy.is_alive() and dummy.global_position.distance_to(DUMMY_HOME) > 3.0:
		dummy.demo_reset(DUMMY_HOME)
	var chk := str(_step.get("check", ""))
	match chk:
		"clash":
			_clash_won = false
			_clash0 = CgClash.played
			clash_arm(true)
		"spar":
			_spar_on()
		"ring":
			_ring_i = 0
			_place_ring()
		"fly":
			fly_marks(true)
		"ram":
			house_on(true)
			_ram0 = int(player.flight.stat["rams"])
			_burned = false
			_ring.position = HOUSE_AT + Vector3(0.0, 0.06, 10.0)
			_ring_label("撞穿这栋房子")
			_ring.visible = true
		"awaken", "finisher":
			player.air.awaken = 100.0
		"fj_cast":
			_fj0 = int(player.fajue.get("casts")) if player.fajue != null else 0
		"eat":
			var fr: Node = player.fruit
			if fr != null:
				fr.set("cd_t", 0.0)
				fr.set("weak_t", 0.0)
		"weapon", "fj_weapon":
			pass
	if chk == "eat" and not _can_eat_ever():
		# 没有本命传承：这一步做不了，直接说明一下跳过
		ui.call("show_goal", "果", "你还没有本命传承：去主城「启灵」抽一枚", 0, 1)
		_n = 1
		_complete()
		_done_t = 2.4
		return
	if chk == "inh_skill" and (player.fruit == null or not bool(player.fruit.get("active"))):
		if not _can_eat_ever():
			_n = 2
			_complete()
			return
	_show_hud()


## 这一步讲哪把兵器就换到哪把（剑招那一步手里却是拳，卡上的招名和练的都会对不上）
func _want_weapon() -> void:
	var w := str(_step.get("weapon", ""))
	if w != "" and player.weapon != w and player.has_method("set_weapon"):
		player.set_weapon(w, false, true)


## 对波那一步（剑蓄力刀光对冲，2026-12-08 用户更正：「我说的飞剑对波……是剑武器蓄力后的」）：
## 木桩隔一会儿蓄力（身上一圈光往里收）、朝你放一道刀光（只画不伤人，碰到你自己炸掉）；
## 你放出蓄力刀光的那一帧（Vfx.root 上新挂了一道 skip = 你的 cg_wave），它立刻迎面还一道一样强的（同蓄力、同觉醒）——
## 实战里要两边恰好同时、强度差不超过两成才对得上，教学里放宽成保证对上。对上了 cg_clash.played 加一 = 过。
const FOE_COL := Color(1.0, 0.5, 0.32)
const FOE_CHG := 1.3             # 木桩蓄力多久才放
const FOE_AHEAD := 1.5           # 还的那道至少生在你那道前头这么远（贴脸放的时候）


func clash_arm(on: bool) -> void:
	_clash_on = on
	_clash_chg = -1.0
	_clash_cd = 1.0
	var r: Node3D = Vfx.root
	if r == null or not is_instance_valid(r):
		return
	if on and not r.child_entered_tree.is_connected(_on_fx_child):
		r.child_entered_tree.connect(_on_fx_child)
	elif not on and r.child_entered_tree.is_connected(_on_fx_child):
		r.child_entered_tree.disconnect(_on_fx_child)


func _on_fx_child(n: Node) -> void:
	if not _clash_on or n.get_script() != CgWave or float(n.get("clash_k")) < 0.0 or n.get("skip") != player:
		return
	# 出手那一刻人在哪（这一帧之后苍鸿会把人往前送 2.5 米，贴脸放的会被送过木桩，所以现在就记下）
	_foe_wave.call_deferred(n, player.center())


## 迎面还一道（pw = 你放的那道；null = 木桩自己蓄满了先放；src = 你出手时站的地方）
func _foe_wave(pw: Node3D, src := Vector3.INF) -> void:
	if dummy == null or not is_instance_valid(dummy) or not dummy.is_alive():
		return
	var c: Vector3 = dummy.center()
	var k := 0.8
	var aw := false
	var d: Vector3
	if pw != null:
		if not is_instance_valid(pw) or bool(pw.get("held")):
			return
		var pd: Vector3 = pw.get("dir")
		# 你那道没朝着木桩去（背对着放的 / 离得太远）：不还。从你出手时站的地方量 —— 刀光生在人身前 1.6 米，
		# 贴着木桩放（剑一按攻会先吸上去打一下，接着蓄）那道一出手就在木桩上 / 过了木桩，从刀光量就成了「背对着」（2026-12-17 修）
		var to := c - (src if src.is_finite() else pw.global_position)
		if to.length() > 60.0 or to.normalized().dot(pd) < 0.7:
			return
		k = float(pw.get("clash_k"))
		aw = bool(pw.get("aw"))
		d = -pd
		# 已经有一道它的刀光迎面飞着、还在你那道前头：把那道的强度对齐就够了，不再多放（已经擦肩过去的不算）
		for o: Node in get_tree().get_nodes_in_group(CgWave.CLASH_GROUP):
			if o != pw and is_instance_valid(o) and o.get("skip") == null and bool(o.get("aw")) == aw and not bool(o.get("held")) \
					and (o.get("dir") as Vector3).dot(pd) < -0.5 and ((o as Node3D).global_position - pw.global_position).dot(pd) > 0.5:
				o.set("clash_k", k)
				return
	else:
		d = (player.center() - c).normalized()
	var from := c + d * 1.6
	if pw != null:
		# 贴脸放的：你那道已经到木桩跟前 / 穿过去了，照常从木桩身前放就和它擦肩而过（cg_wave 只认还在前头、迎面来的）——
		# 挪到你那道正前方一点，一出手就顶上
		var ahead := (from - pw.global_position).dot(-d)
		if ahead < FOE_AHEAD:
			from += -d * (FOE_AHEAD - ahead)
	var sw: Vector3 = KitCg.cs_swing(d, "fwd")
	KitCg.cs_fx(from, d, sw, k, aw, FOE_COL)
	KitCg.cs_wave(from, d, sw, k, aw, FOE_COL, null, Callable())
	Sfx.play("swing_heavy", -4.0, 0.9)
	_clash_chg = -1.0
	_clash_cd = 2.4


## 木桩自己的节奏：歇一会儿 → 蓄力 FOE_CHG 秒（光往里收）→ 放一道
func _drive_clash(dt: float) -> void:
	if _clash_won or dummy == null or not dummy.is_alive():
		return
	if CgClash.played > _clash0:
		_clash_won = true
		return
	if player.st != Player.St.AIR or player.weapon != "sword" or player.center().distance_to(dummy.center()) > 40.0:
		_clash_chg = -1.0
		_clash_cd = maxf(_clash_cd, 1.0)
		return
	if _clash_chg >= 0.0:
		_clash_chg -= dt
		if _clash_chg < 0.0:
			_foe_wave(null)
		return
	_clash_cd -= dt
	if _clash_cd > 0.0:
		return
	foe_charge()


## 木桩开始蓄力（示范片也调）：FOE_CHG 秒后自己放；你先放了它就立刻还
func foe_charge() -> void:
	_clash_chg = FOE_CHG
	Vfx.cast_charge(dummy.center(), FOE_COL, FOE_CHG)
	Sfx.play("ascend", -10.0, 1.4)
	# 一圈光收一下太淡（小窗里看不出它在蓄）：蓄力期间每 0.3 秒收一圈、身上的星芒一下比一下亮
	for i in 4:
		get_tree().create_timer(0.3 * float(i + 1), false).timeout.connect(_charge_pulse.bind(i))


func _charge_pulse(i: int) -> void:
	if _clash_chg < 0.0 or dummy == null or not is_instance_valid(dummy) or not dummy.is_alive():
		return
	var c: Vector3 = dummy.center()
	Vfx.cast_charge(c, FOE_COL, 0.32)
	Vfx.glint(c, Color.WHITE.lerp(FOE_COL, 0.5), 0.7 + 0.35 * float(i))
	Vfx.flash_light(c, FOE_COL, 1.0 + 0.5 * float(i), 5.0, 0.25)


## 实战：木桩开 AI 还手（下手轻、水平低、气血少），打倒算过
func _spar_on() -> void:
	_spar = true
	_spar_won = false
	var d := float(player.realm["dmg"]) if player.realm.has("dmg") else 18.0
	dummy.hp_max = maxf(d * 11.0, 180.0)      # 新手一分钟内能打倒
	dummy.skill = 0.3
	dummy.dmg_mul = 0.3
	dummy.ai_enabled = true
	dummy.demo_reset(DUMMY_HOME)


func _spar_off() -> void:
	if not _spar:
		return
	_spar = false
	if dummy == null or not is_instance_valid(dummy):
		return
	dummy.ai_enabled = false
	dummy.dmg_mul = 1.0
	dummy.skill = -1.0
	dummy.hp_max = _dummy_hp()
	if dummy.is_alive():
		dummy.demo_reset(DUMMY_HOME)


func _can_eat_ever() -> bool:
	var fr: Node = player.fruit
	return fr != null and str(fr.call("equipped_id")) != ""


func _place_ring() -> void:
	_ring.position = RINGS[clampi(_ring_i, 0, RINGS.size() - 1)]
	_ring_label("走到这里")
	_ring.visible = true


func _on_evt(kind: String, info: Dictionary) -> void:
	if not _practice or _done_t >= 0.0:
		return
	if kind != "air_skill":
		return
	var i := int(info.get("idx", -1))
	match str(_step.get("check", "")):
		"skills":
			_skill_set[i] = true
		"sword":
			if player.weapon == "sword":
				_skill_set[i] = true
		"finisher":
			if i == 3 and player.air.awake_t > 0.0:
				_skill_set[i] = true
		"inh_skill":
			if player.fruit != null and bool(player.fruit.get("active")):
				_skill_set[i] = true


func _check(chk: String, dt: float) -> int:
	var a := player.air
	match chk:
		"ring":
			var p := player.global_position
			var r: Vector3 = RINGS[clampi(_ring_i, 0, RINGS.size() - 1)]
			if Vector2(p.x - r.x, p.z - r.z).length() < 2.2 and p.y < 3.0:
				_ring_i += 1
				Sfx.play("pickup", -4.0, 1.1)
				if _ring_i < RINGS.size():
					_place_ring()
				else:
					_ring.visible = false
			return _ring_i
		"look":
			if cam != null:
				_yaw_acc += absf(wrapf(cam.yaw - _yaw_last, -PI, PI))
				_yaw_last = cam.yaw
			return 1 if _yaw_acc >= TAU * 0.75 else 0
		"fly":
			_fly_tick()
			return _sky_i + (1 if _landed else 0)
		"ram":
			# 加力烧起来算一下，撞穿房子再算一下（没加力、靠巡航速度撞穿的也认）
			var fl := player.flight
			var rammed := int(fl.stat["rams"]) > _ram0
			if rammed or (fl.burn and fl.heat >= 0.3):
				_burned = true
			return (1 if _burned else 0) + (1 if rammed else 0)
		"dash":
			var d := player.is_dashing()
			if d and not _dash_was:
				_dash_n += 1
			_dash_was = d
			return _dash_n
		"combo":
			return maxi(_n, mini(a.combo, int(_step.get("need", 5))))
		"derive":
			# 摇杆派生（挑月 / 坠星 / 绕身击）+ 贴身后拉的擒拿抡摔，打出几种算几种
			if a.state == a.A.THROW:
				_skill_set["throw"] = true
			elif a.state == a.A.ATTACK and (a.get("_derive") as Dictionary).values().has(a.move_id):
				_skill_set[a.move_id] = true
			return _skill_set.size()
		"clash":
			return 1 if _clash_won else 0
		"spar":
			return 1 if _spar_won else 0
		"smash":
			return 1 if a.state == a.A.SMASH else _n
		"guard":
			# 按住护体 0.7 秒后（没人在打自己）会转成聚气：两样都算「按住护体」
			if a.state == a.A.GUARD or (a.state == a.A.GATHER and bool(a.get("guard_held"))):
				_guard_acc += dt
			return 1 if _guard_acc >= 1.2 else 0
		"skills", "sword":
			return _skill_set.size()
		"inh_skill":
			# 变身时间到了：冷却 / 虚弱清掉，让人马上能再吃（目标条会提示先吃）
			var fr: Node = player.fruit
			if fr != null and not bool(fr.get("active")):
				fr.set("cd_t", 0.0)
				fr.set("weak_t", 0.0)
			return _skill_set.size()
		"weapon":
			return 1 if player.weapon == "sword" else 0
		"awaken":
			if a.awake_t <= 0.0:
				a.awaken = 100.0
			return 1 if a.awake_t > 0.0 else 0
		"finisher":
			if a.awake_t <= 0.0 and _skill_set.is_empty():
				a.awaken = 100.0
			return _skill_set.size()
		"fj_weapon":
			return 1 if player.weapon == "fajue" else 0
		"fj_cast":
			return (int(player.fajue.get("casts")) - _fj0) if player.fajue != null else 0
		"eat":
			return 1 if player.fruit != null and bool(player.fruit.get("active")) else 0
	return 0
