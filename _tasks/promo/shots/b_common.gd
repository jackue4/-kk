extends "res://_tasks/promo/promo_base.gd"
## 修行线（b_）镜头的公共部分：大世界里的定位、藏界面、境界题字、自动渡劫。

var VfxS: GDScript
var RealmS: GDScript
var SfxS: GDScript
var banner: Control
var _hide_all := false


func libs() -> void:
	VfxS = load("res://scripts/vfx.gd")
	RealmS = load("res://scripts/realm.gd")
	SfxS = load("res://scripts/sfx.gd")
	process_frame.connect(_b_tick)


func lvl() -> Node:
	return m.get("level")


func rd() -> Node:
	return lvl().get("raid")


func gnd(x: float, z: float) -> float:
	return float(lvl().call("ground", x, z))


## 传到大世界某处的地面上（yaw 0 = 朝北 −Z），等脚下地块载好
func goto(x: float, z: float, yaw := 0.0, up := 0.0) -> void:
	player.call("force_ground")
	player.set("velocity", Vector3.ZERO)
	player.global_position = Vector3(x, gnd(x, z) + 0.2 + up, z)
	cam.call("snap", yaw, -0.18, 9.0)
	player.call("face_now", yaw)
	await lvl().call("prewarm", 8.0)
	player.global_position = Vector3(x, gnd(x, z) + 0.1 + up, z)
	await wait(0.4)


## 每帧把各层界面按住不显示（雷劫结束时 raid_manager 会直接把自己的 hud 打开，计数式的 ui_hide 管不住）
func hide_all(on := true) -> void:
	_hide_all = on
	if not on:
		for n: Node in _ui_nodes():
			n.set("visible", true)


func _ui_nodes() -> Array:
	var out: Array = []
	for k: String in ["hud", "touch"]:
		var n: Variant = m.get(k)
		if n is Node and is_instance_valid(n):
			out.append(n)
	var hp := m.get_node_or_null("HallPills")
	if hp != null:
		out.append(hp)
	var l: Variant = m.get("level")
	if l is Node and is_instance_valid(l):
		var r: Variant = (l as Node).get("raid")
		if r is Node and is_instance_valid(r):
			var h: Variant = (r as Node).get("hud")
			if h is Node and is_instance_valid(h):
				out.append(h)
	return out


func _b_tick() -> void:
	if _hide_all:
		for n: Node in _ui_nodes():
			if bool(n.get("visible")):
				n.set("visible", false)


## 自己挂一份境界题字（游戏里它在 HUD 上，藏了 HUD 就看不到）：升阶信号来了照游戏的写法题字
func banner_on() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 25
	root.add_child(layer)
	banner = (load("res://scripts/realm_banner.gd") as GDScript).new()
	layer.add_child(banner)
	player.connect("realm_ascended", func(_i: int) -> void: show_banner())


func show_banner() -> void:
	var r: Dictionary = player.get("realm")
	banner.call("show_realm", "%s期" % str(r["name"]), RealmS.call("line_color", r))


## 不走结婴过场、只放「聚气 → 破境」那一下 + 题字（炼气没有升阶可言、元婴正常游玩走过场，这两档蒙太奇里用它补齐）
func ascend_manual(idx: int) -> void:
	player.call("set_realm", idx, false)
	var r: Dictionary = player.get("realm")
	VfxS.call("realm_ascend", player.get("visual"), idx, RealmS.call("lines", r), float(r["fx"]))
	SfxS.call("play", "ascend", -3.0, 1.0 + 0.04 * idx)
	player.set("_ascend", 0.0)
	cam.call("fov_punch", -4.0)
	cam.call("add_trauma", 0.06)
	show_banner()


