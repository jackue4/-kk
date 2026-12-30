extends Node3D
## 入口：注册输入、搭建大厅、生成角色/相机/飞剑/木人桩/刀客/后处理/HUD。
## 2026-12-10 老大厅时代的演示开关（--shot / --combat-shot / --fx-shot / --hitfx-shot / --air-shot / --realm-shot / --trailer / --hall-count）连代码删了。
## `-- --boss-test` 剑冢 Boss 空战自检：走进剑冢 → 开战 → 打进二、三阶段 → 中弹 → 击败，打印各阶段弹数和状态；
## 有渲染时（非 --headless）顺带截图到 res://_shots/boss_*。
## `-- --duel-shot` 跑空战斗法演示（R15 定妆、五段追身连击、击飞 → 瞬身追击 → 陨落砸地、蓄力崩拳、追身突进、
## 瞬身 / 护体 / 挨打、飞剑点射与三式剑诀），打印各步结算并截图到 res://_shots/duel_*。
##
## `-- --raid-shot --raid-econ` 坊市 / 储物 / 洞府 / 老存档结转自检（raid_selftest.gd，主城里跑）。
##
## 关卡（2026-12-10 起只有 涩谷 / 旧金山 / 斗法场，试剑台是老大厅）：学院的传送门 / 头顶的星球进（enter_from_gate / enter_from_sky → _enter_level，都走盖场 + 关卡载入页）；
## 切关时大厅整体停用（隐藏、停处理、关碰撞、敌人移出索敌分组），回来原样恢复。

# 关卡可能在黑幕中途挂载。稳帧只需建场时读取一次当前状态，此后由切换边界通知。
signal scene_switching_changed(active: bool)

