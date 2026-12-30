extends Node
## 试招临时接管现有施法入口，让正式技能和测试按钮共享命中、冷却及中断逻辑。

const HeroTable := preload("res://scripts/hero_defs.gd")
const InheritTable := preload("res://scripts/inherit/inherit_defs.gd")
const Unlocks := preload("res://scripts/unlocks.gd")
const SpellTable := preload("res://scripts/fajue/fj_defs.gd")
const SpellCast := preload("res://scripts/fajue/fj_cast.gd")
const SpellContext := preload("res://scripts/fajue/fj_ctx.gd")
const SpellRules := preload("res://scripts/fajue/fj_rules.gd")

const PREVIEW_WINDOW := 15.0
const BLADE_CHARGE := 0.65

class TrialFruit extends "res://scripts/fruit_layer.gd":
	func equipped_id(_fresh := false) -> String:
		# 预览本命与正式存档分离，按钮不需要消耗或者先取得灵丹。
		return cur_id

	func slot_unlocked(i: int) -> bool:
		return i >= 0 and i < 4      # 试招四招全开，不看熟练

	func gain_exp(_xp_k: float, _boss := false, _suppressed := false) -> int:
		return 0

class TrialCaster extends "res://scripts/fajue/fj_caster.gd":
	func _ready() -> void:
		# 临时诀链借同一套施法器，避免改写玩家正在使用的诀盘、心法和回气进度。
		ctx = SpellContext.for_player(player)
		rules = SpellRules.new()
		ctx.set("rules", rules)
		rules.set("mp_cap", player.mp_max())
		rules.set("mp_k", player.mp_max() / 90.0)
		comp = rules.call("compile", chain)
		units = comp["units"]
		set_process(false)

	func _send_state(_changed: bool) -> void:
		# 本地试招只运行临时诀链，避免同步到正式战斗。
		pass


var player: Player
var entry: Dictionary = {}
var notice := ""
var _original: Dictionary = {}
var _kit: Node
var _fruit: TrialFruit
var _spell: TrialCaster
var _blade_ctx: RefCounted
var _preview_t := 0.0
var _blade_cd := 0.0
var _melee_cd := 0.0
var _pressed_t := -1.0
var _held_kit: Node
var _held_action := ""
var _aim_delta := Vector2.ZERO
var _test: Node       # 由技能页生成的试招控制器，切换条目时一并清理


func choose(value: Dictionary) -> void:
	clear()
	entry = value
	_blade_cd = 0.0
	_melee_cd = 0.0
	notice = ""


func held() -> bool:
	if _pressed_t >= 0.0 and str(entry.get("kind", "")) == "test_skill" and is_instance_valid(_test):
		# 测试技能的「按住」就是蓄力中；控制器自己取消（面板打开、倒地）后随之失效
		return bool(_test.call("is_charging"))
	return _pressed_t >= 0.0


func has_melee_context() -> bool:
	return not _original.is_empty()


func can_press() -> bool:
	return is_instance_valid(player) and player.is_inside_tree() and not player.dead and not player.is_downed() and not player.ult.active


func press() -> void:
	if str(entry.get("kind", "")) == "test_skill" and held():
		# 测试技能：点一下开始蓄力，蓄力中再点一下释放，期间手可以去转视角
		_pressed_t = -1.0
		_test.call("release")
		return
	if held() or entry.is_empty() or not can_press():
		return
	notice = ""
	_aim_delta = Vector2.ZERO
	_pressed_t = Time.get_ticks_msec() * 0.001
	match str(entry["kind"]):
		"prototype":
			if _blade_cd > 0.0:
				_pressed_t = -1.0
		"spell":
			_press_spell()
		"test_skill":
			_press_test()
		_:
			_press_melee()


func steer(delta: Vector2) -> void:
	if not held():
		return
	if str(entry.get("kind", "")) == "test_skill":
		# 测试技能由镜头瞄准：按住试招键拖动就是转视角（桌面鼠标还没被镜头接管时也能瞄）
		var step := delta - _aim_delta
		_aim_delta = delta
		if is_instance_valid(player.cam):
			player.cam.yaw -= step.x * 0.0052
			player.cam.pitch = clampf(player.cam.pitch - step.y * 0.0052, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)
		return
	_aim_delta = delta.limit_length(96.0)
	if is_instance_valid(_held_kit) and _held_kit.has_method("steer_input"):
		# 和触屏原技能摇杆使用同一横向范围，原型射向则可以同时调整纵向。
		_held_kit.call("steer_input", int(entry["slot"]), clampf(_aim_delta.x / 80.0, -1.0, 1.0))


