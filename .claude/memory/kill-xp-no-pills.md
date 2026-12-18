---
name: kill-xp-no-pills
description: 2026-12-04 丹药改版：修为丹 / 霸主精魄 / 回春丹 / 丹毒 / 打坐全删，杀怪当场涨修为，只剩破境丹；KILL_BASE 18、离线收益、老存档折灵石、自检
metadata:
  node_type: memory
  type: project
  originSessionId: 7816324d-27b5-4645-aa4b-1361ffc1d99e
  modified: 2026-12-04T03:30:56.005Z
---

2026-12-04 用户原话：「我不要做吃丹这种玩法了，我想做大世界打怪升级这套……唯一可以保留的丹药，就是突破用的，经验丹不存在了」「打坐挂机也不要了，离线挂机可以保留」。
用户拍板：杀怪**当场**进修为（能当场升级、陨落不丢，本局上限 / 天道压制照留）；回春丹也删；灵田产出只卖灵石（丹房只剩残片合破境丹）。

- 修为来源只剩两条：杀怪（`raid_manager.add_insight` → `Prog.profile_add_xp`，每 15 秒节流存档 `_save_t`）+ 离线（`Prog.offline_rate(realm)` = OFFLINE_XP × XP_SCALE，封顶 8 小时）。
  变量 / 函数名还叫 insight「心得」，玩家看到的字全改成「修为」。
- `Prog.KILL_BASE` 9.07 → **18.0**（life_sim：普通 16.0 / 休闲 16.2 / 肝帝 13.6 小时到大乘，改版前 16.0 / 16.5 / 14.4；杀怪八成、离线两成，本局上限没碰到）。DEATH_KEEP 删了。
- 老存档：`Profile._purge_pills()` 每次读档跑，kind=="pill" 的东西（仓库 / 随身 / 戒 / live）按 value 折灵石 + 一条提示；VER 4。
- `hall_pills.gd`（节点名还是 HallPills）只剩瓶颈时的渡劫条；主城修炼场不再打坐（`hub_hall.meditating` 恒 false 留着给别处读），瓶颈时那里点「渡劫突破」。
- 删了的素材：assets/ui/icon_pill*.png（含通用 icon_pill）和 _tasks/ui_kit/raw 的原图；assets/items/pills/ 里是**破境丹**模型，留着；掉落的丹丸外形 "pearl" 现在只给破境丹用。
- 自检：`--raid-shot --raid-econ`（2b 老丹折灵石、3 杀一只当场进存档 / 撤离不改修为）；raid_selftest 里加了每帧回满气血 `_keep_alive`（宝库首领会一下打掉七成多）。
  econ 里「瓶颈（身上没丹）应为 1 / -1」实得 -1 / 1 是 12-03 第一次瓶颈送筑基丹造成的老期望，不是这次的问题；搜点「拾取面板 0 项」是 11-30 开箱爆出以后的老现象。
- 没动：brawl/*（别的会话的）里的「心得」字样、ally_brain 的「服丹」AI 台词、_tasks/ui_kit 的 meta_ui_test（还期望 pill 一栏）、reports/ 下的老数值快照。

**Why:** 等级解锁 / 传承培养都要杀怪，吃丹玩法和它打架。**How to apply:** 别再加修为丹 / 打坐类来源；改杀怪数值后用 life_sim（`--o=kb:X` 是替换）重校。
相关：[[progression-framework]] [[numbers-rework-hammer]] [[insight-orb-fx]] [[hub-hall]] [[farm-planting]] [[raid-extraction-loop]] [[break-anywhere-reel]] [[level-unlocks]]

**同日第二轮（用户：「击杀怪物获得的经验，通过富文本的形式漂浮在玩家旁边，富文本风格卡通明亮一点，不同经验数值的颜色不一样（做2D的即可），然后飞到玩家身体里面……左上角的个人信息下面，加一个经验条」）：**
- `scripts/xp_pop.gd`（CanvasLayer，insight_fx 的子节点）：灵光到身上 → 身侧弹出「修为 +N」（弹性放大、逐字蹦、星星）→ 悬停 0.85 秒（连杀并进同一条、数字滚上去）→ back-in 弧线吸进胸口（拖尾 + 亮环）→ `on_absorb` 才给 `mgr.insight_arrived`。
  四档颜色 `tier_for`（按「本境界在常去区域打一只普通怪」的倍数：<1.8 薄荷 / <4.5 金 / <11 桃粉 / 以上彩虹），首领分五颗飞，档按整只算（orb 带 `full`）。原来头顶的 Label3D 飘字删了。
- `player_plate.gd` 底下修为条（SIZE 高 112 → 140，XP_RECT）：显示的是「已经飞进身体」的修为（扣 insight − insight_shown），跨级先涨满、金色闪「升级！」再从头涨，瓶颈金色「修为已满 · 渡劫突破」；`xp_pulse(col)` 由飘字到达时调。头像弧 / 等级角标跟着条显示的走，气血上限 / 战力仍按真等级。
- 自检 `-- --xp-pop-test [--touch]`（scripts/xp_pop_selftest.gd，10 项，截图 xpp_*）。注意：木兰草原里结丹被天道压制，同样的经验系数颜色档会低（按真实数值定档是对的）。

**同日第三轮：撤离成功的结算页**（用户：「进入结算界面的时候，背景虚化，只需要展示玩家这一局获得了多少经验，一直有数值再跳。经验条快速移动，然后经验条下方展示这一局获得的资源，一个一个跳出来，重复的资源叠放数字x数值即可，整个效果要卡通q弹，跟你前面做的那个类似」——他说很喜欢飘字那套）：
- `scripts/raid_result_fx.gd`（CanvasLayer 50，挂在关卡下、随关卡释放）：先把别的界面层藏一帧、拍当前画面缩到 ≤150 宽再 ×4 三次插值当糊背景；「撤离成功」弹性大字 + 慢转光芒 → 「本局修为 +N」滚数（滚时字一个个跳）→ 修为条（从结算真数倒推本局开始的等级，跨级闪白 + 「升级！」+ 等级金章蹦）→ 收获格子一格格弹（`raid_hud.result_res`：背包同名同阶 / 传承材料碎片 / 功法，×N 从 1 数上去，超 16 种最后一格「+N」）→ 「点击任意处继续」，放完 2.6 秒自己关；中途点 = 跳到放完。
- raid_manager._finish 送回主城前 `await hud.wait_result()`；**身死那页还是老纸面板**。藏掉的界面层在 _exit_tree 还原。
- 自检 `-- --result-test [--touch]`（scripts/raid_result_selftest.gd，8 项，截图 rst_*）；线上 gh-pages 6b71a0f。
- 同日追加：「点击继续」贴底、收获格子在修为条和它之间自适应（两排放不下就缩格子，layout_overlap 自检）；**用户定了武器（拳 / 剑 / 法诀）不要单独经验**（技能、武器都跟玩家等级开放），只有传承有熟练 → 结算页修为条下面加一行传承熟练（raid_hud._result_inh，跨解锁等级弹「解锁「X」」）。线上 gh-pages 8611ba0。
- 12-04 傍晚用户截图嫌飘字「底部有个小光影」：Glow 原是四圈硬边椭圆叠的（地面上看得出灰环），改成一张平滑径向渐变按字宽铺、更淡（线上 a57ea18）。字后面的光晕别再用硬边圆叠。别的会话会在我的包上叠包（9ac3f9b 等），推之前必须用 `git show origin/gh-pages:index.pck` 取真线上做底。
