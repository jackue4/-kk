# 地图：加一个「神阶以上」的新品阶 + 名录第 49 枚，要动哪些地方

只读梳理，2026-12-07。没改任何项目文件、没跑 Godot。行号是当天工作区（raid-block-world，含未提交改动）的行号。
计划里的新品阶暂名「帝阶」（下标 5，章字「帝」，白金 + 棱彩），第 49 枚 = `leishen_zeus`「雷神宙斯」。

标记：【崩】= 数组越界 / 脚本错（当前函数中断，后面的界面不建或不刷）；【错】= 不崩但显示 / 逻辑不对；【静】= 不报错但含义悄悄变了（最危险）；【无】= 没影响。

---

## 0. 结论先说

1. **推荐方案 A：真加第 6 档 `tier = 5`**。失败方式是「响的」（越界点全都能 grep 出来、一跑就报），方案 B（tier 仍 4 + apex 标记）的失败方式是「静的」（漏一处过滤 = 普通启灵 / 天→神融合抽出宙斯）。
2. A 的关键做法：`TIERS / SYNTH_COST / DUP_SHARDS / SHARD_V2_RATE` 扩到 6 项、`FUSE_COST` 加第 5 项（神 → 帝的份数）；**`ODDS` 和 `SHARD_TIER` 保持 5 列不动** —— 这样启灵 `_roll_tier()` 和局内 `roll_shard_tier()` 永远掷不出 5，天 → 神融合池 `_ids_of_tier(4)` 也天然不含帝阶，`raid_*` 一行不用动。
3. **必须改的两处「静」坑**：`inherit_store.gd` L812 `rate_up_id()` 和 L864 `draw()` 把 `Defs.TIERS.size() - 1` 当成「神阶」。TIERS 变 6 后，化龙的 35% 定向悄悄失效，而且本命装着宙斯时 `rate_up_id()` 会返回宙斯（界面显示定向、实际不生效）。
4. **和品阶无关、但第 49 枚一定踩的坑**：`draw_reel.gd` L144 `hi_ids()`（名录里 `tier >= 3` 的 id）决定卷轴图集格数，现有 `assets/inherit/reel_icons.png` 是 512×384（4 列 × 3 行，正好 12 枚）。加第 13 枚 → 行数算成 4、贴图还是 3 行 → **所有天 / 神阶卷轴灵丹的 UV 全错**。A、B 两个方案都中。
5. 名录条目**只能追加在末尾（下标 48）**、行格式不能多字段：联机画面号段、联机状态位里的名录编号、已有传承的前缀（如 `zf47_`）全按下标定死；脚手架用正则逐行认名录。
6. 「斯」「帝」两个字在随包的 5 个裁剪字体里**都没有**（网页 / 手机会缺字），加完名录必须跑补字。

---

## 1. 现状速查

### 1.1 `scripts/inherit/inherit_defs.gd`（538 行）的常量

| 行 | 常量 | 现在 | 说明 |
|---|---|---|---|
| L13-19 | `TIERS` | 5 项 `{"name","short","col","col2","fx"}`（凡 / 灵 / 玄 / 天 / 神） | `"fx"` 字段（base / shimmer / foil / holo / poly）**全工程没有代码读**，着色器按 tier 浮点阈值分支 |
| L25-74 | `ROSTER` | 48 行，末尾 `zhuying_feixing`（下标 47） | 头注释 L6、L24 写着「48 枚：凡 12 / 灵 13 / 玄 11 / 天 8 / 神 4」 |
| L84 | `ODDS` | `[55.0, 31.2, 11.0, 2.45, 0.35]` | 启灵基础概率 |
| L85-91 | `PITY_HI 30` / `PITY_TOP 200` / `TEN_MIN_TIER 2` / `FIRST_MIN_TIER 3` | | 保底，值都是品阶下标 |
| L103 | `RATE_UP` | `0.35` | 神阶定向 |
| L115 | `SYNTH_COST` | `[20, 25, 30, 40, 50]` | 花本阶碎片合成 |
| L116 | `DUP_SHARDS` | `[2, 2, 3, 4, 5]` | 分解一份得本阶碎片 |
| L117 | `FUSE_COST` | `[5, 6, 8, 20]` | t 阶 N 份 → 随机一份 t+1 阶；注释「神阶不能再融合」 |
| L123 | `SHARD_V2_RATE` | 5 项 | 老档碎片折算 |
| L182-188 | `SHARD_TIER` | 5 地区 × 5 品阶权重 | 局内掉碎片 |
| L380-381 | `FX_BASE 1000` / `FX_SPAN 30` | | 联机画面号段 |

名录一行的固定格式（脚手架的正则就认这个，见 6.3）：

```gdscript
{"id": "zhuying_feixing", "name": "逐影飞星", "sub": "", "tier": 0, "type": "arms", "icon": "res://assets/inherit/icons/zhuying_feixing.png", "def": ""},   # 09-07
```

### 1.2 关键函数签名（原样）

```gdscript
# inherit_defs.gd
static func index_of(id: String) -> int                 # L200
static func by_tier(t: int) -> Array                    # L225  越界返回 []
static func ids_by_tier(t: int) -> Array                # L233  越界返回 []
static func tier_of(id: String) -> int                  # L253
static func tier_name(t: int) -> String                 # L268  越界返回 ""
static func tier_col(t: int) -> Color                   # L272  夹到 TIERS.size() - 1
static func shard_name(t := -1) -> String               # L284
static func fuse_n(t: int) -> int                       # L291  return int(FUSE_COST[t]) if t >= 0 and t < FUSE_COST.size() else 0
static func tex_hd(id: String) -> Texture2D             # L304  res://assets/inherit/icons_hd/<id>.png 有就用
static func shard_tex_tier(t: int) -> Array             # L341  "res://assets/inherit/mats/shard_%d.png" % clampi(t, 0, TIERS.size() - 1)，没有退回白晶片 + 染色
static func get_def(id: String) -> Dictionary           # L356  名录 def 为空时按 conv_path(id, "def") 找
static func conv_path(id: String, kind: String) -> String   # L375  res://scripts/inherit/<id>/<kind>_<id>.gd
static func fx_range(id: String) -> Array               # L382  [FX_BASE + FX_SPAN * i, … + 29]
static func playable(id: String) -> bool                # L390
static func roll_drop(src: String, rng: RandomNumberGenerator, ri := 0) -> Dictionary   # L456  内部 var arr := [0, 0, 0, 0, 0]
static func roll_shard_tier(ri: int, rng: RandomNumberGenerator) -> int                 # L477  按 SHARD_TIER[ri] 的列数掷
static func shard_item(t: int, n: int) -> Dictionary    # L505  夹到 TIERS.size() - 1

# inherit_store.gd
static func shards(t := -1) -> int                      # L292  注意：t 越界时返回五阶合计
static func rate_up_id() -> String                      # L810
static func draw(...)                                   # L861 pool := _ids_of_tier(t)
static func synth(id)                                   # L887
static func fuse(ids)                                   # L906
static func decompose(id, n, force)                     # L944
static func add_shards(t, n)                            # L1023  t >= Defs.TIERS.size() 忽略
static func settle(ok, exp_id, exp_v, mats, shard_n)    # L1041
static func grant(id, lv_to := 1, aw_to := 0, equip_it := true, cnt_to := -1) -> bool   # L1074
static func apply_cmdline(args)                         # L1102
```

