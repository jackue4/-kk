# boss_kit：巨型 Boss 战通用套件（2026-12-09）

负责人 12-09：「未来我可能还会开发其它的 boss 战斗，你现在做的这套 boss 机制，是否有些通用的模块做成接口，方便后续开发」。
涩谷「晶渊巨像」（`scripts/city_boss/`）是第一个用户，通用部分抽到了 `scripts/boss_kit/` + `shaders/boss_kit/`。
做新 Boss = 写两个子类（Boss 本体 + 导演）+ 一行接入 + 一个自检，特效 / HUD / 挨打 / 拆场景 / 镜头 / 倒下再起全是现成的。

## 一、文件和分工

| 文件 | 是什么 | 子类要做的 |
|---|---|---|
| `scripts/boss_kit/bk_boss.gd` | Boss 本体基类：模型放大 + 手动推动画、状态机、出招时间线、想下一招、挨打 / 转阶段 / 破绽 / 击败、贴地、拆场景、推开主角 | `extends` 它；`_init()` 填配置、`_build()` 挂骨骼点和部位、写 `_a_<招名>()` 和 `_weights()` |
| `scripts/boss_kit/bk_director.gd` | 导演基类：什么时候开打、登场演出、镜头远景锁定、天色、打主角的路由、倒下再起、脱战、胜利、循环世界 | `extends` 它；`_init()` 填 `boss_script` 等配置；按需覆盖 `_pick_spot / _intro_begin / _intro_tick / _on_won` |
| `scripts/boss_kit/bk_fx.gd` | 特效库（静态函数，调色板换颜色） | 直接调；`fx_palette` 换一套颜色 |
| `scripts/boss_kit/bk_event.gd` | 随机降临活动：掷骰、倒计时播报、降临窗口、冷却、联机同步（12-15 从涩谷抽出来） | 子类 `_init()` 填名字 / 地点 / 开关，导演里建它、覆盖 `_event_allows()` `_can_start()`，要复原场地就写 `event_clear()`（照 `tt_boss/tb_event.gd`） |
| `scripts/boss_kit/bk_restore.gd` | 打完把场景放回去的演出：撤离那套消融退到脚边 → 虚空里换场景 → 拼回来（12-15 从金门大桥抽出来；涩谷 / 东京 / 金门都用） | 导演 `_on_won()` 里一句 `Restore.after_fight(self, {...})`（见第二节第 5 步） |
| `scripts/boss_kit/bk_hud.gd` | 顶部血条 + 名签 + 阶段签 + 弱点记号 + 大招倒计时 + 色带大字 | 不用碰；字从 Boss 的 `hud_text()` 来 |
| `scripts/boss_kit/bk_part.gd` | 可打部位（进 combat_foes 组，主角所有攻击都认得） | 不用碰；`add_part()` 建 |
| `scripts/boss_kit/bk_wreck.gd` | 拆场景适配（排队限时，不卡帧） | 不用碰；关卡要有三个方法（见第四节） |
| `shaders/boss_kit/*.gdshader` | 圆柱波 / 贴地环 / 预警筒 / 刀幕 / 光柱 / 晶体 + 描边 / 预警圈 / 地缝 / 火瓣 / 裂隙 | — |

都不写 `class_name`：`extends "res://scripts/boss_kit/bk_boss.gd"`、`const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")`。

## 二、做一个新 Boss（照涩谷抄）

1. **本体** `scripts/<你的目录>/xx_boss.gd`：
   ```gdscript
   extends "res://scripts/boss_kit/bk_boss.gd"

   func _init() -> void:
       boss_name = "某某"
       boss_title = "副标题"
       eng_tag = "BOSS // XXX"
       model_id = "资源库模型名"          # creature_model.gd 的 Models.place 认的名字
       height = 30.0
       hp_base = 30000.0                  # 元婴的血量，× CS.boss_k 换到各境界
       phase_at = [0.65, 0.30]            # 血线锁血 → 转阶段（几道线 = 几个阶段 + 1）
       phase_names = ["一阶", "二阶", "三阶"]
       anim = {"idle": "编号", "walk": "编号", "hurt": "编号", "down": "编号", "roar": "编号"}
       feet = ["左脚骨", "右脚骨"]         # 贴地 + 踩步
       pip_parts = ["weak_l", "weak_r"]   # HUD 上画成菱形记号的弱点
       fx_palette = {"body": Color(...), "deep": Color(...)}   # 换特效颜色（键见 bk_fx.PAL_DEFAULT）

   func _build() -> void:
       _off("body", "骨骼名", Vector3(...))    # 挂点（骨架空间、模型单位）
       _off("core", ...)
       _off("hand_l", ...)
       add_part("body", 0.95, 0.8)            # 半径 × s、伤害倍率
       add_part("weak_l", 0.3, 1.2, 0.05, "弱点")   # own_k > 0：有自己的血，打空了碎 → _on_part_broken

   func moves() -> Array[String]:
       return ["smash", "beam"]

   func _weights(d: float, alt: float) -> Dictionary:   # 这一阶段、主角 d 米外 / 高 alt 米时各招权重
       return {"smash": 2.0 if d < 40.0 else 0.0, "beam": 1.5}

   func _a_smash() -> void:
       _begin("smash", 7.0)                   # 招名、冷却
       _play("动画编号", _spd())
       _live(BkFx.tele(落点, r, 1.2))          # 预警（被打断会收掉）
       _at(1.2, func() -> void:
           _hit("smash%d" % _n, {"dmg": 26.0, "heavy": true, "kb": 30.0, "launch": "up"}, 落点)
           _shock(落点, r * 0.6, 40.0, "smash%dw" % _n)    # 一圈圆柱冲击波（判定 + 拆楼脚都包了）
           _impact_fx(落点, r, 1.0, "DOOM!"))
       _end_at(2.6)
   ```
