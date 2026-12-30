extends RefCounted
## NQ-01 新手任务 · 地点名 → 坐标（设计 _tasks/newbie/DESIGN.md 第 9 节）。关卡挪了东西只改 AT 这一张表。
## 量坐标 / 看附近有哪些怪群和搜点：_tasks/newbie/probe.gd。
## 故意不写 class_name：const Anchor := preload("res://scripts/quest/qs_anchor.gd")。

## 涩谷里的固定点（x, z），高度现问关卡
const AT := {
	"land": Vector2(-720.0, -600.0),         # 新手落点：大鸟居外，面朝北
	"rin": Vector2(-713.0, -626.0),          # 凛：大鸟居下
	"plaza": Vector2(-720.0, -724.0),        # 石板广场
	"shrine": Vector2(-720.0, -784.0),       # 社殿石台
	"ring_1": Vector2(-224.0, -790.0),       # 北侧外圈三个路点：离异象口袋 (240, -720) 至少 120 米
	"ring_2": Vector2(208.0, -848.0),
	"ring_3": Vector2(488.0, -688.0),
	"komachi": Vector2(680.0, -488.0),       # 小满：竹下通南拱门西边的路口，前后两群怪都在 40 米外
	"gacha_tower": Vector2(720.0, -628.0),
	"misaki": Vector2(1008.0, -392.0),       # 阿岬：摩天轮南边的步道，离最近的怪 43 米
}
const TORII := "鸟居"                         # 第一章常亮的那座传送阵，名字里带这个
const SHRINE_R := 130.0                       # 社殿石台这么近的精英算「石台上的精英」
const TOWER_R := 130.0

var main: Node
var level: Node3D = null
var raid: Node = null
var _mob: Variant = null                      # 上次指的那只怪：没死就尽量不换，免得标记来回跳


func on_level(lv: Node3D, r: Node) -> void:
	level = lv
	raid = r
	_mob = null


func spot(name: String) -> Vector3:
	if not AT.has(name) or not is_instance_valid(level):
		return Vector3.INF
	var v: Vector2 = AT[name]
	return Vector3(v.x, float(level.call("floor_at", v.x, v.y)), v.y)


## 任务目标现在在哪：Vector3 / Node3D（会动的怪）/ null（不指路）
func find(name: String, p: Vector3) -> Variant:
	if name == "" or name == "city":
		return null
	if AT.has(name) and name not in ["shrine", "gacha_tower"]:
		var v := spot(name)
		return v if v.is_finite() else null
	if not is_instance_valid(raid):
		return null
	match name:
		"mob":
			return mob(p)
		"site":
			return site(p)
		"shrine":
			var e: Variant = elite(spot("shrine"), SHRINE_R)
			return e if e != null else spot("shrine")
		"gacha_tower":
			var e2: Variant = elite(spot("gacha_tower"), TOWER_R)
			return e2 if e2 != null else spot("gacha_tower")
		"torii_gate":
			var g := torii()
			return g["pos"] if not g.is_empty() else null
		"gate":
			return gate(p)
	return null


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## 最近的小怪；眼前没有就指最近的、还有活怪的刷怪点（精英点不算：新手打不动）
func mob(p: Vector3) -> Variant:
	var best: Variant = null
	var bd := 90.0
	for m: Variant in raid.get("_mobs"):
		if not is_instance_valid(m) or not bool(m.call("is_alive")) or bool(m.get("elite")) or bool(m.get("boss")):
			continue
		var d := _flat((m as Node3D).global_position, p)
		if d < bd:
			bd = d
			best = m
	if is_instance_valid(_mob) and bool(_mob.call("is_alive")) and best != null and _flat((_mob as Node3D).global_position, p) < bd + 12.0:
		return _mob
	_mob = best
	if best != null:
		return best
	var c := camp(p, 420.0, false)
	return _camp_pos(c) if not c.is_empty() else null


## 离 p 最近的刷怪点（want_elite：只要精英点 / 只要普通点），里面还有活的
func camp(p: Vector3, r: float, want_elite: bool, only_alive := true) -> Dictionary:
	var camps: Variant = raid.get("camps")
	if camps == null:
		return {}
	var out := {}
	var bd := r
	var cache: Dictionary = camps.get("_cache")
	for id: Variant in cache:
		var c: Dictionary = cache[id]
		if bool((c["elite"] as Array)[0]) != want_elite or absf(float(c["y"]) - p.y) > 30.0:
			continue
		var b: Vector2 = c["base"]
		var d := b.distance_to(Vector2(p.x, p.z))
		if d < bd and (not only_alive or bool(camps.call("alive", c, 0))):
			bd = d
			out = c
	return out


