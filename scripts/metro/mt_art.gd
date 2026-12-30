extends RefCounted
## UI-01 公用套件的图：底纹、武器、店长在主包 assets/ui/metro，29 张传承吊卡在内容包 common_cards。
## 吊卡按需取：card_pack() 借包，card() 拿一张（包没到就是 null，画圆图标顶着），关页 release()。重裁见 _tasks/metro/make_art.py。
## 故意不写 class_name。

const UiStyle := preload("res://scripts/ui_style.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const VK := preload("res://scripts/vivid/vk.gd")

const DIR := "res://assets/ui/metro/"
const PACK := "common_cards"
const CELL := 192.0
const COLS := 6
## print.webp 里的格子，6 列。一色的印花，颜色画的时候染。前 18 个是都市计划那套
const PRINTS: Array[String] = ["fist", "sword", "feather", "star", "tool", "crate", "radar", "train", "mask", "ball", "coins", "day",
		"s0", "s1", "s2", "s3", "ring", "half",
		"gauntlet", "orbit", "badge", "watch", "core", "goggle", "pack", "bag", "price", "vend", "dragon", "blister"]
const PROPS: Array[String] = ["q0", "q1", "q2", "q3", "q4", "box", "xp", "reveal", "rune", "pick0", "pick1", "pick2"]
## 部位、武器对应哪个印花
const OF_SLOT := {"badge": "badge", "glove": "gauntlet", "watch": "watch", "core": "core", "goggle": "goggle", "inherit": "ball"}
const OF_WEAPON := {"fist": "fist", "sword": "sword", "fajue": "orbit"}
const WEAPON := {"fist": "weapon_fist", "sword": "weapon_sword", "fajue": "weapon_magic"}
## 吊卡的主色，页面照它铺底（make_art.py 量出来的，太浅太暗的手调过一点）
const TINT := {
	"jingang_fozhang": "f7b500", "rongyan_bengquan": "c2391a", "zidian_shuangzhan": "a94ff0", "tianyu_jianjue": "3f9ff2",
	"canghai_mingzhu": "0a6fe8", "yinhun_ling": "24bfa2", "baixiao_yufeng": "e89a4a", "xuantie_benleiquan": "5a3cc0",
	"lihuo_hulu": "f2700c", "liuli_huti": "0f5fe0", "jinmang_poxie": "6db012", "chiji_xuechi": "cb214b",
	"xukong_sheshi": "6a22a8", "youzhang_shihun": "bc20a7", "zhenyue_shanyin": "5b85c8", "liuxia_fuxianling": "a94fe6",
	"luoying_huifeng": "f27d8a", "baiyou_dunxing": "8f86e0", "feipu_ningshuang": "17aeb2", "kumu_huichunyin": "54a024",
	"hongxian_tongxin": "ee3e6a", "tianluo_yinsi": "b8957a", "zhusha_pilidan": "a8403c", "feihua_dunying": "ee4a84",
	"xuanfeng_pogang": "2a8ff0", "tayun_bu": "a27bea", "zhuying_feixing": "7f52ee", "hualong": "039366", "leishen_zeus": "f0b400",
}

static var _t := {}


static func main(nm: String) -> Texture2D:
	if not _t.has(nm):
		var p := DIR + nm + ".webp"
		_t[nm] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _t[nm]


static func has(nm: String) -> bool:
	return _t.has(nm)


static func sheet() -> Texture2D:
	return main("print")


## 印花在 print.webp 里的哪一块（像素）
static func print_at(nm: String) -> Rect2:
	var i := maxi(PRINTS.find(nm), 0)
	return Rect2(Vector2(i % COLS, floori(i / float(COLS))) * CELL, Vector2(CELL, CELL)).grow(-1.0)


static func weapon(id: String) -> Texture2D:
	return main(str(WEAPON.get(id, "weapon_fist")))


## 游戏里现成的图标（信用点、星钻、装备……），名字同 UiStyle.icon
static func icon(nm: String) -> Texture2D:
	var key := "u_" + nm
	if not _t.has(key):
		_t[key] = UiStyle.icon(nm)
	return _t[key]


## 都市计划那张小图里的一格：q0～q4 五色箱子 / box 纸箱 / reveal 雷达 / rune 信号棒 / pick0～2 自选票
static func prop(nm: String) -> Texture2D:
	var key := "p_" + nm
	if not _t.has(key):
		var a := AtlasTexture.new()
		a.atlas = load("res://assets/ui/season/icons.webp")
		var i := PROPS.find(nm)
		a.region = Rect2(Vector2(i % 4, floori(i / 4.0)) * CELL, Vector2(CELL, CELL))
		_t[key] = a
	return _t[key]


## 传承的圆图标
static func skill(id: String) -> Texture2D:
	var key := "s_" + id
	if not _t.has(key):
		_t[key] = Inh.tex(id)
	return _t[key]


static func tint(id: String) -> Color:
	return Color(str(TINT.get(id, "2f6bff")))


## 页面关掉时放手，下次开再读
static func drop() -> void:
	_t.clear()


# ---------------------------------------------------------------- 吊卡
static func _content() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Content")


static func has_content() -> bool:
	return _content() != null


## 借内容包，成了返回 true。失败时那一份已经退掉，不用还；成了的用完 release()
static func fetch() -> bool:
	var ct := _content()
	if ct == null:
		return false
	return bool(ct.call("ensure", PACK)) or bool(await ct.call("wait_ready", PACK))


## 包里还有这几页用的大字（VK.menu_big），都市计划那份在它自己的包里。两页交接时前一页后关，所以挨个记着，用最后来的那份
const BIG := "textures/msdf_menu.res"
static var _bigs: Array[Array] = []      # [包, 文件]
static var _big_now: Array = []

static func big_in(pack := PACK, path := BIG) -> void:
	_bigs.append([pack, path])
	_big_set()


static func big_out(pack := PACK, path := BIG) -> void:
	_bigs.remove_at(_bigs.rfind([pack, path]))
	_big_set()


static func _big_set() -> void:
	var top: Array = [] if _bigs.is_empty() else _bigs[-1]
	if top == _big_now:
		return
	_big_now = top
	VK.menu_big(null if top.is_empty() else _content().call("load_res", top[0], top[1]) as Resource)


static func ready() -> bool:
	var ct := _content()
	return ct != null and bool(ct.call("is_ready", PACK))


static func release() -> void:
	var ct := _content()
	if ct != null:
		ct.call("release", PACK)
	for k: String in _t.keys():
		if k.begins_with("c_"):
			_t.erase(k)


## 一张吊卡；包没到、没这张都是 null。读一次要几毫秒，放进页面的排队里
static func card(id: String) -> Texture2D:
	var key := "c_" + id
	if not _t.has(key):
		if not ready() or not TINT.has(id):
			return null
		_t[key] = _content().call("load_res", PACK, "textures/card_%s.webp" % id, "Texture2D") as Texture2D
	return _t[key]


## 手里已经有的才给，不在画的那一帧去读
static func card_held(id: String) -> Texture2D:
	return _t.get("c_" + id) as Texture2D
