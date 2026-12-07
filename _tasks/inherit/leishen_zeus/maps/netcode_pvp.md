# 雷神宙斯（leishen_zeus）—— 联机表现 + 真人 PvP 规则地图

只读摸底，2026-12-07。范围：命中包怎么走、真人对打的连段 / 保护规则、麻痹能做到多长、远端画面怎么发、状态位、时间缩放、瞬移先例、伤害封顶。
每条结论后面是出处（文件 + 行号 + 函数）。行号是这次读到的工作区版本（分支 raid-block-world，有未提交改动），动手前用函数名再定位一次。

目录

- 0 速览（先看这页）
- 1 命中包全链路
- 2 真人连段规则 + 雷神五段普攻的时间线推演
- 3 麻痹对真人能做到什么
- 4 远端画面：HeroFx / 姿势 / 插在人身上的矛 / 残影 / 地形破坏
- 5 状态位布局（pvp_flags / net_bits）
- 6 时间缩放（子弹时间）和联机
- 7 瞬移类先例和对手的反制
- 8 伤害封顶和单位换算
- 9 雷神传承 PvP 设计约束清单（必须 / 建议）
- 10 双开剧本必须验证的条目
- 11 没查清 / 需要负责人定的

---

## 0 速览

1. 判定在攻方机器上、对着一个落后 0.1~0.2 秒的木偶做；挡 / 瞬身 / 硬直 / 保护全在挨打那台机器上结算。打真人时 `_hit_one` 只会回 0（包发出去了）或 -1（对方在保护里 / 死了 / 是队友），**永远不知道他挡没挡**。
2. 命中包过网只带 `dmg / dir / kb / heavy / launch / ranged` 加一张白名单 `brk / pstun / freeze / sum / sup / fj / inh / chip`。`stun`、`contact` 和任何自定义键都不过网。
3. 真人的硬直不是 `stun`：轻击固定 0.34 秒、重击（打飞）0.75 秒，想更长只有 `pstun`（上限 1.4 秒，**只在轻击上生效**）和 `freeze`（上限 2.5 秒，但画面写死是冰壳）。
4. 擂台里 0 伤害的命中包整包丢掉，连同硬直 / 击退一起没了；爆发余量（26 点）用光时也一样丢。
5. 一套连段的硬上限：12 拍 / 3.2 秒 / 3 次打飞，到了就自动挣脱 + 1 秒保护。第 6 拍起硬直开始打折。
6. 真打飞（`launch` 是 `"fwd" / "up" / "down"`）落定后给 1 秒起身保护；`heavy: true` 但不带 launch 不给保护、也不计打飞次数，但飞行时间吃连段打折。
7. 挨打的人三条出路：硬直里闪现（HURT 状态可以闪，耗一格闪现）、挣脱（挣脱条 ≥ 1，按护体）、被打飞 0.22 秒后受身（免费，给 1 秒保护）。
8. 子弹时间是 `Engine.time_scale`，只慢自己这台机器；对手按真实速度继续动，他的硬直按他的真实时钟走。
9. 远端画面只有一条路：`HeroFx.send(player, kind, pos, dir, roll)`（不可靠广播，一个编号 + 两个向量 + 一个浮点），远端在静态函数 `remote_fx` 里画。雷神排在名录第 49 位（下标 48）时编号段是 2440~2469，最多 30 种。
10. 姿势只同步「名字 + 计数器」，15 次 / 秒；身体只同步朝向（yaw）。后空翻要写进姿势关键帧（`bp`），不能靠代码转 `visual`。
11. 闪现本身不发任何联机事件，木偶只是按 14/秒 的插值滑过去。残影 / 雷电必须传承自己发 HeroFx。
12. 地形破坏走 `blast` / `trench` 自动同步，远端 `remote_fx` 里不要再调一次。

---

## 1 命中包全链路

### 1.1 调用链

```
kit_inherit._hit_one(e, info)                 scripts/inherit/kit_inherit.gd 257-268
  → info["inh"] = true；dmg × fruit.dmg_k(pvp)
  → kit_base._hit_one(e, info)                scripts/kit_base.gd 250-261
      → e.air_hit(player, info)               scripts/remote_player.gd 721
          → _send(info)                       scripts/remote_player.gd 695-717
              → net.raid.net_deal_hit(self, peer_id, info)
                    擂台 scripts/arena_duel.gd 698-707 ／ 大世界 scripts/raid_manager.gd 1013 起
                  → net.send_hit(peer, info)  scripts/net.gd 1034-1057
                      → _hit.rpc_id(...)      可靠 RPC，scripts/net.gd 1060-1093
——— 以下在挨打的那台机器 ———
                          → raid.net_take_hit(src, from, dmg, dir, kb, heavy, launch, ranged)
                                擂台 arena_duel.gd 710-733 ／ 大世界 raid_manager.gd 至 1072
                              → player.air.receive_attack(src, info)   scripts/air_melee.gd 4113-4196
                                  → _hurt(...)                         scripts/air_melee.gd 4336-4409
```

入口函数原样（`scripts/kit_base.gd`）：

```gdscript
func hit_area(center: Vector3, radius: float, info: Dictionary, skip: Array = []) -> int        # 行 209
func hit_line(from: Vector3, dir: Vector3, length: float, width: float, info: Dictionary, skip: Array = []) -> int   # 行 228
func _hit_one(e: Node3D, info: Dictionary) -> int:                                               # 行 250-261
	# 缺省 stun 0.6 / kb 6.0 / heavy false / launch ""
	if e.has_method("air_hit"):
		return int(e.call("air_hit", player, info))
	return Proj.hurt(player, e, float(info.get("dmg", 0.0)), info["dir"] as Vector3, _col(), bool(info["heavy"]))
func units(u: float) -> float: return player.air._base() * u      # 行 301；_base 含觉醒 ×1.3（air_melee.gd 663-664，AWAKE_DMG 行 94）
```

`Proj` = `preload("res://scripts/spell_projectile.gd")`（kit_base.gd 行 13）。任务书里写的 `scripts/proj.gd` 不存在。

### 1.2 攻方端：`remote_player._send`

```gdscript
func _send(info: Dictionary) -> int:            # scripts/remote_player.gd 695-717
	if mate or not is_alive() or net == null or net.raid == null: return -1
	if protected(): return -1
	if float(info.get("sup", 0.0)) > 0.0 and float(info.get("dmg", 0.0)) <= 0.0:
		if net.has_method("send_hit"): net.send_hit(peer_id, info)     # 纯压制：绕过 net_deal_hit 直接发
		return 0
	var lk: Variant = info.get("launch", "")
	if not (lk is String) or not ["fwd", "up", "down"].has(lk):
		if pvp_rules: info = info.duplicate(); info["launch"] = ""
	elif pvp_rules: _launch_until = _clk() + 0.3
	_flash = 1.0
	net.raid.net_deal_hit(self, peer_id, info)
	return 0
```

要点：

- 返回值只有 0 / -1。-1 = 队友 / 死了 / 没联机 / **对方在保护里**（`protected()` 行 754：`not mate and _clk() < _prot_until`，由对方发来的 `net_protect` 设）。
- `launch` 只认字符串 `"fwd" / "up" / "down"`，别的一律清空。`Proj.hurt` 填的 `"launch": 0.0` 是数字，等于没有。
- 带了合法 launch：木偶本地 0.3 秒内算「被打飞中」（`is_launched()` 行 641），之后靠对方状态包的第 3 位（8）续上。
- `receive_hit(_attacker, info)`（行 726）是飞行物走的口：自动 `ranged = true`，英雄档把 `heavy` 清成 false。

### 1.3 过网的键（`net.send_hit` / `_hit`）

