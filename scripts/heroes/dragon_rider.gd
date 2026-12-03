extends Node
## 化龙二期 C「觉醒驭龙」（2026-11-27，设计 _tasks/fruit/DESIGN2.md §C）。
## 化龙中觉醒 → 开场演完（龙吟 / 英雄自己的觉醒招 + AwakenCine 的漫画帧）之后，玩家变成一条 22 米的实体神龙（觉醒金赤 + 身周金色龙气），
## 直接操控这条龙飞，到觉醒结束龙盘着收缩回人形（约 0.8 秒）；神龙降世（R 终结）从当前高度直接俯冲砸地，照旧收掉觉醒和化龙。
## 谁建 / 谁收：kit_dragon._layer_awaken 建（挂 player 下，名 "DragonRider"）→ begin()；_layer_awake_end → finish()；on_fruit_end → drop()。
## 阶段：WAIT 等开场演完 → GROW 龙从身上盘旋长出来（0.9 秒，无敌）→ RIDE 驭龙 → SHRINK 盘着缩回人形（0.8 秒，无敌）→ OUT 镜头混回跟随机位后自己释放。
## 分工（钩子都很小）：
##   · 飞行：air_melee.tick 在 riding() 时整个让开、转给 tick(dt)：这里算 drive_vel（玩家节点 = 龙头，受击点就是龙头一个球），
##     Player._air 照 drives() 用它 move_and_slide（墙 / 关卡的夹钳照旧生效）；地形：龙头离地至少 CLEAR，前面是坡 / 崖就抬头翻过去
##   · 镜头：_process（priority 10：Player 之后、CameraRig 之前）写 cam.cine_xf / cine_k —— 跟着龙的第三人称远景（离龙 ~18 米），
##     朝向照旧由鼠标 / 滑屏定（view_basis），停手时慢慢回到龙身后；进出都是平滑混合（0.8 / 0.6 秒），不切镜头
##   · 攻（air_melee.press_attack 转来）：三段 —— 龙首扑咬（短突进）→ 回身甩尾（尾巴真的横扫过去，身后一片）→ 龙焰火球（远程、落地爆炸）；
##     长按 = 龙息（kit.breath_begin，工作者 A 的可操控龙息内核，朝向跟镜头准星）
##   · 技能（kit_dragon._cast 转来 cast(i, aw)）：E 龙息 / 焚天从龙嘴出（按住喷、松手停）、Z 龙爪 / 裂空爪在龙头前、Q 摆尾（尾巴横扫）/ 龙卷绕龙身、
##     R 召龙 = 龙魂分身从龙身侧窜出冲锋 / 神龙降世从当前高度俯冲（交给 kit._sl_tick / _sl_land 收尾）
##   · 受击（air_melee.receive_attack 转来 take_hit）：伤害减半、不硬直不击飞；擒拿 / 对拳在 air_melee（_fruit_lock 认 riding）挡掉
##   · 联机：air_melee.pvp_flags 加 net_bits()（128 | RIDE_BIT / SHRINK_BIT：remote_player 画 22 米神龙、缩回）；一次性画面 remote_fx 号段 120 ~ 127
## 输入：PC = WASD 游（朝镜头方向，带俯仰）· 空格 升 · 右键 降 · Shift 按住 疾游 · 左键 三段 / 长按龙息 · E Z Q R 技能；
##       触屏 = 摇杆游 · 「升」（右上角原来的「飞」）· 「降」（御）· 「疾」（闪，按住）· 攻 · 四个技能键。
## 故意不写 class_name：kit_dragon 用 preload 引用。

const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const DragonCine := preload("res://scripts/heroes/dragon_cine.gd")
const Breath := preload("res://scripts/heroes/dragon_breath.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")

const LEN := 22.0
const GOLD := Color(1.0, 0.72, 0.25)
const AZURE := Color(0.45, 0.82, 1.0)
## 联机状态位（air_melee.pvp_flags 拼进去；remote_player 认）：驭龙中 = 128 | RIDE_BIT，收缩中 = 128 | SHRINK_BIT
const RIDE_BIT := 1 << 15
const SHRINK_BIT := 1 << 16
## 联机画面号（kit_dragon.remote_fx 把 120 ~ 127 转到这里的 remote_fx）
const FX_RIDE_ON := 120       # 龙从身上盘旋长出来：pos 人，dir 朝向
const FX_RIDE_OFF := 121      # 缩回人形：pos 人现身的地方
const FX_BITE := 122          # 龙首扑咬：pos 咬合处，dir 朝向，roll 1 = 咬中
const FX_LASH := 123          # 回身甩尾：pos 扫的圆心（地面），dir 往后，roll = 半径
const FX_ORB := 124           # 龙焰火球：pos 龙嘴，dir 飞的方向，roll = 飞多远（远端飞到头炸开）
const FX_RSUMMON := 125       # 龙魂分身：pos 从龙身侧哪出来，dir 冲的方向，roll = 侧向（±1）
const FX_GULP := 126          # 三期 §五 神龙降世吞咬：pos 龙嘴，dir 冲的方向，roll 0 = 冲出去（破空）/ 1 = 咬中 / 2 = 扑空
const KIT_FX_CLAW := 103      # = kit_dragon.FX_CLAW（爪痕，远端照旧按它画）
const KIT_SUM_EMERGE := 0.36  # = kit_dragon.SUM_EMERGE（召龙判定的时间窗按它算）
const VORTEX_FWD := 3.0       # 2026-12-03：驭龙龙卷的圆心在龙嘴前方多远

# ---- 飞行 ----
const CRUISE := 22.0          # 游动速度（米 / 秒）
const BOOST_K := 2.0          # 疾游倍率
const ACC := 30.0
const DEC := 18.0
const TURN := 2.1             # 偏航转速上限（弧度 / 秒）：巡航时转弯半径约 10 米，龙身弯得出弧
const TURN_B := 1.5           # 疾游时
const TURN_P := 1.6           # 俯仰转速
const PITCH_MAX := 1.15       # 最陡 66°
const RISE_V := 15.0          # 升 / 降（米 / 秒）
const CLEAR := 1.4            # 玩家节点（龙头下面 0.95 米）离地至少这么高：龙头脊线离地约 2.4 米
const CEIL := 150.0           # 离地最多这么高
const P0 := -0.44             # 驭龙的「平飞」镜头俯仰（往下看 25°）：镜头比这个抬 / 压超过 P_DEAD 才往上 / 往下飞
const P_DEAD := 0.12
# ---- 镜头 ----
const CAM_D := 34.0           # 离取景中心（龙头和前三分之一龙身之间）多远（2026-11-30 用户两次要再远：17 → 26 → 34，龙 22 米长，机位要在尾巴外头）
const CAM_SIDE := 6.0         # 机位往右挪一点：龙在画面偏左，身子斜着拉开（正后方看过去只剩一根竖条）
const CAM_IN := 0.8
const CAM_OUT := 0.6
const CAM_FOV := 58.0         # 视野收窄（长焦）：龙在画面里大、近处的龙身不被拉成一大坨
const FOLLOW_IDLE := 0.6      # 鼠标 / 滑屏停手这么久，镜头开始慢慢转回龙身后
const FOLLOW_K := 1.5
# ---- 阶段 ----
const GROW_T := 0.9
const GROW_TURNS := 1.15
const GROW_R := 3.6
const GROW_RISE := 7.0
const SHRINK_T := 0.8
# ---- 攻击 ----
const HURT_K := 0.5           # 驭龙期间受到的伤害倍率
const HOLD_T := 0.3           # 攻键按住这么久 = 龙息
const BITE_T := 0.52
const LASH_T := 0.66
const ORB_T := 0.72
const ORB_SPD := 58.0
const ORB_R := 6.0
const LASH_A := 1.25          # 甩尾：尾巴横扫的最大角度（弧度）
const M1BR_FUEL := 2.4        # 长按龙息：一口最长多久
const M1BR_CD := 1.2          # 一口喷完 / 松手后多久才能再喷
const CHAIN_KEEP := 0.9       # 一段打完这么久内再按接下一段
const BITE_U := 0.8           # 招式单位（× 觉醒 1.3 × 熟练）
const LASH_U := 0.9
const ORB_U := 1.1

enum Ph { WAIT, GROW, RIDE, SHRINK, OUT }
const PH_NAME := ["WAIT", "GROW", "RIDE", "SHRINK", "OUT"]

## 自检 / 排查用：最近一回驭龙是怎么收场的（finish 缩回 / drop 直接撤 + 化龙那边的结束原因 / 神龙降世交出去）
static var last_end := ""

var player: Player
var kit: Node                 # kit_dragon
var active := false           # GROW / RIDE / SHRINK：air_melee.riding() 看它
var ph := Ph.WAIT
var s: Node3D = null          # 神龙（dragon_serpent.gd）
var h_yaw := 0.0              # 龙头朝向（偏航 / 俯仰）
var h_pitch := 0.0
var spd := 0.0
var vy := 0.0
var last_cast := ""           # 自检：最近一次驭龙放的招（dr_e / dr_ae / dr_z …）
var stat := {"bite": 0, "lash": 0, "orb": 0, "orb_boom": 0, "breath": 0, "claw": 0, "tail": 0, "vortex": 0, "summon": 0, "dive": 0,
	"hits": 0, "hits_taken": 0, "dmg_taken": 0.0, "max_alt": 0.0, "max_spd": 0.0, "grow_at": -1.0}

var _t := 0.0
var _clock := 0.0
var _boost_k := 0.0
var _boost_on := false
var _yaw_rate := 0.0
var _c0 := Vector3.ZERO       # 变身 / 缩回的圆心
var _c_start := Vector3.ZERO  # 变身那一刻人在哪（龙从这儿长出来）
var _p_end := Vector3.ZERO
var _a_end := 0.0
var _a0 := 0.0
var _last_c := Vector3.INF    # 上一帧摆好的龙头（判有没有被别人瞬移）
var _cam_k := 0.0
var _cam_d := 9.0
var _piv := Vector3.INF
var _cam_own := false
var _occ_d := -1.0            # 遮挡拉近后现在允许的机位距离（-1 = 不限）
var _handoff := false         # 神龙降世交给 kit + dragon_cine 了：镜头不再碰
var _aura: Node = null
var _trail: Node = null
var _light: OmniLight3D = null
var _shrink_len := LEN
# 动作（一次只有一个：攻的三段 / 龙息 / 技能）
var _act := ""
var _act_t := 0.0
var _act_dur := 0.0
var _act_hit := 0
var _act_dir := Vector3.FORWARD
var _act_tg: Node3D = null
var _act_aw := false
var _chain_i := 0
var _chain_at := -10.0
var _buf_atk := 0.0
var _held := 0.0
var _m1br := false
var _m1br_cd := 0.0
var _e_br := false
var _br_fb: Node3D = null     # 龙息内核不在时的简易龙息（DragonFx.breath）
var _br_fb_t := 0.0
var _br_fb_tick := 0.0
var _br_fb_aw := false
var _orbs: Array = []
var _lash_side := 1.0
var _lash_k := 1.0            # 甩尾幅度倍率（Q 摆尾大一号、甩两下）
var _lash_two := false
var _pend: Array = []         # 变身途中按下的技能（变完再放）
# ---- 三期 §五（2026-11-30，工作者 G）：英雄觉醒中化龙（join）+ 神龙降世的索敌吞咬 ----
## join：kit_dragon._ride_start 设（英雄觉醒中吃化龙）。WAIT 这段 = 传承登场特写（InheritCine）：龙从人身后的地里冲起、盘到身后高处
## （特写机位在人正前方，越过肩头看得到），觉醒时间不走；特写一收 GROW 从龙现在的位置俯冲回人身上接成驭龙（不再从人身上一点点长出来）
var join := false
const ICINE_PATH := "res://scripts/inherit/inherit_cine.gd"
const JOIN_T := 1.35          # 盘到顶多久（特写约 1.4 ~ 1.8 秒）
const JOIN_RISE := 10.5       # 盘到离地多高
const JOIN_R := 3.4
const JOIN_BACK := 6.0        # 盘旋的轴在人身后多远
var _join_t := 0.0
var _join_h := Vector3.INF    # 龙头这会儿在哪（GROW 从这里接过去）
var _join_c := Vector3.ZERO
var _join_a0 := 0.0
var _join_roared := false
## 神龙降世（驭龙 R）有命中判定（§五）：龙头前方 ±60°、40 米内有敌方玩家 → 在最近的几个里随机锁一个，0.5 秒冲过去（残影 + 破空），
## 到了他还在 4 米内才算咬中：叼在嘴里（kit_dragon.gulp_hold：被擒、免控、跟着龙嘴）→ 拔高甩一下 → 照原终结技咬着他俯冲砸地；
## 没咬中 = 扑空收招（短硬直，R 进短冷却，觉醒照旧）；周围没有敌方玩家（只有野怪 / 什么都没有）= 跟原来一样从当前高度直接俯冲
const GULP_R := 40.0
const GULP_CONE := 1.0472     # ±60°
const GULP_NEAR := 4.0        # 「最近的几个」：比最近那个远不到 4 米（或 25%）的都在里面随机挑
const GULP_DASH := 0.5        # 冲过去多久
const GULP_VMAX := 115.0
## 2026-12-03 PvP 实测（_tasks/inherit/hualong/pvp_report.md 问题 4）：原来冲刺一路追着他现在的位置（每秒转 3.2 弧度），0.15 秒闪现 6 回只躲开 4 回
## （攻方这一端的木偶比他本人慢 0.1 ~ 0.2 秒，闪了照样被追上）。现在照 framework 第十三节的规矩：落点在按下那一刻定死（_g.aim），冲 GULP_DASH 秒到，
## 到了他离龙嘴 GULP_HIT_R 以外就扑空 —— 冲刺这 0.5 秒里闪现 / 全速横移都躲得开；站着不动、往前迎的照样被叼
const GULP_TURN := 3.2        # 冲刺中最多每秒转多少（弧度）：落点定死后只用来把龙头转向那一点
const GULP_HIT_R := 4.0       # 到了以后目标离龙嘴不超过这么远才算咬中
const GULP_WHIFF := 0.55      # 扑空收招
const GULP_MISS_CD := 4.0     # 扑空后 R 的冷却
const CHOMP_T := 0.9          # 叼住：拔高 + 甩
const CHOMP_RISE := 9.0
var _g := {}                  # 这一口（seek / chomp）的状态
var gulp_stat := {"seek": 0, "hit": 0, "miss": 0, "pool": 0, "dist": 0.0, "pick": "", "refused": 0}


func _init() -> void:
	name = "DragonRider"
	process_priority = 10


# ======================================================================
# 生命周期
# ======================================================================

## kit_dragon._layer_awaken 建好、挂上来之后调：先等开场演完
func begin() -> void:
	ph = Ph.WAIT
	_t = 0.0
	active = false
	if player != null and player.air != null:
		player.air.set("rider", self)


