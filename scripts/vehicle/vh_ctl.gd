extends Node
## VH-01 载具 · 总控（main.gd 挂一个）：召车 / 上下车、按键、主角跟着车走、镜头 / 特效 / 声音 / 仪表、撞街车和街边小件、行人躲开、掉海里放回路上。
## 召车 / 换车 / 换涂装 / 调校：F10 GM 面板「载具」页（_tasks/gm/gm_car.gd，2026-12-17 起不占键盘）。
## 车里：W S 油门刹车 · A D 方向 · Shift 手刹漂移 · 空格 氮气（2026-12-17 负责人对调）· F 下车 · 退格 回到路上 · E 喇叭；触屏见 touch_controls.gd（开车时攻 / 闪 / 御 / 飞换成 漂 / 氮 / 刹 / 下）。
## 规矩：只是移动和表现 —— 不伤怪、不给收益、不改存档。地面和墙问关卡的 floor_at(x, z, y)，有这个接口的大图都能开。
## 故意不写 class_name。

const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const Sim := preload("res://scripts/vehicle/vh_sim.gd")
const Car := preload("res://scripts/vehicle/vh_car.gd")
const Fx := preload("res://scripts/vehicle/vh_fx.gd")
const Cam := preload("res://scripts/vehicle/vh_cam.gd")
const Snd := preload("res://scripts/vehicle/vh_audio.gd")
const Hudv := preload("res://scripts/vehicle/vh_hud.gd")
const Hits := preload("res://scripts/vehicle/vh_hits.gd")
const Ground := preload("res://scripts/vehicle/vh_surface.gd")
const Pad := preload("res://scripts/vehicle/vh_pad.gd")
const Own := preload("res://scripts/vehicle/vh_own.gd")      # 2026-12-17 VS-01：拥有哪些车（默认只有喵喵，别的要买）
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const AirCtl := preload("res://scripts/vehicle/va_ctl.gd")      # 2026-12-17 VA-01：手上是飞行器时，上下机 / 每帧都转给它
const MAPS := ["city", "sfgate", "nyc", "tokyo_tower"]
const SIT_K := 0.74              # 坐在车里的主角画多大（车缩了，人跟着收一点才坐得进去）
const ENTER_R := 5.5           # 离停着的车这么近按键 = 上这辆，不另外召
const BIT := 1 << 19           # 状态包的位：第 19 位 = 开着车，20~21 + 24 哪辆（3 位），22~23 涂装，25 氮气，26 漂移（remote_player.gd 按它画）

var main: Node
var player: Player
var rig: CameraRig
var level: Node3D
var sim: RefCounted
var car: Node3D
var fx: Node3D
var cam: RefCounted
var snd: Node
var hud: CanvasLayer
var hits: RefCounted
var ground: RefCounted
var pad := Pad.new()
var driving := false
var car_id := Own.DEFAULT       # 2026-12-17 VS-01：默认喵喵（以前是流星）
var skin := 0
var auto_input := false        # 自检：输入由脚本写
var log_hits := false          # 自检：撞了什么 / 哪段卡了打出来（打印本身就慢，量性能时别开）
var cost_us := 0.0             # 自检：这一帧载具脚本花了多少微秒
var cost := {}                 # 自检：分段累计（微秒）
var _c0 := 0
var smashed := 0               # 自检：撞飞了几辆 / 几件
var _form := 1.0
var _idle_t := 0.0
var _water := 0.0
var _hp := -1.0
var _vis_y := 0.0
var _lean := Vector3.ZERO
var _lean_v := Vector3.ZERO
var _brake_k := 0.0
var _hint_n := 0
var _was_lv: Node = null
var _shade := 0.0
var _shade_to := 0.0
var _shade_t := 0.0
var _stuck := 0.0
var _warm_lv: Variant = null
var _snd_dt := 0.0
var _snd_odd := false
var _warm_n := 0
var _warm_f := 0
var _warm_car: Node3D = null
var air: Node                  # VA-01 飞行器控制器（va_ctl.gd，子节点）


func _ready() -> void:
	name = "Vehicle"
	process_priority = 15      # 关卡（10）约束过主角以后、镜头（20）之前
	player = main.get("player")
	rig = main.get("cam")
	# vehicle 动作只给触屏的「车 / 下」键用，键盘上不绑（召车在 GM 面板里）
	if not InputMap.has_action("vehicle"):
		InputMap.add_action("vehicle")
	hud = Hudv.new()
	hud.set("touch", bool(main.get("_touch")))
	add_child(hud)
	player.set_meta("veh_bits", 0)
	air = AirCtl.new()
	air.call("setup", self)
	add_child(air)


func _is_air() -> bool:
	return Own.is_air(car_id)


func _flying() -> bool:
	return air != null and bool(air.get("flying"))


# ====================================================================
# 能不能开、召车、上下车
# ====================================================================

func _level_ok() -> bool:
	var lv: Variant = main.get("level")
	return is_instance_valid(lv) and not bool(main.get("_switching")) and MAPS.has(str(main.get("_level_id"))) and (lv as Node).has_method("floor_at")


## 现在为什么上不了车（"" = 能上）
func block() -> String:
	if not _level_ok():
		return "这里开不了车"
	if player.dead or player.is_downed():
		return "off"
	if rig.cine_k > 0.001 or player.ult.active or player.air.riding() or player.air.sup_t > 0.0:
		return "off"
	if player.fruit != null and bool(player.fruit.get("active")):
		return "传承之中上不了车"
	return ""


