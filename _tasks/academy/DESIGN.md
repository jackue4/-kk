# 超能学院大厅（主城，2026-12-11）

负责人：「换成超能学院的风格，大厅集结玩家，有商店、公告、排行榜、超能传送门（六个）……二次元 + 赛博元素……昼夜轮回……建筑要精致、布局要有设计」；
后追加：学生 NPC 用 miniw_assets 的模型并减重、不许有重叠面闪烁、中心区放大到能容 40 多人。

## 布局（北 = −z）
迎宾台（出生 (0, 2.4, 71)，南）→ 石阶 → 中央广场（半径 38 下沉 0.8 米，正中能量核心）→ 六座门在广场北侧弧上（半径 72，±14° / ±42° / ±70°，相邻约 35 米）→ 主楼 + 钟塔（北，台阶脚离门弧约 30 米）。远处的楼群和主楼背后的玻璃高塔按用户要求拆了，别加回来。
西：超能商店 + 公告大屏；东：储物站 + 排行大屏；西南：池塘花园；东南：弧形矮墙围着的小花园（花床、长椅、花树）；东西两侧：擂台（中心 ±150；要挪得同时改 `hub_arena.CX`、`ac_arena.gdshader`、`layout.ARENA_CX`、`ac_hall.EDGE_X`，老主城网格 `hub_hall.N` 要够大），上空是赛博圆环 `ac_arena_ring.gd`。
数都在 `layout.py`（PLAZA_R / GATE_R / NZ / SZ / BLD_POS / GARDEN_SE / POND / CAMPUS）。

## 门
涩谷 city · 东京铁塔 tokyo_tower · 纽约 nyc · 金门大桥 sfgate · 万仙斗法场 brawl · 试炼模拟舱 test。后两座负责人没指定，是我定的。
境界门槛照 `main.LEVEL_MIN_REALM`（金门大桥要共鸣者），进不去时门口信息牌写原因、门面盖六角网。东京 / 纽约按常驻世界进（`main.TOUR_LEVELS`）。

## 生成
| 命令 | 出什么 |
|---|---|
| `python _tasks/academy/build.py` | `assets/academy/campus.bin.gz / campus.json / grid.bin.gz`（整个校园一次建完，约 20 万三角形） |
| `python _tasks/academy/signs.py` / `portal.py` | 招牌图集 / 六座门里的画 |
| `python _tasks/academy/npc_glb.py <miniw_assets/01_主角动画皮肤>` | 学生模型（221 MB → 2.3 MB + 一张 0.7 MB 贴图；只带待机 / 走） |
| `python _tasks/academy/zfight.py campus [--gap 0.012]` | 扫重叠面（同色同面看不出来的不报）；`-- --hub-shot --ac-zdump` + 不带 campus = 查游戏里真摆出来的 |
| `bash _tasks/academy/v.sh 标签 钟点 视角,视角 [web]` | 隐藏窗口看景 |

## 流星（2026-12-14）
`ac_meteors.gd`：夜深（night > 0.55）才下，出在镜头前方 ±40°、仰角 11°~30°、900 米外；一颗一条带子网格，样子全在 `ac_meteor.gdshader`（头 + 十字星芒、白 → c1 → c2 的渐细尾、尾里闪的星屑，叠加、不受雾）。配色在 `PALS`。看图：`view.gd -- --hours=22 --meteor=1`。

## 规矩
- 平铺的东西错开高度：铺地 0 / 0.02 / 0.03 / 0.045，引导线 0.10，门前光带 0.14，路灯光斑 0.125 起。贴地的圈 / 线放 `ground` 组（不投影），不然太阳低的时候地上一圈断断续续的影子。
- 台阶最上一级要停在台面边上，不能伸进台面；`inset(poly, 负数)` 是往外扩。
- 学生 NPC 的动画手动推（`ac_people.gd`），按离镜头远近隔帧；手机只放前 9 个、不投影。
- 公告改 `assets/academy/notices.json`；里头有新字要补进 `ac_notice_ui.gd` 的 GLYPHS 再跑两个裁字体脚本。
- 老主城还在：`-- --old-hub`。
