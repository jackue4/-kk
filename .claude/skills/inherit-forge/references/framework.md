# 传承框架参考（写 def / kit / look / walk 时查）

目录：一、生命周期 · 二、DEF 字段 · 三、招式字段 · 四、kit 回调 · 五、判定与伤害 · 六、联机 · 七、外形 · 八、数值 · 九、开关与存档 · 十、坑 · 十一、3C 接口 · 十二、换 M1 · 十三、PvP 实测

## 一、生命周期（`scripts/fruit_layer.gd`，player 下的 "Fruit" 节点）

- 吃（PC X / 触屏「果」）：`can_eat` → `eat()`：第一次建 kit（`def.kit`，节点名 `def.node`，挂 player 下），`player.kit` 指过去，
  `air._layer_moves = def.moves`，放 `<前缀>_eat`（moves 里那条），调 kit 的 `on_fruit_begin()`，播传承登场演出（`inherit_cine.gd`，读 def 的 cine_*）。
- 持续 `def.dur` 秒（熟练 Lv20 起 +2；**觉醒中暂停**）。英雄 kit 仍每帧 tick（M1 还是英雄的）。
- 觉醒（传承中、有槽已觉醒）：开场招 `def.awake_move`，已觉醒的槽换觉醒版（kit 里 `_aw(i)` 为真）。没觉醒的槽照旧普通版。
- 结束（时间到 / 终结放完 / 强制）：`on_fruit_end()`，换回英雄 kit，虚弱 `def.weak` 秒（不能闪现），冷却 `def.cd`（Lv25 起 ×0.9）。
- 终结：觉醒 R（skills[3].finisher = true）放完调 `finish_all()` → 觉醒收掉后传承一起结束。
- 本命规则（Blox 式）：吃一份 = 绑定本命，之后只看冷却；份数 / 熟练 / 觉醒按传承记（`inherit_store.gd`，一律经 Store 读写）。

## 二、DEF 字段（`def_<id>.gd` 的 const DEF）

| 字段 | 谁读 | 说明 |
|---|---|---|
| name / title | 界面 / 演出 | 名字；title 固定「上古传承」 |
| glyph | 触屏果键 | 一个字 |
| kit / node / look | fruit_layer / remote_player | 三个路径 + kit 节点名（走查认 node） |
| palette | 招式 / 外形 / 界面 | base / aw（招式、外形）、ui / ui_aw（技能框键字）、btn / btn_aw（触屏果键）；**都要是常量** |
| desc | 图鉴 / 养成 | 一段总说明 |
| dur / cd / weak | fruit_layer | 15 / 35 / 1.5 是标杆，别随便改 |
| awake_move | fruit_layer | 觉醒开场招 id |
| touch / touch_awake | 触屏 | 四个键上的字 |
| unlock（可选） | 熟练门控 | 四槽解锁等级，缺省 1 / 3 / 6 / 10 |
| cine_title / cine_sub / cine_col / cine_dur / cine_fx / cine_cam（可选） | inherit_cine | 登场演出；cine_fx = kit 上的方法名 `func(cine: Node)` |
| moves | air_melee._layer_moves | 招式表（三节） |
| skills[4] | 界面 / kit_base | `{key, name, desc, cd, mp, awake_name, awake, awake_cd, finisher}`；desc / awake 写给玩家看，带数值 |

## 三、招式字段（`scripts/air_moves.gd` 文件头 + `hero_defs.gd` 第 22 行起）

`seq` 时间轴名（poses 包里）· `hit` 判定时刻 · `chain` 连招窗口 · `cancel` 取消窗口 · `end` 收招 · `next` 接哪招（"" 收尾）·
`dmg kb stun gd stop trauma push limb tier swords launch brk` 拳脚判定的量（`show` 招全填 0，判定在 kit 里）·
`aw` 觉醒版（kit 挑配色）· `show` 没有拳脚判定、kit 在 hit 那一下自己算 · `root` 原地 · `armor` 霸体 · `fx` 画面标签（→ `_layer_fx(tag, …)`）·
`proj` 判定那一下交给 kit（→ `_layer_proj(kind, move_id, t)`）· `auto` 自动接 next · `lunge / lunge_v / reach` 吸附冲刺。
名字全局唯一：招式 / 姿势一律 `<前缀>_` 打头。

