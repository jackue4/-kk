extends Node3D
## 搜打撤玩法管理器（挂在关卡 meadow_level.gd 下，场景是方块世界 block_world.gd）。核心循环：
##   进图 → 探索各区域、打小怪 / 精英 / Boss / 其他修士（AI）→ 捡装备、丹药、材料塞进背包（有格数上限）
##   → 杀怪、吃丹药涨等级、突破境界，去更危险的区域搜更值钱的东西 → 找到「还亮着」的传送阵读条撤离，带走背包里的东西；
##   中途陨落则背包清空。
## 2026-11-20 搜打撤三档改造（物品表 raid_items.gd、局外存档 raid_profile.gd、搜点 raid_search.gd、洞府界面 abode_ui.gd）：
##   · 备战：进图带着洞府里佩戴的法宝（最多 3 件，各有一项被动：攻 / 守 / 识 / 养）和随身丹符；死了法宝、背包全丢，储物戒里的保住
##   · 大境界突破要破境丹：修为到瓶颈时背包 / 储物戒里有对应的丹、洞府灵石够布阵（起劫时扣）才起雷劫；回洞府修炼场也能突破
##   · 搜：地图上固定的陶罐 / 灵药圃 / 坟冢 / 禁制宝库 / 宗门宝罐，站旁边自动读条
##   · 撤：一局 20 分钟（禁地将闭）；古传送阵（每局随机亮 2 座，另有 1 座要献灵石）/ 首领阵（打掉巢穴首领才亮）/
##     第 10 分钟的空间裂隙（只开 2 分钟）/ 破界符（原地起阵、会暴露位置）；第 15 分钟起传送阵一座座熄灭，20 分钟困死在里面
##   · 背包按格算（灵材占 2 格）；满了自动拿不值钱的换值钱的；结算后东西进洞府仓库、灵石能在坊市花
## 区域（raid_data.gd）：草原在中间，北 黄枫谷 / 东 血色禁地 / 南 云梦山 / 西 坠魔谷，越往后区域等级越高。
## 数值（2026-11-20 数值框架，数都在 progression.gd）：
##   · 局内等级 lv / xp 就是存档里的修为（Profile.cult），主角每级生命 +30%、伤害 +20%；每 3 级突破一个大境界
##   · 杀怪不再直接涨修为，攒「心得」（每局有上限）；撤离成功才结算进修为，陨落 / 困死全丢。局内修为只因服丹、渡劫变化
##   · 怪的等级、掉落价值看「地点」（区域 + 深度，按刷新点算），不再随局内时间涨；巢穴首领打掉后那座巢穴空十分钟再来新的
##   · 刷怪导演：每秒攒点数（主角所在处越深越快），隔几秒在主角周围按点数买一拨怪；点数够多时买精英（点数 ×6、生命 ×4、伤害 ×2）
##   · 天道压制：境界高出所在区域时，心得打折（只在本机折算，PvP 不压）。2026-11-23 起不再压伤害（高境界回低区就是割草）
## 2026-11-23 数值重构（对标 Hammer，规格 _tasks/numbers_rework_20261123/numbers_spec.md）：怪的血 / 攻 / 防按「区域境界档」的量级（CS.mob_scale），
##   伤害走 Hammer 的 攻² / (攻 + 3.5·防)：主角打怪 player_dmg_vs、怪打主角 to_player_from 都要知道目标（_target_scale：区域 + 等级的纯函数，木偶两边算的一样）；
##   PvP 另一套（CS.pvp_hit：发出去的是条上点数）；心得按怪的区域档放大（kill_exp / add_insight 都带区域 ri）；瓶颈照 Hammer 结转；修为丹按境界锁
##   · 每隔两三分钟来一次「天地异动」：一头游荡 Boss 找上门；各区域巢穴里另有镇守的 Boss（远处看得见光柱）
## 其他修士（AI，air_foe.gd）：主角周围常驻五六个，自己到处飞、找怪打；红名的见人就动手（同时最多两个围上来），
##   白名的各刷各的，被打了才翻脸。击败后掉储物袋。
## 手机端开销：怪是三次绘制调用的方块、没有骨架和碰撞体；拾取 / 撤离 / 生成都是按距离的简单判断，分摊到 0.4 秒一次。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Mob := preload("res://scripts/raid_mob.gd")
const Pickup := preload("res://scripts/raid_pickup.gd")
const AirFoe := preload("res://scripts/air_foe.gd")
const AllyTeam := preload("res://scripts/ally_team.gd")     # AI 道友的大脑、分配和联机同步（2026-11-20 重做）
const RaidHud := preload("res://scripts/raid_hud.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")
const Tribulation := preload("res://scripts/tribulation.gd")
const YuanyingCine := preload("res://scripts/yuanying_cine.gd")
const Broadcast := preload("res://scripts/realm_broadcast.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Search := preload("res://scripts/raid_search.gd")
const ShenShi := preload("res://scripts/shen_shi.gd")      # 神识：被动探明 + 点小地图主动一扫（2026-11-23）
const Camps := preload("res://scripts/raid_camps.gd")      # 2026-11-21 固定刷怪点（世界的一部分，不再围着人刷）
const Prog := preload("res://scripts/progression.gd")
const InsightFx := preload("res://scripts/insight_fx.gd")
const LootOrb := preload("res://scripts/loot_orb.gd")      # 2026-11-30 拾取光圈（让开一步再飞进身体）
const CS := preload("res://scripts/combat_stats.gd")      # 战斗数值中枢（2026-11-20 夜）
const NumFmt := preload("res://scripts/num_fmt.gd")       # 2026-11-23 大数短写（万 / 亿 / 万亿）
## 2026-11-26 上古传承（_tasks/inherit/DESIGN.md §二 / 三 / 四）：传承中杀怪给熟练经验（player.fruit.gain_exp）、怪 / 修士 / 搜点掉启灵材料和传承碎片
## （kind inh_mat / inh_shard，_take 提前分支直接记账、不占格），结算时 InheritStore.settle：经验全收、材料 / 碎片撤离全收身死留一半
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")      # 2026-12-01 法诀的功法作为大世界掉落（掷 / 拾 / 结算都在那边）
const FjStore := preload("res://scripts/fajue/fj_store.gd")
## 2026-11-25 主干解耦（W2a，_tasks/decouple/CONTRACT.md 第 4 节）：同一个管理器也挂在新两关（ex_level.gd：沙海古墟 / 天工秘所）上跑修仙玩法。
##   世界几何的差别收进 geo：大世界 = raid_geo.gd（原样转调 Data / Prog），新图 = ex/ex_geo.gd（点表、分档、深度）。
##   凡是 `if geo.fixed:` 的分支都是新图专用；大世界走原来的代码（逐字不变）。新图的巢穴首领挂 ExBoss 技能大脑、归属走房主仲裁（net.ex_boss_*），见「新图首领」一节
const RaidGeo := preload("res://scripts/raid_geo.gd")
const ExGeo := preload("res://scripts/ex/ex_geo.gd")
const ExBoss := preload("res://scripts/ex/ex_boss.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const UiStyle_GOLD := Color(0.86, 0.71, 0.40)
## 2026-11-23 AI 修士 / 道友换到新曲线（规格第 12 节）：道友气血 = ALLY_HP_UNITS 个「同级兽一下的名义攻击」（同级被兽打 72 下倒，同以前）；
## 修士 / 道友打怪 = AI_PREY_K × 同级主角一个招式单位的伤害（修士按它自己的区域档量级，道友按主角的等级；道友的大脑再 × DMG_K）
const ALLY_HP_UNITS := 39.6
const AI_PREY_K := 0.6

const BROADCAST_Y := 0.3       # 全屏播报的横幅中线在屏幕高度的几成处（左上角的信息牌下面、画面正中偏上）
const EXTRACT_T := 6.0
const EXTRACT_R := 6.0
const CHEST_T := 1.2
## 撤离方式：读条秒数 / 名字 / 小地图颜色
const EX_KINDS := {
	"gate": {"t": 6.0, "name": "古传送阵", "col": Color(0.4, 0.95, 1.0)},
	"paid": {"t": 6.0, "name": "灵石阵", "col": Color(1.0, 0.82, 0.35)},
	"boss": {"t": 5.0, "name": "镇守阵", "col": Color(1.0, 0.5, 0.4)},
	"rift": {"t": 4.0, "name": "空间裂隙", "col": Color(0.85, 0.55, 1.0)},
	"rune": {"t": 14.0, "name": "破界符阵", "col": Color(1.0, 0.95, 0.6)},
}
## 一局的时间线（秒）：裂隙开启 / 关闭、传送阵开始熄灭、彻底封闭
## 2026-11-20 七点之二 / 三：拆成两个钟——
##   个人时间 run_t（从自己进图算，中途加入的人也有完整的 20 分钟）：只管 RAID_LEN 的倒计时、提示和困死；
##   房间时间 world_t()（全房间共用，net.room_t）：传送阵每 ROT_PERIOD 秒轮换一批，空间裂隙每 RIFT_PERIOD 秒在 RIFT_PHASE 处开 RIFT_LEN 秒。
##   不再有「第 15 分钟起逐个熄阵」（RIFT_AT / DIM_AT / DIM_EVERY 只留着兼容，没人用了）
const RAID_LEN := 1200.0
const RIFT_AT := 600.0
const RIFT_LEN := 120.0
const DIM_AT := 900.0
const DIM_EVERY := 60.0
const ROT_PERIOD := 300.0
const RIFT_PERIOD := 600.0
const RIFT_PHASE := 420.0
const ROT_WARN := 30.0
const GEAR_SLOTS := 3

var level: Node3D            # MeadowLevel（大世界）/ ex_level.gd（新两关）
var geo: RefCounted = null   # 世界几何转接（_ready 里按关卡建：raid_geo.gd / ex/ex_geo.gd）
var map_id := ""             # ex_level 设（新图 desert / lab）；大世界为空
var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var hud: RaidHud
var bag: Array = []
var kills := 0
var running := true
var region := 0
var at_sea := false           # 人在外海上（循环世界里陆地之外的那片海；这时 region 是 0）
var _fixed_layer := ""        # 新图：主角在哪一层（换层时题字、重置压制 / 越档提示）
var _cine_seen: Variant = null   # 已经接上播报的那场结婴演出
var _bc: Node = null             # 等着亮出来的全屏播报
var extract_k := 0.0          # 撤离读条 0~1
var extract_kind := ""        # 正在读条的那座阵是哪种（EX_KINDS）
var search_k := 0.0           # 搜点读条 0~1
var stash_total := 0          # 洞府里的灵石（结算界面显示）
var gear: Array = []          # 佩戴着的法宝（死了全丢）
var ring: Array = []          # 储物戒（死了也保住）
var fx := {"atk": 0.0, "guard": 0.0, "seek": 0.0, "vital": 0.0}   # 法宝被动加起来
var search: Node3D            # raid_search.gd
var shenshi: Node3D           # shen_shi.gd（神识）
var camps: RefCounted         # raid_camps.gd：固定刷怪点；camps.on = false（--spawn-old）是改之前的导演一拨拨围着人刷
var reveal_t := 0.0           # 寻宝符还亮几秒
var pings: Array = []         # 小地图上闪的点：[位置, 种类 0 别人撤离 / 1 裂隙 / 2 宝库破禁, 剩余秒数]
var _need_key := -1           # 卡在瓶颈、缺破境丹时要去的境界
var _rift_on := false
var _dim_n := 0               # 已经熄了几座（2026-11-20 起不再熄阵，留着兼容）
var _solo_t := 0.0            # 单人时的房间时间（联机用 net.room_t）
var _solo_seed := 0           # 单人时的轮换种子（联机用房主的 net.seed_v）
var _rot_k := -1              # 现在是第几轮传送阵
var _warned := {}             # 时间线上已经播过的提示
var _ex_ping_t := 0.0
var _loadout_n := 0
## 一键服丹（2026-11-20）：排好队一颗颗服，每颗在主角头上飘一个数，不合成一个总数
var _eat_q: Array = []
var _eat_t := 0.0
var _float_n := 0               # 飘字错开用的序号
const EAT_GAP := 0.3
## 掉落物不再自动拾取（2026-11-20）：走到 PICK_R 米内，屏幕右侧一件一张小卡片（图标 + 名字，raid_hud.gd），点卡片拾取
const PICK_R := 3.6
const INH_MAGNET_R := 4.2       # 2026-11-27 上古传承：地上的传承材料 / 碎片（图标掉落）走到这么近就自己飞过来记账（不占格、不用点拾取）
const INH_MAGNET_UP := 10.0     # ……水平距离算；人（身体中心）比掉落物高不超过这么多也吸（空战悬空 / 化龙飞着打）
const INH_MAGNET_DOWN := 3.0    # ……人比掉落物低不超过这么多（站在台阶下面）
var near_loot: Array = []       # 离得够近的掉落物（近的在前，最多 3 个）
var lv := 1                   # 局内等级（2026-11-20 起 = 存档里的修为等级，_sync_cult 从 Profile 抄过来）
var xp := 0.0                 # 当前等级已攒的经验（同上）
var run_t := 0.0              # 局内时间（秒）：每个人从自己进图算（联机中途加入也有完整的 20 分钟）
var clears := 0               # 已击败的巢穴首领数（2026-11-20 起只是个计数，不再影响任何数值）
## 2026-11-20 数值框架：心得（局内杀怪攒，撤离成功才化为修为；陨落 / 困死 × Prog.DEATH_KEEP）
var insight := 0.0
var _insight_full := false    # 「心得已满」提示过了
## 2026-11-20 数值框架：主角所在处（0.4 秒更新一次，界面和刷怪导演读）
var here_depth := 0.0         # 深度 0 边缘 → 1 巢穴一带
var here_lv := 1              # 这里的怪几级
## 2026-11-23 数值重构：主角所在处的区域 / 怪的境界档（Prog.mob_tag）。界面的危险色、越档提示、找不到目标时的伤害兜底都读它
var here_ri := 0
var here_tag := 0
var _tag_told := -1           # 进了这一区之后已经按哪一档提示过「境界不足」（换区重置）
## 2026-11-23：最近一次 player_dmg_vs 的「实伤 / 原始伤害」（hud.gd 的连击伤害按它折成和飘字同一个口径）
var dmg_ratio := 1.0
## 2026-11-23：渡劫失败后 60 秒内不自动再起劫（免得接着服丹又被扣一次布阵灵石）；到点了还在瓶颈就照常再起
var _trib_hold := 0.0
var _trib_lv0 := -1           # 渡劫成功、结转进新境界后，等雷劫收场（_end_trib）再按修为变化走一遍（结转可能连升几级 / 直接灌满新境界）
var _carry_told := false      # 「同行道友境界高出此地，心得打折」提示过了
## 2026-11-20 数值框架：天道压制（境界高出所在区域）；只在本机折算心得（2026-11-23 起不再压伤害），不改怪的等级 / 血量
var sup_gap := 0
var _sup_told := 0            # 进了这一区之后已经按几档压制提示过
## 2026-11-20 数值框架：禁地里渡劫要布阵的灵石（Prog.break_cost）：够不够、GM 渡劫免费
var _need_ls := -1            # 破境丹有了、灵石不够时要去的境界（-1 = 没有）
var _trib_free := false       # 这一场是 GM 起的（不收灵石）
var _cave_trib_told := false  # 新图：「洞中引不来雷劫」提示过了（出洞后重置）
## 普通小怪倒下时掉一件东西的几率（2026-11-20 晚：0.55 → 0.2。怪加密以后一局杀得多了一倍，按原来的几率一局要掉上百件，背包才 12 格，
## 满地都是捡不完的东西；精英 / 首领的箱子不变）
const KILL_DROP := 0.2
const LAIR_BACK := 600.0      # 巢穴打空后多少秒（个人局内时间）来新的镇守
const LAIR_SPAWN_R := 200.0   # 走到巢穴多近才刷镇守（要比建别人名下怪的木偶的 220 米小：先看见别人那头，免得各刷一头）

var _rng := RandomNumberGenerator.new()
var _mobs: Array = []            # 里面可能有刚被销毁的，遍历时一律先 is_instance_valid
var _pickups: Array[Node3D] = []
var _bosses: Array = []       # {region, pos, node, state: 0 未生成 / 1 在场 / 2 已击败（巢穴空着）, mark, back: 到这个 run_t 来新的镇守}
var _rivals: Array = []
var _extracts: Array = []     # {pos, active, known, name}
var _tick := 0.0
var _last_hp := 100.0
var _calm_t := 0.0
var _calm_hp := 100.0
var _full_t := 0.0
var _env: Environment
var _sun: DirectionalLight3D
var _mob_root: Node3D
var _boss_near: Node3D = null
## 联机（net.gd）：单机时为 null。怪的同步、互相命中、经验分享、被杀掉箱子都走下面「联机」一节
var net: Node = null
var _nid := 0                   # 我名下的怪的编号
var _puppets := {}              # 主人 id × 100000 + 怪编号 → 别人名下的怪的木偶
var _drops := {}                # 联机：掉落物编号 → 掉落物节点（全房间共享）。编号的计数在 net.drop_n（整个房间不重来）
var _spec := {}                 # 联机：别人的雷劫在我这边的旁观版（玩家编号 → 节点）
var _killer := 0                # 最近打中我的玩家（我要是死了，背包归他）
var _killer_t := -99.0
var _in_trib := false           # 雷劫进行中（已释放的节点和 null 比较为真，不能拿 _trib 判空）
var _trib: Tribulation = null   # 正在渡的雷劫
var _trib_to := -1              # 经验攒满、等着渡劫要去的境界（-1 = 没有）
var _credits := 140.0
## 心得光点（insight_fx.gd）：杀怪那一刻 insight 就记上了（结算只认它）；信息牌显示的是 insight_shown——光点飞到身上才加，跟着一颗颗往上跳
var insight_shown := 0.0
var _ins_fx: Node = null
var _orb_fx: Node = null        # 2026-11-30 拾取光圈（loot_orb.gd）：飞到了才在顶部弹「获得」
var n_spilled := 0              # 自检用：开箱爆出来过几件
## 2026-11-26 上古传承：本局拿到的启灵材料 {shougu / lingjing / guhun: n} 和各阶碎片（不占背包格，结算时按成败入账）
var inh_mats := {}
var inh_shards: Array = [0, 0, 0, 0, 0]      # §十八：局里捡的五阶碎片 [凡, 灵, 玄, 天, 神]
var inh_exp_total := 0          # 本局记上的熟练经验（显示 / 自检；账在 player.fruit.run_exp，结算时取走）
var _inh_fl: Array = []         # 头顶「传承熟练 +N」飘字 [{label, t, v}]
var _inh_warm := 3              # 头几帧把飘字要用的字排一遍
var _wave_t := 2.5
var _elite_t := 25.0             # 离下一只精英还有几秒（spawn_wave）
var _event_t := 120.0
var _rival_t := 1.0
var _feed_t := 4.0
var _names: Array = []
var _allies: Array = []       # AI 队友（匹配不到真人时补位）
var ally_team: AllyTeam = AllyTeam.new()
var _sky_top := Color(0.20, 0.44, 0.86)
var _sky_hor := Color(0.76, 0.87, 0.98)
var _sky_cloud := 0.5
var _bolt_t := 2.0            # 魔渊：下一道闪电还有多久
var _bolt_flash := 0.0
var _mote := Color(1.0, 0.8, 0.35)
var _sun_to := Vector3(0.56, 0.59, 0.58)   # 指向日头的方向（跟着区域渐变）
var _sun_size := 1.0
# 「看得清」的那组参数当前的值（raid_data.gd 的 LOOK，跟着区域渐变）
var _lk_shadow := 0.86
var _lk_fill := Color(0.0, 0.0, 0.0)
var _lk_hs := Color(1.0, 1.0, 1.0)
var _lk_hg := Color(0.84, 0.84, 0.88)
var _lk_expo := 1.05
var _lk_sat := 1.16
var _lk_con := 1.1
var _lk_ao := 1.3
var _lk_rim := 0.0
var _lk_rc := Color(1.0, 1.0, 1.0)
var _lk_vortex := 0.0
var _vortex_dir := Vector3(-0.8, 0.55, 0.0)
## 兼容渲染器（网页 / 手机）里带影子的主光是另起一遍、在 sRGB 空间叠加到画面上的：同样的能量，受光面比桌面亮得多
## （实测一块灰面，环境光 0.5 + 主光 0.5：桌面是 0.50，兼容渲染器是 0.72）。把主光压到这个比例、影子浓度按 _compat_shadow 换算，
## 受光面和影子里的亮度就和桌面对上了（各种朝向下差一成以内）。-1 = 还没查过渲染器；桌面是 1。
const COMPAT_SUN_K := 0.11
var _sun_k := -1.0


func _ready() -> void:
	_rng.randomize()
	FjStore.bag_reset()      # 2026-12-01 法诀：这一趟的功法背包从空开始
	if geo == null:
		geo = ExGeo.new(level, map_id if map_id != "" else str(level.get("map_id"))) if (level as Object).has_method("points") else RaidGeo.new()
	if geo.fixed:
		map_id = str(geo.map_id)
		region = geo.region_of(level.spawn_point())      # 主角这时还没挪到出生点（main 在关卡进树之后才摆），按出生点算
	_env = level.env
	_sun = level.sun
	_mob_root = Node3D.new()
	add_child(_mob_root)
	_names = Data.AI_NAMES.duplicate()
	_names.shuffle()
	# 修为接着存档里的（大厅里一键服丹攒的也算）；存档的等级不在当前境界那三级里就从境界起点算
	_sync_cult()
	insight = 0.0
	insight_shown = 0.0
	_ins_fx = InsightFx.new()
	_ins_fx.name = "InsightFx"
	_ins_fx.mgr = self
	_ins_fx.player = player
	add_child(_ins_fx)
	_orb_fx = LootOrb.new()
	_orb_fx.name = "LootOrb"
	_orb_fx.player = player
	_orb_fx.on_arrive = _on_orb
	add_child(_orb_fx)
	if player.fruit != null and player.fruit.has_method("take_exp"):
		player.fruit.call("take_exp")      # 2026-11-26 上古传承：上一局没走到结算（中途关掉 / 断线）攒下的熟练经验不带进这一局
	_event_t = _rng.randf_range(110.0, 150.0)
	_solo_seed = _rng.randi() & 0x7fffffff
	_setup_pois()
	_update_here(player.global_position)
	if net_on():
		net.enter_world(self)
		## 2026-11-20 数值框架：局内时间各算各的（不再继承房主的 run_t）；巢穴会重生，也不再继承房间里「已打掉」的永久状态（net.cleared）
		# 中途加入：已经被破开的地形（新图的破坏走 Destruct 自己的同步，这两样只在循环大世界上应用）
		if geo.loop and not (net.pending_dug as Dictionary).is_empty():
			level.world.apply_dug(net.pending_dug)
			net.pending_dug = {}
		# 2026-11-20 修：房主在主城那段时间别人斗法炸的坑（要按地形算，到这里才炸；和 meadow_level 的 _flush_blasts 同一个坑形）
		if geo.loop and not (net.pending_blasts as Array).is_empty():
			var ch := {}
			for b: Variant in net.pending_blasts:
				var br := clampf(float((b as Array)[1]), 2.0, 6.0)
				level.world.crater_changes((b as Array)[0], br, br * 0.55, ch)
			if not ch.is_empty():
				level.world.apply_dug(ch)
			net.pending_blasts = []
		# 中途加入：地上现有的掉落物
		for e: Variant in net.pending_drops:
			net_drop(str(e[0]), e[1], e[2], e[3], str(e[4]))
		net.pending_drops = []
	# 备战：佩戴的法宝、随身丹符（直接进背包）、储物戒
	var lo := Profile.begin_raid()
	gear = lo["gear"]
	ring = lo["ring"]
	for it: Dictionary in lo["carry"]:
		bag.append(it)
	_loadout_n = gear.size() + (lo["carry"] as Array).size()
	_recalc_fx()
	stash_total = Profile.lingshi()
	search = Search.new()
	search.name = "Search"
	search.mgr = self
	add_child(search)
	shenshi = ShenShi.new()
	shenshi.name = "ShenShi"
	shenshi.mgr = self
	add_child(shenshi)
	camps = Camps.new(self)
	camps.on = not OS.get_cmdline_user_args().has("--spawn-old") and (not Profile.test_mode() or OS.get_cmdline_user_args().has("--camps"))
	if geo.fixed:
		# 新图：刷怪点用关卡的点表（老导演按扇区找怪池，新图上不成立，恒开刷怪点；自检要压住刷怪就照旧把点数压成负的）
		camps.use_points(geo.camp_points(), map_id)
		camps.on = true
	hud = RaidHud.new()
	hud.font = font
	hud.mgr = self
	hud.touch = mobile
	add_child(hud)
	player.melee.hp = player.melee.HP_MAX
	_last_hp = player.melee.hp
	if geo.fixed:
		var sp0: Vector3 = level.spawn_point()
		region = geo.region_of(sp0)
		_fixed_layer = str(geo.layer_of(sp0))
		hud.title(geo.map_name(), _fixed_sub(sp0), Color(1.0, 0.86, 0.6), "境")
	else:
		hud.title("木兰草原", "暮色草海", (Data.REGIONS[0]["light"] as Color).lerp(Color.WHITE, 0.3))
	if gear.is_empty() and bag.is_empty():
		hud.toast("空手入境：死了也不亏，找到亮着的传送阵才能带走东西", UiStyle_GOLD)
	else:
		var names: Array = []
		for it: Dictionary in gear:
			names.append(str(it["name"]))
		hud.toast("佩戴 %s　随身 %d 件　死了法宝和背包都会丢" % ["、".join(names) if not names.is_empty() else "无", bag.size()], UiStyle_GOLD)
	hud.toast("禁地 20 分钟后封闭，记得撤离", Color(1.0, 0.75, 0.5))
	# 带着满格的修为进来（大厅里服丹服到了瓶颈）：身上有破境丹、灵石够布阵就直接起雷劫，不够就提示
	if _at_cap():
		_bottleneck(player.realm_idx + 1)


## 佩戴的法宝变了：重算被动。announce = 局内换了法宝（2026-11-23 照 Hammer 提示一下战力变化）
func _recalc_fx(announce := false) -> void:
	var pw0 := CS.power(player.realm_idx, lv, fx) if announce else 0.0
	fx = Items.fx_total(gear)
	if announce:
		_power_toast(pw0, CS.power(player.realm_idx, lv, fx))


## 2026-11-23 战力变化的提示（Hammer 的战力面板：升级、突破、换法宝都给一句「战力 A → B」）
func _power_toast(a: float, b: float, prefix := "") -> void:
	if hud == null or absf(b - a) < 0.5:
		return
	hud.toast("%s战力 %s → %s" % [prefix, NumFmt.fmt(a), NumFmt.fmt(b)], Color(1.0, 0.86, 0.5) if b >= a else Color(0.85, 0.8, 0.75))


func _ground(x: float, z: float) -> float:
	return level.ground(x, z)


func _on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, _ground(p.x, p.y), p.y)


## 掉落 / 搜点 / 撤离点 / 储物袋的落脚高：大世界 = 地形（同 _ground，y 不用）；新图 = 地形 + 实心盒子的顶面（y 给脚高 +0.5：楼上 / 塔上的别掉到楼下）
func _floor(x: float, z: float, y := INF) -> float:
	if geo != null and geo.fixed:
		return float(geo.floor_y(x, z, y))
	return _ground(x, z)


## 怪的脚下多高（raid_mob.floor_fn）：大世界照旧只认地形；新图认关卡的实心盒子（台基 / 断墙 / 金字塔台阶 / 楼板），按怪现在的脚高问
## （2026-11-25 T_maps：原来只认地形，刷在台基 / 断墙顶上的怪会沉到地形高度、整个埋在盒子里；两格以内的台阶也是穿过去而不是走上去）
func _mob_floor_fn(m: Node3D) -> Callable:
	if geo == null or not geo.fixed:
		return _ground
	return func(x: float, z: float) -> float:
		var y := m.global_position.y if m.is_inside_tree() else m.position.y
		var f := float(level.call("floor_at", x, z, y + 0.5))
		if f - y > 6.0 and f > float((level.get("world") as Object).call("ceil_at", x, z)) - 1.0:
			return y      # 洞窟隧道边上被挤进岩体那一格：岩体当墙，别一下站到岩顶（洞顶上面）去
		return f


## 统一取怪的 def（老表 + 新图 ex_mobs，见 raid_data.mob_def）
func _mob_def(i: int) -> Dictionary:
	return Data.mob_def(i)


## 新图：pos 处的难度 / 回报倍率（第 3 节，按（图, 层）定）；大世界恒 1
func zone_k(pos: Vector3) -> Dictionary:
	return geo.zone_k(pos)


## 信息牌 / 播报的地名（raid_hud 读）
func where_name() -> String:
	if geo != null and geo.fixed:
		return str(geo.where_name(region, player.global_position))
	return str(Data.REGIONS[clampi(region, 0, Data.REGIONS.size() - 1)]["name"])


## 新图题字的副标题：这一层的名字 + 这里的怪是哪一档
func _fixed_sub(p: Vector3) -> String:
	var ri := int(geo.region_of(p))
	var tg := Prog.mob_tag(ri, _level_in(ri, p))
	var ln := str(geo.layer_name(p))
	var danger := tg > player.realm_idx
	return "%s · %s此地妖兽%s期" % [ln, "凶险 · " if danger else "", Realm.LIST[clampi(tg, 0, Realm.count() - 1)]["name"]]


# ---------- 数值 ----------

## 兼容（main.gd 的自检打印在用）：2026-11-20 起不再有随时间涨的难度系数，返回主角所在处的掉落价值倍数
func coeff() -> float:
	return Prog.value_mult(here_depth)


## 兼容（自检、main.gd 在用）：region 区域「中等深度」处的怪是几级。刷怪一律按刷新点算（level_at / _level_in）
func enemy_level(ri: int) -> int:
	return Prog.mob_level(clampi(ri, 0, 4), 0.5)


## 2026-11-20 数值框架：pos 处的深度（0 边缘 → 1 巢穴一带），区域 ri 要和 pos 对得上
func depth_of(ri: int, pos: Vector3) -> float:
	if geo != null and geo.fixed:
		return float(geo.depth_of(ri, pos))
	return Prog.depth_at(clampi(ri, 0, 4), pos.x, pos.z)


## 2026-11-20 数值框架：区域 ri 里 pos 处刷出来的怪是几级（巢穴首领、游荡首领在这上面另加）
func _level_in(ri: int, pos: Vector3) -> int:
	return Prog.mob_level(clampi(ri, 0, 4), depth_of(ri, pos))


## 2026-11-20 数值框架：pos 处的怪是几级（区域也按 pos 自己算）
func level_at(pos: Vector3) -> int:
	return _level_in(geo.region_of(pos) if geo.fixed else Data.region_at(pos.x, pos.z), pos)


## 2026-11-20 数值框架：主角所在处的深度 / 怪的等级 / 天道压制（0.4 秒一次；进了会被压制的区域提示一次）
func _update_here(p: Vector3) -> void:
	if at_sea:
		here_depth = 0.0
		here_lv = 1
		here_ri = 0
		here_tag = 0
		sup_gap = 0
		return
	here_depth = depth_of(region, p)
	here_lv = Prog.mob_level(region, here_depth)
	here_ri = region
	here_tag = Prog.mob_tag(region, here_lv)
	sup_gap = Prog.suppress_gap(player.realm_idx, region)
	if sup_gap > _sup_told and hud != null:
		_sup_told = sup_gap
		# 2026-11-23：不再压伤害，只剩心得打折
		hud.toast("天道压制：境界高出此地，心得 ×%d%%" % roundi(Prog.SUPPRESS_GAIN * 100.0), Color(0.95, 0.62, 0.45))
	## 2026-11-23 越档提示：这里的妖兽高出自己的境界（新曲线下高一档 ×5，一下就掉满条），往高一档走一次提示一次，换区重置
	if here_tag > player.realm_idx and here_tag > _tag_told and hud != null:
		_tag_told = here_tag
		hud.toast("此地妖兽已是%s期，境界不足，一击即倒" % Realm.LIST[clampi(here_tag, 0, Realm.count() - 1)]["name"], Color(1.0, 0.42, 0.32))


## 天道压制下打怪的伤害倍率：2026-11-23 起停用（Prog.SUPPRESS_DMG 已停用），恒为 1。raid_hud / 自检的老调用还在读
func sup_dmg_k() -> float:
	return 1.0


## 2026-11-23 目标的量级（k = 档内每级的线性增长：CS.HP_K_MOB 血、CS.ATK_K_MOB 攻 / 防）：只由（区域, 等级）定的纯函数——
## 怪（含别人名下的木偶）读 region / lv，AI 修士读 meta 里的 region（spawn_rival 记的）和 lv；每次现算、不缓存。
## 没有目标（别人名下的怪还没建木偶、找不到来源）按主角所在处（here_ri, here_lv）算
func _target_scale(t: Object, k: float) -> float:
	var ri := here_ri
	var tl := here_lv
	if t != null and is_instance_valid(t):
		if t.get_script() == Mob:
			ri = int(t.get("region"))
			tl = int(t.get("lv"))
		else:
			ri = int(t.get_meta("region", here_ri))
			var v: Variant = t.get("lv")
			if v != null:
				tl = int(v)
	return CS.mob_scale(ri, tl, k)


## 主角打出的伤害 → 目标 t 实际扣的血（2026-11-23 Hammer 公式：招式单位 × 攻击 × 法宝攻 × 防御系数，防御按目标的量级）。
## 生成时绑定：m.dmg_in = player_dmg_vs.bind(m)。顺手记下实伤 / 原始（dmg_ratio，连击伤害显示用）
func player_dmg_vs(d: float, t: Object) -> float:
	var r := CS.raid_hit(d, player.realm_idx, lv, float(fx["atk"]), _target_scale(t, CS.ATK_K_MOB))
	if d > 0.0:
		dmg_ratio = r / d
	return r


## 老接口（没有目标的调用）：按同级目标算。2026-11-23 起不再有天道压制的伤害折扣；pvp 参数留着兼容（PvP 走 net_deal_hit 的 CS.pvp_hit）
## 2026-11-20 夜起走 combat_stats.gd（「攻」法宝封顶 +80%）
func player_dmg(d: float, _pvp := false) -> float:
	return CS.raid_hit(d, player.realm_idx, lv, float(fx["atk"]))


## 怪 t 的原始伤害 → 打在主角 100 点血条上的值（2026-11-23：先过主角的防御系数——怪的攻量级越高减得越少；再按主角气血折条、乘「守」）。
## 生成时绑定：m.atk_out = to_player_from.bind(m)
func to_player_from(d: float, t: Object) -> float:
	var v := CS.to_bar(d, lv, float(fx["guard"]), _target_scale(t, CS.ATK_K_MOB))
	# 2026-11-25 W4（W2b 请求）：新图首领单下封顶（ExBoss 在木偶上也写了 meta hit_cap）——别人名下的首领打我走 net_take_hit 到这里，同 extract_manager
	if t != null and is_instance_valid(t) and t.has_meta("hit_cap"):
		v = minf(v, float(t.get_meta("hit_cap")))
	return v


## 老接口（没有来源的调用）：按同级的怪算
func to_player(d: float) -> float:
	return CS.to_bar(d, lv, float(fx["guard"]))


## 杀一只区域 ri 里 mob_lv 级、经验系数 k 的怪折成的心得（main.gd 的 --raid-trib 自检也在用）。
## 2026-11-23：心得的修为单位跟着怪的区域档放大（Prog.insight 带区域，必填）；天道压制按怪所在的区域算（境界高出那里就 × SUPPRESS_GAIN）
func kill_exp(mob_lv: int, k: float, ri: int) -> float:
	return Prog.insight(mob_lv, k, ri) * (Prog.SUPPRESS_GAIN if Prog.suppress_gap(player.realm_idx, ri) > 0 else 1.0)


## 2026-11-23 带人闸（规格 I）：打过这只怪的人里境界最高的 hi 高出该区上限、也高出我 → 我分到的心得 × SUPPRESS_GAIN
## （我自己已经被天道压制的不再叠一次）。返回乘在经验系数上的倍数；第一次打折时提示一句
func _carry_k(hi: int, ri: int) -> float:
	var r := clampi(ri, 0, 4)
	if hi <= Prog.REGION_REALM_MAX[r] or hi <= player.realm_idx or Prog.suppress_gap(player.realm_idx, r) > 0:
		return 1.0
	if not _carry_told and hud != null:
		_carry_told = true
		hud.toast("同行道友境界高出此地，心得 ×%d%%" % roundi(Prog.SUPPRESS_GAIN * 100.0), Color(0.95, 0.62, 0.45))
	return Prog.SUPPRESS_GAIN


## 联机：别的玩家在我这边的木偶（没有 / 已经掉线返回 null）
func _remote(id: int) -> Node3D:
	if net == null or id <= 0:
		return null
	var r: Variant = (net.remotes as Dictionary).get(id)
	if r == null or not is_instance_valid(r):
		return null
	return r as Node3D


## 2026-11-20 数值框架：本局心得的上限（按当前境界；局内渡劫成功后跟着涨）
func insight_cap() -> float:
	return Prog.insight_cap(player.realm_idx)


## 2026-11-20 数值框架：杀了一只 mob_lv 级、经验系数 k 的怪（AI 修士 k = 5）：攒心得（天道压制时打折，到本局上限为止）。返回实际攒上的。
## from = 怪倒下的地方（Vector3.INF = 不放光点、直接记到显示的数上；给了就从那里飞心得光点，见 insight_fx.gd）；kind：0 普通 / 1 精英 / 2 首领、修士
## 2026-11-23：ri = 怪所在的区域（必填：同一个等级在不同区域可能是不同的境界档，心得的修为单位跟着档走）
## 2026-11-26 上古传承：rival = AI 修士（kind 2 但不是首领）；传承中（或虚弱期内）杀的另给传承熟练经验（不受心得上限，见 _inh_gain）。
## inh_k = 怪自己的经验系数（不乘新图心得倍率、不乘带人闸，熟练照 DESIGN §四 round(xp_k × 10)）；< 0 = 跟 k 一样。
## 联机里分到的（net_mob_died：我补过刀 / 队友名下的怪）也算——刷怪点的怪由离得近的人建，主人常常不是打死它的人
func add_insight(mob_lv: int, k: float, from: Vector3, kind: int, ri: int, rival := false, inh_k := -1.0) -> float:
	if not running:
		return 0.0      # 已经结算 / 断线了：这一局的心得不再记，也不放光点
	_inh_gain(inh_k if inh_k >= 0.0 else k, kind == 2 and not rival, ri)
	var cap := insight_cap()
	var got := minf(kill_exp(mob_lv, k, ri), maxf(cap - insight, 0.0))
	insight += got
	if got > 0.0:
		if from.is_finite() and _ins_fx != null and is_instance_valid(_ins_fx):
			_ins_fx.mobile = mobile
			_ins_fx.launch(from, got, kind)
		else:
			insight_arrived(got)
	if insight >= cap - 0.01:
		if not _insight_full:
			_insight_full = true
			hud.toast("心得已满（本局上限）", Color(0.95, 0.8, 0.45))
	else:
		_insight_full = false
	return got


## 心得光点飞到身上了（insight_fx.gd 调）：信息牌上的数加上这一份（不超过真正记上的）
func insight_arrived(v: float) -> void:
	insight_shown = minf(insight_shown + v, insight)


## 每帧：显示的数别比真的多（结算 / 重置后）；没有光点在飞时直接追平（GM / 自检直接改 insight 的情况）
func _sync_shown() -> void:
	if insight_shown > insight:
		insight_shown = insight
	elif insight_shown < insight and (_ins_fx == null or not is_instance_valid(_ins_fx) or int(_ins_fx.pending()) == 0):
		insight_shown = insight


func _realm_of(level: int) -> int:
	return mini(int(floorf(float(level - 1) / float(Data.LV_PER_REALM))), Realm.count() - 1)


## 2026-11-20 数值框架：局内的 lv / xp 照抄存档里的修为（服丹、渡劫、自检都先写存档再抄过来）
func _sync_cult() -> void:
	var cu := Profile.cult(player.realm_idx)
	lv = int(cu[0])
	xp = float(cu[1])


## 直接加修为（2026-11-20 起只给 GM / 自检用：杀怪改攒心得，服丹走 Prog.eat_pill）。写进存档（Prog.profile_add_xp，到瓶颈为止），
## 局内 lv / xp 跟着存档走；到瓶颈时照旧检查能不能渡劫
func add_exp(v: float) -> void:
	var lv0 := lv
	Prog.profile_add_xp(v)
	_sync_cult()
	_cult_changed(lv0)


## 修为变了（服丹 / add_exp）：升了级就冒提示、回点血；到了瓶颈就看能不能渡劫
func _cult_changed(lv0: int) -> void:
	if _at_cap() and not _in_trib and _trib_to < 0:
		_bottleneck(player.realm_idx + 1)
	if lv <= lv0:
		return
	# 2026-11-23 照 Hammer：升级时报战力变化（同一境界里，lv0 → lv）
	hud.toast("修为精进 Lv.%d　战力 %s → %s" % [lv, NumFmt.fmt(CS.power(player.realm_idx, lv0, fx)), NumFmt.fmt(CS.power(player.realm_idx, lv, fx))],
			Color(0.6, 1.0, 0.8))
	Vfx.breakthrough(player.global_position, Color(0.6, 1.0, 0.8), 0.35)
	Sfx.play("ascend", -9.0, 1.4)
	player.melee.hp = minf(player.melee.hp + 20.0, player.melee.HP_MAX)


## 修为到了大境界的瓶颈：身上（背包 / 储物戒）有通往 to 的破境丹、洞府灵石够布阵（Prog.break_cost，起劫时扣）才起雷劫，
## 不够就卡着、等捡到再说（灵石局内涨不了，不够就只能回洞府修炼场突破）。丹在渡劫成功时才服下（失败不浪费）。
func _bottleneck(to: int) -> void:
	var cost := Prog.break_cost(to)
	## 2026-12-03 第一次到瓶颈送一颗筑基丹（放洞府仓库；筑基丹在仓库里也算数，见 _find_key）
	if to == 1 and Prog.gift_first_key():
		hud.toast("初至瓶颈 · 天道降下【筑基丹】一颗（在洞府仓库）", Color(1.0, 0.86, 0.45))
	if _find_key(to).is_empty():
		if _need_key != to:
			_need_key = to
			var where := "禁地里搜得到，坊市也有卖" if Prog.SHOP_KEY.has(to) else "禁地里找，或回丹房用残片合"
			hud.toast("修为已至瓶颈：缺【%s】才能渡劫（%s）" % [Items.KEYS[clampi(to, 1, 7)], where], Color(1.0, 0.6, 0.4))
		return
	_need_key = -1
	if Profile.lingshi() < cost:
		if _need_ls != to:
			_need_ls = to
			# 2026-11-20 修：大数用短写、句子收短（提示栏一行 620 像素，不折行）
			hud.toast("修为已至瓶颈：渡劫要 %s 灵石（现有 %s），攒够了回主城点「渡劫突破」" % [Prog.short_num(float(cost)), Prog.short_num(float(Profile.lingshi()))], Color(1.0, 0.6, 0.4))
		return
	_need_ls = -1
	_trib_to = to
	hud.toast("修为已至瓶颈，%s在身，雷劫将至…（布阵 %s 灵石）" % [Items.KEYS[clampi(to, 1, 7)], Prog.short_num(float(cost))], Color(1.0, 0.86, 0.45))
	## 2026-11-23 本境丹只能在本境界服：身上还有的话提醒一句；修为还没存满就缓几秒再起劫，给人点时间先服下（多的照 Hammer 结转进下一境界）
	var left := _realm_pills_left()
	if left > 0:
		var can_eat := not _xp_full()
		if can_eat:
			_trib_hold = maxf(_trib_hold, 8.0)
		hud.toast("还有 %d 颗%s期丹，突破后不能再服%s" % [left, player.realm["name"], "（雷劫稍后落下，可先服下）" if can_eat else ""],
				Color(1.0, 0.75, 0.45))


## 2026-11-23：背包 / 储物戒里还有几颗本境界的修为丹（突破以后就服不了了；霸主精魄、迁移前没标境界的老丹不算）
func _realm_pills_left() -> int:
	var n := 0
	for list: Array in [bag, ring]:
		for it: Variant in list:
			if it is Dictionary and Items.is_xp_pill(it) and not (it as Dictionary).has("min_realm") \
					and int((it as Dictionary).get("realm", -1)) == player.realm_idx:
				n += 1
	return n


## 背包 / 储物戒里通往 to 的破境丹：{list: 在哪个数组里, i: 下标}；没有为空
## 2026-12-03：筑基丹（to = 1）放在洞府仓库里也算——新人第一道瓶颈，送的那颗就在仓库里，不用回去拿、当场就能渡劫
func _find_key(to: int) -> Dictionary:
	var lists: Array = [bag, ring]
	if to == 1:
		lists.append(Profile.stash())
	for list: Array in lists:
		for i in list.size():
			var it: Dictionary = list[i]
			if str(it.get("kind", "")) == "key" and int(it.get("to", 0)) == to:
				return {"list": list, "i": i}
	return {}


## 渡劫成功：服下那颗破境丹（GM 直接渡劫时身上没有也照样过）
func _eat_key(to: int) -> void:
	var f := _find_key(to)
	if f.is_empty():
		return
	(f["list"] as Array).remove_at(int(f["i"]))


## 2026-11-20 修：局内的背包 / 储物戒是拷贝，存档里的储物戒和 live.carry（中途关游戏会还回来的随身物）还记着带进来的那颗丹；
## 渡劫成功后紧接着 set_cult 存档，要是这时强退，境界升了、丹却还在。这里让存档里通往 to 的丹不多于局内剩下的
## （只删不加：局内捡到的东西照旧要撤离才算数）
func _trim_saved_keys(to: int) -> void:
	var d: Dictionary = Profile.data()
	if d.get("ring") is Array:
		_trim_keys(d["ring"] as Array, _count_keys(ring, to), to)
	var live: Variant = d.get("live")
	if live is Dictionary and (live as Dictionary).get("carry") is Array:
		_trim_keys((live as Dictionary)["carry"] as Array, _count_keys(bag, to), to)


## 2026-11-20 修：局内吃掉的随身丹，也从存档的 live.carry（中途强退会还回来的随身物）里划掉一件——
## 否则吃丹涨的修为一旦被别的存档带进存档（灵石阵、渡劫），强退后丹又回到仓库，等于白吃一颗
func _consume_live(it: Dictionary) -> void:
	var live: Variant = Profile.data().get("live")
	if not (live is Dictionary) or not ((live as Dictionary).get("carry") is Array):
		return
	# 带进来的随身物和背包里的是同一个字典（Profile.begin_raid 交出来的就是 live.carry 里那份），按同一个对象认，局内捡的同名丹不受影响
	var carry: Array = (live as Dictionary)["carry"]
	for i in range(carry.size() - 1, -1, -1):
		if is_same(carry[i], it):
			carry.remove_at(i)
			return


func _count_keys(list: Array, to: int) -> int:
	var n := 0
	for it: Variant in list:
		if it is Dictionary and str((it as Dictionary).get("kind", "")) == "key" and int((it as Dictionary).get("to", 0)) == to:
			n += 1
	return n


func _trim_keys(list: Array, keep: int, to: int) -> void:
	var n := _count_keys(list, to)
	for i in range(list.size() - 1, -1, -1):
		if n <= keep:
			return
		var it: Variant = list[i]
		if it is Dictionary and str((it as Dictionary).get("kind", "")) == "key" and int((it as Dictionary).get("to", 0)) == to:
			list.remove_at(i)
			n -= 1


# ---------- 联机 ----------

func net_on() -> bool:
	return net != null and bool(net.active)


func _exit_tree() -> void:
	if net != null:
		net.leave_world()


## 我名下所有活着的怪：[编号, 种类, 区域, 等级, 精英, 位置, 朝向, 血量比例, 状态, 巢穴]
func net_mob_batch() -> Array:
	var out: Array = []
	var list: Array = _my_mobs()
	for m: Variant in list:
		if not is_instance_valid(m) or m.puppet or not m.is_alive():
			continue
		out.append([m.net_id, int(m.get_meta("def_idx", 0)), m.region, m.lv, m.elite, m.global_position, m.rotation.y,
				m.hp / m.hp_max, int(m.state), int(m.get_meta("lair", -1)), int(m.get_meta("camp", -1))])
	return out


## 别人发来他名下的怪：离我 220 米内的建木偶 / 更新木偶
func net_mob_apply(owner_id: int, batch: Array) -> void:
	var pp := player.global_position
	var fresh := 0
	for e: Array in batch:
		var key := owner_id * 100000 + int(e[0])
		var cd := int(e[10]) if e.size() > 10 else -1
		if cd >= 0 and camps != null:
			camps.saw(owner_id, cd, e[5], float(e[7]), int(e[8]))      # 这个刷怪点有人建着了（不管多远都记）：我不再建；撞车时刚建的那份让出去；记下样子备交接
		var xlair := int(e[9])
		if geo.fixed and xlair >= 0 and not _xb_saw(owner_id, xlair):
			continue      # 新图首领：我这边也有一只真的、我的编号更小——他那边会让出来，不建他的木偶
		var p: Variant = _puppets.get(key)
		if p == null or not is_instance_valid(p):
			var pos: Vector3 = geo.near(e[5], pp)      # 循环世界：换成离我最近的那个像（新图恒等）
			if pos.distance_to(pp) > 220.0:
				continue
			if camps != null and camps.on and (camps.traveling or fresh >= 3) and not (geo.fixed and xlair >= 0):
				continue      # 我在急飞：先不建别人的怪；一批最多新建 3 只，剩下的下一批（0.1 秒后）再建，免得一帧卡住（新图首领不限）
			fresh += 1
			var m := Mob.new()
			m.puppet = true
			m.net_owner = owner_id
			m.net_id = int(e[0])
			m.net_hit = _on_puppet_hit
			m.player = player
			m.def = _mob_def(int(e[1]))
			m.region = int(e[2])
			m.lv = int(e[3])
			m.elite = bool(e[4])
			m.hp_max = 100.0
			m.floor_fn = _mob_floor_fn(m)
			if geo.fixed:
				m.block_fn = Callable(level, "blocked")      # 新图：怪不穿墙（木偶照主人那边一样挡）
			m.position = pos
			if cd >= 0:
				m.set_meta("camp", cd)
			_mob_root.add_child(m)
			_puppets[key] = m
			p = m
			## 2026-11-20 修：巢穴会重生以后，别人刷出来的镇守也要认——我这边打空了（2）也认，木偶记上是哪座巢穴（重生时先找它）
			var lair := int(e[9])
			if lair >= 0 and geo.fixed:
				m.set_meta("lair", lair)
				_xb_puppet(m, lair)
			elif lair >= 0:
				m.set_meta("lair", lair)
				for b: Dictionary in _bosses:
					if int(b["lid"]) == lair and int(b["state"]) != 1 and not _lair_alive(b):
						_adopt_lair(b, m)
		p.net_push(geo.near(e[5], pp), float(e[6]), float(e[7]), int(e[8]))


## 我打在别人的怪的木偶上：换算成伤害发给主人（2026-11-23：防御按木偶自己的区域 / 等级算，和主人那边的本体一样）
func _on_puppet_hit(m: Node3D, info: Dictionary) -> void:
	var d := float(info.get("dmg", 10.0)) if bool(info.get("raw", false)) else player_dmg_vs(float(info.get("dmg", 10.0)), m)
	var heavy: bool = info.get("heavy", false)
	var raw := bool(info.get("raw", false))      # AI 队友替我打的
	Vfx.damage_number(m.center() + Vector3(0.0, 0.6, 0.0), d, Color(1.0, 0.85, 0.5) if heavy else Color.WHITE,
			{"src": "ally" if raw else "me", "key": m.get_instance_id(), "kill": not raw and float(m.hp) - d <= 0.0,
			"frac": 0.0 if bool(m.boss) else d / maxf(float(m.hp_max), 1e-3)})
	net.send_mob_hit(m.net_owner, m.net_id, d, info.get("dir", Vector3.FORWARD) as Vector3, heavy, str(info.get("launch", "")), float(info.get("kb", 3.0)))


## 我名下所有的怪（含巢穴 Boss）
func _my_mobs() -> Array:
	if geo != null and geo.fixed:
		# 新图：首领排最前（别人那边一批最多新建 3 个小怪木偶，首领的木偶先到）；双卫有两只
		var fl: Array = []
		for b: Dictionary in _bosses:
			for k: String in ["node", "node2"]:
				var n: Variant = b.get(k)
				if n != null and is_instance_valid(n) and not bool(n.get("puppet")):
					fl.append(n)
		fl.append_array(_mobs)
		return fl
	var list: Array = _mobs.duplicate()
	for b: Dictionary in _bosses:
		if int(b["state"]) == 1:
			list.append(b["node"])
	return list


## 按（主人, 编号）找怪：我名下的找本体，别人名下的找木偶
func net_find_mob(owner_id: int, nid: int) -> Node3D:
	if owner_id == int(net.my_id):
		for m: Variant in _my_mobs():
			if is_instance_valid(m) and not m.puppet and m.net_id == nid:
				return m
		return null
	var p: Variant = _puppets.get(owner_id * 100000 + nid)
	return p if p != null and is_instance_valid(p) else null


## 我名下的怪各自盯最近的玩家：别的玩家比我近（45 米内）就去追他，打中了把伤害发给他；否则追我
func _retarget_mobs(p: Vector3) -> void:
	for m: Variant in _my_mobs():
		if not is_instance_valid(m) or m.puppet or not m.is_alive():
			continue
		var mp: Vector3 = m.global_position
		var best: Node3D = null
		var bd := mp.distance_to(p) - 4.0      # 差不多远就还是追我，免得来回换
		for id: int in net.remotes.keys():
			var r: Variant = net.remotes[id]
			if not is_instance_valid(r) or not r.is_alive() or (int(r.flags) & 4) != 0:
				continue      # 掉线 / 倒下 / 正在渡劫的不追
			var d: float = r.global_position.distance_to(mp)
			if d < 45.0 and d < bd:
				bd = d
				best = r
		if best != null:
			m.decoy = best
		elif m.decoy != null and is_instance_valid(m.decoy) and m.decoy.has_method("push_state"):
			m.decoy = null


## 别人打了我名下的怪
func net_mob_take(from: int, nid: int, dmg: float, dir: Vector3, heavy: bool, launch: String, kb: float) -> void:
	var m: Variant = net_find_mob(int(net.my_id), nid)
	if m != null and geo.fixed:
		# 新图首领：在战斗区外打的不算（ExBoss.accept_hit，照 extract_manager）
		var br: Variant = m.get("brain")
		var rf := _remote(from)
		if br != null and is_instance_valid(br) and rf != null and (br as Object).has_method("accept_hit") and not bool(br.call("accept_hit", rf.global_position)):
			return
	if m != null:
		m.set_meta("hitter", from)
		# 2026-11-23 带人闸：记下打过它的人里境界最高的（它死了分心得时看，见 _carry_k）
		var rr := _remote(from)
		if rr != null:
			m.set_meta("hi_realm", maxi(int(m.get_meta("hi_realm", -1)), int(rr.get("realm_idx"))))
		m.net_damage(dmg, dir, heavy, launch, kb)


## 别人名下的怪打中了我：dmg 是怪的原始攻击，按我这边算（2026-11-23：怪的攻量级取木偶的区域 / 等级；木偶还没建出来就按我所在处，见 net_take_hit）
func net_mob_attack(owner_id: int, nid: int, dmg: float, heavy: bool, dir: Vector3) -> void:
	net_take_hit(net_find_mob(owner_id, nid), 0, dmg, dir, 22.0 if heavy else 6.0, heavy, "", false)


## 别人广播来的掉落物（也用于中途加入时补上地上现有的）
func net_drop(nid: String, pos: Vector3, item: Dictionary, items: Array, title: String) -> void:
	if _drops.has(nid) and is_instance_valid(_drops[nid]):
		return
	pos = geo.near(pos, player.global_position)
	if items.is_empty():
		_drop_item(pos, item, 0.5, nid)
	else:
		_drop_chest(pos, items, title, nid)


## 地上现有的共享掉落物（房主发给中途加入的人）
func net_drop_list() -> Array:
	var out: Array = []
	for nid: String in _drops.keys():
		var pk: Variant = _drops[nid]
		if is_instance_valid(pk):
			out.append([nid, pk.global_position, pk.item, pk.items, pk.title])
	return out


## 房主判了：nid 归某人。是我 → 进背包（装不下的重新掉在地上）；不管是谁，地上那个都收掉
func net_granted(nid: String, mine: bool) -> void:
	var pk: Variant = _drops.get(nid)
	_drops.erase(nid)
	if pk == null or not is_instance_valid(pk):
		return
	if mine:
		var pos: Vector3 = pk.global_position
		var list: Array = pk.items if pk.is_chest() else [pk.item]
		var spilled := false
		var k := 0
		for it: Dictionary in list:
			# 2026-11-30：房主批下来的也和本机拾取一样，化成光圈飞进身体、到了才弹顶部提示
			if _take(it, true):
				var t := clampi(int(it.get("tier", 0)), 0, 4)
				var at := pos + Vector3(_rng.randf_range(-0.4, 0.4), 0.6 + 0.15 * float(k), _rng.randf_range(-0.4, 0.4))
				if _orb_fx != null and is_instance_valid(_orb_fx):
					_orb_fx.launch(at, _orb_col(it), it, t)
				else:
					_on_orb(it)
				k += 1
			else:
				spilled = true
				_drop_item(pos + Vector3(_rng.randf_range(-1.5, 1.5), 0.0, _rng.randf_range(-1.5, 1.5)), it, 4.0)
		if spilled:
			hud.toast("背包已满，剩下的散在地上", Color(1.0, 0.5, 0.4))
	_pickups.erase(pk)
	pk.queue_free()


## 别人在渡雷劫：在他的木偶头上放一场只有表现的（劫云、化身、每道雷），不接管镜头、不出界面
func net_trib(from: int, puppet: Variant, ev: int, a: int, b: int) -> void:
	match ev:
		0:
			if puppet == null or not is_instance_valid(puppet):
				return
			var t := Tribulation.new()
			t.spectate = true
			t.subject = puppet
			t.player = player
			t.cam = cam
			t.realm_to = clampi(a, 1, 7)
			add_child(t)
			_spec[from] = t
		1:
			var t1: Variant = _spec.get(from)
			if t1 != null and is_instance_valid(t1):
				t1.remote_bolt(a, b)
		2:
			var t2: Variant = _spec.get(from)
			if t2 != null and is_instance_valid(t2):
				t2.remote_finish(a == 1)
			_spec.erase(from)


## 巢穴首领倒了（我打的，或者联机里别人打的）：这座巢穴空 LAIR_BACK 秒（按我自己的局内时间），旁边的镇守阵亮起来。
## 2026-11-20 数值框架：局部、临时——不再有全局「妖兽更凶」的倍率（clears 只是计数）；到时间 _update_bosses 重建标记、重新可刷
## remote = 别人打掉的（net_mob_died）：要是我这边认着的镇守还活着（联机里重复刷出来的另一头，倒的那头木偶已经 net_die 过），
## 就只亮镇守阵、不记空——活着的那头照旧广播、倒了照旧掉巢穴的遗藏和残片（2026-11-20 修）
## 2026-11-25 W2a：参数是巢穴编号 lid（大世界 lid == 区域下标 0..4，联机包不变；新图另走 _xb_* 那一套）
func _lair_cleared(ri: int, remote := false) -> void:
	for b: Dictionary in _bosses:
		if int(b["lid"]) == ri and int(b["state"]) != 2:
			if remote and int(b["state"]) == 1 and _lair_alive(b):
				_light_boss_gate(ri)
				continue
			b["state"] = 2
			b["back"] = run_t + LAIR_BACK
			if is_instance_valid(b["mark"]):
				(b["mark"] as Node3D).queue_free()
			clears += 1
			_light_boss_gate(ri)


## 别人名下的怪死了：木偶播死亡；是巢穴 Boss 就记清；share = 我补过刀或者它的主人是我队友 → 在附近就分心得（2026-11-20 起不再直接给修为）
func net_mob_died(owner_id: int, nid: int, pos: Vector3, mob_lv: int, xp_k: float, lair: int, share: bool) -> void:
	var key := owner_id * 100000 + nid
	var p: Variant = _puppets.get(key)
	var ri := -1
	if p != null and is_instance_valid(p):
		ri = int(p.region)      # 2026-11-23：心得按怪的区域档算——区域在 erase 之前从木偶上取（刷出来的区域，不一定是倒下的地方）
		p.net_die()
	_puppets.erase(key)
	if ri < 0:
		ri = geo.region_of(pos) if geo.fixed else Data.region_at(pos.x, pos.z)      # 没建木偶（离得远 / 急飞时没建）：按倒下的地方
	if lair >= 0 and geo.fixed:
		_xb_gone(lair)
	elif lair >= 0:
		_lair_cleared(lair, true)
	elif lair <= -2 and camps != null:
		camps.on_dead((-2 - lair) / 8, (-2 - lair) % 8, -1.0, false, true)      # 别人名下刷怪点的怪死了：我这边也记上（复活按房间时钟）
	if share and pos.distance_to(player.global_position) < 100.0:
		# 经验系数认种类：首领 14、精英 = 体型系数 × 3（≥ 2.7），普通 ≤ 2.4
		var kind := 2 if xp_k >= 10.0 else (1 if xp_k >= 2.6 else 0)
		# 2026-11-23 带人闸：怪的主人境界高出此地、也高出我 → 我分到的心得打折
		var owner := _remote(owner_id)
		var k := xp_k * (_carry_k(int(owner.get("realm_idx")), ri) if owner != null else 1.0)
		if geo.fixed:
			k *= float(geo.zone_k(pos)["xp"])      # 新图：心得倍率按（图, 层）（第 3 节）
		add_insight(mob_lv, k, pos + Vector3(0.0, 1.0, 0.0), kind, ri, false, xp_k)      # 传承熟练按怪本身的 xp_k
		kills += 1


## 我打中了别的玩家的木偶：换算后发给他（PvP 不受天道压制）。
## 2026-11-23 PvP 另一套平衡数值（CS.pvp_hit）：只看招式单位 + 境界差（每高一境 ×1.08）+ 法宝攻（PvP 封顶 30%），
## 发出去的 dmg 改成「对方气血条上的点数」（受击方只乘守、过封顶，不再走 to_player）。飘字按我打同级怪的口径（CS.pvp_shown）。
## 协议没有版本号：新旧版本别混在一个局域网房间里（旧版发的是实伤，会被当成点数）
func net_deal_hit(puppet: Node3D, peer: int, info: Dictionary) -> void:
	var rv: Variant = puppet.get("realm_idx") if is_instance_valid(puppet) else null
	var their := int(rv) if rv != null else player.realm_idx
	var pts := CS.pvp_hit(float(info.get("dmg", 10.0)), player.realm_idx, their, float(fx["atk"]))
	var i := info.duplicate()
	i["dmg"] = pts
	net.send_hit(peer, i)
	Vfx.damage_number(puppet.center() + Vector3(0.0, 0.9, 0.0), CS.pvp_shown(pts, lv), Color(1.0, 0.85, 0.5) if bool(info.get("heavy", false)) else Color.WHITE)


## 别的玩家打中了我：按我现在的状态走正常的受击结算（地面能格挡弹反、空战能护体瞬身）
func net_take_hit(src: Variant, from: int, dmg: float, dir: Vector3, kb: float, heavy: bool, launch: String, ranged: bool) -> void:
	if _in_trib or not running:
		return
	if player.st == Player.St.AIR and player.air.warned_by(src):
		return      # 对波预警窗口里：他的飞剑先不算（对方那边没法像 AI 一样等我反应，这里补上这段时间）
	var d := 0.0
	if from > 0:
		## 2026-11-23 PvP：dmg 已经是条上的点数（对方 net_deal_hit 按 CS.pvp_hit 算好的），不再走 to_player；
		## 三道封顶按境界差放宽 / 收紧（CS.pvp_cap_k，不然封顶把境界优势吃掉），「守」在封顶之后乘（PvP 封顶 30%）
		var rr := _remote(from)
		var their := int(rr.get("realm_idx")) if rr != null else player.realm_idx
		d = _pvp_clamp(from, dmg, CS.pvp_cap_k(their, player.realm_idx))      # 2026-11-20 夜：真人打真人才封顶（别人名下的怪 from = 0，照常打）
		d = CS.pvp_guard(d, float(fx["guard"]))
		_killer = from
		_killer_t = run_t
	else:
		# 别人名下的怪：dmg 是怪的原始攻击，按怪木偶的量级过我的防御（木偶没建出来时 _target_scale 按我所在处兜底）
		var so: Object = null
		if src != null and is_instance_valid(src):
			so = src
		d = to_player_from(dmg, so)
	var s: Node3D = src if src != null and is_instance_valid(src) else player
	if player.st == Player.St.GROUND:
		# 2026-11-21 QA BUG-04：带上 dir——来源找不到（s = 主角自己）时 player_melee 按它定受击方向，不再去调来源的 blade_tip 报错
		player.melee.receive_attack(s, {"dmg": d, "heavy": heavy, "block_pst": 14.0, "hit_pst": 10.0, "dir": dir})
	elif player.st == Player.St.AIR:
		player.air.receive_attack(s, {"dmg": d, "heavy": heavy or launch != "", "kb": kb, "dir": dir,
				"contact": player.center(), "ranged": ranged, "launch": launch})
	else:
		player.melee.hp = maxf(player.melee.hp - d, 0.0)
		Vfx.hit(player.center(), dir, Color(1.0, 0.5, 0.4), 1.0)
		if player.melee.hp <= 0.0 and not player.dead:
			# QA BUG-04：御剑飞行 / 起飞 / 俯冲中被打死，也走正常的陨落（落回地面、倒地、player_dead 事件）。
			# 以前只扣到 0、不置 dead，靠每帧 hp <= 0 兜底结算，结算那几秒人还能飞来飞去
			player.force_ground()
			player.melee.receive_attack(s, {"dmg": 0.0, "heavy": true, "block_pst": 0.0, "hit_pst": 0.0, "dir": dir})


## PvP 封顶：一下最多 CS.PVP_HIT_CAP；同一个人连着打，先有 PVP_BURST 的余量，之后按每秒 PVP_SUSTAIN 慢慢回（境界差再大，满血打死也要三秒以上）
var _pvp_heat := {}      # peer id -> [上次结算的 run_t, 已经用掉的量]


## 2026-11-23：k = CS.pvp_cap_k(对方境界, 我的境界)，三道封顶（单下 / 余量 / 每秒）一起乘
func _pvp_clamp(from: int, d: float, k := 1.0) -> float:
	var h: Array = _pvp_heat.get(from, [run_t, 0.0])
	var used := maxf(float(h[1]) - (run_t - float(h[0])) * CS.PVP_SUSTAIN * k, 0.0)
	var v := minf(minf(d, CS.PVP_HIT_CAP * k), maxf(CS.PVP_BURST * k - used, 0.0))
	_pvp_heat[from] = [run_t, used + v]
	return v


## 被我打死的玩家留下的储物袋
## 结婴的全屏播报：演出一开始就把横幅建好（全透明，字形先光栅化），等演出整段放完、界面回来之后才亮出来
## （用户要求：播报在结束后再显示，不要在渡劫 / 演出期间出），联机时同时通告全房间。
## 每帧都要查（放在 _process 最前面）：走雷劫的话演出期间 _in_trib 还是真的，后面的逻辑整段跳过
func _watch_cine() -> void:
	var cine: Variant = YuanyingCine.playing
	if cine == null or is_same(cine, _cine_seen):
		return
	_cine_seen = cine
	var where: String = "无涯海" if at_sea else where_name()
	var line := ("%s 于%s凝结元婴 · 天地同贺" % [str(net.my_name), where]) if net_on() else ("%s · 元婴初成 · 天地同贺" % where)
	_bc = Broadcast.make(self, "结婴功成", line, "贺", BROADCAST_Y)
	cine.done.connect(_on_yuanying.bind(line), CONNECT_ONE_SHOT)


## 自己结婴成功、演出放完了（yuanying_cine.gd 发 done）：亮出全屏播报，联机时通告全房间
func _on_yuanying(line: String) -> void:
	if is_instance_valid(_bc):
		_bc.call("play")
	_bc = null
	if net_on():
		net.send_announce("结婴功成", line)


## 房间里别人结婴成功了：屏幕上方亮一条横幅。
## 「§」开头的是借这条通道发的小消息（不显示）：§s 搜点已搜（line = 搜点编号）/ §x 有人在撤离（line = "x,z"）
func net_announce(title_text: String, line: String) -> void:
	if title_text.begins_with("§"):
		_net_small(title_text, line)
		return
	Broadcast.make(self, title_text, line, "贺", BROADCAST_Y).call("play")


func net_send(tag: String, line: String) -> void:
	if net_on():
		net.send_announce(tag, line)


func _net_small(tag: String, line: String) -> void:
	match tag:
		"§s":
			if is_instance_valid(search):
				search.mark_done(int(line))
		"§k":
			if int(line) == _my_net_id():      # 2026-11-25 W4：有人陨落前最后打中他的是我 → 战绩「击败修士」+1（境界页战绩卡）
				Profile.add_stat("pk_kills")
		"§x":
			var xz := line.split(",")
			if xz.size() >= 2:
				var at: Vector3 = geo.near(Vector3(float(xz[0]), 0.0, float(xz[1])), player.global_position)
				at.y = _ground(at.x, at.z)
				ping(at, 0)


func net_loot(pos: Vector3, items: Array, title: String) -> void:
	pos = geo.near(pos, player.global_position)
	_drop_chest(Vector3(pos.x, _floor(pos.x, pos.z, pos.y + 0.5), pos.z), items, title)
	hud.toast("%s 掉落在地" % title, Color(1.0, 0.85, 0.4))


# ---------- 雷劫 ----------

## GM 升境界：直接起一场通往 to 境界的雷劫（不用攒经验、不要破境丹、不收灵石）
func gm_tribulation(to: int) -> void:
	if _in_trib or _trib_to >= 0 or not running:
		return
	_trib_to = to
	_trib_free = true


func trib_active() -> bool:
	return _in_trib and is_instance_valid(_trib)


## 起雷劫：等主角手上没有正在进行的演出（对波 / 大招 / 光遁）再开始；怪和修士定住
func _try_start_trib() -> void:
	if player.ult.active or player.dun_active or (player.st == Player.St.AIR and player.air.in_clash()):
		return
	if geo.fixed and bool(geo.no_trib(player.global_position)):
		# 新图的洞窟 / 地下室：劫云、结婴演出会穿洞顶——缓到出洞再起（破境丹、灵石都还没动）
		if not _cave_trib_told:
			_cave_trib_told = true
			hud.toast("洞中引不来雷劫：出洞之后再渡劫", Color(1.0, 0.8, 0.45))
		return
	_cave_trib_told = false
	## 2026-11-20 数值框架：起劫时扣布阵的灵石（失败不退）；中途花掉了（灵石阵）不够了就不起，回洞府再突破
	if not _trib_free:
		if _find_key(_trib_to).is_empty():
			var to := _trib_to      # 等着起劫的这会儿把破境丹丢了 / 卖了：回到缺丹
			_trib_to = -1
			_bottleneck(to)
			return
		var cost := Prog.break_cost(_trib_to)
		if not Profile.spend(cost):
			_need_ls = _trib_to
			hud.toast("灵石不够布阵（要 %s，洞府 %s），回洞府再突破" % [Prog.short_num(float(cost)), Prog.short_num(float(Profile.lingshi()))], Color(1.0, 0.5, 0.4))
			_trib_to = -1
			return
		stash_total = Profile.lingshi()
		hud.toast("布阵耗去 %s 灵石" % Prog.short_num(float(cost)), Color(1.0, 0.85, 0.4))
	if hud.bag_open():
		hud.toggle_bag()
	if player.st != Player.St.GROUND:
		if player.fruit != null:
			player.fruit.call("end", "respawn")      # 2026-11-26 上古传承：起劫照常结束传承（留冷却 / 虚弱），别当关卡复位清零
		player.force_ground(true)
		player.global_position.y = _floor(player.global_position.x, player.global_position.z, player.global_position.y + 0.5) + 0.05
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	_trib = Tribulation.new()
	_trib.player = player
	_trib.cam = cam
	_trib.realm_to = _trib_to
	_trib.dim_k = 0.3      # 大世界的天色自己会压暗（storm），雷劫那层只再添一点
	if net_on():
		_trib.net_cb = net.send_trib      # 把劫云 / 每道雷转发给旁观的人
	_trib.finished.connect(_on_trib_done)
	add_child(_trib)
	_in_trib = true
	hud.visible = false


func _on_trib_done(ok: bool, perfect: int, total: int) -> void:
	var to := _trib_to
	_trib_to = -1
	_trib_free = false
	if ok:
		var r0 := player.realm_idx
		var pw0 := CS.power(r0, lv, fx)
		## 2026-11-23 照 Hammer 结转：瓶颈那一级之外多攒的修为按 carry_k 换成新境界的单位带过去（GM 直接渡劫、没到瓶颈的是 0）
		var carry := Prog.carry_over(lv, xp, r0)
		xp = 0.0
		## 2026-12-03 越级突破（tribulation.gd 按 LEAP_P 掷的）：多升一层
		var leap := is_instance_valid(_trib) and bool(_trib.leap)
		lv = maxi(lv + 1, to * Data.LV_PER_REALM + 1) + (1 if leap else 0)   # GM 直接渡劫时等级跟到新境界的起点
		player.set_realm(to)     # 自带升阶特效和右侧的毛笔题字
		player.melee.hp = player.melee.HP_MAX
		# 完美挡下的越多，额外的修为越多（加上结转的，可能直接连升几级；新境界也灌满了就在雷劫收场后接着走瓶颈）
		var bonus := Prog.xp_need(lv) * 0.3 * float(perfect) / maxf(float(total), 1.0)
		_trib_lv0 = lv
		var res := Prog.add_xp(lv, 0.0, player.realm_idx, carry + bonus)
		lv = int(res[0])
		xp = float(res[1])
		hud.toast(("越级突破 · 直入%s二层　完美 %d / %d" if leap else "渡劫成功 · %s期　完美 %d / %d") % [player.realm["name"], perfect, total],
				Realm.line_color(player.realm))
		_power_toast(pw0, CS.power(player.realm_idx, lv, fx), "境界突破　")
		_eat_key(to)
		_trim_saved_keys(to)
		_need_key = -1
		_need_ls = -1
		_trib_hold = 0.0
		# 境界马上记进存档（陨落也不掉境界；中途关游戏也不丢）
		Profile.data()["realm"] = maxi(Profile.realm(), player.realm_idx)
		Profile.set_cult(lv, xp)
	else:
		## 2026-11-23：失败只扣瓶颈那一级需求的一半（先扣结转的部分，不再直接覆盖成一半、把结转抹掉；不低于 0）；
		## 60 秒内不自动再起劫（_trib_hold），到点了还在瓶颈就照常再起
		xp = maxf(xp - Prog.xp_need(lv) * 0.5, 0.0)
		Profile.set_cult(lv, xp)      # 2026-11-20：局内修为就是存档里的，倒退也马上记下
		player.melee.hp = maxf(player.melee.hp, 30.0)
		_trib_hold = 60.0
		hud.toast("渡劫失败，修为倒退，60 秒内不能再渡（破境丹还在，布阵灵石不退）", Color(1.0, 0.5, 0.4))


func _end_trib() -> void:
	_trib = null
	_in_trib = false
	_mob_root.process_mode = Node.PROCESS_MODE_INHERIT
	hud.visible = true
	_last_hp = player.melee.hp
	_calm_hp = player.melee.hp
	## 2026-11-23：渡劫成功后结转进来的修为可能连升几级、甚至把新境界也灌满了——雷劫收场了再按修为变化走一遍（升级提示 / 新的瓶颈）
	if _trib_lv0 > 0:
		var lv0 := _trib_lv0
		_trib_lv0 = -1
		if running:
			_cult_changed(lv0)


func exp_ratio() -> float:
	return clampf(xp / maxf(Prog.xp_need(lv), 1.0), 0.0, 1.0)


# ---------- 区域氛围 ----------

## 雾、环境光、主光、天空、空中飘浮物按主角所在位置的区域权重渐变
func _blend_atmosphere(dt: float) -> void:
	var p := player.global_position
	var w := Data.region_weights(p.x, p.z)
	var fog := Color(0, 0, 0)
	var amb := Color(0, 0, 0)
	var sun := Color(0, 0, 0)
	var top := Color(0, 0, 0)
	var hor := Color(0, 0, 0)
	var mote := Color(0, 0, 0)
	var fd := 0.0
	var ae := 0.0
	var se := 0.0
	var skc := 0.0
	var best := 0
	var sto := Vector3.ZERO
	var ssz := 0.0
	var lsh := 0.0
	var lfill := Color(0, 0, 0)
	var lhs := Color(0, 0, 0)
	var lhg := Color(0, 0, 0)
	var lex := 0.0
	var lsa := 0.0
	var lco := 0.0
	var lao := 0.0
	var lrim := 0.0
	var lrc := Color(0, 0, 0)
	var lvx := 0.0
	for i in 5:
		var r: Dictionary = Data.REGIONS[i]
		var k := w[i]
		var lk: Dictionary = Data.LOOK[i]
		lsh += float(lk["shadow"]) * k
		lfill += (lk["fill"] as Color) * k
		lhs += (lk["hemi_s"] as Color) * k
		lhg += (lk["hemi_g"] as Color) * k
		lex += float(lk["expo"]) * k
		lsa += float(lk["sat"]) * k
		lco += float(lk["con"]) * k
		lao += float(lk["ao"]) * k
		lrim += float(lk["rim"]) * k
		lrc += (lk["rim_col"] as Color) * k
		lvx += float(lk["vortex"]) * k
		sto += Data.sun_to(i) * k
		ssz += float(r["sun_size"]) * k
		fog += (r["fog"] as Color) * k
		amb += (r["amb"] as Color) * k
		sun += (r["sun"] as Color) * k
		top += (r["sky_top"] as Color) * k
		hor += (r["sky_hor"] as Color) * k
		mote += (r["mote"] as Color) * k
		fd += float(r["fog_d"]) * k
		ae += float(r["amb_e"]) * k
		se += float(r["sun_e"]) * k
		skc += float(r["sky_cloud"]) * k
		if k > w[best]:
			best = i
	# 坠魔谷越往深处越暗：云阙的晴空 → 魔渊的乌紫
	var sk := Data.storm_k(p.x, p.z)
	if sk > 0.0:
		var sd: Dictionary = Data.STORM
		fog = fog.lerp(sd["fog"], sk)
		amb = amb.lerp(sd["amb"], sk)
		sun = sun.lerp(sd["sun"], sk)
		top = top.lerp(sd["sky_top"], sk)
		hor = hor.lerp(sd["sky_hor"], sk)
		mote = mote.lerp(sd["mote"], sk)
		fd = lerpf(fd, float(sd["fog_d"]), sk)
		ae = lerpf(ae, float(sd["amb_e"]), sk)
		se = lerpf(se, float(sd["sun_e"]), sk)
		skc = lerpf(skc, float(sd["sky_cloud"]), sk)
	# 魔渊里隔几秒一道紫电从云里劈下来（只是景，不伤人）；越往深处越密
	if sk > 0.3 and not trib_active():
		_bolt_t -= dt * sk
		if _bolt_t <= 0.0:
			_bolt_t = _rng.randf_range(1.6, 4.5)
			var ang := cam.yaw + _rng.randf_range(-1.1, 1.1)
			var dist := _rng.randf_range(50.0, 170.0)
			var hit := p + Vector3(-sin(ang), 0.0, -cos(ang)) * dist
			hit.y = _ground(hit.x, hit.z)
			var from := hit + Vector3(_rng.randf_range(-40.0, 40.0), _rng.randf_range(120.0, 170.0), _rng.randf_range(-40.0, 40.0))
			var bc := Color(0.78, 0.5, 1.0)
			Vfx.lightning(from, hit, bc, 0.9, 0.32, 11)
			if _rng.randf() < 0.6:
				Vfx.lightning(from.lerp(hit, 0.45), hit + Vector3(_rng.randf_range(-30.0, 30.0), 0.0, _rng.randf_range(-30.0, 30.0)), bc, 0.5, 0.26, 7)
			_bolt_flash = 1.0
			if dist < 110.0:
				Sfx.play("slam", -16.0 - dist * 0.08, 0.5)
	_bolt_flash = maxf(_bolt_flash - dt * 4.0, 0.0)
	if _bolt_flash > 0.0:
		# 闪一下：天和雾跟着亮
		hor = hor.lerp(Color(0.72, 0.56, 0.95), _bolt_flash * 0.55)
		fog = fog.lerp(Color(0.6, 0.48, 0.82), _bolt_flash * 0.4)
		ae *= 1.0 + 0.5 * _bolt_flash
	var a := 1.0 - exp(-2.2 * dt)
	if _bolt_flash > 0.0:
		a = 1.0 - exp(-30.0 * dt)
	if trib_active():
		# 雷劫：天色压暗、染上劫云的颜色
		var st: float = _trib.storm
		var sc: Color = Tribulation.COLS[_trib.realm_to]
		var dark := Color(sc.r * 0.12, sc.g * 0.12, sc.b * 0.16)
		fog = fog.lerp(dark, st * 0.85)
		top = top.lerp(Color(0.01, 0.01, 0.03), st * 0.9)
		hor = hor.lerp(dark * 1.6, st * 0.8)
		ae *= 1.0 - 0.45 * st
		se *= 1.0 - 0.7 * st
		fd *= 1.0 + 0.6 * st
		lfill *= 1.0 - 0.5 * st
		lvx *= 1.0 - st
		a = 1.0 - exp(-5.0 * dt)
	# 结婴异象：在区域天色之上再压一层乌云 / 白日金光（正在播的那场写在 dark / gold 上）
	var omen := 0.0
	var dawn := 0.0
	var sky_tear := 0.0
	var cine = YuanyingCine.playing
	if cine != null and is_instance_valid(cine):
		omen = cine.dark
		dawn = cine.gold
		sky_tear = cine.tear_k
	if omen > 0.001 or dawn > 0.001:
		var storm := omen * (1.0 - dawn)
		top = top.lerp(Color(0.025, 0.022, 0.02), storm)
		hor = hor.lerp(Color(0.09, 0.07, 0.05), storm * 0.9)
		fog = fog.lerp(Color(0.04, 0.035, 0.03), storm * 0.75)
		ae *= 1.0 - 0.72 * storm
		se *= 1.0 - 0.88 * storm
		fd *= 1.0 + 1.5 * storm
		lfill *= 1.0 - 0.8 * storm
		lex = lerpf(lex, 1.05, maxf(storm, dawn))
		lvx *= 1.0 - maxf(storm, dawn)
		var gold := Color(1.0, 0.76, 0.42)
		top = top.lerp(Color(0.42, 0.68, 0.95), dawn)
		hor = hor.lerp(gold.lightened(0.15), dawn * 0.7)
		sun = sun.lerp(gold, dawn)
		fog = fog.lerp(Color(0.9, 0.82, 0.62), dawn * 0.45)
		ae = lerpf(ae, maxf(ae, 0.8), dawn)
		se = lerpf(se, maxf(se, 1.35), dawn)
	_env.fog_light_color = _env.fog_light_color.lerp(fog, a)
	_env.fog_density = lerpf(_env.fog_density, fd * (1.55 if mobile else 1.3), a)   # 远处层层淡进雾里
	_env.ambient_light_color = _env.ambient_light_color.lerp(amb, a)
	_env.ambient_light_energy = lerpf(_env.ambient_light_energy, ae, a)
	if _sun_k < 0.0:
		_sun_k = COMPAT_SUN_K if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0
		_sun.light_energy *= _sun_k
	_sun.light_color = _sun.light_color.lerp(sun, a)
	_sun.light_energy = lerpf(_sun.light_energy, se * _sun_k, a)
	# 「看得清」的那组参数：影子浓度、曝光 / 饱和 / 对比、地表的补光和半球染色、小怪的轮廓光
	_lk_shadow = lerpf(_lk_shadow, lsh, a)
	_lk_fill = _lk_fill.lerp(lfill, a)
	_lk_hs = _lk_hs.lerp(lhs, a)
	_lk_hg = _lk_hg.lerp(lhg, a)
	_lk_expo = lerpf(_lk_expo, lex, a)
	_lk_sat = lerpf(_lk_sat, lsa, a)
	_lk_con = lerpf(_lk_con, lco, a)
	_lk_ao = lerpf(_lk_ao, lao, a)
	_lk_rim = lerpf(_lk_rim, lrim, a)
	_lk_rc = _lk_rc.lerp(lrc, a)
	_lk_vortex = lerpf(_lk_vortex, lvx, a)
	# 兼容渲染器：影子里剩的那点主光也是在 sRGB 空间加上去的，同样的浓度影子会淡很多，按拟合出来的关系加浓
	_sun.shadow_opacity = _lk_shadow if _sun_k >= 1.0 else 1.0 - minf(1.46 * pow(1.0 - _lk_shadow, 2.18), 1.0)
	_env.tonemap_exposure = _lk_expo
	_env.adjustment_saturation = _lk_sat
	_env.adjustment_contrast = _lk_con
	if _env.ssao_enabled:
		_env.ssao_intensity = _lk_ao
	Mob.look_rim = _lk_rim
	Mob.look_rim_col = _lk_rc
	if level.world != null and level.world.mat != null:
		var wm: ShaderMaterial = level.world.mat
		wm.set_shader_parameter("fill_col", Vector3(_lk_fill.r, _lk_fill.g, _lk_fill.b))
		# 补光从背着日头的那一侧斜上方来：日光照不到的那些面靠它分出明暗
		wm.set_shader_parameter("fill_dir", Vector3(-_sun_to.x, 0.6, -_sun_to.z).normalized())
		# 着色器里这两个要线性值（LOOK 表里按屏幕颜色写的，这里转）
		var hs := _lk_hs.srgb_to_linear()
		var hg := _lk_hg.srgb_to_linear()
		wm.set_shader_parameter("hemi_sky", Vector3(hs.r, hs.g, hs.b))
		wm.set_shader_parameter("hemi_ground", Vector3(hg.r, hg.g, hg.b))
	# 日头：黄枫谷是低低的夕阳、血色禁地是贴着地平线的落日、云梦山是清晨的斜阳……方位和仰角跟着区域慢慢转
	if sto.length_squared() > 0.01:
		_sun_to = _sun_to.lerp(sto.normalized(), a).normalized()
		_sun.basis = Basis.looking_at(-_sun_to, Vector3.UP)
	_sun_size = lerpf(_sun_size, ssz, a)
	_sky_top = _sky_top.lerp(top, a)
	_sky_hor = _sky_hor.lerp(hor, a)
	_mote = _mote.lerp(mote, a)
	var sm := _env.sky.sky_material as ShaderMaterial
	if sm != null:
		sm.set_shader_parameter("top_col", _sky_top)
		sm.set_shader_parameter("hor_col", _sky_hor)
		sm.set_shader_parameter("glow_col", _sun.light_color)
		sm.set_shader_parameter("low_col", _env.fog_light_color.lerp(_sky_hor, 0.35))
		_sky_cloud = lerpf(_sky_cloud, skc, a)
		sm.set_shader_parameter("clouds", _sky_cloud)
		sm.set_shader_parameter("sun_size", _sun_size)
		# 魔气漩涡挂在封印之门上空（坠魔谷的巢穴后面）：从哪儿看都朝着那个方向、仰角三十来度
		var gate_p := Data.near(Vector3(-1090.0, 0.0, 0.0), p)       # 循环世界：取离主角最近的那座
		var gate_dir := Vector3(gate_p.x - p.x, 0.0, gate_p.z - p.z)
		if gate_dir.length() > 40.0:
			_vortex_dir = (gate_dir.normalized() + Vector3.UP * 0.46).normalized()
		sm.set_shader_parameter("vortex", _lk_vortex)
		sm.set_shader_parameter("vortex_dir", _vortex_dir)
		sm.set_shader_parameter("stars", clampf(1.0 - (_sky_top.r + _sky_top.g + _sky_top.b) * 1.6, 0.0, 1.0))
		if sm.shader != null and str(sm.shader.resource_path).ends_with("block_sky.gdshader"):
			sm.set_shader_parameter("omen", omen)
			sm.set_shader_parameter("tear", sky_tear)
			sm.set_shader_parameter("dawn", dawn)
	if level.motes != null:
		level.motes.color = _mote
	# 外海（循环世界里陆地之外的那片海，天色和草原的海一样）单独算一处：出海时题「无涯海」，
	# 不然区域序号会先变成 0，题出来的是「木兰草原」。门槛比区域权重翻过去的地方（海岸外九十米上下）靠里一点，保证先认出是出海了
	var sea_now := Data.land_r(p.x, p.z) > Data.PLAY_R + 60.0
	if best != region or sea_now != at_sea:
		var was_sea := at_sea
		at_sea = sea_now
		region = best
		_sup_told = 0      # 2026-11-20：换了区域，天道压制重新提示一次
		_tag_told = -1     # 2026-11-23：越档提示也重新来
		if sea_now:
			if not was_sea:
				hud.title("无涯海", "一直向前 · 回到天南的另一头", Color(0.6, 0.92, 0.96), "海")
				Sfx.play("ascend", -10.0, 1.2)
		else:
			var r: Dictionary = Data.REGIONS[best]
			## 2026-11-23 危险按境界档判断：这里的妖兽高出自己的境界才算凶险（新曲线下高一档就是 ×5，原来按「区域基础等级高出两级」漏报得多）
			var tg := Prog.mob_tag(best, _level_in(best, p))
			var danger := tg > player.realm_idx
			hud.title(r["name"], "凶险 · 此地妖兽%s期" % Realm.LIST[clampi(tg, 0, Realm.count() - 1)]["name"] if danger else str(r["sub"]).split(" · ")[0],
					Color(1.0, 0.4, 0.3) if danger else (r["light"] as Color).lerp(Color.WHITE, 0.3), "险" if danger else "境")
			Sfx.play("ascend", -10.0, 0.8 if danger else 1.2)


## 新图（geo.own_atmo）：天色归 ex_level，这里只按位置更新所在区域（借用的区域档）；换层 / 换档时题一次字、压制和越档提示重来
func _fixed_region_tick(p: Vector3) -> void:
	at_sea = false
	var ri := int(geo.region_of(p))
	var ln := str(geo.layer_of(p))
	if ri == region and ln == _fixed_layer:
		return
	region = ri
	_fixed_layer = ln
	_sup_told = 0
	_tag_told = -1
	if hud == null:
		return
	var tg := Prog.mob_tag(ri, _level_in(ri, p))
	var danger := tg > player.realm_idx
	hud.title(str(geo.where_name(ri, p)), _fixed_sub(p), Color(1.0, 0.4, 0.3) if danger else Color(1.0, 0.86, 0.6), "险" if danger else "境")
	Sfx.play("ascend", -10.0, 0.8 if danger else 1.2)


# ---------- 地标：Boss 巢穴 / 传送阵 ----------

func _beam(parent: Node3D, col: Color, height: float, width: float) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	for i in 2:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(width, height)
		q.mesh = qm
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		lm.cull_mode = BaseMaterial3D.CULL_DISABLED
		lm.albedo_color = Color(col.r, col.g, col.b, 0.5)
		lm.disable_fog = true
		q.material_override = lm
		q.position.y = height * 0.5
		q.rotation.y = PI * 0.5 * float(i)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(q)
	return root


func _setup_pois() -> void:
	if geo.fixed:
		_setup_fixed_pois()
		return
	var ex: Array = []
	for p: Dictionary in Data.pois():
		var pos := _on_ground(p["pos"])
		var ri: int = p["region"]
		match str(p["kind"]):
			"boss":
				var mark := Node3D.new()
				add_child(mark)
				mark.global_position = pos
				_build_lair(mark, Data.REGIONS[ri]["light"])
				# lid = 巢穴编号（联机 meta「lair」）：大世界一区一座，就是区域下标（联机包不变）
				_bosses.append({"region": ri, "lid": ri, "pos": pos, "node": null, "state": 0, "mark": mark, "back": 0.0})
			"extract":
				ex.append(["%s传送阵" % Data.REGIONS[ri]["name"], pos])
	# 2026-11-20 七点之三：古传送阵不再「每局固定亮两座、后来逐个熄」，改成按房间时间每 ROT_PERIOD 秒轮换一批
	# （_rotate_gates：每轮亮两座 + 一座灵石阵，其余熄着）。先全建成熄着的，下面立刻按当前这一轮点亮
	for k in ex.size():
		_extracts.append({"pos": ex[k][1], "active": false, "known": false, "name": ex[k][0], "base": ex[k][0],
				"kind": "gate", "node": _build_extract(ex[k][1], false, EX_KINDS["gate"]["col"])})
	# 镇守阵：每个巢穴边上一座，打掉巢穴首领才亮
	for b: Dictionary in _bosses:
		var bp: Vector3 = b["pos"]
		var to_c := Vector2(-bp.x, -bp.z).normalized() if Vector2(bp.x, bp.z).length() > 1.0 else Vector2(1.0, 0.0)
		var at := Vector2(bp.x, bp.z) + to_c.rotated(-0.45) * 34.0
		var pos := _on_ground(at)
		_extracts.append({"pos": pos, "active": false, "known": false, "name": "%s镇守阵" % Data.REGIONS[int(b["region"])]["name"],
				"kind": "boss", "region": int(b["region"]), "lair": int(b["lid"]), "node": _build_extract(pos, false, EX_KINDS["boss"]["col"])})
	_rotate_gates(true)


## 新图的地标（点表）：古传送阵 = points("extract")（参与轮换）；每个 points("boss") 一座巢穴（lid = 下标，走近自动刷、挂 ExBoss），
## 旁边一座镇守阵（首领倒了才亮）。巢穴不搭大世界那圈残柱 / 冲天光柱（洞窟里会穿顶，场地本身就是地标）
func _setup_fixed_pois() -> void:
	for g: Dictionary in geo.gates():
		var gp: Vector3 = g["pos"]
		_extracts.append({"pos": gp, "active": false, "known": false, "name": g["name"], "base": g["name"],
				"kind": "gate", "node": _build_extract(gp, false, EX_KINDS["gate"]["col"])})
	for lr: Dictionary in geo.lairs():
		var b := lr.duplicate()
		b["region"] = int(lr["ri"])
		b["node"] = null
		b["node2"] = null
		b["state"] = 0
		b["mark"] = null
		b["back"] = 0.0
		b["owner"] = 0
		b["owner_t"] = -99.0
		b["claim_t"] = -99.0
		b["killer"] = 0
		b["dead_n"] = 0
		_bosses.append(b)
		var bg: Vector3 = geo.boss_gate_at(b)
		_extracts.append({"pos": bg, "active": false, "known": false, "name": "%s镇守阵" % str(b["name"]),
				"kind": "boss", "region": int(b["region"]), "lair": int(b["lid"]), "node": _build_extract(bg, false, EX_KINDS["boss"]["col"])})
	# 钥匙房的门一进图就打开（主干没有钥匙：房里是一座禁制宝库，见 ex_geo.search_points）；本地开，各人都开，不用联网
	for kr: Dictionary in level.call("points", "key_room"):
		level.call("set_door", str(kr["id"]), true)
	_rotate_gates(true)


# ---------- 房间时间：传送阵轮换、空间裂隙（2026-11-20 七点之三） ----------

## 全房间共用的时间（联机 = 房主建房起算的 net.room_t；单人 = 本局自己的）。渡劫时也照走
func world_t() -> float:
	return float(net.room_t) if net_on() else _solo_t


func _room_seed() -> int:
	return int(net.seed_v) if net_on() else _solo_seed


## 离下一次传送阵轮换还有几秒
func rotation_left() -> float:
	return ROT_PERIOD - fmod(world_t(), ROT_PERIOD)


## 按房间时间算这是第几轮，轮次变了就重排：用（种子, 轮次）洗牌，前两座是古传送阵、第三座是灵石阵、其余熄着。
## 谁在什么时候算出来都一样（中途加入的人也一样），不用发消息
func _rotate_gates(force := false) -> void:
	var k := int(floorf(world_t() / ROT_PERIOD))
	if k == _rot_k and not force:
		return
	_rot_k = k
	var gates: Array = []
	for e: Dictionary in _extracts:
		if e.has("base"):
			gates.append(e)
	if gates.is_empty():
		return
	var order := range(gates.size())
	var srng := RandomNumberGenerator.new()
	srng.seed = _room_seed() + 7919 * k
	for i in range(order.size() - 1, 0, -1):
		var j := srng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp
	var lit: Array = []
	var free_n := int(geo.gates_free())      # 大世界 2；新图按 map_def（沙漠 1、研究所 2），再加一座灵石阵
	for i in gates.size():
		var e: Dictionary = gates[i]
		var o := order.find(i)
		var kind := "paid" if o == free_n else "gate"
		var on: bool = o < free_n + 1
		var base := str(e["base"])
		var nm := base if kind == "gate" else "%s灵石阵" % base.trim_suffix("传送阵")
		if bool(e["active"]) != on or str(e["kind"]) != kind:
			# 2026-11-20 修：正站在这座阵里读条的，阵换了种类 / 熄了就从头读（免费阵读到一半变成灵石阵，读满时会悄悄扣灵石）；
			# 探明过的阵变成灵石阵、人又在附近：再报一次要献多少灵石（探明时只报一次）
			if not force and player != null:
				var pp := player.global_position
				var ep: Vector3 = e["pos"]
				var dd := Vector2(pp.x - ep.x, pp.z - ep.z).length()
				if dd < EXTRACT_R and absf(pp.y - ep.y) < 8.0:
					extract_k = 0.0
				if on and kind == "paid" and bool(e["known"]) and dd < 170.0 and hud != null:
					hud.toast("%s：献 %d 灵石（从洞府扣）即可撤离" % [nm, paid_cost()], Color(1.0, 0.85, 0.4))
			e["active"] = on
			e["kind"] = kind
			e["name"] = nm
			if is_instance_valid(e.get("node")):
				(e["node"] as Node3D).queue_free()
			e["node"] = _build_extract(e["pos"], on, EX_KINDS[kind]["col"])
		if on:
			lit.append(nm)
	if not force and hud != null:
		hud.toast("传送阵轮转：%s 亮了" % "、".join(lit), Color(0.4, 0.95, 1.0))


## 撤离点亮 / 灭：换个造型
func _set_extract_active(e: Dictionary, on: bool) -> void:
	if bool(e["active"]) == on:
		return
	e["active"] = on
	if is_instance_valid(e.get("node")):
		(e["node"] as Node3D).queue_free()
	e["node"] = _build_extract(e["pos"], on, EX_KINDS[str(e.get("kind", "gate"))]["col"])


## 巢穴首领倒了：旁边的镇守阵亮起来
## 2026-11-25 W2a：参数是巢穴编号 lid（镇守阵记的 "lair"；大世界 lid == 区域下标）
func _light_boss_gate(ri: int) -> void:
	for e: Dictionary in _extracts:
		if str(e.get("kind", "")) == "boss" and int(e.get("lair", -1)) == ri and not bool(e["active"]):
			if run_t >= RAID_LEN - 1.0:
				return      # 自己的时间到了：不再亮新的
			_set_extract_active(e, true)
			e["known"] = true
			if hud != null:
				hud.toast("%s亮了：可以从这里撤离" % e["name"], Color(1.0, 0.6, 0.45))


func _active_count() -> int:
	var n := 0
	for e: Dictionary in _extracts:
		if bool(e["active"]) and str(e.get("kind", "")) != "rune":
			n += 1
	return n


## Boss 巢穴：一圈残柱，柱顶燃着区域色的火，中间一道冲天光柱（Boss 被击败后熄灭）
func _build_lair(root: Node3D, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fire := SurfaceTool.new()
	fire.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var o := Vector3(cos(a), 0.0, sin(a)) * 22.0
		var h := 9.0 if i % 2 == 0 else 5.5
		Data.add_box(st, Vector3(3.2, 1.0, 3.2), Transform3D(Basis(Vector3.UP, -a), o + Vector3(0, 0.5, 0)), Color(0.36, 0.35, 0.41))
		Data.add_box(st, Vector3(2.2, h, 2.2), Transform3D(Basis(Vector3.UP, -a), o + Vector3(0, h * 0.5 + 1.0, 0)), Color(0.44, 0.43, 0.5))
		Data.add_box(fire, Vector3(1.4, 1.4, 1.4), Transform3D(Basis(Vector3.UP, -a + 0.6), o + Vector3(0, h + 1.9, 0)), col)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mi.material_override = m
	root.add_child(mi)
	var fi := MeshInstance3D.new()
	fi.mesh = fire.commit()
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(col.r * 1.7, col.g * 1.7, col.b * 1.7)
	fi.material_override = fm
	fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fi)
	_beam(root, Color(1.0, 0.22, 0.16), 160.0, 2.6)


## lvl <= 0：按刷新点 pos 的区域 ri + 深度定等级（2026-11-20 数值框架，不再随局内时间涨）
func _spawn_mob(def_idx: int, ri: int, pos: Vector3, elite := false, lvl := -1, hp_k := 1.0) -> Node3D:
	var d: Dictionary = _mob_def(def_idx)
	var is_boss: bool = d.get("boss", false)
	if bool(d.get("elite_only", false)) and not is_boss:
		elite = true      # 新图的凝胶怪只以精英身份出现（ex_mobs 的 elite_only）
	var base: Array = Data.SHAPE_BASE[str(d["shape"])]
	var m := Mob.new()
	m.player = player
	m.def = d
	m.region = ri
	m.lv = lvl if lvl > 0 else _level_in(ri, pos)
	m.elite = elite
	var hp0 := (Data.BOSS_HP if is_boss else float(base[0])) * float(d["hp"])
	var at0 := (Data.BOSS_DMG if is_boss else float(base[1])) * float(d["atk"])
	## 2026-11-23 数值重构：血 / 攻换到新单位（HP_CONV / ATK_CONV：同级兽 4 下死、一下掉 8.7%，同以前）× 区域境界档的量级（CS.mob_scale，档内照旧按深度线性）；
	## 防御不存在怪身上——出手时按（区域, 等级）现算（_target_scale），木偶两边算出来一样。物种、精英、首领的倍数都在公式外面
	m.hp_max = hp0 * CS.HP_CONV * CS.mob_s_hp(ri, m.lv) * (Data.ELITE_HP if elite else 1.0) * hp_k
	m.atk = at0 * Data.MOB_DMG * CS.ATK_CONV * CS.mob_s_atk(ri, m.lv) * (Data.ELITE_DMG if elite else 1.0)
	m.xp_k = 14.0 if is_boss else float(base[3]) * (3.0 if elite else 1.0)
	if geo.fixed:
		## 新图（第 3 节）：难度倍率按（图, 层）乘在老公式外面；心得倍率在倒下时按位置乘（木偶那边同一个公式）；怪不穿墙
		var zk: Dictionary = geo.zone_k(pos)
		m.hp_max *= float(zk["hp"])
		m.atk *= float(zk["atk"])
		m.block_fn = Callable(level, "blocked")
		if not bool(d.get("loot", true)):
			m.xp_k = 0.0      # 首领召唤的小怪（幽冥泣）：不给心得、不掉东西
	m.dmg_in = player_dmg_vs.bind(m)
	m.atk_out = to_player_from.bind(m)
	m.floor_fn = _mob_floor_fn(m)
	m.position = pos
	_nid += 1
	m.net_id = _nid
	m.set_meta("def_idx", def_idx)
	m.died.connect(_on_mob_died)
	_mob_root.add_child(m)
	return m


func _announce_boss(m: Node3D, sub: String) -> void:
	hud.banner("%s  Lv.%d" % [m.display_name, m.lv], sub, Color(1.0, 0.35, 0.25))
	Sfx.play("ascend", -4.0, 0.55)
	cam.add_trauma(0.35)


## 循环世界（raid_data.gd 的 LOOP）：巢穴、传送阵是固定位置的地标，位置一律换成「离主角最近的那个像」——
## 节点跟着挪，表里的 pos 也跟着改，所以首领刷新、撤离判定、小地图这些读 pos 的地方都不用管循环的事。
## 挪的那一下地标离主角有半张图（一千七百多米）远，看不见。
func _reimage(p: Vector3) -> void:
	for b: Dictionary in _bosses:
		var pos: Vector3 = b["pos"]
		var d := Data.near(pos, p) - pos
		if d.length_squared() < 1.0:
			continue
		b["pos"] = pos + d
		if is_instance_valid(b["mark"]):
			(b["mark"] as Node3D).global_position += d
		var n: Variant = b["node"]
		if is_instance_valid(n):
			n.global_position += d
			n.home += d
	for e: Dictionary in _extracts:
		var pos: Vector3 = e["pos"]
		var d := Data.near(pos, p) - pos
		if d.length_squared() < 1.0:
			continue
		e["pos"] = pos + d
		if is_instance_valid(e.get("node")):
			(e["node"] as Node3D).global_position += d


## 巢穴 b 由 n（我自己的首领，或别人名下首领的木偶）镇守着：记成「在场」，标记没了就补上（2026-11-20 修）
func _adopt_lair(b: Dictionary, n: Node3D) -> void:
	b["state"] = 1
	b["node"] = n
	_lair_mark(b)


## 巢穴表里记着的那头首领（我的或木偶）还活着
func _lair_alive(b: Dictionary) -> bool:
	var n: Variant = b["node"]
	return is_instance_valid(n) and bool(n.is_alive())


## 巢穴的标记（打空时拆掉的）补回来
func _lair_mark(b: Dictionary) -> void:
	if is_instance_valid(b["mark"]):
		return
	var pos: Vector3 = b["pos"]
	var mark := Node3D.new()
	add_child(mark)
	mark.global_position = pos
	_build_lair(mark, Data.REGIONS[int(b["region"])]["light"])
	b["mark"] = mark


## 别人名下、镇守巢穴 ri 的首领木偶（活着的）；没有返回 null
func _lair_puppet(ri: int) -> Node3D:
	for p: Variant in _puppets.values():
		if is_instance_valid(p) and int((p as Node3D).get_meta("lair", -1)) == ri and bool(p.is_alive()):
			return p as Node3D
	return null


func _update_bosses(p: Vector3) -> void:
	_boss_near = null
	if geo.fixed:
		_xb_update(p)
		return
	for b: Dictionary in _bosses:
		var pos: Vector3 = b["pos"]
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		## 2026-11-20 数值框架：巢穴打空了十分钟（个人局内时间）：来新的镇守——重建标记、回到「没刷」，走近了照常刷
		if int(b["state"]) == 2 and run_t >= float(b.get("back", 0.0)):
			if _lair_alive(b):
				_adopt_lair(b, b["node"])      # 记空的时候其实还有一头活着（联机里重复刷出的那头）：接着认它，不再刷第二头
			else:
				b["state"] = 0
				b["node"] = null
				_lair_mark(b)
		## 2026-11-20 修：走到 200 米内才刷（别人名下首领的木偶 220 米内就建好了，先看得见他的那头）；附近已有别人的镇守就认它
		if int(b["state"]) == 0 and d < LAIR_SPAWN_R:
			var ri: int = b["region"]
			var pup := _lair_puppet(int(b["lid"]))
			if pup != null:
				_adopt_lair(b, pup)
				continue
			# 巢穴首领：比巢穴那里的怪高两级。2026-11-23：先定档（Prog.lair_tag：正好是要它那片残片的境界）、再把等级夹在档里，
			# 不会 +2 级跨进下一档（草原 3 级、坠魔谷 18 级）；这样首领的档也 = mob_tag(区域, 等级)，木偶两边算的一样
			var m := _spawn_mob(int(Data.REGIONS[ri]["boss"]), ri, pos, false, Prog.boss_level(Prog.lair_tag(ri), _level_in(ri, pos) + 2))
			m.set_meta("lair", int(b["lid"]))
			b["node"] = m
			b["state"] = 1
			_announce_boss(m, "%s 的霸主镇守于此" % Data.REGIONS[ri]["name"])
		elif int(b["state"]) == 1:
			var n: Variant = b["node"]
			if not is_instance_valid(n):
				# 联机：别人刷的那头不见了（他走了）——回到没刷的状态；我自己打空的十分钟还没过就还是空着
				if run_t < float(b.get("back", 0.0)):
					b["state"] = 2
					if is_instance_valid(b["mark"]):
						(b["mark"] as Node3D).queue_free()
				else:
					b["state"] = 0
			elif n.global_position.distance_to(p) < 150.0:
				_boss_near = n
	# 游荡 Boss
	for m: Variant in _mobs:
		if is_instance_valid(m) and m.boss and m.global_position.distance_to(p) < 150.0:
			_boss_near = m


## 天地异动：一头游荡 Boss 在主角附近现身（生命只有巢穴 Boss 的六成）
func boss_event() -> Node3D:
	var p := player.global_position
	var a := _rng.randf() * TAU
	var pos := p + Vector3(cos(a), 0.0, sin(a)) * 42.0
	pos.y = _ground(pos.x, pos.z)
	# 2026-11-20 数值框架：区域、等级按现身的地方算，比那里的怪高一级
	var ri := Data.region_at(pos.x, pos.z)
	# 2026-11-23：档按当地的怪定，等级 +1 但夹在这一档里（不会跨进高一档 ×5，开局那只不再秒炼气）
	var here := _level_in(ri, pos)
	var m := _spawn_mob(int(Data.REGIONS[ri]["boss"]), ri, pos, false, Prog.boss_level(Prog.mob_tag(ri, here), here + 1), 0.6)
	m.roaming = true
	m.set_meta("event", true)
	_mobs.append(m)
	m.alert()
	Vfx.dun_slam(pos, (m.def["cols"] as Array)[2], 1.6)
	_announce_boss(m, "天地异动 · 大妖循着灵气找上门来")
	return m


# ---------- 新图首领（2026-11-25 W2a：照 extract_manager 的首领那一节搬过来，数值换成老公式） ----------
## 每个 points("boss") 一座巢穴（_bosses 里多几个键：lid / id / key2 / pos2 / arena / yr / respawn / node2 / owner …），走近 XB_SPAWN_R 自动刷；
## 刷出来是老公式的 raid_mob（区域档 = 巢穴所在层借用的档，等级 = Prog.boss_level(lair_tag, 当地 +2)，× 难度倍率、× 战斗区人数系数），
## 挂 ExBoss 技能大脑（pts_k = 原始攻击 / atk_pts：技能点数等于 atk_pts 时和一下普通扑击一样重；人数缩放用 players 换成相对量，见 _tasks/decouple/W2b_api.md）。
## 联机：meta「lair」= lid × 2 + 第几只（双卫两只），归属先问房主（net.ex_boss_claim → net_ex_boss_owner），倒下 net.ex_boss_dead 记冷却（房间时钟）；
## 技能画面 net.ex_boss_fx → 木偶的 ExBoss.play_remote。掉落走老巢穴首领那套：_loot + 本档破境丹残片 + 霸主精魄（OVERLORD_P），双卫两只都倒了才掉
const XB_SPAWN_R := 110.0
const XB_NEAR_R := 150.0
const XB_CLAIM_T := 1.5
const XB_OWNER_HOLD := 5.0


func _my_net_id() -> int:
	return int(net.my_id) if net_on() else 1


func _xb_by_lair(lair: int) -> Dictionary:
	if lair < 0:
		return {}
	var i := lair / 2
	for b: Dictionary in _bosses:
		if int(b["lid"]) == i:
			return b
	return {}


func _xb_alive(b: Dictionary) -> bool:
	for k: String in ["node", "node2"]:
		var n: Variant = b.get(k)
		if n != null and is_instance_valid(n) and bool(n.is_alive()):
			return true
	return false


func _xb_mine(b: Dictionary) -> bool:
	for k: String in ["node", "node2"]:
		var n: Variant = b.get(k)
		if n != null and is_instance_valid(n) and bool(n.is_alive()) and not bool(n.get("puppet")):
			return true
	return false


## 别人名下首领的木偶建起来了：记成在场（撞车时我这边的真身收掉，不掉东西、不记击杀）
func _xb_adopt(b: Dictionary, sub: int, n: Node3D) -> void:
	var k := "node2" if sub == 1 else "node"
	var cur: Variant = b.get(k)
	if cur != null and is_instance_valid(cur) and cur != n and not bool(cur.get("puppet")):
		(cur as Node).queue_free()
	b[k] = n
	b["state"] = 1


## net_mob_apply 每条首领都报：记下主人；万一我这边也有一只真的，编号小的留（我更小 → false：不建他的木偶，他那边会让）
func _xb_saw(owner_id: int, lair: int) -> bool:
	var b := _xb_by_lair(lair)
	if b.is_empty():
		return true
	b["owner"] = owner_id
	b["owner_t"] = run_t
	var n: Variant = b.get("node2" if lair % 2 == 1 else "node")
	if n != null and is_instance_valid(n) and not bool(n.get("puppet")):
		if _my_net_id() < owner_id:
			return false
		print("[raid] 新图首领 %s 撞车：%d 号的那只留下，我这只收掉" % [str(b["name"]), owner_id])
	return true


## 首领木偶：挂只播画面的 ExBoss，记成在场
func _xb_puppet(m: Node3D, lair: int) -> void:
	var b := _xb_by_lair(lair)
	if b.is_empty():
		return
	var sub := lair % 2
	var id := str(b["key2"]) if sub == 1 else str(b["id"])
	ExBoss.attach_remote(m, id, b["arena"], {"home": b["pos2"] if sub == 1 else b["pos"], "net": net,
			"night_fn": Callable(level, "is_night"), "y_range": b["yr"]})
	_xb_adopt(b, sub, m)


func _players_in(area: Rect2) -> int:
	var n := 1 if area.has_point(Vector2(player.global_position.x, player.global_position.z)) else 0
	if net_on():
		for r: Variant in net.remotes.values():
			if is_instance_valid(r) and area.has_point(Vector2((r as Node3D).global_position.x, (r as Node3D).global_position.z)):
				n += 1
	return maxi(n, 1)


func _room_count() -> int:
	return int(net.in_world_count()) if net_on() else 1


## 生成一只（双卫的第 sub 只）首领，我当主人
func _xb_spawn(b: Dictionary, sub: int) -> Node3D:
	var id := str(b["key2"]) if sub == 1 else str(b["id"])
	var spawn: Vector3 = b["pos2"] if sub == 1 else b["pos"]
	var arena: Rect2 = b["arena"]
	var n := _players_in(arena)
	var ri := int(b["region"])
	var lvl := Prog.boss_level(Prog.lair_tag(ri), _level_in(ri, spawn) + 2)
	# 老公式算的是一个人时的血量；按战斗区人数 × players_k(n) / players_k(1)，交给 ExBoss 的 players 换成相对量（之后人数变了它自己按比例改）
	var m := _spawn_mob(Data.ex_def(id), ri, spawn, false, lvl, ExMobs.players_k(n) / ExMobs.players_k(1))
	m.set_meta("boss_id", id)
	m.set_meta("lair", int(b["lid"]) * 2 + sub)
	m.set_meta("born", run_t)
	var nid: int = m.net_id
	var atk_pts := maxf(1.0, float(ExMobs.def(id).get("atk_pts", 10.0)))
	var br: Node3D = ExBoss.attach(m, id, arena, {
		"home": spawn, "y_range": b["yr"], "net": net,
		"fx_out": func(kind: String, p: Dictionary) -> void: _send_boss_fx(nid, kind, p),
		"summon_fn": func(sid: String, pos: Vector3, elite: bool) -> Node3D:
			if _mobs.size() >= mob_cap() + 10:
				return null
			var a := _spawn_mob(Data.ex_def(sid), int(geo.region_of(pos)), pos, elite)
			a.set_meta("summoned", true)
			_mobs.append(a)
			a.alert()
			return a,
		"night_fn": Callable(level, "is_night"),
		"room_n_fn": _room_count,
		"pts_k": m.atk / atk_pts,
		"players": n})
	if br != null and br.has_signal("event"):
		br.connect("event", _xb_event.bind(m))
	b["node2" if sub == 1 else "node"] = m
	return m


func _xb_event(kind: String, info: Dictionary, m: Node3D) -> void:
	if hud == null or not is_instance_valid(m):
		return
	match kind:
		"frenzy":
			hud.toast("%s 嗜血狂暴！" % str(info.get("name", m.get("display_name"))), Color(1.0, 0.35, 0.25))
		"transform":
			hud.toast("%s 形态骤变！" % str(info.get("name", m.get("display_name"))), Color(0.85, 0.5, 1.0))


func _send_boss_fx(nid: int, kind: String, p: Dictionary) -> void:
	if net_on() and net.has_method("ex_boss_fx") and (net.players as Dictionary).size() > 1:
		net.call("ex_boss_fx", nid, kind, p)


## 别人名下首领的技能画面（net.gd 的 ex_boss_fx）
func net_ex_boss_fx(from: int, nid: int, kind: String, params: Dictionary) -> void:
	if not geo.fixed:
		return
	var pm := net_find_mob(from, nid)
	if pm == null:
		return
	var br := pm.get_node_or_null("ExBoss")
	if br != null and br.has_method("play_remote"):
		br.call("play_remote", kind, params)


## 生成一只 / 一对首领（我当主人）
func _xb_go(b: Dictionary, why: String) -> void:
	_xb_spawn(b, 0)
	if str(b["key2"]) != "":
		_xb_spawn(b, 1)
		var b0: Variant = (b["node"] as Node).get_node_or_null("ExBoss")
		var b1: Variant = (b["node2"] as Node).get_node_or_null("ExBoss")
		if b0 != null and b1 != null:
			ExBoss.link_duo(b0, b1)
	b["state"] = 1
	b["dead_n"] = 0
	var m: Node3D = b["node"]
	_announce_boss(m, "%s · %s" % [str(b["title"]), why])
	print("[raid] 新图首领 %s（%s）现身：%s Lv.%d 区域档 %d 血 %.0f 攻 %.1f" % [str(b["name"]), str(b["id"]), why, int(m.get("lv")), int(b["region"]),
			float(m.get("hp_max")), float(m.get("atk"))])


## 走近要刷：单机直接刷；联机先问房主，批给我才刷（net_ex_boss_owner）——两个人同时走近也只有一只
func _xb_request(b: Dictionary, why: String) -> void:
	if not net_on() or not net.has_method("ex_boss_claim"):
		_xb_go(b, why)
		return
	var own := int(b["owner"])
	if own != 0 and own != _my_net_id() and run_t - float(b["owner_t"]) < XB_OWNER_HOLD:
		return      # 别人名下刚有这只的消息：等他的木偶
	if run_t - float(b["claim_t"]) < XB_CLAIM_T:
		return
	b["claim_t"] = run_t
	b["why"] = why
	net.call("ex_boss_claim", int(b["lid"]), float(b["respawn"]))


## 房主判了首领 idx（= lid）：owner = 批给谁刷（> 0）；owner = 0 = 还在冷却（dead_t = 倒下的房间时刻）
func net_ex_boss_owner(idx: int, owner: int, dead_t: float) -> void:
	if not geo.fixed:
		return
	for b: Dictionary in _bosses:
		if int(b["lid"]) != idx:
			continue
		if owner <= 0:
			if dead_t > -1.0e8:
				net_ex_boss_dead(0, idx, dead_t, 0)
			return
		b["owner"] = owner
		b["owner_t"] = run_t
		if owner != _my_net_id():
			return
		if _xb_mine(b):
			return      # 已经是我刷的那只（重复批下来的）
		if not running or _xb_alive(b) or run_t - float(b["claim_t"]) > 10.0:
			# 批给我了却不刷（已经结算 / 场上已经有一只）：放手，别让别人一直等我
			if net_on() and net.has_method("ex_boss_release"):
				net.call("ex_boss_release", idx)
			return
		_xb_go(b, str(b.get("why", "有人闯入")))
		return


## 别人名下的首领倒下了（他那边广播的）：记冷却、亮镇守阵
func net_ex_boss_dead(_from: int, idx: int, t: float, killer: int) -> void:
	if not geo.fixed:
		return
	for b: Dictionary in _bosses:
		if int(b["lid"]) != idx:
			continue
		var was := int(b["state"])
		b["state"] = 2
		b["back"] = t + float(b["respawn"])
		b["killer"] = killer
		if was != 2:
			clears += 1
		_light_boss_gate(idx)


## 别人名下的首领（木偶）死了（net_mob_died 的 lair ≥ 0）：先记上冷却，免得这一跳我这边又刷一只（主人随后还会发 ex_boss_dead 带准确的时刻）
func _xb_gone(lair: int) -> void:
	var b := _xb_by_lair(lair)
	if b.is_empty():
		return
	var k := "node2" if lair % 2 == 1 else "node"
	var cur: Variant = b.get(k)
	if cur == null or not is_instance_valid(cur) or bool(cur.get("puppet")):
		b[k] = null
	if not _xb_alive(b):
		b["state"] = 2
		b["back"] = maxf(float(b["back"]), world_t() + float(b["respawn"]))
		_light_boss_gate(int(b["lid"]))


## 我名下的首领（或双卫的一只）倒下：两只都倒了才掉老巢穴首领的遗藏（_loot + 残片 + 霸主精魄），记冷却、广播、亮镇守阵
func _xb_died(m: Node3D, pos: Vector3, dep: float, tag: int, zb: float) -> void:
	var lair := int(m.get_meta("lair", -1))
	var b := _xb_by_lair(lair)
	if b.is_empty():
		return
	b["node2" if lair % 2 == 1 else "node"] = null
	var killer := int(m.get_meta("hitter", _my_net_id()))
	b["dead_n"] = int(b["dead_n"]) + 1
	if str(b["key2"]) != "" and _xb_alive(b):
		hud.toast("%s 倒下，另一只还在！" % str(m.get("display_name")), Color(1.0, 0.7, 0.4))
		return
	var ri := int(b["region"])
	var duo := str(b["key2"]) != ""
	var loot := _loot(ri, 6 if duo else 5, (1.4 if duo else 1.3) + zb, dep, tag)
	loot.append(Items.frag(Prog.frag_to(ri)))      # 巢穴首领的遗藏里另有一片本档的破境丹残片
	loot.append_array(_inh_roll("boss_lair", ri, (1.4 if duo else 1.3) + zb + dep))      # 2026-11-26 上古传承：古魂 ×1 + 碎片 ×2
	loot.append_array(FjWorld.roll(self, "boss", ri, dep, tag))      # 2026-12-01 法诀：首领必掉功法
	var lt := Prog.lair_tag(ri)
	if _rng.randf() < Prog.OVERLORD_P[clampi(lt, 0, Prog.OVERLORD_P.size() - 1)]:
		loot.append(Items.overlord(lt))
	_drop_chest(pos, loot, "%s 的遗藏" % str(b["name"]))
	var now := world_t()
	b["state"] = 2
	b["back"] = now + float(b["respawn"])
	b["killer"] = killer
	clears += 1
	_light_boss_gate(int(b["lid"]))
	if net_on() and net.has_method("ex_boss_dead"):
		net.call("ex_boss_dead", int(b["lid"]), now, killer)
	hud.banner("击败 %s" % str(b["name"]), "遗藏已现，速取　约 %d 分钟后会有新的镇守" % int(ceilf(float(b["respawn"]) / 60.0)), Color(1.0, 0.85, 0.4))
	print("[raid] 新图首领 %s 倒下：遗藏 %d 件，%d 秒后重生" % [str(b["name"]), loot.size(), int(b["respawn"])])


## 0.4 秒一次：冷却到了回到未刷；走近了要刷；主人走了 / 木偶没了回到未刷；近处的交给界面
func _xb_update(p: Vector3) -> void:
	var now := world_t()
	for b: Dictionary in _bosses:
		var st := int(b["state"])
		if st == 2 and now >= float(b["back"]):
			b["state"] = 0
			st = 0
		var pos: Vector3 = b["pos"]
		var d := pos.distance_to(p)
		if st == 0 and d < XB_SPAWN_R and not _xb_alive(b) and running:
			_xb_request(b, "有人闯入")
		elif st == 1 and not _xb_alive(b):
			b["state"] = 0 if now >= float(b["back"]) else 2
		if _xb_alive(b) and d < XB_NEAR_R:
			var n0: Variant = b["node"]
			_boss_near = n0 if n0 != null and is_instance_valid(n0) and bool(n0.is_alive()) else b["node2"]


# ---------- 刷怪导演 ----------

## 同时在场的怪（跟着人刷的那部分；搜点的守卫另算，可以再多 3 只）。2026-11-20 这一天调过三次：
##   上午 9 / 13 → 6 / 8（用户说 AI 太强、老围着人，我把数量、距离、主动性一起收了）
##   下午另一个会话因为搜点自带守卫，又把一拨的间隔拉到 9 ~ 15 秒
##   傍晚用户反馈「怪物布局有点稀疏，太少了」→ 数量调回 9 / 13，间隔调回几秒一拨；
##   「不围着人、不太强」那一半保留：一小群一小群散在远近不同的地方、多数不主动扑过来、数值没动
##   晚上用户又说「怪还是太稀疏，打得不爽」，实测（raid_pace_test.gd）40 米内平均只有 1.4 ~ 2.5 只，杀一只就得再飞三五十米找下一只
##   → 15 / 22，一拨小怪 3 ~ 5 只、近处那圈挪到 28 ~ 50 米，导演点数涨得快一倍。仍然只有两成一出来就扑。
##   联机时身边 160 米内有 n 个真人（各自有导演、名下的怪大家都看得见打得着）：每人只刷 1/(n+1)，凑在一起的一群人身边总数还是一个人的量
##   （三开自检实测：按 1/(1+0.6n) 分时三个人凑一块，每人眼前四五十只，太挤）
const MOB_CAP := 22
## 2026-11-20 夜：用户要手机端的怪再多一点 → 15 → 20（实测每只怪手机档渲染 + 逻辑约 0.05 ms，见 raid_pace_test.gd 的 --pace-perf）
const MOB_CAP_MOBILE := 20


var cap_override := -1   # 只给节奏探针用（raid_pace_test.gd 的 --pace-cap=N：同一份代码量改前 / 改后的上限）


func mob_cap() -> int:
	var base := cap_override if cap_override > 0 else (MOB_CAP_MOBILE if mobile else MOB_CAP)
	if _near_mates <= 0:
		return base
	return maxi(roundi(float(base) / (1.0 + float(_near_mates))), 5)


var _near_mates := 0      # 身边 160 米内的其他真人（_director 里 0.4 秒数一次）


func _count_near_mates(p: Vector3) -> int:
	if not net_on():
		return 0
	var n := 0
	for id: int in net.remotes.keys():
		var r: Variant = net.remotes[id]
		if is_instance_valid(r) and (r as Node3D).global_position.distance_to(p) < 160.0:
			n += 1
	return n


## 联机时身边来了人、我的上限变小了：每 0.4 秒收走一只 90 米外还没发现人的普通怪（精英、首领不动），一群人凑一块以后十来秒就降到一个人的量
func _trim_far(p: Vector3) -> void:
	var far: Variant = null
	var fd := 90.0
	for m: Variant in _mobs:
		if not is_instance_valid(m) or m.boss or m.elite or m.state != Mob.S.IDLE or m.has_meta("camp"):
			continue
		var d: float = m.global_position.distance_to(p)
		if d > fd:
			fd = d
			far = m
	if far != null:
		_mobs.erase(far)
		far.queue_free()


func _director(p: Vector3) -> void:
	var hold := _credits < -1000.0 or _wave_t > 900.0      # 自检压着导演（点数压成负的 / 波次计时拉满）：下面会改写 _wave_t，先读
	var cap := mob_cap()
	var i := _mobs.size() - 1
	while i >= 0:
		var m: Variant = _mobs[i]
		if not is_instance_valid(m):
			_mobs.remove_at(i)
		elif not m.has_meta("camp") and m.global_position.distance_to(p) > (260.0 if m.boss else 150.0) and (m.state == Mob.S.IDLE or m.state == Mob.S.CHASE):
			m.queue_free()
			_mobs.remove_at(i)
		i -= 1
	if net_on() and not net.remotes.is_empty():
		_retarget_mobs(p)
	_near_mates = _count_near_mates(p)
	cap = mob_cap()
	if _mobs.size() > cap + 2:
		_trim_far(p)
	# 2026-11-20 数值框架：攒点数的快慢看主角所在处的深度（原来随局内时间涨）；晚上加密度：2.2 → 4.4，存顶 280 → 420
	_credits = minf(_credits + 4.4 * (1.0 + 0.4 * (1.0 + here_depth)) * 0.4, 420.0)
	_wave_t -= 0.4
	_elite_t -= 0.4
	if _mobs.size() <= cap / 3:
		_wave_t = minf(_wave_t, 1.0)      # 周围快空了（清完了 / 飞远了）：马上补
	_event_t -= 0.4
	if _event_t <= 0.0 and _boss_near == null and not geo.fixed and Data.land_r(p.x, p.z) < Data.PLAY_R:      # 外海上不来游荡首领（新图没有「天地异动」：首领都在巢穴里）
		_event_t = _rng.randf_range(240.0, 360.0)
		boss_event()
	if camps != null and camps.on:
		# 固定刷怪点（raid_camps.gd）：走近了把点上活着的怪建出来，急飞时不建；自检把点数压成负的 / 波次计时拉满 = 不要刷怪
		camps.tick(p, hold)
		return
	if _wave_t > 0.0 or _mobs.size() >= cap or Data.land_r(p.x, p.z) > Data.PLAY_R:      # 外海上不刷怪
		return
	# 没到上限的六成时两三秒一拨、尽快把周围铺起来；之后慢慢补（点数够不够另算）
	_wave_t = _rng.randf_range(2.0, 3.5) if _mobs.size() < cap * 6 / 10 else _rng.randf_range(4.0, 7.0)
	spawn_wave(p)


## 搜点的守卫：在 pos 周围 8~14 米刷 n 只该区域的怪（不花导演点数，可以超过同屏上限一点）；alert = 一出来就扑向主角
func spawn_guards(pos: Vector3, ri: int, n: int, elite: bool, alert: bool) -> void:
	if _mobs.size() >= mob_cap() + 3:
		return
	if geo.fixed:
		_spawn_guards_fixed(pos, ri, n, elite, alert)
		return
	var pool: Array = Data.REGIONS[ri]["mobs"]
	for i in n:
		var a := _rng.randf() * TAU
		var q := pos + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(8.0, 14.0)
		q.y = _ground(q.x, q.z)
		var m := _spawn_mob(int(pool[_rng.randi() % pool.size()]), ri, q, elite and i == 0)
		m.home = pos
		_mobs.append(m)
		Vfx.takeoff_burst(q, (m.def["cols"] as Array)[2], 1.2 if elite and i == 0 else 0.7)
		if alert:
			m.alert()
	if elite:
		hud.toast("精英守卫现身", Color(1.0, 0.7, 0.3))


## 新图的搜点守卫：本图的怪（ex_mobs 的刷怪池），落点问关卡（同一层、不进墙）
func _spawn_guards_fixed(pos: Vector3, ri: int, n: int, elite: bool, alert: bool) -> void:
	var pool: Array = geo.mob_pool(pos)
	var made := 0
	for i in n:
		var q: Vector3 = geo.spot_near(pos, 6.0, 12.0, _rng)
		if not q.is_finite():
			continue
		var m := _spawn_mob(int(pool[_rng.randi() % pool.size()]), ri, q, elite and made == 0)
		m.home = pos
		_mobs.append(m)
		made += 1
		Vfx.takeoff_burst(q, (m.def["cols"] as Array)[2], 1.2 if elite and made == 1 else 0.7)
		if alert:
			m.alert()
	if elite and made > 0:
		hud.toast("精英守卫现身", Color(1.0, 0.7, 0.3))


## 花点数在 p 周围买一拨怪；返回买了几只
func spawn_wave(p: Vector3) -> int:
	# 一拨 = 一小群，落在随机方向上的一个点周围。六成在近处（28 ~ 50 米，都在它们发现人的 26 米之外），
	# 四成在远处（50 ~ 90 米）：放眼望去远近都有，不是只有身边那一圈
	var a := _rng.randf() * TAU
	var dist := _rng.randf_range(28.0, 50.0) if _rng.randf() < 0.6 else _rng.randf_range(50.0, 90.0)
	var centre := p + Vector3(cos(a), 0.0, sin(a)) * dist
	# 2026-11-20 数值框架：刷哪个区域的怪、几级，按刷新点算（不按主角站的地方：边界上不会刷出隔壁区域的怪）
	var src := centre if Data.land_r(centre.x, centre.z) < Data.PLAY_R else p      # 刷新点落到海边外面了：还按主角那里算
	var ri := Data.region_at(src.x, src.z)
	var pool: Array = Data.REGIONS[ri]["mobs"]
	var idx: int = pool[_rng.randi() % pool.size()]
	var cost: float = Data.SHAPE_BASE[str(Data.MOBS[idx]["shape"])][2]
	# 精英：2026-11-20 晚改成按时间来（40 ~ 70 秒一只，带两只随从）。原来是每拨 22% 的几率、要攒够 6 倍点数，
	# 怪加密以后点数总被一拨拨小怪花光，实测精英只剩击杀的 1%
	var elite := _elite_t <= 0.0 and _credits >= cost * 3.0
	if elite:
		_elite_t = _rng.randf_range(40.0, 70.0)
		cost *= 3.0
	var n := 0
	# 一拨几只（2026-11-20 晚加密度）：小怪 3 ~ 5 只一群，巨汉 1 ~ 2 只；精英单独一只，身边再跟两只同区域的小怪
	var big := str(Data.MOBS[idx]["shape"]) == "brute"
	var want := 1 if elite else (_rng.randi_range(1, 2) if big else _rng.randi_range(3, 5))
	while _credits >= cost and _mobs.size() < mob_cap() and n < want:
		var aa := _rng.randf() * TAU
		var pos := centre + Vector3(cos(aa), 0.0, sin(aa)) * _rng.randf_range(2.0, 4.0 + 1.2 * float(want))
		pos.y = _ground(pos.x, pos.z)
		var m := _spawn_mob(idx, ri, pos, elite)
		_mobs.append(m)
		_credits -= cost
		n += 1
		Vfx.takeoff_burst(pos, (m.def["cols"] as Array)[2], 0.7 if not elite else 1.3)
		if _rng.randf() < (0.5 if elite else 0.2):
			m.alert()      # 少数一出来就扑过来，其余的在原地转悠，等人走近
	if elite and n > 0:
		# 精英的随从：两只小怪（不扣点数、不超上限太多）
		var small: Array = (Data.REGIONS[ri]["mobs"] as Array).filter(func(j: int) -> bool: return str(Data.MOBS[j]["shape"]) != "brute")
		if not small.is_empty():
			for i in 2:
				if _mobs.size() >= mob_cap() + 2:
					break
				var aa := _rng.randf() * TAU
				var pos := centre + Vector3(cos(aa), 0.0, sin(aa)) * _rng.randf_range(3.0, 6.0)
				pos.y = _ground(pos.x, pos.z)
				var f := _spawn_mob(int(small[_rng.randi() % small.size()]), ri, pos)
				_mobs.append(f)
				n += 1
		hud.toast("精英 %s 出现了" % Data.MOBS[idx]["name"], Color(1.0, 0.7, 0.3))
	return n


func _on_mob_died(m: Node3D) -> void:
	var cd := int(m.get_meta("camp", -1))
	if cd >= 0 and camps != null:
		camps.on_dead(cd / 8, cd % 8, -1.0, m.slain_by_rival)
	if net_on():
		net.send_mob_dead(m.net_id, m.global_position, m.lv, m.xp_k, int(m.get_meta("lair", -1)) if cd < 0 else -2 - cd, int(m.get_meta("hitter", 0)))
	var ri: int = m.region
	var pos: Vector3 = m.global_position
	pos.y = _floor(pos.x, pos.z, pos.y + 0.5)      # 大世界 = 地形；新图按脚高找落脚处（楼上死的别掉到楼下）
	var by_rival: bool = m.slain_by_rival
	var zk: Dictionary = geo.zone_k(pos)
	var zb := float(zk["bonus"]) if geo.fixed else 0.0      # 新图的掉落加成（第 3 节）
	# 联机：刷怪点的怪由离得近的人建，主人不一定在打它——离我 100 米外死的不算我的（打它的人照常按 share 分）
	var mine: bool = not by_rival and (cd < 0 or not net_on() or geo.near(pos, player.global_position).distance_to(player.global_position) < 100.0)
	if mine:
		kills += 1
		# 2026-11-20 数值框架：攒心得，撤离成功才化为修为；光点从怪身上飞过来。
		# 2026-11-23：心得按怪的区域档；带人闸——打过它的别人里境界最高的高出此地、也高出我，心得打折（net_mob_take 记的 hi_realm）
		var ck := _carry_k(int(m.get_meta("hi_realm", -1)), ri)
		if geo.fixed:
			ck *= float(zk["xp"])      # 新图的心得倍率
		add_insight(m.lv, m.xp_k * ck, m.center(), 2 if m.boss else (1 if m.elite else 0), ri, false, m.xp_k)      # 传承熟练按怪本身的 xp_k
	if geo.fixed and bool(m.get_meta("summoned", false)):
		return      # 首领召唤的小怪：不掉东西
	var dep := depth_of(ri, pos)       # 掉落按怪倒下的地方的深度
	var tag := Prog.mob_tag(ri, m.lv)  # 2026-11-23：掉的修为丹是这只怪的境界档（不按倒下处现算：首领、跨档线的怪掉自己那一档的）
	if geo.fixed and m.boss and m.has_meta("boss_id"):
		_xb_died(m, pos, dep, tag, zb)      # 新图巢穴首领（双卫两只都倒了才掉；归属 / 冷却走房主仲裁）
		return
	if m.boss:
		var lair_ri := -1
		var lair_id := -1
		for b: Dictionary in _bosses:
			if b["node"] == m:
				lair_ri = int(b["region"])
				lair_id = int(b["lid"])
		if lair_ri >= 0:
			_lair_cleared(lair_id)
		var loot := _loot(ri, 5 if lair_ri >= 0 else 3, (1.3 if lair_ri >= 0 else 0.8) + zb, dep, tag)
		if lair_ri >= 0:
			loot.append(Items.frag(Prog.frag_to(lair_ri)))      # 巢穴首领的遗藏里另有一片本区的破境丹残片
			## 2026-11-23 照 Hammer 的霸主精魄：按巢穴首领的档（lair_tag）的几率多掉一颗，境界 ≥ 该档就能服
			var lt := Prog.lair_tag(lair_ri)
			if _rng.randf() < Prog.OVERLORD_P[clampi(lt, 0, Prog.OVERLORD_P.size() - 1)]:
				loot.append(Items.overlord(lt))
		# 2026-11-26 上古传承：巢穴首领 古魂 ×1 + 碎片 ×2；游荡首领 古魂 50% + 碎片 50%（另有兽骨 / 灵晶）
		loot.append_array(_inh_roll("boss_lair" if lair_ri >= 0 else "boss_wander", ri, (1.3 if lair_ri >= 0 else 0.8) + zb + dep))
		loot.append_array(FjWorld.roll(self, "boss", ri, dep, tag))      # 2026-12-01 法诀：首领必掉功法（一件，五成再一件，灵阶起）
		_drop_chest(pos, loot, "%s 的遗藏" % m.display_name)
		hud.banner("击败 %s" % m.display_name, "遗藏已现，速取" + ("　巢穴已空，约十分钟后会有新的镇守" if lair_ri >= 0 else ""), Color(1.0, 0.85, 0.4))
	elif m.elite:
		var el := _loot(ri, 2, 0.5 + zb, dep, tag)
		el.append_array(_inh_roll("elite", ri, 0.5 + zb + dep))      # 2026-11-26 上古传承：兽骨 ×3、灵晶 60%、碎片 15%
		el.append_array(FjWorld.roll(self, "elite", ri, dep, tag))      # 2026-12-01 法诀：精英三四成掉功法（心法 / 残谱从这里起才有）
		_drop_chest(pos, el, "精英的遗物")
	elif _rng.randf() < (0.2 if by_rival else KILL_DROP):
		for it: Dictionary in _loot(ri, 1, 0.0 + zb, dep, tag):
			_drop_item(pos + Vector3(_rng.randf_range(-0.8, 0.8), 0.0, _rng.randf_range(-0.8, 0.8)), it, 0.5)
	if mine and not m.boss and not m.elite:
		# 2026-11-26 上古传承：普通怪的兽骨 / 灵晶 / 碎片。2026-11-27（DESIGN §十三）改成掉在地上、用界面图标做公告板（raid_pickup._build_inh），
		# 走近了自己吸过来记账（_update_pickups 的 INH_MAGNET_R；不用点拾取，打完一片照样不用满地捡）
		for it2: Dictionary in _inh_roll("mob", ri, zb + dep):
			_drop_item(pos + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)), it2, 0.45)
		# 2026-12-01 法诀：普通怪 3%~4.5% 掉一件法术 / 修饰（图标公告板，走近了吸过来）
		for it3: Dictionary in FjWorld.roll(self, "mob", ri, dep, tag):
			_drop_item(pos + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)), it3, 0.45)


