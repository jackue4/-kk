# 地图系统（MAP-01，2026-12-28）

方形小地图 + 全屏世界地图 + 探索解锁 + 统一标记。任务卡：[MAP-01](../../../docs/任务计划/任务卡/MAP-01.md)。

## 怎么玩

| 操作 | 结果 |
| --- | --- |
| 点小地图，或按 M | 开 / 关世界地图。游戏不暂停，主画面的 3D 停画 |
| 长按小地图 | 看远 / 看近（中心到边 140 / 320 米） |
| 小地图右边的扫描键，或按 C | 神识一扫 |
| 拖、滚轮、两指 | 平移、缩放（鼠标或两指中点不动） |
| 点标记 | 出详情：距离、追踪、它自己的按钮 |
| 长按 / 右键地图 | 插一个自己的点，最多 20 个，存本机 |
| 右下定位键 | 回到自己 |
| 左下一排 | 关 / 开一类标记；这一关没有的类不显示 |

## 登记标记

界面不认识任何玩法。各系统在自己的脚本里登记，地图只管画：

```gdscript
const Marks := preload("res://scripts/worldmap/map_markers.gd")

# 固定的点、会动的节点、每次现算的位置都行
Marks.add("shop:weapon", "shop", Vector3(10, 0, 20), {"name": "武器店", "owner": self, "action": "进店", "on_tap": _open_shop})
Marks.add("mate:3", "mate", mate_node, {"name": "三号", "owner": self})
Marks.add("event:meteor", "event", _meteor_pos, {"show_if": func() -> bool: return _meteor_on, "owner": self})
Marks.update("shop:weapon", {"dim": true})
Marks.remove("shop:weapon")
```

- **类型表**在 `scripts/worldmap/map_types.gd` 的 `TYPES`：图标、底形、颜色、大小、优先级、小地图画不画、贴不贴边、要不要探索过才显示、归哪个开关。登记时能覆盖任何一项。加一种标记只加一行。
- 编号自己起，建议「种类:名字」；同一个编号再 `add` 就是换掉。
- `owner` 没了标记自动撤；跟着的节点没了也撤。离开关卡全部清空，进关后要重新登记。
- 一次有几十上百个、位置一直变的（怪、掉落），不要逐个登记，用来源函数：`Marks.add_source("名字", _feed, self)`，`func _feed(b: Marks.Batch) -> void: b.put("mob", 位置)`。看不见的会当场丢掉。
- 只管显示。不能拿标记当玩法判据；`on_tap` 里改数据、改收益的，照样要走服务端。

| 要接的内容 | 类型 | 现在 |
| --- | --- | --- |
| 任务 | `quest` | 已接（`quest/qs_ctl.gd`） |
| 任务 NPC | `npc` | 已接 |
| 首领、巢穴、精英、怪 | `boss` `lair` `elite` `mob` | 已接（`map_feeds.gd` 读局内管理器） |
| 撤离点、空间裂隙 | `extract` `rift` | 已接（联机房间的名单由 `net_v2/raid_view.gd` 交给 `level_minimap.gd`） |
| 敌对玩家、别的玩家、队友 | `foe` `rival` `mate` | 已接 |
| 搜点、箱子、掉落、遗迹 | `jar` `urn` `vault` `chest` `drop` `grave` | 已接 |
| 自己插的点 | `pin` | 已接 |
| 活动、动态事件、商店、传送、采集 | `activity` `event` `shop` `teleport` `gather` | 类型和图标备好，还没有玩法来登记 |

## 加一关

1. 在 `_tasks/worldmap/bake_sheets.py` 写一个画法：读这一关**游戏运行时用的同一份烘焙数据**，把水、绿地、路、楼画进 `Plate`，登记进 `SHEETS`。
2. 在 `scripts/worldmap/map_sheet.gd` 的 `PACKS` 加一行；没有 `geo.map_id` 的关卡再在 `BY_SCRIPT` 按脚本登记（联机视图也要）。
3. 本关 `pack.json` 的 `required` 加 `data/wm_<关卡>.json`。**漏了的话电脑上正常，网页上没有底图**。
4. 有出处要求的，在 `plate.py` 的 `CREDITS` 写上，和关卡脚本里那行一字不差（`--check` 会核对）。
5. 烘、导入、验：

```
python -X utf8 _tasks/worldmap/bake_sheets.py <关卡>
Godot --headless --path . --import
python -X utf8 _tasks/worldmap/bake_sheets.py <关卡> --check
python -X utf8 _tasks/trailer/run_hidden.py . <日志> --resolution 1600x900 --rendering-method gl_compatibility -s res://_tasks/worldmap/map_test.gd -- --max-lv --at=<关卡> --art
```

没有底图的关卡照样能用：深色网格 + 标记。地图改了（路、楼、岸线）要重烘。

## 数据

- 切片 `textures/wm_<关卡>_<行><列>.webp`：1024 像素一片，四边各多 4 像素。四个通道是岸线距离、地面种类、楼高 / 山体明暗、路和楼的距离（细节在 `plate.py` 开头）。存距离不存颜色，放大缩小边都清楚，换配色只改着色器，不用重烘。
- 说明 `data/wm_<关卡>.json`：范围、切片表、轨道线、地名、哪些格算进完成度、出处。
- 探索：32 米一格，一格两位（去过 / 演过），走到一处开 200 米一圈。存 `user://worldmap.json`，先写旁边再换名；坏了从头记，坏的留一份 `.bad`。
- 新开的地方在下次开世界地图时演：以自己为中心往外推，每格先地形、再路、再楼。演完记成演过，不再演。

## 省在哪

- 底图离线烘，运行时没有 SubViewport、不实拍、不烘图。小地图和世界地图共用同一份贴图。
- 平移、转向、缩放只改画布节点的变换；切片各是一个节点，出屏的不画。
- 标记共用一张图集，一次绘制画完。小地图 55 毫秒收一次，世界地图 100 毫秒收一次；图案只在收的时候排，转镜头时只挪位置。
- 切片一片要解 25～40 毫秒（GTX 1050 Ti），一帧一片，在进图遮罩后面做完。联机房间要等揭了页才建小地图，所以在 `main.gd` 的 `_build_room_view` 里先用 `MapSheet.warm` 解好。
- 开着世界地图时主画面不画 3D。

## 自检

| 脚本 | 看什么 |
| --- | --- |
| `map_test.gd -- --at=<关卡>` | 开关、拖、缩放、插点、标记接口、裁剪、演出、存档 |
| `map_test.gd -- --at=<关卡> --keep` | 上一条跑完后重开一个进程：进度还在、不重演 |
| `map_test.gd -- --at=<关卡> --art` | 在底图上随机取点，和关卡里实际的楼、路、地面比 |
| `map_cost.gd -- --at=<关卡>` | 每帧耗时、重画次数、绘制次数、开图耗时、显存 |
| `map_bench.gd` | 不进关，单量收集、排图案、挪位置 |
| `map_shot.gd -- --at=<关卡>` | 截图 |
| `map_room.gd -- --at=<关卡>` | 联机房间：切片在载入页底下解好、撤离阵上图、能开能关。要先开一份自己的本机服，命令在脚本开头 |
| `bake_sheets.py --check`、`bake_icons.py --check` | 产物和源数据对得上 |

两个进程同时跑要各带一个 `--profile-tag=<名字>`，不然抢同一份存档。