func _camp_pos(c: Dictionary) -> Vector3:
	var b: Vector2 = c["base"]
	return Vector3(b.x, float(level.call("floor_at", b.x, b.y, float(c["y"]) + 1.0)), b.y)


## at 附近 r 米内的精英：活着的那只，没建出来就指它的刷怪点；一个都没有 = null
func elite(at: Vector3, r: float) -> Variant:
	var best: Variant = null
	var bd := r
	for m: Variant in raid.get("_mobs"):
		if is_instance_valid(m) and bool(m.call("is_alive")) and bool(m.get("elite")) and not bool(m.get("boss")):
			var d := _flat((m as Node3D).global_position, at)
			if d < bd:
				bd = d
				best = m
	if best != null:
		return best
	var c := camp(at, r, true, false)
	return _camp_pos(c) if not c.is_empty() else null


## 那只精英被别人打掉了、还没到复活时间：让它现在就回来（只清本机刷怪点的计时，掉落和经验照旧走原来的结算）
func wake_elite(at: Vector3, r: float) -> void:
	var c := camp(at, r, true, false)
	var camps: Variant = raid.get("camps")
	if c.is_empty() or camps == null or bool(camps.call("alive", c, 0)):
		return
	((camps.get("_dead") as Dictionary).get(int(c["id"]), {}) as Dictionary).erase(0)


## 落点旁边的怪群先歇一阵：新号一落地别在脸前冒怪（只影响本机刷怪点的计时）
func hush(at: Vector3, r: float, secs: float) -> int:
	var camps: Variant = raid.get("camps")
	if camps == null:
		return 0
	var n := 0
	for id: Variant in (camps.get("_cache") as Dictionary):
		var c: Dictionary = (camps.get("_cache") as Dictionary)[id]
		if (c["base"] as Vector2).distance_to(Vector2(at.x, at.z)) < r:
			n += 1
			for slot in (c["defs"] as Array).size():
				camps.call("on_dead", int(id), slot, float(raid.call("world_t")) + secs)
	return n


## 最近的、没搜过的搜点（宝库会引来守卫，不指给新手）
func site(p: Vector3) -> Variant:
	var s: Variant = raid.get("search")
	if s == null:
		return null
	var best: Variant = null
	var bd := 400.0
	for q: Dictionary in s.get("sites"):
		if bool(q["done"]) or str(q["kind"]) == "vault" or absf((q["pos"] as Vector3).y - p.y) > 25.0:
			continue
		var d := _flat(q["pos"], p)
		if d < bd:
			bd = d
			best = q["pos"]
	return best


## 地上最近一件要动手捡的东西（传承材料会自己吸过来、不进背包，不算）；60 米内没有 = null
func loot(p: Vector3) -> Variant:
	var best: Variant = null
	var bd := 60.0
	for pk: Variant in raid.get("_pickups"):
		if not is_instance_valid(pk) or bool(pk.call("is_inh")):
			continue
		var d := (pk as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = pk
	return best


func torii() -> Dictionary:
	if is_instance_valid(raid):
		for e: Dictionary in raid.get("_extracts"):
			if str(e["name"]).contains(TORII):
				return e
	return {}


## 第一章期间鸟居传送阵常亮、免费（传送阵照常轮转，只把这一座补亮；只管本机，联机时要由服务端定）
func keep_torii() -> void:
	var e := torii()
	if e.is_empty():
		return
	if str(e["kind"]) != "gate":
		raid.call("_set_extract_active", e, false)
		e["kind"] = "gate"
		if e.has("base"):
			e["name"] = str(e["base"])
	raid.call("_set_extract_active", e, true)


func gate(p: Vector3) -> Variant:
	var best: Variant = null
	var bd := INF
	for e: Dictionary in raid.get("_extracts"):
		if bool(e["active"]):
			var d := _flat(e["pos"], p)
			if d < bd:
				bd = d
				best = e["pos"]
	return best


## 学院里去涩谷的那座传送门
func hall_gate() -> Variant:
	var hub: Variant = main.get("hub")
	if not is_instance_valid(hub):
		return null
	var i := int(hub.call("gate_index", "city"))
	if i < 0:
		return null
	return ((hub.get("_gate_xf") as Array)[i] as Transform3D) * Vector3(0.0, 0.5, 1.0)
