# 雷神宙斯 · 3C 地图（移动 / 闪现 / 镜头 / 触屏）

只读梳理，2026-12-07。行号以当天 raid-block-world 工作区为准（player.gd / player_melee.gd 等有未提交改动，别的代理还在改，行号会漂，**以函数名为准**）。
没跑过 Godot，文中「建议写法」都是照现成传承的写法拼的，没实测，标了「未实测」。

目录
- 0 一页结论
- 1 闪现 blink() 全流程、blink_press、怎么知道「闪了」
- 2 drive_move / jump_press
- 3 镜头：cam_req、越肩、拉远、演出镜头、各种冲击接口、和斗法锁定镜头的关系
- 4 后处理：速度模糊 / 速度线 / 冲击帧 / 空间扭曲
- 5 准星与瞄准落点
- 6 触屏：四颗可改的键、「攻」按住蓄力、布局
- 7 Player 状态量、模型层级、把姿势拍成残影
- 8 对雷神传承意味着什么（四件事各自怎么接 + 坑）
- 9 没查清的

---

## 0 一页结论

1. **没有任何「闪现发生了」的信号。** Player 的信号只有 `realm_changed / dun_changed / realm_ascended / hero_changed / weapon_changed`（player.gd L20-24），`melee.combat_event` 里有 `air_vanish / air_chase / air_tech / air_counter`，没有闪现。最不侵入的做法 = 不接管，在 kit 的 `_tick(dt)` 里轮询 `player.is_dashing()` 的上升沿 / 下降沿（第 1.4 节）。
2. **上升沿那一帧拍残影是安全的**：`Player._process` 的顺序是 blink() → 各 tick → `kit.tick` → `_dash(dt)` → `_update_visuals`，所以 kit 这一帧看到的 `global_position` 还是旧位置、身体还没被「化剑」收细、`visual` 还没隐藏。
3. **残影有现成的**：`Vfx._ghost_node(src, color, alpha, pivot)`（vfx.gd L803，带骨骼的网格按当前姿势烘一份）、`FdFx.mesh_copy(src, mat, parent)`（fd_fx.gd L360，能换自己的着色器材质）。2 秒残影两条路都能做。
4. **空战镜头本来就是右肩过肩**（camera_rig.gd L571 / L591，右移 1.25 米）。越肩猛冲、子弹时间拉远都用 `cam_req()` 软请求做，不需要演出镜头；子弹时间里 `rate` 必须除以 `Engine.time_scale`。
5. **速度模糊的强度入口只有三个**：`cam.kick_rush(v)`、`cam.impact(v)`、`Vfx.warp_pos / warp_k`。手机档没有真的径向模糊和色散（只有速度线 + 暗角）；参考图那种强色散 / 黑白闪电帧要 kit 自带叠层。
6. **没有公共的「准星落点」函数**，照抄 `dragon_rider.gd` 的 `_aim_point()`（L1300）。HUD 准星只在 `St.AIR` 显示。
7. **触屏按住「攻」的那根手指不能转镜头，攻键也没有拖动接口**（`steer_input` 只给四个技能键、只横向）→ 蓄力瞄准要以自动瞄准为主。
8. **蓄力 → 猛冲有现成先例**：玄铁奔雷拳 `_brace_begin / _rush_begin / drive_move / cam_req`（kit_xuantie_benleiquan.gd L936 / L991 / L1024 / L1673）。

---

## 1 闪现

### 1.1 入口

`scripts/player.gd`

- `_unhandled_input` L989-1045：Shift（触屏「闪」发的也是 action `"sprint"`）
  - 松开且按住 < `SHIFT_TAP`(0.2 秒) 且 `not _shift_used` → `request_blink()`
  - 按下：`if st == St.AIR and _dash_left <= 0.0 and (air.try_vanish_press() or air.try_homing()): _shift_used = true`（瞬身 / 追身优先），`elif _acting(): _shift_used = true; request_blink()`（出招中按下就闪，不等松开）
  - 按住超过 0.2 秒 = 疾行（`sprinting()` L313），不闪
- `request_blink()` L1057：`_blink_buf = BLINK_BUF(0.25); if blink(): _blink_buf = 0.0` —— 闪不出来时留 0.25 秒缓冲，`_process` 里每帧重试 `blink()`

### 1.2 blink() 原文（player.gd L1280-1336）

```gdscript
func blink() -> bool:
	var dist: float = realm["blink"]
	if dist <= 0.0 or _blink_cd > 0.0 or _dash_left > 0.0 or ult.active or st == St.DIVE or dead or _downed:
		return false
	var ground := st == St.GROUND
	if ground and not melee.can_dodge():
		return false
	if air.sup_t > 0.0:
		return false      # 12-01 神识压制：地上 / 空中都闪不了
	if st == St.AIR and not air.can_blink():
		return false
	if _kit_hook("blink_press") and bool(kit.call("blink_press")):
		return true      # 2026-12-02 凡阶 3C：这次闪现归传承 kit…；次数 / 冷却 kit 自己扣
	if hero_id != "" and st == St.AIR and air.state != air.A.BLOWN:
		if dash_n < 1.0:
			return false      # 英雄档：闪现次数用完了，等它回
		dash_n -= 1.0
	if st == St.TAKEOFF:
		st = St.FLY
	caster.cancel()
	if st == St.AIR:
		air.on_blink()
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var b := _fly_basis() if st == St.FLY or st == St.AIR else Basis(Vector3.UP, cam.yaw)
	var dir := b * Vector3(iv.x, 0.0, iv.y)
	if dir.length() < 0.1:
		dir = b * (Vector3.BACK if ground and melee.engaged() else Vector3.FORWARD)
	_dash_dir = dir.normalized()
	_dash_spd = realm["blink_spd"]
	if ground:
		dist = DODGE_DIST
		_dash_spd = DODGE_SPD
		_dodge_age = 0.0
		_dodge_from = global_position
		_dodge_perfect = false
		melee.on_dodge()
	_dash_left = dist
	_blink_cd = dist / _dash_spd + (DODGE_CD if ground else BLINK_CD_AIR)
	velocity = _dash_dir * _dash_spd
	var lc := Realm.line_color(realm)
	if is_light_mode():
		_dun_dir = _dash_dir
		_set_dun(true)
		var fx: float = realm["fx"]
		Vfx.dash_start(center(), _dash_dir, lc, fx * (0.5 if ground else 1.0))
		cam.fov_punch((3.0 + 4.0 * fx) if ground else (6.0 + 12.0 * fx))
		cam.add_trauma((0.06 + 0.06 * fx) if ground else (0.15 + 0.2 * fx))
	else:
		_ghost_d = 0.0
		Vfx.body_ghost(visual, _ghost_color(), 0.55, 0.3)
		Vfx.blink_start(global_position, _dash_dir, lc)
		cam.fov_punch(3.5 if ground else 5.0)
		cam.add_trauma(0.06 if ground else 0.08)
	if ground:
		Sfx.play("dodge", -7.0, 1.0)
	return true
```

要点
- **不是瞬移，是一段高速位移**：`_dash_left` 米、`_dash_spd` 米每秒，由 `_dash(dt)`（L1400）每帧 `move_and_slide()` 走完，被挡住（走不到预期三成）提前 `_end_dash()`（L1418）。
- 距离 / 速度：`realm["blink"]` = 6,6,8,8,8,8,8,8 米；`realm["blink_spd"]` = 40,40,60,70,80,90,100,110（realm.gd L23-79，八个境界）。空中 8 米大约 0.07~0.13 秒。**地面是另一套**：3 米 / 30 米每秒的闪避（`DODGE_DIST / DODGE_SPD` L57 附近），全程无敌 `dodge_iframes()` L1340、有完美闪避 `perfect_dodge(src)` L1357（`Combat.slowmo(0.12, 0.38, 0.5)`）。
- 方向 = 摇杆 × `_fly_basis()`（空战含镜头俯仰）；没推摇杆 = 镜头前方（地面交战中 = 往后）。
- 次数：英雄档空战里扣 `dash_n`（上限 `DASH_MAX` 2.0，`DASH_REGEN` 2.2 秒回一次，L48-49 / L137）；冷却 `_blink_cd = 位移时间 + BLINK_CD_AIR(0.18)`（地面 `DODGE_CD` 0.12）。
- 英雄档 = LIGHT 模式（`_hero_realm()` L636）→ 闪现期间**化作光剑**：`_set_dun(true)`（L1436）；`_update_visuals`（L1805）→ `_update_morph`（L1923）里 `MORPH_DASH` 0.05 秒收细，`_morph >= 1` 时 `visual.visible = false`（L1936）；`body_root.scale` 横向缩到 0.1（L1860）。闪完 `Vfx.reappear`。光剑 / 起止特效颜色是 `Realm.line_color(realm)`（境界色，不是雷电色）。
- 空战里 `air.on_blink()`（air_melee.gd L3664）：打断当前招式回 `A.IDLE`、`_iframe = max(_iframe, 0.25)`、`Combat.clear_hitstop()`、`rig.play("f_idle")`；被打飞途中闪 = 受身（`combat_event "air_tech"` + PvP 保护）。
- 空战里能不能闪 `air.can_blink()`（air_melee.gd L465-479）：虚弱（`fruit.weak_t`）、`_fruit_lock()`、神识压制、**kit 的 `blink_locked()` 返回 true**、被擒 / 乱斗 / 投技 / 踏击起手、对波、倒地、被打飞未到受身时刻 → 都不能。

