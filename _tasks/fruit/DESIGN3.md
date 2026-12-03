# 化龙三期 + 传承通用演出（2026-11-30）

用户原话：「使用传承的时候，右侧出现毛笔字展示以下信息，传承 传承名，然后给角色一个正面特写，做成一个通用的接口，未来其他传承也要用，然后优化化龙传承表现，化龙的时候，我希望龙还是半透的材质，变大后恢复正常，还是围绕在玩家身边，然后喷火技能我希望做成消耗能量的，消耗完能量进入cd，而不是喷一下就结束进入cd了，改一下普通状态下的大招，飞出去一条大龙(不要比觉醒的龙大)，自动攻击周围敌人一段时间，攻击优先级为灵宠-玩家-野怪，攻击时间随着等级提升，未来会加入其他的灵宠之间战斗，要预留接口，被攻击的玩家可以与飞龙战斗，然后觉醒状态不要作区分，玩家正常觉醒的时候，也可以使用传承，传承直接进入觉醒状态，觉醒后的龙，我希望大招有个命中判定，大招改为自动向前索敌，随机锁定周围最近的一个敌人，向它的位置快速冲刺游龙过去，然后将敌人吃到嘴里，然后正常放招，咬着敌人向下砸落，如果周围没有敌人，而是野怪，则跟之前一样」

背景：一期 `_tasks/fruit/DESIGN.md`、二期 `_tasks/fruit/DESIGN2.md`（含 A/B 接口）、传承框架 `_tasks/inherit/DESIGN.md`（§十四 本命传承：吃一次绑定、之后不限次只看冷却——另一个会话做的，以文件现状为准）；
记忆 `fruit-dragon.md`、`inherit-system.md`、`tsb-pvp-rework.md`、`pvp-fight-rules.md`、`awaken`（`no-skill-camera-cuts.md`：普通技能不切镜头；**这次的传承登场特写是用户点名要的演出，例外**）、`no-flashing-screen-filters.md`、`card-dissolve-not-crack.md`、`web-mobile-deploy.md`（网页发布版碰已释放对象会整页崩：一律先 is_instance_valid）、`mobile-fullscreen-shader-cost.md`（新着色器要预热，二期刚补过 `kit_dragon.warm()`）。

## 一、传承登场演出（通用接口）—— 工作者 P
- 新文件 `scripts/inherit/inherit_cine.gd`（静态入口 `InheritCine.play(player, id, opts := {}) -> Node`，返回演出节点、`finished` 信号；`InheritCine.abort(player)`）。
- 任何传承「用」的那一刻（`fruit_layer` 成功变身时）调用：约 1.4~1.8 秒——
  - **镜头给角色一个正面特写**（机位在角色正前方略偏一侧、略仰，脸和上半身入画；进 0.3 秒、停、出 0.4 秒，用 camera_rig 的 cine_k / cine_xf / cine_fov 平滑接管，不硬切；`_fit` 避墙）；
  - **右侧毛笔字**：竖排或两行「传承」（小一号）+「传承名」（大字，传承名取名录 / def；化龙 = 「化龙」），墨色笔触带一点品阶色描边 / 金粉，逐字写出（笔画遮罩或逐字弹出 + 墨溅），离场时淡出；触屏时避开右下按键区；
  - 演出期间 HUD / 触屏按键收起（复用 `AwakenCine.ui_hide / ui_restore` 的计数式接口）、角色无敌；被打断（死亡 / 离开空战 / 关卡切换）立刻收尾、恢复 UI 和镜头；
  - 每个传承在 def 里可选配：`cine_title`（默认名录名）、`cine_col`、`cine_pose`（摆的架势，默认通用握拳）、`cine_dur`、`cine_fx`（回调：传承自己的特效，化龙 = 巨龙登场）——**通用部分不写死任何化龙内容**。
  - 只本机有特写和题字；别人看到架势 + 传承自己的特效（remote_fx）。
- 化龙接入：特写和巨龙登场叠在一起（特写期间巨龙在角色身后冲起 / 变大，镜头从正面能看到身后的龙）。

