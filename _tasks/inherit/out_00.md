# 上古传承：数据和存档层（core）报告

结果：`_tasks/inherit/sim.gd` 136 项 PASS，`[inh-sim] bad=0`，用时约 9 秒。`check_load`（新的两个脚本和 raid_profile）`bad=0`，`--check-only` 没报错。

有两件事没照任务做：
- `D:/GodotProjects/修仙游戏/_tasks/inherit/report_core.md` 没写成：写文件被工具拦下了（子代理只能用文字回报），完整报告就是这份回答。
- 没截图：这一层不画任何界面。

## 改了哪些文件

| 文件 | 改了什么 |
|---|---|
| `D:/GodotProjects/修仙游戏/scripts/inherit/inherit_defs.gd`（新） | 常量表：品阶、类型、48 枚名录、启灵概率和保底、炼化价格、熟练曲线、里程碑、击杀经验、局内掉落表。不 preload 任何脚本 |
| `D:/GodotProjects/修仙游戏/scripts/inherit/inherit_store.gd`（新） | 存档读写和所有操作，全是静态函数 |
| `D:/GodotProjects/修仙游戏/scripts/raid_profile.gd`（只加了 9 行） | `_fresh()` 加 `"inherit": {}`；`_fix_types()` 加字典保护；新增 `static var path_override := ""`，`_path()` 先看它 |
| `D:/GodotProjects/修仙游戏/_tasks/inherit/sim.gd`（新） | 无界面自检 |

没有碰 fruit_layer、kit、raid_manager、hud、main 和任何界面。

## 怎么跑

```
<godot> --headless --path . -s res://_tasks/inherit/sim.gd
<godot> --headless --path . -s res://_tasks/tsb/check_load.gd -- inherit/inherit_defs inherit/inherit_store raid_profile
```
- sim 每项打 PASS / FAIL，最后一行是 `[inh-sim] bad=N`，有失败时退出码为 1。
- sim 把存读档改到 `user://xiuxian_profile_inhsim.json`，跑完删掉。玩家的 `xiuxian_profile.json` 最后修改是 18:26，比这些新文件都早，没被动过。
- 游戏里也能跑：`load("res://_tasks/inherit/sim.gd").run_all()` 是静态函数，返回失败数。main 的 `--inherit-sim` 开关可以直接调它，我没有接。

## 接口

DESIGN §九 约定的名字都照原样，下面「我补的」是多出来的。

### inherit_defs.gd

**照约定的部分：**
- `TIERS`：5 档，每档 `{name, short, col, col2, fx}`。
  - `col` 是主色，`col2` 是副色。色相沿用 `Data.TIER_COLORS`，饱和度和亮度拉高了，够卡片发光用。
  - `fx` 是卡面版本：`base` / `shimmer` / `foil` / `holo` / `poly`。
- `TYPES`、`ROSTER`：48 条，字段 `{id, name, sub, tier, type, icon, def}`，用 roster.json 生成，sim 逐项比对过。
- `ODDS`、`PITY_HI` 20、`PITY_TOP` 80、`SOFT_TOP` 60、`SOFT_STEP` 4.0。
- `MATS`、`DRAW_COST`、`BOOST_MAT`、`SYNTH_COST`、`DUP_SHARDS`、`FUSE_N`、`MAX_LV`、`UNLOCK`、`DMG_PER_LV`、`PVP_DMG_CAP`、`STARTER`。
- `get_def(id)`：第一次用到时才 load 并缓存，未开放的返回 `{}`。
- `playable(id)`、`index_of(id)`（不认识返回 -1）、`xp_need(lv)`。
- **`by_tier(t)` / `by_type(k)` 返回的是名录条目字典（只读），不是 id。**
  - `by_type("")` 或 `by_type("all")` 返回全部。
  - 只要 id 就用 `ids_by_tier(t)`。

**我补的：**
- 名录查询：`has`、`entry`、`ids`、`name_of`、`tier_of`、`type_of`、`type_name`、`tier_name`、`tier_col`、`mat_name`、`shard_name(t)`（给出「传承碎片·凡阶」）。
- 贴图：`tex(id)`、`mat_tex(k)`、`shard_tex()`，找不到返回 null。
- 技能：
  - `unlock_of(id, i)`：def 里写了 `"unlock"` 就用它覆盖默认解锁等级。
  - `skill_row(id, i)`：右栏一行 `{key, name, awake_name, desc, awake, cd, finisher, unlock, open}`。未开放的 `name` 是「技能待参悟」。
- 常量：`SKILL_KEYS`、`STARTER_ID = "hualong"`、`TEN`、`TEN_MIN_TIER`、`FIRST_MIN_TIER`。
- 熟练度：`xp_total(lv)`（累计经验）、`dmg_at(lv, pvp)`、里程碑常量 `DUR_LV / DUR_BONUS / CD_LV / CD_MULT / PERFECT_LV / MILESTONES`、`XP_REF_PER_H` 4300。
- 击杀经验 `kill_exp(xp_k, boss := false, suppressed := false) -> int`：round(xp_k × 10)，Boss 再乘 2（14 → 280），被境界压制乘 0.25。
- 局内掉落：
  - `DROPS` 表，来源有 `mob / elite / boss_wander / boss_lair / rival / site / chest`。
  - `roll_drop(src, rng)` 返回各材料和碎片的个数。碎片品阶由调用方用 `Data.roll_tier` 定。
  - `mat_item(k, n)` / `shard_item(t, n)` 生成局内物品，种类分别是 `inh_mat` 和 `inh_shard`，value 为 0。
  - `DEATH_KEEP` 0.5、`death_keep(n)`。
