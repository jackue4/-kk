extends Node
## PH-01 手机系统 · 总控（main.gd 开机挂一个，大厅和大世界都有；负责人 2026-12-17）。
## 入口：屏幕右上角一颗手机钮（电脑 / 手机都有），电脑另有 Esc 唤起 / 收起。
## 管：开关手机（ph_phone.gd）、进出车库（ph_garage.gd，转场 ph_wipe.gd）、「使用」后在主角身边放车（vh_ctl.gd 的 park）、
##     右上角那张当前车的性能卡、走到自己的车旁边时的「F 上车」（电脑按 F 上车；触屏照旧点「车」）、画质（scripts/quality.gd）。
## 车库开着：单人局暂停世界（同法诀页）；联机时世界照走，但主角停住（process_mode 关掉，同开车时的做法），开着车的话油门方向清零。
## 看车库时主视口不画 3D（disable_3d），只画车库自己那个小世界。
## 故意不写 class_name。

const S := preload("res://scripts/phone/ph_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Phone := preload("res://scripts/phone/ph_phone.gd")
const Wipe := preload("res://scripts/phone/ph_wipe.gd")
const Blur := preload("res://scripts/phone/ph_blur.gd")
const Quality := preload("res://scripts/quality.gd")
const Realm := preload("res://scripts/realm.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Own := preload("res://scripts/vehicle/vh_own.gd")
const GARAGE := "res://scripts/phone/ph_garage.gd"
const CARS := "res://scripts/phone/ph_cars.gd"

var main: Node
var touch := false
var phone: Control = null
var garage: CanvasLayer = null
var _top: CanvasLayer            # 右上角入口钮 + 性能卡 + 「F 上车」
var _c: Control
var _phone_layer: CanvasLayer
var _blur: ColorRect              # 手机开着时背景虚化（ph_blur.gd），垫在手机底下
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _was_paused := false
var _was_pmode := Node.PROCESS_MODE_INHERIT
var _hidden: Array = []
var _busy := false               # 转场中
var _btn := Rect2()
var _btn_hv := false
var _btn_pr := false
var _btn_t := 0.0                # 按下去的回弹
var _card_id := ""
var _card_t := 0.0               # 卡片出现了多久（< 0 = 没有）
var _card_k := 0.0               # 展开度
var _card_fold := 0.0            # 收成一行的程度
var _hint_k := 0.0               # 「F 上车」
var _hint_p := Vector2.ZERO
var _pin_t := 0.0                # 召出来的车离得远（在天上召的）：车头上方标「座驾 · 多少米」，走近或过一会儿就收
var _pin_k := 0.0
var _pin_p := Vector2.ZERO
var _pin_d := 0.0
var _redraw_t := 0.0
var _seen_car := false           # 点过载具就不再亮红点（只是本次开机）
var _drove := false
var _cars_s: GDScript = null
var _msg := ""
var _msg_t := 0.0
var _wipe: CanvasLayer = null    # 进车库的转场（圆孔开始张开 → 车库界面进场）
var _snap: SubViewport = null    # 手机「我的座驾」卡片上那张车图（只渲一次，换车 / 换涂装再渲）
var _snap_key := ""


func _ready() -> void:
	name = "Phone"
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch = bool(main.get("_touch"))
	_top = CanvasLayer.new()
	_top.layer = 12
	add_child(_top)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw_top)
	_top.add_child(_c)
	# 入口钮单独一个能点的小控件（其余地方不挡点击）
	var b := Control.new()
	b.name = "PhoneBtn"
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.gui_input.connect(_btn_input)
	b.mouse_entered.connect(func() -> void:
		_btn_hv = true
		_c.queue_redraw())
	b.mouse_exited.connect(func() -> void:
		_btn_hv = false
		_btn_pr = false
		_c.queue_redraw())
	b.add_to_group("touch_ui")
	_top.add_child(b)
	_phone_layer = CanvasLayer.new()
	_phone_layer.layer = 62
	_phone_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_phone_layer)
	_blur = Blur.new()
	_phone_layer.add_child(_blur)


func _cars() -> GDScript:
	if _cars_s == null:
		_cars_s = load(CARS) as GDScript
	return _cars_s


func _veh() -> Node:
	var v: Variant = main.get("_veh")
	return v as Node if is_instance_valid(v) else null


# ====================================================================
# 能不能开
# ====================================================================

