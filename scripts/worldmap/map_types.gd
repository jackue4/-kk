extends RefCounted
## 地图标记的类型表：每种标记长什么样、谁压谁、什么条件下画。加一种标记 = 在 TYPES 加一行，界面代码不用动。
## 单个标记登记时可以覆盖这里的任何一项（见 map_markers.gd）。
## 故意不写 class_name：const MapTypes := preload("res://scripts/worldmap/map_types.gd")

const VK := preload("res://scripts/vivid/vk.gd")
const ATLAS := preload("res://assets/ui/map/map_icons.png")
const COLS := 8
## 图集里格子的顺序，和 _tasks/worldmap/bake_icons.py 的 NAMES 一致（那边 --check 会核对）
const ICONS: Array[String] = ["circle", "ring", "diamond", "square", "tri", "pin", "arrow", "glow",
	"quest", "flag", "skull", "claw", "bag", "talk", "portal", "leaf",
	"exit", "bolt", "user", "chest", "vault", "sword", "cross", "chevron",
	"plus", "minus", "focus", "close", "eye", "trash", "check", "sense",
	"map", "gem", "home", "crown", "jar", "star", "lock", "target"]

const RED := Color("ff4d4d")
const GOLD := Color("ffc23d")
const TEAL := Color("3fd9b4")
const BLUE := Color("4d97ff")
const VIOLET := Color("b98cff")
const GREEN := Color("6fdc74")
const PALE := Color("eef2fb")

## name  大地图上点开时的名字（登记时给了 name 就用给的）
## icon  图案；"" = 只有底形
## shape 底形：circle / diamond / square / tri / pin；深色外沿自动加
## col   底形颜色；icon 一律白色
## size  直径（像素）。小点（怪、掉落）在世界地图上不放大
## prio  大的压小的；世界地图缩小后挤在一起时先藏小的
## hud / world  在小地图 / 世界地图上画不画
## edge  出了小地图范围，要不要贴边指方向
## fog   true = 所在的地方探索过才画
## group 世界地图左下角归哪个开关
const TYPES := {
	"quest": {"name": "任务", "icon": "quest", "shape": "circle", "col": GOLD, "size": 24.0, "prio": 90, "edge": true, "group": "quest"},
	"activity": {"name": "活动", "icon": "flag", "shape": "circle", "col": VIOLET, "size": 24.0, "prio": 70, "edge": true, "group": "quest"},
	"event": {"name": "动态事件", "icon": "bolt", "shape": "circle", "col": VIOLET, "size": 24.0, "prio": 75, "edge": true, "group": "quest"},
	"boss": {"name": "首领", "icon": "skull", "shape": "circle", "col": RED, "size": 26.0, "prio": 80, "edge": true, "group": "foe"},
	"lair": {"name": "首领巢穴", "icon": "skull", "shape": "circle", "col": Color("7a3b46"), "size": 22.0, "prio": 40, "edge": true, "group": "foe"},
	"elite": {"name": "精英", "icon": "", "shape": "diamond", "col": Color("ff9a3d"), "size": 13.0, "prio": 32, "group": "foe"},
	"mob": {"name": "怪物", "icon": "", "shape": "circle", "col": RED, "size": 8.0, "prio": 20, "group": "foe"},
	"foe": {"name": "敌对玩家", "icon": "", "shape": "tri", "col": RED, "size": 14.0, "prio": 60, "group": "foe"},
	"rival": {"name": "其他玩家", "icon": "", "shape": "circle", "col": PALE, "size": 9.0, "prio": 25, "group": "mate"},
	"mate": {"name": "队友", "icon": "user", "shape": "circle", "col": BLUE, "size": 20.0, "prio": 85, "edge": true, "group": "mate"},
	"npc": {"name": "同学", "icon": "talk", "shape": "circle", "col": TEAL, "size": 22.0, "prio": 55, "fog": true, "group": "place"},
	"shop": {"name": "商店", "icon": "bag", "shape": "circle", "col": TEAL, "size": 22.0, "prio": 56, "fog": true, "group": "place"},
	"teleport": {"name": "传送点", "icon": "portal", "shape": "circle", "col": BLUE, "size": 24.0, "prio": 65, "fog": true, "group": "place"},
	"extract": {"name": "撤离点", "icon": "exit", "shape": "circle", "col": TEAL, "size": 24.0, "prio": 78, "edge": true, "group": "exit"},
	"rift": {"name": "空间裂隙", "icon": "exit", "shape": "circle", "col": VIOLET, "size": 24.0, "prio": 79, "edge": true, "group": "exit"},
	"gather": {"name": "采集点", "icon": "leaf", "shape": "circle", "col": GREEN, "size": 18.0, "prio": 34, "group": "loot"},
	"vault": {"name": "宝库", "icon": "vault", "shape": "circle", "col": VIOLET, "size": 21.0, "prio": 45, "group": "loot"},
	"urn": {"name": "宝舱", "icon": "chest", "shape": "circle", "col": GOLD, "size": 20.0, "prio": 42, "group": "loot"},
	"jar": {"name": "可搜的箱子", "icon": "", "shape": "square", "col": Color("e8cf9a"), "size": 9.0, "prio": 18, "group": "loot"},
	"grave": {"name": "遗迹", "icon": "cross", "shape": "circle", "col": Color("8f98ab"), "size": 17.0, "prio": 28, "group": "loot"},
	"chest": {"name": "箱子", "icon": "chest", "shape": "circle", "col": GOLD, "size": 18.0, "prio": 36, "group": "loot"},
	"drop": {"name": "掉落物", "icon": "", "shape": "square", "col": PALE, "size": 7.0, "prio": 10, "world": false, "group": "loot"},
	"sensed": {"name": "感知到的目标", "icon": "", "shape": "circle", "col": BLUE, "size": 8.0, "prio": 50, "pulse": true, "group": "loot"},
	"ping": {"name": "", "icon": "", "shape": "circle", "col": PALE, "size": 8.0, "prio": 74, "pulse": true, "edge": true, "group": "exit"},
	"pin": {"name": "我的标记", "icon": "star", "shape": "pin", "col": BLUE, "size": 26.0, "prio": 88, "group": "pin"},
}

## 世界地图上的开关：[编号, 图案]，按这个次序排；这一关一个都没有的不显示
const GROUPS: Array[Array] = [["quest", "quest"], ["foe", "skull"], ["exit", "exit"], ["loot", "chest"], ["place", "home"], ["mate", "user"], ["pin", "star"]]


static func uv(icon: String) -> Rect2:
	var i := maxi(ICONS.find(icon), 0)
	var k := Vector2(1.0 / float(COLS), 1.0 / ceilf(float(ICONS.size()) / float(COLS)))
	return Rect2(Vector2(float(i % COLS), float(i / COLS)) * k, k)