调试开关（`main.gd` L130-131 调 `apply_cmdline(args)`，全是通用的，名录里有这枚就能用）：

```
--inherit-max
--inherit-grant=<id>[:lv[:aw[:cnt]]]      例：--inherit-grant=leishen_zeus:30:4:99
--inherit-mats=<n>                        shard_tiers 全部元素设成 n
--inherit-draws=<n>
```

---

## 2. 受影响清单（逐处）

### 2.1 `scripts/inherit/inherit_defs.gd`

| 位置 | 现在 | 加第 6 档 / 第 49 枚后 | 最小改法 |
|---|---|---|---|
| L13-19 `TIERS` | 5 项 | 不加 = 所有 `tier_col / tier_name` 把帝阶当神阶 / 空串 | 加第 6 项，字段照抄（`name` 帝阶、`short` 帝、`col` / `col2` 白金 + 棱彩、`fx` 随便填，没人读） |
| L25-74 `ROSTER` | 48 行 | — | **末尾追加**一行，格式逐字照 1.1 的样子，`"def": ""`（走约定路径 `scripts/inherit/leishen_zeus/def_leishen_zeus.gd`）。不能插中间、不能多字段 |
| L6、L24 注释 | 「48 枚」 | 过时 | 顺手改 |
| L84 `ODDS` | 5 项 | **不要动**。保持 5 项 = 启灵永远出不了帝阶 | 不改；旁边加一行注释说明「故意只有 5 项」 |
| L115 `SYNTH_COST` | 5 项 | 【崩】任何 `SYNTH_COST[5]`（见 2.2 ~ 2.9 的十来处） | 加第 6 项（数值待定，见 8） |
| L116 `DUP_SHARDS` | 5 项 | 【崩】`decompose()`、`dissolve_fx`、`page_forge` 的 `DUP_SHARDS[5]` | 加第 6 项 |
| L117 `FUSE_COST` | 4 项 | `fuse_n(4) == 0` → 神阶不能融合 | 加第 5 项 = 神 → 帝的份数。加了以后 `fuse()` 自动成立（见 2.2） |
| L123 `SHARD_V2_RATE` | 5 项 | `_normalize()` L142 只在坏档（碎片数组 ≥ 6 项）才越界 | 加第 6 项 `1.0` 保险 |
| L182-188 `SHARD_TIER` | 5 列 | **不要动**。加了第 6 列 `roll_drop()` L456 的 5 元素 `arr` 会越界 | 不改 |
| L273 / L342 / L506 | 都夹到 `TIERS.size() - 1` | 【无】自动跟着变 | 不改 |
| 新增 | — | — | `const DRAW_TOP := 4`（「启灵能出的最高品阶」），给 store 那两处用；可选 `const APEX_TIER := 5` |

第 49 枚的派生值：名录下标 **48** → 联机画面号段 `fx_range("leishen_zeus")` = **2440 ~ 2469**；脚手架前缀 **`lz48_`**；kit 节点名 **`LeishenZeusKit`**；联机状态位里的编号 = 49。

### 2.2 `scripts/inherit/inherit_store.gd`（1133 行）

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L129-146 `_normalize(h)` | `var nt := Defs.TIERS.size()` 重建 `shard_tiers`，不足补 0 | 【无】老档自动变 6 项。**老版本客户端读新档会截回 5 项**（帝阶碎片丢） | 不改；注意别让新旧包混用同一份存档 |
| L251 `_ids_of_tier(t)` | 按 `TIERS.size()` 建缓存 | 【无】 | 不改 |
| L292 `shards(t := -1)` | t 越界返回合计 | 扩了数组就没事；**若走 A2（不设帝阶碎片）这里是坑**：`shards(5)` 返回五阶合计 | A 不改 |
| L694-735 `_dist(...)` | 按 `Defs.ODDS.size()` 建 p，写死 `p[4]`、`for t in 4`（L709）、`mn = 4 / 3` | 【无】ODDS 保持 5 项就原样成立 | 不改 |
| L737 `_roll_tier(p)` | 只会掷出 p 里有的下标 | 【无】永远 ≤ 4 | 不改 |
| L756-790 `effective_odds()` | `acc_n` 5 项、`for t in 5`（L774、L781） | 【无】公示的就是 5 阶 | 不改 |
| **L812 `rate_up_id()`** | `if eq != "" and Defs.tier_of(eq) == Defs.TIERS.size() - 1:` | **【静】** 本命化龙 → 返回 ""（定向没了）；本命宙斯 → 返回宙斯（界面显示定向、实际不生效） | 改成 `== Defs.DRAW_TOP` |
| **L864 `draw()`** | `if t == Defs.TIERS.size() - 1:` | **【静】** t 最大 4，永远不进定向分支 | 改成 `== Defs.DRAW_TOP` |
| L870-871 `draw()` | `t >= 4` / `t >= 3` | 【无】 | 不改 |
| L894 `synth(id)` | `var c := int(Defs.SYNTH_COST[t])`、`shard_tiers[t]` | 【崩】不扩数组时合成帝阶越界 | 扩数组即可 |
| L925 `fuse(ids)` | `if t >= Defs.TIERS.size() - 1: return _fd("神阶传承已臻极境，不能再融合")` | 【错】TIERS 变 6 后拦的是帝阶，文案还写「神阶」 | 文案改「帝阶」 |
| L927 / L935 `fuse(ids)` | `ids.size() != Defs.fuse_n(t)`；`pool := _ids_of_tier(t + 1)` | FUSE_COST 加第 5 项后「神 → 帝」**自动成立**，池里只有 `leishen_zeus` 一枚 | 不改 |
| L962 `decompose()` | `var got := int(Defs.DUP_SHARDS[t]) * k` | 【崩】不扩数组时分解帝阶越界 | 扩数组即可 |
| L1023 `add_shards(t, n)` | `t >= Defs.TIERS.size()` 忽略 | 【无】 | 不改 |
| L1041 `settle(...)` | 写死 5 元素数组 | 【无】局内不掉帝阶碎片 | 不改 |
| L1074 `grant(...)` / L1102 `apply_cmdline(args)` | 通用 | 【无】`--inherit-grant=leishen_zeus:30:4:99` 现成可用 | 不改 |