func _can_open() -> bool:
	if _busy or garage != null or get_tree().paused:
		return false
	if bool(main.get("_switching")) or bool(main.get("_dying")):
		return false
	var en: Variant = main.get("_debug_entry")
	if is_instance_valid(en) and (en as Node).has_method("panel_open") and bool((en as Node).call("panel_open")):
		return false
	var lu: Variant = main.get("level_ui")
	if is_instance_valid(lu) and (lu as Node).has_method("is_open") and bool((lu as Node).call("is_open")):
		return false
	var p: Variant = main.get("player")
	if is_instance_valid(p) and bool((p as Node).get("dead")):
		return false
	return true


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and (e as InputEventKey).pressed and not (e as InputEventKey).echo and (e as InputEventKey).physical_keycode == KEY_ESCAPE:
		if phone != null:
			close_phone()
			get_viewport().set_input_as_handled()
		elif _can_open():
			open_phone()
			get_viewport().set_input_as_handled()
		return
	# 走到自己停着的车旁边：F = 上车（不起飞）
	if e.is_action_pressed("fly") and _hint_k > 0.5 and phone == null and garage == null:
		var v := _veh()
		if v != null and not bool(v.get("driving")) and str(v.call("block")) == "":
			if bool(v.call("enter")):
				get_viewport().set_input_as_handled()


func _btn_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		if mb.pressed:
			_btn_pr = true
		elif _btn_pr:
			_btn_pr = false
			_btn_t = 0.25
			if phone != null:
				close_phone()
			elif _can_open():
				open_phone()
			else:
				Sfx.play("ui_deny", -10.0)
		_c.queue_redraw()
		(_top.get_node("PhoneBtn") as Control).accept_event()


# ====================================================================
# 手机
# ====================================================================

func open_phone() -> void:
	if phone != null:
		return
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	phone = Phone.new()
	phone.set("ctl", self)
	phone.set("touch", touch)
	_phone_layer.add_child(phone)
	# 只认自己：上一台还在播收起动画时又开了一台，旧的收完不能把新的这台当成「没开」（不然 Esc 永远在开新手机）
	var me: Control = phone
	me.closed.connect(func() -> void:
		if phone == me:
			phone = null)


func close_phone(keep_mouse := false) -> void:
	if phone == null:
		return
	phone.call("close")
	phone = null      # 收起动画自己走完再删；这边当它已经没了（可以立刻再开一台）
	if not keep_mouse:
		Input.mouse_mode = _was_mouse


## 手机首页要的数据
func info() -> Dictionary:
	var p: Variant = main.get("player")
	var idx := int((p as Node).get("realm_idx")) if is_instance_valid(p) else 0
	var lv := 1
	var xp := 0.0
	var rd: Variant = null
	var hud: Variant = main.get("hud")
	var plate: Variant = (hud as Node).get("plate") if is_instance_valid(hud) else null
	if is_instance_valid(plate):
		rd = (plate as Node).get("raid")
	if is_instance_valid(rd):
		lv = int((rd as Node).get("lv"))
		xp = float((rd as Node).get("xp"))
	else:
		var c := Profile.cult(idx)
		lv = int(c[0])
		xp = float(c[1])
	var av: Variant = null
	if is_instance_valid(plate):
		var vp: Variant = (plate as Node).get("_vp")
		if vp is SubViewport:
			av = (vp as SubViewport).get_texture()
	var C := _cars()
	var cid := str(C.call("current"))
	var opts: Array = []
	for id: String in [Quality.AUTO] + Array(Quality.ORDER):
		if id == "ultra" and not Quality.ultra_visible(main):
			continue
		opts.append([id, str(Quality.NAMES[id]).replace("（PC）", "")])
	var cur := Quality.current()
	return {"name": player_name(), "realm": str((Realm.LIST[clampi(idx, 0, Realm.count() - 1)] as Dictionary)["name"]),
		"realm_col": VK.realm_col(idx), "lv": lv, "xp": xp, "need": Prog.xp_need(lv), "avatar": av,
		"car": C.call("of", cid), "q_label": Quality.label(), "q_cur": cur, "q_opts": opts, "car_dot": not _seen_car,
		"own_n": int(C.call("owned_count")), "car_n": (C.call("ids") as Array).size()}


