# 雷神宙斯（leishen_zeus）· 现成特效积木盘点

> 只读盘点，2026-12-07。写给「照着这份地图写代码、不再回头读大文件」的实现者。
> 行号是盘点当天工作区里的行号（分支 raid-block-world，有未提交改动），函数名比行号可靠。
> 标「未核对」的是只看了签名 / 文件头、没读函数体的。

## 0. 先记住的总则

出处：`_tasks/vfx/传承特效手册.md`（154 行，开工前仍建议通读一遍，尤其第七、八节）。

1. **镜头在身后 8 米**，手机约每米 40 像素。要读得出 ≥ 0.2 米，要有压迫感 ≥ 5 米。大件摆侧面 / 侧前，不要摆在镜头和主角之间。
2. **离镜头 4~5 米内不放特效**（各库都有 `_cam_d(p)` / `cam_d(p)` 判距离）。
3. **动漫渲染风**：硬色阶 + 墨线 + 硬边剥落，**不半透明、不加色叠白**。亮地面 / 亮天上靠墨边读形状。
4. **空间波动是招牌**，但读屏幕的片子只开零点几秒，手机上同屏 ≤ 4~5 张、间距翻倍。立着 = `CgFx.ring_warp`，平躺 = `QiFx.wave`，朝镜头 = `Vfx.space_ring`。
5. **破坏和画面同拍**，平时的招用浅坑、半径减半；大招才深坑。
6. **平时不许全屏闪 / 黑白**；黑白漫画帧只给觉醒 / 终结，0.15~0.3 秒，只给本机。
7. 普通技能不接管镜头（软请求 `cam_req()` 可以；`cine_k ≤ 0.7` 的平滑过渡可以）。
8. 不放 `static var` 攥网格 / 材质（缓存挂 `Vfx.root` 的 meta）；延时回调只攥数值 / `weakref`，用前 `is_instance_valid`。
9. 本机 / 远端画面走同一个静态函数：`HeroFx.send(player, kind, pos, dir, roll)` → 对面 `kit.remote_fx(kind, pos, dir, roll, col)`。约定 `roll >= 1000.0` 表示觉醒态（`kit_xuantie_benleiquan.gd:1745`）。

引用方式（这几个库都没有 class_name，除了 `Vfx`）：

```gdscript
const CgFx := preload("res://scripts/heroes/cg_fx.gd")      # 注意在 heroes/ 下，不是 scripts/cg_fx.gd
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const Combat := preload("res://scripts/combat.gd")
const GroundScar := preload("res://scripts/ground_scar.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
```

任务书说 shaders 下有 276 个着色器，实数是：`shaders/` 129 个，全项目（不含 `.godot`）189 个。另有一批在 `assets/inherit/*`（bd_toon、fn_water、fd_shade、rb_ghost、xp_wind……）和 `scripts/inherit/*`（zp_ring、kh_mark、tb_cloud……）。

---

## 1. 积木表

列说明：**读屏** = 着色器是否采样屏幕（手机上贵）；**手机档** = `Vfx.lite` 为真时的表现；**预热** = 载入时是否已经编过着色器。

### 1.1 Vfx（`scripts/vfx.gd`，1558 行，`class_name Vfx`）

全局开关：`Vfx.root`（L19，所有临时节点的父）、`Vfx.warp_pos`（L22）/ `Vfx.warp_k`（L25）、`Vfx.terrain_hook`（L24）、`Vfx.lights`（L27，手机档 false）、`Vfx.lite`（L30）、`Vfx.mute`（L31）、`Vfx.crack_n`（L34，空间裂缝计数）。

Vfx 的线条件都走 `vfx_sprite.gdshader`（mode 0 细十字星 / 1 细线环 / 2 针形剑芒 / 3 微型飞剑剪影），`blend_mix`，**不读屏**，载入时「特效」那一批已预热（`warmup.gd` 文件头第 3 条）。

| 函数（行） | 签名 | 样子 | 读屏 / 手机档 |
|---|---|---|---|
| `space_ring` L1381 | `(pos, radius, color, dur := 0.5, strength := 0.05)` | **朝镜头**的一圈空间波动由里往外荡（`aura_warp.gdshader`，`render_priority = -90`） | 桌面读屏折射（RGB 略错位）；手机不读屏，画明暗波纹线。已预热（`warmup.gd` L31 AWAKE） |
| `space_crack` L1114 | `(pos, color, size, branches: int, dur := 0.45, fork := 0.0)` | 撞击点、**镜头平面上**几道锯齿黑缝 + 一线微光，停一下合上 | 不读屏。节点多：每道 3 段 × 3 笔 = 9 个节点（注释写的 ×2 是旧数），5 道就 45+。各 kit 都包 `if not Vfx.lite:` |
| `rift` L1092 | `(pos, facing, color, size := 1.0, dur := 0.35)` | 一道竖直细缝先张（TRANS_BACK）后合 + 一圈压扁细环，只有 2 个节点 | 不读屏 |
| `warp_pos` / `warp_k` | 静态变量；`main.gd _update_postfx`（L1552）每秒衰减 0.25 | 全屏以 `warp_pos` 为心的一下涟漪扭曲。常用值 0.013（普通）~0.02（觉醒），雷劫 0.014 + 0.005·r | 桌面走 `speed_blur.gdshader`；手机走 `impact_warp.gdshader`，只在有值时显示 |
| `place_streak` L164 | `(mi: Node3D, pos, dir, length, width)` | 把一根针形面片摆成「本地 +X = dir、面朝镜头」。只在调用那一刻对镜头，飞行物要每帧调 | — |
| `persistent_sprite` L150 | `(color, mode) -> MeshInstance3D` | 常驻的线条面片（飞行物的拖尾用，配 `place_streak`） | — |
| `_stroke` L1028 | `(a, b, color, width, hold, fade, flicker := false)` | a→b 一根针形细芒，停 hold 秒再 fade 秒淡掉。**电弧、裂缝、新月斩的笔画都是它** | 每笔一个节点 + 一个 tween |
| `lightning` L1047 | `(from, to, color, width := 0.14, dur := 0.22, segs := 6)` | 老式细线锯齿电弧（主色 + 白芯两层 `_stroke`） | 不是动漫墨边风，见第 2 节 |
| `thunder` L1076 | `(pos, color, power := 1.0)` | 天上两道 `lightning` 劈到 pos + 细环 + 放射线 + 火花 + 闪光 | 同上 |
| `shockwave` L1354 | `(pos, dir, color, power := 1.0)` | 垂直于 dir 的两三圈细环一前一后炸开 + 屏幕平面放射线 + 闪光 | 手机少一圈 |
| `dust` L664 | `(pos, amount := 12, speed := 4.0, size := 1.0)` | 尘土方块 | **默认落到 y = 0**，见下 |
| `debris` L655 | `(pos, dir, colors: Array, amount := 8, speed := 5.0, size := 1.0)` | 碎块方块 | 同上 |
| `crater` L1426 | `(pos, power := 1.0)` | 碎石 + 六向溅射 + 贴地灰环 + 火花；内部 `quake(pos, 2.6 + 1.8 * power)`，挖不动才 `ground_break` | — |
| `crater_hit` L1445 | `(pos, power := 1.0)` | 已有坑上再砸一下（不重铺裂纹） | 手机碎石减半 |
| `ground_break` L1473 | `(pos, power := 1.0, hold := 7.0)` | 假破坏：放射状黑色裂纹网格 + 一圈半埋石块，停 hold 秒再沉回 / 淡掉 | 石块一块一个节点（13·power + 5 块） |
| `quake` L1421 | `(pos, radius) -> bool` | 经 `terrain_hook` 真挖坑，返回挖没挖成 | — |
| `flash_light` L334 | `(pos, color, energy, rng, dur)` | 一盏瞬时点光 | **`Vfx.lights` 为 false 时直接返回**（手机档） |
| `glint` L566 | `(pos, color, size := 0.75)` | 一粒十字星 | — |
| `line_sparks` L198 | `(pos, dir, color, amount, speed, spread := 40.0, life := 0.35)` | CPUParticles 线形火星 | — |
| `impact` L629 | `(pos, swing_dir, color, tier: int, scale := 1.0)` | 命中套件，tier 0 轻击 / 1 重击 / 2 弹反 / 3 处决 / 4 下砸 | — |
| `body_ghost` L795 | `(src: Node3D, color, alpha := 0.5, dur := 0.28)` | 半透明染色残影，见第 4 节 | — |
| `blade_ghost` L727 | `(xf: Transform3D, mesh: Mesh, color, alpha := 0.38, dur := 0.11)` | 武器网格的残影 | — |
| `vanish` L1412 / `blink_start` L986 / `warp_line` L971 / `dash_start` L482 / `dash_end` L494 / `sonic_boom` L407 | 见文件 | 老瞬身 / 冲刺的线条套件（细环收拢、短线、音爆锥） | 线条语言，比较素 |

典型调用（原样摘自现有 kit）：

```gdscript
Vfx.space_ring(a, 1.2, main(aw), 0.3, 0.05)                         # zs_fx.gd:386 雷步起点
Vfx.space_crack(pos, p["fx"], 1.8, 3, 0.45, 0.3)                    # kit_fozhang.gd:1382（外面包了 if not Vfx.lite）
Vfx.shockwave(p, Vector3.UP, main(aw), 0.55)                        # zs_fx.gd:466
Vfx.dust(at, 3 if not big else 6, 2.2, 0.6)                         # fj_field.gd:162
Vfx._stroke(a, b, c[0], 0.7, 0.06, 0.22)                            # zs_fx.gd:381
if Vfx.warp_k < wk: Vfx.warp_pos = stop_at; Vfx.warp_k = wk         # cg_wave.gd（wk = 0.013，觉醒 0.02）
```

坑：`Vfx.debris` / `dust` 默认落到 y = 0。地面不在 0 的图要照 `dragon_fx._rocks`（`dragon_fx.gd:151`）自己建：

```gdscript
var d: Node = Vfx.DEBRIS.new()
d.set("floor_y", pos.y)
Vfx.root.add_child(d)
d.call("burst", pos + Vector3.UP * 0.3, dir, ROCK, n, speed, size)   # 或 d.call("dust", pos, n, speed, size)
```

