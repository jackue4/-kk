---
name: progression-framework
description: 2026-11-20 起的数值框架（心得 / 修为丹品质+丹毒 / 打坐离线 / 突破吃灵石+破境丹 / 地点定难度 / 房间时钟轮换）在哪、怎么用实测 + life_sim 校准
metadata:
  node_type: memory
  type: project
  originSessionId: 56892b15-dc20-4b69-bb00-518bf08dbf71
  modified: 2026-11-20T11:45:40.361Z
---

**2026-12-04 起修为丹 / 打坐 / 回春丹全删，杀怪当场涨修为（KILL_BASE 18），本文件讲丹 / 打坐的部分已作废**：见 [[kill-xp-no-pills]]

2026-11-20 用户拍板并让我直接改进游戏：搜打撤为核心，按「七点」重构 + 数值成长，**不碰其它模块**（空战、格斗、画面等）。

- 数值中枢 `scripts/progression.gd`（下称 Prog，无 class_name，只 preload raid_data；raid_data 不能反过来 preload 它，存档在 Prog 里运行时 load）。
  **2026-11-20 晚起校准用 `_tasks/numbers_sim/life_sim.gd`**（headless `-s`，直接调 Prog / raid_items 的真代码，几秒出结果；`--o=kb:..,pill:..,med:..` 试数，
  注意 `kb` 是替换 KILL_BASE 不是乘）。杀怪速度来自游戏里实测：`-- --raid-shot --raid-pace` 的 `[pace-json]` 存成 `pace.json`；真人按探针的 0.7 算。
  sim2.js 假设每分钟杀 4 只，实测是 13 ~ 24 只，**已过时**。
  实测后的节奏（2026-11-20 夜用户要「稍微快点」，心得 / 丹 / 打坐三条各 ×1.2 之后）：普通玩家第 63 局 / 第 16 天 / 实际在玩 16 小时到大乘
  （用手机档实测的杀怪速度算 14.6 小时；真人杀怪按探针五成 ~ 十成算 19 ~ 13.4 小时），来源 心得 37% / 丹 42% / 挂机 20%，每个境界比例都差不多；
  休闲第 40 天、肝帝第 5 天，三种人都是 15 ~ 17 小时。关键参数：心得 8.4 × 1.19^(怪等级-1)（2026-11-21 战斗数值调了怪血以后从 9.6 收回来）（跟每境界局数 ×1.6 对齐，别改成跟修为曲线 1.4 走——
  那样后期杀怪占八成）、本局上限 = 常打的怪 × 480 只、PILL_EXP [66,168,432,1116,2868]、MED_RATE 0.43 → 12.52、突破价结丹后约 ×3。
  `--pace=res://_tasks/numbers_sim/pace_mobile.json` 用手机档实测的杀怪速度跑。
  局域网结果页 `_tasks/numbers_sim/pace.html`（读 life_result.json / pace_before.json / pace.json；serve.py 根路径跳这页）。
  **报告页的服务开在 8770**（`python serve.py 8770`）：8765 / 8766 是 `.claude/launch.json` 里网页版本地预览的端口（xian-web / xian-web-perf），
  别的会话部署前会拿 8765 跑网页探针——2026-11-20 夜我的报告页占着 8765，害格斗专项会话的部署自检打到了报告页上。
- 七点：① 怪等级 / 掉落价值 / 丹品质看「区域 + 深度」（Prog.depth_at / mob_level / value_mult），不看局内时间；② 个人 20 分钟从自己进图算，房主撤出时房里有人就 `net.keep_room()` 不散房，
  房主关房先发 `_closing`（客户端 room_collapsed = 撤离成功结算），无通知断线走 room_lost（不算成功）；③ 房间时钟 `net.room_t`（真实时间、房主 10 秒校时只往前）驱动传送阵每 300 秒轮换（2 古阵 + 1 灵石阵）和裂隙（每 600 秒的第 420 秒开 120 秒）；
  ④ 巢穴打掉空 600 秒再刷、必掉残片、无全局 ×1.15；⑤ 搜点 480 / 900 秒刷新；⑥ 局内不升级，杀怪攒心得、撤离才化修为；⑦ 天道压制只压 PvE。
- 两种丹：修为丹（5 品阶 × 下/中/上/极品，丹毒限速）和破境丹（只在禁地出，坊市只卖筑基丹、降尘丹，残片 3 合 1）。突破 = 修为满 + 破境丹 + 灵石，主城修炼场能渡劫。
- 存档 VER 2：老存档 xp 清零（曲线放大了 10 倍）。新字段 tox / tox_t / seen 必须进 raid_profile 的 `_fresh` / `_fix_types`。
- 改动前的备份在 `_tasks/backup_20261120_progression/`。说明页 `_tasks/numbers_sim/framework.html`（`python serve.py` 局域网 8765 端口分享）。
- 相关：[[raid-extraction-loop]]、[[raid-ai-tuning]]、[[xiuxian-godot-workflow]]

**2026-11-23 起数值大改（对标 Hammer），本文件里的修为总量 / 丹药 / 心得基数已过时**：见 [[numbers-rework-hammer]]（修为单位 XP_SCALE、本境丹 / 霸主精魄、溢出结转、KILL_BASE 9.07、按境界实测的 pace_realm.json）。
