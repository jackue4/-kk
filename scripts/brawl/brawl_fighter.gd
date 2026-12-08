extends "res://scripts/remote_player.gd"
## 万仙乱斗（2026-12-03）：场上的一位 AI 修士。
## 用户：「场景中有 30-40 个真人级别的 ai，所有 ai 都有不同的传承技能，等级段位也不同，有在空战作战的，有在地上作战的……
##       ai 之间相互斗法，快速移动，飞遁，模拟一下未来上个真人在大世界中斗法的场景」
## 做法：外形 / 姿势 / 传承外形（状态位里的名录下标）/ 觉醒描边全部走联机木偶（remote_player.gd）——每帧由这里的「大脑」
## 算出他那边会发来的状态包喂给 push_state；出招 = 回放录好的真实片段（_tasks/brawl/brawl_rec.gd 录的 brawl_clips.res：
## 那一招在真人机器上发出去的位置 / 姿势 / 状态位 / 英雄技能画面号），所以看到的和以后真人联机斗法一模一样。
## 伤害按片段里录到的命中（招式单位）结算：打 AI = 单位 × PTS_PER_UNIT（百分制血条），打主角 = 走主角自己的受击（护体 / 瞬身都照常）。
## 远近分档（brawl_director.lod_every）：远处的隔几帧才摆一次骨骼 / 姿势，名牌 / 血条只在近处显示，特效有预算（director.fx_ok）。

## 2026-12-03 第二轮（用户：「所有角色的技能也要用起来，近身格斗攻击，蓄力飞剑光刃，英雄技能，这些都要触发，ai之间要模拟真实格斗时会触发的逻辑，
##   现在好像都是在丢传承技能，没有真实的对战感」）：
##   · 每人一位英雄（镇岳 / 苍鸿 / 霜华），平时打的是英雄本身：拳脚连段（短 / 中 / 满 / 远处冲过去接）、蓄力三式（苍鸿是光刀）、飞剑连发、四技能、觉醒、终结
##   · 传承是吃下去才有的（同真人规则：15 秒，冷却好了再吃），吃了才换传承四招 + 外形
##   · 真实格斗的那几样：挨拳脚会被打断（硬直里不能出手）、护体挡下后反击、横闪 / 瞬身到背后、被打飞后对手瞬身追击、
##     两人同时出手拼招（近身拳剑相交 / 远处飞剑对波，分出胜负输的被轰飞）、命中顿帧
##   · 回放片段里录到的飞剑 / 光刀（spell_projectile 的 net_sink 那一路）和战斗事件（命中火星、挑飞、砸地、格挡……）也画
const HeroFxS := preload("res://scripts/hero_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const ClashFx := preload("res://scripts/clash_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")

enum M { ENTER, SEEK, CHASE, DUEL, STEP, CAST, HURT, BLOWN, GUARD, DEAD, GONE, CLASH }

const FRUIT_SECS := 15.0        # 吃一次传承管多久（同真人：fruit_layer 的 15 秒）
const MELEE_ACTS := ["m1a", "m1b", "m1c", "m1r", "am1", "hv_fwd", "hv_up", "hv_down", "ahv"]
const SHOT_ACTS := ["shot", "ashot"]

const PTS_PER_UNIT := 14.0      # AI 打 AI：一个招式单位掉多少（百分制血条）。片段库平均一招 ~1 单位（_tasks/brawl/clip_stats.gd）：
                                # 7.5 要挨十几招才倒，12 秒里一个都没倒（乱斗看着不分胜负）；14 ≈ 六七招一个，十几秒就有人被斩落
const PLAYER_PTS := 2.6         # AI 打主角：一个单位掉主角多少点气血（主角是百分制）
const DUN_SPEED := 62.0         # 飞遁（远距离赶路）
const RUN_AIR := 24.0
const RUN_GROUND := 15.0
const AW_SECS := 13.0

var director: Node
var bid := 0
var team := 0
var team_col := Color.WHITE
var sect := ""
var inh := ""
var inh_code := 0
var inh_name := ""
var flyer := true
var skin_key := ""
var mode := M.ENTER
var foe: Node3D = null
var pref: Node3D = null          # 单挑的对手（散修一对一：活着、不太远就一直找他）
var hunter := false              # 猎妖的：附近没人可打 / 本来就去打野兽
var awake_t := 0.0
var meter := 0.0
var kills := 0
var xp := 0.0
var lod := 0
var cam_d := 0.0

var sp := Vector3.ZERO           # 大脑里的位置（脚底）
var sv := Vector3.ZERO
var syaw := 0.0
var _pose := "f_idle"
var _pn := 0
var _st := 2
var _fl := 0
var _mt := 0.0                   # 这个状态里待了多久
var _think := 0.0
var _cd := {}                    # 招式名 → 还要冷却多久
var _alt := 12.0
var _orbit := 1.0
var _orbit_r := 9.0
var _orbit_a := 0.0
var _enter_from := Vector3.ZERO
var _enter_to := Vector3.ZERO
var _clip: Dictionary = {}
var _ct := 0.0
var _co := Vector3.ZERO
var _cb := Basis.IDENTITY
var _cyaw := 0.0
var _fi := 0
var _pi := 0
var _hi := 0
var _cfoe: Node3D = null
var _step_to := Vector3.ZERO
var _step_yaw := 0.0
var _step_t := 0.0
var _next_clip: Dictionary = {}
var _kv := Vector3.ZERO
var _spin := 0.0
var _respawn := 0.0
var _acc := 0.0
var _body_acc := 0.0
var _nan_said := false
var _streak: MeshInstance3D
var _sk_w := 0.0
var _last_hit_by: Node3D = null
var _guard_t := 0.0
var _dodge_cd := 0.0
var _tag_on := true
var _bar_on := true
# ---- 第二轮：英雄 / 传承 / 真实格斗 ----
var fruit_t := 0.0               # 传承还剩几秒（> 0 才有传承外形、才放传承的招）
var fruit_cd := 0.0              # 多久之后能再吃
var _aw_fruit := false           # 这一次觉醒是传承的（传承觉醒的招 / 终结）还是英雄的
var _pmap: Dictionary = {}       # 英雄的姿势映射（持剑的英雄：待机 / 护体 / 蓄力换成拿着剑的那套）
var _blade := false              # 持剑（挥砍带剑弧）
var _ri := 0                     # 片段里的飞剑 / 事件回放到第几条
var _ei := 0
var _clip_hero := false
var _hs := 0.0                   # 命中顿帧
var _pursue: Node3D = null       # 刚把谁打飞了：收招后瞬身追上去
var _pursue_t := 0.0
var _counter: Node3D = null      # 护体挡下了谁：护体一收就反击
var _cl_foe: Node3D = null       # 拼招 / 对波的对手
var _cl_kind := 0                # 0 近身拳剑相交 · 1 飞剑对波
var _cl_lead := false            # 两人里由谁结算（画光核、定胜负）
var _cl_u := 0.5
var _cl_dur := 1.0
var _cl_fx := 0.0
var _cl_ring := 0.0
var _cl_sw := 0.0
var _cl_pose := 0.0
var _cl_pi := 0
var _cl_n := 0
var _cl_poses: Array = []
var _cfx: Node3D = null
var fx_d := 0.0                  # 2026-12-03 第三轮：特效 / 细节的远近判断用的距离 = 真实距离 ÷ 画质倍数（电脑上 3.5 倍远都照放；名牌 / 血条 / 声音还按 cam_d）


func _ready() -> void:
	add_to_group("remote_players")      # 传承的 remote_fx 按这个组找出手的人 / 被打的人（挂画面）
	add_to_group("air_foes")             # 主角的拳脚 / 技能 / 飞剑都按这几个组找目标
	add_to_group("swordsmen")
	add_to_group("brawl_fighters")
	visual = Node3D.new()
	add_child(visual)
	hero = VoxelHero.new({}, true, false, realm_idx, skin_key)
	visual.add_child(hero)
	# 方块身自己的 _process（披风布料：每帧真算 + 重建网格，GDScript）由 _show 按远近分档调：
	# 场上 36 个各自每帧算要 ~15 ms（brawl_test 拆开量：「只停方块身」35 → 16 ms）
	hero.set_process(false)
	rig = Rig.new(hero, Node3D.new(), 1.0, 0.0, 0.5)
	rig.cur = Poses.get_pose("f_idle")
	_bar = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.1, 0.08)
	_bar.mesh = qm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bm.billboard_keep_scale = true
	bm.no_depth_test = true
	_bar.material_override = bm
	_bar.position.y = 2.3
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.layers = 0      # 2026-12-08 血改挂目标牌（scripts/vivid/target_tag.gd），头顶红条不画
	add_child(_bar)
	_tag = Label3D.new()
	_tag.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("title")      # 2026-12-08 晴空漫画风：得意黑 + 粗墨边
	_tag.font_size = 36
	_tag.pixel_size = 0.0055
	_tag.outline_size = 12
	_tag.outline_modulate = Color("161a26")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.position.y = 2.75
	_tag.line_spacing = -6.0
	add_child(_tag)
	_streak = MeshInstance3D.new()
	_streak.mesh = director.call("streak_mesh")
	_streak.material_override = director.call("streak_mat", team)
	_streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_streak.top_level = true
	_streak.visible = false
	add_child(_streak)
	visible = false
	qi = Realm.line_color(Realm.LIST[clampi(realm_idx, 0, Realm.count() - 1)])
	_refresh()