### 1.2 CgFx（`scripts/heroes/cg_fx.gd`，391 行）

| 函数（行） | 签名 | 样子 | 读屏 / 手机档 / 预热 |
|---|---|---|---|
| `ring_warp` L315 | `(pos, normal, radius, col, dur := 0.45, strength := 0.07)` | **立着的**（法线 = normal）一圈空间波动（`space_wave.gdshader`，`render_priority = -90`，`hole 0.02`） | 桌面读屏；手机画成对的明暗波纹线。已预热 |
| `slash` L105 | `(center, fwd, swing, radius, span: int, col, aw: bool, dur := 0.26)` | 新月刀光（`blade_wave.gdshader` 三层色阶 + 外沿墨边，内沿随 age 撕开） | 不读屏。已预热 |
| `fly_arc` L125 | `(center, fwd, swing, radius, span, col, aw, dist, dur := 0.22)` | 飞出去 dist 米的新月 | 同上 |
| `needles` L181 | `(pos, axis, kind: int, col, aw, reach := 3.0, dur := 0.34, width := 0.07, n := 0)` | 一把针芒，kind 0 扇面 / 1 四面 / 2 贴地一圈 / 3 窄锥。**一个网格一次绘制** | 不读屏。手机 n × 2/3。已预热 |
| `cut` L216 | `(pos, dir, length, col, aw, hold := 0.05, k := 1.0)` | 一道直切线（暗 + 刃 + 芯三笔） | — |
| `hit_fx` L230 | `(pos, swing, fwd, col, aw, heavy := false)` | 刀类命中套件 | — |
| `wave_hit` L247 | `(pos, dir, swing, col, aw, big)` | 飞刃到头的收尾 | — |
| `scar` L270 | `(from, to, col, aw)` | **沿弹道的一条缝**，见第 3 节 | 3 笔 `_stroke` |
| `tear` L354 | `(pos, dir, r0, r1, dur)` | 绕飞行轴的一圈断续墨弧（`air_tear.gdshader`），r0 → r1 胀开 | 不读屏不用贴图。**颜色写死墨黑 + 暗红**，换色要抄一份 |
| `air_split` L380 | `(pos, dir, radius, col, aw, rich)` | = `ring_warp`（半径 ×2.2 / ×1.6）+（rich 时）1~2 圈 `tear` + 贴地 `needles` | — |
| `pal` L23 / `wave_mat` L78 / `crescent` L41 / `arc_basis` L93 | `pal(col, aw) -> [刃线, 刀身, 暗部]`；`wave_mat(p: Array, ink := 0.6, flow := 3.0)`；`crescent(span: int, kind: int) -> ArrayMesh`；`arc_basis(fwd, swing) -> Basis` | 自己拼新月时用 | — |
| `warm_nodes` L284 | `() -> Array` | 由 `kit_canghong2.gd:1350` 转交 | — |

典型调用：

```gdscript
CgFx.ring_warp(from + dn * 0.6, dn, 1.5, p["main"], 0.32, 0.05)     # xb_fx.gd:286
CgFx.ring_warp(pos + d * 1.2, d, 2.2, p["main"], 0.36, 0.055)       # xb_fx.rush_ring，每 5 米一圈，离镜头 ≤ 5 米跳过
CgFx.needles(pos, d, 3, p["glow"], false, 3.2 * k, 0.3, 0.09, 16)   # xb_fx.gd:307
CgFx.tear(pos + d * 0.8, d, 1.2, 2.6, 0.4)                          # xb_fx.gd:482
CgFx.cut(pos, (s * 0.35 + up).normalized(), 3.0, main(aw), false, 0.04, 0.9)   # zs_fx.gd:367
```

`tear` 的换色版（照抄即可，`dragon_fx.gd:125`）：

```gdscript
static func _tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, ca: Color, cb: Color, a := 0.92) -> void:
	var m := ShaderMaterial.new()
	m.shader = TEAR                                  # preload("res://shaders/air_tear.gdshader")
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", a)
	m.set_shader_parameter("col_a", ca)
	m.set_shader_parameter("col_b", cb)
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx._fx_quad()
	...  # 朝 dir 的基，随机转一下，tween 放大到 r1 * 2 + age 0 → 1，完了 queue_free
```

### 1.3 QiFx（`scripts/qi_fx.gd`，145 行）

| 函数（行） | 签名 | 样子 | 读屏 / 手机档 |
|---|---|---|---|
| `wave` L40 | `(pos, radius, col, dur, inward: bool, strength := 0.06, delay := 0.0, calm := 0.55)` | **平躺的**一圈空间波动。`inward = true` 波前从外收到中心（聚气），否则往外荡 | `space_wave`，同 `ring_warp` |
| `gather_pulse` L72 | `(pos, col, radius := 7.0, dur := 0.7)` | 聚气一拍：脚下一层 + 腰上一层 | 手机只放脚下一层 |
| `burst` L82 | `(pos, col, power := 1.0, flash := true)` | 觉醒爆开：气罩球（`qi_bubble.gdshader`，胀到 11 × power）+ 两层往外的波（13 / 9 × power）+ 身上一白 | 气罩读屏 |
| `swell` L113 | `(pos, col, power := 1.0)` | `burst` 的手机安全版：手机档不放气罩（兼容渲染器里气罩是乳白膜，镜头在里面等于整屏白一下） | **手机上要爆开就用它** |
| `warm_nodes` L126 | `() -> Array` | `hero_fx.warm`（`hero_fx.gd:310`）直接调 | 已预热 |

```gdscript
QiFx.wave(body - Vector3.UP * 0.6, 3.2, p["main"], 0.24, true, 0.035)          # xb_fx.gd:262 蓄拳收气
QiFx.wave((a + b) * 0.5, minf(l * 0.5, 5.0), main(aw), 0.3, false, 0.035)      # zs_fx.gd:470
```

用户两次否过聚气 / 突破 / 觉醒上的彩带旋涡、彩丝、细环射线：**聚气、觉醒只用空间波动**。

### 1.4 HeroFx（`scripts/hero_fx.gd`，333 行）

| 函数（行） | 签名 | 说明 |
|---|---|---|
| `ok` L39 | `() -> bool` | `Vfx.root` 在树里 |
| `send` L64 | `(player: Node, kind: int, pos: Vector3, dir: Vector3, roll := 0.0)` | 发联机画面号（内部 `net.send_hero_fx`）；单机什么都不做 |
| `remote` L49 | `(kind, pos, dir, roll, col)` | 对面收到后按号段转给 `kit.remote_fx` |
| `block_ring` L215 | `(pos, r, colors: Array, n: int, size := 0.7, rise := 1.2, hold := 0.5)` | 地上拱起一圈石块，停一下沉回。一块一个节点 + tween；手机 n × 0.6 |
| `block` L165 | `(mesh, pos, dir, color, size, alpha := 0.8, add := false, line := Color(0,0,0,0)) -> MeshInstance3D` | 一个方块体块 |
| `block_mat` L73 | `(color, alpha := 0.8, add := false)` | 不受光体块材质（`disable_fog`） |
| `outline_mat` L88 | `(color, alpha := 0.9, grow := 0.045)` | 背面外扩描边的 StandardMaterial，当 `next_pass` 用 |
| `shock_line` L238 | `(from, dir, length, color, power, gap := 3.2)` | 沿线一串冲击 |
| `floor_y` L255 | `(player, p)` | 地面高度 |
| `frozen_self` L266 | `(player, sec)` | 冰壳（法诀冻结） |
| `warm` L292 | `(holder: Node3D, at: Vector3, right: Vector3)` | 预热入口，见第 8 节 |

```gdscript
HeroFx.block_ring(g, r * 0.7, STONES_AW if aw else STONES, 10 if not Vfx.lite else 6, 0.55 * k, 1.0 * k, 0.35)   # xb_fx.gd:373
HeroFx.send(player, FX_ZCRACK, crack, (tp - crack).normalized(), 0.0)                                           # kit_fozhang.gd:1285
```

贴镜头的石块会糊屏，要用带距离判断的照抄版 `DragonFx.block_ring_cam(pos, r, colors, n, size := 0.7, rise := 1.2, hold := 0.5, near := 4.0)`（`dragon_fx.gd:187`）。

### 1.5 kit 的判定 / 破坏（`scripts/kit_base.gd` L186–310，kit 里直接调，不带前缀）

| 函数（行） | 签名 |
|---|---|
| `near_target` L191 | `(r) -> Node3D` |
| `aim_dir` L199 | `(t = null)` |
| `hit_area` L209 | `(center, radius, info: Dictionary, skip: Array = []) -> int` |
| `hit_line` L228 | `(from, dir, length, width, info, skip) -> int` |
| `blast` L272 | `(pos, radius, power := 1.0, dir := Vector3.ZERO)` |
| `trench` L281 | `(from, to, width, power := 1.0)` |
| `floor_y` L291 | `(p)` |
| `units` L301 | `(u)`，**已含觉醒 ×1.3**，别再乘 |

`_hit_one` 的默认值：`stun 0.6`、`kb 6.0`。

```gdscript
blast(g, 1.6, 0.45)                                              # kit_xuantie_benleiquan.gd:820 普通落地，浅
blast(pos, 1.5 if not wall else 2.0, 0.8, d)                     # :1402 带方向
blast(g, FIN_R, 2.0)                                             # :1658 终结
trench(_gpos(a0), _gpos(player.global_position), 1.2, 0.35)      # :1147 冲刺犁沟
trench(p0, p1, 3.2 if wave else 1.6, 1.0 if wave else 0.55)      # kit_rongyan_bengquan.gd:723
```

### 1.6 Destruct（`scripts/destruct.gd`，489 行）——`blast` / `trench` 的底层

