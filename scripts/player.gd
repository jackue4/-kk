class_name Player
extends CharacterBody3D
## 角色控制：地面移动/跳跃、境界切换、飞行状态机。
## 【2026-12-17 用户】F 超能飞行不再是人人都有的通用能力：键盘 F / 触屏「飞」/ 低段位二段跳起飞这几个入口都注释掉了，
## 以后挂到某个技能系统下面再接（接的时候调 toggle_flight()）。下面飞行相关的说明和代码原样保留。
## 空战不受影响：空格 / 「攻」腾空空战、Shift 长按冲刺（速度随段位，见 _ground / _air / air_melee 的 DASH）、短按闪避（人形残影，见 blink）。
## 【2026-12-14 超能飞行（FL-01，设计 _tasks/flight/DESIGN.md）】主题改成超能学院后，飞行不再是御剑 / 遁光：
## 哪个段位都是人自己飞（超人式：举拳冲天起飞，整身朝飞行方向趴平，拐弯侧倾），有惯性、长按「闪」加力、要耗蓝，
## 飞快了身周烧起「冲破大气层」的激波罩（段位越高、越快越旺），共鸣者起高速能撞穿建筑 —— 都在 scripts/flight/fl_ctl.gd。
## 这里只留状态机和接线：toggle_flight / _takeoff / _fly / _air_to_fly / flight_drop。dun_active 是「高速机动中」的玩法标志
## （怪不索敌、打不中、飞剑收起）。
## 【2026-12-14 FL-03】老的「化作光剑冲刺」整套删了（光剑本体 / 丝线 / 伴飞剑影 / 脚下飞剑 / 人形 ↔ 光剑过渡 / 沿途残影）：
## 哪个段位、地面还是空中，闪现都是人形音爆突进（fl_ctl.gd 的 dash_burst / dash_trail）。
## 飞行方向完全跟随镜头：W 朝镜头所看方向飞，低头下降、抬头上升，没有单独的升降键。
## Shift（「闪」）：短按闪现、长按加力 / 疾行。闪现沿移动方向冲过段位表里的闪现距离，地面（闪避，短、全程无敌）与空中都可用。
## 空战：地面按空格直接腾空（飞行悬停时按空格也能切入），跟随镜头飞，
## 攻击键是近身拳脚 + 飞剑随击、连段打满把人击飞、击飞后再按追身（见 air_melee.gd）；
## 飞剑 / 法术是技能键（air_caster.gd）；飞到地面 / 平台上即落地，回到地面状态。
## R 大罡剑阵（见 gate_array.gd）：演出期间原地定身、不接受移动 / 攻击 / 闪现 / 起飞输入。
## 俯冲砸地（飞行中按 F）：DIVE 状态——空中一顿蓄势，头朝下急坠（越落越快），砸地的手感 / 画面 / 伤害在 fl_impact.gd。
## 移动放在 _process 里做，和相机/拖尾同帧更新，高速下不抖。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
signal realm_changed(idx: int)
signal dun_changed(active: bool)
signal realm_ascended(idx: int)  # 升阶（境界往上走）时才发：HUD 右侧题字
signal hero_changed(id: String)  # 2026-11-24 英雄系统：换了英雄（"" = 英雄系统关掉，回到按境界的老规矩）
signal weapon_changed(id: String)  # 2026-12-03 一个主角 + 三把武器：手里换了武器（fist / sword / fajue）

enum St { GROUND, TAKEOFF, FLY, AIR, DIVE }

