# 化龙果实（秘技 / 变身）设计与接口约定

用户定稿（2026-11-26）：
- 英雄档多一个「果」键：点了化龙 **15 秒**，期间英雄的 E / Z / Q / R 四招**全部换成龙招**；结束后换回英雄技能，**虚弱 1.5 秒**（不能闪现），然后**冷却 35 秒**（从化龙结束算）。
- 化龙期间觉醒：四招换成**龙的觉醒版**；觉醒期间化龙计时**暂停**；觉醒 R（终结技）= 变成完整神龙（ShenLong.glb）飞天盘旋后俯冲砸地，**放完觉醒和化龙一起结束**。
- 不化龙时觉醒 = 英雄自己的觉醒（不变）；英雄觉醒期间**不能吃果实**。
- 平时化龙 = 半龙形态（人还是人：龙角 / 龙爪 / 龙鳞 + 身边的龙魂），受击框 / 碰撞 / 镜头都不改；只有觉醒终结技才整个人变成神龙。
- 模型：`assets/fruit/shenlong.glb`（已拷进项目并导入）—— 单个静态网格 3132 顶点，无骨骼无动画；原始单位约 cm（x −593.7 … 269.5，长 863；y ±177；z −232 … 16.5）；**身体沿 +X 拉直，头在 +X 端，尾在 −X 端，背上一副金鞍 + 两条飘带**。材质 BLEND、底色 + 自发光贴图（`assets/fruit/shenlong_male2.png` / `_L.png`）。
- 用户的总要求：「还原这套表现、手感、技能特效、视觉表现都要重点打磨，一定要有视觉盛宴的表现，结合现在的特效、场景破坏等机制」。

## 必须遵守的项目规矩（来自记忆笔记，违反过会被用户骂）
1. 普通技能**不切镜头、不慢动作**；只许 `cam.fov_punch / add_trauma / push_in / slam / kick_rush / impact`。只有觉醒开场（已有 AwakenCine）和**觉醒 R 神龙终结技**可以接管镜头 + 黑白漫画冲击帧。
2. 平时打击**不许全屏黑白闪**；局部空间破碎 `cam.impact(v)` 可以。
3. 不要粗能量光束：龙息 = 一串离散的火团 / 焰片组成的流，芯要细。
4. 气场 / 波动用**世界里以人为中心**的空间波动（`QiFx.wave`、`CgFx.ring_warp`），别用贴在屏幕上的东西，别加一堆旋转粒子丝。
5. `Vfx.warp_k` 量级 0.01（写 0.013–0.03），别写 0.35。
6. 新着色器：颜色 uniform 一律 `source_color`；兼容渲染器（网页 / 手机）别手写 gamma；超过 1 秒的效果**不许读屏幕**；手机档（`Vfx.lite`）数量减半；不现算分形噪声，用 `res://fx/cine/cine_noise.png`（R/B=fbm 周期 8，G=值噪声周期 64 → uv×1/64）。
7. 新着色器 / 模型要**预热**：kit 脚本写 `static func warm_nodes() -> Array`（`hero_fx.warm` 会对 `HeroFx.KITS` 里的脚本自动调）。
8. 被 load()/preload 的脚本里**别用 static var 攥网格 / 材质**（退出泄漏）；缓存挂 `Vfx.root` 的 meta（参照 `hero_fx._cached`）。`get_meta(k, null)` 不安全，先 `has_meta`。着色器参数没 set 过就 tween 会报 null，先 set 一次。
9. 场景破坏：`kit_base.blast / trench`（→ `destruct.gd`）；空中的东西炸地面要照 `cg_wave._blast` 的做法在离地不高时补炸正下方（木兰草原 `terrain_blast` 只认贴地）；碎块停留全局 1.3 秒，别改。三种图都要验：试剑台（默认）/ `--tsb-level=mulan` / `--tsb-level=desert`。
10. `_tasks/` 下的 .gd 只放测试脚本，**不许写 class_name**，不许留 .gd 备份。别在项目里留 `.bak` 以外的副本。
11. 项目里可能有别的代理同时在改：改共享文件前**现读现改**（Edit 小块替换），别整文件覆盖别人改过的文件。
12. 截图只看 `_shots/preview/*.jpg`，**不要读 `_shots` 下的 PNG**。
13. 隐藏窗口跑 Godot：`python -I _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1280x720 -- <游戏参数>`；**同一时间只跑一个**（并行会让战斗时钟变慢，按真实时间掐的截图会拍早）。Godot：`D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe`。
14. 文字：新出现在界面上的汉字要补字体（发布前统一跑，见 DEPLOY 段）。