### 1.3 blink_press 钩子

- 位置：所有「能不能闪」的检查之后、扣 `dash_n` 之前。**返回 true = 这次闪现整个归 kit**：原版的扣次数、`_blink_cd`、`caster.cancel()`、`air.on_blink()`、位移、化剑、特效、镜头 `fov_punch / add_trauma`、地面闪避的无敌与完美闪避窗口**全都不会发生**，要的话 kit 自己补。
- 返回 false = 照常闪（kit 可以只借这个时机做点事，例：天羽 `blink_press()` 里 `_hover_end("blink")` 然后 `return false`，kit_tianyu_jianjue.gd L1149）。注意返回 false 之后还有一个会让闪现失败的条件：英雄档 + 空战 + 非 BLOWN + `dash_n < 1.0`。**所以 blink_press 被调到 ≠ 真的闪了，别在这里放残影。**
- 钩子的三个小函数（player.gd L1455-1474）：

```gdscript
func _kit_hook(m: String) -> bool:
	return kit != null and is_instance_valid(kit) and kit.has_method(m)
func _kit_drive(dt: float, want: Vector3) -> Variant:
	if not _kit_hook("drive_move"):
		return null
	return kit.call("drive_move", dt, want)
func _kit_jump() -> bool:
	return _kit_hook("jump_press") and bool(kit.call("jump_press"))
```

- 接管的现成样板（逐影飞星，kit_zhuying_feixing.gd L478-499，自己扣次数 / 冷却 / 调 on_blink）：

```gdscript
func blink_press() -> bool:
	if not _fruit_on() or _locked() or player.dead:
		return false
	if not _flick.is_empty():
		return true
	var s := newest_anchor()
	if s == null:
		return false
	if player.dash_n < 1.0:
		return false
	player.dash_n -= 1.0
	player._blink_cd = FLICK_DELAY + Player.BLINK_CD_AIR
	if player.st == Player.St.AIR:
		player.air.on_blink()
	...
	return true
```

- 真瞬移那一下（同文件 `_do_flick` L545-596，节选）：

```gdscript
	if player.visual != null:
		ZfFx.afterimages(player.visual, from, feet, aw, 5)      # 瞬移前照当前姿势拍残影
	player.global_position = feet
	if from.distance_to(feet) < 24.0:
		player.cam.warp_follow(Vector3.ZERO)      # 只挡住镜头架自己的「换位」判断，靠 cam_req.lag 滑过去
	else:
		player.cam.warp_follow(from - feet)
	player.velocity *= 0.5
	...
	player.face_now(yaw)
	player.air.face_yaw = yaw
	player.air.has_face = true
	player.air.target = host
	...
	HeroFx.send(player, FX_FLICK, c0, c1 - c0, (1.0 if host != null else 0.0) + (1000.0 if aw else 0.0))
```

  落点合法性：`player.solid_hit(a, b, step := 0.5, skip_a := 0.0, skip_b := 0.0) -> Vector3`（player.gd L710，新图实心格子，通畅返回 `Vector3.INF`）、`player.air.safe_spot(pivot, want) -> Vector3`（air_melee.gd L1584，失败 `Vector3.INF`）、`floor_y(p)`（kit_base.gd L291）。

### 1.4 不接管也能知道「闪了」：轮询 is_dashing()（推荐）

`Player._process`（L1477-1539）的顺序：

```
kit_drv = false
_blink_cd -= dt ; dash_n 回复
_blink_buf 里重试 blink()                 ← blink() 也可能更早在 _unhandled_input 里被调，都在 kit.tick 之前
melee.tick / caster.tick / air.tick / ult.tick
kit.call("tick", dt)                      ← kit_inherit.tick → 子类 _tick(dt)
fruit.call("tick", dt)
if ult.active … elif _dash_left > 0.0: _dash(dt) else match st { _ground / _takeoff / _fly / _air / _dive }
cam.set_speed(...) ; _air_boost_tick(dt) ; _update_visuals(dt)      ← 化剑收细、visual 隐藏在这里
```

所以在 kit 的 `_tick` 里：
- `player.is_dashing()`（L299，`_dash_left > 0.0`）**由 false 变 true 的那一帧**：`player.global_position` = 起点，姿势完好，`visual` 可见 → 当场拍残影。闪现那一帧 kit 一定能看到（blink 先于 kit.tick、`_dash` 后于 kit.tick），不会漏。
- 终点预估：`player.global_position + player.get("_dash_dir") * player.get("_dash_left")`（可能被墙截短）。
- **由 true 变 false 的那一帧** = 真实落点，放落雷 / 现身特效。
- 地面 3 米闪避也会触发同一个上升沿（要区分就看 `player.st == Player.St.GROUND`）。

建议写法（未实测）：

```gdscript
var _was_dash := false
var _prev_feet := Vector3.INF

func _tick(dt: float) -> void:
	...
	var dashing := player.is_dashing()
	if dashing and not _was_dash:
		_echo_here(player.global_position)            # 旧位置 + 当前姿势
	elif _was_dash and not dashing:
		_bolt_arrive(player.center())
	_was_dash = dashing
	# 不走 blink() 的瞬移（见 1.5）：和镜头架用同一个判据
	if _prev_feet != Vector3.INF and not dashing:
		var step := player.global_position.distance_to(_prev_feet)
		if step > player.velocity.length() * dt * 2.0 + 1.6 and step < 25.0:
			_echo_at(_prev_feet)                      # 姿势是瞬移后的，位置摆回上一帧
	_prev_feet = player.global_position
```

### 1.5 空战里不走 blink() 的瞬移

全在 `scripts/air_melee.gd`，都**不会**经过 blink() / blink_press：

| 做法 | 哪里 | 谁用 |
|---|---|---|
| `_flash_step(ang, lift := 0.0)` L1511，直接写 `player.global_position` | L1453 / L1481 / L1630 / L1631-1642 / L3386 | 瞬身反击、近处突进现身、绕身击 `rear`、高境界连段换位（英雄 flair = 1，不触发）、乱舞 |
| `player.warp_to(pos, yaw)`（player.gd L1381，自带 0.35 秒白色残影 + 细光 + `cam.warp_follow` + `fov_punch(6)`） | `_start_chase()` L1798/1816、`_vanish_counter()` L4284/4309（另有 `Combat.slowmo(0.14, 0.3, 0.4)`）、踏击 L2623 | 瞬身追击、瞬身、踏击 |
| `try_homing()` L1829 / `_start_dash(t, homing)` L1871 | 高速飞过去（`drive_vel`，`HOMING_SPD` 150 / `DASH_SPD` 78），不是瞬移 | 追身 |

要让这些也留雷电残影：只能按 1.4 末尾那样判跳变，或者监听 `player.melee.combat_event`（`air_vanish / air_chase`）。传承自己的招式里的瞬移（kit 直接写 `global_position`）在 kit 里自己调残影函数即可。

---

## 2 drive_move / jump_press

框架文档：`.claude/skills/inherit-forge/references/framework.md` 第十一节；规划表 `_tasks/inherit/batch_fan/PLAN.md` 第三节；自检 `_tasks/inherit/batch_fan/fan3c_selftest.gd`（`_t_drive / _t_jump / _t_blink / _t_cam / _t_touch / _t_stealth`）。

### drive_move(dt, want) -> Variant

- 返回 `Vector3` = 这一帧的速度（kit 全权，重力也归 kit）；返回 `null` = 照常。
- **地面**调用点 player.gd `_ground(dt)` L1613-1626（原文）：

```gdscript
	if not melee.drives_motion() and not slam_lock and not _downed:
		var kv: Variant = _kit_drive(dt, want)
		if kv is Vector3:
			kit_drv = true
			velocity = kv
			if Input.is_action_just_pressed("jump"):
				_kit_jump()
			move_and_slide()
			var kh := Vector2(velocity.x, velocity.z)
			if kh.length() > 0.5:
				_facing = lerp_angle(_facing, atan2(-velocity.x, -velocity.z), 1.0 - exp(-12.0 * dt))
				_bob += dt * kh.length() * 1.6
			return
```

