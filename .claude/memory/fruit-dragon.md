---
name: fruit-dragon
description: 2026-11-26 化龙果实（Blox Fruits 式变身秘技）：果键 X / 触屏「果」，15 秒化龙换四招，觉醒换龙觉醒四招，神龙降世终结；文件、接线、自检、用户定的规则；下一个是法天象地 + 通用框架
metadata:
  node_type: memory
  type: project
  originSessionId: 63ceacef-5f49-4a48-9400-2db2f6b9439b
  modified: 2026-11-30T02:53:34.514Z
---

用户 2026-11-26 调研 Blox Fruits 后定的玩法（原话要点）：「果实作为一个小技能，点击后使用，替换现在英雄的技能」→ 定稿：
化龙 **15 秒**期间 E/Z/Q/R 全换成龙招；化龙中觉醒 → 龙的觉醒四招、**化龙计时暂停**；觉醒 R「神龙降世」= 整个人变神龙盘旋俯冲砸地，**放完觉醒和化龙一起结束**；
不化龙时觉醒照旧是英雄自己的；英雄觉醒中**不能吃果实**；结束换回英雄技能，**虚弱 1.5 秒（不能闪现）**，**冷却 35 秒（从结束算）**。
平时是半龙形态（龙角 / 龙爪 / 龙鳞 + 小龙魂），受击框不改；只有终结技整个人变龙。用户要求「表现、手感、技能特效、视觉表现都要重点打磨，一定要有视觉盛宴」。

**Why:** 用户认为 Blox Fruits 的核心是果实，要把果实机制做成修仙的「秘技」。
**How to apply:**
- 按键：**PC 是 X**（F 已是「飞」，空战里 F = 转光遁，别占）；触屏「果」键在觉醒键左边（touch_controls 的 mode "fruit"）。
- 文件：`scripts/fruit_layer.gd`（player 下的 "Fruit"：can_eat / eat / end / tick，换 `player.kit` 指针、英雄 kit 仍每帧 tick）、
  `scripts/heroes/def_dragon.gd`（技能表 + 14 个招式 + DUR/CD/WEAK）、`kit_dragon.gd`（extends kit_base，转发英雄 kit，remote_fx 号段 **100~129**）、
  `poses_dragon.gd`（已进 combat_poses PACKS）、`dragon_body.gd` / `dragon_serpent.gd`（ShenLong.glb 静态网格 → 顶点着色器沿 24 节脊线弯曲，身体跟头部轨迹；去鞍；实体 / 灵体 / 觉醒金赤）、
  `dragon_fx.gd` / `dragon_breath.gd`（龙息火流、爪痕、摆尾、龙吟、变身、俯冲砸地）、`dragon_cine.gd`（终结技镜头 + 漫画帧 + 题字）、`shaders/dragon_*.gdshader`、`assets/fruit/`。
- 接线：air_melee `_layer_moves`（_mv 先查）、`pvp_flags` 64 = 化龙 / 128 = 神龙（remote_player 按位挂半龙外形 / 神龙）、can_blink 虚弱判断、full_dragon 时不许擒拿 / 对拳；hud 第 5 格「X 化龙」。
- 共享改动：`AwakenCine.ui_hide/ui_restore`（演出期间藏 HUD / 触屏 / 一键服丹条等，计数式，所有英雄觉醒都受益）。
- 龙息期间有一个肩后机位的平滑偏移（cine_k ≤ 0.85，不是切镜头）—— 和 [[no-skill-camera-cuts]] 擦边，用户没表态。
- 自检：`--tsb-show=<英雄> --tsb-only=fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend`（opt-in，PASS 行断言计时暂停 / 终结收尾 / 虚弱 / 冷却 / 觉醒中不能吃）；总览图 `python -I _tasks/fruit/sheet.py <英雄> <tag> [列] [宽] [挑帧]`。
  过程文档：`_tasks/fruit/DESIGN.md`、`build_reports.txt`、`polish_reports.txt`。试剑台走查的木桩已挪到 9 米外（避开出生台白圆盘）。
- 实测单位（镇岳）：龙息 1.5 / 龙爪 1.3 / 摆尾 1.0 / 召龙 1.6；觉醒 ×1.3 后 焚天 3.12 / 裂空爪 3.12 / 龙卷 2.6 / 神龙降世 3.9。
- 没做 / 没验：真机 / 双开真人对打没测；背后视角下龙息 12~28 米那段在屏幕上还是偏短；远端看到的神龙没有俯仰；英雄自己觉醒特写偏奶黄（awaken_fx 共有问题）；选果实入口还没有（现在所有英雄档都带化龙）。
- **11-27 起化龙已并进上古传承框架（[[inherit-system]]）**：技能按熟练解锁（Lv1/3/6/10）、按技能觉醒；15 秒 / 4 招全开的说法只对满级满觉醒成立。法天象地暂缓（用户先要框架）。
- **（旧）下一个：法天象地**（用户 11-26 已要求先讨论），并在做它时把果实改成**通用框架**（`scripts/fruits/<id>/` 三件套 + 果实基类 + 每颗 30 个特效号段 + 状态位编码果实 id + 存档「当前果实」+ 英雄选择界面加「果」圆片）。我提的法相方案：玩家模型放大的半透明法相同步摆姿势，青铜墨色避开镇岳金身，Q 做防守技 —— 四个问题等用户拍板。

相关：[[tsb-pvp-rework]] [[web-mobile-deploy]] [[no-flashing-screen-filters]]