## 四、kit 回调（`scripts/inherit/kit_inherit.gd`，extends `scripts/kit_base.gd`）

必写：
- `_cast(i, aw) -> bool`：第 i 个技能（0..3 = E Z Q R）出手；一般 `player.air.kit_move(招式id, player.air.pick_target(), opener, pick)`。返回 false = 进输入缓冲。
- `_layer_fx(tag, phase, id, data)`：招式画面标签；phase "start" / "hit"（data.hit / dir / pos）。
- `remote_fx(kind, pos, dir, roll, col)`（static）：联机画面。

常用可选：`_layer_proj(kind, move_id, t)` · `_tick(dt)` · `_layer_awaken()` / `_layer_awake_end()` · `on_fruit_begin()` / `on_fruit_end()` ·
`warm_nodes() -> Array`（static，新材质各摆一个）· `warm(holder, at, right)`（static，另一种预热写法）·
`net_bits() -> int`（自己的联机状态位，见六）· `move_k() -> float`（移动倍率）· `blink_locked() -> bool`（禁闪现）·
`attack_locked() -> bool` · `intro_cine(cine)`（登场演出里的自己的特效，def.cine_fx 指名）· `release(i)`（松键，蓄力招）·
`hurt_hook(src, info) -> Dictionary`（受击改量：`{}` 照常 / `{"info": 新 info}` 换参数 / `{"res": n}` kit 已结算；减伤、同伤、破隐身都在这）·
`steer_input(i, x)`（触屏技能键按住拖动，-1…1）· `skill_charges(i) -> Vector2i`（段数制技能的小圆点）·
**3C 接口**（移动 / 跳 / 闪 / 镜头 / 触屏改键 / 隐身）见第十一节。

框架给的：`_aw(i)` 这槽这会儿是不是觉醒版 · `move_aw(id)` · `_look_aw()` · `pal_col(aw)` · `slot_locked(i)` · `finish_all()` ·
`_gen`（每次吃 / 结束 +1，延时回调认它）· `hero_kit`（英雄 kit，不是本传承的回调原样转给它）·
kit_base：`near_target(r)` · `aim_dir(t)` · `hit_area` · `hit_line` · `_hit_one` · `blast` · `trench` · `floor_y` · `alt` · `units(u)`。

## 五、判定与伤害

- `hit_area(center, radius, info)` / `hit_line(from, dir, length, width, info)` / 自己挑目标后 `_hit_one(e, info)`（返回 ≥0 = 打中）。
- info：`dmg`（`units(单位)`）· `kb` 击退速度（2.5 轻 / 8 中 / 18~24 推飞）· `stun` 硬直秒 · `pstun` 对真人的硬直 · `heavy` · `brk` 破防 · `dir` · `contact` · `launch`。
- 熟练倍率（PvP 封顶 +30%）在 `_hit_one` 里乘，别自己乘。目标列表 `Proj.targets(tree)` / `Proj.alive(e)` / `Proj.aim_of(e)` / `Proj.body_r(e)`。
- 场景破坏：`blast(pos, r, power, dir)` 炸坑、`trench(from, to, width, power)` 犁沟（化龙 / 佛掌都用，压迫感的大头）。
- **砸地 / 撞墙（2026-12-03）**：被打飞（heavy）的人往下砸地（`_push.y < -5` 且速度 > 12）或撞墙，英雄规矩另扣 8 / 5 点。传承打的（`kit_inherit._hit_one` 和 layer 招都带 `inh`，联机走命中包 `ext.inh`）只扣 `air_melee.CRASH_INH` = 1 点，画面、倒地照旧 —— 伤害预算按招本身算，不用再为「砸地多 3.3 单位」压击退。

## 六、联机