- 常量：`R_MAX := 8.0`、`MERGE_T := 0.2`（同点 0.2 秒内合并）、`TRENCH_MAX := 64.0`、`SHALLOW := 0.3`、`CRASH_MIN 10`、`PIERCE_SPD 20`。
- `static func blast(pos, radius, power := 1.0, dir := Vector3.ZERO, opts := {}) -> bool`（L205）。半径钳到 1.0~8.0，power 钳到 0.3~2.5。opts：`remote / quiet / depth_k / hook / colors`。**深度只有两档**：正常 1.0，`depth_k < 0.99` 一律当浅坑 0.3。
- 三种图：
  - 模式 1（新的格子图，真破坏）：坑深 `r * 0.5 * clamp(power, 0.6, 1.5) * depth_k`，**只有 `pos.y - 地面 <= r * 0.75 + 0.5` 才挖**。
  - 模式 2（老草原）：`terrain_blast(pos, r)` + 碎块。
  - 模式 3（只有画面）：`destruct_fx.rim(gp, r * 0.8, colors, power)` 翻一圈石板，条件 `pos.y - gy2 <= r * 0.75 + 0.8`。
- `trench(from, to, width, power := 1.0, opts := {})`（L319）：长度 ≤ 64，`r := clampf(width * 0.5, 1.2, 4.0)`，2~36 段，模式 1 分帧挖。
- 联网在内部做（`_send`），kit 不用管。
- `destruct_fx.gd`：`rim(pos, radius, cols, power)`（L212）=「冲击点周围翻起一圈石板，歪着插在地上，留一会儿」；`REST := 1.3`（手机 1.1），石板上限 `CAP 240`（手机 96）。

### 1.7 GroundScar（`scripts/ground_scar.gd`，227 行，Node3D）

一路连着出的地痕：`add(at, dir, k)` 落一个点（黑色裂纹条 + MultiMesh 环形缓冲的石块，上限 72 / 手机 40 + 碎块），`cut()` 断线。`HOLD 4.5`、`POP 0.14`、`SINK 0.9`、`FADE 1.2`。不新增着色器。用法（`fz_palm.gd:316–342`）：

```gdscript
static func _scars() -> Array:                    # 共用一条，挂 Vfx.root 的 meta，别每招新建
	...
	var sc: Node = GroundScar.new()
	sc.set("lite", Vfx.lite)
	Vfx.root.add_child(sc)
	Vfx.root.set_meta(key, sc)
...
(sc[0] as Node).call("add", g + side * hw, d, 0.75 + 0.25 * k)      # 每走 0.9 米（手机 ×1.5）落一个点
```

### 1.8 cg_wave（`scripts/heroes/cg_wave.gd`，342 行，飞行刀刃节点）——做飞行雷矛的结构模板

可配变量：`dir, swing, radius, col, aw, big, pierce, quiet, hit_r, on_hit: Callable（目标, 接触点）, skip, floor_fn, speed（默认 48）, reach（44）, ring_gap（4.5，手机 ×2）, ring_r, ring_k（0.06）, spray, skim, grow_far, split（1 波动 / 2 血刃）, smoke, clash_k, on_clash, wreck, wreck_rk, wreck_shallow, wreck_path`。

每帧做的事（照抄结构即可）：

1. 本体网格 + 两根 `Vfx.persistent_sprite(color, 2)` 拖尾，每帧 `Vfx.place_streak(_glow, mid, dir, tail * 1.25, 0.34 * radius / 2.2)`，拖尾最长 9 米。
2. 每飞 `ring_gap` 米放一圈 `CgFx.air_split(...)` 或 `Vfx.space_ring(...)`。
3. 屏幕涟漪：`if Vfx.warp_k < wk: Vfx.warp_pos = stop_at; Vfx.warp_k = wk`。
4. 命中判定：`Proj.targets(tree)`、`Proj.aim_of(n)`、`Proj.body_r(n)`（`scripts/spell_projectile.gd`）。
5. 落地：`b.y < fy + 0.15` 停。
6. `_blast`：在空中炸时**再对正下方地面点补一发**（老草原只认贴地的爆破）。
7. `_end` → `CgFx.wave_hit` + `CgFx.scar(_from, pos, col, aw)`。

### 1.9 镜头 + 后处理

`scripts/camera_rig.gd`（801 行）：

| 函数（行） | 说明 |
|---|---|
| `add_trauma(v)` L334 | 震屏 |
| `fov_punch(deg)` L339 | 视野一顶。现有用量 5~14 度 |
| `warp_follow(offset: Vector3)` L345 | **瞬移专用**：取景中心从旧位置平滑追到新位置，`offset = 旧位置 - 新位置`，上限 `WARP_MAX := 4.0` |
| `impact(v)` L363 | 局部空间破碎（屏幕碎片）。现有用量 0.15~0.45；`impact_r := 0.95`（L111），雷劫高档临时提到 ≥ 1.1 做全屏碎再还原 |
| `kick_rush(v)` L368 | 冲刺速度线。现有用量 0.3~0.8 |
| `push_in(v)` L373 / `slam(power)` L378 / `duel_hold(sec)` L352 | 推近 / 下砸 / 对拳定镜 |
| `cine_k / cine_xf / cine_fov` L58–60 | 过场接管（普通招别用满） |
| 软请求 `cam_req()` | kit 里写 `func cam_req() -> Dictionary`，`_req_tick`（L387）每帧取。键：`dist`（倍率）、`height`、`side`、`fov`、`roll`、`pitch`、`lag`、`focus`、`follow`、`rate`。零值 `REQ_ZERO`（L67） |

```gdscript
player.cam.warp_follow(old - to_feet)                                         # kit_baiyou_dunxing.gd:301
cam.fov_punch(8.0); cam.kick_rush(0.8); Combat.hitstop(0.04)                  # kit_xuantie_benleiquan.gd:1013–1016 冲拳出手
cam.fov_punch(14.0); cam.impact(0.45); Combat.hitstop(0.13)                   # :1662–1665 终结落地
return {"dist": 1.5, "height": 2.0, "fov": 8.0, "lag": 0.25, "rate": 3.0}     # kit_baixiao_yufeng.gd:1209 cam_req 示例
return {"fov": 14.0, "roll": roll, "lag": 0.05, "pitch": -0.15, "rate": 7.0}  # :1217 俯冲
```

后处理 `main.gd _update_postfx(dt)`（L1552）：

- 桌面一层 `shaders/speed_blur.gdshader`：边缘径向模糊（12 次采样，**带色散**）、速度线（`strength` ← `cam.blur_strength`）、冲刺线（`rush` ← `cam.rush_view`）、空间破碎（`impact` ← `cam.impact_k`）、涟漪扭曲（`warp_c / warp_k / warp_r`）。
- 手机两层：速度线（不读屏）+ `shaders/impact_warp.gdshader`（只在 `cam.impact_k > 0.01 or wk > 0.0005` 时显示，≤ 2 次屏幕采样，**没有色散、没有径向模糊**）。
- `warp_r = clampf(7.0 / 镜头到 warp_pos 的距离, 0.1, 0.5)`。

`scripts/combat.gd`：

```gdscript
static func hitstop(sec: float, scale := 0.03) -> void          # L32 顿帧，真实时间秒
static func clear_hitstop() -> void                             # L39 闪现打断出招时用
static func slowmo(low := 0.15, hold_sec := 0.4, ramp := 0.45) -> void   # L44 直接改 Engine.time_scale
static func slowmo_release(ramp := 0.14) -> void                # L53 提前结束慢动作
```

`Combat.cdt(dt)` 是战斗时钟（`xs_rift.gd:150` 用它走寿命）。

### 1.10 AwakenCine + 漫画帧

`scripts/awaken_cine.gd`（472 行，只读了前 250 行）：蓄势（最长 0.9 秒，`Combat.slowmo(BUILD_SLOW, 0.55, 0.1)`）→ 冲击帧 `FRAMES [0.11, 0.07, 0.13]` → 放开 0.62 秒，总长 1.55。CanvasLayer 第 30 层 + `manga_frame.gdshader`，主角剪影走小视口（层位 `1 << 11`）。可复用的静态函数：

```gdscript
static func ui_hide(tree: SceneTree) -> Array        # L105
static func ui_restore(hidden: Array)                # L134
static func hide_node(nd)                            # L143
static func show_node(nd)                            # L155
static func warm(player, holder)                     # L184，warmup.gd:725 调
```

几乎每个传承的特效库都自带一个小 `manga(center_world, dur)`，写法一样（`zp_fx.gd:433–464`）：

```gdscript
static func manga(center_world: Vector3, dur := 0.18) -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport(); var cam := vp.get_camera_3d(); var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new(); layer.layer = 30; Vfx.root.add_child(layer)
	var m := ShaderMaterial.new(); m.shader = MANGA          # preload("res://shaders/manga_frame.gdshader")
	m.set_shader_parameter("k", 1.0); m.set_shader_parameter("invert", 1.0); m.set_shader_parameter("lines", 1.0)
	m.set_shader_parameter("seed", randf() * 50.0); m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	m.set_shader_parameter("bars", 0.0); m.set_shader_parameter("dim", 0.0); m.set_shader_parameter("sil", 0.0)
	var cp := Vector2(0.5, 0.55)
	if cam != null and not cam.is_position_behind(center_world):
		cp = (cam.unproject_position(center_world) / vs).clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))
	m.set_shader_parameter("center", cp)
	var rect := ColorRect.new(); rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE; rect.material = m; layer.add_child(rect)
	var tw := layer.create_tween(); tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08); tw.tween_callback(layer.queue_free)
```

`bd_fx.gd:615` 的版本多一个竖排毛笔题字参数。

### 对雷神传承意味着什么（第 1 节）

- 需求里「猛冲的镜头模糊」：径向模糊 + 色散**只在桌面档存在**。手机档只有速度线和涟漪扭曲。猛冲在手机上要靠 `kick_rush` + `fov_punch` + 一串立着的 `ring_warp` 撑。
- 「越肩视角」「镜头快速拉远」能用 `cam_req()` 做，不用接管镜头：`side` 给越肩、`dist` 给拉远、`rate` 给快慢。
- 「子弹时间」现成的是 `Combat.slowmo`，它改的是全局 `Engine.time_scale`。**真联机 PvP 里本机单方面慢下来会怎样没查**，见文末问题。
- 「雷矛射到地上破坏地形」：`blast` 半径最大 8、空中不挖；雷矛斜着扎地时落点就是地面点，没问题；从高空往下射要用落点的地面坐标调。老草原图要补正下方那一发。
- 破坏的联机同步是 Destruct 自己做的；特效的同步要自己发 `HeroFx.send`。

---

## 2. 闪电

项目里五处闪电，三种技术：

