extends "res://_tasks/promo/promo_base.gd"
## 法诀线公用：法诀页的开页 / 假指针（点、拖）、战斗镜头里摆木桩 / 设诀链 / 出手。

var FjStore: GDScript
var FjDefs: GDScript
var FjChill: GDScript
var FjElem: GDScript
var page: Control
var _cur: Control
var _cur_layer: CanvasLayer
var cur_p := Vector2(800, 450)      # 假指针（设计稿坐标 1600×900）
var cur_down := 0.0
var cur_a := 0.0
var dummies: Array = []


func fj_init(own_all := true) -> void:
	FjStore = load("res://scripts/fajue/fj_store.gd")
	FjDefs = load("res://scripts/fajue/fj_defs.gd")
	FjChill = load("res://scripts/fajue/fj_chill.gd")
	FjElem = load("res://scripts/fajue/fj_elem.gd")
	FjStore.call("set_own_all", own_all)


# ------------------------------------------------------------------ 法诀页

func open_page() -> Control:
	hud.call("_open_fajue")
	await frames(2)
	page = null
	for c: Node in (m.get("level_ui") as Node).get_children():
		if c is Control and c.get_script() != null and str((c.get_script() as Script).resource_path).ends_with("fj_page.gd"):
			page = c
	if page == null:
		say("FAIL 没开出法诀页")
		return null
	_cur_layer = CanvasLayer.new()
	_cur_layer.layer = 120
	_cur_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(_cur_layer)
	_cur = Control.new()
	_cur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cur.draw.connect(_draw_cur)
	_cur_layer.add_child(_cur)
	return page


func _d2s(p: Vector2) -> Vector2:
	return (page.get("_off") as Vector2) + p * float(page.get("_k"))


func _draw_cur() -> void:
	if page == null or not is_instance_valid(page) or cur_a <= 0.01:
		return
	var k := float(page.get("_k"))
	var c := _d2s(cur_p)
	var r := (15.0 - 4.0 * cur_down) * k
	_cur.draw_circle(c, r + 5.0 * k, Color(0.0, 0.0, 0.0, 0.16 * cur_a))
	_cur.draw_circle(c, r, Color(1.0, 0.93, 0.72, (0.22 + 0.3 * cur_down) * cur_a))
	_cur.draw_arc(c, r, 0.0, TAU, 40, Color(1.0, 0.9, 0.62, 0.95 * cur_a), 2.4 * k, true)
	_cur.draw_circle(c, 3.2 * k, Color(1.0, 0.97, 0.88, cur_a))


func _cur_frame() -> void:
	if _cur != null and is_instance_valid(_cur):
		_cur.queue_redraw()
	await process_frame


## 假指针滑到某处
func cur_to(p: Vector2, dur := 0.32) -> void:
	var a := cur_p
	var n := maxi(int(dur * FPS), 1)
	for i in n:
		var u := ease_io(float(i + 1) / float(n))
		cur_p = a.lerp(p, u)
		cur_a = minf(cur_a + 0.12, 1.0)
		await _cur_frame()


func cur_hide() -> void:
	for i in 14:
		cur_a = maxf(cur_a - 0.08, 0.0)
		await _cur_frame()


## 点一下
func tap(p: Vector2, glide := 0.32) -> void:
	await cur_to(p, glide)
	cur_down = 1.0
	page.call("_press", p)
	for i in 5:
		await _cur_frame()
	page.call("_release", p)
	for i in 6:
		cur_down = maxf(cur_down - 0.2, 0.0)
		await _cur_frame()


## 从 a 拖到 b（托盘 → 诀位）
func drag(a: Vector2, b: Vector2, dur := 0.5, glide := 0.34) -> void:
	await cur_to(a, glide)
	cur_down = 1.0
	page.call("_press", a)
	for i in 5:
		await _cur_frame()
	var n := maxi(int(dur * FPS), 2)
	for i in n:
		var u := ease_io(float(i + 1) / float(n))
		var p := a.lerp(b, u) + Vector2(0.0, -34.0 * sin(u * PI))
		var d: Dictionary = page.get("_drag")
		if d.is_empty():
			break
		d["pos"] = p
		d["moved"] = true
		page.set("_hover_slot", int(page.call("_slot_at", p)))
		cur_p = p
		await _cur_frame()
	for i in 4:
		await _cur_frame()
	page.call("_release", b)
	page.set("_hover_slot", -1)
	for i in 6:
		cur_down = maxf(cur_down - 0.2, 0.0)
		await _cur_frame()


