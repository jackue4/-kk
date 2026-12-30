extends Node
## PH-01 手机系统 · 总控（main.gd 开机挂一个，大厅和大世界都有；负责人 2026-12-17）。
## 入口：屏幕右上角一颗手机钮（电脑 / 手机都有），电脑另有 Esc 唤起 / 收起。
## 管：开关手机（ph_phone.gd）、进出车库（ph_garage.gd，转场 ph_wipe.gd）、「使用」后在主角身边放车（vh_ctl.gd 的 park）、
##     右上角那张当前车的性能卡、走到自己的车旁边时的「F 上车」（电脑按 F 上车；触屏照旧点「车」）、画质（scripts/quality.gd）。
## 车库开着：单人局暂停世界（同法诀页）；联机时世界照走，但主角停住（process_mode 关掉，同开车时的做法），开着车的话油门方向清零。
## 联机（room_mode）：买车只在主城；野外图里能进车库换车、召唤（世界不停，主角先定住）；断线或切图时马上收掉。
## 看车库时主视口不画 3D（disable_3d），只画车库自己那个小世界。
## 故意不写 class_name。

const S := preload("res://scripts/phone/ph_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const PkPage := preload("res://scripts/perf_kit/pk_page.gd")
const PcKeep := preload("res://scripts/pc/pc_keep.gd")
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
const Quests := preload("res://scripts/dailyquest/dq_data.gd")
const Season := preload("res://scripts/season/sp_data.gd")
const Gate := preload("res://scripts/entry_gate.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const GARAGE := "res://scripts/phone/ph_garage.gd"
const QUEST_PAGE := "res://scripts/dailyquest/dq_page.gd"
const SEASON_PAGE := "res://scripts/season/sp_page.gd"
const CARS := "res://scripts/phone/ph_cars.gd"

var room_mode := false           # 联机房间：买车走账号
var can_drive := true            # 能召唤。联机只有野外图在本机跑的房间（NET-01）能开
var _beat := Beat.new(3)
var _lite := OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _saved := 0.0
var main: Node
var touch := false
var phone: Control = null
var garage: CanvasLayer = null
var quests: CanvasLayer = null     # QUEST-01 任务页（dq_page.gd）或 SEASON-01 都市计划（sp_page.gd），同时只开一个
var _news := false                 # 有任务奖励没领：入口红点
var _news_t := 0.0
var _retry_t := 0.0
var _quest_page: GDScript = null
var _season_page: GDScript = null
var _veil: Control                 # 开任务、都市计划盖的公用转场（load_veil.gd）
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
var _dock_r := Rect2()           # 大厅里的位置（空 = 不在大厅那排里）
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
var _shelf: SubViewport = null   # PF-182 弱显卡：那张车图拍好就留着，每次开手机都用它，不再现搭一台车
var _shelf_key := ""
var _shelf_n := 0                # 还要等几帧才拍好
var _shelf_at := 0               # 上次数的时候画到第几帧
var _warm := false               # 趁黑幕提前做的几样还没做完
var _warm_sh := false


func _ready() -> void:
	name = "Phone"
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch = bool(main.get("_touch"))
	room_mode = main.get("_server_room") == true
	can_drive = not room_mode or main.get("_room_field") == true
	_top = CanvasLayer.new()
	_top.layer = 12
	add_child(_top)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # 大厅里画图标贴图，小屏缩小不出锯齿
	_c.draw.connect(_draw_top)
	_top.add_child(_c)
	_c.add_to_group(FontCache.REDRAW_GROUP)      # 回大厅清字形以后重画一次，不然图标底下的「Esc」成了白块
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
		_c.queue_redraw())
	b.add_to_group("touch_ui")
	_top.add_child(b)
	_phone_layer = CanvasLayer.new()
	_phone_layer.layer = 62
	_phone_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_phone_layer)
	_blur = Blur.new()
	_phone_layer.add_child(_blur)
	_warm = PkPage.usable() or PcKeep.on()
	if room_mode:
		# 任务页的脚本开机就读好拿着：第一次点「任务」时现编要卡近两百毫秒
		_quest_page = load(QUEST_PAGE) as GDScript
		_season_page = load(SEASON_PAGE) as GDScript
		# QUEST-01 局内追踪条，进度动了才冒出来
		var w: Control = (load("res://scripts/dailyquest/dq_watch.gd") as GDScript).new()
		w.set("main", main)
		_top.add_child(w)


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
	if room_mode and not bool(main.get("_room_navigation")):
		return false
	if _busy or garage != null or quests != null or _veiling() or Gate.busy() or get_tree().paused:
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