| 实现 | 文件 | 技术 | 风格 | 结论 |
|---|---|---|---|---|
| `Vfx.lightning` / `Vfx.thunder` | `vfx.gd` L1047 / L1076 | 每段两笔 `_stroke`（主色 + 白芯） | 老「线条语言」，细、无墨边 | 雷劫用（`tribulation.gd`：`Vfx.lightning(from, to, col, w, 0.3, 10)` ×2）。不够动漫，别当主力 |
| 朱砂霹雳弹 `zp_fx.zap` | `scripts/inherit/zhusha_pilidan/zp_fx.gd` L392 | 两道 `Vfx.lightning` + 一粒星 | 同上 | 不用 |
| 紫电双斩 `zs_fx.bolt` | `scripts/inherit/zidian_shuangzhan/zs_fx.gd` L268 | 同一组折点画三层 `_stroke`：墨紫衬底（w×2）+ 本色（w）+ 白芯（w×0.36） | 动漫三笔，有衬底 | 小电弧可用。一道 6 段 = 18 个节点，别成串放 |
| 紫电双斩 `zs_fx.zig_mesh` / `rline` | 同上 L218 / L435 | 方截面细棒拼的**实心**折线，`dragon_half` + 墨线描边，受光 | 实心、能常驻 | **常驻的电**（插着的雷矛身上爬的、残雷线）首选 |
| 法诀 `fj_bolt.gd` + 玄铁奔雷拳 `xb_bolt.gd` | `scripts/fajue/fj_bolt.gd`、`scripts/inherit/xuantie_benleiquan/xb_bolt.gd` | 中点位移折线，画成朝镜头的三角带（ImmediateMesh），着色器 `shaders/fj_bolt.gdshader` 横向三层硬边 | **最像动漫的雷**：墨边 → 本色 → 白芯，能分叉、会抖、能从一头长出来 | **首选**，一道雷一个节点一次绘制 |

`shaders/fj_bolt.gdshader`（全文 42 行，`unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled`）的接口：

```glsl
uniform vec4 col_core : source_color;   // 白芯
uniform vec4 col_glow : source_color;   // 本色
uniform vec4 col_dark : source_color;   // 墨边
uniform float alpha = 1.0;
uniform float reveal = 1.0;             // 只画到 UV.x <= reveal（先导从起点长出来，最前端更亮）
uniform float glow = 0.0;               // 主击那一下整条鼓亮
// UV.x 沿雷的进度，UV.y 横向 0..1；COLOR.a 这一段的浓淡；COLOR.r < 0.5 = 外面那层宽而淡的辉（不画墨边和白芯）
```

`xb_bolt.gd`（187 行）的接口和核心：

```gdscript
const SHADER := preload("res://shaders/fj_bolt.gdshader")
const PAL := {"core": Color(0.92, 1.0, 1.0), "glow": Color(0.25, 0.92, 1.0), "dark": Color(0.02, 0.08, 0.16)}
const PAL_AW := {"core": Color(1.0, 0.92, 0.82), "glow": Color(1.0, 0.3, 0.14), "dark": Color(0.16, 0.01, 0.0)}

static func strike(from: Vector3, to: Vector3, w: float, dur: float, aw_on: bool, opts := {}) -> Node3D
#   opts: lead（先导长出来的秒数）· rough（折得多狠，默认 0.14）· levels（细分层数，默认 4）·
#         branches（分叉数，手机 ≤ 1）· halo（外面一层宽辉）· glow（主击鼓亮）· flick（寿命里换几次形状，默认 2）
static func arc(from: Vector3, to: Vector3, w: float, dur: float, aw_on: bool) -> Node3D
#   = strike(from, to, w, dur, aw_on, {"rough": 0.24, "levels": 3, "flick": 1})
static func jag(p0: Vector3, p1: Vector3, rgh: float, lv: int, rng: RandomNumberGenerator) -> PackedVector3Array
```

折线（`jag`，L66）：

```gdscript
	var pts := PackedVector3Array([p0, p1])
	var amp := p0.distance_to(p1) * rgh
	...
	for _l in lv:
		var np := PackedVector3Array()
		for i in pts.size() - 1:
			np.append(pts[i])
			var m := (pts[i] + pts[i + 1]) * 0.5
			np.append(m + (u * rng.randf_range(-1.0, 1.0) + v * rng.randf_range(-0.6, 0.6)) * amp)
		np.append(pts[pts.size() - 1])
		pts = np
		amp *= 0.52
```

带子（`_rebuild`，L131）：

```gdscript
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in n:
			var p := pts[i]
			var tg := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
			var side := tg.cross(cpos - p)                      # cpos = 镜头位置：带子朝镜头
			...
			var ww := w * (1.0 - 0.35 * t * (1.0 if fade < 1.0 else 0.4))
			side = side.normalized() * ww * 0.5
			var ca := Color(0.0 if hl else 1.0, 1, 1, fade * ...)   # r = 0 表示辉层
			_im.surface_set_color(ca); _im.surface_set_uv(Vector2(uu, 0.0)); _im.surface_add_vertex(to_local(p + side))
			_im.surface_set_color(ca); _im.surface_set_uv(Vector2(uu, 1.0)); _im.surface_add_vertex(to_local(p - side))
		_im.surface_end()
```

寿命（`_process`，L172）：先导期只推 `reveal`；到 `_flick_at` 的时刻重新 `_shape()`（换形状 = 雷在闪）；`glow` 线性退掉；`alpha = 1.0 - smoothstep(0.55, 1.0, k)`；到点 `queue_free`。节点 `top_level = true`，`extra_cull_margin = max(16, 长度)`，`render_priority = 4`。

现成的组合配方（`scripts/inherit/xuantie_benleiquan/xb_fx.gd`，732 行，雷系 kit 的最佳参照）：

```gdscript
static func zap(a, b, aw, w := 0.14)                       # L238 一道小电
static func spark_burst(c, r, n, aw, w := 0.16, up_bias := 0.3)   # L244 从一点往四周窜 n 道电（命中麻痹的电花）
static func brace(pos, fwd, k, aw, first)                  # L423 蓄力：电弧往身上收
static func rush_start / rush_step(pos, d, spd, lo, aw) / rush_ring   # L439 / L452 / L475 冲刺三件套
static func rush_scar(a, b, aw)                            # L519 地上一道停 1 秒的雷痕：
#   XbBolt.strike(a + UP*0.2, b + UP*0.2, 0.42, 1.0, aw, {"rough": 0.08, "levels": 3, "flick": 3})
static func sky_bolt(at, aw, w := 0.9)                     # L528 天雷：
#   XbBolt.strike(top, at, w, 0.4, aw, {"lead": 0.08, "rough": 0.12, "levels": 5, "branches": 3, "halo": true, "glow": 1.0, "flick": 2})
static func bolt_line(from, dir, length, aw)               # L321 注释：沿镜头轴的横雷只看得见断面，要靠沿线一串竖着的天雷读出来
static func fin_land(...)                                  # L667 最大一击的配方
```

法诀那边的「感电」先例：`fj_bolt.gd` 的 `strike(c: RefCounted, at: Vector3, r: float, units: float)` 命中后给目标挂感电，身上窜小弧 `arc(ec + UP*0.9, ec - UP*0.7, 0.14, 0.12, 0.3)`；状态在 `scripts/fajue/fj_elem.gd` 的 `shock`。`fj_bolt.arc(from, to, w := 0.09, dur := 0.08, rgh := 0.2)` 的配色写死紫色。

### 对雷神传承意味着什么（第 2 节）

- **`xb_bolt.gd` 不能直接用**：配色只认布尔 `aw`，在 `PAL / PAL_AW` 两个常量里挑。宙斯的白金 / 黑白配色要**抄一份成自己的节点**（比如 `lz_bolt.gd`），把三色做成参数。着色器 `fj_bolt.gdshader` 原样复用，不算新着色器，法诀和奔雷拳都已预热（`xb_fx.warm_nodes` 还摆了一份兜底，照做）。
- 带子的朝镜头方向只在建网格那一刻算。寿命 ≤ 1 秒没事；要挂 2 秒（残影上的电丝）就靠 `flick` 定期重建，或改用实心的 `zig_mesh`。
- **准星方向射出去的雷矛正好沿镜头轴**，一道沿弹道的横雷从身后看只是一个点。飞行拖尾不能只靠沿弹道的带子，要加往侧面甩出去的分叉（`branches`）、立着的波动圈、地上的雷痕。
- 白色闪电在试剑台白地、亮天上会糊成一片：`col_dark` 墨边一定要留，宽度别省。
- 一道 `strike` 一个节点；`zs_fx.bolt` 一道十几个节点。链电 / 多目标用前者。

---

## 3. 空间撕裂

| 实现 | 位置 | 形态 | 能不能「沿弹道、出现后 0.6 秒闭合」 |
|---|---|---|---|
| `Vfx.space_crack` | `vfx.gd` L1114 | 镜头平面上、从一点放射的锯齿缝 | 不能，是点状放射。大招落点用 |
| `Vfx.rift` | `vfx.gd` L1092 | 一点上一道竖缝，先张后合（缩放） | 点状。**有张 → 合的动作**，2 个节点，可沿弹道隔几米放一个 |
| `CgFx.scar` | `cg_fx.gd` L270 | **from → to 的直缝**，约 0.46 秒 | **最接近**。但只是淡出，没有「合上」的动作 |
| `CgFx.tear` / `air_split` | `cg_fx.gd` L354 / L380 | 绕飞行轴的墨弧圈 | 是圈不是缝，配合用 |
| 对拳空间裂缝 `air_melee._brawl_crack` | `air_melee.gd` L2571 | `space_crack` + `_warp` +（大的）`rift` + `cam.impact` | 点状 |
| 佛掌裂缝飞掌 `kit_fozhang._crack_fx` | `kit_fozhang.gd` L1355 | 朝镜头的椭圆裂口，`fozhang_fx.gdshader` mode 4，`reveal` 0.02 → 1 撕开、停 0.35 秒、0.2 秒合上 | 证明了「用一个 `reveal` 参数做撕开 → 停 → 合上」。但它是椭圆不是长条 |
| **虚空摄石的门 `xs_rift.gd`** | `scripts/inherit/xukong_sheshi/xs_rift.gd`（178 行）+ `xs_fx.gd` | 纯黑椭圆 + 参差白边 + **两侧错开的青 / 品红细边（色散，抖着）**，竖着裂开、往两边撑开，合门往中间一合 | **做法可以直接搬到长条上**，不用新着色器，见下 |

