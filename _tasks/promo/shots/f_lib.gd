extends "res://_tasks/promo/promo_base.gd"
## 传承线（化龙 / 金刚佛掌）镜头的公共部分：装配传承、摆木桩 / 野怪 / 对手、出招、保持状态。
## 各镜头脚本 extends 这个文件。游戏脚本一律运行时 load；全局类名（Player / EnemyDummy…）在 -s 脚本里解析不到，所以都走鸭子类型。

const HUALONG := "hualong"
const FOZHANG := "jingang_fozhang"

var InhStore: GDScript
var InhDefs: GDScript
var InhCine: GDScript
var DummyS: GDScript
var P                        # 主角（不标类型）
var ST_AIR := 0
var A_ATTACK := 2
var A_IDLE := 0
var dummies: Array = []
var keep_fruit := false      # 每帧把传承剩余时间补足（不让它拍到一半结束）
var keep_awake := false      # 每帧把觉醒剩余时间补足
var keep_hp := true
var keep_safe := true        # 每帧续无敌：怪 / 对手打不断我的出招（拍对打的来回时关掉）
var cam_force := true        # 外部机位压过技能脚本 / 驭龙自己写的演出机位（cam_off 之后自然失效）
var _late: Node


func lib_init() -> void:
	InhStore = load("res://scripts/inherit/inherit_store.gd")
	InhDefs = load("res://scripts/inherit/inherit_defs.gd")
	InhCine = load("res://scripts/inherit/inherit_cine.gd")
	DummyS = load("res://scripts/enemy_dummy.gd")
	P = player
	_late = (load("res://_tasks/promo/shots/f_camlate.gd") as GDScript).new()
	_late.set("fn", Callable(self, "_late_cam"))
	root.add_child(_late)
	var pc: Dictionary = (player.get_script() as Script).get_script_constant_map()
	ST_AIR = int((pc["St"] as Dictionary)["AIR"])
	var ac: Dictionary = (P.air.get_script() as Script).get_script_constant_map()
	A_ATTACK = int((ac["A"] as Dictionary)["ATTACK"])
	A_IDLE = int((ac["A"] as Dictionary)["IDLE"])


func _process(delta: float) -> bool:
	if P != null and is_instance_valid(P):
		var fr = P.fruit
		if keep_fruit and fr != null and bool(fr.get("active")):
			fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 10.0))
		if keep_awake and P.air != null and P.air.awake_t > 0.0:
			P.air.awake_t = maxf(P.air.awake_t, 10.0)
		if keep_hp and P.melee != null and not P.dead:
			P.melee.hp = maxf(P.melee.hp, 60.0)
		if keep_safe and not P.dead:
			P.set_invuln(0.4)
	return super._process(delta)


func _late_cam() -> void:
	if not cam_force or not _cam_fn.is_valid() or _cam_k_to < 1.0 or _cam_k < 1.0 or _cam_last.is_empty():
		return
	var pos: Vector3 = _cam_last["pos"]
	var look: Vector3 = _cam_last["look"]
	if pos.distance_to(look) < 0.001:
		return
	var up := Vector3.UP if absf((look - pos).normalized().dot(Vector3.UP)) < 0.995 else Vector3.FORWARD
	cam.set("cine_xf", Transform3D(Basis.IDENTITY, pos).looking_at(look, up))
	cam.set("cine_fov", float(_cam_last.get("fov", 60.0)))
	cam.set("cine_k", 1.0)


# ---------- 地形 / 方位 ----------

func floor_y(x: float, z: float) -> float:
	if P.cam.floor_fn.is_valid():
		return float(P.cam.floor_fn.call(x, z))
	return 0.0


func on_floor(p: Vector3, up := 0.0) -> Vector3:
	return Vector3(p.x, floor_y(p.x, p.z) + up, p.z)


## 在大世界里找一块开阔平地（拍招式用）：离 near 最近、region 区域内、±half 米范围里高差不超过 tol、没有实心方块（楼 / 墙 / 树）。
## 找不到返回 Vector3.INF。min_r = 离世界中心（出生的天南城）至少这么远
func find_site(near: Vector3, region := 0, half := 26.0, reach := 460.0, tol := 1.3, min_r := 170.0) -> Vector3:
	var lv = m.get("level")
	var world = lv.get("world") if lv != null else null
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	var best := Vector3.INF
	var best_d := INF
	var n_ok := 0
	var step := 14.0
	var k := int(reach / step)
	for ix in range(-k, k + 1):
		for iz in range(-k, k + 1):
			var cx := near.x + float(ix) * step
			var cz := near.z + float(iz) * step
			var d := Vector2(float(ix), float(iz)).length() * step
			if d >= best_d or Vector2(cx, cz).length() < min_r:
				continue
			if region >= 0 and int(RaidData.call("region_at", cx, cz)) != region:
				continue
			var h0 := floor_y(cx, cz)
			if h0 < 1.0:
				continue
			var ok := true
			for jx in range(-3, 4):
				for jz in range(-3, 4):
					var px := cx + float(jx) * half / 3.0
					var pz := cz + float(jz) * half / 3.0
					var h := floor_y(px, pz)
					if absf(h - h0) > tol or h < 0.8:
						ok = false
						break
					if world != null and float(world.call("solid_h", px, pz, h + 40.0)) > h + 0.3:
						ok = false
						break
				if not ok:
					break
			if ok:
				n_ok += 1
				best = Vector3(cx, h0, cz)
				best_d = d
	say("find_site: %s（离出发点 %.0f 米，合格 %d 处）" % [str(best), best_d, n_ok])
	return best