func _refresh() -> void:
	if _tag == null:
		return
	# 名牌：平时写英雄，吃着传承写传承
	var what := inh_name if (fruit_t > 0.0 or hero_id == "") else HeroDefs.hero_name(hero_id)
	_tag.text = "%s · %s\n%s" % [display_name, what, realm_tag(realm_idx, lv)]
	_tag.modulate = team_col.lightened(0.35)
	(_bar.material_override as StandardMaterial3D).albedo_color = team_col


func _exit_tree() -> void:
	_cl_drop_fx(false)
	super()


## 定下这个人用哪位英雄（导演建人时调，_ready 之后）：招式片段 / 兵器 / 姿势映射跟英雄走；模型（皮肤）还是导演挑的那个，场上不至于全是三张脸
func equip_hero(id: String) -> void:
	hero_id = id
	var d := HeroDefs.def_of(id)
	_pmap = d.get("pose_map", {})
	_blade = bool(d.get("blade_always", false)) or str(d.get("blade", "")) == "sword"
	if bool(d.get("blade_always", false)) and _sword == null:
		_sword = preload("res://scripts/blade_flow.gd").make(d.get("sword_glow", Color(0.45, 0.85, 1.0)) as Color, realm_idx)
		var bm := _sword.get_meta("blade_mat") as StandardMaterial3D
		bm.albedo_color = d.get("sword_col", Color(0.86, 0.9, 0.95)) as Color
		bm.emission_energy_multiplier = 0.9
		rig.set_weapon(_sword, 1.0, -0.375, preload("res://scripts/blade_flow.gd").tip_of(_sword))
		if _sword.has_method("set_float"):
			_sword.call("set_float", self)
	# 拼招时摆的姿势：从这位英雄满段连招的片段里取攻击姿势
	_cl_poses = []
	var mc := director.call("hclip", id, "m1c") as Dictionary
	for p: Array in mc.get("poses", []):
		var nm := str(p[1])
		if not _cl_poses.has(nm) and nm != "f_idle" and not nm.begins_with("f_rush"):
			_cl_poses.append(nm)
	if _cl_poses.is_empty():
		_cl_poses = ["f_point"]
	_refresh()


# ====================================================================
# 出场 / 复活
# ====================================================================

## 从场外飞遁进来（落点 to）；到了先放「吃下传承」那一段（登场）
func enter(from: Vector3, to: Vector3) -> void:
	_enter_from = from
	_enter_to = to
	sp = from
	sv = (to - from).normalized() * DUN_SPEED
	syaw = _yaw_of(to - from)
	hp = 100.0
	awake_t = 0.0
	meter = randf() * 40.0
	foe = null
	_kv = Vector3.ZERO
	_pursue = null
	_counter = null
	_cl_foe = null
	_hs = 0.0
	fruit_t = 0.0
	fruit_cd = randf_range(3.0, 22.0)      # 有的人一进场就吃（登场演出），大多数先拿英雄本身打一阵
	_set_mode(M.ENTER)
	_pose_to("f_rush")
	_fl = _base_flags()
	_st = 2
	_got = false
	_cd.clear()
	for a: String in ["e", "z", "q", "r", "m1", "h_e", "h_z", "h_q", "h_r", "h_shot", "h_hv_fwd", "h_hv_up", "h_hv_down", "h_m1r"]:
		_cd[a] = randf_range(0.0, 3.0)
	push_state(sp, syaw, _st, realm_idx, hp, _pose, _pn, lv, sv, _fl)
	global_position = sp
	visible = true


## 一开场就在场上打着（不从场外飞进来）：直接放在 at
func place_now(at: Vector3) -> void:
	enter(at, at)
	_set_mode(M.SEEK)
	_pose_to("f_idle")
	sv = Vector3.ZERO
	if inh != "" and randf() < 0.3:
		fruit_t = randf_range(4.0, FRUIT_SECS)      # 开场时有三成人正吃着传承（场面上一开始就有各种传承外形）
	_refresh()


## 状态位：传承吃着才带「传承外形 + 名录下标」，觉醒按这次觉醒是谁的
func _base_flags() -> int:
	var f := 0
	if fruit_t > 0.0:
		f = 64 | ((inh_code & 63) << 8)
	if awake_t > 0.0:
		f |= 32
		if _aw_fruit and fruit_t > 0.0:
			f |= INH_AW
	return f


func _fruit_end() -> void:
	fruit_t = 0.0
	fruit_cd = randf_range(16.0, 32.0)
	if _aw_fruit and awake_t > 0.0:
		awake_t = 0.0
		awaken_stop()
	_aw_fruit = false
	_refresh()
	if fx_d < 70.0:
		Vfx.ribbon_burst(center(), Vector3.UP, qi.lerp(Color.WHITE, 0.3), 8, 6.0, 120.0, 0.45)


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	if director == null:
		return
	var t_us := Time.get_ticks_usec()
	dt = minf(dt, 0.1)
	_brain(dt)
	var st_b: Dictionary = director.get("stat")
	st_b["us_brain"] = int(st_b.get("us_brain", 0)) + Time.get_ticks_usec() - t_us
	if not (sp.is_finite() and sv.is_finite() and is_finite(syaw)):
		# 兜底：位置 / 速度算出了非有限数（挂在身上的传承外形会跟着变 NaN、每帧刷警告）——记一次、拉回安全处
		if not _nan_said:
			_nan_said = true
			push_warning("[brawl] %s（%s）位置非有限：mode=%d clip=%s sp=%s sv=%s" % [display_name, inh, mode, str(_clip.get("act", "")), str(sp), str(sv)])
		sp = _enter_to if _enter_to.is_finite() else Vector3(0.0, 4.0, 0.0)
		sv = Vector3.ZERO
		_kv = Vector3.ZERO
		syaw = 0.0
		if mode == M.CAST:
			_end_clip()
	if mode == M.GONE:
		visible = false
		_streak.visible = false
		return
	_show(dt)
	var st_d: Dictionary = director.get("stat")
	st_d["us_f"] = int(st_d.get("us_f", 0)) + Time.get_ticks_usec() - t_us


## 画面这一半：喂给联机木偶（remote_player._process 摆姿势 / 动画），远处隔几帧摆一次
func _show(dt: float) -> void:
	push_state(sp, syaw, _st, realm_idx, hp, _pose, _pn, lv, sv, _fl)
	_acc += dt * (0.1 if _hs > 0.0 else 1.0)      # 顿帧：姿势也定住
	var every := int(director.call("lod_every", lod))
	var fr := Engine.get_process_frames() + bid
	_body_acc += dt
	if every <= 1 or fr % every == 0:
		var sd: Dictionary = director.get("stat")
		var t0 := Time.get_ticks_usec()
		super._process(_acc)
		var t1 := Time.get_ticks_usec()
		# 披风 / 发带（方块身的 _process）：20 米内每帧，45 米内隔一帧，再远跟着这里的分档
		var body_every := 1 if fx_d < 20.0 else (2 if fx_d < 45.0 else every)
		if body_every <= 1 or fr % body_every == 0 or every > 1:
			hero._process(_body_acc)
			_body_acc = 0.0
		var t2 := Time.get_ticks_usec()
		# 皮肤模型的骨骼只在关节刚重摆过的这一帧跟一次（hero_skin.manual：它自己不再每帧整副骨骼走一遍）
		var sk: Node = hero.skin
		if sk != null:
			if not bool(sk.get("manual")):
				sk.set("manual", true)
			sk.call("tick", _acc)
		var t3 := Time.get_ticks_usec()
		_tick_kits(every)
		var t4 := Time.get_ticks_usec()
		sd["us_pup"] = int(sd.get("us_pup", 0)) + t1 - t0
		sd["us_body"] = int(sd.get("us_body", 0)) + t2 - t1
		sd["us_skin"] = int(sd.get("us_skin", 0)) + t3 - t2
		sd["us_kit"] = int(sd.get("us_kit", 0)) + t4 - t3
		sd["n_tick"] = int(sd.get("n_tick", 0)) + 1
		_acc = 0.0
	_kit_acc += dt
	global_position = sp
	_tick_streak()
	var show_tag := cam_d < 38.0 and mode != M.DEAD
	if show_tag != _tag_on:
		_tag_on = show_tag
		_tag.visible = show_tag
	var show_bar := cam_d < 70.0 and mode != M.DEAD
	if show_bar != _bar_on:
		_bar_on = show_bar
		_bar.visible = show_bar


## 挂在身上的传承外形（各 kit 的 *_body.gd / 飘带 / 风……，联机木偶按状态位自己挂的）：
## 近处（每帧档）照常自己跑；远处接管过来，跟着这里的分档隔几帧推一次（攒下的时间一起给）
var _kits: Array = []
var _held := {}
var _kit_acc := 0.0
var _kit_scan := 0.0
const KIT_SKIP := ["voxel_hero.gd", "hero_skin.gd", "cape_cloth.gd", "awaken_fx.gd"]

