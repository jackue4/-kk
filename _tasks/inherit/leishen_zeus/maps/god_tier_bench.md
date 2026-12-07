# 地图：神阶标杆（化龙）+ 生命周期 + 登场 / 觉醒 / 终结演出

给「雷神宙斯」（id `leishen_zeus`，神阶以上）的实现者用。只读调查，2026-12-07，分支 raid-block-world。
所有行号是当天工作区的；带「原样」的代码块是从文件里逐字摘的，带「摘要」的是我读完后压缩的（照着写之前值得对一眼）。

读过的文件：`scripts/fruit_layer.gd`（全）· `scripts/inherit/kit_inherit.gd`（全）· `scripts/kit_base.gd`（全）· `scripts/inherit/inherit_cine.gd`（全）·
`scripts/awaken_cine.gd`（全）· `scripts/heroes/def_dragon.gd`（全）· `scripts/heroes/kit_dragon.gd`（约六成：生命周期 / 登场 / 觉醒 / 终结 / 联机 / 预热）·
`scripts/heroes/dragon_cine.gd`（全）· `scripts/heroes/dragon_rider.gd`（生命周期 / 飞行 / 镜头 / 终结 / 受击）· `scripts/heroes/dragon_body.gd`（接口）·
`scripts/hero_fx.gd`（全）· `scripts/inherit/fozhang/def_fozhang.gd`、`fozhang_look.gd`（全）、`kit_fozhang.gd`、`rulai_palm.gd`（终结相关）·
`scripts/air_melee.gd`（觉醒 / kit_move / 锁）· `scripts/remote_player.gd`（`_dragon_sync`）· `scripts/combat.gd`（1-108）· `scripts/inherit/inherit_defs.gd`（TIERS / fx_range）·
`scripts/inherit/inherit_registry.gd`（全）· `.claude/skills/inherit-forge/references/framework.md`、`quality-bar.md`（全）· `_tasks/vfx/传承特效手册.md`（全）·
`_tasks/inherit/DESIGN.md`（1-277）· `_tasks/inherit/fozhang/DESIGN.md`（全）· `_tasks/inherit/hualong/pvp_report.md`（全）。

---

## 〇、一页结论

1. 传承 = `player` 下的 "Fruit" 节点（`fruit_layer.gd`）把 `player.kit` 换成传承 kit、把 `air._layer_moves` 换成 `def.moves`；15 秒；**觉醒中计时暂停**；结束后虚弱 1.5 秒（不能闪现）+ 冷却 35 秒。
2. 终结技的收尾只有一句：`finish_all()`（`kit_inherit.gd:274`）。它 `end_awaken()` + `_fin_pending = true`，`fruit_layer.tick`（:490）等觉醒真的落下再 `end("finisher")`。
3. `full_dragon` 是通用的「终结形态」锁（谁设：kit 自己，`player.fruit.set("full_dragon", true)`）。它锁掉一切输入（技能、`kit_move`、闪现、护体、蓄力），**并且远端会把人身藏起来**（`remote_player.gd:252-253`）—— 雷神终结技如果人身要留在画面里，就**别设它**（佛掌就没设）。
4. `units(u)` 已经含觉醒 ×1.3（`air_melee._base()` :663）；熟练倍率在 `_hit_one` 里乘（PvP 封顶 +30%）。设计表写「底数」，别自己再乘。化龙终结底数 3.0 → 实测 3.9。
5. 登场演出是通用的 `InheritCine`：`cine_dur` 被夹在 **1.1 ~ 3.0 秒**；演出期间**无敌、动不了、只有本机看得到**；`cine_fx(cine)` 只能读节点的几个量、每帧写 `focus / focus_k`（视线最多挪 0.7 米），镜头不归你。
6. 觉醒演出是通用的 `AwakenCine`（1.55 秒、三张黑白冲击帧），kit 不用写镜头，只要 `def.awake_move` 指一招带 `name`（= 冲击帧题字）的起手招，再写 `_layer_awaken() / _layer_awake_end()`。按槽觉醒：`_aw(i)`；终结技要 4/4 觉醒才出得来。
7. 终结技镜头要自己写一个节点（化龙 `dragon_cine.gd` 465 行 / 佛掌 `rulai_palm.gd` 里自带），由 kit 在三个时刻喊它（蓄势建出来 → `take_off` → `dive` → `split`）。它通过 `cam.cine_xf / cine_fov / cine_k` 拿镜头，用 `AwakenCine.ui_hide / ui_restore` 藏界面，用 `Combat.hitstop(秒, 0.0)` 做冲击帧。
8. 联机不加 RPC：一次性画面 `HeroFx.send(player, kind, pos, dir, roll)` → 远端 `static remote_fx(kind, pos, dir, roll, col)`；持续状态走 `net_bits()` 的第 17 位（形态）/ 第 18 位（隐身）。
9. 名录现在 48 枚、`TIERS` 只有 5 档（凡灵玄天神，`inherit_defs.gd:13`）—— **「神阶以上」在数据里不存在**，`tier_col` 会夹回神阶金色。要么加第 6 档（动一串共用文件），要么名录里仍记 `tier: 4`、演出 / 配色自己给（见第九节和待定问题）。
10. 化龙之所以是神阶：吃下去有巨龙登场、常驻半龙外形 + 龙魂、E 可按住转向、**觉醒 = 整个人换成可操控的 22 米龙（3C 全换、镜头退到 34 米）**、终结技六段分镜两张冲击帧 + 8 米大坑 + 6 连环炸 + 6 条 14 米放射沟。雷神要在这些维度上逐条超过（第十节）。

---

## 一、生命周期：`scripts/fruit_layer.gd`（513 行）

### 1.1 状态量（:27-54）

`hero_kit`（被顶下去的英雄 kit）· `inh_kit`（传承 kit，建一次留着）· `cur_id` · `def` · `active` · `fruit_t`（剩多久）· `cd_t` · `weak_t` ·
`full_dragon`（:36 注释原话：「终结形态进行中（化龙 = 神龙降世；网络位 128）。名字沿用化龙那版，别的传承同样用它」）· `last_end`（上一次结束的原因）·
`lv` · `aw_n`（0..4，觉醒了几个槽，顺序 E→Z→Q→R）· `_unlock[4]` · `_dmg` · `_dmg_pvp` · `_dur_full` · `_cd_full` · `_grace` · `awake_joined` · `trial_on`。

`refresh(id := "")`（:145-156，摘要）：`lv = Store.lv(i)`；`aw_n = Store.aw(i)`；`_unlock[k] = Store.unlock_lv(i, k)`；`_dmg = Store.dmg_mult(i, false)`；
`_dmg_pvp = Store.dmg_mult(i, true)`；`_dur_full = def.dur（缺省 15）+ Store.dur_bonus(i)`；`_cd_full = def.cd（缺省 35）× Store.cd_mult(i)`。
（熟练 Lv20 起 +2 秒、Lv25 起冷却 ×0.9：`framework.md` 第一节。）

### 1.2 查询接口（kit 里通过 `_fr()` 拿到 fruit 后用）

```gdscript
func slot_unlocked(i: int) -> bool      # :159  lv >= _unlock[i]（缺省 1 / 3 / 6 / 10，def.unlock 可改）
func slot_awakened(i: int) -> bool      # :163  aw_n > i
func any_awakened() -> bool             # :167
func dmg_k(pvp := false) -> float       # :176  熟练倍率；pvp = true 用封顶的那一个（+30%）
func pal(key: String, fb := Color(0.45, 0.82, 1.0)) -> Color   # :207  key = base / aw / ui / ui_aw / btn / btn_aw
func awake_move(hero_am: String) -> String   # :220  active 且 aw_n > 0 且 def.awake_move 在 def.moves 里 → 返回它，否则原样返回英雄的
func is_weak() -> bool                  # :512
```

`kit_inherit.gd` 包好的：`_aw(i)`（:70）= `_awake() and fruit.slot_awakened(i) and not slot_locked(i)`；`_look_aw()`（:78）= `_awake() and fruit.any_awakened()`；
`_locked()`（:38）= `fruit.full_dragon`；`slot_locked(i)`（:59）；`pal_col(aw)`（:91）。

### 1.3 能不能吃：`can_eat()`（:272-292，原样见文件）

要点：没在传承中；`player.hero_id != ""` 且有 kit；没死、没倒地、没开大招（`player.ult.active`）；`cd_t <= 0`；没在闪现 / 遁光；
**英雄觉醒中可以吃**，但英雄的 AwakenCine 节点还在时不行（`_awk_cine_on()` :296）；要有本命（`equipped_id()`）；`lv_block() == ""`（按等级 / 品阶开放）；
不在俯冲；在地上只有光遁模式能吃（吃的那一下自己 `enter_air_combat()`）；空战里状态要是 IDLE / GUARD / GATHER / RUSH / DASH 或 ATTACK 且 `_hit_done`。

入口：`player.gd:1009-1012`（动作 "fruit"：PC X / 触屏「果」）。传承中换不了兵器（`player.gd:549`）。

### 1.4 吃：`eat()`（:326-387）—— 回调顺序是定死的

```gdscript
# fruit_layer.gd:339-386（原样，去掉了几行注释）
var k := _kit_for(id, d)                 # 第一次：load(def.kit).new()，name = def.node，set player / inh_id / def，player.add_child(k)
cur_id = id
def = d
refresh(id)
hero_kit = player.kit
if hero_kit != null and is_instance_valid(hero_kit):
    hero_kit.set("_buf_i", -1)
    if hero_kit.has_method("_e_close"):
        hero_kit.call("_e_close")
    if hero_kit.has_method("suspend"):
        hero_kit.call("suspend")
k.set("hero_kit", hero_kit)
k.set("def", d)
for i in 4:
    (k.get("cds") as Array)[i] = 0.0     # 每次吃：四招冷却全清
    (k.get("cds_aw") as Array)[i] = 0.0
k.set("_buf_i", -1)
k.set("_fin_pending", false)
player.kit = k
player.air._layer_moves = d.get("moves", {})
...
active = true
full_dragon = false
fruit_t = _dur_full
_grace = 0.0
weak_t = 0.0
eat_n += 1
var join: bool = player.air.awake_t > 0.0     # 英雄觉醒中吃 = 直接进传承的觉醒状态
awake_joined = join
if "awake_join" in k:
    k.set("awake_join", join)                 # 在 on_fruit_begin 之前告诉 kit
if k.has_method("on_fruit_begin"):
    k.call("on_fruit_begin")
if join and k.has_method("on_awake_join"):
    k.call("on_awake_join")
InheritCine.play(player, id, {"kit": k})      # 登场演出；里面当场调 def.cine_fx 指的 kit 方法
player.melee.combat_event.emit("fruit_begin", {"pos": player.center(), "id": id, "lv": lv, "aw": aw_n, "join": join})
```

顺序：`on_fruit_begin()` → （join 时）`on_awake_join()` → `InheritCine.play()` → 其中 `k.call(cine_fx, node)`。
所以 **登场招（`<前缀>_eat`）是 kit 在 `on_fruit_begin` 里自己 `kit_move` 起的，InheritCine 只是认它**（`_pose_start` :232）。

### 1.5 每帧：`tick(dt)`（:464-500，原样见文件）

- 冷却只在不活跃时走（:466）；虚弱一直走（:467）。
- 替英雄 kit tick（:475）—— 英雄的冷却照转。
- `player.dead` → `end("dead")`；`is_downed()` → `end("downed")`；`st == FLY / DIVE` → `end("left_air")`。**落地不算离开空战。**
- 终结收尾（:490）：`inh_kit._fin_pending and not awake and not a._awake_was` → `end("finisher")`。
- **`if not awake: fruit_t -= dt`**（:493-494）：觉醒中传承计时暂停。
- 到点（:495-500）：正在放传承招且判定还没出（`not a._hit_done`）就最多再等 1 秒（`_grace`），然后 `end("time")`。