# ---------- 2026-11-26 上古传承：熟练经验 / 材料 / 碎片 ----------

## 按来源（inherit_defs.DROPS：mob / elite / boss_wander / boss_lair / rival / site / chest）掷一次，返回局内物品。
## §十八：碎片分五阶，每个碎片按地区的传承自己的表（InhDefs.SHARD_TIER；不借法宝的 Data.roll_tier）各掷一次品阶，同阶的合成一堆；luck 不再用（参数留着）
func _inh_roll(src: String, ri: int, _luck: float) -> Array:
	var out: Array = []
	var d := InhDefs.roll_drop(src, _rng, clampi(ri, 0, 4))
	for mk: Array in InhDefs.MATS:
		var n := int(d.get(mk[0], 0))
		if n > 0:
			out.append(InhDefs.mat_item(str(mk[0]), n))
	var sa: Array = d.get("shards", [])
	for t in sa.size():
		if int(sa[t]) > 0:
			out.append(InhDefs.shard_item(t, int(sa[t])))
	return out


const INH_MAT_COL := {"shougu": Color(0.96, 0.88, 0.7), "lingjing": Color(0.55, 0.9, 1.0), "guhun": Color(0.86, 0.62, 1.0)}


## 记账（_take 的提前分支）：不占背包格；quiet = 不单独冒提示
func _inh_book(it: Dictionary, quiet := false) -> void:
	var n := maxi(int(it.get("n", 1)), 1)
	var shard := str(it.get("kind", "")) == InhDefs.KIND_SHARD
	var col := Color(0.95, 0.85, 0.6)
	if shard:
		var t := clampi(int(it.get("tier", 0)), 0, 4)
		if inh_shards.size() < 5:
			inh_shards = [0, 0, 0, 0, 0]
		inh_shards[t] = int(inh_shards[t]) + n
		col = InhDefs.shard_col(t)
	else:
		var k := str(it.get("id", ""))
		if InhDefs.mat_name(k) == "":
			return
		inh_mats[k] = int(inh_mats.get(k, 0)) + n
		col = INH_MAT_COL.get(k, col)
	if quiet or hud == null:
		return
	hud.feed(it, n)      # 2026-11-30 顶部「获得」提示
	Sfx.play("perfect", -14.0, 1.45 + (0.1 * float(int(it.get("tier", 0))) if shard else 0.0))