**11-27 化龙二期（`_tasks/fruit/DESIGN2.md`）：** 用户原话要变身演出、喷火可操控、觉醒直接操控大龙。做了：
- 变身演出 `kit_dragon._intro_*`：32 米实体巨龙从身后冲起盘升到 19 米、龙吟，再缩成 4.2 米实体小龙到玩家左侧跟随（`dragon_serpent.drive_facing`）；平滑拉远镜头（cine_k ≤ 0.7），无敌 1.2 秒；远端 kind 113。
- 龙息：按住喷、松手停（火量 3 秒 / 焚天 4 秒，冷却从停火算），触屏 E 键按住变技能摇杆左右 ±75°、转速 ≤120°/秒，PC 鼠标 + A/D；接口 `breath_begin / breath_steer / breath_release / breath_end`；远端 kind 111/112。
- 觉醒驭龙 `scripts/heroes/dragon_rider.gd`：22 米金赤神龙、镜头拉到约 17 米、WASD / 摇杆游、空格升右键降 Shift 疾（触屏 升 / 降 / 疾）、攻键三段（扑咬 / 甩尾 / 火球）+ 长按龙息、四技能从龙身放、神龙降世从当前高度俯冲；只头部受击、伤害减半、免擒拿对拳；远端 kind 120–127、状态位 128|1<<15 骑 / 128|1<<16 缩回。
- 走查 `fintro / fbr / frider`；**化龙改动的部署这次交给「水果技能专项」会话统一整包做**（它同时改了本命传承 + 启灵页）。
- 没定：驭龙 PvP 偏强（工作者建议受伤 ×0.7 / 攻击冷却加长 / 驭龙伤害倍率）；PC 上龙息也限 ±75°；擂台里能飞出界（只有警告）。

**11-30 化龙三期（`_tasks/fruit/DESIGN3.md`）：** 用户点名要的：
- **传承登场通用演出** `scripts/inherit/inherit_cine.gd`（`InheritCine.play(player, id, opts)`）：正面特写（用户明确要的，是 [[no-skill-camera-cuts]] 的例外）+ 右侧毛笔题字「传承」印 + 名逐字写出；def 可配 cine_title / cine_col / cine_pose / cine_fx 等，以后所有传承共用。
- 化龙的龙：**灵体半透**，登场变大再缩回，**绕身盘旋**（半径 2.5 米、4 秒一圈，转到镜头一侧抬高变淡）；驭龙的 22 米龙仍是实体。
- 龙息**能量制**：松手不进冷却、能量喷光才进冷却（8 / 焚天 7 秒），冷却完回满；再按只点火 0.08 秒；驭龙长按龙息单独一份能量。
- 平时 R = **召出 15 米灵体飞龙自主作战**（`scripts/heroes/dragon_summon.gd`）：时长 6 + 0.3 ×（Lv − 1）秒，索敌 灵宠 → 玩家 → 野怪，有血量、能被任何攻击打、血空提前散；**战斗体接口** `scripts/combat/combatant.gd` + `combat_registry.gd`（以后灵宠互斗用，`combat_foes` 组接进了 Proj.targets）。
- **觉醒不区分**：英雄觉醒中也能用传承，直接进驭龙（`kit_inherit.on_awake_join`）；驭龙 R 神龙降世 = 前方 ±60° / 40 米随机锁最近敌方玩家 → 0.5 秒冲过去 → 4 米内才算咬中 → 叼着拔高甩两下再砸地；没咬中扑空不结束；只有野怪 / 没人 = 老俯冲。远端被叼走新 RPC `_dhold`。
- **联机协议升版**：`DISC_TAG = XIUXIAN_T3`、`A_TAG = XXARENA2`（新 @rpc `_dhold` / `_sum_state` / `_sum_hit`）→ 局域网 PC 包要换。
- 走查新增 `fcine / fen / fsum / fawake2 / fgulp`；双开 `run_pair.py <tag> --pvp-rules=gulp|fsum|ride`。安静机器上全套 52 PASS、0 FAIL；机器忙（多个 Godot 并跑）时 fbr / fcnt / faw* 会按真实时间假失败。
- **11-30 晚「飞龙缩成一团卡住」修了**：根因 = 龙身沿龙头轨迹按弧长排开，龙头掉头顺着身子冲回去 / 原地小圈 / 来回抖 → 轨迹叠成一团（飞龙冲撞起手那下掉头 140°，实测摊开度 0.06）。
  修两处：`dragon_serpent._untangle`（剪圈 / 顺身回冲时甩身、0.2 秒混过去；`drive(head, up, facing)` 第三参给朝向 = 后坐时身子往后推不甩身）+ 飞龙冲撞蓄力改成顺势昂首、起冲甩身弧（不再瞬间掰方向）、扑咬后改从头顶掠过。
  自检：无头 `_tasks/fruit/curl_check.gd`（8 种龙头运动）；走查里 `fcurl` 行（frider/fsum/fgulp/fawake2 跑完自动打，按段统计，故意盘圈的 GROW/SHRINK/WAIT/shenlong 不算）。新招别再让龙头瞬间反向。
- 驭龙镜头 11-30 用户**两次**要再远：CAM_D 17 → 26 → **34**、CAM_SIDE → 6、CAM_FOV 54 → 58（长焦会把龙放大、显得近）。frider 打「镜头」行：实际机位平均 / 被拉近帧数和原因（试剑台立柱会拉近）。
- 没定 / 留意：召龙对真人每 1.2~1.8 秒一次 0.4~0.55 秒硬直，PvP 可能偏烦；远端飞龙插值偶尔一帧跳 1.5 米（负载下）；驭龙 PvP 偏强（二期就提过）。部署这次也交给「水果技能专项」会话整包做。
