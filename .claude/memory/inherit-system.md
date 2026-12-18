---
name: inherit-system
description: 2026-11-26/27 上古传承（通用果实框架）：48 枚名录 / 五品阶 / 启灵抽卡（CS:GO 卷轴 + 小丑牌揭晓）/ 熟练度解锁技能 / 按技能觉醒 / 碎片合成 / 五合一 / 分解；11-27 起传承是消耗品（份数 cnt，吃一次扣一份）、地上掉落用图标；文件、数值、自检；化龙已接入
metadata:
  node_type: memory
  type: project
  originSessionId: 63ceacef-5f49-4a48-9400-2db2f6b9439b
  modified: 2026-11-27T02:07:47.538Z
---

用户 2026-11-26 原话要点：「先不做第二个果实，先把这套核心的机制做成一个通用的框架，果实怎么来，怎么用，怎么养成」；「果实在游戏内叫上古传承，单独新增一个 ui 入口」；
图标用 `修仙秘技图标/Q弹灵丹立体版`（48 枚 Q 弹灵丹，192²）；交互参考 Roblox 武器页（虚化场景 / 中间大图标 / 左类型 / 右技能 / 左右滑动 + 过渡）+ **小丑牌**的着色器和手感；
抽卡「类似 csgo 的开箱，但做成小丑牌这种形式，让玩家看的很爽，刺激」；熟练度解锁技能 + 提伤害；觉醒按技能（重复抽到 / 碎片合成 / 五个低阶合一个高阶）；商店来源先不做。

**Why:** 用户认为 Blox Fruits 的核心是果实；以后所有传承都基于这套框架做。
**How to apply:**
- 设计和接口：`_tasks/inherit/DESIGN.md`（第十一、十二节是两轮修订的改动清单——代理不能写报告文件，所以没有 report_*.md）；名录 `_tasks/inherit/roster.json`；代理回报原文 `_tasks/inherit/out_*.md`。
- 代码：`scripts/inherit/`（`inherit_defs.gd` 常量表 / `inherit_store.gd` 存档与所有操作，**一律经 Store 读，别直读 Profile.data()["inherit"]**，见面礼在第一次 `data()` 时发 /
  `kit_inherit.gd` 通用 kit 基类（kit_dragon 继承它）/ `inherit_ui.gd` 壳 + `page_codex / page_grow / page_draw / page_forge` 四页 / `inherit_card.gd` 卡 / `draw_reel.gd` 卷轴 / `reveal_fx.gd` 揭晓）；
  着色器 `shaders/inherit_card|reel|rays.gdshader`；素材 `assets/inherit/`（icons、icons_hd 天神阶 2× 本地放大、mats、reel_icons 图集）、`assets/ui/meta_icon_inherit.png`、`assets/audio/inherit/`。
- 入口：主城右上第一个圆钮「传承」（hud 的 dock 改成 5 颗），有新得 / 进启灵页后又攒了材料时带红点。
- 数值（都在 inherit_defs）：品阶 凡 12 / 灵 13 / 玄 11 / 天 8 / 神 4（神阶 = 化龙(青龙游身) / 赤牙龙噬 / 丹凤还阳 / 潮皇分海）；ODDS 45/30/16/7/2，20 抽天阶保底、80 抽神阶（60 起每抽 +4%，实际综合神阶 ≈2.94%）、首抽天阶+、十连玄阶+；
  `RATE_UP 0.35`：抽中神阶时装配中的可用神阶占约 51%；一抽 = 兽骨 8 + 灵晶 2，古魂 = 那一抽不出凡阶；合成 20/30/50/80/100；分解 5/8/12/20/40；熟练 1~30（`300×1.12^(L−1)`），
  **解锁 E/Z/Q/R = Lv1/3/6/10**，伤害每级 +2%（PvP 封顶 +30%），Lv20 时长 +2 秒、Lv25 传承冷却 −10%；觉醒 aw 0~4 按 E→Z→Q→R，只有已觉醒的槽在英雄觉醒时换觉醒版，R 觉醒才有神龙降世。
- 大世界：传承模式（化龙中 / 虚弱期）击杀给熟练（kill_exp），掉兽骨 / 灵晶 / 古魂 / 碎片（`DROPS`，不占背包格），`settle`：熟练全收，材料撤离全收、身死留一半。试剑台 / 擂台不给。
  没碰别的会话在改的丹药掉落（`Items.roll` / `Data.roll_loot` / `raid_pickup._look` 的 pill / key 分支）。