func tray(id: String) -> Vector2:
	var j := (page.get("_tray_ids") as Array).find(id)
	return page.call("_tray_c", j)


func slot(i: int) -> Vector2:
	return page.call("_slot_c", i)


## 页签：0 法诀 / 1 灵纹 / 2 心法（界面上从上到下的顺序）
func tab_c(k: int) -> Vector2:
	return (page.call("_tab_rect", k) as Rect2).get_center()


# ------------------------------------------------------------------ 战斗

func fj() -> Node:
	return player.get("fajue")


## 换诀链（不写存档）并回满灵力
func set_chain(chain: Array, xinfa: Array = []) -> void:
	FjStore.call("force", chain, maxi(chain.size(), 3))
	FjStore.call("force_xinfa", xinfa)
	fj().call("reload")
	fj().set("cd", 0.0)
	player.set("mp", player.call("mp_max"))


## 按一下「诀」
func cast() -> void:
	fj().set("cd", 0.0)
	player.set("mp", player.call("mp_max"))
	var e := InputEventAction.new()
	e.action = "fajue"
	e.pressed = true
	e.strength = 1.0
	e.device = 29
	Input.parse_input_event(e)
	var e2 := InputEventAction.new()
	e2.action = "fajue"
	e2.pressed = false
	e2.device = 29
	Input.parse_input_event(e2)


func clear_status() -> void:
	FjChill.call("clear_all")
	FjElem.call("clear_all")


## 摆木桩：pts = 世界坐标数组；host = 挂在哪个节点下。air = 浮空桩
func spawn_dummies(host: Node, pts: Array, air := false) -> void:
	for p: Vector3 in pts:
		var d: Node3D = (load("res://scripts/enemy_dummy.gd") as GDScript).new()
		d.set("kind", 1 if air else 0)
		d.set("max_hp", 1000000.0)
		d.set("hp", 1000000.0)
		host.add_child(d)
		d.global_position = p
		d.set("home", p)
		dummies.append(d)


func reset_dummies() -> void:
	for d: Node3D in dummies:
		if not is_instance_valid(d):
			continue
		d.global_position = d.get("home")
		d.set("hp", d.get("max_hp"))
		d.set("alive", true)
		d.set("_kv", Vector3.ZERO)
		d.set("_koff", Vector3.ZERO)


# ------------------------------------------------------------------ 大世界里的摆场

var lv: Node                 # 关卡（木兰草原）
var raid: Node               # raid_manager
var P := Vector3.ZERO        # 这一场主角站的位置
var F := Vector3.FORWARD     # 这一场主角面朝的方向（水平单位向量）
var S := Vector3.RIGHT       # F 的右手边
var god := true              # 主角不掉血、不被打断
var mobs: Array = []
var mob_spd := -1.0          # ≥ 0 = 之后摆的怪统一用这个移速（压慢了好构图）


func _process(delta: float) -> bool:
	if god and player != null and is_instance_valid(player):
		player.call("set_invuln", 1.0)
		var ml: Variant = player.get("melee")
		if ml != null:
			ml.set("hp", 100.0)
	return super._process(delta)


func gy(x: float, z: float) -> float:
	if lv != null and is_instance_valid(lv):
		return float(lv.call("ground", x, z))
	var hub: Variant = m.get("hub")
	return float(hub.call("ground", x, z)) if hub != null else 0.0


## 进木兰草原，关掉固定刷怪点（场上的怪都由镜头脚本摆）
func world_begin(realm := 7) -> void:
	set_realm(realm)
	lv = await enter_level("mulan")
	raid = lv.get("raid")
	var camps: Variant = raid.get("camps")
	if camps != null:
		camps.set("on", false)
	ui_hide()
	await wait(0.5)


## 在 c 附近找空旷的平地：half 米见方里地面高差小、没有实心方块（墙 / 树 / 屋子）。返回按「离 c 近」排的候选中心
func find_sites(c: Vector3, rmin: float, rmax: float, half := 22.0, want := 6) -> Array:
	var world: Variant = lv.get("world")
	var out: Array = []
	var r := rmin
	while r <= rmax and out.size() < want:
		for ai in 20:
			var a := TAU * float(ai) / 20.0 + r * 0.01
			var x := c.x + cos(a) * r
			var z := c.z + sin(a) * r
			var lo := INF
			var hi := -INF
			var solid := false
			var gx := -half
			while gx <= half and not solid:
				var gz := -half
				while gz <= half:
					var h := gy(x + gx, z + gz)
					lo = minf(lo, h)
					hi = maxf(hi, h)
					if world != null and bool(world.call("solid_any", x + gx, z + gz, 2.5)):
						solid = true
						break
					gz += 4.0
				gx += 4.0
			if solid or hi - lo > 1.1:
				continue
			var ok := true
			for o: Vector3 in out:
				if o.distance_to(Vector3(x, o.y, z)) < half * 2.0:
					ok = false
			if ok:
				out.append(Vector3(x, gy(x, z), z))
				say("site %d: (%.0f, %.1f, %.0f) r=%.0f 高差 %.1f" % [out.size() - 1, x, gy(x, z), z, r, hi - lo])
		r += 16.0
	return out


