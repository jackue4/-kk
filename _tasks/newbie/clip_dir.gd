extends Node
## 教学卡右边那段实机小视频的导演（负责人 2026-12-22：「嵌入一小段实际游戏画面的视频即可」）。
## 走正式进图流程进涩谷，在神宫参道上用真实输入（InputEventAction，同触屏按钮发的）打真的怪、搜真的箱子；镜头走 CameraRig 的演出机位。
## 录法：python _tasks/newbie/rec.py [名…]（不写名 = 全部）→ 640x320 的 ogv 放进 content/common_newbie/data/。关卡改了重录一遍就行。
## 不用 --write-movie（它固定按 1600x900 录、载入也一起编码，涩谷里录到一半会整个退掉）：--fixed-fps 30 固定步长，
## 只在 _begin … _end 之间把每帧存成 <--out=目录>/<名>/0001.jpg，rec.py 再合成。拍好一段就落盘一段。故意不写 class_name。

const Data := preload("res://scripts/raid_data.gd")
const Awaken := preload("res://scripts/awaken_cine.gd")
const HUB := ["gear", "inherit"]      # 这几段在主城拍（全屏页），排在进涩谷之前

const STREET := Vector3(-720.0, 0.0, -662.0)      # 参道中段，朝北（−Z）看得到鸟居、灯笼和摊位

var m: Node
var lv: Node3D
var mgr: Node
var p: Player
var cam: CameraRig
var mob: Node3D
var _hid: Array = []
var _hid2: Array = []
var _clip := ""
var _f0 := 0
var _mode := ""                # "" 游戏自己的镜头 | duo 主角斜后方框住主角和怪 | solo 固定方向跟主角
var _ax := Vector3.FORWARD
var _side := 1.0
var _dist := 5.0
var _rise := 0.0
var _eye := Vector3.INF
var _look := Vector3.ZERO
var _god := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	RenderingServer.frame_post_draw.connect(_grab)
	_run.call_deferred()


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _wait(t: float) -> void:
	for i in maxi(int(round(t * 30.0)), 1):
		await get_tree().process_frame


func _until(fn: Callable, t: float) -> bool:
	for i in int(t * 30.0):
		if bool(fn.call()):
			return true
		await get_tree().process_frame
	return bool(fn.call())


func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	ev.strength = 1.0 if on else 0.0
	Input.parse_input_event(ev)


func _tap(a: String, hold := 0.07) -> void:
	_act(a, true)
	await _wait(hold)
	_act(a, false)


func _begin(nm: String) -> void:
	_clip = nm
	_f0 = 0
	DirAccess.make_dir_recursive_absolute(_arg("--out").path_join(nm))


func _end() -> void:
	print("[clip] %s %d" % [_clip, _f0])
	_clip = ""


func _grab() -> void:
	if _clip == "":
		return
	_f0 += 1
	var im := get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	im.save_jpg(_arg("--out").path_join("%s/%04d.jpg" % [_clip, _f0]), 0.95)


func _ui(on: bool) -> void:
	if on:
		Awaken.ui_restore(_hid)
		_hid = []
		for l: Variant in _hid2:
			if is_instance_valid(l):
				(l as CanvasLayer).visible = true
		_hid2 = []
	elif _hid.is_empty():
		_hid = Awaken.ui_hide(get_tree())
		for l: Node in m.find_children("*", "CanvasLayer", true, false):      # 手机图标、提示这些散着的层
			if (l as CanvasLayer).visible:
				(l as CanvasLayer).visible = false
				_hid2.append(l)
	# 帧数条是调试用的，不进片子
	for l: Node in (m.get("hud") as Node).find_children("*", "Label", true, false):
		if (l as Label).text.begins_with("FPS "):
			(l as Label).self_modulate.a = 0.0
			if l.get_parent() is PanelContainer:
				(l.get_parent() as CanvasItem).modulate.a = 0.0


func _floor(v: Vector3) -> Vector3:
	return Vector3(v.x, float(lv.call("floor_at", v.x, v.z)) + 0.05, v.z)


func _clear() -> void:
	for x: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(x):
			(mgr.get("_mobs") as Array).erase(x)
			(x as Node).queue_free()
	mob = null