## 雷劫自动点（每道都压在完美区里点），直到雷劫节点没了；ui = false 时把雷劫自己的界面也藏掉（电影镜头用）
func drive_trib(tb: Node, ui := true) -> void:
	while is_instance_valid(tb):
		if not ui:
			var rt: Variant = tb.get("_root")
			if rt is Control and is_instance_valid(rt):
				(rt as Control).visible = false
		if int(tb.get("_phase")) == 1:
			var live: Array = tb.get("_live")
			for i in live.size():
				var b: Dictionary = live[i]
				var win := float(b["win"])
				var taps := int(b["taps"])
				var thr := win * 0.72 if taps == 1 else win * (0.3 + 0.2 * float(taps - int(b["left"])))
				if float(b["t"]) >= thr:
					tb.call("_tap", i)
					break
		await process_frame


func mobs_freeze(on: bool, hide := false) -> void:
	var mr: Node = rd().get("_mob_root")
	mr.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if hide:
		mr.set("visible", not on)


## 候选场地（--spot=<名>）：[x, z, 朝向]
const SPOTS := {"spawn": [6.0, 14.0, 0.5], "town": [40.0, 120.0, 0.25], "maple": [0.0, -640.0, -0.6], "maple_sect": [34.0, -990.0, 0.16],
		"cloud": [-60.0, 720.0, PI + 0.25], "cloud_sect": [-34.0, 990.0, PI - 0.14], "blood": [700.0, 60.0, -PI * 0.5 + 0.3],
		"demon": [-700.0, 60.0, PI * 0.5 + 0.3], "plain": [150.0, 130.0, 0.0], "plaza": [0.0, 0.0, 0.0]}


func arg(key: String, def := "") -> String:
	for a: String in args:
		if a.begins_with("--" + key + "="):
			return a.get_slice("=", 1)
	return def


func spot(def: String) -> Array:
	var nm := arg("spot", def)
	return SPOTS.get(nm, SPOTS[def])


static func fwd_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


static func right_of(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## 发一个动作键的按下 / 松开（device 29：输入闸放行），同时写 Input 状态（飞行读的是 Input.get_vector）
func act(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = 1.0 if pressed else 0.0
	e.device = 29
	Input.parse_input_event(e)
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


## (cx, cz) 周围 r 米内地面最高的那一点（云梦山的石峰顶）；step 米一格
func find_peak(cx: float, cz: float, r := 90.0, step := 3.0) -> Vector2:
	var best := Vector2(cx, cz)
	var bh := -1.0e9
	var x := cx - r
	while x <= cx + r:
		var z := cz - r
		while z <= cz + r:
			var h := gnd(x, z)
			if h > bh:
				bh = h
				best = Vector2(x, z)
			z += step
		x += step
	return best


## (cx, cz) 周围 search 米内找一块开阔地：need 米半径内没有登记的实心盒子（墙 / 建筑 / 石柱；树是软的查不到）、地面起伏小、不低于周围。
## 返回 [x, z]；找不到就原地
func find_open(cx: float, cz: float, search := 44.0, need := 13.0) -> Vector2:
	var w: Variant = lvl().get("world")
	var best := Vector2(cx, cz)
	var bs := 1.0e9
	var h0 := gnd(cx, cz)
	var x := cx - search
	while x <= cx + search:
		var z := cz - search
		while z <= cz + search:
			var h := gnd(x, z)
			var lo := h
			var hi := h
			for k in 8:
				var a := TAU * float(k) / 8.0
				for rr: float in [need * 0.5, need]:
					var hh := gnd(x + cos(a) * rr, z + sin(a) * rr)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var sc := (hi - lo) * 3.0 + Vector2(x - cx, z - cz).length() * 0.05 + maxf(h0 - h, 0.0) * 0.5
			if w != null and bool(w.call("solid_any", x, z, need + 3.0)):
				sc += 50.0
			if sc < bs:
				bs = sc
				best = Vector2(x, z)
			z += 4.0
		x += 4.0
	say("find_open (%.0f, %.0f) → (%.0f, %.0f) 分 %.1f 高 %.1f" % [cx, cz, best.x, best.y, bs, gnd(best.x, best.y)])
	return best
