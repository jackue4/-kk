extends RefCounted
const Arena := preload("res://scripts/hub_arena.gd")
## 熔岩崩拳（rongyan_bengquan）的双开 PvP 实测剧本（2026-12-02，玄阶会话）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py rongyan_bengquan [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。熔池烫人（chip，每 0.5 秒 0.08）会叠在招式伤害上：hi 放宽。
## 对照的「怎么破」：_tasks/inherit/rongyan_bengquan/DESIGN.md 第三 / 四节 ——
##   E 收拳 0.3 秒有亮光：护体挡（远程）/ 闪现横躲（起手就定方向，出手到砸到 ≥ 0.45 秒）
##   Z 只走地面：飞高 5 米以上过不着 / 横闪出 2 米
##   Q 出口提前 0.3 秒冒泡：闪开（出口在钻下去那一刻就定了）
##   R 熔池冒泡 0.35 秒：走出池子就没事；身周一圈起手 0.42 秒：闪出去
##   觉醒 E 陨石落点提前 0.5 秒锁：一直走就砸空 · 觉醒 Z 同 Z · 终结 预警 1.1 秒：跑出 9 米圈

## 12-02 第一轮实测：b 一闪 / 一走 / 一飞高，下一步回家时 a 这边看到的木偶要插值一会儿才落定（看到它 0.1 秒后还在挪 11 米）——
## 紧跟在这种步后面的都加 pre_wait 1.2 等木偶落定；场地上预先摆的熔池按 b 的家（inh_pvp._b_home）算，不按那一刻的木偶算
const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# ---- E 熔岩崩拳 ----
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 1.0, "hi": 1.9, "stun": 0.3, "fx": [4, 5, 2]},
	{"name": "e_guard", "pre_wait": 1.2, "do": "skill", "slot": 0, "dist": 9.0, "b": "guard", "expect": "block", "u": 1.0, "wait": 1.2},
	{"name": "e_blink", "pre_wait": 1.2, "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.08, "expect": "miss", "wait": 1.6},
	# ---- Z 地脉崩 ----
	{"name": "z", "pre_wait": 1.2, "do": "skill", "slot": 1, "dist": 8.0, "expect": "hit", "u": 0.9, "hi": 1.9, "stun": 0.4, "fx": [6, 3]},
	{"name": "z_high", "pre_wait": 1.2, "do": "skill", "slot": 1, "dist": 8.0, "b_h": 8.0, "expect": "miss", "wait": 1.6},
	{"name": "z_blink", "pre_wait": 1.2, "do": "skill", "slot": 1, "dist": 8.0, "b": "blink", "b_at": 0.08, "expect": "miss", "wait": 1.6},
	# ---- Q 熔遁（没熔池：朝人钻 14 米）----
	{"name": "q", "pre_wait": 1.2, "do": "skill", "slot": 2, "dist": 10.0, "expect": "hit", "u": 0.7, "hi": 1.9, "stun": 0.3, "form": true, "fx": [7, 8, 9], "wait": 2.4},
	{"name": "q_blink", "pre_wait": 1.2, "do": "skill", "slot": 2, "dist": 10.0, "b": "blink", "b_at": 0.15, "expect": "miss", "wait": 2.0},
	# ---- R 火山崩 ----
	{"name": "r_pool", "pre_wait": 1.2, "do": "skill", "slot": 3, "dist": 12.0, "pool_b": true, "expect": "hit", "u": 0.8, "hi": 1.9, "fx": [10, 16, 11], "wait": 2.4},
	{"name": "r_out", "pre_wait": 1.2, "do": "skill", "slot": 3, "dist": 12.0, "pool_b": true, "b": "blink", "b_at": 0.45, "expect": "any", "max_u": 0.35, "wait": 2.4},
	{"name": "r_ring", "pre_wait": 1.2, "do": "skill", "slot": 3, "dist": 3.5, "expect": "hit", "u": 0.5, "fx": [10]},
	{"name": "r_ring_blink", "pre_wait": 1.2, "do": "skill", "slot": 3, "dist": 3.5, "b": "blink", "b_at": 0.08, "expect": "miss", "wait": 1.6},
	# ---- 串联 ----
	# E 砸中（人脚下留池）→ R 把那滩喷了：巨拳 + 喷泉
	{"name": "e_r", "pre_wait": 1.2, "do": "seq", "seq": [["skill", 0], ["wait", 1.0], ["skill", 3]], "dist": 9.0, "expect": "hit", "u": 1.8, "lo": 0.5, "hi": 1.7,
		"wait": 2.4, "fx": [4, 11]},
	# 熔池网：E 在 20 米外的人脚下留池 → Q 从那滩池冒出来（没池只能钻 14 米，够不着）
	{"name": "e_q_net", "pre_wait": 1.2, "do": "seq", "seq": [["skill", 0], ["wait", 1.1], ["skill", 2]], "dist": 20.0, "expect": "hit", "u": 1.9, "lo": 0.5, "hi": 1.7,
		"net_dive": true, "wait": 2.6, "fx": [4, 7, 9]},
	# 熔躯：a 站在自己的池里，b 上来连打 —— a 的受击钩子减伤
	{"name": "passive", "pre_wait": 1.2, "do": "none", "pool_a": true, "dist": 3.0, "b": "attack", "b_at": 0.1, "b_secs": 1.6, "expect": "any", "self_cut": true, "wait": 2.0},
	# ---- 觉醒 ----
	{"name": "aw_e", "pre_wait": 1.2, "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "expect": "hit", "u": 1.92, "lo": 0.35, "hi": 1.7, "wait": 2.8, "fx": [12, 2]},
	{"name": "aw_e_move", "pre_wait": 1.2, "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "b": "move", "b_at": 0.1, "expect": "any", "max_u": 1.2, "wait": 2.8},
	{"name": "aw_z", "pre_wait": 1.2, "do": "skill", "slot": 1, "aw": true, "dist": 8.0, "expect": "hit", "u": 1.6, "hi": 1.9, "disp": 2.0, "fx": [13, 3]},
	{"name": "aw_z_high", "do": "skill", "slot": 1, "aw": true, "dist": 8.0, "b_h": 8.0, "expect": "miss", "wait": 1.8},
	{"name": "aw_q", "pre_wait": 1.2, "do": "skill", "slot": 2, "aw": true, "dist": 18.0, "expect": "hit", "u": 1.6, "hi": 1.9, "form": true, "fx": [7, 9], "wait": 2.4},
	{"name": "fin", "pre_wait": 1.2, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "expect": "hit", "u": 2.4, "lo": 0.5, "hi": 1.8, "wait": 4.0, "fx": [14]},
	{"name": "fin_run", "pre_wait": 1.2, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "b": "move", "b_at": 0.3, "expect": "any", "max_u": 0.5, "wait": 4.0},
	# ---- 无限控：9 秒里 M1 连按 + 四招冷却一好就放 ----
	{"name": "lock", "pre_wait": 1.2, "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：上一步的熔池 / 飞着的拳 / 排着的喷发清掉；要的话在 b 脚下（pool_b）或 a 自己脚下（pool_a）先摆一滩池
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("spawn_pool"):
		return
	k.call("_clear_all", true)
	var home := Arena.center(0) + Vector3(6.0, 0.0, 0.0)      # 同 inh_pvp._b_home：b 每一步回到这里
	if bool(s.get("pool_b", false)):
		k.call("spawn_pool", Vector3(home.x, float(k.call("floor_y", home)), home.z), 3.0, 6.0, false)
	if bool(s.get("pool_a", false)):
		var ap := home + Vector3(-float(s.get("dist", 8.0)), 0.0, 0.0)      # inh_pvp._a_place 站的位置
		k.call("spawn_pool", Vector3(ap.x, float(k.call("floor_y", ap)), ap.z), 3.0, 6.0, false)


## 调试用的闪现（b = "fn"、b_fn = "b_blink_dbg"）：闪之前把闪不闪得了的几个条件打出来
static func b_blink_dbg(ctx: Dictionary) -> void:
	var p: Node = ctx.get("p")
	var air: Node = p.get("air")
	var hub: Node = ctx.get("hub")
	var pup: Node3D = ctx.get("pup")
	if is_instance_valid(pup):
		var d: Vector3 = pup.global_position - (p as Node3D).global_position
		d.y = 0.0
		var yaw := atan2(-d.x, -d.z)
		hub.get("cam").set("yaw", yaw)
		p.call("face_now", yaw)
		air.set("face_yaw", yaw)
		air.set("target", pup)
	Input.action_press("move_left")
	var info := "st=%d air.state=%d can_blink=%s blink_cd=%.2f dash_left=%.2f dash_n=%.2f sup=%.2f weak=%s" % [int(p.get("st")), int(air.get("state")),
		str(air.call("can_blink")), float(p.get("_blink_cd")), float(p.get("_dash_left")), float(p.get("dash_n")), float(air.get("sup_t")),
		str(p.get("fruit").get("weak_t") if p.get("fruit") != null else "-")]
	var ok := bool(p.call("blink"))
	print("[inhpvp] b 闪现调试 %s：%s → %s" % [str(ctx.get("step", {}).get("name", "")), info, "成" if ok else "没闪出去"])
	var t1 := Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < t1:
		await hub.get_tree().process_frame
	Input.action_release("move_left")


## a 这边多判：熔池网（Q 从熔池里冒出、钻了 15 米以上）· 熔躯（受击钩子减过伤）
static func a_check(ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var k: Node = ctx.get("kit")
	var st: Dictionary = k.get("stat") if k != null and is_instance_valid(k) and k.get("stat") is Dictionary else {}
	if bool(s.get("net_dive", false)):
		if not bool(st.get("dive_from_pool", false)) or float(st.get("dive_dist", 0.0)) < 15.0:
			return "熔池网没走成（从池里冒 %s · 钻了 %.1f 米）" % [str(st.get("dive_from_pool", false)), float(st.get("dive_dist", 0.0))]
	if bool(s.get("self_cut", false)):
		var kd: Dictionary = ar.get("kit_stat", {})
		if float(kd.get("self_cut", 0.0)) < 1.0:
			return "站在自己池里挨打，熔躯没减过伤（a 掉 %.1f）" % float(ar.get("a_lost", 0.0))
	return ""


## b 这边多判：躲开的那几步（走出池子 / 一直走躲陨石 / 跑出火山圈）只许挨一点烫，不许吃到正招
static func b_check(_ctx: Dictionary, s: Dictionary, br: Dictionary) -> String:
	if s.has("max_u") and float(br.get("units", 0.0)) > float(s["max_u"]):
		return "躲的这一步还掉了 %.2f 单位（上限 %.2f：只该挨几下烫）" % [float(br.get("units", 0.0)), float(s["max_u"])]
	return ""