`CgFx.scar`（原样）：

```gdscript
const VOID := Color(0.03, 0.01, 0.04)
static func scar(from: Vector3, to: Vector3, col: Color, aw: bool) -> void:
	if not HeroFx.ok() or from.distance_to(to) < 1.0:
		return
	var p := pal(col, aw)
	if aw:
		Vfx._stroke(from, to, VOID, 0.34, 0.2, 0.26)
		Vfx._stroke(from, to, VOID, 0.2, 0.22, 0.26)
		Vfx._stroke(from, to, p[1], 0.07, 0.16, 0.3, true)
	else:
		Vfx._stroke(from, to, p[1], 0.2, 0.03, 0.24)
		Vfx._stroke(from, to, p[0], 0.07, 0.05, 0.2)
```

`Vfx.rift` 的张合（原样，L1095–1100）：

```gdscript
	var slit := _streak(pos, up, Color.WHITE.lerp(color, 0.35), 1.5 * size, 0.02)
	var tw := slit.create_tween()
	tw.tween_property(slit, "scale", Vector3(1.7 * size, 0.42 * size, 1.0), dur * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(slit, "scale", Vector3(2.0 * size, 0.02, 1.0), dur * 0.7).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(slit.material_override, "shader_parameter/alpha", 0.0, dur * 0.7).set_ease(Tween.EASE_IN)
```

虚空摄石的门怎么搭（`xs_rift.gd:83–112`，`xs_fx.gd:25–113、146–204`）：

```gdscript
# 三层边的配色（都走 dragon_half + dragon_half_outline，只换 uniform）
const RIM_WHITE := {"hi": Color(1,1,1), "lo": Color(0.7,0.68,0.8), "glow": Color(1,1,1), "accent": Color(1,1,1), "line": Color(0,0,0.02)}
const RIM_CYAN  := {"hi": Color(0.4,0.95,1.0), "lo": Color(0.1,0.4,0.5), "glow": Color(0.4,0.95,1.0), ...}
const RIM_MAG   := {"hi": Color(1.0,0.4,0.85), "lo": Color(0.5,0.1,0.4), "glow": Color(1.0,0.4,0.85), ...}

static func void_mat() -> StandardMaterial3D:        # 洞里的黑
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.0, 0.0, 0.012, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	m.disable_fog = true
	return m

# 节点：一张黑面 + 三圈边（青、品红各错开 6 厘米并往后 3 厘米，白的在正中）
for pair: Array in [["cyan", Vector3(0.06, 0.02, -0.03)], ["mag", Vector3(-0.06, -0.02, -0.03)], ["white", Vector3.ZERO]]:
	var m := XsFx.mat(aw, str(pair[0]), 0.03)
	var rim := MeshInstance3D.new()
	rim.mesh = XsFx.rift_rim_mesh()        # 一圈参差白边 + 6 道往外撕的裂纹，全是 DragonBody._prism 拼的
	...
# 撕开 / 合上 = 只缩放宽度那一轴
global_basis = b * Basis.from_scale(Vector3(sz * sx, sz * (0.6 + 0.4 * minf(k * 1.6, 1.0)), 1.0))   # sx = max(k, 0.02)
# 色散边每 0.08 秒换一个错位（「空间不稳」）
rim.position = b * randf_range(0.6, 1.6) + Vector3(randf_range(-0.015, 0.015), randf_range(-0.015, 0.015), 0.0)
# 合上：0.22 秒 k 从 1 → 0，同时 QiFx.wave(pos, 2.6, col, 0.28, true, 0.05)
# 离本机镜头 6.5 米内整扇门缩小：near_k = clampf((cam_d - 1.5) / 5.0, 0.22, 1.0)
```

`xs_fx.big_rift(c, r, grow, aw, normal := Vector3.DOWN) -> Node3D`（L557）和 `big_rift_close(h, c, r, aw)`（L621，0.22 秒 TRANS_BACK 合上 + 往里收的波 + 桌面档 `space_crack`）是同一套的放大版。`big_rift_fit(c, r)`（L593）处理「别罩在本机镜头上」。

### 对雷神传承意味着什么（第 3 节）

- 「武器划过的地方空间撕裂、然后闭合」**没有现成的一键函数**，但两条路都不用新着色器：
  - 快版：照 `CgFx.scar` 写自己的 `Vfx._stroke(from, to, VOID, 宽, hold ≈ 0.35, fade ≈ 0.25)` 两笔黑 + 一笔亮边。只会淡出，不会合。
  - 正式版：照虚空摄石的门，拼一个**长条**网格（黑面条 + 两条参差白边 + 青 / 品红错位边），建节点时把宽度轴摆成「垂直于弹道、又垂直于视线」，宽度轴缩放 0.02 → 1（约 0.08 秒）→ 停 → 1 → 0.02（约 0.22 秒），合上那一拍沿线放 `QiFx.wave(..., inward = true)` 或 `Vfx.rift`。材质全是 `dragon_half` + 描边 + 标准材质，**已预热**。要新写的只是一个网格生成函数。
- 弹道沿镜头轴时，长条是往纵深走的一条楔形线，读得出但不够。要隔 4.5~6 米加立着的圈（`ring_warp` 或换色的 `tear`，法线 = 弹道方向），从身后看是一串同心圈。手机间距翻倍。
- 白边 + 青 / 品红错位就是参考图里的「色散彩虹边」，而且不读屏、手机能跑。见第 6 节。
- 虚空摄石这套画面用户有没有点头，没查到记录。

---

## 4. 残影

| 实现 | 位置 | 做法 | 评价 |
|---|---|---|---|
| `Vfx.body_ghost` / `_ghost_node` | `vfx.gd` L795 / L803 | 拷贝所有可见网格（带骨骼的按当前姿势烘：`bake_mesh_from_current_skeleton_pose()`，headless 下不烘），套一个半透明不受光的染色材质，alpha 淡出 | 到处在用（闪步 `air_melee.gd:1526`）。**半透明**，不合「别半透」，只能当 0.3 秒内的过场残影 |
| `ZfFx.afterimages` | `scripts/inherit/zhuying_feixing/zf_fx.gd` L345 | `(src, from, to, aw, n := 4)`：from → to 之间一串 `_ghost_node` | **必须在瞬移之前调**（之后姿势就变了）；手机减半；贴镜头的跳过 |
| `BdFx.afterimage` | `scripts/inherit/baiyou_dunxing/bd_fx.gd` L487 | 实心赛璐璐剪影 + 墨线（`bd_toon.gdshader`），按噪声一块块崩掉，不渐隐 | **动漫风残影的标杆** |
| `BdFx.ghost_copy` | 同上 L442 | `(src: Node3D, aw: bool, keep_mat := true, overlay := true) -> Array`，返回 `[节点, 描边材质]`。`keep_mat = true` = 用原材质（「你还站在那儿」）；会跳过隐藏的祖先、带 meta `bd_part` / `shenshi_ghost` 的网格 | 残影节点的通用工厂 |
| `bd_decoy.gd` | `scripts/inherit/baiyou_dunxing/bd_decoy.gd`（133 行） | `extends "res://scripts/combat/combatant.gd"`。`static func make(src: Node3D, aw_on: bool, sec: float, foe := false, nm := "", center_off := Vector3(0.0, 1.0, 0.0)) -> Node3D`。带寿命（默认 3 秒）、`center()`、`is_alive()`、`mob_hit`、`pop()`、`clear(fade)`，贴镜头自动淡 | **「留 N 秒、别的技能能找到它」的最近先例** |
| `fd_clone.gd` | `scripts/inherit/feihua_dunying/fd_clone.gd` | `static func make(src, aw_on, sec, at_feet, face, center_off, is_remote := false, id := 0)`，寿命 6 秒，`net_move`、`set_face`、`scatter`、`clear`；kit 会和它换位，远端靠 FX_CLONE 包同步 | **「能和分身换位 + 联机同步」的先例** |
| `FdFx.ink_ghost` / `mesh_copy` | `scripts/inherit/feihua_dunying/fd_fx.gd` L393 / L360 | `ink_ghost(src, aw, a := 0.95, dur := 0.4)`，`fd_shade.gdshader` mode 2 墨残影（两色硬切 + 噪声 discard） | 另一种实心残影 |
| 其他 | `dragon_serpent.afterimage(col, alpha_k, dur)`、`lh_body.gd`（每 0.9 米一个回溯影）、`fd_body.gd`（每 0.25 秒 / 手机 0.5 秒一个随身墨影） | — | 参考节奏 |

`BdFx.afterimage`（原样）：

```gdscript
static func afterimage(src: Node3D, aw: bool, dur := 0.45) -> void:
	var r := ghost_copy(src, aw, false, false)
	var g: Node3D = r[0]
	if g == null:
		return
	var m0: ShaderMaterial = null
	for c in g.get_children():
		if c is MeshInstance3D:
			m0 = (c as MeshInstance3D).material_override as ShaderMaterial
			break
	var tw := g.create_tween()
	if m0 != null:
		tw.tween_method(func(x: float) -> void: set_dis(m0, x), 0.15, 1.0, dur).set_ease(Tween.EASE_IN)
	else:
		tw.tween_interval(dur)
	tw.tween_callback(g.queue_free)
```

调用：`BdFx.afterimage(player.hero, true, 0.45)`（`kit_baiyou_dunxing.gd:418`）。材质工厂 `BdFx.toon_mat(aw: bool, dark := false, w := 0.035)`（L79，配色只认 `aw` / `dark`，换色用 `toon_pal` 的写法直接设 `col_hi / col_mid / col_lo / col_acc / col_ink`），崩解进度 `BdFx.set_dis(m, v)`（L111）。

主角身上的描边 / 闪白（`scripts/voxel_hero.gd`）：`set_flash(v)` L306、`set_glow(v, color)` L320、`set_outline(k: float, color: Color)` L332（和觉醒描边共用；锁定的红描边优先）。

### 对雷神传承意味着什么（第 4 节）

