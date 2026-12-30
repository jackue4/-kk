extends RefCounted
## SEASON-01 都市计划的图和奖励条目的样子（图标、名字、说明、品质色）。
## 小图在主包 assets/ui/season，大图在内容包 common_season，由页面按需取（fetch）。重裁见 _tasks/season/make_art.py。
## 条目 = [种类, 编号, 数量]，由 sp_data.gd 拼。故意不写 class_name。

const UiStyle := preload("res://scripts/ui_style.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const GearDefs := preload("res://scripts/gear/gear_defs.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const MArt := preload("res://scripts/metro/mt_art.gd")

const DIR := "res://assets/ui/season/"
const PACK := "common_season"
const CELL := 192.0
## icons.webp 里的格子，4 列 3 行
const ICONS: Array[String] = ["q0", "q1", "q2", "q3", "q4", "box", "xp", "reveal", "rune", "pick0", "pick1", "pick2"]
## tone.webp 里各块的位置：两张鸽子脸印在深色上，飞鸽和羽毛印在浅色上，笔刷两边都行
const TONES := {
	"face_a": Rect2(4, 4, 504, 504), "face_b": Rect2(516, 4, 504, 504),
	"flyer": Rect2(4, 516, 504, 504), "gust": Rect2(516, 516, 504, 504), "brush": Rect2(4, 1028, 1016, 248),
}
const PICK_NAME: Array[String] = ["灵阶自选", "玄阶自选", "天阶自选"]

static var _t := {}


static func main(nm: String) -> Texture2D:
	if nm == "print":
		return MArt.sheet()      # 底纹全游戏共用一张
	if not _t.has(nm):
		var p := DIR + nm + ".webp"
		_t[nm] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _t[nm]


static func has(nm: String) -> bool:
	return _t.has(nm)


static func icon(nm: String) -> Texture2D:
	var key := "i_" + nm
	if not _t.has(key):
		var i := ICONS.find(nm)
		var sheet := main("icons")
		if i < 0 or sheet == null:
			return null
		var a := AtlasTexture.new()
		a.atlas = sheet
		a.region = Rect2(Vector2(i % 4, floori(i / 4.0)) * CELL, Vector2(CELL, CELL))
		_t[key] = a
	return _t[key]


## 底纹里的一格在哪儿
static func print_at(nm: String) -> Rect2:
	return MArt.print_at(nm)


## 页面关掉时放手，下次开再读
static func drop() -> void:
	_t.clear()


## 刚到手的条目。装备在仓库里按编号找一遍，名字、图标、品质接在后面：[种类, 编号, 数量, 名字, 图标, 品质]
static func named(items: Array) -> Array[Array]:
	var by := {}
	for it: Variant in Profile.stash():
		if it is Dictionary:
			by[str((it as Dictionary).get("uid", ""))] = it
	var out: Array[Array] = []
	for it: Array in items:
		if str(it[0]) != "item":
			out.append(it)
			continue
		var g: Dictionary = by.get(str(it[1]), {})
		out.append([it[0], it[1], it[2], str(g.get("name", "装备")), "" if g.is_empty() else Gear.icon_name(g), clampi(int(g.get("tier", 2)), 0, 4)])
	return out


static func tex(it: Array) -> Texture2D:
	match str(it[0]):
		"d":
			return UiStyle.icon("star_diamond")
		"c":
			return UiStyle.icon("lingshi")
		"shard":
			return UiStyle.icon("awaken_shard")
		"gear":
			return icon(str(it[1]))
		"pick":
			return icon("pick" + str(it[1]))
		"skill":
			var key := "s_" + str(it[1])
			if not _t.has(key):
				_t[key] = Inh.tex(str(it[1]))
			return _t[key]
		"item":
			var nm := str(it[4])
			if nm == "":
				return icon("q%d" % int(it[5]))
			if not _t.has("g_" + nm):
				_t["g_" + nm] = UiStyle.icon(nm)
			return _t["g_" + nm]
	return icon(str(it[0]))


static func title(it: Array) -> String:
	match str(it[0]):
		"d":
			return "星钻"
		"c":
			return "信用点"
		"shard":
			return "觉醒碎片"
		"reveal", "rune":
			return str(Items.TOOLS[it[0]][0])
		"gear":
			return "%s装备" % GearDefs.Q_NAMES[int(str(it[1]).right(1))]
		"skill":
			return Inh.name_of(str(it[1]))
		"pick":
			return PICK_NAME[int(it[1])]
		"item":
			return str(it[3])
		"box":
			return "补给箱"
		"xp":
			return "计划经验"
	return ""


static func desc(it: Array) -> String:
	match str(it[0]):
		"d":
			return "拿去抽卡。100 颗一抽。"
		"c":
			return "买东西、强化装备都用它。"
		"shard":
			return "觉醒传承用的，哪一枚都认。"
		"reveal", "rune":
			return Items.desc({"kind": "tool", "use": str(it[0])})
		"gear":
			return "一件%s品质的装备，等级跟着你走，拆开就能穿。" % GearDefs.Q_NAMES[int(str(it[1]).right(1))]
		"skill":
			return "%s传承「%s」，领了直接进图鉴，多的能升级。" % [Inh.tier_name(Inh.tier_of(str(it[1]))), Inh.name_of(str(it[1]))]
		"pick":
			return ["凡阶、灵阶里随便挑一枚。", "玄阶里随便挑一枚。", "天阶里随便挑一枚。"][int(it[1])]
		"box":
			return "满级以后经验换来的，里面是信用点。"
	return ""


# ---------------------------------------------------------------- 内容包里的大图
static func _content() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Content")


static func has_content() -> bool:
	return _content() != null


## 取内容包，成了返回 true。之后每张图用 big()，用完 release()
static func fetch() -> bool:
	var ct := _content()
	if ct == null:
		return false
	return bool(ct.call("ensure", PACK)) or bool(await ct.call("wait_ready", PACK))


static func big(nm: String) -> Texture2D:
	var ct := _content()
	return ct.call("load_res", PACK, "textures/%s.webp" % nm, "Texture2D") as Texture2D if ct != null else null


## 弹窗报幕那几个大字：烘在这个包里，拿到包以后给、关页时撤
const TYPE := "textures/msdf_season.res"

static func type_in() -> void:
	MArt.big_in(PACK, TYPE)


static func type_out() -> void:
	MArt.big_out(PACK, TYPE)


static func release() -> void:
	var ct := _content()
	if ct != null:
		ct.call("release", PACK)