func _toast(s: String) -> void:
	var rd: Variant = (main.get("level") as Node).get("raid") if is_instance_valid(main.get("level")) else null
	var h: Variant = (rd as Node).get("hud") if is_instance_valid(rd) else null
	if is_instance_valid(h) and (h as Node).has_method("toast"):
		(h as Node).call("toast", s, Color.WHITE)
	Sfx.play("ui_deny", -8.0)


func _input(e: InputEvent) -> void:
	if not driving or get_tree().paused or _gm_open():
		return
	# 鼠标键从来不归载具（12-17 负责人：开着载具按 Esc 开手机，左键点不了按钮、反倒让飞行器侧闪了）。
	# 电脑上左键同时绑着「攻击」「万剑齐发」，这里是 _input（比界面先拿到）：光标露着（手机、弹窗、GM 开着）一概不碰，让界面先拿；
	# 光标锁着（正在开）时只把武器那几个吞掉，免得边开边放武器 —— 不会再被当成侧闪 / 喇叭这些载具操作
	if e is InputEventMouseButton:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			for a: String in MOUSE_EAT:
				if e.is_action(a):
					get_viewport().set_input_as_handled()
					return
		return
	if _flying():
		air.call("on_input", e)
		return
	# 开车时这些键归车：别的系统（武器、飞、回出生点……）收不到
	if e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_Y:
				leave()
			JOY_BUTTON_DPAD_UP:
				swap(Own.next_owned(car_id))      # 只在拥有的车里轮
			JOY_BUTTON_BACK:
				respawn()
			_:
				return
	elif e.is_action_pressed("vehicle") or e.is_action_pressed("fly"):
		leave()
	elif e.is_action_pressed("reset"):
		respawn()
	elif e.is_action_pressed("air_shot"):
		snd.call("play", "horn", -10.0)
		if hits != null:
			hits.call("honk")
	else:
		for a: String in ["attack", "descend", "burst", "summon", "skill_next", "awaken", "fruit", "fajue", "toggle_auto", "ult", "weapon_next", "weapon_1", "weapon_2", "weapon_3", "realm_prev", "realm_next"]:
			if e.is_action(a):
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()


const MOUSE_EAT := ["attack", "descend", "burst", "fajue", "air_shot"]


func _unhandled_input(e: InputEvent) -> void:
	if not driving and e.is_action_pressed("vehicle"):
		var why := block()
		if why == "":
			_own_only()
			enter()
			get_viewport().set_input_as_handled()
		elif why != "off":
			_toast(why)


## GM 面板开着：单次按键都让给面板（油门方向这些持续按的照常读，能边开边调）
func _gm_open() -> bool:
	var en: Variant = main.get("_debug_entry")
	return is_instance_valid(en) and bool((en as Node).call("panel_open"))


## GM 面板「召车」：换成这辆再上车（离停着的同一辆近就直接坐进去）
func summon(id: String) -> bool:
	if driving:
		swap(id)
		return true
	if Own.is_air(id):
		air.set("id", id)
	if id != car_id:
		car_id = id
		skin = 0
		if car != null and is_instance_valid(car):
			car.queue_free()
		car = null
	var why := block()
	if why != "":
		if why != "off":
			_toast(why)
		return false
	return enter()


## 玩家自己召车（触屏「车」键 / vehicle 动作）只能召拥有的车：手上这辆没买（例如 GM 面板召过的）就换回喵喵。GM 面板 summon() 不查
func _own_only() -> void:
	if _is_air() and Own.owned(car_id):
		return
	var want := Own.pick(car_id)
	if want == car_id:
		return
	car_id = want
	skin = 0
	if car != null and is_instance_valid(car):
		car.queue_free()
	car = null


## 手机车库「使用」（scripts/phone/，2026-12-17）：在主角身边停一辆这车（不上车，走近按 F / 触屏「车」上车）；开着车时原地换车。
## 返回 "" = 放好了，否则是给玩家看的原因
func park(id: String, sk: int) -> String:
	if not Own.owned(id):
		return "还没解锁这辆车"
	if Own.is_air(id):      # VA-01 飞行器：开着车先下车，再交给 va_ctl
		if driving and not _flying():
			leave(true)
		if not _flying() and not _level_ok():
			return "这里开不了飞行器"
		car_id = id
		skin = sk
		return str(air.call("park", id, sk))
	if _flying():
		air.call("leave", true)
	if driving:
		swap(id)
		skin = sk
		car.call("set_skin", skin)
		return ""
	# 召车只是在地上放一辆，人不上车：空战 / 御剑 / 放大招时也能召（2026-12-17 用户「空战也可以召唤」），只拦死了 / 倒地 / 不在大世界
	if not _level_ok():
		return "这里开不了车"
	if player.dead or player.is_downed():
		return "现在召不了车"
	var lv: Node3D = main.get("level")
	_bind(lv)
	var fl := Callable(lv, "floor_at")
	var s: RefCounted = Sim.new()
	s.call("setup", Tune.of(id), fl)
	var p := player.global_position
	var yaw := rig.yaw + PI
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(-cos(yaw), 0.0, sin(yaw))
	# 地上：主角右手边 3 米、略靠前；天上：脚下正下方。放不下就往外一圈圈找最近能放平的地方
	var c := Vector3(p.x, p.y, p.z)
	if p.y - float(fl.call(p.x, p.z, p.y)) <= 2.5:
		c += right * 3.0 + fwd * 1.2
	var at := _spot_near(c, p.y + 0.5, yaw, s, fl)
	if at.is_empty():
		return "附近找不到能放车的地方"
	car_id = id
	skin = sk
	sim = s
	var q: Vector3 = at[0]
	sim.call("place", q, float(at[1]), Vector3.ZERO)
	_build(lv)
	_form = 0.0
	_idle_t = 0.0
	fx.call("land", sim.get("pos"), 5.0)
	Sfx.play("ui_equip", -6.0)
	return ""


