extends Node3D
## 大世界里的固定搜点（2026-11-20 搜打撤改造第二档）：东西不再只从怪身上来，地图上有固定的值钱去处。
##   藏物陶罐 jar   草原和各区边上最多，读条短，一两件小东西
##   灵药圃   herb  各区域的灵草（炼丹的主料），偶尔有守着的妖兽
##   古修坟冢 grave 两三件，品阶高一点，常有妖兽徘徊
##   禁制宝库 vault 读条长（9 秒）、一开始破禁就亮光柱、引来一拨守卫（多半带精英）；东西最好
##   宗门宝罐 urn   每个首领巢穴边上一只，首领守着
## 位置是固定的（同一个种子，每局、每个人都一样，可以记图）；里面出什么每局现摇。越往外圈、越危险的区域越值钱。
## 站在搜点旁边就自动读条（手机上不用按键）；挨一下打读条倒退 1.5 秒，走开慢慢回落。搜完的东西直接进背包，装不下的掉在脚边。
## 联机：搜完发一条「§s」播报（raid_manager.net_send），别人那边同一个搜点也变成已搜。
## 循环世界：搜点的位置每次 tick 都换到离主角最近的像（Data.near），节点只在 190 米内建、240 米外拆。
## 2026-11-20 数值框架：
##   · 搜出来的东西看这个点在区域里的深度（Prog.depth_at）：品阶运气（2026-12-10 宝库原来另有机会送一颗破境丹，破境丹删了）
##   · 搜过的点过一阵重新可搜（REFRESH：陶罐 / 灵药圃 / 坟冢 480 秒，宝库 / 宗门宝罐 900 秒；按本机的局内时钟，
##     收到别人的「§s 已搜」也从收到那一刻算），刷新时恢复没搜过的样子
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Gear := preload("res://scripts/gear/gear.gd")      # 2026-12-10 装备：拾荒者 4 件搜点多一件
const Prog := preload("res://scripts/progression.gd")
const Models := preload("res://scripts/creature_model.gd")
const LootBeam := preload("res://scripts/loot_beam.gd")      # 2026-12-16 搜点的光柱 / 法阵和掉落物一套（五种搜点都立光柱）

const SEED := 20261120
## name 名字 | t 读条秒数 | n 出几件 | bonus 掉落加成 | r 站多近算在旁边 | col 底下法阵的颜色 | verb 读条时的字
const KINDS := {
	"jar": {"name": "藏物陶罐", "t": 1.4, "n": [1, 2], "bonus": 0.0, "r": 3.2, "col": Color(0.92, 0.78, 0.55), "verb": "翻找陶罐…"},
	"herb": {"name": "灵药圃", "t": 2.4, "n": [2, 3], "bonus": 0.0, "r": 3.6, "col": Color(0.45, 0.95, 0.55), "verb": "采药中…"},
	"grave": {"name": "古修坟冢", "t": 3.0, "n": [2, 3], "bonus": 0.5, "r": 3.6, "col": Color(0.75, 0.78, 0.85), "verb": "搜检遗骸…"},
	"vault": {"name": "禁制宝库", "t": 9.0, "n": [4, 5], "bonus": 1.4, "r": 4.6, "col": Color(0.78, 0.45, 1.0), "verb": "破除禁制…别挨打"},
	# 宝罐 2026-12-11 从 1.0 提到 1.2（首领档）：以前在内圈靠回报加成 +0.35 也是首领档，加成改成只管品质概率后补回来，免得变差
	"urn": {"name": "宗门宝罐", "t": 4.5, "n": [3, 4], "bonus": 1.2, "r": 3.8, "col": Color(1.0, 0.75, 0.3), "verb": "撬开宝罐…"},
}
## 各区域放几个：[陶罐, 灵药圃, 坟冢, 宝库]
const COUNTS := [[9, 6, 3, 1], [4, 6, 5, 3], [4, 6, 5, 3], [4, 6, 5, 3], [4, 6, 5, 3]]
const URN_MODELS := ["urn_giant", "urn_lava", "urn_dragon", "chest_ruin", "urn_void"]
const BUILD_R := 190.0
const FREE_R := 240.0
## 搜过以后多少秒重新可搜（2026-11-20 数值框架）
const REFRESH := {"jar": 480.0, "herb": 480.0, "grave": 480.0, "vault": 900.0, "urn": 900.0}

