extends "res://_tasks/promo/shots/b_common.gd"
## 每个大境界的「身份镜头」= 它那一道雷劫 + 破境题字（蒙太奇用）：
##   三九雷劫 → 筑基、金丹雷劫 → 结丹、紫霄雷劫 → 元婴、焚天火劫 → 化神、五行雷劫 → 炼虚、裂空雷劫 → 合体（九天紫金雷劫 → 大乘在 b_trib.gd）。
## 用游戏自己的渡劫镜头（开场低机位绕升 → 斜后方仰拍 → 收尾推近），雷劫界面藏掉（干净画面），题字照常。
## --set=a：炼气的起步镜头 + 1 2 3（出生广场；3 渡完直接接结婴过场和全屏播报）；--set=b：4 5 6（黄枫谷 / 云梦山 / 血色禁地各一道，--roam=0 则都在广场）。
## 片段 b_trial_0（炼气）、b_trial_<N>（雷劫全程到题字）、b_trial_3_cine。

func run() -> void:
	libs()
	var set_b := arg("set", "a") == "b"
	set_realm(3 if set_b else 0)
	await enter_level("mulan")
	var sp := spot("plaza")
	var yaw := float(sp[2])
	await goto(float(sp[0]), float(sp[1]), yaw)
	hide_all()
	banner_on()
	if set_b:
		# 野外：怪藏起来、主角不吃伤害（雷劫结束后 raid_manager 会把怪解冻）
		(rd().get("_mob_root") as Node).set("visible", false)
		player.call("set_invuln", 900.0)
	var f := fwd_of(yaw)
	var s := right_of(yaw)
	var Cine: GDScript = load("res://scripts/yuanying_cine.gd")
	var base: Vector3 = player.global_position
	if not set_b:
		# 炼气：还没有雷劫可渡——灵气自脚下上涌，题「炼气期」。正面低机位，人在左、题字在右
		mobs_freeze(true, true)
		var p := base
		cam_move({"pos": p + f * 4.9 - s * 1.4 + Vector3(0, 0.7, 0), "look": p - s * 1.7 + Vector3(0, 1.2, 0), "fov": 42.0},
				{"pos": p + f * 4.2 - s * 1.3 + Vector3(0, 0.7, 0), "look": p - s * 1.5 + Vector3(0, 1.35, 0), "fov": 42.0}, 4.2, "out")
		await frames(4)
		clip("b_trial_0")
		await wait(0.5)
		ascend_manual(0)
		await wait(3.8)
		clip_end()
		cam_off()
		mobs_freeze(false, true)
		await wait(0.5)
	# 后半三道劫各换一个地方渡（修到哪儿走到哪儿）：化神在黄枫谷、炼虚在云梦山、合体在血色禁地
	var where := {4: "maple_sect", 5: "cloud", 6: "blood"}
	var only := arg("only", "")
	var sfx := arg("sfx", "")
	for to: int in ([4, 5, 6] if set_b else [1, 2, 3]):
		if only != "" and not only.split(",").has(str(to)):
			continue
		player.call("set_realm", to - 1, false)
		if set_b and arg("roam", "1") == "1":
			var w: Array = SPOTS[where[to]]
			yaw = float(w[2])
			cam_off()
			await goto(float(w[0]), float(w[1]), yaw)
			var o := find_open(float(w[0]), float(w[1]))
			if arg("shift", "0") == "1":
				# 第一遍的位置近处有树挡在渡劫机位前：往前挪十来米（树落到镜头身后）
				var sh := fwd_of(yaw) * 11.0 - right_of(yaw) * 3.0
				o += Vector2(sh.x, sh.z)
			await goto(o.x, o.y, yaw)
			base = player.global_position
		player.call("force_ground")
		player.global_position = base
		player.set("velocity", Vector3.ZERO)
		player.call("face_now", yaw)
		cam.call("snap", yaw, -0.15, 6.5)
		await wait(1.2)
		clip("b_trial_%d%s" % [to, sfx])
		await wait(0.4)
		rd().call("gm_tribulation", to)
		await wait_until(func() -> bool: return bool(rd().call("trib_active")), 5.0)
		var tb: Node = rd().get("_trib")
		drive_trib(tb, false)
		await wait_until(func() -> bool: return not bool(rd().get("_in_trib")), 60.0)
		say("劫 %d 完：境界 %d" % [to, int(player.get("realm_idx"))])
		if to == 3:
			await wait_until(func() -> bool: return Cine.get("playing") != null, 5.0)
			clip("b_trial_3_cine")
			await wait_until(func() -> bool: return Cine.get("playing") == null, 40.0)
			await wait(5.5)
		else:
			await wait(3.4)
		clip_end()
		await wait(1.0)