## 觉醒结束（kit_dragon._layer_awake_end）：变身前 = 直接撤；驭龙中 = 盘着缩回人形
func finish() -> void:
	last_end = "finish@%s" % PH_NAME[ph]
	match ph:
		Ph.WAIT:
			drop()
		Ph.GROW, Ph.RIDE:
			_shrink_begin()


## 立刻撤（化龙被强制结束 / 陨落 / 换英雄 / 复位）：龙散掉、人身放出来（陨落了就不放）、镜头交还
func drop() -> void:
	var why := str(player.fruit.get("last_end")) if (player != null and is_instance_valid(player) and player.fruit != null) else "?"
	if active:
		print("[rider] 驭龙中被撤掉（%s，化龙结束原因 %s）" % [PH_NAME[ph], why])
	last_end = "drop@%s(%s)" % [PH_NAME[ph], why]
	_breath_kill()
	_gulp_let_go("abort")      # 三期 §五：叼着人被撤掉（陨落 / 化龙被强制结束）→ 放开
	if s != null and is_instance_valid(s):
		if s.has_method("fade"):
			s.call("fade", 0.0, 0.25)
		else:
			s.queue_free()
	s = null
	_fx_stop()
	if player != null and is_instance_valid(player):
		if not player.dead and not _handoff:
			player.visual.visible = true
			if player.hero != null:
				player.hero.visible = true
	_release_cam()
	_detach()
	queue_free()


func _detach() -> void:
	active = false
	if kit != null and is_instance_valid(kit):
		if "soul_hidden" in kit:
			kit.set("soul_hidden", false)
		if kit.get("_rider") == self:
			kit.set("_rider", null)
	if player != null and is_instance_valid(player) and player.air != null and player.air.get("rider") == self:
		player.air.set("rider", null)


func _release_cam() -> void:
	if _cam_own and not _handoff and player != null and is_instance_valid(player) and player.cam != null:
		player.cam.cine_k = 0.0
	_cam_own = false


func _exit_tree() -> void:
	_fx_stop()
	_gulp_let_go("abort")
	if s != null and is_instance_valid(s):
		s.queue_free()
	s = null
	for o: Dictionary in _orbs:
		o["dead"] = true
	_release_cam()
	_detach()


## 还能不能接着驭龙（不能 = 等化龙 / 觉醒那边来收）
func _ok() -> bool:
	return player != null and is_instance_valid(player) and not player.dead and kit != null and is_instance_valid(kit) \
			and player.fruit != null and bool(player.fruit.get("active"))


func riding() -> bool:
	return active


## 驭龙中（变身 / 驭龙 / 缩回）的技能键都归这里（缩回中按的记缓冲，人形回来后照常放）
func wants_cast() -> bool:
	return active


func net_bits() -> int:
	match ph:
		Ph.GROW, Ph.RIDE:
			return 128 | RIDE_BIT
		Ph.SHRINK:
			return 128 | SHRINK_BIT
	return 0


func _cine_node() -> Node:
	if player == null:
		return null
	for n: Node in player.get_children():
		if n.get_script() == AwakenCine:
			return n
	return null


# ======================================================================
# 每帧：_process（镜头 / 龙身 / 龙气）+ tick（air_melee 在驭龙时转来：飞行 / 动作）
# ======================================================================

func _process(dt: float) -> void:
	_clock += dt
	if player == null or not is_instance_valid(player):
		queue_free()
		return
	if ph == Ph.WAIT:
		_wait(dt)
	if active and player.visual.visible and not player.dead:
		player.visual.visible = false      # 人化成了龙：别的系统（觉醒演出收尾 / 遁光现形）把人身放出来也按回去
	if active and s != null and is_instance_valid(s):
		_drive_body(dt)
		if _act == "chomp" and bool(_g.get("held", false)) and kit != null and is_instance_valid(kit):
			kit.call("gulp_hold_tick", _hold_xf())      # 三期 §五：叼着的人贴在龙嘴上（龙身这一帧刚摆好）
		if kit != null and is_instance_valid(kit):
			var so: Variant = kit.get("_soul")
			if is_instance_valid(so) and so is Node3D:
				(so as Node3D).visible = false      # 身边的小龙魂：玩家就是龙了（A 的 soul_hidden 是渐隐，这里兜底藏到底）
		_fx_tick(dt)
	if active:
		_last_c = player.center()
	_cam_update(dt)
	if ph == Ph.OUT:
		_t += dt
		if (_cam_k <= 0.001 and _t > 0.05) or _t > 2.0:
			_release_cam()
			_detach()
			queue_free()


## 开场还在演：AwakenCine 放开那一拍（_phase 2）起龙就开始长；没有演出（--no-awk-cine / headless）就等开场招放完
func _wait(dt: float) -> void:
	_t += dt
	if not _ok() or player.air.awake_t <= 0.0 or player.st != Player.St.AIR:
		if _t > 0.2:
			drop()
		return
	if join:
		_join_wait(dt)
		return
	var cn := _cine_node()
	var go := false
	if cn != null:
		go = int(cn.get("_phase")) >= 2 or _t > 3.0
	else:
		var a = player.air
		go = (_t > 0.12 and a.state != a.A.ATTACK) or _t > 1.6
	if go:
		_grow_begin()


## 传承登场特写（P 的 InheritCine）这会儿在不在放：先问它的静态接口，再找挂在 player / 场景上的那个节点
func _icine_node() -> Node:
	if player == null or not is_instance_valid(player):
		return null
	if ResourceLoader.exists(ICINE_PATH):
		var sc: Variant = load(ICINE_PATH)
		if sc is GDScript:
			for fn: String in ["node_of", "current", "playing_for"]:
				if (sc as GDScript).has_method(fn):
					var n: Variant = (sc as GDScript).call(fn, player)
					if n is Node and is_instance_valid(n):
						return n as Node
					break
	for n: Node in player.get_children():
		var sc2: Script = n.get_script()
		if sc2 != null and sc2.resource_path == ICINE_PATH and not n.is_queued_for_deletion():
			return n
	return null


## join 的 WAIT：特写期间龙从人身后升起；特写放完（或没有特写时变身动作收了）就接 GROW。这段不算觉醒时长（每帧把 air 刚扣的补回去）
func _join_wait(dt: float) -> void:
	player.air.awake_t += dt
	if s == null or not is_instance_valid(s):
		_join_rise_begin()
	_join_t += dt
	_join_drive()
	var ic := _icine_node()
	var go := false
	if ic != null:
		go = _t > 3.4
	else:
		go = _join_t >= JOIN_T + 0.1 or _t > 2.2      # 没有登场特写（还没接上 / 无头）：龙盘到顶就接（变身动作 GROW 那一下收掉）
	if go:
		_grow_begin()


## 龙（觉醒时预热好的那条 22 米金龙）从人身后的地里冲出来
func _join_rise_begin() -> void:
	var sv: Variant = kit.call("_primer_take") if kit.has_method("_primer_take") else null
	if sv is Node3D:
		s = sv as Node3D
	else:
		s = DragonBody.make_serpent(LEN)
		Vfx.root.add_child(s)
	if s.has_method("set_saddle"):
		s.call("set_saddle", false)
	if s.has_method("set_look"):
		s.call("set_look", true, 0.0)
	if s.has_method("set_alpha"):
		s.call("set_alpha", 1.0)
	if s.has_method("set_near_fade"):
		s.call("set_near_fade", 3.0, 6.5)
	var c := player.center()
	var f := Vector3(player.air._fwd().x, 0.0, player.air._fwd().z)
	f = f.normalized() if f.length_squared() > 1e-4 else player.cam.flat_forward()
	var ic := _icine_node()
	if ic != null and bool(ic.get("cam_ok")):
		var fd: Vector3 = ic.get("front_dir")      # 特写机位在人哪一侧（人 → 镜头）：龙在另一侧（越过人的肩头看得到）
		if fd.length_squared() > 1e-4:
			f = Vector3(fd.x, 0.0, fd.z).normalized()
	var gy := _floor(c)
	var base_y := gy if c.y - gy < 7.0 else c.y - 3.0
	_join_c = Vector3(c.x, base_y, c.z) - f * JOIN_BACK
	_join_a0 = atan2(f.z, f.x)      # 从靠人的那一侧冲出来
	_join_t = 0.0
	_join_roared = false
	s.set("length_m", LEN * 0.35)
	var h0 := _join_head(0.0)
	if s.has_method("reset"):
		s.call("reset", h0, Vector3.UP)
	if s.has_method("flash"):
		s.call("flash", 1.0, 0.4)
	_join_h = h0
	var g := Vector3(_join_c.x, base_y, _join_c.z)
	if kit.has_method("_intro_fx_erupt"):
		kit.call("_intro_fx_erupt", g, c.y - gy >= 7.0)
	QiFx.wave(g + Vector3.UP * 0.3, 8.0, GOLD, 0.6, false, 0.04)
	Sfx.play("quake", -6.0, 0.9)
	Sfx.play("boss_roar", -8.0, 1.0)
	if "soul_hidden" in kit:
		kit.set("soul_hidden", true)


func _join_head(u: float) -> Vector3:
	var e := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 1.7)
	var a := _join_a0 + 1.25 * TAU * e
	var r := lerpf(1.0, JOIN_R, smoothstep(0.0, 0.4, u))
	return _join_c + Vector3(cos(a) * r, lerpf(-2.5, JOIN_RISE, e), sin(a) * r)


## 每帧：盘到顶之后头悬着、轻轻起伏，朝人这边探；到顶那一下昂首龙吟
func _join_drive() -> void:
	if s == null or not is_instance_valid(s):
		return
	var u := clampf(_join_t / JOIN_T, 0.0, 1.0)
	var head := _join_head(u)
	if u >= 1.0:
		var over := _join_t - JOIN_T
		var to_p := player.center() + Vector3.UP * 2.5 - head
		head += to_p.normalized() * minf(over * 2.5, 2.0) + Vector3.UP * sin(over * 2.2) * 0.35
		if not _join_roared:
			_join_roared = true
			var hx := s.call("head_xf") as Transform3D
			if kit.has_method("_roar"):
				kit.call("_roar", hx.origin, (player.center() - hx.origin).normalized(), true, 0.8, true)
			player.cam.add_trauma(0.25)
	s.set("length_m", lerpf(LEN * 0.35, LEN, smoothstep(0.0, 0.85, u)))
	s.set_meta("curl_tag", "rider/WAIT/join")
	s.set("untangle", false)
	s.call("drive", head, Vector3.UP)
	_join_h = head
	var ic := _icine_node()
	if ic != null and "focus" in ic:
		ic.set("focus", head)      # 特写的视线往身后的龙那边偏一点（InheritCine 的 focus / focus_k）
		ic.set("focus_k", 0.35 * smoothstep(0.2, 0.8, u))


func tick(dt: float) -> void:
	if not active or not _ok():
		return
	var a = player.air
	var cdt := Combat.cdt(dt)
	var c := player.center()
	if _last_c != Vector3.INF and c.distance_to(_last_c) > 3.5:
		_on_warp(c - _last_c)      # 被别人挪了（走查摆位、回出生点）：圆心 / 镜头 / 龙身一起跟过去
	match ph:
		Ph.GROW:
			_tick_grow(dt, cdt)
		Ph.RIDE:
			_tick_ride(dt, cdt)
		Ph.SHRINK:
			_tick_shrink(dt, cdt)
	a.face_yaw = h_yaw
	a.has_face = true


func _move(v: Vector3) -> void:
	var a = player.air
	a.set("_drives", true)
	a.set("drive_vel", v)


## 被摆到了别处（走查 / 回出生点）：龙身在新位置沿朝向重新排开、镜头取景中心直接跳过去
func warp_reset() -> void:
	_last_c = player.center()
	_piv = Vector3.INF
	_c0 = player.center()
	_p_end = _c0
	if s != null and is_instance_valid(s) and ph == Ph.RIDE and s.has_method("reset"):
		s.call("reset", player.center(), _hv())


func _on_warp(d: Vector3) -> void:
	_c0 += d
	_c_start += d
	_p_end += d
	if _piv != Vector3.INF:
		_piv += d
	_last_c = player.center()
	if s != null and is_instance_valid(s) and ph == Ph.RIDE and s.has_method("reset"):
		s.call("reset", player.center(), _hv())


# ======================================================================
# 变身：龙从身上盘旋长出来
# ======================================================================

func _grow_begin() -> void:
	if not _ok():
		drop()
		return
	ph = Ph.GROW
	_t = 0.0
	active = true
	stat["grow_at"] = Time.get_ticks_msec() * 0.001
	var a = player.air
	if a.state != a.A.IDLE:
		a._to_idle()
	var cam := player.cam
	if cam.lock != null:
		cam.lock = null
		cam.duel = false
		a.set("_lock_node", null)
	if "soul_hidden" in kit:
		kit.set("soul_hidden", true)
	var c := player.center()
	var f := cam.flat_forward()
	_c_start = c
	_c0 = c + f * 4.5      # 盘旋的圆心往前挪：龙头别从身后的跟随镜头跟前擦过去（最近也隔着 9 米多）
	h_yaw = atan2(-f.x, -f.z)
	h_pitch = 0.0
	spd = 0.0
	vy = 0.0
	_a_end = atan2(-f.x, f.z)      # 盘到最后，切线 = 镜头前方：一变完就朝前游
	_a0 = _a_end - GROW_TURNS * TAU
	_p_end = _c0 + Vector3(cos(_a_end) * GROW_R, GROW_RISE, sin(_a_end) * GROW_R)
	var joined := join and s != null and is_instance_valid(s)      # 三期 §五：龙已经在特写里升起来了 —— 从它现在的位置接过去
	# 龙：拿觉醒时预热好的那条（kit._primer，着色器已在觉醒演出里编过），没有就现建
	var sv: Variant = null
	if not joined:
		sv = kit.call("_primer_take") if kit.has_method("_primer_take") else null
	if joined:
		pass
	elif sv is Node3D:
		s = sv as Node3D
	else:
		s = DragonBody.make_serpent(LEN)
		Vfx.root.add_child(s)
	if s.get_parent() != Vfx.root:
		var xf := s.global_transform
		s.get_parent().remove_child(s)
		Vfx.root.add_child(s)
		s.global_transform = xf
	if s.has_method("set_saddle"):
		s.call("set_saddle", false)
	if s.has_method("set_look"):
		s.call("set_look", true, 0.0)
	if s.has_method("set_alpha"):
		s.call("set_alpha", 1.0)
	if s.has_method("set_near_fade"):
		s.call("set_near_fade", 3.0, 6.5)      # 镜头跟前那截龙身（多半是尾巴）抖掉，别糊半个屏幕
	if not joined:
		join = false
		s.set("length_m", LEN * 0.18)
		var h0 := _grow_head(0.0)
		if s.has_method("reset"):
			s.call("reset", h0, Vector3(-sin(_a0), 0.3, cos(_a0)))
	if s.has_method("flash"):
		s.call("flash", 1.0, 0.45)
	# 人身化成龙：金色残影一闪，人藏起来
	Vfx.body_ghost(player.visual, Color.WHITE.lerp(GOLD, 0.4), 0.7, 0.4)
	player.visual.visible = false
	player.hero.visible = false
	player.set_invuln(GROW_T + 0.15)
	a.set("_iframe", maxf(float(a.get("_iframe")), GROW_T + 0.15))
	DragonFx.transform_burst(c, true)
	QiFx.wave(c - Vector3.UP * 0.6, 9.0, GOLD, 0.5, false, 0.04)
	CgFx.ring_warp(c, Vector3.UP, 5.0, GOLD, 0.45, 0.03)
	Vfx.flash_light(c, GOLD, 3.0, 16.0, 0.5)
	HeroFx.send(player, FX_RIDE_ON, c, f, 0.0)
	cam.fov_punch(9.0)
	cam.add_trauma(0.4)
	Sfx.play("ult", -3.0, 0.8)
	Sfx.play("awaken", -6.0, 0.8)
	_last_c = c
	_fx_start()