```gdscript
# scripts/net.gd 1034-1057 send_hit：
_hit.rpc_id(to_id, float(info.get("dmg", 0.0)), info.get("dir", Vector3.FORWARD) as Vector3, float(info.get("kb", 3.0)),
		bool(info.get("heavy", false)), str(info.get("launch", "")), bool(info.get("ranged", false)), ext)
# ext 白名单 = brk / pstun(>0) / freeze(>0) / sum / sup / fj / inh / chip
# scripts/net.gd 1060-1093 _hit：
#   clean["pstun"]  = clampf(float(ext["pstun"]),  0.0, 1.4)     # 行 1069
#   clean["freeze"] = clampf(float(ext["freeze"]), 0.0, 2.5)     # 行 1071
#   sup → player.air.suppress(sup)（上限 SUP_MAX 6.0，行 1021）
#   dmg <= 0 → return（纯压制到此为止）
#   Combat.net_ext = clean
#   raid.net_take_hit(_sum_src(src, from, ext), from, dmg, dir, kb, heavy, launch, ranged)
#   Combat.net_ext = {}
```

| 键 | 过网 | 挨打方怎么用 |
|---|---|---|
| `dmg` | 是 | 先过封顶（第 8 节）再扣血 |
| `dir` | 是（Vector3，缺省 FORWARD） | `_push = dir * kb`，就是被推走的方向 |
| `kb` | 是（缺省 **3.0**，注意和本机缺省 6.0 不一样） | 轻击每秒衰减 30、重击每秒衰减 14 |
| `heavy` | 是 | true → BLOWN（打飞姿态 0.75 秒） |
| `launch` | 是（字符串） | 只有 fwd / up / down 算真打飞 |
| `ranged` | 是 | 正面护体可以一拨拨掉（`_swat`） |
| `brk` | 白名单 | 破防：护体直接变 CRUSH |
| `pstun` | 白名单，夹到 1.4 | 轻击硬直延长（第 3 节） |
| `freeze` | 白名单，夹到 2.5 | 定在原地 + 冰壳画面 |
| `sup` | 白名单，夹到 6.0 | 神识压制：不能闪现、移动 ×0.55、前摇 ×1.25 |
| `inh` | 白名单 | 砸地只扣 `CRASH_INH`（1.0，air_melee.gd 行 113）不扣 8 |
| `chip` | 白名单 | 持续伤害：只扣血，不进受击 |
| `sum` / `fj` | 白名单 | 召唤物 / 法诀来源标记 |
| `stun` | **不过网** | 真人用固定硬直 |
| `contact` / `stop` / `gd` / `pst` / `burst` / 任何自定义键 | **不过网** | 挨打方的 `contact` 用他自己的 `player.center()` |

`Combat.net_ext`（scripts/combat.gd 行 14）是个静态字典，`receive_attack` 进门时并进 info。

### 1.4 挨打方结算：`receive_attack` → `_hurt`

`receive_attack(src, info) -> int`（scripts/air_melee.gd 4113-4196）直接回 -1（这一下白打）的情况：不在空战 / `player.is_dashing()`（正在闪现）/ `_iframe > 0.0` / 大招中 / 死了 / 对波中 / 扭打中 / 被抓 / `_prot > 0.0`（保护中）/ **倒地中且来源是真人**（`state == A.DOWN and _pvp(src)`）/ `player.is_invuln()`。

之后依次是：

1. 瞬身兜底：`state == A.GUARD and _clock - _guard_at <= Moves.vanish_window(_vanish_count()) and player.mp >= Moves.VANISH_MP` → `_vanish_counter(src, ranged)`，回 2。窗口 0.22 秒，连用每次 ×0.78，最低 0.1，2.5 秒不用回满（scripts/air_moves.gd 223-224）。
2. 一拨：`GUARD and 正面 and ranged and not heavy and not brk and mp >= SWAT_MP` → `_swat`，回 1。**远程轻击被护体白拨掉，不掉血。**
3. 正面护体：`cost := GUARD_MP(6) * (2.0 if heavy else 1.0)`；`brk or mp < cost` → `_crush`（破防）；否则扣灵力、吃 15% 伤害。
4. 霸体；最后才是 `_hurt`。

`_hurt`（4336-4409）里和雷神直接有关的几行：

```gdscript
var sk := _pvp_took(_src, ["fwd", "up", "down"].has(str(info.get("launch", ""))))
if heavy:
	state = A.BLOWN; _crash_soft = bool(info.get("inh", false))
	_dur = 0.75 * sk; _push = dir * float(info.get("kb", 22.0)); rig.play("f_blown")
else:
	state = A.HURT; _dur = 0.34 * sk; _push = dir * float(info.get("kb", 6.0)); rig.play("f_hurt2" / "f_hurt")
	var ps := float(info.get("pstun", 0.0))
	if ps > 0.0: _dur = maxf(_dur, clampf(ps, 0.2, 1.4) * sk)
	var fz := float(info.get("freeze", 0.0))
	if fz > 0.0: _dur = maxf(_dur, clampf(fz, 0.2, 2.5) * sk); _push = Vector3.ZERO; emit "air_frozen"; hero_fx.frozen_self(player, _dur)
```

- `pstun` / `freeze` 写在 `else` 分支里 —— **重击上带 pstun 无效**。
- 挨打方自己还有顿帧（重 0.1 / 轻 0.06 秒），硬直的真实时间略长一点。
- 轻击位移约 kb² / 60 米（kb 6 → 0.6 米，kb 1 → 几厘米）。想让矛「钉住」人，kb 给 ≤ 1。

### 1.5 0 伤害命中被丢弃的那几行

```gdscript
# scripts/arena_duel.gd 698-707
func net_deal_hit(puppet: Node3D, peer: int, info: Dictionary) -> void:
	if phase != Ph.FIGHT or _net == null: return
	var want := CS.arena_hit(float(info.get("dmg", 10.0)), player.realm_idx, lv, int(puppet.get("lv")))
	var d := CS.arena_clamp(want, _heat_out)
	_heat_out += d
	if d <= 0.0:
		return                      # 行 704-705：整包不发 —— 硬直 / 击退 / pstun 一起没了
	var i := info.duplicate(); i["dmg"] = d
	_net.send_hit(peer, i)
# scripts/arena_duel.gd 710-733 net_take_hit：
	var d := CS.arena_clamp(dmg, _heat); _heat += d
	if d <= 0.0: return             # 行 720-721：挨打方再丢一次
	player.air.receive_attack(s, {"dmg": d, "heavy": heavy or launch != "", "kb": kb, "dir": dir,
			"contact": player.center(), "ranged": ranged, "launch": launch})
```

两层意思：

- 纯控制招（0 伤害）在擂台里打不出去。先例：飞瀑凝霜给冻结那一下带 `FRZ_PVP_U := 0.05` 单位伤害（scripts/inherit/feipu_ningshuang/kit_feipu_ningshuang.gd 行 46、325-337，注释写明是 12-02 PvP 实测踩出来的）。
- **爆发余量用光时 `arena_clamp` 也回 0，包照样丢。** 多段大招的后几段连带上面的控制一起消失。所以控制效果要放在多段里的第一下。
- 注意 `info.get("dmg", 10.0)`：不写 `dmg` 键会被当成 10 点。大世界 `raid_manager.net_deal_hit`（1013 起）同样缺省 10.0，但不丢 0 伤害包。
- 大世界：`net_take_hit` → `_pvp_clamp(from, dmg, CS.pvp_cap_k(their, mine))` → `CS.pvp_guard` → `receive_attack`；0 伤害也照常吃硬直。

### 1.6 打飞之后的保护：到底哪条规则

HURT / BLOWN 每帧的收尾（scripts/air_melee.gd 3260-3275）：

```gdscript
if _t >= _dur:
	var settled := state == A.BLOWN and _blown_launch
	_to_idle()
	if settled: _protect(Moves.PVP_PROTECT)
```

`_blown_launch` 在 `_pvp_took(src, launch)`（775-800）第一行赋值，只有 launch 是 fwd / up / down 才是 true。给保护的全部入口：