func _tick_kits(every: int) -> void:
	_kit_scan -= _kit_acc
	if _kit_scan <= 0.0:
		_kit_scan = randf_range(1.0, 1.6)      # 外形只在换形态 / 觉醒时变，隔一秒多找一次就够（36 个人错开）
		var found: Array = []
		_scan_kits(visual, found)
		var held2 := {}
		for v: Variant in _held.keys():
			if not is_instance_valid(v):
				continue      # 已经释放了（外形收掉）：别再碰（带类型的变量接已释放的对象会报错）
			var hn := v as Node
			if found.has(hn):
				held2[hn] = true
			else:
				hn.set_process(true)
		_held = held2
		_kits = found
	var far := every > 1
	for v: Variant in _kits:
		if not is_instance_valid(v):
			continue
		var n := v as Node
		if far:
			if n.is_processing():
				n.set_process(false)      # 只接管本来在跑的（自己停着的不去推它）
				_held[n] = true
			if _held.has(n):
				n.call("_process", _kit_acc)
		elif _held.has(n):
			n.set_process(true)
			_held.erase(n)
	_kit_acc = 0.0


func _scan_kits(n: Node, out: Array) -> void:
	for c: Node in n.get_children():
		if c == hero.skin:
			continue
		var s: Script = c.get_script()
		if s != null and c.has_method("_process") and not KIT_SKIP.has(s.resource_path.get_file()):
			out.append(c)
		_scan_kits(c, out)


func _set_mode(m: int) -> void:
	# 2026-12-03 第三轮（用户：「场景中会有特效残留，这个好像是对波的特效残留」）：拼招被打断 / 被打飞 / 倒下时 mode 直接被改走，
	# 对波光核（ClashFx，挂在 Vfx.root 下）没人收就一直定在半空 —— 只要离开拼招就把它收掉
	if mode == M.CLASH and m != M.CLASH:
		_cl_drop_fx(false)
	mode = m
	_mt = 0.0


var _praw := "f_idle"            # 映射之前的姿势名（判断「现在是不是飞遁姿势」用）

func _pose_to(name: String) -> void:
	_praw = name
	_pose = str(_pmap.get(name, name))
	_pn += 1