var mgr: Node3D                  # raid_manager.gd
var sites: Array = []            # {id, kind, region, base: Vector2, pos: Vector3, depth, done, done_t, known, node, guard, prog, live}
var _hot: Array = []             # 身边建着节点的（或读条还没退完的）搜点：step 每帧只看这些，tick 里更新（2026-12-16 涩谷扩到城外，搜点三百多个）
var reveal_t := 0.0              # 寻宝符还亮着几秒
var active: Dictionary = {}      # 正在读条的那个（没有为空）
var clock := 0.0                 # 本机的局内时钟（step 里累加；结婴演出、结算时不走），搜点刷新按它算
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if mgr.geo != null and mgr.geo.fixed:
		_place_points()
	else:
		_place()


## 2026-11-25 主干解耦（W2a）：新两关的搜点从关卡点表来（ex_geo.search_points：野外箱子按种类换成老搜点、固定种子抽稀，
## 钥匙房一座禁制宝库、首领场地边一只宗门宝罐）。位置带 y（楼上 / 塔上 / 洞窟），tick 里不再贴地；顺序固定，「§s」按下标同步
func _place_points() -> void:
	for e: Dictionary in mgr.geo.search_points():
		var p: Vector3 = e["pos"]
		sites.append({"id": sites.size(), "kind": str(e["kind"]), "region": int(e["ri"]), "base": Vector2(p.x, p.z), "pos": p,
				"depth": float(e["depth"]), "done": false, "done_t": 0.0, "known": false, "node": null, "guard": false, "prog": 0.0,
				"live": false, "fixed_y": true})


# ---------- 摆位置（固定种子）----------

func _place() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = SEED
	var taken: Array[Vector2] = []
	for p: Dictionary in Data.pois():
		taken.append(p["pos"])
	var kinds := ["jar", "herb", "grave", "vault"]
	for ri in 5:
		var cnt: Array = COUNTS[ri]
		for ki in 4:
			for n in int(cnt[ki]):
				var at := _spot(r, ri, str(kinds[ki]), taken)
				if at.x > 1.0e8:
					continue
				taken.append(at)
				_add(str(kinds[ki]), ri, at)
	# 宗门宝罐：每个巢穴边上一只（往世界中心那一侧挪一点，落在巢穴的台子上）
	for p: Dictionary in Data.pois():
		if str(p["kind"]) != "boss":
			continue
		var bp: Vector2 = p["pos"]
		var off := (-bp).normalized() * (14.0 if int(p["region"]) == 0 else 20.0) if bp.length() > 1.0 else Vector2(14.0, 0.0)
		_add("urn", int(p["region"]), bp + off.rotated(0.35))


func _add(kind: String, ri: int, at: Vector2) -> void:
	# depth：这个点在区域里的深度（位置固定，算一次就够）；done_t：搜完那一刻的 clock
	sites.append({"id": sites.size(), "kind": kind, "region": ri, "base": at, "pos": Vector3(at.x, 0.0, at.y),
			"depth": Prog.depth_at(ri, at.x, at.y), "done": false, "done_t": 0.0,
			"known": false, "node": null, "guard": false, "prog": 0.0, "live": false})


## 在区域 ri 里找一块能放 kind 的平地；找不到返回一个很远的点
func _spot(r: RandomNumberGenerator, ri: int, kind: String, taken: Array[Vector2]) -> Vector2:
	for attempt in 80:
		var at := Vector2.ZERO
		if ri == 0:
			var lo := 250.0 if kind == "vault" else 60.0
			var hi := Data.R0 - 50.0
			var rr := sqrt(r.randf_range(lo * lo, hi * hi))
			at = Vector2.from_angle(r.randf() * TAU) * rr
		else:
			var d: Vector2 = Data.REGIONS[ri]["dir"]
			var lo := Data.R0 + (330.0 if kind == "vault" else 70.0)
			var hi := Data.PLAY_R - 70.0
			var rr := sqrt(r.randf_range(lo * lo, hi * hi))
			at = d.rotated(r.randf_range(-0.62, 0.62)) * rr
		if Data.region_at(at.x, at.y) != ri:
			continue
		var ok := true
		for q: Vector2 in taken:
			if q.distance_to(at) < (55.0 if kind == "vault" else 38.0):
				ok = false
				break
		if not ok:
			continue
		var h := _h(at.x, at.y)
		if h < Data.REGIONS[ri]["water_h"] + 1.5:
			continue      # 云海 / 海面上不放
		var flat := true
		for o: Vector2 in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			if absf(_h(at.x + o.x, at.y + o.y) - h) > 2.6:
				flat = false
				break
		if flat:
			return at
	return Vector2(1.0e9, 1.0e9)


