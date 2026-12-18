extends RefCounted
## VS-01 载具 · 拥有、品质、价格、买车（2026-12-17）。负责人：「所有玩家默认给喵喵开，其它的载具全部需要解锁购买，消耗游戏中的灵石购买……
##   根据不同品质的车，价格不一样，不能卖太便宜了，汽车解锁是游戏内的一个目标驱动」；飞行器系统还没做，先占位（vh_air.gd）。
##
## 防作弊（需人工确认 → 负责人 2026-12-17 已确认「过渡期本机扣费」）：服务端存档还没接管（服务端专项 PF-36a），灵石和坊市买卖都在本机存档里。
##   买车 = 扣灵石 + 记拥有，**只走 buy() 这一个入口**，一次改完、一次存盘；已登记进服务端专项计划第 1.4 节迁移清单（W3），
##   PF-36c 接管时只把 buy() 换成发意图、owned() 换成读服务端下发的拥有表，界面不用改。
## 存档：Profile.data()["garage"] = {"own": [买到的车 / 飞行器 id]}（喵喵不记，永远有）。读档原样保留不认识的顶层键（raid_profile._load），这里自己核对。
## 「当前座驾」和涂装是外观偏好，不在这里（手机车库存本机 user://phone.cfg）。
## 自检 / GM：命令行带 --cars-all 时全部当已拥有（不写存档）；F10 GM 面板召车不查拥有（调试用）。
## 故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const Air := preload("res://scripts/vehicle/vh_air.gd")

const DEFAULT := "cat"          # 人人都有的那辆：喵喵
## 品质：沿用游戏里的品质名（史诗紫 / 传说橙），往上加神话红、至臻白金；档位取迷你世界官方品质（itemdef.csv 的 QualityLevel 4~7）
const Q_NAME := ["史诗", "传说", "神话", "至臻"]
const Q_COL: Array[Color] = [Color("9a5cff"), Color("ff962a"), Color("ff4d5e"), Color("dfe8f5")]
## 价格（灵石）按品质定。参考：数值模拟（_tasks/numbers_sim/life_result_v4.json 的 ls_in）每个段位累计灵石收入约
##   0.3 万 / 0.7 万 / 2.5 万 / 7.3 万 / 26.7 万 / 42.3 万 —— 史诗车大约共鸣者前后买得起，至臻要攒到领域者以后，是一路攒灵石的长期目标。
##   飞行器比同品质的车贵（赶路快得多，飞行系统做好后再按手感核价）。
const CAR_PRICE := [38800, 88800, 168800, 328800]
const AIR_PRICE := [68800, 128800, 258800, 488800]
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


## 价格（灵石）；默认那辆 = 0
static func price(id: String) -> int:
	if id == DEFAULT:
		return 0
	return int((AIR_PRICE if is_air(id) else CAR_PRICE)[quality(id)])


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
	if id == DEFAULT or _cars_all():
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


## 为什么买不了（"" = 能买）。界面拿它决定按钮能不能点、红字写什么
static func why_not(id: String) -> String:
	if not known(id):
		return "没有这辆车"
	if owned(id):
		return "已经拥有"
	if Profile.lingshi() < price(id):
		return "灵石不足"
	return ""


## 买：唯一会扣灵石、写拥有的地方。成功返回 ""，否则返回原因（why_not 那几句）。
## 过渡期在本机存档里一次改完、存一次盘；服务端接管后换成发意图、等服务端回结果（PF-36c，见文件头）
static func buy(id: String) -> String:
	var why := why_not(id)
	if why != "":
		return why
	var d: Dictionary = Profile.data()
	var g := _store()
	d["lingshi"] = Profile.lingshi() - price(id)
	(g["own"] as Array).append(id)
	Profile.save()
	return ""