合起来的最长时间线：吃（15 秒，Lv20 起 17）→ 中途觉醒（`AWAKE_DUR` 14 秒，`air_melee.gd:93`；觉醒演出的 1.55 秒另加，:5100）→ 觉醒落下后把剩下的传承时间走完 → 结束。
放了终结技 = 觉醒和传承一起收。

### 1.6 结束：`end(reason := "")`（:391-424）

原因：`time / finisher / dead / downed / hero / left_air / reset / respawn`。

```gdscript
# :397-419（原样）
var a = player.air if _air_ok() else null
if a != null:
    if a.state == a.A.ATTACK and (a._layer_moves as Dictionary).has(str(a.move_id)):
        a._to_idle()                       # 正在放传承招：掐掉
    a._layer_moves = {}
full_dragon = false
if inh_kit != null and is_instance_valid(inh_kit):
    if inh_kit.has_method("on_fruit_end"):
        inh_kit.call("on_fruit_end")       # 这里 last_end 已经是这次的原因了
    inh_kit.set("_buf_i", -1)
    inh_kit.set("_fin_pending", false)
if hero_kit != null and is_instance_valid(hero_kit):
    player.kit = hero_kit
hero_kit = null
fruit_t = 0.0
if reason == "reset":
    weak_t = 0.0
    cd_t = 0.0
    cur_id = ""
else:
    weak_t = float(def.get("weak", 1.5))
    cd_t = _cd_full
```

谁调：`fruit_layer.tick`（time / finisher / dead / downed / left_air）· `player.gd:462`（换英雄 → "hero"）· `player.gd:763`（`set_downed` → "downed"）·
`player.gd:269-270`（复活 → `reset()`）· `player.gd:1166-1168`（`force_ground(keep_fruit := false)` → `reset()`）·
`hub_hall.gd:1438` / `main.gd:730` / `raid_manager.gd:1179`（"respawn"）。调用方都是 `fruit.call("end", …)`，grep `fruit.end(` 搜不到。

虚弱的效果：`air_melee.can_blink()`（:465-479）在 `fruit.weak_t > 0`、`_fruit_lock()`、`kit.blink_locked()` 为真时返回 false。

### 1.7 联机状态位：`net_bits()`（:231-245，原样）

```gdscript
func net_bits() -> int:
    if not active:
        return 0
    var f := 64
    if full_dragon:
        f |= 128
    var idx := Defs.index_of(cur_id)
    if idx >= 0 and idx < 63:
        f |= ((idx + 1) & 63) << 8
    if aw_n > 0 and _air_ok() and player.air.awake_t > 0.0:
        f |= 1 << 14
    if inh_kit != null and is_instance_valid(inh_kit) and inh_kit.has_method("net_bits"):
        f |= int(inh_kit.call("net_bits"))
    return f
```

| 位 | 含义 | 谁设 | 远端（`remote_player._dragon_sync` :219-295）怎么用 |
|---|---|---|---|
| 8 / 16 / 32 | 被打飞 / 倒地 / 觉醒中 | `air_melee.pvp_flags()` :721-735 | — |
| 64 | 传承中 | fruit_layer | 起：`look.attach_half(hero, aw)`；落：`look.detach_half(hero, 0.25)` |
| 128 | 终结形态（`full_dragon`） | kit | **起：`hero.visible = false`**；look 有 `make_serpent` 才另建一条龙；落：`hero.visible = true` |
| 8~13（6 位） | 名录下标 + 1（`idx < 63`） | fruit_layer | `_dbody(code)` 找这枚的 `def.look` 脚本；0 = 老版本当化龙 |
| 14 | 外形转觉醒配色 | fruit_layer（`aw_n > 0` 且觉醒中） | `look.set_half_aw(hero, aw)` |
| 15 / 16 | 化龙专用：驭龙 / 缩回（`RIDE_BIT` / `SHRINK_BIT`） | `dragon_rider.net_bits()` :292 | 龙的长度 / 缩回动画 |
| 17 | 通用「形态」位（`kit_inherit.FORM_FLAG`） | kit 的 `net_bits()` | `look.set_form(hero, on, aw)` |
| 18 | 隐身（`STEALTH_FLAG`） | kit 的 `net_bits()` | 4.5 米外淡没、索敌 / 锁定跳过（`framework.md` 第十一节） |

### 1.8 `full_dragon` 到底锁什么

- `kit_inherit.press()`（:176-177）直接 return；`tick` 里的输入缓冲被清（:247）。
- `air_melee._fruit_lock()`（:955-956）= `fruit.full_dragon or riding()`：挡 `press_attack`（:971）、闪现（:468）、护体 / 擒拿 / 蓄力等（:1164、:1830、:2068、:2118、:2248、:2909）、**`kit_move`**（:5177）。
- 远端人身隐藏（上表 128）。
- `fruit_layer.end()` / `reset()` 会清它；kit 的中断路径也要自己清（化龙 `_sl_abort` :2534-2538）。

### 对雷神意味着什么（生命周期）

- **每次吃四招冷却都是 0、觉醒时觉醒槽冷却清零**（`kit_base.on_awaken`）：别把「开场 15 秒内只能放一轮」当成平衡手段，冷却本身就短（化龙 7~14 秒）。
- **虚弱 1.5 秒不能闪现**：雷神的身份是「闪现 + 残影」，传承一收立刻哑火 1.5 秒 —— 这是标杆规矩（`dur / cd / weak` = 15 / 35 / 1.5「别随便改」），终结技收尾的站位要考虑到（化龙把人摆在坑边 2.5 米外、面朝坑）。
- **`_gen` 在吃和结束时各 +1**：残影、插着的雷矛、延时落雷这些「留在场上的东西」的回调一律认 `_gen`，传承一收它们就不再判伤害（画面可以自己淡掉）。想让东西活过传承结束（化龙的飞龙），在 `on_fruit_end` 里看 `player.fruit.get("last_end")` 是不是 `time / finisher`（`kit_dragon.gd:504-507`）。
- **`left_air` 会收传承**：转光遁赶路（FLY）/ 俯冲（DIVE）= 结束。雷神的冲刺、踢飞后撤、子弹时间都必须留在 `St.AIR` 里做（`drive_move` 或招式位移），别借光遁。
- **倒地（`set_downed`）直接收传承**：被对面一套打倒 = 传承没了。高品阶不等于不会被打断 —— 这是已有的克制手段，别用霸体 / 无敌把它抹掉。
- **第 128 位会把远端人身藏起来**：见结论 3。雷神若要「化身雷霆」的终结，这正好能用；若终结时人要站着掷雷，就照佛掌：不设 `full_dragon`，靠招式自带 `root + armor` + `player.set_invuln()` + kit 自己拒招。
- **名录下标 6 位够用**：现在 48 枚，雷神是第 49 枚（下标 48），`idx < 63` 还有余量。画面号段 `fx_range` = `[1000 + 30 × 下标, +29]`（`inherit_defs.gd:379-386`），一枚最多 30 种画面号。
- **法诀武器下没有觉醒**：`air_melee.can_awaken()`（:5140）在 `player.fajue_mode()` 时返回 false。传承中换不了兵器，所以**拿着法诀吃雷神 = 这一轮觉醒不了、终结技出不来**（没验证法诀模式能不能吃、M1 钩子走不走，见待定问题）。

---

## 二、传承 kit 基类：`scripts/inherit/kit_inherit.gd`（415 行）→ `scripts/kit_base.gd`（356 行）

### 2.1 必写 / 常用回调

```gdscript
func _cast(i: int, aw: bool) -> bool                 # 第 i 个技能（0..3 = E Z Q R）出手；false = 进 0.3 秒输入缓冲
func _layer_fx(tag: String, phase: String, id: String, data: Dictionary) -> void   # 招式的 fx 标签；phase = "start" / "hit"
func _layer_proj(kind: String, move_id: String, t: Node3D) -> void                 # 招式的 proj：判定那一下交给 kit
func _tick(dt: float) -> void
func _layer_awaken() -> void
func _layer_awake_end() -> void
func on_fruit_begin() -> void      # 记得 super（_gen += 1、_fin_pending = false）
func on_fruit_end() -> void        # 记得 super（_gen += 1）
func on_awake_join() -> void       # 英雄觉醒中吃；父类 = super.on_awaken() + _layer_awaken()
static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void
static func warm(holder: Node3D, at: Vector3, right: Vector3) -> void
static func warm_nodes() -> Array
```

`press(i)`（:176-190，原样）：

```gdscript
func press(i: int) -> void:
    if player.dead or player.is_downed() or player.ult.active or _locked():
        return
    if slot_locked(i):
        _deny_locked(i)
        return
    if not _pay(i) or not _air():
        return
    var aw := _aw(i)
    if _cast(i, aw):
        _commit(i, aw)
        _buf_i = -1
    else:
        _buf_i = i
        _buf_t = BUFFER
```

`_commit(i, aw)`（:163-173）：扣灵力、记冷却（`cds_aw[i]` 或 `cds[i]`）、发 `combat_event "air_skill"`。段数制 / 按住类技能要覆盖 `press / release / _commit`（化龙 E :316-373、佛掌 E）。

### 2.2 伤害：`_hit_one`（:257-268，原样）+ `finish_all`（:274-276，原样）

```gdscript
func _hit_one(e: Node3D, info: Dictionary) -> int:
    info["inh"] = true      # 传承打的：对方被打飞砸地 / 撞墙只算 air_melee.CRASH_INH
    var f := _fr()
    if f == null:
        return super._hit_one(e, info)
    var k := float(f.call("dmg_k", bool(player.air._pvp(e)) or (is_instance_valid(e) and e.has_meta("inh_pvp_cap"))))
    if absf(k - 1.0) < 1e-4:
        return super._hit_one(e, info)
    var one := info.duplicate()
    one["dmg"] = float(one.get("dmg", 0.0)) * k
    return super._hit_one(e, one)

func finish_all() -> void:
    player.air.end_awaken()
    _fin_pending = true
```

`kit_base` 给的（摘要，签名照原样）：
`near_target(r)` · `aim_dir(t)` · `hit_area(center, radius, info, skip := []) -> int` · `hit_line(from, dir, length, width, info, skip := []) -> int` ·
`_hit_one(e, info)`（缺省 stun 0.6、kb 6，调 `e.air_hit(player, info)`）· `blast(pos, radius, power := 1.0, dir := Vector3.ZERO)`（注释：「power 1 = 普通重手，1.5 以上 = 大招」）·
`trench(from, to, width, power := 1.0)` · `floor_y(p)` · `alt()` · **`units(u)` = `player.air._base() * u`（注释：「已含觉醒加成」）** · `_awake()` = `player.air.awake_t > 0.0`。

`air_melee._base()`（:663-664）= `realm["dmg"] * (AWAKE_DMG if awake_t > 0 else 1.0)`，`AWAKE_DMG := 1.3`（:94）。
换了 M1 的招（走拳脚判定的 layer 招）由 `air_melee._layer_dk(t)`（:668-671）乘 `fruit.dmg_k`。

### 2.3 3C / M1 钩子（本图不展开，只列存在，详见 `framework.md` 第十一、十二节）

`drive_move(dt, want) -> Variant` · `jump_press() -> bool` · `blink_press() -> bool` · `cam_req() -> Dictionary` · `btn_text(id) / btn_act(id) / btn_ring(id)` ·
`net_bits()` · `move_k()` · `blink_locked()` · `attack_locked()` · `hurt_hook(src, info) -> Dictionary` · `skill_charges(i) -> Vector2i` · `steer_input(i, x)` ·
`m1_chain() -> Array` · `m1_press() -> bool` · `m1_release()` · `on_charge_release(k, kind) -> bool` · `m1_held() -> bool`。
小工具：`stick()`（:365）· `stick_dir(flat := true)`（:370）· `land_now(force := false)`（:377）· `static ghost_alpha(root, a)`（:387）。
**子类别再定义同名的常量 / 函数**：`stick` `stick_dir` `land_now` `ghost_alpha` `FORM_FLAG` `STEALTH_FLAG`。

