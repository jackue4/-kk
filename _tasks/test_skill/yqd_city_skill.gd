extends RefCounted
## 【测试】元气弹 · 涩谷（PF-58）。测试技能库的统一约定（DEF / defaults() / create()），施放控制器沿用 yuanqidan.gd，
## 能量球明确使用涩谷适配，试招仍沿用城市破坏接口。
## 建筑碰撞选项复用涩谷能量球的目标点与碰撞引爆模式，便于从任意位置试招。

const Yqd := preload("res://_tasks/test_skill/yuanqidan.gd")
const CityOrb := preload("res://_tasks/test_skill/yqd_city_orb.gd")

const DEF := {
	"id": "yuanqidan_city", "name": "元气弹 · 涩谷", "tag": "测试", "input": "hold", "glyph": "元",
	"note": "点一下蓄力，再点一下向准星扔出。默认撞到地形或建筑引爆，建筑也可以手动改为穿透。",
	# 首次试招和恢复默认后都用撞击引爆，方便立刻测试爆点。
	"params": [
		{"id": "detonate", "label": "建筑碰撞", "type": "choice", "value": "impact",
				"options": [["碰到建筑就爆炸", "impact"], ["穿透建筑", "target"]],
				"tip": "穿透建筑：到准星落点或射程终点爆炸，途中破坏由独立开关控制。碰到建筑就爆炸：命中建筑时提前引爆。"},
		{"id": "charge_time", "label": "蓄满时间", "min": 0.5, "max": 8.0, "step": 0.1, "value": 3.0, "unit": "s"},
		{"id": "orb_max", "label": "能量球最大半径", "min": 1.0, "max": 60.0, "step": 0.5, "value": 4.0, "unit": "m"},
		{"id": "speed", "label": "飞行速度", "min": 8.0, "max": 800.0, "step": 1.0, "value": 101.0, "unit": "m/s"},
		{"id": "range", "label": "飞行距离", "min": 20.0, "max": 1200.0, "step": 5.0, "value": 200.0, "unit": "m"},
		{"id": "blast_max", "label": "满蓄爆炸半径", "min": 4.0, "max": 120.0, "step": 1.0, "value": 20.0, "unit": "m",
				"tip": "超过城市单次爆破上限（18 m）时拆成 16 m 子爆点，按覆盖范围分批提交到城市破坏队列。"},
		{"id": "path_destroy", "label": "飞行途中破坏", "type": "toggle", "value": true},
		{"id": "path_k", "label": "途中破坏宽度", "min": 0.1, "max": 1.0, "step": 0.1, "value": 1.0, "unit": "× 球半径"},
		{"id": "damage", "label": "满蓄伤害", "min": 100.0, "max": 20000.0, "step": 100.0, "value": 2000.0, "unit": ""},
		{"id": "cam_pull", "label": "蓄力镜头拉远", "min": 0.0, "max": 80.0, "step": 1.0, "value": 40.0, "unit": "m"},
		{"id": "cooldown", "label": "冷却", "min": 0.0, "max": 20.0, "step": 0.5, "value": 1.0, "unit": "s"},
	],
}


static func defaults() -> Dictionary:
	var values := {}
	for entry: Dictionary in DEF["params"]:
		values[entry["id"]] = entry["value"]
	return values


## 建施放控制器：参数字典沿用面板那份（下一发生效），能量球换成涩谷版
static func create(level: Node, values := {}) -> Node:
	var fresh := defaults()
	for key: String in fresh:
		if not values.has(key):
			values[key] = fresh[key]
	return Yqd.create(level, values, CityOrb)