## 传承中（或虚弱期内）杀了一只：给传承熟练经验（player.fruit 记在 run_exp），头顶冒「传承熟练 +N」
func _inh_gain(k: float, boss: bool, ri: int) -> void:
	var fr: Node = player.fruit if player != null else null
	if fr == null or not fr.has_method("gain_exp"):
		return
	var v := int(fr.call("gain_exp", k, boss, Prog.suppress_gap(player.realm_idx, ri) > 0))
	if v <= 0:
		return
	inh_exp_total += v
	_inh_float(v, fr)
	_inh_lv_watch(fr)


## 本局攒的熟练够升级了：提示一下（熟练撤离 / 身死都全收，等于已经到手；局里的技能解锁、伤害按开局时的等级，结算后生效）
var _inh_proj := {}      # id → 已经提示到的等级
func _inh_lv_watch(fr: Node) -> void:
	var id := str(fr.get("cur_id"))
	if id == "" or hud == null:
		return
	var l0 := InhStore.lv(id)
	if l0 <= 0:
		return
	var l := l0
	var x := InhStore.xp(id) + float((fr.get("run_exp") as Dictionary).get(id, 0.0))
	while l < InhDefs.MAX_LV and x >= float(InhDefs.xp_need(l)):
		x -= float(InhDefs.xp_need(l))
		l += 1
	var told := int(_inh_proj.get(id, l0))
	if l <= told:
		return
	_inh_proj[id] = l
	var unl: Array = []
	for i in 4:
		var u := InhDefs.unlock_of(id, i)
		if u > told and u <= l:
			unl.append(str(InhDefs.skill_row(id, i).get("name", "")))
	var col: Color = fr.call("pal", "base", Color(0.45, 0.82, 1.0)) if fr.has_method("pal") else Color(0.45, 0.82, 1.0)
	var nm := InhDefs.name_of(id)
	if not unl.is_empty():
		hud.banner("%s 熟练 Lv%d" % [nm, l], "领悟「%s」· 结算后可用" % "」「".join(unl), col.lerp(Color.WHITE, 0.3))
		Sfx.play("ascend", -6.0, 1.25)
	else:
		hud.toast_icon("%s 熟练 Lv%d（结算后生效）" % [nm, l], col.lerp(Color.WHITE, 0.25), InhDefs.tex(id))
		Sfx.play("perfect", -8.0, 1.6)


