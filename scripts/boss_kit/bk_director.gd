extends Node3D
## boss_kit：Boss 战导演的基类（2026-12-09 从涩谷 Boss 的 cb_director.gd 抽出来；怎么接新 Boss 见 _tasks/boss_kit/README.md）。
## 挂在关卡下（关卡删掉一起删）。子类 `extends "res://scripts/boss_kit/bk_director.gd"`，在 _init() 里填 boss_script 和下面的配置，按需覆盖钩子。基类管：
## · 什么时候开打（进图 wake_delay 秒后、人在 center 的 wake_r 米内）→ 登场演出（beats：升起 / 咆哮 / 题名 / 收镜头）→
##   开打后镜头远景锁定（cam.lock = 取景点，lock_zoom 米，飞高了拉远）→ 天色压暗（sky_boss / cel_boss，收尾退回去）→
##   战斗音乐（关卡 meta "boss_hot"，audio_director 认）→ 胜 / 负 / 跑远了脱战（Boss 退场，retry 秒后再来）；
## · Boss 打主角统一走 hit_player()：空中走空战受击（护体 / 瞬身 / 冲刺无敌照旧）、飞行中先切进空战再受击、地上走地面受击（红招 brk 绕过格挡）；
## · 主角倒下：main._on_player_dead 先问 player_died()（返回 true = 这边管：几秒后在 level.spawn_point() 满状态再起）；
## · 循环世界：关卡有 wrapped(off) 信号就接上，Boss / 落点 / 演出镜头一起挪。
## 对关卡的要求（接口）：属性 player / cam / font / mobile / env（可无）/ cel（可无，Dictionary）；方法 ground(x, z)、spawn_point()；
##   拆场景另见 bk_wreck.gd。
## 故意不写 class_name：const BkDirector := preload("res://scripts/boss_kit/bk_director.gd")。

