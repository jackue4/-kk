extends "res://_tasks/promo/shots/e_cglib.gd"
## 苍鸿 · 蓄力刀光对冲：两道刀光刃口相撞 → 相持 → 黑白帧 → 炸碎。平时 / 觉醒各拍两遍（游戏自带镜头 + 侧面固定机位）

func clash(aw: bool, foe_k := 1.0) -> void:
	var air = P.air
	var kit: Node = P.kit
	air.demo_heavy("fwd", 0.75)
	await wait_until(func() -> bool: return air.state != air.A.CHARGE, 4.0)
	await wait_until(func() -> bool: return bool(air.get("_hit_done")) or air.state != air.A.ATTACK, 3.0)
	var d: Vector3 = kit.call("aim_dir", air.target)
	var from: Vector3 = P.center() + d * ((22.0 if aw else 13.0))
	var sw: Vector3 = kit.call("cs_swing", -d, "fwd")
	var col: Color = load("res://scripts/realm.gd").call("line_color", P.realm)
	kit.call("cs_wave", from, -d, sw, foe_k, aw, col, null, Callable())


func run() -> void:
	await open_world("canghong", "desert")
	var Cl: GDScript = load("res://scripts/heroes/cg_clash.gd")

	# 1 平时 · 游戏自带的对冲镜头
	await stage(16.0, true, Vector3.ZERO, 0.4)
	cam_off()
	await wait(0.9)
	clip("cg_clash_cine")
	await clash(false)
	await wait(3.2)
	clip_end()
	say("clash played=%d cine=%d" % [int(Cl.get("played")), int(Cl.get("cine_n"))])

	# 2 觉醒 · 游戏自带的对冲镜头
	await stage(6.0)
	await pre_awaken()
	await stage(26.0, true, Vector3.ZERO, 0.42)
	keep_awake(30.0)
	cam_off()
	await wait(0.9)
	clip("cg_aclash_cine")
	await clash(true)
	await wait(3.4)
	clip_end()
	say("aclash played=%d cine=%d" % [int(Cl.get("played")), int(Cl.get("cine_n"))])

	# 3 觉醒 · 侧面固定机位（不要自带镜头：先关掉演出开关）
	var AC: GDScript = load("res://scripts/awaken_cine.gd")
	AC.set("enabled", false)
	await stage(26.0, true, Vector3.ZERO, 0.42)
	keep_awake(30.0)
	cam_stage(H, T, 0.42, 15.0, 2.2, 0.42, 2.2, 52.0, 4.0, 2.0, 0.25)
	await wait(0.9)
	clip("cg_aclash_side")
	await clash(true)
	await wait(3.4)
	clip_end()

	# 4 平时 · 侧面固定机位
	P.air.end_awaken()
	await wait(0.5)
	await stage(16.0, true, Vector3.ZERO, 0.4)
	cam_stage(H, T, 0.42, 9.0, 1.6, 0.42, 1.6, 48.0, 4.0, 1.5, 0.25)
	await wait(0.9)
	clip("cg_clash_side")
	await clash(false)
	await wait(3.2)
	clip_end()
	AC.set("enabled", true)