## 「传承熟练 +N」：0.3 秒内的合成一行；人头顶偏左一点（正上方是「心得 +N」），往上飘 1.1 秒
func _inh_float(v: int, fr: Node) -> void:
	if not _inh_fl.is_empty():
		var last: Dictionary = _inh_fl[_inh_fl.size() - 1]
		if float(last["t"]) < 0.3:
			last["v"] = int(last["v"]) + v
			(last["label"] as Label3D).text = "传承熟练 +%d" % int(last["v"])
			last["t"] = minf(float(last["t"]), 0.12)
			return
	var l := _inh_label()
	l.text = "传承熟练 +%d" % v
	var c: Color = fr.call("pal", "base", Color(0.45, 0.82, 1.0)) if fr.has_method("pal") else Color(0.45, 0.82, 1.0)
	l.modulate = c.lerp(Color.WHITE, 0.35)
	for g: Dictionary in _inh_fl:
		g["up"] = minf(float(g["up"]) + 0.5, 1.0)
	var nf := {"label": l, "t": 0.0, "v": v, "up": 0.0}
	_inh_fl.append(nf)
	_inh_place(nf)
	l.visible = true
	if _inh_fl.size() > 4:
		var old: Dictionary = _inh_fl.pop_front()
		(old["label"] as Label3D).queue_free()


