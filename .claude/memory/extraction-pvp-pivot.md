---
name: extraction-pvp-pivot
description: 搜打撤 PvP 版本 11-25 起拆到 extraction-pvp 分支单独开发（不部署）；主干 raid-block-world 回到吃丹修仙增量挂机，新两关元婴以上可入、跑修仙局内循环，英雄免费且数值跟境界
metadata:
  node_type: memory
  type: project
  originSessionId: e85b2bf8-fad1-47ba-acd2-af87b9603715
  modified: 2026-11-25T13:50:16.067Z
---

**现状（2026-11-25 用户拍板）**：吃丹修仙那套「做得挺好」。搜打撤拉新分支单独开发、和主干解耦。
- **`extraction-pvp` 分支**（`5c25796` 起，已推送）：11-24 搭的完整搜打撤版本，对标 DarkArea（H:\DarkAreaProject）。scripts/ex/ 下的 ex_data / ex_profile / extract_manager / ex_hud / ex_doctor，存档 `user://xiuxian_ex_profile.json`。**不需要部署网页。**
- **主干 `raid-block-world`**（`adac15f`）：纯吃丹修仙增量挂机，带一部分搜打撤内容。
  - 沙海古墟（门 2）/ 天工秘所（门 3）**元婴以上才能进**，算高难区域。
    （2026-11-26 起改了：沙海古墟结丹可进、天工秘所元婴；入口不再是门，是主城头顶的星球，见 [[planet-flight]]）
  - 这两张图跑老的 raid_manager：刷怪点、搜点、神识、古传送阵、裂隙、巢穴首领挂 ExBoss 技能大脑，死亡规则和大世界一样，局域网同图。
  - 分档借用老区域档：沙漠地面 2、洞窟 3（×1.2）；研究所地面 3、地下 4（×1.35）。
  - 英雄全部免费，数值跟境界走，三位只差技能 / 外观 / 打法；选择存在 raid_profile 的 "hero"。
  - 主城四个入口「英雄 / 备战 / 坊市 / 境界」换成修仙内容；农场、打坐、离线结算、一键服丹都恢复了。
- 通用能力两边共用、互相搬：主角、空战、英雄技能、联机、方块世界。文件路径两边保持一致（scripts/ex/ 下留着的没挪），这样修补好搬。
- 局域网：主干的房间广播标记是 `net.gd` 的 `DISC_TAG = "XIUXIAN_T2"`，两边的 RPC 表不同，混房会错位；以后删 / 加 @rpc 时把数字加一。

解耦怎么做的：
- 契约 `_tasks/decouple/CONTRACT.md`，调研和实现报告在 `_tasks/decouple/reports/`。
- 新文件：`scripts/raid_geo.gd`（大世界原样透传）、`scripts/ex/ex_geo.gd`（新图点表 / 分档 / 深度）、`scripts/xiu_map_selftest.gd`。
- 自检：`--level-test desert|lab|mulan`（21 / 21 / 10 项）、`--hero-test=realm`、`_tasks/decouple/t_hub/hub_flow_test.gd --qa-thub`、`_tasks/ui_kit/meta_ui_test.gd --meta-ui-test`、`_tasks/decouple/w4/check_all.gd`（全部脚本能载入）。

**还开着的**（解耦后报给用户的）：
- 英雄击退跟境界走：「格斗专项」11-25 实测炼气 / 结丹 / 大乘连段都接得上，决定不封顶；境界花样（flair）对英雄保持固定 1，要放开得用户点头。
- 炼气时英雄空中打怪约是老角色地面近战的 1/3，算数值取舍，等用户定。
- 元婴进天工秘所地下室会被秒，按设计；铁穹双卫血量偏厚。这两条归数值会话。
- 两台真机局域网没测过（双进程自检过了）。
- map_def 里沙漠洞窟四个落在岩体里的点只在主干修了，extraction-pvp 分支还没搬。

**How to apply:** 主干上的新功能按吃丹修仙规则判断；搜打撤专属的东西只做在 extraction-pvp 分支。通用修补做在一边后搬到另一边。相关：[[raid-extraction-loop]] [[numbers-rework-hammer]] [[tsb-pvp-rework]] [[meta-ui-overhaul]]
