---
name: farm-and-skybox
description: 主城全景天空盒 + 灵田农场 + 透视门（2026-11-21 场景美术专项）：文件、坐标、门的做法、踩过的坑、自检开关
metadata:
  node_type: memory
  type: project
  originSessionId: aac222df-7244-40fb-9318-493c8dabf6f5
  modified: 2026-11-21T11:44:50.043Z
---

2026-11-21「场景美术专项」会话，用户原话要点：给大厅生成「图一样式的全景天空盒，可以虚化一点」；大厅里找位置做农场入口，入口有特效、能透过入口看到农场内部；农场「1 比 1 还原」参考图二的氛围，**左边养宠物的地方只要草坪、不要装饰物**，右边种植区；不做宠物 / 种植玩法。参考图原件：`C:\Users\chenyahan\Pictures\scene-art-ref1-sky.png`、`scene-art-ref2-farm.png`。

**做成了什么（都归这个专项）：**
- 天空盒：`assets/sky/hub_pano.jpg`（2048×1024 等距柱状，生图服务 gpt-image-2 出的 2:1 图 → `_tasks/scene_art/make_sky.py`：最小误差切割接缝、按纬度横向模糊抹平两极、整体 σ1.3 虚化）+ `shaders/pano_sky.gdshader`。hub_hall.gd 的 `_build_env` 换天空材质，`SKY_YAW = 2.37` 让落日在东南、和主城日光方向一致。导入设成 lossy、无 mipmap（.import 是手写的）。
- 农场 `scripts/hub_farm.gd`：建在 `ORIGIN = (0,0,-760)`，和主城同一套 2 米格子 / 高度表 / 实心格；主城的 `ground / _solid_at / spawn_point` 按 `area`（town / farm）转问农场。灵宠区 = `PET_X0..PET_X1 × PET_Z0..PET_Z1` 一整片剪草条纹草坪，自检 `pet_clutter()` 要为 0。流水用 `shaders/flow_water.gdshader`（不受光，噪声查 cine_noise）。
- 透视门 `scripts/hub_portal.gd` + `shaders/farm_portal.gdshader / farm_portal_fx.gdshader`：主城东侧 `FARM_GATE = (58,0,16)` 朝西一道牌坊（`Farm.build_gate`，农场南门同款）。门里 = 一个 own_world_3d 的 SubViewport，摆对面场景网格的副本（共享网格 / 材质），副本相机 = `dest * frame⁻¹ * 主镜头`；穿门时主角 / 镜头按同一个变换整体搬过去，所以门里画的和走过去看到的接得上。门里环境副本关掉色调映射 / 调色 / 辉光（门面片还原线性色后由主画面统一做）。
- 门里的日光**不投影子**（整座岛是一两张大网格，四级影子每级都把整张网格重画，门里画面八成开销是影子）；兼容渲染器里不带影子的光要用原亮度（带影子的那盏乘了 0.11，见 [[web-renderer-color-space]]）。这套无影子变体靠开机 `prime()` 用固定机位预画几帧编掉。

**踩过的坑：** Player 每帧把 x/z 夹在 `Player.BOUND`（1150）以内 —— 农场最初放在 -2400 米，一进门就被夹回 -1150 米掉下去；以后在大厅范围外放东西要先看 bound。2 米一格的实心格会把 4 米宽的篱笆缺口整个堵死（`_block` 两头各外扩 0.3），缺口两头要各让出 1 米。

**自检：** `-- --hub-shot --farm-shot [--touch]`（hub_hall.gd 的 farm_selftest，约 1.5 分钟，截图 `_shots/farm_*.png`，手机档 `farm_m_*`）：天空各方向 / 接缝 / 天顶、门里画面 vs 同镜头真走过去的平均色差（藏起门面片前后求门洞掩膜）、双向穿门、石阶 / 殿 / 篱笆 / 木桥 / 草坪 / 莲池 / 掉岛、同机位门里画面开关交替的帧耗时。原主城自检 `--hub-shot` 不受影响。

**部署：** gh-pages `40619a7`（pck 21,200,480），从「上一版线上包对应源码 + 本次改动」的隔离副本导出（当时测试专项会话正在工作区里修 bug，没带进去）。改动已三方合并进工作区的 hub_hall.gd，源码没提交。相关：[[hub-hall]] [[web-mobile-deploy]] [[mobile-fullscreen-shader-cost]]