- 画面：本机放完 `HeroFx.send(player, kind, pos, dir, roll)`；kind = `FX0 + n`，FX0 = `inherit_defs.fx_range(id)[0]`（脚手架写好了），一枚最多 30 种。
  roll 常用编码：`数值 + 1000 × 觉醒`。远端 `hero_fx.remote` 按号段找到你的 kit 调 `remote_fx`。
- 状态位（`fruit_layer.net_bits`，拼进 pvp_flags）：64 传承中 · 128 终结形态 · 第 8~13 位名录下标 + 1 · 第 14 位觉醒配色 ·
  第 15 / 16 位化龙专用 · **第 17 位 = 通用「形态」位**：kit 的 `net_bits()` 返回 `1 << 17` 时，远端调 look 的 `set_form(hero, on, aw)`。
  需要更多位要动 remote_player（共用文件），先写进 DESIGN 说明理由。
- 加新 @rpc = 联机协议变了：要升 `net.gd` DISC_TAG / `arena_net.gd` A_TAG，并提醒用户换局域网 PC 包。尽量只用 HeroFx.send + 状态位。

## 七、外形（`look_<id>.gd`，接口同 `scripts/heroes/dragon_body.gd` / `scripts/inherit/fozhang/fozhang_look.gd`）

`attach_half(hero, aw) -> Node3D` 挂常驻外形 · `detach_half(hero, fade)` · `set_half_aw(hero, aw)` · `set_form(hero, on, aw)`。
本机由 kit 的 on_fruit_begin / end 调（脚手架已接），远端由 remote_player 按状态位调。外形节点建议用 weakref 存在 hero 的 meta 上（佛掌 `_fx_of` 的写法）。

## 八、数值（标杆，单位 = 英雄基数，熟练倍率另乘）

| | 化龙（神阶 · 兽） | 金刚佛掌（天阶 · 武，第三版） |
|---|---|---|
| E | 龙息（按住喷，3 秒能量）约 1.5 | 佛光掌三段，每掌 0.55（蓄满 0.85） |
| Z | 龙爪 1.3 | 裂缝飞掌 1.2（有佛印 +0.3） |
| Q | 摆尾 1.0 | 不动明王（架势反震） |
| R | 召龙 1.6 | 神识压制（控制，不靠伤害） |
| 觉醒 | 焚天 / 裂空爪 3.12、龙卷 2.6（含觉醒 ×1.3） | 伏魔印 0.3 + 三下 0.1 |
| 终结 | 神龙降世 3.9（= 底数 3.0 × 觉醒 1.3，`units()` 已含觉醒倍率，别照 3.9 抄底数） | 如来神掌 3.0 |
| 冷却 | 8 ~ 18 秒 | 9 ~ 18 秒 |

低品阶的传承别比同类型的高品阶强：**建议**按品阶给总伤害打折（神 100% / 天 90% / 玄 80% / 灵 70% / 凡 60%，这是 inherit-forge 定的起点，用户没拍板，写进 DESIGN 让他看）。
控制 / 位移 / 防守招不靠伤害，给它们的 PvP 破解手段比给数值更重要。

## 九、开关与存档

- 测试存档：带任何非游玩参数就用 `user://xiuxian_profile_selftest.json`，不碰正式档。
- `--inherit-grant=<id>:<lv>:<aw>:<cnt>`（装配成本命）· `--inherit-max`（化龙满级满觉醒）· `--inherit-mats=<n>` · `--inherit-draws=<n>`。
- 走查：`--tsb-show=yujian --tsb-only=<标签,…> --touch`；tsb_show 的工具：`wait(s)` `snap(tag)` `_reset()` `_park(dist)`（站到中间木桩前 dist 米）
  `_keep_fruit()` `_keep_fruit_awake()` `say(text)`、`dummies`（三个木桩，`home` / `hp` / `max_hp`）、`player.call("hero_base")`。

## 十、坑（都踩过）