- 「瞬移后在上一个位置留 2 秒残影、可与后续技能联动」= **一个有身份的节点**，不是一次性特效。画面照 `BdFx.ghost_copy(src, aw, false, false)` + 换成雷神配色的赛璐璐材质，停 2 秒后按噪声崩掉；逻辑照 `bd_decoy.make` / `fd_clone.make`（进组、带寿命、能被 kit 查到位置、能提前 `pop`）。
- 要联动（引爆 / 换位 / 从残影射雷矛）就必须**联机同步**：照 `fd_clone` 发一个画面号建远端的那一个，位置和朝向走 `HeroFx.send` 的 pos / dir。
- `bd_toon.gdshader` 已在包里并被百幽遁形预热。直接用它的着色器、自己设五个颜色，就不用新着色器。
- 拷贝必须在瞬移**之前**做（姿势、位置都是那一刻的）。
- 每次闪现都留一个 2 秒的节点：连闪时同屏数量要封顶（建议 ≤ 3，手机 ≤ 2，新的顶掉最老的）。每个残影是「主角网格数」那么多的绘制调用，带骨骼的还要烘一次网格。
- 残影上的电丝别用半透明：挂两三根 `zig_mesh` 实心雷棒，或隔 0.3~0.5 秒窜一道自己的 `arc`。

---

## 5. 地形破坏 + 插在地上

破坏的接口和半径见 1.5 / 1.6。现有量级参考：

| 场合 | 调用 | 出处 |
|---|---|---|
| 普通落地 / 浅坑 | `blast(g, 1.6, 0.45)`、`blast(g, 2.0, 0.6)` | `kit_xuantie_benleiquan.gd:820、876` |
| 带方向的一击 | `blast(pos, 1.5 if not wall else 2.0, 0.8, d)` | 同上 :1402 |
| 重击 | `blast(g, 2.6 if full_v else 2.0, 1.0 if full_v else 0.7)` | 同上 :1511 |
| 终结 | `blast(g, FIN_R, 2.0)` | 同上 :1658 |
| 冲刺犁沟 | `trench(a, b, 1.2, 0.35)`；大的 `trench(p0, p1, 3.2, 1.0)` | 同上 :1147；`kit_rongyan_bengquan.gd:723` |

「东西插在地上留一会儿」的先例：

1. **法诀 · 驻阵 / 剑冢**（`scripts/fajue/fj_field.gd`，最完整）。飞行物到头 `fj_proj._plant(at)`（`fj_proj.gd:1232`）：离地 3.2 米内贴地，否则悬在半空，建一个 `FjField` 节点。剑冢 `_plant_swords(lv)`（L99）：
   ```gdscript
   var tip := (Vector3.DOWN + Vector3(cos(la), 0.0, sin(la)) * tilt).normalized()      # 剑尖朝下、歪一个角度，别都立得笔直
   b.basis = (Basis.looking_at(tip, up) * Basis(Vector3(0, 0, 1), rng.randf() * TAU)).scaled(Vector3.ONE * s)
   # 插稳的位置：剑尖在原点前 1.4 个身长处，入地三成
   func _rest_pos(e): return foot - tip * (1.4 * s - 0.42 * s)
   # 落下来：0.1 秒里从 9 米外沿剑尖方向扎到位
   mi.position = rest - tip * 9.0 * (1.0 - u * u)
   ```
   插进去那一下 `_land_fx`（L149）：`CgFx.needles(at + UP * 0.08, Vector3.UP, 2, col, false, 1.5 * _k, 0.24, 0.05, 8)` + `Vfx.glint` + `Vfx.dust(at, 6, 2.2, 0.6)` + 轻震 + 音效。寿命 `LIFE := 3.0`，每 `TICK := 0.5` 结算一次。
2. **飞剑钉在命中点一瞬**（`fj_proj.gd:1293–1303`）：停在 `at - _dir * 0.5 * _body_k`，0.07 秒后 0.12 秒淡掉。「吃到了」的手感，可照搬到雷矛命中。
3. 玄冰锥扎进地形凿一个小浅坑（`fj_proj.gd:838`，`ICE_CHIP_R`）。
4. `destruct_fx.rim`：翻起一圈歪插的石板，留 `REST 1.3` 秒。
5. `gate_array.gd:305`（剑阵一半追人一半插地）、`air_melee.gd:2692`（剑雨灌顶插在坑里）、`zf_fx.land(g, aw, big)`（星扎进地里）——只在搜索里看到，没细读。

**没有找到「武器插在敌人身上、跟着敌人走」的先例。**

### 对雷神传承意味着什么（第 5 节）

- 蓄力雷矛「射到地上破坏地形然后插在地上」：落点 `blast(地面点, 2.0~2.6, 0.7~1.0, dir)`（觉醒 / 满蓄再大），同拍 `HeroFx.block_ring`（或带距离判断的 `block_ring_cam`）+ 沿入射方向一道 `rush_scar` 式的 1 秒地面雷痕。挖不动的图 `blast` 自己会退成翻石板；纯假破坏可以再叠 `Vfx.ground_break(pos, power, hold)`。
- 雷矛斜插：照剑冢的 `tip` 算法，但朝向用入射方向（别用随机角），入地三成。**先炸坑再摆矛**，矛的落点高度要取炸完后的地面，否则矛悬在坑上。坑深 = `r * 0.5 * clamp(power, 0.6, 1.5)`，2.6 米半径、power 1.0 就是 1.3 米深——矛长至少 2.5 米才不会整根掉进坑里。
- 插着的矛如果还能被捡 / 被引爆，同样是有身份的节点，要联机同步（同残影）。
- 插在敌人身上要自己写：每帧跟 `Proj.aim_of(目标)` 加一个命中时记下的本地偏移和朝向；目标死了 / 离场先 `is_instance_valid`；对面机器上的那一根也要跟着对面看到的目标走，所以同步的应该是「目标是谁 + 本地偏移」，不是世界坐标。这块没有先例，风险最高。
- 空中命中时 `blast` 不挖地，属正常。

---

## 6. 色散 / 镜头光斑 / 黑白

| 需求 | 现成的 | 限制 |
|---|---|---|
| 色散（彩虹边） | ① `speed_blur.gdshader`：径向模糊、空间破碎、涟漪扭曲三处都拆 RGB（`vec2 ca = d * amt * 0.08 + wsplit; ... texture(screen_tex, s + ca).r, texture(screen_tex, s).g, texture(screen_tex, s - ca).b`）。② `space_wave` / `aura_warp`：折射时 RGB 偏移 ×1.06 / 1.0 / 0.94（`aura_warp` 是 ×1.05 / 0.95）。③ **虚空摄石：白边两侧错开的青 / 品红实心细边**（几何做的色散） | ①② 只在桌面档；手机的 `impact_warp` 没有色散，波动圈在手机上是画出来的明暗线。③ 两档都有 |
| 横向镜头光斑 | **没有**。没有任何 anamorphic / lens flare 着色器 | 便宜的替身：一根很长很扁的针芒（`Vfx._sprite(pos, color, 2, size)` 或 `Vfx._streak`）沿镜头的右方向 `cam.global_basis.x` 摆，闪 0.1~0.15 秒 |
| 黑白高对比 | 只有 `manga_frame.gdshader`（全屏，读屏）。uniform：`k, invert, center, lines, tone, seed, aspect, bars, hole, sil, mask_tex, dim, dim_tint`。`dim` 是暗角压暗（大招蓄势用） | **没有局部去色的着色器**。用户规定：平时不许全屏黑白 / 闪屏；黑白漫画帧只给觉醒 / 终结 |
| 「天色一暗」 | 佛掌第二版的做法：一个 46 米的大球只画背面、黑 0.62 透明度，不是 2D 压暗（手册第八节） | 大招才用 |

### 对雷神传承意味着什么（第 6 节）

- 参考图的「黑白高对比白色闪电」**不能靠后处理做**（平时禁用、手机也贵）。要靠配色做：雷的墨边 + 白芯本来就是黑白高对比；觉醒 / 终结那一拍可以给 0.15~0.3 秒漫画帧。
- 「色散彩虹边」两档通用的做法只有几何错位（青 / 品红细边）。用在裂缝边、雷矛轮廓、残影轮廓上都行，量别大。
- 「横向镜头光斑」要么用针芒替身，要么在自己的那一个新着色器里加一个 mode。只在雷矛出手 / 命中 / 插地这几拍闪，别常亮。
- 桌面档的色散是白拿的：出手和命中时把 `Vfx.warp_k` 拍到 0.02 左右、`cam.impact` 给 0.2~0.3，画面自己会拆色。

---

## 7. 动漫风着色器配方

四个标杆的共同点：

| 着色器 | render_mode | 色阶 | 墨线 | 消失方式 |
|---|---|---|---|---|
| `assets/inherit/feipu_ningshuang/fn_water.gdshader`（**用户点头的标杆**） | `unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled` | 四档硬切：`vec3 col = shade < 0.34 ? col_lo : (shade < 0.68 ? col_mid : (shade < 0.88 ? col_light : col_hi));` + 硬的白速度线 + 锯齿浪花边 | 颜色里自带深色档 | 一块块剥落：`a *= step(age * 1.02, chunk);`；结尾 `ALBEDO = col; ALPHA = a * step(0.01, alpha); ALPHA_SCISSOR_THRESHOLD = 0.5;` |
| `assets/inherit/baiyou_dunxing/bd_toon.gdshader` | `unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled` | 假光三档：`L = normalize(vec3(-0.45, 0.85, 0.3))`，`ndl > 0.42 ? hi : (ndl > -0.12 ? mid : col_lo)` + 硬轮廓光 | **主通道里画**：`c = mix(c, col_ink, step(nv, line_w + (n - 0.5) * 0.06));`（第一版用背面外扩描边，崩解的洞里露出黑壳，改掉了） | 噪声 discard：`if (n < max(dissolve, nearcut)) discard;` + 崩解边一条亮带 |
| `shaders/blade_wave.gdshader` | `blend_mix` | 三档 `col_edge / col_body / col_dark` + 外沿暗边 | 外沿暗边 | 内沿随 `age` 撕开 |
| `shaders/dragon_half.gdshader` + `dragon_half_outline.gdshader` | 本体**受光**、`cull_back`；描边 `unshaded, cull_front` | 顶点数据定：UV.x 明暗、UV.y 发光、UV2.x 点缀色；uniform `col_hi, col_lo, col_glow, col_accent, glow_k, fade, pulse` | `next_pass` 背面外扩，沿 TANGENT 往外撑，`line_color, width, fade`，宽度 × `clamp(dist / 4.0, 1.0, 5.0)`（远了自动加粗） | 4×4 抖动 discard（`fade`），不进半透明队列 |