| 情况 | 出处 | 保护 |
|---|---|---|
| 真打飞落定 | 3260-3275 | 1.0 秒（`PVP_PROTECT`） |
| 砸地倒下再起身 | `_crash_ground` 5386-5410（倒地 0.8 秒）→ 起身 3221-3229 | `_iframe = 0.6` + 1.0 秒；倒地期间真人的攻击全白打 |
| 受身（BLOWN 中闪现） | `on_blink()` 3664-3681 | 1.0 秒 + `_iframe 0.25` |
| 挣脱 | `_burst()` 2931-2960 | `_iframe = 0.7` + 1.0 秒，6.5 米内所有人吃一记 kb 20 的重击 |
| 自动挣脱 | `_pvp_escape()` 804-819 | 1.0 秒 |
| 瞬身反击 | `_vanish_counter` 4284-4333 | `_iframe = 0.5`，发 `"air_protect", {"t": 0.5}` |

`_protect(sec)`（824-831）只在「最近 4 秒内被真人打过」（`_now() - _pc_last <= PVP_RECENT`）时生效，并发 `"air_protect", {"t": _prot}`，经 `net._send_pvp` → `_pvp(op 0)`（可靠 RPC，net.gd 717-743）让攻方木偶 `net_protect(clampf(v, 0, 2))`。

**`heavy: true` 且 launch 为空**：进 BLOWN（0.75 × sk 秒），不计打飞次数、落定不给保护。但 `sk` 用的是连段打折（见第 2 节），不是打飞那张表。

砸地条件（3260-3275）：`_push.y < -5.0 and _push.length() > 12.0 and _on_floor()`。往下踢 + 离地近 = 倒地 0.8 秒（打不到）+ 起身保护，后续追击必空。

### 1.7 踢飞方向怎么传

把世界方向放进 `info["dir"]`，`heavy: true`，`kb` 给大。挨打方就是 `_push = dir * kb`，没有别的参数。摇杆方向用 kit_inherit 现成的：

```gdscript
func stick() -> Vector2                    # scripts/inherit/kit_inherit.gd 365-373
func stick_dir(flat := true) -> Vector3    # flat = false 时带镜头俯仰
```

调用示例（要真打飞）：

```gdscript
var d := stick_dir(false)
if d.length() < 0.2: d = aim_dir(e)       # 没推摇杆 = 朝面前
_hit_one(e, {"dmg": units(0.6), "dir": d, "kb": 24.0, "heavy": true, "launch": "fwd"})
```

方向在按下那一刻锁定（pvp-fight-rules 记录的教训：木偶落后 0.1~0.2 秒，出手过程中再读目标位置会偏）。

---

## 2 真人连段规则 + 雷神五段普攻的推演

### 2.1 常量（scripts/air_moves.gd 161-199「真人对打」）

| 常量 | 值 | 含义 |
|---|---|---|
| `PVP_BEAT` | 0.15 | 两次命中间隔 ≥ 0.15 秒才算新的一拍 |
| `PVP_STUN_KEEP` / `STEP` / `MIN` | 5 / 0.12 / 0.4 | 前 5 拍硬直不打折，之后每拍 -12%，最低 40% |
| `PVP_FLY` | [1.0, 0.8, 0.6] | 一套里第 1 / 2 / 3 次打飞的飞行时间倍率 |
| `PVP_COMBO_HITS` | 12 | 满 12 拍自动挣脱 |
| `PVP_COMBO_T` | 3.2 | 从第一下起满 3.2 秒自动挣脱 |
| `PVP_COMBO_LAUNCH` | 3 | 第 3 次打飞自动挣脱 |
| `PVP_ESCAPE_T` | 0.22 | 触发后 0.22 秒弹开 |
| `PVP_COMBO_GAP` | 0.5 | 离开受击状态 0.5 秒 = 这一套结束、计数清零 |
| `PVP_RECENT` | 4.0 | 4 秒内被真人打过才给保护 |
| `PVP_PROTECT` | 1.0 | 保护时长 |
| `PVP_TECH` | [0.22, 0.14, 0.08] | 第 1 / 2 / 3 次打飞后多久能受身 |
| `PVP_WHIFF_T` | 0.35 | 拳脚打在保护上的自罚 |
| `PVP_RUSH_MP` / `STEP_MP` / `FLY_MP` | 5 / 10 / 6 | 突进 / 垫步 / 蓄力飞的灵力 |
| `PVP_OPEN_T` | 0.3 | 起手预告的最短前摇 |

```gdscript
static func pvp_stun(n: int) -> float      # clampf(1.0 - PVP_STUN_STEP * float(maxi(n - PVP_STUN_KEEP + 1, 0)), PVP_STUN_MIN, 1.0)
static func pvp_fly(n: int) -> float       # 行 193
static func pvp_tech(n: int) -> float      # 行 198
```

n 是「这一下之前已经记了几拍」：第 1~5 拍 ×1.0，第 6 拍 ×0.88，第 7 拍 ×0.76，第 8 拍 ×0.64，第 9 拍 ×0.52，第 10 拍起 ×0.4。

计数在挨打方（scripts/air_melee.gd 775-800 `_pvp_took`）：

```gdscript
_blown_launch = launch
if not _pvp(src): return 1.0
... var k := Moves.pvp_stun(_pc_n)
if now - _pc_beat >= Moves.PVP_BEAT: _pc_beat = now; _pc_n += 1
if launch: _pc_launch += 1; k = Moves.pvp_fly(_pc_launch)
if _pc_escape < 0.0 and (_pc_n >= Moves.PVP_COMBO_HITS or now - _pc_t0 >= Moves.PVP_COMBO_T or _pc_launch >= Moves.PVP_COMBO_LAUNCH):
	_pc_escape = Moves.PVP_ESCAPE_T
return k
```

- 间隔 < 0.15 秒的命中不加拍，但照样吃当前的打折系数。
- `_tick_pvp(dt)`（835-858）：不在 HURT / BLOWN / DOWN / CRUSH / GRABBED 满 0.5 秒 = 这套结束。保护在自己出招 / 抓 / 踩 / 对波时提前结束。
- `_tech_t()`（716-717）：`Moves.pvp_tech(_pc_launch) if _pc_live else 0.22`。不带 launch 的重击不加 `_pc_launch`，受身等待仍是 0.22 秒。

### 2.2 挨打的人能做什么

| 手段 | 条件 | 出处 |
|---|---|---|
| 硬直里闪现走 | HURT 状态 `can_blink()` 是 true（465-479 只挡 BLOWN 未到受身时间 / CLASH / DOWN / CRUSH / DEAD / 被压制 / 传承虚弱）；英雄档耗一格 `dash_n`（scripts/player.gd 1293） | air_melee.gd 465-479 |
| 挣脱 | HURT 中按护体且 `burst >= 1.0`（上限 2，14 秒回一格）；`_iframe 0.7` + 保护 + 6.5 米震开 | `press_guard()` 1160-1191、`_burst()` 2931-2960 |
| 受身 | BLOWN 中过了 `_tech_t()` 闪现，**不耗闪现格**，1 秒保护 | `on_blink()` 3664-3681 |
| 硬直一结束就护体 / 瞬身 | 两下之间只要有空档 | `receive_attack` 4113-4196 |
| 被破防（CRUSH） | 约 0.945 秒（`CRUSH_T 1.35 × 0.7`），不能闪、不能挣脱、不计拍 | `_crush` 2997-3035 |

结论：**对真人没有「确定连」**。pstun 再长，对方有闪现格就能走，有挣脱条就能弹。设计上要把「被挣脱 / 被受身 / 打在保护上」当成正常分支。

### 2.3 雷神五段普攻放进规则里

假设的节奏（真实秒）：