## 手机「我的座驾」卡片上的车图：当前座驾 + 当前涂装，单独一个小视口渲一次（第一次要时才建，手机进场动画放完以后才来要）
func car_tex() -> Texture2D:
	var C := _cars()
	var cid := str(C.call("current"))
	var sk := int(C.call("skin_of", cid))
	var key := "%s/%d" % [cid, sk]
	if _snap != null and key == _snap_key:
		return _snap.get_texture()
	if _snap != null:
		_snap.queue_free()
	_snap_key = key
	_snap = SubViewport.new()
	_snap.size = Vector2i(400, 240)
	_snap.own_world_3d = true
	_snap.transparent_bg = true
	_snap.msaa_3d = Viewport.MSAA_DISABLED if touch else Viewport.MSAA_4X
	_snap.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_snap)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.82)
	env.ambient_light_energy = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	_snap.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(0.45, -0.8, -0.4).normalized(), Vector3.UP)
	sun.light_energy = 1.1
	_snap.add_child(sun)
	var car: Node3D = (load("res://scripts/vehicle/vh_car.gd") as GDScript).new()
	car.call("build", cid, sk, false)
	car.call("pose", 0.0)
	car.rotation.y = -0.55
	_snap.add_child(car)
	var b: Vector3 = (C.call("of", cid) as Dictionary)["box"]
	var cam := Camera3D.new()
	cam.fov = 28.0
	var d := b.y * 2.7 + 1.35
	var eye := Vector3(-0.2, 0.3, 1.0).normalized() * d
	var look := Vector3(0.0, b.z * 0.42, 0.0)
	cam.transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	_snap.add_child(cam)
	cam.current = true
	return _snap.get_texture()


## 买车：成功返回 ""，失败返回原因。扣灵石 + 记拥有只在 vh_own.buy()（过渡期本机，负责人 2026-12-17 已确认；服务端接管时只换那一处）
func buy_car(id: String) -> String:
	return Own.buy(id)


func player_name() -> String:
	var n: Variant = main.get("net")
	var s := str((n as Node).get("my_name")) if is_instance_valid(n) else ""
	return s if s != "" else "道友"


func set_quality(id: String) -> bool:
	if not Quality.select_preset(main, id):
		return false
	var lv: Variant = main.get("level")
	if not is_instance_valid(lv):
		lv = main.get("hub")
	Quality.apply_selection(main, lv as Node if is_instance_valid(lv) else null)
	return true


# ====================================================================
# 车库
# ====================================================================

func open_garage() -> void:
	if _busy or garage != null:
		return
	_busy = true
	_seen_car = true
	var gs := load(GARAGE) as GDScript
	garage = gs.new()
	garage.set("ctl", self)
	garage.set("mobile", bool(main.get("_mobile")))
	garage.set("touch", touch)
	garage.visible = false
	add_child(garage)
	var w: CanvasLayer = Wipe.new()
	w.set("mode", "intro")
	w.set("on_covered", func() -> void:
		close_phone(true)
		_freeze(true)
		garage.visible = true
		get_tree().root.disable_3d = true)
	w.set("is_ready", func() -> bool:
		return bool(garage.call("build_step")))
	w.set("on_done", func() -> void:
		_busy = false)
	add_child(w)
	_wipe = w


## 车库「返回」/ ×：盖上 → 收车库 → 揭开回世界（to_phone = 回到手机首页）
func close_garage(to_phone: bool) -> void:
	var done := func() -> void:
		if to_phone and _can_open():
			open_phone()
	_leave_garage(func() -> void: pass, done)


## 车库「使用」：盖上 → 收车库、在身边放车 → 揭开，右上角出性能卡
func use_car(id: String, sk: int) -> void:
	var cover := func() -> void:
		var v := _veh()
		var why := "进大世界后才能召车"
		if v != null and bool(v.call("_level_ok")):
			why = str(v.call("park", id, sk))
		if why == "":
			_card_id = id
			_card_t = 0.0
			_drove = false
			_pin_t = 14.0
		else:
			_toast(why)
	_leave_garage(cover, func() -> void: pass)


func _leave_garage(at_cover: Callable, at_done: Callable) -> void:
	if garage == null:
		return
	_busy = true
	var w: CanvasLayer = Wipe.new()
	w.set("mode", "swipe")
	w.set("on_covered", func() -> void:
		get_tree().root.disable_3d = false
		if garage != null:
			garage.queue_free()
			garage = null
		_freeze(false)
		Input.mouse_mode = _was_mouse
		at_cover.call())
	w.set("on_done", func() -> void:
		_busy = false
		at_done.call())
	add_child(w)


