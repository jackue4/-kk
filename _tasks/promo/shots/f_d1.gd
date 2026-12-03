extends "res://_tasks/promo/shots/f_lib.gd"
## 化龙 · 大世界 PvE（木兰草原，对野怪）：登场演出 → 龙息扫一群 → 龙爪 → 摆尾 → 召出飞龙自己打。

var f := Vector3.FORWARD
var side := Vector3.RIGHT
var sun := Vector3.RIGHT

func run() -> void:
	lib_init()
	var fld: Dictionary = await open_field(4, 0)
	ui_hide()
	f = fld["f"]
	side = fld["side"]
	sun = fld["sun"]
	var mgr = fld["mgr"]
	var base: Vector3 = fld["base"]
	inh_set(HUALONG, 30, 4)
	await wait(0.5)
	stand(base, f)
	await wait(0.8)
	# ---- 环视一圈看场地（只为挑机位，不进成片）----
	cam_orbit(base + Vector3(0, 1.0, 0), 14.0, 14.0, 5.0, 5.0, 0.0, TAU, 4.0, 60.0, 60.0, 0.0, "lin")
	await frames(4)
	clip("f_d1_site")
	await wait(4.0)
	clip_end()
	# ---- 登场（游戏自己的镜头）----
	var pk := spawn_mobs(mgr, base + f * 17.0, 6, 0, 5.0, 300.0)
	stand(base, f)
	cam_off()
	await wait(0.6)
	clip("f_d_eat")
	await wait(0.5)
	var ok := eat()
	say("eat=%s kit=%s" % [str(ok), str(P.kit.name)])
	await wait(4.4)
	clip_end()
	# ---- 龙息：顺光侧前低机位，一群怪冲过来被火流扫 ----
	clear_mobs(mgr)
	cds_clear()
	stand(base, f)
	await wait(0.3)
	pk = spawn_mobs(mgr, base + f * 20.0, 7, 1, 5.0, 300.0)
	var pc: Vector3 = P.global_position
	cam_move({"pos": pc + sun * 6.5 - f * 3.5 + Vector3(0, 0.3, 0), "look": pc + f * 7.0 + Vector3(0, 1.5, 0), "fov": 55.0},
			{"pos": pc + sun * 8.5 + f * 2.0 + Vector3(0, 1.0, 0), "look": pc + f * 9.0 + Vector3(0, 1.2, 0), "fov": 52.0}, 4.5)
	await frames(4)
	clip("f_d_breath_side")
	await wait(0.5)
	act("air_shot", true)
	await frames(3)
	say("e_down=%s breath=%s move=%s" % [str(P.kit.get("_e_down")), str(P.kit.call("breath_on")), str(P.air.move_id)])
	await wait(2.6)
	kill_mobs(pk)
	await wait(0.5)
	act("air_shot", false)
	await wait(1.4)
	clip_end()
	# ---- 龙息第二机位：怪群身后看火流迎面喷来 ----
	clear_mobs(mgr)
	cds_clear()
	stand(base, f)
	await wait(0.3)
	pk = spawn_mobs(mgr, base + f * 19.0, 7, 0, 4.5, 300.0, 11)
	pc = P.global_position
	cam_move({"pos": pc + f * 27.0 - sun * 2.0 + Vector3(0, 1.0, 0), "look": pc + Vector3(0, 1.6, 0), "fov": 50.0},
			{"pos": pc + f * 24.0 - sun * 1.0 + Vector3(0, 1.6, 0), "look": pc + Vector3(0, 1.6, 0), "fov": 46.0}, 4.0)
	await frames(4)
	clip("f_d_breath_front")
	await wait(0.5)
	act("air_shot", true)
	await wait(2.6)
	kill_mobs(pk)
	await wait(0.4)
	act("air_shot", false)
	await wait(1.2)
	clip_end()
	# ---- 龙爪：瞬身突进撕三道 + 上撩 ----
	clear_mobs(mgr)
	cds_clear()
	stand(base, f)
	pk = spawn_mobs(mgr, base + f * 11.0, 4, 1, 2.2, 300.0, 5)
	await wait(0.5)
	P.air.target = pk[0]
	pc = P.global_position
	cam_fix(pc + f * 15.5 + sun * 6.0 + Vector3(0, 0.7, 0), pc + f * 9.0 + Vector3(0, 2.2, 0), 55.0)
	await frames(4)
	clip("f_d_claw")
	await wait(0.4)
	skill(1)
	await wait(0.34)
	skill(1)
	await wait(0.9)
	kill_mobs(pk)
	await wait(1.4)
	clip_end()
	# ---- 摆尾：斜俯视环绕 ----
	clear_mobs(mgr)
	cds_clear()
	stand(base, f)
	pk = spawn_mobs(mgr, base, 7, 0, 5.0, 300.0, 3)
	await wait(0.9)
	cam_orbit(P, 12.0, 9.5, 7.0, 4.5, yaw_of(sun) + PI - 0.5, yaw_of(sun) + PI + 0.4, 3.0, 55.0, 52.0, 0.8)
	await frames(4)
	clip("f_d_tail")
	await wait(0.4)
	skill(2)
	await wait(0.55)
	kill_mobs(pk)
	await wait(2.0)
	clip_end()
	# ---- 召龙：身后斜侧远景，飞龙窜出来自己追着怪打 ----
	clear_mobs(mgr)
	cds_clear()
	stand(base, f)
	pk = spawn_mobs(mgr, base + f * 18.0, 6, 1, 6.0, 12.0, 9)
	await wait(0.4)
	pc = P.global_position
	cam_move({"pos": pc - f * 8.0 + sun * 4.5 + Vector3(0, 1.6, 0), "look": pc + f * 8.0 + Vector3(0, 3.5, 0), "fov": 60.0},
			{"pos": pc - f * 13.0 + sun * 9.0 + Vector3(0, 5.5, 0), "look": pc + f * 13.0 + Vector3(0, 3.0, 0), "fov": 58.0}, 7.0)
	await frames(4)
	clip("f_d_summon")
	await wait(0.4)
	skill(3)
	await wait(7.6)
	clip_end()
	say("summon=%s alive=%d" % [str(P.kit.call("summon_node")), alive_n(pk)])
