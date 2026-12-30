extends RefCounted
## VS-01 载具 · 拥有、品质、价格、买车。喵喵人人都有，其它的车和飞行器都要用信用点买，是一路攒钱的长期目标。
##
## 联机：拥有表和余额只读服务端确认过的账号，buy() 只发一条意图，扣没扣、给没给以确认后的账号为准（ECON-V4）。
## 编辑器单机：买车改本机存档 Profile.data()["garage"] = {"own": [买到的车 / 飞行器 id]}（喵喵不记，永远有）。
## 「当前座驾」和涂装是外观偏好：单机存本机 user://phone.cfg（phone/ph_cars.gd），联机跟账号走，见下面 ride_*。
## 自检 / GM：单机命令行带 --cars-all 时全部当已拥有（不写存档）；F10 GM 面板召车不查拥有（调试用）。
## 故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const Air := preload("res://scripts/vehicle/vh_air.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")

const DEFAULT := "cat"          # 人人都有的那辆：喵喵
## 品质：沿用游戏里的品质名（史诗紫 / 传说橙），往上加神话红、至臻白金；档位取迷你世界官方品质（itemdef.csv 的 QualityLevel 4~7）
const Q_NAME := ["史诗", "传说", "神话", "至臻"]
const Q_COL: Array[Color] = [Color("9a5cff"), Color("ff962a"), Color("ff4d5e"), Color("dfe8f5")]
## 每台的品质（0 史诗 1 传说 2 神话 3 至臻）。官方：小汽车 / 喵萌 / 扭扭车 紫，战狼 / 先行者 / 竹蜻蜓 橙，御剑 / 勇士战机 红，狂野四驱 / 观光车 / 南瓜车 / 逸韵飞鸢 白金
const QUALITY := {"meteor": 0, "cat": 0, "twist": 0, "wolf": 1, "pioneer": 1, "wild": 3, "duck": 3, "pump": 3,
	"bamboo": 1, "sword": 2, "jet": 2, "kite": 3}

static var _all := -1


## 认不认识这个 id（车或飞行器）
static func known(id: String) -> bool:
	return Tune.CARS.has(id) or Air.AIRS.has(id)


static func is_air(id: String) -> bool:
	return Air.AIRS.has(id)


## 全部能买 / 能开的东西：车在前（按价格从低到高，同价按车表顺序），飞行器在后
static func ids(with_air := true) -> Array:
	var out: Array = []
	for id: String in Tune.ORDER:
		out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		return price(a) < price(b) or (price(a) == price(b) and Tune.ORDER.find(a) < Tune.ORDER.find(b)))
	if with_air:
		for id: String in Air.ORDER:
			out.append(id)
	return out


static func quality(id: String) -> int:
	return int(QUALITY.get(id, 0))


static func q_name(id: String) -> String:
	return str(Q_NAME[quality(id)])


static func q_color(id: String) -> Color:
	return Q_COL[quality(id)]


## 价格（信用点），统一在经济表里定；默认那辆 = 0
static func price(id: String) -> int:
	return Econ.vehicle_price(id)


# ---------------------------------------------------------------- 拥有

static func _store() -> Dictionary:
	var d: Dictionary = Profile.data()
	if not (d.get("garage") is Dictionary):
		d["garage"] = {}
	var g: Dictionary = d["garage"]
	var own: Array = []
	if g.get("own") is Array:
		for v: Variant in g["own"]:      # 读档核对：只留认识的 id、去重
			if v is String and known(str(v)) and str(v) != DEFAULT and not own.has(str(v)):
				own.append(str(v))
	g["own"] = own
	return g


static func _cars_all() -> bool:
	if _all < 0:
		_all = 1 if OS.get_cmdline_user_args().has("--cars-all") else 0
	return _all == 1


