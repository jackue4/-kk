extends "res://_tasks/promo/shots/g_lib.gd"
## 斗法（第二版，机位贴近、直线法术保证对撞）：主城东擂台上空，和 AI 陪练互丢法术——弹幕对撞 / 化巨压制 / 冰冻敌剑 / 破法弹反 / 自由对打

var foe: Node3D
var ai: Node
var guard: Node
var aig: Node
var clash: Node
var FjClash: GDScript
const GAP := 14.0
const ALT := 2.6


func foe_c() -> Vector3:
	return foe.call("center")


func face_foe() -> void:
	var to: Vector3 = foe_c() - (player.call("center") as Vector3)
	(player.get("air") as Object).set("face_yaw", atan2(-to.x, -to.z))


func ai_cast() -> void:
	ai.set("mp", 100.0)
	ai.set("cd", 0.0)
	ai.call("_cast", ((player.call("center") as Vector3) - foe_c()).normalized(), player)


func duel_reset(ai_chain: Array, my_chain: Array) -> void:
	for v: Variant in FjClash.call("live"):
		if is_instance_valid(v):
			(v as Node).queue_free()
	clear_status()
	await frames(8)
	player.global_position = P + Vector3(0.0, ALT, 0.0)
	player.set("velocity", Vector3.ZERO)
	foe.global_position = P + F * GAP + Vector3(0.0, ALT, 0.0)
	foe.set("home", foe.global_position)
	foe.set("hp", 1.0e6)
	face_foe()
	if not ai_chain.is_empty():
		ai.set("force_chain", ai_chain)
		ai.call("reload")
	ai.set("mp", 100.0)
	ai.set("cd", 0.0)
	set_chain(my_chain)
	await wait(0.35)