static func _yaw_of(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


func _foe_ok() -> bool:
	if foe == null or not is_instance_valid(foe) or not foe.is_inside_tree():
		return false
	return bool(foe.call("is_alive")) if foe.has_method("is_alive") else true


func _foe_center() -> Vector3:
	return Proj.aim_of(foe) if foe != null else sp + Vector3(0.0, BODY_Y, 0.0)


func _ground_y() -> float:
	return 0.0


func _brain(dt: float) -> void:
	if _hs > 0.0:
		_hs -= dt
		dt *= 0.1      # 命中顿帧：这一下打实了，两个人都定一瞬
	_mt += dt
	_think -= dt
	_dodge_cd -= dt
	_pursue_t -= dt
	for k: String in _cd.keys():
		_cd[k] = float(_cd[k]) - dt
	if awake_t > 0.0:
		awake_t -= dt
		if awake_t <= 0.0:
			awake_t = 0.0
	if fruit_t > 0.0:
		fruit_t -= dt
		if fruit_t <= 0.0 and not (mode == M.CAST and not _clip_hero):
			_fruit_end()
		elif fruit_t <= 0.0:
			fruit_t = 0.01      # 传承的招还没放完：放完再收
	else:
		fruit_cd -= dt
	match mode:
		M.ENTER:
			_tick_enter(dt)
		M.SEEK:
			_tick_seek(dt)
		M.CHASE:
			_tick_chase(dt)
		M.DUEL:
			_tick_duel(dt)
		M.STEP:
			_tick_step(dt)
		M.CAST:
			_tick_cast(dt)
		M.HURT, M.BLOWN:
			_tick_hurt(dt)
		M.GUARD:
			_tick_guard(dt)
		M.CLASH:
			_tick_clash(dt)
		M.DEAD:
			_tick_dead(dt)
		M.GONE:
			_respawn -= dt
			if _respawn <= 0.0:
				director.call("respawn", self)
	if mode != M.CAST:
		_fl = _base_flags()
		_st = 2 if (flyer or sp.y > 0.6) else 0


# ---------- 飞进场 ----------

func _tick_enter(dt: float) -> void:
	var to := _enter_to - sp
	var d := to.length()
	if d < 2.0 or _mt > 6.0:
		sp = _enter_to
		sv = Vector3.ZERO
		var c := director.call("clip", inh, "eat") as Dictionary
		if not c.is_empty() and cam_d < 160.0 and fruit_cd < 8.0:
			_start_clip(c, null)      # 登场就吃下传承（演出）
		else:
			_set_mode(M.SEEK)
			_pose_to("f_idle")
		return
	var spd := minf(DUN_SPEED * 1.25, d / maxf(dt, 1e-3))
	if d < 18.0:
		spd = maxf(d * 4.0, 8.0)
	sv = to / d * spd
	sp += sv * dt
	syaw = lerp_angle(syaw, _yaw_of(to), 1.0 - exp(-10.0 * dt))


# ---------- 找对手 ----------

func _tick_seek(dt: float) -> void:
	_hover(dt, sp, 0.0)
	if _think <= 0.0:
		_think = randf_range(0.15, 0.45)
		foe = director.call("pick_foe", self)
		if foe != null:
			_orbit = 1.0 if randf() < 0.5 else -1.0
			_orbit_r = randf_range(4.0, 8.5)      # 英雄拳脚的距离：贴得近，绕着找破绽
			_set_mode(M.CHASE)


## 原地悬停 / 站着（空中的上下浮一点）；带一点惯性
func _hover(dt: float, at: Vector3, face_yaw: float) -> void:
	var want := at
	if flyer:
		want.y = maxf(want.y, 1.2) + sin(Time.get_ticks_msec() * 0.0017 + float(bid)) * 0.35
	else:
		want.y = _ground_y()
	var dv := (want - sp)
	sv = sv.lerp(dv * 4.0, 1.0 - exp(-6.0 * dt))
	sp += sv * dt
	if not flyer:
		sp.y = maxf(sp.y, _ground_y())
	if face_yaw != 0.0:
		syaw = lerp_angle(syaw, face_yaw, 1.0 - exp(-10.0 * dt))


# ---------- 追 / 飞遁 ----------

func _tick_chase(dt: float) -> void:
	if not _foe_ok():
		foe = null
		_set_mode(M.SEEK)
		return
	var fc := _foe_center()
	var tgt := fc - Vector3(0.0, BODY_Y, 0.0)
	if flyer:
		tgt.y = maxf(tgt.y, 1.0)
	else:
		tgt.y = _ground_y()
	var to := tgt - sp
	var d := to.length()
	if d < _orbit_r + 2.5:
		_set_mode(M.DUEL)
		_orbit_a = atan2(sp.z - tgt.z, sp.x - tgt.x)
		_think = randf_range(0.2, 0.8)
		_pose_to("f_idle")
		return
	var far := d > 38.0
	var spd := (DUN_SPEED if far else (RUN_AIR if flyer else RUN_GROUND)) * (0.9 + 0.1 * float(realm_idx) / 7.0)
	if not flyer and far:
		spd = RUN_GROUND * 1.9      # 地面上的远距离：贴地疾行（遁光低低地拖过去）
	var want := to / d * spd
	if flyer and far:
		want.y += clampf((_alt - sp.y) * 0.8, -12.0, 12.0)      # 远距离飞遁时抬到巡航高度
	sv = sv.lerp(want, 1.0 - exp(-5.0 * dt))
	sp += sv * dt
	if not flyer:
		sp.y = _ground_y()
	syaw = lerp_angle(syaw, _yaw_of(Vector3(sv.x, 0.0, sv.z)), 1.0 - exp(-8.0 * dt))
	if far and _praw != "f_rush":
		_pose_to("f_rush")
	elif not far and _praw == "f_rush" and d < 20.0:
		_pose_to("f_idle")
	# 中远距离：英雄的飞剑连发 / 光刀 / 远处冲过去接连段，边追边出手
	if not far and d < 22.0 and _think <= 0.0:
		_think = randf_range(0.3, 0.7)
		if randf() < 0.45:
			var c2 := _pick_clip()
			if not c2.is_empty():
				_begin_step(c2)


# ---------- 对峙：绕着对手游走，冷却好了就出手 ----------

func _tick_duel(dt: float) -> void:
	if not _foe_ok():
		foe = null
		_set_mode(M.SEEK)
		return
	var fc := _foe_center()
	var c := fc - Vector3(0.0, BODY_Y, 0.0)
	var flat := Vector2(sp.x - c.x, sp.z - c.z).length()
	if flat > _orbit_r + 14.0:
		_set_mode(M.CHASE)
		return
	_orbit_a += _orbit * dt * (1.1 + 0.25 * sin(_mt * 1.7 + float(bid)))
	var at := c + Vector3(cos(_orbit_a), 0.0, sin(_orbit_a)) * _orbit_r
	if flyer:
		at.y = maxf(c.y + sin(_mt * 0.9 + float(bid)) * 1.2, 1.2)
	_hover(dt, at, _yaw_of(c - sp))
	if _think > 0.0:
		return
	_think = randf_range(0.18, 0.55)
	if randf() < 0.12:
		_orbit = -_orbit
	if randf() < 0.2:
		_orbit_r = randf_range(3.5, 9.0)      # 进进退退找距离
	# 猎妖的被修士缠上了：时不时看一眼附近有没有野兽，有就甩开去打野兽
	if hunter and randf() < 0.25 and (director.get("fighters") as Array).has(foe):
		var nf: Node3D = director.call("pick_foe", self)
		if nf != null and nf != foe and not (director.get("fighters") as Array).has(nf) and nf != director.get("player"):
			foe = nf
			_set_mode(M.CHASE)
			return
	# 隔着十来米对峙、两人都空着手：有时直接拉开飞剑对波（真人对着连发的对手接波）
	if fruit_t <= 0.0 and foe.has_method("clash_with") and float(foe.get("fruit_t")) <= 0.0 and randf() < 0.07:
		var fm := int(foe.get("mode"))
		if (fm == M.DUEL or fm == M.CHASE) and _foe_dist() > 7.0:
			director.call("start_clash", self, foe, 1)
			return
	var c2 := _pick_clip()
	if not c2.is_empty():
		_begin_step(c2)


## 英雄的片段 / 传承的片段
func _hclip(act: String) -> Dictionary:
	return director.call("hclip", hero_id, act) as Dictionary


func _iclip(act: String) -> Dictionary:
	return director.call("clip", inh, act) as Dictionary


func _foe_dist() -> float:
	return (_foe_center() - (sp + Vector3(0.0, BODY_Y, 0.0))).length() if _foe_ok() else 99.0


## 挑一招（真人会怎么打）：
##   觉醒槽满了先觉醒（吃着传承 = 传承觉醒，否则英雄觉醒）；传承冷却好了、没在觉醒，吃传承（15 秒）；
##   吃着传承：传承四招 / 换过的 M1 为主，英雄的短连段穿插；觉醒中挑觉醒那几招，快完了 / 对手残血放终结；
##   平时（英雄本身）：近处拳脚连段 / 挑飞 / 下砸 / 技能，中远距离飞剑连发 / 光刀 / 冲过去接连段
func _pick_clip() -> Dictionary:
	if meter >= 100.0 and awake_t <= 0.0:
		meter = 0.0
		awake_t = AW_SECS
		_aw_fruit = fruit_t > 1.5
		awaken_fx(AW_SECS)
		var ac := _iclip("awaken") if _aw_fruit else _hclip("awaken")
		if not ac.is_empty():
			return ac
	if fruit_t <= 0.0 and fruit_cd <= 0.0 and awake_t <= 0.0 and inh != "":
		var ec := _iclip("eat")
		if not ec.is_empty():
			return ec
		fruit_cd = 20.0
	var d := _foe_dist()
	var foe_low := foe != null and foe.has_method("hp_ratio") and float(foe.call("hp_ratio")) < 0.35
	var pool: Array = []      # [片段, 权重]
	if fruit_t > 0.0:
		if awake_t > 0.0 and _aw_fruit:
			if (awake_t < 4.0 or foe_low) and float(_cd.get("fin", 0.0)) <= 0.0:
				var fc := _iclip("fin")
				if not fc.is_empty():
					return fc
			for a: String in ["ae", "az", "aq", "am1"]:
				_pool_add(pool, a, false, 1.0)
		else:
			for a: String in ["e", "z", "q", "r"]:
				_pool_add(pool, a, false, 1.2)
			_pool_add(pool, "m1", false, 1.4)
		# 英雄自己的拳脚还在（吃了传承照样能贴身连段）
		if d < 8.0:
			_pool_add(pool, "m1a", true, 0.8)
			_pool_add(pool, "m1b", true, 0.6)
			_pool_add(pool, "hv_up", true, 0.4)
	elif awake_t > 0.0:
		if (awake_t < 4.0 or foe_low) and float(_cd.get("h_fin", 0.0)) <= 0.0:
			var hf := _hclip("fin")
			if not hf.is_empty():
				return hf
		_pool_add(pool, "am1", true, 2.4 if d < 9.0 else 0.8)
		_pool_add(pool, "ahv", true, 1.2)
		_pool_add(pool, "ashot", true, 1.4 if d > 9.0 else 0.3)
		for a: String in ["ae", "az", "aq"]:
			_pool_add(pool, a, true, 1.0)
		_pool_add(pool, "m1r", true, 1.0 if d > 9.0 else 0.0)
	elif d < 8.0:
		_pool_add(pool, "m1a", true, 2.2)
		_pool_add(pool, "m1b", true, 2.0)
		_pool_add(pool, "m1c", true, 1.6)
		_pool_add(pool, "hv_up", true, 1.0)
		_pool_add(pool, "hv_down", true, 0.8)
		_pool_add(pool, "hv_fwd", true, 0.6)
		_pool_add(pool, "shot", true, 0.7)      # 拉开一点放一轮飞剑（站位按片段的 15 米退开）
		for a: String in ["e", "z", "q", "r"]:
			_pool_add(pool, a, true, 0.75)
	else:
		_pool_add(pool, "m1r", true, 2.0)
		_pool_add(pool, "hv_fwd", true, 1.4)
		_pool_add(pool, "shot", true, 1.6)
		for a: String in ["e", "z", "q", "r"]:
			_pool_add(pool, a, true, 0.7)
	if pool.is_empty():
		return {}
	var tot := 0.0
	for e: Array in pool:
		tot += float(e[1])
	var r := randf() * tot
	for e: Array in pool:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return pool[pool.size() - 1][0]


func _pool_add(pool: Array, act: String, hero_side: bool, w: float) -> void:
	if w <= 0.0 or float(_cd.get(("h_" if hero_side else "") + act, 0.0)) > 0.0:
		return
	var c := _hclip(act) if hero_side else _iclip(act)
	if not c.is_empty():
		pool.append([c, w])


func _cool(act: String, hero_side := false) -> void:
	var base := {"m1": 1.4, "am1": 1.0, "e": 4.0, "z": 5.0, "q": 6.0, "r": 8.0, "ae": 3.2, "az": 3.6, "aq": 4.0, "fin": 30.0, "eat": 0.0, "awaken": 0.0,
			"m1a": 0.5, "m1b": 0.8, "m1c": 1.6, "m1r": 2.4, "hv_fwd": 3.2, "hv_up": 3.0, "hv_down": 3.4, "ahv": 2.0, "shot": 2.8, "ashot": 2.0}
	_cd[("h_" if hero_side else "") + act] = float(base.get(act, 4.0)) * randf_range(0.8, 1.3)


# ---------- 起手前贴到出招的站位 ----------

func _begin_step(c: Dictionary, fast := false) -> void:
	_next_clip = c
	var fc := _foe_center()
	var c0 := fc - Vector3(0.0, BODY_Y, 0.0)
	if fast and foe != null and foe.has_method("velocity"):
		c0 += (foe.call("velocity") as Vector3) * 0.12      # 追击：追的是它被打飞后会到的地方
	var dist := float(c.get("dist", 6.0))
	if fast:
		dist = minf(dist, 3.5)
	var away := Vector3(sp.x - c0.x, 0.0, sp.z - c0.z)
	away = away.normalized() if away.length() > 0.3 else Vector3(cos(_orbit_a), 0.0, sin(_orbit_a))
	_step_to = c0 + away * dist
	if flyer or fast:
		_step_to.y = maxf(c0.y, 1.0 if flyer else _ground_y())
	else:
		_step_to.y = _ground_y()
	_step_yaw = _yaw_of(c0 - _step_to)
	_step_t = clampf(sp.distance_to(_step_to) / (90.0 if fast else 45.0), 0.05, 0.3)
	_set_mode(M.STEP)
	if fast and fx_d < 70.0:
		Vfx.vanish(sp + Vector3(0.0, BODY_Y, 0.0), qi)      # 瞬身追击：原地留一道残影
	if sp.distance_to(_step_to) > 3.0:
		_pose_to("f_rush")
	if foe != null and foe.has_method("on_threat"):
		foe.call("on_threat", self, float(c.get("dur", 1.0)), str(c.get("act", "")))


func _tick_step(dt: float) -> void:
	if not _foe_ok():
		_set_mode(M.SEEK)
		return
	var k := clampf(_mt / _step_t, 0.0, 1.0)
	var to := _step_to - sp
	sv = to / maxf(_step_t - _mt, dt) if k < 1.0 else Vector3.ZERO
	sp = sp.lerp(_step_to, clampf(dt / maxf(_step_t - _mt + dt, dt), 0.0, 1.0))
	syaw = lerp_angle(syaw, _step_yaw, 1.0 - exp(-18.0 * dt))
	if k >= 1.0:
		syaw = _step_yaw
		_start_clip(_next_clip, foe)


# ====================================================================
# 回放片段
# ====================================================================

func _start_clip(c: Dictionary, f: Node3D) -> void:
	_clip = c
	_ct = 0.0
	_co = sp
	_cyaw = syaw
	_cb = Basis(Vector3.UP, syaw)
	_fi = 0
	_pi = 0
	_hi = 0
	_ri = 0
	_ei = 0
	_cfoe = f
	_clip_hero = str(c.get("id", "")).begins_with("hero:")
	_set_mode(M.CAST)
	var act := str(c.get("act", ""))
	_cool(act, _clip_hero)
	var sd: Dictionary = director.get("stat")
	sd["casts"] = int(sd.get("casts", 0)) + 1
	var ck := ("h_" if _clip_hero else "c_") + act
	sd[ck] = int(sd.get(ck, 0)) + 1      # 自检：各类招放了多少次
	if act == "fin":
		_cd["h_fin" if _clip_hero else "fin"] = 40.0
	if act == "eat" and not _clip_hero:
		fruit_t = FRUIT_SECS + float(c.get("dur", 1.5))
		fruit_cd = 0.0
		_refresh()
	_apply_clip_frame(0.0)


func _sample_i(arr: Variant, i: int) -> Variant:
	return arr[clampi(i, 0, (arr as Array).size() - 1)] if arr is Array else null


func _apply_clip_frame(t: float) -> void:
	var hz := float(_clip.get("hz", 30.0))
	var P: PackedVector3Array = _clip["p"]
	var Y: PackedFloat32Array = _clip["y"]
	var V: PackedVector3Array = _clip["v"]
	var S: PackedInt32Array = _clip["s"]
	var F: PackedInt32Array = _clip["f"]
	var n := P.size()
	if n == 0:
		return
	var fi := clampf(t * hz, 0.0, float(n - 1))
	var i0 := int(fi)
	var i1 := mini(i0 + 1, n - 1)
	var k := fi - float(i0)
	var rel := P[i0].lerp(P[i1], k)
	var np := _co + _cb * rel
	if not flyer or np.y < 0.0:
		np.y = maxf(np.y, _ground_y())
	sp = np
	syaw = _cyaw + lerp_angle(Y[i0], Y[i1], k)
	sv = _cb * V[i0].lerp(V[i1], k)
	var fl := F[i0 if k < 0.5 else i1]
	if _clip_hero:
		# 英雄的片段：录的时候没吃传承；吃着传承的人放英雄的拳脚，外形照旧挂着
		fl &= ~(64 | INH_IDX | INH_AW | 32)
		fl |= _base_flags()
	else:
		# 名录下标换成自己的（片段就是这枚传承录的，一般相同）；觉醒位按自己的
		fl = (fl & ~INH_IDX) | ((inh_code & 63) << 8) | 64
		if (awake_t > 0.0 and _aw_fruit) or bool(_clip.get("aw", false)):
			fl |= 32 | INH_AW
	_fl = fl
	var st0 := S[i0]
	_st = st0 if (flyer or sp.y > 0.6) else 0


func _tick_cast(dt: float) -> void:
	_ct += dt
	var dur := float(_clip.get("dur", 1.0))
	_apply_clip_frame(_ct)
	# 姿势
	var poses: Array = _clip.get("poses", [])
	while _pi < poses.size() and float(poses[_pi][0]) <= _ct:
		_pose_to(str(poses[_pi][1]))
		_pi += 1
	# 英雄技能画面（联机那一路：HeroFx.remote → 各 kit 的 remote_fx）
	var fx: Array = _clip.get("fx", [])
	while _fi < fx.size() and float(fx[_fi][0]) <= _ct:
		var e: Array = fx[_fi]
		_fi += 1
		var wp: Vector3 = _co + _cb * (e[2] as Vector3)
		if bool(director.call("fx_ok", wp, lod)):
			var t_fx := Time.get_ticks_usec()
			HeroFxS.remote(int(e[1]), wp, _cb * (e[3] as Vector3), float(e[4]), qi)
			var sd: Dictionary = director.get("stat")
			sd["us_fx"] = int(sd.get("us_fx", 0)) + Time.get_ticks_usec() - t_fx
	# 飞剑 / 光刀（联机那一路：别人那边画一柄不伤人的）
	var pj: Array = _clip.get("proj", [])
	while _ri < pj.size() and float(pj[_ri][0]) <= _ct:
		var e: Array = pj[_ri]
		_ri += 1
		var wf: Vector3 = _co + _cb * (e[2] as Vector3)
		if bool(director.call("fx_ok", wf, lod)):
			_launch_proj(e, wf)
	# 战斗事件：命中火星 / 挑飞 / 砸地 / 格挡……
	var ev: Array = _clip.get("ev", [])
	while _ei < ev.size() and float(ev[_ei][0]) <= _ct:
		var e: Array = ev[_ei]
		_ei += 1
		var wp: Vector3 = _co + _cb * (e[2] as Vector3)
		if bool(director.call("fx_ok", wp, lod)):
			_draw_ev(str(e[1]), wp, bool(e[3]))
	# 命中
	var hits: Array = _clip.get("hits", [])
	while _hi < hits.size() and float(hits[_hi][0]) <= _ct:
		var h: Array = hits[_hi]
		_hi += 1
		_land(float(h[1]), _cb * (h[2] as Vector3), float(h[3]), float(h[4]))
	if _ct >= dur:
		_end_clip()


func _victim_ok() -> bool:
	return _cfoe != null and is_instance_valid(_cfoe) and _cfoe.is_inside_tree() and (not _cfoe.has_method("is_alive") or bool(_cfoe.call("is_alive")))


## 片段里的一柄飞剑 / 一道光刀：录的时候冲着木桩去的，现在冲着眼前的对手去（只是画面，伤害按片段里录到的命中算）
func _launch_proj(e: Array, wf: Vector3) -> void:
	if player == null or not is_instance_valid(player):
		return
	var o: Dictionary = (e[5] as Dictionary).duplicate()
	if o.has("end"):
		o["end"] = _co + _cb * (o["end"] as Vector3)
	if o.has("dir0"):
		o["dir0"] = _cb * (o["dir0"] as Vector3)
	if _clip_hero:
		o["color"] = Color.WHITE.lerp(qi, 0.85)      # 英雄的飞剑按自己的境界色（录的时候是录制那个境界的）
	o["remote"] = true
	o["ghost"] = true
	o["dmg"] = 0.0
	o["trauma"] = 0.0
	o["sfx"] = bool(o.get("sfx", true)) and cam_d < 35.0
	var tgt: Node3D = null
	var aim: Vector3 = _co + _cb * (e[3] as Vector3)
	if bool(e[4]) and _victim_ok():
		aim = Proj.aim_of(_cfoe)
		if _cfoe == player or (director.get("fighters") as Array).has(_cfoe):
			tgt = _cfoe
		if o.has("end"):
			o["end"] = aim
	Proj.launch(player, int(e[1]), wf, tgt, aim, o)


## 片段里的战斗事件照联机那边的画法画（net.gd 的 _fx），本机自己出手时才有的剑弧也补上（持剑的英雄挥中时）
func _draw_ev(kind: String, wp: Vector3, heavy: bool) -> void:
	var fwd := Basis(Vector3.UP, syaw) * Vector3.FORWARD
	var at := wp
	if kind == "air_hit" or kind == "air_launch" or kind == "air_break" or kind == "air_blocked" or kind == "air_guard":
		# 落在眼前对手的身上（录的时候是木桩的位置）；对手不在那儿（这一下打空了）就不画
		if not _victim_ok():
			return
		var vc := Proj.aim_of(_cfoe)
		if vc.distance_to(wp) > 6.0 and vc.distance_to(sp + Vector3(0.0, BODY_Y, 0.0)) > 4.5:
			return
		at = vc - (vc - sp - Vector3(0.0, BODY_Y, 0.0)).normalized() * 0.45
	match kind:
		"air_hit":
			Vfx.impact(at, fwd, qi, 4 if heavy else 0)
			if _blade:
				Vfx.crescent(at - fwd * 0.5, fwd, Color.WHITE.lerp(qi, 0.5), 1.9 if heavy else 1.3)
			if heavy:
				Vfx.shockwave(at, Vector3.UP, qi, 1.3)
		"air_blocked", "air_guard":
			Vfx.blade_clash(at, Vector3.UP, 0.9)
		"air_parry":
			Vfx.blade_clash(at, Vector3.UP, 1.3)
			Vfx.vanish(at, qi)
		"air_launch", "air_break":
			Vfx.launch_ring(at, Vector3.UP, qi, 1.6)
			Vfx.shockwave(at, Vector3.UP, Color.WHITE.lerp(qi, 0.4), 2.0)
		"air_crash":
			Vfx.dun_slam(at, qi, 1.0)
			if heavy and fx_d < 45.0 and at.y < 1.5:
				Vfx.ground_break(Vector3(at.x, _ground_y(), at.z), 1.0, 4.0)
		"air_vanish":
			Vfx.vanish(at, qi)
		"air_skill":
			Vfx.cast_flash(at, qi, 1.0)


## 片段里这一下打中了木桩：看对手是不是还在挨打的位置（录的时候木桩在正前方 dist 米），在就结算
func _land(units: float, dir: Vector3, kb: float, lift: float) -> void:
	var act := str(_clip.get("act", ""))
	var hit_at := _co + _cb * Vector3(0.0, BODY_Y, -float(_clip.get("dist", 6.0)))
	var me := sp + Vector3(0.0, BODY_Y, 0.0)
	var victim := _cfoe
	var sd: Dictionary = director.get("stat")
	if victim != null and is_instance_valid(victim) and victim.is_inside_tree() and (not victim.has_method("is_alive") or bool(victim.call("is_alive"))):
		var vc := Proj.aim_of(victim)
		var ok := vc.distance_to(hit_at) < 5.5 or vc.distance_to(me) < 4.0
		sd["land" if ok else "miss"] = int(sd.get("land" if ok else "miss", 0)) + 1
		if ok:
			if victim == player:
				_hit_player(units, dir, kb, lift)
			elif victim.has_method("brawl_hit"):
				victim.call("brawl_hit", self, units, dir, kb, lift, act == "fin")
			meter = minf(meter + units * 9.0, 100.0)
			# 拳脚打实了：两个人都顿一瞬（重的久一点）；把对手打飞了，收招后瞬身追上去
			if MELEE_ACTS.has(act) or act == "m1":
				var hs := 0.075 if (kb > 9.0 or lift > 0.0) else 0.04
				_hs = maxf(_hs, hs)
				if victim.has_method("hitstop"):
					victim.call("hitstop", hs)
			if victim != player and victim.get("mode") == M.BLOWN:
				_pursue = victim
				_pursue_t = 1.6
	# 打到附近的野兽（顺带的范围伤害）
	director.call("mob_area", hit_at, 4.5, units, dir, self, victim)


func _hit_player(units: float, dir: Vector3, kb: float, lift: float) -> void:
	if player == null or player.dead:
		return
	var rk := clampf(1.0 + 0.1 * float(realm_idx - player.realm_idx), 0.55, 1.5)
	var fd := Vector3(dir.x, 0.0, dir.z)
	fd = fd.normalized() if fd.length_squared() > 1e-4 else Basis(Vector3.UP, syaw) * Vector3.FORWARD
	var heavy := units > 1.1 or kb > 9.0
	var info := {"dmg": units * PLAYER_PTS * rk, "dir": fd, "kb": clampf(kb, 2.0, 14.0), "heavy": heavy, "ranged": false,
			"contact": player.center(), "launch": "fwd" if (lift > 0.5 or kb > 14.0) else "", "air": true, "swing": dir, "stop": 0.06}
	if player.st == Player.St.AIR:
		player.air.receive_attack(self, info)
	else:
		player.melee.receive_attack(self, info)


func hitstop(t: float) -> void:
	_hs = maxf(_hs, t)


## 追击接哪一招：飞得高的往下砸，否则短连段 / 再挑一次；吃着传承也用英雄的拳脚追（追击是拳脚的事）
func _pick_pursuit() -> Dictionary:
	var high: bool = foe != null and (foe.get("sp") is Vector3) and (foe.get("sp") as Vector3).y > 4.0
	var order: Array = ["hv_down", "m1b", "m1a"] if high else (["am1", "m1a"] if awake_t > 0.0 and not _aw_fruit else ["m1b", "m1a", "hv_up", "m1c"])
	if randf() < 0.4:
		order.shuffle()
	for a: String in order:
		var c := _hclip(a)
		if not c.is_empty():
			return c
	return {}


func _end_clip() -> void:
	var act := str(_clip.get("act", ""))
	var was_hero := _clip_hero
	if act == "fin":
		awake_t = 0.0
		awaken_stop()
		if not was_hero and fruit_t > 0.0:
			_fruit_end()      # 传承的终结放完，传承收掉（同真人）
	_clip = {}
	_kv = Vector3.ZERO
	_pose_to("f_idle")
	# 追击：刚把对手打飞，瞬身追上去接一套（打飞的方向上拦住它）
	if _pursue != null and is_instance_valid(_pursue) and _pursue_t > 0.0 and _pursue == foe and _foe_ok() and randf() < 0.75:
		_pursue = null
		var pc := _pick_pursuit()
		if not pc.is_empty():
			_begin_step(pc, true)
			var sd: Dictionary = director.get("stat")
			sd["pursue"] = int(sd.get("pursue", 0)) + 1
			return
	_pursue = null
	if _foe_ok():
		_set_mode(M.DUEL)
		_think = randf_range(0.35, 1.0)
		_orbit_a = atan2(sp.z - _foe_center().z, sp.x - _foe_center().x)
	else:
		foe = null
		_set_mode(M.SEEK)


# ====================================================================
# 挨打
# ====================================================================

## 对手要出手了（它起手时调）：护体 / 横闪 / 硬吃
## 对手要出手了（它起手时调；act = 它那一招的名字）。真人会怎么应：
##   硬直里（挨打 / 被打飞）动不了，被打飞时偶尔受身；
##   两人都是空着手、它是拳脚 / 飞剑连发 → 有时迎上去拼招（近身拳剑相交 / 远处飞剑对波）；
##   否则按境界的身手：横闪 / 瞬身到它背后 / 护体（护体挡下了接着反击）/ 硬吃
func on_threat(src: Node3D, _dur: float, act := "") -> void:
	if mode == M.CAST or mode == M.DEAD or mode == M.GONE or mode == M.ENTER or mode == M.CLASH:
		return
	if mode == M.HURT:
		return
	if mode == M.BLOWN:
		if randf() < 0.12 + 0.02 * float(realm_idx) and _mt > 0.2:
			_tech()      # 受身：被打飞途中稳住身形闪开
		return
	if (foe == null or not _foe_ok()) and not hunter:
		foe = src      # 谁打我我打谁（猎妖的不理，接着找野兽）
	var src_f: bool = src != null and is_instance_valid(src) and src.has_method("clash_with") and src.get("mode") != M.CLASH
	var d: float = src.global_position.distance_to(sp) if src != null else 99.0
	if src_f and fruit_t <= 0.0 and float(src.get("fruit_t")) <= 0.0:
		if MELEE_ACTS.has(act) and d < 13.0 and randf() < 0.2:
			director.call("start_clash", src, self, 0)
			return
		if SHOT_ACTS.has(act) and d < 32.0 and randf() < 0.5:      # 对波开场两人会各自退到十几米外（clash_with）
			director.call("start_clash", src, self, 1)
			return
	var r := randf()
	var skill := 0.3 + 0.05 * float(realm_idx)
	if r < skill * 0.3 and _dodge_cd <= 0.0:
		_dodge(src)
	elif r < skill * 0.45 and _dodge_cd <= 0.0 and MELEE_ACTS.has(act) and d < 16.0:
		_vanish_behind(src)
	elif r < skill:
		_set_mode(M.GUARD)
		_guard_t = randf_range(0.45, 0.9)
		_pose_to("f_guard")


func _dodge(src: Node3D) -> void:
	_dodge_cd = randf_range(2.5, 4.5)
	var away := sp - (src.global_position if src != null else sp)
	away.y = 0.0
	var side := away.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
	var to := sp + side * randf_range(7.0, 10.0) + away.normalized() * 2.0
	if not flyer:
		to.y = _ground_y()
	if fx_d < 80.0:
		Vfx.glint(sp + Vector3(0.0, BODY_Y, 0.0), Color.WHITE.lerp(qi, 0.5), 1.2)
	sp = to
	sv = side * 30.0
	_pose_to("f_rush")
	if fx_d < 80.0:
		Vfx.glint(sp + Vector3(0.0, BODY_Y, 0.0), Color.WHITE.lerp(qi, 0.5), 1.0)
	_set_mode(M.DUEL)
	_think = randf_range(0.1, 0.3)


## 瞬身：闪到出手那人的背后，紧接着反手一套
func _vanish_behind(src: Node3D) -> void:
	_dodge_cd = randf_range(3.0, 5.0)
	var sc: Vector3 = src.get("sp") if src.get("sp") is Vector3 else src.global_position
	var behind := Basis(Vector3.UP, float(src.get("syaw")) if src.get("syaw") != null else 0.0) * Vector3.BACK
	var to := sc + behind * 2.6
	to.y = maxf(sc.y, 1.0) if flyer else _ground_y()
	if fx_d < 80.0:
		Vfx.vanish(sp + Vector3(0.0, BODY_Y, 0.0), qi)
	sp = to
	sv = Vector3.ZERO
	syaw = _yaw_of(sc - sp)
	if fx_d < 80.0:
		Vfx.vanish(sp + Vector3(0.0, BODY_Y, 0.0), qi)
	var sd: Dictionary = director.get("stat")
	sd["vanish"] = int(sd.get("vanish", 0)) + 1
	foe = src
	var c := _hclip("m1a") if randf() < 0.6 else _hclip("hv_up")
	if not c.is_empty():
		_start_clip(c, src)
	else:
		_set_mode(M.DUEL)


# ====================================================================
# 拼招：近身拳剑相交（kind 0）/ 远处飞剑对波（kind 1）。导演 start_clash 给两个人各调一次 clash_with；
# lead 那个结算（交汇点往哪边推、光核、最后谁赢），输的被轰飞、赢的瞬身追上去
# ====================================================================

var _cl_spot := Vector3.ZERO
var _cl_pt := Vector3.ZERO
var _cl_win := false
var _cl_ph := 0.0


func clash_with(other: Node3D, kind: int, lead: bool, dur: float, win: bool) -> void:
	_cl_drop_fx(false)      # 上一场的光核还在（没收场就又拼上了）：先收掉，别留一个孤儿
	_clip = {}
	_counter = null
	_pursue = null
	_cl_foe = other
	_cl_kind = kind
	_cl_lead = lead
	_cl_dur = dur
	_cl_win = win
	_cl_u = 0.5
	_cl_fx = 0.0
	_cl_ring = 0.0
	_cl_sw = randf() * 0.05
	_cl_pose = 0.0
	_cl_pi = randi() % maxi(_cl_poses.size(), 1)
	_cl_n = 0
	_cl_ph = randf() * TAU
	foe = other
	var osp: Vector3 = other.get("sp")
	var axis := Vector3(osp.x - sp.x, 0.0, osp.z - sp.z)
	axis = axis.normalized() if axis.length() > 0.2 else Basis(Vector3.UP, syaw) * Vector3.FORWARD
	var mid := (sp + osp) * 0.5
	var half := 1.35 if kind == 0 else clampf(sp.distance_to(osp) * 0.5, 6.0, 11.0)
	_cl_spot = mid - axis * half
	if flyer or bool(other.get("flyer")):
		_cl_spot.y = maxf(mid.y, 1.6)
	else:
		_cl_spot.y = _ground_y()
	_cl_pt = mid + Vector3(0.0, BODY_Y, 0.0)
	_set_mode(M.CLASH)
	_pose_to(str(_cl_poses[_cl_pi]) if kind == 0 else "f_point")
	if lead:
		var sd0: Dictionary = director.get("stat")
		var key0 := "clash_melee" if kind == 0 else "clash_sword"
		sd0[key0] = int(sd0.get(key0, 0)) + 1
	if lead and fx_d < 90.0:
		Vfx.shockwave(_cl_pt, axis, Color.WHITE.lerp(qi, 0.4), 1.6)
		Vfx.blade_clash(_cl_pt, Vector3.UP, 1.3)
		if kind == 1:
			var cf: Node3D = ClashFx.new()
			cf.set("col_a", qi)
			cf.set("col_b", other.get("qi") as Color)
			cf.set("size_k", 0.8 + 0.06 * float(realm_idx + int(other.get("realm_idx"))))
			Vfx.root.add_child(cf)
			_cfx = cf


func _tick_clash(dt: float) -> void:
	var o := _cl_foe
	if o == null or not is_instance_valid(o) or o.get("mode") != M.CLASH or not bool(o.call("is_alive")):
		_cl_abort()
		return
	var osp: Vector3 = o.get("sp")
	_hover(dt, _cl_spot, _yaw_of(osp - sp))
	var a := sp + Vector3(0.0, BODY_Y + 0.25, 0.0)
	var b := osp + Vector3(0.0, BODY_Y + 0.25, 0.0)
	if _cl_lead:
		var k := clampf(_mt / _cl_dur, 0.0, 1.0)
		var push := (0.42 if _cl_win else -0.42) * k * k
		_cl_u = clampf(0.5 + 0.17 * sin(_mt * 5.3 + _cl_ph) * (1.0 - k) + push, 0.04, 0.96)
		_cl_pt = a.lerp(b, _cl_u)
		o.set("_cl_pt", _cl_pt)
	var near := fx_d < 90.0 and (lod <= 2 or bool(director.get("hq")))
	if _cl_kind == 0:
		# 拳剑相交：两个人对着连出（姿势一下一下地换）
		_cl_pose -= dt
		if _cl_pose <= 0.0:
			_cl_pose = randf_range(0.11, 0.17)
			_cl_pi = (_cl_pi + 1) % _cl_poses.size()
			_pose_to(str(_cl_poses[_cl_pi]))
	else:
		# 飞剑对波：肩后一排剑轮着射向交汇点
		_cl_sw -= dt
		if _cl_sw <= 0.0 and near and player != null:
			_cl_sw = 0.055 if cam_d < 40.0 else 0.11
			_cl_emit_sword(a, _cl_pt)
	if _cl_lead and near:
		var side := (b - a).cross(Vector3.UP)
		side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
		var oc: Color = o.get("qi")
		_cl_fx -= dt
		if _cl_fx <= 0.0:
			_cl_fx = 0.07
			var flip := randf() < 0.5
			Vfx.line_sparks(_cl_pt, (side if flip else -side) + Vector3.UP * randf_range(-0.6, 0.9), Color.WHITE.lerp(qi if flip else oc, 0.45), 6, 18.0, 140.0, 0.4)
		_cl_ring -= dt
		if _cl_ring <= 0.0:
			_cl_ring = 0.16 if _cl_kind == 0 else 0.22
			_cl_n += 1
			Vfx.blade_clash(_cl_pt, side if randf() < 0.5 else Vector3.UP, 1.0 if _cl_kind == 0 else 1.2)
			Vfx.shockwave(_cl_pt, (b - a).normalized() if randf() < 0.6 else Vector3.UP, qi if _cl_n % 2 == 0 else oc, 1.0 if _cl_kind == 0 else 1.6)
			if _cl_kind == 0 and _blade:
				Vfx.crescent(_cl_pt, (b - a).normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6)), Color.WHITE.lerp(qi, 0.5), 1.2)
			if cam_d < 30.0:
				Sfx.play("clash", -10.0, randf_range(0.9, 1.3))
		if _cfx != null and is_instance_valid(_cfx):
			var adv := clampf((_cl_u - 0.5) * 2.6, -1.0, 1.0)
			_cfx.call("update", a, b, _cl_pt, adv, clampf(_mt / _cl_dur, 0.0, 1.0), dt)
	if _cl_lead and _mt >= _cl_dur:
		_cl_finish()