## 到了以后再数一遍 ±r 米内有没有实心方块（远处的方块要走近了才登记）
func site_solids(c: Vector3, r := 26.0) -> int:
	var lv = m.get("level")
	var world = lv.get("world") if lv != null else null
	if world == null:
		return 0
	var n := 0
	for jx in range(-6, 7):
		for jz in range(-6, 7):
			var px := c.x + float(jx) * r / 6.0
			var pz := c.z + float(jz) * r / 6.0
			var h := floor_y(px, pz)
			if float(world.call("solid_h", px, pz, h + 40.0)) > h + 0.3:
				n += 1
	return n


## 进木兰草原、清场、挪到一块开阔平地。返回 {base, f, side, sun}：f = 招式朝向（和日头方位垂直），side = f 的右手边，
## sun = 指向日头的水平方向（机位放在这一侧 = 顺光，对面 = 逆光看晚霞）
func open_field(realm := 4, region := 0, near := Vector3.ZERO, skip := 0) -> Dictionary:
	set_realm(realm)
	await enter_level("mulan")
	var mgr = raid_clear()
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	var site := find_site(near, region)
	if site == Vector3.INF:
		site = find_site(near, region, 20.0, 520.0, 2.2, 120.0)
	if site == Vector3.INF:
		site = P.global_position
	P.global_position = site + Vector3(0, 0.3, 0)
	P.velocity = Vector3.ZERO
	await wait(2.0)
	raid_clear()
	say("site solids（到场后）= %d，地面高 %.1f" % [site_solids(site), floor_y(site.x, site.z)])
	var st: Vector3 = RaidData.call("sun_to", region)
	var sun := Vector3(st.x, 0.0, st.z).normalized()
	var f := sun.cross(Vector3.UP).normalized()
	var side := f.cross(Vector3.UP).normalized()
	say("sun=%s f=%s side=%s（side·sun=%.2f）" % [str(sun), str(f), str(side), side.dot(sun)])
	return {"base": on_floor(site, 0.2), "f": f, "side": side, "sun": sun, "mgr": mgr}


static func yaw_of(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


static func dir_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


# ---------- 传承 ----------

## 把某枚传承摆成 Lv / 觉醒数并设成本命
func inh_set(id: String, lv := 30, aw := 4) -> void:
	var fr = P.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	InhStore.call("grant", id, 1, 0, true)
	var e: Dictionary = (InhStore.call("data")["owned"] as Dictionary)[id]
	e["lv"] = clampi(lv, 1, int(InhDefs.get("MAX_LV")))
	e["xp"] = 0.0
	e["aw"] = clampi(aw, 0, 4)
	e["cnt"] = 99
	e["perm"] = false
	InhStore.call("data")["bound"] = id
	InhStore.call("data")["eq"] = id
	fr.call("equipped_id", true)
	fr.call("refresh", id)
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)


func air_on() -> void:
	if int(P.st) != ST_AIR:
		P.enter_air_combat()


func to_idle() -> void:
	if int(P.air.state) == A_ATTACK:
		P.air._to_idle()


## 开传承（吃）：返回成没成。演出由游戏自己放，这里不等
func eat() -> bool:
	var fr = P.fruit
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	air_on()
	to_idle()
	var ok := bool(fr.call("eat"))
	keep_fruit = true
	return ok


func fruit_on() -> bool:
	return bool(P.fruit.get("active"))


func cine_busy() -> bool:
	return InhCine.call("node_of", P) != null


## 觉醒（槽直接灌满）
func awaken() -> bool:
	air_on()
	to_idle()
	P.air.awaken = 100.0
	var ok := bool(P.air.press_awaken())
	keep_awake = true
	return ok


func cds_clear() -> void:
	for i in 4:
		(P.kit.get("cds") as Array)[i] = 0.0
		(P.kit.get("cds_aw") as Array)[i] = 0.0
	if P.kit.has_method("breath_refill"):
		P.kit.call("breath_refill")
	if P.kit.get("_ech_left") != null:
		P.kit.set("_ech_left", 0)
		P.kit.set("_ech_win", 0.0)
	P.mp = P.mp_max()


func skill(i: int) -> void:
	P.kit.call("press", i)


func skill_up(i: int) -> void:
	P.kit.call("release", i)


func wait_move_done(limit := 5.0) -> void:
	await wait_until(func() -> bool: return int(P.air.state) != A_ATTACK, limit)


func wait_hit(limit := 2.0) -> void:
	await wait_until(func() -> bool: return bool(P.air.get("_hit_done")) or int(P.air.state) != A_ATTACK, limit)