func _inh_label() -> Label3D:
	var l := Label3D.new()
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.outline_modulate = Color(0.04, 0.06, 0.1, 0.92)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 2
	l.visible = false
	add_child(l)
	return l


func _inh_place(f: Dictionary) -> void:
	var l: Label3D = f["label"]
	var t := float(f["t"])
	var k := clampf(t / 1.1, 0.0, 1.0)
	var side := cam.cam.global_basis.x if cam != null and cam.cam != null else Vector3.RIGHT
	l.scale = Vector3.ONE * 1.15 * (0.55 + 0.45 * clampf(t / 0.12, 0.0, 1.0))
	l.global_position = player.center() + Vector3.UP * (1.55 + float(f["up"]) + 1.1 * (1.0 - pow(1.0 - k, 2.0))) - side * 1.1
	var a := 1.0 - clampf((k - 0.6) / 0.4, 0.0, 1.0)
	l.modulate.a = a
	l.outline_modulate.a = 0.92 * a


func _tick_inh_fl(dt: float) -> void:
	if _inh_warm > 0 and player != null and Vfx.font != null:
		# 头几帧几乎透明地把要用的字排一遍（字形第一次用要现画，别留到第一只怪倒下那一帧）
		_inh_warm -= 1
		if _inh_warm == 2:
			var w := _inh_label()
			w.text = "传承熟练 +0123456789"
			w.modulate = Color(1, 1, 1, 0.02)
			w.outline_modulate.a = 0.02
			w.global_position = player.center() + Vector3.UP * 1.6
			w.visible = true
			w.set_meta("warm", true)
			_inh_fl.append({"label": w, "t": 1.0, "v": 0, "up": 0.0, "warm": true})
	var i := _inh_fl.size() - 1
	while i >= 0:
		var f: Dictionary = _inh_fl[i]
		f["t"] = float(f["t"]) + dt
		if bool(f.get("warm", false)):
			if float(f["t"]) > 1.05:
				(f["label"] as Label3D).queue_free()
				_inh_fl.remove_at(i)
		elif float(f["t"]) >= 1.1:
			(f["label"] as Label3D).queue_free()
			_inh_fl.remove_at(i)
		else:
			_inh_place(f)
		i -= 1


