extends Node
## VA-01 飞行器 · 控制器：vh_ctl.gd（载具总入口）的子节点。手上那台是飞行器（vh_own.is_air）时，召唤 / 上下机 / 换机 / 每帧都转到这里。
## 对外仍用 vh_ctl 的几个字段（driving / car / car_id / sim / hud），手机车库「使用」、「F 上车」、触屏换键、手机冻结输入都不用改。
##
## 操作（调研第 5 节：意图式，玩家说「往哪飞、多快、要不要推进 / 闪避」，姿态由辅助层配平）：
##   键鼠 —— W 前进 / 油门 · S 刹车（能悬停的机型慢了 = 后退）· A D 转向（机翼自动协调侧倾）· 镜头往上看 / 往下看 = 爬升 / 俯冲（看哪飞哪，va_cam.aim_cmd）· 空格 上升 / 拉起 · Ctrl 或 C 下降 / 俯冲（按着时以键为准）
##           Shift 推进 · Q / E 往左 / 右侧闪（能悬停的机型按住 = 横移）· 鼠标看四周（松手自己回正）· F 下机 · 退格 回到安全处
##   手柄 —— 右扳机油门 · 左扳机刹车 · 左摇杆左右转向 / 上下爬升 · A 或 RB 推进 · X / B 侧闪 · 右摇杆看四周 · Y 下机 · 上键换机 · Back 回安全处
##   触屏 —— 不用一直推油门（没刹车就自己往前）· 摇杆左右转向、上下爬升 · 「滚」侧闪 ·「推」推进 ·「刹」刹车 / 悬停 ·「下」下机
## 下机：离地近 = 停在原地（能悬停的落到地面）；在高空 = 人跳下去，机身化成光收起来（再召就在身边）。
## 联机：主角的状态包第 19 位 = 开着载具、第 27 位 = 是飞行器，20~21 = 哪架、22~23 涂装、25 推进（vh_ghost / va_ghost 按它画）。
## 只做移动和表现，不改数据不产收益（服务端只需要速度上限，需人工确认，见 _tasks/vehicle_air/DESIGN.md）。故意不写 class_name。

const T := preload("res://scripts/vehicle/va_tune.gd")
const Air := preload("res://scripts/vehicle/vh_air.gd")
const Own := preload("res://scripts/vehicle/vh_own.gd")
const Sim := preload("res://scripts/vehicle/va_sim.gd")
const Craft := preload("res://scripts/vehicle/va_craft.gd")
const Cam := preload("res://scripts/vehicle/va_cam.gd")
const Fx := preload("res://scripts/vehicle/va_fx.gd")
const Snd := preload("res://scripts/vehicle/va_audio.gd")
const Hud := preload("res://scripts/vehicle/va_hud.gd")
const Pad := preload("res://scripts/vehicle/vh_pad.gd")
const Sfx := preload("res://scripts/sfx.gd")
const BIT := 1 << 19
const AIR_BIT := 1 << 27
const ENTER_R := 6.0
const HIGH := 4.0              # 离地超过这么高下机 = 跳机（机身收起来）

var host: Node                 # vh_ctl
var main: Node
var player: Player
var rig: CameraRig
var level: Node3D
var sim: RefCounted
var craft: Node3D
var fx: Node3D
var cam: RefCounted
var snd: Node
var hud: CanvasLayer
var pad := Pad.new()
var flying := false
var id := "bamboo"
var skin := 0
var assist := 1.0
var _form := 1.0
var _fade := -1.0              # ≥0：机身正在化光收起（0→1）
var _hp := -1.0
var _idle_t := 0.0
var _hint_n := 0
var _q_t := 0.0                # Q / E 按下多久（侧闪还是横移）
var _e_t := 0.0
var _side := 0.0
var _bt := 0.0                 # 气流颠簸的时间
var _st_k := 0.0               # 键盘转向 / 升降：按下后很快爬满、松手更快回零、反打直接穿过去（数字键也有模拟量的顺滑）
var _cl_k := 0.0
var _dodge_alt := 1
var _lost_t := 0.0
var _shade := 0.0
var _shade_to := 0.0
var _shade_t := 0.0
var _pk := 1.0
var cost_us := 0.0


func setup(h: Node) -> void:
	host = h
	main = h.get("main")
	player = main.get("player")
	rig = main.get("cam")
	name = "Air"
	hud = Hud.new()
	hud.set("touch", bool(main.get("_touch")))
	add_child(hud)
	for a: Array in [["va_down", [KEY_CTRL, KEY_C]], ["va_dodge", []]]:
		if not InputMap.has_action(str(a[0])):
			InputMap.add_action(str(a[0]))
			for k: int in a[1]:
				var ev := InputEventKey.new()
				ev.physical_keycode = k as Key
				InputMap.action_add_event(str(a[0]), ev)


