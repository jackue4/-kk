# 涩谷布局检查（SCN-11）

离线检查 `content/map_shibuya/data` 里烘好的整张城：不开 Godot，直接读 .bin。默认查自己所在的工程，也可以 `OW_SRC=<另一份工程>`。

| 查什么 | 命令 | 说明 |
| --- | --- | --- |
| 落地、入口高差、步道和活动点 | `python ground/check.py` | 楼埋进地里、门口高差、行人走进实心盒 |
| 净空 | `python clear/check.py` | 高架 / 桥 / 列车外廓 / 龙门架对楼、小件、车道 |
| 共面闪烁 | `python coplanar/check.py --tier pc`（还有 phone、proto） | 第一次先跑 `coplanar/build.sh` 编 zpairs |
| 路面漆 | `python markings/check.py` | 斑马线互压、出路面、车道线折弯、平交道口 |
| 行人台面高 | `python decks.py` | 不是检查，是烘焙：`walkway.py` 之后跑，写 `hb_trails.bin` 的 deck 两块 |

SCN-13 加的三样：

| 查什么 | 命令 | 说明 |
| --- | --- | --- |
| 悬空物件 | `python float/check.py --dump`（第一次先跑 `float/build.sh` 编 floats） | 把全图几何按「有没有连着地面或别的东西」分块，列出悬空的；`float/views.py` 给清单里的点出截图机位 |
| 招牌互挡 | `python signs/check.py` | 招牌挡住招牌、楼的构件挡在大海报前面；`--strips` 连店招灯箱条一起查 |
| 过亮像素 | `hdr/hdr_scan.gd`（要开画面，Forward+） | 沿路线飞，读辉光之前的亮度，报出超限像素的位置和方向。参数写在文件开头；`--who` 逐个藏节点找是谁画的 |

另有一个要开 Godot 的：`godot --headless --path . -s res://_tasks/ow_audit/wall_foot.gd`，查道玄坂和神社挡土墙里侧有没有看不见的沟或台子。

退出码 1 = 还有缺陷（清单在各目录的 instances*.json），2 = 出错。剩下已接受的例外见任务卡 SCN-11。
`lib/owlib.py` 是读数据和查实心盒 / 地形的公共函数，规则照 `city_world.gd`。
