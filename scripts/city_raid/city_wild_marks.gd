extends Node3D
## 涩谷城外大世界（CW-01，2026-12-16）· 宝地的路标：每处宝地（city_wild.SPOTS）的宝舱 / 金库还没搜时，天上立一道很细的光柱，站在城里、天上都看得见；
## 搜完就灭，刷新（900 秒）了再亮。每种颜色一个 MultiMesh、共两次绘制，没有每帧开销（0.5 秒看一次搜没搜）。
## 走近 320 米以内，宝地直接标到小地图上（平时要走到 70 米才探明）。由 city_raid.after_manager 建。故意不写 class_name。

const LootBeam := preload("res://scripts/loot_beam.gd")      # 2026-12-16 和掉落物 / 搜点的光柱一套（原来自带一个 city_wild_beam 着色器，删了）
const OFF := Vector3(0.0, -9000.0, 0.0)      # 灭着的那根挪到地底下
const COL := {"urn": Color(1.0, 0.78, 0.32), "vault": Color(0.82, 0.55, 1.0)}
const TALL := 150.0
const KNOWN_R := 320.0

var mgr: Node = null               # raid_manager
var geo: RefCounted = null
var marks: Array = []              # [{pos, kind, name, site（search.sites 里的那一项）, on}]
var _mms := {}                     # 种类 → MultiMesh（两种颜色各一个）
var _t := 0.0


func setup(manager: Node, g: RefCounted) -> void:
	mgr = manager
	geo = g
	name = "WildMarks"


func _link() -> void:
	var search: Variant = mgr.get("search")
	if search == null or not is_instance_valid(search):
		return
	var by := {}
	for s: Dictionary in (search as Node).get("sites"):
		by[s["pos"]] = s
	for sp: Dictionary in (geo.get("wild") as RefCounted).call("spots"):
		for e: Array in sp["sites"]:
			if COL.has(str(e[0])) and by.has(e[1]):
				marks.append({"pos": e[1], "kind": str(e[0]), "name": str(sp["name"]), "site": by[e[1]], "on": true})
	if marks.is_empty():
		return
	for kind: String in COL:
		var mine: Array = marks.filter(func(m: Dictionary) -> bool: return str(m["kind"]) == kind)
		if mine.is_empty():
			continue
		# 近处（14 → 60 米）淡掉，交给搜点自己那根；远了放粗，几百米外还是看得清的一道
		var one := LootBeam.column(COL[kind], TALL, 3.6, {"tall": 5.0, "strands": 1.0, "motes": 0.0, "pulse": 1.0, "power": 1.05,
				"near_fade": Vector2(14.0, 60.0), "near_d": 60.0, "far_d": 1600.0, "far_k": 7.0}, "wild|" + kind)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = one.mesh
		mm.instance_count = mine.size()
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = one.material_override
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-2100.0, -20.0, -2100.0), Vector3(4200.0, 420.0, 4200.0))
		mi.set_meta("shenshi_ghost", true)
		add_child(mi)
		one.free()
		_mms[kind] = mm
		for i in mine.size():
			(mine[i] as Dictionary)["i"] = i
			_light(mine[i], true)


func _light(m: Dictionary, on: bool) -> void:
	var at: Vector3 = (m["pos"] as Vector3) + Vector3(0.0, TALL * 0.5, 0.0)
	(_mms[m["kind"]] as MultiMesh).set_instance_transform(int(m["i"]), Transform3D(Basis.IDENTITY, at if on else OFF))


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or mgr == null or not is_instance_valid(mgr):
		return
	_t = 0.5
	if _mms.is_empty():
		if marks.is_empty():
			_link()
		return
	var pl: Variant = mgr.get("player")
	var p: Vector3 = (pl as Node3D).global_position if is_instance_valid(pl) else Vector3.INF
	for i in marks.size():
		var m: Dictionary = marks[i]
		var s: Dictionary = m["site"]
		var on := not bool(s["done"])
		if on != bool(m["on"]):
			m["on"] = on
			_light(m, on)
		if not bool(s["known"]) and p.is_finite() and p.distance_to(m["pos"]) < KNOWN_R:
			s["known"] = true
