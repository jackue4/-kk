extends Node3D
## 空战对手（魔修 / 陪练木人）：和主角同一套 R15 体素骨架，悬在半空，能被拳脚打出硬直、被重击击飞、
## 撞上地面 / 建筑砸出坑，也会追上来连打、远处放剑气。主角的空战近战见 air_melee.gd。
## · air_hit(attacker, info)：主角拳脚 / 重击的结算入口。返回 0 命中 / 1 被格挡 / 2 破防命中 / -1 无效。
##   info: dmg | dir 击退方向（三维）| kb 击退速度 | stun 硬直 | launch ""/"fwd"/"up"/"down" | heavy | contact
## · receive_hit(attacker, info)：法术 / 飞剑的结算入口（spell_projectile.gd 的 hurt 调用），只给轻硬直。
## · 被击飞（BLOWN）期间沿速度方向打射线：撞到地面 → 砸坑、倒地、再飘起；撞到墙柱 → 弹开。
## ai_enabled = false 的是陪练木人：只悬着挨打，不还手。
## pro = true 的是「真人陪练」：打法照着真人玩家来 —— 四拳一重击的连段、把主角击飞后瞬身追到头顶往地面砸、
## 挨第一下时有几率瞬身绕到背后反打、冲过来时护体、远处放光柱；主角放光柱时它会回一道，进入对波相持。
## 头顶有名牌和血条（血条下面一条细的是护体值）。
##
## —— 和主角同一套攻防规则（数据在 air_moves.gd）——
## · 护体值 guard_hp：挡一下轻击 -1、重手更多，削光即「破防」（长硬直）；主角蓄力过半的重击 / 瞬身反击直接破开；
##   从侧面、背后打进来的（主角的绕身击）护体不算数。不护体一会儿后慢慢回。
## · 被打飞（BLOWN）后再挨轻击 = 被按在半空「浮空」（JUGGLE），主角可以接空中连击和终结重击。
## · 防无限连：连着挨打硬直越来越短；连挨 _burst_at 下且有罡气就「挣脱」把主角震开；被打飞一段时间后「受身」
##   （一套里被打飞的次数越多越快）；浮空连挨 JUGGLE_MAX 下自动脱身。陪练木人（ai_enabled = false）这些都不会，随便打。
## · AI（_tick_chase）：看主角在干什么来选应对 —— 冲过来 → 护体 / 迎击 / 等着瞬身；蓄力 → 抢攻打断或躲开（水平低的会硬挡而被破防）；
##   一直护体 → 蓄力重击（红光）破防；露破绽 → 压上去；远了御风突进贴上来或放剑气；把主角打飞 → 瞬身追击往下砸。
##   每种应对都掷骰子（概率随 skill 涨）、有反应冷却，瞬身 / 追击 / 突进还要耗它自己的灵力 mp，所以不会「读指令必中」。
## · time_to_hit()：这一下还有多久打到主角 —— 主角的瞬身窗口看这个；出手前 0.14 秒拳头上会闪一下作提示。
## 故意不写 class_name：用 preload 引用。

signal died(foe: Node3D)