| 时刻 | 动作 | 命中信息建议 | 第几拍 / 系数 | 对方状态 |
|---|---|---|---|---|
| 0.00 | ① 雷矛命中 | 轻击、`ranged: true`、`kb ≤ 1`、`pstun 0.9~1.0`、伤害 ≥ 0.05 单位 | 1 / ×1.0 | HURT 到约 1.0 |
| 0.00~0.55 | ② 蓄力 0.35 + 猛冲 ≤ 0.2 | 无命中；起手发预告（见 7.3） | — | 可以闪现走 / 挣脱 |
| 0.55 | ③ 拔矛 | 轻击、`pstun 0.5` | 2 / ×1.0 | HURT 到 1.05 |
| 0.71 0.87 1.03 1.19 1.35 | ③ 连打 5 下，间隔 0.16 | 轻击、`pstun 0.45` | 3~7 / 1, 1, 1, 0.88, 0.76 | 每下续到下一下之后 |
| 1.50 | ④ 按摇杆方向踢飞 | `heavy: true`，方向 = 摇杆 | 8 | 见下 |
| 1.50~2.2 | ⑤ 后撤 + 子弹时间 + 蓄矛 + 飞行 | 最后一矛 | 9 / ×0.52 | 见下 |

合计 9 拍（< 12）、约 2.2 秒（< 3.2）、最多 1 次打飞（< 3）—— 不触发自动挣脱，有余量。

第 ④ 段两种写法的差别：

- **带 `launch: "fwd"`**：飞行 0.75 × `pvp_fly(1)` = 0.75 秒不打折，1.50 → 2.25；落定给 1 秒保护。最后一矛必须在 2.25 之前到，之后是 -1。对方 1.72 起可以受身，受身后最后一矛必空。
- **只 `heavy: true` 不带 launch**：飞行 0.75 × `pvp_stun(7)` = 0.75 × 0.64 = 0.48 秒，1.50 → 1.98；不给保护，但 1.98 起对方自由行动（可护体拨掉远程轻击、可瞬身）。受身同样 0.22 秒后可用。

也就是：⑤ 的整个「后撤 + 镜头拉远 + 蓄一把矛 + 矛飞到」对真人只有约 0.5~0.75 秒真实时间。子弹时间不会给它加时间（第 6 节）。

### 2.4 建议

- 普攻五段整套在真人身上控制在 2.4 秒内，连打压到 4~5 下，每下间隔 ≥ 0.15 秒（否则不计拍但也白占时间）。
- ① 的矛：`ranged: true`、不带 heavy。正面护体可以白拨掉，这是给对手的正当反制；想压制龟缩再单独给某一招 `brk`。
- 每次 `_hit_one` 回 -1（对方进保护）立刻收招进收尾动作，不要对着保护继续演完。拳脚默认有 0.35 秒自罚（`_resolve` 3749-3752），传承招式没有自动自罚，要自己做收招硬直。
- 传承接管普攻后（`m1_press()` 返回 true），默认普攻里「目标被打飞时原地空挥」（`_begin_combo` 1355-1385）不再生效，要自己查 `e.call("is_launched")` / `e.call("protected")`。
- ④ 推荐带 launch（飞得远、画面完整），接受「⑤ 是抢时间的一矛、对方会受身」；⑤ 打空时给矛一个去处（插地成锚点，配合残影 / 后续技能）。
- ④ 往下踢要限制俯角，否则砸地倒地，⑤ 必空。

---

## 3 麻痹对真人能做到什么

| 手段 | 最长 | 能不能闪现走 | 画面 | 代价 / 限制 |
|---|---|---|---|---|
| `pstun` | 1.4 秒 × 打折系数（net.gd 1069、air_melee.gd `_hurt`） | 能（耗闪现格）；能挣脱 | 普通受击姿势 `f_hurt`，雷电要自己画 | 只在轻击上生效；kb 照常推人 |
| `freeze` | 2.5 秒 × 系数（net.gd 1071） | 能；能挣脱 | **写死是冰**：`hero_fx.frozen_self(player, sec)`（scripts/hero_fx.gd 行 266，冰壳 + 冰的音效） | 位移清零；不适合雷神直接用 |
| `sup` | 6 秒（net.gd 1021 `SUP_MAX`） | **不能闪现**（player.gd 1287、`can_blink()`） | **写死是佛掌**：`suppress(sec)`（air_melee.gd 423-429）硬加载 `scripts/inherit/fozhang/fz_sup.gd`，青铜卍字 + 「神识压制 N」 | 不硬直，只是慢（移动 ×0.55、前摇 ×1.25） |
| `brk` 打在护体上 | 约 0.945 秒 CRUSH | 不能闪、不能挣脱 | 破防姿势 | 只对正在护体的人有效；吃 60% 伤害 |

已有传承的取值：

- 流霞缚仙绫定身 `ROOT_T 1.0`（PvE）/ `ROOT_PT 0.6`（真人）/ 免疫 `ROOT_IMM 2.0`（scripts/inherit/liuxia_fuxianling/kit_liuxia_fuxianling.gd 35-37）；命中时 `one["pstun"] = max(pstun, ROOT_PT)`、`kb ≤ 1`。
- 天罗银丝 `ROOT_PVE 0.9` / `ROOT_PVP 0.55` / `ROOT_IMM 2.0`（scripts/inherit/tianluo_yinsi/kit_tianluo_yinsi.gd 38-40）。
- 飞瀑凝霜冻结 `FRZ_T 1.2` / `FRZ_PT 0.6` / `FRZ_IMM 3.0`、预警 `FRZ_WARN 0.3`（feipu 40-46）。
- 逐影飞星命中 `pstun 0.25`。全项目 pstun 常见 0.15~0.5，最大约 0.9。

共同做法：真人身上的控制 ≈ PvE 的 60%，放完给 2~3 秒免疫，护体挡住的不上控制（看木偶姿势，见 4.6）。

对雷神意味着什么：

- 「短暂麻痹」= 轻击 + `pstun`。按上面的行情，矛命中给 0.9~1.0 秒已经是全项目最长的硬控；「神阶以上」可以到这里，再长建议配免疫期。
- 没有现成的「雷电麻痹」受击画面。挨打方身上的电弧要靠 HeroFx：攻方发一个编号，所有机器（包括挨打方自己）在最近的身体上画（4.4 的做法）。
- 想要「麻痹期间不能闪现」这种更硬的控制，现成只有 `sup`，但画面和文字是佛掌的。换皮要改共用文件（`air_melee.suppress` 加皮肤参数、`net.gd` 白名单加键）= 协议变 + 动别人文件，列进第 11 节等负责人定。
- 没有「麻痹但还能护体」的中间状态。

---

## 4 远端画面

### 4.1 HeroFx：发、收、限制

```gdscript
# scripts/hero_fx.gd
static var recv_on := false; static var recv_log := {}       # 行 44-45，自检用：收到过哪些编号
static func remote(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void   # 行 49-60 → ks.call("remote_fx", kind, pos, dir, roll, col)
static func send(player: Node, kind: int, pos: Vector3, dir: Vector3, roll := 0.0) -> void    # 行 64-67 → player.get_meta("net").send_hero_fx(kind, pos, dir, roll)
# scripts/net.gd
func send_hero_fx(kind, pos, dir, roll)       # 940-943：要 active、有对端、有 raid、玩家 ≥ 2；_hero_fx.rpc(...) 广播
@rpc unreliable  func _hero_fx(kind, pos, dir, roll)   # 946-964：pos = LoopData.near(pos, player.global_position)；超过 200 米不画；
                                                       # col = 发送者木偶的 qi 颜色；kind >= 10 → hero_fx.remote
```

编号段：`KITS`（hero_fx.gd 11-17）10~39 镇岳、40~69 苍鸿、100~129 化龙、130~159 佛掌、160~189 法诀；传承经 `inherit_registry.kits()` 自动并入，段位 = `inherit_defs.fx_range(id)`（scripts/inherit/inherit_defs.gd 382-386，`FX_BASE 1000 + 下标 × FX_SPAN 30`）。雷神下标 48 → **2440~2469**。逐影飞星下标 47 是 `const FX0 := 2410` 写死的，所以名录只能往末尾加。

传承里的收法（原样，逐影飞星 scripts/inherit/zhuying_feixing/kit_zhuying_feixing.gd 1264 起）：

```gdscript
static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not ZfFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_THROW:
			var s: Node3D = ZfStar.make(aw, 0.9 if not aw else 0.75, true)
			if s != null:
				s.call("launch", pos, dir, E_SPD, maxf(dir.length(), 1.0))
		FX_FLICK:
			if dir.length_squared() > 0.01:
				ZfFx.flick(pos, pos + dir, aw)
```

