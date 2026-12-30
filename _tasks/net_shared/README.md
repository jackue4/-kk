# PF-44 共享数据导出

用 Godot 4.7.2 从当前 GDScript 源码重导。以下命令从 `xiuxian-RPG` 目录执行，按本机位置调整 Godot 路径。

```powershell
$g = 'E:\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe'
$p = Join-Path (Get-Location) '游戏源码'
& $g --headless --path $p --script res://_tasks/net_shared/export_shared_data.gd
& $g --headless --path $p --script res://_tasks/net_shared/shared_data_selftest.gd
```

导出写入 `out/`。自检在内存重导，核对文件集合、版本和字节，再逐条重算磁盘黄金用例。失败时打印文件路径和首个差异键，同步以非零退出码结束。

`sources.json` 登记的源表只要动过一个字（改名字、改注释也算），服务端快检就会报「源表已变化，尚未重新导出」。按下面的顺序走一遍，漏一步两端就进不了同一个房间：

1. 跑 `export_shared_data.gd`，记下打印的 `data_version`。
2. 版本号变了，就写进服务端的 `src/shared/identity.ts`（`DATA_VERSION`）和 `game.manifest.json`（`dataVersion`）。只改文字时版本号可能不变，那也要提交新的 `sources.json`。
3. 跑 `python -B -X utf8 游戏源码/_tasks/net_shared/inherit_cast_data.py` 和 `inherit_hit_data.py`，它们会把同一个版本号写进施放表和命中表。
4. 跑 `shared_data_selftest.gd`，要看到 `PF44 RESULT pass=true`。
5. 在服务端目录跑 `npm run check` 和 `npm run test:shared`。

## 表与字段