## 换涂装（GM 面板）
func paint() -> void:
	if _flying():
		air.call("paint")
		skin = int(air.get("skin"))
		return
	if not driving:
		return
	skin = (skin + 1) % (Tune.of(car_id)["skins"] as Array).size()
	car.call("set_skin", skin)
	_form = 0.0
	Sfx.play("ui_equip", -8.0)


## 找个放得下车的地方：先原地转一圈，再往外挪
func _spot(p: Vector3, yaw: float, s: RefCounted) -> Array:
	for r: float in [0.0, 2.0, 4.0, 6.5]:
		for i in (1 if r == 0.0 else 8):
			var q := p + Vector3(sin(yaw + TAU * float(i) / 8.0), 0.0, cos(yaw + TAU * float(i) / 8.0)) * r
			for k: float in [0.0, 0.4, -0.4, 0.8, -0.8, PI * 0.5]:
				if bool(s.call("fits", q, yaw + k)):
					return [q, yaw + k]
	return []


## 召车找地方：c 的水平位置往外一圈圈找（最远 40 米），每个点取 top 以下的地面（人在天上就是脚下那层地 / 楼顶），
## 能放平（vh_sim.fits）的第一个就是最近的；返回 [落点, 车头朝向]，找不到返回 []
func _spot_near(c: Vector3, top: float, yaw: float, s: RefCounted, fl: Callable) -> Array:
	for r: float in [0.0, 2.0, 4.0, 6.5, 9.0, 12.5, 16.5, 21.0, 26.0, 32.0, 40.0]:
		var n := 1 if r == 0.0 else clampi(int(r * 1.2), 8, 24)
		var turns: Array = [0.0, 0.4, -0.4, 0.8, -0.8, PI * 0.5] if r < 7.0 else [0.0, PI * 0.5]     # 远圈少试几个朝向，最坏也就几百次查地面
		for i in n:
			var a := yaw + TAU * float(i) / float(n)
			var q := c + Vector3(sin(a), 0.0, cos(a)) * r
			q.y = float(fl.call(q.x, q.z, top))
			if not is_finite(q.y) or q.y < -50.0:
				continue
			for k: float in turns:
				if bool(s.call("fits", q, yaw + k)):
					return [q, yaw + k]
	return []


func enter() -> bool:
	if driving or block() != "":
		return false
	if _is_air():
		air.set("id", car_id)
		air.set("skin", skin)
		return bool(air.call("enter"))
	var lv: Node3D = main.get("level")
	_bind(lv)
	var near := car != null and is_instance_valid(car) and player.global_position.distance_to(car.global_position) < ENTER_R
	var fl := Callable(lv, "floor_at")
	if not near:
		var s: RefCounted = Sim.new()
		s.call("setup", Tune.of(car_id), fl)
		var p := player.global_position
		var yaw := rig.yaw + PI
		var v := Vector3(player.velocity.x, 0.0, player.velocity.z).limit_length(45.0)
		var gy := float(fl.call(p.x, p.z, p.y))
		var high := p.y - gy > 2.5
		if not high:
			var at := _spot(Vector3(p.x, gy, p.z), yaw, s)
			if at.is_empty():
				_toast("这儿放不下车")
				return false
			p = at[0]
			yaw = at[1]
		sim = s
		sim.call("place", Vector3(p.x, gy if not high else p.y, p.z), yaw, v)
		if high:      # 在天上召：车跟着人一起掉下去
			sim.set("grounded", false)
			sim.set("pos", p)
			sim.set("vel", Vector3(v.x, clampf(player.velocity.y, -12.0, 6.0), v.z))
		_build(lv)
		_form = 0.0
		fx.call("land", sim.get("pos"), 5.0)
		Sfx.play("ui_equip", -6.0)
	# 主角交出来
	player.force_ground(true)
	(main.get("swords") as Node).call("dismiss_all")
	player.velocity = Vector3.ZERO
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.hero.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.body_root.transform = Transform3D.IDENTITY
	player.spin.rotation = Vector3.ZERO
	if player.melee.sword != null:
		player.melee.sword.visible = false
	_hp = player.melee.hp
	driving = true
	_idle_t = 0.0
	_vis_y = (sim.get("pos") as Vector3).y
	sim.set("in_nitro", false)
	cam = Cam.new()
	cam.set("pfx", main.get("_blur_mat"))      # VS-01：开车的运动模糊写 drive
	cam.call("start", rig, float(sim.get("yaw")), _vis_y)
	_hint_n += 1
	hud.call("open", sim, [["Shift", "漂移"], ["空格", "氮气"], ["F", "下车"]] if _hint_n <= 2 else [])
	snd.call("play", "start", -9.0)
	_combat_hud(false)
	hud.call("card", Tune.of(car_id))
	_sync_player(0.0)
	return true


## 战斗那一块（技能框、兵器、准星）开车时收起来；只改透明度，hud.gd 自己的显隐缓存不受影响
func _combat_hud(on: bool) -> void:
	var h: Variant = main.get("hud")
	if not is_instance_valid(h):
		return
	for nm: String in ["_combat", "_sk_root", "_cross", "plate"]:      # VS-01：底部气血 / 灵力 / 修为条换成载具仪表盘（vh_dash.gd）
		var c: Variant = (h as Node).get(nm)
		if is_instance_valid(c) and c is CanvasItem:
			(c as CanvasItem).modulate.a = 1.0 if on else 0.0
	for nm: String in ["_awk_lab", "_awk_vb"]:      # 觉醒条摆在底部条上面，hud.gd 每帧改它的 modulate：用 self_modulate 压掉
		var w: Variant = (h as Node).get(nm)
		if is_instance_valid(w) and w is CanvasItem:
			(w as CanvasItem).self_modulate.a = 1.0 if on else 0.0