## 变身途中龙头沿哪走（u 0 … 1）：绕着人盘 1.15 圈往上窜，盘到最后朝镜头前方
func _grow_head(u: float) -> Vector3:
	var e := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 1.6)
	var a := _a_end - GROW_TURNS * TAU * (1.0 - e)
	var r := lerpf(1.2, GROW_R, smoothstep(0.0, 0.55, u))
	var y := lerpf(-0.6, GROW_RISE, e)
	var p := _c0 + Vector3(cos(a) * r, y, sin(a) * r)
	if join and _join_h != Vector3.INF:
		# 三期 §五：龙头从身后高处俯冲下来、掠过人身（人化进龙里），再接上盘旋
		var dip := _c_start + Vector3.UP * 0.6
		var k := smoothstep(0.0, 0.3, u)
		var from := _join_h.lerp(dip, k)
		return from.lerp(p, smoothstep(0.22, 0.6, u))
	return _c_start.lerp(p, smoothstep(0.0, 0.16, u))      # 头一下从人身上窜出来，再接上盘旋


func _tick_grow(dt: float, cdt: float) -> void:
	_t += cdt
	var u := clampf(_t / GROW_T, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var want := _c_start.lerp(_p_end, e)
	_move((want - player.center()) / maxf(dt, 1e-3))
	# 镜头俯仰往「平飞」那一档靠（玩家正在拖就不抢）
	var cam := player.cam
	if float(cam.get("_mouse_idle")) > 0.3:
		cam.pitch = lerpf(cam.pitch, P0, 1.0 - exp(-3.0 * dt))
	if u >= 1.0:
		_ride_begin()


func _ride_begin() -> void:
	ph = Ph.RIDE
	_t = 0.0
	spd = 10.0
	var hv := _hv()
	var m := _mouth()
	if kit.has_method("_roar"):
		kit.call("_roar", m, hv, true, 1.1, false)
	else:
		DragonFx.roar(m, hv, true, 1.1, false)
	var cam := player.cam
	cam.fov_punch(7.0)
	cam.add_trauma(0.3)
	Sfx.play("boss_roar", -3.0, 0.85)
	var pend := _pend.duplicate()
	_pend.clear()
	for p: Array in pend:
		_cast_now(int(p[0]), bool(p[1]))


# ======================================================================
# 驭龙：飞行 + 动作
# ======================================================================

func _hv() -> Vector3:
	return Basis.from_euler(Vector3(h_pitch, h_yaw, 0.0)) * Vector3.FORWARD


func _hflat() -> Vector3:
	return Basis(Vector3.UP, h_yaw) * Vector3.FORWARD


## 龙嘴（龙息 / 火球从这儿出）
func _mouth() -> Vector3:
	if s != null and is_instance_valid(s) and s.has_method("head_xf") and ph != Ph.WAIT:
		var xf := s.call("head_xf") as Transform3D
		return xf.origin - xf.basis.z * 0.6
	return player.center() + _hv() * 0.5


func _floor(p: Vector3) -> float:
	return HeroFx.floor_y(player, p)


## 镜头俯仰 → 游动的俯仰：P0 = 平飞，抬 / 压过 P_DEAD 才上 / 下
func _fly_pitch() -> float:
	var p := player.cam.pitch - P0
	if absf(p) < P_DEAD:
		return 0.0
	p -= signf(p) * P_DEAD
	var lim := (CameraRig.PITCH_MAX - P0 - P_DEAD) if p > 0.0 else (P0 - CameraRig.PITCH_MIN - P_DEAD)
	return clampf(p / maxf(lim, 0.1), -1.0, 1.0) * PITCH_MAX


func _tick_ride(dt: float, cdt: float) -> void:
	_t += cdt
	_buf_atk -= cdt
	_m1br_cd -= cdt
	# 长按「攻」= 龙息；松手停
	_held = _held + dt if Input.is_action_pressed("attack") else 0.0
	_breath_upkeep(dt, cdt)
	if not _m1br and not _e_br and _held >= HOLD_T and _m1br_cd <= 0.0 \
			and (_act == "" or (["bite", "lash", "orb"].has(_act) and _act_hit > 0)):
		_m1_breath()
	var v := _flight(dt, cdt)
	v = _act_tick(cdt, v)
	if _act == "" and _buf_atk > 0.0:
		_buf_atk = 0.0
		_chain_next()
	_orbs_tick(cdt)
	v = _terrain(v, dt)
	_move(v)
	var gy := _floor(player.global_position)
	stat["max_alt"] = maxf(float(stat["max_alt"]), player.global_position.y - gy)
	stat["max_spd"] = maxf(float(stat["max_spd"]), Vector3(v.x, 0.0, v.z).length())


func _flight(dt: float, cdt: float) -> Vector3:
	var cam := player.cam
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var mk := _act_move_k()
	var b := Basis.from_euler(Vector3(_fly_pitch(), cam.yaw, 0.0))
	var w := b * Vector3(iv.x, 0.0, iv.y)
	var wl := minf(w.length(), 1.0)
	var boost := player.sprinting() and wl > 0.2 and mk > 0.5
	_boost_k = move_toward(_boost_k, 1.0 if boost else 0.0, dt * (2.5 if boost else 1.6))
	if boost != _boost_on:
		_boost_on = boost
		_boost_fx(boost)
	if wl > 0.08 and not _act_steer_lock():
		var wn := w.normalized()
		var wy := atan2(-wn.x, -wn.z)
		var wp := clampf(asin(clampf(wn.y, -1.0, 1.0)), -PITCH_MAX, PITCH_MAX)
		var tr := lerpf(TURN, TURN_B, _boost_k) * cdt
		var dy := wrapf(wy - h_yaw, -PI, PI)
		if absf(dy) > PI - 0.05:
			dy = absf(dy) * (1.0 if _yaw_rate >= 0.0 else -1.0)      # 正对身后：照上一次转的方向掉头，不左右犹豫
		var step := clampf(dy, -tr, tr)
		h_yaw = wrapf(h_yaw + step, -PI, PI)
		_yaw_rate = lerpf(_yaw_rate, step / maxf(cdt, 1e-4), 1.0 - exp(-8.0 * dt))
		h_pitch = move_toward(h_pitch, wp, TURN_P * cdt)
	else:
		_yaw_rate = lerpf(_yaw_rate, 0.0, 1.0 - exp(-6.0 * dt))
		if not _act_steer_lock():
			h_pitch = move_toward(h_pitch, 0.0, 0.8 * cdt)
	var st := CRUISE * wl * lerpf(1.0, BOOST_K, _boost_k) * mk
	spd = move_toward(spd, st, (ACC * (1.6 if boost else 1.0) if st > spd else DEC) * cdt)
	var vt := 0.0
	if Input.is_action_pressed("jump"):
		vt = RISE_V
	elif Input.is_action_pressed("guard"):
		vt = -RISE_V
	vy = move_toward(vy, vt * maxf(mk, 0.4), 50.0 * cdt)
	var v := _hv() * spd + Vector3.UP * vy
	if spd < 3.0 and absf(vy) < 0.5:
		v.y += sin(_clock * 1.6) * 0.55      # 悬停：龙头缓缓起伏
	return v


## 地形：龙头离地至少 CLEAR（看脚下、0.15 秒和 0.45 秒后的地面）；前面是高崖就压着速度抬头翻过去；离地最多 CEIL
func _terrain(v: Vector3, dt: float) -> Vector3:
	var p := player.global_position
	var hz := Vector3(v.x, 0.0, v.z)
	var f0 := _floor(p)
	var f1 := _floor(p + hz * 0.15)
	var f2 := _floor(p + hz * 0.45)
	var need := maxf(f0, maxf(f1, f2)) + CLEAR
	var dy := need - p.y
	if dy > 0.0:
		v.y = maxf(v.y, minf(dy * 8.0, 48.0))
		if dy > 6.0 and f2 > f0 + 4.0:
			v.x *= 0.35      # 前面是崖：先抬头上去
			v.z *= 0.35
	elif p.y + v.y * dt < need:
		v.y = (need - p.y) / maxf(dt, 1e-3)
	if p.y > f0 + CEIL and v.y > 0.0:
		v.y = 0.0
	return v


# ---------- 动作 ----------

func _act_start(id: String, dur: float) -> void:
	_act = id
	_act_t = 0.0
	_act_dur = dur
	_act_hit = 0


func _act_end() -> void:
	if ["bite", "lash", "orb"].has(_act):
		_chain_at = _clock
	_act = ""
	_act_t = 0.0
	_act_tg = null


## 出招时还能游多快（0 = 招式接管位移）
func _act_move_k() -> float:
	match _act:
		"bite", "claw":
			return 0.0
		"lash":
			return 0.55
		"orb":
			return 0.4
		"tail", "vortex":
			return 0.35
		"summon":
			return 0.6
		"breath", "ebreath":
			return 0.6
		"dive", "gulp", "chomp":
			return 0.0
		"whiff":
			return 0.25
	return 1.0


func _act_steer_lock() -> bool:
	return _act == "bite" or _act == "claw" or _act == "gulp" or _act == "chomp" or _act == "whiff"


## 「攻」（air_melee.press_attack 转来）：三段连击；正在出招就记缓冲（过了这一段的接招点就接下一段）
func press_attack() -> void:
	if ph != Ph.RIDE:
		return
	if _m1br or _e_br:
		return
	if _act == "":
		_chain_next()
	else:
		_buf_atk = 0.4


func _chain_next() -> void:
	if _clock - _chain_at > CHAIN_KEEP:
		_chain_i = 0
	var k := _chain_i
	_chain_i = (_chain_i + 1) % 3
	match k:
		0:
			_bite_start()
		1:
			_lash_start()
		_:
			_orb_start()


## 每段的接招点：过了这一刻按「攻」就直接接下一段
static func _chain_point(id: String) -> float:
	match id:
		"bite":
			return 0.34
		"lash":
			return 0.42
		"orb":
			return 0.46
	return 99.0


func _act_tick(cdt: float, v: Vector3) -> Vector3:
	if _act == "":
		return v
	_act_t += cdt
	match _act:
		"bite":
			v = _bite_tick(v)
		"lash", "tail":
			if _act_hit == 0 and _act_t >= (0.24 if _act == "lash" else 0.3):
				_act_hit = 1
				if _act == "lash":
					_lash_hit()
				else:
					_tail_hit()
			elif _act == "tail" and _lash_two and _act_hit == 1 and _act_t >= 0.62:
				_act_hit = 2
				_tail_hit(true)
		"orb":
			if _act_t < 0.26:
				v = v * 0.35 + Vector3.UP * 7.0 - _hflat() * 3.0      # 昂首蓄一下
			elif _act_hit == 0:
				_orb_fire()
			else:
				var k := clampf(1.0 - (_act_t - 0.26) / 0.25, 0.0, 1.0)
				v += -_act_dir * 9.0 * k      # 后坐
		"claw":
			v = _claw_tick(v)
		"gulp":
			v = _gulp_tick(cdt)      # 三期 §五：冲过去（到了在里面转 chomp / whiff）
		"chomp":
			v = _chomp_tick(cdt, get_process_delta_time())
		"whiff":
			v = _act_dir * 18.0 * clampf(1.0 - _act_t / 0.3, 0.0, 1.0) + v * 0.25      # 扑空：冲过头一截再收住
	if ["bite", "lash", "orb"].has(_act) and _buf_atk > 0.0 and _act_t >= _chain_point(_act):
		_buf_atk = 0.0
		_act_end()
		_chain_next()
		return v
	if _act != "" and _act_t >= _act_dur and _act != "breath" and _act != "ebreath":
		_act_end()
	return v


# ---------- 一段：龙首前扑咬 ----------

func _bite_start() -> void:
	_act_start("bite", BITE_T)
	stat["bite"] = int(stat["bite"]) + 1
	last_cast = "bite"
	_act_tg = _pick(20.0, 1.1)
	_act_dir = _hv()
	if _act_tg != null:
		var d := Proj.aim_of(_act_tg) - player.center()
		if d.length_squared() > 0.5:
			_act_dir = d.normalized()
			_face(_act_dir)
	Sfx.play("whoosh_fist", -3.0, 0.7)
	player.cam.kick_rush(0.25)


func _face(d: Vector3) -> void:
	h_yaw = atan2(-d.x, -d.z)
	h_pitch = clampf(asin(clampf(d.y, -1.0, 1.0)), -PITCH_MAX, PITCH_MAX)


func _bite_tick(v: Vector3) -> Vector3:
	var t := _act_t
	if t < 0.1:
		return -_act_dir * 6.0      # 往回一缩
	if t < 0.28:
		var sp := 52.0
		if _act_tg != null and Proj.alive(_act_tg):
			var gap := Proj.aim_of(_act_tg).distance_to(player.center()) - 4.2 - Proj.body_r(_act_tg)
			sp = clampf(gap / maxf(0.28 - t, 0.05), 0.0, 75.0)
		if _act_hit == 0 and t >= 0.24:
			_bite_hit()
		return _act_dir * sp
	if _act_hit == 0:
		_bite_hit()
	return _act_dir * 6.0 * clampf(1.0 - (t - 0.28) / 0.2, 0.0, 1.0) + v * 0.3


func _bite_hit() -> void:
	_act_hit = 1
	var hv := _act_dir
	var at := _mouth() + hv * 1.4
	var n := int(kit.call("hit_area", at, 4.6, {"dmg": _units(BITE_U), "kb": 14.0, "stun": 0.8, "heavy": false, "pstun": 0.6, "dragon": true, "dir": hv}))
	stat["hits"] = int(stat["hits"]) + n
	jaws_fx(at, hv, n > 0)
	HeroFx.send(player, FX_BITE, at, hv, 1.0 if n > 0 else 0.0)
	var cam := player.cam
	cam.fov_punch(5.0 if n == 0 else 8.0)
	cam.add_trauma(0.2 if n == 0 else 0.34)
	Sfx.play("blade_cut", -3.0, 0.6)
	if n > 0:
		Combat.hitstop(0.06)
		Sfx.play("punch_heavy", -3.0, 0.75)


## 咬合：上下两道金色月弧往中间合（DragonFx 的爪痕网格）+ 咬中的一圈空间波动、针芒
static func jaws_fx(at: Vector3, dir: Vector3, hit: bool) -> void:
	if not DragonFx.ok():
		return
	var f := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(f).normalized()
	# 从身后看，上下合的两弯只剩两条竖线：改成左右两弯往中间一合（咬下去的那一口），中间再一道竖的
	DragonFx.claw(at + side * 1.3 - f * 0.5, f, -side + Vector3.DOWN * 0.3, true, 1.8)
	DragonFx.claw(at - side * 1.3 - f * 0.5, f, side + Vector3.DOWN * 0.3, true, 1.8)
	DragonFx.claw(at + up * 0.9, f, -up, true, 1.3)
	Vfx.space_ring(at, 2.6, GOLD, 0.32, 0.035)
	if hit:
		DragonFx.claw_hit(at, f, true, true)
		Vfx.flash_light(at, GOLD, 2.0, 9.0, 0.2)


# ---------- 二段：回身甩尾（尾巴真的横扫过去）----------

func _lash_start() -> void:
	_act_start("lash", LASH_T)
	stat["lash"] = int(stat["lash"]) + 1
	last_cast = "lash"
	_lash_k = 1.0
	_lash_two = false
	_lash_side = _lash_dir_pick()
	Sfx.play("whoosh_fist", -2.0, 0.5)


## 往哪边甩：身后哪边有人往哪边，没人随便
func _lash_dir_pick() -> float:
	var hv := _hflat()
	var right := hv.cross(Vector3.UP).normalized()
	var c := player.center()
	var best := 0.0
	for e: Node3D in Proj.targets(player.get_tree()):
		var d := Proj.aim_of(e) - c
		if d.length() < 26.0:
			best += signf(d.dot(right)) / maxf(d.length(), 4.0)
	if absf(best) < 1e-3:
		return 1.0 if randf() < 0.5 else -1.0
	return signf(best)


## 甩尾的横扫角度（随动作时间）：先往反方向蓄一下、猛地甩过去、再收回来
func _lash_angle() -> float:
	var dur := 0.66 if _act == "lash" else (0.95 if _lash_two else 0.8)
	var u := clampf(_act_t / dur, 0.0, 1.0)
	var k := 0.0
	if _lash_two:
		# 摆尾：甩过去、再甩回来
		if u < 0.15:
			k = -0.45 * sin(u / 0.15 * PI * 0.5)
		elif u < 0.4:
			var e := (u - 0.15) / 0.25
			k = lerpf(-0.45, 1.0, e * e * (3.0 - 2.0 * e))
		elif u < 0.7:
			var e2 := (u - 0.4) / 0.3
			k = lerpf(1.0, -1.0, e2 * e2 * (3.0 - 2.0 * e2))
		else:
			k = lerpf(-1.0, 0.0, smoothstep(0.7, 1.0, u))
	else:
		if u < 0.2:
			k = -0.45 * sin(u / 0.2 * PI * 0.5)
		elif u < 0.45:
			var e3 := (u - 0.2) / 0.25
			k = lerpf(-0.45, 1.0, e3 * e3 * (3.0 - 2.0 * e3))
		else:
			k = lerpf(1.0, 0.0, smoothstep(0.45, 1.0, u))
	return k * LASH_A * _lash_k * _lash_side


func _lash_hit() -> void:
	var c := _body(0.45)
	var hv := _hflat()
	var r := 11.0
	var info := {"dmg": _units(LASH_U), "kb": 28.0, "stun": 0.95, "launch": "fwd", "heavy": true, "dragon": true}
	var n := int(kit.call("hit_area", c, r, info, _front_of(c, hv, 3.0)))
	stat["hits"] = int(stat["hits"]) + n
	var g := _ground_or(c, 7.0)
	var back := -hv
	DragonFx.tail_sweep(g, back.rotated(Vector3.UP, -0.6 * _lash_side), r, true, 220.0)
	if s != null and is_instance_valid(s):
		DragonFx.ghost(s, Color.WHITE.lerp(GOLD, 0.3), 0.4, 0.26)
		CgFx.ring_warp(_body(0.85), hv.cross(Vector3.UP), 4.5, GOLD, 0.4, 0.03)
	if c.y - _floor(c) < 6.0:
		for k in 3:
			var a0 := -0.9 + 0.6 * float(k)
			kit.call("_plow", g + back.rotated(Vector3.UP, a0 * _lash_side) * r * 0.75, g + back.rotated(Vector3.UP, (a0 + 0.6) * _lash_side) * r * 0.75, 1.3, 0.7)
	HeroFx.send(player, FX_LASH, g, back, r)
	var cam := player.cam
	cam.add_trauma(0.32)
	cam.fov_punch(6.0)
	Sfx.play("whoosh_fist", -1.0, 0.45)
	Sfx.play("quake", -8.0, 1.2)
	if n > 0:
		Combat.hitstop(0.05)


## 在 c 前方（沿 fwd 超过 ahead 米）的目标：甩尾 / 摆尾只扫身后和两侧
func _front_of(c: Vector3, fwd: Vector3, ahead: float) -> Array:
	var out: Array = []
	for e: Node3D in Proj.targets(player.get_tree()):
		if (Proj.aim_of(e) - c).dot(fwd) > ahead:
			out.append(e)
	return out


# ---------- 三段：龙焰火球 ----------

func _orb_start() -> void:
	_act_start("orb", ORB_T)
	stat["orb"] = int(stat["orb"]) + 1
	last_cast = "orb"
	_act_tg = _pick(60.0, 0.7)
	_act_dir = _hv()
	DragonFx.inhale(_mouth(), _hv(), true)
	Sfx.play("fist_charge", -4.0, 0.8)


func _orb_fire() -> void:
	_act_hit = 1
	var m := _mouth()
	var aim := Proj.aim_of(_act_tg) if (_act_tg != null and Proj.alive(_act_tg)) else _aim_point()
	var d := aim - m
	d = d.normalized() if d.length_squared() > 1.0 else _hv()
	if d.dot(_hflat()) < -0.2:
		d = _hv()
	_act_dir = d
	var dist := clampf(m.distance_to(aim), 10.0, 75.0)
	var o := {"p": m, "v": d * ORB_SPD, "t": 0.0, "life": dist / ORB_SPD + 0.3, "tg": _act_tg, "dead": false}
	_orbs.append(o)
	orb_visual(o)
	DragonFx.roar(m, d, true, 0.5, true)
	Vfx.flash_light(m, GOLD, 2.0, 9.0, 0.2)
	HeroFx.send(player, FX_ORB, m, d, dist)
	var cam := player.cam
	cam.kick_rush(0.25)
	cam.fov_punch(5.0)
	cam.add_trauma(0.2)
	Sfx.play("fist_boom", -6.0, 0.7)
	Sfx.play("boss_roar", -13.0, 1.4)


func _orbs_tick(cdt: float) -> void:
	if _orbs.is_empty():
		return
	var tree := player.get_tree()
	for o: Dictionary in _orbs:
		if bool(o["dead"]):
			continue
		o["t"] = float(o["t"]) + cdt
		var v: Vector3 = o["v"]
		var tg: Variant = o["tg"]
		if tg != null and is_instance_valid(tg) and Proj.alive(tg):
			var want := (Proj.aim_of(tg as Node3D) - (o["p"] as Vector3)).normalized() * ORB_SPD
			var ang := v.angle_to(want)
			if ang > 1e-3:
				v = v.slerp(want, minf(2.4 * cdt / ang, 1.0))
		o["v"] = v
		var p0: Vector3 = o["p"]
		var p1 := p0 + v * cdt
		var boom := Vector3.INF
		for e: Node3D in Proj.targets(tree):
			var ec := Proj.aim_of(e)
			if Geometry3D.get_closest_point_to_segment(ec, p0, p1).distance_to(ec) < 2.4 + Proj.body_r(e):
				boom = Geometry3D.get_closest_point_to_segment(ec, p0, p1)
				break
		if boom == Vector3.INF:
			var gy := _floor(p1)
			if p1.y <= gy + 0.5:
				boom = Vector3(p1.x, gy + 0.5, p1.z)
			elif player.solid_at(p1):
				boom = p0
			elif float(o["t"]) >= float(o["life"]):
				boom = p1
		o["p"] = p1 if boom == Vector3.INF else boom
		if boom != Vector3.INF:
			_orb_boom(o, boom, v.normalized())
	_orbs = _orbs.filter(func(x: Dictionary) -> bool: return not bool(x["dead"]))


func _orb_boom(o: Dictionary, p: Vector3, dir: Vector3) -> void:
	o["dead"] = true
	stat["orb_boom"] = int(stat["orb_boom"]) + 1
	var info := {"dmg": _units(ORB_U), "kb": 30.0, "stun": 1.0, "launch": "up", "heavy": true, "ranged": true, "dragon": true}
	var n := int(kit.call("hit_area", p, ORB_R, info))
	stat["hits"] = int(stat["hits"]) + n
	kit.call("_wreck", p, 4.0, 1.3, dir)
	orb_boom_fx(p, dir, _floor(p))
	var cam := player.cam
	var k := clampf(1.0 - cam.global_position.distance_to(p) / 70.0, 0.0, 1.0)
	cam.add_trauma(0.35 * k)
	cam.fov_punch(4.0 * k)
	Sfx.play("fist_boom", -1.0, 0.8)
	Sfx.play("quake", -7.0, 1.1)
	if n > 0:
		Combat.hitstop(0.05)


## 火球的样子：一团白芯金焰（每帧一团热芯 + 往后拖的几团），o["dead"] 了就停
static func orb_visual(o: Dictionary) -> void:
	if not DragonFx.ok():
		return
	var lite := Vfx.lite
	DragonFx._driver(true, func(nd: Variant, _dt: float, _t2: float) -> bool:
		if bool(o["dead"]):
			return false
		var p: Vector3 = o["p"]
		var v: Vector3 = o["v"]
		var d := v.normalized() if v.length_squared() > 1e-4 else Vector3.FORWARD
		nd.puff(p, v * 0.25, 0.1, 1.5, 2.0, 1.0, 1.0, 0.0, 0.0, 1.0)
		for k in (1 if lite else 3):
			var r := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
			nd.puff(p - d * (0.4 + 0.5 * float(k)) + r * 0.35, -d * 4.0 + r * 2.0 + Vector3.UP * 0.6, randf_range(0.26, 0.4), 0.9, 2.0,
					randf_range(0.6, 0.9), 1.3, 2.0, 1.2, 0.9)
		return true)


## 火球炸开：金赤的火团炸开 + 地上一圈环 / 碎石（贴地时）+ 平躺的空间波动；不闪屏
static func orb_boom_fx(p: Vector3, dir: Vector3, gy: float) -> void:
	if not DragonFx.ok():
		return
	Vfx.fire_explode(p, dir, true)
	Vfx.flash_light(p, GOLD, 3.0, 14.0, 0.4)
	CgFx.ring_warp(p, Vector3.UP, 5.0, GOLD, 0.42, 0.035)
	var pal := DragonFx.pal(true)
	Breath.needles_p(p, Vector3.UP, 1, pal, 4.5, 0.4, 0.1, 18)
	if p.y - gy < 3.0:
		var g := Vector3(p.x, gy, p.z)
		QiFx.wave(g + Vector3.UP * 0.2, 8.0, GOLD, 0.5, false, 0.045)
		DragonFx._ground_ring(g, (pal["edge"] as Color).lerp(pal["body"], 0.3), 0.8, 7.5, 0.5)
		DragonFx._rocks(g, Vector3.UP, 14, 8.0, 1.4)
	else:
		QiFx.wave(p, 6.0, GOLD, 0.45, false, 0.04)


# ---------- 长按：龙息（A 的可操控龙息内核）----------

func _m1_breath() -> void:
	if _act != "":
		_act_end()
	# 三期 §三（工作者 P）：长按龙息也是能量制 —— 单独一池（pool m1，一整条 M1BR_FUEL 秒）：松手不进冷却、剩下的下次接着喷，喷光才冷却 M1BR_CD
	var ok := _breath_start(true, M1BR_FUEL, {"want_fn": Callable(self, "_aim_dir"), "ad": false, "held": true, "dmg_k": 0.5, "reach": 26.0, "width": 2.6,
			"steer_max": PI, "hold_action": "attack" if Input.is_action_pressed("attack") else "", "pool": "m1"})
	if ok:
		_m1br = true
		_act = "breath"
		stat["breath"] = int(stat["breath"]) + 1
		last_cast = "breath"
	else:
		_m1br_cd = 0.5


## 开喷：有 kit.breath_begin（A 的内核）走它；没有就退回 DragonFx.breath + 自己判的简易版
func _breath_start(aw: bool, fuel: float, opts: Dictionary) -> bool:
	if kit.has_method("breath_begin"):
		return bool(kit.call("breath_begin", Callable(self, "_mouth"), _aim_dir(), aw, fuel, opts))
	_br_fb_kill()
	var reach := float(opts.get("reach", 28.0 if aw else 18.0))
	var width := float(opts.get("width", 2.2 if aw else 1.6))
	var nv: Variant = DragonFx.breath(Callable(self, "_mouth"), Callable(self, "_aim_dir"), aw, fuel if fuel > 0.0 else (4.0 if aw else 3.0), reach, width)
	if not (nv is Node3D):
		return false
	_br_fb = nv as Node3D
	_br_fb.set("reach", reach)
	_br_fb_t = 0.0
	_br_fb_tick = 0.15
	_br_fb_aw = aw
	_br_fb.set_meta("dmg", (2.4 if aw else 1.5) * float(opts.get("dmg_k", 1.0)) / maxf((fuel if fuel > 0.0 else (4.0 if aw else 3.0)) / 0.2, 1.0))
	return true


func _breath_on() -> bool:
	if kit != null and is_instance_valid(kit) and kit.has_method("breath_on"):
		return bool(kit.call("breath_on"))
	return _br_fb != null and is_instance_valid(_br_fb) and bool(_br_fb.get("active"))


func _breath_release() -> void:
	if kit.has_method("breath_release"):
		kit.call("breath_release")
	else:
		_br_fb_kill()


func _breath_kill() -> void:
	if (_m1br or _e_br) and kit != null and is_instance_valid(kit) and kit.has_method("breath_end") and bool(kit.call("breath_on")):
		kit.call("breath_end", "end")
	_br_fb_kill()
	_m1br = false
	_e_br = false


func _br_fb_kill() -> void:
	if _br_fb != null and is_instance_valid(_br_fb) and _br_fb.has_method("stop"):
		_br_fb.call("stop")
	_br_fb = null


## 每帧：长按龙息松手就停；E 龙息松手就停（A 那边 release 也会停，这里兜底）；喷完了收动作；简易版自己判伤害
func _breath_upkeep(dt: float, cdt: float) -> void:
	if _m1br:
		if _held <= 0.0 and _breath_on():
			_breath_release()
		if not _breath_on():
			_m1br = false
			# 三期 §三：喷光（empty）才进冷却；松手 / 被打断只隔一小下（别一松一按连成一串）
			var why := str((kit.get("stat_br") as Dictionary).get("reason", "empty")) if "stat_br" in kit else "empty"
			_m1br_cd = M1BR_CD if why == "empty" else 0.15
			if _act == "breath":
				_act_end()
	if _e_br:
		if not Input.is_action_pressed("air_shot") and _breath_on() and not kit.has_method("breath_begin"):
			_breath_release()
		if not _breath_on():
			_e_br = false
			if _act == "ebreath":
				_act_end()
	if _br_fb != null and is_instance_valid(_br_fb) and bool(_br_fb.get("active")):
		_br_fb_t += dt
		_br_fb_tick -= cdt
		if _br_fb_tick <= 0.0:
			_br_fb_tick = 0.2
			var m := _mouth()
			var d := _aim_dir()
			var reach := float(_br_fb.get("reach"))
			var ip: Variant = _br_fb.get("impact_pos")
			var length := reach
			if ip is Vector3 and (ip as Vector3) != Vector3.ZERO:
				length = minf(reach, m.distance_to(ip as Vector3) + 1.5)
			var n := int(kit.call("hit_line", m, d, length, 2.4, {"dmg": _units(float(_br_fb.get_meta("dmg"))), "kb": 4.0, "stun": 0.5, "heavy": false, "ranged": true, "dragon": true}))
			stat["hits"] = int(stat["hits"]) + n


## 准星（镜头正中那条视线）落在哪：锁着的目标在 22° 内 / 视线附近 12° 内有人就是他，否则视线碰到地面的地方，再否则 90 米外
func _aim_point() -> Vector3:
	var cam := player.cam
	var eye: Vector3 = cam.cam.global_position
	var f: Vector3 = -cam.view_basis().z
	var best: Node3D = null
	var best_a := deg_to_rad(12.0)
	var at: Variant = player.air.get("target")
	if is_instance_valid(at) and at is Node3D and Proj.alive(at):
		var da := Proj.aim_of(at as Node3D) - eye
		if da.length() < 90.0 and da.angle_to(f) < deg_to_rad(22.0):
			return Proj.aim_of(at as Node3D)      # 锁着的目标在准星附近：就打它
	for e: Node3D in Proj.targets(player.get_tree()):
		var d := Proj.aim_of(e) - eye
		var dl := d.length()
		if dl < 4.0 or dl > 90.0:
			continue
		var a := d.angle_to(f)
		if a < best_a:
			best_a = a
			best = e
	if best != null:
		return Proj.aim_of(best)
	var p := eye
	for i in 45:
		p += f * 2.0
		if p.y <= _floor(p):
			return p
	return eye + f * 90.0


func _aim_dir() -> Vector3:
	var m := _mouth()
	var d := _aim_point() - m
	if d.length_squared() < 4.0:
		return _hv()
	d = d.normalized()
	if d.dot(_hflat()) < -0.35:
		return _hv()      # 准星在龙身后（镜头转到龙前面去了）：朝龙头前方喷
	return d


## E 龙息的朝向：准星方向；触屏拖过 E 键摇杆（A 的 breath_steer：_br_drag / _br_axis）就按摇杆 —— 出手方向 ±75°，俯仰照旧跟准星
func _aim_dir_e() -> Vector3:
	var d := _aim_dir()
	if kit != null and is_instance_valid(kit) and "_br_drag" in kit and bool(kit.get("_br_drag")):
		var br: Variant = kit.get("_br")
		if br is Dictionary and (br as Dictionary).has("base"):
			var yaw := float((br as Dictionary)["base"]) - float(kit.get("_br_axis")) * deg_to_rad(75.0)
			var p := atan2(d.y, maxf(Vector2(d.x, d.z).length(), 1e-4))
			return ((Basis(Vector3.UP, yaw) * Vector3.FORWARD) * cos(p) + Vector3.UP * sin(p)).normalized()
	return d


# ======================================================================
# 技能（kit_dragon._cast 转来）：E 龙息 / 焚天 · Z 龙爪 / 裂空爪 · Q 摆尾 / 龙卷 · R 龙魂分身 / 神龙降世
# ======================================================================

## 返回 true = 放了（kit 记冷却）；false = 这会儿放不了（kit 记缓冲 0.3 秒，过会儿再来）
func cast(i: int, aw: bool) -> bool:
	match ph:
		Ph.GROW:
			_pend.append([i, aw])      # 变身途中按的：变完马上放（冷却照记）
			last_cast = _cast_id(i, aw)
			return true
		Ph.RIDE:
			pass
		_:
			return false
	if _act != "" and not _act_cancellable():
		return false
	return _cast_now(i, aw)


static func _cast_id(i: int, aw: bool) -> String:
	return ["dr_ae", "dr_az", "dr_aq", "dr_ar"][i] if aw else ["dr_e", "dr_z", "dr_q", "dr_r"][i]


## 攻的三段过了出手点、长按龙息、E 龙息：技能可以直接接上（打断它）
func _act_cancellable() -> bool:
	if _act == "breath" or _act == "ebreath":
		return true
	if ["bite", "lash", "orb"].has(_act):
		return _act_hit > 0
	return false


func _cast_now(i: int, aw: bool) -> bool:
	if _m1br or _e_br:
		_breath_kill()
	if _act != "":
		_act_end()
	last_cast = _cast_id(i, aw)
	match i:
		0:
			return _cast_breath(aw)
		1:
			return _cast_claw(aw)
		2:
			return _cast_tail(aw)
		3:
			return _finisher() if aw else _cast_summon()
	return false


func _cast_breath(aw: bool) -> bool:
	var key := str(Player.SKILL_ACTIONS[0])
	var by_key := Input.is_action_pressed(key)
	var held := by_key or (bool(kit.get("_e_down")) if "_e_down" in kit else false)      # 自检直接调 press(0) 的也算按着（A 的 release(0) 停）
	var ok := _breath_start(aw, -1.0, {"want_fn": Callable(self, "_aim_dir_e"), "slot": 0, "slot_aw": aw, "ad": false, "held": held,
			"reach": (28.0 if aw else 18.0) * 1.3, "width": (2.2 if aw else 1.6) * 1.4, "steer_max": PI, "hold_action": key if by_key else ""})
	if ok:
		_e_br = true
		_act = "ebreath"
		_act_t = 0.0
		stat["breath"] = int(stat["breath"]) + 1
		DragonFx.inhale(_mouth(), _aim_dir(), aw)
	return ok


# ---------- Z：龙爪 / 裂空爪（在龙头前撕）----------

func _cast_claw(aw: bool) -> bool:
	_act_start("claw", 1.18 if aw else 0.8)
	_act_aw = aw
	_act_tg = _pick(24.0, 1.2)
	_act_dir = _hv()
	if _act_tg != null:
		var d := Proj.aim_of(_act_tg) - player.center()
		if d.length_squared() > 0.5:
			_act_dir = d.normalized()
			_face(_act_dir)
	stat["claw"] = int(stat["claw"]) + 1
	Vfx.dash_start(player.center(), _act_dir, GOLD if aw else AZURE, 1.4)
	player.cam.kick_rush(0.45)
	Sfx.play("dodge", -4.0, 0.8)
	return true


## [判定时刻, 招式名, 爪痕方向 0 斜撕 / 1 上撩 / 2 下劈, 大小]
func _claw_steps() -> Array:
	if _act_aw:
		return [[0.16, "dr_az", 0, 1.2], [0.4, "dr_az2", 0, 1.2], [0.64, "dr_az3", 0, 1.2], [0.92, "dr_az4", 2, 1.35]]
	return [[0.18, "dr_z", 0, 1.0], [0.46, "dr_z2", 1, 1.1]]


func _claw_tick(v: Vector3) -> Vector3:
	var steps := _claw_steps()
	if _act_hit < steps.size():
		var st: Array = steps[_act_hit]
		var ht := float(st[0])
		if _act_t >= ht:
			_claw_hit(_act_hit, st)
			_act_hit += 1
			return Vector3.ZERO
		if _act_t >= ht - 0.15:
			# 扑上去：停在离目标一个龙头远的地方
			var sp := 70.0 if _act_hit == 0 else 40.0
			if _act_tg != null and Proj.alive(_act_tg):
				var d := Proj.aim_of(_act_tg) - player.center()
				if d.length_squared() > 0.5:
					_act_dir = d.normalized()
					_face(_act_dir)
				var gap := d.length() - 4.0 - Proj.body_r(_act_tg)
				sp = clampf(gap / maxf(ht - _act_t, 0.04), 0.0, 90.0)
			return _act_dir * sp
	return v * 0.2


func _claw_hit(k: int, st: Array) -> void:
	var id := str(st[1])
	var kind := int(st[2])
	var sc := float(st[3]) * 1.7
	var hv := _act_dir
	var tg := _act_tg
	var near := tg != null and Proj.alive(tg) and Proj.aim_of(tg).distance_to(player.center()) < 9.0 + Proj.body_r(tg)
	var pos := Proj.aim_of(tg) if near else _mouth() + hv * 2.4
	var info := _mv_info(id)
	info["dir"] = hv
	var n := int(kit.call("hit_area", pos, 5.0, info))
	stat["hits"] = int(stat["hits"]) + n
	var right := hv.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 1e-4 else Vector3.RIGHT
	var sw := Vector3.UP if kind == 1 else (Vector3.DOWN if kind == 2 else (right * (1.0 if k % 2 == 0 else -1.0) + Vector3.DOWN * 0.75).normalized())
	kit.call("_claw", pos, hv, sw, _act_aw, sc, n > 0, kind != 0)
	HeroFx.send(player, KIT_FX_CLAW, pos, hv, sc + (1000.0 if _act_aw else 0.0))
	var cam := player.cam
	if kind == 2:
		cam.slam(0.85)
		cam.fov_punch(9.0)
		cam.impact(0.3)
		var g := Vector3(pos.x, _floor(pos), pos.z)
		if pos.y - g.y < 8.0:
			kit.call("_wreck", g + Vector3.UP * 0.2, 4.2, 1.5, Vector3.DOWN)
			QiFx.wave(g + Vector3.UP * 0.3, 7.5, GOLD, 0.5, false, 0.05)
			HeroFx.block_ring(g, 3.6, DragonFx.ROCK, 8 if Vfx.lite else 12, 0.8, 1.8, 0.35)
			Sfx.play("quake", -4.0, 1.0)
	elif kind == 1:
		cam.fov_punch(6.0)
		cam.impact(0.2)
	else:
		cam.fov_punch(5.0 if n == 0 else 7.0)
		cam.add_trauma(0.2)
	if n > 0:
		Combat.hitstop(0.05 if kind == 0 else 0.08)


## 招式表里这一招的伤害 / 击退（def_dragon 的 moves），换成 kit 判伤害用的 info
func _mv_info(id: String) -> Dictionary:
	var d: Variant = kit.get("def")
	var mv: Dictionary = {}
	if d is Dictionary and (d as Dictionary).get("moves") is Dictionary:
		mv = ((d as Dictionary)["moves"] as Dictionary).get(id, {})
	return {"dmg": _units(float(mv.get("dmg", 0.6))), "kb": float(mv.get("kb", 6.0)), "stun": float(mv.get("stun", 0.8)),
		"launch": str(mv.get("launch", "")), "heavy": bool(mv.get("heavy", false)), "brk": bool(mv.get("brk", false)),
		"pstun": float(mv.get("pstun", 0.0)), "dragon": true}


# ---------- Q：神龙摆尾（尾巴贴着横扫两下）/ 龙卷（绕龙身盘）----------

func _cast_tail(aw: bool) -> bool:
	if aw:
		_act_start("vortex", 1.1)
		stat["vortex"] = int(stat["vortex"]) + 1
		_lash_k = 0.8
		_lash_two = true
		_lash_side = _lash_dir_pick()
		# 2026-12-03 PvP 实测（pvp_report.md 问题 2）：圆心原来在龙身 35% 处（龙头后约 7.7 米），龙头前 8 米 5 / 5 打空 ——
		# 改到龙嘴前方 VORTEX_FWD 米：10 米圈罩住龙头前方 ~13 米到龙头后 ~7 米（和人形龙卷「以人为心」一样，罩着正前方的对手）
		var c := _mouth() + _hflat() * VORTEX_FWD + Vector3.UP * 0.5
		if kit.has_method("_vortex"):
			kit.call("_vortex", c)
		Sfx.play("fist_charge", -3.0, 0.9)
		return true
	_act_start("tail", 0.95)
	stat["tail"] = int(stat["tail"]) + 1
	_lash_k = 1.35
	_lash_two = true
	_lash_side = _lash_dir_pick()
	Sfx.play("fist_charge", -7.0, 1.2)
	Sfx.play("whoosh_fist", -2.0, 0.45)
	return true


## 摆尾的判定（甩过去一下、甩回来一下）：龙身中段周围 12 米，前面的不算；画面照旧是 kit._tail（贴地大月弧 + 龙焰 + 石环 + 犁一圈沟）
func _tail_hit(second := false) -> void:
	var c := _body(0.45)
	var hv := _hflat()
	var mv := _mv_info("dr_q")
	mv["dmg"] = float(mv["dmg"]) * (0.4 if second else 0.6)
	var n := int(kit.call("hit_area", c, 12.5, mv, _front_of(c, hv, 4.0)))
	stat["hits"] = int(stat["hits"]) + n
	if not second:
		kit.call("_tail", c, hv, 11.0, false)
	else:
		DragonFx.tail_sweep(_ground_or(c, 6.0), -hv, 11.0, false, 200.0)
		player.cam.add_trauma(0.25)
	if s != null and is_instance_valid(s):
		DragonFx.ghost(s, Color.WHITE.lerp(AZURE, 0.4), 0.38, 0.26)
	if n > 0:
		Combat.hitstop(0.06)


# ---------- R：龙魂分身（从龙身侧窜出冲锋）----------

func _cast_summon() -> bool:
	_act_start("summon", 0.55)
	stat["summon"] = int(stat["summon"]) + 1
	var tg := _pick(55.0, 0.8)
	var hf := _hflat()
	var sd := 1.0 if randf() < 0.5 else -1.0
	var side := hf.cross(Vector3.UP).normalized() * sd
	var start := _body(0.4) + side * 3.5 + Vector3.UP * 1.2
	var d := _aim_dir()
	if tg != null:
		d = (Proj.aim_of(tg) - player.center()).normalized()
		# 冲锋是从龙身侧（summon_fx 的 p1）出发的：方向按那一点对准目标，别平行地擦过去
		var df0 := Vector3(d.x, 0.0, d.z).normalized() if Vector2(d.x, d.z).length() > 0.01 else hf
		var p1 := start + df0.cross(Vector3.UP).normalized() * sd * 2.0 + df0 * 5.0 + Vector3.UP * 1.0
		d = (Proj.aim_of(tg) - p1).normalized()
	var res := summon_fx(start, d, sd, false)
	var sp: Node3D = res[0] if res.size() > 0 else null
	var c0: Vector3 = res[1] if res.size() > 1 else start
	# 判定交给 kit 的召龙那套（_sum_tick：龙魂的头冲到哪判到哪，贯穿）
	if sp != null and "_sum" in kit:
		var em := KIT_SUM_EMERGE
		kit.set("_sum", {"s": sp, "c": c0, "d": d, "armed": true, "done": [], "gen": int(kit.get("_gen")),
				"t0": Time.get_ticks_msec() - int((em - SUMMON_EMERGE) * 1000.0), "pg": Vector3.INF, "went": 0.0})
	HeroFx.send(player, FX_RSUMMON, start, d, sd)
	var cam := player.cam
	cam.fov_punch(8.0)
	cam.kick_rush(0.6)
	cam.add_trauma(0.3)
	Vfx.cast_charge(start, Color.WHITE.lerp(AZURE, 0.4), 0.3)
	Sfx.play("ult", -4.0, 1.1)
	Sfx.play("boss_roar", -9.0, 1.4)
	return true


const SUMMON_EMERGE := 0.3
const SUMMON_CHARGE := 0.5
const SUMMON_RUN := 40.0

## 龙魂分身（联机两边共用的画面）：从 start（龙身侧）往外上方窜出、回头扎向 d、冲 40 米（中段拱起），冲过头淡掉。返回 [龙魂, 冲锋起点]
static func summon_fx(start: Vector3, d: Vector3, side: float, aw: bool) -> Array:
	if not DragonFx.ok():
		return []
	var sp: Node3D = DragonBody.make_serpent(12.0)
	Vfx.root.add_child(sp)
	if sp.has_method("set_saddle"):
		sp.call("set_saddle", false)
	if sp.has_method("set_look"):
		sp.call("set_look", aw, 0.35)
	var df := Vector3(d.x, 0.0, d.z)
	df = df.normalized() if df.length_squared() > 1e-4 else Vector3.FORWARD
	var sv := df.cross(Vector3.UP).normalized() * side
	var p0 := start
	var q := start + sv * 4.5 + Vector3.UP * 4.0 - df * 1.0
	var p1 := start + sv * 2.0 + df * 5.0 + Vector3.UP * 1.0
	var end := p1 + d.normalized() * SUMMON_RUN
	var arc := p1.lerp(end, 0.45) + Vector3.UP * 5.0
	var over := 0.22
	var total := SUMMON_EMERGE + SUMMON_CHARGE + over
	var path := func(u: float) -> Vector3:
		var t := u * total
		if t < SUMMON_EMERGE:
			var v := t / SUMMON_EMERGE
			var e := 1.0 - (1.0 - v) * (1.0 - v)
			var a := p0.lerp(q, e)
			var b := q.lerp(p1, e)
			return a.lerp(b, e)
		var w := (t - SUMMON_EMERGE) / SUMMON_CHARGE
		var we := w * (0.55 + 0.45 * w) if w <= 1.0 else 1.0 + (w - 1.0) * 1.45
		var x := minf(we, 1.0)
		var base := p1.lerp(arc, x).lerp(arc.lerp(end, x), x)
		if we > 1.0:
			base = end + (end - arc).normalized() * (we - 1.0) * SUMMON_RUN * 0.6
		var wv := clampf(w, 0.0, 1.0)
		return base + sv * sin(wv * PI * 2.0) * 0.9 * (1.0 - 0.6 * wv)
	if sp.has_method("reset"):
		sp.call("reset", p0, (q - p0).normalized())
	var tw := sp.create_tween()
	tw.tween_method(func(u: float) -> void:
		if is_instance_valid(sp) and sp.is_inside_tree():
			sp.set_meta("curl_tag", "rider/soul_clone")
			sp.call("drive", path.call(u), Vector3.UP)
	, 0.0, 1.0, total)
	tw.tween_callback(sp.queue_free)
	if sp.has_method("fade"):
		var t2 := sp.create_tween()
		t2.tween_interval(maxf(total - 0.3, 0.0))
		t2.tween_callback(func() -> void:
			if is_instance_valid(sp):
				sp.call("fade", 0.0, 0.3, false))
	DragonFx.charge_trail(sp, aw, 0.3, {"fire_s0": 0.62})
	Vfx.space_ring(p0, 3.0, AZURE if not aw else GOLD, 0.4, 0.04)
	return [sp, p1]


# ---------- R 觉醒：神龙降世（从当前高度直接俯冲，交给 kit 的 _sl_tick / _sl_land 收尾）----------

func _finisher() -> bool:
	if s == null or not is_instance_valid(s) or not kit.has_method("_sl_land"):
		return false
	# 三期 §五：前方扇形里有敌方玩家 → 索敌吞咬；没有（只有野怪 / 什么都没有）→ 下面原来那套：从当前高度直接俯冲
	var gt := _gulp_pick()
	if gt != null:
		return _gulp_start(gt)
	last_end = "finisher"
	var tg := _pick(70.0, 1.3)
	if tg == null:
		var at: Variant = player.air.get("target")
		if is_instance_valid(at) and at is Node3D and Proj.alive(at):
			tg = at as Node3D
	var head := player.center()
	var ground := Vector3.ZERO
	if tg != null:
		ground = kit.call("_sl_ground", tg)
	else:
		var ap := _aim_point()
		if ap.distance_to(head) > 60.0:
			ap = head + (ap - head).normalized() * 60.0
		ground = Vector3(ap.x, _floor(ap), ap.z)
	return _finisher_go(tg, ground, false)


## 交给 kit 俯冲砸地（老的神龙降世 / 吞咬叼住后的那一砸共用）。gulp = 嘴里叼着人（kit._sl_tick 每帧把他贴在龙嘴上，_sl_land 先放开再结算）
func _finisher_go(tg: Node3D, ground: Vector3, gulp: bool) -> bool:
	last_end = "finisher"
	var head := player.center()
	var hv := _hv()
	var dist := head.distance_to(ground)
	var fr: Node = player.fruit
	fr.set("full_dragon", true)
	var dive := clampf(dist / 55.0, 0.55, 1.15)
	player.set_invuln(dive + 1.2)
	player.air.set("_iframe", maxf(float(player.air.get("_iframe")), dive + 1.2))
	stat["dive"] = int(stat["dive"]) + 1
	if "stat" in kit:
		var ks: Dictionary = kit.get("stat")
		ks["shenlong"] = int(ks.get("shenlong", 0)) + 1
	_breath_kill()
	_act_end()
	# 龙交给 kit：_sl_tick 的第二段（到顶回头 → 俯冲）从这里接着走，砸地的 _sl_land 照旧（大坑 + 连环炸 + 放射沟 + 收觉醒和化龙）
	kit.set("_sl", {"s": s, "t": 0.0, "ph": 1, "c0": head, "coil_c": head - Vector3.UP * 3.0, "a0": 0.0, "target": tg, "gen": int(kit.get("_gen")),
		"ground": ground, "top": head, "tan": hv, "boom_t": 0.0, "roared": true, "dive": dive, "gulp": gulp})
	_g = {}      # 叼着的人从这一刻起归 kit（_sl_tick / _sl_land / _sl_abort）
	var m := _mouth()
	if kit.has_method("_roar"):
		kit.call("_roar", m, (ground - m).normalized(), true, 1.0, false)
	DragonFx.charge_trail(s, true, 0.3, {"fire_s0": 0.62, "fire_k": 0.6, "warp": 0.01, "fire_life": 0.45, "fire_stick": 0.3, "ring_warp": 0.5, "ghost_k": 0.0})
	if AwakenCine.enabled and DisplayServer.get_name() != "headless":
		var old: Variant = kit.get("_cine")
		if is_instance_valid(old) and old is Node:
			(old as Node).queue_free()
		var cn: Node = DragonCine.new()
		cn.set("player", player)
		cn.set("kit", kit)
		cn.set("target_pos", ground)
		kit.add_child(cn)
		kit.set("_cine", cn)
		_release_cam()
		_handoff = true
		cn.call("take_off", s, head - Vector3.UP * 3.0, head)
		cn.call("dive", ground)
		cn.call("_apply")      # 这一帧就摆到冲击帧的机位（不然先闪一帧它蓄势那段的近景）
	var cam := player.cam
	cam.fov_punch(10.0)
	cam.add_trauma(0.45)
	Sfx.play("ult", -2.0, 0.85)
	# 自己退场：龙已经不归这里管；人身由 _sl_land 在坑边放出来
	s = null
	_fx_stop()
	player.visual.visible = true
	player.hero.visible = false
	if not _handoff:
		ph = Ph.OUT      # 没有终结技镜头（headless / --no-awk-cine）：镜头照样慢慢混回去
		_t = 0.0
		active = false
		if "soul_hidden" in kit:
			kit.set("soul_hidden", false)
		if kit.get("_rider") == self:
			kit.set("_rider", null)
		if player.air.get("rider") == self:
			player.air.set("rider", null)
	else:
		_detach()
		queue_free()
	return true


# ---------- 三期 §五：神龙降世的索敌吞咬（2026-11-30，工作者 G）----------

## 龙头前方 ±60°（龙头朝向或镜头前方，取近的那个）、40 米内的敌方玩家（kit.gulp_targets：真人木偶 / 擂台陪练 / 走查里扮玩家的木桩）；
## 最近那个 + 比它远不到 4 米（或 25%）的几个里随机挑一个。没有 → null（照老的直接俯冲）
func _gulp_pick() -> Node3D:
	if not kit.has_method("gulp_targets"):
		return null
	var c := player.center()
	var hv := _hv()
	var cf: Vector3 = -player.cam.view_basis().z
	var cands: Array = []
	for ev: Variant in kit.call("gulp_targets"):
		if not is_instance_valid(ev) or not (ev is Node3D):
			continue
		var e := ev as Node3D
		var d := Proj.aim_of(e) - c
		var dl := d.length()
		if dl > GULP_R + Proj.body_r(e) or dl < 0.05:
			continue
		if minf(d.angle_to(hv), d.angle_to(cf)) > GULP_CONE:
			continue
		cands.append([dl, e])
	if cands.is_empty():
		return null
	cands.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var d0 := float(cands[0][0])
	var pool: Array = []
	for cd: Array in cands:
		if float(cd[0]) <= d0 + maxf(GULP_NEAR, d0 * 0.25):
			pool.append(cd)
	var pk: Array = pool[randi() % pool.size()]
	gulp_stat["pool"] = pool.size()
	gulp_stat["dist"] = float(pk[0])
	gulp_stat["pick"] = str((pk[1] as Node).name)
	return pk[1] as Node3D


## 起手：锁住、龙头一缩，0.5 秒冲过去（残影一路 + 破空 + 视野冲击）；冲刺途中无敌
func _gulp_start(tg: Node3D) -> bool:
	_breath_kill()
	_act_end()
	var c := player.center()
	var d := Proj.aim_of(tg) - c
	var dir := d.normalized() if d.length_squared() > 1e-4 else _hv()
	_face(dir)
	_act_start("gulp", 99.0)
	_g = {"tg": tg, "t": 0.0, "dir": dir, "aim": Proj.aim_of(tg), "ghost_t": 0.0, "from": c}
	gulp_stat["seek"] = int(gulp_stat["seek"]) + 1
	player.air.awake_t = maxf(player.air.awake_t, GULP_DASH + CHOMP_T + 0.6)      # 冲刺 + 叼着拔高这一段别被觉醒到点掐断（砸完本来就收觉醒）
	last_cast = "gulp"
	player.set_invuln(GULP_DASH + 0.15)
	player.air.set("_iframe", maxf(float(player.air.get("_iframe")), GULP_DASH + 0.15))
	var m := _mouth()
	Vfx.dash_start(c, dir, GOLD, 1.8)
	DragonFx._tear(m + dir * 2.0, dir, 0.8, 2.8, 0.36, DragonFx.pal(true)["dark"], DragonFx.pal(true)["edge"])
	CgFx.ring_warp(m, dir, 4.0, GOLD, 0.3, 0.02)
	if s != null and is_instance_valid(s):
		if s.has_method("flash"):
			s.call("flash", 0.8, 0.2)
		if _trail == null or not is_instance_valid(_trail):
			_trail = DragonFx.charge_trail(s, true, 0.7, {"fire_s0": 0.55, "fire_k": 0.55, "warp": 0.012, "fire_life": 0.5, "ring_warp": 0.6, "ghost_k": 0.0})
	if kit.has_method("_roar"):
		kit.call("_roar", m, dir, true, 0.6, true)
	HeroFx.send(player, FX_GULP, m, dir, 0.0)
	var cam := player.cam
	cam.kick_rush(0.6)
	cam.fov_punch(9.0)
	cam.add_trauma(0.25)
	Sfx.play("dodge", -3.0, 0.7)
	Sfx.play("whoosh_fist", -2.0, 0.5)
	return true


## 冲刺：冲向按下那一刻他在的位置（2026-12-03 起落点定死、不再追 —— 见 GULP_TURN），到了让龙嘴正好在那一点；一路冻残影
func _gulp_tick(cdt: float) -> Vector3:
	_g["t"] = float(_g["t"]) + cdt
	var t := float(_g["t"])
	# 水平落点定死（侧闪 / 横移躲得开），高度跟着他（悬停的人 / AI 上下浮动、起落几米，别因为这个扑空）
	var tg: Variant = _g.get("tg")
	if is_instance_valid(tg) and Proj.alive(tg):
		var am: Vector3 = _g["aim"]
		_g["aim"] = Vector3(am.x, Proj.aim_of(tg as Node3D).y, am.z)
	var c := player.center()
	var to: Vector3 = (_g["aim"] as Vector3) - c
	var dist := to.length()
	var cur: Vector3 = _g["dir"]
	var want := to / dist if dist > 0.1 else cur
	var ang := cur.angle_to(want)
	var mx := GULP_TURN * cdt
	if ang > mx and ang > 1e-4:
		want = cur.slerp(want, mx / ang).normalized()
	_g["dir"] = want
	_face(want)
	_g["ghost_t"] = float(_g["ghost_t"]) - cdt
	if float(_g["ghost_t"]) <= 0.0 and s != null and is_instance_valid(s) and s.has_method("afterimage"):
		_g["ghost_t"] = 0.06 if not Vfx.lite else 0.1
		s.call("afterimage", Color(1.0, 0.66, 0.25), 0.5, 0.3)
	var stop := 2.4      # 玩家节点 = 龙头脊线；嘴在它前面一截
	var left := maxf(GULP_DASH - t, 0.04)
	var sp := clampf((dist - stop) / left, 0.0, GULP_VMAX)
	if t >= GULP_DASH or dist <= stop + 0.5:
		_gulp_arrive()
		return Vector3.ZERO
	return want * sp


## 叼的位置：嘴里（head_xf.origin = 嘴，往前一点、往下一点）。远端 remote_player.dragon_mouth 用同一个式子
static func hold_pos(xf: Transform3D) -> Vector3:
	return xf.origin - xf.basis.z * 0.5 - xf.basis.y * 0.35


func _hold_xf() -> Transform3D:
	if s != null and is_instance_valid(s) and s.has_method("head_xf"):
		return s.call("head_xf") as Transform3D
	return Transform3D(Basis.looking_at(_hv(), Vector3.UP), player.center() + _hv() * 1.5)


## 到了：他还在龙嘴 4 米内、叼得住 → 咬中；否则扑空
func _gulp_arrive() -> void:
	gulp_stat["dash_t"] = float(_g.get("t", 0.0))      # 冲刺用了多久（战斗时钟）
	var tg: Variant = _g.get("tg")
	var m := hold_pos(_hold_xf())
	var hit := false
	if is_instance_valid(tg) and Proj.alive(tg):
		var e := tg as Node3D
		# 2026-12-03：落点定死后，龙嘴停在落点前一点（龙头 stop 2.4 米、嘴偏下偏前）—— 离龙嘴或离定死的落点 GULP_HIT_R 以内都算咬中
		# （fgulp 陪练：悬停的 AI 漂了 1.95 米、离嘴 4.05 差 5 厘米扑空）；闪现 / 全速横移挪出 6 米以上照样扑空
		var ea := Proj.aim_of(e)
		var dm := minf(ea.distance_to(m), ea.distance_to(_g.get("aim", m) as Vector3))
		gulp_stat["catch_d"] = snappedf(dm, 0.01)
		hit = dm <= GULP_HIT_R + Proj.body_r(e) and bool(kit.call("gulp_can_hold", e))
	if hit and bool(kit.call("gulp_hold", tg)):
		_chomp_begin(tg as Node3D)
	else:
		_whiff_begin()


## 扑空：咬了个空（月弧照合），往前冲过头一截再收住；短硬直，R 进短冷却，觉醒照旧
func _whiff_begin() -> void:
	var dir: Vector3 = _g.get("dir", _hv())
	_act_start("whiff", GULP_WHIFF)
	_act_dir = dir
	gulp_stat["miss"] = int(gulp_stat["miss"]) + 1
	var m := hold_pos(_hold_xf())
	jaws_fx(m, dir, false)
	HeroFx.send(player, FX_GULP, m, dir, 2.0)
	var cds: Variant = kit.get("cds_aw")
	if cds is Array:
		(cds as Array)[3] = GULP_MISS_CD
	_boost_fx(false)
	player.cam.add_trauma(0.18)
	Sfx.play("blade_cut", -4.0, 0.55)
	_g = {}


## 咬中：叼在嘴里（kit.gulp_hold 已经让他进了被擒），龙带着他往上拔、甩两下，然后照原终结技咬着他俯冲砸地
func _chomp_begin(tg: Node3D) -> void:
	_act_start("chomp", 99.0)
	var c := player.center()
	_g["held"] = true
	_g["tg"] = tg
	_g["t"] = 0.0
	_g["from"] = c
	_g["yaw0"] = h_yaw
	var gy := _floor(c)
	_g["top_y"] = minf(c.y + CHOMP_RISE, gy + CEIL - 5.0)
	gulp_stat["hit"] = int(gulp_stat["hit"]) + 1
	var xf := _hold_xf()
	var m := hold_pos(xf)
	var dir: Vector3 = _g.get("dir", _hv())
	jaws_fx(m, dir, true)
	DragonFx.claw_hit(m, dir, true, true)
	HeroFx.send(player, FX_GULP, m, dir, 1.0)
	player.set_invuln(CHOMP_T + 0.3)
	player.air.set("_iframe", maxf(float(player.air.get("_iframe")), CHOMP_T + 0.3))
	_boost_fx(false)
	Combat.hitstop(0.09)
	var cam := player.cam
	cam.impact(0.35)
	cam.fov_punch(10.0)
	cam.add_trauma(0.4)
	Sfx.play("punch_heavy", -1.0, 0.65)
	Sfx.play("boss_roar", -4.0, 0.95)


## 叼着：0 ~ 0.55 拔高（先快后慢），0.3 起左右甩两下（龙头偏航来回摆），到头接俯冲
func _chomp_tick(cdt: float, dt: float) -> Vector3:
	_g["t"] = float(_g["t"]) + cdt
	var t := float(_g["t"])
	var u := clampf(t / CHOMP_T, 0.0, 1.0)
	var c := player.center()
	var from: Vector3 = _g["from"]
	var want_y := lerpf(from.y, float(_g["top_y"]), 1.0 - pow(1.0 - clampf(t / 0.55, 0.0, 1.0), 2.2))
	var shake := sin((t - 0.3) * 24.0) * 0.55 * smoothstep(0.3, 0.42, t) * (1.0 - smoothstep(0.75, 0.9, t))
	h_yaw = float(_g["yaw0"]) + shake
	h_pitch = lerpf(0.4, -0.25, smoothstep(0.55, 0.9, t))
	var v := Vector3(0.0, (want_y - c.y) / maxf(dt, 1e-3), 0.0) + _hflat() * 2.0
	# 镜头慢慢绕到侧面、放平一点：叼在嘴里的人和甩的那两下看得见（从正后方看人被龙头挡着）；平滑绕，不切
	var cam := player.cam
	if not _g.has("side"):
		_g["side"] = 1.0 if wrapf(cam.yaw - float(_g["yaw0"]), -PI, PI) >= 0.0 else -1.0
	var ck := 1.0 - exp(-5.0 * dt)
	cam.yaw = lerp_angle(cam.yaw, float(_g["yaw0"]) + 1.15 * float(_g["side"]), ck)
	cam.pitch = lerpf(cam.pitch, -0.1, ck)
	if t > 0.32 and t - cdt <= 0.32:
		Sfx.play("whoosh_fist", -3.0, 0.55)
		player.cam.add_trauma(0.2)
	if u >= 1.0 or (kit != null and is_instance_valid(kit) and kit.has_method("gulp_rush") and bool(kit.call("gulp_rush"))):
		_gulp_carry()      # 2026-12-03：攻方掉帧时按真实时间提前接俯冲（叼住不超过 kit.GULP_SLAM_AT）
	return v


## 叼完：照原终结技咬着他俯冲砸地 —— 落点 = 龙头前下方的地面（往前 4 米）
func _gulp_carry() -> void:
	var tg: Variant = _g.get("tg")
	var head := player.center()
	var p := head + _hflat() * 4.0
	var ground := Vector3(p.x, _floor(p), p.z)
	if head.y - ground.y < 3.0:
		ground = Vector3(head.x, _floor(head), head.z)
	var tgn: Node3D = tg as Node3D if is_instance_valid(tg) else null
	_finisher_go(tgn, ground, true)


## 叼着人的时候被撤掉 / 换掉：放开（kit 那边记着叼着谁）
func _gulp_let_go(why: String) -> void:
	if _g.is_empty():
		return
	var held := bool(_g.get("held", false))
	_g = {}
	if held and kit != null and is_instance_valid(kit) and kit.has_method("gulp_release"):
		kit.call("gulp_release", why)


# ======================================================================
# 收缩：龙盘着缩回人形
# ======================================================================

func _shrink_begin() -> void:
	_breath_kill()
	_gulp_let_go("abort")
	_act_end()
	_pend.clear()
	ph = Ph.SHRINK
	_t = 0.0
	var hf := _hflat()
	_a0 = atan2(-hf.x, hf.z)
	_c0 = player.center() - Vector3(cos(_a0), 0.0, sin(_a0)) * 3.0      # 龙头这会儿正好在这个圈上、切线 = 朝向
	_p_end = _c0
	if s != null and is_instance_valid(s):
		_shrink_len = float(s.get("length_m"))
	player.set_invuln(SHRINK_T + 0.3)
	player.air.set("_iframe", maxf(float(player.air.get("_iframe")), SHRINK_T + 0.3))
	HeroFx.send(player, FX_RIDE_OFF, _c0, hf, 0.0)
	QiFx.wave(_c0, 7.0, GOLD, SHRINK_T, true, 0.04)
	Sfx.play("fist_charge", -4.0, 0.7)


func _shrink_head(u: float) -> Vector3:
	var e := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 1.4)
	var a := _a0 + 1.3 * TAU * e
	var r := lerpf(3.0, 0.25, e)
	return _c0 + Vector3(cos(a) * r, 0.5 * e, sin(a) * r)