func _spawn(id: String, at: Vector3, hp_k := 1.0, elite := false) -> Node3D:
	var x: Node3D = mgr.call("_spawn_mob", int(Data.ex_def(id)), 0, _floor(at), elite, 2, hp_k)
	(mgr.get("_mobs") as Array).append(x)
	x.set("home", x.global_position)
	return x


## 主角站到 at、朝 ax；镜头跟着切过去
func _put(at: Vector3, ax := Vector3.FORWARD, up := 0.0) -> void:
	_ax = ax.normalized()
	var yaw := atan2(-_ax.x, -_ax.z)
	if up <= 0.0:
		p.force_ground()
	p.global_position = _floor(at) + Vector3.UP * up
	p.velocity = Vector3.ZERO
	p.face_now(yaw)
	cam.snap(yaw, -0.1, 7.0)
	_eye = Vector3.INF


func _run() -> void:
	m = get_parent()
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await _wait(1.0)
	p = m.get("player")
	cam = m.get("cam")
	var all := _arg("--clips", "attack").split(",")
	var names: Array = []
	for nm: String in all:
		if HUB.has(nm):
			print("[dir] 拍 ", nm)
			await call("_c_" + nm)
			await _wait(0.5)
		else:
			names.append(nm)
	if not names.is_empty():
		# 每个实例自己一段端口：不和同机 / 局域网里别的测试实例进同一份世界
		(m.get("net") as Node).set("port_off", 2000 + OS.get_process_id() % 400 * 10)
		m.call("_enter_level", "city")
		while m.get("level") == null or bool(m.get("_switching")):
			await get_tree().process_frame
		lv = m.get("level")
		mgr = lv.get("raid")
		cam.set("capture_mouse", false)
		mgr.set("_credits", -1.0e9)      # 刷怪点不建新怪：场上只有我摆的
		for n: Node in m.find_children("*", "", true, false):
			if n.get("_roll") is float and n.get("rolls") != null:
				n.set("_roll", 1.0e9)      # 首领降临别掷：会闯进镜头
		_clear()
		_put(STREET)
		await _wait(3.0)                 # 这一片载入、地名大字过去
	for nm: String in names:
		print("[dir] 拍 ", nm)
		await call("_c_" + nm)
		_mode = ""
		_rise = 0.0
		cam.cine_k = 0.0
		for a: String in ["attack", "sprint", "move_left", "move_right", "move_forward", "move_back", "air_shot"]:
			_act(a, false)
		_ui(true)
		if mgr != null:
			_clear()
		await _wait(0.5)
	print("[dir] 完")
	get_tree().quit()


func _process(dt: float) -> void:
	if is_instance_valid(mgr):
		mgr.set("_rival_t", 1.0e6)
		for f: Variant in mgr.get("_rivals"):
			if is_instance_valid(f):
				(f as Node3D).global_position = Vector3(0.0, -400.0, 0.0)      # AI 路人不进镜头
	if p != null and _god and p.melee != null:
		p.melee.hp = maxf(p.melee.hp, 90.0)      # 满血 100：拍片时不倒
	if _mode == "" or cam == null or p == null:
		return
	var c := p.center()
	var side := Vector3(-_ax.z, 0.0, _ax.x) * _side
	var eye := Vector3.ZERO
	var look := Vector3.ZERO
	if _mode == "duo" and is_instance_valid(mob):
		var mc: Vector3 = mob.call("center")
		var sep := minf(c.distance_to(mc), 9.0)
		var mid := c.lerp(mc, 0.5 if c.distance_to(mc) < 9.0 else 4.5 / c.distance_to(mc))
		var d := clampf(3.2 + sep * 0.62, _dist, 9.0)
		eye = mid - _ax * d * 0.62 + side * d * 0.78 + Vector3.UP * (0.5 + d * 0.14 + _rise)
		look = mid + Vector3.UP * 0.35
	else:
		eye = c - _ax * _dist * 0.8 + side * _dist * 0.6 + Vector3.UP * (0.5 + _dist * 0.14 + _rise)
		look = c + Vector3.UP * 0.4 + _ax * 1.2
	if _eye == Vector3.INF:
		_eye = eye
		_look = look
	_eye = _eye.lerp(eye, 1.0 - exp(-dt * 6.0))
	_look = _look.lerp(look, 1.0 - exp(-dt * 9.0))
	cam.cine_fov = 50.0
	cam.cine_xf = Transform3D(Basis.looking_at(_look - _eye, Vector3.UP), _eye)
	cam.cine_k = 1.0


