extends Node
## 法诀 · 出手的人（挂在主角下面，名 "Fajue"）。按一下「诀」（键盘 L / 鼠标中键 / 触屏「诀」）= 放出诀链里的下一个出手单元：
## 扣灵力、转出手间隔、指针往后挪；一轮放完诀盘回转（回气）再从头。地上、空中都能放。
## **不碰主角的身体 / 骨架**（2026-12-01 修：原来出手时往右臂上叠一个并指的姿势，地面上主角跑的是模型自带的动画、没人把手臂摆回去，
## 手臂连同手里的剑就停在上一次出手的方向——目标在身后时剑跑到身后）。出手的动作全在诀盘上。遁光 / 空间跳跃时诀盘收起、放不了。
## 诀链读 fj_store.gd（存档），诀位数跟境界走；数值走老机制：伤害 = 招式单位 × 境界底数，灵力 = player.mp。
## 故意不写 class_name。

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const Unl := preload("res://scripts/unlocks.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjCtx := preload("res://scripts/fajue/fj_ctx.gd")
const FjCast := preload("res://scripts/fajue/fj_cast.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjWheel := preload("res://scripts/fajue/fj_wheel.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const CombatWord := preload("res://scripts/combat_word.gd")
const FjPeers := preload("res://scripts/fajue/fj_peers.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")

const BUFFER := 0.25        # 按早了记这么久，一能放就放
## 放一道法诀后多久才开始回气（2026-12-01 各境界实测后定的：0.8 → 0.35，见 _tasks/fajue/bench_report.md）
const REGEN_HOLD := 0.35
const AIM_R := 40.0

var player: Player
var ctx: RefCounted
var chain: Array = []
var comp: Dictionary = {}
var units: Array = []
var ptr := 0
var cd := 0.0
var cd_full := 0.0
var recharging := false
var wheel: Node3D
var rules: RefCounted         # 规则引擎：神通 + 心法（fj_rules.gd）
var casts := 0              # 自检用：一共放了几个单元
var fizzles := 0

var _buf := -1.0
var _aim := Vector3.FORWARD
var _off := false
var _echo: Array = []         # 心法「回响」：等着再放一遍的那一发
var _echo_t := 0.0
var _echo_spells: Array = []
var _state_t := 0.0          # 读诀：多久没把诀盘状态发给别人了
var _state_off: int = FjPeers.encode_state("", 0, 0, false, false, 1.0)      # 「诀盘收着」
var _state_last := _state_off


func _ready() -> void:
	name = "Fajue"
	process_priority = 3
	if player == null:
		player = get_parent() as Player
	ctx = FjCtx.for_player(player)
	rules = FjRules.new()
	ctx.set("rules", rules)
	_off = OS.get_cmdline_user_args().has("--no-fajue")
	player.realm_changed.connect(func(_i: int) -> void: reload())
	reload()


## 重新读诀链（进游戏 / 改了诀链 / 境界变了）
func reload() -> void:
	chain = FjStore.chain(player.realm_idx)
	rules.call("set_xinfa", FjStore.xinfa(player.realm_idx))
	rules.set("mp_cap", player.mp_max())
	rules.set("mp_k", player.mp_max() / 90.0)      # 灵力消耗跟着灵力池放大（fj_rules.mp_k）
	comp = rules.call("compile", chain)
	units = comp["units"]
	_echo = []
	ptr = 0
	recharging = false
	cd = minf(cd, 0.2)
	_sync_wheel()


var _unl_ms := 0             # 开放过了：半秒内不再查等级表


func _open() -> bool:
	var now := Time.get_ticks_msec()
	if now < _unl_ms:
		return true
	if not Unl.has("fajue"):
		return false
	_unl_ms = now + 500
	return true


func has_units() -> bool:
	return not _off and not units.is_empty() and _open()      # 2026-12-02 按等级开放：没开放时诀盘、诀键都不露


## 下一个出手单元里打头的那道法术（"" = 没有）
func next_spell() -> String:
	if units.is_empty():
		return ""
	var u: Dictionary = units[ptr % units.size()]
	return str((u["spells"] as Array)[0])


func next_glyph() -> String:
	var s := next_spell()
	return str(FjDefs.SPELLS[s]["glyph"]) if s != "" else "诀"


func next_mp() -> float:
	if units.is_empty():
		return 0.0
	return float((units[ptr % units.size()] as Dictionary)["mp"])


## 0 = 能放；> 0 = 还在转（出手间隔 / 回气）
func cd_ratio() -> float:
	if cd <= 0.0 or cd_full <= 0.0:
		return 0.0
	return clampf(cd / cd_full, 0.0, 1.0)


## 2026-12-03 法诀成了三把武器之一：手里拿着法诀才挂诀盘（player.weapon；没接武器的老演示 / 试诀台 = 一直算拿着）
func held() -> bool:
	var w: Variant = player.get("weapon") if player != null else null
	return w == null or str(w) == "" or str(w) == "fajue"


func usable() -> bool:
	return has_units() and player.mp >= next_mp() and _can()


func units_left() -> int:
	return units.size() - ptr


func _can() -> bool:
	if player == null or player.dead or player.is_downed():
		return false
	if player.ult != null and player.ult.active:
		return false
	if get_tree().paused or stowed():
		return false
	return true


## 遁光赶路 / 起飞俯冲途中：诀盘收起来、法术放不了（高速时盘跟在身边一卡一卡，用户点名要藏）
func stowed() -> bool:
	if player.dun_active or player.st == Player.St.FLY or player.st == Player.St.DIVE or player.st == Player.St.TAKEOFF:
		return true
	return false


func _ensure_wheel() -> void:
	if is_instance_valid(wheel) or not HeroFx.ok() or _off:
		return
	wheel = FjWheel.new()
	wheel.set("who", player)
	wheel.set("center_fn", Callable(player, "center"))
	wheel.set("aim_fn", Callable(self, "_idle_aim"))
	Vfx.root.add_child(wheel)
	_sync_wheel()


func _sync_wheel() -> void:
	_send_state(true)
	if not is_instance_valid(wheel):
		return
	wheel.set("realm_k", 1.0 + 0.035 * float(player.realm_idx))
	wheel.call("set_state", units.size(), units.size() - ptr, next_spell())
	wheel.call("set_art", next_art() != "")


## 下一个出手单元是不是神通（"" = 不是）
func next_art() -> String:
	if units.is_empty():
		return ""
	return str((units[ptr % units.size()] as Dictionary).get("art", ""))


## 诀盘现在露不露：拿着别的武器、赶路、倒下都收着，本机和别人看到的一样
func _wheel_on() -> bool:
	return held() and not stowed() and has_units() and player.visible and not player.dead


## 读诀：把诀盘状态发给别人（变了马上发，没变每秒一次）
func _send_state(changed: bool) -> void:
	if player == null or _off:
		return
	var on := _wheel_on()
	# 诀盘收着：只告诉别人一次「没有了」，之后不再发；这一包丢了，对面三秒收不到新的也会自己收掉
	if not on and _state_last == _state_off:
		return
	var code: int = _state_off if not on else FjPeers.encode_state(next_spell(), units.size() - ptr, units.size(), recharging, next_art() != "",
			float(rules.call("mult_now")) if rules != null else 1.0)
	if not changed and code == _state_last and _state_t < 1.0:
		return
	_state_last = code
	_state_t = 0.0
	HeroFx.send(player, FjCast.FX_STATE, player.center(), _aim, float(code))


## 平时诀盘朝哪：跟着镜头的水平朝向
func _idle_aim() -> Vector3:
	if is_instance_valid(player.cam):
		return player.cam.flat_forward()
	return Vector3.FORWARD


# ------------------------------------------------------------------ 按键

func press() -> void:
	if not has_units() or not _can() or not Unl.has("fajue"):
		return      # 2026-12-02 按等级开放：法诀筑基三层开放（unlocks.gd）
	Unl.mark_used("fajue")
	if cd > 0.0:
		_buf = BUFFER
		return
	_cast()


func _process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_ensure_wheel()
	var rdt := minf(dt, 0.05)
	rules.call("tick", rdt)
	_state_t += rdt
	if _state_t >= 1.0 or _wheel_on() != (_state_last != _state_off):
		_send_state(false)
	if not _echo.is_empty():
		_echo_t -= rdt
		if _echo_t <= 0.0:
			var es := _echo
			_echo = []
			if _can():
				_fire_specs(es, _echo_spells)
	if cd > 0.0:
		cd -= rdt
		if cd <= 0.0:
			cd = 0.0
			if recharging:
				recharging = false
				_sync_wheel()
	if _buf > 0.0:
		_buf -= rdt
		if cd <= 0.0 and _can():
			_buf = -1.0
			_cast()
	if is_instance_valid(wheel):
		wheel.visible = player.visible and not player.dead
		wheel.set("show_to", 1.0 if (held() and not stowed() and has_units()) else 0.0)
		wheel.call("set_mult", float(rules.call("mult_now")))


func _cast() -> void:
	var u: Dictionary = units[ptr]
	var mp := float(u["mp"])
	if player.mp < mp:
		fizzles += 1
		rules.call("fizzle")
		cd = 0.18
		cd_full = 0.18
		if is_instance_valid(wheel):
			wheel.call("fizzle")
		ctx.call("sfx", "block", -12.0, 0.8)
		return
	var plan: Dictionary = rules.call("cast", ptr, player.mp / maxf(player.mp_max(), 1.0))
	player.mp = maxf(player.mp - mp, 0.0)
	if player.caster != null:
		# 放法诀只停 REGEN_HOLD 秒回气（老规矩是 0.8 秒：一直按的话便宜的法术一口气都回不上来，实测十二秒里哑火三十来次）
		player.caster.set("_regen_wait", maxf(float(player.caster.get("_regen_wait")), REGEN_HOLD))
	casts += 1
	_fire_specs(plan["specs"] as Array, u["spells"] as Array)
	# 心法触发了就在诀盘上冒个字（只挑「这一下不一样」的那两条）
	var tags: Array = rules.get("last_tags")
	if is_instance_valid(wheel):
		if tags.has("charge"):
			CombatWord.pop("蓄势", wheel.global_position + Vector3(0.0, 0.9, 0.0), Color(1.0, 0.84, 0.45), 0.85)
		elif tags.has("third"):
			CombatWord.pop("三才", wheel.global_position + Vector3(0.0, 0.9, 0.0), Color(0.8, 0.66, 1.0), 0.85)
	if bool(plan["echo"]):
		_echo = rules.call("echo_specs", plan["specs"])
		_echo_spells = u["spells"]
		_echo_t = 0.2
	ptr += 1
	cd = float(u["delay"]) * float(plan["delay_k"])
	if ptr >= units.size():
		ptr = 0
		recharging = true
		rules.call("cycle_end")
		cd = maxf(cd, float(comp["recharge"]) * (0.7 if player != null and bool(player.get_meta("gear_chant4", false)) else 1.0))      # 2026-12-10 装备：咏唱 4 件回转快 30%
		if is_instance_valid(wheel):
			wheel.call("recharge", cd)
	cd_full = cd
	_sync_wheel()


## 瞄谁：空战里用空战的索敌（镜头锁定优先），地上找最近的；没人就顺着镜头方向放
func _pick() -> Node3D:
	if player.st == Player.St.AIR:
		var t: Node3D = player.air.pick_target()
		if t != null:
			return t
	return Proj.pick_target(player, AIM_R, null)


func _free_aim() -> Vector3:
	var cam := player.cam
	if not is_instance_valid(cam):
		return Vector3.FORWARD
	if player.st == Player.St.GROUND:
		return (cam.flat_forward() + Vector3.UP * 0.03).normalized()
	var d: Vector3 = cam.look_basis() * Vector3.FORWARD
	# 镜头在身后偏上、往下看：照直放会扎进地里，抬平一些
	d.y = clampf(d.y + 0.22, -0.3, 0.8)
	return d.normalized()


## 把这一发的几道法术放出去（specs = 规则引擎算好的参数副本）
func _fire_specs(groups: Array, spells: Array) -> void:
	var target := _pick()
	var from: Vector3 = wheel.call("muzzle") if is_instance_valid(wheel) else player.center() + Vector3(0.0, 0.6, 0.0)
	var aim := _free_aim()
	if target != null:
		var to := Proj.aim_of(target) - from
		if to.length_squared() > 0.25:
			aim = to.normalized()
	_aim = aim
	var heavy := 0.0
	for gi in groups.size():
		var spec: Dictionary = groups[gi]
		var origin := from
		var side := 1.0
		if gi % 2 == 1 and is_instance_valid(wheel):
			# 双发的第二道：从另一侧肩头出，那边临时亮一面小盘
			origin = wheel.call("other_side")
			side = -1.0
			FjFx.rune_flash(origin, -aim, 0.42, str(spec["spell"]), 0.12, {"fill": 0.5})
		elif gi >= 2:
			origin = from + Vector3(0.0, 0.5 * float(gi >> 1), 0.0)
		var opts := {"side": side}
		var a := aim
		if target != null and gi > 0:
			var to2 := Proj.aim_of(target) - origin
			if to2.length_squared() > 0.25:
				a = to2.normalized()
		FjCast.fire(ctx, spec, origin, a, target, opts)
		heavy = maxf(heavy, float(int(spec["giant"])))
		# 联机：别人看到同一道
		if int(spec["sky"]) > 0 and int(spec["orbit"]) == 0:
			var pt := Proj.aim_of(target) if target != null else player.center() + Vector3(a.x, 0.0, a.z).normalized() * 14.0
			HeroFx.send(player, FjCast.FX_SKY, origin, pt, float(FjDefs.encode(spec)))
		else:
			HeroFx.send(player, FjCast.FX_CAST, origin, a, float(FjDefs.encode(spec)))
	if is_instance_valid(wheel):
		wheel.call("kick", aim, 1.0 + heavy)
	ctx.call("punch", 1.2 + 3.0 * heavy)
	if heavy > 0.0:
		ctx.call("trauma", 0.14)
	DmgPop.mark_skill(1.6)
	player.melee.combat_event.emit("fajue_cast", {"spells": spells, "specs": groups, "pos": from})


func _exit_tree() -> void:
	if is_instance_valid(wheel):
		wheel.queue_free()