const BkBoss := preload("res://scripts/boss_kit/bk_boss.gd")
const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")
const BkHud := preload("res://scripts/boss_kit/bk_hud.gd")
const BkNet := preload("res://scripts/boss_kit/bk_net.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const ComicSfx := preload("res://scripts/comic_sfx.gd")
const Aid := preload("res://scripts/boss_aid/ba_aid.gd")      # 2026-12-15 BA-01 AI 助战

enum D { WAIT, INTRO, FIGHT, WON, OUT }

# ==================== 子类在 _init() 里填的配置 ====================
var boss_script: Script = null           # 继承 bk_boss.gd 的那个脚本
var wake_delay := 7.0                    # 进图后多久开打
var wake_r := 160.0                      # 人在 center 这么近才开打
var flee_r := 320.0                      # 离 Boss 这么远 = 脱战
var retry := 8.0                         # 倒下 / 脱战后多久再来
var center := Vector3.ZERO               # 战场中心
var lock_zoom := 20.0                    # 开打后镜头离主角多远
var lock_zoom_high := 27.0               # 飞高了 / Boss 跳起来时拉远到这么远
var intro_len := 5.8                     # 登场演出多长（之后进 FIGHT）
var beats := {"rise": 1.7, "roar": 4.4, "title": 4.6, "cine_off": 4.9}   # 演出节点（秒）
var sky_boss := {}                       # 天空着色器参数 → 打的时候压到的颜色（空 = 不动天色）
var cel_boss := {}                       # 关卡 cel 字典（三渲二明暗）→ 打的时候的颜色
var selftest_flag := ""                  # 命令行带这个前缀的参数 → 不自动开打、挂上自检
var selftest_path := ""
var room_id := ""                         # NET-01 房间联机：服务端叫这只首领什么（golem / zhuyin / eye）、房间版的 Boss 脚本
var room_boss := ""

# ==================== 运行时 ====================
var main: Node = null
var level: Node = null
var player: Player = null
var cam: CameraRig = null
var font: Font = null
var mobile := false
var auto := true                         # 自检可以关掉自动开打
var state := D.WAIT
var boss: Node3D = null
var hud: CanvasLayer = null
var deaths := 0
var wins := 0
var flees := 0
var log_hits: Array = []                 # 自检：打中主角的记录 [秒, dmg, 结果, 主角状态]
## 2026-12-10 联机（bk_net.gd）：一个房间打同一只 Boss；单机时 bn.on() = false，下面的联机分支都不走
var bn: Node = null
var engaged := true                      # 本机主角在不在这场战斗里（联机时跑远了 / 倒下只是自己脱离：镜头、血条收起，Boss 还在跟别人打）

var _t := 0.0
var _st := 0.0
var _tint := 0.0
var _tint_goal := 0.0
var _sky0 := {}
var _cel0 := {}
var _focus: Node3D = null
var _hitter: Node3D = null
var _cine := 0.0
var _cine_goal := 0.0
var _cine_xf := Transform3D.IDENTITY
var _cine_eye0 := Vector3.ZERO
var _spot := Vector3.ZERO
var _fired := {}
var _reviving := false


## 镜头锁定的取景点（相机按 aim_point 自动转过去）
## 瞄准点的仰角有上限：人在地上时最多略微仰看（不然几十米高的胸口要把镜头仰到地底下，被「不低于地面」顶回来贴在主角背上），在空中放宽一些
class Focus extends Node3D:
	var boss: Node3D = null
	var player: Node3D = null

	func aim_point() -> Vector3:
		if boss == null or not is_instance_valid(boss):
			return global_position
		var bp: Vector3 = boss.call("aim_point")
		if player == null or not is_instance_valid(player):
			return bp
		var pc: Vector3 = player.call("center")
		var h := Vector2(bp.x - pc.x, bp.z - pc.z).length()
		var st: int = int(player.get("st"))
		var air := st == Player.St.AIR or st == Player.St.FLY or st == Player.St.TAKEOFF or st == Player.St.DIVE
		var slope := 0.62 if air else 0.2
		bp.y = clampf(bp.y, pc.y - h * 0.5, pc.y + maxf(h, 6.0) * slope)
		return bp

	## 镜头「别让 Boss 整个出画」按的那一段（camera_rig.gd lock_pitch_free）：小腿到头顶，不夹（夹过的瞄准点贴着主角，抬头看巨像会被当成出画）
	func frame_span() -> Array:
		if boss == null or not is_instance_valid(boss):
			return [global_position, global_position]
		var h: float = float(boss.get("height"))
		var b := boss.global_position
		return [b + Vector3.UP * h * 0.15, b + Vector3.UP * h * 0.9]


## Boss 打主角时当「出手方」传进受击函数的点（击退方向按它算；空战护体的推力档位按 tier_realm）
class Hitter extends Node3D:
	var realm := 5

	func tier_realm() -> int:
		return realm

	func is_player() -> bool:
		return false

	func center() -> Vector3:      # 追踪弹的瞄准点（spell_projectile.aim_of）
		return global_position


# ====================================================================
# 子类可以覆盖的钩子
# ====================================================================

## Boss 落在哪（贴地）：默认 center
func _pick_spot() -> Vector3:
	var p := center
	p.y = _gy(p.x, p.z)
	return p


## Boss 建好、演出开始（天上开裂隙之类）
func _intro_begin() -> void:
	pass


## 演出每帧（_st = 演出开始后几秒；用 _once(键, 秒) 排节点）。默认按 beats 走：升起（+ 落地冲击）/ 咆哮 / 题名 / 收镜头
func _intro_tick(_dt: float) -> void:
	if _once("rise", float(beats.get("rise", 1.7))):
		boss.call("rise", _spot)
		_impact(_spot, 22.0)
	if _once("roar", float(beats.get("roar", 4.4))):
		Sfx.play(str(boss.get("snd_roar")), 3.0)
		for i in 3:
			Vfx.space_ring(boss.call("aim_point"), 14.0 + 8.0 * float(i), boss.get("col_main"), 0.7, 0.07)
		if cam != null and engaged:
			cam.add_trauma(0.7)
			cam.fov_punch(5.0)
	if _once("title", float(beats.get("title", 4.6))) and engaged:
		hud.call("intro")
	if _once("cine_off", float(beats.get("cine_off", 4.9))):
		_cine_goal = 0.0


## Boss 被打败 / 退场时（收裂隙之类）
func _on_won() -> void:
	pass


func _on_retreat(_why: String) -> void:
	pass


# ====================================================================
# 搭建
# ====================================================================

func _ready() -> void:
	# 2026-12-10 用户要「没有怪物」的测试启动：--no-boss 时 Boss 不自动开打（天色也不进演出），面板 / 自检仍可手动 start()
	if OS.get_cmdline_user_args().has("--no-boss"):
		auto = false
	if level == null:
		level = get_parent()
	player = level.get("player")
	cam = level.get("cam")
	font = level.get("font")
	mobile = bool(level.get("mobile"))
	_focus = Focus.new()
	_focus.player = player
	_focus.name = "BossFocus"
	add_child(_focus)
	_hitter = Hitter.new()
	_hitter.name = "BossHitter"
	_hitter.top_level = true
	add_child(_hitter)
	hud = BkHud.new()
	hud.set("font", font)
	hud.set("mobile", mobile)
	add_child(hud)
	if boss_script != null and (load("res://scripts/pc/pc_keep.gd") as GDScript).call("on"):
		var b: Node = (boss_script as GDScript).new()      # 只为问名字，不进树
		hud.call("prime", str(b.get("boss_name")))
		b.free()
	var ln: Variant = level.get("net")
	if ln is Node and is_instance_valid(ln) and (ln as Node).has_signal("boss_state"):
		bn = (load("res://scripts/boss_kit/bk_room.gd") as GDScript).new()
	else:
		bn = BkNet.new()
	bn.name = "BossNet"
	bn.set("dir", self)
	add_child(bn)
	if boss_script != null:
		Aid.stock(self)      # 手机 / 网页：首领战要用的趁黑幕先读好
	if level.has_signal("wrapped"):
		level.connect("wrapped", _on_wrapped)
	if selftest_flag != "":
		var on := false
		for a: String in OS.get_cmdline_user_args():
			on = on or a.begins_with(selftest_flag)
		if on:
			auto = false
			var st: GDScript = load(selftest_path)
			if st != null:
				var n: Node = st.new()
				n.set("dir", self)
				add_child(n)


func _exit_tree() -> void:
	if cam != null and is_instance_valid(cam):
		if cam.lock == _focus:
			cam.lock = null
		cam.lock_pitch_free = false
		cam.cine_k = 0.0
	if level != null and is_instance_valid(level):
		level.set_meta("boss_hot", false)


func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	_t += dt
	_st += dt
	match state:
		D.WAIT:
			# 联机时只有权威开打（镜像等权威的 bkst；人在路口边由 bn 报给权威）
			if auto and _st > wake_delay and not bool(bn.call("mirror")) and bool(bn.call("may_open")) and _can_start():
				start()
		D.INTRO:
			_intro_tick(dt)
			if _st >= intro_len:
				_begin_fight()
		D.FIGHT:
			_tick_fight(dt)
		D.WON:
			if _st > 7.0:
				level.set_meta("boss_hot", false)
				state = D.OUT
	_tick_tint(dt)
	_tick_cine(dt)


func _can_start() -> bool:
	if main != null and bool(main.get("_switching")):
		return false
	if player != null and not player.dead and not _reviving and _hd(player.global_position, center) < wake_r:
		return true
	return bn != null and bool(bn.call("someone_near", center, wake_r))     # 联机：别人到了路口边也开打


## 现在允不允许开打（不看人在哪）：子类有活动窗口之类的就覆盖（bk_net 的镜像问它，决定要不要报「我在路口」）
func _event_allows() -> bool:
	return true


# ====================================================================
# 登场
# ====================================================================

## 开打（自动触发或自检直接调）。spot 给了就落在那里（联机镜像：权威定的落点）
func start(spot := Vector3.INF) -> void:
	if state == D.INTRO or state == D.FIGHT or boss_script == null:
		return
	state = D.INTRO
	_st = 0.0
	_fired.clear()
	var mir := bn != null and bool(bn.call("mirror"))
	boss = ((bn.call("boss_script", boss_script) if bn != null else boss_script) as GDScript).new()
	boss.name = "Boss"
	boss.set("director", self)
	boss.set("player", player)
	boss.set("level", level)
	boss.set("mobile", mobile)
	boss.set("puppet", mir)
	add_child(boss)
	boss.call("setup_hp", player.realm_idx)
	if bn != null:
		bn.call("wire", boss)
	boss.connect("phase_changed", func(p: int) -> void: hud.call("phase", p))
	boss.connect("died", _on_boss_died)
	boss.connect("part_broken", func(part: String) -> void: hud.call("part", part))
	boss.connect("ult_state", func(on: bool) -> void: hud.call("ult", on))
	boss.connect("downed", func(sec: float) -> void: hud.call("downed", sec))
	_focus.boss = boss
	_hitter.realm = mini(player.realm_idx + 2, 8)      # 2026-12-10 LV-90：九个段位，封顶 8
	_spot = spot if spot.is_finite() else _pick_spot()
	boss.global_position = _spot
	if not mir and bn != null:
		bn.call("send_start", _spot, float(boss.get("max_hp")))
	# 联机：开打时离得远的人（别人在路口叫醒的）不抢镜头、不出血条，走近了再接上（_tick_fight）
	engaged = _hd(player.global_position, _spot) < wake_r + 60.0 or bn == null or not bool(bn.call("on"))
	_tint_goal = 1.0
	level.set_meta("boss_hot", true)
	if engaged:
		hud.call("attach", boss)
	_intro_begin()
	Aid.begin_bk(self)      # 2026-12-15 BA-01：叫十来个 AI 从远处飞来帮忙打；玩家之间休战
	if not engaged:
		print("[boss] 开打（别人叫醒的，我离 %d 米，先不接镜头）" % int(_hd(player.global_position, _spot)))
		return
	# 演出镜头：站在主角身后偏一侧、低角度仰看落点（过场级演出，允许接管镜头几秒；主角照样能动）
	var pc := player.center()
	var to := _spot + Vector3.UP * float(boss.get("height")) * 0.4
	var back := BkBoss._flat(pc - _spot)
	var side := back.cross(Vector3.UP)
	var eye := pc + back * 9.0 + side * 6.0 + Vector3.UP * 1.2
	_cine_xf = Transform3D(Basis.looking_at((to - eye).normalized(), Vector3.UP), eye)
	_cine_eye0 = eye
	_cine_goal = 1.0
	print("[boss] 开打 %s 落点 " % str(boss.get("boss_name")), _spot.snapped(Vector3.ONE), " 主角 ", player.global_position.snapped(Vector3.ONE), " 血 %d" % int(boss.get("max_hp")))


## 联机镜像收到权威的开打（bk_net）：建 Boss、落在权威定的点；late = 中途加入（打到一半才进来）→ 跳过登场，血 / 阶段照权威的
func net_start(spot: Vector3, max_hp_v: float, late: bool, hp_v: float, phase_v: int) -> void:
	if state == D.INTRO or state == D.FIGHT:
		return
	start(spot)
	if boss == null or not is_instance_valid(boss):
		return
	if max_hp_v > 0.0:
		var k := max_hp_v / maxf(float(boss.get("max_hp")), 1.0)
		boss.set("max_hp", max_hp_v)
		boss.set("hp", max_hp_v)
		for p: Node in (boss.get("parts") as Dictionary).values():
			p.set("own_max", float(p.get("own_max")) * k)
			p.set("own_hp", float(p.get("own_max")))
	if late:
		boss.call("rise", _spot)
		boss.call("finish_rise")
		for k2: String in ["rise", "roar", "title", "cine_off", "meteor"]:
			_fired[k2] = true
		_cine_goal = 0.0
		_st = intro_len
		boss.set("phase", maxi(phase_v, 0))
		if hp_v > 0.0:
			boss.set("hp", hp_v)
		if bn != null and bool(bn.call("room")) and engaged:
			hud.set("_intro_done", true)      # 题名没演，血条要自己亮出来
		print("[boss] 中途加入：直接接上（阶段 %d 血 %d）" % [phase_v, int(hp_v)])


func _begin_fight() -> void:
	state = D.FIGHT
	_st = 0.0
	boss.set("state", BkBoss.S.IDLE)
	boss.set("_gap", 1.2)
	if not engaged:
		return
	cam.lock = _focus
	cam.duel = false
	cam.lock_pitch_free = true      # 停手后只自动转左右，俯仰归玩家（camera_rig.gd 那段说明）
	cam.lock_zoom = lock_zoom


func _once(k: String, at: float) -> bool:
	if _st >= at and not _fired.has(k):
		_fired[k] = true
		return true
	return false


## 落地 / 砸地的大冲击（登场用）：光柱 + 波动 + 碎块 + 焦痕 + 拟声字 + 拆一下
func _impact(p: Vector3, r: float) -> void:
	BkFx.beam(p, r * 0.5)
	BkFx.boom(p + Vector3.UP, r)
	BkFx.shards(p, 3.0, 12 if mobile else 24, 1.3)
	BkFx.scorch(p, r)
	ComicSfx.pop(p + Vector3.UP * 14.0, "DOOM!", {"size": 1.8, "tilt": -0.1})
	Sfx.play("slam", 6.0, 0.45)
	Sfx.play("quake", 4.0, 0.5)
	Sfx.play("rock_break", 2.0, 0.6)
	var wk: Variant = boss.get("wreck") if boss != null and is_instance_valid(boss) else null
	if wk != null:
		(wk as Node).call("hit", p + Vector3.UP * 4.0, 18.0, 4.0, Vector3.DOWN, false, false, true)
	if cam != null:
		cam.add_trauma(0.8)
		cam.fov_punch(-5.0)


# ====================================================================
# 战斗中
# ====================================================================

func _tick_fight(dt: float) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	if bn != null and (bool(bn.call("on")) or not engaged and bool(bn.call("room"))):
		_tick_fight_net(dt)
		return
	if bool(boss.call("alive")):
		cam.lock = _focus
		cam.duel = false
		cam.lock_pitch_free = true
		var high := float(boss.get("hover")) > 6.0 or player.global_position.y - boss.global_position.y > 20.0
		cam.lock_zoom = move_toward(cam.lock_zoom, lock_zoom_high if high else lock_zoom, 6.0 * dt)
	if _hd(player.global_position, boss.global_position) > flee_r and not player.dead:
		_retreat("flee")


## 联机的战斗中：跑远了 / 倒下只是自己脱离（镜头、血条收起，Boss 照样跟别人打），走回来接上；
## 权威这边 Boss 身边 flee_r 内一个活人都没有了（都跑了 / 都倒了）超过 6 秒才真退场，并通知所有人
var _empty_t := 0.0


func _tick_fight_net(dt: float) -> void:
	var d := _hd(player.global_position, boss.global_position)
	var want := not player.dead and not _reviving and d < (flee_r if engaged else wake_r)
	if want != engaged:
		_set_engaged(want)
	if engaged and bool(boss.call("alive")):
		cam.lock = _focus
		cam.duel = false
		cam.lock_pitch_free = true
		var high := float(boss.get("hover")) > 6.0 or player.global_position.y - boss.global_position.y > 20.0
		cam.lock_zoom = move_toward(cam.lock_zoom, lock_zoom_high if high else lock_zoom, 6.0 * dt)
	if bool(bn.call("is_auth")) and bool(boss.call("alive")):
		if bool(bn.call("anyone_engaged", boss.global_position, flee_r)):
			_empty_t = 0.0
		else:
			_empty_t += dt
			if _empty_t > 6.0:
				_empty_t = 0.0
				_retreat("flee")


func _set_engaged(on: bool) -> void:
	engaged = on
	if on:
		hud.call("attach", boss)
		hud.set("_intro_done", true)
		_tint_goal = 1.0
		print("[boss] 接上战斗")
	else:
		if cam != null and cam.lock == _focus:
			cam.lock = null
		if cam != null:
			cam.lock_pitch_free = false
		_cine_goal = 0.0
		hud.call("detach", "away")
		_tint_goal = 0.0
		print("[boss] 脱离战斗（联机：Boss 还在）")


## 循环世界挪了 off
func _on_wrapped(off: Vector3) -> void:
	Aid.shift(off)
	_spot += off
	if boss != null and is_instance_valid(boss):
		boss.call("shift_world", off)
	_cine_eye0 += off
	_cine_xf.origin += off


func _on_boss_died() -> void:
	state = D.WON
	_st = 0.0
	wins += 1
	hud.call("result", true)
	_tint_goal = 0.0
	if cam != null and cam.lock == _focus:
		cam.lock = null
	if cam != null:
		cam.lock_pitch_free = false
	_on_won()
	print("[boss] 击败 用时 %.1f 秒" % _t)


## Boss 退场（主角倒下 / 跑远了）：一圈空间波动，天色退回去，过一会儿再来
func _retreat(why: String) -> void:
	if boss != null and is_instance_valid(boss):
		var c: Vector3 = boss.call("aim_point") if bool(boss.call("alive")) else boss.global_position
		Vfx.space_ring(c, 30.0, boss.get("col_main"), 0.8, 0.06)
		boss.queue_free()
	boss = null
	_focus.boss = null
	if cam != null and cam.lock == _focus:
		cam.lock = null
	if cam != null:
		cam.lock_pitch_free = false
	_cine_goal = 0.0
	_tint_goal = 0.0
	level.set_meta("boss_hot", false)
	hud.call("detach", why)
	if why == "flee":
		flees += 1
	if bn != null:
		bn.call("send_retreat", why)
	engaged = true
	_on_retreat(why)
	state = D.WAIT
	_st = -retry
	print("[boss] 退场 ", why)


## main._on_player_dead 先问这里：Boss 战里倒下归这边管
func player_died() -> bool:
	if state != D.INTRO and state != D.FIGHT:
		return false
	if _reviving:
		return true
	_reviving = true
	deaths += 1
	hud.call("result", false)
	_revive_later()
	return true


func _revive_later() -> void:
	await get_tree().create_timer(2.4, true, false, true).timeout
	if not is_inside_tree():
		return
	if bn != null and bool(bn.call("on")):
		_set_engaged(false)      # 联机：只是我倒下，Boss 还在跟别人打（没人了由权威让它退场）
	else:
		_retreat("dead")
	await get_tree().create_timer(0.8, true, false, true).timeout
	if not is_inside_tree() or player == null:
		return
	player.force_ground()
	player.revive()
	var sp: Vector3 = level.call("spawn_point")
	player.global_position = sp
	player.velocity = Vector3.ZERO
	Vfx.reappear(player.center(), Realm.line_color(player.realm))
	_reviving = false


# ====================================================================
# 打主角
# ====================================================================

## Boss 的一下打到主角身上。from = 这一下从哪儿来（定击退方向）。
## info：dmg / heavy / kb / launch（"up" / "fwd" / ""）/ dir / brk（红招：格挡挡不住）/ jump（跳起来就躲得开的贴地波）/ ranged。
## 返回 0 打中 / 1 挡下 / 2 瞬身躲开 / -1 没打着（无敌 / 跳过去了 / 不在战斗）
func hit_player(info: Dictionary, from: Vector3) -> int:
	if player == null or player.dead or _reviving or (state != D.FIGHT and state != D.INTRO):
		return -1
	_hitter.global_position = from
	var pc := player.center()
	var inf := info.duplicate()
	if not inf.has("dir"):
		var fl := BkBoss._flat(pc - from)
		inf["dir"] = (fl + Vector3.UP * 0.35).normalized()
	inf["contact"] = pc
	var r := -1
	var how := ""
	match player.st:
		Player.St.AIR:
			r = player.air.receive_attack(_hitter, inf)
			how = "air"
		Player.St.FLY, Player.St.TAKEOFF, Player.St.DIVE:
			if player.enter_air_combat():
				r = player.air.receive_attack(_hitter, inf)
			how = "fly"
		_:
			var m := player.melee
			var grounded := bool(m.call("_grounded")) if m.has_method("_grounded") else player.is_on_floor()
			if not grounded:
				how = "jump"
				if not bool(inf.get("jump", false)) and player.enter_air_combat():
					r = player.air.receive_attack(_hitter, inf)
			else:
				how = "ground!" if bool(inf.get("brk", false)) else "ground"      # ! = 红招
				r = m.receive_attack(_hitter, inf)
	if r >= 0:
		hud.call("player_hit")
	log_hits.append([snappedf(_t, 0.01), float(inf.get("dmg", 0.0)), r, how])
	return r


# ====================================================================
# 天色 / 演出镜头
# ====================================================================

func _tick_tint(dt: float) -> void:
	var goal := _tint_goal
	if absf(_tint - goal) < 0.0005 or (sky_boss.is_empty() and cel_boss.is_empty()):
		return
	_tint = move_toward(_tint, goal, dt / (2.2 if goal > _tint else 4.0))
	var env: Environment = level.get("env")
	var sm: ShaderMaterial = null
	if env != null and env.sky != null:
		sm = env.sky.sky_material as ShaderMaterial
	if sm != null and not sky_boss.is_empty():
		if _sky0.is_empty():
			for k: String in sky_boss:
				var v: Variant = sm.get_shader_parameter(k)
				if v is Vector3:
					var vv: Vector3 = v
					_sky0[k] = Color(vv.x, vv.y, vv.z)
				elif v is Color:
					_sky0[k] = v
				else:
					_sky0[k] = sky_boss[k]
		for k: String in sky_boss:
			var c: Color = (_sky0[k] as Color).lerp(sky_boss[k], _tint)
			sm.set_shader_parameter(k, Vector3(c.r, c.g, c.b))
	var cel: Variant = level.get("cel")
	if cel is Dictionary and not cel_boss.is_empty():
		var cd: Dictionary = cel
		if _cel0.is_empty():
			for k: String in cel_boss:
				_cel0[k] = cd[k]
		for k: String in cel_boss:
			cd[k] = (_cel0[k] as Color).lerp(cel_boss[k], _tint)


func _tick_cine(dt: float) -> void:
	if cam == null:
		return
	if _cine_goal <= 0.0 and _cine <= 0.0:
		return
	_cine = move_toward(_cine, _cine_goal, dt / (0.5 if _cine_goal > _cine else 0.7))
	var e := _cine * _cine * (3.0 - 2.0 * _cine)
	if _cine_goal > 0.0 and boss != null and is_instance_valid(boss):
		# 慢慢推近、跟着 Boss 往上抬
		var to: Vector3 = boss.call("aim_point") if bool(boss.call("alive")) else _spot + Vector3.UP * float(boss.get("height")) * 0.4
		var eye := _cine_eye0.lerp(to, minf(_st * 0.02, 0.1))
		_cine_xf = Transform3D(Basis.looking_at((to - eye).normalized(), Vector3.UP), eye)
	cam.cine_xf = _cine_xf
	cam.cine_fov = 62.0
	cam.cine_k = e


func _gy(x: float, z: float) -> float:
	if level != null and level.has_method("ground"):
		return float(level.call("ground", x, z))
	return 0.0


static func _hd(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