const VoxelHero := preload("res://scripts/voxel_hero.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const PlayerMelee := preload("res://scripts/player_melee.gd")
const AirCaster := preload("res://scripts/air_caster.gd")
const AirMelee := preload("res://scripts/air_melee.gd")
const GateArray := preload("res://scripts/gate_array.gd")
const CS := preload("res://scripts/combat_stats.gd")      # 战斗数值中枢（2026-11-20 夜）
const GroundScar := preload("res://scripts/ground_scar.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")   # 2026-11-24 英雄表（搜打撤 PvP）
const Unl := preload("res://scripts/unlocks.gd")   # 2026-12-03 武器按等级开放
const FlCtl := preload("res://scripts/flight/fl_ctl.gd")   # 2026-12-14 超能飞行：手感 / 耗蓝 / 撞穿 / 燃烧（FL-01）
const FlTune := preload("res://scripts/flight/fl_tune.gd")
## E / Z / Q / R 四个技能键（英雄档下交给 kit 脚本；老规矩下各归各：点射 / 剑诀 / 飞剑阵 / 大罡剑阵）
const SKILL_ACTIONS := ["air_shot", "skill_next", "summon", "ult"]
const DOWN_SPEED := 0.35   # 重伤倒地：移速倍率
const SHIFT_TAP := 0.2     # Shift 按下不到这么久就松开算短按（闪现），否则是长按疾行
const BLINK_BUF := 0.25    # 闪现输入缓冲：冷却 / 上一次闪现还没冲完时按下，这么久内一可用就立刻闪
const BLINK_CD_AIR := 0.18 # 飞行 / 空战闪现冲完后的冷却
## 2026-11-25 TSB 式重做：英雄档下空战里的闪现按「次数」算（冲刺有冷却，不能连着闪个不停）——最多 DASH_MAX 次，每 DASH_REGEN 秒回一次。
## 被打飞时按「闪」受身不占次数；老规矩（没有英雄）不限。触屏「闪」键上方两个小点就是剩几次
const DASH_MAX := 2.0
const DASH_REGEN := 2.2
const AIR_SPEED := 11.0    # 空战巡航速度
const AIR_SPRINT := 1.8    # 空战中长按 Shift 的加速倍率
const AIR_ACC := 40.0
const AIR_RISE := 0.5      # 空格腾空：这段时间内向上托起（约 3.7m）
const AIR_RISE_V := 15.0
## 地面闪避：比飞行闪现短得多，只是一个侧身滑步；全程无敌，判定帧落在闪避开始后 PERFECT_WIN 内即为完美闪避
const DODGE_DIST := 3.0
const DODGE_SPD := 30.0
const DODGE_IFRAME_TAIL := 0.08  # 闪避结束后再多无敌这么久（游戏时间）
const PERFECT_WIN := 0.3
const ASCEND_BURST := 0.45  # 升阶：聚气多久后破境（与 Vfx.realm_ascend 对齐）
const ASCEND_DUR := 1.5
const DODGE_CD := 0.12           # 地面闪避收尾后的冷却：短，方便与攻击穿插
## 2026-12-17 短按闪避的残影（地面 / 空中都是）：每冲过 GHOST_STEP 米留一道；空中闪得远，间距放大到沿途最多 GHOST_MAX 道（每道 = 一份身体网格的绘制）
const GHOST_STEP := 1.0
const GHOST_MAX := 4.0
const GRAVITY := 24.0
const BOUND := 1150.0   # 试剑大厅的活动范围
const SPIN_Y := 0.95      # 整身翻转的轴心高度（身体中心）
## 遁光砸地
const DIVE_WIND := 0.12   # 下坠前在空中一顿（微微上提蓄势；2026-12-14 FL-02：0.08 → 0.12，看得清这一顿）
const DIVE_V0 := 24.0
const DIVE_ACC := 340.0
const DIVE_VMAX := 95.0
const DIVE_TMAX := 0.55   # 再高也大约在这么久内砸到地面（遁速上限随高度抬）
const DIVE_MIN_H := 1.2   # 离地不到这么高就不俯冲，直接落下
const SLAM_LOCK := 0.26   # 砸地后蹲伏、不接受移动的时长
const SLAM_RECOVER := 0.5 # 蹲伏回弹到站直的总时长
const SCRAPE_H := 3.6     # 遁光贴地：身体中心离地不到这么高，地皮才会被犁开
const SCRAPE_STEP := 2.6  # 每飞出这么远落一个点（飞得快时按时间再放稀）
const SCRAPE_SPD := 10.0  # 慢于这个速度不犁

var realm_idx := 0
var realm: Dictionary = Realm.LIST[0]
var st := St.GROUND
var cam: CameraRig
var vfx_root: Node3D
var dun_active := false  # 高速机动中（飞行有速度 / 起飞 / 俯冲 / 闪现 / 空战疾行）：怪不索敌、打不中、飞剑收起
var flight: FlCtl        # 超能飞行（见 scripts/flight/fl_ctl.gd）：St.FLY 的速度、耗蓝、撞穿建筑、燃烧表现
var melee: PlayerMelee   # 地面近战（见 player_melee.gd）
var melee_k := 0.0       # 近战投入程度 0~1：飞剑阵据此收拢到背后
var caster: AirCaster    # 空战剑诀 / 飞剑连发（见 air_caster.gd）
var air: AirMelee        # 空战拳脚：连击 / 重击击飞 / 追身 / 护体（见 air_melee.gd）
var ult: GateArray       # R 大罡剑阵（大乘专属，见 gate_array.gd）
var mp := 0.0            # 灵力（蓝量）：空战长按连发飞剑、Q 飞剑阵开着时消耗，上限见境界表 mp
## 最近打中过我的敌人 → 时刻（Combat.now）。索敌优先找它们，见 spell_projectile.gd 的 pick_target
var threat := {}
var mp_busy := false     # 有持续耗灵力的技能开着（Q 飞剑阵）：期间灵力不回复
## 陨落了（气血归零的那一下置位，见 air_melee.gd 的 _die / player_melee.gd 的 _on_hurt）：不能操作、不再受击，
## 直到有人调 revive() —— 大厅里是 main.gd 把人送回出生点，搜打撤是结算完回大厅
var dead := false
# 房间受击期间位移只跟随本人权威坐标，触屏直调也不能在下一帧叠加起跳或冲刺。
var room_forced := false
# 正式房里传承给的空战移动倍率，与单机 air.move_mul 里的 move_k 同义。
var room_pace := 1.0
# 正式房里剑在蓄力：房间那边人是站住的，本机也得停，不然会被拉回来。
var room_charge := false
# 只有正式战斗席接管闪键追身；离场解绑后继续由原空战控制器处理。
var room_flash := Callable()
# 虚空蛇噬站在入口旁按闪，先问房间能不能穿门。房间没认才照常闪。
var room_rift := Callable()
# 只记同一颗短按。提示早到时若服务器未接上，仍由普通闪现逻辑核验冷却和空战姿态。
var room_flash_tap := false


func room_flash_missed() -> void:
	if room_forced or dead or _downed or st != St.AIR or not room_flash.is_valid():
		return
	if _shift_t >= 0.0:
		_shift_used = false
	elif room_flash_tap and not ult.active:
		room_flash_tap = false
		request_blink()



# 正式房只预演当前目标的突进曲线，接敌资格、付款及速度许可归房间计算。
var room_wind := Vector3.INF
var room_gap := 0.0
var _wind_t := 0.0
var _wind_v := Vector3.ZERO
var bound := BOUND       # 当前关卡的活动范围（开放世界关卡会放大，见 meadow_level.gd）
var ground_ref := 0.0    # 境界飞行高度上限（ceiling）的起算高度：大厅为 0，木兰草原每帧给脚下地面高度
## ---- 2026-11-24 英雄系统（搜打撤 PvP，规格 _tasks/extraction_refactor/SPEC.md 第 6 节）----
## hero_id 非空 = 英雄档：2026-11-25 主干解耦起数值跟玩家境界走（realm 底子 = Realm.LIST[realm_idx]，base / 灵力 / 遁速 / 升限都随境界），
## 英雄只叠外观键（丝线配色 / 样式 / 伴飞剑影）、招式档 art 和空战模式 LIGHT（炼气起就能用四技能）；招式 / M1 / 技能 / 模型按 hero_defs.gd。三位英雄之间没有强弱倍率。
## 空 = 英雄系统关（老演示）：一切照旧按境界
var hero_id := ""
var hero_def: Dictionary = {}
var kit: Node = null           # 这位英雄的技能脚本（kit_yujian.gd / kit_canghong.gd），E / Z / Q / R 交给它
## 2026-12-03 武器（一个主角 + 拳 / 剑 / 法诀，hero_defs.gd 的 WEAPONS）：拳 / 剑 = 底下换成镇岳 / 苍鸿那套招式表；
## 法诀 = 底下借拳那套（闪身 / 空战照常），「攻」改成放诀链，四个技能键和「觉」收起来。"" = 没接武器（老演示 / AI 测试）
var weapon := ""
## 2026-11-26 化龙果实（scripts/fruit_layer.gd，_ready 里建、名 "Fruit"）：英雄档按「果」/ X 化龙 15 秒，期间 kit 指到龙的技能脚本
var fruit: Node = null
## 2026-12-01 法诀（法术 build，scripts/fajue/fj_caster.gd，_ready 里建、名 "Fajue"）：按「诀」/ L 放诀链里的下一道
var fajue: Node = null
var sword_mgr: Node = null     # 飞剑阵（sword_manager.gd 自己挂上来；御剑的 Q 用）
## 自然回血倍率（空战脱战 6 秒后每秒回 6 × 它）：新图里关卡设 0 —— 那边只有法宝 / 药能回血
var regen_k := 1.0
## 致命伤钩子（关卡 / 玩法管理器设）：气血要归零的那一下先问它，返回 true = 不死、进重伤倒地（set_downed）；
## 不设或返回 false = 照旧陨落。参数是这一下的信息 {pos, air}
var lethal_fn := Callable()
var _invuln_until := -1.0      # 无敌到什么时候（真实时间秒；出生无敌等）
var _downed := false
var _down_k := 0.0             # 趴下的程度 0~1（画面）

var _blink_cd := 0.0
var dash_n := DASH_MAX
var _facing := 0.0
var _bob := 0.0
var _shake := 0.0
var _dash_left := 0.0      # 闪现剩余距离（米）
var _dash_dir := Vector3.FORWARD
var _dash_spd := 0.0
var _shift_t := -1.0       # Shift 已按住的时长，-1 = 没按
var _shift_used := false   # 这次按下已经触发过闪现（动作中按下即闪），松手不再闪
var _blink_buf := 0.0      # 闪现输入缓冲剩余时间
var _ghost_d := 0.0        # 闪避：离上一道残影冲过了多远
var _ghost_step := GHOST_STEP
var _air_t := 0.0          # 进入空战后的时长
var _boost := Vector2.ZERO # 空战疾行姿态用：x 左右平移、y 前冲，平滑过的（见 _air_boost_tick）
var _boost_on := false
var _dodge_age := INF      # 本次地面闪避开始后经过的游戏时间（INF = 不在闪避）
var _dodge_from := Vector3.ZERO
var _dodge_perfect := false
var _ascend := -1.0        # 升阶突破已过的时间，-1 = 不在突破
var _yuan_hold_banner := false   # 结婴题字等到全景现形再发
var _dive_t := 0.0         # 本次俯冲已过的时间
var _dive_v := 0.0
var _dive_vmax := DIVE_VMAX
var _dive_dir := Vector3.DOWN
var _slam_t := -1.0        # 砸地后已过的时间，-1 = 不在砸地恢复中
var _scrape_acc := 0.0     # 贴地遁光：离上一个落点飞了多远
var _scar: GroundScar      # 贴地遁光留下的地裂和碎石（挂在特效根下，第一次用到才建）
## 2026-12-14 超能飞行：原来起飞后的三段冲刺撤掉了，音爆改成「烧起来 / 烧成一团」那两下（fl_ctl.gd 的 _boom），照样记在这里
var surge_log: Array = []   # 自检看：[第几下（0 点燃 / 2 烧成一团）, 当时速度, 扭曲强度]

var visual: Node3D
var body_root: Node3D
var spin: Node3D           # 身体中心处的翻转节点：空战的俯冲、回旋踢、空翻、被击飞翻滚都转它
var hero: VoxelHero
var _wind: GPUParticles3D
var _boost_wind: GPUParticles3D  # 空战疾行：身周向后掠的细风丝


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	_build_body()
	melee = PlayerMelee.new()
	melee.player = self
	add_child(melee)
	# 2026-11-24：最先接上自己的战斗事件 —— 地面那条陨落路（player_melee.gd 的 _on_hurt）也要能被「重伤倒地」接住（见 _on_own_event）
	melee.combat_event.connect(_on_own_event)
	caster = AirCaster.new()
	caster.player = self
	add_child(caster)
	air = AirMelee.new()
	air.player = self
	add_child(air)
	ult = GateArray.new()
	ult.player = self
	add_child(ult)
	flight = FlCtl.new()
	flight.player = self
	add_child(flight)
	fruit =(load("res://scripts/fruit_layer.gd") as GDScript).new()
	fruit.set("player", self)
	add_child(fruit)
	if ResourceLoader.exists("res://scripts/fajue/fj_caster.gd"):
		fajue = (load("res://scripts/fajue/fj_caster.gd") as GDScript).new()
		fajue.set("player", self)
		add_child(fajue)


func center() -> Vector3:
	return global_position + Vector3(0.0, 0.95, 0.0)


## 立即转向（对刃/受击时当帧生效）
func face_now(yaw: float) -> void:
	_facing = yaw
	visual.rotation.y = yaw


func facing_basis() -> Basis:
	return Basis(Vector3.UP, _facing)


## 灵力池（单位）：2026-11-20 夜起按 combat_stats.gd 的 MP_UNITS（90 ~ 130）；玩家牌上显示的数另按 Realm.LIST 的 mp 换算
func mp_max() -> float:
	return CS.mp_max(realm_idx)


## 是玩家（不是怪 / AI）：飞剑对玩家不追踪，见 spell_projectile.gd 的 launch
func is_player() -> bool:
	return true


## 联机：别人的飞剑（画面）拿本机主角当目标时要问
func is_alive() -> bool:
	return melee.hp > 0.0 and not dead


## 陨落之后复活：气血 / 灵力回满，近战和空战的状态复位，身形重新现出来
func revive() -> void:
	if fruit != null:
		fruit.call("reset")
	dead = false
	if _downed:
		set_downed(false)
	melee.revive()
	air.revive()
	mp = mp_max()
	threat.clear()
	visual.visible = true


func note_attacker(n: Node3D) -> void:
	if n != null and is_instance_valid(n):
		threat[n] = Combat.now()


func is_light_mode() -> bool:
	return int(realm["mode"]) == Realm.Mode.LIGHT


func speed() -> float:
	return velocity.length()


func is_dashing() -> bool:
	return _dash_left > 0.0


## 能否起手 R 大罡剑阵：地面（近战没在出招 / 受击）或空战中，且不在闪现、升阶突破
func can_ult() -> bool:
	if _dash_left > 0.0 or _ascend >= 0.0 or dead:
		return false
	if st == St.GROUND:
		return not melee.busy()
	return st == St.AIR


## 长按 Shift：疾行（地面）/ 疾遁（飞行）/ 加速（空战）
func sprinting() -> bool:
	return _shift_t >= SHIFT_TAP


func state_text() -> String:
	if ult.active:
		return GateArray.NAME
	if _dash_left > 0.0:
		return "闪现"
	match st:
		St.TAKEOFF:
			return "起飞"
		St.DIVE:
			return "俯冲砸地"
		St.FLY:
			if flight.burn:
				return "超能飞行 · 加力"
			return "超能飞行" if dun_active else "凌空悬停"
		St.AIR:
			if caster.busy():
				return "空战 · " + caster.stage_name()
			if air.busy():
				return "空战 · " + air.state_name()
			return "空战 · 疾行" if dun_active else "空战"
	var s := "地面" if is_on_floor() else "腾空"
	if melee != null and melee.engaged():
		s += " · " + melee.state_name()
	return s


# ---------- 构建 ----------

func _build_body() -> void:
	# 像素方块搭的微缩白衣修士（见 voxel_hero.gd），脚底在原点、面朝 -Z
	visual = Node3D.new()
	add_child(visual)
	body_root = Node3D.new()
	visual.add_child(body_root)
	spin = Node3D.new()
	spin.position.y = SPIN_Y
	body_root.add_child(spin)
	var holder := Node3D.new()
	holder.position.y = -SPIN_Y
	spin.add_child(holder)
	# 独立材质：受击时可以单独闪白。2026-11-23 起画面上是皮肤模型（hero_skin.gd，现在是「阿拉灯」），方块骨架只管摆姿势；
	# `--block-hero` 时还是方块人（那时装束按境界换）
	hero = VoxelHero.new({}, true, false, realm_idx, HeroSkin.player_key())
	holder.add_child(hero)

	# 筑基御风：身周向后掠过的细风丝
	_wind = Vfx.wind_stream(Color.WHITE)
	if _wind != null:
		_wind.position.y = 0.9
		add_child(_wind)
	_boost_wind = Vfx.wind_stream(Color.WHITE)
	if _boost_wind != null:
		_boost_wind.position.y = 0.9
		add_child(_boost_wind)


# ---------- 境界 ----------

func set_realm(idx: int, with_fx := true) -> void:
	var prev := realm_idx
	realm_idx = clampi(idx, 0, Realm.count() - 1)
	# 2026-11-25 主干解耦：英雄档下境界照样生效，底子换成新境界，再叠一遍英雄的外观键
	realm = _hero_realm() if hero_id != "" else Realm.LIST[realm_idx]
	if hero != null:
		hero.set_look(realm_idx)      # 每个境界一身装束（见 voxel_hero.gd 的 LOOKS）
	# 升阶 / 初始化时灵力回满，降阶只截到新上限
	mp = mp_max() if realm_idx >= prev else minf(mp, mp_max())
	if st == St.AIR and not is_light_mode():
		# 法术空战要结丹起：空中跌回低境界就改成御器飞行，不在半空掉状态
		caster.cancel()
		# 2026-12-17：通用飞行入口注释掉了，不再转进 St.FLY（转进去就没有键能出来），直接落回地面状态往下掉
		#st = St.FLY
		st = St.GROUND
		motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	_realm_fx()
	var hold_banner := false
	if with_fx:
		if realm_idx > prev:
			hold_banner = _ascend_start()
		else:
			Vfx.breakthrough(global_position, Realm.line_color(realm), float(realm["fx"]))
			if cam != null:
				cam.add_trauma(0.15 + 0.3 * float(realm["fx"]))
	realm_changed.emit(realm_idx)
	# 结婴把题字留到元婴在全景里现形的那一下
	if with_fx and realm_idx > prev and not hold_banner:
		realm_ascended.emit(realm_idx)


## 境界 / 英雄换了之后：风丝的颜色跟着换（原来写在 set_realm 里，英雄档也要用）
func _realm_fx() -> void:
	var lc := Realm.line_color(realm)
	if _wind != null:
		var wc := Color.WHITE.lerp(lc, 0.7)
		(_wind.process_material as ParticleProcessMaterial).color = Color(wc.r, wc.g, wc.b, 0.75)
	if _boost_wind != null:
		var bc := Color.WHITE.lerp(lc, 0.5)
		(_boost_wind.process_material as ParticleProcessMaterial).color = Color(bc.r, bc.g, bc.b, 0.7)


# ---------- 英雄（2026-11-24 搜打撤 PvP）----------

## 换英雄。id = "" 关掉英雄系统（老演示：按境界的老规矩；界面上不露出来）；
## "yujian" / "canghong" / "shuanghua"：数值跟当前境界（realm_idx 不动，见 _hero_realm），
## 招式档 / 花样 / M1 表 / 技能 / 觉醒形态 / 模型 / 兵器 / 外观配色由英雄表给（hero_defs.gd）。调用顺序：先 set_realm(存档境界)，再 set_hero
func set_hero(id: String) -> void:
	if fruit != null:
		fruit.call("end", "hero")      # 化龙中换英雄：先收掉（kit 换回英雄的那个，下面才好释放）
	if id != "" and not HeroDefs.has(id):
		id = HeroDefs.DEFAULT
	# 关卡给的几样每次换场都先复位（新图在关卡 _ready 里再设：main.gd 是先 set_hero 再建关卡）
	regen_k = 1.0
	lethal_fn = Callable()
	_invuln_until = -1.0
	if _downed:
		set_downed(false)
	if id == hero_id and (id == "" or kit != null):
		if id == "":
			weapon = ""
		return
	_equip_hero(id, true)


## 换底下的招式表（技能脚本 / 连段 / 招式 / 兵器 / 外观）。set_hero 和换武器（set_weapon）共用；
## refill = 灵力回满（换场才回；局内换武器不回，免得来回换刷灵力）
func _equip_hero(id: String, refill: bool) -> void:
	if kit != null and is_instance_valid(kit):
		if kit.has_method("detach"):
			kit.call("detach")
		remove_child(kit)
		kit.queue_free()
	kit = null
	hero_id = id
	hero_def = HeroDefs.def_of(id) if id != "" else {}
	CS.heroes_on = id != ""
	if id == "":
		weapon = ""
		realm = Realm.LIST[realm_idx]
		_realm_fx()
		_apply_skin(HeroSkin.player_key())
		_apply_blade()
		melee.rig.remap = {}
		air.apply_hero({})
		caster.cancel()
		hero_changed.emit("")
		return
	# 武器跟着招式表走：直接 set_hero 的（自检 / 老入口）按招式表认武器；法诀底下是拳那套，拿着法诀时换回拳表不改武器
	if weapon == "" or HeroDefs.weapon_hero(weapon) != id:
		weapon = HeroDefs.weapon_of_hero(id)
	realm = _hero_realm()      # 2026-11-25 主干解耦：不再钉结丹，数值跟当前境界
	if hero != null:
		hero.set_look(realm_idx)
	_realm_fx()
	if refill:
		mp = mp_max()
	caster.cancel()
	_apply_skin(HeroSkin.hero_key(str(hero_def.get("skin", ""))))
	_apply_blade()
	melee.rig.remap = hero_def.get("pose_map", {})
	air.apply_hero(hero_def)
	var ks: Variant = load(str(hero_def.get("kit", "")))
	if ks is GDScript:
		kit = (ks as GDScript).new()
		kit.name = "HeroKit"
		kit.set("player", self)
		add_child(kit)
	realm_changed.emit(realm_idx)
	hero_changed.emit(id)


# ---------- 武器（2026-12-03）----------
## 用户原话：「三个角色合并成一个，冰属性那个角色去掉，武器改为一个按钮，玩家切换，分别是拳头、剑、法诀，传承还是作为食物的物品吃掉，短暂爆发」
## 「法诀就一个攻击按钮就够了」「点一下切下一把，长按出现小轮盘，电脑 1 2 3」「使用法诀的时候不触发觉醒按钮，因为这个武器没有觉醒」「玩家获得的武器按照等级解锁」

## 这把武器开放了没有（unlocks.gd；拳一开始就有）
func weapon_open(id: String) -> bool:
	var w := HeroDefs.weapon(id)
	if w.is_empty():
		return false
	var u := str(w.get("unl", ""))
	return u == "" or Unl.has(u)


## 开放了的武器（按 WEAPONS 的顺序：拳 剑 法诀）
func weapons_open() -> Array:
	return HeroDefs.weapon_ids().filter(func(w: String) -> bool: return weapon_open(w))


## 现在为什么换不了（"" = 能换）：传承爆发中锁住（照 Blox Fruits 的变身：变身期间锁武器）、觉醒中、大招演出、陨落 / 倒地、驭龙
func swap_block() -> String:
	if hero_id == "":
		return "off"
	if dead or _downed:
		return "down"
	if fruit != null and bool(fruit.get("active")):
		return "传承之中换不了兵器"
	if air.awake_t > 0.0:
		return "觉醒之中换不了兵器"
	if ult.active or air.riding():
		return "busy"
	return ""


## 换武器。quiet = 不出换手的画面（开场按存档摆上）；force = 不管能不能换（开场 / 关卡复位）。成功返回 true
func set_weapon(id: String, quiet := false, force := false) -> bool:
	if not weapon_open(id):
		return false
	var h := HeroDefs.weapon_hero(id)
	if id == weapon and h == hero_id and kit != null:
		return true
	if not force and swap_block() != "":
		return false
	if h != hero_id or kit == null:
		_equip_hero(h, false)
	weapon = id
	_apply_blade()
	if not quiet:
		_weapon_fx()
		if id == "sword":
			Unl.mark_used("w_sword")
	weapon_changed.emit(id)
	return true


## 开场 / 换场：拿存档里那把（没开放就拿第一把开放了的 = 拳）
func init_weapon(id: String) -> void:
	if hero_id == "":
		return
	if not weapon_open(id):
		id = HeroDefs.WEAPON_DEFAULT
	set_weapon(id, true, true)


## 点一下「换」/ 键盘 Tab 之类：切到下一把开放了的
func next_weapon() -> bool:
	var ids := weapons_open()
	if ids.size() < 2:
		return false
	var i := ids.find(weapon)
	return set_weapon(str(ids[(i + 1) % ids.size()]))


## 拿着法诀（传承爆发中不算：那时「攻」/ 四招都归传承）
func fajue_mode() -> bool:
	return weapon == "fajue" and not (fruit != null and bool(fruit.get("active")))


## 法诀的「攻」：拿着法诀时攻 = 放诀链里的下一道（air_melee / player_melee 的 press_attack 开头先问这里）。true = 这一下归法诀
func fajue_attack() -> bool:
	if not fajue_mode():
		return false
	if fajue != null:
		fajue.call("press")
	return true


## 换手的画面：手边一闪 + 一声，拿剑的剑身亮一下
func _weapon_fx() -> void:
	var lc := Realm.line_color(realm)
	var at := center() + global_transform.basis.x * 0.45
	Vfx.glint(at, lc.lightened(0.3), 0.9)
	Vfx.space_ring(at, 0.9, lc, 0.22, 0.05)
	match weapon:
		"sword":
			Sfx.play("swap_sword", -5.0)
		"fajue":
			Sfx.play("swap_magic", -6.0)
		_:
			Sfx.play("swap_fist", -5.0)


## 英雄档的伤害基数（招式单位 × 它 = 原始伤害）：2026-11-25 起英雄 / 老角色同一口径 = 当前境界的 dmg（= CS.base(realm_idx)）
func hero_base() -> float:
	return float(realm["dmg"])


## 英雄的境界表（2026-11-25 主干解耦）：底子 = 当前境界的 Realm.LIST（dmg / mp / 遁速 / 闪现 / 疾遁 / 起飞 / 升限都随境界），
## 上面只叠英雄的外观键 + 招式档 art + 空战模式 LIGHT（炼气 / 筑基也能用四技能；升限 ceiling 照旧按境界）。
## 遁速有个下限 HERO_SPEED_MIN（三位英雄一样）：炼气 / 筑基的 12 / 20 太慢，接不上空战招式。
const HERO_LOOK_KEYS := ["lines", "col_a", "col_b", "style", "motes", "width", "swords"]
const HERO_SPEED_MIN := 28.0
func _hero_realm() -> Dictionary:
	var r: Dictionary = (Realm.LIST[realm_idx] as Dictionary).duplicate()
	var over: Dictionary = hero_def.get("realm", {})
	for k: String in HERO_LOOK_KEYS:
		if over.has(k):
			r[k] = over[k]
	r["art"] = int(hero_def.get("art", 1))
	r["mode"] = Realm.Mode.LIGHT
	r["speed"] = maxf(float(r["speed"]), HERO_SPEED_MIN)
	return r


func hero_on() -> bool:
	return hero_id != ""


## 皮肤模型换成 key（两个皮肤之间换；方块人对照模式下不动）
func _apply_skin(key: String) -> void:
	if hero == null or key == "":
		return
	if HeroSkin.gm_skin != "":
		key = HeroSkin.gm_skin      # 2026-12-15 GM 换了角色模型：换武器 / 换场都还是它
	if hero.set_skin(key):
		melee.rig.refit()


## 手里那把剑：持剑英雄换成它的剑色、一直拿着（_update_visuals 每帧保证看得见）；其余恢复老样子（只在掣剑那一下亮出来）
func _apply_blade() -> void:
	if melee == null or melee.sword == null:
		return
	var bm := melee.sword.get_meta("blade_mat") as StandardMaterial3D
	if bm == null:
		return
	if melee.sword.has_method("set_float"):
		melee.sword.call("set_float", self if blade_always() else null)      # 2026-12-04 剑武器：刀不在手上，悬在身边
	if bool(hero_def.get("blade_always", false)):
		bm.albedo_color = hero_def.get("sword_col", Color(0.86, 0.9, 0.95)) as Color
		bm.emission = hero_def.get("sword_glow", Realm.line_color(realm)) as Color
		bm.emission_energy_multiplier = 0.9
	else:
		bm.albedo_color = Color(0.86, 0.9, 0.95)
		bm.emission = Realm.line_color(realm)
		bm.emission_energy_multiplier = 0.7
		if st != St.AIR or not air.busy():
			melee.sword.visible = false


## 剑一直在手的英雄（苍鸿）
func blade_always() -> bool:
	return bool(hero_def.get("blade_always", false))


# ---------- 新图挡墙（2026-11-24 复核 combat-3）----------
## 新图（scripts/ex/ex_level.gd）没有物理碰撞体：墙 / 楼 / 箱子只是方块世界里登记的实心盒子（world.solid_h / solid_box_at），
## 物理射线 / 形状查询什么也碰不到。飞剑、剑气、瞬移落点、近身判定要靠关卡的 solid_at 挡墙。
## 认关卡：镜头的 floor_fn 是关卡自己的方法，它的对象同时有 solid_at / blocked / y_cap 三个查询（只有 ex_level 有这一套契约）。
## 老大世界（meadow_level）、主城（hub_hall）都没有 → 返回 null，各处照旧只看物理碰撞（行为不变）

## 现在的关卡如果是新图（有挡墙查询）就返回它，否则 null
func ex_level() -> Node:
	if cam == null or not cam.floor_fn.is_valid():
		return null
	var o: Object = cam.floor_fn.get_object()
	if o != null and o is Node and o.has_method("solid_at") and o.has_method("blocked") and o.has_method("y_cap"):
		return o as Node
	return null


## 新图里点 p 在不在实心的东西里（地形下面 / 实心盒子里 / 洞顶上面）；不是新图恒为 false
func solid_at(p: Vector3) -> bool:
	var lv := ex_level()
	return lv != null and bool(lv.call("solid_at", p))


## 新图里从 a 到 b 这一段（每 step 米探一下；起点前 skip_a 米、终点前 skip_b 米不探）第一个碰到实心的地方；
## 一路通畅 / 不是新图返回 Vector3.INF。飞剑 / 剑气每帧的那一小段、瞬移落点和对手之间、近身判定的视线都用它
func solid_hit(a: Vector3, b: Vector3, step := 0.5, skip_a := 0.0, skip_b := 0.0) -> Vector3:
	var lv := ex_level()
	if lv == null:
		return Vector3.INF
	var d := b - a
	var ln := d.length()
	if ln < 1e-4:
		return a if bool(lv.call("solid_at", a)) and skip_a <= 0.0 else Vector3.INF
	var dn := d / ln
	var s := skip_a
	var stop := ln - skip_b
	while s <= stop:
		var q := a + dn * s
		if bool(lv.call("solid_at", q)):
			return q
		s += step
	if skip_b <= 0.0 and s - step < ln and bool(lv.call("solid_at", b)):
		return b
	return Vector3.INF


## 剑身发光（苍鸿觉醒「剑心通明」）：0 = 平时
func set_blade_glow(k: float) -> void:
	if melee == null or melee.sword == null:
		return
	var bm := melee.sword.get_meta("blade_mat") as StandardMaterial3D
	if bm != null:
		bm.emission_energy_multiplier = lerpf(0.9 if blade_always() else 0.7, 4.0, clampf(k, 0.0, 1.0))


# ---------- 无敌 / 重伤倒地（2026-11-24，搜打撤 PvP 的出生无敌、重伤）----------

## t 秒内无敌（空中 / 地面 / 被别的玩家打都打不到；按真实时间算）。t <= 0 取消
func set_invuln(t: float) -> void:
	_invuln_until = Time.get_ticks_msec() * 0.001 + t if t > 0.0 else -1.0


func is_invuln() -> bool:
	return Time.get_ticks_msec() * 0.001 < _invuln_until


func invuln_left() -> float:
	return maxf(_invuln_until - Time.get_ticks_msec() * 0.001, 0.0)


## 重伤倒地：不能出招 / 放技能 / 起飞 / 闪现，移速 ×DOWN_SPEED，趴着；联机木偶也趴下（状态包 flags 位 4，air_melee.pvp_flags）。
## 气血条在这里不动（调用方定；从致命伤进来的是 1）
func set_downed(on: bool) -> void:
	if on == _downed:
		return
	_downed = on
	if on:
		if fruit != null:
			fruit.call("end", "downed")      # 按「倒地」收（有虚弱 / 冷却；下面的 force_ground 不再清冷却）
		_dash_left = 0.0
		_shift_t = -1.0
		if ult.active:
			ult.abort()
		caster.cancel()
		if sword_mgr != null and is_instance_valid(sword_mgr) and bool(sword_mgr.get("active")):
			sword_mgr.call("dismiss_all")
		if st != St.GROUND:
			force_ground(true)
		melee.process_mode = Node.PROCESS_MODE_DISABLED      # 地面那套按键也收掉
		melee.rig.play("hd_down")
		melee.combat_event.emit("player_downed", {"pos": center()})
	else:
		melee.process_mode = Node.PROCESS_MODE_INHERIT
		melee.rig.play("stance")
		melee.combat_event.emit("player_rise", {"pos": center()})


func is_downed() -> bool:
	return _downed


## 气血要归零的那一下（air_melee._die / 地面那条路见 _on_own_event）：问关卡要不要转成重伤倒地。true = 接住了（没死）
func absorb_lethal(info: Dictionary) -> bool:
	if not lethal_fn.is_valid() or bool(info.get("forced", false)):
		return false
	var ok: Variant = lethal_fn.call(info)
	if not (ok is bool) or not bool(ok):
		return false
	melee.hp = maxf(melee.hp, 1.0)
	set_downed(true)
	return true


## 直接陨落（重伤流光流完 / 自尽 / 关卡判死）：不再问 lethal_fn
func die_now() -> void:
	if dead:
		return
	if _downed:
		_downed = false
		melee.process_mode = Node.PROCESS_MODE_INHERIT
	if st == St.AIR:
		air.die_forced()
		return
	melee.hp = 0.0
	dead = true
	force_ground()
	melee.rig.play("down")
	Combat.slowmo(0.2, 0.3, 0.5)
	melee.combat_event.emit("player_dead", {"pos": center(), "air": false, "forced": true})
	if dead and Vfx.glitch_death(visual):      # 2026-12-15 死亡换成彩色闪烁 + 电子分解（revive 里显回来）
		visual.visible = false


## 自己的战斗事件，最先收到（_ready 里第一个接上）：地面那条陨落（player_melee.gd 不归这边改）在别人收到之前撤回成重伤倒地
func _on_own_event(kind: String, info: Dictionary) -> void:
	if kind != "player_dead" or not dead or bool(info.get("air", true)) or bool(info.get("forced", false)):
		return
	if not lethal_fn.is_valid() or _downed:
		return
	dead = false
	if absorb_lethal(info):
		# 2026-11-24 修（复核 combat-11）：不走 melee.revive() —— 它在 DOWN 状态下会放「重现」的那一团光（Vfx.reappear，复活的样子），
		# 倒下的这一刻看着像「复活了」。这里只做它的另外几件事（气血 / 架势条 / 回到待命），再把陨落那一下起的慢动作提前收掉
		melee.hp = 1.0
		melee.posture = 0.0
		if melee.state == PlayerMelee.M.DOWN:
			melee.call("_to_ready")
		Combat.slowmo_release(0.1)
		set_downed(true)
		melee.rig.play("hd_down")
	else:
		dead = true


## 升阶突破：聚气（身形渐亮、微微离地）→ ASCEND_BURST 时破境（各境界专属特效见 Vfx.realm_ascend）→ 光芒褪去落回。
## 元婴单独走结婴异象（yuanying_cine.gd）：压暗、剑气撕云、白日元婴特写再拉远。
## 2026-12-10 渡劫删了（修为满了自动突破）：原来要等雷劫把人放回地面再播，现在直接播。
func _ascend_start() -> bool:
	_ascend = 0.0
	if realm_idx == 3 and cam != null and _yuan_cine_ok():
		_ascend = -1.0
		_yuan_hold_banner = true
		_start_yuan_cine()
		return true
	Vfx.realm_ascend(visual, realm_idx, Realm.lines(realm), float(realm["fx"]))
	Sfx.play("ascend", -3.0, 1.0 + 0.04 * realm_idx)
	if cam != null:
		cam.fov_punch(-4.0)
		cam.add_trauma(0.06)
	return false


## 结婴过场。演示截图不播（会抢走镜头、拖很长）。
func _yuan_cine_ok() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.has("--yuanying") or args.has("--raid-yuanying"):
		return true      # 专门拍结婴演出的自检
	for flag in ["--shot", "--realm-shot", "--trailer", "--combat-shot", "--fx-shot", "--hitfx-shot",
			"--air-shot", "--boss-test", "--meadow-shot", "--duel-shot", "--raid-shot"]:
		if args.has(flag):
			return false
	return true


func _start_yuan_cine() -> void:
	if cam == null or not _yuan_cine_ok():
		return
	var cine_scr = load("res://scripts/yuanying_cine.gd")
	if cine_scr.playing != null:
		# 上一场还在播（比如连着切了两次境界）：不再叠一场抢镜头，题字直接补上
		if _yuan_hold_banner:
			_yuan_hold_banner = false
			realm_ascended.emit(realm_idx)
		return
	var cine = cine_scr.new()
	cine.player = self
	cine.cam = cam
	cine.base = global_position
	cine.yaw0 = cam.yaw
	if _yuan_hold_banner:
		_yuan_hold_banner = false
		cine.revealed.connect(func() -> void: realm_ascended.emit(realm_idx))
	var host: Node = get_tree().current_scene
	if host == null:
		host = get_parent()
	host.add_child(cine)


func _update_ascend(dt: float, grounded: bool) -> void:
	if _ascend < 0.0:
		return
	var was := _ascend
	_ascend += dt
	var fx: float = realm["fx"]
	if was < ASCEND_BURST and _ascend >= ASCEND_BURST:
		cam.add_trauma(0.22 + 0.35 * fx)
		cam.fov_punch(7.0 + 8.0 * fx)
		Sfx.play("slam", -9.0, 1.5)
	var env := smoothstep(0.0, ASCEND_BURST, _ascend) * (1.0 - smoothstep(ASCEND_BURST + 0.2, ASCEND_DUR, _ascend))
	if _ascend >= ASCEND_DUR:
		_ascend = -1.0
		env = 0.0
	if not dun_active:
		hero.set_glow(env * 0.7, Realm.line_color(realm))
		if grounded:
			body_root.position.y += 0.2 * env


# ---------- 输入 ----------

func _unhandled_input(e: InputEvent) -> void:
	# 正在回拉时不把方向键与起飞意图带到解除后的第一帧。
	if room_forced or dead or _downed:
		if e.is_action_released("sprint"):
			_shift_t = -1.0
		return      # 陨落了 / 重伤倒地：什么都按不出来
	if e.is_action_pressed("fajue"):
		# 2026-12-01 法诀：点一下放一道（地上 / 空中都行，不进招式状态机）。
		# 2026-12-03 法诀成了武器（拿着法诀点「攻」放），L / 中键这条直通只留给没接武器的老演示 / 法诀自检（fj_show）
		if fajue != null and (weapon == "" or fajue_mode()):
			fajue.call("press")
		return
	if hero_id != "" and kit != null:
		# 2026-12-03 武器：「换」/ 键盘 1 2 3（main._setup_input 的 weapon_next / weapon_1..3）
		if e.is_action_pressed("weapon_next"):
			next_weapon()
			return
		for wi in 3:
			if e.is_action_pressed("weapon_%d" % (wi + 1)):
				set_weapon(str(HeroDefs.weapon_ids()[wi]))
				return
		if e.is_action_pressed("fruit"):
			# 2026-11-26 化龙果实（X / 触屏「果」）：能吃就吃（fruit_layer.can_eat）
			if fruit != null and not ult.active:
				fruit.call("eat")
			return
		# 2026-11-24 英雄档：E / Z / Q / R 四个技能键都交给这位英雄的技能脚本（地面上按也行，脚本自己腾空）
		# 2026-12-03 拿着法诀：四个技能键收起来（法诀只有「攻」）
		for i in (0 if fajue_mode() else SKILL_ACTIONS.size()):
			if e.is_action_pressed(SKILL_ACTIONS[i]):
				if not ult.active:
					kit.call("press", i)
				if i == 3:
					return
			elif e.is_action_released(SKILL_ACTIONS[i]):
				kit.call("release", i)
	if e.is_action_pressed("ult"):
		if hero_id == "":
			ult.try_cast()
	elif e.is_action_released("sprint"):
		room_flash_tap = room_flash.is_valid() and _shift_used and _shift_t >= 0.0 and _shift_t < SHIFT_TAP
		if _shift_t >= 0.0 and _shift_t < SHIFT_TAP and not _shift_used and not ult.active:
			request_blink()
		_shift_t = -1.0
	elif ult.active:
		return  # 大罡剑阵演出中：不起飞、不闪现
	# 2026-12-17 用户：F 超能飞行不再做成人人都有的通用能力，入口先注释掉，以后挂到某个技能系统下面再接。
	# 飞行状态机（toggle_flight / St.FLY / fl_ctl.gd）原样留着；空格腾空空战、Shift 长按冲刺 / 短按闪避不受影响。
	# F 键本身还留给「走到车旁 F 上车 / 开车时 F 下车」（ph_ctl.gd / vh_ctl.gd / va_ctl.gd）。
	#elif e.is_action_pressed("fly"):
	#	toggle_flight()
	elif e.is_action_pressed("sprint"):
		room_flash_tap = false
		_shift_t = 0.0
		_shift_used = false
		# 空战里按下的这一刻：对手的攻击马上到 = 瞬身；有被打飞的对手 = 追身（见 air_melee.gd）。这一下就不再当闪现用
		if st == St.AIR and _dash_left <= 0.0 and (bool(room_flash.call()) if room_flash.is_valid() else air.try_vanish_press() or air.try_homing()):
			_shift_used = true
		# 闪现优先级最高：出招 / 受击 / 施法 / 起飞 / 闪现途中按下 Shift，不等松手立刻闪（不可用就进缓冲）
		elif _acting():
			_shift_used = true
			request_blink()


## 正在做动作（按下 Shift 应立刻闪现而不是等着判断长按疾行）
func _acting() -> bool:
	if _dash_left > 0.0:
		return true      # 2026-12-14 FL-03：起飞中按住「闪」不再当场闪现（蹬地只有 0.45 秒，按住 = 一飞起来就加力；点一下 = 蹬出去后闪）
	if st == St.AIR:
		return caster.busy() or air.busy()
	return st == St.GROUND and melee.engaged()


## 请求闪现：能闪就立刻闪，不能（冷却 / 正在冲刺）就记进缓冲，BLINK_BUF 内一可用就闪
func request_blink() -> void:
	# 与键盘同一受击门，触屏不能留下未校验的延迟瞬身。
	if room_forced:
		return
	if room_rift.is_valid() and bool(room_rift.call()):
		return
	_blink_buf = BLINK_BUF
	if blink():
		_blink_buf = 0.0


## F：地面 → 起飞（御剑 / 光遁）；空战 → 光遁赶路；飞行中 → 落下（光遁：俯冲砸地，见 _start_dive）
func toggle_flight() -> void:
	# 触屏可直接调用此入口，仍须服从本人受击位移。
	if room_forced:
		return
	if st == St.DIVE or dead or _downed:
		return
	if st == St.AIR and air.riding():
		return      # 2026-11-27 觉醒驭龙：人化成了龙，不转光遁（触屏右上角那颗这时是「升」）
	if st == St.AIR and air.dragon_held():
		return      # 2026-11-30 化龙三期 §五：被别人的神龙叼在嘴里，走不了
	if air.sup_t > 0.0:
		return      # 2026-12-01 神识压制（佛掌 R）：转不了光遁、起不了飞
	if st != St.FLY and st != St.TAKEOFF and not flight.can_takeoff():
		return      # 2026-12-14 飞行耗蓝：蓝不够起飞（提示在 fl_ctl.gd）
	_dash_left = 0.0
	if st == St.AIR:
		flight.pay_takeoff()
		_air_to_fly()
		return
	if st == St.GROUND:
		flight.pay_takeoff()
		st = St.TAKEOFF
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		flight.takeoff_begin()      # 2026-12-14 FL-02：下蹲蓄力 → 蹬地爆发（scripts/flight/fl_impact.gd）
	elif _height_above_ground() > DIVE_MIN_H:
		_start_dive()      # 2026-12-14 FL-02：哪个段位都是俯冲砸地（原来低段位只是掉下去）
	else:
		st = St.GROUND
		motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
		velocity = velocity.limit_length(18.0)
		_set_dun(false)
		flight.drop()


## 飞行中脱力（蓝耗尽，见 fl_ctl.gd 的 _stall）：不俯冲砸地，收了力直接掉下去
func flight_drop() -> void:
	if st != St.FLY:
		return
	_dash_left = 0.0
	st = St.GROUND
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	velocity = velocity.limit_length(18.0)
	_set_dun(false)
	flight.drop()


## 脚下到地面 / 平台顶面的高度（往下打射线，最多看 400 米）
func _height_above_ground() -> float:
	var p := global_position + Vector3.UP * 0.1
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 400.0, collision_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var h := global_position.y
	if not hit.is_empty():
		h = minf(h, global_position.y - (hit["position"] as Vector3).y)
	return maxf(h, 0.0)


## 遁光落地：先在空中一顿，再化作光剑剑尖朝下急坠，砸地见 _slam
func _start_dive() -> void:
	caster.cancel()
	st = St.DIVE
	_dive_t = 0.0
	_dive_v = DIVE_V0
	var h := _height_above_ground()
	_dive_vmax = maxf(DIVE_VMAX, h / DIVE_TMAX)
	# 主要向下，带一点原来的水平冲势，斜着扎下去
	var hv := Vector3(velocity.x, 0.0, velocity.z) / maxf(flight_speed(), 1.0)
	_dive_dir = (Vector3.DOWN + hv.limit_length(1.0) * 0.35).normalized()
	velocity = Vector3.ZERO
	_set_dun(true)
	flight.dive_begin()


func _dive(dt: float) -> void:
	_dive_t += dt
	if _dive_t < DIVE_WIND:
		# 蓄势：微微上提、悬停一拍
		velocity = Vector3.UP * 3.0
		move_and_slide()
		return
	_dive_v = minf(_dive_v + DIVE_ACC * dt, _dive_vmax)
	velocity = _dive_dir * _dive_v
	# 东京铁塔用跟随角色的地板模拟高度。高速斜落后继续滑行会冲出楼沿，
	# 让角色在空中提前切成地面态，因此在该图按地图真实接触点停下。
	var level := ex_level()
	if level != null and level.has_method("dive_contact"):
		var dest := global_position + velocity * dt
		var contact: Vector4 = level.call("dive_contact", global_position, dest)
		global_position = Vector3(contact.x, contact.y, contact.z)
		if contact.w > 0.0 or _dive_t > DIVE_WIND + 2.5:
			_slam()
		return
	move_and_slide()
	if global_position.y < 0.0:
		global_position.y = 0.0
	if _touching_floor() or is_on_floor() or _dive_t > DIVE_WIND + 2.5:
		_slam()


## 砸地：全屏顿一下、镜头压近下沉，地面炸开冲击环 + 尘土，人形蹲伏现身
func _slam() -> void:
	var impact := _dive_v
	st = St.GROUND
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	velocity = Vector3.ZERO
	_set_dun(false)
	_slam_t = 0.0
	flight.slam(impact)      # 2026-12-14 FL-02：冲击环 / 尘浪 / 坑 / 顿帧 / 镜头下砸 / 三点落地都在 scripts/flight/fl_impact.gd


## 立刻回到地面状态（回出生点等）
func force_ground(keep_fruit := false) -> void:
	if fruit != null and not keep_fruit:
		fruit.call("reset")      # 回出生点 / 换场 / 擂台开局：化龙收掉，冷却虚弱清零
	_dash_left = 0.0
	_slam_t = -1.0
	ult.abort()
	caster.cancel()
	st = St.GROUND
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	velocity = Vector3.ZERO
	_set_dun(false)


func is_air_combat() -> bool:
	return st == St.AIR


## 空格腾空进入空战（结丹起）。近战出招 / 受击中不行
func take_air() -> bool:
	# 触屏可直接调用此入口，仍须服从本人受击位移。
	if room_forced:
		return false
	if st != St.GROUND or not is_light_mode() or _dash_left > 0.0 or dead or _downed:
		return false
	if air.sup_t > 0.0:
		return false      # 2026-12-01 神识压制（佛掌 R）：起不了飞
	if not melee.can_jump():
		return false
	melee.on_jump()
	st = St.AIR
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_air_t = 0.0
	velocity = Vector3(velocity.x, AIR_RISE_V, velocity.z)
	Vfx.takeoff_burst(global_position, Realm.line_color(realm), 0.35)
	cam.add_trauma(0.08)
	return true


## Boss 空战（见 boss_arena.gd）：不管现在在走、在飞还是在近战，直接切进法术空战；地面上照常向上托起。
## 闪现中、俯冲砸地中、大罡剑阵中、低于结丹（没有空战）时不切，返回是否已在空战
func enter_air_combat() -> bool:
	if st == St.AIR:
		return true
	if not is_light_mode() or st == St.DIVE or _dash_left > 0.0 or ult.active or _downed or dead:
		return false
	if st == St.FLY or st == St.TAKEOFF:
		_fly_to_air()
		return true
	if melee.engaged():
		melee.sheathe()
	st = St.AIR
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_air_t = 0.0
	velocity = Vector3(velocity.x, AIR_RISE_V, velocity.z)
	Vfx.takeoff_burst(global_position, Realm.line_color(realm), 0.5)
	cam.add_trauma(0.1)
	return true


## 光遁 / 悬停中按空格：原地切入空战（不再向上托起）
func _fly_to_air() -> void:
	st = St.AIR
	_air_t = AIR_RISE
	velocity = velocity.limit_length(AIR_SPEED)


## 空战中按 F：向镜头前方破空，转为光遁赶路
func _air_to_fly() -> void:
	caster.cancel()
	st = St.FLY
	flight.launch(cam.flat_forward())


## 空战中碰到地面 / 平台顶面：落地，回到地面状态
func _land() -> void:
	caster.cancel()
	st = St.GROUND
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	velocity = Vector3(velocity.x, 0.0, velocity.z).limit_length(8.0)
	Vfx.step_ring(global_position, Realm.line_color(realm))
	Vfx.dust(global_position, 8, 3.0, 0.8)
	Sfx.play("thud", -6.0)
	cam.add_trauma(0.06)


## 闪现：沿移动方向（没有方向输入时沿镜头朝向）以 blink_spd 冲过 blink 米。
## 闪现：人形音爆突进（画面在 fl_ctl.gd 的 dash_burst / dash_trail）。飞行 / 空战中方向含镜头俯仰；地面上只取水平方向。
## 地面上是"闪避"：距离短（DODGE_DIST）、全程无敌。闪现优先级最高：出招任何阶段、弹开、受击、
## 架势崩溃都能直接打断（只有倒地、处决出刀前不行，见 PlayerMelee.can_dodge）；空战法术三段 / 连发、起飞上升也都能打断。
## 闪避后的下一次攻击会一步冲到敌人身前出手（见 PlayerMelee 的 _try_warp，打怪才有）。返回是否闪出去了
func blink() -> bool:
	# 触屏可直接调用此入口，仍须服从本人受击位移。
	if room_forced:
		return false
	var dist: float = realm["blink"]
	if dist <= 0.0 or _blink_cd > 0.0 or _dash_left > 0.0 or ult.active or st == St.DIVE or dead or _downed:
		return false
	var ground := st == St.GROUND
	if ground and not melee.can_dodge():
		return false
	if air.sup_t > 0.0:
		return false      # 12-01 神识压制：地上 / 空中都闪不了
	if st == St.AIR and not air.can_blink():
		return false
	if st == St.TAKEOFF and not flight.takeoff_can_blink():
		return false      # 起飞下蹲蓄力那 0.16 秒：还没蹬出去（进缓冲，蹬出去后接着闪）
	if _kit_hook("blink_press") and bool(kit.call("blink_press")):
		return true      # 2026-12-02 凡阶 3C：这次闪现归传承 kit（逐影瞬移到飞星 / 枯木拔根 / 飞花回神）；次数 / 冷却 kit 自己扣
	if hero_id != "" and st == St.AIR and air.state != air.A.BLOWN:
		if dash_n < 1.0:
			return false      # 英雄档：闪现次数用完了，等它回
		dash_n -= 1.0
	if st == St.TAKEOFF:
		st = St.FLY  # 起飞上升中也能闪：直接转入飞行，带着闪现冲出去
	caster.cancel()
	if st == St.AIR:
		air.on_blink()
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var b := _fly_basis() if st == St.FLY or st == St.AIR else Basis(Vector3.UP, cam.yaw)
	var dir := b * Vector3(iv.x, 0.0, iv.y)
	if dir.length() < 0.1:
		# 地面没有方向输入：近战中向后撤步，否则沿镜头朝向
		dir = b * (Vector3.BACK if ground and melee.engaged() else Vector3.FORWARD)
	_dash_dir = dir.normalized()
	_dash_spd = realm["blink_spd"]
	if ground:
		dist = DODGE_DIST
		_dash_spd = DODGE_SPD
		_dodge_age = 0.0
		_dodge_from = global_position
		_dodge_perfect = false
		melee.on_dodge()
	_dash_left = dist
	_blink_cd = dist / _dash_spd + (DODGE_CD if ground else BLINK_CD_AIR)
	velocity = _dash_dir * _dash_spd
	if is_light_mode():
		_set_dun(true)
	# 2026-12-17 用户：短按闪避不复用冲刺（长按）的破空环 / 速度线 / 燃烧，改回人形残影：起点一道，沿途每 _ghost_step 米一道（_dash）
	#flight.dash_burst(_dash_dir, ground)      # 身后一圈破空环 + 贴身速度线；空中身前顶起气浪 / 火
	_ghost_d = 0.0
	_ghost_step = maxf(GHOST_STEP, dist / GHOST_MAX) * (2.0 if Vfx.lite else 1.0)
	Vfx.body_ghost(visual, _ghost_color(), 0.55, 0.3)
	cam.fov_punch(3.5 if ground else 5.0)
	cam.add_trauma(0.06 if ground else 0.08)
	Sfx.play("dodge", -7.0, 1.0)
	return true


## 地面闪避无敌中（闪避全程 + 收尾一小段）
func dodge_iframes() -> bool:
	if is_invuln():
		return true      # 2026-11-24 出生无敌等（player_melee.receive_attack 问的是这个：地面挨打也打不到）
	return _dodge_age < DODGE_DIST / DODGE_SPD + DODGE_IFRAME_TAIL or (_dodge_age < INF and _dash_left > 0.0)


## 敌人判定帧落在这个窗口里就是完美闪避（每次闪避只触发一次）
func in_perfect_window() -> bool:
	return not _dodge_perfect and _dodge_age <= PERFECT_WIN


## 闪避开始时站的位置（判定"本来会不会被砍中"用）
func dodge_origin() -> Vector3:
	return _dodge_from


## 完美闪避（由刀客在判定帧调用）：画面骤慢再加速；原地留一道残影；1s 内的下一次攻击冲到它身前
func perfect_dodge(src: Node3D) -> void:
	_dodge_perfect = true
	var lc := Realm.line_color(realm)
	var c := Color.WHITE.lerp(lc, 0.35)
	Combat.slowmo(0.12, 0.38, 0.5)
	Vfx.body_ghost(visual, c, 0.7, 0.6)
	Vfx.perfect_dodge(center(), src.global_position + Vector3(0, 1.0, 0), lc)
	Sfx.play("perfect", -2.0)
	cam.fov_punch(-7.0)
	cam.add_trauma(0.12)
	melee.arm_warp(src, true)


## 立刻结束闪避（闪避中按攻击：直接接冲刺斩）
func stop_dash() -> void:
	if _dash_left <= 0.0:
		return
	_dash_left = 0.0
	velocity = Vector3.ZERO
	if is_light_mode() and st == St.GROUND:
		_set_dun(false)


## 瞬移到 pos（打怪时的瞬身、招架反斩；真人斗法不走这里）：原地留残影，沿途一道细光，落点一圈收拢的细环；镜头平滑追上去
func warp_to(pos: Vector3, yaw: float) -> void:
	var lc := Realm.line_color(realm)
	var from := center()
	Vfx.body_ghost(visual, _ghost_color(), 0.6, 0.35)
	var old := global_position
	global_position = pos
	velocity = Vector3.ZERO
	face_now(yaw)
	Vfx.warp_line(from, center(), lc)
	cam.warp_follow(old - pos)
	cam.fov_punch(6.0)
	Sfx.play("warp", -4.0)


func _ghost_color() -> Color:
	return Color.WHITE.lerp(Realm.line_color(realm), 0.6)


## 按实际位移扣减剩余距离：长帧、贴地滑动都不会让闪现变短；真被挡住（走不到预期三成）才提前结束
func _dash(dt: float) -> void:
	var want := minf(_dash_spd * dt, _dash_left)
	var from := global_position
	velocity = _dash_dir * (want / maxf(dt, 1e-4))
	move_and_slide()
	if global_position.y < 0.0:
		global_position.y = 0.0
	var moved := (global_position - from).dot(_dash_dir)
	_dash_left -= maxf(moved, 0.0)
	#flight.dash_trail(maxf(moved, 0.0))      # 沿途甩几道贴身的速度线（2026-12-17 改成闪避残影，见 blink）
	_ghost_d += maxf(moved, 0.0)
	if _ghost_d >= _ghost_step:
		_ghost_d = fmod(_ghost_d, _ghost_step)
		Vfx.body_ghost(visual, _ghost_color(), 0.45, 0.26)
	if _dash_left <= 0.01 or moved < want * 0.3:
		_end_dash()


func _end_dash() -> void:
	_dash_left = 0.0
	if Vector2(_dash_dir.x, _dash_dir.z).length() > 0.1:
		face_now(atan2(-_dash_dir.x, -_dash_dir.z))
	if st == St.FLY:
		# 空中：带着巡航速度继续飞，不在半空急停（下一帧 fl_ctl.gd 的 tick 接过这个速度）
		velocity = _dash_dir * flight_speed()
	elif st == St.AIR:
		velocity = _dash_dir * AIR_SPEED * 0.6
	else:
		velocity = Vector3(_dash_dir.x, 0.0, _dash_dir.z) * 6.0


## 高速机动开关（玩法）：通知飞剑阵同步收起
func _set_dun(on: bool) -> void:
	if dun_active == on:
		return
	dun_active = on
	dun_changed.emit(on)


# ---------- 每帧 ----------

## 2026-12-02 凡阶 3C 接口（.claude/skills/inherit-forge/references/framework.md 第十一节）：传承 kit 的可选钩子。
## kit 没写这些方法 = 和原来一模一样（只多一次 has_method）。
##   drive_move(dt, want) -> Variant   空战 / 地面自由移动时问一次：返回 Vector3 = 这一帧的速度（接管），null = 照常
##   jump_press() -> bool              按跳的那一下：true = 归 kit（不腾空 / 不起飞）
##   blink_press() -> bool             闪现（常规禁闪检查过了之后、扣次数之前）：true = kit 自己做了这次闪现
var kit_drv := false      # 这一帧移动是 kit 的 drive_move 接管的（疾行的遁光 / 镜头拉远不出）


func _kit_hook(m: String) -> bool:
	return kit != null and is_instance_valid(kit) and kit.has_method(m)


func _kit_drive(dt: float, want: Vector3) -> Variant:
	if not _kit_hook("drive_move"):
		return null
	return kit.call("drive_move", dt, want)


func _kit_jump() -> bool:
	return _kit_hook("jump_press") and bool(kit.call("jump_press"))


# 主角的帧更新只省重复的变换访问，基线保留原来的写入顺序。
# 总开关与单项对照需共用PF-98b 的取值。
static var _pf98b_base: bool = PerfFlags.baseline("PF-98b")
# PF-182：身体这几个节点下面挂着整副关节，写一次变换就要往下通知一遍。每帧先算完再写一次，值没变就不写。
static var _pf182_base: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())