## 结算：熟练经验全收（撤离 / 身死都算）；材料 / 碎片撤离全收、身死留一半（InheritStore.settle，只存一次盘）。返回给结算界面
func _inh_settle(ok: bool) -> Dictionary:
	var ex: Dictionary = {}
	if player != null and player.fruit != null and player.fruit.has_method("take_exp"):
		ex = player.fruit.call("take_exp")
	var main_id := ""
	var main_v := 0.0
	for id: Variant in ex.keys():
		if float(ex[id]) > main_v:
			main_v = float(ex[id])
			main_id = str(id)
	for id: Variant in ex.keys():
		if str(id) != main_id:
			InhStore.add_exp(str(id), float(ex[id]), false)      # 正常一局只有一枚（历练中不能换装配）；万一有别的也记上
	var res: Dictionary = InhStore.settle(ok, main_id, main_v, inh_mats.duplicate(), inh_shards.duplicate())
	res["exp_id"] = main_id
	res["exp_v"] = main_v
	res["ok"] = ok
	inh_mats = {}
	inh_shards = [0, 0, 0, 0, 0]
	return res


## 掉落：2026-11-20 数值框架——品阶运气、修为丹品质按出产处的深度（交给 Data.roll_loot），价值 × Prog.value_mult(深度)（不再随局内时间涨）
## 2026-11-23：pill_realm = 掉出来的修为丹是哪个境界的（怪的境界档）；-1 = 按掉落处（Prog.pill_realm_at）
func _loot(ri: int, n: int, bonus: float, depth := 0.0, pill_realm := -1) -> Array:
	var items := Data.roll_loot(ri, n, _rng, bonus, depth, pill_realm)
	var k := Prog.value_mult(depth)
	for it: Dictionary in items:
		it["value"] = int(roundf(float(it["value"]) * k))
	return items


## 搜点搜出来的东西（raid_search.gd，品阶 / 品质已按该点的深度掷过）：价值 × 该点深度的 Prog.value_mult，
## 在搜点旁边（朝主角那一侧）放一只「搜得」的箱子，和怪掉的箱子一样走拾取界面（2026-11-20 起不自动进背包）
func site_loot(items: Array, pos: Vector3, from: String) -> void:
	var k := Prog.value_mult(depth_of(geo.region_of(pos) if geo.fixed else Data.region_at(pos.x, pos.z), pos))
	var best := 0
	for it: Dictionary in items:
		it["value"] = int(roundf(float(it["value"]) * k))
		best = maxi(best, int(it["tier"]))
	# 2026-11-26 上古传承：搜点 兽骨 20% ×2、灵晶 30%；禁制宝库 / 宗门宝罐另掷一次宝箱（灵晶 30%）
	var sri: int = geo.region_of(pos) if geo.fixed else Data.region_at(pos.x, pos.z)
	var sdep := depth_of(sri, pos)
	items.append_array(_inh_roll("site", sri, sdep))
	if from.contains("宝"):
		items.append_array(_inh_roll("chest", sri, sdep))
	# 2026-12-01 法诀：普通搜点两成多出一件功法；禁制宝库 / 宗门宝罐 = 机缘，必出（灵阶起，心法 / 残谱机会最高）
	items.append_array(FjWorld.roll(self, "cache" if from.contains("宝") else "site", sri, sdep, Prog.mob_tag(sri, Prog.mob_level(sri, sdep))))
	# 2026-11-30 用户：「开完箱子后，不要自动拾取，所有掉落物从箱子中掉出来，要有爆开，物理掉落到地面上的表现」——
	# 不再丢一个装着全部东西的储物袋，而是一件件从搜点上方炸出来、抛物线落地弹两下，散在周围自己去捡
	spill(pos + Vector3.UP * 0.9, items, pos)
	hud.toast("%s：散落 %d 件" % [from, items.size()], Data.TIER_COLORS[best])
	Sfx.play("perfect", -10.0, 1.2 + 0.1 * float(best))


# ---------- 其他修士（AI） ----------

func rival_cap() -> int:
	if net_on() and int(net.in_world_count()) > 1:   # 2026-11-20：回了主城的房主不算
		return 0      # 房间里有真人了：AI 修士让位（它们不同步，别人看不见）
	return 3      # 2026-11-20：原来 5 / 6 个，总有三四个贴在主角身边


func _engaged() -> int:
	var n := 0
	for f: Variant in _rivals:
		if is_instance_valid(f) and f.state != AirFoe.S.IDLE and f.state != AirFoe.S.DEAD:
			n += 1
	return n


func _engage_ok(_f: Node3D) -> bool:
	return run_t > 40.0 and _engaged() < 2


## 给修士找一只附近的怪（没被别的修士盯上的小怪优先）
func _prey_for(f: Node3D) -> Node3D:
	var best: Node3D = null
	var bd := 48.0
	for m: Variant in _mobs:
		if not is_instance_valid(m) or not m.is_alive() or m.boss:
			continue
		if m.decoy != null and is_instance_valid(m.decoy) and m.decoy != f:
			continue
		var d: float = m.global_position.distance_to(f.global_position)
		if d < bd:
			bd = d
			best = m
	return best


func spawn_rival(pos: Vector3, hostile: bool) -> Node3D:
	var ri: int = geo.region_of(pos) if geo.fixed else Data.region_at(pos.x, pos.z)
	var f := AirFoe.new()
	f.player = player
	f.display_name = _names[0]
	_names.append(_names.pop_front())
	f.raid = true
	f.pro = true
	f.roam = true
	f.hostile = hostile
	f.lv = _level_in(ri, pos)      # 2026-11-20：和那里的怪同级
	## 2026-11-23 数值重构：当成同区同级的「怪」——外观 / 对波档位按区域境界档（不再跟着主角的境界走），
	## 气血 = RIVAL_HP × HP_CONV × 血量级，打怪 = AI_PREY_K × 同级主角一单位 × 攻量级（打主角的倍数在 _update_rivals 按量级比现算）
	f.look_i = Prog.mob_tag(ri, f.lv)
	f.style = 2 if _rng.randf() < 0.5 else 0
	f.qi = [Color(0.3, 0.95, 0.85), Color(0.95, 0.3, 0.4), Color(1.0, 0.8, 0.3), Color(0.6, 0.5, 1.0)][_rng.randi() % 4]
	f.hp_max = Data.RIVAL_HP * CS.HP_CONV * CS.mob_s_hp(ri, f.lv)
	f.prey_dmg = AI_PREY_K * CS.unit_same(1) * CS.mob_s_atk(ri, f.lv)
	f.volley_init = false      # 不主动朝主角连发飞剑（也就不会动不动拉人对波）；主角先朝它连发，它才回敬
	f.roam_skill = Data.RIVAL_SKILL
	f.roam_near = 0.2          # 各逛各的：偶尔才往主角这边来，而且隔着四五十米以上（原来五成半的时候都往主角身边 18 ~ 50 米凑）
	f.roam_far = 2.2
	f.dmg_in = player_dmg_vs.bind(f)      # 2026-11-23：防御按它自己的区域档 / 等级（meta region）
	f.prey_fn = _prey_for
	f.engage_ok = _engage_ok
	f.floor_fn = _ground
	f.position = pos
	f.set_meta("region", ri)
	f.died.connect(_on_rival_died)
	_mob_root.add_child(f)
	_rivals.append(f)
	return f


func _update_rivals(p: Vector3) -> void:
	var i := _rivals.size() - 1
	var idle_far: Node3D = null
	while i >= 0:
		var f: Variant = _rivals[i]
		if not is_instance_valid(f) or f.state == AirFoe.S.DEAD:
			_rivals.remove_at(i)
		else:
			# 伤害随双方量级折算（2026-11-23：CS.rel_bar_k = 它的攻量级对我的防御 / 气血，同级 = 1；原来手写的「攻 0.2 / 血 0.3」线性比值换掉）
			f.dmg_mul = Data.RIVAL_DMG * CS.rel_bar_k(_target_scale(f, CS.ATK_K_MOB), lv) * (1.0 - clampf(float(fx["guard"]), 0.0, 0.6))      # 2026-11-20 夜：「守」法宝对 AI 修士也减伤
			var d: float = f.global_position.distance_to(p)
			if d > 240.0 and f.state == AirFoe.S.IDLE:
				f.queue_free()
				_rivals.remove_at(i)
			elif f.state == AirFoe.S.IDLE and f._prey == null and d < 110.0 and d > 30.0:
				idle_far = f
		i -= 1
	if rival_cap() == 0:
		# 房间里来了真人：AI 修士退场
		for f: Variant in _rivals:
			if is_instance_valid(f):
				Vfx.vanish(f.center(), f.qi)
				f.queue_free()
		_rivals.clear()
		return
	_rival_t -= 0.4
	if _rivals.size() < 2:
		_rival_t = minf(_rival_t, 4.0)
	if _rivals.size() < rival_cap() and _rival_t <= 0.0 and geo.fixed:
		# 新图：落点问关卡（同一层、在战区里、不进墙），找不到这一跳就不刷
		_rival_t = _rng.randf_range(4.0, 8.0) if _rivals.size() < 2 else _rng.randf_range(14.0, 26.0)
		var fq: Vector3 = geo.spot_near(p, 80.0, 140.0, _rng)
		if fq.is_finite():
			fq.y += 1.4
			var fri := int(geo.region_of(fq))
			if Prog.mob_tag(fri, _level_in(fri, fq)) <= maxi(here_tag, 0):
				spawn_rival(fq, _rng.randf() < 0.2)
	elif _rivals.size() < rival_cap() and _rival_t <= 0.0 and Data.land_r(p.x, p.z) < Data.PLAY_R:
		_rival_t = _rng.randf_range(4.0, 8.0) if _rivals.size() < 2 else _rng.randf_range(14.0, 26.0)
		var a := _rng.randf() * TAU
		# 都刷在远处（原来开局头三个刷在 40 ~ 75 米，一进图身边就围着人）；会主动找主角麻烦的只占两成（原来四成）
		var pos := p + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(80.0, 140.0)
		pos.y = _ground(pos.x, pos.z) + 1.4
		var rri := Data.region_at(pos.x, pos.z)
		# 2026-11-23 数值重构：修士按刷出来那块地的境界档定强弱、又不拴在原地——越档的会游荡 / 追进低档区一击秒人，所以只在主角所在档以内刷
		if Prog.mob_tag(rri, _level_in(rri, pos)) <= maxi(here_tag, 0):
			spawn_rival(pos, _rng.randf() < 0.2)
	# 给闲着的修士身边放只怪，让远处也看得到有人在打怪（不花导演点数）
	_feed_t -= 0.4
	if idle_far != null and _feed_t <= 0.0 and _mobs.size() < mob_cap() and geo.fixed:
		_feed_t = 5.0
		var fm: Vector3 = geo.spot_near(idle_far.global_position, 8.0, 14.0, _rng)
		if fm.is_finite():
			var fpool: Array = geo.mob_pool(fm)
			var fmob := _spawn_mob(int(fpool[_rng.randi() % fpool.size()]), int(geo.region_of(fm)), fm)
			fmob.decoy = idle_far
			_mobs.append(fmob)
	elif idle_far != null and _feed_t <= 0.0 and _mobs.size() < mob_cap():
		_feed_t = 5.0
		var fp := idle_far.global_position
		var a2 := _rng.randf() * TAU
		var mp := fp + Vector3(cos(a2), 0.0, sin(a2)) * 12.0
		mp.y = _ground(mp.x, mp.z)
		var ri := Data.region_at(mp.x, mp.z)
		var pool: Array = Data.REGIONS[ri]["mobs"]
		var m := _spawn_mob(int(pool[_rng.randi() % pool.size()]), ri, mp)
		m.decoy = idle_far
		_mobs.append(m)