func _input(e: InputEvent) -> void:
	if not e is InputEventKey or not (e as InputEventKey).pressed:
		return
	# 转场正盖上来，页还没到：Esc 先不认。手机和它开的页在上面时，地图、备战、摊位都不许在底下开出来（会停住游戏又点不着）
	var k := (e as InputEventKey).physical_keycode
	if (k == KEY_ESCAPE and _veiling()) or (k in [KEY_M, KEY_B, KEY_T] and (_veiling() or phone != null or quests != null or garage != null or _busy)):
		get_viewport().set_input_as_handled()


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
			# 按松开在哪儿判，不看悬停：左手推着摇杆时，那根手指的假鼠标会让悬停一直乱跳
			if Rect2(Vector2.ZERO, _btn.size).has_point(mb.position) and not mb.canceled:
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
	phone.add_to_group(&"touch_veil")      # 触屏层整个让开：手机不暂停游戏，点底栏会按到底下的「闪」，拖一下会转镜头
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
	phone.remove_from_group(&"touch_veil")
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
	var cid := str(_shelf_want()[0])
	var result := _settings()
	result.merge({"room": room_mode, "name": player_name(), "realm": str((Realm.LIST[clampi(idx, 0, Realm.count() - 1)] as Dictionary)["name"]),
		"realm_col": VK.realm_col(idx), "lv": lv, "xp": xp, "need": Prog.xp_need(lv), "avatar": av,
		"car": C.call("of", cid), "car_dot": garage_block() == "" and not _seen_car, "quest_dot": Quests.news(), "season_dot": Season.news(), "own_n": int(C.call("owned_count")), "car_n": (C.call("ids") as Array).size()})
	return result


func _settings() -> Dictionary:
	var opts: Array = []
	for id: String in [Quality.AUTO] + Array(Quality.ORDER):
		if Quality.PC_ONLY.has(id) and not Quality.ultra_visible(main):
			continue
		opts.append([id, str(Quality.NAMES[id]).replace("（PC）", "")])
	return {"q_label": Quality.label(), "q_cur": Quality.current(), "q_opts": opts,
		"fps": Quality.fps_limit(), "fps_locked": Quality.compat_mode(), "fps_opts": Quality.FPS_CHOICES}


## 手机「我的座驾」卡片上的车图：当前座驾 + 当前涂装，单独一个小视口渲一次（第一次要时才建，手机进场动画放完以后才来要）
func car_tex() -> Texture2D:
	# 截图只供当前手机卡片使用。旧手机退出动画期间仍要显示它自己的图，不能用新手机的关闭时机回收。
	if not is_instance_valid(phone) or phone.is_queued_for_deletion():
		return null
	# PF-184：Windows 原生客户端也用拍好留着的那张，第一次开手机时搭车、编着色器要一百多毫秒
	if Beat.slow() or PcKeep.on():
		return _shelf_tex()
	var want := _shelf_want()
	var key := "%s/%d" % want
	if is_instance_valid(_snap) and _snap.get_parent() == phone:
		if key == _snap_key:
			return _snap.get_texture()
		_snap.queue_free()
	_snap_key = key
	_snap = _car_view()
	# 让截图和镜头随这张卡片释放。快关快开时已交给新卡的引用不能由旧卡清掉。
	phone.add_child(_snap)
	_snap.tree_exiting.connect(_forget_snap.bind(_snap), CONNECT_ONE_SHOT)
	_car_scene(_snap, str(want[0]), int(want[1]))
	return _snap.get_texture()


func _car_view() -> SubViewport:
	var sv := SubViewport.new()
	sv.size = Vector2i(400, 240)
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_DISABLED if touch else Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	return sv


## 小视口里摆一台车、一盏灯、一个镜头
func _car_scene(sv: SubViewport, cid: String, sk: int) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.82)
	env.ambient_light_energy = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(0.45, -0.8, -0.4).normalized(), Vector3.UP)
	sun.light_energy = 1.1
	sv.add_child(sun)
	var car: Node3D = (load("res://scripts/vehicle/vh_car.gd") as GDScript).new()
	car.call("build", cid, sk, false)
	car.call("pose", 0.0)
	car.rotation.y = -0.55
	sv.add_child(car)
	var b: Vector3 = (_cars().call("of", cid) as Dictionary)["box"]
	var cam := Camera3D.new()
	cam.fov = 28.0
	var d := b.y * 2.7 + 1.35
	var eye := Vector3(-0.2, 0.3, 1.0).normalized() * d
	var look := Vector3(0.0, b.z * 0.42, 0.0)
	cam.transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	sv.add_child(cam)
	cam.current = true


