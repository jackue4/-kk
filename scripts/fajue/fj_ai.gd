extends Node
## 法诀 · AI 陪练会斗法：挂在 air_foe（AI 修士）下面的一颗「法诀脑子」。它自己的身法 / 拳脚照旧，这颗脑子只管四件事：
##   1. 出手：带一条和自己境界相配的诀链（有的带神通），隔一会儿朝主角放一个出手单元，肩上同样一面诀盘（主角能读它的诀）；
##   2. 对射：主角的法术朝它飞来、它手上又有一发 → 照着那道法术的来路放出去，半路对撞（弹幕对轰）；
##   3. 破法：主角的法术到身前，按水平掷骰子 —— 弹反 / 挡下 / 硬吃（fj_guard.gd 的 AI 版）；
##   4. 读诀：主角刚放出化巨 / 天降 / 神通这种大的，按水平瞬身躲开。
## 灵力是它自己的一份（100，每秒回 12），不动 air_foe 自己那份（那份管瞬身 / 追击）。
## 挂法：FjAi.attach(foe)（擂台陪练入场时调一下）。故意不写 class_name。

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const FjCtx := preload("res://scripts/fajue/fj_ctx.gd")
const FjCast := preload("res://scripts/fajue/fj_cast.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjWheel := preload("res://scripts/fajue/fj_wheel.gd")
const FjGuard := preload("res://scripts/fajue/fj_guard.gd")
const FjClash := preload("res://scripts/fajue/fj_clash.gd")
const Combat := preload("res://scripts/combat.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

const MP_MAX := 100.0
const MP_REGEN := 12.0
const NAME := "FjAi"
## AI 的诀谱（按诀位数挑放得下的；水平高的偏爱长的）
const CHAINS := [
	["sword", "ice", "sword"],
	["tri", "sword", "ice"],
	["seek", "ice", "sword"],
	["orbit", "tri", "sword", "ice"],
	["giant", "sword", "tri", "ice"],
	["twin", "sword", "ice", "seek", "sword"],
	["sky", "linger", "ice", "tri", "sword"],
	["tri", "tri", "seek", "sword", "ice", "ice"],
]

var foe: Node3D
var player: Player
var ctx: RefCounted
var rules: RefCounted
var wheel: Node3D
var guard: Node
var chain: Array = []
var units: Array = []
var comp: Dictionary = {}
var ptr := 0
var cd := 0.8
var mp := MP_MAX
var casts := 0                  # 自检用
var counters := 0
var dodges := 0
var force_chain: Array = []     # 自检：指定诀链
var calm := false               # 自检：不主动出手（只对射 / 破法）

var _think := 0.0
var _dodge_cd := 0.0
var _aim := Vector3.FORWARD


static func attach(f: Node3D) -> Node:
	if f == null or not is_instance_valid(f):
		return null
	var old := f.get_node_or_null(NAME)
	if old != null:
		return old
	var a: Node = (load("res://scripts/fajue/fj_ai.gd") as GDScript).new()
	a.name = NAME
	a.set("foe", f)
	f.add_child(a)
	return a


func _ready() -> void:
	player = foe.get("player") as Player
	ctx = FjCtx.for_foe(foe, player)
	rules = FjRules.new()
	ctx.set("rules", rules)
	var sk := _skill()
	guard = FjGuard.for_ai(foe, ctx, sk)
	add_child(guard)
	reload()
	if player != null:
		player.melee.combat_event.connect(_on_player_event)


func _skill() -> float:
	var s := float(foe.get("skill"))
	return clampf(s if s >= 0.0 else 0.5, 0.0, 1.0)


func _realm() -> int:
	if foe.has_method("tier_realm"):
		return int(foe.call("tier_realm"))
	return player.realm_idx if player != null else 2


func reload() -> void:
	var n := FjDefs.slots_of(_realm())
	if not force_chain.is_empty():
		chain = force_chain.duplicate()
	else:
		var fit: Array = []
		for c: Array in CHAINS:
			if c.size() <= n:
				fit.append(c)
		var sk := _skill()
		# 水平高的从长的里挑
		var lo := int(floor(float(fit.size() - 1) * sk * 0.6))
		chain = (fit[randi_range(lo, fit.size() - 1)] as Array).duplicate()
	rules.call("set_xinfa", ["chain"] if _realm() >= 2 else [])
	rules.set("mp_k", MP_MAX / 90.0)      # 和主角同一个口径：灵力消耗 × 灵力池 / 90（fj_rules.mp_k），一池子放得出的发数和主角一样
	comp = rules.call("compile", chain)
	units = comp["units"]
	ptr = 0
	_sync_wheel()


func _exit_tree() -> void:
	if is_instance_valid(wheel):
		wheel.queue_free()


func _ensure_wheel() -> void:
	if is_instance_valid(wheel) or not FjFx.ok():
		return
	wheel = FjWheel.new()
	wheel.set("who", foe)
	wheel.set("center_fn", Callable(foe, "center"))
	wheel.set("aim_fn", func() -> Vector3: return _aim)
	Vfx.root.add_child(wheel)
	_sync_wheel()


func _sync_wheel() -> void:
	if not is_instance_valid(wheel):
		return
	wheel.call("set_state", units.size(), units.size() - ptr, _next_spell())
	wheel.call("set_art", str((units[ptr % units.size()] as Dictionary).get("art", "")) != "" if not units.is_empty() else false)


func _next_spell() -> String:
	if units.is_empty():
		return ""
	return str(((units[ptr % units.size()] as Dictionary)["spells"] as Array)[0])


## 它这会儿能不能出手（被打飞 / 倒地 / 对波 / 被擒…… 都不行）
func _can() -> bool:
	if not bool(foe.get("ai_enabled")) or not bool(foe.call("is_alive")) or Combat.frozen():
		return false
	if player == null or not is_instance_valid(player) or player.dead:
		return false
	var st := str(foe.call("state_name")) if foe.has_method("state_name") else ""
	return not (st in ["硬直", "击飞", "坠地", "溃散", "飞剑对波", "浮空", "破防", "被擒", "抡摔", "拳劲对拼"])


func _process(dt: float) -> void:
	if foe == null or not is_instance_valid(foe):
		queue_free()
		return
	_ensure_wheel()
	dt = minf(dt, 0.05)
	rules.call("tick", dt)
	mp = minf(mp + MP_REGEN * dt, MP_MAX)
	cd = maxf(cd - dt, 0.0)
	_dodge_cd = maxf(_dodge_cd - dt, 0.0)
	if is_instance_valid(wheel):
		wheel.visible = bool(foe.call("is_alive"))
		wheel.set("show_to", 1.0 if bool(foe.call("is_alive")) else 0.0)
		wheel.call("set_mult", float(rules.call("mult_now")))
	if player != null and is_instance_valid(player):
		var to: Vector3 = player.center() - (foe.call("center") as Vector3)
		if to.length_squared() > 0.01:
			_aim = to.normalized()
	if units.is_empty() or not _can():
		return
	_think -= dt
	if _think > 0.0:
		return
	_think = 0.12
	var sk := _skill()
	# 2. 对射：主角的法术正朝我飞来
	var inc := _incoming()
	if inc != null and cd <= 0.0 and randf() < 0.45 + 0.5 * sk:
		var ip := inc.global_position
		var iv: Vector3 = inc.get("_dir")
		var spd := float((inc.get("spec") as Dictionary).get("speed", 30.0))
		var meet := ip + iv * spd * 0.12
		if _cast((meet - (foe.call("center") as Vector3)).normalized(), null, true):
			counters += 1
			return
	# 1. 出手
	if calm or cd > 0.0:
		return
	var d := player.center().distance_to(foe.call("center") as Vector3)
	if d < 4.5 or d > 46.0:
		return
	if randf() < 0.42 + 0.4 * sk:
		_cast(_aim, player)


## 主角的法术里，最近一道正朝我飞来、还在 4 ~ 20 米外的
func _incoming() -> Node3D:
	var c: Vector3 = foe.call("center")
	var best: Node3D = null
	var bd := 26.0
	for v: Variant in FjClash.live():
		if not is_instance_valid(v):
			continue
		var p := v as Node3D
		if int(p.call("team")) != 0 or not bool(p.call("clashable")):
			continue
		var to := c - p.global_position
		var d := to.length()
		if d < 4.0 or d > bd:
			continue
		if (p.get("_dir") as Vector3).dot(to / d) < 0.55:
			continue
		bd = d
		best = p
	return best


## 放下一个出手单元（照 fj_caster 的规矩：扣灵力、转间隔、一轮完了回气）
func _cast(aim: Vector3, target: Node3D, straight := false) -> bool:
	var u: Dictionary = units[ptr]
	var need := float(u["mp"])
	if mp < need:
		return false
	mp -= need
	var plan: Dictionary = rules.call("cast", ptr, mp / MP_MAX)
	var from: Vector3 = wheel.call("muzzle") if is_instance_valid(wheel) else (foe.call("center") as Vector3) + Vector3(0.0, 0.7, 0.0)
	for gi in (plan["specs"] as Array).size():
		var spec: Dictionary = (plan["specs"] as Array)[gi]
		var origin := from
		var side := 1.0
		if gi % 2 == 1 and is_instance_valid(wheel):
			origin = wheel.call("other_side")
			side = -1.0
		var a := aim
		if target != null:
			var tp: Vector3 = (target as Player).center() if target is Player else Proj.aim_of(target)
			var to := tp - origin
			if to.length_squared() > 0.25:
				a = to.normalized()
		FjCast.fire(ctx, spec, origin, a, target, {"side": side, "straight": straight})
	if is_instance_valid(wheel):
		wheel.call("kick", aim, 1.0)
	casts += 1
	ptr += 1
	cd = maxf(float(u["delay"]) * float(plan["delay_k"]), 0.18) + randf_range(0.05, 0.35) * (1.0 - _skill())
	if ptr >= units.size():
		ptr = 0
		rules.call("cycle_end")
		cd = maxf(cd, float(comp["recharge"]) + 0.3)
		if is_instance_valid(wheel):
			wheel.call("recharge", cd)
	_sync_wheel()
	return true


## 4. 读诀：主角放出大的（化巨 / 天降 / 神通）→ 按水平瞬身躲
func _on_player_event(ev: String, info: Dictionary) -> void:
	if ev != "fajue_cast" or _dodge_cd > 0.0 or not _can():
		return
	var fj: Variant = player.get("fajue")
	if fj == null:
		return
	var big := false
	for sp: Variant in (info.get("specs", []) as Array):
		var s: Dictionary = sp
		if int(s.get("giant", 0)) > 0 or int(s.get("sky", 0)) > 0 or str(s.get("art", "")) != "":
			big = true
	if not big:
		return
	if randf() < 0.25 + 0.45 * _skill() and foe.has_method("_vanish_behind"):
		_dodge_cd = 3.5
		if bool(foe.call("_vanish_behind")):
			dodges += 1
