extends Node
## 苍鸿（剑）M1 四段的编排器（2026-12-14 重做，设计见 _tasks/sword_m1/DESIGN.md）。
## 负责人给了参考视频，原话：「重构现在的剑武器战斗系统，动作跟特效设计要完美还原，我要重点还原角色 4 段连战的攻击方式……
## 第三段分散出来的飞剑攻击重点打磨，要分多段伤害，攻击前方目标，第四段的结尾也是，由于我们游戏可以空战，最后一段落地你可以自己发挥创意改造」。
##
## 一段一个本节点：按招式时钟（air_melee 的 _t，顿帧时一起停）到点放画面、判伤害、带着人走位。
##   一 · 起（双燕）   上撩 + 转身下劈，两道白热的斩线                          2 下
##   二 · 承（掠影）   拖着残影低身掠过去两道横扫，绕到侧后一记贯屏斜斩            3 下
##   三 · 转（万剑朝宗）后跃蜷身 → 一圈飞剑在身周凝出来、齐齐指向对手 → 逐柄射出去   飞剑每柄 1 下 + 御剑冲到的回旋斩 1 下
##   四 · 合（天坠归剑）上挑 → 腾空 → 头下脚上俯冲砸落 → 一圈剑雨钉下来 → 回旋斩归剑  上挑 1 + 砸落 1 + 剑雨每柄 1 + 回旋 1，随后剑痕引爆
## 空战里没有地面：四段砸落时离地近就真砸在地上（尘、裂纹）；离地远就在对手脚下展开一面剑阵光环，剑雨钉在剑阵上（「以阵为地」）。
##
## 本机（kit != null）：kit_canghong2 的 on_move_fx("m1x", "start") 建一个、_tick 里推它（step）、走位走 move_drive → drive。
## 别人机器上（kit == null）：remote_fx 收到 FX_M1 建一个，自己走表，只画不判。招式被打断时本机发 FX_M1X，那边把没放完的收掉。
## 伤害按「招式单位」写（kit.units），和老的四段一样随境界走；画面的轻重不改数值。
## 镜头（负责人 12-14 中途点名：「战斗的时候，镜头不要跟随玩家晃来晃去……招式不管怎么动，镜头不要跟着晃」；
## 12-16 定住的那版又被嫌不跟：「剑武器现在也不跟镜头了……跟拳武器统一一点，但是要做点优化，不要那么晃动」）：镜头稳稳地跟，来回的小位移抹平，
## 由 heroes/cam_glide.gd 管；这里不调跟位移绑定的推镜 / 变焦 / 速度线，只在打中的那一下震屏。故意不写 class_name。

const Fx := preload("res://scripts/heroes/cg_m1_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const FlyTrail := preload("res://scripts/fly_trail.gd")
const Moves := preload("res://scripts/air_moves.gd")
const Look := preload("res://scripts/weapon_skin/ws.gd")
const SkinFx := preload("res://scripts/weapon_skin/ws_stage.gd")

const SELF := "res://scripts/heroes/cg_m1.gd"
const GROUP := "cg_m1_show"
const FX_M1 := 51             # 一段开演：pos 出招的人，dir 朝目标，roll = 第几段 + 10 × 觉醒 + 100 × 贴地 + 1000 × 离目标几分米
const FX_M1X := 52            # 这一段被打断了：pos 出招的人

# ---- 时间轴（招式时钟，秒）。改这里的同时改 def_canghong.gd 里四招的 hit / chain / end ----
const S1_A := 0.09            # 一段：上撩（= 招式表的 hit，走 air_melee 的拳脚判定）
const S1_B := 0.24            # 转身下劈
const S2_A := 0.1             # 二段：第一道横扫（= hit）
const S2_B := 0.2             # 反手第二道
const S2_C := 0.36            # 贯屏斜斩
const S3_STAR := 0.1          # 三段：身前一颗四芒星
const S3_SPAWN := 0.13        # 飞剑开始一柄一柄凝出来
const S3_SPAWN_GAP := 0.013
const S3_ALIGN := 0.3         # 开始齐齐转向对手
const S3_FIRE := 0.4          # 第一柄射出去（= hit；真人对手有 0.4 秒看得见的前摇）
const S3_SPAN := 0.34         # 从第一柄到最后一柄射完
const S3_FLY := 0.07          # 一柄飞多久
const S3_RIDE := 0.78         # 御剑冲过去
const S3_SLASH := 0.9         # 冲到的回旋斩
const S4_A := 0.1             # 四段：上挑（= hit）
const S4_APEX := 0.36         # 升到顶
const S4_DIVE := 0.46         # 开始俯冲
const S4_HIT := 0.58          # 砸落
const S4_RAIN := 0.64         # 第一柄剑雨射下来
const S4_RAIN_SPAN := 0.28
const S4_RAIN_FLY := 0.08
const S4_FIN := 1.06          # 回旋斩
const S4_GJ := 0.2            # 回旋斩之后多久剑痕引爆
const S4_H := 3.8             # 腾空多高（米）。镜头上下只跟一半、还慢一拍（cam_glide.gd），再高人就出画面了

# ---- 伤害（招式单位）。四段合计 7.0；另有五道剑痕 = 归剑 1.5，一套 8.5。
# 实测一套连上顿帧约 4.2 秒 ≈ 2.0 单位每秒；老的四段是 2.0 + 归剑 1.0 = 3.0 单位 / 约 1.55 秒 ≈ 1.9 —— 按秒伤持平配的。
# 每段第一下（U1_A / U2_A）记在招式表的 dmg 里，其余合计写在表的 dmg_more —— 改这里要同时改 def_canghong.gd。
const U1_A := 0.4
const U1_B := 0.45
const U2_A := 0.3
const U2_B := 0.3
const U2_C := 0.65
const U3_VOLLEY := 1.7        # 飞剑齐射一共这么多，按柄数均分
const U3_SLASH := 0.8
const U4_A := 0.3
const U4_DIVE := 0.75
const U4_RAIN := 1.0          # 剑雨一共这么多，按柄数均分
const U4_FIN := 0.35
const SPLASH_K := 0.7         # 溅到旁边别的怪：打七折

var stage := 1
var aw := false
var skin := 0                 # 剑光外观（ws.gd 的画面号），只管颜色和刀光的样子
var mine := false             # 自己放的：刀光名额先给自己
var kit: Node = null          # 本机才有：判伤害 / 走位 / 镜头
var player: Player = null
var who: Node3D = null        # 出招的人（本机 = 主角；别人机器上 = 那个木偶，找不到就是 null）
var target: Node3D = null
var t := 0.0
var _move_id := ""
var _live := false            # 还挂在这一招上（本机）。false = 招式已经走了，剩下的只画
var _done := false
var _cues: Array = []         # [时刻, Callable, 里面有没有判定, 序号]
var _ci := 0
var _game_left := 0           # 还没到点的判定有几个（招式走的时候还有 = 被打断）
var _end_t := 1.0
var _origin := Vector3.ZERO   # 开演时人的腰
var _aim := Vector3.ZERO      # 目标的位置（没有目标 / 目标没了 = 最后记下的那个点）
var _fwd := Vector3.FORWARD   # 水平朝向（朝目标）
var _side := 1.0
var _swords: Array = []       # 飞剑，一柄一个字典（见 _add_sword）
var _n := 0
var _ground := false          # 四段：砸落的地方离地近（真砸在地上）
var _plane := Vector3.ZERO    # 四段：剑雨钉在哪个面上（地面 / 剑阵）的中心
var _p0 := Vector3.ZERO       # 开演时人的脚底
var _p1 := Vector3.INF
var _base4 := Vector3.INF
var _apex := Vector3.INF
var _ride_to := Vector3.INF
var _dir0 := Vector3.FORWARD
var _orbit := false
var _blocked_once := false
var _glow := false
var _bglow := false


static func volley_n(awake: bool, lite: bool) -> int:
	if lite:
		return 9 if awake else 8
	return 14 if awake else 12


static func rain_n(awake: bool, lite: bool) -> int:
	if lite:
		return 6
	return 10 if awake else 8


# ---------- 建 ----------

## 本机：id = 这一段的招式名（cg1 … / ca1 …）
func setup_local(k: Node, s: int, awake: bool, id: String) -> void:
	kit = k
	skin = Look.own_index()
	mine = true
	player = k.get("player") as Player
	who = player
	stage = clampi(s, 1, 4)
	aw = awake
	_move_id = id
	_live = true
	set_process(false)
	var air := player.air
	target = air.target if air._alive(air.target) else null
	_origin = player.center()
	_p0 = player.global_position
	_fwd = air._fwd()
	if target != null:
		_aim = Proj.aim_of(target)
		var d: Vector3 = air._flat(_aim - _origin)
		if d.length_squared() > 0.01:
			_fwd = d.normalized()
	else:
		_aim = _origin + _fwd * (9.0 if stage == 3 else 2.2)
	_side = float(k.get("_m1_side"))
	_plan_plane()
	_build()
	var d3 := _aim - _origin
	var dist := clampf(d3.length(), 0.0, 60.0)
	HeroFx.send(player, FX_M1, _origin, d3.normalized() if dist > 0.05 else _fwd,
			float(stage + (10 if aw else 0) + (100 if _ground else 0) + 1000 * int(dist * 10.0)) + Look.pack(skin, false))


## 别人机器上：只画
func setup_remote(s: int, awake: bool, w: Node3D, pos: Vector3, aim_pt: Vector3, ground: bool) -> void:
	stage = clampi(s, 1, 4)
	aw = awake
	who = w
	_origin = pos
	_p0 = pos - Vector3.UP
	_aim = aim_pt
	target = _near(aim_pt, 3.5)
	var d := aim_pt - pos
	d.y = 0.0
	_fwd = d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD
	_plan_plane()
	_ground = ground
	_build()


func _ready() -> void:
	add_to_group(GROUP)


func _process(dt: float) -> void:
	if kit == null:
		step(dt)


func _exit_tree() -> void:
	for s: Dictionary in _swords:
		_free_sword(s)


func _cue(at: float, fn: Callable, game := false) -> void:
	_cues.append([at, fn, game, _cues.size()])


func _build() -> void:
	match stage:
		1:
			_build1()
		2:
			_build2()
		3:
			_build3()
		4:
			_build4()
	_cues.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[3]) < int(b[3])))
	for c: Array in _cues:
		if bool(c[2]):
			_game_left += 1
	_end_t = (float(_cues[_cues.size() - 1][0]) if not _cues.is_empty() else 0.0) + 1.3