### 2.3 界面壳 `scripts/inherit/inherit_ui.gd`（1376 行）

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L34-44 `PAGES` | codex → `page_codex3d.gd`（`--codex2d` 才用老 `page_codex.gd`）、draw → `page_draw3d.gd`（`--draw2d` 才用老 `page_draw.gd`） | 老页只在调试开关下出现，但也不能让它崩 | — |
| L439-462 顶栏碎片牌 | `for t in Defs.TIERS.size()` 建 `_mat_labs["s%d" % t]` | 【错】自动多出第 6 格（桌面约 78px / 触屏约 68px 一格），手机档可能挤 / 压到别的；**没实测** | 建议：帝阶那格在数量为 0 时隐藏；用 `raid_hud_test.gd` / `ui_boxes` 查重叠 |
| L447 点击 toast | `int(Defs.SYNTH_COST[t])` | 【崩】不扩数组点第 6 格越界 | 扩数组即可；`Defs.SHARD_SRC` 的来源文案对帝阶不对（见 2.6 的来源提示） |
| L918 `refresh_top` / L947 `counter_pos(key)` / L957 `counter_label(key)` / L962 `show_count(key, v, bump)` | 按 `"s%d"` 键 | 【无】 | 不改 |
| L1198 `static func ordered(f)` | 品阶高的在前 | 【无】帝阶自动排最前 | 不改 |

### 2.4 卡面

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| `inherit_card.gd` L223 / L449 / L544 | `Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]`；`set_shader_parameter("tier", float(tier))`；`_soul = tier >= 4` | 【无】不崩；章字自动写「帝」、外圈辉光用帝阶色 | 不改 |
| `shaders/inherit_card.gdshader` | 全是阈值：L227、L240、L309、L316、L343 `tier > 3.5`；L427-463 `if tier < 0.5 … else if < 1.5 … < 2.5 … < 3.5 … else {神}` | 【错】tier = 5 落进神阶分支：金属边 / 底色 / 画窗日晕 / 流光全是写死的金色，只有辉光和章字是帝阶色 —— 白金章配金卡 | 要「白金 + 棱彩」就在这几处加 `tier > 4.5` 分支。纯外观，可以放到第二步 |
| `card3d.gd` L55-66 `LOOK` | 5 套配色；L340 `tier = clampi(…, 0, LOOK.size() - 1)` | 【错】tier 被夹成 4 → L348 `tier_s` 写「神」、L366 取神阶色 | `LOOK` 加第 6 套（一加，L348 / L366 自动对） |
| `shaders/card3d_inc.gdshaderinc` L96-107 | `flow_tier < 1.5 / < 2.5 / < 3.5 / else` | 【错】帝阶流光 = 神阶 | 可选加一档 |
| `card3d.gd` L388-390 | 读 `Defs.tex_hd(id)` 和 `res://assets/inherit/relief/<id>.png` | 没有浮雕图就没有立体感 | 资源，见 7 |

### 2.5 图鉴（3D 古卷）—— 界面活儿最集中的地方

`scripts/inherit/codex_page_art.gd`（429 行）：

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L18 `TAB_CELL := Vector2(240, 150)` | 书签图集一格 | — | — |
| L24 `TIER_INK` / L26 `TIER_TONE` / L27 `TIER_FLECK` / L28 `TIER_TITLE`（凡品…神品）/ L30 `TIER_MOTTO` / L32 `TAB_COL` | 全 5 项 | 见下 | 六张表各加一项（帝品 + 题词 + 配色） |
| L67、L207 | `clampi(tier, 0, 4)` | 【错】帝阶那卷页眉写「神品传承」、章里写「神」 | 改成 `TIER_INK.size() - 1`（表加了项才对） |
| **L352、L357 `_draw_toc()`** | `TIER_INK[t]`、`TIER_TITLE[t]` 没夹 | **【崩】** t = 5 越界，目录页画一半 | 表加项即可 |
| L400 `_draw_tabs()` | `for t in 5`、`TAB_COL[t]`、`Defs.TIERS[t]["short"]`（84 号毛笔字） | 【错】只画 5 条书签 | 改成 `Defs.TIERS.size()` |

`scripts/inherit/codex_book.gd`（1834 行）：

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L270-313 `_build_faces()` | `for t in Defs.TIERS.size()` 每阶一卷 | 自动多出第 6 卷（只有 1 张卡） | — |
| L280 | `var big := t == 4`（神阶每页 2 张大卡） | 【错】帝阶按小卡排 | 改 `t >= 4` |
| L289 目录行 | `Rect2(96.0, 196.0 + 124.0 * float(t), 528.0, 108.0)` | 【错】第 6 行 y = 816 ~ 924，压到 846 附近的祥云和页码 | 行距收到约 104（要实拍） |
| L435-437 书签视口 | `Art.TAB_CELL.y * 5.0` | 【错】装不下第 6 格 | 改 `* float(Defs.TIERS.size())` |
| L442 `_tab_rows()` | 按 `Defs.TIERS.size()` | 行数已经是 6 | — |
| **L534-543 `_build_extras()`** | `for t in 5:`；`cell = Vector4(0.0, float(t) / 5.0, 1.0, 0.2)`；`"z": -1.42 + 0.71 * float(t)`；PlaneMesh 0.96 × 0.6 | 【错】第 6 卷没有书签（只能一页页翻到） | 循环改 `Defs.TIERS.size()`；`cell` 改 `t / n` 和 `1 / n`；z 间距 0.71 → 约 0.57（书高 `H := 4.0`，5 条时占 -1.42 ~ 1.42），0.6 高的面片会互相压一点，可能要把面片高收到约 0.5 |
| L1189 `_tick_tabs` / L1387 `tab_rect(t)` | 按 `_tabs.size()` | 【无】跟着条数走 | 不改 |
| L59 `FACE_HOLO`、L62-69 `BACK_PAL` / `BACK_FOIL` | 5 项，用处全 `clampi(…, 0, 4)`（L742、L748、L883、L1475、L1665、L1761） | 【错】帝阶卡背按神阶画，不崩 | 可选各加一项并把 4 改成 `size() - 1` |

