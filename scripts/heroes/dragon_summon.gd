extends "res://scripts/combat/combatant.gd"
## 召出的飞龙（2026-11-30 化龙三期 §四，设计 _tasks/fruit/DESIGN3.md，工作者 S）：化龙平时的 R「召龙」。
## 身后窜出一条 15 米的半透明灵体龙（小于驭龙的 22 米；和龙魂同一套外观、更亮），在召唤者身边 35 米里自己找目标打一段时间：
##   dur = 6 + 0.3 × (熟练 Lv − 1) 秒（Lv30 ≈ 14.7 秒），到点飞回来、缩小化进身边的龙魂（化龙已经结束 = 在人身边散掉）。
##   索敌：CombatRegistry.pick_target 按类别优先级 灵宠 → 玩家（别队 / 擂台对手 / 陪练）→ 野怪，同类取最近；目标没了 / 出圈就换，
##         打着野怪时冒出来更高优先级的（玩家 / 灵宠）也换过去。
##   攻击：每 1.2 ~ 1.8 秒一下，冲撞穿过（沿途都挨）/ 扑咬 / 甩尾 / 一小口龙息；伤害 = 原召龙的 1.6 单位按整段摊（每一下 1.6 × 1.5 / dur），
##         走召唤者 kit 的 _hit_one（熟练倍率、PvP 封顶照旧；打真人照常走 remote_player → net._hit）。
##   血量：HP_U（7 个招式单位，同境界大约够别的玩家集中打 3 ~ 5 秒）× (1 + 熟练加成的一半)；出手方按境界差 ×1.08^差 折算；
##         一下最多掉 HIT_CAP_U。被打后头顶出一条小血条（3 秒）；打光 → 烟散 + 碎光，召龙提前结束。
## 是 combatant.gd（kind = "summon"）：进 "combatants" 组；在别人那边（木偶）和他敌对时进 "combat_foes" 组 → Proj.targets 认 →
## 空战拳脚 / 技能 / 飞剑 / 法术 / 刀光……本机所有攻击都打得到它。
## 联机：召唤者本机模拟（权威），每 0.1 秒发一包状态（net.gd send_sum_state：位置 / 速度 / 阶段 / 动作 / 血量 / 最近 3 个事件），
##   别人那边按包建木偶（puppet = true）、延后 0.12 秒插值；木偶挨打 → 本机先画、net.send_sum_hit 发给召唤者扣血。
## 自检：tsb_show 的 fsum（--tsb-only=fsum）、双开 run_pair.py … --pvp-rules=fsum。
## 故意不写 class_name。

