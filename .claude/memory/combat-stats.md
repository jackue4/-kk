---
name: combat-stats
description: 2026-11-21 起的战斗数值机制（combat_stats.gd）：攻击 / 气血条 / 灵力单位 / 技能折算 / PvP 封顶 / 剑冢首领，规则表和实测探针怎么跑
metadata:
  type: project
---

2026-11-20 夜用户要求「给所有修炼阶段建立一套完善的战斗数值机制」（攻击、血量 / 血条、蓝量 / 蓝条、技能伤害，低中高阶段、地面空战、手机联机都要验），
并交代做完先报告、**不自动部署也不推源码**。

- 中枢 `scripts/combat_stats.gd`（CS，无 class_name）。规则：
  - 招式「单位」= 倍率；大厅原始伤害 = 单位 × base(境界)（Realm.LIST dmg 8 … 110）；大世界 = 单位 × 攻击力 atk(lv) = 12 × (1 + 0.2(lv−1))（`CS.raid_hit`）。
  - **气血条仍是 0 ~ 100**（几十处自检、联机同步按 100 写，别改 HP_MAX）；真实气血 hp(lv) = 110 × (1 + 0.3(lv−1)) 只体现在 `CS.to_bar` 折算和玩家牌显示。
  - 灵力按「单位」：`player.mp_max()` = CS.MP_UNITS 90 ~ 130；固定消耗（点射 3、护体 6…）在每个境界都是同样百分比；回复 × 池子 / 100（满池 6.25 秒）；
    玩家牌 / 桌面技能框显示按 `CS.mp_shown` 换回 60 ~ 300。**新写的界面显示灵力数要过 mp_shown。**
  - 连发每柄 × `volley_k`（每秒 = 6.0 × 1.1^(境界−2) 单位，按出剑速度折）、飞剑阵每柄 × `q_k`、剑诀 × `SKILL_K[境界][式]`（目标全中 2 / 3 / 6 × 1.1^(境界−2)，
    按实测折的）、地面连招 × `ground_k`（表里 9/11/17 是按炼气 base 8 配的）、地面格挡擦一成五。
  - 大世界：「攻」法宝封顶 +80%、AI 修士伤害也吃「守」、脱战回复地面 4 / 秒（空中只补「养」加成）、PvP 只对真人封顶（一下 22 点、同一人 30 点余量后每秒 25 点）。
  - 剑冢首领血 = 12000 × `boss_k`（结丹 7552 … 大乘 74331，混着打各境界 54 ~ 66 秒）；炼气 / 筑基进去临时拔到元婴，打完（输 / 跑 / 赢 / 试剑台关掉）还原，只在仍是元婴时才改。
  - 怪：BOSS_DMG 10、枫林傀儡 / 腐尸傀 / 古魔傀影血 ×1.0、裂风兽 ×1.25；为了节奏不跟着变快，`Prog.KILL_BASE` 9.6 → 8.4（普通玩家仍约 16 小时到大乘）。
- 验收：规则表 `godot --headless --path . -s res://_tasks/numbers_sim/combat_table.gd [-- --md=…]`（退出码 1 = 有不合格）；
  游戏里实测 `-- --raid-shot --raid-pace --pace-combat [--pace-realms=0,2,4,7] [--pace-shots] [--touch]`（run_hidden；手机档加
  `--resolution 1701x900 --rendering-method gl_compatibility`），打印每个境界的灵力回满、地面连招、空中普攻、剑诀单体、连发、飞剑阵、怪打主角掉条。
  实测要点：飞剑阵要等 `swords.is_ready()` 召齐再量；释放木桩前先把 `air.target` 置空。
- 顺手修的旧 bug：`air_melee.gd` 的 `_is_launched(t)` 参数原来标 Node3D，被打飞的怪一死（大世界的怪死了立刻释放）就每帧报错、空战 tick 中断。
- 没动、只报告的：空战对波输了扣固定 28、拳劲对拼 14、落地 8（air_melee.gd，别的会话在改）；air_foe 撞墙伤害按旧口径（air_foe.gd 有别的会话的改动）。
- 改之前的备份 `_tasks/backup_20261120_combatstats/`。相关：[[progression-framework]] [[raid-ai-tuning]] [[insight-orb-fx]]

**2026-11-23 起攻 / 血按量级曲线 G（1000 / 2500 / 500 × G）、怪按区域境界档、伤害用 攻²/(攻+3.5·防)、大世界 PvP 用 pvp_hit 另一套**：见 [[numbers-rework-hammer]]；本文件里的线性攻血公式已过时（招式单位、气血条 0~100、擂台 ARENA_* 仍然有效）。