const BLUR_SHADER := preload("res://shaders/speed_blur.gdshader")
const LINES_SHADER := preload("res://shaders/speed_lines.gdshader")     # 手机档：速度线 + 暗角（不读屏幕）
const WARP_SHADER := preload("res://shaders/impact_warp.gdshader")      # 手机档：冲击帧 / 空间扭曲（只在那零点几秒开）
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Warm := preload("res://scripts/warmup.gd")
const Quality := preload("res://scripts/quality.gd")      # PF-97b：统一画质入口（玩家选过档 / 单项时才覆盖平台默认）
const FontCache := preload("res://scripts/pf104_font_cache.gd")      # PF-104：回城清字形缓存
const MemTier := preload("res://scripts/mem_tier.gd")      # PF-86：低内存档统一判定 / 辉光关守卫 / 上下文丢失兜底
const CombatWord := preload("res://scripts/combat_word.gd")
## PF-88：剑冢 Boss（试剑台第一次进才建，PF-10c）改成用到时才 load，开机不编
const BOSS_ARENA := "res://scripts/boss_arena.gd"
const LevelPortal := preload("res://scripts/level_portal.gd")
const LevelSelect := preload("res://scripts/level_select.gd")
const AirFoe := preload("res://scripts/air_foe.gd")
const AirMoves := preload("res://scripts/air_moves.gd")
const SparZone := preload("res://scripts/spar_zone.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const PickPc := preload("res://scripts/vivid/pick_pc.gd")
const Net := preload("res://scripts/net.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

var player: Player
var cam: CameraRig
var swords: SwordManager
var hud: Hud
var foe: AirFoe          # 空战对手（魔修）
var sandbag: AirFoe      # 空战陪练木人（不还手）
var _duel_demo := false
var _dying := false       # 主角陨落后正在送回大厅
var rival: AirFoe        # 真人陪练（真人式打法的 NPC）
var spar: SparZone       # 斗法台：大厅里放 AI 陪练的专门场地（正常游玩时大厅里的对手只在这儿）
var touch: TouchControls
var net: Net              # 局域网联机（net.gd）
var _raid_demo := false
var _touch := false      # 手机触屏模式（触屏设备自动开；桌面调试加 --touch）
var _warm := false       # 载入时预热首次使用的着色器 / 特效（warmup.gd）：手机和网页版开；自检默认不开，加 --warm 才开
var arena = null          # 剑冢 Boss 场（boss_arena.gd，PF-88 起按需 load，不标类型）
var hall: TestHall
var hall_portal: LevelPortal
## PF-10c（M-01 / M-02）主城常驻内存：主城模式下试剑台 / 剑冢 Boss / 斗法台陪练第一次进试剑台才建、回主城释放；
## 斗法场靠近入口才后台建、进别的关卡释放。--pf10c-baseline 全部走旧路（对照用）
# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const WorldPage := preload("res://scripts/worldmap/world_map.gd")
const Quests := preload("res://scripts/dailyquest/dq_data.gd")
const Season := preload("res://scripts/season/sp_data.gd")
const MapSheet := preload("res://scripts/worldmap/map_sheet.gd")
# 总开关与单项对照需共用PF-10c 的取值。
var _pf10c_base := PerfFlags.baseline("PF-10c")
var _pf10c_keep_hall := OS.get_cmdline_user_args().has("--pf10c-keep-hall")      # 试剑台离开后不释放（探针对照：保留 vs 释放）
var _hall_lazy := false        # 这一局试剑台是按需建的（主城模式且不是 baseline）
var hub: Node3D           # 主城大厅（hub_hall.gd）：正常游玩开机先到这里；老的灰色大厅变成主城里的「试剑台」
## 当前关卡：涩谷（city/city_level.gd，挂 raid_manager）/ 旧金山（sfgate/sf_level.gd）/ 斗法场（2026-12-10 起只剩这些）。
## 不标类型：各关卡的成员不一样，一律鸭子类型调用（接口见 docs/01 §3.3）
var level = null
var _gate_from := 0            # 回主城落在哪（hub.return_point）：-1 = 星球进的（主城南口）、-2 = 斗法场；拱门 12-03 删了，直接调 _enter_level 的自检保持 0
var _level_id := ""            # 当前（或正在进入的）关卡 id：city / sfgate / brawl（2026-12-10 木兰草原 / 沙海古墟 / 天工秘所连代码删了）
## 2026-12-09 涩谷（scripts/city/，用户：「将这个地图作为一个单独的关卡上传到游戏内，元婴可进」）：主城头顶第 5 颗星球，元婴进，单人、没有搜打撤管理器
const LEVEL_MIN_REALM := {"city": 0, "sfgate": 2}   # 和 hub_planets.gd 的 PLANETS 一致：2026-12-10 涩谷新手关（觉醒者起）；LV-90 起旧金山是共鸣者 ~ 领域者的图（21 级起）
const CITY_LEVEL := "res://scripts/city/city_level.gd"
## 2026-12-10 旧金山 · 金门大桥（scripts/sfgate/，原来只有独立测试场景 sfgate_test.tscn）接进正式游戏：主城头顶的星球「旧金山」
const SF_LEVEL := "res://scripts/sfgate/sf_level.gd"
## 2026-12-11 东京铁塔 / 纽约（原来只有各自的测试场景）：从学院大厅的超能传送门进，先是只逛的常驻世界（没有搜打撤管理器，往高空飞回主城）
const TOUR_LEVELS := {"tokyo_tower": "res://scripts/tokyo_tower/tt_level.gd", "nyc": "res://scripts/nyc/ny_level.gd"}
## 2026-12-10 常驻世界（用户：「所有关卡常驻，没有所谓房主进去的概念，也没有一关存留多久的概念 …… 把进入关卡的逻辑改为通用的游戏逻辑」）：
## 这几张图进去 = 连上局域网里这张图的世界（_join_world），没有开房 / 匹配 / 房主；不限时，陨落原地附近再起；人随进随出，世界一直在。
## 表在 scripts/world/world_clock.gd（net.gd / raid_manager.gd 认同一份）。正式游戏里的关卡只剩：涩谷、旧金山、试剑台（+ 主城里的斗法场）
const WorldClock := preload("res://scripts/world/world_clock.gd")
const WORLD_LEVELS := WorldClock.WORLD_MAPS
const LEVEL_TITLES := {"brawl": "万仙斗法场", "city": "涩谷",
		"sfgate": "旧金山", "tokyo_tower": "东京铁塔", "nyc": "纽约"}
var quest_boot: Node = null      # 新手任务的开机入口（scripts/quest/qs_boot.gd）
var level_ui: LevelSelect
var font: Font
var _hall_root: Node3D
var _hall_groups: Array = []   # 停用大厅时移出索敌分组的 [节点, 分组名]
var _debug_entry: Node       # 开发工具跟着主场景，换图时释放关卡面板而保留入口。
var _switching := false:
	set(value):
		if _switching == value:
			return
		_switching = value
		scene_switching_changed.emit(value)
		if is_instance_valid(_debug_entry):
			_debug_entry.call("scene_switching", value)
var _blur_rect: ColorRect
var _blur_mat: ShaderMaterial
var _warp_rect: ColorRect      # 手机档才有：冲击帧 / 空间扭曲那一层
var _warp_mat: ShaderMaterial
var _warp_bbc: BackBufferCopy  # 手机档：冲击帧那一层只读效果覆盖的那块屏幕（PF-09a）
var _fx_warm := 4             # 开头几帧两层都亮着（强度为零，看不出来）：把着色器先编好
var _mobile := false           # 手机画质档（触屏 / 网页版）
var _boss_test := false
var _evc: Dictionary = {}

# 新房间入口与旧开发流程互斥；主脚本只接已有的场景门和房间传输。
const RoomAuth := preload("res://scripts/net_v2/auth.gd")
const RoomGate := preload("res://scripts/net_v2/scene_gate.gd")
const RoomMotion := preload("res://scripts/net_v2/motion.gd")
# 战斗同步与本地控制器分离，只有服务器战斗基线能打开当前轮次。
const RoomCombat := preload("res://scripts/net_v2/sync.gd")
const RoomPacks := preload("res://scripts/content/content.gd")
const RoomProfile := preload("res://scripts/raid_profile.gd")
# 只经已确认的本人视图取本命和觉醒槽数，避免每颗键都复制完整图鉴。
const RoomInherit := preload("res://scripts/inherit/inherit_store.gd")
const ROOM_CITY := "res://scripts/net_v2/city_view.gd"
var _server_room := false
# NET-01（2026-12-30）：联机进野外图和单机走同一条 _load_level，怪、行人车流、破坏都在本机跑，房间只同步玩家和首领。
# --server-sim 回到旧的「服务端模拟 + 只读视图」，只给旧自检用。
var _room_field := false
var _room_hall: Node3D = null          # 联机大厅里的旁人
const ROOM_NET := "res://scripts/net_v2/room_net.gd"
var _field_loading := ""              # 正在本机载入的野外图
var _field_drop := false              # 载入途中断线：等这一趟载完立刻拆掉
var _field_retry := false
var _field_leave := false
var _room_armed := false             # 这次入房已照账号拿过兵器
var _field_weapon_t := 0.0
var _field_packets: Array = []        # 搜打撤管理器建好以前先到的私有包，按序补给它
var _room_auth: RoomAuth
var _room_gate: RoomGate
var _room_transport: Variant
var _room_state := ""
var _room_retry := false
var _room_self := -1
var _room_round := 0
var _room_people := {}
var _room_targets := {}
const RoomActors := preload("res://scripts/net_v2/room_actors.gd")
var _room_actors: RoomActors
var _room_dragon := 0
# 骑乘由房间接管角色，原玩家脚本不会再累计 Shift 按住时间。
var _room_ride_sprint := 0.0
# 同一份正式房视图管理本人和旁观龙，切图立即回收。
var _room_ride_view := preload("res://scripts/net_v2/dragon_view.gd").new()
var _room_pets := preload("res://scripts/net_v2/summon_view.gd").new()
# 表现随房间轮次创建，断线及切图不保留旧弹体。
const RoomFajue := preload("res://scripts/net_v2/fajue_view.gd")
var _room_fajue: RoomFajue
var _room_badges: Node3D
var _room_motion := RoomMotion.new()
var _room_combat := RoomCombat.new()
# 同一范围技会回多条伤害。飘字有每帧预算，镜头按起手与段号去重，不能拖慢移动和联机时钟。
# 各招 [逐下的震屏, 收尾那一下的震屏, 收尾是第几段]，取自 kit_zhenyue.gd 各次 _hit 的 trauma。只影响飘字和镜头，不参与结算。
const ROOM_IMPACT := {
	RoomCombat.HEAT: [0.04, 0.42, RoomCombat.HIT_FINISH],
	RoomCombat.BLITZ: [0.07, 0.4, 8],
	RoomCombat.BREATH: [0.03, 0.12, RoomCombat.HIT_FREEZE],
	RoomCombat.CLAP: [0.5, 0.5, 0],
	RoomCombat.RAY: [0.06, 0.7, RoomCombat.HIT_FINISH],
	RoomCombat.FLURRY: [0.05, 0.5, 10],
	RoomCombat.BOOM: [0.55, 0.55, 0],
	RoomCombat.SUN: [0.06, 0.7, 1],
	# 剑取自 kit_canghong3.gd。反斩和归剑引爆另按重击算，不看最后一列。
	RoomCombat.QI: [0.07, 0.4, RoomCombat.HIT_FINISH],
	RoomCombat.SHIELD: [0.0, 0.3, RoomCombat.HIT_FINISH],
	RoomCombat.DROP: [0.03, 0.5, RoomCombat.HIT_FINISH],
	RoomCombat.SEA: [0.012, 0.4, RoomCombat.HIT_DETONATE],
	RoomCombat.QI_AWAKE: [0.07, 0.4, RoomCombat.HIT_FINISH],
	RoomCombat.DOMAIN: [0.0, 0.3, RoomCombat.HIT_FINISH],
	RoomCombat.RIFT: [0.03, 0.5, RoomCombat.HIT_FINISH],
	RoomCombat.GATE: [0.22, 1.0, 0],
	# 普攻逐段取自 def_zhenyue.gd、def_canghong.gd 和 cg_m1.gd，觉醒四段接在普通四段后面。负一表示这一段没有重手。
	RoomCombat.ATTACK_FIST: [0.17, 0.17, -1], RoomCombat.ATTACK_FIST + 1: [0.2, 0.2, -1],
	RoomCombat.ATTACK_FIST + 2: [0.26, 0.26, -1], RoomCombat.ATTACK_FIST + 3: [0.14, 0.42, 0],
	RoomCombat.ATTACK_FIST + 4: [0.2, 0.2, -1], RoomCombat.ATTACK_FIST + 5: [0.23, 0.23, -1],
	RoomCombat.ATTACK_FIST + 6: [0.28, 0.28, -1], RoomCombat.ATTACK_FIST + 7: [0.14, 0.48, 0],
	RoomCombat.ATTACK_SWORD: [0.2, 0.2, -1], RoomCombat.ATTACK_SWORD + 1: [0.17, 0.36, RoomCombat.HIT_FINISH],
	RoomCombat.ATTACK_SWORD + 2: [0.025, 0.34, RoomCombat.HIT_FINISH], RoomCombat.ATTACK_SWORD + 3: [0.025, 0.42, RoomCombat.HIT_FINISH],
	RoomCombat.ATTACK_SWORD + 4: [0.2, 0.2, -1], RoomCombat.ATTACK_SWORD + 5: [0.17, 0.36, RoomCombat.HIT_FINISH],
	RoomCombat.ATTACK_SWORD + 6: [0.025, 0.34, RoomCombat.HIT_FINISH], RoomCombat.ATTACK_SWORD + 7: [0.025, 0.42, RoomCombat.HIT_FINISH],
	RoomCombat.AWAKEN: [0.5, 0.5, 0],
}
# 拳的持续招：哪颗键按着、对应哪次起手、放了多久。朝向每 0.1 秒报一次，伤害和收招都等房间。
const RoomRiyao := preload("res://scripts/heroes/kit_zhenyue.gd")
var _room_hold_key := KEY_NONE
var _room_hold := 0
var _room_hold_skill := 0
var _room_hold_t := 0.0
var _room_aim_t := 0.0
# 触屏的技能键没有物理键可查，按着没按着自己记。
const ROOM_TOUCH := {"room_attack": KEY_J, "room_awaken": KEY_V, "room_air_shot": KEY_E, "room_skill_next": KEY_Z,
		"room_summon": KEY_Q, "room_ult": KEY_R, "room_fruit": KEY_X}
var _room_hold_touch := false
# 雷神与离火的攻键要配对原先按下的设备，鼠标抬起不能释放键盘或触屏的同名键。
var _room_hold_mouse := false
const ROOM_SLOTS := {KEY_E: 0, KEY_Z: 1, KEY_Q: 2, KEY_R: 3}
# 出手以后带着自己走的那一段，本机先动，房间核对。见 net_v2/motion.gd 的 Drive。
var _room_drive := RoomMotion.Drive.new()
var _room_drive_seq := 0              # 正在走的是哪一次起手，被拒时据此收住
var _room_tick := 0
# 东京战损属于当前关卡实例，恢复时复用已建楼层，离开后不留跨地图的队列。
var _room_city_damage: Node
var _room_hp := 0.0
# 剑气状态的表现时钟：还剩多久、画了几道、按住时隔多久自动补画一道、按早了的那一下留多久。时长和冷却以房间为准。
const RoomHeroFx := preload("res://scripts/hero_fx.gd")
const RoomSkin := preload("res://scripts/weapon_skin/ws.gd")
const RoomChargeFx := preload("res://scripts/weapon_skin/charge_fx.gd")
const ROOM_BLADE := "res://scripts/heroes/kit_canghong2.gd"      # 剑的蓄力画面。用到才取，不进开局那一批
const RoomPeer := preload("res://scripts/remote_player.gd")
const RoomLoop := preload("res://scripts/raid_data.gd")
const ROOM_QI_TIME := [3.0, 6.0]      # kit_canghong3.QI_T0 / QI_T1，按等级取中间值
const ROOM_QI_AUTO := 0.2             # QI_AUTO
const ROOM_QI_WAIT := 0.3             # 上一下还没松干净就按了：等发送位空出来再补发
const ROOM_FX_SEA := 53               # kit_canghong3 的联机画面号，只按号播，不在这里常驻整份技能脚本
const ROOM_FX_QI := 54
const ROOM_FX_QI_END := 55
const ROOM_FX_SHIELD := 56
const ROOM_FX_DROP := 57
const ROOM_FX_GATE := 58
const ROOM_FX_CS := 50                # 剑蓄力放出去的那一道，见 kit_canghong2.FX_CS
const ROOM_FX_M1 := 51                # cg_m1 的一段普攻
var _room_qi_left := 0.0
var _room_qi_n := 0
var _room_qi_auto := 0.0
var _room_qi_wait := 0.0
# 觉醒：槽和剩余时间都以房间下发为准，写进 player.air 让原有的觉醒条、触屏「觉」键和身上的描边照常工作。
const RoomAwakenCine := preload("res://scripts/awaken_cine.gd")
const RoomQiFx := preload("res://scripts/qi_fx.gd")
const ROOM_CINE_LEAD := -0.35         # 演出自己只蓄 0.25 秒。多垫这一段，放开那一拍才对得上房间的 0.93 秒
var _room_awake := false
var _room_peer_awake := {}            # 房间说正在觉醒的旁人：实体号 → 代次
var _room_peer_lit := {}              # 已经给他描上边的木偶
var _room_peer_qi := 0
# 普攻和觉醒键按下时发送位可能还占着，留一小会儿，和单机按早了的缓冲一样只记最后一下。
const ROOM_TAP_WAIT := 0.25
const ROOM_HOLD_WAIT := 0.25          # 攻键按着、房间还没报「能按住」时多等多久
# 只记键盘、鼠标或触屏的真实按下。转空期间已松开的输入仍走旧点按，无须伪造松手号。
# 这一下攻键是哪个设备按的：0 已松开，1 键盘，2 鼠标，3 触屏。发出去之前就松了的按点按算。
var _room_j_device := 0
var _room_charge_k := 0.0             # 这一记蓄了几成。松手后留着，画那一刀用
var _room_charge_t := 0.0             # 松手后还等多久那一刀
var _room_yin: Node3D = null          # 正按着的阴魔斩，只画
var _room_charge_fx: Node3D = null       # 蓄力时脚下的气旋（weapon_skin/charge_fx.gd）
var _room_charge_kind := 0
var _room_charge_cue := false         # 这次蓄力闪过「够破防了」的金光
var _room_tap_key: int = KEY_NONE
# 记下点按时的方向，等待显示步刷新期间松开方向键不能改变同一次意图。
var _room_tap_stick := ""
var _room_tap_t := 0.0
# 相持交点只供同席画面使用，低频回执可能跨过多拍，不能在同一帧追补全部特效。
# 追踏的升、落、回弹由房间强制位移切段，本地只跟随同一段的姿势。
var _room_stomp_phase := -1
# 仅在确认换阶段时切姿势，避免同一步重复状态打断抡摔。
var _room_grip_pose := ""
var _room_pose_t := 0.0               # 普攻和觉醒的架势还摆多久，到点收回站姿
var _room_pop_frame := -1
var _room_pop_count := 0
var _room_shake_round := -1
var _room_shake_cast := -1
var _room_shake_index := -1
var _room_navigation := false


## PF-105（2026-12-11）：开机分段时间戳，带 --boot-marks 时打印 [boot] 行（网页 / 手机测开机时间用）
static var _bm_on: bool = OS.get_cmdline_user_args().has("--boot-marks")
var _bm_last := 0


func _bm(tag: String) -> void:
	var cover := get_node_or_null("/root/Cover/Screen")      # Windows 开机演出盖着时，每过一段补画一帧，见 boot_screen.gd
	if cover != null:
		cover.call("beat")
	if not _bm_on:
		return
	var now := Time.get_ticks_msec()
	print("[boot] %6d ms（+%5d）%s" % [now, now - _bm_last, tag])
	_bm_last = now


# 部分网页宿主只报告可见性变化。引用随主场景保留，退出时解绑，避免重进重复回调。
var _frame_visibility: JavaScriptObject


func _frame_visible_changed(_args: Array) -> void:
	Quality.apply_frames(bool(JavaScriptBridge.get_interface("document").hidden))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		Quality.apply_frames(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		Quality.apply_frames()


func _ready() -> void:
	_bm("进 main._ready（引擎启动 + 读主场景 / 预读脚本）")
	var args := OS.get_cmdline_user_args()
	# 桌面导出没有开发侧车，调试模板也不能降级到局域网。普通编辑器仍保留原自检。
	_server_room = RoomAuth.server_room() and (OS.has_feature("web") or OS.has_feature("editor"))
	# 进入联机世界前隔离演出慢动作，避免角色物理、预测和收发节奏一起降速。
	_room_field = _server_room and not args.has("--server-sim")
	(load("res://scripts/net_v2/room_mode.gd") as GDScript).set("local_hits", _room_field)
	# 怪和招式都在本机算时，顿帧、慢放照单机走，不影响收发节奏。
	if _server_room and not _room_field:
		Combat.set_room_clock(true)
	if _server_room or not Net.legacy_allowed():
		_room_auth = RoomAuth.new()
		add_child(_room_auth)
		if not _server_room:
			# ND-08 桌面发行模板不进入旧 LAN 或单机玩法。
			_room_auth.update_status("请使用网页版本进入房间")
			set_process(false)
			set_process_unhandled_input(false)
			return
		_room_transport = _room_auth.transport_for_room()
		# 在构造 Player、HUD 和大厅前切只读权威账号；本机独立服没有账号快照也能验证房间。
		RoomProfile.bind_remote(_room_transport, _room_field)
		RoomProfile.remote_actions().notes_changed.connect(_try_quest_boot)
		# 玩家往往先于存档生成，后到的本人等级必须驱动预测速度，避免高境界沿用炼气档。
		RoomProfile.remote_actions().refreshed.connect(_sync_room_realm)
	_boss_test = not _server_room and args.has("--boss-test")
	_duel_demo = not _server_room and args.has("--duel-shot")
	_raid_demo = not _server_room and args.has("--raid-shot")
	if not _server_room and _pf88_swap():
		return      # PF-88：演示 / 自检模式，下一帧换成 scripts/dev/main_dev.gd 再重跑 _ready，这一遍什么都不建
	if not _server_room:
		_pf88_hold_baseline()
	# PF-86：低内存档统一判定（网址 ?lowmem=、--low-mem、上次丢失标记、网页自动判定），结果写回 Warm.low_mem，后面各处只读它；
	# 再挂辉光关守卫（低内存档）和网页上下文丢失兜底。--pf86-baseline 只认命令行、不挂这两样
	Warm.low_mem = MemTier.decide()
	MemTier.install(self)
	# 用真实平台设置上限，避免后面的网页统一手机画质把电脑也限为 60 帧。
	Quality.start_frames()
	if OS.has_feature("web") and _frame_visibility == null:
		_frame_visibility = JavaScriptBridge.create_callback(_frame_visible_changed)
		JavaScriptBridge.get_interface("document").addEventListener("visibilitychange", _frame_visibility)
	_touch = args.has("--touch") or DisplayServer.is_touchscreen_available()
	# 2026-12-10 --web-tier：PC 上按网页同档跑（手机画质档 + 开机预热），但不出触屏控件，方便和网页版同等条件对比
	_mobile = _touch or OS.has_feature("web") or args.has("--web-tier")
	if _mobile:
		_apply_mobile_tier()
	get_tree().node_added.connect(_keep_node_added)
	_warm = args.has("--warm") or ((_touch or OS.has_feature("web") or args.has("--web-tier")) and not (_raid_demo or _duel_demo or _boss_test or _net_role() != ""))
	_setup_input()
	# 2026-11-26 上古传承的自检开关：--inherit-max（化龙满级满觉醒并装配）/ --inherit-grant=<id>[:lv[:aw]] / --inherit-mats=<n>（scripts/inherit/inherit_store.gd）
	var inh_cmd := ""
	if not _server_room:
		# 远程档不执行旧自检赠送，也不由主游戏改写本地传承。
		inh_cmd = str(preload("res://scripts/inherit/inherit_store.gd").apply_cmdline(preload("res://scripts/inherit/inherit_defs.gd").cmd_args()))
	if inh_cmd != "":
		print("[inherit] 自检开关：", inh_cmd)
	Sfx.root = self
	# 背景音乐 + 升级 / 技能 / 拾取这类事件音效的调度（2026-11-20，audio_director.gd；音频是生成服务出的，见 _tasks/audio_gen/prompts.md）
	var audio: Node = (load("res://scripts/audio_director.gd") as GDScript).new()
	audio.name = "AudioDirector"
	audio.set("main", self)
	add_child(audio)
	_bm("音频")
	# 2026-11-24 用户：「所有的文字太素了，能不能来点风格化的字体，比如毛笔字这种效果」—— 界面正文统一走 ui_style.gd 的 kai()：
	# 桌面版是本机的毛笔字体（华文新魏，找不到退回楷体，见那边的 BODY_FACES），网页 / 手机是随包带的开源字体
	# 2026-12-08 起界面整身换成「晴空漫画」风（scripts/vivid/）：正文 = 粗黑体，标题 / 数字 = 得意黑（VK.title()）
	font = (load("res://scripts/vivid/vk.gd") as GDScript).call("body")
	# 没单独设字体的文字都落到引擎默认字体，网页上没有系统中文字体可补，断线提示因此显示成方框。统一垫上正文字体。
	ThemeDB.fallback_font = font
	_bm("字体")
	Vfx.font = font

	# PF-10c：legacy（老自检 / 演示直接进老大厅、照旧放木人桩等）的判断提到这里——主城模式下试剑台开机不建（M-02），见 _pf10c_ensure_hall
	var legacy := not _server_room and _pf88_legacy()
	_hall_lazy = _server_room or ((not legacy or args.has("--hub-shot")) and not _pf10c_base)      # 2026-12-12 合并：--old-hall / --hall-count theirs 删了
	_hall_root = Node3D.new()
	_hall_root.name = "HallRoot"
	add_child(_hall_root)
	if not _hall_lazy:
		_new_hall()

	var vfx := Node3D.new()
	vfx.name = "Vfx"
	add_child(vfx)
	Vfx.root = vfx

	cam = CameraRig.new()
	cam.touch_mode = _touch
	cam.capture_mouse = not (_raid_demo or _touch or _duel_demo or _boss_test)
	if args.has("--hub-shot"):
		cam.capture_mouse = false
	add_child(cam)
	_bm("镜头")
	# 2026-12-04 用户：「镜头模糊的问题，不止是大厅，全局都是这样，你统一改造一下，我只需要场景外面的地方是背景虚化的即可」——
	# 镜头自带的远景虚化（景深）整个不要了：它按离镜头多远糊、天空算无限远，飘在天上的半透明东西（题字、门、技能特效）跟着天空一起糊。
	# 各关卡改景深的代码都先判 attributes != null，置空后它们全都不起作用。场景外的远景改由 back_blur.gd 按世界坐标虚化（只电脑上）
	cam.cam.attributes = null
	if not _mobile and RenderingServer.get_current_rendering_method() != "gl_compatibility" and not args.has("--no-back-blur"):
		var bb: MeshInstance3D = (load("res://scripts/back_blur.gd") as GDScript).new()
		bb.name = "BackBlur"
		bb.set("main", self)
		cam.cam.add_child(bb)
	# 2026-12-08 三渲二渲染测试（只电脑 Forward+）：`--cel` / `--cel=0~3` 起手档位，F8 轮换档位、F7 场景描线对照，见 scripts/cel/cel_mode.gd
	if not _mobile and RenderingServer.get_current_rendering_method() == "forward_plus":
		var cel: Node = (load("res://scripts/cel/cel_mode.gd") as GDScript).new()
		cel.name = "CelMode"
		cel.set("main", self)
		add_child(cel)

	player = Player.new()
	player.cam = cam
	player.vfx_root = vfx
	add_child(player)
	_bm("主角")
	player.global_position = Vector3(0, 0.1, 0)
	cam.target = player

	# Boss 自检里"按住攻击键 = 连发"照旧
	player.caster.demo_hold_attack = _boss_test

	swords = SwordManager.new()
	swords.player = player
	add_child(swords)
	_bm("飞剑")

	# 大厅里原来散着的木人桩、刀客、魔修、陪练木人、青禾：正常游玩不再放 —— 对手只在斗法台（spar_zone.gd）。
	# 老的自检 / 演示脚本还要用它们，那些模式下照旧放。（legacy 的判断在上面 _hall_root 那里，PF-10c 提前）
	if legacy:
		# PF-88：legacy 下本节点已换成 main_dev.gd，这几个放靶子的函数在那边，按名字调
		call("_spawn_enemies")
		call("_spawn_duelists")
		# 空战对手：Boss 自检里不放
		if not _boss_test:
			call("_spawn_air_foes")
	if (not legacy or args.has("--zone")) and not _hall_lazy:
		_new_spar()
	_build_postfx()
	_bm("切磋、后处理")

	hud = Hud.new()
	hud.font = font
	hud.touch = _touch
	# 两套界面共用本人资源投影。换轮由同步器原地清空，避免触屏单独续走旧时钟。
	if room_sim():
		hud.room_meter = _room_combat.inherit_view
	add_child(hud)
	_bm("HUD")
	if _touch:
		# 桌面调试：鼠标当手指
		if not DisplayServer.is_touchscreen_available():
			Input.emulate_touch_from_mouse = true
		touch = TouchControls.new()
		touch.player = player
		touch.cam = cam
		touch.font = font
		touch.room_navigation = room_sim()
		touch.room_meter = hud.room_meter
		add_child(touch)
	else:
		# 2026-12-28 电脑：按住 Tab 展开切换盘（手机的在 touch_controls 里）
		var pick := PickPc.new()
		pick.name = "PickPc"
		pick.main = self
		pick.player = player
		add_child(pick)

	# 剑冢 Boss 空战（大厅东侧，见 boss_arena.gd）；PF-10c：主城模式下第一次进试剑台才建
	if not _hall_lazy:
		_new_arena()

	# 切关黑场 / 载入字 / 洞府页的那一层（level_select.gd；2026-12-10 老的择境 / 入境页删了）
	level_ui = LevelSelect.new()
	level_ui.font = font
	add_child(level_ui)
	# 显式侧车与网页共用 SDK，不能同时注册旧房间回调。
	if not _server_room and Net.legacy_allowed():
		net = Net.new()
		net.name = "Net"
		net.player = player
		add_child(net)
		net.room_closed.connect(_on_room_closed)
	elif _room_field:
		net = (load(ROOM_NET) as GDScript).new()
		net.name = "Net"
		net.player = player
		add_child(net)
		net.call("bind_room", _room_transport)
	_bm("联网")
	# 大厅 = 超能学院（2026-12-11，scripts/academy/ac_hall.gd，底座 hub_hall.gd）：正常游玩开机先到大厅；自检 / 演示（上面的 legacy）不建大厅。
	# `--hub-shot` 是大厅自己的自检。老主城（`--old-hub`）2026-12-12 删了（用户定：地图只留最新的）
	if not legacy or args.has("--hub-shot"):
		hub = (load("res://scripts/academy/ac_hall.gd") as GDScript).new()
		hub.name = "Hub"
		hub.set("player", player)
		hub.set("cam", cam)
		hub.set("font", font)
		hub.set("mobile", _mobile)
		hub.set("main", self)
		if _server_room:
			hub.set_meta("server_room", true)
			if _room_field:
				hub.set_meta("room_field", true)
		add_child(hub)
		_bm("建大厅（ac_hall _ready）")
		if not _server_room:
			_add_quest_boot()
			if str(quest_boot.get("boot_ch")) != "":
				level_ui._fade.color.a = 1.0      # 新号开机直接进涩谷：别先露一眼主城
	if not (_duel_demo or _boss_test) and not _hall_lazy:
		_new_hall_portal()

	player.realm_changed.connect(_on_realm_changed)
	player.realm_ascended.connect(func(_i: int) -> void: hud.realm_up(player.realm))
	player.dun_changed.connect(swords.set_cloaked)  # 遁光：飞剑本体随主角一起隐藏/恢复
	if not room_sim():
		player.melee.combat_event.connect(_on_combat_event)
	# 境界从洞府存档里读（修为满了自动突破、存档里跟着升；自检 / 演示一律从炼气开始）——raid_profile.gd
	player.set_realm(preload("res://scripts/raid_profile.gd").boot_realm(), false)
	if hub != null:
		# 英雄只换招式 / 外观 / 打法，战斗数值跟存档境界走（2026-11-25 主干解耦，见 _tasks/decouple/CONTRACT.md 第 2 节）
		_bm("任务、境界")
		_apply_combat_mode("hub")
		_bm("英雄、武器")
		_place_in_hub(hub.call("spawn_point"), 0.0)
		_bm("主角放进主城")
	# 正常开发游玩和演示测试包才挂入口，主包无需预读面板或触碰已有自检流程。
	if not _server_room and not legacy and (OS.has_feature("editor") or OS.has_feature("pf58_debug")):
		const DEBUG_ENTRY := "res://_tasks/bigmap/map_debug_entry.gd"
		if ResourceLoader.exists(DEBUG_ENTRY):
			var script := load(DEBUG_ENTRY) as GDScript
			if script != null:
				_debug_entry = script.new()
				_debug_entry.name = "GameDebugEntry"
				add_child(_debug_entry)
	# 单机与联机共用手机和设置页，房间只限制未接管的载具操作。
	if not legacy:
		var ph: Node = (load("res://scripts/phone/ph_ctl.gd") as GDScript).new()
		ph.set("main", self)
		add_child(ph)
		_bm("手机入口")
	if _server_room:
		# 主城已真实建好，但首份服务端基线就绪前不开放进门或导航。
		_set_room_navigation(false)
		# 失败后的重试复用入房流程，只有明确退出才释放 SDK 会话。
		_room_auth.retry_requested.connect(_retry_room)
		_room_auth.exit_requested.connect(_leave_interrupted_game)
		RoomProfile.remote_actions().refreshed.connect(_resume_after_account)
		_room_auth.return_requested.connect(_return_to_hall)
		# 试玩入口仍走正式场景门和同一份版本校验。
		_room_auth.enter_requested.connect(func(): enter_from_gate("tokyo_tower" if RoomAuth.desktop_tower() else "city"))
		_room_auth.cancel_requested.connect(_cancel_room_build)
		_open_room.call_deferred()
		_mount_route_probe()
		return
	# PF-88：演示 / 自检的 _run_* 都在 scripts/dev/main_dev.gd（legacy 下本节点已换成它），按名字调
	if _boss_test:
		call("_run_boss_test")
	elif _net_role() != "":
		call("_run_net_demo", _net_role())
	elif _duel_demo and OS.get_cmdline_user_args().has("--touch-test"):
		call("_run_touch_test")
	elif _duel_demo:
		call("_run_duel_demo")
	elif _raid_demo:
		call("_run_raid_demo")
	elif args.has("--hub-shot") and hub != null:
		_run_hub_demo()
	elif args.has("--audio-test"):
		_run_audio_test()
	elif _warm:
		_bm("开机预热开始前（_ready 尾）")
		_boot_warm()
	_mount_route_probe()
	if not (_warm and not (_boss_test or _net_role() != "" or _duel_demo or _raid_demo or args.has("--hub-shot") or args.has("--audio-test"))):
		_web_boot(1.0, true)      # 不走开机预热的（自检 / 演示）：网页开机页直接撤
	# 2026-12-15 GM 换角色模型（按钮在 F10 GM 面板「角色」页）：只有编辑器 / 调试版挂
	if OS.is_debug_build():
		var lab: Node = (load("res://scripts/char_lab/char_lab.gd") as GDScript).new()
		lab.name = "CharLab"
		lab.set("main", self)
		lab.set("player", player)
		add_child(lab)
	if args.has("--hitch-probe"):
		# 「东西头一回进画面才现编着色器」的卡顿探针：开机流程和正式游玩一样，见 hitch_probe.gd
		add_child((load("res://scripts/hitch_probe.gd") as GDScript).new())
	# 自检探针（正常开机流程 + 主城，探针自己进图）。2026-12-10 木兰草原 / 新两关下线：--level-test / --level-shot 删了，
	# 借木兰草原当场地的那几个（--loot-test 等，基类 xiu_map_selftest.gd）改进涩谷
	for probe: Array in [
			["--loot-test", "res://scripts/loot_fx_selftest.gd"],      # 2026-11-30 开箱爆出 / 拾取光圈 / 顶部获得提示
			["--note-test", "res://scripts/note_feed_selftest.gd"], ["--art-test", "res://scripts/art_selftest.gd"], ["--dmg-pop-test", "res://scripts/dmg_pop_selftest.gd"], ["--crit-test", "res://scripts/crit_selftest.gd"], ["--entry-veil-test", "res://scripts/entry_veil_selftest.gd"],      # 2026-12-09 右上角提示队列（击败 / 获得）
			["--xp-pop-test", "res://scripts/xp_pop_selftest.gd"],      # 2026-12-04 杀怪修为飘字（2D 卡通、飞进身体）+ 左上角修为条
			["--result-test", "res://scripts/raid_result_selftest.gd"],      # 2026-12-04 撤离成功的卡通结算页
			["--hero-test", "res://scripts/hero_selftest.gd"], ["--tsb-show", "res://scripts/tsb_show.gd"],
			["--fj-show", "res://scripts/fajue/fj_show.gd"],      # 2026-12-01 法诀走查（试剑台里把各条修饰挨个放一遍、连拍）
			["--fj-loot", "res://scripts/fajue/fj_loot_test.gd"],      # 2026-12-01 法诀的功法作为大世界掉落（掉 / 捡 / 身死 / 撤离 / 法诀页）
			["--fj-chip", "res://scripts/fajue/fj_chip_test.gd"],      # 2026-12-02 玄冰锥砸地凿小坑
			["--fj-wpage", "res://scripts/fajue/fj_world_page_test.gd"],      # 2026-12-02 大世界里开法诀页
			["--fj-wheel", "res://scripts/fajue/fj_wheel_test.gd"],      # 2026-12-04 风火轮跟随 / 浮动 / 材质
			["--fan3c-test", "res://_tasks/inherit/batch_fan/fan3c_selftest.gd"],      # 2026-12-02 凡阶传承的通用 3C 接口（framework.md 第十一节）
			["--m1-test", "res://_tasks/inherit/batch_ling/m1_selftest.gd"],      # 2026-12-02 灵阶传承的换 M1 接口（framework.md 第十二节）
			["--brawl-rec", "res://_tasks/brawl/brawl_rec.gd"],      # 2026-12-03 万仙乱斗：把各枚传承的真实出招录成联机画面片段（AI 回放）
			["--brawl-test", "res://scripts/brawl/brawl_test.gd"],      # 2026-12-03 万仙乱斗：进场、量帧时、截图
			# 这三项只在开发自检表加载，移入自检目录防止正式包携带测试存档操作。
			["--gear-test", "res://_tasks/perf/gear_raid_test.gd"],      # 2026-12-10 装备系统：局内套装 / 暴击 / 背包 / 陨落不丢鉴定过的（带 --profile-tag=gear）
			["--sf-raid-test", "res://_tasks/perf/sf_raid_test.gd"],      # 2026-12-10 LV-90 旧金山搜打撤：三圈等级 / 怪池 / 首领 / 掉落（带 --max-lv --profile-tag=sf）
			["--world-test", "res://_tasks/perf/world_selftest.gd"],      # 2026-12-10 常驻世界：进图连世界 / 陨落原地再起 / 回主城；=a / =b 双开查换人撑联机
			["--city-entry", "res://scripts/city/city_entry_test.gd"],      # 2026-12-09 涩谷：主城的涩谷星球进图 / 传送阵撤离回主城（网页版不能在命令行指定场景，正式开机走这里）
			["--flight-test", "res://scripts/flight/fl_selftest.gd"],      # 2026-12-14 超能飞行：手感 / 耗蓝 / 各段位燃烧 / 撞穿可破坏建筑
			["--char-test", "res://scripts/char_lab/char_lab_test.gd"],      # 2026-12-15 GM 换角色模型
			["--city-web-perf", "res://scripts/city/city_boot.gd"],      # 2026-12-10 PF-50 涩谷网页测量模式（PFCITY 各段 + window.__pfCity，跑完不退出）
			["--pf98-prof", "res://_tasks/perf/pf98_script_prof.gd"],      # 2026-12-11 PF-98 每帧脚本耗时排行（网页 / 手机实测，PF98 WIN / TOP）
			["--mem-hud", "res://_tasks/bigmap/map_perf_mem_hud.gd"],      # 2026-12-10 PF-80 内存曲线面板（=feed 只把读数喂给页面钩子 _tasks/web_mem/mem_hud.js）
			["--awaken-test", "res://_tasks/awaken/awaken_selftest.gd"],      # 2026-12-23 觉醒只靠打斗攒、满了弹觉醒键
			["--weapon-test", "res://_tasks/weapon/weapon_selftest.gd"]]:      # 2026-12-03 兵器（拳 / 剑 / 法诀）切换、锁定、触屏轮盘
		var key: String = probe[0]
		var hit := ""
		for ai in args.size():
			var a: String = args[ai]
			if a == key or a.begins_with(key + "="):
				if a.contains("="):
					hit = a.get_slice("=", 1)
				elif ai + 1 < args.size() and not String(args[ai + 1]).begins_with("--"):
					hit = String(args[ai + 1])      # `--level-test desert` 这种分开写的
				break
		if hit == "" and not args.has(key):
			continue
		if not ResourceLoader.exists(String(probe[1])):
			push_error("[probe] %s 要的 %s 还没有" % [key, probe[1]])
			continue
		var pn: Node = (load(String(probe[1])) as GDScript).new()
		pn.set("m", self)
		pn.set("arg", hit)
		add_child(pn)


# PF-107 四图 + 大厅统一测量路线。联机路径在自检表之前就返回，所以单独挂。正式包不带 _tasks，带了参数也只会打一行提示。
func _mount_route_probe() -> void:
	const ROUTE := "res://_tasks/sim_test/map_route.gd"
	for a: String in OS.get_cmdline_user_args():
		if a == "--map-route" or a.begins_with("--map-route="):
			if not ResourceLoader.exists(ROUTE):
				push_warning("[probe] 测量脚本没打进本包，出包要加 --with-probe")
				return
			var probe: Node = (load(ROUTE) as GDScript).new()
			probe.set("m", self)
			probe.set("arg", a.get_slice("=", 1) if a.contains("=") else "")
			add_child(probe)
			return


# ---------- PF-88（M-07）：演示 / 自检代码不进正式开机 ----------
## 演示 / 自检那组函数（_run_* 和只有它们用的工具）搬到 scripts/dev/main_dev.gd（extends 本脚本）：legacy 参数下 _ready 一开头把
## 场景根的脚本换成它；正式开机不读它（脚本读进来就常驻到退出，网页 wasm 堆只涨不缩）。只在某关卡用的脚本也改成用到时才 load
## （搜打撤那条链见 _enter_level 的 PF88_RAID_PRELOAD，剑冢 Boss 见 _new_arena）。
## --pf88-baseline：开机照旧把这些都读进来拿着（对照内存用；流程不变）
const PF88_DEV := "res://scripts/dev/main_dev.gd"
## 合并 origin/develop（2026-12-12）后：trailer / raid_pace_test / 木兰草原 / block_preview 连文件删了，只剩这几个
const PF88_BASELINE := [PF88_DEV, "res://scripts/swordsman.gd", "res://scripts/raid_selftest.gd", BOSS_ARENA]
## 搜打撤局内循环（raid_manager.gd）那条链里开机用不到的脚本，叶子在前（读父脚本时依赖已在缓存，只编它自己）。
## 按 PF-88 静态依赖分析生成（_tasks/perf/pf88_boot_scripts.gd 能列出实际已读的）；漏登记的只会被父脚本连带编进同一帧，已在缓存的跳过。
## 2026-12-12 合并：木兰草原 / 沙海 / 天工下线，搜打撤改由涩谷（city_raid）/ 旧金山（sf_raid）经 raid_kit/rk_glue.gd 在关卡 _ready 里 load，
## 所以这条链改挂到这两张图（PF88_RAID_LEVELS）；ex_geo / raid_geo 已删，补上 raid_kit 和装备（gear）那几个叶子
const PF88_RAID_PRELOAD := [
	"res://scripts/raid_mob.gd", "res://scripts/ally_brain.gd", "res://scripts/ally_puppet.gd", "res://scripts/ally_team.gd",
	"res://scripts/ex/ex_worm.gd", "res://scripts/ex/ex_boss.gd",
	"res://scripts/fajue/fj_arts.gd", "res://scripts/fajue/fj_defs.gd", "res://scripts/fajue/fj_rules.gd", "res://scripts/fajue/fj_store.gd",
	"res://scripts/fajue/fj_loot.gd", "res://scripts/fajue/fj_card.gd", "res://scripts/fajue/fj_world.gd",
	"res://scripts/xp_pop.gd", "res://scripts/insight_fx.gd", "res://scripts/loot_orb.gd", "res://scripts/raid_camps.gd",
	"res://scripts/raid_result_fx.gd", "res://scripts/vivid/hud_kit_raid_nodes.gd", "res://scripts/vivid/notify_feed.gd", "res://scripts/raid_hud.gd",
	"res://scripts/raid_pickup.gd", "res://scripts/raid_search.gd", "res://scripts/realm_broadcast.gd", "res://scripts/shen_shi.gd",
	"res://scripts/raid_manager.gd",
	"res://scripts/gear/gear_defs.gd", "res://scripts/gear/gear.gd",
	"res://scripts/raid_kit/rk_rules.gd", "res://scripts/raid_kit/rk_skins.gd", "res://scripts/raid_kit/rk_loot.gd",
	"res://scripts/raid_kit/rk_geo.gd", "res://scripts/raid_kit/rk_glue.gd",
]
## 挂搜打撤的图 → 本图自己的那一段（接在 PF88_RAID_PRELOAD 后面读；涩谷的 city_geo / city_raid 依赖 city_world，排在 ENTRY_PRELOAD 之后，见 _enter_level）
const PF88_RAID_LEVELS := {
	"city": ["res://scripts/city_raid/city_geo.gd", "res://scripts/city_raid/city_raid.gd"],
	"sfgate": ["res://scripts/sf_raid/sf_raid_geo.gd", "res://scripts/sf_raid/sf_raid.gd"],
}
# 总开关与单项对照需共用PF-88 的取值。
var _pf88_base := PerfFlags.baseline("PF-88")
var _pf88_keep: Array = []         # --pf88-baseline 下开机读进来的脚本（拿着不放，等于以前 preload 的常驻）


## legacy = 老自检 / 演示（直接进老大厅、放木人桩等），这些模式的代码都在 main_dev.gd
func _pf88_legacy() -> bool:
	return _boss_test or _duel_demo or _raid_demo or _net_role() != ""      # 2026-12-12 合并：老大厅那组演示开关 theirs 连代码删了


## true = 这次是 legacy、而本节点还挂着正式的 main.gd：这一遍什么都不建，下一帧把脚本换成 main_dev.gd 再重跑 _ready。
## 换的是脚本不是节点：场景根、current_scene、探针 instantiate 后拿着的引用都照旧有效
func _pf88_swap() -> bool:
	if (get_script() as Script).resource_path != "res://scripts/main.gd" or not _pf88_legacy():
		return false
	if not ResourceLoader.exists(PF88_DEV):
		push_error("[pf88] 演示模块 %s 不在（正式包不带）：演示 / 自检参数不可用" % PF88_DEV)
		return false
	set_process(false)
	set_process_unhandled_input(false)
	set_script.call_deferred(load(PF88_DEV))
	call_deferred("_pf88_resume")
	print("[pf88] 演示 / 自检模式：换用 ", PF88_DEV)
	return true


## 换完脚本（新脚本的成员是全新的默认值）：引擎不会再发一次 ready，这里补开处理、手动重跑 _ready
func _pf88_resume() -> void:
	set_process(true)
	set_process_unhandled_input(true)
	_ready()


func _pf88_hold_baseline() -> void:
	if not _pf88_base or not _pf88_keep.is_empty():
		return
	for p: String in PF88_BASELINE:
		if ResourceLoader.exists(p):
			_pf88_keep.append(load(p))
	print("[pf88] baseline：开机读进 %d 个演示 / 关卡脚本并拿着" % _pf88_keep.size())


# ---------- 留住着色器 ----------
## StandardMaterial3D / ParticleProcessMaterial 的着色器是引擎按「功能组合」（透明方式、是否受光、裁剪面、自发光…）现生成的，
## 同一种组合的材质共用一份、按引用计数管理：用它的最后一个材质一释放，着色器跟着释放；下次再出现同样组合的材质，
## 又得重新生成、编译、链接。战斗特效的材质都是用完就扔的（剑影、火星、飞剑的剑身…），于是打着打着就一遍遍重编 ——
## 桌面显卡有驱动缓存感觉不到，网页版上每次一百多毫秒，就是那种「打斗时隔一会儿顿一下」。
## 做法：每一种组合留住第一份见到的材质不放手（_keep），着色器就一直在。新节点进树的下一帧看一眼它用的材质（那时才配齐）。
var _keep := {}                # 功能组合的签名 → 留着的那份材质
var _keep_queue: Array = []
var keep_seen := 0             # 看过多少个材质（自检打印）


func _keep_node_added(n: Node) -> void:
	if n is GeometryInstance3D:
		_keep_queue.append(n)


func _keep_step() -> void:
	if _keep_queue.is_empty():
		return
	var q := _keep_queue
	_keep_queue = []
	for n: Variant in q:
		if not is_instance_valid(n):
			continue
		var gi := n as GeometryInstance3D
		# 出招时一帧能进来几十个节点，槽位大多是空的、有的也多半是自写着色器（_keep_mat 对这两种都是直接返回）：
		# 在这里就挡掉，省掉那几十次函数调用
		var m := gi.material_override
		if m != null and not m is ShaderMaterial:
			_keep_mat(m)
		m = gi.material_overlay
		if m != null and not m is ShaderMaterial:
			_keep_mat(m)
		if gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			_keep_mesh(mi.mesh)
			for i in mi.get_surface_override_material_count():
				m = mi.get_surface_override_material(i)
				if m != null and not m is ShaderMaterial:
					_keep_mat(m)
		elif gi is CPUParticles3D:
			_keep_mesh((gi as CPUParticles3D).mesh)
		elif gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm != null:
				_keep_mesh(mm.mesh)
		elif gi is GPUParticles3D:
			var gp := gi as GPUParticles3D
			_keep_mat(gp.process_material)
			for i in gp.draw_passes:
				_keep_mesh(gp.get_draw_pass_mesh(i))


func _keep_mesh(mesh: Mesh) -> void:
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if m != null and not m is ShaderMaterial:
			_keep_mat(m)


func _keep_mat(m: Material) -> void:
	if m == null:
		return
	var key := 0
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		# 凡是会改变生成出来的着色器代码的开关都算进签名（宁多勿少：多算只是多留几份副本，少算会漏掉某种组合）
		key = hash([b.get_class(), b.transparency, b.shading_mode, b.blend_mode, b.cull_mode, b.depth_draw_mode, b.no_depth_test,
				b.vertex_color_use_as_albedo, b.vertex_color_is_srgb, b.billboard_mode, b.billboard_keep_scale, b.use_particle_trails,
				b.emission_enabled, b.emission_operator, b.diffuse_mode, b.specular_mode, b.disable_receive_shadows, b.disable_ambient_light,
				b.disable_fog, b.texture_filter, b.texture_repeat, b.grow, b.fixed_size, b.use_point_size, b.distance_fade_mode,
				b.proximity_fade_enabled, b.rim_enabled, b.normal_enabled, b.clearcoat_enabled, b.anisotropy_enabled, b.ao_enabled,
				b.heightmap_enabled, b.subsurf_scatter_enabled, b.backlight_enabled, b.refraction_enabled, b.detail_enabled,
				b.uv1_triplanar, b.uv2_triplanar, b.alpha_antialiasing_mode, b.albedo_texture_msdf, b.albedo_texture_force_srgb,
				b.shadow_to_opacity, b.emission_on_uv2, b.ao_on_uv2, b.detail_blend_mode, b.detail_uv_layer, b.uv1_world_triplanar,
				b.uv2_world_triplanar, b.albedo_texture != null and b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED])
	elif m is ParticleProcessMaterial:
		var p := m as ParticleProcessMaterial
		var sig: Array = [p.emission_shape, p.particle_flag_align_y, p.particle_flag_rotate_y, p.particle_flag_disable_z, p.turbulence_enabled,
				p.collision_mode, p.sub_emitter_mode, p.attractor_interaction_enabled, p.color_ramp != null, p.color_initial_ramp != null,
				p.alpha_curve != null, p.emission_curve != null, p.directional_velocity_curve != null, p.orbit_velocity_curve != null,
				p.radial_velocity_curve != null, p.scale_over_velocity_curve != null, p.velocity_limit_curve != null, p.inherit_velocity_ratio != 0.0]
		for i in ParticleProcessMaterial.PARAM_MAX:
			sig.append(p.get_param_texture(i) != null)
		key = hash(sig)
	else:
		return
	keep_seen += 1
	if not _keep.has(key):
		# 留的是这份材质本身，不是副本：材质的着色器是「第一次真被拿去画」时才生成的，没上过场的副本不占引用计数、留不住
		_keep[key] = m


## 手机画质档（触屏设备 / 网页版）：开机就定好（中途改这些会让一批着色器重编）。
##   · 3D 画面按 720 线出、再放大到屏幕（界面仍是原生分辨率）：手机屏动辄 1080p 以上再乘设备像素比，原生分辨率画 3D 太吃填充率
##   · 不开多重采样；日影的软边用最便宜的一档、阴影图 2048
##   · 不要动态点光（飞剑 / 火球身上的灯、命中的闪光）：这套渲染里一盏灯就让它照到的整块地表每个像素多算一遍光照
##   · 命中特效减层、同帧限量（Vfx.lite）
func _apply_mobile_tier() -> void:
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_fit_3d_scale()
	get_window().size_changed.connect(_fit_3d_scale)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	# PF-84：阴影图集（16 位深度，2048² 约 8 MB，1024² 约 2 MB）。默认手机档 2048 不变；低内存档（Warm.low_mem，PF-86 之前用 --low-mem）1024，
	# 影子边会更糊，交用户确认（MO-Q2）。--pf84-shadow=N 覆盖（截图 / 量数对照用）；--pf84-baseline 一律 2048
	var pf84_args := OS.get_cmdline_user_args()
	# 总开关与单项对照需共用PF-84 的取值。
	var pf84_base := PerfFlags.baseline("PF-84", pf84_args)
	var shadow_px := 1024 if Warm.low_mem and not pf84_base else 2048
	var dpr_cap := 2.0 if pf84_base else MemTier.dpr_cap_default()      # PF-86：低内存档 1.5（MO-Q2），其余 2；--dpr-cap=N 仍覆盖，--pf84-baseline 仍是 2
	if not pf84_base:
		for a: String in pf84_args:
			if a.begins_with("--pf84-shadow="):
				shadow_px = clampi(int(a.get_slice("=", 1)), 256, 8192)
			elif a.begins_with("--dpr-cap="):
				dpr_cap = clampf(float(a.get_slice("=", 1)), 0.5, 4.0)
	RenderingServer.directional_shadow_atlas_set_size(shadow_px, true)
	set_meta("pf84_shadow_atlas", shadow_px)      # 探针 pf84_render_targets.gd 读（引擎没有取图集尺寸的接口）
	set_meta("pf84_dpr_cap", dpr_cap)
	Vfx.lights = false
	Vfx.lite = true
	# PF-09a（R-20）：网页版设备像素比封顶 2。引擎每帧按 window.devicePixelRatio 定画布大小（界面 / 读屏全屏特效都按它画），
	# 高分屏手机是 3，界面层和读屏特效的像素数是 2 的 2.25 倍；封顶后浏览器把 2 倍的画布放大到屏上，文字仍清楚（3D 本来就按 720 线出）。
	# 包的是原取值函数，浏览器缩放 / 换屏照常跟着变；window.__dprCap 可在页面里改（网页实测时设大一点就是改前的样子）
	if OS.has_feature("web"):
		# PF-84：--dpr-cap=N 改封顶值（数值等 PF-81 真机阶梯定；不带时仍是 2，--pf84-baseline 也是 2）
		JavaScriptBridge.eval("(function(){try{if(window.__dprCap)return;var d=Object.getOwnPropertyDescriptor(window,'devicePixelRatio')||Object.getOwnPropertyDescriptor(Window.prototype,'devicePixelRatio');if(!d||!d.get)return;var g=d.get;window.__dprCap=" + str(dpr_cap) + ";Object.defineProperty(window,'devicePixelRatio',{get:function(){return Math.min(window.__dprCap,g.call(window)||1);},configurable:true});}catch(e){}})()", true)


func _fit_3d_scale() -> void:
	# PF-115：窗口变化只更新基准，避免冲掉稳帧系数或重复乘上一次的结果。
	if has_meta("debug_quality_scale"):
		Quality.set_scale_base(get_viewport(), float(get_meta("debug_quality_scale")))
		return
	var h := float(get_window().size.y)
	# PF-52f：下限 0.5 → 0.33（本函数只在手机档调）。只影响画布高 > 1440 的高 DPR 大屏，例如 2160 高时 3D 从 1080 线降到 720 线；
	# 兼容渲染器的辉光链也按 3D 内部分辨率算，一并变小。--pf52f-baseline 还原 0.5
	# 总开关与单项对照需共用PF-52f 的取值。
	var k_min := 0.5 if PerfFlags.baseline("PF-52f") else 0.33
	var k := clampf(720.0 / maxf(h, 1.0), k_min, 1.0)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scale3d="):
			k = clampf(float(a.get_slice("=", 1)), 0.25, 1.0)
	Quality.set_scale_base(get_viewport(), k)


## 开机预热（大厅）：黑幕后面把战斗里第一次会用到的着色器 / 特效都画一遍（见 warmup.gd），做完再亮场
func _boot_warm() -> void:
	player.process_mode = Node.PROCESS_MODE_DISABLED
	level_ui._fade.color.a = 1.0
	level_ui.set_loading("正在接入超能学院")
	_web_boot(0.1)
	_bm("开机预热开始")
	var campus: Variant = hub.get("campus") if hub != null else null
	# PF-182：网页开机页还盖着整张画布，学院建齐以前画出来的都没人看得到。停画、每帧多建，建齐再开始画
	var unseen := OS.has_feature("web") and is_instance_valid(campus) and (campus as Node).has_method("hurry") \
			and not bool((campus as Node).get("visuals_built")) and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	if unseen:
		(campus as Node).call("hurry")
		RenderingServer.render_loop_enabled = false
	await get_tree().process_frame
	await get_tree().process_frame
	_bm("头两帧")
	# PF-109b：学院画面分帧建。预热末尾要环视一圈编材质，等它建齐才编得全，揭幕时也不会看到楼一块块冒出来
	# 联机还未申请席位，学院建场异常不能让这次可选的环视预热永久挡住入房。
	var deadline := Time.get_ticks_msec() + 30000
	while is_instance_valid(campus) and not bool((campus as Node).get("visuals_built")):
		if _server_room and Time.get_ticks_msec() >= deadline:
			push_warning("学院画面尚未就绪，按当前可见内容预热")
			break
		await get_tree().process_frame
	if unseen:
		RenderingServer.render_loop_enabled = true
	_bm("学院画面建齐")
	var steps := [0]
	await Warm.run(self, player, cam, "hall", func(t: String) -> void:
		level_ui.set_loading("正在接入超能学院 · " + t)
		steps[0] += 1
		_web_boot(0.15 + 0.65 * (1.0 - exp(-float(steps[0]) / 4.0))), null, [swords])
	# PF-100：预热画过的读屏缓冲（2D 冲击帧 / 3D 空间波动）放掉，等真用到再建；默认关，开关和说明见 pf100_screen_buf.gd
	add_child((load("res://scripts/pf100_screen_buf.gd") as GDScript).new() as Node)
	level_ui.set_loading("")
	# 开机揭幕时房间还没给基线，不能在淡出的半秒里把移动权交还玩家。
	if not _server_room:
		player.process_mode = Node.PROCESS_MODE_INHERIT
	_web_uncover()      # 网页开机页（web/boot_shell.html）走满、扎进大屏：等下面真的能玩了再揭
	if quest_boot != null and str(quest_boot.get("boot_ch")) != "":
		return      # 新号接着进涩谷（黑幕留着，进场那边自己揭开）
	await level_ui.fade(0.0, 0.5)


## 开机页一直盖到玩家真能动为止：新号直进涩谷、联机等房间放行，都接在同一条进度后面（判断在 boot_cover.gd）。只管表现，不等也不拦下面的流程
func _web_uncover() -> void:
	if not OS.has_feature("web"):
		return
	var cover := preload("res://scripts/boot_cover.gd")
	var since := Time.get_ticks_msec()
	var told := -1
	var said := 0
	await get_tree().process_frame
	while true:
		var left := cover.wait_left(self, Time.get_ticks_msec() - since)
		if left < 0.0:
			break
		# 数没变也隔几秒报一次：等房间放行时进度不动，别让页面以为游戏卡死了
		if floori(left * 50.0) != told or Time.get_ticks_msec() - said > 5000:
			told = floori(left * 50.0)
			said = Time.get_ticks_msec()
			_web_boot(0.8 + 0.18 * left, false, "正在进入房间" if _server_room else "正在进入学院")
		await get_tree().process_frame
	_web_boot(1.0, true)


## 2026-12-17 网页开机页（web/boot_shell.html：开场动效 + 底部进度，导出预设 html/custom_html_shell）：开机预热的进度报给它（0..1），
## done = 预热完了，让它走满、推进大屏。它一直盖在画布上面，Godot 自己的开机图和预热时的黑幕都在它底下。桌面版什么都不做
func _web_boot(p: float, done := false, tip := "正在进入学院") -> void:
	if not OS.has_feature("web"):
		return
	if done:
		JavaScriptBridge.eval("window.__boot&&window.__boot.done()", true)
	else:
		JavaScriptBridge.eval("window.__boot&&window.__boot.set(%.3f,'%s')" % [p, tip], true)


func _on_realm_changed(_idx: int) -> void:
	swords.apply_realm(player.realm)
	# 这个境界的三式剑诀名：字贴图先排队画好，第一次放招时不用现画
	CombatWord.queue_words(Realm.art_info(player.realm)["stages"])


## 战斗字：3D 发光毛笔字立在角色身边（见 combat_word.gd），敌方状态写在敌人头顶，自己的写在主角头顶
func _on_combat_event(kind: String, info: Dictionary) -> void:
	_evc[kind] = int(_evc.get(kind, 0)) + 1
	var head := player.center() + Vector3.UP * 1.35
	match kind:
		"enemy_break":
			CombatWord.pop("破防", info.get("pos", head) + Vector3.UP * 1.45, Color(1.0, 0.32, 0.22), 1.1)
		"execute":
			CombatWord.pop("斩", info.get("pos", head) + Vector3.UP * 1.3, Color(1.0, 0.18, 0.14), 1.6)
		"self_broken":
			CombatWord.pop("架势崩溃", head, Color(1.0, 0.5, 0.25), 0.8)
		"recoiled":
			CombatWord.pop("被弹开", head, Color(0.7, 0.8, 1.0), 0.8)
		# ---- 空战斗法（air_melee.gd / air_foe.gd）----
		"air_launch":
			var w: String = {"fwd": "崩", "up": "挑", "down": "陨"}.get(str(info.get("kind", "fwd")), "崩")
			CombatWord.pop(w, (info.get("pos", head) as Vector3) + Vector3.UP * 1.6, Color(1.0, 0.82, 0.4), 1.3)
		"air_chase":
			CombatWord.pop("追身", head,
					Realm.line_color(player.realm).lerp(Color.WHITE, 0.4), 0.8)
		"air_vanish":
			CombatWord.pop("瞬身", head, Color(0.75, 0.9, 1.0), 1.1)
		"air_counter":
			CombatWord.pop("瞬身剑诀" if bool(info.get("blast", false)) else "瞬身反击", head, Color(1.0, 0.85, 0.45), 1.0)
		"air_grab":
			CombatWord.pop("擒拿", head, Color(0.85, 0.65, 1.0), 1.0)
		"air_otg":
			match str(info.get("kind", "")):
				"stomp":
					CombatWord.pop("坠星踏", head, Color(1.0, 0.8, 0.4), 1.2)
				"rain":
					CombatWord.pop("剑雨灌顶", head, Color(0.6, 0.9, 1.0), 1.2)
		"air_swat":
			if bool(info.get("back", false)):
				CombatWord.pop("弹回", head, Color(1.0, 0.86, 0.45), 1.0)
		"air_brawl":
			CombatWord.pop("拳劲对拼", (info.get("pos", head) as Vector3) + Vector3.UP * 2.2, Color(1.0, 0.85, 0.4), 1.4)
		"air_brawl_end":
			var bw := bool(info.get("win", false))
			CombatWord.pop("胜" if bw else "溃", (info.get("pos", head) as Vector3) + Vector3.UP * 1.8,
					Color(1.0, 0.82, 0.4) if bw else Color(1.0, 0.3, 0.25), 1.5)
		"air_break":
			CombatWord.pop("破防", (info.get("pos", head) as Vector3) + Vector3.UP * 1.4, Color(1.0, 0.32, 0.22), 1.2)
		"air_repelled":
			CombatWord.pop("被震开", head, Color(0.7, 0.8, 1.0), 0.8)
		"air_parried":
			CombatWord.pop("被弹开", head, Color(0.7, 0.8, 1.0), 0.8)
		"air_tech":
			CombatWord.pop("受身", head, Color(0.75, 0.9, 1.0), 0.8)
		"foe_burst":
			CombatWord.pop("挣脱", (info.get("pos", head) as Vector3) + Vector3.UP * 1.4, Color(1.0, 0.45, 0.35), 1.1)
		"foe_tech":
			CombatWord.pop("受身", (info.get("pos", head) as Vector3) + Vector3.UP * 1.4, Color(1.0, 0.6, 0.5), 0.8)
		"foe_vanish":
			CombatWord.pop("瞬身", (info.get("pos", head) as Vector3) + Vector3.UP * 1.4, Color(1.0, 0.45, 0.35), 1.0)
		"air_crash":
			if bool(info.get("ground", true)):
				CombatWord.pop("坠", (info.get("pos", head) as Vector3) + Vector3.UP * 2.6, Color(1.0, 0.6, 0.3), 1.5)
		"air_kill":
			CombatWord.pop("斩", (info.get("pos", head) as Vector3) + Vector3.UP * 1.3, Color(1.0, 0.18, 0.14), 1.6)
		"air_skill":
			if player.fruit != null and bool(player.fruit.get("active")):
				# 2026-11-26 化龙果实：龙招的招名平时苍青、觉醒金赤（同龙焰配色），再抬高一截、往镜头右侧让开（别正好盖在锁定的目标上）
				# 2026-11-26 晚 上古传承：按这一招是不是觉醒版（按槽觉醒，info.aw）挑传承的配色（def.palette）
				var dcol: Color = player.fruit.call("pal_col", bool(info.get("aw", player.air.awake_t > 0.0)))
				var rgt: Vector3 = cam.global_basis.x if cam != null else Vector3.RIGHT
				rgt = Vector3(rgt.x, 0.0, rgt.z).normalized() if Vector3(rgt.x, 0.0, rgt.z).length_squared() > 1e-4 else Vector3.RIGHT
				# 2026-12-03 跟着出招的人走（冲刺类技能冲出去几米，招名不再留在出招点、被镜头追上糊半屏）
				CombatWord.pop(str(info.get("name", "")), head + Vector3.UP * 2.0 + rgt * 1.3, dcol.lerp(Color.WHITE, 0.2), 0.42, player)
			elif player.hero_id != "":
				# 2026-11-25 英雄档：招名小一号、抬到头顶上方（原来那么大一个字正好盖在出招的人身上，拳脚和特效都被挡住）
				CombatWord.pop(str(info.get("name", "")), head + Vector3.UP * 1.1, Realm.line_color(player.realm).lerp(Color.WHITE, 0.3), 0.42)
			else:
				CombatWord.pop(str(info.get("name", "")), head + Vector3.UP * 0.3, Realm.line_color(player.realm).lerp(Color.WHITE, 0.3), 0.9)
		"air_clash_warn":
			CombatWord.pop("飞剑来袭", (info.get("pos", head) as Vector3) + Vector3.UP * 2.0, Color(1.0, 0.4, 0.3), 1.3)
		"air_clash":
			CombatWord.pop("飞剑对波", (info.get("pos", head) as Vector3) + Vector3.UP * 2.6, Color(1.0, 0.85, 0.4), 1.6)
		"air_clash_press":
			var mine := bool(info.get("mine", true))
			CombatWord.pop("压制" if mine else "被压制", (info.get("pos", head) as Vector3) + Vector3.UP * 2.4,
					Color(1.0, 0.85, 0.4) if mine else Color(1.0, 0.4, 0.3), 1.3)
		"air_clash_end":
			var won := bool(info.get("win", false))
			CombatWord.pop("破" if won else "溃", (info.get("pos", head) as Vector3) + Vector3.UP * 1.8,
					Color(1.0, 0.82, 0.4) if won else Color(1.0, 0.3, 0.25), 1.6)
		"air_awaken":
			if not bool(info.get("cine", false)):      # 有觉醒演出时题字由演出自己打（awaken_cine.gd），这里不再飘「觉醒」
				CombatWord.pop("觉醒", head + Vector3.UP * 0.4, Realm.line_color(player.realm).lerp(Color.WHITE, 0.3), 1.6)
		"air_hurt":
			if bool(info.get("dead", false)):
				CombatWord.pop("败", head, Color(1.0, 0.25, 0.22), 1.4)
		"player_dead":
			# 2026-11-24 I_int：新图里地面那条陨落会被 player.gd 先撤回成重伤倒地（dead 又变回 false），那时不打「败」
			if not bool(info.get("air", true)) and player.dead:
				CombatWord.pop("败", head, Color(1.0, 0.25, 0.22), 1.4)
			_on_player_dead()


## 主角陨落（气血归零的那一下，见 air_melee.gd 的 _die / player_melee.gd 的 _on_hurt）。
## 大厅里：停一拍、黑一下，送回大厅出生点满状态复活；搜打撤有它自己的结算（raid_manager._finish：结算界面 → 回大厅），
## 这里不插手；别的关卡直接回大厅。陨落期间主角不能操作、不再受击（Player.dead）。
func _on_player_dead() -> void:
	if _dying or _switching:
		return
	if _in_hub() and bool(hub.call("duel_busy")):
		return      # 2026-11-23 主城擂台对决里倒下：结算、复活、站位都归 arena_duel.gd
	if level != null and level.raid != null and level.raid.running:
		return
	var cbd: Node = level.get_node_or_null("CityBoss") if level != null else null
	if cbd != null and bool(cbd.call("player_died")):
		return      # 2026-12-09 涩谷 Boss 战里倒下：导演自己管（路口边满状态再起、Boss 退回裂隙）
	if level != null and level.has_method("player_died"):
		level.call("player_died")      # 2026-12-03 万仙斗法场：倒下由关卡自己处理（原地再起，乱斗不停）
		return
	_dying = true
	await get_tree().create_timer(1.3, true, false, true).timeout
	if level != null and WORLD_LEVELS.has(_level_id):
		# 2026-12-10 常驻世界（旧金山这类没有搜打撤管理器的；有管理器的走 raid_manager._die）：不出图，在出生点满状态再起
		await get_tree().create_timer(1.5, true, false, true).timeout
		if level != null and is_instance_valid(level):
			player.force_ground(true)
			player.revive()
			player.global_position = level.spawn_point()
			player.velocity = Vector3.ZERO
			player.face_now(level.spawn_yaw())
			cam.snap(level.spawn_yaw(), CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
			Vfx.reappear(player.center(), Realm.line_color(player.realm))
		_dying = false
		return
	if level != null:
		_dying = false
		_return_to_hall()
		return
	await level_ui.fade(1.0, 0.35)
	_respawn_in_hall()
	await level_ui.fade(0.0, 0.45)
	_dying = false


## 在大厅出生点复活：人回到地面、气血灵力回满，大厅里的空战对手收手、回满、各回各位
func _respawn_in_hall() -> void:
	player.force_ground()
	player.revive()
	player.global_position = Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	player.face_now(0.0)
	cam.snap(0.0, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	Vfx.reappear(player.center(), Realm.line_color(player.realm))
	for n: Node in get_tree().get_nodes_in_group("air_foes"):
		if n.has_method("stand_down") and _hall_root.is_ancestor_of(n):
			n.call("stand_down")


# ---------- 输入 ----------

func _setup_input() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("jump", KEY_SPACE)
	# Shift：短按闪现，长按疾行 / 疾遁（见 Player._unhandled_input）
	_key("sprint", KEY_SHIFT)
	_key("fly", KEY_F)
	# 驭龙往下（开车时归刹车）：K / 右键，触屏是「降」键
	_key("descend", KEY_K)
	if not _touch:
		_mouse("descend", MOUSE_BUTTON_RIGHT)
	# 旧显示脚本仍会查询这些动作。登记无键位的动作，避免查不到时刷错或启用战斗。
	if room_sim():
		for action: String in ["toggle_auto", "summon", "ult", "reset", "realm_prev", "realm_next", "burst",
				"attack", "air_shot", "skill_next", "awaken", "fruit", "fajue",
				"weapon_1", "weapon_2", "weapon_3", "weapon_next"]:
			if not InputMap.has_action(action):
				InputMap.add_action(action)
			else:
				InputMap.action_erase_events(action)
		_key("bag", KEY_B)   # 只开关界面，和点背包按钮一样，不进战斗
		return
	_key("toggle_auto", KEY_G)
	_key("summon", KEY_Q)  # 飞剑阵技能：逐柄召出 → 自动索敌；再按收起
	_key("ult", KEY_R)  # 大罡剑阵（大乘专属，见 gate_array.gd）
	_key("reset", KEY_BACKSPACE)  # 回出生点（R 让给大罡剑阵）
	# 改境界只在自检 / 演示里有：触屏「境± 」键用这两个动作，键盘上不绑（2026-12-17 并进 F10 GM 面板「角色」页）
	for a: String in ["realm_prev", "realm_next"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	# 万剑齐发：E；左键在空中照旧是万剑齐发，在地面归近战（见 SwordManager）
	_key("burst", KEY_E)
	# 近战：攻击 J / 左键
	_key("attack", KEY_J)
	if not _touch:
		# 触屏上不绑鼠标键：系统会把第一根手指（多半是摇杆那根）同时当成鼠标左键按下，
		# 绑了的话推着摇杆 = 一直按着「攻击」
		_mouse("burst", MOUSE_BUTTON_LEFT)
		_mouse("attack", MOUSE_BUTTON_LEFT)
	# 空战：E 飞剑点射 / 长按连发；Z X C 三式剑诀（见 air_melee.gd）
	_key("air_shot", KEY_E)
	_key("skill_next", KEY_Z)   # 「诀」：三式剑诀按顺序轮放
	_key("awaken", KEY_V)      # 觉醒：槽满了弹出觉醒键，点一下（air_melee.press_awaken）
	_key("fruit", KEY_X)   # 2026-11-26 化龙果实（英雄档；F 是飞，X 紧挨 Z）。`--no-fruit` 关掉（fruit_layer.gd 自己读）
	_key("bag", KEY_B)   # 搜打撤：背包
	# 2026-12-01 法诀（法术 build，scripts/fajue/）：点一下放诀链里的下一道。键盘 L（挨着 J 攻 / K 御）；鼠标党用中键
	_key("fajue", KEY_L)
	if not _touch:
		_mouse("fajue", MOUSE_BUTTON_MIDDLE)
	# 2026-12-03 武器：1 拳 / 2 剑 / 3 法诀，Tab = 下一把（触屏是右下的「换」：点一下下一把、长按出小轮盘）
	_key("weapon_1", KEY_1)
	_key("weapon_2", KEY_2)
	_key("weapon_3", KEY_3)
	_key("weapon_next", KEY_TAB)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var mb := InputEventMouseButton.new()
	mb.button_index = button
	InputMap.action_add_event(action, mb)


func _key(action: String, code: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	InputMap.action_add_event(action, ev)


func _unhandled_input(e: InputEvent) -> void:
	# 恢复期间实体按键也不能落到非战斗快捷键。
	if _server_room and _room_auth.blocking():
		get_viewport().set_input_as_handled()
		return
	# 联机动作表刻意没有旧技能绑定，只把本轮支持的实体按键送到桥，不唤醒单机控制器。
	if _server_room and _room_combat.round_id > 0 and _room_combat_input(e):
		get_viewport().set_input_as_handled()
		return
	# 改境界的 GM 键（[ ] / 数字键 / 触屏境±）只在自检 / 演示里有效，正式游玩不能自己改境界（境界只靠杀怪涨修为）。
	# 2026-11-25 主干解耦：去掉了新图专门的拦截（新两关的规矩和大世界一样，Backspace 回出生点照旧）
	var gm: bool = preload("res://scripts/raid_profile.gd").test_mode()
	if e.is_action_pressed("realm_prev"):
		if gm:
			player.set_realm(player.realm_idx - 1)
	elif e.is_action_pressed("realm_next"):
		if gm:
			_gm_breakthrough(player.realm_idx + 1)
	elif e.is_action_pressed("reset"):
		# 2026-11-26 化龙果实：回出生点不算关卡复位 —— 化龙照常结束（留虚弱 + 冷却），已经在转的冷却也不清
		if player.fruit != null:
			player.fruit.call("end", "respawn")
		player.force_ground(true)
		player.global_position = level.spawn_point() if level != null else (hub.call("spawn_point") if _in_hub() else Vector3(0, 0.1, 0))



## GM 面板「角色」页点境界（只在测试模式出现）：往上跳走 GM 突破（大世界里存档跟着升）；往下 / 原地是直接切
func gm_set_realm(i: int) -> void:
	if not preload("res://scripts/raid_profile.gd").test_mode():
		return
	if i > player.realm_idx:
		_gm_breakthrough(i)
	else:
		player.set_realm(i)


## GM 升境界（触屏「境+」升一级；F10 GM 面板「角色」页直接跳到那个境界）。2026-12-10 不再渡劫：
## 大世界里走 raid.gm_realm（存档照写、和自然突破一样放升阶特效 / 结婴演出），别处直接换。往下降是直接切换
func _gm_breakthrough(to: int) -> void:
	if to > Realm.count() - 1 or to <= player.realm_idx or player.ult.active:
		return
	if level != null and level.raid != null:
		level.raid.gm_realm(to)
		return
	player.set_realm(to)


# ---------- 大厅 ⇄ 关卡 ----------
# 2026-12-10：老的择境卡片页 / 入境页（组队人数 / 开始匹配）和主城拱门那条入口连代码删了；进图只走 enter_from_sky / enter_from_gate / brawl_swap_in
# （木人桩 / 刀客 / 空战对手这几个放靶子的函数只有 legacy 自检用，PF-88 起在 scripts/dev/main_dev.gd）

## 主城 / 各张图都一样（2026-11-25 主干解耦，CONTRACT 第 2 节）：先按存档境界 set_realm，再叠存档里选的英雄
## （英雄只换招式 / 外观 / 打法，数值跟境界走）。mode 参数只为兼容老调用方（mijing_boot / hero_selftest），三种 mode 行为一样
## 自检档（Profile.test_mode）里 boot_realm 恒为 0：这时保留主角当前境界（自检 / GM 键先设好的，比如进新图前设到元婴），
## 不然每次进图都被打回炼气
func _apply_combat_mode(_mode := "") -> void:
	var prof: GDScript = preload("res://scripts/raid_profile.gd")
	var r: int = player.realm_idx if bool(prof.call("test_mode")) else int(prof.call("boot_realm"))
	player.set_realm(r, false)
	if player.has_method("set_hero") and prof.has_method("hero"):
		player.call("set_hero", String(prof.call("hero")))
	# 2026-12-03 武器：拿存档里那把（没开放就拿拳）；局内换了就记回存档，下次接着拿这把
	if player.has_method("init_weapon") and prof.has_method("weapon"):
		player.call("init_weapon", String(prof.call("weapon")))
		if not player.weapon_changed.is_connected(_on_weapon_changed):
			player.weapon_changed.connect(_on_weapon_changed)


func _on_weapon_changed(id: String) -> void:
	if _field_playing():
		_field_weapon_t = maxf(_field_weapon_t, 0.4)      # 连着切时等手停了再报最后那把
		return
	preload("res://scripts/raid_profile.gd").set_weapon(id)


## 野外图里换兵器是本机先换，账号这边只要最后结果。上一笔还没回就等着，直到两边一致（武器经验按账号那把记）
func _field_weapon_step(dt: float) -> void:
	_field_weapon_t -= dt
	if _field_weapon_t > 0.0 or not _field_playing() or player.dead or player.weapon == "" or player.weapon == RoomProfile.weapon():
		return
	var a: Object = RoomProfile.remote_actions()
	if a != null and bool(a.call("is_ready")) and not bool(a.call("busy")):
		_field_weapon_t = 2.0
		RoomProfile.set_weapon(player.weapon)


## 关卡里的背包面板开着没有（触屏层让出触摸用）：两种管理器都要有 hud.bag_open()，没有就当没开
func _level_bag_open() -> bool:
	if level == null:
		return false
	if WorldPage.showing or Quests.page_open or Season.page_open:      # 2026-12-28 全屏世界地图开着：触屏层一样让出触摸
		return true
	if room_sim():
		var view: Variant = level.get("_raid_view")
		return is_instance_valid(view) and view.call("bag_open")
	var rd: Variant = level.get("raid")
	if rd == null or not is_instance_valid(rd):
		return false
	var h: Variant = rd.get("hud")
	return h != null and is_instance_valid(h) and (h as Object).has_method("bag_open") and bool(h.call("bag_open"))


## 房主退出了：房间解散，回大厅
## 2026-11-20 七点之二：还在禁地里的人不再白打——当作被送出禁地，背包和心得照撤离成功结算（raid_manager.room_collapsed）
## by_host = false（没收到房主的关房通知就断了，多半是自己掉线）：不算撤离，按中途退出处理（raid_manager.room_lost）
func _on_room_closed(by_host := false) -> void:
	# 正式房断线必须等服务端恢复或终局，不走旧房主散场结算。
	if _server_room or net == null:
		return
	if level != null:
		var rd: Variant = level.get("raid")
		if rd != null and is_instance_valid(rd) and bool(rd.get("running")):
			rd.call("room_collapsed" if by_host else "room_lost")
			return
		_return_to_hall()


## 大厅整体停用 / 恢复：隐藏、停处理、关碰撞、敌人移出索敌分组、摘掉大厅的环境
func _set_hall_active(on: bool) -> void:
	_hall_root.visible = on
	_hall_root.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if on:
		for e: Array in _hall_groups:
			var n: Node = e[0]
			if is_instance_valid(n):
				n.add_to_group(String(e[1]))
		_hall_groups.clear()
	else:
		for g: String in ["enemies", "swordsmen", "air_foes"]:
			for n in get_tree().get_nodes_in_group(g):
				if _hall_root.is_ancestor_of(n):
					n.remove_from_group(g)
					_hall_groups.append([n, g])
	_set_collision(_hall_root, on)
	if hall != null:
		hall.set_env_active(on)
	if not on:
		_pf10c_release_hall()      # PF-10c（M-02）：按需建的试剑台离开就放掉


func _set_collision(n: Node, on: bool) -> void:
	var co := n as CollisionObject3D
	if co != null:
		if on and co.has_meta("hall_layers"):
			var lm: Array = co.get_meta("hall_layers")
			co.collision_layer = int(lm[0])
			co.collision_mask = int(lm[1])
			co.remove_meta("hall_layers")
		elif not on and not co.has_meta("hall_layers"):
			co.set_meta("hall_layers", [co.collision_layer, co.collision_mask])
			co.collision_layer = 0
			co.collision_mask = 0
	for c in n.get_children():
		_set_collision(c, on)


# ---------- PF-55d：进图入口分帧 ----------
# 进涩谷那一帧原本 560–670 ms（PF-55c 实测）：第一次 load 关卡脚本把整条 preload 链现编一遍（290–377 ms），
# 同帧再第一次 load Boss 导演（约 200 ms），再加关主城、挂关卡。Web 是单线程，load_threaded_request 会退化成同步，
# 所以这里不靠线程：黑幕盖满后按帧预算逐个 load 链上的脚本（叶子在前：读父脚本时依赖已在缓存，只编它自己），
# 一帧用满预算就让一帧。切战斗档、预读、关主城、挂关卡、挂 Boss 导演各落在不同帧。
# 只对登记在 ENTRY_PRELOAD 里的关卡生效（目前只有涩谷），其他关卡的进图帧序不变。

## 关卡 id → 进图前在黑幕里分帧预读的资源（叶子在前）。漏登记只会让父脚本把它连带编进同一帧，不影响结果；
## 已在缓存的（主城已经读过的，比如 combat.gd、warmup.gd、destruct.gd）直接跳过、不占帧。
const ENTRY_PRELOAD := {
	"city": [
		"res://scripts/city/city_data.gd",
		"res://content/map_shibuya/shaders/city_bldg.gdshader",  # 地图包挂载后才在黑场读，保留原有分帧次序。
		"res://shaders/city/city_board.gdshader",
		"res://shaders/city/city_ground.gdshader",
		"res://shaders/city/city_sky.gdshader",
		"res://scripts/city/city_cel.gd",
		"res://scripts/city/city_debris.gd",
		"res://scripts/city/city_props.gd",
		# 2026-12-12 合并 origin/develop：涩谷关卡新 preload 的通用破坏套件（city_dk → destruct_kit）和稳帧套件，叶子在前补登记（耗时未实测，按默认估值）；city_world_base 预加载 dk_world，所以 dk_world 及其叶子排在 base 前
		"res://scripts/destruct_kit/dk_grid.gd",
		"res://scripts/destruct_kit/dk_mesher.gd",
		"res://scripts/destruct_kit/dk_render.gd",
		"res://shaders/destruct_kit/dk_debris.gdshader",
		"res://shaders/destruct_kit/dk_dust.gdshader",
		"res://scripts/destruct_kit/dk_debris.gd",
		"res://scripts/destruct_kit/dk_world.gd",
		# PF-55e：city_world.gd 拆成继承链（单文件首编 178–219 ms），父脚本在前逐层读；2026-12-12 删老体素破坏后剩 3 层（base → scene → world）
		"res://scripts/city/city_world_base.gd",
		"res://scripts/city/city_world_scene.gd",
		"res://scripts/city/city_world.gd",
		"res://scripts/cel/cel_tune.gd",
		"res://scripts/cel/cel_mode.gd",
		"res://scripts/destruct_kit/dk_level.gd",
		"res://scripts/destruct_kit/dk_src_city.gd",
		"res://content/map_shibuya/shaders/city_dk.gdshader",  # 地图包挂载后才在黑场读，保留原有分帧次序。
		"res://content/map_shibuya/shaders/city_bldg_dk.gdshader",  # 地图包挂载后才在黑场读，保留原有分帧次序。
		"res://scripts/city/city_dk.gd",
		"res://scripts/perf_kit/pk_level.gd",
		"res://scripts/city/city_level_env.gd",     # PF-55e：city_level.gd 拆出的下层（环境 / 界面 / 黑场归因）
		# CE-01 涩谷外圈分区（2026-12-16 默认开）：city_level.gd preload 的补丁 / 建模脚本，叶子在前
		"res://shaders/city_ext/ce_surf.gdshader",
		"res://shaders/city_ext/ce_far.gdshader",
		"res://scripts/city_ext/ce_zones.gd",
		"res://scripts/city_ext/ce_mesh.gd",
		"res://scripts/city_ext/ce_geom.gd",
		"res://scripts/city_ext/ce_kit.gd",
		"res://scripts/city_ext/ce_patch.gd",
		"res://scripts/city_ext/ce_house.gd",
		"res://scripts/city_ext/ce_shrine.gd",
		"res://scripts/city_ext/ce_take.gd",
		"res://scripts/city_ext/ce_front.gd",
		"res://scripts/city_ext/ce_dogen.gd",
		"res://scripts/city_ext/ce_pocket.gd",
		"res://scripts/city_ext/ce_far.gd",
		"res://scripts/city/city_mood.gd",
		"res://scripts/city_ext/ce_mood.gd",
		"res://scripts/city_ext/ce_build.gd",
		# MC-01 樱丘街区（2026-12-17 默认开）：city_level.gd preload 的数据 / 补丁 / 组装脚本，叶子在前
		"res://shaders/city_machi/mc_surf.gdshader",
		"res://shaders/city_machi/mc_leaf.gdshader",
		"res://scripts/city_machi/mc_data.gd",
		"res://scripts/city_machi/mc_kit.gd",
		"res://scripts/city_machi/mc_patch.gd",
		"res://scripts/city_machi/mc_build.gd",
		# CU-01 全城升级（默认开，`--city-up=off` 关）：楼体贴图 / 雨夜 / 新场地
		"res://shaders/city_up/cu_rain.gdshader",
		"res://shaders/city_up/cu_splash.gdshader",
		"res://scripts/city_up/cu_rain.gd",
		"res://scripts/city_up/cu_sites.gd",
		"res://scripts/city_up/cu_skin.gd",
		# PF-182：下面三个原来跟着 city_level.gd 一起编，改成用到才读以后要单独登记，否则会在建场那一帧现编
		"res://scripts/city_hero/hr_build.gd",
		"res://scripts/city_coast/co_build.gd",
		"res://scripts/city_life/cl_life.gd",
		CITY_LEVEL,
		# 通用 Boss 脚本仍在涩谷黑场分批读，避免换成新路径后回到首招才加载。
		"res://scripts/boss_kit/bk_fx.gd",
		"res://scripts/boss_kit/bk_part.gd",
		"res://scripts/comic_sfx.gd",
		# PF-55e：cb_boss / cb_director 改成继承 boss_kit 后，父脚本和着色器没登记会连带编进同一帧，补上叶子
		"res://scripts/boss_kit/bk_wreck.gd",
		"res://scripts/boss_kit/bk_boss.gd",
		"res://content/map_shibuya/shaders/cb_veins.gdshader",  # 地图包挂载后才在黑场读，保留原有分帧次序。
		"res://scripts/city_boss/cb_boss.gd",
		"res://scripts/boss_kit/bk_hud.gd",
		"res://scripts/boss_kit/bk_director.gd",
		"res://scripts/city_boss/cb_event.gd",      # 2026-12-12 合并：cb_director 新 preload 的 Boss 联机事件
		"res://scripts/city_boss/cb_director.gd",
	],
}
## PF-182：联机城默认不挂扩城视图，也没有本机 Boss 导演，这些脚本不预读；开了哪块视图就照旧读哪块。按路径开头认。
const ROOM_VIEW_ONLY := {
	"ce": ["res://scripts/city_ext/ce_house", "res://scripts/city_ext/ce_shrine", "res://scripts/city_ext/ce_take", "res://scripts/city_ext/ce_front", "res://scripts/city_ext/ce_dogen",
		"res://scripts/city_ext/ce_pocket", "res://scripts/city_ext/ce_far", "res://scripts/city_ext/ce_mood", "res://scripts/city_ext/ce_build",
		"res://shaders/city_ext/"],
	"mc": ["res://scripts/city_machi/mc_kit", "res://scripts/city_machi/mc_build", "res://shaders/city_machi/"],
	"cu": ["res://shaders/city_up/", "res://scripts/city_up/cu_rain"],
	"hr": ["res://scripts/city_hero/hr_build"],
	"co": ["res://scripts/city_coast/co_build"],
	"cl": ["res://scripts/city_life/cl_life"],
}
const ROOM_NEVER := ["res://scripts/boss_kit/bk_hud", "res://scripts/boss_kit/bk_director", "res://scripts/city_boss/cb_director"]


# 外圈五个片区的建模脚本：手机进房直接读烘好的网格，用不着编译它们。成品对不上时 ce_kit.gd 会自己再读
const ROOM_BAKED := ["res://scripts/city_ext/ce_house", "res://scripts/city_ext/ce_shrine", "res://scripts/city_ext/ce_take",
	"res://scripts/city_ext/ce_front", "res://scripts/city_ext/ce_dogen", "res://scripts/city_ext/ce_pocket"]


static func room_entry_preload(mobile := false) -> Array:
	var args := OS.get_cmdline_user_args()
	if PerfFlags.baseline("PF-182", args):
		return ENTRY_PRELOAD["city"]
	var views := RoomPacks.room_city_views(args)
	var skip: Array = ROOM_NEVER.duplicate()
	for key: String in ROOM_VIEW_ONLY:
		if key not in views:
			skip.append_array(ROOM_VIEW_ONLY[key])
	if views.is_empty():
		skip.append("res://scripts/city/city_mood")
	if mobile and bool((load("res://scripts/city/city_baked.gd") as GDScript).call("on")):
		skip.append_array(ROOM_BAKED)
	return (ENTRY_PRELOAD["city"] as Array).filter(func(p: String) -> bool:
		return not skip.any(func(head: String) -> bool: return p.begins_with(head)))


## 每帧预读的时间预算：本帧已用满就先让一帧再读下一项。单个大脚本（city_world.gd 三千多行）自己一帧编不完，只能独占一帧
const ENTRY_PRELOAD_BUDGET_MS := 30.0
## PF-55e：单帧上限。本帧已经读过东西、再加下一项的预计耗时会超过它，就先让一帧，
## 避免「不到 30 ms 的小项 + 一个 80 ms 的大项」拼成一帧超 100 ms。预计耗时按下表（PF-55e 实测各项最长值，文件名 → ms），
## 表里没有的按 ENTRY_PRELOAD_EST_DEFAULT_MS 算。只决定哪里让帧，不影响读什么、读的顺序。
const ENTRY_PRELOAD_FRAME_CAP_MS := 70.0
const ENTRY_PRELOAD_EST_DEFAULT_MS := 15.0
const ENTRY_PRELOAD_EST_MS := {
	# PF-112：新依赖首读已超过旧估值，按两条链各三次独立进程的最大毫秒数向上取整。
	# 保留旧值和默认值作为下限，缓存命中不计为零。此表只决定何时让帧，不代表网页加载时长。
	"city_data.gd": 40.0, "city_bldg.gdshader": 15.0, "city_board.gdshader": 1.0, "city_ground.gdshader": 1.0,
	"city_sky.gdshader": 1.0, "city_cel.gd": 7.0, "city_debris.gd": 23.0, "city_props.gd": 97.0,
	"dk_grid.gd": 54.0, "dk_mesher.gd": 29.0, "dk_render.gd": 36.0, "dk_debris.gd": 27.0, "dk_world.gd": 84.0,
	"city_world_base.gd": 67.0, "city_world_scene.gd": 98.0, "city_world.gd": 110.0, "cel_tune.gd": 10.0,
	"cel_mode.gd": 52.0, "dk_level.gd": 31.0, "dk_src_city.gd": 17.0, "city_dk.gd": 62.0, "pk_level.gd": 73.0,
	"city_level_env.gd": 55.0, "city_level.gd": 180.0, "bk_fx.gd": 86.0, "bk_part.gd": 9.0,
	"comic_sfx.gd": 47.0, "bk_wreck.gd": 15.0, "bk_boss.gd": 145.0, "cb_veins.gdshader": 2.0,
	"cb_boss.gd": 263.0, "bk_hud.gd": 61.0, "bk_director.gd": 638.0, "cb_event.gd": 69.0,
	"cb_director.gd": 198.0,
	# 只有旧搜打撤链读取这些项。联机建图不应额外预读这组脚本。
	"ally_brain.gd": 95.0, "ally_puppet.gd": 69.0, "ally_team.gd": 43.0, "ex_worm.gd": 51.0,
	"ex_boss.gd": 191.0, "fj_store.gd": 58.0, "fj_loot.gd": 29.0, "fj_card.gd": 19.0, "fj_world.gd": 49.0,
	"xp_pop.gd": 50.0, "insight_fx.gd": 54.0, "loot_orb.gd": 64.0, "raid_camps.gd": 53.0,
	"raid_result_fx.gd": 114.0, "hud_kit_raid_nodes.gd": 35.0, "notify_feed.gd": 28.0, "raid_hud.gd": 190.0,
	"raid_pickup.gd": 84.0, "raid_search.gd": 77.0, "realm_broadcast.gd": 30.0, "shen_shi.gd": 99.0,
	"raid_manager.gd": 895.0, "rk_rules.gd": 19.0, "rk_loot.gd": 37.0, "rk_geo.gd": 73.0, "rk_glue.gd": 37.0,
	"city_geo.gd": 71.0, "city_raid.gd": 25.0,
}
## 本次进图各步的时间点 [步骤名, usec]，探针 _tasks/perf/pf55c_black_frames.gd 用它按帧拆「入口同步段」。
## 每次进图清空重记，二三十项，稳态零开销。步骤名以 @ 开头的是事件标记（只标在哪一帧，不算耗时段）。
var enter_marks: Array = []


func _enter_mark(step: String) -> void:
	enter_marks.append([step, Time.get_ticks_usec()])


## PF-55d：黑幕盖满后分帧预读 paths 里的脚本 / 着色器。返回读到的资源：调用方要拿着它直到关卡建好 ——
## 脚本资源没人引用就会被放掉，到时候 load 又得重编一遍。
func _preload_entry(paths: Array, p0 := -1.0, p1 := -1.0) -> Array:
	var keep: Array = []
	var tree := get_tree()
	var t_all := Time.get_ticks_usec()
	var frames := 1
	var count := 0
	var worst_ms := 0.0
	var worst_name := "-"
	await tree.process_frame      # 先让一帧：和淡出完成 / 切战斗档那一帧分开
	var t_frame := Time.get_ticks_usec()
	var idx := 0
	for p: String in paths:
		idx += 1
		if p0 >= 0.0:
			level_ui.set_progress(lerpf(p0, p1, float(idx) / float(paths.size())), lerpf(p0, p1, float(idx + 1) / float(paths.size())))      # 载入页的进度（2026-12-17）
		if ResourceLoader.has_cached(p) or not ResourceLoader.exists(p):
			continue
		var used_ms := float(Time.get_ticks_usec() - t_frame) / 1000.0
		var est_ms := float(ENTRY_PRELOAD_EST_MS.get(p.get_file(), ENTRY_PRELOAD_EST_DEFAULT_MS))
		if used_ms >= ENTRY_PRELOAD_BUDGET_MS or (used_ms > 0.5 and used_ms + est_ms > ENTRY_PRELOAD_FRAME_CAP_MS):
			await tree.process_frame
			frames += 1
			t_frame = Time.get_ticks_usec()
		var t := Time.get_ticks_usec()
		var res: Resource = load(p)
		if res != null:
			keep.append(res)
		count += 1
		var ms := float(Time.get_ticks_usec() - t) / 1000.0
		if ms > worst_ms:
			worst_ms = ms
			worst_name = p.get_file()
		_enter_mark("预读 " + p.get_file())
	# 桌面非预热档（_warm = false）开机没合成音效库，进图后 audio_director 第一次放「horn」时才现合成（两百多毫秒，
	# 见下面 [hx] 那行和 Sfx.play("ascend", -80) 的注释），PF-55c 进涩谷第二帧那 255–282 ms「其他脚本」就是它，
	# 和涩谷读元数据叠在同一帧。挪到这里单独占一帧；网页（audio_director 开机预注册）和手机档（开机预热）早已合成，不会走到。
	if Sfx._bank.is_empty():
		await tree.process_frame
		frames += 1
		var ts := Time.get_ticks_usec()
		Sfx.ensure()
		var sfx_ms := float(Time.get_ticks_usec() - ts) / 1000.0
		if sfx_ms > worst_ms:
			worst_ms = sfx_ms
			worst_name = "音效库合成"
		_enter_mark("音效库合成")
	print("[enter] 黑幕内分帧预读 %d 项 / %d 帧，用时 %d ms，单项最长 %s %.1f ms" % [
		count, frames, (Time.get_ticks_usec() - t_all) / 1000, worst_name, worst_ms])
	return keep


# PF-62b：关卡 id → 它的内容包。
const PF62B_LEVEL_PACKS: Dictionary[String, String] = {
	"city": "map_shibuya",
	"tokyo_tower": "map_tokyo_tower",
	"nyc": "map_nyc",
	"sfgate": "map_sfgate",
	"brawl": "level_brawl",
}


const LevelPack := preload("res://scripts/content/level_pack.gd")


## 学院大厅的门按内容包状态提示（ac_hall.gate_lock）。
func level_pack_lock(lid: String) -> String:
	return LevelPack.lock_text(get_tree().root.get_node_or_null("Content"), PF62B_LEVEL_PACKS.get(lid, ""), str(LEVEL_TITLES.get(lid, lid)))


# PF-64c：普通入口和场景门各自持包，提示层只看进度。只允许本轮按钮重试，避免退场后的回调切走新图。
const MapLoading := preload("res://scripts/content/loading_view.gd")
var _map_loading: MapLoading


func _hide_map_loading() -> void:
	if is_instance_valid(_map_loading):
		_map_loading.finish()
	_map_loading = null


func _show_map_loading(id: String, online: bool, recovering := false) -> MapLoading:
	_hide_map_loading()
	var ui := MapLoading.new()
	_map_loading = ui
	ui.name = "MapLoading"
	add_child(ui)
	ui.start(id, str(LEVEL_TITLES[id]), PF62B_LEVEL_PACKS[id], get_node_or_null("/root/Content"))
	ui.back_requested.connect(_map_choice.bind(ui, false))
	ui.retry_requested.connect(_map_choice.bind(ui, true))
	# 单机的准备步骤从入口直接通知，不需要每帧查询。
	ui.set_process(online)
	if online:
		ui.refresh.connect(_refresh_room_loading.bind(ui, _room_gate, recovering))
		if not recovering:
			ui.cancel_requested.connect(_cancel_room_build)
			ui.allow_cancel(true)
	return ui


func _map_choice(ui: MapLoading, retry: bool) -> void:
	if ui != _map_loading or not ui.failed or _switching:
		return
	if _server_room and (_room_auth.blocking() or not is_instance_valid(_room_gate) or not _room_gate.can_input()):
		return
	# 失败的预备请求从未离开大厅；图间切换失败仍在旧图，返厅也只能再走场景门。
	var id := ui.target
	_hide_map_loading()
	if retry:
		if _server_room and not _level_id.is_empty():
			_request_room_scene(id)
		else:
			enter_from_gate(id)
	elif _server_room and not _level_id.is_empty():
		_request_room_scene("lobby")
	elif _server_room:
		_room_auth.room_ready(true)


func _refresh_room_loading(ui: MapLoading, gate: RoomGate, recovering: bool) -> void:
	# 不在 PF-134 的预热协程上另挂等待者。沿用揭幕已有的清字时机，断线挡板优先于加载卡。
	if ui != _map_loading:
		return
	if gate != _room_gate or not is_instance_valid(gate) or _room_auth.blocking():
		ui.hide()
		_hide_map_loading()
		return
	if ui.failed:
		return
	if not _switching or level_ui._loading.text.is_empty():
		ui.prepare(4, "准备完成")
		_hide_map_loading()
		return
	# 只读阶段供展示，提交边界仍由 cancel() 再检查，避免点击和提交在同帧相撞。
	var phase := str(gate.get("_phase"))
	ui.allow_cancel(not recovering and phase == "preparing" and _room_state == "ready")
	if not ui.ready_pack:
		# 热包若已被另一处持有，场景门的 ensure 会同步命中，不会再发一次 READY。
		var content := get_node_or_null("/root/Content")
		if content == null or not bool(content.call("is_ready", ui.pack)):
			return
		ui.prepare(1, "读取地图")
	if phase == "submitted":
		ui.prepare(2, "等待房间确认")
	elif phase.is_empty() and gate.map_id == ui.target and is_instance_valid(level):
		if not level.has_method("view_ready") or level.call("view_ready"):
			ui.prepare(3, "预热场景" if _room_warming else "等待进场")
		else:
			ui.prepare(2, "搭建场景")
	elif phase == "preparing":
		ui.prepare(1, "校验与建场")


# 等待任务绑定这次取得的票。多人共用同一下载时，本轮取消只归还一个引用，不阻塞其他等待者。
func _watch_map_ticket(content: Node, pack: String, ui: MapLoading) -> void:
	var ok := bool(await content.call("wait_ready", pack))
	if is_instance_valid(ui) and ui == _map_loading and not ui.cancelled:
		ui.local_result.emit(ok)


# 本机只有在关卡明确报错时才走原有回厅流程。耗时为零也可能是本地命中，不能用它推断失败。
func _map_view_failed(id: String, view: Node) -> bool:
	if id == "city":
		return view.get("_load_ready") == false
	return view.has_method("view_failed") and bool(view.call("view_failed"))


func _map_downloaded(percent: int, ui: MapLoading) -> void:
	if ui == _map_loading:
		level_ui.set_loading("%s · 下载中 %d%%" % [LEVEL_TITLES[ui.target], percent])


func _pf62b_wait_pack(id: String, title: String, set_loading: Callable, resume_text: String) -> Callable:
	var pack: String = PF62B_LEVEL_PACKS.get(id, "")
	# 保留 PF-62b 对照只跳过旧入口。没有主包副本的三张图不能被基线开关绕过。
	# 迁包后不能由总开关跳过持包，仅保留显式的 PF-62b 旧对照。
	if pack.is_empty() or (PerfFlags.baseline("PF-62b") and not LevelPack.MAP_DATA.has(pack)):
		return Callable()
	if not WORLD_LEVELS.has(id):
		return await LevelPack.acquire(get_tree(), pack, title, set_loading, resume_text)
	var ui := _show_map_loading(id, false)
	# 单机要等所选表现片一起就绪；进度、取消、失败重试和退场都跟随同一张组合票。
	pack = LevelPack.local_ticket(pack)
	if ui.pack != pack:
		ui.pack = pack
		ui.ready_pack = false
	var content := get_node_or_null("/root/Content")
	ui.download_percent.connect(_map_downloaded.bind(ui))
	set_loading.call(title + " · 检查地图")
	var ready := content != null and bool(content.call("ensure", pack))
	if not ready and content != null and int(content.call("stage", pack)) != LevelPack.ContentNode.Stage.FAILED:
		ui.cancel_requested.connect(ui.cancel_local)
		ui.allow_cancel(true)
		_watch_map_ticket(content, pack, ui)
		ready = await ui.local_result
		ui.allow_cancel(false)
		if ui.cancelled:
			# 取消时下载器可能还有共用者，不能直接取消底层请求或清掉别人的缓存。
			content.call("release", pack)
			_hide_map_loading()
			return Callable()
	if not ready:
		# 失败票由 Content 回滚；原传送门和 PF-62b 仍读这一行，详细原因不带入联机界面。
		var reason := str(content.call("get_failure", pack)) if content != null else "内容包未就绪"
		set_loading.call("%s · 下载失败：%s" % [title, reason])
		await get_tree().process_frame
		ui.failure("content:" + reason)
		return Callable()
	ui.prepare(1, "读取地图")
	set_loading.call(resume_text)
	return Callable(content, "release").bind(pack)


## 2026-12-17 VH-01 载具（scripts/vehicle/，设计 _tasks/vehicle/DESIGN.md）：F10 GM 面板「载具」页 / 触屏「车」召车，大图里才能开。
## 开机不读，第一次进大图时在黑幕里按 VEH_PRELOAD 分帧读进来，建一次以后一直留着
const VEH_PRELOAD := ["res://scripts/vehicle/vh_tune.gd", "res://scripts/vehicle/vh_sim.gd", "res://scripts/vehicle/vh_car.gd", "res://scripts/vehicle/vh_fx.gd",
	"res://scripts/vehicle/vh_cam.gd", "res://scripts/vehicle/vh_audio.gd", "res://scripts/vehicle/vh_hud.gd", "res://scripts/vehicle/vh_hits.gd", "res://scripts/vehicle/vh_surface.gd", "res://scripts/vehicle/vh_pad.gd",
	"res://scripts/vehicle/va_tune.gd", "res://scripts/vehicle/va_sim.gd", "res://scripts/vehicle/va_craft.gd", "res://scripts/vehicle/va_cam.gd", "res://scripts/vehicle/va_fx.gd",
	"res://scripts/vehicle/va_audio.gd", "res://scripts/vehicle/va_hud.gd", "res://scripts/vehicle/va_ctl.gd", "res://scripts/vehicle/vh_ctl.gd"]      # va_* = VA-01 飞行器
var _veh: Node = null


func ensure_vehicle() -> void:
	if _veh != null:
		return
	_veh = (load("res://scripts/vehicle/vh_ctl.gd") as GDScript).new()
	_veh.set("main", self)
	add_child(_veh)
	if touch != null:
		touch.drive = _veh


func _enter_level(_id: String) -> void:
	if _switching or level != null:
		return
	if _server_room:
		_request_room_scene("city" if _id.is_empty() else _id)
		return
	await _load_level(_id)


## 真正建关卡。单机直接进；联机由场景门等房间认可这张图以后再调（_field_enter），两边是同一条路。
func _load_level(_id: String) -> void:
	if _id == "":
		_id = "city"      # 没给图（老大厅的宇宙之门、老的自检调用）：进涩谷
	if not (WORLD_LEVELS.has(_id) or _id == "brawl"):
		push_warning("[level] 没有这张图：%s（2026-12-10 起只有 涩谷 city / 旧金山 sfgate / 斗法场 brawl；试剑台走 _goto_test_hall）" % _id)
		return
	_switching = true
	# 必需包失败时大厅和原连接必须保持可用，因此在改地图标记、退房和切战斗档前完成准备。
	var release_pack := Callable()
	var tour_data: RefCounted
	var data_pack: String = PF62B_LEVEL_PACKS.get(_id, "")
	# 涩谷数据现已外置，和其他三图一样先取必需包，再切连接和战斗档，避免取消后大厅已失去原连接。
	var is_map := WORLD_LEVELS.has(_id)
	if is_map:
		var map_title := str(LEVEL_TITLES[_id])
		release_pack = await _pf62b_wait_pack(_id, map_title, level_ui.set_loading, map_title + " · 准备中")
		# 迁包后不能由总开关跳过持包，仅保留显式的 PF-62b 旧对照。
		var bypass := _id == "city" and PerfFlags.baseline("PF-62b")
		if release_pack.is_valid() and LevelPack.MAP_DATA.has(data_pack):
			tour_data = LevelPack.prepare(get_node("/root/Content"), data_pack)
			if tour_data == null:
				release_pack.call()
				release_pack = Callable()
				_map_loading.failure("build")
		if not release_pack.is_valid() and not bypass:
			level_ui.set_loading("")
			level_ui.mode = "solo"
			_switching = false
			if _server_room:
				_field_failed("content")
			return
	_level_id = _id
	var is_brawl := _id == "brawl"       # 2026-12-03 万仙斗法场（scripts/brawl/）：单人、不匹配、不建搜打撤管理器
	var is_city := _id == "city"         # 2026-12-09 涩谷（scripts/city/）：单人、不建搜打撤管理器，往高空飞回主城
	var is_sf := _id == "sfgate"         # 2026-12-10 旧金山 · 金门大桥（scripts/sfgate/）：只逛、不建搜打撤管理器，往高空飞回主城
	var is_tour: bool = TOUR_LEVELS.has(_id)      # 2026-12-11 东京铁塔 / 纽约
	var is_world: bool = WORLD_LEVELS.has(_id)      # 2026-12-10 常驻世界：进图 = 连上这张图的世界（_join_world），不开房 / 不匹配
	var title: String = String(LEVEL_TITLES.get(_id, "禁地"))
	# 联机按地图分房（发现包 / 握手带地图 id，net.gd）：还连着别的图的房间就先走（自己是房主就先通知房里的人）
	if not _server_room and net.active and String(net.get("map_id")) != _id:
		if net.is_host:
			await net.close_room()
		else:
			net.leave()
	# 统一在载入前更新房间地图标记，避免后续建房仍沿用上一张图的编号。
	net.set("map_id", _id)
	net.set("world_on", is_world)      # 2026-12-10 常驻世界：从这一刻起撑着的人走了就换人撑（载入中也算），回主城时清掉
	var t0 := Time.get_ticks_msec()
	enter_marks.clear()      # PF-55d：本次进图的分步时间点（探针用）
	# 2026-12-17 关卡载入页（load_screen.gd）：先挑好背景 / 讲解再盖（传送门转场已经盖满时这里一下就到）。进度按下面几段推
	level_ui.set_level(_id)
	level_ui.set_loading(title + " · 载入中")
	await level_ui.fade(1.0, 0.05 if level_ui.plain else 0.45)      # 传送门转场（ac_warp）已经盖满了：底下这层直接盖上
	level_ui.set_progress(0.04, 0.08)
	# 2026-11-24 F_ui（combat-4）：战斗档（英雄 / 旧版拳脚）要在连世界之前切好 —— net.host / net.join 当场把 _my_hero()（player.hero_id）
	# 和境界写进房间名单发给别人。黑场已经盖上了，这时候换不会被看见
	var combat_set := hub != null or is_brawl or is_city or is_sf or is_tour
	if combat_set:
		player.force_ground()
		_apply_combat_mode()
		_enter_mark("淡出完成到切战斗档")
	# 2026-12-10 常驻世界：连上局域网里这张图的世界（有人在就进去，没人就自己撑起来；mode = world）
	if is_world:
		level_ui.mode = "world"
		await _join_world()
	# 斗法场单人进（2026-12-10 老的开房 / 匹配 / 入房那几支删了）：还撑着只剩自己的房间就直接走，
	# 单人进（mode = solo）还连着就先告诉房里的人「房间散了」再走
	if not _server_room and not is_world and net.active and net.is_host and net.players.size() <= 1:
		net.leave()
	if not _server_room and level_ui.mode == "solo" and net.active:
		await net.close_room()
	level_ui.mode = "solo"
	# PF-10c（M-01）：进别的关卡先放掉后台建的斗法场（黑幕 / 云层已盖满）
	brawl_release()
	_pf10e_mark()      # PF-10e（M-05）：记下各关卡缓存已有的键，回主城时删掉这一趟新加的
	player.force_ground()
	swords.dismiss_all()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	# 四图的引用已在大厅取得。其他玩法仍走原来的黑场等待，避免重复持包或重解码。
	if not is_map:
		release_pack = await _pf62b_wait_pack(_id, title, level_ui.set_loading, title + " · 载入中")
	# PF-55d：登记了预读表的关卡（涩谷）在这里分帧预读关卡脚本链（黑幕已盖满 / 云层已最浓；主角已停住，黑幕后不会乱动），
	# 再把关主城和挂关卡分到两帧。entry_keep 拿着读到的脚本，直到关卡建好（没人引用的脚本会被放掉）。
	var entry_split: bool = ENTRY_PRELOAD.has(_id)
	var entry_keep: Array = []
	# PF-88：搜打撤那条脚本链（raid_manager 等）开机不读；挂搜打撤的图（涩谷 / 旧金山，PF88_RAID_LEVELS）第一次进时在黑幕里分帧读
	# （再进就都在缓存里，只多让一帧）。原来这段在木兰草原 / 沙海 / 天工，2026-12-12 合并后改挂这两张图；涩谷接在 ENTRY_PRELOAD 前面
	var pre: Array = []
	if not _pf88_base and PF88_RAID_LEVELS.has(_id):
		pre.append_array(PF88_RAID_PRELOAD)
	if entry_split:
		pre.append_array(ENTRY_PRELOAD[_id])
	if not _pf88_base and PF88_RAID_LEVELS.has(_id):
		pre.append_array(PF88_RAID_LEVELS[_id])
	if is_world and _veh == null:
		pre.append_array(VEH_PRELOAD)
	level_ui.set_progress(0.08, 0.1)
	if not pre.is_empty():
		entry_keep = await _preload_entry(pre, 0.1, 0.45)
	if is_world:
		ensure_vehicle()
	_set_hall_active(false)
	if hub != null:
		hub.call("set_active", false)
		hud.lobby = false
	_enter_mark("关主城")
	if entry_split:
		await get_tree().process_frame
	# 战斗档（存档境界 + 英雄）要赶在关卡 _ready（raid_manager 读境界）之前（2026-11-24 F_ui：挪到建房之前了，见上）
	if is_brawl:
		level = (load("res://scripts/brawl/brawl_level.gd") as GDScript).new()
		level.name = "Brawl"
	elif is_city:
		level = (load(CITY_LEVEL) as GDScript).new()
		level.name = "City"
		var wild_pack: Node = (load("res://scripts/city_raid/wild_pack.gd") as GDScript).new()      # 城外那几种怪的模型，后台下
		wild_pack.name = "WildPack"
		level.add_child(wild_pack)
	elif is_sf:
		level = (load(SF_LEVEL) as GDScript).new()
		level.name = "SfGate"
	elif is_tour:
		level = (load(str(TOUR_LEVELS[_id])) as GDScript).new()
		level.name = "Tour_" + _id
	if tour_data != null:
		level.set("data", tour_data)
	_enter_mark("读关卡脚本并构造")
	level.set("player", player)
	level.set("cam", cam)
	level.set("font", font)
	level.set("mobile", _mobile)     # 触屏 / 网页版走手机画质档
	# 常规关卡共享主场景的联机节点，由关卡和房间状态决定是否启用。
	level.set("net", net)
	level.exit_requested.connect(_return_to_hall)
	# 普通关卡退树才释放，保证底图和道具在整个关卡生命周期内可用。
	if release_pack.is_valid():
		level.tree_exited.connect(release_pack, CONNECT_ONE_SHOT)
	add_child(level)
	_enter_mark("挂关卡(关卡_ready)")
	# 按实际关卡挂载、场景准备与预热完成推进，不按帧数猜下载时间。
	if is_map and _map_loading != null:
		_map_loading.prepare(2, "搭建场景")
	level_ui.set_progress(0.5, 0.53)
	if is_city:
		# PF-55d：Boss 导演的 _ready（建血条 / 题名界面）和关卡 _ready 分两帧。导演自己的黑场预热只要三四帧，
		# 晚一帧挂上仍在涩谷读图期间做完；关卡 _ready 只建天空，不依赖导演。
		if entry_split:
			await get_tree().process_frame
		# 2026-12-09 涩谷 Boss 战（scripts/city_boss/，设计 _tasks/city_boss/DESIGN.md）：导演挂在关卡下，跟关卡一起删
		var cbd: Node = (load("res://scripts/city_boss/cb_director.gd") as GDScript).new()
		_enter_mark("读Boss导演脚本并构造")
		cbd.name = "CityBoss"
		cbd.set("main", self)
		level.add_child(cbd)
		_enter_mark("挂Boss导演(导演_ready)")
	if is_sf:
		# 2026-12-10 LV-90 旧金山搜打撤（scripts/sf_raid/，共鸣者 ~ 领域者三圈）：关卡本体（scripts/sfgate/）不改，局内循环从这里挂上，跟关卡一起删
		var sfr: Node = (load("res://scripts/sf_raid/sf_raid.gd") as GDScript).new()
		sfr.name = "SfRaid"
		sfr.set("level", level)
		level.add_child(sfr)
		# 2026-12-15 SF-BOSS 断桥 Boss「渊瞳」（scripts/sf_boss/，设计 _tasks/sf_boss/DESIGN.md）：随机降临（se_event.gd，和涩谷 / 东京铁塔同一套）；导演挂在关卡下，跟关卡一起删
		var sfb: Node = (load("res://scripts/sf_boss/se_director.gd") as GDScript).new()
		sfb.name = "SfBoss"
		sfb.set("main", self)
		level.add_child(sfb)
		_enter_mark("挂旧金山搜打撤")
	if is_world and level.get("raid") == null:
		# 2026-12-10 常驻世界里没有搜打撤管理器的图（旧金山）：挂一个只管「在场」的节点，同图的人互相看得见（scripts/world/world_presence.gd）
		var wp: Node = (load("res://scripts/world/world_presence.gd") as GDScript).new()
		wp.name = "WorldPresence"
		wp.set("net", net)
		wp.set("player", player)
		level.add_child(wp)
	entry_keep.clear()      # 关卡和导演已建好，脚本链由它们的 preload 常量拿着
	player.global_position = level.spawn_point()
	player.velocity = Vector3.ZERO
	player.face_now(level.spawn_yaw())
	cam.snap(level.spawn_yaw(), CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	_enter_mark("出生点与镜头")
	level_ui.set_progress(0.56, 0.84)
	var waited: float = await level.prewarm()
	level_ui.set_progress(0.86, 0.88)
	_enter_mark("@关卡prewarm完成")
	if is_map and _map_loading != null:
		# 已挂载的失败关卡仍持有内容票，交给原回厅流程退树释放。同步交接切场锁，
		# 涩谷延后的 exit_requested 在旧关卡退树前不会再次进入回厅流程。
		if _map_view_failed(_id, level):
			level_ui.set_loading("")
			_switching = false
			if _server_room:
				_field_failed("build")
				return
			await _return_to_hall()
			_map_loading.failure("build")
			return
		_map_loading.prepare(3, "预热场景")
	Quality.apply(level, self)      # PF-97b：进图后补回已选画质（没选过档时什么都不做）
	var rd: Variant = level.get("raid")
	if _warm:
		level_ui.set_progress(0.88, 0.97)
		await Warm.run(self, player, cam, "ex",
				func(t: String) -> void: level_ui.set_loading(title + " · " + t), rd, [swords])
		_enter_mark("@Warm.run完成")
	# 正式关卡：收起键位说明和调试按钮
	hud.set_compact(rd != null or is_brawl or is_city or is_sf or is_tour)
	if touch != null:
		touch.compact = rd != null or is_brawl or is_city or is_sf or is_tour
	# 独立玩法保留关卡编号，方便按入口对照载入时间。
	print("[%s] 载入 %.2fs（黑场起 %dms），%s" % [_id, waited, Time.get_ticks_msec() - t0, String(level.stats_text()).replace("\n", " | ")])
	# 2026-12-17：揭之前进度走满、等新场景连着几帧不卡（第一次画到的着色器 / 贴图都在载入页底下编完），揭的那 0.7 秒就不会一顿一顿
	await level_ui.settle()
	_enter_mark("@载入页等帧稳完成")
	if not _server_room:
		player.process_mode = Node.PROCESS_MODE_INHERIT      # 联机由 _field_enter 核对房间状态后放开
	if is_map and _map_loading != null:
		_map_loading.prepare(4, "准备完成")
		_hide_map_loading()
	level_ui.set_loading("")
	if _server_room:
		return      # 揭幕、放人和补收私有包都在 _field_enter
	if cam.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await level_ui.fade(0.0, 0.7)
	_switching = false


# ---------- NET-01 联机野外图：本机建真关卡，房间只管席位 ----------

## 旧的服务端模拟视图（--server-sim）。界面、键位和战斗入口按它决定走房间那套还是单机那套
func room_sim() -> bool:
	return _server_room and not _room_field


## 房间已把席位放进这张图（基线确认过）：开始在本机建关卡。载入期间不上报位置，别人看不见也打不到
func _field_enter(id: String) -> void:
	if not _field_loading.is_empty() or is_instance_valid(level):
		return
	_field_loading = id
	_field_drop = false
	_hide_map_loading()
	net.call("open_level", id, _room_round)
	level_ui.mode = "world"
	await _load_level(id)
	_field_loading = ""
	if not is_instance_valid(level):
		return      # 没建成，_field_failed 已经安排回大厅
	if _field_drop or _room_state == "closed":
		_field_drop = false
		_field_drop_level()
		_close_room_view()
		_field_retry_now()
		return
	_field_flush()
	net.call("set_live", true)
	_switching = false
	_set_room_navigation(true)
	if cam.capture_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _room_fade(0.0, 0.7)


## 载入途中按过「重新连接」：等载入收了尾才真的重连，中途重连会把建到一半的关卡拆掉
func _field_retry_now() -> void:
	if _field_retry:
		_field_retry = false
		_start_room()


## 席位已经在图里、本机却没建成：退回大厅，保留原因给重试按钮
func _field_failed(reason: String) -> void:
	_field_loading = ""
	_field_drop_level()
	if _field_retry:
		_field_drop = false
		_close_room_view()
		_field_retry_now()
		return
	_level_id = _room_gate.map_id if is_instance_valid(_room_gate) else ""
	if not _request_room_scene("lobby"):
		_room_auth.update_status("地图加载失败，请重试", true)
	elif _map_loading != null:
		_map_loading.failure(reason)


## 拆掉本机关卡，和单机 _return_to_hall 的收尾一样；进退大厅的席位由场景门管
func _field_drop_level() -> void:
	_field_packets.clear()
	_field_leave = false
	if net != null:
		net.call("close_level")
	if not is_instance_valid(level):
		level = null
		return
	# 开着车、飞机时关卡没了，载具要到自己那一帧才发现，会把人放回城里的车位、还放开了行动：趁关卡还在先下来
	if is_instance_valid(_veh):
		_veh.call("leave", true)
	# 撤离演出也一样：它等关卡真拆掉才把人放开，会晚于断线收输入
	var rd: Variant = level.get("raid")
	if is_instance_valid(rd) and rd is Node:
		for c: Node in (rd as Node).get_children():
			if c.has_method("give_back_layers"):
				c.call("release")
	player.force_ground()
	if player.dead:
		player.revive()
	swords.dismiss_all()
	if level == brawl_cache:
		level.call("deactivate")
	else:
		level.queue_free()
	level = null
	hud.set_compact(false)
	if touch != null:
		touch.compact = false


## 私有包（背包、撤离、结局、奖励回执）交给搜打撤管理器；它还没建好就先排队，断线换轮时清掉
func _field_packet(kind: String, header: Dictionary) -> void:
	var rd: Variant = level.get("raid") if is_instance_valid(level) else null
	if not _field_loading.is_empty() or rd == null or not is_instance_valid(rd):
		# 载入慢的手机要排几十秒：普通心跳只留最新一条，带局号、背包、结果的一条都不能丢
		if kind == "game:raid-state" and not _field_packets.is_empty():
			var last: Array = _field_packets[-1]
			if last[0] == kind and _field_plain(last[1] as Dictionary):
				_field_packets[-1] = [kind, header, Time.get_ticks_msec()]
				return
		_field_packets.append([kind, header, Time.get_ticks_msec()])
		return
	if (rd as Object).has_method("room_packet"):
		(rd as Object).call("room_packet", kind, header)


func _field_plain(h: Dictionary) -> bool:
	for k: String in ["raid", "busy", "lairs", "guards", "result", "summary", "feed", "quest", "gates"]:
		if h.get(k) != null:
			return false
	return true


func _field_flush() -> void:
	var queued := _field_packets
	_field_packets = []
	for row: Array in queued:
		var h: Dictionary = row[1]
		var waited := float(Time.get_ticks_msec() - int(row[2])) * 0.001
		for k: String in ["busy", "lairs"]:      # 写的是「还剩几秒」：载入时排着的这段也算过去了
			for r: Variant in (h[k] if h.get(k) is Array else []):
				if r is Array and not (r as Array).is_empty():
					r[-1] = maxf(float(r[-1]) - waited, 0.0)
		_field_packet(str(row[0]), h)


## 本轮基线。大厅沿用旧流程（有名单、有位置授权）；野外图只核对席位，关卡还在就接着玩
func _field_baseline(header: Dictionary) -> void:
	_room_self = int(header.get("selfEntityId", -1))
	_room_round = int(header.get("recoveryId", 0))
	_room_motion.baseline(0, false, 0)
	_clear_room_people()
	_field_packets.clear()
	var id: String = _room_gate.map_id
	net.call("round_changed", _room_round)
	_room_gate.baseline_applied(_room_round)
	if _field_loading.is_empty() and not is_instance_valid(level):
		_field_enter.call_deferred(id)


## 野外图里断线：世界在本机，接着玩；三十秒内接回原席，补报没确认的奖励。接不回来才按断开处理
func _field_playing() -> bool:
	return _room_field and is_instance_valid(level) and level != brawl_cache and _field_loading.is_empty() and not _switching


## 2026-11-26 星球飞行：主城上空飞到某颗星球跟前（hub_planets.gd 调）。返回 false = 这会儿进不去（正在切换 / 境界不够）。
## 2026-12-17 空间跳跃（黑洞 → 隧道 → 闪白，space_jump.gd）删了（负责人：「之前的一个星际穿越动画还残留在游戏内」）：和传送门一样走盖场 + 关卡载入页。
## 自检（world / sf_raid / gear_raid / city_entry …）还从这里进图
func enter_from_sky(lid: String) -> bool:
	if hard_level_lock(lid) != "" and hub != null and not (_switching or level != null):
		hub.call("say", hard_level_lock(lid), 2.6)
	return enter_from_gate(lid)


## 2026-12-11 学院大厅的超能传送门（scripts/academy/ac_hall.gd 的 enter_gate）：走进光面就进图。
## 返回 false = 这会儿进不去（门那边把人退回来）
func enter_from_gate(lid: String) -> bool:
	if _switching or level != null or level_ui.is_open() or hard_level_lock(lid) != "":
		return false
	_gate_from = -1
	if _server_room and not (_room_field and lid == "test"):
		return _request_room_scene(lid)
	if lid == "test":
		_goto_test_hall()
		return true
	level_ui.mode = "world" if WORLD_LEVELS.has(lid) else "solo"
	_enter_level(lid)
	return true


## 回大厅落地朝哪：学院大厅记着是从哪座门走的（hub.return_yaw）
func _hub_yaw(i: int, dflt: float) -> float:
	return float(hub.call("return_yaw", i)) if hub != null else dflt


# ---------- 万仙斗法场：后台建好、一帧换场（2026-12-03 第三轮） ----------
# 用户：「进入斗法场的时候好卡，避免卡顿，可以不要用传送加载那套机制」。入口是主城南口正前方的宇宙之门（scripts/brawl/brawl_entry.gd），
# 出口是斗法场天上的透视天窗（brawl_exit.gd）。斗法场在主角逛主城时由这里后台建好（brawl_level 的 dormant 状态：藏着、停着、不进物理 / 组），
# 进门 = brawl_swap_in（一帧亮出来），飞进天窗 = brawl_swap_out（一帧藏回去、主角按门对门的变换搬回主城）。建好的那一份一直留着，下次进来接着打。
# PF-10c（M-01）起：主角靠近入口才开始后台建（brawl_entry._tick_prebuild）；回主城后留着，进别的关卡 / 试剑台时放掉（brawl_release）。

const BRAWL_SCRIPT := "res://scripts/brawl/brawl_level.gd"
const BRAWL_CLIPS := "res://scripts/brawl/brawl_clips.res"
var brawl_cache: Node3D = null
var _brawl_req := false


## 能不能开始后台建：正式游玩 / 斗法场自检才建（别的自检 / 演示不多占这份开销）；脚本和片段库先在后台线程读进来
func brawl_prebuild_ok() -> bool:
	# 网页是单线程，「后台读」会当场卡住（黑鲨实测路过斗法场门口停 9.7 秒）：网页等进门时在载入页里建
	if room_sim() or OS.has_feature("web"):
		return false
	# 基线开关也允许后台建场，避免对比时把预建差异算进下载等待。
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and not (a in ["--touch", "--warm", "--brawl-test", "--mobile", "--web-tier", "--no-boss", "--pf62b-baseline"] or a.begins_with("--bt-") or a.begins_with("--pf10c") or a.begins_with("--pf10e") or PerfFlags.allows_prebuild(a)):
			return false
	if not _brawl_req:
		_brawl_req = true
		ResourceLoader.load_threaded_request(BRAWL_SCRIPT)
		ResourceLoader.load_threaded_request(BRAWL_CLIPS)
	for p: String in [BRAWL_SCRIPT, BRAWL_CLIPS]:
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return true


## 后台建斗法场：每帧只花一点点（主城里逛着感觉不到），建完一直藏着等进门
func brawl_prebuild() -> void:
	if brawl_cache != null or hub == null:
		return
	var scr: GDScript = null
	if _brawl_req and ResourceLoader.load_threaded_get_status(BRAWL_SCRIPT) == ResourceLoader.THREAD_LOAD_LOADED:
		scr = ResourceLoader.load_threaded_get(BRAWL_SCRIPT) as GDScript
	if scr == null:
		scr = load(BRAWL_SCRIPT) as GDScript
	if _brawl_req and ResourceLoader.load_threaded_get_status(BRAWL_CLIPS) == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get(BRAWL_CLIPS)      # 收进缓存（director 再 load 就是现成的）
	var tb := Time.get_ticks_usec()
	var lv: Node3D = scr.new()
	lv.name = "Brawl"
	lv.set("player", player)
	lv.set("cam", cam)
	lv.set("font", font)
	lv.set("mobile", _mobile)
	lv.set("net", net)
	lv.set("hub", hub)
	lv.exit_requested.connect(_return_to_hall)
	lv.connect("exit_through", brawl_swap_out)
	add_child(lv)
	brawl_cache = lv
	print("[brawl] 开始后台建场（建空场 %.1f ms）" % (float(Time.get_ticks_usec() - tb) / 1000.0))
	# PF-10c（M-01）：网页每帧 4000 → 1500 µs（主城里逛着时的常驻开销；桌面 --web-tier 同档，方便本机量建场时长）；--pf10c-baseline 还原
	var web_like := OS.has_feature("web") or OS.get_cmdline_user_args().has("--web-tier")
	lv.call("build", ((4000 if OS.has_feature("web") else 2500) if _pf10c_base else (BRAWL_WEB_BUDGET if web_like else 2500)))


const BRAWL_WEB_BUDGET := 1500      # PF-10c：网页后台建斗法场每帧预算（µs）
const _PF10C_CM := preload("res://scripts/creature_model.gd")


## PF-10c（M-01）：放掉后台建的斗法场（建完的、建到一半的都放）。进别的关卡 / 试剑台时调（main 自己、brawl_entry 兜底）；
## 回主城、靠近入口再按需建。斗法场正开着（level 就是它）不放；--pf10c-baseline 不放（旧路：建完一直留着）
func brawl_release() -> void:
	if _pf10c_base or brawl_cache == null:
		return
	var lv := brawl_cache
	if level == lv:
		return
	brawl_cache = null
	_brawl_req = false      # 下次建再从后台线程读脚本 / 片段库
	if not is_instance_valid(lv):
		return
	var built := bool(lv.get("built"))
	# 野兽池建到一半：它临时改了全局的「模型投不投影」（建完才还原），这里替它还原
	var mobs: Variant = lv.get("mobs")
	if mobs != null and is_instance_valid(mobs) and int(mobs.get("cap")) > 0 and not bool(mobs.get("ready_done")):
		_PF10C_CM.shadows = bool(mobs.get("_old_shadows"))
	lv.queue_free()
	print("[brawl] PF-10c 放掉斗法场（%s）" % ("已建完" if built else "建到一半"))


## 进门了还没建完：放开预算赶工（画面这时盖着光幕）
func brawl_rush() -> void:
	if brawl_cache == null:
		brawl_prebuild()
	if brawl_cache != null and not bool(brawl_cache.get("built")):
		brawl_cache.set("rush", true)
		brawl_cache.set("hold", false)
		brawl_cache.call("set_budget", 30000 if OS.has_feature("web") else 16000)


## 进门（brawl_entry 光幕亮满时调）：等建完（一般早就建完了）→ 一帧换场 → 头几帧在光幕后面预热。返回 false = 这会儿进不去
func brawl_swap_in(veil_text: Label = null) -> bool:
	if room_sim():
		return _request_room_scene("brawl")
	if _switching or level != null or hub == null:
		return false
	_switching = true
	var t0 := Time.get_ticks_msec()
	# 后台空场可分帧预建；进门光幕亮起后等包，再激活斗法场，让 HUD 首次挂底图就能命中。
	var set_veil_loading: Callable = level_ui.set_loading
	if veil_text != null:
		set_veil_loading = func(text: String) -> void:
			if is_instance_valid(veil_text):
				veil_text.text = text
	var release_pack: Callable = await _pf62b_wait_pack("brawl", "万仙斗法场", set_veil_loading, "")
	brawl_rush()
	var lv := brawl_cache
	while not bool(lv.get("built")):
		if veil_text != null:
			var dr: Node = lv.get("director")
			var n := (dr.get("fighters") as Array).size() if dr != null else 0
			veil_text.text = "万仙斗法场 · 群修汇聚 %d / %d" % [n, 30 if _mobile else 36]
		await get_tree().process_frame
	var waited := Time.get_ticks_msec() - t0
	var t_net := Time.get_ticks_msec()
	if not _server_room and net.active:
		if net.is_host:
			await net.close_room()
		else:
			net.leave()
	swords.dismiss_all()
	player.force_ground()
	hub.call("set_active", false)
	hud.lobby = false
	hud.set_compact(true)
	if touch != null:
		touch.compact = true
	level = lv
	_level_id = "brawl"
	_gate_from = -2
	var t_act := Time.get_ticks_msec()
	lv.call("activate")
	# 斗法场回城时只把这一份场景藏起来，藏场和退树只允许其中一条归还本轮引用。
	if release_pack.is_valid():
		lv.tree_exited.connect(release_pack, CONNECT_ONE_SHOT)
		lv.visibility_changed.connect(_pf62b_brawl_hidden.bind(lv, release_pack))
	print("[brawl] 进场：网络 %d ms · 切主城 %d ms · activate %d ms" % [t_act - t_net, 0, Time.get_ticks_msec() - t_act])
	player.global_position = lv.call("spawn_point") + Vector3(0.0, float(lv.call("sky_arrive_h")), 0.0)
	player.velocity = Vector3.ZERO
	var yaw := float(lv.call("spawn_yaw"))
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	_silent_air()      # 落在半空（乱战的高度），不放起飞特效
	# 网页 / 手机第一次进场要在光幕底下预热特效材质（约 2 秒，见 brawl_level.warm_frames）：给一行字，主角先别动
	if veil_text != null and not bool(lv.get("_warmed")) and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		veil_text.text = "万仙斗法场 · 凝神入场"
	lv.set("veil_text", veil_text)
	await lv.call("warm_frames")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	print("[brawl] 进场：等建场 %d ms，换场 + 预热 %d ms" % [waited, Time.get_ticks_msec() - t0 - waited])
	_switching = false
	return true


## 斗法场会复用，退入后台时解除本轮监听，下次进门再持有新引用。
func _pf62b_brawl_hidden(lv: Node3D, release_pack: Callable) -> void:
	if lv.visible or not lv.tree_exited.is_connected(release_pack):
		return
	lv.visibility_changed.disconnect(_pf62b_brawl_hidden.bind(lv, release_pack))
	lv.tree_exited.disconnect(release_pack)
	release_pack.call()


## 飞进天窗（brawl_level.exit_through）：斗法场藏回去、主城亮出来，主角 / 镜头按门对门的变换整体搬过去（窗里画的就是这边，接得上）
func brawl_swap_out(xf: Transform3D, dy: float) -> void:
	if _switching or level == null or level != brawl_cache:
		return
	var lv := brawl_cache
	level = null
	_level_id = ""
	lv.call("deactivate")
	swords.dismiss_all()
	if player.dead:
		player.revive()
	hub.call("set_active", true)
	hud.lobby = true
	hud.set_compact(true)
	if touch != null:
		touch.compact = true
	player.global_position = xf * player.global_position
	player.velocity = xf.basis * player.velocity
	player.face_now(float(player.get("_facing")) + dy)
	cam.snap(cam.yaw + dy, cam.pitch, cam.zoom)
	var v: Variant = hub.get("_veil")
	if v is ColorRect:
		(v as ColorRect).color.a = 0.42
		(v as ColorRect).create_tween().tween_property(v, "color:a", 0.0, 0.55).set_ease(Tween.EASE_OUT)
	Sfx.play("hub_warp_out", -8.0, 1.1)
	hub.call("say", "回到主城", 1.4)


## 斗法场一帧换场后人在半空：直接切成空中姿态（enter_air_combat 会放一圈起飞特效，这里不要）。原来在 space_jump.gd 里，跳跃删了挪过来
func _silent_air() -> void:
	if player.st == Player.St.AIR:
		return
	player.st = Player.St.AIR
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	player.set("_air_t", Player.AIR_RISE)
	player.velocity = Vector3.ZERO


## 2026-12-10 常驻世界：进图 = 连上局域网里这张图的世界。先听一两秒——有人在这张图里就连过去（人最多的那份）；
## 没人在就自己撑起来（别人后进来连我；我走了由 net._migrate 换下一位撑，同一张图撑重了 net._try_merge 并成一份）。
## 原生普通开发仍可沿用旧路径，Web 和显式侧车只经服务端房间切图。
func _join_world() -> void:
	# 防止自检直调绕过场景门，正式房没有本地开房兜底。
	if _server_room or net == null or not Net.legacy_allowed():
		return
	var size := int(level_ui.team_size)
	net.team_size = size
	var title: String = String(LEVEL_TITLES.get(_level_id, "禁地"))
	net.start_discovery()
	level_ui.set_loading(title + " · 正在接入世界 …")
	var wait := randf_range(1.2, 2.0)      # 错开一点：两个人前后脚进同一张空图时，后到的那个能听见先到的
	var t := 0.0
	while t < wait and not _any_room_for_map():
		await get_tree().process_frame
		t += get_process_delta_time()
	var best_ip := ""
	var best_n := -1
	for ip: String in net.rooms.keys():
		var n := int(net.rooms[ip]["count"])
		if _room_for_map(net.rooms[ip]) and n < net.MAX_PLAYERS and n > best_n:
			best_n = n
			best_ip = ip
	net.stop_discovery()      # 只有自己撑着时 net.gd 会再开起来听（并房）
	var joined := false
	if best_ip != "":
		level_ui.set_loading("%s · 世界里有 %d 位道友，正在接入 …" % [title, best_n])
		joined = await net.join(best_ip, size, 4.0)
	if not joined and not net.host(size):
		joined = await net.join("127.0.0.1", size, 6.0)      # 同一台机器上已经有人撑着这张图（端口占了）；涩谷的欢迎包带着整张图的掉落 / 地形，给足时间
	net.team_size = size
	level_ui.set_loading(title + " · 载入中")
	print("[world] 进 %s：联机=%s 撑着=%s 世界里 %d 人 种子 %d 世界时间 %.0f%s" % [_level_id, net.active, net.is_host, net.players.size(),
			int(net.seed_v), float(net.room_t), "" if net.active else "（没连上，一个人逛：%s）" % str(net.get("denied"))])


# ---------- SDK 房间中的学院和涩谷 ----------

## PF-134：联机路径在 _ready 里提前返回，又不走 _enter_level，原来的开机预热和进图预热都漏了，手机网页上效果全靠现编。
## --pf134-baseline 回到没有预热的样子，供同一个包对照。
var _pf134_base := OS.get_cmdline_user_args().has("--pf134-baseline")
var _room_warming := false


# 先在黑幕里预热再入房。入房后才预热的话，服务端已经把人放进大厅，别人看见的是一个不动的人。
func _open_room() -> void:
	if _warm and not _pf134_base:
		await _boot_warm()
	else:
		# 联机在主场景提前返回，关闭预热对照时仍须撤掉网页启动页，否则房间界面会被挡住。
		_web_uncover()
	_start_room()


# 原席补包会换视图，重新入房可能复用轮号。延迟到下一帧的回调也要核对这三项。
func _room_reveal_current(gate: Variant, epoch: int, view: Variant) -> bool:
	return _switching and _room_state == "ready" and epoch > 0 and epoch == _room_round \
			and is_instance_valid(gate) and gate == _room_gate and view == level \
			and (view == null if _level_id.is_empty() else is_instance_valid(view) and not view.is_queued_for_deletion())


# 房间基线只保证地面和碰撞可用。即使关闭预热，也不能让玩家在网格提交完之前看到半张地图。
func _room_wait_for_view(view: Node3D, gate: RoomGate, epoch: int) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while _switching and gate == _room_gate and epoch == _room_round and _room_state == "ready":
		# 过期协程不能接手新场景，也不能把上个房间的报错写到重连后的界面。
		if not is_instance_valid(view) or view != level or view.is_queued_for_deletion():
			return false
		if view.has_method("view_failed") and view.call("view_failed"):
			break
		if not view.has_method("view_ready") or view.call("view_ready"):
			return true
		if Time.get_ticks_msec() >= deadline:
			break
		await get_tree().process_frame
	return false


# 房间里的地图在揭幕前预热一次。期间可能断线换轮，调用方回来后要自己核对轮次。
func _room_warm() -> void:
	var view: Node3D = level
	var gate := _room_gate
	var epoch := _room_round
	if not await _room_wait_for_view(view, gate, epoch):
		if _room_reveal_current(gate, epoch, view):
			# 已确认过基线，不能按切图前的失败逻辑恢复输入。失效本轮揭幕，让重试走已有的原席补包路径。
			_room_round = 0
			_set_room_navigation(false)
			level_ui.set_loading("")
			_room_auth.update_status("地图画面加载失败，请重试", true)
		return
	if not _warm or _pf134_base:
		return
	# 上轮样本会清理共享节点。排队期间也要检查身份，防止旧任务拿新场景做预热。
	while _room_warming:
		await get_tree().process_frame
		if not _room_reveal_current(gate, epoch, view):
			return
	if not is_instance_valid(view) or view != level or _level_id.is_empty():
		return
	_room_warming = true
	var title := str(LEVEL_TITLES.get(_level_id, ""))
	if view.has_method("warm_view"):
		view.call("warm_view")
	# 这两图到开放导航才会显示怪物真名和模型。借用下方已有的黑幕帧，不等待名牌预热或延长揭幕。
	if _mobile and _level_id in ["sfgate", "tokyo_tower"] and is_instance_valid(_room_actors):
		_room_actors.call("warm_city_badges", view, self, level_ui._fade, _level_id)
	elif _level_id == "nyc" and is_instance_valid(_room_actors) and bool(_room_actors.get("_crowd_on")):
		# 这张图没有名牌预热，远处旁人的低模单独在黑幕里备好
		(load("res://scripts/net_v2/crowd_far.gd") as GDScript).call("warm", view)
	# 旧批次必须自行收掉样本和静音，但进度不能盖掉重连或新一轮的提示。
	var progress := func(t: String) -> void:
		if _room_reveal_current(gate, epoch, view):
			level_ui.set_loading(title + " · " + t)
	# PF-148：重连可能沿用镜头与地图，只有原轮次仍被黑幕完全遮住时才可省略城市绘制。
	var veil := level_ui._fade
	var covered := func() -> bool:
		return (_room_warming and _room_reveal_current(gate, epoch, view)
				and is_instance_valid(veil) and veil.is_visible_in_tree() and veil.color.a >= 1.0)
	await Warm.run(self, player, cam, "ex", progress, null, [swords], covered)
	_room_warming = false
	if _room_reveal_current(gate, epoch, view):
		_room_release_screen(view)


func _room_release_screen(view: Node3D) -> void:
	# 新加载界面已移除旧进度条，不能再等它的隐藏信号。在揭幕前的最后一个遮挡帧直接复用同一释放入口。
	const Buffer := preload("res://scripts/pf100_screen_buf.gd")
	if not Buffer.want() or PerfFlags.baseline("PF-101") or DisplayServer.get_name() == "headless" \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	var black := level_ui._fade.is_visible_in_tree() and level_ui._fade.color.a >= 1.0
	var tunnel := get_node_or_null("SpaceJump")
	if not black and (tunnel == null or not bool(tunnel.call("covered"))):
		return
	var result := Buffer.release(get_tree().root, Buffer.free_2d, Buffer.free_3d)
	result["cover"] = "black" if black else "tunnel"
	view.set_meta(&"pf101_screen_buf", result)


func _start_room() -> void:
	if _room_transport == null or (not _room_state.is_empty() and not _room_retry):
		return
	_room_retry = false
	_room_armed = false
	_room_state = "connecting"
	_room_auth.update_status("正在授权并进入大厅…")
	_set_room_navigation(false)
	if _room_gate != null:
		_room_gate.shutdown()
		_room_gate.queue_free()
		_room_transport.leave()
	_room_self = -1
	_room_round = 0
	_room_motion.baseline(0, false, 0)
	_clear_room_people()
	var content := get_tree().root.get_node_or_null("Content") as RoomPacks
	if content == null:
		# 独立脚本检查没有项目 Autoload；真实入口缺内容管理时也必须明确停止。
		_room_retry = true
		_room_state = "closed"
		_room_auth.update_status("内容管理未加载，无法进入房间", true)
		return
	_room_gate = RoomGate.new()
	_room_gate.name = "RoomSceneGate"
	add_child(_room_gate)
	_room_gate.configure(_room_transport, content, self, Node.new(), _build_room_view)
	_room_gate.received.connect(_room_packet)
	_room_gate.transition_failed.connect(_room_transition_failed)
	_room_gate.baseline_deferred.connect(func(_round: int): _room_map_waiting())
	if not _room_transport.start():
		_room_retry = true
		_room_state = "closed"
		_room_auth.update_status("房间入口不可用，请从平台打开或检查调试服务", true)


func _leave_interrupted_game() -> void:
	# 先断开场景门的监听再离房，防止退出回调把永久关闭误当成再次断线。
	_room_retry = false
	_room_state = "leaving"
	# 主动离房会提前断开场景门，不能等断线回调回收。
	_clear_room_fajue()
	_set_room_navigation(false)
	if _room_gate != null:
		_room_gate.shutdown(true)
		_room_gate = null
	if _room_transport != null:
		_room_transport.leave()
		_room_transport = null
	RoomProfile.unbind_remote()
	if OS.has_feature("web"):
		# Web 退出会先关闭 AudioContext。预先停止循环采样，防止 ended 回调在关闭后仍尝试按旧时钟重播。
		var director := get_node_or_null("AudioDirector")
		if director != null:
			director.set_process(false)
		# 同一按钮后续的 pressed 监听还会播放点击音，等本轮信号全部返回再停止，否则它会在关闭音频时才启动。
		await get_tree().process_frame
		# 背景音乐在主场景，循环音效另挂在根节点，只有明确退出时才一起收掉。
		for sound: AudioStreamPlayer in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
			if sound.playing:
				sound.stop()
		# 浏览器在下一次混音时才完成采样回收，避免本帧同时释放上下文。
		await get_tree().process_frame
	await (load("res://scripts/pc/pc_keep.gd") as GDScript).call("rest", get_tree())      # PF-185：同 net._quit_after_close
	get_tree().quit()


func _resume_after_account() -> void:
	# 账号分片可能在场景 ready 后到达；只重试本轮恢复，不改变平时的弹窗输入限制。
	if _room_auth.blocking() and _room_state == "ready" and not _switching and _room_gate != null:
		_set_room_navigation(_room_gate.can_input())


func _retry_room() -> void:
	# 原座位仍有效时重试地图准备，只有会话终止才显式重新进房。
	if _room_retry and not _field_loading.is_empty():
		_field_retry = true
		_room_state = "connecting"
		return
	if not _room_retry and _room_gate != null and _room_gate.map_id in ["city", "tokyo_tower", "nyc", "sfgate"]:
		if _room_gate.recover_content():
			_room_map_waiting()
		return
	_start_room()


# 纽约观光与搜撤地图共用场景门，只有涩谷需要周期折回。
func _request_room_scene(target: String) -> bool:
	# 高境界账号首登可能仍在解锁演出，暂停期间切图会让角色与镜头停在新图出生点。
	if get_tree().paused:
		return false
	if target not in ["lobby", "city", "tokyo_tower", "nyc", "sfgate"]:
		if is_instance_valid(hub):
			hub.call("say", "该入口尚未接入联机房间", 2.6)
		return false
	# 本机关卡一次只有一张，图和图之间先回大厅。
	if _room_field and target != "lobby" and is_instance_valid(level):
		return false
	if _switching or _room_gate == null or not _room_gate.request(target):
		return false
	# 场景门接手唯一的内容引用，远程入口不再调用旧的 PF62b 等包和 LAN。
	_switching = true
	_set_room_navigation(false)
	# 星球和传送门共用同一层遮幕，保留联机的取消与重试保护。
	_room_fade(1.0, 0.35)
	# PF-182：黑幕盖严后停画大厅 3D。取消、超时、失败、断线和提交都由场景门统一还原，这里只交出遮幕。
	# 对照开关每次切图现读，和建场那几项同一轮生效。
	if not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args()):
		_room_gate.cover_with(level_ui._fade)
	level_ui.set_loading("正在返回大厅" if target == "lobby" else "正在准备" + str(LEVEL_TITLES[target]))
	(load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("warm_covered", "hub" if target == "lobby" else target)      # PF-182：读脚本和建场时先编着色器
	# 门把准备排到下一轮，先订阅内容进度。四图共用一枚取消按钮，返回大厅仍沿用原来的状态栏。
	if target == "lobby":
		_hide_map_loading()
		_room_auth.update_status("正在准备场景…", false, true)
	else:
		_room_auth.update_status("")
		_show_map_loading(target, true)
	return true


# 快速取消时，原遮幕比回退动画多跑 0.05 秒，会在玩家恢复操作后再盖黑。联机只保留最后一次淡入淡出。
var _room_fade_tween: Tween


func _room_fade(alpha: float, duration: float) -> void:
	if _room_fade_tween != null and _room_fade_tween.is_valid():
		_room_fade_tween.kill()
	var veil := level_ui._fade
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_room_fade_tween = level_ui.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_room_fade_tween.tween_property(veil, "color:a", alpha, duration)
	await _room_fade_tween.finished
	if alpha == 0.0:
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _cancel_room_build() -> void:
	if _room_gate != null and not _room_gate.cancel():
		# 提交后不能把取消当作成功。仍由房间的确认或拒绝决定保留哪个场景。
		if _map_loading != null:
			_map_loading.allow_cancel(false)
		_room_auth.update_status("切图已提交，等待房间确认")


func _build_room_view(target: String, _pack: String) -> Node:
	if target == "lobby":
		return Node.new()
	if _room_field:
		# 场景门只管内容包和席位，真关卡等基线确认后由 _field_enter 建。
		_pf10e_mark()
		return Node.new()
	var gate := _room_gate
	var generation := gate.preparation_generation()
	# 脚本预读和建场都会跨帧，取消后不要再碰下一次切图的缓存或候选。
	var current := func() -> bool:
		return is_instance_valid(gate) and gate == _room_gate and generation == gate.preparation_generation()
	enter_marks.clear()
	# PF-134：从大厅出发时记下各关卡缓存，回大厅后清掉这一趟新加的。图和图之间直接切不重记，否则上一张图的缓存会被当成常驻。
	if _level_id.is_empty() and not _pf134_base:
		_pf10e_mark()
	# 2026-12-28 MAP-01：地图底图趁载入页盖着先解码
	await MapSheet.warm(get_tree(), target)
	if not current.call():
		MapSheet.drop_warm()
		return null
	# 场景门已持有包，校验失败交回原门回滚，不重复 ensure。
	if target == "sfgate":
		# 只在场景门校验内容后解码一次，取消时由它统一回收，避免走单机入口挂上本地搜撤。
		var sf_script := load("res://scripts/net_v2/sfgate_view.gd") as GDScript
		var sf_source := load(SF_LEVEL) as GDScript
		if sf_script == null or sf_source == null or not sf_source.can_instantiate() or not is_instance_valid(gate):
			return null
		var prepared := preload("res://scripts/content/level_pack.gd").prepare(get_tree().root.get_node("Content"), "map_sfgate")
		if prepared == null:
			return null
		var sf: Node3D = sf_script.new()
		sf.name = "RoomSFGate"
		sf.set("source", sf_source)
		# 桥、护瞳晶与楼体共享同一数据实例，避免切入破坏状态后旧对象仍持有已经失效的盒号。
		sf.set("data", (load("res://scripts/net_v2/sf_damage.gd") as GDScript).call("ground_layer", prepared))
		sf.set("font", font)
		if not gate.stage_view(sf, generation):
			sf.free()
			return null
		return sf
	if target == "nyc":
		# 预读校验复用观光图已有的数据类，静态视图只在权威基线确认后绑定玩家，不接战斗或奖励。
		var ny_script := load("res://scripts/net_v2/nyc_view.gd") as GDScript
		if ny_script == null or not is_instance_valid(gate):
			return null
		var ny: Node3D = ny_script.call("create_view", get_tree().root.get_node("Content"), str(TOUR_LEVELS[target]))
		if ny == null:
			return null
		ny.name = "RoomNYC"
		ny.set("font", font)
		ny.set("mobile", _mobile)
		if not gate.stage_view(ny, generation):
			ny.free()
			return null
		return ny
	if target == "tokyo_tower":
		var tower_script := load("res://scripts/net_v2/tokyo_view.gd") as GDScript
		if tower_script == null or not is_instance_valid(gate):
			return null
		var tower: Node3D = tower_script.call("create_view", get_tree().root.get_node("Content"))
		if tower == null:
			return null
		tower.name = "RoomTokyoTower"
		tower.set("font", font)
		tower.set("mobile", _mobile)
		if not gate.stage_view(tower, generation):
			tower.free()
			return null
		return tower
	# 复用原预读顺序；门已持包，候选只读视图不会接管当前玩家或玩法。
	var keep: Array = await _preload_entry(room_entry_preload(_mobile))
	if not current.call():
		return null
	# 预读脚本这一段没有候选视图可看，单独报一次进展，停滞计时从建场重新算。
	gate.note_progress()
	var city_script := load(ROOM_CITY) as GDScript
	if city_script == null or not is_instance_valid(gate):
		return null
	var city: Node3D = city_script.new()
	city.name = "RoomCity"
	city.set("font", font)
	city.set("mobile", _mobile)
	if not gate.stage_view(city, generation):
		city.free()
		return null
	var ready: bool = await city.call("prepare_view")
	# 加载时预建少量无身份木偶，避免首批角色到达时在单帧内完成模型构造。
	if ready and current.call() and is_instance_valid(city) and city.is_inside_tree():
		await RoomActors.prepare(city, font)
	if is_instance_valid(city):
		# 巨像要过几分钟才出场。脚本没人引用就会被放掉，到时候重新编译会卡一下，所以跟着这张图留住。
		city.set_meta(&"boss_scripts", keep.filter(func(r: Resource) -> bool: return r.resource_path.contains("_boss/") or r.resource_path.contains("/boss_kit/")))
	keep.clear()
	return city if ready and current.call() and is_instance_valid(city) and city.is_inside_tree() else null


# 一行十二个整数：编号、席位、施放号、已过步数、距生效步数、起点三轴、方向三轴、附加值，缩放见服务端 inherit_show.ts。
func _room_inherit_show(rows: Variant) -> void:
	if not rows is Array or rows.is_empty() or rows.size() % 12 != 0 \
			or not rows.all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(v)):
		return
	# 分身、红线、雾影要按位置找到施法者的模型。房间木偶平时不进这个组，免得本地战斗逻辑认作对手，只在播放当下借用。
	var bodies: Array[Node] = [player]
	if is_instance_valid(_room_actors):
		# 出传承招的人要用完整模型，远处的低模换回来
		for k in range(0, rows.size(), 12):
			if int(rows[k + 1]) != _room_self:
				_room_actors.hold_full(int(rows[k + 1]))
		for id: int in _room_actors._nodes:
			var body: Variant = _room_actors._nodes[id]
			if is_instance_valid(body) and body is RoomPeer:
				# 红线等传承在分组移除之后仍会沿用对象引用，不能把旧端点交给下一席。
				body.room_fx_borrowed = true
				bodies.append(body)
	for body in bodies:
		body.add_to_group("remote_players")
	for i in range(0, rows.size(), 12):
		var r: Array = rows.slice(i, i + 12)
		var at: Vector3 = RoomLoop.near(Vector3(r[5], r[6], r[7]) / 32.0, player.global_position)
		var own := int(r[1]) == _room_self
		var col := Realm.line_color(player.realm)
		# 本人的招不进拥挤预算，其余按关卡设定的特效闸排队。
		if own:
			RoomHeroFx.play(int(r[0]), at, Vector3(r[8], r[9], r[10]) / 512.0, float(r[11]) / 100.0, col)
		else:
			RoomHeroFx.remote(int(r[0]), at, Vector3(r[8], r[9], r[10]) / 512.0, float(r[11]) / 100.0, col)
	for body in bodies:
		body.remove_from_group("remote_players")


func _room_packet(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
	if _room_field:
		# 别人的位置、招式和首领由联机节点接；私有结算交给本机的搜打撤管理器。
		if bool(net.call("packet", kind, header, positions)):
			return
		if kind in ["game:raid", "game:raid-state"]:
			if int(header.get("recoveryId", 0)) == _room_round and _room_round > 0:
				_field_packet(kind, header)
			return
		if _room_gate != null and _room_gate.map_id != "lobby":
			if kind == "baseline":
				hub.set_meta("room_presence", {})
				WorldClock.sync_room(0)
				_field_baseline(header)
				return
			if kind == "frame":
				_room_tick = int(header.get("tick", 0))
				return
	# 形象与坐标分开推送，防止模型信息绕过本轮身份校验。
	if kind == "game:actors":
		if int(header.get("recoveryId", 0)) == _room_round and is_instance_valid(_room_actors):
			# 先更新远端同席再起状态，防止死亡标记把后续位置帧永久滤掉。
			_room_combat.peer_lives(header)
			_room_actors.models(header)
			_room_peer_awaken(header)
			_room_ride_view.models(header, _room_combat)
		return
	# 传承画面只画不判。编号与原联机 _hero_fx 相同，直接交给各套现成的旁观画法。
	if kind == "game:show":
		if int(header.get("recoveryId", 0)) == _room_round and _room_round > 0 and is_instance_valid(level) and is_instance_valid(player):
			_room_inherit_show(header.get("rows"))
			if header.has("pets"):
				_room_pets.receive(header.pets, int(header.get("tick", 0)), level, player.global_position)
		return
	# 仅使用本轮匿名名单。切场时清掉上轮资格，展示节点按服务端名额回收。
	if kind == "game:presence":
		if int(header.get("recoveryId", 0)) == _room_round and _room_round > 0 and is_instance_valid(hub):
			WorldClock.sync_room(int(header.worldMs))
			# 整份名单只在本轮首包来，之后是补丁，平时只有世界时间。并好以后只有真动了名单才惊动木偶。
			var roster := RoomActors.merge_roster(hub.get_meta("room_presence", {}), header)
			if roster.is_empty():
				return
			hub.set_meta("room_presence", roster)
			if is_instance_valid(_room_actors) and _room_actors.wants(header):
				_room_actors.presence(roster, header)
		return
	if kind == "baseline" and is_instance_valid(hub):
		hub.set_meta("room_presence", {})
		WorldClock.sync_room(0)
	# 背包、搜点和终局只送当前轮，不能让晚到的撤离结果切走下一局。
	if kind in ["game:raid", "game:raid-state"]:
		# 同席再起沿用出生号，须同步战斗输入门，不能依赖重新进图解锁。
		if kind == "game:raid-state":
			var before := _room_combat.active_inherit
			var confirmed := _room_combat.raid_state(header)
			var carried := _room_motion._kit
			# 被击退和解除时收回旧出招。回执由移动层按同轮、本人和状态步号复核。
			var forced := _room_motion.force_state(header, player, cam)
			# 自己的招开始带人走或交还控制，不是被打断，按着的键继续算数。
			var row: Variant = header.get("forced")
			var own: bool = forced and before == _room_combat.active_inherit and row is Dictionary \
					and (row.get("kit") == true or carried and not row.active)
			if own:
				forced = false
				# 穿门已成，次数由房间扣，本机照着扣一次。觉醒回廊当场返还，不动。
				if _room_rift > 0 and row.get("kit") == true:
					_room_rift -= 1
					player.set("_blink_cd", 0.35)
					if not _room_awake:
						player.dash_n = maxf(player.dash_n - 1.0, 0.0)
			if forced:
				_room_combat.cancel()
			if forced or before != _room_combat.active_inherit:
				# 只按本人状态切换。旧形态的延迟连击与按住不得在下一套里触发。
				_room_hold = 0
				_room_rift = 0
				_room_hold_mouse = false
				_room_hold_touch = false
				_room_tap_key = KEY_NONE
				_room_qi_wait = 0.0
				_room_drive.clear()
			if confirmed:
				# 目标与速度只认本席追身回执，迟到、跨轮、跨形态和强制位移都不接手。
				if not forced and before == _room_combat.active_inherit:
					_room_drive.pursue(_room_combat.pursuit_seq, _room_combat.pursuit_id, _room_combat.pursuit_birth, _room_combat.pursuit_age)
				_room_grip_state()
				_room_awaken_state(header)
				# 仅本人同轮拒绝的那一次短按可回落普通闪现，不能因重发状态跳过冷却。
				if _room_combat.flash_seq > 0 and header.get("flashMiss") == _room_combat.flash_seq:
					_room_combat.flash_seq = 0
					# 传承没认领这一下才补闪，等控制交还那一刻再走本机的次数和距离。
					if _room_rift > 0:
						_room_rift -= 1
						if player.room_forced:
							_room_kit_flash = 0.8
						else:
							_room_rift_free = true
							player.request_blink()
							_room_rift_free = false
					elif _room_kit_tap or player.room_forced and _room_combat.kit_drive:
						_room_kit_flash = 0.8
						_room_kit_tap = false
					elif not forced and _room_combat_allowed() and not _room_drive.active():
						player.room_flash_missed()
				# 追踏只在已确认的当轮本人位置上跟姿态，不从远端按键启动本地攻击。
				var track: Variant = header.get("forced")
				var phase := -1
				if track is Dictionary and player.room_forced and track.get("active") == true and track.get("air") == true \
						and track.get("start") == _room_motion._force_start and track.get("stomp") in [0, 1, 2]:
					phase = int(track.stomp)
				if phase != _room_stomp_phase:
					_room_stomp_phase = phase
					if phase >= 0:
						player.air.rig.play(["f_rush", "f_dk", "f_dn"][phase])
						if phase == 2:
							Vfx.space_ring(player.global_position, 4.6, Realm.line_color(player.realm), 0.6, 0.09)
					elif not player.room_forced and player.st == Player.St.AIR:
						player.air.rig.play("f_idle")
		# 东京的撤离和搜点也由房间裁定。限定同轮和已安装视图，旧图的私有掉落不能跨图显示。
		if _level_id in ["city", "tokyo_tower", "sfgate"] and int(header.get("recoveryId", 0)) == _room_round and is_instance_valid(level) and level.has_method("room_raid"):
			# 先对齐权威蓝量，飞行耗蓝由服务端扣，本机要赶在服务端停飞之前自己脱力。
			if kind == "game:raid-state":
				preload("res://scripts/net_v2/mana.gd").receive(level, player, header)
			level.call("room_raid", kind, header)
		# 烛阴只发给东京席位。没有现身时不带 dragon，直接取键会报错。
		if kind == "game:raid-state" and _level_id == "tokyo_tower" and header.get("zhuyin") is Dictionary and int(header.get("recoveryId", 0)) == _room_round and is_instance_valid(level):
			var dragon_view: Node = level.get_node_or_null("ZhuyinView")
			if dragon_view != null:
				dragon_view.call("receive", {"recoveryId": header.recoveryId, "timeline": header.zhuyin.get("timeline"), "dragon": header.zhuyin.get("dragon")})
		# 先把本人状态装进角色和关卡，再尝试解开恢复遮挡。就绪、账号和私有状态不保证按同一次序抵达。
		if kind == "game:raid-state" and _room_combat.raid_confirmed(_room_round):
			_resume_after_account()
		return
	# 破坏只交给当前已绑定的同图视图，晚到的旧图、旧轮和本机输入都不能进入重放器。
	if kind == "game:damage":
		if _room_round > 0 and _level_id == "city" and is_instance_valid(level) and level.has_method("room_damage"):
			level.call("room_damage", header, _room_round)
		elif _room_round > 0 and _level_id in ["tokyo_tower", "sfgate"] and is_instance_valid(_room_city_damage) and _room_city_damage.get_parent() == level:
			_room_city_damage.call("receive", header, _room_round)
		return
	# 活动只投递给已安装的同一轮涩谷视图，旧地图的晚到包不能生成模型。
	if kind == "game:crystal":
		if _level_id == "city" and int(header.get("recoveryId", 0)) == _room_round and _room_round > 0 and is_instance_valid(level) and level.has_method("room_crystal"):
			level.call("room_crystal", header)
		return
	# 侧车拒绝与服务端拒绝是两种回执。同步中和断线都立即作废旧轮引用及尚未消费的起手。
	if kind in ["state", "applied", "combatRejected", "game:rejected"]:
		_room_combat.control(kind, header)
	if kind == "baseline":
		_room_self = int(header.get("selfEntityId", -1))
		_room_round = int(header.get("recoveryId", 0))
		# 只有场景门已建好的本轮次和明确的能力位才能切到绝对世界坐标。
		_install_room_view(header.get("motion") == true)
		if _room_field:
			_room_hall_open()
		# 世代和地图由已通过场景门的基线交付，破坏包不能自行绑定新世代。
		if _level_id == "city" and is_instance_valid(level) and level.has_method("room_damage_reset"):
			level.call("room_damage_reset", _room_round if header.get("combat") == true else 0, int(header.get("baselineTick", 0)))
		# 只在本图通过场景门后绑定，重连更换接收器轮次，不重载地图或重放旧破坏。
		if _level_id in ["tokyo_tower", "sfgate"] and is_instance_valid(level) and header.get("combat") == true:
			if not is_instance_valid(_room_city_damage) or _room_city_damage.get_parent() != level:
				# 金门使用独立稀疏楼号与宽域记录，不从包内字段猜测接收器。
				var path := "res://scripts/net_v2/sf_damage.gd" if _level_id == "sfgate" else "res://scripts/net_v2/tokyo_damage.gd"
				_room_city_damage = (load(path) as GDScript).new()
				level.add_child(_room_city_damage)
			_room_city_damage.call("reset", _room_round, int(header.get("baselineTick", 0)))
		else:
			_room_city_damage = null
		# 重连会更换轮号，先撤掉上一轮阵位和拾取等待，再接收本轮私有投影。
		if _level_id in ["city", "tokyo_tower", "sfgate"] and is_instance_valid(level) and level.has_method("room_raid_reset"):
			level.call("room_raid_reset", _room_round if header.get("combat") == true else 0, _room_transport)
		_clear_room_people()
		if header.get("combat") == true:
			if not _room_combat.baseline(header, positions):
				# 缺代次时拒绝整份战斗视图，不能降级成按编号猜测的旧版名单。
				_room_round = 0
				_room_motion.baseline(0, false, 0)
				return
			if not _room_combat.notice.is_connected(_room_combat_notice):
				_room_combat.notice.connect(_room_combat_notice)
				_room_combat.sent_out.connect(_room_sent)
				# 只绑定一个入口，键盘与触屏的 sprint 事件均在 Player 当次按下处理。
				player.room_flash = _room_flash_press
				player.room_rift = _room_rift_press
				_room_drive.player = player
				_room_drive.pick = _room_pick
				_room_drive.look = _room_foe
				_room_drive.same_birth = _room_combat.matches_birth
				_room_drive.opened.connect(_room_attack_open)
				_room_drive.struck.connect(_room_blitz_fx)
		var authority: Variant = _room_player_position(positions)
		var takeover: bool = header.get("motion") == true and authority is Vector3
		# 涩谷跨缝时重连基线可能在相邻周期。就近落位，交给原关卡把角色、相机与地板一起折回。
		if takeover and _level_id == "city":
			authority = RoomMotion.nearest(authority, player.global_position, RoomMotion.CITY_WRAP)
		_room_motion.baseline(_room_round if takeover else 0, _level_id == "city", int(header.get("lastProcessedInputSeq", 0)))
		if takeover or (_room_combat.round_id > 0 and authority is Vector3):
			# 未开放移动的战斗席也使用服务端的初始站位，避免把绝对坐标叠到漫游锚点上。
			player.global_position = authority
			player.velocity = Vector3.ZERO
			player.reset_physics_interpolation()
		_room_tick = int(header.get("baselineTick", 0))
		_update_room_people(positions)
		# 只有本人和战斗基线都已安装才允许回执，不能把收包或中途返回误当作应用完成。
		if authority is Vector3:
			_room_gate.baseline_applied(_room_round)
	elif kind == "frame":
		if _room_round <= 0 or int(header.get("recoveryId", 0)) != _room_round:
			return
		_room_tick = int(header.get("tick", 0))
		if _room_combat.round_id > 0 and not _room_combat.frame(header, positions):
			if _room_combat.round_id == 0:
				_room_round = 0
				_clear_room_people()
			return
		# 瓦砾和下落跟随服务端绝对模拟步，低帧按最新时刻取样。
		if _level_id == "city" and is_instance_valid(level) and level.has_method("room_damage_tick"):
			level.call("room_damage_tick", int(header.get("tick", 0)))
		elif _level_id in ["tokyo_tower", "sfgate"] and is_instance_valid(_room_city_damage) and _room_city_damage.get_parent() == level:
			_room_city_damage.call("advance", _room_tick)
		for event: Dictionary in header.get("events", []):
			if int(event.get("kind", 0)) == 1:
				# 先摘掉上一生命的选敌和持续表现引用，明确收到移除时才允许回收。
				var gone := int(event.id)
				var row := _room_people.get(gone) as Label3D
				_room_people.erase(gone)
				_room_targets.erase(gone)
				_room_peer_awake.erase(gone)
				_room_peer_lit.erase(gone)
				_room_peer_beam.erase(gone)
				if is_instance_valid(_room_actors):
					_room_actors.retire(gone, row)
				elif is_instance_valid(row):
					row.queue_free()
		if _room_motion.round_id > 0:
			# 仅当前城市能用本人已确认的移动采样撤回临时撞楼预测。
			_room_motion.frame(header, _room_player_position(positions), player, cam, level if _level_id == "city" else null)
		_update_room_people(positions)
		# 烛阴俯冲很快，画面靠逐帧的实体位置跟，单靠 0.2 秒一次的状态会差十几米。
		if _level_id == "tokyo_tower" and is_instance_valid(level):
			var dragon_body: Node = level.get_node_or_null("ZhuyinView")
			if dragon_body != null:
				dragon_body.call("room_frame", _room_tick, positions)
	elif kind == "state":
		_room_state = str(header.get("state", "closed"))
		if _field_playing() and _room_state in ["synchronizing", "reconnecting"]:
			# 世界在本机，断线不停手。这一轮的包作废，接回原席后补报没确认的奖励。
			_room_round = 0
			net.call("round_changed", 0)
			if _room_state == "reconnecting":
				_room_auth.update_status("网络波动，正在接回房间…")
		elif _room_state == "ready" and _room_field and _room_gate.map_id != "lobby":
			# 载入页由 _field_enter 自己揭；接回原席时只收掉提示。
			# 本来就能走就别再写一遍：开车、开飞机时主角是停着的，写了会被甩下车。
			if _field_playing() and not _room_navigation:
				_set_room_navigation(true)
			_room_auth.room_ready(false)
			if _field_leave:
				_field_leave = false
				_return_to_hall.call_deferred()
		elif _room_state == "ready":
			if _switching:
				# 排队后可能在同帧断线重进，延迟回调只能处理发起时的基线。
				_reveal_room.call_deferred(_room_gate, _room_round, level)
			else:
				_set_room_navigation(_room_gate.can_input())
			# 房间就绪后清除临时提示，避免正常游戏和重连恢复时出现常驻调试栏。
			_room_auth.room_ready(_level_id.is_empty())
		elif _room_state in ["synchronizing", "reconnecting"]:
			# 场景门安装新基线前仍可能收到旧帧，不能重新创建已清掉的目标。
			_room_round = 0
			_set_room_navigation(false)
			_room_motion.baseline(0, false, 0)
			_clear_room_people()
			if _room_state == "reconnecting":
				_room_auth.update_status("正在恢复原房间…")
		elif _room_state == "closed":
			_close_room_view()
			_room_retry = true
			_room_auth.update_status("房间已断开", true)
	elif kind == "error":
		var reason := str(header.get("message", ""))
		if reason.begins_with("MAP_REQUIRED:") and _room_gate.map_id in ["city", "tokyo_tower", "nyc", "sfgate"]:
			if _room_gate.recover_content():
				_room_map_waiting()
		elif _room_state == "closed" or _room_state == "connecting":
			_room_retry = true
			# 只显示可操作的退场原因，避免把平台错误、房间号等原文直接展示给玩家。
			_room_auth.connection_error(reason)


func _room_map_waiting() -> void:
	# 内容丢失时场景门已收回旧地图，主脚本不能再把它交给 HUD 或相机查询。
	if not is_instance_valid(level):
		level = null
	_switching = true
	_set_room_navigation(false)
	_room_auth.update_status("正在重新校验地图内容…")
	level_ui.set_loading("正在重新校验地图内容")
	# 同席补包必须保留重连挡板，界面不能提供切换席位或绕开恢复的操作。
	if not _room_auth.blocking() and (_map_loading == null or _map_loading.failed or _map_loading.target != _room_gate.map_id):
		_show_map_loading(_room_gate.map_id, true, true)


## 联机大厅看得到别人走动和出招（room_hall.gd）
func _room_hall_open() -> void:
	if not is_instance_valid(_room_hall):
		_room_hall = (load("res://scripts/net_v2/room_hall.gd") as GDScript).new()
		_room_hall.name = "RoomHall"
		_room_hall.set("main", self)
		_room_hall.set("net", net)
		hub.add_child(_room_hall)
	_room_hall.call("baseline", _room_round)


func _install_room_view(authoritative_motion: bool) -> void:
	# 斗法场和试剑台只在本机，席位一直留在大厅，重连换轮不能把人拽回来。
	if _room_field and level != null and level == brawl_cache:
		return
	if _room_gate.map_id in ["city", "tokyo_tower", "nyc", "sfgate"]:
		var view := _room_gate.active_view()
		if is_instance_valid(level) and level == view:
			return
		var same_map := _level_id == _room_gate.map_id
		hub.call("set_active", false)
		hud.lobby = false
		level = view
		_level_id = _room_gate.map_id
		level.exit_requested.connect(_return_to_hall)
		level.call("activate_view", player, cam)
		if not same_map:
			player.force_ground()
			player.global_position = level.spawn_point()
			player.velocity = Vector3.ZERO
			player.face_now(level.spawn_yaw())
			cam.snap(level.spawn_yaw(), CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
		Quality.apply(level, self)
	else:
		var returned := not _level_id.is_empty()
		if _room_field and returned:
			_field_drop_level()
			_apply_combat_mode("hub")
		level = null
		_level_id = ""
		if returned:
			_place_in_hub(hub.call("return_point", _gate_from), _hub_yaw(_gate_from, 0.0))
	_set_room_navigation(false)


func _reveal_room(gate: Variant, revealing: int, view: Variant) -> void:
	if not _room_reveal_current(gate, revealing, view):
		return
	if not _level_id.is_empty():
		await _room_warm()
	elif not _pf10e_snap.is_empty():
		# 旧图在这一帧末尾才真正释放，等它走了再清，清掉的材质才不会又被它拿住
		await get_tree().process_frame
		if not _room_reveal_current(gate, revealing, view):
			return
		_pf10e_drop("联机地图")
	if not _room_reveal_current(gate, revealing, view):
		return
	level_ui.set_loading("")
	await _room_fade(0.0, 0.45)
	if not _room_reveal_current(gate, revealing, view):
		return
	_switching = false
	_set_room_navigation(_room_gate.can_input())


func _room_transition_failed(reason: String) -> void:
	# 取消或错版保留原授权场景，回滚过场和本轮本地视图，允许按原入口重试。
	_switching = false
	if is_instance_valid(level) and level.has_method("resume_exit"):
		level.call("resume_exit")
	level_ui.set_loading("")
	_room_fade(0.0, 0.3)
	_set_room_navigation(_room_gate.can_input())
	var note := "已取消加载" if reason == "cancelled" else "切图未完成，可重试：" + reason.left(80)
	var map_missing := not _level_id.is_empty() and not is_instance_valid(level)
	# 只为仍持有效原场景的预备失败提供重新进门。原席补包和重连继续走鉴权层，禁止另起一轮切图。
	if _map_loading != null and reason != "cancelled" and not map_missing and _room_gate.can_input() and not _room_auth.blocking():
		_map_loading.failure(reason)
		_room_auth.update_status("")
		return
	_hide_map_loading()
	if map_missing:
		_room_auth.update_status(note, true)
	else:
		_room_auth.transition_notice(note, _level_id.is_empty())


func _close_room_view() -> void:
	# 先关轮次再释放节点，防止旧连接的最后一次回调恢复输入。
	_room_round = 0
	if _room_field:
		if not _field_loading.is_empty():
			# 关卡正建到一半，协程还拿着它，等载完由 _field_enter 拆。
			_field_drop = true
			_set_room_navigation(false)
			return
		_field_drop_level()
	# 连接关闭后清理订阅，不能让上一张地图的重试按钮或鼠标捕获盖过重连界面。
	if _map_loading != null:
		_map_loading.hide()
		_hide_map_loading()
	_room_city_damage = null
	_set_room_navigation(false)
	_room_motion.baseline(0, false, 0)
	_switching = false
	_clear_room_people()
	level = null
	_level_id = ""
	# 失联后大厅可作为静止背景，但不开放门或本地玩法。
	if is_instance_valid(hub):
		_place_in_hub(hub.call("spawn_point"), 0.0)
	level_ui.set_loading("")
	_room_fade(0.0, 0.3)


func _sync_room_realm() -> void:
	if not is_instance_valid(player) or not RoomProfile.remote_ready():
		return
	var confirmed := RoomProfile.realm()
	# 局里刚突破、还没落盘时重连，账号给的是旧境界，不能把人降回去。
	if player.realm_idx < confirmed or (player.realm_idx > confirmed and not _field_playing()):
		player.set_realm(confirmed, false)
	# 场上换兵器以房间确认的为准：确认了才换手里那把，没答应就不动。
	var held := RoomProfile.weapon()
	if _room_combat.round_id > 0 and player.weapon != "" and held != "" and player.weapon != held:
		_room_drive.clear()
		player.set_weapon(held, false, true)
	if _room_field and not _room_armed:
		# 大厅建好时账号还没到，手里是默认的拳：每次入房只照账号换一回，之后以玩家手里的为准
		_room_armed = true
		if not is_instance_valid(level):
			player.init_weapon(held)


# 只有已接本人状态的战斗场景在原房恢复时多等一次。大厅、非战斗基线与正常进场不依赖私有战斗消息。
func _room_combat_recovered() -> bool:
	return _level_id not in ["city", "tokyo_tower", "sfgate"] or _room_combat.round_id <= 0 or _room_combat.raid_confirmed(_room_round)


func _add_quest_boot() -> void:
	quest_boot = (load("res://scripts/quest/qs_boot.gd") as GDScript).new()
	quest_boot.name = "QuestBoot"
	quest_boot.set("main", self)
	add_child(quest_boot)


## 联机的新手任务看账号里记的进度：大厅里能动、那份进度也到了才知道毕业没有。
func _try_quest_boot() -> void:
	if _room_field and _room_navigation and quest_boot == null and _level_id.is_empty() and RoomProfile.remote_ready() \
			and not RoomProfile.remote_notes().is_empty():
		_add_quest_boot()


## 能走能打。野外房里存档那边卡一下不该把人定住，买卖和结算仍要等账号核对好。
func _room_can_play() -> bool:
	return RoomProfile.remote_playable() if _room_field else RoomProfile.remote_ready()


func _set_room_navigation(enabled: bool) -> void:
	# 场景门只保证地图和传输就绪。原席新基线、本人档与过场缺一项，继续拦住输入。
	_room_auth.connection_state(_room_state)
	# 取消和揭幕都只能恢复已安装的基线，不能在断线回调和下一轮就绪之间放行。
	enabled = enabled and _room_state == "ready" and _room_round > 0 and not _switching
	if enabled and _room_auth.blocking():
		if _room_gate != null and _room_gate.can_input() and _room_can_play() and _room_combat_recovered():
			_room_auth.finish_recovery(_level_id.is_empty())
		enabled = not _room_auth.blocking()
	_room_navigation = enabled
	_room_motion.set_enabled(enabled)
	player.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	# 接管的只有导航。战斗控制器继续受原联机门禁约束。
	if touch != null:
		touch.room_navigation_ready = enabled
	if is_instance_valid(level) and level.has_method("set_navigation"):
		level.call("set_navigation", enabled)
	for control: Node in [player.melee, player.caster, player.air, player.kit, player.fajue, swords]:
		if is_instance_valid(control):
			# 招式在本机算时和单机一样常开，由角色自己的启停带着走。
			control.process_mode = Node.PROCESS_MODE_INHERIT if _room_field else Node.PROCESS_MODE_DISABLED
	_try_quest_boot()


func _clear_room_people() -> void:
	_room_stomp_phase = -1
	_room_grip_pose = ""
	# 同号换图、重连后不能沿用上次的出生号或正在等待的输入。
	_room_combat.clear()
	_room_drive.clear()
	# 切图失败与场景重建都要放开上轮挂在真实角色上的移动门。
	_room_motion.release_control()
	_room_motion.driven = false
	if is_instance_valid(player):
		player.room_pace = 1.0
		player.room_flash = Callable()
		player.room_rift = Callable()
		player.room_wind = Vector3.INF
	_room_hp = 0.0
	_room_ride_view.clear()
	_room_pets.clear()
	# 基线重建可能复用同一张图，先撤掉旧轮的驻阵和弹道。
	_clear_room_fajue()
	_room_actors = null
	_room_ride_sprint = 0.0
	_room_dragon = 0
	_room_hold = 0
	_room_hold_touch = false
	_room_hold_mouse = false
	if touch != null:
		touch.room_fruit = false
		# 离席时必须松开仍按着的升降，下一轮不能凭旧触点起步。
		touch.room_riding = false
		touch.room_inherit = ""
	_room_qi_left = 0.0
	_room_qi_wait = 0.0
	_room_j_device = 0
	player.room_charge = false
	RoomChargeFx.drop(_room_charge_fx)
	_room_charge_fx = null
	if is_instance_valid(_room_yin):
		_room_yin.call("abort")
	_room_yin = null
	_room_tap_key = KEY_NONE
	_room_peer_awake = {}
	_room_peer_lit = {}
	_room_peer_beam = {}
	if _room_awake:
		# 换图和重连后由新一轮的状态重新点亮，不留着旧的倒计时。
		_room_awake = false
		player.air.call("end_awaken")
	_room_people.clear()
	_room_targets.clear()
	if is_instance_valid(_room_badges):
		remove_child(_room_badges)
		_room_badges.queue_free()
	_room_badges = null


# PF-182：人一多，名牌满屏叠、旁人的大招一帧里全放。名牌限数限距，手机档旁人的招走特效闸。建标签层时定一次。
var _room_tag_rule := Vector2.ZERO    # 名牌最多几张 / 多远以内（0 = 不限）
var _room_tag_next := 0
var _room_fx_gated := false
var _room_beam_most := 0


func _room_crowd_rule() -> void:
	var off := PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	_room_tag_rule = Vector2.ZERO if off else Quality.value("name_tags", Vector2(16.0, 80.0) if Vfx.lite else Vector2.ZERO)
	_room_tag_next = 0
	# 原生包放得下，照旧来一个放一个，画面不变。
	_room_fx_gated = Vfx.lite and not off
	_room_beam_most = int(Quality.value("peer_beams", 4))


func _update_room_people(positions: PackedFloat32Array) -> void:
	if _room_field and not _in_hub():
		return      # 人在斗法场 / 试剑台：大厅里的人不画到这边来
	if not is_instance_valid(_room_badges):
		_room_crowd_rule()
		_room_badges = Node3D.new()
		_room_badges.name = "RoomMembers"
		add_child(_room_badges)
		_room_actors = RoomActors.new()
		_room_badges.add_child(_room_actors)
		if _level_id == "city" and is_instance_valid(level):
			_room_actors.use_pool(level.get_node_or_null("WarmMirrors") as Node3D)
	_room_actors.heartbeat()
	var combat := _room_combat.round_id > 0
	var authoritative := _room_motion.round_id > 0 or combat
	var anchor := Vector3.ZERO
	# 未接管的旧房间仍用原来的预览锚点；位置接管以后用同图的世界坐标。
	if not authoritative:
		anchor = level.spawn_point() if is_instance_valid(level) else hub.call("spawn_point")
	for i in range(0, positions.size(), 4):
		var id := int(positions[i])
		if id == _room_self or (combat and not _room_combat.known(id)):
			continue
		var offset := Vector3(positions[i + 1], positions[i + 2], positions[i + 3])
		if not offset.is_finite():
			continue
		var target := anchor + offset + Vector3.UP * 2.0
		var badge := _room_people.get(id) as Label3D
		var first := badge == null
		if first:
			# 授权战斗席按角色池区分怪物与道友，标签不加入旧战斗的目标组。
			# 涩谷标签已分帧预建，重连或超出预热量时才按需补建。
			badge = _room_actors.take_badge()
			badge.layers = 1      # 复用的标签可能是上一位被挤下去时关掉的
			if combat and _room_combat.monster(id):
				badge.text = "妖兽 %d" % id
				badge.modulate = Color("ffbc80")
			else:
				badge.text = "道友 %d" % id
			if not badge.is_inside_tree():
				if combat:
					badge.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				badge.font = font
				_room_badges.add_child(badge)
			_room_people[id] = badge
		if authoritative:
			_room_targets[id] = target
			if combat and id >= RoomCombat.PLAYERS:
				_room_actors.track(id, offset, _room_tick, _room_motion.wrap_period)
			if first:
				badge.global_position = RoomMotion.nearest(target, player.global_position, _room_motion.wrap_period)
		else:
			badge.position = target
	var now := Time.get_ticks_msec()
	if now < _room_tag_next:
		return
	_room_tag_next = now + 250
	_room_watch(_room_drive._id, now + 600)
	if _room_tag_rule.x > 0.0:
		RoomActors.rank_tags(_room_people, player.global_position, _room_actors, _room_tag_rule, _room_drive._id)


# 正在交手的：手上打着的那只怪，和几秒内跟本人互相打中、近处冲着本人出招的道友（room_actors.hold_full 记着到几时）。
func _room_facing(id: int) -> bool:
	return id == _room_drive._id or (is_instance_valid(_room_actors) and int(_room_actors._hold.get(id, 0)) > Time.get_ticks_msec())


# 正在交手的人，模型到这一刻为止每帧都摆，不随人多隔帧。hold_full 可能已经写了更晚的时刻，只往后延。
func _room_watch(id: int, until: int) -> void:
	var body: Variant = _room_actors._nodes.get(id) if is_instance_valid(_room_actors) else null
	if is_instance_valid(body) and body is RoomPeer:
		body.room_focus_until = maxi(int(body.room_focus_until), until)


# 传输就绪与场景可交互必须同时成立。弹窗、输入焦点和换图期间不缓存战斗按键。
func _room_combat_allowed() -> bool:
	# 唯有本人骑乘完成时可在受控中施法。仍不上报玩家脚点，不启动普通追身。
	# 传承带人走时同样只是位移归房间，出招、转向和跳闪键照常。
	return _server_room and (not player.room_forced or _room_combat.ride == "ready" or _room_combat.kit_drive) and _room_input_ready()


# 传承形态里的摇杆、疾行、跳和闪。只报按键，走多远、能不能跳全由房间定。
var _room_kit_jump := false
var _room_kit_flash := 0.0
var _room_kit_tap := false
var _room_kit_shift := -1.0
var _room_kit_forced := false

func _room_kit_steer(dt: float) -> void:
	if player.st != Player.St.AIR:
		return
	# 上行最多每秒十次，轻点要记到下一次真正发出去为止。
	if Input.is_action_just_pressed("jump"):
		_room_kit_jump = true
	var held := Input.is_action_pressed("sprint")
	# 接管前已经按着的疾行接着算，交还控制时再还给本机，中途不用重按。
	if not player.room_forced and _room_kit_forced and held and _room_kit_shift >= Player.SHIFT_TAP:
		player._shift_t = _room_kit_shift
		player._shift_used = true
	_room_kit_forced = player.room_forced
	if player.room_forced:
		if Input.is_action_just_pressed("sprint"):
			_room_kit_shift = 0.0
		elif _room_kit_shift >= 0.0:
			_room_kit_shift += dt
			if not held:
				# 短点是闪。先让房间认领，没认就等它交还控制后本机照常闪。
				if _room_kit_shift < Player.SHIFT_TAP:
					_room_kit_tap = _room_combat.melee_flash(_room_transport, -cam.look_basis().z)
				_room_kit_shift = -1.0
	else:
		_room_kit_shift = player._shift_t if held else -1.0
		if _room_kit_flash > 0.0:
			_room_kit_flash = 0.0
			# 刚穿过门还有一小段冷却，和单机一样先记进缓冲。
			_room_rift_free = true
			player.request_blink()
			_room_rift_free = false
	_room_kit_flash = maxf(_room_kit_flash - dt, 0.0)
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var up := _room_kit_jump or Input.is_action_pressed("jump")
	if _room_combat.steer(_room_transport, stick, 1 if up else 0, player.sprinting() or held and _room_kit_shift >= Player.SHIFT_TAP, -cam.look_basis().z):
		_room_kit_jump = false


# 对拼与通用技能共享遮挡和账号门，另验本人受控和同代对手，不扩大通用施法条件。
func _room_input_ready() -> bool:
	return _server_room and _room_navigation and not _switching and _room_state == "ready" \
			and _room_combat.round_id > 0 and _room_combat.round_id == _room_round \
			and _room_gate != null and _room_gate.can_input() and _room_can_play() \
			and not get_tree().paused and get_viewport().gui_get_focus_owner() == null \
			and not level_ui.is_open() and not _level_bag_open()


# 传承的视线只在起手发送，不能像英雄光束那样重报告诉房间转向，否则二段会被当成主动重按。
func _room_inherit_press(e: InputEvent, key: Key, skill: int, attack: bool) -> bool:
	if skill <= 0:
		return false
	# 落地后形态还在，原版按招会自己腾空。
	if not _room_enter_attack():
		return false
	var id := _room_combat.active_inherit
	var dir := -cam.look_basis().z
	var sample := 0
	if attack:
		# 只在本席驭龙控制已确认时让攻键等待松手，避免误用人形的拳剑预测。
		if id not in ["leishen_zeus", "lihuo_hulu"] and not (id == "hualong" and _room_combat.ride == "ready"):
			return _room_combat.attack(_room_transport, skill, dir)
		sample = _room_combat.hold_attack(_room_transport, id, skill, dir)
	elif skill in RoomCombat.HOLDS:
		sample = _room_combat.hold(_room_transport, skill, dir)
	else:
		return _room_combat.cast(_room_transport, skill, dir)
	if sample <= 0:
		return false
	_room_hold = sample
	_room_hold_key = key
	_room_hold_touch = e is InputEventAction
	_room_hold_mouse = e is InputEventMouseButton
	_room_hold_skill = skill
	return true


# 正式房三个兵器全等级都是英雄档，按原版 player_melee 先转空战。法诀 J 在调用前分走，V 不借此起飞。
func _room_enter_attack() -> bool:
	if player.st == Player.St.AIR:
		return true
	if _room_hold != 0 or not _room_combat.known(_room_self) \
			or _room_combat.self_id != _room_self or _room_combat.phase != RoomCombat.Phase.IDLE:
		return false
	return _room_motion.combat_enter(_room_round, _room_transport, player)


# 只在本席可控且真实推杆时申请，先读同轮目标与有效期，再让玩家预演。未到回执仍是普通空战加速。
func _room_wind() -> void:
	player.room_wind = Vector3.INF
	if not player.sprinting() or player.st != Player.St.AIR or player.room_forced or _room_drive.active() or player.is_dashing() \
			or _room_hold > 0 or _room_combat.active_inherit != "" or Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() <= 0.3:
		return
	_room_combat.wind_view(_room_transport, -cam.look_basis().z)
	var id := _room_combat.wind_id
	if id < RoomCombat.PLAYERS or _room_combat.render_tick >= _room_combat.wind_until or not _room_combat.matches_birth(id, _room_combat.wind_birth):
		return
	var foe := _room_foe(id)
	if not foe.is_empty():
		player.room_wind = foe[0]
		player.room_gap = float(foe[1])


var _room_rift := 0      # 问过房间还没回话的按闪次数，连点两下时第一下穿门、第二下可能没认
var _room_rift_free := false      # 房间没认，这一下放行普通闪现

func _room_rift_press() -> bool:
	if _room_rift_free or _room_combat.active_inherit != "xukong_sheshi" or player.room_forced or player.st != Player.St.AIR \
			or player.dash_n < 1.0 or not _room_combat_allowed():
		return false
	var c := player.center()
	for n: Node in get_tree().get_nodes_in_group("xs21_rift"):
		if is_instance_valid(n) and n is Node3D and str(n.get("role")) == "in" and n.call("is_open") and c.distance_to((n as Node3D).global_position) <= 3.0:
			if not _room_combat.melee_flash(_room_transport, -cam.look_basis().z, true):
				return false
			_room_rift += 1
			return true
	return false


func _room_flash_press() -> bool:
	return _room_combat_allowed() and _room_hold == 0 and player.st == Player.St.AIR \
			and _room_combat.melee_flash(_room_transport, -cam.look_basis().z)


# 抡摔期间本席受控，仍须推进当前显示步，但只用来报甩向。
# 只有明确属于本席当轮轨道的回执能放行，普通受控时仍禁止施法。
func _room_grip_ready() -> bool:
	return player.room_forced and _room_combat.grip_start >= 0 and _room_combat.grip_start == _room_motion._force_start and player.st == Player.St.AIR and _room_combat.ride == "" and _room_input_ready() and _room_combat.known(_room_self) and _room_combat.raid_confirmed(_room_round)


func _room_grip_state() -> void:
	var pose := ""
	if player.room_forced and _room_combat.grip_start == _room_motion._force_start:
		if _room_combat.toss_phase >= 0:
			pose = ["f_grab", "f_hold", "f_sm"][_room_combat.toss_phase]
	if pose == _room_grip_pose:
		return
	_room_grip_pose = pose
	if pose != "":
		player.air.rig.play(pose)
	elif not player.room_forced and player.st == Player.St.AIR:
		player.air.rig.play("f_idle")


func _room_brawl_view() -> Node:
	if not player.room_forced or _level_id != "city" or not _room_input_ready() or not is_instance_valid(level) or _room_combat.ride != "" \
			or not _room_combat.known(_room_self) or not _room_combat.raid_confirmed(_room_round) or player.st != Player.St.AIR:
		return null
	var view := level.get("_raid_view") as Node
	if is_instance_valid(view) and view.call("brawl_ready", _room_round, _room_combat, _room_motion._force_start):
		return view
	return null


func _room_brawl_press(e: InputEvent) -> bool:
	var view := _room_brawl_view()
	if not is_instance_valid(view) or not view.call("brawl_input", e, _room_round, _room_combat, _room_motion._force_start,
			_touch, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		return false
	var weapon := RoomProfile.weapon()
	if weapon not in ["fist", "sword"]:
		return false
	# 不进入普通连段缓冲、不本地起招。传输层可能延后采样，服务端还要核验按下时看到的步号。
	return _room_combat.brawl_press(_room_transport, RoomCombat.ATTACK_SWORD if weapon == "sword" else RoomCombat.ATTACK_FIST, -cam.look_basis().z)


# 地面上按技能、变身，原版会自己腾空再放。房间要先认到空战姿态，按键先记着，认到了再补放。
var _room_lift: InputEvent
var _room_lift_t := 0.0
var _room_lift_up := false

func _room_lift_press(e: InputEvent) -> bool:
	if not _room_enter_attack():
		return false
	_room_lift = e
	_room_lift_t = 0.8
	_room_lift_up = false
	return true


func _room_lift_step(dt: float) -> void:
	if _room_lift == null:
		return
	_room_lift_t -= dt
	if _room_lift_t <= 0.0 or player.st != Player.St.AIR or not _room_combat_allowed():
		_room_lift = null
		return
	if _room_motion.entering_air:
		return
	var e := _room_lift
	_room_lift = null
	var ok := _room_combat_input(e)
	if not ok:
		_room_lift = e
	elif _room_lift_up and _room_hold != 0:
		_room_hold_end()


func _room_combat_input(e: InputEvent) -> bool:
	# 腾空途中就松手的，补放后当场松开，按短点算。
	if _room_lift != null and not e.is_pressed() and (e is InputEventKey and _room_lift is InputEventKey and e.physical_keycode == _room_lift.physical_keycode \
			or e is InputEventAction and _room_lift is InputEventAction and e.action == _room_lift.action):
		_room_lift_up = true
		return true
	if not e.is_pressed() and not e.is_echo() and _room_j_device != 0:
		if _room_j_device == 1 and e is InputEventKey and (e.physical_keycode == KEY_J or e.keycode == KEY_J) \
				or _room_j_device == 2 and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT \
				or _room_j_device == 3 and e is InputEventAction and e.action == &"room_attack":
			_room_j_device = 0
	if _room_hold != 0 and _room_hold_mouse and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.is_pressed():
		return _room_hold_end()
	if _room_hold != 0 and not _room_hold_touch and not _room_hold_mouse and e is InputEventKey and not e.is_pressed() and (e.physical_keycode == _room_hold_key or e.keycode == _room_hold_key):
		return _room_hold_end()
	if e is InputEventAction and not e.is_pressed():
		# 触屏松手。断线、弹窗时触屏层也会补发一次松开，没按着就当没事。
		if not _room_hold_touch or ROOM_TOUCH.get(String((e as InputEventAction).action), KEY_NONE) != _room_hold_key:
			return false
		_room_hold_touch = false
		return _room_hold_end()
	# 使用独立按住键，不覆盖拳的 E；抬键必须匹配同一轮、同一采样。
	if e is InputEventKey and not e.is_echo() and (e.physical_keycode == KEY_H or e.keycode == KEY_H):
		if not e.is_pressed():
			var sample := _room_dragon
			_room_dragon = 0
			return _room_combat.release_hold(_room_round, sample)
		if _room_combat_allowed() and RoomProfile.remote_inherit().get("bound") == "hualong":
			var dragon_e := RoomCombat.DRAGON_E
			if _room_combat.ride == "ready":
				dragon_e = RoomCombat.inherit_skill("hualong", 0, true, RoomInherit.aw("hualong"), true)
			_room_dragon = _room_combat.hold(_room_transport, dragon_e, -cam.cam.global_basis.z)
			return _room_dragon > 0
	if _server_room and player.room_forced and _room_combat.ride == "" and not _room_combat.kit_drive and e.is_pressed() and not e.is_echo():
		return _room_brawl_press(e)
	if not e.is_pressed() or e.is_echo() or not _room_combat_allowed():
		return false
	var key := KEY_NONE
	var mouse := MOUSE_BUTTON_NONE
	if e is InputEventAction:
		# 触屏的「攻」「觉」、四个技能键和「换」，见 touch_controls._fire。
		var act := String((e as InputEventAction).action)
		if act.begins_with("room_weapon_"):
			return _room_weapon(act.trim_prefix("room_weapon_"))
		if not ROOM_TOUCH.has(act):
			return false
		key = ROOM_TOUCH[act]
	elif e is InputEventKey:
		if e.alt_pressed or e.ctrl_pressed or e.meta_pressed:
			return false
		key = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
	elif e is InputEventMouseButton and not _touch:
		mouse = e.button_index
	else:
		return false
	if key in [KEY_1, KEY_2, KEY_3]:
		return _room_weapon(str(RoomHeroes.weapon_ids()[key - KEY_1]))
	if key == KEY_TAB:
		var open := player.weapons_open()
		return open.size() > 1 and _room_weapon(str(open[(open.find(RoomProfile.weapon()) + 1) % open.size()]))
	var weapon := RoomProfile.weapon()
	var id := _room_combat.active_inherit
	if key == KEY_X:
		# X 只请求变身。没有本轮服务器能力时不试发新编号，不提前触发单机果实脚本。
		if RoomProfile.has_remote_inherit() and player.st != Player.St.AIR:
			return _room_lift_press(e)
		if RoomProfile.has_remote_inherit():
			return _room_combat.transform(_room_transport, RoomInherit.bound_id(), -cam.look_basis().z)
		return false
	if ROOM_SLOTS.has(key) and player.st != Player.St.AIR and (id != "" or weapon in ["fist", "sword"]):
		return _room_lift_press(e)
	# X 成功或旧 H 起手后使用同一人形槽位，不能再误发拳剑技能。
	if id != "":
		if not RoomProfile.has_remote_inherit() or RoomInherit.bound_id() != id:
			return false
		if ROOM_SLOTS.has(key):
			var slot: int = ROOM_SLOTS[key]
			if not RoomInherit.skill_unlocked(id, slot):
				return false
			return _room_inherit_press(e, key, RoomCombat.inherit_skill(id, slot, _room_awake, RoomInherit.aw(id), _room_combat.ride == "ready"), false)
		if key == KEY_J or mouse == MOUSE_BUTTON_LEFT:
			if mouse == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				return false
			return _room_inherit_press(e, KEY_J, RoomCombat.ATTACK_SWORD if weapon == "sword" else RoomCombat.ATTACK_FIST, true)
	# 觉醒：槽满了点一下，槽没满按了不发。地上先腾空再补这一下，和技能键一样。
	if key == KEY_V:
		if not player.air.awaken_ready():
			return false
		if player.st != Player.St.AIR:
			return _room_lift_press(e)
	if weapon in ["fist", "sword"] and (key in [KEY_J, KEY_V] or mouse == MOUSE_BUTTON_LEFT):
		if mouse == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return false      # 这一下是用来抓鼠标的
		if key != KEY_V and not _room_enter_attack():
			return false
		if key != KEY_V:
			_room_j_device = 3 if e is InputEventAction else (2 if mouse == MOUSE_BUTTON_LEFT else 1)
		_room_tap(KEY_V if key == KEY_V else KEY_J)
		return true
	if weapon == "fist" and key in [KEY_E, KEY_Z, KEY_Q, KEY_R]:
		# 只报按了哪颗键。觉醒中放出来的是哪一招看回执，音爆冲撞这种一次放完的招回执一到就不再算按住。
		# 按着持续招时要先松手才能换下一招。
		var skill: int = {KEY_E: RoomCombat.HEAT, KEY_Z: RoomCombat.BLITZ, KEY_Q: RoomCombat.BREATH, KEY_R: RoomCombat.CLAP}[key]
		if skill in [RoomCombat.BLITZ, RoomCombat.CLAP]:
			return _room_combat.cast(_room_transport, skill, _room_aim(RoomRiyao.BLZ_R))
		var sample := _room_combat.hold(_room_transport, skill, _room_aim(_room_hold_reach(skill)))
		if sample <= 0:
			return false
		_room_hold = sample
		_room_hold_key = key
		_room_hold_touch = e is InputEventAction
		_room_hold_skill = skill
		_room_hold_t = 0.0
		_room_aim_t = RoomRiyao.NET_GAP
		return true
	if weapon == "sword" and key in [KEY_E, KEY_Z, KEY_Q, KEY_R]:
		# 同样只报按了哪颗键。目标由房间取，这里只给看的方向。
		if key == KEY_E:
			_room_hold_touch = e is InputEventAction
			if not _room_qi_press() and _room_qi_left > 0.0:
				_room_qi_wait = ROOM_QI_WAIT
			return true
		return _room_combat.cast(_room_transport, {KEY_Z: RoomCombat.SHIELD, KEY_Q: RoomCombat.DROP, KEY_R: RoomCombat.SEA}[key], -cam.look_basis().z)
	if weapon == "fajue" and (key in [KEY_J, KEY_L] or mouse in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]):
		# 诀链放到哪一位由房间下发，这里照着报，冷却和灵力也由房间核。
		# 移形会把人带走，房间只在空中放行，站在地上先腾空再放。
		if player.st != Player.St.AIR and "blink" in (RoomProfile.remote_fajue().get("chain", []) as Array):
			return _room_lift_press(e)
		return _room_combat.fajue_cast(_room_transport, -cam.cam.global_basis.z)
	return false


# 换兵器先问房间：觉醒、终结技、变身里换不了，规矩和 player.swap_block 一样由房间再核一遍。
# 别的存档请求还在路上时先记着，等它回来再发，不把这一下按键丢掉。
var _room_weapon_want := ""
var _room_weapon_t := 0.0

func _room_weapon(id: String) -> bool:
	_room_weapon_want = id
	_room_weapon_t = 2.0
	_room_weapon_step(0.0)
	return true


func _room_weapon_step(dt: float) -> void:
	if _room_weapon_want == "":
		return
	_room_weapon_t -= dt
	var actions := RoomProfile.remote_actions()
	if _room_weapon_t <= 0.0 or not player.weapon_open(_room_weapon_want) or player.swap_block() != "":
		_room_weapon_want = ""
	elif actions != null and actions.is_ready() and not actions.busy():
		RoomProfile.set_weapon(_room_weapon_want)
		_room_weapon_want = ""


# ---------- 出手走位 ----------

# 这只怪在自己出手那一包被处理时大概在哪：[胸口位置, 出手间距]。看不见、死了的返回空。
# 巨像、渊瞳、烛阴由部位球挨打，实体根在脚底或体心，不能拿来当出手目标。部位只给走位用，伤害仍由房间判。
const ROOM_PART := 100000
var _room_parts: Array[Node3D] = []

func _room_part(id: int) -> Array:
	var p: Node3D = _room_parts[id - ROOM_PART] if id - ROOM_PART < _room_parts.size() and is_instance_valid(_room_parts[id - ROOM_PART]) else null
	if p == null or bool(p.get("broken")):
		return []
	var host := p.get("host") as Node3D
	if host == null or not is_instance_valid(host) or not host.is_visible_in_tree() or float(host.get("hp")) <= 0.0:
		return []
	host.call("_place_parts")
	return [RoomMotion.nearest(p.global_position, player.global_position, _room_motion.wrap_period), 1.4 + float(p.get("body_r"))]


func _room_foe(id: int) -> Array:
	if id >= ROOM_PART:
		return _room_part(id)
	var badge := _room_people.get(id) as Label3D
	if not _room_combat.monster(id) or not is_instance_valid(badge) or not badge.is_visible_in_tree() \
			or not is_instance_valid(_room_actors) or not _room_targets.has(id) \
			or _room_actors._models.get(id, {}).get("kind", "aid") == "aid":      # 首领木偶和助战修士不是出手目标
		return []
	return _room_actors.seen(id, (_room_targets[id] as Vector3) - Vector3.UP * 2.0, _room_tick, _room_motion.lead(),
			player.global_position, _room_motion.wrap_period)


# 和房间同一个挑法：够得着的里头最近的一只，没有怪才打首领离得最近的部位。
# current 是正在打的那个，给一米五的优先，近处有两个时不会一拳换一个。
func _room_pick(reach: float, current := -1) -> int:
	var best := reach
	var out := -1
	var c := player.center()
	for id: int in _room_people:
		var row := _room_foe(id)
		if row.is_empty():
			continue
		var d := (row[0] as Vector3).distance_to(c)
		if d > reach:
			continue
		if id == current:
			d -= 1.5
		if d < best:
			best = d
			out = id
	if out >= 0:
		return out
	_room_parts.clear()
	best = INF
	for host: Node in get_tree().get_nodes_in_group("room_boss"):
		for p: Node3D in (host.get("parts") as Dictionary).values():
			_room_parts.append(p)
			var row := _room_part(ROOM_PART + _room_parts.size() - 1)
			if row.is_empty():
				continue
			var d := (row[0] as Vector3).distance_to(c)
			var gap := d - float(p.get("body_r")) - (1.5 if ROOM_PART + _room_parts.size() - 1 == current else 0.0)
			if gap < best and d <= reach + float(p.get("body_r")):
				best = gap
				out = ROOM_PART + _room_parts.size() - 1
	return out


func _room_skill_slot(skill: int) -> int:
	return (skill - 1) % 8 if skill >= RoomCombat.HEAT and skill <= RoomCombat.GATE else -1


# 冷却画在原来的技能框和触屏键上。房间才是准的，这里只管看，顺便不为冷却中的招抢先走位。
func _room_cooldown(skill: int, ratio := 1.0) -> void:
	var slot := _room_skill_slot(skill)
	if slot < 0 or not is_instance_valid(player.kit) or not player.kit.has_method("_cd_full"):
		return
	var aw := slot >= 4
	var cds: Variant = player.kit.get("cds_aw" if aw else "cds")
	if cds is Array:
		cds[slot % 4] = float(player.kit.call("_cd_full", slot % 4, aw)) * ratio


# 起手包送出去的那一刻：单机会带着人走的招，本机立刻走起来。
func _room_sent(skill: int, direction: Vector3) -> void:
	if skill == RoomCombat.M1_FLASH or player.room_forced and skill in [RoomCombat.ATTACK_FIST, RoomCombat.ATTACK_SWORD]:
		return  # 对拼连点和闪键不预测普通攻击，不能在本地选择追身对象。
	# 已发送方向键仍跟随原第一段的预测入口，段位、命中与真实派生由服务器回执确定。
	var stick := ""
	var held := skill >= RoomCombat.M1_HOLD and skill < RoomCombat.M1_CHANGE
	if held:
		stick = RoomCombat.M1_DIRS[(skill - RoomCombat.M1_HOLD) % 5]
		skill = RoomCombat.ATTACK_SWORD if skill >= RoomCombat.M1_HOLD + 5 else RoomCombat.ATTACK_FIST
	if skill in RoomCombat.DIRECTION_KEYS:
		stick = RoomCombat.DIRECTION_KEYS[skill]
		skill = RoomCombat.ATTACK_FIST if skill in [RoomCombat.FIST_UP, RoomCombat.FIST_DOWN,
				RoomCombat.FIST_LEFT, RoomCombat.FIST_RIGHT] else RoomCombat.ATTACK_SWORD
	# 传承攻键借用现装备第一段编号。只有英雄自己的普攻才可在回执前预测贴身。
	if _room_combat.active_inherit != "" and skill in [RoomCombat.ATTACK_FIST, RoomCombat.ATTACK_SWORD]:
		return
	if player.st != Player.St.AIR:
		return
	_room_drive.facing = direction
	if skill == RoomCombat.ATTACK_FIST or skill == RoomCombat.ATTACK_SWORD:
		_room_motion.take_over()
		_room_drive.wait_melee = held and _room_hold > 0
		_room_drive.press(skill == RoomCombat.ATTACK_SWORD, _room_awake, stick)
		return
	var slot := _room_skill_slot(skill)
	if slot < 0 or not is_instance_valid(player.kit) or not player.kit.has_method("_cd_left"):
		return
	# 冷却没好的放不出来。手上那一拳还没打出去的，房间会先留着，等回执到了再走。
	if float(player.kit.call("_cd_left", slot % 4, _room_awake)) > 0.0 or _room_drive.winding():
		return
	_room_drive_go(skill + 4 if _room_awake and slot < 4 else skill)


# skill 是真正放出来的那一招。
func _room_drive_go(skill: int) -> void:
	_room_drive_seq = _room_combat.cast_seq
	match skill:
		RoomCombat.BLITZ:
			_room_motion.take_over()
			_room_drive.cast(RoomMotion.Drive.Kind.BLITZ)
		RoomCombat.BOOM:
			_room_motion.take_over()
			_room_drive.cast(RoomMotion.Drive.Kind.BOOM)
		RoomCombat.SUN:
			_room_motion.take_over()
			_room_drive.cast(RoomMotion.Drive.Kind.SUN)
		RoomCombat.HEAT, RoomCombat.BREATH, RoomCombat.RAY:
			_room_glide(skill)
		_:
			_room_drive.stop()


# 起手有了结果：没放出来的收住，原地出手的站住，没抢先走的补上。
# 起手送达之前可能已经抬键，仍按该次实际发送的动作计时，不能放完最低时长后继续滑行。
func _room_glide(skill: int, confirm := false) -> void:
	var move := "zy_ray" if skill == RoomCombat.RAY else ("zy_brth" if skill == RoomCombat.BREATH else "zy_heat")
	_room_drive.glide(move, RoomProfile.lv(), confirm)
	if _room_hold <= 0:
		_room_drive.release_glide()


func _room_drive_cast(event: Dictionary) -> void:
	var skill := int(event.get("skill", -1))
	var kind := _room_drive.kind
	if event.get("ok") != true:
		if int(event.get("castSeq", -1)) == _room_drive_seq and kind not in [RoomMotion.Drive.Kind.NONE, RoomMotion.Drive.Kind.RUSH, RoomMotion.Drive.Kind.COMBO]:
			_room_drive.stop()
		return
	if skill != RoomCombat.QI and skill != RoomCombat.QI_AWAKE:
		_room_cooldown(skill)
	match skill:
		RoomCombat.HEAT, RoomCombat.BREATH, RoomCombat.RAY:
			# 觉醒边界以本次回执为准。已经打断或换轮的旧回执不能再开启滑移。
			var seq := int(event.get("castSeq", -1))
			if seq == _room_drive_seq and kind == RoomMotion.Drive.Kind.GLIDE:
				_room_glide(skill, true)
			elif _room_hold > 0 and seq == _room_combat.cast_seq and _room_drive_seq != seq:
				_room_drive_go(skill)
		RoomCombat.BLITZ:
			if kind != RoomMotion.Drive.Kind.BLITZ:
				_room_drive_go(skill)
		RoomCombat.BOOM:
			if kind != RoomMotion.Drive.Kind.BOOM:
				_room_drive_go(skill)
		RoomCombat.SUN:
			if kind != RoomMotion.Drive.Kind.SUN:
				_room_drive_go(skill)
		RoomCombat.CLAP:
			_room_drive.still(float(player.air.call("_mv", "zy_clap").get("end", 0.7)))
		RoomCombat.FLURRY:
			_room_drive.still(float(player.air.call("_mv", "zy_flr").get("end", 1.6)))
		RoomCombat.DROP, RoomCombat.RIFT:
			_room_drive.still(float(player.air.call("_mv", "cg_lk").get("end", 0.5)))
		RoomCombat.GATE:
			_room_drive.still(float(player.air.call("_mv", "cg_tm").get("end", 4.9)))


# 一段普攻在本机打出来了，架势和刀光当场跟上，不等回执。
func _room_attack_open(_move: String, stage: int) -> void:
	if _move.begins_with("cg_cs_"):
		_room_pose(_move)
		_room_light(player.center(), _room_sword_dir(_room_sword_aim()), _move, _room_awake, _room_charge_k, _room_yin)
		_room_yin = null
		return
	# 冲刺攻击与方向派生使用独立近战动作，不能套用相同段号的剑阵或觉醒激波。
	# 反击同样是权威派生，不能在本地推进首段的下一拍。
	if _move.begins_with("fin_") or _move in ["ctr", "k_vc", "j1", "j2", "j3", "kj1", "kj2", "kj3", "d_up", "d_dn", "kd_up", "kd_dn", "d_fl", "kd_fl", "dash", "k_dash"]:
		_room_pose(_move)
		Sfx.play("whoosh_fist", -6.0)
		if _room_drive._branch.begins_with("sm_"):
			_room_smash_fx(_move.trim_prefix("fin_"), player.center(), _room_sword_dir(_room_sword_aim()), _room_awake, _room_charge_k, true)
			player.cam.add_trauma(0.45 + 0.2 * _room_charge_k)
		if _room_hold > 0 and _room_hold_skill != RoomCombat.M1_HOLD:
			_room_hold_end()
		return
	_room_attack_cast((RoomCombat.ATTACK_SWORD if RoomProfile.weapon() == "sword" else RoomCombat.ATTACK_FIST) + stage - 1 + (4 if _room_awake else 0))


# 只给准星和自己的画面用。起手记住等级，途中升级不能把正在放的光拉长。
var _room_beam_level := 1


func _room_beam_cap(skill: int, level: int) -> float:
	if skill == RoomCombat.BREATH:
		return RoomRiyao.BR_R
	var bounds: Array = RoomRiyao.RAY_R if skill == RoomCombat.RAY else RoomRiyao.HEAT_R
	return lerpf(float(bounds[0]), float(bounds[1]), float(clampi(level, 1, 90) - 1) / 89.0)


func _room_hold_reach(skill: int) -> float:
	if _room_hold <= 0:
		_room_beam_level = RoomProfile.lv()
	# 回执到之前同一颗热视线键可能会放出日冕射线。
	return _room_beam_cap(RoomCombat.RAY if skill == RoomCombat.HEAT and _room_awake else skill, _room_beam_level)


func _room_beam_length(cap: float, held: float) -> float:
	# 对齐起光后的推进，前摇不能算进光头已飞的时间。
	return minf(cap, 8.0 + RoomRiyao.BEAM_V * maxf(held, 0.0))


func _room_eye() -> Vector3:
	# 和 kit_zhenyue._eye 没有骨架时同一处，也是房间取的出光点。
	return player.center() + Vector3.UP * 0.74


# 剑气键：每按一下都是一次完整的按下与松手，状态里房间按新的一道算，状态外按起手算。
func _room_qi_press() -> bool:
	var sample := _room_combat.hold(_room_transport, RoomCombat.QI, -cam.look_basis().z)
	if sample <= 0:
		return false
	_room_hold = sample
	_room_hold_key = KEY_E
	_room_hold_skill = RoomCombat.QI
	_room_hold_t = 0.0
	_room_aim_t = ROOM_QI_AUTO
	_room_qi_wait = 0.0
	return true


# 房间会打谁：三十六米内离自己最近的怪。只给自己的画面定方向，打没打中看伤害回执。
func _room_sword_aim() -> Variant:
	var best := 36.0
	var at: Variant = null
	for id: int in _room_people:
		var badge := _room_people[id] as Label3D
		if not _room_combat.monster(id) or not is_instance_valid(badge) or not badge.is_visible_in_tree():
			continue
		var p := badge.global_position - Vector3.UP
		var d := p.distance_to(player.center())
		if d < best:
			best = d
			at = p
	return at


func _room_sword_dir(at: Variant) -> Vector3:
	var d: Vector3 = (at - player.center()) if at is Vector3 else -cam.look_basis().z * Vector3(1.0, 0.0, 1.0)
	return d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD


func _room_qi_wave() -> void:
	_room_qi_n += 1
	_room_qi_auto = ROOM_QI_AUTO
	_room_pose("cg_q" + str(_room_qi_n % 4 + 1))
	var d := _room_sword_dir(_room_sword_aim())
	# 滚转里依次是刀路角度、觉醒、每第四道大一号，编法见 kit_canghong3._qi_wave。
	var turn: float = [0.3, 2.75, -0.55, 3.6, 1.2, 2.1, -0.2, 3.3][_room_qi_n % 8]
	RoomHeroFx.play(ROOM_FX_QI, player.center() + d * 1.6, d, roundf(turn * 100.0) + 1000.0 + (10000.0 if _room_awake else 0.0)
			+ (100000.0 if _room_qi_n % 4 == 0 else 0.0) + RoomSkin.pack(RoomSkin.own_index(), true), Realm.line_color(player.realm))


# 起手被房间受理以后才画。剑盾绕着人，旁人也看得见。其余几招旁人没有朝向下行，先只画自己的。
func _room_sword_cast(event: Dictionary) -> void:
	var skill := int(event.get("skill", -1))
	var id := int(event.id)
	if event.get("ok") != true or skill < RoomCombat.QI or skill > RoomCombat.GATE or not player.is_inside_tree():
		return
	var own := id == _room_self
	var col := Realm.line_color(player.realm)
	if skill == RoomCombat.SHIELD or skill == RoomCombat.DOMAIN:
		var badge := _room_people.get(id) as Label3D
		if own or is_instance_valid(badge):
			RoomHeroFx.play(ROOM_FX_SHIELD, player.global_position if own else badge.global_position - Vector3.UP * 2.0, Vector3.UP,
					1.0 if skill == RoomCombat.DOMAIN else 0.0, col)
		return
	if not own:
		return
	var at: Variant = _room_sword_aim()
	var k := float(clampi(RoomProfile.lv(), 1, 90) - 1) / 89.0
	match skill:
		RoomCombat.QI, RoomCombat.QI_AWAKE:
			if _room_qi_left <= 0.0:
				_room_qi_left = lerpf(ROOM_QI_TIME[0], ROOM_QI_TIME[1], k) + (1.0 if skill == RoomCombat.QI_AWAKE else 0.0)
				_room_qi_n = 0
			_room_qi_wave()
		RoomCombat.DROP, RoomCombat.RIFT:
			var pos: Vector3 = at if at is Vector3 else player.center() + _room_sword_dir(null) * 12.0
			var ground := RoomHeroFx.floor_y(player, pos)
			RoomHeroFx.play(ROOM_FX_DROP, Vector3(pos.x, ground if pos.y - ground < 9.0 else pos.y - 1.2, pos.z), Vector3.UP,
					1.0 if skill == RoomCombat.RIFT else 0.0, col)
		RoomCombat.GATE:
			# 劈到身前十米那块地面，离地十四米以上算在空中劈。
			var fwd := _room_sword_dir(at)
			fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
			var c := player.center()
			var y := RoomHeroFx.floor_y(player, c + fwd * 10.0)
			RoomHeroFx.play(ROOM_FX_GATE, c, fwd, 1000.0 + (c.y - y if c.y - y < 14.0 else 6.0), col)      # 加 1000 = 自己放的
		RoomCombat.SEA:
			var far := 16.0 if not at is Vector3 else maxf(4.0, player.center().distance_to(at))
			var count := roundf(lerpf(40.0, 240.0, k) * (0.6 if Vfx.lite else 1.0))
			RoomHeroFx.play(ROOM_FX_SEA, player.global_position, _room_sword_dir(at), count + 1000.0 * floorf(far), col)


# 剑气状态和按住无关：松手以后状态照走，到点自己收势。本人陨落、离场或断线就不再画。
func _room_qi_step(dt: float) -> void:
	if _room_qi_wait > 0.0:
		_room_qi_wait -= dt
		if _room_combat.phase == RoomCombat.Phase.IDLE and _room_combat_allowed():
			_room_qi_press()
	if _room_qi_left <= 0.0:
		return
	if not _room_combat.known(_room_self) or RoomProfile.weapon() != "sword":
		_room_qi_left = 0.0
		return
	_room_qi_left -= dt
	if _room_qi_left <= 0.0:
		# 剑气从状态收掉那一刻起转冷却，平时和觉醒两版一起转。
		_room_cooldown(RoomCombat.QI)
		_room_cooldown(RoomCombat.QI_AWAKE)
		var d := _room_sword_dir(_room_sword_aim())
		RoomHeroFx.play(ROOM_FX_QI_END, player.center() + d * 1.6, d, (1.0 if _room_awake else 0.0) + RoomSkin.pack(RoomSkin.own_index(), true), Realm.line_color(player.realm))
		return
	if _room_hold > 0 and _room_hold_skill == RoomCombat.QI:
		_room_qi_auto -= dt
		if _room_qi_auto <= 0.0:
			_room_qi_wave()


# ---------- 普攻与觉醒 ----------

# 普攻和觉醒键：发送位空着就发，占着就留一小会儿。段位、命中和觉醒能不能成都等房间。
func _room_tap(key: int) -> void:
	_room_tap_key = key
	_room_tap_stick = str(player.air.call("_stick_dir")) if key == KEY_J and player.st == Player.St.AIR else ""
	# 与 _next_id 同帧取左右，回执到达时玩家可能已松开摇杆。
	if _room_tap_stick == "side":
		_room_tap_stick = "right" if Input.get_axis("move_left", "move_right") >= 0.0 else "left"
	# 切态时额外等一次真实位置处理回执，正常空战仍使用原按键窗口。
	_room_tap_t = ROOM_TAP_WAIT * (2.0 if key == KEY_J and _room_motion.entering_air else 1.0)
	if key == KEY_V and _room_hold > 0:
		# 觉醒会断掉手上的光。先把松手送出去，不然迟到的朝向会被当成觉醒后的新按键。
		_room_tap_t = ROOM_TAP_WAIT * 2.0
		_room_hold_end()
	if key == KEY_J and not _room_combat.has_melee:
		_room_tap_t += ROOM_HOLD_WAIT      # 只有还按着才等，松了手下一帧就当点按发出去
	_room_tap_send()


func _room_tap_send() -> void:
	# 输入取上一份战斗快照。发出移动不等于房间已记下转空姿态，等处理号跨过这一笔再交普攻。
	if _room_tap_key == KEY_J:
		if player.st != Player.St.AIR:
			_room_tap_key = KEY_NONE
			return
		if _room_motion.entering_air:
			return
	var dir := -cam.look_basis().z
	var sent := false
	if _room_tap_key == KEY_V:
		sent = _room_combat.cast(_room_transport, RoomCombat.AWAKEN, dir)
	else:
		var skill := RoomCombat.ATTACK_SWORD if RoomProfile.weapon() == "sword" else RoomCombat.ATTACK_FIST
		# 攻键还按着：占一个等松手的发送位，点按还是蓄力由房间按松手的时刻分。替换攻键、已经松开的走普通点按。
		if _room_j_device != 0 and _room_hold == 0 and _room_combat.has_melee \
				and _room_combat.active_inherit == "" and _room_combat.ride == "":
			var sample := _room_combat.melee_press(_room_transport, skill, dir, _room_tap_stick)
			if sample > 0:
				_room_hold = sample
				_room_hold_skill = RoomCombat.M1_HOLD
				_room_hold_key = KEY_J
				_room_hold_mouse = _room_j_device == 2
				_room_hold_touch = _room_j_device == 3
				sent = true
		elif _room_j_device != 0 and _room_hold == 0 and not _room_combat.has_melee \
				and _room_combat.charging == 0 and _room_tap_t > ROOM_TAP_WAIT - 0.1 \
				and _room_combat.active_inherit == "" and _room_combat.ride == "":
			return      # 刚被震开、刚换图，「能按住」这一位约 0.2 秒报一次，按着就等它一下，不然这一按成了点按，蓄不起来
		else:
			sent = _room_combat.attack(_room_transport, skill, dir, _room_tap_stick)
	if sent:
		_room_tap_key = KEY_NONE


func _room_tap_step(dt: float) -> void:
	if _room_pose_t > 0.0:
		_room_pose_t -= dt
		if _room_pose_t <= 0.0:
			player.air.rig.play("f_idle")
	_room_weapon_step(dt)
	_room_lift_step(dt)
	_room_tail_step(dt)
	if _room_tap_key == KEY_NONE:
		return
	_room_tap_t -= dt
	if _room_tap_t <= 0.0 or not _room_combat_allowed():
		_room_tap_key = KEY_NONE
	else:
		_room_tap_send()


# 摆一招的架势。招式状态机留在房间，这里只播姿势，不进 air_melee 的出招流程，免得在本地判伤害和拆楼。
func _room_pose(move: String) -> Dictionary:
	# 终结只从本武器重击表读取姿势，不能再走单机重击、结算或派生。
	var row: Dictionary = player.air.SMASH[move.trim_prefix("fin_")] if move.begins_with("fin_") else player.air.call("_mv", move)
	if row.is_empty() or player.st != Player.St.AIR:
		return row
	player.air.set("_engage", 2.0)
	player.air.rig.play(str(row.get("seq", "f_idle")))
	_room_pose_t = float(row.get("end", 0.5))
	return row


# 一段普攻真正打出来了。旁人没有朝向下行，先只画自己的。
func _room_attack_cast(skill: int) -> void:
	var n := skill - RoomCombat.ATTACK_FIST
	var sword := n >= 8
	var aw := (n & 4) != 0
	var stage := (n & 3) + 1
	_room_pose(("ca" if aw else "cg") + str(stage) if sword else ("za" if aw else "zy") + str(stage))
	if _room_hold > 0 and _room_hold_skill != RoomCombat.M1_HOLD:
		_room_hold_end()      # 吐息接刺拳：房间已经把吐息收了
	var at: Variant = _room_sword_aim()
	_room_attack_fx(skill, player.center(), _room_sword_dir(at), clampf(player.center().distance_to(at), 0.0, 60.0) if at is Vector3 else 0.0,
			RoomSkin.pack(RoomSkin.own_index(), true))


# now = 当场放：本人的招、冲着本人来的招、正在打的那个人的招。其余的在手机档过特效闸，远的、镜头后的、挤着的少放，放不下的排到后面几帧。
func _room_peer_fx(now: bool, kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	if now or not _room_fx_gated:
		RoomHeroFx.play(kind, pos, dir, roll, col)
	else:
		RoomHeroFx.remote(kind, pos, dir, roll, col)


# 旁人这一招从 from 打到 to，会不会碰到本人。留的余量比各招的半径宽，宁可多放。
# tall = 落点类和开天门：只报了平面朝向，人在天上、地下一样挨打，所以高低不算偏，只看平面偏多少、离出招的人够不够近。
func _room_sight_hot(id: int, from: Vector3, to: Vector3, wide: float, tall := false) -> bool:
	if not _room_fx_gated:
		return true
	var me := player.center()
	if not _room_facing(id):
		var at := Vector3(me.x, from.y, me.z) if tall else me
		if Geometry3D.get_closest_point_to_segment(at, from, to).distance_to(at) > wide or me.distance_to(from) > from.distance_to(to) + wide:
			return false
	_room_watch(id, Time.get_ticks_msec() + 800)
	return true


## 旁人用的是哪一套剑光（房间下发的外观），拼进画面号
func _room_peer_skin(id: int) -> float:
	return RoomSkin.pack(RoomSkin.index(_room_actors.blade_look(id)), false) if is_instance_valid(_room_actors) else 0.0


func _room_attack_fx(skill: int, c: Vector3, d: Vector3, far: float, look: float, now := true) -> void:
	var n := skill - RoomCombat.ATTACK_FIST
	var sword := n >= 8
	var aw := (n & 4) != 0
	var stage := (n & 3) + 1
	var col := Realm.line_color(player.realm)
	if sword:
		# 滚转里依次是段数、觉醒、贴不贴地、离对手几分米，编法见 cg_m1.gd 的 FX_M1。
		if far <= 0.0:
			far = 9.0 if stage == 3 else 2.2
		var tip := c + d * far
		var low := tip.y - 1.0 - RoomHeroFx.floor_y(player, tip) < 3.6
		_room_peer_fx(now, ROOM_FX_M1, c, d, float(stage + (10 if aw else 0) + (100 if low else 0) + 1000 * int(far * 10.0)) + look, col)
		return
	Sfx.play("whoosh_fist", -6.0 if stage == 4 else -9.0, (0.85 if stage == 4 else 1.1) + 0.05 * float(stage - 1))
	if aw or stage == 4:
		# 锥形激波的大小取自 kit_zhenyue.on_move_fx。
		_room_peer_fx(now, RoomRiyao.FX_PUNCH, c + d * 1.5, d, (170.0 if stage == 4 else 85.0) if aw else 100.0, RoomRiyao.GOLD)


# 拳的觉醒三招和拍掌，画面号和编法见 kit_zhenyue.remote_fx。按住的光和寒气由 _room_hold_fx 画。
func _room_fist_cast(event: Dictionary) -> void:
	var skill := int(event.get("skill", -1))
	if int(event.id) != _room_self or not player.is_inside_tree():
		return
	if _room_tail != 0 and int(event.get("castSeq", -1)) == _room_tail_seq:
		# 点按常在回执前就松手，被拒就收光，觉醒换了招就换成那一招。
		if event.get("ok") != true or not ROOM_BEAM.has(skill):
			_room_tail_stop()
		else:
			_room_tail = skill
	if event.get("ok") != true:
		return
	# 出招的架势。超速连打一拳一拳摆，剑气一道一道摆，都不在这里。
	if skill >= RoomCombat.HEAT and skill <= RoomCombat.GATE and skill not in [RoomCombat.BLITZ, RoomCombat.QI, RoomCombat.QI_AWAKE] and ROOM_MOVES[skill - 1] != "":
		_room_pose(ROOM_MOVES[skill - 1])
		if ROOM_BEAM.has(skill) and _room_hold <= 0 and _room_tail == 0:
			_room_beam_rest()
	var at: Variant = _room_sword_aim()
	var d := _room_sword_dir(at)
	var c := player.center()
	match skill:
		RoomCombat.CLAP:
			get_tree().create_timer(float(player.air.call("_mv", "zy_clap").get("hit", 0.3)), false).timeout.connect(_room_clap_fx)
		RoomCombat.FLURRY:
			RoomRiyao.remote_fx(RoomRiyao.FX_FLURRY, c, d, 0.0, RoomRiyao.GOLD)
		RoomCombat.BOOM:
			var far: float = clampf(c.distance_to(at), 4.0, RoomRiyao.BOOM_R + 4.0) if at is Vector3 and c.distance_to(at) <= RoomRiyao.BOOM_R + 1.5 else 16.0
			RoomRiyao.remote_fx(RoomRiyao.FX_BOOM, c, d, far, RoomRiyao.GOLD)
		RoomCombat.SUN:
			var aim: Vector3 = at if at is Vector3 else c + Vector3(d.x, 0.0, d.z).normalized() * 14.0
			var g := RoomHeroFx.floor_y(player, aim)
			RoomRiyao.remote_fx(RoomRiyao.FX_SUN, c, Vector3(aim.x, g if aim.y - g < 12.0 else aim.y - 1.0, aim.z) - c, 24.0, RoomRiyao.GOLD)


# 双掌合上那一下，和单机同样的高低两种。
func _room_clap_fx() -> void:
	if not player.is_inside_tree() or player.st != Player.St.AIR or player.room_forced or not _room_combat.known(_room_self):
		return
	var d := _room_sword_dir(_room_sword_aim())
	var flat := Vector3(d.x, 0.0, d.z).normalized()
	var c := player.center()
	RoomRiyao.remote_fx(RoomRiyao.FX_CLAP, c + flat * 0.75 + Vector3.UP * 0.25, flat, player.global_position.y - RoomHeroFx.floor_y(player, c), RoomRiyao.GOLD)
	player.cam.slam(1.0)


func _room_blitz_fx(d: Vector3) -> void:
	RoomRiyao.remote_fx(RoomRiyao.FX_STRIKE, player.center() + d * 1.3, d, 0.0, RoomRiyao.GOLD)
	Sfx.play("whoosh_fist", -3.0, randf_range(1.05, 1.3))


# 旁人出招：房间只报方位，画面用自己那一套，人按标签位置算。编法见服务端 shared/combat_event.ts 的 packSight。
const ROOM_FAR := [RoomCombat.BOOM, RoomCombat.SUN, RoomCombat.DROP, RoomCombat.SEA, RoomCombat.RIFT]
const RoomHeroes := preload("res://scripts/hero_defs.gd")
const RoomUnlocks := preload("res://scripts/unlocks.gd")
# 各招摆哪个架势，前八个是拳，后八个是剑。空着的不摆。
const ROOM_MOVES := ["zy_heat", "zy_blz", "zy_brth", "zy_clap", "zy_ray", "zy_flr", "zy_zhuang", "zy_sun",
		"cg_q1", "", "cg_lk", "cg_sea", "cg_q1", "", "cg_tl", "cg_tm"]
var _room_peer_beam := {}             # 正放着光的旁人：实体号 → [从哪一毫秒起, 上次收到是哪一毫秒]


# 只有同代次的旁观空事件能带光长。收招仍发零申报，必须交给特效及时停光。
func _room_beam_valid(skill: int, beam: int, over: bool) -> bool:
	if over:
		return beam == 0
	if beam < 0x80000000 or beam > 0xffffffff:
		return false
	var ms := (beam >> 16) & 32767
	var cm := beam & 65535
	var ray := skill == RoomCombat.RAY
	return ms <= (4500 if ray else 3000) and cm <= mini(12000 if ray else 6000, 800 + 26 * ms)


func _room_peer_sight(event: Dictionary) -> void:
	var id := int(event.id)
	var badge := _room_people.get(id) as Label3D
	if not is_instance_valid(badge) or not badge.is_visible_in_tree() or not player.is_inside_tree():
		return
	var skill := int(event.get("skill", -1))
	var bits := int(event.get("hitIndex", 0))
	var over := (bits & 1) != 0
	var beam := int(event.get("claimSeq", 0))
	if skill == RoomCombat.HEAT or skill == RoomCombat.RAY:
		if int(event.get("incarnation", 0)) != int(event.get("sourceIncarnation", -1)) or not _room_beam_valid(skill, beam, over):
			return
	var second := (bits >> 1) & 127
	var yaw := float(bits >> 8) / 256.0 * TAU
	var flat := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var far := float(second) * 0.5 if skill in ROOM_FAR else 0.0
	var pitch := 0.0 if skill in ROOM_FAR else float(second) / 127.0 * PI - PI * 0.5
	var d := flat * cos(pitch) + Vector3.UP * sin(pitch)
	var feet := badge.global_position - Vector3.UP * 2.0
	var c := feet + Vector3.UP * 0.95
	var col := Realm.line_color(player.realm)
	var attack := skill >= RoomCombat.ATTACK_FIST and skill < RoomCombat.AWAKEN
	var move := ""
	var branch := RoomCombat.melee_branch(event) if attack else ""
	# 旁观只播起跃，后续落点由位置同步给出。不能把保留号还原成普通拳或剑。
	if branch == "stomp":
		if is_instance_valid(_room_actors):
			_room_actors.face(id, yaw, "f_rush")
		return
	if attack:
		var n := skill - RoomCombat.ATTACK_FIST
		move = (["zy", "za", "cg", "ca"][n >> 2] as String) + str((n & 3) + 1)
		if branch != "":
			move = RoomMotion.Drive.branch_move(n >= 8, branch)
	elif skill >= RoomCombat.HEAT and skill <= RoomCombat.GATE:
		move = ROOM_MOVES[skill - 1]
	# 被打断的光没有收尾那一条，隔了半秒多再来的就是新的一次。
	var now := Time.get_ticks_msec()
	if _room_peer_beam.has(id) and now - int(_room_peer_beam[id][1]) > 600:
		_room_peer_beam.erase(id)
	# 普攻派生复用低位，不能按光束的收尾位吞掉旁人姿势。
	if (not over or branch != "") and is_instance_valid(_room_actors):
		# 追身仍借原普攻号，旁观者取出招方的拳剑表，不能按自己的装备读姿势。
		var sword := skill >= RoomCombat.ATTACK_SWORD if attack else move.begins_with("c")
		var moves: Dictionary = RoomHeroes.HEROES["canghong" if sword else "yujian"]["moves"]
		if move.begins_with("fin_"):
			moves = RoomHeroes.HEROES["canghong"]["smash"] if sword else RoomMotion.Drive.Moves.SMASH
			move = move.trim_prefix("fin_")
		# 光每五分之一秒报一次，架势只摆头一回。
		var fresh: bool = not _room_peer_beam.has(id)
		_room_actors.face(id, yaw, str((moves.get(move, {}) as Dictionary).get("seq", "")) if fresh else "")
	var length := float(beam & 65535) * 0.01      # 光束这一刻多长，别的招用不上
	var reach := 12.0
	if skill in ROOM_FAR:
		reach = far
	elif skill == RoomCombat.HEAT or skill == RoomCombat.RAY:
		reach = length
	elif skill == RoomCombat.BREATH:
		reach = RoomRiyao.BR_R
	elif skill in [RoomCombat.QI, RoomCombat.QI_AWAKE, RoomCombat.GATE]:
		reach = 60.0
	var wide := 14.0
	if skill == RoomCombat.SUN or skill == RoomCombat.GATE:
		wide = 24.0
	elif skill == RoomCombat.SEA:
		wide = 74.0      # 剑海自己追人，七十米内谁都可能挨，不只是朝向上的那个
	var tall := skill in ROOM_FAR or skill == RoomCombat.GATE
	var hot := _room_sight_hot(id, c, c + (flat if tall else d) * reach, wide, tall)
	if attack:
		if branch.begins_with("sm_"):
			# 旁人蓄了几成没有下发，按七成画。
			if skill < RoomCombat.ATTACK_SWORD:
				_room_smash_fx(branch.trim_prefix("sm_"), c, d, ((skill - RoomCombat.ATTACK_FIST) & 4) != 0, 0.7, hot)
			elif hot or not _room_fx_gated:
				_room_light(c, d, move, ((skill - RoomCombat.ATTACK_SWORD) & 4) != 0, 0.7)
			else:
				_room_peer_fx(false, ROOM_FX_CS, c + d * 1.6, d, _room_light_roll(c + d * 1.6, d, move, ((skill - RoomCombat.ATTACK_SWORD) & 4) != 0, 0.7), col)
		elif branch == "":
			_room_attack_fx(skill, c, d, 0.0, _room_peer_skin(id), hot)
		return
	var ground := RoomHeroFx.floor_y(player, c + flat * far)
	match skill:
		RoomCombat.HEAT, RoomCombat.RAY, RoomCombat.BREATH:
			var since: int = _room_peer_beam[id][0] if _room_peer_beam.has(id) else now
			if over:
				_room_peer_beam.erase(id)
			else:
				_room_peer_beam[id] = [since, now]
			var eye := c + Vector3.UP * 0.74
			# 手机档的光束不排队也不丢，收尾一定送到。同屏全套的只画几道，再多的和隔得远的画细的。
			var room := 0
			if not hot and _room_beam_most > 0:
				room = -1 if c.distance_squared_to(player.global_position) > 3600.0 else _room_beam_most
			if _room_fx_gated and skill == RoomCombat.BREATH:
				RoomRiyao.Fx.remote_hold("breath", eye, d * RoomRiyao.BR_R, 0.0, over, id, room)
			elif _room_fx_gated:
				var full := clampf(float((beam >> 16) & 32767) * 0.001 / RoomRiyao.RAY_RAMP, 0.0, 1.0) if skill == RoomCombat.RAY else 0.0
				RoomRiyao.Fx.remote_hold("ray" if skill == RoomCombat.RAY else "heat", eye + d * 0.2, d * length, full, over, id, room)
			elif skill == RoomCombat.BREATH:
				RoomRiyao.remote_fx(RoomRiyao.FX_BREATH, eye, d * RoomRiyao.BR_R, -1000.0 if over else 0.0, RoomRiyao.GOLD)
			else:
				# 仅旁观用的同源空命中事件，房间在空闲的申报号里带实际光长（厘米）和起光后毫秒。
				# 旧事件没有长度时不猜施法者的等级，更不能拿本人的等级替代。
				var held := float((beam >> 16) & 32767) * 0.001
				var power := 10.0 + clampf(held / RoomRiyao.RAY_RAMP, 0.0, 1.0) if skill == RoomCombat.RAY else 0.0
				RoomRiyao.remote_fx(RoomRiyao.FX_HEAT, eye + d * 0.2, d * length, power + (100.0 if over else 0.0), RoomRiyao.GOLD)
		RoomCombat.BLITZ:
			_room_peer_fx(hot, RoomRiyao.FX_STRIKE, c + d * 1.3, d, 0.0, RoomRiyao.GOLD)
		RoomCombat.CLAP:
			_room_peer_fx(hot, RoomRiyao.FX_CLAP, c + flat * 0.75 + Vector3.UP * 0.25, flat, feet.y - ground, RoomRiyao.GOLD)
		RoomCombat.FLURRY:
			_room_peer_fx(hot, RoomRiyao.FX_FLURRY, c, flat, 0.0, RoomRiyao.GOLD)
		RoomCombat.BOOM:
			_room_peer_fx(hot, RoomRiyao.FX_BOOM, c, flat, clampf(far, 4.0, RoomRiyao.BOOM_R + 4.0), RoomRiyao.GOLD)
		RoomCombat.SUN:
			var at := c + flat * far
			_room_peer_fx(hot, RoomRiyao.FX_SUN, c, Vector3(at.x, ground if at.y - ground < 12.0 else at.y - 1.0, at.z) - c, 24.0, RoomRiyao.GOLD)
		RoomCombat.QI, RoomCombat.QI_AWAKE:
			_room_peer_qi += 1
			var turn: float = [0.3, 2.75, -0.55, 3.6, 1.2, 2.1, -0.2, 3.3][_room_peer_qi % 8]
			_room_peer_fx(hot, ROOM_FX_QI, c + d * 1.6, d, roundf(turn * 100.0) + 1000.0 + (10000.0 if skill == RoomCombat.QI_AWAKE else 0.0)
					+ (100000.0 if _room_peer_qi % 4 == 0 else 0.0) + _room_peer_skin(id), col)
		RoomCombat.DROP, RoomCombat.RIFT:
			var p := c + flat * far
			_room_peer_fx(hot, ROOM_FX_DROP, Vector3(p.x, ground if p.y - ground < 9.0 else p.y - 1.2, p.z), Vector3.UP, 1.0 if skill == RoomCombat.RIFT else 0.0, col)
		RoomCombat.SEA:
			_room_peer_fx(hot, ROOM_FX_SEA, feet, flat, 72.0 + 1000.0 * floorf(maxf(far, 4.0)), col)
		RoomCombat.GATE:
			var y := RoomHeroFx.floor_y(player, c + flat * 10.0)
			_room_peer_fx(hot, ROOM_FX_GATE, c, flat, c.y - y if c.y - y < 14.0 else 6.0, col)


# 觉醒被房间受理：开演出、点亮描边。倒计时先按整段走，之后跟着下发的剩余时间对。
func _room_awaken_begin() -> void:
	var air := player.air
	_room_awake = true
	_room_drive.still(0.75)
	if is_instance_valid(player.kit) and player.kit.get("cds_aw") is Array:
		(player.kit.get("cds_aw") as Array).fill(0.0)
	air.awaken = 0.0
	air.awake_t = float(player.hero_def.get("awake_dur", 16.0)) + RoomAwakenCine.TOTAL
	air.call("_awake_fx_start")
	var row := _room_pose(str(player.hero_def.get("awake_move", "")))
	var col := Realm.line_color(player.realm)
	if RoomProfile.weapon() == "fist":
		RoomRiyao.remote_fx(RoomRiyao.FX_AWK, player.center(), _room_sword_dir(null), 0.0, RoomRiyao.GOLD)
	Sfx.play("awaken", -2.0, 1.0)
	if not RoomAwakenCine.enabled or DisplayServer.get_name() == "headless":
		_room_awaken_burst()
		return
	var cine: Node = RoomAwakenCine.new()
	cine.set("player", player)
	cine.set("air", air)
	cine.set("title", str(row.get("name", "觉醒")))
	cine.set("col", col)
	cine.set("_pt", ROOM_CINE_LEAD)
	cine.set("on_burst", _room_awaken_burst)
	player.add_child(cine)


# 放开那一拍的气浪，只有画面。震开谁、打多少由房间算。
func _room_awaken_burst() -> void:
	if not player.is_inside_tree():
		return
	RoomQiFx.burst(player.center(), Realm.line_color(player.realm), 1.0)
	Sfx.play("slam", -4.0, 1.5)
	cam.fov_punch(10.0)
	cam.add_trauma(0.5)


# 本人的槽和剩余时间，每 0.2 秒一次。没带字段就是空槽、没在觉醒。
func _room_awaken_state(header: Dictionary) -> void:
	if _room_round <= 0 or int(header.get("recoveryId", 0)) != _room_round:
		return
	var air := player.air
	# 掉血了就是挨了一下，没有霸体的招已经断了，人别再往前冲。
	var hp := float(header.get("hp", 0.0))
	if hp < _room_hp - 0.01 and _room_drive.kind == RoomMotion.Drive.Kind.NONE and _room_hold <= 0:
		_room_drive.hurt()      # 手上没招的也定一下，这期间连点不抢先贴过去
	if hp < _room_hp - 0.01 and _room_drive.kind in [RoomMotion.Drive.Kind.RUSH, RoomMotion.Drive.Kind.COMBO, RoomMotion.Drive.Kind.BLITZ]:
		_room_drive.hurt()
	_room_hp = hp
	var left := float(header.get("awake", 0.0))
	air.awaken = clampf(float(header.get("awaken", 0.0)), 0.0, 100.0)
	if left > 0.0:
		if not _room_awake:
			# 觉醒中重连或换图回来，不重演开场，直接接着亮。
			_room_awake = true
			air.awake_t = left
			air.call("_awake_fx_start")
		elif absf(air.awake_t - left) > 0.3:
			air.awake_t = left
	elif _room_awake:
		_room_awake = false
		air.call("end_awaken")


func _room_peer_awaken(header: Dictionary) -> void:
	_room_peer_awake = {}
	for row: Dictionary in header.rows:
		if row.get("kind") == "player" and row.get("awake") == true:
			_room_peer_awake[int(row.id)] = int(row.incarnation)


# 旁人的描边挂在木偶上。木偶分帧建、会重建，所以每帧对一次，没人觉醒时直接跳过。
func _room_peer_step() -> void:
	if _room_peer_awake.is_empty() and _room_peer_lit.is_empty() or not is_instance_valid(_room_actors):
		return
	for id: int in _room_peer_lit.keys():
		var old: Variant = _room_peer_lit[id]
		if _room_peer_awake.has(id) and is_instance_valid(old) and _room_actors._nodes.get(id) == old:
			continue
		if is_instance_valid(old):
			old.call("awaken_stop")
		_room_peer_lit.erase(id)
	for id: int in _room_peer_awake:
		var puppet: Variant = _room_actors._nodes.get(id)
		if _room_peer_lit.has(id) or not is_instance_valid(puppet) or not _room_combat.matches_birth(id, _room_peer_awake[id]) \
				or not puppet.has_method("awaken_fx") or puppet.get("hero") == null:
			continue
		# 不知道他还剩多久，按整段点亮，房间说收了再收。
		puppet.call("awaken_fx", 16.0 + RoomAwakenCine.TOTAL)
		_room_peer_lit[id] = puppet


# 准星指着哪，从眼睛朝那儿放。只算朝向：选中标签不代表命中，隔墙和距离由房间复核。
func _room_aim(reach: float) -> Vector3:
	var d := -cam.look_basis().z
	var ray: Array = cam.unyaw_ray(cam.cam.global_position, d)
	var o: Vector3 = ray[0]
	d = ray[1]
	var eye := _room_eye()
	var near := maxf((player.center() - o).dot(d), 0.0) + 0.6
	var at := o + d * (near + reach)
	var best := 1.0
	for id: int in _room_people:
		var badge := _room_people[id] as Label3D
		if not _room_combat.monster(id) or not is_instance_valid(badge) or not badge.is_visible_in_tree():
			continue
		# 标签挂在脚底上方两米，瞄胸口。
		var p := badge.global_position - Vector3.UP
		var s := (p - o).dot(d)
		if s < near or p.distance_to(eye) > reach + 1.5:
			continue
		var miss := p - o - d * s
		miss.y *= 0.55
		var off := miss.length() / (0.3 + s * (0.05 if _touch else 0.022))
		if off < best:
			best = off
			at = p
	var aim := at - eye
	return aim.normalized() if aim.length_squared() > 0.01 else d


# 剑放出去的那一道，只画。编法见 kit_canghong2.cs_show；射程和房间一样看这条线上最近的怪，差一点只影响在哪炸开。
func _room_light_roll(from: Vector3, d: Vector3, move: String, awake: bool, k: float) -> float:
	var roll := roundf(clampf(k, 0.0, 1.0) * 99.0) + (100.0 if move == "cg_cs_u" else 200.0 if move == "cg_cs_d" else 0.0)
	if not awake:
		return roll
	var Yin: Variant = load(ROOM_BLADE).get("Yin")
	var best := INF
	for id: int in _room_people:
		var badge := _room_people[id] as Label3D
		if not _room_combat.monster(id) or not is_instance_valid(badge) or not badge.is_visible_in_tree():
			continue
		var to := badge.global_position - Vector3.UP - from
		var along := to.dot(d)
		if along > 0.0 and along < best and (to - d * along).length() < 3.0:
			best = along
	return roll + 1000.0 + 10000.0 * roundf(clampf(best + Yin.PAST, Yin.REACH_MIN, Yin.REACH_MAX) if best <= Yin.REACH_MAX else Yin.REACH0)


func _room_light(c: Vector3, d: Vector3, move: String, awake: bool, k: float, held: Node3D = null) -> void:
	var from := c + d * 1.6
	load(ROOM_BLADE).call("cs_show", from, d, _room_light_roll(from, d, move, awake, k), Realm.line_color(player.realm), held)
	if not awake:
		Sfx.play("sword_cleave", 1.0, 1.0)


# 拳的蓄力重拳打出去的锥形激波，大小照 kit_zhenyue._smash_fx。
func _room_smash_fx(kind: String, c: Vector3, d: Vector3, awake: bool, k: float, now: bool) -> void:
	var to := d
	if kind != "fwd":
		to = ((Vector3.UP if kind == "up" else Vector3.DOWN) + Vector3(d.x, 0.0, d.z).normalized() * 0.35).normalized()
	_room_peer_fx(now, RoomRiyao.FX_PUNCH, c + to * 1.3, to, (100.0 + 100.0 * k) * (1.3 if awake else 1.0), RoomRiyao.GOLD)


# 本人蓄力的架势和血瞳。蓄没蓄上、蓄了几成以房间回执为准，两次回执之间照时间往上走。
func _room_charge_step(dt: float) -> void:
	var on := _room_combat.charging > 0 and not player.room_forced and player.st == Player.St.AIR
	if on != player.room_charge:
		player.room_charge = on
		if on:
			_room_charge_k = _room_combat.charge_k
			_room_pose_t = 0.0
			_room_drive.stop()
			player.air.rig.play("f_chg")
			_room_charge_cue = false
			Sfx.play("ascend", -12.0, 1.6)
		else:
			_room_charge_t = 0.5
			if _room_pose_t <= 0.0 and player.st == Player.St.AIR and not player.room_forced:
				player.air.rig.play("f_idle")
	if on:
		_room_charge_k = clampf(maxf(_room_charge_k + dt / 0.7, _room_combat.charge_k), 0.0, 1.0)
		if _room_charge_k >= 0.5 and not _room_charge_cue:
			_room_charge_cue = true
			Vfx.glint(player.air.rig.hand_pos(), Color(1.0, 0.85, 0.4), 1.6)
			Sfx.play("perfect", -9.0, 1.6)
		if _room_awake and RoomProfile.weapon() == "sword" and not is_instance_valid(_room_yin) and RoomHeroFx.ok():
			_room_yin = (load(ROOM_BLADE).get("Yin") as GDScript).call("hold", player)
		if RoomProfile.weapon() != "sword":
			_room_charge_kind = RoomChargeFx.Kind.FIST
		else:
			_room_charge_kind = RoomChargeFx.Kind.SWORD_AW if _room_awake else RoomChargeFx.Kind.SWORD
	elif is_instance_valid(_room_yin):
		# 松手到那一刀的回执之间先举着，等不到（被打断、被拒）就收掉。
		_room_charge_t -= dt
		if _room_charge_t <= 0.0 or player.room_forced or player.st != Player.St.AIR:
			_room_yin.call("abort")
			_room_yin = null
	if is_instance_valid(_room_yin):
		_room_yin.call("charge", _room_charge_k)
	_room_charge_fx = RoomChargeFx.step(_room_charge_fx, player, _room_charge_kind, on, _room_charge_k,
			player.room_forced or player.st != Player.St.AIR)


func _room_melee_dir() -> void:
	# 松手那一刻的摇杆定往哪打，空格优先挑飞。
	_room_combat.melee_direction(_room_hold, "up" if Input.is_action_pressed("jump") else str(player.air.call("_stick_dir")))


func _room_hold_end() -> bool:
	if _room_hold > 0 and _room_hold_skill == RoomCombat.M1_HOLD:
		_room_melee_dir()
		_room_drive.wait_melee = false
		_room_j_device = 0
	var sample := _room_hold
	_room_hold = 0
	if sample <= 0:
		return false
	if _room_hold_skill > RoomCombat.GATE:
		# 传承没有本机光束、英雄技能冷却或追击滑行，抬键只归还同一份取样。
		_room_hold_mouse = false
		_room_hold_touch = false
		return _room_combat.release_hold(_room_round, sample)
	# 抬键不立刻解除空战限速，最低施放和收招仍由该招接管移动。
	if _room_drive.kind == RoomMotion.Drive.Kind.GLIDE:
		_room_drive.release_glide()
	var slot := _room_skill_slot(_room_hold_skill)
	if slot >= 0 and _room_hold_skill != RoomCombat.QI and is_instance_valid(player.kit) and player.kit.has_method("hold_max"):
		# 放了几成转几成，最少一半。
		var row: Array = {RoomCombat.HEAT: ["zy_heat", RoomRiyao.HEAT_AT], RoomCombat.BREATH: ["zy_brth", RoomRiyao.BR_AT],
				RoomCombat.RAY: ["zy_ray", RoomRiyao.RAY_AT]}.get(_room_hold_skill, [])
		if not row.is_empty() and _room_hold_t > float(row[1]):
			_room_cooldown(_room_hold_skill, lerpf(0.5, 1.0, clampf((_room_hold_t - float(row[1])) / maxf(float(player.kit.call("hold_max", row[0])), 0.01), 0.0, 1.0)))
	var row: Array = ROOM_BEAM.get(_room_hold_skill, [])
	if not row.is_empty() and _room_hold_t < float(row[1]) + float(row[2]):
		# 点一下也至少放完最短那段，和房间的判定一样长。
		_room_tail = _room_hold_skill
		_room_tail_t = _room_hold_t
		_room_tail_seq = _room_combat.cast_seq
		_room_tail_net = 0.0
	else:
		_room_hold_fx(true)
		_room_beam_rest()
	return _room_combat.release_hold(_room_round, sample)


# 按住的光：架势、起光时刻、最短放多久。
const ROOM_BEAM := {RoomCombat.HEAT: ["zy_heat", RoomRiyao.HEAT_AT, RoomRiyao.HEAT_MIN],
		RoomCombat.RAY: ["zy_ray", RoomRiyao.RAY_AT, RoomRiyao.RAY_MIN], RoomCombat.BREATH: ["zy_brth", RoomRiyao.BR_AT, RoomRiyao.BR_MIN]}
var _room_tail := 0
var _room_tail_t := 0.0
var _room_tail_seq := 0
var _room_tail_net := 0.0


# 收光以后架势只留一小会儿，不然会按整招时长一直举着。
func _room_beam_rest() -> void:
	if _room_pose_t > 0.3:
		_room_pose_t = 0.3


func _room_tail_stop() -> void:
	if _room_tail == 0:
		return
	_room_hold_fx(true, _room_tail, _room_tail_t)
	_room_tail = 0
	_room_beam_rest()


func _room_tail_step(dt: float) -> void:
	if _room_tail == 0:
		return
	var row: Array = ROOM_BEAM[_room_tail]
	_room_tail_t += dt
	if player.st != Player.St.AIR or player.room_forced or not _room_combat.known(_room_self) or _room_tail_t >= float(row[1]) + float(row[2]):
		_room_tail_stop()
		return
	_room_tail_net -= dt
	if _room_tail_t >= float(row[1]) and _room_tail_net <= 0.0:
		_room_tail_net = RoomRiyao.NET_GAP
		_room_hold_fx(false, _room_tail, _room_tail_t)


# 本人的光从眼前出发。松手会先清空按键编号，收光仍须使用起手记下的等级。
func _room_hold_fx(over: bool, skill := _room_hold_skill, at := _room_hold_t) -> void:
	if skill == RoomCombat.QI:
		return      # 剑气一道一道画，见 _room_qi_step
	var eye := _room_eye()
	var cap := _room_beam_cap(skill, _room_beam_level)
	var dir := _room_aim(cap)
	if skill == RoomCombat.BREATH:
		RoomRiyao.remote_fx(RoomRiyao.FX_BREATH, eye, dir * RoomRiyao.BR_R, -1000.0 if over else 0.0, RoomRiyao.GOLD)
	else:
		var ray := skill == RoomCombat.RAY
		var held := at - (RoomRiyao.RAY_AT if ray else RoomRiyao.HEAT_AT)
		var power := 10.0 + clampf(held / RoomRiyao.RAY_RAMP, 0.0, 1.0) if ray else 0.0
		RoomRiyao.remote_fx(RoomRiyao.FX_HEAT, eye + dir * 0.2, dir * _room_beam_length(cap, held), power + (100.0 if over else 0.0), RoomRiyao.GOLD)


func _room_key_down() -> bool:
	return _room_hold_touch or Input.is_physical_key_pressed(_room_hold_key)


func _room_hold_step(dt: float) -> void:
	if _room_hold <= 0:
		return
	if _room_hold_skill == RoomCombat.M1_HOLD:
		_room_melee_dir()
	if _room_hold_skill > RoomCombat.GATE:
		# 失焦和取消也要清掉设备引用。最大持续时间由服务端原动作决定。
		if _room_combat.phase == RoomCombat.Phase.IDLE:
			_room_hold = 0
			_room_hold_mouse = false
			_room_hold_touch = false
		elif not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) if _room_hold_mouse else _room_key_down()):
			_room_hold_end()
		return
	if _room_combat.phase == RoomCombat.Phase.IDLE:
		# 起手被拒、陨落或换图，本次按住已经作废。
		_room_hold_fx(true)
		_room_beam_rest()
		_room_hold = 0
		return
	_room_hold_t += dt
	if _room_hold_skill == RoomCombat.QI:
		# 状态到点房间自己收，这里同时松手，不然下一次报朝向会被当成一次冷却中的新按键。
		if not _room_key_down() or (_room_qi_left <= 0.0 and _room_hold_t > 1.0):
			_room_hold_end()
			return
		_room_aim_t -= dt
		if _room_aim_t <= 0.0:
			_room_aim_t = ROOM_QI_AUTO
			# 侧车慢一帧时只记最新方向，不能把旧朝向当作下次起手。
			_room_combat.sample_aim(_room_transport, _room_hold, -cam.look_basis().z)
		return
	var breath := _room_hold_skill == RoomCombat.BREATH
	var k := float(clampi(RoomProfile.lv(), 1, 90) - 1) / 89.0
	var start := RoomRiyao.BR_AT if breath else RoomRiyao.HEAT_AT
	# 房间到时长自己会收，这里同时停报瞄准，免得迟到的朝向被当成一次冷却中的新按键。
	var limit := start + (lerpf(RoomRiyao.BR_T0, RoomRiyao.BR_T1, k) if breath else lerpf(RoomRiyao.HEAT_T0, RoomRiyao.HEAT_T1, k))
	if _room_hold_skill == RoomCombat.RAY:
		start = RoomRiyao.RAY_AT
		limit = start + lerpf(RoomRiyao.RAY_T0, RoomRiyao.RAY_T1, k)
	if _room_hold_t >= limit or not _room_key_down():
		_room_hold_end()
		return
	_room_aim_t -= dt
	if _room_aim_t > 0.0:
		return
	_room_aim_t = RoomRiyao.NET_GAP
	# 吐息与热视线和剑气共用显示步取样，避免旧朝向超窗。
	_room_combat.sample_aim(_room_transport, _room_hold, _room_aim(_room_hold_reach(_room_hold_skill)))
	if _room_hold_t >= start:
		_room_hold_fx(false)


func _clear_room_fajue() -> void:
	if is_instance_valid(_room_fajue):
		_room_fajue.hide()
		_room_fajue.set_process(false)
		_room_fajue.queue_free()
	_room_fajue = null


func _room_combat_notice(event: Dictionary) -> void:
	# 只在确认起手后摆架势，恢复中的在飞弹不重复播起手。
	if RoomFajue.accepts(event) and is_instance_valid(player) and is_instance_valid(level):
		if not is_instance_valid(_room_fajue):
			_room_fajue = RoomFajue.new()
			level.add_child(_room_fajue)
		if _room_fajue.receive(event, player, _room_self, _room_actors, _room_combat, _room_motion.wrap_period):
			# 沿用演武台的指诀与收势时间，避免未装苍鸿招式表时退回普攻。
			player.air.set("_engage", 2.0)
			player.air.rig.play("f_point")
			_room_pose_t = 0.3
	# 只在收到同代次的权威结果后改变标签，死亡与离开视野是两个独立事件。
	var kind := int(event.kind)
	if kind == RoomCombat.Event.CAST:
		var skill := int(event.get("skill", -1))
		# 只让已显示的同代坐骑响应真实回执，不能把人形龙息或上座请求画成骑乘招式。
		if skill >= RoomCombat.DRAGON_E and skill < RoomCombat.DRAGON_E + 8:
			_room_ride_view.cast(event, _room_combat)
		if int(event.id) == _room_self and player.is_inside_tree() and skill >= RoomCombat.HEAT and skill <= RoomCombat.GATE:
			_room_drive_cast(event)
		if event.get("ok") == true and int(event.id) == _room_self and player.is_inside_tree():
			# 用过就收掉对应的新手提示，和单机同一份记录。
			if skill == RoomCombat.AWAKEN:
				RoomUnlocks.mark_used("awaken")
			elif skill >= RoomCombat.HEAT and skill <= RoomCombat.GATE:
				RoomUnlocks.mark_used(RoomUnlocks.skill_id(_room_skill_slot(skill) % 4))
			if skill == RoomCombat.AWAKEN:
				_room_awaken_begin()
			elif skill >= RoomCombat.ATTACK_FIST and skill < RoomCombat.AWAKEN:
				# 换攻键的传承只使用原编号作为按下边沿，不能在本机补一段英雄追击。
				if _room_combat.ride == "ready" or _room_combat.active_inherit in ["leishen_zeus", "lihuo_hulu", "liuli_huti", "zhenyue_shanyin", "zidian_shuangzhan", "tianyu_jianjue"]:
					return
				# 本机已经打出来的不再摆一遍。对不上的由它按房间的段位重新起，画面从 opened 那边出。
				var n := skill - RoomCombat.ATTACK_FIST
				var branch := _room_combat.confirmed_branch(event)
				# 追踏全程由位置原件驱动，对拼也不预测普攻。
				if branch == "stomp" or player.room_forced:
					_room_drive.clear()
					return
				_room_drive.confirm((n & 3) + 1, n >= 8, (n & 4) != 0, branch)
			elif _room_hold > 0 and int(event.get("castSeq", -1)) == _room_combat.cast_seq and skill != RoomCombat.QI_AWAKE:
				# 同一颗键觉醒中放出来的可能不是按住的招。是按住的就换成那一招的时长和画面，不是就不再等松手。
				if skill in RoomCombat.HOLDS:
					_room_hold_skill = skill
				else:
					_room_hold = 0
		_room_fist_cast(event)
		_room_sword_cast(event)
		return
	if kind == RoomCombat.Event.HIT and event.get("ok") == false and int(event.id) == int(event.get("source", -1)) and int(event.id) != _room_self:
		_room_peer_sight(event)
		return
	if kind != RoomCombat.Event.DAMAGE and kind != RoomCombat.Event.DEATH:
		return
	var id := int(event.id)
	var badge := _room_people.get(id) as Label3D
	if not is_instance_valid(badge):
		return
	if kind == RoomCombat.Event.DAMAGE and int(event.get("source", -1)) == _room_self:
		var own := int(event.get("skill", -1))
		var part := int(event.get("hitIndex", -1))
		if own == RoomCombat.BLITZ:
			_room_drive.landed = true
		elif own in [RoomCombat.SHIELD, RoomCombat.DOMAIN] and part >= RoomCombat.HIT_FREEZE and part < RoomCombat.HIT_DETONATE:
			# 剑盾接住并反斩了。单机是先闪后斩，这里回执到了才知道接住，所以后闪。
			_room_motion.take_over()
			_room_drive.behind(id)
	if kind == RoomCombat.Event.DEATH:
		badge.hide()
		# 死亡后不再复用旧生命的血量后缀。
		badge.remove_meta("room_hp")
	else:
		# 把回执血量单独保存，避免后续休战标记被整条旧文字挡住。
		var hp_suffix := " · %.1f" % float(event.hpAfter)
		badge.set_meta("room_hp", hp_suffix)
		var title := "妖兽" if _room_combat.monster(id) else "道友"
		badge.text = "%s %d%s" % [title, id, hp_suffix]
		# 只播本人的权威出伤。直接使用既有飘字池，避免旧目标牌按距离反查并绑定本地怪物。
		var amount := float(event.get("amount", 0.0))
		if amount <= 0.0 or not is_finite(amount) or int(event.get("source", -1)) != _room_self \
				or int(event.get("sourceIncarnation", -1)) != _room_combat.actor_reference(_room_self).get("incarnation", 0):
			return
		var frame := Engine.get_process_frames()
		if frame != _room_pop_frame:
			_room_pop_frame = frame
			_room_pop_count = 0
		if _room_pop_count >= 8:
			return
		_room_pop_count += 1
		# 砸地有自己的编号，上面没给它登记震屏，走普通飘字。
		var skill := int(event.get("skill", -1))
		var index := int(event.get("hitIndex", -1))
		var row: Array = ROOM_IMPACT.get(skill, [])
		# 收尾、轰飞和整圈那一下按重击档，逐下、冻结、分身和余波按轻击档。
		var heavy := not row.is_empty() and (index == int(row[2]) or (skill == RoomCombat.SUN and index == 0)) and skill != RoomCombat.BREATH
		if skill >= RoomCombat.QI and skill <= RoomCombat.GATE and index >= RoomCombat.HIT_FINISH and index < RoomCombat.HIT_PHANTOM:
			heavy = true      # 收势、迸剑、巨剑、反斩和归剑引爆
		# 首次飘字可能创建字形和材质，等网络帧处理完再画，避免阻塞同帧后续回执。
		_room_hit_text.call_deferred(_room_round, badge.global_position, amount, {"kill": float(event.hpAfter) == 0.0, "crit": bool(event.get("crit", false)),
				"heavy": heavy})
		var cast := int(event.get("castSeq", -1))
		if row.is_empty() or not is_instance_valid(cam) or (_room_shake_round == _room_round \
				and _room_shake_cast == cast and _room_shake_index == index):
			return
		# 只调原招式的镜头强度，不调用会暂停本地物理、回灵或推进连招的旧命中入口。
		_room_shake_round = _room_round
		_room_shake_cast = cast
		_room_shake_index = index
		var freeze := skill == RoomCombat.BREATH and index >= RoomCombat.HIT_FREEZE and index < RoomCombat.HIT_PHANTOM
		cam.add_trauma(float(row[1] if heavy or freeze else row[0]))


func _room_hit_text(rid: int, pos: Vector3, amount: float, style: Dictionary) -> void:
	# 同帧退出或切场后不把旧场景的伤害带进新一轮。
	if rid == _room_round and _room_combat.round_id == rid and is_inside_tree():
		Vfx.DMG_POP.spawn(pos, amount, style)


func _room_player_position(positions: PackedFloat32Array) -> Variant:
	for i in range(0, positions.size(), 4):
		if int(positions[i]) == _room_self:
			var pos := Vector3(positions[i + 1], positions[i + 2], positions[i + 3])
			return pos if pos.is_finite() else null
	return null


# PF-182 本命传承能不能在房间里放。答案只跟本人那份确认档走，档案有版本号，没换版本就用上次的；
# 换账号、重连会换代理对象或房间轮次，档案撤下（has_remote_inherit 为假）也作废，都重算。以前每帧都翻一遍传承账本。
var _fruit_from: WeakRef
var _fruit_rev := -1
var _fruit_round := -1
var _fruit_ok := false
static var _pf182_base: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())


func _room_fruit_ready() -> bool:
	if not RoomProfile.has_remote_inherit():
		_fruit_rev = -1
		return false
	var actions := RoomProfile.remote_actions()
	var rev := actions.view_revision()
	if _pf182_base or rev != _fruit_rev or _fruit_round != _room_round or _fruit_from == null or _fruit_from.get_ref() != actions:
		_fruit_from = weakref(actions)
		_fruit_rev = rev
		_fruit_round = _room_round
		_fruit_ok = RoomCombat.inherit_skill(RoomInherit.bound_id(), 0, false, 0) != 0
	return _fruit_ok


func _step_room_motion(dt: float) -> void:
	if touch != null and _room_combat.round_id <= 0:
		touch.room_combat = false
	if _room_combat.round_id > 0:
		if not _room_navigation or _switching or not _room_gate.can_input():
			# 切场失败也不能在原轮补交关闭输入前的首次攻击。
			_room_tap_key = KEY_NONE
			_room_combat.cancel()
			_room_drive.clear()
			return
		if _room_motion.round_id > 0:
			_room_motion.step(dt, _room_transport, player)
		# 指数追赶没有唯一的历史步。战斗席先摆到已收到的真实位置，再标记本次显示步供输入使用。
		var wrap := RoomMotion.CITY_WRAP if _level_id == "city" else 0.0
		if is_instance_valid(level) and level.has_method("room_step"):
			level.call("room_step", dt)
		# 标签和木偶在同一轮遍历处理，避免为每个角色重复计算跨缝近像。
		if is_instance_valid(_room_actors):
			_room_actors.advance(dt, _room_people, _room_targets, _room_combat, player.global_position, wrap)
		_room_qi_step(dt)
		_room_peer_step()
		player.room_pace = _room_combat.pace
		_room_motion.glide_step(dt, player)
		_room_ride_view.advance(_room_badges, _room_combat, player, cam, _room_actors._nodes if is_instance_valid(_room_actors) else {}, dt)
		_room_tap_step(dt)
		_room_charge_step(dt)
		player.room_wind = Vector3.INF
		# 迟到的旧起手不能在受击期间恢复冲刺，仍照常显示场上其他玩家和战斗事件。
		if player.room_forced or not _room_combat.known(_room_self):
			_room_drive.clear()
		# 采样已经在上面取过，这里写的速度由角色自己这一帧的更新用掉，下一帧再报。
		_room_drive.step(dt)
		_room_motion.driven = _room_drive.active()
		if touch != null:
			touch.room_combat = true
			# 只有本人已上座且位置由服务端接管，触屏才放出升、降，把闪改作疾游。
			touch.room_riding = _room_combat.ride == "ready" and player.room_forced
			touch.room_hold_slot = ROOM_SLOTS.get(_room_hold_key, -1) if _room_hold > 0 and _room_hold_touch else -1
			# 只提供正式房本轮确认的选择，不把本机果实计时器当成线上状态。
			touch.room_inherit = _room_combat.active_inherit
			touch.room_fruit = _room_combat.has_transform and touch.room_inherit == "" and _room_fruit_ready()
		var boost := _room_combat.ride == "ready" and (Input.is_action_pressed("sprint") or touch != null and touch.ride_held("ride_dash"))
		if not boost:
			_room_ride_sprint = 0.0
		if _room_combat_allowed():
			_room_hold_step(dt)
			_room_combat.displayed(_room_transport)
			_room_wind()
			# 等起手或松手有机会先取样。转向只读按键，始终由房间决定能走多远。
			if _room_combat.ride == "ready" and player.room_forced:
				if boost:
					_room_ride_sprint += dt
				var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
				var up := Input.is_action_pressed("jump") or touch != null and touch.ride_held("ride_up")
				var down := Input.is_action_pressed("descend") or touch != null and touch.ride_held("ride_down")
				var vertical := 1 if up else (-1 if down else 0)
				_room_combat.steer(_room_transport, stick, vertical, _room_ride_sprint >= Player.SHIFT_TAP, -cam.look_basis().z)
			elif _room_combat.active_inherit not in ["", "hualong"]:
				_room_kit_steer(dt)
		elif _room_hold == 0 and _room_grip_ready():
			# 只报水平朝向及后拉意图。松手时贴地改前甩由房间实图决定。
			var order := str(player.air.call("_stick_dir"))
			var heading := cam.flat_forward()
			if order == "side":
				heading = heading.rotated(Vector3.UP, -PI * 0.5 * signf(Input.get_axis("move_left", "move_right")))
			_room_combat.grip_displayed(_room_transport, heading, order == "down")
		elif _room_hold == 0 and _room_brawl_view() != null:
			# 这里不能放开普通 displayed 的握键、转向或补发，失去对拼资格仍走下方取消。
			_room_combat.brawl_displayed(_room_transport)
		elif _room_hold != 0:
			# 弹窗和失焦也算松手。先把松手送出去，下一帧再撤掉本地状态，不然房间会放满整段。
			_room_hold_end()
			# 失焦只允许已发出的按住技松手，不能把尚未取样的按键补成新招。
			_room_combat.displayed(_room_transport, false)
		else:
			_room_combat.cancel()
		return
	if _room_navigation and is_instance_valid(_room_actors):
		_room_actors.advance(dt, _room_people, _room_targets, _room_combat, player.global_position, _room_motion.wrap_period)
	if not _room_navigation or _room_motion.round_id == 0:
		return
	_room_motion.step(dt, _room_transport, player)
	var period := _room_motion.wrap_period
	var factor := 1.0 - exp(-12.0 * dt)
	# 画同图远端的最近周期像，过接缝不穿越半张图，也不从新的房间轮次插回旧位置。
	for id: int in _room_targets:
		var badge := _room_people[id] as Label3D
		var current := RoomMotion.nearest(badge.global_position, player.global_position, period)
		var target := RoomMotion.nearest(_room_targets[id], current, period)
		if current.distance_squared_to(target) <= 0.0001:
			if badge.global_position != target:
				badge.global_position = target
		else:
			badge.global_position = current.lerp(target, factor)


func _exit_tree() -> void:
	if _frame_visibility != null:
		JavaScriptBridge.get_interface("document").removeEventListener("visibilitychange", _frame_visibility)
		_frame_visibility = null
	if _server_room:
		# 只在主场景销毁时还原，断线和换图期间仍须保持联机时钟。
		Combat.set_room_clock(false)
		# 切图和断线保持账号绑定，真正离开主场景才交还会话。
		if _room_transport != null:
			_room_transport.leave()
		RoomProfile.unbind_remote()


## 局域网里听到的这间房是不是这次要进的图（按地图 id 分房）
func _room_for_map(info: Variant) -> bool:
	if not (info is Dictionary):
		return false
	return String((info as Dictionary).get("map", "")) == _level_id


func _any_room_for_map() -> bool:
	for ip: String in net.rooms.keys():
		if _room_for_map(net.rooms[ip]) and int((net.rooms[ip] as Dictionary).get("count", 0)) < net.MAX_PLAYERS:
			return true
	return false


func _return_to_hall() -> void:
	if _server_room and not (_room_field and level != null and level == brawl_cache):
		if _field_playing() and player.weapon != "" and player.weapon != RoomProfile.weapon():
			RoomProfile.set_weapon(player.weapon)      # 刚换的还没来得及报，回大厅会按账号那把拿
		if not _request_room_scene("lobby") and _room_field and is_instance_valid(level) and not _switching:
			_field_leave = true      # 断线那一刻飞出去的，接回来再走
		return
	if _switching or level == null:
		return
	_switching = true
	await level_ui.fade(1.0, 0.4)
	player.force_ground()
	if player.dead:
		player.revive()      # 陨落着回来的：回到大厅就复活
	swords.dismiss_all()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	if level == brawl_cache and brawl_cache != null:
		level.call("deactivate")      # 2026-12-03 第三轮：斗法场不拆，藏回去（下次进来接着打）
	else:
		level.queue_free()
	level = null
	# 2026-12-10 常驻世界：没有房主一说——我撑着这张图就交出去（net.close_room → 房里的人换下一位撑，人都留在图里），连着别人就直接断开。
	# 斗法场是单人进的（进图时已经散房），这里只是兜底断开（老的「房主回主城留着房间」2026-12-10 删了）
	if _server_room:
		pass      # 斗法场只在本机，席位还在大厅，不用退房
	elif WORLD_LEVELS.has(_level_id):
		net.set("world_on", false)      # 先清：交出去的这一下别再把自己换回来撑
		await net.close_room()
	else:
		net.leave()
	hud.set_compact(false)
	if touch != null:
		touch.compact = false
	await get_tree().process_frame
	_pf10e_drop(String(LEVEL_TITLES.get(_level_id, _level_id)))      # PF-10e（M-05）：关卡已放掉、黑幕还盖着
	_level_id = ""
	if hub != null:
		_apply_combat_mode("hub")
		# -2 = 从万仙斗法场回来（2026-12-03 第三轮起正常是飞进天窗、不走这里）：落在南口那扇宇宙之门前、面朝门（北）
		_place_in_hub(hub.call("return_point", _gate_from), _hub_yaw(_gate_from, 0.0 if _gate_from < 0 else PI))
	else:
		_set_hall_active(true)
		var out := hall_portal.front(8.0) if hall_portal != null else Vector3.ZERO
		player.global_position = out + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		player.face_now(-PI * 0.5)
		cam.snap(-PI * 0.5, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
		if hall_portal != null:
			hall_portal.rearm()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	# 2026-11-24 F_ui（uxperf-11）：结算页 / 重伤时界面把鼠标放了出来，回到主城照 _enter_level 抓回去（镜头本来是抓着的、也没开着菜单才抓）
	if cam.capture_mouse and not level_ui.is_open() and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await level_ui.fade(0.0, 0.5)
	_switching = false


# ---------- 主城（hub_hall.gd）⇄ 试剑台（老的灰色大厅） ----------

func _in_hub() -> bool:
	return hub != null and bool(hub.get("active"))


## 把主角放进主城：老大厅整体停用、主城打开；界面收成正式关卡那样（不显示键位说明 / 调试按钮），右上角的洞府按钮留着
func _place_in_hub(pos: Vector3, yaw: float) -> void:
	_set_hall_active(false)
	hub.call("set_active", true)
	player.force_ground()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	hud.lobby = true
	hud.set_compact(true)
	if touch != null:
		touch.compact = true
	Quality.apply(hub, self)      # PF-97b：开机 / 回城补回已选画质


## 进图的境界门槛（LEVEL_MIN_REALM，存档境界）：够了（或这张图没门槛）返回 ""，不够返回提示。enter_from_sky / 涩谷入口自检用
func hard_level_lock(lid: String) -> String:
	# 学院门和飞行入口共用地图白名单，旧金山仍须通过下面的境界检查。
	if _server_room and lid not in ["city", "tokyo_tower", "nyc", "sfgate"] and not (_room_field and lid in ["test", "brawl"]):
		return "该入口尚未接入联机房间"
	if not LEVEL_MIN_REALM.has(lid):
		return ""
	var r := int(preload("res://scripts/raid_profile.gd").realm())
	var need := int(LEVEL_MIN_REALM[lid])
	if r >= need:
		return ""
	return "%s凶险 · %s方可入内（你现在是%s）" % [String(LEVEL_TITLES.get(lid, "禁地")),
			String(Realm.LIST[need]["name"]), String(Realm.LIST[clampi(r, 0, Realm.LIST.size() - 1)]["name"])]


## 老大厅里那扇宇宙之门：有主城时是「回主城」；没有主城（自检 / 演示）直接进涩谷（2026-12-10 老选关页删了）
func _on_hall_portal() -> void:
	if hub != null:
		_goto_hub()
	else:
		_enter_level("city")


func _goto_test_hall() -> void:
	if room_sim():
		_request_room_scene("test")
		return
	if _switching or level != null:
		return
	_switching = true
	await level_ui.fade(1.0, 0.35)
	brawl_release()      # PF-10c（M-01）：后台建的斗法场放掉（回主城靠近入口再建）
	_pf10e_mark()      # PF-10e（M-05）
	# 总开关与单项对照需共用PF-101 的取值。
	if not PerfFlags.baseline("PF-101"): Vfx.pixel_prefetch()      # PF-101：黑幕里分帧读，避免首招现读。
	if _hall_lazy and hall == null:
		await _pf10c_ensure_hall(true)      # PF-10c（M-02）：第一次进才建（黑幕盖着，分 4 帧）
	swords.dismiss_all()
	hub.call("set_active", false)
	player.force_ground()
	_set_hall_active(true)
	hud.lobby = false
	hud.set_compact(false)
	if touch != null:
		touch.compact = false
	player.global_position = Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	player.face_now(-PI * 0.5)
	cam.snap(-PI * 0.5, CameraRig.PITCH_DEFAULT, CameraRig.ZOOM_DEFAULT)
	if hall_portal != null:
		hall_portal.rearm()
	await level_ui.fade(0.0, 0.45)
	_switching = false


func _goto_hub() -> void:
	if room_sim() or _server_room and is_instance_valid(level):
		_request_room_scene("lobby")
		return
	if _switching or level != null or hub == null:
		return
	_switching = true
	await level_ui.fade(1.0, 0.35)
	swords.dismiss_all()
	_place_in_hub(hub.call("return_point", -1), _hub_yaw(-1, 0.0))      # 2026-11-26：试剑台挂在天上了，回来落在主城南口
	_pf10e_drop("试剑台")      # PF-10e（M-05）
	await level_ui.fade(0.0, 0.45)
	_switching = false


# ---------- PF-10c（M-02）：试剑台 / 剑冢 Boss / 斗法台陪练按需建 ----------
# 以前开机就建好、只靠 _set_hall_active 藏着（主城里一直占着内存）。主城模式下改成第一次进试剑台才建，回主城（或进关卡）就放掉；
# 老自检 / 演示（legacy）和 --pf10c-baseline 照旧开机建。--pf10c-keep-hall：建了以后不放（探针对照）。

const PF10C_HALL_STEPS := 4      # 0 老大厅（地面 / 长廊 / 方碑 / 环境）1 斗法台陪练 2 剑冢 Boss 3 回主城的门


func _new_hall() -> void:
	hall = TestHall.new()
	# 预建和按需建走同一入口，试剑台阴影应沿用已经决定的手机档，不另猜平台。
	hall.mobile = _mobile
	hall.font = font
	_hall_root.add_child(hall)


func _new_spar() -> void:
	spar = SparZone.new()
	spar.name = "SparZone"
	spar.player = player
	spar.font = font
	_hall_root.add_child(spar)


func _new_arena() -> void:
	# PF-88：boss_arena.gd 链（Boss / 弹幕 / 血条，约 80 KB 源码）不再开机 preload；这里在试剑台建场那一帧（黑幕 / 隧道里）才读
	var ba: Node3D = (load(BOSS_ARENA) as GDScript).new()
	ba.set("player", player)
	ba.set("cam", cam)
	ba.set("hud", hud)
	ba.set("font", font)
	arena = ba
	_hall_root.add_child(ba)


func _new_hall_portal() -> void:
	hall_portal = LevelPortal.new()
	hall_portal.name = "HallPortal"
	hall_portal.font = font
	hall_portal.title = "择 境 门" if hub == null else "回 主 城"
	hall_portal.subtitle = "涩谷" if hub == null else ""
	hall_portal.position = TestHall.PORTAL_POS
	hall_portal.rotation.y = PI * 0.5   # 门口朝 +X（出生点）
	# 2026-11-20 起门是一扇悬空的「宇宙之门」（星空门心，见 level_portal.gd），不再把大世界渲染进门里：
	# 原来这里要建一个预览世界（block_preview.gd，2026-12-10 连文件删了）和一个只用来问高度的方块世界，现在都不用了
	hall_portal.entered.connect(_on_hall_portal)
	_hall_root.add_child(hall_portal)


## 第一次进试剑台（黑幕 / 隧道已经盖上）：四样各占一帧建，建好先停着（碰撞、索敌分组摘掉），由 _set_hall_active(true) 一起打开。
## hint = 黑幕上写一行「试剑台 · 载入中」（隧道那条路不写）
func _pf10c_ensure_hall(hint := true) -> void:
	if hall != null:
		return
	var t0 := Time.get_ticks_usec()
	if hint:
		level_ui.set_loading("试剑台 · 载入中")
	var worst := 0.0
	for i in PF10C_HALL_STEPS:
		var ts := Time.get_ticks_usec()
		pf10c_hall_step(i)
		worst = maxf(worst, float(Time.get_ticks_usec() - ts) / 1000.0)
		await get_tree().process_frame
	if hint:
		level_ui.set_loading("")
	print("[pf10c] 试剑台按需建：%d 帧 %.0f ms，单帧最长 %.1f ms" % [PF10C_HALL_STEPS, float(Time.get_ticks_usec() - t0) / 1000.0, worst])


## 建第 i 样（探针 pf10c_hub_mem.gd 也直接调，逐项量内存）。老大厅没打开时建的：环境摘掉（主城的天空还挂着）、停用
func pf10c_hall_step(i: int) -> void:
	var n: Node = null
	if i == 0 and hall == null:
		_new_hall()
		n = hall
	elif i == 1 and spar == null:
		_new_spar()
		n = spar
	elif i == 2 and arena == null:
		_new_arena()
		n = arena
	elif i == 3 and hall_portal == null:
		_new_hall_portal()
		n = hall_portal
	if n == null or _hall_root.visible:
		return
	if n == hall:
		hall.set_env_active(false)
	_set_collision(n, false)
	for g: String in ["enemies", "swordsmen", "air_foes"]:
		for x: Node in get_tree().get_nodes_in_group(g):
			if x == n or n.is_ancestor_of(x):
				x.remove_from_group(g)
				_hall_groups.append([x, g])


## 放掉按需建的试剑台（_set_hall_active(false) 末尾调：回主城、进关卡）。没建、开机就建的（legacy / baseline）、--pf10c-keep-hall 都不动
func _pf10c_release_hall() -> void:
	if not _hall_lazy or _pf10c_keep_hall or hall == null:
		return
	var pieces: Array = []
	for p: Node in [hall_portal, arena, spar, hall]:
		if p != null and is_instance_valid(p):
			pieces.append(p)
	if cam != null and cam.lock != null and is_instance_valid(cam.lock) and _hall_root.is_ancestor_of(cam.lock):
		cam.lock = null
	var keep: Array = []
	for e: Array in _hall_groups:
		var x: Variant = e[0]
		if not is_instance_valid(x):
			continue
		var gone := false
		for p: Node in pieces:
			if x == p or p.is_ancestor_of(x as Node):
				gone = true
				break
		if not gone:
			keep.append(e)
	_hall_groups = keep
	for p: Node in pieces:
		p.queue_free()
	hall_portal = null
	arena = null
	spar = null
	hall = null
	print("[pf10c] 试剑台已释放（%d 样）" % pieces.size())


# ---------- PF-10e（M-05）：离开关卡清掉关卡里新加的静态缓存条目 ----------
# 进关卡 / 试剑台（黑幕已盖满、建场之前）记下各缓存已有的键（_pf10e_mark）；回主城（关卡已放掉、黑幕还盖着）删掉这期间新加的键
# （_pf10e_drop）。主城里加的键（开机预热的、斗法场在主城里后台建时读的野兽模型）不在两次记录之间，不删。
# 只登记「关卡专属、主城不用、删了下次进关卡在黑幕里重建」的缓存；清 / 留的取舍和理由见任务卡 PF-10e 的报告。
# 怪的模型（creature_model._cache）不在这里：怪是走到哪儿刷到哪儿才 place，清了下次进图会在游玩中同步读 GLB（卡顿），留着。
# 删的只是缓存里的引用：资源要等最后一个使用者（关卡节点）也没了才真正释放。--pf10e-baseline：不记不删（对照）。
# 2026-12-12 合并 origin/develop：木兰草原下线，ghibli_kit.gd / obj_mesh.gd 连文件删了，那四项缓存跟着去掉；现在只剩 PF-101 的序列帧
# 总开关与单项对照需共用PF-10e 的取值。
var _pf10e_base := PerfFlags.baseline("PF-10e")
var _pf10e_snap: Array = []        # 和 _pf10e_caches() 同序：进关卡那一刻各缓存的键（Dictionary 当集合）；空 = 没记，不删
var pf10e_last := ""               # 最近一次清理：「从哪儿回来:删了几项」（探针 / 日志看）


func _pf10e_caches() -> Array:
	var caches: Array = []
	# PF-101：回城只清按需档这趟新读的序列帧，保留进场前已有的贴图。
	# 总开关与单项对照需共用PF-101 的取值。
	if Vfx.PIXEL.lazy and not PerfFlags.baseline("PF-101"):
		caches.append(["pixel_sheet._tex", Vfx.PIXEL._tex])
	return caches


func _pf10e_mark() -> void:
	if _pf10e_base:
		return
	_pf10e_snap.clear()
	for e: Array in _pf10e_caches():
		var keys := {}
		for k: Variant in (e[1] as Dictionary).keys():
			keys[k] = true
		_pf10e_snap.append(keys)


func _pf10e_drop(from: String) -> void:
	FontCache.clear(self)      # PF-104：回城黑幕里清字形缓存（关卡里攒的各字号字形，实验 −47 MB 贴图）
	if _pf10e_base or _pf10e_snap.is_empty():
		return
	if brawl_cache != null and is_instance_valid(brawl_cache):
		_pf10e_snap.clear()      # 旧路进的斗法场藏着没拆（见 _return_to_hall），还会再用：这回不删
		return
	var caches := _pf10e_caches()
	var parts: PackedStringArray = []
	var total := 0
	for i in caches.size():
		var d: Dictionary = (caches[i] as Array)[1]
		var had: Dictionary = _pf10e_snap[i] if i < _pf10e_snap.size() else {}
		var gone: Array = []
		for k: Variant in d.keys():
			if not had.has(k):
				gone.append(k)
		for k: Variant in gone:
			d.erase(k)
		if not gone.is_empty():
			parts.append("%s %d" % [str((caches[i] as Array)[0]), gone.size()])
			total += gone.size()
	_pf10e_snap.clear()
	pf10e_last = "%s:%d" % [from, total]
	print("[pf10e] 离开%s：清掉关卡缓存 %d 项%s" % [from, total, ("（" + "，".join(parts) + "）") if not parts.is_empty() else ""])


## `-- --audio-test [--bgm] [--touch]`：音效文件、背景音乐换曲、事件音效的自检（audio_director.gd 的 selftest）
func _run_audio_test() -> void:
	await get_node("AudioDirector").call("selftest")
	get_tree().quit()


## `-- --hub-shot [--touch]`：主城的定妆图和功能自检（hub_hall.gd 的 selftest）
func _run_hub_demo() -> void:
	await hub.call("selftest")
	get_tree().quit()


# ---------- 后处理 ----------

func _build_postfx() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = LINES_SHADER if _mobile else BLUR_SHADER
	if _mobile:
		_warp_mat = ShaderMaterial.new()
		_warp_mat.shader = WARP_SHADER
		# PF-09a：排在冲击帧那一层前面，只把效果覆盖的那块屏幕拷进读屏缓冲（不开时引擎会整屏拷）；矩形逐帧在 _clip_warp 里定
		_warp_bbc = BackBufferCopy.new()
		_warp_bbc.copy_mode = BackBufferCopy.COPY_MODE_RECT
		_warp_bbc.visible = false
		layer.add_child(_warp_bbc)
		_warp_rect = ColorRect.new()
		_warp_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_warp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_warp_rect.material = _warp_mat
		_warp_rect.visible = false
		layer.add_child(_warp_rect)
	_blur_rect = ColorRect.new()
	_blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blur_rect.material = _blur_mat
	_blur_rect.visible = false
	layer.add_child(_blur_rect)


# 对照时保留空队列调用和静止后期参数写入，以便同进图路线比较。
# 总开关与单项对照需共用PF-98b 的取值。
static var _pf98b_base: bool = PerfFlags.baseline("PF-98b")


func _process(dt: float) -> void:
	if _server_room:
		_step_room_motion(dt)
		if _room_field:
			_field_weapon_step(dt)
	# PF-88：卡顿 / 帧耗时探针（_hx_* / _fp_* / _pf_*）的每帧计数挪到 main_dev.gd 的 _process（先计数再调这里）
	if _pf98b_base or not _keep_queue.is_empty():
		_keep_step()
	CombatWord.step()
	Combat.tick(dt)
	var mt: Variant = player.melee.target
	cam.focus = mt if player.melee.engaged() and is_instance_valid(mt) else null
	hud.refresh(player, swords)
	if touch != null:
		touch.blocked = _level_bag_open() or (_room_field and not _room_navigation)
	_update_postfx(dt)


## PF-52e：两张后期材质上次写进去的参数值（下标 0 = _blur_mat，1 = _warp_mat）；值没变就不再调 set_shader_parameter
var _pfx_last: Array[Dictionary] = [{}, {}]
## PF-52e：上一帧走完整段后两层都藏着（特效全关）；这一帧输入仍是全关就整段跳过
var _pfx_idle := false
## PF-52e：探针 --pf52d-baseline 下走旧路径（每帧全写、不早退），方便对照
# 总开关与单项对照需共用PF-52d 的取值。
var _pfx_base: bool = PerfFlags.baseline("PF-52d")


## PF-52e：写后期参数，和上次写的值一样就跳过（层藏着时参数不参与绘制，重新显示那一帧会按当时的值补写）
func _pfx_set(i: int, k: StringName, v: Variant) -> void:
	var last: Dictionary = _pfx_last[i]
	if not _pfx_base and last.has(k) and last[k] == v:
		return
	last[k] = v
	(_blur_mat if i == 0 else _warp_mat).set_shader_parameter(k, v)


## 全屏后处理的参数。桌面档一层（speed_blur：径向拖影 + 速度线 + 冲击帧 + 扭曲）；
## 手机档拆成两层：速度线 / 暗角直接叠（不读屏幕），冲击帧 / 扭曲只在生效的那零点几秒才开
func _update_postfx(dt: float) -> void:
	var s := cam.blur_strength
	# 空间扭曲：交汇点投到屏幕；离得越近圈越大。没人再写就很快退掉
	var wk := Vfx.warp_k
	# 空间扭曲已经衰减到零时不用再写，效果活跃时仍每帧衰减。
	if _pf98b_base or wk != 0.0:
		Vfx.warp_k = move_toward(wk, 0.0, dt * 0.25)
	# PF-52e：特效全关（各阈值取下面两档开层条件里最严的那个），且上一帧已经把两层藏好 → 整段跳过。
	# 这时下面算出来的显隐和上一帧一样（全藏），藏着的层不画，参数写不写都看不出来
	if _pfx_idle and not _pfx_base and _fx_warm <= 0 and wk <= 0.0005 and s <= 0.01 \
			and cam.rush_view <= 0.01 and cam.impact_k <= 0.01:
		return
	var fi := 1 if _mobile else 0
	_pfx_set(fi, &"impact", cam.impact_k)
	_pfx_set(fi, &"shatter_r", cam.impact_r)
	_pfx_set(0, &"rush", cam.rush_view)
	var wc := Vector2(0.5, 0.5)
	var wr := 0.2
	if wk > 0.0005 and not cam.cam.is_position_behind(Vfx.warp_pos):
		var vs0 := get_viewport().get_visible_rect().size
		var sp := cam.cam.unproject_position(Vfx.warp_pos)
		wc = Vector2(sp.x / vs0.x, sp.y / vs0.y)
		wr = clampf(7.0 / maxf(cam.cam.global_position.distance_to(Vfx.warp_pos), 1.0), 0.1, 0.5)
		_pfx_set(fi, &"warp_c", wc)
		_pfx_set(fi, &"warp_r", wr)
		_pfx_set(fi, &"warp_k", wk)
	else:
		wk = 0.0
		_pfx_set(fi, &"warp_k", 0.0)
	var warm := _fx_warm > 0
	_fx_warm = maxi(_fx_warm - 1, 0)
	var lines_on := s > 0.01 or cam.rush_view > 0.01
	var warp_on := cam.impact_k > 0.01 or wk > 0.0005
	if _mobile:
		# 速度线要强度过了 0.25 才看得见，暗角也是慢慢起来的：太弱的时候这一层干脆不画
		_blur_rect.visible = s > 0.06 or cam.rush_view > 0.01 or warm
		_warp_rect.visible = warp_on or warm
		if not _warp_rect.visible:
			_warp_bbc.visible = false
	else:
		_blur_rect.visible = lines_on or warp_on
	if _blur_rect.visible or (_warp_rect != null and _warp_rect.visible):
		var c := Vector2(0.5, 0.5)
		var pc := player.center()
		if not cam.cam.is_position_behind(pc):
			var sz := get_viewport().get_visible_rect().size
			c = cam.cam.unproject_position(pc) / sz
			c = c.clamp(Vector2(0.25, 0.25), Vector2(0.75, 0.75))
		var tint := Realm.line_color(player.realm)
		_pfx_set(0, &"strength", s)
		_pfx_set(0, &"center", c)
		_pfx_set(0, &"tint", tint)
		if _mobile:
			_pfx_set(1, &"center", c)
			_pfx_set(1, &"tint", tint)
			if _warp_rect.visible:
				_clip_warp(c, wk, wc, wr)
	_pfx_idle = not _blur_rect.visible and (_warp_rect == null or not _warp_rect.visible)


## PF-09a（R-20）：手机档冲击帧 / 空间扭曲那一层只画、只读效果覆盖的那块。impact_warp.gdshader 在破碎圈和扭曲圈外原样输出，
## 裁掉的部分画面不变；读屏矩形再往外放一圈，盖住碎片错位 / 扭曲最远会取到的地方。铺满全屏的（高段位雷劫）照旧整屏。
func _clip_warp(c: Vector2, wk: float, wc: Vector2, wr: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var rr := warp_clip_rects(vs, cam.impact_k, cam.impact_r, c, wk, wc, wr)
	var d := Rect2(Vector2.ZERO, vs)
	# PF-09c（2026-12-11 用户报：手机档 / 网页高境界起飞音爆时屏幕上一条竖条纹）：兼容渲染器下 BackBufferCopy 的矩形拷贝
	# 读出来的屏幕不对，改回引擎整屏拷贝（_warp_bbc 一直关），只保留「只画效果覆盖的那块」的裁剪
	_warp_bbc.visible = false
	if not rr.is_empty():
		d = rr[0]
	# 锚点是整屏（0~1），偏移量 = 相对整屏四边的内缩；全零就是整屏
	_warp_rect.offset_left = d.position.x
	_warp_rect.offset_top = d.position.y
	_warp_rect.offset_right = d.end.x - vs.x
	_warp_rect.offset_bottom = d.end.y - vs.y


## 冲击帧层的 [画的矩形, 读屏矩形]（视口坐标，和 get_visible_rect 同一套）；不用裁（没开 / 差不多整屏）时返回空数组。
## 参数和 impact_warp.gdshader 的同名 uniform 一致：c = center，wc / wr / wk = warp_c / warp_r / warp_k（都是屏幕 0~1、半径按屏高）。
## 探针 _tasks/perf/pf09a_fullscreen_fx.gd 直接调这个函数。
static func warp_clip_rects(vs: Vector2, impact: float, shatter_r: float, c: Vector2, wk: float, wc: Vector2, wr: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var h := vs.y
	var box := Rect2()
	var has := false
	var pad := 2.0
	if impact > 0.001:
		var sr := minf(shatter_r, 0.4) if shatter_r < 0.96 else shatter_r      # 同着色器：平时只碎 SHATTER_R = 0.4 屏高
		var r := sr * h
		box = Rect2(c * vs - Vector2(r, r), Vector2(r, r) * 2.0)
		pad += 0.05 * h + 0.011 * vs.x + 0.011 * h      # 碎片错位：朝外 ≤ 0.05 屏高，随机 ≤ 0.011 屏宽 / 屏高
		has = true
	if wk > 0.0005:
		var r2 := wr * h
		var wb := Rect2(wc * vs - Vector2(r2, r2), Vector2(r2, r2) * 2.0)
		box = box.merge(wb) if has else wb
		pad += 1.75 * wk * h      # 扭曲偏移 ≤ warp_k ×（0.55 + 0.75 + 0.45）屏高
		has = true
	if not has:
		return out
	var full := Rect2(Vector2.ZERO, vs)
	var d := box.grow(2.0).intersection(full)
	if d.get_area() >= full.get_area() * 0.85:
		return out
	out.append(d)
	out.append(box.grow(pad).intersection(full))
	return out


# ---------- 自动演示截图 ----------
# PF-88：演示 / 自检本体搬到 scripts/dev/main_dev.gd；这里只留外部探针 / 自检在正式开机流程里也会调的小工具
# （_wait / _shot / _wait_until / _spark_setup / _duel_place / _net_role / _raid_immortal；2026-12-12 合并：_act / _raid_goto / _hx_tap 随 theirs 删掉，已没有调用方）

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 截图：原图 PNG 存 _shots，另存一张 800 宽的 JPG 预览到 _shots/preview（方便快速验收）。
## 存盘期间冻结战斗时钟，长帧不会让招式时间轴跳帧。
func _shot(tag: String) -> void:
	Combat.hold = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://_shots/%s.png" % tag)
	var pv := img.duplicate() as Image
	pv.resize(800, int(800.0 * img.get_height() / img.get_width()), Image.INTERPOLATE_BILINEAR)
	pv.save_jpg("res://_shots/preview/%s.jpg" % tag, 0.85)
	Combat.hold = false
	print("[shot] ", tag)


func _wait_until(cond: Callable, timeout := 3.0) -> bool:
	var t := 0.0
	while not cond.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()


## 把主角摆到 e 的 +Z 方向 dist 米处（同高），侧视机位
func _duel_place(e: Node3D, dist: float, zoom := 7.0) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = e.global_position + Vector3(0.0, 0.0, dist)
	player.face_now(0.0)
	cam.snap(PI * 0.5, -0.06, zoom)


func _net_role() -> String:
	# 旧双开参数不能改动正式房的启动分支。
	if _server_room or not Net.legacy_allowed():
		return ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--net="):
			return a.substr(6)
	return ""


## 高速格斗自检用：主角满状态、清掉连段计数，摆到 e 的 +Z 方向 dist 米处并锁定它
func _spark_setup(e: AirFoe, dist: float, zoom := 7.0) -> void:
	var air := player.air
	player.melee.hp = 100.0
	player.mp = player.mp_max()
	air.combo = 0
	air._chase_n = 0
	air._string_n = 0
	air._vanish_n = 0
	air._launched = null
	air._last_id = ""
	air._counter_until = -10.0
	air.awaken = 0.0
	air.awake_t = 0.0
	_duel_place(e, dist, zoom)
	air.target = e
	air._engage = 99.0


## 自检要一路跑完：主角气血见底就补满（挨打的数值照常打印）
func _raid_immortal() -> void:
	while level != null and level.raid != null and level.raid.running:
		if player.melee.hp < 30.0:
			player.melee.hp = 100.0
		await get_tree().create_timer(0.2).timeout