# ====================================================================
# 放机、上下机
# ====================================================================

func _lv() -> Node3D:
	return main.get("level") as Node3D


func _bind(lv: Node3D) -> void:
	if level == lv:
		return
	level = lv
	craft = null
	fx = null
	snd = null
	sim = null
	if lv.has_signal("wrapped") and not lv.is_connected("wrapped", _on_wrapped):
		lv.connect("wrapped", _on_wrapped)


func _new_sim(air_id: String) -> RefCounted:
	var s: RefCounted = Sim.new()
	s.call("setup", air_id, Callable(level, "floor_at"), Callable(level, "solid_at") if level.has_method("solid_at") else Callable())
	# 升限：关卡的 y_cap，再压在「往高空飞回主城」的离场高度下面 25 米 —— 开着飞行器不会一不小心飞出地图（要回主城先下机自己飞）
	var lvl := level
	var ex := _exit_y()
	s.set("cap_fn", func(p: Vector3) -> float:
		var c := float(lvl.call("y_cap", p)) if lvl.has_method("y_cap") else 1.0e5
		return minf(c, ex - 25.0))
	var co: Variant = level.get("coast")
	if co != null and is_instance_valid(co):
		var cobj := co as Object
		s.set("water_fn", func(x: float, z: float) -> float:
			return float(cobj.get("sea")) if bool(cobj.call("in_water", x, z)) else -INF)
	s.set("assist", assist)
	return s


## 关卡「往高空飞回主城」的高度（没有 = 很高）
func _exit_y() -> float:
	if level.has_method("_exit_y"):
		return float(level.call("_exit_y"))
	var sc := level.get_script() as Script
	if sc != null:
		var cm := sc.get_script_constant_map()
		if cm.has("EXIT_Y"):
			return float(cm["EXIT_Y"])
	return 1.0e5


## 停机位：地面平、头顶空
func _fits(s: RefCounted, p: Vector3, yaw: float) -> bool:
	var box: Vector3 = Air.of(id)["box"]
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var lft := Vector3(cos(yaw), 0.0, -sin(yaw))
	var fl := Callable(level, "floor_at")
	var y0 := p.y
	for o: Vector3 in [fwd * box.y, -fwd * box.y, lft * box.x, -lft * box.x]:
		var q := p + o
		var gy := float(fl.call(q.x, q.z, y0 + 1.5))
		if not is_finite(gy) or absf(gy - y0) > 0.7:
			return false
		if level.has_method("solid_at"):
			for hh: float in [0.8, 2.0]:
				if bool(level.call("solid_at", q + Vector3(0.0, hh, 0.0))):
					return false
	var top := float(s.get("_top")) - float(s.get("_bottom"))
	if level.has_method("solid_at") and bool(level.call("solid_at", p + Vector3(0.0, top + 0.6, 0.0))):
		return false
	return true


func _spot_near(s: RefCounted, c: Vector3, top: float, yaw: float) -> Array:
	var fl := Callable(level, "floor_at")
	for r: float in [0.0, 2.5, 4.5, 7.0, 10.0, 14.0, 19.0, 25.0, 32.0]:
		var n := 1 if r == 0.0 else clampi(int(r * 1.2), 8, 20)
		for i in n:
			var a := yaw + TAU * float(i) / float(n)
			var q := c + Vector3(sin(a), 0.0, cos(a)) * r
			q.y = float(fl.call(q.x, q.z, top))
			if not is_finite(q.y) or q.y < -50.0:
				continue
			for k: float in [0.0, PI * 0.5]:
				if _fits(s, q, yaw + k):
					return [q, yaw + k]
	return []


## 手机车库「使用」：在主角身边停一架（不上机）。人在天上：直接上机
func park(air_id: String, sk: int) -> String:
	if not Own.owned(air_id):
		return "还没解锁这架飞行器"
	if flying:
		swap(air_id)
		skin = sk
		craft.call("set_skin", skin)
		return ""
	var lv := _lv()
	_bind(lv)
	id = air_id
	skin = sk
	var p := player.global_position
	var gy := float(level.call("floor_at", p.x, p.z, p.y + 0.5))
	if p.y - gy > 3.0 and str(host.call("block")) == "":
		_drop_craft()
		return "" if enter() else "现在上不了飞行器"
	var s := _new_sim(air_id)
	var yaw := rig.yaw + PI
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(-cos(yaw), 0.0, sin(yaw))
	var c := Vector3(p.x, p.y, p.z) + right * 3.5 + fwd * 1.5
	var at := _spot_near(s, c, p.y + 0.5, yaw)
	if at.is_empty():
		return "附近找不到能停飞行器的地方"
	sim = s
	var q: Vector3 = at[0]
	sim.call("place", q - Vector3(0.0, float(sim.get("_bottom")), 0.0), float(at[1]), Vector3.ZERO)
	_build()
	_form = 0.0
	_fade = -1.0
	_idle_t = 0.0
	fx.call("dust_ring", q, 0.6)
	Sfx.play("ui_equip", -6.0)
	return ""