## 按键
- **PC：X**（F 已经是「飞」，空战里 F = 转光遁 / 出空战，不能占；X 全项目空闲，紧挨 Z）。`main._setup_input` 加 `_key("fruit", KEY_X)`。
- **触屏**：`touch_controls.gd` 加 `{"id":"fruit","text":"果","action":"fruit","off":Vector2(-660,-195),"r":50.0,"mode":"fruit","anchor":"br"}`（位置已算过不压摇杆 / 拾取卡片列，要截图确认和底部觉醒字不打架）；`_btn_on` 里显式处理 mode "fruit"（只英雄档显示，否则 match 末尾会 return true 让所有人看到）；`PEACE_HIDE` 加 fruit；`_btn_state` 加分支返回（冷却比例, 能吃?）；化龙中按钮画龙色底 + 外圈剩余时间（照觉醒键 :561-566 的画法），字写剩余秒数；冷却中写「果」+ 扫圈。
- **PC HUD**（`hud.gd`）：技能框旁加第 5 格「X 化龙」（化龙中写「化龙 Ns」+ 龙色，冷却中盖冷却层）；龙技能的四格键字换龙色（`skill_info` 里带标记 `"dragon": true`）；F1 说明加一行「X 化龙果实」。

## 文件划分（每个工作者只动自己名下的文件）
| 文件 | 内容 | 谁 |
|---|---|---|
| `scripts/fruit_layer.gd`（新，Node，挂在 player 下，名 "Fruit"） | 果实状态机：can_eat / eat / end / tick / 强制结束 / 计时暂停 / 虚弱 / 冷却 | 框架 |
| `scripts/heroes/def_dragon.gd`（新） | 龙的技能表 + 招式表（moves）+ touch / touch_awake + 常量 DUR/CD/WEAK | 框架建骨架，技能工作者调数值 |
| `scripts/heroes/kit_dragon.gd`（新，extends kit_base） | 龙技能逻辑 + 转发给英雄 kit + remote_fx（100~129）+ warm_nodes | 框架建骨架（转发 / 计时 / remote 路由），技能工作者写招式 |
| `scripts/heroes/poses_dragon.gd`（新） | 龙招式姿势包（加进 `combat_poses.gd` PACKS） | 框架建空包 + 注册，技能工作者填 |
| `scripts/heroes/dragon_body.gd`（新，preload 静态工具） + `scripts/heroes/dragon_serpent.gd`（新，extends Node3D） + `shaders/dragon_bend.gdshader`（新） | 半龙外形挂件、整条神龙（沿脊线弯曲的着色器 + 跟随头部轨迹） | 模型工作者 |
| `scripts/heroes/dragon_fx.gd`（新，preload 静态工具） + `scripts/heroes/dragon_breath.gd`（新，Node3D） + `shaders/dragon_fire.gdshader`（新） | 龙息、龙爪、龙尾、龙吟、变身爆发、俯冲砸地等画面 | 特效工作者 |
| `scripts/heroes/dragon_cine.gd`（新，照 `cg_ult_cine.gd`） | 神龙终结技的镜头 + 漫画帧 | 技能工作者 |
| 共享文件小改：`player.gd`、`air_melee.gd`、`main.gd`、`touch_controls.gd`、`hud.gd`、`hero_fx.gd`、`combat_poses.gd`、`remote_player.gd`、`net.gd`（如需）、`tsb_show.gd`、`warmup.gd`、`_tasks/tsb/check_load.gd` | 接线 | 框架 |

## 接口约定（各工作者照这个对接，名字别改）