`scripts/inherit/page_codex3d.gd`（1008 行）：

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L112 | `for t in 5:` 书签点击区 | 【错】第 6 条书签点不了 | 改 `Defs.TIERS.size()` |
| L682、L770、L854、L883 | `Art.TIER_INK[clampi(t, 0, 4)]` | 【错】批注用神阶墨色 | 改 `size() - 1` |
| **L711-712、L788、L798** | `Defs.SYNTH_COST[t]` 没夹 | 【崩】看一张没拥有的帝阶卡就越界（不扩数组时） | 扩数组即可 |
| L788 / L798 文案、「去启灵」按钮 | 「启灵抽取，或花X阶碎片 ×N 合成」 | 【错】帝阶不进启灵池，文案和按钮都指错路 | 帝阶（`t > Defs.DRAW_TOP`）换来源提示：「神阶融合 / 帝阶碎片合成」，「去启灵」改成「去炼化」或隐藏 |

`scripts/inherit/page_codex.gd`（老 2D，`--codex2d`）：L657、L660、L728 `Defs.SYNTH_COST[t2]` 没夹 → 扩数组即可；L378 `"%d / %d" % [collect_count(), ROSTER.size()]` 通用。

### 2.6 养成 / 炼化

`scripts/inherit/page_grow.gd`：

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L404-405 | `Defs.SYNTH_COST[clampi(t, 0, 4)]`、`Store.shards(clampi(t, 0, 4))` | 【错】界面显示神阶价 + 神阶碎片数，`Store.synth()` 实际扣的是 t = 5 的 —— 显示和结算对不上 | 改 `Defs.TIERS.size() - 1` |
| L432 | `Defs.SYNTH_COST[t0]` 没夹 | 【崩】（不扩数组时） | 扩数组即可 |

`scripts/inherit/page_forge.gd`（1631 行）：

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| L104 / L108 / L116 | 默认品阶 4；fuse 默认 `range(TIERS.size() - 2, -1, -1)`；`range(Defs.TIERS.size() - 1, -1, -1)` | 自动把帝阶算进去；默认停在哪一阶要看一眼 | 走查确认 |
| L143 品阶片 | `for t in Defs.TIERS.size()`（竖排，一片 74 + 12 / 手机 88 + 12） | 6 片约 516 ~ 600 高，放得下 | 走查确认 |
| L233 | `for i in Defs.FUSE_COST.max()` 建槽 | 神 → 帝份数 ≤ 20 就不变 | — |
| L387、L765、L811、L867-869 | `clampi(_tier, 0, 4)`（颜色 / 章字 / 合成价 / 碎片数 / 图标） | 【错】帝阶全按神阶显示 | 改 `Defs.TIERS.size() - 1` |
| L774 | `var nt := clampi(_tier + 1, 0, 4)` | 【错】神 → 帝时目标色和中间那个「→神」字不对 | 同上 |
| L500-502 `pick_tier` / L682 `dis` | `t >= Defs.TIERS.size() - 1` 时 warn「神阶已臻极境，不能再融合」 | 【错】文案 | 改「帝阶」 |
| **L703 `_draw_chip`** | `var cost := int(Defs.SYNTH_COST[t])` 没夹 | **【崩】每帧重画都越界**（不扩数组时） | 扩数组即可 |
| L790 连线 | `step := 2 if nn <= 6 else (3 if nn <= 8 else 7)` | 神 → 帝份数别小于 3，否则连线图形退化 | 定数值时注意 |
| L821 / L823 / L840 `_slot_n()` | `_tier < Defs.TIERS.size() - 1`、`Defs.fuse_n(clampi(_tier, 0, Defs.TIERS.size() - 1))` | 【无】 | 不改 |
| L896、L1436-1437、L1470、L1583 | `Defs.DUP_SHARDS[t]` / `Defs.SYNTH_COST[t]` 没夹 | 【崩】（不扩数组时）分解帝阶 | 扩数组即可 |
| L1113 | `[0.0, 0.05, 0.18, 0.4, 0.6][clampi(t, 0, 4)]` | 【无】 | 可选加一档 |
| L1306 `do_fuse()` | 结果 `r["tier"]` = t + 1 走 `reveal_fx` | 神 → 帝的揭晓按 2.7 的表现 | — |
| L1430 `do_decomp()` | `"s%d" % t` 找顶栏计数牌 | 顶栏有第 6 格才飞得到 | 若隐藏第 6 格要给个落点 |

### 2.7 演出

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| `dissolve_fx.gd` L50 `TIER_SPEED`、L82-88 `PAL` | 5 项；L276 `tier = clampi(…, 0, PAL.size() - 1)` | 【错】帝阶按神阶调色，L277 `Defs.DUP_SHARDS[tier]` 用的是神阶数量、飞的是神阶碎片图 | 两张表各加一项 |
| `dissolve_fx.gd` L390、L396 `_setup_wave` | `Defs.DUP_SHARDS[t]`（t 没夹） | 【崩】（不扩数组时） | 扩数组即可 |
| `reveal_fx.gd` L31 `FLIP_DUR`、L249、L502、L533 | 全 `clampi(tier, 0, 4)`；`rays()` 里 `tier >= 4` 写死金色；`tier_burst()` L536 `match tier: 0 / 1 / 2 / 3 / _` | 【错】不崩；帝阶揭晓 = 神阶金色演出 | 想区分就加一档（第二步） |

