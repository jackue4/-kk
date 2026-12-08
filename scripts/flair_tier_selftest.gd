extends RefCounted
## 2026-12-07 镜岳花样档按境界走的自检：`-- --duel-shot --spark --flair-tier`（main.gd 的 _run_spark_demo 调 run，约 1 分钟），打印 [ftier]：
##   每个境界（炼气 / 元婴 / 化神 / 炼虚 / 合体 / 大乘）：
##   1 木人在 22 米外点一下「攻」：flair 档、单帧最大瞬移、0.6 秒后离木人多远、打没打到（炼虚起应当缩地闪到身前；以下 11 米外原地出手）
##   2 贴身打一套四段：瞬步换位几次、乱舞几下、木人掉血、有没有放飞剑（镇岳剔掉了飞剑，大乘也不该有剑雨）
## 截图 duel_ftier_<境界下标>（只在有窗口时）。故意不写 class_name：用 load 引用。

const DUEL := "duel_"
const Combat := preload("res://scripts/combat.gd")
const AirFoe := preload("res://scripts/air_foe.gd")


static func run(main: Node) -> void:
	var player: Player = main.player
	player.set_hero("yujian")
	if not player.is_air_combat():
		player.enter_air_combat()
	main.foe.ai_enabled = false
	main.rival.ai_enabled = false
	main.cam.lock_turn = true
	print("[ftier] 自检开始 英雄=%s" % player.hero_id)
	var sb := _place(main, 22.0)
	await main._wait(0.4)
	player.air.press_attack()      # 空打一下：头一次放音效会卡
	await main._wait(1.5)
	var bad := 0
	for r: int in [0, 3, 4, 5, 6, 7]:
		bad += await _one(main, r)
	print("[ftier] 完 不对 %d 项" % bad)


static func _place(main: Node, dist: float) -> AirFoe:
	var sb: AirFoe = main.sandbag
	sb.hp_max = 99999.0
	sb.hp = 99999.0
	sb.demo_reset(Vector3(-9.0, 18.0, -13.0))
	main._spark_setup(sb, dist, 8.0)
	main.cam.snap(0.0, -0.15, 8.0)
	return sb


## 盯 sec 秒：每帧位移扣掉按速度该走的，超过 1.5 米算一次瞬移；返回 [次数, 最大一次]
static func _watch(main: Node, sec: float, until: Callable = Callable()) -> Array:
	var player: Player = main.player
	var tree: SceneTree = main.get_tree()
	var prev := player.global_position
	var n := 0
	var mx := 0.0
	var tt := 0.0
	while tt < sec:
		await tree.process_frame
		var dt := main.get_process_delta_time()
		tt += dt
		var j := player.global_position.distance_to(prev) - player.velocity.length() * dt
		if not Combat.hold and j > 1.5:
			n += 1
		mx = maxf(mx, j)
		prev = player.global_position
		if until.is_valid() and bool(until.call()):
			break
	return [n, mx]


static func _one(main: Node, r: int) -> int:
	var player: Player = main.player
	var air := player.air
	player.set_realm(r, false)
	player.set_hero("yujian")      # 先境界再英雄（main._apply_combat_mode 的顺序）：镇岳
	await main._wait(0.2)
	if not player.is_air_combat():
		player.enter_air_combat()
	await main._wait(0.5)
	var rn: String = player.realm["name"]
	var fl: int = air.flair()
	var bad := 0
	# 1 远处点按
	var sb := _place(main, 22.0)
	await main._wait(0.6)
	Input.action_press("attack")
	air.press_attack()
	await main._wait(0.05)
	Input.action_release("attack")
	var w: Array = await _watch(main, 0.6, func() -> bool: return int(air.state) == Player.AirMelee.A.ATTACK and air._hit_done)
	var gap := player.center().distance_to(sb.center())
	var hit: bool = int(air.state) == Player.AirMelee.A.ATTACK and air._hit_done
	var want_step := r >= 5
	var ok1 := (int(w[0]) >= 1 and hit) if want_step else (int(w[0]) == 0 and gap > 15.0)
	if not ok1:
		bad += 1
	print("[ftier] %s期 档位 %d｜22 米点攻：瞬移 %d 次（最大 %.1fm）0.6 秒后相距 %.1fm 打到=%s → %s（应%s）" % [rn, fl, w[0], w[1], gap, hit,
			"对" if ok1 else "不对", "缩地闪到身前" if want_step else "原地出手、不瞬移"])
	await main._wait(1.2)
	# 2 贴身四段
	sb = _place(main, 3.0)
	await main._wait(0.6)
	var hp0 := sb.hp
	var swords0 := _n_proj(main.get_tree().root)
	var steps := 0
	var swords := 0
	air._flurry_n = 0
	for i in 4:
		air.press_attack()
		var w2: Array = await _watch(main, 3.0, func() -> bool: return int(air.state) == Player.AirMelee.A.ATTACK and air.step == i and air._hit_done)
		steps += int(w2[0])
		if i < 3:
			await main._wait(0.12)
	if r == 6 or r == 7:
		await _shot(main, DUEL + "ftier_%d" % r)
	var w3: Array = await _watch(main, 1.2)
	steps += int(w3[0])
	swords = maxi(_n_proj(main.get_tree().root) - swords0, 0)
	var flurry: int = air._flurry_n
	var want_flurry := 4 if fl == 4 else (7 if fl >= 5 else 0)
	var ok2 := flurry == want_flurry and (fl < 2 or steps >= 1) and swords == 0
	if not ok2:
		bad += 1
	print("[ftier] %s期 档位 %d｜贴身四段：瞬步 %d 次 乱舞 %d 下（应 %d）木人掉血 %d 飞剑 %d → %s" % [rn, fl, steps, flurry, want_flurry,
			int(hp0 - sb.hp), swords, "对" if ok2 else "不对"])
	await main._wait(1.4)
	return bad


## 场上飞着的飞剑 / 法术（spell_projectile.gd 的实例）有几个
static func _n_proj(n: Node) -> int:
	var c := 0
	var s: Variant = n.get_script()
	if s is Script and (s as Script).resource_path.ends_with("spell_projectile.gd"):
		c += 1
	for k in n.get_children():
		c += _n_proj(k)
	return c


static func _shot(main: Node, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await main._shot(tag)