# ---------------------------------------------------------------- 各段
func _c_attack() -> void:
	_put(STREET)
	mob = _spawn("city_crystal", STREET + Vector3(0.0, 0.0, -3.0), 1.7)
	_ui(false)
	_mode = "duo"
	_dist = 5.0
	await _wait(0.6)
	_begin("attack")
	await _wait(0.25)
	for i in 5:
		await _tap("attack")
		await _wait(0.24)
	await _wait(0.5)
	for i in 5:
		if not is_instance_valid(mob) or not bool(mob.call("is_alive")):
			break
		await _tap("attack")
		await _wait(0.27)
	await _wait(0.5)
	_end()


func _c_dodge() -> void:
	_put(STREET)
	mob = _spawn("city_crystal", STREET + Vector3(0.0, 0.0, -4.2), 30.0)
	_ui(false)
	_mode = "duo"
	_dist = 5.8
	_rise = 1.3
	await _wait(0.4)
	mob.call("alert")
	for i in 2:
		await _until(func() -> bool: return int(mob.get("state")) == 2, 6.0)
		if i == 0:
			_begin("dodge")
		# 扑出来前那一瞬闪开
		await _until(func() -> bool: return int(mob.get("state")) != 2 or float(mob.get("_t")) > float(mob.get("_dur")) - 0.02, 2.0)
		var k := "move_right" if i == 0 else "move_forward"      # 往镜头这一侧 / 往前闪：别让怪挡住人
		_act(k, true)
		await _tap("sprint", 0.07)
		await _wait(0.3)
		_act(k, false)
		await _wait(0.6)
	await _wait(0.5)
	_end()


func _c_skill() -> void:
	_put(STREET)
	mob = _spawn("city_crystal", STREET + Vector3(0.0, 0.0, -6.5), 6.0)
	_ui(false)
	_mode = "duo"
	_dist = 5.6
	await _wait(0.5)
	_begin("skill")
	await _wait(0.3)
	await _tap("air_shot", 2.6)
	await _wait(1.4)
	_end()


func _c_dragon() -> void:
	_put(STREET)
	mob = _spawn("city_apostle", STREET + Vector3(0.0, 0.0, -8.0), 40.0, true)
	_ui(false)
	await _wait(0.6)
	var fr: Node = p.fruit
	print("[dir] 本命 ", fr.call("equipped_id"), " 拦着：", fr.call("lv_block"))
	_begin("dragon")
	await _wait(0.2)
	if not bool(fr.call("_begin_eat", false)):
		print("[dir] 没变成")
	await _wait(2.6)
	for a: String in ["air_shot", "skill_next"]:
		await _tap(a, 0.1)
		await _wait(1.7)
	_end()


func _near_site(kind: String) -> Dictionary:
	var best := {}
	var bd := 1.0e9
	for s: Dictionary in (mgr.get("search") as Node).get("sites"):
		var q: Vector3 = s["pos"]
		var d := Vector2(q.x - STREET.x, q.z - STREET.z).length()
		if str(s["kind"]) == kind and not bool(s["done"]) and d < bd:
			bd = d
			best = s
	print("[dir] 搜点 ", kind, " 离参道 ", bd, " ", best.get("pos"))
	return best