func find_flat(c: Vector3, rmin: float, rmax: float, half := 22.0) -> Vector3:
	var list := find_sites(c, rmin, rmax, half, 1)
	return list[0] if not list.is_empty() else c


## 定这一场的原点和朝向（yaw：0 = 朝北 −Z），主角站过去
func site(pos: Vector3, yaw: float) -> void:
	P = Vector3(pos.x, gy(pos.x, pos.z), pos.z)
	F = Vector3(-sin(yaw), 0.0, -cos(yaw))
	S = F.cross(Vector3.UP).normalized()
	home()


func home() -> void:
	player.call("force_ground")
	player.global_position = P + Vector3(0.0, 0.05, 0.0)
	player.set("velocity", Vector3.ZERO)
	var yaw := atan2(-F.x, -F.z)
	player.call("face_now", yaw)
	cam.set("yaw", yaw)
	cam.set("pitch", -0.2)
	player.set("mp", player.call("mp_max"))


## 场内坐标 → 世界坐标：f 往前、s 往右、h 离地高度（按该处地面算）；abs_h = true 时 h 相对 P 的高度
func W3(f: float, s: float, h: float, abs_h := false) -> Vector3:
	var p := P + F * f + S * s
	p.y = (P.y if abs_h else gy(p.x, p.z)) + h
	return p


func clear_mobs() -> void:
	for mm: Variant in mobs:
		if is_instance_valid(mm):
			(mm as Node).queue_free()
	mobs.clear()
	if raid != null and is_instance_valid(raid):
		for mm: Variant in (raid.get("_mobs") as Array):
			if is_instance_valid(mm) and (mm as Node3D).global_position.distance_to(P) < 120.0:
				(mm as Node).queue_free()
	if raid != null and is_instance_valid(raid):
		var pk: Array = raid.get("_pickups")
		for it: Variant in pk:
			if is_instance_valid(it):
				(it as Node).queue_free()
		pk.clear()
	for v: Variant in (load("res://scripts/fajue/fj_clash.gd") as GDScript).call("live"):
		if is_instance_valid(v):
			(v as Node).queue_free()
	clear_status()


## 摆一只怪：def 序号（0 妖狼 1 噬金虫 2 傀儡 4 毒蝎 6 阴冥兽 8 裂风兽；10 起是首领），场内坐标
func mob(def_idx: int, f: float, s: float, hp_k := 1.0, elite := false, hold := true) -> Node3D:
	var p := W3(f, s, 0.0)
	var mm: Node3D = raid.call("_spawn_mob", def_idx, 0, p, elite, 1, hp_k)
	mobs.append(mm)
	if hp_k >= 1000.0:
		# 大于一千 = 直接给气血的绝对值（大乘一柄飞剑约三千万）
		mm.set("hp_max", hp_k)
		mm.set("hp", hp_k)
	if hold:
		# 定在原地当靶子：不追、不扑、不出手（受击 / 冻结 / 死亡表现照常）
		mm.set("_spd", 0.0)
		mm.set("_cd", 99.0)
		mm.set("_slam_cd", 99.0)
	elif mob_spd >= 0.0:
		mm.set("_spd", mob_spd)
	return mm


## 一群：n 只，中心在前方 f 米，散开 spread 米
func pack(n: int, f: float, spread: float, defs: Array, hp_k := 1.0, hold := true) -> void:
	for i in n:
		var a := float(i) * 2.399963
		var r := spread * sqrt((float(i) + 0.5) / float(n))
		mob(int(defs[i % defs.size()]), f + sin(a) * r, cos(a) * r, hp_k, false, hold)


## 机位（场内坐标）
func V(f: float, s: float, h: float, lf: float, ls: float, lh: float, fov := 50.0) -> Dictionary:
	return {"pos": W3(f, s, h, true), "look": W3(lf, ls, lh, true), "fov": fov}