### 2.8 启灵（帝阶不进池，基本不受影响，只有一个坑）

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| `page_draw.gd` L43 / `draw_stage.gd` L75 `VIS_ODDS` | 5 项 | 【无】 | 不改 |
| `page_draw.gd` L787 / `page_draw3d.gd` L569 概率公示 | `for t in range(4, -1, -1)` | 【无】帝阶自然不显示 | 不改 |
| `page_draw.gd` L812 / `page_draw3d.gd` L594 | `Defs.ids_by_tier(4).size()` | 【无】A 方案下神阶还是 4 枚（B 方案会变成 5，公示错） | 不改 |
| `draw_stage.gd` `HALO_REST` / `PILLAR_REST` / `BACK_PAL` / `BACK_FOIL` / `FACE_HOLO` / `SKY`；L1046、L1499、L1504、L1509、L1612 | 5 项，全夹或只吃抽卡结果 0 ~ 4 | 【无】 | 不改 |
| `page_draw3d.gd` L50 `GOD`、L51 `FLIP`、L824 `for t in 5`、L1331 | 同上 | 【无】 | 不改 |
| **`draw_reel.gd` L144 `static func hi_ids()`** | 名录里 `tier >= 3` 的 id；L91-92 `atlas_grid = (ATLAS_COLS 4, ceil(n / 4))` | **【错】** 12 → 13 枚，行数 3 → 4，而 `assets/inherit/reel_icons.png` 还是 512 × 384 → 所有天 / 神阶卷轴灵丹 UV 全错 | 二选一：(a) `hi_ids()` 限定 `tier` 在 3 ~ `DRAW_TOP`（推荐，一行，帝阶反正不上卷轴）；(b) 重跑 `_tasks/inherit/make_reel_atlas.gd` 出 512 × 512 并改 `check_assets.gd` 的 `[512, 384]` |
| **`draw_bank.gd` L105-108** | 自己另数了一遍 `n_hi`（和 `hi_ids()` 重复的逻辑） | 同上，**两处要一起改** | 同上；最好改成直接调 `Reel.hi_ids().size()` |
| `shaders/inherit_reel.gdshader` L103、L110 | `tier = mod(kq, 5.0)`；`slot = mod(code, 16) - 1`（最多 15 格） | 【无】卷轴只出 0 ~ 4 | 不改 |
| `draw_reel.gd` L357 / `draw_bank.gd` L465 | `clampi(…, 0, 4)` | 【无】 | 不改 |

### 2.9 局内 / 联机

| 位置 | 现在 | 后果 | 最小改法 |
|---|---|---|---|
| `raid_manager.gd` L209 | `inh_shards: Array = [0, 0, 0, 0, 0]` | 【无】`SHARD_TIER` 保持 5 列就永远用不到第 6 格 | 不改 |
| `raid_manager.gd` `_inh_roll` L2452、`_inh_book` L2475-2476、L2632 `InhStore.settle(...)` | `clampi(tier, 0, 4)`、`size() < 5` | 【无】 | 不改 |
| `raid_pickup.gd` L360-370、`raid_hud.gd` L739 / L903 | 夹到 `TIERS.size() - 1` / `mini(size, TIERS.size())` | 【无】 | 不改 |
| `fruit_layer.gd` L85 `btn_mode()` / L95 `lv_block()` | `Unl.tier_open(Defs.tier_of(id))` | 帝阶跟神阶同一个开放等级（见下一行） | — |
| `unlocks.gd` L72 `TIER_ID := ["inherit", "tier1", "tier2", "tier3", "tier4"]`、L215 `tier_open(t)`（夹） | 5 项 | 【无】帝阶 = 神阶门槛（Lv13） | 可选加 `"tier5"` + 一条解锁表项 |
| **`fruit_layer.gd` L231 `net_bits()`** | `if idx >= 0 and idx < 63: f |= ((idx + 1) & 63) << 8` | 【无】编号 49 ≤ 63，**6 位够用**（最多到名录下标 62） | 不改 |
| `remote_player.gd` L40 `INH_IDX := 63 << 8`、L41 `INH_AW := 1 << 14`、L43-44（15 / 16 化龙专用）、L46 `FORM_BIT := 1 << 17`、L51 `STEALTH_BIT := 1 << 18` | | 通用的持续状态位只有 17（形态）、18（隐身）两个 | 雷神要更多持续状态得加新位（≥ 19）并改这里 |
| `remote_player.gd` L198 `_dbody(code)` | `idx = code - 1`，`idx < ROSTER.size()` 才认，否则退回 `dragon_body.gd` | 【错】**老版本客户端**收到 49 会给宙斯挂化龙半龙外形 | 联机要换包（局域网试玩包、线上都要） |
| `hero_fx.gd` L11-17 `KITS`（10 ~ 189 手写号段）、L20 `_all_kits()` 追加 `inherit_registry.kits()` | | 【无】自动登记 2440 ~ 2469 | 不改 |
| `net.gd` L940 `send_hero_fx(kind, pos, dir, roll)`、L946 `@rpc("any_peer", "call_remote", "unreliable") _hero_fx` | 距离 > 200 米丢弃 | 不可靠通道，kind 是普通 int | 加新 @rpc 才要升 `net.gd` 的 `DISC_TAG` / `arena_net.gd` 的 `A_TAG` |
| `inherit_registry.gd` `ids()` / `kits()` / `packs()` / `walks()` / `walk_tags()` | 扫 ROSTER 里 def 为空且有 `scripts/inherit/<id>/def_<id>.gd` 的 | 【无】建了文件夹就自动登记 | 不改 |
| `brawl/brawl_level.gd` L216-231 | 遍历 ROSTER 预载 | 多预载一枚；注意记忆里「HeroFx.warm 读脚本一帧 9 秒」那个坑 | 跑一次 `--brawl-test` 看载入 |
| `brawl/brawl_director.gd` L176 | 只用录好的片段 | 【无】AI 不会用宙斯 | 不改 |
| `meta_prep.gd`、`tsb_show.gd`、`raid_result_fx.gd` 等 | 只走 `Defs` 通用函数 | 【无】 | 不改 |

---

## 3. 方案对比

### 方案 A：真加 `tier = 5`（推荐）

- **改动量**：必须改的代码文件约 9 个（`inherit_defs` / `inherit_store` / `codex_page_art` / `codex_book` / `page_codex3d` / `page_forge` / `page_grow` / `dissolve_fx` / `draw_reel` + `draw_bank`），可选外观 4 个（`inherit_card.gdshader` / `card3d` + inc / `reveal_fx` / `unlocks`），工具 5 个（`sim.gd` / `ui_test.gd` / `check_assets.gd` / `roster.json` / `new_inherit.py`），外加字体和资源。
- **风险**：
  - 越界点多，但都是「响的」——扩完 `SYNTH_COST / DUP_SHARDS` 就消掉大半，剩下的是 5 元素配色表（会报行号）。
  - 两处「静」坑（store L812 / L864）必须改，改法就是一个常量。
  - 界面要实拍：古卷第 6 条书签的间距、目录第 6 行、顶栏第 6 格碎片在手机档的宽度。
  - 存档：`shard_tiers` 从 5 项变 6 项，新包读老档自动补，老包读新档会截掉。