# ---------- PF-182 弱显卡手机：车图拍一次就留着 ----------
# 现搭一台车要读模型、贴图、编三个着色器（红米 K20 第一次开手机最慢的一帧 350 毫秒，就在这时候），以后每开一次还要再搭一遍。拍完把车拆掉，只留图（约 0.8 MB）

## 手机上展示哪台车、哪档涂装：当前座驾。联机没有座驾，用人人都有的喵喵
func _shelf_want() -> Array:
	var C := _cars()
	var cid := Own.DEFAULT if not can_drive else str(C.call("current"))
	return [cid, int(C.call("skin_of", cid))]


func _shelf_tex() -> Texture2D:
	var want := _shelf_want()
	var key := "%s/%d" % want
	if is_instance_valid(_shelf):
		if key == _shelf_key:
			return _shelf.get_texture()
		_shelf.queue_free()
	_shelf_key = key
	_shelf = _car_view()
	add_child(_shelf)
	_car_scene(_shelf, str(want[0]), int(want[1]))
	_shelf_n = 3
	_shelf_at = Engine.get_frames_drawn()
	return _shelf.get_texture()


## 车图已经拍好就给，没拍好给 null（不在这里现拍）
func car_ready() -> Texture2D:
	if not is_instance_valid(_shelf) or _shelf_n > 0 or "%s/%d" % _shelf_want() != _shelf_key:
		return null
	return _shelf.get_texture()


func _shelf_tick() -> void:
	# 窗口最小化时这里照跑、画面却不画：只数真画过的帧，不然图还没拍就收了
	if Engine.get_frames_drawn() == _shelf_at:
		return
	_shelf_at = Engine.get_frames_drawn()
	_shelf_n -= 1
	if _shelf_n == 0 and is_instance_valid(_shelf):
		_shelf.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for c: Node in _shelf.get_children():
			c.queue_free()


## 黑幕盖严的时候把第一次开手机要现做的先做掉：贴图和虚化用的着色器；弱显卡和 Windows 原生客户端再加上车图
func _warm_tick() -> void:
	var ui: Variant = main.get("level_ui")
	if not is_instance_valid(ui) or phone != null or garage != null:
		return
	var veil: Variant = (ui as Object).get("_fade")
	if not is_instance_valid(veil) or not (veil is ColorRect) or not (veil as ColorRect).is_visible_in_tree() or (veil as ColorRect).color.a < 0.999:
		return
	if not _warm_sh:
		_warm_sh = true
		PkPage.prime(_phone_layer)
		# 虚化那层的 amt 现在是 0，画出来是全透明的
		_blur.visible = true
		get_tree().create_timer(0.2).timeout.connect(func() -> void:
			if float(_blur.get("amt")) <= 0.001:
				_blur.visible = false)
		return
	if Beat.slow() or PcKeep.on():
		_warm = false
		if ResourceLoader.exists("res://assets/vehicle/%s_body.res" % str(_shelf_want()[0])):
			_shelf_tex()
	elif Beat.MemTier.decided:
		_warm = false


func _forget_snap(leaving: SubViewport) -> void:
	if _snap == leaving:
		_snap = null
		_snap_key = ""


## 买车只走 vh_own.buy()："" = 单机买到了 / 联机请求发出去了，否则是没买成的原因
func buy_car(id: String) -> String:
	if room_mode and is_instance_valid(main.get("level")):
		return "回主城才能买车"
	return Own.buy(id)


func player_name() -> String:
	var n: Variant = main.get("net")
	var s := str((n as Node).get("my_name")) if is_instance_valid(n) else ""
	return s if s != "" else "同学"


# 只改限帧值，不能因点帧率按钮重建阴影图集或重置玩家选的分辨率。
func set_fps(limit: int) -> void:
	Quality.set_item(main, null, "fps", limit)


func set_quality(id: String) -> bool:
	if not Quality.select_preset(main, id):
		return false
	var lv: Variant = main.get("level")
	if not is_instance_valid(lv):
		lv = main.get("hub")
	Quality.apply_selection(main, lv as Node if is_instance_valid(lv) else null)
	return true