通则：

- 颜色 uniform 一律 `source_color`。
- 一律 `shadows_disabled, fog_disabled`；特效基本 `unshaded`。
- **不读屏、不现算多层噪声**。要噪声就查烘好的 `fx/cine/cine_noise.png`（R / B 四层分形、8 单位周期，G 单层）。
- 透明用 `discard` 或 `ALPHA_SCISSOR_THRESHOLD`（用它的：fn_water、fn_drop、fn_ice、lf_ribbon、xp_wind、tb_cloud），不进半透明队列，没有排序问题。
- 离镜头近的自己裁：`near_fade`（fn_water、bd_toon 都有，bd 的是 `Vector2(3.2, 5.8)`）。
- 渲染器分支。网页端（兼容渲染器）把 ALBEDO 当 sRGB，手写 gamma 要分：
  ```glsl
  vec3 lin(vec3 c) {
  #if CURRENT_RENDERER == RENDERER_COMPATIBILITY
  	return c;
  #else
  	return pow(max(c, vec3(0.0)), vec3(2.2));
  #endif
  }
  ```
  （`shaders/blade_flow.gdshader`；`narmaya_slash.gdshader` 在兼容档只调亮度 `pow(l2, 1.0 / 2.2)`。）读屏的着色器用 `#if CURRENT_RENDERER != RENDERER_COMPATIBILITY` 包住读屏分支，兼容档画线。
- `dragon_half` 的 `pulse` ≤ 0.9、≤ 0.3 秒内自己退掉（久了整块刷成一片）。现成封装 `zs_fx.pulse(holder, m, v, dur)`（`zs_fx.gd:100`）。

用 `dragon_half` 拼实心件的写法（`zs_fx.gd:62–147`，雷矛本体照这个来）：

```gdscript
static func mat(aw: bool, line_w := 0.014, glow_k := -1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF                       # preload("res://shaders/dragon_half.gdshader")
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE                      # preload("res://shaders/dragon_half_outline.gdshader")
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, glow_k)                 # col_hi / col_lo / col_glow / col_accent / glow_k（3.6，觉醒 4.2）+ 描边的 line_color
	return m

# DragonBody._prism（dragon_body.gd:364）：方截面锥台 a → b
static func _prism(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float,
		up_hint: Vector3, shade: Vector2, glow: Vector2, acc: float) -> void
#   wa / wb 两端宽，ha / hb 两端厚；shade = 两端明暗（UV.x），glow = 两端发光（UV.y），acc = 点缀色（UV2.x）
#   TANGENT 写「从中轴往外」，描边靠它往外撑

# 一把 1.05 米直刀（zs_fx.blade_mesh，握把在原点、刀身往 -Z）
var st := DragonBody._begin()
var hx := Vector3(1, 0, 0)
_p(st, Vector3(0, 0, -0.075), Vector3(0, 0, -0.9), 0.145, 0.12, 0.045, 0.035, hx, Vector2(0.7, 0.95), Vector2(0.04, 0.12))     # 刀身：亮、不发光
_p(st, Vector3(0.078, 0, -0.1), Vector3(0.066, 0, -0.9), 0.038, 0.03, 0.03, 0.024, hx, Vector2(0.9, 1.0), Vector2(0.8, 0.95))  # 刃口：发光
_p(st, Vector3(-0.06, 0, -0.12), Vector3(-0.05, 0, -0.86), 0.016, 0.014, 0.045, 0.035, hx, Vector2(0.05, 0.08), Vector2(0.0, 0.0))   # 刀背一道墨线
_p(st, Vector3(0, 0, -0.9), Vector3(0.035, 0, -1.08), 0.12, 0.008, 0.03, 0.008, hx, Vector2(0.95, 1.0), Vector2(0.45, 1.0))    # 刀尖
return st.commit()                                                # 网格缓存挂 Vfx.root 的 meta（_cached）
```

一份最小模板（**我按上面几份配方拼的，没在引擎里编过**；真要新写着色器时从这里起）：

```glsl
// lz_fx.gdshader：一个文件用 mode 分几种件，少编几个着色器
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform int mode = 0;
uniform vec4 col_hi : source_color = vec4(1.0);
uniform vec4 col_mid : source_color = vec4(0.75, 0.86, 1.0, 1.0);
uniform vec4 col_lo : source_color = vec4(0.2, 0.3, 0.6, 1.0);
uniform vec4 col_ink : source_color = vec4(0.02, 0.02, 0.05, 1.0);
uniform float age = 0.0;        // 0..1 剥落进度
uniform float alpha = 1.0;
uniform float seed = 0.0;
uniform vec2 near_fade = vec2(3.2, 5.8);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }

void fragment() {
	float v = abs(UV.y - 0.5) * 2.0;                       // 横向 0 中 … 1 边
	float shade = 1.0 - v;
	vec3 col = shade < 0.25 ? col_ink.rgb : (shade < 0.5 ? col_lo.rgb : (shade < 0.8 ? col_mid.rgb : col_hi.rgb));
	float a = step(v, 1.0);
	float chunk = hash(floor(UV * vec2(24.0, 4.0)));       // 一块块剥落，不渐隐
	a *= step(age * 1.02, chunk);
	float d = length(VERTEX);                              // 视空间里离镜头多远
	a *= step(mix(near_fade.x, near_fade.y, chunk), d);    // 贴镜头的裁掉
	ALBEDO = col;                                          // 颜色都是 source_color，不手写 gamma 就不用分渲染器
	ALPHA = a * step(0.01, alpha);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
```

### 对雷神传承意味着什么（第 7 节）

- 雷矛本体、插着的矛、常驻外形、裂缝的边，都能用 `dragon_half` + 描边拼，**不用新着色器**。
- 坑：`dragon_half` 是受光的。记录里熔岩崩拳踩过「深色岩块在兼容渲染器里发白」。雷神要黑白高对比，深色件别用 `dragon_half` 的 `col_lo` 去压，改用不受光的纯色材质（`xs_fx.void_mat` 的做法）或上面的 unshaded 模板。**两档渲染器都要截图。**
- 雷矛是「雷电形状的武器」：别做成一根直棍 + 贴图。用 `_prism` 拼锯齿折线形的矛身（`zig_mesh` 的思路放大、加粗、矛尖收尖），白芯发光 + 墨线勾边，读得出闪电的轮廓。长度 ≥ 2 米（8 米镜头下才读得清）。
- 新着色器网页端每个现编约 1 秒。新写的尽量并成一个文件用 `mode` 分。

---

## 8. 预热约定

1. **入口在 kit 脚本上，不在特效库上。** `warmup.gd:718–725`（「推演新招」那一批）调 `hero_fx.gd` 的 `warm(holder, at, right)`；它对 `_all_kits()`（`KITS` + `inherit_registry.kits()`）里每个 kit 脚本调 `warm(holder, at, right)` 和 `warm_nodes()`（`hero_fx.gd:316–332`）。所以要在 `kit_leishen_zeus.gd` 里写：
   ```gdscript
   static func warm_nodes() -> Array:
   	return LzFx.warm_nodes()          # 照 kit_xuantie_benleiquan.gd:1815
   ```
2. `warm_nodes()` 返回一组**没挂父节点**的 `Node3D`，每种「着色器 × 会换出不同变体的用法」一个。`hero_fx` 负责摆到镜头前（`at + right * (float(wi % 8) - 3.5) * 0.5 + Vector3.UP * (0.6 + 0.4 * float(wi / 8))`，缩到 0.25）。范例 `xb_fx.gd:710–732`：
   ```gdscript
   static func warm_nodes() -> Array:
   	var out: Array = []
   	if not HeroFx.ok():
   		return out
   	for aw: bool in [false, true]:
   		var g := MeshInstance3D.new()
   		g.mesh = gauntlet_mesh()
   		g.material_override = ghost_mat(aw, 1.0)
   		out.append(g)
   	...
   	var bm := ShaderMaterial.new()
   	bm.shader = XbBolt.SHADER                 # fj_bolt 在法诀预热里编过，这里再摆一份兜底
   	var bq := MeshInstance3D.new()
   	bq.mesh = _plane()
   	bq.material_override = bm
   	out.append(bq)
   	return out
   ```
3. **变体要分开摆**：普通网格 / MultiMesh / 带骨骼的网格是三个不同的着色器变体（`fd_fx.gd:405` 专门多摆了一个 `MultiMeshInstance3D`）。残影如果拷的是烘过的网格就是普通变体。
4. 「附近有没有点光」是两个变体。`_batch(tree, roots, lights, spawn, freeze := true, phases := 1)`（`warmup.gd:98`）：「推演新招」这一批是 `phases = 2`（无光、有光各画两帧）；手机档 `Vfx.lights` 为 false，只编无光那一种。
5. 动态光只走 `Vfx.flash_light`（手机档直接返回）。**别自己 new 点光**：兼容渲染器里一盏点光让它照到的整块地表每个像素多算一遍。
6. 所有特效着色器 `fog_disabled`；标准材质 `disable_fog = true`。换一套环境（大厅 / 大世界）雾和阳光不同会重编，带雾的更糟。
7. `warmup.gd` 里点名编译的清单（`SWEEP` L21、`CINE` L26、`AWAKE` L31、`SHENSHI` L37）是共用文件，**不要往里加**；传承一律走 `warm_nodes`。文件头写着别把 `shaders/` 整个扫一遍（网页实测 28 个花了 41 秒）。
8. 一路连着出的东西（拖尾碎块、地痕）用 MultiMesh 环形缓冲（`GroundScar`、`dragon_fire.gdshader` 的火团），别一个一个建节点。
9. 演出类着色器要预热，否则第一次正好卡在切镜头那一下（`manga_frame` 已在 `AWAKE`）。
10. 走查：`check_load.gd` 先过；`run_hidden.py … --tsb-show=yujian --tsb-only=<标签> --touch`，再加 `--rendering-method gl_compatibility` 跑一遍；「远端视角」走查数 3 秒后还剩几个节点（手册第七节）。本盘点没有运行过任何一项。