- **好处**：`tier_of() == 5` 和界面「帝阶」一致；以后再加帝阶传承不用再动框架；启灵 / 局内因为 `ODDS / SHARD_TIER` 没第 6 列而天然隔离。

### 方案 A2：真第 6 档，但不设帝阶碎片这种货币

- 碎片数组保持 5 项 → 顶栏、存档、sim 里一批 `shard_arr() == [..5 个]` 的断言都不用动。
- 代价：`Store.synth()` / `decompose()` 和 4 个页面（图鉴 / 养成 / 炼化 / 分解演出）都要加「帝阶不能合成、不能分解」的特判；`Store.shards(5)` 越界返回合计是坑；`SYNTH_COST / DUP_SHARDS` 不扩的话 2.x 里所有【崩】点都要逐个加守卫。
- 值得考虑的理由：帝阶碎片**除了分解帝阶本身之外没有产出口**（局内不掉、启灵不出），「帝阶碎片合成」这条来源实际上是个循环。要不要这种货币是设计决定，留给负责人（见 8）。
- 折中做法：数组照 A 扩到 6（保住通用代码路径），只在界面上把数量为 0 的第 6 格碎片藏起来。**推荐这个折中**。

### 方案 B：tier 仍是 4，加 `apex` / `tier_name` 字段只在显示层体现（不推荐）

- 省下的：古卷书签 / 目录、顶栏、存档、经济数组都不用动。
- 要补的：
  - `_ids_of_tier(4)` 会把宙斯带进**启灵神阶池**（L861）、**天 → 神融合池**（L935）、`rate_up_id()` 定向、概率公示「神阶 · N 枚」（`page_draw.gd` L812 / `page_draw3d.gd` L594），每一处都要过滤。**漏一处 = 普通抽卡抽出帝阶，而且不报错。**
  - 显示层约 10 处要改成按 id 取品阶名 / 颜色 / 章字（`inherit_card`、`card3d`、图鉴批注、养成、`meta_prep`、炼化、`reveal_fx`、toast、`fruit_layer.lv_block` …）。
  - `new_inherit.py` L37 的正则不认多出来的字段（`"apex": true` 一加，脚手架就报「名录里没有 leishen_zeus」）—— 得改正则，或者把 apex 信息放到单独的常量表里。
  - `hi_ids()` 图集问题一样存在；sim 的品阶计数断言（`[12, 13, 11, 8, 4]`）一样要改。
  - 「神 → 帝」融合没有地方挂（tier 相同），只能做成特例。
- 根本问题：`tier_of() == 4` 和界面写的「帝阶」不一致，以后任何按品阶写的逻辑都分不清这两种。

**结论：A（碎片数组也扩到 6，界面上藏空格）。**

---

## 4. 推荐方案的逐文件改动清单（按风险从高到低）

第一步做完 1 ~ 6，宙斯就能进名录、能发、能在局内开工，外观暂时是「帝阶章 + 神阶金卡」；7 ~ 9 是把界面补齐；10 是纯外观打磨，可以和传承本体并行。

1. **`scripts/inherit/inherit_store.gd`**（最高：静默的经济错误）
   - L812、L864：`Defs.TIERS.size() - 1` → `Defs.DRAW_TOP`。
   - L925：文案改「帝阶传承已臻极境，不能再融合」。
2. **`scripts/inherit/inherit_defs.gd`**（所有东西的根）
   - `TIERS` 加第 6 项；`SYNTH_COST` / `DUP_SHARDS` / `SHARD_V2_RATE` 各加第 6 项；`FUSE_COST` 加第 5 项；新增 `const DRAW_TOP := 4`。
   - `ODDS`、`SHARD_TIER` 不动，各加一行注释说明是故意的。
   - `ROSTER` 末尾追加 `leishen_zeus`（格式逐字照旧，`"def": ""`）；改 L6、L24 注释。
   - 先查有没有别的代理正在改这个文件（并发写规矩）。
3. **`scripts/inherit/draw_reel.gd` L144 + `scripts/inherit/draw_bank.gd` L105-108**（第 49 枚必踩）
   - `hi_ids()` 限定 `tier >= 3 and tier <= Defs.DRAW_TOP`；`draw_bank` 改成调同一个函数。
4. **`scripts/inherit/codex_page_art.gd`**（唯一一个默认界面上「打开就崩」的：`_draw_toc()`）
   - 六张表各加一项；L67、L207 的 `4` → `size() - 1`；L400 `for t in 5` → `Defs.TIERS.size()`。
5. **`scripts/inherit/page_forge.gd`**
   - L387、L765、L774、L811、L867-869 的 `clampi(…, 0, 4)` → `Defs.TIERS.size() - 1`；L500-502 文案。
   - 扩了数组后 L703、L896、L1436-1437、L1470、L1583 自动不崩。
6. **`scripts/inherit/page_grow.gd` L404-405**：`4` → `Defs.TIERS.size() - 1`（否则显示价和实扣价不一致）。
7. **`scripts/inherit/codex_book.gd`**（要实拍）
   - L280 `t == 4` → `t >= 4`；L289 目录行距；L435-437 视口高；L534-543 书签 6 条（循环、`cell`、z 间距、面片高）；可选 `BACK_PAL` / `BACK_FOIL` / `FACE_HOLO` 加一项。
8. **`scripts/inherit/page_codex3d.gd`**
   - L112 `for t in 5` → `Defs.TIERS.size()`；L682、L770、L854、L883 的 `4` → `size() - 1`；L788、L798 和「去启灵」按钮按 `t > Defs.DRAW_TOP` 换来源提示。
   - 老 2D 页 `page_codex.gd` L728 同样换一下文案（它只在 `--codex2d` 下出现）。