---

## 三、登场演出：`scripts/inherit/inherit_cine.gd`（735 行）

### 3.1 入口和 def 选项

```gdscript
static func play(pl: Node, id: String, opts := {}) -> Node    # :113  返回演出节点（挂 player 下，名 InheritCine）；没演返回 null
static func node_of(pl: Node) -> Node                          # :149
static func is_playing(pl: Node) -> bool                       # :159
static func abort(pl: Node) -> void                            # :164
static func warm(holder: Node, titles: Array = []) -> void     # :685  kit 的 warm 里调：InheritCine.warm(holder, [传承名])
signal finished(reason: String)                                 # :47   done / cut / dead / left_air / ended / taken / abort
```

常量：`DUR 1.6`、`T_IN 0.3`、`T_OUT 0.4`、`BAR 0.065`（黑边）、`FOCUS_MAX 0.7`、`GENERIC_POSE "dr_eat"`、
`CAM := {"dist": 3.1, "yaw": 22.0, "up": -0.3, "look_up": 0.7, "fov": 52.0, "shift": 9.0, "drift": 5.0, "push": 0.07, "roll": 2.5}`（:40）。
题字在 CanvasLayer 29（漫画帧在 30）；`process_priority = 20`。

`_ready()` 里怎么读 def（:182-192，原样）：

```gdscript
title = str(_opts.get("title", def.get("cine_title", entry.get("name", def.get("name", "")))))
sub = str(_opts.get("sub", def.get("cine_sub", "传承")))
var cv: Variant = _opts.get("col", def.get("cine_col", null))
col = cv if cv is Color else (Defs.tier_col(int(entry.get("tier", 4))) if not entry.is_empty() else Color(1.0, 0.76, 0.18))
dur = clampf(float(_opts.get("dur", def.get("cine_dur", DUR))), T_IN + T_OUT + 0.4, 3.0)
_t_out = dur - T_OUT - 0.02
_cp = CAM.duplicate()
for src: Variant in [def.get("cine_cam"), _opts.get("cam")]:
    if src is Dictionary:
        for key: Variant in (src as Dictionary).keys():
            _cp[key] = (src as Dictionary)[key]
```

| def 键 | 效果 | 缺省 |
|---|---|---|
| `cine_title` | 右侧毛笔大字 | 名录名 |
| `cine_sub` | 朱印小字 | 「传承」 |
| `cine_col` | 题字 / 墨溅 / 金粉的主色 | 品阶色 `Defs.tier_col(tier)`（神阶 `Color(1.0, 0.76, 0.18)`） |
| `cine_dur` | 总时长，**夹在 1.1 ~ 3.0 秒** | 1.6 |
| `cine_pose` | 架势用 def.moves 里的哪一招 | 空 = 认 kit 在 `on_fruit_begin` 起的招；都没有 = 通用握拳挺胸 |
| `cine_fx` | kit 上的方法名，`func(cine: Node) -> void`，`play` 里当场调一次；没演时参数是 `null` | 空 |
| `cine_cam` | 覆盖 `CAM` 的键 | — |

化龙：`cine_dur 1.7`、`cine_fx "intro_cine"`、`cine_cam {"look_up": 0.8, "fov": 55.0}`；佛掌：`1.6`、`"intro_cine"`、`{"look_up": 0.7, "fov": 55.0}`。

### 3.2 `cine_fx(cine)` 能拿到 / 能做什么

节点上可读的（:61-67）：`cam_ok`（特写机位摆得下）· `face_dir`（人面朝哪）· `front_dir`（人 → 镜头的水平方向）· `t` · `phase`（0 进 · 1 停 · 2 出 · 3 收了）· `dur` · `title` · `col`。
**可写的只有两个**：`focus: Vector3`（视线往这儿偏）+ `focus_k`（0…0.6，最多把视线挪 `FOCUS_MAX` 0.7 米）。镜头位置、时长、题字都不归你。
要自己的机位：只能在 `cam_ok == false` / `cine == null`（没演）时，按「别人没占」的规矩自己写 `cine_k`（化龙 `_intro_cam` :910-943，上限 `INTRO_CAM 0.7`）。

化龙的写法（`kit_dragon.gd:786-809`，原样节选）：

```gdscript
func intro_cine(cine: Node) -> void:
    if not _fruit_on() or (_rider != null and is_instance_valid(_rider)):
        return
    _intro_begin(cine)

func _intro_begin(cine: Node = null) -> void:
    _intro_abort(false)
    var c := player.center()
    var front := cine != null and is_instance_valid(cine) and bool(cine.get("cam_ok"))
    _cine_wr = weakref(cine) if front else null
    var cf := player.cam.flat_forward() if player.cam != null else _flat(player.air._fwd())
    if front:
        cf = -(cine.get("front_dir") as Vector3)      # 特写镜头往人看的方向：龙在人身后（镜头那边看过去越过人的肩头）
    ...
    var lock := INTRO_ROAR + 0.05
    player.set_invuln(maxf(player.invuln_left(), lock))
    player.air._iframe = maxf(float(player.air._iframe), lock)
    HeroFx.send(player, FX_INTRO, c, cf, 1.0 if front else 0.0)
```

每帧偏视线（:947-959，原样）：

```gdscript
func _intro_focus(t: float) -> void:
    var cv: Variant = _cine_wr.get_ref() if _cine_wr != null else null
    if cv == null or not is_instance_valid(cv):
        return
    var cine := cv as Node
    ...
    var k := smoothstep(0.15, INTRO_RISE, t) * 0.6 + smoothstep(INTRO_RISE, INTRO_RISE + 0.2, t) * 0.3
    k *= 1.0 - smoothstep(INTRO_ROAR - 0.05, INTRO_ROAR + 0.2, t)
    cine.set("focus", _head(sv as Node3D))
    cine.set("focus_k", k)
```

### 3.3 演出期间玩家能不能动 / PvP 里会不会挨打

- **只有本机主角演**（`_is_local` :170：在 "player" 组、有 `cam`、有 `air`）；别人只看到架势 + kit 的 `remote_fx`。
- **无敌**到出镜（:215-217）：`lock = _t_out + 0.05`（= `dur - 0.37`）；`player.set_invuln(max(...))` + `air._iframe`。
- **动不了**：架势是一招 `root + armor` 的 layer 招（化龙 `dr_eat`：`hit 0.3, cancel 1.17, end 1.2, show, root, armor, fx "eat"`）。kit 的 `_cast` 要在架势期间拒招（化龙 `_intro_pose()` :780，`_cast` :283 开头就查），按键进输入缓冲。
- **闪现能打断**：架势被闪现掐掉 → 演出 "cut" → `player.set_invuln(0.0)`、`air._iframe = min(_iframe, 0.15)`（:282-286）。kit 自己的登场特效也要跟着快进收尾（化龙 `_intro_tick` :849-854 同样收无敌）。
- 被切的其他原因（`_cut_reason` :294-307）：死了 / 离开空战 / 开了大招 / **AwakenCine 开始了**（"taken"）/ 传承结束了（"ended"）。
- 界面：`AwakenCine.ui_hide(get_tree())` 藏、出镜一半时还；试剑台的择境门（`hall_portal`）演出期间藏掉（:219-224）。
- 机位摆不下（贴墙）→ `cam_ok = false`，只题字、镜头不动。
- `--no-inh-cine` 关掉演出（`cine_fx` 仍被调，参数 `null`）。

### 对雷神意味着什么（登场）

- **3 秒硬顶**：要比化龙（1.7 秒）更隆重，只能在 ≤ 3.0 秒里塞更多层次，不能靠拉长。PvP 里登场 = 一段白给的无敌 + 对面可以趁机走位，建议 2.0 ~ 2.4 秒。
- **`cine_col` / `cine_sub` 必须自己给**：不给就是神阶金色 + 「传承」两个字，看不出「神阶以上」。
- **大件放人身后（特写镜头的对面）**：用 `-(cine.front_dir)`；化龙的经验值是轴在人身后 7.5 米、龙头停在身后 5 米 / 高 6.2 米（`INTRO_F_AX / INTRO_F_BACK / INTRO_F_UP`）—— 特写机位低、往上看，再高就出画。
- **没演的那条路也要好看**：远端、`--no-inh-cine`、机位摆不下都走「没有特写」的分支；化龙为此留了整套「身后镜头」参数（`INTRO_FWD 7.0` = 轴在人前方 7 米）。雷神的登场特效要按 `front` 真假各摆一套位置。
- **英雄觉醒中吃（join）**是另一条登场路径：`awake_join == true` 时 `on_fruit_begin` 之后马上 `on_awake_join()`，登场特写里就该是觉醒形态；觉醒剩多久照旧，演出那段要 kit 自己把觉醒时间补回来（化龙在 `dragon_rider` 的 join 里补）。

---

## 四、觉醒

### 4.1 英雄觉醒的主流程：`air_melee._awaken()`（:5077-5108，原样）

```gdscript
func _awaken() -> void:
    awaken = 0.0
    awake_t = _awake_dur
    _awake_fx_start()
    _to_idle()
    var am := str(player.hero_def.get("awake_move", ""))
    if player.fruit != null and bool(player.fruit.get("active")):
        am = str(player.fruit.call("awake_move", am))        # 传承有槽觉醒了才换成 def.awake_move
    var has_move := am != "" and (_hero_moves.has(am) or _layer_moves.has(am)) and state == A.IDLE
    var cine := has_move and AwakenCine.enabled and DisplayServer.get_name() != "headless"
    player.melee.combat_event.emit("air_awaken", {"cine": cine})
    if player.kit != null and player.kit.has_method("on_awaken"):
        player.kit.call("on_awaken")                         # → kit_inherit.on_awaken → _layer_awaken()
    if has_move:
        _iframe = maxf(_iframe, (AwakenCine.TOTAL + 0.15) if cine else 0.7)
        _start_move(am)
        _rooted = true
    if not cine:
        _awaken_burst()
        return
    awake_t += AwakenCine.TOTAL                              # 演出那 1.55 秒不算觉醒时长
    Sfx.play("awaken", -2.0, 1.0)
    var ac: Node = AwakenCine.new()
    ac.set("player", player)
    ac.set("air", self)
    ac.set("title", str(_mv(am).get("name", "觉醒")))        # 冲击帧上的竖排题字 = 起手招的 name
    ac.set("col", _col())
    ac.set("on_burst", Callable(self, "_awaken_burst").bind(true))
    player.add_child(ac)
```

- `AWAKE_DUR := 14.0`（:93）；英雄 def 的 `awake_dur` 可改（:374）。
- `_awaken_burst(from_cine := false)`（:5112-5133）：`QiFx.burst` + 7 米内 `{"dmg": _base() * 0.5, "kb": 18.0, "stun": 0.8, "heavy": true}`；有演出时在「放开」那一拍才震。
- `can_awaken()`（:5137-5144）：`Unl.has("awaken")`、**不在法诀模式**、`awaken >= 100`、没在觉醒 / 大招 / 闪现、状态同 `can_eat`。
- `end_awaken()`（:5157-5159）：`awake_t = 0.001`（下一帧落下）。
- `air.tick`（:3067-3073）：觉醒落下那一帧调 `player.kit.on_awake_end()`；`_m1_sync()`（:3074）每帧按 kit 的 `m1_chain()` 换 M1 表。

### 4.2 传承这一侧（`kit_inherit.gd:309-330`，原样）