func run() -> void:
	fj_init()
	set_realm(5)
	await wait(1.0)
	ui_hide()
	var hub: Node3D = m.get("hub")
	var dn := hub.get_node_or_null("ArenaDuel")
	if dn == null:
		dn = hub.get("duel")
	if dn != null:
		(dn as Node).process_mode = Node.PROCESS_MODE_DISABLED
	FjClash = load("res://scripts/fajue/fj_clash.gd")
	# 东擂台台心 (122, ?, -28)，对决轴线南北向
	P = Vector3(122.0, 0.0, -18.0)
	P.y = gy(P.x, P.z)
	F = Vector3(0.0, 0.0, -1.0)
	S = Vector3(1.0, 0.0, 0.0)
	say("arena ground y=%.2f" % P.y)
	player.global_position = P + Vector3(0.0, 0.1, 0.0)
	player.call("face_now", 0.0)
	cam.set("yaw", 0.0)
	await wait(0.3)
	foe = (load("res://scripts/air_foe.gd") as GDScript).new()
	foe.set("player", player)
	foe.set("display_name", "陪练")
	foe.set("raid", true)
	foe.set("pro", true)
	foe.set("hostile", true)
	foe.set("look_i", int(player.get("realm_idx")))
	foe.set("style", 2)
	foe.set("hp_max", 1.0e6)
	foe.set("skill", 0.8)
	foe.set("ai_enabled", false)
	foe.set("floor_fn", Callable(self, "gy"))
	foe.position = P + F * GAP + Vector3(0.0, ALT, 0.0)
	hub.add_child(foe)
	foe.set("home", foe.global_position)
	ai = (load("res://scripts/fajue/fj_ai.gd") as GDScript).call("attach", foe)
	await wait(0.4)
	player.call("enter_air_combat")
	await wait(0.6)
	guard = fj().get("guard")
	aig = ai.get("guard")
	aig.set("force", "none")
	clash = FjClash.call("inst")
	var mid := GAP * 0.5

	var H := ALT + 1.6      # 法术往上拱着飞：对撞点比人高一截

	# 1 对撞 · 侧面中景：两边直来直去的飞剑 / 冰锥在半空一发发撞碎
	await duel_reset(["sword", "sword", "ice", "sword", "sword", "sword"], ["sword", "ice", "sword", "sword", "giant", "sword"])
	cam_move(V(mid - 1.5, 10.5, ALT + 0.2, mid, 0.0, H - 0.4, 60.0), V(mid + 1.0, 9.0, ALT - 0.2, mid, 0.0, H - 0.3, 58.0), 6.0, "io")
	await frames(4)
	clip("g_duel_clash_wide")
	await wait(0.4)
	var c0 := int(clash.get("clashes"))
	for i in 10:
		cast()
		ai_cast()
		await wait(0.5)
	await wait(1.0)
	clip_end()
	say("clash_wide clashes=%d last=%s" % [int(clash.get("clashes")) - c0, str(clash.get("last"))])

	# 2 对撞 · 贴着对撞点的近景
	await duel_reset(["sword", "sword", "ice", "sword", "sword", "sword"], ["sword", "ice", "sword", "sword", "giant", "sword"])
	cam_move(V(mid - 2.5, 4.6, ALT + 0.6, mid, 0.0, H, 56.0), V(mid + 1.5, 4.0, ALT + 0.4, mid, 0.0, H, 54.0), 5.0, "io")
	await frames(4)
	clip("g_duel_clash_close")
	await wait(0.3)
	c0 = int(clash.get("clashes"))
	for i in 9:
		cast()
		ai_cast()
		await wait(0.5)
	await wait(0.8)
	clip_end()
	say("clash_close clashes=%d" % (int(clash.get("clashes")) - c0))

	# 3 化巨压制：从对手身后看，巨剑撞碎小剑迎面砸来
	await duel_reset(["sword", "sword", "sword"], ["giant", "sword"])
	cam_move(V(GAP + 4.0, 2.6, ALT + 1.6, 2.0, 0.0, H - 0.6, 52.0), V(GAP + 3.2, 2.2, ALT + 1.3, 2.0, 0.0, H - 0.6, 50.0), 2.6, "out")
	await frames(4)
	clip("g_duel_giant")
	await wait(0.3)
	cast()
	await wait(0.12)
	ai_cast()
	await wait(2.4)
	clip_end()

	# 4 冰锥冻住敌剑：近景
	await duel_reset(["sword", "sword", "sword"], ["ice"])
	cam_move(V(mid - 1.0, 4.4, ALT + 0.2, mid, 0.0, H - 0.2, 54.0), V(mid + 1.5, 4.0, ALT - 0.2, mid + 1.0, 0.0, H - 0.8, 54.0), 2.4, "io")
	await frames(4)
	clip("g_duel_freeze")
	await wait(0.3)
	cast()
	ai_cast()
	await wait(2.4)
	clip_end()

	# 5 破法弹反 · 侧面（弹反瞬间放慢），看剑掉头飞回去打中对手
	await duel_reset(["giant", "sword", "giant", "sword"], ["sword"])
	cam_move(V(1.5, 7.0, ALT + 0.2, 3.0, 0.0, H - 0.2, 60.0), V(4.0, 8.5, ALT + 0.4, mid, 0.0, H - 0.3, 60.0), 3.6, "io")
	await frames(4)
	clip("g_duel_parry")
	await wait(0.4)
	var p0 := int(guard.get("parried"))
	ai_cast()
	var pressed := -1
	var n := 0
	while n < 240:
		await process_frame
		n += 1
		if pressed >= 0:
			if n - pressed == 40:
				Engine.time_scale = 1.0
			if n - pressed > 150:
				break
			continue
		for v: Variant in FjClash.call("live"):
			if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(player.call("center")) < 4.4:
				guard.call("press")
				pressed = n
				Engine.time_scale = 0.22
				break
	Engine.time_scale = 1.0
	clip_end()
	say("parried=%d" % (int(guard.get("parried")) - p0))

	# 6 破法弹反 · 主角正侧前近景
	await duel_reset(["giant", "sword", "giant", "sword"], ["sword"])
	cam_move(V(4.4, 4.0, ALT + 0.1, 1.6, 0.0, H - 0.1, 56.0), V(4.0, 4.6, ALT + 0.2, 1.8, 0.0, H - 0.1, 54.0), 3.0, "out")
	await frames(4)
	clip("g_duel_parry_close")
	await wait(0.4)
	ai_cast()
	pressed = -1
	n = 0
	while n < 240:
		await process_frame
		n += 1
		if pressed >= 0:
			if n - pressed == 40:
				Engine.time_scale = 1.0
			if n - pressed > 100:
				break
			continue
		for v: Variant in FjClash.call("live"):
			if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(player.call("center")) < 4.4:
				guard.call("press")
				pressed = n
				Engine.time_scale = 0.22
				break
	Engine.time_scale = 1.0
	clip_end()

	# 7 自由对打：AI 全开，镜头贴近
	await duel_reset([], ["sword", "ice", "giant", "sword", "tri", "sword", "sky", "ice"])
	ai.set("force_chain", [])
	ai.call("reload")
	aig.set("force", "")
	foe.set("ai_enabled", true)
	cam_fn(func(t: float) -> Dictionary:
		var a: Vector3 = player.call("center")
		var b := foe_c()
		var c := (a + b) * 0.5
		var d := maxf(a.distance_to(b), 5.0)
		var ax := (b - a)
		ax.y = 0.0
		ax = ax.normalized() if ax.length() > 0.1 else F
		var side := ax.cross(Vector3.UP).normalized()
		var yaw := 0.3 * sin(t * 0.4)
		return {"pos": c + side.rotated(Vector3.UP, yaw) * (d * 0.62 + 4.0) + Vector3(0.0, 0.8 + 0.5 * sin(t * 0.5), 0.0), "look": c + Vector3(0.0, 0.9, 0.0), "fov": 56.0})
	await frames(4)
	clip("g_duel_free2")
	var k := 0
	while k < 60 * 12:
		await process_frame
		k += 1
		face_foe()
		if float(fj().get("cd")) <= 0.0:
			cast()
	clip_end()
	foe.set("ai_enabled", false)
	say("free: clashes=%d ai casts=%d" % [int(clash.get("clashes")), int(ai.get("casts"))])