限制，逐条都会影响雷神：

1. **不可靠**。包会丢。一次性的闪光丢了无所谓；「矛插上了」「残影出现了」这种有持续时间的东西丢了就是远端看不见。做法：远端物件自己带寿命到点消失；重要的状态用状态位（FORM_FLAG）或隔一会儿重发。
2. **载荷只有 int + Vector3 + Vector3 + float**。没有发送者编号、没有目标引用。`net.ref_of(n)` / `node_of(ref)`（net.gd 606 / 618）存在但 HeroFx 里没位置放。要指认「是谁」只能按位置找最近的身体。
3. **`pos` 会按循环世界就近换像，`dir` 不会**。终点一律写成相对量：`dir = 终点 - 起点`（逐影飞星 FX_FLICK 就是这么做的）。
4. **静态函数**。`remote_fx` 里没有 `player`、没有 kit 实例，拿不到本机状态；持续的东西要挂在 `Vfx.root` 下自己活。
5. 觉醒配色约定：`roll = 数值 + 1000 × 觉醒`；多个小参数挤进 `roll`（飞瀑：`1.0 + 10.0 * roundf(t * 10.0) + 1000`）。
6. 一枚传承最多 30 种编号。雷神画面多（矛飞 / 插人 / 插地 / 拔出 / 猛冲 / 连打 / 踢飞 / 残影 / 撕裂 / 四招 / 觉醒 / 终结），要合并：同一个编号靠 `roll` 的小码区分（逐影飞星 FX_STICK 用 0 扎地 / 1 扎人 / 2 悬空 / 3 先亮一下 / 9 掉了）。
7. 加新的 `@rpc` = 协议变，要升 `net.gd` 的 `DISC_TAG`（行 148，现在 "XIUXIAN_T3"）和 `arena_net.gd` 的 `A_TAG`（行 13，"XXARENA2"），全员换包。**雷神不要加 rpc。**

### 4.2 姿势同步

状态包（net.gd 566-573，15 次 / 秒，`unreliable_ordered`）：

```gdscript
_state.rpc(player.global_position, player.visual.rotation.y, int(player.st), player.realm_idx, player.melee.hp,
		rig.last_name, rig.play_n, int(raid.lv), player.velocity, flags)
```

远端 `push_state`（scripts/remote_player.gd 364-393）：`pose_n` 变了且 `Poses.has_seq(pose)` → `rig.play(pose)`，权重置 1。

- 只有 `rig.play(name, speed := 1.0)`（scripts/fighter_rig.gd 85-93）会改 `last_name` / `play_n`；`snap` / `play_keys` 不会，远端看不到。
- 远端一律按速度 1 播，本机用别的速度会对不上。
- 自己姿势包里的 SEQ 远端能播（包经 `inherit_registry.packs()` 进 `combat_poses`，scripts/combat_poses.gd 527-532）。
- 只同步 yaw。整体俯仰 / 翻滚用姿势关键帧里的 `bp` / `by` / `br`（combat_poses.gd 行 12 FLOATS）。**后空翻踢矛 = 姿势里 `bp` 转一圈**，不要在代码里转 `visual.rotation.x`。
- 15 次 / 秒 = 一格 67 毫秒。短于 0.07 秒的姿势远端可能整段跳过；连打每下的姿势要 ≥ 0.12 秒或者合成一个长序列。
- 位置：`global_position.lerp(want, 1.0 - exp(-14.0 * dt))`，目标是 `_to + _vel * min(_stale, 0.15)`，差 ≥ 30 米才瞬移（remote_player.gd 396-463）。

### 4.3 闪现不发事件

`FX_KINDS`（net.gd 658）里没有闪现：只有 air_hit / air_blocked / air_launch / air_crash / air_vanish / air_guard / air_awaken / air_skill / parry / block / hit / execute / air_parry。

对雷神意味着什么：「每次瞬移带雷电 + 原地留 2 秒残影」在远端完全要自己做。

- 本机：kit 的 `blink_press()` 钩子（scripts/player.gd 行 1291 `_kit_hook("blink_press")`）里画，并 `HeroFx.send(player, FX_BLINK, 起点, 终点 - 起点, 码)`。
- 远端：`remote_fx` 里在起点画雷 + 残影。残影的身体从施法者的木偶取 —— 收包时木偶还没滑走，离起点最近的 `"remote_players"` 组节点就是他（remote_player.gd 行 92 入组）。现成的画法：`Vfx.body_ghost(src: Node3D, color: Color, alpha := 0.5, dur := 0.28)`（scripts/vfx.gd 795）、`Vfx._ghost_node(src, col, alpha, pos)`（逐影飞星 `zf_fx.afterimages(src, from, to, aw, n := 4)` 行 345 在用）。
- 木偶是滑过去的（不到 30 米不瞬移）。短距离闪现远端看到的是一道快速平移，起点的雷 + 残影 + 终点的雷正好盖住它。
- 残影 2 秒要是「可以配合后续技能」的玩法物件（比如换位 / 引爆），它的真身在攻方机器上；远端只画。后续技能用掉它时再发一个编号让远端的那个消失（逐影飞星 FX_STICK 码 9 / FX_CHAIN 的 `_near_puppet(...).call("pop_out", ...)` 就是这个做法）。远端残影自己也要 2 秒到点消失，防丢包。
- 残影对对手必须看得见（它是读招信息）。

### 4.4 矛插在移动的人身上

逐影飞星是现成先例：

```gdscript
# 攻方（kit_zhuying_feixing.gd 438-463 _star_hit）
_hit_one(e, {"dmg": units(u), "kb": 2.5, "stun": 0.35, "pstun": 0.25, "heavy": false, "ranged": true, "dir": dir})
s.call("stick_to", e, surf)
HeroFx.send(player, FX_STICK, s.global_position, Vector3.UP, 1.0 + (1000.0 if aw else 0.0))
# 远端（同文件 1298-1304）
var host := _near_body(pos, 1.6)
if host != null:
	s2.call("stick_to", host, pos)
else:
	s2.call("hover", pos, STAR_LIFE)
```

- `_near_body(pos, r)`（1222-1240）：候选 = `"player"` 组 + `"remote_players"` 组 + `Proj.targets(tree)`，取表面距离最近的。在挨打方机器上找到的是本机玩家，在第三方机器上找到的是挨打者的木偶。
- `zf_star.gd` 的 `stick_to(host, at)`（103-109）：弱引用宿主 + 相对偏移（限制在 `body_r + 0.35` 内），每帧跟随，寿命 3.0 秒。
- 攻方看到的「插上了」是乐观的：对方可能挡了 / 瞬身了 / 在无敌帧里。逐影飞星的处理是照插不误（标记仍可瞬移过去）。雷神第 ② 段要冲过去拔矛，建议在蓄力的 0.35 秒里核对一次（见 4.6），没中就把矛改判为「掉在原地」，走「冲过去捡」的分支。
- 也有在墙 / 地上插剑的现成函数：`Proj.stick(m, pos, dir, normal, col, sc := SWORD_SCALE)`（scripts/spell_projectile.gd 960，带晃动，`STICK_HOLD 0.45`）。

### 4.5 地形破坏

```gdscript
# scripts/kit_base.gd
func blast(pos, radius, power := 1.0, dir := Vector3.ZERO)      # 行 272
func trench(from, to, width, power := 1.0)                      # 行 281
# scripts/destruct.gd
func blast(pos, radius, power := 1.0, dir := Vector3.ZERO, opts := {}) -> bool   # 行 205：半径夹 1~8，力度 0.3~2.5，0.2 秒内重复的合并
func trench(from, to, width, power := 1.0, opts := {})                            # 行 319：最长 64
func _send(...)  # 455-460：非远端调用自动广播；net.dx_send / _dx 是可靠 RPC（net.gd 1335-1349，半径夹 0.5~16、力度 0.2~3）
```