static func owned(id: String) -> bool:
	if id == DEFAULT:
		return true
	if Profile.is_remote():
		return (Profile._field("garage", []) as Array).has(id)
	if _cars_all():
		return known(id)
	return (_store()["own"] as Array).has(id)


## 拥有的车（不含飞行器），按 Tune.ORDER
static func owned_cars() -> Array:
	return Tune.ORDER.filter(func(id: String) -> bool: return owned(id))


static func owned_count(with_air := false) -> int:
	return ids(with_air).filter(func(id: String) -> bool: return owned(id)).size()


## 想开 want：有就是它，没有就回到喵喵
static func pick(want: String) -> String:
	return want if Tune.CARS.has(want) and owned(want) else DEFAULT


## 车表顺序里下一辆拥有的车（手柄换车用）
static func next_owned(from: String) -> String:
	var n := Tune.ORDER.size()
	var i := Tune.ORDER.find(from)
	for k in range(1, n + 1):
		var id: String = Tune.ORDER[posmod(i + k, n)]
		if owned(id):
			return id
	return DEFAULT


## 还差多少信用点（0 = 够了）
static func short(id: String) -> int:
	return maxi(price(id) - Profile.lingshi(), 0)


## 为什么买不了（"" = 能买）。界面拿它决定按钮能不能点、红字写什么
static func why_not(id: String) -> String:
	if not known(id):
		return "没有这辆车"
	if owned(id):
		return "已经拥有"
	if Profile.is_remote() and not Profile.remote_ready():
		return "正在核对账号"
	if short(id) > 0:
		return "还差 %s 信用点" % VK.fmt_int(short(id))
	return ""


## 买，全游戏只有这一个入口。返回 "" = 单机已经买到、联机已经把请求发出去；否则返回没买成的原因。
## 联机时车和余额都要等账号确认后才变，调用方拿 Profile.remote_actions().pending_request_id() 等这一笔的结果
static func buy(id: String) -> String:
	var actions := Profile.remote_actions()
	if Profile.is_remote() and actions != null and actions.busy():
		# 上一笔结果不明时，再点一次只核对账号，不重发购买
		if actions.pending_request_id().is_empty():
			actions.refresh()
		return "正在核对账号，请稍候"
	var why := why_not(id)
	if why != "":
		return why
	if Profile.is_remote():
		return "" if actions != null and actions.buy_vehicle(id) else "回主城才能买载具"
	var d: Dictionary = Profile.data()
	var g := _store()
	d["lingshi"] = Profile.lingshi() - price(id)
	(g["own"] as Array).append(id)
	Profile.save()
	return ""


# ---------------------------------------------------------------- 联机的座驾和涂装

## 账号里记的座驾和涂装到了没有。false = 单机，或者还没收到：照旧用本机那份
static func ride_ready() -> bool:
	return Profile.is_remote() and not Profile.remote_notes().is_empty()


## 当前座驾；没选过、或者那辆不是自己的 → 喵喵
static func ride_car() -> String:
	return pick(str((Profile.remote_notes().get("ride", {}) as Dictionary).get("car", "")))


static func ride_skin(id: String) -> int:
	return int(((Profile.remote_notes().get("ride", {}) as Dictionary).get("skins", {}) as Dictionary).get(id, 0))


## id = "" 只存涂装、不动座驾。服务端会再核对一遍是不是自己的车；飞行器不当座驾
static func save_ride(id: String, skins: Dictionary) -> void:
	if not ride_ready():
		return
	var old: Dictionary = Profile.remote_notes().get("ride", {})
	var next: Dictionary = (old.get("skins", {}) as Dictionary).duplicate()
	for k: Variant in skins:
		if known(str(k)):
			next[str(k)] = clampi(int(skins[k]), 0, 3)
	var car := id if Tune.CARS.has(id) and owned(id) else str(old.get("car", ""))
	if car == str(old.get("car", "")) and next == old.get("skins", {}):
		return
	Profile.remote_note("ride", {"car": car, "skins": next})