func _h(x: float, z: float) -> float:
	return mgr.level.ground(x, z)


# ---------- 每 0.4 秒：换像、建 / 拆节点、探明、守卫 ----------

func tick(p: Vector3, seek: float) -> void:
	# 被动神识的半径按境界走（shen_shi.gd 的 TIERS「see」，炼气 70 → 大乘 140；2026-11-23 之前写死 70），法宝「识」另乘
	var base := 70.0
	var ss: Variant = mgr.get("shenshi") if mgr != null else null
	if ss != null and is_instance_valid(ss):
		base = float(ss.passive_r())
	var see := base * (1.0 + seek)
	_hot.clear()
	for s: Dictionary in sites:
		# 搜过的点到时间就重新可搜（2026-11-20 数值框架）
		if bool(s["done"]) and clock - float(s.get("done_t", 0.0)) >= float(REFRESH.get(str(s["kind"]), 480.0)):
			_refresh_site(s)
		var b: Vector2 = s["base"]
		var pos: Vector3 = s["pos"]
		if bool(s.get("fixed_y", false)):
			s["live"] = true      # 新图：不循环、不重新落地（点表的 y 就是落脚处）
		else:
			pos = _reimage_site(s, b, p)
		var d := Vector2(pos.x - p.x, pos.z - p.z).length()
		if not bool(s["known"]) and (d < see or (reveal_t > 0.0 and d < 400.0)):
			s["known"] = true
		var n: Variant = s["node"]
		if d < BUILD_R and not is_instance_valid(n):
			s["node"] = _build(s)
		elif d > FREE_R and is_instance_valid(n):
			(n as Node3D).queue_free()
			s["node"] = null
		if s["node"] != null or float(s["prog"]) > 0.0:
			_hot.append(s)
		# 守卫：走近灵药圃 / 坟冢时，有一定机会窜出一两只妖兽（只判一次）
		if not bool(s["guard"]) and not bool(s["done"]) and d < 46.0:
			s["guard"] = true
			var k := str(s["kind"])
			var chance := 0.4 if k == "herb" else (0.55 if k == "grave" else 0.0)
			if _rng.randf() < chance:
				mgr.spawn_guards(pos, int(s["region"]), 1 if k == "herb" else 2, false, false)


## 大世界：搜点换到离主角最近的像、贴地（原 tick 里的那一段）
func _reimage_site(s: Dictionary, b: Vector2, p: Vector3) -> Vector3:
	var img := Data.near2(b, Vector2(p.x, p.z))
	var pos: Vector3 = s["pos"]
	if absf(pos.x - img.x) > 0.5 or absf(pos.z - img.y) > 0.5 or not bool(s["live"]):
		pos = Vector3(img.x, _h(img.x, img.y), img.y)
		s["pos"] = pos
		s["live"] = true
		if is_instance_valid(s["node"]):
			(s["node"] as Node3D).global_position = pos
	return pos


## 每帧：站在搜点旁边读条
func step(dt: float, p: Vector3, hurt: bool, speed: float) -> float:
	clock += dt
	var best: Dictionary = {}
	var bd := INF
	for s: Dictionary in _hot:
		if bool(s["done"]) or not is_instance_valid(s["node"]):
			if float(s["prog"]) > 0.0:
				s["prog"] = maxf(float(s["prog"]) - dt, 0.0)
			continue
		var pos: Vector3 = s["pos"]
		var d := Vector2(pos.x - p.x, pos.z - p.z).length()
		var info: Dictionary = KINDS[str(s["kind"])]
		if d < float(info["r"]) and absf(p.y - pos.y) < 5.0 and d < bd:
			bd = d
			best = s
		elif float(s["prog"]) > 0.0:
			s["prog"] = maxf(float(s["prog"]) - dt * 0.5, 0.0)      # 走开了：慢慢回落
	active = best
	if best.is_empty():
		return 0.0
	var info2: Dictionary = KINDS[str(best["kind"])]
	var t := float(info2["t"])
	var was := float(best["prog"])
	if hurt:
		best["prog"] = maxf(was - 1.5, 0.0)      # 挨一下倒退 1.5 秒（守卫要先清掉，不然宝库开不完）
		return float(best["prog"]) / t
	best["prog"] = was + dt * speed
	if str(best["kind"]) == "vault" and not bool(best.get("alarm", false)):
		best["alarm"] = true
		_vault_alarm(best)
	if float(best["prog"]) >= t:
		_finish(best)
		active = {}
		return 0.0
	return float(best["prog"]) / t