func _drop_craft() -> void:
	if craft != null and is_instance_valid(craft):
		craft.queue_free()
	craft = null
	var old: Variant = host.get("car")
	if old is Node and is_instance_valid(old):
		(old as Node).queue_free()      # 地上停着的车：换成飞行器就收掉
	host.set("car", null)


## 上机：离停着的那架近就坐上去，不然在身边（天上 = 脚下）召一架直接上
func enter() -> bool:
	if flying or str(host.call("block")) != "":
		return false
	var lv := _lv()
	_bind(lv)
	var near := craft != null and is_instance_valid(craft) and _fade < 0.0 and player.global_position.distance_to(craft.global_position) < ENTER_R + (2.0 if str(T.of(id)["pose"]) == "hang" else 0.0)
	if not near or sim == null or str(sim.get("id")) != id:
		_drop_craft()
		var s := _new_sim(id)
		var p := player.global_position
		var yaw := rig.yaw + PI
		var gy := float(level.call("floor_at", p.x, p.z, p.y + 0.3))
		var high := p.y - gy > 2.5
		var bottom := float(s.get("_bottom"))
		var hv := Vector3(player.velocity.x, 0.0, player.velocity.z)
		sim = s
		if high:
			# 在天上召：机身就在人脚下，带着人的速度；战机给够起码的速度，不然一上来就失速
			var t: Dictionary = T.of(id)
			var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
			var v := hv.limit_length(float(t["top"]))
			if str(t["cls"]) == "jet" or str(t["cls"]) == "sword":
				v = fwd * maxf(v.dot(fwd), float(t["vmin"]) * 1.15)
			sim.call("place", Vector3(p.x, p.y - bottom, p.z), yaw, Vector3(v.x, clampf(player.velocity.y, -8.0, 6.0), v.z))
		else:
			var at := _spot_near(s, Vector3(p.x, gy, p.z), p.y + 0.5, yaw)
			if at.is_empty():
				host.call("_toast", "这儿放不下飞行器")
				sim = null
				return false
			var q: Vector3 = at[0]
			sim.call("place", q - Vector3(0.0, bottom, 0.0), float(at[1]), Vector3.ZERO)
		_build()
		_form = 0.0
		fx.call("dust_ring", Vector3(p.x, gy, p.z), 0.7)
		Sfx.play("ui_equip", -6.0)
	_fade = -1.0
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
	flying = true
	host.set("driving", true)
	_idle_t = 0.0
	_lost_t = 0.0
	sim.set("in_nitro", false)
	cam = Cam.new()
	cam.set("pfx", main.get("_blur_mat"))      # 运动模糊写 drive（载具通用件，和车同一套）
	cam.set("aim_on", not OS.get_cmdline_user_args().has("--va-aim=off"))
	cam.call("start", rig, float(sim.get("yaw")), (sim.call("center") as Vector3).y)
	_hint_n += 1
	var hints: Array = []
	if _hint_n <= 2:
		hints = [["W / S", "前进 / 刹车"], ["A / D", "转向"], ["镜头上下", "爬升 / 俯冲"], ["空格 / Ctrl", "上升 / 下降"], ["Shift", "推进"], ["Q / E", "侧闪"], ["F", "下机"]]
	hud.call("open", sim, hints)
	hud.call("card", _card())
	host.call("_combat_hud", false)
	snd.call("play", "air_burst", -14.0, 1.3)
	_sync_player(0.0)
	return true


func _card() -> Dictionary:
	var a: Dictionary = Air.of(id)
	var t: Dictionary = T.of(id)
	return {"name": a["name"], "kind": a["kind"], "show": a["show"], "quality": Own.q_name(id), "feel": str(t.get("feel", a.get("desc", "")))}


func _build() -> void:
	_drop_craft()
	craft = Craft.new()
	level.add_child(craft)
	craft.call("build", id, skin, not bool(main.get("_mobile")))
	host.set("car", craft)
	host.set("sim", sim)
	if fx == null or not is_instance_valid(fx):
		fx = Fx.new()
		level.add_child(fx)
		fx.call("build", bool(main.get("_mobile")))
	if snd == null or not is_instance_valid(snd):
		snd = Snd.new()
		level.add_child(snd)
	snd.call("engine", T.of(id)["eng"])
	_pk = float(T.of(id)["pk"])