| 文件 | 键与字段 |
| --- | --- |
| `realms.json` | `rows` 按境界下标取值。`name` 境界名，`mode` 飞行模式（0 御剑、1 御风、2 遁光），`swords` 飞剑数，`speed` 基础遁速，`boost` 疾遁倍率，`rise` 起飞高度，`ceiling` 相对升限（0 表示境界无升限），`blink` 闪现距离，`blink_spd` 闪现速度。`atk_cd` 出剑间隔，`range` 索敌范围，`dmg` 原始伤害基数，`chain` 连斩次数，`mp` 显示灵力，`mpUnits` 计算用灵力，`volley` 每秒连发剑数，`art` 法相索引，`levelMin/Max` 修为等级区间（含端点）。`speedCaps` 和 `heroSpeedCaps` 各含 `cruise` 和 `sprint` 两档稳态上限。表级 `heroSpeedMin`、`surgeCaps`、`surgeKick`、`airSpeed`、`airSprint` 来自 `Player`。速度单位 m/s，距离 m，间隔 s。 |
| `monsters.json` | `rows` 仅保留涩谷和旧金山的 `ex:city_*`、`ex:sf_*`，`netId` 沿用运行时统一编号。`name/shape/boss/eliteOnly/ranged/flies` 为名字、体型类别和标记，`hpMultiplier/attackMultiplier/size` 为原定义倍率或无量纲体型。`regionLevels` 为等级带起点 1/21/31/41/51，`maps` 按图列出每圈等级范围与 `zone_k` 血攻倍率。实际血攻按等级带、精英和圈层倍率计算，`speedMps` 是基础移速，`hitRadiusM` 和非首领的 `eliteHitRadiusM` 是运行时命中半径增量。表级字段给出 `shapeBase` 的 `hp/attack`、`regionTagBands`、首领血攻基数、精英血攻倍率、全怪攻击倍率和体型常量。此表适用 `RaidManager` 的主干怪物规则。 |
| `damage_params.json` | `constants` 以 `combat_stats.gd` 中的常量名为键。`literals` 记录双向防御权重和怪打玩家的法宝「守」封顶，`barMax` 气血条上限，`levelsPerRealm` 每境等级数。`inputs` 列出公式参数名，`criticalMode` 标明打怪在装备增伤后乘暴击，`gear` 含基础暴击、两件套数值和打怪四件套增伤参数。 |
| `skills.json` | `rows` 的键为目录 ID。`owner` 来源种类与归属，`slot` 为原表零基下标，`key` 为按键或组件 ID，`name` 为显示名，`form` 为 `base` 或 `awake`，`source` 为项目内定义路径。英雄、传承的键为 `<owner>:<slot>[:awake]`，法诀沿用组件 ID，法相剑诀沿用法相与式次下标。目录 ID 供对照，实际传输编码由协议任务定义。 |
| `progression.json` | 等级、境界、分圈、修为曲线与上限取自 Progression。离线相关字段只保留源值，不定义领取资格或计时方式。 |
| `gear.json` | GearDefs 常量全表，含品质、部位、套装、词条和消耗。套装颜色由副本转换成 RGBA 十六进制。 |
| `unlocks.json` | 解锁项、提示、试用标识。解锁次数以未来账号服务为准。 |
| `draw.json` | 启灵候选池（只含已开放的传承）、星钻价格、概率、保底、觉醒每一级要的觉醒碎片（`AWAKEN`），以及喂掉一份换多少熟练度（`COPY_XP`）。只导出规则，不执行抽取或扣星钻。 |
| `economy.json` | `scripts/economy/econ_rules.gd` 的五张表。`ECON` 是信用点价格和上限，`VEHICLES` 是载具售价，`COPIES` 是传承掉落概率、品阶权重和每周上限，`SHARDS` 是觉醒碎片的掉落概率、数量、开放等级和每周线，`VALID_EXIT` 是有效撤离条件。服务端副本在 `src/server/account/economy_rules.ts`，由 `tests/economy.test.ts` 逐项比对。 |
| `raid.json` | `maps` 是涩谷和旧金山的 `make_spec` 和 `rk_rules.fill` 补齐结果。`center` 与北锚碇坐标按 x、z 米记录，事件首领的 `at` 按 x、y、z 米记录。`rules` 取投放密度常量，`search` 含五种搜点的条件及刷新秒数，`items` 按 `upperExclusive` 依次判定分档，`clock` 记录传送阵、裂隙、读条和种子系数。 |
| `boss.json` | 晶渊巨像的血量基数、固定档位、新手系数、阶段比例、部位和界钉独立血量比例、各状态倍率及九档遗藏规则。`hpByRealm` 是 `CS.boss_k` 的通用系数，实际巨像固定取 `tier` 档。`damageByRealm` 是巨像打玩家的系数，超出数组取末项。`extraRounds` 是传承和功法各自的抽取轮数，实际入包件数还受掉落和堆叠影响。 |
| `skill_inline_inventory.json` | `scannedFiles` 按源码路径记录命中数。`rows` 包含项目相对 `file`、从 1 起算的 `line`、`owner`、`skillIds`、`scope`、定位用 `symbol/function` 及 `kind`（命名常量或内联字面量候选）。`slot_candidate` 来自名称约定，可通过 `skillIds` 查技能目录。`kit` 表示只能定位到整套技能或共享脚本。分发、跨模块及无明显名字的常量需要 PF-35 复核。 |

`sources.json` 记录源表、技能定义和扫描实现的 SHA-256（UTF-8，行尾归一为 LF），供开发期发现忘记重导的改动。它不参与握手哈希。新增运行时表要在导出器和 `scripts/check-shared.ts` 同步登记，补齐源文件和黄金用例。

## 黄金用例