# ====================================================================
# 任务（QUEST-01）：不暂停、不藏局内界面，盖在上面就行；局内也能开
# ====================================================================

## 现在开不了的原因（"" = 能开）
func quest_block() -> String:
	if not Profile.is_remote():
		return "联机进学院才有任务"
	if not Quests.Unl.has("quest"):
		return Quests.Unl.lock_text("quest")
	return "" if Profile.remote_ready() else "正在核对账号，请稍候"


func open_quests() -> void:
	_open_page("quest")


## SEASON-01 都市计划：开门的条件、收起的时机和任务页一样。tab = "tasks" 直接到都市任务
func open_season(tab := "") -> void:
	_open_page("season", {"want": tab})


## 从手机里点「任务」是手机自己横过来放大；别的都走公用转场（用户 2026-12-29）：斜条盖严了才把页搭出来。
## under = 正开着的那页，换过去之前原样垫着
func _open_page(key: String, setup := {}, under: CanvasLayer = null) -> bool:
	if quest_block() != "" or _raid_over() or quests != under or garage != null or _busy or _veiling() \
			or (phone == null and under == null and not _can_open()):
		return false
	if phone != null:
		# 鼠标状态沿用开手机时存的
		setup["from_phone"] = true
		if key == "quest":
			setup["from"] = (phone.get("_phone") as Control).get_global_rect()
			close_phone(true)
			_put_page(key, setup)
			return true
	elif under == null:
		_was_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var box := CanvasLayer.new()
	box.layer = 64
	box.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(box)
	var w: Array = Gate.OTHER[key]
	_veil = LoadVeil.make_gate(box, str(w[0]), str(w[1]))
	_veil.set("pre", 1.0)
	_veil.set("speed", Gate.KEEP["prep"])
	_veil.connect("covered", _covered.bind(key, setup))
	_veil.connect("gone", box.queue_free)
	return true


func _veiling() -> bool:
	return is_instance_valid(_veil) and bool(_veil.call("covering"))


## 盖严了：底下那页或者手机收走，新的一页搭出来（它自己等画好了再叫转场开窗）
func _covered(key: String, setup: Dictionary) -> void:
	close_phone(true)
	if quests != null:
		var old := quests
		quests = null
		old.call("shut", false, true)
	if quest_block() != "" or _quest_gone():      # 这半秒里断线了、倒下了：不开，窗打开还是原来的画面
		_veil.call("finish")
		if not get_tree().paused:
			Input.mouse_mode = _was_mouse
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_put_page(key, setup)


func _put_page(key: String, setup: Dictionary) -> void:
	var script := _quest_page if key == "quest" else _season_page
	if script == null:
		script = load(QUEST_PAGE if key == "quest" else SEASON_PAGE) as GDScript
	var page: CanvasLayer = script.new()
	for k: String in setup:
		page.set(k, setup[k])
	quests = page
	page.connect("closed", _quests_closed.bind(page))
	page.connect("switched", _switch_page.bind(page))
	add_child(page)


## 任务页和都市计划互相跳；去商店、备战走大厅入口那条路。都是这一页停着垫底，转场盖严了再换
func _switch_page(to: String, page: CanvasLayer) -> void:
	if quests != page or _veiling():
		return
	if to in ["quest", "season"]:
		if quest_block() != "":
			page.call("say", quest_block())      # 正在对账，另一页开不出来：这一页先别关
		elif _open_page(to, {"from_phone": bool(page.get("from_phone"))}, page):
			page.call("hold")
		return
	var hud: Variant = main.get("hud")
	if not is_instance_valid(hud) or (hud as Node).call("_page_host") == null:
		page.call("say", "回学院再去")
		return
	page.call("hold")
	quests = null
	# 入口那张转场在 60 层，这页挪到它底下；手机的虚化在 62，先撤掉，不然糊在这页上
	page.layer = 59
	_blur.set("target", 0.0)
	_blur.set("amt", 0.0)
	_blur.visible = false
	if not bool((hud as Node).call("_gate", to, page)):
		Input.mouse_mode = _was_mouse


func _quests_closed(to_phone: bool, page: CanvasLayer) -> void:
	if quests != page:
		return
	quests = null
	_news_t = 0.0
	if _veiling():
		_veil.call("finish")      # 页还没露面就收了：别让转场一直盖着
	# 别的页接管了（它会暂停整棵树、自己放出鼠标），就不去抢
	if not get_tree().paused:
		Input.mouse_mode = _was_mouse
	if to_phone and _can_open():
		open_phone()