### fruit_layer.gd（框架）
```
const DragonDef = preload("res://scripts/heroes/def_dragon.gd")
var player                  # Player
var hero_kit: Node = null   # 化龙期间保存的英雄 kit（仍挂在 player 下、仍每帧 tick）
var dragon_kit: Node = null # kit_dragon 实例（第一次化龙时建，挂 player 下，名 "DragonKit"）
var active := false
var fruit_t := 0.0          # 剩余秒数（觉醒中不减）
var cd_t := 0.0             # 冷却剩余（从结束算）
var weak_t := 0.0           # 虚弱剩余
var full_dragon := false    # 神龙终结技进行中（网络位 128）
var enabled := true         # --no-fruit 时 false；非英雄档无效
func can_eat() -> bool      # 英雄档、活着、没倒地、不在英雄觉醒中、cd 到、!ult.active、状态允许（同 can_awaken 的状态表）
func eat() -> bool          # 存 hero_kit、清它的输入缓冲（有 _e_close 就调）、player.kit = dragon_kit、air._layer_moves = DragonDef.DEF.moves、fruit_t = DUR、dragon_kit.on_fruit_begin()（变身表现 + 半龙外形）
func end(reason := "") -> void   # 若 air 正在放龙招 → air._to_idle()；清 _layer_moves；dragon_kit.on_fruit_end()（摘半龙外形、收尾）；player.kit = hero_kit；weak_t = WEAK；cd_t = CD
func tick(dt) -> void       # player._process 每帧调；觉醒中不减 fruit_t；到 0 → end("time")；cd_t / weak_t 递减
func ratio() -> float       # 剩余比例（按钮外圈用）
func cd_ratio() -> float
```
强制结束点（都要先 end 再动 kit）：`player.set_hero()` 开头、死亡 / 倒地、离开空战、关卡重置（main 里把 awake_t 清 0 的地方）。
虚弱：`air.can_blink()` 里 `weak_t > 0 → false`（同时挡住闪现缓冲和触屏「闪」键）；触屏闪现小点在虚弱时变暗。

### air_melee.gd 小改（框架）
- `var _layer_moves := {}`；`_mv(id)` 先查 `_layer_moves`；`kit_move` 能用 layer 里的招。
- 觉醒开场：`_awaken()` 里 awake_move 的选择处，若 `player.fruit.active` 用 `DragonDef.DEF.awake_move`（"dr_awk"，龙吟开场）且标题用它的 name；`_hero_moves.has(am)` 的判断同时认 `_layer_moves`。
- `pvp_flags()`：`fruit.active → |64`，`fruit.full_dragon → |128`。
- `can_brawl()` / 可被擒拿：`fruit.full_dragon` 时 false。

### kit_dragon.gd（框架骨架 + 技能工作者填招）
- extends `res://scripts/kit_base.gd`；`var hero_kit`；覆盖 `_def(i)`（读 DragonDef.DEF.skills）、`touch_text(i)`（读 DragonDef 的 touch / touch_awake）、`skill_name`、`skill_info`（加 `"dragon": true`）。
- 转发：`on_move_fx / on_proj / on_charge_release / on_parried`：move_id 不在 `_layer_moves` → 转给 hero_kit；`on_awaken`：super + 转发；`on_awake_end`：转发 + 处理龙的觉醒外形。
- 钩子（技能工作者实现内容）：`on_fruit_begin()`（变身：姿势 + DragonFx.transform_burst + DragonBody.attach_half + 龙魂）、`on_fruit_end()`（散去表现）、`_cast(i, aw)`（四招 / 觉醒四招）、`on_proj(kind, move_id, t)`、`on_move_fx(tag, phase, id, data)`、`_tick(dt)`。
- 终结技结束：神龙砸完 → `player.air.end_awaken()` 并设 `_fin_pending = true`；fruit_layer 在 `_fin_pending and not 觉醒` 时 end("finisher")（避开 awake_t=0.001 的两帧竞态）。
- 联机：`const FX_BASE := 100`（100~129），`static func remote_fx(kind, pos, dir, roll, col)` 画别人看到的一次性画面；`static func warm_nodes() -> Array`。
- 战斗事件：苍鸿的 `_on_event("air_hit")` 会给任何命中加剑痕 —— 龙招命中要能被它过滤（在 combat_event 的数据里带 `"dragon": true`，苍鸿那边判一下）。