## 二、化龙表现 —— 工作者 P
- **龙回到半透明（灵体）材质**：登场的巨龙、平时的龙魂都用 ghost 质感（`dragon_serpent.set_look(aw, ghost)`，ghost ≈ 0.35~0.5，边缘发光、能看清轮廓），**变大（登场）后缩回正常大小**；
- 正常大小后**围绕玩家盘旋**（绕身游动的轨道：半径 ~2.5 米、绕身一圈 ~4 秒、上下轻微起伏；转到镜头一侧时抬高 / 淡一些，别挡人和准星）。喷火时照旧收到一侧。
- 觉醒驭龙的 22 米龙保持实体（用户只说化龙时的龙半透；驭龙是「变成龙」）——如果实体和半透切换不自然，可以在登场 → 驭龙时做一个灵体凝实的过渡。

## 三、龙息改成能量制 —— 工作者 P
- 龙息有**能量条**（满 = 3 秒连续喷，焚天 4 秒）：按住喷、松手停，**松手不进冷却**，剩下的能量下次按住接着用（再按时只有很短的点火，不再完整吸气）；**能量喷光才进冷却**（平时 8 秒 / 焚天 7 秒，沿用技能表），冷却结束能量回满。
- 不喷的时候能量**不**自动回（简单清楚）；按钮上显示能量弧 + 冷却扫圈；桌面第 E 格显示能量条。
- 伤害上限按「每秒伤害」算（一整条能量喷完 = 原来的 1.5 / 2.4 总量），分几次喷总量一样。驭龙时的长按龙息同样用能量制（攻键长按那条单独一份能量，沿用二期参数）。