func _tick_shrink(dt: float, cdt: float) -> void:
	_t += cdt
	var u := clampf(_t / SHRINK_T, 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var start := _c0 + Vector3(cos(_a0), 0.0, sin(_a0)) * 3.0
	var want := start.lerp(_c0, e)
	_move((want - player.center()) / maxf(dt, 1e-3))
	if u >= 1.0:
		_shrink_done()


func _shrink_done() -> void:
	var c := player.center()
	if s != null and is_instance_valid(s):
		if s.has_method("fade"):
			s.call("fade", 0.0, 0.12)
		else:
			s.queue_free()
	s = null
	_fx_stop()
	player.visual.visible = true
	player.hero.visible = true
	Vfx.body_ghost(player.visual, Color.WHITE.lerp(GOLD, 0.35), 0.65, 0.35)
	DragonFx.shed(c, true)
	Vfx.flash_light(c, GOLD, 2.0, 8.0, 0.3)
	QiFx.wave(c - Vector3.UP * 0.8, 4.5, GOLD, 0.45, false, 0.035)
	Sfx.play("ice_shatter", -7.0, 1.2)
	Sfx.play("awaken", -9.0, 1.3)
	player.cam.fov_punch(-4.0)
	player.set_invuln(0.3)
	active = false
	ph = Ph.OUT
	_t = 0.0
	if "soul_hidden" in kit:
		kit.set("soul_hidden", false)
	if player.air.get("rider") == self:
		player.air.set("rider", null)
	if kit.get("_rider") == self:
		kit.set("_rider", null)


# ======================================================================
# 受击（air_melee.receive_attack 转来）：伤害减半，不硬直、不击飞
# ======================================================================

func take_hit(src: Node3D, info: Dictionary) -> int:
	if ph != Ph.RIDE:
		return -1      # 变身 / 缩回那一下无敌
	var m := player.melee
	var dmg := float(info.get("dmg", 8.0)) * HURT_K
	var c: Vector3 = info.get("contact", player.center())
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	stat["hits_taken"] = int(stat["hits_taken"]) + 1
	stat["dmg_taken"] = float(stat["dmg_taken"]) + dmg
	if m.hp - dmg <= 0.0:
		m.hp = 0.0
		if s != null and is_instance_valid(s):
			DragonFx.ghost(s, Color(1.0, 0.4, 0.3), 0.6, 0.5)
			DragonFx.shed(c, true)
		player.air.call("_die", c, dir)
		return 0
	m.hp = maxf(m.hp - dmg, 1.0)
	player.air.set("_since_hurt", 0.0)
	if s != null and is_instance_valid(s) and s.has_method("flash"):
		s.call("flash", 0.7, 0.16)
	Vfx.blade_clash(c, -dir, 0.55)
	Sfx.play("hit", -5.0, 0.7)
	Combat.hitstop(0.03)
	player.cam.add_trauma(0.14)
	player.melee.combat_event.emit("air_armor", {"pos": c})
	if src != null and is_instance_valid(src):
		player.note_attacker(src)
	return 0


# ======================================================================
# 龙身 / 龙气 / 灯
# ======================================================================

func _body(u: float) -> Vector3:
	if s != null and is_instance_valid(s) and s.has_method("body_point"):
		return s.call("body_point", u)
	return player.center() - _hv() * LEN * u


## c 离地不高（h 以内）= 地面上那一点，否则 c 往下一点
func _ground_or(c: Vector3, h: float) -> Vector3:
	var gy := _floor(c)
	return Vector3(c.x, gy, c.z) if c.y - gy < h else c - Vector3.UP * 1.0


func _drive_body(dt: float) -> void:
	var head := player.center()
	match ph:
		Ph.GROW:
			var u := clampf(_t / GROW_T, 0.0, 1.0)
			head = _grow_head(u)
			if not join:
				s.set("length_m", lerpf(LEN * 0.18, LEN, 1.0 - pow(1.0 - u, 2.0)))
		Ph.SHRINK:
			var u2 := clampf(_t / SHRINK_T, 0.0, 1.0)
			head = _shrink_head(u2)
			s.set("length_m", lerpf(_shrink_len, 1.0, pow(u2, 0.8)))
			if u2 > 0.6 and s.has_method("set_alpha"):
				s.call("set_alpha", clampf(1.0 - (u2 - 0.6) / 0.4, 0.05, 1.0))
	var bank := clampf(-_yaw_rate * 0.28, -0.55, 0.55)
	var up := Vector3.UP.rotated(_hflat(), bank) if ph == Ph.RIDE else Vector3.UP
	# 游起来身子摆得开一点（一条直棍似的龙不像在游）：越快摆得越开，悬停时照龙自己的缓缓游动
	s.set("swim", lerpf(1.2, 2.3, clampf(spd / CRUISE, 0.0, 1.0)) if ph == Ph.RIDE else 1.0)
	s.set_meta("curl_tag", "rider/%s/%s" % [PH_NAME[ph], _act])
	s.set("untangle", ph == Ph.RIDE)      # 变身盘上来 / 缩回是故意盘成圈的：不剪
	s.call("drive", head, up, _hv() if ph == Ph.RIDE else Vector3.ZERO)      # 给朝向：扑咬回缩 / 火球后坐时龙身往后推，不甩过身
	# 甩尾 / 摆尾：龙身后半截绕着腰身横扫过去（改脊线点：drive 之后、龙自己的 _process（priority 60）推给着色器之前）
	if ph == Ph.RIDE and (_act == "lash" or _act == "tail" or _act == "vortex"):
		var ang := _lash_angle()
		if absf(ang) > 1e-3:
			var pts: PackedVector3Array = s.get("_pts")
			var n := pts.size()
			if n > 4:
				var pi0 := int(0.4 * float(n - 1))
				var pv := pts[pi0]
				for k in range(pi0 + 1, n):
					var sk := float(k) / float(n - 1)
					var w := smoothstep(0.4, 1.0, sk)
					pts[k] = pv + (pts[k] - pv).rotated(Vector3.UP, ang * w)
				s.set("_pts", pts)


func _fx_start() -> void:
	_fx_stop()
	if not DragonFx.ok():
		return
	var wr: WeakRef = weakref(self)
	var lite := Vfx.lite
	var st := {"acc": 0.0}
	# 身周金色龙气：沿龙身随机几处冒出一小团金焰往上飘（不加旋转粒子丝）
	_aura = DragonFx._driver(true, func(nd: Variant, dt: float, _t2: float) -> bool:
		var me: Variant = wr.get_ref()
		if me == null or bool(nd.halt):
			return false
		var sp: Variant = (me as Node).get("s")
		if sp == null or not is_instance_valid(sp) or not (sp as Node3D).is_visible_in_tree():
			return true
		var spn := sp as Node3D
		var ln := float(spn.get("length_m"))
		var bk := clampf(ln / 10.0, 0.3, 2.6)
		st["acc"] = float(st["acc"]) + dt * (14.0 if lite else 30.0) * clampf(ln / LEN, 0.2, 1.0)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var u := pow(randf(), 1.4) * 0.85 + 0.03      # 龙头到腰身多、尾巴少（尾巴离镜头近，大团的焰会糊一片）
			var at: Vector3 = spn.call("body_point", u)
			var r := Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 1.0), randf_range(-1.0, 1.0))
			at += r * 0.4 * bk + Vector3.UP * randf_range(0.3, 1.0) * bk
			nd.puff(at, r * 0.7 + Vector3.UP * randf_range(1.4, 2.4), randf_range(0.4, 0.6), 0.15 * bk, randf_range(0.45, 0.7) * bk,
					randf_range(0.7, 0.95), 1.3, 1.6, 1.8, 0.6)
		return true)
	if not lite and s != null:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.7, 0.32)
		_light.light_energy = 1.6
		_light.omni_range = 16.0
		_light.shadow_enabled = false
		Vfx.root.add_child(_light)
		_light.global_position = player.center() + Vector3.UP * 2.0