# ---------- AI 队友（匹配不到真人就由它们补位） ----------

## 还差几个队友：队伍人数 - 本队的真人数
func ally_want() -> int:
	if net == null:
		return 0
	# 2026-11-20：联机时 AI 道友只在本队编号最小的那位真人机器上算，别人看到的是他发来的木偶（ally_team.gd）
	if not ally_team.is_owner(self):
		return 0
	return clampi(int(net.team_size) - (int(net.team_count()) if net_on() else 1), 0, 3)


func ally_count() -> int:
	return _allies.size()


## 队友打谁：主角周围的怪，正追着人的优先，其次离主角近的（Boss 也帮着打）
func _ally_prey(f: Node3D) -> Node3D:
	var best: Node3D = null
	var bs := 1.0e9
	var pp := player.global_position
	for m: Variant in _mobs + _boss_nodes():
		if not is_instance_valid(m) or not m.is_alive():
			continue
		var dp: float = m.global_position.distance_to(pp)
		if dp > 34.0 or m.global_position.distance_to(f.global_position) > 60.0:
			continue
		var score := dp - (14.0 if m.is_hostile() else 0.0)
		if score < bs:
			bs = score
			best = m
	return best


func _boss_nodes() -> Array:
	var out: Array = []
	for b: Dictionary in _bosses:
		if int(b["state"]) == 1 and is_instance_valid(b["node"]):
			out.append(b["node"])
		if geo.fixed and int(b["state"]) == 1 and b.get("node2") != null and is_instance_valid(b["node2"]):
			out.append(b["node2"])      # 新图双卫的第二只
	return out


func _ally_spot(p: Vector3, slot: int) -> Vector3:
	var a := player.cam.yaw + (0.9 if slot % 2 == 0 else -0.9) + 0.35 * float(slot / 2)
	var pos := p + Vector3(-sin(a), 0.0, -cos(a)) * 5.0
	pos.y = maxf(_ground(pos.x, pos.z) + 1.4, p.y + 0.3)
	return pos


func _spawn_ally(p: Vector3) -> void:
	var f := AirFoe.new()
	var nicks: Array = net.NICKS
	f.player = player
	f.display_name = "%s%02d" % [nicks[_rng.randi() % nicks.size()], _rng.randi() % 100]
	f.raid = true
	f.pro = true
	f.roam = true
	f.hostile = false
	f.ally = true
	var used := {}
	for o: Variant in _allies:
		used[int(o.ally_slot)] = true
	while used.has(f.ally_slot):
		f.ally_slot += 1
	f.look_i = clampi(player.realm_idx + _rng.randi_range(-1, 0), 0, Realm.count() - 1)
	f.lv = lv
	f.qi = [Color(0.3, 0.95, 0.85), Color(1.0, 0.8, 0.3), Color(0.6, 0.5, 1.0), Color(0.5, 0.8, 1.0)][_rng.randi() % 4]
	## 2026-11-23 数值重构：气血 = ALLY_HP_UNITS × 名义攻击 × G(lv)（同级被兽打 72 下倒，同以前），打怪 = AI_PREY_K × 同级主角一单位（大脑再 × DMG_K）
	f.hp_max = _ally_hp(lv)
	f.prey_dmg = _ally_prey_dmg(lv)
	f.prey_fn = _ally_prey
	f.floor_fn = _ground
	f.position = _ally_spot(p, f.ally_slot)
	ally_team.attach(self, f)
	_mob_root.add_child(f)
	_allies.append(f)
	Vfx.vanish(f.center(), f.qi)
	hud.toast("%s 入队（AI 道友补位）" % f.display_name, Color(0.5, 0.95, 0.8))


## 2026-11-23：AI 道友 lv 级时的气血 / 打怪的伤害（新曲线，见 ALLY_HP_UNITS / AI_PREY_K）
func _ally_hp(l: int) -> float:
	return ALLY_HP_UNITS * CS.A_NOM * CS.G(l)


func _ally_prey_dmg(l: int) -> float:
	return AI_PREY_K * CS.unit_same(l)


func _update_allies(p: Vector3) -> void:
	var i := _allies.size() - 1
	while i >= 0:
		if not is_instance_valid(_allies[i]):
			_allies.remove_at(i)
		i -= 1
	var want := ally_want()
	while _allies.size() > want:
		# 真人队友进来了：AI 让位
		var f: Node3D = _allies.pop_back()
		Vfx.vanish(f.center(), f.qi)
		hud.toast("真人道友入队，%s 离队" % f.display_name, Color(0.5, 0.95, 0.8))
		f.queue_free()
	if _allies.size() < want and not _in_trib:
		_spawn_ally(p)
	ally_team.update(self, p)
	for f: Variant in _allies:
		f.set_level(lv, _ally_prey_dmg(lv), _ally_hp(lv))      # 2026-11-23：气血也跟着主角的等级按比例涨（原来只在生成时算一次）
		# 主角飞远 / 瞬移走了：直接跟过去（有大脑的道友自己会追，隔得实在太远才挪）
		if f.global_position.distance_to(p) > (260.0 if f.brain != null else 80.0):
			Vfx.vanish(f.center(), f.qi)
			f.global_position = _ally_spot(p, f.ally_slot)
			f._vel = Vector3.ZERO
			f._prey = null
			Vfx.vanish(f.center(), f.qi)


## 联机：我名下的 AI 道友的状态（net.gd 每秒十次发给房间里的人）/ 别人发来的（建木偶、更新木偶）
func net_ally_batch() -> Array:
	return ally_team.batch(self)


func net_ally_apply(owner_id: int, batch: Array) -> void:
	ally_team.apply(self, owner_id, batch)


func _on_rival_died(f: Node3D) -> void:
	var ri: int = f.get_meta("region")
	kills += 1
	add_insight(f.lv, 5.0, f.center(), 2, ri, true)      # 2026-11-20 数值框架：AI 修士也是攒心得（2026-11-23：按它所在区域的档）
	var pos := f.global_position
	pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
	var zb := float(geo.zone_k(pos)["bonus"]) if geo.fixed else 0.0
	var bag_l := _loot(ri, _rng.randi_range(3, 4), 0.9 + zb, depth_of(ri, pos), Prog.mob_tag(ri, f.lv))
	bag_l.append_array(_inh_roll("rival", ri, 0.9 + zb + depth_of(ri, pos)))      # 2026-11-26 上古传承：灵晶 ×1、古魂 10%、碎片 30%
	bag_l.append_array(FjWorld.roll(self, "chest", ri, depth_of(ri, pos), Prog.mob_tag(ri, f.lv)))      # 2026-12-01 法诀：修士的储物袋里过半有功法
	_drop_chest(pos, bag_l, "%s 的储物袋" % f.display_name)
	hud.toast("击败 %s，掉落储物袋" % f.display_name, Color(1.0, 0.85, 0.4))


# ---------- 掉落 / 背包 / 修为 ----------

## 联机：给掉落物编号、登记，是我掉的就广播给全房间（nid 非空 = 别人广播来的，照着建就行）
func _reg_drop(pk: Node3D, nid: String) -> void:
	if not net_on():
		return
	if nid == "":
		## 2026-11-20 修：计数放在 net 里——原来每局从 0 起，房主回主城再入境后编号会撞上房主表里早判过的，捡不起来
		net.drop_n = int(net.drop_n) + 1
		nid = "%d:%d" % [int(net.my_id), int(net.drop_n)]
		net.send_drop(nid, pk.global_position, pk.item, pk.items, pk.title)
	pk.set_meta("nid", nid)
	_drops[nid] = pk


func _shared(pk: Node3D) -> bool:
	return net_on() and pk.has_meta("nid")


## 联机拾取：向房主申请，批下来才真的进背包（先到先得）
func _claim(pk: Node3D) -> void:
	if not bool(pk.get_meta("claiming", false)):
		pk.set_meta("claiming", true)
		net.send_claim(str(pk.get_meta("nid")))


## 2026-11-30 开箱爆出：items 一件件从 from 炸出来（往四周均匀撒开、偏向主角这边一点），抛物线落地弹两下（raid_pickup.launch）。
## center = 箱子 / 搜点的脚底（落点离它至少 1.6 米，别掉回模型肚子里）。本机的掉落，不进联机共享表
func spill(from: Vector3, items: Array, center := Vector3.INF) -> void:
	if items.is_empty():
		return
	var c0 := center if center.is_finite() else from
	var to_p := Vector3(player.global_position.x - c0.x, 0.0, player.global_position.z - c0.z)
	var a0 := atan2(to_p.x, to_p.z) if to_p.length_squared() > 0.01 else _rng.randf() * TAU
	var n := items.size()
	var best := 0
	var hint := from.y
	for i in n:
		var it: Dictionary = items[i]
		best = maxi(best, int(it.get("tier", 0)))
		# 一半朝主角那侧的半圈、一半撒满一圈：东西不至于全掉到箱子背后
		var a := a0 + (float(i) / float(n) - 0.5) * (PI * 1.3 if n <= 4 else TAU) + _rng.randf_range(-0.25, 0.25)
		var dist := _rng.randf_range(2.0, 3.6) + 0.15 * float(mini(n, 8))
		var to := c0 + Vector3(sin(a), 0.0, cos(a)) * dist
		to.y = _floor(to.x, to.z, hint + 0.5)      # 落点出手时就贴好地（不在落地那一刻再挪）
		var pk := Pickup.new()
		pk.item = it
		pk.grace = 999.0
		add_child(pk)
		_pickups.append(pk)
		pk.launch_to(from + Vector3(sin(a), 0.0, cos(a)) * 0.3, to, _rng.randf_range(0.95, 1.15), _rng.randf_range(2.4, 3.4))
	n_spilled += n
	# 炸开那一下：一圈细环 + 向上的细丝 + 一把碎块 + 一闪
	var col: Color = Data.TIER_COLORS[best]
	Vfx.takeoff_burst(c0, col, 1.0)
	Vfx.shockwave(from, Vector3.UP, col, 0.9)
	Vfx.debris(from, Vector3.UP, [Color(0.62, 0.46, 0.3), Color(0.85, 0.7, 0.4), col], 10, 6.0, 1.0)
	Vfx.glint(from, col, 1.2)
	Sfx.play("hit_heavy", -8.0, 1.25)
	if cam != null:
		cam.add_trauma(0.12)


## 掉一件在地上。2026-11-30（用户：「场景中所有的掉落物，都改成一样的拾取，掉落方式」）：
## 不再凭空出现在原地，而是和开箱一样从 pos 上方一米弹出来，走一小段弧线落到旁边（联机共享的落在房主给的位置上），落地小跳两下停稳。
## grace ≥ 100 是预热 / 自检摆的，原地不动
func _drop_item(pos: Vector3, it: Dictionary, grace: float, nid := "") -> void:
	var pk := Pickup.new()
	pk.item = it
	pk.grace = grace
	add_child(pk)
	pk.global_position = pos
	_pickups.append(pk)
	_reg_drop(pk, nid)
	if grace >= 100.0:
		return
	var land := pos
	if nid == "":
		var a := _rng.randf() * TAU
		land = pos + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.7, 1.7)
	land.y = _floor(land.x, land.z, pos.y + 1.0)
	pk.land_grace = grace
	pk.launch_to(pos + Vector3.UP * 1.0, land, _rng.randf_range(0.7, 0.85), _rng.randf_range(1.4, 2.2))
	n_spilled += 1


## 箱子（精英遗物 / 首领遗藏 / 修士和玩家的储物袋）。2026-11-30：本机的箱子不再在地上摆一个、等人点开——掉出来那一刻就炸开，
## 东西一件件散在周围（同 spill，和开搜点一样）。联机共享的（nid 非空）照旧是一个箱子（房主按整箱判归属）。
## burst = false：只摆箱子（预热要画箱子模型）
func _drop_chest(pos: Vector3, items: Array, title: String, nid := "", burst := true) -> void:
	if burst and nid == "" and not items.is_empty():
		spill(pos + Vector3.UP * 0.9, items, pos)
		return
	var pk := Pickup.new()
	pk.items = items
	pk.title = title
	pk.grace = 0.6
	add_child(pk)
	pk.global_position = pos
	_pickups.append(pk)
	_reg_drop(pk, nid)
	Vfx.takeoff_burst(pos, Data.TIER_COLORS[pk.tier()], 0.8)


## 地形被炸出坑：坑里的掉落物落到新的地面上
func settle_drops(pos: Vector3, radius: float) -> void:
	for pk: Node3D in _pickups:
		if is_instance_valid(pk) and Vector2(pk.global_position.x - pos.x, pk.global_position.z - pos.z).length() < radius + 1.0:
			pk.global_position.y = _floor(pk.global_position.x, pk.global_position.z, pk.global_position.y + 0.5)


func bag_value() -> int:
	var v := 0
	for it: Dictionary in bag:
		v += int(it["value"])
	return v


## 背包用了几格（灵材占 2 格）
func bag_used() -> int:
	return Items.slots_used(bag)


func _fits(it: Dictionary) -> bool:
	return bag_used() + Items.size_of(it) <= Data.BAG_SIZE


## 背包满了：找一件不如 it 值钱（按每格的价值算）、丢了能腾出地方的东西；只换法宝 / 灵材 / 灵草，丹药、破境丹、符箓不动
## 2026-11-23：现在能服的修为丹（本境丹 / 够境界的霸主精魄）比价时按 ×3 算——别为了腾地方放过一颗能吃的丹
func _swap_out(it: Dictionary) -> int:
	var need := Items.size_of(it)
	var dens := float(it["value"]) * (3.0 if _edible(it) else 1.0) / float(need)
	var best := -1
	var bd := dens / 1.25
	var free := Data.BAG_SIZE - bag_used()
	for i in bag.size():
		var b: Dictionary = bag[i]
		if not ["gear", "mat", "herb"].has(str(b["kind"])):
			continue
		var bs := Items.size_of(b)
		if free + bs < need:
			continue
		var d := float(b["value"]) / float(bs)
		if d < bd:
			bd = d
			best = i
	return best


## 进背包。quiet = 不单独冒拾取提示（搜点搜出来的那一串由搜点统一报）。满了且有更不值钱的就自动换掉（换下的丢在脚边）
## 2026-11-26 上古传承：材料 / 碎片（inh_mat / inh_shard）不进背包、直接记账（箱子、拾取卡片、联机房主批下来的都走这里）
func _take(it: Dictionary, quiet := false) -> bool:
	var ik := str(it.get("kind", ""))
	if ik == InhDefs.KIND_MAT or ik == InhDefs.KIND_SHARD:
		_inh_book(it, quiet)
		return true
	if ik.begins_with(FjWorld.PREFIX):
		FjWorld.take(self, it, quiet)      # 2026-12-01 法诀的功法：进这一趟的功法背包（不占格；撤离入库、身死掉原地）
		return true
	if not _fits(it):
		var j := _swap_out(it)
		if j < 0:
			return false
		var old: Dictionary = bag[j]
		bag.remove_at(j)
		_drop_item(player.global_position + Vector3(_rng.randf_range(-1.2, 1.2), 0.2, _rng.randf_range(-1.2, 1.2)), old, 6.0)
		hud.toast("背包满了：丢下 %s（%d），换 %s（%d）" % [old["name"], int(old["value"]), it["name"], int(it["value"])], Color(0.95, 0.8, 0.5))
	bag.append(it)
	if not quiet:
		hud.feed(it, 1)      # 2026-11-30 顶部「获得」提示（原来是右边一行「拾取 X」）
		Sfx.play("perfect", -12.0, 1.3 + 0.1 * float(it["tier"]))
	if _need_key >= 0 and str(it["kind"]) == "key" and _trib_to < 0 and not _in_trib:
		_bottleneck(_need_key)
	return true


## 掉落物：不再自动飞过来、自动进背包，也不再站着读条自动开箱。只把离得够近的挑出来（near_loot），
## 界面上列出来（名字、品阶、箱子里有什么）+「拾取」按钮，玩家自己点（键盘 T 拾取最近的一件）。
func _update_pickups(_dt: float) -> void:
	var p := player.global_position
	var pc: Vector3 = player.center()
	var near: Array = []
	var i := _pickups.size() - 1
	while i >= 0:
		var pk := _pickups[i]
		if not is_instance_valid(pk):
			_pickups.remove_at(i)
			i -= 1
			continue
		var d := pk.global_position.distance_to(p)
		if pk.has_method("is_inh") and bool(pk.call("is_inh")):
			# 2026-11-27 上古传承：图标掉落不列拾取卡片，走近了吸过来（raid_pickup._inh_tick 飞到身上再调 pick_up）
			# 按水平距离 + 一大段高度带算（空战悬在离地 ~3.7 米、化龙飞得更高：按三维距离从脚底量，头顶上的掉落就吸不到）
			var ip := pk.global_position
			var dh := Vector2(ip.x - pc.x, ip.z - pc.z).length()
			var dy := pc.y - ip.y
			if pk.grace <= 0.0 and dh < INH_MAGNET_R and dy > -INH_MAGNET_DOWN and dy < INH_MAGNET_UP \
					and pk.get("fly_to") == null and running and not player.dead:
				# 2026-11-30：和别的拾取一样化成光圈飞进身体（pick_up → loot_orb），不再整张图标滑过来
				pick_up(pk, -1)
				i -= 1
				continue
		elif pk.grace <= 0.0 and pk.is_chest() and not _shared(pk) and d < PICK_R + 0.6 and running and not player.dead:
			# 2026-11-30 本机的箱子（精英遗物 / 首领遗藏 / 修士储物袋）：走到跟前就「开」——东西全炸出来散在地上，箱子收掉
			var cpos := pk.global_position
			var its: Array = pk.items.duplicate()
			_pickups.remove_at(i)
			near_loot.erase(pk)
			pk.queue_free()
			spill(cpos + Vector3.UP * 0.7, its, cpos)
			i -= 1
			continue
		elif pk.grace <= 0.0 and d < PICK_R + (0.6 if pk.is_chest() else 0.0) and not bool(pk.get_meta("claiming", false)):
			near.append([d, pk])
		if d > 600.0 and not _shared(pk):
			pk.queue_free()
			_pickups.remove_at(i)
		i -= 1
	near.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	near_loot.clear()
	for e: Array in near.slice(0, 5):
		near_loot.append(e[1])
	hud.chest_k = 0.0


## 拾取卡片的列表（raid_hud.gd 一件一张）：[掉落物, 箱子里第几件（单件是 -1）, 物品]，近的在前
func loot_entries() -> Array:
	var out: Array = []
	for pk: Variant in near_loot:
		if not is_instance_valid(pk):
			continue
		if pk.is_chest():
			var items: Array = pk.items
			for j in items.size():
				out.append([pk, j, items[j]])
		else:
			out.append([pk, -1, pk.item])
	return out


## 拾取：pk 是地上的一件 / 一个箱子；idx = 箱子里的第几件（-1 = 全部）。联机共享的掉落走房主判（_claim，整个拿）
func pick_up(pk: Node3D, idx := -1) -> void:
	if not running or not is_instance_valid(pk) or not _pickups.has(pk):
		return
	if _shared(pk):
		_claim(pk)
		return
	if not pk.is_chest():
		if _take(pk.item, true):
			_orb_out(pk)
		else:
			hud.toast("背包已满（打开背包丢弃、服用，或放进储物戒）", Color(1.0, 0.5, 0.4))
		return
	var items: Array = pk.items
	var order: Array = [idx] if idx >= 0 else range(items.size())
	if idx < 0:
		# 2026-11-26 上古传承：传承材料 / 碎片不占格，先拿（背包满了停在第一件放不下的物品上时，它们也不会留在箱子里）
		var inh_first: Array = []
		var rest: Array = []
		for j: int in order:
			var jk := str((items[j] as Dictionary).get("kind", ""))
			if jk.begins_with("inh_") or jk.begins_with(FjWorld.PREFIX):
				inh_first.append(j)
			else:
				rest.append(j)
		order = inh_first + rest
	var taken: Array = []
	for j: int in order:
		if j >= items.size():
			continue
		if _take(items[j]):
			taken.append(j)
		elif idx >= 0 or _full_t <= 0.0:
			_full_t = 2.0
			hud.toast("背包已满，没拿完的还在箱子里", Color(1.0, 0.5, 0.4))
			break
	taken.sort()
	taken.reverse()
	for j: int in taken:
		items.remove_at(j)
	if items.is_empty():
		_remove_pickup(pk)


## 2026-11-30 拾到了：地上的模型 0.1 秒缩没，原地化成一个品阶色的小光圈飞进身体（loot_orb.gd），飞到了顶部才弹「获得 X」（_on_orb）
func _orb_out(pk: Node3D) -> void:
	_pickups.erase(pk)
	near_loot.erase(pk)
	var it: Dictionary = pk.item
	var t := clampi(int(it.get("tier", 0)), 0, 4)
	var at := pk.global_position + Vector3.UP * 0.6
	if _orb_fx != null and is_instance_valid(_orb_fx):
		_orb_fx.launch(at, _orb_col(it), it, t)
	else:
		_on_orb(it)
	pk.set_process(false)
	var tw := pk.create_tween()
	tw.tween_property(pk, "scale", Vector3.ONE * 0.05, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(pk.queue_free)


func _orb_col(it: Dictionary) -> Color:
	var t := clampi(int(it.get("tier", 0)), 0, 4)
	var ik := str(it.get("kind", ""))
	if ik == InhDefs.KIND_SHARD:
		return InhDefs.shard_col(t)
	if ik == InhDefs.KIND_MAT:
		return InhDefs.mat_col(str(it.get("id", "")))
	return Data.TIER_COLORS[t]


func _on_orb(it: Dictionary) -> void:
	if FjWorld.is_fj(it):
		FjWorld.arrive(self, it)      # 2026-12-01 法诀：顶部「获得」+ 左边一张功法卡
		return
	if hud != null:
		hud.feed(it, 1)


func _remove_pickup(pk: Node3D) -> void:
	_pickups.erase(pk)
	near_loot.erase(pk)
	Vfx.takeoff_burst(pk.global_position, Data.TIER_COLORS[clampi(int(pk.tier()), 0, 4)], 0.4)
	pk.queue_free()


## 键盘 T：拾取最上面那张卡片（离得最近的那一件）
func pick_nearest() -> void:
	var es := loot_entries()
	if not es.is_empty():
		pick_up(es[0][0], int(es[0][1]))


## 背包里第 i 件能做的事（背包面板按这个出按钮）：use 服用 / 使用、equip 佩戴、ring 放进储物戒、drop 丢弃
func bag_actions(i: int) -> Array:
	if i < 0 or i >= bag.size():
		return []
	var it: Dictionary = bag[i]
	var out: Array = []
	match str(it["kind"]):
		"pill":
			# 2026-11-23 修为丹按境界锁：现在服不了的（别的境界的本境丹、境界不够的霸主精魄）不给「服用」（说明里写着几期可服）
			if not Items.is_xp_pill(it) or Prog.pill_use_err(it, player.realm_idx) == "":
				out.append("use")
		"tool":
			out.append("use")
		"gear":
			out.append("equip")
	out.append("ring")
	out.append("drop")
	return out


## 储物戒还剩几格
func ring_free() -> int:
	return Profile.ring_cap() - Items.slots_used(ring)


## 背包里第 i 件：act = use / equip / ring / drop（老接口：不给 act 时丹药服用、其余丢掉）
func use_item(i: int, act := "") -> void:
	if i < 0 or i >= bag.size() or not running:
		return
	var it: Dictionary = bag[i]
	var kind := str(it["kind"])
	if act == "":
		act = "use" if kind == "pill" else "drop"
	match act:
		"use":
			if kind == "pill":
				## 2026-11-23：境界锁（本境丹要正处在那个境界、霸主精魄要境界够）；瓶颈照 Hammer 照收（结转），只有结转也存满了才不让服（不扣丹）
				if Items.is_xp_pill(it):
					var err := Prog.pill_use_err(it, player.realm_idx)
					if err != "":
						hud.toast(err, Color(1.0, 0.6, 0.4))
						return
					if _xp_full():
						hud.toast("修为已满，先去渡劫", Color(1.0, 0.6, 0.4))
						return
				bag.remove_at(i)
				_eat_one(it)
			elif kind == "tool":
				_use_tool(i)
		"equip":
			if kind != "gear":
				return
			if gear.size() >= GEAR_SLOTS:
				hud.toast("最多佩戴 %d 件法宝（先在法宝栏里取下一件）" % GEAR_SLOTS, Color(1.0, 0.6, 0.4))
				return
			bag.remove_at(i)
			gear.append(it)
			hud.toast("佩戴 %s：%s" % [it["name"], Items.fx_line(str(it["fx"]), int(it["amt"]))], Data.TIER_COLORS[int(it["tier"])])
			_recalc_fx(true)      # 2026-11-23：报一下战力变化
			Sfx.play("perfect", -8.0, 1.0)
		"ring":
			if Items.size_of(it) > ring_free():
				hud.toast("储物戒放不下（%d 格，洞府坊市可以扩）" % Profile.ring_cap(), Color(1.0, 0.6, 0.4))
				return
			bag.remove_at(i)
			ring.append(it)
			hud.toast("%s 收进储物戒：陨落也不会丢" % it["name"], Color(0.55, 0.95, 0.8))
		"drop":
			bag.remove_at(i)
			_drop_item(player.global_position + Vector3(0.0, 0.2, 0.0), it, 4.0)
			hud.toast("丢下 %s" % it["name"], Color(0.8, 0.8, 0.85))


## 修为卡在大境界瓶颈（满格、要渡劫；大乘没有瓶颈）。2026-11-23 起瓶颈时还能服丹（结转），只是要渡劫才能往上走
func _at_cap() -> bool:
	return Prog.at_cap(lv, xp, player.realm_idx)


## 2026-11-23：修为存满了（瓶颈后的结转也到了上限 Prog.overflow_cap，或大乘练到顶）：再服丹也涨不上去，不扣丹
func _xp_full() -> bool:
	return float(Prog.add_xp(lv, xp, player.realm_idx, 1.0)[2]) < 0.5


## 2026-11-23：这颗现在能服下涨修为（修为丹 + 过了境界锁）
func _edible(it: Dictionary) -> bool:
	return Items.is_xp_pill(it) and Prog.pill_use_err(it, player.realm_idx) == ""


## 背包里能一键服下的丹：涨修为、现在能服的（只回气血的回春丹留着救急；别的境界的本境丹服不了）
func eat_count() -> int:
	var n := 0
	for it: Dictionary in bag:
		if _edible(it):
			n += 1
	return n


## 一键服丹：把背包里能服的修为丹排好队，每 EAT_GAP 秒服一颗（_process 里出队），每颗各飘一个数。
## 2026-11-23 照 Hammer：瓶颈时照样能服（结转），从大到小服；结转也存满了才停
func eat_all() -> void:
	if not running or _in_trib or eat_count() == 0:
		return
	if _xp_full():
		hud.toast("修为已满，先去渡劫", Color(1.0, 0.6, 0.4))
		return
	var picked: Array = []
	for i in range(bag.size() - 1, -1, -1):
		var it: Dictionary = bag[i]
		if _edible(it):
			picked.push_front(it)
			bag.remove_at(i)
	# 先服药力大的
	var realm := player.realm_idx
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Items.pill_exp_now(a, realm) > Items.pill_exp_now(b, realm))
	_eat_q.append_array(picked)
	_eat_t = 0.0
	hud.toast("一键服丹：%d 颗" % picked.size(), Color(0.6, 1.0, 0.8))