func _process(dt: float) -> void:
	kit_drv = false
	_blink_cd -= dt
	dash_n = minf(dash_n + dt / DASH_REGEN, DASH_MAX)
	if _dodge_age < INF:
		_dodge_age += dt
		if _dodge_age > 1.0 or st != St.GROUND:
			_dodge_age = INF
	if _shift_t >= 0.0:
		_shift_t += dt
	# 受击前的瞬身余程与按下缓冲都不能跨过房间回拉。冷却、角色和技能时钟照常推进。
	if room_forced:
		stop_dash()
		_blink_buf = 0.0
		_shift_t = -1.0
	if _blink_buf > 0.0:
		_blink_buf -= dt
		if blink():
			_blink_buf = 0.0
	melee.tick(dt)
	caster.tick(dt)
	air.tick(dt)
	ult.tick(dt)
	if kit != null:
		kit.call("tick", dt)
	if fruit != null:
		fruit.call("tick", dt)      # 化龙计时 / 虚弱 / 冷却；化龙中也替英雄 kit tick
	if _downed:
		melee.rig.w_up_target = 1.0      # 趴着：上身、腿都交给倒地姿势（player_melee 的 tick 按它自己的状态写过一遍）
		melee.rig.w_leg_target = 1.0
	# 本人位置已由同步帧校正，再执行本地移动会把输入速度叠到受击推力上。
	if room_forced:
		velocity = Vector3.ZERO
		if st == St.AIR:
			_air_t += dt
	elif ult.active:
		velocity = Vector3.ZERO  # 大罡剑阵：原地定身
	elif _dash_left > 0.0:
		_dash(dt)
	else:
		match st:
			St.GROUND:
				_ground(dt)
			St.TAKEOFF:
				_takeoff(dt)
			St.FLY:
				_fly(dt)
			St.AIR:
				_air(dt)
			St.DIVE:
				_dive(dt)
	if _slam_t >= 0.0:
		_slam_t += dt
		if _slam_t >= SLAM_RECOVER or st != St.GROUND:
			_slam_t = -1.0
	# 常态在边界内，避开两次世界变换写入。触边仍按原顺序夹 X、Z。
	var pos: Vector3 = global_position
	if _pf98b_base or pos.x < -bound or pos.x > bound or pos.z < -bound or pos.z > bound:
		global_position.x = clampf(global_position.x, -bound, bound)
		global_position.z = clampf(global_position.z, -bound, bound)
	var fx: float = realm["fx"]
	var ratio := 0.0
	if st == St.FLY:
		ratio = speed() / flight_speed()
	cam.set_speed(ratio, fx)
	cam.vertigo_on = st == St.FLY and dun_active and realm_idx >= 3
	_air_boost_tick(dt)
	flight.visual_tick(dt)      # 燃烧热度 / 音爆 / 飞行姿势的程度（在 _update_visuals 之前：姿势这一帧就用）
	_update_visuals(dt)