2. **导演** `xx_director.gd`：
   ```gdscript
   extends "res://scripts/boss_kit/bk_director.gd"
   const XxBoss := preload("res://scripts/<目录>/xx_boss.gd")

   func _init() -> void:
       boss_script = XxBoss
       center = Vector3(...)              # 战场中心
       sky_boss = {...}                   # 可选：天空着色器参数 → 打的时候压到的颜色
       selftest_flag = "--xx-test"
       selftest_path = "res://scripts/<目录>/xx_selftest.gd"
   ```
3. **接入**：关卡建好后 `level.add_child(load(导演).new())`（涩谷在 `main._enter_level` 的 `if is_city:` 里），
   主角倒下时 `main._on_player_dead` 先问导演 `player_died()`（涩谷已经接了，按节点名 "CityBoss" 找；第二个 Boss 照这个加一行）。
4. **自检**：抄 `scripts/city_boss/cb_selftest.gd`（登场 → 逐招 → 转阶段 → 大招 → 破绽 → 碎弱点 → 击败 → 胜利 + 长帧记录 + 拆场景统计），
   `boss.call("attack", 招名)` 逐招点；`moves()` 列全招式。
5. **打完场景复原**（能拆场景的关都要接）：
   ```gdscript
   const Restore := preload("res://scripts/boss_kit/bk_restore.gd")

   func _on_won() -> void:
       var mine := participated()             # 倒下那一刻就记：复原完 Boss 已经收掉了
       var at: Vector3 = boss.global_position
       Restore.after_fight(self, {"center": center, "near": 260.0,
           "apply": func() -> void: level.call("dk_reset"),     # 一帧做完、没坏过 = 空操作
           "after": func() -> void: _drop_loot(mine, at)})      # 遗藏一定放这里，先爆会被长回来的楼埋住
   ```
   `_on_retreat()` 里直接调一次同一个 `apply`。`dk_reset()` 照 `city_level.gd`（楼 + 街景）或 `tt_level.gd` 写。

## 三、基类给子类用的工具

| 用途 | 调法 |
|---|---|
| 时间线 | `_at(秒, 回调)`、`_begin(招, 冷却)`、`_end_at(秒)`、`_cancel()`、`_live(预警节点)`；`_spd()` 当前阶段动画速度；`_n` 本招编号（做 tag） |
| 动画 | `_play(编号, 速度, 混合, 从第几秒)`、`_loop_play(编号, 速度)`、`_hold(编号, 秒)`（定格）、`_play_back(编号)`（倒放） |
| 位置 | `pt(挂点)`、`_fwd()`、`_face_player(snap)`、`_gy(x, z)` 地面高、`_flat(v)`、`_hd(a, b)` 水平距离；`_yaw_goal / _turn` 转身；`_hover_goal / _hover_rate` 离地（跳） |
| 打主角 | `_hit(tag, info, 来源点)`：同 tag 只中一次。info：`dmg / heavy / kb / launch("up" "fwd") / dir / brk`（红招，格挡挡不住）`/ jump`（跳起来就躲开） |
| 现成的招式零件 | `_shock(圆心, r0, 速度, tag, 判定高, 伤害, 时长)` 贴地圆柱冲击波；`_impact_fx(点, r, 力度, 拟声字)` 砸地全套；`_blast(点, r, 力度, 方向, 安静)` 拆一下；`_cam(点, 力度)` 按远近震；`_warn(点)` 预警声 |
| 钩子 | `_tick_attack(dt)` 出招中每帧；`_on_shift(阶段)`；`_on_part_broken(部位)`；`_ult_begin / _tick_ult / _ult_end`（state = ULT，ult_left 给 HUD 倒计时）；`_on_fall(点)` 倒地砸地；`_on_shatter(点)` 击败最后一下；`_on_step(脚)` 踩步；`_dmg_k()` 本体受伤倍率；`hud_info()` / `hud_text(事件)` |
| 状态 | `state`（`S.IDLE / ATTACK / DOWN / ULT ...`）、`phase`、`hp / max_hp`、`parts`、`stat`（自检计数）、`wreck` |

