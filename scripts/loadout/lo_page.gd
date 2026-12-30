extends "res://scripts/metro/mt_page.gd"
## UI-01 备战：装备、武器、传承和背包都在这一页。壳在 metro/mt_page.gd，这里只管有哪几屏、谁通到谁。
##   搭配 hub ─ 装备 gear ─ 背包 pack     三个并排的页签
##   武器 arms（拳 / 剑 / 魔法）           从搭配进，页签翻成三把武器
##   养成 grow（属性 / 技能 / 觉醒）       从搭配进，页签翻成三样
##   强化 boost、校准 recal                从装备进，没有页签，只有返回
##   等级 rank                             从搭配的名牌进，手机里的等级条直接开这一屏，没有页签
## 参数：gear {uid, sell 直接进多选卖出} / arms {id} / grow {id, tab, from 卡从哪儿飞来} / boost {uid} / recal {uid}

const Data := preload("res://scripts/loadout/lo_data.gd")
const PANES := {
	"hub": preload("res://scripts/loadout/lo_hub.gd"),
	"gear": preload("res://scripts/loadout/lo_gear.gd"),
	"pack": preload("res://scripts/loadout/lo_pack.gd"),
	"arms": preload("res://scripts/loadout/lo_arms.gd"),
	"grow": preload("res://scripts/loadout/lo_grow.gd"),
	"boost": preload("res://scripts/loadout/lo_boost.gd"),
	"recal": preload("res://scripts/loadout/lo_recal.gd"),
	"rank": preload("res://scripts/loadout/lo_rank.gd"),
}
const MAIN_TABS := [["hub", "搭配"], ["gear", "装备"], ["pack", "背包"]]
const ARM_TABS := [["fist", "拳"], ["sword", "剑"], ["fajue", "魔法"]]
const GROW_TABS := [["stats", "属性"], ["skills", "技能"], ["wake", "觉醒"]]
const QUIET := 0.4               # 办完一件事或换了一屏以后，同一个地方这么久之内的下一下不算
const NEAR := 90.0               # 差这么远以内算同一个地方

var _sub := ""                   # arms / grow 里翻到哪一格
var _back := []                  # 返回去哪儿：[屏, 参数]
var _spot := Vector2.INF         # 刚才那件事是点哪儿办的
var _since := -1.0               # 什么时候点的
var _calm := -1.0                # 有回音以后静到什么时候
var _out := false                # 还在等回音


func first() -> Array:
	return ["hub", {}]


## 老名字和新名字都认：prep hub gear stash pack ring ring_up sell / arms:sword / grow:hualong / grow:hualong:wake
func route(tab: String) -> Array:
	var p := tab.split(":")
	match p[0]:
		"gear", "ring_gear":
			return ["gear", {"uid": p[1]} if p.size() > 1 else {}]
		"sell":
			return _to_sell()
		"stash", "pack", "ring", "ring_up", "bag":
			return ["pack", {}]
		"arms":
			return ["arms", {"id": p[1] if p.size() > 1 else Profile.weapon()}]
		"rank":
			return ["rank", {}]
		"grow", "inherit":
			return ["grow", {"id": p[1] if p.size() > 1 else "", "tab": p[2] if p.size() > 2 else "stats"}]
	return ["hub", {}]


## 去卖东西：有能卖的装备就进装备页的多选；只剩材料、道具就翻到背包里那一类；什么都卖不了也去背包，那儿看得见全部
func _to_sell() -> Array:
	var seen := {}
	for it: Dictionary in Data.Profile.stash():
		if not Data.Gear.is_gear(it):
			seen["tool" if str(it.get("kind", "")) == "tool" else "mat"] = true
		elif Data.keep_why(it) == "":
			return ["gear", {"sell": true}]
	return ["pack", {"cat": "mat" if seen.has("mat") else ("tool" if seen.has("tool") else "")}]


func tabs_of(key: String) -> Array:
	match key:
		"arms":
			return ARM_TABS
		"grow":
			return GROW_TABS
		"boost", "recal", "rank":
			return []
	return MAIN_TABS


func tab_index(key: String) -> int:
	return super(_sub if key in ["arms", "grow"] else key)


func make(key: String) -> Pane:
	return (PANES[key] as GDScript).new()


func go(key: String, arg := {}, dir := 0, wait := 0.0) -> void:
	if key in ["arms", "grow"]:
		_sub = str(arg.get("id" if key == "arms" else "tab", "fist" if key == "arms" else "stats"))
	var from := pane().key if pane() != null else ""
	if key in ["boost", "recal"]:
		# 退回来还是走之前那份列表（全部、筛的颜色），选中的是刚弄的这件。滚到哪儿不记：件数可能变了，它自己会滚到选中的
		var list: Dictionary = pane().keep() if from == "gear" else (_back[1] if from in ["boost", "recal"] and not _back.is_empty() else {})
		list.erase("y")
		list["uid"] = str(arg.get("uid", ""))
		_back = ["gear", list]
	elif key == "rank":
		_back = ["hub", {}] if from != "" else []      # 从手机直接开的，返回就是关掉
	elif key in ["arms", "grow"] and from != key:
		_back = ["hub", {}] if from != "gear" else ["gear", {}]
	_stamp()
	super(key, arg, dir, wait)


## 并排的三屏换屏；武器和养成的三格是同一屏里翻
func on_tab(id: String) -> void:
	if pane() != null and pane().key in ["arms", "grow"]:
		if id != _sub:
			_sub = id
			mark_tab()
			pane().call("show_tab", id)
			refresh_bars(true)
	else:
		go(id)


func on_back() -> void:
	if _back.is_empty():
		close()
		return
	var b := _back
	_back = []
	go(str(b[0]), b[1], -1)


func tab_dot(id: String) -> bool:
	return pane() != null and pane().dots().has(id)


# ==================================================================== 手快点了两下
## 穿、脱、锁、升级、觉醒都不弹确认，办完按钮就换成别的：第二下会把它脱回来、再花一份。所以同一个地方紧跟着的那一下不算
func run(op: String, args: Array, then := Callable()) -> bool:
	_stamp()
	_out = super(op, args, then)
	return _out


func _stamp() -> void:
	_spot = _press_p
	_since = _t


func _process(dt: float) -> void:
	super(dt)
	if _out:
		_calm = _t + QUIET
		_out = trade.busy()


## 一直没回音的时候照样放行，让壳去说「稍等」
func _twice() -> bool:
	return _press_p.distance_to(_spot) < NEAR and (_t < _since + QUIET or _t < _calm and not trade.busy())


func _press(screen: Vector2, down: bool) -> void:
	if not down and _down != "" and _twice():
		var was := _down
		_down = ""
		_touch(was)
	super(screen, down)


## 去商店的哪一格（剑光、道具…），关掉这页接着开
func to_shop(cat := "") -> void:
	leave_to("shop" + (":" + cat if cat != "" else ""))
