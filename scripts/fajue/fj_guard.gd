extends Node
## 法诀 · 破法：守方怎么接对面飞来的法术。
##   · 按住「御」、法术从正面来 → 挡下（护体上荡一圈、法术碎掉），每挡一道扣一点灵力（越重越贵）；灵力不够挡不住。
##   · 法术到身前那一下**刚按下**「御」（弹反窗口 0.2 秒）→ 弹反：法术换主人、掉头飞回放它的人，伤害 ×1.15，一个窗口最多弹三道。
##     乱按没用：窗口里一道都没弹到，接下来 0.45 秒按了也不开窗口。
## 守的是谁：本机主角（for_player，按真实按键）或 AI 陪练（for_ai，按它自己的水平掷骰子）。挂在守方节点下面，每帧扫一遍
## 「正朝自己飞来的敌方法术」（FjClash.live()）。
## 联机：对面飞来的是画面，伤害是对面机器上那道真法术打到本机木偶后经网络过来的。本机挡下 / 弹回一道画面时记一笔「抵消」，
## 0.7 秒内过来的一下法诀伤害（命中包里带 fj）按这一笔抵掉；同时发 163 号画面让对面把它那道真法术收掉。
## 故意不写 class_name。

const FjClash := preload("res://scripts/fajue/fj_clash.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjCast := preload("res://scripts/fajue/fj_cast.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const CombatWord := preload("res://scripts/combat_word.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")

const REACH := 2.3              # 离身体多近开始判（另加法术自己的半径）
const PARRY := 0.2
const PARRY_MAX := 3
const LOCKOUT := 0.45
const FRONT := 0.26             # 挡：法术要在身前这个余弦以内（约 ±75°）
const CREDIT_KEEP := 0.7

var owner3d: Node3D             # 守方（主角 / AI）
var team := 0
var ctx: RefCounted             # 守方自己的法诀 ctx（弹反之后法术归它）
var is_ai := false
var skill := 0.5                # AI 的水平 0 ~ 1
var player: Player              # 本机主角（扣灵力、看按键、判伤害）
var force := ""                  # 自检：AI 每道都按这个来（parry / block / none）

var parried := 0                # 自检用
var blocked := 0
var absorbed := 0
var _press_t := -10.0
var _parry_left := 0
var _lock := 0.0
var _open := false
var _seen := {}                 # AI：每道法术只掷一次骰子 {实例号: 结果}
var _credits: Array = []        # 抵消（真实时间秒）


static func for_player(p: Player, c: RefCounted) -> Node:
	var g: Node = (load("res://scripts/fajue/fj_guard.gd") as GDScript).new()
	g.set("owner3d", p)
	g.set("player", p)
	g.set("ctx", c)
	g.set("team", 0)
	g.name = "FjGuard"
	return g


static func for_ai(foe: Node3D, c: RefCounted, skill_v: float) -> Node:
	var g: Node = (load("res://scripts/fajue/fj_guard.gd") as GDScript).new()
	g.set("owner3d", foe)
	g.set("ctx", c)
	g.set("team", 1)
	g.set("is_ai", true)
	g.set("skill", skill_v)
	g.name = "FjGuard"
	return g


static func now() -> float:
	return Time.get_ticks_msec() * 0.001


func _center() -> Vector3:
	if owner3d is Player:
		return (owner3d as Player).center()
	if owner3d.has_method("center"):
		return owner3d.call("center")
	return owner3d.global_position + Vector3(0.0, 1.0, 0.0)


func _facing() -> Vector3:
	if owner3d is Player:
		var p := owner3d as Player
		if p.st == Player.St.AIR and p.air != null:
			return p.air.call("_fwd")
		var f := -p.facing_basis().z
		f.y = 0.0
		return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var b := owner3d.global_basis
	var f2 := -b.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-4 else Vector3.FORWARD


func _guard_held() -> bool:
	if is_ai:
		return false
	return Input.is_action_pressed("guard") and not player.dead


## 外部（AI 大脑 / 自检）按一下「御」
func press() -> void:
	if _lock > 0.0:
		return
	_press_t = now()
	_parry_left = PARRY_MAX
	_open = true


func _process(dt: float) -> void:
	if owner3d == null or not is_instance_valid(owner3d) or not FjFx.ok():
		return
	dt = minf(dt, 0.05)
	_lock = maxf(_lock - dt, 0.0)
	var t := now()
	if not is_ai and Input.is_action_just_pressed("guard") and not player.dead:
		press()
	# 窗口过了一道都没弹到：锁一会儿（乱按不灵）
	if _open and t - _press_t > PARRY:
		_open = false
		if _parry_left == PARRY_MAX:
			_lock = LOCKOUT
	while not _credits.is_empty() and t - float(_credits[0]) > CREDIT_KEEP:
		_credits.pop_front()
	var c := _center()
	var fwd := _facing()
	for v: Variant in FjClash.live():
		if not is_instance_valid(v):
			continue
		var p := v as Node3D
		if not bool(p.call("clashable")):
			continue
		var pt := int(p.call("team"))
		if pt < 0 or pt == team:
			continue
		var to := c - p.global_position
		var d := to.length()
		var reach := REACH + float(p.call("clash_r"))
		if d > reach:
			continue
		var pdir: Vector3 = p.get("_dir")
		if d > 1.2 and pdir.dot(to) <= 0.0:
			continue          # 擦身而过的不管
		_meet(p, c, fwd, to, t)


func _meet(p: Node3D, c: Vector3, fwd: Vector3, to: Vector3, t: float) -> void:
	var parry := t - _press_t <= PARRY and _parry_left > 0
	var hold := _guard_held()
	if is_ai:
		var id := p.get_instance_id()
		if not _seen.has(id):
			var r := randf()
			_seen[id] = "parry" if r < skill * 0.32 else ("block" if r < skill * 0.32 + skill * 0.42 else "none")
			if force != "":
				_seen[id] = force
			if _seen.size() > 64:
				_seen.clear()
		parry = str(_seen.get(id, "none")) == "parry"
		hold = str(_seen.get(id, "none")) == "block"
	if parry:
		_reflect(p, c)
		return
	if hold:
		var from := -to.normalized()
		if from.dot(fwd) < FRONT and not is_ai:
			return            # 从背后 / 侧后来的挡不住
		var cost := 1.5 + float(p.call("weight")) * 1.2
		if player != null and not is_ai:
			if player.mp < cost:
				return        # 灵力不够：挡不住
			player.mp -= cost
			if player.caster != null:
				player.caster.hold_regen()
		_block(p, c, from)


## 挡下：护体上荡一圈、法术碎掉
func _block(p: Node3D, c: Vector3, from: Vector3) -> void:
	blocked += 1
	var at := c + from * 0.9
	var ghost := _is_ghost(p)
	p.call("clash_break", at, -from)
	if FjFx.ok():
		var col := Color(0.85, 0.92, 1.0)
		CgFx.ring_warp(at, from, 1.3, col, 0.3, 0.05)
		Vfx.glint(at, Color(1.0, 0.97, 0.9), 0.8)
		Vfx.line_sparks(at, from, Color(1.0, 0.93, 0.8), 6, 8.0, 70.0, 0.25)
	Sfx.play("fj_block", -4.0, randf_range(0.95, 1.1))
	if not is_ai:
		ctx.call("trauma", 0.06)
	if ghost:
		_credits.append(now())
		HeroFx.send(player if player != null else owner3d, FjCast.FX_GUARD, at, Vector3.ZERO, 0.0)


## 弹反：换主人、掉头飞回去
func _reflect(p: Node3D, c: Vector3) -> void:
	parried += 1
	_parry_left -= 1
	var ghost := _is_ghost(p)
	var src := _source_of(p)
	var at := p.global_position
	var back: Vector3
	if src != null and is_instance_valid(src):
		var sc: Vector3 = src.call("center") if src.has_method("center") else src.global_position + Vector3(0.0, 1.0, 0.0)
		back = (sc - at).normalized()
	else:
		back = -(p.get("_dir") as Vector3)
	p.call("convert_to", ctx, src, back)
	if FjFx.ok():
		var gold := Color(1.0, 0.86, 0.5)
		CgFx.ring_warp(at, back, 1.7, gold, 0.36, 0.065)
		Vfx.glint(at, Color(1.0, 0.95, 0.75), 1.4)
		CgFx.needles(at, back, 3, gold, false, 2.2, 0.26, 0.07, 10)
		Vfx.space_ring(at, 1.4, gold, 0.34, 0.05)
		CombatWord.pop("反", at + Vector3(0.0, 0.9, 0.0), gold, 0.9)
	Sfx.play("fj_parry", -2.0, randf_range(0.97, 1.05))
	if not is_ai:
		ctx.call("hitstop", 0.05)
		ctx.call("trauma", 0.12)
		ctx.call("punch", 2.0)
	if ghost:
		_credits.append(now())
		var who: Node = player if player != null else owner3d
		HeroFx.send(who, FjCast.FX_GUARD, at, Vector3.ZERO, 1.0)
		# 弹回去的那道现在是本机的真法术：照常广播，让对面看见它飞回来
		var spec: Dictionary = p.get("spec")
		HeroFx.send(who, FjCast.FX_CAST, at, back, float(FjDefs.encode(spec)))


func _is_ghost(p: Node3D) -> bool:
	var pc: RefCounted = p.get("ctx")
	return pc != null and bool(pc.get("ghost"))


## 这道法术是谁放的：AI 的 = ctx.who；对面真人的画面 = 离它出手点最近的那个联机木偶
func _source_of(p: Node3D) -> Node3D:
	var pc: RefCounted = p.get("ctx")
	if pc == null:
		return null
	if bool(pc.get("ghost")):
		return (load("res://scripts/fajue/fj_peers.gd") as GDScript).call("puppet_near", pc.get("anchor"), 30.0)
	var w: Variant = pc.get("who")
	return w if is_instance_valid(w) else null


## 对面经网络打过来一下法诀伤害：要不要抵掉（本机刚挡下 / 弹回过一道画面）。返回 true = 抵掉
func absorb_net(info: Dictionary) -> bool:
	if _credits.is_empty():
		# 画面还没到身前、伤害先到了：这一刻正按着「御」正对着 / 正在弹反窗口里也算挡下
		var t := now()
		if t - _press_t <= PARRY + 0.1 or _guard_held():
			var from: Vector3 = -(info.get("dir", Vector3.ZERO) as Vector3)
			if from.length_squared() < 1e-4 or from.normalized().dot(_facing()) >= FRONT or t - _press_t <= PARRY + 0.1:
				absorbed += 1
				_credits.append(t)       # 那道画面待会儿到了也照挡
				return true
		return false
	_credits.pop_front()
	absorbed += 1
	return true


## 对面挡下 / 弹回了本机放的一道：把本机那道真法术收掉（它在对面那边已经没了）
static func on_remote_guard(pos: Vector3, kind: int) -> void:
	var best: Node3D = null
	var bd := 4.5
	for v: Variant in FjClash.live():
		if not is_instance_valid(v):
			continue
		var p := v as Node3D
		if not bool(p.call("local_owned")) or not bool(p.call("clashable")):
			continue
		var d := p.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = p
	if best != null:
		best.call("clash_break", best.global_position, Vector3.UP)
	if FjFx.ok():
		var col := Color(1.0, 0.86, 0.5) if kind == 1 else Color(0.85, 0.92, 1.0)
		Vfx.glint(pos, col, 1.0)
		CgFx.ring_warp(pos, Vector3.UP, 1.3, col, 0.3, 0.05)
		if kind == 1:
			CombatWord.pop("反", pos + Vector3(0.0, 0.9, 0.0), col, 0.9)