## 空战疾行（长按 Shift 加速，且有方向输入）：前冲 / 左右平移分量交给镜头（CameraRig.air_boost）和身体姿态（_boost_pose）；
## 刚按住时迸一圈破空细环；疾行中身前是气流罩（fl_ctl.visual_tick）、身后拖一束细风丝
func _air_boost_tick(dt: float) -> void:
	var want := Vector2.ZERO
	var iv := Vector2.ZERO
	if st == St.AIR and sprinting() and not ult.active and _dash_left <= 0.0 and not air.busy() and not air.riding() and not kit_drv:      # 驭龙：疾游的镜头 / 尾迹归驭龙控制器；传承 kit 接管移动（kit_drv）时也不出
		iv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		want = Vector2(iv.x, maxf(-iv.y, 0.0)).limit_length(1.0)
	cam.air_boost = want
	if want == Vector2.ZERO and not _boost_on and _boost == Vector2.ZERO and (_boost_wind == null or not _boost_wind.emitting):
		return      # 没在疾行、也收干净了：下面都是零
	_boost = _boost.lerp(want, 1.0 - exp(-6.0 * dt))
	if want == Vector2.ZERO and _boost.length_squared() < 1.0e-10:
		_boost = Vector2.ZERO
	var on := want.length() > 0.1
	if on and not _boost_on:
		var d := _fly_basis() * Vector3(iv.x, 0.0, iv.y)
		d = d.normalized() if d.length_squared() > 1e-4 else _fly_basis() * Vector3.FORWARD
		Vfx.dash_start(center(), d, Realm.line_color(realm), 0.4)
		Sfx.play("swing", -10.0, 0.7)
		cam.fov_punch(3.0)
		cam.add_trauma(0.05)
	_boost_on = on
	var fast := on and speed() > AIR_SPEED * 1.15
	if _boost_wind != null:
		if _boost_wind.emitting != fast:
			_boost_wind.emitting = fast
		if fast:
			var wf := velocity.normalized()
			_boost_wind.global_basis = Basis.looking_at(wf, Vector3.UP if absf(wf.dot(Vector3.UP)) < 0.98 else Vector3.BACK)