### DragonBody（`scripts/heroes/dragon_body.gd`，模型工作者）
```
static func attach_half(hero: Node3D, aw: bool) -> Node3D     # hero = VoxelHero / 蒙皮英雄；挂龙角（头）、龙爪（双手）、肩背龙鳞、名 "DragonHalf"；aw 换觉醒配色
static func set_half_aw(hero: Node3D, aw: bool) -> void
static func detach_half(hero: Node3D, fade := 0.25) -> void
static func make_serpent(length_m := 10.0) -> Node3D          # 返回 dragon_serpent.gd 节点（ShenLong 网格 + dragon_bend 着色器），未加入场景树
static func coil_point(center: Vector3, radius: float, rise: float, turns: float, u: float) -> Vector3   # 盘旋路径工具
static func warm_nodes() -> Array
```
`dragon_serpent.gd`（extends Node3D）：
```
var length_m := 10.0
func reset(head_pos: Vector3, fwd: Vector3) -> void   # 身体沿 -fwd 拉直排开
func drive(head_pos: Vector3, up := Vector3.UP) -> void   # 每帧喂头的位置；身体沿走过的轨迹按弧长跟随（蛇形），没动时也有轻微游动
func head_xf() -> Transform3D                          # 嘴的位置 + 朝向（喷吐 / 龙吟从这里出）
func body_point(s: float) -> Vector3                   # s=0 头 … 1 尾，命中判定 / 特效挂点
func set_look(aw: bool, ghost := 0.0) -> void          # aw 觉醒配色（金赤）；ghost 0 实体 … 1 半透明灵体（平时召出来的龙用 0.35 左右的「龙魂」感）
func set_saddle(on: bool) -> void                      # 金鞍是否显示（默认藏掉：玩家是变成龙，不是骑龙）
func fade(to: float, dur: float) -> void               # 渐显 / 渐隐（to 0 后自己 queue_free 可选）
```
做法：顶点着色器按模型本地 X（尾 −593.7 → 头 269.5）算弧长参数 s，从 uniform 数组（脊线点 + 上方向，约 24 节）插值出位置与坐标系，把 (y, z) 偏移贴上去，法线同样转；脚本每帧把轨迹采样写进数组。金鞍：按位置把鞍的三角形丢掉（导入时预处理一份没有鞍的网格，或着色器里按 s / 高度裁掉），飘带保留。材质：保留底色 + 自发光（×2），BLEND 改为 depth_prepass 或 alpha scissor 降低排序问题；加一圈描边（参照 hero_skin_outline）让它在亮地面上也读得清。

### DragonFx（`scripts/heroes/dragon_fx.gd`，特效工作者）
所有函数都是 static，`aw` = 是否觉醒，自己挑配色（平时 = 苍青龙焰：白芯 / 青 / 深蓝墨边，和神龙模型的蓝白金相配；觉醒 = 金赤神焰：白芯 / 金 / 赤 / 墨红边）。
```
static func pal(aw: bool) -> Dictionary        # {core, edge, body, dark}
static func breath(mouth_fn: Callable, dir_fn: Callable, aw: bool, dur: float, reach: float, width: float) -> Node3D
       # 龙息：一串离散火团 / 焰片沿方向喷出（dragon_fire 着色器），沿途 space_ring、落点炸开、地面烧痕；
       # mouth_fn() -> Vector3、dir_fn() -> Vector3 每帧取（可以边喷边转）；节点上 signal / 字段 `impact_pos` 给 kit 判伤害用；dur 到了自己收
static func claw(pos: Vector3, fwd: Vector3, swing: Vector3, aw: bool, scale := 1.0) -> void   # 三道平行爪痕（CgFx.slash 改色）+ 针芒 + 小空间波动
static func claw_hit(pos: Vector3, dir: Vector3, aw: bool, heavy := false) -> void
static func tail_sweep(center: Vector3, fwd: Vector3, radius: float, aw: bool, span_deg := 360.0) -> void   # 贴地横扫：平躺的大月弧 + 地面波动 + 石环
static func roar(mouth: Vector3, fwd: Vector3, aw: bool, power := 1.0) -> void    # 龙吟：向前一串立着的世界空间波动圈 + 冲击 + 少量裂纹
static func transform_burst(pos: Vector3, aw: bool) -> void   # 吃果实化龙的一下：QiFx.burst + 龙色波动 + 上升的光
static func charge_trail(serpent: Node3D, aw: bool) -> Node   # 召出的龙冲锋 / 飞行时沿身体的尾迹、残影、空气撕裂（跟随节点，节点没了自己停）
static func dive_impact(ground: Vector3, aw: bool, power := 1.0) -> void   # 神龙砸地：dun_slam + crater + 两圈波动 + 空间裂纹 + 火莲
static func warm_nodes() -> Array
```
破坏（blast / trench）**不在 DragonFx 里做**，由 kit 调（kit 有 floor / 联机广播）；DragonFx 只管看的。

## 八招设计（技能工作者落地，数值是起点，自己实测调）
四招各一个大意，觉醒版明显更大更华丽；单位 = 英雄伤害单位（同 def_zhenyue 的 dmg 量级）。