- **空战**调用点 `_air(dt)` L1750-1779（原文节选）：

```gdscript
	if Input.is_action_just_pressed("jump"):
		_kit_jump()
	if air.drives():
		# 拳脚出招 / 突进 / 受击：位移交给招式；顿帧时原地定格
		if not Combat.frozen():
			velocity = air.drive_vel
			move_and_slide()
			...
		return
	...
	var want := dir * AIR_SPEED * (AIR_SPRINT if sprinting() else 1.0) * air.move_mul()
	...
	var kv: Variant = _kit_drive(dt, want)
	if kv is Vector3:
		kit_drv = true
		velocity = kv
		move_and_slide()
		if global_position.y < 0.0:
			global_position.y = 0.0
		return
```

- 限制
  - **`air.drives()` 为真时（出招 / 突进 / 受击）根本不问 drive_move**。要让 kit 驱动位移，得先让 `air.state` 回到 IDLE（玄铁 `_brace_begin` 里调 `air._to_idle()`），再用 `attack_locked() / blink_locked()` 把按键挡住。
  - 闪现期间（`_dash_left > 0`）走 `_dash(dt)`，不问 drive_move。
  - 接管时 `kit_drv = true`：空战不自动落地（要落地调 `kit_inherit.land_now(force := false)`）、疾行的遁光 / 镜头拉远不出（`_air_boost_tick` L1547 看 `kit_drv`）。
  - 空战里身体朝向：`_facing` 跟 `cam.yaw`，`air.has_face` 为真时跟 `air.face_yaw`（rate 30 / 12，L1826-1836）→ kit 驱动冲刺时每帧写 `player.air.face_yaw = atan2(-d.x, -d.z); player.air.has_face = true`。
- 样板：玄铁奔雷拳 `drive_move`（kit_xuantie_benleiquan.gd L1024-1081）：蓄力返回 `Vector3.ZERO`；冲锋返回 `d * spd`，起步 `spd *= clampf(t / 0.1, 0.35, 1.0)`，摇杆每秒限转角，贴地跟地形。落英回风 L779、飞花遁影 L291、天羽 L1120 也有。

### jump_press() -> bool

- 调用点：地面 L1619 / L1633-1635 / L1644，空战 L1752。返回 true = 这一下按跳归 kit。空战里按跳原本不做事，所以空战是白捡的一个键（触屏「飞」键可用 `btn_act("move") -> "jump"` 换成它）。

### kit_inherit.gd 的 3C 小工具（scripts/inherit/kit_inherit.gd L351-391）

```gdscript
const FORM_FLAG := 1 << 17 ; const STEALTH_FLAG := 1 << 18
func stick() -> Vector2                    # Input.get_vector("move_left","move_right","move_forward","move_back")
func stick_dir(flat := true) -> Vector3    # flat = 按 cam.yaw 的水平方向；false = player._fly_basis()（含俯仰）
func land_now(force := false) -> bool
static func ghost_alpha(root: Node, a: float) -> void   # 整棵子树 GeometryInstance3D.transparency
func m1_held() -> bool                     # Input.is_action_pressed("attack")
```

子类别再定义同名（`stick stick_dir land_now ghost_alpha FORM_FLAG STEALTH_FLAG`）。

---

## 3 镜头（scripts/camera_rig.gd，801 行）

常量：`BASE_FOV 62` · `MAX_FOV 118` · `PITCH_MIN -1.4 / PITCH_MAX 1.3` · `ZOOM_DEFAULT 8.0`（滚轮 / 双指 3~16）· `process_priority = 20`（在 Player 之后）· `cam.near 0.2 / far 4000`。

### 3.1 cam_req：软镜头请求

说明原文 L61-67：

```gdscript
##   dist（距离倍数，1）· height（取景中心抬高，米）· side（横向偏移，米，+ = 往右）· fov（视野加，度）· roll（侧倾，弧度）
##   pitch（只歪视角的俯仰，弧度，− = 往下看；不改 yaw / pitch 本身，飞行方向不受影响）· lag（0~1，取景中心慢跟）
##   focus（Node3D：双人取景，取景中心往两人中点挪、按距离拉远、快出画时轻轻转过去）· follow（Node3D：取景中心换成它）· rate（过渡快慢，缺省 4）
const REQ_ZERO := {"dist": 1.0, "height": 0.0, "side": 0.0, "fov": 0.0, "roll": 0.0, "pitch": 0.0, "lag": 0.0}
```

`_req_tick(dt)` L387-411 原文：

```gdscript
func _req_tick(dt: float) -> void:
	var rq: Dictionary = {}
	var kt: Node = target.kit
	if kt != null and is_instance_valid(kt) and kt.has_method("cam_req"):
		var r: Variant = kt.call("cam_req")
		if r is Dictionary:
			rq = r
	if rq.is_empty() and req_focus_k <= 0.0 and req_follow_k <= 0.0 and req == REQ_ZERO:
		return
	var w := 1.0 - exp(-maxf(float(rq.get("rate", 4.0)), 0.1) * dt)
	for key: String in REQ_ZERO.keys():
		var tv := float(rq.get(key, REQ_ZERO[key]))
		var v := lerpf(float(req[key]), tv, w)
		req[key] = tv if absf(v - tv) < 0.0005 else v
	...focus / follow：先 is_instance_valid 再判，follow 用节点的 center() + 0.25
```

读出来的规矩
- 每帧问一次；**没写的键 = 回到 REQ_ZERO**；所有键共用这一帧的 `rate`；各键没有上下限裁剪（kit 自己别给离谱的值；`fov` 最后会被夹在 30~122 度）。
- **`dt` 是被 `Engine.time_scale` 缩放过的**：慢动作里镜头过渡也跟着慢。子弹时间里要快，`rate` 写成 `14.0 / maxf(Engine.time_scale, 0.05)`。
- 想让镜头**快速回位**：招式结束后再返回几帧 `{"rate": 12.0}`（只有 rate，别的键都回零，按 12 回）。直接返回 `{}` 是按缺省 4 回（约 0.6 秒）。
- 自检断言（fan3c_selftest.gd）：rate 6 时 0.1 秒后 dist 走了约 45%。

### 3.2 机位怎么算（L476-600，关键两行原文 L584 / L591-592 / L599）

```gdscript
var fov_now := clampf(_fov + _punch + BOOST_FOV * be * minf(_boost_dir.length(), 1.0) + float(req["fov"]), 30.0, 122.0)
var pos := pivot + b * Vector3(1.25 * _shoulder - be * BOOST_LAG_S * _boost_dir.x + float(req["side"]), 0.3 + 0.25 * _shoulder,
		_dist * (1.0 - _push) * (1.0 + 0.12 * _air_k) * (1.0 + pull) * vdist * rq_dist)
pos = _occlude(pivot, pos, dt)
...
cam.rotation = Vector3(sx, sy, sz + float(req["roll"]))
```

- `pivot = target.global_position + Vector3(0, 1.45 + 0.35 * _air_k, 0)`，再加 `req.height`、focus / follow 偏移、`lag` 慢跟（L544-549：`_rq_piv.lerp(pivot, 1 - exp(-lerpf(30.0, 2.5, lag) * dt))`，跳变 ≥ 25 米直接跟上）、`_warp_off`。
- `_shoulder` 在 `St.AIR` 时趋于 1（L571）→ **空战默认机位 = 右肩后上方（右 1.25 米、上 0.55 米）**。`req.side` 是在这上面再加：+0.3 更靠右肩、−2.5 换到左肩。
- `_dist` 的目标 = `zoom ×（速度带来的拉远）`；锁着人时 `max(dist_t, lock_zoom)`（`lock_zoom` 由 `air_melee._upkeep_lock()` L3313 设成 `clampf(5.5 + sep * 0.05 + body_r * 0.6, 6.0, 8.5)`）。`req.dist` 是倍数：0.4 ≈ 身后 3 米多，2.0 ≈ 16 米上下。
- `_occlude`：被墙挡住时最近拉到 `OCCL_MIN` 0.9 米。
- `pitch`（L580-582）只歪视角，不改 `cam.pitch`，飞行方向 / 准星方向不变。**注意：`view_basis()` 不含这个歪角**，用了 `req.pitch` 的时候屏幕正中和 `view_basis()` 的前方不重合（蓄力瞄准时别用 pitch）。

### 3.3 即时冲击接口（L334-384，签名原文）

