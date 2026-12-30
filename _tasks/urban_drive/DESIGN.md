# SCN-06 晴湾车流

用于涩谷的环境车。保留车道、车长、实例位置、车漆来源、夜灯、挡人网点、炸飞和复原。玩家召唤的载具独立。

## 重烘和同步

在修仙 RPG 根目录执行 `python -B 游戏源码/_tasks/urban_drive/bake.py`，依赖 Python 3 与 NumPy。脚本读取现有 life.bin 的车型、车长并检查名称齐全。它按两档生成 12 型、24 份网格，连续编码两次检查一致性，校验索引、朝向、包围盒、轮胎接地、法线、颜色和灯组朝向，最后解压回读全部 144 个块。结果在 `美术资源/03_场景与植物/涩谷晴湾/车流/urban_drive.bin`。由主控按项目约定同步到 `游戏源码/content/map_shibuya/data/urban_drive.bin` 并更新包清单。不要把文件覆盖到 life.bin 上。

## 造型

`fleet.py` 中 `SHAPES` 的单位为米。各车使用 +Z 车头，Y=0 接地。新车型要同步检查 cl_cars 的 KINDS、头灯和约定车长、网点包围盒，以及参与飙车和海岸交通的名单。调整车身先看两轴之间的侧面和轮拱净空，再看引擎盖与风挡的弧线、车灯延伸到保险杠转角的接缝。轮毂直接在 cl_prop 的轮辋面按局部坐标画，镜头远离时辐条淡出。普通车身、固定色、玻璃、轮辋、金属对应 UV2.x = −3～−7，UV 和 UV2.y 的含义见着色器注释。

## 接入与验收

* cl_life 从 Content.file_path 取得车包，按 CST1 的块偏移读取当档网格。低、中、高沿用手机几何，桌面极高用细模。城市和海岸行驶车、展车共用同名网格。普通停车轿车恒用 c_sedan@，海岸山顶三台展示车替换已有批次。樱丘 mc_build 从原车位表中只取一份近远重复的记录，沿用每格每车型的 MultiMesh 与最远可见距离。
* 由主控从游戏源码目录运行 `Godot --resolution 800x450 -s res://_tasks/urban_drive/gallery.gd` 和 `Godot --resolution 800x450 --rendering-method gl_compatibility -s res://_tasks/urban_drive/gallery.gd -- --lite`。结果在 `_shots/preview/drive_{pc,gl}_{front,rear}.jpg`，后视图的蓝色轿车走普通停车的非自定义数据路径。展示车棚用于检查形状和材质，不代替实机进图、车流与性能测试。
* 实景走已有的 `--co-shot --cl-ride --only=show1,show2` 和 `--cl-test` 流程。见 `_tasks/city_life/ride_boot.gd`、`cl_boot.gd`。
