---
name: numbers-rework-hammer
description: 2026-11-23 数值 / 战力体系对标 Hammer 重构：量级曲线 G、区域境界档、伤害公式、PvP 另一套、天道压制只压心得、修为单位、本境丹 / 霸主精魄、溢出结转、校准方法和坑
metadata:
  node_type: memory
  type: project
  originSessionId: 56892b15-dc20-4b69-bb00-518bf08dbf71
  modified: 2026-11-23T13:10:57.132Z
---

**2026-12-04 起修为丹 / 打坐 / 回春丹全删，杀怪当场涨修为（KILL_BASE 18），本文件讲丹 / 打坐的部分已作废**：见 [[kill-xp-no-pills]]

2026-11-23 用户要求「对标我给你的项目（Hammer，H:\Hammer，迷你世界 UGC 的修仙挂机游戏），重构游戏的数值 战力」，并逐条拍板：照搬曲线形状（不搬 309 级 / 16 品质）；装备陨落会丢 → 主角自身成长跟上怪、装备只当加成；PvP 用另一套平衡数值（每高一境多一点优势、装备封顶、原有单下 / 连击封顶保留）；天道压制去掉伤害压制、只留收益打折；修为丹数值和吃法照 Hammer 经验丹（精魄 / 霸主精魄），其它丹先不做。
已上线 gh-pages `44c96e2`（2026-11-23 21:0x），并已整合进正式工作区（源码没提交）。规格 / 评审 / 日志 / 工具全在 `_tasks/numbers_rework_20261123/`（`docs/numbers_spec.md` 是规格，v2 段覆盖 v1）。

**核心（combat_stats.gd / progression.gd）**
- `CS.G(lv)`：境内每级 ×1.374、突破 ×2.75、每境 ×5.187；24 级后每级 ×1.04（99 级不溢出 int64）。主角光身 攻 / 血 / 防 = 1000 / 2500 / 500 × G。
- 怪按「区域境界档」`Prog.mob_tag(ri, lv)`（REGION_TAG_BAND：草原 [0,1] 黄枫谷 2 血色 3 云梦 4 坠魔谷 [5,7]）走 G，档内照旧按深度线性（`CS.mob_scale`）；`HP_CONV / ATK_CONV` 让同级手感和以前一样（兽 4 下、一下 8.7%）。首领先定档再夹等级：巢穴 `lair_tag(ri) = frag_to(ri)-1`、`boss_level`。
- 伤害 = 攻²/(攻+3.5·防)，倍率放公式外 → `hit_factor / guard_factor`；dmg_in / atk_out 绑目标（`player_dmg_vs.bind(m)`），`RM._target_scale` 读怪 / 修士（meta region）的区域和等级。
- PvP（大世界真人）：`CS.pvp_hit`（招式单位 × PVP_UNIT 9 × 1.08^境界差）发条上点数，三道封顶 × `pvp_cap_k`，守在封顶后乘（PvP 攻 / 守各封 30%）。擂台 ARENA_* 不动（另一会话的，本来就是平衡的）。
- 战力 `CS.power` 返回 float：(血×10+攻×25+防×50)×(0.5+攻+守+0.2养+0.05识)。炼气1 3.75万 → 大乘3 71.6亿。
- 修为单位 `XP_SCALE` 让各境总量 = Hammer（炼气 3208 … 大乘 6.63万亿）；心得 `Prog.insight(lv, k, ri)`（ri 必填，按怪的档乘 XP_SCALE）；`REALM_MOB_LV [2,4,8,11,14,17,20,23]`；`MEADOW_DEPTH_R 480`；出生圈 110~250 米。
- 瓶颈照 Hammer 溢出结转：`overflow_cap`、`carry_over`（跨境 × carry_k 换算），渡劫失败只退半级、局内失败后不自动再起劫。
- 修为丹：本境丹 `Items.rpill(realm, grade)`（只有正处在该境界能服，境界 = 掉落处的档 `pill_realm_at`）、霸主精魄 `Items.overlord(min_realm)`（巢穴首领按 OVERLORD_P 掉，≥ 该境能服）；`pill_use_err` 判能不能服；没有丹毒（tox() 恒 0）、不再有打坐服丹加成；老存档 VER 3 迁移（修为按比例、老丹变「旧·」丹保值）。
- 大数显示 `scripts/num_fmt.gd`（4 位有效数字 + 万 / 亿 / 万亿，≥1e16 科学计数；不用「兆」——随包字体没有）。

**2026-11-24 品质掉率（用户拍板「按方案改」）**：修为丹品质从「权重 × (1+4·深度)^品质」（最深处上 / 极各 32%）改成 Hammer 出品窗口式 `GRADE_TABLE` 三行插值（边缘 80/17/3/0.2、深度 0.5 45/38/15/2、最深 20/40/32/8，`Prog.grade_probs`）；PILL_BASE 按各境界常去深度补平均药力再 ×1.1 → [206,301,342,684,1472,2363,3999,4995]，霸主保底 1.5 → 1.05 × 极品。life_sim 普通 16.0 / 休闲 16.0 / 肝帝 14.6 h，丹 44%。上线 gh-pages `0a086d0`，只换 progression.gdc。策划文档在用户桌面 `修仙策划案/修为与升级数值.md`（数由 `_tasks/numbers_rework_20261123/xp_doc.gd` 跑出）。法宝品阶 TIER_W 分布同样倒挂，没改（建议另做）。

**校准（改数值后照这个重来）**：`--raid-shot --raid-pace --pace-byrealm`（隐藏窗口约 20 分钟，按境界 × 境内三级量杀怪速度）→ 两遍平均成 `_tasks/numbers_sim/pace_realm.json` → `life_sim.gd --pace=res://_tasks/numbers_sim/pace_realm.json`。结果：普通 16.0 h（原 15.9）、休闲 16.5、肝帝 14.4；来源 心得 36 / 丹 43 / 打坐+离线 21%。KILL_BASE 9.07、PILL_BASE ×1.08、KILL_CAP_N 800 是这次校出来的。
坑：life_sim 从实测心得反推 avg_k，要按量的时候的 KILL_BASE 换算（探针现在记 `kill_base`）；溢出结转后丹不再剩下来卖 → 模拟里卡瓶颈缺灵石时先卖丹（真人也会）。

**部署做法（这次的教训）**：我改的 7 个脚本在正式工作区里含测试专项没上线的修复，线上源码不同 —— 去别的会话草稿 / `C:/Users/chenyahan/xian_*` 里找线上源码（小工程 `--export-pack` 编译后和线上 pck 逐项 md5 比，对上的就是），再三方合并「线上源码 + 我的改动」，以线上包为底叠包（`_tasks/numbers_rework_20261123/tools/pck_overlay.py`）。线上源码存在 `live_src/*.gd.txt`。
没做 / 留下的：对波输 28 点、砸地 8 点两条 PvP 旁路（air_melee.gd，格斗专项的文件）没走新封顶；联机协议没有版本号，新旧版本别混一个房间；PvP 数值只在公式表里验过，没双开实测伤害；没真机测。用户真存档迁移前备份在 `_tasks/numbers_rework_20261123/save_backup/`。
相关：[[progression-framework]] [[combat-stats]] [[monster-camps]] [[web-mobile-deploy]] [[concurrent-writers-check]]