对雷神意味着什么：蓄力雷矛「射到地上破坏地形」直接调 kit 的 `blast` 就行，联机自动同步、可靠。**远端的 `remote_fx` 里只画矛和光，不调 `blast`**，否则炸两次。真的会挖坑的只有新地图和擂台地面，其它地方只有画面。「空间撕裂再闭合」是纯画面，走 HeroFx（起点 + `dir = 终点 - 起点`），画法可参考 `Vfx.warp_line(from, to, color)`（vfx.gd 971）、`Vfx.space_ring(pos, radius, color, dur := 0.5, strength := 0.05)`（vfx.gd 1381）。

### 4.6 怎么知道真人中没中

`_hit_one` 对真人只回 0。可用的旁证：

- 木偶姿势名（飞瀑 290-301 原样）：

```gdscript
func _guard_pose(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e) or not e.has_method("pvp_peer"):
		return false
	var rg: Variant = e.get("rig")
	if rg == null or not is_instance_valid(rg):
		return false
	var pn := str((rg as Object).get("last_name"))
	return pn == "f_guard" or pn.begins_with("f_swat")      # 护体 / 护体一拨（f_swat / _m / _w）
```

  同理中了是 `f_hurt` / `f_hurt2` / `f_blown`。
- 木偶血量：状态包带 `hp`，命中后 0.1~0.2 秒会降。
- 对方反馈：`send_hit_res` / `_hit_res`（net.gd 923-937）只回传「被招架」（res 3 → `notify_parried()`），挡 / 瞬身不回传；瞬身会调攻方的 `on_vanished()`（remote_player.gd 783）。
- 用木偶移动速度判断「闪走了」：流霞 357-376。

---

## 5 状态位布局

状态包的 `flags`（net.gd 566-573）= `(1 齐射中) | (2 对波中) | (4 渡劫中) | player.air.pvp_flags()`。

`pvp_flags()`（scripts/air_melee.gd 721-735）= `8`（正被真打飞）`| 16`（倒地）`| 32`（觉醒）`| fruit.net_bits() | rider.net_bits()`。

`fruit_layer.net_bits()`（scripts/fruit_layer.gd 231-245）原样：

```gdscript
var f := 64
if full_dragon: f |= 128
var idx := Defs.index_of(cur_id)
if idx >= 0 and idx < 63: f |= ((idx + 1) & 63) << 8
if aw_n > 0 and _air_ok() and player.air.awake_t > 0.0: f |= 1 << 14
if inh_kit ... has_method("net_bits"): f |= int(inh_kit.call("net_bits"))
```

| 位 | 值 | 含义 | 远端做什么（remote_player.gd） |
|---|---|---|---|
| 0 | 1 | 齐射中 | |
| 1 | 2 | 对波中 | |
| 2 | 4 | 渡劫中 | |
| 3 | 8 | 被真打飞 | `is_launched()` 641 |
| 4 | 16 | 倒地 | |
| 5 | 32 | 觉醒 | |
| 6 | 64 | 传承生效中 | 上升沿 `look.attach_half(hero, aw)`，下降沿 `detach_half`（`_dragon_sync` 219-295） |
| 7 | 128 | 终结形态 | 上升沿 `hero.visible = false`（look 有 `make_serpent` 就造一条） |
| 8~13 | `63 << 8` | 名录下标 + 1 | `_dbody(code)` 198-209：`InhDefs.ROSTER[code - 1]["id"]` → 取 look |
| 14 | `1 << 14` | 觉醒配色 | |
| 15 | | 骑乘（RIDE_BIT） | |
| 16 | | 缩小（SHRINK_BIT） | |
| 17 | `FORM_FLAG := 1 << 17`（kit_inherit.gd 360） | 传承自己的一个持续形态 | `look.set_form(hero, on, aw)` |
| 18 | `STEALTH_FLAG := 1 << 18`（kit_inherit.gd 361） | 隐身 | 4.5 米外看不见（STEALTH_R） |

对雷神意味着什么：

- 下标 48 → 码 49，6 位够用（上限是下标 < 63）。名录现在正好 48 条（inherit_defs.gd 26-73，最后一条 zhuying_feixing 下标 47），**雷神必须加在末尾**，插在中间会让所有人的线上编号和 FX 段错位。
- 能用的自定义持续状态只有一位 FORM（外加用不上的 STEALTH）。建议给最要紧的那个持续画面：比如「矛在手里 / 不在手里」或者「雷神相」。别的持续状态靠 HeroFx 带寿命的物件。
- 需要更多位就得改 `remote_player.gd`（共用文件），按框架约定先写进设计文档。

---

## 6 时间缩放（子弹时间）和联机

```gdscript
# scripts/combat.gd
const MAX_DT := 1.0 / 30.0
static func hitstop(sec: float, scale := 0.03)                              # 行 32：只冻战斗物件，不动引擎时间
static func slowmo(low := 0.15, hold_sec := 0.4, ramp := 0.45)              # 行 44：改 Engine.time_scale；三个时长都是真实秒
static func slowmo_release(ramp := 0.14)
static func now()                                                           # 真实时间
static func cdt(dt) -> float                                                # minf(dt, MAX_DT) * time_scale()
```

事实：

- `Engine.time_scale` 是本机的。对手那台机器一帧都不慢。
- 自己慢的时候：自己的状态包频率跟着降（net.gd `_state_t -= dt` 用的是缩放后的 dt，0.15 倍速 ≈ 每秒 2 包），对手看到的你一卡一卡；自己的 `_iframe` / `_prot` 计时也被拉长（air_melee.gd `tick` 3040-3052 用引擎 dt）。
- 对手的硬直、飞行、保护都按他自己的真实时钟（`remote_player._clk()` 是真实时间，房间计时 `room_t += dt / maxf(Engine.time_scale, 0.01)` 也折回真实时间）。**你慢动作里蓄矛的每一秒画面时间，都是对手那边按 1 倍速流走的真实时间。**
- 顿帧各机各的，两边时间线本来就差零点几秒。
- `Combat.cdt` 每帧封顶 1/30 秒：低帧率机器上按 `cdt` 计时的东西会变慢。按时机判的机制用真实时间（`Time.get_ticks_usec()`），自检时 `--max-fps 30 / 24 / 20` 都跑（pvp-fight-rules 记录）。

现成用慢动作的地方，全都配了无敌或者对方「不算数」：

| 场合 | 慢动作 | 配套 |
|---|---|---|
| 瞬身反击 `_vanish_counter` 4284-4333 | `slowmo(0.14, 0.3, 0.4)` | `_iframe = 0.5` + 告诉对方自己 0.5 秒保护 |
| 挣脱 `_burst` 2931-2960 | `slowmo(0.3, 0.1, 0.25)` | `_iframe = 0.7` + 保护 |
| 觉醒 5077-5133 | `slowmo(0.2, 0.3, 0.45)` | `_iframe` |
| 对波预警 4575-4603 | `slowmo(0.05, 0.65, 0.2)` 只在被预警的那台 | `warned_by(n)`：这 1 秒里那个人打来的命中不算 |

对雷神意味着什么：

- 第 ⑤ 段「子弹时间 + 镜头拉远 + 蓄矛」打真人时，真实时长要压在 0.25~0.45 秒；或者对真人只做镜头（拉远 + 模糊 + 径向线），不动 `time_scale`。
- 动了 `time_scale` 的那段，自己要么给无敌（`player.set_invuln(t)`，scripts/player.gd 743，真实时间）要么接受对手在这段里按 1 倍速打你 —— 你屏幕上会是对手突然加速 6 倍冲过来。
- 判断目标是不是真人：`player.air._pvp(t)`（air_melee.gd 692-693）。

---

## 7 瞬移类先例和对手的反制

### 7.1 现成的瞬移 / 突进