func _cl_emit_sword(from_c: Vector3, pt: Vector3) -> void:
	_cl_n += 1
	var kk := _cl_n % 5
	var fwd := (pt - from_c)
	fwd = fwd.normalized() if fwd.length_squared() > 1e-4 else Vector3.FORWARD
	var sx := fwd.cross(Vector3.UP)
	sx = sx.normalized() if sx.length_squared() > 1e-4 else Vector3.RIGHT
	var from := from_c + sx * ((float(kk) - 2.0) * 0.7) + Vector3.UP * (1.0 - absf(float(kk) - 2.0) * 0.25) - fwd * 0.6
	var to := pt + (sx * randf_range(-1.0, 1.0) + Vector3.UP * randf_range(-0.7, 0.7)) * 0.9
	Proj.launch(player, Proj.K.SWORD, from, null, to, {"dmg": 0.0, "ghost": true, "remote": true, "straight": true, "end": to,
			"color": Color.WHITE.lerp(qi, 0.8), "speed": 70.0, "hold": 0.05, "light": true, "lite": true, "sfx": false, "trauma": 0.0,
			"life": 1.2, "tw": 0.12})


## lead 收场：赢的那边的劲贯穿过去，输的被轰飞，赢的瞬身追上去
func _cl_finish() -> void:
	var o := _cl_foe
	var winner: Node3D = self if _cl_win else o
	var loser: Node3D = o if _cl_win else self
	if _cfx != null and is_instance_valid(_cfx):
		var wc: Vector3 = (winner.call("center") as Vector3)
		var lc: Vector3 = (loser.call("center") as Vector3)
		_cfx.call("finish", wc, lc, _cl_win)
		_cfx = null
	if fx_d < 90.0:
		Vfx.shockwave(_cl_pt, Vector3.UP, Color.WHITE.lerp(qi, 0.3), 2.6)
		Vfx.launch_ring(_cl_pt, Vector3.UP, qi, 1.8)
		if cam_d < 40.0:
			Sfx.play("slam", -6.0, 0.9)
	var kind := _cl_kind
	_cl_end()
	if o != null and is_instance_valid(o) and o.has_method("_cl_end"):
		o.call("_cl_end")
	if not is_instance_valid(loser) or not is_instance_valid(winner):
		return
	var dir: Vector3 = (loser.get("sp") as Vector3) - (winner.get("sp") as Vector3)
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	loser.call("brawl_hit", winner, 1.4 if kind == 0 else 2.2, dir, 18.0, 1.0)
	winner.set("_pursue", loser)
	winner.set("_pursue_t", 1.5)
	if randf() < 0.7 and winner.has_method("_pick_pursuit"):
		var pc: Dictionary = winner.call("_pick_pursuit")
		if not pc.is_empty():
			winner.call("_begin_step", pc, true)