- 材料图标路径（`MAT_ICON` / `SHARD_ICON`）定在 `res://assets/inherit/mats/{shougu,lingjing,guhun,shard}.png`。**这些图我没有生成**，素材工作者用别的路径的话改这两个常量就行。

### inherit_store.gd

**存档结构**（在 `Profile.data()["inherit"]` 里）：
```
{v:1, owned:{id:{n,spare,lv,xp,aw,new}}, eq, mats:{shougu,lingjing,guhun}, shards:[5], pity:{since_hi,since_top}, draws, granted}
```
- `aw` 是已觉醒的技能数 0..4，按 E、Z、Q、R 顺序，不是位掩码。
- `n` 是累计得到过几份。

**`data()`：**
- 照 farm_plots 的写法，同一个字典对象只核对一次。
- 计数一律转 int 并夹进范围；经验超过需求就接着升级。
- 不认识的 id 原样留在存档里，但所有接口都当没有；坏条目丢掉。
- **见面礼在第一次调 `data()` 时发**：化龙 Lv1、觉醒 0/4、已装配、带 NEW，外加兽骨 80、灵晶 20、古魂 1，然后记下 `granted`。
  - 新档、没有这个键的老存档、`inherit` 不是字典的坏档，都只发一次。
  - 没放进 raid_profile，是因为 store 已经 preload 了 Profile，反过来会成环。
  - **所以所有代码都要通过 Store 读，别直接读 `Profile.data()["inherit"]`。**

**读接口：**
- `owned(id)`：返回拷贝，没有返回 `{}`。
- `is_owned`、`collect_count`、`owned_ids`、`mat`、`shards`、`spare`、`spare_count(t)`。
- `equipped()`：只有已拥有且能用时才返回 id，否则返回 ""。
- `lv`（没有返回 0）、`xp`、`lv_frac`（满级返回 1）、`aw`、`unlock_lv`、`skill_unlocked`、`skill_awakened`（即 aw > i）。
- `dmg_mult(id, pvp)`（没有返回 1）、`dur_bonus`（Lv20 起 +2）、`cd_mult`（Lv25 起 0.9）、`perfect`（Lv30）。
- `draw_max`、`boost_avail`、`pity()`。
- `odds_now(boost)`：下一抽的概率，含软保底、硬保底和首抽保底。
- `effective_odds()`：综合概率（含保底的长期每抽概率），给概率公示用。
- `has_news()`：有 NEW 或者够一抽时为真。另有 `any_new`、`is_new`、`clear_new`、`clear_all_new`。

**大厅操作：**
- 历练中一律拒绝，提示文本是常量 `LOCK_DRAW / LOCK_EQUIP / LOCK_SYNTH / LOCK_FUSE / LOCK_DECOMP`（「历练中不能…」）。
- `equip(id) -> String`：成功返回 ""，重复装配同一个也算成功；`equip("")` 等于 `unequip()`。
- `draw(n, boost) -> Array`：
  - n 夹到 1..10，古魂加持放在**前 boost 抽**。
  - 每项是 `{id, tier, outcome, aw, spare, boosted, pity}`。
  - `pity` 的取值是 `"" / soft / ten / hi / first / top`，界面可以拿它显示「保底」。
  - 失败返回 `[]`，原因在 `Store.last_err`。
- `synth(id)` / `fuse(ids)`：成功返回 `{ok:true, id, tier, outcome, aw, spare, …}`，失败返回 `{ok:false, err}`。
  - `fuse` 收 5 个 id，可以重复，每出现一次扣它一份余份。
- `decompose(id, n := 1) -> int`：n 夹到 0..余份。
- `fuse_pick(t)`：融合页「一键放入」用。

**结算类**（局内局外都能调，有 `do_save` 参数）：
- `add_exp(id, v)`：返回 `{lv0, lv1, unlocked:[i…], milestones:[lv…], gained}`。
- `add_mats(d)`、`add_shards(t, n)`：可以传负数，结果不低于 0。
- **`settle(ok, exp_id, exp, mats, shard_n)`**：给 raid_manager._finish 一次结算用。
  - 经验全收；材料和碎片撤离全收、身死留一半（向下取整）。
  - 只存一次盘，返回实收和丢失的明细，可以直接给结算界面。

**自检开关：** `apply_cmdline(args)` 处理三个开关，main 开机时调就行。
- `--inherit-max`：化龙满级满觉醒并装配。
- `--inherit-grant=<id>[:lv[:aw]]`：可以写几个，等级和觉醒只往上抬。
- `--inherit-mats=<n>`：三种材料和五阶碎片都设成 n。
- 底层是 `grant(id, lv, aw, equip_it)`，不受历练锁。