func verb() -> String:
	if active.is_empty():
		return ""
	return str(_look(str(active["kind"]))["verb"])


## 开始破禁：光柱大亮、守卫扑上来（多半带精英），联机时别人也能在小地图上看到
func _vault_alarm(s: Dictionary) -> void:
	var pos: Vector3 = s["pos"]
	mgr.spawn_guards(pos, int(s["region"]), 3, _rng.randf() < 0.65, true)
	mgr.hud.toast("禁制震动，守卫被惊动了！", Color(0.85, 0.55, 1.0))
	mgr.ping(pos, 2)
	SfxLib.play_at("vault_alarm", pos, -3.0)
	var n: Variant = s["node"]
	if is_instance_valid(n) and (n as Node3D).has_meta("beam"):
		LootBeam.site_beam_grow((n as Node3D).get_meta("beam") as MeshInstance3D, 2.2, 1.8)


func _finish(s: Dictionary) -> void:
	s["done"] = true
	s["done_t"] = clock
	s["prog"] = 0.0
	var info: Dictionary = _look(str(s["kind"]))
	var ri := int(s["region"])
	# 2026-11-20 数值框架：按这个点的深度出货（品阶运气）；价值倍数由 mgr.site_loot 按位置乘
	var depth := float(s.get("depth", 0.0))
	var n := _rng.randi_range(int(info["n"][0]), int(info["n"][1]))
	var mk := Prog.mat_k(ri, depth)
	var items: Array = []
	# 新图的掉落加成（map_def 的 zone，第 3 节；大世界恒 0）
	var zb := float(mgr.geo.zone_k(s["pos"])["bonus"]) if mgr.geo != null and mgr.geo.fixed else 0.0
	match str(s["kind"]):
		"herb":
			for i in n:
				items.append(Items.herb(ri if _rng.randf() > 0.12 or ri >= 4 else ri + 1, mk))
			if _rng.randf() < 0.2:
				items.append(Items.herb(mini(ri + 1, 4), mk))      # 2026-12-04：原来两成多一颗修为丹，改成多一株高一阶的灵草
		_:
			items = Items.roll(ri, n, _rng, float(info["bonus"]), depth, zb)
			if Gear.has4(mgr.fx, "scavenger") and _rng.randf() < 0.15:
				items.append_array(Items.roll(ri, 1, _rng, float(info["bonus"]), depth, zb))      # 2026-12-10 拾荒者 4 件：多出一件
	mgr.site_loot(items, s["pos"], "%s" % info["name"], str(s["kind"]))
	_dress_done(s)
	if not _personal():
		mgr.net_send("§s", str(int(s["id"])))


## 别人搜完了（联机）：这边也标成已搜；刷新倒计时从收到这一刻算（本来就是已搜的也重新计时）
func mark_done(id: int) -> void:
	if _personal() or id < 0 or id >= sites.size():
		return
	var s: Dictionary = sites[id]
	s["done_t"] = clock
	if bool(s["done"]):
		return
	s["done"] = true
	s["prog"] = 0.0
	if is_same(active, s):
		active = {}
	_dress_done(s)


## 到时间了：重新可搜（守卫、宝库的警报都重新来过；探明的保留），外观恢复成没搜过的样子（2026-11-20 数值框架）
func _refresh_site(s: Dictionary) -> void:
	s["done"] = false
	s["prog"] = 0.0
	s["guard"] = false
	s.erase("alarm")
	_dress_fresh(s)


