# 化龙二期：变身演出 / 可操控龙息 / 觉醒驭龙（2026-11-27）

用户原话：「优化一下化龙技能，我希望使用化龙传承的时候，有一个动画演出，能看到一个巨大化的龙的形象在玩家背后出现，然后恢复原样跟随在玩家旁边，然后喷火的技能优化一下，使用喷火技能时，我希望可以让玩家自己操控喷火的时机，通过技能遥感左右控制喷火的朝向，觉醒后，此时镜头拉远，我希望直接操控龙的模型，龙的样式大一点，气派一点，然后龙有自己的攻击方式，释放技能保留之前的样子，玩家可以自己操控飞龙玩，释放技能」

背景：一期设计 `_tasks/fruit/DESIGN.md`，记忆 `fruit-dragon.md`、`inherit-system.md`、`tsb-pvp-rework.md`、`no-skill-camera-cuts.md`、`no-flashing-screen-filters.md`、`card-dissolve-not-crack.md`、`mobile-fullscreen-shader-cost.md`、`web-renderer-color-space.md`。

## A. 化龙变身演出 + 龙魂跟随（工作者 A）
- 吃传承那一下（`kit_dragon.on_fruit_begin`）：约 1.6 秒的演出。玩家摆化龙架势（dr_eat），**身后**一条**巨大的实体神龙**（ShenLong，约 26~32 米）从地面 / 身后盘旋冲起、高过玩家，昂首龙吟（DragonFx.roar + 龙色波动 + 场景震），然后**缩小**、俯冲到玩家身侧，变回正常大小的龙魂（约 3.5~4 米），之后一直**跟在玩家旁边**（肩侧 / 身侧偏后，别横在镜头和人之间；靠近镜头时淡一点）。
- 镜头：这是变身演出（不是普通技能出手），允许一次**平滑**的拉远 + 微微上仰把巨龙框进来（cine_k 混合，≤ 0.7，进 0.35 秒、出 0.5 秒），**不切镜头、不慢动作、不全屏闪**；演出期间无敌（_iframe）、可被打断的规则照旧（死亡 / 离开空战 → 演出收掉、龙魂直接到位）。
- 联机：别人看到巨龙出现再缩小（remote_fx 新号段，100~129 里找空位）。
- 龙魂样子：跟随时用实体小龙（不是半透明灵体），配色跟觉醒走；性能照旧便宜。

## B. 龙息改成玩家操控（工作者 A）
- **按住出火、松手停火**：按下 E → 吸气（约 0.25 秒，霸体）→ 持续喷火，**松手立刻停**；单次最长：平时 3.0 秒 / 焚天 4.0 秒（「火量」，按钮外圈显示剩余）；冷却从停火那一刻起算。
- **朝向**：
  - 触屏：E 键按住后变成**技能摇杆**（像 MOBA 技能轮盘）：手指左右拖 → 喷火朝向左右偏转（相对出手时的朝向，最多 ±75°，平滑跟随，转速上限约 120°/秒），按钮周围画摇杆圈 + 方向指示；松手停火。
  - PC：按住 E 时，鼠标 / 镜头左右转就是喷火朝向（同样有转速上限）；另外 A / D 也能微调。
- 伤害：每 0.2 秒按当前火流判一次，单次喷火的总伤害上限 = 原来的 1.5（焚天 2.4 × 觉醒）按时长摊；火流沿途烧地的效果、远端看到的方向都跟着转。
- 自动锁定不再强行拉方向（玩家自己控制），但有一点点吸附（目标在火流 ±8° 内时轻微对准）。

## C. 觉醒 = 驭龙（工作者 B）
- 化龙中觉醒（有任一觉醒技能或没有都行）→ 开场龙吟后**玩家变成一条大神龙**（约 20~24 米、实体、觉醒金赤配色、身周金色龙气，气派），**玩家直接操控这条龙飞**，持续到觉醒结束；结束时龙收缩回人形（反向的变身演出，约 0.8 秒）。神龙降世（R 终结）照旧结束觉醒和化龙。
- **镜头拉远**：跟龙走的第三人称远景（离龙头约 16~20 米、略高），转向平滑；不切镜头。
- **操控**：移动摇杆 / WASD = 龙朝镜头相对方向游动（带俯仰：镜头往上看就往上飞），龙身沿轨迹蛇形跟随；跳 / 空格 = 上升，冲刺 = 加速游（约 2 倍）；不会钻地（贴地时抬起）、不撞墙卡死（沿墙滑）。玩家的受击点 = 龙头附近（龙身大，但只算头部一个球，免得被乱打），驭龙期间受到的伤害减半、不会被击飞 / 擒拿 / 对拳。
- **龙自己的攻击（攻键 / 左键）**：三段连击——①龙首前扑咬（短突进）②回身甩尾横扫（身后一片）③张口吐一颗龙焰火球（远程、落地爆炸）；连按接得上，长按 = 持续龙息（同 B 的操控规则，朝向跟镜头 / 摇杆）。
- **技能（E / Z / Q / R）保留之前的样子**，只是从龙身上放：已觉醒的槽放觉醒版、没觉醒的放普通版；龙息从龙嘴出（可操控）、爪击在龙头前、龙卷绕着龙当前位置盘、召龙改成「龙魂分身」从龙身侧窜出冲锋、神龙降世从当前高度直接俯冲。
- 联机：远端看到的就是这条龙（状态位 128 已有：跟着玩家位置画神龙，**补上朝向 / 俯仰**，用 `_vel`）；一次性攻击画面走 remote_fx。
- PvP：驭龙期间伤害倍率照现在的觉醒（×1.3），不额外加；擂台里可用。