func _fx_tick(dt: float) -> void:
	if _light != null and is_instance_valid(_light):
		var want := _body(0.2) + Vector3.UP * 2.5
		_light.global_position = _light.global_position.lerp(want, 1.0 - exp(-10.0 * dt))
		var k := 1.0
		if ph == Ph.GROW:
			k = clampf(_t / GROW_T, 0.0, 1.0)
		elif ph == Ph.SHRINK:
			k = 1.0 - clampf(_t / SHRINK_T, 0.0, 1.0)
		_light.light_energy = 1.6 * k + 0.6 * _boost_k


func _fx_stop() -> void:
	if _aura != null and is_instance_valid(_aura) and _aura.has_method("stop"):
		_aura.call("stop")
	_aura = null
	_boost_fx(false)
	if _light != null and is_instance_valid(_light):
		_light.queue_free()
	_light = null


## 疾游：龙身拖一路龙焰 + 隔几米一圈破空（DragonFx.charge_trail，龙头到腰身干净）；起步一下冲刺线 + 视野冲击
func _boost_fx(on: bool) -> void:
	if on:
		if s == null or not is_instance_valid(s):
			return
		if _trail == null or not is_instance_valid(_trail):
			_trail = DragonFx.charge_trail(s, true, 0.45, {"fire_s0": 0.55, "fire_k": 0.55, "warp": 0.012, "fire_life": 0.6, "ring_warp": 0.5, "ghost_k": 0.0})
		Vfx.dash_start(player.center(), _hv(), GOLD, 1.2)
		player.cam.fov_punch(6.0)
		player.cam.kick_rush(0.35)
		Sfx.play("whoosh_fist", -4.0, 0.6)
	else:
		if _trail != null and is_instance_valid(_trail) and _trail.has_method("stop"):
			_trail.call("stop")
		_trail = null