已经预热、雷神可以白用的：`vfx_sprite`、`aura_warp`、`space_wave`、`qi_bubble`、`blade_wave` / `needle_burst` / `air_tear`（经 `kit_canghong2.warm_nodes`）、`dragon_half` + 描边（化龙 / 紫电 / 虚空）、`fj_bolt`（法诀 / 奔雷拳）、`bd_toon`（百幽遁形）、`manga_frame`、`trail`、`block_outline`。

### 对雷神传承意味着什么（第 8 节）

- 只要着色器全是上面那一批，`warm_nodes` 里各摆一个「雷神配色」的就够（配色是 uniform，不产生新变体）；摆一份兜底仍然值得，因为号段靠后的传承不一定先于它被预热。
- `inherit_registry.kits()` 只认 `inherit_defs.gd` 的 `ROSTER` 里登记过、`def` 留空、文件夹名 = id 的传承。**`ROSTER` 里现在没有 `leishen_zeus`**（搜过 `inherit_defs.gd`，无 `leishen`）。不登记就没有号段、不会被预热、远端画面也转不过来。这是共用文件的改动，归框架那份地图 / 负责人定。

---

## 9. 雷神传承的特效拼装建议

配色（建议）：白芯 `Color(1, 1, 1)`、本色淡金白或电青白、墨边接近黑。觉醒态换一套（比如金）。所有库的配色都做成参数，别学 `xb_bolt` 写死。

| 件 | 用现成的 | 要新写的 |
|---|---|---|
| **雷矛本体** | `DragonBody._begin / _prism` 拼网格；`dragon_half` + `dragon_half_outline` 材质（照 `zs_fx.mat`）；`zs_fx.pulse` 式的鼓亮 | 网格生成函数：锯齿闪电形的矛，长 ≥ 2 米，白芯发光 + 墨线；深色部分用不受光材质 |
| **飞行（踢出 / 弹射 / 蓄力爆射）** | 结构照 `cg_wave.gd`：两根 `Vfx.persistent_sprite(col, 2)` + 每帧 `Vfx.place_streak`（尾长 ≤ 9 米）；每 4.5~6 米一圈 `CgFx.ring_warp(p, dir, r, col, 0.36, 0.055)`（手机间距 ×2、离镜头 ≤ 5 米跳过）；`Vfx.warp_pos / warp_k`（0.013~0.02）；判定 `Proj.targets / aim_of / body_r` | 飞行节点 `lz_spear.gd`；拖尾电弧用自己的雷带子节点，带 `branches` 往侧面甩 |
| **拖尾电弧 / 命中链电 / 残影电丝** | 着色器 `fj_bolt.gdshader`；折线和带子的代码照 `xb_bolt.gd` | **`lz_bolt.gd`**（`xb_bolt` 的配色参数化拷贝）。常驻的电丝用 `zs_fx.zig_mesh` 的做法 |
| **命中麻痹** | `xb_fx.spark_burst` 的配方（一点往外窜 n 道电）；`CgFx.needles(pos, dir, 1 或 3, ...)`；`Vfx.space_ring(pos, 1.4, col, 0.3, 0.05)`；`Combat.hitstop(0.05~0.09)`；`cam.impact(0.15~0.25)`；`cam.fov_punch(5~8)`。麻痹持续期间身上窜小弧照法诀感电（每 0.3~0.5 秒一道 `arc`） | 麻痹状态本身（判定侧，不在本盘点范围） |
| **插在敌人身上** | 矛的网格 / 材质同上；身上爬的电照 `zs_blades.gd`（每 0.35 秒一道）；`fj_proj` 的「钉住一瞬」手感 | **跟随节点**（目标 + 本地偏移，每帧跟、目标失效自清）+ 联机同步。无先例 |
| **插在地上** | `blast(地面点, r, power, dir)` + `HeroFx.block_ring` / `DragonFx.block_ring_cam` + `xb_fx.rush_scar` 式 1 秒地面雷痕 + `Vfx.dust`；摆放照剑冢的 `tip / _rest_pos`（入地三成）；落地一拍照 `fj_field._land_fx`；挖不动的图叠 `Vfx.ground_break(pos, power, 3~4)` | 插地节点（带寿命、可捡 / 可引爆时要同步）；先炸坑再按炸后的地面摆矛 |
| **闪现雷电** | `zs_fx.step_trail(a, b, aw)` 的配方：三笔粗 `_stroke` + 两道电 + 两头 `Vfx.space_ring` + 超过 4 米中段一圈 `ring_warp` + 落点窄锥 `needles`；每帧走过的一截照 `zs_fx.dash_ribbon`；镜头 `player.cam.warp_follow(old - new)` | 换成自己的雷带子和配色 |
| **2 秒残影** | 画面：`BdFx.ghost_copy(src, aw, false, false)` 的拷贝办法 + `bd_toon.gdshader` 自己设五色 + `set_dis` 式的噪声崩解。逻辑：`bd_decoy.make` / `fd_clone.make` 的节点形态（进组、寿命、可查、可提前收） | **残影节点 `lz_echo.gd`** + 联机画面号；同屏封顶；联动接口（位置 / 引爆 / 换位） |
| **蓄力（猛冲前 / 蓄力攻击凝矛）** | `QiFx.wave(pos, 3~5, col, 0.24~0.4, true, 0.035~0.05)` 往里收（手机一层）；`xb_fx.brace` 式的电弧往身上 / 矛上收；矛用 `fade` 抖动显形 + `pulse` | 凝结过程的编排（矛从几段碎电拼起来） |
| **猛冲（越肩、模糊、空间波动）** | 镜头：`cam_req()` 给 `side / dist / fov / lag / rate`，出手 `cam.kick_rush(0.5~0.8)` + `cam.fov_punch(8~10)`；画面：`xb_fx.rush_start / rush_step / rush_ring` 的配方（每 5 米一圈立着的 `ring_warp` + 换色 `tear`）；地面 `trench(a, b, 1.2, 0.35)` 或 `GroundScar`；桌面档径向模糊 + 色散自动有 | 手机档没有模糊：靠波动圈 + 速度线 + 视野顶一下 |
| **弹道裂缝（撕开 → 0.6 秒闭合）** | 快版：`Vfx._stroke` 三笔（`CgFx.scar` 的配方，hold 拉到 0.35）。正式版的材质：`xs_fx.void_mat` + `dragon_half` 三色边；合上一拍 `QiFx.wave(..., true, ...)` / `Vfx.rift`；沿线立圈 `ring_warp` / 换色 `tear` | **长条裂缝的网格 + 张合节点**（照 `xs_rift.gd` 把椭圆换成沿弹道的长条，宽度轴 0.02 → 1 → 0.02） |
| **拔矛连击 / 踢飞** | `CgFx.slash / cut / hit_fx`（新月刀光、直切线）配雷神三色（`CgFx.wave_mat(p, ink, flow)` 接受自定三色）；`Vfx.shockwave`；`Vfx.impact(pos, dir, col, tier)` | 动作本身（姿势包） |
| **子弹时间 + 拉远** | `Combat.slowmo(low, hold_sec, ramp)` / `slowmo_release`；`cam_req()` 的 `dist` | 联机下的处理要先定 |
| **常驻外形** | 挂在 `VoxelHero` 关节下，照 `zs_blades.gd`（部件 ×1.28、每 0.35 秒爬一道电、`set_aw`）/ `xs_body.gd` / `look_<id>.gd`（远端木偶）；`VoxelHero.set_outline(k, color)` | 雷神的部件网格（臂环、背后雷纹之类，深色底 + 发光尖 + 墨线） |
| **觉醒 / 终结** | `AwakenCine`（框架自带）；`manga(center, 0.18)`；`QiFx.swell`（手机安全）；`Vfx.space_crack`（桌面档）；`xb_fx.fin_land` 的配方；`cam.impact(0.45)` + `Combat.hitstop(0.13)`；天色一暗用大背面球 | 终结技自己的演出 |
| **色散边 / 镜头光斑** | 色散：青 / 品红错位细边（虚空摄石）；桌面档后处理自带。光斑：沿 `cam.global_basis.x` 摆的长针芒 | 想要真的横向光斑，在自己那一个着色器里加一个 mode |

**必须新写的（汇总）**：

1. `lz_bolt.gd`：配色参数化的雷带子节点（抄 `xb_bolt.gd`，着色器不变）。
2. 雷矛网格 + 飞行节点 + 插身上的跟随节点 + 插地节点（后两个要联机同步）。
3. 2 秒残影节点 + 联动接口 + 联机同步 + 同屏封顶。
4. 沿弹道的长条裂缝（网格 + 张合）。
5. 常驻外形部件。
6. （可选）一个 `lz_fx.gdshader`，用 `mode` 装横向光斑等现有着色器做不了的件。能不写就不写。

**新着色器数量的目标：0 或 1。**

---

## 10. 没查清的

- `scripts/awaken_cine.gd` 只读了前 250 行；`scripts/fajue/fj_fx.gd` 只读了提纲和前 140 行（`trail` / `trail_col` 返回 `Trail3D`，`MeshLib.trail_material(col_a, col_b, style: int, intensity := 1.15)` 在 `mesh_lib.gd:37`，`trail.gdshader` 文件头写 style 2 = 雷弧——没读实现）。
- `fz_fx.facing_of(n: Node3D)`（`fz_fx.gd:326`，手册说朝向要用它、别用 `-hero.global_basis.z`）、`fz_fx.later(sec, fn)`（L511）只有签名。
- `gate_array.gd`、`air_melee.gd:2692`、`zf_fx.land` 的插地做法只在搜索结果里看到。
- 载入「特效」那一批具体放了 `vfx.gd` 的哪些函数没逐个核对（它们共用 `vfx_sprite`，按理都编过）。
- 虚空摄石（`xs_rift` / `xs_fx`）的画面用户有没有认可，没有记录。
- 镜头的过肩机位（`camera_rig.gd` L54 `_shoulder`）没细读，归 3C 那份地图。
- 本盘点没有运行引擎，所有「手机档表现」都是读代码得出的，没有截图验证。