const SELF_PATH := "res://scripts/heroes/dragon_summon.gd"
const CR := preload("res://scripts/combat/combat_registry.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const CS := preload("res://scripts/combat_stats.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")

const LEN := 15.0             # 飞龙多长（米）：小于驭龙的 22 米
const GHOST := 0.4            # 灵体程度（龙魂同一套外观）
const GLOW := 2.4             # 边缘发光（龙魂 1.6：更亮）
const SOUL_LEN := 4.2         # 飞回来缩到多长再化进龙魂（= kit_dragon.SOUL_LEN）
const DUR0 := 6.0             # 存活：6 + 0.3 × (Lv − 1)
const DUR_LV := 0.3
const RANGE := 35.0           # 索敌圈（以召唤者为心）
const LEASH := 46.0           # 龙头离召唤者超过这么远就往回飞
const PRIORITY: Array[String] = ["pet", "player", "mob"]
const TOTAL_U := 1.6          # 整段的伤害单位（= 原召龙）
const GAP_LO := 1.2           # 两下之间（从上一下出手算）
const GAP_HI := 1.8
const GAP_AVG := 1.5
const FIRST_GAP := 0.6        # 窜出来之后多久出第一下
const HP_U := 7.0             # 血量（招式单位）
const HIT_CAP_U := 2.4        # 别人一下最多打掉这么多单位（≈ PvP 单下封顶 22 点 / 9）
const REALM_ADV := 1.08       # = CS.PVP_REALM_ADV
const EMERGE_T := 0.8         # 身后窜出 → 越过头顶往前
const RETURN_MAX := 2.4
const DIE_T := 0.55
const NET_DT := 0.1           # 状态包 10 次 / 秒
const NET_LAG := 0.15         # 木偶延后这么久插值（比包间隔多半帧：丢一包也还在插值）
const NET_STALE := 1.3        # 这么久没收到包：木偶散掉
const BAR_SHOW := 3.0
const BAR_W := 2.4
const BODY_R := 1.5           # 龙身粗（受击半径）
const MIN_H := 1.8            # 龙头离地最低
const WEAVE := 1.25           # 两下之间来回游的弧：正中方向左右各 ±72°
const PATROL_FWD := 8.0       # 没目标时在召唤者前方多远盘

enum Ph { EMERGE, HUNT, RETURN, DIE, GONE }
enum Act { STALK, PATROL, RAM, BITE, TAIL, BREATH }
## 事件（联机：每包带最近 3 个，木偶按序号补画）
const EV_EMERGE := 1
const EV_ROAR := 2
const EV_RAM := 3
const EV_RAM_END := 4
const EV_BITE := 5
const EV_TAIL := 6
const EV_BREATH := 7
const EV_MERGE := 8
const EV_DEATH := 9
const EV_HURT := 10

var puppet := false           # 别人召的（只画 + 挨打转发）
var player: Player = null     # 召唤者（本机主角）；木偶 / AI 主人时为空
var kit: Node = null          # 召唤者的 kit：_hit_one 带熟练倍率 / PvP 封顶
var net: Node = null
var sid := 0                  # 这条龙的编号（召唤者那边随机取）
var lv := 1
var dur := DUR0
var aw := false
var ai_on := true             # false = 只飞不打（自检）
var orbit_r := 7.5            # 没目标时在召唤者前方盘的半径 / 速度
var orbit_sp := 12.0
var owner_realm := 0
var serp: Node3D = null
var ph: int = Ph.EMERGE
var ph_t := 0.0
var hunt_t := 0.0
var act: int = Act.PATROL
var act_t := 0.0
var end_how := ""             # time / killed / owner / dismiss
var stat := {"targets": [], "hits": 0, "dealt_u": 0.0, "taken_u": 0.0, "hit_by": 0, "attacks": {}, "hunt": 0.0, "end": "", "merge_d": -1.0}

var _per_u := 0.4             # 每一下几个单位
var _sp := 0                  # 当前动作的小段
var _sp_t := 0.0
var _gap := 1.0               # 离下一下还有多久
var _last_act := -1
var _tgt: Variant = null      # Combatant 节点 / CombatRegistry.Ref
var _tgt_t := 0.0
var _head := Vector3.ZERO
var _hv := Vector3.ZERO
var _hdir := Vector3.FORWARD
var _orb_a := 0.0
var _orb_s := 1.0
var _p0 := Vector3.ZERO       # 窜出的路径
var _p1 := Vector3.ZERO
var _p2 := Vector3.ZERO
var _roared := false
var _ram_dir := Vector3.FORWARD
var _ram_len := 0.0
var _ram_went := 0.0
var _done: Array = []
var _hit_once := false
var _aim := Vector3.FORWARD
var _trail: Node = null
var _breath: Node3D = null
var _ev: Array = []
var _ev_seq := 0
var _net_t := 0.0
var _net_ph := Vector3.ZERO     # 上一包的龙头 / 时刻（算真实速度）
var _net_pt := -1.0
var _end_t := 0.0
var _end_fade := 0.3
var _bank := 0.0
var _glow_tw: Tween = null
var _bar_t := 0.0
var _bar: Node3D = null
var _bar_fg: MeshInstance3D = null
var _len_k := 1.0
var _near_c := Vector3.ZERO
var _near_f := -1
# 木偶
var _snaps: Array = []        # [召唤者发这一包的时刻, 头, 速度（真实时间）]
var _clk_off := INF           # 本机时钟 − 召唤者时钟（取最小）
var _clk_use := INF           # 渲染用的那个差（慢慢追 _clk_off）
var _lag := NET_LAG           # 木偶延后多久插值（按包间隔自适应）
var _lag_want := NET_LAG
var _gap_max := NET_DT
var _dbg_wall := -1.0
var _wall_prev := -1.0
var _dbg_wall_prev := 0.0
var _rx_t := 0.0
var _seen := 0
var _pred_hp := -1.0          # 木偶上本机先扣的血（等下一包追上）
var _pred_t := 0.0
var _gone_fx := false
var _hit_send_t := 0.0


# ---------- 生出来 ----------

## 召唤者本机：召一条（kit_dragon._summon_fire 调）。mastery_lv = 熟练等级，aw_look = 觉醒配色
static func spawn(p: Player, k: Node, mastery_lv: int, aw_look: bool) -> Node3D:
	if p == null or not is_instance_valid(p) or Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var s: Node3D = (load(SELF_PATH) as GDScript).new()
	s.call("_setup_owner", p, k, mastery_lv, aw_look)
	Vfx.root.add_child(s)
	s.call("_begin")
	return s


## 本机的 AI 主人（自检里扮「别人的飞龙」；以后 AI 修士 / 灵宠也可以用）：owner = 任意节点，team = 它的队伍
static func spawn_ai(owner: Node3D, team_id: int, mastery_lv: int, opts := {}) -> Node3D:
	if owner == null or not is_instance_valid(owner) or Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var s: Node3D = (load(SELF_PATH) as GDScript).new()
	s.set("owner_node", owner)
	s.set("team", team_id)
	s.set("lv", maxi(mastery_lv, 1))
	s.set("dur", float(opts.get("dur", DUR0 + DUR_LV * float(maxi(mastery_lv, 1) - 1))))
	s.set("ai_on", bool(opts.get("ai", true)))
	s.set("owner_realm", int(opts.get("realm", 0)))
	s.set("orbit_r", float(opts.get("orbit_r", 7.5)))
	s.set("orbit_sp", float(opts.get("orbit_sp", 12.0)))
	s.set("kind", "summon")
	s.set("display_name", "飞龙")
	s.set("sid", (randi() & 0x3fffffff) | 1)
	var hk := float(opts.get("hp_k", 1.0))
	s.set("max_hp", HP_U * hk)
	s.set("hp", HP_U * hk)
	s.set("_per_u", per_hit_u(float(s.get("dur"))))
	Vfx.root.add_child(s)
	s.call("set_foe", team_id != CR.my_team(s.get_tree()))
	s.call("_begin")
	return s


## 每一下几个单位：整段大约出手 (dur − FIRST_GAP) / GAP_AVG + 1 下，合计 TOTAL_U（单个目标；冲撞 / 甩尾扫到几个各挨一下）
static func per_hit_u(d: float) -> float:
	return TOTAL_U / (maxf(d - FIRST_GAP, 0.0) / GAP_AVG + 1.0)


func _setup_owner(p: Player, k: Node, mastery_lv: int, aw_look: bool) -> void:
	player = p
	owner_node = p
	kit = k
	lv = maxi(mastery_lv, 1)
	dur = DUR0 + DUR_LV * float(lv - 1)
	aw = aw_look
	kind = "summon"
	display_name = "飞龙"
	team = CR.team_of(p)
	owner_realm = p.realm_idx
	var nv: Variant = p.get_meta("net") if p.has_meta("net") else null
	if is_instance_valid(nv) and nv is Node and bool((nv as Node).get("active")):
		net = nv as Node
		owner_peer = int(net.get("my_id"))
	sid = (randi() & 0x3fffffff) | 1
	# 熟练只加一半（PvP 封顶那份 ×1.3 → 血 ×1.15）：Lv30 的龙同境界的人集中打也是 5 秒上下（实测 M1 连打 7 单位 ≈ 4.5 秒）
	var hk := 1.0
	if p.fruit != null and p.fruit.has_method("dmg_k"):
		hk = 1.0 + 0.5 * (float(p.fruit.call("dmg_k", true)) - 1.0)
	max_hp = HP_U * hk
	hp = max_hp
	_per_u = per_hit_u(dur)


func _ready() -> void:
	process_priority = 50          # 先于龙身（dragon_serpent 60）：这一帧喂的头位置当帧就推给着色器
	body_r = BODY_R
	serp = DragonBody.make_serpent(LEN)
	add_child(serp)
	serp.top_level = true
	if serp.has_method("set_saddle"):
		serp.call("set_saddle", false)
	_look()
	serp.set("swim", 0.75)
	_bar_build()


func _look() -> void:
	if serp == null or not is_instance_valid(serp):
		return
	if serp.has_method("set_look"):
		serp.call("set_look", aw, GHOST)
	var gc: Variant = serp.get("_ghost_c")
	if gc is ShaderMaterial:
		(gc as ShaderMaterial).set_shader_parameter("glow", GLOW + (0.3 if aw else 0.0))


func _exit_tree() -> void:
	_trail_stop()
	_breath_stop()


func _begin() -> void:
	var c := _owner_c()
	var f := _owner_fwd()
	var side := f.cross(Vector3.UP).normalized()
	# 身后窜出：从人身后偏左的地里冒出来 → 竖着窜到身后高处 → 越过头顶扎向前方
	_p0 = c - f * 2.8 - side * 1.2 + Vector3.DOWN * 1.6
	_p1 = c - f * 3.4 - side * 0.6 + Vector3.UP * 9.0
	_p2 = c + f * 10.0 + side * 1.5 + Vector3.UP * 5.0
	_head = _p0
	_hv = Vector3.UP * 10.0
	_hdir = Vector3.UP
	global_position = _head
	if serp != null and serp.has_method("reset"):
		serp.call("reset", _p0, Vector3.UP)
	if serp != null and serp.has_method("fade"):
		serp.call("set_alpha", 0.0)
		serp.call("fade", 1.0, 0.22, false)
	ph = Ph.EMERGE
	ph_t = 0.0
	_ev_add(EV_EMERGE, _p0, f)
	_fx_emerge(_p0, f, aw)
	stat["targets"] = []


# ---------- 召唤者 / 队伍 ----------

func _owner_ok() -> bool:
	if owner_node == null or not is_instance_valid(owner_node) or not owner_node.is_inside_tree():
		return false
	if player != null:
		if not is_instance_valid(player) or player.dead:
			return false
	return true


func _owner_c() -> Vector3:
	if owner_node == null or not is_instance_valid(owner_node):
		return _head
	if owner_node.has_method("center"):
		return owner_node.call("center")
	if owner_node.has_method("aim_point"):
		return owner_node.call("aim_point")
	return owner_node.global_position + Vector3.UP


func _owner_fwd() -> Vector3:
	if player != null and is_instance_valid(player):
		if player.air != null:
			return _flat(Basis(Vector3.UP, player.air.face_yaw) * Vector3.FORWARD)
		return player.cam.flat_forward()
	if owner_node != null and is_instance_valid(owner_node):
		return _flat(-owner_node.global_basis.z)
	return Vector3.FORWARD


static func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


static func _floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return -INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam == null:
		return -INF
	for c: Node in [cam, cam.get_parent()]:
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(p.x, p.z))
	return -INF


## 本机主角（木偶挨打时的出手方 / 离谁近）
func _local() -> Player:
	if player != null and is_instance_valid(player):
		return player
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player") as Player


# ---------- 战斗体接口 ----------

func is_alive() -> bool:
	return (ph == Ph.EMERGE or ph == Ph.HUNT or ph == Ph.RETURN) and hp > 0.0 and is_inside_tree() and not is_queued_for_deletion()


## 打它时瞄哪：龙身上离本机主角最近的一点（龙有 15 米长，打到哪一段都算；每帧算一次）
func center() -> Vector3:
	var f := Engine.get_process_frames()
	if f == _near_f:
		return _near_c
	_near_f = f
	_near_c = _head
	if serp == null or not is_instance_valid(serp) or not serp.has_method("body_point"):
		return _near_c
	var lp := _local()
	var ref := lp.center() if lp != null else _head
	var bd := INF
	for i in 7:
		var q: Vector3 = serp.call("body_point", 0.04 + 0.13 * float(i))
		var d := q.distance_squared_to(ref)
		if d < bd:
			bd = d
			_near_c = q
	return _near_c


func velocity() -> Vector3:
	return _hv


func state_name() -> String:
	return "召龙"


func hp_ratio() -> float:
	if puppet and _pred_hp >= 0.0:
		return clampf(minf(hp, _pred_hp) / maxf(max_hp, 1e-4), 0.0, 1.0)
	return clampf(hp / maxf(max_hp, 1e-4), 0.0, 1.0)


func chip_colors() -> Array:
	if aw:
		return [Color(1.0, 0.75, 0.3), Color(1.0, 0.5, 0.15), Color(1.0, 0.92, 0.6), Color(0.8, 0.3, 0.1)]
	return [Color(0.55, 0.85, 1.0), Color(0.3, 0.6, 0.95), Color(0.85, 0.95, 1.0), Color(0.2, 0.4, 0.8)]


func head_pos() -> Vector3:
	return _head


