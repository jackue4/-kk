extends "res://_tasks/promo/promo_base.gd"
## 主城线 2：修炼场闭关打坐（修为上涨 → 升级）、大厅一键服丹连升（带真实 HUD）

var Prog: GDScript
var Items: GDScript

func go(pos: Vector3, yaw: float) -> void:
	player.call("force_ground")
	player.global_position = pos
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.26, 8.0)


func run() -> void:
	Prog = load("res://scripts/progression.gd")
	Items = load("res://scripts/raid_items.gd")
	var hub: Node = m.get("hub")
	var hp: Node = m.get_node("HallPills")
	await wait(1.0)
	# ================= 闭关打坐 =================
	var MED: Vector3 = hub.get("MED_POS")
	var rate: float = Prog.call("med_rate", 0)
	var need1: float = Prog.call("xp_need", 1)
	Profile.call("set_cult", 1, maxf(need1 - rate * 4.2, 0.0))
	say("med rate=%.2f need1=%.1f" % [rate, need1])
	# 走上阵台（从南边走上来，坐下时转身面朝南）
	ui_hide()
	go(MED + Vector3(0.4, 0.3, 7.5), 0.0)
	await wait(0.4)
	cam_move({"pos": MED + Vector3(4.2, 1.5, -5.5), "look": MED + Vector3(0.0, 1.0, 3.0), "fov": 46.0},
			{"pos": MED + Vector3(3.2, 1.6, -5.0), "look": MED + Vector3(0.0, 0.9, 0.5), "fov": 44.0}, 3.0)
	await frames(4)
	clip("a_med_walk")
	Input.action_press("move_forward")
	await wait_until(func() -> bool: return player.global_position.distance_to(MED) < 1.6, 2.5)
	Input.action_release("move_forward")
	say("walked to %s zone=%s" % [str(player.global_position), str(hub.call("_zone"))])
	await wait(0.35)
	hub.call("start_meditate")
	say("meditating=%s" % str(hub.get("meditating")))
	await wait(1.0)
	# 正面环绕推近：人面朝南坐着
	var c := MED + Vector3(0.0, 0.75, 0.0)
	cam_orbit(c, 8.0, 4.6, 2.4, 1.15, 0.75, -0.35, 9.0, 44.0, 40.0, 0.35, "io", 0.9)
	clip("a_med_sit")
	await wait(9.0)
	# 换个高一点的侧后机位（备选）
	cam_orbit(c, 6.0, 7.5, 3.6, 5.2, 2.3, 1.5, 5.0, 46.0, 48.0, 0.3, "io")
	await frames(4)
	clip("a_med_high")
	await wait(5.0)
	clip_end()
	hub.call("stop_meditate")
	await wait(1.2)
	# ================= 一键服丹 =================
	Profile.call("set_cult", 1, 0.0)
	var stash: Array = Profile.call("stash")
	go(Vector3(3.0, 0.1, 22.0), PI)        # 广场上，背后是灵泉和拱门
	ui_show()
	cam_off()
	await wait(0.6)
	var pp := player.global_position
	cam_move({"pos": pp + Vector3(2.2, 1.9, 8.6), "look": pp + Vector3(0.0, 2.3, 0.0), "fov": 46.0},
			{"pos": pp + Vector3(-1.0, 1.7, 7.2), "look": pp + Vector3(0.0, 2.4, 0.0), "fov": 43.0}, 8.5)
	# 先往仓库里放几摞给服丹条数个数
	var plan := [[0, 2], [1, 1], [0, 3], [2, 1], [3, 1]]      # 每一拍服的 [品质, 颗数]：Lv1 → Lv2 → Lv3 → 满
	for b: Array in plan:
		for _i in int(b[1]):
			stash.append(Items.call("rpill", 0, int(b[0])))
	await frames(4)
	clip("a_pills")
	await wait(1.2)
	for b: Array in plan:
		# 这一拍只留这一摞在仓库里（服丹条每次挑药力最大的那摞），其余先拿走、拍完放回
		var rest: Array = []
		var want := int(b[1])
		var i := stash.size() - 1
		while i >= 0:
			var it: Dictionary = stash[i]
			if str(it.get("kind", "")) == "pill":
				if int(it.get("grade", 0)) == int(b[0]) and want > 0:
					want -= 1
				else:
					rest.append(it)
					stash.remove_at(i)
			i -= 1
		var k: int = hp.call("_pick")
		if k >= 0:
			hp.call("_eat_stack", k)
		for it: Dictionary in rest:
			stash.append(it)
		say("eat %s -> %s" % [str(b), str(Profile.call("cult", 0))])
		await wait(0.7)
	await wait(2.8)
	clip_end()
	say("final cult %s  at_cap=%s" % [str(Profile.call("cult", 0)), str(Prog.call("profile_at_cap"))])