| 招 | 代价 | 读招 / 限制 | 出处 |
|---|---|---|---|
| 闪现 | 英雄档一格 `dash_n`（上限 2.0，每 2.2 秒回一格；BLOWN 里受身不耗）；冷却 = 距离 / 速度 + 0.18 | 距离 / 速度按境界；压制 / 传承虚弱 / 被抓时不能闪 | `player.blink()` scripts/player.gd 1280-1336；常量 行 45 / 48 / 49 |
| 瞬身（护体按下 0.22 秒内挨打） | 8 灵力，窗口连用缩 ×0.78 | 自己 0.5 秒无敌，对方 0.9 秒反击窗口 | air_melee.gd 2906-2927、4284-4333 |
| 追击 | 8 灵力，一套最多 3 次 | | `CHASE_MP` / `CHASE_MAX` |
| 垫步 / 突进 / 蓄力飞 | 10 / 5 / 6 灵力（觉醒中免费） | 距离 > 4.5 米的起手要发预告、至少 0.3 秒前摇 | air_moves.gd 常量；`_start_rush` 1459-1499 |
| 逐影飞星「踏星」 | 一格 `dash_n`；`_blink_cd = FLICK_DELAY + BLINK_CD_AIR` | 先亮 0.12 秒（FX_STICK 码 3）才换位；标记寿命 3 秒；落在目标身后 1.8 米 | kit_zhuying_feixing.gd `blink_press()` 478-499、`_do_flick` 545-596 |

逐影飞星接管闪现的写法（雷神的瞬移 / 换位照这个来）：

- `blink_press()` 里自己扣 `player.dash_n -= 1.0`、设 `player._blink_cd`、调 `player.air.on_blink()`（给 `_iframe 0.25`、BLOWN 里算受身）。
- 换位：直接写 `player.global_position`，然后 `player.cam.warp_follow(...)`、`player.face_now(yaw)`、同步 `player.air.face_yaw / has_face / target`。通用口还有 `player.warp_to(pos, yaw)`（player.gd 1381）。
- 起点到终点的残影：`ZfFx.afterimages(player.visual, from, feet, aw, 5)`。

### 7.2 对手的反制面

护体（正面，6 灵力 / 重击 12）、一拨（远程轻击免伤）、瞬身、闪现、挣脱、受身、起身保护、对波预警。雷神每一招至少留一条给对手：

- ① 矛：飞行物，护体可拨、可闪。
- ② 猛冲：有 0.35 秒蓄力 + 预告，可护体 / 瞬身。
- ⑤ 最后一矛：可受身躲。
- 换位到残影：先亮一下再到（照逐影飞星的 0.12 秒）。

### 7.3 起手预告

真人对打里，离得远的起手要让对方看见。拳脚自动发；**技能不自动发**，除非走 `kit_move(..., opener = true)` 或者自己发：

```gdscript
# scripts/air_melee.gd
func kit_move(id: String, t: Node3D = null, opener := false, pick := true) -> bool      # 5176-5198：opener 且真人且距离 > MAGNET(4.5) → _open_begin()
func _pvp_notice(lead: float) -> void:                                                    # 756-757
	player.melee.combat_event.emit("air_opener", {"to": target, "lead": lead, "pos": player.global_position})
```

对方那边：`net._pvp(op 1)` → 你的木偶 `net_opener(clampf(lead, 0, 2), pos)`（remote_player.gd 767：木偶离 `pos` 超过 6 米就先瞬移过去，再 `player.air.note_threat`），他屏幕上出预警圈，圈按 `time_to_hit()`（790）收。`net._pvp` 要求 `info.to` 是这张网里的木偶。

没发预告的后果（pvp-fight-rules 记录）：对方看不到起手，只能预判按住护体；按住超过 0.7 秒会松成聚气（`GUARD_GATHER_T`，air_melee.gd 215）。

对雷神意味着什么：第 ② 段猛冲建议蓄力开始时发一次 `air_opener`，`lead` = 蓄力 + 冲刺时长。「闪现能躲」的招，从出手到判定要 ≥ 0.4 秒（木偶延迟 + 对方反应）。

---

## 8 伤害封顶和单位换算

出处：scripts/combat_stats.gd 205-304。

| | 擂台 | 大世界 PvP |
|---|---|---|
| 1 单位（`units(1.0)`）折成 | `ARENA_UNIT` 2.4 点 | `PVP_UNIT` 9.0 点 |
| 境界 / 等级差 | `ARENA_ADV_LV` 0.012 / 级，夹 ±0.12 | `PVP_REALM_ADV` ×1.08 / 档，最多 4 档 |
| 单下封顶 | `ARENA_HIT_CAP` 14 点 ≈ 5.83 单位 | `PVP_HIT_CAP` 22 点 ≈ 2.44 单位 |
| 爆发池 | `ARENA_BURST` 26 点 ≈ 10.83 单位 | `PVP_BURST` 30 点 ≈ 3.33 单位 |
| 池子回复 | `ARENA_SUSTAIN` 13 点 / 秒 ≈ 5.42 单位 / 秒 | `PVP_SUSTAIN` 25 点 / 秒 ≈ 2.78 单位 / 秒 |
| 0 伤害包 | 丢（1.5 节） | 不丢 |

```gdscript
arena_hit(d, realm, my_lv, their_lv) = d / base(realm) * ARENA_UNIT * arena_adv
arena_clamp(d, used) = minf(minf(d, ARENA_HIT_CAP), maxf(ARENA_BURST - used, 0.0))
```

血条是百分制（满 100）。

- `units()` 含觉醒 ×1.3；传承熟练度对真人另有封顶（`fruit.dmg_k(pvp)`，scripts/fruit_layer.gd 176；`inherit_defs.dmg_at(lv, pvp)` 行 437，约 +30%）。
- 攻方、守方各有一个池子（`_heat_out` / `_heat`），都在夹。
- 大世界一套连段总伤害超过约 3.3 单位的部分基本白打；擂台约 10.8 单位。
- 自检框架按这个验：单步超过约 10 单位的只看「锁了多久」，封顶余量每步清零（framework.md 第十三节）。

对雷神意味着什么：五段普攻整套建议 3~4 单位（① 0.3 / ③ 拔 0.4 / 连打每下 0.25~0.3 / ④ 0.6 / ⑤ 0.8 一类的分法），单下不超过 2.4 单位。「神阶以上」的强度放在机制（残影联动、矛的回收、控制链）上，数值堆上去只会撞封顶。多段招的控制效果放第一下。

---

## 9 雷神传承 PvP 设计约束清单

### 必须

1. 打真人的每一下都带 ≥ 0.05 单位伤害（擂台丢 0 伤害包）。
2. 麻痹 = 轻击（不带 heavy）+ `pstun`（≤ 1.4）+ `kb ≤ 1`。不要指望 `stun`。
3. 第 ① 段的矛 `ranged: true`，方向 / 落点在按下那一刻锁定。
4. 声称「闪现能躲」的招，出手到判定 ≥ 0.4 秒。
5. 整套普攻对真人：真实时间 ≤ 3.2 秒（建议 ≤ 2.4）、≤ 11 拍、≤ 2 次真打飞。
6. `_hit_one` 回 -1（保护中）时立刻收招，带收招硬直；不能对着保护继续演。
7. 踢飞：`dir` = 摇杆世界方向、`heavy: true`；带不带 `launch` 字符串按 2.3 的取舍定，限制向下俯角防砸地。
8. 子弹时间只在本机；对真人压到 0.25~0.45 秒真实时间或者只做镜头；期间自己的无敌 / 易伤状态要明确。
9. 远端画面只走 `HeroFx.send`（编号 2440~2469，≤ 30 种）+ FORM_FLAG。不加 `@rpc`。
10. `remote_fx` 只画画面：不调 `blast` / `trench`、不调命中、不改本机玩家状态。
11. 后空翻等整体翻转写进姿势（`bp` / `br`），用 `rig.play` 播，远端才看得到。
12. 远端的持续物件（插着的矛、2 秒残影、插地的矛）自带寿命，丢包不留垃圾也不死锁；被后续技能用掉时发编号让远端的消失。
13. 残影对对手可见；换位到残影 / 矛之前有一下可见的预闪。
14. 接管闪现时自己补齐规则：扣 `dash_n`、设 `_blink_cd`、调 `player.air.on_blink()`。
15. 名录条目加在 `ROSTER` 末尾（下标 48）。
16. 按时机判的机制用真实时间，`--max-fps 30 / 24 / 20` 都要过。
17. 每个传承都要双开真联机实测（用户 12-02 的要求），桌面 + `--gl` 两档。