```gdscript
func add_trauma(v: float) -> void          # _trauma = min(_trauma + v, 1)，每秒退 1.7；抖动 ∝ trauma²
func fov_punch(deg: float) -> void         # 绝对值更大才覆盖；exp(-7 dt) 退回；+ 放宽（冲刺感）− 收窄（凝视）
func warp_follow(offset: Vector3) -> void  # 主角瞬移后调，offset = 旧位置 - 新位置，取景中心平滑追过去
func duel_hold(sec: float) -> void         # 接下来 sec 秒斗法镜头按住不自动转
func vertigo_pulse(v: float) -> void       # 遁光变焦脉冲 0~1
func impact(v: float) -> void              # 冲击帧 0~1（impact_k，每秒退 5，真实时间）
func kick_rush(v: float) -> void           # 速度线 / 速度模糊（rush_k = max，不封顶，每秒退 2.2，真实时间）
func push_in(v: float) -> void             # 镜头距离短促缩短 v（比例），exp(-9 dt) 弹回
func slam(power: float) -> void            # 压近 + 收窄 + 下沉回弹 + 震动
```

其它：`snap(yaw, pitch, zoom)` L320（硬设）、`look_basis()` L297、`flat_forward()` L301、`view_basis()` L256（= look_basis 退回触屏还没播完的转动，**要「画面上真正的朝向」就用它**）、`touch_look(dyaw, dpitch)` L227、`start_dolly(dur, fx)` L311。

现成用法参考：追身起步 `cam.fov_punch(12.0); cam.kick_rush(1.0); cam.add_trauma(0.14); _warp(c, 0.7)`（air_melee.gd `_start_dash` L1871 附近）；玄铁冲出 `cam.fov_punch(8.0); cam.add_trauma(0.25); cam.kick_rush(0.8); Combat.hitstop(0.04)`（L991）。

### 3.4 演出镜头 cine_k / cine_xf / cine_fov（L56-60、L604-608）

```gdscript
if cine_k > 0.001:
	var e := clampf(cine_k, 0.0, 1.0)
	e = e * e * (3.0 - 2.0 * e)
	global_transform = global_transform.interpolate_with(cine_xf, e)
	cam.fov = clampf(lerpf(cam.fov, cine_fov + _punch, e), 30.0, 122.0)
```

- `cine_k = 1` = 完全接管；跟随机位的 yaw / pitch 不受影响，演出结束直接混回去；抖动照旧叠在上面。
- air_melee 里的封装：`_start_cine(eye: Vector3, follow: Node3D, dur: float, fov: float, out := 0.25, fade_in := 0.0)` L4534、`_tick_cine` L4486、`_hand_cam()` L4511（交还前把 yaw / pitch 对到演出朝向 + `duel_hold(0.8)`）、`_end_cine()` L4523。都是私有的，kit 用就 `player.air.call("_start_cine", ...)`。
- 规矩（memory「No skill camera cuts」）：普通技能不切特写、不慢放；**觉醒 / 终结是过场级演出，要分镜** → cine 留给觉醒和终结，普攻连段用 cam_req。

### 3.5 斗法锁定镜头，和 cam_req 打不打架

- `air_melee._upkeep_lock()` L3313：`engaged()` 且目标活着、距离 < 80、没隐身 → `cam.lock = target; cam.lock_zoom = …; cam.duel = true`。
- 斗法里（`_duel_k`）：取景中心往对手偏 `(aim_of(lock) - pivot).limit_length(5.0) * 0.3~0.45`；`_duel_turn` 在鼠标 / 触屏 0.25 秒没动后才自动转（死区、角速度上限 3.2）；速度带来的拉远 / 放宽视野被收掉九成；主角一帧挪动 > `velocity.length() * dt * 2.0 + 1.6` 且 < 25 米判成「换位」→ 按住 0.55 秒不转；取景中心跳变自动记进 `_warp_off`（封顶 `WARP_MAX` 4 米），除非这一帧显式调过 `warp_follow`。
- **结论：是叠加，不打架。** cam_req 的 dist / height / side / fov / roll / lag 乘在 / 加在斗法机位上；`focus` 在斗法锁定时权重减半且不转 yaw。两点要留意：
  1. 斗法里瞬移 4 米以上，镜头 0.1 秒就追上，看不出「从哪闪到哪」→ 学逐影飞星：`cam.warp_follow(Vector3.ZERO)` + `cam_req` 给 `{"lag": …, "rate": 30.0}`。
  2. `kick_rush` 在斗法里只剩一半（`DUEL_RUSH := 0.5`，L602：`rush_view = rush_k * lerpf(1.0, DUEL_RUSH, _duel_k)`），要全强度给 2 倍的值。

### 3.6 现成的 cam_req 数字（照着起步）

| 场合 | 出处 | 值 |
|---|---|---|
| 蓄力下蹲 | 玄铁 L1685 | `{"dist": 0.93 - 0.05k, "height": -0.35, "fov": -4 - 2k, "rate": 7.0}` |
| 冲锋 | 玄铁 L1688 | `{"dist": 0.85, "height": -0.4, "fov": 12.0, "lag": 0.1, "roll": roll, "rate": 6.0}`（roll = `clampf(-turn_v * 0.05, -0.06, 0.06)`） |
| 过肩瞄准（悬停） | 天羽 L1164 | `{"side": 1.1, "height": 0.4, "dist": 0.62~0.7, "fov": -6.0, "lag": 0.08, "rate": 6.0}` |
| 终结：拉远抬高仰看 | 天羽 L1161 | `{"dist": 1.85, "height": 2.2, "pitch": 0.3, "fov": 6.0, "lag": 0.2, "rate": 3.5}` |
| 瞬移后慢跟 | 逐影 L607-609 | `{"lag": FLICK_LAG, "rate": 30.0}` + `{"fov": 5.0, "rate": 10.0}` |
| 双人取景 | 逐影 L610-612 | `{"focus": 对手节点}` |
| 取景中心交给别的节点 | 飞花 L298 | `{"follow": c, "dist": 0.9, "lag": 0.15, "rate": 7.0}` |
| 高速移动 | 落英 L798 | `{"lag": 0.5, "fov": -6.0 / 4.0, "dist": 1.15, "rate": 12.0}` |

---

## 4 后处理

### 4.1 谁在画

`scripts/main.gd`：`BLUR_SHADER / LINES_SHADER / WARP_SHADER` L25-27；`_mobile = _touch or OS.has_feature("web")` L123；`_apply_mobile_tier()` L465（`Vfx.lights = false; Vfx.lite = true`）；`_build_postfx()` L1509（CanvasLayer layer 1）；`_update_postfx(dt)` L1552-1593。

| 档 | 着色器 | 做什么 | 代价 |
|---|---|---|---|
| 桌面 | `shaders/speed_blur.gdshader` | 读屏。径向拖影（只在边缘，`mask = smoothstep(0.32, 0.95, r)`，`amt = strength * mask * 0.07`）+ 很弱的色散（没有单独的强度 uniform）+ 速度线（`strength > 0.25` 才出）+ 暗角 + `rush` 白速度线 + `impact` 空间破碎（保留原色，不闪黑白）+ `warp_k` 空间扭曲带边缘色散 | 12 采样 × 三通道 = 每像素 36 次 |
| 手机 / 网页 | `shaders/speed_lines.gdshader` | **不读屏**，只画速度线 + 暗角。没有真模糊、没有色散 | 便宜 |
| 手机 / 网页 | `shaders/impact_warp.gdshader` | 读屏 ≤ 2 次，冲击破碎 + 空间扭曲；`_warp_rect.visible = impact_k > 0.01 or wk > 0.0005`，只在那零点几秒开 | 开着时贵 |

### 4.2 驱动量（`_update_postfx` 摘要，非原文）

- `strength` ← `cam.blur_strength`（速度比 × 境界 fx，`clampf(k * (0.12 + 0.88 * _fx), 0, 1.3)`，再和 `0.75 * rush_view` 取大，camera_rig.gd L601-603）
- `rush` ← `cam.rush_view`；`impact` ← `cam.impact_k`；`shatter_r` ← `cam.impact_r`（0.95）
- `center` ← **主角**的屏幕位置（夹在 0.25~0.75）—— 冲击帧 / 速度线都以主角为心，不是命中点
- `warp_c` ← `Vfx.warp_pos` 投到屏幕；`warp_r = clampf(7.0 / dist, 0.1, 0.5)`；`Vfx.warp_k` 每帧按 0.25 / 秒退
- `tint` ← `Realm.line_color(player.realm)`（速度线染境界色，不是雷电色）

### 4.3 kit 能用的强度接口

- `player.cam.kick_rush(v)`：速度线 + 桌面的径向拖影。不封顶，每秒退 2.2；要维持就每帧调。斗法里减半。
- `player.cam.impact(v)`：冲击帧（空间破碎）。0~1。
- `Vfx.warp_pos / Vfx.warp_k`（vfx.gd L22 / L25）：**全局只有一个扭曲中心**。air_melee 的封装 `_warp(pos, k)` L1503：