- const DEF 里不能调方法（`darkened()` 等）：`--check-only` 和 check_load 都查不出，吃的时候才报 "isn't a constant expression"、kit 换不上。走查是唯一可靠的检查。
- 共用脚本被到处 preload：传承的东西只用 `load()` 懒加载进共用文件，别 preload（会成环 / 拖慢开机）。
- 不写 class_name（备份文件里的 class_name 会把全局类登记歪，网页版整包编不过）。备份别用 .gd 后缀。
- 延时回调先 `is_instance_valid` + 认 `_gen`；网页发布版碰已释放对象整页崩，桌面版只报一行。
- 网页兼容渲染器：顶点色 / ALBEDO 当 sRGB（memory web-renderer-color-space）；手机档别铺满屏现算噪声；读屏着色器只开零点几秒；加色光晕要 `fog_disabled`。
- 手机档不许常亮点光（Vfx.lights）；新灯一律 `visible = Vfx.lights`。
- 木桩在出生台前约 9 米：近身招的走查先 `_park(4.0)`。
- 普通技能出手不切特写 / 不加慢动作；觉醒 / 终结是过场级演出可以有分镜（memory no-skill-camera-cuts）。平时不用全屏黑白闪（觉醒冲击帧例外）。

## 十一、3C 接口（2026-12-02 凡阶批量加的；变身后独有的角色 / 镜头 / 操控体验）

全部**可选**：kit 不写 = 和原来一模一样（共用代码只多一次 `has_method`）。都写在**传承 kit**（extends kit_inherit.gd）里；英雄 kit 不写。
传承结束换回英雄 kit 后，镜头请求自己平滑回位、移动接管自己松开（因为问不到了），**不用手动清**。
自检：`python -I _tasks/trailer/run_hidden.py . _shots/fan3c_probe --resolution 1280x720 -- --fan3c-test --touch`（`_tasks/inherit/batch_fan/fan3c_selftest.gd`，每条 `[fan3c] PASS/FAIL`）。
各枚怎么用：`_tasks/inherit/batch_fan/PLAN.md` 第三节 + 各自 DESIGN.md 的「3C」一节。