## 受击（本机的攻击打到它：AI 主人的 / 别人的木偶）。dmg = 出手方的原始伤害 → 按出手方境界的 base 折成招式单位
func _take(info: Dictionary, from: Node) -> int:
	if not is_alive() or not _foe:
		return -1      # 自己 / 队友的龙打不到
	var raw := float(info.get("dmg", 0.0))
	var u := _raw_to_u(raw, from)
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var heavy := bool(info.get("heavy", false))
	var c: Vector3 = info.get("contact", center())
	_hurt_fx(c, dir, heavy)
	var lp := _local()
	if lp != null and from == lp:
		Vfx.damage_number(c + Vector3.UP * 0.8, EnemyDummy.shown_dmg(self, raw), Color(1.0, 0.85, 0.5) if heavy else Color.WHITE)
	if puppet:
		# 别人的龙：本机先扣着画（血条 / 闪），发给召唤者结算
		_pred_hp = maxf((minf(hp, _pred_hp) if _pred_hp >= 0.0 else hp) - minf(u, HIT_CAP_U), 0.0)
		_pred_t = 0.8
		_bar_t = BAR_SHOW
		if net != null and is_instance_valid(net) and net.has_method("send_sum_hit"):
			net.call("send_sum_hit", owner_peer, sid, minf(u, HIT_CAP_U), dir, heavy)
		return 0
	apply_u(u, dir, heavy)
	return 0


## 出手方的原始伤害 → 招式单位（÷ 出手方境界的 base，再按境界差 ×1.08^差，同 PvP）
func _raw_to_u(raw: float, from: Node) -> float:
	var r := owner_realm
	if is_instance_valid(from) and from.get("realm_idx") != null:
		r = int(from.get("realm_idx"))
	else:
		var lp := _local()
		if lp != null:
			r = lp.realm_idx
	var dr := clampi(r - owner_realm, -4, 4)
	return raw / maxf(CS.base(r), 1e-4) * pow(REALM_ADV, float(dr))


## 召唤者这边扣血（本机挨打 / net._sum_hit 转过来的）：u = 招式单位
func apply_u(u: float, dir := Vector3.FORWARD, heavy := false) -> void:
	if not is_alive() or puppet:
		return
	var k := clampf(u, 0.0, HIT_CAP_U)
	hp = maxf(hp - k, 0.0)
	stat["taken_u"] = float(stat["taken_u"]) + k
	stat["hit_by"] = int(stat["hit_by"]) + 1
	_bar_t = BAR_SHOW
	_ev_add(EV_HURT, _head, dir)
	_glow_pulse()
	_hv += dir * (8.0 if heavy else 3.0)      # 被打得一偏
	if hp <= 0.0:
		_die("killed")


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if puppet:
		_puppet_tick(dt)
		_bar_tick(dt)
		return
	if ph == Ph.DIE or ph == Ph.GONE:
		# 收尾：淡完再多发几包（别人那边据此收掉木偶），然后释放
		_end_t += dt
		if ph == Ph.DIE and _end_t >= DIE_T:
			ph = Ph.GONE
		if _end_t >= _end_fade and serp != null and is_instance_valid(serp):
			serp.visible = false
		_bar_tick(dt)
		_net_tick(dt)
		if _end_t >= _end_fade + 0.5:
			queue_free()
		return
	if not _owner_ok():
		_die("owner")
		_net_tick(dt)
		return
	var cdt := Combat.cdt(dt)
	ph_t += cdt
	match ph:
		Ph.EMERGE:
			_emerge(cdt)
		Ph.HUNT:
			hunt_t += minf(dt, 0.1)      # 存活时长按真实时间（同化龙时长）；飞 / 出招按战斗时钟（顿帧时一起停）
			_hunt(cdt)
		Ph.RETURN:
			_return(cdt)
	global_position = _head
	_bar_tick(dt)
	_net_tick(dt)


func _drive() -> void:
	if serp == null or not is_instance_valid(serp):
		return
	var up := Vector3.UP
	var side := _hdir.cross(Vector3.UP)
	if side.length_squared() > 1e-4 and absf(_bank) > 0.01:
		up = (Vector3.UP - side.normalized() * _bank).normalized()      # 转弯往弯里侧倾
	serp.call("drive", _head, up)


## 往 goal 游：转向有上限（turn 弧度 / 秒）、速度往 speed 收（贴近了放慢）；不钻地
func _steer(goal: Vector3, speed: float, turn: float, dt: float, min_h := MIN_H) -> void:
	var to := goal - _head
	var dist := to.length()
	var want := to / dist if dist > 0.05 else _hdir
	var cur := _hv.normalized() if _hv.length_squared() > 0.25 else _hdir
	var ang := cur.angle_to(want)
	var stp := turn * dt
	var nd := want
	if ang > stp:
		var ax := cur.cross(want)
		if ax.length_squared() < 1e-6:
			ax = Vector3.UP if absf(cur.y) < 0.9 else Vector3.RIGHT
		nd = cur.rotated(ax.normalized(), stp).normalized()
	var want_sp := speed if dist > 3.0 else minf(speed, maxf(dist * 3.0, 2.0))
	var sp := move_toward(_hv.length(), want_sp, (60.0 if want_sp > _hv.length() else 45.0) * dt)
	if dt > 0.0:
		_bank = lerpf(_bank, clampf(cur.cross(nd).y / dt * 0.22, -0.5, 0.5), 1.0 - exp(-dt * 6.0))
	_hv = nd * sp
	_head += _hv * dt
	_hdir = nd
	var gy := _floor_at(_head)
	if gy > -1e8 and _head.y < gy + min_h:
		_head.y = move_toward(_head.y, gy + min_h, maxf(sp, 8.0) * dt * 1.5)
		if _hv.y < 0.0:
			_hv.y *= 0.3
	_drive()


func _emerge(dt: float) -> void:
	var u := clampf(ph_t / EMERGE_T, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 2.0)
	var prev := _head
	var q := 1.0 - e
	_head = _p0 * q * q + _p1 * 2.0 * q * e + _p2 * e * e
	if dt > 0.0:
		_hv = (_head - prev) / dt
		if _hv.length_squared() > 0.01:
			_hdir = _hv.normalized()
	_drive()
	if not _roared and u >= 0.5 and serp != null and is_instance_valid(serp):
		_roared = true
		var xf: Transform3D = serp.call("head_xf")
		_ev_add(EV_ROAR, xf.origin, -xf.basis.z)
		_fx_roar(xf.origin, -xf.basis.z, aw)
	if u >= 1.0:
		ph = Ph.HUNT
		ph_t = 0.0
		hunt_t = 0.0
		act = Act.PATROL
		_gap = FIRST_GAP
		_retarget(true)


# ---------- 自主作战 ----------

func _hunt(dt: float) -> void:
	stat["hunt"] = hunt_t
	if hunt_t >= dur:
		_return_begin("time")
		return
	_tgt_t -= dt
	if _tgt_t <= 0.0:
		_tgt_t = 0.3
		_retarget(false)
	var oc := _owner_c()
	if _head.distance_to(oc) > LEASH and act != Act.RAM:
		_end_act()
		_tgt = null
	match act:
		Act.STALK, Act.PATROL:
			_stalk(dt)
		Act.RAM:
			_ram(dt)
		Act.BITE:
			_bite(dt)
		Act.TAIL:
			_tail(dt)
		Act.BREATH:
			_breathe(dt)


func _tgt_ok() -> bool:
	if _tgt == null:
		return false
	if not CR._alive(_tgt) or CR.node_of(_tgt) == null:
		return false
	return CR._center(_tgt).distance_to(_owner_c()) <= RANGE + 6.0


func _tc() -> Vector3:
	return CR._center(_tgt) if _tgt_ok() else _owner_c()


## 挑目标：现在的没了 / 出圈就换；有比现在这个类别更优先的（打着野怪时来了玩家）也换
func _retarget(force: bool) -> void:
	if not ai_on:
		_tgt = null
		return
	var ok := _tgt_ok()
	if ok and not force and act != Act.STALK and act != Act.PATROL:
		return      # 正出着招：这一下打完再说
	var cand: Variant = CR.pick_target(self, PRIORITY, RANGE, _owner_c())
	if cand == null:
		if not ok:
			_tgt = null
		return
	var change := not ok or (CR.rank(cand, PRIORITY) < CR.rank(_tgt, PRIORITY))
	if change and CR.node_of(cand) != (CR.node_of(_tgt) if _tgt != null else null):
		_tgt = cand
		var nd := CR.node_of(cand)
		(stat["targets"] as Array).append("%s:%s" % [CR.get_kind(cand), str(nd.name) if nd != null else "?"])
		if act == Act.STALK or act == Act.PATROL:
			_stalk_enter()