## 服下一颗：涨修为、回气血，主角头上飘一个数。
## 2026-11-20 数值框架：药力现算（Items.pill_exp_now，不读烤在字典里的 exp），走 Prog.eat_pill（写进存档的修为）。
## 2026-11-23 照 Hammer：没有丹毒了（文案删掉）；药力按丹的境界（迁移前没标境界的老丹按主角现在的境界）；瓶颈时多出来的照收、突破时结转
func _eat_one(it: Dictionary) -> void:
	_consume_live(it)
	var heal := float(it.get("heal", 25))
	var col: Color = Data.TIER_COLORS[clampi(int(it["tier"]), 0, Data.TIER_COLORS.size() - 1)]
	if Items.is_xp_pill(it):
		var lv0 := lv
		var r := Prog.eat_pill(Items.pill_exp_now(it, player.realm_idx), false)
		_sync_cult()
		# 2026-11-20 修：和大厅 hall_pills 一样——飘实际涨上的（used，短写），不再每颗一条提示；瓶颈时写明是结转
		var txt := "修为 +%s" % NumFmt.fmt(float(r["used"]))
		if _at_cap():
			txt += "（结转）"
		_float_text(txt, Color(0.55, 1.0, 0.8))
		_cult_changed(lv0)
	else:
		# 2026-11-23：heal 是气血条上的百分点，飘字写成玩家牌上的实数（heal × 气血上限 / 100）
		_float_text("气血 +%s" % NumFmt.fmt(heal * CS.hp(lv) / 100.0), Color(1.0, 0.5, 0.45))
	player.melee.hp = minf(player.melee.hp + heal, player.melee.HP_MAX)
	Vfx.breakthrough(player.global_position, col, 0.25)
	Sfx.play("ascend", -12.0, 1.4 + 0.05 * float(_float_n % 6))


## 主角头上飘一行字：从胸口往上升、一秒后淡出；连着飘的几行左右错开、高低错开，不叠在一起
func _float_text(text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = Color(0.06, 0.06, 0.08, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	var k := _float_n % 4
	_float_n += 1
	var side := cam.cam.global_basis.x if cam != null and cam.cam != null else Vector3.RIGHT
	# 匀速上升（1.5 m/s）、每颗隔 EAT_GAP 秒：一串数自然排成一列往上走，左右稍微错开，不会叠在一起
	l.global_position = player.center() + Vector3.UP * 1.2 + side * ((0.3 if k % 2 == 1 else -0.3) + randf_range(-0.06, 0.06))
	l.scale = Vector3.ONE * 0.5
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.8, 1.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)


## 法宝栏第 i 件取下来放回背包
func unequip(i: int) -> void:
	if i < 0 or i >= gear.size() or not running:
		return
	var it: Dictionary = gear[i]
	if not _fits(it):
		hud.toast("背包满了，取不下来", Color(1.0, 0.6, 0.4))
		return
	gear.remove_at(i)
	bag.append(it)
	_recalc_fx(true)      # 2026-11-23：报一下战力变化


## 储物戒第 i 件拿回背包
func from_ring(i: int) -> void:
	if i < 0 or i >= ring.size() or not running:
		return
	var it: Dictionary = ring[i]
	if not _fits(it):
		hud.toast("背包满了", Color(1.0, 0.6, 0.4))
		return
	ring.remove_at(i)
	bag.append(it)


## 一键整理：丹药 / 符箓 / 破境丹在前，其余按每格价值从高到低
func sort_bag() -> void:
	var order := {"key": 0, "frag": 1, "tool": 2, "pill": 3, "gear": 4, "herb": 5, "mat": 6}
	bag.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka := int(order.get(str(a["kind"]), 9))
		var kb := int(order.get(str(b["kind"]), 9))
		if ka != kb:
			return ka < kb
		return float(a["value"]) / float(Items.size_of(a)) > float(b["value"]) / float(Items.size_of(b)))


## 符箓：破界符（原地起阵撤离）/ 寻宝符（小地图标出附近搜点）
func _use_tool(i: int) -> void:
	var it: Dictionary = bag[i]
	match str(it.get("use", "")):
		"reveal":
			bag.remove_at(i)
			reveal_t = 60.0
			if is_instance_valid(search):
				search.reveal_t = 60.0
			hud.toast("寻宝符燃起：方圆 400 米的搜点都标在小地图上", Color(1.0, 0.9, 0.5))
			Vfx.breakthrough(player.global_position, Color(1.0, 0.85, 0.4), 0.5)
		"rune":
			if geo.fixed and not bool(geo.on_land(player.global_position.x, player.global_position.z)):
				hud.toast("禁制边缘起不了阵", Color(1.0, 0.6, 0.4))
				return
			if not geo.fixed and Data.land_r(player.global_position.x, player.global_position.z) > Data.PLAY_R:
				hud.toast("海上起不了阵", Color(1.0, 0.6, 0.4))
				return
			for e: Dictionary in _extracts:
				if str(e.get("kind", "")) == "rune":
					hud.toast("已经起了一座破界符阵", Color(1.0, 0.6, 0.4))
					return
			bag.remove_at(i)
			var pos := player.global_position
			pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
			_extracts.append({"pos": pos, "active": true, "known": true, "name": "破界符阵", "kind": "rune",
					"node": _build_extract(pos, true, EX_KINDS["rune"]["col"])})
			hud.toast("破界符阵已成：站在阵里读条 14 秒（会暴露位置，挨打就断）", Color(1.0, 0.95, 0.6))
			Sfx.play("ascend", -6.0, 0.9)
			net_send("§x", "%d,%d" % [int(pos.x), int(pos.z)])


# ---------- 撤离点 ----------

func _build_extract(pos: Vector3, active: bool, beam_col := Color(0.3, 0.95, 1.0)) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos
	var stone := MeshLib.std_mat(Color(0.6, 0.62, 0.66), 0.9)
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = EXTRACT_R
	cm.bottom_radius = EXTRACT_R + 0.6
	cm.height = 0.5
	cm.radial_segments = 16
	base.mesh = cm
	base.material_override = stone
	base.position.y = 0.1
	root.add_child(base)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var broken := not active and i % 2 == 0
		var pm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 1.6 if broken else 5.0, 0.9)
		pm.mesh = bm
		pm.material_override = stone
		pm.position = Vector3(cos(a), 0.0, sin(a)) * (EXTRACT_R - 0.6) + Vector3(0.0, bm.size.y * 0.5, 0.0)
		pm.rotation = Vector3(0.0, -a, 0.25 if broken else 0.0)
		root.add_child(pm)
	if active:
		_beam(root, beam_col, 220.0, 3.0)
		var glow := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = EXTRACT_R - 1.2
		gm.bottom_radius = EXTRACT_R - 1.2
		gm.height = 0.08
		gm.radial_segments = 16
		glow.mesh = gm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = beam_col.darkened(0.35)
		glow.material_override = m
		glow.position.y = 0.4
		root.add_child(glow)
	return root


## 最近的撤离点：{pos, active, known, name, dist}
func nearest_extract() -> Dictionary:
	var p := player.global_position
	var best := {}
	var bd := INF
	for e: Dictionary in _extracts:
		var d := Vector2(p.x - (e["pos"] as Vector3).x, p.z - (e["pos"] as Vector3).z).length()
		# 已经探明是废阵的不再指
		if bool(e["known"]) and not bool(e["active"]):
			continue
		if d < bd:
			bd = d
			best = e
	if not best.is_empty():
		best["dist"] = bd
	return best


## 某种撤离点在小地图上的颜色
func ex_col(kind: String) -> Color:
	return EX_KINDS.get(kind, EX_KINDS["gate"])["col"]


## 灵石阵要献多少灵石（按境界涨）
func paid_cost() -> int:
	return 150 * (player.realm_idx + 1)


func _update_extract(dt: float) -> void:
	var p := player.global_position
	var hurt := player.melee.hp < _last_hp - 0.01
	_last_hp = player.melee.hp
	var inside: Dictionary = {}
	for e: Dictionary in _extracts:
		var pos: Vector3 = e["pos"]
		var d := Vector2(p.x - pos.x, p.z - pos.z).length()
		if d < 170.0 and not bool(e["known"]):
			e["known"] = true
			var kind := str(e.get("kind", "gate"))
			if not bool(e["active"]):
				hud.toast("%s：%s" % [e["name"], "打掉巢穴首领才会亮" if kind == "boss" else "阵法已毁，另寻他处"], Color(1.0, 0.5, 0.4))
			elif kind == "paid":
				hud.toast("%s：献 %d 灵石（从洞府扣）即可撤离" % [e["name"], paid_cost()], Color(1.0, 0.85, 0.4))
			else:
				hud.toast("%s：阵法完好，可以撤离" % e["name"], Color(0.4, 1.0, 1.0))
		if bool(e["active"]) and d < EXTRACT_R and absf(p.y - pos.y) < 8.0:
			inside = e
	if inside.is_empty() or hurt:
		extract_k = 0.0
		extract_kind = ""
		return
	extract_kind = str(inside.get("kind", "gate"))
	if extract_kind == "paid" and Profile.lingshi() < paid_cost():
		extract_k = 0.0
		if _full_t <= 0.0:
			_full_t = 3.0
			hud.toast("灵石不够（要 %d，洞府里只有 %d）" % [paid_cost(), Profile.lingshi()], Color(1.0, 0.5, 0.4))
		return
	if extract_k <= 0.0:
		_ex_ping_t = 0.0
	# 开始读条：告诉房间里的其他人（他们的小地图上闪一下），之后每 5 秒再报一次
	_ex_ping_t -= dt
	if _ex_ping_t <= 0.0:
		_ex_ping_t = 5.0
		net_send("§x", "%d,%d" % [int(p.x), int(p.z)])
	var t: float = EX_KINDS[extract_kind]["t"] / (1.0 + float(fx["vital"]) * 0.5)
	extract_k += dt / t
	if extract_k >= 1.0:
		if extract_kind == "paid" and not Profile.spend(paid_cost()):
			extract_k = 0.0
			return
		_finish(true)


## 一局的时间线：第 10 分钟开空间裂隙（2 分钟）、第 15 分钟起传送阵每分钟熄一座（留最后一座）、第 20 分钟禁地封闭
## 2026-11-20 七点之二 / 三：个人倒计时（run_t）只管提示和困死；传送阵轮换、空间裂隙按房间时间（world_t）走，全房间一致
func _timeline() -> void:
	var left := RAID_LEN - run_t
	for w: Array in [[300.0, "你在禁地还能待 5 分钟"], [180.0, "你在禁地还能待 3 分钟"], [60.0, "1 分钟后禁制合拢！还没撤的速去亮着的阵"]]:
		var key := str(w[0])
		if left <= float(w[0]) and not _warned.has(key):
			_warned[key] = true
			hud.banner("禁制将合", str(w[1]), Color(1.0, 0.45, 0.3))
			Sfx.play("slam", -8.0, 0.6)
	# 传送阵：轮换前 30 秒提醒一次（正在读条的人好心里有数），到点重排
	var rl := rotation_left()
	var rk := "rot%d" % _rot_k
	if rl <= ROT_WARN and not _warned.has(rk):
		_warned[rk] = true
		hud.toast("传送阵 %d 秒后轮转" % int(ceilf(rl)), Color(0.4, 0.95, 1.0))
	_rotate_gates()
	# 空间裂隙：每 RIFT_PERIOD 秒在 RIFT_PHASE 处开 RIFT_LEN 秒（中途进来的人赶上了也看得到）
	var wt := world_t()
	var ph := fmod(wt, RIFT_PERIOD)
	var want := ph >= RIFT_PHASE and ph < RIFT_PHASE + RIFT_LEN
	if want and not _rift_on:
		_open_rift(int(floorf(wt / RIFT_PERIOD)), RIFT_PHASE + RIFT_LEN - ph)
	elif not want and _rift_on:
		_close_rift()
	if left <= 0.0:
		hud.banner("禁制合拢", "困死在禁地里", Color(1.0, 0.3, 0.25))
		_finish(false)


func _dim_seed() -> int:
	return int(net.seed_v) if net_on() else 7


## 空间裂隙：在陆地上随机一处裂开，开 RIFT_LEN 秒（种子 = 房间种子 + 第几次开，联机大家看到的是同一处）
## 2026-11-20：k = 房间时间里的第几个裂隙周期，secs = 还开几秒（中途赶上的不满两分钟）
func _open_rift(k := 0, secs := RIFT_LEN) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = _room_seed() + 911 + 131 * k
	var pos := Vector3.ZERO
	if geo.fixed:
		pos = geo.rift_spot(r)      # 新图：地面层的刷怪点附近按房间种子挑一处（大家一样）
	else:
		var at := Vector2.ZERO
		for i in 60:
			var c := Vector2.from_angle(r.randf() * TAU) * r.randf_range(160.0, 1150.0)
			if _ground(c.x, c.y) > 2.0:
				at = c
				break
		pos = Data.near(_on_ground(at), player.global_position)
	_extracts.append({"pos": pos, "active": true, "known": true, "name": "空间裂隙", "kind": "rift",
			"node": _build_extract(pos, true, EX_KINDS["rift"]["col"])})
	_rift_on = true
	var d := Vector2(pos.x - player.global_position.x, pos.z - player.global_position.z).length()
	hud.banner("空间裂隙", "裂隙还开 %d 秒 · 离你 %d 米（小地图紫圈）" % [int(ceilf(secs)), int(d)], Color(0.85, 0.55, 1.0))
	ping(pos, 1)


func _close_rift() -> void:
	_rift_on = false
	for i in range(_extracts.size() - 1, -1, -1):
		var e: Dictionary = _extracts[i]
		if str(e.get("kind", "")) == "rift":
			if is_instance_valid(e.get("node")):
				(e["node"] as Node3D).queue_free()
			_extracts.remove_at(i)
	hud.toast("空间裂隙合上了", Color(0.85, 0.55, 1.0))


## 小地图上闪一下：kind 0 有人在撤离 / 1 空间裂隙 / 2 禁制宝库被破
func ping(pos: Vector3, kind: int) -> void:
	pings.append([pos, kind, 8.0 if kind != 1 else 20.0])


func time_left() -> float:
	return maxf(RAID_LEN - run_t, 0.0)


## 2026-11-20 七点之二：房主关了游戏（或去了别的房间），房间散了——还在禁地里的人当作被送出禁地：背包和心得照撤离成功结算
func room_collapsed() -> void:
	if not running:
		return
	_abort_trib()
	if hud != null:
		hud.banner("禁地崩塌", "房间散了，你被送出禁地 · 背包和心得照常结算", Color(0.85, 0.55, 1.0))
	_finish(true)


## 2026-11-20 七点之二：和房主断了线、却没收到关房通知（多半是自己这边网断了，也可能是房主那边崩了）——不算撤离，免得断网白拿：
## 本局捡的东西留不住，心得 × Prog.DEATH_KEEP；带进来的法宝和随身物照「中途关游戏」那样还回洞府（存档里的 live），不算陨落
func room_lost() -> void:
	if not running:
		return
	_abort_trib()
	running = false
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	if _ins_fx != null and is_instance_valid(_ins_fx):
		_ins_fx.clear()
	var ins := insight
	var keep := ins * Prog.DEATH_KEEP
	if keep > 0.0:
		Prog.profile_add_xp(keep)
	insight = 0.0
	insight_shown = 0.0
	_sync_cult()
	_inh_settle(false)      # 2026-11-26 上古传承：断线按身死算（熟练全收，材料 / 碎片留一半）
	FjWorld.lose()      # 2026-12-01 法诀：这一趟捡的功法留不住（同背包）
	Profile._recover_live()
	stash_total = Profile.lingshi()
	if hud != null:
		hud.banner("与房主断开", "没能撤离：本局所得留不住，带进来的法宝和随身物已还回洞府", Color(1.0, 0.5, 0.4))
	print("[raid] 断线（没收到关房通知）：按中途退出处理，背包 %d 件留不住，心得 %.0f 留下 %.0f" % [bag.size(), ins, keep])
	await get_tree().create_timer(4.5, true, false, true).timeout
	player.melee.hp = player.melee.HP_MAX
	level.exit_requested.emit()


## 2026-11-20 七点之二：房间散了 / 断线时正在渡劫——这一场就地收场作废（布阵灵石已扣不退，破境丹、境界都不动），放出界面再结算。
## 不收场的话界面一直藏着看不到结算，劫雷落完还会在背包入库之后再吃一次破境丹
func _abort_trib() -> void:
	if not _in_trib:
		return
	if is_instance_valid(_trib):
		if _trib.finished.is_connected(_on_trib_done):
			_trib.finished.disconnect(_on_trib_done)
		_trib._end()
	_trib_to = -1
	_trib_free = false
	_end_trib()


# ---------- 结算 ----------

func _finish(success: bool) -> void:
	if not running:
		return
	running = false
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	bag.append_array(_eat_q)      # 一键服丹还没服完的放回背包
	_eat_q.clear()
	var value := bag_value()
	var items := bag.duplicate()
	var lost_gear := gear.duplicate()
	if not success and net_on() and not (items + gear).is_empty():
		# 联机里陨落：背包和法宝变成一只储物袋留在原地，房间里谁先开归谁
		var dp := player.global_position
		_drop_chest(Vector3(dp.x, _floor(dp.x, dp.z, dp.y + 0.5), dp.z), items + gear, "%s 的储物袋" % net.my_name)
	if not success and net_on() and _killer > 0 and run_t - _killer_t < 10.0:
		net_send("§k", str(_killer))      # 2026-11-25 W4：死前 10 秒内被真人打过 → 告诉他记一次击败（老版本不认 §k，照旧忽略）
	if kills > 0:
		Profile.add_stat("kills", kills)      # 2026-11-25 W4：本局击杀（怪 + AI 修士）记进战绩，end_raid 前写（end_raid 会存盘）
	## 2026-11-20 数值框架：心得结算——撤离成功全数化为修为（2026-11-23 起到了瓶颈照收、突破时结转，只有结转也存满了的才散掉）；陨落 / 困死只留 Prog.DEATH_KEEP 成（现在是 0）。
	## 房主关房（room_collapsed）照撤离成功走这里；没收到关房通知就断线的（room_lost）不走这里，心得 × DEATH_KEEP。修为先写进存档，end_raid 不再传 lv / xp
	if _ins_fx != null and is_instance_valid(_ins_fx):
		_ins_fx.clear()
	var ins := insight
	var keep := ins if success else ins * Prog.DEATH_KEEP
	var ins_gain := 0.0
	var ins_ups := 0
	if keep > 0.0:
		var st := Prog.profile_add_xp(keep)
		ins_gain = float(st["used"])
		ins_ups = int(st["ups"])
	insight = 0.0
	insight_shown = 0.0
	_sync_cult()
	var inh := _inh_settle(success)      # 2026-11-26 上古传承：熟练经验全收；材料 / 碎片撤离全收、身死留一半（先存一次盘，end_raid 再存）
	var fjr := FjWorld.settle(self, success)      # 2026-12-01 法诀：功法撤离全部入库；身死全部从身上掉在原地（联机里别人捡得到）
	var res := Profile.end_raid(success, items, ring, gear, player.realm_idx, -1, 0.0)
	stash_total = Profile.lingshi()
	if success:
		Vfx.breakthrough(player.global_position, Color(0.4, 1.0, 1.0), 1.0)
		Sfx.play("ascend", -2.0, 1.0)
	else:
		bag.clear()
		gear.clear()
		Combat.slowmo(0.15, 0.6, 0.8)
		Vfx.death_burst(player.center(), Color(1.0, 0.3, 0.25))
	hud.show_result(success, items, value, kills, stash_total, {"res": res, "lost_gear": lost_gear, "ring": ring.duplicate(),
			"ins": ins, "ins_gain": ins_gain, "ins_ups": ins_ups, "ins_lost": ins - ins_gain, "lv": lv, "inh": inh, "fj": fjr})
	print("[raid] 法诀结算：%s 入库 %d 件 掉落 %d 件" % ["撤离" if success else "陨落", (fjr["got"] as Array).size(), (fjr["lost"] as Array).size()])
	print("[raid] 传承结算：%s 熟练 +%.0f（%s Lv%d → Lv%d）材料 %s 碎片 %s 丢失材料 %s 碎片 %s" % ["撤离" if success else "陨落", float(inh.get("exp_v", 0.0)),
			str(inh.get("exp_id", "")), int((inh.get("exp", {}) as Dictionary).get("lv0", 0)), int((inh.get("exp", {}) as Dictionary).get("lv1", 0)),
			str(inh.get("mats", {})), str(inh.get("shards", [])), str(inh.get("lost_mats", {})), str(inh.get("lost_shards", []))])
	print("[raid] 结算：%s 带出 %d 件 价值 %d 击杀 %d 洞府灵石 %d 丢失法宝 %d 储物戒 %d 件 心得 %.0f → 修为 +%.0f（升 %d 级，散去 %.0f）Lv.%d" % [
			"撤离成功" if success else "陨落", items.size() if success else 0,
			value if success else 0, kills, stash_total, 0 if success else lost_gear.size(), ring.size(), ins, ins_gain, ins_ups, ins - ins_gain, lv])
	await get_tree().create_timer(4.5, true, false, true).timeout
	player.melee.hp = player.melee.HP_MAX
	level.exit_requested.emit()


func _process(dt: float) -> void:
	_tick_inh_fl(dt)
	if not running:
		return
	_sync_shown()
	_watch_cine()
	if _in_trib:
		# 雷劫期间：局内时间、刷怪、拾取、撤离都停住，只管天色（新图的天色归 ex_level 管）
		if not geo.own_atmo:
			_blend_atmosphere(dt)
		# 元婴雷劫后面还接着一段结婴过场：过场放完再解冻怪物、恢复界面
		if not is_instance_valid(_trib) and YuanyingCine.playing == null:
			_end_trib()
		return
	## 2026-11-23：渡劫失败后 _trib_hold 秒内不起劫；身上还有本境丹时也缓几秒、一键服丹排着队时等服完（突破以后就服不了了）。GM 渡劫不等
	if _trib_hold > 0.0:
		_trib_hold -= dt
		if _trib_hold <= 0.0 and _trib_to < 0 and _at_cap():
			# 2026-11-23：渡劫失败后修为结转还在、照样卡在瓶颈——不自己再起劫（不然隔一分钟就扣一次布阵灵石），等玩家服丹时由 _cult_changed 再起
			hud.toast("心境已稳，服一颗丹即可再引雷劫", Color(1.0, 0.86, 0.45))
	if _trib_to >= 0 and (_trib_free or (_trib_hold <= 0.0 and _eat_q.is_empty())):
		_try_start_trib()
		if _in_trib:
			return
	run_t += dt
	_solo_t += dt
	_full_t -= dt
	if geo.own_atmo:
		_fixed_region_tick(player.global_position)
	else:
		_blend_atmosphere(dt)
	_update_pickups(dt)
	if camps != null:
		camps.frame()
	# 一键服丹：一颗颗出队。2026-11-23：瓶颈时照服（结转），结转也存满了才停、剩下的放回背包；排队时境界变了服不了的也放回去
	if not _eat_q.is_empty():
		_eat_t -= dt
		if _eat_t <= 0.0:
			_eat_t = EAT_GAP
			if _xp_full():
				hud.toast("修为已满，先去渡劫，余下 %d 颗放回背包" % _eat_q.size(), Color(1.0, 0.75, 0.45))
				bag.append_array(_eat_q)
				_eat_q.clear()
			else:
				var it: Dictionary = _eat_q.pop_front()
				if _edible(it):
					_eat_one(it)
				else:
					bag.append(it)
	var hurt_now := player.melee.hp < _last_hp - 0.01
	_update_extract(dt)
	if not running:
		return
	# 搜点读条（法宝「识」加快）
	search_k = search.step(dt, player.global_position, hurt_now, 1.0 + float(fx["seek"])) if is_instance_valid(search) else 0.0
	if player.melee.hp <= 0.0:
		_finish(false)
		return
	# 脱战 5 秒后缓慢回血（法宝「养」加快）
	if player.melee.hp < _calm_hp - 0.01:
		_calm_t = 5.0
	_calm_hp = player.melee.hp
	_calm_t -= dt
	# 2026-11-20 夜：脱战回复 1.5 → CS.CALM_REGEN（4）每秒；空战时由空战自己的回复（6 / 秒）管，这里不再叠上去
	if _calm_t <= 0.0 and player.melee.hp < player.melee.HP_MAX:
		# 空战里基础那份由空战自己回（6 / 秒），这里只补「养」法宝的加成
		var base_regen := 0.0 if player.st == Player.St.AIR else CS.CALM_REGEN
		player.melee.hp = minf(player.melee.hp + (base_regen + CS.CALM_REGEN * float(fx["vital"]) * 1.5) * dt, player.melee.HP_MAX)
		_calm_hp = player.melee.hp
		_last_hp = maxf(_last_hp, player.melee.hp)
	reveal_t = maxf(reveal_t - dt, 0.0)
	for i in range(pings.size() - 1, -1, -1):
		pings[i][2] = float(pings[i][2]) - dt
		if float(pings[i][2]) <= 0.0:
			pings.remove_at(i)
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.4
		var p := player.global_position
		if geo.loop:
			_reimage(p)
		_update_here(p)
		if is_instance_valid(search):
			search.reveal_t = reveal_t
			search.tick(p, float(fx["seek"]))
		_update_bosses(p)
		_director(p)
		_update_rivals(p)
		_update_allies(p)
		_timeline()
		if not running:
			return
	hud.boss = _boss_near if is_instance_valid(_boss_near) else null