部位：`add_part(名, 半径k, 倍率, own_k, 显示名)`；`set_meta("detached", true)` 的部位（召唤物）打它只扣它自己的血。核心 `core` 在 DOWN 时自动 ×1.6。

## 四、特效库 BkFx（`bk_fx.gd`）

全是静态函数，返回的节点可以提前删（`_live` 登记后被打断自动收）。颜色走调色板 `BkFx.setup(父, {...})`（Boss 的 `fx_palette`），手机档 `lite` 自动少画。

| 函数 | 画什么 |
|---|---|
| `wave(圆心, r0, 速度, 判定高, 时长, {air, vis, flare, ground, kick})` | **圆柱冲击波**：下面实心判定带（硬色阶 + 锯齿上沿 + 流线）+ 上面往上蹿的速度线撑体积 + 两侧白边 + 内壁压暗 + 贴地一圈 + 墙脚踢碎晶。`air: true` = 空中环（圆心 y = 中线，速度线上下两边）；节点 meta "r" = 当前半径 |
| `warn_cyl(圆心, r, y0, y1, 时长)` | 立体预警筒（墙脚实心带 + 从脚下往上长的细竖速度线，长满 = 打下来 + 过半亮起的顶边 = 安全高度） |
| `sweep(圆心, r, y0, y1, 起始方向, 时长, 转向)` | 回旋刀幕（一圈帘子上刀头拖着月牙尾巴转一整圈） |
| `tele(点, r, 时长, {kind, col, sx, sz, yaw, hold})` | 地面预警圈（kind 0 填满预警 / 1 越压越密的影子 / 2 只画圈） |
| `beam(落点, r, 高)` | 天降光柱（五档芯 + 外圈往下流的速度线 + 落地小波 + 火瓣 + 焦痕） |
| `crack(起点, 方向, 长, 宽, 时长)` | 贴地裂缝（meta heat / reach 控制裂开程度） |
| `spike(点, 高, 粗, 停留, 方向, 歪)` | 地里顶出的晶刺（白热顶出 → 停 → 一块块镂空） |
| `shards(点, 大小, 块数, 向上)` | 迸出的碎晶（1 秒消失） |
| `petals(点, 大小, 片数)` / `scorch(点, r)` / `boom(点, r)` | 火瓣团 / 焦痕 / 空间波动 + 星芒 |
| `rift(点, 尺寸)` / `bolt_node()` | 天上裂隙 / 追踪晶矢 |
| `crystal_mat(glow, 描边宽)` + `crystal_set(m, "cut", v)` | 晶体材质（三档 + 尖端白光 + 墨描边） |
| `run(时长, tick)` / `mat / mat4 / mesh_node / tube / crystal / plane` | 自己搭新特效的底层零件（按战斗时间走，顿帧一起停） |
| `prewarm(点)` | 每种着色器先画一下（登场时盖在砸地那一下里），第一次放招不卡编译 |

## 五、对关卡的要求（接口）

- 导演读关卡的属性：`player`、`cam`、`font`、`mobile`、`env`（可无，天色用）、`cel`（可无，三渲二明暗字典）；方法：`ground(x, z)`、`spawn_point()`。
- 拆场景（`bk_wreck.gd`）要三个方法：`dx_city_blast(pos, r, power, dir, {"quiet"}) -> bool`、`floor_at(x, z)`、`ground(x, z)`。没有就不拆（Boss 照打）。
- 循环世界：关卡有 `wrapped(offset)` 信号就自动接上。
- 战斗音乐：导演设关卡 meta `boss_hot`，`audio_director.gd` 认。

## 六、规矩（踩过的）