func _build(lv: Node3D) -> void:
	if car != null and is_instance_valid(car):
		car.queue_free()
	car = Car.new()
	lv.add_child(car)
	car.call("build", car_id, skin, not bool(main.get("_mobile")))
	if fx == null or not is_instance_valid(fx):
		fx = Fx.new()
		lv.add_child(fx)
		fx.call("build", bool(main.get("_mobile")))
		fx.set("petals", str(main.get("_level_id")) == "city")
	if snd == null or not is_instance_valid(snd):
		snd = Snd.new()
		lv.add_child(snd)
	snd.call("engine", car_id)
	fx.call("style", Own.quality(car_id))      # VS-01：高品质车特效加料
	fx.call("cut")


## 换了关卡：老的跟着老关卡一起没，这里只清引用
func _bind(lv: Node3D) -> void:
	if level == lv:
		return
	level = lv
	car = null
	fx = null
	snd = null
	sim = null
	hits = Hits.new()
	hits.call("setup", self, lv)
	ground = Ground.new()
	ground.call("setup", lv)
	if lv.has_signal("wrapped") and not lv.is_connected("wrapped", _on_wrapped):
		lv.connect("wrapped", _on_wrapped)


func _on_wrapped(off: Vector3) -> void:
	if sim == null:
		return
	sim.set("pos", (sim.get("pos") as Vector3) + off)
	sim.set("safe_pos", (sim.get("safe_pos") as Vector3) + off)
	if fx != null:
		fx.call("shift", off)
	if cam != null:
		cam.call("shift", off)


## 换一辆：原地变，车速留着
func swap(id: String) -> void:
	if not driving or id == car_id:
		return
	if _flying() or Own.is_air(id):      # VA-01：飞行器之间原地换；车和飞行器之间 = 下来再上
		if _flying() and Own.is_air(id):
			air.call("swap", id)
			car_id = id
			skin = 0
			return
		leave(true)
		car_id = id
		skin = 0
		if car != null and is_instance_valid(car):
			car.queue_free()
		car = null
		enter()
		return
	car_id = id
	skin = 0
	var v: Vector3 = sim.get("vel")
	var p: Vector3 = sim.get("pos")
	var y: float = sim.get("yaw")
	var n: float = sim.get("nitro")
	sim.call("setup", Tune.of(id), sim.get("floor_fn"))
	sim.call("place", p, y, v)
	sim.set("nitro", n)
	_build(level)
	_form = 0.0
	Sfx.play("ui_equip", -6.0)
	snd.call("play", "start", -11.0, 1.1)
	hud.call("card", Tune.of(id))


## 放回路上
func respawn() -> void:
	if _flying():
		air.call("respawn")
		return
	sim.call("place", (sim.get("safe_pos") as Vector3) + Vector3(0, 0.05, 0), float(sim.get("safe_yaw")))
	_water = 0.0
	_form = 0.0
	_vis_y = (sim.get("pos") as Vector3).y
	cam.call("jump", float(sim.get("yaw")), _vis_y)
	fx.call("cut")
	Sfx.play("ui_equip", -8.0)


## 下车。开得快 = 弹出去（往上蹿一下、带着一点车速落地）；停着 = 从左边下来
func leave(quiet := false) -> void:
	if _flying():
		air.call("leave", quiet)
		return
	if not driving:
		return
	driving = false
	var v: Vector3 = sim.get("vel")
	var sp := v.length()
	var l: Vector3 = sim.call("left")
	var p: Vector3 = sim.get("pos")
	var b: Vector3 = Tune.of(car_id)["box"]
	var out := p
	for sd: float in [1.0, -1.0, 0.0]:
		out = p + l * sd * (b.x + 0.75)
		if sd == 0.0 or float(level.call("floor_at", out.x, out.z, p.y + 0.3)) - p.y < 0.9:
			if sd == 0.0:
				out.y = p.y + b.z
			break
	if sp > 9.0:
		out = p + Vector3(0.0, b.z + 0.3, 0.0)
	sim.set("in_gas", 0.0)
	sim.set("in_brake", 0.0)
	sim.set("in_steer", 0.0)
	sim.set("in_hand", true)
	sim.set("in_nitro", false)
	cam.call("stop")
	cam = null
	hud.call("close")
	_combat_hud(true)
	pad.call("stop")
	player.visual.transform = Transform3D(Basis(Vector3.UP, float(sim.get("yaw")) + PI), Vector3.ZERO)
	player.visual.visible = not player.dead
	player.hero.process_mode = Node.PROCESS_MODE_INHERIT
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.call("_set_dun", false)
	player.global_position = out + Vector3(0, 0.05, 0)
	player.face_now(float(sim.get("yaw")) + PI)
	player.velocity = Vector3(v.x * 0.55, 8.5 if sp > 9.0 else 0.0, v.z * 0.55)
	_sync_level(player.global_position)
	player.set_meta("veh_bits", 0)
	if not quiet:
		snd.call("play", "shift", -8.0, 0.8)


func _sync_level(p: Vector3) -> void:
	level.set("_last", p)
	level.set("_last_phys", Vector2(p.x, p.z))


