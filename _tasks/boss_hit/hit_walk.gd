extends Node
## Boss 受击表现走查（2026-12-16：整身闪白换成「打中哪儿哪儿裂」）。拳 / 剑普攻、拳 E 打真 Boss：
## 命中后 0.05 / 0.16 / 0.32 秒各拍一张，再连打 2.5 秒量画面里纯白像素最多占多少（开打前先量一次底数）。
##   python -I _tasks/trailer/run_hidden.py . _shots/bh res://_tasks/boss_hit/hit_cb.tscn --resolution 1280x720 -- --max-lv --cb-now [--tag=名]
##   hit_lair.tscn … -- --max-lv --aid-lair --aid-probe=200 = 关卡里的巢穴首领（raid_mob）。
##   换 hit_tt.tscn = 烛阴、hit_sf.tscn（加 --sf-no-raid）= 渊瞳。截图 _shots/preview/bh_<名>_*.jpg，打印 [bh]。故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")

var m: Node
var dir: Node
var boss: Node3D
var pl: Player
var tag := "cb"
var fails := 0


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	_run.call_deferred()


func _process(_dt: float) -> void:
	if pl != null and is_instance_valid(pl) and not pl.dead:
		pl.melee.hp = pl.melee.HP_MAX
		pl.mp = pl.mp_max()
	if boss != null and is_instance_valid(boss):
		boss.set("_gap", 999.0)
		if boss.get("hp_max") != null:
			boss.set("hp_max", 1e15)      # 满级打巢穴首领一下就死：加厚
		boss.set("hp", boss.get("max_hp") if boss.get("max_hp") != null else boss.get("hp_max"))


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _run() -> void:
	m = get_parent()
	var t := 0.0
	while t < 170.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var lvl: Node = m.get("level")
		if lvl != null and dir == null:
			for n: Node in lvl.get_children():
				if n.get("boss_script") != null:
					dir = n
		if dir != null and is_instance_valid(dir) and int(dir.get("state")) == 2:
			break
		if OS.get_cmdline_user_args().has("--aid-lair"):
			dir = null
			pl = m.get("player")
			for n: Node3D in Proj.targets(get_tree()):
				if n.get("boss") == true and n.has_method("hit_kick") and Proj.alive(n) and n.global_position.distance_to(pl.global_position) < 80.0:
					boss = n
			if boss != null:
				break
	if boss == null and (dir == null or int(dir.get("state")) != 2):
		print("[bh] FAIL 没进战斗")
		get_tree().quit(1)
		return
	if boss == null:
		boss = dir.get("boss")
		pl = dir.get("player")
	pl.cam.capture_mouse = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pl.cam.set_process_unhandled_input(false)
	await _secs(1.5)
	for w: String in ["fist", "sword"]:
		pl.set_weapon(w, true, true)
		pl.call("_equip_hero", "yujian" if w == "fist" else "canghong", true)
		await _secs(0.5)
		await _m1(w)
	pl.set_weapon("fist", true, true)
	pl.call("_equip_hero", "yujian", true)
	await _laser()
	print("[bh] 走查 %s（%d 处不对）" % ["通过" if fails == 0 else "FAIL", fails])
	await _secs(0.3)
	get_tree().quit()


func _place(gap: float) -> Node3D:
	var p: Node3D = null
	var bd := INF
	for n: Node3D in Proj.targets(get_tree()):
		if (n == boss or n.get("host") == boss) and Proj.alive(n) and not n.has_meta("detached"):
			var q := Proj.aim_of(n).distance_to(pl.center())
			if q < bd:
				bd = q
				p = n
	if p == null:
		return null
	if pl.st != Player.St.AIR:
		pl.enter_air_combat()
	var c := Proj.aim_of(p)
	var b := boss.global_position
	var d := Vector3(pl.global_position.x - b.x, 0.0, pl.global_position.z - b.z).normalized()
	pl.global_position = c + d * (Proj.body_r(p) + gap)
	pl.velocity = Vector3.ZERO
	pl.face_now(atan2(d.x, d.z))
	pl.cam.snap(atan2(d.x, d.z), pl.cam.PITCH_DEFAULT, pl.cam.zoom)
	pl.air.target = p
	return p


