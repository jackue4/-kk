# 上古传承：接进玩法（gameplay）报告

要求的检查全部通过，我引入的脚本 / 着色器报错是 0。没提交、没部署。

`D:/GodotProjects/修仙游戏/_tasks/inherit/report_gameplay.md` 没写成：写文件被工具拦下了（子代理只能用文字回报），完整报告就是这份回答。

- **`check_load`**：`bad=0`。
- **镇岳（yujian）**：`fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend,flock,faw2` 全部 PASS。我另外补的 `faw0`、`fdmg` 也 PASS。
- **苍鸿、霜华**：各跑 `fruit,fe,fend,flock,faw2`，全部 PASS。
- **大世界整局（`fraid`）**：撤离、身死两种结算都 PASS。
- **`run_regress.sh boot moves arena`**：报错 0 行。
- **`regress.txt`**：跑完用跑之前的备份还原了，没用 `git checkout`。它跑之前就已经被别的会话改过，checkout 会把那些改动一起冲掉。

## 改了哪些文件

### `scripts/inherit/kit_inherit.gd`（新，extends kit_base）

所有传承 kit 的公共底子，原来写死在 kit_dragon 里的框架部分都抽到了这里。

- **技能表从 def 读**：`def`、`inh_id`、`hero_kit`、`_fin_pending`、`_gen` 放在这一层。覆盖了 `_def / skill_name / touch_text / cd_ratio / skill_ready / skill_info / _pay / _commit / press / tick`。
- **熟练门控**：
  - `slot_locked(i)`、`unlock_lv(i)` 问 Fruit。
  - 按到锁着的槽：不出招、不记缓冲，灰闪加闷响，头顶偏右冒一行会抖的「熟练 LvN 解锁」（0.7 秒内只冒一次）。按了几次记在 `locked_presses`。
- **按槽觉醒**：
  - `_aw(i)` = 觉醒中、这一槽已觉醒、而且已解锁。
  - `_look_aw()` = 觉醒中、至少一个技能觉醒了（决定外形配色）。
  - `move_aw(id)` 读招式的 `"aw"` 标记，`pal_col(aw)` 读 `def.palette`。
- **`skill_info(i)`** 多了 `dragon`（兼容老代码）、`layer`、`aw`、`locked`、`unlock_lv`、`layer_col`。没觉醒的槽去掉 `awake_name`，不然 hud 会误判成「已换成觉醒版」。
- **伤害**：覆盖 `_hit_one`，按目标乘 `fruit.dmg_k(pvp)`。kit 自己判的伤害全走这里。
- **`air_skill` 事件**：多带 `aw / layer / id`。
- **转发**：不是本传承的招，`on_move_fx / on_proj` 原样转给英雄 kit；`on_charge_release / on_parried` 整个转给英雄 kit。觉醒开始 / 结束先转给英雄 kit，再调子类钩子。
- **终结收尾**：`finish_all()` = `end_awaken()` + `_fin_pending`。
- **子类钩子**（缺省都是空的）：`_layer_fx / _layer_proj / _layer_awaken / _layer_awake_end / on_fruit_begin / on_fruit_end`。

### `scripts/heroes/kit_dragon.gd`

- 改成 extends kit_inherit，删掉上面挪走的那些函数和三个重复的成员变量。
- 招式画面的回调改名成 `_layer_fx / _layer_proj / _layer_awaken / _layer_awake_end`。
- 按槽觉醒带来的变化：
  - 招式配色按这一招是不是觉醒版定：觉醒中放的普通招照旧是苍青。
  - 半龙外形、龙魂、爪尖焰只有在有技能觉醒时才转金赤，觉醒结束时换回。
  - 神龙降世用的实体金龙只在 R 觉醒时才预建。
- 终结收尾改成调 `finish_all()`。

### `scripts/heroes/def_dragon.gd`

- DEF 新增：
  - `glyph`「龙」。
  - `kit` / `node`（"DragonKit"）/ `look`（dragon_body.gd）。
  - `palette`：`base / aw` 管招式和外形，`ui / ui_aw` 管桌面技能框，`btn / btn_aw` 管触屏果键。
- 8 个觉醒招标了 `"aw": true`。
- 没写 `unlock`，用默认的 1 / 5 / 10 / 15。

