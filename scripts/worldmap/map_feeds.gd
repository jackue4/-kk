extends RefCounted
## 现有玩法 → 地图标记：把搜打撤管理器（raid_manager）和没有管理器的关卡（level_minimap）手上的东西翻成标记。
## 以前这些全写在小地图的 _draw 里。新系统不用往这里加，自己调 map_markers.gd 登记就行。
## 看得到多远照旧：怪和敌对玩家只到 SIGHT 米，不因为有了世界地图就变成全图透视。
## 故意不写 class_name。

const Marks := preload("res://scripts/worldmap/map_markers.gd")
const Data := preload("res://scripts/raid_data.gd")

const SIGHT := 260.0
const NEAR_EXITS := 2
const BOSS_SIGHT := 520.0        # 首领多远以内在小地图上贴边指方向


static func _arr(mgr: Object, field: String) -> Array:
	var v: Variant = mgr.get(field)
	return v if v is Array else []


static func raid(b: Marks.Batch, mgr: Node) -> void:
	if not is_instance_valid(mgr):
		return
	var me := b.center
	_units(b, mgr, me)
	_bosses(b, mgr, me)
	_people(b, mgr, me)
	_loot(b, mgr, me)
	_exits(b, mgr)
	_sensed(b, mgr)


static func _far(a: Vector3, c: Vector3) -> float:
	return Vector2(a.x - c.x, a.z - c.z).length()


static func _units(b: Marks.Batch, mgr: Node, me: Vector3) -> void:
	for m: Variant in _arr(mgr, "_mobs"):
		_unit(b, m, me)
	var pup: Variant = mgr.get("_puppets")
	if pup is Dictionary:
		for m: Variant in (pup as Dictionary).values():
			_unit(b, m, me)
	for d: Variant in _arr(mgr, "_dots"):
		if _far(d, me) <= SIGHT:
			b.put("mob", d)


static func _unit(b: Marks.Batch, m: Variant, me: Vector3) -> void:
	if not is_instance_valid(m) or not m.is_alive() or m.boss:
		return
	var p: Vector3 = m.global_position
	if _far(p, me) <= SIGHT:
		b.put("elite" if m.elite else "mob", p)


static func _bosses(b: Marks.Batch, mgr: Node, me: Vector3) -> void:
	var i := -1
	for e: Variant in _arr(mgr, "_bosses"):
		i += 1
		if not e is Dictionary or int((e as Dictionary).get("state", 2)) == 2:
			continue
		var live := int(e["state"]) == 1 and is_instance_valid(e["node"])
		var p: Vector3 = (e["node"] as Node3D).global_position if live else e["pos"]
		var far := _far(p, me) > BOSS_SIGHT
		if b.hud and far:
			continue
		var field := bool((e as Dictionary).get("field", false))
		var m := b.put("elite" if field else ("boss" if live else "lair"), p, "boss:%d" % i)
		if field:
			m.size = 16.0
			m.prio = 44
			m.dim = not live
			m.name = "精英首领"
		var nm := str((e as Dictionary).get("name", ""))
		if nm != "":
			m.name = nm
		m.fog = far          # 远处的要先去过那一带


static func _people(b: Marks.Batch, mgr: Node, me: Vector3) -> void:
	for f: Variant in _arr(mgr, "_rivals"):
		if is_instance_valid(f) and f.is_alive() and _far(f.global_position, me) <= SIGHT:
			_named(b.put("foe" if f.hostile else "rival", f.global_position), f)
	for f: Variant in _arr(mgr, "_allies"):
		if is_instance_valid(f):
			_named(b.put("mate", f.global_position, "mate:ai:%d" % f.get_instance_id()), f)
	if mgr.has_method("net_on") and mgr.net_on():
		for id: int in mgr.net.remotes.keys():
			var r: Variant = mgr.net.remotes[id]
			if not is_instance_valid(r) or not r.is_alive():
				continue
			if r.has_method("stealthed") and bool(r.call("stealthed")):
				continue      # 隐身中的敌方玩家不画
			if r.mate:
				_named(b.put("mate", r.global_position, "mate:%d" % id), r)
			elif _far(r.global_position, me) <= SIGHT:
				_named(b.put("foe", r.global_position), r)


static func _named(m: Marks.Mark, who: Object) -> void:
	var s: Variant = who.get("display_name")
	if s is String and s != "":
		m.name = s


static func _loot(b: Marks.Batch, mgr: Node, me: Vector3) -> void:
	for pk: Variant in _arr(mgr, "_pickups"):
		if not is_instance_valid(pk):
			continue
		var m := b.put("chest" if pk.is_chest() else "drop", pk.global_position)
		m.col = Data.TIER_COLORS[int(pk.tier())]
	var se: Variant = mgr.get("search")
	if se != null and is_instance_valid(se):
		for q: Array in se.marks(me, 480.0 if b.hud else 1.0e9):      # 只给探明了、还没搜过的
			var k := str(q[1])
			b.put("gather" if k == "herb" else (k if k in ["jar", "grave", "vault", "urn"] else "jar"), q[0])


## 撤离点：亮着的才给
static func _exits(b: Marks.Batch, mgr: Node) -> void:
	if mgr.has_method("ex_col"):
		var rows: Array = []
		var i := -1
		for e: Dictionary in _arr(mgr, "_extracts"):
			i += 1
			if bool(e.get("active", true)):
				rows.append([_far(e["pos"], b.center), i, e])
		rows.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
		for n in rows.size():
			var e: Dictionary = rows[n][2]
			var k := str(e.get("kind", "gate"))
			var id := "exit:%s" % str(e.get("id", rows[n][1]))
			# 小地图只给最近两座贴边指方向，六七座全贴着边谁也看不清
			if b.hud and n >= NEAR_EXITS and k != "rift" and id != b.follow and not b.sees(e["pos"]):
				continue
			var m := b.put("rift" if k == "rift" else "extract", e["pos"], id)
			m.edge = n < NEAR_EXITS or k == "rift"
			m.col = mgr.call("ex_col", k)
			if str(e.get("name", "")) != "":
				m.name = str(e["name"])
	for pg: Variant in _arr(mgr, "pings"):
		if pg is Array:
			var m := b.put("ping", pg[0])
			var kind := clampi(int(pg[1]), 0, 2)
			m.name = ["有人在撤离", "空间裂隙", "宝库被打开"][kind]
			m.col = [Color(1.0, 0.95, 0.85), Color(0.85, 0.55, 1.0), Color(0.82, 0.5, 1.0)][kind]


## 刚扫到的东西：按各自颜色一圈圈闪，最后一秒半淡掉
static func _sensed(b: Marks.Batch, mgr: Node) -> void:
	var ss: Variant = mgr.get("shenshi")
	if ss == null or not is_instance_valid(ss):
		return
	for q: Array in ss.map_marks():
		var m := b.put("sensed", q[0], "", float(q[5]) >= 6.0)      # 要紧的出了范围也贴边指方向
		m.col = q[1]
		m.alpha = 1.0 - clampf((float(q[2]) - (float(q[3]) - 1.5)) / 1.5, 0.0, 1.0)
