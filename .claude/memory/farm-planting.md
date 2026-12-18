---
name: farm-planting
description: 灵田种植系统（2026-11-23）：九种灵植 / 六块 4×4 灵田 / 农场里「攻」= 整备·播种·收获 / 真实时间生长 / 收获进仓库接丹房；文件、存档字段、自检、部署做法
metadata:
  node_type: memory
  type: project
  originSessionId: aac222df-7244-40fb-9318-493c8dabf6f5
  modified: 2026-11-23T03:09:26.032Z
---

**2026-12-04 起修为丹 / 打坐 / 回春丹全删，杀怪当场涨修为（KILL_BASE 18），本文件讲丹 / 打坐的部分已作废**：见 [[kill-xp-no-pills]]

2026-11-23 用户：「开始搭建基础的种植系统，不同品阶的灵草收获时间不同，灵草样式随着时间变化，收获的灵草要跟实际游戏玩法挂钩」（素材摸底见 [[planting-herb-assets]]）。

**做成了什么（都归这个专项）：**
- `scripts/farm_data.gd`：灵植表 PLANTS（五味灵草 百年灵参 / 赤阳芝 / 血灵花 / 天山雪莲 / 幽冥彼岸花 = 搜打撤同名灵草；四种灵果 七彩灵莓 / 玉髓灵藕 / 炎阳灵瓜 / 冰魄灵果），
  品阶 0~4 对应境界门槛 炼气~化神，生长 6 分 ~ 8 小时（真实时间，下线照长），灵种价、产量、成熟大小都在这张表；`PLOT_REALM` 十二块地按境界开垦（4/6/8/10/12）；
  `recipes()` = 灵草 + 对应灵果 + 灵石 → 中品修为丹（药力 ×2），由 `raid_items.gd` 的 `recipes()` 末尾运行时 load 接上（不能互相 preload）。数值第一版，没进 life_sim 校准。
- **同日下午用户改版（现行）**：「一块田地种 4*4」「植物再大一点、4*4 的地要跟原始体块铺满」「攻击按钮在农场改成种植：非田地 = 整备（右侧开图一那种背包选作物，带图标和成熟时间）→ 空田 = 播种 → 熟了 = 收获，收获后小 UI 提示收了多少」。
  `farm_plots.gd`：六块灵田 FIELDS（10 米见方、一格 PITCH 2.4 米，西边两畦各并排两块、东边两畦各一块；hub_farm.gd 的 _layout 把菜畦收齐到正好铺满），
  FarmData.FIELD_REALM [0,1,2,3,4,4]（炼气 1 块 … 化神 6 块 96 格）。植株 size 2.35~3.0 米，生长中最少 MIN_SEEN 1.35 米（嫩芽模型本身极小）。
  同一模型的所有株合成 MultiMesh（23 组），每半秒刷新只重写变了的株（同一次运行比：空地 / 96 株网页都是 16.7 ms，桌面 19.0 / 19.9）。
  按钮：`_input` 在农场里接走 attack（触屏「攻」发的就是 attack），吞掉 guard/summon/ult/air_shot/skill_next；touch_controls.gd 加了 `attack_text`（按钮上的字）和 `peace`（收起 御剑诀罡阵）；
  桌面没有触屏按钮时 hub_hall 的底部按钮写同样的字。播种 = 种离自己最近的空格，按住每 0.13 秒连种；收获 = 一下收这块地全部熟了的（仓库满了收到哪算哪）。
  灵种背包（右侧 770 宽，灵草 / 灵果两页，卡片 = 图标 + 名字 + 成熟时间，左边详情）、手里灵种小条（触屏在「攻」左边）、头顶「+N」收获小条都在 farm_plots.gd。
  图标 `assets/plants/icons/<id>.png`：`_tasks/farm_plants/plant_icons.gd` 拍成熟模型（透明底）→ `make_icons.py` 去零碎、加墨线描边。
- 仓库（2026-11-23 用户选「灵草在仓库里叠起来」）：raid_profile.gd 的 `stash_slots / stash_fits`，灵草灵果叠格，收获按格判断放不放得下；洞府表头「仓库 N / 60 格」，abode_ui 的 `_stacks` 满 99 另起一叠。线上 raid_profile 源码 = `xian_scene_art/deploy3_files` 那份（不含 QA BUG-01 的 in_raid 锁）。
- 存档 `Profile.data()["farm"] = {"cells": [{"id", "t0"} / {} ×96], "seed": 手里的灵种}`；老存档的 "plots"（上午十二块单格版）读到时挪进前几格再删掉。`raid_profile.gd` 的 `_fresh` / `_fix_types` 有 farm 字段（_load 只认 _fresh 里有的键）。
- 模型 `assets/plants/*`：`_tasks/farm_plants/make_plants.py` 把各阶段 GLB 里重复内嵌的贴图抽成一张共用 png（外部引用），png 导入设 lossy + mipmap；五味灵草沿用 `assets/creatures/herb_*.glb`。
- 自检 `-- --hub-shot --farm-plant [--touch]`（hub_hall.gd 的 farm_plant_selftest 转到 `scripts/farm_selftest.gd`，约 1 分钟，截图 `_shots/plant_*`），探针页同参数可在网页包里跑。
  量网页帧耗时前先把内置浏览器面板里开着的那份游戏关掉（导航到别的页面）：它和无界面 Edge 抢显卡，一次量出「96 株多 8 ms」是假的。

**部署（gh-pages，源码没提交）：** 第一版 c51d182；4×4 改版 77ec55b（底 = 擂台会话的 76436be；线上 touch_controls 源码 = `修仙游戏_iso_shenshi` 那份，工作区多了没上线的 QA BUG-08 双指缩放；
线上 hub_hall = 工作区去掉 QA BUG-02 occl_fn 三段；还原后用只含 project.godot + export_presets + 几个脚本的小工程 `--export-pack` 编成 .gdc 和线上比 md5）。 线上是别的会话推的包，所以用 `tools/pck_overlay.py`（在 `C:/Users/chenyahan/xian_scene_art/tools/`）以线上 pck 为底，只换 / 追加规则文件里的项
（我的脚本 .gdc、新脚本 .gdc+.remap、assets/plants、对应 .godot/imported、补字字体 fontdata、合并 uid_cache），index.html 只改 fileSizes 里的 pck 大小。
四个共用脚本用「线上版本 + 我的改动」三方合并后导出（工作区里有测试专项等会话没上线的修改）。注意 4.4 起 pck 里的路径不带 `res://`；导出副本的 project.binary 带自定义用户目录，绝不能覆盖上去。

**踩过的：** 隐藏自检窗口会收到用户的真实按键，一次跑出「往西走反而往东」「面板刚开就关」，复跑就好（见 [[xiuxian-godot-workflow]]）。
相关：[[farm-and-skybox]] [[progression-framework]] [[web-mobile-deploy]]
