extends "res://_tasks/promo/shots/d_common.gd"
## 打野怪（地面近战）：炼气期在木兰草原的台地上砍一群妖狼——低机位贴身环绕；再来一段带界面的
## 用法：rec.py d_pve0 [-- --x= --z= --realm=0 --hero=canghong]

var site := Vector3(115, 0, -172)
var hero_id := "canghong"
var realm_i := 0


## 地面近战的假玩家：朝最近的怪走、够得着就砍
func melee_bot(list: Array, secs: float) -> void:
	var t := 0.0
	var next := 0.0
	var mel: Node = player.get("melee")
	while t < secs:
		var tg := nearest(list)
		if tg == null:
			break
		var d := tg.global_position - player.global_position
		d.y = 0.0
		var yaw := atan2(-d.x, -d.z)
		cam.set("yaw", yaw)
		if d.length() > 2.6:
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
			player.call("face_now", yaw)
			if t >= next:
				mel.call("press_attack")
				next = t + 0.28
		await process_frame
		t += 1.0 / FPS
	Input.action_release("move_forward")


func run() -> void:
	for a: String in args:
		if a.begins_with("--x="):
			site.x = float(a.get_slice("=", 1))
		elif a.begins_with("--z="):
			site.z = float(a.get_slice("=", 1))
		elif a.begins_with("--hero="):
			hero_id = a.get_slice("=", 1)
		elif a.begins_with("--realm="):
			realm_i = int(a.get_slice("=", 1))
	await boot_raid("mulan", realm_i, hero_id)
	god = true
	ui_hide()
	await tp(on_ground(site.x, site.z), 0.0, 3.2)
	clear_mobs()
	var p0 := player.global_position
	var pack: Array = []
	for i in 7:
		var a := -PI * 0.5 + (float(i) - 3.0) * 0.42
		var r := 9.0 + float(i % 3) * 2.0
		pack.append(spawn(0 if i % 3 != 2 else 1, p0 + Vector3(cos(a) * r, 0, sin(a) * r), i == 3, 1.0))
	await wait(0.8)
	say("mob0 hp=%.0f player realm=%s st=%s" % [float(pack[0].get("hp")), str((player.get("realm") as Dictionary).get("name", "")), str(player.get("st"))])
	# 1 对峙：狼群压过来，主角提剑迎上去（从狼群背后看）
	var c := p0 + Vector3(0, 0, -10.0)
	cam_move({"pos": c + Vector3(4.0, 0.9, -5.0), "look": p0 + Vector3(0, 1.0, 0), "fov": 44.0},
			{"pos": c + Vector3(2.5, 1.3, -3.0), "look": p0 + Vector3(0, 1.0, 0), "fov": 40.0}, 2.4)
	await frames(4)
	clip("d_pve0_face")
	for mb: Variant in pack:
		mb.call("alert")
	await wait(1.6)
	# 2 贴身低机位环绕砍杀
	melee_bot(pack, 26.0)
	await wait(0.8)
	orbit_g(player, 5.2, 4.2, 0.7, 1.5, 2.6, 0.2, 10.0, 56.0, 50.0, 1.0, "lin", 0.4)
	await wait(10.0)
	clip_end()
	say("alive left: %s" % str(nearest(pack) != null))
	# 3 带界面的真实游玩
	var pack2: Array = []
	var p1 := player.global_position
	for i in 6:
		var a2 := TAU * float(i) / 6.0
		pack2.append(spawn(0 if i % 2 == 0 else 1, p1 + Vector3(cos(a2) * 10.0, 0, sin(a2) * 10.0), false, 1.0))
	for mb: Variant in pack2:
		mb.call("alert")
	ui_show()
	cam_off(0.5)
	(cam as Node).call("snap", float(cam.get("yaw")), -0.24, 7.5)
	await wait(0.8)
	clip("d_pve0_hud")
	melee_bot(pack + pack2, 12.0)
	await wait(11.0)
	clip_end()