func _stalk_enter() -> void:
	act = Act.STALK if _tgt_ok() else Act.PATROL
	var c := _tc() if act == Act.STALK else _owner_c() + _owner_fwd() * PATROL_FWD
	var base := _weave_base()
	var cur := atan2(_head.z - c.z, _head.x - c.x)
	# 接着现在的方位游（别一换状态就横穿过去）：反推摆动的相位
	_orb_a = asin(clampf(wrapf(cur - base, -PI, PI) / WEAVE, -1.0, 1.0))
	_orb_s = 1.0 if randf() < 0.5 else -1.0


## 游动弧的正中方向：有目标 = 目标在召唤者背后那一侧（龙在目标的远侧来回游，从召唤者 / 镜头这边看得见、不横在镜头前）；
## 没目标 = 召唤者前方
func _weave_base() -> float:
	var away := _owner_fwd()
	if act == Act.STALK and _tgt_ok():
		var d := _tc() - _owner_c()
		d.y = 0.0
		if d.length() > 2.5:
			away = d.normalized()
	return atan2(away.z, away.x)


func _end_act() -> void:
	_trail_stop()
	_breath_stop()
	_last_act = act
	act = Act.STALK if _tgt_ok() else Act.PATROL
	_stalk_enter()


## 两下之间：绕着目标游（10 ~ 12 米、高一点）；没有目标就在召唤者前方盘
func _stalk(dt: float) -> void:
	var has := _tgt_ok()
	if has and act == Act.PATROL:
		_stalk_enter()
	elif not has and act == Act.STALK:
		_stalk_enter()
	if has:
		# 在目标远侧一段弧上来回游（±WEAVE，半径 10 米、高一点）
		var tc := _tc()
		var r := 10.0
		_orb_a += dt * 0.95 * _orb_s
		var th := _weave_base() + sin(_orb_a) * WEAVE
		var goal := tc + Vector3(cos(th), 0.0, sin(th)) * r + Vector3.UP * (3.5 + sin(_orb_a * 1.7) * 1.2)
		_steer(goal, 18.0, 2.6, dt)
		_gap -= dt
		if _gap <= 0.0:
			_attack_begin()
	else:
		# 召唤者前方 PATROL_FWD 米处的一段弧上来回游
		var c := _owner_c() + _owner_fwd() * PATROL_FWD
		var r2 := orbit_r
		_orb_a += dt * (orbit_sp / maxf(r2 * WEAVE, 0.5)) * 0.8 * _orb_s
		var th2 := _weave_base() + sin(_orb_a) * WEAVE
		var goal2 := c + Vector3(cos(th2), 0.0, sin(th2)) * r2 + Vector3.UP * (4.5 + sin(_orb_a * 1.3))
		_steer(goal2, orbit_sp + 1.0, 2.2, dt)
		_gap = minf(_gap, 0.4)


func _attack_begin() -> void:
	var d := _head.distance_to(_tc())
	var w := {Act.RAM: 1.0, Act.BITE: 1.0, Act.TAIL: 0.8, Act.BREATH: 0.9}
	if d > 13.0:
		w[Act.BITE] = 0.5
		w[Act.TAIL] = 0.3
	else:
		w[Act.RAM] = 0.6
		w[Act.BREATH] = 0.5
	if w.has(_last_act):
		w[_last_act] = float(w[_last_act]) * 0.25
	var tot := 0.0
	for k: Variant in w.keys():
		tot += float(w[k])
	var r := randf() * tot
	var pick: int = Act.RAM
	for k: Variant in w.keys():
		r -= float(w[k])
		if r <= 0.0:
			pick = int(k)
			break
	act = pick
	act_t = 0.0
	_sp = 0
	_sp_t = 0.0
	_done = []
	_hit_once = false
	_gap = randf_range(GAP_LO, GAP_HI)
	var an: Dictionary = stat["attacks"]
	var nm := str(Act.keys()[int(pick)])
	an[nm] = int(an.get(nm, 0)) + 1


func _act_tick(dt: float) -> void:
	act_t += dt
	_sp_t += dt
	_gap -= dt


## 冲撞穿过：先昂首往上一提（0.3 秒）→ 甩过身朝目标直冲过去、穿过去再冲 7 米（沿途都挨，每人一下）
## 2026-11-30 用户报「飞龙缩成一团」：原来先往「远离目标」那边收、起冲那一下把速度方向直接掰到朝目标（掉头 140° 上下），
## 龙头顺着自己身子冲回去，整条龙叠成一团（龙身最小摊开度实测 0.06）。现在蓄力顺着原来的走向往上提，起冲时速度方向不掰，
## 头 0.35 秒内大转向（每秒 7 弧度 → 半径 3 米上下的一个甩身弧）再收到 0.9
func _ram(dt: float) -> void:
	_act_tick(dt)
	if _sp == 0 and not _tgt_ok():
		_end_act()
		return
	var tc := _tc()
	if _sp == 0:
		var fl := Vector3(_hdir.x, 0.0, _hdir.z)
		fl = fl.normalized() if fl.length_squared() > 1e-4 else _flat(tc - _head)
		_steer(_head + fl * 3.0 + Vector3.UP * 3.0, 9.0, 3.0, dt)
		if _sp_t >= 0.3:
			_sp = 1
			_sp_t = 0.0
			var tv := Vector3.ZERO
			var tn := CR.node_of(_tgt)
			if tn != null and tn.has_method("velocity"):
				var vv: Variant = tn.call("velocity")
				if vv is Vector3:
					tv = vv
			var aimp := tc + tv * 0.25
			_ram_dir = (aimp - _head).normalized() if (aimp - _head).length_squared() > 0.01 else _hdir
			# 穿过去再冲 7 米，但别冲到召唤者跟前（龙多半从目标远侧冲过来）：冲过头的那段停在召唤者前 4 米
			var over := 7.0
			var oc := _owner_c()
			var past := (oc - aimp).dot(_ram_dir)
			if past > 0.0 and ((oc - aimp) - _ram_dir * past).length() < 4.0:
				over = clampf(past - 4.0, 1.5, 7.0)
			# 甩身那段弧多走的路也算进去（转多大角 × 半径 3 米）
			var cur_d := _hv.normalized() if _hv.length_squared() > 0.25 else _hdir
			_ram_len = _head.distance_to(aimp) + over + cur_d.angle_to(_ram_dir) * 3.0
			_ram_went = 0.0
			_hv = cur_d * maxf(_hv.length(), 20.0)
			_ev_add(EV_RAM, _head, _ram_dir)
			_trail_start()
			_sfx("whoosh_fist", -2.0, 0.55)
			_sfx("boss_roar", -14.0, 1.5)
	else:
		var prev := _head
		var goal := _head + _ram_dir * 20.0
		if _tgt_ok() and _ram_went < _ram_len - 5.0:
			goal = goal.lerp(_tc(), 0.3)     # 冲的时候还稍微追一点（不是锁死）
		_steer(goal, 44.0, lerpf(7.0, 0.9, smoothstep(0.2, 0.4, _sp_t)), dt, 1.2)
		_ram_went += prev.distance_to(_head)
		_sweep(prev, _head, BODY_R + 1.1, _per_u, {"kb": 16.0, "stun": 0.5, "pstun": 0.4, "heavy": true, "ranged": false})
		if _ram_went >= _ram_len or _sp_t > 1.35:
			_ev_add(EV_RAM_END, _head, _hdir)
			_end_act()


## 扑咬：游到目标跟前 → 一扑（0.25 秒）→ 咬中（够得着才算）→ 往后上方一缩
func _bite(dt: float) -> void:
	_act_tick(dt)
	if not _tgt_ok():
		_end_act()      # 目标中途没了：收招（别冲着召唤者扑过去）
		return
	var tc := _tc()
	match _sp:
		0:
			var off := (_head - tc)
			off = off.normalized() if off.length_squared() > 0.01 else -_hdir
			_steer(tc + off * 4.5 + Vector3.UP * 1.0, 26.0, 3.8, dt)
			if _head.distance_to(tc) < 6.5 or _sp_t > 1.3:
				_sp = 1
				_sp_t = 0.0
				_sfx("whoosh_fist", -4.0, 0.8)
		1:
			_steer(tc, 32.0, 7.0, dt, 1.0)
			var r := CR._radius(_tgt) if _tgt != null else 0.0
			if _head.distance_to(tc) <= 2.2 + r or _sp_t > 0.28:
				var xf := _mouth_xf()
				if _tgt_ok() and xf.origin.distance_to(tc) <= 3.6 + r:
					_deal(_tgt, _per_u, {"kb": 9.0, "stun": 0.55, "pstun": 0.42, "heavy": false, "ranged": false}, tc, -xf.basis.z)
				_ev_add(EV_BITE, xf.origin, -xf.basis.z)
				_fx_bite(xf.origin, -xf.basis.z, aw)
				_sp = 2
				_sp_t = 0.0
		_:
			# 咬完顺势从目标头顶掠过去往上拔（原来往回缩 = 龙头顺着身子倒回去，会叠成一团）
			var fw := Vector3(_hdir.x, 0.0, _hdir.z)
			fw = fw.normalized() if fw.length_squared() > 1e-4 else _flat(tc - _head)
			_steer(_head + fw * 4.0 + Vector3.UP * 4.0, 16.0, 4.0, dt)
			if _sp_t > 0.35:
				_end_act()