func release() -> void:
	if not held():
		return
	if str(entry.get("kind", "")) == "test_skill":
		return      # 点按式：抬起不算释放，再点一下才放
	var held_seconds := Time.get_ticks_msec() * 0.001 - _pressed_t
	_pressed_t = -1.0
	_release_action()
	if str(entry.get("kind", "")) == "test_skill" and is_instance_valid(_test):
		_test.call("release")
	if is_instance_valid(_held_kit):
		_held_kit.call("release", int(entry["slot"]))
	_held_kit = null
	if str(entry.get("kind", "")) == "prototype" and can_press():
		_release_blade(held_seconds)


func cancel_input() -> void:
	if not held():
		return
	_pressed_t = -1.0
	_release_action()
	if is_instance_valid(_test):
		_test.call("cancel")
	if is_instance_valid(_held_kit):
		# 部分招式松手等于立即出手。面板打开或失焦时走取消流程，避免误放。
		if has_melee_context():
			_restore_melee()
		elif int(_held_kit.get("_buf_i")) == int(entry["slot"]):
			_held_kit.set("_buf_i", -1)
	_held_kit = null


func _release_action() -> void:
	if _held_action != "":
		Input.action_release(_held_action)
		_held_action = ""


func _press_test() -> void:
	if not is_instance_valid(_test):
		var host := player.get_parent()
		var level: Node = host.get("level") if host != null else null
		if level == null:
			notice = "当前关卡不支持"
			_pressed_t = -1.0
			return
		# 参数字典就是面板滑条改的那份，下一发生效
		_test = (entry["script"] as GDScript).call("create", level, entry["params"])
	if not _test.call("press"):
		notice = str(_test.get("last_blocked"))
		_pressed_t = -1.0


func _press_spell() -> void:
	if not is_instance_valid(_spell):
		_spell = TrialCaster.new()
		_spell.name = "TrialFajue"
		_spell.player = player
		_spell.chain = entry["chain"]
		add_child(_spell)
	if not _spell._can():
		notice = "当前状态无法施法"
		return
	if player.mp < _spell.next_mp():
		notice = "灵力不足"
	if _spell.cd <= 0.0:
		# 引导记录跟随真实施放。沿用项目的测试等级，仅在本次调用内开启。
		var prior := Unlocks._forced()
		Unlocks.force(9999)
		_spell.press()
		Unlocks.force(prior)


func _press_melee() -> void:
	if has_melee_context() and not _context_can_continue():
		_restore_melee()
	if not has_melee_context():
		var native := _native_weapon_kit()
		if is_instance_valid(native):
			# 已就绪的同一招沿用实战冷却，按试招按钮不额外点亮新手引导。
			_press_kit(native)
			return
		if _melee_cd > 0.0:
			_pressed_t = -1.0
			return
		if not _can_start_melee():
			_pressed_t = -1.0
			return
		if not _start_melee():
			notice = "暂时无法进入试招状态"
			_pressed_t = -1.0
			return
	_preview_t = PREVIEW_WINDOW
	_press_kit(_kit)


func _native_weapon_kit() -> Node:
	if not can_press() or str(entry.get("kind", "")) != "weapon" or player.fajue_mode() or not is_instance_valid(player.fruit):
		return null
	if player.hero_id != str(entry["source"]) or bool(player.fruit.get("active")):
		return null
	if (player.air.awake_t > 0.0) != bool(entry["awake"]) or not Unlocks.skill_open(int(entry["slot"])):
		return null
	return player.kit


func _press_kit(kit: Node) -> void:
	var slot := int(entry["slot"])
	_held_kit = kit
	var action := str(Player.SKILL_ACTIONS[slot])
	if not Input.is_action_pressed(action):
		# 龙息等持续技能会查 Input 的实际按住状态，仅写按态，避免转发一次正式按键。
		_held_action = action
		Input.action_press(action)
	var prior := Unlocks._forced()
	Unlocks.force(9999)
	kit.call("press", slot)
	if _fruit == null:
		# 兵器的缓冲可能延迟到临时等级还原之后，试招键应由玩家在冷却结束后重按。
		kit.set("_buf_i", -1)
	Unlocks.force(prior)