# ====================================================================
# 触屏：touch_controls.gd 开车时问这几个
# ====================================================================

func touch_on(id: String) -> bool:
	return id == "attack" or id == "down" or id == "dash" or id == "move"


func touch_text(id: String) -> String:
	if _flying():
		return str(air.call("touch_text", id))
	return str({"attack": "漂", "down": "刹", "dash": "氮", "move": "下"}.get(id, ""))


func touch_act(id: String) -> String:
	if _flying():
		return str(air.call("touch_act", id))
	return str({"attack": "jump", "down": "move_back", "dash": "sprint", "move": "vehicle"}.get(id, ""))


## 键外面那圈量条：氮气键画蓝氮，漂移键画黄氮
func touch_ring(id: String) -> Array:
	if _flying():
		return air.call("touch_ring", id)
	if sim == null:
		return []
	if id == "dash":
		return [float(sim.get("nitro")), Color("38c6ff")]
	if id == "attack":
		return [float(sim.get("burst")) / 3.0, Color("ffc933")]
	return []


# ====================================================================
# 每帧
# ====================================================================

func _process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	cost_us = float(Time.get_ticks_usec() - t0)


func _lap(nm: String) -> void:
	var n := Time.get_ticks_usec()
	cost[nm] = int(cost.get(nm, 0)) + n - _c0
	if log_hits and n - _c0 > 8000:
		print("[vh] 卡 %s %.1f ms" % [nm, float(n - _c0) / 1000.0])
	_c0 = n


## 进图的黑场里先把车、特效、声音建好画几帧（着色器编译、读网格都在这时候），第一次上车不卡
func _prewarm() -> void:
	var lv: Variant = main.get("level")
	if not is_instance_valid(lv) or not MAPS.has(str(main.get("_level_id"))) or _warm_lv == lv:
		return
	if not bool(main.get("_switching")):
		_warm_n = 99      # 没赶上黑场（自检直接塞进来的）：照样一步一步来
	_warm_n += 1
	if _warm_n < 24:
		return
	if level != lv:
		_bind(lv as Node3D)
		return
	if fx == null:
		fx = Fx.new()
		level.add_child(fx)
		fx.call("build", bool(main.get("_mobile")))
		fx.set("petals", str(main.get("_level_id")) == "city")
		return
	if snd == null:
		snd = Snd.new()
		level.add_child(snd)
		return
	var c3 := get_viewport().get_camera_3d()
	if _warm_car == null:
		_warm_car = Car.new()
		level.add_child(_warm_car)
		_warm_car.call("build", Own.DEFAULT if _is_air() else car_id, 0, not bool(main.get("_mobile")))
		_warm_car.scale = Vector3.ONE * 0.02
		_warm_f = 0
	_warm_f += 1
	if c3 != null:
		var p := c3.global_position - c3.global_basis.z * 2.0
		_warm_car.global_position = p
		fx.call("warm", p)
	if _warm_f > 5:
		_warm_car.queue_free()
		_warm_car = null
		fx.call("warm_end")
		_warm_lv = lv
		_warm_n = 0


func _tick(dt: float) -> void:
	if not driving:
		if main.get("level") == null and hud.visible and float(hud.get("_hint")) > 0.0:
			hud.set("_hint", 0.0)      # 回主城了：提示一起收
		if _warm_lv != main.get("level"):
			_prewarm()
	if _is_air() or _flying():      # VA-01：飞行器的每帧在 va_ctl
		air.call("tick", dt)
		return
	_c0 = Time.get_ticks_usec()
	if level != null and not is_instance_valid(level):
		_lost()
	if sim == null or car == null or not is_instance_valid(car):
		return
	if driving:
		if not _level_ok() or player.dead or player.is_downed() or (player.process_mode != Node.PROCESS_MODE_DISABLED):
			leave(true)      # 关卡 / 玩法把人接走了（撤离、陨落、过场）
		elif player.melee.hp < _hp - player.melee.hp * 0.04 - 0.5:
			leave()          # 挨了一下重的：被打下车
			_hp = player.melee.hp
	if driving:
		if not auto_input:
			_read_input()
		player.mp = minf(player.mp + player.mp_max() * 0.10 * dt, player.mp_max())      # 坐车时蓝照常回（主角自己的每帧停着）
	var v: float = sim.call("speed")
	if driving or v > 0.3 or not bool(sim.get("grounded")):
		var sf := float(ground.call("at", sim.get("pos"))) if bool(sim.get("grounded")) else 0.0
		sim.set("off", move_toward(float(sim.get("off")), sf, dt * 5.0))
		sim.call("step", dt)
		_lap("sim")
		_idle_t = 0.0
		hits.call("tick", dt, driving)
		_lap("hits")
	else:
		_idle_t += dt
	_events()
	_lap("events")
	_water_tick(dt)
	_pose(dt)
	_light(dt)
	_lap("pose")
	if driving and float(sim.get("in_gas")) > 0.5 and v < 1.5 and bool(sim.get("grounded")):
		_stuck += dt
		if _stuck > 1.6:
			_stuck = -6.0
			hud.call("hint", [["退格", "回到路上"]], 4.0)
	else:
		_stuck = minf(_stuck + dt, 0.0) if _stuck < 0.0 else 0.0
	if driving:
		_sync_player(dt)
		_lap("player")
		cam.call("tick", dt, sim, Vector3((sim.get("pos") as Vector3).x, _vis_y, (sim.get("pos") as Vector3).z), (car.get("def") as Dictionary)["box"])
	elif player.global_position.distance_to(car.global_position) > 170.0 and _idle_t > 4.0:
		car.queue_free()      # 丢在远处的车收掉，再召就是新的
		car = null
		snd.call("silence")
		return
	_lap("cam")
	fx.call("tick", dt, car, sim, driving)
	_lap("fx")
	var near := 1.0 if driving else clampf(1.0 - player.global_position.distance_to(car.global_position) / 40.0, 0.0, 1.0)
	_snd_dt += dt
	_snd_odd = not _snd_odd
	if _snd_odd:      # 声音隔一帧更新一次，听不出来
		snd.call("tick", _snd_dt, sim, driving, near)
		_snd_dt = 0.0
	_lap("snd")