## 车库开着：藏局内界面、停住世界（单人）或主角（联机）
func _freeze(on: bool) -> void:
	var p: Variant = main.get("player")
	var v := _veh()
	if on:
		for key: String in ["hud", "touch"]:
			var n: Variant = main.get(key)
			if n is Node and is_instance_valid(n) and AwakenCine.hide_node(n as Node):
				_hidden.append(n)
		var rh := _raid_hud()
		if rh != null and AwakenCine.hide_node(rh):
			_hidden.append(rh)
		if v != null and v.get("hud") != null and AwakenCine.hide_node(v.get("hud") as Node):
			_hidden.append(v.get("hud"))
		_top.visible = false
		var net: Variant = main.get("net")
		var online := is_instance_valid(net) and bool((net as Node).get("active"))
		_was_paused = get_tree().paused
		if not online:
			get_tree().paused = true
		if is_instance_valid(p):
			_was_pmode = (p as Node).process_mode
			(p as Node).process_mode = Node.PROCESS_MODE_DISABLED
		if v != null and bool(v.get("driving")):
			v.set("auto_input", true)
			var sim: Variant = v.get("sim")
			if sim != null:
				(sim as Object).set("in_gas", 0.0)
				(sim as Object).set("in_steer", 0.0)
				(sim as Object).set("in_brake", 1.0)
				(sim as Object).set("in_nitro", false)
	else:
		for n: Variant in _hidden:
			if is_instance_valid(n):
				AwakenCine.show_node(n as Node)
		_hidden.clear()
		_top.visible = true
		get_tree().paused = _was_paused
		if is_instance_valid(p):
			(p as Node).process_mode = _was_pmode
		if v != null:
			v.set("auto_input", false)


func _raid_hud() -> Node:
	var lv: Variant = main.get("level")
	if not is_instance_valid(lv):
		return null
	var rd: Variant = (lv as Node).get("raid")
	if not is_instance_valid(rd):
		return null
	var h: Variant = (rd as Node).get("hud")
	return h as Node if is_instance_valid(h) else null


## 提示一句（大厅里没有大世界的提示条，自己画在屏幕上方）
func _toast(s: String) -> void:
	_msg = s
	_msg_t = 2.4
	Sfx.play("ui_deny", -8.0)


# ====================================================================
# 右上角：入口钮、性能卡、「F 上车」
# ====================================================================