- 带类型的 for 循环变量遍历装着节点的数组，节点已释放就报错：装特效 / 召唤物节点的数组用不带类型的循环变量 + `is_instance_valid`（`docs/09` §9）。
- Boss 的时钟是战斗时间（`Combat.cdt`），截图存盘那一帧 `Combat.hold` 会停住，所以自检按「等到状态」而不是「等固定秒数」（`docs/09` §10）。
- 大半径一炸开销按半径三次方涨：`bk_wreck` 自动拆成 8 小炸排队；Boss 招式自己别再一帧连炸十几下。
- 特效走动漫硬边风（`docs/05` 5.1）：alpha 只有 0/1、墨线、硬色阶；平躺的薄片从高处看只剩一个扁椭圆 —— 要「读得出体积」就立起来、给侧面白边 / 内壁暗面（`bk_cyl.gdshader` 的做法）。
- 同一时间只有一场 Boss 战（`BkFx.root` / 调色板是静态的）。
- 镜头：导演开打时设 `cam.lock_pitch_free = true`（停手后只自动转左右，俯仰归玩家；Boss 整个出画才推回框边，按 `Focus.frame_span()` = 小腿到头顶），收尾关掉。别回到「俯仰也拉向 Boss」——巨像战里就是「镜头老往下拉」。
- 贴地：`feet` 填脚骨名就行，基类开场按蒙皮量真脚底（`_calib_feet`，打印 `[boss] … 脚底标定`）。别信 `Models.place` 的包围盒底（缓存姿势烘的，晶石巨像差 6 米）；新 Boss 先跑一遍 `ground` 式的自检（量蒙皮网格真实最低点，见 `cb_selftest.gd` 的 `_mesh_low`），别拿脚骨估算验它自己。

## 七、联机（`bk_net.gd`，12-10）

导演 `_ready` 自己建一个 `BossNet`（`bk_net.gd`）挂在下面；net 不在线 / 房里只有自己时它什么都不做，单机流程一行不变。新 Boss 不用做什么，前提是**招式里瞄准用 `tgt_pos()` / `tgt_center()` / `tgt_vel()`，判命中用 `player`**（瞄准跟着权威挑的目标走，命中只判本机主角）。

- **权威**：房里在场（名单上没有 `away`）的人里 peer id 最小的。人进出房间各自重算，结果一样。权威走了（回主城 = `away`）下一个接手：他那只镜像 `puppet = false`，接着想招；权威换回来时让位的人发 `bkho` 交接（血 / 阶段），新权威这边没在打就照着接上；镜像 3 秒没收到状态包会补发交接（新权威刚进图没收到的兜底）。
- **权威这边**：Boss 自己想招；每 0.5 秒挑目标（flee_r 内最近的活人，新目标近 25% 才换）；出招 / 碎部位 / 转阶段 / 收大招 / 倒下发 `bke`，每秒 8 次发状态 `bks`；收别人的 `bkh` 走 `boss.net_damage()`（部位血、阶段地板、转阶段 / 倒下和本机挨打同一套）。
- **镜像这边**：`bk_boss.puppet = true`：不想招（`_tick_mirror` 只转身 / 走 / 停）、位置跟 `net_pos` 平滑、出招照 `net_apply("a")` 放（招式时间线、特效、拆楼、判命中照本地跑）；挨打照样出数字和受击裂纹，血本地先扣（不会扣到阶段地板以下、部位不会本地碎），伤害发给权威，以权威的状态包为准（权威的血更高持续 0.6 秒才跟上，免得来回跳）。
- **导演**：只有权威自己开打（`_can_start` 也算别人的木偶在不在路口边、镜像每秒报一次 `bkw`）；镜像收 `bkst` 在同一点开打，中途加入（收到状态包时自己没在打）直接建好、跳过登场；开打时离得远（> wake_r + 60）的人不抢镜头、不出血条，走近 wake_r 内才接上；联机时跑远 / 倒下只是自己脱离（`engaged = false`：镜头、血条、天色收起），Boss 还在跟别人打；权威这边 flee_r 内一个活人都没有了超过 6 秒才真退场，发 `bkr` 让大家一起退。
- **打赢**：每个人的导演各自 `_on_won`（奖励各算各的，子类自己决定给不给没参与的人；涩谷看 `participated()`）。
- **循环世界**：收到的位置一律 `near()` 成离本机参照点最近的像（每个人过接缝的平移不一样）。
- **消息**走 `net.send_ext(tag, data, reliable, to_id)` / 信号 `ext_msg(from, tag, data)`：bk 开头的归 bk_net，其它 tag 别的系统也能用（自检的 `cbt_*`）。
- **活动 / 时间线**：子类的活动想同步就连 `bn.event_in`、权威时调 `bn.send_event(data)`（涩谷 `cb_event.gd` 的做法：换段时可靠发，外加每秒一次心跳）。
- **自检**：照 `scripts/city_boss/cb_lan_test.gd` 双开（`cb_boot.gd` 的 `--cb-lan=host|join` 建房 / 入房）。