## 甩尾：贴着目标绕半圈（身子缠过去），绕到一半一甩（目标周围 4 米都挨）
func _tail(dt: float) -> void:
	_act_tick(dt)
	if not _tgt_ok():
		_end_act()      # 目标中途没了：收招（别冲着召唤者扑过去）
		return
	var tc := _tc()
	if _sp == 0:
		var fl := Vector2(_head.x - tc.x, _head.z - tc.z)
		_orb_a = atan2(_head.z - tc.z, _head.x - tc.x)
		var goal := tc + Vector3(cos(_orb_a), 0.0, sin(_orb_a)) * 5.0 + Vector3.UP * 0.8
		_steer(goal, 26.0, 3.6, dt)
		if fl.length() < 7.5 or _sp_t > 1.3:
			_sp = 1
			_sp_t = 0.0
	else:
		_orb_a += dt * (27.0 / 5.0) * _orb_s
		var goal2 := tc + Vector3(cos(_orb_a), 0.0, sin(_orb_a)) * 5.0 + Vector3.UP * 0.6
		_steer(goal2, 27.0, 6.5, dt, 1.0)
		if not _hit_once and _sp_t >= 0.3:
			_hit_once = true
			var fw := _hdir
			var n := 0
			for c: Variant in _foes_near(tc, 4.2):
				var cc := CR._center(c)
				var d := cc - tc
				var dd := (d + fw * 0.5).normalized() if d.length_squared() > 0.01 else fw
				if _deal(c, _per_u, {"kb": 20.0, "stun": 0.55, "pstun": 0.45, "heavy": false, "ranged": false}, cc, dd) >= 0:
					n += 1
			_ev_add(EV_TAIL, tc, fw)
			_fx_tail(tc, fw, aw)
		if _sp_t > 0.62:
			_end_act()


## 一小口龙息：退到 9 米、悬停、对着目标喷 0.6 秒（两跳，各半下，沿火线贯穿）
func _breathe(dt: float) -> void:
	_act_tick(dt)
	if not _tgt_ok():
		_end_act()      # 目标中途没了：收招（别冲着召唤者扑过去）
		return
	var tc := _tc()
	if _sp == 0:
		# 站位在目标的侧面（相对召唤者）：火从侧面横着喷过去，不冲着召唤者 / 镜头喷
		var ot := _flat(tc - _owner_c(), _owner_fwd())
		var sd := ot.cross(Vector3.UP).normalized()
		if sd.dot(_head - tc) < 0.0:
			sd = -sd
		var spot := tc + (sd * 0.85 + ot * 0.5).normalized() * 9.0 + Vector3.UP * 3.5
		_steer(spot, 22.0, 3.0, dt)
		var d := _head.distance_to(tc)
		if (d > 6.0 and d < 12.5 and _head.distance_to(spot) < 4.5) or _sp_t > 1.3:
			_sp = 1
			_sp_t = 0.0
			_aim = (tc - _head).normalized() if (tc - _head).length_squared() > 0.01 else _hdir
			_ev_add(EV_BREATH, _mouth_xf().origin, _aim)
			_breath_start()
			_sfx("whoosh_fist", -3.0, 0.5)
			_sfx("fist_boom", -11.0, 0.6)
	else:
		var want := (tc - _head).normalized() if (tc - _head).length_squared() > 0.01 else _aim
		_aim = _aim.slerp(want, minf(dt * 4.0, 1.0)).normalized() if _aim.dot(want) < 0.9999 else want
		_hv = _hv.lerp(Vector3.ZERO, minf(dt * 6.0, 1.0))
		_head += _hv * dt
		_hdir = _aim
		if serp != null and is_instance_valid(serp) and serp.has_method("drive_facing"):
			serp.call("drive_facing", _head, _aim, Vector3.UP, 0.18, 0.08)
		else:
			_drive()
		if _sp_t >= 0.2 and not _hit_once:
			_hit_once = true
			_line(_mouth_xf().origin, _aim, 12.0, 1.8, _per_u * 0.5)
		if _sp_t >= 0.45 and not _done.has("t2"):
			_done.append("t2")
			_line(_mouth_xf().origin, _aim, 12.0, 1.8, _per_u * 0.5)
		if _sp_t > 0.68:
			_end_act()


func _mouth_xf() -> Transform3D:
	if serp != null and is_instance_valid(serp) and serp.has_method("head_xf"):
		return serp.call("head_xf")
	return Transform3D(Basis.looking_at(_hdir, Vector3.UP), _head)


# ---------- 判定 ----------

## 敌对的战斗体（pos 周围 r 米内）
func _foes_near(pos: Vector3, r: float) -> Array:
	if not is_inside_tree():
		return []
	return CR.query(get_tree(), pos, r, {"team_not": team, "skip": [self]})


## 龙头这一帧走过的一段（a → b）上、粗 w 的都挨一下（贯穿：_done 记着）
func _sweep(a: Vector3, b: Vector3, w: float, u: float, base: Dictionary) -> void:
	var seg := b - a
	var ln := seg.length()
	if ln < 1e-4:
		return
	var d := seg / ln
	for c: Variant in _foes_near((a + b) * 0.5, ln * 0.5 + w + 3.0):
		var nd := CR.node_of(c)
		if nd == null or _done.has(nd):
			continue
		var cc := CR._center(c)
		var along := clampf((cc - a).dot(d), 0.0, ln)
		if (cc - (a + d * along)).length() > w + CR._radius(c):
			continue
		_done.append(nd)
		_deal(c, u, base, cc, d)


## 一条线（龙息）：from 沿 dir 走 length、粗 width，线上的都挨一下
func _line(from: Vector3, dir: Vector3, length: float, width: float, u: float) -> void:
	var d := dir.normalized()
	for c: Variant in _foes_near(from + d * length * 0.5, length * 0.5 + width + 2.0):
		var cc := CR._center(c)
		var along := (cc - from).dot(d)
		if along < -1.0 or along > length + CR._radius(c):
			continue
		if ((cc - from) - d * along).length() > width + CR._radius(c):
			continue
		_deal(c, u, {"kb": 5.0, "stun": 0.35, "pstun": 0.3, "heavy": false, "ranged": true}, cc, d)


## 打一下：u 个招式单位。召唤者本机走 kit._hit_one（熟练倍率 / PvP 封顶 / 远端玩家走 _hit）；AI 主人走 Ref.receive_hit
func _deal(c: Variant, u: float, base: Dictionary, contact: Vector3, dir: Vector3) -> int:
	var e := CR.node_of(c)
	if e == null or not CR._alive(c):
		return -1
	var info := base.duplicate()
	info["dir"] = dir.normalized() if dir.length_squared() > 1e-6 else _hdir
	info["contact"] = contact - info["dir"] * minf(CR._radius(c), 0.8)
	info["launch"] = ""
	info["dragon"] = true
	info["sum"] = sid
	var res := -1
	if player != null and is_instance_valid(player):
		info["dmg"] = player.air._base() * u
		if kit != null and is_instance_valid(kit) and kit.has_method("_hit_one"):
			res = int(kit.call("_hit_one", e, info))
		elif e.has_method("air_hit"):
			res = int(e.call("air_hit", player, info))
	else:
		var lp := _local()
		info["dmg"] = CS.base(lp.realm_idx if lp != null else owner_realm) * u
		if c is CR.Ref:
			res = (c as CR.Ref).receive_hit(info, self)
		elif e.has_method("receive_hit"):
			res = int(e.call("receive_hit", info, self))
	if res >= 0:
		stat["hits"] = int(stat["hits"]) + 1
		stat["dealt_u"] = float(stat["dealt_u"]) + u
		_hit_fx(info["contact"], info["dir"], bool(base.get("heavy", false)))
		if player != null and is_instance_valid(player) and player.cam != null and player.center().distance_to(contact) < 30.0:
			player.cam.add_trauma(0.08)
	return res


# ---------- 收尾 ----------

func _return_begin(how: String) -> void:
	_trail_stop()
	_breath_stop()
	end_how = how
	stat["end"] = how
	ph = Ph.RETURN
	ph_t = 0.0
	act = Act.PATROL