- `golden/account.json` 覆盖等级临界、解锁条件、装备、掉落和启灵概率。按输入的 `kind` 分组复算，不写账号。
- `golden/raid.json` 按 `kind` 区分分圈、混合掉落、首领与时钟。两图各三圈取样并检查边界内外各 1 米。旧金山另验桥面和北岸。混合掉落用固定随机种子，先记录两次抽样点并恢复状态，再实调 `raid_items.roll`。首领无模型，调用现役部位和开打血量方法，以过量伤害验证锁血与死亡，不播放演出、不发奖励。
- 时钟用例按秒读入房间时间，复用现有轮换及裂隙开启判定。每图 8 个合成传送阵编号只用来验证轮换，裂隙按左闭右开区间判定。地图实际阵位、搜点、裂隙落点和可通行性需以同版本地图包、真实地形及点表复验。导出器不生成第二份点表。旧大世界 `Data.MOBS` 不参与 `monsters.json`，由 `legacyMobsIncluded=false` 标明。

- `golden/damage.json` 每条记录当前等级、境界、倍率、是否重击和法宝属性。输出原始出手伤害、怪物原始伤害及折条结果、气血差值，以及 `combat_stats.gd` 的打怪、PvP、擂台结果。另走打怪入口，以满血目标、突击四件效果和 0、1 两个固定暴击率检查倍率顺序。PvP 的 `pvpBarAfterGearGuardOnly` 单测法宝「守」换算，组合封顶与连段预算留给后续结算。无防御用持续伤害受击分支保留真实扣血。主角没有防御键（2026-12-23），不再有格挡与护体的用例。
- `golden/speed.json` 对照九段位、普通／英雄表、巡航／疾遁、正常飞行和冲刺各阶段，输出 `baseMps/capMps/ceilingM`。实测入口为 `Player._fly()`，离线固定朝前、无障碍。冲刺起步瞬时倍率另见 `surgeKick`，地图限高和调试覆盖由运行时处理。
- `golden/monsters.json` 每图取三个固定坐标，调用分圈和等级函数，再由真实刷怪入口计算普通／精英属性。跨圈遍历本图种类只验证数值，不代表该物种一定在该圈生成。真实地形和点表归地图包。输出 `hp/attack/speedMps/bodySize/hitRadiusM/elite/realmTag/flies/hpScale/attackScale`。半径为 `RaidMob.hit_radius()` 的额外体型量，小型怪可为 0。体型初始化跳过模型构建，首招冷却和动画相位用固定种子后丢弃。

## 服务端接入

在 `服务端/xiuxian-server/` 同步 `game.manifest.json` 的 `dataVersion` 和 `src/shared/identity.ts` 的 `DATA_VERSION`，执行 `npm run check` 与 `npm test`。快检从 11 张运行时表独立重算版本，检查源文件清单，缺产物或版本不一致即失败。

将 `data_version.txt` 去掉末尾换行后作为握手的 `dataVersion`。技能源码清单与 `golden/` 可供构建检查和一致性测试。使用 `input` 调用 TS 侧规则后比对 `expected`。整数、布尔值和枚举精确比较，浮点误差按字段单位及精度处理。Godot 的 `Vector3` 运算可能产生单精度误差，速度用例应允许这一级误差。

每份 JSON 含 `schemaVersion` 与同一个 `dataVersion`。哈希**只覆盖十一张运行时数据表**（`boss.json`、`damage_params.json`、`draw.json`、`economy.json`、`gear.json`、`monsters.json`、`progression.json`、`raid.json`、`realms.json`、`skills.json`、`unlocks.json`，2026-12-10 联机二次审查 R2-05），按相对路径字典序依次输入 UTF-8 `路径 + LF + 去掉 dataVersion 的规范 JSON + LF`，取 SHA-256 十六进制前 16 位。规范 JSON 递归排序字典键，固定 9 位浮点小数，保留数组次序，使用脚本的 `encode_json()` 排版。文件落盘为 UTF-8 无 BOM、CRLF。需要独立核对哈希时，可对产物字节统一 LF，去掉含 `dataVersion` 的整行，再加路径前缀。这样无需让 Node 重排或重新序列化数值。`golden/` 和 `skill_inline_inventory.json` 不参与哈希：改注释、挪代码行或补黄金用例不会让两端握手拒连；它们也不打进 `server.mjs`，只供构建检查和一致性测试。数值表本身变了才换版本。