func _cl_end() -> void:
	_cl_drop_fx(false)
	_cl_foe = null
	if mode == M.CLASH:
		_pose_to("f_idle")
		_set_mode(M.DUEL if _foe_ok() else M.SEEK)
		_think = randf_range(0.2, 0.5)


func _cl_abort() -> void:
	var o := _cl_foe
	_cl_end()
	if o != null and is_instance_valid(o) and o.get("_cl_foe") == self:
		o.call("_cl_end")


func _cl_drop_fx(_win: bool) -> void:
	if _cfx != null and is_instance_valid(_cfx):
		_cfx.call("abort")
	_cfx = null


## 受身：被打飞的半路稳住、闪开（不吃追击）
func _tech() -> void:
	if fx_d < 80.0:
		Vfx.shockwave(center(), Vector3.UP, qi, 1.0)
	_kv = Vector3.ZERO
	var side := Basis(Vector3.UP, randf() * TAU) * Vector3.FORWARD
	sp += side * 4.0
	if not flyer:
		sp.y = _ground_y()
	_pose_to("f_idle")
	_set_mode(M.DUEL if _foe_ok() else M.SEEK)
	_think = randf_range(0.15, 0.35)
	var sd: Dictionary = director.get("stat")
	sd["tech"] = int(sd.get("tech", 0)) + 1