### `scripts/fruit_layer.gd`（重写；只有我改这个文件）

- **装配**：
  - 读 `InheritStore.equipped()`，每 0.25 秒缓存一次。
  - 接口：`equipped_id(fresh)`、`has_equip()`。
  - `can_eat()` 要求已装配、能用、已拥有。
- **kit**：按 `def.kit` 建，每枚传承一个实例，换了装配就重建。
- **熟练快照**（吃的那一刻从存档读，局内不变）：
  - 字段：`lv`、`aw_n`。
  - 查询：`slot_unlocked(i)`、`slot_awakened(i)`、`any_awakened()`、`unlock_lv(i)`、`dmg_k(pvp)`。
- **时长 / 冷却**：
  - `dur_full()` = `def.dur` + 里程碑（Lv20 起 +2 秒）。
  - `cd_full()` = `def.cd` × 里程碑（Lv25 起 ×0.9）。
  - 虚弱时长取 `def.weak`。
- **界面**：`display_name()`、`glyph()`、`pal(key, fb)`、`pal_col(aw)`。
- **觉醒开场招** `awake_move(hero_am)`：有技能觉醒时用 `def.awake_move`，否则用英雄自己的。
- **联机** `net_bits()`：
  - 64 = 传承中，128 = 终结形态。
  - 名录下标从第 256 位起占 6 位。
  - 第 14 位 = 外形觉醒配色。
- **熟练经验**：`gain_exp(xp_k, boss, suppressed) -> int` 只在传承中或虚弱期内给，记进 `run_exp`；`take_exp()` 取走并清空。
- **`reset()`**：不清 `run_exp`，陨落或复位发生在结算之前也不会丢经验。
- `full_dragon` 这个名字保留（dragon_cine、air_melee 都在读），注释写明对所有传承通用。

### `scripts/air_melee.gd`

- 去掉 `DragonDef` 的 preload。
- 觉醒开场招改成问 `fruit.awake_move(am)`。
- 联机状态位：`pvp_flags |= fruit.net_bits()`。
- 新增 `_layer_dk(t)`：传承招式表里的招打中目标时乘熟练倍率，单体、范围两处判定都接上了。
- `air_hit` 事件加 `"layer"`，`"dragon"` 保留，苍鸿的剑痕过滤照旧。

### `scripts/main.gd`

- 开机时调 `inherit_store.apply_cmdline(args)`，处理 `--inherit-max / --inherit-grant= / --inherit-mats=`。
- 招名飘字颜色改成 `fruit.pal_col(info.aw)`。
- `--no-fruit` 照旧由 fruit_layer 自己读。`player.gd` 不需要改，没动。

### `scripts/touch_controls.gd`

- **果键**：只在装配了时显示，字是「龙」，配色读 def。
- **锁着的技能键**：圆片压暗，中间画一把锁（用形状画，不用新字）加「LvN」。
- **觉醒版的槽**：外圈一圈呼吸的金赤光，只对传承生效，英雄不受影响。

### `scripts/hud.gd`

只改了 `_refresh_hero_skills`、`_refresh_fruit`，新加 `_layer_ui_col`，再改了 F1 帮助的一行字。**`_build_dock` 没碰。**

- 锁着的格写「LvN 解锁」并压暗。
- 键字颜色按槽觉醒读 palette。
- 第 5 格：
  - 写装配的那枚的名字；没装配就藏起来。
  - 底色从浅色改成深的传承色：界面已经是墨玉调，浅底白字看不清。

### `scripts/raid_manager.gd`

- **熟练经验**：
  - `add_insight` 加了可选参数 `rival := false`，开头调 `_inh_gain`（境界压制 ×0.25）。
  - 头顶左侧飘「传承熟练 +N」，0.3 秒内的合成一行。
  - 攒够升级时提示：普通升级是带图标的一行；碰上解锁技能用横幅「领悟「X」· 结算后可用」。
- **掉落**（`_inh_roll`，碎片品阶按地区 `Data.roll_tier`）：