func _on_wrapped(off: Vector3) -> void:
	if sim == null:
		return
	sim.call("shift", off)
	if fx != null and is_instance_valid(fx):
		fx.call("shift", off)
	if cam != null:
		cam.call("shift", off)


## 飞着换一架：原地变，速度留着（换成战机、速度不够就补到起码的速度）
func swap(air_id: String) -> void:
	if not flying or air_id == id:
		return
	id = air_id
	skin = 0
	var v: Vector3 = sim.get("vel")
	var p: Vector3 = sim.get("pos")
	var y: float = sim.get("yaw")
	var fuel: float = sim.get("fuel")
	var b0 := float(sim.get("_bottom"))
	var s := _new_sim(air_id)
	var t: Dictionary = T.of(air_id)
	var g: bool = sim.get("grounded")
	if not g and (str(t["cls"]) == "jet"):
		var fwd := Vector3(sin(y), 0.0, cos(y))
		var hv := Vector3(v.x, 0.0, v.z)
		v = fwd * maxf(hv.dot(fwd), float(t["vmin"]) * 1.1) + Vector3(0.0, v.y, 0.0)
	sim = s
	sim.call("place", p + Vector3(0.0, b0 - float(s.get("_bottom")), 0.0), y, v.limit_length(float(t["top"])))
	sim.set("fuel", fuel)
	_build()
	_form = 0.0
	Sfx.play("ui_equip", -6.0)
	hud.call("card", _card())


func paint() -> void:
	if not flying:
		return
	skin = (skin + 1) % (Air.of(id)["skins"] as Array).size()
	craft.call("set_skin", skin)
	_form = 0.0
	Sfx.play("ui_equip", -8.0)


func respawn() -> void:
	if sim == null:
		return
	var sp: Vector3 = sim.get("safe_pos")
	sim.call("place", sp + Vector3(0.0, 3.0, 0.0), float(sim.get("safe_yaw")), Vector3.ZERO)
	var t: Dictionary = sim.get("t")
	if str(t["cls"]) == "jet":
		sim.call("place", sp + Vector3(0.0, 3.0, 0.0), float(sim.get("safe_yaw")), Vector3(sin(float(sim.get("safe_yaw"))), 0.0, cos(float(sim.get("safe_yaw")))) * float(t["vmin"]) * 1.2)
	_form = 0.0
	if cam != null:
		cam.call("jump", float(sim.get("yaw")), (sim.call("center") as Vector3).y)
	Sfx.play("ui_equip", -8.0)


## 下机：低 = 停在这里；高 = 人跳下去，机身化光收起
func leave(quiet := false) -> void:
	if not flying:
		return
	flying = false
	host.set("driving", false)
	var v: Vector3 = sim.get("vel")
	var gc: float = sim.get("gc")
	var high := gc > HIGH and not bool(sim.get("grounded"))
	var pxf: Transform3D = craft.call("pilot_xf")
	var out := pxf.origin
	var yaw: float = sim.get("yaw")
	if not high:
		var p: Vector3 = sim.get("pos")
		var box: Vector3 = Air.of(id)["box"]
		var lft := Vector3(cos(yaw), 0.0, -sin(yaw))
		out = p + Vector3(0.0, float(sim.get("_bottom")), 0.0)
		if str(T.of(id)["pose"]) != "hang":
			for sd: float in [1.0, -1.0]:
				var q := p + lft * sd * (box.x + 0.8)
				var gy := float(level.call("floor_at", q.x, q.z, p.y + 1.0))
				if absf(gy - p.y) < 1.2 and not (level.has_method("solid_at") and bool(level.call("solid_at", Vector3(q.x, gy + 1.0, q.z)))):
					out = Vector3(q.x, gy, q.z)
					break
	for k: String in ["in_gas", "in_brake", "in_steer", "in_climb", "in_side"]:
		sim.set(k, 0.0)
	sim.set("in_nitro", false)
	cam.call("stop")
	cam = null
	hud.call("close")
	host.call("_combat_hud", true)
	pad.call("stop")
	player.visual.transform = Transform3D(Basis(Vector3.UP, yaw + PI), Vector3.ZERO)
	player.visual.visible = not player.dead
	player.hero.process_mode = Node.PROCESS_MODE_INHERIT
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.call("_set_dun", false)
	player.global_position = out + Vector3(0.0, 0.05, 0.0)
	player.face_now(yaw + PI)
	player.velocity = Vector3(v.x * 0.6, maxf(v.y, 0.0) * 0.5 + (2.0 if high else 0.0), v.z * 0.6)
	host.call("_sync_level", player.global_position)
	player.set_meta("veh_bits", 0)
	if high:
		_fade = 0.0      # 化光收起（tick 里放完删掉）
	if not quiet:
		snd.call("play", "fly_brake", -12.0, 1.2)