## 共同
- 文件分工：A = `kit_dragon.gd` 里变身 / 龙魂 / 龙息那几段 + `touch_controls.gd`（技能摇杆）+ `hud.gd`（火量）+ 输入（player / main 的按住 / 松开）；
  B = 新文件 `scripts/heroes/dragon_rider.gd`（驭龙控制器 + 镜头 + 龙的攻击）+ `air_melee.gd` 觉醒分支 + `kit_dragon.gd` 里 on_awaken / on_awake_end / 觉醒技能路由那几段 + `remote_player.gd` 朝向。两人改同一个文件时**现读现改、小块 Edit**。
- 别的会话正在改 `scripts/fruit_layer.gd`、`scripts/inherit/inherit_store.gd`（本命传承：吃一次绑定）——要动这两个文件只做最小改动并先读最新版。
- 自检：`--tsb-show=yujian --tsb-only=fruit,fe,...`（加新的走查：`fintro` 变身演出连拍、`fbr` 按住喷火 + 左右转向、`frider` 驭龙飞一圈 + 三段攻击 + 四技能 + 结束收回），两档渲染（桌面 + `--rendering-method gl_compatibility --touch`），三张图验场景破坏；`check_load` bad=0；回归 boot / moves / arena 0 报错。

## A/B 接口（工作者 A 定，2026-11-27 晚；都在 `kit_dragon.gd`，B 直接调）
可操控龙息的内核和「人形 E 龙息」分开：人形 E = 招式 dr_e / dr_ae（吸气 0.25 秒）→ 判定点调 `breath_begin(...)`；驭龙的龙息 / 焚天直接调内核。
```
func breath_begin(origin_fn: Callable, base_dir: Vector3, aw: bool, fuel := -1.0, opts := {}) -> bool
    # origin_fn() -> Vector3：火从哪出（每帧取；人形 = _mouth，驭龙 = 龙嘴，比如 serpent.head_xf().origin）
    # base_dir：出手朝向（水平部分 = 触屏摇杆 ±75° 的基准；俯仰作初值）；aw = 焚天（金赤 / 28 米 / 火球 / 上限 2.4）
    # fuel：最长喷多久（< 0 = 缺省 3.0 / 焚天 4.0）。已经在喷 → 先收掉旧的再开
    # opts（都可省）：
    #   "want_fn": Callable() -> Vector3  每帧想朝哪喷（给了就不读触屏摇杆 / 镜头 / A D；转速上限、±8° 吸附照旧）
    #   "slot": int = -1                  技能槽：>= 0 时冷却从停火那一刻起算（喷的期间 cds / cds_aw[slot] 一直顶满）
    #   "slot_aw": bool = aw              记在 cds_aw（true）还是 cds（false）
    #   "move_ids": Array = []            只在这几招里喷（离开 ATTACK / 换了招 = 打断）；空 = 不查（驭龙自己管打断）
    #   "face": bool = false              人跟着火流转身（air.face_yaw）
    #   "cam": bool = false               喷火时的肩侧机位（人形用；驭龙别开，镜头是 B 的）
    #   "ad": bool = true                 PC 上 A / D 微调朝向（驭龙时 A / D 要拿来游动就给 false）
    #   "held": bool = true               开始时按键还按着；false = 只喷最短那一下（BR_MIN 0.3 秒）
    #   "reach" / "width"                 覆盖射程 / 粗细（缺省 18 / 1.6，焚天 28 / 2.2）
    #   "dmg_k": float = 1.0              伤害倍率（总伤害上限 = 1.5 / 2.4 单位 × dmg_k，按火量时长摊到每 0.2 秒一跳）
    #   "steer_max" / "rate"              朝向最多偏多少（弧度，缺省 75°）/ 转速上限（弧度每秒，缺省 120°）
func breath_steer(x: float) -> void     # 触屏摇杆横向 -1 … 1（相对 base_dir 的 ±steer_max）；touch_controls 拖 E 键时调（驭龙时也一样调到这里）
func breath_release() -> void           # 松手：已经喷够 BR_MIN 就立刻停，不够就喷满 BR_MIN 再停
func breath_end(reason := "stop") -> void   # 立刻停（冷却从这一刻起）
func breath_on() -> bool
func breath_fuel() -> float             # 剩余火量 0 … 1（hud / 触屏外圈）
func breath_dir() -> Vector3            # 现在的火流方向（世界）
signal breath_stopped(reason: String)   # 停了：release / empty（火量用完）/ cut（打断）/ stop / end（化龙结束）
var soul_hidden := false                # B：驭龙期间设 true，身边的小龙魂淡出（设回 false 淡回来、直接到位）
```
联机：开喷发 FX_BREATH（102，dir = 起始方向，roll = 射程 + 1000×焚天），之后每 0.2 秒发 FX_BR_STEER（111，pos = 火口、dir = 现在的方向），停火发 FX_BR_STOP（112）；
远端按火口最近的那道（3 米内）更新 / 收掉。变身演出 FX_INTRO（113，pos = 人，dir = 朝向）。