| 键 | 平时（苍青） | 冷却 | 觉醒（金赤） | 冷却 |
|---|---|---|---|---|
| E | **龙息**：原地仰头一吸 0.25 秒（霸体）→ 往瞄准方向喷 1.0 秒火流（18 米，可跟着镜头慢慢转），每 0.2 秒判一次（合计约 1.5），落点地面烧出浅沟 | 8 | **焚天**：喷 1.5 秒、28 米、更粗更亮，火流里裹火球，落点连环炸（合计约 2.4），一路犁沟 | 7 |
| Z | **龙爪**：瞬身突进 12 米，三道爪痕斜撕（0.6）接上撩把人掀上天（0.7） | 7 | **裂空爪**：连撕三次（每次再突进一小段，爪痕巨大且向前飞出一截），最后一爪下劈砸地（合计约 2.4） | 6 |
| Q | **神龙摆尾**：原地一转，一条半透明的龙尾虚影贴地横扫 360°（7 米，1.0），把人扫开，地面划一圈沟，霸体 | 9 | **龙卷**：神龙虚影绕身盘两圈（10 米），先把人吸进来再一甩炸开（合计约 2.0），石环拔地 | 8 |
| R | **召龙**：身后召出半透明神龙（ShenLong 模型，龙魂质感），从身边掠出往前冲 40 米（宽 4 米，1.6，贯穿），一路犁地、撕空气 | 14 | **神龙降世（终结）**：整个人化成神龙（实体），腾空盘旋两圈（镜头接管 + 漫画冲击帧 + 竖排题字「神龙降世」），锁定目标俯冲砸地（9 米，3.0，破防，大坑 + 环形炸 + 放射沟），砸完觉醒和化龙一起结束；全程无敌 | 3 |

另外：
- **吃果实那一下**：0.35 秒的变身动作（双手一握 / 仰头），霸体；画面 = 龙色波动从体内炸开 + 一条小神龙虚影绕身一圈钻进身体 + 半龙外形长出来；`fov_punch(+6)`、`add_trauma(0.3)`、小顿帧；**不切镜头**。
- **化龙期间的常驻样子**：龙角 / 龙爪 / 龙鳞（觉醒换金赤）+ 一条小的半透明龙魂在身后缓缓游动（缩小的 ShenLong，ghost 感，别挡视线）；身周偶尔一圈很淡的地面波动。
- **化龙期间觉醒**：开场招 `dr_awk` = 龙吟（DragonFx.roar + 气浪震开），走现有 AwakenCine（题字「龙魂」），四招换成觉醒版，半龙外形转金赤，龙魂变大变亮。
- **化龙结束**：外形碎成鳞片光点散开（局部，别全屏），身上一下暗淡表示虚弱。
- 每招都要：起手姿势有架势（姿势包 poses_dragon 里新做：吸气仰头、爪击前扑、转身甩尾、召龙推掌、化龙握拳），命中有顿帧 / 震屏 / 局部空间破碎，配合场景破坏。

## 自检（tsb_show 新的走查，全部 opt-in，默认跑不受影响）
`--tsb-only=fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend`
- `fruit`：吃果实，每 70 毫秒拍一张、约 1.5 秒（照 `_awaken`）
- `fe / fz / fq / fr`：化龙中放四招（`_skill` 要读 dragon kit；`_reset` 要把果实冷却 / 龙 kit 冷却清零并保持化龙；`_e_k` 判断别被英雄 kit 误导）
- `fawk`：化龙中觉醒（检查计时暂停）
- `fae / faz / faq`：觉醒龙招；`far`：神龙终结（整段按 70 毫秒连拍到结束，断言觉醒和化龙都已结束）
- `fend`：让 15 秒跑完，检查换回英雄技能 + 虚弱 1.5 秒内闪现失败 + 冷却开始；再加「英雄觉醒中吃不了果实」的断言
- 每条都要打日志：技能名、对木桩的单位数（`_dealt()`）、冷却、果实剩余 / 冷却 / 虚弱。
截图文件：`_shots/preview/tsb_<hid>_<tag>_*.jpg`。

## 发布（最后由协调者做）
字体补字 → `--import` → 导出网页 → patch_index_js → pck 对比 → 网页探针跑 fruit 走查 → 推 gh-pages → 部署记录；然后启动游戏给用户试玩。