```gdscript
func on_awaken() -> void:
    super.on_awaken()                 # kit_base：觉醒槽冷却清零
    if _hero_ok() and hero_kit.has_method("on_awaken"):
        hero_kit.call("on_awaken")
    _layer_awaken()

func on_awake_end() -> void:
    if _hero_ok() and hero_kit.has_method("on_awake_end"):
        hero_kit.call("on_awake_end")
    _layer_awake_end()

var awake_join := false

func on_awake_join() -> void:
    super.on_awaken()
    _layer_awaken()
```

- **按槽觉醒**：`_aw(i)` 为真的槽出觉醒版，其余照旧普通版。觉醒顺序 E→Z→Q→R，所以 **R 觉醒（终结技）只有 4/4 才有**；`aw_n == 0` 时传承中觉醒 = 英雄自己的觉醒招 + 外形不变。
- 外形换色看 `_look_aw()`；远端看第 14 位。
- 化龙的 `_layer_awaken()`（`kit_dragon.gd:1186-1206`，原样见上文摘录的文件）做四件事：清觉醒 / 驭龙的能量池 → `_aw_look = _look_aw()` → **`_primer_make()`（把终结技要用的 16 米实体金龙先以 alpha 0.004 建好，让着色器在 AwakenCine 的 1.55 秒里编译完）** → `_ride_start()`（建驭龙控制器）→ 外形 `set_half_aw` → 藏择境门。
- `_layer_awake_end()`（:1209-1223）：驭龙缩回、预建的龙丢掉、外形换回。

### 4.3 觉醒演出：`scripts/awaken_cine.gd`（472 行）

常量（:23-29）：`BUILD_MAX 0.9`（蓄势最多这么久）· `BUILD_SLOW 0.5`（蓄势时本机战斗时钟放慢到一半，`Combat.slowmo(BUILD_SLOW, 0.55, 0.1)` :87）·
`FRAMES [0.11, 0.07, 0.13]`（三张冲击帧）· `RELEASE 0.62` · `BAR 0.085` · `TOTAL 1.55`。

三段：0 蓄势（低机位近景）→ 1 三张冲击帧（`Combat.clear_hitstop(); Combat.hitstop(三帧之和, 0.0)`；人的剪影走 SubViewport，渲染层第 11 位）→ 2 放开（调 `on_burst`，镜头回到背后高处的全景再混回）。
着色器 `shaders/manga_frame.gdshader` 的参数：`k, invert, lines, seed, center, aspect, bars, sil, mask_tex`。

别的演出复用它的静态工具：

```gdscript
static func ui_hide(tree: SceneTree) -> Array      # :105  返回被藏的节点表
static func ui_restore(hidden: Array) -> void      # :134
static func hide_node(nd: Node) -> bool            # :143  按计数藏场景大件（择境门）
static func show_node(nd: Node) -> void            # :155
static func _xf(eye: Vector3, look: Vector3, roll: float) -> Transform3D   # :322
static func warm(player: Player, holder: Node) -> void                     # :184
# 静态量：AwakenCine.enabled（--no-awk-cine 关）、AwakenCine.played（演过几次；InheritCine 靠它知道「觉醒演出开始了」）、AwakenCine.TOTAL
```

### 对雷神意味着什么（觉醒）

- 觉醒演出**不用自己写镜头**：给 `def.awake_move` 一招（`aw: true`、有 `name`、`fx` 标签、`end ≈ 0.8`），在 `_layer_fx(tag, "start" / "hit", …)` 里放收气和爆开即可。题字就是那招的 `name`（化龙「龙魂」）。
- 觉醒期间传承计时暂停 + 14 秒 → **觉醒才是传承的主舞台**。化龙把觉醒做成了整套换操控（驭龙）；雷神的觉醒如果只是换色 + 数值，就输给神阶了。
- **觉醒那 1.55 秒是白给的预编译窗口**：终结技 / 觉醒形态要用的重节点、新着色器在 `_layer_awaken()` 里先建一份看不见的（`_primer_make` 的做法），否则第一次放终结技会卡一下。
- 两条进觉醒的路都要通：`on_awaken()`（先吃后觉醒）和 `on_awake_join()`（先觉醒后吃）。化龙在 `on_awake_join` 里用一个临时旗标（`_join_ride`）让 `_layer_awaken` 知道是哪条路。
- 冲击帧是用户点名要的（「觉醒的时候没有镜头表现，也没有视觉冲击感很强的黑白漫画风画面」），**只许觉醒 / 终结 / 登场用**；平时招式不许全屏黑白闪、不切特写、不慢放（记忆里两条规矩；雷神 M1 第 2、5 段的运镜和子弹时间是用户这次点名的例外，见第九节）。

---

## 五、终结技

### 5.1 化龙「神龙降世」：从按下到 `finish_all`

招式（`def_dragon.gd`，原样）：
`"dr_ar": {"aw": true, "name": "神龙降世", "seq": "dr_ar", "hit": 0.42, "chain": 99.0, "cancel": 99.0, "end": 3.4, "next": "", "dmg": 0.0, …, "proj": "shenlong", "root": true, "armor": true, "fx": "shenlong"}`
技能表里 R：`cd 14`、`awake_cd 3`、`"finisher": true`。常量（`kit_dragon.gd:69-76`）：`SL_R 9.0`、`SL_DMG 3.0`、`SL_LEN 16.0`、`SL_COIL 1.4`、`SL_DIVE 0.62`、`SL_RISE 13.0`、`SL_RAD 5.5`、`SL_TURNS 2.0`。

| 时刻（约） | 谁 | 做什么 | 出处 |
|---|---|---|---|
| 0.00 | `_cast(3, true)` | `air.kit_move("dr_ar" if aw else "dr_r", air.pick_target(), false, true)`；驭龙中则转给 `_rider.call("cast", i, aw)` | `kit_dragon.gd:283-312` |
| 0.00 | `_layer_fx("shenlong", "start")` → `_shenlong_charge()` | 贴地两圈收气（`QiFx.wave(g + UP*0.15, 9.0, GOLD, 0.4, true, 0.03)`、`CgFx.ring_warp(g + UP*0.2, UP, 5.0, GOLD, 0.4, 0.025)`）、`player.hero.set_glow(0.1, GOLD)`、`cam.push_in(0.1)`、`_awk_cine_cut()`（把还在放的 AwakenCine 收掉）、**建 DragonCine 节点**（蓄势机位） | :2369-2396 |
| 0.42（招式 hit） | `_layer_proj("shenlong")` → `_shenlong(t)` | **`fr.set("full_dragon", true)`**；`total := SL_COIL + SL_DIVE + 1.0`（3.02 秒）→ `player.set_invuln(total)` + `air._iframe`；`_primer_take()` 拿预建的金龙；`player.hero.visible = false`；`_sl = {…, "gen": _gen, …}`；脚下 `_wreck(g + UP*0.2, 3.2, 1.1, UP)` + 石环；`HeroFx.send(player, FX_TAKEOFF, c0, UP, 0.0)`；`_cine.call("take_off", s, coil_c, coil_c + UP * SL_RISE)`（→ 第一张黑白冲击帧 0.12 秒）；`cam.fov_punch(10.0); cam.add_trauma(0.45)` | :2410-2453 |
| 0.42 ~ 1.82 | `_sl_tick` ph 0 | 用 `Combat.cdt(dt)` 推进（冲击帧里龙也定住）；盘两圈上升 13 米；每 0.7 秒一圈立着的 `CgFx.ring_warp(head, 切向, 3.5, GOLD, 0.4, 0.018)`；每帧 `player.global_position = head - UP * 0.95; player.velocity = ZERO`（人贴在龙头上，镜头和联机位置跟着） | :2457-2496、:2519-2520 |
| 1.82 | ph 0 → 1 | 重新算落点 `_sl_ground(tg)`（锁着的目标脚下；没有 = 前方 14 米地面）；`_cine.call("dive", ground)`；朝落点一声龙吟；`cam.add_trauma(0.3)` | :2481-2496 |
| 1.82 ~ 2.44 | ph 1 | 三次贝塞尔俯冲（先往上一翻再扎下去） | :2497-2512 |
| 2.44 | `_sl_land(ground)` | 见下面原样代码 | :2542-2629 |
| 2.44 ~ 约 3.8 | DragonCine | 反白冲击帧 + 竖排题字 0.16 秒 → 彩色停 0.42 秒看坑 → 0.75 秒混回 | `dragon_cine.gd` |
| 下一两帧 | `fruit_layer.tick` | `_fin_pending` 且觉醒已落 → `end("finisher")` → `on_fruit_end()` → 虚弱 + 冷却 | `fruit_layer.gd:490` |

`_sl_land` 的要害（:2547-2629，原样节选）：

```gdscript
var info := {"dmg": units(SL_DMG), "kb": 40.0, "stun": 1.3, "launch": "up", "heavy": true, "brk": true, "ranged": true, "dragon": true}
...
var n := hit_area(ground + Vector3.UP * 1.0, SL_R, info, skip) + gn
...
HeroFx.send(player, FX_DIVE, ground, Vector3.DOWN, 1.3)
_wreck(ground + Vector3.UP * 0.2, 8.0, 2.5, Vector3.DOWN)
# 一圈连环炸（一个个错开冒）+ 放射沟
var rn := 4 if Vfx.lite else 6
var a0 := randf() * TAU
for k in rn:
    var a := a0 + TAU * float(k) / float(rn)
    var p := ground + Vector3(cos(a), 0.0, sin(a)) * 5.5
    var tw := player.create_tween()
    tw.tween_interval(0.05 + 0.055 * float(k))
    tw.tween_callback(func() -> void:
        if is_instance_valid(player):
            _wreck(Vector3(p.x, floor_y(p) + 0.2, p.z), 3.4, 1.6, Vector3.DOWN)
            ...)
for k in rn:
    var f := Basis(Vector3.UP, a0 + TAU * (float(k) + 0.5) / float(rn)) * Vector3.FORWARD
    _plow(ground + f * 3.0, ground + f * 14.0, 1.8, 1.2, 6.0)
...
if _cine != null and is_instance_valid(_cine) and _cine.has_method("split"):
    _cine.call("split")
else:
    Combat.hitstop(0.14)
var cam := player.cam
cam.slam(1.5)
cam.fov_punch(14.0)
cam.add_trauma(0.8)
cam.impact(0.5)
...
# 收：人身在坑边现出来（悬在坑上方一点）
var at := ground + back * 2.5
at.y = maxf(floor_y(at), ground.y) + 1.4
player.global_position = at
player.velocity = Vector3.ZERO
player.air.face_yaw = atan2(back.x, back.z)      # 面朝坑
if player.hero != null:
    player.hero.visible = true
Vfx.body_ghost(player.visual, Color.WHITE.lerp(GOLD, 0.4), 0.6, 0.3)
var fr: Node = player.fruit
if fr != null:
    fr.set("full_dragon", false)
finish_all()
if player.air.state == player.air.A.ATTACK and _is_layer(str(player.air.move_id)):
    player.air._to_idle()
```

破坏封装（`kit_dragon.gd:260-277`）：`_wreck(pos, r, power, dir := Vector3.ZERO)` = `blast` + 离地不高时在正下方再补一个；`_plow(a, b, width, power, max_h := 4.5) -> bool` = 两头贴地的 `trench`。

中断（`_sl_abort` :2524-2538）：放开嘴里的人、龙淡掉、`full_dragon = false`、`hero.visible = true`；`_sl_tick` 开头查 `int(_sl["gen"]) != _gen or player.dead`；`on_fruit_end` 里也会调，并把半路的镜头节点 `queue_free`（:509-513）。

### 5.2 分镜节点：`scripts/heroes/dragon_cine.gd`（465 行）

只给放招的本机看。kit 在三个时刻喊它：