# ======================================================================
# 镜头：跟着龙的第三人称远景（写 cine_xf / cine_k，平滑混进 / 混出）
# ======================================================================

func _cam_update(dt: float) -> void:
	if _handoff or player == null or player.cam == null:
		return
	var cam := player.cam
	if _cine_node() != null:
		return      # 觉醒演出还在放：镜头归它
	if _icine_node() != null:
		return      # 三期 §五：传承登场特写还在放（镜头归它；它收完我们再接）
	var want := 1.0 if (ph == Ph.GROW or ph == Ph.RIDE or ph == Ph.SHRINK) else 0.0
	if ph == Ph.WAIT:
		return
	_cam_k = move_toward(_cam_k, want, dt / ((0.4 if ph == Ph.GROW else CAM_IN) if want > _cam_k else CAM_OUT))
	if _cam_k <= 0.0 and want <= 0.0:
		_release_cam()
		return
	var dw := CAM_D + (cam.zoom - CameraRig.ZOOM_DEFAULT) * 0.8 + 3.0 * _boost_k
	match ph:
		Ph.GROW:
			dw = lerpf(10.0, dw, smoothstep(0.0, 1.0, _t / GROW_T))
		Ph.SHRINK:
			dw = lerpf(dw, 12.0, smoothstep(0.0, 1.0, _t / SHRINK_T))
		Ph.OUT:
			dw = lerpf(12.0, cam.zoom, smoothstep(0.0, 1.0, _t / CAM_OUT))
	_cam_d = lerpf(_cam_d, dw, 1.0 - exp(-4.0 * dt)) if _cam_own else dw
	var piv := _pivot_raw()
	if _piv == Vector3.INF or not _cam_own:
		_piv = piv
	_piv = _piv.lerp(piv, 1.0 - exp(-6.0 * dt))
	# 停手一会儿、龙在游：镜头慢慢转回龙身后（拖着鼠标 / 滑屏时不抢）
	if ph == Ph.RIDE and spd > 6.0 and float(cam.get("_mouse_idle")) > FOLLOW_IDLE:
		var d := wrapf(h_yaw - cam.yaw, -PI, PI)
		if absf(d) < 2.2:
			cam.yaw += d * (1.0 - exp(-FOLLOW_K * dt))
	var b: Basis = cam.view_basis()
	var side := CAM_SIDE * clampf(_cam_d / CAM_D, 0.0, 1.0)
	var want_eye := _piv + b.z * _cam_d + b.x * side
	var eye := _fit(_piv, want_eye)
	# 被挡时当帧拉近（不看穿墙），不挡了慢慢退回去（同 camera_rig 的遮挡）
	var fd := eye.distance_to(_piv)
	var wd := want_eye.distance_to(_piv)
	if _occ_d < 0.0 or fd < _occ_d:
		_occ_d = fd
	else:
		_occ_d = lerpf(_occ_d, fd, 1.0 - exp(-3.0 * dt))
	if _occ_d < wd - 0.05:
		eye = _piv + (want_eye - _piv) / maxf(wd, 0.01) * _occ_d
		eye.y = maxf(eye.y, _floor(eye) + 1.2)
	if ph == Ph.RIDE:
		# 自检：机位实际离取景中心多远、被什么拉近过（frider 打出来）
		var ed := eye.distance_to(_piv)
		stat["cam_n"] = int(stat.get("cam_n", 0)) + 1
		stat["cam_sum"] = float(stat.get("cam_sum", 0.0)) + ed
		stat["cam_min"] = minf(float(stat.get("cam_min", 999.0)), ed)
		stat["cam_want"] = wd
		if ed < wd - 1.0:
			stat["cam_pulled"] = int(stat.get("cam_pulled", 0)) + 1
			var why: Dictionary = stat.get("cam_why", {})
			why[_fit_why] = int(why.get(_fit_why, 0)) + 1
			stat["cam_why"] = why
	cam.cine_xf = Transform3D(b, eye)
	cam.cine_fov = lerpf(cam.BASE_FOV, CAM_FOV + 8.0 * _boost_k, clampf(_cam_d / CAM_D, 0.0, 1.0))
	cam.cine_k = _cam_k
	_cam_own = true