func _c_search() -> void:
	var s := _near_site("jar")
	var q: Vector3 = s["pos"]
	var ax := Vector3(0.35, 0.0, -1.0).normalized()
	_put(q - ax * 4.6, ax)
	_ui(true)
	await _wait(1.0)
	_put(q - ax * 4.6, ax)
	cam.snap(cam.yaw - 0.35, -0.16, 5.0)
	await _wait(0.3)
	_begin("search")
	_act("move_forward", true)
	await _until(func() -> bool: return Vector2(p.global_position.x - q.x, p.global_position.z - q.z).length() < 1.7, 2.5)
	_act("move_forward", false)
	await _until(func() -> bool: return bool(s["done"]), 9.0)
	await _wait(0.7)
	for i in 2:
		await _tap("pickup", 0.06)
		await _wait(0.3)
	_end()
	print("[dir] 背包 ", (mgr.get("bag") as Array).size())


func _c_bag() -> void:
	var g := RandomNumberGenerator.new()
	g.seed = 7
	for it: Dictionary in (load("res://scripts/raid_items.gd") as GDScript).call("roll", 3, 7, g, 0.6):
		mgr.call("_take", it, true)
	print("[dir] 背包里 ", (mgr.get("bag") as Array).size(), " 件")
	_ui(true)
	await _wait(0.4)
	_begin("bag")
	await _wait(0.5)
	await _tap("bag", 0.06)
	await _wait(3.2)
	_end()
	await _tap("bag", 0.06)


func _c_extract() -> void:
	var e := {}
	for g: Dictionary in mgr.get("_extracts"):
		if str(g.get("name", "")).contains("鸟居"):
			e = g
	if e.is_empty():
		e = (mgr.get("_extracts") as Array)[0]
	print("[dir] 传送阵 ", e.get("name"), " ", e.get("pos"), " 亮 ", e.get("active"))
	if not bool(e["active"]):
		mgr.call("_set_extract_active", e, true)
	var q: Vector3 = e["pos"]
	var ax := Vector3(0.0, 0.0, -1.0)
	_put(q - ax * 11.0, ax)
	_ui(true)
	await _wait(2.5)
	_put(q - ax * 11.0, ax)
	_ax = ax.rotated(Vector3.UP, deg_to_rad(22.0))
	_mode = "solo"      # 机位放在柱子圈外面，对着两根柱子中间
	_dist = 13.0
	_rise = 1.0
	await _wait(0.3)
	_begin("extract")
	_act("move_forward", true)
	await _until(func() -> bool: return Vector2(p.global_position.x - q.x, p.global_position.z - q.z).length() < 1.2, 3.0)
	_act("move_forward", false)
	await _until(func() -> bool: return float(mgr.get("extract_k")) > 0.9, 8.0)
	_end()
	_put(q - ax * 30.0, ax)


func _c_scan() -> void:
	var s := _near_site("jar")
	var q: Vector3 = s["pos"]
	var ax := Vector3(0.2, 0.0, -1.0).normalized()
	_put(q - ax * 15.0, ax)
	mob = _spawn("city_rune", q - ax * 4.0 + Vector3(5.0, 0.0, 0.0), 3.0)
	_ui(true)
	await _wait(1.2)
	cam.snap(cam.yaw, -0.2, 7.5)
	await _wait(0.3)
	_begin("scan")
	await _wait(0.5)
	print("[dir] 扫描 ", (mgr.get("shenshi") as Node).call("scan"))
	await _wait(3.8)
	_end()


func _c_car() -> void:
	var at := Vector3(-560.0, 0.0, -560.0)
	var sp: Vector3 = lv.call("spawn_point")
	at = sp
	var yaw := float(lv.call("spawn_yaw"))
	var ax := Vector3(-sin(yaw), 0.0, -cos(yaw))
	_put(at, ax)
	_ui(true)
	await _wait(2.0)
	var vh: Node = m.get("_veh")
	_begin("car")
	await _wait(0.4)
	print("[dir] 放车 「", vh.call("park", "cat", 0), "」")
	await _wait(1.0)
	await _tap("fly", 0.08)
	await _wait(0.9)
	_act("move_forward", true)
	await _wait(1.2)
	_act("jump", true)
	await _wait(1.6)
	_act("move_left", true)
	_act("sprint", true)
	await _wait(0.9)
	_act("sprint", false)
	_act("move_left", false)
	await _wait(0.2)
	_end()
	for a: String in ["jump", "move_forward"]:
		_act(a, false)
	print("[dir] 在开 ", vh.get("driving"))
	await _tap("fly", 0.08)