```gdscript
# 建（蓄势开始；AwakenCine.enabled 且不是 headless 才建）—— kit_dragon.gd:2390-2396 原样
(n as Node).set("player", player)
(n as Node).set("kit", self)
(n as Node).set("target_pos", player.center() + player.air._fwd() * 10.0)
add_child(n as Node)

func take_off(serp: Node3D, coil_c: Vector3, top: Vector3) -> void    # :128  → Combat.hitstop(CUT_FRAME, 0.0)
func dive(ground: Vector3) -> void                                     # :142
func split() -> void                                                   # :149  → Combat.hitstop(SPLIT_FRAME, 0.0)
```

常量（:17-23）：`BAR 0.09` · `CUT_FRAME 0.12` · `SPLIT_FRAME 0.16` · `HOLD 0.42` · `RELEASE 0.75` · `CHARGE_MAX 1.4`（等不到 `take_off` 自己收）· `HOLD_MAX 3.6`。

| 段 | 画面 | 着色器参数 |
|---|---|---|
| 0 蓄势 | 低机位近景、上下黑边、周围压暗 | `dim 0.85` |
| 1 腾空 | 黑白冲击帧 0.12 秒 | `k = 1, lines = 0.95` |
| 2 跟拍 | 大远景，机位 / 视线平滑跟龙头 | `dim 0.22` |
| 3 砸地 | **反白**冲击帧 + 竖排题字 0.16 秒 | `invert = 1, lines = 1` |
| 4 停 | 彩色停 0.42 秒：坑、火莲、石环往外翻 | — |
| 5 放开 | 0.75 秒混回跟随镜头 | — |

`_alive()`（:158）在 `full_dragon` 期间也算活着；机位用 `_fit(c, eye)` / `_clear` / `_pick_side()` 避墙；界面用 `AwakenCine.ui_hide`、另藏 `hall_portal`。
（:20 的注释：冲击帧之后必须有一段彩色停，「不然大俯冲的收尾只剩一张黑白帧」。）

### 5.3 佛掌「如来神掌」：另一种写法（人不变身、终结是一个独立节点）

招式：`"fz_ar"`（`hit 0.4, end 3.2, cancel 99, proj "rulai", root, armor`）。

流程（`kit_fozhang.gd:2183-2247`，原样节选）：

```gdscript
func _rulai_begin(t: Node3D) -> void:
    ...   # 面前 40 米（RULAI_SEEK）内最近的敌人位置；没有 = 前方 14 米
    _rulai_pos = pos
    _rulai_done = false
    player.set_invuln(3.4)
    if ResourceLoader.exists(RULAI_PATH):
        var s: Variant = load(RULAI_PATH)
        if s is GDScript and (s as GDScript).has_method("play"):
            var n: Variant = (s as GDScript).call("play", self, pos, CHIJIN)
            if n is Node and is_instance_valid(n):
                _rulai = n as Node
                ...
                HeroFx.send(player, FX_RULAI, pos, fwd, 0.0)
                if _rulai.has_signal("finished"):
                    _rulai.connect("finished", _rulai_finish, CONNECT_ONE_SHOT)
                else:
                    _rulai_fallback_timer(3.0)
                return
    stat["rulai_path"] = "fallback"
    _rulai_fallback(pos)

func _rulai_finish() -> void:
    if not _rulai_done:
        rulai_land()
    _rulai = null
    if _fruit_on():
        finish_all()
```

**不设 `full_dragon`**：人原地摆 3.2 秒的 `root + armor` 招、无敌 3.4 秒。

`scripts/inherit/fozhang/rulai_palm.gd`（930 行，挂在 `Vfx.root` 下的独立节点）：
`static play(kit_, target_pos, aw_col) -> Node` · `static remote_play(target_pos, fwd_, aw_col) -> Node`（远端同一套画面、不判伤害）· `signal finished` · `warm_nodes()`。
常量：`T_HIT 1.0`（**地上掌影预警 1 秒，落点定死不跟人，能跑出去**）· `T_END 2.6` · `R 9` · `DMG 3.0` · `FRAME 0.16` · `HOLD 0.45` · `RELEASE 0.7` · `DIM_R 46 / DIM_A 0.62`（压暗天色的大球）。
落掌 `_impact()`：`kit.call("units", DMG)`、`kit.call("hit_area", g + UP, R, {kb 30, stun 1.3, launch "down", heavy, brk, ranged})`，先查 `kit._gen`；
`_dig()`：`kit.call("blast", pc, 4.6, 2.4, DOWN)` + 5 条 `kit.call("trench", a, b, 3.4, 2.4)`（五指的沟）；
自带镜头（`_cine_begin / _cine_tick / _cine_end`）：落掌前侧后方高机位 → 落掌 = 反白冲击帧 + 竖排题字 → 停 → 放开；`Combat.hitstop(FRAME, 0.0)`、`cam.slam(1.4)`、`cam.add_trauma(0.7)`；
压迫的铺垫：天色压暗球、越来越大的掌影、往里收的空间波动；落掌 `QiFx.wave(gp, 45.0, …)`、`CgFx.ring_warp(…, 26.0, …)`、`Vfx.space_crack`。

### 5.4 可操控的大招：「驭龙」`scripts/heroes/dragon_rider.gd`（2469 行）

- 节点 "DragonRider" 挂 player 下，`process_priority = 10`；`begin()`（:205）里 `player.air.rider = self`；阶段 `WAIT → GROW（0.9 秒，无敌）→ RIDE → SHRINK（0.8 秒，无敌）→ OUT`；`finish()`（:214，缩回）/ `drop()`（:224，直接散）。
- `air_melee.riding()`（:963-964）读它的 `active`；骑着时 `_fruit_lock()` 为真（普通输入全锁），`press_attack()` 转给 `rider.press_attack()`（:827）；技能键 `kit._cast` → `rider.cast(i, aw)`（:1358）。
- **移动**：`tick(dt)`（:482，air_melee 在骑着时调）→ `_move(v)`（:501）：`a.set("_drives", true); a.set("drive_vel", v)`（借「招式驱动位移」那条路，不走 `drive_move` 钩子 —— 它比那套钩子早）。
- **输入**（`_flight` :720-759）：直接读 `Input.get_vector("move_left", "move_right", "move_forward", "move_back")`，方向基 = `Basis.from_euler(Vector3(_fly_pitch(), cam.yaw, 0.0))`；`player.sprinting()` = 疾游；`Input.is_action_pressed("jump" / "guard" / "attack")`。常量 `CRUISE 22`、`BOOST_K 2.0`、`TURN 2.1`、`RISE_V 15`、`CLEAR 1.4`、`CEIL 150`。
- **镜头**（`_cam_update` :2224-2286）：让开 AwakenCine / InheritCine；`cam.cine_xf = Transform3D(cam.view_basis(), eye); cam.cine_fov = lerp(BASE_FOV, CAM_FOV + 8 × boost, …); cam.cine_k = _cam_k`；`CAM_D 34.0`（:67 注释：「用户两次要再远：17 → 26 → 34，龙 22 米长，机位要在尾巴外头」）、`CAM_SIDE 6.0`（龙在画面偏左，身子斜着拉开）、`CAM_FOV 58.0`（长焦）、`CAM_IN 0.8 / CAM_OUT 0.6`；被挡就拉近（`_fit` :2309，`CAM_MIN 6.0`）。
- **受击**（`take_hit(src, info) -> int` :2060-2087）：只在 RIDE 阶段；伤害 × `HURT_K 0.5`，不硬直不击退 —— 可以被打，但打不断。
- **联机**：`net_bits()`（:292）= `128 | RIDE_BIT` 或 `128 | SHRINK_BIT`；画面号 120~127（`remote_fx` :2410）。
- 驭龙里放终结：`_finisher()` / `_finisher_go(tg, ground, gulp)`（:1660-1747）—— 设 `full_dragon`、`player.set_invuln(dive + 1.2)`、把龙交给 `kit._sl`（直接从 ph 1 开始）、建 DragonCine。
- 招式单位（:92-94）：`BITE_U 0.8`、`LASH_U 0.9`、`ORB_U 1.1`（× 觉醒 1.3 × 熟练）。
- 吞咬（`kit_dragon.gd:2644-2816`）：`GULP_K 1.25`、`GULP_HOLD_MAX 3.0`、`GULP_SLAM_AT 2.4` —— **按真实时间封顶**，因为 `Combat.MAX_DT` = 1/30（`combat.gd:9`），攻方掉帧时按战斗时钟走的序列会被拉长，真人被叼着的时间不能跟着拉长。

### 对雷神意味着什么（终结）

- 两种模板任选：**A 化身型**（化龙：设 `full_dragon`、人身藏起、kit 每帧摆 `player.global_position`、单独的 cine 节点）/ **B 召唤型**（佛掌：不设 `full_dragon`、一个挂 `Vfx.root` 的独立节点自带判定 + 破坏 + 镜头 + `remote_play`，kit 只连 `finished` 信号）。B 更省事、远端同画面天然一致；A 的位移感更强。雷神可以混用：人身化作雷霆劈下的那一段设 `full_dragon`（远端人身正好藏起），其余段不设。
- `full_dragon` 期间 **`kit_move` 会失败**：要在终结里换姿势，先换完再设，或直接 `air.rig.play(seq)`。
- 终结招式本身 `end` 要盖过整段（化龙 3.4 / 佛掌 3.2）、`cancel 99`、`chain 99`、`root`、`armor`；落地后 kit 自己 `air._to_idle()` 提前还操控。
- **对真人要有预警**：如来神掌 1 秒掌影、落点不跟人；神龙降世从腾空到砸地 2 秒、落点在俯冲开始时才定。DESIGN 要写清「怎么破」。
- 冲击帧用 `Combat.hitstop(秒, 0.0)`（真实时间、战斗时钟全停），序列自己用 `Combat.cdt(dt)` 推进才会跟着停；镜头节点的 `_process` 用真实 dt。
- 终结的伤害结构：范围一下 `units(3.0)`（→ 觉醒 3.9），`kb 30~40`、`stun 1.3`、`heavy`、`brk`（破防）、`ranged`（护体能拨的那类）。擂台对单下有点数封顶（一下 14 点 ≈ 5.8 单位，`framework.md` 第十三节），再往上堆数字 PvP 里也吃不到。

---

## 六、化龙凭什么算「神阶」（逐项量化）

| 维度 | 化龙做到了什么 | 出处 |
|---|---|---|
| 登场 | 1.66 秒：32 米灵体巨龙冲出地面（炸地 `_wreck(…, 3.0, 1.2, UP)`）→ 盘到 19 米高（特写里 14 米）→ 回头冲镜头龙吟（`add_trauma 0.55`、0.16 秒后脚下再炸一圈）→ 缩成 3 米龙魂落到身侧；正面特写的视线跟着龙头偏；远端 `FX_INTRO` 重放同一条路径 | `kit_dragon.gd:85-109、793-906、1011-1061` |
| 常驻外形 | 龙角 / 龙爪 / 肩鳞 / 背鳍挂在骨架关节上（`PART_K 1.25` 放大）+ 绕身盘旋的灵体龙魂 + 爪尖焰；觉醒整套转金赤；本机和远端同一个函数 | `dragon_body.gd`、手册第四节 |
| 操控 | E 龙息**按住喷、可转向**（触屏拖技能键）、喷火时软越肩镜头（`_bcam_tick`，`cine_k ≤ 0.7 / 0.85`）；**觉醒 = 驭龙**：3C 全换（飞行 22 米/秒、M1 换成扑咬 / 甩尾 / 火球、技能换表、镜头 34 米长焦、受伤减半不硬直） | `kit_dragon.gd:316-373、1138-1172`；`dragon_rider.gd` |
| 破坏量级 | 平时招：浅沟 `_plow` 宽 1.5~2.1；登场 3.0 / 1.2；终结：主坑 **8.0 / 2.5** + 6 个 **3.4 / 1.6** 连环炸 + 6 条 **14 米**放射沟（宽 1.8、力度 1.2） | `kit_dragon.gd:2570-2586` |
| 终结演出 | 六段分镜、两张冲击帧（黑白 + 反白题字）、整个人化成 16 米实体金龙、盘两圈升 13 米再俯冲 | 第五节 |
| 数值 | 龙息 ≤ 1.5、龙爪 0.6 + 0.7、摆尾 1.0（范围 7.8 米）、召龙 1.6；觉醒：焚天 ≤ 2.4、裂空爪 0.5 × 3 + 0.9、龙卷 0.4 × 2 + 1.2、**神龙降世 3.0**（9 米、破防）；冷却 E 8 / Z 7 / Q 9 / R 14（觉醒 7 / 6 / 8 / 3） | `def_dragon.gd`；`framework.md` 第八节 |
| 串联 | 龙魂（位置 / 朝向参与出招）、吞咬 → 砸地单体 ×1.25、飞龙活过传承结束 | `kit_dragon.gd` |