## 取景中心：龙头和前三分之一龙身之间、往上一点（变身 / 缩回时从人身上平滑挪过去）
func _pivot_raw() -> Vector3:
	var rp := player.center() + Vector3.UP * 1.5
	if s != null and is_instance_valid(s) and ph != Ph.OUT:
		rp = player.center().lerp(_body(0.3), 0.55) + Vector3.UP * 1.8
	match ph:
		Ph.GROW:
			return (_c_start + Vector3.UP * 1.5).lerp(rp, smoothstep(0.0, 1.0, _t / GROW_T))
		Ph.SHRINK:
			return rp.lerp(_c0 + Vector3.UP * 0.6, smoothstep(0.0, 1.0, _t / SHRINK_T))
		Ph.OUT:
			return player.center() + Vector3.UP * 0.6
	return rp


## 机位别进墙 / 进地：取景中心 → 机位这条线被挡就收到挡住的地方之前（物理射线 + 新图的实心盒子 + 主城的挡镜头高度 + 地形采样 +
## 没有碰撞体的大块摆设：试剑台的立柱 / 方碑，按渲染的包围盒查），最近收到离取景中心 CAM_MIN 米；再不低于地面 1.2 米
const CAM_MIN := 6.0
var _fit_why := ""

func _fit(c: Vector3, eye: Vector3) -> Vector3:
	var full := c.distance_to(eye)
	if full < 0.01:
		return eye
	var k := 1.0
	_fit_why = "occ_d"
	var w := player.get_world_3d()
	if w != null and w.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(c, eye)
		q.collide_with_areas = false
		q.exclude = [player.get_rid()]
		var hit := w.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			k = minf(k, c.distance_to(hit["position"]) / full)
			var col: Variant = hit.get("collider")
			_fit_why = "ray:" + (str((col as Node).name) if col is Node else "?")
	var sh: Vector3 = player.solid_hit(c, eye, 0.6, 1.0, 0.0)
	if sh != Vector3.INF:
		k = minf(k, c.distance_to(sh) / full)
		_fit_why = "solid"
	var cam := player.cam
	var ofn: Callable = cam.occl_fn if cam.occl_fn.is_valid() else cam.floor_fn
	if ofn.is_valid():
		for i in range(1, 11):
			var t := float(i) / 10.0
			var p := c.lerp(eye, t)
			if p.y < float(ofn.call(p.x, p.z)) + 0.6:
				k = minf(k, maxf(t - 0.1, 0.0))
				_fit_why = "floor"
				break
	if w != null:
		var kp := _prop_block(w, c, eye, full)
		if kp < k:
			_fit_why = "prop"
		k = minf(k, kp)
	var d := full if k >= 0.999 else maxf(full * k * 0.92, minf(CAM_MIN, full))
	var e := c + (eye - c) / full * d
	e.y = maxf(e.y, _floor(e) + 1.2)
	return e