| 接口 | 谁调、什么时候 | 返回 / 效果 | 注意 |
|---|---|---|---|
| `drive_move(dt, want: Vector3) -> Variant` | `player.gd` 的 `_air`（空战自由移动：招式没在驱动 `air.drives()`、没在闪现）和 `_ground`（地面：近战招式没在驱动、没砸地蹲伏、没倒地），每帧一次 | 返回 `Vector3` = 这一帧的 `player.velocity`（之后 `move_and_slide`）；返回 `null` = 照常。`want` = 原本要走的速度（摇杆 × 速度 × `move_mul`，空战带镜头俯仰和刚腾空的上托） | **空战接管时不自动落地**（要落地调 `land_now()`）；**地面接管时重力也归你**（返回的 y 就是竖直速度，贴地给 −2 左右）；地面接管时按跳交给 `jump_press`（不接就什么也不发生）；接管的那一帧 `player.kit_drv = true` → 空战疾行的遁光化剑 / 疾行镜头拉远都不出；朝向：地面自动朝速度，空战要自己写 `player.air.face_yaw / has_face`（kit 的 `_tick` 在 air.tick 之后，写了当帧生效） |
| `jump_press() -> bool` | `player.gd`：地面按跳（在地上 / 低境界跳起来后）、空战按跳（每一下都问，招式驱动中也问） | `true` = 这一下归 kit（不腾空、不起飞）；`false` = 照常（空战按跳本来不做事） | 触屏空战里「飞」那颗发的是 `fly`（转光遁），要让它按跳用 `btn_act("move") = "jump"` |
| `blink_press() -> bool` | `player.blink()`：常规的禁闪检查（冷却、倒地、神识压制、`can_blink`、`blink_locked`）都过了之后、扣英雄闪现次数之前 | `true` = 这次闪现 kit 自己做了（`blink()` 返回 true、缓冲清掉、不位移）；`false` = 照常闪 | 次数 / 冷却自己扣：`player.dash_n -= 1.0`、`player._blink_cd = …`（不扣 = 无限闪）；空战闪现前 `air.on_blink()` 这类收尾也要自己判要不要调 |
| `cam_req() -> Dictionary` | `camera_rig.gd` 每帧问 `target.kit` | 只写要变的键，每个量按 `rate`（缺省 4，指数平滑）各自过去，**不硬切**；缺的键回原样。`dist`（距离 ×）· `height`（取景中心抬高，米）· `side`（横移，米，+ 右）· `fov`（加，度）· `roll`（侧倾，弧度）· `pitch`（**只歪视角**，弧度，− = 往下看、机位绕到上方；不改 `cam.pitch`，飞行方向不变）· `lag`（0~1，取景中心慢跟）· `focus`（Node3D：双人取景 —— 中心往两人中点挪、按距离拉远最多 ×1.7、快出画时轻转；和空战锁定同一个人时权重减半）· `follow`（Node3D：取景中心换成它的 `center()`，节点没了平滑退回主角） | 普通技能不切镜头不慢放（memory no-skill-camera-cuts）：用这个做「镜头感」，别直接写 `cine_k`；演出镜头 `cine_k` 照样盖在最上面。读当前生效的量：`cam.req` / `cam.req_focus_k` / `cam.req_follow_k`（自检用） |
| `btn_text(id) -> String` / `btn_act(id) -> String` | `touch_controls.gd`：`id` = `attack` / `guard` / `dash` / `move`（攻 / 御 / 闪 / 飞）；字每帧问，动作在按下那一刻问（松开发同一个动作） | 非空 = 换字 / 换动作（`"jump"` `"sprint"` `"attack"` `"guard"` `"fly"`…）；`""` = 照常 | 技能四键的字照旧走 `touch_text(i)`（kit 可以按状态覆盖）；键盘不改（空格 = 跳、Shift = 闪、F = 飞） |
| `btn_ring(id) -> Array`（2026-12-03） | `touch_controls.gd` 每帧问，`id` 同上（攻 / 御 / 闪 / 飞） | `[0~1, Color]` = 键外一圈量条（离火的火候：满了过热）；`[]` = 不画 | 只画触屏；键盘那边靠角色身上的外形表现量 |
| 状态位第 18 位：隐身 | kit 的 `net_bits()` 带 `STEALTH_FLAG`（= `1 << 18`，kit_inherit 常量；`remote_player.STEALTH_BIT`） | 别人那边：木偶离他的主角 **4.5 米外淡没**、以内 30% 幽影（队友一直 45%）、名牌血条藏起；`remote_player.stealthed()` 为真时 `Proj.pick_target` / `Proj.nearest` / 空战镜头锁定 / 小地图都跳过他（`Proj.hidden(e)`）；**`Proj.targets` 不变 = 范围招照样打得中** | 老版本的包不认这一位（照常画、不报错）；自己身上的半透明用 `ghost_alpha(player.visual, a)`；野怪不看这一位：要甩仇恨就给怪设 `decoy`（诱饵节点要有 `is_alive()` / `center()` / `mob_hit()`），AI 修士不受影响 |
| 第 17 位：形态 | kit 的 `net_bits()` 带 `FORM_FLAG`（`1 << 17`） | 远端 `look.set_form(hero, on, aw)`（第六节） | 一枚传承只有这一个持续形态位：多种持续状态共用它（look 自己按 remote_fx 记下的种类画） |

kit_inherit.gd 的小工具：`stick() -> Vector2`（摇杆原始输入）· `stick_dir(flat := true) -> Vector3`（换成世界方向：flat = 按镜头偏航，false = 带俯仰同空战）·
`land_now(force := false) -> bool`（空战贴地就落地）· `ghost_alpha(root, a)`（static，整棵节点 `GeometryInstance3D.transparency`）· `FORM_FLAG` / `STEALTH_FLAG`。
（佛掌、熔岩崩拳自己定义了 `FORM_BIT` 常量，所以父类的叫 `FORM_FLAG`，**子类别再定义同名常量 / 函数**：`stick` `stick_dir` `land_now` `ghost_alpha` `FORM_FLAG` `STEALTH_FLAG`。）

