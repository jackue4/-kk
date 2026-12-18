extends Node3D
## 搜打撤玩法管理器（挂在关卡 meadow_level.gd 下，场景是方块世界 block_world.gd）。核心循环：
##   进图 → 探索各区域、打小怪 / 精英 / Boss / 其他修士（AI）→ 捡装备、丹药、材料塞进背包（有格数上限）
##   → 杀怪涨等级、修为满了自动突破境界，去更危险的区域搜更值钱的东西 → 找到「还亮着」的传送阵读条撤离，带走背包里的东西；
##   中途陨落则背包清空。
## 2026-11-20 搜打撤三档改造（物品表 raid_items.gd、局外存档 raid_profile.gd、搜点 raid_search.gd、洞府界面 abode_ui.gd）：
##   · 备战：进图带着洞府里佩戴的法宝（最多 3 件，各有一项被动：攻 / 守 / 识 / 养）和随身丹符；死了法宝、背包全丢，储物戒里的保住
##   · （大境界突破原来要破境丹 + 布阵灵石 + 雷劫；2026-12-10 整套删了：修为满了自动进下一境界，见 _cult_changed / _try_realm_up）
##   · 搜：地图上固定的陶罐 / 灵药圃 / 坟冢 / 禁制宝库 / 宗门宝罐，站旁边自动读条
##   · 撤：一局 20 分钟（禁地将闭）；古传送阵（每局随机亮 2 座，另有 1 座要献灵石）/ 首领阵（打掉巢穴首领才亮）/
##     第 10 分钟的空间裂隙（只开 2 分钟）/ 破界符（原地起阵、会暴露位置）；第 15 分钟起传送阵一座座熄灭，20 分钟困死在里面
##   · 背包按格算（灵材占 2 格）；满了自动拿不值钱的换值钱的；结算后东西进洞府仓库、灵石能在坊市花
## 区域（raid_data.gd）：草原在中间，北 黄枫谷 / 东 血色禁地 / 南 云梦山 / 西 坠魔谷，越往后区域等级越高。
## 数值（2026-11-20 数值框架，数都在 progression.gd）：
##   · 局内等级 lv / xp 就是存档里的修为（Profile.cult），主角每级生命 +30%、伤害 +20%；每 3 级突破一个大境界
##   · 2026-12-04 起不吃丹了（用户：「大世界打怪升级」）：杀怪当场涨修为（每局有上限、天道压制打折），死了也不丢；修为丹 / 回春丹 / 打坐全删；2026-12-10 破境丹、渡劫也删了
##   · 怪的等级、掉落价值看「地点」（区域 + 深度，按刷新点算），不再随局内时间涨；巢穴首领打掉后那座巢穴空十分钟再来新的
##   · 刷怪导演：每秒攒点数（主角所在处越深越快），隔几秒在主角周围按点数买一拨怪；点数够多时买精英（点数 ×6、生命 ×4、伤害 ×2）
##   · 天道压制：境界高出所在区域时，心得打折（只在本机折算，PvP 不压）。2026-11-23 起不再压伤害（高境界回低区就是割草）
## 2026-11-23 数值重构（对标 Hammer，规格 _tasks/numbers_rework_20261123/numbers_spec.md）：怪的血 / 攻 / 防按「区域境界档」的量级（CS.mob_scale），
##   伤害走 Hammer 的 攻² / (攻 + 3.5·防)：主角打怪 player_dmg_vs、怪打主角 to_player_from 都要知道目标（_target_scale：区域 + 等级的纯函数，木偶两边算的一样）；
##   PvP 另一套（CS.pvp_hit：发出去的是条上点数）；心得按怪的区域档放大（kill_exp / add_insight 都带区域 ri）
##   · 每隔两三分钟来一次「天地异动」：一头游荡 Boss 找上门；各区域巢穴里另有镇守的 Boss（远处看得见光柱）
## 其他修士（AI，air_foe.gd）：主角周围常驻五六个，自己到处飞、找怪打；红名的见人就动手（同时最多两个围上来），
##   白名的各刷各的，被打了才翻脸。击败后掉储物袋。
## 手机端开销：怪是三次绘制调用的方块、没有骨架和碰撞体；拾取 / 撤离 / 生成都是按距离的简单判断，分摊到 0.4 秒一次。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Aid := preload("res://scripts/boss_aid/ba_aid.gd")      # 2026-12-15 BA-01 巢穴首领的 AI 助战
const Mob := preload("res://scripts/raid_mob.gd")
const Gear := preload("res://scripts/gear/gear.gd")      # 2026-12-10 装备系统（暴击 / 兵器伤害 / 套装效果）
const Crit := preload("res://scripts/crit.gd")      # 2026-12-14 通用暴击
const Pickup := preload("res://scripts/raid_pickup.gd")
const AirFoe := preload("res://scripts/air_foe.gd")
const AllyTeam := preload("res://scripts/ally_team.gd")     # AI 道友的大脑、分配和联机同步（2026-11-20 重做）
const RaidHud := preload("res://scripts/raid_hud.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Combat := preload("res://scripts/combat.gd")
const YuanyingCine := preload("res://scripts/yuanying_cine.gd")
const Broadcast := preload("res://scripts/realm_broadcast.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Search := preload("res://scripts/raid_search.gd")
const ShenShi := preload("res://scripts/shen_shi.gd")      # 神识：被动探明 + 点小地图主动一扫（2026-11-23）
const Camps := preload("res://scripts/raid_camps.gd")      # 2026-11-21 固定刷怪点（世界的一部分，不再围着人刷）
const Prog := preload("res://scripts/progression.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")      # 2026-12-17 武器经验
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")      # 2026-12-17 武器等级 → 技能开放 / 成长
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
const WorldClock := preload("res://scripts/world/world_clock.gd")      # 2026-12-10 常驻世界：系统时钟 / 按图的种子 / 哪些图是常驻的
## 2026-11-25 主干解耦（W2a，_tasks/decouple/CONTRACT.md 第 4 节）：同一个管理器也挂在新两关（ex_level.gd：沙海古墟 / 天工秘所）上跑修仙玩法。
##   世界几何的差别收进 geo（点表、分档、深度）。2026-12-10 木兰草原 / 沙海 / 天工都删了，现在只有涩谷 city_raid/city_geo.gd、旧金山 sf_raid/sf_raid_geo.gd，
##   都是 fixed（点表）、不循环、天色归关卡（own_atmo）；大世界那套（raid_geo.gd / ex_geo.gd、区域天色、循环换像、老巢穴、老导演）跟着删了。
##   剩下的 `if geo.fixed:` 判断恒为真。巢穴首领挂 ExBoss 技能大脑、归属走房主仲裁（net.ex_boss_*），见「新图首领」一节
const ExBoss := preload("res://scripts/ex/ex_boss.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const UiStyle_GOLD := Color(0.86, 0.71, 0.40)
## 2026-11-23 AI 修士 / 道友换到新曲线（规格第 12 节）：道友气血 = ALLY_HP_UNITS 个「同级兽一下的名义攻击」（同级被兽打 72 下倒，同以前）；
## 修士 / 道友打怪 = AI_PREY_K × 同级主角一个招式单位的伤害（修士按它自己的区域档量级，道友按主角的等级；道友的大脑再 × DMG_K）
const ALLY_HP_UNITS := 39.6
const AI_PREY_K := 0.6

const BROADCAST_Y := 0.3       # 全屏播报的横幅中线在屏幕高度的几成处（左上角的信息牌下面、画面正中偏上）
const EXTRACT_R := 6.0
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
##   不再有「第 15 分钟起逐个熄阵」
##   2026-12-10 常驻世界（_world_map）：没有 RAID_LEN 这个局时长，只剩传送阵轮换 / 空间裂隙
const RAID_LEN := 1200.0
const RIFT_LEN := 120.0
const ROT_PERIOD := 300.0
const RIFT_PERIOD := 600.0
const RIFT_PHASE := 420.0
const ROT_WARN := 30.0

var level: Node3D            # MeadowLevel（大世界）/ ex_level.gd（新两关）
var geo: RefCounted = null   # 世界几何转接（建管理器的关卡转接先塞好：city_raid/city_geo.gd / sf_raid/sf_raid_geo.gd）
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
var _fixed_layer := ""        # 新图：主角在哪一层（换层时题字、重置压制 / 越档提示）
var _cine_seen: Variant = null   # 已经接上播报的那场结婴演出
var _bc: Node = null             # 等着亮出来的全屏播报
var extract_k := 0.0          # 撤离读条 0~1
var extract_kind := ""        # 正在读条的那座阵是哪种（EX_KINDS）
var search_k := 0.0           # 搜点读条 0~1
var stash_total := 0          # 洞府里的灵石（结算界面显示）
var gear: Array = []          # 穿着的装备（2026-12-10 起鉴定过的永远不丢，见 raid_profile.gd）
var ring: Array = []          # 储物戒（死了也保住）
var fx: Dictionary = Gear.fx_empty()   # 装备属性加起来（Gear.fx：atk / guard / seek / vital + 暴击 / 兵器伤害 / 套装…）
var _bulwark_t := 0.0         # 壁垒 4 件：格挡 / 护体成功后还剩几秒减伤
var _chant_t := 0.0           # 咏唱 4 件：法术回转完后还剩几秒增伤
var _chant_was := false
var _ev_hooked := false
var search: Node3D            # raid_search.gd
var shenshi: Node3D           # shen_shi.gd（神识）
var camps: RefCounted         # raid_camps.gd：固定刷怪点（点表模式，恒开）
var reveal_t := 0.0           # 寻宝符还亮几秒
var pings: Array = []         # 小地图上闪的点：[位置, 种类 0 别人撤离 / 1 裂隙 / 2 宝库破禁, 剩余秒数]
var _rift_on := false
var _solo_t := 0.0            # 单人时的房间时间（联机用 net.room_t）
var _solo_seed := 0           # 单人时的轮换种子（联机用房主的 net.seed_v）
var _rot_k := -1              # 现在是第几轮传送阵
var _warned := {}             # 时间线上已经播过的提示
var _ex_ping_t := 0.0
## 掉落物不再自动拾取（2026-11-20）：走到 PICK_R 米内，屏幕右侧一件一张小卡片（图标 + 名字，raid_hud.gd），点卡片拾取
const PICK_R := 3.6
const INH_MAGNET_R := 4.2       # 2026-11-27 上古传承：地上的传承材料 / 碎片（图标掉落）走到这么近就自己飞过来记账（不占格、不用点拾取）
const INH_MAGNET_UP := 10.0     # ……水平距离算；人（身体中心）比掉落物高不超过这么多也吸（空战悬空 / 化龙飞着打）
const INH_MAGNET_DOWN := 3.0    # ……人比掉落物低不超过这么多（站在台阶下面）
var near_loot: Array = []       # 离得够近的掉落物（近的在前，最多 3 个）
var lv := 1                   # 局内等级（2026-11-20 起 = 存档里的修为等级，_sync_cult 从 Profile 抄过来）
var xp := 0.0                 # 当前等级已攒的经验（同上）
var run_t := 0.0              # 局内时间（秒）：每个人从自己进图算（联机中途加入也有完整的 20 分钟）
## 本局杀怪涨了多少修为（2026-12-04 起杀怪当场进修为，这里只是记账：每局上限 insight_cap、结算界面报数；变量名沿用当年的「心得」）
var insight := 0.0
var _insight_full := false    # 「本局修为已满」提示过了
var _save_t := 0.0            # 2026-12-04：杀怪涨的修为隔一会儿存一次盘（中途关游戏 / 崩了也不丢）
## 2026-11-20 数值框架：主角所在处（0.4 秒更新一次，界面和刷怪导演读）
var here_depth := 0.0         # 深度 0 边缘 → 1 巢穴一带
var here_lv := 1              # 这里的怪几级
## 2026-11-23 数值重构：主角所在处的区域 / 怪的境界档（Prog.mob_tag）。界面的危险色、越档提示、找不到目标时的伤害兜底都读它
var here_ri := 0
var here_tag := 0
var _tag_told := -1           # 进了这一区之后已经按哪一档提示过「境界不足」（换区重置）
## 2026-11-23：最近一次 player_dmg_vs 的「实伤 / 原始伤害」（hud.gd 的连击伤害按它折成和飘字同一个口径）
var dmg_ratio := 1.0
var _carry_told := false      # 「同行道友境界高出此地，心得打折」提示过了
## 2026-11-20 数值框架：天道压制（境界高出所在区域）；只在本机折算心得（2026-11-23 起不再压伤害），不改怪的等级 / 血量
var sup_gap := 0
var _sup_told := 0            # 进了这一区之后已经按几档压制提示过
## 普通小怪倒下时掉一件东西的几率（2026-11-20 晚：0.55 → 0.2。怪加密以后一局杀得多了一倍，按原来的几率一局要掉上百件，背包才 12 格，
## 满地都是捡不完的东西；精英 / 首领的箱子不变）
const KILL_DROP := 0.2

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
var _killer := 0                # 最近打中我的玩家（我要是死了，背包归他）
var _killer_t := -99.0
## 2026-12-10 不再渡劫：修为跨进了新境界（存档里已经升了）→ 等主角手上没有演出（大招 / 光遁 / 对波）再换境界、放升阶特效
var _realm_up := -1             # 等着换的境界（-1 = 没有）
var _realm_pw0 := 0.0           # 换境界前的战力（飘「战力 A → B」用）
var _cine_hold := false         # 结婴演出在播：怪定住、局内时间停（演出放完 _end_cine_hold）
var _credits := 140.0          # 只剩自检开关：压到 < -1000（或 _wave_t 拉到 > 900）= 刷怪点不建新怪（cel_shot / city_raid_test / promo 在设）
## 修为光点（insight_fx.gd）：杀怪那一刻修为就记上了；信息牌上本局修为显示的是 insight_shown——光点飞到身上才加，跟着一颗颗往上跳
var insight_shown := 0.0
var _ins_fx: Node = null
var _orb_fx: Node = null        # 2026-11-30 拾取光圈（loot_orb.gd）：飞到了才在顶部弹「获得」
var n_spilled := 0              # 自检用：开箱爆出来过几件
## 2026-11-26 上古传承：本局拿到的启灵材料 {shougu / lingjing / guhun: n} 和各阶碎片（不占背包格，结算时按成败入账）
var inh_mats := {}
var inh_shards: Array = [0, 0, 0, 0, 0]      # §十八：局里捡的五阶碎片 [凡, 灵, 玄, 天, 神]
var _inh_fl: Array = []         # 头顶「传承熟练 +N」飘字 [{label, t, v}]
var _inh_warm := 3              # 头几帧把飘字要用的字排一遍
var _wave_t := 2.5             # 同上（audio_director / promo 在设）；老导演的波次计时，导演删了
var _rival_t := 1.0
var _feed_t := 4.0
var _names: Array = []
var _allies: Array = []       # AI 队友（匹配不到真人时补位）
var ally_team: AllyTeam = AllyTeam.new()


func _ready() -> void:
	_rng.randomize()
	FjStore.bag_reset()      # 2026-12-01 法诀：这一趟的功法背包从空开始
	# geo 由建管理器的关卡转接先塞好（涩谷 city_raid.gd → city_geo.gd、旧金山 sf_raid.gd → sf_raid_geo.gd；都是 fixed）
	map_id = str(geo.map_id)
	region = geo.region_of(level.spawn_point())      # 主角这时还没挪到出生点（main 在关卡进树之后才摆），按出生点算
	_env = level.env
	_sun = level.sun
	_mob_root = Node3D.new()
	add_child(_mob_root)
	_names = Data.AI_NAMES.duplicate()
	_names.shuffle()
	# 修为接着存档里的（离线收益也算）；存档的等级不在当前境界那三级里就从境界起点算
	_sync_cult()
	insight = 0.0
	insight_shown = 0.0
	_save_t = 0.0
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
	_solo_seed = _rng.randi() & 0x7fffffff
	_setup_pois()
	_update_here(player.global_position)
	if net_on() or (net != null and bool(net.get("migrating"))):      # 2026-12-10 常驻世界：载入时正赶上换人撑联机（net 这会儿断着）也先挂上，换完 net 重新接上
		net.enter_world(self)
		## 2026-11-20 数值框架：局内时间各算各的（不再继承房主的 run_t）；巢穴会重生，也不再继承房间里「已打掉」的永久状态（net.cleared）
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
	# 刷怪点恒开、用关卡的点表（geo.camp_points）；老导演（spawn_wave）随木兰草原删了。自检要压住刷怪就照旧把点数压成负的（_credits）
	camps.use_points(geo.camp_points(), map_id)
	hud = RaidHud.new()
	hud.font = font
	hud.mgr = self
	hud.touch = mobile
	add_child(hud)
	player.melee.hp = player.melee.HP_MAX
	_last_hp = player.melee.hp
	var sp0: Vector3 = level.spawn_point()
	region = geo.region_of(sp0)
	_fixed_layer = str(geo.layer_of(sp0))
	hud.title(geo.map_name(), _place_sub(str(geo.layer_name(sp0)), sp0), TITLE_DOT)
	# 2026-12-17 负责人：进关卡右上角一堆说明（空手入境 / 想待多久待多久 / 禁地几分钟封闭）太繁琐，不要了，只留地名提示


## 穿的装备变了：重算属性。announce = 局内换了装备（2026-11-23 照 Hammer 提示一下战力变化）
func _recalc_fx(announce := false) -> void:
	var pw0 := CS.power(player.realm_idx, lv, fx) if announce else 0.0
	fx = Items.fx_total(gear, lv)
	_gear_meta()
	if announce:
		_power_toast(pw0, CS.power(player.realm_idx, lv, fx))


## 2026-12-10 装备：别的系统要用的数挂在主角身上（meta，免得改 player.gd）——
##   gear_mp_k 能量回复倍数（air_caster）、gear_morph 变身充能（fruit_layer 冷却 ÷ 1+它）、gear_sym4 共生 4 件（变身 +3 秒、击败续时）、
##   gear_chant4 咏唱 4 件（fj_caster 回转 ×0.7）
func _gear_meta() -> void:
	if player == null:
		return
	player.set_meta("gear_mp_k", 1.0 + float(fx.get("energy", 0.0)))
	player.set_meta("gear_morph", float(fx.get("morph", 0.0)))
	player.set_meta("gear_sym4", Gear.has4(fx, "symbiosis"))
	player.set_meta("gear_chant4", Gear.has4(fx, "chant"))
	if not _ev_hooked and player.melee != null:
		_ev_hooked = true
		player.melee.combat_event.connect(_on_gear_event)


## 壁垒 4 件：格挡 / 弹反 / 完美闪避 / 空战护体成功 → 4 秒减伤
func _on_gear_event(kind: String, _info: Dictionary) -> void:
	if kind in ["block", "parry", "perfect_dodge", "air_guard", "air_parry"] and Gear.has4(fx, "bulwark"):
		_bulwark_t = 4.0


## 每帧：壁垒 / 咏唱计时
func _gear_tick(delta: float) -> void:
	_bulwark_t = maxf(_bulwark_t - delta, 0.0)
	_chant_t = maxf(_chant_t - delta, 0.0)
	var fj: Node = player.fajue if player != null else null
	var rc := fj != null and bool(fj.get("recharging"))
	if _chant_was and not rc and Gear.has4(fx, "chant"):
		_chant_t = 3.0      # 回转刚转完
	_chant_was = rc


## 共生 4 件：变身中每击败一个敌人变身 +1 秒（这一回最多 +5）
func _sym_kill() -> void:
	if not Gear.has4(fx, "symbiosis") or player.fruit == null or not bool(player.fruit.get("active")):
		return
	var add := float(player.fruit.get_meta("sym_add", 0.0))
	if add >= 5.0:
		return
	player.fruit.set("fruit_t", float(player.fruit.get("fruit_t")) + 1.0)
	player.fruit.set_meta("sym_add", add + 1.0)


## 现在手上这把的伤害加成（拳 / 剑 / 法术；变身中 = 变身伤害）
func _wpn_dmg() -> float:
	if player == null:
		return 0.0
	if player.fruit != null and bool(player.fruit.get("active")):
		return float(fx.get("dmg_morph", 0.0))
	match player.weapon:
		"sword":
			return float(fx.get("dmg_sword", 0.0))
		"fajue":
			return float(fx.get("dmg_spell", 0.0))
	return float(fx.get("dmg_fist", 0.0))


## 打怪的伤害倍数：兵器伤害 + 套装 4 件（突击 / 铁拳 / 咏唱 / 刃舞）+ 暴击。暴击 / 追斩记在 Gear 的静态旗上，raid_mob 取走去飘字
func _gear_mult(t: Object, d: float) -> float:
	var k := 1.0 + _wpn_dmg()
	if Gear.has4(fx, "assault") and t != null and is_instance_valid(t):
		var hm: Variant = t.get("hp_max")
		var hv: Variant = t.get("hp")
		if hm != null and hv != null and float(hm) > 0.0 and float(hv) / float(hm) > 0.7:
			k += 0.25
	if Gear.has4(fx, "ironfist") and Gear.hit_heavy and player.weapon == "fist":
		k += 0.4
	if Gear.has4(fx, "chant") and _chant_t > 0.0 and player.fajue_mode():
		k += 0.35
	if Gear.has4(fx, "bladedance") and player.weapon == "sword" and d > 0.0 and randf() < 0.3:
		k += 0.5      # 追斩一次（50%）：并进这一下
	if d > 0.0:
		k *= Crit.roll(float(fx.get("crit_rate", 0.0)), float(fx.get("crit_dmg", 0.0)))      # 2026-12-14：掷暴击统一走 scripts/crit.gd（暴了它把 Gear.crit_flag 置上）
	return k


## 2026-11-23 战力变化的提示（Hammer 的战力面板：升级、突破、换法宝都给一句「战力 A → B」）
func _power_toast(a: float, b: float, prefix := "") -> void:
	if hud == null or absf(b - a) < 0.5:
		return
	hud.toast("%s战力 %s → %s" % [prefix, NumFmt.fmt(a), NumFmt.fmt(b)], Color(1.0, 0.86, 0.5) if b >= a else Color(0.85, 0.8, 0.75))


func _ground(x: float, z: float) -> float:
	return level.ground(x, z)


## 掉落 / 搜点 / 撤离点 / 储物袋的落脚高：地形 + 实心盒子的顶面（y 给脚高 +0.5：楼上 / 塔上的别掉到楼下）
func _floor(x: float, z: float, y := INF) -> float:
	return float(geo.floor_y(x, z, y))


## 怪的脚下多高（raid_mob.floor_fn）：认关卡的实心盒子（台基 / 断墙 / 楼板），按怪现在的脚高问
## （2026-11-25 T_maps：原来只认地形，刷在台基 / 断墙顶上的怪会沉到地形高度、整个埋在盒子里；两格以内的台阶也是穿过去而不是走上去）
func _mob_floor_fn(m: Node3D) -> Callable:
	return func(x: float, z: float) -> float:
		var y := m.global_position.y if m.is_inside_tree() else m.position.y
		var f := float(level.call("floor_at", x, z, y + 0.5))
		var w: Variant = level.get("world")      # 2026-12-10 LV-90：旧金山关卡没有 world
		if f - y > 6.0 and w != null and (w as Object).has_method("ceil_at") and f > float((w as Object).call("ceil_at", x, z)) - 1.0:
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
	return str(geo.where_name(region, player.global_position))


const TITLE_DOT := Color("ffd98a")          # 地名提示里分隔点的颜色

## 这一带的推荐战力（2026-12-16 用户：「补充一下推荐战力，这样比等级更直观」）：和玩家牌上的战力同一个公式，
## 取「这一圈最低那级、光身」的主角——数值表的基准就是同级光身打得动（段首同级怪 4 下一只）；到了这个数就能进来打
func rec_power(p: Vector3) -> float:
	var l := int((geo.zones[int(geo.tier_of(p))]["lv"] as Array)[0])
	return CS.power(Prog.realm_of(l), l, {})


## 地名提示的小字（富文本）：lead（进图时 = 出生的这一层，换地方时 = 图名）+ 推荐战力；自己的战力够 = 淡金，不够 = 红
func _place_sub(lead: String, p: Vector3) -> String:
	var need := rec_power(p)
	var short := CS.power(player.realm_idx, lv, fx) < need
	return "%s · 推荐战力 [color=%s]%s[/color]" % [lead, "#ff8a7a" if short else "#ffe3a6", NumFmt.fmt(need)]


# ---------- 数值 ----------

## 兼容（cel/cel_shot.gd 在用）：region 区域「中等深度」处的怪是几级。刷怪一律按刷新点算（_level_in）
func enemy_level(ri: int) -> int:
	return Prog.mob_level(clampi(ri, 0, 4), 0.5)


## 2026-11-20 数值框架：pos 处的深度（0 边缘 → 1 巢穴一带），区域 ri 要和 pos 对得上
func depth_of(ri: int, pos: Vector3) -> float:
	return float(geo.depth_of(ri, pos))


## 2026-11-20 数值框架：区域 ri 里 pos 处刷出来的怪是几级（巢穴首领、游荡首领在这上面另加）
func _level_in(ri: int, pos: Vector3) -> int:
	return Prog.mob_level(clampi(ri, 0, 4), depth_of(ri, pos))


## 2026-11-20 数值框架：主角所在处的深度 / 怪的等级 / 天道压制（0.4 秒一次；进了会被压制的区域提示一次）
func _update_here(p: Vector3) -> void:
	here_depth = depth_of(region, p)
	here_lv = Prog.mob_level(region, here_depth)
	here_ri = region
	here_tag = Prog.mob_tag(region, here_lv)
	sup_gap = Prog.suppress_gap(player.realm_idx, region)
	if sup_gap > _sup_told:
		_sup_told = sup_gap      # 2026-12-17：「段位压制」那条提示删了（进图就弹，太繁琐）；修为照样打折
	## 2026-11-23 越档提示：这里的妖兽高出自己的境界（新曲线下高一档 ×5，一下就掉满条），往高一档走一次提示一次，换区重置
	if here_tag > player.realm_idx and here_tag > _tag_told and hud != null:
		_tag_told = here_tag
		hud.toast("此地怪物已是%s级，段位不足，一击即倒" % Realm.LIST[clampi(here_tag, 0, Realm.count() - 1)]["name"], Color(1.0, 0.42, 0.32))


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
	Gear.crit_flag = false
	var r := CS.raid_hit(d, player.realm_idx, lv, float(fx["atk"]), _target_scale(t, CS.ATK_K_MOB))
	if d > 0.0:
		dmg_ratio = r / d * (1.0 + _wpn_dmg())
	return r * _gear_mult(t, d)      # 2026-12-10 装备：兵器伤害 / 套装 / 暴击


## 怪 t 的原始伤害 → 打在主角 100 点血条上的值（2026-11-23：先过主角的防御系数——怪的攻量级越高减得越少；再按主角气血折条、乘「守」）。
## 生成时绑定：m.atk_out = to_player_from.bind(m)
func to_player_from(d: float, t: Object) -> float:
	var v := CS.to_bar(d, lv, float(fx["guard"]), _target_scale(t, CS.ATK_K_MOB)) * _gear_taken_k()
	# 2026-11-25 W4（W2b 请求）：新图首领单下封顶（ExBoss 在木偶上也写了 meta hit_cap）——别人名下的首领打我走 net_take_hit 到这里，同 extract_manager
	if t != null and is_instance_valid(t) and t.has_meta("hit_cap"):
		v = minf(v, float(t.get_meta("hit_cap")))
	return v


## 2026-12-10 装备：受伤倍数（壁垒 4 件护体后 4 秒 −30%、归途 4 件撤离读条中减半）
func _gear_taken_k() -> float:
	var k := 1.0
	if _bulwark_t > 0.0:
		k *= 0.7
	if extract_k > 0.0 and Gear.has4(fx, "homebound"):
		k *= 0.5
	return k


## 杀一只区域 ri 里 mob_lv 级、经验系数 k 的怪折成的心得（main.gd 的 --raid-realm 自检也在用）。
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
		hud.toast("同行道友境界高出此地，修为 ×%d%%" % roundi(Prog.SUPPRESS_GAIN * 100.0), Color(0.95, 0.62, 0.45))
	return Prog.SUPPRESS_GAIN


## 联机：别的玩家在我这边的木偶（没有 / 已经掉线返回 null）
func _remote(id: int) -> Node3D:
	if net == null or id <= 0:
		return null
	var r: Variant = (net.remotes as Dictionary).get(id)
	if r == null or not is_instance_valid(r):
		return null
	return r as Node3D


## 2026-11-20 数值框架：本局心得的上限（按当前境界；局内突破后跟着涨）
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
	# 2026-12-17 武器经验（weapon_xp/wx.gd，【需人工确认】服务端算 / 校验以后补）：手里那把攒，口径同传承熟练
	if player != null:
		var wa: Array = WX.award(str(player.weapon), inh_k if inh_k >= 0.0 else k, kind == 2 and not rival,
				Prog.suppress_gap(player.realm_idx, ri) > 0)
		if int(wa[0]) > 0:
			_save_t = maxf(_save_t, 0.01)
		if int(wa[2]) > int(wa[1]):
			_wpn_lv_up(str(player.weapon), int(wa[1]), int(wa[2]))      # 2026-12-17 武器升级：解锁新技能 / 属性成长（weapon_xp/wx_skill.gd）
	var cap := insight_cap()
	var got := minf(kill_exp(mob_lv, k, ri), maxf(cap - insight, 0.0))
	## 2026-12-04 杀怪当场进修为（写进存档的修为，Prog.profile_add_xp：2026-12-10 起没有瓶颈，满了就升、跨境界也升）。
	## 本局账上记实际涨上的，光点 / 飘字也按这个数；升级 / 换境界走 _cult_changed
	var lv0 := lv
	if got > 0.0:
		got = float(Prog.profile_add_xp(got)["used"])
		_sync_cult()
		_save_t = maxf(_save_t, 0.01)      # 有没存的修为：_process 里过一会儿存盘
	insight += got
	if got > 0.0:
		if from.is_finite() and _ins_fx != null and is_instance_valid(_ins_fx):
			_ins_fx.mobile = mobile
			_ins_fx.launch(from, got, kind)
		else:
			insight_arrived(got)
	_cult_changed(lv0)
	if insight >= cap - 0.01:
		if not _insight_full:
			_insight_full = true
			hud.toast("本局修为已满（每局上限），撤离后再来", Color(0.95, 0.8, 0.45))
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


## 2026-11-20 数值框架：局内的 lv / xp 照抄存档里的修为（杀怪、自检都先写存档再抄过来）。
## 2026-12-10：按存档里的境界读（跨境以后主角要等 _try_realm_up 才换境界，这几帧 player.realm_idx 还是老的）
func _sync_cult() -> void:
	var cu := Profile.cult(Profile.realm())
	lv = int(cu[0])
	xp = float(cu[1])


## 直接加修为（只给 GM / 自检用：杀怪走 add_insight）。写进存档（Prog.profile_add_xp），局内 lv / xp 跟着存档走，跨境界照常换
func add_exp(v: float) -> void:
	var lv0 := lv
	Prog.profile_add_xp(v)
	_sync_cult()
	_cult_changed(lv0)


## 2026-12-17 武器升级（阶段表在 weapon_xp/wx_skill.gd）：每级飘一行「拳 Lv.6　技能伤害 +5%」；
## 跨了阶段（解锁新技能 / 冷却 / 觉醒）换成金字「拳 Lv.5 · 熟练　解锁技能二「超速连打」」+ 一圈空间波动 + 升级音（新技能键这一刻露出来，第一次用的引导跟着出）
func _wpn_lv_up(id: String, l0: int, l1: int) -> void:
	var big := WxSk.is_stage_up(l0, l1) and WxSk.has_skills(id)
	var col := Color(1.0, 0.84, 0.36) if big else Color(0.72, 0.9, 1.0)
	hud.toast(WxSk.up_text(id, l0, l1), col)
	if big:
		Vfx.breakthrough(player.global_position, col, 0.3)
		Sfx.play("ascend", -8.0, 1.25)


## 修为变了（杀怪 / add_exp）：升了级就冒提示、回点血；跨进了新境界就排上 _realm_up（_process 里等手上空了再换）
func _cult_changed(lv0: int) -> void:
	if Profile.realm() > player.realm_idx:
		if _realm_up < 0:
			_realm_pw0 = CS.power(player.realm_idx, lv0, fx)
		_realm_up = Profile.realm()
		return
	if lv <= lv0:
		return
	# 2026-11-23 照 Hammer：升级时报战力变化（同一境界里，lv0 → lv）
	hud.toast("修为精进 Lv.%d　战力 %s → %s" % [lv, NumFmt.fmt(CS.power(player.realm_idx, lv0, fx)), NumFmt.fmt(CS.power(player.realm_idx, lv, fx))],
			Color(0.6, 1.0, 0.8))
	Vfx.breakthrough(player.global_position, Color(0.6, 1.0, 0.8), 0.35)
	Sfx.play("ascend", -9.0, 1.4)
	player.melee.hp = minf(player.melee.hp + 20.0, player.melee.HP_MAX)


## 2026-12-10 修为满了自动突破（取代雷劫）：等主角手上没有正在进行的演出（大招 / 光遁 / 空中对波）再换境界。
## player.set_realm 自带升阶特效（空间波动）和右侧题字；到元婴走结婴演出（yuanying_cine.gd）——演出期间怪定住、局内时间停（_cine_hold），
## 演出要站在地上，空中先落地（照原来起雷劫的做法）
func _try_realm_up() -> void:
	if player.ult.active or player.dun_active or (player.st == Player.St.AIR and player.air.in_clash()):
		return
	var to := _realm_up
	_realm_up = -1
	if to <= player.realm_idx:
		return
	var cine := to == 3 and player.realm_idx < 3
	if cine and geo.fixed and bool(geo.no_cine(player.global_position)):
		_realm_up = to      # 新图的洞窟 / 地下室：结婴演出会穿洞顶——缓到出洞再突破
		return
	if cine:
		if hud.bag_open():
			hud.toggle_bag()
		if player.st != Player.St.GROUND:
			if player.fruit != null:
				player.fruit.call("end", "respawn")      # 上古传承照常结束（留冷却 / 虚弱），别当关卡复位清零
			player.force_ground(true)
			player.global_position.y = _floor(player.global_position.x, player.global_position.z, player.global_position.y + 0.5) + 0.05
	player.set_realm(to)
	player.melee.hp = player.melee.HP_MAX
	_sync_cult()
	hud.toast("修为圆满 · 突破至%s" % player.realm["name"], Realm.line_color(player.realm))
	_power_toast(_realm_pw0, CS.power(player.realm_idx, lv, fx), "境界突破　")
	if cine and YuanyingCine.playing != null:
		_cine_hold = true
		_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
		hud.visible = false


## 结婴演出放完（或房间散了 / 陨落时收场）：怪解冻，接着走
func _end_cine_hold() -> void:
	if not _cine_hold:
		return
	_cine_hold = false
	_mob_root.process_mode = Node.PROCESS_MODE_INHERIT
	hud.visible = true
	_last_hp = player.melee.hp
	_calm_hp = player.melee.hp


## 结婴演出在播（神识等别处读：演出时不出手）
func cine_hold() -> bool:
	return _cine_hold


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
			if camps != null and (camps.traveling or fresh >= 3) and xlair < 0:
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
			## 2026-11-20 修：巢穴会重生以后，别人刷出来的镇守也要认——木偶记上是哪座巢穴，挂只播画面的 ExBoss（_xb_puppet）
			var lair := int(e[9])
			if lair >= 0:
				m.set_meta("lair", lair)
				_xb_puppet(m, lair)
		p.net_push(geo.near(e[5], pp), float(e[6]), float(e[7]), int(e[8]))


## 我打在别人的怪的木偶上：换算成伤害发给主人（2026-11-23：防御按木偶自己的区域 / 等级算，和主人那边的本体一样）
func _on_puppet_hit(m: Node3D, info: Dictionary) -> void:
	var d := float(info.get("dmg", 10.0)) if bool(info.get("raw", false)) else player_dmg_vs(float(info.get("dmg", 10.0)), m)
	var heavy: bool = info.get("heavy", false)
	var raw := bool(info.get("raw", false))      # AI 队友替我打的
	var crit := Crit.take() and not raw      # 2026-12-14：打在别人的怪上暴击了也要标（以前只乘了伤害、飘字没标）
	Vfx.damage_number(m.center() + Vector3(0.0, 0.6, 0.0), d, Color(1.0, 0.85, 0.5) if heavy else Color.WHITE,
			{"crit": crit, "src": "ally" if raw else "me", "key": m.get_instance_id(), "kill": not raw and float(m.hp) - d <= 0.0,
			"frac": 0.0 if bool(m.boss) else d / maxf(float(m.hp_max), 1e-3)})
	net.send_mob_hit(m.net_owner, m.net_id, d, info.get("dir", Vector3.FORWARD) as Vector3, heavy, str(info.get("launch", "")), float(info.get("kb", 3.0)))
	if bool(m.boss):
		_xb_note_hit(int(m.get_meta("lair", -1)))


## 我名下所有的怪（含巢穴 Boss）
func _my_mobs() -> Array:
	# 首领排最前（别人那边一批最多新建 3 个小怪木偶，首领的木偶先到）；双卫有两只
	var fl: Array = []
	for b: Dictionary in _bosses:
		for k: String in ["node", "node2"]:
			var n: Variant = b.get(k)
			if n != null and is_instance_valid(n) and not bool(n.get("puppet")):
				fl.append(n)
	fl.append_array(_mobs)
	return fl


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
			if not is_instance_valid(r) or not r.is_alive():
				continue      # 掉线 / 倒下的不追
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
		ri = int(geo.region_of(pos))      # 没建木偶（离得远 / 急飞时没建）：按倒下的地方
	if lair >= 0:
		_xb_gone(lair)
		var xb := _xb_by_lair(lair)
		if not xb.is_empty():
			xb["die_pos"] = pos      # 遗藏等 net_ex_boss_dead（双卫两只都倒了才发）再爆，爆在最后这只倒下的地方
			share = share or _xb_joined(xb)      # 2026-12-15 一起打过的都分修为，不再只给补最后一刀的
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
	var pts := CS.pvp_hit(float(info.get("dmg", 10.0)), player.realm_idx, their, float(fx["atk"]) + _wpn_dmg())      # 2026-12-10：兵器伤害也算进 PvP 的 30% 封顶
	pts = Crit.pvp_fx(pts, fx)      # 2026-12-14 通用暴击：打真人也掷（Crit.PVP 关得掉；受击方照样过单下封顶）
	var crit := Crit.take()
	var i := info.duplicate()
	i["dmg"] = pts
	net.send_hit(peer, i)
	Vfx.damage_number(puppet.center() + Vector3(0.0, 0.9, 0.0), CS.pvp_shown(pts, lv), Color(1.0, 0.85, 0.5) if bool(info.get("heavy", false)) else Color.WHITE, {"crit": crit})


## 别的玩家打中了我：按我现在的状态走正常的受击结算（地面能格挡弹反、空战能护体瞬身）
func net_take_hit(src: Variant, from: int, dmg: float, dir: Vector3, kb: float, heavy: bool, launch: String, ranged: bool) -> void:
	if _cine_hold or not running:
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


## 结婴的全屏播报：演出一开始就把横幅建好（全透明，字形先光栅化），等演出整段放完、界面回来之后才亮出来
## （用户要求：播报在结束后再显示，不要在演出期间出），联机时同时通告全房间。
## 每帧都要查（放在 _process 最前面）：演出期间 _cine_hold 是真的，后面的逻辑整段跳过
func _watch_cine() -> void:
	var cine: Variant = YuanyingCine.playing
	if cine == null or is_same(cine, _cine_seen):
		return
	_cine_seen = cine
	var where: String = where_name()
	var line := ("%s 于%s晋升超限者 · 全场同贺" % [str(net.my_name), where]) if net_on() else ("%s · 晋升超限者 · 全场同贺" % where)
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


# ---------- GM ----------

## GM 升境界：直接跳到 to 境界的第一级（存档照写），再走和自然突破一样的 _try_realm_up
func gm_realm(to: int) -> void:
	if not running or to <= Profile.realm():
		return
	var lv0 := lv
	Profile.data()["realm"] = clampi(to, 0, Prog.REALMS - 1)
	Profile.set_cult(maxi(lv, int(Profile.data()["realm"]) * Prog.LV_PER_REALM + 1), 0.0)
	_sync_cult()
	_cult_changed(lv0)


func exp_ratio() -> float:
	return clampf(xp / maxf(Prog.xp_need(lv), 1.0), 0.0, 1.0)


## 天色归关卡（geo.own_atmo），这里只按位置更新所在区域（借用的区域档）；换层 / 换档时题一次字、压制和越档提示重来
func _fixed_region_tick(p: Vector3) -> void:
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
	var danger := Prog.mob_tag(ri, _level_in(ri, p)) > player.realm_idx
	hud.title(str(geo.layer_name(p)), _place_sub(geo.map_name(), p), TITLE_DOT)
	Sfx.play("zone_danger" if danger else "zone_safe", -8.0)


# ---------- 地标：Boss 巢穴 / 传送阵 ----------

## 地标（点表）：古传送阵 = geo.gates()（按房间时间每 ROT_PERIOD 秒轮换一批，_rotate_gates）；每个 geo.lairs() 一座巢穴（lid = 下标，走近自动刷、挂 ExBoss），
## 旁边一座镇守阵（首领倒了才亮）。巢穴不搭残柱 / 冲天光柱（场地本身就是地标）
func _setup_pois() -> void:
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
		b["my_hit_t"] = -1.0e9
		_bosses.append(b)
		if bool(b.get("field", false)):
			continue      # 野外精英（2026-12-16）：没有镇守阵
		var bg: Vector3 = geo.boss_gate_at(b)
		_extracts.append({"pos": bg, "active": false, "known": false, "name": "%s镇守阵" % str(b["name"]),
				"kind": "boss", "region": int(b["region"]), "lair": int(b["lid"]), "node": _build_extract(bg, false, EX_KINDS["boss"]["col"])})
	# 钥匙房的门一进图就打开（主干没有钥匙：房里是一座禁制宝库，见 ex_geo.search_points）；本地开，各人都开，不用联网
	for kr: Dictionary in level.call("points", "key_room"):
		level.call("set_door", str(kr["id"]), true)
	_rotate_gates(true)


# ---------- 房间时间：传送阵轮换、空间裂隙（2026-11-20 七点之三） ----------

## 全房间共用的时间（联机 = 房主建房起算的 net.room_t；单人 = 本局自己的）。结婴演出时也照走
## 2026-12-10 常驻世界（涩谷 / 旧金山，world_clock.gd）：单人也用系统时钟、种子按图定——一个人进和联机进，传送阵 / 裂隙一样
func world_t() -> float:
	if net_on():
		return float(net.room_t)
	return WorldClock.now() if _world_map() else _solo_t


func _room_seed() -> int:
	if net_on():
		return int(net.seed_v)
	return WorldClock.map_seed(str(net.get("map_id"))) if _world_map() else _solo_seed


## 2026-12-10 是不是常驻世界的图（main 进图前设好 net.map_id）：没有局时长、陨落原地再起
func _world_map() -> bool:
	return net != null and WorldClock.WORLD_MAPS.has(str(net.get("map_id")))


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
			if not _world_map() and run_t >= RAID_LEN - 1.0:
				return      # 自己的时间到了：不再亮新的（常驻世界没有局时长，不拦）
			_set_extract_active(e, true)
			e["known"] = true
			if hud != null:
				hud.toast("%s亮了：可以从这里撤离" % e["name"], Color(1.0, 0.6, 0.45))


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
	m.xp_k = float(d.get("xp_k", 14.0)) if is_boss else float(base[3]) * (3.0 if elite else 1.0)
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


## 首领现身：名字大字 + 「在哪 · 推荐战力」（口径同地名提示 rec_power：和它同级、光身的主角）
func _announce_boss(m: Node3D, sub: String) -> void:
	hud.boss_card(str(m.display_name), "%s · 推荐战力 %s" % [sub, NumFmt.fmt(CS.power(Prog.realm_of(m.lv), m.lv, {}))], Color(1.0, 0.35, 0.25))
	Sfx.play("boss_sf_spawn", -3.0)
	cam.add_trauma(0.35)


## 0.4 秒一次：巢穴首领（_xb_update：冷却到了回到未刷、走近了要刷），近处的那只交给界面（hud.boss）
func _update_bosses(p: Vector3) -> void:
	_boss_near = null
	_xb_update(p)


# ---------- 新图首领（2026-11-25 W2a：照 extract_manager 的首领那一节搬过来，数值换成老公式） ----------
## 每个 points("boss") 一座巢穴（_bosses 里多几个键：lid / id / key2 / pos2 / arena / yr / respawn / node2 / owner …），走近 XB_SPAWN_R 自动刷；
## 刷出来是老公式的 raid_mob（区域档 = 巢穴所在层借用的档，等级 = Prog.boss_level(当地怪的档, 当地 +2)，× 难度倍率、× 战斗区人数系数），
## 挂 ExBoss 技能大脑（pts_k = 原始攻击 / atk_pts：技能点数等于 atk_pts 时和一下普通扑击一样重；人数缩放用 players 换成相对量，见 _tasks/decouple/W2b_api.md）。
## 联机：meta「lair」= lid × 2 + 第几只（双卫两只），归属先问房主（net.ex_boss_claim → net_ex_boss_owner），倒下 net.ex_boss_dead 记冷却（房间时钟）；
## 技能画面 net.ex_boss_fx → 木偶的 ExBoss.play_remote。掉落走老巢穴首领那套：_loot + 传承 + 功法（2026-12-10 破境丹残片删了），双卫两只都倒了才掉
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
	# 档 = 巢穴那里的怪的档（2026-12-11；原来用 Prog.lair_tag(ri)，51~90 级四个段位共用一个带，61 级以上的图首领会被夹回 60 级）
	var lvl := _xb_level(b, sub)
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
	if bool(b.get("field", false)):
		hud.toast("野外精英 %s Lv.%d 在%s出没" % [str(b["name"]), int(m.get("lv")), str(b["title"])], Color(1.0, 0.72, 0.3))
	else:
		_announce_boss(m, str(b["title"]))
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
		b["state"] = 2
		b["back"] = t + float(b["respawn"])
		b["killer"] = killer
		_light_boss_gate(idx)
		if _from > 0 and running:
			_xb_award(b, b.get("die_pos", b["pos"]))      # 我打过 / 在战斗区里：自己也爆一份


## 2026-12-15 用户：「所有 boss 的掉落物，都要是独立的，所有参与的玩家独立获取」。原来只有刷出它的那个人（主人）爆一份，一起打的人什么都没有。
## 现在首领倒下时每个人在自己这边各掷各的、各爆各的（spill 不进联机共享表，别人看不见也捡不走），参与过的人才有：
## 3 分钟内打中过它，或者它倒下时人在战斗区里。活动首领（涩谷 / 东京铁塔）同一个意思，由它们的导演判
const XB_JOIN_T := 180.0


func _xb_note_hit(lair: int) -> void:
	var b := _xb_by_lair(lair)
	if not b.is_empty():
		b["my_hit_t"] = run_t


func _xb_joined(b: Dictionary) -> bool:
	if not net_on() or run_t - float(b.get("my_hit_t", -1.0e9)) < XB_JOIN_T:
		return true
	var home: Vector3 = b["pos"]
	var same: Vector3 = geo.near(home, player.global_position)
	var p: Vector3 = player.global_position + home - same      # 循环地图：换到巢穴那一圈再比
	return not player.dead and (b["arena"] as Rect2).grow(4.0).has_point(Vector2(p.x, p.z)) and absf(p.y - home.y) < 60.0


## 首领那一档的等级（刷它和别人那边掷遗藏用同一个算法）
func _xb_level(b: Dictionary, sub := 0) -> int:
	var ri := int(b["region"])
	var here := _level_in(ri, b["pos2"] if sub == 1 else b["pos"])
	return Prog.boss_level(Prog.mob_tag(ri, here), here + 2)


## 我这份遗藏：_loot + 传承 + 功法，炸在 pos 周围。返回爆了几件（没参与 = 0）
func _xb_award(b: Dictionary, pos: Vector3) -> int:
	if not _xb_joined(b):
		hud.toast("%s 已被击败" % str(b["name"]), Color(1.0, 0.85, 0.4))
		return 0
	b["my_hit_t"] = -1.0e9
	pos = geo.near(pos, player.global_position)
	pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
	var ri := int(b["region"])
	var duo := str(b["key2"]) != ""
	var dep := depth_of(ri, pos)
	var zb := float(geo.zone_k(pos)["bonus"])
	if bool(b.get("field", false)):
		return _field_award(b, pos, ri, dep, zb)
	var loot := _loot(ri, 6 if duo else 5, 1.4 if duo else 1.3, dep, zb)
	loot.append_array(_inh_roll("boss_lair", ri, (1.4 if duo else 1.3) + zb + dep))      # 2026-11-26 上古传承：古魂 ×1 + 碎片 ×2
	loot.append_array(FjWorld.roll(self, "boss", ri, dep, Prog.mob_tag(ri, _xb_level(b))))      # 2026-12-01 法诀：首领必掉功法
	_drop_chest(pos, loot, "%s 的遗藏" % str(b["name"]))
	hud.banner("击败 %s" % str(b["name"]), "遗藏已现%s，速取　约 %d 分钟后会有新的镇守" % ["（每人一份）" if net_on() else "", int(ceilf(float(b["respawn"]) / 60.0))],
			Color(1.0, 0.85, 0.4))
	print("[raid] 新图首领 %s：我这份遗藏 %d 件" % [str(b["name"]), loot.size()])
	return loot.size()


## 野外精英的掉落（2026-12-16 用户：「掉落的资源比普通怪更好」）：在精英（2 件、碎片 2 ~ 3）和巢穴首领（5 件、碎片 40、必掉功法）之间。
## 和首领一样每人一份、各掷各的
func _field_award(b: Dictionary, pos: Vector3, ri: int, dep: float, zb: float) -> int:
	var loot := _loot(ri, 4, 0.9, dep, zb)
	loot.append_array(_inh_roll("field_elite", ri, 0.9 + zb + dep))
	loot.append_array(FjWorld.roll(self, "field", ri, dep, Prog.mob_tag(ri, _xb_level(b))))
	_drop_chest(pos, loot, "%s 的遗物" % str(b["name"]))
	hud.banner("击败 %s" % str(b["name"]), "掉落%s已现　约 %d 分钟后再次出没" % ["（每人一份）" if net_on() else "", int(ceilf(float(b["respawn"]) / 60.0))],
			Color(1.0, 0.72, 0.3))
	print("[raid] 野外精英 %s：我这份 %d 件" % [str(b["name"]), loot.size()])
	return loot.size()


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


## 我名下的首领（或双卫的一只）倒下：两只都倒了才记冷却、广播（别人那边收到各爆各的）、亮镇守阵，再爆我自己这份遗藏（_xb_award）
func _xb_died(m: Node3D, pos: Vector3) -> void:
	var lair := int(m.get_meta("lair", -1))
	var b := _xb_by_lair(lair)
	if b.is_empty():
		return
	b["node2" if lair % 2 == 1 else "node"] = null
	if m.has_meta("my_hit"):
		b["my_hit_t"] = run_t
	var killer := int(m.get_meta("hitter", _my_net_id()))
	b["dead_n"] = int(b["dead_n"]) + 1
	if str(b["key2"]) != "" and _xb_alive(b):
		hud.toast("%s 倒下，另一只还在！" % str(m.get("display_name")), Color(1.0, 0.7, 0.4))
		return
	var now := world_t()
	b["state"] = 2
	b["back"] = now + float(b["respawn"])
	b["killer"] = killer
	_light_boss_gate(int(b["lid"]))
	if net_on() and net.has_method("ex_boss_dead"):
		net.call("ex_boss_dead", int(b["lid"]), now, killer)
	print("[raid] 新图首领 %s 倒下，%d 秒后重生" % [str(b["name"]), int(b["respawn"])])
	_xb_award(b, pos)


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
		if _xb_alive(b) and d < (80.0 if bool(b.get("field", false)) else XB_NEAR_R):
			var n0: Variant = b["node"]
			_boss_near = n0 if n0 != null and is_instance_valid(n0) and bool(n0.is_alive()) else b["node2"]
			if not bool(b.get("field", false)):
				Aid.lair_tick(self, b)      # 2026-12-15 BA-01：打起来了就叫人助战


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


func mob_cap() -> int:
	var base := MOB_CAP_MOBILE if mobile else MOB_CAP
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


## 0.4 秒一次：收掉无效的 / 远了还闲着的怪（刷怪点的怪归 raid_camps 收）、联机里各自追最近的人、身边真人多了收上限，再交给刷怪点
func _director(p: Vector3) -> void:
	var hold := _credits < -1000.0 or _wave_t > 900.0      # 自检压着刷怪（点数压成负的 / 波次计时拉满）：刷怪点不建新的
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
	if _mobs.size() > mob_cap() + 2:
		_trim_far(p)
	# 固定刷怪点（raid_camps.gd）：走近了把点上活着的怪建出来，急飞时不建
	camps.tick(p, hold)


## 搜点的守卫：在 pos 周围 6~12 米刷 n 只本图的怪（geo.mob_pool；不花点数，可以超过同屏上限一点；落点问关卡：同一层、不进墙）；alert = 一出来就扑向主角
func spawn_guards(pos: Vector3, ri: int, n: int, elite: bool, alert: bool) -> void:
	if _mobs.size() >= mob_cap() + 3:
		return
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
		_sym_kill()
		# 2026-12-04：杀怪当场涨修为（add_insight），光点从怪身上飞过来。
		# 2026-11-23：修为按怪的区域档；带人闸——打过它的别人里境界最高的高出此地、也高出我，修为打折（net_mob_take 记的 hi_realm）
		var ck := _carry_k(int(m.get_meta("hi_realm", -1)), ri)
		if geo.fixed:
			ck *= float(zk["xp"])      # 新图的心得倍率
		add_insight(m.lv, m.xp_k * ck, m.center(), 2 if m.boss else (1 if m.elite else 0), ri, false, m.xp_k)      # 传承熟练按怪本身的 xp_k
		hud.kill_note(str(m.display_name), 2 if m.boss and not bool(m.def.get("field", false)) else (1 if m.elite or m.boss else 0))      # 2026-12-09 右上角「击败 X」
	if geo.fixed and bool(m.get_meta("summoned", false)):
		return      # 首领召唤的小怪：不掉东西
	var dep := depth_of(ri, pos)       # 掉落按怪倒下的地方的深度
	var tag := Prog.mob_tag(ri, m.lv)  # 这只怪的境界档（法诀掉落按它定阶；2026-12-04 起不再掉修为丹）
	if geo.fixed and m.boss and m.has_meta("boss_id"):
		_xb_died(m, pos)      # 新图巢穴首领（双卫两只都倒了才掉；归属 / 冷却走房主仲裁）
		return
	if m.boss:
		# 不在巢穴里的首领（巢穴首领上面走 _xb_died；这里只剩自检 / 拍片直接 _spawn_mob 出来的）：按游荡首领掉
		var loot := _loot(ri, 3, 0.8, dep, zb)
		# 2026-11-26 上古传承：游荡首领 古魂 50% + 碎片 50%（另有兽骨 / 灵晶）
		loot.append_array(_inh_roll("boss_wander", ri, 0.8 + zb + dep))
		loot.append_array(FjWorld.roll(self, "boss", ri, dep, tag))      # 2026-12-01 法诀：首领必掉功法（一件，五成再一件，灵阶起）
		_drop_chest(pos, loot, "%s 的遗藏" % m.display_name)
		hud.banner("击败 %s" % m.display_name, "遗藏已现，速取", Color(1.0, 0.85, 0.4))
	elif m.elite:
		var el := _loot(ri, 2, 0.5, dep, zb)
		el.append_array(_inh_roll("elite", ri, 0.5 + zb + dep))      # 2026-11-26 上古传承：兽骨 ×3、灵晶 60%、碎片 15%
		el.append_array(FjWorld.roll(self, "elite", ri, dep, tag))      # 2026-12-01 法诀：精英三四成掉功法（心法 / 残谱从这里起才有）
		_drop_chest(pos, el, "精英的遗物")
	elif _rng.randf() < (0.2 if by_rival else KILL_DROP):
		for it: Dictionary in _loot(ri, 1, 0.0, dep, zb):
			_drop_item(pos + Vector3(_rng.randf_range(-0.8, 0.8), 0.0, _rng.randf_range(-0.8, 0.8)), it, 0.5)
	if mine and not m.boss and not m.elite:
		# 2026-11-26 上古传承：普通怪的兽骨 / 灵晶 / 碎片。2026-11-27（DESIGN §十三）改成掉在地上、用界面图标做公告板（raid_pickup._build_inh），
		# 走近了自己吸过来记账（_update_pickups 的 INH_MAGNET_R；不用点拾取，打完一片照样不用满地捡）
		for it2: Dictionary in _inh_roll("mob", ri, zb + dep):
			if not _inh_merge(pos, it2):      # §二十五 碎片掉得多了：旁边已有同种的一堆就并进去（别满地铺图标）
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


const INH_MERGE_R := 2.6       # §二十五：普通怪掉的传承材料 / 碎片落点这么近（水平，米）已有同种的一堆就并进去


## 2026-12-08 §二十五（碎片掉率 ×约 10，一片怪打下来地上图标会铺满）：落点附近已经有一堆同种的（同阶碎片 / 同种材料）
## 就把数加进那一堆、让它弹一下，不另起一个图标。只并本机还在地上的（被吸走的 / 预热摆的 / 联机共享的不并：联机的掉落要逐件登记给房主）。并了返回 true
func _inh_merge(pos: Vector3, it: Dictionary) -> bool:
	if net_on():
		return false
	var ik := str(it.get("kind", ""))
	if ik != InhDefs.KIND_SHARD and ik != InhDefs.KIND_MAT:
		return false
	for pk: Node3D in _pickups:
		if not is_instance_valid(pk) or pk.is_chest() or pk.get("fly_to") != null or float(pk.get("grace")) >= 100.0 or bool(pk.get_meta("claiming", false)):
			continue
		var o: Dictionary = pk.get("item")
		if str(o.get("kind", "")) != ik or int(o.get("tier", 0)) != int(it.get("tier", 0)) or str(o.get("id", "")) != str(it.get("id", "")):
			continue
		var pp := pk.global_position
		if Vector2(pp.x - pos.x, pp.z - pos.z).length() > INH_MERGE_R or absf(pp.y - pos.y) > 3.0:
			continue
		o["n"] = maxi(int(o.get("n", 1)), 1) + maxi(int(it.get("n", 1)), 1)
		if pk.has_method("bump"):
			pk.call("bump")
		return true
	return false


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
	Sfx.loot(int(it.get("tier", 0)), -11.0)


## 传承中（或虚弱期内）杀了一只：给传承熟练经验（player.fruit 记在 run_exp），头顶冒「传承熟练 +N」
func _inh_gain(k: float, boss: bool, ri: int) -> void:
	var fr: Node = player.fruit if player != null else null
	if fr == null or not fr.has_method("gain_exp"):
		return
	var v := int(fr.call("gain_exp", k, boss, Prog.suppress_gap(player.realm_idx, ri) > 0))
	if v <= 0:
		return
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
		Sfx.play("ui_unlock", -7.0)
	else:
		hud.toast_icon("%s 熟练 Lv%d（结算后生效）" % [nm, l], col.lerp(Color.WHITE, 0.25), InhDefs.tex(id))
		Sfx.play("ui_step_done", -10.0)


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


## 掉落：2026-11-20 数值框架——品阶运气按出产处的深度（交给 Data.roll_loot），价值 × Prog.value_mult(深度)（不再随局内时间涨）
## 2026-12-04：不再掉修为丹 / 霸主精魄 / 回春丹（杀怪直接涨修为）
## up = 那一圈的回报加成（geo.zone_k 的 bonus）：单独传，别加进 bonus（2026-12-11，见 Gear.roll_drop）
func _loot(ri: int, n: int, bonus: float, depth := 0.0, up := 0.0) -> Array:
	var items := Data.roll_loot(ri, n, _rng, bonus, depth, up)
	var k := Prog.value_mult(depth)
	for it: Dictionary in items:
		it["value"] = int(roundf(float(it["value"]) * k))
	return items


## 搜点搜出来的东西（raid_search.gd，品阶 / 品质已按该点的深度掷过）：价值 × 该点深度的 Prog.value_mult，
## 在搜点旁边（朝主角那一侧）放一只「搜得」的箱子，和怪掉的箱子一样走拾取界面（2026-11-20 起不自动进背包）
## from = 显示用的名字；kind = 搜点种类（raid_search.KINDS 的键）：宝库 / 宝罐那两种才多掷宝箱、必出功法。
## 2026-12-11 前是看名字里有没有「宝」字，旧金山把宝库改名「要塞军械库」就漏了
func site_loot(items: Array, pos: Vector3, from: String, kind: String) -> void:
	var rich := kind == "vault" or kind == "urn"
	var k := Prog.value_mult(depth_of(int(geo.region_of(pos)), pos))
	var best := 0
	for it: Dictionary in items:
		it["value"] = int(roundf(float(it["value"]) * k))
		best = maxi(best, int(it["tier"]))
	# 2026-11-26 上古传承：搜点 兽骨 20% ×2、灵晶 30%；禁制宝库 / 宗门宝罐另掷一次宝箱（灵晶 30%）
	var sri: int = int(geo.region_of(pos))
	var sdep := depth_of(sri, pos)
	items.append_array(_inh_roll("site", sri, sdep))
	if rich:
		items.append_array(_inh_roll("chest", sri, sdep))
	# 2026-12-01 法诀：普通搜点两成多出一件功法；禁制宝库 / 宗门宝罐 = 机缘，必出（灵阶起，心法 / 残谱机会最高）
	items.append_array(FjWorld.roll(self, "cache" if rich else "site", sri, sdep, Prog.mob_tag(sri, Prog.mob_level(sri, sdep))))
	# 2026-11-30 用户：「开完箱子后，不要自动拾取，所有掉落物从箱子中掉出来，要有爆开，物理掉落到地面上的表现」——
	# 不再丢一个装着全部东西的储物袋，而是一件件从搜点上方炸出来、抛物线落地弹两下，散在周围自己去捡
	spill(pos + Vector3.UP * 0.9, items, pos)
	hud.note("[b]%s[/b]：散落 [color=#ffd23c][b]%d[/b][/color] 件" % [from, items.size()], "chest", Data.TIER_COLORS[best].lightened(0.25))
	if best >= 4:
		Sfx.play("loot_legend", -9.0)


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
	var ri: int = int(geo.region_of(pos))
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
	if _rivals.size() < rival_cap() and _rival_t <= 0.0:
		# 落点问关卡（同一层、在战区里、不进墙），找不到这一跳就不刷。都刷在远处（80 ~ 140 米）；会主动找主角麻烦的只占两成
		# 2026-11-23 数值重构：修士按刷出来那块地的境界档定强弱、又不拴在原地——越档的会游荡 / 追进低档区一击秒人，所以只在主角所在档以内刷
		_rival_t = _rng.randf_range(4.0, 8.0) if _rivals.size() < 2 else _rng.randf_range(14.0, 26.0)
		var fq: Vector3 = geo.spot_near(p, 80.0, 140.0, _rng)
		if fq.is_finite():
			fq.y += 1.4
			var fri := int(geo.region_of(fq))
			if Prog.mob_tag(fri, _level_in(fri, fq)) <= maxi(here_tag, 0):
				spawn_rival(fq, _rng.randf() < 0.2)
	# 给闲着的修士身边放只怪，让远处也看得到有人在打怪（不花导演点数）
	_feed_t -= 0.4
	if idle_far != null and _feed_t <= 0.0 and _mobs.size() < mob_cap():
		_feed_t = 5.0
		var fm: Vector3 = geo.spot_near(idle_far.global_position, 8.0, 14.0, _rng)
		if fm.is_finite():
			var fpool: Array = geo.mob_pool(fm)
			var fmob := _spawn_mob(int(fpool[_rng.randi() % fpool.size()]), int(geo.region_of(fm)), fm)
			fmob.decoy = idle_far
			_mobs.append(fmob)


# ---------- AI 队友（匹配不到真人就由它们补位） ----------

## 还差几个队友：队伍人数 - 本队的真人数
func ally_want() -> int:
	if net == null:
		return 0
	# 2026-11-20：联机时 AI 道友只在本队编号最小的那位真人机器上算，别人看到的是他发来的木偶（ally_team.gd）
	if not ally_team.is_owner(self):
		return 0
	return clampi(int(net.team_size) - (int(net.team_count()) if net_on() else 1), 0, 3)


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
	if _allies.size() < want and not _cine_hold:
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
	_sym_kill()
	add_insight(f.lv, 5.0, f.center(), 2, ri, true)      # AI 修士也当场涨修为（2026-11-23：按它所在区域的档）
	var pos := f.global_position
	pos.y = _floor(pos.x, pos.z, pos.y + 0.5)
	var zb := float(geo.zone_k(pos)["bonus"]) if geo.fixed else 0.0
	var bag_l := _loot(ri, _rng.randi_range(3, 4), 0.9, depth_of(ri, pos), zb)
	bag_l.append_array(_inh_roll("rival", ri, 0.9 + zb + depth_of(ri, pos)))      # 2026-11-26 上古传承：灵晶 ×1、古魂 10%、碎片 30%
	bag_l.append_array(FjWorld.roll(self, "chest", ri, depth_of(ri, pos), Prog.mob_tag(ri, f.lv)))      # 2026-12-01 法诀：修士的储物袋里过半有功法
	_drop_chest(pos, bag_l, "%s 的储物袋" % f.display_name)
	hud.kill_note(str(f.display_name), 3, "掉落储物袋")      # 2026-12-09 右上角提示队列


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
	Sfx.play_at("loot_burst", from, -4.0)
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


## 背包满了：找一件不如 it 值钱（按每格的价值算）、丢了能腾出地方的东西；只换法宝 / 能晶 / 异植，符箓不动
func _swap_out(it: Dictionary) -> int:
	var need := Items.size_of(it)
	var dens := float(it["value"]) / float(need)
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
		Sfx.loot(int(it["tier"]), -9.0)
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
			hud.toast("背包已满（打开背包丢弃、使用，或放进储物戒）", Color(1.0, 0.5, 0.4))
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
		"tool":
			out.append("use")
		"gear":
			if not Gear.unid(it):
				out.append("equip")      # 2026-12-10：未鉴定的穿不了（带出去鉴定）
	out.append("ring")
	out.append("drop")
	return out


## 2026-12-10 装备：陨落时留在原地的东西 = 背包里除了鉴定过的装备以外的（那些退回仓库，不丢也不给别人）
func _droppable(items: Array) -> Array:
	return items.filter(func(x: Variant) -> bool: return not (x is Dictionary and Gear.is_gear(x) and not Gear.unid(x)))


## 储物戒还剩几格
func ring_free() -> int:
	return Profile.ring_cap() - Items.slots_used(ring)


## 背包里第 i 件：act = use / equip / ring / drop（老接口：不给 act 时符箓使用、其余丢掉）
func use_item(i: int, act := "") -> void:
	if i < 0 or i >= bag.size() or not running:
		return
	var it: Dictionary = bag[i]
	var kind := str(it["kind"])
	if act == "":
		act = "use" if kind == "tool" else "drop"
	match act:
		"use":
			if kind == "tool":
				_use_tool(i)
		"equip":
			if kind != "gear":
				return
			if Gear.unid(it):
				hud.toast("未鉴定的装备穿不了：带出去鉴定", Color(1.0, 0.6, 0.4))
				return
			if lv < Gear.ilv(it):
				hud.toast("等级不够（要 Lv.%d）" % Gear.ilv(it), Color(1.0, 0.6, 0.4))
				return
			# 2026-12-10：一个部位一件，同部位的换下来放进背包
			bag.remove_at(i)
			for j in range(gear.size() - 1, -1, -1):
				if Gear.slot_of(gear[j]) == Gear.slot_of(it):
					bag.insert(i, gear[j])
					gear.remove_at(j)
			gear.append(it)
			gear.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Gear.slot_index(a) < Gear.slot_index(b))
			hud.toast("穿上 %s：%s" % [it["name"], Gear.badge(it)], Data.TIER_COLORS[int(it["tier"])])
			_recalc_fx(true)      # 2026-11-23：报一下战力变化
			Sfx.play("ui_equip", -6.0)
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


## 一键整理：符箓在前，其余按每格价值从高到低
func sort_bag() -> void:
	var order := {"tool": 2, "gear": 4, "herb": 5, "mat": 6}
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
			if not bool(geo.on_land(player.global_position.x, player.global_position.z)):
				hud.toast("禁制边缘起不了阵", Color(1.0, 0.6, 0.4))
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
			Sfx.play("portal", -6.0, 0.9)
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
		# 2026-12-14 重做（负责人：「传送阵的光效也同步优化」）：原来是一根十字纯色加色面片的光柱 + 阵台上一张压暗的纯色圆片，
		# 现在走 scripts/extract_fx.gd（冲天光柱 + 大法阵阵面 + 一圈矮光幕，和掉落物的光柱 / 法阵圈一套画法）
		root.add_child((load("res://scripts/extract_fx.gd") as GDScript).call("build", beam_col, EXTRACT_R, 0.36, Vfx.lite))
	return root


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
			e["known"] = true      # 2026-12-17：走近传送阵不再弹「打掉巢穴首领才会亮 / 阵法完好」，亮没亮看小地图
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
	var t: float = EX_KINDS[extract_kind]["t"] * float(fx.get("ext_k", 1.0))      # 2026-12-10：归途 4 件读条 −35%
	extract_k += dt / t
	if extract_k >= 1.0:
		if extract_kind == "paid" and not Profile.spend(paid_cost()):
			extract_k = 0.0
			return
		_finish(true)


## 一局的时间线：第 10 分钟开空间裂隙（2 分钟）、第 15 分钟起传送阵每分钟熄一座（留最后一座）、第 20 分钟禁地封闭
## 2026-11-20 七点之二 / 三：个人倒计时（run_t）只管提示和困死；传送阵轮换、空间裂隙按房间时间（world_t）走，全房间一致
func _timeline() -> void:
	# 2026-12-10 常驻世界（用户：「关卡内不做时间限制，没有困死」）：不倒计时、不封闭，传送阵轮换 / 裂隙照旧是世界里的事
	var left := INF if _world_map() else RAID_LEN - run_t
	for w: Array in [[300.0, "你在禁地还能待 5 分钟"], [180.0, "你在禁地还能待 3 分钟"], [60.0, "1 分钟后禁制合拢！还没撤的速去亮着的阵"]]:
		var key := str(w[0])
		if left <= float(w[0]) and not _warned.has(key):
			_warned[key] = true
			hud.banner("禁制将合", str(w[1]), Color(1.0, 0.45, 0.3))
			Sfx.play("zone_danger", -5.0, 0.9)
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


## 空间裂隙：在陆地上随机一处裂开，开 RIFT_LEN 秒（种子 = 房间种子 + 第几次开，联机大家看到的是同一处）
## 2026-11-20：k = 房间时间里的第几个裂隙周期，secs = 还开几秒（中途赶上的不满两分钟）
func _open_rift(k := 0, secs := RIFT_LEN) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = _room_seed() + 911 + 131 * k
	var pos: Vector3 = geo.rift_spot(r)      # 地面层的刷怪点附近按房间种子挑一处（大家一样）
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
	if _world_map():
		return 0.0      # 2026-12-10 常驻世界：没有局时长（信息牌那行倒计时本来就不显示）
	return maxf(RAID_LEN - run_t, 0.0)


## 2026-11-20 七点之二：房主关了游戏（或去了别的房间），房间散了——还在禁地里的人当作被送出禁地：背包照撤离成功结算
func room_collapsed() -> void:
	if not running:
		return
	_end_cine_hold()
	if hud != null:
		hud.banner("禁地崩塌", "房间散了，你被送出禁地 · 背包照常结算", Color(0.85, 0.55, 1.0))
	_finish(true)


## 2026-11-20 七点之二：和房主断了线、却没收到关房通知（多半是自己这边网断了，也可能是房主那边崩了）——不算撤离，免得断网白拿：
## 本局捡的东西留不住（杀怪涨的修为早已进了存档，不丢）；带进来的法宝和随身物照「中途关游戏」那样还回洞府（存档里的 live），不算陨落
func room_lost() -> void:
	if not running:
		return
	_end_cine_hold()
	running = false
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	if _ins_fx != null and is_instance_valid(_ins_fx):
		_ins_fx.clear()
	var ins := insight
	insight = 0.0
	insight_shown = 0.0
	_sync_cult()
	_inh_settle(false)      # 2026-11-26 上古传承：断线按身死算（熟练全收，材料 / 碎片留一半）
	FjWorld.lose()      # 2026-12-01 法诀：这一趟捡的功法留不住（同背包）
	Profile._recover_live()
	stash_total = Profile.lingshi()
	if hud != null:
		hud.banner("与房主断开", "没能撤离：本局所得留不住，带进来的法宝和随身物已还回洞府", Color(1.0, 0.5, 0.4))
	print("[raid] 断线（没收到关房通知）：按中途退出处理，背包 %d 件留不住，本局修为 +%.0f（已在存档里）" % [bag.size(), ins])
	await get_tree().create_timer(4.5, true, false, true).timeout
	player.melee.hp = player.melee.HP_MAX
	level.exit_requested.emit()


# ---------- 结算 ----------

## 2026-12-10 常驻世界的陨落（用户：「原地附近复活」，带走东西只认「通过传送阵回到大厅」）：
## 损失和以前陨落一样——背包 + 佩戴的法宝变成储物袋落在原地（单人也落，回去捡得到；联机里谁先开归谁）、身上的功法掉在原地、
## 传承材料 / 碎片留一半、法宝从洞府里划掉、战绩记一次陨落；区别是不出图、不弹结算页：停 RESPAWN_T 秒，在出生点满状态再起，接着玩。
## 储物戒照旧保住。再起后洞府照旧锁着（还在图里），手上没有法宝，回主城换。
const RESPAWN_T := 3.0
var _dying := false


func _die() -> void:
	if _dying or not running:
		return
	_dying = true
	_end_cine_hold()
	extract_k = 0.0
	extract_kind = ""
	search_k = 0.0
	var items := bag.duplicate()
	var lost_gear: Array = []      # 2026-12-10 装备：穿着的不丢；背包里鉴定过的装备退回仓库（Profile.end_raid），只有别的东西 + 未鉴定装备留在原地
	var dropped := _droppable(items)
	var dp := player.global_position
	if not dropped.is_empty():
		_drop_chest(Vector3(dp.x, _floor(dp.x, dp.z, dp.y + 0.5), dp.z), dropped,
				("%s 的储物袋" % net.my_name) if net_on() else "你的储物袋")
	if net_on() and _killer > 0 and run_t - _killer_t < 10.0:
		net_send("§k", str(_killer))      # 死前 10 秒内被真人打过 → 告诉他记一次击败（同 _finish）
	if kills > 0:
		Profile.add_stat("kills", kills)
		kills = 0
	_inh_settle(false)
	var fjr := FjWorld.settle(self, false)
	Profile.end_raid(false, items, ring, gear, player.realm_idx, -1, 0.0)
	Profile.data()["live"] = {"gear": gear.duplicate(true), "carry": []}      # 还在图里：洞府接着锁（Profile.in_raid）；穿着的装备照旧穿着
	Profile.save()
	bag.clear()
	_recalc_fx()
	stash_total = Profile.lingshi()
	Combat.slowmo(0.15, 0.6, 0.8)
	Vfx.death_burst(player.center(), Color(1.0, 0.3, 0.25))
	var lost_n := dropped.size() + (fjr["lost"] as Array).size()
	hud.banner("陨落", ("%d 件东西留在了倒下的地方" % lost_n if lost_n > 0 else "身上没什么可丢的") + " · %d 秒后在出生点再起" % int(RESPAWN_T),
			Color(1.0, 0.4, 0.35))
	print("[raid] 陨落（常驻世界）：原地留下 背包 %d 件（另有 %d 件鉴定过的装备退回仓库）+ 功法 %d 件，%.0f 秒后出生点再起" % [dropped.size(), items.size() - dropped.size(),
			(fjr["lost"] as Array).size(), RESPAWN_T])
	await get_tree().create_timer(RESPAWN_T, true, false, true).timeout
	if not is_inside_tree() or not running:
		_dying = false
		return
	player.force_ground(true)
	player.revive()
	player.global_position = level.spawn_point()
	player.velocity = Vector3.ZERO
	player.face_now(level.spawn_yaw())
	cam.snap(level.spawn_yaw(), CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	player.melee.hp = player.melee.HP_MAX
	_last_hp = player.melee.hp
	_calm_hp = player.melee.hp
	Vfx.reappear(player.center(), Realm.line_color(player.realm))
	hud.toast("再起 · 东西还在倒下的地方，回去捡；走亮着的传送阵才能带回主城", Color(1.0, 0.86, 0.45))
	_dying = false


func _finish(success: bool) -> void:
	if not running:
		return
	running = false
	_mob_root.process_mode = Node.PROCESS_MODE_DISABLED
	var value := bag_value()
	var items := bag.duplicate()
	var lost_gear: Array = []      # 2026-12-10 装备：穿着的不丢
	if not success and net_on() and not _droppable(items).is_empty():
		# 联机里陨落：背包（鉴定过的装备除外，退回仓库）变成一只储物袋留在原地，房间里谁先开归谁
		var dp := player.global_position
		_drop_chest(Vector3(dp.x, _floor(dp.x, dp.z, dp.y + 0.5), dp.z), _droppable(items), "%s 的储物袋" % net.my_name)
	if not success and net_on() and _killer > 0 and run_t - _killer_t < 10.0:
		net_send("§k", str(_killer))      # 2026-11-25 W4：死前 10 秒内被真人打过 → 告诉他记一次击败（老版本不认 §k，照旧忽略）
	if kills > 0:
		Profile.add_stat("kills", kills)      # 2026-11-25 W4：本局击杀（怪 + AI 修士）记进战绩，end_raid 前写（end_raid 会存盘）
	## 2026-12-04：杀怪的修为当场就进了存档（add_insight），撤离 / 陨落都不再结算、不丢；这里只把本局涨了多少报给结算界面。
	if _ins_fx != null and is_instance_valid(_ins_fx):
		_ins_fx.clear()
	var ins := insight
	insight = 0.0
	insight_shown = 0.0
	_sync_cult()
	var inh := _inh_settle(success)      # 2026-11-26 上古传承：熟练经验全收；材料 / 碎片撤离全收、身死留一半（先存一次盘，end_raid 再存）
	var fjr := FjWorld.settle(self, success)      # 2026-12-01 法诀：功法撤离全部入库；身死全部从身上掉在原地（联机里别人捡得到）
	var res := Profile.end_raid(success, items, ring, gear, player.realm_idx, -1, 0.0)
	stash_total = Profile.lingshi()
	var ex_cine: Node = null
	if success:
		# 2026-12-14 撤离演出（scripts/extract_cine.gd）：人和界面没了 → 屏幕闪 → 场景由远及近消融 → 虚空里一粒白点 → 再弹结算页
		ex_cine = (load("res://scripts/extract_cine.gd") as GDScript).new()
		add_child(ex_cine)
		ex_cine.call("play", player, cam, cam.cam if cam != null else null)
		await ex_cine.done
		if not is_inside_tree():
			return
		ex_cine.call("give_back_layers")
	else:
		bag.clear()
		Combat.slowmo(0.15, 0.6, 0.8)
		Vfx.death_burst(player.center(), Color(1.0, 0.3, 0.25))
	hud.show_result(success, items, value, kills, stash_total, {"res": res, "lost_gear": lost_gear, "ring": ring.duplicate(),
			"ins": ins, "ins_gain": ins, "ins_ups": 0, "ins_lost": 0.0, "lv": lv, "xp": xp, "inh": inh, "fj": fjr,
			"pre_img": ex_cine.get("shot") if ex_cine != null else null})
	print("[raid] 法诀结算：%s 入库 %d 件 掉落 %d 件" % ["撤离" if success else "陨落", (fjr["got"] as Array).size(), (fjr["lost"] as Array).size()])
	print("[raid] 传承结算：%s 熟练 +%.0f（%s Lv%d → Lv%d）材料 %s 碎片 %s 丢失材料 %s 碎片 %s" % ["撤离" if success else "陨落", float(inh.get("exp_v", 0.0)),
			str(inh.get("exp_id", "")), int((inh.get("exp", {}) as Dictionary).get("lv0", 0)), int((inh.get("exp", {}) as Dictionary).get("lv1", 0)),
			str(inh.get("mats", {})), str(inh.get("shards", [])), str(inh.get("lost_mats", {})), str(inh.get("lost_shards", []))])
	print("[raid] 结算：%s 带出 %d 件 价值 %d 击杀 %d 洞府灵石 %d 自动鉴定 %d 丢失未鉴定装备 %d 退回鉴定装备 %d 储物戒 %d 件 本局修为 +%.0f Lv.%d" % [
			"撤离成功" if success else "陨落", items.size() if success else 0,
			value if success else 0, kills, stash_total, int(res.get("ident", 0)), int(res.get("lost_unid", 0)), int(res.get("kept", 0)), ring.size(), ins, lv])
	# 2026-12-04 撤离成功的结算页有动画：等它放完 / 玩家点掉（raid_hud.wait_result）；别的照旧 4.5 秒
	if hud != null and hud.has_method("wait_result"):
		await hud.wait_result()
	else:
		await get_tree().create_timer(4.5, true, false, true).timeout
	if ex_cine != null and is_instance_valid(ex_cine):
		ex_cine.call("release")      # 人 / 镜头还原、消融面片拆掉
	player.melee.hp = player.melee.HP_MAX
	level.exit_requested.emit()


func _process(dt: float) -> void:
	_tick_inh_fl(dt)
	if not running:
		return
	_sync_shown()
	_watch_cine()
	if _dying:
		return      # 2026-12-10 常驻世界：倒下到再起这几秒，局内的拾取 / 撤离 / 搜点 / 回血都停着（见 _die）
	if _cine_hold:
		# 结婴演出期间：局内时间、刷怪、拾取、撤离都停住（天色归关卡管）
		if YuanyingCine.playing == null:
			_end_cine_hold()
		return
	if _realm_up >= 0:
		_try_realm_up()
		if _cine_hold:
			return
	run_t += dt
	_solo_t += dt
	_full_t -= dt
	_fixed_region_tick(player.global_position)
	_update_pickups(dt)
	if camps != null:
		camps.frame()
	# 2026-12-04：杀怪涨的修为隔 15 秒存一次盘（存档里有 live，中途关游戏也照常恢复）
	if _save_t > 0.0:
		_save_t += dt
		if _save_t >= 15.0:
			_save_t = 0.0
			Profile.save()
	var hurt_now := player.melee.hp < _last_hp - 0.01
	_gear_tick(dt)
	_update_extract(dt)
	if not running:
		return
	# 搜点读条（法宝「识」加快）
	search_k = search.step(dt, player.global_position, hurt_now, 1.0 + float(fx["seek"])) if is_instance_valid(search) else 0.0
	if player.melee.hp <= 0.0:
		if _world_map():
			_die()      # 2026-12-10 常驻世界：不出图，掉包后原地附近再起
		else:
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
		# 2026-12-10 装备：归途 2 件 vital 0.5 = 回血 +50%；治疗加成再乘上去
		player.melee.hp = minf(player.melee.hp + (base_regen + CS.CALM_REGEN * float(fx["vital"])) * (1.0 + float(fx.get("heal", 0.0))) * dt, player.melee.HP_MAX)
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


# 常驻服由结算器决定终局。本机只更新显示，不调用本地收包、复活或计奖。
static func room_summary(msg: Dictionary, count: int) -> String:
	if msg.get("result") == "dead":
		return "已陨落 · 等待再起"
	if msg.get("result") == "out":
		return "撤离成功 · 战利品已结算"
	return "气血 %d   灵力 %d   行囊 %d 件%s" % [ceili(float(msg.hp)), int(msg.mp), count, "   正在撤离" if msg.get("gate") else ""]