## 搜过的样子：灵草拔光、宝箱 / 陶罐收走、光柱熄灭，法阵变暗
func _dress_done(s: Dictionary) -> void:
	var n: Variant = s["node"]
	if not is_instance_valid(n):
		return
	var root: Node3D = n
	for c in root.get_children():
		if c.has_meta("loot"):
			(c as Node3D).visible = false
	if root.has_meta("beam"):
		(root.get_meta("beam") as Node3D).visible = false
	if root.has_meta("ring"):
		_dress_ring(root.get_meta("ring") as MeshInstance3D, str(s["kind"]), true)
	if root.has_meta("label"):
		(root.get_meta("label") as Label3D).modulate = Color(0.7, 0.68, 0.66, 0.6)


## 没搜过的样子（_dress_done 反过来，和 _build 里新建时的参数一致）：东西摆回来、光柱重新亮（宝库警报放大的也缩回去）、法阵和名字回原色
func _dress_fresh(s: Dictionary) -> void:
	var n: Variant = s["node"]
	if not is_instance_valid(n):
		return      # 节点还没建：下次走近时 _build 直接建成没搜过的样子
	var root: Node3D = n
	var col: Color = KINDS[str(s["kind"])]["col"]
	for c in root.get_children():
		if c.has_meta("loot"):
			(c as Node3D).visible = true
	if root.has_meta("beam"):
		var beam: MeshInstance3D = root.get_meta("beam")
		beam.visible = true
		LootBeam.site_beam_grow(beam, 1.0, 1.0)
	if root.has_meta("ring"):
		_dress_ring(root.get_meta("ring") as MeshInstance3D, str(s["kind"]), false)
	if root.has_meta("label"):
		(root.get_meta("label") as Label3D).modulate = Color.WHITE.lerp(col, 0.45)


## 法阵换成搜过 / 没搜过的材质（同种同尺寸的搜点共用两份材质，所以是换材质、不是改参数）
func _dress_ring(ring: MeshInstance3D, kind: String, done: bool) -> void:
	ring.material_override = LootBeam.site_ring_mat(kind, _look(kind)["col"], (ring.mesh as PlaneMesh).size.x * 0.5, done, Vfx.lite)


# ---------- 造型 ----------

func _model(root: Node3D, key: String, size: float, at: Vector3, yaw: float, loot: bool) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = yaw
	if loot:
		holder.set_meta("loot", true)
	root.add_child(holder)
	var info := Models.place(key, holder, Models.shadows)
	if info.is_empty():
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(size, size * 0.8, size) * 0.7
		box.mesh = bm
		box.position.y = bm.size.y * 0.5
		holder.add_child(box)
		return
	var mroot: Node3D = info["root"]
	var bb: AABB = info["aabb"]
	var k := size / maxf(maxf(bb.size.x, bb.size.y), maxf(bb.size.z, 0.01))
	mroot.scale = Vector3.ONE * k
	var c := bb.get_center()
	mroot.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)