常见组合（凡阶那批）：
- **载具**（滑翔 / 冲浪 / 骑旋风）：`drive_move` 自己积分速度（惯性：`velocity.lerp(want, 1 - exp(-k·dt))` 或限转向角速度）+ `floor_y` 贴地 + `cam_req` 的 `roll`（压弯）/ `dist` / `fov`；空战里起步贴地后 `land_now()`，地面状态继续接管。
- **重力 / 跳**（踏云）：`drive_move` 里 `vy -= g·dt`、水平用 `want`；`jump_press` 给 vy；落地 `land_now()`；`btn_act("move") = "jump"`。
- **钟摆**（荡丝）：`jump_press` 定挂点 → `drive_move` 把速度投到切线、按绳长修正位置（返回「到修正后位置的速度」）。
- **站桩 / 出窍 / 准星**：`drive_move` 返回 `Vector3.ZERO`，自己读 `stick()` 推准星 / 分身；`cam_req.follow` 把镜头交给分身；`blink_press` = 拔根 / 回神。
- **瞬移**：`blink_press` 里直接设 `player.global_position`，再 `player.cam.warp_follow(旧位置 - 新位置)` 让镜头从原处滑过去（不切）。
- **回放**（倒流）：传承中每 0.05 秒记位置；`drive_move` 返回「到下一个记录点的速度」。

## 十二、换 M1（2026-12-02 灵阶批量加的；变身后换掉英雄的普攻）

全部**可选**：kit 不写 = M1 还是英雄的，和原来一模一样（`air_melee` 只多几次 `has_method`）。自检：`python -I _tasks/trailer/run_hidden.py . _shots/m1_probe --resolution 1280x720 -- --m1-test --touch`
（`_tasks/inherit/batch_ling/m1_selftest.gd`，11 条 `[m1] PASS/FAIL`：不写钩子原样 · 近战表 · 远程表原地出手 · m1_press 接管 / 按住不蓄力 / m1_release · 觉醒换表 / 撤表回英雄觉醒表 · 换回英雄 kit 复原）。
哪几枚换、为什么：`_tasks/inherit/batch_ling/PLAN.md` 第二节的 M1 表；每枚 DESIGN 的「M1」一节。

| 接口（写在传承 kit 里） | 谁调、什么时候 | 返回 / 效果 | 注意 |
|---|---|---|---|
| `m1_chain() -> Array` | `air_melee._m1_sync()`：每帧一次 + 每次出 M1 前（`_consume`） | 招式 id 表（**def.moves 里的**，fruit_layer 已经塞进 `_layer_moves`）：非空 = 顶替英雄的 M1 连段；返回 `[]` = 用英雄的（传承结束 / 状态变了自动回到英雄表，觉醒中 = 英雄觉醒表） | 觉醒版 / 状态版（沧海「珠中」）就返回另一张；表里的招照常走拳脚判定（`dmg` / `aoe` / `launch` / `armor`……，熟练倍率 `_layer_dk` 照乘、连段衰减照算），或 `show` / `proj` 交给 kit；**第一招带 `proj` 或 `root` = 远程 M1**：远处的目标也原地出手、不冲过去、不转「远处按住蓄力」；用 kit 表时**不接**英雄的空中连击 j1~j3 和摇杆派生（顺着 kit 招式的 `next` 走） |
| `m1_press() -> bool` | `air_melee.press_attack`：对波 / 拳劲对拼 / 被擒的连点、接波、弹气弹这些场合**之后**、出连段之前 | `true` = kit 自己做了（不出连段、不进缓冲、**按住也不转蓄力**）；`false` = 照常 | 只想记按键时刻（节拍判定）就返回 false；瞬身反击 / 坠地追击 / 追击这些想留给英雄的，在 kit 里看 `player.air.counter_ready()` 等返回 false |
| `m1_release()` | `air_melee._unhandled_input`：松开「攻」 | — | kit 有这个方法就每次都调（不管上一下是不是 kit 接的） |
| `on_charge_release(k, kind) -> bool`（老接口） | 长按蓄力松手 | `true` = 换掉英雄的蓄力重击 | `kit_inherit` 缺省转给英雄 kit；子类覆盖就是自己的（天羽「剑翎贯日」） |
| `m1_held() -> bool` | kit 自己调（`kit_inherit` 小工具） | 「攻」这会儿是不是按着 | 按住喷火这类在 `_tick` 里轮询 |
| `combat_event "air_hit"` 的 `t / id / dmg` | `air_melee._fx_hit`：每次拳脚打中 | `info.t` 目标、`info.id` 招式、`info.dmg`、`info.layer`（false = 英雄的招） | **没换 M1 的传承**想知道英雄 M1 打中了谁（攒资源 / 吸血）就连这个信号 |
| `air.m1_override() -> bool` | 界面 / 自检 | 现在的 M1 是不是 kit 换过的 | — |