func _lost() -> void:
	level = null
	sim = null
	craft = null
	fx = null
	snd = null
	host.set("car", null)
	host.set("sim", null)
	if flying:
		flying = false
		host.set("driving", false)
		if cam != null:
			cam.call("stop")
			cam = null
		hud.call("close")
		host.call("_combat_hud", true)
		player.hero.process_mode = Node.PROCESS_MODE_INHERIT
		player.visual.transform = Transform3D.IDENTITY
		player.visual.visible = true
		player.set_meta("veh_bits", 0)


# ====================================================================
# 输入（vh_ctl._input 飞的时候转过来）
# ====================================================================

func on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:      # 鼠标键不当载具操作（vh_ctl._input 已经先拦了，这里再保一道：左键绑着「万剑齐发」= 侧闪）
		return
	if e is InputEventJoypadButton and (e as InputEventJoypadButton).pressed:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_Y:
				leave()
			JOY_BUTTON_DPAD_UP:
				var nx := _next_air()
				if nx != id:
					swap(nx)
			JOY_BUTTON_BACK:
				respawn()
			JOY_BUTTON_X:
				_dodge(1)
			JOY_BUTTON_B:
				_dodge(-1)
			_:
				return
	elif e.is_action_pressed("vehicle") or e.is_action_pressed("fly"):
		leave()
	elif e.is_action_pressed("reset"):
		respawn()
	elif e.is_action_pressed("summon"):
		_q_t = 0.0001
		_dodge(1)
	elif e.is_action_pressed("burst") or e.is_action_pressed("air_shot"):
		_e_t = 0.0001
		_dodge(-1)
	elif e.is_action_pressed("va_dodge"):
		var st: float = sim.get("in_steer")
		var d := 1 if st > 0.2 else (-1 if st < -0.2 else _dodge_alt)
		_dodge_alt = -_dodge_alt
		_dodge(d)
	else:
		for a: String in ["attack", "guard", "skill_next", "gather", "fruit", "fajue", "toggle_auto", "ult", "weapon_next", "weapon_1", "weapon_2", "weapon_3", "realm_prev", "realm_next"]:
			if e.is_action(a):
				get_viewport().set_input_as_handled()
				return
		return
	get_viewport().set_input_as_handled()


func _dodge(d: int) -> void:
	if sim != null:
		sim.set("in_dodge", d)


func _next_air() -> String:
	var n := Air.ORDER.size()
	var i := Air.ORDER.find(id)
	for k in range(1, n + 1):
		var nx: String = Air.ORDER[posmod(i + k, n)]
		if Own.owned(nx):
			return nx
	return id


func _read_input(dt: float) -> void:
	var t: Dictionary = sim.get("t")
	var up := Input.get_action_strength("move_forward")
	var dn := Input.get_action_strength("move_back")
	_st_k = _ramp(_st_k, Input.get_action_strength("move_left") - Input.get_action_strength("move_right"), dt, 7.5)
	_cl_k = _ramp(_cl_k, (1.0 if Input.is_action_pressed("jump") else 0.0) - (1.0 if Input.is_action_pressed("va_down") else 0.0), dt, 6.0)
	var st := _st_k
	var cl := _cl_k
	var nos := Input.is_action_pressed("sprint")
	# Q / E：按下 = 侧闪；能悬停的机型按住不放 = 横移
	var ql := Input.is_action_pressed("summon")
	var er := Input.is_action_pressed("burst") or Input.is_action_pressed("air_shot")
	_q_t = _q_t + dt if ql and _q_t > 0.0 else 0.0
	_e_t = _e_t + dt if er and _e_t > 0.0 else 0.0
	var side := (1.0 if _q_t > 0.22 else 0.0) - (1.0 if _e_t > 0.22 else 0.0)
	var tc: Variant = main.get("touch")
	if tc != null and is_instance_valid(tc) and bool(main.get("_touch")):
		# 触屏：不用一直推油门 —— 没按「刹」就自己往前；摇杆左右转向、上下爬升（往上推 = 升）
		var stick: Vector2 = tc.get("_stick_vec") if bool(tc.get("_stick_on")) else Vector2.ZERO
		var brk := false
		for i: int in (tc.get("_down") as Dictionary):
			brk = brk or str(((tc.get("BUTTONS") as Array)[i] as Dictionary)["id"]) == "guard"
		if bool(tc.get("_stick_on")) or brk or up > 0.0:
			dn = 1.0 if brk else dn
			up = 0.0 if brk else maxf(up, 0.85)
		st = Pad.shape(clampf(-stick.x * 1.15, -1.0, 1.0), 0.10, 1.25) if absf(stick.x) > 0.0 else st
		if absf(stick.y) > 0.0:
			cl = Pad.shape(clampf(-stick.y * 1.15, -1.0, 1.0), 0.14, 1.3)
	var jp: Array = pad.call("read", float(t["expo"]))      # [油门, 刹车, 方向, A, X/B, 右摇杆 x, 右摇杆 y]
	var jy := Pad.shape(-Input.get_joy_axis(0, JOY_AXIS_LEFT_Y), Pad.DEAD, 1.3)
	sim.set("in_gas", maxf(up, float(jp[0])))
	sim.set("in_brake", maxf(dn, float(jp[1])))
	sim.set("in_steer", st if absf(st) > absf(float(jp[2])) else float(jp[2]))
	sim.set("in_climb", cl if absf(cl) > absf(jy) else jy)
	# 看哪飞哪：镜头的上下角 = 目标爬升角（升降键 / 摇杆一按就以它为准，松开又回到按镜头飞）
	if cam != null:
		sim.set("aim_on", bool(cam.get("aim_on")))
		sim.set("in_aim", float(cam.call("aim_cmd")))
	sim.set("in_side", side)
	sim.set("in_nitro", nos or bool(jp[3]) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER))
	rig.yaw -= float(jp[5]) * 2.4 * dt
	rig.pitch = clampf(rig.pitch - float(jp[6]) * 1.6 * dt, CameraRig.PITCH_MIN, CameraRig.PITCH_MAX)


