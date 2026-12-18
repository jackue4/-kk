extends Node
## 异象口袋的染色（CE-01；2026-12-16 重写）：走近口袋，天、雾、环境光往单一的红 / 蓝偏过去，走开慢慢褪回来。
## 原来这里给每个分区各配一套天光（神宫 / 竹下通午后、道玄坂星夜），连太阳方向一起换。负责人 12-16：
## 「时间要统一……现在是去了不同的地方光照时间都不一样」→ 分区的天光全部去掉，全图一个时辰，由 city/city_mood.gd 按公共时钟走；
## 口袋是异象、不是时辰，只留颜色：太阳、亮度、云、昼夜都还是当前时辰的。这里只算「染多少」，颜色由 city_mood 混。
## 故意不写 class_name。

const Zones := preload("res://scripts/city_ext/ce_zones.gd")

const FEATHER := 70.0          # 走出口袋这么远才完全褪掉
const RATE := 0.7              # 每秒最多变这么多：高速飞过、传送进来也不会一下子变色
const STEP := 0.1

var level: Node3D
var weight := {}               # red / blue → 现在染几成（调试读）
var _t := 0.0


func setup(lv: Node3D) -> void:
	level = lv
	name = "CeMood"


func _process(dt: float) -> void:
	_t += dt
	if _t < STEP:
		return
	var el := _t
	_t = 0.0
	var pl: Variant = level.get("player")
	var mood: Variant = level.get("_mood")
	if pl == null or not is_instance_valid(pl) or mood == null:
		return
	var p := (pl as Node3D).global_position
	var want := target(p.x, p.z)
	var dirty := false
	for hue: String in ["red", "blue"]:
		var a := float(weight.get(hue, 0.0))
		var b := move_toward(a, float(want.get(hue, 0.0)), RATE * el)
		if b == a:
			continue
		dirty = true
		if b > 0.0:
			weight[hue] = b
		else:
			weight.erase(hue)
	if dirty:
		(mood as Object).call("set_pocket", weight)


## (x, z) 处该染几成
static func target(x: float, z: float) -> Dictionary:
	var out := {}
	for pk: Dictionary in Zones.POCKETS:
		var w := 1.0 - smoothstep(0.0, FEATHER, Vector2(x, z).distance_to(pk["c"]) - float(pk["r"]))
		if w > 0.0:
			var hue := str(pk["hue"])
			out[hue] = maxf(float(out.get(hue, 0.0)), w)
	return out