func _lost() -> void:
	level = null
	sim = null
	car = null
	fx = null
	snd = null
	hits = null
	ground = null
	if driving:
		driving = false
		if cam != null:
			cam.call("stop")
			cam = null
		hud.call("close")
		_combat_hud(true)
		player.hero.process_mode = Node.PROCESS_MODE_INHERIT
		player.visual.transform = Transform3D.IDENTITY
		player.visual.visible = true
		player.set_meta("veh_bits", 0)


func _read_input() -> void:
	var up := Input.get_action_strength("move_forward")
	var dn := Input.get_action_strength("move_back")
	var st := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var tc: Variant = main.get("touch")
	if tc != null and is_instance_valid(tc):
		# 触屏：不用一直推着油门 —— 没踩刹车就自己走；摇杆只管方向（拉到底 = 刹车）
		var stick: Vector2 = tc.get("_stick_vec") if bool(tc.get("_stick_on")) else Vector2.ZERO
		var btn := false
		for i: int in (tc.get("_down") as Dictionary):
			btn = btn or str(((tc.get("BUTTONS") as Array)[i] as Dictionary)["id"]) == "down"
		dn = 1.0 if btn or stick.y > 0.85 else 0.0
		up = 0.0 if dn > 0.0 else 1.0
		st = Pad.shape(clampf(-stick.x * 1.15, -1.0, 1.0), 0.10, 1.25)      # 中间细、两头够：轻推微调，推到底满舵
	var jp: Array = pad.call("read", float((sim.get("t") as Dictionary)["expo"]))      # 手柄：[油门, 刹车, 方向, 手刹, 氮气]，没人碰 = 全 0
	sim.set("in_gas", maxf(up, float(jp[0])))
	sim.set("in_brake", maxf(dn, float(jp[1])))
	sim.set("in_steer", st if absf(st) > absf(float(jp[2])) else float(jp[2]))
	# 2026-12-17 负责人：电脑上漂移改 Shift、氮气改空格（手柄 / 触屏不变）
	sim.set("in_hand", Input.is_action_pressed("sprint") or bool(jp[3]))
	sim.set("in_nitro", Input.is_action_pressed("jump") or bool(jp[4]))
	rig.yaw -= float(jp[5]) * 2.4 * get_process_delta_time()
	rig.pitch = clampf(rig.pitch - float(jp[6]) * 1.6 * get_process_delta_time(), CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)


func _events() -> void:
	var ev: Array = sim.get("events")
	if ev.is_empty():
		return
	sim.set("events", [])
	var xf: Transform3D = (car.get("body") as Node3D).global_transform
	var d: Dictionary = car.get("def")
	var ex: Vector3 = d["exh"]
	for e: Array in ev:
		match str(e[0]):
			"burst":
				var n: int = e[1]
				fx.call("burst", Transform3D(xf.basis, xf * Vector3(0.0, ex.y, ex.z - 0.2)), n, xf, d["box"])
				_push(n)
				snd.call("play", "burst", -6.0 + 1.5 * n, 1.08 - 0.06 * n)
				rig.fov_punch(4.0 + 3.0 * n)
				pad.call("rumble", 0.5, 0.7, 0.25)
				rig.add_trauma(0.16 + 0.10 * n)
				rig.kick_rush(0.45 + 0.15 * n)
			"nitro":
				snd.call("play", "nitro_on", -7.0)
				if float(sim.get("boost_t")) <= 0.0:      # 同一下放了黄氮（burst 已经炸过更大的一层）就不再盖一层蓝的
					fx.call("boom", Transform3D(xf.basis, xf * Vector3(0.0, ex.y, ex.z - 0.2)), 0, false, xf, d["box"])      # VS-01：蓝氮起火也有一层轻的音爆
					_push(0)
				rig.fov_punch(3.0)
				rig.add_trauma(0.10)
			"empty":
				hud.call("deny")
			"tier":
				hud.call("tier_up", e[1])
				snd.call("play", "tier", -13.0, 0.9 + 0.15 * float(e[1]))
			"shift":
				if int(e[1]) > 0 and driving:
					snd.call("play", "shift", -15.0)
					if float(sim.get("in_gas")) > 0.6 and int(sim.get("gear")) <= 5:
						for s: float in [1.0, -1.0]:
							fx.call("pop", xf * Vector3(ex.x * s, ex.y, ex.z - 0.1), -xf.basis.z)
						snd.call("play", "pop", -17.0, 1.2)
			"land":
				var h: float = e[1]
				if h > 2.5:
					fx.call("land", sim.get("pos"), h)
					snd.call("play", "bump" if h < 11.0 else "crash", clampf(-16.0 + h * 0.7, -16.0, -5.0), 0.8)
					rig.add_trauma(clampf(h * 0.035, 0.05, 0.55))
					_lean_v.y -= h * 0.16
			"drift_end":
				hud.call("drift_end", e[1])
			"wall":
				var hit: float = e[3]
				var n2: Vector3 = e[2]
				var v: Vector3 = sim.get("vel")
				fx.call("sparks", e[1], v.normalized() + n2 * 0.5, clampi(int(hit * 1.2), 3, 22), 5.0 + v.length() * 0.22, Color(1.0, 0.64, 0.2), (sim.get("pos") as Vector3).y)
				if hit > 5.0:
					snd.call("play", "crash" if hit > 15.0 else "bump", clampf(-15.0 + hit * 0.45, -15.0, -3.0))
					rig.add_trauma(clampf(hit * 0.022, 0.05, 0.7))
					pad.call("rumble", clampf(hit * 0.03, 0.1, 1.0), clampf(hit * 0.05, 0.2, 1.0), 0.18)
					if hit > 15.0:
						fx.call("chips", e[1], n2, 12, 7.0, [Color(0.3, 0.32, 0.38), Color(0.9, 0.92, 0.96)], 0.15, (sim.get("pos") as Vector3).y)