- 自检：`<godot> --headless --path . -s res://_tasks/inherit/sim.gd`（179 项）；界面 `bash _tasks/inherit/fix2_run.sh desk|mob [档…]`（`-s res://_tasks/inherit/ui_test.gd -- --inherit-ui-test=<档>`，截图 `_shots/preview/inh_ui_<档>_f2[m]_<n>.jpg`，拼图 `python -I _tasks/inherit/sheet.py <档+tag> 列 宽 每几帧`）；
  果实走查多了 `flock`（新档只有 E 能用）/ `faw2` / `faw0` / `fdmg` / `fraid`（要 `--tsb-level=mulan`）；开关 `--inherit-max`、`--inherit-grant=<id>[:lv[:aw[:cnt]]]`、`--inherit-mats=<n>`。
- **2026-11-27 改成消耗品**（用户：「吃一个就消耗一个传承，永久的传承需要付费购买，先不做」；DESIGN §十三，接口见那节末尾）：存档 v2 每枚 `cnt` 份 + `perm`（永久，只有字段），
  化龙一次 `use_one` 扣一份（变身成功那刻、局内也立刻存盘），进度（熟练 / 觉醒）跟传承不跟份数；「余份」没了，结果 outcome `copy`；融合 / 分解从份数取、装配中的留一份（`force` 确认才动）；
  见面礼化龙 ×3、老档 `cnt = spare + 1`；`--inherit-max` ×99、`--inherit-grant=id:lv:aw:cnt`。
  地上的传承材料 / 碎片 = 图标公告板（`raid_pickup._build_inh`、`shaders/inherit_drop_icon|halo`，加色光晕要 `fog_disabled` 不然兼容渲染器里是方片），普通怪的也掉地上、走近 4.2 米自己吸过来。
  走查 `fcnt` / `fdrop`（mulan），`fraid` 要放最后（结算回主城）。
  传承页界面（DESIGN §十三末「界面这一半」）：卡画窗右下角「×N」（0 份卡略暗）、`UI.copies_tag` 小牌（图鉴右栏 / 养成名字旁）、养成 0 份 →「去启灵」；
  启灵印章只剩 新得 / 觉醒 n/4 / +1 份；炼化品阶片「×N」、装配中那枚格子写「留一份备用」，用掉最后一份（融合 / 分解）都要二次确认；ui_test 新档 `keep`。
- **11-27 用户定：试剑台 / 擂台 / 主城里化龙也照样扣份数，不做免费**（原话「不需要免费」）；擂台倒计时里不让吃（不白扣），吃完 1.2 秒内被重置会退回那一份。
- **11-27 晚用户定：照 Blox Fruits 做——吃一份 = 绑定为「本命传承」，之后化龙不限次数（只看冷却），吃另一枚才替换；份数是存货（绑定 / 觉醒 / 五合一 / 分解）；高阶要真稀缺：随机神阶约 20 小时以上、指定神阶碎片合成终局约 50~60 小时；碎片合并成一种。**（DESIGN 第十四节；熟练 / 觉醒按传承保留，RESET_ON_SWAP 开关）。前面「每化龙一次扣一份」那套作废。
- **11-30 用户纠正：碎片要分品质**（「还是要分品质的，这样才有意思……不同品质碎片掉落概率也不同」）——五阶碎片各自记账、各自掉率（按地区的传承自己的表），合成花本阶碎片；第十四节的「合成一种碎片」作废，稀缺度目标不变（DESIGN 第十八节——十五~十七已被占）。落地：存档 v4 `shard_tiers`（v3 统一碎片按价值全折凡阶、v2 分阶按本阶价值折）；SHARD_TIER 神阶草原 0.8% → 坠魔谷 3.5%；合成 20/25/30/40/50 本阶碎片、分解 2/2/3/4/5；身死天/神阶碎片向上取整；顶栏五个数 key s0..s4。
- 导出：`export_presets.cfg` 排除了 `修仙秘技图标/*`、`reports/*`、`research_notes/*`。
- 没做 / 没验：商店来源；其余 47 枚传承的技能（能抽能养不能装配，显示「技能待参悟」）；音效没人听过（自检用 Dummy 音频）；真机没测；天 / 神阶大图只是本地放大，要真高清得重画；卷轴「差一点」的近失演出和神阶出卡 0.2 秒全屏金闪要不要保留，等用户定。

相关：[[fruit-dragon]] [[meta-ui-overhaul]] [[comic-ui-direction]] [[web-mobile-deploy]] [[raid-extraction-loop]]