# ---------- 推进 ----------

## 本机由 kit._tick 调（排在 air.tick 之后：_t 是这一帧的）；别人机器上 _process 自己调
func step(dt: float) -> void:
	if _done:
		return
	if _live:
		var air := player.air
		if air.state != air.A.ATTACK or air.move_id != _move_id:
			leave()
			if _done:
				return
		else:
			t = air._t
	if not _live:
		t += dt * (Combat.time_scale() if kit != null else 1.0)
	while _ci < _cues.size() and t >= float(_cues[_ci][0]):
		var c: Array = _cues[_ci]
		_ci += 1
		if bool(c[2]):
			_game_left -= 1
		(c[1] as Callable).call()
		if _done:
			return
	_update_swords()
	_update_blade()
	if t >= _end_t:
		_finish()


## 招式走了（接了下一段 / 收招 / 被打断 / 自己取消）。判定还没放完 = 中途断的：没射出去的剑散掉
func leave() -> void:
	if not _live:
		return
	_live = false
	_blade_glow(false)
	if _glow and is_instance_valid(player):
		player.hero.set_glow(0.0, Color.WHITE)
		_glow = false
	if is_instance_valid(player):
		FlyTrail.stop(player)
	if _game_left > 0:
		abort(true)


func abort(tell := false) -> void:
	if _done:
		return
	_done = true
	_live = false
	if tell and kit != null and is_instance_valid(player):
		HeroFx.send(player, FX_M1X, player.center(), Vector3.UP, float(stage))
	for s: Dictionary in _swords:
		_fade_sword(s, 0.14)
	queue_free()


func _finish() -> void:
	_done = true
	for s: Dictionary in _swords:
		_fade_sword(s, 0.2)
	queue_free()


func live() -> bool:
	return _live and not _done


# ---------- 小工具 ----------

func _has_t() -> bool:
	return target != null and is_instance_valid(target) and Proj.alive(target)


func _center() -> Vector3:
	if player != null and is_instance_valid(player):
		return player.center()
	if who != null and is_instance_valid(who):
		if who.has_method("center"):
			return who.call("center")
		return who.global_position + Vector3.UP
	return _origin


## 目标现在在哪（没了就是最后记下的位置）
func _tpoint() -> Vector3:
	if _has_t():
		_aim = Proj.aim_of(target)
	return _aim


func _face() -> Vector3:
	if _has_t():
		var d := Proj.aim_of(target) - _center()
		d.y = 0.0
		if d.length_squared() > 0.04:
			_fwd = d.normalized()
	return _fwd


## 这一剑朝哪挥：sx 右 / sy 上（相对面朝的方向）
func _swing(sx: float, sy: float) -> Vector3:
	var f := _face()
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	return (side * sx + Vector3.UP * sy).normalized()


## 这一剑砍在哪：对手在 8 米内就砍在对手身上，否则砍身前
func _strike_pt() -> Vector3:
	var c := _center()
	if _has_t() and Proj.aim_of(target).distance_to(c) < 8.0:
		return Proj.aim_of(target)
	return c + _face() * 1.9


func _floor(p: Vector3) -> float:
	var pl: Node = player
	if pl == null and HeroFx.ok():
		pl = Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null and is_instance_valid(pl) else 0.0


func _keep_off(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(p.y, _floor(p) + 0.8), p.z)


## 四段的落点：对手脚下离地近就落在地面，否则在对手脚下一点展开剑阵
func _plan_plane() -> void:
	var tp := _tpoint()
	var fy := _floor(tp)
	var feet := tp.y - 1.0
	_ground = feet - fy < 3.6
	_plane = Vector3(tp.x, fy + 0.03, tp.z) if _ground else Vector3(tp.x, feet - 0.3, tp.z)