func _process(dt: float) -> void:
	_blur.set("target", 1.0 if phone != null else 0.0)
	_blur.set("keep_off", garage != null or _busy)
	if _wipe != null:
		if not is_instance_valid(_wipe) or float(_wipe.get("_iris_t")) >= 0.0:
			_wipe = null
			if garage != null:
				garage.call("reveal")
	var vs := _c.size
	var bs := 64.0 if touch else 54.0
	_btn = Rect2(Vector2(vs.x - bs - (20.0 if touch else 22.0), 16.0), Vector2(bs, bs))
	var b := _top.get_node("PhoneBtn") as Control
	b.position = _btn.position
	b.size = _btn.size
	b.visible = _top.visible and garage == null
	_btn_t = maxf(_btn_t - dt, 0.0)
	_msg_t = maxf(_msg_t - dt, 0.0)
	var anim := _btn_t > 0.0 or _msg_t > 0.0
	# 性能卡：放车后展开 8 秒、然后收成一行；坐上这辆车时再展开几秒；车没了就收掉
	var v := _veh()
	var ride := _ride(v)
	var has_car := ride != null
	if _card_id != "" and has_car:
		_card_t += dt
		var drv := _riding(v)
		if drv and not _drove:
			_card_t = minf(_card_t, 2.0)
		_drove = drv
		_card_k = move_toward(_card_k, 1.0, dt * 3.0)
		_card_fold = move_toward(_card_fold, 1.0 if _card_t > 8.0 else 0.0, dt * 3.0)
		anim = anim or _card_k < 1.0 or (_card_fold > 0.0 and _card_fold < 1.0) or _card_t < 1.5
	elif _card_k > 0.0:
		_card_k = move_toward(_card_k, 0.0, dt * 3.0)
		anim = true
		if _card_k <= 0.0:
			_card_id = ""
	_push_feed()
	# 召出来的车标记：离得远（> 6 米）时车上方一个「座驾 · 多少米」，屏幕外就贴边
	var pk := 0.0
	_pin_t = maxf(_pin_t - dt, 0.0)
	if _pin_t > 0.0 and has_car and not _riding(v) and garage == null and phone == null:
		var pl: Variant = main.get("player")
		var cn: Node3D = ride
		var cam3 := get_viewport().get_camera_3d()
		if is_instance_valid(pl) and cam3 != null:
			_pin_d = (pl as Node3D).global_position.distance_to(cn.global_position)
			if _pin_d < 6.0:
				_pin_t = 0.0
			else:
				pk = 1.0
				var wp := cn.global_position + Vector3.UP * 2.2
				var sp := cam3.unproject_position(wp)      # 和「F 上车」一样直接用（_c 铺满根视口）
				if cam3.is_position_behind(wp):
					sp = Vector2(_c.size.x - sp.x, _c.size.y)
				sp = sp.clamp(Vector2(90, 110), _c.size - Vector2(90, 190))      # 屏幕外贴边，别压到底下血条
				if sp.distance_to(_pin_p) > 0.5:
					_pin_p = sp
					anim = true
	if pk != _pin_k:
		_pin_k = move_toward(_pin_k, pk, dt * 5.0)
		anim = true
	anim = anim or _pin_k > 0.01      # 标记上下轻轻浮动
	# 「F 上车」：离自己停着的车 4.5 米以内、在地上、没开车
	var hk := 0.0
	if v != null and not bool(v.get("driving")) and v.get("car") != null and is_instance_valid(v.get("car")) and garage == null and phone == null:
		var p: Variant = main.get("player")
		var car: Node3D = v.get("car")
		if is_instance_valid(p) and (p as Node3D).global_position.distance_to(car.global_position) < 4.5 and str(v.call("block")) == "":
			var cam := get_viewport().get_camera_3d()
			if cam != null and not cam.is_position_behind(car.global_position + Vector3.UP * 1.6):
				hk = 1.0
				var np := cam.unproject_position(car.global_position + Vector3.UP * 1.7)
				if np.distance_to(_hint_p) > 0.5:
					_hint_p = np
					anim = true
	if hk != _hint_k:
		_hint_k = move_toward(_hint_k, hk, dt * 6.0)
		anim = true
	_redraw_t += dt
	if anim or _redraw_t > 0.5:
		_redraw_t = 0.0
		_c.queue_redraw()


## 电脑上大世界的提示队列在右上角：性能卡展开时把它往下推
func _push_feed() -> void:
	var rh := _raid_hud()
	if rh == null:
		return
	var push := 70.0 if not touch else 0.0
	if _card_k > 0.0:
		push = 70.0 + _card_h() * S.io(_card_k) + 12.0
	if not is_equal_approx(float(rh.get_meta("top_right_push", 0.0)), push):
		rh.set_meta("top_right_push", push)


func _card_h() -> float:
	return lerpf(214.0, 52.0, S.io(_card_fold))