```gdscript
var v := (WARP_BASE + WARP_STEP * realm_idx) * k      # 0.008 + 0.004 × 境界序号
if v > Vfx.warp_k:
	Vfx.warp_pos = pos
	Vfx.warp_k = v
```

  kit 里直接照这个写（先比大小再写），持续的扭曲每帧写一次。
- 局部的空间波动（世界里的面片，不占那个全局中心）：`Vfx.space_ring(pos, radius, color, dur := 0.5, strength := 0.05)` vfx.gd L1381（aura_warp：桌面折屏、手机画明暗波纹）；`CgFx.ring_warp(pos, normal, radius, col, dur := 0.45, strength := 0.07)` scripts/heroes/cg_fx.gd L315；`QiFx.wave(pos, radius, col, dur, inward, strength := 0.06, delay := 0.0, calm := 0.55)` scripts/qi_fx.gd L40（聚气 / 突破用的那个，memory 里用户点名「只要空间波动」）。
- 空间裂缝：`Vfx.space_crack(pos, color, size, branches, dur := 0.45, fork := 0.0)` L1114、`Vfx.rift(pos, facing, color, size := 1.0, dur := 0.35)` L1092、`Vfx.rift_collapse(pos, color, radius)` L1151。
- 闪电：`Vfx.lightning(from, to, color, width := 0.14, dur := 0.22, segs := 6)` L1047、`Vfx.thunder(pos, color, power := 1.0)` L1076。
- 黑白漫画冲击帧（读屏，CanvasLayer layer 30 + manga_frame 着色器）：每个传承的 fx 里都有一份 `static func manga(center_world: Vector3, dur := 0.18)`（例 fn_fx.gd L686、xb_fx.gd L701、zs_fx.gd L697）。memory「No flashing screen filters」：平时打击反馈**别用全屏黑白闪屏**，觉醒演出才用。

### 4.4 限制

- **景深已全局关掉**：camera_rig `_ready` 里建了 DoF 属性，但 main.gd L166 `cam.cam.attributes = null`（memory「Back blur, no DoF」）。「镜头模糊」不能靠景深。
- 手机档读屏着色器只许开零点几秒、要预热（memory「Mobile fullscreen shader cost」；warmup.gd 是预热入口，改它属于动共用文件）。
- 手机档 `Vfx.lights = false`：不许常亮点光。

---

## 5 准星与瞄准

- HUD 准星：`scripts/hud.gd` `_draw_cross()` L350（屏幕正中十字 + 中心点）、`_refresh_cross(p)` L361：

```gdscript
func _refresh_cross(p: Player) -> void:
	_cross.visible = p.st == Player.St.AIR
	...
	var locked := p.caster.aim_target() != null or (p.air.target != null and is_instance_valid(p.air.target))
```

  **只在空战显示**；有目标时变暖色收紧。没有给 kit 的换色 / 放大接口。
- 没有公共的「镜头射线打到哪」函数。现成写法 = `scripts/heroes/dragon_rider.gd` `_aim_point()` L1300-1327（私有，照抄）：

```gdscript
func _aim_point() -> Vector3:
	var cam := player.cam
	var eye: Vector3 = cam.cam.global_position
	var f: Vector3 = -cam.view_basis().z
	var best: Node3D = null
	var best_a := deg_to_rad(12.0)
	var at: Variant = player.air.get("target")
	if is_instance_valid(at) and at is Node3D and Proj.alive(at):
		var da := Proj.aim_of(at as Node3D) - eye
		if da.length() < 90.0 and da.angle_to(f) < deg_to_rad(22.0):
			return Proj.aim_of(at as Node3D)      # 锁着的目标在准星附近：就打它
	for e: Node3D in Proj.targets(player.get_tree()):
		var d := Proj.aim_of(e) - eye
		var dl := d.length()
		if dl < 4.0 or dl > 90.0:
			continue
		var a := d.angle_to(f)
		if a < best_a:
			best_a = a
			best = e
	if best != null:
		return Proj.aim_of(best)
	var p := eye
	for i in 45:
		p += f * 2.0
		if p.y <= _floor(p):
			return p
	return eye + f * 90.0
```

  kit 里把 `_floor(p)` 换成 `floor_y(p)`（kit_base.gd L291 = `HeroFx.floor_y(player, p)` = `cam.floor_fn(x, z)`）。它只查地面高度，**不查新图的实心方块**：射向墙 / 柱子要再用 `player.solid_hit(eye, 落点, 0.5)`（L710）截一次。地面步进是 2 米一步，落点要精确（武器插地）就在最后一步里再二分。
- 屏幕正中射线的另一种写法（金芒破邪 `_paint_scan()` kit_jinmang_poxie.gd L171）：`c3.project_ray_origin(sc)` / `c3.project_ray_normal(sc)`；它还自带一张准星界面 `jp_lock.gd`（要自己的雷电准星可以参考）。
- 其它方向工具：`kit_base.aim_dir(t: Node3D = null) -> Vector3` L199、`near_target(r)` L191、`player.air.aim_fwd()` air_melee.gd L3844、`player.air.pick_target() -> Node3D` L5171。
- 触屏瞄准：见 6.3。

---

## 6 触屏（scripts/touch_controls.gd，1000 行）

### 6.1 布局（`BUTTONS` L37-55，右下角锚点的偏移 / 半径）

| 键 | id / action | 位置 | 半径 |
|---|---|---|---|
| 攻 | attack | (-165, -165) | 86 |
| 御 | guard | (-335, -105) | 58 |
| 闪 | dash → action `"sprint"` | (-100, -335) | 54 |
| 技能 1（E） | shot | (-250, -330) | 56 |
| 技能 2（Z） | art | (-390, -255) | 56 |
| 技能 3（Q） | summon（英雄档 `HERO_POS`） | (-480, -130) | 52 |
| 技能 4（R） | ult（英雄档） | (-395, -410) | 52 |
| 觉 | awk → action `"gather"` | (-560, -290) | 50 |
| 果 | fruit | (-655, -215) | 50 |
| 换 | weapon | (-95, -465) | 54 |
| 飞 | move（右上） | (-80, 262) | 46 |

- 左 42% 宽、下 75% 高 = 摇杆（L345）；右半屏空白处拖动 = 转镜头（`LOOK_SENS 0.0052`，`cam.touch_look`），双指缩放 zoom 3~16。
- 按钮只是 `_fire(action, pressed)` 发 InputEventAction → **「攻」按住蓄力和键盘是同一条路**。
- `HERO_SLOT := {"shot": 0, "art": 1, "summon": 2, "ult": 3}`。

### 6.2 kit 能改的

原文 L172-186：

```gdscript
const KIT_BTNS := ["attack", "guard", "dash", "move"]
func _kit_btn(m: String, id: String) -> String:
	if not KIT_BTNS.has(id) or not _hero() or not player.kit.has_method(m):
		return ""
	return str(player.kit.call(m, id))

func _kit_ring(id: String) -> Array:
	...
	var v: Variant = player.kit.call("btn_ring", id)
	return v as Array if v is Array and (v as Array).size() >= 2 else []
```

- `btn_text(id) -> String`：换字（画在 L793-795）。返回 "" = 照常。
- `btn_act(id) -> String`：换**按下那一刻**发的动作（L327-331，松开发同一个）。例：天羽 `btn_act("move") -> "jump"`。
- `btn_ring(id) -> Array`：`[0~1, Color]`，在键外 r + 9 画一圈量条（L723-729）；`[]` = 不画。可以拿来画「雷矛蓄力进度」「残影还剩几秒」。
- 四个技能键：`touch_text(i)`（L796-797）、可选 `steer_state(i)` / `skill_energy(i)` / `skill_charges(i) -> Vector2i`、`steer_input(slot, x)`（L332 / `_skill_drag` L398：按住技能键横向拖，`x = clampf(v.x / 92, -1, 1)`，**只四个技能键、只横向**）。
- 闪键上方的两个小点 = `player.dash_n`（L696-704）。
- 攻键自带的提示字（反 / 踏 / 弹 / 追 / 擒 / 连点）在 `_draw_pad` L597 起。
- 字体坑：注释 L690「按钮字体是按用到的字裁的，不另加字」。网页版毛笔字体 `assets/fonts/MaShanZheng-Regular.subset.ttf` 是按脚本里的字符串字面量裁的子集；新按钮字（「雷」「矛」等）导出网页前要重跑 `python -I _tasks/ui_kit/font_brush_subset.py --write` 再 `--import`，否则是豆腐块。
- 自检：`tc.call("_kit_btn", "btn_text", "move")`、`_touch_down(4242, pos)`（fan3c_selftest.gd `_t_touch`）；整套 `python -I _tasks/trailer/run_hidden.py . _shots/fan3c_probe --resolution 1280x720 -- --fan3c-test --touch`。