## 从远处朝亮着的传送阵跑过去：看得见光柱和小地图上的门
func _c_gates() -> void:
	var q := _gate()
	var ax := Vector3(0.0, 0.0, -1.0)
	_put(q - ax * 40.0, ax)
	_ui(true)
	await _wait(2.5)
	_put(q - ax * 40.0, ax)
	cam.snap(cam.yaw + 0.12, -0.05, 6.5)
	await _wait(0.3)
	_begin("gates")
	_act("move_forward", true)
	_act("sprint", true)
	await _wait(3.6)
	_end()


func _gate() -> Vector3:
	var e := {}
	for g: Dictionary in mgr.get("_extracts"):
		if str(g.get("name", "")).contains("鸟居"):
			e = g
	if e.is_empty():
		e = (mgr.get("_extracts") as Array)[0]
	if not bool(e["active"]):
		mgr.call("_set_extract_active", e, true)
	return e["pos"]


## 往市中心的路口跑，前面站着一群强怪
func _c_danger() -> void:
	var sp: Vector3 = lv.call("spawn_point")
	var ax := Vector3(-sp.x, 0.0, -sp.z).normalized()
	_put(sp, ax)
	var side := Vector3(-ax.z, 0.0, ax.x)
	var ids := ["city_apostle", "city_rune", "city_apostle", "city_crystal", "city_rune"]
	for i in ids.size():
		_spawn(ids[i], sp + ax * (17.0 + 2.5 * float(i % 2)) + side * (float(i) - 2.0) * 3.6, 40.0, i == 2)
	_ui(false)
	_mode = "solo"
	_dist = 5.6
	await _wait(1.5)
	_begin("danger")
	_act("move_forward", true)
	await _wait(1.6)
	_act("move_forward", false)
	await _wait(2.4)
	_end()


## 换一枚凡阶传承变身放招（和化龙那段区分开）
func _c_inherit_use() -> void:
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	store.call("grant", "lihuo_hulu", 6, 4, true)
	print("[dir] 换本命：", store.call("bind", "lihuo_hulu", true), " → ", store.call("bound_id"))
	_put(STREET)
	mob = _spawn("city_apostle", STREET + Vector3(0.0, 0.0, -8.0), 40.0, true)
	_ui(false)
	await _wait(0.8)
	var fr: Node = p.fruit
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	_begin("inherit_use")
	await _wait(0.2)
	if not bool(fr.call("_begin_eat", false)):
		print("[dir] 没变成")
	await _wait(2.0)
	for a: String in ["air_shot", "skill_next"]:
		await _tap(a, 0.1)
		await _wait(1.6)
	_end()


## 备战的装备屏：挑一件比身上好的穿上。穿戴要账号，这一段绑一份假的，录完就摘
func _c_gear() -> void:
	var f: Object = (load("res://_tasks/metro/fake_acct.gd") as GDScript).new()
	f.call("rich")
	f.call("bind")
	var ui: Control = (load("res://scripts/loadout/lo_page.gd") as GDScript).new()
	(m.get("level_ui") as Node).add_child(ui)
	ui.call("_set_tab", "gear")
	await _wait(1.6)
	var pane: Object = ui.call("pane")
	_begin("gear")
	await _wait(0.8)
	pane.call("tap", "s:watch", Vector2.ZERO)
	await _wait(1.0)
	pane.call("_tap_tile", 1)
	await _wait(1.0)
	pane.call("tap", "wear", Vector2.ZERO)
	await _wait(1.8)
	_end()
	ui.queue_free()
	f.call("unbind")
	get_tree().paused = false


## 抽传承：来一次十连
func _c_inherit() -> void:
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	store.call("apply_cmdline", PackedStringArray(["--inherit-draws=10"]))
	var page: Control = (load("res://scripts/inherit/inherit_ui.gd") as GDScript).call("open", m.get("level_ui"))
	await _wait(2.5)
	var pg: Node = page.get("page")
	_begin("inherit")
	await _wait(0.5)
	pg.call("go", 10)
	await _wait(7.0)
	_end()
	page.queue_free()
	get_tree().paused = false