## 数字键渐变：往同方向加 rate/秒，松手 1.4 倍速回零，反打 2 倍速穿过零
static func _ramp(x: float, to: float, dt: float, rate: float) -> float:
	var r := rate
	if absf(to) < 0.01:
		r = rate * 1.4
	elif x * to < 0.0:
		r = rate * 2.0
	return move_toward(x, to, r * dt)


# 触屏
func touch_text(b: String) -> String:
	return str({"attack": "滚", "guard": "刹", "dash": "推", "move": "下"}.get(b, ""))


func touch_act(b: String) -> String:
	return str({"attack": "va_dodge", "guard": "move_back", "dash": "sprint", "move": "vehicle"}.get(b, ""))


func touch_ring(b: String) -> Array:
	if sim == null:
		return []
	if b == "dash":
		return [float(sim.get("fuel")), Color("ff4d5e") if bool(sim.get("lock")) else Color("38c6ff")]
	if b == "attack":
		var cd := float((T.of(id)["dodge"] as Array)[2])
		return [1.0 - clampf(float(sim.get("dodge_cd")) / maxf(cd, 0.01), 0.0, 1.0), Color("ffc933")]
	return []


# ====================================================================
# 每帧（vh_ctl._tick 是飞行器时转过来）
# ====================================================================