### 6.3 「攻」按住蓄力的流程（scripts/air_melee.gd）

常量：`HOLD_T := 0.24` · `CHARGE_FULL := 0.7` · `CHARGE_MAX := 1.2`。

1. `_unhandled_input` L924：`St.AIR` 才收；按下 → `press_attack()` L967-994（对波 / 对拼 / 被擒连点、接波、弹气弹、法诀这些场合之后）→ `_m1_kit_press()` → `_consume()`；松开 → `_m1_kit_release()`。
2. tick 里（L3146-3197）：`_held` 累计；`_held >= HOLD_T and not _hold_used and Unl.has("charge")` → `_start_charge()` L1672（`rig.play("f_chg")`、`Vfx.cast_charge`、`cam.fov_punch(-4.0)`，`state = A.CHARGE`）；连段中按住 = `_start_charge(true)`。
3. 蓄力中松手、或蓄过 `CHARGE_FULL + CHARGE_MAX` → `_release_charge()` L1703（原文）：

```gdscript
func _release_charge() -> void:
	var k := clampf(_charge / CHARGE_FULL, 0.0, 1.0)
	var kind := _smash_kind if _auto_release >= 0.0 else _read_kind("fwd")
	_hold_used = true
	_chase = false
	if player.kit != null and is_instance_valid(player.kit) and player.kit.has_method("on_charge_release"):
		state = A.IDLE
		_t = 0.0
		if bool(player.kit.call("on_charge_release", k, kind)):
			return
	_start_smash(kind, k, true)
```

   - `k` = 0~1（蓄满 0.7 秒）；`kind` = 摇杆方向读出的重击种类。
   - 样板：天羽 `on_charge_release(k, kind)` kit_tianyu_jianjue.gd L223（→ `player.air.kit_move("tj0_cshot", player.air.target, false, true)`，否则 `super`）；苍鸿 kit_canghong2.gd L357。
   - `kit_inherit.on_charge_release` 缺省是转给英雄 kit。
4. 换 M1 的三个钩子（L997-1049，说明原文）：

```gdscript
#   m1_chain() -> Array    招式 id（kit 的 def.moves 里的，即 _layer_moves）；非空 = 这张表顶替英雄的 M1 连段（觉醒版就返回另一张）。
#                          表里的招照常走拳脚判定（dmg / aoe / launch……）、或 show / proj 交给 kit；
#                          第一招是 proj / root 的（远程 M1）= 远处的目标也原地出手、不冲过去。用 kit 表时英雄的空中连击 j1~j3、摇杆派生不接。
#   m1_press() -> bool     每按一下「攻」先问 kit：true = kit 自己做了（不出连段、不进缓冲、按住也不转蓄力）；false = 照常
#   m1_release()           松开「攻」（kit 有这个方法就每次都调）
```

   `_consume()` L1058 开头：`player.caster.channeling or player.is_dashing()` → 不出招；kit 的 `attack_locked()` 返回 true → 不出招（按键留在缓冲里）。
5. kit 出招的入口 `kit_move`（L5176，原文签名）：

```gdscript
func kit_move(id: String, t: Node3D = null, opener := false, pick := true) -> bool
```

   HURT / BLOWN / CRUSH / DOWN / CLASH / BRAWL / GRABBED / THROW / DEAD / STOMP / **CHARGE / SMASH** 状态返回 false；ATTACK 还没判定也返回 false；没目标时 `face_yaw = player.cam.yaw`。
6. 地面上按攻 / 御：`player_melee._to_air_combat()`（player_melee.gd L348）→ `enter_air_combat()` → `air.press_from_ground(true)`（L916）—— 英雄档地面不打，直接腾空进空战。所以 M1 连段只需要考虑空战。

触屏瞄准的硬限制：按住「攻」的那根拇指不能同时转镜头；攻键没有拖动接口（要加得改共用的 touch_controls.gd）。左手摇杆是空闲的（蓄力时 `stick()` 可读）。

---

## 7 Player 状态量与模型

### 7.1 状态

- `enum St { GROUND, TAKEOFF, FLY, AIR, DIVE }`（player.gd L26）。传承只在 GROUND / AIR 活着：转 FLY / DIVE → `fruit_layer.tick` 里 `end("left_air")`（fruit_layer.gd L464 起；落到地面不结束）。`toggle_flight()` L1064 会转 FLY。
- `dead`（L106）· `is_downed()`（L782，`_downed` L130）· `kit`（L115）· `fruit`（L120）· `dash_n`（L137）· `_blink_cd`（L136）· `_dash_left / _dash_dir / _dash_spd`（L146 起）· `kit_drv`（L1460）· `dun_active`。
- `center()` L238 = `global_position + Vector3(0.0, 0.95, 0.0)`；`global_position` = 脚底。
- `face_now(yaw)` L243；`set_invuln(t)` L743；`is_light_mode()` L286；`_height_above_ground()` L1101；`take_air()` L1184；`enter_air_combat()` L1203；`_land()` L1264；`stop_dash()` L1371。
- 空战状态 `player.air.state`：`enum A { IDLE, RUSH, ATTACK, CHARGE, SMASH, GUARD, HURT, BLOWN, CLASH, GATHER, DOWN, DASH, CRUSH, DEAD, THROW, GRABBED, BRAWL, STOMP }`（air_melee.gd L52）；公开量 `state / move_id / target / drive_vel / has_face / face_yaw / awaken / awake_t / rig / sup_t`。
- kit 侧的状态判断：`_fruit_on()`、`_locked()`、`_aw(i)`、`_look_aw()`、`_gen`（每次吃下 +1，延时回调要认它 + `is_instance_valid`）—— 都在 kit_inherit.gd。

### 7.2 模型层级（`_build_body()` L345）

```
Player (CharacterBody3D, 原点 = 脚底)
└ visual            （rotation.y = _facing；化剑时 visible = false）
   ├ body_root      （前倾 / 侧倾；化剑时 scale 横向缩到 0.1；砸地压扁）
   │  └ spin        （position.y = SPIN_Y 0.95；rotation = air.spin_euler()，招式的翻身 / 后空翻转的是它）
   │     └ holder   （position.y = -SPIN_Y）
   │        └ hero : VoxelHero   （VoxelHero.new({}, true, false, realm_idx, HeroSkin.player_key())）
   └ foot_sword
```

- `hero`（scripts/voxel_hero.gd）：方块关节 `arm_l / arm_r / leg_l / leg_r / head` 驱动蒙皮模型「阿拉灯」（`hero.skin`，scripts/hero_skin.gd，Skeleton3D）。`hero.set_flash(v)` L306、`hero.set_glow(v, color)` L320、`hero.set_outline(k, color)` L332（觉醒描边，和 PvP 锁定红描边共用）、`skin.set_line(k, color, width := 0.026, whiten := 0.25, flicker := 1.0)` hero_skin.gd L880（影子网格带 meta `"shenshi_ghost"`）。
- 后空翻：转 `spin`（绕身体中心 0.95 米处转，不会脚底画圈）。招式姿势走 `air.rig.play(seq)`（poses 表）。

### 7.3 把当前姿势拍成静态残影

**路一：`Vfx._ghost_node`（vfx.gd L803，原文）**

```gdscript
static func _ghost_node(src: Node3D, color: Color, alpha: float, pivot: Vector3) -> Node3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	var g := Node3D.new()
	g.set_meta("mat", m)
	root.add_child(g)
	g.global_position = pivot
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.has_meta("shenshi_ghost"):
			continue
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		if mi.skin != null and DisplayServer.get_name() != "headless":
			var baked := mi.bake_mesh_from_current_skeleton_pose()
			if baked != null and baked.get_surface_count() > 0:
				c.mesh = baked
		c.material_override = m
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(c)
		c.global_transform = mi.global_transform
	return g
```

- 调用方负责释放；材质在 `g.get_meta("mat")`；**挪 / 缩放 g 就带着整个剪影走**。
- 包好的一次性版本 `Vfx.body_ghost(src, color, alpha := 0.5, dur := 0.28)` L795（tween 淡掉后自删）。
- 用法样板 `ZfFx.afterimages(src, from, to, aw, n := 4)`（zf_fx.gd L345-361）：`_ghost_node(src, col, alpha, src.global_position)` 之后 `g.global_position = at`；手机档数量减半；离镜头 3 米内不画。
- 缺点：半透明不受光的纯色片，叠起来发灰；`is_visible_in_tree()` 为假（已化剑隐藏）就什么都拍不到；headless 不烘骨骼。

