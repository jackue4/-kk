extends RefCounted
## PH-01 手机系统 · 车库用的车表（展示用的几项；操控数据还是 scripts/vehicle/vh_tune.gd 那一份）。
## 拥有 / 价格 / 品质 / 买车：全听 scripts/vehicle/vh_own.gd。这里只转调，不自己记价格、不自己记拥有。
## 「当前座驾」和每辆车选的涂装只是外观偏好，存在本机 user://phone.cfg。故意不写 class_name。

const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const Air := preload("res://scripts/vehicle/vh_air.gd")       # 飞行器（VA-01 起能召唤、能飞）
const AirTune := preload("res://scripts/vehicle/va_tune.gd")  # 飞行器操控档案（升限从这里取）
const AIR_GROUP := "飞行器"
const CFG := "user://phone.cfg"

## 车是 vh_tune.ORDER 里那几台（载具那边加了车，这里自动跟上；下面几张表没写到的车用兜底值）
## 0-100 公里/时 实测秒数（track_test.gd 实测，2026-12-17 八台）
const ZERO100 := {"meteor": 2.05, "wolf": 1.83, "cat": 1.88, "wild": 2.38, "twist": 1.95, "pioneer": 2.00, "duck": 2.12, "pump": 2.12}
const TAG := {"meteor": "超跑", "wolf": "肌肉", "cat": "街车", "wild": "越野", "twist": "玩具", "pioneer": "三轮", "duck": "观光", "pump": "魔法"}
## 车身主色（贴图里占得最多的那一块），涂装色块 = 它按 vh_tune 的 skins 转色相
const BASE := {"meteor": Color("ce9e36"), "wolf": Color("78489e"), "cat": Color("d38a4c"), "wild": Color("c6b224"),
	"twist": Color("c9983c"), "pioneer": Color("e3ad60"), "duck": Color("db982f"), "pump": Color("c89c5e"),
	"bamboo": Color("3cc3de"), "sword": Color("ca7846"), "jet": Color("d0af2d"), "kite": Color("997839")}
const Own := preload("res://scripts/vehicle/vh_own.gd")


## 车库里的：车按价格从低到高，飞行器排在后面（vh_own.ids）
static func ids() -> Array:
	return Own.ids(true)


static func is_air(id: String) -> bool:
	return Own.is_air(id)


## 能不能召唤出来开（VA-01 起飞行器也都能）
static func usable(id: String) -> bool:
	return Air.usable(id) if is_air(id) else true


## 类型筛选（下拉列表用）：车按 ORDER 去重，飞行器合成一项「飞行器」放最后
static func kinds() -> Array:
	var out: Array = []
	for id: String in Tune.ORDER:
		var k := str(Tune.of(id)["kind"])
		if not out.has(k):
			out.append(k)
	out.append(AIR_GROUP)
	return out


static func of(id: String) -> Dictionary:
	if is_air(id):
		var a: Dictionary = Air.of(id)
		var ash: Array = a["show"]
		return {"id": id, "name": str(a["name"]), "kind": str(a["kind"]), "group": AIR_GROUP, "tag": "飞行", "air": true,
			"desc": str(a.get("desc", "")), "top": int(a["top"]), "acc": 0.0, "show": ash, "handle": int(ash[2]),
			"ceil": int(roundf(float(AirTune.of(id).get("ceil", 0.0)))),
			"skins": (a["skins"] as Array).size(), "price": Own.price(id), "box": a["box"],
			"q_name": Own.q_name(id), "q_col": Own.q_color(id)}
	var d: Dictionary = Tune.of(id)
	var sh: Array = d["show"]
	return {"id": id, "name": str(d["name"]), "kind": str(d["kind"]), "group": str(d["kind"]), "air": false, "desc": "",
		"tag": str(TAG.get(id, str(d["kind"]).left(2))),
		"top": int(roundf(float(d["top"]) * 3.6)), "acc": float(ZERO100.get(id, 0.0)), "show": sh,
		"handle": int(sh[2]), "skins": (d["skins"] as Array).size(), "price": Own.price(id), "box": d["box"],
		"q_name": Own.q_name(id), "q_col": Own.q_color(id)}


static func owned(id: String) -> bool:
	return Own.owned(id)


static func owned_count() -> int:
	return Own.owned_count(true)


## 买不了的原因（"" = 能买）：还差多少信用点 / 已经拥有 / 没有这辆车
static func why_not(id: String) -> String:
	return Own.why_not(id)


## 还差多少信用点（0 = 够了）
static func short(id: String) -> int:
	return Own.short(id)


## 第 k 档涂装的转色相（车和飞行器都是 vh_body 材质的 hue）
static func hue(id: String, k: int) -> float:
	var sk: Array = Air.of(id)["skins"] if is_air(id) else Tune.of(id)["skins"]
	return float(sk[posmod(k, sk.size())])


static func swatch(id: String, k: int) -> Color:
	var sk: Array = Air.of(id)["skins"] if is_air(id) else Tune.of(id)["skins"]
	var c: Color = BASE.get(id, Color("cc4444"))
	var h := fposmod(c.h + float(sk[posmod(k, sk.size())]), 1.0)
	return Color.from_hsv(h, clampf(c.s * 1.05, 0.0, 1.0), clampf(c.v * 1.05, 0.0, 1.0))


# ---------------------------------------------------------------- 本机偏好

static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(CFG)
	return c


static func current() -> String:
	if Own.ride_ready():
		return Own.ride_car()
	var id := str(_cfg().get_value("car", "id", ""))
	if Tune.CARS.has(id) and owned(id):
		return id
	for o: String in Tune.ORDER:
		if owned(o):
			return o
	return str(Tune.ORDER[0])


static func skin_of(id: String) -> int:
	if Own.ride_ready():
		return Own.ride_skin(id)
	return int(_cfg().get_value("car", "skin_" + id, 0))


## id = 当前座驾，"" = 只存涂装、不动座驾
static func save(id: String, skins: Dictionary) -> void:
	if Own.ride_ready():
		Own.save_ride(id, skins)
		return
	var c := _cfg()
	if id != "":
		c.set_value("car", "id", id)
	for k: String in skins:
		c.set_value("car", "skin_" + k, int(skins[k]))
	c.save(CFG)