# ====================================================================
# 等级：点手机里的等级条，直接开备战里的那一屏
# ====================================================================

## 现在看不了的原因（"" = 能看）。整屏页会停住游戏，关卡里不开
func rank_block() -> String:
	return "回学院再看" if is_instance_valid(main.get("level")) else ""


func open_rank() -> void:
	close_phone()
	var hud: Variant = main.get("hud")
	if is_instance_valid(hud):
		(hud as Node).call("_gate", "rank")


# ====================================================================
# 车库
# ====================================================================

## 车库现在进不去的原因（"" = 能进）。联机只有在主城才能买东西，局内世界也停不下来
func garage_block() -> String:
	if not room_mode:
		return ""
	if is_instance_valid(main.get("level")):
		return "" if can_drive else "回主城才能进车库"
	return "" if Profile.remote_ready() else "正在核对账号，请稍候"


func open_garage() -> void:
	if garage_block() != "" or _busy or garage != null:
		return
	_busy = true
	_seen_car = true
	var gs := load(GARAGE) as GDScript
	garage = gs.new()
	garage.set("ctl", self)
	garage.set("mobile", bool(main.get("_mobile")))
	garage.set("touch", touch)
	garage.set("room", room_mode)
	garage.set("drive", can_drive)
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


## 联机断线、切图时马上收车库，不放转场：重连提示和切图黑幕都压在车库底下，不收玩家看不见
func _drop_garage() -> void:
	if is_instance_valid(_wipe):
		_wipe.queue_free()
	_wipe = null
	_busy = false
	get_tree().root.disable_3d = false
	var shown := garage.visible
	garage.queue_free()
	garage = null
	if shown:      # 转场还没盖满时世界没停过，不用恢复
		_freeze(false)
	close_phone(true)
	Input.mouse_mode = _was_mouse


## 车库「召唤」：盖上 → 收车库、在身边放车 → 揭开，右上角出性能卡
func use_car(id: String, sk: int) -> void:
	if not can_drive:
		return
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
	# 联机的主城里：暂停整棵树就够了，主角能不能动由房间导航管，这里不去改它
	var hold := is_instance_valid(p) and (not room_mode or can_drive and is_instance_valid(main.get("level")))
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
		# 联机大厅的转发也开着（NET-01），但那里照样停：不停的话车库里按 WASD 会带着藏起来的主角走
		var online := is_instance_valid(net) and bool((net as Node).get("active")) and str((net as Node).get("map_id")) != "lobby"
		_was_paused = get_tree().paused
		if not online:
			get_tree().paused = true
		if hold:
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
		if hold:
			(p as Node).process_mode = _was_pmode
		if v != null:
			v.set("auto_input", false)


## 联机这一局已经倒下或撤离：结算和再起的画面在任务页底下，不能盖着
func _raid_over() -> bool:
	var lv: Variant = main.get("level")
	var v: Variant = (lv as Node).get("_raid_view") if is_instance_valid(lv) else null
	return is_instance_valid(v) and (v as Node).get("_dead") == true