func tick(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick(dt)
	cost_us = float(Time.get_ticks_usec() - t0)
	host.set("cost_us", cost_us)


func _tick(dt: float) -> void:
	# 手机冻结 / 别的界面把它收起来了：仪表跟着车的仪表一起藏
	var vh: Variant = host.get("hud")
	hud.visible = hud.visible and not (vh is Node and (vh as Node).has_meta("cine_hide_n"))
	if level != null and not is_instance_valid(level):
		_lost()
	if sim == null or craft == null or not is_instance_valid(craft):
		return
	if flying:
		if not bool(host.call("_level_ok")) or player.dead or player.is_downed() or player.process_mode != Node.PROCESS_MODE_DISABLED:
			leave(true)
		elif player.melee.hp < _hp - player.melee.hp * 0.04 - 0.5:
			leave()      # 挨了一下重的：被打下来
			_hp = player.melee.hp
	if flying:
		if not bool(host.get("auto_input")):
			_read_input(dt)
		player.mp = minf(player.mp + player.mp_max() * 0.10 * dt, player.mp_max())
	elif _fade < 0.0:
		# 没人开：能悬停的慢慢落到地上，机翼的滑下去
		sim.set("in_climb", -0.6 if not bool(sim.get("grounded")) else 0.0)
		sim.set("in_gas", 0.0)
		sim.set("in_brake", 1.0 if str((sim.get("t") as Dictionary)["cls"]) != "jet" else 0.0)
	var v: float = sim.call("speed")
	if flying or v > 0.2 or not bool(sim.get("grounded")):
		sim.call("step", dt)
		_idle_t = 0.0
	else:
		_idle_t += dt
	_events()
	_lost_check(dt)
	_pose(dt)
	_light(dt)
	if flying:
		_sync_player(dt)
		cam.call("tick", dt, sim)
	elif _fade >= 0.0:
		_fade += dt / 0.7
		craft.call("put", &"appear", 1.0 - clampf(_fade, 0.0, 1.0))
		if _fade >= 1.0:
			_drop_craft()
			sim = null
			host.set("sim", null)
			_fade = -1.0
			if snd != null:
				snd.call("silence")
			if fx != null:
				fx.call("idle", dt)
			return
	elif player.global_position.distance_to(craft.global_position) > 170.0 and _idle_t > 4.0:
		_drop_craft()
		sim = null
		host.set("sim", null)
		snd.call("silence")
		return
	if flying:
		fx.call("tick", dt, craft, sim, true)
	else:
		fx.call("idle", dt)
	var near := 1.0 if flying else clampf(1.0 - player.global_position.distance_to(craft.global_position) / 40.0, 0.0, 1.0)
	snd.call("tick", dt, sim, flying or (_fade < 0.0 and near > 0.0 and not bool(sim.get("grounded"))), near)


## 掉出地图 / 卡在楼里：放回安全处
func _lost_check(dt: float) -> void:
	var p: Vector3 = sim.get("pos")
	var lost := not p.is_finite() or p.y < (sim.get("safe_pos") as Vector3).y - 120.0
	_lost_t = _lost_t + dt if lost else 0.0
	if _lost_t > 0.3 and flying:
		_lost_t = 0.0
		respawn()


func _events() -> void:
	var ev: Array = sim.get("events")
	if ev.is_empty():
		return
	sim.set("events", [])
	var t: Dictionary = sim.get("t")
	var cls := str(t["cls"])
	var xf: Transform3D = craft.global_transform
	var vel: Vector3 = sim.get("vel")
	var gcol: Color = t["glow"]
	var p: Vector3 = sim.get("pos")
	var gy := p.y + float(sim.get("_bottom")) - float(sim.get("gc"))
	for e: Array in ev:
		if flying:
			snd.call("event", e, cls)
		match str(e[0]):
			"boost":
				if flying:
					rig.fov_punch(5.0 if cls != "rotor" else 3.0)
					rig.add_trauma(0.16 if cls == "jet" else 0.10)
					rig.kick_rush(0.55)
					pad.call("rumble", 0.4, 0.6, 0.25)
				fx.call("ring", Transform3D(xf.basis, xf.origin - xf.basis.z * 1.2), 2.6 if cls == "jet" else 1.8, gcol, vel * 0.6)
			"empty":
				hud.call("deny")
			"dodge":
				if flying:
					rig.add_trauma(0.06)
					pad.call("rumble", 0.25, 0.1, 0.12)
				for i in 6:
					fx.call("emit", 2, xf.origin + vel * 0.02 * float(i) - xf.basis.x * float(e[1]) * 0.4 * float(i), vel * 0.3, 0.28, 0.5, 0.9, Color(gcol, 0.35))
			"takeoff", "liftoff":
				fx.call("dust_ring", Vector3(p.x, gy, p.z), 1.0)
				if flying:
					rig.add_trauma(0.10)
			"land":
				var imp := float(e[1])
				if imp > 2.0:
					if bool(e[2]):
						fx.call("splash", Vector3(p.x, gy, p.z), vel, clampf(imp / 10.0, 0.4, 1.4))
					else:
						fx.call("dust_ring", Vector3(p.x, gy, p.z), clampf(imp / 10.0, 0.3, 1.5))
					if flying:
						rig.add_trauma(clampf(imp * 0.03, 0.04, 0.5))
			"crash":
				var q: Vector3 = e[1]
				var n: Vector3 = e[2]
				var hit := float(e[3])
				fx.call("sparks", q, vel.normalized() * 0.3 + n * 0.7, clampi(int(hit * 0.9), 4, 22), 5.0 + hit * 0.3, Color(1.0, 0.64, 0.2), gy)
				if hit > 12.0:
					fx.call("chips", q, n, 10, 7.0, [Color(0.3, 0.32, 0.38), Color(0.9, 0.92, 0.96)], gy)
				if flying:
					rig.add_trauma(clampf(hit * 0.03, 0.12, 0.75))
					rig.fov_punch(-3.0)
					pad.call("rumble", clampf(hit * 0.04, 0.2, 1.0), clampf(hit * 0.06, 0.3, 1.0), 0.25)
			"scrape":
				fx.call("sparks", e[1], vel.normalized() + (e[2] as Vector3) * 0.4, 5, 4.0 + float(e[3]) * 0.3, Color(1.0, 0.7, 0.3), gy)
				if flying:
					rig.add_trauma(0.07)
			"stall":
				if flying:
					rig.add_trauma(0.12)
			"sonic":
				fx.call("ring", Transform3D(xf.basis, xf.origin - xf.basis.z * 2.0), 6.0, Color(0.9, 0.95, 1.0), vel * 0.3)
				if flying:
					rig.fov_punch(7.0)
					rig.add_trauma(0.2)
					rig.kick_rush(0.8)


## 机身姿态：模拟给的朝向 + 机头俯仰（看速度方向）+ 侧倾 + 侧闪滚转；桨、吊着的人
func _pose(dt: float) -> void:
	var t: Dictionary = sim.get("t")
	# 气流颠簸（分量感，只是画面）：越快、推进、过载越大，机身在气流里抖得越明显；几个不成倍数的频率叠起来，不像机械震动
	_bt += dt
	var vk := float(sim.call("speed")) / maxf(float(t["top"]), 1.0)
	var gl := clampf(absf(float(sim.get("acc_l"))) / 45.0, 0.0, 1.0) * float(sim.get("wing"))
	var amp := 0.003 + 0.014 * vk * vk + 0.018 * float(sim.get("boost_k")) + 0.02 * gl + (0.03 if bool(sim.get("stall")) else 0.0)
	if bool(sim.get("grounded")):
		amp = 0.0
	var np := sin(_bt * 11.3) * 0.6 + sin(_bt * 17.9 + 1.7) * 0.3 + sin(_bt * 29.1 + 0.4) * 0.1
	var nr := sin(_bt * 9.7 + 2.1) * 0.6 + sin(_bt * 21.3 + 0.9) * 0.3 + sin(_bt * 33.7 + 2.6) * 0.1
	var bb: Basis = (sim.call("draw_basis") as Basis) * Basis.from_euler(Vector3(np * amp, 0.0, nr * amp * 1.4))
	craft.global_transform = Transform3D(bb, sim.call("draw_pos") as Vector3)      # 画面插值过的
	var hover := 1.0 - float(sim.get("wing"))
	var on := flying or not bool(sim.get("grounded"))
	var k := float(sim.get("e")) if str(t["cls"]) != "rotor" else (0.35 + 0.65 * maxf(float(sim.get("e")), absf(float(sim.get("in_climb")))))
	if not on:
		k = 0.12 if str(t["cls"]) == "rotor" else 0.0
	craft.call("pose", dt, float(sim.call("speed")), float(sim.get("acc_f")), float(sim.get("acc_l")), k, hover)
	craft.call("put", &"boost", float(sim.get("boost_k")) * 0.6)
	var gc: Color = t["glow"]
	craft.call("put", &"boost_col", Vector3(gc.r, gc.g, gc.b))
	if _form < 1.0 and _fade < 0.0:
		_form = minf(_form + dt / 0.5, 1.0)
		craft.call("put", &"appear", _form)


## 被楼挡住太阳就整机变暗（同 vh_ctl._light，每秒问 8 次）
func _light(dt: float) -> void:
	_shade_t -= dt
	if _shade_t <= 0.0:
		_shade_t = 0.125
		var sun: Variant = level.get("sun")
		_shade_to = 0.0
		if sun is DirectionalLight3D and level.has_method("solid_at"):
			var o := craft.global_position + Vector3(0, 1.0, 0)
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
	craft.call("put", &"shade", _shade)
	var lf: Variant = level.get("life")
	var n := float((lf as Object).get("night")) if lf != null and is_instance_valid(lf) else (1.0 if str(main.get("_level_id")) == "tokyo_tower" else 0.0)
	fx.set("amb", lerpf(1.0, 0.45, n))


## 主角跟着飞行器：位置、联机要发的速度 / 朝向、姿势
func _sync_player(dt: float) -> void:
	var t: Dictionary = sim.get("t")
	var pxf: Transform3D = craft.call("pilot_xf")
	var v: Vector3 = sim.get("vel")
	player.global_position = sim.call("draw_pos")      # 机身原点（画面插值过的；联机木偶按它摆机身）
	player.velocity = v
	host.call("_sync_level", player.global_position)
	player.ground_ref = (sim.get("pos") as Vector3).y
	var sp: float = sim.call("speed")
	player.call("_set_dun", sp > (10.0 if player.dun_active else 14.0))
	_hp = maxf(player.melee.hp, 0.0)
	var ai := maxi(Air.ORDER.find(id), 0)
	var bits := BIT | AIR_BIT | ((ai & 3) << 20) | ((skin & 3) << 22)
	if float(sim.get("boost_k")) > 0.2:
		bits |= 1 << 25
	player.set_meta("veh_bits", bits)
	var kind := str(t["pose"])
	if kind == "none":      # 战机：人在座舱盖里
		player.visual.visible = false
		return
	player.visual.visible = _form > 0.35
	player.visual.global_transform = pxf
	Craft.pose_hero(player.hero, dt, kind, sp / maxf(float(t["top"]), 1.0), float(sim.get("in_steer")), float(sim.get("in_climb")), float(sim.get("acc_f")))