func act(action: String, pressed: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = 1.0 if pressed else 0.0
	e.device = 29
	Input.parse_input_event(e)


func rider() -> Node:
	var r: Node = P.get_node_or_null("DragonRider")
	return r if r != null and is_instance_valid(r) and not r.is_queued_for_deletion() else null


# ---------- 靶子 ----------

func host() -> Node:
	var lv = m.get("level")
	if lv != null and is_instance_valid(lv):
		return lv
	return m.get("_hall_root")


## 木桩：air = 会被打飞的浮空桩；as_player = 化龙的神龙降世把它当「敌方玩家」叼
func spawn_dummy(pos: Vector3, air := false, as_player := false) -> Node3D:
	var d: Node3D = DummyS.new()
	d.set("kind", 1 if air else 0)
	d.set("max_hp", 1000000.0)
	d.set("hp", 1000000.0)
	d.position = pos
	if as_player:
		d.set_meta("as_player", true)
	host().add_child(d)
	dummies.append(d)
	return d


func dummies_reset() -> void:
	for d in dummies:
		if not is_instance_valid(d):
			continue
		d.set("hp", d.get("max_hp"))
		d.set("alive", true)
		d.position = d.get("home")
		d.set("_kv", Vector3.ZERO)
		d.set("_koff", Vector3.ZERO)
		for mk: String in ["sup_until", "boss", "fz_dodge"]:
			if d.has_meta(mk):
				d.remove_meta(mk)


## 把主角摆到 target 前 dist 米（沿 dir 方向看过去），进空战、锁它；up = 离地高度
func park(target: Node3D, dist: float, dir: Vector3, up := 0.6) -> void:
	air_on()
	to_idle()
	var to: Vector3 = target.global_position
	var p := to - dir.normalized() * dist
	p.y = floor_y(p.x, p.z) + up
	P.global_position = p
	P.velocity = Vector3.ZERO
	P.face_now(yaw_of(dir))
	P.air.target = target
	P.cam.snap(yaw_of(dir), P.cam.PITCH_DEFAULT, P.cam.zoom)
	P.set_invuln(2.0)


## 大世界：清掉现有的怪、压住自动刷怪和 AI 修士（拍摄时场上只有我摆的东西）
func raid_clear() -> Variant:
	var lv = m.get("level")
	var mgr = lv.get("raid") if lv != null else null
	if mgr == null:
		return null
	mgr.set("_credits", -1.0e9)
	mgr.set("_rival_t", 1.0e9)
	for mb in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()
	return mgr


## 在 center 周围摆一群野怪：n 只、其中 elite_n 只精英，半径 r（散开成一团）；hp_k = 血量倍数（要它们多挨几下就给大）；
## defs = 指定种类编号（空 = 这个区域的两种轮着来）。返回怪的数组
func spawn_mobs(mgr: Variant, center: Vector3, n: int, elite_n := 0, r := 5.0, hp_k := 1.0, seed := 7, defs: Array = []) -> Array:
	var RaidData: GDScript = load("res://scripts/raid_data.gd")
	var ri := int(mgr.get("region"))
	var pool: Array = defs if not defs.is_empty() else (RaidData.get("REGIONS") as Array)[ri]["mobs"]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out: Array = []
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf() * 0.5
		var rr := r * sqrt(0.25 + 0.75 * rng.randf()) if (i > 0 or n == 1) and n > 1 else 0.0
		var q := center + Vector3(cos(a), 0.0, sin(a)) * rr
		q.y = float(mgr.call("_ground", q.x, q.z))
		var mb: Node3D = mgr.call("_spawn_mob", int(pool[i % pool.size()]), ri, q, i < elite_n, -1, hp_k)
		(mgr.get("_mobs") as Array).append(mb)
		out.append(mb)
	return out


## 把一组怪打死（走正常的受击 / 死亡 / 掉落流程，算主角杀的）
func kill_mobs(list: Array) -> void:
	for mb in list:
		if is_instance_valid(mb) and bool(mb.is_alive()):
			mb.set("hp", 0.5)
			mb.call("receive_hit", P, {"dmg": 8.0, "dir": Vector3.FORWARD, "heavy": true, "kb": 0.5})


func clear_mobs(mgr: Variant) -> void:
	for mb in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()


func alive_n(list: Array) -> int:
	var n := 0
	for mb in list:
		if is_instance_valid(mb) and bool(mb.is_alive()):
			n += 1
	return n


## 一群怪的中心（活着的）
func pack_center(list: Array, fallback := Vector3.ZERO) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for mb in list:
		if is_instance_valid(mb) and bool(mb.is_alive()):
			c += (mb as Node3D).global_position
			n += 1
	return c / float(n) if n > 0 else fallback


## 把主角摆到 at、朝 dir（进空战），不锁目标
func stand(at: Vector3, dir: Vector3, up := 0.6) -> void:
	air_on()
	to_idle()
	P.global_position = on_floor(at, up)
	P.velocity = Vector3.ZERO
	P.face_now(yaw_of(dir))
	P.cam.snap(yaw_of(dir), P.cam.PITCH_DEFAULT, P.cam.zoom)