## 空战疾行姿态：叠在 hero.animate 之后——双臂向后斜掠、两腿并拢后拖、前冲时抬头看路（前倾 / 侧倾在 body_root 上）
func _boost_pose() -> void:
	var k := clampf(_boost.length(), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	if k <= 0.001:
		return
	hero.arm_l.rotation.x = lerpf(hero.arm_l.rotation.x, -1.05, k)
	hero.arm_r.rotation.x = lerpf(hero.arm_r.rotation.x, -1.05, k)
	hero.arm_l.rotation.z = lerpf(hero.arm_l.rotation.z, -0.32, k)
	hero.arm_r.rotation.z = lerpf(hero.arm_r.rotation.z, 0.32, k)
	hero.leg_l.rotation.x = lerpf(hero.leg_l.rotation.x, -0.3, k)
	hero.leg_r.rotation.x = lerpf(hero.leg_r.rotation.x, -0.42, k)
	hero.head.rotation.x = lerpf(hero.head.rotation.x, 0.3 * _boost.y, k)


func _ground(dt: float) -> void:
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Basis(Vector3.UP, cam.yaw) * Vector3(iv.x, 0.0, iv.y)
	var spd := (10.0 if sprinting() else 6.0) + realm_idx * 0.6
	if _downed:
		spd = (6.0 + realm_idx * 0.6) * DOWN_SPEED      # 重伤倒地：爬着走
	var on_floor := is_on_floor()
	# 近战：出招/受击时移动交给招式（踏步、滑退）；顿帧期间战斗对象整体定格
	var mdt := dt
	var want := dir * spd
	var acc := 70.0 if on_floor else 22.0
	var slam_lock := _slam_t >= 0.0 and _slam_t < SLAM_LOCK
	if slam_lock:
		want = Vector3.ZERO  # 砸地蹲伏：先定住一拍
	if melee.engaged():
		mdt = Combat.cdt(dt)
		if sprinting() and not melee.busy():
			want = dir * (spd * 0.8)
		want *= melee.move_mul() * (0.55 if air.sup_t > 0.0 else 1.0)      # 12-01 神识压制：地上也走得慢
		if melee.drives_motion():
			want = melee.drive_vel
			acc = 160.0
	# 2026-12-02 凡阶 3C：传承 kit 接管地面移动（冲浪 / 骑旋风 / 扎根不动 / 红线线长…）—— 返回 Vector3 = 这一帧的速度；按跳交给 kit
	if not melee.drives_motion() and not slam_lock and not _downed:
		var kv: Variant = _kit_drive(dt, want)
		if kv is Vector3:
			kit_drv = true
			velocity = kv
			if Input.is_action_just_pressed("jump"):
				_kit_jump()
			move_and_slide()
			var kh := Vector2(velocity.x, velocity.z)
			if kh.length() > 0.5:
				_facing = lerp_angle(_facing, atan2(-velocity.x, -velocity.z), 1.0 - exp(-12.0 * dt))
				_bob += dt * kh.length() * 1.6
			return
	var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(want, acc * mdt)
	velocity.x = hv.x
	velocity.z = hv.z
	if melee.vy_set:
		velocity.y = melee.vy  # 空中招式接管竖直速度：空斩悬停、空中弹反弹起
	elif on_floor:
		if Input.is_action_just_pressed("jump") and not slam_lock:
			if _kit_jump():
				pass      # 2026-12-02 凡阶 3C：这一下按跳归传承 kit（飞瀑浪尖腾跃等）
			elif is_light_mode():
				take_air()
			else:
				jump()
	else:
		# 2026-11-20：低境界（炼气 / 筑基，没有腾空空战）跳起来之后再按一下跳 = 御剑起飞。
		# 手机上就是连点两下「跳」（原来只有长按 0.4 秒这一种，很多人不知道炼气也能飞）；键盘是空格两下，F 照旧
		if Input.is_action_just_pressed("jump") and not is_light_mode() and not slam_lock and not melee.busy() and not dead:
			_kit_jump()
			# 2026-12-17：通用飞行入口注释掉（见 _unhandled_input），二段跳不再起飞
			#if not _kit_jump():
			#	toggle_flight()
			return
		velocity.y -= GRAVITY * mdt * melee.grav_mul
	if melee.engaged() and Combat.frozen():
		pass  # 顿帧：不位移
	else:
		move_and_slide()
	if melee.has_face:
		_facing = lerp_angle(_facing, melee.face_yaw, 1.0 - exp(-(30.0 if melee.busy() else 14.0) * mdt))
	elif dir.length() > 0.1 and melee.move_mul() > 0.0:
		_facing = lerp_angle(_facing, atan2(-dir.x, -dir.z), 1.0 - exp(-12.0 * dt))
	if dir.length() > 0.1 and not melee.busy():
		_bob += mdt * hv.length() * 1.6


## 地面起跳
func jump() -> bool:
	# 触屏可直接调用此入口，仍须服从本人受击位移。
	if room_forced:
		return false
	if st != St.GROUND or not is_on_floor() or not melee.can_jump() or _downed:
		return false
	velocity.y = 8.5 + realm_idx * 1.2
	melee.on_jump()
	Sfx.play("jump", -13.0)
	return true


## 受击抖动：顿帧期间身体原地小幅乱抖（只动 body_root 的水平偏移）
func hit_shake(sec: float) -> void:
	_shake = maxf(_shake, sec)


func _takeoff(dt: float) -> void:
	# 2026-12-14 FL-02：下蹲蓄力一拍 → 蹬地爆发上冲（先猛后缓）→ 不等停稳直接转入飞行，都在 scripts/flight/fl_impact.gd
	flight.takeoff_tick(dt)


## 镜头俯仰 → 飞行俯仰：默认俯视角对应平飞，低头/抬头到镜头极限时接近垂直下降/上升
func _fly_pitch() -> float:
	var p := cam.pitch - CameraRig.PITCH_DEFAULT
	var lim := (CameraRig.PITCH_MAX - CameraRig.PITCH_DEFAULT) if p > 0.0 else (CameraRig.PITCH_DEFAULT - CameraRig.PITCH_MIN)
	return clampf(p / lim, -1.0, 1.0) * PI * 0.47


func _fly_basis() -> Basis:
	return Basis.from_euler(Vector3(_fly_pitch(), cam.yaw, 0.0))


func flight_speed() -> float:
	# 巡航、冲刺和特效统一读取境界速度，避免它们采用不同档位。
	return float(realm["speed"])


func _fly(dt: float) -> void:
	if is_light_mode() and Input.is_action_just_pressed("jump"):
		_fly_to_air()
		return
	# 2026-12-14 超能飞行：惯性加速 / 拐弯 / 加力 / 升限 / 耗蓝 / 撞穿建筑都在 fl_ctl.gd（方向仍然完全跟随镜头）
	flight.tick(dt)


## 空战：人形悬空，移动方向跟随镜头（低头下降、抬头上升），没有输入时就地悬停；
## 刚腾空的 AIR_RISE 秒内向上托起。往下飞碰到地面 / 平台顶面即落地
func _air(dt: float) -> void:
	_air_t += dt
	if room_charge:
		velocity = Vector3.ZERO
		return
	if Input.is_action_just_pressed("jump"):
		_kit_jump()      # 2026-12-02 凡阶 3C：空战里按跳归传承 kit（踏云 / 荡丝）；kit 没写 = 和原来一样（空战按跳本来不做事）
	if air.drives():
		# 拳脚出招 / 突进 / 受击：位移交给招式；顿帧时原地定格
		if not Combat.frozen():
			velocity = air.drive_vel
			move_and_slide()
			if global_position.y < 0.0:
				global_position.y = 0.0
		return
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := _fly_basis() * Vector3(iv.x, 0.0, iv.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var want := dir * AIR_SPEED * (AIR_SPRINT if sprinting() else 1.0) * air.move_mul()
	# 与 air_melee.move_mul 顺序相同，只减主动速度，原有托举和余速不截断。
	want *= room_pace
	var rising := _air_t < AIR_RISE
	if rising:
		want.y = maxf(want.y, AIR_RISE_V * (1.0 - _air_t / AIR_RISE))
	# 2026-12-02 凡阶 3C：传承 kit 接管空战移动（滑翔 / 荡丝 / 重力踏云 / 倒流…）—— 返回 Vector3 = 这一帧的速度。
	# 接管时不自动落地（kit 要落地调 kit_inherit.land_now()），疾行的遁光 / 镜头拉远也不出（_air_boost_tick 看 kit_drv）
	var kv: Variant = _kit_drive(dt, want)
	if kv is Vector3:
		kit_drv = true
		velocity = kv
		move_and_slide()
		if global_position.y < 0.0:
			global_position.y = 0.0
		return
	# air_melee._tick_dash 的初速、转向与近身阻挡，仍走原来的天花板和碰撞。
	var pushing := room_wind.is_finite() and not room_charge and sprinting() and iv.length() > 0.3
	if pushing:
		var axis := dir.normalized()
		if _wind_t == 0.0:
			_wind_v = axis * maxf(velocity.dot(axis), air.DASH_SPD * 0.4)
		_wind_t += dt
		_wind_v = _wind_v.lerp(axis * air.DASH_SPD * clampf(_wind_t / air.DASH_ACC, 0.5, 1.0), 1.0 - exp(-air.DASH_TURN * dt))
		var delta_to := room_wind - center()
		var n := delta_to.normalized()
		var into := _wind_v.dot(n)
		velocity = _wind_v - n * maxf(0.0, into - maxf(0.0, delta_to.length() - room_gap) * 10.0)
	else:
		if _wind_t > 0.0:
			velocity = velocity.limit_length(AIR_SPEED * 1.6)
			_wind_t = 0.0
		velocity = velocity.move_toward(want, AIR_ACC * (3.0 if rising else 1.0) * dt)
	var ceil_h := float(realm["ceiling"])
	if ceil_h > 0.0:
		ceil_h += ground_ref
	if ceil_h > 0.0 and global_position.y > ceil_h - 3.0:
		# 飞行高度上限（炼气 / 筑基）：快到了就不再往上升。2026-11-21 改：已经在上限之上（脚下突然空了——断崖、海、云海、炸出来的坑，
		# 上限跟着地面一起掉下去）时只是不许再升，不往下拽；原来按 (上限 - 高度) × 2 往下拉，飞过深坑会被拽进坑里
		velocity.y = minf(velocity.y, maxf((ceil_h - global_position.y) * 2.0, 0.0))
	var vy := velocity.y
	move_and_slide()
	if global_position.y < 0.0:
		global_position.y = 0.0
	if not rising and vy <= 0.5 and _touching_floor():
		_land()


func _touching_floor() -> bool:
	if global_position.y <= 0.02:
		return true
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y > 0.7:
			return true
	return false


func _update_visuals(dt: float) -> void:
	var spd := speed()
	var base := flight_speed()
	var flying := st != St.GROUND
	var light := is_light_mode()

	# 高速机动（dun_active）判定：闪现全程 + 起飞全程 + 飞行中有速度时。进/出用不同阈值，悬停附近不闪；
	# 空战中长按 Shift 疾行时也算（施法 / 出招中除外）
	var want := false
	if light and (st == St.TAKEOFF or st == St.FLY or _dash_left > 0.0):
		want = _dash_left > 0.0 or st == St.TAKEOFF or spd > base * (0.08 if dun_active else 0.2)
	elif st == St.AIR and _boost_on and not caster.busy() and not ult.active and not air.busy():
		want = true
	if st == St.DIVE:
		want = true  # 俯冲全程
	_set_dun(want)

	var hspd := Vector2(velocity.x, velocity.z).length()
	if ult.active:
		_facing = lerp_angle(_facing, ult.face_yaw, 1.0 - exp(-20.0 * dt))
	elif st == St.AIR and _dash_left <= 0.0:
		# 空战：面朝镜头方向（左右是平移），施法时转向目标
		var fy := cam.yaw
		var rate := 8.0
		if caster.busy():
			fy = caster.face_yaw
			rate = 20.0
		elif air.has_face:
			fy = air.face_yaw
			rate = 30.0 if air.busy() else 12.0
		_facing = lerp_angle(_facing, fy, 1.0 - exp(-rate * dt))
	elif flying and hspd > 1.0:
		_facing = lerp_angle(_facing, atan2(-velocity.x, -velocity.z), 1.0 - exp(-10.0 * dt))
	if _pf182_base:
		visual.rotation.y = _facing
	else:
		var turn_was := visual.rotation
		var turn := turn_was
		turn.y = _facing
		if absf(turn.y - turn_was.y) > 1.0e-5 or turn.x != turn_was.x or turn.z != turn_was.z:
			visual.rotation = turn

	# 身体姿态：地面走路起伏，御剑前倾，空战随速度微微前倾
	var grounded := not flying and is_on_floor()
	var lean := 0.0
	if st == St.AIR:
		# 疾行前冲再多压低上身，像破空俯冲
		lean = -clampf(hspd / AIR_SPEED, 0.0, 1.5) * 0.15 - 0.35 * _boost.y
		if air.busy():
			lean = 0.0  # 拳脚出招：前倾交给招式姿势（spin 节点）
	elif not flying:
		lean = -clampf(hspd / 12.0, 0.0, 1.0) * 0.12
	var sq := flight.squash(_slam_squash() if _slam_t >= 0.0 else 0.0)      # 砸地蹲伏 + 起飞下蹲 / 蹬出去拉长 / 落地屈膝（fl_impact.gd）
	# 两个轴用同一条跟随曲线，共用系数而保留原来的欧拉角写入顺序。
	var lean_k: float = 1.0 - exp(-8.0 * dt)
	if _pf182_base or _pf98b_base:
		body_root.rotation.x = lerpf(body_root.rotation.x, lean, lean_k)
		body_root.rotation.z = lerpf(body_root.rotation.z, -0.42 * _boost.x, 1.0 - exp(-8.0 * dt) if _pf98b_base else lean_k)  # 疾行侧移：向移动方向侧倾
		if sq > 0.0:
			body_root.rotation.x = -0.32 * sq  # 砸地蹲伏：上身前压
	else:
		var tilt_was := body_root.rotation
		var tilt := tilt_was
		tilt.x = lerpf(tilt.x, lean, lean_k) if sq <= 0.0 else -0.32 * sq
		tilt.z = lerpf(tilt.z, -0.42 * _boost.x, lean_k)
		# 只会越来越近、永远到不了：差不到十万分之一弧度就算到位，不然站着也每帧重写整副关节
		if sq <= 0.0 and absf(tilt.x - lean) < 1.0e-5:
			tilt.x = lean
		if absf(tilt.z + 0.42 * _boost.x) < 1.0e-5:
			tilt.z = -0.42 * _boost.x
		if tilt != tilt_was:
			body_root.rotation = tilt
	# 砸地蹲伏压扁 / 蹬出去拉长（脚底是原点，压扁不会陷进地里）
	var squash := Vector3(1.0 + 0.4 * sq, 1.0 - 0.34 * sq, 1.0 + 0.4 * sq)
	if _pf182_base or body_root.scale != squash:
		body_root.scale = squash
	# 摆位各分量先落进同一个 Vector3，保留分量精度和随机取样顺序，只提交最终位置。
	var body_pos: Vector3 = Vector3(0.0, absf(sin(_bob)) * 0.05 if grounded else 0.0, 0.0)
	if _pf98b_base:
		body_root.position.y = body_pos.y
	if flying:
		body_pos.y = 0.12 + sin(Time.get_ticks_msec() * 0.003) * 0.04
		if _pf98b_base:
			body_root.position.y = body_pos.y
		body_pos.y -= 0.72 * air.lie_k()  # 被砸到地面：躺平贴地
		if _pf98b_base:
			body_root.position.y = body_pos.y
	if _shake > 0.0:
		_shake -= minf(dt, Combat.MAX_DT)
		var a := 0.035 * clampf(_shake / 0.1, 0.0, 1.0)
		body_pos.x = randf_range(-a, a)
		body_pos.z = randf_range(-a, a)
	if _pf98b_base:
		body_root.position.x = body_pos.x
		body_root.position.z = body_pos.z
	elif _pf182_base or body_root.position != body_pos:
		body_root.position = body_pos
	if _ascend >= 0.0:
		_update_ascend(dt, grounded)
	var move := clampf(hspd / 7.0, 0.0, 1.0) if grounded and not melee.busy() else 0.0
	var adt := Combat.cdt(dt) if melee.engaged() or air.busy() else dt
	hero.animate(adt, _bob, move, not flying and not grounded, flying)
	melee.post_animate(adt)
	var spun: Vector3 = air.spin_euler() if st == St.AIR else Vector3.ZERO
	if _pf182_base or spin.rotation != spun:
		spin.rotation = spun
	if _boost != Vector2.ZERO:
		_boost_pose()  # 放在施法姿势之前：边疾行边施法时手臂听施法的
	# 两边的 apply_pose 自己也不理这么小的程度，省掉每帧两次空调用
	if caster._pose > 0.018:
		caster.apply_pose(hero)
	if ult._pose > 0.018:
		ult.apply_pose(hero)
	flight.pose(dt)      # 超人式飞行姿势：整身朝飞行方向趴平、拐弯侧倾（起飞举拳上升、俯冲头朝下）
	# 2026-11-24 重伤倒地：整身往前趴下（脚底为轴），胸口垫高一点别扎进地里
	_down_k = move_toward(_down_k, 1.0 if _downed else 0.0, dt * 4.0)
	if _down_k > 0.0:
		var dk := _down_k * _down_k * (3.0 - 2.0 * _down_k)
		body_root.rotation.x = lerpf(body_root.rotation.x, -1.42, dk)
		body_root.position.y += 0.28 * dk
		if _downed and melee.rig.last_name != "hd_down" and melee.rig.time() > 0.35:
			melee.rig.play("hd_down")
	# 2026-11-24 持剑的英雄（苍鸿）：剑一直在手上（陨落时跟人一起不见）
	if blade_always() and melee.sword != null:
		melee.sword.visible = visual.visible
		if melee.sword.scale.x != 1.0:
			melee.sword.scale = Vector3.ONE
	melee_k = lerpf(melee_k, 1.0 if melee.engaged() else 0.0, 1.0 - exp(-6.0 * dt))

	if _wind != null:
		var wind_on := flying and int(realm["mode"]) == Realm.Mode.WIND and spd > 3.0
		if _wind.emitting != wind_on:
			_wind.emitting = wind_on
		if wind_on:
			# 风丝沿本地 +Z 喷出：让 -Z 对准飞行方向，丝就向身后掠
			var wf := velocity / spd
			_wind.global_basis = Basis.looking_at(wf, Vector3.UP if absf(wf.dot(Vector3.UP)) < 0.98 else Vector3.BACK)

	# 贴地犁地：高速机动（飞行 / 闪现 / 空战疾行）贴着地面时都有
	if dun_active:
		_dun_scrape(dt, spd)
	else:
		_scrape_cut()


## 遁光贴着地面飞：锋芒把地皮犁开，沿途留下一道地裂、两侧翻起碎石、溅起小碎块（ground_scar.gd）。不用觉醒，哪个境界都有。
## 每飞出一小段才往下探一次地面（一条射线）；离地高了、慢下来了、起飞 / 俯冲砸地途中都不出
func _dun_scrape(dt: float, spd: float) -> void:
	if spd < SCRAPE_SPD or st == St.DIVE or st == St.TAKEOFF or dead:
		_scrape_cut()
		return
	_scrape_acc += spd * dt
	if _scrape_acc < maxf(SCRAPE_STEP, spd * (0.11 if Vfx.lite else 0.07)):
		return
	_scrape_acc = 0.0
	var c := center()
	var g := Vector3(c.x, 0.0, c.z)
	var q := PhysicsRayQueryParameters3D.create(c, c + Vector3.DOWN * (SCRAPE_H + 0.5), collision_mask)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		if (hit["normal"] as Vector3).y < 0.6:
			_scrape_cut()      # 墙面 / 陡坡
			return
		g = hit["position"]
	elif Vfx.terrain_hook.is_valid():
		_scrape_cut()          # 有地形的关卡里脚下没探到地（水面上、悬崖外）
		return
	var h := c.y - g.y
	if h > SCRAPE_H or h < -0.5:
		_scrape_cut()
		return
	if not is_instance_valid(_scar):
		_scar = GroundScar.new()
		_scar.lite = Vfx.lite
		Vfx.root.add_child(_scar)
	_scar.add(g, velocity, (SCRAPE_H - h) / (SCRAPE_H - 1.2))


func _scrape_cut() -> void:
	if _scrape_acc != SCRAPE_STEP:
		_scrape_acc = SCRAPE_STEP      # 下次一贴地马上落第一个点
		if is_instance_valid(_scar):
			_scar.cut()


## 砸地蹲伏程度 0~1：触地瞬间压到底，SLAM_LOCK 后回弹站直
func _slam_squash() -> float:
	if _slam_t < 0.0:
		return 0.0
	if _slam_t < 0.04:
		return _slam_t / 0.04
	var u := clampf((_slam_t - 0.04) / (SLAM_RECOVER - 0.04), 0.0, 1.0)
	return 1.0 - u * u * (3.0 - 2.0 * u)