**其他：** `seed_rng(s)`、`roll_base(boosted)`、`autosave`（批量统计时关掉）、`last_err`。

## sim 实测数字（种子固定）

**基础概率（10 万次）：**
- 设定 45 / 30 / 16 / 7 / 2，实测 44.87 / 30.02 / 16.18 / 6.94 / 1.98。
- 天灵加持设定 0 / 54.55 / 29.09 / 12.73 / 3.64，实测 0 / 54.50 / 29.13 / 12.69 / 3.68；2 万次加持抽一张凡阶都没有。

**含保底（10 万次单抽）：**

| | 凡 | 灵 | 玄 | 天 | 神 |
|---|---|---|---|---|---|
| 理论值 | 44.01 | 29.34 | 15.65 | 8.06 | 2.94 |
| 实测 | 43.75 | 29.60 | 15.64 | 8.06 | 2.96 |

- 理论值是精确计算的，sim 自己算了一遍，和 `effective_odds()` 一致。
- 平均 34 抽出一个神阶。
- 最长 20 抽没有天阶以上，最长 75 抽没有神阶。

**保底：**
- 第一抽：2000 个新档都出了天阶以上，其中神阶约 22.5%（理论 2/9）。
- 十连：5000 次每次都有玄阶以上，其中 5.6% 是靠保底出的。
- 把计数摆到第 80 抽必出神阶、摆到第 20 抽必出天阶以上，各测 300 次，出了以后计数归零。

**觉醒顺序和炼化：**
- 重复卡的顺序是 获得 → 觉醒 1/4 … 4/4 → 余份：10 万次逐抽核对过，合成路径另测了一遍。
- 合成价 20 / 30 / 50 / 80 / 150：差一个就拒绝、不扣。
- 分解得 5 / 8 / 12 / 20 / 40 碎片。
- 融合：凡→灵、灵→玄、玄→天、天→神各 2600 次，结果都在高一阶里平均分布（偏差都在 3.3σ 以内）。神阶融合被拒、不扣。

**熟练度：**
- 满级累计 64375 经验。按每小时 4300 经验：Lv5 0.33 h、Lv10 1.03 h、Lv15 2.26 h、Lv20 4.43 h、Lv30 14.97 h（DESIGN 写的 14.5 h 是取整的差）。
- 解锁 Lv1 E、Lv5 Z、Lv10 Q、Lv15 R，Lv1..30 逐级核对过。
- 伤害 Lv30 是 1.58，PvP 从 Lv16 起封顶 1.30。

**存档：**
- 存读档往返后计数都是 int，xp 是 float，小数经验保住了。
- 老存档补发一次见面礼，再读不会重发。
- 坏数据（负数、超范围、字符串、不认识的 id、不是字典）都修好了。

## 需要定的事

1. **神阶 80 抽硬保底实际上碰不到**：软保底从第 60 抽起每抽 +4%，走到第 80 抽的概率约 1.8×10⁻⁷。
   - 所以神阶综合概率是 **2.94%**（约 34 抽一个），天阶以上综合 **11.0%**，都比设定的 2% 和 9% 高。
   - 概率公示建议同时列 `effective_odds()` 的综合概率。想让综合更接近 2%，就调小 `SOFT_STEP` 或调大 `SOFT_TOP`，要用户来定。
2. **材料来得很快**：按 DESIGN 的掉率和约 15 只 / 分钟的节奏粗估，一小时大约兽骨 270、灵晶 44、古魂 2.3、碎片 17。
   - 也就是每小时约 22 抽，灵晶是瓶颈（map_econ 当时估的是每小时 5 抽）。sim 最后一段会打印这个估算。
3. **我补的一条掉落**：Boss 掉兽骨 ×4。DESIGN 没写，但 Boss 掉得比精英还少说不过去，在 `DROPS` 里，可以删。

## 留给后面的事

1. **字体要补字**：名录里约 34 个字正文字体没有（佛凤咒奔悟摄撼曜枪枭潜瀑煞琉瘴皇绫缚羽芦荆葫邪铃雳霞霹驭鱼鹿），提示文本里还有「臻」。
   - `font_check.py` 会扫 `scripts/**`，发布前照惯例跑三步补字就能带上。
   - 毛笔字体另外还缺枯、武、熔、牙、璃、砂、芒、银、枚。
2. **接线没做**（按分工交给后面的工作者）：
   - fruit_layer：`equipped` / `skill_unlocked` / `skill_awakened` / `dmg_mult` / `dur_bonus` / `cd_mult`。
   - raid_manager：`kill_exp`、`roll_drop` 加 `mat_item / shard_item`、`settle`。
   - main：`apply_cmdline`，以及可选的 `--inherit-sim` 调 `run_all()`。
   - hud 小红点：`has_news()`。
   - 界面：上面所有读接口和大厅操作。
3. **没测**：def 里写 `"unlock"` 覆盖解锁等级的情况。现在还没有哪个传承写了，代码已经支持。