## 化龙还在：龙魂在哪就飞到哪（kit_dragon 的 _soul）；化龙结束了：人肩上
func _soul_node() -> Node3D:
	if kit == null or not is_instance_valid(kit) or player == null or not is_instance_valid(player):
		return null
	var fr: Variant = player.fruit
	if fr == null or not bool((fr as Node).get("active")):
		return null
	var s: Variant = kit.get("_soul")
	if is_instance_valid(s) and s is Node3D and (s as Node3D).is_visible_in_tree():
		return s as Node3D
	return null


func _return(dt: float) -> void:
	var sn := _soul_node()
	var goal := _owner_c() + Vector3.UP * 1.2
	if sn != null and sn.has_method("head_xf"):
		goal = (sn.call("head_xf") as Transform3D).origin
	var d := _head.distance_to(goal)
	_steer(goal, clampf(d * 2.2, 14.0, 36.0), 5.0, dt, 0.6)
	# 越近越小：到跟前缩成龙魂那么长
	_len_k = clampf((d - 2.0) / 16.0, 0.0, 1.0)
	if serp != null and is_instance_valid(serp):
		serp.set("length_m", lerpf(SOUL_LEN, LEN, _len_k))
	if d < 2.2 or ph_t > RETURN_MAX:
		stat["merge_d"] = d
		stat["merge_soul"] = sn != null
		_ev_add(EV_MERGE, _head, _hdir)
		_fx_merge(_head, aw)
		if sn != null and sn.has_method("flash"):
			sn.call("flash", 1.0, 0.35)
		ph = Ph.GONE
		_finish(0.25)


func _die(how: String) -> void:
	if ph == Ph.DIE or ph == Ph.GONE:
		return
	_trail_stop()
	_breath_stop()
	end_how = how
	stat["end"] = how
	stat["hunt"] = hunt_t
	ph = Ph.DIE
	ph_t = 0.0
	_ev_add(EV_DEATH, _head, _hdir)
	_fx_death(serp, _head, aw)
	_finish(DIE_T)


## 召唤者那边提前收（化龙被打断 / 换英雄 / 复位）：直接散掉
func dismiss() -> void:
	if ph == Ph.GONE or ph == Ph.DIE:
		return
	_die("dismiss")


## 淡掉（fade 秒），之后 _process 再发几包收尾的状态、释放
func _finish(fade: float) -> void:
	_trail_stop()
	_breath_stop()
	set_foe(false)
	_end_t = 0.0
	_end_fade = fade
	if serp != null and is_instance_valid(serp) and serp.has_method("fade"):
		serp.call("fade", 0.0, fade, false)


func alive_or_coming() -> bool:
	return ph != Ph.GONE and ph != Ph.DIE


# ---------- 血条（受击后 3 秒）----------

func _bar_build() -> void:
	_bar = Node3D.new()
	_bar.name = "SumBar"
	_bar.top_level = true
	add_child(_bar)
	for k in 2:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(BAR_W + (0.12 if k == 0 else 0.0), 0.2 if k == 0 else 0.12)
		if k == 1:
			qm.center_offset = Vector3(BAR_W * 0.5, 0.0, 0.0)
		mi.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.05, 0.07, 0.12, 0.8) if k == 0 else (Color(1.0, 0.62, 0.22) if aw else Color(0.45, 0.85, 1.0))
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if k == 0 else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.no_depth_test = true
		m.render_priority = 3 + k
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bar.add_child(mi)
		if k == 1:
			_bar_fg = mi
	_bar.visible = false


func _bar_tick(dt: float) -> void:
	if _bar == null:
		return
	_bar_t = maxf(_bar_t - dt, 0.0)
	_pred_t = maxf(_pred_t - dt, 0.0)
	if _pred_t <= 0.0:
		_pred_hp = -1.0
	var show := _bar_t > 0.0 and is_alive() and serp != null and is_instance_valid(serp)
	_bar.visible = show
	if not show:
		return
	var top: Vector3 = serp.call("head_top") if serp.has_method("head_top") else _head
	var cam := get_viewport().get_camera_3d()
	var right := cam.global_basis.x if cam != null else Vector3.RIGHT
	var pos := top + Vector3.UP * 1.3
	_bar.global_position = pos
	if _bar_fg != null:
		_bar_fg.global_position = pos - right * BAR_W * 0.5
		_bar_fg.scale = Vector3(maxf(hp_ratio(), 0.001), 1.0, 1.0)


# ---------- 联机：召唤者发状态 ----------

func _ev_add(kind_i: int, pos: Vector3, dir: Vector3) -> void:
	_ev_seq += 1
	_ev.append([_ev_seq, kind_i, pos, dir])
	if _ev.size() > 3:
		_ev.pop_front()


func _flags() -> int:
	return int(ph) | (8 if aw else 0) | (16 if _bar_t > 0.0 else 0) | (int(act) << 5)


func _net_tick(dt: float) -> void:
	if net == null or not is_instance_valid(net) or not net.has_method("send_sum_state"):
		return
	_net_t -= dt
	if _net_t > 0.0:
		return
	_net_t = NET_DT
	# 速度按真实时间算（两包之间龙头真走了多远）：帧率低时战斗时钟比真实时间慢，_hv 当插值的切线会冲过头
	var now := Time.get_ticks_usec() * 1e-6
	var v := _hv
	if _net_pt > 0.0 and now - _net_pt > 0.02:
		v = (_head - _net_ph) / (now - _net_pt)
	_net_ph = _head
	_net_pt = now
	net.call("send_sum_state", [sid, _head, v, _flags(), hp_ratio(), _ev.duplicate(true), lv, owner_realm, max_hp, now])


## 召唤者这边：别人打到了我的龙（net.gd 的 _sum_hit 转过来）
static func net_hit(nt: Node, from: int, sum_id: int, u: float, dir: Vector3, heavy: bool) -> void:
	if nt == null or not nt.is_inside_tree():
		return
	if nt.has_method("is_mate") and bool(nt.call("is_mate", from)):
		return
	for n: Node in nt.get_tree().get_nodes_in_group(GROUP):
		if is_instance_valid(n) and not bool(n.get("puppet")) and int(n.get("sid")) == sum_id and n.has_method("apply_u"):
			n.call("apply_u", clampf(u, 0.0, HIT_CAP_U), dir, heavy)
			return


## 别人那边：某个编号的木偶（没有 = null）
static func puppet_of(tree: SceneTree, peer: int, sum_id: int) -> Node3D:
	if tree == null:
		return null
	for n: Node in tree.get_nodes_in_group(GROUP):
		if is_instance_valid(n) and bool(n.get("puppet")) and int(n.get("owner_peer")) == peer and int(n.get("sid")) == sum_id:
			return n as Node3D
	return null


## 本机主角现在召着的龙（kit 管冷却 / 自检用；没有 = null）
static func active_of(p: Node) -> Node3D:
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return null
	for n: Node in p.get_tree().get_nodes_in_group(GROUP):
		if is_instance_valid(n) and not bool(n.get("puppet")) and n.get("player") == p and bool(n.call("alive_or_coming")):
			return n as Node3D
	return null


## 别人那边：收到一包状态（net.gd 的 _sum_state）。shift = 循环世界换像（net 按我的位置算好）
static func net_state(nt: Node, from: int, st: Array, shift: Vector3) -> void:
	if nt == null or not nt.is_inside_tree() or st.size() < 8:
		return
	var host: Variant = nt.get("raid")
	if not is_instance_valid(host) or not (host is Node3D):
		return
	var sum_id := int(st[0])
	var pp := puppet_of(nt.get_tree(), from, sum_id)
	var flags := int(st[3])
	if pp == null:
		if (flags & 7) >= Ph.DIE:
			return      # 已经在收尾的就不建了
		pp = (load(SELF_PATH) as GDScript).new()
		pp.set("puppet", true)
		pp.set("net", nt)
		pp.set("owner_peer", from)
		pp.set("sid", sum_id)
		pp.set("kind", "summon")
		pp.set("display_name", "飞龙")
		pp.set("aw", (flags & 8) != 0)
		pp.set("lv", int(st[6]))
		pp.set("owner_realm", int(st[7]))
		pp.set("max_hp", 1.0)
		pp.set("hp", 1.0)
		pp.set("ph", Ph.HUNT)
		(host as Node3D).add_child(pp)
		pp.call("_puppet_init", (st[1] as Vector3) + shift, st[2] as Vector3)
	pp.call("_puppet_push", st, shift)


func _puppet_init(h: Vector3, v: Vector3) -> void:
	_head = h
	_hv = v
	global_position = h
	_puppet_team()
	if serp != null and serp.has_method("reset"):
		serp.call("reset", h, v.normalized() if v.length_squared() > 0.01 else Vector3.UP)
	if serp != null and serp.has_method("fade"):
		serp.call("set_alpha", 0.0)
		serp.call("fade", 1.0, 0.2, false)