func _tick_guard(dt: float) -> void:
	if foe != null and _foe_ok():
		var c := _foe_center()
		_hover(dt, sp, _yaw_of(c - sp))
	else:
		_hover(dt, sp, 0.0)
	# 护体挡下了一下：护体一收立刻反击（格挡反击）
	if _counter != null and _mt > 0.12:
		var src := _counter
		_counter = null
		if is_instance_valid(src) and src.is_inside_tree() and (not src.has_method("is_alive") or bool(src.call("is_alive"))):
			var cc := _hclip("m1b") if randf() < 0.5 else _hclip("hv_up")
			if not cc.is_empty():
				foe = src
				var sd: Dictionary = director.get("stat")
				sd["counter"] = int(sd.get("counter", 0)) + 1
				if src.global_position.distance_to(sp) < 5.0:
					_start_clip(cc, src)
				else:
					_begin_step(cc, true)
				return
	if _mt >= _guard_t:
		_pose_to("f_idle")
		_set_mode(M.DUEL if _foe_ok() else M.SEEK)


## 别的 AI 打中了我（它那边片段里的一下）
func brawl_hit(src: Node3D, units: float, dir: Vector3, kb: float, lift: float, fin := false) -> void:
	if mode == M.DEAD or mode == M.GONE or mode == M.ENTER:
		return
	var rk := 1.0
	if src != null and src.get("realm_idx") != null:
		rk = clampf(1.0 + 0.12 * float(int(src.get("realm_idx")) - realm_idx), 0.55, 1.6)
	_take(src, units * PTS_PER_UNIT * rk, dir, kb, lift, fin)