const VoxelHero := preload("res://scripts/voxel_hero.gd")
const SlimBar3D := preload("res://scripts/vivid/slim_bar_3d.gd")      # 2026-12-17 头顶小血条：圆润描边细条
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Rig := preload("res://scripts/fighter_rig.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Poses := preload("res://scripts/combat_poses.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Moves := preload("res://scripts/air_moves.gd")
const CS := preload("res://scripts/combat_stats.gd")      # 2026-11-23：主城飘字按大世界的口径显示（只改显示）
const Crit := preload("res://scripts/crit.gd")      # 2026-12-14 通用暴击

enum S { IDLE, CHASE, WINDUP, STRIKE, RECOVER, SHOOT, GUARD, STUN, BLOWN, DOWN, RISE, DEAD, VOLLEY, CLASH, JUGGLE, CRUSH, GRABBED, GRAB, BRAWL }

const QI := Color(0.95, 0.22, 0.32)
const DASH_SPD := 38.0        # 御风突进（远处冲过来）的速度
const MP_MAX := 100.0
const MP_REGEN := 9.0
const VANISH_MP := 30.0
const PURSUE_MP := 25.0
const DASH_MP := 12.0
const CUE_T := 0.14           # 出手前这么久闪一下提示（加上出拳的 0.085 秒，正好是瞬身窗口）
const BODY_Y := 0.95          # 身体中心离脚底
const AGGRO := 30.0
const LEASH := 90.0
const FLY_SPD := 14.0
const STRIKE_R := 2.6         # 出手那一下主角在这个距离内才算打中
const BOLT_SPD := 34.0
const BLOWN_DRAG := 0.55
const BLOWN_G := 5.0
const CRASH_MIN := 12.0       # 撞击速度超过这个才算砸实
const RESPAWN := 5.0

var player: Player
var display_name := "魔修"
var ai_enabled := true
var style := 0                # 0 魔修（黑衣白发） 1 陪练木人（草色） 2 真人陪练（青衣）
## 搜打撤里的「其他修士」（raid_manager.gd 生成）：主角在地面也照打不误、不复活、死后由管理器掉箱子
var raid := false
var dmg_mul := 1.0
var floor_fn := Callable()    # func(x, z) -> 地面高度
var pro := false              # 真人式打法（见文件头）
var qi := QI                  # 气劲 / 光柱颜色
## 搜打撤里自由活动（raid_manager.gd 填）：四处游荡、找附近的怪打；hostile 的见到主角就动手，
## 不 hostile 的各刷各的怪，被主角打了才翻脸。engage_ok 由管理器限流（同时围攻主角的不超过两个）。
var roam := false
var hostile := true
## 搜打撤里的修士由 raid_manager.gd 调（2026-11-20，用户反馈大世界的 AI 太强、老拉人对波）：
##   volley_init = false：不主动朝主角起手连发飞剑；主角先朝它连发，它才回敬（on_volley_incoming）→ 对波只由玩家触发
##   roam_skill：游荡修士的水平（0 ~ 1）
##   roam_near / roam_far：游荡时有多大几率往主角身边凑、凑到多近（倍数）。默认是老样子（五成半、18 ~ 50 米，总围着主角转）
var volley_init := true
var roam_skill := 0.5
var roam_near := 0.55
var roam_far := 1.0
## AI 队友（匹配不到真人时补位，raid_manager.gd 生成）：跟在主角身边、帮着打主角附近的怪；
## 打不到它、也锁不到它（不进索敌分组），不会翻脸，被怪打也不会死。ally_slot = 第几个队友（站位用），look_i = 按境界的装束
var ally := false
var ally_slot := 0
var look_i := -1
## 2026-11-23 数值重构：大世界的修士当成同区同级的「怪」——lv 和 meta "region"（raid_manager.spawn_rival 记的）一起定它的量级
## （RM._target_scale：主角打它的防御、它打主角的倍数 dmg_mul 都按这个现算）。气血 / 打怪的伤害都是大世界的实数
var lv := 1
var prey_dmg := 12.0
var dmg_in := Callable()      # func(主角打出的伤害) -> 实际扣的血（大世界：raid_manager.player_dmg_vs.bind(自己)）
var prey_fn := Callable()     # func(自己) -> 附近的一只怪（没有则 null）
## AI 道友的大脑（ally_brain.gd，2026-11-20 重做）：有它时游荡、打怪、挨打都交给它（_tick_roam / mob_hit），没有就是老的贴身跟随
var brain: RefCounted = null
var engage_ok := Callable()   # func(自己) -> 现在能不能去打主角
var _prey: Node3D = null
var _prey_cd := 0.0
var _swing_cd := 0.0
var _swung := false
var _roam_t := 0.0
var _roam_to := Vector3.ZERO
var _ci := 0                  # 连段打到第几下
var _hit_t := 0.085
var _strike_dir := Vector3.ZERO   # 非零：这一下的击飞方向（追击下砸）
var _chase_at := -1.0         # 把主角击飞后，这么久后瞬身追击
var _vanish_cd := 3.0
## 飞剑连发（真人式才会）：身后一排阵位不停出剑射向主角；主角也在朝自己连发时两股剑流对撞 → 飞剑对波
var _volley_cd := 7.0
var _volley_wind := 0.5
var _volley_fired := false
var _volley_acc := 0.0
var _volley_n := 0
var _volley_tick := 0.0
var _volley_aim := Vector3.ZERO      # 剑流现在指着哪儿：慢慢追主角，追不上疾行 / 闪现
var _beam_dir := Vector3.FORWARD     # 自己 → 主角的方向
var _tag: Label3D
var hp_max := 900.0
var hp := 900.0
var state := S.IDLE
var home := Vector3.ZERO

var visual: Node3D
var spin: Node3D
var hero: VoxelHero
var rig: Rig

var _t := 0.0
var _dur := 0.0
var _facing := 0.0
var _vel := Vector3.ZERO
var _cd := 1.5
var _shoot_cd := 4.0
var _string := 0              # 这一串还剩几下
var _heavy := false
var _hit_done := false
var _flash := 0.0
var _shake := 0.0
var _tumble := 0.0
var _tumble_v := 0.0
var _pitch := 0.0
var _alt := false
var _doomed := false
var _death_dir := Vector3.FORWARD
var _bolts: Array = []        # [面片, 位置, 速度, 寿命]
var _shots := 0
var _bar: MeshInstance3D
var _trail: Trail3D
var _guard_roll := false
var _crashed := false
## 打法水平 0~1（-1 = 按身份自动定：魔修 0.35 · 搜打撤里的修士 0.5 · 真人陪练 0.8）。
## 越高反应越快，护体 / 瞬身 / 挣脱 / 抓破绽的概率越大，连段越长、收招越短
var skill := -1.0
var mp := MP_MAX              # 它自己的灵力：瞬身 / 追击 / 突进都要耗
var guard_hp := Moves.GUARD_MAX
var burst := 1.0              # 罡气（挣脱用）
## 耐打程度（斗法台的高档陪练会调高，见 spar_zone.gd 的 TIERS）：护体值上限 / 罡气格数 / 多久回一格罡气 /
## 减伤比例 / 一段时间没挨打后每秒回的气血比例
var guard_max := Moves.GUARD_MAX
var burst_max := Moves.BURST_MAX
var burst_regen := Moves.BURST_REGEN
var armor := 0.0
var regen := 0.0
var _since_hit := 99.0
var _clash_phase := 0.0       # 对波时发力的相位（每场随机）
var _clash_to := Vector3.INF  # 对波开场要退到的位置（air_melee.gd 的 _clash_place 定的），INF = 不用动
var _clash_mv := 0.0
var _gbar: MeshInstance3D
var _guard_rest := 0.0        # 距上次护体挨打多久（够久了护体值才回）
var _combo_n := 0             # 这一套里已经挨了几下拳脚
var _combo_idle := 0.0
var _burst_at := 9            # 连挨到第几下就挣脱（每次重新掷）
var _launch_n := 0            # 这一套里被打飞了几次
var _juggle_n := 0            # 这一轮浮空挨了几下
var _tech_t := 1.0            # 这次被打飞后多久受身
var _iframe := 0.0
var _vanish_war := 0          # 最近互相瞬身了几回（越多越难再闪）
var _vanish_war_t := 0.0
var _read_cd := 0.0           # 反应冷却：做过一次判断后这么久内不再判断
var _p_guard_t := 0.0         # 主角已经连着护体多久
var _blocked_n := 0           # 这一串被主角挡了几下
var _dashing := false         # 正在御风突进贴上来
var _dash_cd := 2.0
var _cue := false             # 这一下的出手提示闪过了
var _pursue_n := 0            # 这一轮追击了几次
var _orbit := 1.0
var _orbit_t := 0.0
var _ghost_t := 0.0
var _guard_n := 0             # 这次护体连着挡下了几下
var _charged := false         # 这一下重击是蓄力的（红光、破防、起手慢）；否则是连段里连上的收尾重击
var _last_res := -1           # 上一下打主角的结果：0 打中 / 1 被挡 / 2 被瞬身 / -1 没打到
var _fast_open := false       # 刚挣脱 / 弹返 / 受身：下一次起手用快的
var hit_log := {}             # 自检看：挨主角拳脚时自己处在什么状态（状态名 → 次数）
var no_react := false         # 自检用：不自己护体 / 瞬身（照剧本直接打它的那几项要结果确定）
var _grab := false            # 这一下出手是擒拿
var _grab_yaw := 0.0
var _ungrab := 0.0            # 刚被摔过：这么久内抓不住第二次


func _ready() -> void:
	if not ally:
		add_to_group("air_foes")
		if raid:
			add_to_group("swordsmen")   # 地面近战也能锁它、砍它
	home = global_position
	hp = hp_max
	visual = Node3D.new()
	add_child(visual)
	spin = Node3D.new()
	spin.position.y = BODY_Y
	visual.add_child(spin)
	var holder := Node3D.new()
	holder.position.y = -BODY_Y
	spin.add_child(holder)
	# 样式（2026-11-23）：魔炎 / 霸哥 / 方块小人 / 冰雪战士里按名字定一个（hero_skin.gd 的 ai_key，空 = 方块小人）。
	# 只换画面上那个人：关节、招式、判定都还是这一套。陪练木人（style 1）还是木人
	var skin_key := HeroSkin.ai_key(display_name) if style != 1 else ""
	hero = VoxelHero.new({}, true, false, look_i, skin_key) if look_i >= 0 else VoxelHero.new(_palette(), true, false, -1, skin_key)
	holder.add_child(hero)
	rig = Rig.new(hero, Node3D.new(), 1.0, 0.0, 0.5)
	rig.cur = Poses.get_pose("f_idle")
	rig.play("f_idle")
	rig.w_up = 1.0
	rig.w_leg = 1.0
	rig.w_up_target = 1.0
	rig.w_leg_target = 1.0

	_bar = SlimBar3D.make(1.1, 0.085, Color("39c27a"), Color("9be36b"))
	_bar.position.y = 2.3
	_bar.layers = 1 if ally else 0      # 2026-12-08 敌人的血改挂目标牌（scripts/vivid/target_tag.gd），头顶红条不画；队友的照旧
	add_child(_bar)
	# 护体值：血条下面一条缩进的细金条，削掉了才显示
	_gbar = SlimBar3D.make(0.95, 0.045, Color(1.0, 0.82, 0.35))
	_gbar.position.y = 2.2
	_gbar.visible = false
	_gbar.layers = 1 if ally else 0
	add_child(_gbar)
	# 头顶名牌
	_tag = Label3D.new()
	_tag.text = ("%s%s  Lv.%d" % ["【队友】" if ally else "", display_name, lv]) if raid else display_name
	_tag.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("title")      # 2026-12-08 晴空漫画风：得意黑 + 粗墨边
	_tag.font_size = 40
	_tag.pixel_size = 0.006
	_tag.outline_size = 13
	_tag.modulate = Color.WHITE.lerp(qi, 0.3)
	_tag.outline_modulate = Color("161a26")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.position.y = 2.6
	add_child(_tag)
	_refresh_tag()

	# 被击飞时身后拖一道气浪
	_trail = Trail3D.new()
	_trail.width = 0.5
	_trail.lifetime = 0.35
	_trail.min_px = 3.0
	_trail.point_fn = center
	_trail.emitting = false
	_trail.material_override = MeshLib.trail_material(Color(1.0, 1.0, 1.0), Color(0.8, 0.85, 0.95), 0, 0.9)
	Vfx.root.add_child(_trail)


func _exit_tree() -> void:
	if is_instance_valid(_trail):
		_trail.queue_free()
	for b: Array in _bolts:
		if is_instance_valid(b[0]):
			(b[0] as Node).queue_free()
	_bolts.clear()


func _palette() -> Dictionary:
	if style == 2:
		return {
			VoxelHero.W: Color(0.16, 0.6, 0.58), VoxelHero.W2: Color(0.86, 0.87, 0.9),
			VoxelHero.W3: Color(0.3, 0.7, 0.66), VoxelHero.T: Color(0.1, 0.32, 0.36),
			VoxelHero.T2: Color(0.4, 0.8, 0.76), VoxelHero.H: Color(0.36, 0.24, 0.16),
			VoxelHero.H2: Color(0.5, 0.36, 0.24), VoxelHero.G: Color(0.95, 0.92, 0.85),
			VoxelHero.J: Color(0.95, 0.8, 0.85), VoxelHero.K: Color(0.82, 0.83, 0.86),
			VoxelHero.K2: Color(0.6, 0.62, 0.66),
		}
	if style == 1:
		return {
			VoxelHero.W: Color(0.78, 0.66, 0.45), VoxelHero.W2: Color(0.66, 0.54, 0.36),
			VoxelHero.W3: Color(0.55, 0.45, 0.3), VoxelHero.T: Color(0.45, 0.32, 0.2),
			VoxelHero.T2: Color(0.6, 0.45, 0.28), VoxelHero.S: Color(0.86, 0.76, 0.56),
			VoxelHero.S2: Color(0.8, 0.68, 0.48), VoxelHero.H: Color(0.5, 0.38, 0.24),
			VoxelHero.H2: Color(0.6, 0.47, 0.3), VoxelHero.K: Color(0.4, 0.3, 0.2),
			VoxelHero.K2: Color(0.5, 0.4, 0.28), VoxelHero.G: Color(0.7, 0.2, 0.18),
			VoxelHero.J: Color(0.7, 0.2, 0.18), VoxelHero.M: Color(0.5, 0.3, 0.2),
		}
	return {
		VoxelHero.W: Color(0.17, 0.14, 0.22), VoxelHero.W2: Color(0.11, 0.09, 0.16),
		VoxelHero.W3: Color(0.32, 0.2, 0.3), VoxelHero.T: Color(0.62, 0.1, 0.2),
		VoxelHero.T2: Color(0.92, 0.3, 0.36), VoxelHero.G: Color(0.72, 0.56, 0.3),
		VoxelHero.J: Color(0.85, 0.2, 0.3), VoxelHero.H: Color(0.86, 0.86, 0.92),
		VoxelHero.H2: Color(0.66, 0.69, 0.8), VoxelHero.EI: Color(0.85, 0.15, 0.1),
		VoxelHero.K: Color(0.1, 0.08, 0.13), VoxelHero.K2: Color(0.36, 0.3, 0.36),
		VoxelHero.S: Color(0.9, 0.86, 0.86), VoxelHero.S2: Color(0.8, 0.7, 0.76),
	}


# ---------- 查询 ----------

func is_alive() -> bool:
	return state != S.DEAD


## 被打飞 / 浮空中（主角可以追击、接空中连击）
func is_launched() -> bool:
	return state == S.BLOWN or state == S.JUGGLE


## 被按在半空（空中连击中）
func is_juggled() -> bool:
	return state == S.JUGGLE


func is_broken() -> bool:
	return false


func guard_ratio() -> float:
	return clampf(guard_hp / guard_max, 0.0, 1.0)


## 这一下还有多久打到主角（主角的瞬身窗口用）；没在出手、够不着、主角不在空战时为 INF
func time_to_hit() -> float:
	if player == null or state == S.DEAD or player.st != Player.St.AIR or player.dead:
		return INF
	var d := player.center().distance_to(center())
	if state == S.WINDUP:
		return (_dur - _t) + 0.085 if d < 8.5 else INF
	if state == S.STRIKE and not _hit_done:
		return maxf(_hit_t - _t, 0.0) if d < STRIKE_R + 2.5 else INF
	return INF


func _roll_burst_at() -> void:
	# 水平越高挣脱得越早：魔修 9~12 下，真人陪练 6~9 下（一套五连 + 击飞 + 空中连击大约 9~10 下）
	var lo := int(round(lerpf(10.0, 5.5, clampf(skill, 0.0, 1.0))))
	_burst_at = randi_range(lo, lo + 3)


## ---- 地面近战（PlayerMelee）要的接口 ----
func is_hostile() -> bool:
	return ai_enabled and state != S.IDLE and state != S.DEAD


func is_airborne() -> bool:
	return false


func is_downed() -> bool:
	return state == S.DOWN


func blade_hand() -> Vector3:
	return center()


func blade_tip() -> Vector3:
	return center() + Basis(Vector3.UP, _facing) * Vector3(0.0, 0.2, -1.0)


func begin_deathblow() -> void:
	pass


func deathblow_hit(_dir: Vector3) -> void:
	pass


## 打主角：空战走 AirMelee，地面（仅搜打撤）走 PlayerMelee
func _hit_player(info: Dictionary) -> int:
	info["dmg"] = float(info.get("dmg", 6.0)) * dmg_mul
	if player.st == Player.St.GROUND and raid:
		return player.melee.receive_attack(self, info)
	return player.air.receive_attack(self, info)


func is_volleying() -> bool:
	return (state == S.VOLLEY and _volley_fired) or state == S.CLASH


## 正在起手或连发飞剑（主角可以接下来对波）
func volley_active() -> bool:
	return state == S.VOLLEY


## 对波时自己这一头（身前一点）
func clash_origin() -> Vector3:
	return center() + _beam_dir * 0.95 + Vector3.UP * 0.2


## 对波时每秒把交汇点往主角那边顶多少（全程为 1）。规则见 air_moves.gd「飞剑对波」：
## 底劲 × 技能强度（看水平）× 灵力余量 × (1 + 发力)。发力是一阵一阵的 —— 水平越高平均越大，但总有松劲的空当，
## 主角抓住那一下猛点就能顶回去。t 相持已过多久；dt > 0 时顺带扣这一帧的灵力
func clash_output(t: float, dt: float) -> float:
	if dt > 0.0:
		mp = maxf(mp - Moves.CLASH_MP * dt, 0.0)
	var tech := 0.8 + 0.4 * skill
	var src := lerpf(0.55, 1.0, mp / MP_MAX) if mp > 0.0 else 0.25
	var wave := 0.5 + 0.5 * sin(t * (2.3 + skill) + _clash_phase)
	var surge := (0.3 + 0.75 * skill) * (0.55 + 0.9 * wave)
	return Moves.CLASH_BASE * tech * src * (1.0 + surge)


func clash_power() -> float:
	return clash_output(0.0, 0.0)


func velocity() -> Vector3:
	return _vel


func center() -> Vector3:
	return global_position + Vector3(0.0, BODY_Y, 0.0)


func aim_point() -> Vector3:
	return center()


func chip_colors() -> Array:
	return hero.chip_colors()


func hp_ratio() -> float:
	return hp / hp_max


func posture_ratio() -> float:
	return 0.0


func state_name() -> String:
	match state:
		S.WINDUP:
			return "蓄势·重击" if _heavy else "蓄势"
		S.STRIKE:
			return "出手"
		S.SHOOT:
			return "剑气"
		S.GUARD:
			return "护体"
		S.STUN:
			return "硬直"
		S.BLOWN:
			return "击飞"
		S.DOWN:
			return "坠地"
		S.RECOVER:
			return "破绽"
		S.DEAD:
			return "溃散"
		S.VOLLEY:
			return "飞剑连发"
		S.CLASH:
			return "飞剑对波"
		S.JUGGLE:
			return "浮空"
		S.CRUSH:
			return "破防"
		S.GRABBED:
			return "被擒"
		S.GRAB:
			return "抡摔"
		S.BRAWL:
			return "拳劲对拼"
	if _dashing:
		return "御风突进"
	return "悬停" if not ai_enabled else "对峙"


func _enter(s: S, dur := 0.0) -> void:
	state = s
	_t = 0.0
	_dur = dur
	if s == S.GUARD:
		_guard_n = 0
	elif s == S.CHASE:
		_guard_roll = false      # 回到对峙：主角下一次冲过来重新判断一回


## 演示用：回到原位、满血、清掉动量
func demo_reset(pos: Vector3) -> void:
	home = pos
	global_position = pos
	hp = hp_max
	_vel = Vector3.ZERO
	_doomed = false
	_tumble = 0.0
	_pitch = 0.0
	_reset_fight()
	visual.visible = true
	_bar.visible = true
	_tag.visible = true
	_trail.emitting = false
	_enter(S.IDLE)
	rig.play("f_idle")


## 换一档水平（斗法台的择阶碑，见 spar_zone.gd）：名字、水平、气血、气劲颜色一起换，回满、回原位
func retune(nm: String, sk: float, hp_v: float, is_pro: bool, col: Color, tough := {}) -> void:
	display_name = nm
	skill = sk
	pro = is_pro
	qi = col
	hp_max = hp_v
	set_tough(tough)
	if _tag != null:
		_tag.text = nm
		_tag.modulate = Color.WHITE.lerp(col, 0.45)
	if state == S.DEAD:
		return      # 正在重新凝聚：等它出来就是新的这一档
	global_position = home
	stand_down()


## 耐打程度：guard 护体值上限 | bursts 罡气格数 | burst_cd 多久回一格 | armor 减伤 | regen 脱战回血 | dmg 出手伤害倍率
func set_tough(t: Dictionary) -> void:
	guard_max = float(t.get("guard", Moves.GUARD_MAX))
	burst_max = float(t.get("bursts", Moves.BURST_MAX))
	burst_regen = float(t.get("burst_cd", Moves.BURST_REGEN))
	armor = float(t.get("armor", 0.0))
	regen = float(t.get("regen", 0.0))
	dmg_mul = float(t.get("dmg", 1.0))
	guard_hp = minf(guard_hp, guard_max)


## 只换气血上限、保持现在的血量比例（主角换了境界，斗法台按他的伤害重新定陪练的血量）
func rescale_hp(hp_v: float) -> void:
	var k := hp / maxf(hp_max, 1.0)
	hp_max = hp_v
	hp = hp_v * k


## 收手（主角陨落被送回出生点时，main.gd 调）：回满、清掉这一场的状态，回原位悬着
func stand_down() -> void:
	if state == S.DEAD:
		return
	hp = hp_max
	_doomed = false
	_vel = Vector3.ZERO
	_trail.emitting = false
	_reset_fight()
	_enter(S.IDLE)
	rig.play("f_idle")


## 攻防资源和连段计数回到开局
func _reset_fight() -> void:
	mp = MP_MAX
	guard_hp = guard_max
	burst = 1.0
	_combo_n = 0
	_launch_n = 0
	_juggle_n = 0
	_iframe = 0.0
	_vanish_war = 0
	_blocked_n = 0
	_pursue_n = 0
	_dashing = false
	_string = 0
	_chase_at = -1.0
	_vanish_cd = 2.0
	_dash_cd = 1.5
	_read_cd = 0.0
	_p_guard_t = 0.0
	_grab = false
	_ungrab = 0.0
	_roll_burst_at()


## 演示用：立刻起手一下（heavy：红光重击）
func force_attack(heavy: bool) -> void:
	_string = 1
	_begin_windup(0.42, heavy)


# ---------- 受击 ----------

func _frontal(dir: Vector3) -> bool:
	var f := Basis(Vector3.UP, _facing) * Vector3.FORWARD
	return f.dot(Vector3(dir.x, 0.0, dir.z).normalized()) < 0.2


func _refresh_tag() -> void:
	if ally and _tag != null:
		_tag.modulate = Color(0.5, 0.95, 0.8)
	elif roam and _tag != null:
		_tag.modulate = Color(1.0, 0.45, 0.4) if hostile else Color(0.85, 1.0, 0.9)


## 队友跟着主角升级：等级、名牌、打怪的伤害。2026-11-23：hp_v > 0 时气血上限也跟着换、现在的血按比例（新曲线每级 ×1.37，渡劫 ×2.75，只在生成时算会落后好几倍）
func set_level(n: int, dmg: float, hp_v := -1.0) -> void:
	prey_dmg = dmg
	if hp_v > 0.0 and absf(hp_v - hp_max) > 0.001 * hp_v:
		rescale_hp(hp_v)
	if n != lv:
		lv = n
		if _tag != null:
			_tag.text = "%s%s  Lv.%d" % ["【队友】" if ally else "", display_name, lv]


## 被怪打中（游荡刷怪时）：掉点血做做样子，不会被怪打死
func mob_hit(dmg: float, _dir: Vector3, _mob: Node3D = null, _heavy := false) -> void:
	if state == S.DEAD:
		return
	if brain != null:
		# AI 道友：真的掉血，血少了会撤、打空了重伤离场（ally_brain.gd）
		brain.call("on_hit", dmg, _dir, _mob, _heavy)
		_flash = 0.7
		return
	hp = maxf(hp - dmg * 0.25, hp_max * 0.2)
	_flash = 0.7


## real = 已经是实伤（2026-11-23：AI 道友打它，量级同它们打怪的 prey_dmg），不再走主角的 dmg_in 换算
func _take(dmg: float, dir: Vector3, heavy: bool, real := false) -> void:
	dmg *= 1.0 - armor
	_since_hit = 0.0
	# 2026-12-14 通用暴击（scripts/crit.gd）：局内走 dmg_in（raid_manager.player_dmg_vs 里掷），主城陪练 / 擂台陪练没有 dmg_in 的在这里掷；
	# 暴没暴都带给飘字——以前只有 raid_mob 取，打修士暴击了没有任何标记
	var crit := false
	if not real:
		Crit.take()
		if dmg_in.is_valid():
			dmg = float(dmg_in.call(dmg))
		else:
			dmg = Crit.hit(dmg)
		crit = Crit.take()
	if roam and not hostile and not ally:
		hostile = true
		_refresh_tag()
	_prey = null
	hp = maxf(hp - dmg, 0.0)
	_flash = 1.0
	_shake = 0.1
	_death_dir = dir
	Vfx.damage_number(center() + Vector3(0, 0.9, 0), _shown_dmg(dmg), Color(1.0, 0.85, 0.5) if heavy else Color.WHITE, {"crit": crit})


## 飘字的数。2026-11-23：主城（斗法台陪练、试剑台的木人 / 魔修 / 陪练，raid = false）扣的是原始数（招式倍率 × 境界基数，血也按它配），
## 只把飘字换成大世界的口径（招式单位 × 主角同级打怪一单位的伤害），免得大世界里飘「1.4亿」、回主城只飘「110」。扣血不动。
## 大世界的修士、擂台陪练（raid = true）照旧
func _shown_dmg(dmg: float) -> float:
	if raid or player == null:
		return dmg
	var hl := 1
	var pf: Variant = load("res://scripts/raid_profile.gd")      # 运行时 load：raid_profile 那一串不该被本文件 preload 进来
	if pf != null:
		hl = int((pf.call("cult", player.realm_idx) as Array)[0])
	return dmg / CS.base(player.realm_idx) * CS.unit_same(hl)


## 被别人对波的空间波动震开
func blast_away(from: Vector3, spd: float) -> void:
	if ally or state == S.DEAD or state == S.CLASH or state == S.BLOWN or state == S.DOWN:
		return
	var d := center() - from
	d = (d.normalized() + Vector3.UP * 0.25).normalized() if d.length_squared() > 0.01 else Vector3.UP
	_prey = null
	_enter(S.STUN, 0.7)
	_vel = d * spd
	_flash = 0.6
	rig.play("f_hurt")


## 主角拳脚 / 重击的结算。info 另有：gd 削多少护体值 | brk 破防 | burst 主角挣脱的气浪（挡不了、躲不了）
func air_hit(attacker: Node3D, info: Dictionary) -> int:
	if ally or state == S.DEAD or state == S.CLASH or _iframe > 0.0:
		return -1   # 队友打不到；飞剑对波相持中、刚挣脱 / 受身的一瞬间谁也打不进来
	if state == S.BRAWL or state == S.GRABBED or state == S.GRAB:
		return -1   # 对拼 / 被擒 / 正抡着人：别的攻击打不进来
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var heavy: bool = info.get("heavy", false)
	var launch: String = info.get("launch", "")
	var kb: float = info.get("kb", 3.0)
	var forced: bool = info.get("burst", false)
	# 拳劲对拼：自己这一拳也正打向主角、还没打出去 —— 两边的拳头撞在一起，进入高速互殴（air_melee.gd 的 _start_brawl）
	if state == S.STRIKE and not _hit_done and not _heavy and not _grab and not forced and not heavy and launch == "" \
			and not bool(info.get("ranged", false)) and ai_enabled and attacker == player and player.air.can_brawl():
		player.air.start_brawl(self)
		return -1
	var sn := state_name()
	hit_log[sn] = int(hit_log.get(sn, 0)) + 1
	# 瞬身：还没被打住时，看准了闪到主角背后反打（耗灵力、有冷却、掷骰子）
	if not forced and _try_vanish(heavy or launch != ""):
		return -1
	# 反应护体：悬停 / 对峙中看见这一下从正面打过来，来得及就抬手挡（掷骰子；自己在出招、收招、挨打硬直里时不行）
	if not forced and ai_enabled and not no_react and (state == S.IDLE or state == S.CHASE) and _frontal(dir) and randf() < 0.18 + 0.5 * skill:
		_dashing = false
		_enter(S.GUARD, randf_range(0.7, 1.1))
		rig.play("f_guard")
	var crushed := false
	if state == S.GUARD and not forced and _frontal(dir):
		# 正面挡下：削护体值。破防招直接削光；削光了这一击照吃，随后长硬直
		guard_hp -= guard_max if bool(info.get("brk", false)) else float(info.get("gd", 1.0))
		_guard_rest = 0.0
		if guard_hp > 0.0:
			_vel = dir * 2.5
			_t = maxf(_t - 0.25, 0.0)  # 被压着打：护体再撑一会儿
			_guard_n += 1
			# 弹返：连着挡下两下以上，有机会一把震开主角、马上反打 —— 所以打在护体上要变招（绕身 / 蓄力重击），别一直点
			if ai_enabled and _guard_n >= 2 and player != null and attacker == player and randf() < 0.2 + 0.4 * skill:
				_parry()
			return 1
		crushed = true
	var broke := state == S.GUARD   # 护体中被打进来：破防，或是从侧面 / 背后打的（绕身击）
	_combo_n += 1
	_combo_idle = 0.0
	_dashing = false
	_take(float(info.get("dmg", 10.0)) * (Moves.CRUSH_DMG if state == S.CRUSH else 1.0), dir, heavy)
	if launch != "" and not crushed:
		_launch_n += 1
		_juggle_n = 0
		_launch(dir * kb)
		if hp <= 0.0:
			_doomed = true
		return 2 if broke else 0
	if hp <= 0.0:
		_die(info.get("contact", center()) as Vector3)
		return 0
	if crushed:
		# 这一击的力道用在打碎护体上了：不击飞，人留在原地长硬直（接下来随便打）
		_crush(dir)
		return 2
	if state == S.DOWN:
		if bool(info.get("otg", false)):
			# 趴在坑里又被补了一发（坠星踏 / 剑雨）：再趴一小会儿就起身，起身照样带无敌
			_dur = _t + Moves.OTG_HOLD
			_shake = 0.22
		else:
			_dur += 0.15
		return 0
	# 挣脱：连着挨了够多下、手里有罡气 → 把主角震开（被破防的硬直里不行）
	if ai_enabled and not forced and state != S.CRUSH and burst >= 1.0 and _combo_n >= _burst_at:
		_burst_escape()
		return 0
	var stun := float(info.get("stun", 0.45)) * Moves.stun_scale(_combo_n)
	if state == S.BLOWN or state == S.JUGGLE:
		_juggle(dir, kb, stun)
		return 0
	_enter(S.STUN, stun + (0.5 if broke else 0.0))
	_vel = dir * kb
	_alt = not _alt
	rig.snap(Poses.lerp_pose(rig.cur, Poses.get_pose("f_hurt2" if _alt else "f_hurt"), 0.75),
			[[0.05, Poses.get_pose("f_hurt2" if _alt else "f_hurt"), 1]])
	return 2 if broke else 0


## 弹返：护体把主角这一串震开，自己马上起手反打
func _parry() -> void:
	_guard_n = 0
	var f := Basis(Vector3.UP, _facing) * Vector3.FORWARD
	var c := center() + f * 0.7
	Vfx.blade_clash(c, f, 1.3)
	Vfx.shockwave(c, f, Color.WHITE.lerp(qi, 0.4), 1.3)
	Sfx.play("block", 0.0, 0.75)
	Sfx.play("perfect", -8.0, 0.8)
	player.air.receive_parry(self)
	_string = randi_range(2, 3) + int(round(skill))
	_ci = 0
	_blocked_n = 0
	_begin_windup(0.14, false)


## 空中连击：被打飞 / 浮空时又挨了一下轻的 —— 被按在半空（几乎停住），硬直结束前主角可以接着打
func _juggle(dir: Vector3, kb: float, stun: float) -> void:
	_juggle_n += 1
	_trail.emitting = false
	if ai_enabled and _juggle_n >= Moves.JUGGLE_MAX:
		_tech()        # 连着挨到第四下：脱身（三下之内接终结重击才留得住）
		return
	_enter(S.JUGGLE, stun)
	_vel = _vel * 0.1 + dir * kb + Vector3.UP * 1.2
	_tumble_v = 0.0
	_alt = not _alt
	rig.snap(Poses.lerp_pose(rig.cur, Poses.get_pose("f_hurt2" if _alt else "f_hurt"), 0.75),
			[[0.05, Poses.get_pose("f_hurt2" if _alt else "f_hurt"), 1]])


## 受身：稳住身形、短暂无敌，这一套连段到此为止
func _tech() -> void:
	_trail.emitting = false
	_iframe = 0.45
	_vel = _vel.limit_length(6.0)
	_tumble_v = 0.0
	_enter(S.RISE, 0.35)
	rig.play("f_idle")
	Vfx.shockwave(center(), Vector3.UP, qi, 1.0)
	Vfx.glint(center(), Color.WHITE.lerp(qi, 0.4), 1.2)
	Sfx.play("dodge", -8.0, 1.4)
	_cd = 0.15         # 受身之后趁着无敌马上反扑（主角这时该守 / 该闪，不该接着按）
	_dash_cd = minf(_dash_cd, 0.3)
	_face_player()
	_fast_open = true
	if player != null and player.melee != null:
		player.melee.combat_event.emit("foe_tech", {"pos": center()})
	# 受身反击：水平高的有时直接瞬身到主角背后起手（耗灵力、吃瞬身的冷却）
	if ai_enabled and player != null and player.st == Player.St.AIR and _vanish_cd <= 0.0 and mp >= VANISH_MP 			and randf() < 0.1 + 0.5 * skill:
		_vanish_behind()


func _face_player() -> void:
	if player == null:
		return
	var d := player.center() - center()
	if Vector2(d.x, d.z).length_squared() > 0.01:
		_facing = atan2(-d.x, -d.z)


## 破防的那一下：护体罡气被打碎的画面和声音
func _crush_fx(dir: Vector3) -> void:
	guard_hp = 0.0
	_guard_rest = -Moves.CRUSH_T      # 破防硬直结束后再等一会儿才开始回
	var c := center()
	var gold := Color(1.0, 0.85, 0.45)
	Vfx.blade_clash(c, -dir, 1.4)
	Vfx.shockwave(c, dir, gold, 1.8)
	Vfx.ribbon_burst(c, dir, gold, 10, 12.0, 120.0, 0.4)
	Sfx.play("slam", -2.0, 1.5)
	Sfx.play("block", 0.0, 0.55)
	Combat.hitstop(0.12, 0.0)


## 破防：护体被打碎，长硬直（这段时间挡不了、闪不了、也挣脱不了，多吃伤害）
func _crush(dir: Vector3) -> void:
	_crush_fx(dir)
	_enter(S.CRUSH, Moves.CRUSH_T)
	_vel = dir * 6.0
	_string = 0
	rig.snap(Poses.lerp_pose(rig.cur, Poses.get_pose("f_crush"), 0.8), [[0.06, Poses.get_pose("f_crush"), 1]])


## 挣脱：耗一格罡气把主角震开，从连段里出来，随后马上反扑
func _burst_escape() -> void:
	burst -= 1.0
	_iframe = 0.6
	_combo_n = 0
	_roll_burst_at()
	_trail.emitting = false
	_tumble_v = 0.0
	_vel = Vector3.ZERO
	_enter(S.RECOVER, 0.3)
	_cd = 0.2
	_fast_open = true
	rig.play("f_burst")
	var c := center()
	Vfx.shockwave(c, Vector3.UP, qi, 2.6)
	Vfx.shockwave(c, Basis(Vector3.UP, _facing) * Vector3.FORWARD, Color.WHITE.lerp(qi, 0.5), 2.0)
	Vfx.ribbon_burst(c, Vector3.UP, qi, 14, 14.0, 180.0, 0.4)
	Sfx.play("slam", -3.0, 1.5)
	Combat.clear_hitstop()
	if player != null:
		if player.center().distance_to(c) < Moves.BURST_R:
			player.air.receive_burst(self)
		if player.melee != null:
			player.melee.combat_event.emit("foe_burst", {"pos": c})


## 瞬身（对手用）：悬停 / 逼近 / 护体 / 刚收招时，看见主角这一下打过来 → 闪到主角背后起手反打。
## 不是必中：耗灵力、有冷却、按水平掷骰子；互相连着瞬身时一回比一回难（_vanish_war），所以主角总能赢下来。
func _try_vanish(big: bool) -> bool:
	if not ai_enabled or no_react or player == null or _vanish_cd > 0.0 or mp < VANISH_MP:
		return false
	if Combat.sup_left(self) > 0.0:
		return false      # 2026-12-01 神识压制：瞬身不了
	if state != S.IDLE and state != S.CHASE and state != S.GUARD and state != S.RECOVER:
		return false
	var p := skill * (0.55 if big else 0.32) * pow(0.5, float(_vanish_war))
	if state == S.RECOVER:
		p *= 0.6       # 正露着破绽：反应慢半拍
	if randf() >= p:
		return false
	return _vanish_behind()


## 飞剑 / 法术打中
func receive_hit(_attacker: Node3D, info: Dictionary) -> int:
	if ally or state == S.DEAD or state == S.CLASH or _iframe > 0.0 or state == S.BRAWL or state == S.GRABBED or state == S.GRAB:
		return -1
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var heavy: bool = info.get("heavy", false)
	if state == S.GUARD and _frontal(dir) and not heavy:
		return 1
	_take(float(info.get("dmg", 10.0)), dir, heavy, bool(info.get("real", false)))
	if hp <= 0.0:
		if state == S.BLOWN or state == S.JUGGLE:
			_doomed = true
		else:
			_die(center())
		return 0
	_combo_idle = 0.0
	if state == S.BLOWN or state == S.DOWN or state == S.RISE or state == S.JUGGLE or state == S.CRUSH:
		return 0
	var kb: float = info.get("kb", 1.5)
	if state == S.STUN:
		_dur = maxf(_dur, _t + 0.22)
		_vel += dir * kb * 0.5
	else:
		_enter(S.STUN, 0.32 if heavy else 0.22)
		_vel = dir * kb
		_alt = not _alt
		rig.play("f_hurt2" if _alt else "f_hurt")
	return 0


## 瞬身到主角背后，紧接着起手两下。落点先过合法性检查（和主角同一套，见 air_melee.gd 的 safe_spot）；
## 找不到合法落点就不闪，返回 false
func _vanish_behind() -> bool:
	if has_meta("inh_pvp_cap"):
		return _vanish_stay()
	var pc := player.center()
	var away := pc - center()
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 1e-4 else Vector3.FORWARD
	var spot: Vector3 = player.air.safe_spot(pc, pc + away * 1.8 - Vector3(0.0, 1.05, 0.0))
	if spot == Vector3.INF:
		return false
	_vanish_cd = randf_range(5.0, 8.0) * lerpf(1.3, 0.8, skill)
	mp -= VANISH_MP
	_vanish_war += 1
	_vanish_war_t = 3.0
	_dashing = false
	Vfx.vanish(center(), qi)
	var old := center()
	global_position = spot
	Vfx.warp_line(old, center(), qi)
	var look := pc - center()
	_facing = atan2(-look.x, -look.z)
	_vel = Vector3.ZERO
	Sfx.play("warp", -4.0, 1.1)
	Combat.slowmo(0.4, 0.05, 0.16)     # 画面顿一下：看得清它闪到哪儿去了
	if player.melee != null:
		player.melee.combat_event.emit("foe_vanish", {"pos": center()})
	_string = 2
	_ci = 0
	_blocked_n = 0
	_begin_windup(0.24, false)
	return true


## 2026-12-11 擂台的陪练顶替真人：和真人斗法一个规矩，瞬身只是躲开这一下，人不挪位置；贴着的话接着起手反打
func _vanish_stay() -> bool:
	_vanish_cd = randf_range(5.0, 8.0) * lerpf(1.3, 0.8, skill)
	mp -= VANISH_MP
	_vanish_war += 1
	_vanish_war_t = 3.0
	_dashing = false
	_iframe = maxf(_iframe, 0.4)
	_vel = Vector3.ZERO
	Vfx.perfect_dodge(center(), player.center(), qi)
	Sfx.play("perfect", -6.0, 1.1)
	if player.melee != null:
		player.melee.combat_event.emit("foe_vanish", {"pos": center()})
	_face_player()
	if player.center().distance_to(center()) < 4.5:
		_string = 2
		_ci = 0
		_blocked_n = 0
		_begin_windup(0.24, false)
	return true


## 主角朝自己连发飞剑：真人式对手大概率回敬一轮，两股剑流对上就是飞剑对波
func on_volley_incoming(_p: Node3D) -> void:
	if not pro or not ai_enabled or _volley_cd > 3.0:
		return
	if state == S.IDLE or state == S.CHASE or state == S.RECOVER or state == S.SHOOT or state == S.GUARD:
		if randf() < 0.8:
			_start_volley(0.3)


func _start_volley(wind: float) -> void:
	wind = maxf(wind, 0.45)
	_enter(S.VOLLEY, wind + 2.6)
	_volley_wind = wind
	_volley_fired = false
	_volley_acc = 0.0
	_volley_tick = 0.35
	_volley_cd = randf_range(9.0, 13.0)
	_vel = Vector3.ZERO
	_aim_beam(1.0)
	rig.play("f_point")
	Vfx.cast_charge(center() + _beam_dir * 0.6, qi, wind)
	Sfx.play("ascend", -9.0, 1.4)
	if player != null:
		player.air.clash_warn(self)   # 主角那边时停一下、亮预警，给他点「剑」接波的时间


func _aim_beam(k: float) -> void:
	if player == null:
		return
	var d := player.center() - (center() + Vector3.UP * 0.2)
	if d.length_squared() < 0.25:
		return
	_beam_dir = _beam_dir.slerp(d.normalized(), clampf(k, 0.0, 1.0)).normalized()
	_facing = atan2(-_beam_dir.x, -_beam_dir.z)


## 这位算哪个境界的档位（对波出多少剑、剑多大，见 Realm.COMBAT）：按境界装束的（大世界里的修士）就是那个境界；
## 没有境界装束的（斗法台的陪练、旧的魔修）跟着主角的境界走 —— 它们的气血本来也是按主角境界配的
func tier_realm() -> int:
	if look_i >= 0:
		return look_i
	return player.realm_idx if player != null else 2


## 出一柄剑：肩后一道五柄的弧上轮着出，飞到 pt 撞碎（只是画面，伤害按时间另算）
func _emit_sword(pt: Vector3, big := false) -> void:
	_volley_n += 1
	var k := _volley_n % 5
	var from := center() + Basis(Vector3.UP, _facing) * Vector3((float(k) - 2.0) * 0.8, 1.5 - absf(float(k) - 2.0) * 0.3, 1.0)
	var pf := Realm.combat(tier_realm())
	var sz: float = pf["clash_sz"]
	# 对波相持中的剑更大、拖尾更宽（big），出手处和落点都散开：一大片剑撞向交汇点周围；多大、铺多宽按自己的境界档位
	if big:
		var wide: float = pf["clash_wide"]
		var axis := pt - center()
		axis = axis.normalized() if axis.length_squared() > 1e-4 else Vector3.FORWARD
		var sx := axis.cross(Vector3.UP)
		sx = sx.normalized() if sx.length_squared() > 1e-4 else Vector3.RIGHT
		var sy := sx.cross(axis)
		from += (sx * randf_range(-1.0, 1.0) + sy * randf_range(-0.5, 0.8)) * wide
		pt += (sx * randf_range(-1.1, 1.1) + sy * randf_range(-0.9, 0.9)) * lerpf(1.0, wide, 0.6)
	Proj.launch(player, Proj.K.SWORD, from, null, pt, {"dmg": 0.0, "ghost": true, "straight": true, "end": pt, "color": qi,
			"speed": Moves.CLASH_SWORD_SPD if big else 80.0, "hold": 0.07, "light": true, "lite": true, "sfx": _volley_n % 4 == 0, "trauma": 0.0, "life": 1.6,
			"tw": (0.17 * sz / Moves.CLASH_SWORD) if big else 0.09, "scale": Proj.SWORD_SCALE * (sz if big else 1.0)})
	if _volley_n % 2 == 0:
		Vfx.glint(from, Color.WHITE.lerp(qi, 0.4), 0.45)


## 对波开始（air_melee.gd 调）：定在原地，剑都射向交汇点
func clash_begin() -> void:
	_clash_phase = randf() * TAU
	_clash_mv = 0.0
	_clash_to = Vector3.INF
	_aim_beam(1.0)
	_volley_fired = true
	_enter(S.CLASH, 99.0)
	_vel = Vector3.ZERO
	rig.play("f_point")


## 对波开场的站位（air_melee.gd 的 _clash_place 调）：dur 秒内滑到 to（落点那边已经查过合法性）
func clash_place(to: Vector3, dur: float) -> void:
	_clash_to = to
	_clash_mv = dur
	Vfx.body_ghost(visual, Color.WHITE.lerp(qi, 0.6), 0.5, 0.3)


## 对波赢了主角的那一下：剑流一拥而上扑向他（只是画面，伤害在 air_melee.gd 里结算）
func clash_overrun(at: Vector3) -> void:
	for i in 16:
		_emit_sword(at, true)


## 对波结束：赢了收招喘口气；输了随后会被主角的 air_hit 轰飞
func clash_end(player_won: bool) -> void:
	if player_won:
		_enter(S.STUN, 0.3)   # 退出相持（相持中是无敌的），紧接着吃主角破阵的那一下
	if not player_won:
		_enter(S.RECOVER, 1.0)
		rig.play("f_idle")


func _tick_volley(dt: float) -> void:
	_aim_beam(1.0 if not _volley_fired else 3.0 * dt)
	if not _volley_fired:
		if _t < _volley_wind:
			return
		_volley_fired = true
		_volley_aim = player.center()
		player.air.clash_warn_fired(self)
		Vfx.shockwave(clash_origin(), _beam_dir, qi, 1.0)
		if player.air.foe_volley_started(self):
			return
	var pc := player.center()
	# 剑流不是死追着人：落点以每秒 11 米的速度挪向主角，平常挪动甩不掉，长按疾行 / 闪现就能甩开
	_volley_aim = _volley_aim.move_toward(pc, 11.0 * dt)
	_volley_acc += dt * 12.0
	while _volley_acc >= 1.0:
		_volley_acc -= 1.0
		_emit_sword(_volley_aim)
	# 伤害：主角还在落点附近、又没在疾行 / 闪现，才算被剑流打中（护体能挡、瞬身能躲）
	_volley_tick -= dt
	if _volley_tick <= 0.0:
		_volley_tick = 0.3
		if center().distance_to(pc) < 60.0 and pc.distance_to(_volley_aim) < 1.8 and not player.is_dashing() 				and player.cam.air_boost.length() < 0.05:
			var res: int = _hit_player({"dmg": 3.5, "heavy": false, "kb": 3.0, "dir": _beam_dir, "contact": pc, "ranged": true})
			if res >= 0:
				Vfx.hit(pc, _beam_dir, qi, 0.7)
	if _t >= _dur:
		_enter(S.RECOVER, 0.9)
		rig.play("f_idle")


## 被主角瞬身闪到背后：这一下打空，露出破绽
func on_vanished() -> void:
	if state == S.DEAD or state == S.BLOWN:
		return
	_enter(S.RECOVER, 1.0)
	_string = 0
	_vel = Vector3.ZERO
	_dashing = false
	_chase_at = -1.0


func _launch(v: Vector3) -> void:
	_enter(S.BLOWN, 1.7)
	_vel = v
	_crashed = false
	_dashing = false
	_string = 0
	# 多久后能受身：一套里被打飞的次数越多越快；水平低的反应慢一些
	_tech_t = Moves.tech_time(_launch_n) * lerpf(1.3, 1.0, skill)
	_tumble_v = 13.0 if v.y > -0.5 * v.length() else 0.0
	rig.snap(Poses.lerp_pose(rig.cur, Poses.get_pose("f_blown"), 0.8), [[0.06, Poses.get_pose("f_blown"), 1]])
	_trail.clear()
	_trail.emitting = true


func _die(hit: Vector3) -> void:
	_enter(S.DEAD, RESPAWN)
	_trail.emitting = false
	_vel = Vector3.ZERO
	Vfx.shatter(visual, hit, _death_dir, Color.WHITE.lerp(QI, 0.6), 1.2)
	Vfx.ribbon_burst(hit, Vector3.UP, QI, 10, 8.0, 170.0, 0.45)
	Sfx.play("execute", -4.0, 1.1)
	visual.visible = false
	_bar.visible = false
	_gbar.visible = false
	_tag.visible = false
	if player != null and player.melee != null:
		player.melee.combat_event.emit("air_kill", {"pos": hit})
	died.emit(self)


func _respawn() -> void:
	global_position = home
	hp = hp_max
	_doomed = false
	_tumble = 0.0
	_pitch = 0.0
	_vel = Vector3.ZERO
	_reset_fight()
	visual.visible = true
	_bar.visible = true
	_tag.visible = true
	_enter(S.IDLE)
	rig.play("f_idle")
	_cd = 2.0
	Vfx.reappear(center(), QI)


## 撞上场景：地面 / 台面砸坑倒地，墙柱弹开
func _crash(pos: Vector3, normal: Vector3) -> void:
	var spd := _vel.length()
	var ground := normal.y > 0.6
	global_position = pos + normal * 0.05
	if spd < CRASH_MIN:
		_vel = _vel.bounce(normal) * 0.3
		if ground:
			_vel.y = maxf(_vel.y, 1.5)
		return
	var power := clampf(spd / 34.0, 0.7, 1.6)
	var dmg := 26.0 * power * (1.0 + 0.012 * float(player.realm["dmg"])) if player != null else 26.0
	_take(dmg, -normal, true)
	Combat.hitstop(0.09, 0.0)
	Sfx.play("slam", -1.0, 0.8)
	Sfx.play("thud", -2.0, 0.6)
	if ground:
		Vfx.dun_slam(pos, QI.lerp(Color.WHITE, 0.5), power)
		Vfx.crater(pos, power)
	else:
		Vfx.impact(pos, normal.cross(Vector3.UP), Color.WHITE, 4)
		Vfx.wall_crash(pos, normal, power)
		# 2026-11-25 场景破坏：被打飞撞上墙 —— 墙也跟着塌一块（关卡不支持时这一下什么都不做）
		if ResourceLoader.exists("res://scripts/destruct.gd"):
			var dx: GDScript = load("res://scripts/destruct.gd")
			if dx != null:
				dx.call("body_crash", pos, -normal * spd, 0.6)
	if player != null and player.air != null:
		player.air.on_crash(self, pos, spd, ground)
	_trail.emitting = false
	if hp <= 0.0 or _doomed:
		_die(pos + Vector3.UP * 0.5)
		return
	if ground:
		_enter(S.DOWN, 1.0)
		_vel = Vector3.ZERO
		_tumble_v = 0.0
		_crashed = true
	else:
		_vel = _vel.bounce(normal) * 0.28
		_dur = minf(_dur, _t + 0.5)


# ---------- 投技 ----------

## 主角的擒拿抓过来了（air_melee.gd 的 _tick_throw 调）。抓住了返回 true。
## 护体挡不住（就是用来对付护体的）；自己正在出手时抓不住（拳脚克投技）；刚被摔过、无敌中、已经被打飞 / 倒地的也抓不住；
## 悬着没防备时按水平有小概率闪开半步
func grab_by(_p: Node3D) -> bool:
	if ally or state == S.DEAD or state == S.CLASH or state == S.BRAWL or state == S.GRAB or state == S.GRABBED or is_launched() \
			or state == S.DOWN or _iframe > 0.0 or _ungrab > 0.0:
		return false
	if state == S.WINDUP or state == S.STRIKE:
		return false
	if ai_enabled and not no_react and (state == S.IDLE or state == S.CHASE) and randf() < 0.3 * skill:
		_vel = -(Basis(Vector3.UP, _facing) * Vector3.FORWARD) * 9.0
		return false
	_dashing = false
	_string = 0
	_chase_at = -1.0
	_enter(S.GRABBED, 9.0)
	_vel = Vector3.ZERO
	_flash = 0.6
	rig.play("f_hurt")
	return true


## 2026-11-30 化龙三期 §五（工作者 G）：被主角驭龙的神龙降世叼在嘴里（擂台陪练顶替真人：kit_dragon 当它是「敌方玩家」）——
## 进 GRABBED（别的攻击打不进来、不动），位置每帧由 kit_dragon 用 grab_hold 摆；on = false 放开（砸地前 / 被打断）→ 一小段硬直
var _dragon_held := false


func dragon_hold(on: bool) -> bool:
	if on:
		if ally or state == S.DEAD:
			return false
		_dragon_held = true
		_dashing = false
		_string = 0
		_chase_at = -1.0
		_enter(S.GRABBED, 9.0)
		_vel = Vector3.ZERO
		_flash = 0.6
		rig.play("f_hurt")
		return true
	if _dragon_held:
		_dragon_held = false
		if state == S.GRABBED:
			_enter(S.STUN, 0.3)
	return true


## 被擒住时由主角每帧摆位置
func grab_hold(pos: Vector3) -> void:
	if state == S.GRABBED:
		global_position = pos - Vector3(0.0, BODY_Y, 0.0)
		_face_player()


## 被甩出去：扣血、击飞（算这一套里的一次打飞），之后一段时间抓不住第二次
func grab_throw(v: Vector3, dmg: float) -> void:
	if state != S.GRABBED:
		return
	_ungrab = Moves.THROW_IMMUNE
	_combo_n += 1
	_combo_idle = 0.0
	_take(dmg, v.normalized(), true)
	_launch_n += 1
	_juggle_n = 0
	_launch(v)
	if hp <= 0.0:
		_doomed = true


## 主角抡到一半被打断：放开，落回一小段硬直
func grab_release() -> void:
	if state == S.GRABBED:
		_enter(S.STUN, 0.3)


## 擒拿（对手用）：主角一直举着护体时的另一个破法。起手和蓄力重击差不多慢，双臂张开、拳上紫光 ——
## 主角抢先一拳就能打断，瞬身 / 闪开也躲得掉；被擒住之后连点「攻」能挣开（air_melee.gd 的 _grab_tap）
func _begin_grab() -> void:
	_begin_windup(0.34, false)
	_grab = true
	_string = 1
	rig.play_keys([[0.2, Poses.get_pose("f_grab_m"), 2]])
	Vfx.glint(rig.hand_pos(), Color(0.8, 0.5, 1.0), 1.4)
	Sfx.play("swing_heavy", -8.0, 1.2)


## 擒拿的判定：够得着、主角没在出手 / 冲刺 / 无敌 → 擒住，抡一圈半甩出去；否则抓空，收招很长
func _resolve_grab(dist: float) -> void:
	_grab = false
	_string = 0
	if player == null or dist > STRIKE_R + 0.8 or not player.air.grabbed_by(self):
		_enter(S.RECOVER, 0.9)
		rig.play("f_idle")
		_cd = randf_range(1.2, 1.8)
		return
	_enter(S.GRAB, Moves.GRAB_HOLD)
	_grab_yaw = _facing
	_vel = Vector3.ZERO
	rig.play("f_hold")


## 主角挣开了：被震退，露出破绽
func grab_broken() -> void:
	if state == S.DEAD:
		return
	_enter(S.RECOVER, 0.9)
	_vel = -(Basis(Vector3.UP, _facing) * Vector3.FORWARD) * 8.0
	rig.play("f_idle")
	_cd = randf_range(1.2, 1.8)


# ---------- 拳劲对拼（高速互殴，规则见 air_moves.gd，主角那边是 air_melee.gd 的 _tick_brawl）----------

func brawl_begin() -> void:
	_enter(S.BRAWL, 99.0)
	_vel = Vector3.ZERO
	_string = 0
	_dashing = false
	_chase_at = -1.0
	_clash_phase = randf() * TAU


## 对拼中的站位由主角那边每帧摆（两个人贴在对打中心的两侧）
func brawl_place(pos: Vector3) -> void:
	if state == S.BRAWL:
		global_position = pos - Vector3(0.0, BODY_Y, 0.0)
		_face_player()


func brawl_punch(n: int) -> void:
	if state == S.BRAWL:
		rig.play(["f2", "f1", "f4", "f3"][n % 4], 1.6)


## 对拼的输出：技能强度（看水平）×（1 + 一阵一阵的发力）。主角那边是 境界 × (1 + 连点发力)
func brawl_output(t: float) -> float:
	var wave := 0.5 + 0.5 * sin(t * (3.0 + skill) + _clash_phase)
	return (0.85 + 0.45 * skill) * (1.0 + (0.3 + 0.7 * skill) * (0.5 + wave))


## 对拼结束：输了先落回硬直（紧接着吃主角那一记重手被打飞）；赢了收招
func brawl_end(player_won: bool) -> void:
	if state != S.BRAWL:
		return
	if player_won:
		_enter(S.STUN, 0.2)
	else:
		_enter(S.RECOVER, 0.5)
		rig.play("f_sm")
		_cd = randf_range(0.8, 1.4)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if skill < 0.0:
		# 第一帧才定：pro / roam 这些是生成它的人在 add_child 之后才填的
		skill = roam_skill if roam else (0.8 if pro else 0.35)
		_roll_burst_at()
	var cdt := Combat.cdt(dt)
	_t += cdt
	_cd -= cdt
	_shoot_cd -= cdt
	_volley_cd -= cdt
	_vanish_cd -= cdt
	_dash_cd -= cdt
	_read_cd -= cdt
	_iframe -= cdt
	if _chase_at >= 0.0:
		_chase_at -= cdt
		if _chase_at < 0.0:
			_chase_strike()
	_tick_bolts(dt)
	_upkeep_fight(cdt)
	if state == S.DEAD:
		if _t >= _dur:
			if raid:
				queue_free()
			else:
				_respawn()
		return
	var pc := player.center() if player != null else center() + Vector3.FORWARD
	var to := pc - center()
	var dist := to.length()
	var flat := Vector3(to.x, 0.0, to.z)
	var want_yaw := atan2(-flat.x, -flat.z) if flat.length_squared() > 0.01 else _facing
	# 主角陨落了就不打了（散开回原位）
	var in_air := player != null and not player.dead and (player.st == Player.St.AIR or (raid and player.st == Player.St.GROUND))
	var turn := 0.0
	var want_pitch := 0.0

	match state:
		S.VOLLEY:
			turn = 0.0
			_tick_volley(dt)
		S.CLASH:
			_aim_beam(1.0)
			# 开场：滑到安全距离 / 抬到够高
			_vel = Vector3.ZERO
			if _clash_mv > 0.0 and _clash_to != Vector3.INF:
				_vel = ((_clash_to - global_position) / maxf(_clash_mv, maxf(cdt, 0.001))).limit_length(70.0)
				_clash_mv -= cdt
			if player != null and player.air.in_clash():
				# 大量飞剑对轰：出剑密（被主角压着时稀、压着主角时更密；手机画质档减四成）
				# 出多少剑按自己的境界档位，水平低的少一些（入门陪练约八成，高手持平）
				var cpf := Realm.combat(tier_realm())
				_volley_acc += dt * float(cpf["clash_n"] if Vfx.lights else cpf["clash_lite"]) * (0.78 + 0.24 * skill) \
						* (1.0 - 0.4 * float(player.air.clash_adv()))
				while _volley_acc >= 1.0:
					_volley_acc -= 1.0
					_emit_sword(player.air.clash_point(), true)
			if player == null or not player.air.in_clash():
				_enter(S.RECOVER, 0.6)
				rig.play("f_idle")
		S.IDLE:
			if roam:
				want_yaw = _tick_roam(cdt, want_yaw)
				turn = 7.0
				if ai_enabled and hostile and in_air and dist < AGGRO and not player.dun_active 						and (not engage_ok.is_valid() or bool(engage_ok.call(self))):
					_prey = null
					home = global_position
					_enter(S.CHASE)
					rig.play("f_idle")
					_guard_roll = false
			else:
				var bob := home + Vector3(0.0, sin(Time.get_ticks_msec() * 0.0012 + home.x) * 0.5, 0.0)
				_vel = (bob - global_position).limit_length(1.0) * 4.0
				if global_position.distance_to(home) > 3.0:
					_vel = (home - global_position).normalized() * FLY_SPD
				if dist < 30.0:
					turn = 5.0
				if ai_enabled and in_air and dist < AGGRO and global_position.distance_to(home) < 4.0:
					_enter(S.CHASE)
					_guard_roll = false
		S.CHASE:
			turn = 8.0
			if roam:
				home = global_position
			if not in_air or dist > AGGRO * 1.4 or global_position.distance_to(home) > LEASH:
				_enter(S.IDLE)
			else:
				_tick_chase(to, dist, cdt)
		S.WINDUP:
			turn = 10.0
			_vel = _vel.move_toward(Vector3.ZERO, 40.0 * cdt)
			if not _cue and _dur - _t <= CUE_T:
				# 出手提示：拳头上一闪（重击是红的）—— 这一刻起按「御」/「闪」就是瞬身
				_cue = true
				var cue_col := Color(0.8, 0.5, 1.0) if _grab else (Color(1.0, 0.3, 0.22) if _charged else Color(1.0, 0.97, 0.9))
				Vfx.glint(rig.hand_pos(), cue_col, 2.0 if _charged or _grab else 1.2)
				if _charged:
					Sfx.play("perfect", -10.0, 0.6)
			if _t >= _dur:
				_start_strike(to, dist)
		S.STRIKE:
			turn = 4.0
			if not _hit_done and _t >= _hit_t:
				_hit_done = true
				_resolve_strike(dist)
			if _t >= _hit_t:
				_vel = _vel.move_toward(Vector3.ZERO, 120.0 * cdt)
			if _t >= _dur and state == S.STRIKE:
				_string -= 1
				if _string > 0 and dist < 7.0:
					var hv := false
					var chg := false
					if _blocked_n >= 2 and randf() < 0.3 + 0.5 * skill:
						hv = true          # 被挡了两下以上 = 他在龟缩：换蓄力重击破防
						chg = true
						_string = 1
					elif _string == 1 and randf() < 0.4 + 0.5 * skill:
						hv = true          # 收尾换重击把人打飞：上一下打实了就是连上的，没打实只能蓄力出
						chg = _last_res != 0
					_begin_windup(lerpf(0.18, 0.1, skill), hv, chg)
				else:
					# 一串打完：收招露出破绽（水平高的收得快）
					_enter(S.RECOVER, lerpf(0.95, 0.6, skill))
					rig.play("f_idle")
					_cd = randf_range(1.4, 2.2) * lerpf(1.15, 0.6, skill)
		S.RECOVER:
			_vel = _vel.move_toward(Vector3.ZERO, 30.0 * cdt)
			if _t >= _dur:
				_enter(S.CHASE if ai_enabled else S.IDLE)
				rig.play("f_idle")
		S.SHOOT:
			turn = 10.0
			_vel = _vel.move_toward(Vector3.ZERO, 30.0 * cdt)
			if _shots > 0 and _t >= 0.35 + 0.22 * float(3 - _shots):
				_shots -= 1
				_fire_bolt(pc)
			if _t >= _dur:
				_enter(S.CHASE)
				rig.play("f_idle")
		S.GUARD:
			turn = 2.0      # 护体中转身慢：被绕到侧后方来不及转过来（绕身击克护体）
			_vel = _vel.move_toward(Vector3.ZERO, 20.0 * cdt)
			_guard_rest = 0.0
			var leave := _t >= _dur
			if ai_enabled and player != null and not leave:
				var pa := player.air
				if pa.charging_at(self) and _read_cd <= 0.0:
					# 看见他在蓄力（护体挡不住）：水平高的会松开护体去抢攻 / 躲开
					_read_cd = lerpf(0.5, 0.2, skill)
					if randf() < 0.2 + 0.65 * skill:
						leave = true
						_cd = 0.0
				elif _t > 0.45 and not pa.busy():
					leave = true       # 他没在打：不白举着
					_cd = minf(_cd, 0.3)
			if leave:
				_enter(S.CHASE if ai_enabled else S.IDLE)
				rig.play("f_idle")
		S.STUN:
			_vel = _vel.move_toward(Vector3.ZERO, maxf(_vel.length() * 5.0, 6.0) * cdt)
			if _t >= _dur:
				_enter(S.CHASE if ai_enabled and in_air else S.IDLE)
				rig.play("f_idle")
				_cd = maxf(_cd, 0.5)
		S.GRABBED:
			# 被主角擒住：位置由他摆（grab_hold）；他那边没在抡了（被打断）就落回硬直。被神龙叼着（三期 §五）由 kit_dragon 放
			_vel = Vector3.ZERO
			want_pitch = -0.8
			if not _dragon_held and (player == null or player.air.state != player.air.A.THROW):
				_enter(S.STUN, 0.3)
			elif _dragon_held and _t > 6.0:
				dragon_hold(false)      # 保险：叼太久没下文就自己松开
		S.GRAB:
			# 擒住了主角：抡一圈半甩出去；这段时间主角连点「攻」能挣开
			_vel = Vector3.ZERO
			if player == null or player.air.state != player.air.A.GRABBED:
				_enter(S.RECOVER, 0.8)
				rig.play("f_idle")
			else:
				_facing = _grab_yaw - TAU * 1.5 * clampf(_t / Moves.GRAB_HOLD, 0.0, 1.0)
				var hd := Basis(Vector3.UP, _facing) * Vector3.FORWARD
				player.air.grab_hold(center() + hd * 1.5 + Vector3.UP * 0.1)
				if _t >= _dur:
					var gy := float(floor_fn.call(global_position.x, global_position.z)) if floor_fn.is_valid() else 0.0
					var td := (hd * 0.4 + Vector3.DOWN).normalized() if global_position.y - gy > 4.0 else (hd + Vector3.UP * 0.2).normalized()
					player.air.thrown(self, td, 40.0, 16.0 * dmg_mul)
					Vfx.shockwave(center() + hd, td, qi, 1.8)
					Sfx.play("swing_heavy", -3.0, 0.8)
					_enter(S.RECOVER, 0.6)
					rig.play("f_sm")
					_cd = randf_range(1.0, 1.6)
		S.BRAWL:
			# 拳劲对拼：站位、出拳都由主角那边带着（brawl_place / brawl_punch）；他那边没在对拼了就收手
			_vel = Vector3.ZERO
			if player == null or not player.air.in_brawl():
				_enter(S.RECOVER, 0.4)
				rig.play("f_idle")
		S.CRUSH:
			_vel = _vel.move_toward(Vector3.ZERO, maxf(_vel.length() * 4.0, 5.0) * cdt)
			if _t >= _dur:
				guard_hp = maxf(guard_hp, guard_max * 0.5)
				_enter(S.CHASE if ai_enabled and in_air else S.IDLE)
				rig.play("f_idle")
				_cd = maxf(_cd, 0.4)
		S.JUGGLE:
			# 被按在半空：几乎不动，慢慢往下沉；硬直一过就受身（木人没人接就自己飘起来）
			_vel = _vel.move_toward(Vector3(0.0, -2.5, 0.0), 16.0 * cdt)
			if _t >= _dur:
				if _doomed:
					_die(center())
					return
				if ai_enabled:
					_tech()
				else:
					_enter(S.RISE, 0.4)
					rig.play("f_idle")
		S.BLOWN:
			_tick_blown(cdt)
		S.DOWN:
			want_pitch = -1.45
			if _t >= _dur:
				_enter(S.RISE, 0.55)
				_iframe = 0.7      # 起身无敌：不会被压着起身接着连
				_face_player()
				_fast_open = true
				rig.play("f_idle")
				Vfx.takeoff_burst(global_position, QI, 0.5)
		S.RISE:
			var up_to := maxf(home.y, global_position.y + 4.0) if global_position.y < 3.0 else global_position.y
			_vel = Vector3(0.0, clampf((up_to - global_position.y) * 4.0, 0.0, 14.0), 0.0)
			if _t >= _dur:
				_enter(S.CHASE if ai_enabled and in_air else S.IDLE)
				_cd = 0.8

	if not Combat.frozen():
		global_position += _vel * cdt * (Combat.SUP_MOVE if Combat.sup_left(self) > 0.0 else 1.0)      # 2026-12-01 神识压制（佛掌 R）：走得慢
	var fy := float(floor_fn.call(global_position.x, global_position.z)) if floor_fn.is_valid() else 0.0
	if global_position.y < fy and state != S.BLOWN:
		global_position.y = fy
	if turn > 0.0:
		_facing = lerp_angle(_facing, want_yaw, 1.0 - exp(-turn * cdt))
	visual.rotation.y = _facing

	# 整身姿态：招式里的俯仰 / 自转 + 击飞翻滚 + 倒地平躺
	if state == S.BLOWN:
		_tumble += _tumble_v * cdt
		if _tumble_v == 0.0:
			want_pitch = -1.2
	elif state != S.DOWN:
		_tumble = lerp_angle(_tumble, 0.0, 1.0 - exp(-14.0 * cdt))
	_pitch = lerpf(_pitch, want_pitch, 1.0 - exp(-16.0 * cdt))
	var p := rig.cur
	spin.rotation = Vector3(-float(p["bp"]) + _pitch - _tumble, float(p["by"]), float(p["br"]))
	if state == S.DOWN:
		spin.position.y = lerpf(spin.position.y, 0.3, 1.0 - exp(-20.0 * cdt))
	else:
		spin.position.y = lerpf(spin.position.y, BODY_Y, 1.0 - exp(-10.0 * cdt))

	hero.stream_add = clampf(_vel.length() / 20.0, 0.0, 1.0)
	hero.animate(cdt, 0.0, 0.0, false, true)
	rig.update(cdt)
	rig.apply(cdt)
	_flash = maxf(_flash - dt * 7.0, 0.0)
	hero.set_flash(_flash)
	if _shake > 0.0:
		_shake -= minf(dt, Combat.MAX_DT)
		visual.position = Vector3(randf_range(-0.05, 0.05), 0.0, randf_range(-0.05, 0.05))
	else:
		visual.position = Vector3.ZERO
	SlimBar3D.set_k(_bar, hp / hp_max)
	var gr := guard_ratio()
	_gbar.visible = _bar.visible and (gr < 0.999 or state == S.GUARD)
	SlimBar3D.set_k(_gbar, gr)
	_trail.time_scale = Combat.time_scale()


## 游荡：有怪就飞过去打（招式用主角那套连段），没怪就在主角周围 / 自己附近换地方转。返回想朝向的角度。
func _tick_roam(cdt: float, yaw: float) -> float:
	if brain != null:
		return float(brain.call("tick", cdt, yaw))
	_roam_t -= cdt
	_prey_cd -= cdt
	_swing_cd -= cdt
	if _prey != null and not (is_instance_valid(_prey) and bool(_prey.call("is_alive"))):
		_prey = null
	if _prey == null and _prey_cd <= 0.0 and prey_fn.is_valid():
		_prey_cd = 1.2
		_prey = prey_fn.call(self)
	if _swung and _swing_cd <= 0.22:
		_swung = false
		rig.play("f_idle")
	if _prey != null:
		var pc: Vector3 = _prey.call("center")
		var to := pc - center()
		var d := to.length() - float(_prey.call("hit_radius"))
		yaw = atan2(-to.x, -to.z)
		if d > 2.3:
			_vel = _vel.move_toward(to.normalized() * minf(FLY_SPD, (d - 1.6) * 4.0 + 3.0), 50.0 * cdt)
		else:
			_vel = _vel.move_toward(Vector3.ZERO, 50.0 * cdt)
			if _swing_cd <= 0.0:
				_swing_cd = 0.5
				_swung = true
				rig.play(["f1", "f2", "f3", "f4"][_ci % 4])
				_ci += 1
				var dir := to.normalized()
				var near := player != null and player.global_position.distance_to(global_position) < 70.0
				if near:
					Vfx.hit(pc, dir, qi, 0.7)
					Sfx.play("swing", -14.0, 1.1)
				_prey.call("sim_damage", prey_dmg, dir, self)
		return yaw
	var p := global_position
	if ally and player != null:
		# 队友没怪可打：回到主角身侧（左右错开、略靠前，不挡镜头），主角飞多快它跟多快
		var side := (-1.0 if ally_slot % 2 == 0 else 1.0) * (3.6 + 1.4 * float(ally_slot / 2))
		var slot := player.global_position + Basis(Vector3.UP, player.cam.yaw) * Vector3(side, 0.0, -1.2 - 1.3 * float(ally_slot / 2))
		var fy0 := float(floor_fn.call(slot.x, slot.z)) if floor_fn.is_valid() else 0.0
		slot.y = maxf(fy0 + 1.4, player.global_position.y + 0.3)
		var ta := slot - p
		var da := ta.length()
		var top := maxf(FLY_SPD, player.velocity.length() * 1.2)
		_vel = _vel.move_toward(ta.normalized() * minf(da * 3.0, top) if da > 0.4 else Vector3.ZERO, 70.0 * cdt)
		return atan2(-ta.x, -ta.z) if da > 2.0 else player.cam.yaw
	var to2 := _roam_to - p
	if _roam_t <= 0.0 or to2.length() < 2.0:
		_roam_t = randf_range(4.0, 9.0)
		var a := randf() * TAU
		var c := p
		var rr := randf_range(25.0, 60.0)
		if player != null and randf() < roam_near:
			c = player.global_position
			rr = randf_range(18.0, 50.0) * roam_far
		_roam_to = c + Vector3(cos(a), 0.0, sin(a)) * rr
		var fy := float(floor_fn.call(_roam_to.x, _roam_to.z)) if floor_fn.is_valid() else 0.0
		_roam_to.y = fy + 1.4
		to2 = _roam_to - p
	_vel = _vel.move_toward(to2.normalized() * 7.5, 20.0 * cdt)
	if Vector2(to2.x, to2.z).length() > 1.0:
		yaw = atan2(-to2.x, -to2.z)
	return yaw


## 攻防资源每帧的回复、连段计数的清零、对主角动向的累计
func _upkeep_fight(cdt: float) -> void:
	if state != S.CLASH:
		mp = minf(mp + MP_REGEN * cdt, MP_MAX)     # 对波相持中不回灵力（那边在持续消耗）
	_since_hit += cdt
	_ungrab -= cdt
	if regen > 0.0 and _since_hit > 5.0 and state != S.DEAD and hp < hp_max:
		hp = minf(hp + hp_max * regen * cdt, hp_max)
	burst = minf(burst + cdt / burst_regen, burst_max)
	_guard_rest += cdt
	if state != S.GUARD and state != S.CRUSH and _guard_rest >= Moves.GUARD_REST:
		guard_hp = minf(guard_hp + Moves.GUARD_REGEN * cdt, guard_max)
	if state == S.STUN or state == S.BLOWN or state == S.JUGGLE or state == S.DOWN or state == S.CRUSH:
		_combo_idle = 0.0
	else:
		_combo_idle += cdt
		if _combo_idle > 0.6 and _combo_n > 0:
			_combo_n = 0      # 这一套打完了：下一套重新计
			_launch_n = 0
			_juggle_n = 0
	if _vanish_war > 0:
		_vanish_war_t -= cdt
		if _vanish_war_t <= 0.0:
			_vanish_war = 0
	if player != null and player.air != null:
		_p_guard_t = _p_guard_t + cdt if player.air.guarding() else 0.0
		if _pursue_n > 0 and not player.air.is_blown():
			_pursue_n = 0
	if _dashing and state != S.CHASE:
		_dashing = false
	if state != S.BLOWN:
		_trail.emitting = _dashing
	# 主角陨落了：手上这一串立刻收住（不对着空处接着打），回去悬着
	if player != null and player.dead and (state == S.WINDUP or state == S.STRIKE or state == S.RECOVER or state == S.SHOOT
			or state == S.GUARD or state == S.VOLLEY or state == S.CHASE):
		_string = 0
		_chase_at = -1.0
		_vel = Vector3.ZERO
		_enter(S.IDLE)
		rig.play("f_idle")


## 对峙：看主角在干什么来选应对，再决定走位和出手。每种应对都掷骰子（概率随 skill 涨），判断过一次有反应冷却，
## 所以不是「读指令必中」—— 总有打得进去的时候。
func _tick_chase(to: Vector3, dist: float, cdt: float) -> void:
	var pa := player.air
	var duel := player.st == Player.St.AIR
	# —— 主角正冲过来（追身突进 / 御风突进 / 重击冲刺）：一次冲刺只判断一回 ——
	var rushing: bool = duel and pa.rushing_at(self)
	if rushing and not _guard_roll:
		_guard_roll = true
		var r := randf()
		var g := 0.25 + 0.4 * skill
		if r < g:
			_dashing = false
			_enter(S.GUARD, randf_range(0.8, 1.2))
			rig.play("f_guard")
			return
		if r < g + 0.1 + 0.25 * skill and dist > 9.0 and dist < 17.0:
			# 迎击：他从十来米外冲过来，这时出手正好赶在他到位的那一刻打到（再近就来不及了，只能守）
			_dashing = false
			_string = 2
			_ci = 0
			_blocked_n = 0
			_begin_windup(0.14, false)
			return
		# 其余：没反应过来（或者等他打到跟前再瞬身，见 air_hit 里的 _try_vanish）
	elif not rushing:
		_guard_roll = false
	# —— 主角在蓄力（重击护体挡不住）：抢攻打断，或者横着拉开；水平低的会傻傻地硬挡 ——
	if duel and _read_cd <= 0.0 and dist < 16.0 and pa.charging_at(self):
		_read_cd = lerpf(0.6, 0.25, skill)
		var r2 := randf()
		if r2 < 0.25 + 0.5 * skill and dist < 6.5:
			_string = 2
			_ci = 0
			_blocked_n = 0
			_begin_windup(0.12, false)
			return
		if r2 > 0.55 + 0.4 * skill:
			_enter(S.GUARD, 1.0)
			rig.play("f_guard")
			return
		_cd = maxf(_cd, 0.5)
	# —— 主角露着破绽（被破防 / 聚气 / 打空了在收招）：压上去 ——
	if duel and _read_cd <= 0.0 and pa.is_open():
		_read_cd = 0.6
		if randf() < 0.3 + 0.6 * skill:
			_cd = minf(_cd, 0.1)
	# —— 远处：飞剑连发（真人式）/ 剑气 ——
	# 2026-11-25：主角这位英雄没有飞剑（接不了对波）时，陪练也不朝他万剑连发 —— 两边都是拳脚 / 兵器见真章
	if pro and volley_init and dist > 10.0 and dist < 45.0 and _volley_cd <= 0.0 and (player.hero_id == "" or bool(player.hero_def.get("volley", true))):
		_dashing = false
		_start_volley(0.5)
		return
	if dist > 11.0 and dist < 34.0 and _shoot_cd <= 0.0 and not _dashing:
		_shoot_cd = randf_range(5.0, 8.0)
		_shots = 3
		_enter(S.SHOOT, 1.25)
		rig.play("f_point", 0.4)
		Vfx.cast_charge(center() + Vector3.UP * 0.4, QI, 0.3)
		return
	# —— 走位 ——
	var dir := to.normalized()
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	_orbit_t -= cdt
	if _orbit_t <= 0.0:
		_orbit_t = randf_range(1.2, 3.0)
		if randf() < 0.6:
			_orbit = -_orbit
	if not _dashing and dist > 13.0 and _dash_cd <= 0.0 and mp >= DASH_MP:
		# 御风突进：离远了就高速贴上来（耗它的灵力，有冷却）
		_dashing = true
		_ghost_t = 0.0
		mp -= DASH_MP
		_dash_cd = randf_range(3.0, 6.0) * lerpf(1.4, 0.8, skill)
		_trail.clear()
		Vfx.dash_start(center(), dir, qi, 0.7)
		Sfx.play("dodge", -9.0, 0.85)
	if _dashing:
		_vel = _vel.move_toward((dir + side * 0.18 * _orbit).normalized() * DASH_SPD, 160.0 * cdt)
		_ghost_t -= cdt
		if _ghost_t <= 0.0:
			_ghost_t = 0.06
			Vfx.body_ghost(visual, Color.WHITE.lerp(qi, 0.6), 0.35, 0.2)
		if dist < 3.6:
			_dashing = false
			_cd = minf(_cd, 0.05)      # 冲到身前立刻出手（带着冲势，起手快）
			_fast_open = true
	elif dist > 2.3:
		if _cd > 0.3 and dist < 9.0:
			# 还没轮到出手：绕着他转，保持四五米（不是贴脸站桩）
			var orbit := side * _orbit * 6.0 + dir * clampf((dist - 4.6) * 1.6, -6.0, 7.0)
			_vel = _vel.move_toward(orbit, 40.0 * cdt)
		else:
			# 贴上去：和主角拉平高度，绕着一点切进来
			var want := (dir + side * 0.25 * sin(Time.get_ticks_msec() * 0.0015)).normalized() * FLY_SPD
			_vel = _vel.move_toward(want * clampf((dist - 1.8) / 3.0, 0.25, 1.0), 40.0 * cdt)
	else:
		_vel = _vel.move_toward(Vector3.ZERO, 50.0 * cdt)
	# —— 出手 ——
	if dist < 3.2 and _cd <= 0.0:
		# 主角正朝自己出招：这时候起手多半被先打到 —— 多数时候先守着（等反应护体 / 瞬身），少数时候硬抢
		# （刚受身 / 起身还在无敌里的不算：那是它反扑的时机）
		if duel and _iframe < 0.25 and pa.attacking(self) and randf() < 0.45 + 0.45 * skill:
			_cd = 0.25
			return
		_ci = 0
		_blocked_n = 0
		_last_res = -1
		var hv := false
		if duel and _p_guard_t > 0.6 and randf() < 0.3 + 0.55 * skill:
			if randf() < 0.45:
				_begin_grab()      # 他一直举着护体：擒拿（另一半时候是蓄力重击）
				_fast_open = false
				return
			hv = true          # 他一直举着护体：直接蓄力重击破防
			_string = 1
		else:
			_string = randi_range(2, 3) + int(round(2.0 * skill))    # 魔修两三下，真人陪练四五下
		_begin_windup(0.16 if _fast_open else lerpf(0.42, 0.34, skill), hv)
		_fast_open = false


## heavy = 重击（把人打飞）。charged = 蓄力出的：多蓄 0.3 秒、拳上红光、护体挡不住（破防）——
## 用来对付护体，起手慢，会被轻击打断 / 瞬身躲开；不蓄力的重击只出现在连段里上一下打实之后，是连上的收尾
func _begin_windup(dur: float, heavy: bool, charged := true) -> void:
	_grab = false
	_heavy = heavy
	_charged = heavy and charged
	_cue = false
	_dashing = false
	if Combat.sup_left(self) > 0.0:
		dur *= Combat.SUP_WIND      # 2026-12-01 神识压制：出手前摇变长
	_enter(S.WINDUP, dur + (0.3 if _charged else 0.0))
	var w := "f_chg" if heavy else ("f2_w" if _alt else "f1_w")
	rig.play_keys([[minf(dur, 0.16), Poses.get_pose(w), 2]])
	# 出手前的一点寒光：蓄力重击是红的（挡不住，只能闪 / 抢先打断）
	Vfx.glint(rig.hand_pos() if not _alt or heavy else rig.left_hand_pos(), Color(1.0, 0.25, 0.2) if _charged else Color(1.0, 0.9, 0.8),
			1.3 if _charged else 0.8)
	if _charged:
		Sfx.play("swing_heavy", -8.0, 0.7)


func _start_strike(to: Vector3, dist: float) -> void:
	_enter(S.STRIKE, 0.34)
	_hit_done = false
	_hit_t = 0.085
	_alt = not _alt
	if _grab:
		_hit_t = 0.1       # 擒拿：探手去抓（姿势在起手时已经摆好）
	elif _heavy:
		rig.play("f_sm")
	else:
		# 连段：冲拳 → 摆拳 → 蹬踢 → 回旋踢，用的就是主角那套招（招式表 air_moves.gd）
		var mv: Dictionary = Moves.MOVES[Moves.CHAIN[_ci % 4]]
		_hit_t = float(mv["hit"])
		_dur = _hit_t + lerpf(0.2, 0.12, skill)    # 水平高的出手衔接紧：一串打实了中间插不进拳
		_ci += 1
		rig.play(str(mv["seq"]))
	# 踏空一步贴到身前
	var go := clampf(dist - 1.5, 0.0, 6.0 if _heavy else 4.0)
	_vel = to.normalized() * (go / 0.085)
	Sfx.play("swing_heavy" if _heavy else "swing", -7.0, 0.9)


func _resolve_strike(dist: float) -> void:
	_last_res = -1
	if _grab:
		_resolve_grab(dist)
		return
	if player == null or dist > STRIKE_R + 0.8:
		return
	# 2026-11-24 REG（F_combat 请求 c）：新图里隔着楼墙 / 楼板够得着也打不着，同主角的 air_melee._seen（非新图恒为 true，老规矩不变）
	if not player.air._seen(center(), player.center()):
		return
	var dir := player.center() - center()
	dir = dir.normalized() if dir.length_squared() > 1e-4 else Basis(Vector3.UP, _facing) * Vector3.FORWARD
	var kd := dir
	if _strike_dir != Vector3.ZERO:
		kd = _strike_dir
		_strike_dir = Vector3.ZERO
	elif _heavy and skill > 0.6:
		# 重击收尾：前 / 上 两种去向
		kd = (dir + Vector3.UP * (0.9 if randf() < 0.45 else 0.15)).normalized()
	# 重击（红光）= 蓄力重击：护体挡不住（brk），只能瞬身 / 闪开 / 抢先一拳打断
	var res: int = _hit_player({"dmg": 15.0 if _heavy else (5.0 if pro else 7.0), "heavy": _heavy, "brk": _charged,
			"kb": 26.0 if _heavy else 6.0, "dir": kd, "contact": center() + dir * 0.9})
	_last_res = res
	if res == 1:
		_vel = -dir * 3.0
		_blocked_n += 1
	elif res == 0 and _heavy:
		Vfx.shockwave(center() + dir * 0.9, kd, qi, 1.6)
		# 把人打飞了：瞬身追上去往下砸（耗灵力；一轮最多追一两次）
		if player.air.is_blown() and kd.y > -0.5 and mp >= PURSUE_MP and _pursue_n < (2 if skill > 0.6 else 1) \
				and randf() < 0.3 + 0.55 * skill:
			_chase_at = 0.3


## 瞬身追击：出现在被击飞的主角上方，一记下砸把人砸向地面
func _chase_strike() -> void:
	if player == null or state == S.DEAD or is_launched() or state == S.STUN or state == S.CRUSH or not player.air.is_blown():
		return
	if has_meta("inh_pvp_cap"):
		_dash_cd = minf(_dash_cd, 0.0)      # 2026-12-11 擂台的陪练：不瞬移，自己御风突进追上来
		return
	var pc := player.center()
	# 落点过合法性检查：头顶不行就换到侧上方，都不行这次就不追
	var spot: Vector3 = player.air.safe_spot(pc, pc + Vector3(0.0, 1.7 - 1.05, 0.0) + player.velocity * 0.08)
	if spot == Vector3.INF:
		return
	mp -= PURSUE_MP
	_pursue_n += 1
	Vfx.vanish(center(), qi)
	var old := center()
	global_position = spot
	Vfx.warp_line(old, center(), qi)
	Sfx.play("warp", -4.0, 0.9)
	_heavy = true
	_charged = false
	_string = 1
	_enter(S.STRIKE, 0.5)
	_hit_done = false
	_hit_t = 0.12
	_strike_dir = Vector3(0.0, -1.0, 0.0)
	var flat := pc - old
	flat.y = 0.0
	if flat.length_squared() > 0.01:
		_strike_dir = (flat.normalized() * 0.25 + Vector3.DOWN).normalized()
	rig.play("f_dn")
	_vel = Vector3.ZERO
	Sfx.play("swing_heavy", -5.0, 0.8)


func _fire_bolt(pc: Vector3) -> void:
	var from := center() + Basis(Vector3.UP, _facing) * Vector3(0.3, 0.35, -0.7)
	var lead := pc + (player.velocity * 0.25 if player != null else Vector3.ZERO)
	var d := (lead - from).normalized()
	var mi := Vfx.persistent_sprite(QI, 2)
	_bolts.append([mi, from, d * BOLT_SPD, 2.2, false, 0.0])      # [面片, 位置, 速度, 寿命, 被抽回来了, 抽回来打中的伤害]
	Vfx.cast_flash(from, QI, 0.7)
	Sfx.play("swing", -8.0, 1.5)
	rig.play("f_point")


## 飞向 c 的气弹里，最快的一发还有多久打到（没有 = INF）。主角那边「弹」的提示用
func bolt_eta(c: Vector3) -> float:
	var best := INF
	for b: Array in _bolts:
		best = minf(best, _bolt_eta(b, c))
	return best


func _bolt_eta(b: Array, c: Vector3) -> float:
	if bool(b[4]):
		return INF        # 已经被抽回来的
	var v: Vector3 = b[2]
	var sp := v.length()
	if sp < 0.01:
		return INF
	var to := c - (b[1] as Vector3)
	var along := to.dot(v) / sp
	if along <= 0.0 or (to - v / sp * along).length() > 1.6:
		return INF        # 已经飞过去了 / 打不着
	return along / sp


## 主角把快打到身上的气弹抽回来（air_melee.gd 的 _try_swat 调）：win 秒内会打到 c 的那几发掉头飞回自己，换成主角的颜色，
## 打中自己时按 dmg 结算。返回抽回了几发
func swat_bolts(c: Vector3, win: float, dmg: float, col: Color) -> int:
	var n := 0
	for b: Array in _bolts:
		if _bolt_eta(b, c) > win:
			continue
		var pos: Vector3 = b[1]
		b[2] = (center() - pos).normalized() * BOLT_SPD * Moves.SWAT_BACK
		b[3] = 1.8
		b[4] = true
		b[5] = dmg
		((b[0] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("color", col)
		n += 1
	return n


func _tick_bolts(dt: float) -> void:
	var i := _bolts.size() - 1
	while i >= 0:
		var b: Array = _bolts[i]
		var mi := b[0] as MeshInstance3D
		var pos: Vector3 = b[1]
		var v: Vector3 = b[2]
		var life: float = float(b[3]) - dt
		if bool(b[4]):
			# 被抽回来的：一路追着自己飞，打中了照常结算（挡得住、闪得开）
			var back := center() - pos
			if state != S.DEAD and back.length_squared() > 0.01:
				v = back.normalized() * v.length()
				b[2] = v
		var np := pos + v * dt
		var done := life <= 0.0
		if not done and bool(b[4]):
			var sc := center()
			var scl := Geometry3D.get_closest_point_to_segment(sc, pos, np)
			if scl.distance_to(sc) < 1.0 and state != S.DEAD:
				air_hit(player, {"dmg": float(b[5]), "dir": v.normalized(), "kb": 5.0, "stun": 0.5, "launch": "", "heavy": false,
						"ranged": true, "contact": scl})
				Vfx.hit(scl, v.normalized(), QI.lerp(Color.WHITE, 0.4), 1.0)
				# 2026-11-21：被抽回来的气弹砸回放它的人身上，炸得比普通命中重一截
				var rc: Color = (mi.material_override as ShaderMaterial).get_shader_parameter("color")
				Vfx.impact(scl, v.normalized(), rc, 1)
				Vfx.shockwave(scl, v.normalized(), rc, 1.2)
				done = true
		elif not done and player != null and player.st == Player.St.AIR:
			var c := player.center()
			var cl := Geometry3D.get_closest_point_to_segment(c, pos, np)
			if cl.distance_to(c) < 0.9:
				var res: int = _hit_player({"dmg": 6.0, "heavy": false, "kb": 4.0,
						"dir": v.normalized(), "contact": cl, "ranged": true})
				if res != -1:
					Vfx.hit(cl, v.normalized(), QI, 0.8)
					done = true
		if done:
			mi.queue_free()
			_bolts.remove_at(i)
		else:
			b[1] = np
			b[3] = life
			var back_k := bool(b[4])
			# 被抽回来的：尾光拉长加粗、一路掉火星（看得出是被打回去的）
			Vfx.place_streak(mi, np, v.normalized(), 2.8 if back_k else 1.6, 0.3 if back_k else 0.22)
			if back_k and not Vfx.lite and randf() < dt * 18.0:
				Vfx.line_sparks(np, -v.normalized(), (mi.material_override as ShaderMaterial).get_shader_parameter("color"), 2, 6.0, 30.0, 0.2)
		i -= 1


func _tick_blown(cdt: float) -> void:
	if cdt <= 0.0:
		return
	if ai_enabled and not _doomed and _t >= _tech_t:
		_tech()        # 受身：飞出去一段后稳住身形（主角的追击得赶在这之前）
		return
	_vel -= _vel * BLOWN_DRAG * cdt
	_vel.y -= BLOWN_G * cdt
	# 沿这一帧的位移打射线：撞到场景就砸上去
	var from := center()
	var step := _vel * cdt
	var q := PhysicsRayQueryParameters3D.create(from, from + step + step.normalized() * 0.5, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_crash((hit["position"] as Vector3) - Vector3(0.0, BODY_Y * 0.3, 0.0), hit["normal"] as Vector3)
		return
	var fy := float(floor_fn.call(global_position.x, global_position.z)) if floor_fn.is_valid() else 0.0
	if global_position.y + step.y <= fy:
		_crash(Vector3(global_position.x, fy, global_position.z), Vector3.UP)
		return
	if _t >= _dur or _vel.length() < 7.0:
		_trail.emitting = false
		if _doomed:
			_die(center())
			return
		_enter(S.RISE, 0.35)
		_vel *= 0.3
		rig.play("f_idle")