func _puppet_push(st: Array, shift: Vector3) -> void:
	_rx_t = 0.0
	var now := Time.get_ticks_usec() * 1e-6
	# 快照按召唤者那边的发包时刻记（收包时刻会扎堆：一帧里收到两三包时按收包时刻插值，龙会一跳一跳）；
	# 两边时钟的差取「到得最快的那一包」的差（延迟最小），每包放宽一点跟时钟漂移；渲染用的差在 _puppet_tick 里慢慢追过去（不跳）
	var ts := now
	if st.size() > 9 and (st[9] is float or st[9] is int):
		ts = float(st[9])
	var o := now - ts
	_clk_off = o if _clk_off > 1e8 else minf(o, _clk_off + 0.002)
	if _clk_use > 1e8:
		_clk_use = _clk_off
	if not _snaps.is_empty() and ts <= float(_snaps[_snaps.size() - 1][0]):
		return      # 乱序 / 重复的包
	if not _snaps.is_empty():
		# 包间隔（召唤者那边帧率低时 0.1 秒一包会拖成 0.2 多秒）：延后量按最近最长的间隔放宽，别插值到头了去外推再拽回来
		var gap := ts - float(_snaps[_snaps.size() - 1][0])
		_gap_max = maxf(gap, _gap_max * 0.97)
		_lag_want = clampf(_gap_max + 0.05, NET_LAG, 0.4)
	_snaps.append([ts, (st[1] as Vector3) + shift, st[2] as Vector3])
	if _snaps.size() > 10:
		_snaps.pop_front()
	var flags := int(st[3])
	var nph := flags & 7
	if st.size() > 8:
		max_hp = maxf(float(st[8]), 0.1)
	hp = clampf(float(st[4]), 0.0, 1.0) * max_hp
	if (flags & 16) != 0:
		_bar_t = maxf(_bar_t, 0.25)
	var naw := (flags & 8) != 0
	if naw != aw:
		aw = naw
		_look()
	act = (flags >> 5) & 7
	# 事件：按序号补画没画过的
	for e: Variant in (st[5] as Array):
		if not (e is Array) or (e as Array).size() < 4:
			continue
		var ea := e as Array
		if int(ea[0]) <= _seen:
			continue
		_seen = int(ea[0])
		_puppet_ev(int(ea[1]), (ea[2] as Vector3) + shift, ea[3] as Vector3)
	if nph >= Ph.DIE and ph != Ph.DIE and ph != Ph.GONE:
		_puppet_end(nph == Ph.DIE)
	if ph == Ph.HUNT:
		_puppet_team()      # 队伍可能变了（换队 / 名单晚到）


## 木偶的队伍：按收到它的那份联机的名单（大世界 / 擂台各一份）
func _puppet_team() -> void:
	var mine := 1
	var tm := 1000 + owner_peer
	if net != null and is_instance_valid(net):
		if net.has_method("my_team"):
			mine = int(net.call("my_team"))
		var pl: Variant = net.get("players")
		if pl is Dictionary and (pl as Dictionary).has(owner_peer):
			tm = int(((pl as Dictionary)[owner_peer] as Dictionary).get("team", tm))
	team = tm
	set_foe(tm != mine)


func _puppet_tick(dt: float) -> void:
	_rx_t += dt
	if ph == Ph.DIE or ph == Ph.GONE:
		return
	if _rx_t > NET_STALE:
		_puppet_end(false)
		return
	if _snaps.is_empty():
		return
	_clk_use = move_toward(_clk_use, _clk_off, dt * 0.08)
	_lag = move_toward(_lag, _lag_want, dt * (0.3 if _lag_want > _lag else 0.05))      # 放宽快、收紧慢（时间轴不跳）
	var rt := Time.get_ticks_usec() * 1e-6 - _clk_use - _lag      # 召唤者时钟上的渲染时刻
	var p := _head
	var last: Array = _snaps[_snaps.size() - 1]
	if rt >= float(last[0]):
		p = (last[1] as Vector3) + (last[2] as Vector3) * minf(rt - float(last[0]), 0.15)
		stat["extrap"] = int(stat.get("extrap", 0)) + 1
	else:
		var a: Array = _snaps[0]
		var b: Array = _snaps[0]
		for i in range(_snaps.size() - 1):
			if float(_snaps[i][0]) <= rt and float(_snaps[i + 1][0]) >= rt:
				a = _snaps[i]
				b = _snaps[i + 1]
				break
		var span := maxf(float(b[0]) - float(a[0]), 1e-3)
		var s := clampf((rt - float(a[0])) / span, 0.0, 1.0)
		var p0: Vector3 = a[1]
		var p1: Vector3 = b[1]
		var m0: Vector3 = (a[2] as Vector3) * span
		var m1: Vector3 = (b[2] as Vector3) * span
		var s2 := s * s
		var s3 := s2 * s
		p = p0 * (2.0 * s3 - 3.0 * s2 + 1.0) + m0 * (s3 - 2.0 * s2 + s) + p1 * (-2.0 * s3 + 3.0 * s2) + m1 * (s3 - s2)
	var prev := _head
	# 插值本身已经是平滑的，这里只抹掉外推→插值切换时的小错位：系数按真实经过的时间算（引擎的 dt 是平滑过的，
	# 截图 / 卡顿那几帧和真实时间对不上 —— 拿它算的话头会忽然追上好几米，看着一跳）
	var wnow := Time.get_ticks_usec() * 1e-6
	var wdt := clampf(wnow - _wall_prev, 0.0, 0.1) if _wall_prev > 0.0 else dt
	_wall_prev = wnow
	_head = _head.lerp(p, 1.0 - exp(-wdt * 40.0)) if prev.distance_to(p) < 25.0 else p
	if dt > 0.0:
		_hv = (_head - prev) / dt
		# 自检：木偶每帧走多快（按真实经过的时间：引擎的 dt 默认是平滑过的，截图卡一下时和真实时间对不上）；快过 70 米 / 秒（龙最快冲 44）记一次「跳」
		var wall := Time.get_ticks_usec() * 1e-6
		var vv := prev.distance_to(_head) / maxf(wall - _dbg_wall, 0.008) if _dbg_wall > 0.0 else 0.0
		_dbg_wall = wall
		stat["vmax"] = maxf(float(stat.get("vmax", 0.0)), vv)
		stat["frames"] = int(stat.get("frames", 0)) + 1
		if vv > 70.0:
			stat["jumps"] = int(stat.get("jumps", 0)) + 1
			if OS.get_cmdline_user_args().has("--sum-dbg") and int(stat["jumps"]) <= 12:
				var lst: Array = _snaps[_snaps.size() - 1]
				print("[sumdbg] 跳 %.2f 米 / %.3f 秒 · 目标点离上一帧 %.2f 米 · rt−最后一包 %+.3f · 快照 %d · 动作 %d · 时钟差 %.3f / %.3f · 延后 %.2f" % [
						prev.distance_to(_head), wall - (_dbg_wall_prev), prev.distance_to(p), rt - float(lst[0]), _snaps.size(), act, _clk_use, _clk_off, _lag])
		_dbg_wall_prev = wall
		if _hv.length_squared() > 0.25:
			_hdir = _hv.normalized()
	global_position = _head
	if act == Act.BREATH and _breath != null and is_instance_valid(_breath) and serp != null and is_instance_valid(serp) and serp.has_method("drive_facing"):
		serp.call("drive_facing", _head, _aim, Vector3.UP, 0.18, 0.08)
	else:
		_drive()


func _puppet_ev(k: int, pos: Vector3, dir: Vector3) -> void:
	match k:
		EV_EMERGE:
			_fx_emerge(pos, dir, aw)
		EV_ROAR:
			_fx_roar(pos, dir, aw)
		EV_RAM:
			_trail_start()
		EV_RAM_END:
			_trail_stop()
		EV_BITE:
			_fx_bite(pos, dir, aw)
		EV_TAIL:
			_fx_tail(pos, dir, aw)
		EV_BREATH:
			_aim = dir.normalized() if dir.length_squared() > 1e-6 else _hdir
			_breath_start()
		EV_HURT:
			if _pred_t <= 0.0:
				_hurt_fx(pos, dir, false)
		EV_MERGE:
			_fx_merge(pos, aw)
		EV_DEATH:
			_gone_fx = true
			_fx_death(serp, pos, aw)


func _puppet_end(killed: bool) -> void:
	_trail_stop()
	_breath_stop()
	if killed and not _gone_fx:
		_gone_fx = true
		_fx_death(serp, _head, aw)
	ph = Ph.DIE if killed else Ph.GONE
	set_foe(false)
	if serp != null and is_instance_valid(serp) and serp.has_method("fade"):
		serp.call("fade", 0.0, DIE_T if killed else 0.3, false)
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_callback(queue_free)