**数值的坑**：设计表里的「3.0」是底数。`units()` 在觉醒中自动 ×1.3，所以 `framework.md` 第八节写的实测是「焚天 / 裂空爪 3.12、龙卷 2.6、神龙降世 3.9（含觉醒 ×1.3）」；再 × 熟练（PvP 封顶 1.3）。
走查 / PvP 剧本里的期望值要按「底数 × 1.3 × 熟练倍率」写，否则断言会差三成。驭龙的 `_units()`（`dragon_rider.gd:2377`）同理。

化龙 PvP 报告定下的规矩（`_tasks/inherit/hualong/pvp_report.md`）：方向按下即定；写了「闪现躲」的招从出手到判定 ≥ 0.4 秒；控制链最长连续动不了 ≤ 4.6 秒；
持续伤害对真人只第一跳硬直、其余带 `chip`；把人打飞 30 米以上的招只能当收尾；传承把真人打飞砸地只扣 1 点（`CRASH_INH`）。
工具：`python -I _tasks/inherit/pvp/run_inh_pvp.py <id> [--shots]` + `_tasks/inherit/<id>/pvp_spec.gd`。

---

## 七、kit_dragon 里可以照抄的写法

### 7.1 延时回调认 `_gen`（:896-906，原样）

```gdscript
var gen := _gen
var tw := player.create_tween()
tw.tween_interval(0.16)
tw.tween_callback(func() -> void:
    if gen != _gen or not is_instance_valid(player):
        return
    player.cam.add_trauma(0.35)
    player.cam.impact(0.22)
    ...)
```

带参数的写法：`t2.tween_callback(_vortex_pull.bind(gen, c))`，函数开头 `if gen != _gen or not is_instance_valid(player) or player.dead: return`（:1441-1449）。
每帧序列把 `"gen": _gen` 存进自己的状态字典，tick 开头比（`_intro_tick` :843、`_sl_tick` :2458）。

### 7.2 lambda 只攥 weakref（:554-575 的做法，摘要）

```gdscript
var wr: WeakRef = weakref(self)
# 回调里：
var k: Variant = wr.get_ref()
if k == null or not is_instance_valid(k):
    return false
```

理由（手册第六节）：网页发布版访问已释放对象会整页崩；技能脚本里别用 `static var` 攥网格 / 材质，缓存挂 `Vfx.root` 的 meta。

### 7.3 联机画面

```gdscript
static func send(player: Node, kind: int, pos: Vector3, dir: Vector3, roll := 0.0)     # hero_fx.gd
# 例（kit_dragon.gd 原样）：
HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if _aw_look else 0.0)
HeroFx.send(player, FX_INTRO, c, cf, 1.0 if front else 0.0)
HeroFx.send(player, FX_DIVE, ground, Vector3.DOWN, 1.3)
# 远端入口：
static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col_unused: Color) -> void    # kit_dragon.gd:2849
#   约定：aw := roll >= 1000.0；roll 的其余部分 = 数值（射程 / 半径 / 力度）
```

号段：化龙 100~129（120~127 转给 `DragonRider.remote_fx`）、佛掌 130~159；走 `inherit_registry` 的新传承 = `inherit_defs.fx_range(id)`。
`hero_fx.gd` 还给了积木：`block_mat` · `outline_mat` · `add_box` · `cube_mesh` · `block(mesh, pos, dir, color, size, alpha, add, line)` · `fade_out` · `block_ring(pos, r, colors, n, size, rise, hold)` ·
`shock_line(from, dir, length, color, power, gap)` · `floor_y(player, p)` · `frozen_self(player, sec)`；PvP 自检读 `HeroFx.recv_on / recv_log`。
持续的东西（按住喷火）每 0.2 秒发一包转向（`FX_BR_STEER`）+ 一包停（`FX_BR_STOP`），远端按位置找最近的那一道更新。

### 7.4 预热

```gdscript
static func warm(holder: Node3D, at: Vector3, right: Vector3) -> void     # kit_dragon.gd:2949-3013
static func warm_nodes() -> Array                                          # :3016-3022
```

`hero_fx.warm` 对 `KITS` + `inherit_registry.kits()` 里的每个 kit 脚本自动调这两个。化龙在 `warm` 里：`InheritCine.warm(holder, [名字])`、每种外形 / 材质变体各建一个、每个画面沿真实调用路径放一遍。
带骨骼 / 不带骨骼、MultiMesh / 普通网格是不同的着色器变体，要按真实用法各摆一次。**演出类另在觉醒时预建**（`_primer_make`）。

### 7.5 镜头请求的三个层级

| 层级 | 做法 | 例 |
|---|---|---|
| 冲击（不接管） | `cam.push_in(v)`（:373）· `cam.kick_rush(v)`（:368）· `cam.slam(power)`（:378，`_push = 0.3 × min(power, 1.3)`、`_punch = -8 × power`）· `cam.fov_punch(deg)`（:339）· `cam.impact(v)`（:363，局部空间破碎）· `cam.add_trauma(v)`（:334，上限 1.0）· `cam.warp_follow(offset)`（:345，瞬移后镜头从原处滑过去）—— 行号是 `camera_rig.gd` 的 | 登场炸开 `fov_punch(6.0); add_trauma(0.3); impact(0.2)`；终结落地 `slam(1.5); fov_punch(14.0); add_trauma(0.8); impact(0.5)` |
| 软镜头（状态级） | kit 的 `cam_req()`（`camera_rig.REQ_ZERO := {"dist": 1.0, "height": 0.0, "side": 0.0, "fov": 0.0, "roll": 0.0, "pitch": 0.0, "lag": 0.0}` + `focus / follow / rate`，:67）；或自己平滑写 `cine_xf / cine_fov / cine_k`，`cine_k ≤ 0.7` | 化龙喷火越肩 `_bcam_tick`（:1138-1172，原样见文件）；佛掌法相远景（`cine_k` 到 0.92，机位后 24 米 / 上 13 米，用户点名的例外） |
| 过场（接管） | 独立节点，`cine_k = 1`、黑边、冲击帧、藏界面 | AwakenCine / DragonCine / rulai_palm 自带 |

**占用规矩**（每个写 `cine_k` 的地方都这么写，:917-918 / :1142-1144 原样）：

```gdscript
if not _bcam_own and cam.cine_k > 0.001:
    _bcam_k = 0.0
    return      # 别人的演出镜头（觉醒 / 终结技）在用：不碰
...
cam.cine_xf = Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), e2)
cam.cine_fov = float(cam.get("_fov"))
cam.cine_k = e * (0.7 if not cam.touch_mode else 0.85)
_bcam_own = true
# 放手：if _bcam_own: player.cam.cine_k = 0.0；_bcam_own = false
```

可读的镜头量：`cam.yaw`、`cam.view_basis()`（:256）、`cam.get("_eye")`、`cam.get("_fov")`、`cam.flat_forward()`、`cam.touch_mode`。

### 7.6 战斗时钟（`scripts/combat.gd`）

```gdscript
static func hitstop(sec: float, scale := 0.03) -> void                       # :32  真实时间；scale = 顿帧期间的流速（0.0 = 全停）
static func clear_hitstop() -> void                                          # :39
static func slowmo(low := 0.15, hold_sec := 0.4, ramp := 0.45) -> void       # :44  直接改 Engine.time_scale：当帧降到 low，停 hold，再 ramp 秒回到 1
static func slowmo_release(ramp := 0.14) -> void                             # :53
static func slowmo_k() -> float                                              # :64
static func now() -> float                                                   # :91  真实时间（输入缓冲 / 节拍判定用）
static func cdt(dt: float) -> float                                          # :106 = min(dt, MAX_DT) * time_scale()
const MAX_DT := 1.0 / 30.0                                                   # :9
```

顿帧只停「用 `cdt()` 推进的战斗对象」，镜头和世界照走；慢动作是整个画面一起慢（文件头 :2-6）。现有的慢动作用法：完美闪避 `Combat.slowmo(0.14, 0.3, 0.4)`（`air_melee.gd:4320`，真人对打里也放）、觉醒蓄势 `(0.5, 0.55, 0.1)`、对波 `(0.3, 0.12, 0.3)`、砸地 `(0.25, 0.05, 0.3)`。

### 7.7 其他小习惯

- `stat[...]` 计数字典：每招 / 每个机制 +1，走查和 PvP 剧本靠它断言（`stat["shenlong"]`、`stat["rulai_path"]`）。
- 落点 / 地面：`floor_y(p)`；空中的爆点离地不高时在正下方补一个（`_wreck`）。
- 手机档：`Vfx.lite` 时数量砍到 1/2 ~ 2/3（`4 if Vfx.lite else 6`）；`Vfx.space_crack` 只在桌面档或大招放。
- 画面库用路径懒加载（`_lib(path)` / `_has(path, fn)` / `_callv(path, fn, args)`，:205-231）：共用脚本被到处 preload，传承的东西只 `load()`。
- 常用特效调用（`_layer_fx` :1354-1469 里出现的）：`Vfx.body_ghost(player.visual, Color.WHITE.lerp(col, 0.3), 0.5, 0.24)`（残影！）· `Vfx.dash_start(c, fwd, col, 1.0)` · `Vfx.space_ring` · `Vfx.shockwave(pos, axis, col, size)` ·
  `Vfx.glint` · `Vfx.line_sparks(pos, dir, col, n, speed, spread, life)` · `Vfx.debris` · `Vfx.dust` · `Vfx.space_crack(pos, col, 6.0, 5, 0.5)` · `Vfx.crater` · `Vfx.flash_light` ·
  `QiFx.wave(pos, r, col, t, inward, warp[, delay])` · `CgFx.ring_warp(pos, axis, r, col, t, warp)` · `HeroFx.block_ring(g, r, ROCK, n, size, rise, hold)`。

---

## 八、用户否过 / 认可的点（原话）

### 认可 / 定调

- 化龙开工：「表现、手感、技能特效、视觉表现都要重点打磨，一定要有视觉盛宴的表现，结合现在的特效，场景破坏等机制」。
- 化龙二期：要变身演出、喷火可操控、觉醒直接操控大龙 —— `quality-bar.md` 的归纳：「用户喜欢**能操控的大招**，不只是放一下」。
- 登场演出（通用接口的来历）：「使用传承的时候，右侧出现毛笔字展示以下信息，传承 传承名，然后给角色一个正面特写，做成一个通用的接口，未来其他传承也要用」。
- 觉醒演出：「觉醒的时候没有镜头表现，也没有视觉冲击感很强的黑白漫画风画面，你详细调研一下TSB怎么做镜头跟视觉表现的」。
- 佛掌被打回时反过来夸的：「化龙的表现形式就很好，玩家身上长了小龙角」「化龙跟飞剑英雄使用的蓄力刀刃效果就做的很好，这些你要沉淀下来」。
- 品阶往上（12-02）：「一定要认真严谨，品质需要比凡阶有一定创新，部分变身后，可以改变一下攻击方式，更有创意，不需要所有都变，你自己判断哪些需要」。
- 画面统一（12-02）：「游戏特效尽量统一风格，用动漫渲染风去做，多复用以前的效果，例如场景波动等效果」。
- PvP（12-02）：「做了所有的传承，都要实测 pvp 的表现」；佛掌开工：「做这些技能的时候，都要考虑到实际的pvp，不同招式之间的串联」。