## 氮气推头（VS-01）：lv 0 = 蓝氮，1~3 = 黄氮档。车头猛地一抬（悬挂弹簧给一脚）+ 镜头被甩后、往下一沉
func _push(lv: int) -> void:
	_lean_v.x -= [0.9, 1.5, 2.0, 2.6][clampi(lv, 0, 3)]
	if cam != null:
		cam.call("kick", lv)


func _water_tick(dt: float) -> void:
	var co: Variant = level.get("coast")
	var p: Vector3 = sim.get("pos")
	var wet := co != null and bool((co as Object).call("in_water", p.x, p.z)) and p.y < float((co as Object).get("sea")) + 0.35
	if wet:
		var v: Vector3 = sim.get("vel")
		sim.call("bump", Vector3.ZERO, exp(-1.5 * dt))
		if v.length() > 3.0:
			fx.call("splash", p + Vector3(0, 0.1, 0), v, clampf(v.length() / 25.0, 0.3, 1.3))
		_water += dt
		sim.set("_safe_t", -0.5)      # 泡在水里的地方不算安全，别记
		sim.set("_cand", sim.get("safe_pos"))
		sim.set("_cand_yaw", sim.get("safe_yaw"))
	else:
		_water = maxf(_water - dt, 0.0)
	var lost := p.y < (sim.get("safe_pos") as Vector3).y - 70.0 or not p.is_finite()
	if (_water > 1.5 or lost) and driving:
		respawn()


## 车身：地面的起伏滤一滤，悬挂按加速度点头 / 侧倾（欠阻尼的弹簧，会晃一下）
func _pose(dt: float) -> void:
	var p: Vector3 = sim.get("pos")
	var gr: bool = sim.get("grounded")
	_vis_y = p.y if not gr or absf(_vis_y - p.y) > 1.2 else lerpf(_vis_y, p.y, 1.0 - exp(-30.0 * dt))
	var pitch: float = sim.get("pitch")
	var roll: float = sim.get("roll")
	var yaw: float = sim.get("yaw")
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, roll), Vector3(p.x, _vis_y, p.z))
	var af: float = sim.get("acc_f")
	var al: float = sim.get("acc_l")
	# 加速抬头、刹车点头；往左拐车身往右倒
	var td: Dictionary = car.get("def")
	var dv := float(td["dive"])
	var rl := float(td["roll"])
	var want := Vector3(clampf(-af * dv, -0.13, 0.15), clampf(-absf(al) * 0.0006, -0.03, 0.0), clampf(al * rl, -0.20, 0.20))
	if not gr:
		want = Vector3(0.0, 0.06, 0.0)
	var h := minf(dt, 0.033)
	if bool(sim.get("grounded")) and float(sim.get("off")) > 0.4 and float(sim.call("speed")) > 5.0:      # 草地上颠
		_lean_v += Vector3(randf_range(-1, 1) * 0.5, randf_range(-1, 1) * 1.1, randf_range(-1, 1) * 0.6) * minf(float(sim.call("speed")) * 0.02, 0.7)
	_lean_v += ((want - _lean) * float(td["sus"]) - _lean_v * float(td["damp"])) * h
	_lean += _lean_v * h
	_lean.y = clampf(_lean.y, -0.11, 0.09)
	var v: float = sim.call("speed")
	var buzz := sin(Time.get_ticks_msec() * 0.07) * 0.0035 * (0.4 + float(sim.get("rpm"))) if driving else 0.0
	car.set("lean", Vector3(_lean.x, _lean.y + buzz, _lean.z))
	# 轮子：滚、转向、跟着地面上下
	var d: Dictionary = car.get("def")
	var rad: Vector2 = d["rad"]
	var vf: float = sim.call("fspeed")
	var hand: bool = sim.get("in_hand")
	car.set("spin_f", wrapf(float(car.get("spin_f")) + vf / rad.x * dt, -PI, PI))
	var rr := vf + float(sim.get("wheelspin")) * 16.0 + (6.0 if bool(sim.get("drift")) else 0.0)
	car.set("spin_r", wrapf(float(car.get("spin_r")) + (0.0 if hand and v > 3.0 else rr) / rad.y * dt, -PI, PI))
	var st := float(sim.get("steer")) * lerpf(0.60, 0.22, clampf(v / 45.0, 0.0, 1.0))
	if bool(sim.get("drift")):
		st = clampf(-float(sim.get("ang")) * 0.85 + float(sim.get("steer")) * 0.12, -0.65, 0.65)      # 漂移：前轮顺着车的去向反打
	car.set("steer_vis", lerpf(float(car.get("steer_vis")), st, 1.0 - exp(-14.0 * dt)))
	var lift: PackedFloat32Array = car.get("lift")
	var wh: PackedFloat32Array = sim.get("wheel_h")
	for i in 4:
		var want_l := -0.10
		if gr:
			var at: Vector3 = d["wf"] if i < 2 else d["wr"]
			var q := car.global_transform * Vector3(at.x if i % 2 == 0 else -at.x, 0.0, at.z)
			want_l = clampf(wh[i] - q.y, -0.10, 0.12)
		lift[i] = lerpf(lift[i], want_l, 1.0 - exp(-24.0 * dt))
	car.set("lift", lift)
	_brake_k = move_toward(_brake_k, 1.0 if driving and (float(sim.get("in_brake")) > 0.2 or hand) else 0.0, dt * 9.0)
	car.call("put", &"brake", _brake_k)
	car.call("put", &"boost", lerpf(0.0, 1.0, clampf(float(fx.get("_fk")), 0.0, 1.0)) * 0.55)
	var gc: Color = Color(0.25, 0.75, 1.0).lerp(Color(1.0, 0.70, 0.18), float(fx.get("_gold")))
	car.call("put", &"boost_col", Vector3(gc.r, gc.g, gc.b))
	if _form < 1.0:
		_form = minf(_form + dt / 0.5, 1.0)
		car.call("put", &"appear", _form)
	car.call("pose", dt)


