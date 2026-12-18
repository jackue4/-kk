extends "res://scripts/raid_kit/rk_geo.gd"
## 假想的新关卡（只给体检用，不进游戏）：2 公里见方的平地、规则者 ~ 神格者（61~90 级）三圈、中间一只首领。
## 新关卡最少要写的就是这么多：一张表。怪先借旧金山的。


func make_spec() -> Dictionary:
	return {
		"id": "rk_demo", "name": "假想新图", "area": [[-1000.0, -1000.0, 1000.0, 1000.0]], "scan": 16.0,
		"lairs": [["sf_colossus", Vector2(0.0, 0.0), "试炼场"]],
		"zones": [
			{"name": "外圈", "lv": [61, 70], "r": [700.0, 1300.0], "pool": [["sf_hound", 3.0], ["sf_merc", 2.0]], "elite": ["sf_fox"], "fly": "sf_bat"},
			{"name": "中圈", "lv": [71, 80], "r": [300.0, 700.0], "pool": [["sf_panther", 3.0], ["sf_claw", 2.0]], "elite": ["sf_hunter"], "fly": "sf_wisp"},
			{"name": "内圈", "lv": [81, 90], "r": [0.0, 300.0], "pool": [["sf_golem", 2.0], ["sf_scorp", 2.0]], "elite": ["sf_giant"], "fly": "sf_wisp"},
		],
	}


class Flat extends Node3D:
	func floor_at(_x: float, _z: float, _y := INF) -> float:
		return 0.0

	func ground(_x: float, _z: float) -> float:
		return 0.0

	func spawn_point() -> Vector3:
		return Vector3.ZERO


static func flat() -> Node3D:
	return Flat.new()