9. **`scripts/inherit/inherit_ui.gd` L439-462**：帝阶碎片格在数量为 0 时隐藏；`page_forge.do_decomp()` 的飞行落点跟着处理；手机档查宽度。
10. **外观（可后做）**：`shaders/inherit_card.gdshader` 加 `tier > 4.5` 分支（白金 + 棱彩）；`card3d.gd` `LOOK` 第 6 套 + `card3d_inc.gdshaderinc` 流光一档；`dissolve_fx.gd` `PAL` / `TIER_SPEED` 第 6 项；`reveal_fx.gd` `FLIP_DUR` / `rays()` / `tier_burst()` 加一档；`unlocks.gd` 可选 `"tier5"`。
11. **工具 / 自检**（不改就没法验）
    - `_tasks/inherit/roster.json`：加第 49 条（`sim.gd` L184-199 逐项对、`make_hd_icons.py`、`make_glyph_table.py` 都读它）。
    - `_tasks/inherit/sim.gd`：L138 `var cnt := [0, 0, 0, 0, 0]` + L151 `cnt[int(e["tier"])] += 1`（**tier 5 直接越界，`_t_roster` 中断**）；L163、L176、L180 的 `48`；L164 `[12, 13, 11, 8, 4]`；L167 图标数；L180 `by_tier(5).is_empty()`；L181 `TIERS.size() == 5`；`shard_arr()` 断言（L215、L659、L957、L962、L1081、L1186、L1454、L1476、L1482、L1488、L1494）；L631-669 `_t_synth` 的 `for t in 5`；L680-683 `ns == Defs.FUSE_COST and Defs.fuse_n(4) == 0`；L737-738 期望的「神阶传承已臻极境」文案；L739-763、L772、L788 的 `for t in 4 / 5`。再加两条新断言：「启灵 N 万抽不出 tier 5」「神阶 N 份融合只出 leishen_zeus」。
    - `_tasks/inherit/ui_test.gd`：L599 `for t in 5`（s0 ~ s4，仍成立，可加 s5）；L1342-1351 天 → 神之后的 `pick_tier(4)` 期望要改（神阶现在能融合了）。
    - `_tasks/inherit/check_assets.gd` L56：`n_ic != 48 or n_mip != 48` → 49；有 `shard_5.png` 的话加进清单。
    - `.claude/skills/inherit-forge/scripts/new_inherit.py` L25-27：`TIER_NAMES` / `TIER_COL` / `TIER_UI` 各加第 6 项（否则 `--list` 和生成时 `TIER_NAMES[e["tier"]]` **IndexError**）。
12. **字体**：补「斯」「帝」（见 6.4）。
13. **资源**：见 7。

---

## 5. 改完该跑的回归（都不是这一步跑的）

Godot：`D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe`

```bash
# 0. 改之前先跑一遍 sim 记基线（见 8：有两条断言按现状看本来就该 FAIL）
Godot --headless --path . -s res://_tasks/inherit/sim.gd            # 末行 [inh-sim] bad=N

# 1. 语法
Godot --headless --path . -s res://_tasks/tsb/check_load.gd

# 2. 数据 / 经济
Godot --headless --path . -s res://_tasks/inherit/sim.gd
Godot --headless --path . -s res://_tasks/inherit/check_assets.gd

# 3. 界面走查（桌面 + 手机档）
bash _tasks/inherit/fix2_run.sh desk hub codex grow cards forge synth synthaw fuse decomp decompall draw1 draw10 keep
bash _tasks/inherit/fix2_run.sh mob  hub codex grow cards forge synth synthaw fuse decomp decompall draw1 draw10 keep

# 4. 古卷（书签 6 条 / 目录 6 行），桌面 + 兼容渲染器都要
<_tasks/codex3d/book_test.gd>  --codex-test=all        # 或 look / flow / entry / solo / riffle

# 5. 老传承回归（化龙 + 佛掌）
python -I _tasks/trailer/run_hidden.py . _shots/<tag> --resolution 1280x720 -- --tsb-show=yujian --tsb-only=fruit,fe,fz,fq,fr,fawk,far,fz_e,fz_z,fz_r

# 6. 脚手架
python -I .claude/skills/inherit-forge/scripts/new_inherit.py --list

# 7. 字体三步 + 重导入
python -I _tasks/ui_kit/font_check.py --patch
python -I _tasks/ui_kit/font_brush_subset.py --write
python -I _tasks/ui_kit/font_title_patch.py --patch
Godot --headless --path . --import

# 8. 资源
python -I _tasks/inherit/make_hd_icons.py
python -I _tasks/card3d/make_relief.py leishen_zeus
# 只有选了「重做图集」才跑：Godot --headless --path . -s res://_tasks/inherit/make_reel_atlas.gd

# 9. 宙斯本体做出来以后
python -I _tasks/inherit/pvp/run_inh_pvp.py leishen_zeus [--only=e,z] [--shots]
--brawl-test（先 --check-only）       # 斗法场预载多了一枚
```

人工必看的三张图：启灵概率公示（还是 5 阶、神阶 4 枚）、炼化页选神阶时中间的「→帝」和份数、古卷目录页。

---

## 6. 对雷神传承意味着什么

### 6.1 定死的数字

- 名录下标 **48**；联机画面号段 **2440 ~ 2469**（`Defs.fx_range("leishen_zeus")`，一枚最多 30 个 kind）。
- 脚手架前缀 **`lz48_`**（id 各段拼音首字母 + 名录下标）；kit 节点名 **`LeishenZeusKit`**；文件夹 `scripts/inherit/leishen_zeus/`（`def_` / `kit_` / `poses_` / `walk_` 按约定路径自动登记，名录里 `"def": ""`）。
- 联机状态位里的编号 **49**（6 位、上限 63，够）。

### 6.2 联机上的硬限制

- **30 个 kind 对这枚很紧**：瞬移雷光、残影（生成 / 被引爆）、普攻五段各自的出手 / 命中 / 插雷枪 / 捡枪 / 弹射、蓄力凝雷 / 爆射 / 空间撕裂 / 地形破坏、四技能 + 觉醒 + 终结 —— 很容易超过 30。办法：(a) 用 `send(player, kind, pos, dir, roll := 0.0)` 的 `roll` 参数在一个 kind 里再分子类型；(b) 在 `hero_fx.gd` L11-17 的 `KITS` 里手写一段更宽的号段（2470 以后现在空着）—— 这属于「只加不改」的通用接口改动，要跑化龙 / 佛掌回归。
- `net._hero_fx` 是 **unreliable**、超过 200 米丢弃：残影位置、插在敌人身上 / 地上的雷枪这类**需要两端一致的状态**不能只靠它，得走已有的可靠同步，或者设计成「丢一帧也能自己收敛」（比如每次命中包里都带上枪的当前归属）。
- 通用的持续状态位只有 **17（形态）** 和 **18（隐身）**。「雷枪在手 / 插在敌人身上 / 插在地上」「蓄力中」这类想在木偶上持续显示的状态，超过两个就要在 `remote_player.gd` 加新位（≥ 19）。
- 加任何新的 `@rpc` 都要升 `net.gd` 的 `DISC_TAG` 和 `arena_net.gd` 的 `A_TAG`。
- **老包看不懂 49**：`remote_player._dbody()` 会退回化龙半龙外形。局域网试玩包和线上要一起换。

