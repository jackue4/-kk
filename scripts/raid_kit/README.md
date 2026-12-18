# 通用投放（raid_kit）

给新关卡铺搜打撤：刷怪点、搜点、撤离传送阵、出生点、巢穴首领、掉落。2026-12-11 从涩谷和旧金山两关抽出来，两关现在都用它。

难度只看**地点**，不看玩家等级：同一张图越往里越难、越值钱，谁进来都一样。

## 加一张新关卡

**1. 写几何** `scripts/<图>_raid/<图>_geo.gd`，最少就是一张表（完整例子 `rk_demo.gd`）：

```gdscript
extends "res://scripts/raid_kit/rk_geo.gd"

func make_spec() -> Dictionary:
	return {
		"id": "nyc", "name": "纽约", "area": [[-560.0, -560.0, 560.0, 560.0]],      # 能玩的范围 [x0, z0, x1, z1]，可以好几块
		"zones": [      # 从外到里；r = 离圆心 [近, 远]，lv = 这一圈 [最低级, 最高级]
			{"name": "外圈", "lv": [51, 60], "r": [330.0, 790.0], "pool": [["sf_hound", 3.0], ["sf_merc", 2.0]], "elite": ["sf_fox"], "fly": "sf_bat"},
			{"name": "内圈", "lv": [61, 70], "r": [0.0, 330.0], "pool": [["sf_golem", 2.0], ["sf_scorp", 2.0]], "elite": ["sf_giant"]},
		],
	}
```

**2. 写挂载** `scripts/<图>_raid/<图>_raid.gd`，关卡 add_child 之后建它、挂在关卡下：

```gdscript
extends "res://scripts/raid_kit/rk_glue.gd"

func geo_path() -> String:
	return "res://scripts/nyc_raid/nyc_geo.gd"
```

关卡要有 `player / cam / net / font / mobile / raid` 字段、`floor_at(x, z, y)`、`ground(x, z)`（露天地面高，用来认哪里压着楼）、`spawn_point()`。
出生点：`spawn_point()` 里先问挂载的 `spawn_override()`，或者覆盖 `on_spawn()` 塞给关卡。

**3. 跑体检**：在 `rk_audit_run.gd` 的 `LEVELS` 加一行，然后

```
Godot --headless --path . -s res://scripts/raid_kit/rk_audit_run.gd -- --level=<图>
```

末行 `[rk] RESULT PASS` 才算铺对：怪的 id 都在、等级越往里越高、每圈不太稀、修为和搜点价值越往里越高、出生点在最外圈、首领等级不越圈。

**4. 主城入口**：`main.gd` 的 `LEVEL_MIN_REALM`、`hub_planets.gd` 的 `realm` 填本图最低段位。

## 哪些是自动的

| 内容 | 按什么算 |
| --- | --- |
| 怪的血攻、修为、装备等级和品质、套装、材料价值 | 这里几级（51 级起材料每段位 ×4） |
| 刷怪点数量和间距 | 身边 100 米内平均 24 只（`near_mobs` 改） |
| 精英比例 | 外 12% → 内 22%，新手段位打折 |
| 回报加成 | 外 0 → 内 +35%：装备有这么大机会按高一档的来源掷品质（精英 → 首领只算一半） |
| 搜点数量、种类 | 空地面积开方；越往里保险箱 / 金库越多 |
| 活动首领的遗藏 | 倒下处的等级（`rk_rules.boss_chest`） |
| 撤离传送阵 8 座、出生点 10 处、小地图底图 | 自动撒开 |

每一项都能在那一圈里直接写值盖掉：`camp_gap`（间距，写了就不管数量）、`near_mobs`、`elite_p`、`fly_p`、`group`、`site_n`、`sites`、`bonus`、`hp`、`atk`、`xp`。
整张图的：`center`、`scan`、`seed`、`sea`、`slope`、`site_gap`、`urns`、`gates`、`gates_free`、`spawns`、`lairs`、`skin`、`site_look`、`event_boss`。

地方特殊的覆盖函数：不是同心圆 → `zone_at` / `heat_at`；认空地 → `open_at`；楼顶 / 桥面 → `extra_camps`；撤离口起名 → `gates`。照 `city_geo.gd`、`sf_raid_geo.gd`、`tokyo_raid/tokyo_geo.gd`（同心圆 + 楼顶点，最短的一份）。

## 还要自己做的

- 怪的模型和招式（`ex/ex_mobs.gd`、`ex/ex_boss.gd`）。
- 活动首领的血量（每个首领自己定）。
- 51~90 级还共用一种材料、一档传承碎片，八套装备都掉。

## 文件

`rk_rules.gd` 规则　`rk_geo.gd` 几何基类　`rk_glue.gd` 挂载基类　`rk_loot.gd` 活动首领遗藏　`rk_skins.gd` 搜点外形　`rk_audit.gd` / `rk_audit_run.gd` 体检　`rk_demo.gd` 假想关卡（只给体检用）