**路二：`FdFx.mesh_copy`（scripts/inherit/feihua_dunying/fd_fx.gd L360，原文签名）**

```gdscript
static func mesh_copy(src: Node3D, mat: Material, parent: Node3D = null) -> Node3D
```

- 一样的烘法，但整体换成**传入的材质**（可以是自己的雷电着色器：实心硬色阶 + 边缘电弧 + 按噪声崩掉），返回节点原点 = src 脚底。只看 `mi.visible` 和 src 以下各级祖先的 `visible`（**src 自己被隐藏也照拍**），跳过 meta `"shenshi_ghost"` / `"fd_part"`。
- 现成的「站得住的分身」：`fd_clone.gd`（172 行）`static func make(src, aw_on, sec, at_feet, face, center_off, is_remote := false, id := 0) -> Node3D`，`_build` 里 `FdFx.mesh_copy(src, _mat, self)`；材质 `FdFx.shade_mat(aw: bool, mode := 0, alpha := 1.0)` L58。
- 规矩：共用脚本只 `load` 不 `preload`、别的传承的 fx **照抄一份到自己的 fx 里**（framework 第十节：一枚传承一个文件夹，不互相依赖）。

**远端（对手机器上）怎么出残影**：`HeroFx.send(player, kind, pos, dir, roll := 0.0)`（hero_fx.gd L64）→ 远端走 kit 的 static `remote_fx`；飞花遁影的样板：`_puppet_at(pos, r)`（kit_feihua_dunying.gd L1040，遍历 group `"remote_players"`）找到木偶，`pp.get("hero")` 当 src 建残影（L1062-1090）。远端木偶位置是 `lerp(want, 1 - exp(-14 dt))`、跳变 ≥ 30 米才硬切（remote_player.gd `push_state` L364），所以远端看本机闪现是一段快速滑动、比本人晚 0.1~0.2 秒 —— 远端残影用消息里带的旧位置摆，别用木偶当前位置。

---

## 8 对雷神传承意味着什么

### 8.1 闪现残影（每次瞬移带雷电、原地留 2 秒残影、可联动）

推荐接法
1. **不写 blink_press（或只返回 false）**，在 `_tick` 里轮询 `player.is_dashing()` 上升沿拍残影、下降沿放落雷（1.4 节）。零侵入，地面闪避的无敌 / 完美闪避、空战受身、次数冷却全部原样。
2. 残影用路二（自己 fx 里抄一份 `mesh_copy` + 自己的雷电着色器材质）：2 秒的东西用半透明纯色片会糊，实心硬边 + 电弧边 + 末尾按噪声崩掉更贴项目的动漫渲染风（memory「Anime-style inherit VFX」：不半透明）。
3. kit 里存一张表 `_echoes: Array`，每项 `{node, pos(脚底), center, yaw, t}`，`_tick` 里倒计时、到点崩掉；**设上限 3 个**（空战两次闪现 + 一次招式瞬移），超了先崩最老的。联动接口就是这张表：后续技能读 `_echoes` 取位置（例：从残影处射出雷矛 / 和残影换位 / 残影之间连电弧 / 引爆）。换位时用 1.3 节那套真瞬移写法（`global_position` + `warp_follow` + `face_now` + `air.face_yaw / has_face`）。
4. 上升沿同时给一点镜头：原版已经有 `fov_punch(6 + 12fx)` 和 `add_trauma`，雷神只需叠 `Vfx.lightning(旧 center, 预估终点, col)` + 小的 `space_ring`，别再加抖动。
5. 联机：上升沿 `HeroFx.send(player, FX_ECHO, 旧脚底, _dash_dir * dist, …)`，远端 `remote_fx` 里 `_puppet_at` 取木偶 `hero` 建同样的残影。

坑
- **blink_press 被调到 ≠ 闪成功**（后面还有 `dash_n < 1.0` 的失败口），别在里面放残影。
- **疾行中再闪**：长按 Shift 疾行时已经化作遁光（`_update_visuals` L1816：`st == St.AIR and _boost_on …` → `want = true`），此时 `visual.visible = false`、`body_root.scale` 横向 0.1。`_ghost_node` 拍不到；`mesh_copy` 拍得到但是被压成细条。处理：拍之前看 `float(player.get("_morph")) > 0.3` → 不拍人形，改放一道人形高度的雷柱；或者自己的拷贝函数里把 `body_root` 的缩放除掉（`rel = player.body_root.global_transform.affine_inverse() * mi.global_transform`，再乘一个不带缩放的 `Transform3D(Basis(Vector3.UP, 朝向), 脚底)`，未实测）。
- 默认闪现的光剑 / 起止环是**境界色**（`Realm.line_color`），和雷电白蓝不一定搭。要整体换掉 = `blink_press` 接管，至少要自己补：`dash_n -= 1.0`、`player._blink_cd`、`player.air.on_blink()`（否则招式不打断、没有受身和 0.25 秒无敌）、落点合法性（`solid_hit / safe_spot / floor_y`）、镜头 `warp_follow`。**地面那一下建议永远返回 false**（地面闪避的无敌 `_dodge_age`、完美闪避、`melee.on_dodge()` 都是 Player 私有流程，接管就丢）。
- 瞬身 / 瞬身追击 / 瞬步 / 踏击不走 blink()，要覆盖得另判（1.5 节）；`warp_to` 自己会留一个 0.35 秒的白残影，叠上雷神的会有两个。
- 地面闪避冷却只有 0.22 秒左右，连闪会刷出一串残影 → 上限必须有；手机档每个残影是一次骨骼烘网格（`bake_mesh_from_current_skeleton_pose`），别每帧烘。
- PvP 规矩（framework 第十三节）：对手要能「闪现躲」的招，从出手到判定至少 0.4 秒。残影联动技如果是瞬发伤害要留前摇。

### 8.2 越肩猛冲镜头（蓄力 → 暴起猛冲，镜头模糊 + 空间波动）

推荐接法（全部用软镜头，不切演出镜头）
1. 结构照玄铁奔雷拳：`_brace`（蓄力）→ `_rush`（冲）。进蓄力时 `player.air._to_idle()` + `player.air.rig.play("<蓄力姿势>")`，`attack_locked() / blink_locked()` 返回 true；`drive_move` 蓄力返回 `Vector3.ZERO`、冲锋返回 `d * spd`（起步 `clampf(t / 0.1, 0.35, 1.0)` 的缓起就是「蓄力后再猛冲」的手感），每帧写 `player.air.face_yaw / has_face`。
2. 镜头 `cam_req()`（数值是起点，未实测）：
   - 蓄力：`{"dist": 0.55, "side": 0.25, "height": -0.3, "fov": -8.0, "rate": 9.0}` —— 贴到右肩后、收窄视野，像弓拉满。
   - 冲出：`{"dist": 0.42, "side": 0.3, "height": -0.4, "fov": 16.0, "lag": 0.12, "roll": ±0.05, "rate": 14.0}` —— 视野猛放宽、取景中心慢半拍（人往画面里冲）。
   - 命中 / 结束后再给 4~6 帧 `{"rate": 12.0}` 快速回位。
   - 被插着武器的对手用 `"focus": 对手` 保在画里（斗法锁定时 focus 权重减半，够用）。
3. 冲出那一帧：`cam.fov_punch(10.0)`、`cam.kick_rush(1.6)`（斗法里会减半，所以给大点；冲刺期间每帧 `kick_rush(1.2)` 维持）、`cam.add_trauma(0.2)`、`Combat.hitstop(0.04)`；空间波动：起点一个 `space_ring` / `QiFx.wave`，身上每帧 `Vfx.warp_pos = player.center(); Vfx.warp_k = max(...)`（照 `air_melee._warp` 的写法）。
4. 不想自己驱动位移的备选：招式表里的 `lunge / lunge_v / reach` 吸附（走 `air.drive_vel`），但那样 `air.drives()` 为真、镜头和转向都没法细调 —— 这一段是整套连段的戏眼，建议走 drive_move。

坑
- `req.dist` 0.4 时机位离人 3 米多，背后有墙会被 `_occlude` 再往里拉（最近 0.9 米），窄处会贴脸；`height` 别给太低。
- 手机档**没有真的径向模糊和色散**，`kick_rush` 在手机上只是白速度线 + 暗角。用户参考图那种强色散 + 横向镜头光斑，手机上要靠 kit 自带一张叠层（读屏的只开零点几秒 + 预热；横向光斑可以做成不读屏的加色条带，便宜）。
- 速度线染的是境界色（`tint`），不是雷电色；以主角屏幕位置为中心。
- `kick_rush` 每秒退 2.2 是真实时间，`fov_punch` 的衰减和 cam_req 的 rate 是游戏时间 —— 和慢动作混用时节奏会错开。
- 全局只有一个 `Vfx.warp_pos`：对手的招也会抢。重要的空间波动用世界里的 `space_ring / ring_warp / QiFx.wave` 面片更稳。
- 景深已关，「镜头模糊」不能指望 DoF。