| 来源 | 怎么给 |
|---|---|
| 普通怪 | 只给自己杀的，直接记账，不落地 |
| 精英 | 放进「精英的遗物」 |
| 游荡首领、巢穴首领、新图首领 | 放进遗藏 |
| AI 修士 | 放进储物袋 |
| 搜点 | 按 site 掷；宝库 / 宝罐另掷一次 chest |

- **拾取**：`_take` 开头加了一支，`inh_mat / inh_shard` 不进背包、直接记账，并弹带图标的提示。开箱、拾取卡片、联机房主批下来的都走这一支。
- **结算** `_inh_settle`：
  - 调 `InheritStore.settle`，放在 `Profile.end_raid` 之前，结果作为 `extra["inh"]` 交给结算页。
  - 断线（`room_lost`）按身死算。
  - 开局先 `take_exp()` 一次，丢掉上一局没走到结算时留下的经验。

### `scripts/raid_items.gd`

- 两种新物品的名字、说明、角标「×N」。
- 图标用 `assets/inherit/mats/` 里的图：第一次用到时塞进 UiStyle 的图缓存，没有图就退回储物袋图标。
- **pill / key 分支、`Items.roll`、`Data.roll_loot`、`raid_pickup._look` 都没动。**

### `scripts/raid_hud.gd`

- 新增 `toast_icon(text, col, icon)`：icon 可以是贴图，也可以是物品字典。
- 结算页新增几行：
  - 「传承「化龙」熟练 +N，LvA → LvB，解锁 X」。
  - 材料：撤离写「传承材料 …」；身死写「保住一半 …」，再加一行朱色「失落 …」。

### `scripts/remote_player.gd`

- `_dbody(idx)`：按名录下标找 `def.look`。下标 0 或老版本发来的一律当化龙。
- `_look_aw(b)`：新版本看第 14 位，老版本看 32 位。
- 边沿判断加进了下标和配色位，下标变了就换外形。

`net.gd` 不用改，RPC 没动。不过按 PvP 那份记忆笔记的说法，这层位的含义变了，**局域网 PC 包应该换一下**。

### `scripts/tsb_show.gd`

- 走果实相关的 take 时，开头先把化龙摆成满级满觉醒并装配，原来那套断言照旧成立。
- `fend` / `far` 的期望时长和冷却改成从 def + 里程碑算（满级 = 17 秒 / 31.5 秒）。
- 新增的 take：

| take | 测什么 |
|---|---|
| `flock` | Lv1：Z / Q / R 按了不出招、不记缓冲；locked / unlock_lv 对；桌面格写「Lv5 解锁」；E 照放，伤害 ×1.00。另测没装配：果键和第 5 格都不显示、吃不了 |
| `faw2` | 觉醒 2/4：开场 dr_awk；技能名 焚天 / 裂空爪 / 神龙摆尾 / 召龙；Q 放 dr_q、R 放 dr_r，没有终结技；联机状态位能解码 |
| `faw0`（补的） | 觉醒 0/4：开场是英雄自己的招，外形不转金 |
| `fdmg`（补的） | 熟练伤害倍率在 kit 和招式表两条路上都乘上了 |
| `fraid`（补的，要 `--tsb-level=mulan`；加 `--tsb-fraid-dead` 测身死） | 结果见下一节 |

### `_tasks/tsb/check_load.gd`

- 列表加了三个 inherit 脚本，以及 raid_manager、raid_items、raid_hud、tsb_show。
- 新增一段：名录里每枚开放了的传承都检查一遍：
  - def 载得进来、kit 是 kit_inherit 的子类、look 文件存在。
  - glyph / palette / dur / cd / 4 个技能齐全。
  - 招式的 seq / next 和 awake_move 都在。

## 量到的数（满级化龙，单位 = 英雄招式单位）

**镇岳各招**（已含熟练 ×1.58）：

| 普通 | 单位 | 觉醒 | 单位 |
|---|---|---|---|
| 龙息 | 2.37 | 焚天 | 4.93 |
| 龙爪 | 2.05 | 裂空爪 | 4.93 |
| 摆尾 | 每根木桩 1.58 | 龙卷 | 每根 4.11 |
| 召龙 | 2.53 | 神龙降世 | 每根 6.16 |

时长 17 秒，冷却 31.5 秒，虚弱 1.48 秒。

**伤害倍率（fdmg）**：