# ---------- 画面 ----------

func _sfx(nm: String, db: float, pitch: float) -> void:
	var lp := _local()
	if lp != null and lp.center().distance_to(_head) > 60.0:
		return
	Sfx.play(nm, db, pitch)


func _trail_start() -> void:
	_trail_stop()
	if serp != null and is_instance_valid(serp):
		_trail = DragonFx.charge_trail(serp, aw, 0.6, {"fire_s0": 0.62, "fire_k": 0.6, "ghost_k": 0.5, "warp": 0.012})


func _trail_stop() -> void:
	if _trail != null and is_instance_valid(_trail) and _trail.has_method("stop"):
		_trail.call("stop")
	_trail = null


func _breath_start() -> void:
	_breath_stop()
	if not DragonFx.ok():
		return
	var wr: WeakRef = weakref(self)
	var mf := func() -> Vector3:
		var me: Variant = wr.get_ref()
		return (me as Node).call("_mouth_xf").origin if is_instance_valid(me) else Vector3.ZERO
	var df := func() -> Vector3:
		var me: Variant = wr.get_ref()
		return (me as Node).get("_aim") if is_instance_valid(me) else Vector3.FORWARD
	_breath = DragonFx.breath(mf, df, aw, 0.62, 12.0, 1.3)


func _breath_stop() -> void:
	if _breath != null and is_instance_valid(_breath) and _breath.has_method("stop"):
		_breath.call("stop")
	_breath = null


static func _pal_col(a: bool) -> Color:
	return Color(1.0, 0.72, 0.25) if a else Color(0.45, 0.82, 1.0)


## 窜出：身后地里一圈波动 + 碎石 + 往上的细光
static func _fx_emerge(p0: Vector3, f: Vector3, a: bool) -> void:
	if not DragonFx.ok():
		return
	var col := _pal_col(a)
	var gy := _floor_at(p0)
	var g := Vector3(p0.x, gy if gy > -1e8 else p0.y + 1.0, p0.z)
	if absf(p0.y - g.y) < 5.0:
		QiFx.wave(g + Vector3.UP * 0.2, 5.0, col, 0.5, false, 0.045)
		Vfx.dust(g, 6 if Vfx.lite else 12, 5.0, 1.3)
	CgFx.ring_warp(g + Vector3.UP * 1.0, Vector3.UP, 2.6, col, 0.4, 0.04)
	Vfx.line_sparks(g + Vector3.UP * 0.5, Vector3.UP, Color.WHITE.lerp(col, 0.5), 8 if Vfx.lite else 16, 18.0, 30.0, 0.45)
	Vfx.glint(g + Vector3.UP * 1.0 - f * 0.3, Color.WHITE.lerp(col, 0.3), 1.6)


static func _fx_roar(mouth: Vector3, fwd: Vector3, a: bool) -> void:
	DragonFx.roar(mouth, fwd, a, 0.7, true)


static func _fx_bite(mouth: Vector3, dir: Vector3, a: bool) -> void:
	DragonFx.claw_hit(mouth + dir * 0.6, dir, a, true)
	Vfx.shockwave(mouth + dir * 0.4, dir, Color.WHITE.lerp(_pal_col(a), 0.4), 1.0)


static func _fx_tail(center_p: Vector3, fwd: Vector3, a: bool) -> void:
	var gy := _floor_at(center_p)
	if gy > -1e8 and center_p.y - gy < 3.0:
		DragonFx.tail_sweep(Vector3(center_p.x, gy, center_p.z), fwd, 4.6, a, 220.0)
	else:
		var side := fwd.cross(Vector3.UP)
		side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
		DragonFx.claw(center_p, fwd, (side + Vector3.DOWN * 0.3).normalized(), a, 1.7)
		CgFx.ring_warp(center_p, Vector3.UP, 4.2, _pal_col(a), 0.4, 0.04)


static func _fx_merge(pos: Vector3, a: bool) -> void:
	if not DragonFx.ok():
		return
	var col := _pal_col(a)
	Vfx.glint(pos, Color.WHITE.lerp(col, 0.3), 1.4)
	QiFx.wave(pos, 2.4, col, 0.4, true, 0.04)
	Vfx.line_sparks(pos, Vector3.UP, Color.WHITE.lerp(col, 0.5), 6 if Vfx.lite else 12, 8.0, 160.0, 0.4)


## 打光了：烟散 + 碎光（沿龙身几处冒一团淡烟、迸几颗亮片）
static func _fx_death(s: Node3D, pos: Vector3, a: bool) -> void:
	if not DragonFx.ok():
		return
	var col := _pal_col(a)
	var pts: Array = []
	if s != null and is_instance_valid(s) and s.has_method("body_point"):
		for i in 6:
			pts.append(s.call("body_point", 0.05 + 0.17 * float(i)))
	else:
		pts.append(pos)
	var lite := Vfx.lite
	var st := {"pts": pts}
	var tick := func(nd: Variant, _dt: float, _t: float) -> bool:
		for q: Variant in st["pts"]:
			for k in (2 if lite else 3):
				var o := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0))
				nd.puff((q as Vector3) + o * 0.9, o * randf_range(1.2, 2.8) + Vector3.UP * 1.4, randf_range(0.7, 1.0),
						0.9, 3.0, randf_range(0.6, 0.85), 1.0, 1.6, 1.4, 0.42)      # 淡、亮、大：散开的灵气，不是火团
		return false
	DragonFx._driver(a, tick)
	for q2: Variant in pts:
		Vfx.line_sparks(q2 as Vector3, Vector3.UP, Color.WHITE.lerp(col, 0.4), 4 if lite else 8, 9.0, 170.0, 0.5)
	for i in (3 if lite else 6):
		var q3: Vector3 = pts[i % pts.size()]
		Vfx.glint(q3 + Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 0.8), randf_range(-1.0, 1.0)), Color.WHITE.lerp(col, 0.25), 1.1)
	QiFx.wave(pos, 5.0, col, 0.5, false, 0.04)
	Sfx.play("ice_shatter", -6.0, 0.8)


func _hit_fx(c: Vector3, d: Vector3, heavy: bool) -> void:
	if not DragonFx.ok():
		return
	Vfx.hit(c, d, _pal_col(aw), 1.2 if heavy else 0.9)
	Vfx.space_ring(c, 1.6 if heavy else 1.2, _pal_col(aw), 0.3, 0.035)
	_sfx("punch", -6.0, 0.8 if heavy else 1.0)


## 挨打：接触点亮一下 + 龙身亮一下
func _hurt_fx(c: Vector3, d: Vector3, heavy: bool) -> void:
	_glow_pulse()
	if not DragonFx.ok():
		return
	Vfx.hit(c, d, Color.WHITE.lerp(_pal_col(aw), 0.4), 1.0 if heavy else 0.7)


## 灵体没有 flash：把边缘发光顶上去再落回来
func _glow_pulse() -> void:
	if serp == null or not is_instance_valid(serp):
		return
	var gc: Variant = serp.get("_ghost_c")
	if not (gc is ShaderMaterial):
		return
	var m := gc as ShaderMaterial
	var g0 := GLOW + (0.3 if aw else 0.0)
	if _glow_tw != null and _glow_tw.is_valid():
		_glow_tw.kill()
	m.set_shader_parameter("glow", g0 + 3.0)
	_glow_tw = create_tween()
	_glow_tw.tween_method(func(x: float) -> void: m.set_shader_parameter("glow", x), g0 + 3.0, g0, 0.22)


# ---------- 预热（kit_dragon.warm 调）----------

## 灵体龙（亮一号的发光）+ 头顶血条（同木桩那套材质）各画一份；holder 冻住画两帧后清掉
static func warm(holder: Node3D, at: Vector3, right: Vector3) -> void:
	if holder == null or not holder.is_inside_tree():
		return
	var s := DragonBody.make_serpent(5.0)
	holder.add_child(s)
	s.call("set_saddle", false)
	s.call("set_look", false, GHOST)
	var gc: Variant = s.get("_ghost_c")
	if gc is ShaderMaterial:
		(gc as ShaderMaterial).set_shader_parameter("glow", GLOW)
	s.call("reset", at + right * 2.0 + Vector3.UP * 0.6, right)
	for k in 2:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 0.12)
		if k == 1:
			qm.center_offset = Vector3(0.5, 0.0, 0.0)
		mi.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.05, 0.07, 0.12, 0.8) if k == 0 else Color(0.45, 0.85, 1.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if k == 0 else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.no_depth_test = true
		mi.material_override = m
		holder.add_child(mi)
		mi.global_position = at + Vector3.UP * 1.5 + right * float(k)