func _draw_top() -> void:
	var ci := _c
	# ---- 入口钮：深色圆角片 + 手机图标 + 红点 ----
	if garage == null:
		var r := _btn
		var k := 1.0 + (0.06 if _btn_hv else 0.0) - (0.08 if _btn_pr else 0.0) + sin(_btn_t / 0.25 * PI) * 0.06
		var c := r.get_center()
		var rr := Rect2(c - r.size * 0.5 * k, r.size * k)
		S.fill(ci, Rect2(rr.position + Vector2(0, 4), rr.size), rr.size.x * 0.3, Color(0, 0, 0, 0.28))
		S.fill(ci, rr, rr.size.x * 0.3, Color(0.17, 0.18, 0.205, 0.9), Color(0.09, 0.095, 0.11, 0.9))
		S.edge(ci, rr.grow(-1.0), rr.size.x * 0.3 - 1.0, Color(1, 1, 1, 0.18), 1.2)
		S.icon(ci, "phone", c, rr.size.x * 0.56, Color(1, 1, 1, 0.95))
		if not _seen_car:
			S.badge(ci, rr.position + Vector2(rr.size.x - 5.0, 5.0), 7.5)
		if not touch:
			VK.text(ci, VK.body(), "Esc", c.x, rr.end.y + 12.0, 13, Color(1, 1, 1, 0.75), 1, 4, Color(0, 0, 0, 0.6))
	# ---- 提示 ----
	if _msg_t > 0.0:
		var ma := clampf(_msg_t * 3.0, 0.0, 1.0) * clampf((2.4 - _msg_t) * 8.0, 0.0, 1.0)
		var mw := VK.text_w(VK.body(), _msg, 22) + 48.0
		var mr := Rect2(Vector2((ci.size.x - mw) * 0.5, ci.size.y * 0.2), Vector2(mw, 46.0))
		S.fill(ci, mr, 23.0, Color(0.06, 0.065, 0.08, 0.88 * ma))
		VK.text(ci, VK.body(), _msg, mr.get_center().x, mr.get_center().y, 22, Color(1, 1, 1, ma), 1)
	# ---- 性能卡 ----
	if _card_k > 0.0 and _card_id != "":
		_draw_card(ci)
	# ---- 召出来的车在哪 ----
	if _pin_k > 0.01:
		var pa := S.out_cubic(_pin_k)
		var bob := sin(Time.get_ticks_msec() * 0.005) * 4.0
		var pp := _pin_p + Vector2(0, bob - (1.0 - pa) * 14.0)
		var ptx := "座驾 · %d 米" % int(roundf(_pin_d))
		var pw := VK.text_w(VK.body(), ptx, 18) + 30.0
		var pr := Rect2(pp - Vector2(pw * 0.5, 44.0), Vector2(pw, 32.0))
		S.fill(ci, pr, 16.0, Color(0.07, 0.075, 0.09, 0.84 * pa))
		S.fill(ci, Rect2(pr.position + Vector2(8, 10), Vector2(12, 12)), 6.0, Color(S.LIME, pa))
		VK.text(ci, VK.body(), ptx, pr.position.x + 26.0, pr.get_center().y, 18, Color(1, 1, 1, pa), 0)
		S.poly(ci, PackedVector2Array([pp + Vector2(-7, -12), pp + Vector2(7, -12), pp + Vector2(0, -3)]), Color(0.07, 0.075, 0.09, 0.84 * pa))
	# ---- 「F 上车」 ----
	if _hint_k > 0.01:
		var a := _hint_k
		var p := _hint_p + Vector2(0, (1.0 - a) * 10.0)
		var key := "车" if touch else "F"
		var txt := "上车"
		var fs := 22
		var kw := 34.0
		var tw := VK.text_w(VK.title(), txt, fs)
		var w := kw + tw + 26.0
		var r := Rect2(p - Vector2(w * 0.5, 20.0), Vector2(w, 40.0))
		S.fill(ci, r, 20.0, Color(0.07, 0.075, 0.09, 0.82 * a))
		S.fill(ci, Rect2(r.position + Vector2(4, 4), Vector2(kw, 32.0)), 16.0, Color(1, 1, 1, 0.95 * a))
		VK.text(ci, VK.title(), key, r.position.x + 4.0 + kw * 0.5, r.get_center().y, 20, Color(S.INK, a), 1)
		VK.text(ci, VK.title(), txt, r.position.x + kw + 14.0, r.get_center().y, fs, Color(1, 1, 1, a), 0)


## 召出来的那台（车 = vh_ctl.car；飞行器 = vh_ctl.air 的 craft），不是性能卡那台就返回 null
func _ride(v: Node) -> Node3D:
	if v == null or _card_id == "":
		return null
	var a: Variant = v.get("air")
	if is_instance_valid(a) and str((a as Node).get("id")) == _card_id:
		var cf: Variant = (a as Node).get("craft")
		return cf as Node3D if is_instance_valid(cf) else null
	var c: Variant = v.get("car")
	if is_instance_valid(c) and str(v.get("car_id")) == _card_id:
		return c as Node3D
	return null


## 正坐在车里 / 开着飞行器
func _riding(v: Node) -> bool:
	if v == null:
		return false
	var a: Variant = v.get("air")
	return bool(v.get("driving")) or (is_instance_valid(a) and bool((a as Node).get("flying")))


