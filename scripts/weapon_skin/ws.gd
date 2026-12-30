extends RefCounted
## 剑光外观：八套剑气（2026-12-28 用户给的特效，本体在 fx/sword_light、fx/sword_flight）。
## 极光是默认，人人都有；另外七套在商店用信用点买。只换普攻刀光和 E 剑气的样子，不碰任何伤害、判定和时机。
##
## 联机：买、换都由服务端记在账号 blade 里（[正在用的, 买到的…]），这里只读确认过的结果。同场的人用哪套由 game:actors 的 blade 下发。
## 单机：写本机存档 Profile.data()["blade"] = {"own": [], "on": ""}。
## 价格在 economy/econ_rules.gd 的 SWORD_SKINS，和服务端同一张表。画面在 ws_stage.gd。故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")

const DEFAULT := "aurora"
## 顺序就是画面号（0 = 默认），随技能画面一起传，只能往后加。
const ORDER: Array[String] = ["aurora", "gold", "ice", "verdant", "thunder", "blaze", "nocturne", "neon"]
## style = 特效里的第几套，q = 品质（0 史诗 1 传说 2 神话 3 至臻，名字和颜色用 vh_own 那一份），col / hi / low = 主色 / 亮色 / 暗色
const SKINS := {
	"aurora": {"style": 5, "q": 0, "name": "极光", "desc": "青蓝到淡紫的两尖弯光；刃身半透，像一片极光", "col": Color("35b4ff"), "hi": Color("a8f3ff"), "low": Color("4a1bb8")},
	"gold": {"style": 0, "q": 0, "name": "鎏金", "desc": "熔金一样的厚刃；内侧是撕开的暗金箔", "col": Color("ff9a26"), "hi": Color("ffe9a0"), "low": Color("8a2a04")},
	"ice": {"style": 6, "q": 0, "name": "冰棱", "desc": "折面分明的冰晶刃；硬转折，带碎冰", "col": Color("86a4ff"), "hi": Color("dff4ff"), "low": Color("3a1c9c")},
	"verdant": {"style": 2, "q": 1, "name": "萤雷", "desc": "两片翠绿叶刃合拢飞行；中间连着黄绿电弧", "col": Color("35f08a"), "hi": Color("e2ff7a"), "low": Color("0c6a3a")},
	"thunder": {"style": 1, "q": 1, "name": "紫电", "desc": "折角的紫蓝刃；边上不停跳着分叉电光", "col": Color("7a5cff"), "hi": Color("9fdcff"), "low": Color("240a80")},
	"blaze": {"style": 3, "q": 2, "name": "流火", "desc": "卷起来的火舌刃；拖出长长的火星", "col": Color("ff4a1c"), "hi": Color("ffc55a"), "low": Color("7a0a04")},
	"nocturne": {"style": 7, "q": 2, "name": "夜弦", "desc": "墨色月牙加两根亮弦；命中时弦会绷断", "col": Color("b45cff"), "hi": Color("ff9ad8"), "low": Color("1c0650")},
	"neon": {"style": 4, "q": 3, "name": "霓虹", "desc": "洋红和青蓝两片光刃对剪；带点阵和扫描线", "col": Color("ff3ec0"), "hi": Color("4fe0ff"), "low": Color("2a12b0")},
}
## 画面号塞在技能画面的 roll 里传：+ 1e6 × (画面号 + 8 × 是不是自己放的)。单精度也装得下。
const UNIT := 1000000.0


static func known(id: String) -> bool:
	return SKINS.has(id)


static func index(id: String) -> int:
	return maxi(ORDER.find(id), 0)


static func row(i: int) -> Dictionary:
	return SKINS[ORDER[i if i >= 0 and i < ORDER.size() else 0]]


static func style(i: int) -> int:
	return int(row(i)["style"])


static func col(i: int) -> Color:
	return row(i)["col"]


## 刀光用的四色 [芯, 浅, 主, 深]，和 cg_m1_fx.pal4 同一个摆法
static func pal4(i: int) -> Array:
	var r := row(i)
	return [Color.WHITE.lerp(r["hi"], 0.18), r["hi"], r["col"], r["low"]]


## 飞剑的三色 [芯, 剑身, 勾边]。kind 1 = 夹在里面的那一柄，用亮色
static func sword_cols(i: int, kind: int) -> Array:
	var r := row(i)
	return [Color.WHITE.lerp(r["hi"], 0.25), r["hi"] if kind == 1 else r["col"], r["low"]]


static func pack(i: int, own: bool) -> float:
	return UNIT * float(clampi(i, 0, ORDER.size() - 1) + (8 if own else 0))


## 拆开 roll：[画面号, 是不是自己放的, 原来的 roll]
static func unpack(roll: float) -> Array:
	var c := int(floorf(maxf(roll, 0.0) / UNIT))
	return [mini(c & 7, ORDER.size() - 1), c >= 8, fmod(maxf(roll, 0.0), UNIT)]


# ---------------------------------------------------------------- 拥有和使用

static func _store() -> Dictionary:
	var d: Dictionary = Profile.data()
	var raw: Variant = d.get("blade")
	var b: Dictionary = raw if raw is Dictionary else {}
	var own: Array = []
	if b.get("own") is Array:
		for v: Variant in b["own"]:
			if v is String and Econ.SWORD_SKINS.has(v) and not own.has(v):
				own.append(v)
	b["own"] = own
	if not own.has(b.get("on")):
		b["on"] = DEFAULT
	d["blade"] = b
	return b


static func _remote_row() -> Array:
	return Profile._field("blade", [DEFAULT]) as Array


static func owned(id: String) -> bool:
	if id == DEFAULT:
		return true
	if Profile.is_remote():
		return _remote_row().find(id, 1) > 0
	return (_store()["own"] as Array).has(id)


## 现在用的是哪一套
static func worn() -> String:
	var id := DEFAULT
	if Profile.is_remote():
		var r := _remote_row()
		id = str(r[0]) if not r.is_empty() else DEFAULT
	else:
		id = str(_store()["on"])
	return id if known(id) else DEFAULT


static func own_index() -> int:
	return index(worn())


static func price(id: String) -> int:
	return Econ.skin_price(id)


## 单机买 / 换。联机走 economy/trade.gd 的 buy_skin / wear_skin。返回 "" = 成了
static func buy(id: String) -> String:
	if Profile.is_remote():
		return "正在核对账号"
	if not Econ.SWORD_SKINS.has(id):
		return "没有这套剑光"
	if owned(id):
		return "已经拥有了"
	if Profile.lingshi() < price(id):
		return "信用点不足"
	var b := _store()
	Profile.data()["lingshi"] = Profile.lingshi() - price(id)
	(b["own"] as Array).append(id)
	b["on"] = id
	Profile.save()
	return ""


static func wear(id: String) -> String:
	if Profile.is_remote():
		return "正在核对账号"
	if not known(id) or not owned(id):
		return "还没有这套剑光"
	_store()["on"] = id
	Profile.save()
	return ""


## 格子是自己画的，画完不留引用，图要在这里拿住
static var _icons := {}


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		_icons[id] = load("res://assets/weapon_skin/%s.webp" % id) as Texture2D
	return _icons[id]