## 四、平时大招 R = 召出飞龙自主作战 —— 工作者 S
- R（召龙）：身后窜出一条**大龙**（约 14~16 米，**小于**驭龙的 22 米；半透灵体质感，和龙魂同一套外观、更亮），飞出去后在玩家周围一定范围（~35 米）里**自主索敌攻击一段时间**，时间随熟练等级提升：`dur = 6 + 0.3 × (Lv − 1)` 秒（Lv30 ≈ 14.7 秒），结束后飞回、化入玩家身边的龙魂。
- **攻击优先级：灵宠 → 玩家（别队 / 擂台对手）→ 野怪**；同类里取最近；目标没了 / 出圈就换。攻击方式：冲撞穿过（沿途伤害）、扑咬、甩尾、喷一小口龙息；节奏适中（每 1.2~1.8 秒一下），伤害单位照原召龙 1.6 摊到整段，随熟练度的伤害倍率走（PvP 封顶照旧）。
- **飞龙有血量**（按召唤者境界 / 熟练算，大约够别的玩家打 3~5 秒），**能被玩家打**（近战 / 技能 / 飞剑 / 法术命中它都算）；血量打光 → 飞龙消散（烟散 + 碎光），召龙提前结束。飞龙头顶有一条小血条（只在受击后几秒显示）。
- **预留「灵宠互斗」接口**：新文件 `scripts/combat/combatant.gd`（或类似）定义通用的「可被索敌 / 可受伤的战斗体」：`team / owner_peer / kind（pet|summon|player|mob）/ hp / max_hp / center() / hurt_radius() / receive_hit(info, from) / is_alive()`，以及登记表 `CombatRegistry`（register / unregister / query(pos, radius, filter) / pick_target(from, priorities)`）。飞龙登记为 kind="summon"（以后灵宠登记为 kind="pet"）；玩家 / 远端玩家 / 野怪用适配器接进来（不必改它们的类，查询时临时包一层也行）。现在场景里没有灵宠，优先级逻辑照写、自检里放一个假灵宠目标验证顺序。
- **联机**：召唤者本机模拟飞龙（权威），别人看到的飞龙按低频状态同步（位置 / 朝向 / 动作 / 血量，约 10 次 / 秒，插值）；别的玩家打到飞龙 → 发给召唤者扣血（新 RPC）；飞龙打到别的玩家照常走 `_hit`。**新增 @rpc 要把 `net.gd` 的 `DISC_TAG` 和 `arena_net.gd` 的 `A_TAG` 各升一版**（两边只升一次，由最后合并的人统一改，见下）。
- 本机玩家自己的攻击也要能打到别人的飞龙（air_melee 的目标收集要包含登记表里的敌方 summon / pet）。

## 五、觉醒不作区分 + 觉醒大招索敌吞咬 —— 工作者 G
- **英雄觉醒中也能用传承**：觉醒期间按果键 → 直接进入**传承的觉醒状态**（化龙 = 直接驭龙，跳过普通化龙那一段；仍然先放一次传承登场演出，和驭龙的龙身展开衔接好），剩余觉醒时间继续算；先化龙再觉醒照旧也进驭龙。两种顺序最后的状态一致。
- **觉醒大招（驭龙中 R / 神龙降世）改成有命中判定的索敌吞咬**：
  1. 按下 → 龙头前方扇形（~±60°、40 米）里**随机锁定最近的一个敌方玩家**（「随机」= 距离相近的几个里随机挑一个；优先玩家）；
  2. 龙**快速冲刺游过去**（~0.5 秒，带残影 / 破空），**命中判定**：冲到目标身边时目标仍在判定半径内（~4 米）才算咬中；没咬中 = 扑空收尾（短暂硬直、R 进短冷却，不结束觉醒）；
  3. 咬中 → 把敌人**叼在嘴里**（目标进入被擒状态，位置跟着龙嘴，免控、不能动），龙带着他拔高、甩一下，然后**照之前的终结技**：咬着敌人**向下砸落**（落地大坑 + 环形炸 + 放射沟 + 漫画帧 + 题字「神龙降世」），伤害照原终结技（单体加成），砸完觉醒和传承一起结束；
  4. **周围没有敌方玩家、只有野怪 / 没有目标 → 跟之前一样**（从当前高度直接俯冲砸地）。
- **联机吞咬**：咬中的是远端玩家时，要让他那边进入「被龙叼住」状态（新 RPC：被谁叼、持续多久；他那边把自己的角色贴到攻击者远端模型的龙嘴上、禁止操作、免其他控制），砸地时照常走 `_hit` 结算；任一方掉线 / 攻击者被打断 / 超时 → 立刻放开。擂台对局里也要能用。同样**新增 @rpc → 升 DISC_TAG / A_TAG**。
- 野怪：可以照样叼起来砸（本机就能做），但用户只要求「没有玩家时跟之前一样」—— 野怪不叼，直接俯冲。

## 共同
- 文件分工：
  - **P** = `scripts/inherit/inherit_cine.gd`（新）、`fruit_layer.gd` 里变身那一刻调演出（小改）、`kit_dragon.gd` 的登场 / 龙魂 / 龙息能量那几段、`dragon_serpent.gd`（灵体外观 / 绕身轨道）、`touch_controls.gd` / `hud.gd`（能量条）、`def_dragon.gd`（cine_* 字段）。
  - **S** = `scripts/combat/`（新：战斗体接口 + 登记表）、`scripts/heroes/dragon_summon.gd`（新：自主飞龙）、`kit_dragon.gd` 的 R（召龙）那一段、`air_melee.gd` 目标收集接入登记表、`net.gd` / `arena_net.gd` / `remote_player.gd` 的飞龙同步与受击 RPC。
  - **G** = `scripts/heroes/dragon_rider.gd`、`kit_dragon.gd` 的觉醒 R（神龙降世）那一段、`fruit_layer.gd` / `air_melee.gd` 里「觉醒中能吃、直接进驭龙」的门（小改）、`net.gd` / `remote_player.gd` / `player.gd` 的「被龙叼住」RPC 与状态。
  - 多人改同一个文件：**现读现改、小块 Edit、每次改完 `check_load` 必须 bad=0（别留半截调用）**。
  - **RPC 版本号**：S 和 G 都加 @rpc；**谁都别改 `DISC_TAG` / `A_TAG`**，在本文件末尾「RPC 清单」里各写一行自己加了哪些 @rpc，由协调者最后统一升版本。
- 另一个会话刚改过 `fruit_layer.gd` / `inherit_store.gd`（本命传承）：以文件现状为准，只做最小改动。
- 自检（tsb_show，等主城预热完再跑）：新走查 `fcine`（登场演出：特写机位、右侧题字、UI 收起恢复、打断收尾）、`fen`（龙息能量：分三次喷完才进冷却、松手不进冷却、能量弧）、`fsum`（召龙：飞龙存活时长按等级、索敌顺序 假灵宠 → 木桩扮玩家 → 野怪、能被打掉血 / 打死提前结束）、`fawake2`（先英雄觉醒再用传承 → 直接驭龙）、`fgulp`（驭龙 R 锁最近敌方 → 冲过去 → 咬中 → 叼着 → 砸地；扑空分支；只有野怪分支 = 老俯冲）；
  双开真人：`python -I _tasks/pvp_rules/run_pair.py …` 验 飞龙打对面 / 对面打飞龙掉血、驭龙吞咬远端玩家（对面那边被叼住、砸地扣血、放开）。
  老走查（fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend,flock,fcnt,faw2,faw0,fintro,fbr,frider）照旧要过；两档渲染；`check_load` bad=0；回归 boot / moves / arena 0 报错（regress.txt 备份后原样拷回）；网页发布版探针至少一次（新着色器 / 新演出要进 `kit_dragon.warm()` 预热）。

## G 落地备注（§五，2026-11-30）
- **觉醒中用传承**：`fruit_layer.can_eat` 去掉「英雄觉醒中不能吃」，只在英雄自己的觉醒演出（AwakenCine）放着的那一秒多不让吃；`eat` 在 `on_fruit_begin` 前设 `kit.awake_join`、之后调 `kit.on_awake_join()`
  （`kit_inherit` 通用：觉醒槽清冷却 + `_layer_awaken`，不再转给英雄 kit）；`fruit.awake_joined` 自检用。化龙：`on_fruit_begin` 走 `_join_begin`（龙魂先建好藏着，不放巨龙缩龙魂那段；P 的 `intro_cine` 见到驭龙控制器已在就不演），
  驭龙控制器 `join = true`：WAIT 段 = 传承登场特写（`InheritCine.node_of`），22 米金龙从特写机位对面（`front_dir` 反方向）的地里冲起、盘到身后高处、龙吟（给特写设 `focus / focus_k`），
  这段觉醒时间不走；特写收完 → GROW 从龙现在的位置俯冲掠过人身接成驭龙（不再从人身上长出来）。两种顺序最后的状态一致（tsb `fawake2` 比对）。
- **驭龙 R 神龙降世吞咬**（`dragon_rider._gulp_*`，叼住 / 放开在 `kit_dragon.gulp_*`）：龙头朝向或镜头前方 ±60°、40 米内的敌方玩家（`kit_dragon.is_enemy_player`：真人木偶 / 走查木桩 meta `as_player` / S 的登记表 `kind_of == "player"` 且敌对，AI 道友除外）
  → 最近那个 + 远不到 4 米（或 25%）的几个里随机挑 → 0.5 秒冲过去（每秒最多转 3.2 弧度，侧闪 / 闪现躲得开；残影 + 破空 + 龙焰拖尾；冲刺无敌）→ 到了离龙嘴 ≤ 4 米才算咬中：
  叼住（本机目标：擂台陪练 `air_foe.dragon_hold`、木桩直接摆；真人：本机木偶 `remote_player.dragon_pin` + RPC 叫他那边 `air_melee.dragon_hold`）→ 0.9 秒拔高 9 米 + 甩两下（镜头平滑绕到侧面）→
  交给 kit 的老俯冲（`_sl` 多了 `gulp`，`_sl_tick` 每帧把他贴龙嘴）→ `_sl_land` 先放开（贴坑心）再单独吃终结 × 1.25（`GULP_K`，挡不了闪不开），范围那一下跳过他 → 觉醒和化龙一起收。
  扑空：月弧咬空、冲过头收住 0.55 秒、`cds_aw[3] = 4` 秒、觉醒照旧。没有敌方玩家 → 原来那条（从当前高度俯冲）一行没改。远端画面 FX_GULP = 126（驭龙号段）。
- **被叼的一方**（`air_melee.dragon_hold / dragon_release / dragon_held / dragon_held_by`）：GRABBED + `_dheld`：别的攻击打不进来，攻 / 御 / 闪 / 瞬身 / 技能 / 光遁（`player.toggle_flight`）都用不了、连点和罡气挣不开；
  位置在对面木偶刷新龙身的同一帧贴到 `remote_player.dragon_mouth()`；放开：op 2 / op 0、`_hit` 兜底、超时（4.5 秒）、木偶没了（掉线）、对面状态位 128 掉了 0.45 秒、状态被别的事改掉。
- 自检：tsb `fawake2`、`fgulp`（咬中 / 扑空 / 只有野怪 = 老俯冲）；`fend` 改成「觉醒中能吃」；双开 `python -I _tasks/pvp_rules/run_pair.py gulp --pvp-rules=gulp --pvp-hero-a=yujian --pvp-hero-b=yujian [--pvp-shots]`
  （b：只叼不放 → 超时放开、吞咬 → 砸地放开并掉血、叼住时 a 断开 → 放开；截图 `_shots/preview/pvp_gulp_b_*.jpg`）。

## RPC 清单（S / G 各写一行；协调者最后统一升 DISC_TAG / A_TAG）
- G：`net.gd` 新增 `@rpc("any_peer", "call_remote", "reliable") func _dhold(op: int, t: float)`（发送口 `send_dragon_hold(to_id, op, t)`；op 0 放开 / 1 叼住（t = 最长秒数）/ 2 放开并砸地（后面跟一个照常的 `_hit`）/ 3 被叼的一方回「叼不住」）。arena_net 继承 net.gd，擂台同一个。`_hit` 的参数没改（只在开头多一句：被这个人叼着就先放开）。
- S：`net.gd` 新增 `@rpc("any_peer", "call_remote", "unreliable_ordered") func _sum_state(st: Array)`（飞龙状态流，召唤者每 0.1 秒一包；发送口 `send_sum_state(st)`）和 `@rpc("any_peer", "call_remote", "reliable") func _sum_hit(sum_id: int, u: float, dir: Vector3, heavy: bool)`（别人打到飞龙木偶 → 召唤者扣血；发送口 `send_sum_hit(to_id, sum_id, u, dir, heavy)`）。`_hit` 签名没改：`send_hit` 的附加表 ext 多一个可选键 `sum`（飞龙编号，受击方 `_sum_src` 把来源认成龙的木偶）。arena_net 继承 net.gd，擂台同一套。

## P 落地备注（§一 / §二 / §三，2026-11-30）
- **传承登场演出**（`scripts/inherit/inherit_cine.gd`，通用、不写死任何一枚传承）：`fruit_layer.eat` 在 `on_fruit_begin`（和 G 的 `on_awake_join`）之后调 `InheritCine.play(player, id, {"kit": k})`。
  约 1.6 秒（化龙 1.7）：镜头从跟随机位**绕着人**转到人正前方偏右 22°、离身体中心 3.1 米、低机位往上看（脸和上半身入画，人在画面偏左、脸朝右边的题字），进 0.3 秒 → 停（慢慢推近 7%、再绕 5°、歪 2.5°）→ 出 0.4 秒绕回跟随机位；
  上下电影黑边滑进滑出；机位过「别进墙」检查（物理射线 + 关卡实心盒子 + 地面），右侧摆不下换左侧，都摆不下 `cam_ok = false` 只题字。
  题字：右侧一笔竖刷的浓墨（`shaders/inherit_cine_swash.gdshader`：圆头、略斜、收笔飞白、笔边一线品阶色 + 金粉）上逐字写出名录名（`shaders/inherit_cine_write.gdshader`：一个字一个 Label，笔锋遮罩从上往下写、字身上白下品阶色、墨线描边、写完一道亮光扫过 + 墨溅），
  旁边一方朱印「传承」先盖章；金粉往上飘；离场按低频噪声成片化开 + 整体淡掉（消融，不闪屏）。HUD / 触屏键 / 关卡界面 `AwakenCine.ui_hide` 收起、出镜那一下还回来；试剑台的择境门演出期间藏掉（计数）；人无敌到出镜。
  打断：陨落 / 离开空战 / 传承结束 / 觉醒演出开始 / 大罡剑阵 → 当帧收尾（镜头、界面、藏的东西都还回去）；架势被闪现打断 → 提前出镜、无敌收掉。只本机主角演；`--no-inh-cine` 关掉（cine_fx 照调，参数 null）。
- **化龙接入**：`def_dragon` 加 `cine_dur 1.7`、`cine_fx "intro_cine"`、`cine_cam {look_up 0.8, fov 55}`；`kit_dragon.on_fruit_begin` 不再自己开巨龙（G 的 join 分支不动），`intro_cine(cine)` → `_intro_begin(cine)`：
  有特写时巨龙按「特写镜头往人看的方向」摆（`_intro_base(..., front = true)`：轴在人身后 7.5 米、盘到离地 14 米、龙吟停在人身后 5 米 / 高 6.2 米冲着镜头），每帧给特写设 `focus = 龙头`、`focus_k`（视线最多挪 0.7 米），镜头不再自己拉远；
  没特写时照二期那套。远端 FX_INTRO 的 roll = 1 表示正面那套几何（老客户端当 0 画）。
- **龙回到灵体**：登场巨龙、龙魂、觉醒换色都是 `set_look(aw, GHOST = 0.42)`（驭龙的 22 米龙、神龙降世不动，仍实体）。
- **龙魂绕身盘旋**：`_soul_pos / _soul_fwd / _soul_drive` 换成绕身轨道 —— 半径 2.5 米、4 秒一圈、圆心比身体中心高 0.45 米、上下起伏 0.28 米；头沿切线（`drive`，身子沿轨迹跟着绕）；
  转到镜头和人之间那一侧抬高 1.5 米、淡到 0.35（`_soul_cs`）；龙头 / 身子中段压在准星（画面正中）附近淡到 0.6（`_soul_aim_k`）；喷火时照旧收到头顶后上方（头朝火流）。
- **龙息能量制**（`kit_dragon` 的能量池 `_pools`）：E 按槽一池（人形 / 驭龙共用：e0 / e0aw），驭龙长按龙息单独一池 `m1`（`dragon_rider._m1_breath` 传 `pool: "m1"`，`_breath_upkeep` 只有 empty 才 `M1BR_CD`，松手 0.15 秒）；
  松手 / 被打断 = 剩下的记回池、冷却清零；喷光（empty）才进冷却（技能表 8 / 7 秒），冷却转完下一口回满；能量没满时再按 E = 点火招 `dr_e2 / dr_ae2`（判定 0.08 秒，不再仰头吸气，姿势 `poses_dragon` 同名）；
  吸气里被打断（还没开喷）= 能量不花、起手时记的冷却退回去。伤害每跳 = 上限 × 0.2 / 一整条秒数，判定节拍跨口接着数 → 分几口喷总量 = 一整条（实测 0.91 + 0.94 + 1.16 秒 = 15 跳 = 2.37，和一口喷完一样）。
  化龙开始 / 结束、觉醒开始（焚天 / m1 池）回满。界面：触屏 E 键外圈画剩余能量（喷火中照旧是摇杆 + 火量）、冷却扫圈照画；桌面 E 格底下一条能量 + 「火 N.Ns」+ 用掉的能量盖色。
- 自检：tsb `fcine`（① 化龙特写 / 题字 / 界面 / 镜头 ② 化龙中途结束 ③ 通用接口「天羽剑诀」④ 架势被打断）、`fen`（三口喷完才进冷却、点火招、冷却转完回满、吸气被打断退冷却）；`fintro` / `fbr` 的断言按三期改（龙魂灵体 + 绕身、镜头归特写；松手不进冷却）。
- 新上屏的字（要进补字）：「传承」「化龙」（题字，大号毛笔字；通用接口以后会写名录里任一传承名 —— 补字时把 48 个名录名都裁进毛笔子集）。

## P 接口（工作者 P 定，2026-11-30；G / S / 以后的传承照这个用）
```
const InheritCine := preload("res://scripts/inherit/inherit_cine.gd")      # 不写 class_name
static func play(player: Node, id: String, opts := {}) -> Node
    # 开演：本机主角（group "player"、有 cam / air）才演，返回演出节点（挂在 player 下，名 "InheritCine"）；别的角色 / --no-inh-cine 返回 null。
    # 已经在演就先收掉旧的再开。def 的 cine_fx 当场调一次：kit.call(def.cine_fx, 节点或 null)
    # opts（都可省）：kit（cine_fx 在它身上，缺省 player.kit）· def（缺省 inherit_defs.get_def(id)）· title / sub / col / dur / pose（覆盖 def 的 cine_*）·
    #   cam: {dist, yaw, up, look_up, fov, shift, drift, push, roll}（只覆盖给了的）· fx: bool = true · fx_fn: String（换回调名）· on: bool = true（false = 只调回调）·
    #   need_fruit: bool（缺省 = 开演时 player.fruit.active：传承中途结束就收）