func _take(src: Node3D, pts: float, dir: Vector3, kb: float, lift: float, fin := false) -> void:
	_last_hit_by = src
	var on_mob: bool = hunter and _foe_ok() and foe != director.get("player") and not (director.get("fighters") as Array).has(foe)
	var swap := 0.35
	if hunter:
		swap = 0.06 if on_mob else 0.15      # 猎妖的：被修士打了多半也不回头
	if foe == null or not _foe_ok() or (src != null and randf() < swap):
		foe = src      # 谁打我我打谁（猎妖的正杀着野兽，多半不回头）
	if mode == M.CLASH:
		_cl_abort()      # 拼招拼到一半被旁人打了：散掉
	var guarded := mode == M.GUARD and not fin
	if guarded:
		pts *= 0.2
		if fx_d < 70.0:
			Vfx.blade_clash(center() + dir * -0.5, -dir, 0.7)
			Vfx.space_ring(center(), 1.1, qi, 0.32, 0.03)
		if src != null and src != player and _counter == null and randf() < 0.5:
			_counter = src
	hp -= pts
	_flash = 1.0
	meter = minf(meter + pts * 0.9, 100.0)
	if hp <= 0.0:
		hp = 0.0
		_die(src, dir, kb)
		return
	if guarded:
		_kv = dir * clampf(kb * 0.3, 1.0, 5.0)
		return
	if mode == M.CAST:
		var act := str(_clip.get("act", ""))
		if act == "fin" or act == "awaken" or act == "eat":
			return      # 霸体
		# 拳脚 / 飞剑连发挨了拳脚就被打断（拼的是谁先打到）；技能大多带霸体，轻击打不断
		var light := kb < 9.0 and lift <= 0.0
		var armor := 0.15 if (_clip_hero and (MELEE_ACTS.has(act) or SHOT_ACTS.has(act))) else 0.7
		if light and randf() < armor:
			return
		_clip = {}
		_pursue = null
	var heavy := kb > 9.0 or lift > 0.0 or fin
	_kv = dir * clampf(kb * (1.5 if heavy else 1.0), 2.0, 34.0)
	if heavy:
		_kv.y += 6.0
		_set_mode(M.BLOWN)
		_spin = randf_range(-9.0, 9.0)
		_pose_to("f_blown")
	else:
		_set_mode(M.HURT)
		_pose_to("f_hurt" if (_pn % 2) == 0 else "f_hurt2")


func _tick_hurt(dt: float) -> void:
	var dur := 0.85 if mode == M.BLOWN else 0.38
	sp += _kv * dt
	_kv = _kv.lerp(Vector3.ZERO, 1.0 - exp(-(2.2 if mode == M.BLOWN else 6.0) * dt))
	if not flyer:
		if sp.y > _ground_y():
			_kv.y -= 30.0 * dt
		sp.y = maxf(sp.y, _ground_y())
	else:
		sp.y = maxf(sp.y, 0.8)
	sv = _kv
	if _mt >= dur:
		_pose_to("f_idle")
		_set_mode(M.DUEL if _foe_ok() else M.SEEK)
		_think = randf_range(0.15, 0.5)


func _die(src: Node3D, dir: Vector3, kb: float) -> void:
	_clip = {}
	awake_t = 0.0
	awaken_stop()
	_set_mode(M.DEAD)
	_kv = dir * clampf(kb * 1.6, 10.0, 30.0) + Vector3.UP * 8.0
	_pose_to("f_blown")
	if fx_d < 120.0:
		QiFx.burst(center(), qi, 1.0)
		Vfx.ribbon_burst(center(), Vector3.UP, qi, 10, 9.0, 160.0, 0.5)
	if src != null and src.has_method("on_kill"):
		src.call("on_kill", self)
	director.call("on_death", self, src)


func _tick_dead(dt: float) -> void:
	_kv.y -= 26.0 * dt
	sp += _kv * dt
	_kv.x = lerpf(_kv.x, 0.0, 1.0 - exp(-1.5 * dt))
	_kv.z = lerpf(_kv.z, 0.0, 1.0 - exp(-1.5 * dt))
	if sp.y <= _ground_y():
		sp.y = _ground_y()
		if _kv.y < -6.0 and fx_d < 100.0:
			Vfx.dun_slam(Vector3(sp.x, _ground_y(), sp.z), qi, 0.8)
		_kv = Vector3.ZERO
	sv = _kv
	if _mt > 1.6:
		if fx_d < 120.0:
			Vfx.ribbon_burst(center(), Vector3.UP, qi.lerp(Color.WHITE, 0.3), 8, 6.0, 120.0, 0.4)
		_set_mode(M.GONE)
		_respawn = randf_range(1.5, 3.5)      # 5~9 秒时倒得比回来的快，十几秒后场上只剩一半人
		visible = false


## 我打死了谁 / 斩了野兽：修为涨，够了升层 / 破境
func on_kill(_who: Node3D) -> void:
	kills += 1
	gain_xp(55.0)


func gain_xp(v: float) -> void:
	xp += v
	if xp < 100.0:
		return
	xp -= 100.0
	var top := (realm_idx + 1) * LV_PER_REALM
	if lv < top:
		lv += 1
		director.call("pop_text", self, "升层 · 第%d层" % maxi(lv - realm_idx * LV_PER_REALM, 1), Color(0.75, 0.95, 1.0))
	elif realm_idx < Realm.count() - 1:
		realm_idx += 1
		lv += 1
		qi = Realm.line_color(Realm.LIST[realm_idx])
		hero.set_look(realm_idx)
		director.call("pop_text", self, "突破 · %s期" % str(Realm.LIST[realm_idx]["name"]), Color(1.0, 0.85, 0.45))
		if fx_d < 120.0:
			QiFx.burst(center(), qi, 1.3)
			Vfx.shockwave(center(), Vector3.UP, qi, 2.2)
	_refresh()


# ====================================================================
# 主角打过来（目标接口）
# ====================================================================

func is_alive() -> bool:
	return hp > 0.0 and mode != M.DEAD and mode != M.GONE and mode != M.ENTER


func is_player() -> bool:
	return true


func air_hit(attacker: Node3D, info: Dictionary) -> int:
	return _from_player(attacker, info, false)


func receive_hit(attacker: Node3D, info: Dictionary) -> int:
	return _from_player(attacker, info, true)


func _from_player(attacker: Node3D, info: Dictionary, ranged: bool) -> int:
	if not is_alive():
		return -1
	var base := maxf(player.hero_base(), 1.0) if player != null else 1.0
	var units := float(info.get("dmg", 8.0)) / base
	var rk := clampf(1.0 + 0.12 * float((player.realm_idx if player != null else 0) - realm_idx), 0.55, 1.6)
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var lk: Variant = info.get("launch", "")
	var lift := 1.0 if (lk is String and ["fwd", "up", "down"].has(lk)) else 0.0
	var pts := units * PTS_PER_UNIT * rk
	if player != null:
		Vfx.damage_number(center() + Vector3(0.0, 0.9, 0.0), EnemyDummy.shown_dmg(self, float(info.get("dmg", 8.0))),
				Color(1.0, 0.85, 0.5) if bool(info.get("heavy", false)) else Color.WHITE)
	var was_guard := mode == M.GUARD
	_take(attacker, pts, dir, float(info.get("kb", 3.0)) * (0.6 if ranged else 1.0), lift)
	if attacker == player:
		foe = player
		director.call("note_player_hit", self)
	return 1 if was_guard else 0


func hp_ratio() -> float:
	return hp / 100.0


func velocity() -> Vector3:
	return sv


func is_airborne() -> bool:
	return sp.y > 0.6


func is_launched() -> bool:
	return mode == M.BLOWN


func protected() -> bool:
	return false


# ====================================================================
# 遁光（高速赶路时拖在身后的一道光）
# ====================================================================

func _tick_streak() -> void:
	var spd := sv.length()
	var want := 0.0
	if lod <= 2 and (mode == M.CHASE or mode == M.ENTER or mode == M.STEP) and spd > 20.0:
		want = clampf((spd - 20.0) / 30.0, 0.0, 1.0)
	_sk_w = lerpf(_sk_w, want, 0.25)
	if _sk_w < 0.03:
		if _streak.visible:
			_streak.visible = false
		return
	var cam3 := get_viewport().get_camera_3d()
	if cam3 == null:
		return
	var vdir := sv / maxf(spd, 0.01)
	var length := clampf(spd * 0.22, 2.0, 16.0) * _sk_w
	var head := sp + Vector3(0.0, BODY_Y, 0.0)
	var mid := head - vdir * length * 0.5
	var to_cam := (cam3.global_position - mid).normalized()
	var side := vdir.cross(to_cam)
	if side.length_squared() < 1e-4:
		side = Vector3.RIGHT
	side = side.normalized()
	var w := 0.9 * (0.6 + 0.4 * _sk_w)
	var nrm := side.cross(vdir).normalized()
	_streak.global_transform = Transform3D(Basis(side * w, vdir * length, nrm), mid)
	_streak.visible = true