### 否过的

- 佛掌第一版整版打回：「我刚玩了一下，这个传承做的很差，视觉效果，技能特效，招式创意都不够，虽然不是神阶的传承，但是基本的创意你要做好，普通状态下，都看不出来用了传承……你现在做的这个特效也看不清，也区别不出来是否用了传承，大招飞掌的效果也不好看，飞出去的时候一点压迫都没，多复用空间波动，场景范围特效等表现」。
- 佛掌的掌：不要实体模型、不要一弹一弹，要虚化掌印，快、有力、落地有空间波动；手上不要臂铠，几个光环就行；「都改成幽灵佛掌」。
- 镜头不够远：驭龙两次要求再远（17 → 26 → 34 米）；神识压制「镜头一定要拉远，要比化龙的镜头再远一点，能看清场景全貌，还有法相真身」。
- 化龙：飞龙「缩成一团卡住」被否（现在有 `fcurl` 断言）；龙卷的气罩 / 白膜被否（`kit_dragon.gd:1692-1693` 注释：用户不要白膜）；龙魂三期改成灵体半透绕身盘旋。
- 觉醒光环（realm_halo）：做了又默认关掉（用户嫌丑）；聚气 / 突破 / 觉醒只要空间波动，彩带旋涡 / 彩丝 / 细环射线两次被否。
- 通用禁区（记忆）：平时不全屏黑白闪；普通技能不切特写、不慢放；手机界面别满屏按钮；卡片消耗用消融不用闪电裂开；飞瀑第一版「水要动漫渲染」（硬色阶、不半透明）；踏云步「参考飞瀑用动画风渲染」。

`quality-bar.md` 总结的规律：**第一版最常被打回的是「看不出开了传承 / 看不清 / 没压迫」，机制和数值很少被否；用户给参考图时照图做，别自由发挥。**

---

## 九、对雷神传承意味着什么（汇总，按需求逐条）

| 需求 | 现成能力 | 限制 / 坑 |
|---|---|---|
| 「神阶以上」这个品阶 | — | `TIERS` 只有 5 档；`tier_col` 夹回神阶；`fruit_layer.btn_mode / lv_block`（:85-102）用 `Unl.tier_open(tier)`、`Defs.tier_name(t)`；碎片图 `shard_%d.png`、抽卡概率、卡面 `fx`、图鉴书签都按 0..4。加第 6 档 = 改一串共用文件；不加 = 名录记 `tier: 4`，靠 `cine_col` / `cine_sub` / 自己的调色板区分 |
| 进名录 | `inherit_registry`：`ROSTER` 里加一行 `def` 留空、文件放 `scripts/inherit/leishen_zeus/{def,kit,poses,walk}_leishen_zeus.gd` 就自动登记（号段、姿势包、走查标签） | **`ROSTER` 在共用文件 `inherit_defs.gd` 里，加一行免不了**；还要图标 `assets/inherit/icons/<id>.png`；`look` 路径写在 def 里 |
| 闪现带雷电 + 残影 2 秒 | `blink_press()` 钩子；`cam.warp_follow`；`Vfx.body_ghost`；`HeroFx.send` | 残影回调认 `_gen`；虚弱期不能闪；`full_dragon` 期间不能闪；远端要看得到残影（每次闪现发一包，残影本体在 `remote_fx` 里建、自己 2 秒后散） |
| M1 五段换表 | `m1_chain() / m1_press() / m1_release()`；招式表里 `proj / root / show / lunge` | 第一招带 `proj` 或 `root` = 被当成**远程 M1**（远处也原地出手、不转「远处按住蓄力」）；`pstun` 给真人麻痹；用 kit 表时不接英雄的空中连击和摇杆派生 |
| 第 2 段越肩运镜 + 模糊 + 空间波动 | `cam_req()`（`side / dist / fov / roll`）或软 `cine_k ≤ 0.7`；`cam.kick_rush`；`Vfx.warp_pos / warp_k`（量级 0.01 ~ 0.03） | 规矩是「普通技能不切特写」—— 用户这次点名要，属例外，但仍应是平滑混入（0.2 秒进、0.4 秒出），别硬切；读屏幕的模糊只开零点几秒 |
| 第 5 段子弹时间 + 镜头拉远 | `Combat.slowmo(low, hold, ramp)`；`cam_req().dist` | `slowmo` 改的是本机 `Engine.time_scale`：真人对打里**只有自己这台机器慢**，对面照常动 —— 等于自己白挨打的窗口。PvP 里要么缩到完美闪避那个量级（0.3 秒内），要么改成只做画面（镜头 + 调色）不动时钟 |
| 蓄力攻击换成凝雷矛 | `on_charge_release(k, kind) -> bool` 返回 true | 蓄力过程的画面（身前慢慢凝结）要自己在 `_tick` 里按蓄力状态画；`_fruit_lock()` 时蓄力被挡 |
| 撕裂空间再闭合 | `Vfx.space_crack`（朝镜头、只桌面档 / 大招）；`CgFx.tear`（墨色气浪弧，颜色可换）；`CgFx.ring_warp` 立着放 | 沿路径的「裂口」现成的都是朝镜头的面片或一段段弧，**没有沿一条线撕开再合上的现成件**，多半要新写一个着色器（按 `mode` 复用、进 `warm_nodes`）；手机档同屏读屏幕的片 ≤ 4 ~ 5 张 |
| 破坏地形 + 插在地上 | `blast / trench`（联机自己同步）；`floor_y` | 平时招浅坑、半径减半（用户嫌未觉醒的坑太深），觉醒 / 大招才一路炸；试剑台只叠表现不真挖 |
| 登场 | `InheritCine` + `cine_fx` | ≤ 3.0 秒；视线最多挪 0.7 米；演出期间无敌 |
| 觉醒 | `AwakenCine` 通用；`_layer_awaken` | 1.55 秒固定；拿法诀时觉醒不了 |
| 终结 | 两种模板（第五节） | `full_dragon` 藏远端人身；对真人要 ≥ 1 秒可读的预警；擂台单下点数封顶 |
| 双开 PvP | `run_inh_pvp.py` + `pvp_spec.gd` | 每招挨 / 每条破法 / 串联 / 觉醒终结 / 外形状态位 / 乱打 9 秒最长连续不能动 ≤ 4.6 秒；`--max-fps 24` 再跑一遍 |

另外三条容易漏的：

1. **`_cast` 在登场架势期间要拒招**（返回 false 进缓冲），否则登场招被自己的技能掐掉、演出变 "cut"、无敌被收。
2. **`on_fruit_end()` 要能在任何时刻被调**（死亡 / 倒地 / 离开空战 / 复位 / 终结中途）：把镜头还回去（`cine_k = 0`）、`hero.visible = true`、`set_glow(0)`、清 `full_dragon`、摘外形、收所有场上物、`HeroFx.send(FX_END)`。化龙的那一份（:489-526）就是清单。
3. **别的传承的头文件常量别撞**：招式 / 姿势名全局唯一，一律 `<前缀>_` 打头（雷神建议 `lz_`）；不写 `class_name`；`const DEF` 里不能调方法（`darkened()` 之类，`--check-only` 查不出，吃的时候才报错）。

---

## 十、「神阶以上」要在哪些维度明显超过化龙（8 条可执行标准）

每条都给了「化龙的基线」和「怎么验」。

1. **3C 改写从第一帧开始、覆盖闪现 / 普攻 / 蓄力三样。**
   化龙平时只换四招 + 外形，普攻、闪现、蓄力还是英雄的，要到觉醒才换操控。雷神吃下去立刻三样全换，15 秒里一招技能不放也玩得出区别。
   验：`air.m1_override()` 为真；`blink_press()` 接管后残影节点数 > 0；`on_charge_release` 返回 true；走查各有一条断言。

2. **两层场上资源，四招 + 觉醒四招每一招都读其中至少一层。**
   化龙只有一条线（龙魂 / 吞咬）。雷神 = 残影（位置，2 秒）+ 雷矛（插在敌人 / 地上的标记），两层能交叉（例：对着残影放 = 换位，对着雷矛放 = 引雷）。
   验：DESIGN 的串联表每招一行、写清读哪层、给什么；walk 里每条串联有 `stat` 计数断言；PvP 剧本有 `do: "seq"`。

3. **登场演出：≤ 2.4 秒里做出「天地级」而不是「一条大东西」。**
   化龙 = 32 米龙 + 一次炸地（3.0 / 1.2）+ 一声吼。雷神至少三层：天色压暗（佛掌的 46 米 / 0.62 大球手法，只压天空远景）+ 贯天落雷（高度 ≥ 40 米，三层色阶 + 墨边，不半透明）+ 脚下破坏 ≥ 4.0 / 1.5 带放射裂纹；`cine_col` / `cine_sub` 自定；特写里视线跟到主体上（`focus_k` 用满 0.6）。
   验：`front` 真 / 假两条路各截一张；远端 `FX_INTRO` 截一张；闪现打断后 0.3 秒内镜头 / 无敌 / 特效都收干净。

4. **觉醒是「玩法级」的另一个形态，不是换色。**
   化龙 = 驭龙（操控、镜头、普攻、技能、受击规则全换）。雷神觉醒至少换掉：M1 表（`m1_chain()` 返回觉醒表）、闪现规则（例：次数 / 残影上限 / 残影可引爆）、常驻外形多一样平时没有的东西（手册：觉醒要「外加一样平时没有的东西」）、持续形态走第 17 位让对面看见。
   验：觉醒前后同一套按键的 `stat` 不同；远端截图认得出觉醒形态；`on_awaken` 和 `on_awake_join` 两条路都进得去。

5. **终结技：分镜不少于化龙的六段两帧，破坏不小于 8.0 / 2.5 + 放射沟，并且「形状由玩家前面的操作决定」。**
   化龙的终结和场上状态基本无关（只有吞咬 ×1.25）。雷神的终结读场上的残影 / 雷矛（例：每个残影落一道雷、雷矛之间连成雷网的犁沟）—— 这是「神阶以上独有玩法」最直接的落点，也让每一局的终结画面不一样。
   验：场上 0 / 2 / 上限个标记各拍一次，画面和破坏范围明显不同；`finish_all()` 后以 "finisher" 收；被打断（死亡 / 复位）时镜头和人身都还原。

6. **至少两处「按住 / 可转向 / 可选落点」的操控。**
   化龙有龙息（按住转向）和驭龙。雷神：蓄力雷矛（按住凝结、对准星放）算一处；再给一招可拖动 / 可二段触发的（例：技能键按住拖动选残影、或终结技预警期间用摇杆微调落点）。
   验：触屏用 `steer_input(i, x)`、键鼠用镜头朝向，两种输入各走查一遍。

7. **打击感逐段量化，M1 每一段都要有「顿帧 + 镜头 + 空间波动 + 两层声音」。**
   化龙的普攻是英雄的，没有这门课；雷神的普攻是自己的，标杆变成镇岳 `zy1~zy4` 和苍鸿蓄力刀。参考量（手册第二节）：`Combat.hitstop(0.04 ~ 0.13)`、`cam.add_trauma(0.28 ~ 0.6)`、重击才 `cam.slam` + `cam.impact(0.2 ~ 0.35)`、`fov_punch(7 + 6k)`；出手两层声（挥 + 破空）、命中两层声（打击 + 震 / 碎）。
   验：每段 M1 的逐帧总览和镇岳同段并排；24 帧下节拍不乱（`--max-fps 24`）。