func _build(s: Dictionary) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_position = s["pos"]
	var kind := str(s["kind"])
	var info: Dictionary = _look(kind)
	var col: Color = info["col"]
	var ri := int(s["region"])
	var r := RandomNumberGenerator.new()
	r.seed = SEED + int(s["id"]) * 7919
	var ring_r := 2.6
	var skin := _skin(kind, r)
	if not skin.is_empty():
		# 关卡换皮（涩谷：垃圾桶 / 保险箱 / 冰箱…）
		for pr: Array in skin["props"]:
			_model(root, str(pr[0]), float(pr[1]), pr[2], float(pr[3]), bool(pr[4]))
		ring_r = float(skin.get("ring", ring_r))
	else:
		match kind:
			"jar":
				var jn := 2 + r.randi() % 2
				for i in jn:
					var a := TAU * float(i) / float(jn) + r.randf() * 0.6
					_model(root, "jar_painted" if r.randf() < 0.4 else "jar_clay", r.randf_range(0.8, 1.15), Vector3(cos(a), 0.0, sin(a)) * 0.9, r.randf() * TAU, true)
			"herb":
				var key := str(Items.HERB_MODELS[ri])
				for i in 5:
					var a := TAU * float(i) / 5.0 + r.randf() * 0.5
					_model(root, key, r.randf_range(0.7, 1.05), Vector3(cos(a), 0.0, sin(a)) * r.randf_range(0.6, 1.8), r.randf() * TAU, true)
				ring_r = 3.0
			"grave":
				_model(root, "grave_stele", 2.0, Vector3(0.0, 0.0, -0.8), r.randf_range(-0.3, 0.3), false)
				_model(root, "bone", 0.8, Vector3(0.7, 0.0, 0.6), r.randf() * TAU, true)
				_model(root, "jar_clay", 0.7, Vector3(-0.8, 0.0, 0.5), r.randf() * TAU, true)
			"vault":
				_model(root, "altar_rune", 3.0, Vector3.ZERO, r.randf() * TAU, false)
				_model(root, "chest_gold", 1.2, Vector3(0.0, 1.05, 0.0), r.randf() * TAU, true)
				ring_r = 4.2
			"urn":
				_model(root, str(URN_MODELS[ri]), 1.6, Vector3.ZERO, r.randf() * TAU, true)
				ring_r = 2.8
	var beam := LootBeam.site_beam(kind, col, Vfx.lite)
	root.add_child(beam)
	root.set_meta("beam", beam)
	var ring := LootBeam.site_ring(kind, col, ring_r, false, Vfx.lite)
	ring.position.y = 0.12
	root.add_child(ring)
	root.set_meta("ring", ring)
	if Vfx.font != null:
		var l := Label3D.new()
		l.text = str(info["name"])
		l.font = Vfx.font
		l.font_size = 34
		l.pixel_size = 0.006
		l.outline_size = 8
		l.modulate = Color.WHITE.lerp(col, 0.45)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position.y = float(skin.get("lift", 3.6 if kind == "vault" else 2.4))
		l.visibility_range_end = 60.0
		root.add_child(l)
		root.set_meta("label", l)
	if bool(s["done"]):
		_dress_done(s)
	return root


## 关卡给搜点换皮（2026-12-10 涩谷城市搜点）：geo.site_look(kind) → {"name", "verb"} 盖掉 KINDS 里的名字 / 读条字；
## geo.site_props(kind, r) → {"props": [[模型名, 尺寸, 位置, 朝向, 搜完收走?], …], "ring": 法阵半径, "lift": 名字高度}。
## 关卡没有这两个方法（大世界 / 老新图）或返回空 = 原来的样子
func _look(kind: String) -> Dictionary:
	var info: Dictionary = KINDS[kind]
	if mgr != null and mgr.geo != null and mgr.geo.has_method("site_look"):
		var d: Variant = mgr.geo.site_look(kind)
		if d is Dictionary and not (d as Dictionary).is_empty():
			return info.merged(d as Dictionary, true)
	return info


## 关卡说搜点每人一份（geo.site_personal() = true，2026-12-10 涩谷）：搜完不广播、别人搜过也不影响我（各开各的、各自刷新）。
## 大世界 / 沙海 / 天工照旧全房间共用一份、先到先得
func _personal() -> bool:
	return mgr != null and mgr.geo != null and mgr.geo.has_method("site_personal") and bool(mgr.geo.site_personal())


func _skin(kind: String, r: RandomNumberGenerator) -> Dictionary:
	if mgr != null and mgr.geo != null and mgr.geo.has_method("site_props"):
		var d: Variant = mgr.geo.site_props(kind, r)
		if d is Dictionary and (d as Dictionary).has("props"):
			return d as Dictionary
	return {}


# ---------- 小地图 / 自检用 ----------

## 已探明、没搜过、在 range 米内的搜点：[位置, 种类]
func marks(p: Vector3, range_m: float) -> Array:
	var out: Array = []
	for s: Dictionary in sites:
		if not bool(s["known"]) or bool(s["done"]) or not bool(s["live"]):
			continue
		var pos: Vector3 = s["pos"]
		if Vector2(pos.x - p.x, pos.z - p.z).length() < range_m:
			out.append([pos, str(s["kind"])])
	return out


func count_kind(kind: String) -> int:
	var n := 0
	for s: Dictionary in sites:
		if str(s["kind"]) == kind:
			n += 1
	return n


# 联机搜点只复用配置里的显示名和颜色，读条、警戒和刷新全部由房间驱动。
static func room_site(data: Dictionary) -> Dictionary:
	var cfg: Dictionary = KINDS.get(data.get("kind"), {})
	return {"text": str(cfg.get("name", "搜点")) + (" · 已搜" if data.has("readyAt") else ""),
		"color": Color.GRAY if data.has("readyAt") else cfg.get("col", Color.WHITE)}