## 画面里纯白像素占多少（%）
func _white() -> float:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.resize(160, 90, Image.INTERPOLATE_BILINEAR)
	var n := 0
	for y in 90:
		for x in 160:
			var c := img.get_pixel(x, y)
			if minf(c.r, minf(c.g, c.b)) > 0.93:
				n += 1
	return float(n) / 144.0


func _crk() -> Object:
	return boss.get("_hit" if boss.has_method("hit_kick") else "_crk")


func _count() -> int:
	var c := _crk()
	return 0 if c == null else (c.get("_on") as Array).filter(func(h: Array) -> bool: return bool(h[8])).size()


func _m1(w: String) -> void:
	if _place(2.0) == null:
		print("[bh] FAIL 没有部位可打")
		fails += 1
		return
	await _secs(1.5)
	var base: float = await _white()
	var a := 0.0
	# 等第一处裂纹出来，按它的岁数拍
	while _count() == 0 and a < 3.0:
		pl.air.press_attack()
		await get_tree().process_frame
		a += get_process_delta_time()
	if _count() == 0:
		fails += 1
		print("[bh] FAIL %s 打了 3 秒没有裂纹（目标 %s，离 %.1f 米，状态 %s）" % [w, str(pl.air.target), Proj.aim_of(pl.air.target).distance_to(pl.center()) if is_instance_valid(pl.air.target) else -1.0, str(pl.air.state)])
		return
	var k := 1
	for wait: float in [0.05, 0.11, 0.16]:
		await _secs(wait)
		print("[bh] %s 第 %d 张：%s" % [w, k, str((_crk().get("_on") as Array).map(func(h: Array) -> String: return "%s 半径 %.1f 轻重 %.2f 走了 %.2f 离人 %.1f 我的 %s" % [(h[0] as Node).name, h[3], h[4], h[6], ((h[0] as Node3D).global_position + (h[1] as Vector3)).distance_to(pl.center()), str(h[8])]))])
		await m.call("_shot", "bh_%s_%s_%d" % [tag, w, k])
		k += 1
	var most := 0.0
	var sum := 0.0
	var n := 0
	var glow := 0.0
	var mx := 0
	var lean := 0.0
	a = 0.0
	var fr := 0
	while a < 2.5:
		pl.air.press_attack()
		await get_tree().process_frame
		a += get_process_delta_time()
		fr += 1
		glow = maxf(glow, float(boss.get("_flash")))
		mx = maxi(mx, _count())
		lean = maxf(lean, (boss.get("_lean") as Vector2).length() if boss.get("_lean") != null else 0.0)
		if fr % 3 == 0:
			var wh: float = await _white()
			most = maxf(most, wh)
			sum += wh
			n += 1
		if fr == 20 or fr == 60:
			await m.call("_shot", "bh_%s_%s_%d" % [tag, w, k])
			k += 1
	print("[bh] %s 连打：纯白像素底数 %.1f%%，打着平均 %.1f%%、最多 %.1f%%；轮廓最亮 %.2f；同时最多 %d 处裂纹；身子最多仰 %.4f 弧度" % [w, base, sum / maxf(float(n), 1.0), most, glow, mx, lean])
	if most > base + 12.0:
		fails += 1
		print("[bh] FAIL %s 还是白" % w)
	await _secs(1.0)


func _laser() -> void:
	_place(7.0)
	await _secs(1.2)
	for q in 4:
		(pl.kit.get("cds") as Array)[q] = 0.0
	var base: float = await _white()
	pl.kit.call("press", 0)
	var most := 0.0
	for i in 4:
		await _secs(0.4)
		most = maxf(most, await _white())
		await m.call("_shot", "bh_%s_e_%d" % [tag, i + 1])
	pl.kit.call("release", 0)
	print("[bh] 热视线：纯白像素底数 %.1f%%、最多 %.1f%%" % [base, most])