func _can_start_melee() -> bool:
	if not is_instance_valid(player.kit) or not is_instance_valid(player.fruit):
		notice = "角色技能尚未就绪"
		return false
	if bool(player.fruit.get("active")) or player.air.awake_t > 0.0:
		notice = "请等当前传承或觉醒结束"
		return false
	if player.air.busy() or player.is_dashing() or player.dun_active or player.st == Player.St.DIVE:
		notice = "请等当前动作结束"
		return false
	return true


func _start_melee() -> bool:
	var inherited := str(entry["kind"]) == "inherit"
	var data := InheritTable.get_def(str(entry["source"])) if inherited else HeroTable.def_of(str(entry["source"]))
	var script := load(str(data.get("kit", ""))) as GDScript
	if script == null or (player.st != Player.St.AIR and not player.enter_air_combat()):
		return false
	var air := player.air
	_original = {"kit": player.kit, "fruit": player.fruit, "hero": player.hero_id,
		"def": player.hero_def, "moves": air._hero_moves, "layer": air._layer_moves,
		"remap": player.melee.rig.remap, "awake": air._awake_was,
		"chain": air.ATK, "kit_chain": air._m1_kit}
	var awake := bool(entry["awake"])
	air.awake_t = PREVIEW_WINDOW if awake else 0.0
	if inherited:
		_fruit = TrialFruit.new()
		_fruit.name = "TrialFruit"
		_fruit.player = player
		_fruit.cur_id = str(entry["source"])
		_fruit.def = data
		_fruit.active = true
		_fruit.lv = 1
		_fruit.aw_n = 4 if awake else 0
		_fruit.fruit_t = PREVIEW_WINDOW
		_fruit._unlock = InheritTable.UNLOCK
		add_child(_fruit)
		player.fruit = _fruit
		_kit = _fruit._kit_for(_fruit.cur_id, data)
		if _kit == null:
			_restore_melee()
			return false
		air._layer_moves = data["moves"]
		player.kit = _kit
		_kit.set("awake_join", awake)
		_kit.call("on_fruit_begin")
		# 只试单招，跳过传承登记时的入场姿势，保留后续真实前摇和招式。
		if air.state == air.A.ATTACK and air._layer_moves.has(air.move_id):
			air._to_idle()
		if awake:
			_kit.call("on_awake_join")
	else:
		_kit = script.new()
		_kit.name = "TrialWeaponKit"
		_kit.set("player", player)
		player.hero_id = str(entry["source"])
		player.hero_def = data
		air._hero_moves = data["moves"]
		player.melee.rig.remap = data.get("pose_map", {})
		player._apply_blade()
		player.add_child(_kit)
		player.kit = _kit
		if awake:
			_kit.call("on_awaken")
	return true


func _context_is_current() -> bool:
	return is_instance_valid(player) and is_instance_valid(_kit) and player.kit == _kit


func _context_can_continue() -> bool:
	if not _context_is_current():
		return false
	# 觉醒终结后立即撤下临时觉醒上下文，下次按同一条目不会误放普通版。
	if bool(entry["awake"]) and player.air.awake_t <= 0.0:
		return false
	return not is_instance_valid(_fruit) or _fruit.active


func _restore_melee() -> void:
	if not has_melee_context():
		return
	var state := _original
	_original = {}
	if is_instance_valid(player) and is_instance_valid(player.air):
		var air := player.air
		var owns_kit := _context_is_current()
		var owns_fruit := is_instance_valid(_fruit) and player.fruit == _fruit
		if owns_kit:
			_melee_cd = maxf(_melee_cd, float(_kit.call("_cd_left", int(entry["slot"]), bool(entry["awake"]))))
			air.parry_t = 0.0
			air._parry_dom = false
			if air.state == air.A.ATTACK or air.state == air.A.PARRY:
				air._to_idle()
			if air.awake_t > 0.0:
				_kit.call("on_awake_end")
		if owns_fruit:
			_fruit.end("reset")
			player.fruit = state["fruit"]
			air._layer_moves = state["layer"]
		if owns_kit or (owns_fruit and player.kit == _kit):
			player.kit = state["kit"]
		if owns_kit and _fruit == null:
			player.hero_id = state["hero"]
			player.hero_def = state["def"]
			air._hero_moves = state["moves"]
			player.melee.rig.remap = state["remap"]
			player._apply_blade()
		if owns_kit or owns_fruit:
			air.awake_t = 0.0
			air._awake_was = bool(state["awake"])
			air.ATK = state["chain"]
			air._m1_kit = bool(state["kit_chain"])
	if is_instance_valid(_kit) and not _kit.is_queued_for_deletion():
		_kit.call("detach")
		_kit.queue_free()
	if is_instance_valid(_fruit) and not _fruit.is_queued_for_deletion():
		_fruit.queue_free()
	_kit = null
	_fruit = null