### 建议

1. 第 ② 段蓄力开始时发 `air_opener` 预告。
2. 「矛插上了」在蓄力的 0.35 秒里用木偶姿势 / 血量核对一次，没中就改走「捡矛」分支。
3. 控制效果放多段招的第一下。
4. 麻痹放完给目标 2~3 秒免疫（照流霞 / 天罗 / 飞瀑）。
5. 整套普攻 3~4 单位。
6. 最后一矛打空 → 插地成锚点，给残影 / 技能联动用，不白打。
7. 给某一招 `brk` 当破龟缩的手段，别每招都破防。
8. FORM_FLAG 留给最重要的那个持续画面。
9. 连打每下的姿势 ≥ 0.12 秒或合成一个长序列。
10. 挨打方身上的雷电麻痹画面：攻方发一个编号，所有机器在最近的身体上画，时长写进 `roll`。

---

## 10 双开剧本必须验证的条目

跑法（framework.md 第十三节）：

```
python -I _tasks/inherit/pvp/run_inh_pvp.py leishen_zeus [--tag=] [--only=e,z,...] [--port=N] [--realm=5] [--gl] [--shots]
```

剧本放 `_tasks/inherit/leishen_zeus/pvp_spec.gd`，`const STEPS := [{…}]`。字段：`name`、`do`（"skill" 槽位 / 按住 · "m1" n / gap · "m1_hold" · "seq" [["skill", i, hold?], ["m1", n], ["wait", s], ["fn", "a_xxx"]] · "fn" · "spam" 秒数 · "none"）、`aw`、`fin`、`dist`、`a_dy`、`b_h`、`b`（"stand" / "guard" / "blink" / "move" / "approach" / "attack" / "smash" / "skill" / "fn"）、`b_at`、`b_dir`、`wait`、`expect`（"hit" / "miss" / "block" / "lock" / "look" / "any"）、`u`、`lo` / `hi`、`stun`、`disp`、`pull`、`fx`（编号偏移）、`form` / `stealth`、`pose`（前缀）、`pre_wait`。可选静态函数 `a_prep(ctx, step)`、`a_check(ctx, step, a_res) -> String`、`b_check(ctx, step, b_res) -> String`。`LOCK_MAX := 4.6`。b 端「被控」= HURT / BLOWN / DOWN / CRUSH / GRABBED。逐影飞星的剧本 `_tasks/inherit/zhuying_feixing/pvp_spec.gd` 是最接近的样板（里面有 `a_flick`：`p.set("_blink_cd", 0.0); p.dash_n = Player.DASH_MAX; p.blink()`、「落在身后」的检查）。

示意（字段名照上面，数值待定）：

```gdscript
{"name": "m1_spear_stand", "do": "m1", "n": 1, "dist": 9.0, "b": "stand", "expect": "hit",
 "lo": 0.2, "hi": 0.5, "stun": 0.8, "disp": 1.0, "fx": [0, 1], "pose": "zeus_m1"},
{"name": "m1_spear_blink", "do": "m1", "n": 1, "dist": 12.0, "b": "blink", "b_at": 0.15, "expect": "miss"},
{"name": "m1_full_kick_back", "do": "m1", "n": 5, "gap": 0.25, "dist": 9.0, "b": "stand", "expect": "lock", "pre_wait": 2.0},
```

要验的：

1. 外形和状态位：b 端看到第 6 位、名录码 49、觉醒时第 14 位、FORM 位的开关；吃下 / 结束的编号收到。
2. ① 矛：站着中（伤害单位、硬直秒数、位移 ≤ 1 米、姿势前缀、编号）；正面护体 = 被拨掉；闪现 = 躲掉；觉醒版。
3. ① 没中 → 冲过去捡矛 → 再出 ①：b 端看到矛掉在哪、捡起后消失。
4. 麻痹期间 b 闪现走：a 端收招，不空演；b 挣脱：a 被震开后状态正常。
5. ② 猛冲：b 端出预警圈；b 护体 / 瞬身各一次；越肩镜头不影响判定。
6. ③ 拔矛 + 连打：每下都记到（拍数）、没有被封顶丢包（擂台）、b 端矛从身上消失。
7. ④ 踢飞：摇杆前 / 侧 / 后三个方向，b 的位移方向对；a 反向后撤的距离；斜向下不砸地。
8. ④ 之后 b 受身 → ⑤ 的矛回 -1 / 打空，a 正常收招；b 不受身 → ⑤ 命中的时间窗（紧跟打飞的下一步 `pre_wait` 约 2 秒）。
9. ⑤ 子弹时间：a 的真实耗时；这段里 b 攻击 a 的结果符合设计（无敌或挨打）；b 端看 a 不卡成幻灯片。
10. 整套普攻：总时长 < 3.2 秒、拍数 < 12、没触发自动挣脱；`spam` 连按的最长锁定 ≤ 4.6 秒。
11. 蓄力雷矛：中 / 护体 / 闪现；射地 → b 端地形同样被破坏、矛插地、撕裂画面起止点一致（循环世界接缝附近也测一次）。
12. 闪现残影：b 端在起点看到雷 + 残影并持续 2 秒；连闪两次两个都在；用后续技能联动后 b 端残影消失；换位前 b 端看到预闪。
13. 四个技能 + 各自觉醒版 + 终结（`fin`）：命中 / 护体 / 闪现三态，编号都收到（`HeroFx.recv_on` / `recv_log`）。
14. 擂台 + 大世界两种换算下的伤害读数；多段招在擂台里控制没被丢。
15. `--gl`（兼容渲染器）和 `--max-fps 30 / 24 / 20` 重跑时机相关的几步。

跑测试的规矩（记忆 lan-presence / inherit-pvp-test-tier-bar）：同时最多 2 组双开（`INH_PVP_SLOTS`，显卡是 GTX 1050 Ti）；端口已和正式游戏隔离（+100，`--pvp-port` 再错开 10 × N）；局域网里有人在玩时别跑会进副本房间的联机自检。

---

## 11 没查清 / 需要负责人定的

1. 「神阶以上」的品阶：`inherit_defs.TIERS` 只有凡 / 灵 / 玄 / 天 / 神五档（inherit_defs.gd 13-19）。新增一档要改共用的 `inherit_defs.gd`（以及抽卡概率 / 图鉴 / 立体卡的品阶表，这次没查那些文件）。
2. 要不要「麻痹期间不能闪现」的硬控。要的话得改 `air_melee.suppress` + `net.gd` 白名单（协议变、全员换包）；不要的话就是 pstun，对方有闪现格 / 挣脱条能走。
3. 第 ⑤ 段对真人是真的动 `time_scale`（短）还是只做镜头。
4. 猛冲要不要像普通起手那样付灵力 / 发预告。
5. 瞬移后施法者的木偶是滑过去的；想让它当场到位需要给 `remote_player.gd` 加口（共用文件）。目前建议用画面盖住。
6. 所有规则都是单机双开量的；两台机器之间的真实延迟没测过（记忆 pvp-fight-rules 里的数字都是同机双开量的）。
7. AI 对手 / 野怪怎么处理 `pstun` / `freeze`（`air_foe.gd` / `raid_mob.gd`）这次没读 —— 那是另一张地图的范围。
8. `inh_pvp.gd` 只读了文件头和字段说明，测量细节（伤害读数怎么取、`lock` 怎么计）没逐行核。
9. 把木偶的哪个节点传给 `Vfx._ghost_node` 画残影没验证（`_dragon_sync` 用的是 `hero`，本机用的是 `player.visual`）；动手时先看 `remote_player.gd` 的成员。
10. `kit_inherit.gd` 里 `m1_chain()` / `m1_press()` / `cam_req()` 等 3C 接口的细节在 framework.md 第十一、十二节，这次只按文档引用，没逐行核实现。