## 没有碰撞体的大块摆设（试剑台的立柱、方碑、门框）：渲染服务器按包围盒剔一遍这条线，挑 1.5 米以上的方块类网格（光环 / 地板 / 特效 / 人和龙都不算）
func _prop_block(w: World3D, c: Vector3, eye: Vector3, full: float) -> float:
	var k := 1.0
	for id: int in RenderingServer.instances_cull_ray(c, eye, w.scenario):
		var o: Object = instance_from_id(id)
		if not (o is MeshInstance3D):
			continue
		var mi := o as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.mesh is TorusMesh or mi.mesh is PlaneMesh or mi.mesh is QuadMesh:
			continue
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue      # 特效 / 灵体一类
		if (Vfx.root != null and Vfx.root.is_ancestor_of(mi)) or player.is_ancestor_of(mi):
			continue
		var ab := mi.global_transform * mi.get_aabb()
		if ab.size.x < 1.5 or ab.size.y < 1.5 or ab.size.z < 1.5 or ab.has_point(c):
			continue
		var hp: Variant = ab.intersects_segment(c, eye)
		if hp is Vector3:
			k = minf(k, c.distance_to(hp as Vector3) / full)
	return k


# ======================================================================
# 小工具
# ======================================================================

func _units(u: float) -> float:
	return float(kit.call("units", u))


## 找一个目标：air.target 还在、够得着就用它；否则 r 米内、离龙头朝向（或镜头前方）cone 弧度内最近的
func _pick(r: float, cone: float) -> Node3D:
	var c := player.center()
	var at: Variant = player.air.get("target")
	if is_instance_valid(at) and at is Node3D and Proj.alive(at) and Proj.aim_of(at as Node3D).distance_to(c) <= r + Proj.body_r(at as Node3D):
		return at as Node3D
	var hv := _hv()
	var cf: Vector3 = -player.cam.view_basis().z
	var best: Node3D = null
	var best_s := INF
	for e: Node3D in Proj.targets(player.get_tree()):
		var d := Proj.aim_of(e) - c
		var dl := d.length()
		if dl > r + Proj.body_r(e) or dl < 0.1:
			continue
		var a := minf(d.angle_to(hv), d.angle_to(cf))
		if a > cone:
			continue
		var sc := dl * (1.0 + a)
		if sc < best_s:
			best_s = sc
			best = e
	return best


# ======================================================================
# 别人那边只画（net → hero_fx.remote → kit_dragon.remote_fx 把 120 ~ 127 转来）
# ======================================================================

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not DragonFx.ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	match kind:
		FX_RIDE_ON:
			DragonFx.transform_burst(pos, true)
			QiFx.wave(pos - Vector3.UP * 0.6, 9.0, GOLD, 0.5, false, 0.04)
			Vfx.flash_light(pos, GOLD, 3.0, 16.0, 0.5)
		FX_RIDE_OFF:
			QiFx.wave(pos, 7.0, GOLD, 0.8, true, 0.04)
			var tw := Vfx.root.create_tween()
			tw.tween_interval(0.75)
			tw.tween_callback(func() -> void: DragonFx.shed(pos, true))
		FX_BITE:
			jaws_fx(pos, d, roll > 0.5)
		FX_LASH:
			DragonFx.tail_sweep(pos, d, clampf(roll, 3.0, 16.0), true, 220.0)
		FX_ORB:
			var o := {"p": pos, "v": d * ORB_SPD, "dead": false}
			orb_visual(o)
			var life := clampf(roll, 6.0, 80.0) / ORB_SPD
			var st := {"t": 0.0}
			var tw2 := Vfx.root.create_tween()
			tw2.tween_method(func(u: float) -> void:
				st["t"] = u
				o["p"] = pos + d * ORB_SPD * u
			, 0.0, life, life)
			tw2.tween_callback(func() -> void:
				o["dead"] = true
				var p: Vector3 = o["p"]
				var gy := KitFloor.at(p)
				orb_boom_fx(p, d, gy))
		FX_RSUMMON:
			summon_fx(pos, d, signf(roll) if absf(roll) > 0.01 else 1.0, false)
		FX_GULP:
			# 三期 §五 神龙降世吞咬：冲出去（破空 + 冲刺线）/ 咬中（月弧合 + 炸光）/ 扑空（月弧合）
			if roll < 0.5:
				Vfx.dash_start(pos, d, GOLD, 1.8)
				DragonFx._tear(pos + d * 2.0, d, 0.8, 2.8, 0.36, DragonFx.pal(true)["dark"], DragonFx.pal(true)["edge"])
				CgFx.ring_warp(pos, d, 4.0, GOLD, 0.3, 0.02)
			else:
				jaws_fx(pos, d, roll < 1.5)
				if roll < 1.5:
					DragonFx.claw_hit(pos, d, true, true)


## 静态画面要的地面高度（镜头架的 floor_fn；没有 = 0）
class KitFloor:
	static func at(p: Vector3) -> float:
		if Vfx.root == null or not is_instance_valid(Vfx.root):
			return 0.0
		var cam := Vfx.root.get_viewport().get_camera_3d()
		for c: Node in ([cam, cam.get_parent()] if cam != null else []):
			if c == null:
				continue
			var f: Variant = c.get("floor_fn")
			if f is Callable and (f as Callable).is_valid():
				return float((f as Callable).call(p.x, p.z))
		return 0.0