func _quest_gone() -> bool:
	var p: Variant = main.get("player")
	return _raid_over() or bool(main.get("_switching")) or bool(main.get("_dying")) or not Profile.is_remote() or get_tree().paused \
			or (room_mode and not bool(main.get("_room_navigation"))) or (is_instance_valid(p) and bool((p as Node).get("dead")))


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
	if _shelf_n > 0:
		_shelf_tick()
	if _warm:
		_warm_tick()
	# 手机和车库都收着、没有提示在淡出时，只剩入口钮跟位置
	if phone == null and garage == null and quests == null and _btn_t <= 0.0 and _msg_t <= 0.0:
		dt = _beat.due(dt)
		if dt < 0.0:
			return
		# 网页 / 手机：屏幕上没有跟着镜头走的牌子、卡片也没在展开收起时，三帧看一次
		if _lite and _pin_t <= 0.0 and _pin_k <= 0.0 and _hint_k <= 0.0 and (_card_k <= 0.0 or _card_k >= 1.0 and _card_fold >= 1.0) \
				and not _busy and float(_blur.get("target")) <= 0.0 and get_meta("dock_rect", Rect2()) == _dock_r:
			_saved += dt
			if _saved < 0.045:
				return
			dt = _saved
			_saved = 0.0
	var vs := _c.size
	var bs := 64.0 if touch else 54.0
	var old_btn := _btn
	# 大厅右上角第一排留给入口。地图用原位，给触屏跳跃键留出垂直空间。
	var top := 120.0 if not is_instance_valid(main.get("level")) else 16.0
	_btn = Rect2(Vector2(vs.x - bs - (20.0 if touch else 22.0), top), Vector2(bs, bs))
	# 2026-12-22 大厅里和右上那排入口同款、排在最右（位置由 hud._layout_dock_apply 给）；关卡里还是角上的深色钮
	var dr := get_meta("dock_rect", Rect2()) as Rect2
	if dr != _dock_r:
		_dock_r = dr
		_c.queue_redraw()
	if _dock_r.has_area():
		_btn = _dock_r
	var b := _top.get_node("PhoneBtn") as Control
	b.position = _btn.position
	b.size = _btn.size
	b.visible = _top.visible and garage == null
	var bouncing := _btn_t > 0.0
	_btn_t = maxf(_btn_t - dt, 0.0)
	_msg_t = maxf(_msg_t - dt, 0.0)
	var anim := _btn_t > 0.0 or _msg_t > 0.0
	_blur.set("target", 1.0 if phone != null or quests != null else 0.0)
	_news_t -= dt
	if _news_t <= 0.0:
		_news_t = 0.6
		_retry_t -= 0.6
		if _retry_t <= 0.0 and Profile.remote_actions() != null:
			_retry_t = 3.0
			Profile.remote_actions().retry_quest()
		var news := Quests.news() or Season.news()
		if news != _news:
			_news = news
			_c.queue_redraw()
	# 倒下、切图、断线、进关卡演出：任务页和都市计划马上收，别盖着重连和结算
	if quests != null and _quest_gone():
		quests.call("shut", false, true)
	_blur.set("keep_off", garage != null or _busy)
	# 联机断线或切图时收起手机和车库，避免遮住重连或切场提示，不改战斗输入与服务器时钟。
	if room_mode and (bool(main.get("_switching")) or not bool(main.get("_room_navigation"))):
		if garage != null:
			_drop_garage()
		elif phone != null:
			close_phone()
	if _wipe != null:
		if not is_instance_valid(_wipe) or float(_wipe.get("_iris_t")) >= 0.0:
			_wipe = null
			if garage != null:
				garage.call("reveal")
	if not can_drive:      # 下面都是召出来的车
		if anim or old_btn != _btn or bouncing:
			_c.queue_redraw()
		return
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
	if garage == null and _dock_r.has_area():
		var dg := load("res://scripts/vivid/dock_glyph.gd") as GDScript
		dg.call("paint", ci, "phone", _btn, _btn_hv, _btn_pr)
		if not _seen_car or _news:
			dg.call("dot", ci, _btn)
		if not touch:
			VK.text(ci, VK.body(), "Esc", _btn.get_center().x, _btn.end.y + 8.0, 13, Color(1, 1, 1, 0.75), 1, 4, Color(0, 0, 0, 0.6))
	elif garage == null:
		var r := _btn
		var k := 1.0 + (0.06 if _btn_hv else 0.0) - (0.08 if _btn_pr else 0.0) + sin(_btn_t / 0.25 * PI) * 0.06
		var c := r.get_center()
		var rr := Rect2(c - r.size * 0.5 * k, r.size * k)
		var pen := HudPen.Pen.new()      # 攒在一起一次画完
		S.fill(pen, Rect2(rr.position + Vector2(0, 4), rr.size), rr.size.x * 0.3, Color(0, 0, 0, 0.28))
		S.fill(pen, rr, rr.size.x * 0.3, Color(0.17, 0.18, 0.205, 0.9), Color(0.09, 0.095, 0.11, 0.9))
		S.edge(pen, rr.grow(-1.0), rr.size.x * 0.3 - 1.0, Color(1, 1, 1, 0.18), 1.2)
		S.icon(pen, "phone", c, rr.size.x * 0.56, Color(1, 1, 1, 0.95))
		if (garage_block() == "" and not _seen_car) or _news:
			S.badge(pen, rr.position + Vector2(rr.size.x - 5.0, 5.0), 7.5)
		pen.flush(ci)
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
	var hint := "走近按 F 上车" if not touch else "走近点载具键上车"
	VK.text(ci, VK.body(), hint, x + w * 0.5, y + h - 14.0, 13, Color(1, 1, 1, 0.5 * ra * (0.0 if _drove else 1.0)), 1)