static func node_of(player: Node) -> Node      # 正在演的那个（没有 / 已经收尾 = null）
static func is_playing(player: Node) -> bool
static func abort(player: Node) -> void        # 立刻收尾（镜头 / 界面 / 藏的东西当帧还回去），发 finished("abort")
static func warm(holder: Node, titles: Array = []) -> void      # 预热：两个画布着色器 + 加色混合 + 这些题字的大号毛笔字形（kit_dragon.warm 已调）
signal finished(reason: String)                # done / cut / dead / left_air / ended（传承结束）/ taken（觉醒演出 / 大罡剑阵接管）/ abort
# 节点上可读：cam_ok（特写机位摆得下）、face_dir（人朝向，水平）、front_dir（人 → 特写镜头，水平）、t（演到几秒，真实时间）、phase（0 进 · 1 停 · 2 出 · 3 收了）、dur
# 节点上可写（传承特效每帧设）：focus: Vector3（视线往这儿偏；INF = 不偏）、focus_k: float（0 … 1，最多挪 FOCUS_MAX = 0.7 米）
# def 可选字段：cine_title（缺省名录名）· cine_sub（缺省「传承」）· cine_col（缺省品阶色）· cine_dur（缺省 1.6，1.1 … 3.0）·
#   cine_pose（def.moves 里的招：kit_move 起；缺省 = kit 自己起的招，什么都没起就摆通用的握拳挺胸）· cine_fx（kit 方法名 func(cine: Node)）· cine_cam（同 opts.cam）
```
- 化龙的回调：`kit_dragon.intro_cine(cine)`（驭龙控制器已经在 = G 的 join，直接返回）。
- 龙息能量（`kit_dragon`，A/B 接口不变，`breath_begin` 的 opts 多一个 `pool: String`；slot >= 0 自动按槽记池）：
  `skill_energy(i) -> float`（-1 = 不是能量制；喷光在冷却 = 0、冷却转完 = 1）· `breath_energy(pool) -> float` · `breath_refill()`（全部回满）· `skill_info(0)` 多 `energy`（没在喷但能量没满时也给 `fuel / fuel_s`）·
  `breath_fuel()` 改成「剩余 / 一整条」· `stat_br` 多 `left`（停火后池里剩几秒）/ `cd`（这一口喷光进了冷却）/ `full` / `pool`。

## 2026-12-03 双开 PvP 实测后的修改（详情 / 前后数字：`_tasks/inherit/hualong/pvp_report.md` 的「2026-12-03 修复」）
- 龙息：吸附对悬空的人瞄身子（`AIR_AIM_H` 2.2 米）；对真人一口火只有第一跳硬直、之后 chip（`_br_line_hit`）。
- 驭龙龙卷：圆心从龙身 35% 处改到龙嘴前 3 米（`dragon_rider.VORTEX_FWD`）。
- 神龙降世吞咬：水平落点按下即定（不再追，高度跟着他）、离龙嘴或落点 4 米内算咬中；叼住按真实时间封顶（`GULP_SLAM_AT` 2.4 秒还没砸就马上砸，`GULP_HOLD_MAX` 4.5 → 3.0）。
- 龙爪 / 串联：只改说明 —— 龙爪突进追身、闪现躲不开、只有护体挡；串联是「先龙息烧住再爪收尾」（Z / Q 都把人打飞二三十米，不接后续）。