## 夜里：烟压暗、车灯亮；车顶往太阳看一眼，被楼挡着就整车变暗（每秒问 8 次）
func _light(dt: float) -> void:
	_shade_t -= dt
	if _shade_t <= 0.0:
		_shade_t = 0.125
		var sun: Variant = level.get("sun")
		_shade_to = 0.0
		if sun is DirectionalLight3D and level.has_method("solid_at"):
			var o := car.global_position + Vector3(0, 1.0, 0)
			var dir := (sun as DirectionalLight3D).global_basis.z.normalized()
			var st := 2.5
			for i in 26:
				o += dir * st
				st *= 1.09
				if o.y > 230.0:
					break
				if bool(level.call("solid_at", o)):
					_shade_to = 1.0
					break
	_shade = lerpf(_shade, _shade_to, 1.0 - exp(-9.0 * dt))
	car.call("put", &"shade", _shade)
	var lf: Variant = level.get("life")
	var n := float((lf as Object).get("night")) if lf != null and is_instance_valid(lf) else (1.0 if str(main.get("_level_id")) == "tokyo_tower" else 0.0)
	fx.set("night", n)
	fx.set("amb", lerpf(1.0, 0.45, n))
	car.call("put", &"head", lerpf(0.25, 1.2, n) if driving else 0.1)


## 主角跟着车：位置、联机要发的速度 / 朝向、坐姿
func _sync_player(dt: float) -> void:
	var p: Vector3 = sim.get("pos")
	var v: Vector3 = sim.get("vel")
	var d: Dictionary = car.get("def")
	player.global_position = Vector3(p.x, p.y + 0.02, p.z)
	player.velocity = v
	_sync_level(player.global_position)
	player.ground_ref = p.y
	var sp: float = sim.call("speed")
	player.call("_set_dun", sp > (10.0 if player.dun_active else 14.0))      # 和飞行同一条规矩：跑得快的时候怪不索敌
	_hp = maxf(player.melee.hp, 0.0)
	# 车型下标 3 位：低 2 位放 20~21、第 3 位放 24（2026-12-17 VS-01 加到 8 台）；涂装 22~23（每车 4 套）
	var ci := maxi(Tune.ORDER.find(car_id), 0)
	var bits := BIT | ((ci & 3) << 20) | ((skin & 3) << 22) | ((ci >> 2) << 24)
	if float(sim.call("boost_k")) > 0.0:
		bits |= 1 << 25
	if bool(sim.get("drift")):
		bits |= 1 << 26
	player.set_meta("veh_bits", bits)
	if not d.has("seat"):
		player.visual.visible = false
		player.visual.transform = Transform3D(Basis(Vector3.UP, float(sim.get("yaw")) + PI), Vector3.ZERO)
		return
	player.visual.visible = _form > 0.35
	player.visual.global_transform = (car.get("body") as Node3D).global_transform * Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SIT_K), d["seat"])
	sit(player.hero, dt, float(sim.get("steer")), float(sim.get("acc_f")), float(sim.get("acc_l")))


## 坐姿：两腿往前伸、手扶方向盘跟着打；加减速 / 过弯时头和上身被甩一下（remote_player 也用）
static func sit(h: Node3D, dt: float, steer: float, af: float, al: float) -> void:
	h.call("animate", dt, 0.0, 0.0, false, false)
	for s: String in ["l", "r"]:
		var k := 1.0 if s == "l" else -1.0
		(h.get("leg_" + s) as Node3D).rotation = Vector3(1.42, 0.0, -0.10 * k)
		(h.get("shin_" + s) as Node3D).rotation.x = -0.45
		(h.get("arm_" + s) as Node3D).rotation = Vector3(1.05 + steer * 0.22 * k, 0.0, 0.16 * k)
		(h.get("fore_" + s) as Node3D).rotation.x = 0.45
	(h.get("upper") as Node3D).rotation = Vector3(clampf(af * 0.006, -0.16, 0.14), 0.0, clampf(-al * 0.006, -0.16, 0.16))
	(h.get("head") as Node3D).rotation = Vector3(clampf(-af * 0.004, -0.1, 0.1), steer * 0.35, clampf(al * 0.005, -0.12, 0.12))