触屏「攻」的字照旧走 `btn_text("attack")`（第十一节）。远端：木偶按姿势名照播（招式的 `seq` 要在自己的姿势包里，名字 `<前缀>_` 打头），画面靠 `_layer_fx` / `_layer_proj` 里 `HeroFx.send`。
PvP：近战表走原来的近身起手前摇（opener）；远程表不走（可读性靠飞行时间）；受击方的连段上限 / 起身保护全照常（伤害都走 `_hit_one` → 命中包）。**持续伤害（喷火、毒雾）带 `chip: true`**：只扣血不打断、不算连段，PvP 里不会锁人。

常见做法：
- **近战换兵器**（紫电双刀、琉璃盾、山印）：`m1_chain` 给一张 3~6 招的表，每招 `seq` / `hit` / `chain` / `dmg` / `pstun` 照镇岳 `zy1~zy4` 的写法（快刀的 `pstun` 要够连上），`fx` 标签画刀光；挡格帧这类在 `hurt_hook` 里看 `player.air.move_id` / `_t`。
- **远程**（天羽翎射、沧海珠弹）：每招 `"proj": "<kind>"` + `"root": true`，`_layer_proj(kind, id, t)` 里放飞行物（`hit_line` 逐帧推进或 `Proj.launch`），`ranged: true`（护体能拨）。
- **按住类**（离火喷火）：`m1_press` 返回 true + 记按下时刻，`_tick` 里 `m1_held()` 就每 0.1 秒一跳（`chip`），`m1_release` 停；点按（< 0.18 秒）出另一发。

## 十三、PvP 实测（2026-12-02 灵阶批量加的；**每一枚都要跑**）

用户 12-02：「做了所有的传承，都要实测 pvp 的表现」。木桩走查不算数 —— 要两个窗口真联机打一遍，**量在挨打的那一边**。

**跑法**（工程根目录；两个隐藏窗口，自检端口隔离 +100、再按标签错开 10×N，几组同时跑不会配错人，不抓鼠标）：
```
python -I _tasks/inherit/pvp/run_inh_pvp.py <传承 id> [--only=e,z,...] [--tag=标签] [--shots] [--gl]
```
打印两边的 `[inhpvp]` 行 + 报错数（SCRIPT ERROR / Lambda capture），写 `_shots/inhpvp_<标签>.md`；日志 `_shots/inhpvp_<标签>_a|b_out.txt / _err.txt`；`--shots` 时 b 每步拍一张 `_shots/preview/inhpvp_<标签>_<步>.jpg`（看远端画面）。
退出码：两边 RESULT 都 PASS 且 0 个 SCRIPT ERROR = 0。一次全剧本约 3~5 分钟。

