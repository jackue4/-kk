---
name: raid-extraction-loop
description: 大世界搜打撤的完整框架（2026-11-20 三档改造）：洞府存档 / 法宝被动 / 破境丹 / 固定搜点 / 撤离时间线，各在哪个文件、怎么自检
metadata:
  node_type: memory
  type: project
  originSessionId: e85b2bf8-fad1-47ba-acd2-af87b9603715
  modified: 2026-11-20T08:55:53.965Z
---

**2026-12-04 起修为丹 / 打坐 / 回春丹全删，杀怪当场涨修为（KILL_BASE 18），本文件讲丹 / 打坐的部分已作废**：见 [[kill-xp-no-pills]]

2026-11-20 用户认同「搜打撤三档优化方案」并要求全部做完（含界面；素材用 image-gen 和 H:\游戏资源\miniw_assets）。落地的结构：

- `scripts/raid_items.gd` 物品表：kind = gear（攻/守/识/养 被动）/ pill / key（破境丹，to = 目标境界）/ herb / mat（占 2 格）/ tool（破界符 rune、寻宝符 reveal）；坊市货架 `shop()`、丹方 `recipes()`、掉落 `roll()`。`raid_data.gd` 的 make_* / roll_loot 运行时 load 它（互相 preload 会成环）。
- `scripts/raid_profile.gd` 局外存档 `user://xiuxian_profile.json`：境界、灵石、仓库 60 格（2026-11-23 起按格算：灵草 / 灵果同名同品阶叠成一格、一格最多 99 件，别的一件一格；`stash_slots()` / `stash_fits()`，存档里仍一件一条）、佩戴 3、随身 4、储物戒（1 格起，坊市扩到 4）。begin_raid / end_raid；中途关游戏下次读档归还随身物（不算陨落）。命令行带自检参数时用 `xiuxian_profile_selftest.json` 且每次清空。开机境界走 `boot_realm()`（main.gd 里一行）。
- `scripts/raid_search.gd` 固定种子的搜点（陶罐/灵药圃/坟冢/禁制宝库/宗门宝罐，约 96 个），站旁边自动读条；联机借 `net.send_announce` 的「§s / §x」小消息同步（不改 net.gd）。
- `scripts/abode_ui.gd` 洞府（储物 / 坊市 / 丹房），入口在择境 → 入境页的「洞府 · 备战」（level_select.gd）。`scripts/item_view.gd` 物品格子，背包和洞府共用。
- raid_manager.gd：瓶颈要破境丹（渡劫成功才服下）；撤离种类 EX_KINDS（古传送阵 / 灵石阵 / 镇守阵 / 空间裂隙 / 破界符阵）；一局 20 分钟时间线 `_timeline()`（10 分钟裂隙、15 分钟起每分钟熄一座、20 分钟困死）；背包按格 + 满了自动以贵换贱。
- 拾取（2026-11-20 用户要求，给了参考图）：掉落物不自动拾取、也不站着自动开箱；走近后屏幕右侧（离右边缘 230 像素，`LOOT_RIGHT`）一列**窄卡片**（约 160 宽，图标 + 名字折行 + 一行小字，`item_view.gd` 的 `card()`），一件一张、箱子里的也拆开，点卡片直接拾取；卡片放在滚动容器里最多露 4 张，多的上下滑（底下写「共 N 件 · 上下滑动」）；键盘 T 拿最上面那张。用户先后否定了「格子 + 拾取按钮的面板」和「太长、太靠右的卡片」。掉落模型放大了约一半。搜点搜完在旁边放一只「搜得」箱子，同样走卡片。
- 一键服丹**只在大厅**（用户明确要求，屏幕底部正中，`scripts/hall_pills.gd`，键盘 H）：吃洞府仓库里的修为丹，每 0.3 秒一颗、每颗在主角头上单独飘「修为 +N」（逐颗显示、不汇总），升级另飘「修为精进」；到瓶颈就停、剩下的放回仓库。局内不再有一键服丹按钮（背包里仍可单颗服用）。
- 修为（境界内小等级 lv + xp）存档：`Profile.cult(realm)` / `set_cult`，进大世界接着用，结算时写回（陨落也不掉）。
- 大厅的键位 / 招式说明默认藏起（hud.gd 的 show_hints，F1 打开）。
- 出生点：正常游玩随机落在草原外圈（meadow_level `_raid_spawn`），自检仍在原点。
- 新模型拷在 `assets/creatures/`（herb_* / jar_* / chest_* / altar_rune / grave_stele / urn_* / scroll / bone / crystal），新图标 `assets/ui/icon_{herb,key,tool,ring,lingshi,guard,seek,vital}.png`（原图在 `_tasks/ui_kit/raw/`）。

**Why:** 原来撤离没有意义（仓库只写不读、境界死了不掉、东西只从怪身上来），用户要做真正的搜打撤。
**How to apply:** 改数值先看 raid_items.gd / raid_search.gd 的表；自检 `-- --raid-shot --raid-econ`（run_hidden，约 3 分钟，`[econ]` 行 + `raid_e*.jpg`），流程在 `scripts/raid_selftest.gd`。相关：[[loop-world]] [[raid-ai-tuning]] [[paper-xianxia-ui]] [[mobile-first-block-style]]