func yield_to_combat() -> bool:
	if not has_melee_context():
		return true
	# 现有按键在收招后恢复其原始上下文，避免传承临时接管基本连段。
	if held() or (can_press() and player.air.busy()):
		return false
	_restore_melee()
	return true


func advance(delta: float) -> void:
	_blade_cd = maxf(0.0, _blade_cd - delta)
	_melee_cd = maxf(0.0, _melee_cd - delta)
	if is_instance_valid(_spell):
		_spell.cd = maxf(0.0, _spell.cd - delta)
	if has_melee_context():
		_preview_t -= delta
		if not can_press() or not _context_can_continue() or (_preview_t <= 0.0 and not held()):
			cancel_input()
			_restore_melee()


func cooldown() -> float:
	match str(entry.get("kind", "")):
		"prototype":
			return _blade_cd
		"spell":
			return _spell.cd if is_instance_valid(_spell) else 0.0
		"test_skill":
			return float(_test.call("cooldown_left")) if is_instance_valid(_test) else 0.0
		_:
			var active := _kit if has_melee_context() and _context_is_current() else _native_weapon_kit()
			if not is_instance_valid(active):
				return _melee_cd
			return float(active.call("_cd_left", int(entry["slot"]), bool(entry["awake"])))


func _release_blade(seconds: float) -> void:
	var aim := player.cam.look_basis() * Vector3.FORWARD if is_instance_valid(player.cam) else -player.global_basis.z
	aim = aim.rotated(Vector3.UP, -_aim_delta.x * 0.009)
	var right := aim.cross(Vector3.UP).normalized()
	if right.length_squared() > 0.0:
		aim = aim.rotated(right, -_aim_delta.y * 0.007)
	var cfg: Dictionary = entry.get("params", {})
	var charge := clampf(seconds / maxf(float(cfg.get("charge_time", BLADE_CHARGE)), 0.05), 0.0, 1.0)
	var spec := SpellTable.spec_of("sword", [])
	spec["dmg"] = lerpf(0.5, 1.0, charge)
	spec["reach"] = lerpf(float(cfg.get("reach_min", 16.0)), float(cfg.get("reach_max", 30.0)), charge)
	spec["kb"] = lerpf(4.0, 12.0, charge)
	if _blade_ctx == null:
		_blade_ctx = SpellContext.for_player(player)
	var origin := player.center() + Vector3.UP * 0.4
	SpellCast.fire(_blade_ctx, spec, origin, aim.normalized(), null, {"straight": true})
	_blade_cd = float(cfg.get("cooldown", 2.0))


func _clear_spell(context: RefCounted) -> void:
	if context == null:
		return
	context.set("who", null)
	if is_instance_valid(Vfx.root):
		# 飞行物和驻阵挂在世界特效树，用试招自身的上下文回收，不扫掉正式技能。
		for node: Node in Vfx.root.get_children():
			if node.get("ctx") == context:
				node.queue_free()


## 蓄力中的文字（测试技能按钮用）
func test_status() -> String:
	return str(_test.call("status_text")) if is_instance_valid(_test) else ""


func clear() -> void:
	cancel_input()
	if is_instance_valid(_test):
		_test.call("cancel")
		_test.queue_free()
	_test = null
	_restore_melee()
	if is_instance_valid(_spell):
		_clear_spell(_spell.ctx)
		_spell.queue_free()
		_spell = null
	_clear_spell(_blade_ctx)
	_blade_ctx = null


func _exit_tree() -> void:
	clear()