func _near(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var list: Array = []
	list.append_array(Proj.targets(tree))
	list.append_array(tree.get_nodes_in_group("player"))
	var best: Node3D = null
	var bd := r
	for n: Variant in list:
		var e := n as Node3D
		if e == null or not is_instance_valid(e):
			continue
		var d := Proj.aim_of(e).distance_to(pos)
		if d < bd:
			bd = d
			best = e
	return best


func _blade() -> Node:
	if player != null and is_instance_valid(player):
		return player.melee.sword
	if who != null and is_instance_valid(who):
		var sw: Variant = who.get("_sword")
		if sw is Node and is_instance_valid(sw):
			return sw
	return null


## 悬浮的那把刀飞到 point 扫一刀（lead = 离这一下还有多久）
func _strike(point: Vector3, swing: Vector3, span: float, lead: float) -> void:
	var b := _blade()
	if b != null and b.has_method("strike"):
		b.call("strike", point, _face(), swing, span, lead)


func _guide(grip: Vector3, dir: Vector3, k: float) -> void:
	var b := _blade()
	if b != null and b.has_method("guide"):
		b.call("guide", grip, dir, 0.1, k)
		_blade_glow(true)


## 主剑被领着走（御剑 / 人剑合一）时整把亮起来；放开时回到平时的亮度（觉醒时本来就是亮的）
func _blade_glow(on: bool) -> void:
	if on == _bglow or kit == null or not is_instance_valid(player):
		return
	_bglow = on
	player.set_blade_glow(1.0 if on or aw else 0.0)


func _sfx(name: String, db: float, pitch: float) -> void:
	if kit != null:
		Sfx.play(name, db, pitch)
	elif HeroFx.ok():
		var cam := Vfx.root.get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_to(_center()) < 45.0:
			Sfx.play(name, db - 8.0, pitch)


func _shake() -> float:
	return float((player.air._prof() as Dictionary)["shake"]) if _live else 0.0


func _ghost(alpha := 0.42, dur := 0.24) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var vis: Variant = player.visual if player != null and is_instance_valid(player) else (who.get("visual") if who != null and is_instance_valid(who) else null)
	if vis is Node3D and is_instance_valid(vis):
		Vfx.body_ghost(vis, Color.WHITE.lerp(_tint(), 0.7), alpha, dur)


func _tint() -> Color:
	return Look.col(skin)


## 一刀：按外观画刀光，名额满了退回原来那种弧光（颜色照外观）。觉醒大一圈、亮一截
func _slash(center: Vector3, f: Vector3, sw: Vector3, r: float, id: int, span: int, dur: float) -> void:
	var k := 1.14 if aw else 1.0
	if not SkinFx.cut(center, f, sw, r * k, id, skin, mine, 1.2 if aw else 1.0):
		Fx.trail(center, f, sw, r * k, span, Look.pal4(skin), dur)


## 一道又细又长的白热斩线（参考视频里贯穿画面的那一线）
func _hot_line(pos: Vector3, dir: Vector3, length: float, col: Color) -> void:
	if not HeroFx.ok() or Vfx.mute >= 1:
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
	CgFx.cut(pos, d, length, col, false, 0.05, 1.15)
	Vfx._stroke(pos - d * length * 0.62, pos + d * length * 0.62, Color.WHITE, 0.05, 0.03, 0.14)


# ---------- 判定（只有本机） ----------

func _in_reach(e: Node3D, extra: float) -> bool:
	var air := player.air
	var ec := Proj.aim_of(e)
	var from := player.global_position + Vector3(0.0, air.BODY_Y, 0.0)
	return ec.distance_to(from) <= air._gap(e) + 2.2 + extra and air._seen(from, ec)


## 判一下。fb：0 = 一连串的小段（飞剑 / 剑雨，轻反馈）· 1 = 一剑 · 2 = 重手。
## o：dir 击退方向 · contact 接触点 · swing 刀路 · kb / stun / pstun / gd / launch · stop 顿帧 · trauma / push 镜头 · mark 留几道剑痕 ·
##    reach ≥ 0 = 近身的一下（够不着就落空，数值 = 比平砍多够多远）· ranged 当飞来的东西算
## 返回 air_hit 的结果（< 0 没打着，1 被护体挡下）
## who 不写类型：招式没放完目标就死透、删掉了的话，写成 Node3D 传进来当场报错，后半招也跟着断
func _hit(who: Variant, u: float, fb: int, o: Dictionary = {}) -> int:
	if not _live or not is_instance_valid(who):
		return -1
	var e: Node3D = who
	if not Proj.alive(e):
		return -1
	if o.has("reach") and not _in_reach(e, float(o["reach"])):
		return -1
	var air := player.air
	var ec := Proj.aim_of(e)
	var dir: Vector3 = o.get("dir", Vector3.ZERO)
	if dir.length_squared() < 1e-6:
		dir = air._flat(ec - player.center())
		dir = dir.normalized() if dir.length_squared() > 0.01 else air._fwd()
	var heavy := fb >= 2
	var launch := str(o.get("launch", ""))
	# 和拳脚一样：连段越长伤害越低（只有整下的才往连段里记数，飞剑 / 剑雨的小段不记）
	var dmg := float(kit.call("units", u)) * Moves.dmg_scale(air._string_n) * air._layer_dk(e)
	var contact: Vector3 = o.get("contact", ec - dir * minf(Proj.body_r(e), 0.6))
	var info := {"dmg": dmg, "dir": dir, "kb": float(o.get("kb", 1.0)) * air._kbm(heavy or launch != ""), "stun": float(o.get("stun", 0.6)),
			"launch": launch, "heavy": heavy, "contact": contact, "stop": float(o.get("stop", 0.0)), "pst": dmg * 0.6, "step": air.step,
			"air": true, "swing": dir, "gd": float(o.get("gd", 1.0)), "brk": false, "pstun": float(o.get("pstun", 0.4)), "freeze": 0.0}
	if bool(o.get("ranged", false)):
		info["ranged"] = true
	var res := int(kit.call("_hit_one", e, info))
	air.stat_hits.append([_move_id, dmg, res])
	if air.stat_hits.size() > 96:
		air.stat_hits.pop_front()
	if res < 0:
		return res
	if res == 1:
		if fb >= 1 or not _blocked_once:
			_blocked_once = true
			air._fx_blocked(contact, dir)
		return res
	var st: Dictionary = kit.get("stat")
	if bool(o.get("splash", false)):
		st["m1_splash"] = int(st.get("m1_splash", 0)) + 1
	else:
		st["m1_ticks"] = int(st.get("m1_ticks", 0)) + 1
		st["m1_dmg"] = float(st.get("m1_dmg", 0.0)) + dmg
	if fb >= 1:
		air._string_n += 1
		# 一剑 / 重手：走 air_melee 那套完整的命中反馈（顿帧、命中音、冲击、漫画星芒、碎块、镜头、连击、回灵力、air_hit 事件）
		air._fx_hit(e, {"tier": 1 if heavy else 0, "heavy": heavy, "stop": float(o.get("stop", 0.06)), "limb": "sw",
				"trauma": float(o.get("trauma", 0.2)), "push": float(o.get("push", 0.04))}, contact, dir, dmg, res == 2)
		var sw: Vector3 = o.get("swing", dir.cross(Vector3.UP))
		CgFx.hit_fx(ec, sw, dir, _tint(), false, heavy)
		if launch != "" and air._is_launched(e):
			air._on_launch(e, launch, contact, dir, 0.1)
	else:
		# 小段：连击数照涨，觉醒槽只涨一点（一套二十来下，照整下算会比老的四段快两倍多）
		var before := air.awaken
		air._add_combo(dmg)
		if air.awake_t <= 0.0:
			air.awaken = minf(before + 0.25, 100.0)
		var pf: Dictionary = air._prof()
		player.cam.add_trauma(float(o.get("trauma", 0.025)) * float(pf["shake"]))
		if float(o.get("stop", 0.0)) > 0.0:
			Combat.hitstop(float(o["stop"]) * float(pf["stop"]))
	var marks := int(o.get("mark", 0))
	if marks > 0:
		kit.call("add_mark", e, marks)
	return res


## 溅到 center 周围 r 米内别的目标（锁着的那个不算，它单独判过了）
func _splash(center: Vector3, r: float, u: float, o: Dictionary) -> void:
	if not _live:
		return
	var one := o.duplicate()
	one.erase("mark")
	one.erase("reach")
	one.erase("contact")
	one["stop"] = 0.0
	one["splash"] = true
	for n: Variant in Proj.targets(get_tree()):
		var e := n as Node3D
		if e == null or e == target or not Proj.alive(e):
			continue
		if Proj.aim_of(e).distance_to(center) > r + Proj.body_r(e):
			continue
		_hit(e, u * SPLASH_K, 0, one)


## air_melee 的拳脚判定（一、二段的第一下）打完了：留痕 + 这一段颜色的斩线
func on_hit(data: Dictionary) -> void:
	if not _live or not bool(data.get("hit", false)):
		return
	var e: Variant = data.get("target")
	if not (e is Node3D) or not Proj.alive(e):
		return
	var f := _face()
	var sw := _swing(-0.45, 1.0) if stage == 1 else _swing(-1.0, 0.12)
	CgFx.hit_fx(Proj.aim_of(e), sw, f, _tint(), false, false)
	if stage == 1:
		kit.call("add_mark", e, 1)
	elif stage == 2:
		var air := player.air
		if not air._is_launched(e):
			# 掠过去：贴着对手绕到侧后（真人斗法里对手被粘住了才绕，速度照斗法的吸附上限）
			_orbit = true
			_dir0 = air._dir_to(e)


# ---------- 走位（只有本机；air_melee._tick_attack 经 kit.move_drive 调）。返回 Vector3.INF = 这一帧照 air_melee 自己的走 ----------

var _dt := 0.016      # 这一帧多长：下面几处「剩多少时间走完」都不让一帧走过头（手机 30 帧、卡一下的时候俯冲会冲到对手脚下去）

func _toward(want: Vector3, gain: float, vmax: float) -> Vector3:
	return ((want - player.global_position) * minf(gain, 0.9 / _dt)).limit_length(vmax)


func drive(cdt: float) -> Vector3:
	if not _live:
		return Vector3.INF
	_dt = maxf(cdt, 0.004)
	var air := player.air
	var pos := player.global_position
	var has := _has_t()
	var duel := has and air._duel(target) and not air._stuck(target)      # 真人斗法、对手没被粘住：不追人
	match stage:
		2:
			if not _orbit or not has or duel or air._is_launched(target) or t >= S2_C - 0.04:
				return Vector3.INF
			var k := smoothstep(S2_A, S2_C - 0.1, t)
			return _toward(air._stick_point(target, _dir0.rotated(Vector3.UP, _side * 1.9 * k)), 16.0, Moves.PVP_MAG_SPD if air._duel(target) else 70.0)
		3:
			if t < 0.18:
				# 后跃蜷身：往后上方让开一步，给飞剑腾地方
				var e := 1.0 - pow(1.0 - clampf(t / 0.16, 0.0, 1.0), 2.0)
				return _toward(_keep_off(_p0 - _fwd * 1.5 * e + Vector3.UP * 0.9 * e), 24.0, 40.0)
			if t < S3_RIDE:
				if _p1 == Vector3.INF:
					_p1 = pos
				return _toward(_p1, 10.0, 12.0)
			if t < S3_SLASH:
				# 御剑冲过去。真人斗法：只朝起冲那一刻的方向直冲一段，不追人
				if _ride_to == Vector3.INF or (has and not duel):
					if has:
						_ride_to = air._stick_point(target, air._dir_to(target))
						if duel:
							var d := _ride_to - pos
							_ride_to = pos + d.limit_length(Moves.PVP_LUNGE_R)
					else:
						_ride_to = _keep_off(pos + _fwd * 5.0 - Vector3.UP * 0.6)
				return ((_ride_to - pos) / maxf(S3_SLASH - 0.02 - t, maxf(_dt, 0.02))).limit_length(150.0)
			if has and not duel:
				return _toward(air._stick_point(target, air._dir_to(target)), 8.0, 22.0)
			return Vector3.ZERO
		4:
			if t < S4_A:
				if has and not duel:
					var to: Vector3 = air._stick_point(target, air._dir_to(target)) - pos
					return (to / maxf(S4_A - t, maxf(_dt, 0.02))).limit_length(80.0)
				return Vector3.ZERO
			if _base4 == Vector3.INF:
				_base4 = pos
				_apex = pos + Vector3.UP * S4_H - _fwd * 0.5
			if t < S4_DIVE:
				var k4 := clampf((t - S4_A) / (S4_APEX - S4_A), 0.0, 1.0)
				return _toward(_base4.lerp(_apex, 1.0 - pow(1.0 - k4, 2.2)), 22.0, 90.0)
			var land := _keep_off(_base4)
			if has and not duel:
				land = _keep_off(air._stick_point(target, air._dir_to(target)))
			if t < S4_HIT:
				return ((land - pos) / maxf(S4_HIT - 0.01 - t, maxf(_dt, 0.02))).limit_length(150.0)
			return _toward(land, 8.0, 22.0)
	return Vector3.INF


# ---------- 飞剑 ----------

## st：0 还没凝出来 · 1 悬着 · 2 在飞 · 3 钉住了 · 4 没了
func _add_sword(t0: float, tf: float, fly: float, slot: Vector3, kind: int, k: float, hold := -1.0) -> int:
	_swords.append({"st": 0, "t0": t0, "tf": tf, "fly": fly, "slot": slot, "dir0": slot.normalized(), "kind": kind, "k": k,
			"seed": float(_swords.size()) * 1.7, "mi": null, "cell": -1, "hilt": Vector3.ZERO, "dir": Vector3.DOWN, "from": Vector3.ZERO, "to": Vector3.ZERO, "base": Vector3.ZERO,
			"hold": hold, "die": 99.0, "ord": 0})
	return _swords.size() - 1


func _spawn_sword(i: int) -> bool:
	var s: Dictionary = _swords[i]
	if not HeroFx.ok() or int(s["st"]) != 0:
		return false
	_make_sword(s)
	s["st"] = 1
	_pose_sword(s)
	return true


## 手机上全场的飞剑一次画完，这柄占其中一格（cell）；占不到格或不合批就照旧一柄一个节点（mi）
func _make_sword(s: Dictionary) -> void:
	var cols := Look.sword_cols(skin, int(s["kind"]))
	s["cell"] = Fx.Blade.sword_take(cols)
	if int(s["cell"]) < 0:
		s["mi"] = Fx.sword_node(cols)


func _place_sword(s: Dictionary, hilt: Vector3, dir: Vector3, k: float) -> void:
	s["hilt"] = hilt
	s["dir"] = dir
	s["k_now"] = k
	if int(s["cell"]) >= 0:
		return      # 合批的位置和冷热写在同一格里，由 _heat_sword 一起写
	var mi := s["mi"] as MeshInstance3D
	if mi != null and is_instance_valid(mi):
		Fx.sword_place(mi, hilt, dir, k)


func _heat_sword(s: Dictionary, hot: float, tail: float) -> void:
	var cell := int(s["cell"])
	if cell >= 0:
		Fx.cell_place(cell, s["hilt"], s["dir"], float(s["k_now"]), hot, tail)
		return
	var mi := s["mi"] as MeshInstance3D
	if mi != null and is_instance_valid(mi):
		var mat := mi.material_override as ShaderMaterial
		mat.set_shader_parameter("hot", hot)
		mat.set_shader_parameter("tail", tail)


func _free_sword(s: Dictionary) -> void:
	if int(s["cell"]) >= 0:
		Fx.Blade.sword_drop(int(s["cell"]), 0.0)
		s["cell"] = -1
	var mi: Variant = s.get("mi")
	s["mi"] = null
	if is_instance_valid(mi) and not (mi as Node).is_queued_for_deletion():
		(mi as Node).queue_free()


func _fade_sword(s: Dictionary, dur: float) -> void:
	var mi: Variant = s.get("mi")
	s["st"] = 4
	if int(s["cell"]) >= 0:
		Fx.Blade.sword_drop(int(s["cell"]), dur)
		s["cell"] = -1
	if not is_instance_valid(mi) or (mi as Node).is_queued_for_deletion():
		return
	var n := mi as MeshInstance3D
	s["mi"] = null
	var tw := n.create_tween()
	tw.tween_property(n.material_override, "shader_parameter/alpha", 0.0, dur)
	tw.tween_callback(n.queue_free)


## 悬着的剑现在该在哪：返回 [剑的中点, 剑尖朝哪]
func _slot_pose(s: Dictionary) -> Array:
	var t0 := float(s["t0"])
	var hold := float(s["hold"])
	var age := t - t0
	var e := clampf(age / 0.13, 0.0, 1.0)
	var pop := 1.0 - pow(1.0 - e, 3.0)
	var slot: Vector3 = s["slot"]
	var base: Vector3 = s["base"]
	if hold < 0.0 or t < hold:
		base = _center() + slot * (0.12 + 0.88 * pop + 0.1 * sin(PI * e))
		s["base"] = base
	var mid := base + Vector3.UP * sin(t * 6.0 + float(s["seed"])) * 0.06
	var want: Vector3
	var al: float
	if stage == 3:
		want = _tpoint() - mid
		al = smoothstep(S3_ALIGN, S3_FIRE - 0.03, t)
	else:
		want = Vector3(-slot.x * 0.35, -1.0, -slot.z * 0.35)
		al = smoothstep(0.03, 0.16, age)
	var d0: Vector3 = s["dir0"]
	var d1 := want.normalized() if want.length_squared() > 1e-4 else d0
	var dir := d0.slerp(d1, al) if d0.dot(d1) > -0.98 else d0.lerp(d1, al).normalized()
	return [mid, dir]


func _pose_sword(s: Dictionary) -> void:
	if int(s["cell"]) < 0 and not is_instance_valid(s["mi"]):
		return
	var k := float(s["k"])
	var st := int(s["st"])
	if st == 1:
		var p := _slot_pose(s)
		var age := t - float(s["t0"])
		var dir: Vector3 = p[1]
		var grow := clampf(age / 0.1, 0.0, 1.0)
		_place_sword(s, (p[0] as Vector3) - dir * Fx.SWORD_LEN * k * 0.5, dir, k * (0.35 + 0.65 * grow))
		_heat_sword(s, 1.0 - clampf(age / 0.22, 0.0, 0.85), 0.0)
	elif st == 2:
		var u := clampf((t - float(s["tf"])) / maxf(float(s["fly"]), 0.01), 0.0, 1.0)
		var from: Vector3 = s["from"]
		var to: Vector3 = s["to"]
		var d := to - from
		var dist := d.length()
		var dir2 := d / dist if dist > 1e-3 else Vector3.DOWN
		var tip := from.lerp(to, u * u)
		_place_sword(s, tip - dir2 * Fx.SWORD_LEN * k, dir2, k)
		_heat_sword(s, 1.0, minf(dist * u * u + 0.4, 4.2 * k))
	elif st == 3:
		_heat_sword(s, clampf(0.28 + 0.2 * sin(t * 16.0 + float(s["seed"])), 0.0, 1.0), 0.0)


func _update_swords() -> void:
	for s: Dictionary in _swords:
		var st := int(s["st"])
		if st == 0 or st >= 4:
			continue
		if st == 3 and t >= float(s["die"]):
			# 钉着的剑收回去：往上一道光、剑身淡掉
			if int(s["cell"]) >= 0 or is_instance_valid(s["mi"]):
				var p: Vector3 = s["hilt"]
				Fx.beam(p, p + Vector3.UP * 3.6, Look.sword_cols(skin, int(s["kind"])), 0.1, 0.0, 0.2)
			_fade_sword(s, 0.1)
			continue
		_pose_sword(s)


## 射出去：从悬着的位置飞向 to
func _fire(i: int, to: Vector3) -> void:
	var s: Dictionary = _swords[i]
	if int(s["st"]) != 1:
		return
	var p := _slot_pose(s)
	var dir: Vector3 = p[1]
	s["from"] = (p[0] as Vector3) + dir * Fx.SWORD_LEN * float(s["k"]) * 0.5
	s["to"] = to
	s["tf"] = t
	s["st"] = 2


# ---------- 悬浮的那把刀（主剑）每一段摆在哪 ----------

func _update_blade() -> void:
	if kit != null and not _live:
		return
	var c := _center()
	var f := _face()
	if stage == 3:
		if t < S3_STAR + 0.03:
			_guide(c + f * 0.95 - Vector3.UP * 0.75, Vector3.UP, 1.05)          # 竖在胸前
		elif t < S3_RIDE:
			var ad := _tpoint() - c
			ad = ad.normalized() if ad.length_squared() > 0.01 else f
			_guide(c + ad * 0.5 + Vector3.UP * 0.15, ad, 1.3)                   # 领在身前，剑尖指着对手
		elif t < S3_SLASH:
			_guide(c - Vector3.UP * 1.12 - f * 1.5, f, 1.85)                    # 踩在脚下：御剑
	elif stage == 4:
		if t >= S4_A + 0.05 and t < S4_APEX:
			_guide(c + f * 0.5 + Vector3.UP * 0.3, Vector3.UP, 1.25)            # 领着人往上
		elif t >= S4_APEX and t < S4_DIVE:
			_guide(c + f * 0.55 + Vector3.UP * 3.0, Vector3.DOWN, 1.6)          # 举过头顶、剑尖朝下
		elif t >= S4_DIVE and t < S4_HIT + 0.04:
			_guide(c + f * 0.6 + Vector3.UP * 0.7, (Vector3.DOWN + f * 0.12).normalized(), 1.85)      # 人剑合一往下扎
		elif t >= S4_HIT + 0.04 and t < S4_FIN - 0.1:
			var gp := c + f * 1.1
			_guide(Vector3(gp.x, maxf(_plane.y, c.y - 1.6) + 2.5, gp.z), Vector3.DOWN, 1.6)      # 钉在身前


# ---------- 一段 · 起（双燕） ----------

func _build1() -> void:
	_cue(0.0, _s1_start)
	_cue(S1_A, _s1_a)
	_cue(S1_B, _s1_b, true)


func _s1_start() -> void:
	_strike(_strike_pt(), _swing(-0.45, 1.0), 150.0, S1_A)


func _s1_a() -> void:
	var f := _face()
	var tp := _strike_pt()
	var sw := _swing(-0.45, 1.0)
	var col := _tint()
	_slash(tp - f * 0.7, f, sw, 2.6, 0, 150, 0.3)
	if kit == null:
		CgFx.hit_fx(tp, sw, f, col, false, false)
	_strike(tp, _swing(0.3, -1.0), 165.0, S1_B - S1_A)


func _s1_b() -> void:
	var f := _face()
	var tp := _strike_pt()
	var sw := _swing(0.3, -1.0)
	var col := _tint()
	_slash(tp - f * 0.7, f, sw, 2.9, 1, 170, 0.34)
	_sfx("swing", -6.0, 1.3)
	if _live:
		_hit(target, U1_B, 1, {"stop": 0.065, "trauma": 0.22, "push": 0.04, "stun": 0.7, "kb": 2.0, "pstun": 0.45, "swing": sw, "reach": 0.5})
	elif kit == null:
		CgFx.hit_fx(tp, sw, f, col, false, false)


# ---------- 二段 · 承（掠影） ----------

func _build2() -> void:
	_cue(0.0, _s2_start)
	_cue(0.04, _ghost)
	_cue(S2_A, _s2_a)
	_cue(S2_A + 0.05, _ghost)
	_cue(S2_B, _s2_b, true)
	if not Vfx.lite:
		_cue(S2_B + 0.06, _ghost)
	_cue(S2_C, _s2_c, true)
	_cue(S2_C + 0.12, _s2_end)


func _s2_start() -> void:
	if _live:
		player.hero.set_glow(0.75, _tint())      # 身上一圈绯红的勾边光（收招时 air_melee 自己清）
		_glow = true
		kit.set("_m1_side", -_side)
	_strike(_strike_pt() - Vector3.UP * 0.3, _swing(-1.0, 0.12), 200.0, S2_A)


func _s2_a() -> void:
	var f := _face()
	var c := _center()
	var col := _tint()
	_slash(c - Vector3.UP * 0.2 + f * 0.5, f, _swing(-1.0, 0.12), 2.7, 2, 210, 0.28)
	if kit == null:
		CgFx.hit_fx(_strike_pt(), _swing(-1.0, 0.12), f, col, false, false)
	_strike(_strike_pt() - Vector3.UP * 0.1, _swing(1.0, 0.25), 200.0, S2_B - S2_A)


func _s2_b() -> void:
	var f := _face()
	var c := _center()
	var col := _tint()
	var sw := _swing(1.0, 0.25)
	_slash(c + f * 0.5, f, sw, 2.7, 4, 210, 0.28)
	_sfx("swing", -6.0, 1.25)
	if _live:
		_hit(target, U2_B, 1, {"stop": 0.045, "trauma": 0.18, "push": 0.03, "stun": 0.75, "kb": 1.0, "pstun": 0.45, "swing": sw, "reach": 0.7})
	elif kit == null:
		CgFx.hit_fx(_strike_pt(), sw, f, col, false, false)
	_strike(_strike_pt(), _swing(-0.75, -0.7), 220.0, S2_C - S2_B)


func _s2_c() -> void:
	var f := _face()
	var tp := _strike_pt()
	var col := _tint()
	var diag := _swing(-0.75, -0.7)
	_slash(tp - f * 0.6, f, diag, 3.5, 3, 170, 0.4)
	_hot_line(tp, diag, 13.0, col)
	if HeroFx.ok() and Vfx.mute < 1:
		CgFx.needles(tp, diag, 3, col, false, 4.2, 0.34, 0.1, 10)
		CgFx.needles(tp, -diag, 3, col, false, 4.2, 0.34, 0.1, 10)
		Vfx.flash_light(tp, col, 2.2, 9.0, 0.2)
	_sfx("swing_heavy", -3.0, 0.95)
	if _live:
		var res := _hit(target, U2_C, 2, {"stop": 0.1, "trauma": 0.36, "push": 0.07, "stun": 0.9, "kb": 3.0, "pstun": 0.6, "gd": 1.5,
				"mark": 1, "swing": diag, "reach": 0.9})
		if res == 0 or res == 2:
			_sfx("blade_cut", -3.0, 0.9)
			var shk := _shake()
			player.cam.fov_punch(3.0 * shk)
			player.cam.impact(0.3)
	elif kit == null:
		CgFx.hit_fx(tp, diag, f, col, false, true)


func _s2_end() -> void:
	if _glow and _live:
		player.hero.set_glow(0.0, Color.WHITE)
		_glow = false


# ---------- 三段 · 转（万剑朝宗） ----------

func _build3() -> void:
	_n = volley_n(aw, Vfx.lite)
	var gap := S3_SPAN / float(maxi(_n - 1, 1))
	var f3 := _aim - _origin
	f3 = f3.normalized() if f3.length_squared() > 0.01 else _fwd
	var side := f3.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(f3).normalized()
	var half := maxi((_n + 1) / 2 - 1, 1)
	for i in _n:
		# 两圈错开的扇面：从右下绕过头顶到左下，像在身后张开的一轮剑翼
		var row := i % 2
		var a := lerpf(-0.5, PI + 0.5, float(i / 2) / float(half)) + (0.17 if row == 1 else 0.0)
		var r := 2.0 if row == 0 else 3.15
		var off := side * cos(a) * r * 1.15 + up * (sin(a) * r * 0.85 + 0.35) - f3 * (0.45 + 0.35 * float(row))
		var violet := i == _n / 2 + 1
		var ord := (i * 5) % _n                 # 射的顺序打散（左一柄右一柄），5 和 8 / 9 / 12 / 14 都互质
		var idx := _add_sword(S3_SPAWN + S3_SPAWN_GAP * float(i), S3_FIRE + gap * float(ord), S3_FLY, off, 1 if violet else 0, 1.25 if violet else 1.0)
		(_swords[idx] as Dictionary)["ord"] = ord
		_cue(S3_SPAWN + S3_SPAWN_GAP * float(i), _s3_spawn.bind(idx))
		_cue(S3_FIRE + gap * float(ord), _s3_fire.bind(idx))
		_cue(S3_FIRE + gap * float(ord) + S3_FLY, _s3_land.bind(idx), true)
	_cue(0.0, _s3_start)
	_cue(S3_STAR, _s3_star)
	_cue(S3_ALIGN, _s3_align)
	_cue(S3_RIDE, _s3_ride)
	_cue(S3_RIDE + 0.05, _ghost)
	_cue(S3_SLASH, _s3_slash, true)
	if not Vfx.lite:
		_cue(S3_SLASH + 0.05, _s3_plant)


func _s3_start() -> void:
	_sfx("blade_draw", -4.0, 1.2)


func _s3_star() -> void:
	var c := _center()
	var p := c + _face() * 1.0 + Vector3.UP * 0.25
	var col := _tint()
	Fx.star(p, col, 2.2, 3.0)
	Vfx.space_ring(p, 1.7, col, 0.3, 0.045)
	_sfx("perfect", -8.0, 1.7)


func _s3_spawn(i: int) -> void:
	if not _spawn_sword(i):
		return
	var s: Dictionary = _swords[i]
	var col: Color = Look.sword_cols(skin, int(s["kind"]))[1]
	var at := _center() + (s["slot"] as Vector3)
	Vfx.glint(at, Color.WHITE.lerp(col, 0.3), 0.7)
	if i % (3 if Vfx.lite else 2) == 0:
		Fx.reticle(at, col, 0.62)
	if i == 0:
		_sfx("sword_array", -7.0, 1.25)


func _s3_align() -> void:
	_sfx("skill_sword", -9.0, 1.5)


func _s3_fire(i: int) -> void:
	var s: Dictionary = _swords[i]
	var ord := int(s["ord"])
	var jit := Vector3(randf_range(-0.28, 0.28), randf_range(-0.35, 0.35), randf_range(-0.28, 0.28))
	_fire(i, _tpoint() + jit)
	if ord % 2 == 0:
		_sfx("swing", -10.0, 1.45 + 0.03 * float(ord))


func _s3_land(i: int) -> void:
	var s: Dictionary = _swords[i]
	if int(s["st"]) != 2:
		return
	var from: Vector3 = s["from"]
	var to: Vector3 = s["to"]
	var ord := int(s["ord"])
	var kind := int(s["kind"])
	var cols := Look.sword_cols(skin, kind)
	var dir := (to - from).normalized() if from.distance_to(to) > 0.05 else _face()
	_free_sword(s)
	s["st"] = 4
	Fx.beam(from, to + dir * 1.2, cols, 0.2 * float(s["k"]), 0.02, 0.14)
	Fx.stab_fx(to, dir, cols[1], false, 1.4 if kind == 1 else 1.0)
	if not _live:
		return
	var last := ord == _n - 1
	var u := U3_VOLLEY / float(_n)
	var o := {"dir": dir, "contact": to, "stop": 0.05 if last else (0.02 if ord % 3 == 2 else 0.0), "trauma": 0.1 if last else 0.025,
			"stun": 0.8, "kb": 2.0 if last else 0.5, "pstun": 0.4, "gd": 0.5, "ranged": true, "mark": 1 if ord == _n / 2 else 0}
	var res := -1
	if _has_t() and player.air._seen(player.center(), Proj.aim_of(target)):
		res = _hit(target, u, 0, o)
	if res == 0 or res == 2:
		Sfx.play("hit", -6.0, 1.2 + 0.035 * float(ord))
		if not Vfx.lite or ord % 2 == 0:
			Vfx.impact(to, dir.cross(Vector3.UP), cols[1], 0, 0.8)
	_splash(to, 1.8, u, o)


func _s3_ride() -> void:
	_sfx("dodge", -7.0, 1.25)
	var c := _center()
	Vfx.dash_start(c, _face(), _tint(), 0.8)
	if _live:
		FlyTrail.attach(player, S3_SLASH - S3_RIDE + 0.03, Color.WHITE.lerp(_tint(), 0.45), 1.5)


func _s3_slash() -> void:
	var c := _center()
	var f := _face()
	var col := _tint()
	_slash(c + f * 0.6, f, _swing(1.0, 0.0), 3.3, 7, 330, 0.4)
	Fx.wind(c, 10, Fx.HOT, 1.2)
	_strike(c + f * 0.8, _swing(1.0, 0.0), 300.0, 0.0)
	_sfx("swing_heavy", -3.0, 1.1)
	if _live:
		FlyTrail.stop(player)
		var o := {"stop": 0.09, "trauma": 0.34, "push": 0.06, "stun": 0.95, "kb": 2.5, "pstun": 0.6, "gd": 1.5, "swing": _swing(1.0, 0.0)}
		var one := o.duplicate()
		one["mark"] = 1
		one["reach"] = 1.2
		var res := _hit(target, U3_SLASH, 2, one)
		if res == 0 or res == 2:
			player.cam.fov_punch(3.0 * _shake())
		_splash(c, 3.4, U3_SLASH, o)
	elif kit == null:
		CgFx.hit_fx(_strike_pt(), _swing(1.0, 0.0), f, col, false, true)


## 冲过去之后留在地上的一柄剑（离地近才有）：钉着、烧红、迸几颗火星
func _s3_plant() -> void:
	if not HeroFx.ok():
		return
	var tp := _tpoint() - _face() * 1.4
	var fy := _floor(tp)
	if tp.y - fy > 4.5:
		return
	var land := Vector3(tp.x, fy + 0.03, tp.z)
	var idx := _add_sword(t, t, 0.0, Vector3.UP, 0, 1.1)
	var s: Dictionary = _swords[idx]
	_make_sword(s)
	var dir := Vector3(randf_range(-0.14, 0.14), -1.0, randf_range(-0.14, 0.14)).normalized()
	_place_sword(s, land - dir * Fx.SWORD_LEN * 1.1 * 0.74, dir, 1.1)
	s["st"] = 3
	s["die"] = t + 0.85
	var col := _tint()
	Fx.land_fx(land, col, false, 0.9, true)
	Fx.crack(land, col, 1.3, 0.75)
	Vfx.line_sparks(land + Vector3.UP * 0.2, Vector3.UP, Color.WHITE.lerp(col, 0.6), 6, 5.0, 70.0, 0.5)


# ---------- 四段 · 合（天坠归剑） ----------

func _build4() -> void:
	_n = rain_n(aw, Vfx.lite)
	var gap := S4_RAIN_SPAN / float(maxi(_n - 1, 1))
	for j in _n:
		# 升到顶时在头顶聚成一圈剑冠，俯冲之后留在天上，再一柄一柄斜着射下来
		var a := TAU * float(j) / float(_n) + 0.3
		var slot := Vector3(cos(a) * 2.5, 1.0 + 0.25 * float(j % 2), sin(a) * 2.5)
		var violet := j == _n / 2
		var idx := _add_sword(0.25 + 0.014 * float(j), S4_RAIN + gap * float(j), S4_RAIN_FLY, slot, 1 if violet else 0, 1.35 if violet else 1.1, S4_DIVE)
		(_swords[idx] as Dictionary)["ord"] = j
		(_swords[idx] as Dictionary)["dir0"] = Vector3(cos(a), 0.25, sin(a)).normalized()
		_cue(0.25 + 0.014 * float(j), _s4_spawn.bind(idx))
		_cue(S4_RAIN + gap * float(j), _s4_fire.bind(idx))
		_cue(S4_RAIN + gap * float(j) + S4_RAIN_FLY, _s4_land.bind(idx), true)
	_cue(0.0, _s4_start)
	_cue(S4_A, _s4_rise, true)
	_cue(S4_A + 0.07, _ghost)
	if not Vfx.lite:
		_cue(S4_A + 0.16, _ghost)
	_cue(S4_APEX + 0.02, _s4_apex)
	_cue(S4_DIVE, _s4_dive)
	_cue(S4_DIVE + 0.04, _s4_plume)
	_cue(S4_DIVE + 0.09, _s4_plume)
	_cue(S4_HIT, _s4_impact, true)
	_cue(S4_FIN, _s4_fin, true)


func _s4_start() -> void:
	_strike(_strike_pt() - Vector3.UP * 0.5, Vector3.UP, 200.0, S4_A)
	if _ground and HeroFx.ok() and Vfx.mute < 1:
		Vfx.dust(_plane, 5 if Vfx.lite else 9, 4.0, 1.2)


func _s4_rise() -> void:
	var f := _face()
	var tp := _strike_pt()
	var col := _tint()
	var cols := Look.sword_cols(skin, 0)
	var side := _swing(1.0, 0.0)
	# 一弯往上撩的大弧 + 一道往天上飞的新月，几道剑光跟着冲上去
	_slash(tp - f * 0.6, f, Vector3.UP, 3.3, 6, 190, 0.36)
	if not SkinFx.fly(tp, Vector3.UP, side, 1.9, skin, mine, 22.0, 7.0, 1.1):
		Fx.fly_trail(tp, Vector3.UP, side, 2.3, 150, Look.pal4(skin), 7.0, 0.36)
	var nb := 3 if Vfx.lite else 5
	for i in nb:
		var a := TAU * float(i) / float(nb) + 0.7
		var b := tp + Vector3(cos(a) * 1.7, -0.8, sin(a) * 1.7)
		Fx.beam(b, b + Vector3.UP * randf_range(8.0, 11.0), cols, 0.11, 0.03 + 0.02 * float(i), 0.2)
	_sfx("ascend", -9.0, 1.7)
	if _live:
		_hit(target, U4_A, 1, {"stop": 0.06, "trauma": 0.24, "push": 0.04, "stun": 1.4, "kb": 0.5, "pstun": 0.7, "swing": Vector3.UP, "reach": 0.8})
	elif kit == null:
		CgFx.hit_fx(tp, Vector3.UP, f, col, false, false)


func _s4_spawn(i: int) -> void:
	if not _spawn_sword(i):
		return
	var s: Dictionary = _swords[i]
	var col: Color = Look.sword_cols(skin, int(s["kind"]))[1]
	Vfx.glint(_center() + (s["slot"] as Vector3), Color.WHITE.lerp(col, 0.3), 0.6)


func _s4_apex() -> void:
	var col := _tint()
	Fx.flare(_center() + Vector3.UP * 0.6, col, false)
	_sfx("perfect", -7.0, 1.25)


func _s4_dive() -> void:
	_plan_plane_keep()
	var c := _center()
	var tp := _tpoint()
	Vfx._stroke(c, Vector3(tp.x, _plane.y, tp.z), Fx.HOT, 0.05, 0.08, 0.12)      # 往下的一线：这一下砸在哪
	_ghost(0.5, 0.3)
	_sfx("dodge", -5.0, 0.8)
	_sfx("swing_heavy", -5.0, 0.85)
	if _live:
		FlyTrail.attach(player, S4_HIT - S4_DIVE + 0.04, _tint(), 1.8)


func _s4_plume() -> void:
	Fx.plume(_center() + Vector3.UP * 0.5, Vector3.UP, _tint(), false)


## 俯冲的那一刻再定一次落点（对手这半秒可能挪了位置）；贴不贴地照开演时定的
func _plan_plane_keep() -> void:
	var g := _ground
	_plan_plane()
	if g != _ground:
		var tp := _tpoint()
		_ground = g
		_plane = Vector3(tp.x, _floor(tp) + 0.03, tp.z) if g else Vector3(tp.x, tp.y - 1.3, tp.z)


func _s4_impact() -> void:
	var f := _face()
	var tp := _tpoint()
	var col := _tint()
	var mc := col
	if HeroFx.ok() and Vfx.mute < 1:
		CgFx.needles(tp, Vector3.UP, 0, col, false, 4.2, 0.4, 0.12, 18)
		Vfx.shockwave(tp, Vector3.DOWN, Color.WHITE.lerp(mc, 0.5), 1.7)
		Vfx.flash_light(tp, mc, 2.6, 10.0, 0.22)
		if _ground:
			# 砸在地上：一圈贴地的环、尘、烧红的裂纹
			Vfx.ground_slam(_plane, Color.WHITE.lerp(mc, 0.5))
			Vfx.dust(_plane, 6 if Vfx.lite else 12, 5.5, 1.4)
			Fx.crack(_plane, col, 2.6, 0.45)
		else:
			# 半空里没有地：对手脚下展开一面剑阵，剑雨钉在阵上
			Vfx.sky_ring(_plane, mc, 3.1, 1.1)
			CgFx.ring_warp(_plane, Vector3.UP, 3.4, mc, 0.45, 0.06)
	_sfx("slam", -5.0, 1.1)
	if _live:
		FlyTrail.stop(player)
		var o := {"stop": 0.12, "trauma": 0.42, "push": 0.06, "stun": 1.3, "kb": 1.5, "pstun": 0.7, "gd": 2.0, "swing": Vector3.DOWN}
		var one := o.duplicate()
		one["mark"] = 1
		one["reach"] = 1.6
		var res := _hit(target, U4_DIVE, 2, one)
		var shk := _shake()
		player.cam.fov_punch(4.0 * shk)
		if res == 0 or res == 2:
			player.cam.impact(0.5)
		else:
			player.cam.add_trauma(0.3 * shk)
		_splash(tp, 3.2, U4_DIVE, o)
	elif kit == null:
		CgFx.hit_fx(tp, Vector3.DOWN, f, col, false, true)


func _s4_fire(i: int) -> void:
	var s: Dictionary = _swords[i]
	var j := int(s["ord"])
	var a := TAU * float(j) / float(_n) + 1.25          # 落点比天上的位置转过去一截：一道道斜着交错下来
	var land := _plane + Vector3(cos(a), 0.0, sin(a)) * (1.75 + 0.5 * float(j % 2))
	if _ground:
		var fy := _floor(land)
		if absf(fy - _plane.y) < 1.5:
			land.y = fy + 0.03
	_fire(i, land)


func _s4_land(i: int) -> void:
	var s: Dictionary = _swords[i]
	if int(s["st"]) != 2:
		return
	var from: Vector3 = s["from"]
	var land: Vector3 = s["to"]
	var j := int(s["ord"])
	var kind := int(s["kind"])
	var k := float(s["k"])
	var cols := Look.sword_cols(skin, kind)
	var dir := (land - from).normalized() if from.distance_to(land) > 0.05 else Vector3.DOWN
	_place_sword(s, land - dir * Fx.SWORD_LEN * k * 0.74, dir, k)      # 钉进去四分之一
	s["st"] = 3
	s["die"] = S4_FIN + 0.03 + 0.02 * float(j)
	Fx.beam(from, land, cols, (0.42 if kind == 1 else 0.28), 0.03, 0.18)
	Fx.land_fx(land, cols[1], false, 1.3 if kind == 1 else 1.0, _ground)
	if _ground:
		Fx.crack(land, cols[1], 1.25, maxf(S4_FIN - t, 0.1))
	_sfx("blade_cut", -9.0, 1.15 + 0.05 * float(j))
	if not _live:
		return
	var last := j == _n - 1
	var u := U4_RAIN / float(_n)
	var o := {"dir": _face(), "stop": 0.05 if last else (0.02 if j % 3 == 2 else 0.0), "trauma": 0.09 if last else 0.025, "stun": 0.9,
			"kb": 0.3, "pstun": 0.4, "gd": 0.5, "ranged": true}
	var c := _plane + Vector3.UP
	if _has_t():
		var tc := Proj.aim_of(target)
		if Vector2(tc.x - _plane.x, tc.z - _plane.z).length() <= 3.4 + Proj.body_r(target) and absf(tc.y - c.y) < 4.0:
			var res := _hit(target, u, 0, o)
			if res == 0 or res == 2:
				Sfx.play("hit", -7.0, 1.1 + 0.05 * float(j))
	_splash(c, 3.0, u, o)


func _s4_fin() -> void:
	var c := _center()
	var f := _face()
	var col := _tint()
	var mc := col
	# 收尾的回旋斩：冷的蓝白一圈，钉着的剑跟着一柄柄收回去（_update_swords 里按 die 收）
	_slash(c + f * 0.6, f, _swing(1.0, 0.0), 3.7, 8, 330, 0.45)
	Fx.wind(c, 12, col, 1.3)
	if HeroFx.ok() and Vfx.mute < 1:
		Vfx.space_ring(c, 3.2, mc, 0.4, 0.06)
		if not _ground:
			CgFx.ring_warp(_plane, Vector3.UP, 3.6, mc, 0.4, 0.07)
	_strike(c + f * 0.8, _swing(1.0, 0.0), 300.0, 0.0)
	_sfx("swing_heavy", -3.0, 1.25)
	if _live:
		var o := {"stop": 0.07, "trauma": 0.3, "push": 0.05, "stun": 0.9, "kb": 2.0, "pstun": 0.6, "swing": _swing(1.0, 0.0)}
		var one := o.duplicate()
		one["reach"] = 1.6
		_hit(target, U4_FIN, 1, one)
		_splash(c, 3.6, U4_FIN, o)
		var st: Dictionary = kit.get("stat")
		st["gj_cut"] = int(st.get("gj_cut", 0)) + 1
		kit.call("guijian", S4_GJ)
	elif kit == null:
		CgFx.hit_fx(_strike_pt(), _swing(1.0, 0.0), f, col, false, false)


# ---------- 别人机器上（kit_canghong2.remote_fx 转过来） ----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, packed: float, _col: Color) -> void:
	if not HeroFx.ok():
		return
	var tree := Vfx.root.get_tree()
	if kind == FX_M1X:
		for n: Node in tree.get_nodes_in_group(GROUP):
			if n.get("kit") == null and (n.get("_origin") as Vector3).distance_to(pos) < 16.0:
				n.call("abort")
		return
	if kind != FX_M1:
		return
	var look := Look.unpack(packed)
	var roll: float = look[2]
	var s := int(fmod(roll, 10.0))
	if s < 1 or s > 4:
		return
	var awake := int(fmod(floorf(roll / 10.0), 10.0)) == 1
	var ground := int(fmod(floorf(roll / 100.0), 10.0)) == 1
	var dist := floorf(roll / 1000.0) * 0.1
	var w: Node3D = null
	var bd := 8.0
	for n: Node in tree.get_nodes_in_group("remote_players"):
		if n is Node3D:
			var dd := (n as Node3D).global_position.distance_to(pos)
			if dd < bd:
				bd = dd
				w = n
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var show: Node = (load(SELF) as GDScript).new()
	show.set("skin", look[0])
	show.set("mine", look[1])
	show.call("setup_remote", s, awake, w, pos, pos + d * dist, ground)
	Vfx.root.add_child(show)


static func warm_nodes() -> Array:
	return Fx.warm_nodes()