## B 侧（工作者 B 定，2026-11-27 晚）：驭龙占用 / 钩子
- remote_fx 号段 **120 ~ 127 归驭龙**（kit_dragon.remote_fx 开头把 120~127 转给 `dragon_rider.gd` 的 static remote_fx）；A 请用 111 ~ 119。
- 状态位：驭龙中 `128 | (1 << 15)`，缩回人形中 `128 | (1 << 16)`（air_melee.pvp_flags 拼 rider.net_bits()）；remote_player 按它画 22 米神龙 / 缩回。
- kit_dragon 里 B 的小块：`_cast` 开头 `_riding()` → rider.cast；`_layer_awaken` 一律 `_primer_make()` + `_ride_start()`；`_layer_awake_end` 开头 rider.finish；
  `on_fruit_end` 开头 `_ride_drop()`；`_vortex(at)` 可给圆心；`_sl_tick` 俯冲时长读 `_sl["dive"]`（驭龙里放神龙降世按高度给）；文件尾部「觉醒驭龙」三个小函数。
- 驭龙用 A 的龙息内核：`breath_begin(rider._mouth, 准星方向, aw, fuel, {want_fn, slot, ad:false, steer_max: PI, hold_action})`；E 的松手走 A 的 release(0)。
  驭龙期间 `soul_hidden = true`（rider 每帧另外把 `_soul.visible` 置 false 兜底）。

## A 落地备注（工作者 A，2026-11-27 晚）
- 变身演出：`kit_dragon.gd` 的 `_intro_*`（巨龙 32 米 → 盘 1.5 圈上到 19 米 → 回头探到人前上方 8.5 米冲镜头龙吟 → 0.46 秒缩成 4.2 米俯冲到镜头左侧接成龙魂）；
  dr_eat 架势 / 无敌 1.2 秒（`def_dragon` 的 dr_eat end），架势里技能键进缓冲；架势被闪现打断 → 剩下两倍速收、无敌同时收掉。远端 FX_INTRO 只画。
- 龙魂：实体小龙（ghost 0），镜头左侧 1.9 米、略偏后、肩高；`dragon_serpent.drive_facing(head, fwd, up, neck, relax)`（新）让头朝人面对的方向、身子停下时慢慢摆回头后面；喷火时按火流反方向收到头顶后上方。
- 龙息：人形 E 走 `_breath` → `breath_begin`（slot 0、move_ids dr_e / dr_ae、face、cam、hold_action = air_shot 真按键时）；dr_e / dr_ae 的 end / cancel 改成 3.9 / 4.9（兜底，停火后 kit 0.14 秒收招）。
  触屏：`touch_controls` 按住英雄技能键记 `_sk_drag`，拖动调 `kit.steer_input(槽, x)`，按 `kit.steer_state(槽)` 画轮盘 / ±75° 扇面 / 火流朝向针 / 手指钮 / 火量外圈；PC：`hud` 的 E 格写「火 N.Ns」+ 用掉的火量盖色。
- 自检：`--tsb-only=fintro,fbr`（两档都 PASS）。**tsb_show 在 _ready 里关了视口输入（Godot 4 的 gui_disable_input 关整个视口）**：`--tsb-input` / `_fire()` 发的动作改不了技能；fbr 里临时打开。
- 自检（B）：`--tsb-show=<英雄> --tsb-only=frider`（骑上 / 飞一圈 + 升 + 疾游 + 往地上扎 / 三段 / 长按龙息 / E Z Q R / 受击减半 + 擒拿对拳闪现进不来 / 缩回，逐项 PASS），
  远端：`-s res://_tasks/fruit/ride_remote_check.gd`（木偶 22 米神龙 + 缩回 + 120~125 画面）、双开 `python -I _tasks/pvp_rules/run_pair.py ride --pvp-rules=ride --pvp-hero-a=yujian --pvp-hero-b=yujian`
  （b 的截图 `_shots/preview/pvp_ride_b_*.jpg`）。走查里 viewport 关了 gui 输入，Shift 的「按住」事件到不了 Player._unhandled_input —— frider 里直接补 `_shift_t`。