| 招 | 熟练前 | 熟练后 | 倍数 |
|---|---|---|---|
| E 龙息（kit 自己判） | Lv1 1.50 | Lv30 2.37 | ×1.580 |
| Q 摆尾（招式表的范围招） | Lv10 3.54 | Lv30 4.74 | ×1.339（= 1.58 / 1.18） |

PvP 封顶 ×1.30。

**大世界整局（fraid）**：
- 杀 7 只（含 1 只精英）熟练 +87，和公式一致，飘字出现了。
- 虚弱期内杀一只 +10；虚弱过了 +0；境界压制下 +3。
- 游荡首领熟练 +280；遗藏里有兽骨 ×4、灵晶 ×3、古魂 ×1，碎片按 50% 出。
- 精英的遗物开箱后，背包里一件传承物都没有（全部直接记账）。
- 撤离：化龙 Lv1（285）→ Lv3（29），局内也提示到了 Lv3；材料全收，盘上的存档同步写了。
- 身死：熟练照样全收；兽骨 7 → 3、灵晶 4 → 2、古魂 1 → 0、碎片 1 → 0，结算页写了「保住一半」和「失落」两行。

**联机状态位**：

| 化龙状态 | 状态位 | 组成 |
|---|---|---|
| 觉醒中，觉醒 2/4 | 18784 | 64 + 32 + (9 << 8) + (1 << 14) |
| 觉醒中，觉醒 0/4 | 2400 | 64 + 32 + (9 << 8)，没有第 14 位 |

remote_player 能解回化龙的外形和正确的配色。

**截图我都看过**：锁着的键（触屏、桌面都看了）、「龙」字果键、觉醒槽的金圈、按槽觉醒的配色、熟练飘字、带图标的材料提示、撤离和身死两张结算页。

**其他回归**：
- `--level-test mulan`：0 项失败。
- `--level-test desert`：1 项失败「境界守卫（结丹进不去）」，是之前就有的。星球飞行那次改成沙海结丹就能进，自检脚本没跟着改，和这次无关。其余 20 项通过，结算都打出了 `[raid] 传承结算`。

## 怎么跑

```
G=D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe
"$G" --headless --path . -s res://_tasks/tsb/check_load.gd
python -I _tasks/trailer/run_hidden.py . _shots/inh_yj --resolution 1280x720 -- --tsb-show=yujian --tsb-only=fruit,fe,fz,fq,fr,fawk,fae,faz,faq,far,fend,flock,faw2,faw0,fdmg
python -I _tasks/trailer/run_hidden.py . _shots/inh_raid --resolution 1280x720 -- --tsb-show=yujian --tsb-level=mulan --tsb-only=fraid [--tsb-fraid-dead]
# 手机 / 网页那条路：在 -- 前面加 --rendering-method gl_compatibility，在后面加 --touch
bash _tasks/tsb/run_regress.sh boot moves arena
```

日志看 `_shots/<前缀>_out.txt` 里的 `[tsb] … PASS/FAIL`；截图在 `_shots/preview/tsb_<英雄>_<tag>_*.jpg`。

## 需要定的事

1. **里程碑「冷却 −10%」我只用在了传承本身的冷却上**（35 秒 → 31.5 秒），四个技能的冷却没乘。DESIGN 没写清是哪个冷却。
2. **普通怪的传承材料直接记账、不落地**，和心得一样。想要「满地捡」的手感，可以改成在 `_on_mob_died` 里落地。

## 留给后面的事

1. **补字**：
   - `font_check.py` 报「悟」还没补（raid_manager 的「领悟」，page_grow 也在用）。
   - 触屏键上的「龙」用的是毛笔字体，网页包要跑一遍 `font_brush_subset.py --write`。
   - 发布前由协调者照惯例跑补字三步。
2. **局内熟练不实时生效**：开局按存档快照，结算才写盘，和 DESIGN 一致。局里攒够升级只提示「结算后生效」。
3. **双开真人联机没测**：状态位只做了静态解码测试。
4. **只有化龙一枚可用**：「下标变了换外形」和 def 覆盖解锁等级这两条路，现在都没有能测的实例。
5. **预热**：hero_fx（不归我）照旧给所有英雄预热化龙。以后传承多了，应该只预热装配的那一枚。