### 8.3 子弹时间 + 镜头快速拉远 + 蓄出一把弹射

推荐接法
1. 慢动作：`Combat.slowmo(low := 0.15, hold_sec := 0.4, ramp := 0.45)`（scripts/combat.gd；当帧 `Engine.time_scale = low`，真实时间 hold 后回 1；提前收 `Combat.slowmo_release(ramp := 0.14)`；`Combat.slowmo_k()` 读当前倍率）。现成用例：瞬身 `Combat.slowmo(0.14, 0.3, 0.4)`、完美闪避 `Combat.slowmo(0.12, 0.38, 0.5)`。
2. 拉远用 cam_req：`{"dist": 2.0, "height": 0.8, "fov": 8.0, "focus": 被踢飞的对手, "rate": 14.0 / maxf(Engine.time_scale, 0.05)}` —— **rate 必须除以 time_scale**，否则 0.15 倍速下 14 的 rate 只相当于 2，拉不出来。回位同理。
3. 后撤那一段用 `drive_move`（返回 `-踢飞方向 * 速度`，按 `stick_dir()` 定方向），或者真瞬移 + 残影（顺便触发 8.1 的联动）。
4. kit 里所有计时器用的 `dt` 也是被缩放的：子弹时间里「快速蓄出一把武器」的蓄力时长要按真实时间算就自己除回去（`dt / maxf(Engine.time_scale, 0.05)`）。

坑
- **`Combat.slowmo` 改的是本机全局 `Engine.time_scale`**：联机 PvP 里只慢自己这台，对手那边照常动 —— 等于自己在这零点几秒里对外界反应变慢（对手的招在自己屏幕上也慢，但对手机器上没慢）。现有瞬身 / 完美闪避也是这样用的（0.3~0.5 秒），量级内可接受；再长就是给对手白送时间。建议真实时间 ≤ 0.35 秒，且只在命中确认（踢飞成立）后才进。
- 项目规矩「普通技能不切特写、不慢放」（memory「No skill camera cuts」）和这次用户点名的子弹时间冲突 → 属于用户这次的明确要求，但要控制在连段第五段这一处，别扩散到每一下。
- `Combat.hitstop(sec, scale := 0.03)` 只冻用 `Combat.cdt()` 的战斗对象，不动 `time_scale`，和 slowmo 是两回事；`on_blink` 会 `clear_hitstop()`。
- 拉到 2 倍距离时斗法锁定的 `lock_zoom` 6~8.5 → 12~17 米；小图 / 擂台里可能被 `_occlude` 挡回来。

### 8.4 蓄力瞄准（前方缓慢凝结雷电 → 对准准星爆射 → 撕裂空间 → 插地破坏地形）

推荐接法
1. **走原生蓄力状态 + `on_charge_release(k, kind)` 覆盖**（6.3 节）：按住 0.24 秒进 `A.CHARGE`，松手 / 蓄满 1.9 秒自动放，`k` 0~1 直接拿来当威力和雷矛大小。「缓慢凝结」的画面在 `_tick` 里看 `player.air.state == player.air.A.CHARGE` 来驱动（进度可读 `float(player.air.get("_charge")) / 0.7`，私有量，读之前判空）。这样连段中按住转蓄力、被打断、PvP 的起手规则都原样。
   - 备选：`m1_press()` 返回 true 全接管 —— 能换姿势 / 时长 / 移动锁定，但点按和长按的区分、连段缓冲都要自己写，代价大，不推荐作为第一版。
2. 瞄准点：照抄 `_aim_point()`（5 节）—— 锁着的目标在准星 22° 内就打它（触屏玩家靠这个），否则准星视线落地点，否则 90 米外。再用 `player.solid_hit(雷矛起点, 落点, 0.5)` 截实心方块。
3. 蓄力镜头：`{"side": 0.6~1.1, "dist": 0.65, "fov": -6.0, "lag": 0.08, "rate": 6.0}`（天羽悬停瞄准那组），把人让到画面左下、准星前方腾空；**别用 `pitch`**（会让屏幕中心和 `view_basis()` 错开，准星不准）。
4. 雷矛凝结位置：`player.center() + (-cam.view_basis().z) * 1.6 + 右 * 0.4` 一类，朝向对准瞄准点；每帧重算（玩家蓄力时可以转镜头）。
5. 飞行 / 命中：弹道走 kit 的 `on_proj` / 自己的节点；沿途空间撕裂用 `Vfx.space_crack / Vfx.rift` 串起来再 `rift_collapse` 闭合；落地 `blast(pos, radius, power := 1.0, dir := Vector3.ZERO)`（kit_base.gd L272，destruct 炸坑）或 `trench(from, to, width, power := 1.0)`（L281 犁沟），然后在落点立一把插地的雷矛节点（它可以进 8.1 的 `_echoes` 同一套「场上锚点」表，给后续技能联动）。
6. 触屏：`btn_text("attack")` 蓄力时换字（「矛」/「放」）、`btn_ring("attack")` 画蓄力进度圈；摇杆 `stick()` 在蓄力时可以拿来微调（比如左右偏几度），因为蓄力时 `drive_move` 可以返回 `Vector3.ZERO` 把移动锁住。

坑
- **触屏上按住「攻」的拇指转不了镜头**，攻键没有拖动接口 → 没锁到人时只能朝当前镜头方向射。自动瞄准（22° / 12° 那两档）是手机上的主要瞄法，必须有。要「按住攻键拖动瞄准」得改 touch_controls.gd（共用文件，需负责人拍板）。
- HUD 准星只在空战显示、没有换色接口；要雷电样式的蓄力准星得 kit 自己加一张（先例 `jp_lock.gd`）。
- `Unl.has("charge")`：蓄力是按等级解锁的（unlocks.gd），没解锁的号按住不会进蓄力。神阶传承的持有者一般够级，测试模式默认全开，但自检别在低级号上跑。
- `kit_move` 在 CHARGE / SMASH 状态返回 false —— `_release_charge` 已经先把 `state = A.IDLE` 再调 `on_charge_release`，所以在回调里直接 `kit_move` 是可以的（天羽就是这么做的）。
- 按住护体 0.7 秒无预告会松成聚气（framework 第十三节的 PvP 坑），和「按住攻」无关，但别把蓄力做到「御」上。
- `floor_y` 只知道地形高度，不知道新图里摆的实心方块；「射到地上插住」在平台 / 墙面上要靠 `solid_hit` 的命中点。

### 8.5 其它顺手记下的

- 传承期间转 FLY / DIVE 会让传承以 `left_air` 结束（fruit_layer.gd）；`btn_act("move") -> "jump"` 可以把右上角「飞」键换掉，顺便防误触起飞。
- 地面状态不结束传承，但地面按攻 = 直接腾空进空战，所以整套 M1 只做空战版即可。
- 普攻第一段「没命中就冲过去捡武器」：冲过去用 `drive_move`（要先 `air._to_idle()`），或真瞬移；武器节点自己存位置。
- 第四段「按摇杆朝向踢飞、反方向后撤」：方向用 `stick_dir(false)`（含俯仰）或 `stick_dir()`（水平）；没推摇杆时给个缺省（镜头前方）。
- 状态同步位：第 17 位 `FORM_FLAG`、第 18 位 `STEALTH_FLAG`（`net_bits()`），不加 `@rpc`，特效同步一律 `HeroFx.send` + static `remote_fx`。
- 自检入口：3C 通用 `--fan3c-test`；双开 PvP `python -I _tasks/inherit/pvp/run_inh_pvp.py <id>`（memory：每个传承都要双开真联机实测；自动化联机别打扰正在玩的人）。

---

## 9 没查清的

- `scripts/destruct.gd` 的 `blast / trench` 细节（坑多大、联机怎么同步、手机档上限）—— 只看了 kit_base 的两个包装签名。
- `InheritCine` / 觉醒演出（`AwakenCine`）怎么摆镜头 —— 属于演出那张地图。
- 远端木偶在本机闪现时会不会显示光剑形态（remote_player.gd 没细读这一段）。
- `_start_charge()` 里 `Vfx.cast_charge` 的蓄力光能不能关 / 换色（只看到调用，没读实现）；`player.air._charge` 是私有量，名字以后可能变。
- `_tasks/inherit/leishen_zeus/` 下已有别的代理建的 `tools/gpu_run.py`，没读（不属于本步骤）。
- 手机真机上 `bake_mesh_from_current_skeleton_pose()` 一次要多久没量过；3 个残影上限是保守估计。