**怎么工作**：`_tasks/inherit/pvp/inh_pvp.gd`（`pvp_rules_selftest.gd` 的 `--pvp-rules=inh` 分流过来，走擂台联机）——
a 吃这枚传承（满级满觉醒本命），按剧本一步一步：站到 b 的木偶前 `dist` 米 → 出手；b 是真联机的另一个玩家，按剧本站 / 护体 / 闪现 / 横移 / 靠近 / 高飞 / 还手。
两边靠 `_shots/inhpvp/<标签>/a.json、b.json` 对节拍（同一台机器）。b 那一端量：**掉了几个单位**（擂台点数 ÷ 2.4；a 报 PvP 熟练倍率、b 按它和觉醒 ×1.3 折算期望）、硬直（总时长 / 最长连续）、位移 / 被拉近、
**收到了 a 的哪些画面号**（`HeroFx.recv_log`）、a 的木偶身上出现过的状态位（64 / 下标 / 第 14 / 17 / 18 位）和姿势名、护体挡 / 瞬身 / 保护 / 脱身次数、第一下挨在几秒、闪现成没成；a 那一端记放了几招、M1 判定、传承收掉的原因、打空锁、**这一端看到 b 的木偶挪了多远、几秒挪出 3 米**、kit 的 `stat` 计数变化。

**剧本** `_tasks/inherit/<id>/pvp_spec.gd`（只这一个文件，`_tasks/` 不进包）：`const STEPS := [{…}, …]`，字段见 `inh_pvp.gd` 文件头。最少要有：
- 每一招**站着挨**（`expect: "hit"` + `u` 设计单位 + 该有的 `stun` / `disp` / `pull` / `fx`）；
- 每条 DESIGN 里写的**「怎么破」**各一步：闪现（`b: "blink"` + `b_at`）、护体（`b: "guard"` → `block`）、横移（`move`）、高飞（`b_h`）、走出圈（`blink` / `move` 掐时间）；
- 一条**串联**（`do: "seq"`）、觉醒各招（`aw`）、**终结**（`fin`：a 那边要以 finisher 收掉）、外形（`look`）、状态位（`form` / `stealth`）、换了 M1 的看姿势（`pose`）；
- 最后一条**乱打**（`do: "spam"`, `expect: "lock"`）：9 秒里 M1 连按 + 四招冷却一好就放，b 最长连续动不了 ≤ 4.6 秒。
剧本里能写 `a_prep` / `a_check` / `b_check` / `do: "fn"` / `b: "fn"` 这些 static 函数做特殊准备和判定（例：朱砂 `a_prep` 每步补满雷珠）。
范例：`_tasks/inherit/yinhun_ling/pvp_spec.gd`（18 步）、`_tasks/inherit/zhusha_pilidan/pvp_spec.gd`（13 步，带 `a_prep`）。

**2026-12-02 实测得出的规矩**：
- **闪现躲的时机**：b 的闪现按「a 出手后 0.03~0.15 秒」反应；**判定在 a 那一端、按 a 看到的 b 的木偶算**，木偶比 b 本人落后约 0.1~0.2 秒（引魂铃 E：b 0.13 秒闪、a 那一端 0.25 秒才看到他挪出 3 米 → 照样打中；0.03 秒闪 → 躲开）。
  所以 **DESIGN 里写「闪现躲」的招，从出手到判定至少 0.4 秒**（前摇 + 飞行 / 预警圈）；更快的招别写闪现能躲，写护体 / 走位。
- **b 的镜头要对着 a**（`target` 设成 a 的木偶）：不然「横闪」其实是顺着招的方向闪，躲不开 —— 剧本已处理，自己写 b 侧动作时记得。
- **按住护体 0.7 秒没人「起手预告」就会松成聚气**：真人放技能不发 `time_to_hit` 预告（只有近身拳脚发），所以真人对打里一直按着护体等技能，会自己掉成聚气 —— 剧本里 b 的 `guard` 在出手那一刻按、按住时把按下时刻钉在 0.4 秒前（不进瞬身窗口、不松成聚气）。这条是老规则的空子，记在这里，没改。
- 擂台的点数封顶（一下 14 点、连续 26 点、之后每秒 13 点）会压大招：每步开拍前两边的余量清零（剧本已处理）；单步打超过 ~10 单位的（乱打）只看锁不锁、别看伤害。
