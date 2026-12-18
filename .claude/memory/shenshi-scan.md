---
name: shenshi-scan
description: 神识机制（2026-11-23）：点小地图主动一扫 / 被动探明、境界档位表、地形光波 + 身周光环 + 透视描边的做法和坑、自检 --shenshi、怎么部署的
metadata:
  node_type: memory
  type: project
  originSessionId: 5802b33f-4b08-4034-92e7-38581e8ffe2d
  modified: 2026-11-23T03:10:08.688Z
---

2026-11-23 用户定的：神识扫描场上的资源，也扫其他玩家；交互 = 点小地图；主动扫描时整个关卡有一道光波扫过地形（参考图二：七彩电弧光带掠过山体），
玩家周围有空间神识波动的光晕 + 光环（参考图一：七彩电弧光环 + 涟漪）；强度和表现跟境界挂钩；扫到的重点资源要描边、短暂透视能看出方位。
用户先认同了我提的方案（被动 + 主动一扫、境界逐档拉开、被察觉 / 敛息、异宝出世当空投），这一轮只要求先打磨「基础机制」。

**Why:** 搜打撤里信息是最值钱的资源，高境界的优势不只在伤害上（见 [[raid-extraction-loop]]）。

**How to apply（在哪、怎么做的）：**
- `scripts/shen_shi.gd`（raid_manager 的 `shenshi`）：`TIERS` 八档（半径 80→360、被动 70→140、冷却 30→16 秒、透视 3→5 秒、光环圈数 / 光带条数 / 电弧 / 七彩 / 配色逐档变，见 [[realm-tier-differentiation]]）。
  目标 = 没搜过的搜点、掉落 / 箱子、精英 / 首领、修士（境界 ≤ 自己 +1）、别队真人、亮着的传送阵（顺带探明）。键盘 C。
- 地形光波写在 `shaders/shenshi_wave.gdshaderinc`，`block_world` / `block_sea` include；脚本每帧设两个共用材质的 `ss_*` 参数，不扫时 `ss_look.x = 0` 整段跳过。
- 描边 / 透视 = 目标网格下挂「影子网格」（同网格、同 skin / 骨架，material_override）：怪 / 掉落已经占用了 material_overlay，别去碰。
  资源库 GLB 是低多边形分面法线，直接沿法线撑会裂成浮壳 → `smooth_mesh()` 按模型缓存一份法线磨平的副本；方块人用 UV/UV2 角方向（同 block_outline）。
- 小地图：点 = 扫（鼠标和 touch_controls 转来的 `ui_touch` 两路，谁先按认谁），按住 0.45 秒 = 切远近景；左上角「识」字印显示冷却。第二根手指只能走 ui_touch（系统只把第一根当鼠标）。
- 坑：着色器函数参数不能和 varying 同名（"Redefinition of 'wp'"）；`_spawn_mob` 不登记进 `_mobs`（调用方 append）；材质参数没设过时 `get_shader_parameter` 返回 null；兼容渲染器加色更亮，光带 ×0.62、起头一截淡进来（贴镜头会糊白）。
- 自检 `-- --raid-shot --shenshi [--touch]`（scripts/shenshi_selftest.gd，约 4 分钟，截图 `ss_<档>_{aura,wave1,wave2,xray,xclose,line}`，俯瞰用临时相机）。两档渲染都跑过，全部通过；扫的时候中位帧多 0~1.5 ms（本机）。
- 没做（下一步候选）：被别人扫到的方向提示（联机消息）、元婴起看穿宝库内容、敛息符、小地图上的玩家 / 怪目前仍在范围内常显（没改成受神识限制）、异宝出世、专门的神识音效（现在借 `perfect`）。
- 部署：2026-11-23 `gh-pages` 快进推到 `ef40189`（pck 21,308,816 字节，六个文件逐字节一致）= 线上 dbdffe4 的包 + 只换 / 追加我的 18 项（pck_overlay），
  隔离副本 `D:\GodotProjects\修仙游戏_iso_shenshi`（= iso_density + 我的改动；当时「格斗专项」会话正在工作区改 main.gd 等）。源码没提交。
  无界面 Edge：神识自检全过、0 个 SCRIPT ERROR；正常开机进大世界的预热多编 5 个着色器（约 +2 秒），首次扫描不再现编。见 [[web-mobile-deploy]]。