## 右上角性能卡（和车库「性能」页一个样子）：粉色竖条页签 + 五行数；8 秒后收成一行「车名 · 极速」
func _draw_card(ci: CanvasItem) -> void:
	var d: Dictionary = _cars().call("of", _card_id)
	var vs := _c.size
	var e := S.out_cubic(_card_k)
	var w := 300.0
	var right := vs.x - (22.0 if not touch else 244.0)
	var x := right - w + (1.0 - e) * (w + 40.0)
	var y := _btn.end.y + (26.0 if not touch else 14.0)
	if touch:
		y = 16.0
	var h := _card_h()
	var a := e
	S.fill(ci, Rect2(Vector2(x, y + 6.0), Vector2(w, h)), 8.0, Color(0, 0, 0, 0.25 * a))
	S.fill(ci, Rect2(Vector2(x, y), Vector2(w, h)), 8.0, Color(0.075, 0.08, 0.095, 0.86 * a), Color(0.05, 0.055, 0.065, 0.86 * a))
	S.fill(ci, Rect2(Vector2(x, y + 10.0), Vector2(4.0, 32.0)), 2.0, Color(S.PINK, a))
	var nw := VK.text(ci, VK.title(), str(d["name"]), x + 16.0, y + 26.0, 26, Color(1, 1, 1, a), 0)
	var tg := str(d["tag"])
	var tgw := VK.text_w(VK.body(), tg, 13) + 14.0
	S.fill(ci, Rect2(Vector2(x + 26.0 + nw, y + 16.0), Vector2(tgw, 20.0)), 4.0, Color(S.LIME, a))
	VK.text(ci, VK.body(), tg, x + 26.0 + nw + tgw * 0.5, y + 26.0, 13, Color(S.INK, a), 1)
	var fa := S.io(_card_fold)
	VK.text(ci, VK.title(), "%d km/h" % int(d["top"]), x + w - 14.0, y + 26.0, 18, Color(S.LIME, a * fa), 2)
	VK.text(ci, VK.body(), "性能", x + w - 14.0, y + 26.0, 15, Color(1, 1, 1, 0.5 * a * (1.0 - fa)), 2)
	if fa >= 0.99:
		return
	var ra := a * (1.0 - fa)
	var rows: Array = [["最大车速", "%d km/h" % int(d["top"])], ["百公里加速", "%.2f 秒" % float(d["acc"])]]
	if bool(d["air"]):
		rows = [["极速", "%d km/h" % int(d["top"])], ["升限", "%d 米" % int(d["ceil"])]]
	var yy := y + 56.0
	for i in rows.size():
		var ia := ra * S.seg(_card_t, 0.15 + 0.07 * float(i), 0.25)
		S.fill(ci, Rect2(Vector2(x + 10.0, yy - 15.0), Vector2(w - 20.0, 30.0)), 4.0, Color(1, 1, 1, 0.05 * ia))
		VK.text(ci, VK.body(), str(rows[i][0]), x + 20.0, yy, 15, Color(1, 1, 1, 0.75 * ia), 0)
		VK.text(ci, VK.title(), str(rows[i][1]), x + w - 20.0, yy, 18, Color(1, 1, 1, ia), 2)
		yy += 34.0
	var sh: Array = d["show"]
	var air := bool(d["air"])
	var nms := ["加速", "操控", "续航"] if air else ["操控", "漂移", "越野"]     # 飞行器的升限上面已经写了米数
	var idx := [1, 2, 4] if air else [2, 3, 4]
	for i in 3:
		var ia := ra * S.seg(_card_t, 0.3 + 0.07 * float(i), 0.25)
		VK.text(ci, VK.body(), str(nms[i]), x + 20.0, yy, 14, Color(1, 1, 1, 0.7 * ia), 0)
		var bx := x + 70.0
		var bw := (w - 70.0 - 20.0) / 10.0
		var fill := int(sh[int(idx[i])])
		for q in 10:
			var on := q < int(roundf(float(fill) * S.out_cubic(S.seg(_card_t, 0.35 + 0.07 * float(i), 0.5))))
			S.fill(ci, Rect2(Vector2(bx + bw * float(q), yy - 5.0), Vector2(bw - 3.0, 10.0)), 2.0, Color(S.LIME, ia) if on else Color(1, 1, 1, 0.12 * ia))
		yy += 24.0
	var hint := "走近按 F 上车" if not touch else "走近点「车」上车"
	VK.text(ci, VK.body(), hint, x + w * 0.5, y + h - 14.0, 13, Color(1, 1, 1, 0.5 * ra * (0.0 if _drove else 1.0)), 1)