### 6.3 脚手架

- `new_inherit.py` L37 的正则：
  ```
  \{"id": "([^"]+)", "name": "([^"]+)", "sub": "([^"]*)", "tier": (\d), "type": "([^"]+)", "icon": "([^"]+)", "def": "([^"]*)"\}
  ```
  名录行多一个字段、换一下字段顺序、tier 写成两位数都会匹配不到。
- 不先给 L25-27 的三张表加第 6 项，`new_inherit.py leishen_zeus` 会 IndexError。
- 模板默认 `DUR 15 / CD 35 / WEAK 1.5`，帝阶要不要另定由设计决定。
- 约定（`.claude/skills/inherit-forge/SKILL.md` + `references/framework.md`）：新传承别去改 `inherit_defs / combat_poses / hero_fx / tsb_show / air_melee / remote_player`；真缺通用接口时**只加不改**并跑化龙 / 佛掌回归。雷神要的「瞬移留残影」「普攻连段整体替换」「蓄力攻击替换」「越肩运镜」得先对一下通用 3C 接口（`drive_move / jump_press / blink_press / cam_req`，framework.md 第十一节）够不够 —— 那是另一张地图的事。

### 6.4 字体（实测）

- 「**斯**」「**帝**」在随包的 5 个字体文件（MaShanZheng subset、NotoSansSC subset、SourceHanSerif Heavy subset、两个 patch）里**全都没有** → 网页 / 手机上「雷神宙斯」「帝阶」会缺字。
- 「宙」只在毛笔 subset 和 SourceHanSans patch 里有；「雷」「神」「阶」「极」都有；「圣」也没有（如果品阶想改叫「圣阶」同样要补）。毛笔原字体（7015 字）这几个字全有，能补。
- 加完名录（和 def / kit 里的招式名）后跑第 5 节的字体三步 + `--import`。`font_title_patch.py` 的扫描清单里有 `inherit_defs.gd`，也会自动扫 `scripts/inherit/*/def_*.gd`、`kit_*.gd`；`font_brush_subset.py` 扫 `scripts/**/*.gd` 的全部字符串。
- `scripts/inherit/glyph_table.gd` 是预排字表，缺字只是首次显示小卡一下，用 `make_glyph_table.py` 重新生成。

### 6.5 现成能用的

- 发放：`--inherit-grant=leishen_zeus:30:4:99`（名录里有就行，`inherit_store.grant()` 是通用的）。
- 开放等级：不动 `unlocks.gd` 的话帝阶跟神阶同门槛（Lv13）；测试模式默认全开。
- 斗法场的 AI 不会用宙斯（`brawl_director.gd` 只放录好的片段），不用担心它在 36 人场里乱放。

---

## 7. 资源清单

| 资源 | 规格 | 谁读 | 必须吗 |
|---|---|---|---|
| `assets/inherit/icons/leishen_zeus.png` | 192²，RGBA；`.import`：`mipmaps/generate=true`、`compress/mode=0`、fix_alpha_border | `Defs.tex()`、所有卡面、`check_assets.gd`、`sim.gd` L167 | 必须 |
| `assets/inherit/icons_hd/leishen_zeus.png` | 384²，mipmap 开 | `Defs.tex_hd()`（大卡 / 立体卡） | 帝阶应当有；`make_hd_icons.py` 按 `roster.json` 的 `tier >= 3` 出 |
| `assets/inherit/relief/leishen_zeus.png` | 有高清图的 192²（否则 128²），mipmap 关；R G 法线 / B 高度 / A 影子 | `card3d.gd` L388-390 | 立体卡要；`_tasks/card3d/make_relief.py leishen_zeus` |
| `assets/inherit/mats/shard_5.png` | 192² | `Defs.shard_tex_tier(5)`；没有就退回白晶片 + 染色 | 可选（不设帝阶碎片就不用） |
| `assets/inherit/reel_icons.png` | 现 512 × 384（4 × 3 格，128 一格） | `draw_reel.gd`、`draw_bank.gd`、`inherit_reel.gdshader` | **不要动**（按 2.8 过滤 `hi_ids()`）；只有选「重做图集」才变 512 × 512 |
| 地上掉落 | 图标公告板，直接用 icons | — | 无新增 |

image-gen 生图服务本次会话连接超时（CONNECT_TIMEOUT），图标谁出、什么时候出要另排。

---

## 8. 没查清 / 要负责人定的

1. **`sim.gd` 现在是不是全绿**：L168 `playable == ["hualong"]` 和 L171 `get_def("liuxia_fuxianling").is_empty()` 按现状（已经有二十多枚可玩传承）看本来就该 FAIL。改之前先跑一遍记基线，不然分不清哪些是这次弄坏的。
2. **帝阶碎片要不要**（A 还是 A2）。它除了分解帝阶本身没有产出口。推荐：数组扩到 6、界面藏空格。
3. **数值**：`FUSE_COST[4]`（神 → 帝几份；建议 ≥ 3。神阶池只有 4 枚，随机一份神阶本身就很贵，定太高等于拿不到）、`SYNTH_COST[5]`、`DUP_SHARDS[5]`。
4. **名字和配色**：是否就叫「帝阶」、章字「帝」；白金 + 棱彩的具体色值（`TIERS[5].col / col2`、古卷 `TIER_INK / TAB_COL`、`card3d.LOOK`）。
5. **开放等级**：跟神阶一样 Lv13，还是另设。
6. **顶栏第 6 格碎片在 1600 × 720 手机档会不会挤**、古卷 6 条书签的间距 / 目录行距 —— 都没实测，要实拍。
7. **`hi_ids()` 选过滤还是重做图集**（推荐过滤）。
8. **来源文案**：图鉴 / 养成里给帝阶写什么来源（「神阶融合」/「帝阶碎片合成」/ 活动），以及「去启灵」按钮换成什么。
9. **并发**：动 `inherit_defs.gd` 之前确认没有别的代理同时在改（工作区里它目前没有未提交改动，但这个文件是所有传承任务的公共入口）。
10. 没细读的次要工具：`_tasks/inherit/mig_check.gd`、`review_*.gd`（可能也有按 5 档写的断言）；老 2D 启灵页 `page_draw.gd` 只确认了不崩，没逐行过。
