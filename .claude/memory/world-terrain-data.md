---
name: world-terrain-data
description: 2026-12-09 给大场景 boss 战 / 搜打撤备选的三块真实地形（因特拉肯、旧金山金门、旧金山普雷西迪奥）的高度图数据在 _tasks/worlds/，游戏内还原未开始
metadata:
  node_type: memory
  type: project
  originSessionId: 08d4a49b-b19d-49bd-a48f-3684320a8809
  modified: 2026-12-09T08:00:56.329Z
---

用户 12-09 先问「哪些城市地形大、空旷、好看，适合大场景 boss 战 / 搜打撤」，我推荐了阿苏 / 富士 / 瑞士 / 桂林 / 旧金山 / 卡帕多奇亚；他选了**瑞士因特拉肯**和**旧金山**各出一份（还没选阿苏）。同时告知项目已改成「超能学院」二次元风格，见 [[project-superpower-academy]]。

数据：`_tasks/worlds/`（有 .gdignore；`raw/` 和 `.r16` 不入 git）。`tools/common.py` 共用，`interlaken.py` / `sanfrancisco.py fetch|build [goldengate|presidio]`，都用 `python -I -X utf8`。输出规格同浅草（见 [[tokyo-recreation]]）：3456×3456、1 像素 = 1 米、北在上，`out/meta.json` 有换算、地标、空地圆。**海拔编码和浅草不同**：`海拔 = 最小值 + 像素值/65535 × 范围`，最小值和范围写在 meta 里（山区超出了 16 位 0.01 米编码）。

- 因特拉肯：swissALTI3D 2 米 DTM（开放数据），平坦河谷 + 北坡落差 1000 米 + 东边布里恩茨湖；最大空地 551 米圆（机场草地）。**12-09 用户说「补一下」→ 已下 swissSURFACE3D 0.5 米（216 MB，在 raw/swisssurface3d）**：楼高 97%（4744 栋）改成激光实测（轮廓内缩 1 米的离地高度 90 分位），另出树冠图 tree_height（覆盖 41%、中位 17.6 米）；OSM 的 height 标注有错（如标 4 米实为 15 米），以实测为准；`interlaken.py fetch-dsm` 重下
- 旧金山金门窗口：77% 是海，最大陆地空地才 244 米，只适合大桥上空 boss 战；桥面和塔不在地形里
- 旧金山普雷西迪奥窗口：陆地 71%，公园 + 森林 + 海边 + 街区，楼高 89% 有标注，最大平地空地约 207 米
- 3DEP 服务整块 3456 一次请求会 502，要拆成 1728 四块；Overpass 常 502，镜像基本不通，重试几轮能成
- 旧金山海面压平成 -3 米（原数据有拼接接缝）
- 出处：swisstopo、USGS 3DEP、© OpenStreetMap contributors (ODbL)
