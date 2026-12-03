extends "res://_tasks/promo/shots/g_lib.gd"
## 斗法：主城东擂台上空，和 AI 陪练互丢法术——弹幕对撞 / 化巨压制 / 冰冻敌剑 / 破法弹反 / 自由对打

var foe: Node3D
var ai: Node
var guard: Node
var aig: Node
var clash: Node
var FjClash: GDScript
const GAP := 20.0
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

	# 1 弹幕对撞：两边一轮接一轮对射，半路撞成一片
	await duel_reset(["tri", "sword", "tri", "sword", "tri", "ice"], ["tri", "sword", "tri", "ice", "tri", "sword"])
	cam_move(V(mid - 3.0, 15.0, ALT + 1.2, mid, 0.0, ALT + 0.8, 50.0), V(mid + 2.0, 12.5, ALT + 0.4, mid, 0.0, ALT + 0.9, 48.0), 6.5, "io")
	await frames(4)
	clip("g_duel_barrage")
	await wait(0.5)
	for i in 9:
		cast()
		ai_cast()
		await wait(0.55)
	await wait(1.2)
	clip_end()
	say("clashes=%d" % int(clash.get("clashes")))

	# 2 同上，从主角肩后看弹幕迎面飞来
	await duel_reset(["tri", "sword", "tri", "sword", "tri", "ice"], ["tri", "sword", "tri", "ice", "tri", "sword"])
	cam_move(V(-4.2, 1.9, ALT + 1.5, GAP, -0.6, ALT + 0.6, 56.0), V(-3.2, 1.5, ALT + 1.1, GAP, -0.4, ALT + 0.8, 52.0), 5.5, "io")
	await frames(4)
	clip("g_duel_barrage_ots")
	await wait(0.4)
	for i in 8:
		cast()
		ai_cast()
		await wait(0.55)
	await wait(1.0)
	clip_end()

	# 3 化巨压制：巨剑撞碎对面的小剑接着打中
	await duel_reset(["sword", "sword", "sword"], ["giant", "sword"])
	cam_move(V(mid - 5.0, 9.0, ALT + 0.2, mid + 1.0, 0.0, ALT + 0.8, 50.0), V(mid + 3.0, 8.0, ALT + 0.3, mid + 5.0, 0.0, ALT + 0.8, 50.0), 2.4, "io")
	await frames(4)
	clip("g_duel_giant")
	await wait(0.3)
	cast()
	await wait(0.12)
	ai_cast()
	await wait(2.4)
	clip_end()

	# 4 冰锥冻住敌剑：剑结冰坠地
	await duel_reset(["sword", "sword", "sword"], ["ice"])
	cam_move(V(mid - 2.0, 7.5, ALT - 0.6, mid, 0.0, ALT + 0.4, 46.0), V(mid + 1.0, 6.5, ALT - 0.8, mid + 1.0, 0.0, ALT + 0.2, 46.0), 2.4, "io")
	await frames(4)
	clip("g_duel_freeze")
	await wait(0.3)
	cast()
	ai_cast()
	await wait(2.4)
	clip_end()

	# 5 破法弹反：巨剑到身前一瞬按「御」弹回去（弹反前后放慢）
	await duel_reset(["giant", "sword", "giant", "sword"], ["sword"])
	cam_move(V(4.6, 3.0, ALT + 0.2, 0.0, 0.0, ALT + 1.0, 50.0), V(3.6, 3.6, ALT + 0.4, 0.4, 0.0, ALT + 1.0, 46.0), 3.2, "out")
	await frames(4)
	clip("g_duel_parry")
	await wait(0.4)
	var p0 := int(guard.get("parried"))
	ai_cast()
	var pressed := false
	var n := 0
	while n < 150:
		await process_frame
		n += 1
		if pressed:
			continue
		for v: Variant in FjClash.call("live"):
			if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(player.call("center")) < 4.4:
				guard.call("press")
				pressed = true
				Engine.time_scale = 0.3
				break
	Engine.time_scale = 1.0
	await wait(1.6)
	clip_end()
	say("parried=%d" % (int(guard.get("parried")) - p0))

	# 6 弹反 · 侧面全景（看剑掉头飞回去）
	await duel_reset(["giant", "sword", "giant", "sword"], ["sword"])
	cam_move(V(2.0, 10.0, ALT + 0.6, mid - 3.0, 0.0, ALT + 0.8, 52.0), V(5.0, 11.0, ALT + 0.8, mid, 0.0, ALT + 0.8, 52.0), 3.4, "io")
	await frames(4)
	clip("g_duel_parry_side")
	await wait(0.4)
	ai_cast()
	pressed = false
	n = 0
	while n < 200:
		await process_frame
		n += 1
		if pressed:
			continue
		for v: Variant in FjClash.call("live"):
			if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(player.call("center")) < 4.4:
				guard.call("press")
				pressed = true
				break
	await wait(0.4)
	clip_end()

	# 7 自由对打：AI 全开（出手 / 对射 / 破法 / 闪躲），主角能放就放
	await duel_reset([], ["tri", "sword", "ice", "giant", "sword", "sky", "tri", "ice"])
	ai.set("force_chain", [])
	ai.call("reload")
	aig.set("force", "")
	foe.set("ai_enabled", true)
	cam_fn(func(t: float) -> Dictionary:
		var a: Vector3 = player.call("center")
		var b := foe_c()
		var c := (a + b) * 0.5
		var d := maxf(a.distance_to(b), 8.0)
		var ax := (b - a)
		ax.y = 0.0
		ax = ax.normalized() if ax.length() > 0.1 else F
		var side := ax.cross(Vector3.UP).normalized()
		var yaw := 0.35 * sin(t * 0.35)
		return {"pos": c + side.rotated(Vector3.UP, yaw) * (d * 0.75 + 6.0) + Vector3(0.0, 1.6 + 0.6 * sin(t * 0.5), 0.0), "look": c + Vector3(0.0, 0.4, 0.0), "fov": 52.0})
	await frames(4)
	clip("g_duel_free")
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
