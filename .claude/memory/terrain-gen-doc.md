---
name: terrain-gen-doc
description: 用户给的 MiniMeta《体素地形生成算法思路》在 Downloads；2026-12-02 按它重构了大世界地形（少坑洼、平坦有起伏、区域特色）：结构、量具、数字、哪些用了哪些没用
metadata:
  node_type: memory
  type: project
  originSessionId: aaa7e31d-0d47-4a2b-983d-4eefd6d0c8b2
  modified: 2026-12-02T02:24:53.097Z
---

文档：`C:\Users\chenyahan\Downloads\体素地形生成算法思路.md`（飞书原文 mini1.feishu.cn/wiki/KQRIwySBrivjACkBZezcIQ4wn0d）。
2026-12-02 用户原话：「我想重构一下现在的地方，不要那么多坑坑洼洼的，尽量是平坦，但是有高低起伏，区域特色」，我给方案后用户说「开工」。

**做了什么（scripts/block_world.gd，改前备份 `_tasks/backup_20261202_terrain/*.gd.bak`）：**
- 新结构 `_base(x, z, ff, valleys)`：低频大形 + 各区起伏形态（文档第四节）+ 谷网（3.2，`_vnet` 零等值线两侧 U 形，`_cut`）+ 成片点状地貌；
  `_raw` = `_base` + 路 + `_pads`（地标台子带缓坡，宗门高台仍是石崖）+ 外海。草原 `_h_meadow`（5 米一级阶梯台地，`_terrace`）、黄枫谷 `_h_maple`（6 米台地 + 谷底 4 米灵田 + 溪河）、
  血色禁地 `_h_blood`（平原 + `_mesa` 平顶方山 + 血河）、云梦山 `_h_cloud`（缓丘 + `_clus` 成片石柱、剖面 (1−x⁶)^(1/6) + 云谷）、坠魔谷 `_h_demon`（脊状 3 米碎台 + 高台 + 魔雾深渊）。
- 区域分界：扭过的坐标分四扇区（`_sector`，`REG_WARP` 130 米），交界 ±46 米按 1−smoothstep 混；`raid_data.gd` 的 `region_weights` 用同一张扭曲场（`region_warp`，参数要和 `_warp` 一致）。
- 草原外仍是一圈内海（`_ring_in / _ring_out`），四条主路方向是地峡，五区连成陆地；内海不放孤岩。路网改成 `_road_follow`：每 16 米跟地面（`_road_ground` 不算点缀地貌和谷，过谷是桥）再平滑、坡度 ≤ 0.35。
- 点状地貌离路 `ROAD_CLEAR`（13 → 22）以内矮下去（ff）。地表加坡度参数 `sl`（`_top_color` 最后一个参数，grid_world.gd 的覆写跟着加了 `_sl`）；一米小台阶侧面用土色。
- 用不上的：地下（大世界是纯高度图）、Priority-Flood 河网、冲沟滤镜 / uber 噪声。

**第二轮（12-02 同日，见 [[flat-combat-terrain]]）：** 用户嫌四个外区落差还大 → 四区都压成 `OUT_BASE` 3.5 米的平地 + ±2 米缓起伏；黄枫谷 2 米一级矮台地 + 台面灵田、
血色禁地矮岩台（+3 米、缓坡）、云梦山石柱稀疏成片（概率 0.4×成群）且去掉大山和细石笋、坠魔谷碎台 +4 米 / 残峰更少；谷网改成浅河谷 `_brook`（谷底 -1.2、两岸缓坡，
河的尽头变浅不变窄——变窄会剩一道一格宽的细沟）；云 / 魔雾顶面夹在 ±1.5 米；地标台子只垫 1~2 米；宗门高台边改成直边；路两侧 3 米路肩。
数字：≥3 米的坎 5.0% → 0.6%（剩下的是石柱 / 残峰的柱壁），单格坑 70 → 12 /km²，平均相邻高差 0.65 → 0.19 米，`_shaped` 回到约 10.7 µs。

**量具（`_tasks/terrain_v2/`）：** `terrain_map.gd`（`-s` 跑，出俯视图 / 诊断图 / 各区数字）、`check_roads.gd`（路中线高差 > 2.25、泡水）、`compare.py`（新旧对照图），结果在 `out/`。
数字（改前 → 改后）：陆地圈里水 / 洞 42% → 10%，单格坑 153 → 70 /km²，单格包 206 → 85，≥3 米的坎 10.7% → 5.0%；剩下的坑几乎都在宗门高台 / 石柱的崖边。
`_shaped` 10.5 → 14.4 µs，细地块生成约 +20%（64 → 78 ms）。自检 `--raid-loop`、`--raid-move` 全过，路网 0 处坎 / 泡水。

坑：`_tasks/web_mem/pck_patch.py` 没有 `__main__` 保护，**别 import 它**（import 就按 sys.argv 执行，把我下载的线上包覆盖了）；只读比对用自己写的读目录函数。

相关：[[meadow-ghibli-art]] [[loop-world]] [[terrain-movement-rules]] [[web-mobile-deploy]]