8. **联机 / 性能 / 稳定性不打折。**
   每个本机画面都有 `HeroFx.send` + `remote_fx`；远端外形 `attach_half / set_half_aw / set_form / detach_half` 齐全；所有延时回调认 `_gen` + `is_instance_valid`；所有新着色器进 `warm_nodes()`，重节点在觉醒演出里预建；手机档无常亮点光、同屏读屏幕的波动片 ≤ 4 ~ 5 张；`gl_compatibility` 下颜色对；化龙 + 佛掌回归走查照过。
   验：`run_inh_pvp.py` 两边 PASS、0 个 SCRIPT ERROR；远端视角走查把每个画面号放一遍、3 秒后节点清零（佛掌 `fz_net` 的做法）。

数值建议（没有用户拍板，写进 DESIGN 让他看）：总伤害不超过化龙的 1.1 倍左右、终结底数仍 3.0 上下 —— 擂台单下封顶摆在那里，「以上」靠机制和画面体现，不靠数字。

---

## 十一、推荐骨架（时间线）

### 11.1 登场（`cine_dur` 2.2，`cine_fx "intro_cine"`，`cine_cam {"look_up": 0.8, "fov": 55.0}`，自定 `cine_col` / `cine_sub`）

| 时刻 | 本机 | 代码落点 |
|---|---|---|
| 0.00 | `on_fruit_begin()`：`super`；`air.kit_move("lz_eat", null, false, false)`（`show, root, armor, hit 0.3 ~ 0.35, cancel ≈ dur − 0.45, end ≈ dur − 0.4, fx "eat"`）；脚下往里收的波（`QiFx.wave(c − UP*0.8, 5.5, col, 0.3, true, 0.05)`）；天色压暗球开始淡入 | 照 `kit_dragon.gd:435-459` |
| 0.00 | `intro_cine(cine)`：`front := cine != null and is_instance_valid(cine) and bool(cine.get("cam_ok"))`；`_cine_wr = weakref(cine) if front else null`；`cf = -(cine.get("front_dir"))`（front 时）；无敌补到登场主拍之后；`HeroFx.send(player, FX_INTRO, c, cf, 1.0 if front else 0.0)`；状态字典存 `"gen": _gen` | 照 :786-837 |
| 0.00 ~ 0.35 | 人身后上空（特写里越过肩头的位置）云层裂开、电光聚拢；`focus` 开始往那儿偏 | `_intro_focus` 的写法 |
| 0.35（招式 hit） | `_layer_fx("eat", "hit")` → 主雷柱劈在身上：挂外形 `attach_half(player.hero, aw)`；`HeroFx.send(FX_EAT, …)`；`cam.fov_punch(6.0); cam.add_trauma(0.3); cam.impact(0.2); Combat.hitstop(0.06)`；脚下 `_wreck` + 石环 | 照 `_eat_burst` :463-486 |
| 0.35 ~ 1.3 | 停：题字写完、朱印落；身后神像 / 雷云的主体亮相（`focus_k` 0.6）；地面电弧沿放射裂纹爬开 | — |
| 1.3 ~ 1.8 | 手里凝出第一把雷矛（普攻第一段要踢出去的那把）；身后大件收束成常驻外形的一部分（化龙：巨龙缩成龙魂） | — |
| 1.8 ~ 2.2 | 出镜（`T_OUT 0.4`）：镜头回身后；界面在出镜一半时回来；无敌到 `dur − 0.37` | InheritCine 自己做 |
| 打断 | `_intro_tick` 发现架势没了（不是 `ATTACK + "lz_eat"`）→ 剩下的两倍速收、`player.set_invuln(0.0)`、`air._iframe = min(…, 0.15)` | 照 :849-854 |
| 没演 | `cine == null` 或 `cam_ok == false`：大件改放在人前方（身后镜头看得见的位置），自己软镜头 `cine_k ≤ 0.7`、别人占着就不碰 | 照 `_intro_cam` :910-943 |
| 远端 | `remote_fx(FX_INTRO, pos, dir, roll)`：按 `roll`（front 与否）重放同一组位置；`FX_EAT` 挂不挂外形由第 64 位管，画面只放爆开 | 照 `_intro_remote` :1011-1061 |

### 11.2 觉醒（通用 1.55 秒，kit 只写内容）

- def：`"awake_move": "lz_awk"`；招：`{"aw": true, "name": "<两到四个字的题字>", "seq": "lz_awk", "hit": ≈0.35, "end": ≈0.8, "show": true, "root": true, "armor": true, "fx": "awk"}`。
- `_layer_fx("awk", "start")`：往里收的空间波动（只用空间波动，别加彩带旋涡）；`"hit"`：往外荡的波 + 外形换色。真正的震开伤害框架已经给了（`_awaken_burst`）。
- `_layer_awaken()`：清觉醒专用的资源池 → `_aw_look = _look_aw()` → 外形 `set_half_aw` → **预建终结技 / 觉醒形态的重节点**（alpha ≈ 0，放在看不见的地方）→ 开觉醒形态（第 17 位）。
- `_layer_awake_end()`：形态收、预建节点丢、外形换回。
- `on_awake_join()`：`super.on_awake_join()` 前后用一个旗标告诉 `_layer_awaken` 这是「登场即觉醒」，登场特写里直接是觉醒形态；演出占掉的觉醒时间自己补回。

### 11.3 终结技（觉醒 R；按下到还操控 ≈ 2.6 ~ 3.0 秒，镜头再多 1.2 秒收尾）

| 时刻 | 段 | 本机做什么 | 镜头节点 | 联机 |
|---|---|---|---|---|
| 0.00 | 按下 | `_cast(3, true)` → `air.kit_move("lz_ar", air.pick_target(), false, true)`；招：`aw, root, armor, hit 0.42, chain 99, cancel 99, end 3.4 ~ 4.0, proj "…", fx "…"` | — | — |
| 0.00 ~ 0.42 | 蓄势 | `_layer_fx(tag, "start")`：贴地两圈收气（强度 ≤ 0.03，别叠在人身上）、`player.hero.set_glow(0.1, col)`、`cam.push_in(0.1)`、`_awk_cine_cut()`、建镜头节点 | 段 0：低机位近景、黑边 0.09、`dim 0.85` | `HeroFx.send(FX_FIN_CHARGE, …)` |
| 0.42 | 起 | `_layer_proj`：`player.set_invuln(total)` + `air._iframe`；状态字典存 `"gen": _gen`；（化身型才 `fruit.set("full_dragon", true)` + `player.hero.visible = false`）；脚下炸一圈；`cam.fov_punch(10.0); cam.add_trauma(0.45)` | 段 1：黑白冲击帧 0.12 秒（`Combat.hitstop(0.12, 0.0)`） | `HeroFx.send(FX_FIN_GO, …)` |
| 0.54 ~ 1.9 | 展开 | 序列用 `Combat.cdt(dt)` 推进；场上残影 / 雷矛逐个点亮、连线；天色压暗；**地面预警圈 = 判定半径，从这里到判定 ≥ 1.0 秒**；每隔几米按距离放立着的 `ring_warp`（手机档间距翻倍） | 段 2：大远景，退到看得见所有落点（比驭龙的 34 米还远时注意 `_fit` 避墙）、`dim 0.22` | 落点表一包发过去（`roll` 编数量；位置多就分几包） |
| 1.9 ~ 2.5 | 落 | 主体从天而降（化龙俯冲 0.62 秒）；落点在这一段开始时定死 | 镜头跟主体头部 | — |
| 2.5 | 判定 | `hit_area(ground + UP, R, {"dmg": units(3.0), "kb": 30 ~ 40, "stun": 1.3, "launch": …, "heavy": true, "brk": true, "ranged": true})`；`_wreck(ground + UP*0.2, 8.0, 2.5, DOWN)` + 错开的小爆（lambda 里 `is_instance_valid(player)` + `gen`）+ 放射 / 连线 `trench`；`cam.slam(1.5); cam.fov_punch(14.0); cam.add_trauma(0.8); cam.impact(0.5)` | 段 3：反白冲击帧 + 竖排题字 0.16 秒（`Combat.hitstop(0.16, 0.0)`） | `HeroFx.send(FX_FIN_LAND, ground, DOWN, …)` |
| 2.5 | 还操控 | 人摆到坑边 2.5 米、面朝坑（`player.global_position = at; player.velocity = ZERO; player.air.face_yaw = …`）；`hero.visible = true`；`full_dragon = false`（设过的话）；**`finish_all()`**；`air._to_idle()` | — | 第 128 位落下 |
| 2.66 ~ 3.1 | 停 | 彩色停 0.42 ~ 0.45 秒：坑、余雷、石环往外翻（必须有，不然收尾只剩一张黑白帧） | 段 4 | — |
| 3.1 ~ 3.85 | 放开 | 0.7 ~ 0.75 秒混回跟随镜头；界面回来 | 段 5 | — |
| 之后 | 收 | `fruit_layer.tick` → `end("finisher")` → `on_fruit_end()` → 虚弱 1.5 秒 + 冷却 35 秒 | — | 第 64 位落下 → 远端 `detach_half` |
| 任何时刻 | 中断 | tick 开头 `gen != _gen or player.dead` → 收：散节点、`full_dragon = false`、`hero.visible = true`、镜头节点 `queue_free`；`on_fruit_end` 里再兜一次 | `_exit_tree` 里还镜头 / 界面 | — |

镜头节点照 `dragon_cine.gd` 的骨架抄：`set("player") / set("kit") / set("target_pos")` 后 `add_child`；三四个公开方法由 kit 在对应时刻喊；
`_process` 用真实 dt；`_alive()` 判断玩家还在 / 没死 / 传承还在；`_ready` 里 `AwakenCine.ui_hide`，`_exit_tree` 里 `ui_restore` + `cam.cine_k = 0`；`CHARGE_MAX` / `HOLD_MAX` 两个超时兜底（kit 没喊下一步就自己收）。

---

## 十二、没查清 / 需要负责人定的

1. 「神阶以上」怎么落到数据上：加 `TIERS[5]`（要动 `inherit_defs` / `unlocks` / 卡面 / 概率 / 碎片图 / 图鉴）还是名录仍记 `tier: 4`、只在演出和配色上区分。
2. 拿法诀武器时：能不能吃传承、`m1_chain` 那套钩子走不走、觉醒被 `fajue_mode()` 挡掉后雷神怎么办（没读法诀那一侧的代码）。
3. 子弹时间（`Combat.slowmo` 改本机 `Engine.time_scale`）在真人对打里只慢自己这一端 —— 要不要 PvP 另一套（更短 / 只做画面）。
4. 雷神的觉醒做不做成「可操控形态」那个量级（化龙驭龙是 2400 行的独立控制器）；用户偏好可操控的大招，但工作量和 PvP 强度要权衡。
5. 终结技用化身型（设 `full_dragon`，远端人身自动藏）还是召唤型（不设）；第 128 位对没有 `make_serpent` 的外形只藏人身这一点我只读了代码、没跑过。
6. `air_melee._col()`（AwakenCine 的主色从这儿来）在传承中返回什么颜色没查；如果不是传承色，觉醒冲击帧的色调可能要另想办法。
7. 终结 `info` 里的 `"dragon": true`、`"burst": true` 两个旗标的全部含义（只看到注释：burst = AI 陪练的护体 / 瞬身不接）。
8. `_tasks/inherit/DESIGN.md` 278 行以后（界面 / 经济 / 抽卡 / 图鉴）和 `_tasks/fruit/DESIGN*.md` 没读；`camera_rig.cam_req` 的实现细节、`player.blink()` 的全流程不在本图范围。
9. 数值上「神阶以上」比化龙高多少（本图建议不超过 1.1 倍、靠机制体现）—— 用户没说过。
